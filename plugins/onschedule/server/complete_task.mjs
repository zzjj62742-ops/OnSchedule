import { OnScheduleStore, defaultPaths } from "./store.mjs";
import { WindowsAlarmManager } from "./alarm.mjs";

const taskId = process.argv[2];
if (!taskId) {
  process.exit(1);
}

const paths = defaultPaths();
const store = new OnScheduleStore(paths);
const alarms = new WindowsAlarmManager({ discoveryPath: paths.discoveryPath });

try {
  await store.completeTask(taskId);
  alarms.cancelForTask(taskId);
  process.exit(0);
} catch (err) {
  console.error(err?.message || err);
  process.exit(1);
}
