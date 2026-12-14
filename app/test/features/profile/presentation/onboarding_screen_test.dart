import 'package:fandom_match/core/widgets/fandom_badge.dart';
import 'package:fandom_match/features/profile/data/profile_repository.dart';
import 'package:fandom_match/features/profile/domain/intent_mode.dart';
import 'package:fandom_match/features/profile/presentation/avatar_picker.dart';
import 'package:fandom_match/features/profile/presentation/character_sheet_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'profile_test_harness.dart';

Finder byKey(String key) => find.byKey(Key(key));

void main() {
  testWidgets(
    'wizard completo en 320x680: valida, limita a 5 fandoms, previsualiza y guarda',
    (tester) async {
      useNarrowViewport(tester);
      final repository = LocalProfileRepository(initialDraft: null);
      final picker = FakeAvatarPicker(
        PickedAvatar(
          bytes: tinyPng,
          fileExtension: 'png',
          mimeType: 'image/png',
        ),
      );

      await pumpProfileApp(
        tester,
        repository: repository,
        initialLocation: '/onboarding',
        picker: picker,
      );

      // --- Paso 1: Identidad y modo ------------------------------------------
      expect(find.text('Crear ficha de personaje'), findsOneWidget);
      expect(find.text('Paso 1 de 4'), findsOneWidget);

      await tapVisible(tester, byKey('onboarding-next'));
      expect(find.text('Paso 1 de 4'), findsOneWidget);
      expect(find.text('Escribe tu nombre o alias.'), findsOneWidget);

      await tapVisible(tester, byKey('avatar-pick'));
      expect(picker.calls, 1);
      expect(find.text('Quitar foto'), findsOneWidget);
      expect(find.text('Cambiar foto'), findsOneWidget);

      await tester.enterText(byKey('onboarding-name'), 'Rhea Vex');
      await tester.enterText(byKey('onboarding-age'), '17');
      await tester.enterText(byKey('onboarding-city'), 'Sevilla');
      await tester.enterText(byKey('onboarding-bio'), 'Maestra de rol.');
      await tapVisible(tester, byKey('intent-friendship'));
      await tapVisible(tester, byKey('onboarding-next'));
      expect(find.text('Debes tener al menos 18 años.'), findsOneWidget);

      await tester.enterText(byKey('onboarding-age'), '29');
      await tapVisible(tester, byKey('onboarding-next'));

      // --- Paso 2: Fandoms -----------------------------------------------------
      expect(find.text('Paso 2 de 4'), findsOneWidget);
      expect(find.text('0 / 5 seleccionados'), findsOneWidget);
      await tapVisible(tester, byKey('onboarding-next'));
      expect(find.text('Paso 2 de 4'), findsOneWidget);
      expect(
        find.text('Elige al menos 1 fandom para continuar.'),
        findsOneWidget,
      );

      for (final slug in [
        'harry-potter',
        'star-wars',
        'lotr',
        'pokemon',
        'dnd',
      ]) {
        await tapVisible(tester, byKey('fandom-tile-$slug'));
      }
      expect(find.text('5 / 5 seleccionados'), findsOneWidget);

      await tapVisible(tester, byKey('fandom-tile-anime'));
      expect(find.text('5 / 5 seleccionados'), findsOneWidget);
      expect(find.textContaining('Máximo 5 fandoms'), findsOneWidget);

      for (final slug in ['lotr', 'pokemon', 'dnd']) {
        await tapVisible(tester, byKey('fandom-tile-$slug'));
      }
      expect(find.text('2 / 5 seleccionados'), findsOneWidget);
      await tapVisible(tester, byKey('onboarding-next'));

      // --- Paso 3: Atributos ---------------------------------------------------
      expect(find.text('Paso 3 de 4'), findsOneWidget);
      await tapVisible(tester, byKey('onboarding-next'));
      expect(find.text('Paso 3 de 4'), findsOneWidget);

      await tapVisible(tester, byKey('attr-harry-potter-house-slytherin'));
      await tapVisible(tester, byKey('attr-harry-potter-role-potioneer'));
      await tapVisible(tester, byKey('attr-star-wars-faction-jedi'));
      // Cambiar de opción dentro del mismo atributo.
      await tapVisible(tester, byKey('attr-star-wars-faction-sith'));
      await tapVisible(tester, byKey('onboarding-next'));

      // --- Paso 4: Vista previa y guardado -------------------------------------
      expect(find.text('Paso 4 de 4'), findsOneWidget);
      expect(find.byType(CharacterSheetCard), findsOneWidget);
      expect(find.text('Rhea Vex, 29'), findsOneWidget);
      expect(find.text('Amistad'), findsOneWidget);
      expect(
        find.widgetWithText(
          FandomBadge,
          'Harry Potter · Slytherin · Pocionero',
        ),
        findsOneWidget,
      );
      expect(
        find.widgetWithText(FandomBadge, 'Star Wars · Sith'),
        findsOneWidget,
      );

      await tapVisible(tester, byKey('onboarding-save'));
      expect(find.text('DISCOVER'), findsOneWidget);

      final saved = repository.savedDraft!;
      expect(saved.displayName, 'Rhea Vex');
      expect(saved.age, 29);
      expect(saved.city, 'Sevilla');
      expect(saved.intentMode, IntentMode.friendship);
      expect(saved.avatarUrl, startsWith('data:image/png;base64,'));
      expect(saved.selectedFandoms.map((f) => f.fandomId), [
        'harry-potter',
        'star-wars',
      ]);
      expect(saved.selectedFandoms.first.selectedAttributes, {
        'house': 'slytherin',
        'role': 'potioneer',
      });
      expect(saved.selectedFandoms.last.selectedAttributes, {
        'faction': 'sith',
      });
      expect(saved.selectedFandoms.last.sortOrder, 1);
    },
  );

  testWidgets('modo edición (?edit=1) precarga la ficha y vuelve al perfil', (
    tester,
  ) async {
    useNarrowViewport(tester);
    final repository = LocalProfileRepository();

    await pumpProfileApp(
      tester,
      repository: repository,
      initialLocation: '/onboarding?edit=1',
    );

    expect(find.text('Editar ficha'), findsOneWidget);
    expect(find.widgetWithText(TextFormField, 'Alex Nova'), findsOneWidget);

    await tester.enterText(byKey('onboarding-city'), 'Bilbao');
    await tapVisible(tester, byKey('onboarding-next'));
    expect(find.text('3 / 5 seleccionados'), findsOneWidget);
    await tapVisible(tester, byKey('onboarding-next'));
    await tapVisible(tester, byKey('onboarding-next'));
    expect(find.text('Alex Nova, 27'), findsOneWidget);

    await tapVisible(tester, byKey('onboarding-save'));
    expect(find.text('Ficha de personaje'), findsOneWidget);
    expect(find.text('Bilbao'), findsOneWidget);
    expect(repository.savedDraft!.city, 'Bilbao');
  });

  testWidgets('rechaza avatares que no cumplen la política del bucket', (
    tester,
  ) async {
    await pumpProfileApp(
      tester,
      repository: LocalProfileRepository(initialDraft: null),
      initialLocation: '/onboarding',
      picker: FakeAvatarPicker(
        PickedAvatar(
          bytes: tinyPng,
          fileExtension: 'gif',
          mimeType: 'image/gif',
        ),
      ),
    );

    await tapVisible(tester, byKey('avatar-pick'));
    expect(find.textContaining('Formato no permitido'), findsOneWidget);
    expect(find.text('Quitar foto'), findsNothing);
  });
}
