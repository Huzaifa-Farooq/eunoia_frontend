const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

/// 19:05 → "7:05 PM"
String formatClock(int hour, int minute) {
  final h = hour % 12 == 0 ? 12 : hour % 12;
  return '$h:${minute.toString().padLeft(2, '0')} ${hour >= 12 ? 'PM' : 'AM'}';
}

String formatTime(DateTime value) => formatClock(value.hour, value.minute);

/// "7 Nov" (adds the year when it is not this year).
String formatShortDate(DateTime value) {
  final sameYear = value.year == DateTime.now().year;
  return '${value.day} ${_months[value.month - 1]}${sameYear ? '' : ' ${value.year}'}';
}

/// "just now", "12 min ago", "3 h ago", "Yesterday", "5 Nov".
String formatAgo(DateTime value) {
  final diff = DateTime.now().difference(value);
  if (diff.inMinutes < 1) return 'just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes} min ago';
  if (diff.inHours < 24) return '${diff.inHours} h ago';
  if (diff.inDays == 1) return 'Yesterday';
  return formatShortDate(value);
}

/// "Sat, 7 Nov" (adds the year when it is not this year).
String formatDayDate(DateTime value) => '${_weekdays[value.weekday - 1]}, ${formatShortDate(value)}';

/// Monday = 0 … Sunday = 6 → "Every day", "Weekdays", "Mon, Wed, Fri".
String formatRepeatDays(List<int> days) {
  final set = days.toSet();
  if (set.length == 7) return 'Every day';
  if (set.length == 5 && set.containsAll(const [0, 1, 2, 3, 4])) return 'Weekdays';
  if (set.length == 2 && set.containsAll(const [5, 6])) return 'Weekends';
  return (set.toList()..sort()).map((d) => _weekdays[d]).join(', ');
}
