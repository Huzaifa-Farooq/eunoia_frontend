import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:http/http.dart' as http;

class AudioCacheService {
  static final AudioCacheService _instance = AudioCacheService._internal();

  factory AudioCacheService() {
    return _instance;
  }

  AudioCacheService._internal();

  late Directory _audioDirectory;

  Future<void> initialize() async {
    final appDir = await getApplicationCacheDirectory();
    _audioDirectory = Directory('${appDir.path}/audio_cache');
    if (!_audioDirectory.existsSync()) {
      _audioDirectory.createSync(recursive: true);
    }
  }

  String _getAudioFileName(int messageId) => 'audio_$messageId.wav';

  String _getAudioFilePath(int messageId) {
    return '${_audioDirectory.path}/${_getAudioFileName(messageId)}';
  }

  /// Check if audio file is cached locally
  bool isCached(int messageId) {
    final filePath = _getAudioFilePath(messageId);
    return File(filePath).existsSync();
  }

  /// Get cached audio file path or download if not cached
  Future<String> getOrDownloadAudio(
    int messageId,
    Uri audioUri, {
    Map<String, String>? headers,
  }) async {
    final filePath = _getAudioFilePath(messageId);
    final file = File(filePath);

    // Return cached file if it exists
    if (file.existsSync()) {
      return filePath;
    }

    // Download and cache the audio file
    try {
      final response = await http.get(audioUri, headers: headers);
      if (response.statusCode == 200) {
        await file.writeAsBytes(response.bodyBytes);
        return filePath;
      } else {
        throw Exception('Failed to download audio: ${response.statusCode}');
      }
    } catch (e) {
      throw Exception('Error downloading audio: $e');
    }
  }

  /// Clear a specific audio from cache
  Future<void> clearAudio(int messageId) async {
    final filePath = _getAudioFilePath(messageId);
    final file = File(filePath);
    if (file.existsSync()) {
      await file.delete();
    }
  }

  /// Clear all cached audio
  Future<void> clearAllAudio() async {
    if (_audioDirectory.existsSync()) {
      _audioDirectory.deleteSync(recursive: true);
      _audioDirectory.createSync(recursive: true);
    }
  }
}
