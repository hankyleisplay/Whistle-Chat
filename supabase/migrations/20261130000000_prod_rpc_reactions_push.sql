-- Whistle-Chat Production Release Migration:
-- 1. Group Sender Key distributor tracking & rich encrypted attachment metadata
-- 2. Message Emoji Reactions (with RLS + Realtime)
-- 3. Device Push Tokens table (for FCM / APNs Edge Function)
-- 4. Atomic find_or_create_direct_conversation, get_my_conversations, and delete_my_account RPCs

-- ============================================================================
-- 1. Group Sender Key distributor & attachment metadata columns
-- ============================================================================
alter table public.conversation_members
  add column if not exists sender_key_distributor_id uuid references public.profiles(id) on delete set null;

alter table public.attachments
  add column if not exists file_name text not null default 'encrypted-file',
  add column if not exists file_sha256 text not null default '',
  add column if not exists duration_seconds integer;

-- ============================================================================
-- 2. Message Reactions
-- ============================================================================
create table if not exists public.message_reactions (
  message_id uuid not null references public.messages(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  emoji text not null check (char_length(emoji) between 1 and 16),
  created_at timestamptz not null default now(),
  primary key (message_id, user_id, emoji)
);

create index if not exists idx_message_reactions_message_id
  on public.message_reactions(message_id);

alter table public.message_reactions enable row level security;

create policy "message_reactions_select_member"
  on public.message_reactions for select
  to authenticated
  using (
    exists (
      select 1 from public.messages m
      where m.id = message_id
        and public.is_conversation_member(m.conversation_id)
    )
  );

create policy "message_reactions_manage_own"
  on public.message_reactions for all
  to authenticated
  using (user_id = auth.uid())
  with check (
    user_id = auth.uid()
    and exists (
      select 1 from public.messages m
      where m.id = message_id
        and public.is_conversation_member(m.conversation_id)
    )
  );

-- ============================================================================
-- 3. Device Push Tokens (FCM / APNs)
-- ============================================================================
create table if not exists public.device_push_tokens (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  device_id text not null,
  platform text not null check (platform in ('android', 'ios', 'web', 'desktop')),
  fcm_token text not null,
  updated_at timestamptz not null default now(),
  unique (user_id, device_id)
);

alter table public.device_push_tokens enable row level security;

create policy "device_push_tokens_manage_own"
  on public.device_push_tokens for all
  to authenticated
  using (user_id = auth.uid())
  with check (user_id = auth.uid());

drop trigger if exists trg_device_push_tokens_updated_at on public.device_push_tokens;
create trigger trg_device_push_tokens_updated_at
  before update on public.device_push_tokens
  for each row execute function public.set_updated_at();

-- Enable Realtime on message_reactions
do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    alter publication supabase_realtime add table public.message_reactions;
  end if;
exception
  when duplicate_object then null;
end $$;

-- ============================================================================
-- 4. Atomic Find-or-Create 1:1 Direct Conversation RPC
-- ============================================================================
create or replace function public.find_or_create_direct_conversation(peer_user_id uuid)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  self_id uuid := auth.uid();
  existing_conv_id uuid;
  new_conv_id uuid;
  peer_name text;
begin
  if self_id is null then
    raise exception 'Authentication required';
  end if;
  if peer_user_id = self_id then
    raise exception 'Cannot start a direct conversation with yourself';
  end if;

  select c.id into existing_conv_id
  from public.conversations c
  join public.conversation_members cm1
    on cm1.conversation_id = c.id and cm1.user_id = self_id
  join public.conversation_members cm2
    on cm2.conversation_id = c.id and cm2.user_id = peer_user_id
  where c.type = 'direct'
  limit 1;

  if existing_conv_id is not null then
    return existing_conv_id;
  end if;

  select display_name into peer_name from public.profiles where id = peer_user_id;

  insert into public.conversations (type, title, created_by)
  values ('direct', coalesce(peer_name, 'Direct Chat'), self_id)
  returning id into new_conv_id;

  insert into public.conversation_members (conversation_id, user_id, role)
  values
    (new_conv_id, self_id, 'owner'),
    (new_conv_id, peer_user_id, 'member')
  on conflict do nothing;

  return new_conv_id;
end;
$$;

-- ============================================================================
-- 5. Fast Conversations Summary RPC (real member counts, unread counts, latest message)
-- ============================================================================
create or replace function public.get_my_conversations()
returns table (
  id uuid,
  type text,
  title text,
  default_ttl_seconds integer,
  updated_at timestamptz,
  member_count bigint,
  unread_count bigint,
  peer_user_id uuid,
  peer_display_name text,
  last_message_id uuid,
  last_message_type text,
  last_ciphertext text,
  last_nonce text,
  last_key_version integer,
  last_created_at timestamptz
)
language sql
stable
security definer
set search_path = public
as $$
  select
    c.id,
    c.type,
    c.title,
    c.default_ttl_seconds,
    c.updated_at,
    (select count(*) from public.conversation_members cm_cnt where cm_cnt.conversation_id = c.id) as member_count,
    (
      select count(*)
      from public.messages m_u
      where m_u.conversation_id = c.id
        and m_u.sender_id <> auth.uid()
        and (m_u.expires_at is null or m_u.expires_at > now())
        and not exists (
          select 1 from public.message_receipts mr
          where mr.message_id = m_u.id
            and mr.user_id = auth.uid()
            and mr.read_at is not null
        )
    ) as unread_count,
    peer.user_id as peer_user_id,
    peer.display_name as peer_display_name,
    lm.id as last_message_id,
    lm.message_type as last_message_type,
    lm.ciphertext as last_ciphertext,
    lm.nonce as last_nonce,
    lm.key_version as last_key_version,
    lm.created_at as last_created_at
  from public.conversations c
  join public.conversation_members my_cm
    on my_cm.conversation_id = c.id and my_cm.user_id = auth.uid()
  left join lateral (
    select cm_p.user_id, p.display_name
    from public.conversation_members cm_p
    join public.profiles p on p.id = cm_p.user_id
    where cm_p.conversation_id = c.id
      and cm_p.user_id <> auth.uid()
      and c.type = 'direct'
    limit 1
  ) peer on true
  left join lateral (
    select m.id, m.message_type, m.ciphertext, m.nonce, m.key_version, m.created_at
    from public.messages m
    where m.conversation_id = c.id
      and (m.expires_at is null or m.expires_at > now())
    order by m.created_at desc
    limit 1
  ) lm on true
  order by coalesce(lm.created_at, c.updated_at) desc;
$$;

-- ============================================================================
-- 6. Store-Compliant Account Deletion RPC
-- ============================================================================
create or replace function public.delete_my_account()
returns void
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  self_id uuid := auth.uid();
begin
  if self_id is null then
    raise exception 'Authentication required';
  end if;

  delete from public.device_push_tokens where user_id = self_id;
  delete from public.user_keys where user_id = self_id;
  delete from public.message_reactions where user_id = self_id;
  delete from public.message_receipts where user_id = self_id;
  delete from public.conversation_members where user_id = self_id;
  delete from public.profiles where id = self_id;
  delete from auth.users where id = self_id;
end;
$$;
