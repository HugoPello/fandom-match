import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../profile/domain/fandom_summary.dart';
import '../../profile/domain/intent_mode.dart';
import '../domain/affinity_tag.dart';

/// Contrato del feed de descubrimiento y swipes (se conectará a Supabase en Fase 3).
abstract interface class DiscoveryRepository {
  List<CandidateProfile> getSampleCandidates();
}

/// Datos de vista previa para probar el esqueleto de tarjetas en Fase 1.
class LocalDiscoveryRepository implements DiscoveryRepository {
  @override
  List<CandidateProfile> getSampleCandidates() {
    return const [
      CandidateProfile(
        id: 'candidate-luna',
        displayName: 'Luna',
        age: 26,
        city: 'Barcelona',
        bio:
            'Fan incondicional de las naves espaciales, pociones imposibles '
            'y campañas largas de rol. Si defiendes a la Alianza Rebelde ya '
            'tienes media conversación ganada.',
        intentMode: IntentMode.both,
        compatibilityPercent: 92,
        fandoms: [
          FandomSummary(
            id: 'sw',
            slug: 'star-wars',
            name: 'Star Wars',
            emoji: '🚀',
            accentColorValue: 0xFF06B6D4,
            attributes: {'faction': 'Rebelde', 'saber': 'Sable Verde'},
          ),
          FandomSummary(
            id: 'hp',
            slug: 'harry-potter',
            name: 'Harry Potter',
            emoji: '🐍',
            accentColorValue: 0xFF10B981,
            attributes: {'house': 'Slytherin', 'role': 'Pocionera'},
          ),
          FandomSummary(
            id: 'lotr',
            slug: 'lotr',
            name: 'LOTR',
            emoji: '💍',
            accentColorValue: 0xFFF59E0B,
            attributes: {'race': 'Elfo', 'land': 'Rivendel'},
          ),
        ],
        highlights: [
          AffinityTag(
            label: 'Ambos Rebeldes',
            type: AffinityTagType.affinity,
            emoji: '✨',
          ),
          AffinityTag(
            label: 'Duelo: Gryffindor vs. Slytherin',
            type: AffinityTagType.duel,
            emoji: '⚔️',
          ),
        ],
      ),
      CandidateProfile(
        id: 'candidate-kael',
        displayName: 'Kael',
        age: 29,
        city: 'Valencia',
        bio:
            'Jugador de Souls-like, coleccionista de cartas Pokémon tipo '
            'Dragón y siempre dispuesto a discutir si el anime se ve subtitulado.',
        intentMode: IntentMode.friendship,
        compatibilityPercent: 84,
        fandoms: [
          FandomSummary(
            id: 'pokemon',
            slug: 'pokemon',
            name: 'Pokémon',
            emoji: '🔥',
            accentColorValue: 0xFFEF4444,
            attributes: {'type': 'Fuego', 'gen': 'Gen III'},
          ),
          FandomSummary(
            id: 'games',
            slug: 'videogames',
            name: 'Videojuegos',
            emoji: '🎮',
            accentColorValue: 0xFF8B5CF6,
            attributes: {'platform': 'PC', 'genre': 'Co-op'},
          ),
        ],
        highlights: [
          AffinityTag(
            label: 'Dúo Co-op en PC',
            type: AffinityTagType.affinity,
            emoji: '🎮',
          ),
          AffinityTag(
            label: 'Debate eterno: Sub vs. Dub',
            type: AffinityTagType.duel,
            emoji: '⚡',
          ),
        ],
      ),
    ];
  }
}

final discoveryRepositoryProvider = Provider<DiscoveryRepository>((ref) {
  return LocalDiscoveryRepository();
});

final sampleCandidatesProvider = Provider<List<CandidateProfile>>((ref) {
  return ref.watch(discoveryRepositoryProvider).getSampleCandidates();
});
