import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/supabase/supabase_provider.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/supabase_status_banner.dart';
import '../../profile/data/fandom_catalog_repository.dart';
import '../../profile/domain/fandom_catalog.dart';
import '../data/discovery_repository.dart';
import '../domain/affinity_tag.dart';
import 'candidate_detail_sheet.dart';
import 'discovery_deck_controller.dart';
import 'discovery_filter_sheet.dart';
import 'discovery_profile_card.dart';
import 'match_celebration_dialog.dart';

/// Pantalla principal de descubrimiento con mazo deslizable, filtros y modal de match.
class DiscoverScreen extends ConsumerStatefulWidget {
  const DiscoverScreen({super.key});

  @override
  ConsumerState<DiscoverScreen> createState() => _DiscoverScreenState();
}

class _DiscoverScreenState extends ConsumerState<DiscoverScreen> {
  final GlobalKey<_SwipeCardStackState> _deckKey =
      GlobalKey<_SwipeCardStackState>();
  bool _isCardAnimating = false;

  Future<void> _openFilterSheet(DeckFilterState currentFilter) async {
    final isSubmitting =
        ref.read(discoveryDeckControllerProvider).asData?.value.isSubmittingSwipe ??
        false;
    if (isSubmitting || _isCardAnimating) {
      return;
    }
    final result = await showDiscoveryFilterSheet(
      context,
      initialFilter: currentFilter,
    );
    if (!mounted || result == null) {
      return;
    }
    await ref
        .read(discoveryDeckControllerProvider.notifier)
        .applyFilter(result);
  }

  Future<void> _openCandidateDetail(CandidateProfile candidate) async {
    final isSubmitting =
        ref.read(discoveryDeckControllerProvider).asData?.value.isSubmittingSwipe ??
        false;
    if (isSubmitting || _isCardAnimating) {
      return;
    }
    final chosenAction = await showCandidateDetailSheet(
      context,
      candidate: candidate,
    );
    if (!mounted || chosenAction == null) {
      return;
    }
    // Evita aplicar el swipe sobre otra tarjeta si la activa cambió mientras el
    // sheet estaba abierto.
    final activeCandidateId = ref
        .read(discoveryDeckControllerProvider)
        .asData
        ?.value
        .currentCandidate
        ?.id;
    if (activeCandidateId != candidate.id) {
      return;
    }
    await _triggerDeckSwipe(chosenAction);
  }

  Future<void> _triggerDeckSwipe(DeckSwipeAction action) async {
    final deckState = _deckKey.currentState;
    if (deckState != null) {
      await deckState.triggerSwipe(action);
    } else {
      await _commitSwipe(action);
    }
  }

  Future<void> _commitSwipe(DeckSwipeAction action) async {
    try {
      final matchEvent = await ref
          .read(discoveryDeckControllerProvider.notifier)
          .swipe(action);
      if (!mounted) {
        return;
      }
      if (matchEvent != null) {
        await showMatchCelebrationDialog(context, event: matchEvent);
      }
    } on Object catch (error) {
      if (!mounted) {
        return;
      }
      final message = error is DiscoveryRepositoryException
          ? error.message
          : 'No se pudo registrar tu swipe. Inténtalo de nuevo.';
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(message),
            behavior: SnackBarBehavior.floating,
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final deckAsync = ref.watch(discoveryDeckControllerProvider);
    final currentFilter = DeckFilterState.fromDiscoveryFilter(
      ref.watch(discoveryFilterProvider),
    );
    final isSupabaseConfigured = ref.watch(isSupabaseConfiguredProvider);
    final hasActiveCard = deckAsync.asData?.value.currentCandidate != null;
    final isSubmitting = deckAsync.asData?.value.isSubmittingSwipe ?? false;
    final isBusy = isSubmitting || (_isCardAnimating && hasActiveCard);
    final catalog =
        ref.watch(fandomCatalogProvider).asData?.value ??
        const <FandomCatalogItem>[];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Fandom Match'),
        actions: [
          _FilterAppBarButton(
            activeFilterCount: currentFilter.activeFilterCount,
            onPressed: isBusy
                ? null
                : () {
                    unawaited(_openFilterSheet(currentFilter));
                  },
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SupabaseStatusBanner(),
                  if (currentFilter.hasActiveFilters) ...[
                    const SizedBox(height: 8),
                    _ActiveFiltersBar(
                      filter: currentFilter,
                      catalog: catalog,
                      onClear: isBusy
                          ? null
                          : () {
                              unawaited(
                                ref
                                    .read(
                                      discoveryDeckControllerProvider.notifier,
                                    )
                                    .clearFilters(),
                              );
                            },
                    ),
                  ],
                  const SizedBox(height: 10),
                  Expanded(
                    child: deckAsync.when(
                      loading: () => const _DeckLoadingView(),
                      error: (error, _) => _DeckErrorView(
                        onRetry: () {
                          unawaited(
                            ref
                                .read(discoveryDeckControllerProvider.notifier)
                                .reload(),
                          );
                        },
                      ),
                      data: (deckState) {
                        final current = deckState.currentCandidate;
                        if (current == null) {
                          return _DeckEmptyView(
                            hasActiveFilters: currentFilter.hasActiveFilters,
                            isLocalPreview: !isSupabaseConfigured,
                            onClearFilters: () {
                              unawaited(
                                ref
                                    .read(
                                      discoveryDeckControllerProvider.notifier,
                                    )
                                    .clearFilters(),
                              );
                            },
                            onReload: () {
                              final notifier = ref.read(
                                discoveryDeckControllerProvider.notifier,
                              );
                              unawaited(
                                isSupabaseConfigured
                                    ? notifier.reload()
                                    : notifier.resetSwipes(),
                              );
                            },
                          );
                        }

                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              child: _SwipeCardStack(
                                key: _deckKey,
                                currentCandidate: current,
                                nextCandidate: deckState.nextCandidate,
                                enabled: !isBusy,
                                onAnimatingChanged: (animating) {
                                  if (mounted &&
                                      _isCardAnimating != animating) {
                                    setState(
                                      () => _isCardAnimating = animating,
                                    );
                                  }
                                },
                                onSwipe: _commitSwipe,
                                onOpenDetail: () {
                                  unawaited(_openCandidateDetail(current));
                                },
                              ),
                            ),
                            const SizedBox(height: 12),
                            _SwipeActionBar(
                              enabled: !isBusy,
                              onPass: () {
                                unawaited(
                                  _triggerDeckSwipe(DeckSwipeAction.pass),
                                );
                              },
                              onDetail: () {
                                unawaited(_openCandidateDetail(current));
                              },
                              onSuperLike: () {
                                unawaited(
                                  _triggerDeckSwipe(DeckSwipeAction.superLike),
                                );
                              },
                              onLike: () {
                                unawaited(
                                  _triggerDeckSwipe(DeckSwipeAction.like),
                                );
                              },
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FilterAppBarButton extends StatelessWidget {
  const _FilterAppBarButton({
    required this.activeFilterCount,
    required this.onPressed,
  });

  final int activeFilterCount;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      key: const Key('discovery-filter-button'),
      tooltip: 'Filtrar perfiles',
      onPressed: onPressed,
      icon: Stack(
        clipBehavior: Clip.none,
        children: [
          Icon(
            Icons.tune_rounded,
            color: activeFilterCount > 0
                ? AppColors.secondary
                : AppColors.textPrimary,
          ),
          if (activeFilterCount > 0)
            Positioned(
              right: -6,
              top: -6,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  color: AppColors.matchAccent,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: AppColors.background, width: 1.5),
                ),
                child: Text(
                  '$activeFilterCount',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ActiveFiltersBar extends StatelessWidget {
  const _ActiveFiltersBar({
    required this.filter,
    required this.catalog,
    required this.onClear,
  });

  final DeckFilterState filter;
  final List<FandomCatalogItem> catalog;
  final VoidCallback? onClear;

  String _labelForFandom(String idOrSlug) {
    for (final item in catalog) {
      if (item.id == idOrSlug || item.slug == idOrSlug) {
        return '${item.icon} ${item.name}';
      }
    }
    return idOrSlug;
  }

  @override
  Widget build(BuildContext context) {
    final labels = <String>[
      if (filter.intentMode != null) filter.intentMode!.label,
      for (final id in filter.selectedFandomIds) _labelForFandom(id),
    ];

    return SizedBox(
      height: 36,
      child: Row(
        children: [
          Expanded(
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: labels.length,
              separatorBuilder: (_, _) => const SizedBox(width: 6),
              itemBuilder: (context, index) => Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: AppColors.primarySoft,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: AppColors.primary.withValues(alpha: 0.6),
                  ),
                ),
                alignment: Alignment.center,
                child: Text(
                  labels[index],
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
          TextButton(
            key: const Key('discovery-clear-filters-inline'),
            onPressed: onClear,
            style: TextButton.styleFrom(
              foregroundColor: AppColors.secondary,
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 8),
            ),
            child: const Text('Limpiar filtros'),
          ),
        ],
      ),
    );
  }
}

class _SwipeCardStack extends StatefulWidget {
  const _SwipeCardStack({
    required this.currentCandidate,
    required this.nextCandidate,
    required this.enabled,
    required this.onAnimatingChanged,
    required this.onSwipe,
    required this.onOpenDetail,
    super.key,
  });

  final CandidateProfile currentCandidate;
  final CandidateProfile? nextCandidate;
  final bool enabled;
  final ValueChanged<bool> onAnimatingChanged;
  final Future<void> Function(DeckSwipeAction action) onSwipe;
  final VoidCallback onOpenDetail;

  @override
  State<_SwipeCardStack> createState() => _SwipeCardStackState();
}

class _SwipeCardStackState extends State<_SwipeCardStack>
    with SingleTickerProviderStateMixin {
  static const double _horizontalThreshold = 95.0;
  static const double _superLikeThreshold = -85.0;
  static const double _velocityThreshold = 700.0;

  late final AnimationController _animationController;
  Animation<Offset>? _offsetAnimation;
  Offset _dragOffset = Offset.zero;
  bool _isAnimatingOut = false;

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 210),
    )..addListener(_onAnimationTick);
  }

  @override
  void didUpdateWidget(covariant _SwipeCardStack oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.currentCandidate.id != widget.currentCandidate.id &&
        !_isAnimatingOut) {
      _animationController.stop();
      _dragOffset = Offset.zero;
    }
  }

  @override
  void dispose() {
    if (_isAnimatingOut) {
      final callback = widget.onAnimatingChanged;
      scheduleMicrotask(() => callback(false));
    }
    _animationController
      ..removeListener(_onAnimationTick)
      ..dispose();
    super.dispose();
  }

  void _onAnimationTick() {
    final animation = _offsetAnimation;
    if (animation == null || !mounted) {
      return;
    }
    setState(() {
      _dragOffset = animation.value;
    });
  }

  Future<void> triggerSwipe(DeckSwipeAction action) async {
    if (!widget.enabled || _isAnimatingOut) {
      return;
    }
    await _animateOutAndCommit(action);
  }

  void _onPanStart(DragStartDetails details) {
    if (!widget.enabled || _isAnimatingOut) {
      return;
    }
    _animationController.stop();
  }

  void _onPanUpdate(DragUpdateDetails details) {
    if (!widget.enabled || _isAnimatingOut) {
      return;
    }
    setState(() {
      _dragOffset += details.delta;
    });
  }

  void _onPanEnd(DragEndDetails details) {
    if (!widget.enabled || _isAnimatingOut) {
      return;
    }

    final velocity = details.velocity.pixelsPerSecond;
    final action = _resolveAction(_dragOffset, velocity);
    if (action != null) {
      unawaited(_animateOutAndCommit(action));
    } else {
      _animateBackToCenter();
    }
  }

  DeckSwipeAction? _resolveAction(Offset offset, Offset velocity) {
    final isUpwardDominant =
        offset.dy < 0 && offset.dy.abs() > offset.dx.abs() * 1.1;
    if (isUpwardDominant &&
        (offset.dy <= _superLikeThreshold ||
            velocity.dy <= -_velocityThreshold)) {
      return DeckSwipeAction.superLike;
    }

    if (offset.dx >= _horizontalThreshold ||
        (offset.dx > 30 && velocity.dx >= _velocityThreshold)) {
      return DeckSwipeAction.like;
    }

    if (offset.dx <= -_horizontalThreshold ||
        (offset.dx < -30 && velocity.dx <= -_velocityThreshold)) {
      return DeckSwipeAction.pass;
    }

    return null;
  }

  void _animateBackToCenter() {
    _offsetAnimation = Tween<Offset>(begin: _dragOffset, end: Offset.zero)
        .animate(
          CurvedAnimation(
            parent: _animationController,
            curve: Curves.easeOutCubic,
          ),
        );
    unawaited(_animationController.forward(from: 0));
  }

  Future<void> _animateOutAndCommit(DeckSwipeAction action) async {
    setState(() => _isAnimatingOut = true);
    widget.onAnimatingChanged(true);

    final targetOffset = switch (action) {
      DeckSwipeAction.like => const Offset(480, 36),
      DeckSwipeAction.pass => const Offset(-480, 36),
      DeckSwipeAction.superLike => const Offset(0, -520),
    };

    _offsetAnimation = Tween<Offset>(begin: _dragOffset, end: targetOffset)
        .animate(
          CurvedAnimation(
            parent: _animationController,
            curve: Curves.easeInCubic,
          ),
        );

    await _animationController.forward(from: 0);
    if (!mounted) {
      return;
    }

    setState(() {
      _dragOffset = Offset.zero;
      _isAnimatingOut = false;
    });
    widget.onAnimatingChanged(false);

    await widget.onSwipe(action);
  }

  double get _dragProgress {
    final hProgress = (_dragOffset.dx.abs() / _horizontalThreshold).clamp(
      0.0,
      1.0,
    );
    final vProgress =
        (_dragOffset.dy < 0
                ? (_dragOffset.dy.abs() / _superLikeThreshold.abs())
                : 0.0)
            .clamp(0.0, 1.0);
    return math.max(hProgress, vProgress);
  }

  _SwipeStampData? _activeStamp() {
    final dx = _dragOffset.dx;
    final dy = _dragOffset.dy;
    if (dx.abs() < 16 && dy > -16) {
      return null;
    }

    final isUpward = dy < -16 && dy.abs() > dx.abs() * 1.1;
    if (isUpward) {
      final opacity = (dy.abs() / _superLikeThreshold.abs()).clamp(0.0, 1.0);
      return _SwipeStampData(
        label: 'SUPER',
        color: AppColors.secondary,
        opacity: opacity,
        alignment: Alignment.bottomCenter,
        angle: 0,
      );
    }

    if (dx > 0) {
      final opacity = (dx / _horizontalThreshold).clamp(0.0, 1.0);
      return _SwipeStampData(
        label: 'LIKE',
        color: AppColors.success,
        opacity: opacity,
        alignment: Alignment.topLeft,
        angle: -0.22,
      );
    }

    final opacity = (dx.abs() / _horizontalThreshold).clamp(0.0, 1.0);
    return _SwipeStampData(
      label: 'PASS',
      color: AppColors.error,
      opacity: opacity,
      alignment: Alignment.topRight,
      angle: 0.22,
    );
  }

  @override
  Widget build(BuildContext context) {
    final next = widget.nextCandidate;
    final progress = _dragProgress;
    final backScale = 0.95 + (0.05 * progress);
    final backOpacity = 0.72 + (0.28 * progress);
    final rotation = (_dragOffset.dx / 320).clamp(-0.35, 0.35) * 0.24;
    final stamp = _activeStamp();

    return Stack(
      fit: StackFit.expand,
      children: [
        if (next != null)
          IgnorePointer(
            child: Transform.scale(
              scale: backScale,
              child: Opacity(
                opacity: backOpacity,
                child: DiscoveryProfileCard(
                  key: ValueKey('deck-back-${next.id}'),
                  candidate: next,
                  isInteractive: false,
                ),
              ),
            ),
          ),
        GestureDetector(
          key: const Key('swipe-active-card'),
          onPanStart: _onPanStart,
          onPanUpdate: _onPanUpdate,
          onPanEnd: _onPanEnd,
          child: Transform.translate(
            offset: _dragOffset,
            child: Transform.rotate(
              angle: rotation,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  DiscoveryProfileCard(
                    key: ValueKey('deck-front-${widget.currentCandidate.id}'),
                    candidate: widget.currentCandidate,
                    isInteractive: widget.enabled && !_isAnimatingOut,
                    onOpenDetail: widget.onOpenDetail,
                  ),
                  if (stamp != null)
                    IgnorePointer(
                      child: Padding(
                        padding: const EdgeInsets.all(22),
                        child: Align(
                          alignment: stamp.alignment,
                          child: Opacity(
                            opacity: stamp.opacity,
                            child: Transform.rotate(
                              angle: stamp.angle,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.background.withValues(
                                    alpha: 0.78,
                                  ),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: stamp.color,
                                    width: 3,
                                  ),
                                ),
                                child: Text(
                                  stamp.label,
                                  style: TextStyle(
                                    color: stamp.color,
                                    fontSize: 22,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: 2.0,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _SwipeStampData {
  const _SwipeStampData({
    required this.label,
    required this.color,
    required this.opacity,
    required this.alignment,
    required this.angle,
  });

  final String label;
  final Color color;
  final double opacity;
  final Alignment alignment;
  final double angle;
}

class _SwipeActionBar extends StatelessWidget {
  const _SwipeActionBar({
    required this.enabled,
    required this.onPass,
    required this.onDetail,
    required this.onSuperLike,
    required this.onLike,
  });

  final bool enabled;
  final VoidCallback onPass;
  final VoidCallback onDetail;
  final VoidCallback onSuperLike;
  final VoidCallback onLike;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _SwipeActionButton(
          key: const Key('swipe-pass-button'),
          tooltip: 'Pasar',
          icon: Icons.close_rounded,
          color: AppColors.error,
          size: 52,
          onPressed: enabled ? onPass : null,
        ),
        const SizedBox(width: 12),
        _SwipeActionButton(
          key: const Key('swipe-detail-button'),
          tooltip: 'Ver ficha',
          icon: Icons.info_outline_rounded,
          color: AppColors.primary,
          size: 46,
          onPressed: enabled ? onDetail : null,
        ),
        const SizedBox(width: 12),
        _SwipeActionButton(
          key: const Key('swipe-super-button'),
          tooltip: 'Super Like',
          icon: Icons.star_rounded,
          color: AppColors.secondary,
          size: 52,
          onPressed: enabled ? onSuperLike : null,
        ),
        const SizedBox(width: 12),
        _SwipeActionButton(
          key: const Key('swipe-like-button'),
          tooltip: 'Like',
          icon: Icons.favorite_rounded,
          color: AppColors.matchAccent,
          size: 58,
          isPrimary: true,
          onPressed: enabled ? onLike : null,
        ),
      ],
    );
  }
}

class _SwipeActionButton extends StatelessWidget {
  const _SwipeActionButton({
    required this.tooltip,
    required this.icon,
    required this.color,
    required this.size,
    required this.onPressed,
    this.isPrimary = false,
    super.key,
  });

  final String tooltip;
  final IconData icon;
  final Color color;
  final double size;
  final VoidCallback? onPressed;
  final bool isPrimary;

  @override
  Widget build(BuildContext context) {
    final effectiveColor = onPressed == null
        ? AppColors.textMuted
        : color;

    return Tooltip(
      message: tooltip,
      child: Material(
        color: isPrimary
            ? effectiveColor.withValues(alpha: 0.16)
            : AppColors.surface,
        shape: CircleBorder(
          side: BorderSide(
            color: effectiveColor.withValues(alpha: 0.7),
            width: isPrimary ? 1.8 : 1.4,
          ),
        ),
        child: InkWell(
          onTap: onPressed,
          customBorder: const CircleBorder(),
          child: SizedBox(
            width: size,
            height: size,
            child: Icon(
              icon,
              color: effectiveColor,
              size: isPrimary ? 28 : 24,
            ),
          ),
        ),
      ),
    );
  }
}

class _DeckLoadingView extends StatelessWidget {
  const _DeckLoadingView();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const CircularProgressIndicator(color: AppColors.primary),
          const SizedBox(height: 14),
          Text(
            'Buscando fichas compatibles...',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ],
      ),
    );
  }
}

class _DeckErrorView extends StatelessWidget {
  const _DeckErrorView({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Center(
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.cloud_off_rounded,
                size: 42,
                color: AppColors.error,
              ),
              const SizedBox(height: 12),
              Text(
                'No pudimos cargar el mazo',
                style: textTheme.titleMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 6),
              Text(
                'Comprueba tu conexión e inténtalo de nuevo.',
                style: textTheme.bodyMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                key: const Key('discovery-retry-button'),
                onPressed: onRetry,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Reintentar'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DeckEmptyView extends StatelessWidget {
  const _DeckEmptyView({
    required this.hasActiveFilters,
    required this.isLocalPreview,
    required this.onClearFilters,
    required this.onReload,
  });

  final bool hasActiveFilters;
  final bool isLocalPreview;
  final VoidCallback onClearFilters;
  final VoidCallback onReload;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Center(
      child: SingleChildScrollView(
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(26),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.explore_off_rounded,
                  size: 44,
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
                  hasActiveFilters
                      ? 'Ningún perfil pendiente coincide con tus filtros actuales.'
                      : 'Has revisado todas las fichas disponibles por ahora.',
                  style: textTheme.bodyMedium,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 18),
                if (hasActiveFilters)
                  FilledButton.icon(
                    key: const Key('discovery-empty-clear-filters-button'),
                    onPressed: onClearFilters,
                    icon: const Icon(Icons.filter_alt_off_rounded),
                    label: const Text('Quitar filtros'),
                  )
                else
                  OutlinedButton.icon(
                    key: const Key('discovery-empty-reload-button'),
                    onPressed: onReload,
                    icon: const Icon(Icons.refresh_rounded),
                    label: Text(
                      isLocalPreview
                          ? 'Reiniciar vista previa'
                          : 'Buscar de nuevo',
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
