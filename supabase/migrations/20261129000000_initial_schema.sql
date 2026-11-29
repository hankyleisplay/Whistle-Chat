-- Whistle-Chat Initial Schema & Row-Level Security (RLS)
-- Phase 1 foundation: profiles, E2EE public keys, conversations, members,
-- encrypted messages, receipts, attachments, and private encrypted storage.

create extension if not exists "pgcrypto";

-- ============================================================================
-- 1. Profiles (1:1 with auth.users)
-- ============================================================================
create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  username text unique not null check (char_length(username) between 3 and 32),
  display_name text not null check (char_length(display_name) between 1 and 64),
  avatar_url text,
  status_message text default '',
  last_seen_at timestamptz not null default now(),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- ============================================================================
-- 2. User Device Public Keys (E2EE - Phase 3)
-- ============================================================================
create table if not exists public.user_keys (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  device_id text not null,
  identity_public_key text not null,
  signed_prekey text not null,
  key_algorithm text not null default 'X25519+XChaCha20-Poly1305',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (user_id, device_id)
);

-- ============================================================================
-- 3. Conversations & Members
-- ============================================================================
create table if not exists public.conversations (
  id uuid primary key default gen_random_uuid(),
  type text not null check (type in ('direct', 'group')),
  title text,
  avatar_url text,
  default_ttl_seconds integer check (default_ttl_seconds is null or default_ttl_seconds > 0),
  created_by uuid not null references public.profiles(id) on delete restrict,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.conversation_members (
  conversation_id uuid not null references public.conversations(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  role text not null default 'member' check (role in ('owner', 'admin', 'member')),
  encrypted_sender_key text,
  last_read_message_id uuid,
  joined_at timestamptz not null default now(),
  primary key (conversation_id, user_id)
);

create index if not exists idx_conversation_members_user_id
  on public.conversation_members(user_id);

-- ============================================================================
-- 4. Messages (stores ciphertext & nonce; supports disappearing TTL)
-- ============================================================================
create table if not exists public.messages (
  id uuid primary key default gen_random_uuid(),
  conversation_id uuid not null references public.conversations(id) on delete cascade,
  sender_id uuid not null references public.profiles(id) on delete restrict,
  message_type text not null default 'text'
    check (message_type in ('text', 'image', 'video', 'audio', 'file', 'system')),
  ciphertext text not null,
  nonce text not null,
  key_version integer not null default 1,
  reply_to_message_id uuid references public.messages(id) on delete set null,
  expires_at timestamptz,
  created_at timestamptz not null default now()
);

create index if not exists idx_messages_conversation_created
  on public.messages(conversation_id, created_at desc);

create index if not exists idx_messages_expires_at
  on public.messages(expires_at)
  where expires_at is not null;

-- ============================================================================
-- 5. Message Receipts (delivered / read status)
-- ============================================================================
create table if not exists public.message_receipts (
  message_id uuid not null references public.messages(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  delivered_at timestamptz not null default now(),
  read_at timestamptz,
  primary key (message_id, user_id)
);

-- ============================================================================
-- 6. Encrypted Attachments (metadata only; file bytes stored encrypted)
-- ============================================================================
create table if not exists public.attachments (
  id uuid primary key default gen_random_uuid(),
  message_id uuid not null references public.messages(id) on delete cascade,
  storage_path text not null,
  encrypted_file_key text not null,
  file_nonce text not null,
  mime_type text not null,
  size_bytes bigint not null check (size_bytes >= 0),
  created_at timestamptz not null default now()
);

create index if not exists idx_attachments_message_id
  on public.attachments(message_id);

-- ============================================================================
-- 7. Helper Functions & Triggers
-- ============================================================================
create or replace function public.set_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

drop trigger if exists trg_profiles_updated_at on public.profiles;
create trigger trg_profiles_updated_at
  before update on public.profiles
  for each row execute function public.set_updated_at();

drop trigger if exists trg_user_keys_updated_at on public.user_keys;
create trigger trg_user_keys_updated_at
  before update on public.user_keys
  for each row execute function public.set_updated_at();

drop trigger if exists trg_conversations_updated_at on public.conversations;
create trigger trg_conversations_updated_at
  before update on public.conversations
  for each row execute function public.set_updated_at();

-- Auto-create a profile row when a new auth user signs up
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  base_username text;
  final_username text;
begin
  base_username := lower(regexp_replace(
    coalesce(new.raw_user_meta_data->>'username', split_part(new.email, '@', 1), 'user'),
    '[^a-z0-9_]',
    '',
    'g'
  ));
  if char_length(base_username) < 3 then
    base_username := 'user_' || substr(replace(new.id::text, '-', ''), 1, 6);
  end if;
  final_username := left(base_username, 24) || '_' || substr(replace(new.id::text, '-', ''), 1, 6);

  insert into public.profiles (id, username, display_name)
  values (
    new.id,
    final_username,
    coalesce(nullif(new.raw_user_meta_data->>'display_name', ''), split_part(new.email, '@', 1), 'Whistle User')
  )
  on conflict (id) do nothing;

  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- Helper function to check conversation membership without RLS recursion
create or replace function public.is_conversation_member(target_conversation_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
    from public.conversation_members cm
    where cm.conversation_id = target_conversation_id
      and cm.user_id = auth.uid()
  );
$$;

-- Purge expired disappearing messages (can be invoked by pg_cron or Edge Function)
create or replace function public.purge_expired_messages()
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  deleted_count integer;
begin
  delete from public.messages
  where expires_at is not null
    and expires_at <= now();
  get diagnostics deleted_count = row_count;
  return deleted_count;
end;
$$;

-- ============================================================================
-- 8. Row-Level Security (RLS)
-- ============================================================================
alter table public.profiles enable row level security;
alter table public.user_keys enable row level security;
alter table public.conversations enable row level security;
alter table public.conversation_members enable row level security;
alter table public.messages enable row level security;
alter table public.message_receipts enable row level security;
alter table public.attachments enable row level security;

-- Profiles: authenticated users can discover profiles; users edit only their own
create policy "profiles_select_authenticated"
  on public.profiles for select
  to authenticated
  using (true);

create policy "profiles_update_own"
  on public.profiles for update
  to authenticated
  using (auth.uid() = id)
  with check (auth.uid() = id);

-- User Keys: public keys are readable by authenticated users; only owners mutate
create policy "user_keys_select_authenticated"
  on public.user_keys for select
  to authenticated
  using (true);

create policy "user_keys_manage_own"
  on public.user_keys for all
  to authenticated
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

-- Conversations: visible & editable only to members; any authenticated user can create
create policy "conversations_select_member"
  on public.conversations for select
  to authenticated
  using (public.is_conversation_member(id));

create policy "conversations_insert_creator"
  on public.conversations for insert
  to authenticated
  with check (auth.uid() = created_by);

create policy "conversations_update_member"
  on public.conversations for update
  to authenticated
  using (public.is_conversation_member(id))
  with check (public.is_conversation_member(id));

-- Conversation Members
create policy "conversation_members_select_member"
  on public.conversation_members for select
  to authenticated
  using (public.is_conversation_member(conversation_id));

create policy "conversation_members_insert_creator_or_admin"
  on public.conversation_members for insert
  to authenticated
  with check (
    user_id = auth.uid()
    or public.is_conversation_member(conversation_id)
  );

create policy "conversation_members_update_own"
  on public.conversation_members for update
  to authenticated
  using (user_id = auth.uid())
  with check (user_id = auth.uid());

-- Messages: members can read non-expired messages and send as themselves
create policy "messages_select_member_non_expired"
  on public.messages for select
  to authenticated
  using (
    public.is_conversation_member(conversation_id)
    and (expires_at is null or expires_at > now())
  );

create policy "messages_insert_member_sender"
  on public.messages for insert
  to authenticated
  with check (
    sender_id = auth.uid()
    and public.is_conversation_member(conversation_id)
  );

create policy "messages_delete_sender"
  on public.messages for delete
  to authenticated
  using (sender_id = auth.uid());

-- Message Receipts
create policy "receipts_select_member"
  on public.message_receipts for select
  to authenticated
  using (
    exists (
      select 1 from public.messages m
      where m.id = message_id
        and public.is_conversation_member(m.conversation_id)
    )
  );

create policy "receipts_upsert_own"
  on public.message_receipts for all
  to authenticated
  using (user_id = auth.uid())
  with check (user_id = auth.uid());

-- Attachments
create policy "attachments_select_member"
  on public.attachments for select
  to authenticated
  using (
    exists (
      select 1 from public.messages m
      where m.id = message_id
        and public.is_conversation_member(m.conversation_id)
    )
  );

create policy "attachments_insert_sender"
  on public.attachments for insert
  to authenticated
  with check (
    exists (
      select 1 from public.messages m
      where m.id = message_id
        and m.sender_id = auth.uid()
    )
  );

-- ============================================================================
-- 9. Realtime Publication & Private Encrypted Storage Bucket
-- ============================================================================
do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    alter publication supabase_realtime add table public.messages;
    alter publication supabase_realtime add table public.conversation_members;
    alter publication supabase_realtime add table public.message_receipts;
  end if;
exception
  when duplicate_object then null;
end $$;

insert into storage.buckets (id, name, public)
values ('encrypted-attachments', 'encrypted-attachments', false)
on conflict (id) do nothing;

create policy "encrypted_attachments_member_read"
  on storage.objects for select
  to authenticated
  using (
    bucket_id = 'encrypted-attachments'
    and public.is_conversation_member((storage.foldername(name))[1]::uuid)
  );

create policy "encrypted_attachments_member_write"
  on storage.objects for insert
  to authenticated
  with check (
    bucket_id = 'encrypted-attachments'
    and public.is_conversation_member((storage.foldername(name))[1]::uuid)
  );
