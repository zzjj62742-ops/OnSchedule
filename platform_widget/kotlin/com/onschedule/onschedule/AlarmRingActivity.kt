package com.onschedule.onschedule

import android.app.Activity
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.Bundle
import android.view.Gravity
import android.view.WindowManager
import android.widget.Button
import android.widget.LinearLayout
import android.widget.TextView
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

class AlarmRingActivity : Activity() {
    private var alarmId: String = ""
    private var alarmTitle: String = "如期闹钟"

    private val stopReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            finish()
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(true)
            setTurnScreenOn(true)
        } else {
            @Suppress("DEPRECATION")
            window.addFlags(
                WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                    WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON,
            )
        }
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)

        alarmId = intent.getStringExtra(BuiltInAlarmReceiver.EXTRA_ALARM_ID).orEmpty()
        alarmTitle = intent.getStringExtra(BuiltInAlarmReceiver.EXTRA_TITLE).orEmpty().ifBlank { "如期闹钟" }
        val isTest = intent.getBooleanExtra(BuiltInAlarmReceiver.EXTRA_IS_TEST, false)

        val dp = resources.displayMetrics.density
        fun px(v: Int): Int = (v * dp).toInt()

        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            setBackgroundColor(Color.parseColor("#111520"))
            setPadding(px(28), px(48), px(28), px(48))
        }

        val badge = TextView(this).apply {
            text = if (isTest) "如期清单 · 测试闹钟" else "如期清单 · 闹钟"
            textSize = 13f
            setTextColor(Color.parseColor("#9DB4FF"))
            setPadding(px(14), px(6), px(14), px(6))
            background = GradientDrawable().apply {
                setColor(Color.parseColor("#24304E"))
                cornerRadius = px(999).toFloat()
            }
        }
        root.addView(badge, LinearLayout.LayoutParams(
            LinearLayout.LayoutParams.WRAP_CONTENT,
            LinearLayout.LayoutParams.WRAP_CONTENT,
        ))

        val timeText = TextView(this).apply {
            text = SimpleDateFormat("HH:mm", Locale.getDefault()).format(Date())
            textSize = 64f
            typeface = Typeface.DEFAULT_BOLD
            setTextColor(Color.WHITE)
            gravity = Gravity.CENTER
        }
        root.addView(timeText, LinearLayout.LayoutParams(
            LinearLayout.LayoutParams.WRAP_CONTENT,
            LinearLayout.LayoutParams.WRAP_CONTENT,
        ).apply { topMargin = px(28) })

        val titleView = TextView(this).apply {
            text = alarmTitle
            textSize = 22f
            typeface = Typeface.DEFAULT_BOLD
            setTextColor(Color.parseColor("#E8ECF5"))
            gravity = Gravity.CENTER
            maxLines = 3
        }
        root.addView(titleView, LinearLayout.LayoutParams(
            LinearLayout.LayoutParams.MATCH_PARENT,
            LinearLayout.LayoutParams.WRAP_CONTENT,
        ).apply { topMargin = px(16) })

        val dismissBtn = Button(this).apply {
            text = "关闭"
            textSize = 18f
            isAllCaps = false
            setTextColor(Color.WHITE)
            background = GradientDrawable().apply {
                setColor(Color.parseColor("#E55353"))
                cornerRadius = px(999).toFloat()
            }
            setOnClickListener {
                sendServiceAction(AlarmRingService.ACTION_DISMISS)
                finish()
            }
        }
        root.addView(dismissBtn, LinearLayout.LayoutParams(
            LinearLayout.LayoutParams.MATCH_PARENT,
            px(56),
        ).apply { topMargin = px(56) })

        val snoozeRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER
        }

        fun makeSnoozeBtn(label: String, actionName: String): Button = Button(this).apply {
            text = label
            textSize = 15f
            isAllCaps = false
            setTextColor(Color.parseColor("#DCE4F7"))
            background = GradientDrawable().apply {
                setColor(Color.parseColor("#252D40"))
                cornerRadius = px(999).toFloat()
            }
            setOnClickListener {
                sendServiceAction(actionName)
                finish()
            }
        }

        snoozeRow.addView(
            makeSnoozeBtn("稍后 5 分钟", AlarmRingService.ACTION_SNOOZE_5),
            LinearLayout.LayoutParams(0, px(48), 1f).apply { marginEnd = px(8) },
        )
        snoozeRow.addView(
            makeSnoozeBtn("稍后 10 分钟", AlarmRingService.ACTION_SNOOZE_10),
            LinearLayout.LayoutParams(0, px(48), 1f).apply { marginStart = px(8) },
        )
        root.addView(snoozeRow, LinearLayout.LayoutParams(
            LinearLayout.LayoutParams.MATCH_PARENT,
            LinearLayout.LayoutParams.WRAP_CONTENT,
        ).apply { topMargin = px(16) })

        setContentView(root)

        val filter = IntentFilter(AlarmRingService.ACTION_ALARM_STOPPED)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            registerReceiver(stopReceiver, filter, Context.RECEIVER_NOT_EXPORTED)
        } else {
            registerReceiver(stopReceiver, filter)
        }
    }

    private fun sendServiceAction(actionName: String) {
        val intent = Intent(this, AlarmRingService::class.java).apply {
            action = actionName
            putExtra(BuiltInAlarmReceiver.EXTRA_ALARM_ID, alarmId)
            putExtra(BuiltInAlarmReceiver.EXTRA_TITLE, alarmTitle)
        }
        startService(intent)
    }

    override fun onDestroy() {
        try {
            unregisterReceiver(stopReceiver)
        } catch (_: Exception) {}
        super.onDestroy()
    }
}
