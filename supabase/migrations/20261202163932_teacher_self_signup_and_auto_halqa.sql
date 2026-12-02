/*
# Teacher self-signup, auto-halqa creation, and daily recitation de-duplication

1. Plain-English summary
- Teachers can now register their own account (name + email + password) without an admin.
- A teacher can press "create halqa", pick students, and the system automatically
  attaches the students to the currently OPEN recitation day (yawm_sessions) for
  that teacher — no admin distribution needed.
- Recitation achievement de-duplication: when the same student recites the same
  surah (original recitation) more than once in the same day by different
  teachers, only the first confirmed "done" entry counts toward the student's
  daily achievement.

2. New functions
- Trigger `on_auth_user_created`: whenever a new auth user signs up, a profile
  row with role = 'teacher' is created automatically (self-signup can never
  create admins). If the signup metadata provides a role (admin flows), a
  non-admin role from metadata is honored.
- `teacher_create_halqa(p_session_id uuid, p_student_ids uuid[])`:
  SECURITY DEFINER teacher-only function that assigns the chosen students to
  the teacher for that session (reuses session_students/session_student_assignments
  and validates the session is open).

3. Recitation de-duplication
- Immutable helper `entry_date(date, timestamptz)` returns the effective day.
- `recitation_entries_daily_unique` unique partial index:
  UNIQUE (student_id, surah_id, entry_date(...))
  WHERE status='done' AND recitation_type='original' AND surah_id IS NOT NULL
  — prevents double counting the same surah for the same student per day.
  Existing duplicates are de-duplicated first (keeping the earliest).

4. Security
- All functions: SET search_path = public; EXECUTE revoked from anon where
  teacher-only; trigger function is SECURITY DEFINER with fixed search_path.
*/

-- ── 1) Auto-create teacher profile on self-signup ──
CREATE OR REPLACE FUNCTION public.handle_new_auth_user()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_role text;
BEGIN
  -- honor an explicitly requested non-admin role from admin flows; default self-signup to teacher
  v_role := COALESCE(NULLIF(new.raw_user_meta_data->>'role', ''), 'teacher');
  IF v_role NOT IN ('teacher', 'supervisor') THEN
    v_role := 'teacher';
  END IF;

  INSERT INTO public.profiles (id, email, display_name, role, is_active)
  VALUES (
    new.id,
    new.email,
    COALESCE(NULLIF(new.raw_user_meta_data->>'display_name', ''), split_part(COALESCE(new.email, 'user'), '@', 1)),
    v_role,
    true
  )
  ON CONFLICT (id) DO NOTHING;
  RETURN new;
END;
$$;

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
AFTER INSERT ON auth.users
FOR EACH ROW EXECUTE FUNCTION public.handle_new_auth_user();

-- ── 2) Teacher creates halqa: assign chosen students to the open day ──
CREATE OR REPLACE FUNCTION public.teacher_create_halqa(p_session_id uuid, p_student_ids uuid[])
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_teacher uuid := auth.uid();
BEGIN
  IF NOT EXISTS (SELECT 1 FROM profiles WHERE id = v_teacher AND role = 'teacher' AND is_active) THEN
    RAISE EXCEPTION 'not_allowed';
  END IF;

  IF p_student_ids IS NULL OR array_length(p_student_ids, 1) IS NULL THEN
    RAISE EXCEPTION 'students_required';
  END IF;

  -- session must exist, not archived, and be open for recitation
  IF NOT EXISTS (
    SELECT 1 FROM yawm_sessions
    WHERE id = p_session_id AND status = 'open' AND archived_at IS NULL
  ) THEN
    RAISE EXCEPTION 'session_not_open';
  END IF;

  -- all chosen students must exist and be active
  IF EXISTS (
    SELECT 1 FROM unnest(p_student_ids) sid
    WHERE NOT EXISTS (SELECT 1 FROM students s WHERE s.id = sid AND s.is_active)
  ) THEN
    RAISE EXCEPTION 'invalid_student';
  END IF;

  -- register the teacher on the day
  INSERT INTO session_teachers (session_id, teacher_id)
  VALUES (p_session_id, v_teacher)
  ON CONFLICT DO NOTHING;

  -- attach chosen students to the day and to this teacher
  INSERT INTO session_students (session_id, student_id)
  SELECT p_session_id, sid FROM unnest(p_student_ids) sid
  ON CONFLICT DO NOTHING;

  INSERT INTO session_student_assignments (session_id, student_id, teacher_id)
  SELECT p_session_id, sid, v_teacher FROM unnest(p_student_ids) sid
  ON CONFLICT DO NOTHING;
END;
$$;

REVOKE EXECUTE ON FUNCTION public.teacher_create_halqa(uuid, uuid[]) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.teacher_create_halqa(uuid, uuid[]) TO authenticated;

-- ── 3) Daily achievement de-duplication for recitation_entries ──
CREATE OR REPLACE FUNCTION public.entry_date(p_session_date date, p_created_at timestamptz)
RETURNS date
LANGUAGE sql
IMMUTABLE
AS $$
  SELECT COALESCE(p_session_date, (p_created_at AT TIME ZONE 'Asia/Riyadh')::date);
$$;

-- keep the earliest row per (student, day, surah) among original done entries
DELETE FROM recitation_entries a
USING recitation_entries b
WHERE a.status = 'done' AND a.recitation_type = 'original' AND a.surah_id IS NOT NULL
  AND b.status = 'done' AND b.recitation_type = 'original' AND b.surah_id IS NOT NULL
  AND a.student_id = b.student_id
  AND a.surah_id = b.surah_id
  AND public.entry_date(a.session_date, a.created_at) = public.entry_date(b.session_date, b.created_at)
  AND a.created_at > b.created_at;

CREATE UNIQUE INDEX IF NOT EXISTS recitation_entries_daily_unique
ON recitation_entries (
  student_id,
  surah_id,
  public.entry_date(session_date, created_at)
)
WHERE status = 'done' AND recitation_type = 'original' AND surah_id IS NOT NULL;
