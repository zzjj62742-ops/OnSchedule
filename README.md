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

## 界面预览

### 1. 主界面（三栏极简布局）
左侧边栏管理智能视图与彩色文件夹清单，中间展示任务列表，右侧实时编辑详情、子任务与附件；Android 端自动适配为抽屉导航 + 全屏详情页。

![主界面](docs/screenshots/main.png)

### 2. 月历
清晰展示整月日程分布，点击任意日期弹出当日放大视图，快速浏览每天的待办安排。

![月历](docs/screenshots/calendar.png)

### 3. 无边框图片悬浮预览
支持多图左右切换、滚轮/双指缩放、右键或悬停一键复制原图到剪贴板，点击图片外空白处或按 `Esc` 即可关闭。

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
- **流畅查看与复用**：详情页内支持居中滑动浏览多图，点击进入无边框悬浮大图预览；支持桌面端右键/按钮直接复制图片或文件到剪贴板（可直接粘贴到微信、文档），移动端长按保存。

### 坚果云 / WebDAV 双向同步
- **本地优先 + 自动同步**：数据存储在本地 SQLite，断网也能正常读写；联网后自动增量双向同步，支持基于 HTTP `ETag / 304 Not Modified` 的零流量空闲检测。
- **附件双端互通**：图片与文件自动同步至 WebDAV 目录并在本地缓存；左下角实时显示上次同步时间与状态。
- **本地 JSON 备份**：设置中内置「导出本地备份」与「从备份恢复」，重要数据多一层兜底保障。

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
flutter pub get
flutter run -d windows   # 运行 Windows 桌面端
flutter run -d android   # 运行 Android 端
```

---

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
