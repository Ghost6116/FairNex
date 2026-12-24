-- Auth calls this function before it makes a token ("custom access token hook"). config.jsonc switches it
-- on for the local Supabase; the hosted project needs it switched on by hand.
--
-- 1. FairNex has no passwords, but Supabase Auth cannot switch them off. Somebody with a borrowed session
--    could set one and come back with it later. So no sign-in by password gets a token.
-- 2. The metadata of the user stays out of the token. Anybody can ask for a code for somebody else's new
--    address and send metadata along. Every request carries the token, so a few kilobytes in it would lock
--    that person out. The app does not need it: the name is in public.profiles.
create function private.check_access_token(event jsonb) returns jsonb
language sql immutable set search_path = ''
as $$
  select case
    when event ->> 'authentication_method' = 'password' then
      '{"error": {"http_code": 403, "message": "password_sign_in_disabled"}}'::jsonb
    else event #- '{claims,user_metadata}'
  end
$$;

grant usage on schema private to supabase_auth_admin;
grant execute on function private.check_access_token(jsonb) to supabase_auth_admin;
