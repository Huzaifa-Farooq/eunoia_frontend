import 'package:flutter/material.dart';

import '../../../../core/theme/brand_colors.dart';

class WaitingBubble extends StatelessWidget {
  const WaitingBubble();

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: BrandColors.chatAgentBubble,
          borderRadius: BorderRadius.circular(12),
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 12,
              height: 12,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            SizedBox(width: 6),
            Text(
              'Waiting for response...',
              style: TextStyle(color: BrandColors.hint, fontSize: 13),
            ),
          ],
        ),
      ),
    );
  }
}
