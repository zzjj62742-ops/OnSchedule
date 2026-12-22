[简体中文](README.md) · **English** · [Website](https://zzjj62742-ops.github.io/OnSchedule/?lang=en) · [Support](https://zzjj62742-ops.github.io/OnSchedule/?lang=en#support) · [Sponsor on Afdian](https://ifdian.net/a/onschedule)

<div align="center">
  <img src="assets/app_icon.png" alt="OnSchedule" width="84" />
  <h1>OnSchedule · 如期清单</h1>
  <p>A local-first task manager for Windows and Android</p>
  <p>Work offline, keep files with tasks, and sync through your own WebDAV storage.</p>
</div>

Android builds with `com.onschedule.onschedule` install separately from the old app. Back up or sync first, then restore and verify your tasks before uninstalling the old app.

## Get started

[Download the latest release](https://github.com/zzjj62742-ops/OnSchedule/releases/latest) · [Set up sync](#set-up-sync) · [Changelog in Chinese](CHANGELOG.md)

| Platform | Download | Installation |
| --- | --- | --- |
| Windows x64 | OnSchedule-Windows-x64-*.zip | Extract the entire archive and run **OnSchedule.exe**. |
| Android | OnSchedule-Android-*.apk | Open the APK and confirm installation in Android. |

Choose System, 简体中文 or English under Settings & sync → Language. Chinese quick-entry phrases and older release notes remain in Chinese. You can start offline and configure sync later.

![Desktop task list with sidebar and task details](docs/screenshots/main.png)

## Plan your day

- **Today (今日任务)** opens at startup and shows unfinished tasks due today in local time and overdue tasks. New tasks here default to today at **18:00**.
- **All tasks (全部任务)** includes overdue, future and undated tasks. You can leave the date blank. When you pick a due date, the time defaults to **18:00**.
- **View (视图)** switches between month (月历视图) and week (周历视图). Use the arrows to browse and **今天** to return to today.
- **Quick entry** recognizes Chinese dates. In All tasks, enter `明天下午3点开组会` to create a task called `开组会` with a deadline and reminder for tomorrow at 15:00.

Pin tasks, organize them in colored lists, add subtasks or set daily, weekday, weekly, monthly or yearly repeats. Smart sorting puts pinned items first, then prioritizes overdue tasks, today's tasks and high-priority work. You can also sort by due time or priority. Trash stays until manually emptied. Sync removes deletion markers older than 30 days after permanent deletion.

<details><summary>Dark mode, calendar and phone layouts</summary>

![Dark mode](docs/screenshots/dark.png)
![Monthly calendar](docs/screenshots/calendar.png)

<img src="docs/screenshots/mobile.png" width="36%" alt="Mobile tasks" />
<img src="docs/screenshots/focus.png" width="36%" alt="Mobile focus timer" />

Screenshots use sample data rendered by Flutter tests. Some labels may differ from the latest release.

</details>

## Focus and reminders

Open **番茄钟** and choose a task or free focus (自由专注). Tap the countdown to change the default 25 minutes. Custom sessions range from one second to 180 minutes. Start, pause and resume while browsing other views. The duration is saved locally. Quitting the process ends the session.

![Hourglass focus timer](docs/screenshots/focus_desktop.png)

The glass outline is adapted from Playpool Studios' [hourglass_widget](https://github.com/Sewmina7/hourglass_widget/tree/620e471ef5fc6485c972e8e445de4d42ed12769b) under the [MIT license](assets/licenses/hourglass_widget.txt).

Tasks with a deadline and no explicit reminder normally trigger at 08:00 on the due date. Choose 06:00, 07:00, 08:00 or off in settings. Earlier deadlines and tasks added after the morning reminder use the deadline itself. An explicit reminder takes precedence.

On Android, allow exact alarms in settings for more precise reminders. Open the app once before adding the home screen widget, which shows up to four tasks. On Windows, configure startup, silent launch and minimize-to-tray separately.

## Files and shortcuts

Attach images or files with **+**. On Windows, drag files into a task or paste a screenshot. Open an image to zoom or browse, then press Esc to close it. Right-click attachments to copy or save them.

| Windows shortcut | Action |
| --- | --- |
| Ctrl+N | New task |
| Ctrl+F | Search |
| Ctrl+R | Sync now |
| Ctrl+V | Paste a screenshot into a task |

![Image preview](docs/screenshots/image_preview.png)

## Set up sync

1. Create an app password with your WebDAV provider. For [Nutstore](https://www.jianguoyun.com/), go to **账户信息 → 安全选项 → 第三方应用管理 → 添加应用** and enter OnSchedule.
2. Open **Settings & sync (设置与同步)** via **⋯ → Settings** in the top right. Enter the WebDAV URL, account and app password. Nutstore uses `https://dav.jianguoyun.com/dav/` and your account email.
3. Use the same folder on both devices. New setups default to `OnSchedule`. Keep the existing remote folder on upgraded devices.
4. Test the connection (测试连接), then save and sync (保存并立即同步). Add a task on Windows, press Ctrl+R and sync on Android to check that it appears.

Tasks live in local SQLite storage. Attachments sync through WebDAV and are cached locally. If both devices edit a task offline, the newer edit takes precedence. Settings shows the last 30 sync results and up to 50 local conflict versions. Restore a copy (恢复副本) creates a separate task without subtasks or attachments.

**Backups** include lists, tasks, subtasks and original files in an unencrypted ZIP, limited to 128 MiB uncompressed. Sync missing attachments first. Restore checks file sizes and SHA-256 and overwrites records with matching IDs. Export your current data before restoring. Legacy JSON imports omit original files.

## Updates

Enable automatic downloads (自动下载更新) to check at launch and every six hours while running. Downloads are checked for size and SHA-256. Review release notes before installing or open 更新说明 in settings afterward.

- Windows needs a writable application directory. Choose 重启更新 to restart and apply the update.
- Android requires system confirmation. If you dismiss the banner, open 设置与同步 and choose 安装新版.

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
