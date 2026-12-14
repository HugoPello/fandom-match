import 'package:fandom_match/app.dart';
import 'package:fandom_match/core/router/app_router.dart';
import 'package:fandom_match/core/router/onboarding_gate_provider.dart';
import 'package:fandom_match/features/auth/presentation/auth_providers.dart';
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
    'LoginScreen valida correo y contraseña, permite alternar visibilidad y muestra errores',
    (tester) async {
      await tester.pumpWidget(const ProviderScope(child: FandomMatchApp()));
      await tester.pumpAndSettle();

      // Enviar vacío muestra errores de validación
      await _tapVisible(
        tester,
        find.widgetWithText(FilledButton, 'Iniciar sesión'),
      );
      expect(find.text('Introduce tu correo electrónico.'), findsOneWidget);
      expect(find.text('Introduce tu contraseña.'), findsOneWidget);

      // Correo inválido y contraseña corta
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Correo electrónico'),
        'correo-invalido',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Contraseña'),
        '123',
      );
      await _tapVisible(
        tester,
        find.widgetWithText(FilledButton, 'Iniciar sesión'),
      );
      expect(
        find.text('Introduce un correo electrónico válido.'),
        findsOneWidget,
      );
      expect(
        find.text('La contraseña debe tener al menos 6 caracteres.'),
        findsOneWidget,
      );

      // Toggle de visibilidad de contraseña
      final visibilityIcon = find.byIcon(Icons.visibility_outlined);
      expect(visibilityIcon, findsOneWidget);
      await _tapVisible(tester, visibilityIcon);
      expect(find.byIcon(Icons.visibility_off_outlined), findsOneWidget);

      // Credenciales inexistentes muestran banner de error en español
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Correo electrónico'),
        'noexiste@fandom.dev',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Contraseña'),
        'password123',
      );
      await _tapVisible(
        tester,
        find.widgetWithText(FilledButton, 'Iniciar sesión'),
      );
      expect(find.text('Correo o contraseña incorrectos.'), findsOneWidget);
    },
  );

  testWidgets(
    'RegisterScreen valida campos y completa flujo registro -> onboarding -> discover -> logout -> login',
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

      // Ir a Registro desde Login
      await _tapVisible(tester, find.widgetWithText(TextButton, 'Crear cuenta'));

      final router = container.read(appRouterProvider);
      expect(router.state.uri.path, AppRoutes.register);
      expect(find.text('Únete a Fandom Match'), findsOneWidget);

      // Probar validaciones de email inválido, contraseña corta y no coincidente
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Correo electrónico'),
        'invalido',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Contraseña'),
        '1234',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Confirmar contraseña'),
        '5678',
      );
      await _tapVisible(
        tester,
        find.widgetWithText(FilledButton, 'Crear cuenta'),
      );

      expect(
        find.text('Introduce un correo electrónico válido.'),
        findsOneWidget,
      );
      expect(
        find.text('La contraseña debe tener al menos 6 caracteres.'),
        findsOneWidget,
      );
      expect(find.text('Las contraseñas no coinciden.'), findsOneWidget);

      // Registro válido con alias
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Alias / Nombre visible (opcional)'),
        'Ahsoka',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Correo electrónico'),
        'ahsoka@fandom.dev',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Contraseña'),
        'fulcrum123',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Confirmar contraseña'),
        'fulcrum123',
      );
      await _tapVisible(
        tester,
        find.widgetWithText(FilledButton, 'Crear cuenta'),
      );

      // Redirige a Onboarding
      expect(router.state.uri.path, AppRoutes.onboarding);

      // Al marcar onboarding completado, redirige a Discover
      container.read(onboardingGateProvider.notifier).markCompleted();
      await tester.pumpAndSettle();
      expect(router.state.uri.path, AppRoutes.discover);

      // Cerrar sesión vuelve a Login
      await container.read(authControllerProvider.notifier).signOut();
      await tester.pumpAndSettle();
      expect(router.state.uri.path, AppRoutes.login);

      // Volver a iniciar sesión con las mismas credenciales entra directo a Discover
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Correo electrónico'),
        'ahsoka@fandom.dev',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Contraseña'),
        'fulcrum123',
      );
      await _tapVisible(
        tester,
        find.widgetWithText(FilledButton, 'Iniciar sesión'),
      );
      expect(router.state.uri.path, AppRoutes.discover);
    },
  );
}
