import 'package:flutter/foundation.dart';

import '../../profile/domain/fandom_summary.dart';
import '../../profile/domain/intent_mode.dart';
import 'affinity_tag.dart';

/// Filtros inmutables del mazo de descubrimiento.
@immutable
class DiscoveryFilter {
  const DiscoveryFilter({this.fandomIds = const {}, this.intentMode});

  static const DiscoveryFilter empty = DiscoveryFilter();

  /// `fandom.id` o `fandom.slug`; vacío = todos. Con varios basta con que el
  /// candidato tenga **uno** de ellos.
  final Set<String> fandomIds;

  /// `null` = cualquier modo compatible con el del usuario actual.
  final IntentMode? intentMode;

  bool get hasActiveFilters => fandomIds.isNotEmpty || intentMode != null;

  /// Número de categorías de filtro activas (0..2).
  int get activeFilterCount =>
      (fandomIds.isNotEmpty ? 1 : 0) + (intentMode != null ? 1 : 0);

  /// Modos de candidato aceptados al buscar [mode]:
  /// - `dating` → `dating` o `both`
  /// - `friendship` → `friendship` o `both`
  /// - `both` → cualquiera
  static Set<IntentMode> compatibleModes(IntentMode mode) => switch (mode) {
    IntentMode.both => IntentMode.values.toSet(),
    IntentMode.dating || IntentMode.friendship => {mode, IntentMode.both},
  };

  /// Modos aceptados: manda el filtro explícito y, si no hay, [viewerMode].
  Set<IntentMode> acceptedModes({IntentMode viewerMode = IntentMode.both}) =>
      compatibleModes(intentMode ?? viewerMode);

  bool matchesIntentMode(
    IntentMode candidateMode, {
    IntentMode viewerMode = IntentMode.both,
  }) => acceptedModes(viewerMode: viewerMode).contains(candidateMode);

  bool matchesFandoms(Iterable<FandomSummary> fandoms) =>
      fandomIds.isEmpty ||
      fandoms.any(
        (fandom) =>
            fandomIds.contains(fandom.id) || fandomIds.contains(fandom.slug),
      );

  bool matches(
    CandidateProfile candidate, {
    IntentMode viewerMode = IntentMode.both,
  }) =>
      matchesIntentMode(candidate.intentMode, viewerMode: viewerMode) &&
      matchesFandoms(candidate.fandoms);

  DiscoveryFilter copyWith({
    Set<String>? fandomIds,
    IntentMode? intentMode,
    bool clearIntentMode = false,
  }) {
    return DiscoveryFilter(
      fandomIds: fandomIds ?? this.fandomIds,
      intentMode: clearIntentMode ? null : (intentMode ?? this.intentMode),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is DiscoveryFilter &&
      other.intentMode == intentMode &&
      setEquals(other.fandomIds, fandomIds);

  @override
  int get hashCode =>
      Object.hash(intentMode, Object.hashAllUnordered(fandomIds));
}
