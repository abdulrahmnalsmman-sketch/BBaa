/*
# Restore admin "add students to session" (without teacher assignment)

1. Purpose
- Adds `admin_add_students_to_session(p_session_id uuid, p_student_ids uuid[])`:
  an admin-only SECURITY DEFINER function that inserts into `session_students`
  only (no `session_student_assignments` row, no teacher_id).
- This separates the two concerns: the admin declares which students participate
  in a سرد day; each teacher later picks their own halqa students among them
  via `teacher_create_halqa`.

2. Validation in the function
- Caller must be an active admin (public.is_admin()).
- Session must exist, be open, and not archived.
- At least one student id required; all ids must reference active students.

3. Security
- REVOKE EXECUTE from PUBLIC/anon; GRANT EXECUTE to authenticated only.
- Fixed search_path = public.
*/

CREATE OR REPLACE FUNCTION public.admin_add_students_to_session(
  p_session_id uuid,
  p_student_ids uuid[]
) RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $function$
DECLARE
  v_count integer := 0;
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'not_allowed';
  END IF;

  IF p_student_ids IS NULL OR array_length(p_student_ids, 1) IS NULL THEN
    RAISE EXCEPTION 'students_required';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.yawm_sessions
    WHERE id = p_session_id AND status = 'open' AND archived_at IS NULL
  ) THEN
    RAISE EXCEPTION 'session_not_open';
  END IF;

  IF EXISTS (
    SELECT 1 FROM unnest(p_student_ids) sid
    WHERE NOT EXISTS (
      SELECT 1 FROM public.students s WHERE s.id = sid AND s.is_active
    )
  ) THEN
    RAISE EXCEPTION 'invalid_student';
  END IF;

  INSERT INTO public.session_students (session_id, student_id)
  SELECT p_session_id, sid
  FROM (SELECT DISTINCT unnest(p_student_ids) AS sid) sub
  ON CONFLICT (session_id, student_id) DO NOTHING;

  GET DIAGNOSTICS v_count = ROW_COUNT;
  RETURN v_count;
END;
$function$;

REVOKE EXECUTE ON FUNCTION public.admin_add_students_to_session(uuid, uuid[]) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_add_students_to_session(uuid, uuid[]) TO authenticated;