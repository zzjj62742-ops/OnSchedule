# 如期清单 · OnSchedule AI 插件

把本地 **如期清单 (OnSchedule)** 接入 Antigravity：

- **极简常驻规则 (`rules/AGENTS.md`)**：平时聊天零工具调用、低开销；识别到明确个人待办时在回复末尾轻问一句要不要加入清单以及提前多久定闹钟。
- **规划 Skill (`skills/onschedule-planner/SKILL.md`)**：自动查当天冲突、分类清单、计算闹钟时间并写入任务。
- **零依赖 MCP 服务 (`server/index.mjs`)**：
  - 优先连接如期清单桌面端的本机接口（`127.0.0.1` + 随机 Bearer 密钥），实现实时刷新、立即排提醒与触发同步。
  - 若软件未运行或仍是旧版（如 `v3.8.15`），自动以事务安全方式读写本地 `onschedule.db`。
  - 通过 Windows 任务计划程序调度**系统弹窗 + 响亮 `alarm.wav` 闹钟声**，软件关闭也能准点响。
