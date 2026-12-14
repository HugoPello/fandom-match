import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/data/auth_repository.dart';
import '../../features/auth/presentation/login_screen.dart';
import '../../features/auth/presentation/register_screen.dart';
import '../../features/chat/presentation/chat_screen.dart';
import '../../features/chat/presentation/matches_screen.dart';
import '../../features/discovery/presentation/discover_screen.dart';
import '../../features/profile/presentation/onboarding_screen.dart';
import '../../features/profile/presentation/profile_screen.dart';
import '../theme/app_colors.dart';
import 'onboarding_gate_provider.dart';

/// Paths tipados de navegación de la aplicación.
abstract final class AppRoutes {
  static const String root = '/';
  static const String login = '/login';
  static const String register = '/register';
  static const String onboarding = '/onboarding';
  static const String discover = '/discover';
  static const String matches = '/matches';
  static const String profile = '/profile';
  static const String chat = '/chat/:matchId';
}

/// Nombres de ruta para navegación tipada con `goNamed` / `pushNamed`.
abstract final class AppRouteNames {
  static const String login = 'login';
  static const String register = 'register';
  static const String onboarding = 'onboarding';
  static const String discover = 'discover';
  static const String matches = 'matches';
  static const String profile = 'profile';
  static const String chat = 'chat';
}

class _RouterRefreshNotifier extends ChangeNotifier {
  void notify() => notifyListeners();
}

/// Router principal de Fandom Match expuesto mediante Riverpod.
///
/// Usa una única instancia de [GoRouter] refrescada mediante [refreshListenable]
/// para preservar el estado de navegación al cambiar la sesión o el onboarding.
final appRouterProvider = Provider<GoRouter>((ref) {
  final refreshNotifier = _RouterRefreshNotifier();
  ref.onDispose(refreshNotifier.dispose);

  ref.listen<String?>(
    currentAuthUserProvider.select((user) => user?.id),
    (_, _) {
      refreshNotifier.notify();
    },
  );
  ref.listen<AsyncValue<OnboardingGateState>>(onboardingGateProvider, (_, _) {
    refreshNotifier.notify();
  });

  final router = GoRouter(
    initialLocation: AppRoutes.root,
    refreshListenable: refreshNotifier,
    redirect: (context, state) {
      final user = ref.read(currentAuthUserProvider);
      final path = state.uri.path;
      final isAuthRoute =
          path == AppRoutes.login || path == AppRoutes.register;
      final isOnboardingRoute = path == AppRoutes.onboarding;
      final isGateStatusRoute = path == AppRoutes.root;
      final isEditOnboarding =
          isOnboardingRoute && state.uri.queryParameters['edit'] == '1';

      // 1. Usuario no autenticado: solo /login y /register permitidos.
      if (user == null) {
        return isAuthRoute ? null : AppRoutes.login;
      }

      final onboardingState = ref.read(onboardingGateProvider);
      final resolved = onboardingState.value;
      final hasResolvedForCurrentUser =
          resolved != null && resolved.userId == user.id;

      // 2. Mientras no exista un resultado resuelto para ESTE user.id (carga
      //    inicial, cambio de usuario o error sin valor previo del usuario actual),
      //    permanecemos en `/` para mostrar loader o pantalla de error con
      //    "Reintentar" / "Cerrar sesión", NUNCA enviando falsamente a /onboarding.
      if (!hasResolvedForCurrentUser) {
        return isGateStatusRoute ? null : AppRoutes.root;
      }

      // 3. Usuario autenticado sin onboarding completado.
      if (!resolved.completed) {
        return isOnboardingRoute ? null : AppRoutes.onboarding;
      }

      // 4. Usuario autenticado con onboarding completado.
      if (isAuthRoute || isGateStatusRoute) {
        return AppRoutes.discover;
      }
      if (isOnboardingRoute && !isEditOnboarding) {
        return AppRoutes.discover;
      }

      return null;
    },
    routes: [
      GoRoute(
        path: AppRoutes.root,
        builder: (context, state) => const _AuthGateStatusScreen(),
      ),
      GoRoute(
        path: AppRoutes.login,
        name: AppRouteNames.login,
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: AppRoutes.register,
        name: AppRouteNames.register,
        builder: (context, state) => const RegisterScreen(),
      ),
      GoRoute(
        path: AppRoutes.onboarding,
        name: AppRouteNames.onboarding,
        builder: (context, state) => const OnboardingScreen(),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return _AppShellScaffold(navigationShell: navigationShell);
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.discover,
                name: AppRouteNames.discover,
                builder: (context, state) => const DiscoverScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.matches,
                name: AppRouteNames.matches,
                builder: (context, state) => const MatchesScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.profile,
                name: AppRouteNames.profile,
                builder: (context, state) => const ProfileScreen(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: AppRoutes.chat,
        name: AppRouteNames.chat,
        builder: (context, state) {
          final matchId = state.pathParameters['matchId'] ?? 'demo-match';
          return ChatScreen(matchId: matchId);
        },
      ),
    ],
  );

  ref.onDispose(router.dispose);
  return router;
});

class _AuthGateStatusScreen extends ConsumerWidget {
  const _AuthGateStatusScreen();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentAuthUserProvider);
    final gateState = ref.watch(onboardingGateProvider);
    final hasResolvedForCurrentUser =
        user != null && gateState.value?.userId == user.id;
    final textTheme = Theme.of(context).textTheme;

    if (gateState.hasError &&
        !gateState.isLoading &&
        !hasResolvedForCurrentUser) {
      return Scaffold(
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Icon(
                      Icons.cloud_off_rounded,
                      size: 48,
                      color: AppColors.error,
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'No pudimos verificar tu ficha',
                      textAlign: TextAlign.center,
                      style: textTheme.titleLarge,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Comprueba tu conexión a internet e inténtalo de nuevo para no sobrescribir tus datos.',
                      textAlign: TextAlign.center,
                      style: textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 20),
                    FilledButton.icon(
                      key: const Key('gate-retry-button'),
                      onPressed: () => ref.invalidate(onboardingGateProvider),
                      icon: const Icon(Icons.refresh_rounded),
                      label: const Text('Reintentar'),
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      key: const Key('gate-signout-button'),
                      onPressed: () =>
                          ref.read(authRepositoryProvider).signOut(),
                      icon: const Icon(Icons.logout_rounded),
                      label: const Text('Cerrar sesión'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
              width: 32,
              height: 32,
              child: CircularProgressIndicator(
                strokeWidth: 2.8,
                color: AppColors.primary,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Cargando tu ficha...',
              style: textTheme.bodyMedium,
            ),
          ],
        ),
      ),
    );
  }
}

class _AppShellScaffold extends StatelessWidget {
  const _AppShellScaffold({required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  void _onDestinationSelected(int index) {
    navigationShell.goBranch(
      index,
      initialLocation: index == navigationShell.currentIndex,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: navigationShell,
      bottomNavigationBar: NavigationBar(
        selectedIndex: navigationShell.currentIndex,
        onDestinationSelected: _onDestinationSelected,
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.explore_outlined),
            selectedIcon: Icon(Icons.explore_rounded),
            label: 'Descubrir',
          ),
          NavigationDestination(
            icon: Icon(Icons.favorite_outline_rounded),
            selectedIcon: Icon(Icons.favorite_rounded),
            label: 'Matches',
          ),
          NavigationDestination(
            icon: Icon(Icons.badge_outlined),
            selectedIcon: Icon(Icons.badge_rounded),
            label: 'Perfil',
          ),
        ],
      ),
    );
  }
}
