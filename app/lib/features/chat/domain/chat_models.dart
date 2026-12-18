import 'package:flutter/foundation.dart';

import '../../discovery/domain/affinity_tag.dart';
import '../../profile/domain/fandom_summary.dart';
import 'chat_repository_exception.dart';

/// Mensaje inmutable de un chat 1:1 (alineado con `public.messages`).
@immutable
class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.matchId,
    required this.senderId,
    required this.content,
    required this.createdAt,
    this.readAt,
  });

  /// Parsea una fila de `public.messages` o payload Realtime.
  factory ChatMessage.fromJson(Map<String, dynamic> json) {
    return ChatMessage(
      id: (json['id'] ?? '').toString(),
      matchId: (json['match_id'] ?? '').toString(),
      senderId: (json['sender_id'] ?? '').toString(),
      content: (json['content'] ?? '').toString(),
      createdAt:
          _parseDateTime(json['created_at']) ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      readAt: _parseDateTime(json['read_at']),
    );
  }

  final String id;
  final String matchId;
  final String senderId;
  final String content;
  final DateTime createdAt;
  final DateTime? readAt;

  /// `true` si el receptor ya marcó el mensaje como leído.
  bool get isRead => readAt != null;

  /// `true` si el mensaje fue enviado por [currentUserId].
  bool isMine(String currentUserId) =>
      senderId.toLowerCase() == currentUserId.toLowerCase();

  ChatMessage copyWith({
    String? id,
    String? matchId,
    String? senderId,
    String? content,
    DateTime? createdAt,
    DateTime? readAt,
    bool clearReadAt = false,
  }) {
    return ChatMessage(
      id: id ?? this.id,
      matchId: matchId ?? this.matchId,
      senderId: senderId ?? this.senderId,
      content: content ?? this.content,
      createdAt: createdAt ?? this.createdAt,
      readAt: clearReadAt ? null : (readAt ?? this.readAt),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ChatMessage &&
      other.id == id &&
      other.matchId == matchId &&
      other.senderId == senderId &&
      other.content == content &&
      other.createdAt == createdAt &&
      other.readAt == readAt;

  @override
  int get hashCode =>
      Object.hash(id, matchId, senderId, content, createdAt, readAt);
}

/// Resumen inmutable de un hilo de match para la lista de conversaciones y
/// cabecera del chat 1:1.
@immutable
class MatchThreadSummary {
  const MatchThreadSummary({
    required this.matchId,
    required this.createdAt,
    required this.otherProfile,
    required this.compatibilityPercent,
    required this.highlights,
    required this.icebreakers,
    this.lastMessage,
    this.unreadCount = 0,
  });

  final String matchId;
  final DateTime createdAt;
  final CharacterProfileSummary otherProfile;
  final int compatibilityPercent;
  final List<AffinityTag> highlights;
  final List<String> icebreakers;
  final ChatMessage? lastMessage;
  final int unreadCount;

  /// Marca temporal de la última actividad (último mensaje o creación del match).
  DateTime get lastActivityAt => lastMessage?.createdAt ?? createdAt;

  /// `true` si ya existe al menos un mensaje en el hilo.
  bool get hasMessages => lastMessage != null;

  MatchThreadSummary copyWith({
    String? matchId,
    DateTime? createdAt,
    CharacterProfileSummary? otherProfile,
    int? compatibilityPercent,
    List<AffinityTag>? highlights,
    List<String>? icebreakers,
    ChatMessage? lastMessage,
    bool clearLastMessage = false,
    int? unreadCount,
  }) {
    return MatchThreadSummary(
      matchId: matchId ?? this.matchId,
      createdAt: createdAt ?? this.createdAt,
      otherProfile: otherProfile ?? this.otherProfile,
      compatibilityPercent: compatibilityPercent ?? this.compatibilityPercent,
      highlights: highlights ?? this.highlights,
      icebreakers: icebreakers ?? this.icebreakers,
      lastMessage: clearLastMessage ? null : (lastMessage ?? this.lastMessage),
      unreadCount: unreadCount ?? this.unreadCount,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is MatchThreadSummary &&
      other.matchId == matchId &&
      other.createdAt == createdAt &&
      _sameProfile(other.otherProfile, otherProfile) &&
      other.compatibilityPercent == compatibilityPercent &&
      _sameHighlights(other.highlights, highlights) &&
      listEquals(other.icebreakers, icebreakers) &&
      other.lastMessage == lastMessage &&
      other.unreadCount == unreadCount;

  @override
  int get hashCode => Object.hash(
    matchId,
    createdAt,
    _profileHash(otherProfile),
    compatibilityPercent,
    Object.hashAll(
      highlights.map((tag) => Object.hash(tag.label, tag.type, tag.emoji)),
    ),
    Object.hashAll(icebreakers),
    lastMessage,
    unreadCount,
  );
}

/// Validación pura de mensajes, alineada con el CHECK SQL de `public.messages`:
/// `char_length(btrim(content)) > 0 and char_length(content) <= 2000`.
abstract final class ChatMessageValidator {
  static const int maxLength = 2000;

  /// Recorta espacios en los extremos y valida que no esté vacío ni supere
  /// [maxLength] caracteres Unicode (alineado con `char_length()` en Postgres).
  /// Lanza [ChatRepositoryException] si es inválido.
  static String normalizeAndValidate(String raw) {
    final normalized = raw.trim();
    if (normalized.isEmpty) {
      throw const ChatRepositoryException(
        'Escribe un mensaje antes de enviarlo.',
      );
    }
    if (normalized.runes.length > maxLength) {
      throw const ChatRepositoryException(
        'El mensaje no puede superar los $maxLength caracteres.',
      );
    }
    return normalized;
  }
}

/// Ordena hilos por actividad más reciente (`lastActivityAt` descendente),
/// con desempate estable por `matchId` ascendente.
int compareMatchThreads(MatchThreadSummary a, MatchThreadSummary b) {
  final byActivity = b.lastActivityAt.compareTo(a.lastActivityAt);
  if (byActivity != 0) {
    return byActivity;
  }
  return a.matchId.compareTo(b.matchId);
}

/// Ordena mensajes en orden cronológico (`createdAt` ascendente),
/// con desempate estable por `id` ascendente.
int compareChatMessages(ChatMessage a, ChatMessage b) {
  final byTime = a.createdAt.compareTo(b.createdAt);
  if (byTime != 0) {
    return byTime;
  }
  return a.id.compareTo(b.id);
}

/// Devuelve una nueva lista inmutable de hilos ordenada con [compareMatchThreads].
List<MatchThreadSummary> sortMatchThreads(
  Iterable<MatchThreadSummary> threads,
) {
  final sorted = threads.toList()..sort(compareMatchThreads);
  return List.unmodifiable(sorted);
}

/// Devuelve una nueva lista inmutable de mensajes ordenada con [compareChatMessages].
List<ChatMessage> sortChatMessages(Iterable<ChatMessage> messages) {
  final sorted = messages.toList()..sort(compareChatMessages);
  return List.unmodifiable(sorted);
}

DateTime? _parseDateTime(Object? raw) {
  if (raw == null) {
    return null;
  }
  if (raw is DateTime) {
    return raw;
  }
  final text = raw.toString().trim();
  if (text.isEmpty) {
    return null;
  }
  return DateTime.tryParse(text);
}

bool _sameProfile(CharacterProfileSummary a, CharacterProfileSummary b) {
  if (identical(a, b)) {
    return true;
  }
  if (a.id != b.id ||
      a.displayName != b.displayName ||
      a.age != b.age ||
      a.city != b.city ||
      a.bio != b.bio ||
      a.intentMode != b.intentMode ||
      a.avatarUrl != b.avatarUrl ||
      a.onboardingCompleted != b.onboardingCompleted ||
      a.isDemo != b.isDemo ||
      a.fandoms.length != b.fandoms.length) {
    return false;
  }
  for (var i = 0; i < a.fandoms.length; i++) {
    final fa = a.fandoms[i];
    final fb = b.fandoms[i];
    if (fa.id != fb.id ||
        fa.slug != fb.slug ||
        fa.name != fb.name ||
        fa.emoji != fb.emoji ||
        fa.accentColorValue != fb.accentColorValue ||
        !mapEquals(fa.attributes, fb.attributes)) {
      return false;
    }
  }
  return true;
}

int _profileHash(CharacterProfileSummary p) => Object.hash(
  p.id,
  p.displayName,
  p.age,
  p.city,
  p.bio,
  p.intentMode,
  p.avatarUrl,
  p.onboardingCompleted,
  p.isDemo,
  Object.hashAll(
    p.fandoms.map(
      (f) => Object.hash(
        f.id,
        f.slug,
        f.name,
        f.emoji,
        f.accentColorValue,
        Object.hashAllUnordered(
          f.attributes.entries.map((e) => Object.hash(e.key, e.value)),
        ),
      ),
    ),
  ),
);

bool _sameHighlights(List<AffinityTag> a, List<AffinityTag> b) {
  if (identical(a, b)) {
    return true;
  }
  if (a.length != b.length) {
    return false;
  }
  for (var i = 0; i < a.length; i++) {
    if (a[i].label != b[i].label ||
        a[i].type != b[i].type ||
        a[i].emoji != b[i].emoji) {
      return false;
    }
  }
  return true;
}
