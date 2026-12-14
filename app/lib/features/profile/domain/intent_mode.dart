/// Modo de conexión buscado por el usuario en su ficha de personaje.
enum IntentMode {
  dating(
    value: 'dating',
    label: 'Citas',
    description: 'Busco chispa y conexión romántica geek.',
  ),
  friendship(
    value: 'friendship',
    label: 'Amistad',
    description: 'Busco colegas para maratones, rol o co-op.',
  ),
  both(
    value: 'both',
    label: 'Ambos',
    description: 'Abierto tanto a citas como a nueva party.',
  );

  const IntentMode({
    required this.value,
    required this.label,
    required this.description,
  });

  final String value;
  final String label;
  final String description;

  static IntentMode fromValue(String raw) {
    return IntentMode.values.firstWhere(
      (mode) => mode.value == raw,
      orElse: () => IntentMode.both,
    );
  }
}
