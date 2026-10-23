package com.example.flutter_application_1.capture

sealed interface Interpretation {
    /** Exactly one known format matched and every required field is valid. */
    class Matched(val tx: ParsedTx) : Interpretation

    /** A known format matched but the result cannot be trusted. */
    class Ambiguous(val reason: ReviewReason) : Interpretation

    /** No known format of this app matched. */
    data object NoMatch : Interpretation

    class Rejected(val reason: IgnoreReason) : Interpretation
}

/**
 * Reads a notification with the app's own templates. It never searches the text for "any number":
 * the amount is whatever the matching template says it is, and a text matching no template is
 * [Interpretation.NoMatch].
 */
class NotificationInterpreter {
    companion object {
        /** Title plus body above this size is rejected, not truncated and parsed. */
        const val MAX_TEXT_CHARS = 2000
        private const val MAX_MERCHANT_CHARS = 60
        private val WHITESPACE = Regex("""\s+""")
        private val SPACE_LIKE = Regex("[\u00A0\u202F\u2007]")
        private val CONTROL = Regex("""[\p{Cntrl}&&[^\s]]""")
        private val REFERENCE = Regex("""^[A-Za-z0-9\-]{4,40}$""")
        private val CURRENCY_CODE = Regex("""^[A-Z]{3}$""")
        private val CURRENCY_ALIASES = setOf("RP", "RP.")

        fun body(n: RawNotification): String? = n.bigText?.takeIf { it.isNotBlank() } ?: n.text

        fun normalize(s: String): String =
            s.replace(SPACE_LIKE, " ").replace(CONTROL, "").replace(WHITESPACE, " ").trim()
    }

    fun combinedText(n: RawNotification): String =
        normalize(listOfNotNull(n.title, body(n)).joinToString(" "))

    fun interpret(n: RawNotification, profile: SourceProfile): Interpretation {
        val rawLength = (n.title?.length ?: 0) + (body(n)?.length ?: 0)
        if (rawLength > MAX_TEXT_CHARS) return Interpretation.Rejected(IgnoreReason.OVERSIZED)
        val text = combinedText(n)
        if (text.isEmpty()) return Interpretation.Rejected(IgnoreReason.EMPTY)

        val hits = mutableListOf<Pair<Template, MatchResult>>()
        for (template in profile.templates) {
            val matches = template.pattern.findAll(text).toList()
            if (matches.isEmpty()) continue
            if (matches.map { group(it, "amount") }.distinct().size > 1) {
                return Interpretation.Ambiguous(ReviewReason.AMBIGUOUS_AMOUNT)
            }
            hits += template to matches.first()
        }
        if (hits.isEmpty()) return Interpretation.NoMatch
        if (hits.size > 1) return Interpretation.Ambiguous(ReviewReason.AMBIGUOUS_TEMPLATE)

        val (template, match) = hits.single()
        val amount = group(match, "amount")?.let { AmountParser.parseMinor(it, template.numberFormat) }
            ?: return Interpretation.Ambiguous(ReviewReason.INVALID_AMOUNT)
        val currency = currencyOf(group(match, "currency")) ?: template.currency
            ?: return Interpretation.Ambiguous(ReviewReason.MISSING_CURRENCY)

        return Interpretation.Matched(
            ParsedTx(
                templateId = template.id,
                direction = template.direction,
                status = template.status,
                kind = template.kind,
                amountMinor = amount,
                currency = currency,
                merchant = group(match, "merchant")?.let(::cleanMerchant),
                reference = group(match, "reference")?.takeIf { REFERENCE.matches(it) },
            ),
        )
    }

    private fun group(m: MatchResult, name: String): String? = try {
        m.groups[name]?.value
    } catch (_: IllegalArgumentException) {
        null // this template has no such group
    }

    private fun currencyOf(raw: String?): String? {
        val c = raw?.trim()?.uppercase() ?: return null
        return when {
            c in CURRENCY_ALIASES -> "IDR"
            CURRENCY_CODE.matches(c) -> c
            else -> null
        }
    }

    private fun cleanMerchant(raw: String): String? {
        val s = normalize(raw)
        if (s.isEmpty()) return null
        return if (s.length > MAX_MERCHANT_CHARS) s.take(MAX_MERCHANT_CHARS) else s
    }
}
