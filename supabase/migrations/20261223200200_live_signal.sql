-- The live signal: "something in this group changed", without saying what. The app then syncs as usual, under the
-- normal access rules. See docs/SYNC_CONTRACT.md, section 5.

-- rev rises with every change in a group, so this one trigger covers all of them. The message goes out when the
-- transaction commits. realtime.send turns its own errors into warnings, so a write never fails because of it.
create function private.send_group_changed() returns trigger
language plpgsql set search_path = ''
as $$
begin
  perform realtime.send('{}', 'changed', 'group:' || new.id, true);
  return null;
end
$$;
create trigger live_signal after update of rev on public.groups
  for each row execute function private.send_group_changed();

-- Who may listen. realtime.topic() is the topic that somebody wants to join. It is compared as a text, so a topic
-- in any other form is simply not in the list. There is no policy for insert, so nobody can send.
-- Realtime asks once, when somebody joins, and again when they renew their token.
create policy "changes in my groups" on realtime.messages for select to authenticated
  using (
    extension = 'broadcast'
    and (select realtime.topic()) = any (array(select 'group:' || id from private.my_group_ids() as id))
  );
