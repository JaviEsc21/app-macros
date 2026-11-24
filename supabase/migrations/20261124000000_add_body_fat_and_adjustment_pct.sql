-- % de grasa corporal (opcional) y ajuste calórico en % sobre mantenimiento.
--  * body_fat_pct: si existe, el BMR se calcula con Katch-McArdle y los g/kg
--    de proteína/grasa se aplican sobre la masa magra.
--  * calorie_adjustment_pct: déficit (negativo) o superávit (positivo) en % del
--    TDEE. NULL = default según el objetivo (calculado en Flutter, D4).
ALTER TABLE public.profiles
  ADD COLUMN IF NOT EXISTS body_fat_pct NUMERIC(4,1)
    CHECK (body_fat_pct BETWEEN 3 AND 70),
  ADD COLUMN IF NOT EXISTS calorie_adjustment_pct SMALLINT
    CHECK (calorie_adjustment_pct BETWEEN -30 AND 20);
