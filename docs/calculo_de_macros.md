# Cómo calcula la app los macros

Código: `lib/core/services/mifflin_st_jeor.dart`.

El cálculo tiene cuatro pasos: metabolismo basal → gasto del día → ajuste según el objetivo → reparto en proteína, grasa y carbohidratos.

## 1. Metabolismo basal (BMR): lo que gastas en reposo

La fórmula depende de si el perfil tiene el % de grasa corporal:

- **Sin % de grasa → Mifflin-St Jeor** (estima a partir de peso, altura y edad):
  - Hombre: `10 × peso + 6.25 × altura − 5 × edad + 5`
  - Mujer: `10 × peso + 6.25 × altura − 5 × edad − 161`
- **Con % de grasa → Katch-McArdle** (usa solo la masa magra; más preciso cuando la grasa es alta):
  - Masa magra = `peso × (1 − %grasa / 100)`
  - BMR = `370 + 21.6 × masa magra`

## 2. Gasto total del día (TDEE): BMR × factor de actividad

| Nivel | Factor |
|---|---|
| Sedentario | ×1.2 |
| Ligero | ×1.375 |
| Moderado | ×1.55 |
| Activo / Muy activo | más alto |

Este factor cubre solo la actividad habitual. Las calorías activas de Garmin **no se suman a la meta**: se muestran aparte en el diario para comparar con lo que comes.

## 3. Meta de calorías: TDEE ± un porcentaje según el objetivo

`meta = TDEE × (1 + ajuste / 100)`

| Objetivo | Opciones | Por defecto |
|---|---|---|
| Definición | −10, −15, −20, −25 % | −15 % |
| Recomposición | 0, −5, −10 % | −10 % |
| Volumen limpio | +5, +10, +15 % | +10 % |

Si la meta queda por debajo del BMR, la pantalla de Objetivos muestra un aviso.

## 4. Reparto en macros

- **Proteína** = g/kg × masa de referencia
- **Grasa** = g/kg × masa de referencia
- **Carbohidratos** = lo que sobra: `(meta − proteína × 4 − grasa × 9) / 4`

La **masa de referencia** es la **masa magra** si el perfil tiene el % de grasa; si no, el peso total. Con un % de grasa alto esto marca mucha diferencia: los g/kg sobre el peso total dan cantidades de proteína y grasa excesivas.

Valores por defecto: **2.0 g/kg de proteína** y **1.0 g/kg de grasa** (se pueden cambiar en Objetivos).

## Ejemplo

Datos (persona de ejemplo): hombre, 30 años, 175 cm, 95 kg, 30 % de grasa.

- Masa magra = 95 × (1 − 0.30) = **66.5 kg**

| | Sin % de grasa, Ligero, Recomposición −10 % | Sedentario + 30 % + Definición −15 % |
|---|---|---|
| Fórmula del BMR | Mifflin: 1899 kcal | Katch-McArdle: 1806 kcal |
| TDEE | × 1.375 = 2611 kcal | × 1.2 = 2168 kcal |
| **Meta** | −10 % = **2350 kcal** | −15 % = **1843 kcal** |
| Proteína | 190 g (2.0 × 95 kg) | **133 g** (2.0 × 66.5 kg) |
| Grasa | 95 g (1.0 × 95 kg) | **67 g** (1.0 × 66.5 kg) |
| Carbohidratos | 184 g | **178 g** |

Con la configuración de la derecha el déficit es de unas 325 kcal/día, aproximadamente **0.3 kg por semana** (325 × 7 ÷ 7700 kcal por kg de grasa).

La columna de la izquierda muestra el problema de usar el peso total con mucha grasa corporal: la proteína y la grasa salen muy altas.

### Cómo aplicarlo en la app

En **Objetivos**: elige la actividad, escribe tu **% de grasa corporal**, elige el objetivo y el ajuste → **Guardar**.
