import 'package:flutter/foundation.dart';

class ApiConfig {
  static const String _baseUrlOverride = String.fromEnvironment('API_BASE_URL');
  static const String _mobileLanFallback = 'http://172.0.6.210:8000';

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

  static const String conversationsPath = '/api/v1/conversations';
  static const String createConversationPath = '/api/v1/conversations/create';

  static const String messagesPrefix = '/api/v1/messages';
  static const String createMessagePath = '$messagesPrefix/create';
  static const String listMessagesPath = '$messagesPrefix/';
  static const String deleteMessagePath = '$messagesPrefix/delete';

  static const String timelinePrefix = '/api/v1/timeline';
  static const String timelineMemoriesPath = '$timelinePrefix/memories';
  static const String timelineUpcomingPath = '$timelinePrefix/upcoming';

  static String audioMessagePath(int messageId) => '$messagesPrefix/$messageId/audio';
}
