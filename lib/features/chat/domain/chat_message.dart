import '../../../core/utils/server_time.dart';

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
    );
  }
}
