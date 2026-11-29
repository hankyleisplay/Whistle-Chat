-- Whistle-Chat Phase 3 Migration:
-- 1. Ed25519 signing public key & prekey signature columns on user_keys
-- 2. Group Sender Key nonce & key_version tracking
-- 3. Automatic expired message purge schedule (if pg_cron is available)

alter table public.user_keys
  add column if not exists signing_public_key text,
  add column if not exists prekey_signature text;

alter table public.conversations
  add column if not exists key_version integer not null default 1;

alter table public.conversation_members
  add column if not exists sender_key_nonce text;

-- Schedule automatic purge of expired disappearing messages every minute when
-- pg_cron is enabled on the Supabase project.
do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    if not exists (
      select 1 from cron.job where jobname = 'whistle_purge_expired_messages'
    ) then
      perform cron.schedule(
        'whistle_purge_expired_messages',
        '* * * * *',
        'select public.purge_expired_messages();'
      );
    end if;
  end if;
end $$;
