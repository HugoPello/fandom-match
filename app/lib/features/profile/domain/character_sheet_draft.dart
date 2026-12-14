import 'package:flutter/foundation.dart';

import 'fandom_catalog.dart';
import 'fandom_summary.dart';
import 'intent_mode.dart';
import 'selected_fandom_config.dart';

/// Campo de la ficha al que pertenece un error de validación.
enum CharacterSheetField { displayName, age, city, bio, fandoms, attributes }

/// Error de validación de dominio con mensaje en español.
@immutable
class CharacterSheetIssue {
  const CharacterSheetIssue(this.field, this.message, {this.fandomId});

  final CharacterSheetField field;
  final String message;

  /// Fandom afectado (solo para [CharacterSheetField.attributes]).
  final String? fandomId;

  @override
  String toString() => 'CharacterSheetIssue(${field.name}: $message)';
}

/// Se lanza al intentar persistir una ficha inválida.
class CharacterSheetValidationException implements Exception {
  const CharacterSheetValidationException(this.issues);

  final List<CharacterSheetIssue> issues;

  String get message => issues.isEmpty
      ? 'La ficha no es válida.'
      : issues.map((issue) => issue.message).join('\n');

  @override
  String toString() => 'CharacterSheetValidationException: $message';
}

/// Reglas puras de la ficha de personaje (alineadas con los CHECK SQL).
abstract final class CharacterSheetRules {
  static const int displayNameMin = 2;
  static const int displayNameMax = 40;
  static const int minAge = 18;
  static const int maxAge = 120;
  static const int cityMin = 2;
  static const int cityMax = 60;
  static const int bioMax = 500;
  static const int minFandoms = 1;
  static const int maxFandoms = 5;
  static const int minAttributesPerFandom = 1;
  static const int maxAttributesPerFandom = 2;

  static String? validateDisplayName(String? value) {
    final length = (value ?? '').trim().length;
    if (length == 0) {
      return 'Escribe tu nombre o alias.';
    }
    if (length < displayNameMin || length > displayNameMax) {
      return 'El nombre debe tener entre $displayNameMin y $displayNameMax caracteres.';
    }
    return null;
  }

  static String? validateAge(int? age) {
    if (age == null) {
      return 'Indica tu edad.';
    }
    if (age < minAge) {
      return 'Debes tener al menos $minAge años.';
    }
    if (age > maxAge) {
      return 'Introduce una edad válida (máx. $maxAge).';
    }
    return null;
  }

  /// Valida la edad escrita en un campo de texto.
  static String? validateAgeText(String? text) {
    final trimmed = (text ?? '').trim();
    if (trimmed.isEmpty) {
      return 'Indica tu edad.';
    }
    final parsed = int.tryParse(trimmed);
    if (parsed == null) {
      return 'La edad debe ser un número entero.';
    }
    return validateAge(parsed);
  }

  static String? validateCity(String? value) {
    final length = (value ?? '').trim().length;
    if (length == 0) {
      return 'Indica tu ciudad o región.';
    }
    if (length < cityMin || length > cityMax) {
      return 'La ciudad debe tener entre $cityMin y $cityMax caracteres.';
    }
    return null;
  }

  static String? validateBio(String? value) {
    if ((value ?? '').trim().length > bioMax) {
      return 'La bio no puede superar los $bioMax caracteres.';
    }
    return null;
  }
}

/// Borrador editable e inmutable de la ficha de personaje.
@immutable
class CharacterSheetDraft {
  const CharacterSheetDraft({
    this.displayName = '',
    this.age,
    this.city = '',
    this.bio = '',
    this.intentMode = IntentMode.both,
    this.selectedFandoms = const [],
    this.avatarUrl,
  });

  final String displayName;
  final int? age;
  final String city;
  final String bio;
  final IntentMode intentMode;
  final List<SelectedFandomConfig> selectedFandoms;
  final String? avatarUrl;

  CharacterSheetDraft copyWith({
    String? displayName,
    int? age,
    bool clearAge = false,
    String? city,
    String? bio,
    IntentMode? intentMode,
    List<SelectedFandomConfig>? selectedFandoms,
    String? avatarUrl,
    bool clearAvatar = false,
  }) {
    return CharacterSheetDraft(
      displayName: displayName ?? this.displayName,
      age: clearAge ? null : (age ?? this.age),
      city: city ?? this.city,
      bio: bio ?? this.bio,
      intentMode: intentMode ?? this.intentMode,
      selectedFandoms: selectedFandoms ?? this.selectedFandoms,
      avatarUrl: clearAvatar ? null : (avatarUrl ?? this.avatarUrl),
    );
  }

  /// Fandoms con `sortOrder` reasignado según su posición (0..n-1).
  List<SelectedFandomConfig> get orderedFandoms => [
    for (var i = 0; i < selectedFandoms.length; i++)
      selectedFandoms[i].copyWith(sortOrder: i),
  ];

  /// Errores de identidad (paso 1 del wizard).
  List<CharacterSheetIssue> validateIdentity() {
    return [
      if (CharacterSheetRules.validateDisplayName(displayName) case final m?)
        CharacterSheetIssue(CharacterSheetField.displayName, m),
      if (CharacterSheetRules.validateAge(age) case final m?)
        CharacterSheetIssue(CharacterSheetField.age, m),
      if (CharacterSheetRules.validateCity(city) case final m?)
        CharacterSheetIssue(CharacterSheetField.city, m),
      if (CharacterSheetRules.validateBio(bio) case final m?)
        CharacterSheetIssue(CharacterSheetField.bio, m),
    ];
  }

  /// Errores de selección de fandoms (paso 2 del wizard).
  List<CharacterSheetIssue> validateFandomSelection(
    List<FandomCatalogItem> catalog,
  ) {
    final issues = <CharacterSheetIssue>[];
    final count = selectedFandoms.length;
    if (count < CharacterSheetRules.minFandoms) {
      issues.add(
        const CharacterSheetIssue(
          CharacterSheetField.fandoms,
          'Elige al menos 1 fandom.',
        ),
      );
    } else if (count > CharacterSheetRules.maxFandoms) {
      issues.add(
        const CharacterSheetIssue(
          CharacterSheetField.fandoms,
          'Puedes elegir como máximo 5 fandoms.',
        ),
      );
    }
    final ids = selectedFandoms.map((f) => f.fandomId).toList();
    if (ids.toSet().length != ids.length) {
      issues.add(
        const CharacterSheetIssue(
          CharacterSheetField.fandoms,
          'Hay fandoms repetidos en tu selección.',
        ),
      );
    }
    for (final id in ids) {
      if (catalog.byId(id) == null) {
        issues.add(
          CharacterSheetIssue(
            CharacterSheetField.fandoms,
            'El fandom "$id" no existe en el catálogo.',
            fandomId: id,
          ),
        );
      }
    }
    return issues;
  }

  /// Errores de atributos por fandom (paso 3 del wizard).
  List<CharacterSheetIssue> validateAttributes(
    List<FandomCatalogItem> catalog,
  ) {
    final issues = <CharacterSheetIssue>[];
    for (final selection in selectedFandoms) {
      final fandom = catalog.byId(selection.fandomId);
      if (fandom == null) {
        continue;
      }
      final chosen = selection.selectedAttributes;
      if (chosen.length < CharacterSheetRules.minAttributesPerFandom) {
        issues.add(
          CharacterSheetIssue(
            CharacterSheetField.attributes,
            'Elige al menos 1 atributo para ${fandom.name}.',
            fandomId: fandom.id,
          ),
        );
        continue;
      }
      if (chosen.length > CharacterSheetRules.maxAttributesPerFandom) {
        issues.add(
          CharacterSheetIssue(
            CharacterSheetField.attributes,
            'Elige como máximo 2 atributos para ${fandom.name}.',
            fandomId: fandom.id,
          ),
        );
      }
      for (final entry in chosen.entries) {
        final attribute = fandom.attributeFor(entry.key);
        if (attribute == null || !attribute.isValidValue(entry.value)) {
          issues.add(
            CharacterSheetIssue(
              CharacterSheetField.attributes,
              'Opción no válida para ${fandom.name}: ${entry.key}.',
              fandomId: fandom.id,
            ),
          );
        }
      }
    }
    return issues;
  }

  /// Validación completa de la ficha antes de persistir.
  List<CharacterSheetIssue> validate(List<FandomCatalogItem> catalog) => [
    ...validateIdentity(),
    ...validateFandomSelection(catalog),
    ...validateAttributes(catalog),
  ];

  bool isValid(List<FandomCatalogItem> catalog) => validate(catalog).isEmpty;

  /// Lanza [CharacterSheetValidationException] si la ficha no es válida.
  void ensureValid(List<FandomCatalogItem> catalog) {
    final issues = validate(catalog);
    if (issues.isNotEmpty) {
      throw CharacterSheetValidationException(issues);
    }
  }

  /// Fila para `upsert` en `public.profiles` (nunca marca `is_demo`).
  /// Si [onboardingCompleted] es `null`, no altera la columna existente.
  Map<String, dynamic> toProfileRow(
    String userId, {
    bool? onboardingCompleted = true,
  }) => {
    'id': userId,
    'display_name': displayName.trim(),
    'age': age,
    'city': city.trim(),
    'bio': bio.trim(),
    'avatar_url': avatarUrl,
    'intent_mode': intentMode.value,
    'onboarding_completed': ?onboardingCompleted,
    'is_demo': false,
  };

  /// Resumen visual de la ficha (vista previa y tarjeta de swipe).
  CharacterProfileSummary toSummary({
    required String id,
    required List<FandomCatalogItem> catalog,
    bool onboardingCompleted = true,
  }) {
    return CharacterProfileSummary(
      id: id,
      displayName: displayName.trim(),
      age: age ?? 0,
      city: city.trim(),
      bio: bio.trim(),
      intentMode: intentMode,
      fandoms: buildFandomSummaries(orderedFandoms, catalog),
      avatarUrl: avatarUrl,
      onboardingCompleted: onboardingCompleted,
    );
  }
}

/// `fandom_id`s que hay que borrar de `user_fandoms` antes del upsert para no
/// superar nunca el tope de 5 del trigger `enforce_max_user_fandoms()`.
List<String> fandomIdsToRemove({
  required Iterable<String> existing,
  required Iterable<String> next,
}) {
  final keep = next.toSet();
  return [
    for (final id in existing.toSet())
      if (!keep.contains(id)) id,
  ];
}
