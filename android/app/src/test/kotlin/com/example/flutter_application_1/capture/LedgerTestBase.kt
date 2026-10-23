package com.example.flutter_application_1.capture

import java.time.ZoneOffset
import org.junit.Before
import org.junit.Rule
import org.junit.rules.TemporaryFolder

/** Each test gets its own throw-away SQLite file in a temporary folder, migrated to the current schema. */
abstract class LedgerTestBase {
    @get:Rule val tmp = TemporaryFolder()

    lateinit var db: JdbcSqlDb
    var syncOn = false
    var fault: (String) -> Unit = {}
    var clock = 1_700_000_000_000L
    lateinit var repo: CaptureRepository

    @Before fun openLedger() {
        db = JdbcSqlDb(tmp.newFile("ledger.db"))
        db.migrateTo(Schema.VERSION)
        repo = newRepo(db)
    }

    fun newRepo(database: SqlDb) = CaptureRepository(
        database,
        clock = { clock },
        zone = ZoneOffset.UTC,
        syncEnabled = { syncOn },
        faultHook = { fault(it) },
    )

    fun commit(input: CaptureInput) = repo.commit(input)

    fun recorded(key: String = "k1", amount: Long = 100_000_00, ref: String? = "REF-0001", direction: Direction = Direction.DEBIT, pocket: String = TestData.POCKET): String {
        val r = commit(TestData.input(key = key, parsed = TestData.parsed(direction = direction, amount = amount, reference = ref), pocket = pocket))
        return (r as CommitResult.Recorded).txId
    }
}
