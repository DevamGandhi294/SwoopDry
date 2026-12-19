/// ₹ with Indian digit grouping: 123456 -> ₹1,23,456
String rupees(num? value) {
  if (value == null) return '—';
  final v = value.round();
  final neg = v < 0;
  var s = v.abs().toString();
  if (s.length > 3) {
    final last3 = s.substring(s.length - 3);
    var rest = s.substring(0, s.length - 3);
    final parts = <String>[];
    while (rest.length > 2) {
      parts.insert(0, rest.substring(rest.length - 2));
      rest = rest.substring(0, rest.length - 2);
    }
    if (rest.isNotEmpty) parts.insert(0, rest);
    s = '${parts.join(',')},$last3';
  }
  return '${neg ? '−' : ''}₹$s';
}

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const _days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

String timeOfDay(DateTime d) {
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  final m = d.minute.toString().padLeft(2, '0');
  return '$h:$m ${d.hour < 12 ? 'AM' : 'PM'}';
}

String shortDate(DateTime d) => '${d.day} ${_months[d.month - 1]}';
String longDate(DateTime d) => '${_days[d.weekday - 1]} ${d.day} ${_months[d.month - 1]}';

bool sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

/// "Today, 2:30 PM", "Yesterday, 9:05 AM" or "17 Dec, 9:05 AM".
String when(DateTime? d) {
  if (d == null) return '—';
  final now = DateTime.now();
  if (sameDay(d, now)) return 'Today, ${timeOfDay(d)}';
  if (sameDay(d, now.subtract(const Duration(days: 1)))) return 'Yesterday, ${timeOfDay(d)}';
  return '${shortDate(d)}, ${timeOfDay(d)}';
}

/// "12 min ago", "3 h ago", "2 days ago".
String ago(DateTime? d) {
  if (d == null) return '—';
  final diff = DateTime.now().difference(d);
  if (diff.inMinutes < 1) return 'just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes} min ago';
  if (diff.inHours < 24) return '${diff.inHours} h ago';
  final days = diff.inDays;
  return days == 1 ? '1 day ago' : '$days days ago';
}

/// "+91 98200 12345" from "9820012345" or "+919820012345".
String phone(String? p) {
  if (p == null || p.isEmpty) return '—';
  final digits = p.replaceAll(RegExp(r'\D'), '');
  final ten = digits.length >= 10 ? digits.substring(digits.length - 10) : digits;
  if (ten.length != 10) return p;
  return '+91 ${ten.substring(0, 5)} ${ten.substring(5)}';
}

/// "09:00" -> "9 AM", "21:30" -> "9:30 PM".
String hhmm(String? s) {
  if (s == null || !s.contains(':')) return s ?? '—';
  final p = s.split(':');
  final h = int.tryParse(p[0]) ?? 0;
  final m = int.tryParse(p[1]) ?? 0;
  final h12 = h % 12 == 0 ? 12 : h % 12;
  return '$h12${m == 0 ? '' : ':${m.toString().padLeft(2, '0')}'} ${h < 12 ? 'AM' : 'PM'}';
}

String hourLabel(int h) => hhmm('${h.toString().padLeft(2, '0')}:00');
