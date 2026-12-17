// Tolerant readers for decoded JSON. The API is stable, but a client that
// crashes on a number sent as a string (or on a new field) is worse than one
// that falls back to a sensible default.

/// An `int` from an int, a whole double or a numeric string; otherwise null.
int? readInt(Object? value) {
  if (value is int) return value;
  if (value is double) return value.isFinite ? value.toInt() : null;
  if (value is String) return int.tryParse(value.trim());
  return null;
}

/// A string from a string, number or bool; otherwise null.
String? readString(Object? value) {
  if (value is String) return value;
  if (value is num || value is bool) return value.toString();
  return null;
}

/// A non-empty string, or null.
String? readNonEmptyString(Object? value) {
  final text = readString(value);
  return text == null || text.isEmpty ? null : text;
}

/// A bool from a bool, 0/1 or "true"/"false"/"1"/"0"; otherwise [fallback].
bool readBool(Object? value, {bool fallback = false}) {
  if (value is bool) return value;
  if (value is num) return value != 0;
  if (value is String) {
    switch (value.trim().toLowerCase()) {
      case 'true':
      case '1':
        return true;
      case 'false':
      case '0':
        return false;
    }
  }
  return fallback;
}

/// A JSON object as `Map<String, Object?>`, or null when [value] is not a map.
Map<String, Object?>? readMap(Object? value) {
  if (value is Map<String, Object?>) return value;
  if (value is Map) {
    return value.map((key, item) => MapEntry(key.toString(), item));
  }
  return null;
}

/// A JSON array, or an empty list when [value] is not a list.
List<Object?> readList(Object? value) =>
    value is List ? value.cast<Object?>() : const <Object?>[];

/// The JSON objects inside [value], skipping anything that is not an object.
Iterable<Map<String, Object?>> readObjects(Object? value) =>
    readList(value).map(readMap).whereType<Map<String, Object?>>();
