/// Error de la capa de datos del perfil con mensaje en español para la UI.
class ProfileRepositoryException implements Exception {
  const ProfileRepositoryException(this.message, {this.cause});

  final String message;
  final Object? cause;

  @override
  String toString() =>
      'ProfileRepositoryException: $message'
      '${cause == null ? '' : ' ($cause)'}';
}
