import 'package:flutter/foundation.dart';

import '../../profile/domain/fandom_catalog.dart';
import '../../profile/domain/selected_fandom_config.dart';
import 'affinity_tag.dart';

/// Búsqueda tolerante: los datos locales usan slugs y Supabase usa UUIDs.
extension FandomCatalogReferenceLookup on List<FandomCatalogItem> {
  /// Resuelve [reference] por `item.id` y, si no existe, por `item.slug`.
  FandomCatalogItem? byIdOrSlug(String reference) {
    final matchById = byId(reference);
    if (matchById != null) {
      return matchById;
    }
    for (final item in this) {
      if (item.slug == reference) {
        return item;
      }
    }
    return null;
  }
}

/// Resultado de comparar dos fichas de personaje.
@immutable
class AffinityResult {
  const AffinityResult({
    required this.compatibilityPercent,
    required this.highlights,
    required this.icebreakers,
    required this.sharedFandomSlugs,
  });

  final int compatibilityPercent;
  final List<AffinityTag> highlights;
  final List<String> icebreakers;
  final List<String> sharedFandomSlugs;
}

/// Motor puro y determinista de afinidades, duelos y rompehielos.
class AffinityEngine {
  const AffinityEngine();

  static const int maxHighlights = 4;
  static const int icebreakerCount = 3;

  // Con fandoms en común: base + puntos por fandom + bonus por regla.
  static const int _sharedBase = 48;
  static const int _pointsPerSharedFandom = 10;
  static const int _pointsPerAffinity = 7;
  static const int _pointsPerClash = 4;
  static const int _sharedMin = 40;
  static const int _sharedMax = 99;

  // Sin fandoms en común: más universos del candidato = más por descubrir.
  static const int _unsharedMin = 35;
  static const int _unsharedMax = 55;
  static const int _pointsPerUnsharedFandom = 3;

  static const String _affinityEmoji = '✨';
  static const String _duelEmoji = '⚔️';

  AffinityResult evaluate({
    required List<SelectedFandomConfig> viewerFandoms,
    required List<SelectedFandomConfig> candidateFandoms,
    required List<FandomCatalogItem> catalog,
  }) {
    final viewer = _resolve(viewerFandoms, catalog);
    final candidate = _resolve(candidateFandoms, catalog);
    final shared = [
      for (final entry in viewer.values)
        if (candidate.containsKey(entry.fandom.id)) entry.fandom,
    ];

    final ruleHits = <_RuleHit>[];
    final fallbackTags = <AffinityTag>[];
    final seenLabels = <String>{};
    for (final fandom in shared) {
      final hits = _matchRules(
        fandom,
        viewer[fandom.id]!.attributes,
        candidate[fandom.id]!.attributes,
      );
      if (hits.isEmpty) {
        final label = 'Ambos fans de ${fandom.name}';
        if (seenLabels.add(label)) {
          fallbackTags.add(
            AffinityTag(
              label: label,
              type: AffinityTagType.affinity,
              emoji: fandom.icon.isEmpty ? _affinityEmoji : fandom.icon,
            ),
          );
        }
      }
      ruleHits.addAll(hits.where((hit) => seenLabels.add(hit.tag.label)));
    }

    final ranked = _prioritize(ruleHits);
    return AffinityResult(
      compatibilityPercent: _score(
        sharedCount: shared.length,
        affinityCount: ruleHits.where((hit) => !hit.isDuel).length,
        clashCount: ruleHits.where((hit) => hit.isDuel).length,
        candidateFandomCount: candidate.length,
      ),
      highlights: List.unmodifiable(
        [
          for (final hit in ranked) hit.tag,
          ...fallbackTags,
        ].take(maxHighlights),
      ),
      icebreakers: _buildIcebreakers(
        ranked: ranked,
        shared: shared,
        candidate: [for (final entry in candidate.values) entry.fandom],
      ),
      sharedFandomSlugs: List.unmodifiable(shared.map((fandom) => fandom.slug)),
    );
  }

  /// Indexa por `fandom.id` del catálogo, descartando fandoms desconocidos y
  /// repetidos (gana la primera selección).
  Map<String, _ResolvedSelection> _resolve(
    List<SelectedFandomConfig> selections,
    List<FandomCatalogItem> catalog,
  ) {
    final resolved = <String, _ResolvedSelection>{};
    for (final selection in selections) {
      final fandom = catalog.byIdOrSlug(selection.fandomId);
      if (fandom != null) {
        resolved.putIfAbsent(
          fandom.id,
          () => _ResolvedSelection(fandom, selection.selectedAttributes),
        );
      }
    }
    return resolved;
  }

  List<_RuleHit> _matchRules(
    FandomCatalogItem fandom,
    Map<String, String> viewerAttributes,
    Map<String, String> candidateAttributes,
  ) {
    final hits = <_RuleHit>[];
    for (final attribute in fandom.attributes) {
      final viewerValue = viewerAttributes[attribute.key];
      final candidateValue = candidateAttributes[attribute.key];
      if (viewerValue == null || candidateValue == null) {
        continue;
      }
      final isExact = viewerValue == candidateValue;
      for (final rule in attribute.matchRules) {
        // Sin etiqueta no hay nada que mostrar: se ignora la regla.
        if (rule.badgeLabel.isEmpty ||
            !rule.appliesTo(viewerValue, candidateValue)) {
          continue;
        }
        final isDuel = rule.type == FandomMatchRuleType.clash;
        final optionEmoji = isExact
            ? attribute.optionFor(viewerValue)?.emoji ?? ''
            : '';
        hits.add(
          _RuleHit(
            tag: AffinityTag(
              label: rule.badgeLabel,
              type: isDuel ? AffinityTagType.duel : AffinityTagType.affinity,
              emoji: isDuel
                  ? _duelEmoji
                  : (optionEmoji.isEmpty ? _affinityEmoji : optionEmoji),
            ),
            icebreaker: rule.icebreaker.trim(),
            isExact: isExact,
          ),
        );
      }
    }
    return hits;
  }

  /// Mejor afinidad + mejor duelo delante; el resto conserva su orden.
  /// La mejor afinidad es la primera con valores idénticos en ambas fichas
  /// (ej. «Ambos Rebeldes») o, en su defecto, la primera complementaria.
  List<_RuleHit> _prioritize(List<_RuleHit> hits) {
    final affinities = hits.where((hit) => !hit.isDuel);
    final bestAffinity =
        affinities.where((hit) => hit.isExact).firstOrNull ??
        affinities.firstOrNull;
    final bestDuel = hits.where((hit) => hit.isDuel).firstOrNull;
    return [
      ?bestAffinity,
      ?bestDuel,
      for (final hit in hits)
        if (!identical(hit, bestAffinity) && !identical(hit, bestDuel)) hit,
    ];
  }

  int _score({
    required int sharedCount,
    required int affinityCount,
    required int clashCount,
    required int candidateFandomCount,
  }) {
    if (sharedCount == 0) {
      return (_unsharedMin + candidateFandomCount * _pointsPerUnsharedFandom)
          .clamp(_unsharedMin, _unsharedMax);
    }
    return (_sharedBase +
            sharedCount * _pointsPerSharedFandom +
            affinityCount * _pointsPerAffinity +
            clashCount * _pointsPerClash)
        .clamp(_sharedMin, _sharedMax);
  }

  List<String> _buildIcebreakers({
    required List<_RuleHit> ranked,
    required List<FandomCatalogItem> shared,
    required List<FandomCatalogItem> candidate,
  }) {
    final templates = shared.isNotEmpty ? _sharedTemplates : _curiousTemplates;
    final fandoms = shared.isNotEmpty ? shared : candidate;
    // El Set conserva el orden de inserción y elimina duplicados.
    final suggestions = <String>{
      for (final hit in ranked)
        if (hit.icebreaker.isNotEmpty) hit.icebreaker,
      for (final template in templates)
        for (final fandom in fandoms) template(fandom.name),
      ..._genericIcebreakers,
    };
    return List.unmodifiable(suggestions.take(icebreakerCount));
  }

  static final List<String Function(String name)> _sharedTemplates = [
    (name) =>
        'Tenemos $name en común: ¿cómo empezó tu historia con este universo?',
    (name) =>
        '¿Cuál es tu momento favorito de $name? Yo tengo el mío clarísimo.',
    (name) =>
        'Si pudieras vivir un día en el universo de $name, ¿qué harías primero?',
  ];

  static final List<String Function(String name)> _curiousTemplates = [
    (name) =>
        'Todavía no conozco bien $name: ¿por dónde me recomiendas empezar?',
    (name) => 'Convénceme en tres frases de darle una oportunidad a $name.',
    (name) => '¿Qué es lo que más te engancha de $name?',
  ];

  static const List<String> _genericIcebreakers = [
    '¿Qué universo de ficción te llevarías a una isla desierta?',
    '¿Cuál ha sido tu última gran obsesión geek?',
    'Si montáramos una party, ¿qué papel tendrías tú?',
  ];
}

class _ResolvedSelection {
  const _ResolvedSelection(this.fandom, this.attributes);

  final FandomCatalogItem fandom;
  final Map<String, String> attributes;
}

class _RuleHit {
  const _RuleHit({
    required this.tag,
    required this.icebreaker,
    required this.isExact,
  });

  final AffinityTag tag;
  final String icebreaker;

  /// Ambas fichas tienen exactamente el mismo valor.
  final bool isExact;

  bool get isDuel => tag.type == AffinityTagType.duel;
}
