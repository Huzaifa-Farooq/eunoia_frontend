/// The server emailed a 6-digit code; it is checked with this token.
/// Returned by sign up, login and "add patient" when email codes are on.
class CodeChallenge {
  const CodeChallenge({
    required this.token,
    required this.email,
    required this.purpose,
    this.resendAfterSeconds = 30,
  });

  final String token;
  final String email;

  /// "signup", "login" or "patient".
  final String purpose;
  final int resendAfterSeconds;

  /// A challenge if this response asks for a code, otherwise null.
  static CodeChallenge? tryParse(Map<String, dynamic> json) {
    if (json['verification_required'] != true) return null;
    return CodeChallenge(
      token: json['verification_token'] as String,
      email: (json['email'] as String?) ?? '',
      purpose: (json['purpose'] as String?) ?? 'login',
      resendAfterSeconds: (json['resend_after_seconds'] as int?) ?? 30,
    );
  }
}
