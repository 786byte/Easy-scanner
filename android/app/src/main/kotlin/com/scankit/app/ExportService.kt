package com.scankit.app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import android.os.PowerManager

/**
 * Keeps a long PDF-to-text conversion running when the screen turns off or
 * the app goes to the background: a foreground service (with a progress
 * notification and a Cancel action) plus a partial wake lock.
 * The conversion itself runs in Dart; this service only keeps the process
 * alive and shows progress.
 */
class ExportService : Service() {
    companion object {
        const val CHANNEL = "pdf_text_export"
        const val ONGOING_ID = 4201
        const val DONE_ID = 4202
        const val ACTION_CANCEL = "com.scankit.app.EXPORT_CANCEL"
        const val EXTRA_TITLE = "title"
        const val EXTRA_TEXT = "text"
        const val EXTRA_CANCEL_LABEL = "cancel"

        /** Set by MainActivity: forwards "Cancel" taps to Dart. */
        var onCancel: (() -> Unit)? = null

        private var current: ExportService? = null

        fun update(title: String, text: String, progress: Int, max: Int) {
            current?.post(title, text, progress, max)
        }

        fun isRunning() = current != null

        fun createChannel(ctx: Context) {
            if (Build.VERSION.SDK_INT < 26) return
            val nm = ctx.getSystemService(NotificationManager::class.java)
            if (nm.getNotificationChannel(CHANNEL) == null) {
                nm.createNotificationChannel(
                    NotificationChannel(
                        CHANNEL,
                        "PDF to text",
                        NotificationManager.IMPORTANCE_LOW,
                    ).apply { setShowBadge(false) },
                )
            }
        }

        fun builder(ctx: Context): Notification.Builder {
            createChannel(ctx)
            @Suppress("DEPRECATION")
            val b = if (Build.VERSION.SDK_INT >= 26) {
                Notification.Builder(ctx, CHANNEL)
            } else {
                Notification.Builder(ctx)
            }
            val open = ctx.packageManager.getLaunchIntentForPackage(ctx.packageName)
                ?.addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP)
            if (open != null) {
                b.setContentIntent(
                    PendingIntent.getActivity(
                        ctx, 0, open,
                        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
                    ),
                )
            }
            return b.setSmallIcon(R.drawable.ic_launcher_foreground)
        }

        /** A final "done" notification after the service stopped. */
        fun notifyDone(ctx: Context, title: String, text: String) {
            val n = builder(ctx)
                .setContentTitle(title)
                .setContentText(text)
                .setStyle(Notification.BigTextStyle().bigText(text))
                .setAutoCancel(true)
                .build()
            try {
                ctx.getSystemService(NotificationManager::class.java).notify(DONE_ID, n)
            } catch (_: SecurityException) {
                // Notification permission denied: nothing to show.
            }
        }
    }

    private var wakeLock: PowerManager.WakeLock? = null
    private var title = ""
    private var cancelLabel = "Cancel"

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_CANCEL) {
            onCancel?.invoke()
            return START_NOT_STICKY
        }
        title = intent?.getStringExtra(EXTRA_TITLE) ?: "ScanKit"
        cancelLabel = intent?.getStringExtra(EXTRA_CANCEL_LABEL) ?: "Cancel"
        val text = intent?.getStringExtra(EXTRA_TEXT) ?: ""
        val n = build(title, text, 0, 0)
        if (Build.VERSION.SDK_INT >= 29) {
            startForeground(ONGOING_ID, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC)
        } else {
            startForeground(ONGOING_ID, n)
        }
        current = this
        if (wakeLock == null) {
            val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
            wakeLock = pm.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "ScanKit:pdfText").apply {
                setReferenceCounted(false)
                acquire(6 * 60 * 60 * 1000L) // safety timeout
            }
        }
        return START_NOT_STICKY
    }

    private fun build(title: String, text: String, progress: Int, max: Int): Notification {
        val cancel = PendingIntent.getService(
            this, 1,
            Intent(this, ExportService::class.java).setAction(ACTION_CANCEL),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        @Suppress("DEPRECATION")
        return builder(this)
            .setContentTitle(title)
            .setContentText(text)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setProgress(max, progress, max == 0)
            .addAction(Notification.Action.Builder(null, cancelLabel, cancel).build())
            .build()
    }

    fun post(title: String, text: String, progress: Int, max: Int) {
        try {
            getSystemService(NotificationManager::class.java)
                .notify(ONGOING_ID, build(title, text, progress, max))
        } catch (_: SecurityException) {
        }
    }

    /** Android 15+: data-sync services have a daily time limit. */
    override fun onTimeout(startId: Int, fgsType: Int) {
        onCancel?.invoke()
        stopSelf()
    }

    override fun onDestroy() {
        current = null
        wakeLock?.let { if (it.isHeld) it.release() }
        wakeLock = null
        super.onDestroy()
    }
}
