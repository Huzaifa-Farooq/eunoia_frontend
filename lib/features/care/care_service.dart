import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../core/config/api_config.dart';
import '../../core/offline/api_cache.dart';
import '../auth/email_code.dart';
import '../../core/utils/server_time.dart';
import '../timeline/timeline_service.dart';
import 'domain/care_models.dart';
import '../reports/report_models.dart';
import '../../core/utils/item_status.dart';

/// A 6-digit code from the server and when it stops working.
class LinkCode {
  const LinkCode({required this.code, required this.expiresAt});

  final String code;
  final DateTime expiresAt;

  /// "482913" → "482 913"
  String get pretty => code.length == 6 ? '${code.substring(0, 3)} ${code.substring(3)}' : code;

  factory LinkCode.fromJson(Map<String, dynamic> json) {
    return LinkCode(
      code: json['code'] as String,
      expiresAt: parseServerUtc(json['expires_at'] as String?) ?? DateTime.now(),
    );
  }
}

/// The other person in a care link: a caretaker (for patients) or a patient (for caretakers).
class CareLink {
  const CareLink({
    required this.linkId,
    required this.userId,
    required this.name,
    required this.role,
    required this.relationshipType,
    required this.linkedAt,
  });

  final int linkId;
  final int userId;
  final String name;
  final String role;
  final String? relationshipType;
  final DateTime linkedAt;

  factory CareLink.fromJson(Map<String, dynamic> json) {
    return CareLink(
      linkId: json['link_id'] as int,
      userId: json['user_id'] as int,
      name: (json['name'] as String?) ?? '',
      role: (json['role'] as String?) ?? 'user',
      relationshipType: json['relationship_type'] as String?,
      linkedAt: parseServerUtc(json['linked_at'] as String?) ?? DateTime.now(),
    );
  }
}

enum ReminderResponseAction {
  taken('taken'),
  snooze('snooze');

  const ReminderResponseAction(this.apiValue);
  final String apiValue;
}

class CareService {
  CareService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  /// Patient side: a code to show to a caretaker.
  Future<LinkCode> createLinkCode({required String accessToken}) async {
    final uri = Uri.parse('${ApiConfig.baseUrl}${ApiConfig.careLinkCodePath}');
    final response = await _client.post(uri, headers: _headers(accessToken));

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return LinkCode.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
    }

    throw Exception(_extractErrorMessage(response));
  }

  /// Patient side: people who look after me.
  Future<List<CareLink>> listCaretakers({required String accessToken}) async {
    return _getLinks(accessToken, ApiConfig.careCaretakersPath);
  }

  /// Caretaker side: people I look after.
  Future<List<CareLink>> listPatients({required String accessToken}) async {
    return _getLinks(accessToken, ApiConfig.carePatientsPath);
  }

  /// Caretaker side: link to a patient using the code shown on their phone.
  Future<CareLink> linkWithCode({
    required String accessToken,
    required String code,
    String? relationshipType,
  }) async {
    final uri = Uri.parse('${ApiConfig.baseUrl}${ApiConfig.careLinkPath}');
    final response = await _client.post(
      uri,
      headers: _headers(accessToken),
      body: jsonEncode({'code': code, 'relationship_type': relationshipType}),
    );

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return CareLink.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
    }

    throw Exception(_extractErrorMessage(response));
  }

  /// Either side can end a link.
  Future<void> removeLink({required String accessToken, required int linkId}) async {
    final uri = Uri.parse('${ApiConfig.baseUrl}${ApiConfig.careRemoveLinkPath}');
    final response = await _client.post(
      uri,
      headers: _headers(accessToken),
      body: jsonEncode({'link_id': linkId}),
    );

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return;
    }

    throw Exception(_extractErrorMessage(response));
  }

  // ── Add a patient ─────────────────────────────────────────────────────────

  /// Creates an account for someone who cannot manage a password.
  /// Returns the link and a code they type on their phone (Sign in → Join with a code),
  /// or a [CodeChallenge] when a code was emailed to the patient first: finish with [verifyPatient].
  Future<({CareLink? link, LinkCode? joinCode, CodeChallenge? challenge})> createPatient({
    required String accessToken,
    required String name,
    required String email,
    required String password,
    String? relationshipType,
  }) async {
    final body = await _post(accessToken, ApiConfig.careCreatePatientPath, {
      'name': name,
      'email': email,
      'password': password,
      'relationship_type': relationshipType,
    }) as Map<String, dynamic>;
    final challenge = CodeChallenge.tryParse(body);
    if (challenge != null) return (link: null, joinCode: null, challenge: challenge);
    return (
      link: CareLink.fromJson(body['patient'] as Map<String, dynamic>),
      joinCode: LinkCode.fromJson(body['join_code'] as Map<String, dynamic>),
      challenge: null,
    );
  }

  /// Creates the patient's account with the code that was emailed to them.
  Future<(CareLink, LinkCode)> verifyPatient({
    required String accessToken,
    required String verificationToken,
    required String code,
  }) async {
    final body = await _post(accessToken, '${ApiConfig.carePatientsPath}/verify', {
      'verification_token': verificationToken,
      'code': code,
    }) as Map<String, dynamic>;
    return (
      CareLink.fromJson(body['patient'] as Map<String, dynamic>),
      LinkCode.fromJson(body['join_code'] as Map<String, dynamic>),
    );
  }

  /// A new sign-in code for a patient account (e.g. new phone).
  Future<LinkCode> createJoinCode({required String accessToken, required int patientId}) async {
    final body = await _post(accessToken, '${ApiConfig.carePatientPath(patientId)}/join-code', null);
    return LinkCode.fromJson(body as Map<String, dynamic>);
  }

  // ── Patient space ─────────────────────────────────────────────────────────

  Future<PatientOverview> getOverview({required String accessToken, required int patientId, bool cacheOnly = false}) async {
    final body = await _get(accessToken, '${ApiConfig.carePatientPath(patientId)}/overview', cacheOnly: cacheOnly);
    return PatientOverview.fromJson(body as Map<String, dynamic>);
  }

  Future<List<MemoryEntry>> listPatientMemories({
    required String accessToken,
    required int patientId,
    int limit = 20,
    int offset = 0,
    bool cacheOnly = false,
  }) async {
    final body = await _get(
      accessToken,
      '${ApiConfig.carePatientPath(patientId)}/memories?limit=$limit&offset=$offset',
      cacheOnly: cacheOnly,
    );
    return (body as List<dynamic>).map((e) => MemoryEntry.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<MemoryEntry> addPatientMemory({
    required String accessToken,
    required int patientId,
    required String content,
  }) async {
    final body = await _post(accessToken, '${ApiConfig.carePatientPath(patientId)}/memories', {'content': content});
    return MemoryEntry.fromJson(body as Map<String, dynamic>);
  }

  // ── Status ────────────────────────────────────────────────────────────────

  /// Works for the user's own memories and for a linked patient's.
  Future<void> updateMemoryStatus({
    required String accessToken,
    required int messageId,
    required ItemStatus status,
  }) async {
    await _post(accessToken, ApiConfig.messageStatusPath, {'message_id': messageId, 'status': status.apiValue});
  }

  /// "Mark as done" (or snooze) for one day's occurrence of a reminder.
  /// Only that day changes: a daily reminder is fresh again tomorrow.
  Future<ReminderOccurrence> respondToReminder({
    required String accessToken,
    required int reminderId,
    required DateTime scheduledFor,
    required ReminderResponseAction action,
  }) async {
    final body = await _post(accessToken, ApiConfig.reminderRespondPath(reminderId), {
      // wall-clock time, no time zone (same as the server sent it)
      'scheduled_for': scheduledFor.toIso8601String(),
      'action': action.apiValue,
    });
    return ReminderOccurrence.fromJson(body as Map<String, dynamic>);
  }

  // ── Reports ───────────────────────────────────────────────────────────────

  /// offset 0 is the current day/week/month, -1 the one before.
  Future<ProgressReport> getReport({
    required String accessToken,
    required ReportPeriod period,
    int offset = 0,
    int? patientId,
    bool cacheOnly = false,
  }) async {
    final query = 'period=${period.name}&offset=$offset${patientId == null ? '' : '&patient_id=$patientId'}';
    final body = await _get(accessToken, '${ApiConfig.reportsPath}?$query', cacheOnly: cacheOnly);
    return ProgressReport.fromJson(body as Map<String, dynamic>);
  }

  // ── Reminders ─────────────────────────────────────────────────────────────

  Future<List<CareReminder>> listReminders({required String accessToken, int? patientId, bool cacheOnly = false}) async {
    final query = patientId == null ? '' : '?patient_id=$patientId';
    final body = await _get(accessToken, '${ApiConfig.remindersPrefix}/$query', cacheOnly: cacheOnly);
    return (body as List<dynamic>).map((e) => CareReminder.fromJson(e as Map<String, dynamic>)).toList();
  }

  /// One day's reminders with their status for that day (today if [day] is null).
  Future<List<ReminderOccurrence>> getSchedule({
    required String accessToken,
    int? patientId,
    DateTime? day,
    bool cacheOnly = false,
  }) async {
    String two(int v) => v.toString().padLeft(2, '0');
    final params = [
      if (patientId != null) 'patient_id=$patientId',
      if (day != null) 'day=${day.year}-${two(day.month)}-${two(day.day)}',
    ];
    final query = params.isEmpty ? '' : '?${params.join('&')}';
    final body = await _get(accessToken, '${ApiConfig.reminderSchedulePath}$query', cacheOnly: cacheOnly);
    final all = (body as List<dynamic>).map((e) => ReminderOccurrence.fromJson(e as Map<String, dynamic>)).toList();
    if (!cacheOnly || day != null) return all;
    // a saved "today" may be from an earlier day: keep only today's occurrences
    final now = DateTime.now();
    return all
        .where((o) => o.scheduledFor.year == now.year && o.scheduledFor.month == now.month && o.scheduledFor.day == now.day)
        .toList();
  }

  Future<CareReminder> createReminder({
    required String accessToken,
    required int patientId,
    required String title,
    String? details,
    required int hour,
    required int minute,
    required List<int> repeatDays,
    DateTime? scheduledDate,
    required bool requiresConfirmation,
    required bool alertIfMissed,
    required int alertAfterMinutes,
  }) async {
    String two(int v) => v.toString().padLeft(2, '0');
    final body = await _post(accessToken, ApiConfig.createReminderPath, {
      'patient_id': patientId,
      'title': title,
      'details': details,
      'time_of_day': '${two(hour)}:${two(minute)}:00',
      'repeat_days': repeatDays,
      if (scheduledDate != null)
        'scheduled_date': '${scheduledDate.year}-${two(scheduledDate.month)}-${two(scheduledDate.day)}',
      'requires_confirmation': requiresConfirmation,
      'alert_if_missed': alertIfMissed,
      'alert_after_minutes': alertAfterMinutes,
    });
    return CareReminder.fromJson(body as Map<String, dynamic>);
  }

  Future<void> deleteReminder({required String accessToken, required int reminderId}) async {
    await _post(accessToken, ApiConfig.deleteReminderPath, {'reminder_id': reminderId});
  }

  // ── Alerts ────────────────────────────────────────────────────────────────

  Future<List<CareAlert>> listAlerts({
    required String accessToken,
    required int patientId,
    bool onlyOpen = false,
    bool cacheOnly = false,
  }) async {
    final body = await _get(
      accessToken,
      '${ApiConfig.alertsPrefix}/?patient_id=$patientId&only_open=$onlyOpen',
      cacheOnly: cacheOnly,
    );
    return (body as List<dynamic>).map((e) => CareAlert.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<CareAlert> handleAlert({required String accessToken, required int alertId}) async {
    final body = await _post(accessToken, ApiConfig.handleAlertPath, {'alert_id': alertId});
    return CareAlert.fromJson(body as Map<String, dynamic>);
  }

  // ── Helpers ───────────────────────────────────────────────────────────────

  /// GETs go through [ApiCache]: the answer is saved for offline use, and [cacheOnly] reads it back.
  Future<dynamic> _get(String accessToken, String path, {bool cacheOnly = false}) async {
    final response = await ApiCache.instance.get(
      Uri.parse('${ApiConfig.baseUrl}$path'),
      headers: _headers(accessToken),
      cacheOnly: cacheOnly,
    );
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return jsonDecode(response.body);
    }
    throw Exception(_extractErrorMessage(response));
  }

  Future<dynamic> _post(String accessToken, String path, Map<String, dynamic>? payload) async {
    final response = await _client.post(
      Uri.parse('${ApiConfig.baseUrl}$path'),
      headers: _headers(accessToken),
      body: payload == null ? null : jsonEncode(payload),
    );
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return response.body.isEmpty ? null : jsonDecode(response.body);
    }
    throw Exception(_extractErrorMessage(response));
  }

  Future<List<CareLink>> _getLinks(String accessToken, String path) async {
    final uri = Uri.parse('${ApiConfig.baseUrl}$path');
    final response = await _client.get(uri, headers: _headers(accessToken));

    if (response.statusCode >= 200 && response.statusCode < 300) {
      final body = jsonDecode(response.body) as List<dynamic>;
      return body.map((item) => CareLink.fromJson(item as Map<String, dynamic>)).toList();
    }

    throw Exception(_extractErrorMessage(response));
  }

  Map<String, String> _headers(String accessToken) {
    return {
      'Authorization': 'Bearer $accessToken',
      'Accept': 'application/json',
      'Content-Type': 'application/json',
    };
  }

  String _extractErrorMessage(http.Response response) {
    try {
      final decoded = jsonDecode(response.body) as Map<String, dynamic>;
      final detail = decoded['detail'];
      if (detail is String && detail.trim().isNotEmpty) {
        return detail;
      }
      if (detail is List && detail.isNotEmpty) {
        return 'Please check the code and try again.';
      }
    } catch (_) {
      // Ignore JSON parse errors and fallback to generic error.
    }

    return 'Request failed with status ${response.statusCode}';
  }
}
