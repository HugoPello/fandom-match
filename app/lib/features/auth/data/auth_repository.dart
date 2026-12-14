import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase/supabase_provider.dart';
import '../domain/app_auth_exception.dart';
import '../domain/auth_result.dart';

export '../domain/app_auth_exception.dart';
export '../domain/auth_result.dart';

/// Resumen inmutable del usuario autenticado para la capa de presentación.
@immutable
class AuthUserSummary {
  const AuthUserSummary({
    required this.id,
    required this.email,
    this.displayName,
  });

  final String id;
  final String email;
  final String? displayName;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) {
      return true;
    }
    return other is AuthUserSummary &&
        other.id == id &&
        other.email == email &&
        other.displayName == displayName;
  }

  @override
  int get hashCode => Object.hash(id, email, displayName);

  @override
  String toString() =>
      'AuthUserSummary(id: $id, email: $email, displayName: $displayName)';
}

/// Contrato de autenticación para Supabase Auth y modo local en memoria.
abstract interface class AuthRepository {
  AuthUserSummary? get currentUser;

  /// Emite cambios de sesión en tiempo real (`null` al cerrar sesión).
  Stream<AuthUserSummary?> watchAuthState();

  Future<void> signInWithEmail({
    required String email,
    required String password,
  });

  Future<AuthSignUpResult> signUpWithEmail({
    required String email,
    required String password,
    String? displayName,
  });

  Future<void> signOut();
}

/// Implementación real conectada a Supabase Auth.
class SupabaseAuthRepository implements AuthRepository {
  SupabaseAuthRepository(this._client);

  final SupabaseClient _client;

  @override
  AuthUserSummary? get currentUser => _mapUser(_client.auth.currentUser);

  @override
  Stream<AuthUserSummary?> watchAuthState() {
    return _client.auth.onAuthStateChange.map(
      (authState) => _mapUser(authState.session?.user),
    );
  }

  @override
  Future<void> signInWithEmail({
    required String email,
    required String password,
  }) async {
    try {
      await _client.auth.signInWithPassword(
        email: email.trim(),
        password: password,
      );
    } on AuthException catch (error) {
      throw AppAuthException.fromAuthException(error);
    } catch (error) {
      throw AppAuthException.fromError(error);
    }
  }

  @override
  Future<AuthSignUpResult> signUpWithEmail({
    required String email,
    required String password,
    String? displayName,
  }) async {
    try {
      final trimmedName = displayName?.trim();
      final response = await _client.auth.signUp(
        email: email.trim(),
        password: password,
        data: trimmedName != null && trimmedName.isNotEmpty
            ? {'display_name': trimmedName}
            : null,
      );

      final userSummary = _mapUser(response.user);
      final requiresConfirmation =
          response.session == null && response.user != null;

      return AuthSignUpResult(
        user: userSummary,
        requiresEmailConfirmation: requiresConfirmation,
        infoMessage: requiresConfirmation
            ? 'Te hemos enviado un correo de confirmación. Revisa tu bandeja de entrada para activar tu cuenta.'
            : null,
      );
    } on AuthException catch (error) {
      throw AppAuthException.fromAuthException(error);
    } catch (error) {
      throw AppAuthException.fromError(error);
    }
  }

  @override
  Future<void> signOut() async {
    try {
      await _client.auth.signOut();
    } on AuthException catch (error) {
      throw AppAuthException.fromAuthException(error);
    } catch (error) {
      throw AppAuthException.fromError(error);
    }
  }

  AuthUserSummary? _mapUser(User? user) {
    if (user == null) {
      return null;
    }
    final rawDisplayName = user.userMetadata?['display_name'];
    final displayName = rawDisplayName is String && rawDisplayName.trim().isNotEmpty
        ? rawDisplayName.trim()
        : null;
    return AuthUserSummary(
      id: user.id,
      email: user.email ?? '',
      displayName: displayName,
    );
  }
}

class _LocalAccount {
  const _LocalAccount({
    required this.user,
    required this.password,
  });

  final AuthUserSummary user;
  final String password;
}

/// Repositorio en memoria para modo desarrollo local y tests sin Supabase.
class LocalMemoryAuthRepository implements AuthRepository {
  LocalMemoryAuthRepository({AuthUserSummary? initialUser})
      : _currentUser = initialUser;

  /// Identificador reservado para el acceso rápido de vista previa local.
  static const String demoUserId = 'local-demo-user';

  static const AuthUserSummary demoUser = AuthUserSummary(
    id: demoUserId,
    email: 'demo@fandommatch.local',
    displayName: 'Alex Nova',
  );

  static final RegExp _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  final StreamController<AuthUserSummary?> _controller =
      StreamController<AuthUserSummary?>.broadcast();
  final Map<String, _LocalAccount> _accounts = <String, _LocalAccount>{};

  AuthUserSummary? _currentUser;
  int _nextId = 1;

  @override
  AuthUserSummary? get currentUser => _currentUser;

  @override
  Stream<AuthUserSummary?> watchAuthState() => _controller.stream;

  @override
  Future<void> signInWithEmail({
    required String email,
    required String password,
  }) async {
    final normalizedEmail = _validateEmail(email);
    _validatePassword(password);

    final account = _accounts[normalizedEmail];
    if (account == null || account.password != password) {
      throw const AppAuthException(
        'Correo o contraseña incorrectos.',
        code: 'invalid_credentials',
      );
    }

    _setCurrentUser(account.user);
  }

  @override
  Future<AuthSignUpResult> signUpWithEmail({
    required String email,
    required String password,
    String? displayName,
  }) async {
    final normalizedEmail = _validateEmail(email);
    _validatePassword(password);

    if (_accounts.containsKey(normalizedEmail)) {
      throw const AppAuthException(
        'Ya existe una cuenta registrada con ese correo.',
        code: 'user_already_exists',
      );
    }

    final trimmedName = displayName?.trim();
    final user = AuthUserSummary(
      id: 'local-user-${_nextId++}',
      email: normalizedEmail,
      displayName:
          trimmedName != null && trimmedName.isNotEmpty ? trimmedName : null,
    );

    _accounts[normalizedEmail] = _LocalAccount(
      user: user,
      password: password,
    );
    _setCurrentUser(user);

    return AuthSignUpResult(user: user);
  }

  /// Inicia sesión con un usuario de vista previa local (sin credenciales).
  Future<AuthUserSummary> signInDemoUser() async {
    _setCurrentUser(demoUser);
    return demoUser;
  }

  @override
  Future<void> signOut() async {
    _setCurrentUser(null);
  }

  void dispose() {
    unawaited(_controller.close());
  }

  void _setCurrentUser(AuthUserSummary? user) {
    _currentUser = user;
    if (!_controller.isClosed) {
      _controller.add(user);
    }
  }

  String _validateEmail(String email) {
    final normalized = email.trim().toLowerCase();
    if (!_emailPattern.hasMatch(normalized)) {
      throw const AppAuthException(
        'Introduce un correo electrónico válido.',
        code: 'email_address_invalid',
      );
    }
    return normalized;
  }

  void _validatePassword(String password) {
    if (password.length < 6) {
      throw const AppAuthException(
        'La contraseña debe tener al menos 6 caracteres.',
        code: 'weak_password',
      );
    }
  }
}

/// Selecciona automáticamente Supabase o memoria local según configuración.
final authRepositoryProvider = Provider<AuthRepository>((ref) {
  final supabaseClient = ref.watch(supabaseClientProvider);
  if (supabaseClient != null) {
    return SupabaseAuthRepository(supabaseClient);
  }

  final localRepository = LocalMemoryAuthRepository();
  ref.onDispose(localRepository.dispose);
  return localRepository;
});

/// Flujo reactivo del usuario autenticado (emite el estado inicial y cambios).
final authStateStreamProvider = StreamProvider<AuthUserSummary?>((ref) async* {
  final repository = ref.watch(authRepositoryProvider);
  yield repository.currentUser;
  yield* repository.watchAuthState();
});

/// Usuario autenticado actual de forma síncrona para UI y guardas de navegación.
final currentAuthUserProvider = Provider<AuthUserSummary?>((ref) {
  final authAsync = ref.watch(authStateStreamProvider);
  return authAsync.asData?.value ?? ref.watch(authRepositoryProvider).currentUser;
});
