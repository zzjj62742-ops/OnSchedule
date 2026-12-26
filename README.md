**简体中文** · [English](README.en.md) · [官网](https://zzjj62742-ops.github.io/OnSchedule/?lang=zh) · [支持项目](https://zzjj62742-ops.github.io/OnSchedule/?lang=zh#support) · [爱发电赞助](https://ifdian.net/a/onschedule)

<div align="center">
  <img src="assets/app_icon.png" alt="如期清单 OnSchedule" width="84" />
  <h1>如期清单 (OnSchedule)</h1>
  <p>一款极简、轻量、支持 <b>Windows + Android 双端互通</b> 的跨平台待办清单软件</p>
  <p>本地优先（SQLite 离线可用） · 坚果云 / WebDAV 自动双向同步 · 图片与文件附件</p>

  <p>
    <img src="https://img.shields.io/badge/Flutter-3.27-02569B?logo=flutter&logoColor=white" alt="Flutter" />
    <img src="https://img.shields.io/badge/Platform-Windows%20%7C%20Android-4772FA" alt="Platform" />
    <img src="https://img.shields.io/badge/Sync-WebDAV%20%2F%20%E5%9D%9A%E6%9E%9C%E4%BA%91-26A69A" alt="WebDAV Sync" />
  </p>
</div>

[![GitHub Release](https://img.shields.io/github/v/release/zzjj62742-ops/OnSchedule?color=52669e&label=OnSchedule)](https://github.com/zzjj62742-ops/OnSchedule/releases/latest)

[下载最新正式版](https://github.com/zzjj62742-ops/OnSchedule/releases/latest) · [配置双端同步](#同步与备份) · [更新日志](CHANGELOG.md)

![Windows 任务列表与详情](docs/screenshots/main.png)

## 安装与更新

- **Windows x64**　完整解压 ZIP，运行 **OnSchedule.exe**。请保留同目录的 data 文件夹和 DLL 文件。
- **Android**　下载 APK 后按系统提示安装。如果手机上出现两个不同包名的版本，先在旧版备份或同步，确认新版任务完整后再卸载旧版。

从 **v3.8.10** 起，两端会自动检查新版，只有点了 **更新并安装** 才会下载安装包。旧版没有提示时，打开 **设置 → 检查更新** 即可手动升级。

| 选择 | 接下来会发生什么 |
| --- | --- |
| 暂缓更新 | 不再提醒这个版本，仍可在设置中手动检查。 |
| 更新并安装 | 下载并校验安装包。Windows 自动安装并重启，Android 打开系统安装界面，请按提示确认。 |

## 任务与清单

打开 **今天** 查看今天到期和已经逾期的任务。侧栏可以查看 **已完成** 和 **回收站**。点击 **收集箱** 右侧的 **＋** 新建清单。没有指定清单的任务会放入 **默认清单**。

在电脑上右键、手机上长按自建清单，即可重命名、在 **样式** 中选择颜色或删除清单。删除清单时，里面的任务会移到默认清单。Windows 可点击分隔线上的箭头收起侧栏，切换页面后仍保持收起。

**Windows 快捷键**　Ctrl+N 新建任务 · Ctrl+F 搜索 · Ctrl+R 同步 · Ctrl+V 粘贴图片。也可以直接拖入附件。

### 常用操作

- **提醒**　可在设置中调整默认提醒时段，也可为单个任务指定提醒。Android 支持每晚定时自动同步明日系统闹钟（闹钟标签精简为 `如期 · 任务标题`），打开应用或同步 WebDAV 后也会自动补设漏掉的今明系统闹钟；**小米/HyperOS、OPPO、vivo、华为等国产机型**请在 **设置 → 声音、提醒与通知** 中依次开启「精准提醒」「后台自动设置权限」「省电白名单（无限制）」，并点击「自启动与后台弹出界面」在系统应用信息中允许**自启动**与**后台弹出界面**。
- **附件**　打开图片后可缩放、切换多张图片。Windows 右键可复制或另存为，按 Esc 关闭预览。
- **桌面快捷操作**　在其他窗口按 Alt+Q 快速添加任务。可在 Windows 桌面设置中调整开机启动、静默启动和关闭窗口时的托盘行为。
- **手机小组件**　Android 首次打开应用后，可在系统桌面添加「如期清单」小组件。
- **个性化**　两端可分别设置语言和浅色、深色外观。点击头像可修改昵称和头像，在设置页查看累计完成的任务数量。

## 手机界面

<p align="center">
<img src="docs/screenshots/mobile.png" width="31%" alt="今天" />
<img src="docs/screenshots/drawer.png" width="31%" alt="侧边栏" />
<img src="docs/screenshots/focus.png" width="31%" alt="番茄钟" />
</p>

## 课表与番茄钟

- **课程表（v5.1.0 升级）**：独立周课表网格视图（周一至周日 × 12 节），支持单双周、4 套高校作息模板与逐节自定义、调休补课/停课映射（`休` / `补周X`）、多学期归档与切换、课前提醒（可选同步进 Android 系统闹钟），并在「今天」页顶部可折叠显示今日课程。
  - **导入方式**：内置 **67 所高校**「选择学校」入口（支持搜索、联网搜索未收录高校、自定义学校与推荐作息模板）；Android 端内置浏览器登录后直抓（支持**切换电脑版网页**、自动探测与卡片兜底）；双端同时支持 **Excel (`.xlsx`)**、**WakeUp (`.wakeup_schedule`)**、`.ics` 文件导入、手动添加与 AI 插件批量导入。
  - **备份与手动同步**：课表、课表设置与多学期归档已纳入全量 ZIP 备份与独立 `courses.json` 手动 WebDAV 双向同步，不额外消耗免费网盘的日常自动同步流量。

## 番茄钟与视图

在沙漏上方选一项任务，或选择自由专注。点击时间调整时长，开始后可以控制音乐、暂停、继续或重置。切到任务页查看清单时，倒计时会继续。

<details><summary>查看 Windows 番茄钟、深色模式、月历和图片预览</summary>

![沙漏番茄钟](docs/screenshots/focus_desktop.png)
![深色模式](docs/screenshots/dark.png)
![月历](docs/screenshots/calendar.png)

![图片附件预览](docs/screenshots/image_preview.png)

</details>

界面使用 v3.8.10 的 Flutter 代码和示例数据渲染。沙漏轮廓改编自 Playpool Studios 的 [hourglass_widget](https://github.com/Sewmina7/hourglass_widget)，保留 [MIT 许可](assets/licenses/hourglass_widget.txt)。

## 同步与备份

1. 两端打开 **设置 → 同步与数据管理**，填写相同的 WebDAV 服务器地址和账号。使用[坚果云](https://www.jianguoyun.com/)时，地址为 https://dav.jianguoyun.com/dav/ ，在网页版 **账户信息 → 安全选项 → 第三方应用管理** 中生成应用密码。
2. 保存设置，点击任务页右上角的云朵。绿色表示成功，蓝色表示正在同步，黄色表示失败。可按需开启修改任务后自动同步。
3. 网盘缺少可靠版本标识时，应用先尝试获取独占写入锁。不支持锁时可选择兼容写入，请错开多台设备的同步时间。选择 **允许并记住** 后，可在同步设置中撤销授权。

换设备前，可在 **备份与恢复** 中导出含附件的 ZIP 备份。遇到冲突时，**恢复副本** 会另建一条任务，**不恢复** 会收起该版本。两种操作都会保留当前任务。

## AI 插件联动（Antigravity）

从 **v4.1.0** 起，Windows 桌面端内置本机安全联动接口；**v4.2.0** 进一步精简插件职责、升级智能排期与可选晚间打卡：
- **聊天待办轻识别**：平时聊天零工具调用，识别到个人待办时弹出可点击卡片，提供三档默认提醒提前量（当天提前 30 分钟 / 提前一天 20:00 / 提前一周 20:00），也支持自定义时刻；
- **写入即优化 + 子任务支持**：写入前自动排查目标日期前后 ±3 天与近 7 天未完成逾期任务（绝不把昨日未完成当成已完成），撞车或扎堆时顺手给出弹性调整建议，严格保护 `isFixed` 固定时间任务；同一件事下的多步骤/清点项支持直接写入**子任务（`subtasks`）**；
- **不越界强弹窗**：移除旧版 Windows 系统任务计划强弹窗闹钟，提醒时间（`reminderAt`）统一交由如期清单桌面端与手机端自行处理，软件关闭时不打扰；
- **可选独立「每日收尾打卡」自动化**：一键安装脚本同步附带独立的每晚 22:00 收尾打卡自动化（默认关闭，可在 Antigravity 的 **Automations** 面板一键开关），盘点当日未完成任务并询问「已完成 / 放弃 / 再做一会儿（到点再问）/ 顺延到明天 / AI 帮安排」。

**一键安装（Windows）**：在 Release 下载 `OnSchedule-Antigravity-Plugin-v*.zip` 并解压，在解压出的 `onschedule` 目录右键打开 PowerShell 运行：

```powershell
powershell -ExecutionPolicy Bypass -File .\install.ps1
```

安装前提：需要 **Node.js**（离线直连 SQLite 需要 **22.13+**；旧版 Node 仍可在如期清单桌面端打开时通过实时接口使用）及 **OnSchedule v4.1.0+**。脚本会自动将插件安装到 `%USERPROFILE%\.gemini\config\plugins\onschedule`、生成本机路径配置、清理旧版残留系统闹钟，并安装默认关闭的可选「每日收尾打卡」自动化（传 `-SkipDailyCheckin` 可跳过安装自动化），不含任何个人数据。

## 获取安装包 / 自行构建

1. 前往仓库右侧 **[Releases](../../releases)** 页面，直接下载最新版本的安装包（推荐，永久保存）：
   - **`OnSchedule-Windows-x64-*.zip`**：解压后直接运行 `OnSchedule.exe`。
   - **`OnSchedule-Android-*.apk`**：传至安卓手机直接安装（已配置固定签名，相同安装 ID 的版本可覆盖升级）。
2. 也可在仓库顶部的 **Actions** 页面查看最新一次绿色构建记录，在底部的 **Artifacts** 中下载临时构建产物。

如需本地开发运行（需 Flutter `3.27.x`）：

```bash
flutter create --platforms=windows,android --org com.onschedule --project-name onschedule .
flutter pub get
flutter run -d windows   # 运行 Windows 桌面端
flutter run -d android   # 运行 Android 端
```

---

Windows 自行构建时，请在生成的 `windows/runner/flutter_window.cpp` 中移除首帧回调里的 `this->Show();`，让应用根据启动方式控制窗口显示。正式版构建已自动处理。托盘组件的注册检查和资源管理器重启恢复逻辑见 [Windows 构建脚本](tool/prepare_tray.ps1)，在干净构建目录首次执行 `flutter pub get` 后运行该脚本并再次执行 `flutter pub get`。

Android 原生小组件、通知权限和签名由 [构建流程](.github/workflows/build.yml) 在创建平台工程后配置。仅运行上面的基础命令不会安装小组件。

## 技术栈

- **框架**：Flutter 3.27 / Dart (Material 3)
- **本地存储**：`sqflite`（Android） / `sqflite_common_ffi`（Windows）、`shared_preferences`
- **桌面能力**：`window_manager`、`tray_manager`、`desktop_drop`
- **通知与文件**：`flutter_local_notifications`、`file_picker`、`open_filex`、`http`（WebDAV）

---

## 隐私与数据安全

- **零遥测、零追踪**：软件不内置任何第三方统计、广告或数据上报 SDK。
- **本地优先存储**：任务、课表与附件均保存在本机 SQLite 与应用目录中，同步仅连接你自己配置的 WebDAV 服务器。
- **凭据安全**：WebDAV 密码使用系统安全存储（`flutter_secure_storage`）；Android 内置教务抓课浏览器仅在网页内完成登录，不保存任何学校账号密码。

## 更新日志

完整版本更新记录请参阅 [CHANGELOG.md](CHANGELOG.md)。

---

Copyright © 2026 All Rights Reserved. 本项目代码仅作展示，保留所有权利，未经许可禁止商用或二次分发。

## 本地开发

Windows 上运行应用后按 Alt+Q 可从其他窗口呼出添加任务框。第三方依赖的许可见设置中的「第三方许可」。

使用 Flutter 3.27.4，在独立工作副本中运行 `flutter pub get`、`flutter analyze`、`flutter test`。请勿对日常使用的数据库执行调试写入。Windows 新版会将文档下的旧数据库复制到应用支持目录，旧库仍保留，两者不会持续相互更新。

平台工程按 [.github/workflows/build.yml](.github/workflows/build.yml) 生成。Windows 需 Visual Studio 2022 的 C++ 桌面开发组件和 ATL，运行 `flutter create --platforms=windows --org com.onschedule --project-name onschedule .` 后应用工作流中的窗口和产品名修改，再运行 `./tool/prepare_tray.ps1`、`flutter pub get`、`flutter build windows --release`。Android 请按同一工作流生成工程并合入 platform_widget 和清单配置，调试用 `flutter build apk --debug`。发布签名由 CI 环境提供。可在 Actions 手动选择分支构建，只有 v 开头的版本标签会触发发布。
