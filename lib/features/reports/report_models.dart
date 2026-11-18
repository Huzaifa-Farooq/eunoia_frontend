import '../../core/utils/item_status.dart';

enum ReportPeriod {
  daily('Daily'),
  weekly('Weekly'),
  monthly('Monthly');

  const ReportPeriod(this.label);
  final String label;
}

/// What happened to one reminder at one time: completed, missed or pending.
enum ReminderResult {
  completed('Completed'),
  missed('Missed'),
  pending('Pending');

  const ReminderResult(this.label);
  final String label;

  static ReminderResult parse(String? raw) =>
      ReminderResult.values.firstWhere((r) => r.name == raw, orElse: () => ReminderResult.pending);
}

class ReportEvent {
  const ReportEvent({required this.id, required this.content, required this.start, required this.status});

  final int id;
  final String content;
  final DateTime start;
  final ItemStatus status;

  factory ReportEvent.fromJson(Map<String, dynamic> json) => ReportEvent(
        id: json['id'] as int,
        content: (json['content'] as String?) ?? '',
        start: DateTime.parse(json['event_start'] as String),
        status: ItemStatus.parse(json['status'] as String?),
      );
}

class ReportReminder {
  const ReportReminder({required this.reminderId, required this.title, required this.scheduledFor, required this.result});

  final int reminderId;
  final String title;
  final DateTime scheduledFor;
  final ReminderResult result;

  factory ReportReminder.fromJson(Map<String, dynamic> json) => ReportReminder(
        reminderId: json['reminder_id'] as int,
        title: (json['title'] as String?) ?? '',
        scheduledFor: DateTime.parse(json['scheduled_for'] as String),
        result: ReminderResult.parse(json['result'] as String?),
      );
}

class ReportDay {
  const ReportDay({
    required this.day,
    required this.eventsTotal,
    required this.eventsCompleted,
    required this.remindersTotal,
    required this.remindersCompleted,
  });

  final DateTime day;
  final int eventsTotal;
  final int eventsCompleted;
  final int remindersTotal;
  final int remindersCompleted;

  int get total => eventsTotal + remindersTotal;
  int get completed => eventsCompleted + remindersCompleted;

  factory ReportDay.fromJson(Map<String, dynamic> json) => ReportDay(
        day: DateTime.parse(json['day'] as String),
        eventsTotal: (json['events_total'] as int?) ?? 0,
        eventsCompleted: (json['events_completed'] as int?) ?? 0,
        remindersTotal: (json['reminders_total'] as int?) ?? 0,
        remindersCompleted: (json['reminders_completed'] as int?) ?? 0,
      );
}

class ProgressReport {
  const ProgressReport({
    required this.start,
    required this.end,
    required this.eventsTotal,
    required this.eventsCompleted,
    required this.eventsInProgress,
    required this.eventsNotStarted,
    required this.remindersTotal,
    required this.remindersCompleted,
    required this.remindersMissed,
    required this.remindersPending,
    required this.days,
    required this.events,
    required this.reminders,
  });

  final DateTime start;
  final DateTime end;
  final int eventsTotal;
  final int eventsCompleted;
  final int eventsInProgress;
  final int eventsNotStarted;
  final int remindersTotal;
  final int remindersCompleted;
  final int remindersMissed;
  final int remindersPending;
  final List<ReportDay> days;
  final List<ReportEvent> events;
  final List<ReportReminder> reminders;

  int get total => eventsTotal + remindersTotal;
  int get completed => eventsCompleted + remindersCompleted;
  bool get isEmpty => total == 0;

  factory ProgressReport.fromJson(Map<String, dynamic> json) {
    final events = json['events'] as Map<String, dynamic>;
    final reminders = json['reminders'] as Map<String, dynamic>;
    List<T> list<T>(String key, T Function(Map<String, dynamic>) f) =>
        ((json[key] as List<dynamic>?) ?? const []).map((e) => f(e as Map<String, dynamic>)).toList();
    return ProgressReport(
      start: DateTime.parse(json['start_date'] as String),
      end: DateTime.parse(json['end_date'] as String),
      eventsTotal: (events['total'] as int?) ?? 0,
      eventsCompleted: (events['completed'] as int?) ?? 0,
      eventsInProgress: (events['in_progress'] as int?) ?? 0,
      eventsNotStarted: (events['not_started'] as int?) ?? 0,
      remindersTotal: (reminders['total'] as int?) ?? 0,
      remindersCompleted: (reminders['completed'] as int?) ?? 0,
      remindersMissed: (reminders['missed'] as int?) ?? 0,
      remindersPending: (reminders['pending'] as int?) ?? 0,
      days: list('days', ReportDay.fromJson),
      events: list('event_items', ReportEvent.fromJson),
      reminders: list('reminder_items', ReportReminder.fromJson),
    );
  }
}
