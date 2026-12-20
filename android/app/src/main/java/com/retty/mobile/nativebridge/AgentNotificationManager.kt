package com.retty.mobile.nativebridge

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.content.ContextCompat
import com.retty.mobile.MainActivity
import com.retty.mobile.R
import com.retty.mobile.ui.AppLanguage
import com.retty.mobile.ui.L10n

/**
 * Local notification dispatcher for AI Agent `blocked` / `done` / `error` transitions.
 * Tapping a notification opens [MainActivity] and jumps straight to the target pane.
 */
object AgentNotificationManager {
    const val CHANNEL_ID = "retty_agent_activity"
    const val EXTRA_HOST_ID = "retty_notify_host_id"
    const val EXTRA_SESSION_ID = "retty_notify_session_id"
    const val EXTRA_WINDOW_ID = "retty_notify_window_id"
    const val EXTRA_BLOCK_ID = "retty_notify_block_id"

    private const val DEDUPE_WINDOW_MS = 15_000L
    private val recentDispatches = java.util.concurrent.ConcurrentHashMap<String, Long>()

    fun hasPermission(context: Context): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return true
        return ContextCompat.checkSelfPermission(
            context,
            Manifest.permission.POST_NOTIFICATIONS,
        ) == PackageManager.PERMISSION_GRANTED
    }

    fun ensureChannel(context: Context, lang: AppLanguage) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager ?: return
        val channel = NotificationChannel(
            CHANNEL_ID,
            L10n.tr("notify.channel_name", lang),
            NotificationManager.IMPORTANCE_HIGH,
        ).apply {
            enableVibration(true)
            setShowBadge(true)
        }
        nm.createNotificationChannel(channel)
    }

    fun postAgentNotification(
        context: Context,
        hostId: String,
        sessionId: String,
        windowId: String,
        blockId: String,
        agentName: String,
        state: String,
        sessionLabel: String,
        paneTitle: String,
        statusTitle: String?,
        statusMsg: String?,
        lang: AppLanguage,
    ) {
        if (!hasPermission(context)) return
        val now = android.os.SystemClock.elapsedRealtime()
        val dedupeKey = "$blockId|$state|${statusMsg.orEmpty()}"
        recentDispatches.entries.removeIf { now - it.value >= DEDUPE_WINDOW_MS }
        val prevTs = recentDispatches.putIfAbsent(dedupeKey, now)
        if (prevTs != null && now - prevTs < DEDUPE_WINDOW_MS) return
        recentDispatches[dedupeKey] = now

        ensureChannel(context, lang)
        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager ?: return

        val titleKey = when (state) {
            "blocked" -> "notify.agent_blocked_title"
            "error" -> "notify.agent_error_title"
            else -> "notify.agent_done_title"
        }
        val title = L10n.fmt(titleKey, lang, agentName)
        val primaryLine = buildString {
            if (sessionLabel.isNotBlank()) {
                append(sessionLabel)
                append(" · ")
            }
            append(statusTitle?.takeIf { it.isNotBlank() } ?: paneTitle)
        }
        val body = if (!statusMsg.isNullOrBlank()) {
            "$primaryLine\n$statusMsg"
        } else {
            primaryLine
        }

        val notifId = notificationId(blockId)
        val intent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
            putExtra(EXTRA_HOST_ID, hostId)
            putExtra(EXTRA_SESSION_ID, sessionId)
            putExtra(EXTRA_WINDOW_ID, windowId)
            putExtra(EXTRA_BLOCK_ID, blockId)
        }
        val pendingFlags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        val pendingIntent = PendingIntent.getActivity(context, notifId, intent, pendingFlags)

        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(context, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context)
        }

        val notification = builder
            .setSmallIcon(R.drawable.ic_stat_retty)
            .setContentTitle(title)
            .setContentText(primaryLine)
            .setStyle(Notification.BigTextStyle().bigText(body))
            .setAutoCancel(true)
            .setContentIntent(pendingIntent)
            .setCategory(Notification.CATEGORY_STATUS)
            .build()

        runCatching { nm.notify(notifId, notification) }
    }

    fun cancelForPane(context: Context, hostId: String, blockId: String) {
        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager ?: return
        runCatching { nm.cancel(notificationId(blockId)) }
        runCatching { nm.cancel(("retty-agent:$hostId:$blockId").hashCode()) }
    }

    private fun notificationId(blockId: String): Int =
        ("retty-agent:$blockId").hashCode()
}
