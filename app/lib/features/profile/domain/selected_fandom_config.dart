import 'package:flutter/foundation.dart';

import 'fandom_catalog.dart';
import 'fandom_summary.dart';

/// Fandom elegido por el usuario junto con sus atributos (`user_fandoms`).
@immutable
class SelectedFandomConfig {
  const SelectedFandomConfig({
    required this.fandomId,
    this.selectedAttributes = const {},
    this.sortOrder = 0,
  });

  /// Parsea una fila de `public.user_fandoms`.
  factory SelectedFandomConfig.fromJson(Map<String, dynamic> json) {
    final raw = json['attributes'];
    final attributes = <String, String>{};
    if (raw is Map) {
      raw.forEach((key, value) {
        if (key != null && value != null) {
          attributes[key.toString()] = value.toString();
        }
      });
    }
    final sort = json['sort_order'];
    return SelectedFandomConfig(
      fandomId: (json['fandom_id'] ?? '').toString(),
      selectedAttributes: Map.unmodifiable(attributes),
      sortOrder: sort is num ? sort.toInt() : int.tryParse('$sort') ?? 0,
    );
  }

  final String fandomId;

  /// `attribute.key -> option.value` (ej. `{'house': 'gryffindor'}`).
  final Map<String, String> selectedAttributes;
  final int sortOrder;

  SelectedFandomConfig copyWith({
    Map<String, String>? selectedAttributes,
    int? sortOrder,
  }) {
    return SelectedFandomConfig(
      fandomId: fandomId,
      selectedAttributes: selectedAttributes ?? this.selectedAttributes,
      sortOrder: sortOrder ?? this.sortOrder,
    );
  }

  /// Devuelve una copia con [key] fijado a [value], o eliminado si es `null`.
  SelectedFandomConfig withAttribute(String key, String? value) {
    final next = Map<String, String>.of(selectedAttributes);
    if (value == null) {
      next.remove(key);
    } else {
      next[key] = value;
    }
    return copyWith(selectedAttributes: Map.unmodifiable(next));
  }

  /// Fila lista para `upsert` en `public.user_fandoms`.
  Map<String, dynamic> toUserFandomRow(String userId) => {
    'user_id': userId,
    'fandom_id': fandomId,
    'attributes': selectedAttributes,
    'sort_order': sortOrder,
  };

  /// Construye el [FandomSummary] con etiquetas legibles (`option.label`)
  /// ordenadas según el `sort_order` de los atributos del catálogo.
  /// Ignora claves o valores que ya no existan en el catálogo.
  FandomSummary toFandomSummary(FandomCatalogItem fandom) {
    final labels = <String, String>{};
    for (final attribute in fandom.attributes) {
      final value = selectedAttributes[attribute.key];
      if (value == null) {
        continue;
      }
      final option = attribute.optionFor(value);
      if (option != null) {
        labels[attribute.key] = option.label;
      }
    }
    return FandomSummary(
      id: fandom.id,
      slug: fandom.slug,
      name: fandom.name,
      emoji: fandom.icon,
      accentColorValue: fandom.accentColorValue,
      attributes: Map.unmodifiable(labels),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is SelectedFandomConfig &&
      other.fandomId == fandomId &&
      other.sortOrder == sortOrder &&
      mapEquals(other.selectedAttributes, selectedAttributes);

  @override
  int get hashCode => Object.hash(
    fandomId,
    sortOrder,
    Object.hashAllUnordered(
      selectedAttributes.entries.map((e) => Object.hash(e.key, e.value)),
    ),
  );
}

/// Convierte selecciones en resúmenes visuales, descartando fandoms
/// desconocidos en el catálogo.
List<FandomSummary> buildFandomSummaries(
  List<SelectedFandomConfig> selections,
  List<FandomCatalogItem> catalog,
) {
  final sorted = [...selections]
    ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
  return [
    for (final selection in sorted)
      if (catalog.byId(selection.fandomId) case final fandom?)
        selection.toFandomSummary(fandom),
  ];
}
