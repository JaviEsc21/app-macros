# App Macros

Aplicación de **conteo de macros y control de peso** (uso personal, gratuita).

Interfaz 100% en español. Permite registrar lo que comes (onboarding calcula tus metas diarias de proteína, grasa y carbohidratos), escanear productos con el código de barras o con OCR de etiquetas, armar platillos, llevar el registro de peso y visualizar el progreso en un dashboard.

## Funcionalidades

- **Onboarding**: metas de proteína y grasa en g/kg de peso corporal; los carbohidratos se calculan como saldo de calorías. Los objetivos se pueden re-editar desde Ajustes → Objetivos.
- **Diario**: comidas con fecha, cantidad y momento (desayuno/almuerzo/comida/cena/snack). Resumen del día con calorías, macros y saldo (meta − ingeridas + gastadas).
- **Alimentos**: búsqueda por nombre, código de barras (Open Food Facts con caché local), OCR de etiquetas (Google ML Kit, en el dispositivo), FatSecret y **alimentos propios** (crear, editar y eliminar desde el detalle).
- **Platillos**: combinaciones de alimentos reutilizables.
- **Peso**: registro manual con gráfica de 30 días. Preparado para sincronización Garmin (pausa externa, ver sección "Estado").
- **Calorías gastadas**: registro manual diario (validado entre 0 y 10000 kcal), pensado para integrar Garmin/Vívosmart 5 cuando el programa lo permita.
- **Dashboard**: resumen del día, progreso de macros y tendencia de peso.
- **Ajustes**: perfil, objetivos, **tema** (claro/oscuro/sistema, persistente) y **exportar datos** a 3 archivos CSV compatibles con Excel es-MX (comidas, peso y gasto) compartibles desde el sistema.

## Estado del proyecto

- **Suite de tests**: 255/255 verdes. `flutter analyze --fatal-infos` sin errores (las 15 infos restantes son baseline ajeno: archivos preexistentes con `prefer_initializing_formals`, `use_build_context_synchronously`, etc.).
- **Fase 5 — Garmin Health en pausa externa (2026-08-30)**: Garmin suspendió su programa de desarrolladores; el peso y las calorías gastadas se registran manualmente. La arquitectura de datos (tablas, migraciones, Edge Function) está lista para reanudar la integración.
- Plan de proyecto y registro de decisiones: [PROJECT_PLAN.md](PROJECT_PLAN.md).

## Stack técnico

| Capa | Tecnología |
|---|---|
| Cliente | Flutter (Dart SDK ^3.13) |
| Estado | Riverpod 2 (StateNotifier + providers) |
| Navegación | go_router |
| Backend | Supabase (Auth + PostgreSQL + RLS) |
| OCR | google_mlkit_text_recognition (on-device) |
| Código de barras | mobile_scanner |
| APIs de alimentos | Open Food Facts, FatSecret |
| Gráficas | fl_chart |
| Datos | Supabase PostgreSQL como Single Source of Truth (con cachés locales para escaneo) |

## Requisitos

- Flutter SDK (canal estable, Dart ^3.13)
- Docker (para el emulador local de Supabase)
- Supabase CLI
- Un emulador/dispositivo Android para el escáner (cámara)

## Configuración

1. `flutter pub get`
2. Variables de entorno / configuración en `lib/core/config/api_config.dart`:
   - `supabaseUrl` y `supabaseAnonKey`
   - credenciales de FatSecret (`clientId`/`clientSecret`)
   > **Nota (H4)**: el `apiSecret` de FatSecret viaja en el cliente. Aceptado por decisión D10 (uso personal, repo privado) — solo habría que moverlo a variables de entorno con build de staging si algún día se publicara el repositorio.
3. Emulador local de Supabase:
   ```sh
   supabase start
   flutter run
   ```
   - En emulador Android, apuntar a `http://10.0.2.2:54321` (el `localhost` del emulador no es el del equipo).
4. Migraciones de base de datos en `supabase/migrations/` (se aplican con `supabase db reset` si partes de cero).

## Tests

```sh
flutter test                 # suite completa
flutter analyze --fatal-infos # análisis estricto (0 errores)
```

## Estructura

- `lib/features/` — funcionalidades por dominio (diary, scanner, foods, dishes, weight, home, settings, auth, onboarding…)
- `lib/core/` — modelo, tema y utilidades
- `supabase/migrations/` — esquema SQL versionado
- `test/` — tests por feature