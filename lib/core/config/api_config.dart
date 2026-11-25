import 'package:flutter/foundation.dart';

class ApiConfig {
  static const String _baseUrlOverride = String.fromEnvironment('API_BASE_URL');
  // static const String _mobileLanFallback = 'http://172.0.7.69:8000';
  static const String _mobileLanFallback = 'https://dupe-dose-calculate.ngrok-free.dev';


  static String get baseUrl {
    if (_baseUrlOverride.isNotEmpty) {
      return _baseUrlOverride;
    }
    if (kIsWeb) {
      return 'http://localhost:8000';
    }

    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
      case TargetPlatform.iOS:
        return _mobileLanFallback;
      case TargetPlatform.linux:
      case TargetPlatform.macOS:
      case TargetPlatform.windows:
      case TargetPlatform.fuchsia:
        return 'http://localhost:8000';
    }
  }

  static const String authPrefix = '/api/v1/auth';
  static const String loginPath = '$authPrefix/login';
  static const String registerPath = '$authPrefix/register';
  static const String verifyCodePath = '$authPrefix/verify-code';
  static const String resendCodePath = '$authPrefix/resend-code';
  static const String forgotPasswordPath = '$authPrefix/forgot-password';
  static const String resetPasswordPath = '$authPrefix/reset-password';
  static const String refreshPath = '$authPrefix/refresh';

  static const String conversationsPath = '/api/v1/conversations';
  static const String createConversationPath = '/api/v1/conversations/create';

  static const String messagesPrefix = '/api/v1/messages';
  static const String createMessagePath = '$messagesPrefix/create';
  static const String listMessagesPath = '$messagesPrefix/';
  static const String deleteMessagePath = '$messagesPrefix/delete';
  static const String messageStatusPath = '$messagesPrefix/status';
  static const String reportsPath = '/api/v1/reports/';
  static String reminderRespondPath(int reminderId) => '$remindersPrefix/$reminderId/respond';

  static const String timelinePrefix = '/api/v1/timeline';
  static const String timelineMemoriesPath = '$timelinePrefix/memories';
  static const String timelineUpcomingPath = '$timelinePrefix/upcoming';

  static String audioMessagePath(int messageId) => '$messagesPrefix/$messageId/audio';

  static const String usersPrefix = '/api/v1/users';
  static const String mePath = '$usersPrefix/me';
  static const String updateMePath = '$usersPrefix/me/update';
  static const String changePasswordPath = '$usersPrefix/me/change-password';
  static const String reportEmailsPath = '$usersPrefix/me/report-emails';
  static const String sendTestReportPath = '$usersPrefix/me/report-emails/send-test';

  static const String carePrefix = '/api/v1/care';
  static const String careLinkCodePath = '$carePrefix/link-code';
  static const String careCaretakersPath = '$carePrefix/caretakers';
  static const String careRemoveLinkPath = '$carePrefix/links/remove';
  static const String careLinkPath = '$carePrefix/link';
  static const String carePatientsPath = '$carePrefix/patients';
  static const String careCreatePatientPath = '$carePrefix/patients/create';
  static String carePatientPath(int patientId) => '$carePrefix/patients/$patientId';
  static const String joinPath = '$authPrefix/join';

  static const String remindersPrefix = '/api/v1/reminders';
  static const String createReminderPath = '$remindersPrefix/create';
  static const String deleteReminderPath = '$remindersPrefix/delete';
  static const String reminderSchedulePath = '$remindersPrefix/schedule';

  static const String alertsPrefix = '/api/v1/alerts';
  static const String handleAlertPath = '$alertsPrefix/handle';
}
