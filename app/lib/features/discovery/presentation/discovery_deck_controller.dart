import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/data/auth_repository.dart';
import '../../chat/data/chat_repository.dart';
import '../../profile/data/profile_repository.dart';
import '../../profile/domain/fandom_summary.dart';
import '../../profile/domain/intent_mode.dart';
import '../data/discovery_repository.dart';
import '../domain/affinity_tag.dart';
import '../domain/discovery_filter.dart';
import '../domain/swipe_models.dart';

/// Acción de swipe ejecutada sobre la tarjeta activa del mazo.
enum DeckSwipeAction {
  pass(label: 'Pass', direction: SwipeDirection.pass),
  like(label: 'Like', direction: SwipeDirection.like),
  superLike(label: 'Super Like', direction: SwipeDirection.superLike);

  const DeckSwipeAction({required this.label, required this.direction});

  final String label;
  final SwipeDirection direction;
}

/// Estado inmutable de filtros de UI sincronizado con [DiscoveryFilter] (3A).
@immutable
class DeckFilterState {
  const DeckFilterState({
    this.selectedFandomIds = const <String>{},
    this.intentMode,
  });

  factory DeckFilterState.fromDiscoveryFilter(DiscoveryFilter filter) {
    return DeckFilterState(
      selectedFandomIds: filter.fandomIds,
      intentMode: filter.intentMode,
    );
  }

  /// Sin filtros activos.
  static const DeckFilterState empty = DeckFilterState();

  /// Identificadores o slugs de fandom seleccionados (`FandomSummary.id`/`slug`).
  final Set<String> selectedFandomIds;

  /// Filtro opcional de modo de conexión (`null` = compatible con el usuario).
  final IntentMode? intentMode;

  bool get hasActiveFilters =>
      selectedFandomIds.isNotEmpty || intentMode != null;

  int get activeFilterCount =>
      selectedFandomIds.length + (intentMode != null ? 1 : 0);

  DiscoveryFilter toDiscoveryFilter() => DiscoveryFilter(
    fandomIds: Set<String>.unmodifiable(selectedFandomIds),
    intentMode: intentMode,
  );

  /// Comprueba si [candidate] cumple el filtro delegando en [DiscoveryFilter].
  bool matchesCandidate(
    CandidateProfile candidate, {
    IntentMode viewerMode = IntentMode.both,
  }) => toDiscoveryFilter().matches(candidate, viewerMode: viewerMode);

  DeckFilterState copyWith({
    Set<String>? selectedFandomIds,
    IntentMode? intentMode,
    bool clearIntentMode = false,
  }) {
    return DeckFilterState(
      selectedFandomIds: selectedFandomIds != null
          ? Set<String>.unmodifiable(selectedFandomIds)
          : this.selectedFandomIds,
      intentMode: clearIntentMode ? null : (intentMode ?? this.intentMode),
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is DeckFilterState &&
            intentMode == other.intentMode &&
            setEquals(selectedFandomIds, other.selectedFandomIds);
  }

  @override
  int get hashCode =>
      Object.hash(intentMode, Object.hashAllUnordered(selectedFandomIds));
}

/// Evento emitido cuando un swipe produce un match confirmado.
@immutable
class DeckMatchEvent {
  const DeckMatchEvent({
    required this.matchId,
    required this.candidate,
    required this.viewerName,
    this.viewerAvatarUrl,
    required this.highlights,
    required this.icebreakers,
  });

  final String matchId;
  final CandidateProfile candidate;
  final String viewerName;
  final String? viewerAvatarUrl;
  final List<AffinityTag> highlights;
  final List<String> icebreakers;
}

/// Adaptador sustituible que conecta la UI del mazo con [DiscoveryRepository].
abstract interface class DiscoveryDeckGateway {
  Future<List<CandidateProfile>> loadCandidates(DeckFilterState filter);

  Future<DeckMatchEvent?> submitSwipe(
    CandidateProfile candidate,
    DeckSwipeAction action,
  );

  Future<void> resetSwipes();
}

/// Implementación real conectada a [DiscoveryRepository] (`LocalDiscoveryRepository`
/// en modo local o `SupabaseDiscoveryRepository` con backend activo).
class RepositoryDiscoveryDeckGateway implements DiscoveryDeckGateway {
  RepositoryDiscoveryDeckGateway({
    required this.repository,
    required this.readViewerProfile,
    this.onLocalMatchCreated,
  });

  final DiscoveryRepository repository;
  final CharacterProfileSummary Function() readViewerProfile;
  final void Function(String matchId, CandidateProfile candidate)?
  onLocalMatchCreated;

  @override
  Future<List<CandidateProfile>> loadCandidates(DeckFilterState filter) {
    return repository.fetchCandidates(filter: filter.toDiscoveryFilter());
  }

  @override
  Future<DeckMatchEvent?> submitSwipe(
    CandidateProfile candidate,
    DeckSwipeAction action,
  ) async {
    final outcome = await repository.recordSwipe(
      candidate: candidate,
      direction: action.direction,
    );
    if (!outcome.isMatch || outcome.matchId == null) {
      return null;
    }

    onLocalMatchCreated?.call(outcome.matchId!, outcome.candidate);

    final viewer = readViewerProfile();
    return DeckMatchEvent(
      matchId: outcome.matchId!,
      candidate: outcome.candidate,
      viewerName: viewer.displayName.isEmpty ? 'Tú' : viewer.displayName,
      viewerAvatarUrl: viewer.avatarUrl,
      highlights: List<AffinityTag>.unmodifiable(outcome.sharedHighlights),
      icebreakers: List<String>.unmodifiable(outcome.suggestedIcebreakers),
    );
  }

  @override
  Future<void> resetSwipes() => repository.resetLocalSwipes();
}

/// Gateway activo del mazo conectado a `discoveryRepositoryProvider`.
final discoveryDeckGatewayProvider = Provider<DiscoveryDeckGateway>((ref) {
  final repository = ref.watch(discoveryRepositoryProvider);
  final chatRepository = ref.watch(chatRepositoryProvider);
  return RepositoryDiscoveryDeckGateway(
    repository: repository,
    readViewerProfile: () {
      final loaded = ref.read(currentProfileProvider).asData?.value;
      return loaded ?? ref.read(currentCharacterProfileProvider);
    },
    onLocalMatchCreated: chatRepository is LocalChatRepository
        ? (matchId, candidate) => chatRepository.registerLocalMatch(
            matchId: matchId,
            candidate: candidate,
          )
        : null,
  );
});

/// Estado reactivo del mazo de descubrimiento.
@immutable
class DiscoveryDeckState {
  const DiscoveryDeckState({
    required this.candidates,
    required this.filter,
    this.isSubmittingSwipe = false,
  });

  final List<CandidateProfile> candidates;
  final DeckFilterState filter;
  final bool isSubmittingSwipe;

  CandidateProfile? get currentCandidate =>
      candidates.isEmpty ? null : candidates.first;

  CandidateProfile? get nextCandidate =>
      candidates.length > 1 ? candidates[1] : null;

  DiscoveryDeckState copyWith({
    List<CandidateProfile>? candidates,
    DeckFilterState? filter,
    bool? isSubmittingSwipe,
  }) {
    return DiscoveryDeckState(
      candidates: candidates ?? this.candidates,
      filter: filter ?? this.filter,
      isSubmittingSwipe: isSubmittingSwipe ?? this.isSubmittingSwipe,
    );
  }
}

/// Controlador principal del mazo: aislado por `userId`, reactivo a cambios en
/// la ficha propia y sincronizado con `discoveryFilterProvider` como única
/// fuente de verdad de filtros.
class DiscoveryDeckController extends AsyncNotifier<DiscoveryDeckState> {
  @override
  Future<DiscoveryDeckState> build() async {
    final userId = ref.watch(
      currentAuthUserProvider.select((user) => user?.id),
    );
    final domainFilter = ref.watch(discoveryFilterProvider);
    final uiFilter = DeckFilterState.fromDiscoveryFilter(domainFilter);
    final gateway = ref.watch(discoveryDeckGatewayProvider);

    if (userId == null) {
      return DiscoveryDeckState(candidates: const [], filter: uiFilter);
    }

    // Si el usuario edita y guarda su propia ficha, se recalcula afinidad y mazo.
    try {
      await ref.watch(currentCharacterSheetProvider.future);
    } on ProfileRepositoryException catch (error) {
      throw DiscoveryRepositoryException(error.message, cause: error);
    }

    final candidates = await gateway.loadCandidates(uiFilter);
    return DiscoveryDeckState(candidates: candidates, filter: uiFilter);
  }

  bool get _isSwipeInFlight => state.asData?.value.isSubmittingSwipe ?? false;

  Future<void> applyFilter(DeckFilterState nextFilter) async {
    if (_isSwipeInFlight) {
      return;
    }
    final targetDomainFilter = nextFilter.toDiscoveryFilter();
    final currentDomainFilter = ref.read(discoveryFilterProvider);
    if (currentDomainFilter == targetDomainFilter) {
      await reload();
      return;
    }
    ref.read(discoveryFilterProvider.notifier).setFilter(targetDomainFilter);
    await future;
  }

  Future<void> clearFilters() => applyFilter(DeckFilterState.empty);

  Future<void> reload() async {
    if (_isSwipeInFlight) {
      return;
    }
    ref.invalidateSelf();
    try {
      await future;
    } on Object {
      // El estado AsyncError ya queda reflejado en `state` para `_DeckErrorView`.
    }
  }

  Future<void> resetSwipes() async {
    if (_isSwipeInFlight) {
      return;
    }
    final gateway = ref.read(discoveryDeckGatewayProvider);
    state = const AsyncLoading();
    try {
      await gateway.resetSwipes();
      if (!ref.mounted) {
        return;
      }
      ref.invalidateSelf();
      await future;
    } on Object catch (error, stackTrace) {
      if (ref.mounted) {
        state = AsyncError(error, stackTrace);
      }
    }
  }

  /// Ejecuta el swipe sobre la tarjeta superior y devuelve [DeckMatchEvent] si
  /// se produjo match. En caso de fallo de red restaura la tarjeta únicamente
  /// si el usuario y el filtro siguen siendo los mismos.
  Future<DeckMatchEvent?> swipe(DeckSwipeAction action) async {
    final current = state.asData?.value;
    if (current == null ||
        current.isSubmittingSwipe ||
        current.candidates.isEmpty) {
      return null;
    }

    final swipeUserId = ref.read(currentAuthUserProvider)?.id;
    final swipeFilter = current.filter;
    final target = current.candidates.first;
    final remaining = current.candidates.sublist(1);
    state = AsyncData(
      current.copyWith(candidates: remaining, isSubmittingSwipe: true),
    );

    final gateway = ref.read(discoveryDeckGatewayProvider);
    try {
      final matchEvent = await gateway.submitSwipe(target, action);
      if (ref.mounted) {
        final latest = state.asData?.value;
        if (latest != null) {
          state = AsyncData(latest.copyWith(isSubmittingSwipe: false));
        }
      }
      return matchEvent;
    } catch (_) {
      if (ref.mounted) {
        final activeUserId = ref.read(currentAuthUserProvider)?.id;
        final latest = state.asData?.value;
        if (activeUserId == swipeUserId &&
            latest != null &&
            latest.filter == swipeFilter) {
          final alreadyPresent = latest.candidates.any(
            (candidate) => candidate.id == target.id,
          );
          final restored = alreadyPresent
              ? latest.candidates
              : <CandidateProfile>[target, ...latest.candidates];
          state = AsyncData(
            latest.copyWith(candidates: restored, isSubmittingSwipe: false),
          );
        } else if (latest != null && latest.isSubmittingSwipe) {
          state = AsyncData(latest.copyWith(isSubmittingSwipe: false));
        }
      }
      rethrow;
    }
  }
}

final discoveryDeckControllerProvider =
    AsyncNotifierProvider<DiscoveryDeckController, DiscoveryDeckState>(
      DiscoveryDeckController.new,
      retry: (retryCount, error) => null,
    );
