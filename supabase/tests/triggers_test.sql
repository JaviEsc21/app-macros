-- ============================================================================
-- Tests funcionales de triggers de negocio (tarea Fase 1 #1.4)
-- Criterio de done: "insert/update/delete ingrediente → totales correctos"
--
-- Escenario base: food con ración 100 g → 200 kcal, 10P/20C/5F/1Fibra/2Azúcar/50Na
--   ×1.5 (150 g) → 300 kcal, 15/30/7.5/1.5/3/75
--   ×0.5 (50 g)  → 100 kcal,  5/10/2.5/0.5/1/25
--
-- Ejecutar como superusuario con ON_ERROR_STOP=1.
-- RLS queda fuera del alcance aquí (postgres bypassa RLS); ver schema_test.sql
-- y Studio para verificar políticas.
-- ============================================================================

DO $$
DECLARE
    u1 UUID;
    f_food UUID;
    f_dish UUID;
    ing1 UUID;
    ing2 UUID;
    d RECORD;
BEGIN
    ------------------------------------------------------------------
    -- Setup: usuario, perfil, alimento y platillo de prueba
    ------------------------------------------------------------------
    u1 := gen_random_uuid();

    INSERT INTO auth.users (
        instance_id, id, aud, role, email, encrypted_password,
        email_confirmed_at, created_at, updated_at,
        raw_app_meta_data, raw_user_meta_data
    ) VALUES (
        '00000000-0000-0000-0000-000000000000', u1, 'authenticated',
        'authenticated', 'trigger-test@test.local', 'x',
        NOW(), NOW(), NOW(), '{"provider":"email","providers":["email"]}', '{}'
    );

    INSERT INTO public.profiles (id, email, sex, birth_date, height_cm,
                                 activity_level, goal)
    VALUES (u1, 'trigger-test@test.local', 'male', '1990-01-01', 175,
            'moderate', 'lose');

    INSERT INTO public.foods (
        user_id, source, name, serving_size_g,
        calories_kcal, protein_g, carbs_g, fat_g, fiber_g, sugar_g, sodium_mg
    ) VALUES (
        u1, 'user', 'Pollo prueba', 100,
        200, 10, 20, 5, 1, 2, 50
    ) RETURNING id INTO f_food;

    INSERT INTO public.dishes (user_id, name)
    VALUES (u1, 'Platillo prueba') RETURNING id INTO f_dish;

    ------------------------------------------------------------------
    -- T1: INSERT ingrediente 150 g → calc_* escalado ×1.5 (Trigger A)
    ------------------------------------------------------------------
    INSERT INTO public.dish_ingredients (dish_id, food_id, quantity_g)
    VALUES (f_dish, f_food, 150) RETURNING id INTO ing1;

    SELECT * INTO d FROM public.dish_ingredients WHERE id = ing1;
    IF d.calc_calories_kcal <> 300 OR d.calc_protein_g <> 15
       OR d.calc_carbs_g <> 30 OR d.calc_fat_g <> 7.5
       OR d.calc_fiber_g <> 1.5 OR d.calc_sugar_g <> 3
       OR d.calc_sodium_mg <> 75 THEN
        RAISE EXCEPTION 'T1 FALLO: macros escalados incorrectos (% % % %)',
            d.calc_calories_kcal, d.calc_protein_g, d.calc_carbs_g, d.calc_fat_g;
    END IF;

    ------------------------------------------------------------------
    -- T2: totales del platillo tras 1er ingrediente (Trigger B)
    ------------------------------------------------------------------
    SELECT * INTO d FROM public.dishes WHERE id = f_dish;
    IF d.total_calories_kcal <> 300 OR d.total_protein_g <> 15
       OR d.total_carbs_g <> 30 OR d.total_fat_g <> 7.5 THEN
        RAISE EXCEPTION 'T2 FALLO: totales tras INSERT incorrectos';
    END IF;

    ------------------------------------------------------------------
    -- T3: 2º ingrediente 50 g → totales = suma de ambos (400 kcal)
    ------------------------------------------------------------------
    INSERT INTO public.dish_ingredients (dish_id, food_id, quantity_g)
    VALUES (f_dish, f_food, 50) RETURNING id INTO ing2;

    SELECT * INTO d FROM public.dishes WHERE id = f_dish;
    IF d.total_calories_kcal <> 400 OR d.total_protein_g <> 20
       OR d.total_carbs_g <> 40 OR d.total_fat_g <> 10
       OR d.total_fiber_g <> 2 OR d.total_sugar_g <> 4
       OR d.total_sodium_mg <> 100 THEN
        RAISE EXCEPTION 'T3 FALLO: totales con 2 ingredientes incorrectos';
    END IF;

    ------------------------------------------------------------------
    -- T4: UPDATE cantidad 150→200 → recalcula calc_* y totales (500 kcal)
    ------------------------------------------------------------------
    UPDATE public.dish_ingredients SET quantity_g = 200 WHERE id = ing1;

    SELECT * INTO d FROM public.dish_ingredients WHERE id = ing1;
    IF d.calc_calories_kcal <> 400 OR d.calc_protein_g <> 20 THEN
        RAISE EXCEPTION 'T4a FALLO: recálculo tras UPDATE incorrecto';
    END IF;

    SELECT * INTO d FROM public.dishes WHERE id = f_dish;
    IF d.total_calories_kcal <> 500 OR d.total_protein_g <> 25
       OR d.total_carbs_g <> 50 OR d.total_fat_g <> 12.5 THEN
        RAISE EXCEPTION 'T4b FALLO: totales tras UPDATE incorrectos';
    END IF;

    ------------------------------------------------------------------
    -- T5: DELETE 2º ingrediente → totales vuelven a los del restante
    ------------------------------------------------------------------
    DELETE FROM public.dish_ingredients WHERE id = ing2;

    SELECT * INTO d FROM public.dishes WHERE id = f_dish;
    IF d.total_calories_kcal <> 400 OR d.total_protein_g <> 20 THEN
        RAISE EXCEPTION 'T5 FALLO: totales tras DELETE incorrectos';
    END IF;

    ------------------------------------------------------------------
    -- T6: sin ingredientes → todos los totales en 0
    ------------------------------------------------------------------
    DELETE FROM public.dish_ingredients WHERE dish_id = f_dish;

    SELECT * INTO d FROM public.dishes WHERE id = f_dish;
    IF d.total_calories_kcal <> 0 OR d.total_protein_g <> 0
       OR d.total_carbs_g <> 0 OR d.total_fat_g <> 0
       OR d.total_fiber_g <> 0 OR d.total_sugar_g <> 0
       OR d.total_sodium_mg <> 0 THEN
        RAISE EXCEPTION 'T6 FALLO: totales deberían ser 0 sin ingredientes';
    END IF;

    ------------------------------------------------------------------
    -- T7: ON DELETE RESTRICT — no se puede borrar alimento en uso
    ------------------------------------------------------------------
    INSERT INTO public.dish_ingredients (dish_id, food_id, quantity_g)
    VALUES (f_dish, f_food, 100);

    BEGIN
        DELETE FROM public.foods WHERE id = f_food;
        RAISE EXCEPTION 'T7 FALLO: se permitió borrar alimento en uso';
    EXCEPTION
        WHEN foreign_key_violation THEN
            RAISE NOTICE 'OK T7: RESTRICT bloquio borrado de alimento en uso';
    END;

    ------------------------------------------------------------------
    -- T8: CHECK macro_split debe sumar exactamente 1.0
    ------------------------------------------------------------------
    BEGIN
        UPDATE public.profiles
        SET macro_split = '{"protein": 0.3, "carbs": 0.4, "fat": 0.4}'
        WHERE id = u1;
        RAISE EXCEPTION 'T8 FALLO: se acepto macro_split que suma 1.1';
    EXCEPTION
        WHEN check_violation THEN
            RAISE NOTICE 'OK T8: macro_split invalido rechazado';
    END;

    ------------------------------------------------------------------
    -- T9: meal_logs exige XOR entre food_id y dish_id
    ------------------------------------------------------------------
    BEGIN
        INSERT INTO public.meal_logs (user_id, meal_type, quantity_g,
                                      logged_calories_kcal)
        VALUES (u1, 'lunch', 100, 200);
        RAISE EXCEPTION 'T9a FALLO: log sin food ni dish fue aceptado';
    EXCEPTION
        WHEN check_violation THEN
            RAISE NOTICE 'OK T9a: meal_log sin origen rechazado';
    END;

    ------------------------------------------------------------------
    -- Limpieza de objetos con FK (el usuario se elimina al final,
    -- tras T10 que requiere una transacción separada — ver abajo)
    ------------------------------------------------------------------
    DELETE FROM public.dishes WHERE id = f_dish;
    DELETE FROM public.foods WHERE id = f_food;

    RAISE NOTICE 'OK: 9/9 tests de triggers pasaron (T1-T9)';
END $$;

-- ============================================================================
-- T10: trigger updated_at en profiles.
-- NOW() es constante dentro de una transacción, así que esta prueba debe
-- correr como sentencias independientes (cada una = su propia transacción).
-- ============================================================================
SELECT updated_at AS t0
FROM public.profiles WHERE email = 'trigger-test@test.local'
\gset

UPDATE public.profiles SET full_name = 'Test'
WHERE email = 'trigger-test@test.local';

SELECT CASE WHEN updated_at > :'t0'::timestamptz
            THEN 'OK T10: updated_at automatico funciona'
            ELSE 'T10 FALLO: updated_at no cambio' END AS t10_result
FROM public.profiles WHERE email = 'trigger-test@test.local';

-- Limpieza final: borra usuario (cascade elimina el perfil)
DELETE FROM auth.users WHERE email = 'trigger-test@test.local';
