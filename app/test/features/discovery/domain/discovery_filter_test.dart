import 'package:fandom_match/features/discovery/domain/affinity_tag.dart';
import 'package:fandom_match/features/discovery/domain/discovery_filter.dart';
import 'package:fandom_match/features/discovery/domain/swipe_models.dart';
import 'package:fandom_match/features/profile/domain/fandom_summary.dart';
import 'package:fandom_match/features/profile/domain/intent_mode.dart';
import 'package:flutter_test/flutter_test.dart';

CandidateProfile _candidate({
  IntentMode mode = IntentMode.both,
  List<String> slugs = const ['star-wars'],
}) => CandidateProfile(
  id: 'c1',
  displayName: 'Test',
  age: 30,
  city: 'Madrid',
  bio: '',
  intentMode: mode,
  compatibilityPercent: 50,
  avatarUrl: 'https://example.com/a.png',
  isDemo: true,
  fandoms: [
    for (final slug in slugs)
      FandomSummary(
        id: 'uuid-$slug',
        slug: slug,
        name: slug,
        emoji: '',
        accentColorValue: 0,
        attributes: const {},
      ),
  ],
  highlights: const [],
);

void main() {
  const dating = IntentMode.dating;
  const friendship = IntentMode.friendship;
  const both = IntentMode.both;

  test('filtro explícito de modo acepta el modo elegido y «Ambos»', () {
    const expected = {
      dating: {dating, both},
      friendship: {friendship, both},
      both: {dating, friendship, both},
    };
    for (final MapEntry(key: mode, value: accepted) in expected.entries) {
      final filter = DiscoveryFilter(intentMode: mode);
      for (final candidateMode in IntentMode.values) {
        expect(
          filter.matches(_candidate(mode: candidateMode)),
          accepted.contains(candidateMode),
          reason: '$mode vs $candidateMode',
        );
      }
    }
  });

  test('sin filtro de modo manda la compatibilidad con el viewer', () {
    const filter = DiscoveryFilter.empty;
    expect(filter.matchesIntentMode(friendship, viewerMode: dating), isFalse);
    expect(filter.matchesIntentMode(both, viewerMode: dating), isTrue);
    expect(filter.matchesIntentMode(friendship), isTrue);
    expect(
      const DiscoveryFilter(intentMode: friendship)
          .matchesIntentMode(friendship, viewerMode: dating),
      isTrue,
    );
  });

  test('filtra por 1..N fandoms aceptando id o slug', () {
    final candidate = _candidate(slugs: ['star-wars', 'dnd']);
    bool matches(Set<String> ids) =>
        DiscoveryFilter(fandomIds: ids).matches(candidate);
    expect(matches({}), isTrue);
    expect(matches({'star-wars'}), isTrue);
    expect(matches({'uuid-dnd'}), isTrue);
    expect(matches({'anime', 'dnd'}), isTrue);
    expect(matches({'anime', 'lotr'}), isFalse);
  });

  test('modo y fandom se combinan con Y lógico', () {
    const filter = DiscoveryFilter(fandomIds: {'dnd'}, intentMode: dating);
    expect(filter.matches(_candidate(mode: dating, slugs: ['dnd'])), isTrue);
    expect(filter.matches(_candidate(mode: dating)), isFalse);
    expect(
      filter.matches(_candidate(mode: friendship, slugs: ['dnd'])),
      isFalse,
    );
  });

  test('contadores, copyWith e igualdad por valor', () {
    expect(DiscoveryFilter.empty.hasActiveFilters, isFalse);
    expect(DiscoveryFilter.empty.activeFilterCount, 0);
    const filter = DiscoveryFilter(fandomIds: {'a', 'b'}, intentMode: both);
    expect(filter.hasActiveFilters, isTrue);
    expect(filter.activeFilterCount, 2);
    expect(filter.copyWith(clearIntentMode: true).activeFilterCount, 1);
    expect(
      filter.copyWith(fandomIds: {}),
      const DiscoveryFilter(intentMode: both),
    );
    const reordered = DiscoveryFilter(fandomIds: {'b', 'a'}, intentMode: both);
    expect(reordered, filter);
    expect(reordered.hashCode, filter.hashCode);
  });

  test('SwipeDirection.dbValue coincide con el CHECK de swipes', () {
    expect(SwipeDirection.values.map((d) => d.dbValue), [
      'pass',
      'like',
      'super',
    ]);
  });

  test('canonicalMatchId no depende del orden ni de mayúsculas en UUID hex', () {
    expect(canonicalMatchId('b', 'a'), canonicalMatchId('a', 'b'));
    expect(canonicalMatchPair('b', 'a'), (userA: 'a', userB: 'b'));
    // En PostgreSQL uuid, 'a000...' < 'f000...' incluso si 'F000...' llega en mayúsculas.
    const upperF = 'F0000000-0000-4000-8000-000000000001';
    const lowerA = 'a0000000-0000-4000-8000-000000000002';
    expect(canonicalMatchPair(upperF, lowerA), (userA: lowerA, userB: upperF));
  });

  test('CandidateProfile: copyWith y toCharacterProfileSummary', () {
    final candidate = _candidate();
    final copy = candidate.copyWith(displayName: 'Otra', clearAvatar: true);
    expect(copy.displayName, 'Otra');
    expect(copy.avatarUrl, isNull);
    expect(copy.isDemo, isTrue);

    final summary = candidate.toCharacterProfileSummary();
    expect(summary.id, candidate.id);
    expect(summary.avatarUrl, candidate.avatarUrl);
    expect(summary.fandoms, candidate.fandoms);
    expect(summary.isDemo, isTrue);
  });
}
