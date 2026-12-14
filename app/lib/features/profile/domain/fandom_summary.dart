import 'package:flutter/foundation.dart';

import 'intent_mode.dart';

/// Resumen inmutable de un fandom elegido y sus atributos en la ficha.
@immutable
class FandomSummary {
  const FandomSummary({
    required this.id,
    required this.slug,
    required this.name,
    required this.emoji,
    required this.accentColorValue,
    required this.attributes,
  });

  final String id;
  final String slug;
  final String name;
  final String emoji;
  final int accentColorValue;
  final Map<String, String> attributes;

  /// Etiqueta compacta para renderizar como badge (ej. `Harry Potter · Gryffindor`).
  String get badgeLabel {
    if (attributes.isEmpty) {
      return name;
    }
    return '$name · ${attributes.values.join(' · ')}';
  }
}

/// Modelo base inmutable de la ficha de personaje del usuario.
@immutable
class CharacterProfileSummary {
  const CharacterProfileSummary({
    required this.id,
    required this.displayName,
    required this.age,
    required this.city,
    required this.bio,
    required this.intentMode,
    required this.fandoms,
  });

  final String id;
  final String displayName;
  final int age;
  final String city;
  final String bio;
  final IntentMode intentMode;
  final List<FandomSummary> fandoms;
}
