import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';

/// Barra horizontal de rompehielos que se envían con un toque.
class IcebreakerSuggestionsBar extends StatelessWidget {
  const IcebreakerSuggestionsBar({
    required this.suggestions,
    required this.onSelected,
    this.onDismissed,
    this.enabled = true,
    super.key,
  });

  final List<String> suggestions;
  final ValueChanged<String> onSelected;
  final VoidCallback? onDismissed;

  /// `false` mientras hay otro envío en curso.
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    if (suggestions.isEmpty) {
      return const SizedBox.shrink();
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            AppColors.primary.withValues(alpha: 0.16),
            AppColors.secondary.withValues(alpha: 0.10),
          ],
        ),
        border: Border(
          top: BorderSide(color: AppColors.secondary.withValues(alpha: 0.35)),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 16, right: 4),
            child: Row(
              children: [
                const Icon(
                  Icons.bolt_rounded,
                  size: 16,
                  color: AppColors.secondary,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Rompehielos',
                    style: Theme.of(context).textTheme.labelLarge,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (onDismissed != null)
                  IconButton(
                    key: const Key('icebreakers-dismiss-button'),
                    tooltip: 'Ocultar rompehielos',
                    onPressed: onDismissed,
                    iconSize: 18,
                    color: AppColors.textSecondary,
                    icon: const Icon(Icons.close_rounded),
                  )
                else
                  const SizedBox(height: 40),
              ],
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final (index, suggestion) in suggestions.indexed) ...[
                  if (index > 0) const SizedBox(width: 8),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 240),
                    child: OutlinedButton(
                      key: ValueKey('icebreaker-$index'),
                      onPressed: enabled ? () => onSelected(suggestion) : null,
                      style: OutlinedButton.styleFrom(
                        backgroundColor: AppColors.surfaceElevated,
                        side: BorderSide(
                          color: AppColors.secondary.withValues(alpha: 0.55),
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        textStyle: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      child: Text(suggestion),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
