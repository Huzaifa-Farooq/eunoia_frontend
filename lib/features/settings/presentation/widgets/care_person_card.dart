import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/brand_colors.dart';
import '../../../../core/widgets/aurora.dart';
import '../../../care/care_service.dart';

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/// One linked person (a caretaker or a patient) with a remove button.
class CarePersonCard extends StatelessWidget {
  const CarePersonCard({super.key, required this.link, this.onRemove, this.onTap});

  final CareLink link;
  final VoidCallback? onRemove;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final name = link.name.trim().isEmpty ? 'Unnamed' : displayLabel(link.name.trim());
    final since = 'Linked ${link.linkedAt.day} ${_months[link.linkedAt.month - 1]} ${link.linkedAt.year}';
    final subtitle = [
      if (link.relationshipType != null && link.relationshipType!.isNotEmpty) link.relationshipType!,
      since,
    ].join(' · ');

    return AuroraCard(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: const BoxDecoration(color: BrandColors.catPersonalSoft, shape: BoxShape.circle),
            alignment: Alignment.center,
            child: Text(name[0].toUpperCase(), style: AppText.heading(19, color: BrandColors.catPersonal)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.text(15.5, weight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.muted(12.5)),
              ],
            ),
          ),
          if (onRemove != null)
            IconButton(
              tooltip: 'Remove',
              onPressed: onRemove,
              icon: const Icon(Icons.person_remove_outlined, color: BrandColors.danger, size: 21),
            ),
        ],
      ),
    );
  }
}
