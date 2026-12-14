import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/fandom_badge.dart';
import '../../../core/widgets/supabase_status_banner.dart';
import '../data/profile_repository.dart';

/// Pantalla de perfil con vista previa de la "Ficha de personaje".
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(currentCharacterProfileProvider);
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Ficha de personaje'),
        actions: [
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
              constraints: const BoxConstraints(maxWidth: 560),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SupabaseStatusBanner(),
                  const SizedBox(height: 16),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              CircleAvatar(
                                radius: 30,
                                backgroundColor: AppColors.primary.withValues(
                                  alpha: 0.25,
                                ),
                                child: const Icon(
                                  Icons.auto_awesome_rounded,
                                  color: AppColors.primary,
                                  size: 28,
                                ),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${profile.displayName}, ${profile.age}',
                                      style: textTheme.titleLarge,
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      profile.city,
                                      style: textTheme.bodyMedium,
                                    ),
                                    const SizedBox(height: 8),
                                    FandomBadge(
                                      label: profile.intentMode.label,
                                      icon: Icons.favorite_rounded,
                                      accentColor: AppColors.matchAccent,
                                      compact: true,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          Text(profile.bio, style: textTheme.bodyLarge),
                          const SizedBox(height: 18),
                          Text(
                            'Tus fandoms y atributos',
                            style: textTheme.titleMedium,
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final fandom in profile.fandoms)
                                FandomBadge(
                                  label: fandom.badgeLabel,
                                  emoji: fandom.emoji,
                                  accentColor: Color(fandom.accentColorValue),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: () => context.push(AppRoutes.onboarding),
                          icon: const Icon(Icons.edit_outlined),
                          label: const Text('Editar ficha'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => context.push(AppRoutes.login),
                          icon: const Icon(Icons.account_circle_outlined),
                          label: const Text('Cuenta'),
                        ),
                      ),
                    ],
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
