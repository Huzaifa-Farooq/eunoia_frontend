import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../core/config/api_config.dart';
import '../../core/offline/api_cache.dart';

/// The signed-in account, from GET /users/me.
class UserProfile {
  const UserProfile({
    required this.id,
    required this.name,
    required this.email,
    required this.role,
    this.emailDailyReport = false,
    this.emailWeeklyReport = false,
  });

  final int id;
  final String name;
  final String email;

  /// "user", "caretaker" or "patient".
  final String role;

  /// Caretakers: Excel report of each person they care for, emailed at 12:00 AM.
  final bool emailDailyReport;

  /// Caretakers: same, every Monday at 12:00 AM for the week before.
  final bool emailWeeklyReport;

  bool get isCaretaker => role == 'caretaker';
  bool get isPatient => role == 'patient';

  /// Patient accounts are created by a caretaker and have no password.
  bool get hasPassword => !isPatient;

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    return UserProfile(
      id: json['id'] as int,
      name: (json['name'] as String?) ?? '',
      email: (json['email'] as String?) ?? '',
      role: (json['role'] as String?) ?? 'user',
      emailDailyReport: (json['email_daily_report'] as bool?) ?? false,
      emailWeeklyReport: (json['email_weekly_report'] as bool?) ?? false,
    );
  }
}

class SettingsService {
  SettingsService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  Future<UserProfile> getMe({required String accessToken, bool cacheOnly = false}) async {
    final uri = Uri.parse('${ApiConfig.baseUrl}${ApiConfig.mePath}');
    final response = await ApiCache.instance.get(uri, headers: _headers(accessToken), cacheOnly: cacheOnly);

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return UserProfile.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
    }

    throw Exception(_extractErrorMessage(response));
  }

  Future<UserProfile> updateName({required String accessToken, required String name}) async {
    final uri = Uri.parse('${ApiConfig.baseUrl}${ApiConfig.updateMePath}');
    final response = await _client.post(
      uri,
      headers: _headers(accessToken),
      body: jsonEncode({'name': name}),
    );

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return UserProfile.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
    }

    throw Exception(_extractErrorMessage(response));
  }

  /// Turns the daily / weekly report emails on or off (null keeps the current value).
  Future<UserProfile> updateReportEmails({required String accessToken, bool? daily, bool? weekly}) async {
    final uri = Uri.parse('${ApiConfig.baseUrl}${ApiConfig.reportEmailsPath}');
    final response = await _client.post(
      uri,
      headers: _headers(accessToken),
      body: jsonEncode({if (daily != null) 'daily': daily, if (weekly != null) 'weekly': weekly}),
    );
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return UserProfile.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
    }
    throw Exception(_extractErrorMessage(response));
  }

  /// Emails the report right now. Returns the address it went to.
  /// With [endDate] set, the report covers [date]..[endDate] instead of a single day.
  Future<String> sendTestReport({
    required String accessToken,
    String period = 'daily',
    DateTime? date,
    DateTime? endDate,
  }) async {
    final uri = Uri.parse('${ApiConfig.baseUrl}${ApiConfig.sendTestReportPath}');
    final response = await _client.post(uri, headers: _headers(accessToken), body: jsonEncode({
        'period': period,
        if (date != null) 'date': _isoDate(date),
        if (endDate != null) 'end_date': _isoDate(endDate),
      }),
    );
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return ((jsonDecode(response.body) as Map<String, dynamic>)['email'] as String?) ?? '';
    }
    throw Exception(_extractErrorMessage(response));
  }

  static String _isoDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<void> changePassword({
    required String accessToken,
    required String currentPassword,
    required String newPassword,
  }) async {
    final uri = Uri.parse('${ApiConfig.baseUrl}${ApiConfig.changePasswordPath}');
    final response = await _client.post(
      uri,
      headers: _headers(accessToken),
      body: jsonEncode({'current_password': currentPassword, 'new_password': newPassword}),
    );

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return;
    }

    throw Exception(_extractErrorMessage(response));
  }

  Map<String, String> _headers(String accessToken) {
    return {
      'Authorization': 'Bearer $accessToken',
      'Accept': 'application/json',
      'Content-Type': 'application/json',
      'ngrok-skip-browser-warning': 'true'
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
        final first = detail.first;
        if (first is Map && first['msg'] is String) {
          return (first['msg'] as String).replaceFirst('Value error, ', '');
        }
      }
    } catch (_) {
      // Ignore JSON parse errors and fallback to generic error.
    }

    return 'Request failed with status ${response.statusCode}';
  }
}
