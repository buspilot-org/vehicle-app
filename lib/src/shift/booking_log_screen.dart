import 'package:flutter/services.dart' show FilteringTextInputFormatter, TextInputFormatter, TextEditingValue;
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'shift_api.dart';
import 'shift_controller.dart';
import 'shift_flows.dart' show showError;
import 'shift_models.dart';
import 'shift_texts.dart';

/// Opens the optional trip log of [booking] (vehicle-app#114): km, fuel and
/// a note, all optional; "Not now" closes it without saving.
Future<void> openBookingLog(BuildContext context, ShiftController controller, VehicleBooking booking) => Navigator.of(context).push<void>(
  MaterialPageRoute(
    builder: (_) => BookingLogScreen(controller: controller, booking: booking),
  ),
);

/// The trip log after a booked trip (server#156): what Office shows on the
/// booking. Nothing here is required.
class BookingLogScreen extends StatefulWidget {
  const BookingLogScreen({super.key, required this.controller, required this.booking});

  final ShiftController controller;
  final VehicleBooking booking;

  @override
  State<BookingLogScreen> createState() => _BookingLogScreenState();
}

/// The server's limits (`vehicle_booking_log_*_range`).
const _maxKm = 100000.0;
const _maxFuel = 10000.0;

/// The server's limit for notes (`vehicle_booking_log_notes_size`).
const _maxNotes = 2000;

class _BookingLogScreenState extends State<BookingLogScreen> {
  late final TextEditingController _km = TextEditingController(text: _show(widget.booking.logKm));
  late final TextEditingController _fuel = TextEditingController(text: _show(widget.booking.logFuelLitres));
  late final TextEditingController _notes = TextEditingController(text: widget.booking.logNotes ?? '');
  final _form = GlobalKey<FormState>();
  bool _saving = false;
  String? _error;

  static String _show(double? v) => v == null ? '' : (v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1));

  @override
  void dispose() {
    _km.dispose();
    _fuel.dispose();
    _notes.dispose();
    super.dispose();
  }

  String? _checkNumber(String? text, double max) {
    final t = text?.trim() ?? '';
    if (t.isEmpty) return null;
    final v = parseLogNumber(t);
    return v == null || v > max ? context.l10n.bookingLogNumberInvalid : null;
  }

  Future<void> _save() async {
    if (_saving || !(_form.currentState?.validate() ?? false)) return;
    final km = parseLogNumber(_km.text);
    final fuel = parseLogNumber(_fuel.text);
    final notes = _notes.text.trim();
    // Nothing entered and nothing to clear: the same as "Not now".
    if (km == null && fuel == null && notes.isEmpty && !widget.booking.logged) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final l = context.l10n;
    try {
      await widget.controller.logBooking(widget.booking, km: km, fuelLitres: fuel, notes: notes);
      if (!mounted) return;
      showError(context, l.bookingLogSaved);
      Navigator.of(context).pop();
    } on ShiftApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = switch (e.error) {
          ShiftApiError.refused => l.bookingLogRefused,
          ShiftApiError.notAllowed => l.bookingLogNotAllowed,
          _ => apiErrorText(l, e),
        };
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final b = widget.booking;
    final vehicle = b.vehicleName.isEmpty ? l.bookingNoVehicleName : b.vehicleName;
    return Scaffold(
      appBar: AppBar(title: Text(l.bookingLogTitle)),
      body: Form(
        key: _form,
        child: ListView(
          padding: pagePadding,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
              child: Text(vehicle, style: theme.textTheme.titleLarge),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Text(
                '${bookingSpan(context, b, now: widget.controller.now)}${b.purpose.isEmpty ? '' : '  ${b.purpose}'}',
                style: theme.textTheme.bodyMedium?.copyWith(color: context.brand.textMuted),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
              child: Text(l.bookingLogIntro, style: theme.textTheme.bodyMedium),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: TextFormField(
                key: const Key('booking-log-km'),
                controller: _km,
                enabled: !_saving,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: _numberInput,
                decoration: InputDecoration(labelText: l.bookingLogKm, suffixText: 'km'),
                validator: (t) => _checkNumber(t, _maxKm),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: TextFormField(
                key: const Key('booking-log-fuel'),
                controller: _fuel,
                enabled: !_saving,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: _numberInput,
                decoration: InputDecoration(labelText: l.bookingLogFuel, suffixText: 'L'),
                validator: (t) => _checkNumber(t, _maxFuel),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: TextFormField(
                key: const Key('booking-log-notes'),
                controller: _notes,
                enabled: !_saving,
                minLines: 2,
                maxLines: 5,
                maxLength: _maxNotes,
                decoration: InputDecoration(labelText: l.bookingLogNotes, hintText: l.bookingLogNotesExample),
                // The server counts code points; the counter counts what
                // the person sees as one character (emoji can be several).
                validator: (t) => (t?.trim().runes.length ?? 0) > _maxNotes ? l.bookingLogNotesTooLong : null,
              ),
            ),
            if (_error != null) Notice(text: _error!, tone: NoticeTone.attention),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: FilledButton(onPressed: _saving ? null : _save, child: Text(l.bookingLogSave)),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: TextButton(onPressed: _saving ? null : () => Navigator.of(context).pop(), child: Text(l.bookingLogSkip)),
            ),
            if (_saving)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Center(child: CircularProgressIndicator()),
              ),
          ],
        ),
      ),
    );
  }
}

/// Digits, full-width digits and one decimal mark.
final List<TextInputFormatter> _numberInput = [FilteringTextInputFormatter.allow(RegExp(r'[0-9０-９.,．]')), const _OneDecimalMark()];

class _OneDecimalMark extends TextInputFormatter {
  const _OneDecimalMark();

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) =>
      RegExp(r'[.,．]').allMatches(newValue.text).length > 1 ? oldValue : newValue;
}

/// A km or litre value as typed: digits (also full-width), at most one
/// decimal; a comma or 「．」 counts as the decimal point. Null when empty or
/// not such a number.
double? parseLogNumber(String text) {
  final t = text.trim().replaceAllMapped(RegExp('[０-９]'), (m) => String.fromCharCode(m[0]!.codeUnitAt(0) - 0xFF10 + 0x30)).replaceAll(RegExp('[,．]'), '.');
  if (!RegExp(r'^\d+(\.\d)?$').hasMatch(t)) return null;
  return double.parse(t);
}

/// "7:30–18:00", with the date for a day other than today ("12/4 7:30").
String bookingSpan(BuildContext context, VehicleBooking b, {required DateTime now}) {
  final today = now.toLocal();
  String at(DateTime t) {
    final local = t.toLocal();
    final sameDay = local.year == today.year && local.month == today.month && local.day == today.day;
    return sameDay ? clockTime(context, local) : '${local.month}/${local.day} ${clockTime(context, local)}';
  }

  return '${at(b.startsAt)}–${at(b.endsAt)}';
}
