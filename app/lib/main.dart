import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'core/config/env.dart';
import 'core/supabase/supabase_provider.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  SupabaseClient? supabaseClient;
  if (Env.isConfigured) {
    try {
      final supabase = await Supabase.initialize(
        url: Env.supabaseUrl,
        publishableKey: Env.supabaseAnonKey,
      );
      supabaseClient = supabase.client;
    } on Object catch (error, stackTrace) {
      debugPrint('No se pudo inicializar Supabase: $error\n$stackTrace');
    }
  }

  runApp(
    ProviderScope(
      overrides: [supabaseClientProvider.overrideWithValue(supabaseClient)],
      child: const FandomMatchApp(),
    ),
  );
}
