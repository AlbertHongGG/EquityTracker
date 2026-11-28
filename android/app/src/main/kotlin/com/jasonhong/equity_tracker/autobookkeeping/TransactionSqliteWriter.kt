package com.jasonhong.equity_tracker.autobookkeeping

import android.content.ContentValues
import android.content.Context
import android.database.sqlite.SQLiteDatabase
import android.util.Log
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone

class TransactionSqliteWriter {

    companion object {
        private const val TAG = "TransactionSqliteWriter"
        private const val DB_NAME = "equity_tracker.db"
        private const val PREFS_NAME = "FlutterSharedPreferences"
        private const val KEY_NOTION_ENABLED = "flutter.notion_enabled"
        private const val TABLE_NOTIFICATION_DEDUP = "notification_dedup_log"
        private const val DEDUP_RETENTION_MS = 24L * 60L * 60L * 1000L
    }

    private val isoDateFormat = SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss.SSS", Locale.US).apply {
        timeZone = TimeZone.getDefault()
    }

    fun insertExpense(
        context: Context,
        expense: MatchedExpense,
        defaultCategoryId: String?,
        dedupKey: String? = null
    ): InsertedTransactionResult? {
        val dbFile = context.getDatabasePath(DB_NAME)
        if (!dbFile.exists()) {
            Log.w(TAG, "Database file does not exist yet: ${dbFile.absolutePath}")
            return null
        }

        var db: SQLiteDatabase? = null
        try {
            db = SQLiteDatabase.openDatabase(dbFile.absolutePath, null, SQLiteDatabase.OPEN_READWRITE)
            ensureNotificationDedupTable(db)

            val normalizedDedupKey = dedupKey?.trim()?.ifEmpty { null }

            // 1. 檢查 Notion Sync 狀態
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val isNotionEnabled = prefs.getBoolean(KEY_NOTION_ENABLED, false)
            val syncStatus = if (isNotionEnabled) "pendingCreate" else "synced"

            // 2. 準備寫入欄位（SimpleDateFormat 非執行緒安全，需同步保護）
            val nowMs = System.currentTimeMillis()
            val now = Date(nowMs)
            val expenseDate = if (expense.timestamp > 0) Date(expense.timestamp) else now
            val (dateStr, createdAtStr) = synchronized(isoDateFormat) {
                Pair(isoDateFormat.format(expenseDate), isoDateFormat.format(now))
            }

            var insertedId = -1L
            var resolvedCatId = ""
            var resolvedCatName = ""

            db.beginTransaction()
            try {
                if (normalizedDedupKey != null && hasDedupRecord(db, normalizedDedupKey)) {
                    db.setTransactionSuccessful()
                    Log.i(TAG, "Skipped already persisted notification expense: key=$normalizedDedupKey")
                    return null
                }

                val categoryPair = resolveCategory(db, expense.categoryId, defaultCategoryId)
                resolvedCatId = categoryPair.first
                resolvedCatName = categoryPair.second

                val values = ContentValues().apply {
                    put("title", expense.transactionTitle)
                    put("type", "expense")
                    put("amount", expense.amount)
                    put("categoryId", resolvedCatId)
                    put("date", dateStr)
                    put("createdAt", createdAtStr)
                    put("note", expense.rawBody)
                    put("syncStatus", syncStatus)
                }

                insertedId = db.insert("transactions", null, values)
                if (insertedId == -1L) {
                    Log.e(TAG, "Failed to insert transaction into SQLite")
                    return null
                }

                if (normalizedDedupKey != null) {
                    recordDedupKey(db, normalizedDedupKey, nowMs)
                }

                db.setTransactionSuccessful()
            } finally {
                db.endTransaction()
            }

            Log.i(TAG, "Successfully inserted auto-bookkeeping transaction: id=$insertedId, title=${expense.transactionTitle}, amount=${expense.amount}")

            return InsertedTransactionResult(
                id = insertedId,
                title = expense.transactionTitle,
                amount = expense.amount,
                categoryId = resolvedCatId,
                categoryName = resolvedCatName,
                dateIso = dateStr
            )
        } catch (e: Exception) {
            Log.e(TAG, "SQLite error inserting transaction", e)
            return null
        } finally {
            try {
                db?.close()
            } catch (_: Exception) {}
        }
    }

    private fun ensureNotificationDedupTable(db: SQLiteDatabase) {
        db.execSQL(
            """
            CREATE TABLE IF NOT EXISTS $TABLE_NOTIFICATION_DEDUP (
                dedup_key TEXT PRIMARY KEY,
                created_at INTEGER NOT NULL
            );
            """.trimIndent()
        )
    }

    private fun hasDedupRecord(db: SQLiteDatabase, dedupKey: String): Boolean {
        db.rawQuery(
            "SELECT 1 FROM $TABLE_NOTIFICATION_DEDUP WHERE dedup_key = ? LIMIT 1",
            arrayOf(dedupKey)
        ).use { cursor ->
            return cursor.moveToFirst()
        }
    }

    private fun recordDedupKey(db: SQLiteDatabase, dedupKey: String, nowMs: Long) {
        val values = ContentValues().apply {
            put("dedup_key", dedupKey)
            put("created_at", nowMs)
        }
        db.insertWithOnConflict(TABLE_NOTIFICATION_DEDUP, null, values, SQLiteDatabase.CONFLICT_REPLACE)
        val cutoff = nowMs - DEDUP_RETENTION_MS
        db.delete(TABLE_NOTIFICATION_DEDUP, "created_at < ?", arrayOf(cutoff.toString()))
    }

    private fun resolveCategory(
        db: SQLiteDatabase,
        targetCatId: String?,
        fallbackCatId: String?
    ): Pair<String, String> {
        val candidateId = targetCatId ?: fallbackCatId

        // 1. 嘗試查詢候選 ID
        if (!candidateId.isNullOrEmpty()) {
            db.rawQuery("SELECT id, name FROM categories WHERE id = ? LIMIT 1", arrayOf(candidateId)).use { cursor ->
                if (cursor.moveToFirst()) {
                    val id = cursor.getString(0)
                    val name = cursor.getString(1) ?: "未分類"
                    return Pair(id, name)
                }
            }
        }

        // 2. 優先尋找名稱為「信用卡」的支出類別 (使用者預設核心需求)
        db.rawQuery("SELECT id, name FROM categories WHERE name = '信用卡' AND type = 'expense' LIMIT 1", null).use { cursor ->
            if (cursor.moveToFirst()) {
                val id = cursor.getString(0)
                val name = cursor.getString(1) ?: "信用卡"
                return Pair(id, name)
            }
        }

        // 3. 次選尋找名稱為「其他」的支出類別
        db.rawQuery("SELECT id, name FROM categories WHERE name = '其他' AND type = 'expense' LIMIT 1", null).use { cursor ->
            if (cursor.moveToFirst()) {
                val id = cursor.getString(0)
                val name = cursor.getString(1) ?: "其他"
                return Pair(id, name)
            }
        }

        // 4. 尋找任意支出類別
        db.rawQuery("SELECT id, name FROM categories WHERE type = 'expense' LIMIT 1", null).use { cursor ->
            if (cursor.moveToFirst()) {
                val id = cursor.getString(0)
                val name = cursor.getString(1) ?: "支出"
                return Pair(id, name)
            }
        }

        // 5. 若 categories 表為空，兜底回傳信用卡分類
        return Pair("default_credit_card", "信用卡")
    }
}
