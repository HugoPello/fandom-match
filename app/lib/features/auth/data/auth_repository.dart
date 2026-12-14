import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Resumen inmutable del usuario autenticado para la capa de presentación.
@immutable
class AuthUserSummary {
  const AuthUserSummary({required this.id, required this.email});

  final String id;
  final String email;
}

/// Contrato de autenticación que se conectará a Supabase Auth en Fase 2.
abstract interface class AuthRepository {
  AuthUserSummary? get currentUser;

  Future<void> signInWithEmail({
    required String email,
    required String password,
  });

  Future<void> signUpWithEmail({
    required String email,
    required String password,
  });

  Future<void> signOut();
}

/// Implementación placeholder para Fase 1 mientras se integra Supabase Auth.
class LocalPlaceholderAuthRepository implements AuthRepository {
  @override
  AuthUserSummary? get currentUser => null;

  @override
  Future<void> signInWithEmail({
    required String email,
    required String password,
  }) async {}

  @override
  Future<void> signUpWithEmail({
    required String email,
    required String password,
  }) async {}

  @override
  Future<void> signOut() async {}
}

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return LocalPlaceholderAuthRepository();
});
