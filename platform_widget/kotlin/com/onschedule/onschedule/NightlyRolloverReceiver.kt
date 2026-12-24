package com.onschedule.onschedule

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.AlarmClock
import android.provider.Settings
import org.json.JSONArray
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Locale

class NightlyRolloverReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val action = intent.action
        if (action == Intent.ACTION_BOOT_COMPLETED || action == Intent.ACTION_MY_PACKAGE_REPLACED) {
            scheduleNext(context)
            return
        }

        // Always re-arm the next day first so the chain never breaks.
        scheduleNext(context)

        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        if (!prefs.getBoolean(KEY_ENABLED, true)) return

        val tasks = parseArray(prefs.getString(KEY_TASKS, "[]"))
        val existing = parseArray(prefs.getString(KEY_MANAGED, "[]"))

        val tomorrowCal = Calendar.getInstance().apply { add(Calendar.DAY_OF_YEAR, 1) }
        val fmt = SimpleDateFormat("yyyy-MM-dd", Locale.US)
        val tomorrowKey = fmt.format(tomorrowCal.time)
        val todayKey = fmt.format(Calendar.getInstance().time)

        val desired = LinkedHashMap<String, JSONObject>()
        for (i in 0 until tasks.length()) {
            val obj = tasks.optJSONObject(i) ?: continue
            if (obj.optString("date") != tomorrowKey) continue
            desired[identityOf(obj)] = obj
        }

        val keep = ArrayList<JSONObject>()
        val keptKeys = HashSet<String>()
        val toDismiss = ArrayList<JSONObject>()
        for (i in 0 until existing.length()) {
            val obj = existing.optJSONObject(i) ?: continue
            val key = identityOf(obj)
            if (obj.optString("date") == tomorrowKey && desired.containsKey(key)) {
                if (keptKeys.add(key)) keep.add(obj)
            } else {
                toDismiss.add(obj)
            }
        }

        val toSet = ArrayList<JSONObject>()
        for ((key, obj) in desired) {
            if (!keptKeys.contains(key)) toSet.add(obj)
        }
        toSet.sortWith(compareBy({ it.optInt("hour") * 60 + it.optInt("minute") }, { it.optString("message") }))

        if (toDismiss.isEmpty() && toSet.isEmpty()) {
            prefs.edit()
                .putString(KEY_LAST_DATE, todayKey)
                .putString(KEY_LAST_SUMMARY, "明日无新增闹钟（保留 ${keep.size} 个）")
                .apply()
            return
        }

        val canLaunchBg = Build.VERSION.SDK_INT < Build.VERSION_CODES.Q || Settings.canDrawOverlays(context)
        if (!canLaunchBg) {
            val summary = "后台弹出权限未开启，请点此同步明日系统闹钟（待清理 ${toDismiss.size} 个 / 新设 ${toSet.size} 个）"
            prefs.edit().putString(KEY_LAST_SUMMARY, summary).apply()
            postNotice(context, "待同步明日系统闹钟", summary, openRollover = true)
            return
        }

        val pending = goAsync()
        val handler = Handler(Looper.getMainLooper())
        val nextManaged = ArrayList<JSONObject>(keep)
        var dismissed = 0
        var created = 0
        var failed = 0

        data class Op(val isSet: Boolean, val obj: JSONObject)
        val ops = ArrayList<Op>()
        for (old in toDismiss) ops.add(Op(false, old))
        for (item in toSet) ops.add(Op(true, item))

        fun runAt(index: Int) {
            if (index >= ops.size) {
                try {
                    val out = JSONArray()
                    for (m in nextManaged) out.put(m)
                    val summary = if (failed == 0) {
                        "已自动清理 $dismissed 个旧闹钟，新设 $created 个明日闹钟（保留 ${keep.size} 个）"
                    } else {
                        "已清理 $dismissed 个，新设 $created 个，$failed 个被系统拦截，点此重试"
                    }
                    prefs.edit()
                        .putString(KEY_MANAGED, out.toString())
                        .putString(KEY_LAST_DATE, todayKey)
                        .putString(KEY_LAST_SUMMARY, summary)
                        .apply()
                    postNotice(
                        context,
                        if (failed == 0) "明日系统闹钟已自动同步" else "部分闹钟未能自动同步",
                        summary,
                        openRollover = failed > 0,
                    )
                } finally {
                    pending.finish()
                }
                return
            }

            val op = ops[index]
            val msg = op.obj.optString("message").trim().take(120)
            var ok = false
            try {
                if (op.isSet) {
                    val hour = op.obj.optInt("hour", -1)
                    val minute = op.obj.optInt("minute", -1)
                    if (hour in 0..23 && minute in 0..59) {
                        val setIntent = Intent(AlarmClock.ACTION_SET_ALARM).apply {
                            putExtra(AlarmClock.EXTRA_HOUR, hour)
                            putExtra(AlarmClock.EXTRA_MINUTES, minute)
                            if (msg.isNotEmpty()) putExtra(AlarmClock.EXTRA_MESSAGE, msg)
                            putExtra(AlarmClock.EXTRA_SKIP_UI, true)
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        if (setIntent.resolveActivity(context.packageManager) != null) {
                            context.startActivity(setIntent)
                            ok = true
                        }
                    }
                } else if (msg.isNotEmpty()) {
                    val dismissIntent = Intent(AlarmClock.ACTION_DISMISS_ALARM).apply {
                        putExtra(AlarmClock.EXTRA_ALARM_SEARCH_MODE, AlarmClock.ALARM_SEARCH_MODE_LABEL)
                        putExtra(AlarmClock.EXTRA_MESSAGE, msg)
                        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    }
                    if (dismissIntent.resolveActivity(context.packageManager) != null) {
                        context.startActivity(dismissIntent)
                        ok = true
                    }
                }
            } catch (_: Exception) {
                ok = false
            }

            if (op.isSet) {
                if (ok) {
                    created++
                    nextManaged.add(op.obj)
                } else {
                    failed++
                }
            } else {
                if (ok) {
                    dismissed++
                } else {
                    nextManaged.add(op.obj)
                    failed++
                }
            }

            handler.postDelayed({ runAt(index + 1) }, 450L)
        }

        runAt(0)
    }

    companion object {
        const val PREFS = "nightly_rollover"
        const val KEY_ENABLED = "enabled"
        const val KEY_HOUR = "hour"
        const val KEY_MINUTE = "minute"
        const val KEY_TASKS = "tasks"
        const val KEY_MANAGED = "managed"
        const val KEY_LAST_DATE = "last_date"
        const val KEY_LAST_SUMMARY = "last_summary"
        const val EXTRA_OPEN_ROLLOVER = "onschedule.open_rollover"
        private const val REQUEST_CODE = 20080
        private const val NOTICE_ID = 0x7ffffffe
        private const val CHANNEL_ID = "onschedule_rollover"

        private fun identityOf(obj: JSONObject): String =
            "${obj.optString("date")}|${obj.optInt("hour")}|${obj.optInt("minute")}|${obj.optString("message")}"

        private fun parseArray(raw: String?): JSONArray =
            try {
                if (raw.isNullOrEmpty()) JSONArray() else JSONArray(raw)
            } catch (_: Exception) {
                JSONArray()
            }

        private fun pendingIntent(context: Context): PendingIntent {
            val intent = Intent(context, NightlyRolloverReceiver::class.java)
            return PendingIntent.getBroadcast(
                context,
                REQUEST_CODE,
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
        }

        fun scheduleNext(context: Context) {
            val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            val manager = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
            val pi = pendingIntent(context)
            manager.cancel(pi)
            if (!prefs.getBoolean(KEY_ENABLED, true)) return

            val hour = prefs.getInt(KEY_HOUR, 20).coerceIn(0, 23)
            val minute = prefs.getInt(KEY_MINUTE, 0).coerceIn(0, 59)
            val target = Calendar.getInstance().apply {
                set(Calendar.HOUR_OF_DAY, hour)
                set(Calendar.MINUTE, minute)
                set(Calendar.SECOND, 0)
                set(Calendar.MILLISECOND, 0)
                if (timeInMillis <= System.currentTimeMillis()) {
                    add(Calendar.DAY_OF_YEAR, 1)
                }
            }

            try {
                val canExact = Build.VERSION.SDK_INT < Build.VERSION_CODES.S || manager.canScheduleExactAlarms()
                if (canExact) {
                    manager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, target.timeInMillis, pi)
                } else {
                    manager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, target.timeInMillis, pi)
                }
            } catch (_: SecurityException) {
                manager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, target.timeInMillis, pi)
            }
        }

        private fun postNotice(context: Context, title: String, body: String, openRollover: Boolean) {
            val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager ?: return
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val channel = NotificationChannel(
                    CHANNEL_ID,
                    "每晚闹钟同步",
                    NotificationManager.IMPORTANCE_HIGH,
                )
                nm.createNotificationChannel(channel)
            }
            val openIntent = Intent(context, MainActivity::class.java).apply {
                addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
                if (openRollover) putExtra(EXTRA_OPEN_ROLLOVER, true)
            }
            val contentPi = PendingIntent.getActivity(
                context,
                REQUEST_CODE + 1,
                openIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                Notification.Builder(context, CHANNEL_ID)
            } else {
                @Suppress("DEPRECATION")
                Notification.Builder(context)
            }
            val notice = builder
                .setSmallIcon(context.applicationInfo.icon)
                .setContentTitle(title)
                .setContentText(body)
                .setStyle(Notification.BigTextStyle().bigText(body))
                .setContentIntent(contentPi)
                .setAutoCancel(true)
                .build()
            try {
                nm.notify(NOTICE_ID, notice)
            } catch (_: SecurityException) {}
        }
    }
}
