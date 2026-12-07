# Tank Trouble Godot (坦克动荡 · Godot 4)

一个基于 **Godot 4 (GDScript)** 开发的俯视角 2D 迷宫坦克对战游戏，灵感源自经典游戏《坦克动荡（Tank Trouble）》。

**当前阶段（Phase 1）目标**：完成 **1 名玩家 vs 3 个 AI 机器人** 的 4 人大乱斗完整可玩版本（含随机迷宫、物理子弹反弹、AI 寻路与弹射瞄准、回合计分与基础打击感），先以纯几何白盒跑通手感，再逐步接入美术与音效资源。

## 给 AI 开发代理（Antigravity）的阅读顺序

如果你是刚拉取本仓库的开发 Agent，请按以下顺序阅读文档后再开始编写代码：

1. [`AGENTS.md`](./AGENTS.md) — 开发规范、白盒优先原则、编码约束与阶段验收要求
2. [`docs/01_GAME_DESIGN.md`](./docs/01_GAME_DESIGN.md) — 完整玩法设计（1P vs 3 AI 规则、手感参数、AI 行为逻辑）
3. [`docs/02_ARCHITECTURE_AND_TECH_SPEC.md`](./docs/02_ARCHITECTURE_AND_TECH_SPEC.md) — Godot 4 工程目录、节点树设计、碰撞层规划与避坑指南
4. [`docs/03_IMPLEMENTATION_ROADMAP.md`](./docs/03_IMPLEMENTATION_ROADMAP.md) — M1–M6 分阶段开发路线图与验收标准
5. [`docs/04_ASSETS_AND_AUDIO_SPEC.md`](./docs/04_ASSETS_AND_AUDIO_SPEC.md) — 后期美术贴图与音效替换规范

## 仓库结构规划

```text
Tank-Trouble-Godot/
├── AGENTS.md                       # AI 协作开发指南
├── README.md                       # 项目说明
├── .gitignore                      # Godot 4 忽略配置
├── docs/                           # 设计与技术文档
│   ├── 01_GAME_DESIGN.md
│   ├── 02_ARCHITECTURE_AND_TECH_SPEC.md
│   ├── 03_IMPLEMENTATION_ROADMAP.md
│   └── 04_ASSETS_AND_AUDIO_SPEC.md
├── project.godot                   # (待创建) Godot 4 项目配置
├── scenes/                         # (待创建) 场景文件 (.tscn)
├── scripts/                        # (待创建) GDScript 脚本 (.gd)
└── assets/                         # (待创建) 美术与音效资源
```

## 快速开发路线概览

- **M1**：搭建工程 + 白盒坦克控制 + 子弹物理反弹
- **M2**：程序化随机迷宫生成（DFS + 环路打通）与防重叠出生点
- **M3**：3 个 AI 机器人（网格 A* 寻路 + 视线/一次反弹射击 + 基础躲弹）
- **M4**：完整回合循环（2.5 秒同归于尽判定窗）、计分板 HUD 与结算流程
- **M5**：打击感打磨（后坐力、火花/爆炸粒子、微震屏、程序化复古音效）
- **M6（扩展）**：经典道具系统（激光/散弹/追踪弹）与正式美术资源替换
