package com.example.flutter_application_1.capture

import com.example.flutter_application_1.capture.TestData.POCKET
import com.example.flutter_application_1.capture.TestData.input
import com.example.flutter_application_1.capture.TestData.parsed
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Test

class CaptureRepositoryTest : LedgerTestBase() {
    private fun queued(r: CommitResult) = r as CommitResult.Queued

    // ── Recording and identity ─────────────────────────────────────────────

    @Test fun recordsOneNormalisedTransactionWithMoneyAsIntegerMinorUnits() {
        val id = recorded(amount = 125_000_050)
        val tx = repo.transaction(id)!!
        assertEquals(125_000_050L, tx.amountMinor)
        assertEquals("IDR", tx.currency)
        assertEquals(POCKET, tx.pocketId)
        assertEquals("2023-11-14", tx.occurredOn)
        assertEquals("active", tx.status)
        assertEquals(1L, tx.revision)
        assertEquals(listOf("created"), repo.auditTrail(id).map { it.action })
        assertEquals(1L, repo.eventCount())
    }

    @Test fun duplicateCallbackWritesNothingNew() {
        val first = input()
        val id = (commit(first) as CommitResult.Recorded).txId
        assertEquals(CommitResult.Duplicate(id), commit(first))
        assertEquals(CommitResult.Duplicate(id), commit(first))
        assertEquals(1, repo.transactions().size)
        assertEquals(1L, repo.eventCount())
        assertEquals(1, repo.auditTrail(id).size)
    }

    @Test fun sameBankReferenceFromAnotherNotificationIsTheSameTransaction() {
        val id = recorded(key = "k1")
        clock += 6 * 3_600_000L
        val r = commit(input(key = "k2", time = 1_700_000_000_000L + 6 * 3_600_000L))
        assertEquals(CommitResult.Duplicate(id), r)
        assertEquals(1, repo.transactions().size)
        assertEquals(2L, repo.eventCount()) // two notifications, one transaction
    }

    @Test fun sameReferenceWithDifferentFactsIsNeverMergedOrOverwritten() {
        val id = recorded(key = "k1", amount = 100_000_00)
        val r = queued(commit(input(key = "k2", parsed = parsed(amount = 250_000_00, reference = "REF-0001"))))
        assertEquals(listOf(ReviewReason.IDENTITY_CONFLICT), r.reasons)
        assertEquals(100_000_00L, repo.transaction(id)!!.amountMinor)
        val item = repo.pendingReviews().single()
        assertEquals(id, item.suggestedTxId)
        assertEquals(250_000_00L, item.amountMinor)
    }

    @Test fun equalAmountsAndTimesWithDifferentReferencesAreDifferentTransactions() {
        recorded(key = "a", ref = "REF-AAAA")
        recorded(key = "b", ref = "REF-BBBB")
        assertEquals(2, repo.transactions().size)
        assertTrue(repo.pendingReviews().isEmpty())
    }

    @Test fun withoutAReferenceEqualAmountsInsideTheWindowAreOnlyFlaggedNeverMerged() {
        val p = parsed(reference = null)
        assertTrue(commit(input(key = "a", parsed = p)) is CommitResult.Recorded)
        val r = queued(commit(input(key = "b", parsed = p, time = 1_700_000_060_000L)))
        assertEquals(listOf(ReviewReason.POSSIBLE_DUPLICATE), r.reasons)
        assertEquals(1, repo.transactions().size)
        assertEquals(1, repo.pendingReviews().size) // kept for the user, not dropped
    }

    @Test fun afterTheWindowTheSameAmountIsANewTransaction() {
        val p = parsed(reference = null)
        commit(input(key = "a", parsed = p))
        val r = commit(input(key = "b", parsed = p, time = 1_700_000_000_000L + CaptureRepository.SIMILAR_WINDOW_MILLIS + 1))
        assertTrue(r is CommitResult.Recorded)
        assertEquals(2, repo.transactions().size)
    }

    @Test fun twoMerchantsFromTheSameAppAreProvablyDifferent() {
        commit(input(key = "a", parsed = parsed(reference = null, merchant = "Toko Satu")))
        val r = commit(input(key = "b", parsed = parsed(reference = null, merchant = "Toko Dua"), time = 1_700_000_030_000L))
        assertTrue(r is CommitResult.Recorded)
    }

    @Test fun anotherAppReportingTheSamePaymentGoesToReview() {
        commit(input(key = "a", parsed = parsed(reference = null, merchant = "Toko Contoh")))
        val r = commit(input(key = "w", pkg = SyntheticSources.WALLET, category = SourceCategory.WALLET, parsed = parsed(reference = null, merchant = null), time = 1_700_000_030_000L))
        assertEquals(listOf(ReviewReason.POSSIBLE_DUPLICATE), queued(r).reasons)
        assertEquals(1, repo.transactions().size)
    }

    // ── Notification updates ───────────────────────────────────────────────

    @Test fun anUpdatedNotificationNeverCreatesASecondTransaction() {
        val id = recorded(key = "k1", amount = 100_000_00)
        val updated = input(key = "k1", parsed = parsed(amount = 90_000_00, reference = "REF-0001"))
        val r = queued(commit(updated))
        assertEquals(listOf(ReviewReason.UPDATED_NOTIFICATION), r.reasons)
        assertEquals(1, repo.transactions().size)
        assertEquals(100_000_00L, repo.transaction(id)!!.amountMinor) // untouched: the user decides
        // The same update arriving again changes nothing.
        assertEquals(CommitResult.Duplicate(id), commit(updated))
        assertEquals(1, repo.pendingReviews().size)
    }

    @Test fun anUpdateToAPendingReviewUpdatesThatItemInPlace() {
        val first = queued(commit(input(key = "k1", pocket = null, parsed = parsed(amount = 50_000_00))))
        assertEquals(listOf(ReviewReason.NO_POCKET_MAPPING), first.reasons)
        val second = queued(commit(input(key = "k1", pocket = null, parsed = parsed(amount = 55_000_00))))
        assertEquals(first.reviewId, second.reviewId)
        val items = repo.pendingReviews()
        assertEquals(1, items.size)
        assertEquals(55_000_00L, items.single().amountMinor)
        assertTrue(repo.transactions().isEmpty())
    }

    @Test fun flippingBackToAnEarlierContentDoesNotBreak() {
        recorded(key = "k1", amount = 100_000_00)
        val a = input(key = "k1", parsed = parsed(amount = 90_000_00))
        val b = input(key = "k1", parsed = parsed(amount = 80_000_00))
        commit(a)
        commit(b)
        commit(a) // back to A
        assertEquals(1, repo.transactions().size)
    }

    // ── Atomicity ──────────────────────────────────────────────────────────

    @Test fun aFailureAfterTheInsertRollsBackEverythingAndALaterRetrySucceedsOnce() {
        for (step in listOf("after-insert-tx", "before-commit")) {
            fault = { if (it == step) throw IllegalStateException("simulated crash at $step") }
            try {
                commit(input(key = "crash-$step"))
                fail("expected the simulated crash")
            } catch (_: IllegalStateException) {
            }
            fault = {}
            assertEquals(step, 0, repo.transactions(includeDeleted = true).size)
            assertEquals(step, 0L, db.count("capture_events"))
            assertEquals(step, 0L, db.count("tx_audit"))
        }
        val retry = commit(input(key = "crash-before-commit"))
        assertTrue(retry is CommitResult.Recorded)
        assertEquals(1, repo.transactions().size)
        assertEquals(1L, repo.eventCount())
    }

    @Test fun aFailureWhileQueueingForReviewLeavesNoReviewItemAndNoEvent() {
        fault = { if (it == "after-insert-review") throw IllegalStateException("crash") }
        try {
            commit(input(key = "r1", pocket = null))
            fail("expected the simulated crash")
        } catch (_: IllegalStateException) {
        }
        fault = {}
        assertEquals(0L, db.count("review_items"))
        assertEquals(0L, db.count("capture_events"))
        assertTrue(commit(input(key = "r1", pocket = null)) is CommitResult.Queued)
        assertEquals(1, repo.pendingReviews().size)
    }

    @Test fun lostRaceRollsBackAndTheRetryResultsInOneTransaction() {
        val racing = RacingDb(db, failures = 1)
        val racingRepo = newRepo(racing)
        val r = racingRepo.commit(input())
        assertTrue(r is CommitResult.Recorded)
        assertEquals(3, racing.attempts) // lost attempt, the retry, then the metrics write
        assertEquals(1, repo.transactions().size)
        assertEquals(1, repo.auditTrail((r as CommitResult.Recorded).txId).size)
    }

    @Test fun anAlreadyStoredTransactionBeatsALateInsertAtTheDatabaseLevel() {
        val id = recorded()
        try {
            db.transaction { t ->
                t.exec(
                    "INSERT INTO transactions (id, origin, source_pkg, category, direction, kind, amount_minor, currency, occurred_at, occurred_on, pocket_id, ref_hash, status, revision, created_at, updated_at, captured_amount_minor) " +
                        "SELECT 'other', origin, source_pkg, category, direction, kind, amount_minor, currency, occurred_at, occurred_on, pocket_id, ref_hash, status, revision, created_at, updated_at, captured_amount_minor FROM transactions WHERE id = ?",
                    id,
                )
            }
            fail("the unique identity index must refuse a second row for the same reference")
        } catch (_: SqlConstraintException) {
        }
        assertEquals(1, repo.transactions().size)
    }

    // ── Sync outbox ────────────────────────────────────────────────────────

    @Test fun nothingIsQueuedForSyncWhileCloudSyncIsOff() {
        val id = recorded()
        repo.correct(id, 1, TxChanges(amountMinor = 90_000_00))
        repo.delete(id, 2)
        assertTrue(repo.syncOutbox().isEmpty())
    }

    @Test fun operationsAreQueuedInTheSameTransactionOnlyWhenSyncIsOn() {
        syncOn = true
        val id = recorded()
        repo.correct(id, 1, TxChanges(amountMinor = 90_000_00))
        repo.delete(id, 2)
        assertEquals(listOf("upsert" to 1L, "upsert" to 2L, "delete" to 3L), repo.syncOutbox().map { it.op to it.revision })
    }

    @Test fun aRolledBackWriteLeavesNoOutboxEntry() {
        syncOn = true
        fault = { if (it == "before-commit") throw IllegalStateException("crash") }
        try {
            commit(input())
        } catch (_: IllegalStateException) {
        }
        assertTrue(repo.syncOutbox().isEmpty())
    }

    // ── Review queue ───────────────────────────────────────────────────────

    @Test fun anUnmappedSourceIsQueuedWithItsCandidate() {
        val r = queued(commit(input(pocket = null)))
        assertEquals(listOf(ReviewReason.NO_POCKET_MAPPING), r.reasons)
        val item = repo.reviewItem(r.reviewId)!!
        assertEquals(100_000_00L, item.amountMinor)
        assertEquals(Direction.DEBIT, item.direction)
        assertEquals("pending", item.status)
        assertTrue(repo.transactions().isEmpty())
    }

    @Test fun acceptingAReviewItemRecordsItOnceAndRepeatingIsHarmless() {
        val item = queued(commit(input(pocket = null)))
        val first = repo.resolveReview(item.reviewId, Resolution.Accept(POCKET)) as ResolveResult.Resolved
        assertEquals(ResolveResult.AlreadyResolved(first.txId), repo.resolveReview(item.reviewId, Resolution.Accept(POCKET)))
        assertEquals(1, repo.transactions().size)
        assertEquals("review", repo.transaction(first.txId)!!.origin)
        assertEquals(-100_000_00L, repo.pocketBalanceMinor(POCKET))
        assertTrue(repo.pendingReviews().isEmpty())
        // The notification arriving again is the same event: nothing new.
        assertTrue(commit(input(pocket = null)) is CommitResult.Duplicate)
    }

    @Test fun dismissingKeepsTheEventSoARepostDoesNotComeBack() {
        val item = queued(commit(input(pocket = null)))
        assertEquals(ResolveResult.Dismissed, repo.resolveReview(item.reviewId, Resolution.Dismiss))
        assertTrue(repo.pendingReviews().isEmpty())
        assertTrue(commit(input(pocket = null)) is CommitResult.Duplicate)
        assertTrue(repo.pendingReviews().isEmpty())
        assertEquals(ResolveResult.AlreadyResolved(null), repo.resolveReview(item.reviewId, Resolution.Accept(POCKET)))
    }

    @Test fun anItemWithNoReadableCandidateCannotBeAccepted() {
        val item = queued(commit(input(parsed = null, preReasons = listOf(ReviewReason.UNRECOGNIZED_FORMAT), hash = "x")))
        assertNull(repo.reviewItem(item.reviewId)!!.amountMinor)
        assertEquals(ResolveResult.Rejected("NO_CANDIDATE"), repo.resolveReview(item.reviewId, Resolution.Accept(POCKET)))
        assertEquals(1, repo.pendingReviews().size)
    }

    @Test fun acceptingNeedsAPocketAndAKnownCurrency() {
        val noPocket = queued(commit(input(key = "a", pocket = null)))
        assertEquals(ResolveResult.Rejected("NO_POCKET"), repo.resolveReview(noPocket.reviewId, Resolution.Accept(" ")))
        val usd = queued(commit(input(key = "b", parsed = parsed(currency = "USD", reference = "REF-USD1"))))
        assertEquals(ResolveResult.Rejected("UNSUPPORTED_CURRENCY"), repo.resolveReview(usd.reviewId, Resolution.Accept(POCKET)))
    }

    @Test fun acceptingAnItemWhoseTransactionAlreadyExistsClosesItAgainstThatTransaction() {
        val id = recorded(key = "k1")
        val conflict = queued(commit(input(key = "k2", parsed = parsed(amount = 1_00, reference = "REF-0001"))))
        // The original still exists, so accepting the conflicting item closes it against that transaction.
        val result = repo.resolveReview(conflict.reviewId, Resolution.Accept(POCKET))
        assertEquals(ResolveResult.DuplicateOf(id), result)
        assertEquals(1, repo.transactions().size)
    }

    // ── Refunds and reversals ──────────────────────────────────────────────

    private fun refundItem(key: String, amount: Long, ref: String?, kind: TxKind = TxKind.REFUND): Long {
        val p = parsed(direction = Direction.CREDIT, kind = kind, amount = amount, reference = ref)
        return queued(commit(input(key = key, parsed = p))).reviewId
    }

    @Test fun aRefundIsAlwaysReviewedAndLinkedToItsOriginal() {
        val original = recorded(amount = 100_000_00)
        val item = refundItem("r1", 40_000_00, "RFD-0001")
        assertEquals(listOf(ReviewReason.REFUND_OR_REVERSAL.name), repo.reviewItem(item)!!.reasons)
        val result = repo.resolveReview(item, Resolution.Accept("some-other-pocket", linkedTxId = original)) as ResolveResult.Resolved
        val refund = repo.transaction(result.txId)!!
        assertEquals(TxKind.REFUND, refund.kind)
        assertEquals(original, refund.relatedTxId)
        assertEquals(POCKET, refund.pocketId) // always the original's pocket
        assertEquals(-60_000_00L, repo.pocketBalanceMinor(POCKET))
        assertEquals(60_000_00L, repo.netExpenseMinor("2000-01-01", "2100-01-01"))
    }

    @Test fun aReversalCarryingTheOriginalReferenceSuggestsTheOriginal() {
        val original = recorded(amount = 100_000_00, ref = "REF-0001")
        val item = repo.reviewItem(refundItem("v1", 100_000_00, "REF-0001", TxKind.REVERSAL))!!
        assertEquals(original, item.suggestedTxId)
        assertEquals(1, repo.transactions().size) // suggested only, never linked on its own
    }

    @Test fun aFullReversalRestoresBalanceAndNetExpense() {
        val original = recorded(amount = 100_000_00)
        val item = refundItem("v1", 100_000_00, "REV-0001", TxKind.REVERSAL)
        repo.resolveReview(item, Resolution.Accept(POCKET, linkedTxId = original))
        assertEquals(0L, repo.pocketBalanceMinor(POCKET))
        assertEquals(0L, repo.netExpenseMinor("2000-01-01", "2100-01-01"))
    }

    @Test fun refundsCannotExceedWhatIsStillUnrefunded() {
        val original = recorded(amount = 100_000_00)
        val a = refundItem("r1", 70_000_00, "RFD-0001")
        val b = refundItem("r2", 40_000_00, "RFD-0002")
        val c = refundItem("r3", 30_000_00, "RFD-0003")
        assertTrue(repo.resolveReview(a, Resolution.Accept(POCKET, original)) is ResolveResult.Resolved)
        assertEquals(ResolveResult.Rejected("EXCEEDS_ORIGINAL"), repo.resolveReview(b, Resolution.Accept(POCKET, original)))
        assertTrue(repo.resolveReview(c, Resolution.Accept(POCKET, original)) is ResolveResult.Resolved)
        assertEquals(0L, repo.netExpenseMinor("2000-01-01", "2100-01-01"))
        assertEquals(1, repo.pendingReviews().size) // the rejected one stays for the user
    }

    @Test fun refundsNeedAValidLink() {
        val debit = recorded(key = "d", amount = 100_000_00, ref = "REF-0001")
        val credit = recorded(key = "c", amount = 50_000_00, ref = "REF-0002", direction = Direction.CREDIT)
        val item = refundItem("r1", 10_000_00, "RFD-0001")
        assertEquals(ResolveResult.Rejected("LINK_REQUIRED"), repo.resolveReview(item, Resolution.Accept(POCKET)))
        assertEquals(ResolveResult.Rejected("LINK_NOT_FOUND"), repo.resolveReview(item, Resolution.Accept(POCKET, "nope")))
        assertEquals(ResolveResult.Rejected("LINK_WRONG_DIRECTION"), repo.resolveReview(item, Resolution.Accept(POCKET, credit)))
        repo.delete(debit, 1)
        assertEquals(ResolveResult.Rejected("LINK_DELETED"), repo.resolveReview(item, Resolution.Accept(POCKET, debit)))
    }

    @Test fun theDatabaseRefusesAnUnlinkedRefundEvenIfCodeWereWrong() {
        try {
            db.transaction { t ->
                t.exec(
                    "INSERT INTO transactions (id, origin, source_pkg, category, direction, kind, amount_minor, currency, occurred_at, occurred_on, pocket_id, created_at, updated_at, captured_amount_minor) " +
                        "VALUES ('x','capture','p','bank','CREDIT','REFUND',100,'IDR',0,'2023-01-01','p1',0,0,100)",
                )
            }
            fail("CHECK must refuse a refund without a link")
        } catch (_: SqlConstraintException) {
        }
    }

    // ── Corrections ─────────────────────────────────────────────────────────

    @Test fun aCorrectionUpdatesBalancesAndKeepsAnAuditTrail() {
        val id = recorded(amount = 100_000_00)
        val done = repo.correct(id, 1, TxChanges(amountMinor = 120_000_00, merchant = "Toko Baru", occurredOn = "2023-11-10")) as EditResult.Done
        assertEquals(2L, done.revision)
        val tx = repo.transaction(id)!!
        assertEquals(120_000_00L, tx.amountMinor)
        assertEquals("Toko Baru", tx.merchant)
        assertEquals("2023-11-10", tx.occurredOn)
        assertEquals(-120_000_00L, repo.pocketBalanceMinor(POCKET))
        assertEquals(120_000_00L, repo.netExpenseMinor("2023-11-10", "2023-11-10"))
        assertEquals(0L, repo.netExpenseMinor("2023-11-14", "2023-11-14")) // moved out of the old day
        val trail = repo.auditTrail(id)
        assertEquals(listOf("created", "corrected"), trail.map { it.action })
        assertTrue(trail.last().detail.contains("amount=10000000->12000000"))
    }

    @Test fun aStaleCorrectionIsRefused() {
        val id = recorded()
        repo.correct(id, 1, TxChanges(amountMinor = 90_000_00))
        assertEquals(EditResult.Stale, repo.correct(id, 1, TxChanges(amountMinor = 80_000_00)))
        assertEquals(90_000_00L, repo.transaction(id)!!.amountMinor)
    }

    @Test fun invalidCorrectionsAreRefused() {
        val id = recorded()
        assertEquals(EditResult.Rejected("INVALID_AMOUNT"), repo.correct(id, 1, TxChanges(amountMinor = 0)))
        assertEquals(EditResult.Rejected("INVALID_AMOUNT"), repo.correct(id, 1, TxChanges(amountMinor = -5)))
        assertEquals(EditResult.Rejected("INVALID_DATE"), repo.correct(id, 1, TxChanges(occurredOn = "14/11/2023")))
        assertEquals(EditResult.NotFound, repo.correct("missing", 1, TxChanges(amountMinor = 1)))
        assertEquals(1L, repo.transaction(id)!!.revision)
    }

    @Test fun correctionsCannotBreakLinkedRefunds() {
        val original = recorded(amount = 100_000_00)
        val refund = (repo.resolveReview(refundItem("r1", 60_000_00, "RFD-0001"), Resolution.Accept(POCKET, original)) as ResolveResult.Resolved).txId
        assertEquals(EditResult.Rejected("BELOW_LINKED_ADJUSTMENTS"), repo.correct(original, 1, TxChanges(amountMinor = 50_000_00)))
        assertEquals(EditResult.Rejected("HAS_LINKED_ADJUSTMENTS"), repo.correct(original, 1, TxChanges(pocketId = "other")))
        assertEquals(EditResult.Rejected("ADJUSTMENT_POCKET_FIXED"), repo.correct(refund, 1, TxChanges(pocketId = "other")))
        assertEquals(EditResult.Rejected("EXCEEDS_ORIGINAL"), repo.correct(refund, 1, TxChanges(amountMinor = 100_000_01)))
        assertTrue(repo.correct(original, 1, TxChanges(amountMinor = 60_000_00)) is EditResult.Done)
        assertEquals(0L, repo.netExpenseMinor("2000-01-01", "2100-01-01"))
    }

    @Test fun aRepostedNotificationNeverUndoesACorrection() {
        val id = recorded(key = "k1", amount = 100_000_00)
        repo.correct(id, 1, TxChanges(amountMinor = 90_000_00))
        assertEquals(CommitResult.Duplicate(id), commit(input(key = "k1")))
        assertEquals(CommitResult.Duplicate(id), commit(input(key = "k9"))) // same bank reference
        assertEquals(90_000_00L, repo.transaction(id)!!.amountMinor)
        assertEquals(1, repo.transactions().size)
    }

    // ── Deletion ────────────────────────────────────────────────────────────

    @Test fun deletionRemovesTheTransactionFromBalancesButKeepsItsIdentity() {
        val id = recorded(key = "k1", amount = 100_000_00)
        assertEquals(-100_000_00L, repo.pocketBalanceMinor(POCKET))
        assertTrue(repo.delete(id, 1) is EditResult.Done)
        assertEquals(0L, repo.pocketBalanceMinor(POCKET))
        assertEquals(0L, repo.netExpenseMinor("2000-01-01", "2100-01-01"))
        assertTrue(repo.transactions().isEmpty())
        assertEquals(1, repo.transactions(includeDeleted = true).size)
        // The same notification and the same bank reference cannot bring it back.
        assertEquals(CommitResult.Duplicate(id), commit(input(key = "k1")))
        assertEquals(CommitResult.Duplicate(id), commit(input(key = "k2")))
        assertTrue(repo.transactions().isEmpty())
        assertEquals(listOf("created", "deleted"), repo.auditTrail(id).map { it.action })
    }

    @Test fun deletingIsIdempotentAndRespectsRevisions() {
        val id = recorded()
        assertEquals(EditResult.Stale, repo.delete(id, 7))
        val done = repo.delete(id, 1) as EditResult.Done
        assertEquals(done, repo.delete(id, 1))
        assertEquals(EditResult.Rejected("DELETED"), repo.correct(id, done.revision, TxChanges(amountMinor = 1)))
        assertEquals(EditResult.NotFound, repo.delete("missing", 1))
    }

    @Test fun anOriginalWithRefundsCannotBeDeletedUntilTheRefundsAre() {
        val original = recorded(amount = 100_000_00)
        val refund = (repo.resolveReview(refundItem("r1", 40_000_00, "RFD-0001"), Resolution.Accept(POCKET, original)) as ResolveResult.Resolved).txId
        assertEquals(EditResult.Rejected("HAS_LINKED_ADJUSTMENTS"), repo.delete(original, 1))
        assertTrue(repo.delete(refund, 1) is EditResult.Done)
        assertEquals(-100_000_00L, repo.pocketBalanceMinor(POCKET))
        assertTrue(repo.delete(original, 1) is EditResult.Done)
        assertEquals(0L, repo.pocketBalanceMinor(POCKET))
    }

    @Test fun aDeletedRefundFreesTheAmountForANewOne() {
        val original = recorded(amount = 100_000_00)
        val r1 = (repo.resolveReview(refundItem("r1", 100_000_00, "RFD-0001"), Resolution.Accept(POCKET, original)) as ResolveResult.Resolved).txId
        repo.delete(r1, 1)
        val again = refundItem("r2", 100_000_00, "RFD-0002")
        assertTrue(repo.resolveReview(again, Resolution.Accept(POCKET, original)) is ResolveResult.Resolved)
        assertEquals(0L, repo.netExpenseMinor("2000-01-01", "2100-01-01"))
    }

    // ── Summaries ───────────────────────────────────────────────────────────

    @Test fun incomeExpenseAndBalanceStayConsistentAcrossMixedActivity() {
        val salary = recorded(key = "in", amount = 500_000_00, ref = "IN-0001", direction = Direction.CREDIT)
        val rent = recorded(key = "rent", amount = 200_000_00, ref = "OUT-0001")
        val food = recorded(key = "food", amount = 80_000_00, ref = "OUT-0002")
        repo.resolveReview(refundItem("rf", 30_000_00, "RFD-0001"), Resolution.Accept(POCKET, food))
        repo.correct(rent, 1, TxChanges(amountMinor = 210_000_00))
        repo.delete(salary, 1)
        val all = "2000-01-01" to "2100-01-01"
        val expense = repo.netExpenseMinor(all.first, all.second)
        val income = repo.netIncomeMinor(all.first, all.second)
        assertEquals(210_000_00L + 80_000_00L - 30_000_00L, expense)
        assertEquals(0L, income)
        assertEquals(1_000_00L - expense + income, repo.pocketBalanceMinor(POCKET, initialMinor = 1_000_00))
        assertNotNull(repo.transaction(salary))
    }
}
