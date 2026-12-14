import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/data/auth_repository.dart';
import '../supabase/supabase_provider.dart';

/// Instantánea inmutable del estado de onboarding vinculada a su `userId`.
///
/// Al almacenar `userId` dentro del propio valor de [AsyncValue], Riverpod 3
/// descarta automáticamente respuestas obsoletas de `build()` anteriores sin
/// ninguna condición de carrera por campos mutables.
@immutable
class OnboardingGateState {
  const OnboardingGateState({required this.userId, required this.completed});

  final String? userId;
  final bool completed;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is OnboardingGateState &&
            other.userId == userId &&
            other.completed == completed);
  }

  @override
  int get hashCode => Object.hash(userId, completed);
}

/// Estado en memoria por `ProviderScope` de usuarios locales con onboarding listo.
final _localOnboardingCompletedUsersProvider = Provider<Set<String>>((ref) {
  return <String>{
    LocalMemoryAuthRepository.demoUserId,
    'local-player-1',
  };
});

/// Función inyectable que consulta si `userId` completó el onboarding.
/// Permite ejercitar el [OnboardingGateNotifier] real de producción en tests
/// (incluyendo latencia, fallos de red y respuestas desordenadas entre usuarios).
final onboardingStatusLoaderProvider =
    Provider<Future<bool> Function(String userId)>((ref) {
      final supabaseClient = ref.watch(supabaseClientProvider);
      if (supabaseClient != null) {
        return (String userId) async {
          final row = await supabaseClient
              .from('profiles')
              .select('onboarding_completed')
              .eq('id', userId)
              .maybeSingle();
          return row?['onboarding_completed'] == true;
        };
      }

      final completedIds = ref.watch(_localOnboardingCompletedUsersProvider);
      return (String userId) async => completedIds.contains(userId);
    });

/// Notifier reactivo que indica si el usuario autenticado actual ya completó
/// su ficha de personaje (`public.profiles.onboarding_completed == true`).
class OnboardingGateNotifier extends AsyncNotifier<OnboardingGateState> {
  @override
  Future<OnboardingGateState> build() async {
    // Observa únicamente el ID para no expulsar al usuario ante cambios de metadata/email.
    final currentUserId = ref.watch(
      currentAuthUserProvider.select((user) => user?.id),
    );
    if (currentUserId == null) {
      return const OnboardingGateState(userId: null, completed: false);
    }

    final loader = ref.watch(onboardingStatusLoaderProvider);
    final completed = await loader(currentUserId);
    return OnboardingGateState(userId: currentUserId, completed: completed);
  }

  /// Marca el onboarding como completado para el usuario actual y desbloquea
  /// inmediatamente la navegación hacia `/discover`.
  void markCompleted() {
    final currentUserId = ref.read(currentAuthUserProvider)?.id;
    if (currentUserId == null) {
      return;
    }

    if (ref.read(supabaseClientProvider) == null) {
      ref.read(_localOnboardingCompletedUsersProvider).add(currentUserId);
    }

    state = AsyncData<OnboardingGateState>(
      OnboardingGateState(userId: currentUserId, completed: true),
    );
  }

  /// Fuerza la reconsulta del estado de onboarding desde Supabase o memoria.
  Future<void> refresh() async {
    ref.invalidateSelf();
    await future;
  }
}

/// Provider reactivo del estado de onboarding usado por las guardas de `go_router`.
/// Se desactiva el reintento con backoff largo de Riverpod 3 para mostrar error inmediato.
final onboardingGateProvider =
    AsyncNotifierProvider<OnboardingGateNotifier, OnboardingGateState>(
      OnboardingGateNotifier.new,
      retry: (retryCount, error) => null,
    );
