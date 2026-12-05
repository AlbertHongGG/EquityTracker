package com.jasonhong.equity_tracker.paymentcapture

import android.content.ContentValues
import android.content.Context
import android.database.sqlite.SQLiteDatabase
import android.util.Log
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone

class ExpenseSqliteWriter(
    private val dedupStore: PersistentDedupStore = PersistentDedupStore(),
    private val categoryResolver: ExpenseCategoryResolver = ExpenseCategoryResolver()
) {
    companion object {
        private const val TAG = "ExpenseSqliteWriter"
        private const val DB_NAME = "equity_tracker.db"
        private const val PREFS_NAME = "FlutterSharedPreferences"
        private const val KEY_NOTION_ENABLED = "flutter.notion_enabled"
    }

    private val isoDateFormat = SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss.SSS", Locale.US).apply {
        timeZone = TimeZone.getDefault()
    }

    fun insertExpense(
        context: Context,
        expense: CapturedExpense,
        defaultCategoryId: String?,
        dedupKey: String? = null
    ): InsertedExpense? {
        val dbFile = context.getDatabasePath(DB_NAME)
        if (!dbFile.exists()) {
            Log.w(TAG, "Database file does not exist yet: ${dbFile.absolutePath}")
            return null
        }

        var db: SQLiteDatabase? = null
        try {
            db = SQLiteDatabase.openDatabase(dbFile.absolutePath, null, SQLiteDatabase.OPEN_READWRITE)
            dedupStore.ensureTable(db)

            val normalizedDedupKey = dedupKey?.trim()?.ifEmpty { null }
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val isNotionEnabled = prefs.getBoolean(KEY_NOTION_ENABLED, false)
            val syncStatus = if (isNotionEnabled) "pendingCreate" else "synced"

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
                if (normalizedDedupKey != null && dedupStore.exists(db, normalizedDedupKey)) {
                    db.setTransactionSuccessful()
                    Log.i(TAG, "Skipped duplicate persisted expense: key=$normalizedDedupKey")
                    return null
                }

                val categoryPair = categoryResolver.resolve(
                    lookup = SqliteCategoryLookup(db),
                    ruleCategoryId = expense.categoryId,
                    defaultCategoryId = defaultCategoryId
                )
                resolvedCatId = categoryPair.first
                resolvedCatName = categoryPair.second

                val values = ContentValues().apply {
                    put("title", expense.transactionTitle)
                    put("type", "expense")
                    put("currencyCode", expense.currencyCode)
                    put("amountMinor", expense.amountMinor)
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
                    dedupStore.recordAndPrune(db, normalizedDedupKey, nowMs)
                }

                db.setTransactionSuccessful()
            } finally {
                db.endTransaction()
            }

            return InsertedExpense(
                id = insertedId,
                title = expense.transactionTitle,
                currencyCode = expense.currencyCode,
                amountMinor = expense.amountMinor,
                categoryId = resolvedCatId,
                categoryName = resolvedCatName,
                dateIso = dateStr
            )
        } catch (e: Exception) {
            Log.e(TAG, "SQLite error inserting captured expense", e)
            return null
        } finally {
            try {
                db?.close()
            } catch (_: Exception) {
            }
        }
    }
}
