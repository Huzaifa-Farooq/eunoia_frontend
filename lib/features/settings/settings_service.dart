import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../core/config/api_config.dart';

/// The signed-in account, from GET /users/me.
class UserProfile {
  const UserProfile({required this.id, required this.name, required this.email, required this.role});

  final int id;
  final String name;
  final String email;

  /// "user", "caretaker" or "patient".
  final String role;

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
    );
  }
}

class SettingsService {
  SettingsService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  Future<UserProfile> getMe({required String accessToken}) async {
    final uri = Uri.parse('${ApiConfig.baseUrl}${ApiConfig.mePath}');
    final response = await _client.get(uri, headers: _headers(accessToken));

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
