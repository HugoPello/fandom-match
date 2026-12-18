import 'dart:async';

import 'package:fandom_match/features/chat/data/chat_repository.dart';
import 'package:fandom_match/features/chat/presentation/chat_controller.dart';
import 'package:fandom_match/features/chat/presentation/chat_screen.dart';
import 'package:fandom_match/features/chat/presentation/icebreaker_suggestions_bar.dart';
import 'package:fandom_match/features/profile/presentation/character_sheet_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'chat_test_harness.dart';

final _field = find.byKey(const Key('chat-message-field'));
final _sendButton = find.byKey(const Key('chat-send-button'));
final _toggle = find.byKey(const Key('chat-icebreakers-toggle'));

FakeChatGateway _gateway([List<ChatMessageView> messages = const []]) =>
    FakeChatGateway(matches: [testThread()], messages: {'m-luna': messages});

Future<void> _open(WidgetTester tester, ChatGateway gateway) =>
    pumpChatApp(tester, gateway, openMatchId: 'm-luna');

String _draft(WidgetTester tester) =>
    tester.widget<TextField>(_field).controller!.text;

void main() {
  testWidgets('distingue mensajes propios/ajenos y leído/enviado', (
    tester,
  ) async {
    final now = DateTime.now();
    await _open(
      tester,
      _gateway([
        testMessage('1', content: 'Ajeno', readAt: now),
        testMessage('2', content: 'Propio leído', isMine: true, readAt: now),
        testMessage('3', content: 'Propio enviado', isMine: true),
      ]),
    );

    expect(
      tester.getTopLeft(find.text('Ajeno')).dx,
      lessThan(tester.getTopLeft(find.text('Propio leído')).dx),
    );
    final read = tester.widget<Icon>(find.byIcon(Icons.done_all_rounded));
    expect(read.color, Colors.white);
    expect(read.semanticLabel, 'Leído');
    final delivered = tester.widget<Icon>(find.byIcon(Icons.done_rounded));
    expect(delivered.semanticLabel, 'Enviado');
    expect(find.text('Chat · 92% afinidad'), findsOneWidget);
  });

  testWidgets('marca como leído al abrir y con mensajes nuevos, sin bucles', (
    tester,
  ) async {
    final gateway = _gateway([testMessage('1')]);
    await _open(tester, gateway);
    expect(gateway.markReadCalls, ['m-luna']);

    // Reemisiones y mensajes propios no repiten la llamada.
    gateway.emit();
    await tester.pumpAndSettle();
    gateway.addMessage(testMessage('2', isMine: true));
    await tester.pumpAndSettle();
    expect(gateway.markReadCalls, hasLength(1));

    // Un mensaje llegado con la petición en curso provoca otra al terminar.
    final gate = gateway.markReadGate = Completer<void>();
    gateway.addMessage(testMessage('3'));
    await tester.pumpAndSettle();
    gateway.addMessage(testMessage('4'));
    await tester.pumpAndSettle();
    expect(gateway.markReadCalls, hasLength(2));
    gate.complete();
    await tester.pumpAndSettle();
    expect(gateway.markReadCalls, hasLength(3));
  });

  testWidgets('no marca nada si no hay mensajes ajenos sin leer', (
    tester,
  ) async {
    final gateway = _gateway([
      testMessage('1', readAt: DateTime.now()),
      testMessage('2', isMine: true),
    ]);
    await _open(tester, gateway);
    expect(gateway.markReadCalls, isEmpty);
  });

  testWidgets('envía texto recortado y bloquea vacíos y dobles envíos', (
    tester,
  ) async {
    final gateway = _gateway();
    await _open(tester, gateway);

    await tester.enterText(_field, '   \n ');
    await tester.pump();
    expect(tester.widget<IconButton>(_sendButton).onPressed, isNull);

    final gate = gateway.sendGate = Completer<void>();
    await tester.enterText(_field, '  ¡Hola, Luna!  ');
    await tester.pump();
    await tester.tap(_sendButton);
    await tester.pump();
    expect(
      find.descendant(
        of: _sendButton,
        matching: find.byType(CircularProgressIndicator),
      ),
      findsOneWidget,
    );
    expect(tester.widget<IconButton>(_sendButton).onPressed, isNull);
    expect(
      tester
          .widget<OutlinedButton>(find.byKey(const ValueKey('icebreaker-0')))
          .onPressed,
      isNull,
    );

    gate.complete();
    await tester.pumpAndSettle();
    expect(gateway.sent, ['¡Hola, Luna!']);
    expect(_draft(tester), isEmpty);
    expect(find.text('¡Hola, Luna!'), findsOneWidget);
  });

  testWidgets('si el envío falla avisa y conserva el texto', (tester) async {
    final gateway = _gateway()..failSend = true;
    await _open(tester, gateway);

    await tester.enterText(_field, 'No me pierdas');
    await tester.pump();
    await tester.tap(_sendButton);
    await tester.pumpAndSettle();

    expect(find.textContaining('No se pudo enviar'), findsOneWidget);
    expect(_draft(tester), 'No me pierdas');
    expect(tester.widget<IconButton>(_sendButton).onPressed, isNotNull);
  });

  testWidgets('limita a 2000 caracteres y muestra el contador al acercarse', (
    tester,
  ) async {
    await _open(tester, _gateway());
    final counter = find.byKey(const Key('chat-length-counter'));

    await tester.enterText(_field, 'a' * 1799);
    await tester.pump();
    expect(counter, findsNothing);

    await tester.enterText(_field, 'a' * 2100);
    await tester.pump();
    expect(_draft(tester), hasLength(2000));
    expect(find.text('2000/2000'), findsOneWidget);
  });

  testWidgets('rompehielos: visibles al inicio, un toque envía y se ocultan', (
    tester,
  ) async {
    final gateway = _gateway();
    await _open(tester, gateway);
    final bar = find.byType(IcebreakerSuggestionsBar);

    expect(find.text('¡Que empiece la aventura!'), findsOneWidget);
    expect(bar, findsOneWidget);

    await tester.enterText(_field, 'borrador');
    await tester.tap(find.text(kIcebreakers.first));
    await tester.pumpAndSettle();
    expect(gateway.sent, [kIcebreakers.first]);
    expect(_draft(tester), 'borrador');
    expect(bar, findsOneWidget);

    gateway.addMessage(testMessage('reply'));
    await tester.pumpAndSettle();
    expect(bar, findsNothing);

    // El botón de chispa los abre y cierra en cualquier momento.
    await tester.tap(_toggle);
    await tester.pumpAndSettle();
    expect(bar, findsOneWidget);
    await tester.tap(find.byKey(const Key('icebreakers-dismiss-button')));
    await tester.pumpAndSettle();
    expect(bar, findsNothing);
  });

  testWidgets('la cabecera y el botón de ficha abren la ficha del match', (
    tester,
  ) async {
    await _open(tester, _gateway());

    for (final key in ['chat-header', 'chat-sheet-button']) {
      await tester.tap(find.byKey(Key(key)));
      await tester.pumpAndSettle();
      expect(find.byType(CharacterSheetCard), findsOneWidget);
      expect(find.text('Luna, 26'), findsOneWidget);
      expect(find.text('Duelo: Gryffindor vs. Slytherin'), findsOneWidget);
      await tester.tap(find.byTooltip('Cerrar'));
      await tester.pumpAndSettle();
      expect(find.byType(CharacterSheetCard), findsNothing);
    }
  });

  testWidgets('unmatch: cancelar no hace nada y confirmar vuelve atrás', (
    tester,
  ) async {
    final gateway = _gateway();
    await _open(tester, gateway);

    Future<void> requestUnmatch() async {
      await tester.tap(find.byKey(const Key('chat-menu-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Deshacer match'));
      await tester.pumpAndSettle();
      expect(find.text('¿Deshacer match con Luna?'), findsOneWidget);
    }

    await requestUnmatch();
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(gateway.unmatchCalls, isEmpty);

    gateway.failUnmatch = true;
    await requestUnmatch();
    await tester.tap(find.byKey(const Key('confirm-unmatch-button')));
    await tester.pumpAndSettle();
    expect(find.textContaining('No se pudo deshacer'), findsOneWidget);
    expect(find.byType(ChatScreen), findsOneWidget);

    gateway.failUnmatch = false;
    await requestUnmatch();
    await tester.tap(find.byKey(const Key('confirm-unmatch-button')));
    await tester.pumpAndSettle();
    expect(gateway.unmatchCalls, ['m-luna', 'm-luna']);
    expect(find.byType(ChatScreen), findsNothing);
    expect(find.text('Has deshecho el match con Luna.'), findsOneWidget);
    expect(find.text('Aún no tienes matches'), findsOneWidget);
  });

  testWidgets('si el otro usuario deshace el match se cierra la conversación', (
    tester,
  ) async {
    final gateway = _gateway([testMessage('1')]);
    await _open(tester, gateway);

    gateway.removeMatch('m-luna');
    await tester.pumpAndSettle();
    expect(find.text('Este match no está disponible'), findsOneWidget);
    expect(_field, findsNothing);

    await tester.tap(find.byKey(const Key('chat-gone-back-button')));
    await tester.pumpAndSettle();
    expect(find.byType(ChatScreen), findsNothing);
  });

  testWidgets('el error de carga permite reintentar', (tester) async {
    final gateway = _gateway([testMessage('1', content: 'Recuperado')])
      ..failMessages = true;
    await _open(tester, gateway);
    expect(find.text('No pudimos cargar los mensajes'), findsOneWidget);

    gateway.failMessages = false;
    await tester.tap(find.byKey(const Key('chat-retry-button')));
    await tester.pumpAndSettle();
    expect(find.text('Recuperado'), findsOneWidget);
  });

  testWidgets('una caída del directo conserva los mensajes ya cargados', (
    tester,
  ) async {
    final gateway = _gateway([testMessage('1', content: 'Sigo aquí')]);
    await _open(tester, gateway);

    gateway.failMessages = true;
    gateway.emit();
    await tester.pumpAndSettle();
    expect(find.text('Conexión en directo interrumpida'), findsOneWidget);
    expect(find.text('Sigo aquí'), findsOneWidget);
  });

  testWidgets('baja al último mensaje al abrir y al recibir otro', (
    tester,
  ) async {
    final start = DateTime.now().subtract(const Duration(hours: 1));
    final gateway = _gateway([
      for (var i = 0; i < 40; i++)
        testMessage(
          '$i',
          content: 'Mensaje $i',
          createdAt: start.add(Duration(minutes: i)),
          readAt: start,
        ),
    ]);
    await _open(tester, gateway);
    expect(find.text('Mensaje 39').hitTestable(), findsOneWidget);

    await tester.drag(find.text('Mensaje 39'), const Offset(0, 900));
    await tester.pumpAndSettle();
    expect(find.text('Mensaje 39').hitTestable(), findsNothing);

    gateway.addMessage(
      testMessage('nuevo', content: 'Recién llegado', createdAt: DateTime.now()),
    );
    await tester.pumpAndSettle();
    expect(find.text('Recién llegado').hitTestable(), findsOneWidget);
  });

  testWidgets('sin overflows en 320x680 con textos largos y teclado abierto', (
    tester,
  ) async {
    final gateway = FakeChatGateway(
      matches: [testThread(name: 'Maximiliana Skywalker de Rivendel y Moria')],
      messages: {
        'm-luna': [testMessage('1', content: 'palabra ' * 60)],
      },
    );
    await _open(tester, gateway);
    tester.view.viewInsets = const FakeViewPadding(bottom: 280);
    await tester.enterText(_field, 'línea larga\n' * 160);
    await tester.pumpAndSettle();

    expect(find.byType(IcebreakerSuggestionsBar), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('el gateway local funciona de extremo a extremo', (tester) async {
    final repository = LocalChatRepository(userIdResolver: () => 'me');
    addTearDown(repository.dispose);
    final gateway = RepositoryChatGateway(
      repository: repository,
      viewerId: 'me',
    );
    await pumpChatApp(tester, gateway);
    expect(find.text('1'), findsOneWidget);
    expect(find.text('Kael'), findsOneWidget);

    await tester.tap(find.text('Luna'));
    await tester.pumpAndSettle();
    await tester.enterText(_field, 'Por la Alianza');
    await tester.pump();
    await tester.tap(_sendButton);
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();

    expect(find.text('1'), findsNothing);
    expect(find.text('Tú: Por la Alianza'), findsOneWidget);
  });
}
