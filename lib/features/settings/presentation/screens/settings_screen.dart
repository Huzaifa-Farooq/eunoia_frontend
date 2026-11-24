import 'package:flutter/material.dart';

import '../../../../core/config/api_config.dart';
import '../../../../core/offline/cached_load.dart';
import '../../../../core/settings/app_preferences.dart';
import '../../../../core/theme/brand_colors.dart';
import '../../../../core/widgets/aurora.dart';
import '../../../../core/widgets/offline_banner.dart';
import '../../../auth/auth_service.dart';
import '../../../care/care_service.dart';
import '../../../care/presentation/screens/my_reminders_screen.dart';
import '../../../notifications/daily_reminder_card.dart';
import '../../settings_service.dart';
import '../widgets/settings_widgets.dart';
import 'people_i_care_for_screen.dart';
import 'share_with_caretaker_screen.dart';

const _appVersion = '1.0.0';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.tokens,
    required this.onLogout,
    required this.onNameChanged,
    required this.onOpenAccounts,
    required this.onOpenPatient,
    required this.onAddPatient,
    this.opened,
  });

  /// Fires each time this tab is opened: the page then asks the server for the latest.
  final Listenable? opened;

  final AuthTokens tokens;
  final VoidCallback onLogout;
  final ValueChanged<String> onNameChanged;
  final VoidCallback onOpenAccounts;
  final ValueChanged<CareLink> onOpenPatient;
  final Future<void> Function() onAddPatient;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final SettingsService _settingsService = SettingsService();
  final CareService _careService = CareService();

  UserProfile? _profile;
  int? _patientCount;
  int? _caretakerCount;
  bool _isLoading = true;

  /// The server could not be reached: what is shown is the saved data.
  bool _offline = false;
  bool _savingReports = false;

  /// Matches the server's longest allowed report range.
  static const int _maxReportRangeDays = 92;
  bool _sendingTest = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
    widget.opened?.addListener(_onOpened);
  }

  @override
  void dispose() {
    widget.opened?.removeListener(_onOpened);
    super.dispose();
  }

  void _onOpened() {
    if (!_isLoading) _load();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final token = widget.tokens.accessToken;
      // the saved profile shows straight away (and while offline), then the server's replaces it
      final offline = await loadCachedThenFresh<(UserProfile, List<CareLink>, List<CareLink>)>(
        fetch: ({required cacheOnly}) async {
          final profile = await _settingsService.getMe(accessToken: token, cacheOnly: cacheOnly);
          final caretakers = await _careService.listCaretakers(accessToken: token, cacheOnly: cacheOnly);
          // accounts set up for a patient cannot look after others
          final patients = profile.isPatient
              ? const <CareLink>[]
              : await _careService.listPatients(accessToken: token, cacheOnly: cacheOnly);
          return (profile, caretakers, patients);
        },
        onData: (data, {required fromCache}) {
          if (!mounted) return;
          setState(() {
            _profile = data.$1;
            _caretakerCount = data.$2.length;
            _patientCount = data.$3.length;
          });
        },
      );
      if (mounted) setState(() => _offline = offline);
    } catch (e) {
      if (mounted) {
        setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _editName() async {
    final profile = _profile;
    if (profile == null) return;

    final updated = await showAuroraSheet<UserProfile>(
      context: context,
      title: 'Edit name',
      subtitle: 'This is how Eunoia and your caretakers see you.',
      children: [
        EditNameForm(
          initialName: profile.name,
          onSave: (name) => _settingsService.updateName(accessToken: widget.tokens.accessToken, name: name),
        ),
      ],
    );

    if (updated != null && mounted) {
      setState(() => _profile = updated);
      widget.onNameChanged(updated.name);
      _showSnack('Name updated');
    }
  }

  Future<void> _setReportEmails({bool? daily, bool? weekly}) async {
    setState(() => _savingReports = true);
    try {
      final updated = await _settingsService.updateReportEmails(
        accessToken: widget.tokens.accessToken,
        daily: daily,
        weekly: weekly,
      );
      if (!mounted) return;
      setState(() => _profile = updated);
      final on = (daily ?? weekly)!;
      _showSnack('${daily != null ? 'Daily' : 'Weekly'} report email turned ${on ? 'on' : 'off'}');
    } catch (e) {
      if (mounted) setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _savingReports = false);
    }
  }

  Future<void> _sendTestReport() async {
    final useRange = await showAuroraSheet<bool>(
      context: context,
      title: 'Send a report now',
      subtitle: 'Pick one day, or a range of days to cover in one report.',
      children: [
        Builder(
          builder: (sheetContext) => SettingsTile(
            icon: Icons.today_rounded,
            iconColor: BrandColors.blue,
            iconBg: BrandColors.blueSoft,
            title: 'A single day',
            subtitle: 'The report for one date',
            onTap: () => Navigator.of(sheetContext).pop(false),
          ),
        ),
        Builder(
          builder: (sheetContext) => SettingsTile(
            icon: Icons.date_range_rounded,
            iconColor: BrandColors.blue,
            iconBg: BrandColors.blueSoft,
            title: 'A date range',
            subtitle: 'One report from a start date to an end date (up to $_maxReportRangeDays days)',
            onTap: () => Navigator.of(sheetContext).pop(true),
          ),
        ),
      ],
    );
    if (useRange == null || !mounted) return;

    final now = DateTime.now();
    final yesterday = now.subtract(const Duration(days: 1));
    DateTime? start;
    DateTime? end;
    if (useRange) {
      final range = await showDateRangePicker(
        context: context,
        initialDateRange: DateTimeRange(start: now.subtract(const Duration(days: 7)), end: yesterday),
        firstDate: DateTime(now.year - 1),
        lastDate: now,
        helpText: 'Report for which days?',
        saveText: 'Send report',
      );
      if (range == null || !mounted) return;
      if (range.end.difference(range.start).inDays >= _maxReportRangeDays) {
        _showSnack('Pick a range of $_maxReportRangeDays days or fewer');
        return;
      }
      start = range.start;
      end = range.end;
    } else {
      start = await showDatePicker(
        context: context,
        initialDate: yesterday,
        firstDate: DateTime(now.year - 1),
        lastDate: now,
        helpText: 'Report for which day?',
        confirmText: 'Send report',
      );
      if (start == null || !mounted) return;
    }

    setState(() => _sendingTest = true);
    try {
      final email = await _settingsService.sendTestReport(
        accessToken: widget.tokens.accessToken,
        date: start,
        endDate: end,
      );
      if (mounted) _showSnack('Report sent to $email');
    } catch (e) {
      if (mounted) setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _sendingTest = false);
    }
  }

  Future<void> _changePassword() async {
    final changed = await showAuroraSheet<bool>(
      context: context,
      title: 'Change password',
      subtitle: 'Use at least 6 characters.',
      children: [
        ChangePasswordForm(
          onSave: (current, next) => _settingsService.changePassword(
            accessToken: widget.tokens.accessToken,
            currentPassword: current,
            newPassword: next,
          ),
        ),
      ],
    );

    if (changed == true && mounted) _showSnack('Password changed');
  }

  Future<void> _openShare() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => ShareWithCaretakerScreen(tokens: widget.tokens)),
    );
    _load(); // counts may have changed
  }

  Future<void> _openPeople() async {
    final opened = await Navigator.of(context).push<CareLink>(
      MaterialPageRoute(
        builder: (_) => PeopleICareForScreen(tokens: widget.tokens, onAddPatient: widget.onAddPatient),
      ),
    );
    if (opened != null) {
      widget.onOpenPatient(opened);
    } else {
      _load();
    }
  }

  String _countText(int? count, String one, String many, String none) {
    if (count == null) return none;
    if (count == 0) return none;
    return count == 1 ? '1 $one' : '$count $many';
  }

  Future<void> _logout() async {
    final confirmed = await showAuroraConfirm(
      context: context,
      icon: Icons.logout_rounded,
      title: 'Log out?',
      message: 'You will need to sign in again to see your memories on this phone.',
      confirmLabel: 'Log out',
    );
    if (confirmed == true) widget.onLogout();
  }

  void _showSnack(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    final profile = _profile;

    return AuroraPage(
      child: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.only(bottom: navClearance(context)),
          children: [
            PageHeader(
              eyebrow: 'ACCOUNT & PREFERENCES',
              title: 'Settings',
              titleSize: 28,
              updating: _isLoading && profile != null,
            ),
            if (_offline && !_isLoading)
              OfflineBanner(hasData: profile != null, onRetry: _load, margin: const EdgeInsets.fromLTRB(20, 0, 20, 12)),
            if (_error != null)
              ErrorBanner(
                message: _error!,
                margin: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                onClose: () => setState(() => _error = null),
              ),

            // ── Profile ─────────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: _isLoading && profile == null
                  ? const ProfileCardSkeleton()
                  : ProfileCard(
                      name: profile?.name.isNotEmpty == true ? profile!.name : widget.tokens.userName,
                      email: profile?.email ?? '',
                      role: profile?.role ?? 'user',
                      onEdit: profile == null ? null : _editName,
                    ),
            ),

            // ── Accounts ────────────────────────────────────────────
            const SettingsSectionTitle('Accounts'),
            SettingsGroup(
              children: [
                if (!(profile?.isPatient ?? false)) ...[
                  SettingsTile(
                    icon: Icons.swap_horiz_rounded,
                    iconColor: BrandColors.blue,
                    iconBg: BrandColors.blueSoft,
                    title: 'Switch account',
                    subtitle: 'You and the people you care for',
                    onTap: widget.onOpenAccounts,
                  ),
                  SettingsTile(
                    icon: Icons.people_alt_outlined,
                    iconColor: BrandColors.catPersonal,
                    iconBg: BrandColors.catPersonalSoft,
                    title: 'People I care for',
                    subtitle: _countText(_patientCount, 'person', 'people', 'Add a parent, grandparent or patient'),
                    onTap: profile == null ? null : _openPeople,
                  ),
                ],
                SettingsTile(
                  icon: Icons.alarm_rounded,
                  iconColor: BrandColors.blue,
                  iconBg: BrandColors.blueSoft,
                  title: 'My reminders',
                  subtitle: 'Reminders for yourself, and ones your caretakers set',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(builder: (_) => MyRemindersScreen(tokens: widget.tokens)),
                  ),
                ),
                SettingsTile(
                  icon: Icons.favorite_border_rounded,
                  iconColor: BrandColors.catPersonal,
                  iconBg: BrandColors.catPersonalSoft,
                  title: 'Share my account',
                  subtitle: _countText(_caretakerCount, 'caretaker looks after you', 'caretakers look after you',
                      'Let family see your memories and set reminders'),
                  onTap: profile == null ? null : _openShare,
                ),
              ],
            ),

            // ── Notifications ───────────────────────────────────────────
            const SettingsSectionTitle('Notifications'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: DailyReminderCard(tokens: widget.tokens),
            ),

            // ── Email reports (caretakers) ──────────────────────────────
            if (profile != null && !profile.isPatient) ...[
              const SettingsSectionTitle('Email reports'),
              SettingsGroup(
                children: [
                  SettingsTile(
                    icon: Icons.today_rounded,
                    iconColor: BrandColors.success,
                    iconBg: BrandColors.successSoft,
                    title: 'Daily report',
                    subtitle: 'Every night at 12:00 AM · reminders and their status, as Excel',
                    trailing: Switch(
                      value: profile.emailDailyReport,
                      activeTrackColor: BrandColors.blue,
                      onChanged: _savingReports ? null : (v) => _setReportEmails(daily: v),
                    ),
                  ),
                  SettingsTile(
                    icon: Icons.date_range_rounded,
                    iconColor: BrandColors.catStudy,
                    iconBg: BrandColors.catStudySoft,
                    title: 'Weekly report',
                    subtitle: 'Mondays at 12:00 AM · the week before',
                    trailing: Switch(
                      value: profile.emailWeeklyReport,
                      activeTrackColor: BrandColors.blue,
                      onChanged: _savingReports ? null : (v) => _setReportEmails(weekly: v),
                    ),
                  ),
                  SettingsTile(
                    icon: Icons.outgoing_mail,
                    iconColor: BrandColors.blue,
                    iconBg: BrandColors.blueSoft,
                    title: _sendingTest ? 'Sending…' : 'Send a report now',
                    subtitle: (_patientCount ?? 0) == 0
                        ? 'Add someone you care for to get reports'
                        : 'Pick a day or a date range · sent to ${profile.email}',
                    onTap: _sendingTest || (_patientCount ?? 0) == 0 ? null : _sendTestReport,
                  ),
                ],
              ),
            ],

            // ── Display ─────────────────────────────────────────────────
            const SettingsSectionTitle('Display'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: ValueListenableBuilder<TextSizeOption>(
                valueListenable: AppPreferences.instance.textSize,
                builder: (context, size, _) => TextSizePicker(
                  value: size,
                  onChanged: AppPreferences.instance.setTextSize,
                ),
              ),
            ),

            // ── Account ─────────────────────────────────────────────────
            const SettingsSectionTitle('Account'),
            SettingsGroup(
              children: [
                if (profile?.hasPassword ?? true)
                  SettingsTile(
                    icon: Icons.lock_outline_rounded,
                    iconColor: BrandColors.blue,
                    iconBg: BrandColors.blueSoft,
                    title: 'Change password',
                    onTap: profile == null ? null : _changePassword,
                  ),
                SettingsTile(
                  icon: Icons.logout_rounded,
                  iconColor: BrandColors.danger,
                  iconBg: BrandColors.dangerSoft,
                  title: 'Log out',
                  titleColor: BrandColors.danger,
                  showChevron: false,
                  onTap: _logout,
                ),
              ],
            ),

            // ── About ───────────────────────────────────────────────────
            const SettingsSectionTitle('About'),
            SettingsGroup(
              children: [
                const SettingsTile(
                  icon: Icons.info_outline_rounded,
                  iconColor: BrandColors.textMuted,
                  iconBg: BrandColors.catOtherSoft,
                  title: 'Eunoia',
                  trailingText: 'Version $_appVersion',
                  showChevron: false,
                ),
                SettingsTile(
                  icon: Icons.dns_outlined,
                  iconColor: BrandColors.textMuted,
                  iconBg: BrandColors.catOtherSoft,
                  title: 'Server',
                  subtitle: ApiConfig.baseUrl.replaceFirst(RegExp(r'^https?://'), ''),
                  showChevron: false,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
