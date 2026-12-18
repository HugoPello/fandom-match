import 'package:fandom_match/app.dart';
import 'package:fandom_match/core/router/onboarding_gate_provider.dart';
import 'package:fandom_match/features/auth/data/auth_repository.dart';
import 'package:fandom_match/features/chat/presentation/chat_screen.dart';
import 'package:fandom_match/features/discovery/data/discovery_repository.dart';
import 'package:fandom_match/features/discovery/data/local_candidates_data.dart';
import 'package:fandom_match/features/discovery/domain/affinity_tag.dart';
import 'package:fandom_match/features/discovery/domain/swipe_models.dart';
import 'package:fandom_match/features/discovery/presentation/discovery_deck_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

ProviderScope _buildAuthenticatedApp({
  List<dynamic> extraOverrides = const <dynamic>[],
}) {
  return ProviderScope(
    overrides: [
      authRepositoryProvider.overrideWith((ref) {
        final repo = LocalMemoryAuthRepository(
          initialUser: LocalMemoryAuthRepository.demoUser,
        );
        ref.onDispose(repo.dispose);
        return repo;
      }),
      ...extraOverrides.cast(),
    ],
    child: const FandomMatchApp(),
  );
}

void _setNarrowViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(320, 680);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

class _FlakyDiscoveryGateway implements DiscoveryDeckGateway {
  bool shouldFailLoad = true;
  bool shouldFailSwipe = false;
  List<CandidateProfile> seededCandidates = const <CandidateProfile>[];

  @override
  Future<List<CandidateProfile>> loadCandidates(DeckFilterState filter) async {
    if (shouldFailLoad) {
      throw const DiscoveryRepositoryException('Error de red simulado');
    }
    return seededCandidates;
  }

  @override
  Future<DeckMatchEvent?> submitSwipe(
    CandidateProfile candidate,
    DeckSwipeAction action,
  ) async {
    if (shouldFailSwipe) {
      throw const DiscoveryRepositoryException(
        'Fallo al guardar tu swipe en servidor.',
      );
    }
    return null;
  }

  @override
  Future<void> resetSwipes() async {}
}

void main() {
  testWidgets(
    'Pass avanza por el mazo sin abrir modal de match y permite reiniciar al agotarlo en 320x680',
    (WidgetTester tester) async {
      _setNarrowViewport(tester);
      final twoCardRepo = LocalDiscoveryRepository(
        candidates: LocalCandidatesData.candidates.take(2).toList(),
      );

      await tester.pumpWidget(
        _buildAuthenticatedApp(
          extraOverrides: [
            discoveryRepositoryProvider.overrideWithValue(twoCardRepo),
          ],
        ),
      );
      await tester.pumpAndSettle();

      // Primera tarjeta visible frente a Alex Nova: Luna
      expect(find.text('Luna, 26'), findsOneWidget);
      expect(find.text('Ambos Rebeldes'), findsOneWidget);

      await tester.tap(find.byKey(const Key('swipe-pass-button')));
      await tester.pumpAndSettle();

      // No se abre modal de match y avanza a Kael
      expect(find.text('¡Es un Match!'), findsNothing);
      expect(find.text('Luna, 26'), findsNothing);
      expect(find.text('Kael, 29'), findsOneWidget);

      // Segundo Pass agota el mazo de 2 fichas y permite reiniciar vista previa
      await tester.tap(find.byKey(const Key('swipe-pass-button')));
      await tester.pumpAndSettle();

      expect(find.text('No quedan fichas por descubrir'), findsOneWidget);
      await tester.tap(find.byKey(const Key('discovery-empty-reload-button')));
      await tester.pumpAndSettle();

      expect(find.text('Luna, 26'), findsOneWidget);
    },
  );

  testWidgets(
    'Arrastre corto vuelve al centro y arrastre a la derecha abre "¡Es un Match!" y navega al chat con matchId canónico',
    (WidgetTester tester) async {
      _setNarrowViewport(tester);

      await tester.pumpWidget(_buildAuthenticatedApp());
      await tester.pumpAndSettle();

      expect(find.text('Luna, 26'), findsOneWidget);

      // Arrastre corto por debajo del umbral: vuelve al centro sin hacer swipe
      await tester.drag(
        find.byKey(const Key('swipe-active-card')),
        const Offset(35, 0),
      );
      await tester.pumpAndSettle();
      expect(find.text('Luna, 26'), findsOneWidget);
      expect(find.text('¡Es un Match!'), findsNothing);

      // Arrastre a la derecha superando umbral → Like + Modal "¡Es un Match!"
      await tester.drag(
        find.byKey(const Key('swipe-active-card')),
        const Offset(180, 0),
      );
      await tester.pumpAndSettle();

      expect(find.text('¡Es un Match!'), findsOneWidget);
      expect(find.byKey(const Key('match-go-chat-button')), findsOneWidget);
      expect(
        find.byKey(const Key('match-keep-swiping-button')),
        findsOneWidget,
      );

      final expectedMatchId = canonicalMatchId(
        LocalMemoryAuthRepository.demoUserId,
        'candidate-luna',
      );
      await tester.tap(find.byKey(const Key('match-go-chat-button')));
      await tester.pumpAndSettle();

      expect(
        tester.widget<ChatScreen>(find.byType(ChatScreen)).matchId,
        expectedMatchId,
      );
      expect(find.text('Luna'), findsOneWidget);
      expect(find.text('Rompehielos'), findsOneWidget);
    },
  );

  testWidgets(
    'Super Like por arrastre hacia arriba abre "¡Es un Match!" y Like sin reciprocidad no abre modal',
    (WidgetTester tester) async {
      _setNarrowViewport(tester);
      // Luna (isDemo=true -> match) + Mateo (isDemo=false, hasLikedViewer=false -> sin match)
      final customRepo = LocalDiscoveryRepository(
        candidates: [
          LocalCandidatesData.candidates.first, // Luna
          LocalCandidatesData.candidates[3], // Mateo
        ],
      );

      await tester.pumpWidget(
        _buildAuthenticatedApp(
          extraOverrides: [
            discoveryRepositoryProvider.overrideWithValue(customRepo),
          ],
        ),
      );
      await tester.pumpAndSettle();

      // Super Like por arrastre vertical hacia arriba sobre Luna
      await tester.drag(
        find.byKey(const Key('swipe-active-card')),
        const Offset(0, -160),
      );
      await tester.pumpAndSettle();

      expect(find.text('¡Es un Match!'), findsOneWidget);
      await tester.tap(find.byKey(const Key('match-keep-swiping-button')));
      await tester.pumpAndSettle();

      expect(find.text('¡Es un Match!'), findsNothing);
      expect(find.text('Mateo, 31'), findsOneWidget);

      // Like sobre Mateo (sin reciprocidad) -> avanza sin abrir modal
      await tester.tap(find.byKey(const Key('swipe-like-button')));
      await tester.pumpAndSettle();

      expect(find.text('¡Es un Match!'), findsNothing);
      expect(find.text('No quedan fichas por descubrir'), findsOneWidget);
    },
  );

  testWidgets(
    'DiscoveryFilterSheet filtra por fandom (Pokémon), por IntentMode y limpia filtros desde estado vacío',
    (WidgetTester tester) async {
      _setNarrowViewport(tester);
      final twoCardRepo = LocalDiscoveryRepository(
        candidates: LocalCandidatesData.candidates.take(2).toList(),
      );

      await tester.pumpWidget(
        _buildAuthenticatedApp(
          extraOverrides: [
            discoveryRepositoryProvider.overrideWithValue(twoCardRepo),
          ],
        ),
      );
      await tester.pumpAndSettle();

      // Abrir hoja de filtros
      await tester.tap(find.byKey(const Key('discovery-filter-button')));
      await tester.pumpAndSettle();

      // Seleccionar Pokémon y aplicar
      final pokemonChip = find.byKey(const Key('filter-fandom-pokemon'));
      await tester.ensureVisible(pokemonChip);
      await tester.pumpAndSettle();
      await tester.tap(pokemonChip);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('filter-apply-button')));
      await tester.pumpAndSettle();

      // Kael aparece y Luna queda oculta
      expect(find.text('Kael, 29'), findsOneWidget);
      expect(find.text('Luna, 26'), findsNothing);

      // Filtrar además por IntentMode = Citas (Kael es Amistad -> mazo vacío)
      await tester.tap(find.byKey(const Key('discovery-filter-button')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('filter-mode-dating')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('filter-apply-button')));
      await tester.pumpAndSettle();

      expect(find.text('No quedan fichas por descubrir'), findsOneWidget);

      // Limpiar filtros desde el estado vacío restaura a Luna
      await tester.tap(
        find.byKey(const Key('discovery-empty-clear-filters-button')),
      );
      await tester.pumpAndSettle();

      expect(find.text('Luna, 26'), findsOneWidget);
    },
  );

  testWidgets(
    'CandidateDetailSheet se abre desde "Ver ficha completa" y permite hacer swipe',
    (WidgetTester tester) async {
      _setNarrowViewport(tester);

      await tester.pumpWidget(_buildAuthenticatedApp());
      await tester.pumpAndSettle();

      expect(find.text('Luna, 26'), findsOneWidget);

      await tester.tap(find.byKey(const Key('open-candidate-detail')));
      await tester.pumpAndSettle();

      expect(find.text('Ficha completa'), findsOneWidget);
      expect(find.text('Afinidades y duelos'), findsOneWidget);

      await tester.tap(find.byKey(const Key('detail-like-button')));
      await tester.pumpAndSettle();

      expect(find.text('Ficha completa'), findsNothing);
      expect(find.text('¡Es un Match!'), findsOneWidget);
    },
  );

  testWidgets(
    'Fallo en submitSwipe restaura la tarjeta al frente del mazo y muestra SnackBar con el error',
    (WidgetTester tester) async {
      _setNarrowViewport(tester);
      final sampleDeck = LocalDiscoveryRepository().getSampleCandidates();
      final gateway = _FlakyDiscoveryGateway()
        ..shouldFailLoad = false
        ..shouldFailSwipe = true
        ..seededCandidates = sampleDeck.take(2).toList();

      await tester.pumpWidget(
        _buildAuthenticatedApp(
          extraOverrides: [
            discoveryDeckGatewayProvider.overrideWithValue(gateway),
          ],
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Luna, 26'), findsOneWidget);

      await tester.tap(find.byKey(const Key('swipe-like-button')));
      await tester.pumpAndSettle();

      // Rollback: Luna vuelve al frente y se muestra el mensaje de error
      expect(find.text('Luna, 26'), findsOneWidget);
      expect(
        find.text('Fallo al guardar tu swipe en servidor.'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'Aislamiento por usuario (B1): cambiar de sesión reinicia filtros y mazo en DiscoverScreen',
    (WidgetTester tester) async {
      _setNarrowViewport(tester);
      final localAuth = LocalMemoryAuthRepository(
        initialUser: LocalMemoryAuthRepository.demoUser,
      );
      final container = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWith((ref) {
            ref.onDispose(localAuth.dispose);
            return localAuth;
          }),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const FandomMatchApp(),
        ),
      );
      await tester.pumpAndSettle();

      // Usuario demo hace Pass a Luna y aplica filtro Pokémon
      expect(find.text('Luna, 26'), findsOneWidget);
      await tester.tap(find.byKey(const Key('swipe-pass-button')));
      await tester.pumpAndSettle();
      expect(find.text('Luna, 26'), findsNothing);

      await tester.tap(find.byKey(const Key('discovery-filter-button')));
      await tester.pumpAndSettle();
      final pokemonChip = find.byKey(const Key('filter-fandom-pokemon'));
      await tester.ensureVisible(pokemonChip);
      await tester.pumpAndSettle();
      await tester.tap(pokemonChip);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('filter-apply-button')));
      await tester.pumpAndSettle();
      expect(find.text('Limpiar filtros'), findsOneWidget);

      // Cerrar sesión y entrar con otro usuario completado ('local-player-1')
      await localAuth.signOut();
      await tester.pumpAndSettle();

      final signUp = await localAuth.signUpWithEmail(
        email: 'otro@fandom.dev',
        password: 'password123',
      );
      expect(signUp.user, isNotNull);
      await tester.pumpAndSettle();
      container.read(onboardingGateProvider.notifier).markCompleted();
      await tester.pumpAndSettle();

      // El segundo usuario ve filtros limpios y Luna vuelve a aparecer en su mazo
      expect(container.read(discoveryFilterProvider).hasActiveFilters, isFalse);
      expect(find.text('Limpiar filtros'), findsNothing);
      expect(find.text('Luna, 26'), findsOneWidget);
    },
  );

  testWidgets('DiscoverScreen muestra estado de error y permite reintentar', (
    WidgetTester tester,
  ) async {
    _setNarrowViewport(tester);
    final gateway = _FlakyDiscoveryGateway();

    await tester.pumpWidget(
      _buildAuthenticatedApp(
        extraOverrides: [
          discoveryDeckGatewayProvider.overrideWithValue(gateway),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('No pudimos cargar el mazo'), findsOneWidget);
    expect(find.byKey(const Key('discovery-retry-button')), findsOneWidget);

    gateway.shouldFailLoad = false;
    await tester.tap(find.byKey(const Key('discovery-retry-button')));
    await tester.pumpAndSettle();

    expect(find.text('No quedan fichas por descubrir'), findsOneWidget);
  });
}
