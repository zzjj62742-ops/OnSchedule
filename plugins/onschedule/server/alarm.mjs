import { execFileSync } from "node:child_process";
import crypto from "node:crypto";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { formatLocalDateTime, parseTimestampMs } from "./store.mjs";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const PLUGIN_ROOT = path.resolve(__dirname, "..");

function defaultPowerShellRunner(script) {
  const encoded = Buffer.from(script, "utf16le").toString("base64");
  return execFileSync(
    "powershell.exe",
    ["-NoProfile", "-NonInteractive", "-EncodedCommand", encoded],
    { encoding: "utf8", windowsHide: true, timeout: 15000 },
  );
}

function psQuote(value) {
  return `'${String(value ?? "").replace(/'/g, "''")}'`;
}

function safeTaskName(alarmId) {
  return `OnScheduleAlarm_${String(alarmId).replace(/[^a-zA-Z0-9_-]/g, "").slice(0, 48)}`;
}

export class WindowsAlarmManager {
  constructor(options = {}) {
    this.stateFile =
      options.stateFile || path.join(PLUGIN_ROOT, "state", "alarms.json");
    this.scriptPath =
      options.scriptPath || path.join(__dirname, "fire_alarm.ps1");
    this.soundPath =
      options.soundPath || path.join(PLUGIN_ROOT, "assets", "alarm.wav");
    this.discoveryPath = options.discoveryPath || "";
    this.runPs = options.runPs || defaultPowerShellRunner;
  }

  _load() {
    if (!fs.existsSync(this.stateFile)) return [];
    try {
      const data = JSON.parse(fs.readFileSync(this.stateFile, "utf8"));
      return Array.isArray(data) ? data : [];
    } catch {
      return [];
    }
  }

  _save(items) {
    fs.mkdirSync(path.dirname(this.stateFile), { recursive: true });
    const tmp = `${this.stateFile}.tmp`;
    fs.writeFileSync(tmp, JSON.stringify(items, null, 2), "utf8");
    fs.renameSync(tmp, this.stateFile);
  }

  list({ includePast = false } = {}) {
    const now = Date.now();
    const all = this._load();
    return includePast ? all : all.filter((a) => a.triggerAt > now - 60_000);
  }

  setAlarm({ id, taskId = "", title, body = "", triggerAt, repeat = 2, repeatRule = "none" }) {
    let triggerMs = parseTimestampMs(triggerAt);
    if (triggerMs == null) throw new Error("triggerAt is required");
    const allowedRules = new Set(["none", "daily", "weekdays", "weekly", "monthly", "yearly"]);
    const rule = allowedRules.has(repeatRule) ? repeatRule : "none";
    const isRecurringTrigger = rule === "daily" || rule === "weekdays" || rule === "weekly";

    if (triggerMs <= Date.now()) {
      if (!isRecurringTrigger) {
        throw new Error("闹钟时间必须在当前时间之后");
      }
      const next = new Date(triggerMs);
      const now = Date.now();
      while (next.getTime() <= now) {
        next.setDate(next.getDate() + (rule === "weekly" ? 7 : 1));
      }
      triggerMs = next.getTime();
    }

    const alarmId =
      id ||
      (taskId
        ? `task_${crypto.createHash("sha1").update(taskId).digest("hex").slice(0, 12)}`
        : `alm_${crypto.randomBytes(6).toString("hex")}`);
    const taskName = safeTaskName(alarmId);
    const cleanTitle = String(title || "如期清单 · 闹钟提醒").trim();
    const cleanBody = String(body || "设定的日程时间到了").trim();
    const repeats = Math.max(1, Math.min(5, Number(repeat) || 2));

    const args = [
      "-NoProfile",
      "-NonInteractive",
      "-WindowStyle",
      "Hidden",
      "-ExecutionPolicy",
      "Bypass",
      "-File",
      `"${this.scriptPath}"`,
      "-Title",
      `"${cleanTitle.replace(/"/g, "'")}"`,
      "-Body",
      `"${cleanBody.replace(/"/g, "'")}"`,
      "-SoundPath",
      `"${this.soundPath}"`,
      "-Repeat",
      String(repeats),
    ];
    if (taskId) {
      args.push("-TaskId", `"${String(taskId).replace(/"/g, "")}"`);
    }
    if (!isRecurringTrigger && rule === "none") {
      args.push("-ExpectedMs", String(triggerMs));
    }
    if (this.discoveryPath) {
      args.push("-DiscoveryPath", `"${this.discoveryPath}"`);
    }

    const argString = args.join(" ");
    const isoUtc = new Date(triggerMs).toISOString();
    const weekdays = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"];
    const triggerDay = weekdays[new Date(triggerMs).getDay()];
    let triggerExpr = "New-ScheduledTaskTrigger -Once -At $at";
    if (rule === "daily") {
      triggerExpr = "New-ScheduledTaskTrigger -Daily -At $at";
    } else if (rule === "weekdays") {
      triggerExpr = "New-ScheduledTaskTrigger -Weekly -DaysOfWeek Monday,Tuesday,Wednesday,Thursday,Friday -At $at";
    } else if (rule === "weekly") {
      triggerExpr = `New-ScheduledTaskTrigger -Weekly -DaysOfWeek ${triggerDay} -At $at`;
    }

    const ps = `
$ErrorActionPreference = 'Stop'
$at = [DateTimeOffset]::Parse(${psQuote(isoUtc)}).LocalDateTime
$action = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument ${psQuote(argString)}
$trigger = ${triggerExpr}
$settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable -ExecutionTimeLimit (New-TimeSpan -Minutes 2)
Register-ScheduledTask -TaskName ${psQuote(taskName)} -Action $action -Trigger $trigger -Settings $settings -Description ${psQuote(`OnSchedule: ${cleanTitle}`)} -Force | Out-Null
`;
    this.runPs(ps);

    const record = {
      id: alarmId,
      taskId: taskId || null,
      taskName,
      title: cleanTitle,
      body: cleanBody,
      triggerAt: triggerMs,
      triggerAtLocal: formatLocalDateTime(triggerMs),
      repeat: repeats,
      repeatRule: rule,
      createdAt: Date.now(),
      ...(rule === "monthly" || rule === "yearly"
        ? { note: "Windows 任务计划暂仅设了最近一次触发，如期清单打开后会继续调度后续周期" }
        : {}),
    };
    const next = this._load().filter(
      (a) => a.id !== alarmId && !(taskId && a.taskId === taskId),
    );
    next.push(record);
    next.sort((a, b) => a.triggerAt - b.triggerAt);
    this._save(next);
    return record;
  }

  cancelById(alarmId) {
    const list = this._load();
    const match = list.find((a) => a.id === alarmId);
    const taskName = match?.taskName || safeTaskName(alarmId);
    try {
      this.runPs(
        `Unregister-ScheduledTask -TaskName ${psQuote(taskName)} -Confirm:$false -ErrorAction SilentlyContinue | Out-Null`,
      );
    } catch {
      // Ignore if already removed by user
    }
    const remaining = list.filter((a) => a.id !== alarmId);
    this._save(remaining);
    return { canceled: Boolean(match), id: alarmId, taskName };
  }

  cancelForTask(taskId) {
    if (!taskId) return { canceled: 0 };
    const list = this._load();
    const matches = list.filter((a) => a.taskId === taskId);
    for (const m of matches) {
      this.cancelById(m.id);
    }
    return { canceled: matches.length };
  }
}
