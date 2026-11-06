import 'dart:math';

import '../timeline/timeline_service.dart';

/// Debug only. Set to e.g. 61 so every event dated TODAY starts 61 minutes from
/// now, which makes the "1 hour before" reminder fire in about a minute.
/// Leave null normally. Needs a hot restart (not hot reload) after changing.
const int? kDebugMinutesFromNow = null;

const int _firstHour = 10; // earliest placeholder time: 10:00
const int _hourChoices = 11; // up to 20:00

extension UpcomingEventTime on UpcomingEvent {
  /// PLACEHOLDER until the backend returns a real time of day.
  /// Deterministic per event id, so the time does not change between syncs.
  DateTime get scheduledAt {
    final debugMinutes = kDebugMinutesFromNow;
    final now = DateTime.now();
    final isToday = start.year == now.year && start.month == now.month && start.day == now.day;
    if (debugMinutes != null && isToday) {
      return now.add(Duration(minutes: debugMinutes));
    }

    return DateTime(start.year, start.month, start.day, start.hour);
  }
}

String formatClock(DateTime dt) {
  final hour = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
  final minute = dt.minute.toString().padLeft(2, '0');
  final period = dt.hour >= 12 ? 'PM' : 'AM';
  return '$hour:$minute $period';
}