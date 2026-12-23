package com.example.flutter_application_1.capture

/**
 * DEBUG BUILDS ONLY. One synthetic source so the whole capture path (notification -> ledger -> app balance) can be
 * exercised on an emulator with `adb shell cmd notification post`. It is `com.android.shell`, the package the adb
 * command posts as, which is no financial app. Release and profile builds list only the verified real apps in [KnownSources].
 *
 *   adb shell cmd notification post -S bigtext -t Dompet tag "Uang masuk Rp 15.000 dari Budi Santoso"
 *   adb shell cmd notification post -S bigtext -t Dompet tag "Pembayaran Rp 25.000 ke Kopi Kenangan berhasil"
 */
object BuildSources {
    val profiles: List<SourceProfile> = KnownSources.all + listOf(
        SourceProfile(
            packageName = "com.android.shell",
            category = SourceCategory.WALLET,
            label = "Dompet uji (adb)",
            templates = listOf(
                Template(
                    id = "debug-money-in",
                    pattern = Regex("""Uang masuk Rp\s?(?<amount>\d[\d.]*) dari (?<merchant>.+)$"""),
                    direction = Direction.CREDIT,
                    status = TxStatus.COMPLETED,
                    numberFormat = NumberFormat.ID,
                    currency = "IDR",
                ),
                Template(
                    id = "debug-payment",
                    pattern = Regex("""Pembayaran Rp\s?(?<amount>\d[\d.]*) ke (?<merchant>.+?) berhasil"""),
                    direction = Direction.DEBIT,
                    status = TxStatus.COMPLETED,
                    numberFormat = NumberFormat.ID,
                    currency = "IDR",
                ),
            ),
        ),
    )
}
