import 'package:fandom_match/core/theme/app_colors.dart';
import 'package:fandom_match/features/chat/presentation/chat_screen.dart';
import 'package:fandom_match/features/chat/presentation/chat_time_format.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'chat_test_harness.dart';

void main() {
  testWidgets(
    'ordena por actividad y muestra no leídos, afinidad y vista previa',
    (tester) async {
      final now = DateTime.now();
      await pumpChatApp(
        tester,
        FakeChatGateway(
          matches: [
            testThread(
              matchId: 'm-old',
              name: 'Kael',
              percent: 71,
              lastMessage: testMessage(
                'a',
                content: 'Nos vemos en la mazmorra',
                isMine: true,
                createdAt: now.subtract(const Duration(minutes: 40)),
              ),
            ),
            // Sin mensajes: cuenta la fecha del propio match.
            testThread(
              matchId: 'm-new',
              name: 'Nerea',
              percent: 64,
              createdAt: now.subtract(const Duration(minutes: 20)),
            ),
            testThread(
              unreadCount: 3,
              lastMessage: testMessage(
                'b',
                content: '¿Rebelde o Imperio?',
                createdAt: now,
              ),
            ),
          ],
        ),
      );

      final tops = [
        for (final name in ['Luna', 'Nerea', 'Kael'])
          tester.getTopLeft(find.text(name)).dy,
      ];
      expect(tops, orderedEquals([...tops]..sort()));

      expect(find.text('3'), findsOneWidget);
      expect(find.byKey(const ValueKey('unread-dot-m-luna')), findsOneWidget);
      expect(find.byKey(const ValueKey('unread-dot-m-old')), findsNothing);
      expect(find.text('Duelo: Gryffindor vs. Slytherin'), findsNWidgets(3));
      expect(find.text('92% afinidad'), findsOneWidget);
      expect(find.text('Ahora'), findsOneWidget);
      expect(find.text('Hace 40 min'), findsOneWidget);

      final unread = tester.widget<Text>(find.text('¿Rebelde o Imperio?'));
      expect(unread.style?.fontWeight, FontWeight.w700);
      expect(unread.style?.color, AppColors.textPrimary);
      final read = tester.widget<Text>(
        find.text('Tú: Nos vemos en la mazmorra'),
      );
      expect(read.style?.fontWeight, isNot(FontWeight.w700));
      expect(find.text('¡Nuevo match! Envía un rompehielos'), findsOneWidget);
    },
  );

  testWidgets('el estado vacío lleva a Descubrir', (tester) async {
    await pumpChatApp(tester, FakeChatGateway());

    expect(find.text('Aún no tienes matches'), findsOneWidget);
    await tester.tap(find.text('Ir a Descubrir'));
    await tester.pumpAndSettle();
    expect(find.text('DISCOVER'), findsOneWidget);
  });

  testWidgets('el estado de error permite reintentar', (tester) async {
    final gateway = FakeChatGateway(matches: [testThread()])
      ..failMatches = true;
    await pumpChatApp(tester, gateway);

    expect(find.text('No pudimos cargar tus matches'), findsOneWidget);
    expect(find.text('Luna'), findsNothing);

    gateway.failMatches = false;
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    expect(find.text('No pudimos cargar tus matches'), findsNothing);
    expect(find.text('Luna'), findsOneWidget);
  });

  testWidgets(
    'un error tras carga previa mantiene la lista con banner de reintento',
    (tester) async {
      final gateway = FakeChatGateway(matches: [testThread(unreadCount: 120)]);
      await pumpChatApp(tester, gateway);

      expect(find.text('Luna'), findsOneWidget);
      expect(find.text('99+'), findsOneWidget);

      gateway.failMatches = true;
      gateway.emit();
      await tester.pumpAndSettle();

      expect(find.text('Luna'), findsOneWidget);
      expect(
        find.text('No se pudieron actualizar tus matches'),
        findsOneWidget,
      );
    },
  );

  testWidgets('pulsar un match abre su chat', (tester) async {
    await pumpChatApp(tester, FakeChatGateway(matches: [testThread()]));

    await tester.tap(find.text('Luna'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<ChatScreen>(find.byType(ChatScreen)).matchId,
      'm-luna',
    );
  });

  test('formatea la actividad y la hora de los mensajes', () {
    final now = DateTime(2026, 3, 10, 15, 30);
    String activity(DateTime value) => formatActivityLabel(value, now: now);

    expect(activity(now.add(const Duration(minutes: 3))), 'Ahora');
    expect(activity(DateTime(2026, 3, 10, 15, 25)), 'Hace 5 min');
    expect(activity(DateTime(2026, 3, 10, 9, 5)), '09:05');
    expect(activity(DateTime(2026, 3, 9, 23, 50)), 'Ayer');
    expect(activity(DateTime(2026, 3, 1, 12)), '01/03');
    expect(activity(DateTime(2025, 12, 31, 12)), '31/12/2025');
    expect(
      formatMessageTime(DateTime(2026, 3, 10, 9, 5), now: now),
      '09:05',
    );
    expect(
      formatMessageTime(DateTime(2026, 3, 9, 9, 5), now: now),
      'Ayer 09:05',
    );
  });
}
