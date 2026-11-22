import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../theme/brand_colors.dart';

/// "You're offline" strip shown above a page's saved data.
class OfflineBanner extends StatelessWidget {
  const OfflineBanner({
    super.key,
    this.hasData = true,
    this.onRetry,
    this.margin = const EdgeInsets.fromLTRB(16, 0, 16, 10),
  });

  /// False when nothing was saved yet, so there is nothing to show.
  final bool hasData;
  final VoidCallback? onRetry;
  final EdgeInsets margin;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: margin,
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
      decoration: BoxDecoration(
        color: BrandColors.warningSoft,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: BrandColors.warning.withValues(alpha: 0.45)),
      ),
      child: Row(
        children: [
          const Icon(Icons.cloud_off_rounded, size: 19, color: BrandColors.warning),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              hasData ? "You're offline. Showing saved data." : "You're offline. Nothing saved here yet.",
              style: AppText.text(13.5, color: BrandColors.warning, weight: FontWeight.w600),
            ),
          ),
          if (onRetry != null)
            TextButton(
              onPressed: onRetry,
              style: TextButton.styleFrom(
                foregroundColor: BrandColors.warning,
                visualDensity: VisualDensity.compact,
              ),
              child: const Text('Retry'),
            ),
        ],
      ),
    );
  }
}
