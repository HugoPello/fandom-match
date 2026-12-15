import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/fandom_badge.dart';
import '../../profile/presentation/character_sheet_card.dart';
import '../domain/affinity_tag.dart';
import 'discovery_deck_controller.dart';

/// Abre la hoja modal con la ficha completa del candidato y devuelve la acción
/// de swipe elegida desde la barra inferior (o `null` si solo se cerró).
Future<DeckSwipeAction?> showCandidateDetailSheet(
  BuildContext context, {
  required CandidateProfile candidate,
}) {
  return showModalBottomSheet<DeckSwipeAction>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (context) => CandidateDetailSheet(candidate: candidate),
  );
}

/// Detalle expandible de un candidato reutilizando [CharacterSheetCard].
class CandidateDetailSheet extends StatelessWidget {
  const CandidateDetailSheet({required this.candidate, super.key});

  final CandidateProfile candidate;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final maxHeight = MediaQuery.sizeOf(context).height * 0.88;
    final profileSummary = candidate.toCharacterProfileSummary();

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 10),
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.border,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 12, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text('Ficha completa', style: textTheme.titleLarge),
                ),
                FandomBadge(
                  label: '${candidate.compatibilityPercent}% afinidad',
                  icon: Icons.bolt_rounded,
                  variant: FandomBadgeVariant.affinity,
                  compact: true,
                ),
                const SizedBox(width: 4),
                IconButton(
                  tooltip: 'Cerrar',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
          ),
          const Divider(),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  CharacterSheetCard(profile: profileSummary),
                  if (candidate.highlights.isNotEmpty) ...[
                    const SizedBox(height: 18),
                    Text('Afinidades y duelos', style: textTheme.titleMedium),
                    const SizedBox(height: 10),
                    for (final tag in candidate.highlights) ...[
                      _AffinityTagExplanationTile(tag: tag),
                      const SizedBox(height: 10),
                    ],
                  ],
                ],
              ),
            ),
          ),
          const Divider(),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      key: const Key('detail-pass-button'),
                      onPressed: () =>
                          Navigator.of(context).pop(DeckSwipeAction.pass),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.error,
                        side: BorderSide(
                          color: AppColors.error.withValues(alpha: 0.6),
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 12,
                        ),
                      ),
                      icon: const Icon(Icons.close_rounded, size: 18),
                      label: const Text(
                        'Pasar',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      key: const Key('detail-super-button'),
                      onPressed: () =>
                          Navigator.of(context).pop(DeckSwipeAction.superLike),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.secondary,
                        side: BorderSide(
                          color: AppColors.secondary.withValues(alpha: 0.65),
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 12,
                        ),
                      ),
                      icon: const Icon(Icons.star_rounded, size: 18),
                      label: const Text(
                        'Super',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton.icon(
                      key: const Key('detail-like-button'),
                      onPressed: () =>
                          Navigator.of(context).pop(DeckSwipeAction.like),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.matchAccent,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 12,
                        ),
                      ),
                      icon: const Icon(Icons.favorite_rounded, size: 18),
                      label: const Text(
                        'Like',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AffinityTagExplanationTile extends StatelessWidget {
  const _AffinityTagExplanationTile({required this.tag});

  final AffinityTag tag;

  @override
  Widget build(BuildContext context) {
    final isDuel = tag.type == AffinityTagType.duel;
    final accent = isDuel ? AppColors.clashAccent : AppColors.secondary;
    final description = isDuel
        ? 'Choque amistoso entre vuestras elecciones: perfecto para empezar con debate.'
        : 'Coincidencia directa en vuestras fichas de personaje.';

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surfaceElevated,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: accent.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FandomBadge(
            label: tag.label,
            emoji: tag.emoji,
            variant: isDuel
                ? FandomBadgeVariant.duel
                : FandomBadgeVariant.affinity,
            compact: true,
          ),
          const SizedBox(height: 8),
          Text(description, style: Theme.of(context).textTheme.bodyMedium),
        ],
      ),
    );
  }
}
