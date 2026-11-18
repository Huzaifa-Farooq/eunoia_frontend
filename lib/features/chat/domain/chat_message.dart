import '../../../core/utils/item_status.dart';
import '../../../core/utils/server_time.dart';

/// A memory used in an answer, with its status at the time of the answer.
class ReferencedMemory {
  const ReferencedMemory({
    required this.id,
    required this.content,
    required this.status,
    this.eventDate,
    this.isPastEvent = false,
  });

  final int id;
  final String content;
  final ItemStatus status;
  final DateTime? eventDate;
  final bool isPastEvent;

  factory ReferencedMemory.fromJson(Map<String, dynamic> json) => ReferencedMemory(
        id: json['id'] as int,
        content: (json['content'] as String?) ?? '',
        status: ItemStatus.parse(json['status'] as String?),
        eventDate: DateTime.tryParse((json['event_date'] as String?) ?? ''),
        isPastEvent: (json['is_past_event'] as bool?) ?? false,
      );
}

class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.conversationId,
    required this.content,
    required this.authorType,
    required this.createdAt,
    this.labels,
    this.messageType,
    this.audioFileId,
    this.actionDateStart,
    this.actionDateEnd,
    this.actionDateSource,
    this.referencedUserMessageIds,
    this.status = ItemStatus.notStarted,
    this.intent,
    this.isPastEvent = false,
    this.referencedMemories = const [],
  });

  final int id;
  final int conversationId;
  final String content;
  final String authorType;
  final DateTime createdAt;
  final String? labels;
  final String? messageType;
  final int? audioFileId;
  final DateTime? actionDateStart;
  final DateTime? actionDateEnd;
  final String? actionDateSource;
  final List<int>? referencedUserMessageIds;
  final ItemStatus status;

  /// "memorize", "recall" or "summarize" for user messages.
  final String? intent;
  final bool isPastEvent;
  final List<ReferencedMemory> referencedMemories;

  bool get isMemory => isUser && intent == 'memorize';

  bool get isUser => authorType == 'user';
  bool get isAudio => (messageType ?? '').toLowerCase() == 'audio' && audioFileId != null;

  factory ChatMessage.fromJson(Map<String, dynamic> json) {
    return ChatMessage(
      id: json['id'] as int,
      conversationId: json['conversation_id'] as int,
      content: (json['content'] as String?) ?? '',
      authorType: (json['author_type'] as String?) ?? 'agent',
      createdAt: parseServerUtc(json['created_at'] as String?) ?? DateTime.now(),
      labels: json['labels'] as String?,
      messageType: (json['message_type'] as String?)?.toLowerCase(),
      audioFileId: json['audio_file_id'] as int?,
      actionDateStart: DateTime.tryParse(json['action_date_start'] as String? ?? ''),
      actionDateEnd: DateTime.tryParse(json['action_date_end'] as String? ?? ''),
      actionDateSource: json['action_date_source'] as String?,
      referencedUserMessageIds: (json['referenced_user_message_ids'] as List<dynamic>?)
          ?.map((item) => item as int)
          .toList(),
      status: ItemStatus.parse(json['status'] as String?),
      intent: json['intent'] as String?,
      isPastEvent: (json['is_past_event'] as bool?) ?? false,
      referencedMemories: ((json['referenced_memories'] as List<dynamic>?) ?? const [])
          .map((e) => ReferencedMemory.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}
