#import "@local/nure:0.3.0": *
#import style: spacing

#let w = work(
  ..toml("doc.toml"),
)

#set document(..w.document)
#show: style.dstu.with(skip: 1)

#report.title-page(w)

// Автоматична нумерація рядків у лістингах із вказаною мовою.
// Блоки без мови (дерева каталогів, виведення програм) лишаються без номерів.
#show raw.where(block: true): it => {
  if it.lang == none { return it }
  show raw.line: line => {
    box(width: 1.5em, align(right, str(line.number)))
    h(0.75em)
    line.body
  }
  it
}

#title-heading(w)
#v(-spacing)

== Мета роботи
Отримання навичок реалізації асинхронної та паралельної обробки даних засобами мови Dart: об'єктів `Future` і конструкцій `async`/`await`, потоків даних `Stream` та ізолятів, а також навичок написання модульних тестів для асинхронного коду.

== Завдання
Доповнити модель, побудовану в лабораторній роботі 2 (консольний каталог музичних треків), асинхронним шаром доступу до даних, потоковою обробкою подій та винесенням важкого обчислення в окремий ізолят. Джерело даних на цьому етапі імітується затримками `Future.delayed`. Реалізувати:
- асинхронне сховище з операціями завантаження, збереження та видалення, кожна з яких повертає `Future`, з увімкненими лінтами `unawaited_futures` і `discarded_futures`;
- демонстрації забутого `await`, послідовного та одночасного виконання, обробки помилок групи операцій і неспійманої асинхронної помилки;
- генератор `async*`, джерело подій на основі `StreamController`, обробку помилки в середині потоку, порівняння потоків одноразової підписки та широкомовних, конвеєр трансформації `where`, `map`, `take`;
- винесення важкого синхронного обчислення в `Isolate.run` з вимірюванням часу до та після;
- модульні тести (`package:test`) асинхронних операцій сховища та потоків.

Предметна область та вхідні дані не змінилися: це каталог музичних треків і константний список `sampleTrackCsvRows` із 15 рядків, серед яких 4 пошкоджені.

== Хід роботи
#v(-spacing)
=== Структура програми
Весь вихідний код опубліковано на платформі GitHub @repo (гілка `lab-3`). Обґрунтування прийнятих рішень також наведено у файлі `README.md` репозиторію. Код відповідає настановам Effective Dart @effective_dart. Асинхронний шар розміщено в каталозі `lib/src/async/`, а єдиним публічним фасадом пакета лишається `lib/core.dart`. Нові файли наведено в @files[таблиці].

#figure(
  table(
    columns: (auto, 1fr),
    align: left,
    table.header([Файл], [Призначення]),
    [`lib/src/async/async_repository.dart`], [Асинхронне сховище `AsyncRepository`, потік змін, генератор `watchAll`],
    [`lib/src/async/exceptions.dart`], [Виняток `EntityNotFoundException`],
    [`lib/src/async/repository_events.dart`], [Запечатана ієрархія подій `RepositoryEvent`],
    [`lib/src/async/pipelines.dart`], [Розбір потоку рядків CSV, конвеєр трансформації подій],
    [`lib/src/analytics.dart`], [Важке синхронне обчислення для `Isolate.run`],
    [`test/async_repository_test.dart`], [Тести операцій сховища],
    [`test/repository_streams_test.dart`], [Тести потоку змін, генератора та конвеєрів],
    [`test/analytics_test.dart`], [Тести обчислення та його виконання в ізоляті],
  ),
  caption: [Нові файли проєкту],
) <files>

Функцію `main` у `bin/trad.dart` перетворено на асинхронну. Демонстрації лабораторної роботи 2 винесено у функцію `_runModelDemo`, а кожну демонстрацію цієї роботи оформлено окремою асинхронною функцією (розділи 12--22 виводу програми).

У лістингах звіту документаційні коментарі опущено, а пропущені фрагменти коду позначено коментарем `// ...`. Виведення програми наведено без змін.

=== Лінти `unawaited_futures` і `discarded_futures`
Лінти додано до файлу `analysis_options.yaml` (@lints). Одразу після цього `dart analyze` не знайшов жодного зауваження: код лабораторної роботи 2 був повністю синхронним і не містив `Future`. Надалі лінт `unawaited_futures` підсвітив виклик без `await` (див. пункт про забутий `await`) та підстановку об'єкта `Future` у рядок. Виклики, у яких `await` пропущено навмисно, обгорнуто в `unawaited()` з бібліотеки `dart:async`.

#figure(
  ```yaml
  include: package:lints/recommended.yaml

  linter:
    rules:
      - avoid_positional_boolean_parameters
      - unnecessary_lambdas
      - prefer_final_locals
      - prefer_final_in_for_each
      - no_dynamic_casts
      - no_raw_types
      - public_member_api_docs
      - omit_local_variable_types
      - unawaited_futures
      - discarded_futures
  ```,
  caption: [Файл `analysis_options.yaml`],
) <lints>

=== Асинхронне сховище
Клас `AsyncRepository<T extends Identifiable>` не дублює логіку зберігання, а делегує її синхронному `Repository<T>` з лабораторної роботи 2. Асинхронний шар додає лише затримку кожної операції та сповіщення про зміни (@repository). Операції `load`, `loadOrThrow`, `loadAll`, `save` і `delete` повертають `Future`. Затримка передається параметром конструктора `latency` (типово 300 мс), тому тести передають `Duration.zero` і виконуються без реального очікування. Метод `loadOrThrow` для відсутньої сутності кидає власний виняток `EntityNotFoundException`, що містить ідентифікатор.

#figure(
  ```dart
  class AsyncRepository<T extends Identifiable> {
    AsyncRepository({
      this.latency = defaultRepositoryLatency,
      this.watchInterval = defaultWatchInterval,
      this.log,
    });

    final Duration latency;
    // ...
    final Repository<T> _store = Repository<T>();
    final StreamController<RepositoryEvent<T>> _changes = StreamController();

    Stream<RepositoryEvent<T>> get changes => _changes.stream;

    Future<T?> load(String id) async {
      await _simulateLatency();
      return _store.findById(id);
    }

    Future<T> loadOrThrow(String id) async {
      final item = await load(id);
      if (item == null) {
        throw EntityNotFoundException(id);
      }
      return item;
    }

    // ...
    Future<void> save(T item) async {
      await _simulateLatency();
      final isUpdate = _store.findById(item.id) != null;
      _store.add(item);
      _changes.add(isUpdate ? EntityUpdated(item) : EntityAdded(item));
    }

    Future<bool> delete(String id) async {
      await _simulateLatency();
      final removed = _store.remove(id);
      if (removed) {
        _changes.add(EntityRemoved(id));
      }
      return removed;
    }

    // ...
    Future<void> _simulateLatency() => Future<void>.delayed(latency);
  }
  ```,
  caption: [Фрагмент класу `AsyncRepository`],
) <repository>

=== Забутий `await`
Ту саму операцію `save` викликано спершу з `await`, а потім без нього (@forgotten-await). Без `await` наступний рядок виконується одразу, `load` повертає не трек, а об'єкт `Future`, а повідомлення про завершення збереження з'являється вже після всіх наступних рядків:

```
[with await] before save: 0 ms
[with await] after save: 310 ms
[with await] load result: ALL MY FELLAS
[no await] before save: 0 ms
[no await] after save: 0 ms
[no await] load result: Instance of 'Future<Track?>'
[no await] save actually finished: 303 ms
```

#figure(
  ```dart
  stopwatch.reset();
  print('[no await] before save: ${stopwatch.elapsedMilliseconds} ms');
  // The await is left out on purpose. `unawaited` marks this for the
  // `unawaited_futures` lint, which would otherwise flag the call.
  unawaited(
    repository.save(second).then((_) {
      print(
        '[no await] save actually finished: '
        '${stopwatch.elapsedMilliseconds} ms',
      );
    }),
  );
  print('[no await] after save: ${stopwatch.elapsedMilliseconds} ms');
  final pending = repository.load(second.id);
  print('[no await] load result: ${pending.toString()}');
  await pending;
  ```,
  caption: [Виклик `save` без `await`],
) <forgotten-await>

Якщо прибрати обгортку `unawaited`, аналізатор видає зауваження:

```
info - bin/trad.dart:279:27 - Missing an 'await' for the 'Future' computed by this expression. Try adding an 'await' or wrapping the expression with 'unawaited' (if it is a 'Future'). - unawaited_futures
```

=== Послідовне та одночасне виконання
Три операції `load` із затримкою 500 мс виконано спершу через послідовні `await`, а потім через `Future.wait` (@sequential):

```
Sequential awaits: 1502 ms
Future.wait: 502 ms
```

#figure(
  ```dart
  final stopwatch = Stopwatch()..start();
  for (final id in ids) {
    await repository.load(id);
  }
  print('Sequential awaits: ${stopwatch.elapsedMilliseconds} ms');

  stopwatch.reset();
  await Future.wait([for (final id in ids) repository.load(id)]);
  print('Future.wait: ${stopwatch.elapsedMilliseconds} ms');
  ```,
  caption: [Вимірювання послідовного та одночасного виконання],
) <sequential>

Асинхронність не прискорює самі операції, але усуває простій: три очікування через `Future.wait` перекриваються в часі, і загальний час дорівнює часу найдовшої операції.

=== Обробка помилок групи операцій
Друга з трьох одночасних операцій запитує відсутній ідентифікатор і завершується помилкою. Ситуацію оброблено двома способами (@group-errors):

```
Future.wait threw: EntityNotFoundException: no entity with id "missing:track"
Results of the operations that succeeded are not available.
.wait threw ParallelWaitError
  [0] id="ALL MY FELLAS:ALL MY FELLAS" value: ALL MY FELLAS, error: null
  [1] id="missing:track" value: null, error: EntityNotFoundException: no entity with id "missing:track"
  [2] id="Forgotten Arcade:Bitrate" value: Bitrate, error: null
```

#figure(
  ```dart
  try {
    await Future.wait([for (final id in ids) repository.loadOrThrow(id)]);
  } on EntityNotFoundException catch (e) {
    print('Future.wait threw: $e');
    print('Results of the operations that succeeded are not available.');
  }

  try {
    await [for (final id in ids) repository.loadOrThrow(id)].wait;
  } on ParallelWaitError<List<Track?>, List<AsyncError?>> catch (e) {
    print('.wait threw ParallelWaitError');
    for (var i = 0; i < ids.length; i++) {
      final value = e.values[i]?.trackName;
      final error = e.errors[i]?.error;
      print('  [$i] id="${ids[i]}" value: $value, error: $error');
    }
  }
  ```,
  caption: [Обробка помилки через `Future.wait` та `.wait`],
) <group-errors>

Порівняння доступної інформації:
- `Future.wait` повертає лише першу помилку, а результати успішних операцій втрачаються;
- розширення `.wait` кидає `ParallelWaitError`, у якому список `values` містить результати всіх операцій (`null` для невдалих), а список `errors` -- помилки (`null` для успішних), тож видно, яка саме операція завершилася невдачею і що повернули інші.

=== Неспіймана асинхронна помилка
Виклик `loadOrThrow` для відсутнього ідентифікатора виконано з `await` та без нього всередині `try`/`catch` (@uncaught). Щоб помилка не завершила програму, другий виклик виконано в зоні `runZonedGuarded`:

```
[with await] caught by try/catch: EntityNotFoundException: no entity with id "missing:track"
[no await] try/catch finished without catching anything
[no await] error reached the zone handler: EntityNotFoundException: no entity with id "missing:track"
```

#figure(
  ```dart
  try {
    await repository.loadOrThrow(_missingTrackId);
  } on EntityNotFoundException catch (e) {
    print('[with await] caught by try/catch: $e');
  }

  final errorReported = Completer<void>();
  runZonedGuarded(
    () {
      try {
        // The await is left out on purpose; see the comment in
        // `_demoForgottenAwait`.
        unawaited(repository.loadOrThrow(_missingTrackId));
      } on EntityNotFoundException catch (e) {
        print('[no await] caught by try/catch: $e');
      }
      print('[no await] try/catch finished without catching anything');
    },
    (error, stackTrace) {
      print('[no await] error reached the zone handler: $error');
      errorReported.complete();
    },
  );
  await errorReported.future;
  ```,
  caption: [`try`/`catch` навколо виклику з `await` і без нього],
) <uncaught>

Блок `try`/`catch` перехоплює лише винятки, що виникають під час його виконання. Без `await` виклик одразу повертає `Future`, і блок `try` завершується. Виняток виникає пізніше, в окремій задачі циклу подій, коли жоден `try` вже не активний, тому він потрапляє до обробника неспійманих помилок зони. Без `runZonedGuarded` така помилка завершила б програму. З `await` помилка передається в код, що очікує результат, і перехоплюється звичайним `catch`.

=== Генератор `async*`
Метод `watchAll` видає збережені сутності по одній з інтервалом 100 мс (@watch-all). На початку тіла генератор викликає колбек `log`, який у демонстрації виводить повідомлення в консоль. Колбек використано замість `print`, щоб бібліотека не писала в консоль сама, а лінивість можна було перевірити тестом. Потік створено, але слухати його почато лише через 200 мс; споживання виконано через `await for` (@lazy-demo):

```
Stream created, not listened to yet
Listening with await for
[log] watchAll: generator body started
- ALL MY FELLAS
- Bitrate
- I Feel Alive
Stream closed
```

#figure(
  ```dart
  Stream<T> watchAll() async* {
    log?.call('watchAll: generator body started');
    for (final item in _store.getAll()) {
      await Future<void>.delayed(watchInterval);
      yield item;
    }
  }
  ```,
  caption: [Генератор `watchAll`],
) <watch-all>

#figure(
  ```dart
  final stream = repository.watchAll();
  print('Stream created, not listened to yet');
  await Future<void>.delayed(_lazinessCheckDelay);
  print('Listening with await for');
  await for (final track in stream) {
    print('- ${track.trackName}');
  }
  print('Stream closed');
  ```,
  caption: [Споживання генератора через `await for`],
) <lazy-demo>

Повідомлення з тіла генератора з'явилося лише після початку прослуховування. Виклик функції `async*` лише створює об'єкт `Stream`, а тіло починає виконуватися під час першої підписки, тобто генератор лінивий.

=== Джерело подій `StreamController`
Зміни сховища описано запечатаною ієрархією `RepositoryEvent<T>` з підтипами `EntityAdded`, `EntityUpdated` та `EntityRemoved`. Метод `save` надсилає подію додавання або оновлення, `delete` -- подію видалення (див. @repository). Події доступні через потік `changes`, створений контролером одноразової підписки.

До підписки зроблено три зміни: додавання, оновлення та видалення треку. Потім на потік підписано слухача через `listen()`, зроблено четверту зміну, підписку скасовано та зроблено п'яту зміну (@events):

```
Three changes made before anyone listened
- received EntityAdded(id: "ALL MY FELLAS:ALL MY FELLAS")
- received EntityUpdated(id: "ALL MY FELLAS:ALL MY FELLAS")
- received EntityRemoved(id: "ALL MY FELLAS:ALL MY FELLAS")
- received EntityAdded(id: "Forgotten Arcade:Bitrate")
Subscription cancelled
The change made after cancel was not received
```

#figure(
  ```dart
  final repository = AsyncRepository<Track>(latency: Duration.zero);
  await repository.save(tracks[0]);
  await repository.save(tracks[0]);
  await repository.delete(tracks[0].id);
  print('Three changes made before anyone listened');

  final subscription = repository.changes.listen(
    (event) => print('- received $event'),
  );
  await repository.save(tracks[1]);
  await Future<void>.delayed(Duration.zero);

  await subscription.cancel();
  print('Subscription cancelled');
  await repository.save(tracks[2]);
  print('The change made after cancel was not received');
  ```,
  caption: [Події до підписки та явне скасування підписки],
) <events>

Три події, додані до підписки, не загубилися: контролер одноразової підписки буферизує події, доки на потік ніхто не підписався, і передає їх першому слухачеві. Ціною такого рішення є те, що події без слухача залишаються в пам'яті. Подію, зроблену після `cancel()`, слухач не отримав.

Кожна підписка в роботі має явну точку скасування: результат кожного `listen()` збережено у змінну `StreamSubscription` і скасовано через `cancel()`, широкомовний потік створено з `onCancel`, що скасовує підписку на вихідний потік, а `await for` і `take` скасовують підписку самі після завершення.

=== Помилки в потоці
Функція `parseTrackRows` перетворює потік рядків CSV на потік треків через `Stream.map(Track.fromCsv)`. Виняток `FormatException` для пошкодженого рядка стає подією помилки, після якої потік продовжує роботу. Перші 8 рядків вхідних даних, серед яких пошкоджено 5-й і 7-й, оброблено двома способами (@stream-errors):

```
[await for]
- ALL MY FELLAS
- Bitrate
- I Feel Alive
- Her Name Is Yubin Lady
loop stopped by error: Invalid duration milliseconds: "sechs-sieben"
[listen, cancelOnError: false]
- ALL MY FELLAS
- Bitrate
- I Feel Alive
- Her Name Is Yubin Lady
error: Invalid duration milliseconds: "sechs-sieben"
- It's Been a Long, Long Time
error: Invalid release date format: "00-1962-00"
- Upside Down & Inside Out
```

#figure(
  ```dart
  print('[await for]');
  try {
    await for (final track in parseTrackRows(Stream.fromIterable(rows))) {
      print('- ${track.trackName}');
    }
  } on FormatException catch (e) {
    print('loop stopped by error: ${e.message}');
  }

  print('[listen, cancelOnError: false]');
  final done = Completer<void>();
  final subscription = parseTrackRows(Stream.fromIterable(rows)).listen(
    (track) => print('- ${track.trackName}'),
    onError: (Object error) => print('error: ${_describeError(error)}'),
    onDone: done.complete,
    cancelOnError: false,
  );
  await done.future;
  await subscription.cancel();
  ```,
  caption: [Споживання потоку з помилками через `await for` та `listen`],
) <stream-errors>

Цикл `await for` кидає першу помилку потоку як виняток, виходить із циклу та скасовує підписку, тому решта рядків не обробляється. `listen` з `cancelOnError: false` передає кожну помилку в `onError` і продовжує отримувати дані до кінця потоку.

=== Потоки одноразової підписки та широкомовні
Друга підписка на потік `changes` завершилася помилкою, а на широкомовний потік підписано двох слухачів (@broadcast):

```
[single] second listen failed: Bad state: Stream has already been listened to.
[broadcast A] EntityAdded(id: "ALL MY FELLAS:ALL MY FELLAS")
[broadcast B] EntityAdded(id: "ALL MY FELLAS:ALL MY FELLAS")
```

#figure(
  ```dart
  final single = AsyncRepository<Track>(latency: Duration.zero);
  final first = single.changes.listen((_) {});
  try {
    final second = single.changes.listen((_) {});
    await second.cancel();
  } on StateError catch (e) {
    print('[single] second listen failed: $e');
  }
  await first.cancel();

  final shared = AsyncRepository<Track>(latency: Duration.zero);
  final broadcast = shared.changes.asBroadcastStream(
    onCancel: (subscription) => subscription.cancel(),
  );
  final listenerA = broadcast.listen((event) => print('[broadcast A] $event'));
  final listenerB = broadcast.listen((event) => print('[broadcast B] $event'));
  await shared.save(tracks[0]);
  await Future<void>.delayed(Duration.zero);
  await listenerA.cancel();
  await listenerB.cancel();
  ```,
  caption: [Дві підписки на потік одноразової підписки та широкомовний потік],
) <broadcast>

Потік одноразової підписки допускає лише одного слухача, тому повторний виклик `listen()` кидає `StateError`. Після перетворення через `asBroadcastStream` на потік підписано двох слухачів, і кожен отримав ту саму подію.

=== Конвеєр трансформації потоку
Функція `addedTrackSummaries` будує конвеєр над подіями сховища: залишає лише події додавання, бере з них треки, відкидає треки, коротші за заданий поріг, перетворює треки на рядки опису та бере перші `limit` елементів (@pipeline). Крок `cast` потрібен, бо `Stream` не має методу `whereType`; після фільтра за типом приведення завжди успішне.

#figure(
  ```dart
  Stream<String> addedTrackSummaries(
    Stream<RepositoryEvent<Track>> events, {
    required Duration minDuration,
    required int limit,
  }) {
    return events
        .where((event) => event is EntityAdded<Track>)
        .cast<EntityAdded<Track>>()
        .map((event) => event.entity)
        .where((track) => track.duration >= minDuration)
        .map((track) => '${track.trackName} (${track.formattedDuration})')
        .take(limit);
  }
  ```,
  caption: [Конвеєр трансформації подій],
) <pipeline>

У сховище збережено 11 треків, один трек оновлено й один видалено. Конвеєр із порогом 3 хв і лімітом 3 видав:

```
Changes made: 11 additions, 1 update, 1 removal; keeping additions of at least 3 min, first 3
- It's Been a Long, Long Time (3:25)
- Upside Down & Inside Out (3:07)
- The Writing's On the Wall (3:33)
```

Четвертий трек, довший за 3 хв, до результату не потрапив: `take` закрив потік після трьох елементів і скасував підписку на події.

=== Винесення обчислення в ізолят
Як важке синхронне обчислення обрано функцію `simulateListening`. Вона симулює 40 млн прослуховувань випадкових жанрів і підсумовує їх кількість і тривалість за жанрами. Це чисто обчислювальна робота без введення-виведення, а однаковий параметр `seed` дає однаковий результат, тому результати різних запусків можна порівняти. Обчислення виконано в головному ізоляті, в `Isolate.run` та розділеним між чотирма ізолятами (@isolate). Поки обчислення триває, періодичний таймер (кожні 100 мс) рахує свої спрацювання, що показує, чи вільний цикл подій головного ізоляту. Результати одного запуску наведено в @isolate-results[таблиці].

#figure(
  ```dart
  final inMain = await _measure(
    'Main isolate',
    () => simulateListening(_simulatedPlayCount),
  );
  final inIsolate = await _measure(
    'Isolate.run',
    () => Isolate.run(() => simulateListening(_simulatedPlayCount)),
  );
  // ...
  const playsPerIsolate = _simulatedPlayCount ~/ _parallelIsolateCount;
  final inParallel = await _measure(
    '$_parallelIsolateCount isolates in parallel',
    () async => mergeListening(
      await Future.wait([
        for (var seed = 0; seed < _parallelIsolateCount; seed++)
          Isolate.run(() => simulateListening(playsPerIsolate, seed: seed)),
      ]),
    ),
  );
  ```,
  caption: [Вимірювання обчислення в головному ізоляті та в ізолятах],
) <isolate>

#figure(
  table(
    columns: (1fr, auto, auto),
    align: (left, right, right),
    table.header([Спосіб виконання], [Час, мс], [Спрацювання таймера]),
    [Головний ізолят], [1205], [0],
    [`Isolate.run`], [1002], [10],
    [Чотири ізоляти паралельно], [345], [3],
  ),
  caption: [Час виконання симуляції 40 млн прослуховувань],
) <isolate-results>

`Isolate.run` не прискорює одне обчислення: час у головному ізоляті та в окремому приблизно однаковий, а результати збігаються. Час залежить від навантаження машини й відрізняється між запусками, а перший запуск у головному ізоляті зазвичай трохи повільніший, імовірно через JIT-компіляцію під час першого виклику. Виграш полягає в тому, що головний ізолят лишається вільним: таймер спрацював 10 разів замість 0. Пришвидшення дає лише поділ роботи між кількома ізолятами, які виконуються на різних ядрах процесора.

Також усередині `Isolate.run` змінено глобальну змінну (@global):

```
Main isolate sets the counter to 10
Inside Isolate.run the counter was 0 and became 1
Main isolate after Isolate.run: 10
```

#figure(
  ```dart
  _globalCounter = _mainIsolateCounterValue;
  print('Main isolate sets the counter to $_globalCounter');

  final inIsolate = await Isolate.run(() {
    final before = _globalCounter;
    _globalCounter++;
    return (before: before, after: _globalCounter);
  });
  print(
    'Inside Isolate.run the counter was ${inIsolate.before} '
    'and became ${inIsolate.after}',
  );
  print('Main isolate after Isolate.run: $_globalCounter');
  ```,
  caption: [Зміна глобальної змінної всередині `Isolate.run`],
) <global>

Ізоляти не мають спільної пам'яті @dart_language: кожен ізолят має власну копію глобальних змінних, ініціалізовану заново. Тому в ізоляті лічильник мав початкове значення 0, а не 10, а його зміна не вплинула на головний ізолят. Між ізолятами передаються лише дані замикання та результат.

=== Модульні тести
Написано 18 нових модульних тестів з використанням `group`, `setUp`, `expectLater` і матчерів `completion`, `throwsA`, `emitsInOrder`, `emitsError` та `emitsDone`:
- 6 тестів операцій сховища: збереження й завантаження, `null` для відсутньої сутності, помилка `EntityNotFoundException` у `loadOrThrow`, заміна сутності з тим самим ідентифікатором, порядок `loadAll` і результат `delete`;
- 8 тестів потоків: порядок подій `EntityAdded`, `EntityUpdated`, `EntityRemoved`, збереження подій до першого слухача, відсутність події для видалення неіснуючої сутності, відмова другому слухачеві, порядок і лінивість `watchAll`, помилка в середині потоку `parseTrackRows` та конвеєр `addedTrackSummaries`;
- 4 тести обчислення: однаковий результат для однакового `seed`, підрахунок усіх прослуховувань, однаковий результат в `Isolate.run` і злиття часткових результатів.

Тест на порядок подій потоку наведено в @order-test.

#figure(
  ```dart
  test('emits added, updated and removed events in order', () async {
    final events = expectLater(
      repository.changes,
      emitsInOrder([
        isA<EntityAdded<Track>>().having((e) => e.id, 'id', 'a'),
        isA<EntityAdded<Track>>().having((e) => e.id, 'id', 'b'),
        isA<EntityUpdated<Track>>().having((e) => e.id, 'id', 'a'),
        isA<EntityRemoved<Track>>().having((e) => e.id, 'id', 'b'),
        emitsDone,
      ]),
    );

    await repository.save(_track('a'));
    await repository.save(_track('b'));
    await repository.save(_track('a'));
    await repository.delete('b');
    await repository.close();
    await events;
  });
  ```,
  caption: [Тест порядку подій потоку змін],
) <order-test>

=== Оператор `!`, ключове слово `late`, тип `dynamic` і залежності
Оператор `!` і тип `dynamic` у коді не використовуються. Значення, які можуть бути `null`, обробляються перевірками й оператором `??`, а помилки в потоках і групах операцій мають явні типи (`Object`, `ParallelWaitError<List<Track?>, List<AsyncError?>>`).

Ключове слово `late` використано чотири рази, лише в тестах, для змінних, що присвоюються в `setUp`. Кожен тест має отримати нове сховище, тому ініціалізувати змінну в місці оголошення не можна, а тип з `?` вимагав би `!` або перевірки на `null` у кожному тесті. `setUp` гарантовано виконується перед кожним тестом, тому `LateInitializationError` виникнути не може.

Нових залежностей із `pub.dev` не додано: бібліотеки `dart:async`, `dart:isolate` і `dart:math` входять до SDK.

== Результати виконання
Перевірку проєкту виконано командами `dart analyze`, `dart format` і `dart test`. Аналізатор не знайшов зауважень, форматування не змінило жодного файлу, усі 39 тестів (21 тест лабораторної роботи 2 та 18 нових) пройдено:

```
> dart analyze
Analyzing lab...
No issues found!
```

```
> dart format .
Formatted 22 files (0 changed) in 0.04 seconds.
```

```
> dart test
00:00 +39: All tests passed!
```

== Висновки
У даній лабораторній роботі модель предметної області лабораторної роботи 2 доповнено асинхронним шаром доступу до даних, потоковою обробкою подій та винесенням важкого обчислення в окремий ізолят. Реалізовано асинхронне сховище `AsyncRepository`, операції якого повертають `Future`, а увімкнені лінти `unawaited_futures` і `discarded_futures` підсвічують виклики без `await`. Вимірювання показало, що три операції по 500 мс через `Future.wait` виконуються за 502 мс замість 1502 мс: асинхронність не прискорює обчислення, але усуває простій під час очікування. Порівняно обробку помилок групи операцій: `ParallelWaitError` на відміну від `Future.wait` зберігає результати успішних операцій. Показано, що `try`/`catch` не перехоплює помилку виклику без `await`.

Реалізовано лінивий генератор `async*`, джерело подій на основі контролера одноразової підписки, що буферизує події до появи слухача, та конвеєр трансформації потоку; кожна підписка має явну точку скасування. Винесення обчислення в `Isolate.run` не змінило його тривалості, але звільнило цикл подій головного ізоляту, а поділ роботи між чотирма ізолятами скоротив час приблизно втричі. Засвоєно модель виконання Dart і написання модульних тестів для асинхронного коду: 18 нових тестів разом із тестами лабораторної роботи 2 пройдено, `dart analyze` не дає зауважень.

#bib(path("bibl.yml"), style: "3008")
