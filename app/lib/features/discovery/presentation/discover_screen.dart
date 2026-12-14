import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/fandom_badge.dart';
import '../../../core/widgets/supabase_status_banner.dart';
import '../data/discovery_repository.dart';
import '../domain/affinity_tag.dart';

/// Pantalla principal de descubrimiento (mockup funcional del mazo para Fase 1).
class DiscoverScreen extends ConsumerStatefulWidget {
  const DiscoverScreen({super.key});

  @override
  ConsumerState<DiscoverScreen> createState() => _DiscoverScreenState();
}

class _DiscoverScreenState extends ConsumerState<DiscoverScreen> {
  int _currentIndex = 0;

  void _advanceCandidate(int total, String actionLabel) {
    if (total == 0) {
      return;
    }
    setState(() {
      _currentIndex = (_currentIndex + 1) % total;
    });
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('$actionLabel registrado en vista previa'),
          duration: const Duration(milliseconds: 1400),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final candidates = ref.watch(sampleCandidatesProvider);
    final textTheme = Theme.of(context).textTheme;
    final candidate = candidates.isEmpty
        ? null
        : candidates[_currentIndex % candidates.length];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Fandom Match'),
        actions: [
          IconButton(
            tooltip: 'Onboarding',
            onPressed: () => context.push(AppRoutes.onboarding),
            icon: const Icon(Icons.auto_fix_high_rounded),
          ),
          IconButton(
            tooltip: 'Acceso',
            onPressed: () => context.push(AppRoutes.login),
            icon: const Icon(Icons.login_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SupabaseStatusBanner(),
                  const SizedBox(height: 16),
                  if (candidate == null)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(28),
                        child: Column(
                          children: [
                            const Icon(
                              Icons.explore_off_rounded,
                              size: 42,
                              color: AppColors.textMuted,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              'No quedan fichas por descubrir',
                              style: textTheme.titleMedium,
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Prueba a ampliar tus filtros de fandom o vuelve más tarde.',
                              style: textTheme.bodyMedium,
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      ),
                    )
                  else ...[
                  Card(
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(20),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                AppColors.primary.withValues(alpha: 0.34),
                                AppColors.matchAccent.withValues(alpha: 0.22),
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
                                runSpacing: 8,
                                alignment: WrapAlignment.spaceBetween,
                                children: [
                                  FandomBadge(
                                    label:
                                        '${candidate.compatibilityPercent}% afinidad',
                                    icon: Icons.bolt_rounded,
                                    variant: FandomBadgeVariant.affinity,
                                    compact: true,
                                  ),
                                  FandomBadge(
                                    label: candidate.intentMode.label,
                                    accentColor: AppColors.matchAccent,
                                    compact: true,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 22),
                              Text(
                                '${candidate.displayName}, ${candidate.age}',
                                style: textTheme.headlineMedium,
                              ),
                              const SizedBox(height: 4),
                              Row(
                                children: [
                                  const Icon(
                                    Icons.location_on_outlined,
                                    size: 16,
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
                        Padding(
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  for (final tag in candidate.highlights)
                                    FandomBadge(
                                      label: tag.label,
                                      emoji: tag.emoji,
                                      variant:
                                          tag.type == AffinityTagType.affinity
                                              ? FandomBadgeVariant.affinity
                                              : FandomBadgeVariant.duel,
                                    ),
                                ],
                              ),
                              const SizedBox(height: 16),
                              Text(candidate.bio, style: textTheme.bodyLarge),
                              const SizedBox(height: 16),
                              Text(
                                'Ficha de personaje',
                                style: textTheme.labelLarge?.copyWith(
                                  color: AppColors.textSecondary,
                                ),
                              ),
                              const SizedBox(height: 10),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  for (final fandom in candidate.fandoms)
                                    FandomBadge(
                                      label: fandom.badgeLabel,
                                      emoji: fandom.emoji,
                                      accentColor: Color(
                                        fandom.accentColorValue,
                                      ),
                                      compact: true,
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _SwipeActionButton(
                        tooltip: 'Pasar',
                        icon: Icons.close_rounded,
                        color: AppColors.textSecondary,
                        onPressed: () =>
                            _advanceCandidate(candidates.length, 'Pass'),
                      ),
                      const SizedBox(width: 18),
                      _SwipeActionButton(
                        tooltip: 'Super Like',
                        icon: Icons.star_rounded,
                        color: AppColors.secondary,
                        onPressed: () =>
                            _advanceCandidate(candidates.length, 'Super Like'),
                      ),
                      const SizedBox(width: 18),
                      _SwipeActionButton(
                        tooltip: 'Like',
                        icon: Icons.favorite_rounded,
                        color: AppColors.matchAccent,
                        isPrimary: true,
                        onPressed: () =>
                            _advanceCandidate(candidates.length, 'Like'),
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
    );
  }
}

class _SwipeActionButton extends StatelessWidget {
  const _SwipeActionButton({
    required this.tooltip,
    required this.icon,
    required this.color,
    required this.onPressed,
    this.isPrimary = false,
  });

  final String tooltip;
  final IconData icon;
  final Color color;
  final VoidCallback onPressed;
  final bool isPrimary;

  @override
  Widget build(BuildContext context) {
    final size = isPrimary ? 64.0 : 56.0;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: AppColors.surface,
        shape: CircleBorder(
          side: BorderSide(color: color.withValues(alpha: 0.6), width: 1.5),
        ),
        child: InkWell(
          onTap: onPressed,
          customBorder: const CircleBorder(),
          child: SizedBox(
            width: size,
            height: size,
            child: Icon(icon, color: color, size: isPrimary ? 30 : 26),
          ),
        ),
      ),
    );
  }
}
