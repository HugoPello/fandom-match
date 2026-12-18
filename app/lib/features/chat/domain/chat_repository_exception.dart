/// Error de la capa de matches y chat con mensaje en español para la UI.
class ChatRepositoryException implements Exception {
  const ChatRepositoryException(this.message, {this.cause});

  final String message;
  final Object? cause;

  @override
  String toString() =>
      'ChatRepositoryException: $message'
      '${cause == null ? '' : ' ($cause)'}';
}
