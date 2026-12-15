import 'package:flutter/foundation.dart';

import '../../profile/domain/character_sheet_draft.dart';
import '../../profile/domain/intent_mode.dart';
import '../../profile/domain/selected_fandom_config.dart';

/// Candidato local: ficha cruda + señales que en Supabase resuelve el trigger.
@immutable
class LocalCandidate {
  const LocalCandidate({
    required this.id,
    required this.sheet,
    this.isDemo = false,
    this.hasLikedViewer = false,
  });

  final String id;
  final CharacterSheetDraft sheet;

  /// Match instantáneo al recibir like (equivale a `profiles.is_demo`).
  final bool isDemo;

  /// Simula un like recíproco previo hacia el usuario actual.
  final bool hasLikedViewer;

  bool get matchesOnLike => isDemo || hasLikedViewer;
}

/// Mazo curado para modo local y tests (valores del catálogo del seed).
abstract final class LocalCandidatesData {
  static const List<LocalCandidate> candidates = [
    LocalCandidate(
      id: 'candidate-luna',
      isDemo: true,
      sheet: CharacterSheetDraft(
        displayName: 'Luna',
        age: 26,
        city: 'Barcelona',
        bio:
            'Fan incondicional de las naves espaciales, pociones imposibles '
            'y campañas largas de rol. Si defiendes a la Alianza Rebelde ya '
            'tienes media conversación ganada.',
        intentMode: IntentMode.both,
        selectedFandoms: [
          SelectedFandomConfig(
            fandomId: 'star-wars',
            selectedAttributes: {
              'faction': 'rebel',
              'lightsaber_color': 'green',
            },
          ),
          SelectedFandomConfig(
            fandomId: 'harry-potter',
            selectedAttributes: {'house': 'slytherin', 'role': 'potioneer'},
            sortOrder: 1,
          ),
          SelectedFandomConfig(
            fandomId: 'lotr',
            selectedAttributes: {'race': 'elf', 'realm': 'rivendell'},
            sortOrder: 2,
          ),
        ],
      ),
    ),
    LocalCandidate(
      id: 'candidate-kael',
      isDemo: true,
      sheet: CharacterSheetDraft(
        displayName: 'Kael',
        age: 29,
        city: 'Valencia',
        bio:
            'Co-op en PC entre semana y mesa de rol los domingos. Colecciono '
            'cartas Pokémon de tipo Dragón y casi nunca robo a mi propia party.',
        intentMode: IntentMode.friendship,
        selectedFandoms: [
          SelectedFandomConfig(
            fandomId: 'videogames',
            selectedAttributes: {'platform': 'pc', 'genre': 'coop'},
          ),
          SelectedFandomConfig(
            fandomId: 'pokemon',
            selectedAttributes: {
              'favorite_type': 'dragon',
              'favorite_gen': 'gen3',
            },
            sortOrder: 1,
          ),
          SelectedFandomConfig(
            fandomId: 'dnd',
            selectedAttributes: {
              'class': 'rogue',
              'alignment': 'chaotic_neutral',
            },
            sortOrder: 2,
          ),
        ],
      ),
    ),
    LocalCandidate(
      id: 'candidate-valeria',
      hasLikedViewer: true,
      sheet: CharacterSheetDraft(
        displayName: 'Valeria',
        age: 28,
        city: 'Sevilla',
        bio:
            'Gryffindor de corazón, Imperio por estética. Busco a alguien que '
            'aguante un maratón de Marvel y un debate sobre sables láser en la '
            'misma cita.',
        intentMode: IntentMode.dating,
        selectedFandoms: [
          SelectedFandomConfig(
            fandomId: 'star-wars',
            selectedAttributes: {
              'faction': 'empire',
              'lightsaber_color': 'red',
            },
          ),
          SelectedFandomConfig(
            fandomId: 'harry-potter',
            selectedAttributes: {'house': 'gryffindor', 'role': 'seeker'},
            sortOrder: 1,
          ),
          SelectedFandomConfig(
            fandomId: 'marvel-dc',
            selectedAttributes: {'universe': 'marvel', 'moral_side': 'hero'},
            sortOrder: 2,
          ),
        ],
      ),
    ),
    LocalCandidate(
      id: 'candidate-mateo',
      sheet: CharacterSheetDraft(
        displayName: 'Mateo',
        age: 31,
        city: 'Bilbao',
        bio:
            'Hobbit vocacional: segundo desayuno, Switch en el sofá y un '
            'bárbaro de nivel 12 que todavía no sabe leer. Busco mesa estable.',
        intentMode: IntentMode.friendship,
        selectedFandoms: [
          SelectedFandomConfig(
            fandomId: 'lotr',
            selectedAttributes: {'race': 'hobbit', 'realm': 'shire'},
          ),
          SelectedFandomConfig(
            fandomId: 'videogames',
            selectedAttributes: {'platform': 'nintendo', 'genre': 'rpg'},
            sortOrder: 1,
          ),
          SelectedFandomConfig(
            fandomId: 'dnd',
            selectedAttributes: {
              'class': 'barbarian',
              'alignment': 'neutral_good',
            },
            sortOrder: 2,
          ),
        ],
      ),
    ),
    LocalCandidate(
      id: 'candidate-sofia',
      isDemo: true,
      sheet: CharacterSheetDraft(
        displayName: 'Sofía',
        age: 24,
        city: 'Granada',
        bio:
            'Veterinaria de día, magizoóloga de noche. Lloro con los shojo, '
            'siempre en versión original, y mi primer Pokémon fue Squirtle.',
        intentMode: IntentMode.both,
        selectedFandoms: [
          SelectedFandomConfig(
            fandomId: 'anime',
            selectedAttributes: {'main_genre': 'shojo', 'audio_pref': 'sub'},
          ),
          SelectedFandomConfig(
            fandomId: 'harry-potter',
            selectedAttributes: {
              'house': 'hufflepuff',
              'role': 'magizoologist',
            },
            sortOrder: 1,
          ),
          SelectedFandomConfig(
            fandomId: 'pokemon',
            selectedAttributes: {
              'favorite_type': 'water',
              'favorite_gen': 'gen1',
            },
            sortOrder: 2,
          ),
        ],
      ),
    ),
    LocalCandidate(
      id: 'candidate-dario',
      sheet: CharacterSheetDraft(
        displayName: 'Darío',
        age: 33,
        city: 'Zaragoza',
        bio:
            'Los villanos tienen mejores monólogos y mejor vestuario. Me '
            'relajo muriendo cuarenta veces contra el mismo jefe final.',
        intentMode: IntentMode.dating,
        selectedFandoms: [
          SelectedFandomConfig(
            fandomId: 'star-wars',
            selectedAttributes: {'faction': 'sith', 'lightsaber_color': 'red'},
          ),
          SelectedFandomConfig(
            fandomId: 'marvel-dc',
            selectedAttributes: {'universe': 'dc', 'moral_side': 'villain'},
            sortOrder: 1,
          ),
          SelectedFandomConfig(
            fandomId: 'videogames',
            selectedAttributes: {
              'platform': 'playstation',
              'genre': 'soulslike',
            },
            sortOrder: 2,
          ),
        ],
      ),
    ),
    LocalCandidate(
      id: 'candidate-noa',
      hasLikedViewer: true,
      sheet: CharacterSheetDraft(
        displayName: 'Noa',
        age: 25,
        city: 'A Coruña',
        bio:
            'Toco el ukelele en la vida real y el laúd en la taberna del Dragón '
            'Verde. Busco party para rol, joyas indie y maratones de shonen.',
        intentMode: IntentMode.friendship,
        selectedFandoms: [
          SelectedFandomConfig(
            fandomId: 'dnd',
            selectedAttributes: {'class': 'bard', 'alignment': 'chaotic_good'},
          ),
          SelectedFandomConfig(
            fandomId: 'videogames',
            selectedAttributes: {'platform': 'pc', 'genre': 'indie'},
            sortOrder: 1,
          ),
          SelectedFandomConfig(
            fandomId: 'anime',
            selectedAttributes: {'main_genre': 'shonen', 'audio_pref': 'dub'},
            sortOrder: 2,
          ),
        ],
      ),
    ),
    LocalCandidate(
      id: 'candidate-hector',
      sheet: CharacterSheetDraft(
        displayName: 'Héctor',
        age: 36,
        city: 'Málaga',
        bio:
            'Profe de Historia que explica Gondor como si hubiera existido. '
            'Coleccionista de cómics y entrenador de Charizard desde 1999.',
        intentMode: IntentMode.both,
        selectedFandoms: [
          SelectedFandomConfig(
            fandomId: 'lotr',
            selectedAttributes: {'race': 'human', 'realm': 'gondor'},
          ),
          SelectedFandomConfig(
            fandomId: 'marvel-dc',
            selectedAttributes: {'universe': 'both', 'moral_side': 'antihero'},
            sortOrder: 1,
          ),
          SelectedFandomConfig(
            fandomId: 'pokemon',
            selectedAttributes: {
              'favorite_type': 'fire',
              'favorite_gen': 'gen1',
            },
            sortOrder: 2,
          ),
        ],
      ),
    ),
  ];
}
