import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../auth/auth_service.dart';
import '../chat_service.dart';

/// A chat message written while the server could not be reached.
class QueuedMessage {
  const QueuedMessage({
    required this.id,
    required this.conversationId,
    required this.operation,
    required this.createdAt,
    this.text,
    this.audioPath,
  });

  final String id;
  final int conversationId;
  final String operation;
  final DateTime createdAt;
  final String? text;
  final String? audioPath; // a copy in app storage, deleted once sent

  bool get isVoice => audioPath != null;

  Map<String, dynamic> toJson() => {
        'id': id,
        'conversation_id': conversationId,
        'operation': operation,
        'created_at': createdAt.toIso8601String(),
        'text': text,
        'audio_path': audioPath,
      };

  factory QueuedMessage.fromJson(Map<String, dynamic> json) => QueuedMessage(
        id: json['id'] as String,
        conversationId: json['conversation_id'] as int,
        operation: json['operation'] as String,
        createdAt: DateTime.parse(json['created_at'] as String),
        text: json['text'] as String?,
        audioPath: json['audio_path'] as String?,
      );
}

/// Keeps messages written offline (saved on the phone, so they survive a restart)
/// and sends them in order as soon as the server can be reached again.
class MessageQueue {
  MessageQueue._();
  static final MessageQueue instance = MessageQueue._();

  static const String _prefKey = 'offline_message_queue';
  static const Duration retryEvery = Duration(seconds: 10);

  final ChatService _chat = ChatService();

  /// Oldest first.
  final ValueNotifier<List<QueuedMessage>> items = ValueNotifier(const []);

  /// Set when a queued message was rejected by the server and dropped.
  final ValueNotifier<String?> lastError = ValueNotifier(null);

  final StreamController<void> _sent = StreamController<void>.broadcast();

  /// Fires after one or more queued messages reached the server.
  Stream<void> get onSent => _sent.stream;

  AuthTokens? _tokens;
  Timer? _retryTimer;
  bool _loaded = false;
  bool _flushing = false;

  bool get isEmpty => items.value.isEmpty;

  Future<void> start(AuthTokens tokens) async {
    _tokens = tokens;
    await _load();
    unawaited(flush());
  }

  void stop() {
    _tokens = null;
    _retryTimer?.cancel();
    _retryTimer = null;
  }

  Future<void> addText({required int conversationId, required String operation, required String text}) {
    return _add(QueuedMessage(
      id: '${DateTime.now().microsecondsSinceEpoch}',
      conversationId: conversationId,
      operation: operation,
      createdAt: DateTime.now(),
      text: text,
    ));
  }

  /// Copies the recording out of the temp folder so the OS can't clear it before it's sent.
  Future<void> addVoice({required int conversationId, required String operation, required String audioPath}) async {
    final id = '${DateTime.now().microsecondsSinceEpoch}';
    final dir = Directory('${(await getApplicationDocumentsDirectory()).path}/queued_audio');
    await dir.create(recursive: true);
    final kept = await File(audioPath).copy('${dir.path}/$id.wav');
    await _add(QueuedMessage(
      id: id,
      conversationId: conversationId,
      operation: operation,
      createdAt: DateTime.now(),
      audioPath: kept.path,
    ));
  }

  /// Sends queued messages oldest first. Stops at the first one that can't get through
  /// and tries again in [retryEvery].
  Future<void> flush() async {
    final tokens = _tokens;
    if (tokens == null || _flushing) return;
    _flushing = true;
    _retryTimer?.cancel();
    var sentAny = false;
    try {
      while (items.value.isNotEmpty && _tokens != null) {
        final next = items.value.first;
        try {
          await _send(tokens, next);
        } on OfflineException {
          break;
        } on ChatRequestException catch (e) {
          if (e.isPermanent) {
            // The server will never accept this one (e.g. invalid); don't block the rest.
            lastError.value = 'A queued message could not be sent: ${e.message}';
          } else {
            break; // server trouble or expired sign-in: try again later
          }
        } on FileSystemException {
          lastError.value = 'A queued voice message was lost from storage.';
        }
        await _remove(next);
        sentAny = true;
      }
    } finally {
      _flushing = false;
      if (sentAny) _sent.add(null);
      if (items.value.isNotEmpty && _tokens != null) {
        _retryTimer = Timer(retryEvery, flush);
      }
    }
  }

  /// On logout: queued messages belong to the user who wrote them.
  Future<void> clear() async {
    stop();
    for (final item in items.value) {
      await _deleteAudio(item);
    }
    items.value = const [];
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_prefKey);
  }

  // ------------------------------------------------------------- internals
  Future<void> _send(AuthTokens tokens, QueuedMessage m) {
    if (m.isVoice) {
      return _chat.sendVoiceMessage(
        accessToken: tokens.accessToken,
        conversationId: m.conversationId,
        audioFilePath: m.audioPath!,
        operation: m.operation,
      );
    }
    return _chat.sendTextMessage(
      accessToken: tokens.accessToken,
      conversationId: m.conversationId,
      text: m.text ?? '',
      operation: m.operation,
    );
  }

  Future<void> _add(QueuedMessage message) async {
    await _load();
    items.value = [...items.value, message];
    await _save();
    _retryTimer?.cancel();
    _retryTimer = Timer(retryEvery, flush);
  }

  Future<void> _remove(QueuedMessage message) async {
    items.value = items.value.where((m) => m.id != message.id).toList();
    await _save();
    await _deleteAudio(message);
  }

  Future<void> _deleteAudio(QueuedMessage message) async {
    final path = message.audioPath;
    if (path == null) return;
    try {
      await File(path).delete();
    } catch (_) {}
  }

  Future<void> _load() async {
    if (_loaded) return;
    _loaded = true;
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefKey);
    if (raw == null) return;
    try {
      final list = (jsonDecode(raw) as List<dynamic>)
          .map((e) => QueuedMessage.fromJson(e as Map<String, dynamic>))
          .toList();
      items.value = list;
    } catch (e) {
      debugPrint('[queue] could not read saved queue: $e');
    }
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefKey, jsonEncode(items.value.map((m) => m.toJson()).toList()));
  }
}
