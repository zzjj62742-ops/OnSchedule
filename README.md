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

## 3.3 沙漏番茄钟

从侧栏打开「番茄钟」。开始按钮旁的「计时设置」可切换模式、选择预设和关联任务。点击倒计时数字可按分、秒设定 1 秒到 180 分钟的倒计时，专注与休息时长分别记在本机。点击开始后沙漏翻转，沙粒随时间落下。暂停后继续会保留当前进度，切到月历或任务页也会继续计时。

![沙漏番茄钟](docs/screenshots/focus_desktop.png)

玻璃轮廓改编自 Playpool Studios 的 [hourglass_widget](https://github.com/Sewmina7/hourglass_widget/tree/620e471ef5fc6485c972e8e445de4d42ed12769b)，保留 [MIT 许可](assets/licenses/hourglass_widget.txt)。

## 3.2 自动更新

首次安装 3.2.0 后，应用启动时会检查本仓库最新的正式 Release，运行期间每 6 小时检查一次。新版本自动使用当前网络下载，校验安装包大小与 GitHub 提供的 SHA-256。可在齿轮设置中关闭自动下载或手动检查更新。仅推送 main 不会触发客户端升级。

- Windows 点击「重启更新」，应用会先检查安装目录和新版本，再退出、替换文件并重新启动。需要程序目录可写，更新失败时尝试恢复原文件。
- Android 点击「安装更新」，在系统安装界面确认。首次更新可能需要允许此来源。请保持 APK 签名一致。
- 番茄钟移到侧栏「月历」下方。单击附件打开，右键选择复制或另存为。

## 3.1.1 新功能

- **截止日提醒**　只设截止时间时默认在当天早上 8 点提醒。设置里可选 6、7、8 点或关闭。若截止更早，或当天过了默认时段才创建，则在截止时提醒。已设置单独提醒的任务只按指定时间提醒。Windows 在当天稍后启动或唤醒时可补发自动提醒。
- **任务与附件**　任务卡片增加留白与边框。新建和详情页点「+」可同时选择图片和文件，Windows 也可按 Ctrl+V 粘贴图片。右键打开菜单，选择「复制」后才写入剪贴板。

## 3.1 新功能

- **外观**　在左下角齿轮里选择跟随系统、浅色或深色。每台设备独立记住选择。
- **桌面待办**　Android 先打开一次应用，再长按桌面添加「如期清单」小组件。组件显示智能排序靠前的最多四条待办，应用数据刷新时更新，轻触返回清单。
- **番茄钟**　点击侧栏的番茄钟，选择任务或自由专注。默认专注 25 分钟，短休息 5 分钟。可暂停、重置或调整时长。下一段需手动开始。退出进程后不保留计时进度。
- **同步与恢复**　设置中可查看最近 30 次同步结果，以及本机最近 50 个任务冲突版本。点击「恢复副本」会新建任务，保留当前版本。副本不含子任务和附件。

## 界面预览

以下桌面与手机布局由 Flutter 测试环境使用示例数据渲染，未使用真机拍摄。

### Windows 三栏布局

![如期清单浅色桌面布局](docs/screenshots/main.png)

<details><summary>查看深色模式与月历</summary>

![深色模式](docs/screenshots/dark.png)
![月历](docs/screenshots/calendar.png)

</details>

### 手机布局与番茄钟

<p align="center">
  <img src="docs/screenshots/mobile.png" width="36%" alt="手机任务列表" />
  <img src="docs/screenshots/focus.png" width="36%" alt="任务番茄钟" />
</p>

### 操作示例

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
- **任务排序**：点击列表顶部的排序图标，选择「智能排序」「截止时间」或「优先级别」。智能排序依次显示逾期、今天到期、高优先级、未来到期和其他任务。置顶优先，选择按视图保存在本机。
- **多视图切换**：内置「任务」「已完成」「垃圾桶」「月历」，支持创建多个自定义彩色文件夹清单，并可**按住上下拖拽排序**（收集箱固定首行）。
- **任务属性完善**：支持任务置顶、四级优先级（高 / 中 / 低 / 无）、子任务清单、截止时间、定时提醒、重复周期（每天 / 工作日 / 每周 / 每月 / 每年）。
- **高效整理**：支持全文搜索、批量编辑、垃圾桶回收站（支持单条/批量恢复或彻底删除，过期删除记录 30 天后自动清理）。

### 图片与文件附件
- **多种快捷上传**：支持选择图片/任意文件上传；Windows 端支持**直接拖入文件**以及 **`Ctrl+V` 粘贴剪贴板截图**（在新建任务弹窗与任务详情中均可用）。
- **流畅查看与复用**：详情页内支持居中滑动浏览多图，点击进入无边框悬浮大图预览；支持桌面端右键菜单复制图片或文件到剪贴板（可直接粘贴到微信、文档），移动端长按保存。

### 坚果云 / WebDAV 双向同步
- **本地优先 + 自动同步**：数据存储在本地 SQLite，断网也能正常读写；联网后自动增量双向同步，支持基于 HTTP `ETag / 304 Not Modified` 的零流量空闲检测。
- **附件双端互通**：图片与文件自动同步至 WebDAV 目录并在本地缓存；左下角实时显示上次同步时间与状态。
- **完整 ZIP 备份**　导出清单、任务、子任务和附件原件，未压缩内容合计上限 128 MiB。附件不全时请先同步。恢复会检查附件大小和 SHA-256，同 ID 记录会被覆盖，建议先导出当前数据。旧版 JSON 仍可导入，但不含附件原件。备份未加密，请妥善保管。

### Windows 桌面端深度优化
- **单实例 & 系统托盘**：自带单实例锁，后台托盘运行时再次点击图标会自动唤醒已有窗口，杜绝重复托盘图标；支持关闭时最小化到托盘、开机自启、托盘秒退。
- **系统原生提醒**：到期任务通过 Windows 原生 Toast 通知弹窗提醒，即使最小化到托盘也不会错过。
- **效率操作**：
  - 任务卡片**右键快捷菜单**：一键置顶、标记完成、切换优先级、移动到文件夹、移入垃圾桶。
  - **常用快捷键**：`Ctrl+N` 新建任务、`Ctrl+F` 搜索、`Ctrl+R` 立即同步、`Ctrl+V` 粘贴截图。

---

## 配置坚果云 WebDAV 双端同步

1. 登录 [坚果云网页版](https://www.jianguoyun.com/)，进入右上角 **账户信息 → 安全选项 → 第三方应用管理**。
2. 点击 **添加应用**（名称填 `OnSchedule`），生成一串**应用密码**（注意：不是坚果云登录密码）。
3. 打开如期清单（Windows / Android），点击左下角 **齿轮设置图标**，填写：
   - **WebDAV 服务器地址**：`https://dav.jianguoyun.com/dav/`（默认已填）
   - **同步文件夹名**：默认沿用 `TickFlow`，升级时请保留原来的文件夹名，两端保持一致。
   - **坚果云账号**：你的坚果云登录邮箱
   - **WebDAV 应用密码**：刚才生成的第三方应用密码
4. 点击 **测试连接 → 保存并立即同步**，即可开启双端自动同步。

---

## 获取安装包 / 自行构建

1. 前往仓库右侧 **[Releases](../../releases)** 页面，直接下载最新版本的安装包（推荐，永久保存）：
   - **`OnSchedule-Windows-x64-*.zip`**：解压后直接运行 `OnSchedule.exe`。
   - **`OnSchedule-Android-*.apk`**：传至安卓手机直接安装（已配置固定签名，新版可直接覆盖升级）。
2. 也可在仓库顶部的 **Actions** 页面查看最新一次绿色构建记录，在底部的 **Artifacts** 中下载临时构建产物。

如需本地开发运行（需 Flutter `3.27.x`）：

```bash
flutter create --platforms=windows,android --org com.tickflow --project-name tickflow .
flutter pub get
flutter run -d windows   # 运行 Windows 桌面端
flutter run -d android   # 运行 Android 端
```

---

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
