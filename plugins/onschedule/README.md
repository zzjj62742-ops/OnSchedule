# 如期清单 · OnSchedule AI 插件

把本地 **如期清单 (OnSchedule)** 接入 Antigravity：

- **极简常驻规则 (`rules/AGENTS.md`)**：平时聊天零工具调用、低开销；识别到明确个人待办时在回复末尾轻问一句要不要加入清单以及提前多久提醒。
- **规划 Skill (`skills/onschedule-planner/SKILL.md`)**：写入时自动查前后冲突与昨日未完成逾期负荷、分类清单、短行排版备注并写入日程与提醒时间（不越界创建 Windows 系统弹窗，提醒完全交由如期清单软件与手机端处理）。
- **零依赖 MCP 服务 (`server/index.mjs`)**：
  - 优先连接如期清单桌面端的本机接口（`127.0.0.1` + 随机 Bearer 密钥），实现实时刷新、立即排提醒与触发同步。
  - 若软件未运行，自动以事务安全方式读写本地 `onschedule.db`。
