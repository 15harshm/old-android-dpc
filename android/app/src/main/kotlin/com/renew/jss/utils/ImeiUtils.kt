package com.renew.jss.utils

/**
 * Single source of truth (native side) for cleaning an IMEI before it is stored, sent
 * or shown. Mirrors lib/utils/imei_utils.dart EXACTLY — keep the two in sync.
 *
 *  * Labeled text "IMEI1:… IMEI2:…" (any case, optional spaces/newlines, "IMEI 1")
 *    → digits after the IMEI1 label = IMEI 1, after the IMEI2 label = IMEI 2.
 *  * Otherwise every non-digit is stripped.
 *  * Valid only if exactly 15 digits AND the Luhn check passes; else null.
 */
object ImeiUtils {

    // "IMEI", optional slot 1/2 (not the start of a longer digit run), separators.
    private val LABEL = Regex("""imei(?:\s*([12])(?!\d))?\s*[:=#\-.]*""", RegexOption.IGNORE_CASE)
    private val FIRST_DIGIT_RUN = Regex("""\d[\d \t\-]*""")
    private val NON_DIGIT = Regex("""\D""")

    /** Clean 15-digit IMEI 1 contained in [raw], or null when there is no valid IMEI. */
    @JvmStatic
    fun normalize(raw: String?): String? {
        if (raw == null) return null
        val labeled = labeledSegments(raw)
        if (labeled != null) return validOrNull(labeled[1]) ?: validOrNull(labeled[2])
        return validOrNull(raw.replace(NON_DIGIT, ""))
    }

    /** (IMEI1, IMEI2) from text that may carry both labels; unlabeled → (normalize(raw), null). */
    @JvmStatic
    fun parsePair(raw: String?): Pair<String?, String?> {
        if (raw == null) return Pair(null, null)
        val labeled = labeledSegments(raw) ?: return Pair(normalize(raw), null)
        return Pair(validOrNull(labeled[1]), validOrNull(labeled[2]))
    }

    /**
     * Value to put into the EXISTING network calls / PIN check: the clean IMEI when the
     * stored text is recoverable, otherwise the stored text unchanged. The unchanged
     * fallback is deliberate: an unrecoverable value (e.g. a Luhn typo) only matches the
     * server if the server holds the same value, so dropping it could only break a device
     * that works today. Such devices are sent to the re-enter-IMEI screen instead.
     */
    @JvmStatic
    fun cleanOrRaw(raw: String?): String? = normalize(raw) ?: raw?.takeIf { it.isNotBlank() }

    @JvmStatic
    fun isValid(digits: String?): Boolean {
        if (digits == null || digits.length != 15 || !digits.all { it in '0'..'9' }) return false
        var sum = 0
        for (i in 0 until 15) {
            var d = digits[14 - i] - '0'
            if (i % 2 == 1) {
                d *= 2
                if (d > 9) d -= 9
            }
            sum += d
        }
        return sum % 10 == 0
    }

    private fun validOrNull(digits: String?): String? = if (isValid(digits)) digits else null

    private fun labeledSegments(raw: String): Map<Int, String>? {
        val matches = LABEL.findAll(raw).toList()
        if (matches.isEmpty()) return null
        val result = LinkedHashMap<Int, String>()
        for ((i, m) in matches.withIndex()) {
            val end = if (i + 1 < matches.size) matches[i + 1].range.first else raw.length
            val segment = raw.substring(m.range.last + 1, end)
            val digits = FIRST_DIGIT_RUN.find(segment)?.value?.replace(NON_DIGIT, "") ?: ""
            val slot = m.groupValues[1].toIntOrNull() ?: if (result.containsKey(1)) 2 else 1
            if (!result.containsKey(slot)) result[slot] = digits
        }
        return result
    }
}
