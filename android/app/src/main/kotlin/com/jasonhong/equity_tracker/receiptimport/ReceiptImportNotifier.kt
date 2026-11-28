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

class ReceiptImportNotifier {

    companion object {
        const val CHANNEL_ID = "receipt_import_channel"
        private const val NOTIFICATION_ID_BASE = 88000
    }

    fun sendSuccessNotification(context: Context, result: ReceiptImportResult) {
        val title = "自動記帳：${result.merchant}"
        val body = if (result.totalAmount > 0) {
            "已成功匯入 ${result.count} 筆收據帳務（NT\$${result.totalAmount}）"
        } else {
            "已成功匯入 ${result.count} 筆收據帳務"
        }
        postNotification(
            context = context,
            title = title,
            body = body,
            firstTxId = result.insertedIds.firstOrNull()
        )
    }

    fun sendBatchSuccessNotification(context: Context, batchResult: ReceiptBatchImportResult) {
        val importedItems = batchResult.results.filter { it.status == ReceiptItemImportStatus.IMPORTED }
        if (importedItems.isEmpty()) return

        if (importedItems.size == 1) {
            val single = importedItems.first()
            sendSuccessNotification(
                context = context,
                result = ReceiptImportResult(
                    count = single.insertedCount,
                    merchant = single.merchant.ifBlank { "收據消費" },
                    totalAmount = single.totalAmount,
                    insertedIds = single.insertedIds
                )
            )
            return
        }

        val totalAmount = batchResult.totalImportedAmount
        val title = "自動記帳完成"
        val body = "已匯入 ${batchResult.importedReceiptCount} 張收據，共 ${batchResult.totalInsertedTransactions} 筆帳務（NT\$$totalAmount）"
        postNotification(
            context = context,
            title = title,
            body = body,
            firstTxId = batchResult.firstInsertedId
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

        val notificationId = (NOTIFICATION_ID_BASE + (System.currentTimeMillis() % 10000)).toInt()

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
