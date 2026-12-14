import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Devuelve el cliente activo de Supabase inicializado en `main()`,
/// o `null` cuando la app corre en modo local / tests sin `--dart-define`.
final supabaseClientProvider = Provider<SupabaseClient?>((ref) => null);

/// Indica si existe una instancia de Supabase lista y operativa.
final isSupabaseConfiguredProvider = Provider<bool>((ref) {
  return ref.watch(supabaseClientProvider) != null;
});
