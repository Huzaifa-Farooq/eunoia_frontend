import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show TimeOfDay;
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../auth/auth_service.dart';
import '../timeline/timeline_service.dart';
import 'event_time.dart';

class _PlannedNotification {
  const _PlannedNotification({
    required this.id,
    required this.fireAt,
    required this.title,
    required this.body,
    required this.isReminder,
  });

  final int id;
  final DateTime fireAt;
  final String title;
  final String body;
  final bool isReminder; // true = "1 hour before", false = morning summary
}

/// Schedules local notifications: a morning summary per day with events, and
/// one reminder an hour before each dated event.
class UpcomingNotificationService {
  UpcomingNotificationService._();
  static final UpcomingNotificationService instance = UpcomingNotificationService._();

  static const int horizonDays = 30;
  static const Duration reminderLead = Duration(hours: 1);
  static const int _maxScheduled = 60; // iOS keeps at most 64 pending notifications

  // Notification ids: digests 1000..1029, reminders 2000000 + event id.
  static const int _digestBase = 1000;
  static const int _reminderBase = 2000000;
  static const int _testId = 999;
  static const int _scheduledTestId = 998;

  static const String _digestChannelId = 'daily_upcoming';
  static const String _digestChannelName = 'Daily reminders';
  static const String _reminderChannelId = 'event_reminders';
  static const String _reminderChannelName = 'Event reminders';

  static const String _prefDaily = 'daily_reminder_enabled';
  static const String _prefBefore = 'before_reminder_enabled';
  static const String _prefHour = 'daily_reminder_hour';
  static const String _prefMinute = 'daily_reminder_minute';
  static const String _prefPermissionAsked = 'notification_permission_asked';

  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  final TimelineService _timeline = TimelineService();
  final StreamController<String> _taps = StreamController<String>.broadcast();

  bool _initialized = false;
  bool _syncing = false;
  bool _syncAgain = false;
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
    if (_syncing) {
      _syncAgain = true;
      return;
    }
    _syncing = true;
    try {
      do {
        _syncAgain = false;
        await _syncOnce(tokens);
      } while (_syncAgain);
    } catch (e, st) {
      debugPrint('Notification sync failed: $e\n$st');
    } finally {
      _syncing = false;
    }
  }

  Future<void> _syncOnce(AuthTokens tokens) async {
    await init();

    final daily = await isDailyEnabled();
    final before = await isBeforeEnabled();
    if (!daily && !before) {
      await _plugin.cancelAll();
      return;
    }

    // Only check here. sync() runs on every resume, and asking from here would
    // open the system prompt again each time the app comes back (Android 13+).
    final granted = await hasPermission();
    if (!granted) {
      debugPrint('[notifications] permission not granted; skipping schedule sync.');
      await _plugin.cancelAll();
      return;
    }

    _conversationId ??= await _timeline.ensureConversation(accessToken: tokens.accessToken);

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final last = DateTime(today.year, today.month, today.day + horizonDays - 1);

    final events = await _timeline.getUpcoming(
      accessToken: tokens.accessToken,
      conversationId: _conversationId!,
      from: today,
      to: last,
    );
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

    // Keep the soonest ones (iOS pending limit), then make the device match the plan.
    plan.sort((a, b) => a.fireAt.compareTo(b.fireAt));
    final chosen = plan.take(_maxScheduled).toList();
    _logScheduledNotifications(chosen: chosen, totalPlanned: plan.length);
    final keep = chosen.map((p) => p.id).toSet();

    for (final pending in await _plugin.pendingNotificationRequests()) {
      if (pending.id == _scheduledTestId) continue; // leave the manual test alone
      if (!keep.contains(pending.id)) await _plugin.cancel(id: pending.id);
    }
    for (final item in chosen) {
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
        notificationDetails: _details(n.body, reminder: n.isReminder),
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        payload: 'upcoming',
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
        notificationDetails: _details(n.body, reminder: n.isReminder),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        payload: 'upcoming',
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
      final kind = item.isReminder ? 'event-reminder' : 'morning-summary';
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
  Future<void> reset() async {
    _conversationId = null; // never reuse one user's conversation for the next login
    if (!isSupported) return;
    await init();
    await _plugin.cancelAll();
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