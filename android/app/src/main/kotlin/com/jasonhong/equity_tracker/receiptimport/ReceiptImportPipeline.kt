package com.jasonhong.equity_tracker.receiptimport

import android.content.Context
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

    private val parser = ReceiptPayloadParser()
    private val dbWriter = ReceiptSqliteWriter()
    private val notifier = ReceiptImportNotifier()

    private var transactionListener: ((Long) -> Unit)? = null

    fun setTransactionListener(listener: ((Long) -> Unit)?) {
        synchronized(this) {
            transactionListener = listener
        }
    }

    /**
     * 處理來自 ContentProvider 的無頭批次收據匯入請求 (Protocol v3)。
     * 只要有實際新寫入的帳務，即由 EquityTracker 主動發送系統通知並刷新 UI。
     */
    fun processBatch(request: ReceiptImportRequest): ReceiptBatchImportResult {
        val parsedBatch = parser.parseBatchJson(request.payloadsJson).getOrElse { parseErr ->
            return ReceiptBatchImportResult(
                results = emptyList(),
                fatalError = "Invalid payloads_json: ${parseErr.message}"
            )
        }

        if (parsedBatch.isEmpty()) {
            return ReceiptBatchImportResult(results = emptyList())
        }

        val batchResult = dbWriter.insertReceiptsBatch(
            context = appContext,
            sourceApp = request.sourceApp,
            parsedItems = parsedBatch,
            mode = request.mode
        )
        val firstInsertedId = batchResult.firstInsertedId

        if (firstInsertedId != null && batchResult.importedReceiptCount > 0) {
            notifier.sendBatchSuccessNotification(appContext, batchResult)

            synchronized(this) {
                transactionListener?.invoke(firstInsertedId)
            }
        }

        Log.i(
            TAG,
            "Batch receipt import completed: source=${request.sourceApp}, mode=${request.mode}, total=${batchResult.results.size}, imported=${batchResult.importedReceiptCount}"
        )
        return batchResult
    }
}
