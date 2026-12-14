import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/router/onboarding_gate_provider.dart';
import '../data/auth_repository.dart';

/// Estado de presentación para los formularios de inicio de sesión y registro.
@immutable
class AuthFormState {
  const AuthFormState({
    this.isLoading = false,
    this.errorMessage,
    this.infoMessage,
  });

  final bool isLoading;
  final String? errorMessage;
  final String? infoMessage;
}

/// Controlador de acciones de autenticación y feedback de formularios.
class AuthController extends Notifier<AuthFormState> {
  @override
  AuthFormState build() => const AuthFormState();

  void clearMessages() {
    if (state.errorMessage != null || state.infoMessage != null) {
      state = AuthFormState(isLoading: state.isLoading);
    }
  }

  Future<bool> signInWithEmail({
    required String email,
    required String password,
  }) async {
    state = const AuthFormState(isLoading: true);
    try {
      await ref
          .read(authRepositoryProvider)
          .signInWithEmail(email: email, password: password);
      if (ref.mounted) {
        state = const AuthFormState();
      }
      return true;
    } on AppAuthException catch (error) {
      if (ref.mounted) {
        state = AuthFormState(errorMessage: error.message);
      }
      return false;
    } catch (error) {
      final mapped = AppAuthException.fromError(error);
      if (ref.mounted) {
        state = AuthFormState(errorMessage: mapped.message);
      }
      return false;
    }
  }

  Future<AuthSignUpResult?> signUpWithEmail({
    required String email,
    required String password,
    String? displayName,
  }) async {
    state = const AuthFormState(isLoading: true);
    try {
      final result = await ref
          .read(authRepositoryProvider)
          .signUpWithEmail(
            email: email,
            password: password,
            displayName: displayName,
          );
      if (ref.mounted) {
        state = AuthFormState(infoMessage: result.infoMessage);
      }
      return result;
    } on AppAuthException catch (error) {
      if (ref.mounted) {
        state = AuthFormState(errorMessage: error.message);
      }
      return null;
    } catch (error) {
      final mapped = AppAuthException.fromError(error);
      if (ref.mounted) {
        state = AuthFormState(errorMessage: mapped.message);
      }
      return null;
    }
  }

  /// Inicia sesión en modo vista previa local y marca el onboarding completado.
  Future<bool> signInDemoUser() async {
    final repository = ref.read(authRepositoryProvider);
    if (repository is! LocalMemoryAuthRepository) {
      return false;
    }

    state = const AuthFormState(isLoading: true);
    try {
      await repository.signInDemoUser();
      ref.read(onboardingGateProvider.notifier).markCompleted();
      if (ref.mounted) {
        state = const AuthFormState();
      }
      return true;
    } catch (error) {
      final mapped = AppAuthException.fromError(error);
      if (ref.mounted) {
        state = AuthFormState(errorMessage: mapped.message);
      }
      return false;
    }
  }

  Future<void> signOut() async {
    state = const AuthFormState(isLoading: true);
    try {
      await ref.read(authRepositoryProvider).signOut();
      if (ref.mounted) {
        state = const AuthFormState();
      }
    } on AppAuthException catch (error) {
      if (ref.mounted) {
        state = AuthFormState(errorMessage: error.message);
      }
    } catch (error) {
      final mapped = AppAuthException.fromError(error);
      if (ref.mounted) {
        state = AuthFormState(errorMessage: mapped.message);
      }
    }
  }
}

/// Provider del controlador de formularios de autenticación.
final authControllerProvider = NotifierProvider<AuthController, AuthFormState>(
  AuthController.new,
);
