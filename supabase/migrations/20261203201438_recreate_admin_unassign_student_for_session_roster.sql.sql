/*
# Recreate admin_unassign_student (remove student from a سرد day)

1. Purpose
- The Students tab of the session detail page lets the admin remove a
  participant from the day. That needs a safe admin-only way to delete the
  `session_students` row (and its orphan assignment row if any).

2. Behavior
- Deletes from `session_students` for the given session + student.
- Also deletes any `session_student_assignments` row for that pair.
- Recitation/attendance records are NOT touched.

3. Security
- Admin-only (public.is_admin()), SECURITY DEFINER, fixed search_path,
  EXECUTE granted to authenticated only.
*/

CREATE OR REPLACE FUNCTION public.admin_unassign_student(p_session_id uuid, p_student_id uuid)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $function$
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'not_allowed';
  END IF;

  DELETE FROM public.session_student_assignments
  WHERE session_id = p_session_id AND student_id = p_student_id;

  DELETE FROM public.session_students
  WHERE session_id = p_session_id AND student_id = p_student_id;
END;
$function$;

REVOKE EXECUTE ON FUNCTION public.admin_unassign_student(uuid, uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_unassign_student(uuid, uuid) TO authenticated;