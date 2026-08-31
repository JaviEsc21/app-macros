-- ============================================================================
-- Verificación de esquema: tablas, RLS, políticas, triggers e índices
-- Criterio de done 1.3: "Tablas, triggers y RLS verificados"
-- Ejecutar como superusuario (postgres) contra la BD local.
-- Sale con error si alguna aserción falla (usar con ON_ERROR_STOP=1).
-- ============================================================================

DO $$
DECLARE
    t TEXT;
    missing_tables TEXT[];
BEGIN
    ------------------------------------------------------------------
    -- 1. Las 8 tablas existen
    ------------------------------------------------------------------
    FOREACH t IN ARRAY ARRAY[
        'profiles', 'foods', 'dishes', 'dish_ingredients',
        'meal_logs', 'weight_logs', 'daily_targets', 'garmin_sync_log',
        'burn_logs'
    ] LOOP
        IF NOT EXISTS (
            SELECT 1 FROM information_schema.tables
            WHERE table_schema = 'public' AND table_name = t
        ) THEN
            missing_tables := missing_tables || t;
        END IF;
    END LOOP;

    IF array_length(missing_tables, 1) IS NOT NULL THEN
        RAISE EXCEPTION 'FALTAN TABLAS: %', missing_tables;
    END IF;

    ------------------------------------------------------------------
    -- 2. RLS habilitado en TODAS las tablas (§5 Seguridad)
    ------------------------------------------------------------------
    FOR t IN
        SELECT c.relname FROM pg_class c
        JOIN pg_namespace n ON n.oid = c.relnamespace
        WHERE n.nspname = 'public' AND c.relkind = 'r'
          AND c.relname IN ('profiles','foods','dishes','dish_ingredients',
                            'meal_logs','weight_logs','daily_targets','garmin_sync_log',
                            'burn_logs')
          AND NOT c.relrowsecurity
    LOOP
        RAISE EXCEPTION 'RLS NO HABILITADO EN: %', t;
    END LOOP;

    ------------------------------------------------------------------
    -- 3. Políticas RLS presentes (nombres exactos del plan §2.4)
    ------------------------------------------------------------------
    IF (SELECT COUNT(*) FROM pg_policies
        WHERE schemaname = 'public') <> 12 THEN
        RAISE EXCEPTION 'Se esperaban 12 políticas RLS, hay %',
            (SELECT COUNT(*) FROM pg_policies WHERE schemaname = 'public');
    END IF;

    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='profiles'       AND policyname='users_own_profile')
    OR NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='foods'         AND policyname='foods_select')
    OR NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='foods'         AND policyname='foods_write')
    OR NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='foods'         AND policyname='foods_update')
    OR NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='foods'         AND policyname='foods_delete')
    OR NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='dishes'        AND policyname='dishes_all')
    OR NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='dish_ingredients' AND policyname='dish_ingredients_all')
    OR NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='meal_logs'     AND policyname='meal_logs_all')
    OR NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='weight_logs'   AND policyname='weight_logs_all')
    OR NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='daily_targets' AND policyname='daily_targets_all')
    OR NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='garmin_sync_log'  AND policyname='garmin_log_read')
    OR NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='burn_logs'     AND policyname='burn_logs_all') THEN
        RAISE EXCEPTION 'Faltan políticas RLS esperadas';
    END IF;

    ------------------------------------------------------------------
    -- 4. Triggers de negocio presentes (§2.2)
    ------------------------------------------------------------------
    IF NOT EXISTS (SELECT 1 FROM information_schema.triggers
                   WHERE trigger_name = 'update_profiles_updated_at'
                     AND event_object_table = 'profiles') THEN
        RAISE EXCEPTION 'Falta trigger update_profiles_updated_at';
    END IF;

    IF NOT EXISTS (SELECT 1 FROM information_schema.triggers
                   WHERE trigger_name = 'trigger_calc_ingredient_macros'
                     AND event_object_table = 'dish_ingredients') THEN
        RAISE EXCEPTION 'Falta trigger trigger_calc_ingredient_macros';
    END IF;

    IF NOT EXISTS (SELECT 1 FROM information_schema.triggers
                   WHERE trigger_name = 'trigger_update_dish_totals'
                     AND event_object_table = 'dish_ingredients') THEN
        RAISE EXCEPTION 'Falta trigger trigger_update_dish_totals';
    END IF;

    IF NOT EXISTS (SELECT 1 FROM information_schema.triggers
                   WHERE trigger_name = 'update_burn_logs_updated_at'
                     AND event_object_table = 'burn_logs') THEN
        RAISE EXCEPTION 'Falta trigger update_burn_logs_updated_at';
    END IF;

    ------------------------------------------------------------------
    -- 5. Índices clave (búsqueda GIN español, compuestos, únicos)
    ------------------------------------------------------------------
    IF NOT EXISTS (SELECT 1 FROM pg_indexes
                   WHERE schemaname='public' AND indexname='idx_foods_name_search'
                     AND indexdef LIKE '%gin%') THEN
        RAISE EXCEPTION 'Falta índice GIN idx_foods_name_search';
    END IF;

    IF NOT EXISTS (SELECT 1 FROM pg_indexes WHERE schemaname='public' AND indexname='idx_meal_logs_user_date')
    OR NOT EXISTS (SELECT 1 FROM pg_indexes WHERE schemaname='public' AND indexname='idx_weight_logs_user_date')
    OR NOT EXISTS (SELECT 1 FROM pg_indexes WHERE schemaname='public' AND indexname='idx_foods_external_id') THEN
        RAISE EXCEPTION 'Faltan índices esperados';
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conname = 'weight_logs_user_id_garmin_summary_id_key'
    ) THEN
        RAISE EXCEPTION 'Falta UNIQUE idempotencia weight_logs(user_id, garmin_summary_id)';
    END IF;

    ------------------------------------------------------------------
    -- 6. Contrato burn_logs (decisión D8: un valor por día y usuario)
    ------------------------------------------------------------------
    -- Nota: en la UNIQUE (user_id, garmin_summary_id), un valor NULL no
    -- colisiona con otros NULL (en Postgres NULL != NULL), así que los
    -- registros manuales (garmin_summary_id IS NULL) no bloquean entre sí.
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conname = 'burn_logs_user_id_logged_date_key'
    ) THEN
        RAISE EXCEPTION 'Falta UNIQUE burn_logs(user_id, logged_date) — uno por día';
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conname = 'burn_logs_user_id_garmin_summary_id_key'
    ) THEN
        RAISE EXCEPTION 'Falta UNIQUE idempotencia burn_logs(user_id, garmin_summary_id)';
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conname = 'burn_logs_calories_kcal_check'
    ) THEN
        RAISE EXCEPTION 'Falta CHECK burn_logs calories_kcal 0..10000';
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conname = 'burn_logs_source_check'
    ) THEN
        RAISE EXCEPTION 'Falta CHECK burn_logs source IN (manual, garmin)';
    END IF;

    RAISE NOTICE 'OK: esquema verificado (tablas, RLS, 12 politicas, triggers, indices)';
END $$;
