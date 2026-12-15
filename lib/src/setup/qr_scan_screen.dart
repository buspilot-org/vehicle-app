import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../car/car_screen.dart';
import '../l10n/l10n.dart';
import '../ui/theme.dart';

/// Scans one QR code with the camera (on the phone, no network) and pops
/// with its text. A car screen has no camera (vehicle-app#150): the code's
/// text is pasted or typed instead.
class QrScanScreen extends StatefulWidget {
  const QrScanScreen({super.key, required this.title, required this.hint});

  final String title;
  final String hint;

  @override
  State<QrScanScreen> createState() => _QrScanScreenState();
}

/// The code's text, pasted or typed, where there is no camera.
class _PasteCodeScreen extends StatefulWidget {
  const _PasteCodeScreen({required this.title});

  final String title;

  @override
  State<_PasteCodeScreen> createState() => _PasteCodeScreenState();
}

class _PasteCodeScreenState extends State<_PasteCodeScreen> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _use() {
    final text = _text.text.trim();
    if (text.isNotEmpty) Navigator.of(context).pop(text);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(l.codePasteHint, style: Theme.of(context).textTheme.bodyLarge),
          const SizedBox(height: 16),
          TextField(
            key: const Key('code-paste'),
            controller: _text,
            autofocus: true,
            minLines: 3,
            maxLines: 6,
            decoration: InputDecoration(labelText: l.codePasteLabel),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 16),
          FilledButton(
            key: const Key('code-paste-use'),
            onPressed: _text.text.trim().isEmpty ? null : _use,
            child: Text(l.codePasteUse),
          ),
        ],
      ),
    );
  }
}

class _QrScanScreenState extends State<QrScanScreen> {
  // Not made on a car screen: mobile_scanner has no Linux version.
  late final _scanner = MobileScannerController(formats: const [BarcodeFormat.qrCode], detectionSpeed: DetectionSpeed.noDuplicates);
  final _camera = !carScreen;
  bool _done = false;

  @override
  void dispose() {
    if (_camera) _scanner.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_done) return;
    for (final b in capture.barcodes) {
      final text = b.rawValue;
      if (text != null && text.isNotEmpty) {
        _done = true;
        Navigator.of(context).pop(text);
        return;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_camera) return _PasteCodeScreen(title: widget.title);
    final l = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: Column(
        children: [
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                MobileScanner(
                  controller: _scanner,
                  onDetect: _onDetect,
                  errorBuilder: (context, error) => Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        error.errorCode == MobileScannerErrorCode.permissionDenied ? l.cameraPermissionDenied : l.cameraUnavailable,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodyLarge?.copyWith(color: Colors.white),
                      ),
                    ),
                  ),
                ),
                // Where to hold the code: an asagi frame in the middle.
                IgnorePointer(
                  child: Center(
                    child: Container(
                      width: 240,
                      height: 240,
                      decoration: BoxDecoration(
                        // The light asagi of dark mode: visible on a dark camera picture.
                        border: Border.all(color: BuspilotColors.dark.primary, width: 4),
                        borderRadius: BorderRadius.circular(cardRadius),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
            child: Text(widget.hint, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyLarge),
          ),
        ],
      ),
    );
  }
}
