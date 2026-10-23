package com.example.flutter_application_1.capture

// A thin SQL seam so the repository runs on Android's SQLiteDatabase in the app and on a real SQLite
// file (JDBC) in JVM tests. No android.* imports here.

interface Row {
    fun string(i: Int): String?
    fun long(i: Int): Long?
}

interface SqlTx {
    /** Runs a statement and returns the number of rows it changed. */
    fun exec(sql: String, vararg args: Any?): Int

    fun <T> query(sql: String, vararg args: Any?, map: (Row) -> T): List<T>
}

interface SqlDb {
    /**
     * Runs [block] in one database transaction: it commits if [block] returns, and rolls back
     * everything if it throws. Concurrent callers are serialised by the database.
     */
    fun <T> transaction(block: (SqlTx) -> T): T
}

/** A UNIQUE / CHECK / FOREIGN KEY violation. The whole transaction was rolled back. */
class SqlConstraintException(cause: Throwable? = null) : RuntimeException(cause)
