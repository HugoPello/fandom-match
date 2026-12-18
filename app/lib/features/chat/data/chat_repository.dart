import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase/supabase_provider.dart';
import '../../auth/data/auth_repository.dart';
import '../../discovery/data/local_candidates_data.dart';
import '../../discovery/domain/affinity_engine.dart';
import '../../discovery/domain/affinity_tag.dart';
import '../../profile/data/fandom_catalog_repository.dart';
import '../../profile/data/local_fandom_catalog_data.dart';
import '../../profile/data/profile_repository.dart';
import '../../profile/domain/character_sheet_draft.dart';
import '../../profile/domain/fandom_catalog.dart';
import '../../profile/domain/fandom_summary.dart';
import '../../profile/domain/intent_mode.dart';
import '../../profile/domain/selected_fandom_config.dart';
import '../domain/chat_models.dart';
import '../domain/chat_repository_exception.dart';

export '../domain/chat_models.dart';
export '../domain/chat_repository_exception.dart';

/// Contrato de matches, chat 1:1 en tiempo real y acciones de conversación.
abstract interface class ChatRepository {
  /// Stream reactivo con los hilos de match ordenados por actividad reciente.
  Stream<List<MatchThreadSummary>> watchMatches();

  /// Consulta puntual de todos los hilos de match del usuario actual.
  Future<List<MatchThreadSummary>> fetchMatches();

  /// Consulta puntual de un hilo de match por su identificador (`null` si no existe).
  Future<MatchThreadSummary?> fetchMatchById(String matchId);

  /// Stream reactivo del historial de mensajes de [matchId] en orden cronológico.
  Stream<List<ChatMessage>> watchMessages(String matchId);

  /// Valida y envía un mensaje en [matchId].
  Future<ChatMessage> sendMessage({
    required String matchId,
    required String content,
  });

  /// Marca como leídos los mensajes recibidos en [matchId] y devuelve cuántos
  /// se actualizaron.
  Future<int> markMessagesRead(String matchId);

  /// Deshace el match (borrando el chat asociado).
  Future<void> unmatch(String matchId);
}

CharacterProfileSummary _profileSummaryFromSheet({
  required String id,
  required CharacterSheetDraft sheet,
  required List<FandomCatalogItem> catalog,
  bool isDemo = false,
  bool onboardingCompleted = true,
}) {
  return CharacterProfileSummary(
    id: id,
    displayName: sheet.displayName.trim(),
    age: sheet.age ?? 0,
    city: sheet.city.trim(),
    bio: sheet.bio.trim(),
    intentMode: sheet.intentMode,
    fandoms: List.unmodifiable([
      for (final selection in sheet.orderedFandoms)
        if (catalog.byIdOrSlug(selection.fandomId) case final fandom?)
          selection.toFandomSummary(fandom),
    ]),
    avatarUrl: sheet.avatarUrl,
    onboardingCompleted: onboardingCompleted,
    isDemo: isDemo,
  );
}

/// Implementación reactiva en memoria para modo local (sin Supabase) y tests,
/// con estado aislado por `userId`.
class LocalChatRepository implements ChatRepository {
  LocalChatRepository({
    List<FandomCatalogItem>? catalog,
    this.userIdResolver,
    this.currentSheetResolver,
    this.affinityEngine = const AffinityEngine(),
    DateTime Function()? clock,
  }) : _catalog = catalog ?? LocalFandomCatalogData.catalog,
       _clock = clock ?? DateTime.now;

  static const String demoMatchLunaId = 'demo-match';
  static const String demoMatchKaelId = 'demo-match-2';

  final List<FandomCatalogItem> _catalog;
  final String? Function()? userIdResolver;

  /// Ficha del usuario actual; si falta se usa [kSampleCharacterSheetDraft].
  final Future<CurrentCharacterSheet?> Function()? currentSheetResolver;

  final AffinityEngine affinityEngine;
  final DateTime Function() _clock;

  final Map<String, _LocalUserChatState> _stateByUser = {};
  final StreamController<String> _userChanges =
      StreamController<String>.broadcast();
  final Set<StreamController<Object?>> _activeControllers = {};
  final Set<StreamSubscription<String>> _activeSubscriptions = {};

  int _messageSeq = 0;
  bool _disposed = false;

  String _activeUserId() =>
      userIdResolver?.call() ?? LocalProfileRepository.localUserId;

  _LocalUserChatState _ensureUserState(String uid) {
    return _stateByUser.putIfAbsent(uid, () => _createInitialState(uid));
  }

  _LocalUserChatState _createInitialState(String uid) {
    final now = _clock().toUtc();
    final matches = <String, _LocalMatchRecord>{};
    final messagesByMatch = <String, List<ChatMessage>>{};

    final luna = _findLocalCandidate('candidate-luna');
    if (luna != null) {
      final createdAt = now.subtract(const Duration(hours: 2));
      matches[demoMatchLunaId] = _LocalMatchRecord.fromLocalCandidate(
        matchId: demoMatchLunaId,
        candidate: luna,
        createdAt: createdAt,
        catalog: _catalog,
      );
      messagesByMatch[demoMatchLunaId] = [
        ChatMessage(
          id: 'demo-luna-1',
          matchId: demoMatchLunaId,
          senderId: luna.id,
          content:
              '¡Match! Un Gryffindor y una Slytherin… esto promete debate.',
          createdAt: now.subtract(const Duration(minutes: 45)),
          readAt: now.subtract(const Duration(minutes: 40)),
        ),
        ChatMessage(
          id: 'demo-luna-2',
          matchId: demoMatchLunaId,
          senderId: uid,
          content: 'Al menos coincidimos en apoyar a la Alianza Rebelde.',
          createdAt: now.subtract(const Duration(minutes: 32)),
          readAt: now.subtract(const Duration(minutes: 30)),
        ),
        ChatMessage(
          id: 'demo-luna-3',
          matchId: demoMatchLunaId,
          senderId: luna.id,
          content: '¿Listo para defender a la Alianza Rebelde esta noche?',
          createdAt: now.subtract(const Duration(minutes: 5)),
        ),
      ];
    }

    final kael = _findLocalCandidate('candidate-kael');
    if (kael != null) {
      final createdAt = now.subtract(const Duration(hours: 5));
      matches[demoMatchKaelId] = _LocalMatchRecord.fromLocalCandidate(
        matchId: demoMatchKaelId,
        candidate: kael,
        createdAt: createdAt,
        catalog: _catalog,
      );
      messagesByMatch[demoMatchKaelId] = [
        ChatMessage(
          id: 'demo-kael-1',
          matchId: demoMatchKaelId,
          senderId: kael.id,
          content: '¿Qué juego co-op tienes pendiente este finde?',
          createdAt: now.subtract(const Duration(hours: 2)),
          readAt: now.subtract(const Duration(hours: 1, minutes: 30)),
        ),
      ];
    }

    return _LocalUserChatState(
      matches: matches,
      messagesByMatch: messagesByMatch,
    );
  }

  LocalCandidate? _findLocalCandidate(String id) {
    for (final candidate in LocalCandidatesData.candidates) {
      if (candidate.id == id) {
        return candidate;
      }
    }
    return null;
  }

  Future<CharacterSheetDraft> _resolveViewerSheet() async {
    return (await currentSheetResolver?.call())?.draft ??
        kSampleCharacterSheetDraft;
  }

  MatchThreadSummary _buildThreadSummary({
    required String uid,
    required _LocalMatchRecord record,
    required List<ChatMessage> messages,
    required List<SelectedFandomConfig> viewerFandoms,
  }) {
    final sortedMessages = sortChatMessages(messages);
    final lastMessage = sortedMessages.isEmpty ? null : sortedMessages.last;
    final unreadCount = sortedMessages
        .where((message) => !message.isMine(uid) && !message.isRead)
        .length;

    if (record.precomputedAffinity case final affinity?) {
      return MatchThreadSummary(
        matchId: record.matchId,
        createdAt: record.createdAt,
        otherProfile: record.otherProfile,
        compatibilityPercent: affinity.compatibilityPercent,
        highlights: affinity.highlights,
        icebreakers: affinity.icebreakers,
        lastMessage: lastMessage,
        unreadCount: unreadCount,
      );
    }

    final affinity = affinityEngine.evaluate(
      viewerFandoms: viewerFandoms,
      candidateFandoms: record.otherFandoms,
      catalog: _catalog,
    );
    return MatchThreadSummary(
      matchId: record.matchId,
      createdAt: record.createdAt,
      otherProfile: record.otherProfile,
      compatibilityPercent: affinity.compatibilityPercent,
      highlights: affinity.highlights,
      icebreakers: affinity.icebreakers,
      lastMessage: lastMessage,
      unreadCount: unreadCount,
    );
  }

  Future<List<MatchThreadSummary>> _buildThreadsForUser(String uid) async {
    final state = _ensureUserState(uid);
    final viewer = await _resolveViewerSheet();
    final threads = [
      for (final record in state.matches.values)
        _buildThreadSummary(
          uid: uid,
          record: record,
          messages: state.messagesByMatch[record.matchId] ?? const [],
          viewerFandoms: viewer.selectedFandoms,
        ),
    ];
    return sortMatchThreads(threads);
  }

  void _notifyUser(String uid) {
    if (!_disposed && !_userChanges.isClosed) {
      _userChanges.add(uid);
    }
  }

  /// Registra un match recién producido desde swipe en modo local (idempotente)
  /// sin mensajes iniciales para mostrar la barra de rompehielos al instante.
  void registerLocalMatch({
    required String matchId,
    required CandidateProfile candidate,
    DateTime? createdAt,
  }) {
    final uid = _activeUserId();
    final state = _ensureUserState(uid);
    if (state.matches.containsKey(matchId)) {
      return;
    }
    state.matches[matchId] = _LocalMatchRecord(
      matchId: matchId,
      createdAt: (createdAt ?? _clock()).toUtc(),
      otherProfile: candidate.toCharacterProfileSummary(),
      otherFandoms: const [],
      precomputedAffinity: (
        compatibilityPercent: candidate.compatibilityPercent,
        highlights: List.unmodifiable(candidate.highlights),
        icebreakers: List.unmodifiable(candidate.icebreakers),
      ),
    );
    state.messagesByMatch.putIfAbsent(matchId, () => []);
    _notifyUser(uid);
  }

  @override
  Stream<List<MatchThreadSummary>> watchMatches() {
    final uid = _activeUserId();
    late final StreamController<List<MatchThreadSummary>> controller;
    StreamSubscription<String>? changeSub;

    Future<void> emitSnapshot() async {
      try {
        final threads = await _buildThreadsForUser(uid);
        if (!controller.isClosed) {
          controller.add(threads);
        }
      } on Object catch (error, stackTrace) {
        if (!controller.isClosed) {
          controller.addError(error, stackTrace);
        }
      }
    }

    controller = StreamController<List<MatchThreadSummary>>(
      onListen: () {
        if (_disposed) {
          unawaited(controller.close());
          return;
        }
        unawaited(emitSnapshot());
        changeSub = _userChanges.stream
            .where((changedUid) => changedUid == uid)
            .listen((_) => unawaited(emitSnapshot()));
        _activeSubscriptions.add(changeSub!);
      },
      onCancel: () async {
        if (changeSub != null) {
          _activeSubscriptions.remove(changeSub);
          await changeSub!.cancel();
        }
        _activeControllers.remove(controller);
        if (!controller.isClosed) {
          await controller.close();
        }
      },
    );
    _activeControllers.add(controller);
    return controller.stream;
  }

  @override
  Future<List<MatchThreadSummary>> fetchMatches() {
    return _buildThreadsForUser(_activeUserId());
  }

  @override
  Future<MatchThreadSummary?> fetchMatchById(String matchId) async {
    final uid = _activeUserId();
    final state = _ensureUserState(uid);
    final record = state.matches[matchId];
    if (record == null) {
      return null;
    }
    final viewer = await _resolveViewerSheet();
    return _buildThreadSummary(
      uid: uid,
      record: record,
      messages: state.messagesByMatch[matchId] ?? const [],
      viewerFandoms: viewer.selectedFandoms,
    );
  }

  @override
  Stream<List<ChatMessage>> watchMessages(String matchId) {
    final uid = _activeUserId();
    late final StreamController<List<ChatMessage>> controller;
    StreamSubscription<String>? changeSub;

    void emitSnapshot() {
      if (controller.isClosed) {
        return;
      }
      final state = _ensureUserState(uid);
      final messages = state.messagesByMatch[matchId] ?? const <ChatMessage>[];
      controller.add(sortChatMessages(messages));
    }

    controller = StreamController<List<ChatMessage>>(
      onListen: () {
        if (_disposed) {
          unawaited(controller.close());
          return;
        }
        emitSnapshot();
        changeSub = _userChanges.stream
            .where((changedUid) => changedUid == uid)
            .listen((_) => emitSnapshot());
        _activeSubscriptions.add(changeSub!);
      },
      onCancel: () async {
        if (changeSub != null) {
          _activeSubscriptions.remove(changeSub);
          await changeSub!.cancel();
        }
        _activeControllers.remove(controller);
        if (!controller.isClosed) {
          await controller.close();
        }
      },
    );
    _activeControllers.add(controller);
    return controller.stream;
  }

  @override
  Future<ChatMessage> sendMessage({
    required String matchId,
    required String content,
  }) async {
    final normalized = ChatMessageValidator.normalizeAndValidate(content);
    final uid = _activeUserId();
    final state = _ensureUserState(uid);
    if (!state.matches.containsKey(matchId)) {
      throw const ChatRepositoryException('Este match ya no está disponible.');
    }
    final message = ChatMessage(
      id: 'local-msg-${++_messageSeq}',
      matchId: matchId,
      senderId: uid,
      content: normalized,
      createdAt: _clock().toUtc(),
    );
    state.messagesByMatch.putIfAbsent(matchId, () => []).add(message);
    _notifyUser(uid);
    return message;
  }

  @override
  Future<int> markMessagesRead(String matchId) async {
    final uid = _activeUserId();
    final state = _ensureUserState(uid);
    if (!state.matches.containsKey(matchId)) {
      throw const ChatRepositoryException('Match no encontrado o sin acceso.');
    }
    final messages = state.messagesByMatch[matchId];
    if (messages == null || messages.isEmpty) {
      return 0;
    }
    final readAt = _clock().toUtc();
    var updated = 0;
    for (var i = 0; i < messages.length; i++) {
      final message = messages[i];
      if (!message.isMine(uid) && !message.isRead) {
        messages[i] = message.copyWith(readAt: readAt);
        updated++;
      }
    }
    if (updated > 0) {
      _notifyUser(uid);
    }
    return updated;
  }

  @override
  Future<void> unmatch(String matchId) async {
    final uid = _activeUserId();
    final state = _ensureUserState(uid);
    final removed = state.matches.remove(matchId) != null;
    state.messagesByMatch.remove(matchId);
    if (removed) {
      _notifyUser(uid);
    }
  }

  /// Cierra suscripciones y `StreamController`s activos para evitar fugas.
  void dispose() {
    if (_disposed) {
      return;
    }
    _disposed = true;
    for (final subscription in _activeSubscriptions.toList()) {
      unawaited(subscription.cancel());
    }
    _activeSubscriptions.clear();
    for (final controller in _activeControllers.toList()) {
      if (!controller.isClosed) {
        unawaited(controller.close());
      }
    }
    _activeControllers.clear();
    if (!_userChanges.isClosed) {
      unawaited(_userChanges.close());
    }
  }
}

/// Implementación real sobre Supabase (PostgREST + Realtime) respetando RLS.
class SupabaseChatRepository implements ChatRepository {
  SupabaseChatRepository(
    this._client,
    this._catalogRepository, {
    this.affinityEngine = const AffinityEngine(),
    this.realtimeDebounce = const Duration(milliseconds: 150),
    this.messagesPageLimit = defaultMessagesPageLimit,
  });

  /// Ventana inicial de mensajes recientes cargados por conversación.
  static const int defaultMessagesPageLimit = 100;

  /// Tamaño de página para consultar mensajes al hidratar la lista de matches.
  static const int _matchMessagesPageSize = 500;

  final SupabaseClient _client;
  final FandomCatalogRepository _catalogRepository;
  final AffinityEngine affinityEngine;
  final Duration realtimeDebounce;
  final int messagesPageLimit;

  /// Emite localmente cada mensaje recién enviado para reflejarlo al instante
  /// en `watchMessages` y `watchMatches` incluso si el eco Realtime tarda.
  final StreamController<ChatMessage> _localSentMessages =
      StreamController<ChatMessage>.broadcast();

  int _channelSeq = 0;
  bool _disposed = false;

  String _requireUserId() {
    final user = _client.auth.currentUser;
    if (user == null) {
      throw const ChatRepositoryException(
        'Tu sesión ha caducado. Inicia sesión de nuevo.',
      );
    }
    return user.id;
  }

  Future<T> _guard<T>(String message, Future<T> Function() action) async {
    try {
      return await action();
    } on ChatRepositoryException {
      rethrow;
    } on Object catch (error) {
      throw ChatRepositoryException(message, cause: error);
    }
  }

  @override
  Future<List<MatchThreadSummary>> fetchMatches() async {
    final uid = _requireUserId();
    return _guard('No se pudieron cargar tus matches.', () async {
      final matchRows = await _client
          .from('matches')
          .select('id, user_a, user_b, created_at')
          .order('created_at', ascending: false);
      if (matchRows.isEmpty) {
        return const [];
      }
      return _hydrateMatches(uid: uid, matchRows: matchRows);
    });
  }

  @override
  Future<MatchThreadSummary?> fetchMatchById(String matchId) async {
    final uid = _requireUserId();
    return _guard('No se pudo cargar este match.', () async {
      final row = await _client
          .from('matches')
          .select('id, user_a, user_b, created_at')
          .eq('id', matchId)
          .maybeSingle();
      if (row == null) {
        return null;
      }
      final threads = await _hydrateMatches(uid: uid, matchRows: [row]);
      return threads.firstOrNull;
    });
  }

  Future<List<MatchThreadSummary>> _hydrateMatches({
    required String uid,
    required List<Map<String, dynamic>> matchRows,
  }) async {
    final matchIds = <String>[];
    final otherUserIds = <String>{};
    for (final row in matchRows) {
      matchIds.add(row['id'].toString());
      otherUserIds.add(_otherUserId(row, uid));
    }

    final catalogFuture = _catalogRepository.fetchCatalog();
    final profilesFuture = _fetchProfiles(otherUserIds.toList());
    final fandomsFuture = _fetchFandoms([uid, ...otherUserIds]);
    final summaryFuture = _fetchMatchMessageSummaries(
      matchIds: matchIds,
      uid: uid,
    );
    await Future.wait<void>([
      catalogFuture,
      profilesFuture,
      fandomsFuture,
      summaryFuture,
    ]);

    final catalog = await catalogFuture;
    final profilesById = await profilesFuture;
    final fandomsByUser = await fandomsFuture;
    final messageSummaries = await summaryFuture;
    final viewerFandoms = fandomsByUser[uid] ?? const [];

    final threads = <MatchThreadSummary>[];
    for (final row in matchRows) {
      final matchId = row['id'].toString();
      final otherId = _otherUserId(row, uid);
      final profileRow = profilesById[otherId];
      if (profileRow == null) {
        continue;
      }
      final otherFandoms = fandomsByUser[otherId] ?? const [];
      final otherSheet = _sheetFromRow(profileRow, otherFandoms);
      final otherProfile = _profileSummaryFromSheet(
        id: otherId,
        sheet: otherSheet,
        catalog: catalog,
        isDemo: profileRow['is_demo'] == true,
        onboardingCompleted: profileRow['onboarding_completed'] != false,
      );
      final affinity = affinityEngine.evaluate(
        viewerFandoms: viewerFandoms,
        candidateFandoms: otherFandoms,
        catalog: catalog,
      );
      final lastMessage = messageSummaries.lastByMatch[matchId];
      final unreadCount = messageSummaries.unreadByMatch[matchId] ?? 0;
      final createdAt =
          DateTime.tryParse((row['created_at'] ?? '').toString()) ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
      threads.add(
        MatchThreadSummary(
          matchId: matchId,
          createdAt: createdAt,
          otherProfile: otherProfile,
          compatibilityPercent: affinity.compatibilityPercent,
          highlights: affinity.highlights,
          icebreakers: affinity.icebreakers,
          lastMessage: lastMessage,
          unreadCount: unreadCount,
        ),
      );
    }

    return sortMatchThreads(threads);
  }

  String _otherUserId(Map<String, dynamic> matchRow, String currentUserId) {
    final userA = matchRow['user_a'].toString();
    final userB = matchRow['user_b'].toString();
    return userA.toLowerCase() == currentUserId.toLowerCase() ? userB : userA;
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

  Future<Map<String, Map<String, dynamic>>> _fetchProfiles(
    List<String> userIds,
  ) async {
    if (userIds.isEmpty) {
      return const {};
    }
    final rows = await _client
        .from('profiles')
        .select(
          'id, display_name, age, city, bio, avatar_url, intent_mode, '
          'is_demo, onboarding_completed',
        )
        .inFilter('id', userIds);
    return {for (final row in rows) row['id'].toString(): row};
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

  /// Pagina mensajes de forma segura para no quedar truncado por el tope de
  /// 1000 filas de PostgREST y obtener `lastMessage` + `unreadCount` exactos.
  Future<
    ({Map<String, ChatMessage> lastByMatch, Map<String, int> unreadByMatch})
  >
  _fetchMatchMessageSummaries({
    required List<String> matchIds,
    required String uid,
  }) async {
    if (matchIds.isEmpty) {
      return (
        lastByMatch: const <String, ChatMessage>{},
        unreadByMatch: const <String, int>{},
      );
    }
    final lastByMatch = <String, ChatMessage>{};
    final unreadByMatch = <String, int>{};

    for (var from = 0; ; from += _matchMessagesPageSize) {
      final rows = await _client
          .from('messages')
          .select('id, match_id, sender_id, content, created_at, read_at')
          .inFilter('match_id', matchIds)
          .order('created_at', ascending: false)
          .order('id', ascending: false)
          .range(from, from + _matchMessagesPageSize - 1);
      for (final row in rows) {
        final message = ChatMessage.fromJson(row);
        final currentLast = lastByMatch[message.matchId];
        if (currentLast == null ||
            compareChatMessages(currentLast, message) < 0) {
          lastByMatch[message.matchId] = message;
        }
        if (!message.isMine(uid) && !message.isRead) {
          unreadByMatch[message.matchId] =
              (unreadByMatch[message.matchId] ?? 0) + 1;
        }
      }
      if (rows.length < _matchMessagesPageSize) {
        break;
      }
    }
    return (lastByMatch: lastByMatch, unreadByMatch: unreadByMatch);
  }

  @override
  Stream<List<MatchThreadSummary>> watchMatches() {
    late final StreamController<List<MatchThreadSummary>> controller;
    RealtimeChannel? channel;
    StreamSubscription<ChatMessage>? localSentSub;
    Timer? debounceTimer;
    var cancelled = false;
    var refreshing = false;
    var pendingRefresh = false;
    var hasSubscribedOnce = false;

    Future<void> refresh() async {
      if (cancelled || controller.isClosed) {
        return;
      }
      if (refreshing) {
        pendingRefresh = true;
        return;
      }
      refreshing = true;
      try {
        final threads = await fetchMatches();
        if (!cancelled && !controller.isClosed) {
          controller.add(threads);
        }
      } on Object catch (error, stackTrace) {
        if (!cancelled && !controller.isClosed) {
          controller.addError(error, stackTrace);
        }
      } finally {
        refreshing = false;
        if (pendingRefresh && !cancelled && !controller.isClosed) {
          pendingRefresh = false;
          unawaited(refresh());
        }
      }
    }

    void scheduleRefresh() {
      if (cancelled || controller.isClosed) {
        return;
      }
      debounceTimer?.cancel();
      debounceTimer = Timer(realtimeDebounce, () => unawaited(refresh()));
    }

    controller = StreamController<List<MatchThreadSummary>>(
      onListen: () {
        final String uid;
        try {
          uid = _requireUserId();
        } on Object catch (error, stackTrace) {
          controller.addError(error, stackTrace);
          unawaited(controller.close());
          return;
        }
        unawaited(refresh());
        localSentSub = _localSentMessages.stream.listen(
          (_) => scheduleRefresh(),
        );
        channel = _client
            .channel('matches-feed-$uid-${++_channelSeq}')
            .onPostgresChanges(
              event: PostgresChangeEvent.all,
              schema: 'public',
              table: 'matches',
              callback: (_) => scheduleRefresh(),
            )
            .onPostgresChanges(
              event: PostgresChangeEvent.all,
              schema: 'public',
              table: 'messages',
              callback: (_) => scheduleRefresh(),
            )
            .subscribe((status, [error]) {
              if (cancelled || controller.isClosed) {
                return;
              }
              if (status == RealtimeSubscribeStatus.subscribed) {
                if (hasSubscribedOnce) {
                  unawaited(refresh());
                }
                hasSubscribedOnce = true;
              } else if (status == RealtimeSubscribeStatus.channelError ||
                  status == RealtimeSubscribeStatus.timedOut) {
                controller.addError(
                  ChatRepositoryException(
                    'Conexión en directo interrumpida.',
                    cause: error,
                  ),
                );
              }
            });
      },
      onCancel: () async {
        cancelled = true;
        debounceTimer?.cancel();
        await localSentSub?.cancel();
        final activeChannel = channel;
        channel = null;
        if (activeChannel != null) {
          await _client.removeChannel(activeChannel);
        }
        if (!controller.isClosed) {
          await controller.close();
        }
      },
    );
    return controller.stream;
  }

  @override
  Stream<List<ChatMessage>> watchMessages(String matchId) {
    late final StreamController<List<ChatMessage>> controller;
    RealtimeChannel? channel;
    StreamSubscription<ChatMessage>? localSentSub;
    var cancelled = false;
    var hasSubscribedOnce = false;
    final messagesById = <String, ChatMessage>{};
    final deletedIds = <String>{};

    void emitCurrent() {
      if (!cancelled && !controller.isClosed) {
        controller.add(sortChatMessages(messagesById.values));
      }
    }

    Future<void> loadInitial() async {
      try {
        // Orden descendente + limit para traer siempre los mensajes más
        // recientes sin verse cortado por el tope de 1000 filas de PostgREST.
        final rows = await _guard(
          'No se pudieron cargar los mensajes del chat.',
          () => _client
              .from('messages')
              .select('id, match_id, sender_id, content, created_at, read_at')
              .eq('match_id', matchId)
              .order('created_at', ascending: false)
              .order('id', ascending: false)
              .limit(messagesPageLimit),
        );
        if (cancelled || controller.isClosed) {
          return;
        }
        for (final row in rows) {
          final message = ChatMessage.fromJson(row);
          if (!deletedIds.contains(message.id)) {
            messagesById[message.id] = message;
          }
        }
        emitCurrent();
      } on Object catch (error, stackTrace) {
        if (!cancelled && !controller.isClosed) {
          controller.addError(error, stackTrace);
        }
      }
    }

    controller = StreamController<List<ChatMessage>>(
      onListen: () {
        try {
          _requireUserId();
        } on Object catch (error, stackTrace) {
          controller.addError(error, stackTrace);
          unawaited(controller.close());
          return;
        }

        localSentSub = _localSentMessages.stream
            .where((message) => message.matchId == matchId)
            .listen((message) {
              deletedIds.remove(message.id);
              messagesById[message.id] = message;
              emitCurrent();
            });

        final messageFilter = PostgresChangeFilter(
          type: PostgresChangeFilterType.eq,
          column: 'match_id',
          value: matchId,
        );

        channel = _client
            .channel('chat-messages-$matchId-${++_channelSeq}')
            .onPostgresChanges(
              event: PostgresChangeEvent.insert,
              schema: 'public',
              table: 'messages',
              filter: messageFilter,
              callback: (payload) {
                if (payload.newRecord.isEmpty) {
                  return;
                }
                final message = ChatMessage.fromJson(payload.newRecord);
                deletedIds.remove(message.id);
                messagesById[message.id] = message;
                emitCurrent();
              },
            )
            .onPostgresChanges(
              event: PostgresChangeEvent.update,
              schema: 'public',
              table: 'messages',
              filter: messageFilter,
              callback: (payload) {
                if (payload.newRecord.isEmpty) {
                  return;
                }
                final message = ChatMessage.fromJson(payload.newRecord);
                messagesById[message.id] = message;
                emitCurrent();
              },
            )
            // Supabase Realtime no admite `filter` en eventos DELETE; filtramos
            // en cliente por `oldRecord['id']`.
            .onPostgresChanges(
              event: PostgresChangeEvent.delete,
              schema: 'public',
              table: 'messages',
              callback: (payload) {
                final deletedId = payload.oldRecord['id']?.toString();
                if (deletedId == null || deletedId.isEmpty) {
                  return;
                }
                deletedIds.add(deletedId);
                if (messagesById.remove(deletedId) != null) {
                  emitCurrent();
                }
              },
            )
            .onPostgresChanges(
              event: PostgresChangeEvent.delete,
              schema: 'public',
              table: 'matches',
              callback: (payload) {
                final deletedMatchId = payload.oldRecord['id']?.toString();
                if (deletedMatchId != matchId) {
                  return;
                }
                messagesById.clear();
                if (!cancelled && !controller.isClosed) {
                  controller.addError(
                    const ChatRepositoryException(
                      'Este match ya no está disponible.',
                    ),
                  );
                }
              },
            )
            .subscribe((status, [error]) {
              if (cancelled || controller.isClosed) {
                return;
              }
              if (status == RealtimeSubscribeStatus.subscribed) {
                if (hasSubscribedOnce) {
                  unawaited(loadInitial());
                }
                hasSubscribedOnce = true;
              } else if (status == RealtimeSubscribeStatus.channelError ||
                  status == RealtimeSubscribeStatus.timedOut) {
                controller.addError(
                  ChatRepositoryException(
                    'Conexión en directo interrumpida.',
                    cause: error,
                  ),
                );
              }
            });

        unawaited(loadInitial());
      },
      onCancel: () async {
        cancelled = true;
        await localSentSub?.cancel();
        final activeChannel = channel;
        channel = null;
        if (activeChannel != null) {
          await _client.removeChannel(activeChannel);
        }
        if (!controller.isClosed) {
          await controller.close();
        }
      },
    );
    return controller.stream;
  }

  @override
  Future<ChatMessage> sendMessage({
    required String matchId,
    required String content,
  }) async {
    final uid = _requireUserId();
    final normalized = ChatMessageValidator.normalizeAndValidate(content);
    return _guard('No se pudo enviar el mensaje. Inténtalo de nuevo.', () async {
      final row = await _client
          .from('messages')
          .insert({
            'match_id': matchId,
            'sender_id': uid,
            'content': normalized,
          })
          .select('id, match_id, sender_id, content, created_at, read_at')
          .single();
      final message = ChatMessage.fromJson(row);
      if (!_disposed && !_localSentMessages.isClosed) {
        _localSentMessages.add(message);
      }
      return message;
    });
  }

  @override
  Future<int> markMessagesRead(String matchId) async {
    _requireUserId();
    return _guard('No se pudieron marcar los mensajes como leídos.', () async {
      final result = await _client.rpc<Object?>(
        'mark_messages_read',
        params: {'p_match_id': matchId},
      );
      if (result is num) {
        return result.toInt();
      }
      if (result is String) {
        return int.tryParse(result) ?? 0;
      }
      return 0;
    });
  }

  @override
  Future<void> unmatch(String matchId) async {
    _requireUserId();
    return _guard('No se pudo deshacer el match. Inténtalo de nuevo.', () async {
      await _client.from('matches').delete().eq('id', matchId);
    });
  }

  void dispose() {
    if (_disposed) {
      return;
    }
    _disposed = true;
    if (!_localSentMessages.isClosed) {
      unawaited(_localSentMessages.close());
    }
  }
}

class _LocalUserChatState {
  _LocalUserChatState({required this.matches, required this.messagesByMatch});

  final Map<String, _LocalMatchRecord> matches;
  final Map<String, List<ChatMessage>> messagesByMatch;
}

typedef _PrecomputedAffinity = ({
  int compatibilityPercent,
  List<AffinityTag> highlights,
  List<String> icebreakers,
});

class _LocalMatchRecord {
  const _LocalMatchRecord({
    required this.matchId,
    required this.createdAt,
    required this.otherProfile,
    required this.otherFandoms,
    this.precomputedAffinity,
  });

  factory _LocalMatchRecord.fromLocalCandidate({
    required String matchId,
    required LocalCandidate candidate,
    required DateTime createdAt,
    required List<FandomCatalogItem> catalog,
  }) {
    return _LocalMatchRecord(
      matchId: matchId,
      createdAt: createdAt,
      otherProfile: _profileSummaryFromSheet(
        id: candidate.id,
        sheet: candidate.sheet,
        catalog: catalog,
        isDemo: candidate.isDemo,
      ),
      otherFandoms: candidate.sheet.orderedFandoms,
    );
  }

  final String matchId;
  final DateTime createdAt;
  final CharacterProfileSummary otherProfile;
  final List<SelectedFandomConfig> otherFandoms;
  final _PrecomputedAffinity? precomputedAffinity;
}

/// Repositorio activo de chat. En modo Supabase lee `auth.currentUser` en cada
/// llamada, así que no necesita reconstruirse al cambiar de usuario.
final chatRepositoryProvider = Provider<ChatRepository>((ref) {
  final client = ref.watch(supabaseClientProvider);
  if (client == null) {
    final repository = LocalChatRepository(
      userIdResolver: () => ref.read(currentAuthUserProvider)?.id,
      currentSheetResolver: () =>
          ref.read(profileRepositoryProvider).fetchCurrentSheet(),
    );
    ref.onDispose(repository.dispose);
    return repository;
  }
  final repository = SupabaseChatRepository(
    client,
    ref.watch(fandomCatalogRepositoryProvider),
  );
  ref.onDispose(repository.dispose);
  return repository;
});

/// Stream reactivo de hilos de match del usuario autenticado.
/// Recalcula afinidades y rompehielos si cambia la ficha propia o el catálogo.
final matchesStreamProvider = StreamProvider<List<MatchThreadSummary>>((ref) {
  final userId = ref.watch(currentAuthUserProvider.select((user) => user?.id));
  final repository = ref.watch(chatRepositoryProvider);
  if (userId == null) {
    return Stream.value(const []);
  }
  ref.listen(currentCharacterSheetProvider, (previous, next) {
    if (previous == null || !next.hasValue || next.hasError) {
      return;
    }
    if (previous.hasValue && !identical(previous.value, next.value)) {
      ref.invalidateSelf();
    }
  });
  ref.listen(fandomCatalogProvider, (previous, next) {
    if (previous == null || !next.hasValue || next.hasError) {
      return;
    }
    if (previous.hasError ||
        (previous.hasValue && !identical(previous.value, next.value))) {
      ref.invalidateSelf();
    }
  });
  return repository.watchMatches();
});

/// Stream reactivo de mensajes para un `matchId` concreto.
final chatMessagesStreamProvider = StreamProvider.autoDispose
    .family<List<ChatMessage>, String>((ref, matchId) {
      final userId = ref.watch(
        currentAuthUserProvider.select((user) => user?.id),
      );
      final repository = ref.watch(chatRepositoryProvider);
      if (userId == null) {
        return Stream.value(const []);
      }
      return repository.watchMessages(matchId);
    });

/// Metadatos de un hilo concreto (derivados del stream con fallback puntual).
final matchThreadByIdProvider = FutureProvider.autoDispose
    .family<MatchThreadSummary?, String>((ref, matchId) async {
      final userId = ref.watch(
        currentAuthUserProvider.select((user) => user?.id),
      );
      if (userId == null) {
        return null;
      }
      final matches = await ref.watch(matchesStreamProvider.future);
      for (final match in matches) {
        if (match.matchId == matchId) {
          return match;
        }
      }
      return ref.watch(chatRepositoryProvider).fetchMatchById(matchId);
    });
