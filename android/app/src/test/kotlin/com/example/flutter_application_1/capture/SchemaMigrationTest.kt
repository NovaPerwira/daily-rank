package com.example.flutter_application_1.capture

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder

/** Migrations run on disposable files only. */
class SchemaMigrationTest {
    @get:Rule val tmp = TemporaryFolder()

    private fun newDb(): JdbcSqlDb = JdbcSqlDb(tmp.newFile())

    private fun tables(db: JdbcSqlDb): Set<String> = db.transaction { t ->
        t.query("SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite_%'") { it.string(0)!! }.toSet()
    }

    @Test fun aFreshInstallGetsTheCurrentSchema() {
        val db = newDb()
        db.migrateTo(Schema.VERSION)
        assertEquals(Schema.VERSION, db.userVersion())
        assertTrue(tables(db).containsAll(setOf("transactions", "capture_events", "review_items", "tx_audit", "sync_outbox", "seen", "queue")))
    }

    @Test fun upgradingFromVersion1KeepsEveryExistingRowAndCarriesReviewRowsForward() {
        val db = newDb()
        db.migrateTo(1)
        db.transaction { t ->
            t.exec("INSERT INTO seen VALUES ('fp1', 'key-1', 1000, 1)")
            t.exec("INSERT INTO queue (ts, pkg, category, outcome, reasons, direction, amount_minor, currency, merchant, kind) VALUES (2000, 'pkg.a', 'bank', 'review', 'NO_POCKET_MAPPING', 'DEBIT', 5000, 'IDR', 'Toko', 'PAYMENT')")
            t.exec("INSERT INTO queue (ts, pkg, category, outcome, reasons) VALUES (3000, 'pkg.b', 'wallet', 'review', 'UNRECOGNIZED_FORMAT')")
            t.exec("INSERT INTO queue (ts, pkg, category, outcome, reasons, direction, amount_minor, currency, kind) VALUES (4000, 'pkg.c', 'bank', 'record', '', 'CREDIT', 9000, 'IDR', 'PAYMENT')")
        }
        db.migrateTo(Schema.VERSION)

        assertEquals(Schema.VERSION, db.userVersion())
        assertEquals(1L, db.count("seen"))
        assertEquals(3L, db.count("queue"))
        val items = db.transaction { t ->
            t.query("SELECT event_id, status, reasons, amount_minor FROM review_items ORDER BY id") { listOf(it.string(0), it.string(1), it.string(2), it.long(3)) }
        }
        assertEquals(3, items.size)
        assertTrue(items.all { it[0].toString().startsWith("legacy:") && it[1] == "pending" })
        assertEquals("NO_POCKET_MAPPING", items[0][2])
        assertEquals(5000L, items[0][3])
        assertEquals("LEGACY_UNCONFIRMED", items[2][2]) // an unconfirmed v1 'record' row is never trusted
        assertEquals(0L, db.count("transactions"))
    }

    @Test fun runningTheMigrationAgainChangesNothing() {
        val db = newDb()
        db.migrateTo(1)
        db.transaction { t -> t.exec("INSERT INTO queue (ts, pkg, category, outcome, reasons) VALUES (1, 'p', 'bank', 'review', 'X')") }
        db.migrateTo(Schema.VERSION)
        val before = db.count("review_items")
        db.migrateTo(Schema.VERSION) // already current: from == to, a no-op
        assertEquals(before, db.count("review_items"))
        assertEquals(1L, db.count("queue"))
    }

    @Test fun migrationsAreOneTransactionSoAFailedUpgradeLeavesTheOldDatabaseIntact() {
        val db = newDb()
        db.migrateTo(1)
        db.transaction { t -> t.exec("INSERT INTO queue (ts, pkg, category, outcome, reasons) VALUES (1, 'p', 'bank', 'review', 'X')") }
        // Make the upgrade fail halfway: a table the migration wants to create already exists.
        db.transaction { t -> t.exec("CREATE TABLE tx_audit (x INTEGER)") }
        try {
            db.migrateTo(Schema.VERSION)
            fail("the upgrade should have failed")
        } catch (_: Exception) {
        }
        assertEquals(1, db.userVersion())
        assertEquals(1L, db.count("queue"))
        assertTrue("transactions" !in tables(db)) // nothing from the failed upgrade survived
    }

    @Test fun upgradingFromVersion2KeepsOutboxRowsAndAddsRetryState() {
        val db = newDb()
        db.migrateTo(2)
        db.transaction { t ->
            t.exec("INSERT INTO sync_outbox (tx_id, op, revision, created_at) VALUES ('tx-1', 'upsert', 1, 100)")
            t.exec("INSERT INTO sync_outbox (tx_id, op, revision, created_at) VALUES ('tx-1', 'upsert', 2, 200)")
        }
        db.migrateTo(Schema.VERSION)
        assertEquals(3, db.userVersion())
        assertEquals(2L, db.count("sync_outbox"))
        val rows = db.transaction { t -> t.query("SELECT state, attempts FROM sync_outbox ORDER BY id") { it.string(0) to it.long(1) } }
        assertEquals(listOf("pending" to 0L, "pending" to 0L), rows)
        assertEquals(0L, db.count("metrics"))
        try {
            db.transaction { t -> t.exec("UPDATE sync_outbox SET state = 'weird'") }
            fail("state must be constrained")
        } catch (_: SqlConstraintException) {
        }
    }

    @Test fun upgradingStraightFromVersion1ReachesTheCurrentSchemaIntact() {
        val db = newDb()
        db.migrateTo(1)
        db.transaction { t -> t.exec("INSERT INTO queue (ts, pkg, category, outcome, reasons) VALUES (1, 'p', 'bank', 'review', 'X')") }
        db.migrateTo(Schema.VERSION)
        assertEquals(Schema.VERSION, db.userVersion())
        assertEquals(1L, db.count("review_items"))
        assertTrue("metrics" in tables(db))
    }

    @Test fun badRangesAreRefused() {
        val db = newDb()
        try {
            db.transaction { t -> Schema.migrate(t, 3, 2) }
            fail("expected a refusal")
        } catch (_: IllegalArgumentException) {
        }
    }

    @Test fun theConstraintsThemselvesRejectBadRows() {
        val db = newDb()
        db.migrateTo(Schema.VERSION)
        val base = "INSERT INTO transactions (id, origin, source_pkg, category, direction, kind, amount_minor, currency, occurred_at, occurred_on, pocket_id, created_at, updated_at, captured_amount_minor, related_tx_id) VALUES "
        fun expectRefused(values: String) {
            try {
                db.transaction { t -> t.exec(base + values) }
                fail("accepted: $values")
            } catch (_: SqlConstraintException) {
            }
        }
        expectRefused("('a','capture','p','bank','DEBIT','PAYMENT',0,'IDR',0,'2023-01-01','p1',0,0,0,NULL)") // zero amount
        expectRefused("('b','capture','p','bank','DEBIT','PAYMENT',-5,'IDR',0,'2023-01-01','p1',0,0,5,NULL)") // negative
        expectRefused("('c','capture','p','bank','SIDEWAYS','PAYMENT',5,'IDR',0,'2023-01-01','p1',0,0,5,NULL)") // unknown direction
        expectRefused("('d','capture','p','bank','DEBIT','GIFT',5,'IDR',0,'2023-01-01','p1',0,0,5,NULL)") // unknown kind
        expectRefused("('e','capture','p','bank','CREDIT','REFUND',5,'IDR',0,'2023-01-01','p1',0,0,5,NULL)") // refund without link
        expectRefused("('f','capture','p','bank','CREDIT','REFUND',5,'IDR',0,'2023-01-01','p1',0,0,5,'does-not-exist')") // dangling link
        assertEquals(0L, db.count("transactions"))
    }

    @Test fun theSchemaFileIsNeverThePathOfAppData() {
        val db = newDb()
        assertTrue(db.file.absolutePath.startsWith(tmp.root.absolutePath))
        assertTrue(File(db.file.absolutePath).exists())
    }
}
