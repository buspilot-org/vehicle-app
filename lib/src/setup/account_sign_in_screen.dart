import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../shift/shift_api.dart';
import '../shift/shift_models.dart';
import '../shift/shift_texts.dart';
import '../shift/sign_in_screen.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';

/// Sign in first, on a phone without a setup code (vehicle-app#82): the
/// email code, then the operator from the person's staff roles. One
/// operator: closes with it at once. Several: the person picks one. None: a
/// calm note to ask the office, and a way to use another address.
///
/// Closes with the chosen [StaffOperator]. Leaving without one signs out
/// again, so no half set-up session stays on the phone.
class AccountSignInScreen extends StatefulWidget {
  const AccountSignInScreen({super.key, required this.api});

  final ShiftApi api;

  @override
  State<AccountSignInScreen> createState() => _AccountSignInScreenState();
}

enum _Step { signIn, loading, failed, none, pick }

class _AccountSignInScreenState extends State<AccountSignInScreen> {
  late _Step _step;
  List<StaffOperator> _operators = const [];
  ShiftApiException? _error;
  bool _signingOut = false;

  ShiftApi get _api => widget.api;

  @override
  void initState() {
    super.initState();
    // Still signed in (the app was closed before an operator was chosen):
    // straight to the operators.
    if (_api.userId != null) {
      _step = _Step.loading;
      _load();
    } else {
      _step = _Step.signIn;
    }
  }

  Future<void> _verify(String email, String code) async {
    await _api.verifyCode(email, code);
    if (!mounted) return;
    setState(() => _step = _Step.loading);
    await _load();
  }

  Future<void> _load() async {
    try {
      final ops = await _api.myOperators();
      // Gone, or leaving (back while loading): never close the screen below.
      if (!mounted || !(ModalRoute.of(context)?.isCurrent ?? false)) return;
      if (ops.length == 1) {
        Navigator.of(context).pop(ops.single);
        return;
      }
      setState(() {
        _operators = ops;
        _step = ops.isEmpty ? _Step.none : _Step.pick;
      });
    } on ShiftApiException catch (e) {
      if (!mounted) return;
      if (e.error == ShiftApiError.signedOut) {
        setState(() => _step = _Step.signIn);
        return;
      }
      setState(() {
        _error = e;
        _step = _Step.failed;
      });
    }
  }

  Future<void> _otherAccount() async {
    setState(() => _signingOut = true);
    await _api.signOut();
    if (mounted) {
      setState(() {
        _signingOut = false;
        _step = _Step.signIn;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyLarge?.copyWith(color: context.brand.textMuted);
    final lang = Localizations.localeOf(context).languageCode;
    final operators = [..._operators]..sort((a, b) => a.name(lang).compareTo(b.name(lang)));
    final children = switch (_step) {
      _Step.signIn => [EmailCodeForm(sendCode: _api.sendCode, verifyCode: _verify)],
      _Step.loading => [
        const SizedBox(height: 48),
        Center(child: Text(l.loadingText, style: muted)),
      ],
      _Step.failed => [
        Notice(text: apiErrorText(l, _error!), tone: NoticeTone.attention, margin: EdgeInsets.zero),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: () {
            setState(() => _step = _Step.loading);
            _load();
          },
          child: Text(l.retryButton),
        ),
      ],
      _Step.none => [
        Semantics(header: true, child: Text(l.noOperatorTitle, style: theme.textTheme.titleLarge)),
        const SizedBox(height: 8),
        Text(_api.userEmail == null ? l.noOperatorBodyNoEmail : l.noOperatorBody(_api.userEmail!), style: theme.textTheme.bodyLarge),
        const SizedBox(height: 24),
        OutlinedButton(
          key: const Key('account-other'),
          onPressed: _signingOut ? null : _otherAccount,
          child: Text(l.otherEmailButton),
        ),
      ],
      _Step.pick => [
        Semantics(header: true, child: Text(l.pickOperatorTitle, style: theme.textTheme.titleLarge)),
        const SizedBox(height: 8),
        Text(l.pickOperatorBody, style: theme.textTheme.bodyLarge),
        const SizedBox(height: 16),
        for (final op in operators)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(64),
                alignment: AlignmentDirectional.centerStart,
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              ),
              onPressed: () => Navigator.of(context).pop(op),
              child: Text(op.name(lang), style: theme.textTheme.titleMedium),
            ),
          ),
        const SizedBox(height: 8),
        TextButton(
          key: const Key('account-other'),
          onPressed: _signingOut ? null : _otherAccount,
          child: Text(l.otherEmailButton),
        ),
      ],
    };
    return PopScope<StaffOperator>(
      onPopInvokedWithResult: (didPop, result) {
        if (didPop && result == null && _api.userId != null) _api.signOut();
      },
      child: Scaffold(
        appBar: AppBar(title: BrandTitle(l.signInTitle)),
        body: ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 32), children: children),
      ),
    );
  }
}
