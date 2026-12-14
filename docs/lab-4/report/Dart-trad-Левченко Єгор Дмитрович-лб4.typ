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

// Посилання на відеозапис і хронологія (додаток А).
#let video-link = "https://youtu.be/xAy-ZPsQy5Y"

#title-heading(w)
#v(-spacing)

== Мета роботи
Отримання навичок побудови застосунку канонічної структури: розподілу коду між бібліотеками, керування залежностями, роботи з файловою системою, серіалізації JSON, обміну даними за протоколом HTTP, модульного тестування, документування та розгортання, а також реалізації власного HTTP-сервісу засобами пакета `shelf`.

== Завдання
Перебудувати консольний каталог музичних треків, створений у лабораторних роботах 1--3, за домовленостями пакета Dart і доповнити його двома обов'язковими частинами:
- консольний застосунок, який приймає аргументи командного рядка, зберігає каталог у файлі JSON, читає великий файл CSV потоком і отримує додаткові дані від відкритого REST API з обробкою трьох рівнів мережевих відмов;
- HTTP-сервіс на базі `shelf` і `shelf_router`, який надає доступ до того самого каталогу через маршрути `GET /items`, `GET /items/<id>` і `POST /items` з відповідями 404 і 400 та проміжним обробником журналювання.

Обидві частини мають бути покриті модульними тестами з підміненою мережею, задокументовані та скомпільовані командою `dart compile exe`.

== Хід роботи
#v(-spacing)
=== Структура пакета
Весь вихідний код опубліковано на платформі GitHub @repo (гілка `lab-4`). Детальне обґрунтування рішень наведено у файлі `docs/lab-4/README.md` репозиторію. Код відповідає настановам Effective Dart @effective_dart.

До цієї роботи `bin/trad.dart` містив понад 600 рядків демонстрацій лабораторних робіт 2 і 3. Код із каталогу `bin/` неможливо імпортувати, а отже, неможливо протестувати, тому логіку перенесено в `lib/src/`, а демонстрації -- до `example/`. У `bin/` лишилися дві точки входу без власної логіки (@main). Друга, `bin/server.dart`, так само викликає лише `runServerCli`. Фасад `lib/trad.dart` (раніше `lib/core.dart`) містить тільки директиви `export`; його назва збігається з назвою пакета, тому імпорт має вигляд `package:trad/trad.dart`. Нові частини пакета наведено в @files[таблиці].

#figure(
  ```dart
  import 'dart:io';

  import 'package:trad/trad.dart';

  Future<void> main(List<String> arguments) async {
    exitCode = await runCli(arguments);
  }
  ```,
  caption: [Точка входу `bin/trad.dart`],
) <main>

#figure(
  table(
    columns: (auto, 1fr),
    align: left,
    table.header([Каталог або файл], [Призначення]),
    [`lib/src/cli/`], [`runCli`, команди `import`, `list`, `search`, коди завершення],
    [`lib/src/storage/`], [`JsonTrackStore` (файл `tracks.json`), потокове читання й імпорт CSV],
    [`lib/src/net/itunes_search.dart`], [Клієнт iTunes Search API],
    [`lib/src/server/`], [`TrackApi` (маршрути, `requestLogger`), запуск сервера],
    [`lib/src/json_fields.dart`], [Перевірене читання полів JSON],
    [`example/`], [Демонстрації лабораторних робіт 2 і 3, вимірювання пам'яті, `tracks.csv`],
  ),
  caption: [Нові частини пакета],
) <files>

Також виправлено обидва зауваження до лабораторної роботи 2: первинний конструктор `Track` зберігає незмінну копію списку `artists` (`List.unmodifiable`), а кеш `Track.cached` використовує ключем увесь трек, а не лише `id`. Обидва виправлення покрито тестами.

У лістингах звіту документаційні коментарі опущено, а пропущені фрагменти коду позначено коментарем `// ...`. Виведення програм наведено без змін; потік помилок у ньому об'єднано з потоком виводу.

=== Залежності
Залежності наведено в @deps[таблиці]. Усі прямі залежності опубліковано командою Dart.

#figure(
  table(
    columns: (auto, auto, 1fr),
    align: left,
    table.header([Пакет], [Розділ], [Призначення]),
    [`path` @pkg_path], [`dependencies`], [Побудова шляхів через `p.join`],
    [`args` @pkg_args], [`dependencies`], [Розбір команд і опцій, довідка `--help`],
    [`http` @pkg_http], [`dependencies`], [Запити до REST API через `http.Client`],
    [`shelf` @pkg_shelf], [`dependencies`], [HTTP-сервіс: `Request`, `Response`, `Middleware`],
    [`shelf_router` @pkg_shelf_router], [`dependencies`], [Маршрутизація з параметрами шляху],
    [`lints`], [`dev_dependencies`], [Правила `dart analyze`],
    [`test` @pkg_test], [`dev_dependencies`], [Модульні тести, `dart test`],
  ),
  caption: [Прямі залежності],
) <deps>

Пакет `test` належить до `dev_dependencies`, бо його імпортують лише файли з `test/`, а не код із `lib/` чи `bin/`: готовому застосунку він не потрібен. Pub ігнорує `dev_dependencies` пакетів, від яких залежать інші пакети, тож пакет, що залежатиме від `trad`, не отримає ні `test`, ні 33 пакети, які `test` тягне за собою.

Для нових пакетів альтернативою були засоби SDK. Замість `args` довелося б вручну писати довідку й перевірку опцій. `http.Client` на відміну від `HttpClient` з `dart:io` є інтерфейсом, тому тести підміняють його `MockClient`. Обробник `shelf` -- це функція `Request` → `Response`, тож тести викликають його без сокета. Пакет `shelf_router` позбавляє від ручного розбору шляху.

Файл `pubspec.lock` фіксує 52 пакети: 7 прямих і 45 транзитивних. Для виконання застосунку потрібні 17 пакетів: 5 прямих і 12 транзитивних; решта 33 транзитивні пакети потрібні лише для `test`. Дерево залежностей без `dev_dependencies`:

```
> dart pub deps --no-dev
Dart SDK 3.14.0
Flutter SDK 3.50.1
trad 0.4.0
├── args 2.7.0
├── http 1.7.0
│   ├── async 2.13.1
│   │   ├── collection...
│   │   └── meta...
│   ├── http_parser 4.1.3
│   │   ├── collection...
│   │   ├── source_span 1.10.2
│   │   │   ├── collection...
│   │   │   ├── path...
│   │   │   └── term_glyph 1.2.2
│   │   ├── string_scanner 1.4.1
│   │   │   └── source_span...
│   │   └── typed_data 1.4.0
│   │       └── collection...
│   ├── meta 1.19.0
│   └── web 1.1.2
├── path 1.9.1
├── shelf 1.4.3
│   ├── async...
│   ├── collection 1.19.1
│   ├── http_parser...
│   ├── path...
│   ├── stack_trace 1.12.2
│   │   └── path...
│   └── stream_channel 2.1.4
│       └── async...
└── shelf_router 1.1.5
    ├── http_methods 1.1.1
    ├── meta...
    └── shelf...
```

=== Перевірка `dart pub outdated`
Перевірку виконано двічі. 03.12.2026, одразу після додавання залежностей, застарілими були лише дев'ять транзитивних пакетів; їх оновлено командою `dart pub upgrade`. Повторна перевірка 12.12.2026 показала дві застарілі прямі залежності:

```
> dart pub outdated
Showing outdated packages.
[*] indicates versions that are not the latest available.

Package Name            Current  Upgradable  Resolvable  Latest  

direct dependencies:   
http                    *1.6.0   1.7.0       1.7.0       1.7.0   

dev_dependencies:      
test                    *1.33.0  1.34.0      1.34.0      1.34.0  

transitive dependencies:
http_parser             *4.1.2   4.1.3       4.1.3       4.1.3   

transitive dev_dependencies:
shelf_packages_handler  *3.0.2   3.0.3       3.0.3       3.0.3   
shelf_static            *1.2.0   1.2.1       1.2.1       1.2.1   
test_api                *0.7.15  0.7.16      0.7.16      0.7.16  
test_core               *0.6.21  0.6.22      0.6.22      0.6.22  

7 upgradable dependencies are locked (in pubspec.lock) to older versions.
To update these dependencies, use `dart pub upgrade`.
```

Для кожного пакета колонка «Upgradable» збігається з «Latest», тобто нова версія вкладається в обмеження `pubspec.yaml`. Рішення ухвалено за записами `CHANGELOG.md` кожного пакета:
- `http` 1.6.0 → 1.7.0: оновлено, бо зміни стосуються `RetryClient`, `AbortableRequest` і регістру заголовків, а проєкт надсилає лише звичайні запити GET і POST без `RetryClient` і `AbortableRequest`;
- `http_parser` 4.1.2 → 4.1.3: оновлено, бо єдина несумісна зміна стосується двозначних років у датах RFC 850, яких проєкт не розбирає;
- `test` 1.33.0 → 1.34.0 разом із `test_api` і `test_core`: оновлено, мінорна версія, наявні тести не змінювалися;
- `shelf_static` і `shelf_packages_handler`: оновлено, виправні версії.

Після `dart pub upgrade` усі тести проходять, а перевірка 14.12.2026 не знаходить застарілих пакетів:

```
> dart pub outdated
Showing outdated packages.
[*] indicates versions that are not the latest available.

Found no outdated packages
```

=== Серіалізація JSON
`Track` отримав метод `toJson` і конструктор `Track.fromJson`, написані вручну. Дата записується рядком ISO 8601, тривалість -- цілим числом мілісекунд, жанр -- назвою значення переліку. `jsonDecode` повертає `dynamic`, тому його результат одразу присвоюється змінній типу `Object?`, а кожне поле перетворюється до свого типу явно (@from-json).

#figure(
  ```dart
  factory Track.fromJson(Map<String, Object?> json) {
    final id = readJsonField<String>(json, 'id');
    final trackName = readJsonField<String>(json, 'trackName');
    final albumName = readJsonField<String>(json, 'albumName');
    final artists = readJsonStringList(json, 'artists');
    // ...
    final durationMs = readJsonField<int>(json, 'durationMs');
    // ...
  }

  T readJsonField<T>(Map<String, Object?> json, String key) {
    final value = json[key];
    if (value is T) {
      return value;
    }
    throw _fieldError(json, key, 'of type $T');
  }
  ```,
  caption: [Фрагмент `Track.fromJson` і функція `readJsonField`],
) <from-json>

Приведення `as` не використано свідомо. На некоректних даних воно кидає `TypeError`, підтип `Error`, а Effective Dart забороняє перехоплювати `Error` @effective_dart: він означає помилку в коді програми. Зіпсований файл чи некоректне тіло запиту -- це погані вхідні дані, тому `readJsonField` повідомляє про них винятком `FormatException` з назвою поля, наприклад `Field "albumName" is missing`. Той самий виняток кидає `jsonDecode` для синтаксично некоректного тексту, тож обидва випадки обробляє одне `on FormatException`.

=== Сховище у файлі JSON і читання великого файлу
`JsonTrackStore` зберігає каталог у файлі `tracks.json`. Шлях будується як `p.join(directory, trackStoreFileName)`, тож роздільник відповідає операційній системі. Відсутній файл означає порожній каталог, а помилка формату містить шлях і номер запису.

Файл CSV читається потоком (@csv). `openRead()` читає файл частинами по 64 КіБ, `utf8.decoder` правильно збирає символ, байти якого потрапили у дві сусідні частини, а `LineSplitter` ріже текст на рядки. Рядок, який не вдалося розібрати або перевірити, не зупиняє імпорт: він потрапляє до відхилених разом із номером і причиною.

#figure(
  ```dart
  Stream<String> readTextLines(String path) =>
      File(path)
          .openRead()
          .transform(utf8.decoder)
          .transform(const LineSplitter());
  ```,
  caption: [Функція `readTextLines`],
) <csv>

Програма `example/large_file_demo.dart`, скомпільована командою `dart compile exe`, генерує файл на 1 000 000 рядків і читає його двома способами, виводячи пікове споживання пам'яті процесу (запуск 06.12.2026):

```
> build/large_file_demo
Peak memory at start: 7.4 MiB
Generated 1000000 lines, 73.2 MiB
Peak memory before reading: 39.2 MiB
openRead pipeline: 800000 tracks parsed in 7970 ms, peak memory 39.2 MiB
readAsLines: 800000 tracks parsed in 7419 ms, peak memory 399.7 MiB
```

Читання частинами не підняло пік вище рівня, досягнутого під час генерації файлу, а читання цілком через `readAsLines` підняло його до 399,7 МіБ, що в 5,5 раза більше за розмір файлу. Час обох способів близький.

=== Консольний застосунок
Аргументи розбирає `CommandRunner` з пакета `args`. Застосунок має три команди (`import`, `list`, `search`), глобальні опції `--data`, `--verbose`, `--help` і опції команд `--artist`, `--limit`, `--save`. Довідку пакет будує з описів опцій:

```
> dart run bin/trad.dart --help
Keeps a catalog of music tracks in a JSON file.

Usage: trad <command> [arguments]

Global options:
-h, --help                Print this usage information.
-d, --data=<directory>    The directory that holds the catalog file, tracks.json.
                          (defaults to "data")
-v, --verbose             Print diagnostic messages to standard error.

Available commands:
  import   Import tracks from a CSV file, replacing tracks with the same id.
  list     List the tracks in the catalog.
  search   Search for songs in the iTunes catalog.

Run "trad help <command>" for more information about a command.
```

Функція `runCli` пише результати в `stdout`, а помилки й діагностику -- у `stderr`, і повертає код завершення, який `main` присвоює `exitCode` (@main). Помилки виводяться повідомленням без трасування стека, а коди взято з BSD `sysexits.h` (@exit-codes).

#figure(
  table(
    columns: (auto, auto, 1fr),
    align: (right, left, left),
    table.header([Код], [Константа], [Причина]),
    [0], [`exitSuccess`], [Успіх, зокрема `--help`],
    [64], [`exitUsage`], [`UsageException`: невідома команда, некоректна опція],
    [65], [`exitDataError`], [`FormatException`: зіпсований файл чи відповідь],
    [69], [`exitUnavailable`], [Зовнішній сервіс недоступний або відповів кодом помилки],
    [74], [`exitIoError`], [`FileSystemException`: файл неможливо прочитати чи записати],
    [141], [`exitBrokenPipe`], [Читач виводу завершився раніше, як у `trad list | head -1`],
  ),
  caption: [Коди завершення],
) <exit-codes>

Приклад роботи (14.12.2026):

```
> dart run bin/trad.dart -d build/report-cli -v import example/tracks.csv
Loaded 0 tracks from build/report-cli/tracks.json
Line 5 rejected: Invalid duration milliseconds: "sechs-sieben"
Line 7 rejected: Invalid release date format: "00-1962-00"
Line 10 rejected: Album title cannot be empty or contain only whitespace.
Line 11 rejected: Expected 5 CSV columns but found 4
Added 11, updated 0, rejected 4 lines. The catalog in build/report-cli/tracks.json has 11 tracks.
> echo $?
0
> dart run bin/trad.dart -d build/report-cli list --artist frizk
ALL MY FELLAS — Frizk (ALL MY FELLAS, 2023) 2:21
Bitrate — Frizk (Forgotten Arcade, 2023) 1:28
I Feel Alive — Frizk (Forgotten Arcade, 2023) 2:36
> echo $?
0
...
> dart run bin/trad.dart -d build/report-cli import missing.csv
Error: Cannot open file: missing.csv (No such file or directory)
> echo $?
74
```

=== Зовнішній REST API
Додаткові дані надходять з iTunes Search API (`https://itunes.apple.com/search`). Він не потребує ключа, тож секретів у репозиторії немає. Поля пісні iTunes перетворюються на `Track` тією самою функцією `readJsonField`. API оголошує тіло як `text/javascript`, тому клієнт не покладається на заголовок і декодує байти як UTF-8 явно (@search).

#figure(
  ```dart
  Future<List<Track>> searchSongs(String term, {int limit = 10}) async {
    // ...
    final response = await client.get(uri).timeout(timeout);
    if (response.statusCode < 200 || response.statusCode > 299) {
      throw HttpStatusException(
        uri,
        response.statusCode,
        response.reasonPhrase,
      );
    }
    // The API declares its JSON as `text/javascript`, so the body is
    // decoded as UTF-8 explicitly instead of trusting the content type.
    try {
      return parseItunesSongs(utf8.decode(response.bodyBytes));
    } on FormatException catch (e) {
      throw FormatException('iTunes sent an invalid response: ${e.message}');
    }
  }
  ```,
  caption: [Метод `ItunesSearch.searchSongs`],
) <search>

`ItunesSearch` отримує `http.Client` ззовні, тож тести підставляють `MockClient`. Клієнт створює команда `search` і закриває його в блоці `finally`, тобто й тоді, коли запит завершився помилкою (@finally).

#figure(
  ```dart
  final client = createHttpClient();
  try {
    log('Searching iTunes for "$term"');
    final stopwatch = Stopwatch()..start();
    songs = await ItunesSearch(client).searchSongs(term, limit: limit);
    log(
      'Received ${songs.length} songs in ${stopwatch.elapsedMilliseconds} ms',
    );
  } finally {
    client.close();
  }
  ```,
  caption: [Закриття клієнта в команді `search`],
) <finally>

Успішне завершення `await client.get(...)` не означає успішного запиту, тому код статусу перевіряється явно. Три рівні відмов і поведінку програми наведено в @failures[таблиці].

#figure(
  table(
    columns: (auto, 1fr, 1fr, auto),
    align: left,
    table.header([Рівень], [Типовий виняток], [Поведінка програми], [Код]),
    [Немає з'єднання], [`ClientException` (він же `SocketException`), `TimeoutException`], [`Error: cannot reach itunes.apple.com: ...` з причиною від ОС], [69],
    [Код відповіді не 2xx], [`HttpStatusException` (власний)], [`Error: itunes.apple.com answered with status 503`], [69],
    [Некоректне тіло], [`FormatException`], [`Error: iTunes sent an invalid response: ...`], [65],
  ),
  caption: [Рівні мережевих відмов],
) <failures>

Приклад роботи (14.12.2026). Останню команду запущено без мережі: `unshare -rn` створює процес у порожньому мережевому просторі імен.

```
> dart run bin/trad.dart -d build/report-cli search --limit 3 ok go
Here It Goes Again — OK Go (Oh No, 2005) 2:59
Get Over It — Ok Go (OK Go, 2002) 3:16
Upside Down & Inside Out — OK Go (Hungry Ghosts, 2014) 3:07
> echo $?
0
> unshare -rn build/trad -d build/report-cli search ok go
Error: cannot reach itunes.apple.com: Connection failed (Cannot assign requested address)
> echo $?
69
```

=== HTTP-сервіс
Сервіс надає доступ до того самого файлу `tracks.json`, з яким працює консольний застосунок. Обробники лежать у `lib/src/server/track_api.dart` (клас `TrackApi`), а `bin/server.dart` лише запускає сервер. Маршрути наведено в @routes[таблиці].

#figure(
  table(
    columns: (auto, 1fr),
    align: left,
    table.header([Маршрут], [Відповіді]),
    [`GET /`], [200 -- перелік маршрутів],
    [`GET /items`], [200 -- масив треків, фільтри `artist`, `genre`, `limit`; 400 -- некоректний фільтр],
    [`GET /items/<id>`], [200 -- трек; 404 -- треку немає],
    [`POST /items`], [201 -- трек додано, заголовок `location`; 400 -- некоректне тіло; 409 -- id зайнятий],
    [інший], [404],
  ),
  caption: [Маршрути сервісу],
) <routes>

Тіло `POST /items` перетворюється тим самим `Track.fromJson`, тому і синтаксична помилка JSON, і неправильна структура дають `FormatException`, який обробник перетворює на відповідь 400 (@api). Усі відповіді, зокрема помилки, створює одна функція: вона кодує тіло в UTF-8 і ставить заголовок `content-type: application/json; charset=utf-8`. Доданий трек одразу зберігається у файл, причому кожне збереження чекає на завершення попереднього, щоб одночасні запити не перекривали записи.

#figure(
  ```dart
  Router get router => Router(notFoundHandler: _routeNotFound)
    ..get('/', _listRoutes)
    ..get('/items', _listTracks)
    ..get('/items/<id>', _getTrack)
    ..post('/items', _addTrack);

  Handler handler({required void Function(String message) log}) =>
      const Pipeline()
          .addMiddleware(requestLogger(log))
          .addHandler(router.call);

  // ...
  Future<Response> _addTrack(Request request) async {
    final Track track;
    try {
      final Object? body = jsonDecode(await request.readAsString(utf8));
      // ...
      track = Track.fromJson(body);
    } on FormatException catch (e) {
      final position = switch (e.offset) {
        final offset? => ' at character ${offset + 1}',
        null => '',
      };
      return _error(400, 'Invalid track: ${e.message}$position');
    }
    // ...
  }
  ```,
  caption: [Фрагмент класу `TrackApi`],
) <api>

Проміжний обробник журналювання `requestLogger` написано власноруч (@logger), а не взято `logRequests` з `shelf`: він пише в передану функцію, тож тест перевіряє рядки журналу.

#figure(
  ```dart
  Middleware requestLogger(void Function(String message) log) =>
      (innerHandler) => (request) async {
        final stopwatch = Stopwatch()..start();
        final target = '${request.method} /${request.url}';
        try {
          final response = await innerHandler(request);
          log(
            '$target -> ${response.statusCode} '
            '(${stopwatch.elapsedMilliseconds} ms)',
          );
          return response;
        } on Object {
          log('$target -> failed (${stopwatch.elapsedMilliseconds} ms)');
          rethrow;
        }
      };
  ```,
  caption: [Middleware `requestLogger`],
) <logger>

Приклади запитів і відповідей для всіх маршрутів (14.12.2026). Каталог заповнено командою `import example/tracks.csv`, сервер запущено командою `dart run bin/server.dart -d build/report-data-2 -p 8095`. Перший запит показано із заголовками; заголовки `x-powered-by`, `x-frame-options`, `x-xss-protection` і `x-content-type-options` додає сам `shelf`. Для решти запитів після тіла виведено код відповіді (`-w ' %{http_code}'`):

```
> curl -s -i 'localhost:8095/items?artist=frizk&limit=2'
HTTP/1.1 200 OK
x-powered-by: Dart with package:shelf
date: Mon, 14 Dec 2026 11:51:42 GMT
content-length: 382
x-frame-options: SAMEORIGIN
content-type: application/json; charset=utf-8
x-xss-protection: 1; mode=block
x-content-type-options: nosniff

[{"id":"ALL MY FELLAS:ALL MY FELLAS","trackName":"ALL MY FELLAS","albumName":"ALL MY FELLAS","artists":["Frizk"],"releaseDate":"2023-09-19T00:00:00.000","durationMs":141334,"genre":"soundtrack"},{"id":"Forgotten Arcade:Bitrate","trackName":"Bitrate","albumName":"Forgotten Arcade","artists":["Frizk"],"releaseDate":"2023-10-27T00:00:00.000","durationMs":88285,"genre":"soundtrack"}]
> curl -s -w ' %{http_code}\n' localhost:8095/
{"routes":["GET /","GET /items?artist=<name>&genre=<genre>&limit=<count>","GET /items/<id>","POST /items"]} 200

> curl -s -w ' %{http_code}\n' 'localhost:8095/items/Forgotten%20Arcade:Bitrate'
{"id":"Forgotten Arcade:Bitrate","trackName":"Bitrate","albumName":"Forgotten Arcade","artists":["Frizk"],"releaseDate":"2023-10-27T00:00:00.000","durationMs":88285,"genre":"soundtrack"} 200

> curl -s -w ' %{http_code}\n' localhost:8095/items/missing
{"error":"No track with id \"missing\""} 404

> curl -s -w ' %{http_code}\n' 'localhost:8095/items?limit=zero'
{"error":"Query parameter \"limit\" must be a positive integer, found \"zero\""} 400

> curl -s -w ' %{http_code}\n' 'localhost:8095/items?genre=jazz'
{"error":"Unknown genre \"jazz\""} 400

> curl -s -w ' %{http_code} %header{location}\n' -X POST localhost:8095/items --data '{"id":"okgo:1","trackName":"Here It Goes Again","albumName":"Oh No","artists":["OK Go"],"releaseDate":"2005-08-29","durationMs":179000,"genre":"rock"}'
{"id":"okgo:1","trackName":"Here It Goes Again","albumName":"Oh No","artists":["OK Go"],"releaseDate":"2005-08-29T00:00:00.000","durationMs":179000,"genre":"rock"} 201 /items/okgo%3A1

> curl -s -w ' %{http_code}\n' -X POST localhost:8095/items --data '{"id":"okgo:1","trackName":"Here It Goes Again","albumName":"Oh No","artists":["OK Go"],"releaseDate":"2005-08-29","durationMs":179000,"genre":"rock"}'
{"error":"A track with id \"okgo:1\" already exists"} 409

> curl -s -w ' %{http_code}\n' -X POST localhost:8095/items --data '{"id":"x","trackName":"T"}'
{"error":"Invalid track: Field \"albumName\" is missing"} 400

> curl -s -w ' %{http_code}\n' -X POST localhost:8095/items --data '{"id": '
{"error":"Invalid track: Unexpected end of input at character 8"} 400

> curl -s -w ' %{http_code}\n' localhost:8095/nothing
{"error":"No route for GET /nothing"} 404
```

Журнал сервера за той самий час. Перший рядок журналу -- запит скрипта, який чекав, поки сервер почне відповідати:

```
Serving 11 tracks from build/report-data-2/tracks.json at http://127.0.0.1:8095
GET /items/__probe__ -> 404 (9 ms)
GET /items?artist=frizk&limit=2 -> 200 (2 ms)
GET / -> 200 (0 ms)
GET /items/Forgotten%20Arcade:Bitrate -> 200 (0 ms)
GET /items/missing -> 404 (0 ms)
GET /items?limit=zero -> 400 (1 ms)
GET /items?genre=jazz -> 400 (0 ms)
POST /items -> 201 (11 ms)
POST /items -> 409 (0 ms)
POST /items -> 400 (0 ms)
POST /items -> 400 (0 ms)
GET /nothing -> 404 (0 ms)
```

=== Модульні тести
Написано 59 нових тестів; разом із тестами лабораторних робіт 2 і 3 їх 98. Серіалізацію покриває `track_json_test.dart`, сховище -- `json_track_store_test.dart` і `csv_import_test.dart`, розбір аргументів -- `cli_test.dart`, клієнт iTunes -- `itunes_search_test.dart`, обробники сервісу -- `track_api_test.dart`. Обробники тести викликають напряму об'єктами `Request`, без мережі, а один тест запускає справжній сервер на порту 0. Мережу замінює `MockClient` з `package:http/testing.dart`: жоден тест не надсилає справжнього запиту. Тест відмови з'єднання наведено в @mock-test.

#figure(
  ```dart
  test('reports a connection failure and closes the client', () async {
    final client = _SpyClient(
      MockClient(
        (request) async =>
            throw http.ClientException('Connection failed', request.url),
      ),
    );

    final run = await _run(['search', 'frizk'], client: client);

    expect(run.exitCode, exitUnavailable);
    expect(
      run.err,
      'Error: cannot reach itunes.apple.com: Connection failed\n',
    );
    expect(client.closed, isTrue);
  });
  ```,
  caption: [Тест відмови з'єднання з підміненою мережею],
) <mock-test>

=== Компіляція та час запуску
Застосунок скомпільовано командою `dart compile exe bin/trad.dart -o build/trad`. Час запуску виміряно 12.12.2026: кожну команду виконано 21 раз, перший запуск відкинуто як розігрів (Intel Core i7-1185G7, Linux, Dart SDK 3.14.0). Медіани наведено в @timing[таблиці].

#figure(
  table(
    columns: (1fr, auto, auto),
    align: (left, right, right),
    table.header([Аргументи], [`dart run`, мс], [`build/trad`, мс]),
    [`--help`], [1401,9], [3,5],
    [`list -d build/timing-data`], [1425,7], [3,6],
  ),
  caption: [Медіана часу запуску],
) <timing>

Скомпільований застосунок запускається приблизно за 3,5 мс проти 1,4 с у `dart run`. Заздалегідь скомпільоване ядро (`dart compile kernel`) запускається за 97,4 мс, тож близько 1,3 с `dart run` витрачає до запуску `main`, імовірно на компіляцію джерел.

=== Оператор `!`, ключове слово `late` і тип `dynamic`
Оператор `!` не використовується. Тип `dynamic` не використовується: результат `jsonDecode` одразу присвоюється змінній типу `Object?`. Ключове слово `late` додано тричі в `test/track_api_test.dart` для змінних, які заново створює `setUp` перед кожним тестом, -- той самий шаблон, що й у лабораторній роботі 3.

== Результати виконання
Перевірку проєкту виконано 14.12.2026. Аналізатор не знайшов зауважень, форматування не змінило жодного файлу, усі 98 тестів пройдено, а `dart doc --dry-run` не знайшов помилок у документаційних коментарях публічного API:

```
> dart analyze
Analyzing lab...
No issues found!
> dart format .
Formatted 45 files (0 changed) in 0.07 seconds.
> dart test
00:00 +98: All tests passed!
> dart doc --dry-run
Found 0 warnings and 0 errors.
```

Пункти контрольного списку готовності виконано: `README.md` пояснює, що це за застосунок і як його запустити, `CHANGELOG.md` описує версії 0.1.0--0.4.0, а `.gitignore` містить `.dart_tool/` і `build/`. Відеозапис роботи наведено в додатку А.

== Висновки
У даній лабораторній роботі консольний каталог музичних треків перебудовано за домовленостями пакета Dart: логіку винесено в `lib/src/`, публічний API відкриває фасад `lib/trad.dart`, а в `bin/` лишилися дві точки входу. Залежності обґрунтовано й перевірено командами `dart pub deps` і `dart pub outdated`; застарілі версії оновлено після аналізу їхніх змін.

Консольний застосунок розбирає три команди й шість опцій пакетом `args`, зберігає каталог у файлі JSON за шляхом, побудованим через `p.join`, і читає CSV потоком: на файлі з мільйона рядків пік пам'яті лишився на рівні 39,2 МіБ проти 399,7 МіБ під час читання цілком. Серіалізацію написано вручну з явним перетворенням типів, а погані вхідні дані повідомляються винятком `FormatException`. Запит до iTunes Search API розрізняє три рівні відмов, а помилки виводяться в `stderr` з окремими кодами завершення.

HTTP-сервіс на `shelf` і `shelf_router` працює з тим самим каталогом, повертає JSON у кодуванні UTF-8, відповідає 404 і 400 на помилкові запити та журналює кожен запит власним middleware. 98 модульних тестів із підміненою мережею проходять, `dart analyze` не дає зауважень, а скомпільований застосунок запускається приблизно в 400 разів швидше, ніж через `dart run`.

#bib(path("bibl.yml"), style: "3008")

#show: style.appendices

= Відеозапис
Відеозапис роботи консольного застосунку та HTTP-сервісу з поясненням ключових фрагментів коду: #link(video-link).

Хронологія відеозапису:
- 00:00 -- вступ;
- 00:23 -- консольна програма;
- 01:27 -- HTTP-сервіс;
- 02:24 -- структура проєкту;
- 03:01 -- читання даних;
- 04:20 -- відмови мережі;
- 05:03 -- обробники сервісу;
- 05:55 -- підсумок.
