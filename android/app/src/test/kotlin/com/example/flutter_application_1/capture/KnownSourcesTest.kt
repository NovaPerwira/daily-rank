package com.example.flutter_application_1.capture

import com.example.flutter_application_1.capture.SyntheticSources.notification
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The real-app templates in [KnownSources]. Fixtures keep the observed wording and number format; the person's name
 * is replaced with an invented one.
 */
class KnownSourcesTest : LedgerTestBase() {
    private val jago = KnownSources.jago.packageName
    private val interpreter = NotificationInterpreter()

    private fun jagoText(sender: String, amount: String) =
        "$sender has sent Rp$amount to you. Need help? Contact Tanya Jago at 1500 746."

    private fun interpret(text: String, title: String? = "Jago") =
        interpreter.interpret(notification(pkg = jago, title = title, text = text, bigText = text), KnownSources.jago)

    @Test fun jagoMoneyInIsReadAsIncomeWithTheSender() {
        val tx = (interpret(jagoText("BUDI CONTOH SANTOSO", "10.000")) as Interpretation.Matched).tx
        assertEquals(Direction.CREDIT, tx.direction)
        assertEquals(1_000_000L, tx.amountMinor)
        assertEquals("IDR", tx.currency)
        assertEquals("BUDI CONTOH SANTOSO", tx.merchant)
    }

    @Test fun jagoLargerAmountsAndDecimalsUseIndonesianGrouping() {
        assertEquals(125_000_000L, (interpret(jagoText("ANI", "1.250.000")) as Interpretation.Matched).tx.amountMinor)
        assertEquals(1_000_050L, (interpret(jagoText("ANI", "10.000,50")) as Interpretation.Matched).tx.amountMinor)
    }

    @Test fun theHotlineNumberIsNeverTakenAsTheAmount() {
        // Only the template's amount counts; "1500 746" is part of the footer.
        assertEquals(500_000L, (interpret(jagoText("ANI", "5.000")) as Interpretation.Matched).tx.amountMinor)
    }

    @Test fun unseenJagoWordingIsNotGuessed() {
        assertEquals(Interpretation.NoMatch, interpret("You sent Rp10.000 to BUDI CONTOH."))
        assertEquals(Interpretation.NoMatch, interpret(jagoText("ANI", "10.000"), title = "Promo"))
    }

    @Test fun aPickedJagoNotificationIsRecordedEndToEnd() {
        val pipeline = CapturePipeline(
            { CaptureSettings(true, SourceCategory.entries.toSet(), CaptureMode.HYBRID, setOf(jago)) },
            SourceRegistry.of(KnownSources.all),
            repo,
            { TxNotificationListener.BOOK_POCKET },
            "com.own.app",
        )
        val text = jagoText("BUDI CONTOH", "10.000")
        val r = (pipeline.process(notification(pkg = jago, title = "Jago", text = text, bigText = text)) as ProcessResult.Committed).result
        assertTrue(r is CommitResult.Recorded)
        assertEquals(1_000_000L, repo.pocketBalanceMinor(TxNotificationListener.BOOK_POCKET))
    }

    @Test fun anUnpickedJagoNotificationIsIgnored() {
        val pipeline = CapturePipeline(
            { CaptureSettings(true, SourceCategory.entries.toSet(), CaptureMode.HYBRID, emptySet()) },
            SourceRegistry.of(KnownSources.all),
            repo,
            { TxNotificationListener.BOOK_POCKET },
            "com.own.app",
        )
        val text = jagoText("BUDI CONTOH", "10.000")
        val r = pipeline.process(notification(pkg = jago, title = "Jago", text = text, bigText = text))
        assertEquals(IgnoreReason.APP_NOT_SELECTED, (r as ProcessResult.Ignored).reason)
    }
}
