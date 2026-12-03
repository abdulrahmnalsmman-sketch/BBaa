-- Remove the legacy admin student-to-teacher distribution mechanism.
-- Students are only attached to a halqa by the teacher (teacher_create_halqa).

REVOKE EXECUTE ON FUNCTION public.admin_assign_student_to_teacher(uuid, uuid, uuid) FROM PUBLIC, anon, authenticated, service_role;
REVOKE EXECUTE ON FUNCTION public.admin_unassign_student(uuid, uuid) FROM PUBLIC, anon, authenticated, service_role;

DROP FUNCTION IF EXISTS public.admin_assign_student_to_teacher(uuid, uuid, uuid);
DROP FUNCTION IF EXISTS public.admin_unassign_student(uuid, uuid);