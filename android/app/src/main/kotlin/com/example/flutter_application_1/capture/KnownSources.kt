package com.example.flutter_application_1.capture

/**
 * Real apps whose package ID and notification wording were checked against a notification seen on a real device
 * (sanitized fixtures in KnownSourcesTest). Only formats actually observed are listed: a direction or wording that
 * has not been seen yet is not guessed, so such a notification stays unmatched (or goes to review if it mentions Rp).
 */
object KnownSources {
    /**
     * Bank Jago. Observed (title "Jago"):
     *   "<SENDER> has sent Rp10.000 to you. Need help? Contact Tanya Jago at 1500 746."
     * Outgoing payments have not been observed yet.
     */
    val jago = SourceProfile(
        packageName = "com.jago.digitalBanking",
        category = SourceCategory.BANK,
        label = "Bank Jago",
        templates = listOf(
            Template(
                id = "jago-received",
                pattern = Regex("""^Jago (?<merchant>.+?) has sent Rp\s?(?<amount>\d[\d.]*(?:,\d{1,2})?) to you\."""),
                direction = Direction.CREDIT,
                status = TxStatus.COMPLETED,
                numberFormat = NumberFormat.ID,
                currency = "IDR",
            ),
        ),
    )

    val all: List<SourceProfile> = listOf(jago)
}
