# Trad

Trad — каталог музичних треків. Каталог зберігається у файлі `tracks.json`, і з ним 
працюють дві програми: консольний застосунок `trad` (перегляд каталогу, імпорт із 
CSV, пошук в iTunes Search API) і HTTP-сервіс із маршрутами `/items`. Зміни версій 
описує `CHANGELOG.md`, а рішення кожної лабораторної роботи пояснено в окремому 
файлі (розділ «Лабораторні роботи»).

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

## Лабораторні роботи

Від останньої до першої. Звіти лежать поруч, у `docs/lab-<N>/report/`.

- [Лабораторна робота №4. Модульний застосунок: файли, мережа, тестування, HTTP-сервіс](docs/lab-4/README.md)
- [Лабораторна робота №3. Асинхронна та паралельна обробка даних](docs/lab-3/README.md)
- [Лабораторна робота №2. Об’єктно-орієнтована модель предметної області](docs/lab-2/README.md)
- [Лабораторна робота №1. Функції та обробка колекцій](docs/lab-1/README.md)
