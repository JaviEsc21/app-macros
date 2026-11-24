-- Actualizar CHECK constraint de goal a los nuevos valores
-- Volumen (limpio) / Definición / Recomposición corporal
ALTER TABLE public.profiles DROP CONSTRAINT IF EXISTS profiles_goal_check;

ALTER TABLE public.profiles
  ADD CONSTRAINT profiles_goal_check
    CHECK (goal IN ('cleanBulk', 'cut', 'recomp'));
