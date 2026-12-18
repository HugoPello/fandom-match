import 'package:fandom_match/features/chat/data/chat_repository.dart';
import 'package:fandom_match/features/discovery/domain/affinity_tag.dart';
import 'package:fandom_match/features/profile/domain/intent_mode.dart';
import 'package:flutter_test/flutter_test.dart';

CandidateProfile _candidate(String id, String name) => CandidateProfile(
  id: id,
  displayName: name,
  age: 28,
  city: 'Sevilla',
  bio: 'Fan de Star Wars',
  intentMode: IntentMode.dating,
  compatibilityPercent: 91,
  fandoms: const [],
  highlights: const [
    AffinityTag(
      label: 'Duelo: Rebeldes vs. Imperio',
      type: AffinityTagType.duel,
      emoji: '⚔️',
    ),
  ],
  icebreakers: const ['¿Sable rojo o verde?'],
);

void main() {
  group('LocalChatRepository', () {
    late DateTime now;
    late String currentUserId;
    late LocalChatRepository repository;

    setUp(() {
      now = DateTime.utc(2026, 6, 1, 20, 0);
      currentUserId = 'user-alpha';
      repository = LocalChatRepository(
        userIdResolver: () => currentUserId,
        clock: () => now,
      );
    });

    tearDown(() {
      repository.dispose();
    });

    test(
      'inicializa 2 matches demo con afinidad real y 1 no leído en Luna',
      () async {
        final matches = await repository.fetchMatches();

        expect(matches.map((m) => m.matchId), [
          LocalChatRepository.demoMatchLunaId,
          LocalChatRepository.demoMatchKaelId,
        ]);
        final luna = matches.first;
        expect(luna.otherProfile.displayName, 'Luna');
        expect(luna.compatibilityPercent, inInclusiveRange(40, 99));
        expect(luna.highlights, isNotEmpty);
        expect(luna.icebreakers, isNotEmpty);
        expect(luna.hasMessages, isTrue);
        expect(luna.unreadCount, 1);

        final kael = matches[1];
        expect(kael.otherProfile.displayName, 'Kael');
        expect(kael.unreadCount, 0);
      },
    );

    test(
      'registerLocalMatch añade el hilo sin mensajes, es idempotente y actualiza streams',
      () async {
        final emitted = <List<MatchThreadSummary>>[];
        final sub = repository.watchMatches().listen(emitted.add);
        addTearDown(sub.cancel);

        await pumpEventQueue();
        expect(emitted.last, hasLength(2));

        now = now.add(const Duration(minutes: 10));
        final valeria = _candidate('candidate-valeria', 'Valeria');
        repository.registerLocalMatch(
          matchId: 'match-valeria',
          candidate: valeria,
        );
        await pumpEventQueue();

        expect(emitted.last, hasLength(3));
        expect(emitted.last.first.matchId, 'match-valeria');
        expect(emitted.last.first.hasMessages, isFalse);
        expect(emitted.last.first.icebreakers, ['¿Sable rojo o verde?']);
        expect(emitted.last.first.unreadCount, 0);

        final countBefore = emitted.length;
        repository.registerLocalMatch(
          matchId: 'match-valeria',
          candidate: valeria,
        );
        await pumpEventQueue();
        expect(emitted.length, countBefore);

        final messages = await repository.watchMessages('match-valeria').first;
        expect(messages, isEmpty);
      },
    );

    test(
      'sendMessage valida, persiste y actualiza watchMessages y watchMatches',
      () async {
        final matchUpdates = <List<MatchThreadSummary>>[];
        final messageUpdates = <List<ChatMessage>>[];
        final matchSub = repository.watchMatches().listen(matchUpdates.add);
        final msgSub = repository
            .watchMessages(LocalChatRepository.demoMatchKaelId)
            .listen(messageUpdates.add);
        addTearDown(matchSub.cancel);
        addTearDown(msgSub.cancel);

        await pumpEventQueue();
        expect(
          matchUpdates.last.first.matchId,
          LocalChatRepository.demoMatchLunaId,
        );

        now = now.add(const Duration(minutes: 2));
        final sent = await repository.sendMessage(
          matchId: LocalChatRepository.demoMatchKaelId,
          content: '  ¿Jugamos a Baldur’s Gate 3?  ',
        );
        await pumpEventQueue();

        expect(sent.content, '¿Jugamos a Baldur’s Gate 3?');
        expect(sent.isMine(currentUserId), isTrue);
        expect(messageUpdates.last.last, sent);
        expect(
          matchUpdates.last.first.matchId,
          LocalChatRepository.demoMatchKaelId,
        );
        expect(matchUpdates.last.first.lastMessage, sent);

        await expectLater(
          repository.sendMessage(
            matchId: LocalChatRepository.demoMatchKaelId,
            content: '   ',
          ),
          throwsA(isA<ChatRepositoryException>()),
        );
        await expectLater(
          repository.sendMessage(matchId: 'inexistente', content: 'Hola'),
          throwsA(isA<ChatRepositoryException>()),
        );
      },
    );

    test(
      'markMessagesRead actualiza solo recibidos y notifica a ambos streams',
      () async {
        final matchUpdates = <List<MatchThreadSummary>>[];
        final msgUpdates = <List<ChatMessage>>[];
        final matchSub = repository.watchMatches().listen(matchUpdates.add);
        final msgSub = repository
            .watchMessages(LocalChatRepository.demoMatchLunaId)
            .listen(msgUpdates.add);
        addTearDown(matchSub.cancel);
        addTearDown(msgSub.cancel);

        await pumpEventQueue();
        expect(matchUpdates.last.first.unreadCount, 1);

        final updated = await repository.markMessagesRead(
          LocalChatRepository.demoMatchLunaId,
        );
        await pumpEventQueue();

        expect(updated, 1);
        expect(matchUpdates.last.first.unreadCount, 0);
        expect(msgUpdates.last.every((m) => m.isRead), isTrue);

        expect(
          await repository.markMessagesRead(
            LocalChatRepository.demoMatchLunaId,
          ),
          0,
        );
      },
    );

    test('unmatch elimina el hilo y sus mensajes de los streams', () async {
      final matchUpdates = <List<MatchThreadSummary>>[];
      final msgUpdates = <List<ChatMessage>>[];
      final matchSub = repository.watchMatches().listen(matchUpdates.add);
      final msgSub = repository
          .watchMessages(LocalChatRepository.demoMatchLunaId)
          .listen(msgUpdates.add);
      addTearDown(matchSub.cancel);
      addTearDown(msgSub.cancel);

      await pumpEventQueue();
      expect(matchUpdates.last, hasLength(2));
      expect(msgUpdates.last, isNotEmpty);

      await repository.unmatch(LocalChatRepository.demoMatchLunaId);
      await pumpEventQueue();

      expect(matchUpdates.last.map((m) => m.matchId), [
        LocalChatRepository.demoMatchKaelId,
      ]);
      expect(msgUpdates.last, isEmpty);
      expect(
        await repository.fetchMatchById(LocalChatRepository.demoMatchLunaId),
        isNull,
      );
    });

    test('aísla completamente el estado entre usuarios distintos', () async {
      currentUserId = 'user-alpha';
      await repository.unmatch(LocalChatRepository.demoMatchKaelId);
      repository.registerLocalMatch(
        matchId: 'match-solo-alpha',
        candidate: _candidate('candidate-valeria', 'Valeria'),
      );
      expect(
        (await repository.fetchMatches()).map((m) => m.matchId),
        containsAll([LocalChatRepository.demoMatchLunaId, 'match-solo-alpha']),
      );

      currentUserId = 'user-beta';
      final betaMatches = await repository.fetchMatches();
      expect(betaMatches.map((m) => m.matchId), [
        LocalChatRepository.demoMatchLunaId,
        LocalChatRepository.demoMatchKaelId,
      ]);
    });

    test('dispose cierra streams activos sin errores', () async {
      var done = false;
      final sub = repository.watchMatches().listen(
        (_) {},
        onDone: () => done = true,
      );
      addTearDown(sub.cancel);

      await pumpEventQueue();
      repository.dispose();
      await pumpEventQueue();
      expect(done, isTrue);
    });
  });
}
