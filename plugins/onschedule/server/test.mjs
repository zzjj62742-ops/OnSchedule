import assert from "node:assert/strict";
import { spawn } from "node:child_process";
import fs from "node:fs";
import http from "node:http";
import os from "node:os";
import path from "node:path";
import { DatabaseSync } from "node:sqlite";
import { fileURLToPath } from "node:url";
import { OnScheduleStore, formatLocalDate } from "./store.mjs";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const tmpRoot = fs.mkdtempSync(path.join(os.tmpdir(), "onschedule-mcp-test-"));

try {
  // 1. Offline SQLite tests (isolated temp DB matching OnSchedule schema)
  const dbPath = path.join(tmpRoot, "onschedule.db");
  const discoveryPath = path.join(tmpRoot, "local_api.json");
  const initDb = new DatabaseSync(dbPath);
  initDb.exec(`
    CREATE TABLE task_lists (
      id TEXT PRIMARY KEY,
      name TEXT NOT NULL,
      color_value INTEGER NOT NULL,
      sort_order INTEGER NOT NULL DEFAULT 0,
      updated_at INTEGER NOT NULL,
      is_deleted INTEGER NOT NULL DEFAULT 0
    );
    CREATE TABLE tasks (
      id TEXT PRIMARY KEY,
      list_id TEXT NOT NULL,
      title TEXT NOT NULL,
      notes TEXT NOT NULL DEFAULT '',
      priority INTEGER NOT NULL DEFAULT 0,
      due_date INTEGER,
      reminder_at INTEGER,
      repeat_rule TEXT NOT NULL DEFAULT 'none',
      is_completed INTEGER NOT NULL DEFAULT 0,
      completed_at INTEGER,
      created_at INTEGER NOT NULL,
      updated_at INTEGER NOT NULL,
      is_pinned INTEGER NOT NULL DEFAULT 0,
      is_trashed INTEGER NOT NULL DEFAULT 0,
      is_deleted INTEGER NOT NULL DEFAULT 0
    );
    CREATE TABLE subtasks (
      id TEXT PRIMARY KEY,
      task_id TEXT NOT NULL,
      title TEXT NOT NULL,
      is_completed INTEGER NOT NULL DEFAULT 0,
      sort_order INTEGER NOT NULL DEFAULT 0,
      updated_at INTEGER NOT NULL,
      is_deleted INTEGER NOT NULL DEFAULT 0
    );
  `);
  initDb
    .prepare("INSERT INTO task_lists VALUES ('inbox', '默认清单', 0, 0, ?, 0), ('work', '工作', 4282872570, 1, ?, 0)")
    .run(Date.now(), Date.now());
  initDb.exec("ALTER TABLE tasks ADD COLUMN is_fixed INTEGER NOT NULL DEFAULT 0;");
  initDb.close();

  const store = new OnScheduleStore({ dbPath, discoveryPath });
  const st0 = await store.status();
  assert.equal(st0.mode, "sqlite-offline");
  assert.equal(st0.dbExists, true);

  const lists0 = await store.listLists();
  assert.equal(lists0.mode, "sqlite-offline");
  assert.equal(lists0.lists.length, 2);

  const dueMs = Date.now() + 3_600_000;
  const remMs = dueMs - 15 * 60_000;
  const created = await store.addTask({
    title: "测试会议",
    listId: "work",
    notes: "带笔记本",
    priority: 2,
    dueDate: new Date(dueMs).toISOString(),
    reminderAt: new Date(remMs).toISOString(),
    subtasks: ["准备PPT", "带转接头"],
  });
  assert.equal(created.mode, "sqlite-offline");
  assert.equal(created.task.listId, "work");
  assert.equal(created.task.title, "测试会议");
  assert.equal(created.task.subtasks.length, 2);
  assert.equal(created.task.subtasks[0].title, "准备PPT");

  const todayStr = formatLocalDate(dueMs);
  const queried = await store.listTasks({ date: todayStr });
  assert.equal(queried.tasks.length, 1);
  assert.equal(queried.tasks[0].title, "测试会议");

  const updated = await store.updateTask(created.task.id, {
    title: "测试会议（改期）",
    notes: "带充电器",
  });
  assert.equal(updated.task.title, "测试会议（改期）");

  const done = await store.completeTask(created.task.id);
  assert.equal(done.isCompleted, true);
  assert.equal((await store.listTasks({ date: todayStr })).tasks.length, 0);
  assert.equal(
    (await store.listTasks({ date: todayStr, includeCompleted: true })).tasks.length,
    1,
  );

  const trashed = await store.deleteTask(created.task.id);
  assert.equal(trashed.isTrashed, true);

  // isFixed & range queries (week/month time-management review)
  const fixedTask = await store.addTask({
    title: "固定组会",
    dueDate: new Date(dueMs + 2 * 86_400_000).toISOString(),
    isFixed: true,
  });
  assert.equal(fixedTask.task.isFixed, true);
  await store.addTask({ title: "未排期弹性任务" });
  const rangeStart = formatLocalDate(dueMs + 86_400_000);
  const rangeEnd = formatLocalDate(dueMs + 5 * 86_400_000);
  const rangedOnly = await store.listTasks({ dateFrom: rangeStart, dateTo: rangeEnd });
  assert.equal(rangedOnly.tasks.length, 1);
  assert.equal(rangedOnly.tasks[0].isFixed, true);
  const rangedWithUnscheduled = await store.listTasks({
    dateFrom: rangeStart,
    dateTo: rangeEnd,
    includeUnscheduled: true,
  });
  assert.equal(rangedWithUnscheduled.tasks.length, 2);
  console.log("PASS: offline SQLite CRUD, isFixed & range filter");

  // 2. Live HTTP API mode test
  const liveTasks = [];
  const token = "test-live-token";
  const server = http.createServer((req, res) => {
    res.setHeader("Content-Type", "application/json");
    if (req.url === "/health") {
      res.end(JSON.stringify({ ok: true, app: "OnSchedule", version: 1 }));
      return;
    }
    if (req.headers.authorization !== `Bearer ${token}`) {
      res.statusCode = 401;
      res.end(JSON.stringify({ ok: false, error: "Unauthorized" }));
      return;
    }
    if (req.method === "GET" && req.url === "/lists") {
      res.end(JSON.stringify({ ok: true, lists: [{ id: "inbox", name: "默认清单" }] }));
      return;
    }
    if (req.method === "POST" && req.url === "/tasks") {
      let raw = "";
      req.on("data", (c) => (raw += c));
      req.on("end", () => {
        const body = JSON.parse(raw);
        const t = { id: "live-1", listId: body.listId || "inbox", title: body.title, notes: body.notes || "", dueDate: body.dueDate, reminderAt: body.reminderAt };
        liveTasks.push(t);
        res.statusCode = 201;
        res.end(JSON.stringify({ ok: true, task: t }));
      });
      return;
    }
    if (req.method === "GET" && req.url?.startsWith("/tasks")) {
      res.end(JSON.stringify({ ok: true, tasks: liveTasks }));
      return;
    }
    res.statusCode = 404;
    res.end(JSON.stringify({ ok: false }));
  });
  await new Promise((resolve) => server.listen(0, "127.0.0.1", resolve));
  const { port } = server.address();
  fs.writeFileSync(discoveryPath, JSON.stringify({ port, token, pid: process.pid, dbPath }));
  try {
    const st1 = await store.status();
    assert.equal(st1.mode, "live-api");
    assert.equal(st1.liveApiPort, port);

    const addedLive = await store.addTask({ title: "实时日程", dueDate: dueMs, reminderAt: remMs });
    assert.equal(addedLive.mode, "live-api");
    assert.equal(addedLive.task.id, "live-1");

    const listedLive = await store.listTasks();
    assert.equal(listedLive.mode, "live-api");
    assert.equal(listedLive.tasks.length, 1);
    console.log("PASS: live HTTP API detection & CRUD");
  } finally {
    await new Promise((resolve) => server.close(resolve));
  }

  // 3. Full MCP stdio JSON-RPC handshake test (isolated temp APPDATA)
  const fakeSupportDir = path.join(tmpRoot, "com.onschedule", "onschedule");
  fs.mkdirSync(fakeSupportDir, { recursive: true });
  fs.copyFileSync(dbPath, path.join(fakeSupportDir, "onschedule.db"));
  const child = spawn(process.execPath, [path.join(__dirname, "index.mjs")], {
    stdio: ["pipe", "pipe", "pipe"],
    env: { ...process.env, APPDATA: tmpRoot },
  });
  const replies = new Map();
  let buf = "";
  let stderr = "";
  child.stderr.on("data", (d) => (stderr += d.toString()));
  child.stdout.on("data", (d) => {
    buf += d.toString();
    let idx;
    while ((idx = buf.indexOf("\n")) >= 0) {
      const line = buf.slice(0, idx).trim();
      buf = buf.slice(idx + 1);
      if (!line) continue;
      const msg = JSON.parse(line);
      if (msg.id != null && replies.has(msg.id)) {
        replies.get(msg.id)(msg);
        replies.delete(msg.id);
      }
    }
  });
  function rpc(id, method, params) {
    return new Promise((resolve, reject) => {
      const timer = setTimeout(() => reject(new Error(`RPC timeout: ${method}`)), 5000);
      replies.set(id, (msg) => {
        clearTimeout(timer);
        resolve(msg);
      });
      child.stdin.write(`${JSON.stringify({ jsonrpc: "2.0", id, method, params })}\n`);
    });
  }
  const initRes = await rpc(1, "initialize", { protocolVersion: "2024-11-05" });
  assert.equal(initRes.result.serverInfo.name, "onschedule-mcp");
  const listRes = await rpc(2, "tools/list", {});
  assert.equal(listRes.result.tools.length, 9);
  const statusRes = await rpc(3, "tools/call", {
    name: "onschedule_status",
    arguments: {},
  });
  const statusJson = JSON.parse(statusRes.result.content[0].text);
  assert.equal(statusJson.dbExists, true);
  assert.equal(stderr, "");
  child.kill();
  console.log("PASS: MCP stdio handshake, tools/list (9 tools), onschedule_status (read-only)");

  // 4. Concurrent-write guard: live PID with unreachable port refuses offline SQLite fallback
  const busyDiscovery = path.join(tmpRoot, "local_api_busy.json");
  fs.writeFileSync(
    busyDiscovery,
    JSON.stringify({ port: 1, token: "busy-tok", pid: process.pid, dbPath }),
  );
  const busyStore = new OnScheduleStore({ dbPath, discoveryPath: busyDiscovery });
  const busyStatus = await busyStore.status();
  assert.equal(busyStatus.mode, "live-api-busy");
  assert.equal(busyStatus.liveApiRunning, true);
  await assert.rejects(
    () => busyStore.addTask({ title: "不应直写SQLite" }),
    /阻止直写 SQLite/,
  );
  console.log("PASS: live PID guard blocks offline SQLite writes when API is unresponsive");
} finally {
  fs.rmSync(tmpRoot, { recursive: true, force: true });
}
