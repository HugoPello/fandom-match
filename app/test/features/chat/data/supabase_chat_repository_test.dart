import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:fandom_match/features/auth/data/auth_repository.dart';
import 'package:fandom_match/features/chat/data/chat_repository.dart';
import 'package:fandom_match/features/profile/data/fandom_catalog_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const String _uid = '55555555-5555-4555-8555-555555555555';
const String _lunaId = '11111111-1111-4111-8111-111111111111';
const String _kaelId = '99999999-9999-4999-8999-999999999999';

typedef _Reply = ({int status, Object? body});

/// PostgREST simulado: registra peticiones y delega la respuesta por endpoint.
class _FakePostgrest {
  _FakePostgrest(this._server) {
    unawaited(_server.forEach(_handle));
  }

  static Future<_FakePostgrest> start() async =>
      _FakePostgrest(await HttpServer.bind(InternetAddress.loopbackIPv4, 0));

  final HttpServer _server;
  final List<({String method, Uri uri, String body})> requests = [];
  final Map<String, _Reply Function(String method, Uri uri, String body)>
  handlers = {};

  String get url => 'http://127.0.0.1:${_server.port}';

  Iterable<({String method, Uri uri, String body})> to(String endpoint) =>
      requests.where((request) => request.uri.pathSegments.last == endpoint);

  Future<void> _handle(HttpRequest request) async {
    final body = await utf8.decodeStream(request);
    requests.add((method: request.method, uri: request.uri, body: body));
    final handler = handlers[request.uri.pathSegments.last];
    final reply =
        handler?.call(request.method, request.uri, body) ??
        (status: 200, body: const <Object>[]);
    request.response
      ..statusCode = reply.status
      ..headers.contentType = ContentType.json
      ..write(reply.body == null ? '' : jsonEncode(reply.body));
    await request.response.close();
  }

  Future<void> close() => _server.close(force: true);
}

_Reply _ok(Object body) => (status: 200, body: body);

String _sessionJson() {
  String part(Object value) =>
      base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
  final expiresAt =
      DateTime.now().add(const Duration(hours: 1)).millisecondsSinceEpoch ~/
      1000;
  final token =
      '${part({'alg': 'HS256', 'typ': 'JWT'})}.'
      '${part({'sub': _uid, 'exp': expiresAt})}.firma';
  return jsonEncode({
    'access_token': token,
    'token_type': 'bearer',
    'expires_in': 3600,
    'expires_at': expiresAt,
    'refresh_token': 'refresh',
    'user': {
      'id': _uid,
      'aud': 'authenticated',
      'created_at': '2026-01-01T00:00:00Z',
      'app_metadata': <String, Object>{},
      'user_metadata': <String, Object>{},
    },
  });
}

Map<String, Object?> _profile(String id, String name) => {
  'id': id,
  'display_name': name,
  'age': 26,
  'city': 'Barcelona',
  'bio': 'Bio de $name',
  'avatar_url': null,
  'intent_mode': 'both',
  'is_demo': false,
  'onboarding_completed': true,
};

Map<String, Object?> _fandom(
  String userId,
  String fandomId,
  Map<String, String> attributes,
) => {
  'user_id': userId,
  'fandom_id': fandomId,
  'attributes': attributes,
  'sort_order': 0,
};

void main() {
  late _FakePostgrest server;
  late SupabaseClient client;
  late SupabaseChatRepository repository;

  setUp(() async {
    server = await _FakePostgrest.start();
    client = SupabaseClient(
      server.url,
      'anon-test',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    await client.auth.recoverSession(_sessionJson());
    repository = SupabaseChatRepository(
      client,
      const LocalFandomCatalogRepository(),
    );
  });

  tearDown(() async {
    repository.dispose();
    await client.dispose();
    await server.close();
  });

  group('fetchMatches y fetchMatchById', () {
    test(
      'hidrata perfiles, afinidad, último mensaje, no leídos y ordena',
      () async {
        server.handlers['matches'] = (_, _, _) => _ok([
          {
            'id': 'match-luna',
            'user_a': _lunaId,
            'user_b': _uid,
            'created_at': '2026-05-01T10:00:00.000Z',
          },
          {
            'id': 'match-kael',
            'user_a': _uid,
            'user_b': _kaelId,
            'created_at': '2026-05-01T11:00:00.000Z',
          },
        ]);
        server.handlers['profiles'] = (_, _, _) => _ok([
          _profile(_lunaId, 'Luna'),
          _profile(_kaelId, 'Kael'),
        ]);
        server.handlers['user_fandoms'] = (_, _, _) => _ok([
          _fandom(_uid, 'star-wars', {'faction': 'rebel'}),
          _fandom(_lunaId, 'star-wars', {'faction': 'rebel'}),
          _fandom(_kaelId, 'anime', {'main_genre': 'mecha'}),
        ]);
        server.handlers['messages'] = (_, _, _) => _ok([
          {
            'id': 'msg-2',
            'match_id': 'match-luna',
            'sender_id': _lunaId,
            'content': '¿Vamos al Halcón Milenario?',
            'created_at': '2026-05-01T12:00:00.000Z',
            'read_at': null,
          },
          {
            'id': 'msg-1',
            'match_id': 'match-luna',
            'sender_id': _uid,
            'content': '¡Hola Luna!',
            'created_at': '2026-05-01T11:30:00.000Z',
            'read_at': null,
          },
        ]);

        final threads = await repository.fetchMatches();

        expect(threads.map((t) => t.matchId), ['match-luna', 'match-kael']);

        final luna = threads.first;
        expect(luna.otherProfile.id, _lunaId);
        expect(luna.otherProfile.displayName, 'Luna');
        expect(luna.highlights.single.label, 'Ambos Rebeldes');
        expect(luna.icebreakers, isNotEmpty);
        expect(luna.lastMessage?.id, 'msg-2');
        expect(luna.unreadCount, 1);

        final kael = threads[1];
        expect(kael.otherProfile.id, _kaelId);
        expect(kael.hasMessages, isFalse);
        expect(kael.unreadCount, 0);
      },
    );

    test('fetchMatchById devuelve el hilo o null si no existe', () async {
      server.handlers['matches'] = (_, uri, _) {
        if (uri.queryParameters['id'] == 'eq.match-luna') {
          return _ok({
            'id': 'match-luna',
            'user_a': _lunaId,
            'user_b': _uid,
            'created_at': '2026-05-01T10:00:00.000Z',
          });
        }
        return (status: 200, body: null);
      };
      server.handlers['profiles'] = (_, _, _) => _ok([
        _profile(_lunaId, 'Luna'),
      ]);
      server.handlers['user_fandoms'] = (_, _, _) => _ok(const []);
      server.handlers['messages'] = (_, _, _) => _ok(const []);

      final found = await repository.fetchMatchById('match-luna');
      expect(found?.matchId, 'match-luna');
      expect(found?.otherProfile.displayName, 'Luna');

      final missing = await repository.fetchMatchById('no-existe');
      expect(missing, isNull);
    });

    test('traduce errores PostgREST a ChatRepositoryException', () async {
      server.handlers['matches'] = (_, _, _) =>
          (status: 403, body: {'code': '42501', 'message': 'denied'});

      await expectLater(
        repository.fetchMatches(),
        throwsA(isA<ChatRepositoryException>()),
      );
    });
  });

  group('sendMessage, markMessagesRead y unmatch', () {
    test(
      'sendMessage valida, inserta sin read_at y devuelve ChatMessage',
      () async {
        server.handlers['messages'] = (_, _, _) => _ok({
          'id': 'msg-new',
          'match_id': 'match-luna',
          'sender_id': _uid,
          'content': '¡Que la Fuerza te acompañe!',
          'created_at': '2026-05-01T13:00:00.000Z',
          'read_at': null,
        });

        final message = await repository.sendMessage(
          matchId: 'match-luna',
          content: '  ¡Que la Fuerza te acompañe!  ',
        );

        expect(message.id, 'msg-new');
        expect(message.content, '¡Que la Fuerza te acompañe!');
        expect(message.isRead, isFalse);

        final request = server.to('messages').single;
        expect(request.method, 'POST');
        final payload = jsonDecode(request.body) as Map<String, dynamic>;
        expect(payload, {
          'match_id': 'match-luna',
          'sender_id': _uid,
          'content': '¡Que la Fuerza te acompañe!',
        });
        expect(payload.containsKey('read_at'), isFalse);
      },
    );

    test(
      'sendMessage rechaza contenido inválido sin llamar a PostgREST',
      () async {
        await expectLater(
          repository.sendMessage(matchId: 'match-luna', content: '   '),
          throwsA(isA<ChatRepositoryException>()),
        );
        await expectLater(
          repository.sendMessage(
            matchId: 'match-luna',
            content: 'x' * (ChatMessageValidator.maxLength + 1),
          ),
          throwsA(isA<ChatRepositoryException>()),
        );
        expect(server.requests, isEmpty);
      },
    );

    test(
      'markMessagesRead invoca el RPC y devuelve el entero actualizado',
      () async {
        server.handlers['mark_messages_read'] = (_, _, _) => _ok(3);

        final updated = await repository.markMessagesRead('match-luna');

        expect(updated, 3);
        final request = server.to('mark_messages_read').single;
        expect(request.method, 'POST');
        expect(jsonDecode(request.body), {'p_match_id': 'match-luna'});
      },
    );

    test('unmatch ejecuta DELETE en matches por id', () async {
      server.handlers['matches'] = (_, _, _) => (status: 204, body: null);

      await repository.unmatch('match-luna');

      final request = server.to('matches').single;
      expect(request.method, 'DELETE');
      expect(request.uri.queryParameters['id'], 'eq.match-luna');
    });

    test(
      'errores en sendMessage, markMessagesRead y unmatch lanzan ChatRepositoryException',
      () async {
        server.handlers['messages'] = (_, _, _) =>
            (status: 403, body: {'code': '42501', 'message': 'forbidden'});
        server.handlers['mark_messages_read'] = (_, _, _) =>
            (status: 403, body: {'code': '42501', 'message': 'forbidden'});
        server.handlers['matches'] = (_, _, _) =>
            (status: 500, body: {'code': 'XX000', 'message': 'boom'});

        await expectLater(
          repository.sendMessage(matchId: 'match-luna', content: 'Hola'),
          throwsA(isA<ChatRepositoryException>()),
        );
        await expectLater(
          repository.markMessagesRead('match-luna'),
          throwsA(isA<ChatRepositoryException>()),
        );
        await expectLater(
          repository.unmatch('match-luna'),
          throwsA(isA<ChatRepositoryException>()),
        );
      },
    );
  });

  group('Streams y providers', () {
    test(
      'watchMessages carga recientes (desc + limit), reordena asc y refleja sendMessage al instante',
      () async {
        server.handlers['messages'] = (method, uri, body) {
          if (method == 'POST') {
            return _ok({
              'id': 'msg-3',
              'match_id': 'match-luna',
              'sender_id': _uid,
              'content': 'Nuevo',
              'created_at': '2026-05-01T12:10:00.000Z',
              'read_at': null,
            });
          }
          return _ok([
            {
              'id': 'msg-2',
              'match_id': 'match-luna',
              'sender_id': _lunaId,
              'content': 'Segundo',
              'created_at': '2026-05-01T12:05:00.000Z',
              'read_at': null,
            },
            {
              'id': 'msg-1',
              'match_id': 'match-luna',
              'sender_id': _uid,
              'content': 'Primero',
              'created_at': '2026-05-01T12:00:00.000Z',
              'read_at': null,
            },
          ]);
        };

        final emitted = <List<ChatMessage>>[];
        final sub = repository
            .watchMessages('match-luna')
            .listen(emitted.add, onError: (_, _) {});
        addTearDown(sub.cancel);

        await pumpEventQueue();
        expect(emitted.last.map((m) => m.id), ['msg-1', 'msg-2']);

        final initialGet = server
            .to('messages')
            .firstWhere((r) => r.method == 'GET');
        expect(initialGet.uri.queryParameters['limit'], '100');
        expect(
          initialGet.uri.queryParameters['order'],
          contains('created_at.desc'),
        );

        await repository.sendMessage(matchId: 'match-luna', content: 'Nuevo');
        await pumpEventQueue();
        expect(emitted.last.map((m) => m.id), ['msg-1', 'msg-2', 'msg-3']);
      },
    );

    test('sin sesión los providers devuelven listas vacías', () async {
      final container = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWith((ref) {
            final auth = LocalMemoryAuthRepository();
            ref.onDispose(auth.dispose);
            return auth;
          }),
        ],
      );
      addTearDown(container.dispose);

      final matchesSub = container.listen(matchesStreamProvider, (_, _) {});
      final messagesSub = container.listen(
        chatMessagesStreamProvider('demo-match'),
        (_, _) {},
      );
      addTearDown(matchesSub.close);
      addTearDown(messagesSub.close);

      expect(await container.read(matchesStreamProvider.future), isEmpty);
      expect(
        await container.read(chatMessagesStreamProvider('demo-match').future),
        isEmpty,
      );
      expect(
        await container.read(matchThreadByIdProvider('demo-match').future),
        isNull,
      );
    });
  });

  test('sin sesión exige iniciar sesión sin hacer peticiones HTTP', () async {
    final anonymous = SupabaseClient(
      server.url,
      'anon-test',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    addTearDown(anonymous.dispose);
    final repo = SupabaseChatRepository(
      anonymous,
      const LocalFandomCatalogRepository(),
    );
    addTearDown(repo.dispose);

    await expectLater(
      repo.fetchMatches(),
      throwsA(isA<ChatRepositoryException>()),
    );
    await expectLater(
      repo.sendMessage(matchId: 'match-luna', content: 'Hola'),
      throwsA(isA<ChatRepositoryException>()),
    );
    await expectLater(
      repo.markMessagesRead('match-luna'),
      throwsA(isA<ChatRepositoryException>()),
    );
    await expectLater(
      repo.unmatch('match-luna'),
      throwsA(isA<ChatRepositoryException>()),
    );
    expect(server.requests, isEmpty);
  });
}
