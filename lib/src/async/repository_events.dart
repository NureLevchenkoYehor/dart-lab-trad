import 'package:trad/src/models/identifiable.dart';

/// A change to the entities stored in an asynchronous repository.
sealed class RepositoryEvent<T extends Identifiable> {
  /// Creates an event.
  const RepositoryEvent();

  /// The identifier of the entity the event is about.
  String get id;
}

/// An entity with a previously unused identifier was stored.
final class EntityAdded<T extends Identifiable> extends RepositoryEvent<T> {
  /// Creates an event for the newly stored [entity].
  const EntityAdded(this.entity);

  /// The stored entity.
  final T entity;

  @override
  String get id => entity.id;

  @override
  String toString() => 'EntityAdded(id: "$id")';
}

/// An entity replaced a stored entity with the same identifier.
final class EntityUpdated<T extends Identifiable> extends RepositoryEvent<T> {
  /// Creates an event for the replacing [entity].
  const EntityUpdated(this.entity);

  /// The new version of the entity.
  final T entity;

  @override
  String get id => entity.id;

  @override
  String toString() => 'EntityUpdated(id: "$id")';
}

/// An entity was removed.
final class EntityRemoved<T extends Identifiable> extends RepositoryEvent<T> {
  /// Creates an event for the removed entity with the given [id].
  const EntityRemoved(this.id);

  @override
  final String id;

  @override
  String toString() => 'EntityRemoved(id: "$id")';
}
