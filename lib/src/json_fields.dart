/// Returns the field [key] of the decoded JSON object [json] as a [T].
///
/// `jsonDecode` returns `dynamic`, so every value read from its result has
/// to be converted to a concrete type explicitly. An `as` cast would throw a
/// [TypeError], which marks a bug in the program and must not be caught.
/// Malformed input is not a bug, so this function reports a missing field or
/// a value of another type as a [FormatException] that names the field.
T readJsonField<T>(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is T) {
    return value;
  }
  throw _fieldError(json, key, 'of type $T');
}

/// Returns the field [key] of the decoded JSON object [json] as a list of
/// strings.
///
/// Throws a [FormatException] if the field is missing, is not an array, or
/// holds an element that is not a string.
List<String> readJsonStringList(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is List<Object?> && value.every((element) => element is String)) {
    return value.cast<String>();
  }
  throw _fieldError(json, key, 'an array of strings');
}

/// Describes the kind of a decoded JSON [value] for error messages.
String describeJsonValue(Object? value) => switch (value) {
  null => 'null',
  bool() => 'a boolean',
  int() => 'an integer',
  num() => 'a fractional number',
  String() => 'a string',
  List<Object?>() => 'an array',
  Map<String, Object?>() => 'an object',
  _ => 'a value that JSON cannot represent',
};

/// Creates the error for the field [key] of [json], which should be
/// [expected].
FormatException _fieldError(
  Map<String, Object?> json,
  String key,
  String expected,
) {
  if (!json.containsKey(key)) {
    return FormatException('Field "$key" is missing', json);
  }
  return FormatException(
    'Field "$key" must be $expected, found ${describeJsonValue(json[key])}',
    json,
  );
}
