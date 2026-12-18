import 'dart:async';

import 'package:fandom_match/core/router/app_router.dart';
import 'package:fandom_match/core/theme/app_theme.dart';
import 'package:fandom_match/features/chat/presentation/chat_controller.dart';
import 'package:fandom_match/features/chat/presentation/chat_screen.dart';
import 'package:fandom_match/features/chat/presentation/matches_screen.dart';
import 'package:fandom_match/features/discovery/domain/affinity_tag.dart';
import 'package:fandom_match/features/profile/domain/fandom_summary.dart';
import 'package:fandom_match/features/profile/domain/intent_mode.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

const kIcebreakers = [
  '¿Qué película de Star Wars volverías a ver hoy mismo sin pensarlo?',
  '¿Qué poción prepararías para ganar la Copa de las Casas?',
];

/// Gateway controlable: streams en memoria, registro de llamadas y fallos.
class FakeChatGateway implements ChatGateway {
  FakeChatGateway({
    List<MatchThreadView> matches = const [],
    Map<String, List<ChatMessageView>> messages = const {},
  }) : _matches = [...matches],
       _messages = {...messages};

  List<MatchThreadView> _matches;
  final Map<String, List<ChatMessageView>> _messages;
  final _changes = StreamController<void>.broadcast();

  bool failMatches = false;
  bool failMessages = false;
  bool failSend = false;
  bool failUnmatch = false;
  Completer<void>? sendGate;
  Completer<void>? markReadGate;

  final List<String> sent = [];
  final List<String> markReadCalls = [];
  final List<String> unmatchCalls = [];

  Stream<T> _watch<T>(T Function() snapshot, bool Function() fails) {
    return Stream<T>.multi((controller) {
      void emit() => fails()
          ? controller.addError(StateError('Error de red simulado'))
          : controller.add(snapshot());
      emit();
      final subscription = _changes.stream.listen(
        (_) => emit(),
        onDone: controller.close,
      );
      controller.onCancel = subscription.cancel;
    });
  }

  void emit() {
    if (!_changes.isClosed) {
      _changes.add(null);
    }
  }

  void addMessage(ChatMessageView message) {
    _messages[message.matchId] = [...?_messages[message.matchId], message];
    emit();
  }

  void removeMatch(String matchId) {
    _matches = [
      for (final match in _matches)
        if (match.matchId != matchId) match,
    ];
    emit();
  }

  @override
  Stream<List<MatchThreadView>> watchMatches() =>
      _watch(() => _matches, () => failMatches);

  @override
  Stream<List<ChatMessageView>> watchMessages(String matchId) =>
      _watch(() => _messages[matchId] ?? const [], () => failMessages);

  @override
  Future<void> sendMessage({
    required String matchId,
    required String content,
  }) async {
    sent.add(content);
    await sendGate?.future;
    if (failSend) {
      throw StateError('Fallo de envío simulado');
    }
    addMessage(
      testMessage(
        'sent-${sent.length}',
        matchId: matchId,
        content: content,
        isMine: true,
        createdAt: DateTime.now(),
      ),
    );
  }

  /// No actualiza `readAt` a propósito: la UI no debe entrar en bucle.
  @override
  Future<void> markMessagesRead(String matchId) async {
    markReadCalls.add(matchId);
    await markReadGate?.future;
    emit();
  }

  @override
  Future<void> unmatch(String matchId) async {
    unmatchCalls.add(matchId);
    if (failUnmatch) {
      throw StateError('Fallo de unmatch simulado');
    }
    removeMatch(matchId);
  }

  void dispose() {
    if (!_changes.isClosed) {
      unawaited(_changes.close());
    }
  }
}

ChatMessageView testMessage(
  String id, {
  String matchId = 'm-luna',
  String content = 'Hola',
  bool isMine = false,
  DateTime? createdAt,
  DateTime? readAt,
}) {
  return ChatMessageView(
    id: id,
    matchId: matchId,
    senderId: isMine ? 'me' : 'other',
    isMine: isMine,
    content: content,
    createdAt:
        createdAt ?? DateTime.now().subtract(const Duration(minutes: 5)),
    readAt: readAt,
  );
}

MatchThreadView testThread({
  String matchId = 'm-luna',
  String name = 'Luna',
  int percent = 92,
  DateTime? createdAt,
  ChatMessageView? lastMessage,
  int unreadCount = 0,
  List<AffinityTag> highlights = const [
    AffinityTag(
      label: 'Duelo: Gryffindor vs. Slytherin',
      type: AffinityTagType.duel,
      emoji: '⚔️',
    ),
  ],
}) {
  return MatchThreadView(
    matchId: matchId,
    createdAt:
        createdAt ?? DateTime.now().subtract(const Duration(minutes: 30)),
    otherProfile: CharacterProfileSummary(
      id: 'profile-$matchId',
      displayName: name,
      age: 26,
      city: 'Barcelona',
      bio: 'Pociones imposibles y campañas largas.',
      intentMode: IntentMode.both,
      fandoms: const [],
    ),
    compatibilityPercent: percent,
    highlights: highlights,
    icebreakers: kIcebreakers,
    lastMessage: lastMessage,
    unreadCount: unreadCount,
  );
}

/// Monta las pantallas reales con un router mínimo en un viewport de 320x680.
Future<void> pumpChatApp(
  WidgetTester tester,
  ChatGateway gateway, {
  String? openMatchId,
}) async {
  tester.view.physicalSize = const Size(320, 680);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  if (gateway is FakeChatGateway) {
    addTearDown(gateway.dispose);
  }

  final router = GoRouter(
    initialLocation: AppRoutes.matches,
    routes: [
      GoRoute(
        path: AppRoutes.matches,
        builder: (_, _) => const MatchesScreen(),
      ),
      GoRoute(
        path: AppRoutes.discover,
        builder: (_, _) => const Scaffold(body: Text('DISCOVER')),
      ),
      GoRoute(
        path: AppRoutes.chat,
        name: AppRouteNames.chat,
        builder: (_, state) =>
            ChatScreen(matchId: state.pathParameters['matchId']!),
      ),
    ],
  );
  addTearDown(router.dispose);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [chatGatewayProvider.overrideWithValue(gateway)],
      child: MaterialApp.router(
        theme: AppTheme.darkTheme,
        routerConfig: router,
      ),
    ),
  );
  await tester.pumpAndSettle();
  if (openMatchId != null) {
    unawaited(router.push('/chat/$openMatchId'));
    await tester.pumpAndSettle();
  }
}
