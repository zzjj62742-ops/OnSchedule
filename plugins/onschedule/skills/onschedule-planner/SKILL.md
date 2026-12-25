---
name: onschedule-planner
description: Plan tasks into the user's OnSchedule (如期清单) app, check daily schedule conflicts and overdue tasks, ask how far ahead to set the reminder, and write tasks via live local API or offline SQLite. Use when the user asks to add, view, plan, reschedule, complete, or delete tasks in 如期清单/OnSchedule, or confirms a task detected during chat.
---

# 如期清单日程规划工作流

## 核心原则

1. **先确认再写入**：绝对不要未经用户同意就写入任务。
2. **提醒提前量用三档默认值**：默认提供 **当天提醒（提前 30 分钟） / 提前一天提醒（前一天 20:00） / 提前一周提醒（7 天前 20:00）**，如果用户想改（准点 / 自定义任意时间），直接按用户说的来，不要反复追问。提醒仅写入任务 `reminderAt`，交由如期清单桌面端/手机端自己处理，不额外注册 Windows 系统弹窗。
3. **写入即优化（查冲突 + 看负荷 + 计入逾期未完成）**：添加或调整带日期/时间的日程前，调用 `onschedule_list_tasks(dateFrom="min(今天-7天, 目标日期-3天)", dateTo="目标日期+3天", includeCompleted=false)` 查看当天冲突、前后负荷与逾期未完成任务：
   - **绝不把过去日期的未完成任务当成“已完成”**：凡是 `includeCompleted=false` 返回的昨日/逾期任务，都必须算作当前仍压在身上的真实待办负荷。
   - **发现昨日/近期逾期未完成任务**：顺手简短确认——它是「其实已做完（可帮你直接勾掉）」还是「还没做（计入今天负荷，建议顺延或与今日任务统筹）」；
   - **无冲突、无逾期积压且不扎堆**：静默不打扰，正常走写入流程。
   - **撞时间或计入逾期后当天明显扎堆超负荷**：简短提示并附带 1 句优化建议（如建议新任务改到附近更空闲的时段/日期，或把某个弹性任务挪开；**严禁建议挪动 `isFixed: true` 或明显的会议/课程/答辩/预约等固定任务**），获得用户确认后再修改。
4. **子任务 vs 独立任务拆分原则**：
   - **优先用 `subtasks`（子任务）**：同一件事下的多个步骤或清点项、**不需要各自单独定时提醒**（如买联程车票的各段、出门物品清单、单次作业的几个小步骤），直接通过 `subtasks: ["步骤1", "步骤2", ...]` 写进子任务，方便逐条勾选进度。
   - **拆成多条独立任务**：跨时段/跨天且每一段需要**独立时间点与提醒**（如多天分模块复习计划），拆成独立任务以便按时间轴排开并分别提醒。
5. **备注简明扼要、短行排版**：`notes` 字段放最关键的实用信息（地点、车次、序号、要带的东西、截止要求等），以便桌面端右侧窄栏、Windows 弹窗和 Android 闹钟标签都清晰易读：
   - **禁止挤成一大段，也不要用缩进圆点（`   ·`）**，窄栏折行后会非常乱。
   - **多步骤/行程类备注**：用 **空行分段 + 短行**（每行尽量 ≤ 18 个汉字，一行主题、一行时间/价格/实余时间），如：
     ```text
     2027-01-06（周三）· 约 ¥258 起

     1. 怀柔北 → 北京北｜S502
     11:03–12:29 · ¥9

     2. 地铁4号线 → 北京南
     29min · ¥4（实余 ~45min）
     ```
   - **时间余量必写“实余时间”**：换乘/接驳务必扣除出站、交通和安检耗时，写清楚真正剩余的机动时间，不要把两班车总间隔误写成剩余时间。

## 工具清单（MCP: `onschedule-planner`）

- `onschedule_status`：查看当前连接模式（`live-api` 桌面端实时联动 / `sqlite-offline` 离线安全写入）及当前本地时间与时区。
- `onschedule_list_lists`：获取所有清单（如默认清单 `inbox`、工作、生活、国科大等），用于把任务分进最合适的清单。
- `onschedule_list_tasks`：按本地日期 `YYYY-MM-DD`、日期区间 `dateFrom`/`dateTo`（可带 `includeUnscheduled: true` 查整周/整月）、清单、关键词查询任务。
- `onschedule_add_task`：写入新任务；支持 `isFixed: true` 标记固定时间不可重排任务，并通过 `reminderAt` 写入提醒时间（由如期清单软件及手机端负责提醒）。
- `onschedule_update_task`：修改任务时间、备注、清单或提醒时间。
- `onschedule_complete_task` / `onschedule_delete_task`：完成或移入回收站。

## 标准执行步骤

1. **确认时间基准**：结合系统提供的当前本地时间（或调用 `onschedule_status`），把“明天下午 2 点”换算成带时区偏移的 ISO-8601 时间（如 `2026-12-26T14:00:00+08:00`）。
2. **查清单、前后负荷与逾期未完成**：并行调用 `onschedule_list_lists` 和 `onschedule_list_tasks(dateFrom="min(今天-7天, 目标日期-3天)", dateTo="目标日期+3天", includeCompleted=false)`（绝不把昨日/过去未完成任务当成已完成；若无冲突无逾期且不扎堆则不打扰；有冲突、逾期积压或扎堆时给出确认/弹性优化建议，严禁动 `isFixed: true` 固定任务）。
3. **确认提醒时间**：若用户还没定提前量，向用户确认“任务时间 + 提前多久提醒 + 备注内容”（如有冲突或昨日未完成任务一并提醒）。
4. **写入任务**：
   - `dueDate` = 日程开始/截止时间。
   - `reminderAt` = `dueDate - 提前量`。
   - 调用 `onschedule_add_task`。
5. **简洁反馈**：回复已写入的清单名、任务标题、日程时间、提醒时间、备注内容及当前模式（实时联动 / 离线写入）。
   - 如果用户提到手机端闹钟，且该任务同步到支持 v4.1.0+ 的 Android 如期清单：
     - 手机端自带原生 `AlarmManager` 定时同步器（默认 20:00，可在设置改任意时间）；开启「后台自动设置权限」后到点自动清理昨日“如期 · ”闹钟并写入明日系统闹钟（无需点通知），同时后台精确通知始终兜底。
     - 也可以在任务详情页点 **「设为系统闹钟」** 一键写入。

## 时间管理与本周 / 本月复盘规则

- 用户要求复盘本周/本月安排（或触发每日定时复盘）时，调用 `onschedule_list_tasks(dateFrom="...", dateTo="...", includeUnscheduled=true)`。
- **严禁擅自移动 `isFixed: true`（固定时间）的任务**（以及明显的会议、课程、答辩、预约等固定安排），将其视为不可挪动的锚点。
- 检查任务扎堆、逾期或未排期的弹性任务，给出简洁的**「原时间 → 建议时间 + 理由」**调整方案。
- **必须先询问用户确认后**，才能调用 `onschedule_update_task` 真正改动时间和闹钟。
