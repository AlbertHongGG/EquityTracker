package com.jasonhong.equity_tracker.paymentcapture

import android.content.Context
import android.util.Log
import com.jasonhong.equity_tracker.currency.CurrencySpec

class PaymentCapturePipeline(
    private val appContext: Context,
    private val configStore: CaptureConfigStore,
    private val ruleEvaluator: RuleEvaluator,
    private val amountParser: AmountParser,
    private val deduplicator: MemoryDeduplicator,
    private val sqliteWriter: ExpenseSqliteWriter,
    private val notifier: CaptureNotifier
) {
    companion object {
        private const val TAG = "PaymentCapturePipeline"
    }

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

        if (!deduplicator.shouldProcessRaw(event.key)) {
            Log.d(TAG, "Ignored duplicate raw notification key: ${event.key}")
            return false
        }

        val config = configStore.load(appContext)
        if (!config.isEnabled) {
            Log.d(TAG, "Payment Capture is disabled. Skipping.")
            return false
        }

        val matchedRule = ruleEvaluator.evaluate(event, config.rules, config.globalKeywords)
        if (matchedRule == null) {
            Log.d(TAG, "Notification did not match any capture rule.")
            return false
        }

        val fullText = "${event.title} ${event.body}".trim()
        val parsedAmount = amountParser.parse(fullText) ?: return false

        val primaryCurrency = CurrencySpec.readPrimaryCurrencyCode(appContext)
        val resolvedCurrency = CurrencySpec.resolveOrDefault(
            parsedAmount.currencyCode ?: matchedRule.currencyCode,
            fallbackCode = primaryCurrency
        ).code

        val amountMinor = CurrencySpec.majorToMinorUnits(parsedAmount.amountMajor, resolvedCurrency)
        if (amountMinor <= 0L) return false

        if (!deduplicator.shouldProcessExpense(matchedRule.id, resolvedCurrency, amountMinor)) {
            Log.i(TAG, "Ignored duplicate expense: ${matchedRule.name} $resolvedCurrency $amountMinor")
            return false
        }

        val expense = CapturedExpense(
            ruleId = matchedRule.id,
            ruleName = matchedRule.name,
            transactionTitle = matchedRule.transactionTitle,
            currencyCode = resolvedCurrency,
            amountMinor = amountMinor,
            categoryId = matchedRule.categoryId,
            timestamp = event.timestamp,
            rawBody = if (event.body.isNotEmpty()) event.body else event.title
        )

        val persistentDedupKey = "${event.key}|${event.timestamp}"
        val inserted = sqliteWriter.insertExpense(
            context = appContext,
            expense = expense,
            defaultCategoryId = config.defaultCategoryId,
            dedupKey = persistentDedupKey
        )
        if (inserted == null) {
            Log.e(TAG, "Failed to persist captured expense: ${expense.transactionTitle}")
            return false
        }

        Log.i(
            TAG,
            "Captured expense id=${inserted.id}, title=${inserted.title}, currency=${inserted.currencyCode}, amountMinor=${inserted.amountMinor}"
        )

        if (config.notifyOnSuccess) {
            notifier.sendCapturedNotification(appContext, inserted)
        }

        synchronized(this) {
            transactionListener?.invoke(inserted.id)
        }

        return true
    }
}

object PaymentCaptureFactory {
    @Volatile
    private var pipeline: PaymentCapturePipeline? = null

    fun getPipeline(context: Context): PaymentCapturePipeline {
        return pipeline ?: synchronized(this) {
            pipeline ?: PaymentCapturePipeline(
                appContext = context.applicationContext,
                configStore = CaptureConfigStore(),
                ruleEvaluator = RuleEvaluator(),
                amountParser = AmountParser(),
                deduplicator = MemoryDeduplicator(),
                sqliteWriter = ExpenseSqliteWriter(),
                notifier = CaptureNotifier()
            ).also { pipeline = it }
        }
    }
}
