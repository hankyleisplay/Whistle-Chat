// Supabase Edge Function: Privacy-Preserving FCM v1 Push Notification Relay
//
// Deploy with:
//   supabase functions deploy send-push-notification
// Required Supabase Secrets:
//   FIREBASE_PROJECT_ID
//   FIREBASE_CLIENT_EMAIL
//   FIREBASE_PRIVATE_KEY (PEM with literal \n)
//   SUPABASE_URL
//   SUPABASE_SERVICE_ROLE_KEY
//
// Trigger via Supabase Database Webhook on `public.messages` INSERT.
// NEVER sends decrypted message plaintext through FCM; only sends sender
// display name and conversation ID so the client decrypts locally.

import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

interface MessageWebhookPayload {
  type: "INSERT";
  table: string;
  record: {
    id: string;
    conversation_id: string;
    sender_id: string;
    message_type: string;
  };
}

function base64UrlEncode(input: Uint8Array | string): string {
  const bytes =
    typeof input === "string" ? new TextEncoder().encode(input) : input;
  let binary = "";
  for (const b of bytes) binary += String.fromCharCode(b);
  return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

async function createGoogleAccessToken(
  clientEmail: string,
  privateKeyPem: string,
): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  const header = base64UrlEncode(JSON.stringify({ alg: "RS256", typ: "JWT" }));
  const claimSet = base64UrlEncode(
    JSON.stringify({
      iss: clientEmail,
      scope: "https://www.googleapis.com/auth/firebase.messaging",
      aud: "https://oauth2.googleapis.com/token",
      iat: now,
      exp: now + 3600,
    }),
  );

  const signingInput = `${header}.${claimSet}`;
  const cleanedPem = privateKeyPem
    .replace(/\\n/g, "\n")
    .replace("-----BEGIN PRIVATE KEY-----", "")
    .replace("-----END PRIVATE KEY-----", "")
    .replace(/\s+/g, "");

  const keyBytes = Uint8Array.from(atob(cleanedPem), (c) => c.charCodeAt(0));
  const cryptoKey = await crypto.subtle.importKey(
    "pkcs8",
    keyBytes.buffer,
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
    false,
    ["sign"],
  );

  const sig = new Uint8Array(
    await crypto.subtle.sign(
      "RSASSA-PKCS1-v1_5",
      cryptoKey,
      new TextEncoder().encode(signingInput),
    ),
  );
  const jwt = `${signingInput}.${base64UrlEncode(sig)}`;

  const tokenRes = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion: jwt,
    }),
  });
  if (!tokenRes.ok) {
    throw new Error(`OAuth token exchange failed: ${await tokenRes.text()}`);
  }
  const tokenJson = await tokenRes.json();
  return tokenJson.access_token as string;
}

Deno.serve(async (req: Request) => {
  try {
    const payload = (await req.json()) as MessageWebhookPayload;
    const msg = payload.record;
    if (!msg?.conversation_id || !msg?.sender_id) {
      return new Response(JSON.stringify({ skipped: true }), { status: 200 });
    }

    const supabase = createClient(
      Deno.env.get("SUPABASE_URL")!,
      Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
    );

    const { data: senderProfile } = await supabase
      .from("profiles")
      .select("display_name")
      .eq("id", msg.sender_id)
      .maybeSingle();

    const { data: members } = await supabase
      .from("conversation_members")
      .select("user_id")
      .eq("conversation_id", msg.conversation_id)
      .neq("user_id", msg.sender_id);

    const recipientIds = (members ?? []).map((m) => m.user_id as string);
    if (recipientIds.length === 0) {
      return new Response(JSON.stringify({ sent: 0 }), { status: 200 });
    }

    const { data: tokens } = await supabase
      .from("device_push_tokens")
      .select("fcm_token, platform")
      .in("user_id", recipientIds);

    if (!tokens || tokens.length === 0) {
      return new Response(JSON.stringify({ sent: 0 }), { status: 200 });
    }

    const projectId = Deno.env.get("FIREBASE_PROJECT_ID")!;
    const accessToken = await createGoogleAccessToken(
      Deno.env.get("FIREBASE_CLIENT_EMAIL")!,
      Deno.env.get("FIREBASE_PRIVATE_KEY")!,
    );

    const senderName =
      (senderProfile?.display_name as string) ?? "Whistle-Chat";
    const bodyText =
      msg.message_type === "audio"
        ? "傳送了一則加密語音訊息"
        : msg.message_type === "image"
          ? "傳送了一張加密圖片"
          : "傳送了一則端對端加密訊息";

    let sentCount = 0;
    for (const row of tokens) {
      const res = await fetch(
        `https://fcm.googleapis.com/v1/projects/${projectId}/messages:send`,
        {
          method: "POST",
          headers: {
            Authorization: `Bearer ${accessToken}`,
            "Content-Type": "application/json",
          },
          body: JSON.stringify({
            message: {
              token: row.fcm_token,
              notification: {
                title: senderName,
                body: bodyText,
              },
              data: {
                conversation_id: msg.conversation_id,
                message_id: msg.id,
                message_type: msg.message_type,
              },
              android: { priority: "HIGH" },
            },
          }),
        },
      );
      if (res.ok) sentCount++;
    }

    return new Response(JSON.stringify({ sent: sentCount }), {
      headers: { "Content-Type": "application/json" },
    });
  } catch (err) {
    return new Response(JSON.stringify({ error: String(err) }), {
      status: 500,
      headers: { "Content-Type": "application/json" },
    });
  }
});
