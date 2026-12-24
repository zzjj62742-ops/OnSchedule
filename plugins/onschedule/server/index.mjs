import readline from "node:readline";
import { OnScheduleStore, defaultPaths } from "./store.mjs";
import { WindowsAlarmManager } from "./alarm.mjs";

const SERVER_INFO = {
  name: "onschedule-mcp",
  version: "1.0.0",
};

const paths = defaultPaths();
const store = new OnScheduleStore(paths);
const alarms = new WindowsAlarmManager({ discoveryPath: paths.discoveryPath });

const TOOLS = [
  {
    name: "onschedule_status",
    description:
      "Check OnSchedule desktop app connection mode (live local API vs offline SQLite), database path, and current local time/timezone.",
    inputSchema: { type: "object", properties: {} },
  },
  {
    name: "onschedule_list_lists",
    description: "List all active task lists (collections) in OnSchedule.",
    inputSchema: { type: "object", properties: {} },
  },
  {
    name: "onschedule_list_tasks",
    description:
      "List tasks in OnSchedule. Use `date` (YYYY-MM-DD in local time) to check existing schedule conflicts for a day.",
    inputSchema: {
      type: "object",
      properties: {
        date: {
          type: "string",
          description: "Filter by single local date YYYY-MM-DD (matches dueDate or reminderAt).",
        },
        dateFrom: {
          type: "string",
          description: "Start local date YYYY-MM-DD (inclusive) for weekly/monthly schedule review.",
        },
        dateTo: {
          type: "string",
          description: "End local date YYYY-MM-DD (inclusive) for weekly/monthly schedule review.",
        },
        includeUnscheduled: {
          type: "boolean",
          description: "When using dateFrom/dateTo, also include unscheduled tasks with no date.",
        },
        listId: { type: "string", description: "Filter by list id (e.g. 'inbox')." },
        search: { type: "string", description: "Substring search in title or notes." },
        includeCompleted: { type: "boolean", description: "Include completed tasks." },
        includeTrashed: { type: "boolean", description: "Include trashed tasks." },
      },
    },
  },
  {
    name: "onschedule_add_task",
    description:
      "Create a task in OnSchedule. When `reminderAt` is provided and `setWindowsAlarm` is true (default), also schedules a loud Windows popup + chime alarm that rings even if the app is closed.",
    inputSchema: {
      type: "object",
      required: ["title"],
      properties: {
        title: { type: "string", description: "Task title." },
        listId: { type: "string", description: "Target list id (defaults to 'inbox')." },
        notes: { type: "string", description: "Details or alarm memo." },
        priority: {
          type: "integer",
          description: "0=None, 1=Low, 2=Medium, 3=High.",
          minimum: 0,
          maximum: 3,
        },
        dueDate: {
          type: ["string", "number", "null"],
          description: "ISO-8601 timestamp with timezone offset or UTC epoch ms.",
        },
        reminderAt: {
          type: ["string", "number", "null"],
          description: "ISO-8601 timestamp with timezone offset or UTC epoch ms.",
        },
        repeatRule: {
          type: "string",
          enum: ["none", "daily", "weekdays", "weekly", "monthly", "yearly"],
        },
        isFixed: {
          type: "boolean",
          description: "If true, this task has a fixed time and must NOT be rescheduled automatically during time-management reviews.",
        },
        setWindowsAlarm: {
          type: "boolean",
          description: "Whether to schedule a Windows Task Scheduler popup + alarm sound for reminderAt (default true when reminderAt is in the future).",
        },
      },
    },
  },
  {
    name: "onschedule_update_task",
    description:
      "Update an existing OnSchedule task and optionally update or cancel its Windows alarm.",
    inputSchema: {
      type: "object",
      required: ["id"],
      properties: {
        id: { type: "string", description: "Task id." },
        title: { type: "string" },
        listId: { type: "string" },
        notes: { type: "string" },
        priority: { type: "integer", minimum: 0, maximum: 3 },
        dueDate: { type: ["string", "number", "null"] },
        reminderAt: { type: ["string", "number", "null"] },
        repeatRule: {
          type: "string",
          enum: ["none", "daily", "weekdays", "weekly", "monthly", "yearly"],
        },
        isPinned: { type: "boolean" },
        isFixed: { type: "boolean" },
        isTrashed: { type: "boolean" },
        syncWindowsAlarm: {
          type: "boolean",
          description: "If true and reminderAt is changed, reschedule or cancel the Windows alarm (default true).",
        },
      },
    },
  },
  {
    name: "onschedule_complete_task",
    description: "Mark a task as completed in OnSchedule and cancel any linked Windows alarm.",
    inputSchema: {
      type: "object",
      required: ["id"],
      properties: { id: { type: "string" } },
    },
  },
  {
    name: "onschedule_delete_task",
    description: "Move a task to trash in OnSchedule and cancel any linked Windows alarm.",
    inputSchema: {
      type: "object",
      required: ["id"],
      properties: { id: { type: "string" } },
    },
  },
  {
    name: "onschedule_set_alarm",
    description:
      "Schedule a Windows system popup notification with loud alarm.wav chime via Task Scheduler (works even when OnSchedule Desktop is closed).",
    inputSchema: {
      type: "object",
      required: ["title", "triggerAt"],
      properties: {
        title: { type: "string", description: "Alarm heading." },
        body: { type: "string", description: "Alarm memo/notes shown in the popup." },
        triggerAt: {
          type: ["string", "number"],
          description: "ISO-8601 timestamp with timezone offset or UTC epoch ms (must be in the future).",
        },
        taskId: { type: "string", description: "Optional linked OnSchedule task id." },
        repeatRule: {
          type: "string",
          enum: ["none", "daily", "weekdays", "weekly", "monthly", "yearly"],
          description: "Optional recurring Windows alarm schedule.",
        },
        repeat: {
          type: "integer",
          description: "Number of chime repeats (1-5, default 2).",
          minimum: 1,
          maximum: 5,
        },
      },
    },
  },
  {
    name: "onschedule_list_alarms",
    description: "List scheduled Windows alarms created by the OnSchedule plugin.",
    inputSchema: {
      type: "object",
      properties: {
        includePast: { type: "boolean", description: "Include past alarms." },
      },
    },
  },
  {
    name: "onschedule_cancel_alarm",
    description: "Cancel a Windows alarm by alarm id or linked taskId.",
    inputSchema: {
      type: "object",
      properties: {
        id: { type: "string" },
        taskId: { type: "string" },
      },
    },
  },
];

async function executeTool(name, args = {}) {
  switch (name) {
    case "onschedule_status": {
      const status = await store.status();
      return {
        ...status,
        activeWindowsAlarms: alarms.list().length,
      };
    }
    case "onschedule_list_lists":
      return await store.listLists();
    case "onschedule_list_tasks":
      return await store.listTasks(args);
    case "onschedule_add_task": {
      const result = await store.addTask(args);
      const shouldAlarm =
        args.setWindowsAlarm !== false &&
        result.task.reminderAt != null &&
        result.task.reminderAt > Date.now();
      let windowsAlarm = null;
      let alarmWarning = null;
      if (shouldAlarm) {
        try {
          windowsAlarm = alarms.setAlarm({
            taskId: result.task.id,
            title: `如期清单提醒：${result.task.title}`,
            body: result.task.notes || `日程时间：${result.task.dueDateLocal || result.task.reminderAtLocal}`,
            triggerAt: result.task.reminderAt,
            repeatRule: result.task.repeatRule,
          });
        } catch (err) {
          alarmWarning = String(err?.message || err);
        }
      }
      return { ...result, windowsAlarm, ...(alarmWarning ? { alarmWarning } : {}) };
    }
    case "onschedule_update_task": {
      const { id, syncWindowsAlarm = true, ...patch } = args;
      const result = await store.updateTask(id, patch);
      let windowsAlarm = null;
      if (syncWindowsAlarm && ("reminderAt" in patch || "title" in patch || "notes" in patch || patch.isTrashed)) {
        if (result.task.isTrashed || result.task.reminderAt == null || result.task.reminderAt <= Date.now()) {
          alarms.cancelForTask(id);
        } else {
          try {
            windowsAlarm = alarms.setAlarm({
              taskId: id,
              title: `如期清单提醒：${result.task.title}`,
              body: result.task.notes || `日程时间：${result.task.dueDateLocal || result.task.reminderAtLocal}`,
              triggerAt: result.task.reminderAt,
              repeatRule: result.task.repeatRule,
            });
          } catch {
            // Keep task update intact even if scheduler fails
          }
        }
      }
      return { ...result, windowsAlarm };
    }
    case "onschedule_complete_task": {
      const res = await store.completeTask(args.id);
      const canceled = alarms.cancelForTask(args.id);
      return { ...res, canceledWindowsAlarms: canceled.canceled };
    }
    case "onschedule_delete_task": {
      const res = await store.deleteTask(args.id);
      const canceled = alarms.cancelForTask(args.id);
      return { ...res, canceledWindowsAlarms: canceled.canceled };
    }
    case "onschedule_set_alarm":
      return { ok: true, alarm: alarms.setAlarm(args) };
    case "onschedule_list_alarms":
      return { alarms: alarms.list({ includePast: Boolean(args.includePast) }) };
    case "onschedule_cancel_alarm":
      if (args.taskId) return alarms.cancelForTask(args.taskId);
      if (args.id) return alarms.cancelById(args.id);
      throw new Error("Provide id or taskId");
    default:
      throw new Error(`Unknown tool: ${name}`);
  }
}

function send(msg) {
  process.stdout.write(`${JSON.stringify(msg)}\n`);
}

async function handleMessage(msg) {
  const { id, method, params } = msg;
  if (method === "notifications/initialized" || id === undefined) {
    return;
  }
  try {
    if (method === "initialize") {
      return send({
        jsonrpc: "2.0",
        id,
        result: {
          protocolVersion: params?.protocolVersion || "2024-11-05",
          capabilities: { tools: {} },
          serverInfo: SERVER_INFO,
        },
      });
    }
    if (method === "ping") {
      return send({ jsonrpc: "2.0", id, result: {} });
    }
    if (method === "tools/list") {
      return send({ jsonrpc: "2.0", id, result: { tools: TOOLS } });
    }
    if (method === "tools/call") {
      try {
        const output = await executeTool(params?.name, params?.arguments || {});
        return send({
          jsonrpc: "2.0",
          id,
          result: {
            content: [{ type: "text", text: JSON.stringify(output, null, 2) }],
          },
        });
      } catch (err) {
        return send({
          jsonrpc: "2.0",
          id,
          result: {
            isError: true,
            content: [{ type: "text", text: String(err?.message || err) }],
          },
        });
      }
    }
    return send({
      jsonrpc: "2.0",
      id,
      error: { code: -32601, message: `Method not found: ${method}` },
    });
  } catch (err) {
    return send({
      jsonrpc: "2.0",
      id,
      error: { code: -32603, message: String(err?.message || err) },
    });
  }
}

const rl = readline.createInterface({ input: process.stdin, crlfDelay: Infinity });
rl.on("line", (line) => {
  const trimmed = line.trim();
  if (!trimmed) return;
  let parsed;
  try {
    parsed = JSON.parse(trimmed);
  } catch {
    return;
  }
  void handleMessage(parsed);
});
