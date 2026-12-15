/// Error de la capa de descubrimiento con mensaje en español para la UI.
class DiscoveryRepositoryException implements Exception {
  const DiscoveryRepositoryException(this.message, {this.cause});

  final String message;
  final Object? cause;

  @override
  String toString() =>
      'DiscoveryRepositoryException: $message'
      '${cause == null ? '' : ' ($cause)'}';
}
