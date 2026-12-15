import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase/supabase_provider.dart';
import '../../auth/data/auth_repository.dart';
import '../../profile/data/fandom_catalog_repository.dart';
import '../../profile/data/local_fandom_catalog_data.dart';
import '../../profile/data/profile_repository.dart';
import '../../profile/domain/character_sheet_draft.dart';
import '../../profile/domain/fandom_catalog.dart';
import '../../profile/domain/intent_mode.dart';
import '../../profile/domain/selected_fandom_config.dart';
import '../domain/affinity_engine.dart';
import '../domain/affinity_tag.dart';
import '../domain/discovery_filter.dart';
import '../domain/swipe_models.dart';
import 'discovery_repository_exception.dart';
import 'local_candidates_data.dart';

export 'discovery_repository_exception.dart';

/// Contrato del feed de descubrimiento y swipes.
abstract interface class DiscoveryRepository {
  /// Mazo de ejemplo síncrono, calculado frente a [kSampleCharacterSheetDraft].
  List<CandidateProfile> getSampleCandidates();

  /// Candidatos aún sin swipe que cumplen [filter], por compatibilidad
  /// descendente.
  Future<List<CandidateProfile>> fetchCandidates({
    DiscoveryFilter filter = DiscoveryFilter.empty,
  });

  /// Registra un swipe (idempotente: el primero es el definitivo) e informa
  /// de si ha producido un match.
  Future<SwipeOutcome> recordSwipe({
    required CandidateProfile candidate,
    required SwipeDirection direction,
  });

  /// Reinicia el mazo del usuario activo en modo local; no-op en Supabase.
  Future<void> resetLocalSwipes();
}

const AffinityEngine _engine = AffinityEngine();

CandidateProfile _buildCandidate({
  required String id,
  required CharacterSheetDraft sheet,
  required bool isDemo,
  required List<SelectedFandomConfig> viewerFandoms,
  required List<FandomCatalogItem> catalog,
}) {
  final affinity = _engine.evaluate(
    viewerFandoms: viewerFandoms,
    candidateFandoms: sheet.selectedFandoms,
    catalog: catalog,
  );
  return CandidateProfile(
    id: id,
    displayName: sheet.displayName,
    age: sheet.age ?? 0,
    city: sheet.city,
    bio: sheet.bio,
    intentMode: sheet.intentMode,
    avatarUrl: sheet.avatarUrl,
    isDemo: isDemo,
    fandoms: [
      for (final selection in sheet.selectedFandoms)
        if (catalog.byIdOrSlug(selection.fandomId) case final fandom?)
          selection.toFandomSummary(fandom),
    ],
    compatibilityPercent: affinity.compatibilityPercent,
    highlights: affinity.highlights,
    icebreakers: affinity.icebreakers,
    sharedFandomSlugs: affinity.sharedFandomSlugs,
  );
}

/// Compatibilidad descendente con desempate estable por nombre e id.
int _compareCandidates(CandidateProfile a, CandidateProfile b) {
  final byScore = b.compatibilityPercent.compareTo(a.compatibilityPercent);
  if (byScore != 0) {
    return byScore;
  }
  final byName = a.displayName.compareTo(b.displayName);
  return byName != 0 ? byName : a.id.compareTo(b.id);
}

List<CandidateProfile> _buildLocalDeck({
  required Iterable<LocalCandidate> candidates,
  required List<SelectedFandomConfig> viewerFandoms,
  required List<FandomCatalogItem> catalog,
}) {
  return [
    for (final candidate in candidates)
      _buildCandidate(
        id: candidate.id,
        sheet: candidate.sheet,
        isDemo: candidate.isDemo,
        viewerFandoms: viewerFandoms,
        catalog: catalog,
      ),
  ]..sort(_compareCandidates);
}

void _ensureNotSelf(String userId, CandidateProfile candidate) {
  if (candidate.id.toLowerCase() == userId.toLowerCase()) {
    throw const DiscoveryRepositoryException(
      'No puedes deslizar tu propia ficha.',
    );
  }
}

/// Implementación en memoria para modo local (sin `--dart-define`) y tests,
/// con el historial de swipes aislado por `userId`.
class LocalDiscoveryRepository implements DiscoveryRepository {
  LocalDiscoveryRepository({
    List<FandomCatalogItem>? catalog,
    this.candidates = LocalCandidatesData.candidates,
    this.userIdResolver,
    this.currentSheetResolver,
  }) : _catalog = catalog ?? LocalFandomCatalogData.catalog;

  final List<FandomCatalogItem> _catalog;
  final List<LocalCandidate> candidates;
  final String? Function()? userIdResolver;

  /// Ficha del usuario actual; si falta se usa [kSampleCharacterSheetDraft].
  final Future<CurrentCharacterSheet?> Function()? currentSheetResolver;

  /// `userId -> targetId -> dirección`. Como en `public.swipes` (sin UPDATE),
  /// el primer swipe es definitivo.
  final Map<String, Map<String, SwipeDirection>> _swipesByUser = {};

  String _activeUserId() =>
      userIdResolver?.call() ?? LocalProfileRepository.localUserId;

  @override
  List<CandidateProfile> getSampleCandidates() => _buildLocalDeck(
    candidates: candidates,
    viewerFandoms: kSampleCharacterSheetDraft.selectedFandoms,
    catalog: _catalog,
  );

  @override
  Future<List<CandidateProfile>> fetchCandidates({
    DiscoveryFilter filter = DiscoveryFilter.empty,
  }) async {
    final uid = _activeUserId();
    final viewer =
        (await currentSheetResolver?.call())?.draft ??
        kSampleCharacterSheetDraft;
    final swiped = _swipesByUser[uid] ?? const {};
    final deck = _buildLocalDeck(
      candidates: candidates.where(
        (candidate) => candidate.id != uid && !swiped.containsKey(candidate.id),
      ),
      viewerFandoms: viewer.selectedFandoms,
      catalog: _catalog,
    );
    return [
      for (final candidate in deck)
        if (filter.matches(candidate, viewerMode: viewer.intentMode)) candidate,
    ];
  }

  @override
  Future<SwipeOutcome> recordSwipe({
    required CandidateProfile candidate,
    required SwipeDirection direction,
  }) async {
    final uid = _activeUserId();
    _ensureNotSelf(uid, candidate);
    final recorded = _swipesByUser
        .putIfAbsent(uid, () => {})
        .putIfAbsent(candidate.id, () => direction);
    final matchesOnLike =
        candidate.isDemo ||
        candidates.any(
          (local) => local.id == candidate.id && local.matchesOnLike,
        );
    final isMatch =
        direction.isPositive && recorded.isPositive && matchesOnLike;
    return SwipeOutcome.resolve(
      candidate: candidate,
      direction: direction,
      matchId: isMatch ? canonicalMatchId(uid, candidate.id) : null,
    );
  }

  @override
  Future<void> resetLocalSwipes() async {
    _swipesByUser.remove(_activeUserId());
  }
}

/// Implementación real sobre Supabase (PostgREST) respetando RLS.
class SupabaseDiscoveryRepository implements DiscoveryRepository {
  SupabaseDiscoveryRepository(this._client, this._catalogRepository);

  /// Candidatos a partir de los cuales deja de paginar; al agotar el mazo,
  /// basta con volver a pedirlo.
  static const int targetDeckSize = 60;

  /// Perfiles por página: con un tope de 5 fandoms por perfil, sus
  /// `user_fandoms` (≤ 500 filas) nunca superan el `max_rows` de PostgREST.
  static const int profilePageSize = 100;

  static const int swipePageSize = 500;

  static const String _uniqueViolation = '23505';

  final SupabaseClient _client;
  final FandomCatalogRepository _catalogRepository;

  String _requireUserId() {
    final user = _client.auth.currentUser;
    if (user == null) {
      throw const DiscoveryRepositoryException(
        'Tu sesión ha caducado. Inicia sesión de nuevo.',
      );
    }
    return user.id;
  }

  /// Traduce cualquier fallo de red/PostgREST a un mensaje para la UI.
  Future<T> _guard<T>(String message, Future<T> Function() action) async {
    try {
      return await action();
    } on DiscoveryRepositoryException {
      rethrow;
    } on Exception catch (error) {
      throw DiscoveryRepositoryException(message, cause: error);
    }
  }

  @override
  List<CandidateProfile> getSampleCandidates() =>
      LocalDiscoveryRepository().getSampleCandidates();

  @override
  Future<List<CandidateProfile>> fetchCandidates({
    DiscoveryFilter filter = DiscoveryFilter.empty,
  }) async {
    final uid = _requireUserId();
    return _guard('No se pudieron cargar nuevas fichas.', () async {
      final catalogFuture = _catalogRepository.fetchCatalog();
      final viewerFandomsFuture = _fetchFandoms([uid]);
      final viewerModeFuture = _fetchIntentMode(uid);
      final swipedFuture = _fetchSwipedIds(uid);
      await Future.wait<void>([
        catalogFuture,
        viewerFandomsFuture,
        viewerModeFuture,
        swipedFuture,
      ]);
      final catalog = await catalogFuture;
      final viewerFandoms = (await viewerFandomsFuture)[uid] ?? const [];
      final viewerMode = await viewerModeFuture;
      final swiped = await swipedFuture;
      final modes = [
        for (final mode in filter.acceptedModes(viewerMode: viewerMode))
          mode.value,
      ];

      // Se pagina hasta llenar el mazo: así, quien ya ha deslizado muchas
      // fichas o usa filtros estrictos sigue alcanzando las restantes.
      final deck = <CandidateProfile>[];
      for (
        var from = 0;
        deck.length < targetDeckSize;
        from += profilePageSize
      ) {
        final rows = await _client
            .from('profiles')
            .select(
              'id, display_name, age, city, bio, avatar_url, intent_mode, '
              'is_demo',
            )
            .eq('onboarding_completed', true)
            .neq('id', uid)
            .inFilter('intent_mode', modes)
            .order('created_at', ascending: false)
            .order('id', ascending: true)
            .range(from, from + profilePageSize - 1);
        final pending = [
          for (final row in rows)
            if (!swiped.contains(row['id'].toString())) row,
        ];
        final fandomsByUser = await _fetchFandoms([
          for (final row in pending) row['id'].toString(),
        ]);
        for (final row in pending) {
          final id = row['id'].toString();
          final candidate = _buildCandidate(
            id: id,
            sheet: _sheetFromRow(row, fandomsByUser[id] ?? const []),
            isDemo: row['is_demo'] == true,
            viewerFandoms: viewerFandoms,
            catalog: catalog,
          );
          if (filter.matches(candidate, viewerMode: viewerMode)) {
            deck.add(candidate);
          }
        }
        if (rows.length < profilePageSize) {
          break;
        }
      }
      return deck..sort(_compareCandidates);
    });
  }

  CharacterSheetDraft _sheetFromRow(
    Map<String, dynamic> row,
    List<SelectedFandomConfig> fandoms,
  ) {
    final age = row['age'];
    return CharacterSheetDraft(
      displayName: (row['display_name'] ?? '').toString(),
      age: age is num ? age.toInt() : null,
      city: (row['city'] ?? '').toString(),
      bio: (row['bio'] ?? '').toString(),
      intentMode: IntentMode.fromValue(
        (row['intent_mode'] ?? 'both').toString(),
      ),
      avatarUrl: row['avatar_url'] as String?,
      selectedFandoms: fandoms,
    );
  }

  Future<IntentMode> _fetchIntentMode(String uid) async {
    final row = await _client
        .from('profiles')
        .select('intent_mode')
        .eq('id', uid)
        .maybeSingle();
    return IntentMode.fromValue((row?['intent_mode'] ?? 'both').toString());
  }

  Future<Map<String, List<SelectedFandomConfig>>> _fetchFandoms(
    List<String> userIds,
  ) async {
    if (userIds.isEmpty) {
      return const {};
    }
    final rows = await _client
        .from('user_fandoms')
        .select('user_id, fandom_id, attributes, sort_order')
        .inFilter('user_id', userIds)
        .order('sort_order', ascending: true);
    final byUser = <String, List<SelectedFandomConfig>>{};
    for (final row in rows) {
      byUser
          .putIfAbsent(row['user_id'].toString(), () => [])
          .add(SelectedFandomConfig.fromJson(row));
    }
    return byUser;
  }

  /// Todos los `target_id` ya swipeados (paginado para no truncarse en
  /// `max_rows` y volver a mostrar fichas descartadas).
  Future<Set<String>> _fetchSwipedIds(String uid) async {
    final ids = <String>{};
    for (var from = 0; ; from += swipePageSize) {
      final rows = await _client
          .from('swipes')
          .select('target_id')
          .eq('swiper_id', uid)
          .order('target_id', ascending: true)
          .range(from, from + swipePageSize - 1);
      ids.addAll(rows.map((row) => row['target_id'].toString()));
      if (rows.length < swipePageSize) {
        return ids;
      }
    }
  }

  @override
  Future<SwipeOutcome> recordSwipe({
    required CandidateProfile candidate,
    required SwipeDirection direction,
  }) async {
    final uid = _requireUserId();
    _ensureNotSelf(uid, candidate);
    return _guard(
      'No se pudo registrar tu swipe. Inténtalo de nuevo.',
      () async {
        try {
          // Siempre insert: no hay policy UPDATE en `swipes`.
          await _client.from('swipes').insert({
            'swiper_id': uid,
            'target_id': candidate.id,
            'direction': direction.dbValue,
          });
        } on PostgrestException catch (error) {
          // Doble tap o reintento: el swipe ya estaba guardado.
          if (error.code != _uniqueViolation) {
            rethrow;
          }
        }
        return SwipeOutcome.resolve(
          candidate: candidate,
          direction: direction,
          matchId: direction.isPositive
              ? await _findMatchId(uid, candidate.id)
              : null,
        );
      },
    );
  }

  /// Match creado por el trigger `handle_new_swipe()`, si lo hay.
  Future<String?> _findMatchId(String uid, String candidateId) async {
    final pair = canonicalMatchPair(uid, candidateId);
    final row = await _client
        .from('matches')
        .select('id')
        .eq('user_a', pair.userA)
        .eq('user_b', pair.userB)
        .maybeSingle();
    return row?['id']?.toString();
  }

  /// Los swipes son definitivos en backend (sin policy DELETE).
  @override
  Future<void> resetLocalSwipes() async {}
}

final discoveryRepositoryProvider = Provider<DiscoveryRepository>((ref) {
  final client = ref.watch(supabaseClientProvider);
  if (client == null) {
    return LocalDiscoveryRepository(
      userIdResolver: () => ref.read(currentAuthUserProvider)?.id,
      currentSheetResolver: () =>
          ref.read(profileRepositoryProvider).fetchCurrentSheet(),
    );
  }
  return SupabaseDiscoveryRepository(
    client,
    ref.watch(fandomCatalogRepositoryProvider),
  );
});

final sampleCandidatesProvider = Provider<List<CandidateProfile>>((ref) {
  return ref.watch(discoveryRepositoryProvider).getSampleCandidates();
});

/// Estado de los filtros del mazo (se reinicia al cambiar de cuenta).
class DiscoveryFilterNotifier extends Notifier<DiscoveryFilter> {
  @override
  DiscoveryFilter build() {
    ref.watch(currentAuthUserProvider.select((user) => user?.id));
    return DiscoveryFilter.empty;
  }

  void setIntentMode(IntentMode? mode) {
    state = state.copyWith(intentMode: mode, clearIntentMode: mode == null);
  }

  void toggleFandom(String fandomId) {
    final next = {...state.fandomIds};
    if (!next.remove(fandomId)) {
      next.add(fandomId);
    }
    state = state.copyWith(fandomIds: Set.unmodifiable(next));
  }

  void setFilter(DiscoveryFilter filter) => state = filter;

  void clear() => state = DiscoveryFilter.empty;
}

final discoveryFilterProvider =
    NotifierProvider<DiscoveryFilterNotifier, DiscoveryFilter>(
      DiscoveryFilterNotifier.new,
    );

/// Mazo reactivo: se recalcula al cambiar de usuario, ficha, catálogo o
/// filtros. No se refresca tras cada swipe (la UI avanza su propio mazo).
final discoveryCandidatesProvider = FutureProvider<List<CandidateProfile>>((
  ref,
) async {
  final userId = ref.watch(currentAuthUserProvider.select((user) => user?.id));
  final repository = ref.watch(discoveryRepositoryProvider);
  final filter = ref.watch(discoveryFilterProvider);
  if (userId == null) {
    return const [];
  }
  // El repositorio ya carga el catálogo por su cuenta. Aquí solo se recarga si
  // cambia o se recupera de un error, sin bloquear el mazo durante los
  // reintentos automáticos de `fandomCatalogProvider`.
  ref.listen(fandomCatalogProvider, (previous, next) {
    if (previous == null || !next.hasValue || next.hasError) {
      return;
    }
    final changed = previous.hasValue && !identical(previous.value, next.value);
    if (previous.hasError || changed) {
      ref.invalidateSelf();
    }
  });
  try {
    await ref.watch(currentCharacterSheetProvider.future);
    return await repository.fetchCandidates(filter: filter);
  } on ProfileRepositoryException catch (error) {
    throw DiscoveryRepositoryException(error.message, cause: error);
  }
}, retry: (retryCount, error) => null);
