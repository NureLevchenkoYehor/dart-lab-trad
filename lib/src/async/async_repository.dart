import 'package:trad/src/async/exceptions.dart';
import 'package:trad/src/models/identifiable.dart';
import 'package:trad/src/models/repository.dart';

/// The default simulated delay of a single storage operation.
const defaultRepositoryLatency = Duration(milliseconds: 300);

/// An asynchronous repository of [Identifiable] entities.
///
/// Simulates a slow data source (a file or a network service) by delaying
/// every operation with [Future.delayed]. Storage itself is delegated to
/// the synchronous [Repository] from Laboratory Work 2.
class AsyncRepository<T extends Identifiable> {
  /// Creates a repository whose operations each take [latency] to complete.
  ///
  /// Pass [Duration.zero] in tests to avoid real waiting.
  AsyncRepository({this.latency = defaultRepositoryLatency});

  /// The simulated delay applied to every operation.
  final Duration latency;

  final Repository<T> _store = Repository<T>();

  /// Returns the entity with the given [id], or `null` if there is none.
  Future<T?> load(String id) async {
    await _simulateLatency();
    return _store.findById(id);
  }

  /// Returns the entity with the given [id].
  ///
  /// Throws an [EntityNotFoundException] if there is no such entity.
  Future<T> loadOrThrow(String id) async {
    final item = await load(id);
    if (item == null) {
      throw EntityNotFoundException(id);
    }
    return item;
  }

  /// Returns all stored entities in insertion order.
  Future<List<T>> loadAll() async {
    await _simulateLatency();
    return _store.getAll();
  }

  /// Stores [item], replacing any entity with the same id.
  Future<void> save(T item) async {
    await _simulateLatency();
    _store.add(item);
  }

  /// Removes the entity with the given [id].
  ///
  /// Completes with `true` if an entity was removed, or `false` if there
  /// was no such entity.
  Future<bool> delete(String id) async {
    await _simulateLatency();
    return _store.remove(id);
  }

  Future<void> _simulateLatency() => Future<void>.delayed(latency);
}
