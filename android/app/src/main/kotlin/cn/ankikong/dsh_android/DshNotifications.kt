package cn.ankikong.dsh_android

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.provider.Settings

object DshNotifications {
    const val KEEPALIVE_CHANNEL = "dsh_keepalive"
    const val KEEPALIVE_ID = 4101
    const val EXTRA_SESSION_ID = "cn.ankikong.dsh_android.SESSION_ID"

    /**
     * 单个提醒通道：默认响铃 + 震动。声音/震动/重要性由用户在系统通知设置里调整；
     * 通道创建后行为归系统所有，App 不再按条修改。
     *
     * 带版本号的 id 是故意的：旧实现用过 dsh_alerts 和 dsh_alert_*，通道的行为
     * 一旦创建就被系统锁住，换 id 才能保证新默认值（响铃+震动）真正生效。
     */
    private const val ALERT_CHANNEL = "dsh_alerts_v3"

    /** 旧实现的通道：v1.0.1 的 dsh_alerts，以及四方式版本建的四个 profile 通道。 */
    private const val LEGACY_ALERT_GROUP = "dsh_alert_group"
    private val LEGACY_ALERT_CHANNELS = listOf(
        "dsh_alerts",
        "dsh_alert_sound_vibrate",
        "dsh_alert_sound",
        "dsh_alert_vibrate",
        "dsh_alert_silent",
    )

    private val VIBRATION_PATTERN = longArrayOf(0, 250, 200, 250)
    private val notificationAudioAttributes: AudioAttributes =
        AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_NOTIFICATION)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()

    /** App 启动时调用：清掉旧通道并确保提醒通道存在，系统设置里能提前看到并调整。 */
    fun prepareChannels(context: Context) {
        val manager = context.getSystemService(NotificationManager::class.java)
        manager.deleteNotificationChannelGroup(LEGACY_ALERT_GROUP)
        LEGACY_ALERT_CHANNELS.forEach { manager.deleteNotificationChannel(it) }
        ensureAlertChannel(context)
    }

    fun ensureKeepAliveChannel(context: Context) {
        val manager = context.getSystemService(NotificationManager::class.java)
        if (manager.getNotificationChannel(KEEPALIVE_CHANNEL) != null) return
        manager.createNotificationChannel(
            NotificationChannel(
                KEEPALIVE_CHANNEL,
                "DSH 保活",
                NotificationManager.IMPORTANCE_LOW,
            ).apply {
                description = "保持远程 DSH 连接"
                setShowBadge(false)
            },
        )
    }

    fun contentIntent(
        context: Context,
        sessionId: String? = null,
        requestCode: Int = 0,
    ): PendingIntent {
        val intent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
            if (sessionId != null) putExtra(EXTRA_SESSION_ID, sessionId)
        }
        return PendingIntent.getActivity(
            context,
            requestCode,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    fun alert(
        context: Context,
        id: Int,
        title: String,
        body: String,
        sessionId: String?,
    ) {
        val manager = context.getSystemService(NotificationManager::class.java)
        if (!manager.areNotificationsEnabled()) return
        ensureAlertChannel(context)
        val builder = Notification.Builder(context, ALERT_CHANNEL)
            .setSmallIcon(R.drawable.ic_stat_dsh)
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(Notification.BigTextStyle().bigText(body))
            .setAutoCancel(true)
            .setContentIntent(contentIntent(context, sessionId, id))
        manager.notify(id, builder.build())
    }

    private fun ensureAlertChannel(context: Context) {
        val manager = context.getSystemService(NotificationManager::class.java)
        if (manager.getNotificationChannel(ALERT_CHANNEL) != null) return
        val channel = NotificationChannel(
            ALERT_CHANNEL,
            "DSH 提醒",
            NotificationManager.IMPORTANCE_HIGH,
        ).apply {
            description = "工具确认、提问和会话失败提醒"
            setShowBadge(true)
            setSound(
                Settings.System.DEFAULT_NOTIFICATION_URI,
                notificationAudioAttributes,
            )
            enableVibration(true)
            setVibrationPattern(VIBRATION_PATTERN)
        }
        manager.createNotificationChannel(channel)
    }
}
