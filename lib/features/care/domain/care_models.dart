import '../../../core/utils/server_time.dart';
import '../../timeline/timeline_service.dart';

/// Status of one reminder on one day.
enum OccurrenceStatus {
  upcoming,
  due,
  snoozed,
  done,
  missed;

  static OccurrenceStatus parse(String? raw) =>
      OccurrenceStatus.values.firstWhere((s) => s.name == raw, orElse: () => OccurrenceStatus.upcoming);
}

/// e.g. "Blood pressure tablet, today 7:00 PM, missed".
class ReminderOccurrence {
  const ReminderOccurrence({
    required this.reminderId,
    required this.title,
    required this.details,
    required this.scheduledFor,
    required this.status,
    required this.requiresConfirmation,
    required this.hasVoice,
    required this.createdByName,
    required this.respondedAt,
    this.snoozedUntil,
  });

  final int reminderId;
  final String title;
  final String? details;

  /// Wall-clock time on the patient's phone (not UTC).
  final DateTime scheduledFor;
  final OccurrenceStatus status;
  final bool requiresConfirmation;
  final bool hasVoice;
  final String? createdByName;
  final DateTime? respondedAt;

  /// When a snoozed reminder rings again (wall-clock, like [scheduledFor]).
  final DateTime? snoozedUntil;

  bool get isDone => status == OccurrenceStatus.done;

  /// Done-ness belongs to this day only; tomorrow's occurrence starts fresh.
  /// A missed one can still be marked done.
  bool get canMarkDone => requiresConfirmation && !isDone;

  bool get canSnooze => requiresConfirmation && (status == OccurrenceStatus.due || status == OccurrenceStatus.snoozed);

  ReminderOccurrence copyWith({OccurrenceStatus? status, DateTime? respondedAt}) {
    return ReminderOccurrence(
      reminderId: reminderId,
      title: title,
      details: details,
      scheduledFor: scheduledFor,
      status: status ?? this.status,
      requiresConfirmation: requiresConfirmation,
      hasVoice: hasVoice,
      createdByName: createdByName,
      respondedAt: respondedAt ?? this.respondedAt,
      snoozedUntil: snoozedUntil,
    );
  }

  factory ReminderOccurrence.fromJson(Map<String, dynamic> json) {
    return ReminderOccurrence(
      reminderId: json['reminder_id'] as int,
      title: (json['title'] as String?) ?? '',
      details: json['details'] as String?,
      scheduledFor: DateTime.parse(json['scheduled_for'] as String),
      status: OccurrenceStatus.parse(json['status'] as String?),
      requiresConfirmation: (json['requires_confirmation'] as bool?) ?? true,
      hasVoice: (json['has_voice'] as bool?) ?? false,
      createdByName: json['created_by_name'] as String?,
      respondedAt: DateTime.tryParse((json['responded_at'] as String?) ?? ''),
      snoozedUntil: DateTime.tryParse((json['snoozed_until'] as String?) ?? ''),
    );
  }
}

/// A reminder as set up by a caretaker: repeating on [repeatDays], or once on [scheduledDate].
class CareReminder {
  const CareReminder({
    required this.id,
    required this.patientId,
    this.createdById,
    this.createdByName,
    required this.title,
    required this.details,
    required this.hour,
    required this.minute,
    required this.repeatDays,
    this.scheduledDate,
    required this.requiresConfirmation,
    required this.alertIfMissed,
    required this.alertAfterMinutes,
  });

  final int id;
  final int patientId;

  /// Who set it up: the patient themselves or one of their caretakers.
  final int? createdById;
  final String? createdByName;
  final String title;
  final String? details;
  final int hour;
  final int minute;

  /// Monday = 0 … Sunday = 6.
  final List<int> repeatDays;

  /// Set for a one-time reminder (date only; the time is [hour]:[minute]).
  final DateTime? scheduledDate;
  bool get isOneTime => scheduledDate != null;
  final bool requiresConfirmation;
  final bool alertIfMissed;
  final int alertAfterMinutes;

  factory CareReminder.fromJson(Map<String, dynamic> json) {
    final parts = (json['time_of_day'] as String).split(':');
    return CareReminder(
      id: json['id'] as int,
      patientId: json['patient_id'] as int,
      createdById: json['created_by_id'] as int?,
      createdByName: json['created_by_name'] as String?,
      title: (json['title'] as String?) ?? '',
      details: json['details'] as String?,
      hour: int.parse(parts[0]),
      minute: int.parse(parts[1]),
      repeatDays: ((json['repeat_days'] as List<dynamic>?) ?? const []).map((d) => d as int).toList(),
      scheduledDate: json['scheduled_date'] == null ? null : DateTime.parse(json['scheduled_date'] as String),
      requiresConfirmation: (json['requires_confirmation'] as bool?) ?? true,
      alertIfMissed: (json['alert_if_missed'] as bool?) ?? true,
      alertAfterMinutes: (json['alert_after_minutes'] as int?) ?? 30,
    );
  }
}

/// Something a caretaker should know about.
class CareAlert {
  const CareAlert({
    required this.id,
    required this.patientId,
    required this.type,
    required this.message,
    required this.createdAt,
    required this.handledAt,
  });

  final int id;
  final int patientId;

  /// "missed_reminder" or "help_requested".
  final String type;
  final String message;
  final DateTime createdAt;
  final DateTime? handledAt;

  bool get isOpen => handledAt == null;
  bool get isHelp => type == 'help_requested';

  factory CareAlert.fromJson(Map<String, dynamic> json) {
    return CareAlert(
      id: json['id'] as int,
      patientId: json['patient_id'] as int,
      type: (json['alert_type'] as String?) ?? 'missed_reminder',
      message: (json['message'] as String?) ?? '',
      createdAt: parseServerUtc(json['created_at'] as String?) ?? DateTime.now(),
      handledAt: parseServerUtc(json['handled_at'] as String?),
    );
  }
}

/// Everything on a patient's Overview tab.
class PatientOverview {
  const PatientOverview({
    required this.patientId,
    required this.name,
    required this.relationshipType,
    required this.lastActiveAt,
    required this.remindersTotal,
    required this.remindersDone,
    required this.todayReminders,
    required this.openAlerts,
    required this.latestAlerts,
    required this.recentMemories,
  });

  final int patientId;
  final String name;
  final String? relationshipType;
  final DateTime? lastActiveAt;
  final int remindersTotal;
  final int remindersDone;
  final List<ReminderOccurrence> todayReminders;
  final int openAlerts;
  final List<CareAlert> latestAlerts;
  final List<MemoryEntry> recentMemories;

  factory PatientOverview.fromJson(Map<String, dynamic> json) {
    List<T> list<T>(String key, T Function(Map<String, dynamic>) f) =>
        ((json[key] as List<dynamic>?) ?? const []).map((e) => f(e as Map<String, dynamic>)).toList();

    return PatientOverview(
      patientId: json['patient_id'] as int,
      name: (json['name'] as String?) ?? '',
      relationshipType: json['relationship_type'] as String?,
      lastActiveAt: parseServerUtc(json['last_active_at'] as String?),
      remindersTotal: (json['reminders_total'] as int?) ?? 0,
      remindersDone: (json['reminders_done'] as int?) ?? 0,
      todayReminders: list('today_reminders', ReminderOccurrence.fromJson),
      openAlerts: (json['open_alerts'] as int?) ?? 0,
      latestAlerts: list('latest_alerts', CareAlert.fromJson),
      recentMemories: list('recent_memories', MemoryEntry.fromJson),
    );
  }
}
