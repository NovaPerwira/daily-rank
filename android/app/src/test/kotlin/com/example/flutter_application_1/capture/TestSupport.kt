package com.example.flutter_application_1.capture

import java.io.File
import java.sql.Connection
import java.sql.DriverManager
import java.sql.PreparedStatement
import java.sql.SQLException
import org.sqlite.SQLiteConfig

/**
 * A real SQLite file opened through JDBC. Every call to [transaction] uses its own connection with
 * BEGIN IMMEDIATE, so concurrent callers serialise in SQLite exactly like separate writers would.
 * Tests create the file in a JUnit TemporaryFolder: nothing here can touch app or user data.
 */
class JdbcSqlDb(val file: File) : SqlDb {
    private val config = SQLiteConfig().apply {
        enforceForeignKeys(true)
        setBusyTimeout(30_000)
        setTransactionMode(SQLiteConfig.TransactionMode.IMMEDIATE)
    }

    fun open(): Connection = DriverManager.getConnection("jdbc:sqlite:${file.absolutePath}", config.toProperties())

    override fun <T> transaction(block: (SqlTx) -> T): T {
        open().use { c ->
            c.autoCommit = false
            try {
                val result = block(JdbcTx(c))
                c.commit()
                return result
            } catch (e: SQLException) {
                c.rollback()
                if (e.message?.contains("SQLITE_CONSTRAINT") == true) throw SqlConstraintException(e)
                throw e
            } catch (e: Throwable) {
                c.rollback()
                throw e
            }
        }
    }

    fun userVersion(): Int = open().use { c -> c.createStatement().use { s -> s.executeQuery("PRAGMA user_version").use { it.next(); it.getInt(1) } } }

    /** Brings the file to [version], like SQLiteOpenHelper would, in one transaction. */
    fun migrateTo(version: Int) {
        val from = userVersion()
        transaction { t -> Schema.migrate(t, from, version) }
        open().use { c -> c.createStatement().use { it.execute("PRAGMA user_version = $version") } }
    }

    /** Every stored value of every table as text, to check what the file really contains. */
    fun dumpAllValues(): List<String> {
        val out = mutableListOf<String>()
        open().use { c ->
            val tables = c.createStatement().use { s ->
                s.executeQuery("SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite_%'").use { rs ->
                    buildList { while (rs.next()) add(rs.getString(1)) }
                }
            }
            for (t in tables) {
                c.createStatement().use { s ->
                    s.executeQuery("SELECT * FROM $t").use { rs ->
                        val n = rs.metaData.columnCount
                        while (rs.next()) for (i in 1..n) rs.getString(i)?.let(out::add)
                    }
                }
            }
        }
        return out
    }

    fun count(table: String): Long = open().use { c -> c.createStatement().use { s -> s.executeQuery("SELECT COUNT(*) FROM $table").use { it.next(); it.getLong(1) } } }
}

private class JdbcTx(private val c: Connection) : SqlTx {
    override fun exec(sql: String, vararg args: Any?): Int = c.prepareStatement(sql).use { st ->
        bind(st, args)
        st.executeUpdate()
    }

    override fun <T> query(sql: String, vararg args: Any?, map: (Row) -> T): List<T> = c.prepareStatement(sql).use { st ->
        bind(st, args)
        st.executeQuery().use { rs ->
            val row = object : Row {
                override fun string(i: Int): String? = rs.getString(i + 1)
                override fun long(i: Int): Long? = rs.getLong(i + 1).takeUnless { rs.wasNull() }
            }
            buildList { while (rs.next()) add(map(row)) }
        }
    }

    private fun bind(st: PreparedStatement, args: Array<out Any?>) {
        args.forEachIndexed { i, a ->
            when (a) {
                null -> st.setObject(i + 1, null)
                is Boolean -> st.setLong(i + 1, if (a) 1 else 0)
                is Int -> st.setLong(i + 1, a.toLong())
                else -> st.setObject(i + 1, a)
            }
        }
    }
}

/** Wraps a database and makes the first [failures] transactions fail as if another writer had won a race. */
class RacingDb(private val inner: SqlDb, var failures: Int) : SqlDb {
    var attempts = 0
    override fun <T> transaction(block: (SqlTx) -> T): T {
        attempts++
        if (failures > 0) {
            failures--
            // Do real work first, so the rollback has something to undo.
            try {
                inner.transaction { t ->
                    block(t)
                    throw SqlConstraintException()
                }
            } catch (e: SqlConstraintException) {
                throw e
            }
        }
        return inner.transaction(block)
    }
}

object TestData {
    const val POCKET = "pocket-1"

    fun parsed(
        direction: Direction = Direction.DEBIT,
        kind: TxKind = TxKind.PAYMENT,
        amount: Long = 100_000_00,
        merchant: String? = "Toko Contoh",
        reference: String? = "REF-0001",
        currency: String = "IDR",
    ) = ParsedTx("t", direction, TxStatus.COMPLETED, kind, amount, currency, merchant, reference)

    /** Builds repository input the way the pipeline does, from a key and parsed fields. */
    fun input(
        key: String = "k1",
        pkg: String = SyntheticSources.BANK,
        category: SourceCategory = SourceCategory.BANK,
        time: Long = 1_700_000_000_000L,
        parsed: ParsedTx? = parsed(),
        mode: CaptureMode = CaptureMode.HYBRID,
        pocket: String? = POCKET,
        preReasons: List<ReviewReason> = emptyList(),
        hash: String? = null,
    ): CaptureInput {
        val ref = parsed?.reference?.let { CaptureRepository.refHash(pkg, it) }
        val content = hash ?: Hashing.sha256Hex("c|$pkg|${parsed?.direction}|${parsed?.kind}|${parsed?.amountMinor}|${parsed?.merchant}|$preReasons")
        return CaptureInput(CaptureRepository.eventId(pkg, key), pkg, category, time, content, parsed, ref, preReasons, mode, pocket)
    }
}
