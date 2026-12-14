import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/fandom_badge.dart';
import '../data/profile_repository.dart';
import '../domain/intent_mode.dart';

/// Esqueleto del asistente de creación de ficha de personaje (Fase 2).
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  IntentMode _selectedMode = IntentMode.both;

  @override
  Widget build(BuildContext context) {
    final sampleProfile = ref.watch(currentCharacterProfileProvider);
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Crear ficha de personaje')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Paso 1 · ¿Qué buscas?', style: textTheme.titleLarge),
                  const SizedBox(height: 6),
                  Text(
                    'Elige tu modo de conexión. En Fase 2 podrás seleccionar '
                    'hasta 5 fandoms y subir tu avatar a Supabase Storage.',
                    style: textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      for (final mode in IntentMode.values)
                        ChoiceChip(
                          label: Text(mode.label),
                          selected: _selectedMode == mode,
                          onSelected: (_) {
                            setState(() => _selectedMode = mode);
                          },
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    _selectedMode.description,
                    style: textTheme.bodyMedium?.copyWith(
                      color: AppColors.secondary,
                    ),
                  ),
                  const SizedBox(height: 24),
                  Text(
                    'Vista previa de badges',
                    style: textTheme.titleMedium,
                  ),
                  const SizedBox(height: 12),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${sampleProfile.displayName}, ${sampleProfile.age}',
                            style: textTheme.titleLarge,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${sampleProfile.city} · Modo: ${_selectedMode.label}',
                            style: textTheme.bodyMedium,
                          ),
                          const SizedBox(height: 14),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final fandom in sampleProfile.fandoms)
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
                  const SizedBox(height: 24),
                  FilledButton.icon(
                    onPressed: () => context.go(AppRoutes.discover),
                    icon: const Icon(Icons.check_circle_outline_rounded),
                    label: const Text('Ir a Descubrir'),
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
