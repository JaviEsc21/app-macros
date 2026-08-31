-- ============================================================
-- FIX: Actualizar constraint de macro_split al nuevo formato g/kg
-- Formato anterior: {"protein": 0.30, "carbs": 0.40, "fat": 0.30}
-- Formato nuevo:    {"protein_g_per_kg": 2.0, "fat_g_per_kg": 1.0}
-- ============================================================

-- 1. Eliminar el constraint viejo que suma protein+carbs+fat = 1.0
ALTER TABLE profiles DROP CONSTRAINT IF EXISTS chk_macro_split_sum;

-- 2. Eliminar el CHECK viejo que exige key 'protein'
ALTER TABLE profiles DROP CONSTRAINT IF EXISTS profiles_macro_split_check;

-- 3. Actualizar DEFAULT
ALTER TABLE profiles ALTER COLUMN macro_split
    SET DEFAULT '{"protein_g_per_kg": 2.0, "fat_g_per_kg": 1.0}'::jsonb;

-- 4. Nuevo CHECK: debe tener las keys correctas
ALTER TABLE profiles ADD CONSTRAINT profiles_macro_split_check
    CHECK (
        (macro_split->>'protein_g_per_kg') IS NOT NULL AND
        (macro_split->>'fat_g_per_kg') IS NOT NULL
    );
