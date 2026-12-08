# App de Macros: qué es y cómo funciona

## Para qué es

Es una app personal (uso propio, en Android) para **contar calorías y macros** (proteína, carbohidratos y grasa) con un objetivo claro: **bajar de peso de forma controlada**, con dieta libre pero en déficit calórico.

La idea es simple:

1. La app calcula **cuánto comer al día** (calorías y macros) a partir del perfil.
2. Registras lo que comes en un **diario**.
3. Ves en todo momento **cuánto llevas y cuánto te falta**.
4. Comparas lo que comes con las **calorías activas** que registra Garmin.

El **peso no se lleva en la app**: se consulta en Garmin Connect. La app solo guarda el peso actual dentro del perfil, para calcular las metas.

---

## Recorrido de uso

### 1. Cuenta y primer arranque

- Registro con nombre, correo y contraseña (hay que confirmar el correo). También hay "olvidé mi contraseña".
- La primera vez se completa un **onboarding** de 4 pasos:
  1. **Sexo y fecha de nacimiento** (se escribe como `dd/mm/aaaa` o se elige en el calendario; mínimo 18 años).
  2. **Altura y peso**.
  3. **Nivel de actividad y objetivo**.
  4. **Reparto de macros** (g/kg de proteína y grasa), con vista previa de las calorías y macros resultantes.
- Al terminar, la app guarda el perfil y calcula las metas diarias.

### 2. Inicio

- Saludo con el nombre ("Buenas tardes, Ana 👋") y la fecha.
- **Resumen del día**: calorías consumidas frente a la meta, y barras de proteína, carbohidratos y grasa.
- **Acciones rápidas**: agregar alimento, escanear etiqueta, escanear código de barras.
- **Comidas de hoy**.

### 3. Diario

- Registro por día, con navegación entre fechas y botón "Hoy".
- Cada día se divide en **Desayuno, Comida, Cena y Snack**.
- Para añadir algo se busca un **alimento** (se indican los gramos) o un **platillo** (se indican las raciones).
- Cada registro **guarda una copia de sus macros** en ese momento: si luego editas el alimento, los días pasados no cambian.
- **Calorías activas** del día: se escriben a mano o se sincronizan desde Garmin (ver más abajo).

### 4. Alimentos

Todos los alimentos se guardan **por 100 g**. Al buscar, la app junta varias fuentes:

| Fuente | Qué aporta |
|---|---|
| Mis alimentos | Los que creaste o guardaste tú |
| Catálogo | ~136 alimentos precargados más los productos ya escaneados |
| FatSecret | Ingredientes crudos: frutas, verduras, carnes, etc. |

- Puedes **crear y editar** tus propios alimentos.
- Un alimento que se usa en algún platillo no se puede borrar hasta quitarlo de ese platillo.

### 5. Escáner

Dos modos:

- **Código de barras** → busca el producto en **Open Food Facts**. Si lo encuentra, lo guarda en el catálogo para no volver a buscarlo.
- **Etiqueta nutricional (OCR)** → fotografías la tabla nutrimental. La app lee el texto, extrae calorías y macros (etiquetas en español, mexicanas o españolas) y **convierte todo a "por 100 g"**.

En los dos casos ves una vista previa, puedes corregir los valores y luego guardas el alimento.

### 6. Platillos

- Un platillo es una **receta con ingredientes** (alimentos y gramos de cada uno).
- La app suma los macros de los ingredientes y muestra los **totales** y los valores **por ración**.
- **Una ración equivale a 100 g del platillo.**
- Se pueden marcar como favoritos, duplicar y eliminar.

### 7. Ajustes

- **Mi perfil**: nombre, sexo y fecha de nacimiento.
- **Objetivos**: peso, altura, % de grasa corporal, actividad, objetivo, ajuste de calorías y g/kg de proteína y grasa. Recalcula **en vivo** y muestra el desglose (BMR → TDEE → meta).
- **Apariencia**: tema claro, oscuro o del sistema.
- **Garmin**: conectar y sincronizar las calorías activas.
- **Exportar datos**: genera 2 archivos CSV (comidas y calorías activas) listos para abrir en Excel.

---

## Cómo se calculan las metas

Son cuatro pasos: **metabolismo basal → gasto del día → ajuste según el objetivo → reparto en macros**.

### Paso 1. Metabolismo basal (BMR): lo que gastas en reposo

- **Si el perfil tiene el % de grasa → Katch-McArdle** (más preciso cuando hay mucha grasa, porque usa solo la masa magra):
  - Masa magra = `peso × (1 − %grasa / 100)`
  - BMR = `370 + 21.6 × masa magra`
- **Si no lo tiene → Mifflin-St Jeor**:
  - Hombre: `10 × peso + 6.25 × altura − 5 × edad + 5`
  - Mujer: `10 × peso + 6.25 × altura − 5 × edad − 161`

### Paso 2. Gasto total del día (TDEE) = BMR × factor de actividad

| Nivel | Factor |
|---|---|
| Sedentario | ×1.2 |
| Ligero | ×1.375 |
| Moderado | ×1.55 |
| Activo / Muy activo | más alto |

### Paso 3. Meta de calorías = TDEE ± un porcentaje según el objetivo

| Objetivo | Opciones | Por defecto |
|---|---|---|
| Definición (bajar grasa) | −10, −15, −20, −25 % | −15 % |
| Recomposición | 0, −5, −10 % | −10 % |
| Volumen limpio (subir) | +5, +10, +15 % | +10 % |

Si la meta queda por debajo del BMR, la app muestra un aviso.

### Paso 4. Reparto en macros

- **Proteína** = g/kg × masa de referencia (por defecto 2.0 g/kg)
- **Grasa** = g/kg × masa de referencia (por defecto 1.0 g/kg)
- **Carbohidratos** = lo que sobra: `(meta − proteína × 4 − grasa × 9) / 4`

La **masa de referencia** es la **masa magra** si hay % de grasa; si no, el peso total. Con un % de grasa alto esto evita que la proteína y la grasa salgan excesivas.

### Ejemplo

Persona de ejemplo: hombre, 30 años, 175 cm, 95 kg, 30 % de grasa, Sedentario, Definición −15 %:

| Paso | Resultado |
|---|---|
| Masa magra | 95 × 0.70 = **66.5 kg** |
| BMR (Katch-McArdle) | 370 + 21.6 × 66.5 = **1806 kcal** |
| TDEE | 1806 × 1.2 = **2168 kcal** |
| Meta | 2168 × 0.85 = **1843 kcal** |
| Proteína | 2.0 × 66.5 = **133 g** |
| Grasa | 1.0 × 66.5 = **67 g** |
| Carbohidratos | (1843 − 532 − 599) / 4 = **178 g** |

Déficit de ~325 kcal/día ≈ **0.3 kg de grasa por semana** (325 × 7 ÷ 7700).

Más detalle: [calculo_de_macros.md](calculo_de_macros.md).

---

## Garmin: calorías activas

- Garmin se usa **solo para las calorías activas del día**, no para el peso.
- Se conecta desde **Ajustes → Garmin** con la API personal de Garmin Connect.
- Al sincronizar, la app trae las calorías activas de **los últimos 7 días**. Son solo las del movimiento y el ejercicio, **sin el metabolismo basal**, para no contarlo dos veces.
- En el diario se ve "Calorías activas: N kcal · Garmin" y puedes compararlo con lo que comiste.
- Las calorías activas **no suben la meta del día**: la meta ya incluye la actividad habitual (el factor de actividad). Sirven de referencia.
- Si no usas Garmin, puedes escribirlas a mano.

---

## Decisiones importantes

| Decisión | Por qué |
|---|---|
| Sin seguimiento de peso en la app | Ya está en Garmin Connect; aquí solo el peso actual para calcular |
| Katch-McArdle cuando hay % de grasa | Mifflin sobreestima el gasto cuando hay mucha grasa |
| Macros sobre masa magra | Evita proteína y grasa infladas con un peso alto |
| Déficit en % del TDEE, no en kcal fijas | Se adapta solo si cambian el peso o la actividad |
| Carbohidratos como "lo que sobra" | Proteína y grasa son las prioridades; los carbos rellenan |
| Calorías activas solo como referencia | Evita "comerse" el ejercicio y frenar el déficit |
| Alimentos siempre por 100 g | Un solo formato para buscar, escanear y comparar |
| Cada registro guarda sus macros | Editar un alimento no cambia el historial |
| Uso personal | App privada, sin publicar en tiendas |
