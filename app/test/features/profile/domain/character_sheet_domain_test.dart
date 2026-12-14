import 'dart:convert';
import 'dart:typed_data';

import 'package:fandom_match/features/profile/data/local_fandom_catalog_data.dart';
import 'package:fandom_match/features/profile/data/profile_repository.dart';
import 'package:fandom_match/features/profile/domain/avatar_upload_policy.dart';
import 'package:fandom_match/features/profile/domain/character_sheet_draft.dart';
import 'package:fandom_match/features/profile/domain/fandom_catalog.dart';
import 'package:fandom_match/features/profile/domain/intent_mode.dart';
import 'package:fandom_match/features/profile/domain/selected_fandom_config.dart';
import 'package:flutter_test/flutter_test.dart';

final catalog = LocalFandomCatalogData.catalog;

const validFandoms = [
  SelectedFandomConfig(
    fandomId: 'harry-potter',
    selectedAttributes: {'house': 'gryffindor', 'role': 'auror'},
  ),
];

CharacterSheetDraft validDraft({
  String displayName = 'Rhea',
  int? age = 29,
  String city = 'Sevilla',
  String bio = 'Fan del rol.',
  List<SelectedFandomConfig> fandoms = validFandoms,
}) {
  return CharacterSheetDraft(
    displayName: displayName,
    age: age,
    city: city,
    bio: bio,
    intentMode: IntentMode.dating,
    selectedFandoms: fandoms,
  );
}

Set<CharacterSheetField> fieldsOf(CharacterSheetDraft draft) =>
    draft.validate(catalog).map((issue) => issue.field).toSet();

void main() {
  group('Catálogo local (seed.sql)', () {
    test('contiene las 8 sagas ordenadas con 2 atributos cada una', () {
      expect(catalog.map((f) => f.slug).toList(), [
        'harry-potter',
        'star-wars',
        'lotr',
        'pokemon',
        'dnd',
        'anime',
        'videogames',
        'marvel-dc',
      ]);
      for (final fandom in catalog) {
        expect(fandom.attributes, hasLength(2), reason: fandom.slug);
        expect(fandom.attributes.first.sortOrder, 1);
        for (final attribute in fandom.attributes) {
          expect(attribute.options, isNotEmpty);
          expect(attribute.matchRules, isNotEmpty);
        }
      }
      final hp = catalog.byId('harry-potter')!;
      expect(hp.icon, '⚡');
      expect(hp.accentColorValue, 0xFF7F0909);
      expect(
        hp.attributeFor('house')!.optionFor('gryffindor')!.label,
        'Gryffindor',
      );
    });
  });

  group('Parseo JSON defensivo del catálogo', () {
    test('acepta options/match_rules como String JSON y descarta basura', () {
      final rows = [
        {
          'id': 'f2',
          'slug': 'b',
          'name': 'B',
          'icon': '🅱️',
          'accent_color': 'no-es-color',
          'sort_order': 2,
          'fandom_attributes': <Object?>[],
        },
        {
          'id': 'f1',
          'slug': 'a',
          'name': 'A',
          'icon': '🅰️',
          'accent_color': '#00FF00',
          'sort_order': '1',
          'fandom_attributes': [
            {
              'id': 'x2',
              'fandom_id': 'f1',
              'key': 'second',
              'label': 'Segundo',
              'sort_order': 2,
              'options': null,
              'match_rules': 'no-json',
            },
            {
              'id': 'x1',
              'fandom_id': 'f1',
              'key': 'first',
              'label': 'Primero',
              'sort_order': 1,
              'options': jsonEncode([
                {'value': 'v1', 'label': 'Valor 1', 'emoji': '1️⃣'},
                {'label': 'sin valor'},
                'basura',
              ]),
              'match_rules': [
                {
                  'type': 'clash',
                  'values': ['v1', 'v2'],
                  'badge_label': 'Choque',
                  'icebreaker': '¿?',
                },
                {
                  'type': 'desconocido',
                  'values': ['a', 'b'],
                },
                {
                  'type': 'affinity',
                  'values': ['solo-uno'],
                },
              ],
            },
          ],
        },
        'fila-invalida',
      ];

      final parsed = FandomCatalogItem.listFromJson(rows);
      expect(parsed.map((f) => f.id), ['f1', 'f2']);
      expect(parsed.first.accentColorValue, 0xFF00FF00);
      expect(parsed.last.accentColorValue, kDefaultAccentColorValue);

      final attrs = parsed.first.attributes;
      expect(attrs.map((a) => a.key), ['first', 'second']);
      expect(attrs.first.options, hasLength(1));
      expect(attrs.first.options.single.color, isNull);
      expect(attrs.first.matchRules, hasLength(1));
      final rule = attrs.first.matchRules.single;
      expect(rule.type, FandomMatchRuleType.clash);
      expect(rule.appliesTo('v2', 'v1'), isTrue);
      expect(rule.appliesTo('v1', 'v1'), isFalse);
      expect(attrs.last.options, isEmpty);
      expect(attrs.last.matchRules, isEmpty);
    });

    test('parseHexColor soporta #RRGGBB, RRGGBB, #AARRGGBB y fallback', () {
      expect(parseHexColor('#FFE81F'), 0xFFFFE81F);
      expect(parseHexColor('ffe81f'), 0xFFFFE81F);
      expect(parseHexColor('#80FFE81F'), 0x80FFE81F);
      expect(parseHexColor('#123', fallback: 1), 1);
      expect(parseHexColor(null, fallback: 2), 2);
    });
  });

  group('CharacterSheetDraft', () {
    test('una ficha completa es válida', () {
      expect(validDraft().validate(catalog), isEmpty);
      expect(validDraft().isValid(catalog), isTrue);
    });

    test('nombre obligatorio de 2 a 40 caracteres tras trim', () {
      expect(
        fieldsOf(validDraft(displayName: '   ')),
        contains(CharacterSheetField.displayName),
      );
      expect(
        fieldsOf(validDraft(displayName: ' A ')),
        contains(CharacterSheetField.displayName),
      );
      expect(
        fieldsOf(validDraft(displayName: 'x' * 41)),
        contains(CharacterSheetField.displayName),
      );
      expect(validDraft(displayName: '  Al  ').validate(catalog), isEmpty);
      expect(validDraft(displayName: 'x' * 40).validate(catalog), isEmpty);
    });

    test('edad obligatoria entre 18 y 120', () {
      expect(fieldsOf(validDraft(age: null)), {CharacterSheetField.age});
      expect(fieldsOf(validDraft(age: 17)), {CharacterSheetField.age});
      expect(fieldsOf(validDraft(age: 121)), {CharacterSheetField.age});
      expect(validDraft(age: 18).validate(catalog), isEmpty);
      expect(validDraft(age: 120).validate(catalog), isEmpty);
      expect(CharacterSheetRules.validateAgeText('abc'), isNotNull);
      expect(CharacterSheetRules.validateAgeText(''), isNotNull);
      expect(CharacterSheetRules.validateAgeText(' 30 '), isNull);
    });

    test('ciudad obligatoria de 2 a 60 caracteres', () {
      expect(fieldsOf(validDraft(city: '')), {CharacterSheetField.city});
      expect(fieldsOf(validDraft(city: 'B')), {CharacterSheetField.city});
      expect(fieldsOf(validDraft(city: 'x' * 61)), {CharacterSheetField.city});
      expect(validDraft(city: 'x' * 60).validate(catalog), isEmpty);
    });

    test('bio opcional con máximo 500 caracteres', () {
      expect(validDraft(bio: '').validate(catalog), isEmpty);
      expect(validDraft(bio: 'x' * 500).validate(catalog), isEmpty);
      expect(fieldsOf(validDraft(bio: 'x' * 501)), {CharacterSheetField.bio});
    });

    test('exige entre 1 y 5 fandoms sin repetir y existentes', () {
      expect(fieldsOf(validDraft(fandoms: const [])), {
        CharacterSheetField.fandoms,
      });

      List<SelectedFandomConfig> pick(int n) => [
        for (final fandom in catalog.take(n))
          SelectedFandomConfig(
            fandomId: fandom.id,
            selectedAttributes: {
              fandom.attributes.first.key:
                  fandom.attributes.first.options.first.value,
            },
          ),
      ];
      expect(validDraft(fandoms: pick(5)).validate(catalog), isEmpty);
      expect(fieldsOf(validDraft(fandoms: pick(6))), {
        CharacterSheetField.fandoms,
      });

      expect(
        fieldsOf(validDraft(fandoms: [...validFandoms, ...validFandoms])),
        {CharacterSheetField.fandoms},
      );
      expect(
        fieldsOf(
          validDraft(
            fandoms: const [SelectedFandomConfig(fandomId: 'no-existe')],
          ),
        ),
        {CharacterSheetField.fandoms},
      );
    });

    test('exige 1 o 2 atributos válidos por fandom', () {
      Set<CharacterSheetField> withAttrs(Map<String, String> attrs) => fieldsOf(
        validDraft(
          fandoms: [
            SelectedFandomConfig(
              fandomId: 'star-wars',
              selectedAttributes: attrs,
            ),
          ],
        ),
      );

      expect(withAttrs({}), {CharacterSheetField.attributes});
      expect(withAttrs({'faction': 'jedi'}), isEmpty);
      expect(
        withAttrs({'faction': 'jedi', 'lightsaber_color': 'green'}),
        isEmpty,
      );
      expect(withAttrs({'faction': 'hobbit'}), {
        CharacterSheetField.attributes,
      });
      expect(withAttrs({'house': 'gryffindor'}), {
        CharacterSheetField.attributes,
      });
      expect(
        withAttrs({
          'faction': 'jedi',
          'lightsaber_color': 'green',
          'extra': 'x',
        }),
        {CharacterSheetField.attributes},
      );
    });

    test('ensureValid lanza CharacterSheetValidationException', () {
      expect(
        () => validDraft(age: 12).ensureValid(catalog),
        throwsA(isA<CharacterSheetValidationException>()),
      );
    });

    test('toProfileRow respeta RLS (is_demo=false) y marca onboarding', () {
      final row = validDraft(displayName: '  Rhea ').toProfileRow('uid-1');
      expect(row['id'], 'uid-1');
      expect(row['display_name'], 'Rhea');
      expect(row['intent_mode'], 'dating');
      expect(row['is_demo'], isFalse);
      expect(row['onboarding_completed'], isTrue);
    });
  });

  group('SelectedFandomConfig', () {
    test('mapea valores crudos a etiquetas legibles para FandomBadge', () {
      const selection = SelectedFandomConfig(
        fandomId: 'harry-potter',
        // Orden inverso a propósito: se respeta el sort_order del catálogo.
        selectedAttributes: {'role': 'auror', 'house': 'gryffindor'},
      );
      final summary = selection.toFandomSummary(catalog.byId('harry-potter')!);
      expect(summary.badgeLabel, 'Harry Potter · Gryffindor · Auror');
      expect(summary.emoji, '⚡');
      expect(summary.accentColorValue, 0xFF7F0909);
    });

    test('ignora valores desconocidos y parsea filas de user_fandoms', () {
      final selection = SelectedFandomConfig.fromJson({
        'fandom_id': 'star-wars',
        'attributes': {'faction': 'sith', 'lightsaber_color': 'arcoiris'},
        'sort_order': 3,
      });
      expect(selection.sortOrder, 3);
      expect(
        selection.toFandomSummary(catalog.byId('star-wars')!).badgeLabel,
        'Star Wars · Sith',
      );
      expect(selection.toUserFandomRow('u1'), {
        'user_id': 'u1',
        'fandom_id': 'star-wars',
        'attributes': {'faction': 'sith', 'lightsaber_color': 'arcoiris'},
        'sort_order': 3,
      });
    });

    test('withAttribute añade y elimina claves', () {
      const base = SelectedFandomConfig(fandomId: 'anime');
      final added = base.withAttribute('audio_pref', 'sub');
      expect(added.selectedAttributes, {'audio_pref': 'sub'});
      expect(
        added.withAttribute('audio_pref', null).selectedAttributes,
        isEmpty,
      );
    });
  });

  group('Sincronización de user_fandoms', () {
    test('fandomIdsToRemove devuelve solo los retirados', () {
      expect(
        fandomIdsToRemove(
          existing: ['a', 'b', 'c', 'd', 'e'],
          next: ['a', 'c', 'f'],
        ),
        unorderedEquals(['b', 'd', 'e']),
      );
      expect(fandomIdsToRemove(existing: const [], next: ['a']), isEmpty);
    });
  });

  group('AvatarUploadPolicy', () {
    test('limita tamaño a 5 MiB y tipos jpeg/png/webp', () {
      expect(
        AvatarUploadPolicy.validate(sizeBytes: 1024, mimeType: 'image/png'),
        isNull,
      );
      expect(
        AvatarUploadPolicy.validate(
          sizeBytes: AvatarUploadPolicy.maxBytes,
          mimeType: 'image/jpeg',
          fileExtension: 'JPEG',
        ),
        isNull,
      );
      expect(
        AvatarUploadPolicy.validate(
          sizeBytes: AvatarUploadPolicy.maxBytes + 1,
          mimeType: 'image/jpeg',
        ),
        isNotNull,
      );
      expect(
        AvatarUploadPolicy.validate(sizeBytes: 10, mimeType: 'image/gif'),
        isNotNull,
      );
      expect(
        AvatarUploadPolicy.validate(sizeBytes: 0, mimeType: 'image/png'),
        isNotNull,
      );
      expect(
        AvatarUploadPolicy.validate(
          sizeBytes: 10,
          mimeType: 'image/png',
          fileExtension: 'jpg',
        ),
        isNotNull,
      );
      expect(AvatarUploadPolicy.extensionFromFileName('Foto.WEBP'), 'webp');
      expect(AvatarUploadPolicy.extensionFromFileName('sin_extension'), '');
      expect(AvatarUploadPolicy.extensionForMimeType('image/jpeg'), 'jpg');
    });

    test(
      'resolveFormat detecta magic bytes en Web (mimeType vacío / sin extensión) y bloquea GIF renombrado a .jpg',
      () {
        final pngHeader = Uint8List.fromList([
          0x89,
          0x50,
          0x4E,
          0x47,
          0x0D,
          0x0A,
          0x1A,
          0x0A,
          0x00,
        ]);
        final jpegHeader = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 0x00]);
        final webpHeader = Uint8List.fromList([
          0x52,
          0x49,
          0x46,
          0x46,
          0x24,
          0x00,
          0x00,
          0x00,
          0x57,
          0x45,
          0x42,
          0x50,
        ]);
        final gifDisguisedAsJpg = Uint8List.fromList([
          0x47,
          0x49,
          0x46,
          0x38,
          0x39,
          0x61,
        ]);

        // Caso Flutter Web: blob sin extensión y mimeType ""
        final resolvedPng = AvatarUploadPolicy.resolveFormat(
          bytes: pngHeader,
          platformMimeType: '',
          fileName: 'blob_12345',
        );
        expect(resolvedPng.mimeType, 'image/png');
        expect(resolvedPng.fileExtension, 'png');
        expect(
          AvatarUploadPolicy.validate(
            sizeBytes: pngHeader.length,
            mimeType: resolvedPng.mimeType,
            fileExtension: resolvedPng.fileExtension,
            bytes: pngHeader,
          ),
          isNull,
        );

        // JPEG renombrado como .png -> usa formato real JPEG
        final resolvedJpeg = AvatarUploadPolicy.resolveFormat(
          bytes: jpegHeader,
          platformMimeType: 'image/jpeg',
          fileName: 'avatar.png',
        );
        expect(resolvedJpeg.mimeType, 'image/jpeg');
        expect(resolvedJpeg.fileExtension, 'jpg');

        // WEBP detectado por cabecera RIFF..WEBP
        final resolvedWebp = AvatarUploadPolicy.resolveFormat(
          bytes: webpHeader,
          platformMimeType: null,
          fileName: 'upload',
        );
        expect(resolvedWebp.mimeType, 'image/webp');
        expect(resolvedWebp.fileExtension, 'webp');

        // GIF renombrado a .jpg -> rechazado
        final resolvedGif = AvatarUploadPolicy.resolveFormat(
          bytes: gifDisguisedAsJpg,
          platformMimeType: null,
          fileName: 'trampa.jpg',
        );
        expect(
          AvatarUploadPolicy.validate(
            sizeBytes: gifDisguisedAsJpg.length,
            mimeType: resolvedGif.mimeType,
            fileExtension: resolvedGif.fileExtension,
            bytes: gifDisguisedAsJpg,
          ),
          isNotNull,
        );
      },
    );
  });

  group('LocalProfileRepository', () {
    test('aísla las fichas guardadas por userId entre sesiones', () async {
      String? activeUid = 'user-a';
      final repo = LocalProfileRepository(
        initialDraft: null,
        userIdResolver: () => activeUid,
      );

      await repo.saveCharacterSheet(validDraft(displayName: 'Ficha A'));
      expect((await repo.fetchCurrentProfile())?.displayName, 'Ficha A');

      activeUid = 'user-b';
      expect(await repo.fetchCurrentProfile(), isNull);

      await repo.saveCharacterSheet(validDraft(displayName: 'Ficha B'));
      expect((await repo.fetchCurrentProfile())?.displayName, 'Ficha B');

      activeUid = 'user-a';
      expect((await repo.fetchCurrentProfile())?.displayName, 'Ficha A');
    });
    test('expone la ficha de ejemplo con etiquetas legibles', () async {
      final repo = LocalProfileRepository();
      final sample = repo.getSampleProfile();
      expect(sample.displayName, 'Alex Nova');
      expect(
        sample.fandoms.map((f) => f.badgeLabel),
        contains('Star Wars · Rebelde · Azul'),
      );
      expect((await repo.fetchCurrentProfile())!.age, 27);
    });

    test('guarda en memoria y rechaza fichas inválidas', () async {
      final repo = LocalProfileRepository(initialDraft: null);
      expect(await repo.fetchCurrentSheet(), isNull);

      await expectLater(
        repo.saveCharacterSheet(validDraft(age: 15)),
        throwsA(isA<CharacterSheetValidationException>()),
      );

      final saved = await repo.saveCharacterSheet(validDraft());
      expect(
        saved.fandoms.single.badgeLabel,
        'Harry Potter · Gryffindor · Auror',
      );
      expect(repo.savedDraft!.displayName, 'Rhea');
      expect((await repo.fetchCurrentProfile())!.city, 'Sevilla');
    });

    test('uploadAvatar devuelve data URI y valida tamaño/mime', () async {
      final repo = LocalProfileRepository();
      final url = await repo.uploadAvatar(
        bytes: Uint8List.fromList([1, 2, 3]),
        fileExtension: 'png',
        mimeType: 'image/png',
      );
      expect(url, startsWith('data:image/png;base64,'));
      expect(UriData.parse(url).contentAsBytes(), [1, 2, 3]);

      await expectLater(
        repo.uploadAvatar(
          bytes: Uint8List(AvatarUploadPolicy.maxBytes + 1),
          fileExtension: 'png',
          mimeType: 'image/png',
        ),
        throwsA(isA<ProfileRepositoryException>()),
      );
      await expectLater(
        repo.uploadAvatar(
          bytes: Uint8List.fromList([1]),
          fileExtension: 'gif',
          mimeType: 'image/gif',
        ),
        throwsA(isA<ProfileRepositoryException>()),
      );
    });
  });
}
