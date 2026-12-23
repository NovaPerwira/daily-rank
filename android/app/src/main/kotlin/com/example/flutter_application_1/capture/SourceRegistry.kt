package com.example.flutter_application_1.capture

/**
 * One known notification format of one app. The template, not general number-spotting, decides which
 * part of a notification is the transaction amount.
 *
 * Group names: `amount` (required); `currency`, `merchant`, `reference` (optional). Other numbers in
 * the text, such as balances, are simply not captured.
 */
class Template(
    val id: String,
    val pattern: Regex,
    val direction: Direction,
    val status: TxStatus,
    val kind: TxKind = TxKind.PAYMENT,
    val numberFormat: NumberFormat,
    /** Used when the pattern has no `currency` group. */
    val currency: String? = null,
)

/**
 * An explicitly verified app: its package ID and the notification formats checked against real,
 * consented and sanitized samples. A profile must never be created from a guessed package name.
 */
class SourceProfile(
    val packageName: String,
    val category: SourceCategory,
    val templates: List<Template>,
    /** The app's name as the user knows it, shown when they choose which apps may be read. */
    val label: String = packageName,
)

interface SourceRegistry {
    fun lookup(packageName: String): SourceProfile?

    /** Every profile, in registration order. */
    fun profiles(): List<SourceProfile>

    companion object {
        fun of(profiles: List<SourceProfile>): SourceRegistry {
            val byPackage = profiles.associateBy { it.packageName }
            require(byPackage.size == profiles.size) { "duplicate package in registry" }
            return object : SourceRegistry {
                override fun lookup(packageName: String): SourceProfile? = byPackage[packageName]
                override fun profiles(): List<SourceProfile> = profiles.toList()
            }
        }
    }
}

/**
 * The registry the app uses. [BuildSources] is defined per build variant: the verified real apps in [KnownSources]
 * everywhere, plus one synthetic emulator source in debug builds. Add a real profile only together with sanitized
 * fixtures and tests for it. Synthetic test sources live in the test source set.
 */
object VerifiedSources {
    val registry: SourceRegistry = SourceRegistry.of(BuildSources.profiles)
}
