/// The server stores "when it happened" times (created_at, linked_at, handled_at …) in UTC
/// without a time-zone suffix. Parsing them as-is would treat them as phone-local time and
/// show them hours off (e.g. 2:25 PM instead of 7:25 PM in Pakistan).
///
/// Event and reminder times (action_date_start, scheduled_for) are already wall-clock
/// times and must NOT go through this.
DateTime? parseServerUtc(String? raw) {
  if (raw == null || raw.trim().isEmpty) return null;
  final value = raw.trim();
  final hasZone = value.endsWith('Z') || RegExp(r'[+-]\d{2}:?\d{2}$').hasMatch(value);
  return DateTime.tryParse(hasZone ? value : '${value}Z')?.toLocal();
}
