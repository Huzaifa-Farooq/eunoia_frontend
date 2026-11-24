import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';
import 'package:path_provider/path_provider.dart';

import 'network_errors.dart';

/// Nothing saved yet for this request.
class CacheMiss implements Exception {
  const CacheMiss();
}

/// Saves the last successful answer of every GET request, so pages can show it straight
/// away and while offline. One file per request URL, cleared on logout.
class ApiCache {
  ApiCache._();

  static final ApiCache instance = ApiCache._();

  // Gives up connecting after a few seconds, so being offline is noticed quickly.
  static final http.Client _client = IOClient(
    HttpClient()..connectionTimeout = const Duration(seconds: 8),
  );
  static const Duration _requestTimeout = Duration(seconds: 30);

  /// How many server requests are in flight; the app shows a small "refreshing" bar while > 0.
  final ValueNotifier<int> pending = ValueNotifier<int>(0);

  final Map<String, _Entry> _memory = {};
  Directory? _dir;

  /// GET [uri]. With [cacheOnly] the saved answer is returned (or [CacheMiss] thrown) without
  /// touching the network. Otherwise the server is asked; a 2xx answer is saved, and an
  /// unreachable server throws [OfflineException]. Other answers are returned as they are.
  Future<http.Response> get(Uri uri, {required Map<String, String> headers, bool cacheOnly = false}) async {
    final key = uri.toString();
    if (cacheOnly) {
      final entry = await _read(key);
      if (entry == null) throw const CacheMiss();
      return http.Response(entry.body, 200, headers: const {'content-type': 'application/json; charset=utf-8'});
    }

    final http.Response response;
    pending.value++;
    try {
      response = await _client.get(uri, headers: headers).timeout(_requestTimeout);
    } catch (e) {
      if (isNetworkError(e)) throw const OfflineException();
      rethrow;
    } finally {
      pending.value--;
    }
    if (response.statusCode >= 200 && response.statusCode < 300) {
      await _write(key, response.body);
    }
    return response;
  }

  /// When the saved answer for [uri] was fetched, or null if there is none.
  Future<DateTime?> savedAt(Uri uri) async => (await _read(uri.toString()))?.savedAt;

  /// On logout: saved data belongs to the user who fetched it.
  Future<void> clear() async {
    _memory.clear();
    try {
      final dir = await _directory();
      if (await dir.exists()) await dir.delete(recursive: true);
    } catch (_) {}
    _dir = null;
  }

  // ------------------------------------------------------------- internals
  Future<Directory> _directory() async {
    final existing = _dir;
    if (existing != null) return existing;
    final base = await getApplicationSupportDirectory();
    final dir = Directory('${base.path}/offline_cache');
    if (!await dir.exists()) await dir.create(recursive: true);
    return _dir = dir;
  }

  Future<File> _file(String key) async => File('${(await _directory()).path}/${_hash(key)}.json');

  Future<_Entry?> _read(String key) async {
    final cached = _memory[key];
    if (cached != null) return cached;
    try {
      final file = await _file(key);
      if (!await file.exists()) return null;
      final json = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      if (json['key'] != key) return null; // hash collision
      final entry = _Entry(json['body'] as String, DateTime.parse(json['saved_at'] as String));
      _memory[key] = entry;
      return entry;
    } catch (_) {
      return null; // unreadable file: treat as not saved
    }
  }

  Future<void> _write(String key, String body) async {
    final entry = _Entry(body, DateTime.now());
    _memory[key] = entry;
    try {
      final file = await _file(key);
      await file.writeAsString(jsonEncode({'key': key, 'saved_at': entry.savedAt.toIso8601String(), 'body': body}));
    } catch (_) {
      // Saving is best effort; the page still has the fresh data.
    }
  }

  /// 64-bit FNV-1a, as hex: a short, stable file name for a URL.
  static String _hash(String key) {
    var hash = 0xcbf29ce484222325;
    for (final unit in utf8.encode(key)) {
      hash ^= unit;
      hash = (hash * 0x100000001b3) & 0xFFFFFFFFFFFFFFFF;
    }
    return hash.toUnsigned(64).toRadixString(16);
  }
}

class _Entry {
  const _Entry(this.body, this.savedAt);

  final String body;
  final DateTime savedAt;
}
