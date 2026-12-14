import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/fandom_badge.dart';
import '../domain/fandom_summary.dart';
import '../domain/intent_mode.dart';

/// Avatar circular: bytes en memoria > data URI > URL remota > iniciales.
class CharacterAvatar extends StatelessWidget {
  const CharacterAvatar({
    required this.displayName,
    this.avatarUrl,
    this.avatarBytes,
    this.size = 72,
    this.accentColor = AppColors.primary,
    super.key,
  });

  final String displayName;
  final String? avatarUrl;
  final Uint8List? avatarBytes;
  final double size;
  final Color accentColor;

  static String initialsFor(String name) {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .toList();
    if (parts.isEmpty) {
      return '?';
    }
    final first = parts.first.characters.first;
    final second = parts.length > 1 ? parts[1].characters.first : '';
    return '$first$second'.toUpperCase();
  }

  Uint8List? _resolveBytes() {
    if (avatarBytes != null) {
      return avatarBytes;
    }
    final url = avatarUrl;
    if (url != null && url.startsWith('data:')) {
      try {
        return UriData.parse(url).contentAsBytes();
      } on FormatException {
        return null;
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final placeholder = _InitialsPlaceholder(
      initials: initialsFor(displayName),
      size: size,
      accentColor: accentColor,
    );
    final bytes = _resolveBytes();
    Widget content;
    if (bytes != null) {
      content = Image.memory(
        bytes,
        fit: BoxFit.cover,
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => placeholder,
      );
    } else if (avatarUrl != null && avatarUrl!.startsWith('http')) {
      content = Image.network(
        avatarUrl!,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => placeholder,
      );
    } else {
      content = placeholder;
    }

    return Semantics(
      label: 'Avatar de $displayName',
      image: true,
      child: Container(
        width: size,
        height: size,
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            colors: [accentColor, AppColors.secondary],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: ClipOval(child: content),
      ),
    );
  }
}

class _InitialsPlaceholder extends StatelessWidget {
  const _InitialsPlaceholder({
    required this.initials,
    required this.size,
    required this.accentColor,
  });

  final String initials;
  final double size;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.surfaceElevated,
      alignment: Alignment.center,
      child: Text(
        initials,
        style: TextStyle(
          color: accentColor,
          fontSize: size * 0.34,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

/// Icono asociado a cada modo de conexión.
IconData intentModeIcon(IntentMode mode) => switch (mode) {
  IntentMode.dating => Icons.favorite_rounded,
  IntentMode.friendship => Icons.groups_rounded,
  IntentMode.both => Icons.all_inclusive_rounded,
};

/// Tarjeta visual "ficha de personaje" reutilizable (perfil, preview, swipe).
class CharacterSheetCard extends StatelessWidget {
  const CharacterSheetCard({
    required this.profile,
    this.avatarBytes,
    super.key,
  });

  final CharacterProfileSummary profile;

  /// Bytes locales del avatar recién elegido (prioridad sobre `avatarUrl`).
  final Uint8List? avatarBytes;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final accent = profile.fandoms.isEmpty
        ? AppColors.primary
        : Color(profile.fandoms.first.accentColorValue);
    final name = profile.displayName.isEmpty
        ? 'Sin nombre'
        : profile.displayName;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: 6,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [accent, AppColors.primary, AppColors.secondary],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    CharacterAvatar(
                      displayName: name,
                      avatarUrl: profile.avatarUrl,
                      avatarBytes: avatarBytes,
                      accentColor: accent,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            profile.age > 0 ? '$name, ${profile.age}' : name,
                            style: textTheme.titleLarge,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              const Icon(
                                Icons.place_outlined,
                                size: 16,
                                color: AppColors.textSecondary,
                              ),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  profile.city.isEmpty
                                      ? 'Ciudad desconocida'
                                      : profile.city,
                                  style: textTheme.bodyMedium,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          FandomBadge(
                            label: profile.intentMode.label,
                            icon: intentModeIcon(profile.intentMode),
                            accentColor: AppColors.matchAccent,
                            compact: true,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (profile.bio.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Text(profile.bio, style: textTheme.bodyLarge),
                ],
                const SizedBox(height: 18),
                Text('Fandoms y atributos', style: textTheme.titleMedium),
                const SizedBox(height: 10),
                if (profile.fandoms.isEmpty)
                  Text(
                    'Aún no has elegido fandoms.',
                    style: textTheme.bodyMedium,
                  )
                else
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final fandom in profile.fandoms)
                        FandomBadge(
                          key: ValueKey('fandom-badge-${fandom.id}'),
                          label: fandom.badgeLabel,
                          emoji: fandom.emoji,
                          accentColor: Color(fandom.accentColorValue),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
