package com.jasonhong.equity_tracker.paymentcapture

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import androidx.core.app.NotificationCompat
import com.jasonhong.equity_tracker.MainActivity
import com.jasonhong.equity_tracker.R
import com.jasonhong.equity_tracker.currency.CurrencySpec

class CaptureNotifier {

    companion object {
        const val CHANNEL_ID = "payment_capture_channel"
        const val EXTRA_EDIT_TX_ID = "payment_capture_edit_tx_id"
    }

    fun sendCapturedNotification(context: Context, expense: InsertedExpense) {
        val notificationManager =
            context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                CHANNEL_ID,
                "Payment Capture",
                NotificationManager.IMPORTANCE_HIGH
            ).apply {
                description = "Alerts when card or wallet notifications are auto-logged"
                enableVibration(true)
            }
            notificationManager.createNotificationChannel(channel)
        }

        val intent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or
                Intent.FLAG_ACTIVITY_SINGLE_TOP or
                Intent.FLAG_ACTIVITY_CLEAR_TOP
            putExtra(EXTRA_EDIT_TX_ID, expense.id)
        }

        val pendingIntent = PendingIntent.getActivity(
            context,
            expense.id.toInt(),
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val formattedAmount = CurrencySpec.formatMinorUnits(expense.amountMinor, expense.currencyCode)
        val title = "Captured · ${expense.title}"
        val body = "[${expense.categoryName}] -$formattedAmount"

        val notification = NotificationCompat.Builder(context, CHANNEL_ID)
            .setSmallIcon(R.mipmap.launcher_icon)
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(NotificationCompat.BigTextStyle().bigText(body))
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setAutoCancel(true)
            .setContentIntent(pendingIntent)
            .build()

        notificationManager.notify(expense.id.toInt(), notification)
    }
}
