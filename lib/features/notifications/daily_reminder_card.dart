import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/brand_colors.dart';
import '../../core/widgets/aurora.dart';
import '../auth/auth_service.dart';
import 'notification_service.dart';

class DailyReminderCard extends StatefulWidget {
  const DailyReminderCard({super.key, required this.tokens});

  final AuthTokens tokens;

  @override
  State<DailyReminderCard> createState() => _DailyReminderCardState();
}

class _DailyReminderCardState extends State<DailyReminderCard> {
  final _service = UpcomingNotificationService.instance;
  bool _daily = false;
  bool _before = false;
  bool _loaded = false;
  bool _blocked = false;
  TimeOfDay _time = const TimeOfDay(hour: 8, minute: 0);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final daily = await _service.isDailyEnabled();
    final before = await _service.isBeforeEnabled();
    final time = await _service.reminderTime();
    final allowed = await _service.hasPermission();
    if (!mounted) return;
    setState(() {
      _daily = daily;
      _before = before;
      _time = time;
      _blocked = !allowed;
      _loaded = true;
    });
  }

  Future<void> _update({bool? daily, bool? before, TimeOfDay? time}) async {
    final newDaily = daily ?? _daily;
    final newBefore = before ?? _before;
    final newTime = time ?? _time;

    final turningOn = (newDaily && !_daily) || (newBefore && !_before);
    if (turningOn) {
      final granted = await _service.requestPermission();
      if (mounted) setState(() => _blocked = !granted);
      if (!granted) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Notifications are blocked. Allow them in system settings.'),
          ),
        );
        return;
      }
    }

    setState(() {
      _daily = newDaily;
      _before = newBefore;
      _time = newTime;
    });
    await _service.saveSettings(daily: newDaily, before: newBefore, time: newTime);
    await _service.sync(widget.tokens);
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(context: context, initialTime: _time);
    if (picked != null) await _update(time: picked);
  }

  @override
  Widget build(BuildContext context) {
    if (!_service.isSupported) return const SizedBox.shrink();

    return AuroraCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Column(
        children: [
          _ReminderRow(
            icon: Icons.wb_sunny_outlined,
            iconColor: BrandColors.warning,
            iconBg: BrandColors.warningSoft,
            title: 'Morning summary',
            subtitle: "A summary of each day's memories",
            value: _daily,
            onChanged: _loaded ? (v) => _update(daily: v) : null,
          ),
          if (_daily)
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: _pickTime,
              child: Container(
                margin: const EdgeInsets.only(left: 48, bottom: 8),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(color: BrandColors.chatAgentBubble, borderRadius: BorderRadius.circular(12)),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.schedule_rounded, size: 16, color: BrandColors.blue),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text('Morning time: ${_time.format(context)}',
                          style: AppText.text(13, weight: FontWeight.w700, color: BrandColors.blue)),
                    ),
                    const SizedBox(width: 4),
                    const Icon(Icons.expand_more_rounded, size: 16, color: BrandColors.blue),
                  ],
                ),
              ),
            ),
          const Divider(height: 1, color: BrandColors.grey),
          _ReminderRow(
            icon: Icons.notifications_none_rounded,
            iconColor: BrandColors.catStudy,
            iconBg: BrandColors.catStudySoft,
            title: '1 hour before',
            subtitle: 'A reminder before each memory with a date',
            value: _before,
            onChanged: _loaded ? (v) => _update(before: v) : null,
          ),
          if (_blocked && (_daily || _before))
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(color: BrandColors.warningSoft, borderRadius: BorderRadius.circular(12)),
              child: Row(
                children: [
                  const Icon(Icons.notifications_off_outlined, size: 18, color: BrandColors.warning),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Notifications are blocked, so these reminders will not show. Allow them in your phone\'s Settings › Apps › Eunoia.',
                      style: AppText.text(12.5, weight: FontWeight.w600, color: BrandColors.warning),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _ReminderRow extends StatelessWidget {
  const _ReminderRow({
    required this.icon,
    required this.iconColor,
    required this.iconBg,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final Color iconColor;
  final Color iconBg;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(color: iconBg, borderRadius: BorderRadius.circular(11)),
            child: Icon(icon, size: 19, color: iconColor),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppText.text(14, weight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(subtitle, style: AppText.muted(12)),
              ],
            ),
          ),
          Switch(value: value, onChanged: onChanged),
        ],
      ),
    );
  }
}
