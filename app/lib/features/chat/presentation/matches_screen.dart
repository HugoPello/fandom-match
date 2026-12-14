import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/fandom_badge.dart';
import '../../../core/widgets/supabase_status_banner.dart';
import '../data/chat_repository.dart';

/// Pantalla de lista de matches con acceso directo al chat 1:1.
class MatchesScreen extends ConsumerWidget {
  const MatchesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final matches = ref.watch(sampleMatchesProvider);
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Matches')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const SupabaseStatusBanner(),
            const SizedBox(height: 16),
            for (final match in matches) ...[
              Card(
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => context.pushNamed(
                    AppRouteNames.chat,
                    pathParameters: {'matchId': match.matchId},
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        CircleAvatar(
                          radius: 24,
                          backgroundColor: AppColors.matchAccent.withValues(
                            alpha: 0.2,
                          ),
                          child: Text(
                            match.otherUserName.trim().isEmpty
                                ? '?'
                                : match.otherUserName.trim().characters.first,
                            style: const TextStyle(
                              color: AppColors.matchAccent,
                              fontWeight: FontWeight.w800,
                              fontSize: 18,
                            ),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      match.otherUserName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: textTheme.titleMedium,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    match.timeLabel,
                                    style: textTheme.bodyMedium?.copyWith(
                                      fontSize: 12,
                                      color: AppColors.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              FandomBadge(
                                label: match.sharedTag,
                                icon: match.isDuel
                                    ? Icons.flash_on_rounded
                                    : Icons.auto_awesome_rounded,
                                variant: match.isDuel
                                    ? FandomBadgeVariant.duel
                                    : FandomBadgeVariant.affinity,
                                compact: true,
                              ),
                              const SizedBox(height: 8),
                              Text(
                                match.lastMessage,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: textTheme.bodyMedium,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        const Icon(
                          Icons.chevron_right_rounded,
                          color: AppColors.textMuted,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],
          ],
        ),
      ),
    );
  }
}
