/*
# Restrict teacher halqa creation to students added to the session by admin

1. Purpose
- Rewrites `teacher_create_halqa(p_session_id uuid, p_student_ids uuid[])` so a
  teacher can only create their halqa from students the admin already added to
  the سرد day (rows in `session_students`).
- The teacher still self-selects their own students (no admin assignment), but
  from the session roster only.

2. Behavior changes
- Validation: every picked student must be in `session_students` for the session
  (RAISE 'student_not_in_session' otherwise).
- Still inserts `session_teachers`, `session_students` (harmless when present)
  and upserts `session_student_assignments` with the teacher's own id so the
  workflow roster loads by teacher_id.
- Re-running is idempotent (ON CONFLICT handling preserved).

3. Security
- Same grants: REVOKE from PUBLIC/anon, GRANT to authenticated.
- Fixed search_path = public.
*/

CREATE OR REPLACE FUNCTION public.teacher_create_halqa(p_session_id uuid, p_student_ids uuid[])
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $function$
DECLARE
  v_teacher uuid := auth.uid();
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.profiles
    WHERE id = v_teacher AND role = 'teacher' AND is_active
  ) THEN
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

  IF EXISTS (
    SELECT 1 FROM unnest(p_student_ids) sid
    WHERE NOT EXISTS (
      SELECT 1 FROM public.session_students ss
      WHERE ss.session_id = p_session_id AND ss.student_id = sid
    )
  ) THEN
    RAISE EXCEPTION 'student_not_in_session';
  END IF;

  INSERT INTO public.session_teachers (session_id, teacher_id)
  VALUES (p_session_id, v_teacher)
  ON CONFLICT DO NOTHING;

  INSERT INTO public.session_students (session_id, student_id)
  SELECT p_session_id, sid FROM unnest(p_student_ids) sid
  ON CONFLICT DO NOTHING;

  INSERT INTO public.session_student_assignments (session_id, student_id, teacher_id)
  SELECT p_session_id, sid, v_teacher FROM unnest(p_student_ids) sid
  ON CONFLICT (session_id, student_id) DO UPDATE
  SET teacher_id = EXCLUDED.teacher_id;
END;
$function$;

REVOKE EXECUTE ON FUNCTION public.teacher_create_halqa(uuid, uuid[]) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.teacher_create_halqa(uuid, uuid[]) TO authenticated;