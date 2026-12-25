package com.onschedule.onschedule

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.provider.AlarmClock
import android.provider.Settings
import android.widget.RemoteViews
import org.json.JSONArray
import org.json.JSONObject
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel


private const val TASK = "onschedule.task"
class MainActivity : FlutterActivity() {
    private var channel: MethodChannel? = null

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        if (intent.getBooleanExtra(NightlyRolloverReceiver.EXTRA_OPEN_ROLLOVER, false)) {
            intent.removeExtra(NightlyRolloverReceiver.EXTRA_OPEN_ROLLOVER)
            channel?.invokeMethod("openRollover", null)
        }
        intent.getStringExtra(TASK)?.let { channel?.invokeMethod("openTask", it) }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "onschedule/widget")
        channel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "timezone" -> result.success(java.util.TimeZone.getDefault().id)
                "initialTask" -> {
                    result.success(intent.getStringExtra(TASK))
                    intent.removeExtra(TASK)
                }
                "initialRollover" -> {
                    val pending = intent.getBooleanExtra(NightlyRolloverReceiver.EXTRA_OPEN_ROLLOVER, false)
                    intent.removeExtra(NightlyRolloverReceiver.EXTRA_OPEN_ROLLOVER)
                    result.success(pending)
                }
                "canDrawOverlays" -> {
                    val ok = Build.VERSION.SDK_INT < Build.VERSION_CODES.M || Settings.canDrawOverlays(this)
                    result.success(ok)
                }
                "openOverlaySettings" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                        try {
                            val overlayIntent = Intent(
                                Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                                Uri.parse("package:$packageName"),
                            ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            startActivity(overlayIntent)
                            result.success(true)
                            return@setMethodCallHandler
                        } catch (_: Exception) {}
                    }
                    result.success(false)
                }
                "isIgnoringBatteryOptimizations" -> {
                    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) {
                        result.success(true)
                    } else {
                        val pm = getSystemService(Context.POWER_SERVICE) as? PowerManager
                        result.success(pm?.isIgnoringBatteryOptimizations(packageName) ?: false)
                    }
                }
                "requestIgnoreBatteryOptimizations" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                        try {
                            val batteryIntent = Intent(
                                Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS,
                                Uri.parse("package:$packageName"),
                            ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            startActivity(batteryIntent)
                            result.success(true)
                            return@setMethodCallHandler
                        } catch (_: Exception) {}
                        try {
                            val fallback = Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)
                                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            startActivity(fallback)
                            result.success(true)
                            return@setMethodCallHandler
                        } catch (_: Exception) {}
                    }
                    result.success(false)
                }
                "openAppDetailsSettings" -> {
                    try {
                        val detailsIntent = Intent(
                            Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                            Uri.parse("package:$packageName"),
                        ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        startActivity(detailsIntent)
                        result.success(true)
                    } catch (_: Exception) {
                        result.success(false)
                    }
                }
                "configureNightlyRollover" -> {
                    val prefs = getSharedPreferences(NightlyRolloverReceiver.PREFS, MODE_PRIVATE).edit()
                    prefs.putBoolean(NightlyRolloverReceiver.KEY_ENABLED, call.argument<Boolean>("enabled") ?: true)
                    prefs.putInt(NightlyRolloverReceiver.KEY_HOUR, call.argument<Int>("hour") ?: 20)
                    prefs.putInt(NightlyRolloverReceiver.KEY_MINUTE, call.argument<Int>("minute") ?: 0)
                    fun toJsonArray(raw: List<*>?): String {
                        val arr = JSONArray()
                        for (item in raw.orEmpty()) {
                            val map = item as? Map<*, *> ?: continue
                            val obj = JSONObject()
                            obj.put("taskId", map["taskId"] as? String ?: "")
                            obj.put("date", map["date"] as? String ?: "")
                            obj.put("hour", (map["hour"] as? Number)?.toInt() ?: 0)
                            obj.put("minute", (map["minute"] as? Number)?.toInt() ?: 0)
                            obj.put("message", map["message"] as? String ?: "")
                            arr.put(obj)
                        }
                        return arr.toString()
                    }
                    prefs.putString(NightlyRolloverReceiver.KEY_TASKS, toJsonArray(call.argument<List<*>>("tasks")))
                    if (call.argument<List<*>>("managed") != null) {
                        prefs.putString(NightlyRolloverReceiver.KEY_MANAGED, toJsonArray(call.argument<List<*>>("managed")))
                    }
                    prefs.apply()
                    NightlyRolloverReceiver.scheduleNext(this)
                    result.success(true)
                }
                "getNightlyRolloverStatus" -> {
                    val prefs = getSharedPreferences(NightlyRolloverReceiver.PREFS, MODE_PRIVATE)
                    val managedRaw = prefs.getString(NightlyRolloverReceiver.KEY_MANAGED, "[]") ?: "[]"
                    val list = ArrayList<Map<String, Any>>()
                    try {
                        val arr = JSONArray(managedRaw)
                        for (i in 0 until arr.length()) {
                            val o = arr.optJSONObject(i) ?: continue
                            list.add(
                                mapOf(
                                    "taskId" to o.optString("taskId"),
                                    "date" to o.optString("date"),
                                    "hour" to o.optInt("hour"),
                                    "minute" to o.optInt("minute"),
                                    "message" to o.optString("message"),
                                ),
                            )
                        }
                    } catch (_: Exception) {}
                    result.success(
                        mapOf(
                            "managed" to list,
                            "lastDate" to (prefs.getString(NightlyRolloverReceiver.KEY_LAST_DATE, null) ?: ""),
                            "lastSummary" to (prefs.getString(NightlyRolloverReceiver.KEY_LAST_SUMMARY, null) ?: ""),
                        ),
                    )
                }
                "refresh" -> {
                    val rows = call.argument<List<*>>("rows").orEmpty().take(4)
                    val prefs = getSharedPreferences("schedule", MODE_PRIVATE).edit()
                    prefs.putString("language", call.argument<String>("language"))
                    for (index in 0..3) {
                        val row = rows.getOrNull(index) as? Map<*, *>
                        prefs.putString("id$index", row?.get("id") as? String)
                        prefs.putString("title$index", row?.get("title") as? String)
                    }
                    prefs.remove("rows").apply()
                    val manager = AppWidgetManager.getInstance(this)
                    ScheduleWidget().onUpdate(this, manager,
                        manager.getAppWidgetIds(ComponentName(this, ScheduleWidget::class.java)))
                    result.success(null)
                }
                "setSystemAlarm" -> {
                    val hour = call.argument<Int>("hour")
                    val minute = call.argument<Int>("minute")
                    val message = call.argument<String>("message")?.trim().orEmpty()
                    val skipUi = call.argument<Boolean>("skipUi") ?: false
                    if (hour == null || minute == null || hour !in 0..23 || minute !in 0..59) {
                        result.success(mapOf("ok" to false, "error" to "Invalid alarm time"))
                        return@setMethodCallHandler
                    }
                    try {
                        val alarmIntent = Intent(AlarmClock.ACTION_SET_ALARM).apply {
                            putExtra(AlarmClock.EXTRA_HOUR, hour)
                            putExtra(AlarmClock.EXTRA_MINUTES, minute)
                            if (message.isNotEmpty()) {
                                putExtra(AlarmClock.EXTRA_MESSAGE, message.take(120))
                            }
                            putExtra(AlarmClock.EXTRA_SKIP_UI, skipUi)
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        if (alarmIntent.resolveActivity(packageManager) == null) {
                            result.success(mapOf("ok" to false, "error" to "No clock app available"))
                        } else {
                            startActivity(alarmIntent)
                            result.success(mapOf("ok" to true))
                        }
                    } catch (e: Exception) {
                        result.success(mapOf("ok" to false, "error" to (e.message ?: e.javaClass.simpleName)))
                    }
                }
                "dismissSystemAlarm" -> {
                    val message = call.argument<String>("message")?.trim().orEmpty()
                    if (message.isEmpty()) {
                        result.success(mapOf("ok" to false, "error" to "Empty alarm label"))
                        return@setMethodCallHandler
                    }
                    try {
                        val dismissIntent = Intent(AlarmClock.ACTION_DISMISS_ALARM).apply {
                            putExtra(
                                AlarmClock.EXTRA_ALARM_SEARCH_MODE,
                                AlarmClock.ALARM_SEARCH_MODE_LABEL,
                            )
                            putExtra(AlarmClock.EXTRA_MESSAGE, message.take(120))
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        if (dismissIntent.resolveActivity(packageManager) == null) {
                            result.success(mapOf("ok" to false, "error" to "No clock app available"))
                        } else {
                            startActivity(dismissIntent)
                            result.success(mapOf("ok" to true))
                        }
                    } catch (e: Exception) {
                        result.success(mapOf("ok" to false, "error" to (e.message ?: e.javaClass.simpleName)))
                    }
                }
                else -> result.notImplemented()
            }
        }
    }
}

class ScheduleWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        val view = RemoteViews(context.packageName, R.layout.schedule_card)
        val prefs = context.getSharedPreferences("schedule", Context.MODE_PRIVATE)
        val zh = prefs.getString("language", java.util.Locale.getDefault().language) == "zh"
        view.setTextViewText(R.id.schedule_title, if (zh) "如期清单   ›" else "OnSchedule   ›")
        val empty = if (zh) "暂无待办" else "No tasks"
        fun open(code: Int, id: String?): PendingIntent {
            val intent = Intent(context, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            if (id != null) intent.putExtra(TASK, id)
            return PendingIntent.getActivity(context, code, intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        }
        view.setOnClickPendingIntent(R.id.card, open(0, null))
        listOf(R.id.task0, R.id.task1, R.id.task2, R.id.task3).forEachIndexed { index, row ->
            val title = prefs.getString("title$index", null)
            view.setViewVisibility(row, if (title != null || index == 0) android.view.View.VISIBLE else android.view.View.GONE)
            view.setTextViewText(row, if (title == null) empty else "○   $title")
            view.setOnClickPendingIntent(row, open(index + 1, prefs.getString("id$index", null)))
        }
        ids.forEach { manager.updateAppWidget(it, view) }
    }
}
