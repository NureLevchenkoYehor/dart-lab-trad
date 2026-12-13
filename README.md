# Trad

Trad — каталог музичних треків. Каталог зберігається у файлі `tracks.json`, і з ним 
працюють дві програми: консольний застосунок `trad` (перегляд каталогу, імпорт із 
CSV, пошук в iTunes Search API) і HTTP-сервіс із маршрутами `/items`. Нижче 
наведено розділи всіх лабораторних робіт, від останньої до першої; зміни версій 
описує `CHANGELOG.md`.

## Запуск

Потрібен Dart SDK 3.13.3 або новіший (`environment.sdk` у `pubspec.yaml`).

```sh
dart pub get
dart run bin/trad.dart import example/tracks.csv     # імпорт CSV у data/tracks.json
dart run bin/trad.dart list --artist frizk --limit 5
dart run bin/trad.dart search --limit 3 frizk         # потрібен доступ до мережі
dart run bin/server.dart --port 8080                  # HTTP-сервіс над тим самим каталогом
dart test
```

Каталог за замовчуванням лежить у `data/` (git його ігнорує); інший каталог задає 
опція `--data`. Довідку виводять `dart run bin/trad.dart --help`, 
`dart run bin/trad.dart help <команда>` і `dart run bin/server.dart --help`. 
Демонстрації попередніх робіт запускаються командами 
`dart run example/lab2_demo.dart`, `dart run example/lab3_demo.dart` і 
`dart run example/large_file_demo.dart`. Скомпільований застосунок створює 
`dart compile exe bin/trad.dart -o build/trad`; він запускається як `build/trad` з 
тими самими аргументами.

## Лабораторна робота №4. Модульний застосунок: файли, мережа, тестування, HTTP-сервіс

### Структура пакета

Проєкт перебудовано за домовленостями пакета Dart. До цієї роботи `bin/trad.dart` 
містив понад 600 рядків: демонстрації ЛБ2 і ЛБ3 разом зі зразковими даними. Код із 
`bin/` неможливо імпортувати, а отже, неможливо й протестувати. Тепер:

- фасад `lib/trad.dart` (раніше `lib/core.dart`) містить лише директиви `export`. 
  Його назва збігається з назвою пакета, тому імпорт має вигляд 
  `import 'package:trad/trad.dart';`;
- функції звітів, які раніше були оголошені безпосередньо у фасаді, перенесено до 
  `lib/src/catalog_reports.dart`;
- зразкові рядки CSV перенесено до `lib/src/sample_data.dart`. Функція 
  `validSampleTracks` повертає з них треки, які розібрано та перевірено без помилок;
- демонстрації перенесено до `example/`. Вони користуються лише публічним API 
  пакета;
- `bin/trad.dart` лишився точкою входу без власної логіки.

```txt
trad/
├── bin/
│   ├── server.dart                    # Точка входу сервісу: лише exitCode = await runServerCli(...)
│   └── trad.dart                      # Точка входу: лише exitCode = await runCli(...)
├── example/
│   ├── lab2_demo.dart                 # Демонстрації ЛБ2 (розділи 1–11)
│   ├── lab3_demo.dart                 # Демонстрації ЛБ3 (розділи 12–22)
│   ├── large_file_demo.dart           # Пам'ять: openRead проти readAsLines
│   └── tracks.csv                     # Зразковий CSV для команди import
├── lib/
│   ├── trad.dart                      # Публічний фасад: лише директиви export
│   └── src/
│       ├── catalog_reports.dart       # Метрики каталогу, категорії, звіт виконавця
│       ├── cli/
│       │   ├── cli.dart               # runCli
│       │   ├── commands.dart          # CommandRunner, команди list, import, search
│       │   ├── exit_codes.dart        # Коди завершення
│       │   └── output_guard.dart      # OutputGuard: помилки запису у вивід
│       ├── json_fields.dart           # Перевірене читання полів JSON
│       ├── sample_data.dart           # Зразкові рядки CSV, validSampleTracks
│       ├── models/
│       │   └── track.dart             # Додано toJson і fromJson
│       ├── net/
│       │   └── itunes_search.dart     # ItunesSearch: запити до iTunes Search API
│       ├── server/
│       │   ├── serve.dart             # serveTrackApi, runServerCli
│       │   └── track_api.dart         # TrackApi: маршрути, requestLogger
│       └── storage/
│           ├── csv_import.dart        # readTextLines, importTrackCsv
│           └── json_track_store.dart  # JsonTrackStore: файл tracks.json
└── test/
    ├── cli_test.dart                  # Команди, потоки виводу, коди завершення
    ├── csv_import_test.dart           # Читання рядків, імпорт CSV
    ├── fixtures/
    │   └── itunes_search_frizk.json   # Справжня відповідь iTunes для тестів
    ├── itunes_search_test.dart        # Клієнт iTunes з підміненою мережею
    ├── json_track_store_test.dart     # Збереження та завантаження
    ├── support/
    │   └── failing_output.dart        # Підмінений вивід, запис у який не вдається
    ├── track_api_test.dart            # Обробники HTTP-сервісу, сервер на порту 0
    └── track_json_test.dart           # toJson і fromJson
```

Перенесення не змінило поведінки: вивід `dart run example/lab2_demo.dart` 
збігається з першими 99 рядками виводу попереднього `bin/trad.dart`, а вивід 
`dart run example/lab3_demo.dart` — з рештою рядків, за винятком виміряного часу.

### Виправлення зауважень до ЛБ2

- Первинний конструктор `Track` більше не зберігає переданий список `artists` як є. 
  Поле оголошено в тілі класу з ініціалізатором 
  `final List<String> artists = List.unmodifiable(artists);`, який читає параметр 
  первинного конструктора. Тепер трек має власну незмінну копію: зміна вихідного 
  списку його не зачіпає, а спроба змінити `track.artists` кидає 
  `UnsupportedError`. Виклики `List.unmodifiable` в інших конструкторах стали 
  зайвими й прибрані.
- Кеш `Track.cached` раніше використовував ключем лише `id`, тому виклик із тим 
  самим `id`, але іншими полями повертав застарілий трек. Тепер ключем є сам трек 
  (`Map<Track, Track>`), тож пошук порівнює всі поля через `==` і `hashCode`.

Обидва виправлення покриті тестами в `test/trad_test.dart`; на попередній версії 
`track.dart` ці тести не проходять.

### Залежності

Усі прямі залежності опубліковано командою Dart: видавець `dart.dev` (`args`, 
`http`, `path`, `lints`, `test`) або `tools.dart.dev` (`shelf`, `shelf_router`).

| Пакет          | Розділ             | Призначення                                                              |
| :------------- | :----------------- | :----------------------------------------------------------------------- |
| `path`         | `dependencies`     | Побудова шляхів через `p.join` замість склеювання рядків із роздільником |
| `args`         | `dependencies`     | Розбір аргументів командного рядка: команди, опції, довідка `--help`     |
| `http`         | `dependencies`     | Запити до зовнішнього REST API через `http.Client`                       |
| `shelf`        | `dependencies`     | Власний HTTP-сервіс: `Request`, `Response`, `Middleware`, `Pipeline`     |
| `shelf_router` | `dependencies`     | Маршрутизація за методом і шляхом із параметрами (`/items/<id>`)         |
| `lints`        | `dev_dependencies` | Набір правил `package:lints/recommended.yaml` для `dart analyze`         |
| `test`         | `dev_dependencies` | Модульні тести та команда `dart test`                                    |

`path` був оголошений у `pubspec.yaml` з першого коміту (ЛБ1), але до ЛБ4 жоден 
файл його не імпортував, тож твердження про його використання в розділі ЛБ1 було 
хибним. Уперше його імпортує `lib/src/storage/json_track_store.dart` (коміт 
`c639c2a`): шлях до файлу каталогу будується через `p.join`. Також його 
використовують тести та `example/large_file_demo.dart`.

`test` належить до `dev_dependencies`, бо потрібен лише під час розробки: його 
імпортують файли з `test/`, але не код із `lib/` чи `bin/`. Готовому застосунку він 
не потрібен. Pub ігнорує `dev_dependencies` пакетів, від яких залежать інші пакети, 
тому пакет, що залежатиме від `trad`, не отримає ні `test`, ні 33 пакети, які 
`test` тягне за собою. Те саме стосується `lints`: правила аналізу потрібні лише 
розробникам.

Пакети `path`, `args`, `http`, `test`, `shelf` і `shelf_router` названо в порядку 
виконання роботи (кроки 3 і 13), тож вибір пакета не був вільним. `path`, `lints` і 
`test` обґрунтовано в розділі ЛБ1. Для нових пакетів альтернативою були засоби SDK:

- `args` замість ручного розбору `List<String> arguments`. Вручну довелося б писати 
  довідку, перевірку невідомих опцій, значення за замовчуванням і підкоманди. 
  `CommandRunner` дає все це, а будь-яку помилку використання повідомляє одним 
  винятком `UsageException`, тож код завершення 64 встановлюється в одному місці.
- `http` замість `HttpClient` з `dart:io`. `http.Client` — інтерфейс 
  (`abstract interface class Client`), тому тести передають замість нього 
  `MockClient`, а `ItunesSearch` не залежить від справжньої мережі. Для 
  `HttpClient` підміну довелося б робити через `HttpOverrides` або власну обгортку. 
  Крім того, запит у `http` — один виклик `get`, а з `HttpClient` треба відкрити 
  запит, закрити його й зібрати тіло з потоку.
- `shelf` замість `HttpServer` з `dart:io`. Обробник `HttpServer` пише відповідь у 
  `HttpResponse` справжнього з'єднання, а обробник `shelf` — це функція `Request` → 
  `Response` (`typedef Handler`). Тому тести викликають обробники напряму, без 
  сокета, а журналювання додається як `Middleware` у `Pipeline`.
- `shelf_router` замість власного розбору методу й `request.url.path` у `switch`. 
  Маршрути оголошуються методом і шаблоном (`/items/<id>`), а параметр шляху 
  приходить у `request.params`.

### Дерево залежностей

Після оновлення 12.12.2026 `pubspec.lock` фіксує 52 пакети: 7 прямих (5 у 
`dependencies` і 2 у `dev_dependencies`) і 45 транзитивних. Для виконання 
застосунку потрібні 17 пакетів: 5 прямих і 12 транзитивних. Решта 33 транзитивні 
пакети потрібні лише для `test`. До оновлення пакетів було 53, а для `test` — 34: 
`test` 1.34.0 більше не залежить від `node_preamble`. Дерево без `dev_dependencies`:

```ps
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

Повне дерево разом із `dev_dependencies` виводить команда `dart pub deps`.

### Перевірка `dart pub outdated`

Перевірку виконано 03.12.2026, одразу після додавання залежностей:

```ps
> dart pub outdated
Showing outdated packages.
[*] indicates versions that are not the latest available.

Package Name            Current   Upgradable  Resolvable  Latest   

direct dependencies: all up-to-date.

dev_dependencies: all up-to-date.

transitive dependencies:
web                     *1.1.1    1.1.2       1.1.2       1.1.2    

transitive dev_dependencies:
_fe_analyzer_shared     *109.0.0  111.0.0     111.0.0     111.0.0  
analyzer                *14.5.0   14.7.0      14.7.0      14.7.0   
cli_util                -         0.6.2       0.6.2       0.6.2    
coverage                *1.15.1   1.16.2      1.16.2      1.16.2   
crypto                  *3.0.7    3.0.8       3.0.8       3.0.8    
ffi                     -         2.2.0       2.2.0       2.2.0    
frontend_server_client  *4.1.0    4.2.0       4.2.0       4.2.0    
http_multi_server       *3.2.2    3.2.3       3.2.3       3.2.3    
shelf_static            *1.1.3    1.2.0       1.2.0       1.2.0    
vm_service              *15.3.0   15.4.0      15.4.0      15.4.0   

9 upgradable dependencies are locked (in pubspec.lock) to older versions.
To update these dependencies, use `dart pub upgrade`.
all dependencies are up-to-date.
```

Усі прямі залежності вже мали найновіші версії, тому `pubspec.yaml` не змінювався. 
Застарілими були лише транзитивні пакети, і для кожного з них колонка «Upgradable» 
збігається з «Latest». Отже, найновіша версія вкладається в обмеження пакетів, які 
від нього залежать, і за семантичним версіюванням має бути сумісною.

| Пакет                    | Було    | Стало        | Через який пакет    | Рішення                           |
| :----------------------- | :------ | :----------- | :------------------ | :-------------------------------- |
| `web`                    | 1.1.1   | 1.1.2        | `http`              | Оновити: виправна (patch) версія  |
| `_fe_analyzer_shared`    | 109.0.0 | 111.0.0      | `test` → `analyzer` | Оновити разом з `analyzer`        |
| `analyzer`               | 14.5.0  | 14.7.0       | `test`              | Оновити: мінорна версія           |
| `coverage`               | 1.15.1  | 1.16.2       | `test`              | Оновити: мінорна версія           |
| `crypto`                 | 3.0.7   | 3.0.8        | `test`              | Оновити: виправна (patch) версія  |
| `frontend_server_client` | 4.1.0   | 4.2.0        | `test`              | Оновити: мінорна версія           |
| `http_multi_server`      | 3.2.2   | 3.2.3        | `test`              | Оновити: виправна (patch) версія  |
| `shelf_static`           | 1.1.3   | 1.2.0        | `test`              | Оновити: мінорна версія           |
| `vm_service`             | 15.3.0  | 15.4.0       | `test`              | Оновити: мінорна версія           |
| `cli_util`, `ffi`        | —       | 0.6.2, 2.2.0 | `test` → `coverage` | Нові залежності `coverage` 1.16.2 |

Усі пакети оновлено командою `dart pub upgrade`; вона змінює лише `pubspec.lock`. 
Мажорне оновлення `_fe_analyzer_shared` (109 → 111) прийнято, бо це внутрішній 
пакет `analyzer`: його версію визначає обмеження в `analyzer`, а код проєкту цей 
пакет не використовує. Серед залежностей, потрібних для виконання, оновився лише 
`web` (через `http`); решта пакетів потрібні тільки для запуску тестів. Після 
оновлення `dart analyze` не дає зауважень, а всі 39 тестів проходять. Повторна 
перевірка:

```ps
> dart pub outdated
Showing outdated packages.
[*] indicates versions that are not the latest available.

Found no outdated packages
```

#### Повторна перевірка 12.12.2026

Перед завершенням роботи перевірку повторено:

```ps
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

Застаріли дві прямі залежності, `http` і `test`, і п'ять транзитивних. Обмеження 
`^1.6.0` і `^1.25.6` у `pubspec.yaml` уже допускають нові версії («Upgradable» 
збігається з «Latest»), тому `pubspec.yaml` знову не змінювався. Рішення ухвалено 
за записами нових версій у `CHANGELOG.md` кожного пакета з кешу pub:

- `http` 1.6.0 → 1.7.0, пряма залежність. `IOClient` тепер зберігає регістр 
  заголовків і не надсилає GET без тіла з `Transfer-Encoding: chunked`; 
  `RetryClient` отримав колбек `retryDelay`, а в `RetryClient` і `AbortableRequest` 
  виправлено помилки. Оновлено: це мінорна версія, а проєкт надсилає лише звичайні 
  GET і POST без `RetryClient` і `AbortableRequest`.
- `http_parser` 4.1.2 → 4.1.3, через `http` і `shelf`. Зміна, позначена 
  **BREAKING**: двозначні роки в датах RFC 850 тепер тлумачаться за «правилом 50 
  років»; решта — виправлення `chunkedCoding` і `MediaType.toString()`. Оновлено: 
  дат у форматі RFC 850 проєкт не розбирає.
- `test` 1.33.0 → 1.34.0, пряма залежність у `dev_dependencies`, разом зі своїми 
  частинами `test_api` 0.7.15 → 0.7.16 і `test_core` 0.6.21 → 0.6.22. Нові функція 
  `skip`, `globalSetup` і підрахунок нестабільних тестів; якщо `dart test` запускає 
  AI-агент, за замовчуванням вибирається звіт `failures-only`. Оновлено: мінорна 
  версія, наявні тести не змінювалися.
- `shelf_static` 1.2.0 → 1.2.1 і `shelf_packages_handler` 3.0.2 → 3.0.3, через 
  `test`. Обидва тепер відповідають 404 на шляхи з `.`, `..` і закодованими 
  роздільниками. Оновлено: виправні (patch) версії.

```ps
> dart pub upgrade
Resolving dependencies...
Downloading packages...
> http 1.7.0 (was 1.6.0)
> http_parser 4.1.3 (was 4.1.2)
> shelf_packages_handler 3.0.3 (was 3.0.2)
> shelf_static 1.2.1 (was 1.2.0)
> test 1.34.0 (was 1.33.0)
> test_api 0.7.16 (was 0.7.15)
> test_core 0.6.22 (was 0.6.21)
These packages are no longer being depended on:
- node_preamble 2.0.2
Changed 8 dependencies!
```

Після оновлення `dart analyze` не дає зауважень, а всі 90 тестів проходять. 
Повторна перевірка:

```ps
> dart pub outdated
Showing outdated packages.
[*] indicates versions that are not the latest available.

Found no outdated packages
```

### Серіалізація JSON

`Track` отримав метод `toJson` і конструктор `Track.fromJson`, написані вручну, без 
кодогенерації:

- `releaseDate` записується рядком ISO 8601 (`toIso8601String`). Рядок зберігає, чи 
  дата в UTC (суфікс `Z`), а `DateTime ==` розрізняє UTC і місцевий час. Тому трек 
  після перетворення в JSON і назад дорівнює початковому;
- `durationMs` — ціле число мілісекунд, як у CSV;
- `genre` — назва значення переліку (`genre.name`). Назад її перетворює 
  `MusicGenre.values.asNameMap()`.

`jsonDecode` повертає `dynamic`. Його результат одразу присвоюється змінній типу 
`Object?`, тож `dynamic` далі кодом не поширюється. Кожне поле перетворюється до 
свого типу явно, і тип указано в кожному виклику:

```dart
final id = readJsonField<String>(json, 'id');
final artists = readJsonStringList(json, 'artists');
final durationMs = readJsonField<int>(json, 'durationMs');
```

Приведення `as` тут не використано свідомо. На некоректних даних 
`json['id'] as String` кидає `TypeError`, а це підтип `Error`. Effective Dart 
вимагає: «DON'T explicitly catch `Error` or types that implement it», бо `Error` 
означає помилку в коді програми. Зіпсований файл чи некоректне тіло запиту — не 
помилка в коді, а погані вхідні дані. Тому `readJsonField` перевіряє значення 
(`value is T`) і повідомляє про невідповідність через `FormatException` з назвою 
поля. Той самий виняток кидає `jsonDecode` для синтаксично некоректного тексту, тож 
обидва випадки обробляє одне `on FormatException`. Це знадобиться для відповіді 400 
у HTTP-сервісі.

Поля читаються в порядку оголошення, тому повідомлення стосується першого 
некоректного поля. Повідомлення, які перевіряють тести:

- `Field "trackName" is missing`;
- `Field "durationMs" must be of type int, found a string`;
- `Field "artists" must be an array of strings, found an array`;
- `Field "genre" must be one of rock, pop, electronic, soundtrack, classical, found "jazz"`.

Файл `lib/src/json_fields.dart` фасад не експортує: це деталь реалізації, яку 
використовують лише інші файли пакета.

### Сховище у файлі JSON

`JsonTrackStore` зберігає каталог у файлі `tracks.json` у заданому каталозі. Шлях 
будується як `p.join(directory, trackStoreFileName)`, тож роздільник відповідає 
операційній системі. Операції асинхронні:

- `load` повертає порожній список, якщо файлу ще немає. Помилка формату містить 
  шлях і номер запису, наприклад 
  `Track 1 in <шлях>/tracks.json: Field "id" must be of type String, found an integer`;
- `save` створює відсутній каталог і записує масив із відступами, щоб файл можна 
  було читати й редагувати вручну.

Вміст файлу після збереження перших двох зразкових треків. Дати з CSV місцеві, тому 
без суфікса `Z`:

```json
[
  {
    "id": "ALL MY FELLAS:ALL MY FELLAS",
    "trackName": "ALL MY FELLAS",
    "albumName": "ALL MY FELLAS",
    "artists": [
      "Frizk"
    ],
    "releaseDate": "2023-09-19T00:00:00.000",
    "durationMs": 141334,
    "genre": "soundtrack"
  },
  {
    "id": "Forgotten Arcade:Bitrate",
    "trackName": "Bitrate",
    "albumName": "Forgotten Arcade",
    "artists": [
      "Frizk"
    ],
    "releaseDate": "2023-10-27T00:00:00.000",
    "durationMs": 88285,
    "genre": "soundtrack"
  }
]
```

### Читання великого файлу

`readTextLines` читає файл рядок за рядком:

```dart
Stream<String> readTextLines(String path) =>
    File(path)
        .openRead()
        .transform(utf8.decoder)
        .transform(const LineSplitter());
```

`openRead()` читає файл частинами по 64 KiB (константа `_blockSize = 64 * 1024` у 
`lib/io/file_impl.dart` SDK 3.14.0). `utf8.decoder` правильно збирає символ, байти 
якого потрапили в дві сусідні частини. Тест перевіряє це на файлі з 20 000 рядків 
кирилицею та японською: файл займає 800 000 байтів, і 4 з 12 меж між частинами 
припадають на середину символу.

`importTrackCsv(path, catalog)` перебирає рядки через `await for`, розбирає кожен 
`Track.fromCsv` і перевіряє `validateTrack`. Відхилені рядки повертаються з номером 
і причиною, а трек з уже наявним ідентифікатором замінює збережений. Каталогом 
слугує `Repository<Track>` з ЛБ2. Конвеєр `parseTrackRows` з ЛБ3 тут не 
використано: він передає помилку розбору як подію помилки без номера рядка, а 
`await for` зупинився б на першій такій події.

Програма `example/large_file_demo.dart` генерує файл на 1 000 000 рядків і читає 
його двічі: спершу через `readTextLines`, потім цілком через `File.readAsLines`. 
Після кожного способу вона виводить пікове споживання пам'яті процесу 
(`ProcessInfo.maxRss`). Пік не зменшується, тому читання частинами виконується 
першим. Програму скомпільовано командою 
`dart compile exe example/large_file_demo.dart -o build/large_file_demo`. Результат 
запуску:

```ps
> build/large_file_demo
Peak memory at start: 7.4 MiB
Generated 1000000 lines, 73.2 MiB
Peak memory before reading: 39.2 MiB
openRead pipeline: 800000 tracks parsed in 7970 ms, peak memory 39.2 MiB
readAsLines: 800000 tracks parsed in 7419 ms, peak memory 399.7 MiB
```

Читання частинами не підняло пік вище рівня, досягнутого під час генерації файлу 
(39,2 MiB). Читання цілком підняло його до 399,7 MiB, що в 5,5 раза більше за 
розмір файлу. Час обох способів близький: 7970 і 7419 мс.

Програму запущено скомпільованою, бо під `dart run` пам'ять процесу на початку 
`main` уже велика. Це видно з окремої програми, яка лише виводить пік:

```dart
import 'dart:io';
void main() => print('maxRss at start of main: ${(ProcessInfo.maxRss / 1048576).toStringAsFixed(1)} MiB');
```

| Спосіб запуску                                 | Пік на початку `main` |
| :--------------------------------------------- | --------------------: |
| `dart run rss.dart`                            |             183,9 MiB |
| `dart rss.dart`                                |             182,7 MiB |
| `dart compile kernel` і запуск `dart rss.dill` |              53,3 MiB |
| `dart compile exe` і запуск `./rss.exe`        |               6,3 MiB |

Імовірно, різниця між першими двома рядками та рештою — пам'ять компілятора, який 
під `dart run` працює в тому самому процесі.

### Консольний застосунок

Аргументи командного рядка розбирає `CommandRunner` з пакета `args`. Довідку для 
застосунку й кожної команди пакет будує з описів опцій, тому `--help` завжди 
відповідає коду.

| Команда / опція          | Призначення                                                     |
| :----------------------- | :-------------------------------------------------------------- |
| `import <file.csv>`      | Імпортує треки з CSV у каталог; трек з тим самим id замінюється |
| `list`                   | Виводить треки каталогу                                         |
| `search <terms>`         | Шукає пісні в iTunes Search API                                 |
| `-d, --data=<directory>` | Каталог із файлом `tracks.json` (типово `data`)                 |
| `-v, --verbose`          | Діагностичні повідомлення в stderr                              |
| `-a, --artist=<name>`    | Опція `list`: лише треки цього виконавця, без огляду на регістр |
| `-l, --limit=<count>`    | Опція `list` і `search`: не більше стількох треків              |
| `-s, --save`             | Опція `search`: додати знайдені пісні до каталогу               |
| `-h, --help`             | Довідка застосунку або команди                                  |

Уся логіка лежить у `lib/src/cli/`. `bin/trad.dart` лише встановлює код завершення: 
`exitCode = await runCli(arguments);`. Функція `runCli` пише результати в `out`, а 
помилки й діагностику в `err`. Типово це `stdout` і `stderr`, а тести передають 
`StringBuffer` і перевіряють обидва потоки та код завершення окремо, без запуску 
процесу. Для цього `printUsage` у виконавці й командах перевизначено: замість 
`print` вони пишуть в `out`.

Результати йдуть у stdout, а помилки та діагностика `--verbose` — у stderr. Тому 
вивід `list` можна передавати іншій програмі, і повідомлення до нього не 
потраплять. Помилки виводяться повідомленням, а не трасуванням стека, і кожен вид 
має свій код завершення (значення взято з BSD `sysexits.h`, крім 141):

| Код | Константа         | Коли                                                                             |
| --: | :---------------- | :------------------------------------------------------------------------------- |
|   0 | `exitSuccess`     | Успіх, зокрема `--help`                                                          |
|  64 | `exitUsage`       | `UsageException`: невідома команда, некоректна опція                             |
|  65 | `exitDataError`   | `FormatException`: зіпсований `tracks.json`                                      |
|  69 | `exitUnavailable` | Зовнішній сервіс недоступний або відповів кодом помилки                          |
|  74 | `exitIoError`     | `FileSystemException`: файл неможливо прочитати чи записати або вивід — записати |
| 141 | `exitBrokenPipe`  | Читач виводу завершився раніше, як `head` у `trad list \| head -1`               |

Рядки CSV, які не вдалося імпортувати, не вважаються помилкою застосунку: команда 
завершується з кодом 0 і повідомляє їхню кількість, а з `--verbose` — номер і 
причину кожного. Каталог `data/` додано до `.gitignore`, щоб локальний каталог 
треків не потрапив до репозиторію.

Приклад роботи на файлі `example/tracks.csv` (stderr об'єднано зі stdout):

```ps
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

Run "trad help <command>" for more information about a command.
> echo $?
0
> dart run bin/trad.dart list --help
List the tracks in the catalog.

Usage: trad list [options]
-h, --help             Print this usage information.
-a, --artist=<name>    Only list tracks credited to this artist (any letter case).
-l, --limit=<count>    List at most this many tracks.

Run "trad help" to see global options.
> echo $?
0
> dart run bin/trad.dart -d build/demo-data import example/tracks.csv
Added 11, updated 0, rejected 4 lines. The catalog in build/demo-data/tracks.json has 11 tracks.
Run with --verbose to see why lines were rejected.
> echo $?
0
> dart run bin/trad.dart -d build/demo-data -v import example/tracks.csv
Loaded 11 tracks from build/demo-data/tracks.json
Line 5 rejected: Invalid duration milliseconds: "sechs-sieben"
Line 7 rejected: Invalid release date format: "00-1962-00"
Line 10 rejected: Album title cannot be empty or contain only whitespace.
Line 11 rejected: Expected 5 CSV columns but found 4
Added 0, updated 11, rejected 4 lines. The catalog in build/demo-data/tracks.json has 11 tracks.
> echo $?
0
> dart run bin/trad.dart -d build/demo-data list --artist frizk
ALL MY FELLAS — Frizk (ALL MY FELLAS, 2023) 2:21
Bitrate — Frizk (Forgotten Arcade, 2023) 1:28
I Feel Alive — Frizk (Forgotten Arcade, 2023) 2:36
> echo $?
0
> dart run bin/trad.dart -d build/demo-data list --limit 0
--limit must be a positive integer, got "0".

Usage: trad list [options]
-h, --help             Print this usage information.
-a, --artist=<name>    Only list tracks credited to this artist (any letter case).
-l, --limit=<count>    List at most this many tracks.

Run "trad help" to see global options.
> echo $?
64
> dart run bin/trad.dart -d build/demo-data import missing.csv
Error: Cannot open file: missing.csv (No such file or directory)
> echo $?
74
```

### Зовнішній REST API

Додаткові дані надходять з iTunes Search API (`https://itunes.apple.com/search`). 
Він не потребує ключа, тож секретів у репозиторії немає, а його поля прямо 
відповідають `Track`:

| Поле iTunes        | Поле `Track`  | Перетворення                                                    |
| :----------------- | :------------ | :-------------------------------------------------------------- |
| `trackId`          | `id`          | `itunes:<trackId>`, щоб не збігатися з id із CSV                |
| `trackName`        | `trackName`   | —                                                               |
| `collectionName`   | `albumName`   | —                                                               |
| `artistName`       | `artists`     | Список з одного рядка                                           |
| `releaseDate`      | `releaseDate` | `DateTime.tryParse`, дата в UTC                                 |
| `trackTimeMillis`  | `duration`    | `Duration(milliseconds: ...)`                                   |
| `primaryGenreName` | `genre`       | `genreFromItunes`: найближчий `MusicGenre`, інакше `soundtrack` |

Перед реалізацією API перевірено одним запитом, що містив лише пошуковий термін. 
Відповідь мала код 200 і заголовок `content-type: text/javascript; charset=utf-8`, 
хоча тіло — JSON. Тому клієнт не покладається на заголовок, а декодує байти тіла як 
UTF-8 явно: `utf8.decode(response.bodyBytes)`. Поля читаються через ту саму 
`readJsonField<T>`, що й у `Track.fromJson`.

`ItunesSearch` отримує `http.Client` ззовні. Команда `search` створює клієнт, 
виконує запит у блоці `try` і закриває клієнт у `finally`, тож він закривається й 
тоді, коли запит завершився помилкою. Це перевіряє окремий тест. Кожен запит 
обмежено 10 секундами (`timeout`).

Успішне завершення `await client.get(...)` не означає успішного запиту, тому код 
статусу перевіряється явно. Три рівні відмов:

| Рівень               | Типовий виняток                                                  | Поведінка програми                                                         | Код |
| :------------------- | :--------------------------------------------------------------- | :------------------------------------------------------------------------- | --: |
| Немає з'єднання      | `ClientException` (він же `SocketException`), `TimeoutException` | `Error: cannot reach itunes.apple.com: ...` з причиною від ОС              |  69 |
| Код відповіді не 2xx | `HttpStatusException` (власний, з кодом і адресою)               | `Error: itunes.apple.com answered with status 503`                         |  69 |
| Некоректне тіло      | `FormatException`                                                | `Error: iTunes sent an invalid response: ...` з полем або позицією помилки |  65 |

Перший рядок таблиці спирається на код `package:http` 1.6.0 
(`lib/src/io_client.dart`): `IOClient` загортає `SocketException` у виняток, який є 
водночас `ClientException` і `SocketException`. Тому одне `on http.ClientException` 
ловить збої з'єднання, які кидає `IOClient`, а причину від ОС видно через 
`SocketException.osError`. Перевищення часу очікування — окремий `TimeoutException` 
від `Future.timeout`.

У тестах мережу підмінено `MockClient` з `package:http/testing.dart`. Справжню 
відповідь iTunes на перевірочний запит збережено у 
`test/fixtures/itunes_search_frizk.json`, тож розбір перевіряється на реальних 
даних. Тести не надсилають жодного запиту: клієнт, який тести передають типово, 
завалює тест на будь-якому запиті.

Приклад роботи 09.12.2026 (результати пошуку з часом можуть змінитися; stderr 
об'єднано зі stdout). Останню команду запущено без мережі: `unshare -rn` створює 
процес у порожньому мережевому просторі імен. Для неї використано скомпільовану 
програму, бо під `unshare -r` скрипт-обгортка `dart` з комплекту Flutter виводить 
попередження про запуск від root:

```ps
> dart run bin/trad.dart search --help
Search for songs in the iTunes catalog.

Usage: trad search [options] <search terms>
-h, --help             Print this usage information.
-l, --limit=<count>    Show at most this many songs (default: 10).
-s, --save             Add the songs found to the catalog.

Run "trad help" to see global options.
> echo $?
0
> dart run bin/trad.dart search --limit 3 frizk
All My Fellas — Frizk (All My Fellas - Single, 2023) 2:21
Frizk Fundamentals! — Frizk (Frizk Fundamentals! - Single, 2025) 2:00
not askin 4 much — Frizk (not askin 4 much - Single, 2024) 2:13
> echo $?
0
> dart run bin/trad.dart -v -d build/search-data search --save --limit 2 ok go
Searching iTunes for "ok go"
Received 2 songs in 880 ms
Here It Goes Again — OK Go (Oh No, 2005) 2:59
Get Over It — Ok Go (OK Go, 2002) 3:16
Saved 2 songs. The catalog in build/search-data/tracks.json has 2 tracks.
> echo $?
0
> unshare -rn build/trad search frizk
Error: cannot reach itunes.apple.com: Connection failed (Cannot assign requested address)
> echo $?
69
```

### HTTP-сервіс

Сервіс на базі `shelf` і `shelf_router` надає доступ до того самого каталогу 
`tracks.json`, з яким працює консольний застосунок. Запуск:

```sh
dart run bin/server.dart --data data --port 8080
```

| Маршрут           | Відповіді                                                                         |
| :---------------- | :-------------------------------------------------------------------------------- |
| `GET /`           | 200 — перелік маршрутів                                                           |
| `GET /items`      | 200 — масив треків; фільтри `artist`, `genre`, `limit`; 400 — некоректний фільтр  |
| `GET /items/<id>` | 200 — трек; 404 — треку з таким id немає                                          |
| `POST /items`     | 201 — трек додано, заголовок `location`; 400 — некоректне тіло; 409 — id зайнятий |
| Будь-який інший   | 404 у форматі JSON                                                                |

Обробники лежать у `lib/src/server/track_api.dart` (клас `TrackApi`), а 
`bin/server.dart` лише запускає сервер. Рішення:

- Усі відповіді, зокрема помилки, — JSON із заголовком 
  `content-type: application/json; charset=utf-8` і тілом, закодованим в UTF-8. 
  Помилки мають вигляд `{"error": "<повідомлення>"}`. Невідомий маршрут теж отримує 
  JSON: `Router` створено з власним `notFoundHandler`.
- `shelf_router` зіставляє маршрут із `request.url.path`, а цей шлях лишається 
  закодованим (`shelf_router` 1.1.5, `lib/src/router.dart` і 
  `lib/src/router_entry.dart`). Тому id `Forgotten Arcade:Bitrate` приходить у 
  параметр як `Forgotten%20Arcade:Bitrate`, і обробник декодує його 
  `Uri.decodeComponent`. Заголовок `location` навпаки кодує id через 
  `Uri.encodeComponent`.
- `POST /items` читає тіло як UTF-8 і перетворює його через `Track.fromJson`. 
  Синтаксична помилка JSON і неправильна структура однаково дають 
  `FormatException`, тож обидві обробляє одне `on FormatException` і відповідає 400 
  з позицією або назвою поля. Після розбору трек перевіряється `validateTrack`, як 
  і під час імпорту CSV.
- Доданий трек зберігається у файл, тож `trad list` одразу його бачить. Два запити 
  можуть змінити каталог одночасно, тому кожне збереження чекає на завершення 
  попереднього. Тест перевіряє, що збереження не перекриваються; без цього 
  очікування він не проходить.
- Проміжний обробник журналювання `requestLogger` написано власноруч, а не взято 
  `logRequests` з `shelf`: він пише в передану функцію, тож тест перевіряє рядки 
  журналу. Middleware загортає обробник, вимірює час і записує метод, шлях і код 
  відповіді, а для обробника, що кинув виняток, — `failed`.

Тести викликають обробник напряму об'єктами `Request`, без мережі. Один тест 
запускає справжній сервер на порту 0 (вільний порт обирає ОС) і звертається до 
нього через `package:http`. У `test/track_api_test.dart` три змінні оголошено 
`late`: їх заново створює `setUp` перед кожним тестом, тож кожен тест отримує 
власний каталог.

Приклад роботи 10.12.2026. Каталог заповнено командою 
`trad import example/tracks.csv`, сервер запущено в окремому процесі, а запити 
надіслано `curl -s -i`. Заголовки `x-powered-by`, `x-frame-options`, 
`x-xss-protection` і `x-content-type-options` додає сам `shelf`:

```ps
> curl 'localhost:8089/items?artist=frizk&limit=2'
HTTP/1.1 200 OK
x-powered-by: Dart with package:shelf
date: Thu, 10 Dec 2026 09:44:23 GMT
content-length: 382
x-frame-options: SAMEORIGIN
content-type: application/json; charset=utf-8
x-xss-protection: 1; mode=block
x-content-type-options: nosniff

[{"id":"ALL MY FELLAS:ALL MY FELLAS","trackName":"ALL MY FELLAS","albumName":"ALL MY FELLAS","artists":["Frizk"],"releaseDate":"2023-09-19T00:00:00.000","durationMs":141334,"genre":"soundtrack"},{"id":"Forgotten Arcade:Bitrate","trackName":"Bitrate","albumName":"Forgotten Arcade","artists":["Frizk"],"releaseDate":"2023-10-27T00:00:00.000","durationMs":88285,"genre":"soundtrack"}]

> curl 'localhost:8089/items/Forgotten%20Arcade:Bitrate'
HTTP/1.1 200 OK
x-powered-by: Dart with package:shelf
date: Thu, 10 Dec 2026 09:44:23 GMT
content-length: 186
x-frame-options: SAMEORIGIN
content-type: application/json; charset=utf-8
x-xss-protection: 1; mode=block
x-content-type-options: nosniff

{"id":"Forgotten Arcade:Bitrate","trackName":"Bitrate","albumName":"Forgotten Arcade","artists":["Frizk"],"releaseDate":"2023-10-27T00:00:00.000","durationMs":88285,"genre":"soundtrack"}

> curl 'localhost:8089/items/missing'
HTTP/1.1 404 Not Found
x-powered-by: Dart with package:shelf
date: Thu, 10 Dec 2026 09:44:23 GMT
content-length: 40
x-frame-options: SAMEORIGIN
content-type: application/json; charset=utf-8
x-xss-protection: 1; mode=block
x-content-type-options: nosniff

{"error":"No track with id \"missing\""}

> curl 'localhost:8089/items?limit=zero'
HTTP/1.1 400 Bad Request
x-powered-by: Dart with package:shelf
date: Thu, 10 Dec 2026 09:44:23 GMT
content-length: 80
x-frame-options: SAMEORIGIN
content-type: application/json; charset=utf-8
x-xss-protection: 1; mode=block
x-content-type-options: nosniff

{"error":"Query parameter \"limit\" must be a positive integer, found \"zero\""}

> curl '-X' 'POST' 'localhost:8089/items' '--data' '{"id":"itunes:1707979081","trackName":"All My Fellas","albumName":"All My Fellas - Single","artists":["Frizk"],"releaseDate":"2023-09-19T12:00:00.000Z","durationMs":141335,"genre":"electronic"}'
HTTP/1.1 201 Created
x-powered-by: Dart with package:shelf
location: /items/itunes%3A1707979081
date: Thu, 10 Dec 2026 09:44:23 GMT
content-length: 193
x-frame-options: SAMEORIGIN
content-type: application/json; charset=utf-8
x-xss-protection: 1; mode=block
x-content-type-options: nosniff

{"id":"itunes:1707979081","trackName":"All My Fellas","albumName":"All My Fellas - Single","artists":["Frizk"],"releaseDate":"2023-09-19T12:00:00.000Z","durationMs":141335,"genre":"electronic"}

> curl '-X' 'POST' 'localhost:8089/items' '--data' '{"id":"itunes:1707979081","trackName":"All My Fellas","albumName":"All My Fellas - Single","artists":["Frizk"],"releaseDate":"2023-09-19T12:00:00.000Z","durationMs":141335,"genre":"electronic"}'
HTTP/1.1 409 Conflict
x-powered-by: Dart with package:shelf
date: Thu, 10 Dec 2026 09:44:23 GMT
content-length: 64
x-frame-options: SAMEORIGIN
content-type: application/json; charset=utf-8
x-xss-protection: 1; mode=block
x-content-type-options: nosniff

{"error":"A track with id \"itunes:1707979081\" already exists"}

> curl '-X' 'POST' 'localhost:8089/items' '--data' '{"id":"x","trackName":"T"}'
HTTP/1.1 400 Bad Request
x-powered-by: Dart with package:shelf
date: Thu, 10 Dec 2026 09:44:23 GMT
content-length: 57
x-frame-options: SAMEORIGIN
content-type: application/json; charset=utf-8
x-xss-protection: 1; mode=block
x-content-type-options: nosniff

{"error":"Invalid track: Field \"albumName\" is missing"}

> curl '-X' 'POST' 'localhost:8089/items' '--data' '{"id": '
HTTP/1.1 400 Bad Request
x-powered-by: Dart with package:shelf
date: Thu, 10 Dec 2026 09:44:23 GMT
content-length: 65
x-frame-options: SAMEORIGIN
content-type: application/json; charset=utf-8
x-xss-protection: 1; mode=block
x-content-type-options: nosniff

{"error":"Invalid track: Unexpected end of input at character 8"}

> curl 'localhost:8089/nothing'
HTTP/1.1 404 Not Found
x-powered-by: Dart with package:shelf
date: Thu, 10 Dec 2026 09:44:23 GMT
content-length: 37
x-frame-options: SAMEORIGIN
content-type: application/json; charset=utf-8
x-xss-protection: 1; mode=block
x-content-type-options: nosniff

{"error":"No route for GET /nothing"}
```

Вивід сервера за той самий час. Перший рядок журналу — запит скрипта, який чекав, 
поки сервер почне відповідати:

```ps
> build/server -d build/server-demo -p 8089
Serving 11 tracks from build/server-demo/tracks.json at http://127.0.0.1:8089
GET /items -> 200 (0 ms)
GET /items?artist=frizk&limit=2 -> 200 (0 ms)
GET /items/Forgotten%20Arcade:Bitrate -> 200 (0 ms)
GET /items/missing -> 404 (0 ms)
GET /items?limit=zero -> 400 (0 ms)
POST /items -> 201 (1 ms)
POST /items -> 409 (0 ms)
POST /items -> 400 (0 ms)
POST /items -> 400 (0 ms)
GET /nothing -> 404 (0 ms)
```

Маршрут `GET /` додано 13.12.2026. До того запит до кореня, наприклад відкриття 
адреси сервера в браузері, отримував 404 `{"error":"No route for GET /"}`, і 
здавалося, що сервер не працює. Тепер `GET /` повертає перелік маршрутів зі сталої 
`TrackApi.routes`; тест порівнює відповідь саме з нею. Запит до сервера, запущеного 
командою `build/server -d build/pipe-data -p 8094`:

```ps
> curl -i localhost:8094/
HTTP/1.1 200 OK
x-powered-by: Dart with package:shelf
date: Sun, 13 Dec 2026 18:55:40 GMT
content-length: 107
x-frame-options: SAMEORIGIN
content-type: application/json; charset=utf-8
x-xss-protection: 1; mode=block
x-content-type-options: nosniff

{"routes":["GET /","GET /items?artist=<name>&genre=<genre>&limit=<count>","GET /items/<id>","POST /items"]}
```

### Помилки запису у вивід

Під час вимірювань команда `build/trad list -d build/timing-data | head -3` вивела 
три рядки, а потім завершилася необробленим винятком 
`FileSystemException: writeFrom failed, path = '' (OS Error: Broken pipe, errno = 32)` 
з кодом 255: `head` закрив канал, поки `trad` ще писав. Так само падав сервер, якщо 
його `stdout` закрито ще до запуску: на першому ж рядку журналу.

Причину видно в коді SDK (`lib/io/stdio.dart` і `lib/io/io_sink.dart`, Dart 
3.14.0). `stdout` пише синхронно, але помилку запису не кидає: вона надходить лише 
в майбутнє `IOSink.done`. Його ніхто не слухав, тож помилка лишалася необробленою і 
зупиняла програму. Це відома поведінка SDK: звіти 
[dart-lang/sdk#42989](https://github.com/dart-lang/sdk/issues/42989) і 
[#54911](https://github.com/dart-lang/sdk/issues/54911) досі відкриті, а учасники 
команди Dart радять обробляти помилки `stdout.done`. Так само робить і сам Flutter: 
`Stdio` у `flutter_tools/lib/src/base/io.dart` слухає `done` і `stdout`, і 
`stderr`. Той самий шлях проходить запис на переповнений диск, і `/dev/full` 
відтворює його щоразу. До виправлення:

```ps
> dart run bin/trad.dart list -d build/pipe-data > /dev/full; echo "[exit $?]"
Unhandled exception:
FileSystemException: writeFrom failed, path = '' (OS Error: No space left on device, errno = 28)
#0      _RandomAccessFile.writeFromSync (dart:io/file_impl.dart:999:7)
#1      _StdConsumer.addStream.<anonymous closure> (dart:io/stdio.dart:328:17)
#2      Zone.runUnaryGuarded (dart:async/zone.dart:486:14)
#3      _BufferingStreamSubscription._sendData (dart:async/stream_impl.dart:381:11)
#4      _BufferingStreamSubscription._add (dart:async/stream_impl.dart:312:7)
#5      _SyncStreamControllerDispatch._sendData (dart:async/stream_controller.dart:798:19)
#6      _StreamController._add (dart:async/stream_controller.dart:663:7)
#7      _StreamController.add (dart:async/stream_controller.dart:618:5)
#8      _StreamSinkImpl.add (dart:io/io_sink.dart:155:17)
#9      _IOSinkImpl.write (dart:io/io_sink.dart:293:5)
#10     _StdSink.writeln (dart:io/stdio.dart:444:13)
#11     TradCommand.writeTrack (package:trad/src/cli/commands.dart:99:9)
#12     ListCommand.run (package:trad/src/cli/commands.dart:156:7)
<asynchronous suspension>
#13     CommandRunner.runCommand (package:args/command_runner.dart:212:13)
<asynchronous suspension>
#14     runCli (package:trad/src/cli/cli.dart:54:12)
<asynchronous suspension>
#15     main (file:///home/yehor/Projects/nure/dart/lab/bin/trad.dart:9:14)
<asynchronous suspension>
[exit 255]
```

Виправлення — клас `OutputGuard` у `lib/src/cli/output_guard.dart`:

- Від самого початку він слухає `done` обох потоків, `stdout` і `stderr`. Без цього 
  помилка, що надійшла раніше, ніж програма почала чекати на вивід, однаково 
  лишається необробленою; це перевірено окремою програмою.
- Читач, який закрив канал, просто прочитав досить, тож про це не повідомляється, а 
  код завершення — 141 (`exitBrokenPipe`): 128 плюс номер `SIGPIPE` (13), як у 
  програми, яку вбив цей сигнал. Віртуальна машина Dart від `SIGPIPE` не 
  завершується, тому код встановлює сама програма, і скрипт із `set -o pipefail` 
  бачить, що вивід обірвано. Так само зроблено в Shorebird CLI 
  ([shorebirdtech/shorebird#4097](https://github.com/shorebirdtech/shorebird/pull/4097)).
- Закритий канал розпізнається за номером помилки ОС: 32 (`EPIPE`) на Linux і 
  macOS, 109 (`ERROR_BROKEN_PIPE`) або 232 (`ERROR_NO_DATA`) на Windows. На Windows 
  32 означає порушення спільного доступу, тому перевірка залежить від платформи. 
  Число для Linux узято з `/usr/include/asm-generic/errno-base.h`, для macOS — зі 
  сторінки `intro(2)`, для Windows — з документації Microsoft; на macOS і Windows 
  поведінку не перевірено.
- Будь-яка інша помилка запису, наприклад на переповнений диск, виводиться одним 
  рядком у `stderr`, а код завершення — 74 (`exitIoError`). Помилку запису в сам 
  `stderr` повідомити нікуди, тому її ігнорують.
- Щоб вибрати код завершення, `runCli` наприкінці закриває вивід. `IOSink.close` 
  повертає те саме майбутнє `done`: воно завершується, коли записано весь вивід, 
  або завершується помилкою невдалого запису, коли б вона не сталася. `flush` для 
  цього не підходить: якщо помилка вже сталася, його майбутнє не завершується 
  взагалі (перевірено).
- Запущений сервер вивід не закриває: якщо журнал записати не вдається, сервер далі 
  відповідає на запити. `server --help` закриває вивід і завершується з тими самими 
  кодами, що й `trad`.

Відкинуті варіанти:

- `runZonedGuarded` навколо застосунку: у #54911 він ловив помилку не завжди, а 
  заразом перехоплював би й інші, не пов'язані помилки.
- Виклик `exit(141)` просто в обробнику помилки, як у Shorebird CLI. 
  `search --save` спершу виводить пісні, а потім зберігає каталог, і помилка 
  надходить, поки команда завантажує й зберігає каталог, тож такий вихід скасував 
  би збереження. Натомість команда доходить до кінця, і лише потім обирається код 
  завершення.
- Ігнорувати всі помилки запису: переповнений диск пройшов би непомітно з кодом 0.

Після виправлення:

```ps
> set -o pipefail; dart run bin/trad.dart list -d build/pipe-data | head -3; echo "[exit $?]"
ALL MY FELLAS — Frizk (ALL MY FELLAS, 2023) 2:21
Bitrate — Frizk (Forgotten Arcade, 2023) 1:28
I Feel Alive — Frizk (Forgotten Arcade, 2023) 2:36
[exit 141]
```

```ps
> dart run bin/trad.dart list -d build/pipe-data > /dev/full; echo "[exit $?]"
Error: cannot write the output: writeFrom failed (No space left on device)
[exit 74]
```

Тести передають у `runCli` і `runServerCli` справжній `IOSink` над `FailingOutput` 
з `test/support/failing_output.dart`. Як і споживач за `stdout`, `FailingOutput` 
повідомляє про невдалий запис лише через майбутнє `addStream`. Тести перевіряють 
код 141 без повідомлення, код 74 з повідомленням, `stderr`, у який теж не можна 
писати, збереження пісень під час `search --save` з обірваним виводом і повний 
вивід у файл, який `runCli` закриває. Якщо прибрати будь-яку з трьох частин 
`OutputGuard` (слухача `stdout`, слухача `stderr` або закриття виводу), падає 
щонайменше один тест. Скомпільовані `build/trad` і `build/server` перевірено також 
на каналі, кінець для читання якого закрито до запуску, зокрема коли в нього 
спрямовано і `stdout`, і `stderr`: обидва завершилися з кодом 141 без повідомлень, 
а запущений сервер і далі відповідав на запити кодами 200 і 404.

### Компіляція та час запуску

```ps
> dart compile exe bin/trad.dart -o build/trad
Generated: /home/yehor/Projects/nure/dart/lab/build/trad
```

Виконуваний файл `build/trad` займає 7 675 544 байти і запускається без Dart SDK. 
Час запуску виміряно скриптом на Python: кожну команду виконано 21 раз, перший 
запуск відкинуто як розігрів, а для решти 20 час від створення процесу до його 
завершення виміряно `time.perf_counter()` навколо `subprocess.run`. `list` читає 
каталог з 11 треків (`example/tracks.csv`, імпортований у `build/timing-data`). 
Машина: Intel Core i7-1185G7, Linux, Dart SDK 3.14.0.

Медіана, у дужках мінімум і максимум, мс:

| Аргументи                   | `dart run bin/trad.dart` |  `build/trad` |
| :-------------------------- | -----------------------: | ------------: |
| `--help`                    |   1401.9 (1323.1–1614.9) | 3.5 (2.8–5.5) |
| `list -d build/timing-data` |   1425.7 (1355.3–1453.7) | 3.6 (3.3–4.1) |

Скомпільований застосунок запускається приблизно за 3,5 мс проти 1,4 с у 
`dart run`, тобто в сотні разів швидше. Читання каталогу майже не змінює жодного з 
чисел. Щоб побачити, куди йде час `dart run`, ту саму програму заздалегідь 
скомпільовано в ядро (`dart compile kernel bin/trad.dart -o build/trad.dill`) і 
запущено віртуальною машиною напряму (`dart build/trad.dill --help`): 97.4 
(94.4–102.0) мс. Отже, близько 1,3 с `dart run` витрачає до запуску `main`, 
імовірно на компіляцію джерел, а решту різниці (97 проти 3,5 мс), імовірно, дає 
запуск віртуальної машини з JIT-компілятором замість готового машинного коду. 
`dart` тут — скрипт-обгортка Flutter SDK; запуск `build/trad.dill` виміряно 
бінарним файлом SDK напряму. В окремому вимірюванні обгортка додавала до `dart run` 
близько 30 мс (1384 проти 1358 мс).

### Обґрунтування щодо оператора `!`, ключового слова `late` та типу `dynamic`

- Оператор `!` не використовується; у коді є лише перевірки типу `is!`.
- Тип `dynamic` не використовується. Результат `jsonDecode` одразу присвоюється 
  змінній типу `Object?` (`JsonTrackStore.load`, `ItunesSearch`, `POST /items`), а 
  поля читаються перевіреним перетворенням `readJsonField<T>`.
- До чотирьох `late` з ЛБ3 додано три в `test/track_api_test.dart`: `catalog`, 
  `log` і `handler`. Це той самий шаблон `setUp`, що й у ЛБ3; обґрунтування 
  наведено в розділі «HTTP-сервіс».

### Результати перевірки інструментами

```ps
> dart analyze
Analyzing lab...
No issues found!
```

```ps
> dart format .
Formatted 45 files (0 changed) in 0.08 seconds.
```

```ps
> dart test
00:01 +98: All tests passed!
```

```ps
> dart doc --dry-run
Found 0 warnings and 0 errors.
```

`dart doc --dry-run` перевіряє документаційні коментарі без створення сайту. Перед 
завершенням роботи він знайшов три посилання `[added]`, `[updated]` і `[rejected]` 
на поля запису `CsvImportReport`, які dartdoc не розпізнає; їх замінено на 
`` `added` ``, `` `updated` `` і `` `rejected` ``.

### Контрольний список готовності

1. `dart analyze` не дає жодного зауваження (див. вище).
2. `dart format .` не змінює жодного файлу.
3. `dart test`: 98 тестів проходять. Серіалізацію покриває `track_json_test.dart`, 
   сховище — `json_track_store_test.dart` і `csv_import_test.dart`, розбір 
   аргументів — `cli_test.dart`, HTTP-сервіс — `track_api_test.dart`. Мережу в 
   `itunes_search_test.dart` і `cli_test.dart` замінює `MockClient`.
4. Публічне API задокументоване: правило `public_member_api_docs` увімкнене в 
   `analysis_options.yaml`, і `dart analyze` не знаходить порушень, а 
   `dart doc --dry-run` — неправильних посилань.
5. `README.md` пояснює, що це за застосунок і як його запустити (розділ «Запуск»).
6. `CHANGELOG.md` описує версії 0.1.0–0.4.0.
7. Залежності актуальні: `dart pub outdated` 12.12.2026 не знаходить застарілих 
   пакетів. Кожну залежність обґрунтовано в розділі «Залежності».
8. Секретів немає: iTunes Search API не потребує ключа. `.gitignore` містить 
   `.dart_tool/` і `build/`, а також `.env` і `/data/`.

## Лабораторна робота №3. Асинхронна та паралельна обробка даних

### Структура програми

Модель предметної області з лабораторної роботи 2 доповнено асинхронним шаром 
доступу до даних, потоковою обробкою подій і винесенням важкого обчислення в 
окремий ізолят. Джерело даних імітується затримками `Future.delayed`. Нові та 
змінені файли:

```txt
trad/
├── bin/
│   └── trad.dart               # Демонстрації ЛБ2 (розділи 1–11) та ЛБ3 (12–22)
├── lib/
│   ├── core.dart               # Публічний фасад, доповнений асинхронним шаром
│   └── src/
│       ├── analytics.dart      # Важке синхронне обчислення для Isolate.run
│       └── async/
│           ├── async_repository.dart   # Асинхронне сховище та його потоки
│           ├── exceptions.dart         # Виняток EntityNotFoundException
│           ├── pipelines.dart          # Розбір потоку CSV, конвеєр подій
│           └── repository_events.dart  # Запечатана ієрархія RepositoryEvent
└── test/
    ├── analytics_test.dart             # Симуляція, злиття, Isolate.run
    ├── async_repository_test.dart      # Future-операції сховища
    └── repository_streams_test.dart    # Потік змін, генератор, конвеєри
```

### Обґрунтування рішень

#### 1. Асинхронне сховище `AsyncRepository<T extends Identifiable>`

Сховище не дублює логіку зберігання, а делегує її синхронному `Repository<T>` з 
лабораторної роботи 2 (композиція замість успадкування). Асинхронний шар додає лише 
те, чого бракує синхронному: затримку кожної операції та сповіщення про зміни. 
Операції `load`, `loadOrThrow`, `loadAll`, `save` і `delete` повертають `Future`.

Затримка передається параметром конструктора `latency` (типово 300 мс). Тести 
передають `Duration.zero` і виконуються миттєво, без підміни таймерів.

`loadOrThrow` кидає власний виняток `EntityNotFoundException`, який містить 
ідентифікатор. Окремий тип винятку дозволяє перехоплювати саме цю помилку через 
`on EntityNotFoundException` і перевіряти її в тестах через 
`isA<EntityNotFoundException>()`.

#### 2. Лінти `unawaited_futures` і `discarded_futures`

На момент увімкнення лінти не знайшли жодного зауваження: до цієї роботи код не 
містив `Future`. Виклики, у яких `await` пропущено навмисно (демонстрації «забутого 
`await`» і неспійманої помилки), обгорнуто в `unawaited()` з `dart:async`. Так 
намір видно в коді, а `dart analyze` лишається без зауважень.

Лінт `unawaited_futures` також підсвітив підстановку `Future` у рядок 
(`'$pending'`); там використано явний виклик `toString()`, бо метою демонстрації є 
саме вивести об'єкт `Future`.

#### 3. Події змін через `StreamController`

Зміни сховища описано запечатаною ієрархією `RepositoryEvent<T>` з підтипами 
`EntityAdded`, `EntityUpdated` та `EntityRemoved`: компілятор перевіряє вичерпність 
`switch` над подіями. `save` надсилає `EntityAdded` або `EntityUpdated` залежно від 
того, чи існувала сутність, а `delete` надсилає `EntityRemoved` лише тоді, коли 
сутність справді видалено.

Обрано контролер одноразової підписки (`StreamController()`), бо він буферизує 
події до появи слухача: зміни, зроблені до підписки, не губляться. Ціна такого 
вибору:

- якщо на потік `changes` ніхто не підпишеться, події залишаються в пам'яті;
- `close()` завершується лише після того, як слухач отримає всі події, тож без 
  слухача його `Future` не завершиться. Обидва обмеження описано в документаційних 
  коментарях.

Для кількох слухачів потік перетворюється на широкомовний через `asBroadcastStream`.

#### 4. Генератор `async*` `watchAll`

`watchAll` видає збережені сутності по одній з інтервалом `watchInterval` (типово 
100 мс). Для доведення лінивості генератор на початку тіла викликає необов'язковий 
колбек `log`, переданий у конструктор, а не `print`. Бібліотека не пише в консоль 
сама, а лінивість можна перевірити тестом: до підписки список повідомлень порожній.

#### 5. Помилки в потоці та конвеєр трансформації

`parseTrackRows` побудовано на `Stream.map(Track.fromCsv)`: виняток 
`FormatException`, кинутий для пошкодженого рядка, стає подією помилки, і потік 
продовжує роботу з наступного рядка. Це дозволяє порівняти `await for`, який 
зупиняється на першій помилці, і `listen` з `cancelOnError: false`, який отримує 
всі події.

Конвеєр `addedTrackSummaries` складається з кроків `where` → `cast` → `map` → 
`where` → `map` → `take`. Крок `cast<EntityAdded<Track>>()` потрібен, бо `Stream` 
не має методу `whereType`; після фільтра `where` за типом приведення завжди успішне.

#### 6. Скасування підписок

Кожна підписка має явну точку скасування:

- результат кожного `listen()` збережено в змінну `StreamSubscription` і скасовано 
  через `await subscription.cancel()` (у тестах — через `addTearDown`);
- `asBroadcastStream` створено з `onCancel`, який скасовує підписку на вихідний 
  потік;
- цикли `await for` і `take` скасовують підписку самі, коли завершуються.

#### 7. Ізолят

Для `Isolate.run` обрано функцію `simulateListening`: вона симулює 40 млн 
прослуховувань випадкових жанрів і підсумовує їх кількість і тривалість за жанрами. 
Це чисто обчислювальна робота без введення-виведення, тобто саме той випадок, коли 
ізолят доречний. Однаковий параметр `seed` дає однаковий результат, тому результати 
різних запусків можна порівняти. Функція оголошена на верхньому рівні, тож 
замикання, передане в `Isolate.run`, захоплює лише цілі числа.

Поки обчислення триває, періодичний таймер (кожні 100 мс) рахує свої спрацювання: 
це показує, чи вільний цикл подій головного ізоляту.

### Результати вимірювань

Час залежить від навантаження машини й відрізняється між запусками; нижче наведено 
один запуск.

| Вимірювання                                |     Час | Спрацювання таймера |
| :----------------------------------------- | ------: | ------------------: |
| Три операції по 500 мс, послідовні `await` | 1502 мс |                   — |
| Три операції по 500 мс, `Future.wait`      |  502 мс |                   — |
| Симуляція в головному ізоляті              | 1205 мс |                   0 |
| Симуляція в `Isolate.run`                  | 1002 мс |                  10 |
| Симуляція, 4 ізоляти паралельно            |  345 мс |                   3 |

Асинхронність не прискорює самі операції, але усуває простій: через `Future.wait` 
три очікування по 500 мс перекриваються в часі.

`Isolate.run` теж не прискорює одне обчислення: час у головному ізоляті та в 
окремому приблизно однаковий. Перший запуск у головному ізоляті трохи повільніший, 
імовірно через JIT-компіляцію під час першого виклику. Виграш полягає в тому, що 
головний ізолят лишається вільним: таймер спрацював 10 разів замість 0. 
Пришвидшення дає лише поділ роботи між кількома ізолятами, які виконуються на 
різних ядрах процесора.

Зміна глобальної змінної всередині `Isolate.run` не впливає на головний ізолят: 
головний ізолят встановив лічильник у 10, а в ізоляті лічильник мав початкове 
значення 0 і став 1. Після завершення `Isolate.run` у головному ізоляті лічильник 
лишився 10. Кожен ізолят має власну пам'ять і власну копію глобальних змінних, 
ініціалізовану заново; передаються лише аргументи замикання та результат.

### Обґрунтування щодо оператора `!`, ключового слова `late` та типу `dynamic`

- Оператор `!` не використовується. Значення, які можуть бути `null`, обробляються 
  перевірками та оператором `??` (наприклад, `totals[genre] ?? _noListening` у 
  `mergeListening`).
- Тип `dynamic` не використовується. Помилки в потоках і групах операцій мають явні 
  типи: `onError: (Object error)`, 
  `ParallelWaitError<List<Track?>, List<AsyncError?>>`.
- Ключове слово `late` використано чотири рази, лише в тестах: `repository` у 
  `test/async_repository_test.dart`, а також `repository` (у двох групах) і `log` у 
  `test/repository_streams_test.dart`. Це стандартний шаблон `package:test`: змінна 
  оголошується в `group`, а присвоюється в `setUp`, щоб кожен тест отримав нове 
  сховище. Ініціалізувати її в місці оголошення не можна, бо тоді всі тести ділили 
  б один екземпляр. Тип з `?` вимагав би `!` або перевірки на `null` в кожному 
  тесті. `setUp` гарантовано виконується перед кожним тестом, тому 
  `LateInitializationError` виникнути не може.

### Залежності

Нових залежностей із `pub.dev` не додано: `dart:async`, `dart:isolate` і 
`dart:math` входять до SDK.

### Результати перевірки інструментами

```ps
> dart analyze
Analyzing lab...
No issues found!
```

```ps
> dart format .
Formatted 22 files (0 changed) in 0.14 seconds.
```

```ps
> dart test
00:00 +39: All tests passed!
```

## Лабораторна робота №2. Об’єктно-орієнтована модель предметної області

### Структура програми

Програма є консольним каталогом музичних творів, розширеним з обробки записів (Лабораторна робота 1) до повноцінної об’єктно-орієнтованої моделі предметної області (Лабораторна робота 2).

У ході реструктуризації модулі `csv_parsing.dart`, `processing.dart` та `validation.dart` було перенесено з кореня `lib/` до внутрішнього каталогу `lib/src/` відповідно до настанов [Effective Dart](https://dart.dev/effective-dart) щодо організації пакетів:

- Файли реалізації та внутрішньої логіки інкапсульовано в підкаталозі `lib/src/` (зокрема моделі — в `lib/src/models/`).
- Бібліотека [`lib/core.dart`](lib/core.dart) виступає єдиним публічним фасадом пакету, що реекспортує всі необхідні сутності та функції для зовнішніх споживачів (`bin/trad.dart` та тестів).

Оновлене дерево ієрархії проєкту:

```txt
trad/
├── bin/
│   └── trad.dart                   # Консольна демонстрація всіх можливостей моделі
├── lib/
│   ├── core.dart                   # Публічний фасад бібліотеки: експорт моделей, утиліт та звітності
│   └── src/
│       ├── csv_parsing.dart        # Низькорівневий синтаксичний розбір рядків CSV
│       ├── processing.dart         # Операції над колекціями: фільтрація, сортування, агрегація
│       ├── validation.dart         # Перевірка бізнес-правил та обмежень предметної області
│       └── models/
│           ├── identifiable.dart   # Базовий інтерфейс сутності з унікальним ідентифікатором
│           ├── mixins.dart         # Домішка Auditable з обмеженням on Identifiable
│           ├── genre.dart          # Розширене перелічення MusicGenre з полями та методами
│           ├── track.dart          # Незмінний клас-сутність Track (первинний конструктор Dart 3.13)
│           ├── album.dart          # Клас-контейнер Album (альтернативна гілка для домішки)
│           ├── audio_item.dart     # Запечатана ієрархія AudioItem з поліморфними методами
│           ├── repository.dart     # Узагальнене сховище Repository<T extends Identifiable>
│           └── extensions.dart     # Методи розширення для Duration, DateTime та Iterable<Track>
└── test/
    └── trad_test.dart              # Модульні тести для перевірки всіх компонентів моделі
```

### Обґрунтування архітектурних рішень

#### 1. Перехід до об’єктно-орієнтованої моделі

У першій лабораторній роботі сутність `Track` була анонімним іменованим записом (`typedef Track = ({...})`). У даній роботі `Track` реалізовано як незмінний (`immutable`) клас, що інкапсулює:

- Усі метадані аудіотреку у `final`-полях;
- Обчислювані властивості через геттери (`releaseYear`, `isSingle`, `leadArtist`, `formattedDuration`);
- Іменований конструктор розбору CSV `Track.fromCsv`;
- Фабричний конструктор із кешуванням екземплярів `Track.cached`;
- Фабричний конструктор для значень за замовчуванням `Track.withDefault`;
- Перевизначення `operator ==` та `hashCode` для порівняння за значенням;
- Перевизначення `toString()`.

#### 2. Первинний конструктор (Dart 3.13)

Клас `Track` реалізовано з використанням синтаксису первинного конструктора:

```dart
class Track(
  @override final String id,
  final String trackName,
  final String albumName,
  final List<String> artists,
  final DateTime releaseDate,
  final Duration duration, {
  final MusicGenre genre = MusicGenre.soundtrack,
}) extends Identifiable with Auditable { ... }
```

##### Порівняння з генеративним конструктором

1. **Обсяг коду**:
   - У традиційному Dart-класі потрібно двічі дублювати кожне поле: спочатку у списку оголошень (`final String trackName;`), а потім у списку параметрів конструктора (`Track({required this.trackName, ...})`).
   - У первинному конструкторі оголошення полів та їх ініціалізація поєднані в заголовку класу, що скорочує шаблонний код на 15–20 рядків і спрощує супровід.
2. **Поведінка**:
   - *Що не змінилося*: Поля залишаються строго типізованими та незмінними (`final`); доступ до них здійснюється однаково (`track.trackName`); клас може містити вторинні фабричні та іменовані конструктори, методи, геттери та перевантажені оператори.
   - *Що змінилося*: Вторинні конструктори зобов’язані делегувати ініціалізацію первинному конструктору (`: this(...)`); на відміну від звичайного конструктора, первинний конструктор у поточній версії компілятора не позначається ключовим словом `const`.

#### 3. Перевизначення `==` та `hashCode` (Експеримент із `Set`)

Для класу `Track` реалізовано структурне порівняння за всіма значущими полями:

- `operator ==` перевіряє рівність `id`, `trackName`, `albumName`, елементів списку `artists` через покомпонентне порівняння, `releaseDate`, `duration` та `genre`.
- `hashCode` обчислюється через `Object.hash` та `Object.hashAll(artists)`.

##### Результати експерименту

- **З перевизначеними `==` та `hashCode`**:
  При додаванні двох окремо створених об'єктів з однаковими значеннями властивостей у `Set<Track>` розмір колекції дорівнює **1**. `Set` обчислює однаковий хеш-код, потрапляє в один кошик і методом `==` підтверджує дублікат.
- **Без перевизначеного `hashCode` (лише з `==`)**:
  Розмір `Set<Track>` стає **2**. Кожен екземпляр отримує системний ідентифікаційний хеш-код від `Object.hashCode` за адресою у пам'яті. Об'єкти потрапляють у різні кошики хеш-таблиці, і оператор `==` навіть не викликається.

#### 4. Запечатана ієрархія (`sealed`) та вичерпне зіставлення зі зразком

Оголошено запечатаний базовий клас `AudioItem` із підтипами:

1. `StudioTrack` — студійний запис із зазначенням назви студії звукозапису;
2. `LiveRecording` — концертний запис із назвою локації та датою виступу;
3. `RemixTrack` — ремікс із зазначенням автора обробки та оригінальної назви;
4. `PodcastEpisode` — розмовний випуск подкасту з номером епізоду.

Кожен підтип реалізує поліморфний метод `formatSummary()`.

##### Вичерпний `switch`-вираз без `default`

Функція `describeAudioItem` аналізує тип екземпляра без гілки `default`.
Якщо додати новий підтип (наприклад, `PodcastEpisode`) і не обробити його у виразі:

```dart
String describeAudioItem(AudioItem item) {
  return switch (item) {
    StudioTrack(:final duration, :final studioName) when duration.inMinutes >= 10 => ...,
    StudioTrack(:final studioName) => ...,
    LiveRecording(:final venue) => ...,
    RemixTrack(:final remixer, :final originalTrackTitle) => ...,
  };
}
```

Компілятор Dart генерує помилку на етапі статичного аналізу:

```txt
error - The type 'AudioItem' isn't exhaustively matched by the switch cases
since it doesn't match the pattern 'PodcastEpisode()'.
Try adding a wildcard pattern or cases that match 'PodcastEpisode()'. - non_exhaustive_switch_expression
```

Це гарантує архітектурну надійність: розширення моделі новим типом не призведе до непомічених помилок у runtime.

#### 5. Домішка `Auditable` з обмеженням `on Identifiable`

Домішка `Auditable` додає сутностям функціональність формування аудит-записів (`formatAuditEntry`) та стандартизованих URN (`urn:trad:entity:$id`).

Підмішана до двох класів із принципово різних гілок предметної області:

- `Track` — конкретна одиниця аудіовідтворення;
- `Album` — реліз-контейнер для групи треків.

##### Чому успадкування тут не підходить

1. **Принцип єдиної відповідальності та семантика**: Альбом не є треком, а трек не є альбомом. Створення штучного предка (наприклад, `AuditableEntity`) для успадкування поведінки зв’язало б неспоріднені класи жорсткою ієрархією.
2. **Одинарне успадкування в Dart**: Мова Dart не підтримує множинне успадкування реалізації. Якби класи успадковували спільну поведінку через `extends BaseAuditable`, вони не змогли б успадковувати інші базові класи своєї предметної гілки (наприклад, `AudioItem`).
3. **Обмеження `on Identifiable`**: Звужує застосування домішки виключно до типів, що гарантують наявність властивості `id`, і відкриває до неї безпечний типізований доступ всередині домішки без жодних динамічних приведень типу.

#### 6. Методи розширення (Extension Methods)

Оголошено методи розширення на вбудовані типи:

- `DurationFormatting on Duration`:
  - `toMmSs()` — форматування тривалості у вигляд `m:ss` або `h:mm:ss`;
  - `toMinutesSecondsUk()` — форматування українською мовою (`29 хв 25 с`).
- `DateTimeDomainExtensions on DateTime`:
  - `toIsoDateOnly()` — формування рядка `YYYY-MM-DD`;
  - `ageInDays({DateTime? targetDate})` — розрахунок віку запису в днях.
- `TrackIterableExtensions on Iterable<Track>`:
  - `totalDuration` — сумарна тривалість усіх треків у колекції;
  - `averageDuration` — середня тривалість треку;
  - `allUniqueArtists` — множина всіх унікальних авторів у колекції.

#### 7. Узагальнене сховище `Repository<T extends Identifiable>`

Клас `Repository<T extends Identifiable>` реалізує типізоване in-memory сховище з операціями `add`, `addAll`, `findById`, `where`, `getAll`, `remove` та `clear`.

##### Що дає обмеження `<T extends Identifiable>`

1. **Типобезпека**: До сховища можна додавати лише екземпляри класів, які гарантовано мають властивість `id`. Спроба використати довільний тип викличе помилку компіляції.
2. **Прямий доступ до членів**: Компілятор дозволяє звертатися до `item.id` як до ключа внутрішньої таблиці `_items[item.id] = item` без звернення до `dynamic` або явного приведення `(item as Identifiable)`.

#### 8. Розширене перелічення `MusicGenre`

Перелічення з членами:

- Константи: `rock`, `pop`, `electronic`, `soundtrack`, `classical`;
- Поля: `final String code`, `final String displayName`, `final bool allowsExplicitLyrics`;
- Константний конструктор: `const MusicGenre({...})`;
- Методи:
  - `formatBadge()` — повертає бейдж виду `[OST] Soundtrack`;
  - `matches(String query)` — перевіряє відповідність коду або назви запиту (case-insensitive).

#### 9. Записи (`record`) та деструктуризація

Функція `computeCatalogMetrics(Iterable<Track> tracks)` повертає іменований запис:

```dart
typedef CatalogMetrics = ({
  Duration totalDuration,
  Duration averageDuration,
  int trackCount,
  Track? longestTrack,
});
```

Розбір результату здійснюється за допомогою зіставлення зі зразком та деструктуризації:

```dart
final (:totalDuration, :averageDuration, :trackCount, :longestTrack) =
    computeCatalogMetrics(validTracks);
```

#### 10. Зіставлення зі зразком з охоронцем (`when`)

У функції `describeAudioItem` та `categorizeTrackPlayback` використано охоронні умови:

```dart
String categorizeTrackPlayback(Track track) {
  return switch (track) {
    Track(:final duration) when duration.inMinutes >= 10 =>
      'Epic (${duration.inMinutes} min)',
    Track(:final duration) when duration.inSeconds < 60 =>
      'Interlude (${duration.inSeconds} sec)',
    Track(:final artists) when artists.length > 2 =>
      'Collaboration (${artists.length} artists)',
    Track() => 'Standard Track (${track.formattedDuration})',
  };
}
```

### Результати перевірки інструментами

#### 1. `dart analyze`

```ps
> dart analyze
Analyzing trad...
No issues found!
```

#### 2. `dart test`

```ps
> dart test
00:00 +21: All tests passed!
```

#### 3. `dart format`

```ps
> dart format --output=none .
Formatted 14 files (0 changed) in 0.07 seconds.
```

#### 4. `dart fix --dry-run`

```ps
> dart fix --dry-run
Computing fixes in trad (dry run)...
Nothing to fix!
```

## Лабораторна робота №1. Функції та обробка колекцій

### Структура програми

Програма складається з точки входу `bin/trad.dart` і чотирьох бібліотек у каталозі `lib/`.

| Бібліотека             | Призначення                                                                |
| ---------------------- | -------------------------------------------------------------------------- |
| `lib/csv_parsing.dart` | Низькорівневий розбір рядка CSV на список текстових полів                  |
| `lib/core.dart`        | Оголошення типу `Track`, конвертація полів на `Track`, форматування звіту  |
| `lib/validation.dart`  | Перевірка коректності значень `Track` за бізнес-правилами                  |
| `lib/processing.dart`  | Операції над колекціями: фільтрація, агрегація, сортування тощо            |

### Обґрунтування архітектури

1. Відокремлення CSV-парсеру від моделі даних (`lib/csv_parsing.dart` та `lib/core.dart`): Функція `parseCsvRow` нічого не знає
   про сутність `Track` і працює виключно на рівні синтаксису CSV (враховуючи екранування подвійних лапок, коми всередині лапок
   тощо). Якщо джерело даних зміниться або знадобиться замінити базовий парсер на сторонній чи додати підтримку інших форматів
   (TSV, JSON), змінюється лише цей окремий модуль розбору, не зачіпаючи сутність треку та формування звітів.
2. Відокремлення валідації від розбору (`lib/validation.dart`): Розбір рядка перевіряє виключно синтаксичний формат (чи має
   рядок 5 колонок, чи можливо розібрати дату та ціле число тривалості), повертаючи `null` за наявності структурних помилок.
   Валідація ж перевіряє змістовні бізнес-правила предметної області (чи назви не порожні, чи не перевищує тривалість 24 години,
   чи рік релізу перебуває в межах від 1860 року до поточного року). Такий поділ дозволяє незалежно модифікувати бізнес-правила
   без втручання в механіку парсингу.

### Обґрунтування вибору типів даних

- `Track` (`typedef Track = ({...})`) — анонімний іменований запис (record): Для цілей першої лабораторної роботи сутність є
  зручним незмінним контейнером даних без складної власної поведінки. Використання такого типу У наступній роботі дозволить
  перейти на повноцінний клас без зайвих труднощів.
- `artists: List<String>` — список рядків для авторів/виконавців треку: Список зберігає впорядкованість авторів згідно з
  вхідними даними (перший автор зазвичай є основним лід-виконавцем, подальші — запрошеними гостями чи співавторами). Колекція
  `Set<String>` використовується лише як тип поверненого значення у функції `extractUniqueArtists`, де потрібна дедуплікація
  імен.
- `releaseDate: DateTime` — дата релізу треку: На відміну від збереження дати простим рядком, тип `DateTime` забезпечує
  коректне хронологічне порівняння, зручний доступ до компонентів дати (`year`, `month`, `day`) та календарну арифметику
  різниці дат (обчислення віку треку в днях у фільтрі `releasedWithin`).
- `duration: Duration` — тривалість звучання треку: Замість збереження простого цілого числа мілісекунд `int`, тип `Duration`
  інкапсулює одиниці часу, унеможливлюючи помилки плутанини секунд і мілісекунд. Він також надає готові обчислювані геттери
  (`inMinutes`, `inSeconds`), спрощуючи форматування виводу та розрахунок сумарної і середньої тривалості.
- `Track?` як результат роботи `tryParseTrackCsvRow`: Повернення `null` у разі невідповідності кількості стовпчиків або
  неможливості конвертації дати чи тривалості дозволяє конвеєру безпечно пропустити некоректний рядок і продовжити обробку
  інших записів.
- `List<String>` як результат валідації (`validateTrack`): Функція повертає список повідомлень про всі виявлені порушення
  (порожній список свідчить про повну валідність треку). Альтернатива (викидання винятку на першому ж порушенні) не дозволила б
  побачити повну картину помилок запису за один прохід.
- `Map<String, List<Track>>` та `Map<String, Duration>`: Асоціативні масиви з назвою альбому як ключем забезпечують швидке
  групування треків за альбомами (`groupTracksByAlbum`) та подальше обчислення статистичних агрегатів (середньої та сумарної
  тривалості кожного альбому) за константний час доступу $O(1)$.
- `bool Function(Track)` (функціональний тип-предикат): Використовується як фабрика предикатів у функції вищого порядку
  `releasedWithin({required int days, DateTime? beforeDate})`. Це дає змогу гнучко конфігурувати умови фільтрації для
  стандартного методу `Iterable.where()`, замикаючи цільову дату й часовий інтервал.

### Обґрунтування щодо оператора `!`, ключового слова `late` та типу `dynamic`

Відповідно до наскрізних вимог до коду та правил захисту робіт:

1. Оператор `!` (null assertion operator / force unwrap):
   - Використання в коді: Не використовується жодного разу.
   - Обґрунтування: Усі потенційно nullable значення обробляються засобами Sound Null Safety:
     - явні перевірки на `null` (`if (track == null)`, `if (releaseDate == null || durationMs == null)`);
     - типізоване відсіювання відсутніх значень через `whereType<Track>()`;
     - оператори надання значень за замовчуванням `??` (наприклад, `targetDate = beforeDate ?? DateTime.now()`).  
     Це гарантує захист від раптових помилок під час виконання (`TypeError` або `NullThrownError`).
2. Ключове слово `late` (відкладена ініціалізація):
   - Використання в коді: Не використовується жодного разу.
   - Обґрунтування: Усі змінні, константи та структури даних ініціалізуються безпосередньо в місці оголошення або через
     параметри функцій. Відмова від `late` унеможливлює виникнення винятку `LateInitializationError` у runtime і забезпечує
     незмінність (`final`/`const`) та передбачуваність стану програми.
3. Тип `dynamic` (динамічна типізація):
   - Використання в коді: Не використовується жодного разу.
   - Обґрунтування: Усі типи даних строго задекларовані або однозначно виводяться статичним аналізатором Dart. Це гарантує
     перевірку типів на етапі компіляції (`dart analyze`) і повністю виключає помилки `NoSuchMethodError` під час виконання.
     Для забезпечення цього у файлі `analysis_options.yaml` увімкнено лінтер-правила
     `no_dynamic_casts` та `no_raw_types`.

### Обґрунтування сторонніх залежностей із `pub.dev`

- `path` (`dependencies`). Слугує для кросплатформної роботи зі шляхами до файлів.
  Обрано як офіційний пакет Dart, що коректно нівелює відмінності роздільників між ОС.
  *Примітка (ЛБ4): у ЛБ1–ЛБ3 пакет не імпортувався; використовується з ЛБ4, див. розділ «Залежності» ЛБ4.*
- `lints` (`dev_dependencies`). Підключає набір правил `package:lints/recommended.yaml` для статичного аналізу коду.
  Обрано як офіційний стандарт стилю та аналізу для консольних Dart-проєктів.
- `test` (`dev_dependencies`). Забезпечує написання й запуск модульних тестів за допомогою команди `dart test`.
  Обрано як офіційний стандарт тестування в екосистемі Dart із повною підтримкою інструментарію.

### Результат виконання `dart analyze`

```ps
> dart analyze
Analyzing trad...
No issues found!
```
