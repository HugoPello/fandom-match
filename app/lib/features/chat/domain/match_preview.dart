import 'package:flutter/foundation.dart';

/// Resumen inmutable de un match para la lista de conversaciones.
@immutable
class MatchPreview {
  const MatchPreview({
    required this.matchId,
    required this.otherUserName,
    required this.sharedTag,
    required this.lastMessage,
    required this.timeLabel,
    this.isDuel = false,
  });

  final String matchId;
  final String otherUserName;
  final String sharedTag;
  final String lastMessage;
  final String timeLabel;
  final bool isDuel;
}

/// Mensaje inmutable de ejemplo para el esqueleto del chat 1:1.
@immutable
class ChatMessageItem {
  const ChatMessageItem({
    required this.id,
    required this.senderName,
    required this.isMe,
    required this.content,
    required this.timeLabel,
  });

  final String id;
  final String senderName;
  final bool isMe;
  final String content;
  final String timeLabel;
}
