package com.example.flutter_application_1.capture

/**
 * Versioned schema for the on-device ledger. Migrations only add: they never drop or rewrite existing
 * user data. Run inside one transaction by the caller.
 *
 * v1 (Phase 4): `seen`, `queue` (duplicate fingerprints and a review list).
 * v3 (Phase 6): sync outbox retry state and a counters table.
 * v2 (Phase 5): transactions, capture events, review items, audit trail and sync outbox. The v1
 * tables are left in place; unresolved v1 queue rows are copied into review_items.
 */
object Schema {
    const val VERSION = 3

    private val V1 = listOf(
        "CREATE TABLE seen (fingerprint TEXT PRIMARY KEY, notif_key TEXT NOT NULL, ts INTEGER NOT NULL, has_ref INTEGER NOT NULL)",
        "CREATE TABLE queue (id INTEGER PRIMARY KEY AUTOINCREMENT, ts INTEGER NOT NULL, pkg TEXT NOT NULL, category TEXT NOT NULL, " +
            "outcome TEXT NOT NULL, reasons TEXT NOT NULL, direction TEXT, amount_minor INTEGER, currency TEXT, merchant TEXT, kind TEXT)",
    )

    private val V2 = listOf(
        // Financial identity: one row per real transaction. Money is an integer in 1/100 units.
        // ref_hash is a one-way hash of the bank reference; the reference itself is never stored.
        """CREATE TABLE transactions (
            id TEXT PRIMARY KEY,
            origin TEXT NOT NULL CHECK (origin IN ('capture','review')),
            source_pkg TEXT NOT NULL,
            category TEXT NOT NULL,
            direction TEXT NOT NULL CHECK (direction IN ('DEBIT','CREDIT')),
            kind TEXT NOT NULL CHECK (kind IN ('PAYMENT','REFUND','REVERSAL')),
            amount_minor INTEGER NOT NULL CHECK (amount_minor > 0),
            -- The amount as first captured; never edited, so a re-post of the same notification is still
            -- recognised after the user corrects amount_minor.
            captured_amount_minor INTEGER NOT NULL CHECK (captured_amount_minor > 0),
            currency TEXT NOT NULL,
            merchant TEXT,
            occurred_at INTEGER NOT NULL,
            occurred_on TEXT NOT NULL,
            pocket_id TEXT NOT NULL,
            ref_hash TEXT,
            related_tx_id TEXT REFERENCES transactions(id),
            status TEXT NOT NULL DEFAULT 'active' CHECK (status IN ('active','deleted')),
            revision INTEGER NOT NULL DEFAULT 1,
            created_at INTEGER NOT NULL,
            updated_at INTEGER NOT NULL,
            CHECK (kind = 'PAYMENT' OR related_tx_id IS NOT NULL)
        )""",
        // The database, not only the code, refuses a second row for the same bank reference.
        // Deleted rows stay, so a re-posted notification cannot bring a deleted transaction back.
        "CREATE UNIQUE INDEX transactions_identity ON transactions (source_pkg, ref_hash, kind) WHERE ref_hash IS NOT NULL",
        "CREATE INDEX transactions_day ON transactions (occurred_on)",
        "CREATE INDEX transactions_pocket ON transactions (pocket_id, status)",
        "CREATE INDEX transactions_related ON transactions (related_tx_id)",
        // Notification identity: one row per (package, notification key). No text, only hashes.
        """CREATE TABLE capture_events (
            event_id TEXT PRIMARY KEY,
            source_pkg TEXT NOT NULL,
            content_hash TEXT NOT NULL,
            outcome TEXT NOT NULL CHECK (outcome IN ('recorded','review','duplicate','conflict')),
            tx_id TEXT REFERENCES transactions(id),
            review_id INTEGER,
            first_seen INTEGER NOT NULL,
            last_seen INTEGER NOT NULL,
            update_count INTEGER NOT NULL DEFAULT 0
        )""",
        "CREATE INDEX capture_events_seen ON capture_events (last_seen)",
        """CREATE TABLE review_items (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            event_id TEXT NOT NULL,
            content_hash TEXT NOT NULL DEFAULT '',
            source_pkg TEXT NOT NULL,
            category TEXT NOT NULL,
            reasons TEXT NOT NULL,
            direction TEXT,
            kind TEXT,
            amount_minor INTEGER,
            currency TEXT,
            merchant TEXT,
            occurred_at INTEGER NOT NULL,
            ref_hash TEXT,
            suggested_tx_id TEXT,
            status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','accepted','dismissed')),
            resolved_tx_id TEXT REFERENCES transactions(id),
            created_at INTEGER NOT NULL,
            resolved_at INTEGER,
            UNIQUE (event_id, content_hash)
        )""",
        "CREATE INDEX review_items_status ON review_items (status, created_at)",
        // What changed and when, in normalized values only.
        """CREATE TABLE tx_audit (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            tx_id TEXT NOT NULL,
            action TEXT NOT NULL,
            revision INTEGER NOT NULL,
            at INTEGER NOT NULL,
            detail TEXT NOT NULL
        )""",
        "CREATE INDEX tx_audit_tx ON tx_audit (tx_id, id)",
        // Filled only while the user has cloud sync switched on; nothing reads it yet.
        """CREATE TABLE sync_outbox (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            tx_id TEXT NOT NULL,
            op TEXT NOT NULL CHECK (op IN ('upsert','delete')),
            revision INTEGER NOT NULL,
            created_at INTEGER NOT NULL,
            UNIQUE (tx_id, op, revision)
        )""",
        // Keep v1 review rows the user never saw resolved.
        """INSERT INTO review_items (event_id, content_hash, source_pkg, category, reasons, direction, kind, amount_minor, currency, merchant, occurred_at, status, created_at)
           SELECT 'legacy:' || id, 'v1', pkg, category, CASE WHEN reasons = '' THEN 'LEGACY_UNCONFIRMED' ELSE reasons END,
                  direction, kind, amount_minor, currency, merchant, ts, 'pending', ts
           FROM queue""",
    )

    private val V3 = listOf(
        // Retry bookkeeping for the sync outbox: an operation the server refused is parked, not retried forever.
        "ALTER TABLE sync_outbox ADD COLUMN attempts INTEGER NOT NULL DEFAULT 0",
        "ALTER TABLE sync_outbox ADD COLUMN state TEXT NOT NULL DEFAULT 'pending'",
        // ALTER TABLE cannot add a CHECK portably, so a trigger keeps the value to the two known states.
        "CREATE TRIGGER sync_outbox_state_insert BEFORE INSERT ON sync_outbox WHEN NEW.state NOT IN ('pending','rejected') BEGIN SELECT RAISE(ABORT, 'bad outbox state'); END",
        "CREATE TRIGGER sync_outbox_state_update BEFORE UPDATE OF state ON sync_outbox WHEN NEW.state NOT IN ('pending','rejected') BEGIN SELECT RAISE(ABORT, 'bad outbox state'); END",
        "CREATE INDEX sync_outbox_state ON sync_outbox (state, tx_id)",
        // Counters only: names are fixed codes and values are numbers. No text, no amounts, no identifiers.
        "CREATE TABLE metrics (name TEXT PRIMARY KEY, value INTEGER NOT NULL)",
    )

    fun migrate(tx: SqlTx, from: Int, to: Int = VERSION) {
        require(from in 0..to && to <= VERSION) { "bad migration range $from..$to" }
        if (from < 1 && to >= 1) V1.forEach { tx.exec(it) }
        if (from < 2 && to >= 2) V2.forEach { tx.exec(it) }
        if (from < 3 && to >= 3) V3.forEach { tx.exec(it) }
    }
}
