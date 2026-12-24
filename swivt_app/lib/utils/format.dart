/// Translations are paused: English only. Set to true to bring back the
/// language picker on first launch and the Language row in Account.
const kTranslations = false;

/// Malawi Kwacha, whole numbers with thousands separators: `MK 12,500`.
String mk(num value) {
  final n = value.round();
  final s = n.abs().toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return '${n < 0 ? '-' : ''}MK $b';
}

String two(int n) => n.toString().padLeft(2, '0');

/// 24-hour clock, as used in Malawi: `13:05`.
String clock(DateTime t) => '${two(t.hour)}:${two(t.minute)}';

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];
const _days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

String dayMonth(DateTime t) => '${t.day} ${_months[t.month - 1]}';
String weekday(DateTime t) => _days[t.weekday - 1];

bool sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// The clock in Malawi, two hours ahead of UTC all year, wherever the phone is.
DateTime inMalawi(DateTime t) {
  final m = t.toUtc().add(const Duration(hours: 2));
  return DateTime(m.year, m.month, m.day, m.hour, m.minute);
}

/// A time from the API, in Malawi: `today, 12:30` or `Mon 3 Dec, 12:30`.
String timeLabel(DateTime t) {
  final at = inMalawi(t);
  final day = dayLabel(at, inMalawi(DateTime.now()));
  return '${day.contains(' ') ? day : day.toLowerCase()}, ${clock(at)}';
}

/// The same text starting with a capital.
String capital(String text) => text[0].toUpperCase() + text.substring(1);

/// `Today`, `Yesterday`, `Tomorrow` or `3 Dec`.
String dayLabel(DateTime t, [DateTime? now]) {
  now ??= DateTime.now();
  if (sameDay(t, now)) return 'Today';
  if (sameDay(t, now.subtract(const Duration(days: 1)))) return 'Yesterday';
  if (sameDay(t, now.add(const Duration(days: 1)))) return 'Tomorrow';
  return '${weekday(t)} ${dayMonth(t)}';
}

/// `2 min ago`, `3 h ago`, then the date.
String ago(DateTime t) {
  final d = DateTime.now().difference(t);
  if (d.inMinutes < 1) return 'Just now';
  if (d.inMinutes < 60) return '${d.inMinutes} min ago';
  if (d.inHours < 24) return '${d.inHours} h ago';
  return dayLabel(t);
}

/// `+265 99 123 4567` from the 9 digits after the country code.
String phoneFormat(String digits) {
  if (digits.length != 9) return '+265 $digits';
  return '+265 ${digits.substring(0, 2)} ${digits.substring(2, 5)} ${digits.substring(5)}';
}

String initials(String name) {
  final parts = name.trim().split(RegExp(r'\s+'));
  return parts.take(2).map((p) => p.isEmpty ? '' : p[0].toUpperCase()).join();
}
