import 'package:flutter/foundation.dart';

import '../../profile/domain/fandom_summary.dart';
import '../../profile/domain/intent_mode.dart';

/// Tipo de relación destacada calculada por el motor de afinidad.
enum AffinityTagType { affinity, duel }

/// Etiqueta resumida de afinidad compartida o duelo amistoso.
@immutable
class AffinityTag {
  const AffinityTag({
    required this.label,
    required this.type,
    required this.emoji,
  });

  final String label;
  final AffinityTagType type;
  final String emoji;
}

/// Perfil candidato mostrado en el mazo de descubrimiento.
@immutable
class CandidateProfile {
  const CandidateProfile({
    required this.id,
    required this.displayName,
    required this.age,
    required this.city,
    required this.bio,
    required this.intentMode,
    required this.compatibilityPercent,
    required this.fandoms,
    required this.highlights,
  });

  final String id;
  final String displayName;
  final int age;
  final String city;
  final String bio;
  final IntentMode intentMode;
  final int compatibilityPercent;
  final List<FandomSummary> fandoms;
  final List<AffinityTag> highlights;
}
