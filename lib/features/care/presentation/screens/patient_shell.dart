import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/brand_colors.dart';
import '../../../../core/widgets/aurora.dart';
import '../../../auth/auth_service.dart';
import '../../../settings/settings_service.dart';
import '../../care_service.dart';
import '../widgets/care_widgets.dart';
import 'add_reminder_screen.dart';
import 'patient_alerts_screen.dart';
import 'patient_memories_screen.dart';
import 'patient_overview_screen.dart';
import 'patient_reminders_screen.dart';

/// What a caretaker sees after switching to someone they care for.
class PatientShell extends StatefulWidget {
  const PatientShell({
    super.key,
    required this.tokens,
    required this.link,
    required this.onSwitchAccount,
    required this.onBackToSelf,
  });

  final AuthTokens tokens;
  final CareLink link;
  final VoidCallback onSwitchAccount;
  final VoidCallback onBackToSelf;

  @override
  State<PatientShell> createState() => _PatientShellState();
}

class _PatientShellState extends State<PatientShell> {
  /// Bumped whenever data changes so every tab reloads.
  final ValueNotifier<int> _changes = ValueNotifier(0);
  int _tab = 0;
  int? _myUserId;

  @override
  void initState() {
    super.initState();
    final settings = SettingsService();
    final token = widget.tokens.accessToken;
    // offline: fall back to the saved profile
    settings.getMe(accessToken: token).catchError((_) => settings.getMe(accessToken: token, cacheOnly: true)).then((me) {
      if (mounted) setState(() => _myUserId = me.id);
    }).catchError((_) {});
  }

  @override
  void dispose() {
    _changes.dispose();
    super.dispose();
  }

  /// Opening a tab asks the server for the latest (saved data stays on screen meanwhile).
  void _openTab(int tab) {
    if (tab == _tab) return;
    setState(() => _tab = tab);
    _changes.value++;
  }

  Future<void> _newReminder() async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => AddReminderScreen(tokens: widget.tokens, patientId: widget.link.userId, patientName: widget.link.name)),
    );
    if (saved == true) {
      _changes.value++;
      setState(() => _tab = 1);
    }
  }

  @override
  Widget build(BuildContext context) {
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    final header = PatientHeaderData(
      link: widget.link,
      onSwitch: widget.onSwitchAccount,
      onBackToSelf: widget.onBackToSelf,
    );

    final pages = [
      PatientOverviewScreen(
        tokens: widget.tokens,
        header: header,
        changes: _changes,
        myUserId: _myUserId,
        onOpenTab: _openTab,
        onNewReminder: _newReminder,
      ),
      PatientRemindersScreen(tokens: widget.tokens, header: header, changes: _changes, onNewReminder: _newReminder),
      PatientMemoriesScreen(tokens: widget.tokens, header: header, changes: _changes, myUserId: _myUserId),
      PatientAlertsScreen(tokens: widget.tokens, header: header, changes: _changes),
    ];

    return Scaffold(
      backgroundColor: BrandColors.chatBackground,
      resizeToAvoidBottomInset: false,
      body: Stack(
        children: [
          IndexedStack(index: _tab, children: pages),
          if (!keyboardOpen)
            Align(
              alignment: Alignment.bottomCenter,
              child: FloatingNavBar(
                currentIndex: _tab,
                onTap: _openTab,
                items: const [
                  (icon: Icons.dashboard_outlined, activeIcon: Icons.dashboard_rounded, label: 'Overview'),
                  (icon: Icons.notifications_none_rounded, activeIcon: Icons.notifications_rounded, label: 'Reminders'),
                  (icon: Icons.timeline_rounded, activeIcon: Icons.timeline_rounded, label: 'Memories'),
                  (icon: Icons.warning_amber_rounded, activeIcon: Icons.warning_rounded, label: 'Alerts'),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Shared bits every patient tab needs for its header.
class PatientHeaderData {
  const PatientHeaderData({required this.link, required this.onSwitch, required this.onBackToSelf});

  final CareLink link;
  final VoidCallback onSwitch;
  final VoidCallback onBackToSelf;

  String get name => displayLabel(link.name.trim().isEmpty ? 'Unnamed' : link.name.trim());
}

/// "Viewing Fatima" bar + page header with the patient's avatar and a switch button.
class PatientPageHeader extends StatelessWidget {
  const PatientPageHeader({super.key, required this.data, required this.title, this.subtitle, this.updating = false});

  /// Saved data is shown while the latest is being fetched.
  final bool updating;
  final PatientHeaderData data;
  final String title;
  final Widget? subtitle;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // tells the caretaker whose data they are looking at, and how to get back
        Container(
          margin: const EdgeInsets.fromLTRB(20, 8, 20, 0),
          padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
          decoration: BoxDecoration(
            color: BrandColors.catPersonalSoft,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: [
              const Icon(Icons.favorite_rounded, size: 15, color: BrandColors.catPersonal),
              const SizedBox(width: 8),
              Expanded(
                child: Text('Viewing ${data.name}\'s account',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.text(13, weight: FontWeight.w700, color: BrandColors.catPersonal)),
              ),
              TextButton.icon(
                onPressed: data.onBackToSelf,
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  foregroundColor: BrandColors.catPersonal,
                ),
                icon: const Icon(Icons.undo_rounded, size: 16),
                label: Text('Back to you', style: AppText.text(13, weight: FontWeight.w800, color: BrandColors.catPersonal)),
              ),
            ],
          ),
        ),
        PageHeader(
          eyebrow: data.link.relationshipType == null
              ? 'CARING FOR'
              : 'CARING FOR · ${data.link.relationshipType!.toUpperCase()}',
          title: title,
          titleSize: 24,
          subtitle: subtitle,
          updating: updating,
          leading: GestureDetector(onTap: data.onSwitch, child: PersonAvatar(name: data.name, size: 46)),
          actions: [
            SquareIconButton(icon: Icons.swap_horiz_rounded, tooltip: 'Switch account', onPressed: data.onSwitch),
          ],
        ),
      ],
    );
  }
}
