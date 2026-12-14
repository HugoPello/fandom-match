/// Variables de entorno inyectadas en tiempo de compilación mediante `--dart-define`.
abstract final class Env {
  static const String supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const String supabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
  );

  /// Indica si las credenciales mínimas de Supabase están configuradas,
  /// no son placeholders de ejemplo ni claves secretas de servidor.
  static bool get isConfigured =>
      validate(url: supabaseUrl, key: supabaseAnonKey);

  /// Valida un par URL + clave pública/anon de Supabase (testeable en unit tests).
  static bool validate({required String url, required String key}) {
    return _isValidUrl(url) && _isValidPublicKey(key);
  }

  static bool _isValidUrl(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty || _looksLikePlaceholder(trimmed)) {
      return false;
    }
    final uri = Uri.tryParse(trimmed);
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
      return false;
    }
    return uri.scheme == 'http' || uri.scheme == 'https';
  }

  static bool _isValidPublicKey(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty || _looksLikePlaceholder(trimmed)) {
      return false;
    }
    // Bloquea claves secretas de servidor que nunca deben ir en el cliente.
    if (trimmed.startsWith('sb_secret_') ||
        trimmed.toLowerCase().contains('service_role')) {
      return false;
    }
    return true;
  }

  static bool _looksLikePlaceholder(String value) {
    final lower = value.toLowerCase();
    return lower.contains('your-project') ||
        lower.contains('your_supabase') ||
        lower.contains('your-anon-key') ||
        lower.contains('placeholder') ||
        lower.startsWith('your-') ||
        lower.contains('<') ||
        lower.contains('>');
  }
}
