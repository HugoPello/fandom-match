import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/data/auth_repository.dart';
import '../../discovery/domain/affinity_tag.dart';
import '../../profile/data/fandom_catalog_repository.dart';
import '../../profile/data/profile_repository.dart';
import '../../profile/domain/fandom_summary.dart';
import '../data/chat_repository.dart';

/// Longitud máxima de un mensaje (mismo límite que `messages.content` en SQL).
const int kMaxChatMessageLength = ChatMessageValidator.maxLength;

/// Mensaje inmutable tal y como lo consume la UI del chat 1:1.
@immutable
class ChatMessageView {
  const ChatMessageView({
    required this.id,
    required this.matchId,
    required this.senderId,
    required this.isMine,
    required this.content,
    required this.createdAt,
    this.readAt,
  });

  factory ChatMessageView.fromDomain(
    ChatMessage message, {
    required String viewerId,
  }) {
    return ChatMessageView(
      id: message.id,
      matchId: message.matchId,
      senderId: message.senderId,
      isMine: message.isMine(viewerId),
      content: message.content,
      createdAt: message.createdAt,
      readAt: message.readAt,
    );
  }

  final String id;
  final String matchId;
  final String senderId;
  final bool isMine;
  final String content;
  final DateTime createdAt;
  final DateTime? readAt;

  bool get isRead => readAt != null;
}

/// Conversación inmutable tal y como la consume la lista de matches.
@immutable
class MatchThreadView {
  const MatchThreadView({
    required this.matchId,
    required this.createdAt,
    required this.otherProfile,
    required this.compatibilityPercent,
    required this.highlights,
    required this.icebreakers,
    this.lastMessage,
    this.unreadCount = 0,
  });

  factory MatchThreadView.fromDomain(
    MatchThreadSummary summary, {
    required String viewerId,
  }) {
    return MatchThreadView(
      matchId: summary.matchId,
      createdAt: summary.createdAt,
      otherProfile: summary.otherProfile,
      compatibilityPercent: summary.compatibilityPercent,
      highlights: summary.highlights,
      icebreakers: summary.icebreakers,
      lastMessage: summary.lastMessage == null
          ? null
          : ChatMessageView.fromDomain(
              summary.lastMessage!,
              viewerId: viewerId,
            ),
      unreadCount: summary.unreadCount,
    );
  }

  final String matchId;
  final DateTime createdAt;
  final CharacterProfileSummary otherProfile;
  final int compatibilityPercent;
  final List<AffinityTag> highlights;
  final List<String> icebreakers;
  final ChatMessageView? lastMessage;
  final int unreadCount;

  DateTime get lastActivityAt => lastMessage?.createdAt ?? createdAt;

  /// Nombre visible del otro usuario, con fallback si su ficha está vacía.
  String get otherDisplayName => otherProfile.displayName.trim().isEmpty
      ? 'Sin nombre'
      : otherProfile.displayName;
}

/// Adaptador sustituible que conecta la UI del chat con la capa de datos.
///
/// Los streams emiten el estado actual al suscribirse y una lista completa en
/// cada cambio.
abstract interface class ChatGateway {
  Stream<List<MatchThreadView>> watchMatches();

  Stream<List<ChatMessageView>> watchMessages(String matchId);

  Future<void> sendMessage({required String matchId, required String content});

  /// Marca como leídos los mensajes recibidos (no los propios) del match.
  Future<void> markMessagesRead(String matchId);

  Future<void> unmatch(String matchId);
}

/// Gateway real conectado a [ChatRepository] (Supabase Realtime o local).
class RepositoryChatGateway implements ChatGateway {
  const RepositoryChatGateway({
    required this.repository,
    required this.viewerId,
  });

  final ChatRepository repository;
  final String viewerId;

  @override
  Stream<List<MatchThreadView>> watchMatches() => repository
      .watchMatches()
      .map(
        (threads) => List<MatchThreadView>.unmodifiable([
          for (final thread in threads)
            MatchThreadView.fromDomain(thread, viewerId: viewerId),
        ]),
      );

  @override
  Stream<List<ChatMessageView>> watchMessages(String matchId) => repository
      .watchMessages(matchId)
      .map(
        (messages) => List<ChatMessageView>.unmodifiable([
          for (final message in messages)
            ChatMessageView.fromDomain(message, viewerId: viewerId),
        ]),
      );

  @override
  Future<void> sendMessage({
    required String matchId,
    required String content,
  }) async {
    await repository.sendMessage(matchId: matchId, content: content);
  }

  @override
  Future<void> markMessagesRead(String matchId) async {
    await repository.markMessagesRead(matchId);
  }

  @override
  Future<void> unmatch(String matchId) => repository.unmatch(matchId);
}

/// Gateway inactivo cuando no hay sesión iniciada: evita abrir canales o
/// emitir datos demo en segundo plano tras cerrar sesión.
class _SignedOutChatGateway implements ChatGateway {
  const _SignedOutChatGateway();

  @override
  Stream<List<MatchThreadView>> watchMatches() => Stream.value(const []);

  @override
  Stream<List<ChatMessageView>> watchMessages(String matchId) =>
      Stream.value(const []);

  @override
  Future<void> sendMessage({
    required String matchId,
    required String content,
  }) async {
    throw const ChatRepositoryException(
      'Tu sesión ha caducado. Inicia sesión de nuevo.',
    );
  }

  @override
  Future<void> markMessagesRead(String matchId) async {}

  @override
  Future<void> unmatch(String matchId) async {
    throw const ChatRepositoryException(
      'Tu sesión ha caducado. Inicia sesión de nuevo.',
    );
  }
}

/// Gateway activo del chat, aislado por usuario autenticado.
final chatGatewayProvider = Provider<ChatGateway>((ref) {
  final userId = ref.watch(currentAuthUserProvider.select((user) => user?.id));
  if (userId == null) {
    return const _SignedOutChatGateway();
  }
  return RepositoryChatGateway(
    repository: ref.watch(chatRepositoryProvider),
    viewerId: userId,
  );
});

/// Matches del usuario ordenados por actividad reciente descendente.
final matchesListProvider = StreamProvider<List<MatchThreadView>>((ref) {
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
  return ref.watch(chatGatewayProvider).watchMatches().map((threads) {
    final sorted = [...threads];
    mergeSort(
      sorted,
      compare: (a, b) => b.lastActivityAt.compareTo(a.lastActivityAt),
    );
    return List.unmodifiable(sorted);
  });
}, retry: (retryCount, error) => null);

/// Mensajes de un match en orden cronológico ascendente.
///
/// `autoDispose` libera el canal en directo al cerrar la conversación.
final chatMessagesProvider = StreamProvider.autoDispose
    .family<List<ChatMessageView>, String>(
      (ref, matchId) =>
          ref.watch(chatGatewayProvider).watchMessages(matchId).map((messages) {
            final sorted = [...messages];
            mergeSort(
              sorted,
              compare: (a, b) => a.createdAt.compareTo(b.createdAt),
            );
            return List.unmodifiable(sorted);
          }),
      retry: (retryCount, error) => null,
    );

/// Match concreto derivado de [matchesListProvider] (`null` si no existe).
final matchThreadViewProvider = Provider.autoDispose
    .family<AsyncValue<MatchThreadView?>, String>((ref, matchId) {
      return ref
          .watch(matchesListProvider)
          .whenData(
            (threads) =>
                threads.where((item) => item.matchId == matchId).firstOrNull,
          );
    });
