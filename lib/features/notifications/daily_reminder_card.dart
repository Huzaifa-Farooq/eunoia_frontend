import 'package:flutter/material.dart';

import '../../core/theme/brand_colors.dart';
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
    if (!mounted) return;
    setState(() {
      _daily = daily;
      _before = before;
      _time = time;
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

    const titleStyle = TextStyle(color: BrandColors.navy, fontWeight: FontWeight.w600);
    const subtitleStyle = TextStyle(color: BrandColors.hint, fontSize: 12);

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: BrandColors.chatInputBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.notifications_active_outlined, color: BrandColors.blue),
              SizedBox(width: 10),
              Text('Reminders', style: titleStyle),
            ],
          ),
          SwitchListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: const Text('Morning summary', style: titleStyle),
            subtitle: const Text("A summary of each day's memories", style: subtitleStyle),
            value: _daily,
            onChanged: _loaded ? (v) => _update(daily: v) : null,
          ),
          if (_daily)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _pickTime,
                icon: const Icon(Icons.schedule, size: 18),
                label: Text('Morning time: ${_time.format(context)}'),
              ),
            ),
          SwitchListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: const Text('1 hour before', style: titleStyle),
            subtitle: const Text('A reminder before each memory with a date', style: subtitleStyle),
            value: _before,
            onChanged: _loaded ? (v) => _update(before: v) : null,
          ),
        ],
      ),
    );
  }
}