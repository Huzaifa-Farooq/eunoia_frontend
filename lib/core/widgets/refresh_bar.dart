import 'package:flutter/material.dart';

import '../offline/api_cache.dart';
import '../theme/brand_colors.dart';

/// Thin bar at the top of the screen while fresh data is being fetched. The saved data stays
/// visible underneath until the answer arrives.
class RefreshBar extends StatelessWidget {
  const RefreshBar({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: ApiCache.instance.pending,
      builder: (context, count, _) => IgnorePointer(
        child: AnimatedOpacity(
          opacity: count > 0 ? 1 : 0,
          duration: const Duration(milliseconds: 200),
          child: const LinearProgressIndicator(
            minHeight: 3,
            color: BrandColors.blue,
            backgroundColor: BrandColors.transparent,
          ),
        ),
      ),
    );
  }
}
