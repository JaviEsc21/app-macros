-- ============================================================
-- FIX: Otorgar permisos al rol authenticated en todas las tablas
-- La migración original solo creó RLS policies pero no GRANT base.
-- ============================================================

GRANT SELECT, INSERT, UPDATE, DELETE ON public.profiles TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.foods TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.dishes TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.dish_ingredients TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.meal_logs TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.weight_logs TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.daily_targets TO authenticated;
GRANT SELECT ON public.garmin_sync_log TO authenticated;
