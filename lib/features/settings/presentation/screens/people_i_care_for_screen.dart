import 'package:flutter/material.dart';

import '../../../../core/offline/cached_load.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/brand_colors.dart';
import '../../../../core/widgets/aurora.dart';
import '../../../../core/widgets/offline_banner.dart';
import '../../../auth/auth_service.dart';
import '../../../care/care_service.dart';
import '../widgets/care_person_card.dart';

/// The people you look after. Tap one to open their account (pops with that [CareLink]).
class PeopleICareForScreen extends StatefulWidget {
  const PeopleICareForScreen({super.key, required this.tokens, required this.onAddPatient});

  final AuthTokens tokens;
  final Future<void> Function() onAddPatient;

  @override
  State<PeopleICareForScreen> createState() => _PeopleICareForScreenState();
}

class _PeopleICareForScreenState extends State<PeopleICareForScreen> {
  final CareService _careService = CareService();

  List<CareLink> _patients = const [];
  bool _isLoading = true;
  bool _loaded = false;

  /// The server could not be reached: the people shown are the saved ones.
  bool _offline = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadPatients();
  }

  Future<void> _loadPatients() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      // saved people show straight away (and while offline), then the server's replace them
      final offline = await loadCachedThenFresh<List<CareLink>>(
        fetch: ({required cacheOnly}) =>
            _careService.listPatients(accessToken: widget.tokens.accessToken, cacheOnly: cacheOnly),
        onData: (patients, {required fromCache}) {
          if (!mounted) return;
          setState(() {
            _patients = patients;
            _loaded = true;
          });
        },
      );
      if (mounted) setState(() => _offline = offline);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _addPatient() {
    // close this screen first so the new patient's account opens on top of the app
    Navigator.of(context).pop();
    widget.onAddPatient();
  }

  Future<void> _remove(CareLink link) async {
    final name = displayLabel(link.name);
    final confirmed = await showAuroraConfirm(
      context: context,
      icon: Icons.person_remove_outlined,
      title: 'Stop caring for $name?',
      message: 'You will no longer see $name\'s memories, reminders or alerts. They can link you again with a new code.',
      confirmLabel: 'Remove',
    );
    if (confirmed != true) return;

    try {
      await _careService.removeLink(accessToken: widget.tokens.accessToken, linkId: link.linkId);
      await _loadPatients();
    } catch (e) {
      if (mounted) setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuroraPage(
      child: RefreshIndicator(
        onRefresh: _loadPatients,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(bottom: 32),
          children: [
            PageHeader(
              title: 'People I care for',
              titleSize: 22,
              updating: _isLoading && _loaded,
              leading: SquareIconButton(
                icon: Icons.arrow_back_rounded,
                tooltip: 'Back',
                onPressed: () => Navigator.of(context).pop(),
              ),
            ),
            if (_error != null)
              ErrorBanner(
                message: _error!,
                margin: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                onClose: () => setState(() => _error = null),
              ),
            if (_offline && !_isLoading)
              OfflineBanner(hasData: _loaded, onRetry: _loadPatients, margin: const EdgeInsets.fromLTRB(20, 0, 20, 12)),
            if (_isLoading && !_loaded)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 20),
                child: SkeletonBox(height: 74, radius: 20),
              )
            else if (_patients.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: AuroraCard(
                  padding: const EdgeInsets.all(18),
                  child: Row(
                    children: [
                      const Icon(Icons.group_outlined, color: BrandColors.hint),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'No one yet. Add a parent, grandparent or patient you look after.',
                          style: AppText.muted(13.5).copyWith(height: 1.4),
                        ),
                      ),
                    ],
                  ),
                ),
              )
            else ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 20, 10),
                child: Text('TAP SOMEONE TO OPEN THEIR ACCOUNT', style: AppText.eyebrow()),
              ),
              ..._patients.map(
                (link) => Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                  child: CarePersonCard(
                    link: link,
                    onTap: () => Navigator.of(context).pop(link),
                    onRemove: () => _remove(link),
                  ),
                ),
              ),
            ],
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
              child: PrimaryButton(label: 'Add patient', icon: Icons.person_add_alt_1_rounded, onPressed: _addPatient),
            ),
          ],
        ),
      ),
    );
  }
}
