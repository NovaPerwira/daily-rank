package com.example.flutter_application_1.capture

/**
 * SYNTHETIC TEST DATA ONLY.
 *
 * The package IDs below are deliberately fake (`synthetic.test.*`) and the notification wording is
 * invented to exercise the parser. None of it is a real app or a real bank format, and it must not be
 * copied into [VerifiedSources]. Real sources are added only with their verified package ID and
 * sanitized, consented samples.
 */
object SyntheticSources {
    const val BANK = "synthetic.test.bank"
    const val WALLET = "synthetic.test.wallet"
    const val COMMERCE = "synthetic.test.commerce"
    const val UNLISTED = "synthetic.test.unlisted"

    /** Every synthetic package, for settings in which the user picked all apps. */
    val ALL = setOf(BANK, WALLET, COMMERCE, UNLISTED)

    private fun t(
        id: String,
        pattern: String,
        direction: Direction,
        status: TxStatus = TxStatus.COMPLETED,
        kind: TxKind = TxKind.PAYMENT,
        format: NumberFormat = NumberFormat.ID,
        currency: String? = "IDR",
    ) = Template(id, Regex(pattern), direction, status, kind, format, currency)

    // Indonesian-style numbers (1.250.000,50). Balance ("Saldo") is deliberately not captured.
    val bank = SourceProfile(
        BANK,
        SourceCategory.BANK,
        listOf(
            t("bank-debit", """Transfer keluar Rp(?<amount>[\d.,]+) ke (?<merchant>[A-Za-z ]+?)\. Ref (?<reference>[A-Z0-9\-]+)\. Saldo Rp[\d.,]+""", Direction.DEBIT),
            t("bank-credit", """Dana masuk Rp(?<amount>[\d.,]+) dari (?<merchant>[A-Za-z ]+?)\. Ref (?<reference>[A-Z0-9\-]+)\. Saldo Rp[\d.,]+""", Direction.CREDIT),
            t("bank-refund", """Pengembalian dana Rp(?<amount>[\d.,]+) dari (?<merchant>[A-Za-z ]+?)\. Ref (?<reference>[A-Z0-9\-]+)""", Direction.CREDIT, kind = TxKind.REFUND),
            t("bank-reversal", """Pembatalan transaksi Rp(?<amount>[\d.,]+) dikembalikan\. Ref (?<reference>[A-Z0-9\-]+)""", Direction.CREDIT, kind = TxKind.REVERSAL),
            t("bank-pending", """Transaksi Rp(?<amount>[\d.,]+) sedang diproses\. Ref (?<reference>[A-Z0-9\-]+)""", Direction.DEBIT, TxStatus.PENDING),
            t("bank-failed", """Transaksi Rp(?<amount>[\d.,]+) gagal\. Ref (?<reference>[A-Z0-9\-]+)""", Direction.DEBIT, TxStatus.FAILED),
            t("bank-cancelled", """Transaksi Rp(?<amount>[\d.,]+) dibatalkan\. Ref (?<reference>[A-Z0-9\-]+)""", Direction.DEBIT, TxStatus.CANCELLED),
            t("bank-no-ref", """Debit kartu Rp(?<amount>[\d.,]+) di (?<merchant>[A-Za-z ]+?)\.$""", Direction.DEBIT),
            t("bank-anonymous", """Debit otomatis Rp(?<amount>[\d.,]+)\.$""", Direction.DEBIT),
        ),
    )

    // English-style numbers (1,250,000.50) and a currency captured from the text.
    val wallet = SourceProfile(
        WALLET,
        SourceCategory.WALLET,
        listOf(
            t("wallet-paid", """You paid (?<currency>[A-Z]{2,3}) (?<amount>[\d.,]+) to (?<merchant>[A-Za-z ]+?) \(ref (?<reference>[A-Z0-9\-]+)\)""", Direction.DEBIT, format = NumberFormat.EN, currency = null),
            t("wallet-received", """You received (?<currency>[A-Z]{2,3}) (?<amount>[\d.,]+) from (?<merchant>[A-Za-z ]+?) \(ref (?<reference>[A-Z0-9\-]+)\)""", Direction.CREDIT, format = NumberFormat.EN, currency = null),
        ),
    )

    // Two templates that can both match one text, to exercise "ambiguous format".
    val commerce = SourceProfile(
        COMMERCE,
        SourceCategory.COMMERCE,
        listOf(
            t("shop-paid", """Pembayaran berhasil Rp(?<amount>[\d.,]+) untuk (?<merchant>[A-Za-z ]+?)\. No (?<reference>[A-Z0-9\-]+)""", Direction.DEBIT),
            t("shop-paid-loose", """Pembayaran berhasil Rp(?<amount>[\d.,]+)""", Direction.DEBIT),
            t("shop-two-amounts", """Voucher Rp(?<amount>[\d.,]+)""", Direction.DEBIT),
        ),
    )

    val registry: SourceRegistry = SourceRegistry.of(listOf(bank, wallet, commerce))

    const val BANK_DEBIT = "Transfer keluar Rp1.250.000,50 ke Toko Contoh. Ref ABC-123456. Saldo Rp9.999.999,00"
    const val BANK_CREDIT = "Dana masuk Rp500.000 dari Budi Contoh. Ref XYZ-987654. Saldo Rp3.500.000"
    const val WALLET_PAID = "You paid IDR 1,250,000.50 to Warung Contoh (ref W-100200)"

    fun notification(
        pkg: String = BANK,
        text: String? = BANK_DEBIT,
        title: String? = "Info",
        bigText: String? = null,
        key: String = "key-1",
        time: Long = 1_000_000L,
        ongoing: Boolean = false,
        summary: Boolean = false,
    ) = RawNotification(pkg, key, time, title, text, bigText, ongoing, summary)
}
