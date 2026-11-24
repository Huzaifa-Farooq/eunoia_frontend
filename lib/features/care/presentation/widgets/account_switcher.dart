import 'package:flutter/material.dart';

import '../../../../core/offline/cached_load.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/brand_colors.dart';
import '../../../../core/widgets/aurora.dart';
import '../../../auth/auth_service.dart';
import '../../care_service.dart';
import 'care_widgets.dart';

/// What the person picked in the account switcher.
sealed class AccountChoice {
  const AccountChoice();
}

class SelfAccount extends AccountChoice {
  const SelfAccount();
}

class PatientAccount extends AccountChoice {
  const PatientAccount(this.link);
  final CareLink link;
}

class AddPatientChoice extends AccountChoice {
  const AddPatientChoice();
}

class ShareAccountChoice extends AccountChoice {
  const ShareAccountChoice();
}

/// Instagram-style account list: you, the people you care for, add patient, share.
Future<AccountChoice?> showAccountSwitcher({
  required BuildContext context,
  required AuthTokens tokens,
  int? viewingPatientId,
}) {
  return showAuroraSheet<AccountChoice>(
    context: context,
    title: 'Accounts',
    subtitle: 'Switch between your own memories and the people you look after.',
    children: [_AccountList(tokens: tokens, viewingPatientId: viewingPatientId)],
  );
}

class _AccountList extends StatefulWidget {
  const _AccountList({required this.tokens, required this.viewingPatientId});

  final AuthTokens tokens;
  final int? viewingPatientId;

  @override
  State<_AccountList> createState() => _AccountListState();
}

class _AccountListState extends State<_AccountList> {
  final CareService _careService = CareService();

  List<CareLink>? _patients;
  Map<int, int> _openAlerts = const {};
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final token = widget.tokens.accessToken;
      // the saved list shows straight away (and while offline), then the server's replaces it
      final offline = await loadCachedThenFresh<(List<CareLink>, Map<int, int>)>(
        fetch: ({required cacheOnly}) async {
          final patients = await _careService.listPatients(accessToken: token, cacheOnly: cacheOnly);
          final counts = await Future.wait(patients.map((p) async {
            try {
              final alerts = await _careService.listAlerts(
                accessToken: token,
                patientId: p.userId,
                onlyOpen: true,
                cacheOnly: cacheOnly,
              );
              return MapEntry(p.userId, alerts.length);
            } catch (_) {
              return MapEntry(p.userId, 0);
            }
          }));
          return (patients, Map.fromEntries(counts));
        },
        onData: (data, {required fromCache}) {
          if (!mounted) return;
          setState(() {
            _patients = data.$1;
            _openAlerts = data.$2;
          });
        },
      );
      if (mounted && offline && _patients == null) {
        setState(() => _error = "You're offline. Nothing saved here yet.");
      }
    } catch (e) {
      // with a saved list on screen, a failed refresh is not worth replacing it with an error
      if (mounted && _patients == null) setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    }
  }

  void _pick(AccountChoice choice) => Navigator.of(context).pop(choice);

  @override
  Widget build(BuildContext context) {
    final selfName = widget.tokens.userName.trim().isEmpty ? 'You' : displayLabel(widget.tokens.userName.trim());

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _AccountRow(
          avatar: PersonAvatar(name: selfName, isSelf: true),
          title: selfName,
          subtitle: 'Your own memories',
          selected: widget.viewingPatientId == null,
          onTap: () => _pick(const SelfAccount()),
        ),
        const SizedBox(height: 16),
        Text('PEOPLE YOU CARE FOR', style: AppText.eyebrow()),
        const SizedBox(height: 8),
        if (_error != null)
          ErrorBanner(message: _error!, margin: const EdgeInsets.only(bottom: 8))
        else if (_patients == null)
          const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: SkeletonBox(height: 64, radius: 16),
          )
        else if (_patients!.isEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text('No one yet. Add a parent, grandparent or patient you look after.',
                style: AppText.muted(13.5).copyWith(height: 1.4)),
          )
        else
          ..._patients!.map(
            (p) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _AccountRow(
                avatar: PersonAvatar(name: p.name),
                title: displayLabel(p.name.trim().isEmpty ? 'Unnamed' : p.name.trim()),
                subtitle: p.relationshipType ?? 'Linked',
                badge: _openAlerts[p.userId] ?? 0,
                selected: widget.viewingPatientId == p.userId,
                onTap: () => _pick(PatientAccount(p)),
              ),
            ),
          ),
        const SizedBox(height: 4),
        _ActionRow(
          icon: Icons.person_add_alt_1_rounded,
          title: 'Add patient',
          subtitle: 'Link their phone or create an account for them',
          onTap: () => _pick(const AddPatientChoice()),
        ),
        const SizedBox(height: 8),
        _ActionRow(
          icon: Icons.favorite_border_rounded,
          title: 'Share my account',
          subtitle: 'Let someone look after you',
          onTap: () => _pick(const ShareAccountChoice()),
        ),
      ],
    );
  }
}

class _AccountRow extends StatelessWidget {
  const _AccountRow({
    required this.avatar,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
    this.badge = 0,
  });

  final Widget avatar;
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;
  final int badge;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? BrandColors.chatAgentBubble : BrandColors.fill,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: selected ? BrandColors.blue : BrandColors.grey, width: selected ? 1.5 : 1),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              avatar,
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.text(15.5, weight: FontWeight.w700)),
                    Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.muted(12.5)),
                  ],
                ),
              ),
              if (badge > 0) ...[CountBadge(badge), const SizedBox(width: 8)],
              if (selected) const Icon(Icons.check_circle_rounded, color: BrandColors.blue),
            ],
          ),
        ),
      ),
    );
  }
}

class _ActionRow extends StatelessWidget {
  const _ActionRow({required this.icon, required this.title, required this.subtitle, required this.onTap});

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: BrandColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: BrandColors.chatInputBorder),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: const BoxDecoration(color: BrandColors.blueSoft, shape: BoxShape.circle),
                child: Icon(icon, size: 21, color: BrandColors.blue),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: AppText.text(15, weight: FontWeight.w700, color: BrandColors.blue)),
                    Text(subtitle, style: AppText.muted(12.5)),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: BrandColors.hint),
            ],
          ),
        ),
      ),
    );
  }
}
