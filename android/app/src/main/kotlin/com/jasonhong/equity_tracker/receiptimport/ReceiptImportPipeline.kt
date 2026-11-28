package com.jasonhong.equity_tracker.receiptimport

import android.content.Context
import android.content.Intent
import android.util.Log

class ReceiptImportPipeline private constructor(private val appContext: Context) {

    companion object {
        private const val TAG = "ReceiptImportPipeline"

        @Volatile
        private var instance: ReceiptImportPipeline? = null

        fun getInstance(context: Context): ReceiptImportPipeline {
            return instance ?: synchronized(this) {
                instance ?: ReceiptImportPipeline(context.applicationContext).also { instance = it }
            }
        }
    }

    private val parser = ReceiptIntentParser()
    private val dbWriter = ReceiptSqliteWriter()
    private val notifier = ReceiptImportNotifier()

    private var transactionListener: ((Long) -> Unit)? = null

    fun setTransactionListener(listener: ((Long) -> Unit)?) {
        synchronized(this) {
            transactionListener = listener
        }
    }

    /**
     * 處理外部收據進件 Intent (ACTION_VIEW 或 ACTION_SEND)
     */
    fun processIntent(intent: Intent): Boolean {
        try {
            val payload = parser.parse(intent)
            if (payload == null || payload.items.isEmpty()) {
                Log.w(TAG, "Failed to parse receipt payload or items were empty")
                return false
            }

            val result = dbWriter.insertReceipt(appContext, payload)
            if (result == null || result.insertedIds.isEmpty()) {
                Log.e(TAG, "Failed to batch insert receipt items into SQLite")
                return false
            }

            notifier.sendSuccessNotification(appContext, result)

            synchronized(this) {
                if (result.insertedIds.isNotEmpty()) {
                    transactionListener?.invoke(result.insertedIds.first())
                }
            }

            Log.i(TAG, "Receipt import pipeline completed successfully: ${result.count} items, merchant=${result.merchant}")
            return true
        } catch (e: Exception) {
            Log.e(TAG, "Unexpected error in ReceiptImportPipeline", e)
            return false
        }
    }

    /**
     * 處理來自 ContentProvider 的無頭批次收據匯入請求 (Protocol v2)。
     * 只要有實際新寫入的帳務，即由 EquityTracker 主動發送系統通知並刷新 UI。
     */
    fun processBatch(
        sourceApp: String,
        payloadsJson: String,
        forceInsert: Boolean = false
    ): ReceiptBatchImportResult {
        val parsedBatch = parser.parseBatchJson(payloadsJson).getOrElse { parseErr ->
            return ReceiptBatchImportResult(
                results = emptyList(),
                fatalError = "Invalid payloads_json: ${parseErr.message}"
            )
        }

        if (parsedBatch.isEmpty()) {
            return ReceiptBatchImportResult(results = emptyList())
        }

        val batchResult = dbWriter.insertReceiptsBatch(appContext, sourceApp, parsedBatch, forceInsert)
        val firstInsertedId = batchResult.firstInsertedId

        if (firstInsertedId != null && batchResult.importedReceiptCount > 0) {
            notifier.sendBatchSuccessNotification(appContext, batchResult)

            synchronized(this) {
                transactionListener?.invoke(firstInsertedId)
            }
        }

        Log.i(
            TAG,
            "Batch receipt import completed: source=$sourceApp, total=${batchResult.results.size}, imported=${batchResult.importedReceiptCount}"
        )
        return batchResult
    }
}
