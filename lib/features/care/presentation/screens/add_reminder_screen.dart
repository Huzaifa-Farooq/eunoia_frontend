import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/brand_colors.dart';
import '../../../../core/utils/format.dart';
import '../../../../core/widgets/aurora.dart';
import '../../../auth/auth_service.dart';
import '../../care_service.dart';

const _dayLetters = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
const _alertAfterChoices = [15, 30, 60];

/// Form for a repeating reminder (e.g. a medicine). Pops with `true` when saved.
class AddReminderScreen extends StatefulWidget {
  const AddReminderScreen({super.key, required this.tokens, required this.patient});

  final AuthTokens tokens;
  final CareLink patient;

  @override
  State<AddReminderScreen> createState() => _AddReminderScreenState();
}

class _AddReminderScreenState extends State<AddReminderScreen> {
  final CareService _careService = CareService();
  final TextEditingController _title = TextEditingController();
  final TextEditingController _details = TextEditingController();

  TimeOfDay _time = const TimeOfDay(hour: 9, minute: 0);
  final Set<int> _days = {0, 1, 2, 3, 4, 5, 6};
  bool _confirm = true;
  bool _alert = true;
  int _alertAfter = 30;
  bool _saving = false;
  String? _error;

  String get _name => displayLabel(widget.patient.name.trim().isEmpty ? 'them' : widget.patient.name.trim());

  @override
  void dispose() {
    _title.dispose();
    _details.dispose();
    super.dispose();
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(context: context, initialTime: _time);
    if (picked != null) setState(() => _time = picked);
  }

  Future<void> _save() async {
    final title = _title.text.trim();
    if (title.isEmpty) {
      setState(() => _error = 'Say what the reminder is for, e.g. "Blood pressure tablet"');
      return;
    }
    if (_days.isEmpty) {
      setState(() => _error = 'Choose at least one day');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await _careService.createReminder(
        accessToken: widget.tokens.accessToken,
        patientId: widget.patient.userId,
        title: title,
        details: _details.text.trim().isEmpty ? null : _details.text.trim(),
        hour: _time.hour,
        minute: _time.minute,
        repeatDays: _days.toList()..sort(),
        requiresConfirmation: _confirm,
        alertIfMissed: _confirm && _alert,
        alertAfterMinutes: _alertAfter,
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuroraPage(
      child: ListView(
        padding: EdgeInsets.fromLTRB(0, 0, 0, 32 + MediaQuery.viewInsetsOf(context).bottom),
        children: [
          PageHeader(
            eyebrow: 'FOR ${_name.toUpperCase()}',
            title: 'New reminder',
            titleSize: 22,
            leading: SquareIconButton(
              icon: Icons.arrow_back_rounded,
              tooltip: 'Back',
              onPressed: () => Navigator.of(context).pop(false),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Label('What should $_name do?'),
                AuroraTextField(controller: _title, hint: 'e.g. Take blood pressure tablet', icon: Icons.medication_outlined),
                const SizedBox(height: 14),
                const _Label('Details (optional)'),
                AuroraTextField(controller: _details, hint: 'e.g. 1 white tablet, with water', icon: Icons.notes_rounded),
                const SizedBox(height: 14),
                const _Label('Time'),
                Material(
                  color: BrandColors.surface,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: const BorderSide(color: BrandColors.grey, width: 1.2),
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: _pickTime,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      child: Row(
                        children: [
                          const Icon(Icons.schedule_rounded, color: BrandColors.hint, size: 20),
                          const SizedBox(width: 12),
                          Expanded(child: Text(formatClock(_time.hour, _time.minute), style: AppText.heading(20, weight: FontWeight.w700))),
                          Text('Change', style: AppText.text(13, weight: FontWeight.w700, color: BrandColors.blue)),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                _Label('Repeat · ${formatRepeatDays(_days.toList())}'),
                Row(
                  children: List.generate(7, (i) {
                    final on = _days.contains(i);
                    return Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(right: i == 6 ? 0 : 6),
                        child: GestureDetector(
                          onTap: () => setState(() => on ? _days.remove(i) : _days.add(i)),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 140),
                            height: 42,
                            decoration: BoxDecoration(
                              color: on ? BrandColors.navy : BrandColors.surface,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: on ? BrandColors.navy : BrandColors.grey),
                            ),
                            alignment: Alignment.center,
                            child: Text(_dayLetters[i],
                                style: AppText.text(14, weight: FontWeight.w800, color: on ? BrandColors.onAccent : BrandColors.textMuted)),
                          ),
                        ),
                      ),
                    );
                  }),
                ),
                const SizedBox(height: 16),
                AuroraCard(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                  child: Column(
                    children: [
                      _SwitchRow(
                        title: 'Ask $_name to confirm',
                        subtitle: 'Shows a big "I\'ve done it" button',
                        value: _confirm,
                        onChanged: (v) => setState(() => _confirm = v),
                      ),
                      const Divider(height: 1, color: BrandColors.grey),
                      _SwitchRow(
                        title: 'Alert me if missed',
                        subtitle: _confirm ? 'If not confirmed within $_alertAfter minutes' : 'Needs "Ask to confirm"',
                        value: _confirm && _alert,
                        onChanged: _confirm ? (v) => setState(() => _alert = v) : null,
                      ),
                      if (_confirm && _alert)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Row(
                            children: _alertAfterChoices.map((m) {
                              final on = m == _alertAfter;
                              return Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: ChoiceChip(
                                  label: Text('$m min'),
                                  selected: on,
                                  onSelected: (_) => setState(() => _alertAfter = m),
                                  showCheckmark: false,
                                  selectedColor: BrandColors.blueSoft,
                                  backgroundColor: BrandColors.fill,
                                  side: BorderSide(color: on ? BrandColors.blue : BrandColors.grey),
                                  labelStyle: AppText.text(13, weight: FontWeight.w700, color: on ? BrandColors.blue : BrandColors.textMuted),
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                    ],
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 14),
                  ErrorBanner(message: _error!, margin: EdgeInsets.zero),
                ],
                const SizedBox(height: 18),
                PrimaryButton(label: 'Save reminder', loading: _saving, loadingLabel: 'Saving…', onPressed: _save),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 2, bottom: 7),
      child: Text(text, style: AppText.muted(13, weight: FontWeight.w700)),
    );
  }
}

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({required this.title, required this.subtitle, required this.value, required this.onChanged});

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
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppText.text(14.5, weight: FontWeight.w700)),
                Text(subtitle, style: AppText.muted(12.5)),
              ],
            ),
          ),
          Switch(value: value, onChanged: onChanged),
        ],
      ),
    );
  }
}
