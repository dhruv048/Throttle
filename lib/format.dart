/// Display formatting shared across screens.
library;

String formatNumber(int n) {
  final s = n.toString();
  final buf = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    final fromEnd = s.length - i;
    buf.write(s[i]);
    if (fromEnd > 1 && fromEnd % 3 == 1) buf.write(',');
  }
  return buf.toString();
}

/// Exact distance for totals: one decimal, thousands separated ("1,234.5").
String formatDistance(double km) {
  final tenths = (km * 10).round();
  return '${formatNumber(tenths ~/ 10)}.${tenths % 10}';
}

String formatKm(double km) =>
    km >= 100 ? km.round().toString() : km.toStringAsFixed(1);

/// Moving time in whole minutes, however long: "5 min", "300 min".
String formatDuration(int secs) => '${durationMinutes(secs)} min';

/// [secs] to the nearest minute; a ride under a minute still shows 1.
int durationMinutes(int secs) {
  final m = (secs / 60).round();
  return m == 0 && secs > 0 ? 1 : m;
}

String timeAgo(DateTime t, {DateTime? now}) {
  final d = (now ?? DateTime.now()).difference(t);
  if (d.inMinutes < 1) return 'Just now';
  if (d.inMinutes < 60) return '${d.inMinutes}m ago';
  if (d.inHours < 24) return '${d.inHours}h ago';
  if (d.inDays == 1) return 'Yesterday';
  if (d.inDays < 7) return '${d.inDays}d ago';
  return '${t.day}/${t.month}/${t.year}';
}

const monthNames = [
  'January', 'February', 'March', 'April', 'May', 'June', //
  'July', 'August', 'September', 'October', 'November', 'December',
];

const dayNames = [
  'Monday', 'Tuesday', 'Wednesday', 'Thursday', //
  'Friday', 'Saturday', 'Sunday',
];

/// "Oct", for month 10.
String monthShort(int month) => monthNames[month - 1].substring(0, 3);

/// "Sat", for [DateTime.saturday].
String dayShort(int weekday) => dayNames[weekday - 1].substring(0, 3);

/// "06:30".
String clockTime(DateTime t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

/// "9 Oct 2026, 06:30"
String formatRideDate(DateTime t) =>
    '${t.day} ${monthShort(t.month)} ${t.year}, ${clockTime(t)}';

/// "9 Oct 2026"
String formatDate(DateTime t) => '${t.day} ${monthShort(t.month)} ${t.year}';

/// "00:42:10"
String clock(int s) {
  final h = (s ~/ 3600).toString().padLeft(2, '0');
  final m = ((s % 3600) ~/ 60).toString().padLeft(2, '0');
  final sec = (s % 60).toString().padLeft(2, '0');
  return '$h:$m:$sec';
}

/// Hours to one decimal: "12.5".
String formatHours(int secs) => (secs / 3600).toStringAsFixed(1);

/// "1h 34m", "45m".
String hoursMinutes(int secs) {
  final h = secs ~/ 3600, m = (secs % 3600) ~/ 60;
  return h > 0 ? '${h}h ${m}m' : '${m}m';
}

/// "Bhaktapur → Nagarkot", "Around Pokhara", "To Nagarkot": where a ride
/// went, as far as its place names are known. Null if neither is.
String? placesLine(String? start, String? end) {
  if (start == null && end == null) return null;
  if (start == null) return 'To $end';
  if (end == null) return 'From $start';
  if (start == end) return 'Around $start';
  return '$start → $end';
}

/// "1 ride", "3 rides".
String plural(int n, String one, [String? many]) =>
    '$n ${n == 1 ? one : many ?? '${one}s'}';
