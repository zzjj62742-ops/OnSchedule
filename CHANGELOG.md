# 更新日志 (Changelog)

## [v3.6.5]

- 切换任务和退出桌面端前保存备注。子任务草稿按任务区分。
- 批量操作和重复任务使用事务，删除前增加确认。Windows 首次启动会复制并校验旧数据库，请避免新旧版本交替使用。
- 同步校验附件，保留冲突记录。远程 WebDAV 需要 HTTPS，覆盖已有数据需要服务器提供强 ETag。建议所有设备一起升级。
- 修复提醒和时间选择，优化日历加载。

## [v3.6.4]

- 侧栏左下角恢复「设置」，发现新版时显示版本号。「支持如期清单」可从设置中打开。
- 移除「测试连接」和「保存并立即同步」。修改 WebDAV 配置后点「保存」，回到首页点击右上角的同步时间手动同步。
- GitHub 接口限流时改用官方发布页检查更新，下载后仍会核对大小和 SHA-256。
- Android 从 v3.6.0 或更早版本升级会独立安装，请先备份或同步，确认数据完整后再卸载旧应用。
- Settings returns to the sidebar footer with a new version indicator. Support remains in Settings.
- Save WebDAV changes in Settings and tap the sync time on the home screen to sync manually.
- Update checks fall back to the official release page when the GitHub API is rate limited. Size and SHA-256 checks remain in place.
- Android installs separately from v3.6.0 and earlier. Back up or sync first.

## [v3.6.3]

- 「添加新清单」移到「我的清单」标题下方，右上角的编辑按钮与任务数量对齐。
- 侧栏底部新增「支持我们」。点击右上角的同步时间可手动同步，设置在「⋯」菜单中。
- Android 从 v3.6.0 或更早版本升级时会独立安装，请先备份或同步，确认新应用数据完整后再卸载旧版。
- Add new list now appears above Inbox. The edit button aligns with task counts.
- Open Support us at the bottom of the sidebar. Tap the sync time to sync manually or open Settings from the ⋯ menu.
- Android installs separately from v3.6.0 and earlier. Back up or sync first and verify your data before uninstalling the old app.

## [v3.6.2]

- **Android 用户请先备份或同步。** 从 v3.6.0 及更早版本升级时，新应用会独立安装。请在新应用中恢复备份或同步，核对任务和附件后再卸载旧应用。
- Windows 修复了旧版自动更新时提示安装包不兼容的问题。首次迁移到 OnSchedule 数据目录时会保留原文件。
- 桌面和手机共用右上角「⋯」菜单，旁边显示同步时间。
- 清单编辑保留文件夹颜色，勾选后显示删除数量，可选择迁移任务或移入垃圾桶。
- 周历突出今天，用清单颜色标记任务，保留电脑七栏和手机纵向布局。

- **Android users on v3.6.0 or earlier should back up or sync first.** The new app installs separately. Restore or sync and verify tasks and attachments before uninstalling the old app.
- Windows updates now use a compatible ZIP and retain original files during migration.
- Desktop and mobile share a compact actions menu. List editing shows the selection count, and the weekly calendar highlights today and uses list colors.

## [v3.6.1]

- 统一使用 OnSchedule 名称。Windows 首次启动会复制旧版任务、附件和设置，并保留原文件。
- 修复 Windows 更新包多出编译文件导致旧版无法自动安装的问题。
- Android 使用独立安装 ID，需先在旧应用中备份或同步，再在新应用恢复。确认数据完整后再卸载旧应用。
- Windows migrates existing data on first launch and excludes build files from updates.
- Android installs separately. Back up or sync in the old app before restoring in OnSchedule.

## [v3.6.0]

- 今日任务保留未完成的逾期任务，并用浅红色标注。
- 周历按时间排列任务，电脑端七天分栏，手机端按天纵向浏览。
- 清单支持直接重命名和多选删除。删除时可迁移任务，默认移到收集箱，也可将任务移入垃圾桶。
- 手机端整合顶部菜单，显示同步时间，精简添加任务入口并调整新建任务表单顺序。
- Windows 图片复制同时提供位图和文件格式，支持从任务详情拖出图片到桌面。

- Today highlights overdue tasks. Week view orders tasks by time in seven desktop columns or a vertical mobile agenda.
- Rename lists inline and delete multiple lists. Move their tasks to Inbox by default, another list or Trash.
- Mobile now shows sync time alongside a single menu and simplifies task creation.
- Windows supports copying images as both bitmaps and files and dragging them from task details to the desktop.

## [v3.5.0]

- 新增简体中文、English 和跟随系统。打开「设置与同步 → 语言」切换，偏好仅保存在本机。
- 设置中新增「支持如期清单」，可打开双语官网并提交反馈。
- Choose English, Simplified Chinese or System in Settings & sync → Language. Your choice stays on this device.
- Open Support OnSchedule in settings to visit the bilingual website and send feedback.

## [v3.4.8]

- 修复 Windows 应用内更新因空的 Flutter 资源清单被拒绝的问题。此前更新失败的用户请重新检查更新，选择 v3.4.8。
- 区分安装包不兼容与目录权限、磁盘空间提示。

## [v3.4.7]

- 启动时默认打开「今日任务」。
- 在「今日任务」和「全部任务」中新建任务时，截止时间统一默认设为 18:00。「全部任务」仍可不设截止日期。
- 「月历」入口更名为「视图」，可在月历和周历之间切换，按周翻页或回到今天。

## [v3.4.6]

- Windows 和安卓在安装确认框中显示新版改动，查看后可选择立即安装或稍后再说。
- 在「设置与同步」中点击当前版本旁的「更新说明」，离线也能回看这一版的变化。

## [v3.4.5]

- Windows 新增「静默启动」开关，默认开启。关闭后，登录 Windows 时自动打开主窗口。暂时关闭开机自启会保留静默启动偏好。

## [v3.4.4]

- 固定 Windows 托盘图标标识，登录时若系统托盘尚未就绪则自动重试。资源管理器重启后重新注册图标。

## [v3.4.3]

- Windows 开机自启改为静默进入系统托盘。手动打开应用仍显示主窗口，重复的自启请求不会唤醒已有窗口。

## [v3.4.2]

- 安卓新版下载并校验后在首页顶部显示版本号和安装按钮。收起后菜单、设置齿轮仍有红点，可在设置页继续安装。

## [v3.4.1]

- 安卓「设置与同步」改为全屏页面。连接测试和保存按钮移到云同步表单下，支持顶部返回和系统返回。
- Windows 新建任务、任务详情粘贴截图和复制附件改用系统剪贴板接口。提醒改用原生通知，点击可唤起窗口。
- 将侧栏、清单编辑和任务菜单拆为独立组件，保留电脑端设置弹窗。

## [v3.4.0]

- 同步写回前核对任务、清单、子任务和附件，避免覆盖同步期间的本地修改。
- 附件分批流式传输，同时最多两个。下载完成后核对大小，缺失或不完整时下次重新下载。同步和备份统一校验文件名。
- 修正重复日期计算，减少任务编辑和后台同步时的重复加载。
- 安卓桌面小组件可直接打开任务详情，设置内可申请精确提醒权限。
- Windows 从系统临时目录运行时跳过自启配置。保留原有数据目录与应用标识。

## [v3.3.8]

- WebDAV 同步文件夹默认值和输入提示统一为 `OnSchedule`。已保存的非空目录保持不变。

## [v3.3.7]

- 电脑与手机任务页的工具栏按搜索、排序、批量编辑排列。

- 「我的清单」标题栏集中显示编辑和新建入口，点击铅笔选择要编辑的清单。任务数统一靠右，修复取消编辑时的报错。
- 番茄钟任务名与下拉箭头整体居中，悬停提示不再遮挡时间。

## [v3.3.6]

- 移除「智能清单」标题行，侧栏任务数统一右对齐，悬停清单时数量保持可见，编辑按钮与新建按钮上下对齐。

- 番茄钟开始按钮改为「Start」，移除播放和暂停图标，按钮文字与倒计时居中对齐。

## [v3.3.5]

- 桌面端悬停在自建清单时，编辑图标原位替换任务数，移开后恢复。

- 番茄钟直接点击任务名选择任务，点击数字设置时长。开始按钮独立居中，计时后可在下方重置。

## [v3.3.4]

- 侧栏新增「今日任务」，只列出当天截止的未完成任务。原「任务」更名为「全部任务」。

- 计时设置先选任务，再设时长。移除专注和休息切换，计时结束后保留原时长。

## [v3.3.3]

- 番茄钟的「开始」「暂停」「继续」「休息」文字与倒计时居中对齐，图标位置不影响文字居中。

## [v3.3.2] - 2026-12-18

- 番茄钟操作按钮与沙漏、倒计时居中对齐。开始与设置共用圆角背景，分隔线两侧可独立点击，暂停、继续和重置时位置保持不变。

- 新版启动后自动清理已安装版本的更新缓存。旧版本可从 GitHub Releases 获取。

## [v3.3.1]

- 番茄钟在电脑和手机上统一居中显示，模式、预设和任务收进「计时设置」。

## [v3.3.0] - 2026-12-18

- 番茄钟改为独立页面，支持自定义分秒，分别记住专注和休息时长。
- 开始时翻转沙漏，沙量和进度环跟随倒计时，暂停时停止落沙。

## [v3.2.0] - 2026-12-18

- 移除 Windows 置顶小窗，番茄钟移到侧栏月历下方。Android 桌面组件保留。
- 单击附件打开，右键复制或另存为，移除图片上的重复复制按钮。
- Windows 与 Android 新增正式版自动检查、下载、校验及确认安装。

## [v3.1.1] - 2026-12-18

- 合并图片和文件入口，保留 Ctrl+V 和拖放，附件右键改用菜单，增强任务卡片边界。
- 未设定时提醒时按截止日自动提醒，默认早上 8 点，可调整或关闭。

## [v3.1.0] - 2026-12-18

- 新增外观选择、Windows 置顶小窗、Android 桌面小组件和关联任务的番茄钟。
- ZIP 备份包含附件原件，恢复前检查完整性，兼容旧版 JSON。
- 新增同步记录、连接失败提示和任务冲突副本。同步过程中检测到本地任务发生变化时停止覆盖，留待重试。

## [v3.0.6] - 2026-12-18

- 排序菜单统一为「智能排序」「截止时间」「优先级别」。默认智能排序，保留置顶与已有的时间、优先级排序偏好。

## [v3.0.5] - 2026-12-18

- 侧栏分组更名为「智能清单」，「月历」上方增加细分隔线和留白。

## [v3.0.4] - 2026-12-18

- 侧栏分为任务视图、我的清单与底部同步区，增强选中状态和明暗主题下的分区对比。

## [v3.0.3] - 2026-12-18

- 任务列表改用排序按钮，可按截止日期、重要程度或所属清单排序。保留置顶，按视图在本机记住选择。

## [v3.0.2] - 2026-12-18

- 移除今日进度条、每日复盘和快捷延期菜单。仍可在任务详情中修改日期。

## [v3.0.1] - 2026-12-18

- 产品更名为「如期清单 · OnSchedule」。Windows 启动文件改为 OnSchedule.exe。保留原有任务、附件、偏好设置和 WebDAV 同步目录。

## [v3.0.0] - 2026-12-17

- 完成任务时，保留对勾和提示音，约 0.55 秒后淡出收起。3 秒内可以撤销最近一次完成。Android 支持轻触反馈。
- 新任务滑入并短暂高亮。今天最后一件到期待办完成后，播放彩纸和特别提示音。
- 点顶部进度条查看今日复盘，统计今天完成的任务和截至今天仍未完成的任务，含逾期。
- 在标题开头输入“明天下午3点开组会”“下周一晚上七点半 买书”等，自动识别日期和提醒。只写日期默认 18 点截止，不自动提醒。手动选择优先。
- Windows 运行期间按 Alt+Q 唤起新建任务，支持隐藏到托盘时使用。
- 拖动左侧手柄排序，置顶和普通任务分组排列。顺序按视图保存在本机，不参与 WebDAV 同步。
- Windows 右键、Android 长按待办，可延到明天或从今天起一周后，保留原提醒与截止时间的间隔。


## [v1.2.1] - 2026-12-17

- Windows 和 Android 上完成任务时会响一声轻短的“叮”，对勾轻弹，标题划线，任务在原位停留约 0.55 秒。取消完成时不响铃。
- 快速连点同一任务只处理一次，避免重复生成下一次待办。

## [v1.2.0] - 2026-12-09

### 极简界面升级
- **扁平化无框列表与详情流**：去掉中间任务列表与右侧子任务/附件外层的嵌套灰框和卡片阴影，改用统一白底、留白与极淡细线分隔，选中或悬停时再浮现轻盈高亮，阅读与编辑更专注。
- **渐进式控件显现**：桌面端鼠标悬停在子任务行时才显示删除 `×` 按钮；子任务输入框仅在输入内容后显示确认图标；未设置截止时间/提醒/重复的胶囊改为低调描边，突出已激活的日程。
- **侧边栏色彩克制与可折叠**：顶部系统视图（任务/已完成/垃圾桶/月历）统一为中性灰，仅在选中时点亮主题蓝，将色彩留给自定义文件夹；去掉多余横线，并支持桌面端一键收起/展开侧边栏。
- **月历视图净化**：移除顶部“点击任意日期可放大查看当日日程”提示字样与格子右上角冗余的日常任务计数，仅在日程超出 4 条时保留底部 `+N 更多` 提示。

---

## [v1.1.0] - 2026-12-09

### 手机端（Android）与提醒加固
- **修复重启与时区提醒**：初始化时自动校准本地时区，并在 `AndroidManifest.xml` 注册 `ScheduledNotificationBootReceiver` 与 `ScheduledNotificationReceiver`，确保手机重启后待办提醒自动恢复。
- **修复垃圾桶任务误重排**：全量重排提醒时跳过已移入垃圾桶的任务。
- **固定 Release 签名 & 自动发布**：CI 接入固定签名证书，后续版本支持直接覆盖升级不丢失本地数据；推送 `v*` 标签后自动将安装包附带至 GitHub Releases。

### 同步与安全增强
- **密码加密存储**：坚果云 / WebDAV 应用密码改用系统安全存储（Windows 凭据管理器 / Android Keystore），并自动平滑迁移旧版明文配置。
- **并发覆盖防护**：上传远端快照时携带 `If-Match` 乐观锁，若双端同时同步触发 `412` 冲突则自动重新拉取合并一次。
- **本地对比提速与缓存隔离**：本地同步摘要改用 SHA-256 指纹（不额外占用坚果云空间），并按「服务器 + 账号 + 同步目录」隔离本地缓存键。

### 日常体验与桌面端稳定性
- **重复任务继承子任务**：完成重复任务生成下一期时，自动将原任务下的子任务一并带入下一期（重置为未完成）。
- **Windows 单实例防撞车**：改用系统级独占文件锁 + 动态本地端口 + 随机会话令牌，彻底避免固定端口被占用导致双击打不开的问题。
- **Windows 弹窗防注入与临时文件清理**：Toast 通知改为 Base64 环境变量传参，避免 `$` 等特殊字符异常；复制文件附件到剪贴板时自动清理超过 24 小时的临时文件。
- **减少冗余重排**：常规增删改不再重复全量重排系统通知，仅在初始化、同步有远端变更、导入备份或删除清单时执行全量重排。

---

## [v1.0.0] - 2026-12-08

### 首个正式版
- **跨平台极简布局**：Windows 三栏布局与 Android 自适应抽屉导航 + 全屏详情页，支持深色/浅色主题跟随系统。
- **完整任务管理**：支持收集箱与自定义彩色文件夹清单（可拖拽排序）、任务置顶、四级优先级、子任务、截止时间、定时提醒、多种重复周期、全文搜索、批量编辑与 30 天垃圾桶自动清理。
- **坚果云 / WebDAV 双向同步**：本地 SQLite 优先存储，支持基于 HTTP `ETag / 304 Not Modified` 的零流量空闲检测与附件双端同步。
- **月历视图与附件系统**：支持整月日程视图与当日放大弹窗、多图画廊浏览、无边框悬浮大图预览、Windows 拖入文件与 `Ctrl+V` 粘贴截图、剪贴板一键复制图片/文件。
- **Windows 桌面优化**：单实例锁与系统托盘常驻、关闭最小化到托盘、开机自启、原生 Toast 到期提醒、右键菜单及快捷键（`Ctrl+N` / `Ctrl+F` / `Ctrl+R` / `Ctrl+V`）。
- **本地 JSON 备份**：内置导出本地备份与从备份恢复功能。
