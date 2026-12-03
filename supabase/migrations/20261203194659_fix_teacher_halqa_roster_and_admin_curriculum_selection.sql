/*
# Fix teacher rosters and admin curriculum selection

1. Teacher roster persistence
- Updates `teacher_create_halqa` so every selected active student is actually
  assigned to the requesting teacher for the open session.
- If an older assignment exists for the same student and session, it is updated
  instead of silently ignored. Existing recitation history is preserved.

2. Admin curriculum selection
- Adds `admin_add_curriculum_by_juz_list`, allowing the manager to save several
  independently selected juz numbers in one curriculum.
- Adds `admin_add_curriculum_by_surah_range`, allowing the manager to save all
  complete surahs between a selected starting and ending surah.
- Both functions are admin-only and replace only the items inside the selected
  curriculum; they do not remove the curriculum record or student data.

3. Security
- New functions use SECURITY DEFINER with a fixed public search path.
- Execute access is restricted to signed-in users; each function verifies the
  caller is an administrator before changing curriculum data.
*/

CREATE OR REPLACE FUNCTION public.teacher_create_halqa(p_session_id uuid, p_student_ids uuid[])
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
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
$$;

REVOKE EXECUTE ON FUNCTION public.teacher_create_halqa(uuid, uuid[]) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.teacher_create_halqa(uuid, uuid[]) TO authenticated;

CREATE OR REPLACE FUNCTION public.admin_add_curriculum_by_juz_list(
  p_curriculum_id uuid,
  p_juz_numbers integer[]
)
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_count integer := 0;
  v_next_order integer := 1;
  v_juz_number integer;
  v_juz record;
  v_surah record;
  v_start_page integer;
  v_end_page integer;
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'ليس لديك صلاحية تعديل المقررات.';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.student_curricula WHERE id = p_curriculum_id) THEN
    RAISE EXCEPTION 'المقرر غير موجود.';
  END IF;
  IF p_juz_numbers IS NULL OR cardinality(p_juz_numbers) = 0 THEN
    RAISE EXCEPTION 'اختر جزءًا واحدًا على الأقل.';
  END IF;
  IF EXISTS (SELECT 1 FROM unnest(p_juz_numbers) n WHERE n < 1 OR n > 30) THEN
    RAISE EXCEPTION 'أرقام الأجزاء يجب أن تكون بين 1 و30.';
  END IF;

  DELETE FROM public.student_curriculum_items WHERE curriculum_id = p_curriculum_id;

  FOR v_juz_number IN
    SELECT DISTINCT n FROM unnest(p_juz_numbers) n ORDER BY n
  LOOP
    SELECT * INTO v_juz FROM public.quran_juz WHERE juz_number = v_juz_number;
    FOR v_surah IN
      SELECT id, surah_number, start_page, end_page
      FROM public.quran_surahs
      WHERE start_page <= v_juz.end_page AND end_page >= v_juz.start_page
      ORDER BY surah_number
    LOOP
      v_start_page := GREATEST(v_surah.start_page, v_juz.start_page);
      v_end_page := LEAST(v_surah.end_page, v_juz.end_page);
      INSERT INTO public.student_curriculum_items
        (curriculum_id, item_type, surah_id, juz_id, start_page, end_page, sort_order)
      VALUES (
        p_curriculum_id,
        CASE WHEN v_start_page = v_surah.start_page AND v_end_page = v_surah.end_page THEN 'surah' ELSE 'page_range' END,
        v_surah.id,
        v_juz.id,
        CASE WHEN v_start_page = v_surah.start_page AND v_end_page = v_surah.end_page THEN NULL ELSE v_start_page END,
        CASE WHEN v_start_page = v_surah.start_page AND v_end_page = v_surah.end_page THEN NULL ELSE v_end_page END,
        v_next_order
      );
      v_next_order := v_next_order + 1;
      v_count := v_count + 1;
    END LOOP;
  END LOOP;

  RETURN v_count;
END;
$$;

REVOKE EXECUTE ON FUNCTION public.admin_add_curriculum_by_juz_list(uuid, integer[]) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_add_curriculum_by_juz_list(uuid, integer[]) TO authenticated;

CREATE OR REPLACE FUNCTION public.admin_add_curriculum_by_surah_range(
  p_curriculum_id uuid,
  p_from_surah integer,
  p_to_surah integer
)
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_count integer := 0;
  v_surah record;
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'ليس لديك صلاحية تعديل المقررات.';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.student_curricula WHERE id = p_curriculum_id) THEN
    RAISE EXCEPTION 'المقرر غير موجود.';
  END IF;
  IF p_from_surah < 1 OR p_to_surah > 114 OR p_from_surah > p_to_surah THEN
    RAISE EXCEPTION 'نطاق السور غير صحيح.';
  END IF;

  DELETE FROM public.student_curriculum_items WHERE curriculum_id = p_curriculum_id;

  FOR v_surah IN
    SELECT id, surah_number
    FROM public.quran_surahs
    WHERE surah_number BETWEEN p_from_surah AND p_to_surah
    ORDER BY surah_number
  LOOP
    INSERT INTO public.student_curriculum_items
      (curriculum_id, item_type, surah_id, sort_order)
    VALUES (p_curriculum_id, 'surah', v_surah.id, v_surah.surah_number - p_from_surah + 1);
    v_count := v_count + 1;
  END LOOP;

  IF v_count = 0 THEN
    RAISE EXCEPTION 'لم يتم العثور على السور المطلوبة.';
  END IF;
  RETURN v_count;
END;
$$;

REVOKE EXECUTE ON FUNCTION public.admin_add_curriculum_by_surah_range(uuid, integer, integer) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_add_curriculum_by_surah_range(uuid, integer, integer) TO authenticated;
