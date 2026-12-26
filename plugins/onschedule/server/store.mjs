import fs from "node:fs";
import http from "node:http";
import os from "node:os";
import path from "node:path";
import crypto from "node:crypto";

let _sqliteModulePromise = null;
async function getDatabaseSync() {
  if (!_sqliteModulePromise) {
    _sqliteModulePromise = import("node:sqlite").catch(() => {
      throw new Error(
        `当前 Node.js (${process.version}) 不支持内置 node:sqlite。请先打开如期清单 v4.0.0+（使用实时接口），或将 Node.js 升级至 22.13 及以上版本。`,
      );
    });
  }
  const mod = await _sqliteModulePromise;
  return mod.DatabaseSync;
}

export function defaultPaths() {
  const appData = process.env.APPDATA || path.join(os.homedir(), "AppData", "Roaming");
  const supportDir = path.join(appData, "com.onschedule", "onschedule");
  const docsDir = path.join(os.homedir(), "Documents", "OnSchedule");
  const supportDb = path.join(supportDir, "onschedule.db");
  const docsDb = path.join(docsDir, "onschedule.db");
  return {
    discoveryPath: path.join(supportDir, "local_api.json"),
    dbPath: fs.existsSync(supportDb) ? supportDb : docsDb,
  };
}

export function parseTimestampMs(raw) {
  if (raw === undefined || raw === null || raw === "") return null;
  if (typeof raw === "number" && Number.isFinite(raw)) {
    return Math.round(raw);
  }
  if (typeof raw === "string") {
    const text = raw.trim();
    if (!text) return null;
    if (/^\d+$/.test(text)) return Number(text);
    const parsed = Date.parse(text);
    if (Number.isNaN(parsed)) {
      throw new Error(`Invalid timestamp: ${text}`);
    }
    return parsed;
  }
  throw new Error(`Invalid timestamp type: ${typeof raw}`);
}

export function formatLocalDate(ms) {
  const d = new Date(ms);
  const y = d.getFullYear();
  const m = String(d.getMonth() + 1).padStart(2, "0");
  const day = String(d.getDate()).padStart(2, "0");
  return `${y}-${m}-${day}`;
}

export function formatLocalDateTime(ms) {
  if (ms == null) return null;
  const d = new Date(ms);
  const y = d.getFullYear();
  const m = String(d.getMonth() + 1).padStart(2, "0");
  const day = String(d.getDate()).padStart(2, "0");
  const hh = String(d.getHours()).padStart(2, "0");
  const mm = String(d.getMinutes()).padStart(2, "0");
  return `${y}-${m}-${day} ${hh}:${mm}`;
}

function httpJson({ port, token, method, reqPath, body, timeoutMs = 2500 }) {
  return new Promise((resolve, reject) => {
    const payload = body !== undefined ? JSON.stringify(body) : null;
    const req = http.request(
      {
        hostname: "127.0.0.1",
        port,
        path: reqPath,
        method,
        timeout: timeoutMs,
        headers: {
          ...(token ? { Authorization: `Bearer ${token}` } : {}),
          ...(payload
            ? {
                "Content-Type": "application/json; charset=utf-8",
                "Content-Length": Buffer.byteLength(payload),
              }
            : {}),
        },
      },
      (res) => {
        const chunks = [];
        res.on("data", (c) => chunks.push(c));
        res.on("end", () => {
          const text = Buffer.concat(chunks).toString("utf8");
          let json = null;
          try {
            json = text ? JSON.parse(text) : {};
          } catch {
            return reject(new Error(`Invalid JSON from local API (${res.statusCode})`));
          }
          if (res.statusCode >= 200 && res.statusCode < 300) {
            resolve(json);
          } else {
            reject(new Error(json?.error || `HTTP ${res.statusCode}`));
          }
        });
      },
    );
    req.on("timeout", () => req.destroy(new Error("Local API timeout")));
    req.on("error", reject);
    if (payload) req.write(payload);
    req.end();
  });
}

function mapTaskRow(row, subtasks = []) {
  return {
    id: row.id,
    listId: row.list_id,
    title: row.title,
    notes: row.notes ?? "",
    priority: row.priority ?? 0,
    dueDate: row.due_date ?? null,
    dueDateLocal: formatLocalDateTime(row.due_date),
    reminderAt: row.reminder_at ?? null,
    reminderAtLocal: formatLocalDateTime(row.reminder_at),
    repeatRule: row.repeat_rule ?? "none",
    isCompleted: Boolean(row.is_completed),
    completedAt: row.completed_at ?? null,
    createdAt: row.created_at,
    updatedAt: row.updated_at,
    isPinned: Boolean(row.is_pinned),
    isFixed: Boolean(row.is_fixed),
    isTrashed: Boolean(row.is_trashed),
    isDeleted: Boolean(row.is_deleted),
    subtasks,
  };
}

function enrichTask(t) {
  return {
    ...t,
    dueDateLocal: t.dueDateLocal ?? formatLocalDateTime(t.dueDate),
    reminderAtLocal: t.reminderAtLocal ?? formatLocalDateTime(t.reminderAt),
  };
}

function isProcessAlive(pid) {
  if (!Number.isInteger(pid) || pid <= 0) return false;
  try {
    process.kill(pid, 0);
    return true;
  } catch (err) {
    return err?.code === "EPERM";
  }
}

export class OnScheduleStore {
  constructor(options = {}) {
    const defaults = defaultPaths();
    this.discoveryPath = options.discoveryPath || defaults.discoveryPath;
    this.dbPath = options.dbPath || defaults.dbPath;
  }

  async _getLiveApi() {
    if (!this.discoveryPath || !fs.existsSync(this.discoveryPath)) return null;
    let meta = null;
    try {
      meta = JSON.parse(fs.readFileSync(this.discoveryPath, "utf8"));
    } catch {
      return null;
    }
    if (!meta?.port || !meta?.token) return null;
    try {
      const health = await httpJson({
        port: meta.port,
        method: "GET",
        reqPath: "/health",
        timeoutMs: 800,
      });
      if (health?.ok) {
        return { port: meta.port, token: meta.token, pid: meta.pid, dbPath: meta.dbPath };
      }
    } catch {
      // Desktop process may be momentarily busy; refuse direct SQLite writes while it is alive.
    }
    if (isProcessAlive(Number(meta.pid))) {
      throw new Error(
        "如期清单桌面端正在运行但本机接口暂未响应，为避免并发写库冲突已阻止直写 SQLite，请稍后重试。",
      );
    }
    return null;
  }

  async _openDb() {
    if (!this.dbPath || !fs.existsSync(this.dbPath)) {
      throw new Error(`找不到如期清单数据库：${this.dbPath}`);
    }
    const DatabaseSync = await getDatabaseSync();
    const db = new DatabaseSync(this.dbPath);
    db.exec("PRAGMA busy_timeout = 5000;");
    return db;
  }

  async status() {
    let live = null;
    let liveBusy = false;
    try {
      live = await this._getLiveApi();
    } catch {
      liveBusy = true;
    }
    return {
      mode: live ? "live-api" : liveBusy ? "live-api-busy" : "sqlite-offline",
      liveApiRunning: Boolean(live || liveBusy),
      liveApiPort: live?.port ?? null,
      dbPath: live?.dbPath || this.dbPath,
      dbExists: fs.existsSync(live?.dbPath || this.dbPath),
      localTime: formatLocalDateTime(Date.now()),
      timezone: Intl.DateTimeFormat().resolvedOptions().timeZone,
    };
  }

  async listLists() {
    const live = await this._getLiveApi();
    if (live) {
      const res = await httpJson({ ...live, method: "GET", reqPath: "/lists" });
      return { mode: "live-api", lists: res.lists || [] };
    }
    const db = await this._openDb();
    try {
      const rows = db
        .prepare(
          "SELECT id, name, color_value, sort_order, updated_at, is_deleted FROM task_lists WHERE is_deleted = 0 ORDER BY sort_order ASC, updated_at ASC",
        )
        .all();
      const lists = rows.map((r) => ({
        id: r.id,
        name: r.name,
        colorValue: r.color_value,
        sortOrder: r.sort_order,
        updatedAt: r.updated_at,
        isDeleted: Boolean(r.is_deleted),
      }));
      return { mode: "sqlite-offline", lists };
    } finally {
      db.close();
    }
  }

  async listTasks({
    date,
    dateFrom,
    dateTo,
    includeUnscheduled = false,
    listId,
    includeCompleted = false,
    includeTrashed = false,
    search,
  } = {}) {
    const live = await this._getLiveApi();
    if (live) {
      const q = new URLSearchParams();
      if (date) q.set("date", date);
      if (dateFrom) q.set("dateFrom", dateFrom);
      if (dateTo) q.set("dateTo", dateTo);
      if (includeUnscheduled) q.set("includeUnscheduled", "true");
      if (listId) q.set("listId", listId);
      if (includeCompleted) q.set("includeCompleted", "true");
      if (includeTrashed) q.set("includeTrashed", "true");
      if (search) q.set("search", search);
      const res = await httpJson({
        ...live,
        method: "GET",
        reqPath: `/tasks${q.toString() ? `?${q.toString()}` : ""}`,
      });
      return { mode: "live-api", tasks: (res.tasks || []).map(enrichTask) };
    }

    const db = await this._openDb();
    try {
      const rows = db
        .prepare("SELECT * FROM tasks WHERE is_deleted = 0")
        .all();
      const subRows = db
        .prepare("SELECT * FROM subtasks WHERE is_deleted = 0 ORDER BY sort_order ASC, updated_at ASC")
        .all();
      const subsByTask = new Map();
      for (const s of subRows) {
        const arr = subsByTask.get(s.task_id) || [];
        arr.push({
          id: s.id,
          taskId: s.task_id,
          title: s.title,
          isCompleted: Boolean(s.is_completed),
          sortOrder: s.sort_order,
          updatedAt: s.updated_at,
          isDeleted: Boolean(s.is_deleted),
        });
        subsByTask.set(s.task_id, arr);
      }

      const needle = search ? search.trim().toLowerCase() : "";
      const tasks = rows
        .filter((r) => {
          if (!includeTrashed && r.is_trashed) return false;
          if (!includeCompleted && r.is_completed) return false;
          if (listId && r.list_id !== listId) return false;
          if (date) {
            const candidate = r.due_date ?? r.reminder_at;
            if (candidate == null || formatLocalDate(candidate) !== date) return false;
          }
          if (dateFrom || dateTo) {
            const candidate = r.due_date ?? r.reminder_at;
            if (candidate == null) {
              if (!includeUnscheduled) return false;
            } else {
              const day = formatLocalDate(candidate);
              if (dateFrom && day < dateFrom) return false;
              if (dateTo && day > dateTo) return false;
            }
          }
          if (
            needle &&
            !String(r.title || "").toLowerCase().includes(needle) &&
            !String(r.notes || "").toLowerCase().includes(needle)
          ) {
            return false;
          }
          return true;
        })
        .map((r) => mapTaskRow(r, subsByTask.get(r.id) || []))
        .sort((a, b) => {
          const ad = a.dueDate ?? a.reminderAt;
          const bd = b.dueDate ?? b.reminderAt;
          if (ad == null && bd != null) return 1;
          if (ad != null && bd == null) return -1;
          if (ad != null && bd != null && ad !== bd) return ad - bd;
          return b.priority - a.priority;
        });

      return { mode: "sqlite-offline", tasks };
    } finally {
      db.close();
    }
  }

  async addTask({
    title,
    listId,
    notes = "",
    priority = 0,
    dueDate,
    reminderAt,
    repeatRule = "none",
    isFixed = false,
    subtasks = [],
  }) {
    const cleanTitle = String(title || "").trim();
    if (!cleanTitle) throw new Error("title is required");
    const dueMs = parseTimestampMs(dueDate);
    const remMs = parseTimestampMs(reminderAt);
    const pri = Math.max(0, Math.min(3, Number(priority) || 0));
    const allowedRepeats = new Set(["none", "daily", "weekdays", "weekly", "monthly", "yearly"]);
    const repeat = allowedRepeats.has(repeatRule) ? repeatRule : "none";
    const fixedFlag = Boolean(isFixed);
    const cleanSubtasks = Array.isArray(subtasks)
      ? subtasks.map((s) => String(s ?? "").trim()).filter(Boolean)
      : [];

    const live = await this._getLiveApi();
    if (live) {
      const res = await httpJson({
        ...live,
        method: "POST",
        reqPath: "/tasks",
        body: {
          title: cleanTitle,
          listId: listId || undefined,
          notes: String(notes || ""),
          priority: pri,
          dueDate: dueMs,
          reminderAt: remMs,
          repeatRule: repeat,
          isFixed: fixedFlag,
          ...(cleanSubtasks.length ? { subtasks: cleanSubtasks } : {}),
        },
      });
      return { mode: "live-api", task: enrichTask(res.task) };
    }

    const db = await this._openDb();
    try {
      const now = Date.now();
      const id = crypto.randomUUID();
      let targetListId = "inbox";
      if (listId) {
        const hit = db
          .prepare("SELECT id FROM task_lists WHERE id = ? AND is_deleted = 0")
          .get(listId);
        if (hit) targetListId = hit.id;
      }
      const cols = new Set(
        db.prepare("PRAGMA table_info(tasks)").all().map((c) => c.name),
      );
      db.exec("BEGIN IMMEDIATE;");
      try {
        if (cols.has("is_fixed")) {
          db.prepare(
            `INSERT INTO tasks (
              id, list_id, title, notes, priority, due_date, reminder_at,
              repeat_rule, is_completed, completed_at, created_at, updated_at,
              is_pinned, is_fixed, is_trashed, is_deleted
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, 0, NULL, ?, ?, 0, ?, 0, 0)`,
          ).run(id, targetListId, cleanTitle, String(notes || ""), pri, dueMs, remMs, repeat, now, now, fixedFlag ? 1 : 0);
        } else {
          db.prepare(
            `INSERT INTO tasks (
              id, list_id, title, notes, priority, due_date, reminder_at,
              repeat_rule, is_completed, completed_at, created_at, updated_at,
              is_pinned, is_trashed, is_deleted
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, 0, NULL, ?, ?, 0, 0, 0)`,
          ).run(id, targetListId, cleanTitle, String(notes || ""), pri, dueMs, remMs, repeat, now, now);
        }
        if (cleanSubtasks.length) {
          const insSub = db.prepare(
            `INSERT INTO subtasks (id, task_id, title, is_completed, sort_order, updated_at, is_deleted)
             VALUES (?, ?, ?, 0, ?, ?, 0)`,
          );
          cleanSubtasks.forEach((stTitle, idx) => {
            insSub.run(crypto.randomUUID(), id, stTitle, idx, now);
          });
        }
        db.exec("COMMIT;");
      } catch (err) {
        db.exec("ROLLBACK;");
        throw err;
      }
      const row = db.prepare("SELECT * FROM tasks WHERE id = ?").get(id);
      const subRows = db
        .prepare("SELECT id, title, is_completed, sort_order FROM subtasks WHERE task_id = ? AND is_deleted = 0 ORDER BY sort_order ASC")
        .all(id)
        .map((s) => ({
          id: s.id,
          title: s.title,
          isCompleted: Boolean(s.is_completed),
          sortOrder: s.sort_order,
        }));
      return { mode: "sqlite-offline", task: mapTaskRow(row, subRows) };
    } finally {
      db.close();
    }
  }

  async updateTask(id, patch = {}) {
    if (!id) throw new Error("id is required");
    const body = {};
    if ("title" in patch) {
      const clean = String(patch.title || "").trim();
      if (!clean) throw new Error("title cannot be empty");
      body.title = clean;
    }
    if ("listId" in patch) body.listId = patch.listId;
    if ("notes" in patch) body.notes = String(patch.notes ?? "");
    if ("priority" in patch) body.priority = Math.max(0, Math.min(3, Number(patch.priority) || 0));
    if ("dueDate" in patch) body.dueDate = parseTimestampMs(patch.dueDate);
    if ("reminderAt" in patch) body.reminderAt = parseTimestampMs(patch.reminderAt);
    if ("repeatRule" in patch) body.repeatRule = patch.repeatRule;
    if ("isPinned" in patch) body.isPinned = Boolean(patch.isPinned);
    if ("isFixed" in patch) body.isFixed = Boolean(patch.isFixed);
    if ("isTrashed" in patch) body.isTrashed = Boolean(patch.isTrashed);
    const appendSubtasks = Array.isArray(patch.subtasks)
      ? patch.subtasks.map((s) => String(s ?? "").trim()).filter(Boolean)
      : [];
    if (appendSubtasks.length) body.subtasks = appendSubtasks;

    const live = await this._getLiveApi();
    if (live) {
      const res = await httpJson({
        ...live,
        method: "PATCH",
        reqPath: `/tasks/${encodeURIComponent(id)}`,
        body,
      });
      return { mode: "live-api", task: enrichTask(res.task) };
    }

    const db = await this._openDb();
    try {
      const existing = db
        .prepare("SELECT * FROM tasks WHERE id = ? AND is_deleted = 0")
        .get(id);
      if (!existing) throw new Error(`Task not found: ${id}`);

      const now = Date.now();
      let nextListId = existing.list_id;
      if ("listId" in body && body.listId) {
        const hit = db
          .prepare("SELECT id FROM task_lists WHERE id = ? AND is_deleted = 0")
          .get(body.listId);
        if (hit) nextListId = hit.id;
      }

      const cols = new Set(
        db.prepare("PRAGMA table_info(tasks)").all().map((c) => c.name),
      );
      db.exec("BEGIN IMMEDIATE;");
      try {
        if (cols.has("is_fixed")) {
          db.prepare(
            `UPDATE tasks SET
              list_id = ?, title = ?, notes = ?, priority = ?,
              due_date = ?, reminder_at = ?, repeat_rule = ?,
              is_pinned = ?, is_fixed = ?, is_trashed = ?, updated_at = ?
             WHERE id = ?`,
          ).run(
            nextListId,
            "title" in body ? body.title : existing.title,
            "notes" in body ? body.notes : existing.notes,
            "priority" in body ? body.priority : existing.priority,
            "dueDate" in body ? body.dueDate : existing.due_date,
            "reminderAt" in body ? body.reminderAt : existing.reminder_at,
            "repeatRule" in body ? body.repeatRule : existing.repeat_rule,
            "isPinned" in body ? (body.isPinned ? 1 : 0) : existing.is_pinned,
            "isFixed" in body ? (body.isFixed ? 1 : 0) : (existing.is_fixed ?? 0),
            "isTrashed" in body ? (body.isTrashed ? 1 : 0) : existing.is_trashed,
            now,
            id,
          );
        } else {
          db.prepare(
            `UPDATE tasks SET
              list_id = ?, title = ?, notes = ?, priority = ?,
              due_date = ?, reminder_at = ?, repeat_rule = ?,
              is_pinned = ?, is_trashed = ?, updated_at = ?
             WHERE id = ?`,
          ).run(
            nextListId,
            "title" in body ? body.title : existing.title,
            "notes" in body ? body.notes : existing.notes,
            "priority" in body ? body.priority : existing.priority,
            "dueDate" in body ? body.dueDate : existing.due_date,
            "reminderAt" in body ? body.reminderAt : existing.reminder_at,
            "repeatRule" in body ? body.repeatRule : existing.repeat_rule,
            "isPinned" in body ? (body.isPinned ? 1 : 0) : existing.is_pinned,
            "isTrashed" in body ? (body.isTrashed ? 1 : 0) : existing.is_trashed,
            now,
            id,
          );
        }
        if (appendSubtasks.length) {
          const maxRow = db
            .prepare("SELECT COALESCE(MAX(sort_order), -1) AS m FROM subtasks WHERE task_id = ? AND is_deleted = 0")
            .get(id);
          let nextOrder = (maxRow?.m ?? -1) + 1;
          const insSub = db.prepare(
            `INSERT INTO subtasks (id, task_id, title, is_completed, sort_order, updated_at, is_deleted)
             VALUES (?, ?, ?, 0, ?, ?, 0)`,
          );
          for (const stTitle of appendSubtasks) {
            insSub.run(crypto.randomUUID(), id, stTitle, nextOrder++, now);
          }
        }
        db.exec("COMMIT;");
      } catch (err) {
        db.exec("ROLLBACK;");
        throw err;
      }
      const row = db.prepare("SELECT * FROM tasks WHERE id = ?").get(id);
      const subRows = db
        .prepare("SELECT id, title, is_completed, sort_order FROM subtasks WHERE task_id = ? AND is_deleted = 0 ORDER BY sort_order ASC")
        .all(id)
        .map((s) => ({
          id: s.id,
          title: s.title,
          isCompleted: Boolean(s.is_completed),
          sortOrder: s.sort_order,
        }));
      return { mode: "sqlite-offline", task: mapTaskRow(row, subRows) };
    } finally {
      db.close();
    }
  }

  async completeTask(id) {
    if (!id) throw new Error("id is required");
    const live = await this._getLiveApi();
    if (live) {
      await httpJson({
        ...live,
        method: "POST",
        reqPath: `/tasks/${encodeURIComponent(id)}/complete`,
      });
      return { mode: "live-api", id, isCompleted: true };
    }

    const db = await this._openDb();
    try {
      const existing = db
        .prepare("SELECT * FROM tasks WHERE id = ? AND is_deleted = 0")
        .get(id);
      if (!existing) throw new Error(`Task not found: ${id}`);
      const now = Date.now();
      db.exec("BEGIN IMMEDIATE;");
      try {
        db.prepare(
          "UPDATE tasks SET is_completed = 1, completed_at = ?, updated_at = ? WHERE id = ?",
        ).run(now, now, id);
        db.exec("COMMIT;");
      } catch (err) {
        db.exec("ROLLBACK;");
        throw err;
      }
      return { mode: "sqlite-offline", id, isCompleted: true };
    } finally {
      db.close();
    }
  }

  async deleteTask(id) {
    if (!id) throw new Error("id is required");
    const live = await this._getLiveApi();
    if (live) {
      await httpJson({
        ...live,
        method: "DELETE",
        reqPath: `/tasks/${encodeURIComponent(id)}`,
      });
      return { mode: "live-api", id, isTrashed: true };
    }
    await this.updateTask(id, { isTrashed: true });
    return { mode: "sqlite-offline", id, isTrashed: true };
  }

  async listCourses({ date } = {}) {
    const live = await this._getLiveApi();
    if (live) {
      const qs = date ? `?date=${encodeURIComponent(date)}` : "";
      const res = await httpJson({
        ...live,
        method: "GET",
        reqPath: `/courses${qs}`,
      });
      return {
        mode: "live-api",
        settings: res.settings || null,
        courses: res.courses || [],
      };
    }

    const db = await this._openDb();
    try {
      const exists = db
        .prepare("SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'courses'")
        .get();
      if (!exists) return { mode: "sqlite-offline", courses: [] };
      const rows = db
        .prepare(
          "SELECT * FROM courses WHERE is_deleted = 0 ORDER BY weekday ASC, start_section ASC, name ASC",
        )
        .all();
      const courses = rows.map((r) => {
        let weeks = [];
        try {
          weeks = JSON.parse(r.weeks_json || "[]");
        } catch {
          weeks = [];
        }
        return {
          id: r.id,
          name: r.name,
          teacher: r.teacher || "",
          location: r.location || "",
          weekday: r.weekday,
          startSection: r.start_section,
          endSection: r.end_section,
          weeks,
          colorValue: r.color_value,
          notes: r.notes || "",
          updatedAt: r.updated_at,
        };
      });
      return { mode: "sqlite-offline", courses };
    } finally {
      db.close();
    }
  }

  async importCourses({ courses = [], replace = false } = {}) {
    if (!Array.isArray(courses) || courses.length === 0) {
      throw new Error("courses array is required");
    }
    const live = await this._getLiveApi();
    if (live) {
      const res = await httpJson({
        ...live,
        method: "POST",
        reqPath: "/courses/import",
        body: { courses, replace: Boolean(replace) },
      });
      return { mode: "live-api", ...res };
    }

    const db = await this._openDb();
    try {
      const now = Date.now();
      db.exec(`
        CREATE TABLE IF NOT EXISTS courses (
          id TEXT PRIMARY KEY,
          name TEXT NOT NULL,
          teacher TEXT NOT NULL DEFAULT '',
          location TEXT NOT NULL DEFAULT '',
          weekday INTEGER NOT NULL,
          start_section INTEGER NOT NULL,
          end_section INTEGER NOT NULL,
          weeks_json TEXT NOT NULL DEFAULT '[]',
          color_value INTEGER NOT NULL DEFAULT 4283590302,
          notes TEXT NOT NULL DEFAULT '',
          updated_at INTEGER NOT NULL,
          is_deleted INTEGER NOT NULL DEFAULT 0
        )
      `);
      db.exec("BEGIN IMMEDIATE;");
      try {
        if (replace) {
          db.prepare("UPDATE courses SET is_deleted = 1, updated_at = ? WHERE is_deleted = 0").run(now);
        }
        const ins = db.prepare(
          `INSERT OR REPLACE INTO courses (
            id, name, teacher, location, weekday, start_section, end_section,
            weeks_json, color_value, notes, updated_at, is_deleted
          ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 0)`,
        );
        let imported = 0;
        for (const c of courses) {
          const name = String(c?.name || "").trim();
          if (!name) continue;
          const id = c.id || crypto.randomUUID();
          const weekday = Math.max(1, Math.min(7, Number(c.weekday) || 1));
          const startSec = Math.max(1, Math.min(16, Number(c.startSection) || 1));
          const endSec = Math.max(startSec, Math.min(16, Number(c.endSection) || startSec));
          const weeks = Array.isArray(c.weeks) ? c.weeks.map(Number).filter((w) => w > 0) : [];
          ins.run(
            id,
            name,
            String(c.teacher || ""),
            String(c.location || ""),
            weekday,
            startSec,
            endSec,
            JSON.stringify(weeks),
            Number(c.colorValue) || 4283590302,
            String(c.notes || ""),
            now,
          );
          imported += 1;
        }
        db.exec("COMMIT;");
        return { mode: "sqlite-offline", ok: true, imported, replace: Boolean(replace) };
      } catch (err) {
        db.exec("ROLLBACK;");
        throw err;
      }
    } finally {
      db.close();
    }
  }
}
