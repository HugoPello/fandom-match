import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/match_preview.dart';

/// Contrato de matches y mensajes (se conectará a Supabase Realtime en Fase 4).
abstract interface class ChatRepository {
  List<MatchPreview> getSampleMatches();
  List<ChatMessageItem> getSampleMessages(String matchId);
  List<String> getSampleIcebreakers(String matchId);
}

/// Implementación local de ejemplo para navegar a `/chat/demo-match` en Fase 1.
class LocalChatRepository implements ChatRepository {
  @override
  List<MatchPreview> getSampleMatches() {
    return const [
      MatchPreview(
        matchId: 'demo-match',
        otherUserName: 'Luna',
        sharedTag: 'Duelo: Gryffindor vs. Slytherin',
        lastMessage: '¿Listo para defender a la Alianza Rebelde?',
        timeLabel: 'Ahora',
        isDuel: true,
      ),
      MatchPreview(
        matchId: 'demo-match-2',
        otherUserName: 'Kael',
        sharedTag: 'Dúo Co-op en PC',
        lastMessage: '¿Qué juego co-op tienes pendiente este finde?',
        timeLabel: 'Hace 2 h',
      ),
    ];
  }

  @override
  List<ChatMessageItem> getSampleMessages(String matchId) {
    return const [
      ChatMessageItem(
        id: 'm1',
        senderName: 'Luna',
        isMe: false,
        content: '¡Match! Un Gryffindor y una Slytherin… esto promete debate.',
        timeLabel: '19:40',
      ),
      ChatMessageItem(
        id: 'm2',
        senderName: 'Tú',
        isMe: true,
        content: 'Al menos coincidimos en apoyar a la Alianza Rebelde.',
        timeLabel: '19:42',
      ),
    ];
  }

  @override
  List<String> getSampleIcebreakers(String matchId) {
    return const [
      '¿Qué película de Star Wars volverías a ver hoy?',
      '¿Qué poción prepararías para ganar la Copa de las Casas?',
      '¿Cuál fue tu personaje favorito de D&D?',
    ];
  }
}

final chatRepositoryProvider = Provider<ChatRepository>((ref) {
  return LocalChatRepository();
});

final sampleMatchesProvider = Provider<List<MatchPreview>>((ref) {
  return ref.watch(chatRepositoryProvider).getSampleMatches();
});
