import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../profile/presentation/character_sheet_card.dart';
import 'chat_controller.dart';
import 'chat_widgets.dart';

/// Abre la ficha completa del match. Devuelve `true` si se pide el unmatch.
Future<bool> showMatchDetailSheet(
  BuildContext context, {
  required MatchThreadView thread,
}) async {
  final wantsUnmatch = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (context) => MatchDetailSheet(thread: thread),
  );
  return wantsUnmatch ?? false;
}

/// Ficha del match reutilizando [CharacterSheetCard] y sus afinidades.
class MatchDetailSheet extends StatelessWidget {
  const MatchDetailSheet({required this.thread, super.key});

  final MatchThreadView thread;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.88,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 12, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text('Ficha del match', style: textTheme.titleLarge),
                ),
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
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  CharacterSheetCard(profile: thread.otherProfile),
                  const SizedBox(height: 18),
                  Text('Afinidades y duelos', style: textTheme.titleMedium),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      CompatibilityBadge(percent: thread.compatibilityPercent),
                      for (final tag in thread.highlights)
                        AffinityTagBadge(tag: tag),
                    ],
                  ),
                  const SizedBox(height: 22),
                  OutlinedButton.icon(
                    key: const Key('match-sheet-unmatch-button'),
                    onPressed: () => Navigator.of(context).pop(true),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.error,
                      side: BorderSide(
                        color: AppColors.error.withValues(alpha: 0.6),
                      ),
                    ),
                    icon: const Icon(Icons.heart_broken_rounded, size: 18),
                    label: const Text('Deshacer match'),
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
