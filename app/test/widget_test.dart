import 'package:fandom_match/app.dart';
import 'package:fandom_match/core/theme/app_colors.dart';
import 'package:fandom_match/core/theme/app_theme.dart';
import 'package:fandom_match/core/widgets/fandom_badge.dart';
import 'package:fandom_match/features/auth/data/auth_repository.dart';
import 'package:fandom_match/features/discovery/data/discovery_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

ProviderScope _buildAuthenticatedApp({
  List<dynamic> extraOverrides = const [],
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

void main() {
  testWidgets(
    'FandomMatchApp arranca en Login sin sesión y permite entrar en modo vista previa local',
    (tester) async {
      await tester.pumpWidget(const ProviderScope(child: FandomMatchApp()));
      await tester.pumpAndSettle();

      expect(find.text('Encuentra tu party ideal'), findsOneWidget);
      expect(find.text('Iniciar sesión'), findsOneWidget);
      expect(find.text('Explorar vista previa local'), findsOneWidget);
      expect(
        find.textContaining('Modo local sin --dart-define'),
        findsOneWidget,
      );

      // Acceso rápido en modo local salta directo a Descubrir
      final previewButton = find.text('Explorar vista previa local');
      await tester.ensureVisible(previewButton);
      await tester.pumpAndSettle();
      await tester.tap(previewButton);
      await tester.pumpAndSettle();

      expect(find.text('Fandom Match'), findsOneWidget);
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.text('Descubrir'), findsOneWidget);
      expect(find.text('Matches'), findsOneWidget);
      expect(find.text('Perfil'), findsOneWidget);
      expect(find.text('Ambos Rebeldes'), findsOneWidget);
      expect(find.text('Duelo: Gryffindor vs. Slytherin'), findsOneWidget);
    },
  );

  testWidgets(
    'Navega entre Descubrir, Matches, Chat 1:1 y Perfil sin overflows en pantalla estrecha',
    (tester) async {
      tester.view.physicalSize = const Size(320, 680);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(_buildAuthenticatedApp());
      await tester.pumpAndSettle();

      // Pestaña Matches y apertura de Chat 1:1
      await tester.tap(find.text('Matches'));
      await tester.pumpAndSettle();
      expect(find.text('Luna'), findsOneWidget);
      expect(find.text('Kael'), findsOneWidget);

      await tester.tap(find.text('Luna'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Chat ·'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      // Pestaña Perfil
      await tester.tap(find.text('Perfil'));
      await tester.pumpAndSettle();
      expect(find.text('Ficha de personaje'), findsOneWidget);
      expect(find.text('Alex Nova, 27'), findsOneWidget);

      // Volver a Descubrir
      await tester.tap(find.text('Descubrir'));
      await tester.pumpAndSettle();
      expect(find.text('Fandom Match'), findsOneWidget);
    },
  );

  testWidgets('DiscoverScreen muestra estado vacío si no hay candidatos', (
    tester,
  ) async {
    await tester.pumpWidget(
      _buildAuthenticatedApp(
        extraOverrides: [
          discoveryRepositoryProvider.overrideWithValue(
            LocalDiscoveryRepository(candidates: const []),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('No quedan fichas por descubrir'), findsOneWidget);
  });

  testWidgets('FandomBadge renderiza texto, icono y emoji correctamente', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: const Scaffold(
          body: Column(
            children: [
              FandomBadge(
                label: 'Ambos Rebeldes',
                icon: Icons.auto_awesome,
                variant: FandomBadgeVariant.affinity,
              ),
              FandomBadge(
                label: 'Duelo: Gryffindor vs. Slytherin',
                emoji: '⚔️',
                accentColor: AppColors.clashAccent,
                variant: FandomBadgeVariant.duel,
              ),
            ],
          ),
        ),
      ),
    );

    expect(find.text('Ambos Rebeldes'), findsOneWidget);
    expect(find.byIcon(Icons.auto_awesome), findsOneWidget);
    expect(find.text('Duelo: Gryffindor vs. Slytherin'), findsOneWidget);
    expect(find.text('⚔️'), findsOneWidget);
  });
}
