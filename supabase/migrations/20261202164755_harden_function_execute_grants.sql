/*
# Harden function execute grants (fix security advisor findings)

1. handle_new_auth_user: this is a trigger function fired on auth.users inserts.
   It should never be callable as an RPC. Revoke EXECUTE from PUBLIC, anon, and
   authenticated; triggers still fire regardless of EXECUTE grants.

2. entry_date: IMMUTABLE helper used by the unique index. Pin its search_path.

3. lookup_email_by_username: used by the login flow to resolve a username to an
   email before signInWithPassword. Must remain callable pre-auth (anon), but it
   only returns an email for an existing username, which is inherent to the
   login-by-username feature; leave grants as-is and keep it SECURITY DEFINER
   with a pinned search_path (already pinned by prior migration).
*/

REVOKE EXECUTE ON FUNCTION public.handle_new_auth_user() FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.entry_date(p_session_date date, p_created_at timestamptz)
RETURNS date
LANGUAGE sql
IMMUTABLE
SET search_path = public
AS $$
  SELECT COALESCE(p_session_date, (p_created_at AT TIME ZONE 'Asia/Riyadh')::date);
$$;
