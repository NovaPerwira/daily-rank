package com.example.flutter_application_1.capture

import android.content.Context
import android.database.Cursor
import android.database.sqlite.SQLiteConstraintException
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper

/**
 * The on-device ledger file. Excluded from Android backup (res/xml/backup_rules.xml and
 * data_extraction_rules.xml). Schema and migrations live in [Schema]; this class only hosts them.
 */
class LedgerOpenHelper(context: Context) : SQLiteOpenHelper(context.applicationContext, DB_NAME, null, Schema.VERSION) {
    companion object {
        const val DB_NAME = "capture.db"
    }

    override fun onConfigure(db: SQLiteDatabase) {
        super.onConfigure(db)
        db.setForeignKeyConstraintsEnabled(true)
    }

    // The framework runs onCreate/onUpgrade inside a transaction.
    override fun onCreate(db: SQLiteDatabase) = Schema.migrate(AndroidSqlTx(db), 0)

    override fun onUpgrade(db: SQLiteDatabase, oldVersion: Int, newVersion: Int) = Schema.migrate(AndroidSqlTx(db), oldVersion, newVersion)
}

class AndroidSqlDb(private val helper: SQLiteOpenHelper) : SqlDb {
    override fun <T> transaction(block: (SqlTx) -> T): T {
        val db = helper.writableDatabase
        db.beginTransaction()
        try {
            val result = block(AndroidSqlTx(db))
            db.setTransactionSuccessful()
            return result
        } catch (e: SQLiteConstraintException) {
            throw SqlConstraintException(e)
        } finally {
            db.endTransaction()
        }
    }
}

internal class AndroidSqlTx(private val db: SQLiteDatabase) : SqlTx {
    override fun exec(sql: String, vararg args: Any?): Int {
        db.execSQL(sql, args.map { it.toBindable() }.toTypedArray())
        // changes() reports the rows touched by the statement just run on this connection.
        return db.rawQuery("SELECT changes()", null).use { if (it.moveToFirst()) it.getInt(0) else 0 }
    }

    override fun <T> query(sql: String, vararg args: Any?, map: (Row) -> T): List<T> =
        db.rawQuery(sql, args.map { it?.toString() }.toTypedArray()).use { c ->
            val out = ArrayList<T>()
            val row = CursorRow(c)
            while (c.moveToNext()) out += map(row)
            out
        }

    private fun Any?.toBindable(): Any? = when (this) {
        null, is String, is Long, is Int, is Double, is ByteArray -> this
        is Boolean -> if (this) 1L else 0L
        else -> toString()
    }
}

private class CursorRow(private val c: Cursor) : Row {
    override fun string(i: Int): String? = if (c.isNull(i)) null else c.getString(i)
    override fun long(i: Int): Long? = if (c.isNull(i)) null else c.getLong(i)
}
