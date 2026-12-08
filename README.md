# App Macros

**Contador de calorías y macros en español, gratuito y de código abierto.**
*A free, open-source, Spanish-first calorie and macro tracker (Flutter + Supabase).*

Registra lo que comes, escanea etiquetas nutricionales y códigos de barras, y sigue metas diarias calculadas con fórmulas transparentes, incluido el cálculo sobre **masa magra** para personas con un % de grasa alto.

> **English summary:** App Macros calculates daily calorie and macro targets (Mifflin-St Jeor, or Katch-McArdle on lean body mass when body fat % is known), logs meals by day, reads Mexican/Spanish nutrition labels with on-device OCR, scans barcodes via Open Food Facts, and imports daily active calories from Garmin for comparison. The UI is in Spanish. MIT licensed.

## Qué hace

- **Metas diarias transparentes**: BMR → gasto total (TDEE) → ajuste en % según el objetivo → macros. La pantalla muestra todo el desglose y avisa si la meta queda por debajo del metabolismo basal.
- **Cálculo sobre masa magra**: con el % de grasa usa Katch-McArdle y aplica los g/kg de proteína y grasa sobre la masa magra, para que no salgan inflados con un peso alto.
- **Diario** por día y comida (desayuno, comida, cena, snack). Cada registro guarda sus macros, así que editar un alimento no cambia el historial.
- **Escáner**:
  - **Código de barras** → Open Food Facts (con caché).
  - **Etiqueta nutricional (OCR en el dispositivo)** → lee etiquetas en español y normaliza todo a "por 100 g".
- **Búsqueda de alimentos**: alimentos propios, catálogo precargado y FatSecret (opcional).
- **Platillos**: recetas con ingredientes y macros por ración.
- **Garmin**: importa las **calorías activas** del día solo para comparar; no se suman a la meta, para no "comerse" el ejercicio.
- **Exportar a CSV** (compatible con Excel en español) y tema claro/oscuro.

Explicación completa del funcionamiento: [docs/contexto_app.md](docs/contexto_app.md). Fórmulas y un ejemplo: [docs/calculo_de_macros.md](docs/calculo_de_macros.md).

## Stack

| Capa | Tecnología |
|---|---|
| App | Flutter (Dart), Riverpod, go_router |
| Datos y cuentas | Supabase (Auth + PostgreSQL con Row Level Security) |
| OCR | Google ML Kit (en el dispositivo) |
| Código de barras | mobile_scanner + Open Food Facts |
| Búsqueda extra | FatSecret Platform API (opcional) |

## Cómo usarla con tu propio Supabase

1. Instala Flutter (canal estable) y la [Supabase CLI](https://supabase.com/docs/guides/cli).
2. Clona el repo e instala las dependencias:
   ```sh
   flutter pub get
   ```
3. Crea un proyecto gratuito en [supabase.com](https://supabase.com) y sube el esquema:
   ```sh
   supabase link --project-ref <tu-project-ref>
   supabase db push
   ```
4. Copia `secrets.example.json` a `secrets.json` (está en `.gitignore`) y, si quieres resultados de FatSecret, pon tus claves. Sin ellas la app funciona igual.
5. Compila apuntando a tu proyecto:
   ```sh
   flutter run --dart-define-from-file=secrets.json \
     --dart-define=SUPABASE_URL=https://<tu-project-ref>.supabase.co \
     --dart-define=SUPABASE_ANON_KEY=<tu-publishable-key>
   ```

Para desarrollar en local con Docker: `supabase start` y usa `http://10.0.2.2:54321` como `SUPABASE_URL` en el emulador de Android.

> **Seguridad:** la *publishable key* de Supabase es pública por diseño; los datos de cada usuario los protegen las políticas RLS. Nunca pongas la *secret/service_role key* en la app.

## Tests

```sh
flutter test
flutter analyze
```

La integración continua (GitHub Actions) corre el análisis y los tests en cada push y pull request.

## Contribuir

Los issues y pull requests son bienvenidos, sobre todo para:

- más formatos de etiquetas nutricionales en el OCR,
- traducción al inglés,
- soporte de iOS.

## Licencia

[MIT](LICENSE)
