import 'package:flutter/services.dart';
import 'flavor_registry.g.dart';

class AppConfig {
  static String appName = 'My Device';
  static String domain = 'myshopmypoint.com';
  static String apiBaseUrl = 'https://$domain/api2';
  static String appDescription =
      'My Shop My Point DPC - Required for monitoring app usage and device control';
  static String currentFlavor = 'default';

  // Localized Terms
  static String currencySymbol = '₹';
  static String paymentTerm = 'EMI';

  // The resolved registry entry for the active flavor. Null until initialize()
  // has run (before that, the static defaults above apply — the myshopmypoint brand).
  static FlavorEntry? _entry;

  /// Premium (FastEmi) UI gate — replaces the copy-pasted 5-flavor OR-chains.
  static bool get usesFastEmiUi => _entry?.usesFastEmiUi ?? false;

  /// Novaryn flavor gate. The novaryn client is in the same area as another
  /// client running this same app, so its customer UI is deliberately given a
  /// distinct theme + layout (navy/royal-blue Novaryn look) so the two apps read
  /// as separate products. Scoped to this flavor only — no other client is
  /// affected. novaryn also sets usesFastEmiUi, so isNovaryn is checked FIRST at
  /// every UI branch to intercept before the FastEmi path.
  static bool get isNovaryn =>
      currentFlavor == 'novarynlock' ||
      currentFlavor == 'jssdemo' ||
      currentFlavor == 'intellixsoft' ||
      currentFlavor == 'smartlockerbd' ||
      currentFlavor == 'emisafesuperkey' ||
      currentFlavor == 'ndnlocker' ||
      currentFlavor == 'shreeramfintech';

  /// Prime Locker flavor gate. The renewjss client ("Prime Locker Pro") gets a
  /// distinct luxury dark-navy + gold theme and a custom kiosk lock screen
  /// matched to their reference. Scoped to this one flavor only — checked FIRST
  /// at every UI branch (renewjss also sets usesFastEmiUi) so it intercepts
  /// before the FastEmi path. No other client is affected.
  static bool get isPrimeLocker => currentFlavor == 'renewjss';

  /// Show the customer's loan card number (customer.loan_card_no from
  /// DeviceInfo.php). Only the shreeramfintech backend sends it.
  static bool get showsLoanCardNo => currentFlavor == 'shreeramfintech';

  /// IMEI auto-fill pilot (dialer *#06# + screenshot OCR + clipboard) and the
  /// IMEI-screen tweaks that go with it (keep typed IMEI on resume, scrollable
  /// default layout). Must match `imeiOcrFlavors` in android/app/build.gradle.kts.
  static bool get imeiAutoFill => currentFlavor == 'ailocker2';

  /// Whether to notify the server of enrollment updates (was the eplocker check).
  static bool get notifyEnrollUpdate => _entry?.notifyEnrollUpdate ?? false;

  static const MethodChannel _channel = MethodChannel('com.renew.jss/admin');

  static Future<void> initialize() async {
    try {
      final String? flavor = await _channel.invokeMethod<String>('getFlavor');

      if (flavor != null) {
        currentFlavor = flavor;
        // Single source of truth: lib/config/flavor_registry.g.dart (generated
        // from tool/flavors/flavors.yaml). A missing/unknown flavor falls back
        // to the myshopmypoint brand rather than silently shipping garbage.
        final entry = kFlavorRegistry[flavor] ?? kFlavorRegistry['myshopmypoint']!;
        _entry = entry;
        appName = entry.appName;
        domain = entry.domain;
        appDescription = entry.appDescription;
        currencySymbol = entry.currency;
        paymentTerm = entry.term;
        apiBaseUrl = 'https://${entry.domain}/api2';
      }
    } catch (e) {
      // Fallback to default
      print('Failed to get flavor: $e');
    }
  }
}
