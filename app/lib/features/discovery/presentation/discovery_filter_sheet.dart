import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../profile/data/fandom_catalog_repository.dart';
import '../../profile/domain/fandom_catalog.dart';
import '../../profile/domain/intent_mode.dart';
import 'discovery_deck_controller.dart';

/// Abre la hoja inferior de filtros de descubrimiento y devuelve el nuevo
/// [DeckFilterState] al confirmar (o `null` si se canceló).
Future<DeckFilterState?> showDiscoveryFilterSheet(
  BuildContext context, {
  required DeckFilterState initialFilter,
}) {
  return showModalBottomSheet<DeckFilterState>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (context) => DiscoveryFilterSheet(initialFilter: initialFilter),
  );
}

/// Hoja de filtros por modo de conexión y catálogo de fandoms.
class DiscoveryFilterSheet extends ConsumerStatefulWidget {
  const DiscoveryFilterSheet({required this.initialFilter, super.key});

  final DeckFilterState initialFilter;

  @override
  ConsumerState<DiscoveryFilterSheet> createState() =>
      _DiscoveryFilterSheetState();
}

class _DiscoveryFilterSheetState extends ConsumerState<DiscoveryFilterSheet> {
  late Set<String> _selectedFandomIds;
  IntentMode? _selectedIntentMode;

  @override
  void initState() {
    super.initState();
    _selectedFandomIds = Set<String>.from(
      widget.initialFilter.selectedFandomIds,
    );
    _selectedIntentMode = widget.initialFilter.intentMode;
  }

  bool _isFandomSelected(FandomCatalogItem item) {
    return _selectedFandomIds.contains(item.id) ||
        _selectedFandomIds.contains(item.slug);
  }

  void _toggleFandom(FandomCatalogItem item) {
    setState(() {
      if (_isFandomSelected(item)) {
        _selectedFandomIds.remove(item.id);
        _selectedFandomIds.remove(item.slug);
      } else {
        _selectedFandomIds.add(item.id);
      }
    });
  }

  void _clearDraft() {
    setState(() {
      _selectedFandomIds.clear();
      _selectedIntentMode = null;
    });
  }

  void _apply() {
    Navigator.of(context).pop(
      DeckFilterState(
        selectedFandomIds: Set<String>.unmodifiable(_selectedFandomIds),
        intentMode: _selectedIntentMode,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final catalogAsync = ref.watch(fandomCatalogProvider);
    final textTheme = Theme.of(context).textTheme;
    final maxHeight = MediaQuery.sizeOf(context).height * 0.85;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 10),
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.border,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 12, 8),
            child: Row(
              children: [
                const Icon(
                  Icons.tune_rounded,
                  color: AppColors.primary,
                  size: 22,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Filtrar descubrimiento',
                    style: textTheme.titleLarge,
                  ),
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
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Modo', style: textTheme.titleMedium),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      ChoiceChip(
                        key: const Key('filter-mode-all'),
                        label: const Text('Todos'),
                        selected: _selectedIntentMode == null,
                        onSelected: (_) =>
                            setState(() => _selectedIntentMode = null),
                      ),
                      for (final mode in IntentMode.values)
                        ChoiceChip(
                          key: Key('filter-mode-${mode.value}'),
                          label: Text(mode.label),
                          selected: _selectedIntentMode == mode,
                          onSelected: (_) =>
                              setState(() => _selectedIntentMode = mode),
                        ),
                    ],
                  ),
                  const SizedBox(height: 22),
                  Row(
                    children: [
                      Expanded(
                        child: Text('Fandoms', style: textTheme.titleMedium),
                      ),
                      if (_selectedFandomIds.isNotEmpty)
                        Text(
                          '${_selectedFandomIds.length} seleccionados',
                          style: textTheme.bodyMedium?.copyWith(
                            color: AppColors.secondary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Elige una o varias sagas para priorizar coincidencias.',
                    style: textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 12),
                  catalogAsync.when(
                    loading: () => const Padding(
                      padding: EdgeInsets.symmetric(vertical: 24),
                      child: Center(child: CircularProgressIndicator()),
                    ),
                    error: (error, _) => Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceElevated,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: AppColors.error.withValues(alpha: 0.5),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.error_outline_rounded,
                            color: AppColors.error,
                          ),
                          const SizedBox(width: 10),
                          const Expanded(
                            child: Text(
                              'No se pudo cargar el catálogo de fandoms.',
                            ),
                          ),
                          TextButton(
                            onPressed: () =>
                                ref.invalidate(fandomCatalogProvider),
                            child: const Text('Reintentar'),
                          ),
                        ],
                      ),
                    ),
                    data: (catalog) => Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final item in catalog)
                          _FandomFilterChip(
                            item: item,
                            selected: _isFandomSelected(item),
                            onTap: () => _toggleFandom(item),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const Divider(),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
              child: Row(
                children: [
                  OutlinedButton(
                    key: const Key('filter-clear-button'),
                    onPressed: _clearDraft,
                    child: const Text('Limpiar'),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      key: const Key('filter-apply-button'),
                      onPressed: _apply,
                      child: const Text(
                        'Aplicar filtros',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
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

class _FandomFilterChip extends StatelessWidget {
  const _FandomFilterChip({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final FandomCatalogItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = item.accentColorAsColor;

    return FilterChip(
      key: Key('filter-fandom-${item.slug}'),
      selected: selected,
      showCheckmark: false,
      avatar: Text(item.icon, style: const TextStyle(fontSize: 15)),
      label: Text(item.name),
      selectedColor: accent.withValues(alpha: 0.28),
      backgroundColor: AppColors.surfaceElevated,
      side: BorderSide(
        color: selected ? accent : AppColors.border,
        width: selected ? 1.5 : 1,
      ),
      labelStyle: TextStyle(
        color: AppColors.textPrimary,
        fontSize: 13,
        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
      ),
      onSelected: (_) => onTap(),
    );
  }
}
