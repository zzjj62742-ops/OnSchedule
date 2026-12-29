package com.onschedule.onschedule

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.media.RingtoneManager
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager

class AlarmRingService : Service() {
    private var mediaPlayer: MediaPlayer? = null
    private var vibrator: Vibrator? = null
    private val handler = Handler(Looper.getMainLooper())
    private var autoStopRunnable: Runnable? = null
    private var currentAlarmId: String = ""
    private var currentTitle: String = "如期闹钟"

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val action = intent?.action ?: ACTION_START
        when (action) {
            ACTION_DISMISS -> {
                stopRingingAndFinish()
                return START_NOT_STICKY
            }
            ACTION_SNOOZE_5 -> {
                snoozeAndFinish(5)
                return START_NOT_STICKY
            }
            ACTION_SNOOZE_10 -> {
                snoozeAndFinish(10)
                return START_NOT_STICKY
            }
            ACTION_START, ACTION_TEST -> {
                currentAlarmId = intent?.getStringExtra(BuiltInAlarmReceiver.EXTRA_ALARM_ID).orEmpty()
                currentTitle = intent?.getStringExtra(BuiltInAlarmReceiver.EXTRA_TITLE).orEmpty().ifBlank {
                    if (action == ACTION_TEST) "测试闹钟 · 响铃正常" else "如期闹钟"
                }
                val fullScreen = intent?.getBooleanExtra(EXTRA_FULLSCREEN, true) ?: true
                startRinging(fullScreen, isTest = action == ACTION_TEST)
            }
        }
        return START_NOT_STICKY
    }

    private fun startRinging(fullScreen: Boolean, isTest: Boolean) {
        stopMedia()
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        ensureChannel(nm)

        val ringIntent = Intent(this, AlarmRingActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            putExtra(BuiltInAlarmReceiver.EXTRA_ALARM_ID, currentAlarmId)
            putExtra(BuiltInAlarmReceiver.EXTRA_TITLE, currentTitle)
            putExtra(BuiltInAlarmReceiver.EXTRA_IS_TEST, isTest)
        }
        val ringPi = PendingIntent.getActivity(
            this,
            91001,
            ringIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val dismissPi = serviceActionPi(ACTION_DISMISS, 91002)
        val snooze5Pi = serviceActionPi(ACTION_SNOOZE_5, 91003)
        val snooze10Pi = serviceActionPi(ACTION_SNOOZE_10, 91004)

        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }
        builder
            .setSmallIcon(applicationInfo.icon)
            .setContentTitle(if (isTest) "如期清单 · 测试闹钟" else "如期清单 · 闹钟")
            .setContentText(currentTitle)
            .setCategory(Notification.CATEGORY_ALARM)
            .setOngoing(true)
            .setAutoCancel(false)
            .setContentIntent(ringPi)
            .addAction(Notification.Action.Builder(null, "关闭", dismissPi).build())
            .addAction(Notification.Action.Builder(null, "稍后5分", snooze5Pi).build())
            .addAction(Notification.Action.Builder(null, "稍后10分", snooze10Pi).build())

        if (fullScreen) {
            builder.setFullScreenIntent(ringPi, true)
        }

        val notification = builder.build()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            startForeground(
                RING_NOTIFICATION_ID,
                notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK,
            )
        } else {
            startForeground(RING_NOTIFICATION_ID, notification)
        }

        playDefaultAlarmRingtone()
        startVibration()

        if (fullScreen) {
            try {
                startActivity(ringIntent)
            } catch (_: Exception) {}
        }

        autoStopRunnable?.let { handler.removeCallbacks(it) }
        val autoStop = Runnable { stopRingingAndFinish() }
        autoStopRunnable = autoStop
        handler.postDelayed(autoStop, 5 * 60 * 1000L)
    }

    private fun serviceActionPi(actionName: String, requestCode: Int): PendingIntent {
        val intent = Intent(this, AlarmRingService::class.java).apply {
            action = actionName
            putExtra(BuiltInAlarmReceiver.EXTRA_ALARM_ID, currentAlarmId)
            putExtra(BuiltInAlarmReceiver.EXTRA_TITLE, currentTitle)
        }
        return PendingIntent.getService(
            this,
            requestCode,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    private fun ensureChannel(nm: NotificationManager) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val existing = nm.getNotificationChannel(CHANNEL_ID)
        if (existing != null) return
        val channel = NotificationChannel(
            CHANNEL_ID,
            "如期内置闹钟",
            NotificationManager.IMPORTANCE_HIGH,
        ).apply {
            description = "用于如期清单内置闹钟响铃与全屏提醒"
            setSound(null, null)
            enableVibration(false)
            setBypassDnd(true)
            lockscreenVisibility = Notification.VISIBILITY_PUBLIC
        }
        nm.createNotificationChannel(channel)
    }

    private fun playDefaultAlarmRingtone() {
        val uris = listOfNotNull(
            RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM),
            RingtoneManager.getDefaultUri(RingtoneManager.TYPE_RINGTONE),
            RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION),
        )
        for (uri in uris) {
            try {
                val player = MediaPlayer().apply {
                    setAudioAttributes(
                        AudioAttributes.Builder()
                            .setUsage(AudioAttributes.USAGE_ALARM)
                            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                            .build(),
                    )
                    setDataSource(this@AlarmRingService, uri)
                    isLooping = true
                    prepare()
                    start()
                }
                mediaPlayer = player
                return
            } catch (_: Exception) {}
        }
    }

    private fun startVibration() {
        try {
            val v = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                val vm = getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as? VibratorManager
                vm?.defaultVibrator
            } else {
                @Suppress("DEPRECATION")
                getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
            } ?: return
            vibrator = v
            val pattern = longArrayOf(0, 700, 500)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                v.vibrate(VibrationEffect.createWaveform(pattern, 0))
            } else {
                @Suppress("DEPRECATION")
                v.vibrate(pattern, 0)
            }
        } catch (_: Exception) {}
    }

    private fun stopMedia() {
        autoStopRunnable?.let { handler.removeCallbacks(it) }
        autoStopRunnable = null
        try {
            mediaPlayer?.stop()
        } catch (_: Exception) {}
        try {
            mediaPlayer?.release()
        } catch (_: Exception) {}
        mediaPlayer = null
        try {
            vibrator?.cancel()
        } catch (_: Exception) {}
        vibrator = null
    }

    private fun snoozeAndFinish(minutes: Int) {
        if (currentAlarmId.isNotEmpty()) {
            val snoozeUntil = System.currentTimeMillis() + minutes * 60_000L
            BuiltInAlarmReceiver.markEntryStatus(this, currentAlarmId, "snoozed", snoozeUntil)
            BuiltInAlarmReceiver.scheduleSingle(this, currentAlarmId, currentTitle, snoozeUntil)
        }
        stopRingingAndFinish()
    }

    private fun stopRingingAndFinish() {
        stopMedia()
        val stopped = Intent(ACTION_ALARM_STOPPED).setPackage(packageName)
        sendBroadcast(stopped)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            stopForeground(STOP_FOREGROUND_REMOVE)
        } else {
            @Suppress("DEPRECATION")
            stopForeground(true)
        }
        stopSelf()
    }

    override fun onDestroy() {
        stopMedia()
        super.onDestroy()
    }

    companion object {
        const val CHANNEL_ID = "onschedule_builtin_alarm_ring_v1"
        const val RING_NOTIFICATION_ID = 0x7fff0001
        const val ACTION_START = "com.onschedule.onschedule.ALARM_START"
        const val ACTION_TEST = "com.onschedule.onschedule.ALARM_TEST"
        const val ACTION_DISMISS = "com.onschedule.onschedule.ALARM_DISMISS"
        const val ACTION_SNOOZE_5 = "com.onschedule.onschedule.ALARM_SNOOZE_5"
        const val ACTION_SNOOZE_10 = "com.onschedule.onschedule.ALARM_SNOOZE_10"
        const val ACTION_ALARM_STOPPED = "com.onschedule.onschedule.ALARM_STOPPED"
        const val EXTRA_FULLSCREEN = "fullscreen_enabled"
    }
}
