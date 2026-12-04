package com.jasonhong.equity_tracker.receiptimport

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import androidx.core.app.NotificationCompat
import com.jasonhong.equity_tracker.MainActivity
import com.jasonhong.equity_tracker.R
import com.jasonhong.equity_tracker.autobookkeeping.AutoBookkeepingNotifier
import com.jasonhong.equity_tracker.currency.CurrencySpec
import java.util.concurrent.atomic.AtomicInteger

class ReceiptImportNotifier {

    companion object {
        const val CHANNEL_ID = "receipt_import_channel"
        private const val NOTIFICATION_ID_BASE = 88000
        private val notificationIdSeq = AtomicInteger(0)
    }

    fun sendBatchSuccessNotification(context: Context, batchResult: ReceiptBatchImportResult) {
        val importedItems = batchResult.results.filter { it.status == ReceiptItemImportStatus.IMPORTED }
        if (importedItems.isEmpty()) return

        val (title, body, firstTxId) = if (importedItems.size == 1) {
            val single = importedItems.first()
            val merchant = single.merchant.ifBlank { "收據消費" }
            val singleBody = if (single.totalAmountMinor > 0) {
                val formatted = CurrencySpec.formatMinorUnits(single.totalAmountMinor, single.currencyCode)
                "已成功匯入 ${single.insertedCount} 筆收據帳務（$formatted）"
            } else {
                "已成功匯入 ${single.insertedCount} 筆收據帳務"
            }
            Triple("自動記帳：$merchant", singleBody, single.insertedIds.firstOrNull())
        } else {
            val totalsSummary = batchResult.importedTotalsByCurrency.entries.joinToString("、") { (code, minor) ->
                CurrencySpec.formatMinorUnits(minor, code)
            }
            val amountSuffix = if (totalsSummary.isNotEmpty()) "（$totalsSummary）" else ""
            val batchBody =
                "已匯入 ${batchResult.importedReceiptCount} 張收據，共 ${batchResult.totalInsertedTransactions} 筆帳務$amountSuffix"
            Triple("自動記帳完成", batchBody, batchResult.firstInsertedId)
        }

        postNotification(
            context = context,
            title = title,
            body = body,
            firstTxId = firstTxId
        )
    }

    private fun postNotification(
        context: Context,
        title: String,
        body: String,
        firstTxId: Long?
    ) {
        val notificationManager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                CHANNEL_ID,
                "收據自動記帳通知",
                NotificationManager.IMPORTANCE_HIGH
            ).apply {
                description = "外部收據匯入自動記帳完成時會發送此通知"
                enableVibration(true)
            }
            notificationManager.createNotificationChannel(channel)
        }

        val intent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
            if (firstTxId != null) {
                putExtra(AutoBookkeepingNotifier.EXTRA_EDIT_TX_ID, firstTxId)
            }
        }

        val notificationId = NOTIFICATION_ID_BASE + (notificationIdSeq.getAndIncrement() and 0x7FFF)

        val pendingIntent = PendingIntent.getActivity(
            context,
            notificationId,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val notification = NotificationCompat.Builder(context, CHANNEL_ID)
            .setSmallIcon(R.mipmap.launcher_icon)
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(NotificationCompat.BigTextStyle().bigText(body))
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setAutoCancel(true)
            .setContentIntent(pendingIntent)
            .build()

        notificationManager.notify(notificationId, notification)
    }
}
