import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/fandom_badge.dart';
import '../../profile/presentation/character_sheet_card.dart';
import '../domain/affinity_tag.dart';
import 'discovery_deck_controller.dart';

/// Muestra el modal celebratorio de *"¡Es un Match!"*.
Future<void> showMatchCelebrationDialog(
  BuildContext context, {
  required DeckMatchEvent event,
}) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Cerrar modal de match',
    barrierColor: Colors.black.withValues(alpha: 0.78),
    transitionDuration: const Duration(milliseconds: 240),
    pageBuilder: (dialogContext, animation, secondaryAnimation) {
      return MatchCelebrationDialog(
        event: event,
        onGoToChat: () {
          Navigator.of(dialogContext).pop();
          if (context.mounted) {
            context.pushNamed(
              AppRouteNames.chat,
              pathParameters: {'matchId': event.matchId},
            );
          }
        },
        onKeepSwiping: () => Navigator.of(dialogContext).pop(),
      );
    },
    transitionBuilder: (context, animation, secondaryAnimation, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutBack,
      );
      return FadeTransition(
        opacity: animation,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.88, end: 1.0).animate(curved),
          child: child,
        ),
      );
    },
  );
}

/// Modal celebratorio geek/neón al producirse una coincidencia mutua.
class MatchCelebrationDialog extends StatelessWidget {
  const MatchCelebrationDialog({
    required this.event,
    required this.onGoToChat,
    required this.onKeepSwiping,
    super.key,
  });

  final DeckMatchEvent event;
  final VoidCallback onGoToChat;
  final VoidCallback onKeepSwiping;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final candidate = event.candidate;
    final candidateAccent = candidate.fandoms.isEmpty
        ? AppColors.matchAccent
        : Color(candidate.fandoms.first.accentColorValue);
    final previewIcebreakers = event.icebreakers.take(2).toList(growable: false);

    final maxHeight = MediaQuery.sizeOf(context).height * 0.88;

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 440, maxHeight: maxHeight),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(26),
            gradient: const LinearGradient(
              colors: [
                AppColors.matchAccent,
                AppColors.primary,
                AppColors.secondary,
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            boxShadow: [
              BoxShadow(
                color: AppColors.matchAccent.withValues(alpha: 0.35),
                blurRadius: 28,
                spreadRadius: 2,
              ),
            ],
          ),
          padding: const EdgeInsets.all(2),
          child: Container(
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(24),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Center(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.matchAccent.withValues(
                                alpha: 0.18,
                              ),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: AppColors.matchAccent.withValues(
                                  alpha: 0.6,
                                ),
                              ),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.auto_awesome_rounded,
                                  size: 15,
                                  color: AppColors.matchAccent,
                                ),
                                SizedBox(width: 6),
                                Text(
                                  'NUEVA CONEXIÓN',
                                  style: TextStyle(
                                    color: AppColors.matchAccent,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 1.0,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          '¡Es un Match!',
                          textAlign: TextAlign.center,
                          style: textTheme.headlineMedium?.copyWith(
                            fontSize: 26,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Tú y ${candidate.displayName} tenéis un ${candidate.compatibilityPercent}% de afinidad.',
                          textAlign: TextAlign.center,
                          style: textTheme.bodyMedium,
                        ),
                        const SizedBox(height: 16),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Flexible(
                              child: Column(
                                children: [
                                  CharacterAvatar(
                                    displayName: event.viewerName,
                                    avatarUrl: event.viewerAvatarUrl,
                                    size: 62,
                                    accentColor: AppColors.primary,
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    event.viewerName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: textTheme.labelLarge,
                                  ),
                                ],
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                              ),
                              child: Container(
                                width: 38,
                                height: 38,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: AppColors.matchAccent.withValues(
                                    alpha: 0.2,
                                  ),
                                  border: Border.all(
                                    color: AppColors.matchAccent.withValues(
                                      alpha: 0.7,
                                    ),
                                  ),
                                ),
                                child: const Icon(
                                  Icons.favorite_rounded,
                                  color: AppColors.matchAccent,
                                  size: 20,
                                ),
                              ),
                            ),
                            Flexible(
                              child: Column(
                                children: [
                                  CharacterAvatar(
                                    displayName: candidate.displayName,
                                    size: 62,
                                    accentColor: candidateAccent,
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    candidate.displayName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: textTheme.labelLarge,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        if (event.highlights.isNotEmpty) ...[
                          const SizedBox(height: 14),
                          Wrap(
                            alignment: WrapAlignment.center,
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              for (final tag in event.highlights)
                                FandomBadge(
                                  label: tag.label,
                                  emoji: tag.emoji,
                                  compact: true,
                                  variant: tag.type == AffinityTagType.affinity
                                      ? FandomBadgeVariant.affinity
                                      : FandomBadgeVariant.duel,
                                ),
                            ],
                          ),
                        ],
                        if (previewIcebreakers.isNotEmpty) ...[
                          const SizedBox(height: 14),
                          Text(
                            'Ideas para romper el hielo',
                            style: textTheme.labelLarge?.copyWith(
                              color: AppColors.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 8),
                          for (final prompt in previewIcebreakers) ...[
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 9,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.surfaceElevated,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: AppColors.secondary.withValues(
                                    alpha: 0.35,
                                  ),
                                ),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Padding(
                                    padding: EdgeInsets.only(top: 2),
                                    child: Icon(
                                      Icons.auto_awesome_rounded,
                                      size: 15,
                                      color: AppColors.secondary,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      prompt,
                                      style: textTheme.bodyMedium?.copyWith(
                                        color: AppColors.textPrimary,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 8),
                          ],
                        ],
                      ],
                    ),
                  ),
                ),
                const Divider(),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      FilledButton.icon(
                        key: const Key('match-go-chat-button'),
                        onPressed: onGoToChat,
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.matchAccent,
                        ),
                        icon: const Icon(Icons.chat_bubble_rounded, size: 19),
                        label: const Text('Ir al chat'),
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton(
                        key: const Key('match-keep-swiping-button'),
                        onPressed: onKeepSwiping,
                        child: const Text('Seguir descubriendo'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
