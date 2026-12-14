import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../../../core/router/onboarding_gate_provider.dart';
import '../../../core/theme/app_colors.dart';
import '../../auth/data/auth_repository.dart';
import '../data/fandom_catalog_repository.dart';
import '../data/profile_repository.dart';
import '../domain/character_sheet_draft.dart';
import '../domain/fandom_catalog.dart';
import '../domain/intent_mode.dart';
import '../domain/selected_fandom_config.dart';
import 'avatar_picker.dart';
import 'character_sheet_card.dart';

/// Asistente de 4 pasos para crear o editar la ficha de personaje.
///
/// Entra en modo edición si [isEditing] es `true`, si la ruta trae
/// `?edit=1` o si la ficha existente aún no completó el onboarding
/// (se precargan los datos guardados).
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({this.isEditing = false, super.key});

  final bool isEditing;

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  static const int _stepCount = 4;
  static const List<String> _stepTitles = [
    'Identidad y modo',
    'Elige tus fandoms',
    'Atributos de cada universo',
    'Vista previa y guardar',
  ];

  final _identityFormKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _ageController = TextEditingController();
  final _cityController = TextEditingController();
  final _bioController = TextEditingController();

  int _step = 0;
  IntentMode _intentMode = IntentMode.both;
  List<SelectedFandomConfig> _selections = const [];

  Uint8List? _avatarBytes;
  PickedAvatar? _pendingAvatar;
  String? _avatarUrl;

  bool _didInit = false;
  bool _isEditing = false;
  bool _loadingExisting = true;
  String? _loadExistingError;
  bool _showFandomError = false;
  bool _showAttributeErrors = false;
  bool _saving = false;
  String? _saveError;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_didInit) {
      return;
    }
    _didInit = true;
    _isEditing = widget.isEditing || _routeRequestsEdit();
    _loadExistingSheet();
  }

  bool _routeRequestsEdit() {
    if (GoRouter.maybeOf(context) == null) {
      return false;
    }
    try {
      return GoRouterState.of(context).uri.queryParameters['edit'] == '1';
    } on Object {
      return false;
    }
  }

  Future<void> _loadExistingSheet({bool forceRefresh = false}) async {
    if (forceRefresh) {
      setState(() {
        _loadingExisting = true;
        _loadExistingError = null;
      });
      ref.invalidate(currentCharacterSheetProvider);
    }

    CurrentCharacterSheet? sheet;
    String? loadError;
    try {
      sheet = await ref.read(currentCharacterSheetProvider.future);
    } on ProfileRepositoryException catch (error) {
      loadError = error.message;
    } on Object {
      loadError = 'No se pudo cargar tu ficha actual. Revisa tu conexión.';
    }
    if (!mounted) {
      return;
    }
    final authDisplayName = ref.read(currentAuthUserProvider)?.displayName;
    setState(() {
      _loadingExisting = false;
      if (loadError != null && _isEditing) {
        // En edición no abrimos un formulario vacío que sobrescribiría la ficha.
        _loadExistingError = loadError;
        return;
      }
      _loadExistingError = null;
      if (sheet != null) {
        _prefill(sheet.draft);
      } else if (authDisplayName != null &&
          authDisplayName.trim().isNotEmpty &&
          _nameController.text.isEmpty) {
        _nameController.text = authDisplayName.trim();
      }
    });
  }

  void _prefill(CharacterSheetDraft draft) {
    _nameController.text = draft.displayName;
    _ageController.text = draft.age?.toString() ?? '';
    _cityController.text = draft.city;
    _bioController.text = draft.bio;
    _intentMode = draft.intentMode;
    _selections = draft.orderedFandoms;
    _avatarUrl = draft.avatarUrl;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _ageController.dispose();
    _cityController.dispose();
    _bioController.dispose();
    super.dispose();
  }

  CharacterSheetDraft _buildDraft() {
    return CharacterSheetDraft(
      displayName: _nameController.text,
      age: int.tryParse(_ageController.text.trim()),
      city: _cityController.text,
      bio: _bioController.text,
      intentMode: _intentMode,
      selectedFandoms: _selections,
      avatarUrl: _avatarUrl,
    );
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  // ---------------------------------------------------------------------------
  // Avatar
  // ---------------------------------------------------------------------------

  Future<void> _pickAvatar() async {
    PickedAvatar? picked;
    try {
      picked = await ref.read(avatarPickerProvider).pickFromGallery();
    } on Object {
      if (mounted) {
        _showMessage('No se pudo abrir la galería.');
      }
      return;
    }
    if (picked == null || !mounted) {
      return;
    }
    final error = picked.validationError;
    if (error != null) {
      _showMessage(error);
      return;
    }
    setState(() {
      _avatarBytes = picked!.bytes;
      _pendingAvatar = picked;
    });
  }

  void _removeAvatar() {
    setState(() {
      _avatarBytes = null;
      _pendingAvatar = null;
      _avatarUrl = null;
    });
  }

  // ---------------------------------------------------------------------------
  // Fandoms y atributos
  // ---------------------------------------------------------------------------

  void _toggleFandom(FandomCatalogItem fandom) {
    final isSelected = _selections.any((s) => s.fandomId == fandom.id);
    if (isSelected) {
      setState(() {
        _selections = [
          for (final s in _selections)
            if (s.fandomId != fandom.id) s,
        ];
      });
      return;
    }
    if (_selections.length >= CharacterSheetRules.maxFandoms) {
      _showMessage('Máximo 5 fandoms. Quita uno para añadir ${fandom.name}.');
      return;
    }
    setState(() {
      _showFandomError = false;
      _selections = [
        ..._selections,
        SelectedFandomConfig(
          fandomId: fandom.id,
          sortOrder: _selections.length,
        ),
      ];
    });
  }

  void _toggleAttribute(String fandomId, String key, String value) {
    setState(() {
      _selections = [
        for (final s in _selections)
          if (s.fandomId == fandomId)
            s.withAttribute(
              key,
              s.selectedAttributes[key] == value ? null : value,
            )
          else
            s,
      ];
    });
  }

  // ---------------------------------------------------------------------------
  // Navegación del wizard
  // ---------------------------------------------------------------------------

  void _goToStep(int step) {
    FocusScope.of(context).unfocus();
    setState(() {
      _step = step;
      _saveError = null;
    });
  }

  void _next(List<FandomCatalogItem> catalog) {
    final draft = _buildDraft();
    switch (_step) {
      case 0:
        if (!(_identityFormKey.currentState?.validate() ?? false) ||
            draft.validateIdentity().isNotEmpty) {
          return;
        }
      case 1:
        final issues = draft.validateFandomSelection(catalog);
        if (issues.isNotEmpty) {
          setState(() => _showFandomError = true);
          _showMessage(issues.first.message);
          return;
        }
      case 2:
        final issues = draft.validateAttributes(catalog);
        if (issues.isNotEmpty) {
          setState(() => _showAttributeErrors = true);
          _showMessage(issues.first.message);
          return;
        }
    }
    _goToStep(_step + 1);
  }

  void _back() {
    if (_step > 0) {
      _goToStep(_step - 1);
    }
  }

  Future<void> _save(List<FandomCatalogItem> catalog) async {
    final preflight = _buildDraft().validate(catalog);
    if (preflight.isNotEmpty) {
      setState(() => _saveError = preflight.first.message);
      return;
    }
    setState(() {
      _saving = true;
      _saveError = null;
    });
    final repository = ref.read(profileRepositoryProvider);
    final gateNotifier = ref.read(onboardingGateProvider.notifier);
    try {
      final pending = _pendingAvatar;
      if (pending != null) {
        final url = await repository.uploadAvatar(
          bytes: pending.bytes,
          fileExtension: pending.fileExtension,
          mimeType: pending.mimeType,
        );
        // Evita re-subir el avatar si falla el guardado y se reintenta.
        _avatarUrl = url;
        _pendingAvatar = null;
        if (!mounted) {
          return;
        }
      }
      await repository.saveCharacterSheet(_buildDraft());
      gateNotifier.markCompleted();
      if (!mounted) {
        return;
      }
      ref.invalidate(currentCharacterSheetProvider);
      _showMessage('¡Ficha de personaje guardada!');
      if (GoRouter.maybeOf(context) != null) {
        context.go(_isEditing ? AppRoutes.profile : AppRoutes.discover);
      }
    } on CharacterSheetValidationException catch (error) {
      _setSaveError(error.message);
    } on ProfileRepositoryException catch (error) {
      _setSaveError(error.message);
    } on Object {
      _setSaveError('No se pudo guardar tu ficha. Revisa tu conexión.');
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  void _setSaveError(String message) {
    if (mounted) {
      setState(() => _saveError = message);
    }
  }

  // ---------------------------------------------------------------------------
  // UI
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final catalogAsync = ref.watch(fandomCatalogProvider);
    final readyCatalog =
        (_loadingExisting || _loadExistingError != null)
            ? null
            : catalogAsync.value;

    return PopScope(
      canPop: _step == 0 && !_saving,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_saving) {
          _back();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(_isEditing ? 'Editar ficha' : 'Crear ficha de personaje'),
        ),
        body: SafeArea(
          child: catalogAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (error, _) => _CatalogErrorView(
              message: error is ProfileRepositoryException
                  ? error.message
                  : 'No se pudo cargar el catálogo de fandoms.',
              onRetry: () => ref.invalidate(fandomCatalogProvider),
            ),
            data: (catalog) {
              if (_loadingExisting) {
                return const Center(child: CircularProgressIndicator());
              }
              if (_loadExistingError != null) {
                return _CatalogErrorView(
                  message: _loadExistingError!,
                  onRetry: () => _loadExistingSheet(forceRefresh: true),
                );
              }
              return _buildWizard(context, catalog);
            },
          ),
        ),
        bottomNavigationBar: readyCatalog == null
            ? null
            : SafeArea(top: false, child: _buildBottomBar(readyCatalog)),
      ),
    );
  }

  Widget _buildWizard(BuildContext context, List<FandomCatalogItem> catalog) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _StepHeader(
          step: _step,
          stepCount: _stepCount,
          title: _stepTitles[_step],
        ),
        Expanded(
          child: SingleChildScrollView(
            key: ValueKey('onboarding-step-$_step'),
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: switch (_step) {
                  0 => _buildIdentityStep(context),
                  1 => _buildFandomStep(context, catalog),
                  2 => _buildAttributeStep(context, catalog),
                  _ => _buildPreviewStep(context, catalog),
                },
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildBottomBar(List<FandomCatalogItem> catalog) {
    final isLast = _step == _stepCount - 1;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          if (_step > 0) ...[
            OutlinedButton(
              key: const Key('onboarding-back'),
              onPressed: _saving ? null : _back,
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 14),
              ),
              child: const Text('Atrás'),
            ),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: isLast
                ? FilledButton(
                    key: const Key('onboarding-save'),
                    onPressed: _saving ? null : () => _save(catalog),
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                    ),
                    child: _saving
                        ? const SizedBox.square(
                            dimension: 22,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.4,
                              color: Colors.white,
                            ),
                          )
                        : const Text(
                            'Guardar ficha de personaje',
                            textAlign: TextAlign.center,
                          ),
                  )
                : FilledButton(
                    key: const Key('onboarding-next'),
                    onPressed: () => _next(catalog),
                    child: const Text('Siguiente'),
                  ),
          ),
        ],
      ),
    );
  }

  // Paso 1 --------------------------------------------------------------------

  Widget _buildIdentityStep(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final hasAvatar = _avatarBytes != null || _avatarUrl != null;

    return Form(
      key: _identityFormKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Así te verán en Descubrir. Puedes cambiarlo cuando quieras.',
            style: textTheme.bodyMedium,
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 16,
            runSpacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              CharacterAvatar(
                displayName: _nameController.text,
                avatarBytes: _avatarBytes,
                avatarUrl: _avatarUrl,
                size: 88,
              ),
              Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  OutlinedButton.icon(
                    key: const Key('avatar-pick'),
                    onPressed: _pickAvatar,
                    icon: const Icon(Icons.photo_library_outlined),
                    label: Text(hasAvatar ? 'Cambiar foto' : 'Elegir foto'),
                  ),
                  if (hasAvatar)
                    TextButton.icon(
                      key: const Key('avatar-remove'),
                      onPressed: _removeAvatar,
                      icon: const Icon(Icons.delete_outline_rounded),
                      label: const Text('Quitar foto'),
                    ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 20),
          TextFormField(
            key: const Key('onboarding-name'),
            controller: _nameController,
            textInputAction: TextInputAction.next,
            maxLength: CharacterSheetRules.displayNameMax,
            decoration: const InputDecoration(
              labelText: 'Alias o nombre',
              prefixIcon: Icon(Icons.person_outline_rounded),
            ),
            onChanged: (_) => setState(() {}),
            validator: CharacterSheetRules.validateDisplayName,
          ),
          const SizedBox(height: 8),
          TextFormField(
            key: const Key('onboarding-age'),
            controller: _ageController,
            textInputAction: TextInputAction.next,
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(3),
            ],
            decoration: const InputDecoration(
              labelText: 'Edad',
              prefixIcon: Icon(Icons.cake_outlined),
            ),
            validator: CharacterSheetRules.validateAgeText,
          ),
          const SizedBox(height: 16),
          TextFormField(
            key: const Key('onboarding-city'),
            controller: _cityController,
            textInputAction: TextInputAction.next,
            maxLength: CharacterSheetRules.cityMax,
            decoration: const InputDecoration(
              labelText: 'Ciudad o región',
              prefixIcon: Icon(Icons.place_outlined),
            ),
            validator: CharacterSheetRules.validateCity,
          ),
          const SizedBox(height: 8),
          TextFormField(
            key: const Key('onboarding-bio'),
            controller: _bioController,
            minLines: 3,
            maxLines: 5,
            maxLength: CharacterSheetRules.bioMax,
            decoration: const InputDecoration(
              labelText: 'Bio corta (recomendada)',
              hintText: 'Tu misión secundaria favorita, tu plan ideal…',
              alignLabelWithHint: true,
            ),
            validator: CharacterSheetRules.validateBio,
          ),
          const SizedBox(height: 16),
          Text('¿Qué buscas?', style: textTheme.titleMedium),
          const SizedBox(height: 10),
          for (final mode in IntentMode.values) ...[
            _IntentOptionTile(
              key: Key('intent-${mode.value}'),
              mode: mode,
              selected: _intentMode == mode,
              onTap: () => setState(() => _intentMode = mode),
            ),
            const SizedBox(height: 8),
          ],
        ],
      ),
    );
  }

  // Paso 2 --------------------------------------------------------------------

  Widget _buildFandomStep(
    BuildContext context,
    List<FandomCatalogItem> catalog,
  ) {
    final textTheme = Theme.of(context).textTheme;
    final count = _selections.length;
    final atLimit = count >= CharacterSheetRules.maxFandoms;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Elige entre 1 y 5 universos que definan tu ficha.',
          style: textTheme.bodyMedium,
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Icon(
              atLimit ? Icons.lock_outline_rounded : Icons.auto_awesome,
              size: 18,
              color: atLimit ? AppColors.clashAccent : AppColors.secondary,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                '$count / ${CharacterSheetRules.maxFandoms} seleccionados',
                key: const Key('fandom-counter'),
                style: textTheme.titleMedium,
              ),
            ),
          ],
        ),
        if (_showFandomError && count == 0) ...[
          const SizedBox(height: 6),
          Text(
            'Elige al menos 1 fandom para continuar.',
            style: textTheme.bodyMedium?.copyWith(color: AppColors.error),
          ),
        ],
        const SizedBox(height: 14),
        LayoutBuilder(
          builder: (context, constraints) {
            const spacing = 10.0;
            final columns = constraints.maxWidth >= 480 ? 3 : 2;
            final tileWidth =
                (constraints.maxWidth - spacing * (columns - 1)) / columns;
            return Wrap(
              spacing: spacing,
              runSpacing: spacing,
              children: [
                for (final fandom in catalog)
                  SizedBox(
                    width: tileWidth,
                    child: _FandomTile(
                      key: Key('fandom-tile-${fandom.slug}'),
                      fandom: fandom,
                      selected: _selections.any((s) => s.fandomId == fandom.id),
                      dimmed:
                          atLimit &&
                          !_selections.any((s) => s.fandomId == fandom.id),
                      onTap: () => _toggleFandom(fandom),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }

  // Paso 3 --------------------------------------------------------------------

  Widget _buildAttributeStep(
    BuildContext context,
    List<FandomCatalogItem> catalog,
  ) {
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Configura 1 o 2 atributos por universo: se mostrarán como badges '
          'en tu ficha.',
          style: textTheme.bodyMedium,
        ),
        const SizedBox(height: 14),
        for (final selection in _selections)
          if (catalog.byId(selection.fandomId) case final fandom?) ...[
            _AttributeCard(
              fandom: fandom,
              selection: selection,
              showError:
                  _showAttributeErrors && selection.selectedAttributes.isEmpty,
              onToggle: (key, value) => _toggleAttribute(fandom.id, key, value),
            ),
            const SizedBox(height: 14),
          ],
      ],
    );
  }

  // Paso 4 --------------------------------------------------------------------

  Widget _buildPreviewStep(
    BuildContext context,
    List<FandomCatalogItem> catalog,
  ) {
    final textTheme = Theme.of(context).textTheme;
    final preview = _buildDraft().toSummary(id: 'preview', catalog: catalog);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Así verán otros tu ficha al hacer swipe.',
          style: textTheme.bodyMedium,
        ),
        const SizedBox(height: 14),
        CharacterSheetCard(profile: preview, avatarBytes: _avatarBytes),
        const SizedBox(height: 16),
        Text('¿Algo que ajustar?', style: textTheme.titleMedium),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ActionChip(
              avatar: const Icon(Icons.person_outline_rounded, size: 18),
              label: const Text('Identidad'),
              onPressed: _saving ? null : () => _goToStep(0),
            ),
            ActionChip(
              avatar: const Icon(Icons.grid_view_rounded, size: 18),
              label: const Text('Fandoms'),
              onPressed: _saving ? null : () => _goToStep(1),
            ),
            ActionChip(
              avatar: const Icon(Icons.tune_rounded, size: 18),
              label: const Text('Atributos'),
              onPressed: _saving ? null : () => _goToStep(2),
            ),
          ],
        ),
        if (_saveError != null) ...[
          const SizedBox(height: 16),
          Container(
            key: const Key('onboarding-save-error'),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.error.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.error.withValues(alpha: 0.5)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.error_outline_rounded, color: AppColors.error),
                const SizedBox(width: 10),
                Expanded(child: Text(_saveError!, style: textTheme.bodyLarge)),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

// -----------------------------------------------------------------------------
// Widgets auxiliares
// -----------------------------------------------------------------------------

class _StepHeader extends StatelessWidget {
  const _StepHeader({
    required this.step,
    required this.stepCount,
    required this.title,
  });

  final int step;
  final int stepCount;
  final String title;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Paso ${step + 1} de $stepCount',
            style: textTheme.labelLarge?.copyWith(color: AppColors.secondary),
          ),
          const SizedBox(height: 2),
          Text(title, style: textTheme.titleLarge),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: (step + 1) / stepCount,
              minHeight: 6,
              backgroundColor: AppColors.surfaceElevated,
            ),
          ),
        ],
      ),
    );
  }
}

class _IntentOptionTile extends StatelessWidget {
  const _IntentOptionTile({
    required this.mode,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final IntentMode mode;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final accent = selected ? AppColors.matchAccent : AppColors.border;
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected
            ? AppColors.matchAccent.withValues(alpha: 0.12)
            : AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: accent, width: selected ? 1.5 : 1),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                Icon(
                  intentModeIcon(mode),
                  color: selected
                      ? AppColors.matchAccent
                      : AppColors.textSecondary,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(mode.label, style: textTheme.titleMedium),
                      Text(mode.description, style: textTheme.bodyMedium),
                    ],
                  ),
                ),
                if (selected)
                  const Icon(
                    Icons.check_circle_rounded,
                    color: AppColors.matchAccent,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _FandomTile extends StatelessWidget {
  const _FandomTile({
    required this.fandom,
    required this.selected,
    required this.dimmed,
    required this.onTap,
    super.key,
  });

  final FandomCatalogItem fandom;
  final bool selected;
  final bool dimmed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final accent = fandom.accentColorAsColor;
    return Semantics(
      selected: selected,
      button: true,
      label: fandom.name,
      child: Opacity(
        opacity: dimmed ? 0.5 : 1,
        child: Material(
          color: selected ? accent.withValues(alpha: 0.18) : AppColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(
              color: selected ? accent : AppColors.border,
              width: selected ? 2 : 1,
            ),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 128),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(fandom.icon, style: const TextStyle(fontSize: 26)),
                        const Spacer(),
                        Icon(
                          selected
                              ? Icons.check_circle_rounded
                              : Icons.add_circle_outline_rounded,
                          color: selected ? accent : AppColors.textMuted,
                          size: 22,
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      fandom.name,
                      style: textTheme.titleMedium,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      fandom.description,
                      style: textTheme.bodyMedium?.copyWith(fontSize: 12),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AttributeCard extends StatelessWidget {
  const _AttributeCard({
    required this.fandom,
    required this.selection,
    required this.showError,
    required this.onToggle,
  });

  final FandomCatalogItem fandom;
  final SelectedFandomConfig selection;
  final bool showError;
  final void Function(String key, String value) onToggle;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final accent = fandom.accentColorAsColor;
    final chosen = selection.selectedAttributes.length;
    final maxAttributes = fandom.attributes.length.clamp(
      CharacterSheetRules.minAttributesPerFandom,
      CharacterSheetRules.maxAttributesPerFandom,
    );

    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(
          color: showError ? AppColors.error : accent.withValues(alpha: 0.6),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(fandom.icon, style: const TextStyle(fontSize: 22)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    fandom.name,
                    style: textTheme.titleMedium,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Text(
                  '$chosen/$maxAttributes',
                  style: textTheme.labelLarge?.copyWith(
                    color: chosen > 0
                        ? AppColors.success
                        : AppColors.textSecondary,
                  ),
                ),
              ],
            ),
            if (showError)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  'Elige al menos 1 atributo.',
                  style: textTheme.bodyMedium?.copyWith(color: AppColors.error),
                ),
              ),
            for (final attribute in fandom.attributes) ...[
              const SizedBox(height: 12),
              Text(attribute.label, style: textTheme.labelLarge),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final option in attribute.options)
                    _OptionChip(
                      key: Key(
                        'attr-${fandom.slug}-${attribute.key}-${option.value}',
                      ),
                      option: option,
                      selected:
                          selection.selectedAttributes[attribute.key] ==
                          option.value,
                      onTap: () => onToggle(attribute.key, option.value),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _OptionChip extends StatelessWidget {
  const _OptionChip({
    required this.option,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final FandomAttributeOption option;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = option.colorAsColor(fallback: AppColors.primary.toARGB32());
    return ChoiceChip(
      avatar: option.emoji.isEmpty ? null : Text(option.emoji),
      label: Text(option.label),
      selected: selected,
      showCheckmark: false,
      selectedColor: color.withValues(alpha: 0.35),
      side: BorderSide(
        color: selected ? color : AppColors.border,
        width: selected ? 1.5 : 1,
      ),
      onSelected: (_) => onTap(),
    );
  }
}

class _CatalogErrorView extends StatelessWidget {
  const _CatalogErrorView({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.cloud_off_rounded,
              size: 44,
              color: AppColors.error,
            ),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyLarge,
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Reintentar'),
            ),
          ],
        ),
      ),
    );
  }
}
