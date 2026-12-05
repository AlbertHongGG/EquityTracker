package com.jasonhong.equity_tracker.paymentcapture

import android.content.ContentValues
import android.database.sqlite.SQLiteDatabase

class PersistentDedupStore(
    private val retentionMs: Long = 24L * 60L * 60L * 1000L
) {
    companion object {
        private const val TABLE_NAME = "notification_dedup_log"
    }

    fun ensureTable(db: SQLiteDatabase) {
        db.execSQL(
            """
            CREATE TABLE IF NOT EXISTS $TABLE_NAME (
                dedup_key TEXT PRIMARY KEY,
                created_at INTEGER NOT NULL
            );
            """.trimIndent()
        )
    }

    fun exists(db: SQLiteDatabase, dedupKey: String): Boolean {
        db.rawQuery(
            "SELECT 1 FROM $TABLE_NAME WHERE dedup_key = ? LIMIT 1",
            arrayOf(dedupKey)
        ).use { cursor ->
            return cursor.moveToFirst()
        }
    }

    fun recordAndPrune(db: SQLiteDatabase, dedupKey: String, nowMs: Long) {
        val values = ContentValues().apply {
            put("dedup_key", dedupKey)
            put("created_at", nowMs)
        }
        db.insertWithOnConflict(TABLE_NAME, null, values, SQLiteDatabase.CONFLICT_REPLACE)
        val cutoff = nowMs - retentionMs
        db.delete(TABLE_NAME, "created_at < ?", arrayOf(cutoff.toString()))
    }
}
