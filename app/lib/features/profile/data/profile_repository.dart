import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/fandom_summary.dart';
import '../domain/intent_mode.dart';

/// Contrato para leer y actualizar la ficha de personaje del usuario.
abstract interface class ProfileRepository {
  CharacterProfileSummary getSampleProfile();
}

/// Implementación local de ejemplo para previsualizar la ficha en Fase 1.
class LocalProfileRepository implements ProfileRepository {
  @override
  CharacterProfileSummary getSampleProfile() {
    return const CharacterProfileSummary(
      id: 'local-player-1',
      displayName: 'Alex Nova',
      age: 27,
      city: 'Madrid',
      bio:
          'Buscando dúo para maratón de la trilogía original, partidas de '
          'D&D los domingos y debates eternos sobre casas de Hogwarts.',
      intentMode: IntentMode.both,
      fandoms: [
        FandomSummary(
          id: 'hp',
          slug: 'harry-potter',
          name: 'Harry Potter',
          emoji: '⚡',
          accentColorValue: 0xFFDC2626,
          attributes: {'house': 'Gryffindor', 'role': 'Auror'},
        ),
        FandomSummary(
          id: 'sw',
          slug: 'star-wars',
          name: 'Star Wars',
          emoji: '🚀',
          accentColorValue: 0xFF06B6D4,
          attributes: {'faction': 'Rebelde', 'saber': 'Sable Azul'},
        ),
        FandomSummary(
          id: 'dnd',
          slug: 'dnd',
          name: 'D&D',
          emoji: '🎲',
          accentColorValue: 0xFF8B5CF6,
          attributes: {'class': 'Bardo', 'alignment': 'Caótico Bueno'},
        ),
      ],
    );
  }
}

final profileRepositoryProvider = Provider<ProfileRepository>((ref) {
  return LocalProfileRepository();
});

final currentCharacterProfileProvider = Provider<CharacterProfileSummary>((
  ref,
) {
  return ref.watch(profileRepositoryProvider).getSampleProfile();
});
