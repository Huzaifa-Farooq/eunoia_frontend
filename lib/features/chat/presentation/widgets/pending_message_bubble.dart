import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/brand_colors.dart';

/// The user's message while it is being sent, or while it waits in the offline queue.
class PendingMessageBubble extends StatelessWidget {
  const PendingMessageBubble({super.key, required this.text, this.queued = false, this.isVoice = false});

  final String text;

  /// Saved on the phone, waiting for the connection to come back.
  final bool queued;
  final bool isVoice;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: 0.6,
      child: Align(
        alignment: Alignment.centerRight,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Container(
              margin: EdgeInsets.only(top: 5, bottom: queued ? 2 : 5),
              constraints: const BoxConstraints(maxWidth: 300),
              padding: const EdgeInsets.fromLTRB(15, 12, 15, 12),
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
              child: isVoice
                  ? Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.mic_rounded, size: 18, color: BrandColors.blue),
                        const SizedBox(width: 6),
                        Text(text, style: AppText.text(15, height: 1.45)),
                      ],
                    )
                  : Text(text, style: AppText.text(15, height: 1.45)),
            ),
            if (queued)
              Padding(
                padding: const EdgeInsets.only(bottom: 5, right: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.schedule_rounded, size: 13, color: BrandColors.textMuted),
                    const SizedBox(width: 4),
                    Text('Waiting to send', style: AppText.muted(11.5, weight: FontWeight.w600)),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
