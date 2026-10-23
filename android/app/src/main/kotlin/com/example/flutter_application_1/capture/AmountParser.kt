package com.example.flutter_application_1.capture

/** Strict amount parsing for one declared number format. Anything unusual returns null. */
object AmountParser {
    /** Largest accepted whole amount, in line with the server-side check on transactions. */
    const val MAX_MAJOR = 9_999_999_999_999L

    // Grouped (3-digit groups) or plain digits, optional 1-2 decimals. Leading zeros are not allowed.
    private val ID = Regex("""^(?:0|[1-9]\d{0,2}(?:\.\d{3})+|[1-9]\d*)(?:,\d{1,2})?$""")
    private val EN = Regex("""^(?:0|[1-9]\d{0,2}(?:,\d{3})+|[1-9]\d*)(?:\.\d{1,2})?$""")

    /** Returns the amount in 1/100 units, or null when [raw] is not a clean, positive amount. */
    fun parseMinor(raw: String, format: NumberFormat): Long? {
        val s = raw.trim()
        val (re, thousands, decimal) = when (format) {
            NumberFormat.ID -> Triple(ID, ".", ",")
            NumberFormat.EN -> Triple(EN, ",", ".")
        }
        if (!re.matches(s)) return null
        val parts = s.split(decimal)
        val major = parts[0].replace(thousands, "").toLongOrNull() ?: return null
        if (major > MAX_MAJOR) return null
        val fraction = if (parts.size > 1) parts[1].padEnd(2, '0').toInt() else 0
        val minor = major * 100 + fraction
        return if (minor > 0) minor else null
    }
}
