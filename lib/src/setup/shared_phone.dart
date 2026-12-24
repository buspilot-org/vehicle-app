// A phone for several drivers, registered with its operator (vehicle-app#203,
// server#390). Office shows a setup code for this one phone, with a one-time
// code in it; the phone sends that once and gets a secret of its own. Signing
// in with a staff card asks for the secret next to the card and the PIN; by
// itself it opens nothing. Neither the code nor the secret is ever shown or
// logged.
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';

/// What `register-shared-phone` answers.
class RegisteredPhone {
  const RegisteredPhone({required this.secret, required this.name});

  /// The phone's own secret (256 random bits in hex), sent only this once.
  final String secret;

  /// The name the office gave the phone ("Shelf 1").
  final String name;
}

enum SharedPhoneError {
  /// Unknown, used or older than 30 minutes: the office shows a new code.
  codeEnded,
  network,
  failed,
}

class SharedPhoneException implements Exception {
  const SharedPhoneException(this.error);
  final SharedPhoneError error;

  @override
  String toString() => 'SharedPhoneException($error)';
}

typedef RegisterSharedPhone =
    Future<RegisteredPhone> Function({
      required String supabaseUrl,
      required String publishableKey,
      required String code,
      required String operatorId,
    });

final _secret = RegExp(r'^[0-9a-f]{64}$');

/// Exchanges the one-time [code] with the `register-shared-phone` Edge
/// Function of the service at [supabaseUrl]. It answers after at least a
/// second. The code works once: when the answer gets lost, the next try says
/// [SharedPhoneError.codeEnded]. [operatorId]: the setup code's operator; a
/// code of another one is refused.
Future<RegisteredPhone> registerSharedPhone({
  required String supabaseUrl,
  required String publishableKey,
  required String code,
  required String operatorId,
  http.Client? client,
}) async {
  final c = client ?? http.Client();
  try {
    final res = await c
        .post(
          Uri.parse('${supabaseUrl.replaceFirst(RegExp(r'/+$'), '')}/functions/v1/register-shared-phone'),
          headers: {'apikey': publishableKey, 'Content-Type': 'application/json'},
          body: jsonEncode({'code': code}),
        )
        .timeout(const Duration(seconds: 20));
    if (res.statusCode == 400) throw const SharedPhoneException(SharedPhoneError.codeEnded);
    if (res.statusCode != 200) throw const SharedPhoneException(SharedPhoneError.failed);
    final j = jsonDecode(utf8.decode(res.bodyBytes));
    final secret = j is Map ? j['phone_secret'] : null;
    final name = j is Map ? j['name'] : null;
    if (secret is! String || !_secret.hasMatch(secret)) throw const SharedPhoneException(SharedPhoneError.failed);
    if ((j as Map)['operator_id'] != operatorId) throw const SharedPhoneException(SharedPhoneError.codeEnded);
    return RegisteredPhone(secret: secret, name: name is String ? name.trim() : '');
  } on SharedPhoneException {
    rethrow;
  } on FormatException {
    throw const SharedPhoneException(SharedPhoneError.failed);
  } on Object {
    // Offline, TLS failure, timeout.
    throw const SharedPhoneException(SharedPhoneError.network);
  } finally {
    if (client == null) c.close();
  }
}

/// Registers this phone while a small dialog says so; without signal it
/// offers to try again. Null when it was not registered.
Future<RegisteredPhone?> showPhoneRegistration(BuildContext context, {required Future<RegisteredPhone> Function() register}) =>
    showDialog<RegisteredPhone>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _RegistrationDialog(register: register),
    );

class _RegistrationDialog extends StatefulWidget {
  const _RegistrationDialog({required this.register});

  final Future<RegisteredPhone> Function() register;

  @override
  State<_RegistrationDialog> createState() => _RegistrationDialogState();
}

class _RegistrationDialogState extends State<_RegistrationDialog> {
  /// Null while the phone is being registered.
  SharedPhoneError? _error;
  bool _running = false;

  @override
  void initState() {
    super.initState();
    _run();
  }

  Future<void> _run() async {
    // Two quick taps: the code works only once.
    if (_running) return;
    _running = true;
    try {
      final phone = await widget.register();
      if (mounted) Navigator.of(context).pop(phone);
    } on SharedPhoneException catch (e) {
      if (mounted) setState(() => _error = e.error);
    } finally {
      _running = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final error = _error;
    return PopScope(
      // The answer comes only once: not left while it is on its way.
      canPop: error != null,
      child: AlertDialog(
        title: Text(l.phoneShelf),
        content: Text(switch (error) {
          null => l.sharedPhoneRegistering,
          SharedPhoneError.codeEnded => l.sharedPhoneCodeEnded,
          SharedPhoneError.network => l.errNetwork,
          SharedPhoneError.failed => l.errServerBusy,
        }),
        actions: [
          if (error != null) TextButton(onPressed: () => Navigator.pop(context), child: Text(l.closeButton)),
          if (error != null && error != SharedPhoneError.codeEnded)
            FilledButton(
              key: const Key('register-again'),
              onPressed: () {
                setState(() => _error = null);
                _run();
              },
              child: Text(l.retryButton),
            ),
        ],
      ),
    );
  }
}

/// Before a registered shared phone becomes a personal one.
Future<bool> confirmPersonalPhone(BuildContext context) async =>
    await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(c.l10n.personalPhoneConfirmTitle),
        content: Text(c.l10n.sharedPhoneNewCodeNeeded),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(c.l10n.cancelButton)),
          FilledButton(key: const Key('personal-phone'), onPressed: () => Navigator.pop(c, true), child: Text(c.l10n.personalPhoneConfirmButton)),
        ],
      ),
    ) ??
    false;
