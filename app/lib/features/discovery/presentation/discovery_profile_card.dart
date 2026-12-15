import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/fandom_badge.dart';
import '../../profile/presentation/character_sheet_card.dart';
import '../domain/affinity_tag.dart';

/// Tarjeta principal de un candidato en el mazo deslizable.
class DiscoveryProfileCard extends StatelessWidget {
  const DiscoveryProfileCard({
    required this.candidate,
    this.onOpenDetail,
    this.isInteractive = true,
    super.key,
  });

  final CandidateProfile candidate;
  final VoidCallback? onOpenDetail;
  final bool isInteractive;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final accent = candidate.fandoms.isEmpty
        ? AppColors.primary
        : Color(candidate.fandoms.first.accentColorValue);

    return Card(
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: accent.withValues(alpha: 0.45), width: 1.2),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isCompactHeight = constraints.maxHeight < 410;
          final paddingH = isCompactHeight ? 14.0 : 18.0;
          final paddingV = isCompactHeight ? 12.0 : 16.0;
          final avatarSize = isCompactHeight ? 50.0 : 60.0;

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                height: 5,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [accent, AppColors.primary, AppColors.secondary],
                  ),
                ),
              ),
              Container(
                padding: EdgeInsets.fromLTRB(
                  paddingH,
                  paddingV,
                  paddingH,
                  paddingV,
                ),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      accent.withValues(alpha: 0.28),
                      AppColors.primary.withValues(alpha: 0.18),
                      AppColors.surface,
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        FandomBadge(
                          label: '${candidate.compatibilityPercent}% afinidad',
                          icon: Icons.bolt_rounded,
                          variant: FandomBadgeVariant.affinity,
                          compact: true,
                        ),
                        FandomBadge(
                          label: candidate.intentMode.label,
                          icon: intentModeIcon(candidate.intentMode),
                          accentColor: AppColors.matchAccent,
                          compact: true,
                        ),
                      ],
                    ),
                    SizedBox(height: isCompactHeight ? 10 : 14),
                    Row(
                      children: [
                        CharacterAvatar(
                          displayName: candidate.displayName,
                          avatarUrl: candidate.avatarUrl,
                          size: avatarSize,
                          accentColor: accent,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${candidate.displayName}, ${candidate.age}',
                                style: isCompactHeight
                                    ? textTheme.titleLarge
                                    : textTheme.headlineMedium,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 2),
                              Row(
                                children: [
                                  const Icon(
                                    Icons.location_on_outlined,
                                    size: 15,
                                    color: AppColors.textSecondary,
                                  ),
                                  const SizedBox(width: 4),
                                  Expanded(
                                    child: Text(
                                      candidate.city,
                                      overflow: TextOverflow.ellipsis,
                                      style: textTheme.bodyMedium,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ShaderMask(
                  shaderCallback: (bounds) => const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.white, Colors.white, Colors.transparent],
                    stops: [0.0, 0.88, 1.0],
                  ).createShader(bounds),
                  blendMode: BlendMode.dstIn,
                  child: ClipRect(
                    child: SingleChildScrollView(
                      physics: const NeverScrollableScrollPhysics(),
                      padding: EdgeInsets.fromLTRB(
                        paddingH,
                        isCompactHeight ? 10 : 14,
                        paddingH,
                        14,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (candidate.highlights.isNotEmpty) ...[
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                for (final tag in candidate.highlights)
                                  FandomBadge(
                                    label: tag.label,
                                    emoji: tag.emoji,
                                    compact: isCompactHeight,
                                    variant: tag.type == AffinityTagType.affinity
                                        ? FandomBadgeVariant.affinity
                                        : FandomBadgeVariant.duel,
                                  ),
                              ],
                            ),
                            SizedBox(height: isCompactHeight ? 8 : 12),
                          ],
                          if (candidate.bio.isNotEmpty) ...[
                            Text(
                              candidate.bio,
                              style: textTheme.bodyLarge?.copyWith(
                                fontSize: isCompactHeight ? 13.5 : 14.5,
                              ),
                              maxLines: isCompactHeight ? 2 : 3,
                              overflow: TextOverflow.ellipsis,
                            ),
                            SizedBox(height: isCompactHeight ? 8 : 12),
                          ],
                          if (candidate.fandoms.isNotEmpty) ...[
                            Text(
                              'Fandoms y atributos',
                              style: textTheme.labelLarge?.copyWith(
                                color: AppColors.textSecondary,
                                fontSize: 12,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                for (final fandom in candidate.fandoms)
                                  FandomBadge(
                                    label: fandom.badgeLabel,
                                    emoji: fandom.emoji,
                                    accentColor: Color(fandom.accentColorValue),
                                    compact: true,
                                  ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              if (onOpenDetail != null)
                Container(
                  padding: EdgeInsets.fromLTRB(
                    paddingH,
                    4,
                    paddingH,
                    isCompactHeight ? 8 : 12,
                  ),
                  decoration: const BoxDecoration(
                    border: Border(top: BorderSide(color: AppColors.border)),
                  ),
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      key: isInteractive
                          ? const Key('open-candidate-detail')
                          : null,
                      onPressed: isInteractive ? onOpenDetail : null,
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.secondary,
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                      ),
                      icon: const Icon(Icons.auto_stories_rounded, size: 17),
                      label: const Text('Ver ficha completa'),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
