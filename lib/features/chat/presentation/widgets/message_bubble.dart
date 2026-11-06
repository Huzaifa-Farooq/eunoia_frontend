import 'package:flutter/material.dart';

import '../../../../core/theme/brand_colors.dart';
import '../../domain/chat_message.dart';

class MessageBubble extends StatelessWidget {
  const MessageBubble({
    required this.message,
    this.isPlaying = false,
    this.onPlayAudio,
    this.onTap,
    this.onLongPress,
  });

  final ChatMessage message;
  final bool isPlaying;
  final Function(int)? onPlayAudio;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final isUser = message.isUser;
    final isAudio = message.isAudio;
    final transcript = message.content.trim().isEmpty ? 'Voice message' : message.content;
    final metaText = '${_formatDate(message.createdAt)} • ${_formatTime(message.createdAt)}';
    final textColor = isUser ? Colors.white : BrandColors.navy;
    final metaColor = isUser ? Colors.white70 : BrandColors.hint;

    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: GestureDetector(
        onTap: onTap,
        onLongPress: onLongPress,
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 4),
          constraints: const BoxConstraints(maxWidth: 320),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: isUser ? BrandColors.chatUserBubble : BrandColors.chatAgentBubble,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            crossAxisAlignment:
                isUser ? CrossAxisAlignment.end : CrossAxisAlignment.start,
            children: [
              if (isAudio)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    GestureDetector(
                      onTap: () => onPlayAudio?.call(message.id),
                      child: Container(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: isUser
                              ? Colors.white.withOpacity(0.2)
                              : BrandColors.blue.withOpacity(0.12),
                        ),
                        padding: const EdgeInsets.all(8),
                        child: Icon(
                          isPlaying ? Icons.pause : Icons.play_arrow,
                          color: textColor,
                          size: 20,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.mic_rounded,
                                size: 14,
                                color: textColor,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                isPlaying ? 'Playing voice message' : 'Voice message',
                                style: TextStyle(
                                  color: textColor,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            transcript,
                            style: TextStyle(
                              color: textColor,
                              fontSize: 15,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                )
              else
                Text(
                  message.content,
                  style: TextStyle(
                    color: textColor,
                    fontSize: 15,
                  ),
                ),
              const SizedBox(height: 6),
              Text(
                metaText,
                style: TextStyle(
                  color: metaColor,
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _formatTime(DateTime dt) {
    final hour = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final minute = dt.minute.toString().padLeft(2, '0');
    final period = dt.hour >= 12 ? 'PM' : 'AM';
    return '$hour:$minute $period';
  }

  String _formatDate(DateTime dt) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${months[dt.month - 1]} ${dt.day}, ${dt.year}';
  }
}
