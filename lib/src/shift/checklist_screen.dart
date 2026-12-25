import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../car/car_screen.dart';
import '../l10n/l10n.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'checklist_camera.dart';
import 'checklist_photo_field.dart';
import 'checklist_photos.dart';
import 'shift_api.dart';
import 'shift_models.dart';
import 'shift_outbox.dart' show newClientId;
import 'shift_texts.dart';

/// Runs one checklist and sends it (`submit_checklist`). Pops with the
/// [ChecklistResult], or null when the person went back.
///
/// The alcohol check has its own screens, chosen by the office
/// ([Checklist.alcoholKind]):
/// - short: one big confirmation, an optional detector reading folded away,
///   and "No" reachable but never the main action;
/// - full: the record's driver, vehicle and time as text, method and
///   detector filled in from last time; the person enters the result, the
///   reading and who confirmed.
///
/// When a shift-start alcohol check blocks the start, this screen says so
/// calmly itself (and, after a mistaken short "No", offers to answer again)
/// and pops with the result when the person closes it.
/// Sends one run of [checklist] with [answers] (see [ChecklistScreen.submit]).
typedef SubmitChecklist = Future<ChecklistResult> Function(Checklist checklist, Map<String, Object?> answers);

class ChecklistScreen extends StatefulWidget {
  const ChecklistScreen({
    super.key,
    required this.api,
    required this.checklist,
    required this.vehicleId,
    this.shiftId,
    this.deviceId,
    this.step,
    this.vehicleName,
    this.driverName,
    this.clock = DateTime.now,
    this.submit,
    this.photos,
    this.takePhoto = openChecklistCamera,
  });

  final ShiftApi api;

  /// Sends the answers in place of [ShiftApi.submitChecklist] (the shift
  /// end: with an ID made on the phone, and kept to send later without
  /// signal, vehicle-app#189).
  final SubmitChecklist? submit;

  /// Where the photos go; they follow the checklist by themselves. Null: no
  /// photos can be taken.
  final ChecklistPhotos? photos;
  final TakePhoto takePhoto;
  final Checklist checklist;
  final String vehicleId;
  final String? shiftId;
  final String? deviceId;

  /// "1 / 2" when several checklists run in a row.
  final String? step;

  /// Shown as text on the full alcohol check (the record has them).
  final String? vehicleName;
  final String? driverName;
  final DateTime Function() clock;

  @override
  State<ChecklistScreen> createState() => _ChecklistScreenState();
}

/// Why a shift-start alcohol check blocks the start.
enum _Blocked {
  /// The short check was answered "No": answering again clears it.
  answeredNo,

  /// A detector reading above 0.00.
  reading,

  /// Anything else (full check: alcohol detected).
  other,
}

class _ChecklistScreenState extends State<ChecklistScreen> {
  late Checklist _list = widget.checklist;
  final Map<String, Object?> _answers = {};
  final Map<String, TextEditingController> _text = {};

  /// The photos taken, by item. In memory until the checklist is sent.
  final Map<String, List<Uint8List>> _photos = {};

  /// Photo items with "no photo this time".
  final Set<String> _noPhoto = {};

  /// Items filled in from last time and not changed since.
  final Set<String> _prefilled = {};

  /// Number items whose text is not a number (not sent; a calm hint).
  final Set<String> _badNumbers = {};
  bool _sending = false;
  String? _error;

  /// The office changed the checklist while it was open.
  bool _changed = false;
  bool _showReading = false;
  ChecklistResult? _result;
  _Blocked? _blocked;

  @override
  void initState() {
    super.initState();
    _loadPrefill();
  }

  @override
  void dispose() {
    for (final c in _text.values) {
      c.dispose();
    }
    super.dispose();
  }

  TextEditingController _controller(String id) => _text.putIfAbsent(id, TextEditingController.new);

  bool get _canTakePhotos => widget.photos != null && !carScreen;

  bool _answered(ChecklistItem i) {
    if (i.kind == ItemKind.photo) return !_canTakePhotos || _noPhoto.contains(i.id) || (_photos[i.id]?.isNotEmpty ?? false);
    final a = _answers[i.id];
    return a != null && (a is! String || a.trim().isNotEmpty);
  }

  /// Fills in the person's last answers (method and detector of the full
  /// alcohol check). Without them the person simply answers.
  Future<void> _loadPrefill() async {
    final list = _list;
    if (!list.items.any((i) => i.prefill)) return;
    final Map<String, Object?> values;
    try {
      values = await widget.api.checklistPrefill(list.id);
    } on ShiftApiException {
      return;
    }
    if (!mounted || !identical(list, _list)) return;
    setState(() {
      for (final item in list.items) {
        final v = values[item.id];
        if (!item.prefill || v == null || _answered(item)) continue;
        final fits = switch (item.kind) {
          ItemKind.text => v is String,
          ItemKind.number => v is num,
          ItemKind.yesNo => v is bool,
          ItemKind.choice => item.options.any((o) => o.value == v),
          ItemKind.photo => false,
        };
        if (!fits) continue;
        _answers[item.id] = v;
        if (item.kind == ItemKind.text || item.kind == ItemKind.number) _controller(item.id).text = '$v';
        _prefilled.add(item.id);
      }
    });
  }

  void _clearAnswers() {
    _answers.clear();
    _prefilled.clear();
    _badNumbers.clear();
    _photos.clear();
    _noPhoto.clear();
    for (final c in _text.values) {
      c.clear();
    }
    _showReading = false;
  }

  bool get _complete => _badNumbers.isEmpty && _list.items.where((i) => i.required).every(_answered);

  Future<void> _takePhoto(ChecklistItem item) async {
    if (_sending) return;
    final photo = await widget.takePhoto(context);
    // The office may have changed the checklist meanwhile.
    if (photo == null || !mounted || !_list.items.contains(item)) return;
    setState(() {
      _photos.putIfAbsent(item.id, () => []).add(photo);
      _noPhoto.remove(item.id);
    });
  }

  _Blocked _blockedReason() {
    final reading = _list.itemByKey('reading');
    if (reading != null && reading.fails(_answers[reading.id])) return _Blocked.reading;
    final no = _list.itemByKey('no_alcohol');
    if (_list.alcoholKind == AlcoholCheckKind.short && no != null && _answers[no.id] == false) return _Blocked.answeredNo;
    return _Blocked.other;
  }

  Future<void> _send() async {
    setState(() {
      _sending = true;
      _error = null;
    });
    // New IDs for every try: the server gives each to one checklist only.
    final ids = <String, List<String>>{};
    final files = <String, Uint8List>{};
    for (final i in _list.items.where((i) => i.kind == ItemKind.photo)) {
      ids[i.id] = [];
      for (final p in _photos[i.id] ?? const <Uint8List>[]) {
        final id = newClientId();
        ids[i.id]!.add(id);
        files[id] = p;
      }
    }
    try {
      final answers = <String, Object?>{
        for (final e in _answers.entries)
          if (e.value != null && (e.value is! String || (e.value as String).trim().isNotEmpty))
            e.key: e.value is String ? (e.value as String).trim() : e.value,
        ...ids,
      };
      // On the phone before the checklist goes, so that none is lost.
      if (files.isNotEmpty) await widget.photos?.hold(files);
      final submit = widget.submit;
      final r = submit != null
          ? await submit(_list, answers)
          : await widget.api.submitChecklist(
              checklistId: _list.id,
              vehicleId: widget.vehicleId,
              answers: answers,
              shiftId: widget.shiftId,
              deviceId: widget.deviceId,
            );
      if (files.isNotEmpty) widget.photos?.release(files.keys);
      if (!mounted) return;
      if (r.blockingFailed && _list.alcoholKind != null && _list.moment == ChecklistMoment.shiftStart) {
        setState(() {
          _result = r;
          _blocked = _blockedReason();
        });
        return;
      }
      Navigator.of(context).pop(r);
    } on ShiftApiException catch (e) {
      if (files.isNotEmpty) await widget.photos?.drop(files.keys);
      if (!mounted) return;
      if (e.error == ShiftApiError.checklistChanged) {
        await _reload();
      } else {
        setState(() => _error = apiErrorText(context.l10n, e));
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  /// The office switched the alcohol check kind (new items) while this was
  /// open: load it again and ask again, calmly.
  Future<void> _reload() async {
    try {
      final lists = await widget.api.checklistsById([_list.id]);
      if (!mounted) return;
      if (lists.isEmpty) {
        setState(() => _error = context.l10n.errServer);
        return;
      }
      setState(() {
        _list = lists.first;
        _clearAnswers();
        _changed = true;
      });
      await _loadPrefill();
    } on ShiftApiException catch (e) {
      if (mounted) setState(() => _error = apiErrorText(context.l10n, e));
    }
  }

  Future<void> _answerShort(bool yes) async {
    final item = _list.itemByKey('no_alcohol');
    if (item == null || _sending) return;
    // At the shift start a mistaken "No" is answered again; afterwards it
    // stays in the record, so it is asked once more.
    if (!yes && _list.moment != ChecklistMoment.shiftStart && !await _confirmNo()) return;
    if (!mounted) return;
    _answers[item.id] = yes;
    await _send();
  }

  Future<bool> _confirmNo() async =>
      await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(c.l10n.alcoholNoConfirmTitle),
          content: Text(c.l10n.alcoholNoConfirmBody),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: Text(c.l10n.cancelButton)),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(c.l10n.alcoholNoConfirmSend)),
          ],
        ),
      ) ==
      true;

  void _answerAgain() => setState(() {
    _result = null;
    _blocked = null;
    _clearAnswers();
  });

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final lang = Localizations.localeOf(context).languageCode;
    final name = i18nText(_list.name, lang);
    // The short alcohol check's name is long ("Alcohol self-check before
    // driving") and was cut off in the app bar; its one question says what
    // it is, so the bar only says when. The full check keeps its name.
    final title = _list.alcoholKind != AlcoholCheckKind.short
        ? (name.isEmpty ? l.checklistTitle : name)
        : (_list.moment == ChecklistMoment.shiftEnd ? l.alcoholTitleAfter : l.alcoholTitleBefore);
    return PopScope(
      // Once sent, going back still hands over the result.
      canPop: _result == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.of(context).pop(_result);
      },
      child: Scaffold(
        appBar: AppBar(
          // An office's own long name wraps instead of being cut off.
          title: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis),
          actions: [
            if (widget.step != null)
              Center(
                child: Padding(padding: const EdgeInsets.only(right: 16), child: Text(widget.step!)),
              ),
          ],
        ),
        body: _blocked != null
            ? _blockedView(context)
            : _list.alcoholKind == AlcoholCheckKind.short
            ? _shortView(context, lang)
            : _listView(context, lang),
      ),
    );
  }

  List<Widget> _top(BuildContext context) => [
    Notice(text: context.l10n.checklistWhileStopped, icon: Icons.local_parking),
    if (_changed) Notice(text: context.l10n.checklistChanged),
  ];

  /// The short alcohol check: one big, calm confirmation.
  Widget _shortView(BuildContext context, String lang) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final question = _list.itemByKey('no_alcohol')!;
    final reading = _list.itemByKey('reading');
    return ListView(
      padding: pagePadding,
      children: [
        ..._top(context),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 28, 20, 28),
          child: Semantics(header: true, child: Text(phrasedText(i18nText(question.label, lang)), style: theme.textTheme.headlineSmall)),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(72), textStyle: theme.textTheme.titleLarge),
            onPressed: _sending || _badNumbers.isNotEmpty ? null : () => _answerShort(true),
            child: Text(_sending ? l.sending : l.alcoholYes),
          ),
        ),
        if (reading != null)
          if (_showReading)
            _itemCard(context, reading, lang)
          else
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: TextButton(
                style: TextButton.styleFrom(minimumSize: const Size.fromHeight(tapTarget)),
                onPressed: _sending ? null : () => setState(() => _showReading = true),
                child: Text(l.alcoholAddReading),
              ),
            ),
        if (_error != null) Notice(text: _error!, tone: NoticeTone.attention),
        const SizedBox(height: 40),
        // Reachable, but never the main action.
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: TextButton(
            style: TextButton.styleFrom(minimumSize: const Size.fromHeight(tapTarget), foregroundColor: context.brand.text),
            onPressed: _sending ? null : () => _answerShort(false),
            child: Text(l.alcoholNo),
          ),
        ),
      ],
    );
  }

  /// Any checklist, and the full alcohol check.
  Widget _listView(BuildContext context, String lang) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final full = _list.alcoholKind == AlcoholCheckKind.full;
    return ListView(
      padding: pagePadding,
      children: [
        ..._top(context),
        if (full) _recordCard(context),
        for (final item in full ? _fullOrder(_list.items) : _list.items) _itemCard(context, item, lang),
        if (_error != null) Notice(text: _error!, tone: NoticeTone.attention),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: FilledButton(onPressed: _complete && !_sending ? _send : null, child: Text(_sending ? l.sending : l.checklistSend)),
        ),
        if (!_complete)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Text(l.checklistAnswerAll, style: theme.textTheme.bodyMedium?.copyWith(color: context.brand.textMuted)),
          ),
      ],
    );
  }

  /// What the person enters comes first (result, reading, who confirmed);
  /// the items filled in from last time follow.
  static List<ChecklistItem> _fullOrder(List<ChecklistItem> items) {
    const first = ['alcohol_detected', 'reading', 'checked_by'];
    int rank(ChecklistItem i) {
      final r = first.indexOf(i.key ?? '');
      return r < 0 ? first.length : r;
    }

    final indexed = [for (var n = 0; n < items.length; n++) (n, items[n])]
      ..sort((a, b) {
        final c = rank(a.$2).compareTo(rank(b.$2));
        return c != 0 ? c : a.$1.compareTo(b.$1);
      });
    return [for (final e in indexed) e.$2];
  }

  /// Driver, vehicle, date and time: the record has them; shown as text.
  Widget _recordCard(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    // The server keeps the time of sending; this is about the same.
    final now = widget.clock();
    final when = '${MaterialLocalizations.of(context).formatMediumDate(now)} ${clockTime(context, now)}';
    final rows = [
      if (widget.driverName case final d? when d.trim().isNotEmpty) (l.alcoholRecordDriver, d),
      if (widget.vehicleName case final v? when v.trim().isNotEmpty) (l.alcoholRecordVehicle, v),
      (l.alcoholRecordTime, when),
    ];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (label, value) in rows)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 112,
                      child: Text(label, style: theme.textTheme.bodyMedium?.copyWith(color: context.brand.textMuted)),
                    ),
                    Expanded(child: Text(value, style: theme.textTheme.titleMedium)),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// A shift-start alcohol check blocks the start: said calmly, privately,
  /// without blame. A mistaken short "No" can be answered again.
  Widget _blockedView(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final text = switch (_blocked!) {
      _Blocked.answeredNo => l.alcoholNotedNo,
      _Blocked.reading => l.alcoholNotedReading,
      _Blocked.other => l.alcoholNotedFull,
    };
    return ListView(
      padding: pagePadding,
      children: [
        const SizedBox(height: 32),
        Icon(Icons.support_agent, size: 56, color: context.brand.primaryStrong),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
          child: Semantics(
            header: true,
            child: Text(l.alcoholNotedTitle, style: theme.textTheme.headlineSmall, textAlign: TextAlign.center),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Text(text, style: theme.textTheme.bodyLarge, textAlign: TextAlign.center),
        ),
        const SizedBox(height: 32),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: FilledButton(onPressed: () => Navigator.of(context).pop(_result), child: Text(l.closeButton)),
        ),
        if (_blocked == _Blocked.answeredNo)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: TextButton(
              style: TextButton.styleFrom(minimumSize: const Size.fromHeight(tapTarget)),
              onPressed: _answerAgain,
              child: Text(l.alcoholAnswerAgain),
            ),
          ),
      ],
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
            Text('${phrasedText(i18nText(item.label, lang))}${item.required ? '' : ' ${l.checklistOptional}'}', style: theme.textTheme.titleMedium),
            if (help.isNotEmpty) Text(phrasedText(help), style: theme.textTheme.bodyMedium?.copyWith(color: context.brand.textMuted)),
            if (_prefilled.contains(item.id)) Text(l.alcoholPrefilled, style: theme.textTheme.bodyMedium?.copyWith(color: context.brand.textMuted)),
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
    void set(Object? v) => setState(() {
      _answers[item.id] = v;
      _prefilled.remove(item.id);
    });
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
          // Not errorText: a calm hint, never red.
          decoration: InputDecoration(
            hintText: l.checklistNumberHint,
            helperText: _badNumbers.contains(item.id) ? l.checklistCheckNumber : null,
          ),
          onChanged: (v) {
            final text = v.trim().replaceAll(',', '.');
            final n = num.tryParse(text);
            if (n == null && text.isNotEmpty) {
              _badNumbers.add(item.id);
            } else {
              _badNumbers.remove(item.id);
            }
            set(n);
          },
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
        return ChecklistPhotoField(
          photos: _photos[item.id] ?? const [],
          required: item.required,
          none: _noPhoto.contains(item.id),
          enabled: !_sending,
          onNone: (none) => setState(() => none ? _noPhoto.add(item.id) : _noPhoto.remove(item.id)),
          onAdd: _canTakePhotos ? () => unawaited(_takePhoto(item)) : null,
          onRemove: (i) => setState(() => _photos[item.id]!.removeAt(i)),
        );
    }
  }
}
