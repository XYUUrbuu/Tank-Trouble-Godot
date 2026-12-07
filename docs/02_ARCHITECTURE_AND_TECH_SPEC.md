# 02 · Godot 4 架构与技术规格书

## 1. 工程基础配置 (`project.godot`)

- **渲染器**：`Forward+` 或 `Compatibility`（2D 游戏推荐 `GL Compatibility`，启动快、兼容性最好，也方便以后导出 Web）。
- **窗口分辨率**：`1280 × 720`
- **拉伸模式（Stretch）**：
  - `mode`: `canvas_items`
  - `aspect`: `keep`
- **默认背景色**：浅灰白 `#EAECEF`（经典《坦克动荡》干净明亮的画风，高对比度凸显坦克与子弹）。

## 2. 物理碰撞层规划（Collision Layers & Masks）

严格按以下层级配置，避免子弹与坦克、墙体发生错误的物理推挤：

| Layer 位 | 名称 | 用途 |
| :--- | :--- | :--- |
| Layer 1 (`1`) | `walls` | 迷宫墙体（`StaticBody2D`） |
| Layer 2 (`2`) | `tanks` | 玩家与 AI 坦克（`CharacterBody2D`） |
| Layer 3 (`4`) | `bullets` | 反弹子弹（`CharacterBody2D`） |
| Layer 4 (`8`) | `pickups` | 道具（Phase 2 预留，`Area2D`） |

**碰撞 Mask 配置：**

- **Wall (`StaticBody2D`)**：Layer = `1`，Mask = `0`
- **Tank (`CharacterBody2D`)**：Layer = `2`，Mask = `1 | 2`（与墙体、其他坦克碰撞；子弹命中由子弹侧检测，防止子弹把坦克撞飞）
- **Bullet (`CharacterBody2D`)**：Layer = `3`，Mask = `1 | 2`（与墙体碰撞触发反弹，与坦克碰撞触发击毁；子弹之间不互撞）

## 3. 推荐目录结构

```text
├── project.godot
├── scenes/
│   ├── main.tscn                # 入口场景：管理状态机（菜单/对局/结算）、记分与场景切换
│   ├── arena.tscn               # 战场容器：挂载 Maze、Tanks、Bullets、FX、Camera2D
│   ├── tank/
│   │   └── tank.tscn            # 通用坦克场景（玩家与 AI 共用，挂载不同 Controller）
│   ├── bullet/
│   │   └── bullet.tscn          # 反弹子弹场景
│   └── ui/
│       ├── hud.tscn             # 顶部/底部 4 阵营计分栏 + 回合倒计时提示
│       └── menu_overlay.tscn    # 开始界面 / 暂停菜单 / 最终胜利结算面板
├── scripts/
│   ├── autoload/
│   │   ├── game_config.gd       # (可选 Autoload) 全局常量、阵营配色与可调参数
│   │   └── sfx_manager.gd       # (M5) 程序化复古音效生成器 / 音频播放池
│   ├── core/
│   │   ├── main.gd              # 回合流程控制、2.5s 结算延迟、比分管理
│   │   └── maze_generator.gd    # 迷宫数据生成、墙体绘制/碰撞构建、AStar2D 导航图构建
│   ├── tank/
│   │   ├── tank.gd              # 坦克本体物理移动、开火、弹匣计数、受击销毁
│   │   ├── player_controller.gd # 读取键盘输入驱动 Tank
│   │   └── bot_controller.gd    # 3 个 AI 机器人的寻路、躲弹、直线/反弹射击逻辑
│   ├── bullet/
│   │   └── bullet.gd            # 子弹匀速运动、move_and_collide 反弹、自伤保护与定时销毁
│   └── ui/
│       └── hud.gd               # 监听比分与回合信号刷新界面
└── assets/
    ├── art/                     # 后期美术贴图目录
    └── audio/                   # 后期音效目录
```

## 4. 核心场景节点树设计

### 4.1 `main.tscn`
```text
Main (Node) [main.gd]
├── Arena (Node2D)               # 承载每回合重建的迷宫、坦克、子弹
│   ├── MazeRoot (Node2D)        # MazeGenerator 生成的墙体与地板
│   ├── TanksContainer (Node2D)
│   ├── BulletsContainer (Node2D)
│   ├── FXContainer (Node2D)     # 爆炸、火花、烟雾粒子
│   └── Camera2D                 # 居中对齐迷宫，支持微震屏
└── CanvasLayer
    ├── HUD (Control)            # 4 个阵营比分卡片 + 状态横幅
    └── MenuOverlay (Control)    # 开始 / 暂停 / 获胜弹窗
```

### 4.2 `tank.tscn`
```text
Tank (CharacterBody2D) [tank.gd]
├── CollisionShape2D             # CircleShape2D (radius = 18.0)
├── Visuals (Node2D)             # 独立视觉容器，便于后期替换 Sprite2D
│   ├── BodyPolygon (Polygon2D)  # 白盒车身（带履带轮廓）
│   ├── TurretPolygon (Polygon2D)# 白盒炮塔 + 炮管
│   └── ColorBadge (Polygon2D)   # 阵营颜色标识
├── Muzzle (Marker2D)            # 炮口生成点，position = Vector2(28, 0)
├── FireCooldownTimer (Timer)    # one_shot = true, wait_time = 0.22
└── ControllerSlot (Node)        # 运行时挂载 PlayerController 或 BotController
```

> **朝向约定**：Godot 2D 中 `rotation = 0` 默认朝向右方（`Vector2.RIGHT` / `+X`）。所有坦克白盒绘制和炮口 `Muzzle` 均以**向右为正前方**，移动向量直接使用 `Vector2.RIGHT.rotated(rotation)`，避免 90 度角度偏移 bug。

### 4.3 `bullet.tscn`
```text
Bullet (CharacterBody2D) [bullet.gd]
├── CollisionShape2D             # CircleShape2D (radius = 4.5)
├── Visual (Polygon2D)           # 圆形黑色/深灰子弹（后期换 Sprite2D）
└── LifeTimer (Timer)            # one_shot = true, wait_time = 8.0
```

## 5. 关键算法与防坑实现细节

### 5.1 子弹反弹与命中判定 (`bullet.gd`)
在 `_physics_process(delta)` 中：
1. 递增 `age += delta`。
2. 调用 `var collision := move_and_collide(velocity * delta)`。
3. 若发生碰撞：
   - 获取 `var collider := collision.get_collider()`。
   - **若撞到坦克**：
     - 如果 `collider == owner_tank and age < self_hit_grace_time`（`0.12s`），忽略该次碰撞（可通过 `add_collision_exception_with(owner_tank)` 在出生时加例外，`0.12s` 后 `remove_collision_exception_with(owner_tank)` 实现，最干净！）。
     - 否则调用 `collider.die()` 并销毁自身。
   - **若撞到墙体**：
     - `velocity = velocity.bounce(collision.get_normal())`
     - 若剩余位移 `collision.get_remainder()` 较大，可顺着新方向再执行一次短距离移动，避免高速卡角。
     - 发出 `bounced` 信号用于播放弹墙火花与音效。

### 5.2 炮口贴墙开火防穿墙
当坦克炮口紧贴墙壁开火时，如果直接在 `Muzzle.global_position` 生成子弹，子弹可能出生在墙体内部或直接穿透到墙的另一侧。
**解决方法**：开火前从 `tank.global_position` 向 `muzzle.global_position` 做一次短射线检测（`intersect_ray`，Mask = `walls`）：
- 若射线命中墙体，则在命中点沿反方向回退 `5 px` 作为子弹生成点（这样子弹会立刻正常弹墙而不是穿墙）。
- 若未命中，则在 `muzzle.global_position` 生成。

### 5.3 迷宫与 `AStar2D` 导航图 (`maze_generator.gd`)
- 迷宫用二维数组存储每个格子的 4 面墙状态（`top`, `right`, `bottom`, `left`）。
- 生成墙体 `StaticBody2D` 时，**合并同一行的连续水平墙与同一列的连续垂直墙**（或按边生成带圆角端点的线段矩形），减少物理体数量并避免子弹在两段墙接缝处出现诡异的法线反弹！
- 同时构造一个 `AStar2D` 实例：
  - 每个格子 `(x, y)` 注册为一个点，ID 为 `y * cols + x`，坐标为该格子的世界中心点。
  - 若相邻两格之间无墙，调用 `astar.connect_points(id_a, id_b)`。
  - AI 寻路只需调用 `astar.get_point_path(my_cell_id, target_cell_id)`，零延迟、绝对可靠。

### 5.4 AI 一次反弹预测算法（Bot 2 特色 / 通用增强）
1. 从自身中心向 `N` 个方向（例如每 15° 一条，或针对目标附近的扇区）发射 `intersect_ray`（Mask = `walls | tanks`）。
2. 如果第一段射线撞到 `wall`，计算反射方向 `reflected = dir.bounce(hit.normal)`，从 `hit.position + hit.normal * 2.0` 再发射第二段射线。
3. 若第二段射线直接命中敌方坦克，且自身不在紧贴反弹路径的危险区内，则判定为**有效弹射解**，AI 旋转炮口至 `dir` 并开火！
