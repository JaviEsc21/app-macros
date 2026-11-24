-- Peso actual en el perfil: la app deja de llevar historial de peso (se
-- consulta en Garmin Connect). Se usa solo para calcular las metas.
-- La tabla weight_logs NO se borra (datos históricos conservados).
ALTER TABLE public.profiles
  ADD COLUMN IF NOT EXISTS weight_kg NUMERIC(5,2)
    CHECK (weight_kg BETWEEN 20 AND 300);

-- Backfill con el último registro de weight_logs de cada usuario.
UPDATE public.profiles p
SET weight_kg = w.weight_kg
FROM (
  SELECT DISTINCT ON (user_id) user_id, weight_kg
  FROM public.weight_logs
  ORDER BY user_id, logged_at DESC
) w
WHERE w.user_id = p.id
  AND p.weight_kg IS NULL;
