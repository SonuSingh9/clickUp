/// Local storage (hive) can return `Map<dynamic, dynamic>`; normalise nested maps to `Map<String, dynamic>`.
Map<String, dynamic> deepCastJson(Object? value) {
  Object? convert(Object? v) => switch (v) {
        Map() => {for (final e in v.entries) e.key as String: convert(e.value)},
        List() => [for (final x in v) convert(x)],
        _ => v,
      };
  return convert(value) as Map<String, dynamic>;
}
