package com.onschedule.onschedule

import android.app.NotificationManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import android.widget.RemoteViews
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import org.json.JSONObject

private const val TASK = "onschedule.task"
private const val COUNTDOWN_OPEN = "onschedule.open_countdown"

class MainActivity : FlutterActivity() {
    private var channel: MethodChannel? = null
    private var pendingShare: Map<String, String>? = null

    private fun extractShare(intent: Intent?): Map<String, String>? {
        if (intent == null || intent.action != Intent.ACTION_SEND) return null
        val type = intent.type ?: return null
        if (type.startsWith("text/")) {
            val text = intent.getStringExtra(Intent.EXTRA_TEXT)?.trim() ?: return null
            if (text.isEmpty()) return null
            return mapOf("text" to text)
        }
        if (type.startsWith("image/")) {
            @Suppress("DEPRECATION")
            val uri = intent.getParcelableExtra<Uri>(Intent.EXTRA_STREAM) ?: return null
            return try {
                val tmp = java.io.File(cacheDir, "share_ocr_${System.currentTimeMillis()}.jpg")
                contentResolver.openInputStream(uri)?.use { input ->
                    tmp.outputStream().use { output -> input.copyTo(output) }
                }
                if (tmp.exists()) mapOf("imagePath" to tmp.absolutePath) else null
            } catch (_: Exception) {
                null
            }
        }
        return null
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        extractShare(intent)?.let { shared ->
            if (channel != null) {
                channel?.invokeMethod("onSharedContent", shared)
            } else {
                pendingShare = shared
            }
        }
        if (intent.getBooleanExtra(COUNTDOWN_OPEN, false)) {
            intent.removeExtra(COUNTDOWN_OPEN)
            channel?.invokeMethod("openCountdown", null)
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
                "initialCountdown" -> {
                    val pending = intent.getBooleanExtra(COUNTDOWN_OPEN, false)
                    intent.removeExtra(COUNTDOWN_OPEN)
                    result.success(pending)
                }
                "initialShare" -> {
                    val share = pendingShare ?: extractShare(intent)
                    pendingShare = null
                    if (share != null) {
                        intent.action = Intent.ACTION_MAIN
                    }
                    result.success(share)
                }
                "extractTextFromImage" -> {
                    val path = call.argument<String>("path") ?: ""
                    if (path.isEmpty()) {
                        result.success("")
                    } else {
                        OcrHelper.recognize(this, path) { text ->
                            runOnUiThread { result.success(text) }
                        }
                    }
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
                "openFullScreenIntentSettings" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                        try {
                            val fsIntent = Intent(
                                Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT,
                                Uri.parse("package:$packageName"),
                            ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            startActivity(fsIntent)
                            result.success(true)
                            return@setMethodCallHandler
                        } catch (_: Exception) {}
                    }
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
                "syncBuiltInAlarms" -> {
                    val raw = call.argument<List<*>>("entries").orEmpty()
                    val fullScreen = call.argument<Boolean>("fullScreenEnabled") ?: true
                    val arr = JSONArray()
                    for (item in raw) {
                        val map = item as? Map<*, *> ?: continue
                        val obj = JSONObject()
                        obj.put("id", map["id"] as? String ?: "")
                        obj.put("source", map["source"] as? String ?: "task")
                        obj.put("title", map["title"] as? String ?: "")
                        obj.put("date", map["date"] as? String ?: "")
                        obj.put("hour", (map["hour"] as? Number)?.toInt() ?: 0)
                        obj.put("minute", (map["minute"] as? Number)?.toInt() ?: 0)
                        obj.put("triggerAtMs", (map["triggerAtMs"] as? Number)?.toLong() ?: 0L)
                        obj.put("status", map["status"] as? String ?: "scheduled")
                        val snooze = (map["snoozeUntilMs"] as? Number)?.toLong()
                        if (snooze != null) obj.put("snoozeUntilMs", snooze)
                        arr.put(obj)
                    }
                    val canExact = BuiltInAlarmReceiver.syncAll(this, arr, fullScreen)
                    result.success(
                        mapOf(
                            "ok" to true,
                            "canScheduleExact" to canExact,
                        ),
                    )
                }
                "getBuiltInAlarms" -> {
                    val prefs = getSharedPreferences(BuiltInAlarmReceiver.PREFS, MODE_PRIVATE)
                    val raw = prefs.getString(BuiltInAlarmReceiver.KEY_ENTRIES, "[]") ?: "[]"
                    val list = ArrayList<Map<String, Any>>()
                    try {
                        val arr = JSONArray(raw)
                        for (i in 0 until arr.length()) {
                            val o = arr.optJSONObject(i) ?: continue
                            val item = HashMap<String, Any>()
                            item["id"] = o.optString("id")
                            item["source"] = o.optString("source", "task")
                            item["title"] = o.optString("title")
                            item["date"] = o.optString("date")
                            item["hour"] = o.optInt("hour")
                            item["minute"] = o.optInt("minute")
                            item["triggerAtMs"] = o.optLong("triggerAtMs")
                            item["status"] = o.optString("status", "scheduled")
                            if (o.has("snoozeUntilMs")) {
                                item["snoozeUntilMs"] = o.optLong("snoozeUntilMs")
                            }
                            list.add(item)
                        }
                    } catch (_: Exception) {}
                    val nm = getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
                    val canFullScreen = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                        nm?.canUseFullScreenIntent() ?: true
                    } else {
                        true
                    }
                    result.success(
                        mapOf(
                            "entries" to list,
                            "lastSummary" to (prefs.getString(BuiltInAlarmReceiver.KEY_LAST_SUMMARY, null) ?: ""),
                            "canScheduleExact" to BuiltInAlarmReceiver.canScheduleExactAlarms(this),
                            "canUseFullScreenIntent" to canFullScreen,
                        ),
                    )
                }
                "triggerTestAlarm" -> {
                    val fullScreen = call.argument<Boolean>("fullScreenEnabled") ?: true
                    val title = call.argument<String>("title") ?: "测试闹钟 · 响铃正常"
                    val svcIntent = Intent(this, AlarmRingService::class.java).apply {
                        action = AlarmRingService.ACTION_TEST
                        putExtra(BuiltInAlarmReceiver.EXTRA_ALARM_ID, "")
                        putExtra(BuiltInAlarmReceiver.EXTRA_TITLE, title)
                        putExtra(AlarmRingService.EXTRA_FULLSCREEN, fullScreen)
                    }
                    try {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            startForegroundService(svcIntent)
                        } else {
                            startService(svcIntent)
                        }
                        result.success(true)
                    } catch (_: Exception) {
                        result.success(false)
                    }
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
                    ScheduleWidget().onUpdate(
                        this,
                        manager,
                        manager.getAppWidgetIds(ComponentName(this, ScheduleWidget::class.java)),
                    )
                    result.success(null)
                }
                "refreshCountdown" -> {
                    val empty = call.argument<Boolean>("empty") ?: true
                    val prefs = getSharedPreferences("countdown_widget", MODE_PRIVATE).edit()
                    prefs.putBoolean("empty", empty)
                    prefs.putString("language", call.argument<String>("language"))
                    if (!empty) {
                        prefs.putString("id", call.argument<String>("id"))
                        prefs.putString("title", call.argument<String>("title"))
                        prefs.putString("emoji", call.argument<String>("emoji"))
                        prefs.putString("daysText", call.argument<String>("daysText"))
                        prefs.putString("unitText", call.argument<String>("unitText"))
                        prefs.putString("statusText", call.argument<String>("statusText"))
                        prefs.putString("dateText", call.argument<String>("dateText"))
                        val colorNum = call.argument<Number>("accentColor")
                        if (colorNum != null) {
                            prefs.putInt("accentColor", colorNum.toInt())
                        }
                    }
                    prefs.apply()
                    val manager = AppWidgetManager.getInstance(this)
                    CountdownWidget().onUpdate(
                        this,
                        manager,
                        manager.getAppWidgetIds(ComponentName(this, CountdownWidget::class.java)),
                    )
                    result.success(null)
                }
                "requestPinWidget" -> {
                    val kind = call.argument<String>("kind") ?: "countdown"
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                        val manager = AppWidgetManager.getInstance(this)
                        if (manager.isRequestPinAppWidgetSupported) {
                            val cls = if (kind == "schedule") ScheduleWidget::class.java else CountdownWidget::class.java
                            val ok = manager.requestPinAppWidget(ComponentName(this, cls), null, null)
                            result.success(ok)
                            return@setMethodCallHandler
                        }
                    }
                    result.success(false)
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
            return PendingIntent.getActivity(
                context,
                code,
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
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

class CountdownWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        val view = RemoteViews(context.packageName, R.layout.countdown_card)
        val prefs = context.getSharedPreferences("countdown_widget", Context.MODE_PRIVATE)
        val zh = prefs.getString("language", java.util.Locale.getDefault().language) == "zh"
        val empty = prefs.getBoolean("empty", true)
        if (empty) {
            view.setTextViewText(R.id.countdown_title, if (zh) "如期清单" else "OnSchedule")
            view.setTextViewText(R.id.countdown_date, if (zh) "点此添加倒数日" else "Tap to add")
            view.setTextViewText(R.id.countdown_days, "--")
            view.setTextViewText(R.id.countdown_unit, "")
            view.setTextViewText(R.id.countdown_status, if (zh) "暂无倒数日" else "Empty")
            view.setTextColor(R.id.countdown_days, 0xFF8AB4F8.toInt())
        } else {
            val emoji = prefs.getString("emoji", "") ?: ""
            val title = prefs.getString("title", "") ?: ""
            val accent = prefs.getInt("accentColor", 0xFF8AB4F8.toInt())
            view.setTextViewText(R.id.countdown_title, if (emoji.isNotEmpty()) "$emoji $title" else title)
            view.setTextViewText(R.id.countdown_date, prefs.getString("dateText", "") ?: "")
            view.setTextViewText(R.id.countdown_days, prefs.getString("daysText", "--") ?: "--")
            val unit = prefs.getString("unitText", "") ?: ""
            view.setTextViewText(R.id.countdown_unit, unit)
            view.setViewVisibility(R.id.countdown_unit, if (unit.isNotEmpty()) android.view.View.VISIBLE else android.view.View.GONE)
            view.setTextViewText(R.id.countdown_status, prefs.getString("statusText", "") ?: "")
            view.setTextColor(R.id.countdown_days, accent)
            view.setTextColor(R.id.countdown_unit, accent)
        }
        val intent = Intent(context, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            .putExtra(COUNTDOWN_OPEN, true)
        val pi = PendingIntent.getActivity(
            context,
            99,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        view.setOnClickPendingIntent(R.id.countdown_card, pi)
        ids.forEach { manager.updateAppWidget(it, view) }
    }
}
