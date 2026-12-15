import 'package:fandom_match/features/discovery/domain/affinity_engine.dart';
import 'package:fandom_match/features/discovery/domain/affinity_tag.dart';
import 'package:fandom_match/features/profile/data/local_fandom_catalog_data.dart';
import 'package:fandom_match/features/profile/domain/fandom_catalog.dart';
import 'package:fandom_match/features/profile/domain/selected_fandom_config.dart';
import 'package:flutter_test/flutter_test.dart';

SelectedFandomConfig _pick(
  String fandomId, [
  Map<String, String> attributes = const {},
]) => SelectedFandomConfig(fandomId: fandomId, selectedAttributes: attributes);

void main() {
  const engine = AffinityEngine();
  final catalog = LocalFandomCatalogData.catalog;

  AffinityResult evaluate(
    List<SelectedFandomConfig> viewer,
    List<SelectedFandomConfig> candidate, {
    List<FandomCatalogItem>? withCatalog,
  }) => engine.evaluate(
    viewerFandoms: viewer,
    candidateFandoms: candidate,
    catalog: withCatalog ?? catalog,
  );

  List<String> labels(AffinityResult result) => [
    for (final tag in result.highlights) tag.label,
  ];

  test('coincidencia exacta genera afinidad con emoji de la opción', () {
    final result = evaluate(
      [
        _pick('star-wars', {'faction': 'rebel'}),
      ],
      [
        _pick('star-wars', {'faction': 'rebel'}),
      ],
    );
    final tag = result.highlights.single;
    expect(tag.label, 'Ambos Rebeldes');
    expect(tag.type, AffinityTagType.affinity);
    expect(tag.emoji, '✊');
    expect(result.icebreakers.first, startsWith('¡Por la Rebelión!'));
    expect(result.sharedFandomSlugs, ['star-wars']);
  });

  test('duelo asimétrico se detecta igual en ambos órdenes', () {
    final gryffindor = [
      _pick('harry-potter', {'house': 'gryffindor'}),
    ];
    final slytherin = [
      _pick('harry-potter', {'house': 'slytherin'}),
    ];
    final forward = evaluate(gryffindor, slytherin);
    final backward = evaluate(slytherin, gryffindor);
    for (final result in [forward, backward]) {
      expect(result.highlights.single.label, 'Duelo: Gryffindor vs. Slytherin');
      expect(result.highlights.single.type, AffinityTagType.duel);
      expect(result.highlights.single.emoji, '⚔️');
    }
    expect(forward.compatibilityPercent, backward.compatibilityPercent);
    expect(forward.icebreakers, backward.icebreakers);
  });

  test('duelo simétrico entre valores iguales', () {
    final seeker = [
      _pick('harry-potter', {'role': 'seeker'}),
    ];
    final tag = evaluate(seeker, seeker).highlights.single;
    expect(tag.label, 'Rivales en el Quidditch');
    expect(tag.type, AffinityTagType.duel);
  });

  test('fandom compartido sin regla usa etiqueta de respaldo', () {
    final result = evaluate(
      [
        _pick('dnd', {'class': 'bard'}),
      ],
      [
        _pick('dnd', {'class': 'cleric'}),
      ],
    );
    final tag = result.highlights.single;
    expect(tag.label, 'Ambos fans de Dungeons & Dragons');
    expect(tag.type, AffinityTagType.affinity);
    expect(tag.emoji, '🎲');
    expect(result.icebreakers, hasLength(3));
    expect(result.icebreakers, everyElement(contains('Dungeons & Dragons')));
  });

  test('sin fandoms comunes: sin highlights, 35..55 y universos ajenos', () {
    final result = evaluate([_pick('dnd')], [_pick('anime'), _pick('lotr')]);
    expect(result.highlights, isEmpty);
    expect(result.sharedFandomSlugs, isEmpty);
    expect(result.compatibilityPercent, inInclusiveRange(35, 55));
    expect(result.icebreakers[0], contains('Anime'));
    expect(result.icebreakers[1], contains('El Señor de los Anillos'));
  });

  test('fichas vacías o desconocidas no fallan y dan 3 rompehielos', () {
    final result = evaluate(const [], [_pick('no-existe')]);
    expect(result.compatibilityPercent, 35);
    expect(result.icebreakers.toSet(), hasLength(3));
  });

  test('mejor afinidad y mejor duelo van primero, con máximo de 4', () {
    // 3 afinidades antes de llegar al único duelo (Jedi/Sith del final).
    final result = evaluate(
      [
        _pick('harry-potter', {'house': 'gryffindor', 'role': 'auror'}),
        _pick('dnd', {'class': 'bard', 'alignment': 'chaotic_good'}),
        _pick('star-wars', {'faction': 'jedi', 'lightsaber_color': 'blue'}),
      ],
      [
        _pick('harry-potter', {'house': 'hufflepuff', 'role': 'potioneer'}),
        _pick('dnd', {'class': 'bard', 'alignment': 'chaotic_good'}),
        _pick('star-wars', {'faction': 'sith', 'lightsaber_color': 'green'}),
      ],
    );
    expect(labels(result), [
      'Dúo de bardos', // coincidencia exacta antes que complementarias
      'Choque: Jedi vs. Sith',
      'Corazones leales',
      'Dúo del Ministerio',
    ]);
  });

  test('etiquetas de respaldo van detrás de las reglas específicas', () {
    final result = evaluate(
      [
        _pick('dnd', {'class': 'bard'}),
        _pick('star-wars', {'faction': 'rebel'}),
      ],
      [
        _pick('dnd', {'class': 'cleric'}),
        _pick('star-wars', {'faction': 'empire'}),
      ],
    );
    expect(labels(result), [
      'Choque: Rebelión vs. Imperio',
      'Ambos fans de Dungeons & Dragons',
    ]);
  });

  test('selecciones repetidas del mismo fandom no duplican nada', () {
    final rebel = _pick('star-wars', {'faction': 'rebel'});
    final single = evaluate([rebel], [rebel]);
    final repeated = evaluate([rebel, rebel], [rebel, rebel]);
    expect(labels(repeated), ['Ambos Rebeldes']);
    expect(repeated.compatibilityPercent, single.compatibilityPercent);
  });

  test('compatibilidad monótona: nada < fandom < duelo < afinidad', () {
    int score(Map<String, String> viewer, Map<String, String> candidate) =>
        evaluate(
          [_pick('star-wars', viewer)],
          [_pick('star-wars', candidate)],
        ).compatibilityPercent;

    final none = evaluate(
      [_pick('star-wars')],
      [
        for (final item in catalog)
          if (item.slug != 'star-wars') _pick(item.slug),
      ],
    ).compatibilityPercent;
    final sharedOnly = score({'faction': 'rebel'}, {'faction': 'sith'});
    final clash = score({'faction': 'jedi'}, {'faction': 'sith'});
    final affinity = score({'faction': 'jedi'}, {'faction': 'jedi'});
    expect(none, inInclusiveRange(35, 55));
    expect(sharedOnly, greaterThan(none));
    expect(clash, greaterThan(sharedOnly));
    expect(affinity, greaterThan(clash));
  });

  test('compatibilidad acotada a 99 y 3 rompehielos en cualquier caso', () {
    final everything = [
      for (final fandom in catalog)
        _pick(fandom.slug, {
          for (final attribute in fandom.attributes)
            attribute.key: attribute.options.first.value,
        }),
    ];
    final full = evaluate(everything, everything);
    expect(full.compatibilityPercent, 99);
    expect(full.highlights, hasLength(AffinityEngine.maxHighlights));
    expect(labels(full).toSet(), hasLength(full.highlights.length));

    for (final viewer in everything) {
      for (final candidate in everything) {
        final result = evaluate([viewer], [candidate]);
        expect(
          result.compatibilityPercent,
          viewer.fandomId == candidate.fandomId
              ? inInclusiveRange(40, 99)
              : inInclusiveRange(35, 55),
        );
        expect(result.icebreakers, hasLength(3));
        expect(result.icebreakers.toSet(), hasLength(3));
      }
    }
  });

  test('resuelve fandoms por id (UUID) y por slug indistintamente', () {
    final base = catalog.firstWhere((item) => item.slug == 'star-wars');
    const uuid = '11111111-1111-4111-8111-111111111111';
    final remoteCatalog = [
      FandomCatalogItem(
        id: uuid,
        slug: base.slug,
        name: base.name,
        icon: base.icon,
        accentColor: base.accentColor,
        sortOrder: base.sortOrder,
        attributes: base.attributes,
      ),
    ];
    final result = evaluate(
      [
        _pick(uuid, {'faction': 'rebel'}),
      ],
      [
        _pick('star-wars', {'faction': 'rebel'}),
      ],
      withCatalog: remoteCatalog,
    );
    expect(labels(result), ['Ambos Rebeldes']);
    expect(result.sharedFandomSlugs, ['star-wars']);
  });
}
