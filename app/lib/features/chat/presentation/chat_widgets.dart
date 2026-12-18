import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/fandom_badge.dart';
import '../../discovery/domain/affinity_tag.dart';

/// Badge compacto de una afinidad o duelo del match.
class AffinityTagBadge extends StatelessWidget {
  const AffinityTagBadge({required this.tag, super.key});

  final AffinityTag tag;

  @override
  Widget build(BuildContext context) {
    return FandomBadge(
      label: tag.label,
      emoji: tag.emoji,
      variant: tag.type == AffinityTagType.duel
          ? FandomBadgeVariant.duel
          : FandomBadgeVariant.affinity,
      compact: true,
    );
  }
}

/// Badge compacto con el porcentaje de afinidad.
class CompatibilityBadge extends StatelessWidget {
  const CompatibilityBadge({required this.percent, super.key});

  final int percent;

  @override
  Widget build(BuildContext context) {
    return FandomBadge(
      label: '$percent% afinidad',
      icon: Icons.bolt_rounded,
      compact: true,
    );
  }
}

/// Mensaje de estado (vacío, error, no disponible) con acciones opcionales.
class ChatStateMessage extends StatelessWidget {
  const ChatStateMessage({
    required this.icon,
    required this.title,
    required this.message,
    this.accentColor = AppColors.primary,
    this.actions = const [],
    super.key,
  });

  final IconData icon;
  final String title;
  final String message;
  final Color accentColor;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 84,
            height: 84,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: accentColor.withValues(alpha: 0.14),
              border: Border.all(color: accentColor.withValues(alpha: 0.5)),
              boxShadow: [
                BoxShadow(
                  color: accentColor.withValues(alpha: 0.25),
                  blurRadius: 28,
                ),
              ],
            ),
            child: Icon(icon, size: 38, color: accentColor),
          ),
          const SizedBox(height: 18),
          Text(
            title,
            textAlign: TextAlign.center,
            style: textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          Text(
            message,
            textAlign: TextAlign.center,
            style: textTheme.bodyMedium,
          ),
          for (final action in actions) ...[
            const SizedBox(height: 14),
            action,
          ],
        ],
      ),
    );
  }
}
