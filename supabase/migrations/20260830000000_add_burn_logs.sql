-- ============================================================
-- Burn Logs: "Calorías gastadas del día" (kcal quemadas por actividad)
-- Decisión D8: un solo valor total por día y usuario, editable (upsert).
-- Fuente inicial: MANUAL. source/garmin_summary_id preparados para cuando
-- Garmin reabra (Vívosmart 5) — el webhook NO se implementa todavía.
-- ============================================================
CREATE TABLE public.burn_logs (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    logged_date DATE NOT NULL DEFAULT CURRENT_DATE,
    calories_kcal INTEGER NOT NULL CHECK (calories_kcal BETWEEN 0 AND 10000),
    source TEXT NOT NULL CHECK (source IN ('manual', 'garmin')),
    garmin_summary_id TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (user_id, logged_date),
    UNIQUE (user_id, garmin_summary_id)
);

-- Trigger updated_at (reutiliza función existente de init_schema §2.1)
CREATE TRIGGER update_burn_logs_updated_at
    BEFORE UPDATE ON public.burn_logs
    FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();

-- RLS
ALTER TABLE public.burn_logs ENABLE ROW LEVEL SECURITY;
CREATE POLICY "burn_logs_all" ON public.burn_logs
    FOR ALL USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);

-- Lección §8.6: RLS no basta, hace falta GRANT base explícito.
GRANT SELECT, INSERT, UPDATE, DELETE ON public.burn_logs TO authenticated;
