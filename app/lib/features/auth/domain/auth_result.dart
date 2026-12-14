import 'package:flutter/foundation.dart';

import '../data/auth_repository.dart';

/// Resultado del proceso de registro con correo y contraseña.
@immutable
class AuthSignUpResult {
  const AuthSignUpResult({
    this.user,
    this.requiresEmailConfirmation = false,
    this.infoMessage,
  });

  final AuthUserSummary? user;
  final bool requiresEmailConfirmation;
  final String? infoMessage;
}
