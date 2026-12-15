import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:fandom_match/features/discovery/data/discovery_repository.dart';
import 'package:fandom_match/features/discovery/domain/affinity_tag.dart';
import 'package:fandom_match/features/discovery/domain/discovery_filter.dart';
import 'package:fandom_match/features/discovery/domain/swipe_models.dart';
import 'package:fandom_match/features/profile/data/fandom_catalog_repository.dart';
import 'package:fandom_match/features/profile/domain/intent_mode.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const String _uid = '55555555-5555-4555-8555-555555555555';
const String _lowId = '11111111-1111-4111-8111-111111111111';
const String _highId = '99999999-9999-4999-8999-999999999999';

typedef _Reply = ({int status, Object? body});

/// PostgREST simulado: registra peticiones y delega la respuesta por tabla.
class _FakePostgrest {
  _FakePostgrest(this._server) {
    unawaited(_server.forEach(_handle));
  }

  static Future<_FakePostgrest> start() async =>
      _FakePostgrest(await HttpServer.bind(InternetAddress.loopbackIPv4, 0));

  final HttpServer _server;
  final List<({String method, Uri uri, String body})> requests = [];
  final Map<String, _Reply Function(String method, Uri uri)> handlers = {};

  String get url => 'http://127.0.0.1:${_server.port}';

  Iterable<({String method, Uri uri, String body})> to(String table) =>
      requests.where((request) => request.uri.pathSegments.last == table);

  Future<void> _handle(HttpRequest request) async {
    final body = await utf8.decodeStream(request);
    requests.add((method: request.method, uri: request.uri, body: body));
    final handler = handlers[request.uri.pathSegments.last];
    final reply =
        handler?.call(request.method, request.uri) ??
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

Map<String, Object?> _profile(String id, {String mode = 'both'}) => {
  'id': id,
  'display_name': 'P-$id',
  'age': 30,
  'city': 'Madrid',
  'bio': '',
  'avatar_url': null,
  'intent_mode': mode,
  'is_demo': false,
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

CandidateProfile _candidate(String id) => CandidateProfile(
  id: id,
  displayName: 'Candidata',
  age: 30,
  city: 'Madrid',
  bio: '',
  intentMode: IntentMode.both,
  compatibilityPercent: 80,
  fandoms: const [],
  highlights: const [],
  icebreakers: const ['Hola'],
);

void main() {
  late _FakePostgrest server;
  late SupabaseClient client;
  late SupabaseDiscoveryRepository repository;

  setUp(() async {
    server = await _FakePostgrest.start();
    client = SupabaseClient(
      server.url,
      'anon-test',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    await client.auth.recoverSession(_sessionJson());
    repository = SupabaseDiscoveryRepository(
      client,
      const LocalFandomCatalogRepository(),
    );
  });

  tearDown(() async {
    await client.dispose();
    await server.close();
  });

  /// Sirve el perfil propio (`id=eq.uid`) o la página de candidatos pedida.
  void serveProfiles(
    List<Map<String, Object?>> candidates, {
    String viewerMode = 'both',
  }) {
    server.handlers['profiles'] = (_, uri) {
      if (uri.queryParameters['id'] == 'eq.$_uid') {
        return _ok([
          {'intent_mode': viewerMode},
        ]);
      }
      final offset = int.parse(uri.queryParameters['offset'] ?? '0');
      final limit = int.parse(uri.queryParameters['limit']!);
      return _ok(candidates.skip(offset).take(limit).toList());
    };
  }

  group('fetchCandidates', () {
    test('excluye swipeados, calcula afinidad y ordena', () async {
      serveProfiles([
        _profile('sin-comun'),
        _profile('swipeado'),
        _profile('rebelde'),
      ]);
      server.handlers['swipes'] = (_, _) => _ok([
        {'target_id': 'swipeado'},
      ]);
      final rows = [
        _fandom(_uid, 'star-wars', {'faction': 'rebel'}),
        _fandom('rebelde', 'star-wars', {'faction': 'rebel'}),
        _fandom('sin-comun', 'anime', {'main_genre': 'mecha'}),
      ];
      server.handlers['user_fandoms'] = (_, uri) => _ok([
        for (final row in rows)
          if (uri.queryParameters['user_id']!.contains('${row['user_id']}'))
            row,
      ]);

      final deck = await repository.fetchCandidates();

      expect(deck.map((c) => c.id), ['rebelde', 'sin-comun']);
      expect(deck.first.highlights.single.label, 'Ambos Rebeldes');
      expect(deck.first.fandoms.single.name, 'Star Wars');
      final query = server.to('profiles').last.uri.queryParameters;
      expect(query['onboarding_completed'], 'eq.true');
      expect(query['id'], 'neq.$_uid');
      expect(
        server.to('swipes').single.uri.queryParameters['swiper_id'],
        'eq.$_uid',
      );
    });

    test('aplica el modo del viewer y el filtro de fandom', () async {
      serveProfiles([
        _profile('a'),
        _profile('b'),
        _profile('c', mode: 'friendship'),
      ], viewerMode: 'dating');
      server.handlers['user_fandoms'] = (_, _) => _ok([
        _fandom('a', 'dnd', {'class': 'bard'}),
        _fandom('b', 'anime', {'main_genre': 'mecha'}),
        _fandom('c', 'dnd', {'class': 'bard'}),
      ]);

      final deck = await repository.fetchCandidates(
        filter: const DiscoveryFilter(fandomIds: {'dnd'}),
      );

      expect(deck.map((c) => c.id), ['a']);
      final modes = server
          .to('profiles')
          .last
          .uri
          .queryParameters['intent_mode']!;
      expect(modes, contains('dating'));
      expect(modes, contains('both'));
      expect(modes, isNot(contains('friendship')));
    });

    test('pagina swipes y perfiles hasta encontrar fichas nuevas', () async {
      const seen = SupabaseDiscoveryRepository.swipePageSize + 1;
      serveProfiles([
        for (var i = 0; i < seen; i++) _profile('visto-$i'),
        _profile('nueva'),
      ]);
      server.handlers['swipes'] = (_, uri) {
        final offset = int.parse(uri.queryParameters['offset'] ?? '0');
        final limit = int.parse(uri.queryParameters['limit']!);
        return _ok([
          for (var i = offset; i < seen && i < offset + limit; i++)
            {'target_id': 'visto-$i'},
        ]);
      };

      final deck = await repository.fetchCandidates();

      expect(deck.map((c) => c.id), ['nueva']);
      expect(server.to('swipes'), hasLength(2));
    });

    test('traduce los errores de PostgREST', () async {
      server.handlers['swipes'] = (_, _) =>
          (status: 403, body: {'code': '42501', 'message': 'denied'});
      await expectLater(
        repository.fetchCandidates(),
        throwsA(isA<DiscoveryRepositoryException>()),
      );
    });
  });

  group('recordSwipe', () {
    _Reply created(String _, Uri _) => (status: 201, body: null);

    test('pass inserta sin upsert ni consultar matches', () async {
      server.handlers['swipes'] = created;
      final outcome = await repository.recordSwipe(
        candidate: _candidate(_lowId),
        direction: SwipeDirection.pass,
      );
      expect(outcome.isMatch, isFalse);
      final insert = server.to('swipes').single;
      expect(insert.method, 'POST');
      expect(insert.uri.queryParameters, isNot(contains('on_conflict')));
      expect(jsonDecode(insert.body), {
        'swiper_id': _uid,
        'target_id': _lowId,
        'direction': 'pass',
      });
      expect(server.to('matches'), isEmpty);
    });

    test('like/super devuelven el matchId real en orden canónico', () async {
      server.handlers['swipes'] = created;
      server.handlers['matches'] = (_, _) => _ok([
        {'id': 'match-real'},
      ]);
      for (final (id, userA, userB) in [
        (_lowId, _lowId, _uid),
        (_highId, _uid, _highId),
      ]) {
        final outcome = await repository.recordSwipe(
          candidate: _candidate(id),
          direction: SwipeDirection.superLike,
        );
        expect(outcome.isMatch, isTrue);
        expect(outcome.matchId, 'match-real');
        expect(outcome.suggestedIcebreakers, ['Hola']);
        final query = server.to('matches').last.uri.queryParameters;
        expect(query['user_a'], 'eq.$userA');
        expect(query['user_b'], 'eq.$userB');
      }
      expect(server.to('swipes').last.body, contains('"super"'));
    });

    test('like sin reciprocidad no es match', () async {
      server.handlers['swipes'] = created;
      final outcome = await repository.recordSwipe(
        candidate: _candidate(_lowId),
        direction: SwipeDirection.like,
      );
      expect(outcome.isMatch, isFalse);
      expect(outcome.matchId, isNull);
    });

    test('23505 es idempotente y sigue detectando el match', () async {
      server.handlers['swipes'] = (_, _) =>
          (status: 409, body: {'code': '23505', 'message': 'duplicate key'});
      server.handlers['matches'] = (_, _) => _ok([
        {'id': 'match-real'},
      ]);
      final outcome = await repository.recordSwipe(
        candidate: _candidate(_lowId),
        direction: SwipeDirection.like,
      );
      expect(outcome.matchId, 'match-real');
    });

    test('23505 sin fila en matches (swipe previo pass/unmatch) devuelve isMatch=false', () async {
      server.handlers['swipes'] = (_, _) =>
          (status: 409, body: {'code': '23505', 'message': 'duplicate key'});
      server.handlers['matches'] = (_, _) => _ok(const []);
      final outcome = await repository.recordSwipe(
        candidate: _candidate(_lowId),
        direction: SwipeDirection.like,
      );
      expect(outcome.isMatch, isFalse);
      expect(outcome.matchId, isNull);
    });

    test('otros errores se propagan como excepción de dominio', () async {
      server.handlers['swipes'] = (_, _) =>
          (status: 403, body: {'code': '42501', 'message': 'denied'});
      await expectLater(
        repository.recordSwipe(
          candidate: _candidate(_lowId),
          direction: SwipeDirection.like,
        ),
        throwsA(isA<DiscoveryRepositoryException>()),
      );
    });
  });

  test('sin sesión exige iniciar sesión', () async {
    final anonymous = SupabaseClient(
      server.url,
      'anon-test',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    addTearDown(anonymous.dispose);
    final repo = SupabaseDiscoveryRepository(
      anonymous,
      const LocalFandomCatalogRepository(),
    );
    await expectLater(
      repo.fetchCandidates(),
      throwsA(isA<DiscoveryRepositoryException>()),
    );
    expect(server.requests, isEmpty);
  });
}
