-- Whistle-Chat Phase 2 Migration:
-- 1. Automatic conversation updated_at refresh when a new message arrives
-- 2. Group member removal / leave RLS policy
-- 3. Atomic mark_conversation_read RPC for read receipts + last_read_message_id

-- ============================================================================
-- 1. Keep conversations.updated_at in sync with latest message
-- ============================================================================
create or replace function public.touch_conversation_on_message()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  update public.conversations
  set updated_at = new.created_at
  where id = new.conversation_id;
  return new;
end;
$$;

drop trigger if exists trg_messages_touch_conversation on public.messages;
create trigger trg_messages_touch_conversation
  after insert on public.messages
  for each row execute function public.touch_conversation_on_message();

-- ============================================================================
-- 2. Allow owners/admins to remove members, and members to leave groups
-- ============================================================================
create or replace function public.is_conversation_admin(target_conversation_id uuid)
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
      and cm.role in ('owner', 'admin')
  );
$$;

drop policy if exists "conversation_members_delete_self_or_admin" on public.conversation_members;
create policy "conversation_members_delete_self_or_admin"
  on public.conversation_members for delete
  to authenticated
  using (
    user_id = auth.uid()
    or public.is_conversation_admin(conversation_id)
  );

-- ============================================================================
-- 3. Atomic read receipt & last_read_message_id updater
-- ============================================================================
create or replace function public.mark_conversation_read(
  target_conversation_id uuid,
  up_to_message_id uuid default null
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  latest_id uuid;
begin
  if not public.is_conversation_member(target_conversation_id) then
    raise exception 'Not a member of conversation %', target_conversation_id;
  end if;

  if up_to_message_id is not null then
    latest_id := up_to_message_id;
  else
    select id into latest_id
    from public.messages
    where conversation_id = target_conversation_id
      and (expires_at is null or expires_at > now())
    order by created_at desc
    limit 1;
  end if;

  if latest_id is not null then
    update public.conversation_members
    set last_read_message_id = latest_id
    where conversation_id = target_conversation_id
      and user_id = auth.uid();

    insert into public.message_receipts (message_id, user_id, delivered_at, read_at)
    select m.id, auth.uid(), now(), now()
    from public.messages m
    where m.conversation_id = target_conversation_id
      and m.sender_id <> auth.uid()
      and (m.expires_at is null or m.expires_at > now())
    on conflict (message_id, user_id)
    do update set read_at = coalesce(public.message_receipts.read_at, excluded.read_at);
  end if;
end;
$$;
