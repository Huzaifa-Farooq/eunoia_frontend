import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../core/config/api_config.dart';
import '../../core/offline/api_cache.dart';
import '../../core/utils/server_time.dart';
import '../../core/utils/item_status.dart';


class UpcomingEvent {
  const UpcomingEvent({
    required this.id,
    required this.content,
    required this.start,
    required this.end,
    required this.isRange,
    required this.isAudio,
    this.status = ItemStatus.notStarted,
  });

  final int id;
  final String content;
  final DateTime start;
  final DateTime? end;
  final bool isRange;
  final bool isAudio;
  final ItemStatus status;

  factory UpcomingEvent.fromJson(Map<String, dynamic> json) {
    return UpcomingEvent(
      id: json['id'] as int,
      content: (json['content'] as String?) ?? '',
      // Event dates are plain local dates with no timezone suffix, so parse as local.
      start: DateTime.parse(json['event_start'] as String),
      end: DateTime.tryParse((json['event_end'] as String?) ?? ''),
      isRange: (json['is_range'] as bool?) ?? false,
      isAudio: (json['is_audio'] as bool?) ?? false,
      status: ItemStatus.parse(json['status'] as String?),
    );
  }
}


class MemoryEntry {
	const MemoryEntry({
		required this.id,
		required this.content,
		required this.createdAt,
		required this.tags,
		required this.isAudio,
		this.addedByUserId,
		this.status = ItemStatus.notStarted,
	});

	final int id;
	final String content;
	final DateTime createdAt;
	final List<String> tags;
	final bool isAudio;

	/// Set when a caretaker saved this memory for the patient.
	final int? addedByUserId;
	final ItemStatus status;

	factory MemoryEntry.fromJson(Map<String, dynamic> json) {
		final rawTags = json['tags'];
		final parsedTags = rawTags is List
				? rawTags
							.whereType<String>()
							.map((e) => e.trim())
							.where((e) => e.isNotEmpty)
							.toList()
				: <String>[];

		return MemoryEntry(
			id: json['id'] as int,
			content: (json['content'] as String?) ?? '',
			createdAt: parseServerUtc(json['created_at'] as String?) ?? DateTime.now(),
			tags: parsedTags.isEmpty ? const ['Other'] : parsedTags,
			isAudio: (json['is_audio'] as bool?) ?? false,
			addedByUserId: json['added_by_user_id'] as int?,
			status: ItemStatus.parse(json['status'] as String?),
		);
	}
}

class TimelineService {
	TimelineService({http.Client? client}) : _client = client ?? http.Client();

	final http.Client _client;

	Future<int> ensureConversation({required String accessToken}) async {
		final uri = Uri.parse('${ApiConfig.baseUrl}${ApiConfig.createConversationPath}');
		final response = await _client.post(uri, headers: _headers(accessToken));

		if (response.statusCode >= 200 && response.statusCode < 300) {
			final body = jsonDecode(response.body) as Map<String, dynamic>;
			return body['id'] as int;
		}

		throw Exception(_extractErrorMessage(response));
	}

	Future<List<MemoryEntry>> getMemories({
		required String accessToken,
		required int conversationId,
		required int limit,
		required int offset,
		bool cacheOnly = false,
	}) async {
		final uri = Uri.parse(
			'${ApiConfig.baseUrl}${ApiConfig.timelineMemoriesPath}?conversation_id=$conversationId&limit=$limit&offset=$offset',
		);
		final response = await ApiCache.instance.get(uri, headers: _headers(accessToken), cacheOnly: cacheOnly);

		if (response.statusCode >= 200 && response.statusCode < 300) {
			final body = jsonDecode(response.body) as List<dynamic>;
			return body
					.map((item) => MemoryEntry.fromJson(item as Map<String, dynamic>))
					.toList();
		}

		throw Exception(_extractErrorMessage(response));
	}

	Future<List<UpcomingEvent>> getUpcoming({
		required String accessToken,
		required int conversationId,
		required DateTime from,
		required DateTime to,
		bool cacheOnly = false,
	}) async {
		String d(DateTime x) =>
				'${x.year.toString().padLeft(4, '0')}-${x.month.toString().padLeft(2, '0')}-${x.day.toString().padLeft(2, '0')}';

		final uri = Uri.parse(
			'${ApiConfig.baseUrl}${ApiConfig.timelineUpcomingPath}'
			'?conversation_id=$conversationId&date_from=${d(from)}&date_to=${d(to)}',
		);
		final response = await ApiCache.instance.get(uri, headers: _headers(accessToken), cacheOnly: cacheOnly);

		if (response.statusCode >= 200 && response.statusCode < 300) {
			final body = jsonDecode(response.body) as List<dynamic>;
			return body
					.map((item) => UpcomingEvent.fromJson(item as Map<String, dynamic>))
					.toList();
		}

		throw Exception(_extractErrorMessage(response));
	}

	Uri buildAudioMessageUri(int messageId) {
		return Uri.parse('${ApiConfig.baseUrl}${ApiConfig.audioMessagePath(messageId)}');
	}

	Map<String, String> authHeaders(String accessToken) => _headers(accessToken);

	Map<String, String> _headers(String accessToken) {
		return {
			'Authorization': 'Bearer $accessToken',
			'Accept': 'application/json',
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
		} catch (_) {
			
		}

		return 'Request failed with status ${response.statusCode}';
	}
}

