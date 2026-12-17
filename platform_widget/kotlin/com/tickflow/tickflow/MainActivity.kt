package com.tickflow.tickflow

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.widget.RemoteViews
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "onschedule/widget")
            .setMethodCallHandler { call, result ->
                if (call.method != "refresh") {
                    result.notImplemented()
                } else {
                    val rows = (call.arguments as List<*>).take(4)
                    val text = rows.joinToString("\n") { "○   " + it.toString().take(28) }
                    getSharedPreferences("schedule", MODE_PRIVATE).edit()
                        .putString("rows", text.ifEmpty { "暂无待办" }).apply()
                    val manager = AppWidgetManager.getInstance(this)
                    ScheduleWidget().onUpdate(this, manager,
                        manager.getAppWidgetIds(ComponentName(this, ScheduleWidget::class.java)))
                    result.success(null)
                }
            }
    }
}

class ScheduleWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        val view = RemoteViews(context.packageName, R.layout.schedule_card)
        view.setTextViewText(R.id.rows, context.getSharedPreferences("schedule", Context.MODE_PRIVATE)
            .getString("rows", "点击打开清单"))
        val intent = Intent(context, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        view.setOnClickPendingIntent(R.id.card, PendingIntent.getActivity(context, 0, intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE))
        ids.forEach { manager.updateAppWidget(it, view) }
    }
}
