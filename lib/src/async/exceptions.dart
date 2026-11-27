/// Thrown when an entity with the requested identifier does not exist.
class EntityNotFoundException implements Exception {
  /// Creates an exception for the missing entity with the given [id].
  const EntityNotFoundException(this.id);

  /// The identifier that was looked up but not found.
  final String id;

  @override
  String toString() => 'EntityNotFoundException: no entity with id "$id"';
}
