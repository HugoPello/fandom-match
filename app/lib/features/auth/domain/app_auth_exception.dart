import 'package:supabase_flutter/supabase_flutter.dart';

/// Excepción tipada de autenticación con mensajes legibles en español.
class AppAuthException implements Exception {
  const AppAuthException(this.message, {this.code});

  final String message;
  final String? code;

  /// Mapea una [AuthException] de Supabase a un mensaje claro en español.
  factory AppAuthException.fromAuthException(AuthException error) {
    final normalizedCode = error.code?.toLowerCase().trim() ?? '';
    final normalizedMessage = error.message.toLowerCase().trim();

    if (normalizedCode == 'invalid_credentials' ||
        normalizedMessage.contains('invalid login credentials') ||
        normalizedMessage.contains('invalid_grant') ||
        normalizedMessage.contains('invalid email or password')) {
      return AppAuthException(
        'Correo o contraseña incorrectos.',
        code: error.code,
      );
    }

    if (normalizedCode == 'email_not_confirmed' ||
        normalizedMessage.contains('email not confirmed')) {
      return AppAuthException(
        'Debes confirmar tu correo electrónico antes de iniciar sesión.',
        code: error.code,
      );
    }

    if (normalizedCode == 'user_already_exists' ||
        normalizedCode == 'email_exists' ||
        normalizedMessage.contains('already registered') ||
        normalizedMessage.contains('already been registered') ||
        normalizedMessage.contains('user already exists')) {
      return AppAuthException(
        'Ya existe una cuenta registrada con ese correo.',
        code: error.code,
      );
    }

    if (normalizedCode == 'weak_password' ||
        normalizedMessage.contains('password should be at least') ||
        normalizedMessage.contains('weak password') ||
        normalizedMessage.contains('password is too short')) {
      return AppAuthException(
        'La contraseña debe tener al menos 6 caracteres y ser más segura.',
        code: error.code,
      );
    }

    if (normalizedCode == 'over_request_rate_limit' ||
        normalizedCode == 'over_email_send_rate_limit' ||
        error.statusCode == '429' ||
        normalizedMessage.contains('rate limit') ||
        normalizedMessage.contains('too many requests')) {
      return AppAuthException(
        'Demasiados intentos seguidos. Espera un momento antes de volver a intentarlo.',
        code: error.code,
      );
    }

    if (normalizedCode == 'email_address_invalid' ||
        normalizedMessage.contains('unable to validate email') ||
        normalizedMessage.contains('invalid email')) {
      return AppAuthException(
        'Introduce un correo electrónico válido.',
        code: error.code,
      );
    }

    if (normalizedCode == 'signup_disabled' ||
        normalizedMessage.contains('signups not allowed')) {
      return AppAuthException(
        'El registro de nuevas cuentas está deshabilitado temporalmente.',
        code: error.code,
      );
    }

    if (normalizedCode == 'user_banned' ||
        normalizedMessage.contains('user is banned')) {
      return AppAuthException(
        'Esta cuenta ha sido suspendida.',
        code: error.code,
      );
    }

    if (_looksLikeNetworkError(normalizedMessage)) {
      return AppAuthException(
        'No se pudo conectar con el servidor. Comprueba tu conexión a internet.',
        code: error.code,
      );
    }

    return AppAuthException(
      'No se pudo completar la autenticación. Inténtalo de nuevo.',
      code: error.code,
    );
  }

  /// Mapea cualquier error de autenticación o red a [AppAuthException].
  factory AppAuthException.fromError(Object error) {
    if (error is AppAuthException) {
      return error;
    }
    if (error is AuthException) {
      return AppAuthException.fromAuthException(error);
    }

    final normalized = error.toString().toLowerCase();
    if (_looksLikeNetworkError(normalized)) {
      return const AppAuthException(
        'No se pudo conectar con el servidor. Comprueba tu conexión a internet.',
        code: 'network_error',
      );
    }

    return const AppAuthException(
      'Ocurrió un error inesperado. Inténtalo de nuevo.',
      code: 'unknown_error',
    );
  }

  static bool _looksLikeNetworkError(String text) {
    return text.contains('socketexception') ||
        text.contains('clientexception') ||
        text.contains('failed host lookup') ||
        text.contains('connection refused') ||
        text.contains('network is unreachable') ||
        text.contains('timed out') ||
        text.contains('xmlhttprequest error') ||
        text.contains('network');
  }

  @override
  String toString() => 'AppAuthException($message)';
}
