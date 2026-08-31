-- ============================================================
-- Seed: Alimentos de ejemplo con categorias
-- Datos nutricionales por 100g (estandarizados)
-- Todos con user_id = NULL (alimentos globales)
-- ============================================================

-- Agregar columna category si no existe
ALTER TABLE public.foods ADD COLUMN IF NOT EXISTS category TEXT NOT NULL DEFAULT 'other'
CHECK (category IN ('protein', 'carbs', 'fruits', 'vegetables', 'other'));
CREATE INDEX IF NOT EXISTS idx_foods_category ON foods(category);

DELETE FROM foods WHERE user_id IS NULL;

-- === PROTEINAS ===
INSERT INTO foods (source, name, brand, serving_size_g, calories_kcal, protein_g, carbs_g, fat_g, fiber_g, sugar_g, sodium_mg, user_id, category) VALUES
('openfoodfacts', 'Pechuga de pollo cruda', NULL, 100, 165, 31, 0, 3.6, 0, 0, 74, NULL, 'protein'),
('openfoodfacts', 'Pechuga de pollo cocida', NULL, 100, 165, 31, 0, 3.6, 0, 0, 54, NULL, 'protein'),
('openfoodfacts', 'Muslo de pollo sin piel', NULL, 100, 177, 28, 0, 7, 0, 0, 84, NULL, 'protein'),
('openfoodfacts', 'Pollo entero crudo', NULL, 100, 215, 18, 0, 15, 0, 0, 75, NULL, 'protein'),
('openfoodfacts', 'Huevo entero crudo', NULL, 100, 155, 13, 1.1, 11, 0, 1.1, 124, NULL, 'protein'),
('openfoodfacts', 'Clara de huevo', NULL, 100, 52, 11, 0.7, 0.2, 0, 0.7, 166, NULL, 'protein'),
('openfoodfacts', 'Yema de huevo', NULL, 100, 322, 16, 3.6, 27, 0, 0.6, 48, NULL, 'protein'),
('openfoodfacts', 'Atun en agua lata', 'Herdez', 100, 116, 26, 0, 0.8, 0, 0, 338, NULL, 'protein'),
('openfoodfacts', 'Atun en aceite lata', 'Herdez', 100, 198, 24, 0, 11, 0, 0, 306, NULL, 'protein'),
('openfoodfacts', 'Salmon fresco crudo', NULL, 100, 208, 20, 0, 13, 0, 0, 59, NULL, 'protein'),
('openfoodfacts', 'Salmon ahumado', NULL, 100, 177, 21, 0, 10, 0, 0, 630, NULL, 'protein'),
('openfoodfacts', 'Tilapia fresca', NULL, 100, 128, 26, 0, 2.7, 0, 0, 52, NULL, 'protein'),
('openfoodfacts', 'Camaron cocido', NULL, 100, 99, 24, 0.2, 0.3, 0, 0, 111, NULL, 'protein'),
('openfoodfacts', 'Pescado blanco', NULL, 100, 90, 19, 0, 1, 0, 0, 70, NULL, 'protein'),
('openfoodfacts', 'Carne de res molida 90/10', NULL, 100, 176, 20, 0, 10, 0, 0, 75, NULL, 'protein'),
('openfoodfacts', 'Carne de res molida 80/20', NULL, 100, 254, 17, 0, 20, 0, 0, 66, NULL, 'protein'),
('openfoodfacts', 'Bistec de res', NULL, 100, 271, 26, 0, 18, 0, 0, 54, NULL, 'protein'),
('openfoodfacts', 'Filete de res', NULL, 100, 217, 26, 0, 12, 0, 0, 50, NULL, 'protein'),
('openfoodfacts', 'Costilla de res', NULL, 100, 250, 22, 0, 18, 0, 0, 72, NULL, 'protein'),
('openfoodfacts', 'Lomo de cerdo', NULL, 100, 143, 26, 0, 3.5, 0, 0, 48, NULL, 'protein'),
('openfoodfacts', 'Pierna de cerdo', NULL, 100, 196, 25, 0, 10, 0, 0, 52, NULL, 'protein'),
('openfoodfacts', 'Chuleta de cerdo', NULL, 100, 231, 25, 0, 14, 0, 0, 55, NULL, 'protein'),
('openfoodfacts', 'Tocino', NULL, 100, 541, 37, 1.4, 42, 0, 0, 1717, NULL, 'protein'),
('openfoodfacts', 'Jamon de pavo', NULL, 100, 104, 18, 1.5, 3, 0, 1.5, 1120, NULL, 'protein'),
('openfoodfacts', 'Jamon serrano', NULL, 100, 241, 28, 0, 14, 0, 0, 1500, NULL, 'protein'),
('openfoodfacts', 'Salchicha de pavo', NULL, 100, 170, 14, 2, 12, 0, 1, 850, NULL, 'protein'),
('openfoodfacts', 'Pavo molido', NULL, 100, 150, 21, 0, 7, 0, 0, 60, NULL, 'protein'),
('openfoodfacts', 'Sardinas en lata', NULL, 100, 208, 25, 0, 11, 0, 0, 390, NULL, 'protein'),
('openfoodfacts', 'Mojarra frita', NULL, 100, 220, 22, 5, 12, 0, 0, 80, NULL, 'protein'),
('openfoodfacts', 'Pescado frito empanizado', NULL, 100, 260, 18, 12, 16, 0, 0, 320, NULL, 'protein'),
('openfoodfacts', 'Tofu firme', NULL, 100, 144, 17, 3, 9, 2.3, 0.7, 14, NULL, 'protein'),
('openfoodfacts', 'Tofu suave', NULL, 100, 76, 8, 1.9, 4.8, 0.3, 0.6, 7, NULL, 'protein'),
('openfoodfacts', 'Tempeh', NULL, 100, 192, 20, 8, 11, 0, 0, 9, NULL, 'protein'),
('openfoodfacts', 'Frijol negro cocido', NULL, 100, 132, 8.9, 23.7, 0.5, 8.7, 0.3, 1, NULL, 'protein'),
('openfoodfacts', 'Frijol pinto cocido', NULL, 100, 143, 9, 26, 0.7, 9, 0.5, 1, NULL, 'protein'),
('openfoodfacts', 'Frijol rojo cocido', NULL, 100, 127, 8.7, 22.8, 0.5, 7.4, 0.3, 2, NULL, 'protein'),
('openfoodfacts', 'Lenteja cocida', NULL, 100, 116, 9, 20, 0.4, 7.9, 1.8, 2, NULL, 'protein'),
('openfoodfacts', 'Garbanzo cocido', NULL, 100, 164, 8.9, 27, 2.6, 7.6, 4.8, 7, NULL, 'protein'),
('openfoodfacts', 'Edamame', NULL, 100, 121, 12, 9, 5, 5, 2.2, 5, NULL, 'protein'),
('openfoodfacts', 'Carne molida de soya', NULL, 100, 133, 15, 7, 5.5, 4, 1.5, 6, NULL, 'protein'),
('openfoodfacts', 'Chorizo de res', NULL, 100, 275, 17, 2, 22, 0, 0, 1050, NULL, 'protein'),
('openfoodfacts', 'Longaniza', NULL, 100, 310, 18, 1, 26, 0, 0, 1200, NULL, 'protein'),
('openfoodfacts', 'Carne de res deshebrada', NULL, 100, 180, 26, 0, 8, 0, 0, 65, NULL, 'protein'),
('openfoodfacts', 'Pollo deshebrado', NULL, 100, 160, 28, 0, 5, 0, 0, 70, NULL, 'protein');

-- === CARBOHIDRATOS ===
INSERT INTO foods (source, name, brand, serving_size_g, calories_kcal, protein_g, carbs_g, fat_g, fiber_g, sugar_g, sodium_mg, user_id, category) VALUES
('openfoodfacts', 'Arroz blanco cocido', NULL, 100, 130, 2.7, 28, 0.3, 0.4, 0, 1, NULL, 'carbs'),
('openfoodfacts', 'Arroz integral cocido', NULL, 100, 124, 2.7, 26, 0.9, 1.8, 0, 5, NULL, 'carbs'),
('openfoodfacts', 'Avena cruda', 'Quaker', 100, 389, 17, 66, 7, 11, 0, 2, NULL, 'carbs'),
('openfoodfacts', 'Avena cocida', NULL, 100, 68, 2.4, 12, 1.4, 1.7, 0, 3, NULL, 'carbs'),
('openfoodfacts', 'Pan blanco bimbo', 'Bimbo', 100, 265, 9, 49, 3.2, 2.7, 5.4, 490, NULL, 'carbs'),
('openfoodfacts', 'Pan integral', 'Bimbo', 100, 247, 13, 41, 3.4, 7, 6, 400, NULL, 'carbs'),
('openfoodfacts', 'Pan de caja blanco', NULL, 100, 252, 8, 48, 3.5, 2, 4.5, 550, NULL, 'carbs'),
('openfoodfacts', 'Tortilla de maiz', 'Guerrero', 100, 218, 5.7, 44, 3.3, 5.3, 1.1, 110, NULL, 'carbs'),
('openfoodfacts', 'Tortilla de harina', 'Guerrero', 100, 312, 8, 48, 9, 3, 3, 530, NULL, 'carbs'),
('openfoodfacts', 'Papa cocida al horno', NULL, 100, 93, 2.5, 21, 0.1, 1.5, 0.8, 6, NULL, 'carbs'),
('openfoodfacts', 'Papa frita', NULL, 100, 312, 3.4, 41, 15, 3.8, 0.3, 210, NULL, 'carbs'),
('openfoodfacts', 'Papa al microondas', NULL, 100, 95, 2, 21, 0.1, 1.5, 0.8, 7, NULL, 'carbs'),
('openfoodfacts', 'Camote al horno', NULL, 100, 90, 2, 21, 0.1, 3.3, 6.5, 36, NULL, 'carbs'),
('openfoodfacts', 'Pasta cocida', NULL, 100, 158, 5.8, 31, 0.9, 1.8, 0.6, 1, NULL, 'carbs'),
('openfoodfacts', 'Espagueti cocido', NULL, 100, 158, 5.8, 31, 0.9, 1.8, 0.6, 1, NULL, 'carbs'),
('openfoodfacts', 'Fideo cocido', NULL, 100, 158, 5.8, 31, 0.9, 1.8, 0.6, 1, NULL, 'carbs'),
('openfoodfacts', 'Harina de trigo', NULL, 100, 364, 10, 76, 1, 2.7, 0.3, 2, NULL, 'carbs'),
('openfoodfacts', 'Cereal Corn Flakes', 'Kellogg', 100, 357, 7, 84, 0.3, 1.3, 8.1, 729, NULL, 'carbs'),
('openfoodfacts', 'Cereal integral', 'Kellogg', 100, 379, 11, 73, 2, 11, 13, 400, NULL, 'carbs'),
('openfoodfacts', 'Maiz cocido', NULL, 100, 96, 3.4, 21, 1.5, 2.7, 3.2, 1, NULL, 'carbs'),
('openfoodfacts', 'Elote cocido', NULL, 100, 96, 3.4, 21, 1.5, 2.7, 3.2, 1, NULL, 'carbs'),
('openfoodfacts', 'Amaranto inflado', NULL, 100, 371, 14, 64, 7, 7, 0, 10, NULL, 'carbs'),
('openfoodfacts', 'Muesli', NULL, 100, 354, 12, 60, 6, 8, 13, 30, NULL, 'carbs'),
('openfoodfacts', 'Galletas de animalitos', NULL, 100, 448, 7, 71, 14, 1.7, 16, 500, NULL, 'carbs'),
('openfoodfacts', 'Pan dulce concha', NULL, 100, 365, 7, 56, 13, 2, 18, 280, NULL, 'carbs'),
('openfoodfacts', 'Chilaquiles (base)', NULL, 100, 210, 5, 28, 9, 3, 1, 420, NULL, 'carbs'),
('openfoodfacts', 'Totopos de maiz', NULL, 100, 480, 7, 63, 23, 4, 1, 600, NULL, 'carbs'),
('openfoodfacts', 'Hot cake Mezcla', 'Aunt Jemima', 100, 380, 6, 72, 6, 1.8, 14, 620, NULL, 'carbs'),
('openfoodfacts', 'Tostada de maiz', NULL, 100, 300, 6, 55, 6, 3, 0, 350, NULL, 'carbs'),
('openfoodfacts', 'Sopa de fideo seca', NULL, 100, 370, 10, 72, 3, 3, 2, 600, NULL, 'carbs');

-- === FRUTAS ===
INSERT INTO foods (source, name, brand, serving_size_g, calories_kcal, protein_g, carbs_g, fat_g, fiber_g, sugar_g, sodium_mg, user_id, category) VALUES
('openfoodfacts', 'Platano', NULL, 100, 89, 1.1, 23, 0.3, 2.6, 12, 1, NULL, 'fruits'),
('openfoodfacts', 'Manzana roja', NULL, 100, 52, 0.3, 14, 0.2, 2.4, 10, 1, NULL, 'fruits'),
('openfoodfacts', 'Manzana verde', NULL, 100, 52, 0.3, 14, 0.2, 2.4, 10, 1, NULL, 'fruits'),
('openfoodfacts', 'Naranja', NULL, 100, 47, 0.9, 12, 0.1, 2.4, 9.4, 0, NULL, 'fruits'),
('openfoodfacts', 'Mandarina', NULL, 100, 53, 0.8, 13, 0.3, 1.8, 10, 2, NULL, 'fruits'),
('openfoodfacts', 'Fresa', NULL, 100, 32, 0.7, 7.7, 0.3, 2, 4.9, 1, NULL, 'fruits'),
('openfoodfacts', 'Uva', NULL, 100, 69, 0.7, 18, 0.2, 0.9, 16, 2, NULL, 'fruits'),
('openfoodfacts', 'Mango', NULL, 100, 60, 0.8, 15, 0.4, 1.6, 14, 2, NULL, 'fruits'),
('openfoodfacts', 'Pina', NULL, 100, 50, 0.5, 13, 0.1, 1.4, 10, 1, NULL, 'fruits'),
('openfoodfacts', 'Sandia', NULL, 100, 30, 0.6, 7.6, 0.2, 0.4, 6.2, 1, NULL, 'fruits'),
('openfoodfacts', 'Melon', NULL, 100, 34, 0.8, 8.2, 0.2, 0.9, 7.8, 16, NULL, 'fruits'),
('openfoodfacts', 'Papaya', NULL, 100, 43, 0.5, 11, 0.3, 1.7, 7.8, 8, NULL, 'fruits'),
('openfoodfacts', 'Aguacate', NULL, 100, 160, 2, 9, 15, 6.7, 0.7, 7, NULL, 'fruits'),
('openfoodfacts', 'Limon', NULL, 100, 29, 1.1, 9.3, 0.3, 2.8, 2.5, 2, NULL, 'fruits'),
('openfoodfacts', 'Toronja', NULL, 100, 42, 0.8, 11, 0.1, 1.6, 7, 0, NULL, 'fruits'),
('openfoodfacts', 'Pera', NULL, 100, 57, 0.4, 15, 0.1, 3.1, 10, 1, NULL, 'fruits'),
('openfoodfacts', 'Durazno', NULL, 100, 39, 0.9, 10, 0.3, 1.5, 8.4, 0, NULL, 'fruits'),
('openfoodfacts', 'Cereza', NULL, 100, 63, 1.1, 16, 0.2, 2.1, 13, 0, NULL, 'fruits'),
('openfoodfacts', 'Arandano', NULL, 100, 57, 0.7, 14, 0.3, 2.4, 10, 1, NULL, 'fruits'),
('openfoodfacts', 'Kiwi', NULL, 100, 61, 1.1, 15, 0.5, 3, 9, 3, NULL, 'fruits'),
('openfoodfacts', 'Guayaba', NULL, 100, 68, 2.6, 14, 0.9, 5.4, 8.9, 2, NULL, 'fruits'),
('openfoodfacts', 'Granada', NULL, 100, 83, 1.7, 19, 1.2, 4, 14, 3, NULL, 'fruits'),
('openfoodfacts', 'Coco fresco', NULL, 100, 354, 3.3, 15, 33, 9, 6.2, 20, NULL, 'fruits'),
('openfoodfacts', 'Ciruela', NULL, 100, 46, 0.7, 11, 0.3, 1.4, 9.9, 0, NULL, 'fruits'),
('openfoodfacts', 'Higo fresco', NULL, 100, 74, 0.8, 19, 0.3, 2.9, 16, 1, NULL, 'fruits'),
('openfoodfacts', 'Maracuya', NULL, 100, 97, 2.2, 23, 0.7, 10.4, 11, 28, NULL, 'fruits'),
('openfoodfacts', 'Mora', NULL, 100, 43, 1.4, 10, 0.5, 5.3, 4.9, 1, NULL, 'fruits'),
('openfoodfacts', 'Platano macho verde cocido', NULL, 100, 122, 1.3, 32, 0.2, 2.3, 3.2, 6, NULL, 'fruits'),
('openfoodfacts', 'Tuna (fruta de nopal)', NULL, 100, 41, 0.9, 9.6, 0.5, 3.6, 6, 4, NULL, 'fruits');

-- === VERDURAS ===
INSERT INTO foods (source, name, brand, serving_size_g, calories_kcal, protein_g, carbs_g, fat_g, fiber_g, sugar_g, sodium_mg, user_id, category) VALUES
('openfoodfacts', 'Brocoli cocido', NULL, 100, 35, 2.4, 7.2, 0.4, 3.3, 1.4, 41, NULL, 'vegetables'),
('openfoodfacts', 'Espinaca cruda', NULL, 100, 23, 2.9, 3.6, 0.4, 2.2, 0.4, 79, NULL, 'vegetables'),
('openfoodfacts', 'Lechuga romana', NULL, 100, 17, 1.2, 3.3, 0.3, 2.1, 1.2, 8, NULL, 'vegetables'),
('openfoodfacts', 'Tomate jitomate', NULL, 100, 18, 0.9, 3.9, 0.2, 1.2, 2.6, 5, NULL, 'vegetables'),
('openfoodfacts', 'Zanahoria', NULL, 100, 41, 0.9, 10, 0.2, 2.8, 4.7, 69, NULL, 'vegetables'),
('openfoodfacts', 'Cebolla blanca', NULL, 100, 40, 1.1, 9.3, 0.1, 1.7, 4.2, 4, NULL, 'vegetables'),
('openfoodfacts', 'Chile jalapeno', NULL, 100, 29, 0.9, 5.4, 0.4, 1.5, 3.6, 3, NULL, 'vegetables'),
('openfoodfacts', 'Chile serrano', NULL, 100, 32, 1.7, 6.7, 0.6, 2.8, 4.1, 10, NULL, 'vegetables'),
('openfoodfacts', 'Chile habanero', NULL, 100, 40, 1.9, 8.8, 0.4, 1.5, 0.3, 9, NULL, 'vegetables'),
('openfoodfacts', 'Pimiento rojo', NULL, 100, 31, 1, 6, 0.3, 2.1, 4.2, 4, NULL, 'vegetables'),
('openfoodfacts', 'Pimiento verde', NULL, 100, 20, 0.9, 4.6, 0.2, 1.7, 2.4, 3, NULL, 'vegetables'),
('openfoodfacts', 'Pepino', NULL, 100, 15, 0.7, 3.6, 0.1, 0.5, 1.7, 2, NULL, 'vegetables'),
('openfoodfacts', 'Calabacita italiana', NULL, 100, 17, 1.2, 3.1, 0.3, 1, 2.5, 8, NULL, 'vegetables'),
('openfoodfacts', 'Ejote', NULL, 100, 31, 1.8, 7, 0.1, 3.4, 3.3, 6, NULL, 'vegetables'),
('openfoodfacts', 'Champinon', NULL, 100, 22, 3.1, 3.3, 0.3, 1, 2, 5, NULL, 'vegetables'),
('openfoodfacts', 'Coliflor cruda', NULL, 100, 25, 1.9, 5, 0.3, 2, 1.9, 30, NULL, 'vegetables'),
('openfoodfacts', 'Berenjena', NULL, 100, 25, 1, 6, 0.2, 3, 3.5, 2, NULL, 'vegetables'),
('openfoodfacts', 'Apio', NULL, 100, 14, 0.7, 3, 0.2, 1.6, 1.3, 80, NULL, 'vegetables'),
('openfoodfacts', 'Nopales cocidos', NULL, 100, 22, 2.2, 3.8, 0.2, 2.5, 1.1, 12, NULL, 'vegetables'),
('openfoodfacts', 'Chayote cocido', NULL, 100, 19, 0.8, 4.5, 0.1, 1.7, 1.7, 3, NULL, 'vegetables'),
('openfoodfacts', 'Jicama cruda', NULL, 100, 38, 0.7, 9, 0.1, 4.9, 1.8, 4, NULL, 'vegetables'),
('openfoodfacts', 'Verdolaga', NULL, 100, 20, 2, 3.4, 0.4, 0, 0, 15, NULL, 'vegetables'),
('openfoodfacts', 'Elote amarillo cocido', NULL, 100, 96, 3.4, 21, 1.5, 2.7, 3.2, 1, NULL, 'vegetables'),
('openfoodfacts', 'Chile poblano', NULL, 100, 20, 1, 4.3, 0.1, 1.2, 2.6, 4, NULL, 'vegetables'),
('openfoodfacts', 'Chile guajillo', NULL, 100, 314, 10, 63, 6, 14, 16, 31, NULL, 'vegetables'),
('openfoodfacts', 'Chile ancho', NULL, 100, 325, 12, 58, 10, 17, 13, 29, NULL, 'vegetables'),
('openfoodfacts', 'Rabanos', NULL, 100, 16, 0.7, 3.4, 0.1, 1.6, 1.9, 6, NULL, 'vegetables'),
('openfoodfacts', 'Betabel cocido', NULL, 100, 44, 1.7, 10, 0.2, 2, 7, 53, NULL, 'vegetables'),
('openfoodfacts', 'Brocoli crudo', NULL, 100, 34, 2.8, 7, 0.4, 2.6, 1.7, 33, NULL, 'vegetables'),
('openfoodfacts', 'Calabaza de Castilla cocida', NULL, 100, 26, 1.1, 6.5, 0.1, 0.5, 2.8, 2, NULL, 'vegetables');

-- === INGREDIENTES ===
INSERT INTO foods (source, name, brand, serving_size_g, calories_kcal, protein_g, carbs_g, fat_g, fiber_g, sugar_g, sodium_mg, user_id, category) VALUES
('openfoodfacts', 'Frijoles charros', NULL, 100, 155, 8.5, 18, 5, 6, 0.8, 420, NULL, 'other'),
('openfoodfacts', 'Frijoles refritos', NULL, 100, 130, 7, 14, 5, 4, 0.5, 380, NULL, 'other'),
('openfoodfacts', 'Proteina en polvo (1 scoope)', NULL, 30, 120, 24, 3, 1.5, 0, 1, 130, NULL, 'other');

-- Verificar
SELECT category, COUNT(*) as total FROM foods WHERE user_id IS NULL GROUP BY category ORDER BY category;
