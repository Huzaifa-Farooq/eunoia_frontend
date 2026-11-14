import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/brand_colors.dart';
import '../../../../core/widgets/aurora.dart';
import '../../domain/chat_message.dart';

class MessageBubble extends StatelessWidget {
  const MessageBubble({
    super.key,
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
    return message.isUser ? _buildUser(context) : _buildAgent(context);
  }

  Widget _buildUser(BuildContext context) {
    final labels = parseLabels(message.labels);
    final transcript = message.content.trim();

    return Align(
      alignment: Alignment.centerRight,
      child: GestureDetector(
        onTap: onTap,
        onLongPress: onLongPress,
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 5),
          constraints: const BoxConstraints(maxWidth: 300),
          padding: const EdgeInsets.fromLTRB(15, 12, 15, 10),
          decoration: const BoxDecoration(
            color: BrandColors.chatUserBubble,
            border: Border.fromBorderSide(BorderSide(color: BrandColors.chatInputBorder)),
            borderRadius: BorderRadius.only(
              topLeft: Radius.circular(20),
              topRight: Radius.circular(20),
              bottomLeft: Radius.circular(20),
              bottomRight: Radius.circular(6),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (message.isAudio) ...[
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    PlayButton(playing: isPlaying, onTap: () => onPlayAudio?.call(message.id)),
                    const SizedBox(width: 10),
                    Flexible(child: VoiceWave(bars: 20, seed: message.id, color: BrandColors.blue)),
                  ],
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.only(top: 8),
                  decoration: const BoxDecoration(
                    border: Border(top: BorderSide(color: BrandColors.chatInputBorder)),
                  ),
                  child: Text(
                    transcript.isEmpty ? 'Voice message' : '“$transcript”',
                    style: AppText.text(14, color: BrandColors.textMuted, height: 1.4).copyWith(fontStyle: FontStyle.italic),
                  ),
                ),
              ] else
                Text(message.content, style: AppText.text(15, height: 1.45)),
              if (labels.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: labels.map((l) => CategoryTag(l, background: BrandColors.surface)).toList(),
                ),
              ],
              const SizedBox(height: 6),
              Text(_meta(message.createdAt), style: AppText.muted(10.5)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAgent(BuildContext context) {
    final sources = message.referencedUserMessageIds?.length ?? 0;

    return Align(
      alignment: Alignment.centerLeft,
      child: GestureDetector(
        onTap: onTap,
        onLongPress: onLongPress,
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 5),
          constraints: const BoxConstraints(maxWidth: 320),
          clipBehavior: Clip.antiAlias,
          decoration: const BoxDecoration(
            color: BrandColors.surface,
            border: Border.fromBorderSide(BorderSide(color: BrandColors.grey)),
            borderRadius: BorderRadius.only(
              topLeft: Radius.circular(20),
              topRight: Radius.circular(20),
              bottomLeft: Radius.circular(6),
              bottomRight: Radius.circular(20),
            ),
          ),
          child: IntrinsicHeight(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  width: 3,
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [BrandColors.blue, BrandColors.cyan],
                    ),
                  ),
                ),
                Flexible(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 11, 15, 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                            const _AgentLabel(),
                            const SizedBox(height: 5),
                            Text(message.content, style: AppText.text(15, height: 1.5)),
                            if (sources > 0) ...[
                              const SizedBox(height: 10),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                decoration: BoxDecoration(
                                  color: BrandColors.blueSoft,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Icons.link_rounded, size: 15, color: BrandColors.blue),
                                    const SizedBox(width: 5),
                                    Text(
                                      sources == 1 ? '1 source' : '$sources sources',
                                      style: AppText.text(12.5, weight: FontWeight.w700, color: BrandColors.blue),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                            const SizedBox(height: 6),
                            Text(_meta(message.createdAt), style: AppText.muted(10.5)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static String _meta(DateTime dt) {
    final hour = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final minute = dt.minute.toString().padLeft(2, '0');
    return '$hour:$minute ${dt.hour >= 12 ? 'PM' : 'AM'}';
  }
}

/// "✦ EUNOIA" label at the top of assistant messages.
class _AgentLabel extends StatelessWidget {
  const _AgentLabel();

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.auto_awesome_rounded, size: 12, color: BrandColors.blue),
        const SizedBox(width: 5),
        Text('EUNOIA', style: AppText.eyebrow(color: BrandColors.blue).copyWith(fontSize: 11)),
      ],
    );
  }
}

/// Assistant-style bubble used while waiting for a reply.
class AgentStatusBubble extends StatelessWidget {
  const AgentStatusBubble({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 5),
        padding: const EdgeInsets.fromLTRB(16, 11, 16, 12),
        decoration: BoxDecoration(
          color: BrandColors.surface,
          border: Border.all(color: BrandColors.grey),
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(20),
            topRight: Radius.circular(20),
            bottomLeft: Radius.circular(6),
            bottomRight: Radius.circular(20),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [const _AgentLabel(), const SizedBox(height: 6), child],
        ),
      ),
    );
  }
}
