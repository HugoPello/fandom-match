import 'package:fandom_match/features/auth/data/auth_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  group('AppAuthException', () {
    test('mapea credenciales inválidas de Supabase a español', () {
      const error = AuthException(
        'Invalid login credentials',
        code: 'invalid_credentials',
      );
      final mapped = AppAuthException.fromAuthException(error);

      expect(mapped.message, 'Correo o contraseña incorrectos.');
      expect(mapped.code, 'invalid_credentials');
    });

    test('mapea correo ya registrado', () {
      const error = AuthException(
        'User already registered',
        code: 'user_already_exists',
      );
      final mapped = AppAuthException.fromAuthException(error);

      expect(
        mapped.message,
        'Ya existe una cuenta registrada con ese correo.',
      );
    });

    test('mapea contraseña débil', () {
      const error = AuthException(
        'Password should be at least 6 characters',
        code: 'weak_password',
      );
      final mapped = AppAuthException.fromAuthException(error);

      expect(
        mapped.message,
        'La contraseña debe tener al menos 6 caracteres y ser más segura.',
      );
    });

    test('mapea correo sin confirmar', () {
      const error = AuthException(
        'Email not confirmed',
        code: 'email_not_confirmed',
      );
      final mapped = AppAuthException.fromAuthException(error);

      expect(
        mapped.message,
        'Debes confirmar tu correo electrónico antes de iniciar sesión.',
      );
    });

    test('mapea límite de intentos (429 / rate limit)', () {
      const error = AuthException(
        'Too many requests',
        statusCode: '429',
        code: 'over_request_rate_limit',
      );
      final mapped = AppAuthException.fromAuthException(error);

      expect(mapped.message, contains('Demasiados intentos seguidos'));
    });

    test('mapea fallos de red y errores genéricos con fromError', () {
      final networkMapped = AppAuthException.fromError(
        Exception('SocketException: Failed host lookup'),
      );
      expect(networkMapped.message, contains('Comprueba tu conexión'));

      const existing = AppAuthException('Error propio');
      expect(AppAuthException.fromError(existing), same(existing));

      final unknown = AppAuthException.fromError(StateError('boom'));
      expect(unknown.message, contains('error inesperado'));
    });
  });

  group('LocalMemoryAuthRepository', () {
    late LocalMemoryAuthRepository repository;

    setUp(() {
      repository = LocalMemoryAuthRepository();
    });

    tearDown(() {
      repository.dispose();
    });

    test('inicia sin sesión y emite cambios en watchAuthState', () async {
      expect(repository.currentUser, isNull);

      final events = <AuthUserSummary?>[];
      final subscription = repository.watchAuthState().listen(events.add);
      addTearDown(subscription.cancel);

      final result = await repository.signUpWithEmail(
        email: 'luna@fandom.dev',
        password: 'password123',
        displayName: 'Luna',
      );

      expect(result.requiresEmailConfirmation, isFalse);
      expect(result.user?.email, 'luna@fandom.dev');
      expect(result.user?.displayName, 'Luna');
      expect(repository.currentUser, result.user);

      await repository.signOut();
      expect(repository.currentUser, isNull);

      await Future<void>.delayed(Duration.zero);
      expect(events, [result.user, null]);
    });

    test('rechaza correo duplicado y credenciales incorrectas', () async {
      await repository.signUpWithEmail(
        email: 'kael@fandom.dev',
        password: 'secret123',
      );

      await expectLater(
        () => repository.signUpWithEmail(
          email: 'KAEL@fandom.dev',
          password: 'secret123',
        ),
        throwsA(
          isA<AppAuthException>().having(
            (e) => e.message,
            'message',
            'Ya existe una cuenta registrada con ese correo.',
          ),
        ),
      );

      await repository.signOut();

      await expectLater(
        () => repository.signInWithEmail(
          email: 'kael@fandom.dev',
          password: 'wrong-password',
        ),
        throwsA(
          isA<AppAuthException>().having(
            (e) => e.message,
            'message',
            'Correo o contraseña incorrectos.',
          ),
        ),
      );

      await repository.signInWithEmail(
        email: 'kael@fandom.dev',
        password: 'secret123',
      );
      expect(repository.currentUser?.email, 'kael@fandom.dev');
    });

    test('signInDemoUser autentica al usuario de vista previa local', () async {
      final demoUser = await repository.signInDemoUser();
      expect(demoUser, LocalMemoryAuthRepository.demoUser);
      expect(repository.currentUser, LocalMemoryAuthRepository.demoUser);
    });
  });
}
