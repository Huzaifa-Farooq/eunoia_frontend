import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/offline/cached_load.dart';
import '../../../../core/widgets/aurora.dart';
import '../../../../core/widgets/offline_banner.dart';
import '../../../auth/auth_service.dart';
import '../../../timeline/timeline_service.dart';
import '../../care_service.dart';
import '../widgets/care_widgets.dart';
import 'patient_shell.dart';

/// The patient's memories, plus adding one on their behalf.
class PatientMemoriesScreen extends StatefulWidget {
  const PatientMemoriesScreen({
    super.key,
    required this.tokens,
    required this.header,
    required this.changes,
    required this.myUserId,
  });

  final AuthTokens tokens;
  final PatientHeaderData header;
  final ValueNotifier<int> changes;
  final int? myUserId;

  @override
  State<PatientMemoriesScreen> createState() => _PatientMemoriesScreenState();
}

class _PatientMemoriesScreenState extends State<PatientMemoriesScreen> {
  final CareService _careService = CareService();

  List<MemoryEntry> _memories = const [];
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
      final offline = await loadCachedThenFresh<List<MemoryEntry>>(
        fetch: ({required cacheOnly}) => _careService.listPatientMemories(
          accessToken: widget.tokens.accessToken,
          patientId: widget.header.link.userId,
          limit: 50,
          cacheOnly: cacheOnly,
        ),
        onData: (data, {required fromCache}) {
          if (!mounted) return;
          setState(() {
            _memories = data;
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

  Future<void> _addMemory() async {
    final saved = await showAuroraSheet<bool>(
      context: context,
      title: 'Add a memory',
      subtitle: 'Something ${widget.header.name} should be able to ask about later, e.g. '
          '"Your grandson Ali visits every Sunday after lunch."',
      children: [
        _AddMemoryForm(
          onSave: (text) => _careService.addPatientMemory(
            accessToken: widget.tokens.accessToken,
            patientId: widget.header.link.userId,
            content: text,
          ),
        ),
      ],
    );
    if (saved == true) widget.changes.value++;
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
            PatientPageHeader(data: widget.header, title: 'Memories', updating: _refreshing && !_isLoading),
            if (_offline)
              OfflineBanner(hasData: _memories.isNotEmpty, onRetry: _load, margin: const EdgeInsets.fromLTRB(20, 0, 20, 12)),
            if (_error != null) ErrorBanner(message: _error!, margin: const EdgeInsets.fromLTRB(20, 0, 20, 12)),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
              child: PrimaryButton(label: 'Add a memory', icon: Icons.add_comment_outlined, onPressed: _addMemory),
            ),
            if (_isLoading && _memories.isEmpty)
              const Padding(padding: EdgeInsets.symmetric(horizontal: 20), child: SkeletonBox(height: 110, radius: 18))
            else if (_memories.isEmpty)
              EmptyState(
                icon: Icons.inbox_outlined,
                title: 'No memories yet',
                message: 'Memories you add for ${widget.header.name} show up here.',
              )
            else
              ..._memories.map(
                (m) => Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                  child: PatientMemoryCard(
                    memory: m,
                    myUserId: widget.myUserId,
                    onStatusChange: (s) => _careService.updateMemoryStatus(
                      accessToken: widget.tokens.accessToken,
                      messageId: m.id,
                      status: s,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _AddMemoryForm extends StatefulWidget {
  const _AddMemoryForm({required this.onSave});

  final Future<MemoryEntry> Function(String text) onSave;

  @override
  State<_AddMemoryForm> createState() => _AddMemoryFormState();
}

class _AddMemoryFormState extends State<_AddMemoryForm> {
  final TextEditingController _controller = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final text = _controller.text.trim();
    if (text.isEmpty) {
      setState(() => _error = 'Write the memory first');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.onSave(text);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _controller,
          autofocus: true,
          enabled: !_saving,
          minLines: 3,
          maxLines: 6,
          style: AppText.text(15),
          decoration: InputDecoration(
            hintText: 'Write the memory…',
            filled: true,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 10),
          ErrorBanner(message: _error!, margin: EdgeInsets.zero),
        ],
        const SizedBox(height: 16),
        PrimaryButton(label: 'Save memory', loading: _saving, loadingLabel: 'Saving…', onPressed: _save),
      ],
    );
  }
}
