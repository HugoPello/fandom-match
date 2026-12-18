import 'package:fandom_match/features/chat/domain/chat_models.dart';
import 'package:fandom_match/features/chat/domain/chat_repository_exception.dart';
import 'package:fandom_match/features/discovery/domain/affinity_tag.dart';
import 'package:fandom_match/features/profile/domain/fandom_summary.dart';
import 'package:fandom_match/features/profile/domain/intent_mode.dart';
import 'package:flutter_test/flutter_test.dart';

CharacterProfileSummary _profile(String id, String name) =>
    CharacterProfileSummary(
      id: id,
      displayName: name,
      age: 26,
      city: 'Madrid',
      bio: 'Bio de $name',
      intentMode: IntentMode.both,
      fandoms: const [],
    );

void main() {
  group('ChatMessageValidator', () {
    test('rechaza mensajes vacíos o solo espacios', () {
      for (final raw in ['', '   ', '\n\t  \r\n']) {
        expect(
          () => ChatMessageValidator.normalizeAndValidate(raw),
          throwsA(isA<ChatRepositoryException>()),
        );
      }
    });

    test('recorta espacios en los extremos y acepta contenido válido', () {
      expect(
        ChatMessageValidator.normalizeAndValidate('  ¡Hola rebelde! \n '),
        '¡Hola rebelde!',
      );
    });

    test('acepta exactamente 2000 caracteres tras recortar', () {
      final exact = 'a' * ChatMessageValidator.maxLength;
      expect(
        ChatMessageValidator.normalizeAndValidate('  $exact  '),
        hasLength(ChatMessageValidator.maxLength),
      );
    });

    test('cuenta code points Unicode (emojis) como char_length en SQL', () {
      final emojisOk = '🔥' * 1500; // 3000 code units UTF-16, 1500 code points.
      expect(
        ChatMessageValidator.normalizeAndValidate(emojisOk).runes.length,
        1500,
      );

      final emojisTooLong = '🔥' * (ChatMessageValidator.maxLength + 1);
      expect(
        () => ChatMessageValidator.normalizeAndValidate(emojisTooLong),
        throwsA(isA<ChatRepositoryException>()),
      );
    });

    test('rechaza mensajes de 2001 caracteres', () {
      final tooLong = 'a' * (ChatMessageValidator.maxLength + 1);
      expect(
        () => ChatMessageValidator.normalizeAndValidate(tooLong),
        throwsA(isA<ChatRepositoryException>()),
      );
    });
  });

  group('ChatMessage', () {
    final t1 = DateTime.utc(2026, 5, 1, 12, 0);
    final t2 = DateTime.utc(2026, 5, 1, 12, 5);

    test('isMine e isRead reflejan remitente y marca de lectura', () {
      final unreadMine = ChatMessage(
        id: 'm1',
        matchId: 'match-1',
        senderId: 'user-a',
        content: 'Hola',
        createdAt: t1,
      );
      expect(unreadMine.isMine('user-a'), isTrue);
      expect(unreadMine.isMine('USER-A'), isTrue);
      expect(unreadMine.isMine('user-b'), isFalse);
      expect(unreadMine.isRead, isFalse);

      final read = unreadMine.copyWith(readAt: t2);
      expect(read.isRead, isTrue);
      expect(read.readAt, t2);
      expect(read.copyWith(clearReadAt: true).isRead, isFalse);
    });

    test('fromJson, == y hashCode son consistentes', () {
      final parsed = ChatMessage.fromJson({
        'id': 'm1',
        'match_id': 'match-1',
        'sender_id': 'user-a',
        'content': 'Hola',
        'created_at': '2026-05-01T12:00:00.000Z',
        'read_at': '2026-05-01T12:05:00.000Z',
      });
      final manual = ChatMessage(
        id: 'm1',
        matchId: 'match-1',
        senderId: 'user-a',
        content: 'Hola',
        createdAt: t1,
        readAt: t2,
      );

      expect(parsed, equals(manual));
      expect(parsed.hashCode, equals(manual.hashCode));
    });

    test('sortChatMessages ordena cronológicamente con desempate por id', () {
      final mLater = ChatMessage(
        id: 'm-1',
        matchId: 'match-1',
        senderId: 'u1',
        content: 'Segundo',
        createdAt: t2,
      );
      final mSameB = ChatMessage(
        id: 'm-b',
        matchId: 'match-1',
        senderId: 'u1',
        content: 'Primero B',
        createdAt: t1,
      );
      final mSameA = ChatMessage(
        id: 'm-a',
        matchId: 'match-1',
        senderId: 'u1',
        content: 'Primero A',
        createdAt: t1,
      );

      final sorted = sortChatMessages([mLater, mSameB, mSameA]);
      expect(sorted.map((m) => m.id), ['m-a', 'm-b', 'm-1']);
    });
  });

  group('MatchThreadSummary', () {
    final t1 = DateTime.utc(2026, 5, 1, 10, 0);
    final t2 = DateTime.utc(2026, 5, 1, 11, 0);
    final t3 = DateTime.utc(2026, 5, 1, 12, 0);

    test('lastActivityAt y hasMessages reflejan si hay mensajes', () {
      final withoutMessages = MatchThreadSummary(
        matchId: 'm-1',
        createdAt: t1,
        otherProfile: _profile('u1', 'Luna'),
        compatibilityPercent: 85,
        highlights: const [
          AffinityTag(
            label: 'Ambos Rebeldes',
            type: AffinityTagType.affinity,
            emoji: '✨',
          ),
        ],
        icebreakers: const ['¿Star Wars?'],
      );
      expect(withoutMessages.hasMessages, isFalse);
      expect(withoutMessages.lastActivityAt, t1);

      final msg = ChatMessage(
        id: 'msg-1',
        matchId: 'm-1',
        senderId: 'u1',
        content: 'Hola',
        createdAt: t3,
      );
      final withMessage = withoutMessages.copyWith(
        lastMessage: msg,
        unreadCount: 1,
      );
      expect(withMessage.hasMessages, isTrue);
      expect(withMessage.lastActivityAt, t3);
      expect(
        withMessage.copyWith(clearLastMessage: true).hasMessages,
        isFalse,
      );
    });

    test(
      'sortMatchThreads ordena por actividad reciente y desempata por matchId',
      () {
        final olderMatchWithNewMessage = MatchThreadSummary(
          matchId: 'match-c',
          createdAt: t1,
          otherProfile: _profile('u1', 'Luna'),
          compatibilityPercent: 90,
          highlights: const [],
          icebreakers: const [],
          lastMessage: ChatMessage(
            id: 'msg-1',
            matchId: 'match-c',
            senderId: 'u1',
            content: 'Reciente',
            createdAt: t3,
          ),
        );
        final tieB = MatchThreadSummary(
          matchId: 'match-b',
          createdAt: t2,
          otherProfile: _profile('u2', 'Kael'),
          compatibilityPercent: 80,
          highlights: const [],
          icebreakers: const [],
        );
        final tieA = MatchThreadSummary(
          matchId: 'match-a',
          createdAt: t2,
          otherProfile: _profile('u3', 'Valeria'),
          compatibilityPercent: 75,
          highlights: const [],
          icebreakers: const [],
        );

        final sorted = sortMatchThreads([tieB, tieA, olderMatchWithNewMessage]);
        expect(sorted.map((t) => t.matchId), ['match-c', 'match-a', 'match-b']);
      },
    );

    test(
      '== y hashCode comparan por valor incluyendo perfil y highlights',
      () {
        MatchThreadSummary build() => MatchThreadSummary(
          matchId: 'm-1',
          createdAt: t1,
          otherProfile: _profile('u1', 'Luna'),
          compatibilityPercent: 88,
          highlights: const [
            AffinityTag(
              label: 'Ambos Rebeldes',
              type: AffinityTagType.affinity,
              emoji: '✨',
            ),
          ],
          icebreakers: const ['Pregunta 1'],
        );

        final a = build();
        final b = build();
        expect(a, equals(b));
        expect(a.hashCode, equals(b.hashCode));
      },
    );
  });
}
