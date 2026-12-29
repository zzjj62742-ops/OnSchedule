package com.onschedule.onschedule

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import org.json.JSONArray
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale

class BuiltInAlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val action = intent.action
        when (action) {
            ACTION_FIRE_ALARM -> {
                val alarmId = intent.getStringExtra(EXTRA_ALARM_ID).orEmpty()
                val title = intent.getStringExtra(EXTRA_TITLE).orEmpty().ifBlank { "如期闹钟" }
                val isTest = intent.getBooleanExtra(EXTRA_IS_TEST, false)
                if (!isTest && alarmId.isNotEmpty()) {
                    markEntryStatus(context, alarmId, "fired", null)
                }
                val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
                val fullScreen = prefs.getBoolean(KEY_FULLSCREEN, true)
                val svcIntent = Intent(context, AlarmRingService::class.java).apply {
                    this.action = if (isTest) AlarmRingService.ACTION_TEST else AlarmRingService.ACTION_START
                    putExtra(EXTRA_ALARM_ID, alarmId)
                    putExtra(EXTRA_TITLE, title)
                    putExtra(AlarmRingService.EXTRA_FULLSCREEN, fullScreen)
                }
                try {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                        context.startForegroundService(svcIntent)
                    } else {
                        context.startService(svcIntent)
                    }
                } catch (_: Exception) {}
            }
            ACTION_MIDNIGHT_REFRESH,
            Intent.ACTION_BOOT_COMPLETED,
            Intent.ACTION_MY_PACKAGE_REPLACED,
            Intent.ACTION_TIME_CHANGED,
            Intent.ACTION_TIMEZONE_CHANGED,
            -> {
                reconcileStoredWindow(context)
            }
        }
    }

    companion object {
        const val PREFS = "built_in_alarms"
        const val KEY_ENTRIES = "entries"
        const val KEY_FULLSCREEN = "fullscreen"
        const val KEY_LAST_SUMMARY = "last_summary"

        const val ACTION_FIRE_ALARM = "com.onschedule.onschedule.ACTION_FIRE_ALARM"
        const val ACTION_MIDNIGHT_REFRESH = "com.onschedule.onschedule.ACTION_MIDNIGHT_REFRESH"
        const val EXTRA_ALARM_ID = "alarm_id"
        const val EXTRA_TITLE = "alarm_title"
        const val EXTRA_IS_TEST = "alarm_is_test"
        private const val MIDNIGHT_REQUEST_CODE = 29999

        fun requestCodeFor(id: String): Int =
            30000 + ((id.hashCode() and 0x7fffffff) % 60000)

        fun canScheduleExactAlarms(context: Context): Boolean {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return true
            val am = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return false
            return am.canScheduleExactAlarms()
        }

        private fun dateKey(ms: Long): String =
            SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date(ms))

        private fun allowedDates(): Set<String> {
            val cal = Calendar.getInstance()
            val today = dateKey(cal.timeInMillis)
            cal.add(Calendar.DAY_OF_YEAR, 1)
            val tomorrow = dateKey(cal.timeInMillis)
            return setOf(today, tomorrow)
        }

        private fun parseArray(raw: String?): JSONArray =
            try {
                if (raw.isNullOrEmpty()) JSONArray() else JSONArray(raw)
            } catch (_: Exception) {
                JSONArray()
            }

        private fun firePendingIntent(
            context: Context,
            id: String,
            title: String,
        ): PendingIntent {
            val intent = Intent(context, BuiltInAlarmReceiver::class.java).apply {
                action = ACTION_FIRE_ALARM
                putExtra(EXTRA_ALARM_ID, id)
                putExtra(EXTRA_TITLE, title)
            }
            return PendingIntent.getBroadcast(
                context,
                requestCodeFor(id),
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
        }

        fun cancelSingle(context: Context, id: String) {
            val am = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
            val pi = firePendingIntent(context, id, "")
            am.cancel(pi)
            pi.cancel()
        }

        fun scheduleSingle(
            context: Context,
            id: String,
            title: String,
            triggerAtMs: Long,
        ) {
            val am = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
            val firePi = firePendingIntent(context, id, title)
            am.cancel(firePi)
            if (triggerAtMs <= System.currentTimeMillis()) return

            val showIntent = Intent(context, MainActivity::class.java).apply {
                addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            }
            val showPi = PendingIntent.getActivity(
                context,
                requestCodeFor(id) + 100000,
                showIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )

            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP) {
                    val info = AlarmManager.AlarmClockInfo(triggerAtMs, showPi)
                    am.setAlarmClock(info, firePi)
                } else {
                    am.setExact(AlarmManager.RTC_WAKEUP, triggerAtMs, firePi)
                }
            } catch (_: SecurityException) {
                try {
                    am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAtMs, firePi)
                } catch (_: Exception) {}
            }
        }

        fun scheduleMidnightRefresh(context: Context) {
            val am = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
            val intent = Intent(context, BuiltInAlarmReceiver::class.java).apply {
                action = ACTION_MIDNIGHT_REFRESH
            }
            val pi = PendingIntent.getBroadcast(
                context,
                MIDNIGHT_REQUEST_CODE,
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            am.cancel(pi)
            val next = Calendar.getInstance().apply {
                add(Calendar.DAY_OF_YEAR, 1)
                set(Calendar.HOUR_OF_DAY, 0)
                set(Calendar.MINUTE, 0)
                set(Calendar.SECOND, 5)
                set(Calendar.MILLISECOND, 0)
            }
            try {
                if (canScheduleExactAlarms(context)) {
                    am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, next.timeInMillis, pi)
                } else {
                    am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, next.timeInMillis, pi)
                }
            } catch (_: SecurityException) {
                am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, next.timeInMillis, pi)
            }
        }

        fun markEntryStatus(
            context: Context,
            id: String,
            status: String,
            snoozeUntilMs: Long?,
        ) {
            val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            val arr = parseArray(prefs.getString(KEY_ENTRIES, "[]"))
            val out = JSONArray()
            for (i in 0 until arr.length()) {
                val obj = arr.optJSONObject(i) ?: continue
                if (obj.optString("id") == id) {
                    obj.put("status", status)
                    if (snoozeUntilMs != null) {
                        obj.put("snoozeUntilMs", snoozeUntilMs)
                    } else {
                        obj.remove("snoozeUntilMs")
                    }
                }
                out.put(obj)
            }
            prefs.edit().putString(KEY_ENTRIES, out.toString()).apply()
        }

        fun syncAll(
            context: Context,
            incomingEntries: JSONArray,
            fullScreenEnabled: Boolean,
        ): Boolean {
            val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            val previous = parseArray(prefs.getString(KEY_ENTRIES, "[]"))
            val prevIds = HashSet<String>()
            for (i in 0 until previous.length()) {
                val obj = previous.optJSONObject(i) ?: continue
                val id = obj.optString("id")
                if (id.isNotEmpty()) prevIds.add(id)
            }

            val now = System.currentTimeMillis()
            val validDates = allowedDates()
            val kept = JSONArray()
            val nextIds = HashSet<String>()
            var scheduledCount = 0
            var cancelledCount = 0

            for (i in 0 until incomingEntries.length()) {
                val obj = incomingEntries.optJSONObject(i) ?: continue
                val id = obj.optString("id")
                val date = obj.optString("date")
                if (id.isEmpty() || !validDates.contains(date)) {
                    if (id.isNotEmpty()) {
                        cancelSingle(context, id)
                        cancelledCount++
                    }
                    continue
                }
                nextIds.add(id)
                val title = obj.optString("title")
                val status = obj.optString("status", "scheduled")
                val triggerAtMs = obj.optLong("triggerAtMs", 0L)
                val snoozeUntilMs = if (obj.has("snoozeUntilMs")) obj.optLong("snoozeUntilMs", 0L) else 0L

                if (status == "snoozed" && snoozeUntilMs > now) {
                    scheduleSingle(context, id, title, snoozeUntilMs)
                    scheduledCount++
                } else if (status == "scheduled" && triggerAtMs > now) {
                    scheduleSingle(context, id, title, triggerAtMs)
                    scheduledCount++
                } else {
                    cancelSingle(context, id)
                    obj.put("status", "fired")
                    obj.remove("snoozeUntilMs")
                }
                kept.put(obj)
            }

            for (oldId in prevIds) {
                if (!nextIds.contains(oldId)) {
                    cancelSingle(context, oldId)
                    cancelledCount++
                }
            }

            val summary = "已生效 $scheduledCount 个 · 已清理 $cancelledCount 个"
            prefs.edit()
                .putString(KEY_ENTRIES, kept.toString())
                .putBoolean(KEY_FULLSCREEN, fullScreenEnabled)
                .putString(KEY_LAST_SUMMARY, summary)
                .apply()

            scheduleMidnightRefresh(context)
            return canScheduleExactAlarms(context)
        }

        fun reconcileStoredWindow(context: Context) {
            val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            val raw = parseArray(prefs.getString(KEY_ENTRIES, "[]"))
            val fullScreen = prefs.getBoolean(KEY_FULLSCREEN, true)
            syncAll(context, raw, fullScreen)
        }
    }
}
