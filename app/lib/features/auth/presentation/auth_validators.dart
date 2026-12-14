/// Validadores reutilizables para los formularios de autenticación.
abstract final class AuthValidators {
  static final RegExp _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  static String? validateEmail(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      return 'Introduce tu correo electrónico.';
    }
    if (!_emailPattern.hasMatch(trimmed)) {
      return 'Introduce un correo electrónico válido.';
    }
    return null;
  }

  static String? validatePassword(String? value) {
    final password = value ?? '';
    if (password.isEmpty) {
      return 'Introduce tu contraseña.';
    }
    if (password.length < 6) {
      return 'La contraseña debe tener al menos 6 caracteres.';
    }
    return null;
  }

  static String? validateConfirmPassword(String? value, String password) {
    final confirm = value ?? '';
    if (confirm.isEmpty) {
      return 'Confirma tu contraseña.';
    }
    if (confirm != password) {
      return 'Las contraseñas no coinciden.';
    }
    return null;
  }
}
