package com.example.flutter_application_1.capture

import java.security.MessageDigest
import java.time.Instant
import java.time.ZoneId
import java.util.UUID

object Hashing {
    fun sha256Hex(text: String): String =
        MessageDigest.getInstance("SHA-256").digest(text.toByteArray()).joinToString("") { "%02x".format(it) }
}

/** Everything the repository needs to decide about one notification. No notification text. */
class CaptureInput(
    /** Notification identity: hash of package + notification key. */
    val eventId: String,
    val packageName: String,
    val category: SourceCategory,
    val postTimeMillis: Long,
    /** Hash of the recognised fields (or of the unreadable text). Changes when the notification is updated. */
    val contentHash: String,
    /** Null when nothing could be read reliably. */
    val parsed: ParsedTx?,
    /** One-way hash of the bank reference, if the format has one. */
    val refHash: String?,
    val preReasons: List<ReviewReason>,
    val mode: CaptureMode,
    /** The pocket the user mapped this source to, or null when none is mapped. */
    val pocketId: String?,
)

sealed interface CommitResult {
    data class Recorded(val txId: String) : CommitResult
    data class Queued(val reviewId: Long, val reasons: List<ReviewReason>) : CommitResult

    /** Same notification again, or the same financial transaction already stored. Nothing new was written. */
    data class Duplicate(val txId: String?) : CommitResult
}

class StoredTx(
    val id: String,
    val origin: String,
    val sourcePkg: String,
    val category: String,
    val direction: Direction,
    val kind: TxKind,
    val amountMinor: Long,
    val currency: String,
    val merchant: String?,
    val occurredAt: Long,
    val occurredOn: String,
    val pocketId: String,
    val refHash: String?,
    val relatedTxId: String?,
    val status: String,
    val revision: Long,
    val capturedAmountMinor: Long,
) {
    val isActive get() = status == "active"
}

class ReviewItem(
    val id: Long,
    val eventId: String,
    val sourcePkg: String,
    val category: String,
    val reasons: List<String>,
    val direction: Direction?,
    val kind: TxKind?,
    val amountMinor: Long?,
    val currency: String?,
    val merchant: String?,
    val occurredAt: Long,
    val suggestedTxId: String?,
    val status: String,
    val resolvedTxId: String?,
)

class SyncRef(val txId: String, val revision: Long)
class SyncStats(val pending: Long, val rejected: Long)

/** One upload: the transaction as it is now. [opId] is stable for (transaction, revision). */
class SyncOp(val opId: String, val txId: String, val op: String, val revision: Long, val tx: StoredTx)

/** Fixed counter names. */
object Metrics {
    const val EVENTS = "events"
    const val RECORDED = "recorded"
    const val REVIEW = "review"
    const val DUPLICATE = "duplicate"
    const val REASON_PREFIX = "review_reason."
    const val IGNORED_PREFIX = "ignored."
    const val PROCESS_COUNT = "process_count"
    const val PROCESS_NS_TOTAL = "process_ns_total"
    const val PROCESS_NS_MAX = "process_ns_max"
    const val DB_COUNT = "db_commit_count"
    const val DB_NS_TOTAL = "db_commit_ns_total"
    const val DB_NS_MAX = "db_commit_ns_max"
    const val SYNC_BATCHES = "sync_batches"
    const val SYNC_SENT = "sync_ops_sent"
    const val SYNC_ACKED = "sync_ops_acked"
    const val SYNC_REJECTED = "sync_ops_rejected"
    const val SYNC_FAILED_BATCHES = "sync_batches_failed"
}

class AuditEntry(val action: String, val revision: Long, val detail: String)
class OutboxEntry(val txId: String, val op: String, val revision: Long)

sealed interface Resolution {
    /** Record the candidate. [linkedTxId] is required for refunds and reversals. */
    data class Accept(val pocketId: String, val linkedTxId: String? = null) : Resolution
    data object Dismiss : Resolution
}

sealed interface ResolveResult {
    data class Resolved(val txId: String) : ResolveResult
    data object Dismissed : ResolveResult

    /** Already resolved earlier; repeating the action changes nothing. */
    data class AlreadyResolved(val txId: String?) : ResolveResult

    /** The same financial transaction already exists; the item was closed against it. */
    data class DuplicateOf(val txId: String) : ResolveResult
    data class Rejected(val reason: String) : ResolveResult
    data object NotFound : ResolveResult
}

class TxChanges(val amountMinor: Long? = null, val merchant: String? = null, val occurredOn: String? = null, val pocketId: String? = null)

sealed interface EditResult {
    data class Done(val revision: Long) : EditResult
    data class Rejected(val reason: String) : EditResult

    /** Someone changed the row since [expectedRevision] was read. */
    data object Stale : EditResult
    data object NotFound : EditResult
}

/**
 * The on-device ledger. Every public write runs in one database transaction, so a failure anywhere
 * leaves no partial state, and the database constraints stop a duplicate even if two writers race.
 *
 * Identity is kept in two layers that are never confused:
 *  - notification identity (`capture_events`): one row per package + notification key. Re-posts and
 *    updates of the same notification land on the same row.
 *  - financial identity (`transactions`): a bank reference, hashed, unique per package and kind.
 *    Without a reference there is no financial identity, so equal amounts and times are only ever
 *    flagged for review, never merged.
 */
class CaptureRepository(
    private val db: SqlDb,
    private val clock: () -> Long = System::currentTimeMillis,
    private val zone: ZoneId = ZoneId.systemDefault(),
    /** True only while the user has cloud sync switched on. Evaluated inside each write. */
    private val syncEnabled: () -> Boolean = { false },
    /** Test hook, called inside the transaction at named steps; throwing here simulates a crash. */
    private val faultHook: (String) -> Unit = {},
) {
    companion object {
        const val SIMILAR_WINDOW_MILLIS = 10 * 60 * 1000L
        const val RETENTION_MILLIS = 90L * 24 * 60 * 60 * 1000
        private const val MAX_RETRIES = 3
        private const val TX_COLS =
            "id, origin, source_pkg, category, direction, kind, amount_minor, currency, merchant, occurred_at, occurred_on, " +
                "pocket_id, ref_hash, related_tx_id, status, revision, captured_amount_minor"

        fun eventId(packageName: String, notificationKey: String) = Hashing.sha256Hex("event|$packageName|$notificationKey")
        fun refHash(packageName: String, reference: String) = Hashing.sha256Hex("ref|$packageName|$reference")
        private fun txId(pkg: String, refHash: String?, eventId: String, kind: TxKind) =
            UUID.nameUUIDFromBytes("tx|$pkg|${refHash ?: eventId}|$kind".toByteArray()).toString()
    }

    // ── Capture ─────────────────────────────────────────────────────────────

    /** Processes one notification atomically. Safe to call again for the same notification. */
    fun commit(input: CaptureInput): CommitResult {
        var last: SqlConstraintException? = null
        val started = System.nanoTime()
        repeat(MAX_RETRIES) {
            try {
                val result = db.transaction { t -> commitIn(t, input) }
                recordCommit(result, System.nanoTime() - started)
                return result
            } catch (e: SqlConstraintException) {
                // A racing writer won; everything rolled back, so re-read the new state and decide again.
                last = e
            }
        }
        throw last ?: IllegalStateException("commit failed")
    }

    private fun commitIn(t: SqlTx, input: CaptureInput): CommitResult {
        val now = clock()
        val sync = syncEnabled()
        val event = t.query("SELECT content_hash, outcome, tx_id, review_id FROM capture_events WHERE event_id = ?", input.eventId) {
            EventRow(it.string(0)!!, it.string(1)!!, it.string(2), it.long(3))
        }.firstOrNull()

        if (event != null && event.contentHash == input.contentHash) {
            t.exec("UPDATE capture_events SET last_seen = ? WHERE event_id = ?", now, input.eventId)
            return CommitResult.Duplicate(event.txId)
        }
        if (event != null) return updateIn(t, input, event, now)

        val parsed = input.parsed
        var reasons = input.preReasons
        var suggested: String? = null
        var decision: Decision? = null

        if (parsed != null && reasons.isEmpty()) {
            val identical = input.refHash?.let { findByIdentity(t, input.packageName, it, parsed.kind) }
            if (identical != null) {
                if (identical.capturedAmountMinor == parsed.amountMinor && identical.direction == parsed.direction && identical.currency == parsed.currency) {
                    insertEvent(t, input, "duplicate", identical.id, null, now)
                    return CommitResult.Duplicate(identical.id)
                }
                // Same reference but different facts: never merge, never overwrite.
                reasons = listOf(ReviewReason.IDENTITY_CONFLICT)
                suggested = identical.id
            } else {
                val similar = findSimilar(t, input, parsed)
                decision = CaptureDecider.decide(parsed, input.mode, input.pocketId != null, similar != null)
                // A refund/reversal that carries the original's reference points at it: suggest, never link on its own.
                val original = if (parsed.kind != TxKind.PAYMENT) input.refHash?.let { findByIdentity(t, input.packageName, it, TxKind.PAYMENT) } else null
                suggested = original?.id ?: similar?.txId
            }
        }

        val result = if (decision is Decision.Record && input.pocketId != null && parsed != null) {
            val id = txId(input.packageName, input.refHash, input.eventId, parsed.kind)
            insertTx(t, id, "capture", input, parsed, input.pocketId, relatedTx = null, now = now, sync = sync)
            faultHook("after-insert-tx")
            insertEvent(t, input, "recorded", id, null, now)
            CommitResult.Recorded(id)
        } else {
            val finalReasons = reasons.ifEmpty { (decision as? Decision.Review)?.reasons ?: listOf(ReviewReason.UNRECOGNIZED_FORMAT) }
            val candidate = (decision as? Decision.Review)?.candidate
                ?: parsed?.takeIf { reasons.any { it == ReviewReason.IDENTITY_CONFLICT } }?.let(::candidateOf)
            val reviewId = insertReview(t, input, finalReasons, candidate, suggested, now)
            faultHook("after-insert-review")
            insertEvent(t, input, "review", null, reviewId, now)
            CommitResult.Queued(reviewId, finalReasons)
        }
        faultHook("before-commit")
        prune(t, now)
        return result
    }

    /** Same notification key, different content: an update. It never creates a second transaction. */
    private fun updateIn(t: SqlTx, input: CaptureInput, event: EventRow, now: Long): CommitResult {
        val parsed = input.parsed
        val candidate = parsed?.let(::candidateOf)
        val reasons = (input.preReasons + ReviewReason.UPDATED_NOTIFICATION).distinct()
        val pending = event.reviewId?.let { id ->
            t.query("SELECT 1 FROM review_items WHERE id = ? AND status = 'pending'", id) { it.long(0) }.isNotEmpty()
        } ?: false

        val reviewId: Long
        if (event.outcome == "review" && pending) {
            reviewId = event.reviewId!!
            t.exec(
                "UPDATE review_items SET content_hash = ?, reasons = ?, direction = ?, kind = ?, amount_minor = ?, currency = ?, merchant = ?, ref_hash = ? WHERE id = ?",
                input.contentHash, reasons.joinToString(",") { it.name }, candidate?.direction?.name, candidate?.kind?.name,
                candidate?.amountMinor, candidate?.currency, candidate?.merchant, input.refHash, reviewId,
            )
        } else {
            // Already recorded, a duplicate, or resolved: leave that outcome alone and ask the user.
            reviewId = insertReview(t, input, reasons, candidate, event.txId, now)
        }
        t.exec(
            "UPDATE capture_events SET content_hash = ?, outcome = ?, review_id = ?, last_seen = ?, update_count = update_count + 1 WHERE event_id = ?",
            input.contentHash, if (event.outcome == "review" && pending) "review" else "conflict", reviewId, now, input.eventId,
        )
        faultHook("before-commit")
        return CommitResult.Queued(reviewId, reasons)
    }

    private class EventRow(val contentHash: String, val outcome: String, val txId: String?, val reviewId: Long?)

    private fun candidateOf(p: ParsedTx) = Candidate(p.direction, p.amountMinor, p.currency, p.merchant, p.kind)

    private fun insertEvent(t: SqlTx, input: CaptureInput, outcome: String, txId: String?, reviewId: Long?, now: Long) {
        t.exec(
            "INSERT INTO capture_events (event_id, source_pkg, content_hash, outcome, tx_id, review_id, first_seen, last_seen) VALUES (?,?,?,?,?,?,?,?)",
            input.eventId, input.packageName, input.contentHash, outcome, txId, reviewId, now, now,
        )
    }

    private fun insertReview(t: SqlTx, input: CaptureInput, reasons: List<ReviewReason>, c: Candidate?, suggested: String?, now: Long): Long {
        t.query("SELECT id FROM review_items WHERE event_id = ? AND content_hash = ?", input.eventId, input.contentHash) { it.long(0)!! }.firstOrNull()?.let { return it }
        t.exec(
            "INSERT INTO review_items (event_id, content_hash, source_pkg, category, reasons, direction, kind, amount_minor, currency, merchant, " +
                "occurred_at, ref_hash, suggested_tx_id, created_at) VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?)",
            input.eventId, input.contentHash, input.packageName, input.category.wire, reasons.joinToString(",") { it.name },
            c?.direction?.name, c?.kind?.name, c?.amountMinor, c?.currency, c?.merchant, input.postTimeMillis, input.refHash, suggested, now,
        )
        return t.query("SELECT last_insert_rowid()") { it.long(0)!! }.single()
    }

    private fun findByIdentity(t: SqlTx, pkg: String, refHash: String, kind: TxKind): StoredTx? =
        t.query("SELECT $TX_COLS FROM transactions WHERE source_pkg = ? AND ref_hash = ? AND kind = ?", pkg, refHash, kind.name, map = ::txOf).firstOrNull()

    /**
     * An active transaction or a pending review item that might be the same payment but cannot be
     * proven so: same direction, kind, currency and amount close in time, and not provably different
     * (two different references, or two different merchants from the same app).
     */
    private class Similar(val txId: String?)

    private fun findSimilar(t: SqlTx, input: CaptureInput, p: ParsedTx): Similar? {
        val from = input.postTimeMillis - SIMILAR_WINDOW_MILLIS
        val to = input.postTimeMillis + SIMILAR_WINDOW_MILLIS
        val txs = t.query(
            "SELECT $TX_COLS FROM transactions WHERE status = 'active' AND direction = ? AND kind = ? AND currency = ? AND amount_minor = ? " +
                "AND occurred_at BETWEEN ? AND ?",
            p.direction.name, p.kind.name, p.currency, p.amountMinor, from, to, map = ::txOf,
        )
        for (o in txs) {
            if (provablyDifferent(input.refHash, o.refHash, input.packageName, o.sourcePkg, p.merchant, o.merchant)) continue
            return Similar(o.id)
        }
        val items = t.query(
            "SELECT id, source_pkg, merchant, ref_hash FROM review_items WHERE status = 'pending' AND event_id <> ? AND direction = ? AND kind = ? " +
                "AND currency = ? AND amount_minor = ? AND occurred_at BETWEEN ? AND ?",
            input.eventId, p.direction.name, p.kind.name, p.currency, p.amountMinor, from, to,
        ) { Triple(it.string(1)!!, it.string(2), it.string(3)) }
        for ((pkg, merchant, ref) in items) {
            if (provablyDifferent(input.refHash, ref, input.packageName, pkg, p.merchant, merchant)) continue
            return Similar(null)
        }
        return null
    }

    private fun provablyDifferent(refA: String?, refB: String?, pkgA: String, pkgB: String, merchantA: String?, merchantB: String?): Boolean {
        if (refA != null && refB != null && refA != refB) return true
        if (pkgA == pkgB && merchantA != null && merchantB != null && merchantA != merchantB) return true
        return false
    }

    // ── Review queue ────────────────────────────────────────────────────────

    fun pendingReviews(): List<ReviewItem> = db.transaction { t ->
        t.query(
            "SELECT id, event_id, source_pkg, category, reasons, direction, kind, amount_minor, currency, merchant, occurred_at, suggested_tx_id, status, resolved_tx_id " +
                "FROM review_items WHERE status = 'pending' ORDER BY id",
            map = ::reviewOf,
        )
    }

    fun reviewItem(id: Long): ReviewItem? = db.transaction { t ->
        t.query(
            "SELECT id, event_id, source_pkg, category, reasons, direction, kind, amount_minor, currency, merchant, occurred_at, suggested_tx_id, status, resolved_tx_id " +
                "FROM review_items WHERE id = ?",
            id, map = ::reviewOf,
        ).firstOrNull()
    }

    /** Accepting or dismissing is idempotent: repeating it returns the earlier result. */
    fun resolveReview(reviewId: Long, resolution: Resolution): ResolveResult {
        var last: SqlConstraintException? = null
        repeat(MAX_RETRIES) {
            try {
                return db.transaction { t -> resolveIn(t, reviewId, resolution) }
            } catch (e: SqlConstraintException) {
                last = e
            }
        }
        throw last ?: IllegalStateException("resolve failed")
    }

    private class ReviewRow(
        val eventId: String, val pkg: String, val category: String, val status: String, val resolvedTx: String?,
        val direction: Direction?, val kind: TxKind?, val amount: Long?, val currency: String?, val merchant: String?, val occurredAt: Long, val refHash: String?,
    )

    private fun resolveIn(t: SqlTx, reviewId: Long, resolution: Resolution): ResolveResult {
        val now = clock()
        val r = t.query(
            "SELECT event_id, source_pkg, category, status, resolved_tx_id, direction, kind, amount_minor, currency, merchant, occurred_at, ref_hash FROM review_items WHERE id = ?",
            reviewId,
        ) {
            ReviewRow(
                it.string(0)!!, it.string(1)!!, it.string(2)!!, it.string(3)!!, it.string(4),
                it.string(5)?.let(Direction::valueOf), it.string(6)?.let(TxKind::valueOf), it.long(7), it.string(8), it.string(9), it.long(10)!!, it.string(11),
            )
        }.firstOrNull() ?: return ResolveResult.NotFound
        if (r.status != "pending") return ResolveResult.AlreadyResolved(r.resolvedTx)

        when (resolution) {
            Resolution.Dismiss -> {
                t.exec("UPDATE review_items SET status = 'dismissed', resolved_at = ? WHERE id = ?", now, reviewId)
                return ResolveResult.Dismissed
            }
            is Resolution.Accept -> {
                val direction = r.direction ?: return ResolveResult.Rejected("NO_CANDIDATE")
                val kind = r.kind ?: return ResolveResult.Rejected("NO_CANDIDATE")
                val amount = r.amount ?: return ResolveResult.Rejected("NO_CANDIDATE")
                val currency = r.currency ?: return ResolveResult.Rejected("NO_CANDIDATE")
                if (currency != "IDR") return ResolveResult.Rejected("UNSUPPORTED_CURRENCY")
                if (resolution.pocketId.isBlank()) return ResolveResult.Rejected("NO_POCKET")

                r.refHash?.let { ref ->
                    findByIdentity(t, r.pkg, ref, kind)?.let { existing ->
                        t.exec("UPDATE review_items SET status = 'accepted', resolved_tx_id = ?, resolved_at = ? WHERE id = ?", existing.id, now, reviewId)
                        return ResolveResult.DuplicateOf(existing.id)
                    }
                }
                var pocket = resolution.pocketId
                var related: String? = null
                if (kind != TxKind.PAYMENT) {
                    val linked = resolution.linkedTxId ?: return ResolveResult.Rejected("LINK_REQUIRED")
                    val original = adjustmentTarget(t, linked, direction, amount, currency, excludeTx = null)
                    if (original is Target.Invalid) return ResolveResult.Rejected(original.reason)
                    original as Target.Ok
                    related = linked
                    pocket = original.pocketId // an adjustment always lives in the original's pocket
                }
                val id = txId(r.pkg, r.refHash, r.eventId + "#" + reviewId, kind)
                val input = CaptureInput(r.eventId, r.pkg, SourceCategory.fromWire(r.category) ?: SourceCategory.BANK, r.occurredAt, "", null, r.refHash, emptyList(), CaptureMode.MANUAL_REVIEW, pocket)
                val parsed = ParsedTx("review", direction, TxStatus.COMPLETED, kind, amount, currency, r.merchant, null)
                insertTx(t, id, "review", input, parsed, pocket, related, now, syncEnabled())
                t.exec("UPDATE review_items SET status = 'accepted', resolved_tx_id = ?, resolved_at = ? WHERE id = ?", id, now, reviewId)
                t.exec("UPDATE capture_events SET outcome = 'recorded', tx_id = ? WHERE event_id = ? AND tx_id IS NULL", id, r.eventId)
                return ResolveResult.Resolved(id)
            }
        }
    }

    // ── Corrections and deletion ───────────────────────────────────────────

    fun correct(txId: String, expectedRevision: Long, changes: TxChanges): EditResult = db.transaction { t ->
        val now = clock()
        val tx = loadTx(t, txId) ?: return@transaction EditResult.NotFound
        if (!tx.isActive) return@transaction EditResult.Rejected("DELETED")
        if (tx.revision != expectedRevision) return@transaction EditResult.Stale

        val amount = changes.amountMinor ?: tx.amountMinor
        if (amount <= 0) return@transaction EditResult.Rejected("INVALID_AMOUNT")
        val pocket = changes.pocketId ?: tx.pocketId
        if (pocket.isBlank()) return@transaction EditResult.Rejected("NO_POCKET")
        val day = changes.occurredOn ?: tx.occurredOn
        if (runCatching { java.time.LocalDate.parse(day) }.isFailure) return@transaction EditResult.Rejected("INVALID_DATE")

        if (tx.kind == TxKind.PAYMENT) {
            val adjusted = adjustmentsTotal(t, tx.id, excludeTx = null)
            if (amount < adjusted) return@transaction EditResult.Rejected("BELOW_LINKED_ADJUSTMENTS")
            if (pocket != tx.pocketId && adjusted > 0) return@transaction EditResult.Rejected("HAS_LINKED_ADJUSTMENTS")
        } else {
            if (pocket != tx.pocketId) return@transaction EditResult.Rejected("ADJUSTMENT_POCKET_FIXED")
            val target = adjustmentTarget(t, tx.relatedTxId!!, tx.direction, amount, tx.currency, excludeTx = tx.id)
            if (target is Target.Invalid) return@transaction EditResult.Rejected(target.reason)
        }
        val merchant = changes.merchant?.trim()?.take(60)?.ifEmpty { null } ?: tx.merchant
        val next = tx.revision + 1
        val changed = t.exec(
            "UPDATE transactions SET amount_minor = ?, merchant = ?, occurred_on = ?, pocket_id = ?, revision = ?, updated_at = ? WHERE id = ? AND revision = ?",
            amount, merchant, day, pocket, next, now, tx.id, tx.revision,
        )
        if (changed != 1) return@transaction EditResult.Stale
        audit(t, tx.id, "corrected", next, now, "amount=${tx.amountMinor}->$amount on=${tx.occurredOn}->$day pocket=${tx.pocketId}->$pocket")
        outbox(t, tx.id, "upsert", next, now, syncEnabled())
        EditResult.Done(next)
    }

    /** Soft delete: the row stays so a re-posted notification cannot bring the transaction back. */
    fun delete(txId: String, expectedRevision: Long): EditResult = db.transaction { t ->
        val now = clock()
        val tx = loadTx(t, txId) ?: return@transaction EditResult.NotFound
        if (!tx.isActive) return@transaction EditResult.Done(tx.revision) // already deleted: idempotent
        if (tx.revision != expectedRevision) return@transaction EditResult.Stale
        if (tx.kind == TxKind.PAYMENT && adjustmentsTotal(t, tx.id, excludeTx = null) > 0) {
            return@transaction EditResult.Rejected("HAS_LINKED_ADJUSTMENTS")
        }
        val next = tx.revision + 1
        val changed = t.exec("UPDATE transactions SET status = 'deleted', revision = ?, updated_at = ? WHERE id = ? AND revision = ?", next, now, tx.id, tx.revision)
        if (changed != 1) return@transaction EditResult.Stale
        audit(t, tx.id, "deleted", next, now, "amount=${tx.amountMinor}")
        outbox(t, tx.id, "delete", next, now, syncEnabled())
        EditResult.Done(next)
    }

    // ── Reads: balances and summaries ──────────────────────────────────────

    fun transaction(id: String): StoredTx? = db.transaction { loadTx(it, id) }

    fun transactions(includeDeleted: Boolean = false): List<StoredTx> = db.transaction { t ->
        t.query("SELECT $TX_COLS FROM transactions ${if (includeDeleted) "" else "WHERE status = 'active'"} ORDER BY occurred_at, id", map = ::txOf)
    }

    /** initial + credits - debits of active rows in this pocket. Refunds are credits, so they restore it. */
    fun pocketBalanceMinor(pocketId: String, initialMinor: Long = 0, currency: String = "IDR"): Long = db.transaction { t ->
        initialMinor + t.query(
            "SELECT COALESCE(SUM(CASE direction WHEN 'CREDIT' THEN amount_minor ELSE -amount_minor END), 0) FROM transactions " +
                "WHERE status = 'active' AND pocket_id = ? AND currency = ?",
            pocketId, currency,
        ) { it.long(0)!! }.single()
    }

    /** Spending net of linked refunds and reversals, for days in [fromOn, toOn] (ISO dates, inclusive). */
    fun netExpenseMinor(fromOn: String, toOn: String, currency: String = "IDR"): Long = db.transaction { t ->
        t.query(
            "SELECT COALESCE(SUM(CASE WHEN kind = 'PAYMENT' AND direction = 'DEBIT' THEN amount_minor " +
                "WHEN kind <> 'PAYMENT' AND direction = 'CREDIT' THEN -amount_minor ELSE 0 END), 0) FROM transactions " +
                "WHERE status = 'active' AND currency = ? AND occurred_on BETWEEN ? AND ?",
            currency, fromOn, toOn,
        ) { it.long(0)!! }.single()
    }

    /** Income net of linked reversals of incoming money. */
    fun netIncomeMinor(fromOn: String, toOn: String, currency: String = "IDR"): Long = db.transaction { t ->
        t.query(
            "SELECT COALESCE(SUM(CASE WHEN kind = 'PAYMENT' AND direction = 'CREDIT' THEN amount_minor " +
                "WHEN kind <> 'PAYMENT' AND direction = 'DEBIT' THEN -amount_minor ELSE 0 END), 0) FROM transactions " +
                "WHERE status = 'active' AND currency = ? AND occurred_on BETWEEN ? AND ?",
            currency, fromOn, toOn,
        ) { it.long(0)!! }.single()
    }

    fun auditTrail(txId: String): List<AuditEntry> = db.transaction { t ->
        t.query("SELECT action, revision, detail FROM tx_audit WHERE tx_id = ? ORDER BY id", txId) { AuditEntry(it.string(0)!!, it.long(1)!!, it.string(2)!!) }
    }

    fun syncOutbox(): List<OutboxEntry> = db.transaction { t ->
        t.query("SELECT tx_id, op, revision FROM sync_outbox ORDER BY id") { OutboxEntry(it.string(0)!!, it.string(1)!!, it.long(2)!!) }
    }

    fun eventCount(): Long = db.transaction { t -> t.query("SELECT COUNT(*) FROM capture_events") { it.long(0)!! }.single() }

    // ── Sync outbox ─────────────────────────────────────────────────────────
    // Only the latest pending entry per transaction is sent, carrying the transaction's current
    // values, so edits made while offline are folded into one upload and history is never re-sent.

    /** Pending operations, oldest first, at most [limit]. */
    fun pendingSyncOps(limit: Int): List<SyncOp> = db.transaction { t ->
        val ids = t.query(
            "SELECT tx_id, MAX(id) AS last_id FROM sync_outbox WHERE state = 'pending' GROUP BY tx_id ORDER BY last_id LIMIT ?",
            limit.coerceIn(1, 200),
        ) { it.string(0)!! }
        ids.mapNotNull { id ->
            loadTx(t, id)?.let { tx ->
                SyncOp(
                    opId = UUID.nameUUIDFromBytes("op|${tx.id}|${tx.revision}".toByteArray()).toString(),
                    txId = tx.id,
                    op = if (tx.isActive) "upsert" else "delete",
                    revision = tx.revision,
                    tx = tx,
                )
            }
        }
    }

    /** The server has the transaction at [revision] or newer: drop every entry up to it. Returns rows removed. */
    fun ackSync(acks: List<SyncRef>): Int = db.transaction { t ->
        acks.sumOf { t.exec("DELETE FROM sync_outbox WHERE tx_id = ? AND revision <= ?", it.txId, it.revision) }
    }

    /** The server refused these. They are parked (kept, visible in [syncStats]), not retried or silently dropped. */
    fun rejectSync(refs: List<SyncRef>): Int = db.transaction { t ->
        refs.sumOf { t.exec("UPDATE sync_outbox SET state = 'rejected', attempts = attempts + 1 WHERE tx_id = ? AND revision <= ?", it.txId, it.revision) }
    }

    /** Puts parked operations back in line, e.g. after an app update that fixes the cause. */
    fun retryRejectedSync(): Int = db.transaction { t -> t.exec("UPDATE sync_outbox SET state = 'pending' WHERE state = 'rejected'") }

    /**
     * Queues every stored transaction once, at its current revision. Only the user's explicit
     * "include existing transactions" choice calls this. Running it again adds nothing new.
     */
    fun enqueueBackfill(): Int = db.transaction { t ->
        t.exec(
            "INSERT OR IGNORE INTO sync_outbox (tx_id, op, revision, created_at) " +
                "SELECT id, CASE status WHEN 'deleted' THEN 'delete' ELSE 'upsert' END, revision, ? FROM transactions",
            clock(),
        )
    }

    /** Drops everything waiting to upload (used when the user switches sync off). */
    fun clearSyncOutbox(): Int = db.transaction { t -> t.exec("DELETE FROM sync_outbox") }

    fun syncStats(): SyncStats = db.transaction { t ->
        val rows = t.query("SELECT state, COUNT(DISTINCT tx_id) FROM sync_outbox GROUP BY state") { it.string(0)!! to it.long(1)!! }.toMap()
        SyncStats(rows["pending"] ?: 0, rows["rejected"] ?: 0)
    }

    // ── Metrics ─────────────────────────────────────────────────────────────
    // Counters only. Names come from [Metrics]; values are numbers. Never text, amounts or identifiers.

    fun recordSyncBatch(sent: Int, acked: Int, rejected: Int, failed: Boolean) = db.transaction { t ->
        bump(t, Metrics.SYNC_BATCHES, 1)
        bump(t, Metrics.SYNC_SENT, sent.toLong())
        bump(t, Metrics.SYNC_ACKED, acked.toLong())
        bump(t, Metrics.SYNC_REJECTED, rejected.toLong())
        if (failed) bump(t, Metrics.SYNC_FAILED_BATCHES, 1)
    }

    fun recordIgnored(reason: IgnoreReason) = db.transaction { t -> bump(t, "${Metrics.IGNORED_PREFIX}${reason.name}", 1) }

    fun recordProcessing(nanos: Long) = db.transaction { t ->
        bump(t, Metrics.PROCESS_COUNT, 1)
        bump(t, Metrics.PROCESS_NS_TOTAL, nanos)
        raiseMax(t, Metrics.PROCESS_NS_MAX, nanos)
    }

    fun metricsSnapshot(): Map<String, Long> = db.transaction { t ->
        t.query("SELECT name, value FROM metrics ORDER BY name") { it.string(0)!! to it.long(1)!! }.toMap()
    }

    private fun recordCommit(result: CommitResult, nanos: Long) {
        try {
            db.transaction { t ->
                bump(t, Metrics.EVENTS, 1)
                bump(
                    t,
                    when (result) {
                        is CommitResult.Recorded -> Metrics.RECORDED
                        is CommitResult.Queued -> Metrics.REVIEW
                        is CommitResult.Duplicate -> Metrics.DUPLICATE
                    },
                    1,
                )
                if (result is CommitResult.Queued) result.reasons.forEach { bump(t, "${Metrics.REASON_PREFIX}${it.name}", 1) }
                bump(t, Metrics.DB_COUNT, 1)
                bump(t, Metrics.DB_NS_TOTAL, nanos)
                raiseMax(t, Metrics.DB_NS_MAX, nanos)
            }
        } catch (_: RuntimeException) {
            // Metrics are best effort and must never fail a capture.
        }
    }

    // `INSERT .. ON CONFLICT DO UPDATE` needs SQLite 3.24, newer than API 24 devices ship.
    private fun bump(t: SqlTx, name: String, by: Long) {
        t.exec("INSERT OR IGNORE INTO metrics (name, value) VALUES (?, 0)", name)
        t.exec("UPDATE metrics SET value = value + ? WHERE name = ?", by, name)
    }

    private fun raiseMax(t: SqlTx, name: String, value: Long) {
        t.exec("INSERT OR IGNORE INTO metrics (name, value) VALUES (?, 0)", name)
        t.exec("UPDATE metrics SET value = ? WHERE name = ? AND value < ?", value, name, value)
    }

    // ── Internals ───────────────────────────────────────────────────────────

    private fun insertTx(t: SqlTx, id: String, origin: String, input: CaptureInput, p: ParsedTx, pocket: String, relatedTx: String?, now: Long, sync: Boolean) {
        val day = Instant.ofEpochMilli(input.postTimeMillis).atZone(zone).toLocalDate().toString()
        t.exec(
            "INSERT INTO transactions (id, origin, source_pkg, category, direction, kind, amount_minor, currency, merchant, occurred_at, occurred_on, " +
                "pocket_id, ref_hash, related_tx_id, status, revision, created_at, updated_at, captured_amount_minor) VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?, 'active', 1, ?, ?, ?)",
            id, origin, input.packageName, input.category.wire, p.direction.name, p.kind.name, p.amountMinor, p.currency, p.merchant,
            input.postTimeMillis, day, pocket, input.refHash, relatedTx, now, now, p.amountMinor,
        )
        audit(t, id, "created", 1, now, "origin=$origin dir=${p.direction} kind=${p.kind} amount=${p.amountMinor}")
        outbox(t, id, "upsert", 1, now, sync)
    }

    private fun audit(t: SqlTx, txId: String, action: String, revision: Long, now: Long, detail: String) {
        t.exec("INSERT INTO tx_audit (tx_id, action, revision, at, detail) VALUES (?,?,?,?,?)", txId, action, revision, now, detail)
    }

    private fun outbox(t: SqlTx, txId: String, op: String, revision: Long, now: Long, enabled: Boolean) {
        if (!enabled) return
        t.exec("INSERT OR IGNORE INTO sync_outbox (tx_id, op, revision, created_at) VALUES (?,?,?,?)", txId, op, revision, now)
    }

    private fun loadTx(t: SqlTx, id: String): StoredTx? =
        t.query("SELECT $TX_COLS FROM transactions WHERE id = ?", id, map = ::txOf).firstOrNull()

    private fun adjustmentsTotal(t: SqlTx, originalId: String, excludeTx: String?): Long =
        t.query(
            "SELECT COALESCE(SUM(amount_minor), 0) FROM transactions WHERE related_tx_id = ? AND status = 'active' AND id <> ?",
            originalId, excludeTx ?: "",
        ) { it.long(0)!! }.single()

    private sealed interface Target {
        class Ok(val pocketId: String) : Target
        class Invalid(val reason: String) : Target
    }

    /** A refund/reversal must point at an active ordinary transaction in the opposite direction, within what is still unrefunded. */
    private fun adjustmentTarget(t: SqlTx, originalId: String, direction: Direction, amount: Long, currency: String, excludeTx: String?): Target {
        val o = loadTx(t, originalId) ?: return Target.Invalid("LINK_NOT_FOUND")
        if (!o.isActive) return Target.Invalid("LINK_DELETED")
        if (o.kind != TxKind.PAYMENT) return Target.Invalid("LINK_NOT_PAYMENT")
        if (o.direction == direction) return Target.Invalid("LINK_WRONG_DIRECTION")
        if (o.currency != currency) return Target.Invalid("LINK_CURRENCY")
        if (amount > o.amountMinor - adjustmentsTotal(t, o.id, excludeTx)) return Target.Invalid("EXCEEDS_ORIGINAL")
        return Target.Ok(o.pocketId)
    }

    private fun prune(t: SqlTx, now: Long) {
        val cutoff = now - RETENTION_MILLIS
        t.exec("DELETE FROM capture_events WHERE last_seen < ?", cutoff)
        t.exec("DELETE FROM review_items WHERE status <> 'pending' AND COALESCE(resolved_at, created_at) < ?", cutoff)
        t.exec("DELETE FROM tx_audit WHERE at < ? AND tx_id NOT IN (SELECT id FROM transactions)", cutoff)
    }

    private fun txOf(r: Row) = StoredTx(
        r.string(0)!!, r.string(1)!!, r.string(2)!!, r.string(3)!!, Direction.valueOf(r.string(4)!!), TxKind.valueOf(r.string(5)!!), r.long(6)!!, r.string(7)!!,
        r.string(8), r.long(9)!!, r.string(10)!!, r.string(11)!!, r.string(12), r.string(13), r.string(14)!!, r.long(15)!!, r.long(16)!!,
    )

    private fun reviewOf(r: Row) = ReviewItem(
        r.long(0)!!, r.string(1)!!, r.string(2)!!, r.string(3)!!, r.string(4)!!.split(",").filter { it.isNotEmpty() },
        r.string(5)?.let(Direction::valueOf), r.string(6)?.let(TxKind::valueOf), r.long(7), r.string(8), r.string(9), r.long(10)!!, r.string(11), r.string(12)!!, r.string(13),
    )
}
