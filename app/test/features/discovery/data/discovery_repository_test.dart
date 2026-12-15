import 'package:fandom_match/features/auth/data/auth_repository.dart';
import 'package:fandom_match/features/discovery/data/discovery_repository.dart';
import 'package:fandom_match/features/discovery/data/local_candidates_data.dart';
import 'package:fandom_match/features/discovery/domain/affinity_tag.dart';
import 'package:fandom_match/features/discovery/domain/discovery_filter.dart';
import 'package:fandom_match/features/discovery/domain/swipe_models.dart';
import 'package:fandom_match/features/profile/data/local_fandom_catalog_data.dart';
import 'package:fandom_match/features/profile/data/profile_repository.dart';
import 'package:fandom_match/features/profile/domain/intent_mode.dart';
import 'package:fandom_match/features/profile/domain/selected_fandom_config.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final catalog = LocalFandomCatalogData.catalog;

  Set<String> names(List<CandidateProfile> deck) => {
    for (final candidate in deck) candidate.displayName,
  };

  CandidateProfile byName(List<CandidateProfile> deck, String name) =>
      deck.firstWhere((candidate) => candidate.displayName == name);

  group('LocalCandidatesData', () {
    test('8 fichas válidas que cubren todas las sagas y modos', () {
      const candidates = LocalCandidatesData.candidates;
      expect(candidates, hasLength(8));
      expect(candidates.map((c) => c.id).toSet(), hasLength(8));
      for (final candidate in candidates) {
        expect(
          candidate.sheet.validate(catalog),
          isEmpty,
          reason: candidate.id,
        );
      }
      expect(
        {
          for (final candidate in candidates)
            for (final fandom in candidate.sheet.selectedFandoms)
              fandom.fandomId,
        },
        {for (final item in catalog) item.slug},
      );
      expect({
        for (final candidate in candidates) candidate.sheet.intentMode,
      }, IntentMode.values.toSet());
    });
  });

  group('LocalDiscoveryRepository', () {
    late String? activeUser;
    late LocalDiscoveryRepository repository;

    setUp(() {
      activeUser = 'user-a';
      repository = LocalDiscoveryRepository(userIdResolver: () => activeUser);
    });

    test('primer candidato de ejemplo muestra afinidad + duelo', () {
      final deck = repository.getSampleCandidates();
      expect(deck, hasLength(8));
      expect(deck.first.displayName, 'Luna');
      expect(deck.first.highlights.take(2).map((tag) => tag.label), [
        'Ambos Rebeldes',
        'Duelo: Gryffindor vs. Slytherin',
      ]);
      expect(deck.first.icebreakers, hasLength(3));
      expect(deck.first.sharedFandomSlugs, ['harry-potter', 'star-wars']);
    });

    test('ordena por compatibilidad descendente de forma estable', () async {
      final deck = await repository.fetchCandidates();
      final scores = [for (final c in deck) c.compatibilityPercent];
      expect(scores, [...scores]..sort((a, b) => b.compareTo(a)));
      final again = await repository.fetchCandidates();
      expect(again.map((c) => c.id), deck.map((c) => c.id));
    });

    test('excluye swipeados y aísla el historial por usuario', () async {
      final deck = await repository.fetchCandidates();
      await repository.recordSwipe(
        candidate: byName(deck, 'Luna'),
        direction: SwipeDirection.like,
      );
      await repository.recordSwipe(
        candidate: byName(deck, 'Mateo'),
        direction: SwipeDirection.pass,
      );
      final remaining = names(await repository.fetchCandidates());
      expect(remaining, hasLength(6));
      expect(remaining, isNot(contains('Luna')));
      expect(remaining, isNot(contains('Mateo')));

      activeUser = 'user-b';
      expect(await repository.fetchCandidates(), hasLength(8));
    });

    test('excluye el propio perfil y rechaza deslizarlo', () async {
      final luna = byName(repository.getSampleCandidates(), 'Luna');
      activeUser = luna.id;
      expect(
        names(await repository.fetchCandidates()),
        isNot(contains('Luna')),
      );
      await expectLater(
        repository.recordSwipe(candidate: luna, direction: SwipeDirection.like),
        throwsA(isA<DiscoveryRepositoryException>()),
      );
    });

    test('like/super hacen match solo con demo o like recíproco', () async {
      const matching = {'Luna', 'Kael', 'Valeria', 'Sofía', 'Noa'};
      for (final direction in [SwipeDirection.like, SwipeDirection.superLike]) {
        activeUser = 'user-${direction.name}';
        for (final candidate in await repository.fetchCandidates()) {
          final outcome = await repository.recordSwipe(
            candidate: candidate,
            direction: direction,
          );
          final expected = matching.contains(candidate.displayName);
          expect(outcome.isMatch, expected, reason: candidate.displayName);
          expect(
            outcome.matchId,
            expected ? canonicalMatchId(candidate.id, activeUser!) : isNull,
          );
          expect(outcome.direction, direction);
          expect(outcome.sharedHighlights, candidate.highlights);
          expect(outcome.suggestedIcebreakers, hasLength(3));
        }
      }
    });

    test('pass nunca hace match y el primer swipe es definitivo', () async {
      final luna = byName(await repository.fetchCandidates(), 'Luna');
      final pass = await repository.recordSwipe(
        candidate: luna,
        direction: SwipeDirection.pass,
      );
      expect(pass.isMatch, isFalse);
      expect(pass.matchId, isNull);

      final lateLike = await repository.recordSwipe(
        candidate: luna,
        direction: SwipeDirection.like,
      );
      expect(lateLike.isMatch, isFalse);
    });

    test('filtrado combinado por modo y fandom', () async {
      final deck = await repository.fetchCandidates(
        filter: const DiscoveryFilter(
          fandomIds: {'star-wars'},
          intentMode: IntentMode.dating,
        ),
      );
      expect(names(deck), {'Luna', 'Valeria', 'Darío'});
    });

    test('usa la ficha y el modo del usuario actual', () async {
      final sheetDraft = kSampleCharacterSheetDraft.copyWith(
        intentMode: IntentMode.friendship,
        selectedFandoms: const [
          SelectedFandomConfig(
            fandomId: 'videogames',
            selectedAttributes: {'platform': 'pc', 'genre': 'coop'},
          ),
        ],
      );
      final custom = LocalDiscoveryRepository(
        currentSheetResolver: () async => CurrentCharacterSheet(
          profile: sheetDraft.toSummary(id: 'user-a', catalog: catalog),
          draft: sheetDraft,
        ),
      );
      final deck = await custom.fetchCandidates();
      expect(deck.first.displayName, 'Kael');
      expect(
        deck.first.highlights.map((tag) => tag.label),
        containsAll(['PC Master Race', 'Dúo Co-op']),
      );
      expect(names(deck), {'Kael', 'Noa', 'Mateo', 'Luna', 'Sofía', 'Héctor'});
    });

    test('resetLocalSwipes reinicia solo al usuario activo', () async {
      final luna = byName(await repository.fetchCandidates(), 'Luna');
      for (final user in ['user-a', 'user-b']) {
        activeUser = user;
        await repository.recordSwipe(
          candidate: luna,
          direction: SwipeDirection.pass,
        );
      }
      await repository.resetLocalSwipes();
      expect(await repository.fetchCandidates(), hasLength(8));
      activeUser = 'user-a';
      expect(await repository.fetchCandidates(), hasLength(7));
    });
  });

  group('providers', () {
    late LocalMemoryAuthRepository auth;

    ProviderContainer createContainer({AuthUserSummary? user}) {
      auth = LocalMemoryAuthRepository(initialUser: user);
      addTearDown(auth.dispose);
      final container = ProviderContainer(
        overrides: [authRepositoryProvider.overrideWithValue(auth)],
      );
      addTearDown(container.dispose);
      container.listen(discoveryCandidatesProvider, (_, _) {});
      return container;
    }

    test('DiscoveryFilterNotifier muta y limpia los filtros', () {
      final container = createContainer(
        user: LocalMemoryAuthRepository.demoUser,
      );
      final notifier = container.read(discoveryFilterProvider.notifier);
      DiscoveryFilter state() => container.read(discoveryFilterProvider);

      notifier.toggleFandom('dnd');
      notifier.toggleFandom('lotr');
      notifier.toggleFandom('dnd');
      notifier.setIntentMode(IntentMode.dating);
      expect(
        state(),
        const DiscoveryFilter(
          fandomIds: {'lotr'},
          intentMode: IntentMode.dating,
        ),
      );
      notifier.setIntentMode(null);
      expect(state(), const DiscoveryFilter(fandomIds: {'lotr'}));
      notifier.setFilter(const DiscoveryFilter(fandomIds: {'anime'}));
      expect(state().fandomIds, {'anime'});
      notifier.clear();
      expect(state(), DiscoveryFilter.empty);
    });

    test('discoveryCandidatesProvider reacciona a los filtros', () async {
      final container = createContainer(
        user: LocalMemoryAuthRepository.demoUser,
      );
      final deck = await container.read(discoveryCandidatesProvider.future);
      expect(deck.first.displayName, 'Luna');
      expect(deck, hasLength(8));

      container.read(discoveryFilterProvider.notifier).toggleFandom('anime');
      final filtered = await container.read(discoveryCandidatesProvider.future);
      expect(names(filtered), {'Sofía', 'Noa'});
    });

    test('se recalcula tras editar la ficha sin perder los swipes', () async {
      final container = createContainer(
        user: LocalMemoryAuthRepository.demoUser,
      );
      final deck = await container.read(discoveryCandidatesProvider.future);
      await container
          .read(discoveryRepositoryProvider)
          .recordSwipe(candidate: deck.first, direction: SwipeDirection.like);
      await container
          .read(profileRepositoryProvider)
          .saveCharacterSheet(
            kSampleCharacterSheetDraft.copyWith(intentMode: IntentMode.dating),
          );
      container.invalidate(currentCharacterSheetProvider);
      final updated = await container.read(discoveryCandidatesProvider.future);
      expect(names(updated), {'Valeria', 'Darío', 'Sofía', 'Héctor'});
    });

    test('sin sesión devuelve un mazo vacío', () async {
      final container = createContainer();
      expect(await container.read(discoveryCandidatesProvider.future), isEmpty);
    });

    test('cambiar de sesión reinicia filtros y aísla swipes entre cuentas', () async {
      final localAuth = LocalMemoryAuthRepository();
      final container = ProviderContainer(
        retry: (_, _) => null,
        overrides: [
          authRepositoryProvider.overrideWith((ref) {
            ref.onDispose(localAuth.dispose);
            return localAuth;
          }),
        ],
      );
      addTearDown(container.dispose);

      // Mantener una suscripción viva durante los cambios de usuario
      final filterSub = container.listen(discoveryFilterProvider, (_, _) {});
      addTearDown(filterSub.close);

      await localAuth.signUpWithEmail(
        email: 'user1@fandom.dev',
        password: 'password123',
      );
      final deck1 = await container.read(discoveryCandidatesProvider.future);
      expect(deck1.first.displayName, 'Luna');

      container.read(discoveryFilterProvider.notifier).toggleFandom('pokemon');
      await container
          .read(discoveryRepositoryProvider)
          .recordSwipe(candidate: deck1.first, direction: SwipeDirection.pass);

      // Cambio a segundo usuario -> filtros limpios y Luna vuelve a estar disponible
      await localAuth.signOut();
      await localAuth.signUpWithEmail(
        email: 'user2@fandom.dev',
        password: 'password123',
      );
      expect(container.read(discoveryFilterProvider), DiscoveryFilter.empty);
      final deck2 = await container.read(discoveryCandidatesProvider.future);
      expect(deck2.first.displayName, 'Luna');
    });
  });
}
