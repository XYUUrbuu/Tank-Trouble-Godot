# AGENTS.md — AI 协作开发规范

本文件用于指导本地 AI 编程代理（如 Antigravity）高效、稳定地完成本项目的 Godot 4 开发。

## 1. 核心开发原则

1. **白盒优先（Whitebox First）**
   - 在 M1–M4 阶段，**不要等待外部图片或音频文件**。
   - 使用 Godot 内置的 `Polygon2D`、`Line2D`、`ColorRect`、`_draw()` 或程序生成的 `ImageTexture` 绘制坦克、迷宫墙体、子弹和特效。
   - 视觉节点（`Visuals`）必须与物理碰撞节点（`CollisionShape2D`）解耦，方便后期直接替换成透明 PNG 贴图而不破坏手感。

2. **分阶段推进，拒绝一次性堆砌**
   - 严格按照 [`docs/03_IMPLEMENTATION_ROADMAP.md`](./docs/03_IMPLEMENTATION_ROADMAP.md) 的 **M1 → M2 → M3 → M4 → M5 → M6** 顺序开发。
   - 每完成一个里程碑，先自检该阶段的验收标准（DoD），确保 Godot 项目可正常启动、无报错、核心机制手感达标后再进入下一阶段。

3. **引擎版本与代码风格**
   - 目标引擎：**Godot 4.x**（兼容 Godot 4.3+ 至最新 4.x 稳定版，使用标准 GDScript 2.0 语法）。
   - 强制使用**静态类型标注**（如 `var speed: float = 180.0`、`func fire() -> void:`），减少运行时隐性错误。
   - 所有影响手感的数值（移动速度、转向速度、子弹速度、反弹寿命、迷宫尺寸、AI 反应间隔）必须使用 `@export` 暴露，便于在编辑器 Inspector 中微调。
   - 组件间通信优先使用 **Signal（信号）**（如 `tank_destroyed`、`bullet_expired`、`round_finished`），避免硬编码深层 `get_parent().get_parent()` 路径。

## 2. 关键防坑红线

- **坦克碰撞体必须用圆形（`CircleShape2D`）**：绝不要用矩形做坦克主碰撞体，否则在窄迷宫拐角旋转时会卡死在墙里。
- **子弹防出生自爆**：子弹生成点必须在炮管前端的 `Muzzle` (`Marker2D`) 处，并增加 `0.12s` 的发射者免疫宽限期（或检测炮口是否已嵌入墙内，若嵌入则安全退回坦克中心方向一点再发射）。
- **子弹物理反弹使用 `move_and_collide()`**：不要用 `Area2D` 手算角度，使用 `CharacterBody2D` 配合 `var collision = move_and_collide(velocity * delta)` 和 `velocity = velocity.bounce(collision.get_normal())`，确保在墙角也能稳定反弹不穿墙。
- **迷宫 AI 寻路优先使用网格 A* (`AStarGrid2D` / `AStar2D`)**：程序化生成的迷宫结构天然是格子图，直接基于迷宫格子拓扑构建 `AStar2D` 节点连接（仅在两格之间无墙时连边），比实时烘焙 `NavigationPolygon` 更轻量、零延迟且 100% 不会卡死在墙边。

## 3. 工作流建议

- 建议每完成一个里程碑提交一次清晰的 commit（例如 `feat(m1): init godot project with tank movement and ricochet bullet`）。
- 如需调整文档中的参数或架构，请同步更新 `docs/` 下对应的 Markdown 文件，保持文档与代码一致。
