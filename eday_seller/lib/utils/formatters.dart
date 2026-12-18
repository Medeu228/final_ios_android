String _two(int n) => n.toString().padLeft(2, '0');

/// 14990.0 -> "14 990 ₸", 1299.5 -> "1 299.50 ₸"
String formatPrice(double value) {
  final rounded = (value * 100).round() / 100;
  final whole = rounded.truncate();
  final cents = ((rounded - whole).abs() * 100).round();

  final digits = whole.abs().toString();
  final buffer = StringBuffer(whole < 0 ? '-' : '');
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buffer.write(' ');
    buffer.write(digits[i]);
  }
  if (cents != 0) buffer.write('.${_two(cents)}');
  return '$buffer ₸';
}

/// 01.12.2026 14:05
String formatDateTime(DateTime d) =>
    '${_two(d.day)}.${_two(d.month)}.${d.year} ${_two(d.hour)}:${_two(d.minute)}';

/// "just now", "5 min ago", "3 h ago", "yesterday", "28.11.2026"
String formatRelative(DateTime d, {DateTime? now}) {
  final current = now ?? DateTime.now();
  final diff = current.difference(d);
  if (diff.inMinutes < 1) return 'just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes} min ago';
  if (diff.inHours < 24) return '${diff.inHours} h ago';
  if (diff.inDays == 1) return 'yesterday';
  return '${_two(d.day)}.${_two(d.month)}.${d.year}';
}

/// 1 -> "1 item", 3 -> "3 items"
String plural(int count, String word) => '$count $word${count == 1 ? '' : 's'}';
