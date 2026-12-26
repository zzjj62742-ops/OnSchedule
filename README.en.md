[简体中文](README.md) · **English** · [Website](https://zzjj62742-ops.github.io/OnSchedule/?lang=en) · [Support](https://zzjj62742-ops.github.io/OnSchedule/?lang=en#support) · [Sponsor on Afdian](https://ifdian.net/a/onschedule)

<div align="center">
  <img src="assets/app_icon.png" alt="OnSchedule" width="84" />
  <h1>OnSchedule · 如期清单</h1>
  <p>A local-first task manager for Windows and Android</p>
  <p>Work offline, keep files with tasks, and sync through your own WebDAV storage.</p>
</div>

[![GitHub Release](https://img.shields.io/github/v/release/zzjj62742-ops/OnSchedule?color=52669e&label=OnSchedule)](https://github.com/zzjj62742-ops/OnSchedule/releases/latest)

[Download the latest release](https://github.com/zzjj62742-ops/OnSchedule/releases/latest) · [Set up sync](#sync-and-backups) · [Changelog](CHANGELOG.md)

![Windows task list and details](docs/screenshots/main.png)

## Get started

- **Windows x64** — Extract the entire ZIP and run **OnSchedule.exe**. Keep the data folder and DLLs beside it.
- **Android** — Open the APK and follow the system prompts. If the new app installs alongside a legacy package, back up or sync first. Check that the new app has your tasks before removing the old one.

## Updates

Starting with **v3.8.10**, both apps check for releases without downloading installers. If a previous version does not show a notice, open **Settings → Check for updates**.

| Choice | What happens |
| --- | --- |
| Later | Hides reminders for this release. You can still check manually. |
| Update and install | Downloads and verifies the package. Windows installs and restarts. Android asks you to confirm in the system installer. |

## Tasks and lists

Open **Today** to review due and overdue tasks. The sidebar also contains completed tasks and Trash. Use **+** beside Inbox to create a list. Tasks without a chosen list go to the default list.

Right-click a custom list on Windows or long-press it on Android to rename it, change its color under **Style**, or delete it. Deleting a list moves its tasks to the default list. Use the arrow on the Windows divider to collapse the sidebar. Switching pages keeps your choice.

**Windows shortcuts** · Ctrl+N creates a task · Ctrl+F searches · Ctrl+R syncs · Ctrl+V pastes an image into a task. You can also drag files onto a task.

### Everyday tools

- **Reminders** — Choose a default reminder time under Settings or set a reminder for one task. On Android, nightly system alarm sync uses concise `如期 · <title>` labels and automatically catches up missing today/tomorrow alarms on launch or WebDAV sync. On Chinese ROMs (MIUI/HyperOS, ColorOS, OriginOS, EMUI), open **Settings → Sound, reminders & notifications** to grant exact alarms, overlay permission, unrestricted battery usage, Autostart, and Background pop-up.
- **Attachments** — Open an image to zoom or browse nearby images. On Windows, right-click to copy or save the file and press Esc to close the preview.
- **Desktop** — Press Alt+Q to capture a task from another window. Configure startup and tray behavior in Windows settings.
- **Android widget** — Open the app once before adding the OnSchedule widget to your home screen.
- **Personalization** — Choose the language and light or dark appearance on each device.

## Android

<p align="center">
<img src="docs/screenshots/mobile.png" width="31%" alt="Tasks" />
<img src="docs/screenshots/drawer.png" width="31%" alt="Lists" />
<img src="docs/screenshots/focus.png" width="31%" alt="Focus" />
</p>

## Timetable & Focus

- **Class timetable (updated in v5.1.0)**: Dedicated weekly grid view (Mon–Sun × 12 sections) with week switching, odd/even weeks, 4 university bell-schedule presets & per-period editing, holiday/makeup-day overrides, multi-semester archives, optional pre-class reminders (integrated with Android system alarms), and a collapsible "Today's classes" banner at the top of Today.
  - **Import**: Built-in searchable picker for **67 universities** (with online search fallback, custom portals, and recommended bell schedules); Android in-app WebView portal importer (with **Desktop UA toggle** & card fallback); both platforms also support **Excel (`.xlsx`)**, **WakeUp (`.wakeup_schedule`)**, `.ics`, manual entry, and AI plugin import.
  - **Backup & manual-only sync**: Courses, timetable settings, and semester archives are included in full ZIP backups and standalone `courses.json` manual WebDAV sync, keeping free WebDAV bandwidth usage minimal.

## Focus and views

Choose a task above the hourglass or start a free focus session. Select a duration, then start the timer. Pause, resume, reset or switch music while you work.

<details><summary>Windows previews · focus, dark mode, calendar and attachment preview</summary>

![Focus timer](docs/screenshots/focus_desktop.png)
![Dark mode](docs/screenshots/dark.png)
![Calendar](docs/screenshots/calendar.png)

![Attachment preview](docs/screenshots/image_preview.png)

</details>

Previews use sample data rendered with the v3.8.10 Flutter UI. The hourglass outline adapts [hourglass_widget](https://github.com/Sewmina7/hourglass_widget) by Playpool Studios under the [MIT license](assets/licenses/hourglass_widget.txt).

## Sync and backups

1. Open **Settings → Sync & data management** on both devices. Enter the same WebDAV server and account. For [Jianguoyun](https://www.jianguoyun.com/), use https://dav.jianguoyun.com/dav/ and an app password generated in account security settings.
2. Save the settings and click the cloud on the task page. Green means success, blue means syncing and yellow means failure.
3. When a server lacks a strong version identifier, the app tries an exclusive WebDAV lock. If the server does not support locking, use compatibility writes and avoid syncing devices simultaneously. You can revoke remembered permission in sync settings.

Export a ZIP backup with attachments before changing devices. If a sync conflict appears, restore a separate copy or skip it. Either choice keeps the current task.

## AI Plugin Integration (Antigravity)

OnSchedule Windows includes a local-only API that pairs with the bundled Antigravity plugin (updated in **v4.2.0**):
- **Light chat capture**: Prompts with clickable confirmation cards when personal tasks or deadlines come up, offering three default reminder presets (30 min before / 20:00 the day before / 20:00 a week before).
- **Schedule-aware writes & subtasks**: Checks ±3 days around the target date plus overdue unfinished tasks from the past 7 days before writing, offering gentle reschedule hints while strictly protecting `isFixed` events; supports writing multi-step checklists directly into `subtasks`.
- **Non-intrusive reminders**: Writes `reminderAt` directly into OnSchedule so desktop and mobile apps handle reminders naturally (no intrusive Windows Task Scheduler popups when the app is closed).
- **Optional nightly check-in**: The one-click installer also installs a standalone **Daily Check-in** automation (disabled by default in Antigravity Automations, runs at 22:00 once enabled) to review unfinished tasks with choices to complete, drop, work a bit longer, move to tomorrow, or let AI suggest a slot.

**One-click install (Windows)**: Download `OnSchedule-Antigravity-Plugin-v*.zip` from [Releases](../../releases), extract it, and run inside the `onschedule` folder:

```powershell
powershell -ExecutionPolicy Bypass -File .\install.ps1
```

## Privacy & Data Security

- **Zero telemetry**: OnSchedule contains no analytics, advertising, or tracking SDKs.
- **Local-first storage**: Tasks, timetables, and attachments stay on your device; sync only talks to the WebDAV server you configure.
- **Credential safety**: WebDAV passwords are stored via OS secure storage (`flutter_secure_storage`). The Android timetable WebView never stores school portal credentials.

## Build locally

Use Flutter 3.27.x and Dart. The app uses Material 3, SQLite, shared_preferences, window_manager, tray_manager and flutter_local_notifications.

```bash
flutter create --platforms=windows,android --org com.onschedule --project-name onschedule .
flutter pub get
flutter devices
```

On Windows, remove `this->Show();` from the first-frame callback in `windows/runner/flutter_window.cpp` so the app controls startup visibility. Run [prepare_tray.ps1](tool/prepare_tray.ps1) after the first dependency install, then run `flutter pub get` again and `flutter run -d windows`.

For Android, run `flutter run -d DEVICE_ID` with the ID reported by Flutter. See the [build workflow](.github/workflows/build.yml) for the native widget, notification permissions and release signing steps. The basic scaffold omits the widget.

---

Copyright © 2026. All rights reserved. The project code is provided for viewing only. Commercial use and redistribution require permission.
