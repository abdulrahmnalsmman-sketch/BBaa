REVOKE EXECUTE ON FUNCTION public.admin_assign_student(uuid, uuid) FROM PUBLIC, anon, authenticated, service_role;
DROP FUNCTION IF EXISTS public.admin_assign_student(uuid, uuid);