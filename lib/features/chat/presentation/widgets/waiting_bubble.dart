import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/brand_colors.dart';
import 'message_bubble.dart';

/// Shown while the assistant is working on a reply.
class WaitingBubble extends StatefulWidget {
  const WaitingBubble({super.key, this.label = 'Working on it…'});

  final String label;

  @override
  State<WaitingBubble> createState() => _WaitingBubbleState();
}

class _WaitingBubbleState extends State<WaitingBubble> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..repeat();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AgentStatusBubble(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedBuilder(
            animation: _ctrl,
            builder: (context, _) => Row(
              children: List.generate(3, (i) {
                final phase = (_ctrl.value - i * 0.2) % 1.0;
                final strength = phase < 0.5 ? phase * 2 : (1 - phase) * 2;
                return Container(
                  width: 8,
                  height: 8,
                  margin: const EdgeInsets.only(right: 5),
                  decoration: BoxDecoration(
                    color: BrandColors.blue.withValues(alpha: 0.25 + 0.75 * strength),
                    shape: BoxShape.circle,
                  ),
                );
              }),
            ),
          ),
          const SizedBox(width: 6),
          Text(widget.label, style: AppText.muted(13.5, weight: FontWeight.w600)),
        ],
      ),
    );
  }
}
