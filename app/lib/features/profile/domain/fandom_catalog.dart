import 'dart:convert';
import 'dart:ui' show Color;

import 'package:flutter/foundation.dart';

/// Color de acento por defecto (violeta neón) si el hex del catálogo es inválido.
const int kDefaultAccentColorValue = 0xFF8B5CF6;

/// Convierte `#RRGGBB` / `RRGGBB` / `#AARRGGBB` a un valor ARGB (`0xAARRGGBB`).
/// Devuelve [fallback] si el texto no es un hex válido.
int parseHexColor(String? hex, {int fallback = kDefaultAccentColorValue}) {
  if (hex == null) {
    return fallback;
  }
  var value = hex.trim();
  if (value.startsWith('#')) {
    value = value.substring(1);
  }
  if (value.length == 6) {
    value = 'FF$value';
  }
  if (value.length != 8) {
    return fallback;
  }
  return int.tryParse(value, radix: 16) ?? fallback;
}

/// Normaliza un valor JSONB que puede llegar como `List`, `String` JSON o `null`.
List<Map<String, dynamic>> _jsonObjectList(Object? raw) {
  Object? decoded = raw;
  if (raw is String) {
    try {
      decoded = jsonDecode(raw);
    } on FormatException {
      return const [];
    }
  }
  if (decoded is! List) {
    return const [];
  }
  return [
    for (final item in decoded)
      if (item is Map) Map<String, dynamic>.from(item),
  ];
}

String _string(Object? value, [String fallback = '']) {
  if (value == null) {
    return fallback;
  }
  return value.toString();
}

int _int(Object? value, [int fallback = 0]) {
  if (value is int) {
    return value;
  }
  if (value is num) {
    return value.toInt();
  }
  return int.tryParse(_string(value)) ?? fallback;
}

/// Opción seleccionable de un atributo (`fandom_attributes.options[]`).
@immutable
class FandomAttributeOption {
  const FandomAttributeOption({
    required this.value,
    required this.label,
    this.emoji = '',
    this.color,
  });

  factory FandomAttributeOption.fromJson(Map<String, dynamic> json) {
    final value = _string(json['value']);
    return FandomAttributeOption(
      value: value,
      label: _string(json['label'], value),
      emoji: _string(json['emoji']),
      color: json['color'] == null ? null : _string(json['color']),
    );
  }

  final String value;
  final String label;
  final String emoji;

  /// Hex `#RRGGBB` opcional.
  final String? color;

  int colorValue({int fallback = kDefaultAccentColorValue}) =>
      parseHexColor(color, fallback: fallback);

  Color colorAsColor({int fallback = kDefaultAccentColorValue}) =>
      Color(colorValue(fallback: fallback));
}

/// Tipo de regla declarativa de emparejamiento.
enum FandomMatchRuleType {
  affinity('affinity'),
  clash('clash');

  const FandomMatchRuleType(this.value);

  final String value;

  static FandomMatchRuleType? tryParse(String raw) {
    for (final type in values) {
      if (type.value == raw) {
        return type;
      }
    }
    return null;
  }
}

/// Regla de afinidad/choque (`fandom_attributes.match_rules[]`), reutilizable
/// por el motor de afinidad de Fase 3. Las reglas son simétricas.
@immutable
class FandomMatchRule {
  const FandomMatchRule({
    required this.type,
    required this.valueA,
    required this.valueB,
    required this.badgeLabel,
    this.icebreaker = '',
  });

  /// Devuelve `null` si la regla está mal formada.
  static FandomMatchRule? tryParse(Map<String, dynamic> json) {
    final type = FandomMatchRuleType.tryParse(_string(json['type']));
    final values = json['values'];
    if (type == null || values is! List || values.length != 2) {
      return null;
    }
    return FandomMatchRule(
      type: type,
      valueA: _string(values[0]),
      valueB: _string(values[1]),
      badgeLabel: _string(json['badge_label']),
      icebreaker: _string(json['icebreaker']),
    );
  }

  final FandomMatchRuleType type;
  final String valueA;
  final String valueB;
  final String badgeLabel;
  final String icebreaker;

  /// `true` si la regla aplica a la pareja de valores (en cualquier orden).
  bool appliesTo(String a, String b) =>
      (a == valueA && b == valueB) || (a == valueB && b == valueA);
}

/// Definición de un atributo configurable de un fandom (`fandom_attributes`).
@immutable
class FandomAttributeDefinition {
  const FandomAttributeDefinition({
    required this.id,
    required this.fandomId,
    required this.key,
    required this.label,
    required this.sortOrder,
    required this.options,
    this.matchRules = const [],
  });

  factory FandomAttributeDefinition.fromJson(Map<String, dynamic> json) {
    return FandomAttributeDefinition(
      id: _string(json['id']),
      fandomId: _string(json['fandom_id']),
      key: _string(json['key']),
      label: _string(json['label']),
      sortOrder: _int(json['sort_order']),
      options: [
        for (final option in _jsonObjectList(json['options']))
          FandomAttributeOption.fromJson(option),
      ].where((option) => option.value.isNotEmpty).toList(growable: false),
      matchRules: [
        for (final rule in _jsonObjectList(json['match_rules']))
          ?FandomMatchRule.tryParse(rule),
      ],
    );
  }

  final String id;
  final String fandomId;
  final String key;
  final String label;
  final int sortOrder;
  final List<FandomAttributeOption> options;
  final List<FandomMatchRule> matchRules;

  FandomAttributeOption? optionFor(String value) {
    for (final option in options) {
      if (option.value == value) {
        return option;
      }
    }
    return null;
  }

  bool isValidValue(String value) => optionFor(value) != null;
}

/// Fandom del catálogo curado (`fandoms` + `fandom_attributes`).
@immutable
class FandomCatalogItem {
  const FandomCatalogItem({
    required this.id,
    required this.slug,
    required this.name,
    required this.icon,
    required this.accentColor,
    required this.sortOrder,
    required this.attributes,
    this.description = '',
  });

  /// Parsea una fila de `select('*, fandom_attributes(*)')`.
  factory FandomCatalogItem.fromJson(Map<String, dynamic> json) {
    final attributes = [
      for (final attribute in _jsonObjectList(json['fandom_attributes']))
        FandomAttributeDefinition.fromJson(attribute),
    ]..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    return FandomCatalogItem(
      id: _string(json['id']),
      slug: _string(json['slug']),
      name: _string(json['name']),
      icon: _string(json['icon']),
      accentColor: _string(json['accent_color'], '#8B5CF6'),
      description: _string(json['description']),
      sortOrder: _int(json['sort_order']),
      attributes: List.unmodifiable(attributes),
    );
  }

  /// Parsea la respuesta completa del catálogo, ordenada por `sort_order`.
  static List<FandomCatalogItem> listFromJson(Object? raw) {
    final items = [
      for (final row in _jsonObjectList(raw)) FandomCatalogItem.fromJson(row),
    ]..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    return List.unmodifiable(items);
  }

  final String id;
  final String slug;
  final String name;

  /// Emoji representativo.
  final String icon;

  /// Hex `#RRGGBB`.
  final String accentColor;
  final String description;
  final int sortOrder;
  final List<FandomAttributeDefinition> attributes;

  int get accentColorValue => parseHexColor(accentColor);

  Color get accentColorAsColor => Color(accentColorValue);

  FandomAttributeDefinition? attributeFor(String key) {
    for (final attribute in attributes) {
      if (attribute.key == key) {
        return attribute;
      }
    }
    return null;
  }
}

/// Utilidades de búsqueda sobre el catálogo.
extension FandomCatalogLookup on List<FandomCatalogItem> {
  FandomCatalogItem? byId(String id) {
    for (final item in this) {
      if (item.id == id) {
        return item;
      }
    }
    return null;
  }
}
