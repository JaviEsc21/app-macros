# PROJECT_PLAN.md — App de Conteo de Macros y Control de Peso

> **Documento maestro de planificación y arquitectura.**
> Última actualización: 2026-10-25
> **Estado actualizado (2026-10-25):** Garmin habilitó la API Personal oficial para uso propio. En progreso: importación manual de pesajes desde Flutter (`GarminPersonalApiService`), con clave guardada en almacenamiento seguro local y lecturas idempotentes a `weight_logs`. La clave se valida antes de guardarse, los pesajes se convierten de gramos a kg y el lote informa resultados parciales. La API Personal usa consultas pull y no requiere alta empresarial; el flujo anterior de webhook/OAuth Health API queda como arquitectura histórica y no es el camino de esta integración. La compilación/instalación en teléfono queda pendiente: Docker Desktop no estaba activo y no se generó un APK nuevo. El resto del resumen de implementación corresponde al cierre del 2026-09-16.

---

## 📋 Registro de Decisiones (Decision Log)

Todas las decisiones de producto fueron confirmadas explícitamente por el usuario.
**Cualquier agente que trabaje en este proyecto debe respetarlas sin excepción.**

| # | Tema | Decisión | Implicación técnica |
|---|------|----------|---------------------|
| D1 | Idioma | **Solo español** | Parser OCR con regex en español, `to_tsvector('spanish')`, UI sin i18n |
| D2 | Coste | **Gratis, uso personal** | Supabase Free Tier (500MB DB, 2GB bandwidth) — suficiente |
| D3 | Macros objetivo | **Proteína y grasa en g/kg de peso corporal** (proteína: 1.6–2.2, grasa: 0.8–1.0). Carbos se calculan restando del total de kcal. Default: 2.0 g/kg prot, 1.0 g/kg grasa | Sliders de g/kg en onboarding; carbs calculados automáticamente (UI con candado) |
| D4 | Motor de cálculo | **Client-side (Flutter)** para feedback instantáneo + sync del resultado a `daily_targets` | No depender de triggers SQL para el cálculo de metas |
| D5 | Garmin | **Solo peso en v1**, pero arquitectura preparada para extender a pasos/sueño/FC | Edge Function genérica por `summary_type`, tabla de auditoría |
| D6 | Monetización | **Ninguna** | Sin paywalls, sin tablas de suscripción |
| D7 | Social | **No compartir platillos** — todo privado | Sin `is_public`, sin tablas de sharing, RLS estricto por usuario |
| D8 | Calorías gastadas/día | **En alcance; fuente MANUAL activa + Garmin Personal API en integración para uso propio**. Un valor total por día/usuario, editable (upsert). Balance: `restantes = meta − ingeridas + gastadas` | Tabla `burn_logs` (`UNIQUE(user_id, logged_date)`, CHECK 0–10000, `source` manual/garmin, `garmin_summary_id` listo). UI: fila "Calorías gastadas" integrada en la tarjeta de resumen del Diario (sin bloque separado). Migración `20260830000000_add_burn_logs.sql` |
| D9 | iOS deep-link `appmacros://garmin/callback` | **FUERA DE ALCANCE** — el usuario solo usa Android. El intent-filter Android ya funciona; el URI scheme iOS (`CFBundleURLTypes` en Info.plist) NO se implementa | Sin configuración iOS. Anotado en Fase 5 (§8.3e, tarea 5.4): "no aplica" mientras no haya dispositivo iOS |
| D10 | Privacidad del repo | **Solo uso personal (2026-09-16)** — el repositorio NO se hará público, la app la usa únicamente el usuario | Reafirma D2. **H4 RESUELTO por decisión**: el secret de FatSecret en `api_config.dart` (cliente) queda aceptado — no se moverá a variables de entorno ni se añadirá CI remoto. Sin remoto GitHub; el workflow local de CI sigue disponible pero no es prioritario |

---

## 1. Visión General de la Arquitectura

### 1.1 Diagrama de Flujo de Datos

```
┌─────────────────┐     ┌──────────────────┐     ┌─────────────────────┐
│   Flutter App   │────▶│    Supabase      │◀───▶│  PostgreSQL DB      │
│  (Frontend)     │     │  (Backend/BaaS)  │     │  (Datos Relacionales)│
└────────┬────────┘     └────────┬─────────┘     └─────────────────────┘
         │                       │
         │              ┌────────┴────────┐
         │              │  Auth (GoTrue)  │
         │              │  Realtime       │
         │              │  Storage        │
         │              │  Edge Functions │
         │              └────────┬────────┘
         │                       │
         ▼                       ▼
┌─────────────────┐     ┌──────────────────┐
│ Google ML Kit   │     │ Open Food Facts  │
│ (On-Device OCR) │     │   REST API       │
└─────────────────┘     └──────────────────┘
                                 ▲
                     ┌───────────┴───────┐
                     │  Garmin Health    │
                     │  Webhook API      │──▶ Edge Function /garmin/webhook
                     └───────────────────┘
```

### 1.2 Patrones de Comunicación

| Componente | Patrón | Detalles |
|------------|--------|----------|
| Flutter → Supabase | **Direct SDK** | `supabase_flutter` para Auth, DB, Realtime, Storage |
| Flutter → ML Kit | **Local/On-Device** | `google_mlkit_text_recognition` — cero latencia de red, funciona offline |
| Flutter → OpenFoodFacts | **HTTP/REST** | GET `/api/v0/product/{barcode}.json` (rate limit público: ~100 req/min) |
| Garmin → Supabase | **Webhook (Push)** | Edge Function pública `/garmin/webhook`, valida firma HMAC-SHA256 |
| Supabase → Flutter | **Realtime** | Suscripción a cambios en `weight_logs` para UI reactiva |

### 1.3 Decisiones Críticas de Arquitectura

1. **OCR On-Device (ML Kit)**: Sin costes de API cloud, funciona offline, latencia ~200ms. Trade-off: bundle +20MB.
2. **Supabase Edge Functions para Garmin**: Reciben webhooks, validan firma HMAC, escriben en `weight_logs`, disparan Realtime. Cero lógica de negocio en Flutter para esto.
3. **Open Food Facts como complemento del OCR**: Si el OCR falla o el usuario prefiere escanear código de barras, se consulta la API pública y se cachea el resultado en `foods`.
4. **Single Source of Truth**: Supabase PostgreSQL. Flutter es cliente ligero con caché local (Hive) solo para UX offline.
5. **Cálculo de metas calóricas/macros**: Se hace en **Flutter** (D4) para UX instantánea al mover sliders; el resultado se persiste en `daily_targets`. La BD solo valida rangos, no recalcula.

### 1.4 Stack Tecnológico Confirmado

| Capa | Tecnología |
|------|-----------|
| Frontend | Flutter (Dart), Material 3 |
| Backend / DB | Supabase (PostgreSQL 15 + GoTrue Auth + Realtime + Storage + Edge Functions Deno) |
| OCR | Google ML Kit Text Recognition v2 (on-device) |
| Escáner código barras | `mobile_scanner` |
| API externa alimentos | Open Food Facts v0 |
| Wearables | Garmin Health API (webhooks push, OAuth 1.0a) |
| Estado Flutter | Riverpod (recomendado) |
| Modelos | `freezed` + `json_serializable` |
| Caché offline | Hive |

---

## 2. Diseño de la Base de Datos (PostgreSQL / Supabase)

> ⚠️ **Nota de implementación**: El esquema definitivo usa **triggers BEFORE** para materializar
> macros de ingredientes (no columnas GENERATED con subconsultas). Ver §2.3 "Análisis crítico".

### 2.1 Esquema Relacional Completo

```sql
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
    macro_split JSONB NOT NULL DEFAULT '{"protein_g_per_kg": 2.0, "fat_g_per_kg": 1.0}'
        CHECK (
            (macro_split->>'protein_g_per_kg') IS NOT NULL AND
            (macro_split->>'fat_g_per_kg') IS NOT NULL
        ),
    garmin_user_id TEXT,           -- OAuth Garmin (v1: solo weight scope)
    garmin_access_token TEXT,      -- Guardar encriptado (pgcrypto / Vault)
    garmin_token_secret TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Trigger updated_at automático
CREATE OR REPLACE FUNCTION update_updated_at_column()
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
    -- Materializados por trigger trigger_update_dish_totals (ver §2.2)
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
    -- Materializados por trigger BEFORE trigger_calc_ingredient_macros (ver §2.3)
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
```

> **Añadido (2026-08-30, decisión D8): tabla `public.burn_logs`** — calorías gastadas del día (1 valor por día y usuario: `UNIQUE(user_id, logged_date)`; CHECK `calories_kcal BETWEEN 0 AND 10000`; CHECK `source IN ('manual','garmin')`; `garmin_summary_id` para idempotencia Garmin futura; trigger `update_burn_logs_updated_at`; RLS `burn_logs_all` + GRANT). Migración `20260830000000_add_burn_logs.sql`. Ver §8.3f.

### 2.2 Triggers de Negocio

```sql
-- ============================================================
-- TRIGGER A: calcular macros escalados del ingrediente (BEFORE)
-- ============================================================
CREATE OR REPLACE FUNCTION calculate_ingredient_macros()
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
CREATE OR REPLACE FUNCTION update_dish_totals()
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
```

### 2.3 🔍 Análisis Crítico: Cuello de Botella Detectado y Solución Aplicada

**Problema detectado en el diseño inicial**: usar columnas `GENERATED ALWAYS AS (...) STORED`
con subconsultas a `foods` dentro de `dish_ingredients`:
1. Cada INSERT/UPDATE ejecutaba 4–7 subconsultas contra `foods` (una por columna generada).
2. El trigger `AFTER` agregaba sobre columnas generadas que ya habían requerido esas subconsultas → doble trabajo.
3. PostgreSQL no permite subconsultas correlacionadas en columnas generadas en versiones antiguas → fragilidad.

**Solución aplicada (ya integrada arriba)**:
- Columnas `calc_*` son columnas normales `NOT NULL DEFAULT 0`.
- Un único trigger `BEFORE INSERT OR UPDATE` lee `foods` **una sola vez** (`SELECT ... INTO`) y materializa todos los macros escalados.
- El trigger `AFTER` suma columnas ya materializadas (sin subconsultas por fila).

**Ventaja adicional**: si el usuario edita los macros de un alimento base, los platillos existentes NO cambian retroactivamente salvo que se re-edite el ingrediente — comportamiento coherente con el snapshot inmutable de `meal_logs`.

### 2.4 Row Level Security (RLS) — Obligatorio

```sql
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
```

---

## 3. Flujos de Usuario Críticos (User Journeys)

### Flujo A — Onboarding y cálculo Mifflin-St Jeor

```mermaid
sequenceDiagram
    participant U as Usuario
    participant F as Flutter
    participant S as Supabase

    U->>F: Primera apertura
    F->>U: Welcome + formulario multi-step:<br/>sexo, fecha nacimiento, altura,<br/>peso actual, nivel actividad,<br/>objetivo (perder/mantener/ganar),<br/>distribución de macros (sliders P/C/F)
    U->>F: Confirma
    F->>F: Cálculo INSTANTÁNEO en Dart:<br/>BMR (Mifflin-St Jeor) → TDEE → kcal objetivo → gramos P/C/F
    U->>F: Revisa resumen editable
    F->>S: supabase.auth.signUp(email, password)
    S-->>F: session JWT
    F->>S: INSERT profiles + daily_targets (snapshots bmr/tdee)
    S-->>F: OK
    F->>U: Dashboard con meta diaria
```

**Implementación de referencia (Dart):**

```dart
enum Sex { male, female }

enum ActivityLevel { sedentary(1.2), light(1.375), moderate(1.55), veryActive(1.725), extra(1.9); 
  const ActivityLevel(this.factor); final double factor; }

double calculateBMR({required Sex sex, required double weightKg,
    required double heightCm, required int age}) {
  final base = 10 * weightKg + 6.25 * heightCm - 5 * age;
  return sex == Sex.male ? base + 5 : base - 161;
}

double calculateTDEE(double bmr, ActivityLevel level) => bmr * level.factor;

int calculateTargetKcal(double tdee, Goal goal) => switch (goal) {
  Goal.lose     => (tdee - 500).round(),   // ≈ −0.5 kg/semana
  Goal.maintain => tdee.round(),
  Goal.gain     => (tdee + 300).round(),
};
```

**Validaciones obligatorias:**
- Sliders de macros deben sumar **exactamente 100%** antes de guardar (constraint ya existe en BD).
- Edad ≥ 18 años (fórmula no válida para menores sin supervisión médica).

### Flujo B — Escaneo OCR de etiqueta → parseo → guardado

```mermaid
sequenceDiagram
    participant U as Usuario
    participant F as Flutter
    participant ML as ML Kit (on-device)
    participant S as Supabase
    participant OF as Open Food Facts

    U->>F: Botón "Escanear etiqueta"
    F->>ML: InputImage (cámara o galería)
    ML-->>F: RecognizedText (bloques/líneas)
    F->>F: OcrNutritionParser (regex español)
    alt Parseo exitoso (kcal + P + C + G + tamaño ración)
        F->>U: Preview EDITABLE "¿Guardar?"
        U->>F: Confirma / corrige valores
        F->>S: INSERT foods (source='ocr')
    else Parseo incompleto
        F->>U: "No pude leer todo. ¿Escanea código de barras?"
        U->>F: Escanea barcode
        F->>OF: GET /api/v0/product/{barcode}.json
        OF-->>F: nutriments
        F->>S: INSERT foods (source='openfoodfacts', external_id=barcode)<br/>ON CONFLICT DO NOTHING → reutiliza caché
    end
    S-->>F: food_id
    F->>U: Alimento disponible en catálogo personal
```

**Parser OCR — regex en español (decisión D1):**

```dart
class OcrNutritionParser {
  static final _patterns = {
    'energy_kcal': RegExp(
        r'(?:valor\s+energ[eé]tico|energ[ií]a|calor[ií]as?)\D{0,15}(\d+[.,]?\d*)\s*kcal',
        multiLine: true, caseSensitive: false),
    'energy_kj': RegExp(r'(\d+[.,]?\d*)\s*kj', multiLine: true, caseSensitive: false),
    'protein': RegExp(r'(?:prote[ií]nas?|prote\u00ednas)\D{0,10}(\d+[.,]?\d*)\s*g',
        multiLine: true, caseSensitive: false),
    'carbs': RegExp(r'(?:hidratos?\s+de\s+carbono|carbohidratos?)\D{0,10}(\d+[.,]?\d*)\s*g',
        multiLine: true, caseSensitive: false),
    'sugar': RegExp(r'de\s+(?:los\s+cuales\s+)?az[úu]cares\D{0,10}(\d+[.,]?\d*)\s*g',
        multiLine: true, caseSensitive: false),
    'fat': RegExp(r'(?:grasas?|l[ií]pidos?)\D{0,10}(\d+[.,]?\d*)\s*g',
        multiLine: true, caseSensitive: false),
    'fiber': RegExp(r'fibra\D{0,10}(\d+[.,]?\d*)\s*g', multiLine: true, caseSensitive: false),
    'sodium': RegExp(r'(?:sal|sodio)\D{0,10}(\d+[.,]?\d*)\s*(mg|g)',
        multiLine: true, caseSensitive: false),
    'serving': RegExp(r'(?:porci[oó]n|ración)\D{0,10}(\d+[.,]?\d*)\s*g',
        multiLine: true, caseSensitive: false),
  };
  // Normaliza SIEMPRE a "por 100 g" antes de guardar.
  // Regla de oro: si faltan kcal O protein/carbs/fat O serving → parseo fallido → fallback OFF.
}
```

**Regla de calidad**: el usuario SIEMPRE ve preview editable antes de guardar. Nunca guardar silenciosamente datos dudosos.

### Flujo C — Creación de platillo y suma automática de macros

```mermaid
sequenceDiagram
    participant U as Usuario
    participant F as Flutter
    participant S as Supabase

    U->>F: "Nuevo Platillo": nombre, nº raciones
    loop Por cada ingrediente
        U->>F: Busca alimento (personal + caché OFF)
        F->>S: SELECT foods WHERE user_id=me OR user_id IS NULL
        U->>F: Selecciona + indica gramos
        F->>F: Cálculo local optimista (UI instantánea)
        F->>S: INSERT dish_ingredients(dish_id, food_id, quantity_g)
        Note over S: Trigger BEFORE: materializa calc_*<br/>Trigger AFTER: recalcula dishes.totals
        S-->>F: fila con macros calculados (fuente de verdad)
        F->>U: Resumen actualizado (totales y por ración)
    end
    U->>F: Guardar
    F->>S: Verificación GET dishes (totales servidor)
    F->>U: Platillo listo para el diario
```

**Reglas del motor de platillos:**
1. La UI calcula localmente para respuesta instantánea, pero **el valor mostrado tras guardar es el del servidor** (triggers = fuente de verdad).
2. `foods` referenciados por ingredientes tienen `ON DELETE RESTRICT`: para borrar un alimento en uso, primero hay que quitarlo de sus platillos (el frontend debe guiar esto).
3. Los totales del platillo son para TODO el platillo; "por ración" = total ÷ `servings`.
4. Al registrar un platillo en el diario, se copian los macros al snapshot de `meal_logs` (inmutable).

---

## 4. Roadmap de Implementación por Fases

> Guía operativa para agentes programadores. Cada fase tiene criterios de done verificables.

### Fase 1 — Setup del entorno y Base de Datos (semanas 1–2)

| # | Tarea | Criterio de done |
|---|-------|------------------|
| 1.1 | Repo Flutter (`flutter create`) + estructura de carpetas feature-first | Proyecto compila en Android/iOS |
| 1.2 | Proyecto Supabase + CLI local (`supabase init/start`) | Studio local accesible |
| 1.3 | Migración SQL completa (§2.1 + §2.2 + §2.4) | Tablas, triggers y RLS verificados en Studio |
| 1.4 | Tests SQL de triggers (insert/update/delete ingrediente → totales correctos) | pgTAP o script de verificación verde |
| 1.5 | Dependencias core: `supabase_flutter`, `flutter_riverpod`, `freezed`, `hive` | `flutter pub get` OK |
| 1.6 | CI básico: `flutter analyze` + `flutter test` en PR | Pipeline verde |

### Fase 2 — Autenticación y Onboarding UI (semanas 3–4)

| # | Tarea | Estado | Notas |
|---|-------|--------|-------|
| 2.1 | Auth email/password (+ recuperación contraseña) | ✅ | Login, register, forgot password conectados a Supabase. Errores visibles en UI |
| 2.2 | Formulario onboarding multi-step con validaciones | ✅ | 4 pasos: sexo/fecha, medidas, actividad/objetivo, macros |
| 2.3 | Motor Mifflin-St Jeor en Dart + tests unitarios | ✅ | 19 tests pasando. Cálculo BMR → TDEE → target kcal → macros |
| 2.4 | Macros por g/kg (proteína + grasa fijas, carbs calculados) | ✅ | Sliders 1.0–3.0 g/kg prot, 0.5–1.5 g/kg grasa. Card de resumen + presets. Carbs con candado |
| 2.5 | Persistencia profiles + daily_targets en Supabase | ✅ | Onboarding guarda perfil + metas. Migraciones: GRANT permisos + fix macro_split constraint |
| 2.6 | Sesión persistente + auto-login + logout | ✅ | Auth listener en AppMacros (ConsumerStatefulWidget), signOut en settings |

### Fase 3 — Módulo OCR y Open Food Facts (semanas 5–7)

| # | Tarea | Criterio de done |
|---|-------|------------------|
| 3.1 | Integración `google_mlkit_text_recognition` + cámara | Texto reconocido < 2 s en dispositivo medio |
| 3.2 | `OcrNutritionParser` con regex español + tests con 10 etiquetas reales | ≥ 80% éxito en set de prueba |
| 3.3 | UI escáner con overlay guía + flash + galería | UX fluida |
| 3.4 | Preview editable pre-guardado | Usuario siempre puede corregir |
| 3.5 | Escáner barcode + cliente OFF con caché en `foods` | Barcode repetido NO duplica filas (UNIQUE) |
| 3.6 | Búsqueda typeahead unificada (personal + OFF) con debounce | Resultados < 300 ms percibidos |

### Fase 4 — Lógica de Platillos e Ingredientes (semanas 8–10)

| # | Tarea | Criterio de done |
|---|-------|------------------|
| 4.1 | CRUD platillos + selector de ingredientes con cantidades | ✅ Completado — DishRepository CRUD, DishFormScreen (buscar alimentos + gramos), DishDetailScreen (macros totales + por ración), DishesScreen (lista con favoritos), bottom nav "Platillos" |
| 4.2 | Cálculo optimista local + reconciliación con totales del servidor | Pendiente — Macros se calculan en BD por triggers, falta cálculo optimista en Flutter para UX instantánea |
| 4.3 | Vista detalle: toggle total ↔ por ración | Pendiente — Ya muestra ambos (totales + por ración si servings > 1), falta toggle interactivo |
| 4.4 | Favoritos + duplicar platillo | ✅ Completado — `toggleFavorite()` y `duplicateDish()` en DishRepository. UI con botón favorito y popup menú duplicar/eliminar |
| 4.5 | Protección borrado de `foods` en uso (RESTRICT + guía UX) | Pendiente — DB ya tiene RESTRICT en `dish_ingredients.food_id`, falta mensaje UX claro |
| 4.6 | Diario alimentario: 4 comidas, add food/dish, resumen vs metas, navegación por fecha | ✅ Completado — `MealLogRepository` + modelos `MealEntry`/`DayDiary` + `DiaryScreen` real con `AddEntrySheet` y providers Riverpod. Tabla `meal_logs`, snapshot inmutable, RLS |
| 4.7 | Tests widget de pantallas críticas + tests de integración Flujos A/B/C | Pendiente — 38/38 tests pasando, faltan tests de Fase 4 |

### Fase 5 — Integración Garmin Health (semanas 11–13)

| # | Tarea | Criterio de done | Estado |
|---|-------|------------------|--------|
| 5.1 | Alta en Garmin Developer Program (Health API) | Client ID/Secret obtenidos | ⬜ EXTERNO — requiere el usuario |
| 5.2 | Edge Function `garmin-webhook`: validación HMAC-SHA256 + idempotencia por `summary_id` | Payload inválido rechazado 401; duplicado ignorado | 🟡 Código ✅ (validación configurable: HMAC exigente por defecto; confirmar esquema real con credenciales) |
| 5.3 | Persistencia en `weight_logs` + registro en `garmin_sync_log` (payload crudo, decisión D5) | Auditoría visible en tabla | 🟡 Código ✅ en webhook; falta probar contra BD real (`supabase start`) |
| 5.4 | OAuth Garmin desde Flutter (deep link / webview) + tokens cifrados en BD | Token nunca en logs ni en cliente plano | 🟡 Código ✅ (OAuth 2.0 + PKCE, tokens solo en servidor por RLS del dueño); falta credenciales reales + endpoint público |
| 5.5 | Realtime: nueva pesaje → UI actualiza peso actual + gráfica 30 días (`fl_chart`) | Latencia < 2 s desde webhook | ✅ Código + tests; latencia real pendiente de live test |
| 5.6 | Manejo de errores: token expirado, rate limit, reintento | Errores visibles al usuario, retry seguro | 🟡 Código ✅ (UI de error+Reintentar, refresh en EF); 429/invalid_grant mapeados |

**Nota de implementación (revisión del Planner, 2026-08-27)**: el plan original asumía **OAuth 1.0a** (columna `garmin_token_secret`) y **firma HMAC obligatoria** — la investigación de 2026 indica que Garmin retiró OAuth 1.0a (ahora **OAuth 2.0 + PKCE**, `garmin_token_secret` reutilizada para `refresh_token` rotativo) y que no documenta esquema de firma HMAC en webhooks entrantes (la seguridad se apoya en HTTPS + `userId` conocido). El código quedó **configurable/defensivo**; la confirmación final queda para el Frente 3 con credenciales reales.

**Preparado para futuro** (no implementar aún): ampliar switch por `summary_type` en la Edge Function y añadir columnas/tablas para steps, sleep, heart rate sin romper lo existente.

---

## 5. Consideraciones Técnicas Transversales

### Seguridad
- RLS activo en **todas** las tablas (§2.4).
- Tokens Garmin cifrados (pgcrypto o Supabase Vault); jamás en plaintext ni en logs.
- Validación HMAC obligatoria en webhook; rechazar con 401 cualquier payload sin firma válida.
- `anon key` solo con RLS; operaciones privilegiadas exclusivamente via `service_role` dentro de Edge Functions.

### Offline-first (Flutter)
- Caché Hive de catálogo de alimentos y platillos frecuentes.
- Outbox pattern para logs de comidas creados sin conexión (sync posterior).
- Resolución de conflictos: server-wins para peso; client-wins por timestamp para meal_logs.

### Performance
- Índices compuestos `(user_id, logged_date)` y `(user_id, logged_at DESC)` ya definidos.
- Paginación cursor-based en historiales.
- Compresión de imágenes antes de subir a Storage.

### Presupuesto Free Tier (uso personal — decisión D2)

| Recurso | Límite Free | Estimado uso personal | OK |
|---------|-------------|----------------------|----|
| DB Size | 500 MB | ~50 MB (años de logs) | ✅ |
| Bandwidth | 2 GB/mes | ~100 MB/mes | ✅ |
| Edge Functions | 500K invocaciones/mes | ~10K/mes | ✅ |
| Realtime | 200 conexiones concurrentes | 1 | ✅ |
| Auth MAU | 50K | 1 | ✅ |

### Estrategia de Testing

| Nivel | Herramienta | Objetivo |
|-------|-------------|----------|
| Unit (Dart) | `flutter_test` + `mocktail` | Parser OCR, Mifflin-St Jeor, DishCalculator (≥80% cobertura) |
| Widget | `flutter_test` | Onboarding, Scanner, DishForm, Diary |
| Integración | `integration_test` + Supabase local | Flujos A/B/C end-to-end |
| Base de datos | pgTAP / scripts SQL | Triggers, constraints, políticas RLS |

---

## 6. Preguntas Abiertas — RESUELTAS

Histórico de las preguntas planteadas durante la planificación y su resolución:

| Pregunta | Respuesta | Ref. decisión |
|----------|-----------|---------------|
| ¿Idioma? | Solo español | D1 |
| ¿Monetización/coste? | Gratis, uso personal, Free Tier | D2 |
| ¿Metas de macros fijas o configurables? | Configurables por g/kg de peso: proteína 1.6–2.2, grasa 0.8–1.0. Default: 2.0/1.0 | D3 |
| ¿Dónde se calculan las metas? | En Flutter (client-side) + persistencia en `daily_targets` | D4 |
| ¿Garmin: solo peso o más métricas? | Solo peso en v1, preparado para extender | D5 |
| ¿Compartir platillos / features sociales? | No — todo privado | D7 |

**No quedan preguntas bloqueantes. El plan está cerrado y aprobado.**

---

## 7. Próximo Paso Inmediato

➡️ **Fase 5 EN PAUSA EXTERNA (2026-08-30):** confirmado que **Garmin ha pausado el Garmin Connect Developer Program (Health API)**: el formulario de alta fue retirado y las nuevas solicitudes de acceso están detenidas sin fecha de reapertura (no hay waitlist; monitorizar `developer.garmin.com`). Implicaciones:
1. **5.1 queda BLOQUEADA EXTERNAMENTE**: no se pueden obtener `client_id`/`client_secret` hoy. El código de Fase 5 (webhook + OAuth + Realtime + gráfica) queda **dormido, intacto y configurable** — cuando Garmin reabra bastará con rellenar `ApiConfig.garminClientId`, `supabase secrets set` y hacer el live test (§8.3e).
2. **Vía activa de peso: MANUAL** (WeightScreen operativo). Usuario con báscula Garmin Index 2: introduce los pesajes manualmente.
3. **NUEVA FEATURE COMPLETADA (decisión D8, 2026-08-30)**: "Calorías gastadas del día" en el Diario (registro manual, balance `restantes = meta − ingeridas + gastadas`). Preparada para fuente Garmin (Vívosmart 5) cuando reabra. **178/178 tests verdes** — ver §8.3f.

**✅ RESUELTO (2026-08-30):** migración `20260830000000_add_burn_logs.sql` aplicada contra Supabase local con `supabase migration up --local` (método aditivo, datos conservados) y **verificada**: `schema_test.sql` verde (12 políticas + contrato burn_logs), `triggers_test.sql` verde (9/9 + T10) y smoke test funcional 6/6 de los contratos de `burn_logs` (único valor por día, rango 0–10000, `source` válido, idempotencia `garmin_summary_id`, NULL no colisiona) en transacción con rollback (0 filas residuales).

**✅ RESUELTO (2026-08-30, reporte del usuario):** en la pestaña "Platillos" no había forma de volver. Causa raíz: la ruta lista `/dishes` estaba registrada FUERA del `ShellRoute`, así que al tocar "Platillos" el shell completo (bottom nav) desaparecía y `DishesScreen` (que es contenido de pestaña, sin `Scaffold`/AppBar propio) quedaba a pantalla completa sin botón de retroceso. `HomeShell._calculateSelectedIndex` ya contemplaba `/dishes` (índice 3), así que era un bug de registro. Fix en `lib/router.dart`: `/dishes` movida DENTRO del `ShellRoute` (pestaña normal, con bottom nav); `/dishes/new`, `/dishes/edit/:dishId` y `/dishes/:dishId` siguen fuera del shell (full-screen con su propio AppBar y back, como está previsto). Verificado: **178/178 tests verdes**, `flutter analyze` 0 errores.

**✅ RESUELTO (2026-08-30, reporte del usuario):** en la pantalla de Peso no había forma de volver. Causa raíz: se navegaba con `context.go('/weight')` desde Inicio (dashboard) y Ajustes. `go()` reemplaza la pila → la pantalla queda como única página, `canPop()==false` y el `AppBar` de `WeightScreen` (que sí tiene `Scaffold` propio) **no muestra la flecha de retroceso**. Fix: `go` → `push` en `dashboard_screen.dart` y `settings_screen.dart` (patrón consistente con `/garmin` y `/scanner`). Verificado: **178/178 tests verdes**, `flutter analyze` 0 errores.

Los agentes programadores deben leer este documento COMPLETO antes de escribir cualquier línea de código, especialmente:
- Decision Log (§ inicio) — qué NO construir
- §2.3 — patrón de triggers para platillos (Trigger A: ingredientes BEFORE, Trigger B: totales AFTER)
- §2.4 — RLS obligatorio desde el primer commit de migración

---

## 8. Estado de Ejecución y Entorno (ACTUALIZAR TRAS CADA SESIÓN)

> ⚠️ **Esta sección es el registro vivo del progreso real.** Los agentes DEBEN leerla primero
> para saber en qué punto está el proyecto, y actualizarla al terminar cada sesión de trabajo.

### 8.1 Estado del entorno de desarrollo

**Fecha de configuración**: 2026-08-24
**Sistema**: Windows 11 Education 25H2 (build 26200), locale es-MX

| Herramienta | Versión | Ubicación / Nota | Estado |
|-------------|---------|------------------|--------|
| Git | 2.54.0 | Preinstalado; repo local inicializado (`git init`, sin commits aún) | ✅ Funcionando |
| Flutter SDK | 3.47.1 stable (Dart 3.13.1) | `C:\dev\flutter` — añadido a PATH de usuario | ✅ Verificado con `flutter --version` |
| Supabase CLI | 2.115.0 | `C:\dev\supabase-cli\supabase.exe` — añadido a PATH de usuario | ✅ Verificado |
| JDK | Temurin OpenJDK 17.0.20.1 | MSI instalado, en PATH de máquina | ✅ Verificado |
| Docker Desktop | 4.88.0 | Motor activo tras reinicio (WSL2 backend, linux/amd64) | ✅ `docker version` muestra servidor |
| WSL2 | 2.7.12 + kernel 6.18.33.2-2 | Virtual Machine Platform activada con el reinicio del 2026-08-24 | ✅ Operativo |
| Android SDK | 36.1.0 | `%LOCALAPPDATA%\Android\Sdk`. El primer build Gradle instaló además: NDK 28.2 (r28c), Build-Tools 36, Platforms android-35/36, CMake 3.22.1 | ✅ APK debug compilado |
| ANDROID_HOME | — | Variable de usuario = `%LOCALAPPDATA%\Android\Sdk` | ✅ Configurado |

**Avisos de `flutter doctor` que se pueden IGNORAR** (no afectan desarrollo móvil):
- Chrome no encontrado → solo necesario para compilar apps web.
- Visual Studio C++ workload faltante → solo necesario para apps de escritorio Windows.

**Dispositivos conectados detectados**: 2 disponibles según `flutter doctor`.

### 8.2 Pendiente inmediato (bloqueante)

✅ **RESUELTO (2026-08-24)**: el reinicio activó WSL2/Virtual Machine Platform, Docker Desktop arrancó
(`docker version` con servidor OK) y `supabase start` levantó todo el stack local:

- **Studio**: http://127.0.0.1:54323 · **Mailpit**: http://127.0.0.1:54324
- **API URL**: http://127.0.0.1:54321 · **DB**: postgresql://postgres:postgres@127.0.0.1:54322/postgres
- Comando para relanzar en futuras sesiones: `supabase stop` al terminar / `supabase start` al comenzar.
- Aviso benigno: "Analytics on Windows requires Docker on tcp://localhost:2375" — solo afecta analytics, ignorar.

### 8.3 Progreso por tareas de Fase 1

| # | Tarea Fase 1 | Estado |
|---|--------------|--------|
| 1.1 | Repo Flutter + estructura feature-first | ✅ `flutter create` (org `com.appmacros`, Android+iOS). Features: auth, onboarding, diary, foods, dishes, scanner, weight, settings (cada una con data/domain/presentation). **APK debug compilado**; iOS no verificable en Windows |
| 1.2 | Proyecto Supabase local (`supabase init/start`) | ✅ Stack completo arriba. Studio en http://127.0.0.1:54323 |
| 1.3 | Migración SQL completa | ✅ `supabase/migrations/20260824000000_init_schema.sql` (§2.1+§2.2+§2.4 literal) aplicada con `db reset`. Verificada por `supabase/tests/schema_test.sql`: 8 tablas, RLS en todas, 11 políticas, 3 triggers, índices clave |
| 1.4 | Tests SQL de triggers | ✅ `supabase/tests/triggers_test.sql` — 10/10 verde (escalado ×1.5/×0.5, totales tras INSERT/UPDATE/DELETE, RESTRICT alimentos en uso, CHECK macro_split=1.0, XOR food/dish en meal_logs, updated_at automático). Ejecutar con `docker exec supabase_db_app-macros psql -U postgres -v ON_ERROR_STOP=1 -f /tmp/triggers_test.sql` (copiar antes el script con `docker cp`) |
| 1.5 | Dependencias core Flutter | ✅ supabase_flutter 2.17.2, flutter_riverpod 2.6.1, freezed 4.0 (+annotation), json_serializable 6.14.1, hive 2.2.3 + hive_flutter, mocktail. `flutter pub get` OK, analyze limpio, tests verde |
| 1.6 | CI básico | ✅ `.github/workflows/ci.yml` (pub get → analyze --fatal-infos → test). Pendiente: primer run al conectar repo remoto GitHub |

**Fase 1 COMPLETADA (2026-08-24).**

### 8.3b Progreso por tareas de Fase 2

| # | Tarea Fase 2 | Estado | Notas |
|---|--------------|--------|-------|
| 2.1 | Auth email/password (+ recuperación) | ✅ | `login_screen.dart`, `register_screen.dart`, `forgot_password_screen.dart` conectados a `supabase.auth`. Manejo de errores mejorado: muestra error real de Supabase |
| 2.2 | Onboarding multi-step | ✅ | 4 pasos: sexo/fecha, medidas, actividad/objetivo, macros. `onboarding_screen.dart` con `OnboardingNotifier` (StateNotifier) |
| 2.3 | Motor Mifflin-St Jeor | ✅ | `mifflin_st_jeor.dart` — BMR → TDEE → target kcal. 19 tests unitarios pasando (`mifflin_st_jeor_test.dart`) |
| 2.4 | Macros por g/kg | ✅ | `MacroSplit` ahora tiene `proteinGPerKg` + `fatGPerKg` (no porcentajes). Sliders 1.0–3.0 (prot) y 0.5–1.5 (grasa). Card resumen con gramos. Carbs calculados con candado. Presets: Alto P, Equilibrado, Bajo carb, Alto carb |
| 2.5 | Persistencia Supabase | ✅ | `complete()` en onboarding guarda `profiles` + `daily_targets` vía upsert. 3 migraciones: init_schema, grant_authenticated_permissions, fix_macro_split_constraint |
| 2.6 | Sesión + auto-login + logout | ✅ | `AppMacros` es `ConsumerStatefulWidget` con `onAuthStateChange` listener. Router escucha `authStateProvider`. Logout en settings con `supabase.auth.signOut()` |
| — | Fix: `veryActive` → `very` | ✅ | Enum `ActivityLevel` alineado con CHECK constraint de BD (`'sedentary','light','moderate','very','extra'`) |
| — | Fix: Android emulator URL | ✅ | `main.dart` usa `http://10.0.2.2:54321` (no `127.0.0.1`) para acceder a Supabase desde emulador |

**Fase 2 COMPLETADA (2026-08-25).** Siguiente: Fase 3 — Módulo OCR y Open Food Facts.

### 8.3c Progreso por tareas de Fase 3

| # | Tarea Fase 3 | Estado | Notas |
|---|--------------|--------|-------|
| 3.0 | Dependencias + permisos | ✅ | `google_mlkit_text_recognition ^0.17.1`, `mobile_scanner ^7.4.0`, `image_picker ^1.2.3`, `permission_handler ^11.4.0`, `http ^1.2.2`. AndroidManifest.xml: permisos CAMERA + uses-feature |
| 3.1 | Servicios cámara | ✅ | `MlKitTextService` (wrapper ML Kit, script latin), `PermissionService` (permission_handler) |
| 3.2 | Parser OCR español + tests | ✅ | `OcrNutritionParser` con 15 regex (kcal, kJ, proteína, carbs, grasa, fibra, azúcar, sodio, sal, porción, nombre, marca). Normalización a 100g. **15/15 tests pasando** |
| 3.3 | ScannerScreen + overlay | ✅ | `ConsumerStatefulWidget` con modos OCR/Barcode, `MobileScanner`, `image_picker` galería, flash toggle, `ScannerOverlayPainter` con guía visual |
| 3.4 | FoodPreviewScreen editable | ✅ | Formulario con todos los campos (nombre, marca, porción, kcal, P/C/G, fibra, azúcar, sodio). Indicador de fuente (OCR/OFF/Manual). Guardado en Supabase |
| 3.5 | Cliente OFF + caché + repositorio | ✅ | `OpenFoodFactsClient` (API REST), `OffCacheService` (caché-first con ON CONFLICT), `FoodRepository` (CRUD foods, búsqueda ILIKE) |
| 3.6 | Búsqueda typeahead + debounce | ✅ | `FoodSearchService` con debounce 300ms, `FoodsScreen` conectado a datos reales (antes mock) |
| 3.7 | Router + integración | ✅ | Rutas `/scanner` y `/scanner/preview` en GoRouter. `FoodsScreen` con botón scanner y datos reales |
| 3.8 | Tests + analyze | ✅ | 34/34 tests pasando (15 parser OCR + 19 Mifflin-St Jeor). `flutter analyze` limpio (solo 2 info-level) |
| 3.9 | FatSecret API (búsqueda) | ✅ | `FatSecretClient` (OAuth 2.0 client_credentials), `FoodSearchService` actualizado para 3 fuentes (BD local + OFF + FatSecret). `ApiConfig` centraliza credenciales. 4/4 tests mock pasando |
| 3.10 | Seed alimentos ejemplo | ✅ | 136 alimentos en tabla `foods` con columna `category`. Categorías: protein(44), carbs(30), fruits(29), vegetables(30), other(3). Migración `20260826000000_seed_foods_example.sql` |
| 3.11 | Modelo Food + categorías | ✅ | `FoodCategory` enum (protein/carbs/fruits/vegetables/other) con icon+color. Campo `category` en modelo `Food`. Helper `categoryFromDb()`. |
| 3.12 | Filtros por categoría en UI | ✅ | Chips horizontales (Todos/Proteínas/Carbohidratos/Frutas/Verduras/Otros) en `FoodsScreen`. Filtrado client-side con contador. Icono de categoría en cada tarjeta. |

**Fase 3 COMPLETADA (2026-08-26).** Siguiente: Fase 4 — Lógica de Platillos e Ingredientes.

### 8.3d Progreso por tareas de Fase 4

| # | Tarea Fase 4 | Estado | Notas |
|---|--------------|--------|-------|
| 4.1 | CRUD platillos + ingredientes con cantidades | ✅ | `DishRepository` (CRUD completo: crear, editar, eliminar, duplicar, favoritos). `DishFormScreen` (buscar alimentos existentes + poner gramos por ingrediente). `DishDetailScreen` (macros totales + por ración). `DishesScreen` (lista con favoritos). Tab "Platillos" en bottom nav. Triggers de BD (A: calc ingredient macros, B: update dish totals) ya existían desde init_schema |
| 4.2 | Cálculo optimista local + reconciliación con el servidor | ✅ | `lib/core/services/dish_calculator.dart` (`DishMacroTotals` + `DishCalculator`) que replica EXACTO el trigger SQL `(quantity_g/serving_size_g)*macro` con ROUND a 2 decimales. `DishFormScreen` usa `sumIngredients` para el resumen instantáneo y verifica totales del servidor tras guardar (SnackBar informativo si difieren >0.05 kcal). 12 tests unitarios nuevos |
| 4.3 | Vista detalle: toggle total ↔ por ración | ✅ | `DishDetailScreen` con `SegmentedButton<bool>` ("Totales"/"Por ración", solo si servings>1). Se extrajo `DishMacroCard` (reutilizable, sin red) en `lib/features/dishes/presentation/widgets/dish_macro_card.dart` |
| 4.4 | Favoritos + duplicar platillo | ✅ | `toggleFavorite()` y `duplicateDish()` en DishRepository. UI con botón favorito y popup menú duplicar/eliminar |
| 4.5 | Protección borrado de `foods` en uso (RESTRICT + guía UX) | ✅ | `FoodRepository.deleteFood()` lanza `FoodInUseException` (code 23503) si hay RESTRICT. `DishRepository.getDishesUsingFood()` (2 queries: dish_ingredients → dishes IN). `FoodDetailScreen` con botón delete solo para `source==user`, diálogo de confirmación y de guía con "Ver platillos" → `/dishes`. Listado `FoodsScreen` refresca tras pop |
| 4.6 | Diario alimentario: 4 comidas, add food/dish, resumen vs metas, navegación por fecha | ✅ | `MealLogRepository` (logFood vía `DishCalculator.macrosForFood`, logDish con convención `factor=quantity_g/100`, getLogsForDate con consultas IN para nombres dish/food, deleteLog, getDailyTargets). Modelos `MealEntry`+`MealType` y `DayDiary`. Providers (`selectedDateProvider`, `mealLogRepositoryProvider`, `dayDiaryProvider`, `dailyTargetsProvider`). `DiaryScreen` real (4 secciones, fecha + Hoy, resumen con barras, swipe-to-delete, sheet de añadir). `AddEntrySheet` (Alimentos/Platillos). Botón "Agregar al diario" de `FoodDetailScreen` con `initialFood`. 61/61 tests |
| 4.7 | Tests widget de pantallas críticas + tests de integración Flujos A/B/C | ✅ | **93/93 tests pasando** (61 previos + 28 nuevos Fase 4 + 2 de confirmación swipe en mejoras M-B3): `dish_calculator_test` (12, cross-check con triggers SQL), `meal_entry_and_day_diary_test` (11), `food_test` (2, mejora M-B1), `dish_macro_card_test` (toggle Totales↔Por ración), `meal_log_repository_test` (snapshots logFood/logDish, XOR, orden asc), `food_repository_delete_test` (23503 → FoodInUseException), `diary_screen_test` (fecha/navegación/metas/confirmación swipe), `diary_providers_test` (fecha↔provider). Helper `test/helpers/fake_supabase_http.dart` (adjunta `request` a respuestas — requisito de postgrest). Esqueleto `integration_test/app_smoke_test.dart` (requiere dispositivo + `supabase start`; no corre en `flutter test`). `shared_preferences` añadido a dev_dependencies (MissingPluginException en Supabase.initialize durante widget tests) |
| — | Modelo + migración | ✅ | `Dish` y `DishIngredient` en `lib/core/models/dish.dart`. Migración `20260826000001_add_food_categories.sql` para columna `category` en foods |
| — | Rutas | ✅ | `/dishes`, `/dishes/new`, `/dishes/edit/:dishId`, `/dishes/:dishId` en GoRouter |
| — | Diario: modelos + repo | ✅ | `MealEntry` (`lib/core/models/meal_entry.dart`), `DayDiary` (`lib/core/models/day_diary.dart`), `MealLogRepository` (`lib/features/diary/data/meal_log_repository.dart`), providers (`lib/features/diary/domain/diary_providers.dart`), sheet (`lib/features/diary/presentation/add_entry_sheet.dart`) |

**Estado actual Fase 4 (2026-08-27):** ✅ **FASE 4 COMPLETADA — 7/7 tareas.**

**Review (2026-08-27):** revisión independiente aprobó con correcciones. Bugs corregidos: (1) `getLogsForDate` ordenaba `logged_at` DESCENDENTE (el default de `.order()` en postgrest-2.9.1 es `ascending: false`) → añadido `ascending: true`; misma corrección en `dish_repository.dart` (orden de nombre A→Z); aserción de test actualizada a `logged_at.asc.nullslast`. (2) "Agregar al diario" desde `FoodDetailScreen` ahora usa `ref.read(selectedDateProvider)` (día visible del diario) en vez de `DateTime.now()`.

**Mejoras opcionales del review — APLICADAS (2026-08-27), 93/93 tests verdes:**
- ✅ **M-B1**: creado `lib/core/utils/macro_math.dart` (`round2`, fuente única) → `Food.caloriesFor/proteinFor/carbsFor/fatFor` ahora redondean a 2 decimales delega en él; `DishCalculator.round2` también delega (API intacta). Test `test/core/food_test.dart` (escala/redondeo + equivalencia exacta con `DishCalculator.macrosForFood`).
- ✅ **M-B2**: `_previousDay`/`_nextDay` normalizan a medianoche con `DateTime(y, m, d±1)` (sin `Duration(days:1)`).
- ✅ **M-B3**: el `Dismissible` del diario ahora usa `confirmDismiss` con `AlertDialog` de confirmación ("Eliminar entrada" / Cancelar). Durante la implementación se detectó un **defecto latente real**: el patrón `onDismissed → await deleteLog → invalidate` dejaba un `Dismissible` dismissado en el árbol un frame (assert "A dismissed Dismissible widget is still part of the tree"). Corregido con borrado **optimista síncrono**: `DiaryScreen` pasó de `ConsumerWidget` a `ConsumerStatefulWidget`, con `Set<String> _pendingDeletes` que oculta la entrada en el mismo frame y se limpia vía `ref.listenManual(dayDiaryProvider, ...)` cuando la re-consulta confirma que la fila ya no existe (rollback + SnackBar si el borrado falla). 2 widget tests nuevos (cancelar no borra / confirmar sí borra).
- ✅ **M-B4**: al añadir/borrar ya solo se invalida `dayDiaryProvider` (no `dailyTargetsProvider`).
- **M-B5** (4.1 legacy): `prefer_initializing_formals` en `meal_log_repository.dart` — info-level aceptado por consistencia con `DishRepository`. No accionable.

**Convención `quantity_g = 100 → 1 ración`**: la escala de macros de un ingrediente es
`(quantity_g / food.serving_size_g) * macro` (con ROUND a 2 decimales), idéntica al trigger
SQL `calculate_ingredient_macros` (§2.2). `DishCalculator.macrosForFood` en
`lib/core/services/dish_calculator.dart` replica esa fórmula como fuente de verdad del cálculo
local optimista; los totales del servidor (triggers) siguen siendo la verdad definitiva tras
guardar (ver §3 Flujo C y tarea 4.2).

Leyenda: ⬜ no iniciado · 🟡 en curso/bloqueado · ⛔ bloqueado externamente · ✅ completado

### 8.3e Progreso por tareas de Fase 5 (Garmin Health)

**Estado (2026-08-27):** Frentes 1 y 2 implementados y verificados — **150/150 tests verdes**, `flutter analyze` 0 errores (14 infos `prefer_initializing_formals` aceptados por convención del proyecto).

**⛔ BLOQUE EXTERNO (2026-08-30):** Garmin suspendió el Garmin Connect Developer Program (Health API): formulario de alta retirado y solicitudes nuevas pausadas sin fecha de reapertura (confirmado en foros oficiales de Garmin + OpenWearables; única fuente de actualización: `developer.garmin.com`). Los Frentes 1 y 2 quedan **en pausa operativa, no obsoletos**: el código sigue intacto y configurable. Mientras tanto, el **peso se registra manualmente** (WeightScreen). La suite global sigue en verde: **178/178** (incluye la nueva feature D8, §8.3f).

| # | Tarea Fase 5 | Estado | Notas |
|---|--------------|--------|-------|
| 5.1 | Alta en Garmin Developer Program | ⛔ BLOQUEADO EXTERNO | **2026-08-30**: Garmin pausó el programa (Health API) sin fecha de reapertura — altas nuevas detenidas, sin waitlist. Cuando reabra: obtener client_id/secret (App Evaluation), rellenar `ApiConfig.garminClientId` (`RELLENAR_TRAS_ALTA`), registrar `appmacros://garmin/callback`, y `supabase secrets set GARMIN_CLIENT_ID / GARMIN_CLIENT_SECRET / GARMIN_WEBHOOK_SECRET`. ⚠️ `client_secret` NUNCA en el cliente — solo env de Edge Function. Mientras tanto el peso se registra manualmente |
| 5.2 | Edge Function `garmin-webhook` | 🟡 código ✅ | `supabase/functions/garmin-webhook/index.ts` + `_shared.ts` (lógica pura) + `index_test.ts` (Deno, pendiente de ejecutar). Envelope `bodyComps` (y `body_weight` legacy) → `weight_logs` + auditoría `garmin_sync_log`. Validación HMAC-SHA256 configurable pero **exigente por defecto** (si `GARMIN_WEBHOOK_SECRET` existe, el header `x-garmin-signature` es obligatorio; sin secret → 503 closed salvo `GARMIN_WEBHOOK_REQUIRE_HMAC=0` explícito para dev). Idempotencia por `UNIQUE(user_id, garmin_summary_id)` (23505 → `duplicate_skipped` OK). Límites defensivos: payload ≤ 64 KB (413), ≤ 500 items/envelope. Respuesta siempre 200 rápido; errores solo en auditoría. Confirmar esquema de firma real en Frente 3 |
| 5.3 | Persistencia `weight_logs` + `garmin_sync_log` | 🟡 código ✅ | Esquema ya existía (init_schema). Escritura con `service_role` en la EF; payload crudo en JSONB (D5). Falta probar e2e contra Supabase local (`supabase start` + `supabase functions serve`) |
| 5.4 | OAuth Garmin + tokens | 🟡 código ✅ | **OAuth 2.0 + PKCE** (no 1.0a — retirado por Garmin). `supabase/functions/garmin-oauth/index.ts` (endpoints `exchange`/`refresh`; user_id SIEMPRE del JWT; tokens nunca en respuestas ni logs). Cliente: `lib/features/garmin/` (`GarminOAuthService` PKCE + deep link `appmacros://garmin/callback` con cold-start `getInitialLink()`, pantalla de estado, tile en Settings → `/garmin`). Solo `code_verifier`/`state` en `FlutterSecureStorage`. **Decisión sobre cifrado**: tokens en `profiles` protegidos por RLS del dueño (nunca salen del servidor); pgcrypto/Vault no implementado (trade-off documentado: service_role ya accedería a todo; cifrar añade complejidad con valor marginal). Registrado como pendiente opcional de Frente 3 (H2) |
| 5.5 | Realtime + gráfica 30 días | ✅ código + tests | Feature `weight` completo: `WeightEntry`, `WeightRepository` (getLast30Days filtrado por fecha, getLatest, getLatest, addManual, deleteEntry), providers, `WeightScreen` (peso actual, gráfica `fl_chart` 30 días, lista con swipe-delete confirmado, FAB "Añadir peso" validada 20–300 kg, errores + Reintentar), Realtime `public:weight_logs` filtrado por `user_id` (invalidate de providers). Rutas `/weight` (Dashboard y Settings) y `/garmin`. Latencia real <2 s pendiente de live test |
| 5.6 | Manejo de errores / reintento | 🟡 código ✅ | `WeightRepoException` (retryable) → UI con "Reintentar" (invalidate). Rate limit 429 y `invalid_grant` mapeados en la EF `garmin-oauth` (refresh rotativo). Refresco concurrente (race H10) pendiente de CAS si el Frente 3 añade pull |

**Hallazgos del Reviewer (2026-08-27) corregidos en esta sesión:**
- ✅ **H1 [mayor]**: el webhook ahora EXIGE firma HMAC por defecto cuando `GARMIN_WEBHOOK_SECRET` existe; sin secret falla cerrado (503) salvo `GARMIN_WEBHOOK_REQUIRE_HMAC=0` explícito (dev). Antes aceptaba silenciosamente payloads sin firma.
- ✅ **H6 [mayor]**: deep link ahora maneja **cold start** (consulta `getInitialLink()` además del stream; app_links 6.4.1 no expone `getInitialAppLink`).
- ✅ **H7 [medio]**: rango de peso unificado en las 3 capas (**20–300 kg**, alineado con el CHECK de BD): validator UI, normalizador del webhook (`WEIGHT_MIN_KG/MAX_KG`) y tests cross-check.
- ✅ **H8/H9 [bajo]**: `_disconnect` comprueba `mounted` antes de usar `ref`; el handler valida `uri.path == '/callback'`.
- ✅ **H11 [bajo]**: `getLast30Days` filtra por `logged_at >= hoy−29d` (ventana completa aunque haya >31 registros; limit 200 de red de seguridad).
- ✅ **H12/H13/H15 [info]**: quitado `realtime.disconnect()` global (solo `unsubscribe()`); eliminada `itemSummaryType` sin uso; `hexToBytes` valida hex estrictamente.
- ✅ **H14 [medio]**: límites defensivos en el webhook (64 KB, 500 items/envelope).

**Pendiente de Frente 3 (requiere credenciales reales del usuario + endpoint público):**
1. **5.1 real**: alta en Garmin Developer Program → credenciales → `supabase secrets set` + rellenar `ApiConfig`.
2. **Tests Deno** (`index_test.ts` de webhook + tests de `garmin-oauth`): requieren Deno en PATH (hoy ausente) — hasta entonces, el cross-check Dart (`garmin_payload_mapping_test.dart`) valida la misma lógica.
3. **Confirmar con credenciales reales**: endpoints exactos (authorize/token `/user/id`), scope (`webhook` vs `wellness`), forma del envelope `bodyComps`, campos de peso (`weightInGrams`…), `summaryId`/`timestamp`, y si Garmin firma las peticiones entrantes (nombre del header). Toda la implementación es defensiva/configurable para absorber estos ajustes.
4. **iOS**: declarar el URI scheme `appmacros` (`CFBundleURLTypes` en Info.plist) — hoy solo Android (intent-filter). Documentado, no implementable en Windows.
5. **Opcionales anotados**: H2 (cifrado de tokens con pgcrypto/Vault si se quiere endurecer más), H3 (restringir UPDATE de `garmin_*` por RLS/trigger a service_role), H10 (CAS en refresh rotativo), H4 (secret FatSecret en cliente — riesgo asumido documentado, preexistente).
6. **Live test e2e**: OAuth real → webhook real → Realtime → gráfica + latencia < 2 s. Incluye probar el deep link en frío: `adb shell am start -W -a android.intent.action.VIEW -d "appmacros://garmin/callback?code=x&state=y"`.

### 8.3f Progreso — Decisión D8: "Calorías gastadas del día" (burn_logs)

**Estado (2026-08-30):** ✅ COMPLETADA — **178/178 tests verdes**, `flutter analyze` 0 errores (15 infos de estilo aceptadas por convención del proyecto).

**Contexto:** el usuario tiene báscula **Garmin Index 2** y banda **Vívosmart 5**. Al pausar Garmin el Health API, la vía para peso y gasto calórico es el **registro manual** hasta que Garmin reabra. La feature quedó diseñada para que la fuente automática (`source='garmin'`) se conecte después **sin reescribir nada** (mismo patrón que `weight_logs`).

| # | Aspecto | Estado | Notas |
|---|---------|--------|-------|
| D8-1 | Migración `20260830000000_add_burn_logs.sql` | ✅ aplicada y verificada (2026-08-30) | Tabla `public.burn_logs` creada y verificada en local (`supabase migration up --local`, método aditivo que conserva los datos existentes). Contratos 6/6 OK. Trigger `update_burn_logs_updated_at`, RLS `burn_logs_all` + GRANT confirmados en `\d burn_logs` |
| D8-2 | Modelo + repo + providers | ✅ | `BurnEntry` (clase plana), `BurnLogRepository` (`getForDate`/`upsertManual` con `onConflict:'user_id,logged_date'`/`deleteForDate` + `BurnRepoException(retryable)`), `dailyBurnProvider` (depende de `selectedDateProvider`). 20 tests: modelo 7 + repo 9 + providers 4 |
| D8-3 | Calorías gastadas en la UI del Diario | ✅ | Integradas en `DiarySummaryCard` (fila «Calorías gastadas: N kcal», placeholder '…' en loading/error; iconos editar/eliminar con tooltips "Editar gasto"/"Eliminar gasto" vía callbacks opcionales). Añadir/editar/eliminar desde diálogo validado 0–10000 (acepta coma decimal) |
| D8-4 | Balance | ✅ | `DiarySummaryCard.burnedKcal` (`int?`): `restantes = meta − ingeridas + gastadas`. Durante loading/error del provider → placeholder '…' (nunca 0 engañoso). La barra "Calorías" permanece consumidas-vs-meta |
| D8-5 | `schema_test.sql` | ✅ ejecutado verde (2026-08-30) | Contador de políticas 11→12; tabla/RLS/política/trigger + sección "Contrato burn_logs" (UNIQUEs + CHECKs). Verificado contra Supabase local el 2026-08-30 junto con `triggers_test.sql` (9/9 + T10): ambos verdes |

**Review (2026-08-30):** revisión independiente → **APROBADO CON CORRECCIONES**, todas aplicadas: (1) 4 testWidgets del flujo real del diálogo Añadir/Editar/Eliminar en `diary_screen_test.dart` (suite 176→180); (2) balance sin 0 engañoso durante loading/error (`burnedKcal` nullable + '…'); (3) schema_test valida UNIQUEs/CHECKs de burn_logs; (4) nota documentada de NULL en la UNIQUE compuesta de `garmin_summary_id`.

**Refactor UI (2026-08-30, petición del usuario):** el Diario pasó a **lista plana estilo pantalla de inicio** — se eliminaron las 4 secciones Desayuno/Comida/Cena/Snack (`_MealSection` y `_iconForMeal` borrados) y el bloque "Actividad" (`BurnActivityBlock` eliminado: `<lib>/features/diary/presentation/widgets/` y su test). Ahora: una cabecera «Comidas del día», los registros en orden cronológico (cada uno en su `Card`; el repo ya ordena `logged_at` asc), estado vacío «Sin comidas registradas» y un único botón «Agregar alimento». El `meal_type` (NOT NULL en BD) se asigna **automáticamente por hora del día** (`_inferredMealTypeFor`: 5–10 breakfast, 10–15 lunch, 15–23 dinner, resto snack) — el usuario ya no elige tipo de comida; la hoja muestra «Añadir alimento» sin referencia al tipo. Las calorías gastadas se integran en `DiarySummaryCard` (fila + iconos editar/eliminar con callbacks opcionales `onEditBurn`/`onDeleteBurn`). Revisión independiente → **APROBADO** (5 menores no bloqueantes: botón `_AddFoodButton` duplicado con dashboard — unificar al materializar el dashboard; `_inferredMealTypeFor` usa hora actual, no del día seleccionado; nomenclatura "del día" vs "de hoy"; sin test explícito de loading/error del gasto; 15 lints preexistentes ajenos al refactor). Suite: 180 → **178/178 verdes** (+1 test de estado vacío, −3 del test del bloque eliminado).

**Futuro (cuando Garmin reabra — NO implementar aún):** fuente `source='garmin'` para calorías quemadas (Vívosmart 5) con el `garmin_summary_id` preparado; considerar paridad con `weight_logs` añadiendo `garmin_timestamp`.

### 8.7 Progreso — Dashboard (pantalla de inicio) con datos reales

**Estado (2026-08-30):** ✅ COMPLETADO — **182/182 tests verdes**, `flutter analyze` 0 errores (15 infos de estilo preexistentes ajenas).

**Contexto:** el dashboard era la última pantalla con datos MOCK (`DashboardData` y 7 comidas fijas hardcodeadas). Se materializó con los mismos providers reales del diario: `dayDiaryProvider`, `dailyTargetsProvider` y `dailyBurnProvider` (todos derivados de `selectedDateProvider` compartido con el Diario).

| # | Aspecto | Estado | Notas |
|---|---------|--------|-------|
| DSH-1 | Datos reales del día | ✅ | Anillo de calorías (consumido de `dayDiary.totalCaloriesKcal`, target de `dailyTargets`), barras P/C/G vs metas, lista «Comidas de hoy» = `dayDiary.entries` (orden cronológico), botón «Agregar alimento» = hoja `showAddEntrySheet` (mismo flujo del diario, `meal_type` inferido por hora) + invalidate de `dayDiaryProvider` |
| DSH-2 | Balance con gasto (D8) | ✅ | `_CalorieRing` acepta `burnedKcal` (de `dailyBurnProvider`): `remaining = meta − consumidas + gastadas`; placeholder `'… kcal'` durante loading/error (nunca 0 engañoso); copy y paleta alineados con `DiarySummaryCard` del diario ('X kcal restantes'/'X kcal de más', verde neón positivo). El progreso del anillo usa solo consumidas/target (igual que la barra de calorías del diario) — documentado en código |
| DSH-3 | Acciones rápidas conectadas | ✅ | «Agregar alimento» → hoja del diario; «Escanear etiqueta» → `/scanner?mode=ocr`; «Código de barras» → `/scanner?mode=barcode`; «Peso» → `/weight` (ya existía). El router `/scanner` ahora acepta query param `mode` y `ScannerScreen` recibe `initialMode` (default `barcode`, seguro para `FoodsScreen` que llama sin parámetro) |
| DSH-4 | Estados sin metas / vacío / error | ✅ | Sin onboarding (`targets == null`): tarjeta «Completa tu onboarding para ver tus metas» + kcal consumidas. Sin entradas: «Sin comidas registradas». Error: «No se pudo cargar el dashboard» (un único spinner en loading) |
| DSH-5 | Unificación `AddFoodButton` | ✅ | Widget compartido `lib/features/diary/presentation/widgets/add_food_button.dart` (usado por diario y dashboard, parámetro `margin`); helper `lib/features/diary/presentation/meal_type_helper.dart` (`inferredMealTypeFor` top-level) reemplaza el método privado duplicado del diario |
| DSH-6 | Fecha del header coherente | ✅ | `_GreetingHeader` recibe la `selectedDate` (compartida con el diario) para su línea de fecha; el saludo mañanas/tardes/noches sigue con `DateTime.now()` |
| DSH-7 | Tests | ✅ | `test/features/home/dashboard_screen_test.dart`: 4 testWidgets (metas+gasto balance 2235, vacío, sin metas, gasto en error → '… kcal' sin 0 engañoso). Suite 181→182/182 |

**Review (2026-08-30):** revisión independiente → **APROBADO CON CORRECCIONES**, todas aplicadas: (1) **[MAYOR]** overflow de layout en la fila de comidas (anchos fijos 336px > ~284px disponibles en 360dp) → adoptado patrón `Expanded`+ellipsis del diario (`_MealEntryTile`); (2) **[MEDIO]** doble spinner en loading unificado a uno solo (la lista oculta el suyo); (3) **[MEDIO]** header mostraba `DateTime.now()` mientras los datos seguían la fecha seleccionada → ahora usa `selectedDate`; (4) **[MENOR]** copy del balance estandarizado ('X kcal restantes'/'X kcal de más', verde neón). El mallado del anillo documentado como decisión compartida con el diario.

### 8.8 Progreso — Ajustes: edición de "Mi perfil" y "Objetivos"

**Estado (2026-08-30):** ✅ COMPLETADO — **211/211 tests verdes** (+21 de esta iteración, −0), `flutter analyze --fatal-infos` 0 errores (15 infos de estilo preexistentes ajenas, 0 nuevas en archivos tocados).

**Contexto:** `settings_screen.dart` tenía 4 TODOs vacíos. Esta iteración materializa los dos primeros: **"Mi perfil"** (nombre, sexo, fecha de nacimiento) y **"Objetivos"** (peso, altura, actividad, objetivo, macros g/kg) — ambas pantallas editables que persisten a `profiles`/`daily_targets`/`weight_logs`. Los TODOs restantes (Tema, Exportar) siguen pendientes.

| # | Aspecto | Estado | Notas |
|---|---------|--------|-------|
| SET-1 | `ProfileRepository` | ✅ | `lib/features/settings/data/profile_repository.dart`: `getProfileRow`/`get`/`update` sobre `profiles` con `id` explícito (RLS), `birth_date` en 'YYYY-MM-DD', `macro_split` JSONB (`MacroSplit.toMap`). `Provider` para overrides en tests |
| SET-2 | `UserProfile.fromJson` + `MacroSplit.fromMap` | ✅ | Parseo por `.name` con fallbacks; `birth_date` `DateTime.tryParse` con fallback hoy; `fromMap` con defaults 2.0/1.0. Fallbacks a datos falsos (height 0, age 0) aceptados como decisión defensiva: `canSave` de Objetivos bloquea altura < 50 y el onboarding siempre setea estos campos |
| SET-3 | Providers | ✅ | `profileRepositoryProvider`, `userProfileProvider` (FutureProvider), `targetsEditDataProvider` (perfil + `latestWeightProvider`; `StateError` si no hay perfil) en `lib/features/settings/domain/profile_providers.dart` |
| SET-4 | Pantalla Mi perfil | ✅ | `profile_edit_screen.dart`: carga `userProfileProvider`, campos Nombre/Sexo/Fecha con datepicker (es_MX, 1920→hoy−18), guarda con `update` + invalidate + SnackBar 'Perfil actualizado'/'No se pudo guardar' + `context.pop()` |
| SET-5 | Pantalla Objetivos | ✅ | `targets_edit_screen.dart`: carga perfil+peso, hint 'Sin registro de peso' si no hay, recálculo **en vivo** con Mifflin-St Jeor (mismo patrón del onboarding), presets (Alto P/Equilibrado/Bajo carb/Alto carb). Guardado en 6 pasos: peso→`addManual` SOLO si el usuario editó el campo y cambió el valor; `calculateAll` con `profile.age`; `update` del perfil; `updateDailyTargets` (nuevo upsert en `MealLogRepository`); invalidates (`userProfileProvider`, `dailyTargetsProvider`, `latestWeightProvider`/`weightHistoryProvider`); SnackBar + pop |
| SET-6 | Widgets compartidos | ✅ | Copiados del onboarding hechos **públicos** (sin refactorizar onboarding): `NumberField`, `SexBirthDateField` (reusa extensión `AgeOnDateTime.ageYears` — DRY con `UserProfile.age`), `ActivityGoalSelector`, `MacroSummaryCard`, `MacroColumn`, `GKgSlider`, `MacroCalcDisplay`, `PresetChip` |
| SET-7 | Rutas | ✅ | `/settings/profile` y `/settings/targets` fuera del ShellRoute (patrón `/weight`), navegación desde `settings_screen.dart` vía `context.push` |
| SET-8 | Tests | ✅ | 21 nuevos: `profile_repository_test.dart` (7), `user_profile_test.dart` (6, no existía), `profile_edit_screen_test.dart` (4), `targets_edit_screen_test.dart` (4). Helper `test/helpers/fake_profile_repository.dart` + flags `failUpdate`/`failUpdateTargets` en fakes |

**Review (2026-08-30):** revisión independiente → **APROBADO CON CORRECCIONES**, todas aplicadas: (1) **[MAYOR]** overflow horizontal a 360dp en `GKgSlider` y `MacroCalcDisplay` (desbordes de 46px y 188px, verificados empíricamente) → `Expanded`+`Flexible` con `TextOverflow.ellipsis` + test de overflow a 360dp; (2) **[ALTO]** se persistía un `weight_log` ficticio de 70.0 kg cuando el usuario no tenía registro y no tocaba el campo → flag `weightEdited` en `TargetsEditState` (solo se registra si el usuario editó el peso y el valor final difiere del cargado); (3) **[MEDIO]** stale data con `ref.listen` y providers no-autoDispose (guard `prev.value != null` impedía refrescar tras invalidaciones externas) → `StateNotifierProvider.autoDispose` local + repoblar si el estado NO está `dirty`; (4) **[MEDIO]** lógica de edad duplicada entre `UserProfile.age` y el datepicker → `extension AgeOnDateTime.ageYears` reutilizada; (5) **[MENOR]** comentario de cabecera obsoleto ("mock por ahora") actualizado; (6) **[MENOR]** tests de error al guardar ('No se pudo guardar') y de overflow añadidos. **Descartado con justificación:** m3-caret (Flutter no reaplica `initialValue` al rebuild de `TextFormField`). **Pendientes documentados (no bloqueantes):** `targetWeightKg` sin columna en `profiles` ni campo en Mi perfil (gap de producto anotado); fallbacks defensivos M2 aceptados.

### 8.9 Progreso — Ajustes: selector de Tema y Exportar datos (CSV + compartir)

**Estado (2026-08-30):** ✅ COMPLETADO — **240/240 tests verdes** (+29 desde 211), `flutter analyze --fatal-infos` 0 errores (15 infos baseline ajenas, 0 nuevas).

**Contexto:** los últimos TODOs de `settings_screen.dart` fueron «Tema» (la app forceaba `ThemeMode.dark`) y «Exportar datos» (sin implementación). Se añadió el **selector de tema** (Seguir sistema/Claro/Oscuro) con **tema claro de identidad neón** y la **exportación a CSV** (comidas, peso, gasto) compartible desde el sistema.

| # | Aspecto | Estado | Notas |
|---|---------|--------|-------|
| THE-1 | `AppThemeMode` | ✅ | `lib/features/settings/domain/app_theme_mode.dart`: enum system/light/dark con `label` en español y `materialMode`; `fromName` con fallback a `dark` (decisión: default oscuro = comportamiento original de la app, sin flash ni cambio de aspecto al actualizar) |
| THE-2 | `themeModeProvider` | ✅ | `StateNotifierProvider<ThemeModeNotifier, AppThemeMode>`; `setTheme` persiste en `shared_preferences` (`app_theme_mode`); **`main()` precarga `SharedPreferences` ANTES de `runApp`** y lo inyecta vía `overrideWith` → el primer frame ya muestra el tema guardado (sin flash oscuro→claro ni race load/setTheme). `AppTheme.dark` sin cambios (verificado byte a byte) |
| THE-3 | Tema claro | ✅ | `AppTheme.light` con paleta derivada del neón oscurecida para contraste (primary/carbs/key p.ej. `#00697A`, protein `#C10055`, carbs `#8A5700`, fat `#6A46C4`, surface `#F7F9FB`…). `LightColors` + `AppMacroColors.resolve(context, color)` para que los acentos de macros (diario, dashboard, peso) se oscurezcan en claro y sigan neón en oscuro. **Pendiente anotado:** otras pantallas (add_entry_sheet, foods, food_detail, dish_form, dish_macro_card, dish_detail, food_preview) siguen usando `AppColors` neón directo → contraste pobre en claro; no es regresión del oscuro (resolve devuelve el original), pero el modo claro queda "piloto" en esas zonas |
| EXP-1 | `getAll()` en repos | ✅ | `MealLogRepository.getAll()` (historial completo, nombres resueltos con IN agrupado, orden ASC) + `BurnLogRepository.getAll()` (ASC). Peso ya tenía `getAll()`. `MealLogRepoException` nueva: `getAll` **lanza** ante errores (no silencia) — el export detecta fallos de red y no produce CSVs incompletos con "éxito" falso |
| EXP-2 | `ExportDataService` | ✅ | Genera 3 CSV con **BOM UTF-8**, separador `;` y decimal con coma (es_MX, compatible con Excel es_MX), fechas `YYYY-MM-DD`, **escaping RFC4180** (`;`/`"`/`\n`/`\r` → comillas + `""`), **sanitización anti inyección de fórmulas** (`=+−@` → prefijo `'`), orden ASC determinístico en memoria, firma con `tempDir` inyectable + `FileSharer` abstracto (testeable sin plugins) |
| EXP-3 | Share | ✅ | `SharePlusFileSharer` → `Share.shareXFiles` (share_plus ^12.0.2 como dependencia nueva). Configuración: `exportServiceProvider` + `fileSharerProvider` con repos reales y `getTemporaryDirectory()` |
| EXP-4 | UI | ✅ | Tile Tema → bottom sheet con 3 opciones (check en activa, `await setTheme` antes de cerrar, subtiítulo del tile muestra la opción activa). Tile Exportar → diálogo de confirmación («Se generarán 3 archivos CSV…») → spinner en el tile durante el export (deshabilita doble tap) → SnackBar 'Datos exportados'/'No se pudo exportar' (con `context.mounted`). Sin overflow a 360dp (ListView + sheet ~236px + AlertDialog holgados) |
| EXP-5 | Dependencias | ✅ | `shared_preferences` movida de dev→dependencies (ya estaba en lock); `path_provider` (ya transitoria) y `share_plus` declaradas directas; sin conflictos |
| EXP-6 | Tests | ✅ | 29 nuevos: tema (default/persistencia/carga/override de main), selector (3 opciones/check/cambio), export_service (encabezados, orden, fechas, escaping, decimal con coma, BOM a nivel de BYTES, repos vacíos, inyección de fórmulas, error de repo → ExportException), settings_screen (tema abre sheet, export confirmación→éxito/error). Fakes actualizados (`allEntries`/`allBurns`/`failGetAll`) + `FakeFileSharer` |

**Review (2026-08-30):** revisión independiente → **APROBADO CON CORRECCIONES**, todas aplicadas: (1) **[ALTO]** `MealLogRepository.getAll` silenciaba errores → el export mostraba "Datos exportados" con CSV de comidas vacío en red caída → ahora lanza `MealLogRepoException` (export detecta y muestra 'No se pudo exportar'); (2) **[MEDIO]** flash del tema al arranque para usuarios con 'claro' guardado → precarga de prefs en `main()` antes de `runApp` (también elimina el race load vs setTheme); (3) **[MEDIO]** `_buildNoTargets` del dashboard usaba `AppColors.calories` directo (ilegible en claro) → `AppMacroColors.resolve`; (4) **[BAJO]** tests de export con 3 repos vacíos, y de error que refleja producción; `setTheme` ahora es awaited en el selector; sanitización anti-fórmulas CSV añadida; `dart format` aplicado. **Pendientes anotados (no bloqueantes):** tema claro "piloto" en 7 pantallas fuera del scope (ver THE-3); `getAll` sin paginar (tolerable para uso personal); alpha aplicado antes de `resolve` no matchea (documentado).

### 8.10 Progreso — Edición de alimentos propios

**Estado (2026-08-30):** ✅ COMPLETADO — **255/255 tests verdes** (+15 desde 240), `flutter analyze --fatal-infos` 0 errores (15 infos baseline ajenas, 0 nuevas).

**Contexto / hallazgo:** el TODO de `food_detail_screen.dart:163` («Editar alimento personal») quedó saldado. La exploración previa corrigió una premisa: `mock_foods.dart` ya era **código muerto** (sin imports) y los alimentos personales **ya se persisten en Supabase** (tabla `foods`, `saveFood` desde `food_preview_screen`). Por eso la edición se implementó sobre la BD real, no sobre el catálogo mock. **Limpieza asociada:** `mock_foods.dart` eliminado (y con él el enum `FoodCategory` huérfano con `foodIds`); README reescrito (plantilla → documento real) y `description` de `pubspec.yaml` corregida.

| # | Aspecto | Estado | Notas |
|---|---------|--------|-------|
| FE-1 | `FoodRepository.updateFood` | ✅ | UPDATE en `foods` con `.eq('id').eq('user_id')` (solo el dueño, RLS `foods_update` como defensa en profundidad). El body **solo** las 11 columnas editables: `source`, `external_id`, `image_url` y `user_id` se preservan. `StateError('No autenticado')` sin sesión (patrón del proyecto) y `StateError('Alimento no encontrado')` si el UPDATE afecta 0 filas (evita falsos éxitos con ítems temporales no persistidos, p.ej. resultados FatSecret con id `fatsecret_*`) |
| FE-2 | `FoodEditScreen` | ✅ | `food_edit_screen.dart` nuevo, form con TextFields prellenados desde el `Food`, secciones «Macros por 100 g» y «Nutrientes secundarios», chip informativo de fuente (no editable). Validaciones: nombre obligatorio, calorías > 0, porción de referencia > 0, guarda defensiva `source != user`. Preserva `id/source/externalId/imageUrl/category`; `brand` → null si vacío. `AppMacroColors.resolve` en los acentos (tema claro). Guardar → SnackBar 'Alimento actualizado' → `context.pop<Food>(updated)`; error → 'Error al actualizar: $e' sin pop. Sin overflow a 360dp |
| FE-3 | `FoodDetailScreen` | ✅ | Estado mutable `_food` (inicializado desde `widget.food`); todos los renders leen `_food`. Botón editar SOLO `if (source == user)` (mismo criterio que eliminar); `push<Food>('/foods/detail/edit', extra: _food)` → `setState(_food = updated)` al volver. El listado se refresca por el `.then((_) => _loadFoods())` ya existente en `foods_screen` |
| FE-4 | Ruta | ✅ | `/foods/detail/edit` (name `foodEdit`) junto a `/foods/detail`; GoRouter longest-prefix sin colisión; el redirect de auth no interfiere |
| FE-5 | Históricos del diario | ✅ (verificado) | `meal_logs` guarda snapshots `logged_*` calculados al registrar; un UPDATE en `foods` NO altera registros pasados |
| FE-6 | Tests | ✅ | 15 nuevos: repo `updateFood` (PATCH filtrado por id+user_id, body sin metadatos, brand null, `StateError` sin sesión, 0 filas → 'Alimento no encontrado', re-lanzado PostgrestException), widget form (prellenado, nombre vacío, guardar→pop(updated)+SnackBar, error 500→SnackBar sin pop, 360×600 sin overflow, ocr→'no se puede editar', porción 0, calorías 0), detalle (botón editar solo user, flujo editar→pop→detalle actualizado). `initializeFakeAppSupabase` una vez por aislado (los archivos corren en isolates separados) |

**Review (2026-08-30):** revisión independiente → **APROBADO CON CORRECCIONES**, todas aplicadas: (1) **[MEDIO]** `updateFood` podía devolver éxito con 0 filas afectadas (falso 'Alimento actualizado'; alcanzable hoy con los ítems FatSecret transitorios editables) → `.select()` + `StateError('Alimento no encontrado')` si `rows.isEmpty`, con nota en el doc-comment y test de 0 filas; (2) **[MENOR]** validación de porción de referencia > 0 (evita persistir `serving_size_g = 0`, que rompería `caloriesFor` por división entre 0); (3) **[MENOR]** tests widget de guarda defensiva (ocr), porción 0 y calorías 0 sin request. **Pendientes anotados (no bloqueantes):** los alimentos FatSecret persistidos con `source=user` siguen siendo editables hoy (transitorio, ver `fatsecret_client.dart:122`; al actualizar el client a `source=fatsecret` quedan excluidos automáticamente); `updateFood` no reporta diferencia explícita entre "no propietario" y "no encontrado" (inalcanzable por RLS, no se implementó).

### 8.12 Prueba en teléfono físico — APK debug + OCR

**Estado (2026-09-12):** ✅ HABILITADO — cambios aplicados y verificados (analyze 0 errores, 257/257 tests verdes). Prueba real de OCR en dispositivo: 1er intento reportó "no hace nada" al tocar Capturar → causa raíz + fix aplicado en nueva sesión (ver §8.13). Re-verificación en el teléfono **pendiente tras reinicio del PC**.

**Contexto:** la app solo se había ejecutado en emulador (URL `http://10.0.2.2:54321`). Para probar el OCR con la cámara real de un teléfono físico se cerraron estos cabos:

1. **`api_config.dart` parametrizado con `--dart-define`** (`SUPABASE_URL` / `SUPABASE_ANON_KEY`, default = emulador `10.0.2.2`). Ya no hay que editar código para cambiar de entorno.
2. **`AndroidManifest.xml`**: `android:usesCleartextTraffic="true"` (Android 9+ bloquea HTTP plano; Supabase local no usa TLS). TODO documentado en el propio manifest: quitar al migrar a Supabase Cloud (HTTPS).

**Comandos de build para cada vía (IP LAN actual del PC: `192.168.68.114` — puede cambiar con DHCP):**
- **Vía A — misma Wi-Fi** (recomendada): `flutter build apk --debug --dart-define=SUPABASE_URL=http://192.168.68.114:54321`
- **Vía B — USB + adb reverse** (sin depender de Wi-Fi): `flutter build apk --debug --dart-define=SUPABASE_URL=http://127.0.0.1:54321` y luego `adb reverse tcp:54321 tcp:54321`

**Verificado en la sesión:** Docker Desktop + `supabase start` operativos; `192.168.68.114:54321` responde (Kong reachable por LAN); firewall de Windows con reglas inbound **Allow** de "Docker Desktop Backend". APK compilado: `build\app\outputs\flutter-apk\app-debug.apk` (vía A).

**Flujo de prueba del OCR en el teléfono:**
1. Teléfono en la **misma red Wi-Fi** que el PC (vía A).
2. Conectar por USB con **depuración USB** activa y autorizar el fingerprint RSA (si es primera vez). `adb` no está en PATH → usar `%LOCALAPPDATA%\Android\Sdk\platform-tools\adb.exe devices`.
3. Instalar: `adb install -r build\app\outputs\flutter-apk\app-debug.apk` (o `flutter install`).
4. Abrir la app → **registrarse/loguearse** (guardar alimentos exige sesión).
5. Inicio → **"Escanear etiqueta"** → conceder permiso de cámara → enfocar una etiqueta real → preview editable → guardar.
6. Confirmar en Studio (`http://127.0.0.1:54323`) que el alimento quedó en `foods`.

**Notas:** ML Kit es on-device (el reconocimiento funciona sin red); Open Food Facts y FatSecret son HTTPS y no requieren cambios. Si el teléfono no conecta a `192.168.68.114:54321`, re-ejecutar `ipconfig` y recompilar con la IP nueva (DHCP) — el resto del stack no cambia.

### 8.13 SESIÓN 2 — Reintento OCR en teléfono (estado al hacer REBOOT del PC, 2026-09-12)

**🛑 CORTE:** el usuario iba a reiniciar el PC. Retomar aquí. Antes de nada: `supabase start` (Docker Desktop se detiene con el PC) y verificar IP (ver pasos abajo).

**Problema reportado por el usuario:** instaló el APK de §8.12, abrió la app, enfocó la tabla nutricional y tocó **Capturar** → "no me tira el mensaje, simplemente no hace nada".

**Causa probable identificada (diagnóstico, no confirmado al 100%):**
- El escáner abre en modo distinto según la entrada. `FoodsScreen` (pestaña Alimentos, icono y FAB) llama `/scanner` **sin parámetro** → `router.dart` lo resuelve a **Barcode** por defecto.
- En modo **Barcode** el botón central "Escanear" es **no-op por diseño** (`onTap: () {}`) y el MobileScanner solo reacciona a códigos de barras → apuntando a una tabla nutricional NO pasa nada, exactamente el síntoma reportado.
- Otros entradas: `DashboardScreen`: "Escanear etiqueta" → `/scanner?mode=ocr` ✅ (la correcta para OCR); "Código de barras" → `/scanner?mode=barcode`.

**Fix aplicado en esta sesión** (`lib/features/scanner/presentation/scanner_screen.dart`, sin commitear — working tree sucio, ver nota abajo):
1. `_captureFromCamera` endurecido: detiene CameraX (`_scannerController.stop()`) **antes** de abrir la cámara del sistema (conflicto "cámara en uso" conocido en Samsung que causaba intent fallido silencioso), y lo reanuda tras volver (`_resumeScannerIfNeeded()`, guard `isRunning` — sin carreras con el auto-start del widget en `resumed`).
2. **Feedback en TODOS los caminos** (antes, `picked == null` retornaba en silencio): cancelado → snackbar "No se capturó ninguna foto. Intenta de nuevo."; excepción → "Error al abrir la cámara: $e". `_pickFromGallery` endurecido igual.
3. **Logs de trazabilidad** `debugPrint('[scanner] …')` en captura, galería, OCR raw (primeros 120 chars) y parseado (kcal/macros/savable) → aparecen en logcat con tag `flutter` para diagnóstico sin debugger.
4. `import 'dart:async';` añadido (uso de `unawaited`).

**Validado antes del corte:** `flutter analyze --no-fatal-infos` 0 errores (15 infos baseline); `flutter test` 257/257; APK recompilado con vía A e **instalado** (`adb install -r` Success) y app relanzada (`am start -n com.appmacros.app_macros/.MainActivity`). El **ultimo estado en el teléfono ya lleva el fix**.

**Pasos para retomar tras el reboot (en orden):**
1. Encender Docker Desktop y esperar a que esté listo → `supabase start` (verifica con `supabase status`). El POSTGRES local y el API desaparecen con el reboot.
2. `ipconfig` → confirmar que la IP LAN sigue siendo `192.168.68.114`. Si cambió (DHCP): recompilar con `--dart-define=SUPABASE_URL=http://<IP-nueva>:54321` — el resto del stack no cambia. Si es la misma, el APK ya instalado en el teléfono sigue válido.
3. Verificar teléfono conectado: `%LOCALAPPDATA%\Android\Sdk\platform-tools\adb.exe devices` (debe aparecer el ID del teléfono). Reinstalar si se recompiló.
4. Prueba: **Inicio → "Escanear etiqueta"** (NO desde Alimentos) → toggle superior en **OCR** y texto guía "Encuadra la tabla de información nutricional y toca Capturar" → tocar **Capturar** → debe abrirse la cámara del sistema → foto → "Procesando imagen..." → preview editable → guardar (exige sesión iniciada). Confirmar en Studio `http://127.0.0.1:54323` que quedó en `foods`.
5. Si sigue fallando: capturar `adb logcat -s flutter:* *:S` (o el tag `flutter`) mientras se toca Capiturar y buscar `[scanner]`. El mensaje del snackbar de error (p. ej. `Error al abrir la cámara: …`) ya identifica el paso fallido.
6. Posible mejora pendiente (no urgente): evitar el modo Barcode confuso desde Alimentos, p. ej. mostrar un aviso en modo Barcode al tocar el botón central (hoy no-op).

**⚠️ Working tree SIN commitear — no hacer `git reset --hard`:** parche de tema claro (~18 archivos), el fix de §8.13 (scanner_screen.dart), `PROJECT_PLAN.md` y pendiente del commit inicial de §8.5. Revisar con `git status` antes de tocar git. Si se pierde: el fix de scanner está descrito arriba para re-aplicarlo.

### 8.14 SESIÓN 3 — OCR reforzado (doble intento + parseo por geometría) y cierre de la opción B (2026-09-16)

**Estado:** ✅ COMPLETADO y COMMITEADO — **273/273 tests verdes**, `flutter analyze` 0 errores (15 infos baseline ajenas). El usuario confirmó que el OCR en el teléfono **ya funciona "más o menos bien"**.

**OCR — segunda ronda (mejoras aplicadas en la SESIÓN 2 y documentadas aquí):**

| # | Aspecto | Notas |
|---|---------|-------|
| OCR-1 | `ImagePreprocessor` (nuevo, `lib/features/scanner/data/image_preprocessor.dart`) | Hornea la orientación EXIF (fotos de cámara suelen traer `Orientation=6`, que rompía el OCR), recorta la región central y redimensiona a ~2600 px para agrandar el texto de la tabla. `prepare()` devuelve `PreparedImage` con flags `wasRotated`/`wasResized`. Test: `image_preprocessor_test.dart` |
| OCR-2 | Doble intento en `_processOcrPath` | 1) imagen preprocesada → 2) imagen ORIGINAL (fallback para capturas ya limpias). Gana el mejor parseo guardable y coherente (`best` por `_isAcceptable`) |
| OCR-3 | Parseo por GEOMETRÍA | `MlKitTextService.toLines(RecognizedText)` reconstruye las líneas de la tabla con sus bounding boxes → `OcrNutritionParser.parseLines(lines)` (camino principal); el regex plano `parse(rawText)` queda como respaldo si no hay líneas. `ocr_nutrition_parser_test.dart` ampliado (15→+21 tests) |
| OCR-4 | Auto-scan en vivo | El modo OCR ahora usa cámara en vivo REAL (`CameraController` + `CameraPreview`): bucle `_runOcrAutoScan` toma un fotograma y lo analiza cada ~900 ms (idle). Detección completa y coherente (`isSavable` y `kcal > 0`) → navega al preview SOLO. El botón Capturar queda como respaldo manual |
| OCR-5 | Logs `[scanner]` | Trazabilidad en logcat (OCR raw en fragmentos de 700 chars, parseo, preprocesado) para diagnóstico sin debugger |

**Opción B — mejoras UX pendientes cerradas:**

| # | Aspecto | Estado | Notas |
|---|---------|--------|-------|
| B1 | Tema claro completado | ✅ | Las 7 pantallas de THE-3 ya resolvían (`add_entry_sheet`, `foods`, `food_detail`, `dish_form`, `dish_macro_card`, `dish_detail`, `food_preview`) en el parche previo. **Hueco restante cerrado hoy**: `dishes_screen.dart` (lista de Platillos) usaba `AppColors.neonPurple`/`calories`/`_MicroCircle` directos → ahora con `AppMacroColors.resolve` (encabezado, botón +, tiles y círculos) |
| B2 | Modo Barcode confuso | ✅ | Mejora M2 de §8.13: el botón central "Escanear" en modo Barcode ya NO es no-op — `_onBarcodeHelpTap()` muestra SnackBar: "Apunta al código de barras… Para leer una tabla nutricional usa el modo OCR" |
| B3 | `targetWeightKg` | ✅ (verificado, ya estaba en working tree) | Gap de §8.8 cerrado: modelo `UserProfile.targetWeightKg`, `ProfileRepository.update(targetWeightKg:)`, `TargetsEditState.setTargetWeight`, campo "Peso objetivo" en Objetivos persistiendo `target_weight_kg`. Con tests (modelo, repo, widget prellenado + guardado) |
| B4 | Alimentos FatSecret | ✅ (verificado, ya estaba en working tree) | `fatsecret_client` ya devuelve `FoodSource.fatsecret` (antes `user`): los resultados de búsqueda (id `fatsecret_*`) no son editables/eliminables en el detalle. Los ítems fatsecret persistidos ANTES con `source=user` siguen editables (transitorio, sin marcador fiable para migrarlos) — pendiente anotado no bloqueante |

### 8.15 CIERRE DE SESIÓN (2026-09-16) — decidido y commiteado

**Estado:** ✅ sesión cerrada por el usuario ("quedamos por hoy"). Working tree **limpio**, 273/273 tests verdes, analyze 0 errores.

**Decisión confirmada hoy por el usuario — D10:** *"la app solo será de uso personal"*. Anotada en el Decision Log (tabla D1–D10) y en §8.5/README: el repositorio **no se hará público**, el secret de FatSecret en `api_config.dart` queda aceptado (H4 resuelto por decisión) y **no** se añadirá remoto/CI.

**Log de commits de la sesión:**
- `b0ace50` — deuda consolidada + opción B cerrada (tema claro `dishes_screen`, aviso modo Barcode, `targetWeightKg` y `FatSecret source` verificados, OCR §8.14 documentado)
- `9737142` — PROJECT_PLAN: hash real del commit de deuda
- `ee97d49` — D10: repo de uso personal (privado), H4 resuelto

**Cómo retomar la próxima sesión:**
1. `git status` (debe estar limpio) y revisar §8.14 si se quiere contexto de la opción B.
2. Pendientes anotados (no urgentes, sin fecha): ítems FatSecret antiguos con `source=user` siguen editables en el detalle (transitorio, sin marcador para migrarlos); mover el secret de FatSecret a variables de entorno si algún día el repo se hiciera público (hoy innecesario por D10); Fase 5 Garmin **pausada** hasta que Garmin reabra su programa de desarrolladores.
3. Sin cambios pendientes de código — se puede pasar directamente a cualquier nueva tarea.

### 8.4 Notas de instalación relevantes (contexto de sesión)

- `winget` existe pero NO está en el PATH de sesiones no interactivas: usar ruta completa `%LOCALAPPDATA%\Microsoft\WindowsApps\winget.exe`.
- Paquetes NO disponibles en winget: Flutter SDK y Supabase CLI → se instalaron manualmente (zip oficial de Google; release de GitHub `supabase/cli`).
- Las instalaciones elevadas (Docker, JDK, WSL) requirieron aceptar UAC por parte del usuario.
- El shell es PowerShell 5.1: los errores de "RemoteException" en stderr de comandos nativos (`java -version`, etc.) son ruido benigno de codificación, no fallos reales.

### 8.5 Notas técnicas de Fase 1 (leer antes de tocar dependencias o BD)

- **`hive_generator` DESCARTADO**: es incompatible con `json_serializable` ≥ 6.13 (exige `source_gen ^1.0` vs `^4.x`). Los TypeAdapters de Hive se escribirán a mano cuando se implemente la caché offline (Fases 3–4). NO volver a añadir `hive_generator` sin resolver ese conflicto.
- **Riverpod quedó en 2.6.1** (v3 disponible pero no resuelta por el solver con este SDK). API estable v2; evaluar migración a v3 más adelante.
- **Lección de los tests SQL**: `NOW()` es constante dentro de una transacción — cualquier test que verifique `updated_at` debe usar sentencias independientes, no un solo bloque `DO`.
- El primer `flutter build apk --debug` descargó NDK/Build-Tools/Platforms/CMake automáticamente (~6 min). Builds siguientes serán mucho más rápidos.
- Repo git inicializado y con **commit inicial `ec70b7c`** («Estado inicial: app de macros completa (Fases 1-4 + D8) y dashboard con datos reales», 197 archivos, 2026-08-30). Working tree limpio, sin remoto aún (queda **sin usar** — decisión D10: repo personal, nunca público). Nota H4 **RESUELTA (D10, 2026-09-16)**: el secret de FatSecret viaja aceptado en `api_config.dart`; no hace falta moverlo a variables de entorno porque el repo no se hará público.

### 8.6 Notas técnicas de Fase 2 (leer antes de continuar)

- **URL de Supabase para emulador Android**: usar `http://10.0.2.2:54321` (no `127.0.0.1`, que es el localhost del emulador, no del host).
- **Enum `ActivityLevel.very` vs `veryActive`**: el CHECK constraint de BD espera `'very'`, no `'veryActive'`. Siempre alinear nombres de enums de Dart con los valores CHECK de BD.
- **`supabase_flutter` v2.17+ usa `publishableKey`** en vez de `anonKey` (deprecated). Pero el valor sigue siendo el JWT de anon key.
- **Auth types**: `AuthState` y `AuthChangeEvent` se importan de `supabase_flutter`. `WidgetRef` NO tiene `.mounted` — eliminar esos guards.
- **GRANT necesario además de RLS**: crear las políticas RLS no otorga permisos base al rol `authenticated`. Hay que hacer `GRANT SELECT, INSERT, UPDATE, DELETE ON <tabla> TO authenticated` explícitamente.
- **Constraints CHECK en JSONB**: Supabase local (PostgreSQL 15) valida CHECK constraints al INSERT/UPDATE. Si el formato del JSONB cambia, hay que crear una migración nueva para DROP el constraint viejo y ADD el nuevo.
- **`onAuthStateChange`** emite eventos continuamente. Se recomienda escuchar en `initState` de un widget raíz (`AppMacros`) y cancelar en `dispose`.
- **`MacroSplit`** ahora guarda `protein_g_per_kg` + `fat_g_per_kg` en JSONB (no porcentajes). Los carbohidratos se calculan como remainder: `(targetKcal − proteinKcal − fatKcal) / 4`.
- **Flujo de macros (D3 actualizado)**: 1) Proteína = weightKg × proteinGPerKg, 2) Grasa = weightKg × fatGPerKg, 3) Carbos = (targetKcal − P×4 − G×9) / 4. Defaults: 2.0 g/kg prot, 1.0 g/kg grasa.

### 8.16 INICIO — Garmin Connect Personal API (2026-10-25)

**Estado:** sincronización personal implementada en código; falta validarla con la clave y datos reales del usuario.

- Garmin ofrece una API Personal para leer los datos propios mediante una clave que se crea desde Garmin Connect Web. La clave tiene expiración seleccionable (30, 90, 180 días o un año) y solo se muestra una vez; los tokens de acceso duran 24 horas. Fuentes: [FAQ oficial](https://developer.garmin.com/gc-developer-program/personal/personal-faq) y [descripción de niveles](https://developer.garmin.com/gc-developer-program/overview/).
- `lib/features/garmin/data/garmin_personal_api_service.dart`: valida la clave contra el endpoint de token antes de guardarla en `FlutterSecureStorage`; consulta `GET /weight-service/weight/range/{startDate}/{endDate}?includeAll=true` en ventana de hasta 52 semanas.
- `GarminConnectScreen` permite guardar/reemplazar/eliminar la clave y lanzar la sincronización manual. Los datos se importan a `weight_logs` como fuente `garmin`; usa `weightPk` cuando esté presente y como alternativa timestamp o fecha+valor para formar el ID idempotente.
- La respuesta Garmin para mediciones de peso usa gramos; el importador convierte explícitamente a kg. Los errores de persistencia por registro no interrumpen el lote; la pantalla resume importados, omitidos y fallidos.
- `WeightRepository.upsertGarminWeight` persiste el pesaje con `user_id` de la sesión autenticada y actualiza por `(user_id, garmin_summary_id)`.
- La conexión es local a este teléfono y cuenta personal: no se sube la clave ni el token a Supabase. La API Personal no debe confundirse con la Business API (webhooks push/OAuth para aplicaciones de varias personas).
- **Pendiente de la siguiente sesión:** crear la clave desde Garmin Connect y verificar con datos reales que el endpoint responde en la cuenta, el envelope coincide con el contrato y los pesajes aparecen correctamente en el historial. La conversión de unidades sigue el contrato de Garmin (gramos); no se intentará inferir la unidad por el valor.
- El OAuth empresarial + webhook de las secciones históricas no es usado por la API Personal. Conservarlo identificado como implementación legacy hasta decidir si se elimina; no solicitar `client_id/client_secret` para esta app personal.

### 8.17 CONTINUACIÓN — mejoras Garmin y estado de ejecución (2026-10-25)

- La pantalla solo marca la clave configurada tras obtener correctamente un token Personal API; claves vacías o rechazadas no se guardan. El token es temporal y no se persiste.
- La conversión de `weight` ahora es explícitamente `gramos / 1000`; se eliminó la heurística por umbral `> 300`.
- IDs de importación priorizan `weightPk`; fallback a timestamp y, si no viene, fecha + peso. La persistencia continúa con upsert por `(user_id, garmin_summary_id)`.
- Si un pesaje individual falla al guardarse, el lote sigue procesando los demás. La UI informa importados, omitidos por datos incompletos y fallidos.
- Análisis ejecutado: `dart analyze lib/features/garmin lib/features/weight` terminó sin errores; reportó 5 issues informativos de estilo (`prefer_initializing_formals`, dos en el OAuth legacy y tres en constructores existentes/nuevo). No se ejecutó la suite de pruebas.
- Intento de build: `flutter build apk --debug` y reintentos con `--no-pub`/`--verbose` quedaron sin salida. La compilación se detuvo; el APK existente en `build/app/outputs/flutter-apk/app-debug.apk` es previo a estos cambios y no debe instalarse para probarlos.
- Diagnóstico: Docker Desktop no estaba ejecutándose (Docker no pudo abrir `dockerDesktopLinuxEngine`); `supabase status` tampoco pudo completarse desde la sesión por falta de acceso de escritura a `%USERPROFILE%\\.supabase\\telemetry.json`. `adb.exe` existe en el SDK configurado, pero no se confirmó ningún dispositivo conectado porque el entorno aislado resolvió `%LOCALAPPDATA%` a una ruta sandbox.
- **Para retomar:** iniciar Docker Desktop, ejecutar `supabase start`, confirmar la IP LAN del PC para `SUPABASE_URL`, conectar el teléfono con depuración USB y generar un APK debug nuevo antes de ingresar la clave en Ajustes → Garmin. No pedir ni pegar la clave en el chat; ingresarla solamente en la app.

### 8.18 FIX — guardar Objetivos fallaba en Supabase (2026-10-25)

- **Síntoma:** en Ajustes → Objetivos, cambiar el objetivo y pulsar Guardar no persistía nada.
- **Causa raíz:** `ProfileRepository.update` usaba `.upsert(data)` con un payload parcial. `upsert` genera `INSERT ... ON CONFLICT`, y PostgreSQL valida los `NOT NULL` del tuple de INSERT (`email`, `sex`, `birth_date`, etc.) **antes** de resolver el conflicto, aunque la fila ya exista. Log de Postgres: `null value in column "email" of relation "profiles" violates not-null constraint`.
- **Fix:** `lib/features/settings/data/profile_repository.dart` ahora hace `.update(data).eq('id', uid)`. Verificado en la BD local con un UPDATE parcial dentro de transacción (`UPDATE 1` + `ROLLBACK`).
- **Tests:** `profile_repository_test.dart` espera `PATCH` y el filtro `id=eq.<uid>`; nuevo test de regresión en `targets_edit_screen_test.dart` («cambiar el objetivo y guardar persiste el nuevo valor»). Resultado: `flutter analyze` 0 errores (18 infos preexistentes) y **277/277 tests verdes**.
- **Datos:** los guardados fallidos habían insertado 3 `weight_logs` manuales de 113.0 kg (00:38, 00:39 y 00:44 UTC). Se eliminaron los dos más antiguos y se conservó el más reciente (00:44:54 UTC) como peso actual.
- **Estado WIP relacionado:** el atajo «Peso» se quitó del dashboard y las entradas de Ajustes/rutas `/weight` y `/garmin` no son accesibles desde la UI; pendiente decidir si se restauran o se retiran definitivamente. El APK en `build/` sigue siendo anterior a estos cambios; el build/instalación quedó para otra sesión.

### 8.19 Cálculo de metas: Katch-McArdle, déficit en % y g/kg sobre masa magra (2026-11-24)

- **Motivo:** los carbos (macro residual) salían demasiado altos. El factor de actividad y el déficit fijo (−500/−300 kcal) inflaban la meta, y todo ese exceso iba a carbos. Con 113 kg y 35 % de grasa, Mifflin y los g/kg sobre peso total también distorsionaban.
- **Motor** (`lib/core/services/mifflin_st_jeor.dart`): con `bodyFatPct`, el BMR usa **Katch-McArdle** (`370 + 21.6 × masa magra`) y los g/kg de proteína/grasa se aplican sobre la **masa magra**. Sin % de grasa se mantiene Mifflin y el peso total. Nuevo `calculateBreakdown` → `EnergyBreakdown` (fórmula, BMR, mantenimiento, ajuste %, meta, masa magra).
- **Ajuste en % del TDEE** (ya no kcal fijas): defaults Definición −15 %, Recomp −10 %, Volumen +10 %. Opciones: Definición −10/−15/−20/−25, Recomp 0/−5/−10, Volumen +5/+10/+15. Al cambiar de objetivo, el ajuste vuelve al default.
- **BD:** migración `20261124000000_add_body_fat_and_adjustment_pct.sql` → `profiles.body_fat_pct` (3–70, opcional) y `profiles.calorie_adjustment_pct` (−30..20, NULL = default del objetivo). **Pendiente de aplicar** (`supabase migration up --local`, junto con `20261025143000_update_goal_constraint.sql`).
- **UI Objetivos:** campo opcional «Grasa corporal (%)» (vaciarlo vuelve a Mifflin), chips de déficit/superávit, tarjeta con el desglose BMR → mantenimiento → ajuste → meta y aviso si la meta queda por debajo del BMR. Etiqueta «g/kg sobre masa magra (X kg)» o «sobre peso total». El onboarding no cambia: los perfiles nuevos usan Mifflin y el ajuste por defecto.
- **Caso de ejemplo:** perfil sedentario en definición. Con 95 kg, 30 % de grasa, −15 % y 2.2/0.9 salen unas **1843 kcal, 146 g de proteína, 60 g de grasa y ~180 g de carbos**.
- **Verificación:** `flutter analyze` 0 errores (18 infos preexistentes). **286/286 tests verdes** (+9: Katch-McArdle, masa magra, breakdown, caso real y 4 widget tests de Objetivos).

### 8.20 Peso fuera de la app; Garmin → calorías activas (2026-11-24)

- **Decisión del usuario:** el peso se consulta en Garmin Connect y **la app ya no lleva historial de peso**. Garmin se usa para traer las **calorías activas del día** y compararlas con lo que se come. Mejoras 5 y 6 (recalcular por cambios de peso, tendencia/TDEE adaptativo) **descartadas**.
- **Peso actual en el perfil:** migración `20261124010000_add_profile_weight.sql` → `profiles.weight_kg` (20–300), con backfill desde el último `weight_logs`. La tabla `weight_logs` **no se borra**. Objetivos lee y guarda el peso en el perfil (no guarda el 70 por defecto si el campo no se tocó). El onboarding ahora guarda `weight_kg`.
- **Eliminado:** `lib/features/weight/` (pantalla, repo, providers, gráfica), `WeightEntry`, sus tests y el fake, el CSV de peso de la exportación (ahora 2 archivos) y la dependencia `fl_chart`.
- **Garmin Personal API:** `GarminPersonalApiService.syncActiveCalories()` consulta `GET /usersummary-service/usersummary/daily?calendarDate=YYYY-MM-DD` para los últimos 7 días. Toma `activeKilocalories` (o `total − bmr`), nunca el total: el BMR ya está en la meta. Guarda con `BurnLogRepository.upsertGarmin` (`source='garmin'`, `garmin_summary_id='daily-<fecha>'`) y **reemplaza el valor manual de ese día**. Endpoint y campos tomados de clientes comunitarios: **verificar con la clave real**. El servicio deja en logcat (`[garmin]`) las claves del resumen si falta el dato.
- **UI:** ruta `/garmin` y tile «Garmin · Calorías activas del día» en Ajustes → Datos. En el Diario, la fila pasa a «Calorías activas: N kcal» (con «· Garmin» si viene de Garmin) y hay un botón «Sincronizar con Garmin» si la clave está guardada. El diálogo manual aclara «Solo actividad, sin el metabolismo basal».
- **Verificación:** `flutter analyze` 0 errores. **258/258 tests verdes**: −37 de peso eliminados; +6 de parseo de Garmin y +3 de sincronización en el diario.
- **Pendiente:** aplicar las 3 migraciones (`supabase migration up --local`), APK nuevo y probar la sincronización con la clave real.

### 8.21 Migración a Supabase Cloud (2026-12-02)
- La app ya **no depende del PC ni de Docker**: apunta por defecto a Supabase Cloud (proyecto `app-macros`, ref `uxkgvfwitbgieoasoalo`, us-east-2, Postgres 17). `api_config.dart` trae URL y *publishable key* como `defaultValue` (la key es pública por diseño; RLS protege los datos). La *secret/service_role key* nunca va en el cliente.
- Esquema subido con `supabase link` + `supabase db push` (8 migraciones). Fix necesario: en la nube no existe `uuid_generate_v4()` en el search_path → `init_schema` y `add_burn_logs` usan `gen_random_uuid()`.
- Datos copiados del local a la nube (usuario con la misma contraseña, perfil, daily_targets; `foods` desde el seed).
- Android: `INTERNET` añadido al manifiesto principal (faltaba para release); `usesCleartextTraffic` solo en el manifiesto **debug** (para seguir desarrollando contra el Supabase local por HTTP).
- Release: R8 fallaba por clases de ML Kit de otros alfabetos → `android/app/proguard-rules.pro` con `-dontwarn` y enlazado en `build.gradle.kts`. Release sigue firmado con claves debug (uso personal, D10).
- Desarrollo local opcional: `--dart-define=SUPABASE_URL=http://10.0.2.2:54321 --dart-define=SUPABASE_ANON_KEY=<anon local>`.
- Pendiente: probar en el teléfono (login + Objetivos: actividad, % de grasa y objetivo) y validar la sincronización Garmin con la key real.
