/// Money is stored as whole paise, so totals never drift.

/// Indian grouping: 12345678 paise -> "₹1,23,456.78"
String rupees(int paise) {
  final abs = paise.abs();
  var whole = '${abs ~/ 100}';
  if (whole.length > 3) {
    final head = whole.substring(0, whole.length - 3).replaceAllMapped(
        RegExp(r'\B(?=(\d{2})+$)'), (_) => ',');
    whole = '$head,${whole.substring(whole.length - 3)}';
  }
  final frac = abs % 100;
  return '${paise < 0 ? '-' : ''}₹$whole'
      '${frac == 0 ? '' : '.${frac.toString().padLeft(2, '0')}'}';
}

/// Plain number for text fields and CSV: 20050 -> "200.50"
String amountText(int paise) =>
    '${paise < 0 ? '-' : ''}${paise.abs() ~/ 100}.'
    '${(paise.abs() % 100).toString().padLeft(2, '0')}';

/// "200", "1,200.50" -> paise. Empty is 0; invalid or negative is null.
int? parseRupees(String text) {
  final t = text.replaceAll(RegExp(r'[,₹\s]'), '');
  if (t.isEmpty) return 0;
  if (!RegExp(r'^\d{1,9}(\.\d{1,2})?$').hasMatch(t)) return null;
  return (double.parse(t) * 100).round();
}

/// "16", "1.5" or "1:30" -> minutes. Invalid is null.
int? parseHours(String text) {
  final t = text.trim();
  final hm = RegExp(r'^(\d{1,5}):([0-5]\d)$').firstMatch(t);
  if (hm != null) return int.parse(hm[1]!) * 60 + int.parse(hm[2]!);
  if (!RegExp(r'^\d{1,5}(\.\d{1,2})?$').hasMatch(t)) return null;
  return (double.parse(t) * 60).round();
}

String hoursText(int minutes) => minutes % 60 == 0
    ? '${minutes ~/ 60}'
    : '${minutes ~/ 60}:${(minutes % 60).toString().padLeft(2, '0')}';
