import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/config/api_config.dart';
import 'email_code.dart';

class AuthTokens {
  const AuthTokens({
    required this.accessToken,
    required this.refreshToken,
    required this.tokenType,
    required this.userName,
  });

  final String accessToken;
  final String refreshToken;
  final String tokenType;
  final String userName;

  AuthTokens copyWith({String? userName}) {
    return AuthTokens(
      accessToken: accessToken,
      refreshToken: refreshToken,
      tokenType: tokenType,
      userName: userName ?? this.userName,
    );
  }

  Map<String, String> toStorage() {
    return {
      'access_token': accessToken,
      'refresh_token': refreshToken,
      'token_type': tokenType,
      'name': userName,
    };
  }

  static AuthTokens? fromStorage(Map<String, String> values) {
    final accessToken = values['access_token'] ?? '';
    final refreshToken = values['refresh_token'] ?? '';
    final tokenType = values['token_type'] ?? '';
    if (accessToken.isEmpty || refreshToken.isEmpty || tokenType.isEmpty) {
      return null;
    }

    return AuthTokens(
      accessToken: accessToken,
      refreshToken: refreshToken,
      tokenType: tokenType,
      userName: values['name'] ?? '',
    );
  }
}

class AuthService {
  static const String _prefRememberMe = 'auth_remember_me';
  static const String _prefAccessToken = 'auth_access_token';
  static const String _prefRefreshToken = 'auth_refresh_token';
  static const String _prefTokenType = 'auth_token_type';
  static const String _prefUserName = 'auth_user_name';

  final http.Client _client;

  AuthService({http.Client? client}) : _client = client ?? http.Client();

  /// Creates the account. Returns a [CodeChallenge] when the server emailed a code
  /// (finish with [verifyCode], which also signs in); null when no code is needed.
  Future<CodeChallenge?> register({
    required String name,
    required String email,
    required String password,
    String role = 'user', // 'user' or 'caretaker'
  }) async {
    final uri = Uri.parse('${ApiConfig.baseUrl}${ApiConfig.registerPath}');
    final response = await _client.post(
      uri,
      headers: {
        'Content-Type': 'application/json', 
        'ngrok-skip-browser-warning': 'true'
        },
      body: jsonEncode({
        'name': name,
        'email': email,
        'password': password,
        'role': role,
      }),
    );

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return CodeChallenge.tryParse(jsonDecode(response.body) as Map<String, dynamic>);
    }

    throw Exception(_extractErrorMessage(response));
  }

  /// Either tokens (signed in) or a challenge: a code was emailed, finish with [verifyCode].
  Future<({AuthTokens? tokens, CodeChallenge? challenge})> login({
    required String email,
    required String password,
  }) async {
    final uri = Uri.parse('${ApiConfig.baseUrl}${ApiConfig.loginPath}');
    final response = await _client.post(
      uri,
      headers: {
        'Content-Type': 'application/json', 
        'ngrok-skip-browser-warning': 'true'
        },
      body: jsonEncode({
        'email': email,
        'password': password,
      }),
    );

    if (response.statusCode >= 200 && response.statusCode < 300) {
      final decoded = jsonDecode(response.body) as Map<String, dynamic>;
      final challenge = CodeChallenge.tryParse(decoded);
      if (challenge != null) return (tokens: null, challenge: challenge);
      return (tokens: _tokensFrom(decoded), challenge: null);
    }

    throw Exception(_extractErrorMessage(response));
  }

  /// Finishes sign up or login with the emailed code.
  Future<AuthTokens> verifyCode({required String verificationToken, required String code}) async {
    final response = await _client.post(
      Uri.parse('${ApiConfig.baseUrl}${ApiConfig.verifyCodePath}'),
      headers: {
        'Content-Type': 'application/json', 
        'ngrok-skip-browser-warning': 'true'
        },
      body: jsonEncode({'verification_token': verificationToken, 'code': code}),
    );
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return _tokensFrom(jsonDecode(response.body) as Map<String, dynamic>);
    }
    throw Exception(_extractErrorMessage(response));
  }

  /// Emails a new code (sign up, login or a patient account).
  Future<CodeChallenge> resendCode(String verificationToken) async {
    final response = await _client.post(
      Uri.parse('${ApiConfig.baseUrl}${ApiConfig.resendCodePath}'),
      headers: {
        'Content-Type': 'application/json', 
        'ngrok-skip-browser-warning': 'true'
        },
      body: jsonEncode({'verification_token': verificationToken}),
    );
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return CodeChallenge.tryParse(jsonDecode(response.body) as Map<String, dynamic>)!;
    }
    throw Exception(_extractErrorMessage(response));
  }

  /// Forgot password, step 1: emails a 6-digit code to the account's address.
  Future<CodeChallenge> forgotPassword(String email) async {
    final response = await _client.post(
      Uri.parse('${ApiConfig.baseUrl}${ApiConfig.forgotPasswordPath}'),
      headers: {
        'Content-Type': 'application/json', 
        'ngrok-skip-browser-warning': 'true'
        },
      body: jsonEncode({'email': email}),
    );
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return CodeChallenge.tryParse(jsonDecode(response.body) as Map<String, dynamic>)!;
    }
    throw Exception(_extractErrorMessage(response));
  }

  /// Forgot password, step 2: the emailed code plus the new password. Signs in.
  Future<AuthTokens> resetPassword({
    required String verificationToken,
    required String code,
    required String newPassword,
  }) async {
    final response = await _client.post(
      Uri.parse('${ApiConfig.baseUrl}${ApiConfig.resetPasswordPath}'),
      headers: {
        'Content-Type': 'application/json', 
        'ngrok-skip-browser-warning': 'true'
        },
      body: jsonEncode({'verification_token': verificationToken, 'code': code, 'new_password': newPassword}),
    );
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return _tokensFrom(jsonDecode(response.body) as Map<String, dynamic>);
    }
    throw Exception(_extractErrorMessage(response));
  }

  AuthTokens _tokensFrom(Map<String, dynamic> decoded) => AuthTokens(
        accessToken: decoded['access_token'] as String,
        refreshToken: decoded['refresh_token'] as String,
        tokenType: decoded['token_type'] as String,
        userName: (decoded['name'] as String?) ?? '',
      );

  /// Signs in a patient's phone with the 6-digit code from their caretaker (no password).
  Future<AuthTokens> joinWithCode(String code) async {
    final uri = Uri.parse('${ApiConfig.baseUrl}${ApiConfig.joinPath}');
    final response = await _client.post(
      uri,
      headers: {
        'Content-Type': 'application/json', 
        'ngrok-skip-browser-warning': 'true'
        },
      body: jsonEncode({'code': code}),
    );

    if (response.statusCode >= 200 && response.statusCode < 300) {
      final decoded = jsonDecode(response.body) as Map<String, dynamic>;
      return AuthTokens(
        accessToken: decoded['access_token'] as String,
        refreshToken: decoded['refresh_token'] as String,
        tokenType: decoded['token_type'] as String,
        userName: (decoded['name'] as String?) ?? '',
      );
    }

    throw Exception(_extractErrorMessage(response));
  }

  /// Gets fresh tokens with the refresh token (access tokens expire after a couple of hours).
  Future<AuthTokens> refresh(AuthTokens tokens) async {
    final uri = Uri.parse('${ApiConfig.baseUrl}${ApiConfig.refreshPath}');
    final response = await _client.post(
      uri,
      headers: {
        'Content-Type': 'application/json', 
        'ngrok-skip-browser-warning': 'true'
        },
      body: jsonEncode({'refresh_token': tokens.refreshToken}),
    );

    if (response.statusCode >= 200 && response.statusCode < 300) {
      final decoded = jsonDecode(response.body) as Map<String, dynamic>;
      return AuthTokens(
        accessToken: decoded['access_token'] as String,
        refreshToken: decoded['refresh_token'] as String,
        tokenType: decoded['token_type'] as String,
        userName: tokens.userName,
      );
    }

    throw Exception(_extractErrorMessage(response));
  }

  Future<void> saveSession({required AuthTokens tokens, required bool rememberMe}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefRememberMe, rememberMe);
    if (!rememberMe) {
      await _clearSessionData(prefs);
      return;
    }

    final values = tokens.toStorage();
    await prefs.setString(_prefAccessToken, values['access_token']!);
    await prefs.setString(_prefRefreshToken, values['refresh_token']!);
    await prefs.setString(_prefTokenType, values['token_type']!);
    await prefs.setString(_prefUserName, values['name']!);
  }

  Future<AuthTokens?> loadRememberedSession() async {
    final prefs = await SharedPreferences.getInstance();
    if (!(prefs.getBool(_prefRememberMe) ?? false)) {
      return null;
    }

    return AuthTokens.fromStorage({
      'access_token': prefs.getString(_prefAccessToken) ?? '',
      'refresh_token': prefs.getString(_prefRefreshToken) ?? '',
      'token_type': prefs.getString(_prefTokenType) ?? '',
      'name': prefs.getString(_prefUserName) ?? '',
    });
  }

  /// Keeps the remembered session in step after the name is edited in Settings.
  Future<void> updateSavedName(String name) async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_prefRememberMe) ?? false) {
      await prefs.setString(_prefUserName, name);
    }
  }

  Future<void> clearSavedSession() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefRememberMe, false);
    await _clearSessionData(prefs);
  }

  Future<void> _clearSessionData(SharedPreferences prefs) async {
    await prefs.remove(_prefAccessToken);
    await prefs.remove(_prefRefreshToken);
    await prefs.remove(_prefTokenType);
    await prefs.remove(_prefUserName);
  }

  String _extractErrorMessage(http.Response response) {
    try {
      final decoded = jsonDecode(response.body) as Map<String, dynamic>;
      final detail = decoded['detail'];
      if (detail is String && detail.trim().isNotEmpty) {
        return detail;
      }
    } catch (_) {
      // Ignore JSON parse errors and fallback to generic error.
    }

    return 'Request failed with status ${response.statusCode}';
  }
}
