import 'dart:typed_data';

import 'package:fandom_match/core/widgets/fandom_badge.dart';
import 'package:fandom_match/features/profile/data/profile_repository.dart';
import 'package:fandom_match/features/profile/domain/character_sheet_draft.dart';
import 'package:fandom_match/features/profile/domain/fandom_summary.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'profile_test_harness.dart';

/// Repositorio que falla la primera lectura para probar el reintento.
class FlakyProfileRepository extends LocalProfileRepository {
  int fetchCalls = 0;

  @override
  Future<CurrentCharacterSheet?> fetchCurrentSheet() async {
    fetchCalls++;
    if (fetchCalls == 1) {
      throw const ProfileRepositoryException('Sin conexión con el servidor.');
    }
    return super.fetchCurrentSheet();
  }
}

class _UnusedUploadRepository extends LocalProfileRepository {
  _UnusedUploadRepository() : super(initialDraft: null);

  @override
  Future<String> uploadAvatar({
    required Uint8List bytes,
    required String fileExtension,
    required String mimeType,
  }) => throw UnimplementedError();

  @override
  Future<CharacterProfileSummary> saveCharacterSheet(
    CharacterSheetDraft draft,
  ) => throw UnimplementedError();
}

void main() {
  testWidgets('muestra la ficha con badges y navega a edición (320x680)', (
    tester,
  ) async {
    useNarrowViewport(tester);
    await pumpProfileApp(
      tester,
      repository: LocalProfileRepository(),
      initialLocation: '/profile',
    );

    expect(find.text('Ficha de personaje'), findsOneWidget);
    expect(find.text('Alex Nova, 27'), findsOneWidget);
    expect(find.text('Madrid'), findsOneWidget);
    expect(
      find.widgetWithText(FandomBadge, 'Harry Potter · Gryffindor · Auror'),
      findsOneWidget,
    );
    expect(find.text('AN'), findsOneWidget); // Placeholder con iniciales.

    await tapVisible(tester, find.text('Editar ficha'));
    expect(find.text('Paso 1 de 4'), findsOneWidget);
    expect(find.widgetWithText(TextFormField, 'Alex Nova'), findsOneWidget);
  });

  testWidgets('Cerrar sesión llama a signOut y navega a login', (tester) async {
    final auth = FakeAuthRepository();
    await pumpProfileApp(
      tester,
      repository: LocalProfileRepository(),
      initialLocation: '/profile',
      auth: auth,
    );

    await tapVisible(tester, find.text('Cerrar sesión'));
    expect(auth.signOutCalls, 1);
    expect(find.text('LOGIN'), findsOneWidget);
  });

  testWidgets('estado de error con Reintentar', (tester) async {
    final repository = FlakyProfileRepository();
    await pumpProfileApp(
      tester,
      repository: repository,
      initialLocation: '/profile',
    );

    expect(find.text('Sin conexión con el servidor.'), findsOneWidget);
    await tapVisible(tester, find.text('Reintentar'));
    expect(repository.fetchCalls, 2);
    expect(find.text('Alex Nova, 27'), findsOneWidget);
  });

  testWidgets('sin ficha muestra CTA para crearla', (tester) async {
    await pumpProfileApp(
      tester,
      repository: _UnusedUploadRepository(),
      initialLocation: '/profile',
    );

    expect(find.text('Aún no tienes ficha'), findsOneWidget);
    await tapVisible(tester, find.text('Crear ficha'));
    expect(find.text('Crear ficha de personaje'), findsOneWidget);
  });
}
