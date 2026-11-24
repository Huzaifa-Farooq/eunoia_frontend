import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show TimeOfDay;
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../auth/auth_service.dart';
import '../care/care_service.dart';
import '../care/domain/care_models.dart';
import '../timeline/timeline_service.dart';
import 'event_time.dart';

class _PlannedNotification {
  const _PlannedNotification({
    required this.id,
    required this.fireAt,
    required this.title,
    required this.body,
    required this.isReminder,
    this.isCare = false,
    this.payload = UpcomingNotificationService.upcomingPayload,
  });

  final int id;
  final DateTime fireAt;
  final String title;
  final String body;
  final bool isReminder; // true = "1 hour before", false = morning summary
  final bool isCare; // a care reminder (medicine etc.): rings like an alarm
  final String payload;
}

/// Schedules local notifications: a morning summary per day with events,
/// one reminder an hour before each dated event, and an alarm for every care reminder.
class UpcomingNotificationService {
  UpcomingNotificationService._();
  static final UpcomingNotificationService instance = UpcomingNotificationService._();

  static const int horizonDays = 30;
  static const Duration reminderLead = Duration(hours: 1);
  static const int _maxScheduled = 60; // iOS keeps at most 64 pending notifications

  // Notification ids: digests 1000..1029, reminders 2000000 + event id,
  // care reminders 300000000 + reminder id * 1000 + day of year (one id per occurrence).
  static const int _digestBase = 1000;
  static const int _reminderBase = 2000000;
  static const int _careBase = 300000000;
  static const int careHorizonDays = 7;

  static const String upcomingPayload = 'upcoming';
  static const String _carePayloadPrefix = 'care:';
  static const int _testId = 999;
  static const int _scheduledTestId = 998;

  static const String _digestChannelId = 'daily_upcoming';
  static const String _digestChannelName = 'Daily reminders';
  static const String _reminderChannelId = 'event_reminders';
  static const String _reminderChannelName = 'Event reminders';
  static const String _careChannelId = 'care_reminders';
  static const String _careChannelName = 'Care reminders';

  static const String _prefDaily = 'daily_reminder_enabled';
  static const String _prefBefore = 'before_reminder_enabled';
  static const String _prefHour = 'daily_reminder_hour';
  static const String _prefMinute = 'daily_reminder_minute';
  static const String _prefPermissionAsked = 'notification_permission_asked';

  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  final TimelineService _timeline = TimelineService();
  final CareService _care = CareService();
  final StreamController<String> _taps = StreamController<String>.broadcast();

  bool _initialized = false;
  bool _syncing = false;
  bool _syncAgain = false;
  AuthTokens? _syncTokens; // whose reminders the next sync run is for
  int _session = 0; // goes up on logout, so a sync still running for the old user stops
  bool _launchChecked = false;
  int? _conversationId;

  Stream<String> get taps => _taps.stream;

  /// Notifications are only wired up on phones; web/desktop builds do nothing.
  bool get isSupported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  Future<void> init() async {
    if (_initialized || !isSupported) return;
    tzdata.initializeTimeZones();

    const settings = InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      iOS: DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      ),
    );
    await _plugin.initialize(
      settings: settings,
      onDidReceiveNotificationResponse: (response) {
        final payload = response.payload;
        if (payload != null) _taps.add(payload);
      },
    );
    _initialized = true;
  }

  /// Payload of the notification that launched the app (if any), returned once.
  Future<String?> consumeLaunchPayload() async {
    if (!isSupported || _launchChecked) return null;
    _launchChecked = true;
    await init();
    final details = await _plugin.getNotificationAppLaunchDetails();
    if (details?.didNotificationLaunchApp ?? false) {
      return details!.notificationResponse?.payload;
    }
    return null;
  }

  /// Whether notifications are allowed right now. Never shows a prompt.
  Future<bool> hasPermission() async {
    if (!isSupported) return false;
    await init();
    final android = _plugin
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    if (android != null) {
      return await android.areNotificationsEnabled() ?? true;
    }
    final ios = _plugin
        .resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
    final options = await ios?.checkPermissions();
    return options?.isEnabled ?? false;
  }

  /// Asks for permission once per install (e.g. right after sign-in).
  /// After that the prompt is only shown when the user switches a reminder on.
  Future<bool> requestPermissionOnce() async {
    if (!isSupported) return false;
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_prefPermissionAsked) ?? false) {
      return hasPermission();
    }
    // Save first so a crash or app switch during the prompt cannot cause a second ask.
    await prefs.setBool(_prefPermissionAsked, true);
    return requestPermission();
  }

  /// Shows the system prompt. Only call this from a user action or [requestPermissionOnce];
  /// calling it on every resume makes Android 13+ loop (prompt → resume → prompt …).
  Future<bool> requestPermission() async {
    if (!isSupported) return false;
    await init();
    final android = _plugin
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    final ios = _plugin
        .resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
    final androidGranted = await android?.requestNotificationsPermission();
    final iosGranted = await ios?.requestPermissions(alert: true, badge: true, sound: true);

    // On Android < 13 there is no runtime notification permission, so
    // requestNotificationsPermission() can return null even when notifications
    // are enabled for the app.
    if (android != null) {
      if (androidGranted != null) return androidGranted;
      final androidEnabled = await android.areNotificationsEnabled();
      return androidEnabled ?? true;
    }

    return iosGranted ?? false;
  }

  // ------------------------------------------------------------- settings
  Future<bool> isDailyEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_prefDaily) ?? true;
  }

  Future<bool> isBeforeEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_prefBefore) ?? true;
  }

  Future<TimeOfDay> reminderTime() async {
    final prefs = await SharedPreferences.getInstance();
    return TimeOfDay(
      hour: prefs.getInt(_prefHour) ?? 8,
      minute: prefs.getInt(_prefMinute) ?? 0,
    );
  }

  Future<void> saveSettings({
    required bool daily,
    required bool before,
    required TimeOfDay time,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefDaily, daily);
    await prefs.setBool(_prefBefore, before);
    await prefs.setInt(_prefHour, time.hour);
    await prefs.setInt(_prefMinute, time.minute);
  }

  // ----------------------------------------------------------------- sync
  Future<int> ensureConversationOnce(AuthTokens tokens) async {
    _conversationId ??= await _timeline.ensureConversation(accessToken: tokens.accessToken);
    return _conversationId!;
  }

  /// Safe to call often: overlapping calls are merged into one extra run.
  Future<void> sync(AuthTokens tokens, {int? conversationId}) async {
    if (!isSupported) return;
    if (conversationId != null) {
      _conversationId = conversationId;
    }
    _syncTokens = tokens; // a merged re-run is for the latest caller, never an earlier user
    if (_syncing) {
      _syncAgain = true;
      return;
    }
    _syncing = true;
    try {
      do {
        _syncAgain = false;
        final current = _syncTokens;
        if (current == null) break; // logged out meanwhile
        try {
          await _syncOnce(current, _session);
        } catch (e, st) {
          debugPrint('Notification sync failed: $e\n$st');
        }
      } while (_syncAgain);
    } finally {
      _syncing = false;
    }
  }

  Future<void> _syncOnce(AuthTokens tokens, int session) async {
    // After a logout this run belongs to the previous user: it must not touch the device again.
    bool stale() => session != _session;

    await init();

    final daily = await isDailyEnabled();
    final before = await isBeforeEnabled();

    // Only check here. sync() runs on every resume, and asking from here would
    // open the system prompt again each time the app comes back (Android 13+).
    final granted = await hasPermission();
    if (!granted) {
      debugPrint('[notifications] permission not granted; skipping schedule sync.');
      if (stale()) return;
      await _plugin.cancelAll();
      return;
    }

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final last = DateTime(today.year, today.month, today.day + horizonDays - 1);

    // Care reminders are always scheduled: the memory toggles in Settings don't turn them off.
    // If they can't be fetched, keep the alarms already set rather than cancelling them.
    List<_PlannedNotification> care;
    var careFailed = false;
    try {
      care = await _planCareReminders(tokens, now);
    } catch (e) {
      debugPrint('[notifications] could not load care reminders: $e');
      care = const [];
      careFailed = true;
    }

    var events = <UpcomingEvent>[];
    if (daily || before) {
      _conversationId ??= await _timeline.ensureConversation(accessToken: tokens.accessToken);
      events = await _timeline.getUpcoming(
        accessToken: tokens.accessToken,
        conversationId: _conversationId!,
        from: today,
        to: last,
      );
    }
    if (stale()) return;
    events.sort((a, b) => a.scheduledAt.compareTo(b.scheduledAt));
    for (final event in events) {
      debugPrint(
        '[notifications] upcoming event '
        'id=${event.id} '
        'start=${event.start.toIso8601String()} '
        'scheduledAt=${event.scheduledAt.toIso8601String()} '
        'isRange=${event.isRange} '
        'content="${event.content}"',
      );
    }

    final plan = <_PlannedNotification>[];

    // 1) Morning summary: one per day that has events.
    if (daily) {
      final time = await reminderTime();
      final byOffset = <int, List<UpcomingEvent>>{};
      for (final event in events) {
        final offset = _dayOffset(today, event.start);
        if (offset < 0 || offset >= horizonDays) continue;
        byOffset.putIfAbsent(offset, () => []).add(event);
      }

      byOffset.forEach((offset, dayEvents) {
        final fireAt = DateTime(
          today.year, today.month, today.day + offset, time.hour, time.minute,
        );
        if (!fireAt.isAfter(now)) return; // that morning's time has already passed
        plan.add(_digest(offset, fireAt, dayEvents));
      });
    }

    // 2) One notification an hour before each dated event.
    if (before) {
      for (final event in events) {
        if (event.isRange) continue; // a month or a trip has no point in time
        final startsAt = event.scheduledAt;
        final fireAt = startsAt.subtract(reminderLead);
        if (!fireAt.isAfter(now)) continue;
        plan.add(
          _PlannedNotification(
            id: _reminderBase + event.id,
            fireAt: fireAt,
            title: 'Coming up in 1 hour',
            body: '${formatClock(startsAt)} · ${_clean(event)}',
            isReminder: true,
          ),
        );
      }
    }

    // Care alarms first, then the soonest memory notifications (iOS pending limit),
    // then make the device match the plan.
    care.sort((a, b) => a.fireAt.compareTo(b.fireAt));
    plan.sort((a, b) => a.fireAt.compareTo(b.fireAt));
    final chosenCare = care.take(_maxScheduled).toList();
    final chosen = [...chosenCare, ...plan.take(_maxScheduled - chosenCare.length)];
    _logScheduledNotifications(chosen: chosen, totalPlanned: plan.length + care.length);
    final keep = chosen.map((p) => p.id).toSet();

    // Never cancel a notification that is on screen (e.g. an alarm ringing right now): the
    // plugin can still list it as pending after it fired. It is cleared when marked done.
    final showing = await _showingIds();
    final pendingNow = await _plugin.pendingNotificationRequests();
    for (final pending in pendingNow) {
      if (stale()) return;
      if (pending.id == _scheduledTestId) continue; // leave the manual test alone
      if (showing.contains(pending.id)) continue;
      if (careFailed && _isCareId(pending.id)) continue; // offline: keep the alarms we have
      if (!keep.contains(pending.id)) await _plugin.cancel(id: pending.id);
    }
    for (final item in chosen) {
      if (stale()) return;
      await _schedule(item);
    }
  }

  _PlannedNotification _digest(int offset, DateTime fireAt, List<UpcomingEvent> events) {
    final title = events.length == 1
        ? 'You have 1 memory for today'
        : 'You have ${events.length} memories for today';

    final lines = events.take(5).map(_digestLine).toList();
    var body = events.length == 1 ? lines.first : lines.map((l) => '• $l').join('\n');
    if (events.length > lines.length) {
      body += '\n+${events.length - lines.length} more';
    }

    return _PlannedNotification(
      id: _digestBase + offset,
      fireAt: fireAt,
      title: title,
      body: body,
      isReminder: false,
    );
  }

  Future<void> _schedule(_PlannedNotification n) async {
    // Try exact timing first for better reliability under Doze; if Android
    // blocks exact alarms, gracefully fall back to inexact scheduling.
    final when = tz.TZDateTime.from(n.fireAt, tz.UTC);
    try {
      await _plugin.zonedSchedule(
        id: n.id,
        title: n.title,
        body: n.body,
        scheduledDate: when,
        notificationDetails: _detailsFor(n),
        // Care reminders are real alarm-clock alarms: phone battery savers (e.g. HiOS) hold back or
        // delay normal app alarms while the screen is off, but always deliver alarm clocks on time.
        androidScheduleMode: n.isCare ? AndroidScheduleMode.alarmClock : AndroidScheduleMode.exactAllowWhileIdle,
        payload: n.payload,
      );
    } on PlatformException catch (e) {
      final code = e.code.toLowerCase();
      final message = (e.message ?? '').toLowerCase();
      final exactDenied =
          code.contains('exact') || message.contains('exact') || message.contains('alarm');
      if (!exactDenied) rethrow;

      debugPrint(
        '[notifications] exact alarm denied for id=${n.id}; '
        'falling back to inexactAllowWhileIdle. code=${e.code} message=${e.message}',
      );

      await _plugin.zonedSchedule(
        id: n.id,
        title: n.title,
        body: n.body,
        scheduledDate: when,
        notificationDetails: _detailsFor(n),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        payload: n.payload,
      );
    }
  }

  void _logScheduledNotifications({
    required List<_PlannedNotification> chosen,
    required int totalPlanned,
  }) {
    final dropped = totalPlanned - chosen.length;
    debugPrint(
      '[notifications] sync prepared $totalPlanned notifications, '
      'scheduling ${chosen.length}${dropped > 0 ? ', dropped $dropped due to limit $_maxScheduled' : ''}.',
    );

    for (final item in chosen) {
      final kind = item.isCare ? 'care-reminder' : item.isReminder ? 'event-reminder' : 'morning-summary';
      final body = item.body.replaceAll('\n', ' | ');
      debugPrint(
        '[notifications] set $kind '
        'id=${item.id} '
        'fireAt=${item.fireAt.toIso8601String()} '
        'title="${item.title}" '
        'body="$body"',
      );
    }
  }

  // ------------------------------------------------------- care reminders
  /// One alarm per care reminder occurrence for the next [careHorizonDays] days.
  /// Today's occurrence follows the server's status for today: nothing if it is already
  /// done or missed, the snooze time if it was snoozed. Other days always start fresh.
  Future<List<_PlannedNotification>> _planCareReminders(AuthTokens tokens, DateTime now) async {
    final results = await Future.wait([
      _care.listReminders(accessToken: tokens.accessToken),
      _care.getSchedule(accessToken: tokens.accessToken),
    ]);
    final reminders = results[0] as List<CareReminder>;
    final todays = results[1] as List<ReminderOccurrence>;
    final today = DateTime(now.year, now.month, now.day);

    final plan = <_PlannedNotification>[];
    for (final reminder in reminders) {
      for (var offset = 0; offset < careHorizonDays; offset++) {
        final day = DateTime(today.year, today.month, today.day + offset);
        if (reminder.isOneTime) {
          final on = reminder.scheduledDate!;
          if (on.year != day.year || on.month != day.month || on.day != day.day) continue;
        } else if (!reminder.repeatDays.contains(day.weekday - 1)) {
          continue; // Monday = 0
        }
        final scheduledFor = DateTime(day.year, day.month, day.day, reminder.hour, reminder.minute);
        var fireAt = scheduledFor;

        if (offset == 0) {
          final occurrence = todays
              .where((o) => o.reminderId == reminder.id && o.scheduledFor == scheduledFor)
              .firstOrNull;
          if (occurrence == null) continue; // e.g. added after today's time had passed
          if (occurrence.status == OccurrenceStatus.done || occurrence.status == OccurrenceStatus.missed) continue;
          if (occurrence.status == OccurrenceStatus.snoozed && occurrence.snoozedUntil != null) {
            fireAt = occurrence.snoozedUntil!;
          }
        }
        if (!fireAt.isAfter(now)) continue;

        final details = (reminder.details ?? '').trim();
        plan.add(
          _PlannedNotification(
            id: careNotificationId(reminder.id, scheduledFor),
            fireAt: fireAt,
            title: reminder.title,
            body: details.isEmpty
                ? '${formatClock(scheduledFor)} · Tap to open and mark it as done'
                : '${formatClock(scheduledFor)} · $details',
            isReminder: true,
            isCare: true,
            payload: carePayload(reminder.id, scheduledFor),
          ),
        );
      }
    }
    return plan;
  }

  /// Stable id for one occurrence, so a snooze replaces that day's alarm.
  static int careNotificationId(int reminderId, DateTime scheduledFor) {
    final dayOfYear = DateTime.utc(scheduledFor.year, scheduledFor.month, scheduledFor.day)
        .difference(DateTime.utc(scheduledFor.year))
        .inDays;
    return _careBase + reminderId * 1000 + dayOfYear;
  }

  static bool _isCareId(int id) => id >= _careBase;

  Future<Set<int>> _showingIds() async {
    try {
      return {for (final n in await _plugin.getActiveNotifications()) if (n.id != null) n.id!};
    } catch (_) {
      return const {};
    }
  }

  /// Reverse of [careNotificationId]: which reminder, and on which day (this year, or last
  /// year for a late-December alarm seen in early January).
  static ({int reminderId, DateTime day}) careOccurrenceFromId(int id, {DateTime? now}) {
    final rest = id - _careBase;
    final today = now ?? DateTime.now();
    var day = DateTime(today.year, 1, 1 + rest % 1000);
    if (day.isAfter(today.add(const Duration(days: 1)))) day = DateTime(today.year - 1, 1, 1 + rest % 1000);
    return (reminderId: rest ~/ 1000, day: day);
  }

  static String carePayload(int reminderId, DateTime scheduledFor) =>
      '$_carePayloadPrefix$reminderId|${scheduledFor.toIso8601String()}';

  /// Reads a payload made by [carePayload]; null for any other notification.
  static ({int reminderId, DateTime scheduledFor})? parseCarePayload(String? payload) {
    if (payload == null || !payload.startsWith(_carePayloadPrefix)) return null;
    final parts = payload.substring(_carePayloadPrefix.length).split('|');
    if (parts.length != 2) return null;
    final id = int.tryParse(parts[0]);
    final at = DateTime.tryParse(parts[1]);
    if (id == null || at == null) return null;
    return (reminderId: id, scheduledFor: at);
  }

  /// Care reminder alarms showing right now (e.g. one just opened the app over the lock screen
  /// without being tapped), newest day first, so the app can show the reminder screen.
  /// Read from the notification id (some phones don't return the payload of active notifications).
  Future<List<({int reminderId, DateTime day})>> ringingCareReminders() async {
    if (!isSupported) return const [];
    await init();
    try {
      final active = await _plugin.getActiveNotifications();
      final ringing = [
        for (final n in active)
          if (n.id != null && _isCareId(n.id!)) careOccurrenceFromId(n.id!),
      ];
      ringing.sort((a, b) => b.day.compareTo(a.day));
      return ringing;
    } catch (e) {
      debugPrint('[notifications] could not read active notifications: $e');
      return const [];
    }
  }

  /// Removes the alarm for one occurrence (ringing or still pending), e.g. once it is marked done.
  Future<void> cancelCareReminder(int reminderId, DateTime scheduledFor) async {
    if (!isSupported) return;
    await init();
    await _plugin.cancel(id: careNotificationId(reminderId, scheduledFor));
  }

  NotificationDetails _detailsFor(_PlannedNotification n) {
    if (!n.isCare) return _details(n.body, reminder: n.isReminder);
    return NotificationDetails(
      android: AndroidNotificationDetails(
        _careChannelId,
        _careChannelName,
        channelDescription: 'Medicines and other reminders set by you or your caretaker. Rings like an alarm.',
        importance: Importance.max,
        priority: Priority.max,
        category: AndroidNotificationCategory.alarm,
        audioAttributesUsage: AudioAttributesUsage.alarm, // uses the alarm volume, plays in silent mode
        fullScreenIntent: true, // opens the reminder screen over the lock screen
        additionalFlags: Int32List.fromList(const [4]), // FLAG_INSISTENT: keeps ringing until opened
        visibility: NotificationVisibility.public, // readable on the lock screen
        ticker: n.title,
        styleInformation: BigTextStyleInformation(n.body),
      ),
      iOS: const DarwinNotificationDetails(
        presentAlert: true,
        presentSound: true,
        interruptionLevel: InterruptionLevel.timeSensitive,
      ),
    );
  }

  NotificationDetails _details(String body, {required bool reminder}) {
    return NotificationDetails(
      android: AndroidNotificationDetails(
        reminder ? _reminderChannelId : _digestChannelId,
        reminder ? _reminderChannelName : _digestChannelName,
        channelDescription: reminder
            ? 'A reminder one hour before a memory with a date.'
            : 'A morning summary of memories that fall on that day.',
        importance: Importance.high,
        priority: Priority.high,
        visibility: NotificationVisibility.private, // hide text on the lock screen
        styleInformation: BigTextStyleInformation(body),
      ),
      iOS: const DarwinNotificationDetails(),
    );
  }

  // ------------------------------------------------------------- utilities
  /// Logout: removes every scheduled and showing reminder of the user who was signed in,
  /// and stops a sync that is still running for them from putting any back.
  Future<void> reset() async {
    _session++;
    _syncTokens = null;
    _syncAgain = false;
    _conversationId = null; // never reuse one user's conversation for the next login
    if (!isSupported) return;
    try {
      await init();
      await _plugin.cancelAll();
    } catch (e) {
      debugPrint('[notifications] could not clear reminders on logout: $e');
    }
  }

  /// Instant notification: checks permission and channel setup.
  Future<void> showTest() async {
    if (!isSupported) return;
    await init();
    const body = 'If you can read this, notifications work.';
    await _plugin.show(
      id: _testId,
      title: 'Eunoia test',
      body: body,
      notificationDetails: _details(body, reminder: false),
    );
  }

  /// Scheduled notification a few seconds from now: checks the scheduling path
  /// (alarms, boot receiver, battery restrictions) without waiting for a real event.
  Future<void> scheduleTestIn(Duration delay) async {
    if (!isSupported) return;
    await init();
    const body = 'This one was scheduled.';
    await _schedule(
      _PlannedNotification(
        id: _scheduledTestId,
        fireAt: DateTime.now().add(delay),
        title: 'Eunoia scheduled test',
        body: body,
        isReminder: true,
      ),
    );
  }

  int _dayOffset(DateTime today, DateTime day) {
    return DateTime.utc(day.year, day.month, day.day)
        .difference(DateTime.utc(today.year, today.month, today.day))
        .inDays;
  }

  String _clean(UpcomingEvent event) {
    final text = event.content.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (text.isEmpty) return 'Voice memory';
    return text.length <= 90 ? text : '${text.substring(0, 87)}...';
  }

  String _digestLine(UpcomingEvent event) {
    final text = _clean(event);
    return event.isRange ? text : '${formatClock(event.scheduledAt)} · $text';
  }
}