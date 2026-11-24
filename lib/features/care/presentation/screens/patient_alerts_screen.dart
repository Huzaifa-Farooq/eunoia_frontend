import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/brand_colors.dart';
import '../../../../core/utils/format.dart';
import '../../../../core/offline/cached_load.dart';
import '../../../../core/widgets/aurora.dart';
import '../../../../core/widgets/offline_banner.dart';
import '../../../auth/auth_service.dart';
import '../../care_service.dart';
import '../../domain/care_models.dart';
import 'patient_shell.dart';

/// Missed reminders and help requests, newest first.
class PatientAlertsScreen extends StatefulWidget {
  const PatientAlertsScreen({super.key, required this.tokens, required this.header, required this.changes});

  final AuthTokens tokens;
  final PatientHeaderData header;
  final ValueNotifier<int> changes;

  @override
  State<PatientAlertsScreen> createState() => _PatientAlertsScreenState();
}

class _PatientAlertsScreenState extends State<PatientAlertsScreen> {
  final CareService _careService = CareService();

  List<CareAlert> _alerts = const [];
  bool _onlyOpen = true;
  bool _isLoading = true;

  /// Asking the server for the latest; what is on screen meanwhile is the saved data.
  bool _refreshing = false;
  bool _loaded = false;
  String? _error;

  /// The server could not be reached: what is shown is the saved data.
  bool _offline = false;

  @override
  void initState() {
    super.initState();
    widget.changes.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    widget.changes.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = !_loaded; // the skeleton is only for the very first load
      _refreshing = true;
      _error = null;
    });
    try {
      // saved data shows straight away (and while offline), then the server's replaces it
      final offline = await loadCachedThenFresh<List<CareAlert>>(
        fetch: ({required cacheOnly}) => _careService.listAlerts(
          accessToken: widget.tokens.accessToken,
          patientId: widget.header.link.userId,
          onlyOpen: _onlyOpen,
          cacheOnly: cacheOnly,
        ),
        onData: (data, {required fromCache}) {
          if (!mounted) return;
          setState(() {
            _alerts = data;
            _isLoading = false;
            _loaded = true;
          });
        },
      );
      if (mounted) setState(() => _offline = offline);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _refreshing = false;
        });
      }
    }
  }

  Future<void> _handle(CareAlert alert) async {
    try {
      await _careService.handleAlert(accessToken: widget.tokens.accessToken, alertId: alert.id);
      widget.changes.value++;
    } catch (e) {
      if (mounted) setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuroraPage(
      child: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.only(bottom: navClearance(context)),
          children: [
            PatientPageHeader(data: widget.header, title: 'Alerts', updating: _refreshing && !_isLoading),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Row(
                children: [
                  _Pill(label: 'Open', selected: _onlyOpen, onTap: () => _setFilter(true)),
                  const SizedBox(width: 8),
                  _Pill(label: 'All', selected: !_onlyOpen, onTap: () => _setFilter(false)),
                ],
              ),
            ),
            if (_offline)
              OfflineBanner(hasData: _alerts.isNotEmpty, onRetry: _load, margin: const EdgeInsets.fromLTRB(20, 0, 20, 12)),
            if (_error != null) ErrorBanner(message: _error!, margin: const EdgeInsets.fromLTRB(20, 0, 20, 12)),
            if (_isLoading && _alerts.isEmpty)
              const Padding(padding: EdgeInsets.symmetric(horizontal: 20), child: SkeletonBox(height: 90, radius: 18))
            else if (_alerts.isEmpty)
              EmptyState(
                icon: Icons.verified_outlined,
                iconColor: BrandColors.success,
                title: _onlyOpen ? 'All clear' : 'No alerts yet',
                message: _onlyOpen
                    ? 'Nothing needs your attention for ${widget.header.name} right now.'
                    : 'Missed reminders and help requests will show up here.',
              )
            else
              ..._alerts.map(
                (a) => Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                  child: _AlertCard(alert: a, onHandle: a.isOpen ? () => _handle(a) : null),
                ),
              ),
          ],
        ),
      ),
    );
  }

  void _setFilter(bool onlyOpen) {
    if (onlyOpen == _onlyOpen) return;
    setState(() => _onlyOpen = onlyOpen);
    _load();
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
        decoration: BoxDecoration(
          color: selected ? BrandColors.navy : BrandColors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: selected ? BrandColors.navy : BrandColors.grey),
        ),
        child: Text(label,
            style: AppText.text(13, weight: FontWeight.w700, color: selected ? BrandColors.onAccent : BrandColors.textMuted)),
      ),
    );
  }
}

class _AlertCard extends StatelessWidget {
  const _AlertCard({required this.alert, this.onHandle});

  final CareAlert alert;
  final VoidCallback? onHandle;

  @override
  Widget build(BuildContext context) {
    final open = alert.isOpen;
    final (icon, color, soft) = alert.isHelp
        ? (Icons.sos_rounded, BrandColors.catPersonal, BrandColors.catPersonalSoft)
        : (Icons.medication_outlined, BrandColors.danger, BrandColors.dangerSoft);

    return AuroraCard(
      radius: 18,
      borderColor: open ? color : BrandColors.grey,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: open ? soft : BrandColors.successSoft, borderRadius: BorderRadius.circular(12)),
                child: Icon(open ? icon : Icons.check_rounded, size: 20, color: open ? color : BrandColors.success),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(alert.isHelp ? 'Help button pressed' : 'Reminder missed',
                        style: AppText.text(15, weight: FontWeight.w700, color: open ? color : BrandColors.navy)),
                    const SizedBox(height: 2),
                    Text(alert.message, style: AppText.text(13.5)),
                    const SizedBox(height: 4),
                    Text(
                      open
                          ? '${formatShortDate(alert.createdAt)} · ${formatTime(alert.createdAt)}'
                          : 'Handled ${formatAgo(alert.handledAt!)}',
                      style: AppText.muted(12),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (onHandle != null) ...[
            const SizedBox(height: 12),
            GhostButton(label: 'Mark as handled', icon: Icons.check_rounded, height: 44, onPressed: onHandle),
          ],
        ],
      ),
    );
  }
}
