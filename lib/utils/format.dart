const _months = [
  'January', 'February', 'March', 'April', 'May', 'June',
  'July', 'August', 'September', 'October', 'November', 'December'
];
const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

String two(int n) => n.toString().padLeft(2, '0');

/// Database date key: YYYY-MM-DD in local time.
String dayKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${two(d.month)}-${two(d.day)}';

DateTime parseDayKey(String key) {
  final p = key.split('-').map(int.parse).toList();
  return DateTime(p[0], p[1], p[2]);
}

String monthName(int month) => _months[month - 1];
String monthShort(int month) => _months[month - 1].substring(0, 3);
String weekdayShort(DateTime d) => _weekdays[d.weekday - 1];

/// "Thu, 31 Dec 2026"
String prettyDate(DateTime d) =>
    '${weekdayShort(d)}, ${d.day} ${monthShort(d.month)} ${d.year}';

/// 24-hour "09:05"
String clock(DateTime d) => '${two(d.hour)}:${two(d.minute)}';

/// "08:15:42"
String hms(int seconds) =>
    '${two(seconds ~/ 3600)}:${two(seconds % 3600 ~/ 60)}:${two(seconds % 60)}';

/// "8h 15m"
String hm(int seconds) => '${seconds ~/ 3600}h ${two(seconds % 3600 ~/ 60)}m';
