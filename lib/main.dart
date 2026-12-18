import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:emi_locker_dpc/services/policy_api_service.dart';
import 'package:emi_locker_dpc/services/imei_service.dart';
import 'package:emi_locker_dpc/widgets/imei_input_screen.dart';
import 'package:emi_locker_dpc/widgets/permission_setup_screen.dart';
import 'package:emi_locker_dpc/widgets/main_screen.dart';
import 'package:emi_locker_dpc/utils/imei_utils.dart';
import 'config/app_config.dart';
import 'config/fastemi_theme.dart';
import 'config/novaryn_theme.dart';
import 'config/prime_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppConfig.initialize();
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: AppConfig.appName,
      theme: AppConfig.isPrimeLocker
          ? buildPrimeTheme()
          : AppConfig.isNovaryn
              ? buildNovarynTheme()
              : (AppConfig.usesFastEmiUi
                  ? FastEmiTheme.themeData
                  : ThemeData(
                      primarySwatch: Colors.blue, fontFamily: 'Roboto')),
      home: const HomePage(),
      debugShowCheckedModeBanner: false,
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with WidgetsBindingObserver {
  Map<String, dynamic>? deviceInfo;
  bool isLoadingDeviceInfo = false;
  bool _showImeiInput = false;
  bool _showPermissionSetup = false;
  // Opt #10: Cache setup completion in-memory so didChangeAppLifecycleState
  // never needs to touch SharedPreferences (async disk read) on every resume.
  bool _setupCompleted = false;
  // Device-info self-heal: a low-frequency retry that keeps trying until the
  // retailer's entry is fetched, plus a guard so overlapping triggers (resume +
  // timer) don't run concurrent fetches. Fixes the intermittent "stuck on Loading"
  // where a single failed first fetch (post-enroll backend race / transient timeout)
  // used to leave the home screen on "Loading..." forever with no retry.
  Timer? _deviceInfoRetryTimer;
  bool _isFetchingDeviceInfo = false;
  final TextEditingController _imei1Controller = TextEditingController();
  final TextEditingController _imei2Controller = TextEditingController();
  // Bug 6: why the device-info lookup failed (null = OK / still loading), whether
  // the IMEI screen was opened from the home screen (shows Cancel; saving returns
  // to home instead of the one-time permission setup), and a once-per-session
  // guard for auto-opening it when the stored IMEI is unrecoverable.
  ImeiLookupIssue? _lookupIssue;
  bool _reenterMode = false;
  bool _autoReenterShown = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkImeiSetup();
  }

  /// CHECK BOTH IMEI AND PERMISSIONS - ATOMIC OPERATION
  /// This ensures the UI shows the correct screen based on both conditions
  /// Returns early to prevent starting services before permission screen
  Future<void> _checkImeiSetup() async {
    try {
      print('RunningDPC: Starting IMEI and permission check...');

      // Step 1: Check IMEI
      final deviceImeis = await ImeiService.getDeviceImeis();
      final isImeiSaved = await ImeiService.isImeiSaved();

      if (!isImeiSaved ||
          deviceImeis == null ||
          deviceImeis!['imei1'] == null ||
          deviceImeis!['imei2'] == null) {
        // This also runs on every resume during setup. If the IMEI screen is
        // already open, keep what was typed / auto-filled (the user may have just
        // come back from the *#06# dialer or About phone) unless the device
        // itself gave us a valid IMEI.
        final device1 = normalizeImei(deviceImeis?['imei1']);
        final device2 = normalizeImei(deviceImeis?['imei2']);
        final keepTyped = AppConfig.imeiAutoFill && _showImeiInput;
        setState(() {
          _showImeiInput = true;
          _showPermissionSetup = false;
          if (device1 != null || !keepTyped) _imei1Controller.text = device1 ?? '';
          if (device2 != null || !keepTyped) _imei2Controller.text = device2 ?? '';
        });
        print('RunningDPC: IMEI not saved - showing IMEI screen');
        return; // STOP HERE - don't proceed further
      }

      // Step 2: IMEI is saved. The permission screen is a ONE-TIME enrollment step.
      // It must appear only until enrollment completes (user presses Continue) and
      // NEVER again afterwards — even if a live permission check reports something as
      // not-granted (battery-optimization / accessibility often read back as false
      // after a relaunch). So the screen is gated purely on the persisted
      // 'permissions_setup_completed' flag, not on a live permission re-check.
      final prefs = await SharedPreferences.getInstance();
      final setupCompleted =
          prefs.getBool('permissions_setup_completed') ?? false;

      if (!setupCompleted && await ImeiService.isSavedImei1Unrecoverable()) {
        // Bug 6: saved IMEI can't be cleaned into a valid 15-digit IMEI (wrong
        // length / typo). Ask for it again before enrollment continues.
        print('RunningDPC: Saved IMEI invalid - showing IMEI screen');
        // resume: don't wipe what was entered (auto-fill pilot only)
        final keepTyped = AppConfig.imeiAutoFill && _showImeiInput;
        setState(() {
          _showImeiInput = true;
          _showPermissionSetup = false;
          if (!keepTyped) {
            _imei1Controller.text = '';
            _imei2Controller.text = normalizeImei(deviceImeis['imei2']) ?? '';
          }
        });
        return;
      }

      if (!setupCompleted) {
        print('RunningDPC: Enrollment not completed - showing permission screen');
        setState(() {
          _showImeiInput = false;
          _showPermissionSetup = true;
        });
        return; // STOP HERE - don't start services until enrollment completes
      }

      // Enrollment already completed -> ALWAYS the main screen from here on.
      _setupCompleted = true; // keep in-memory cache in sync for the resume guard
      print('RunningDPC: Enrollment completed - showing main screen');
      setState(() {
        _showImeiInput = false;
        _showPermissionSetup = false;
      });

      // Auto-start services on (re)launch. Best-effort: a failure here must NOT
      // bounce the user back to the permission screen — enrollment is already done.
      // ✅ ANR FIX: Run all service-start MethodChannel calls in PARALLEL.
      // Opt #4: the 4 no-op calls (initializeFCM etc.) were already removed.
      try {
        const platform = MethodChannel('com.renew.jss/admin');
        await Future.wait([
          platform.invokeMethod('startService'),
          platform.invokeMethod('startBackgroundMonitoring'),
          platform.invokeMethod('startLocationMonitoring'),
          platform.invokeMethod('applyAdminStartup'),
        ]).catchError((e) {
          print('RunningDPC: Non-fatal error during parallel service start: $e');
          return <dynamic>[];
        });
      } catch (e) {
        print('RunningDPC: Error starting services (non-fatal): $e');
      }

      _loadDeviceInfo();
    } catch (e) {
      print('RunningDPC: Error in _checkImeiSetup: $e');
      setState(() {
        _showImeiInput = true;
        _showPermissionSetup = false;
      });
    }
  }

  static const _invalidImei1Message =
      'Invalid IMEI. Dial *#06# on this phone and enter the 15-digit IMEI 1.';
  static const _invalidImei2Message =
      'Invalid IMEI 2. Dial *#06# on this phone and enter the 15-digit IMEI 2.';

  void _showImeiError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.red,
        duration: const Duration(seconds: 6),
      ),
    );
  }

  Future<bool> _confirmImei(String imei1, String imei2) async {
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('Confirm IMEI'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Confirm IMEI 1: $imei1',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Text('IMEI 2: $imei2', style: const TextStyle(fontSize: 14)),
            const SizedBox(height: 12),
            const Text('It must match what *#06# shows on this phone.',
                style: TextStyle(fontSize: 12.5)),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Edit'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> _saveImei() async {
    // Bug 6: everything entered goes through the single normalizer. Nothing is
    // saved, no token is registered and no backend call is made unless IMEI 1
    // (and IMEI 2) are valid 15-digit, Luhn-correct IMEIs.
    final raw1 = _imei1Controller.text;
    final raw2 = _imei2Controller.text;
    final pair1 = parseImeiPair(raw1); // "IMEI1:… IMEI2:…" pasted into field 1
    final imei1 = pair1.imei1 ?? normalizeImei(raw1);
    final imei2 = normalizeImei(raw2) ??
        (raw2.trim().isEmpty ? pair1.imei2 : null);

    if (imei1 == null) {
      _showImeiError(_invalidImei1Message);
      return;
    }
    if (imei2 == null) {
      _showImeiError(_invalidImei2Message);
      return;
    }

    if (!await _confirmImei(imei1, imei2) || !mounted) return;
    _imei1Controller.text = imei1;
    _imei2Controller.text = imei2;

    try {
      await ImeiService.saveUserImei(imei1, imei2);

      if (_setupCompleted) {
        // Re-entered from the home screen on an enrolled device: go back home,
        // register the token once with the corrected IMEI, and look it up again.
        setState(() {
          _showImeiInput = false;
          _showPermissionSetup = false;
          _reenterMode = false;
          _lookupIssue = null;
          deviceInfo = null;
        });
        await _syncTokenOnce();
        _loadDeviceInfo();
      } else {
        // Show permission screen
        setState(() {
          _showImeiInput = false;
          _reenterMode = false;
          _showPermissionSetup = true;
        });
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('IMEI saved successfully'),
          backgroundColor: Colors.green,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error saving IMEI: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  /// The normal FCM token registration (native 'refreshToken'), run once per
  /// user action — never on a timer.
  Future<void> _syncTokenOnce() async {
    try {
      const platform = MethodChannel('com.renew.jss/admin');
      await platform.invokeMethod('refreshToken');
    } catch (e) {
      print('RunningDPC: Token sync after IMEI change failed: $e');
    }
  }

  /// Home-screen "Re-enter IMEI": reopen the IMEI screen pre-filled with the
  /// saved values (only when they are valid).
  Future<void> _openReenterImei() async {
    final saved = await ImeiService.getSavedImei();
    if (!mounted) return;
    setState(() {
      _reenterMode = true;
      _showImeiInput = true;
      _showPermissionSetup = false;
      _imei1Controller.text = normalizeImei(saved?['imei1']) ?? '';
      _imei2Controller.text = normalizeImei(saved?['imei2']) ?? '';
    });
  }

  void _cancelReenterImei() {
    setState(() {
      _reenterMode = false;
      _showImeiInput = false;
    });
    _loadDeviceInfo();
  }

  /// Home-screen "Sync"/"Retry": one token registration + one lookup.
  Future<void> _syncAndRetryLookup() async {
    setState(() => _lookupIssue = null);
    await _syncTokenOnce();
    _loadDeviceInfo();
  }

  Future<void> _onAllPermissionsGranted() async {
    print('RunningDPC: All permissions granted - closing permission screen');

    // Enroll device hardware identity (manufacturer/brand/model) to the
    // flavor-specific /api2/deviceEnroll.php. Runs for EVERY flavor the moment
    // the user grants all permissions and taps Continue. Fire-and-forget so it
    // never blocks closing the permission screen / starting services.
    () async {
      try {
        final ok = await PolicyApiService.enrollDeviceInfo();
        print('RunningDPC: deviceEnroll ${ok ? 'succeeded' : 'failed'}');
      } catch (e) {
        print('RunningDPC: Error during deviceEnroll call: $e');
      }
    }();

    // For flavors that opt into enroll-update notification, notify the server
    // when setup starts after permissions (driven by the registry, not a name literal).
    if (AppConfig.notifyEnrollUpdate) {
      () async {
        try {
          final savedImei = await ImeiService.getSavedImei();
          final imei = savedImei?['imei1'] ?? _imei1Controller.text;
          if (imei.isNotEmpty) {
            print(
              'RunningDPC: eplocker setup started, invoking isEnrollUpdate for IMEI: $imei',
            );
            await PolicyApiService.isEnrollUpdate(imei);
          } else {
            print(
              'RunningDPC: IMEI is empty, cannot invoke isEnrollUpdate API',
            );
          }
        } catch (e) {
          print('RunningDPC: Error during isEnrollUpdate call: $e');
        }
      }();
    }

    try {
      const platform = MethodChannel('com.renew.jss/admin');
      // ✅ ANR FIX: Run all service-start MethodChannel calls in PARALLEL.
      // Sequential `await` blocks the Android platform thread for each call.
      // Opt #4: Removed 4 no-op calls — see _checkImeiSetup for details.
      await Future.wait([
        platform.invokeMethod('startService'),
        platform.invokeMethod('startNotificationService'),
        platform.invokeMethod('startBackgroundMonitoring'),
        platform.invokeMethod('startLocationMonitoring'),
        platform.invokeMethod('applyAdminStartup'),
      ]).catchError((e) {
        print('RunningDPC: Non-fatal error during parallel service start: $e');
        return <dynamic>[];
      });
      print('RunningDPC: All services started');

    } catch (e) {
      print('RunningDPC: Error starting services: $e');
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('permissions_setup_completed', true);
      // Opt #10: Keep in-memory cache in sync so resume guard is instant.
      _setupCompleted = true;
      print('RunningDPC: Saved permissions_setup_completed = true to SharedPreferences');
    } catch (e) {
      print('RunningDPC: Error saving setup completion flag: $e');
    }

    setState(() {
      _showPermissionSetup = false;
    });

    _loadDeviceInfo();
  }

  Future<void> _loadDeviceInfo() async {
    if (_showImeiInput) return;
    // Guard against overlapping fetches (resume + retry timer + enroll can all call this).
    if (_isFetchingDeviceInfo) return;
    _isFetchingDeviceInfo = true;

    if (mounted && deviceInfo == null) {
      setState(() {
        isLoadingDeviceInfo = true;
      });
    }

    try {
      final savedImei = await ImeiService.getSavedImei();
      if (savedImei == null) {
        // Can't query without an IMEI; the background retry will try again shortly.
        _scheduleDeviceInfoRetry();
        return;
      }

      // Retry a few times with backoff within this single invocation. This absorbs the
      // two common intermittent failures right after enrollment:
      //  - the retailer's backend row not yet queryable by this IMEI (propagation lag), and
      //  - one slow/timed-out response while the radio/CPU are busy post-enroll.
      Map<String, dynamic>? loaded;
      String retailerPhone = '';
      const backoffs = [
        Duration(seconds: 2),
        Duration(seconds: 4),
        Duration(seconds: 8),
      ];
      for (int attempt = 0; attempt <= backoffs.length; attempt++) {
        final info = await PolicyApiService.fetchDeviceInfoWithDeviceImei(
          imei1: savedImei['imei1'],
          imei2: savedImei['imei2'],
        );
        if (info != null) {
          retailerPhone = info.user.phone;
          loaded = {
            'customerName': info.customer.customerName,
            'retailerName': info.user.userName,
            'retailerPhone': info.user.phone,
            'deviceModel': '${info.customer.brand} ${info.customer.model}',
            'loanCardNo': info.customer.loanCardNo,
            'totalEmi': info.emiSummary.totalEmi.toString(),
            'pendingEmi': int.tryParse(info.emiSummary.pendingEmi) ?? 0,
          };
          break;
        }
        if (attempt < backoffs.length) {
          await Future.delayed(backoffs[attempt]);
        }
      }

      if (loaded != null) {
        _deviceInfoRetryTimer?.cancel();
        _deviceInfoRetryTimer = null;
        if (mounted) {
          setState(() {
            deviceInfo = loaded;
            isLoadingDeviceInfo = false;
            _lookupIssue = null;
          });
        }
        // 🚀 SYNC: Save retailer phone to native authorized store for offline locking.
        if (retailerPhone.isNotEmpty) {
          const platform = MethodChannel('com.renew.jss/admin');
          platform.invokeMethod('saveRetailerPhone', {'phone': retailerPhone});
          print('RunningDPC: Syncing retailer phone with native store: $retailerPhone');
        }
        print('RunningDPC: Device info loaded successfully');
      } else {
        // Still nothing after retries — keep a low-frequency background retry so the
        // screen self-heals without a manual app restart (resume also re-fetches).
        // Bug 6: instead of an endless "Loading...", say why and offer actions.
        final issue = PolicyApiService.lastDeviceInfoNotFound
            ? ImeiLookupIssue.notFound
            : ImeiLookupIssue.unreachable;
        if (issue == ImeiLookupIssue.notFound &&
            !_autoReenterShown &&
            await ImeiService.isSavedImei1Unrecoverable()) {
          // Stored IMEI is not a valid IMEI and the server doesn't know it:
          // go straight to the re-enter screen (once per session).
          _autoReenterShown = true;
          await _openReenterImei();
          return;
        }
        if (mounted) {
          setState(() {
            isLoadingDeviceInfo = false;
            _lookupIssue = issue;
          });
        }
        _scheduleDeviceInfoRetry();
        print('RunningDPC: Device info not available yet — scheduled background retry');
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          isLoadingDeviceInfo = false;
          _lookupIssue = ImeiLookupIssue.unreachable;
        });
      }
      _scheduleDeviceInfoRetry();
      print('RunningDPC: Device info fetch error: $e');
    } finally {
      _isFetchingDeviceInfo = false;
    }
  }

  /// Keep retrying the device-info fetch in the background until it succeeds, then
  /// stop. Guarantees the home screen recovers on its own (no app restart needed)
  /// after a transient failure of the first post-enrollment fetch.
  void _scheduleDeviceInfoRetry() {
    if (deviceInfo != null) return;
    if (_deviceInfoRetryTimer?.isActive ?? false) return;
    _deviceInfoRetryTimer =
        Timer.periodic(const Duration(seconds: 30), (timer) {
      if (deviceInfo != null || _showImeiInput || _showPermissionSetup) {
        timer.cancel();
        _deviceInfoRetryTimer = null;
        return;
      }
      _loadDeviceInfo();
    });
  }

  Future<void> _removeAllRestrictions() async {
    try {
      const platform = MethodChannel('com.renew.jss/admin');
      await platform.invokeMethod('removeAllRestrictions');

      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.remove('permissions_setup_completed');
        print('RunningDPC: Cleared permissions_setup_completed flag');
      } catch (e) {
        print('RunningDPC: Error clearing setup completion flag: $e');
      }

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('All restrictions removed successfully'),
          backgroundColor: Colors.green,
        ),
      );
      print('RunningDPC: All restrictions removed successfully');
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error removing restrictions: $e'),
          backgroundColor: Colors.red,
        ),
      );
      print('RunningDPC: Error removing restrictions: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_showImeiInput) {
      return Scaffold(
        backgroundColor: const Color(0xFFF8F9FA),
        body: SafeArea(
          child: Stack(
            children: [
              ImeiInputScreen(
                imei1Controller: _imei1Controller,
                imei2Controller: _imei2Controller,
                onSave: _saveImei,
              ),
              if (_reenterMode)
                Positioned(
                  top: 8,
                  right: 8,
                  child: TextButton(
                    onPressed: _cancelReenterImei,
                    style: TextButton.styleFrom(
                      backgroundColor: Colors.black54,
                      foregroundColor: Colors.white,
                    ),
                    child: const Text('Cancel'),
                  ),
                ),
            ],
          ),
        ),
      );
    }

    if (_showPermissionSetup) {
      return PermissionSetupScreen(
        onAllPermissionsGranted: _onAllPermissionsGranted,
      );
    }

    return MainScreen(
      deviceInfo: deviceInfo,
      onRemoveRestrictions: _removeAllRestrictions,
      lookupIssue: _lookupIssue,
      onReenterImei: _openReenterImei,
      onSyncRetry: _syncAndRetryLookup,
    );
  }

  @override
  void dispose() {
    _deviceInfoRetryTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);

    // CRITICAL FIX: When app returns from background, check permissions again
    // This is necessary because Device Admin apps keep the process alive
    // So initState() doesn't run again on app resume - this lifecycle callback does
    if (state == AppLifecycleState.resumed) {
      print('RunningDPC: App resumed from background - re-checking permissions');
      // Opt #10: Use cached bool — no async SharedPreferences read on every resume.
      if (!_setupCompleted) {
        _checkImeiSetup();
      } else if (deviceInfo == null &&
          !_showImeiInput &&
          !_showPermissionSetup) {
        // Setup is done but device info never loaded (stuck-on-loading case).
        // Re-fetch on resume so reopening the app self-heals it.
        print('RunningDPC: Resumed with no device info — re-fetching');
        _loadDeviceInfo();
      } else {
        print('RunningDPC: Setup already completed — skipping full re-check on resume');
      }
    }
  }
}
