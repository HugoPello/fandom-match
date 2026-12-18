import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/supabase_status_banner.dart';
import '../../profile/presentation/character_sheet_card.dart';
import 'chat_controller.dart';
import 'chat_time_format.dart';
import 'chat_widgets.dart';

/// Lista de matches por actividad reciente con acceso al chat 1:1.
class MatchesScreen extends ConsumerWidget {
  const MatchesScreen({super.key});

  Future<void> _refresh(WidgetRef ref) async {
    try {
      ref.invalidate(matchesListProvider);
      await ref.read(matchesListProvider.future);
    } on Object {
      // El error queda reflejado en `matchesListProvider`.
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final matches = ref.watch(matchesListProvider);
    final threads = matches.value;
    final hasError = matches.hasError && !matches.isLoading;

    return Scaffold(
      appBar: AppBar(title: const Text('Matches')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: RefreshIndicator(
              onRefresh: () => _refresh(ref),
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  const SliverPadding(
                    padding: EdgeInsets.fromLTRB(20, 20, 20, 16),
                    sliver: SliverToBoxAdapter(child: SupabaseStatusBanner()),
                  ),
                  if (threads != null && hasError)
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                      sliver: SliverToBoxAdapter(
                        child: _MatchesErrorBanner(
                          onRetry: () => ref.invalidate(matchesListProvider),
                        ),
                      ),
                    ),
                  if (threads == null && hasError)
                    SliverToBoxAdapter(
                      child: ChatStateMessage(
                        icon: Icons.cloud_off_rounded,
                        accentColor: AppColors.error,
                        title: 'No pudimos cargar tus matches',
                        message: 'Comprueba tu conexión e inténtalo de nuevo.',
                        actions: [
                          FilledButton.icon(
                            key: const Key('matches-retry-button'),
                            onPressed: () =>
                                ref.invalidate(matchesListProvider),
                            icon: const Icon(Icons.refresh_rounded),
                            label: const Text('Reintentar'),
                          ),
                        ],
                      ),
                    )
                  else if (threads == null)
                    const SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.all(48),
                        child: Center(child: CircularProgressIndicator()),
                      ),
                    )
                  else if (threads.isEmpty)
                    SliverToBoxAdapter(
                      child: ChatStateMessage(
                        icon: Icons.favorite_outline_rounded,
                        accentColor: AppColors.matchAccent,
                        title: 'Aún no tienes matches',
                        message:
                            'Tu party está esperando. Desliza fichas y encuentra '
                            'a alguien con quien debatir tus fandoms.',
                        actions: [
                          FilledButton.icon(
                            key: const Key('matches-discover-button'),
                            onPressed: () => context.go(AppRoutes.discover),
                            icon: const Icon(Icons.explore_rounded),
                            label: const Text('Ir a Descubrir'),
                          ),
                        ],
                      ),
                    )
                  else
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                      sliver: SliverList.separated(
                        itemCount: threads.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 12),
                        itemBuilder: (context, index) => _MatchCard(
                          key: ValueKey('match-card-${threads[index].matchId}'),
                          thread: threads[index],
                        ),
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

class _MatchesErrorBanner extends StatelessWidget {
  const _MatchesErrorBanner({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.only(left: 14, right: 6, top: 4, bottom: 4),
      decoration: BoxDecoration(
        color: AppColors.error.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.error.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          const Expanded(
            child: Text(
              'No se pudieron actualizar tus matches',
              style: TextStyle(color: AppColors.textPrimary, fontSize: 13),
            ),
          ),
          TextButton(
            key: const Key('matches-inline-retry-button'),
            onPressed: onRetry,
            child: const Text('Reintentar'),
          ),
        ],
      ),
    );
  }
}

class _MatchCard extends StatelessWidget {
  const _MatchCard({required this.thread, super.key});

  final MatchThreadView thread;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final hasUnread = thread.unreadCount > 0;
    final lastMessage = thread.lastMessage;
    final name = thread.otherDisplayName;

    return Card(
      clipBehavior: Clip.antiAlias,
      shape: hasUnread
          ? RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(
                color: AppColors.matchAccent.withValues(alpha: 0.55),
              ),
            )
          : null,
      child: InkWell(
        onTap: () => context.pushNamed(
          AppRouteNames.chat,
          pathParameters: {'matchId': thread.matchId},
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Stack(
                children: [
                  CharacterAvatar(
                    displayName: name,
                    avatarUrl: thread.otherProfile.avatarUrl,
                    size: 52,
                    accentColor: hasUnread
                        ? AppColors.matchAccent
                        : AppColors.primary,
                  ),
                  if (hasUnread)
                    Positioned(
                      right: 0,
                      top: 0,
                      child: Container(
                        key: ValueKey('unread-dot-${thread.matchId}'),
                        width: 14,
                        height: 14,
                        decoration: BoxDecoration(
                          color: AppColors.matchAccent,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: AppColors.surface,
                            width: 2,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.titleMedium,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          formatActivityLabel(thread.lastActivityAt),
                          style: textTheme.bodyMedium?.copyWith(
                            fontSize: 12,
                            color: hasUnread
                                ? AppColors.matchAccent
                                : AppColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        if (thread.highlights.isNotEmpty)
                          AffinityTagBadge(tag: thread.highlights.first),
                        CompatibilityBadge(
                          percent: thread.compatibilityPercent,
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: Text(
                            lastMessage == null
                                ? '¡Nuevo match! Envía un rompehielos'
                                : lastMessage.isMine
                                ? 'Tú: ${lastMessage.content}'
                                : lastMessage.content,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.bodyMedium?.copyWith(
                              fontWeight: hasUnread ? FontWeight.w700 : null,
                              fontStyle: lastMessage == null
                                  ? FontStyle.italic
                                  : null,
                              color: hasUnread
                                  ? AppColors.textPrimary
                                  : lastMessage == null
                                  ? AppColors.secondary
                                  : null,
                            ),
                          ),
                        ),
                        if (hasUnread) ...[
                          const SizedBox(width: 8),
                          _UnreadPill(count: thread.unreadCount),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _UnreadPill extends StatelessWidget {
  const _UnreadPill({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minWidth: 24),
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: AppColors.matchAccent,
        borderRadius: BorderRadius.circular(999),
        boxShadow: [
          BoxShadow(
            color: AppColors.matchAccent.withValues(alpha: 0.45),
            blurRadius: 10,
          ),
        ],
      ),
      child: Text(
        count > 99 ? '99+' : '$count',
        semanticsLabel: count == 1
            ? '1 mensaje sin leer'
            : '$count mensajes sin leer',
        textAlign: TextAlign.center,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 12,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}
