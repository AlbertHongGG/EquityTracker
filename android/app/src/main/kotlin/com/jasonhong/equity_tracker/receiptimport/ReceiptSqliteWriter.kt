package com.jasonhong.equity_tracker.receiptimport

import android.content.ContentValues
import android.content.Context
import android.database.sqlite.SQLiteDatabase
import android.util.Log
import com.jasonhong.equity_tracker.currency.CurrencySpec
import java.time.LocalDateTime
import java.time.format.DateTimeFormatter
import java.util.Locale
import java.util.UUID

class ReceiptSqliteWriter {

    companion object {
        private const val TAG = "ReceiptSqliteWriter"
        private const val DB_NAME = "equity_tracker.db"
        private const val PREFS_NAME = "FlutterSharedPreferences"
        private const val KEY_NOTION_ENABLED = "flutter.notion_enabled"
        private const val TABLE_IDEMPOTENCY = "receipt_import_idempotency"

        private val ISO_DATE_FORMATTER: DateTimeFormatter =
            DateTimeFormatter.ofPattern("yyyy-MM-dd'T'HH:mm:ss.SSS", Locale.US)
    }

    private val writeLock = Any()

    fun insertReceiptsBatch(
        context: Context,
        sourceApp: String,
        parsedItems: List<Result<ReceiptPayloadDto>>,
        mode: ReceiptImportMode
    ): ReceiptBatchImportResult = synchronized(writeLock) {
        val dbFile = context.getDatabasePath(DB_NAME)
        if (!dbFile.exists()) {
            val msg = "EquityTracker 資料庫尚未初始化，請先開啟一次記帳軟體"
            Log.w(TAG, "$msg: ${dbFile.absolutePath}")
            return ReceiptBatchImportResult(results = emptyList(), fatalError = msg)
        }

        val forceInsert = mode == ReceiptImportMode.FORCE_INSERT
        val fallbackCurrencyCode = CurrencySpec.readPrimaryCurrencyCode(context)
        var db: SQLiteDatabase? = null
        try {
            db = SQLiteDatabase.openDatabase(dbFile.absolutePath, null, SQLiteDatabase.OPEN_READWRITE)
            ensureIdempotencyTable(db)

            val (resolvedCatId, _) = resolveInvoiceCategory(db)
            val syncStatus = resolveSyncStatus(context)
            val normalizedSource = sourceApp.trim().ifEmpty { "unknown" }
            val itemResults = ArrayList<ReceiptBatchItemResult>(parsedItems.size)

            parsedItems.forEachIndexed { index, parsedResult ->
                val payload = parsedResult.getOrElse { parseErr ->
                    itemResults.add(
                        ReceiptBatchItemResult(
                            index = index,
                            idempotencyKey = null,
                            status = ReceiptItemImportStatus.FAILED,
                            error = parseErr.message ?: "Invalid receipt payload"
                        )
                    )
                    return@forEachIndexed
                }

                val key = payload.idempotencyKey?.trim()?.ifEmpty { null }
                val currencyCode = payload.currencyCode ?: fallbackCurrencyCode
                val createdAtStr = LocalDateTime.now().format(ISO_DATE_FORMATTER)

                try {
                    db.beginTransaction()
                    try {
                        if (!forceInsert && key != null && hasIdempotencyRecord(db, normalizedSource, key)) {
                            db.setTransactionSuccessful()
                            itemResults.add(
                                ReceiptBatchItemResult(
                                    index = index,
                                    idempotencyKey = key,
                                    status = ReceiptItemImportStatus.ALREADY_EXISTS,
                                    currencyCode = currencyCode,
                                    insertedCount = 0
                                )
                            )
                            return@forEachIndexed
                        }

                        val insertedIds = ArrayList<Long>(payload.items.size)
                        var itemTotalMinor = 0L
                        for (item in payload.items) {
                            val amountMinor = CurrencySpec.majorToMinorUnits(item.amountMajor, currencyCode)
                            if (amountMinor < 0L) {
                                throw IllegalArgumentException("Negative amountMinor is not allowed: $amountMinor (${item.name})")
                            }
                            val insertedId = insertTransactionRow(
                                db = db,
                                payload = payload,
                                item = item,
                                currencyCode = currencyCode,
                                amountMinor = amountMinor,
                                categoryId = resolvedCatId,
                                createdAtStr = createdAtStr,
                                syncStatus = syncStatus
                            )
                            insertedIds.add(insertedId)
                            itemTotalMinor += amountMinor
                        }

                        if (key != null) {
                            insertIdempotencyRecord(db, normalizedSource, key, createdAtStr)
                        }

                        db.setTransactionSuccessful()
                        itemResults.add(
                            ReceiptBatchItemResult(
                                index = index,
                                idempotencyKey = key,
                                status = ReceiptItemImportStatus.IMPORTED,
                                merchant = payload.title,
                                currencyCode = currencyCode,
                                totalAmountMinor = itemTotalMinor,
                                insertedCount = insertedIds.size,
                                insertedIds = insertedIds
                            )
                        )
                    } finally {
                        db.endTransaction()
                    }
                } catch (e: Exception) {
                    Log.e(TAG, "Failed to insert receipt at index=$index key=$key", e)
                    itemResults.add(
                        ReceiptBatchItemResult(
                            index = index,
                            idempotencyKey = key,
                            status = ReceiptItemImportStatus.FAILED,
                            currencyCode = currencyCode,
                            error = e.message ?: "SQLite write error"
                        )
                    )
                }
            }

            return ReceiptBatchImportResult(results = itemResults)
        } catch (e: Exception) {
            Log.e(TAG, "Fatal SQLite error in insertReceiptsBatch", e)
            return ReceiptBatchImportResult(
                results = emptyList(),
                fatalError = e.message ?: "SQLite open/write error"
            )
        } finally {
            try {
                db?.close()
            } catch (_: Exception) {}
        }
    }

    private fun ensureIdempotencyTable(db: SQLiteDatabase) {
        db.execSQL(
            """
            CREATE TABLE IF NOT EXISTS $TABLE_IDEMPOTENCY (
                source_app TEXT NOT NULL,
                idempotency_key TEXT NOT NULL,
                imported_at TEXT NOT NULL,
                PRIMARY KEY (source_app, idempotency_key)
            );
            """.trimIndent()
        )
    }

    private fun hasIdempotencyRecord(db: SQLiteDatabase, sourceApp: String, idempotencyKey: String): Boolean {
        db.rawQuery(
            "SELECT 1 FROM $TABLE_IDEMPOTENCY WHERE source_app = ? AND idempotency_key = ? LIMIT 1",
            arrayOf(sourceApp, idempotencyKey)
        ).use { cursor ->
            return cursor.moveToFirst()
        }
    }

    private fun insertIdempotencyRecord(
        db: SQLiteDatabase,
        sourceApp: String,
        idempotencyKey: String,
        importedAt: String
    ) {
        val values = ContentValues().apply {
            put("source_app", sourceApp)
            put("idempotency_key", idempotencyKey)
            put("imported_at", importedAt)
        }
        val rowId = db.insertWithOnConflict(TABLE_IDEMPOTENCY, null, values, SQLiteDatabase.CONFLICT_REPLACE)
        if (rowId == -1L) {
            throw IllegalStateException("Failed to insert idempotency record for $sourceApp:$idempotencyKey")
        }
    }

    private fun resolveSyncStatus(context: Context): String {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val isNotionEnabled = prefs.getBoolean(KEY_NOTION_ENABLED, false)
        return if (isNotionEnabled) "pendingCreate" else "synced"
    }

    private fun insertTransactionRow(
        db: SQLiteDatabase,
        payload: ReceiptPayloadDto,
        item: ReceiptItemDto,
        currencyCode: String,
        amountMinor: Long,
        categoryId: String,
        createdAtStr: String,
        syncStatus: String
    ): Long {
        val noteStr = "${item.name} x${item.quantity}"
        val normMerchant = payload.merchantInfo.normalized
        val values = ContentValues().apply {
            put("title", payload.title)
            put("type", "expense")
            put("currencyCode", currencyCode)
            put("amountMinor", amountMinor)
            put("categoryId", categoryId)
            put("date", payload.dateIso)
            put("createdAt", createdAtStr)
            put("note", noteStr)
            put("merchantName", normMerchant.name)
            put("taxId", normMerchant.taxId)
            put("address", normMerchant.address)
            put("syncStatus", syncStatus)
        }
        val insertedId = db.insert("transactions", null, values)
        if (insertedId == -1L) {
            throw IllegalStateException("Failed to insert receipt item: ${item.name}")
        }
        return insertedId
    }

    private fun resolveInvoiceCategory(db: SQLiteDatabase): Pair<String, String> {
        db.rawQuery("SELECT id, name FROM categories WHERE name = '發票' AND type = 'expense' LIMIT 1", null).use { cursor ->
            if (cursor.moveToFirst()) {
                val id = cursor.getString(0)
                val name = cursor.getString(1) ?: "發票"
                return Pair(id, name)
            }
        }

        val newId = UUID.randomUUID().toString()
        val catValues = ContentValues().apply {
            put("id", newId)
            put("name", "發票")
            put("iconCodePoint", 0xe506)
            put("iconFontFamily", "MaterialIcons")
            put("iconFontPackage", null as String?)
            put("colorValue", -10453621)
            put("type", "expense")
            put("isSystem", 1)
            put("isEnabled", 1)
            put("sortOrder", 0)
        }
        val res = db.insert("categories", null, catValues)
        if (res != -1L) {
            return Pair(newId, "發票")
        }

        db.rawQuery("SELECT id, name FROM categories WHERE type = 'expense' LIMIT 1", null).use { cursor ->
            if (cursor.moveToFirst()) {
                val id = cursor.getString(0)
                val name = cursor.getString(1) ?: "支出"
                return Pair(id, name)
            }
        }

        return Pair("default_invoice", "發票")
    }
}
