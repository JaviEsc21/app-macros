import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../main.dart';
import '../core/models/food.dart';
import '../features/auth/presentation/login_screen.dart';
import '../features/auth/presentation/register_screen.dart';
import '../features/auth/presentation/forgot_password_screen.dart';
import '../features/onboarding/presentation/onboarding_screen.dart';
import '../features/home/presentation/home_shell.dart';
import '../features/home/presentation/dashboard_screen.dart';
import '../features/diary/presentation/diary_screen.dart';
import '../features/foods/presentation/foods_screen.dart';
import '../features/foods/presentation/food_detail_screen.dart';
import '../features/foods/presentation/food_edit_screen.dart';
import '../features/settings/presentation/settings_screen.dart';
import '../features/settings/presentation/profile_edit_screen.dart';
import '../features/settings/presentation/targets_edit_screen.dart';
import '../features/scanner/presentation/scanner_screen.dart';
import '../features/scanner/presentation/food_preview_screen.dart';
import '../features/scanner/domain/ocr_parsed_nutrition.dart';
import '../features/scanner/domain/scanner_mode.dart';
import '../features/dishes/presentation/dishes_screen.dart';
import '../features/dishes/presentation/dish_form_screen.dart';
import '../features/dishes/presentation/dish_detail_screen.dart';
import '../features/weight/presentation/weight_screen.dart';
import '../features/garmin/presentation/garmin_connect_screen.dart';

/// Estado de autenticación — ahora basado en Supabase real.
enum AuthStatus { unauthenticated, authenticated, onboarding }

/// Provider que escucha los cambios de sesión de Supabase.
final authStateProvider = StateProvider<AuthStatus>((ref) {
  // Estado inicial: verificar si ya hay sesión
  final session = supabase.auth.currentSession;
  if (session != null) {
    return AuthStatus.authenticated;
  }
  return AuthStatus.unauthenticated;
});

/// Listener global para cambios de auth de Supabase.
void authStateListener(AuthState data, WidgetRef ref) {
  final event = data.event;
  final session = data.session;

  switch (event) {
    case AuthChangeEvent.signedIn:
    case AuthChangeEvent.tokenRefreshed:
      if (session != null) {
        // Verificar si tiene perfil (onboarding)
        supabase
            .from('profiles')
            .select('id')
            .eq('id', session.user.id)
            .maybeSingle()
            .then((profile) {
              if (profile == null) {
                ref.read(authStateProvider.notifier).state =
                    AuthStatus.onboarding;
              } else {
                ref.read(authStateProvider.notifier).state =
                    AuthStatus.authenticated;
              }
            });
      }
      break;

    case AuthChangeEvent.signedOut:
      ref.read(authStateProvider.notifier).state = AuthStatus.unauthenticated;
      break;

    default:
      break;
  }
}

final routerProvider = Provider<GoRouter>((ref) {
  final authStatus = ref.watch(authStateProvider);

  return GoRouter(
    initialLocation: '/login',
    redirect: (context, state) {
      final isOnboarding = state.matchedLocation == '/onboarding';
      final isAuthRoute =
          state.matchedLocation == '/login' ||
          state.matchedLocation == '/register' ||
          state.matchedLocation == '/forgot-password';

      switch (authStatus) {
        case AuthStatus.unauthenticated:
          if (!isAuthRoute) return '/login';
          return null;

        case AuthStatus.onboarding:
          if (!isOnboarding) return '/onboarding';
          return null;

        case AuthStatus.authenticated:
          if (isAuthRoute || isOnboarding) return '/';
          return null;
      }
    },
    routes: [
      // ─── Auth ───
      GoRoute(
        path: '/login',
        name: 'login',
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: '/register',
        name: 'register',
        builder: (context, state) => const RegisterScreen(),
      ),
      GoRoute(
        path: '/forgot-password',
        name: 'forgotPassword',
        builder: (context, state) => const ForgotPasswordScreen(),
      ),

      // ─── Onboarding ───
      GoRoute(
        path: '/onboarding',
        name: 'onboarding',
        builder: (context, state) => const OnboardingScreen(),
      ),

      // ─── Food Detail (fuera del shell) ───
      GoRoute(
        path: '/foods/detail',
        name: 'foodDetail',
        builder: (context, state) {
          final food = state.extra as Food;
          return FoodDetailScreen(food: food);
        },
      ),
      GoRoute(
        path: '/foods/detail/edit',
        name: 'foodEdit',
        builder: (context, state) {
          final food = state.extra as Food;
          return FoodEditScreen(food: food);
        },
      ),

      // ─── Scanner (fuera del shell, full-screen) ───
      GoRoute(
        path: '/scanner',
        name: 'scanner',
        builder: (context, state) => ScannerScreen(
          initialMode: state.uri.queryParameters['mode'] == 'ocr'
              ? ScannerMode.ocr
              : ScannerMode.barcode,
        ),
      ),

      // ─── Food Preview (fuera del shell, full-screen) ───
      GoRoute(
        path: '/scanner/preview',
        name: 'scannerPreview',
        builder: (context, state) {
          final extra = state.extra as Map<String, dynamic>;
          final parsed = extra['parsed'] as OcrParsedNutrition;
          final source = extra['source'] as FoodSource;
          final existingFood = extra['existingFood'] as Food?;
          return FoodPreviewScreen(
            parsedNutrition: parsed,
            source: source,
            existingFood: existingFood,
          );
        },
      ),

      // ─── Dishes (detalle/formulario fuera del shell, full-screen) ───
      // La lista /dishes vive DENTRO del ShellRoute (pestaña "Platillos"):
      // mantiene la barra de navegación inferior y el acceso a las demás
      // pestañas. Estas dos son páginas con su propio AppBar/back.
      GoRoute(
        path: '/dishes/new',
        name: 'dishesNew',
        builder: (context, state) => const DishFormScreen(),
      ),
      GoRoute(
        path: '/dishes/edit/:dishId',
        name: 'dishesEdit',
        builder: (context, state) {
          final dishId = state.pathParameters['dishId']!;
          return DishFormScreen(editDishId: dishId);
        },
      ),
      GoRoute(
        path: '/dishes/:dishId',
        name: 'dishDetail',
        builder: (context, state) {
          final dishId = state.pathParameters['dishId']!;
          return DishDetailScreen(dishId: dishId);
        },
      ),

      // ─── Peso (fuera del shell, full-screen) ───
      GoRoute(
        path: '/weight',
        name: 'weight',
        builder: (context, state) => const WeightScreen(),
      ),

      // ─── Ajustes: Mi perfil y Objetivos (fuera del shell) ───
      GoRoute(
        path: '/settings/profile',
        name: 'profileEdit',
        builder: (context, state) => const ProfileEditScreen(),
      ),
      GoRoute(
        path: '/settings/targets',
        name: 'targetsEdit',
        builder: (context, state) => const TargetsEditScreen(),
      ),

      // ─── Garmin (fuera del shell, full-screen) ───
      GoRoute(
        path: '/garmin',
        name: 'garmin',
        builder: (context, state) => const GarminConnectScreen(),
      ),

      // ─── Home Shell (con bottom nav) ───
      ShellRoute(
        builder: (context, state, child) => HomeShell(child: child),
        routes: [
          GoRoute(
            path: '/',
            name: 'dashboard',
            builder: (context, state) => const DashboardScreen(),
          ),
          GoRoute(
            path: '/diary',
            name: 'diary',
            builder: (context, state) => const DiaryScreen(),
          ),
          GoRoute(
            path: '/foods',
            name: 'foods',
            builder: (context, state) => const FoodsScreen(),
          ),
          GoRoute(
            path: '/dishes',
            name: 'dishes',
            builder: (context, state) => const DishesScreen(),
          ),
          GoRoute(
            path: '/settings',
            name: 'settings',
            builder: (context, state) => const SettingsScreen(),
          ),
        ],
      ),
    ],
  );
});
