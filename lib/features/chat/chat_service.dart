import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../core/config/api_config.dart';
import 'domain/chat_message.dart';

class ChatService {
  ChatService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  Future<int> createConversation({required String accessToken}) async {
    final uri = Uri.parse('${ApiConfig.baseUrl}${ApiConfig.createConversationPath}');
    final response = await _client.post(
      uri,
      headers: _headers(accessToken),
    );

    if (response.statusCode >= 200 && response.statusCode < 300) {
      final body = jsonDecode(response.body) as Map<String, dynamic>;
      return body['id'] as int;
    }

    throw Exception(_extractErrorMessage(response));
  }

  Future<List<ChatMessage>> getMessages({
    required String accessToken,
    required int conversationId,
    int limit = 10,
    int offset = 0,
  }) async {
    final uri = Uri.parse(
      '${ApiConfig.baseUrl}${ApiConfig.listMessagesPath}?conversation_id=$conversationId&limit=$limit&offset=$offset',
    );

    final response = await _client.get(
      uri,
      headers: _headers(accessToken),
    );

    if (response.statusCode >= 200 && response.statusCode < 300) {
      final body = jsonDecode(response.body) as List<dynamic>;
      return body
          .map((item) => ChatMessage.fromJson(item as Map<String, dynamic>))
          .toList();
    }

    throw Exception(_extractErrorMessage(response));
  }

  Future<void> sendTextMessage({
    required String accessToken,
    required int conversationId,
    required String operation,
    required String text,
  }) async {
    final uri = Uri.parse('${ApiConfig.baseUrl}${ApiConfig.createMessagePath}');
    final request = http.MultipartRequest('POST', uri)
      ..headers.addAll(_headers(accessToken))
      ..fields['conversation_id'] = '$conversationId'
      ..fields['content'] = text
      ..fields['operation'] = operation;

    final streamedResponse = await request.send();
    if (streamedResponse.statusCode < 200 || streamedResponse.statusCode >= 300) {
      final response = await http.Response.fromStream(streamedResponse);
      throw Exception(_extractErrorMessage(response));
    }
  }

  Future<void> sendVoiceMessage({
    required String accessToken,
    required int conversationId,
    required String audioFilePath,
    required String operation,
    String? fileName,
  }) async {
    final uri = Uri.parse('${ApiConfig.baseUrl}${ApiConfig.createMessagePath}');
    final request = http.MultipartRequest('POST', uri)
      ..headers.addAll(_headers(accessToken))
      ..fields['conversation_id'] = '$conversationId'
      ..fields['operation'] = operation;

    request.files.add(
      await http.MultipartFile.fromPath(
        'audio',
        audioFilePath,
        filename: fileName ?? _fileNameFromPath(audioFilePath),
      ),
    );

    final streamedResponse = await request.send();
    if (streamedResponse.statusCode < 200 || streamedResponse.statusCode >= 300) {
      final response = await http.Response.fromStream(streamedResponse);
      throw Exception(_extractErrorMessage(response));
    }
  }

  Future<void> deleteMessage({
    required String accessToken,
    required int conversationId,
    required int messageId,
  }) async {
    final uri = Uri.parse('${ApiConfig.baseUrl}${ApiConfig.deleteMessagePath}');
    final response = await _client.post(
      uri,
      headers: {
        ..._headers(accessToken),
        'Content-Type': 'application/json',
      },
      body: jsonEncode({
        'conversation_id': conversationId,
        'message_id': messageId,
      }),
    );

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_extractErrorMessage(response));
    }

    
  }

  Uri buildAudioMessageUri(int messageId) {
    return Uri.parse('${ApiConfig.baseUrl}${ApiConfig.audioMessagePath(messageId)}');
  }

  Map<String, String> authHeaders(String accessToken) => _headers(accessToken);

  Map<String, String> _headers(String accessToken) {
    return {
      'Authorization': 'Bearer $accessToken',
      'Accept': 'application/json',
    };
  }

  String _fileNameFromPath(String path) {
    final normalized = path.replaceAll('\\', '/');
    final segments = normalized.split('/');
    return segments.isNotEmpty ? segments.last : 'recording.m4a';
  }

  String _extractErrorMessage(http.Response response) {
    try {
      final decoded = jsonDecode(response.body) as Map<String, dynamic>;
      final detail = decoded['detail'];
      if (detail is String && detail.trim().isNotEmpty) {
        return detail;
      }
    } catch (_) {
      // Ignore parse issues and fallback.
    }

    return 'Request failed with status ${response.statusCode}';
  }
}
