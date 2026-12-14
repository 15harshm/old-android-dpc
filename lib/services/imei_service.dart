import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../utils/imei_utils.dart';

class ImeiService {
  static const platform = MethodChannel('com.renew.jss/admin');

  static Future<Map<String, String?>?> getDeviceImeis() async {
    try {
      final imeis = await platform.invokeMethod('getImei');
      print('RunningDPC: 📱 Raw device IMEIs from native: $imeis');

      final imeiMap = Map<String, String?>.from(imeis);
      print('RunningDPC: 📱 Processed IMEI map: $imeiMap');

      return imeiMap;
    } catch (e) {
      print('RunningDPC: Error getting device IMEIs: $e');
      // Return empty map on error to trigger IMEI input
      return {};
    }
  }

  static Future<bool> isImeiSaved() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedImei1 = prefs.getString('user_imei1');
      final savedImei2 = prefs.getString('user_imei2');
      return savedImei1 != null && savedImei2 != null;
    } catch (e) {
      print('Error checking if IMEI is saved: $e');
      return false;
    }
  }

  /// Saves both IMEIs. Callers must pass values that already passed
  /// [normalizeImei]; they are normalized again here so a dirty value can never
  /// be stored (Bug 6).
  static Future<void> saveUserImei(String imei1, String imei2) async {
    final clean1 = normalizeImei(imei1);
    final clean2 = normalizeImei(imei2);
    if (clean1 == null || clean2 == null) {
      throw Exception('Invalid IMEI');
    }
    try {
      await platform.invokeMethod('saveUserImei', {
        'imei1': clean1,
        'imei2': clean2,
      });

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('user_imei1', clean1);
      await prefs.setString('user_imei2', clean2);

      print('RunningDPC: ✅ IMEI saved successfully: $clean1, $clean2');
    } catch (e) {
      print('RunningDPC: Error saving IMEI: $e');
      throw Exception('Failed to save IMEI: $e');
    }
  }

  /// Saved IMEIs, cleaned through the single normalizer ([cleanOrRaw]).
  static Future<Map<String, String>?> getSavedImei() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedImei1 = prefs.getString('user_imei1');
      final savedImei2 = prefs.getString('user_imei2');

      if (savedImei1 != null && savedImei2 != null) {
        return {
          'imei1': cleanOrRaw(savedImei1) ?? savedImei1,
          'imei2': cleanOrRaw(savedImei2) ?? savedImei2,
        };
      }
      return null;
    } catch (e) {
      print('Error getting saved IMEI: $e');
      return null;
    }
  }

  /// True when an IMEI 1 is stored but cannot be turned into a valid 15-digit,
  /// Luhn-correct IMEI (e.g. "351441686597" or a typo) — the user must re-enter it.
  static Future<bool> isSavedImei1Unrecoverable() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('user_imei1');
      if (raw == null) return false;
      return normalizeImei(raw) == null;
    } catch (_) {
      return false;
    }
  }

  static Future<void> clearSavedImei() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('user_imei1');
      await prefs.remove('user_imei2');
      print('RunningDPC: 🗑️ IMEI cleared from storage');
    } catch (e) {
      print('RunningDPC: Error clearing saved IMEI: $e');
    }
  }
}
