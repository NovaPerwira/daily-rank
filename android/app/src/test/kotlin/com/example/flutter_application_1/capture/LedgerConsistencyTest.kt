package com.example.flutter_application_1.capture

import com.example.flutter_application_1.capture.TestData.POCKET
import com.example.flutter_application_1.capture.TestData.input
import com.example.flutter_application_1.capture.TestData.parsed
import java.util.Random
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * Random but seeded activity (records, refunds, corrections, deletions) checked after every step
 * against plain arithmetic kept separately from the SQL.
 */
class LedgerConsistencyTest : LedgerTestBase() {
    private class M(val id: String, val debit: Boolean, val payment: Boolean, var amount: Long, var active: Boolean, val related: String?)

    private val day = "2000-01-01" to "2100-01-01"

    @Test fun balancesAndSummariesMatchIndependentArithmeticThroughout() {
        val rnd = Random(20240601)
        val model = mutableListOf<M>()
        var n = 0

        fun check(step: Int) {
            val active = model.filter { it.active }
            val expectedBalance = active.sumOf { if (it.debit) -it.amount else it.amount }
            assertEquals("balance after step $step", expectedBalance, repo.pocketBalanceMinor(POCKET))
            val expectedExpense = active.sumOf { if (it.payment && it.debit) it.amount else if (!it.payment && !it.debit) -it.amount else 0L }
            val expectedIncome = active.sumOf { if (it.payment && !it.debit) it.amount else if (!it.payment && it.debit) -it.amount else 0L }
            assertEquals("expense after step $step", expectedExpense, repo.netExpenseMinor(day.first, day.second))
            assertEquals("income after step $step", expectedIncome, repo.netIncomeMinor(day.first, day.second))
            assertEquals("balance = income - expense", expectedIncome - expectedExpense, repo.pocketBalanceMinor(POCKET))
            // No payment ever has more refunded than it was.
            val stored = repo.transactions()
            for (p in stored.filter { it.kind == TxKind.PAYMENT }) {
                val refunded = stored.filter { it.relatedTxId == p.id }.sumOf { it.amountMinor }
                assertTrue("over-refunded after step $step", refunded <= p.amountMinor)
            }
            assertEquals(active.size, stored.size)
        }

        repeat(300) { step ->
            val active = model.filter { it.active }
            when (rnd.nextInt(5)) {
                0, 1 -> { // a new captured transaction
                    n++
                    val debit = rnd.nextInt(4) != 0
                    val amount = (rnd.nextInt(900) + 1) * 1_000_00L
                    val r = commit(input(key = "n$n", parsed = parsed(direction = if (debit) Direction.DEBIT else Direction.CREDIT, amount = amount, reference = "R%05d".format(n))))
                    if (r is CommitResult.Recorded) model += M(r.txId, debit, true, amount, true, null)
                }
                2 -> { // a refund of a random debit, resolved through the review queue
                    val target = active.filter { it.payment && it.debit }.randomOrNull(rnd) ?: return@repeat
                    n++
                    val amount = (rnd.nextInt(1000) + 1) * 100_00L
                    val item = commit(input(key = "f$n", parsed = parsed(direction = Direction.CREDIT, kind = TxKind.REFUND, amount = amount, reference = "F%05d".format(n)))) as CommitResult.Queued
                    val r = repo.resolveReview(item.reviewId, Resolution.Accept(POCKET, target.id))
                    if (r is ResolveResult.Resolved) model += M(r.txId, false, false, amount, true, target.id)
                }
                3 -> { // a correction
                    val t = active.randomOrNull(rnd) ?: return@repeat
                    val current = repo.transaction(t.id)!!
                    val amount = (rnd.nextInt(900) + 1) * 1_000_00L
                    if (repo.correct(t.id, current.revision, TxChanges(amountMinor = amount)) is EditResult.Done) t.amount = amount
                }
                else -> { // a deletion
                    val t = active.randomOrNull(rnd) ?: return@repeat
                    val current = repo.transaction(t.id)!!
                    if (repo.delete(t.id, current.revision) is EditResult.Done) t.active = false
                }
            }
            check(step)
        }
        assertTrue("the run should have exercised several record types", model.size > 20 && model.any { !it.payment } && model.any { !it.active })
    }

    private fun <T> List<T>.randomOrNull(r: Random): T? = if (isEmpty()) null else this[r.nextInt(size)]
}
