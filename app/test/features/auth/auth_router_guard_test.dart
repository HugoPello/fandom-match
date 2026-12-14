import 'dart:async';

import 'package:fandom_match/app.dart';
import 'package:fandom_match/core/router/app_router.dart';
import 'package:fandom_match/core/router/onboarding_gate_provider.dart';
import 'package:fandom_match/features/auth/data/auth_repository.dart';
import 'package:fandom_match/features/profile/data/profile_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'No autenticado solo puede visitar /login y /register; otras rutas redirigen a /login',
    (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const FandomMatchApp(),
        ),
      );
      await tester.pumpAndSettle();

      final router = container.read(appRouterProvider);
      expect(router.state.uri.path, AppRoutes.login);

      router.go(AppRoutes.discover);
      await tester.pumpAndSettle();
      expect(router.state.uri.path, AppRoutes.login);

      router.go(AppRoutes.profile);
      await tester.pumpAndSettle();
      expect(router.state.uri.path, AppRoutes.login);

      router.go(AppRoutes.register);
      await tester.pumpAndSettle();
      expect(router.state.uri.path, AppRoutes.register);
    },
  );

  testWidgets(
    'Registro nuevo (onboarding=false) redirige a /onboarding; al completar va a /discover; ?edit=1 permitido y signOut vuelve a /login',
    (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const FandomMatchApp(),
        ),
      );
      await tester.pumpAndSettle();

      final router = container.read(appRouterProvider);
      final authRepo = container.read(authRepositoryProvider);

      // 1. Registro nuevo -> onboarding pendiente -> /onboarding
      await authRepo.signUpWithEmail(
        email: 'nuevo@fandom.dev',
        password: 'password123',
        displayName: 'Nova',
      );
      await tester.pumpAndSettle();
      expect(router.state.uri.path, AppRoutes.onboarding);

      // Intentar saltar a /discover sin completar onboarding vuelve a /onboarding
      router.go(AppRoutes.discover);
      await tester.pumpAndSettle();
      expect(router.state.uri.path, AppRoutes.onboarding);

      // 2. Completar onboarding -> redirige a /discover
      container.read(onboardingGateProvider.notifier).markCompleted();
      await tester.pumpAndSettle();
      expect(router.state.uri.path, AppRoutes.discover);

      // Con onboarding=true, /login, /register y /onboarding sin ?edit=1 redirigen a /discover
      router.go(AppRoutes.login);
      await tester.pumpAndSettle();
      expect(router.state.uri.path, AppRoutes.discover);

      router.go(AppRoutes.register);
      await tester.pumpAndSettle();
      expect(router.state.uri.path, AppRoutes.discover);

      router.go(AppRoutes.onboarding);
      await tester.pumpAndSettle();
      expect(router.state.uri.path, AppRoutes.discover);

      // 3. /onboarding?edit=1 está permitido cuando onboarding=true
      router.go('${AppRoutes.onboarding}?edit=1');
      await tester.pumpAndSettle();
      expect(router.state.uri.path, AppRoutes.onboarding);
      expect(router.state.uri.queryParameters['edit'], '1');
      expect(find.text('Editar ficha'), findsOneWidget);

      // 4. signOut -> redirige a /login
      await authRepo.signOut();
      await tester.pumpAndSettle();
      expect(router.state.uri.path, AppRoutes.login);
    },
  );

  testWidgets(
    'OnboardingGateNotifier real: desde /login sin sesión, carga en /, muestra Reintentar si falla y refresca silenciosamente al mismo usuario',
    (tester) async {
      var shouldFail = true;
      Completer<void>? pendingAttempt = Completer<void>();
      final localAuth = LocalMemoryAuthRepository();
      final container = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWith((ref) {
            ref.onDispose(localAuth.dispose);
            return localAuth;
          }),
          onboardingStatusLoaderProvider.overrideWithValue((userId) async {
            if (pendingAttempt != null) {
              await pendingAttempt.future;
            }
            if (shouldFail) {
              throw Exception('Fallo de red simulado en profiles');
            }
            return true;
          }),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const FandomMatchApp(),
        ),
      );
      await tester.pumpAndSettle();

      final router = container.read(appRouterProvider);
      // 1. Arranca sin sesión en /login (gate ya evaluó userId: null, completed: false)
      expect(router.state.uri.path, AppRoutes.login);

      // 2. Inicia sesión con consulta pendiente -> va a / (NUNCA a /onboarding)
      await localAuth.signInDemoUser();
      await tester.pump();
      await tester.pump();
      expect(router.state.uri.path, AppRoutes.root);
      expect(find.text('Cargando tu ficha...'), findsOneWidget);

      // 3. La consulta falla -> permanece en / mostrando Reintentar (NUNCA cae en /onboarding)
      pendingAttempt.complete();
      await tester.pumpAndSettle();
      expect(router.state.uri.path, AppRoutes.root);
      expect(find.text('No pudimos verificar tu ficha'), findsOneWidget);

      // 4. Al pulsar Reintentar con red recuperada -> pasa a /discover
      pendingAttempt = null;
      shouldFail = false;
      await tester.tap(find.byKey(const Key('gate-retry-button')));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, AppRoutes.discover);

      // 5. Refresco en segundo plano del MISMO usuario en /profile -> silencioso, no expulsa a /
      router.go(AppRoutes.profile);
      await tester.pumpAndSettle();
      expect(router.state.uri.path, AppRoutes.profile);

      pendingAttempt = Completer<void>();
      unawaited(container.read(onboardingGateProvider.notifier).refresh());
      await tester.pump();
      expect(router.state.uri.path, AppRoutes.profile);
      pendingAttempt.complete();
      await tester.pumpAndSettle();
      expect(router.state.uri.path, AppRoutes.profile);
    },
  );

  testWidgets(
    'OnboardingGateNotifier real: respuestas desordenadas en cambio userA -> userB nunca contaminan a userB',
    (tester) async {
      final completers = <String, Completer<bool>>{};
      final localAuth = LocalMemoryAuthRepository();
      final container = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWith((ref) {
            ref.onDispose(localAuth.dispose);
            return localAuth;
          }),
          onboardingStatusLoaderProvider.overrideWithValue((userId) {
            return (completers[userId] ??= Completer<bool>()).future;
          }),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const FandomMatchApp(),
        ),
      );
      await tester.pumpAndSettle();

      final router = container.read(appRouterProvider);

      // Usuario A entra -> consulta A queda colgada
      final signUpA = await localAuth.signUpWithEmail(
        email: 'a@fandom.dev',
        password: 'password123',
      );
      final userAId = signUpA.user!.id;
      await tester.pump();
      expect(router.state.uri.path, AppRoutes.root);

      // Antes de que responda A, se cambia a Usuario B
      await localAuth.signOut();
      final signUpB = await localAuth.signUpWithEmail(
        email: 'b@fandom.dev',
        password: 'password123',
      );
      final userBId = signUpB.user!.id;
      await tester.pump();
      expect(router.state.uri.path, AppRoutes.root);

      // B responde PRIMERO con completed=true -> B entra a /discover
      completers[userBId]!.complete(true);
      await tester.pumpAndSettle();
      expect(router.state.uri.path, AppRoutes.discover);

      // Ahora llega tarde la respuesta vieja de A con completed=false -> B NO debe ser enviado a /onboarding
      completers[userAId]!.complete(false);
      await tester.pumpAndSettle();
      router.go(AppRoutes.matches);
      await tester.pumpAndSettle();
      expect(router.state.uri.path, AppRoutes.matches);
    },
  );

  testWidgets(
    'Integración E2E 2A+2B: registro completa los 4 pasos de ficha, desbloquea guarda y aísla caché al cambiar a Usuario B',
    (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const FandomMatchApp(),
        ),
      );
      await tester.pumpAndSettle();

      final router = container.read(appRouterProvider);
      final authRepo = container.read(authRepositoryProvider);

      // Usuario A se registra -> cae en /onboarding con su alias precargado
      await authRepo.signUpWithEmail(
        email: 'usera@fandom.dev',
        password: 'password123',
        displayName: 'Cassian',
      );
      await tester.pumpAndSettle();
      expect(router.state.uri.path, AppRoutes.onboarding);

      // Paso 1: Identidad
      await tester.enterText(find.byKey(const Key('onboarding-age')), '31');
      await tester.enterText(
        find.byKey(const Key('onboarding-city')),
        'Bilbao',
      );
      await _tapVisible(tester, find.byKey(const Key('onboarding-next')));

      // Paso 2: Elegir 1 fandom
      await _tapVisible(tester, find.byKey(const Key('fandom-tile-star-wars')));
      await _tapVisible(tester, find.byKey(const Key('onboarding-next')));

      // Paso 3: Elegir atributo Rebelde
      await _tapVisible(
        tester,
        find.byKey(const Key('attr-star-wars-faction-rebel')),
      );
      await _tapVisible(tester, find.byKey(const Key('onboarding-next')));

      // Paso 4: Guardar ficha -> debe desbloquear onboardingGateProvider y llevar a /discover
      expect(find.text('Cassian, 31'), findsOneWidget);
      await _tapVisible(tester, find.byKey(const Key('onboarding-save')));
      expect(router.state.uri.path, AppRoutes.discover);

      // Verificar que Perfil muestra Cassian, 31
      await tester.tap(find.text('Perfil'));
      await tester.pumpAndSettle();
      expect(find.text('Cassian, 31'), findsOneWidget);

      // Cerrar sesión de Usuario A y registrar Usuario B -> NO debe heredar la ficha de Cassian
      await authRepo.signOut();
      await tester.pumpAndSettle();
      expect(router.state.uri.path, AppRoutes.login);

      await authRepo.signUpWithEmail(
        email: 'userb@fandom.dev',
        password: 'password123',
        displayName: 'Luthien',
      );
      await tester.pumpAndSettle();
      expect(router.state.uri.path, AppRoutes.onboarding);
      final sheetB = await container.read(currentCharacterSheetProvider.future);
      expect(sheetB, isNull);
    },
  );
}
