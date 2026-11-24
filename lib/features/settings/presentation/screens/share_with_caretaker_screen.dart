import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/offline/network_errors.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/brand_colors.dart';
import '../../../../core/widgets/aurora.dart';
import '../../../../core/widgets/offline_banner.dart';
import '../../../auth/auth_service.dart';
import '../../../care/care_service.dart';
import '../widgets/care_person_card.dart';

/// Patient side: show a code for a caretaker to type in, and manage linked caretakers.
class ShareWithCaretakerScreen extends StatefulWidget {
  const ShareWithCaretakerScreen({super.key, required this.tokens});

  final AuthTokens tokens;

  @override
  State<ShareWithCaretakerScreen> createState() => _ShareWithCaretakerScreenState();
}

class _ShareWithCaretakerScreenState extends State<ShareWithCaretakerScreen> {
  final CareService _careService = CareService();

  List<CareLink> _caretakers = const [];
  LinkCode? _code;
  bool _isLoading = true;
  bool _loaded = false;

  /// The server could not be reached: the caretakers shown are the saved ones.
  bool _offline = false;
  bool _isCreatingCode = false;
  String? _error;
  Timer? _ticker;
  Timer? _poller;

  @override
  void initState() {
    super.initState();
    _loadCaretakers();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _poller?.cancel();
    super.dispose();
  }

  bool get _codeActive => _code != null && _code!.expiresAt.isAfter(DateTime.now());

  Future<void> _loadCaretakers({bool quiet = false}) async {
    if (!quiet) {
      setState(() {
        _isLoading = true;
        _error = null;
      });
    }
    try {
      if (!quiet) {
        // saved caretakers show straight away (and while offline), then the server's replace them
        try {
          final saved = await _careService.listCaretakers(accessToken: widget.tokens.accessToken, cacheOnly: true);
          if (!mounted) return;
          setState(() {
            _caretakers = saved;
            _loaded = true;
          });
        } catch (_) {
          // nothing saved yet
        }
      }
      final caretakers = await _careService.listCaretakers(accessToken: widget.tokens.accessToken);
      if (!mounted) return;

      final newlyLinked = quiet && caretakers.length > _caretakers.length;
      setState(() {
        _caretakers = caretakers;
        _loaded = true;
        _offline = false;
      });
      if (newlyLinked) {
        // the code has been used, so stop showing it
        _stopCode();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${displayLabel(caretakers.last.name)} is now linked')),
        );
      }
    } catch (e) {
      if (mounted && !quiet) {
        setState(() {
          _offline = isNetworkError(e);
          if (!_offline) _error = e.toString().replaceFirst('Exception: ', '');
        });
      }
    } finally {
      if (mounted && !quiet) setState(() => _isLoading = false);
    }
  }

  Future<void> _createCode() async {
    setState(() {
      _isCreatingCode = true;
      _error = null;
    });
    try {
      final code = await _careService.createLinkCode(accessToken: widget.tokens.accessToken);
      if (!mounted) return;
      setState(() => _code = code);

      // count down every second; check for a new caretaker every 5 seconds
      _ticker?.cancel();
      _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        if (!_codeActive) _poller?.cancel();
        setState(() {});
      });
      _poller?.cancel();
      _poller = Timer.periodic(const Duration(seconds: 5), (_) => _loadCaretakers(quiet: true));
    } catch (e) {
      if (mounted) setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _isCreatingCode = false);
    }
  }

  void _stopCode() {
    _ticker?.cancel();
    _poller?.cancel();
    setState(() => _code = null);
  }

  Future<void> _remove(CareLink link) async {
    final name = displayLabel(link.name);
    final confirmed = await showAuroraConfirm(
      context: context,
      icon: Icons.person_remove_outlined,
      title: 'Remove $name?',
      message: '$name will no longer see your memories, set reminders or get your alerts.',
      confirmLabel: 'Remove',
    );
    if (confirmed != true) return;

    try {
      await _careService.removeLink(accessToken: widget.tokens.accessToken, linkId: link.linkId);
      await _loadCaretakers();
    } catch (e) {
      if (mounted) setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    }
  }

  String _remaining() {
    final left = _code!.expiresAt.difference(DateTime.now());
    if (left.isNegative) return 'Expired';
    final minutes = left.inMinutes;
    final seconds = (left.inSeconds % 60).toString().padLeft(2, '0');
    return 'Works for $minutes:$seconds';
  }

  @override
  Widget build(BuildContext context) {
    return AuroraPage(
      child: RefreshIndicator(
        onRefresh: _loadCaretakers,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(bottom: 32),
          children: [
            PageHeader(
              title: 'Share with a caretaker',
              titleSize: 22,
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
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: _CodeCard(
                code: _code,
                active: _codeActive,
                remaining: _code == null ? '' : _remaining(),
                creating: _isCreatingCode,
                onCreate: _createCode,
              ),
            ),
            const SizedBox(height: 22),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Text('YOUR CARETAKER WILL BE ABLE TO', style: AppText.eyebrow()),
            ),
            const SizedBox(height: 8),
            const _Permission(
              icon: Icons.timeline_rounded,
              color: BrandColors.catWork,
              soft: BrandColors.catWorkSoft,
              text: 'See your memories',
            ),
            const _Permission(
              icon: Icons.notifications_none_rounded,
              color: BrandColors.catStudy,
              soft: BrandColors.catStudySoft,
              text: 'Set reminders for you',
            ),
            const _Permission(
              icon: Icons.sos_outlined,
              color: BrandColors.danger,
              soft: BrandColors.dangerSoft,
              text: 'Get an alert if you need help',
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 22, 20, 10),
              child: Text('YOUR CARETAKERS', style: AppText.eyebrow()),
            ),
            if (_offline && !_isLoading)
              OfflineBanner(hasData: _loaded, onRetry: _loadCaretakers, margin: const EdgeInsets.fromLTRB(20, 0, 20, 12)),
            if (_isLoading && !_loaded)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 20),
                child: SkeletonBox(height: 74, radius: 20),
              )
            else if (_caretakers.isEmpty)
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
                          'No caretakers yet. Show your code to a family member to link them.',
                          style: AppText.muted(13.5).copyWith(height: 1.4),
                        ),
                      ),
                    ],
                  ),
                ),
              )
            else
              ..._caretakers.map(
                (link) => Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                  child: CarePersonCard(link: link, onRemove: () => _remove(link)),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _CodeCard extends StatelessWidget {
  const _CodeCard({
    required this.code,
    required this.active,
    required this.remaining,
    required this.creating,
    required this.onCreate,
  });

  final LinkCode? code;
  final bool active;
  final String remaining;
  final bool creating;
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    return AuroraCard(
      radius: 26,
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
      borderColor: BrandColors.chatInputBorder,
      child: Column(
        children: [
          if (code == null) ...[
            Container(
              width: 60,
              height: 60,
              decoration: BoxDecoration(color: BrandColors.catPersonalSoft, borderRadius: BorderRadius.circular(20)),
              child: const Icon(Icons.favorite_border_rounded, size: 28, color: BrandColors.catPersonal),
            ),
            const SizedBox(height: 14),
            Text('Link a family member', style: AppText.heading(20)),
            const SizedBox(height: 6),
            Text(
              'Get a 6-digit code and ask your caretaker to type it in their Eunoia app.',
              textAlign: TextAlign.center,
              style: AppText.muted(14).copyWith(height: 1.5),
            ),
            const SizedBox(height: 18),
            PrimaryButton(
              label: 'Show my code',
              icon: Icons.key_rounded,
              loading: creating,
              loadingLabel: 'Getting code…',
              onPressed: onCreate,
            ),
          ] else ...[
            Text('YOUR CODE', style: AppText.eyebrow()),
            const SizedBox(height: 6),
            Text(
              code!.pretty,
              style: AppText.heading(46, color: active ? BrandColors.blue : BrandColors.hint).copyWith(letterSpacing: 4),
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: active ? BrandColors.warningSoft : BrandColors.dangerSoft,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.schedule_rounded, size: 15, color: active ? BrandColors.warning : BrandColors.danger),
                  const SizedBox(width: 6),
                  Text(
                    remaining,
                    style: AppText.text(13, weight: FontWeight.w700, color: active ? BrandColors.warning : BrandColors.danger),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Text(
              active
                  ? 'Ask your caretaker to type this code in their Eunoia app. This page updates when they link.'
                  : 'This code has expired. Get a new one when your caretaker is ready.',
              textAlign: TextAlign.center,
              style: AppText.muted(13.5).copyWith(height: 1.5),
            ),
            if (!active) ...[
              const SizedBox(height: 16),
              PrimaryButton(label: 'Get a new code', icon: Icons.refresh_rounded, loading: creating, onPressed: onCreate),
            ],
          ],
        ],
      ),
    );
  }
}

class _Permission extends StatelessWidget {
  const _Permission({required this.icon, required this.color, required this.soft, required this.text});

  final IconData icon;
  final Color color;
  final Color soft;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 5),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(color: soft, borderRadius: BorderRadius.circular(10)),
            child: Icon(icon, size: 17, color: color),
          ),
          const SizedBox(width: 12),
          Text(text, style: AppText.text(15, weight: FontWeight.w500)),
        ],
      ),
    );
  }
}
