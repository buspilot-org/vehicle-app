import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'staff_card_sign_in.dart';

/// The line for a [CardNote].
String cardNoteText(AppLocalizations l, StaffCardFlow s) => switch (s.note!) {
  CardNote.notACard => l.cardNotACard,
  CardNote.wrongPin => l.cardWrongPin,
  CardNote.wait => l.cardWait(s.waitMinutes),
  CardNote.locked => l.cardLocked,
  CardNote.wrongStartCode => l.cardWrongStartCode,
  CardNote.startCodeEnded => l.cardStartCodeEnded,
  CardNote.pinTooEasy => l.cardPinTooEasy,
  CardNote.pinsDiffer => l.cardPinsDiffer,
  CardNote.cardNotValid => l.cardNotValid,
  CardNote.phoneNotRegistered => s is StaffCardPinChange ? l.pinChangePhoneNotRegistered : l.cardPhoneNotRegistered,
  CardNote.useEmail => l.cardUseEmail,
  CardNote.otherPersonsShift => l.errOtherPersonsShift,
  CardNote.busy => l.cardBusy,
  CardNote.onceMore => l.cardOnceMore,
  CardNote.noPinYet => l.pinChangeNoPinYet,
  CardNote.changeUnknown => l.pinChangeUnknown,
  CardNote.failed => l.errServer,
  CardNote.noSignal => l.cardNoSignalEnded,
};

/// The calm line, read out when it appears.
class CardNoteView extends StatelessWidget {
  const CardNoteView(this.signIn, {super.key});

  final StaffCardFlow signIn;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Notice(key: const Key('card-note'), text: cardNoteText(context.l10n, signIn), margin: EdgeInsets.zero),
  );
}

/// After the scan: the PIN (or on the first use the start code and a new
/// PIN; to change it, the old and a new one) on large keys.
class StaffCardSteps extends StatelessWidget {
  const StaffCardSteps({super.key, required this.signIn});

  final StaffCardFlow signIn;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final s = signIn;
    final change = s is StaffCardPinChange;
    final style = Theme.of(context).textTheme.titleLarge;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (s.note != null) ...[CardNoteView(s), const SizedBox(height: 16)],
            Semantics(
              liveRegion: true,
              child: s.noSignal
                  ? Notice(key: const Key('card-no-signal'), text: change ? l.pinChangeNoSignal : l.cardNoSignal, margin: EdgeInsets.zero)
                  : Text(switch (s.step) {
                      CardStep.pin => change ? l.pinChangeOld : l.cardPin,
                      CardStep.startCode => l.cardStartCode,
                      CardStep.newPin => l.cardNewPin,
                      CardStep.newPinAgain => l.cardNewPinAgain,
                      CardStep.start || CardStep.working => l.cardWorking,
                    }, textAlign: TextAlign.center, style: style),
            ),
            if (s.typing) ...[
              const SizedBox(height: 20),
              _Dots(typed: s.typed, length: s.length),
              const SizedBox(height: 20),
              _Keys(signIn: s),
            ],
            const SizedBox(height: 16),
            TextButton(key: const Key('card-cancel'), onPressed: s.canCancel ? s.cancel : null, child: Text(l.cancelButton)),
          ],
        ),
      ),
    );
  }
}

/// How many digits are typed; never which.
class _Dots extends StatelessWidget {
  const _Dots({required this.typed, required this.length});

  final int typed;
  final int length;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    label: context.l10n.cardTyped(typed, length),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < length; i++)
          Container(
            width: 20,
            height: 20,
            margin: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: i < typed ? context.brand.primary : null,
              border: Border.all(color: context.brand.primary, width: 2),
            ),
          ),
      ],
    ),
  );
}

class _Keys extends StatelessWidget {
  const _Keys({required this.signIn});

  final StaffCardFlow signIn;

  /// At least 64 dp (concept: large keys, for gloves and early mornings).
  static const height = 72.0;

  @override
  Widget build(BuildContext context) {
    Widget key(int d) => _cell(
      OutlinedButton(
        key: Key('card-key-$d'),
        style: OutlinedButton.styleFrom(minimumSize: const Size(64, height), padding: EdgeInsets.zero, visualDensity: VisualDensity.standard),
        onPressed: () => signIn.digit(d),
        child: Text('$d', textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.4), style: const TextStyle(fontSize: 28)),
      ),
    );
    return Column(
      children: [
        for (final row in const [[1, 2, 3], [4, 5, 6], [7, 8, 9]]) Row(children: [for (final d in row) key(d)]),
        Row(
          children: [
            _cell(const SizedBox()),
            key(0),
            _cell(
              IconButton(
                key: const Key('card-key-delete'),
                tooltip: context.l10n.cardDeleteDigit,
                icon: const Icon(Icons.backspace_outlined, size: 28),
                onPressed: signIn.delete,
              ),
            ),
          ],
        ),
      ],
    );
  }

  static Widget _cell(Widget child) => Expanded(
    child: Padding(padding: const EdgeInsets.all(4), child: SizedBox(height: height, child: child)),
  );
}
