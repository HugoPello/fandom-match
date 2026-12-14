import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// Variante visual de un badge de fandom, afinidad o duelo.
enum FandomBadgeVariant { standard, affinity, duel }

/// Badge reutilizable para representar fandoms, atributos de ficha o choques.
class FandomBadge extends StatelessWidget {
  const FandomBadge({
    required this.label,
    this.icon,
    this.emoji,
    this.accentColor,
    this.variant = FandomBadgeVariant.standard,
    this.compact = false,
    super.key,
  });

  final String label;
  final IconData? icon;
  final String? emoji;
  final Color? accentColor;
  final FandomBadgeVariant variant;
  final bool compact;

  Color get _resolvedAccent {
    if (accentColor != null) {
      return accentColor!;
    }
    return switch (variant) {
      FandomBadgeVariant.standard => AppColors.primary,
      FandomBadgeVariant.affinity => AppColors.secondary,
      FandomBadgeVariant.duel => AppColors.clashAccent,
    };
  }

  @override
  Widget build(BuildContext context) {
    final accent = _resolvedAccent;
    final horizontalPadding = compact ? 10.0 : 12.0;
    final verticalPadding = compact ? 5.0 : 7.0;

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: horizontalPadding,
        vertical: verticalPadding,
      ),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: accent.withValues(alpha: 0.55)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: compact ? 14 : 16, color: accent),
            const SizedBox(width: 6),
          ] else if (emoji != null && emoji!.isNotEmpty) ...[
            Text(emoji!, style: TextStyle(fontSize: compact ? 12 : 14)),
            const SizedBox(width: 6),
          ],
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: compact ? 12 : 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
