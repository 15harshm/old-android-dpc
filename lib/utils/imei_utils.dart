/// Single source of truth for cleaning an IMEI before it is stored, sent or shown.
///
/// Every IMEI that enters the app (manual entry, paste, native device read,
/// previously stored value) must go through [normalizeImei] / [parseImeiPair].
/// The Kotlin side mirrors this exactly in `com.renew.jss.utils.ImeiUtils`, so
/// keep the two in sync.
///
/// Rules:
///  * Labeled text such as "IMEI1:… IMEI2:…" (any case, optional spaces/newlines,
///    "IMEI 1", "imei 1 :") → the digits after the IMEI1 label are IMEI 1 and the
///    digits after the IMEI2 label are IMEI 2.
///  * Otherwise every non-digit is stripped.
///  * The result is valid only if it is exactly 15 digits AND passes the Luhn
///    check; anything else returns null.
library;

/// A pair of cleaned IMEIs; either may be null when absent/invalid.
class ImeiPair {
  final String? imei1;
  final String? imei2;
  const ImeiPair(this.imei1, this.imei2);

  @override
  String toString() => 'ImeiPair($imei1, $imei2)';
}

// "IMEI", optionally followed by a slot number 1/2 (not part of a longer digit
// run, so "IMEI 865…" is NOT read as slot 8), then any separators.
final RegExp _label =
    RegExp(r'imei(?:\s*([12])(?!\d))?\s*[:=#\-.]*', caseSensitive: false);
final RegExp _firstDigitRun = RegExp(r'\d[\d \t\-]*');
final RegExp _nonDigit = RegExp(r'\D');

/// Returns the clean 15-digit IMEI 1 contained in [raw], or null if [raw] does
/// not contain a valid IMEI. For unlabeled input this is simply the digits.
String? normalizeImei(String? raw) {
  if (raw == null) return null;
  final labeled = _labeledSegments(raw);
  if (labeled != null) {
    // Prefer the IMEI1 segment; a single (e.g. "IMEI2:…" only) label still counts.
    return _validOrNull(labeled[1]) ?? _validOrNull(labeled[2]);
  }
  return _validOrNull(raw.replaceAll(_nonDigit, ''));
}

/// Parses text that may carry both IMEIs ("IMEI1:… IMEI2:…").
/// Unlabeled input yields `ImeiPair(normalizeImei(raw), null)`.
ImeiPair parseImeiPair(String? raw) {
  if (raw == null) return const ImeiPair(null, null);
  final labeled = _labeledSegments(raw);
  if (labeled == null) return ImeiPair(normalizeImei(raw), null);
  return ImeiPair(_validOrNull(labeled[1]), _validOrNull(labeled[2]));
}

/// Digits a text field should hold for [slot] (1 or 2) after a paste/typing,
/// WITHOUT validating: label-aware, non-digits removed, capped at 15 chars.
/// Used by the input formatter so a pasted "IMEI1:865…" becomes "865…" instead of
/// "1865…" (which a plain digits-only filter would produce).
String extractImeiDigits(String raw, {int slot = 1}) {
  final labeled = _labeledSegments(raw);
  String digits;
  if (labeled != null) {
    digits = labeled[slot] ?? labeled[slot == 1 ? 2 : 1] ?? '';
  } else {
    digits = raw.replaceAll(_nonDigit, '');
  }
  return digits.length > 15 ? digits.substring(0, 15) : digits;
}

/// Value for EXISTING network calls / display: the clean IMEI when [raw] is
/// recoverable, otherwise [raw] unchanged (null when blank). Mirrors Kotlin
/// `ImeiUtils.cleanOrRaw`. An unrecoverable value (e.g. a Luhn typo) only matches
/// the server if the server holds the same value, so dropping it could only break
/// a device that works today; such devices get the re-enter screen instead.
String? cleanOrRaw(String? raw) {
  final clean = normalizeImei(raw);
  if (clean != null) return clean;
  if (raw == null || raw.trim().isEmpty) return null;
  return raw;
}

/// True when [digits] is exactly 15 digits with a correct Luhn check digit.
bool isValidImei(String? digits) {
  if (digits == null || digits.length != 15) return false;
  if (digits.contains(_nonDigit)) return false;
  var sum = 0;
  for (var i = 0; i < 15; i++) {
    var d = digits.codeUnitAt(14 - i) - 48;
    if (i.isOdd) {
      d *= 2;
      if (d > 9) d -= 9;
    }
    sum += d;
  }
  return sum % 10 == 0;
}

String? _validOrNull(String? digits) => isValidImei(digits) ? digits : null;

/// If [raw] contains at least one "IMEI" label, returns slot → digit string
/// (the first digit run after each label, separators removed). Unnumbered labels
/// take the next free slot in order of appearance. Returns null when unlabeled.
Map<int, String>? _labeledSegments(String raw) {
  final matches = _label.allMatches(raw).toList();
  if (matches.isEmpty) return null;
  final result = <int, String>{};
  for (var i = 0; i < matches.length; i++) {
    final m = matches[i];
    final end = i + 1 < matches.length ? matches[i + 1].start : raw.length;
    final segment = raw.substring(m.end, end);
    final run = _firstDigitRun.firstMatch(segment);
    final digits = run == null ? '' : run.group(0)!.replaceAll(_nonDigit, '');
    var slot = int.tryParse(m.group(1) ?? '');
    slot ??= result.containsKey(1) ? 2 : 1;
    result.putIfAbsent(slot, () => digits);
  }
  return result;
}

// ── Free-text IMEI finder (screenshot OCR / clipboard auto-fill) ────────────
// Dart-only UI helper: it only proposes values for the input fields. Whatever
// it finds still goes through normalizeImei + the "Confirm IMEI" step on Save.

// Digits with at most one space/tab/dash between them (OCR and Settings often
// group an IMEI as "35 693803 564380 9"). Newlines and other text end a run.
final RegExp _looseDigitRun = RegExp(r'\d(?:[ \t\-]?\d)*');
final RegExp _runSeparator = RegExp(r'[ \t\-]');
final RegExp _imeiWord = RegExp(r'imei', caseSensitive: false);
// "IMEI1", "IMEI 2:", "IMEI (SIM 2)", "IMEI slot 1" — the slot digit is not part
// of a longer number.
final RegExp _slotLabel = RegExp(
    r'imei[^0-9a-z]{0,3}(?:(?:sim|slot|card)[^0-9a-z]{0,3})?([12])(?![0-9])',
    caseSensitive: false);

/// Every valid IMEI (15 digits + Luhn) found in [text], distinct, ordered so
/// that index 0 is IMEI 1 and index 1 is IMEI 2.
///
/// Numbers that are not IMEIs (16-digit IMEI SV, serial, EID, MEID, dates) are
/// dropped by the length/Luhn check. A number is assigned to a slot by its label
/// only when exactly one "IMEI…" label sits between it and the previous number;
/// otherwise (no label, or OCR put all labels before all numbers) screen order
/// decides, which on every *#06# / Settings screen is IMEI 1 first.
List<String> findImeisInText(String? text) {
  if (text == null || text.isEmpty) return const [];

  final candidates = <({String imei, int? slot})>[];
  var prevEnd = 0;
  for (final m in _looseDigitRun.allMatches(text)) {
    final found = _imeisInRun(m.group(0)!);
    if (found.isEmpty) continue;

    int? slot;
    final between = text.substring(prevEnd, m.start);
    if (_imeiWord.allMatches(between).length == 1) {
      final label = _slotLabel.allMatches(between).toList();
      if (label.length == 1) slot = int.parse(label.single.group(1)!);
    }
    for (var i = 0; i < found.length; i++) {
      // Only the first IMEI of a run can own the label in front of it.
      candidates.add((imei: found[i], slot: i == 0 ? slot : null));
    }
    prevEnd = m.end;
  }

  final bySlot = <int, String>{};
  final unlabeled = <String>[];
  final seen = <String>{};
  for (final c in candidates) {
    if (!seen.add(c.imei)) continue;
    if (c.slot != null && !bySlot.containsKey(c.slot)) {
      bySlot[c.slot!] = c.imei;
    } else {
      unlabeled.add(c.imei);
    }
  }
  final result = <String>[];
  for (final slot in [1, 2]) {
    final v = bySlot[slot] ?? (unlabeled.isNotEmpty ? unlabeled.removeAt(0) : null);
    if (v != null) result.add(v);
  }
  result.addAll(unlabeled);
  return result;
}

/// Valid IMEIs inside one loose digit run. Groups (split at the separators) are
/// joined left to right until exactly 15 digits pass Luhn; a single unbroken
/// group of 30 digits (two IMEIs with no gap) is split in 15s.
List<String> _imeisInRun(String run) {
  final groups = run.split(_runSeparator);
  final out = <String>[];
  var i = 0;
  while (i < groups.length) {
    var acc = '';
    var j = i;
    var matched = false;
    while (j < groups.length && acc.length < 15) {
      acc += groups[j];
      j++;
      if (acc.length == 15 && isValidImei(acc)) {
        out.add(acc);
        i = j;
        matched = true;
        break;
      }
    }
    if (matched) continue;
    final g = groups[i];
    if (g.length > 15 && g.length % 15 == 0) {
      for (var k = 0; k < g.length; k += 15) {
        final chunk = g.substring(k, k + 15);
        if (isValidImei(chunk)) out.add(chunk);
      }
    }
    i++;
  }
  return out;
}
