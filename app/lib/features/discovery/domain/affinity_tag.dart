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
    this.avatarUrl,
    this.isDemo = false,
    this.icebreakers = const [],
    this.sharedFandomSlugs = const [],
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

  /// URL pública (Supabase Storage) o data URI local del avatar.
  final String? avatarUrl;

  /// Perfil ficticio de demostración (match instantáneo al recibir like).
  final bool isDemo;

  /// Sugerencias de primer mensaje calculadas por el motor de afinidad.
  final List<String> icebreakers;

  /// Slugs de los fandoms compartidos con el usuario actual.
  final List<String> sharedFandomSlugs;

  CandidateProfile copyWith({
    String? id,
    String? displayName,
    int? age,
    String? city,
    String? bio,
    IntentMode? intentMode,
    int? compatibilityPercent,
    List<FandomSummary>? fandoms,
    List<AffinityTag>? highlights,
    String? avatarUrl,
    bool clearAvatar = false,
    bool? isDemo,
    List<String>? icebreakers,
    List<String>? sharedFandomSlugs,
  }) {
    return CandidateProfile(
      id: id ?? this.id,
      displayName: displayName ?? this.displayName,
      age: age ?? this.age,
      city: city ?? this.city,
      bio: bio ?? this.bio,
      intentMode: intentMode ?? this.intentMode,
      compatibilityPercent: compatibilityPercent ?? this.compatibilityPercent,
      fandoms: fandoms ?? this.fandoms,
      highlights: highlights ?? this.highlights,
      avatarUrl: clearAvatar ? null : (avatarUrl ?? this.avatarUrl),
      isDemo: isDemo ?? this.isDemo,
      icebreakers: icebreakers ?? this.icebreakers,
      sharedFandomSlugs: sharedFandomSlugs ?? this.sharedFandomSlugs,
    );
  }

  /// Ficha equivalente para reutilizar los widgets de perfil.
  CharacterProfileSummary toCharacterProfileSummary() {
    return CharacterProfileSummary(
      id: id,
      displayName: displayName,
      age: age,
      city: city,
      bio: bio,
      intentMode: intentMode,
      fandoms: fandoms,
      avatarUrl: avatarUrl,
      isDemo: isDemo,
    );
  }
}
