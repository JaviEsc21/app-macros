-- ============================================================================
-- Migración inicial — App de Conteo de Macros y Control de Peso
-- Fuente: PROJECT_PLAN.md §2.1 (esquema), §2.2 (triggers), §2.4 (RLS)
-- ============================================================================

-- Extensiones necesarias
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";
CREATE EXTENSION IF NOT EXISTS "pgcrypto";

-- ============================================================
-- 1. PROFILES (perfil extendido sobre auth.users)
-- ============================================================
CREATE TABLE public.profiles (
    id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
    email TEXT NOT NULL,
    full_name TEXT,
    sex TEXT NOT NULL CHECK (sex IN ('male', 'female')), -- Requerido para Mifflin-St Jeor
    birth_date DATE NOT NULL,
    height_cm NUMERIC(5,2) NOT NULL CHECK (height_cm BETWEEN 50 AND 250),
    activity_level TEXT NOT NULL CHECK (activity_level IN (
        'sedentary', 'light', 'moderate', 'very', 'extra'
    )),
    goal TEXT NOT NULL CHECK (goal IN ('lose', 'maintain', 'gain')),
    target_weight_kg NUMERIC(5,2) CHECK (target_weight_kg > 0),
    macro_split JSONB NOT NULL DEFAULT '{"protein": 0.30, "carbs": 0.40, "fat": 0.30}'
        CHECK (macro_split::jsonb ->> 'protein' IS NOT NULL),
    garmin_user_id TEXT,           -- OAuth Garmin (v1: solo weight scope)
    garmin_access_token TEXT,      -- Guardar encriptado (pgcrypto / Vault)
    garmin_token_secret TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT chk_macro_split_sum CHECK (
        (macro_split->>'protein')::numeric +
        (macro_split->>'carbs')::numeric +
        (macro_split->>'fat')::numeric = 1.0
    )
);

-- Trigger updated_at automático
CREATE OR REPLACE FUNCTION public.update_updated_at_column()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER update_profiles_updated_at
    BEFORE UPDATE ON profiles
    FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

-- ============================================================
-- 2. FOODS (catálogo maestro: personal + caché Open Food Facts + OCR)
-- ============================================================
CREATE TABLE public.foods (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE,
        -- NULL = alimento de origen global (caché Open Food Facts compartible)
    source TEXT NOT NULL CHECK (source IN ('user', 'openfoodfacts', 'ocr')),
    external_id TEXT,             -- barcode si viene de OFF; NULL para user/ocr
    name TEXT NOT NULL,
    brand TEXT,
    serving_size_g NUMERIC(8,2) NOT NULL DEFAULT 100 CHECK (serving_size_g > 0),
    calories_kcal NUMERIC(7,2) NOT NULL CHECK (calories_kcal >= 0),
    protein_g NUMERIC(7,2) NOT NULL DEFAULT 0 CHECK (protein_g >= 0),
    carbs_g NUMERIC(7,2) NOT NULL DEFAULT 0 CHECK (carbs_g >= 0),
    fat_g NUMERIC(7,2) NOT NULL DEFAULT 0 CHECK (fat_g >= 0),
    fiber_g NUMERIC(7,2) NOT NULL DEFAULT 0 CHECK (fiber_g >= 0),
    sugar_g NUMERIC(7,2) NOT NULL DEFAULT 0 CHECK (sugar_g >= 0),
    sodium_mg NUMERIC(7,2) NOT NULL DEFAULT 0 CHECK (sodium_mg >= 0),
    image_url TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (source, external_id)  -- idempotencia de caché OFF por barcode
);

CREATE INDEX idx_foods_user_id ON foods(user_id);
CREATE INDEX idx_foods_external_id ON foods(external_id) WHERE external_id IS NOT NULL;
CREATE INDEX idx_foods_name_search ON foods USING gin(to_tsvector('spanish', name));

-- ============================================================
-- 3. DISHES (platillos/recetas privados del usuario)
-- ============================================================
CREATE TABLE public.dishes (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    name TEXT NOT NULL,
    description TEXT,
    servings INTEGER NOT NULL DEFAULT 1 CHECK (servings > 0),
    -- Totales del platillo completos (suma de TODOS los ingredientes).
    -- Materializados por trigger trigger_update_dish_totals
    total_calories_kcal NUMERIC(8,2) NOT NULL DEFAULT 0 CHECK (total_calories_kcal >= 0),
    total_protein_g NUMERIC(8,2) NOT NULL DEFAULT 0 CHECK (total_protein_g >= 0),
    total_carbs_g NUMERIC(8,2) NOT NULL DEFAULT 0 CHECK (total_carbs_g >= 0),
    total_fat_g NUMERIC(8,2) NOT NULL DEFAULT 0 CHECK (total_fat_g >= 0),
    total_fiber_g NUMERIC(8,2) NOT NULL DEFAULT 0 CHECK (total_fiber_g >= 0),
    total_sugar_g NUMERIC(8,2) NOT NULL DEFAULT 0 CHECK (total_sugar_g >= 0),
    total_sodium_mg NUMERIC(8,2) NOT NULL DEFAULT 0 CHECK (total_sodium_mg >= 0),
    image_url TEXT,
    is_favorite BOOLEAN NOT NULL DEFAULT FALSE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_dishes_user_id ON dishes(user_id);

-- ============================================================
-- 4. DISH_INGREDIENTS (unión platillo↔alimento con cantidad)
-- ============================================================
CREATE TABLE public.dish_ingredients (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    dish_id UUID NOT NULL REFERENCES dishes(id) ON DELETE CASCADE,
    food_id UUID NOT NULL REFERENCES foods(id) ON DELETE RESTRICT,
        -- RESTRICT: no permitir borrar un alimento usado en platillos.
        -- El frontend debe avisar y ofrecer desvincular primero.
    quantity_g NUMERIC(8,2) NOT NULL CHECK (quantity_g > 0),
    sort_order INTEGER NOT NULL DEFAULT 0,
    -- Macros del ingrediente YA ESCALADOS a quantity_g.
    -- Materializados por trigger BEFORE trigger_calc_ingredient_macros
    calc_calories_kcal NUMERIC(8,2) NOT NULL DEFAULT 0,
    calc_protein_g NUMERIC(8,2) NOT NULL DEFAULT 0,
    calc_carbs_g NUMERIC(8,2) NOT NULL DEFAULT 0,
    calc_fat_g NUMERIC(8,2) NOT NULL DEFAULT 0,
    calc_fiber_g NUMERIC(8,2) NOT NULL DEFAULT 0,
    calc_sugar_g NUMERIC(8,2) NOT NULL DEFAULT 0,
    calc_sodium_mg NUMERIC(8,2) NOT NULL DEFAULT 0,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_dish_ingredients_dish_id ON dish_ingredients(dish_id);
CREATE INDEX idx_dish_ingredients_food_id ON dish_ingredients(food_id);

-- ============================================================
-- 5. MEAL_LOGS (diario alimentario diario)
-- ============================================================
CREATE TABLE public.meal_logs (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    dish_id UUID REFERENCES dishes(id) ON DELETE SET NULL, -- NULL = alimento directo
    food_id UUID REFERENCES foods(id) ON DELETE SET NULL,  -- NULL = platillo
    meal_type TEXT NOT NULL CHECK (meal_type IN ('breakfast', 'lunch', 'dinner', 'snack')),
    quantity_g NUMERIC(8,2) NOT NULL DEFAULT 100 CHECK (quantity_g > 0),
    -- Snapshot de macros CONSUMIDOS al momento del log (inmutables ante ediciones futuras
    -- del alimento/platillo → exactitud histórica garantizada)
    logged_calories_kcal NUMERIC(8,2) NOT NULL CHECK (logged_calories_kcal >= 0),
    logged_protein_g NUMERIC(8,2) NOT NULL DEFAULT 0,
    logged_carbs_g NUMERIC(8,2) NOT NULL DEFAULT 0,
    logged_fat_g NUMERIC(8,2) NOT NULL DEFAULT 0,
    logged_date DATE NOT NULL DEFAULT CURRENT_DATE,  -- día calendario local
    logged_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT chk_food_or_dish CHECK (
        (dish_id IS NOT NULL AND food_id IS NULL) OR
        (dish_id IS NULL AND food_id IS NOT NULL)
    )
);

CREATE INDEX idx_meal_logs_user_date ON meal_logs(user_id, logged_date DESC);
CREATE INDEX idx_meal_logs_dish_id ON meal_logs(dish_id);
CREATE INDEX idx_meal_logs_food_id ON meal_logs(food_id);

-- ============================================================
-- 6. WEIGHT_LOGS (peso: manual + sincronizado desde Garmin)
-- ============================================================
CREATE TABLE public.weight_logs (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    weight_kg NUMERIC(5,2) NOT NULL CHECK (weight_kg BETWEEN 20 AND 300),
    source TEXT NOT NULL CHECK (source IN ('garmin', 'manual')),
    garmin_summary_id TEXT,       -- idempotencia de webhook Garmin
    garmin_timestamp TIMESTAMPTZ, -- timestamp original del dispositivo
    logged_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (user_id, garmin_summary_id)  -- evita duplicados por reintentos de webhook
);

CREATE INDEX idx_weight_logs_user_date ON weight_logs(user_id, logged_at DESC);

-- ============================================================
-- 7. DAILY_TARGETS (metas diarias — calculadas en FLUTTER, persistidas aquí)
-- ============================================================
CREATE TABLE public.daily_targets (
    user_id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
    target_calories_kcal INTEGER NOT NULL CHECK (target_calories_kcal BETWEEN 800 AND 6000),
    target_protein_g NUMERIC(6,2) NOT NULL CHECK (target_protein_g >= 0),
    target_carbs_g NUMERIC(6,2) NOT NULL CHECK (target_carbs_g >= 0),
    target_fat_g NUMERIC(6,2) NOT NULL CHECK (target_fat_g >= 0),
    bmr_kcal INTEGER NOT NULL,          -- Mifflin-St Jeor base, snapshot
    tdee_kcal INTEGER NOT NULL,         -- BMR × factor actividad, snapshot
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
-- Nota: se guardan snapshots (bmr/tdee) para trazabilidad y para recalcular
-- cuando cambie macro_split sin volver a pedir datos físicos.

-- ============================================================
-- 8. GARMIN_SYNC_LOG (auditoría de webhooks — decisión D5)
-- ============================================================
CREATE TABLE public.garmin_sync_log (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id UUID REFERENCES auth.users(id) ON DELETE SET NULL,
    summary_type TEXT NOT NULL,          -- v1: 'body_weight'. Futuro: steps/sleep/hr
    payload JSONB NOT NULL,              -- payload crudo para debug/reprocesado
    processed_ok BOOLEAN NOT NULL,
    error_message TEXT,
    received_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_garmin_sync_log_received ON garmin_sync_log(received_at DESC);

-- ============================================================
-- TRIGGER A: calcular macros escalados del ingrediente (BEFORE)
-- ============================================================
CREATE OR REPLACE FUNCTION public.calculate_ingredient_macros()
RETURNS TRIGGER AS $$
DECLARE
    f_serving NUMERIC;
    f_cal NUMERIC; f_prot NUMERIC; f_carb NUMERIC;
    f_fat NUMERIC; f_fiber NUMERIC; f_sugar NUMERIC; f_sodium NUMERIC;
BEGIN
    SELECT serving_size_g, calories_kcal, protein_g, carbs_g,
           fat_g, fiber_g, sugar_g, sodium_mg
    INTO f_serving, f_cal, f_prot, f_carb, f_fat, f_fiber, f_sugar, f_sodium
    FROM foods WHERE id = NEW.food_id;

    IF f_serving IS NULL THEN
        RAISE EXCEPTION 'food_id % no existe', NEW.food_id;
    END IF;

    NEW.calc_calories_kcal := ROUND((NEW.quantity_g / f_serving) * f_cal, 2);
    NEW.calc_protein_g     := ROUND((NEW.quantity_g / f_serving) * f_prot, 2);
    NEW.calc_carbs_g       := ROUND((NEW.quantity_g / f_serving) * f_carb, 2);
    NEW.calc_fat_g         := ROUND((NEW.quantity_g / f_serving) * f_fat, 2);
    NEW.calc_fiber_g       := ROUND((NEW.quantity_g / f_serving) * f_fiber, 2);
    NEW.calc_sugar_g       := ROUND((NEW.quantity_g / f_serving) * f_sugar, 2);
    NEW.calc_sodium_mg     := ROUND((NEW.quantity_g / f_serving) * f_sodium, 2);
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trigger_calc_ingredient_macros
BEFORE INSERT OR UPDATE OF food_id, quantity_g ON dish_ingredients
FOR EACH ROW EXECUTE FUNCTION calculate_ingredient_macros();

-- ============================================================
-- TRIGGER B: recalcular totales del platillo (AFTER)
-- ============================================================
CREATE OR REPLACE FUNCTION public.update_dish_totals()
RETURNS TRIGGER AS $$
DECLARE
    target_dish_id UUID := COALESCE(NEW.dish_id, OLD.dish_id);
BEGIN
    UPDATE dishes d
    SET
        total_calories_kcal = COALESCE(s.cal, 0),
        total_protein_g     = COALESCE(s.prot, 0),
        total_carbs_g       = COALESCE(s.carb, 0),
        total_fat_g         = COALESCE(s.fat, 0),
        total_fiber_g       = COALESCE(s.fiber, 0),
        total_sugar_g       = COALESCE(s.sugar, 0),
        total_sodium_mg     = COALESCE(s.sodium, 0),
        updated_at          = NOW()
    FROM (
        SELECT SUM(calc_calories_kcal) cal, SUM(calc_protein_g) prot,
               SUM(calc_carbs_g) carb, SUM(calc_fat_g) fat,
               SUM(calc_fiber_g) fiber, SUM(calc_sugar_g) sugar,
               SUM(calc_sodium_mg) sodium
        FROM dish_ingredients WHERE dish_id = target_dish_id
    ) s
    WHERE d.id = target_dish_id;
    RETURN COALESCE(NEW, OLD);
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trigger_update_dish_totals
AFTER INSERT OR UPDATE OR DELETE ON dish_ingredients
FOR EACH ROW EXECUTE FUNCTION update_dish_totals();

-- ============================================================
-- Row Level Security (RLS) — Obligatorio
-- ============================================================
ALTER TABLE profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE foods ENABLE ROW LEVEL SECURITY;
ALTER TABLE dishes ENABLE ROW LEVEL SECURITY;
ALTER TABLE dish_ingredients ENABLE ROW LEVEL SECURITY;
ALTER TABLE meal_logs ENABLE ROW LEVEL SECURITY;
ALTER TABLE weight_logs ENABLE ROW LEVEL SECURITY;
ALTER TABLE daily_targets ENABLE ROW LEVEL SECURITY;
ALTER TABLE garmin_sync_log ENABLE ROW LEVEL SECURITY;

-- Perfil: cada usuario solo accede al suyo
CREATE POLICY "users_own_profile" ON profiles
    FOR ALL USING (auth.uid() = id) WITH CHECK (auth.uid() = id);

-- Alimentos: propios + lectura de caché global (user_id IS NULL)
CREATE POLICY "foods_select" ON foods
    FOR SELECT USING (auth.uid() = user_id OR user_id IS NULL);
CREATE POLICY "foods_write" ON foods
    FOR INSERT WITH CHECK (auth.uid() = user_id);
CREATE POLICY "foods_update" ON foods
    FOR UPDATE USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);
CREATE POLICY "foods_delete" ON foods
    FOR DELETE USING (auth.uid() = user_id);

-- Platillos e ingredientes: estrictamente privados (decisión D7)
CREATE POLICY "dishes_all" ON dishes
    FOR ALL USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);

CREATE POLICY "dish_ingredients_all" ON dish_ingredients
    FOR ALL USING (
        EXISTS (SELECT 1 FROM dishes d WHERE d.id = dish_id AND d.user_id = auth.uid())
    );

-- Diario, peso, metas: privado
CREATE POLICY "meal_logs_all" ON meal_logs
    FOR ALL USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);
CREATE POLICY "weight_logs_all" ON weight_logs
    FOR ALL USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);
CREATE POLICY "daily_targets_all" ON daily_targets
    FOR ALL USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);

-- garmin_sync_log: solo escritura vía service_role (Edge Function). Lectura del dueño:
CREATE POLICY "garmin_log_read" ON garmin_sync_log
    FOR SELECT USING (auth.uid() = user_id);
