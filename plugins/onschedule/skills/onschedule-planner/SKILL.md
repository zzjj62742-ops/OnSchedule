---
name: onschedule-planner
description: Plan tasks into the user's OnSchedule (如期清单) app, check daily schedule conflicts, ask how far ahead to set the alarm, write tasks via live local API or offline SQLite, and schedule loud Windows popup + alarm.wav reminders. Use when the user asks to add, view, plan, reschedule, complete, or delete tasks/alarms in 如期清单/OnSchedule, or confirms a task detected during chat.
---

# 如期清单日程规划与闹钟工作流

## 核心原则

1. **先确认再写入**：绝对不要未经用户同意就写入任务或设闹钟。
2. **闹钟提前量按任务问**：如果用户没有明确说明“提前多久响”，先结合任务类型给出 3～4 个贴合选项询问（例如：
   - 线上会议 / 吃药 / 打卡：准点 / 提前 5 分钟 / 提前 15 分钟
   - 线下见面 / 交报告 / 出门：提前 30 分钟 / 提前 1 小时 / 提前 2 小时
   - 始终允许自定义时间）。
3. **先查冲突**：添加带具体时间的日程前，先调用 `onschedule_list_tasks(date="YYYY-MM-DD")` 查看当天已有安排，若发现时间重叠或太紧凑，简短提示用户并给出调整建议。
4. **备注写清楚**：`notes` 字段放简短实用的提醒备注（地点、要带的东西、提交链接或准备事项），这样 Windows 弹窗和 Android 系统闹钟标签都能直接看到。

## 工具清单（MCP: `onschedule-planner`）

- `onschedule_status`：查看当前连接模式（`live-api` 桌面端实时联动 / `sqlite-offline` 离线安全写入）及当前本地时间与时区。
- `onschedule_list_lists`：获取所有清单（如默认清单 `inbox`、工作、生活、国科大等），用于把任务分进最合适的清单。
- `onschedule_list_tasks`：按本地日期 `YYYY-MM-DD`、日期区间 `dateFrom`/`dateTo`（可带 `includeUnscheduled: true` 查整周/整月）、清单、关键词查询任务。
- `onschedule_add_task`：写入新任务；支持 `isFixed: true` 标记固定时间不可重排任务；只要 `reminderAt` 在未来（或重复任务 `daily`/`weekdays`/`weekly`）且未传 `setWindowsAlarm: false`，会自动创建 Windows 置顶弹窗 + 响亮 `alarm.wav` 闹钟（含「已完成 / 稍后 5 分钟 / 知道了」按钮，重复任务按周期真正循环响）。
- `onschedule_update_task`：修改任务并同步更新/取消对应的 Windows 闹钟。
- `onschedule_complete_task` / `onschedule_delete_task`：完成或移入回收站，并自动取消关联的 Windows 闹钟。
- `onschedule_set_alarm` / `onschedule_list_alarms` / `onschedule_cancel_alarm`：管理独立的 Windows 弹窗响铃闹钟。

## 标准执行步骤

1. **确认时间基准**：结合系统提供的当前本地时间（或调用 `onschedule_status`），把“明天下午 2 点”换算成带时区偏移的 ISO-8601 时间（如 `2026-12-26T14:00:00+08:00`）。
2. **查清单与冲突**：并行调用 `onschedule_list_lists` 和 `onschedule_list_tasks(date="YYYY-MM-DD")`。
3. **确认闹钟时间**：若用户还没定提前量，向用户确认“任务时间 + 提前多久定闹钟 + 备注内容”（如有冲突一并提醒）。
4. **写入任务与闹钟**：
   - `dueDate` = 日程开始/截止时间。
   - `reminderAt` = `dueDate - 提前量`。
   - 调用 `onschedule_add_task`，默认开启 `setWindowsAlarm: true`。
5. **简洁反馈**：回复已写入的清单名、任务标题、日程时间、闹钟响铃时间、备注内容及当前模式（实时联动 / 离线写入）。
   - 如果用户提到手机端闹钟，且该任务同步到支持 v4.1.0+ 的 Android 如期清单：
     - 手机端自带原生 `AlarmManager` 定时同步器（默认 20:00，可在设置改任意时间）；开启「后台自动设置权限」后到点自动清理昨日“如期 · ”闹钟并写入明日系统闹钟（无需点通知），同时后台精确通知始终兜底。
     - 也可以在任务详情页点 **「设为系统闹钟」** 一键写入。

## 时间管理与本周 / 本月复盘规则

- 用户要求复盘本周/本月安排（或触发每日定时复盘）时，调用 `onschedule_list_tasks(dateFrom="...", dateTo="...", includeUnscheduled=true)`。
- **严禁擅自移动 `isFixed: true`（固定时间）的任务**（以及明显的会议、课程、答辩、预约等固定安排），将其视为不可挪动的锚点。
- 检查任务扎堆、逾期或未排期的弹性任务，给出简洁的**「原时间 → 建议时间 + 理由」**调整方案。
- **必须先询问用户确认后**，才能调用 `onschedule_update_task` 真正改动时间和闹钟。
