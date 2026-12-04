package com.jasonhong.equity_tracker.autobookkeeping

import android.content.Context
import android.util.Log
import com.jasonhong.equity_tracker.currency.CurrencySpec

class AutoBookkeepingPipeline private constructor(private val appContext: Context) {

    companion object {
        private const val TAG = "AutoBookkeepingPipeline"

        @Volatile
        private var instance: AutoBookkeepingPipeline? = null

        fun getInstance(context: Context): AutoBookkeepingPipeline {
            return instance ?: synchronized(this) {
                instance ?: AutoBookkeepingPipeline(context.applicationContext).also { instance = it }
            }
        }
    }

    private val deduplicationGuard = DeduplicationGuard()
    private val configReader = AutoBookkeepingConfigReader()
    private val ruleMatcher = NotificationRuleMatcher()
    private val dbWriter = TransactionSqliteWriter()
    private val notifier = AutoBookkeepingNotifier()

    private var transactionListener: ((Long) -> Unit)? = null

    fun setTransactionListener(listener: ((Long) -> Unit)?) {
        synchronized(this) {
            transactionListener = listener
        }
    }

    fun processEvent(event: RawNotificationEvent): Boolean {
        if (event.packageName == appContext.packageName) {
            return false
        }

        val now = System.currentTimeMillis()
        if (!deduplicationGuard.shouldProcessRaw(event.key, now)) {
            Log.d(TAG, "Ignored duplicate notification raw key: ${event.key}")
            return false
        }

        val config = configReader.loadConfig(appContext)
        if (!config.isEnabled) {
            Log.d(TAG, "Auto-bookkeeping is disabled in settings. Skipping.")
            return false
        }

        val primaryCurrency = CurrencySpec.readPrimaryCurrencyCode(appContext)
        val expense = ruleMatcher.matchAndParse(event, config.rules, primaryCurrency)
        if (expense == null) {
            Log.d(TAG, "Notification did not match any auto-bookkeeping rules.")
            return false
        }

        if (!deduplicationGuard.shouldProcessExpense(expense.ruleId, expense.currencyCode, expense.amountMinor, now)) {
            Log.i(TAG, "Ignored duplicate expense: ${expense.ruleName} ${expense.currencyCode} ${expense.amountMinor}")
            return false
        }

        val persistentDedupKey = "${event.key}|${event.timestamp}"
        val result = dbWriter.insertExpense(
            context = appContext,
            expense = expense,
            defaultCategoryId = config.defaultCategoryId,
            dedupKey = persistentDedupKey
        )
        if (result == null) {
            Log.e(TAG, "Failed to insert transaction into SQLite: ${expense.transactionTitle}")
            return false
        }

        Log.i(TAG, "Auto-bookkeeping succeeded: id=${result.id}, title=${result.title}, currency=${result.currencyCode}, amountMinor=${result.amountMinor}")

        if (config.notifyOnSuccess) {
            notifier.sendSuccessNotification(appContext, result)
        }

        synchronized(this) {
            transactionListener?.invoke(result.id)
        }

        return true
    }
}
