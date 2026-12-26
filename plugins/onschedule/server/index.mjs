import readline from "node:readline";
import { OnScheduleStore, defaultPaths } from "./store.mjs";

const SERVER_INFO = {
  name: "onschedule-mcp",
  version: "1.1.0",
};

const paths = defaultPaths();
const store = new OnScheduleStore(paths);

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
      "List tasks in OnSchedule. Use `date` (YYYY-MM-DD in local time) or `dateFrom`/`dateTo` to check existing schedule conflicts and overdue tasks.",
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
      "Create a task in OnSchedule with optional reminder timestamp (handled by OnSchedule desktop/mobile app).",
    inputSchema: {
      type: "object",
      required: ["title"],
      properties: {
        title: { type: "string", description: "Task title." },
        listId: { type: "string", description: "Target list id (defaults to 'inbox')." },
        notes: { type: "string", description: "Details or memo." },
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
        subtasks: {
          type: "array",
          items: { type: "string" },
          description: "Optional list of subtask titles for multi-step items under the same task that do not need separate reminder times.",
        },
      },
    },
  },
  {
    name: "onschedule_update_task",
    description: "Update an existing OnSchedule task.",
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
        subtasks: {
          type: "array",
          items: { type: "string" },
          description: "Optional list of new subtask titles to append to this task.",
        },
      },
    },
  },
  {
    name: "onschedule_complete_task",
    description: "Mark a task as completed in OnSchedule.",
    inputSchema: {
      type: "object",
      required: ["id"],
      properties: { id: { type: "string" } },
    },
  },
  {
    name: "onschedule_delete_task",
    description: "Move a task to trash in OnSchedule.",
    inputSchema: {
      type: "object",
      required: ["id"],
      properties: { id: { type: "string" } },
    },
  },
  {
    name: "onschedule_list_courses",
    description:
      "List courses from the user's OnSchedule timetable (optionally filtered by a local date YYYY-MM-DD) so AI avoids scheduling tasks during class times.",
    inputSchema: {
      type: "object",
      properties: {
        date: {
          type: "string",
          description: "Optional local date YYYY-MM-DD to return only classes scheduled on that day.",
        },
      },
    },
  },
  {
    name: "onschedule_import_courses",
    description:
      "Import structured courses (parsed from Excel, screenshot, or PDF) into the user's OnSchedule timetable.",
    inputSchema: {
      type: "object",
      required: ["courses"],
      properties: {
        replace: {
          type: "boolean",
          description: "If true, replace existing courses instead of appending (default false).",
        },
        courses: {
          type: "array",
          items: {
            type: "object",
            required: ["name", "weekday", "startSection", "endSection", "weeks"],
            properties: {
              name: { type: "string" },
              teacher: { type: "string" },
              location: { type: "string" },
              weekday: { type: "integer", minimum: 1, maximum: 7 },
              startSection: { type: "integer", minimum: 1, maximum: 16 },
              endSection: { type: "integer", minimum: 1, maximum: 16 },
              weeks: { type: "array", items: { type: "integer" } },
              notes: { type: "string" },
            },
          },
        },
      },
    },
  },
];

async function executeTool(name, args = {}) {
  switch (name) {
    case "onschedule_status":
      return await store.status();
    case "onschedule_list_lists":
      return await store.listLists();
    case "onschedule_list_tasks":
      return await store.listTasks(args);
    case "onschedule_add_task":
      return await store.addTask(args);
    case "onschedule_update_task": {
      const { id, ...patch } = args;
      return await store.updateTask(id, patch);
    }
    case "onschedule_complete_task":
      return await store.completeTask(args.id);
    case "onschedule_delete_task":
      return await store.deleteTask(args.id);
    case "onschedule_list_courses":
      return await store.listCourses(args);
    case "onschedule_import_courses":
      return await store.importCourses(args);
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
