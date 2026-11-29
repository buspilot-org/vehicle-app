import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'shift_api.dart';
import 'shift_models.dart';
import 'shift_texts.dart';

/// Runs one checklist and sends it (`submit_checklist`). Pops with the
/// [ChecklistResult], or null when the person went back.
class ChecklistScreen extends StatefulWidget {
  const ChecklistScreen({
    super.key,
    required this.api,
    required this.checklist,
    required this.vehicleId,
    this.shiftId,
    this.deviceId,
    this.step,
  });

  final ShiftApi api;
  final Checklist checklist;
  final String vehicleId;
  final String? shiftId;
  final String? deviceId;

  /// "1 / 2" when several checklists run in a row.
  final String? step;

  @override
  State<ChecklistScreen> createState() => _ChecklistScreenState();
}

class _ChecklistScreenState extends State<ChecklistScreen> {
  final Map<String, Object?> _answers = {};
  final Map<String, TextEditingController> _text = {};
  bool _sending = false;
  String? _error;

  @override
  void dispose() {
    for (final c in _text.values) {
      c.dispose();
    }
    super.dispose();
  }

  TextEditingController _controller(String id) => _text.putIfAbsent(id, TextEditingController.new);

  bool _answered(ChecklistItem i) {
    final a = _answers[i.id];
    return a != null && (a is! String || a.trim().isNotEmpty);
  }

  /// Photos cannot be taken yet (no storage for them on the server), so a
  /// required photo item cannot be sent.
  bool get _hasRequiredPhoto => widget.checklist.items.any((i) => i.kind == ItemKind.photo && i.required);

  bool get _complete => !_hasRequiredPhoto && widget.checklist.items.where((i) => i.required && i.kind != ItemKind.photo).every(_answered);

  Future<void> _send() async {
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final answers = <String, Object?>{
        for (final e in _answers.entries)
          if (e.value != null && (e.value is! String || (e.value as String).trim().isNotEmpty))
            e.key: e.value is String ? (e.value as String).trim() : e.value,
      };
      final r = await widget.api.submitChecklist(
        checklistId: widget.checklist.id,
        vehicleId: widget.vehicleId,
        answers: answers,
        shiftId: widget.shiftId,
        deviceId: widget.deviceId,
      );
      if (mounted) Navigator.of(context).pop(r);
    } on ShiftApiException catch (e) {
      if (mounted) setState(() => _error = apiErrorText(context.l10n, e));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final lang = Localizations.localeOf(context).languageCode;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(i18nText(widget.checklist.name, lang).isEmpty ? l.checklistTitle : i18nText(widget.checklist.name, lang)),
        actions: [
          if (widget.step != null)
            Center(
              child: Padding(padding: const EdgeInsets.only(right: 16), child: Text(widget.step!)),
            ),
        ],
      ),
      body: ListView(
        padding: pagePadding,
        children: [
          Notice(text: l.checklistWhileStopped, icon: Icons.local_parking),
          for (final item in widget.checklist.items) _itemCard(context, item, lang),
          if (_error != null) Notice(text: _error!, tone: NoticeTone.attention),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: FilledButton(
              onPressed: _complete && !_sending ? _send : null,
              child: Text(_sending ? l.sending : l.checklistSend),
            ),
          ),
          if (_hasRequiredPhoto)
            Notice(text: l.checklistPhotoRequired)
          else if (!_complete)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Text(l.checklistAnswerAll, style: theme.textTheme.bodyMedium?.copyWith(color: context.brand.textMuted)),
            ),
        ],
      ),
    );
  }

  Widget _itemCard(BuildContext context, ChecklistItem item, String lang) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final help = i18nText(item.help, lang);
    final failing = item.fails(_answers[item.id]);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${i18nText(item.label, lang)}${item.required ? '' : ' ${l.checklistOptional}'}',
              style: theme.textTheme.titleMedium,
            ),
            if (help.isNotEmpty) Text(help, style: theme.textTheme.bodyMedium?.copyWith(color: context.brand.textMuted)),
            const SizedBox(height: 12),
            _input(context, item, lang),
            if (failing)
              // Noted calmly, in soft amber, not as an alarm: the office
              // follows up.
              Notice(
                text: item.blocksStart ? l.checklistItemBlocks : l.checklistItemFails,
                tone: NoticeTone.attention,
                icon: Icons.info_outline,
                margin: const EdgeInsets.only(top: 12),
              ),
          ],
        ),
      ),
    );
  }

  Widget _input(BuildContext context, ChecklistItem item, String lang) {
    final l = context.l10n;
    void set(Object? v) => setState(() => _answers[item.id] = v);
    switch (item.kind) {
      case ItemKind.yesNo:
        return SizedBox(
          width: double.infinity,
          child: SegmentedButton<bool>(
          segments: [
            ButtonSegment(value: true, label: Text(l.answerYes)),
            ButtonSegment(value: false, label: Text(l.answerNo)),
          ],
          selected: {if (_answers[item.id] is bool) _answers[item.id]! as bool},
          emptySelectionAllowed: true,
          showSelectedIcon: false,
          onSelectionChanged: (s) => set(s.isEmpty ? null : s.first),
          ),
        );
      case ItemKind.number:
        return TextField(
          controller: _controller(item.id),
          keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,\-]'))],
          style: Theme.of(context).textTheme.titleMedium,
          decoration: InputDecoration(hintText: l.checklistNumberHint),
          onChanged: (v) => set(num.tryParse(v.trim().replaceAll(',', '.'))),
        );
      case ItemKind.text:
        return TextField(
          controller: _controller(item.id),
          maxLines: null,
          maxLength: 1000,
          style: Theme.of(context).textTheme.bodyLarge,
          onChanged: set,
        );
      case ItemKind.choice:
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final o in item.options)
              ChoiceChip(
                label: Text(i18nText(o.label, lang).isEmpty ? o.value : i18nText(o.label, lang)),
                selected: _answers[item.id] == o.value,
                onSelected: (sel) => set(sel ? o.value : null),
              ),
          ],
        );
      case ItemKind.photo:
        return Text(
          item.required ? l.checklistPhotoLater : l.checklistPhotoUnsupported,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: context.brand.textMuted),
        );
    }
  }
}
