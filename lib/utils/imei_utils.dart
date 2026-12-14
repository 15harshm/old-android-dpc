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
