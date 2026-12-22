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

---

## 快速开始

在「设置与同步 → 语言」中选择跟随系统、简体中文或 English。语言偏好只保存在当前设备。

[下载最新正式版](https://github.com/zzjj62742-ops/OnSchedule/releases/latest) · [配置双端同步](#配置坚果云-webdav-双端同步) · [更新日志](CHANGELOG.md)

Windows x64 下载 ZIP，完整解压后运行 **OnSchedule.exe**。Android 下载 APK 并按系统提示安装。新包使用 `com.onschedule.onschedule`，与旧包独立安装。请先在旧应用备份任务或完成同步，再在新应用恢复或同步，核对数据后再卸载旧包。两端都能离线使用，需要同步时再连接自己的 WebDAV。

启动后默认进入「今日任务」。在「今日任务」和「全部任务」中设置截止日期时，时间默认是 **18:00**。打开侧栏的「视图」，可切换月历和周历，点击「今天」回到当天。周历在电脑上按七天分栏，在手机上按天纵向排列。

点击「我的清单」旁的编辑按钮可直接重命名，点对勾保存。勾选清单后点删除，可将任务迁移到收集箱（默认）或其他清单，也可一并移入垃圾桶。

![如期清单桌面任务列表](docs/screenshots/main.png)

## 沙漏番茄钟

从侧栏打开「番茄钟」。点击沙漏下的任务名或「自由专注」选择任务，点击倒计时数字可选预设时长，或点「自定义」按分、秒设定 1 秒到 180 分钟的倒计时，时长保存在本机。点击「Start」后沙漏翻转，沙粒随时间落下。暂停后继续会保留当前进度，切到月历或任务页也会继续计时。

![沙漏番茄钟](docs/screenshots/focus_desktop.png)

玻璃轮廓改编自 Playpool Studios 的 [hourglass_widget](https://github.com/Sewmina7/hourglass_widget/tree/620e471ef5fc6485c972e8e445de4d42ed12769b)，保留 [MIT 许可](assets/licenses/hourglass_widget.txt)。

## 自动更新

从 v3.4.6 起，电脑和手机在确认安装前会显示新版的更新说明。安装后可在「设置与同步」中点击当前版本旁的「更新说明」离线回看。

从 v3.2.0 起，如期清单支持应用内更新。开启「自动下载更新」后，应用启动时会检查 [最新正式版](https://github.com/zzjj62742-ops/OnSchedule/releases/latest)，运行期间每 6 小时检查一次。下载完成后会校验安装包大小和 SHA-256。也可以在「设置与同步」里手动检查更新。

- **Windows** 点击「重启更新」，应用会先检查安装目录和新版本，再退出、替换文件并重新启动。需要程序目录可写，更新失败时尝试恢复原文件。
- **Android** 从 v3.4.2 起，新版下载并校验完成后，首页顶部会持续显示版本号和「安装」按钮。收起提示后，侧栏菜单和右上角「⋯」上的红点仍会保留。进入「设置与同步」，点击「安装新版」即可继续。安装前需在系统界面确认，首次安装可能需要允许此来源。
- **从旧版升级** 如果错过底部的短暂提示，打开「设置与同步」，点击「检查更新」或「安装更新」。升级到 v3.4.2 后，下一次收到更新时就能看到顶部提示。

## 常用功能

- **设置与同步**　安卓从右上角「⋯」→「设置」进入全屏设置页，修改云同步配置后点「保存」，在首页点击同步时间手动同步。Windows 保留设置弹窗。
- **安卓精确提醒**　在设置中可申请系统授权，未授权时继续使用普通提醒，送达时间可能受省电策略影响。
- **截止日提醒**　只设截止时间时默认在当天早上 8 点提醒。设置里可选 6、7、8 点或关闭。若截止更早，或当天过了默认时段才创建，则在截止时提醒。已设置单独提醒的任务只按指定时间提醒。Windows 在当天稍后启动或唤醒时可补发自动提醒。
- **今日任务**　显示今天截止以及此前逾期的未完成任务，逾期任务以浅红色标注。「全部任务」还包括未来和未设截止日期的未完成任务。
- **任务与附件**　任务卡片增加留白与边框。新建和详情页点「+」可同时选择图片和文件，Windows 可拖入文件或按 Ctrl+V 粘贴图片。单击附件打开，右键可选择复制或另存为。
- **外观**　在「设置与同步」里选择跟随系统、浅色或深色。每台设备独立记住选择。
- **桌面待办**　Android 先打开一次应用，再长按桌面添加「如期清单」小组件。组件显示智能排序靠前的最多四条待办，应用数据刷新时更新，点某条任务直接打开详情。
- **番茄钟**　点击侧栏的番茄钟，选择任务或自由专注。默认 25 分钟，倒计时结束后保留当前时长。可暂停、重置或调整时长。下一段需手动开始。退出进程后不保留计时进度。
- **同步与恢复**　设置中可查看最近 30 次同步结果，以及本机最近 50 个任务冲突版本。点击「恢复副本」会新建任务，保留当前版本。副本不含子任务和附件。

## 界面预览

以下桌面与手机布局由 Flutter 测试环境使用示例数据渲染，未使用真机拍摄。

### Windows 三栏布局

<details><summary>查看深色模式与月历</summary>

![深色模式](docs/screenshots/dark.png)
![月历](docs/screenshots/calendar.png)

</details>

### 手机布局与番茄钟

<p align="center">
  <img src="docs/screenshots/mobile.png" width="36%" alt="手机任务列表" />
  <img src="docs/screenshots/focus.png" width="36%" alt="任务番茄钟" />
</p>

### 操作示例（在「全部任务」中快速添加）

| 快速添加后按回车 | 保存的标题 | 截止与提醒 |
| --- | --- | --- |
| 明天下午3点开组会 | 开组会 | 明天 15:00 到期并提醒 |
| 后天整理资料 | 整理资料 | 后天 18:00 到期，默认当天 08:00 提醒 |
| 阅读新书 | 阅读新书 | 无截止时间 |

**试一次双端同步**　按下方步骤在两端设置同一 WebDAV 目录。电脑输入「明天下午3点开组会」，按 Ctrl+R 同步。手机打开侧边栏，点云同步，给「开组会」补充备注，再同步。电脑再次按 Ctrl+R，打开任务即可核对备注。若两端离线修改同一任务，合并时优先保留更新时间较新的版本，在发现冲突的设备上查看「设置与同步 → 冲突版本」。

### 无边框图片悬浮预览
支持多图左右切换、滚轮/双指缩放、右键菜单复制原图或另存为，点击图片外空白处或按 `Esc` 即可关闭。

![图片悬浮预览](docs/screenshots/image_preview.png)

---

## 核心功能

### 清单与任务管理
- **任务排序**：电脑和手机都可打开右上角「⋯」菜单，点击「排序」，选择「智能排序」「截止时间」或「优先级别」。智能排序依次显示逾期、今天到期、高优先级、未来到期和其他任务。置顶优先，选择按视图保存在本机。
- **多视图切换**：内置「任务」「已完成」「垃圾桶」「视图」，支持创建多个自定义彩色文件夹清单，并可**按住上下拖拽排序**（收集箱固定首行）。
- **任务属性完善**：支持任务置顶、四级优先级（高 / 中 / 低 / 无）、子任务清单、截止时间、定时提醒、重复周期（每天 / 工作日 / 每周 / 每月 / 每年）。
- **高效整理**：支持全文搜索、批量编辑、垃圾桶回收站（支持单条/批量恢复或彻底删除，垃圾桶不会定期清空，彻底删除后保留的同步标记超过 30 天才会在同步时清理）。

### 图片与文件附件
- **多种快捷上传**：支持选择图片/任意文件上传；Windows 端支持**直接拖入文件**以及 **`Ctrl+V` 粘贴剪贴板截图**（在新建任务弹窗与任务详情中均可用）。
- **流畅查看与复用**：详情页内支持居中滑动浏览多图，点击进入无边框悬浮大图预览；支持桌面端右键菜单复制图片或文件到剪贴板（可直接粘贴到微信、文档），移动端长按保存。

### 坚果云 / WebDAV 双向同步
- **本地优先 + 自动同步**：数据存储在本地 SQLite，断网也能正常读写；联网后自动增量双向同步，支持基于 HTTP `ETag / 304 Not Modified` 的零流量空闲检测。
- **附件双端互通**：图片与文件自动同步至 WebDAV 目录并在本地缓存；右上角显示同步时间与状态，点击可手动同步。
- **完整 ZIP 备份**　导出清单、任务、子任务和附件原件，未压缩内容合计上限 128 MiB。附件不全时请先同步。恢复会检查附件大小和 SHA-256，同 ID 记录会被覆盖，建议先导出当前数据。旧版 JSON 仍可导入，但不含附件原件。备份未加密，请妥善保管。

### Windows 桌面端深度优化
- **单实例 & 系统托盘**：自带单实例锁，后台托盘运行时再次点击图标会自动唤醒已有窗口，杜绝重复托盘图标；开启「开机自动启动」后，可在「设置与同步」的 Windows 桌面设置中切换「静默启动」。默认只在托盘运行，后台同步和提醒照常工作。关闭静默启动后，下次登录会显示主窗口。点击托盘图标或双击快捷方式可打开主窗口。「关闭窗口时最小化到系统托盘」单独控制关闭按钮的行为。
- **系统原生提醒**：到期任务通过 Windows 原生 Toast 通知弹窗提醒，即使最小化到托盘也不会错过。
- **效率操作**：
  - 任务卡片**右键快捷菜单**：一键置顶、标记完成、切换优先级、移动到文件夹、移入垃圾桶。
  - **常用快捷键**：`Ctrl+N` 新建任务、`Ctrl+F` 搜索、`Ctrl+R` 立即同步、`Ctrl+V` 粘贴截图。

---

## 配置坚果云 WebDAV 双端同步

1. 登录 [坚果云网页版](https://www.jianguoyun.com/)，进入右上角 **账户信息 → 安全选项 → 第三方应用管理**。
2. 点击 **添加应用**（名称填 `OnSchedule`），生成一串**应用密码**（注意：不是坚果云登录密码）。
3. 打开如期清单（Windows / Android），点击侧栏底部 **「设置」**，填写：
   - **WebDAV 服务器地址**：`https://dav.jianguoyun.com/dav/`（默认已填）
   - **同步文件夹名**：新配置默认使用 `OnSchedule`，留空也会使用此名称。升级会保留已保存的目录。请确认两端指向同一份云端数据。
   - **坚果云账号**：你的坚果云登录邮箱
   - **WebDAV 应用密码**：刚才生成的第三方应用密码
4. 点击 **保存**，再点击首页右上角的同步时间进行同步。

---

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

## 更新日志

完整版本更新记录请参阅 [CHANGELOG.md](CHANGELOG.md)。

---

Copyright © 2026 All Rights Reserved. 本项目代码仅作展示，保留所有权利，未经许可禁止商用或二次分发。

## 本地开发

Windows 上运行应用后按 Alt+Q 可从其他窗口呼出添加任务框。第三方依赖的许可见设置中的「第三方许可」。

使用 Flutter 3.27.4，在独立工作副本中运行 `flutter pub get`、`flutter analyze`、`flutter test`。请勿对日常使用的数据库执行调试写入。Windows 新版会将文档下的旧数据库复制到应用支持目录，旧库仍保留，两者不会持续相互更新。

平台工程按 [.github/workflows/build.yml](.github/workflows/build.yml) 生成。Windows 需 Visual Studio 2022 的 C++ 桌面开发组件和 ATL，运行 `flutter create --platforms=windows --org com.onschedule --project-name onschedule .` 后应用工作流中的窗口和产品名修改，再运行 `./tool/prepare_tray.ps1`、`flutter pub get`、`flutter build windows --release`。Android 请按同一工作流生成工程并合入 platform_widget 和清单配置，调试用 `flutter build apk --debug`。发布签名由 CI 环境提供。可在 Actions 手动选择分支构建，只有 v 开头的版本标签会触发发布。
