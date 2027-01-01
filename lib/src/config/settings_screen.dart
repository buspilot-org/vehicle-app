import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../setup/service_config.dart';
import '../map/map_style.dart' show mapsAvailable;
import '../map/map_theme.dart';
import '../ui/theme_choice.dart';
import 'tracking_config.dart';

/// Edits [TrackingConfig]. [onSave] stores the settings (and applies them if
/// tracking is running).
///
/// Nothing typed gets lost: Save stays at the bottom of the screen however
/// far the form is scrolled (the keyboard covers it while typing), leaving with unsaved changes asks first, and a refused save
/// says what is missing. Normally a bus phone gets its address and ID from
/// the bus's code in Office; these fields are for the Buspilot team.
///
/// The ID and the token are the bus's credentials, and whoever holds the
/// phone can open this screen (vehicle-app#163). So the addresses, the ID and
/// the token are locked while they hold a value: the ID shows only its end,
/// the token stays hidden, and none of them can be changed (a changed address
/// would send the ID elsewhere). Showing and changing them needs a press and
/// hold and a confirmation, the same as leaving kiosk mode. Not a PIN yet.
/// The screen locks again when the app goes to the background, unless
/// something was changed (that stays until saved or left).
///
/// In a build with a [service] (the Play build), a changed address must be
/// that service's engine, the same rule as for the bus's code
/// (vehicle-app#169): the positions with the ID, and the vehicle token sent
/// to the engine address, must not go to another host. An address that was
/// already stored (an older bus code) is kept, so the other settings can
/// still be saved.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.initial,
    required this.onSave,
    required this.allowHttp,
    this.scanHint = false,
    this.onOneBus,
    this.service,
  });

  final TrackingConfig initial;
  final Future<void> Function(TrackingConfig config) onSave;
  final bool allowHttp;

  /// A phone that stays in one bus: an empty address or ID says to scan the
  /// bus's code from the office again (elsewhere it just asks to enter it).
  final bool scanHint;

  /// Opens "This phone for one bus" (only Buspilot Crew on the screen).
  /// Set on a phone that stays in one bus; shift phones do not get it.
  final VoidCallback? onOneBus;

  /// The build's service, or null in a build without one (any address).
  final ServiceConfig? service;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> with WidgetsBindingObserver {
  final _formKey = GlobalKey<FormState>();
  late final TrackingConfig _i = widget.initial;

  /// Whether a changed [value] (of a field stored as [stored]) is not the
  /// build service's engine (vehicle-app#169).
  bool _otherService(String value, String stored) {
    final service = widget.service;
    final v = value.trim();
    if (service == null || v.isEmpty || v == stored.trim()) return false;
    // A backslash: the position client might read the host differently.
    if (v.contains(r'\')) return true;
    return !sameOrigin(v, service.positionsUrl);
  }
  late final _serverUrl = TextEditingController(text: _i.serverUrl);
  late final _deviceId = TextEditingController(text: _i.deviceId);
  late final _interval = TextEditingController(text: '${_i.intervalSeconds}');
  late final _distance = TextEditingController(
    text: '${_i.distanceFilterMeters}',
  );
  late final _stopTimeout = TextEditingController(
    text: '${_i.stopTimeoutSeconds}',
  );
  late final _heartbeat = TextEditingController(text: '${_i.heartbeatSeconds}');
  late final _engineUrl = TextEditingController(text: _i.engineUrl);
  late final _token = TextEditingController(text: _i.vehicleToken);
  late final _iBeacon = TextEditingController(text: _i.iBeaconUuids.join('\n'));
  late final _eddystone = TextEditingController(
    text: _i.eddystoneNamespaces.join('\n'),
  );
  late TrackingAccuracy _accuracy = _i.accuracy;
  late bool _stopDetection = _i.stopDetection;
  bool _showToken = false;

  /// The addresses, the ID and the token can be read and changed. Locked
  /// while the ID or the token holds a value, which is nearly always: the
  /// store makes an ID on first use. Only empty ones hide nothing.
  late final bool _lockable = _i.deviceId.trim().isNotEmpty || _i.vehicleToken.trim().isNotEmpty;
  late bool _unlocked = !_lockable;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Left open after the office's visit: lock again when the phone is put
    // away, unless there is something to save first.
    if ((state == AppLifecycleState.hidden || state == AppLifecycleState.paused) && _lockable && _unlocked && !_dirty) {
      setState(() {
        _unlocked = false;
        _showToken = false;
      });
    }
  }
  late bool _oldAddress = _isOldAddress(_i.serverUrl);
  late bool _shortId = _isShortId(_i.deviceId);
  bool _saving = false;

  /// Something was changed since the screen opened.
  bool _dirty = false;

  void _changed() {
    if (!_dirty) setState(() => _dirty = true);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    for (final c in [
      _serverUrl,
      _deviceId,
      _interval,
      _distance,
      _stopTimeout,
      _heartbeat,
      _engineUrl,
      _token,
      _iBeacon,
      _eddystone,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(context.l10n.settingsFixFields)));
      return;
    }
    setState(() => _saving = true);
    final config = TrackingConfig(
      serverUrl: _serverUrl.text.trim(),
      deviceId: _deviceId.text.trim(),
      intervalSeconds: int.parse(_interval.text),
      distanceFilterMeters: int.parse(_distance.text),
      accuracy: _accuracy,
      stopDetection: _stopDetection,
      // Hidden (and not validated) while stop detection is off.
      stopTimeoutSeconds: _validOr(
        _stopTimeout.text,
        validateStopTimeout,
        TrackingConfig.defaultStopTimeoutSeconds,
      ),
      heartbeatSeconds: _validOr(
        _heartbeat.text,
        validateHeartbeat,
        TrackingConfig.defaultHeartbeatSeconds,
      ),
      engineUrl: _engineUrl.text.trim(),
      vehicleToken: _token.text.trim(),
      iBeaconUuids: splitIds(_iBeacon.text),
      eddystoneNamespaces: splitIds(_eddystone.text),
    );
    try {
      await widget.onSave(config);
      if (!mounted) return;
      setState(() => _dirty = false);
      Navigator.of(context).pop();
    } catch (_) {
      // Nothing saved: say so, keep what was typed.
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(context.l10n.settingsSaveFailed)));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// Leaving with unsaved changes: save them, or leave them.
  Future<void> _confirmLeave() async {
    final l = context.l10n;
    final save = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(l.settingsUnsavedTitle),
        content: Text(l.settingsUnsavedBody),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(l.settingsDiscardButton)),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(l.saveButton)),
        ],
      ),
    );
    if (save == null || !mounted) return;
    if (save) {
      await _save();
    } else {
      setState(() => _dirty = false);
      Navigator.of(context).pop();
    }
  }

  Future<void> _unlock() async {
    final l = context.l10n;
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(l.settingsUnlockTitle),
        content: Text(l.settingsUnlockBody),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(l.cancelButton)),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(l.settingsUnlockButton)),
        ],
      ),
    );
    if (yes == true && mounted) setState(() => _unlocked = true);
  }

  static bool _isOldAddress(String v) =>
      v.trim().isNotEmpty && !isEnginePositionsUrl(v);

  static bool _isShortId(String v) =>
      v.trim().isNotEmpty && !isEngineDeviceId(v);

  static int _validOr(
    String text,
    String? Function(int?) validate,
    int fallback,
  ) {
    final v = int.tryParse(text);
    return validate(v) == null ? v! : fallback;
  }

  @override
  Widget build(BuildContext context) {
    final digits = [FilteringTextInputFormatter.digitsOnly];
    final theme = Theme.of(context);
    final l = context.l10n;
    Widget section(String title) => Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 8),
      child: Text(title, style: theme.textTheme.titleMedium),
    );
    const gap = SizedBox(height: 16);
    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_saving) _confirmLeave();
      },
      child: Scaffold(
      appBar: AppBar(title: Text(l.settingsTitle)),
      // Visible however far the form is scrolled (not above the keyboard).
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton(
            key: const Key('settings-save'),
            onPressed: _saving ? null : _save,
            child: Text(l.saveButton),
          ),
        ),
      ),
      body: Form(
        key: _formKey,
        onChanged: _changed,
        // Not a lazy ListView: a field scrolled out of view would not be
        // validated on save (the form only checks built fields).
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const ThemeChoice(),
              if (mapsAvailable) const MapThemePicker(),
              if (widget.onOneBus != null) ...[
                Card(
                  key: const Key('settings-one-bus'),
                  margin: EdgeInsets.zero,
                  child: ListTile(
                    leading: const Icon(Icons.lock_outline),
                    title: Text(l.oneBusTitle),
                    subtitle: Text(l.oneBusSubtitle),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: widget.onOneBus,
                  ),
                ),
                const SizedBox(height: 16),
              ],
              Text(l.sectionSending, style: theme.textTheme.titleMedium),
              const SizedBox(height: 8),
              if (!_unlocked) ...[
                Text(l.settingsLockedNote, style: theme.textTheme.bodyMedium),
                const SizedBox(height: 8),
                // Press and hold only, as for leaving kiosk mode.
                OutlinedButton.icon(
                  key: const Key('settings-unlock'),
                  icon: const Icon(Icons.lock_outline),
                  onPressed: () => ScaffoldMessenger.of(context)
                    ..hideCurrentSnackBar()
                    ..showSnackBar(SnackBar(content: Text(l.settingsUnlockHint))),
                  onLongPress: _unlock,
                  label: Text(l.settingsUnlockLongPress),
                ),
                gap,
              ],
              TextFormField(
                controller: _serverUrl,
                readOnly: !_unlocked,
                decoration: InputDecoration(
                  labelText: l.serverUrlLabel,
                  hintText: 'https://engine.example.org/v1/positions',
                  // An old Traccar address still works until that server is
                  // switched off, so it is a hint, not an error.
                  helperText: _oldAddress ? l.serverUrlOld : l.serverUrlHelper,
                  helperMaxLines: 3,
                  errorMaxLines: 3,
                ),
                onChanged: (v) {
                  final old = _isOldAddress(v);
                  if (old != _oldAddress) setState(() => _oldAddress = old);
                },
                keyboardType: TextInputType.url,
                autocorrect: false,
                // Empty: the bus's code from Office sets it.
                validator: (v) => (v ?? '').trim().isEmpty && widget.scanHint
                    ? l.settingsScanAgain
                    : validateServerUrl(
                            v ?? '',
                            allowHttp: widget.allowHttp,
                            l10n: l,
                          ) ??
                          (_otherService(v ?? '', _i.serverUrl) ? l.setupErrOtherAddress : null),
              ),
              gap,
              if (!_unlocked)
                // Only the end of the ID; the full ID is never on the
                // screen while locked. Still validated on save.
                TextFormField(
                  key: const Key('settings-device-id-masked'),
                  initialValue: maskId(_deviceId.text),
                  readOnly: true,
                  enableInteractiveSelection: false,
                  decoration: InputDecoration(
                    labelText: l.deviceIdLabel,
                    helperText: _shortId ? l.deviceIdTooShort : l.deviceIdHelper,
                    helperMaxLines: 3,
                    errorMaxLines: 3,
                  ),
                  validator: (_) => _deviceId.text.trim().isEmpty && widget.scanHint
                      ? l.settingsScanAgain
                      : validateDeviceId(_deviceId.text.trim(), serverUrl: _serverUrl.text, l10n: l),
                )
              else
                TextFormField(
                  controller: _deviceId,
                  decoration: InputDecoration(
                    labelText: l.deviceIdLabel,
                    helperText: _shortId ? l.deviceIdTooShort : l.deviceIdHelper,
                    helperMaxLines: 3,
                    errorMaxLines: 3,
                    suffixIcon: IconButton(
                      tooltip: l.newRandomId,
                      icon: const Icon(Icons.refresh),
                      onPressed: () => setState(() {
                        _deviceId.text = generateDeviceId();
                        _shortId = false;
                        _dirty = true;
                      }),
                    ),
                  ),
                  autocorrect: false,
                  onChanged: (v) {
                    final short = _isShortId(v);
                    if (short != _shortId) setState(() => _shortId = short);
                  },
                  validator: (v) => (v ?? '').trim().isEmpty && widget.scanHint
                      ? l.settingsScanAgain
                      : validateDeviceId(
                          (v ?? '').trim(),
                          serverUrl: _serverUrl.text,
                          l10n: l,
                        ),
                ),
              section(l.sectionEngine),
              TextFormField(
                controller: _engineUrl,
                readOnly: !_unlocked,
                decoration: InputDecoration(
                  labelText: l.engineUrlLabel,
                  hintText: 'https://engine.example.org',
                  helperText: l.engineUrlHelper,
                  helperMaxLines: 3,
                  errorMaxLines: 3,
                ),
                keyboardType: TextInputType.url,
                autocorrect: false,
                validator: (v) =>
                    validateEngineUrl(
                      v ?? '',
                      allowHttp: widget.allowHttp,
                      l10n: l,
                    ) ??
                    (_otherService(v ?? '', _i.engineUrl) ? l.setupErrOtherAddress : null),
              ),
              gap,
              TextFormField(
                controller: _token,
                obscureText: !_unlocked || !_showToken,
                readOnly: !_unlocked,
                enableSuggestions: false,
                autocorrect: false,
                decoration: InputDecoration(
                  labelText: l.vehicleTokenLabel,
                  helperText: l.vehicleTokenHelper,
                  suffixIcon: !_unlocked ? null : IconButton(
                    tooltip: _showToken ? l.hideButton : l.showButton,
                    icon: Icon(
                      _showToken ? Icons.visibility_off : Icons.visibility,
                    ),
                    onPressed: () => setState(() => _showToken = !_showToken),
                  ),
                ),
                validator: (v) =>
                    validateVehicleToken((v ?? '').trim(), l10n: l),
              ),
              section(l.sectionPositions),
              DropdownButtonFormField<TrackingAccuracy>(
                initialValue: _accuracy,
                decoration: InputDecoration(
                  labelText: l.accuracyLabel,
                  helperText: l.accuracyHelper,
                  helperMaxLines: 3,
                ),
                items: [
                  DropdownMenuItem(
                    value: TrackingAccuracy.highest,
                    child: Text(l.accuracyHighest),
                  ),
                  DropdownMenuItem(
                    value: TrackingAccuracy.high,
                    child: Text(l.accuracyHigh),
                  ),
                  DropdownMenuItem(
                    value: TrackingAccuracy.medium,
                    child: Text(l.accuracyMedium),
                  ),
                  DropdownMenuItem(
                    value: TrackingAccuracy.low,
                    child: Text(l.accuracyLow),
                  ),
                ],
                onChanged: (v) => setState(() => _accuracy = v ?? _accuracy),
              ),
              gap,
              TextFormField(
                controller: _interval,
                decoration: InputDecoration(
                  labelText: l.intervalLabel,
                  helperText: l.intervalHelper,
                ),
                keyboardType: TextInputType.number,
                inputFormatters: digits,
                validator: (v) =>
                    validateInterval(int.tryParse(v ?? ''), l10n: l),
              ),
              gap,
              TextFormField(
                controller: _distance,
                decoration: InputDecoration(
                  labelText: l.distanceLabel,
                  helperText: l.distanceHelper,
                  helperMaxLines: 3,
                ),
                keyboardType: TextInputType.number,
                inputFormatters: digits,
                validator: (v) =>
                    validateDistanceFilter(int.tryParse(v ?? ''), l10n: l),
              ),
              gap,
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(l.pauseGpsTitle),
                subtitle: Text(l.pauseGpsSubtitle),
                value: _stopDetection,
                onChanged: (v) => setState(() {
                  _stopDetection = v;
                  _dirty = true;
                }),
              ),
              if (_stopDetection) ...[
                TextFormField(
                  controller: _stopTimeout,
                  decoration: InputDecoration(
                    labelText: l.parkedAfterLabel,
                    helperText: l.parkedAfterHelper,
                  ),
                  keyboardType: TextInputType.number,
                  inputFormatters: digits,
                  validator: (v) =>
                      validateStopTimeout(int.tryParse(v ?? ''), l10n: l),
                ),
                gap,
                TextFormField(
                  controller: _heartbeat,
                  decoration: InputDecoration(
                    labelText: l.heartbeatLabel,
                    helperText: l.heartbeatHelper,
                  ),
                  keyboardType: TextInputType.number,
                  inputFormatters: digits,
                  validator: (v) =>
                      validateHeartbeat(int.tryParse(v ?? ''), l10n: l),
                ),
              ],
              section(l.tagsTitle),
              TextFormField(
                controller: _iBeacon,
                decoration: InputDecoration(
                  labelText: l.iBeaconLabel,
                  helperText: l.iBeaconHelper,
                ),
                autocorrect: false,
                minLines: 1,
                maxLines: 4,
                validator: (v) =>
                    validateTagIds(splitIds(v ?? ''), const [], l10n: l),
              ),
              gap,
              TextFormField(
                controller: _eddystone,
                decoration: InputDecoration(
                  labelText: l.eddystoneLabel,
                  helperText: l.eddystoneHelper,
                  helperMaxLines: 3,
                ),
                autocorrect: false,
                minLines: 1,
                maxLines: 4,
                validator: (v) =>
                    validateTagIds(const [], splitIds(v ?? ''), l10n: l),
              ),
              const SizedBox(height: 24),
              Text(l.settingsPrivacyNote, style: theme.textTheme.bodySmall),
            ],
          ),
        ),
      ),
      ),
    );
  }
}
