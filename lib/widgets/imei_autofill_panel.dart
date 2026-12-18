import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../utils/imei_utils.dart';

/// IMEI auto-fill helpers shown above the manual IMEI fields.
///
/// Android 10+ won't let this app read the IMEI, so these get the IMEI that the
/// phone itself displays into the fields:
///  1. "Show IMEI" opens the dialer with *#06#; the person takes a screenshot.
///  2. "Read from screenshot" picks that screenshot (system photo picker, no
///     permission) and reads it on-device (ML Kit OCR in the native layer).
///  3. "Copy from About phone" / "Paste": long-press IMEI → Copy in Settings;
///     the clipboard is checked automatically on return.
///
/// It only fills the text fields; Save still validates (15 digits + Luhn) and
/// shows the "Confirm IMEI" step. Hidden entirely unless the native build
/// includes the OCR module (see `imeiOcrFlavors` in android/app/build.gradle.kts).
class ImeiAutoFillPanel extends StatefulWidget {
  final TextEditingController imei1Controller;
  final TextEditingController imei2Controller;
  final Color accent;
  final bool dark;

  const ImeiAutoFillPanel({
    super.key,
    required this.imei1Controller,
    required this.imei2Controller,
    this.accent = const Color(0xFF2E3192),
    this.dark = false,
  });

  @override
  State<ImeiAutoFillPanel> createState() => _ImeiAutoFillPanelState();
}

class _ImeiAutoFillPanelState extends State<ImeiAutoFillPanel>
    with WidgetsBindingObserver {
  static const _channel = MethodChannel('com.renew.jss/imei_helper');

  bool _supported = false;
  bool _reading = false;
  bool _checkClipboardOnResume = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _channel
        .invokeMethod<bool>('isSupported')
        .then((v) {
          if (mounted && v == true) setState(() => _supported = true);
        })
        .catchError((_) {});
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _checkClipboardOnResume) {
      _checkClipboardOnResume = false;
      // The window needs focus before Android lets us read the clipboard.
      Future.delayed(const Duration(milliseconds: 600), () {
        if (mounted) _fillFromClipboard(fromSettings: true);
      });
    }
  }

  // ── actions ────────────────────────────────────────────────────────────────

  Future<void> _openDialer() async {
    final ok = await _invokeBool('openImeiDialer');
    if (!ok) {
      _snack('Could not open the dialer. Dial *#06# yourself.', error: true);
    }
  }

  Future<void> _readScreenshot() async {
    if (_reading) return;
    setState(() => _reading = true);
    try {
      final text = await _channel.invokeMethod<String>('pickScreenshotText');
      if (text == null) return; // picker cancelled
      final imeis = findImeisInText(text);
      if (imeis.isEmpty) {
        _snack(
          'No IMEI found in that image. Pick the screenshot of the *#06# '
          'IMEI screen, or type the IMEI below.',
          error: true,
        );
        return;
      }
      _apply(imeis, 'screenshot');
    } on PlatformException catch (e) {
      _snack(
        'Could not read the screenshot (${e.message ?? e.code}). '
        'Type the IMEI below.',
        error: true,
      );
    } catch (_) {
      _snack(
        'Could not read the screenshot. Type the IMEI below.',
        error: true,
      );
    } finally {
      if (mounted) setState(() => _reading = false);
    }
  }

  Future<void> _openAboutPhone() async {
    _checkClipboardOnResume = true;
    final ok = await _invokeBool('openAboutPhone');
    if (!ok) {
      _checkClipboardOnResume = false;
      _snack('Could not open Settings.', error: true);
    }
  }

  Future<void> _fillFromClipboard({bool fromSettings = false}) async {
    String? text;
    try {
      text = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
    } catch (_) {}
    final imeis = findImeisInText(text);
    if (imeis.isEmpty) {
      _snack(
        fromSettings
            ? 'No IMEI copied. In About phone, long-press the IMEI, tap Copy, '
                  'then come back.'
            : 'Clipboard has no valid IMEI.',
        error: true,
      );
      return;
    }
    _apply(imeis, 'clipboard');
  }

  /// Puts found IMEIs into the fields. Two or more → IMEI 1 and IMEI 2.
  /// One → the first field that doesn't already hold a valid IMEI.
  void _apply(List<String> imeis, String source) {
    final c1 = widget.imei1Controller;
    final c2 = widget.imei2Controller;
    if (imeis.length >= 2) {
      c1.text = imeis[0];
      c2.text = imeis[1];
      _snack(
        'IMEI 1 and IMEI 2 filled from $source. Check them, then tap Save.',
      );
      return;
    }
    final v = imeis.first;
    if (c1.text == v || c2.text == v) {
      _snack('That IMEI is already filled in.');
    } else if (!isValidImei(c1.text)) {
      c1.text = v;
      _snack('IMEI 1 filled from $source. Now get IMEI 2 the same way.');
    } else if (!isValidImei(c2.text)) {
      c2.text = v;
      _snack('IMEI 2 filled from $source. Check both, then tap Save.');
    } else {
      _snack(
        'Both fields already have an IMEI. Clear one to replace it.',
        error: true,
      );
    }
  }

  Future<bool> _invokeBool(String method) async {
    try {
      return await _channel.invokeMethod<bool>(method) ?? false;
    } catch (_) {
      return false;
    }
  }

  void _snack(String msg, {bool error = false}) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.hideCurrentSnackBar();
    messenger?.showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: error ? Colors.red[700] : Colors.green[700],
        duration: const Duration(seconds: 5),
      ),
    );
  }

  // ── UI ─────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    if (!_supported) return const SizedBox.shrink();

    final accent = widget.accent;
    final textColor = widget.dark ? Colors.white : const Color(0xFF1F2937);
    final mutedColor = widget.dark ? Colors.white70 : const Color(0xFF6B7280);

    Widget step(String n, String title, String hint) => Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 10,
            backgroundColor: accent,
            child: Text(
              n,
              style: const TextStyle(
                fontSize: 11,
                color: Colors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: '$title  ',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: textColor,
                    ),
                  ),
                  TextSpan(
                    text: hint,
                    style: TextStyle(color: mutedColor),
                  ),
                ],
              ),
              style: const TextStyle(fontSize: 12.5, height: 1.3),
            ),
          ),
        ],
      ),
    );

    final outlined = OutlinedButton.styleFrom(
      foregroundColor: accent,
      side: BorderSide(color: accent.withValues(alpha: 0.6)),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    );

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 18),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: widget.dark ? 0.14 : 0.06),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: accent.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.auto_awesome_rounded, size: 18, color: accent),
              const SizedBox(width: 6),
              Text(
                'Fill IMEI automatically',
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  color: textColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          step(
            '1',
            'Show IMEI',
            'opens the dialer: tap # to show your IMEI. '
            'Take a screenshot (Power + Volume Down), then press Back.',
          ),
          step('2', 'Read screenshot', 'pick that screenshot.'),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  style: outlined,
                  onPressed: _openDialer,
                  icon: const Icon(Icons.dialpad_rounded, size: 18),
                  label: const Text('1. Show IMEI'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: accent,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 10,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  onPressed: _reading ? null : _readScreenshot,
                  icon: _reading
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.image_search_rounded, size: 18),
                  label: const Text('2. Read screenshot'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'or copy it:',
                style: TextStyle(fontSize: 12.5, color: mutedColor),
              ),
              TextButton.icon(
                style: TextButton.styleFrom(foregroundColor: accent),
                onPressed: _openAboutPhone,
                icon: const Icon(Icons.settings_rounded, size: 16),
                label: const Text('About phone'),
              ),
              TextButton.icon(
                style: TextButton.styleFrom(foregroundColor: accent),
                onPressed: () => _fillFromClipboard(),
                icon: const Icon(Icons.content_paste_rounded, size: 16),
                label: const Text('Paste'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
