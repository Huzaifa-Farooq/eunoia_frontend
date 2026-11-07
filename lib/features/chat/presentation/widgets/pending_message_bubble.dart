import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/brand_colors.dart';

/// The user's message while it is being sent.
class PendingMessageBubble extends StatelessWidget {
  const PendingMessageBubble({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: 0.6,
      child: Align(
        alignment: Alignment.centerRight,
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 5),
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
          child: Text(text, style: AppText.text(15, height: 1.45)),
        ),
      ),
    );
  }
}
