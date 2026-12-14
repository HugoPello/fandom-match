import 'package:fandom_match/core/config/env.dart';
import 'package:fandom_match/features/profile/domain/fandom_summary.dart';
import 'package:fandom_match/features/profile/domain/intent_mode.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Env.validate', () {
    test('rechaza cadenas vacías y placeholders de .env.example', () {
      expect(Env.validate(url: '', key: ''), isFalse);
      expect(
        Env.validate(
          url: 'https://your-project-ref.supabase.co',
          key: 'your-anon-key-here',
        ),
        isFalse,
      );
      expect(
        Env.validate(
          url: 'https://abc123.supabase.co',
          key: '<placeholder-key>',
        ),
        isFalse,
      );
    });

    test('rechaza esquemas no HTTP/HTTPS y claves secretas de servidor', () {
      expect(
        Env.validate(
          url: 'ftp://abc123.supabase.co',
          key: 'sb_publishable_valid_123',
        ),
        isFalse,
      );
      expect(
        Env.validate(
          url: 'https://abc123.supabase.co',
          key: 'sb_secret_never_in_client',
        ),
        isFalse,
      );
      expect(
        Env.validate(
          url: 'https://abc123.supabase.co',
          key: 'jwt-with-service_role-claim',
        ),
        isFalse,
      );
    });

    test('acepta URLs válidas con claves publishable o JWT anon', () {
      expect(
        Env.validate(
          url: 'https://abc123.supabase.co',
          key: 'sb_publishable_test_token_123',
        ),
        isTrue,
      );
      expect(
        Env.validate(
          url: 'http://127.0.0.1:54321',
          key: 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.anon.sig',
        ),
        isTrue,
      );
    });
  });

  group('IntentMode', () {
    test('mapea valores alineados con el CHECK SQL de profiles', () {
      expect(IntentMode.fromValue('dating'), IntentMode.dating);
      expect(IntentMode.fromValue('friendship'), IntentMode.friendship);
      expect(IntentMode.fromValue('both'), IntentMode.both);
      expect(IntentMode.fromValue('unknown'), IntentMode.both);
    });
  });

  group('FandomSummary.badgeLabel', () {
    test('formatea fandom con y sin atributos', () {
      const withAttrs = FandomSummary(
        id: '1',
        slug: 'harry-potter',
        name: 'Harry Potter',
        emoji: '⚡',
        accentColorValue: 0xFF8B5CF6,
        attributes: {'house': 'Gryffindor', 'role': 'Auror'},
      );
      const withoutAttrs = FandomSummary(
        id: '2',
        slug: 'anime',
        name: 'Anime',
        emoji: '🎌',
        accentColorValue: 0xFFEC4899,
        attributes: {},
      );

      expect(withAttrs.badgeLabel, 'Harry Potter · Gryffindor · Auror');
      expect(withoutAttrs.badgeLabel, 'Anime');
    });
  });
}
