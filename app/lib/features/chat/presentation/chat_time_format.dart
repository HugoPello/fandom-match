String _twoDigits(int value) => value.toString().padLeft(2, '0');

String _clock(DateTime local) =>
    '${_twoDigits(local.hour)}:${_twoDigits(local.minute)}';

String _date(DateTime local, DateTime now) {
  final dayMonth = '${_twoDigits(local.day)}/${_twoDigits(local.month)}';
  return local.year == now.year ? dayMonth : '$dayMonth/${local.year}';
}

/// Días naturales entre fechas locales, inmune a cambios de hora (DST).
int _calendarDaysBetween(DateTime local, DateTime now) {
  return DateTime.utc(
    now.year,
    now.month,
    now.day,
  ).difference(DateTime.utc(local.year, local.month, local.day)).inDays;
}

/// Etiqueta de actividad: `Ahora`, `Hace 5 min`, `19:40`, `Ayer`, `03/11`.
String formatActivityLabel(DateTime timestamp, {DateTime? now}) {
  final local = timestamp.toLocal();
  final reference = (now ?? DateTime.now()).toLocal();
  final elapsed = reference.difference(local);
  if (elapsed.inMinutes < 1) {
    return 'Ahora';
  }
  if (elapsed.inMinutes < 60) {
    return 'Hace ${elapsed.inMinutes} min';
  }
  return switch (_calendarDaysBetween(local, reference)) {
    0 => _clock(local),
    1 => 'Ayer',
    _ => _date(local, reference),
  };
}

/// Hora de un mensaje, con la fecha delante si no es de hoy.
String formatMessageTime(DateTime timestamp, {DateTime? now}) {
  final local = timestamp.toLocal();
  final reference = (now ?? DateTime.now()).toLocal();
  final days = _calendarDaysBetween(local, reference);
  if (days <= 0) {
    return _clock(local);
  }
  final prefix = days == 1 ? 'Ayer' : _date(local, reference);
  return '$prefix ${_clock(local)}';
}
