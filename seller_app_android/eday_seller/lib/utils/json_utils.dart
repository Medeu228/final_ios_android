/// PostgreSQL NUMERIC comes from node-pg as a STRING ("14990.00"),
/// but numbers inside json_build_object come as real numbers.
/// These helpers accept both, so a type change never crashes the app.
double parseDouble(Object? value) {
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value) ?? 0;
  return 0;
}

int parseInt(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value) ?? 0;
  return 0;
}

/// Server sends UTC ISO strings ("2026-12-01T10:15:00.000Z") -> local time.
DateTime parseDate(Object? value) {
  if (value is String) {
    final parsed = DateTime.tryParse(value);
    if (parsed != null) return parsed.toLocal();
  }
  return DateTime.fromMillisecondsSinceEpoch(0);
}
