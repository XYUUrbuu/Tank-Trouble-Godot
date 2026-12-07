# 04 · 美术与音效资源规范

本文件定义了已准备好的 27 张透明 PNG 美术资产目录与尺寸规范。只要遵循本规范，替换白盒或直接接入贴图时**无需修改物理碰撞体尺寸或核心代码**。

## 1. 视角与画风基准

- **视角**：严格 **正俯视（Top-down 90°）**，无斜俯视透视变形。
- **画风**：粗描边卡通赛璐璐街机风（Tank Trouble 风格），高辨识度。
- **朝向规则**：所有坦克与带方向炮弹（激光、导弹、破片弹、炮口火焰）均**严格朝向正右方（3 点钟方向）**，与 Godot 2D `rotation = 0` 一致。

## 2. 已裁切透明 PNG 资产清单 (`assets/art/`)

完整机器可读清单见 [`assets/art/ASSET_MANIFEST.json`](../assets/art/ASSET_MANIFEST.json)：

### 坦克 (`assets/art/tanks/`)
- `tank_blue.png` (`64×64`) — 玩家（蓝方 `#2D7FF9`）
- `tank_red.png` (`64×64`) — Bot 1 红狼（红方 `#E5484D`）
- `tank_green.png` (`64×64`) — Bot 2 绿蛇（绿方 `#2EB872`）
- `tank_yellow.png` (`64×64`) — Bot 3 黄蜂（黄方 `#F5A623`）

### 地图模块 (`assets/art/map/`)
- `floor_tile.png` (`96×96`) — 浅灰水泥地砖，可无缝平铺
- `wall_horizontal.png` (`96×24`) — 水平装甲墙段
- `wall_vertical.png` (`24×96`) — 垂直装甲墙段
- `wall_corner.png` (`24×24`) — 墙角方形铆钉立柱

### 炮弹与道具 (`assets/art/projectiles/`, `assets/art/pickups/`)
- `projectiles/bullet.png` (`32×32`) — 标准反弹炮弹（缩放 0.5x 即为 16×16 高清渲染）
- `projectiles/projectile_laser.png` (`64×32`) — 激光能量弹
- `projectiles/projectile_missile.png` (`64×32`) — 追踪导弹
- `projectiles/projectile_frag.png` (`64×32`) — 破片弹
- `pickups/pickup_laser.png` / `pickup_missile.png` / `pickup_frag.png` / `pickup_shield.png` (`48×48`) — 4 款道具图标

### 战斗特效 (`assets/art/fx/`)
- `explosion_sheet.png` (`384×64`) — 6 帧水平爆炸雪碧图（每帧 `64×64`），同时提供独立单帧 `explosion_01.png` ~ `explosion_06.png`
- `muzzle_flash.png` (`64×48`) — 炮口开火火焰（朝右）
- `spark_ricochet.png` (`64×64`) — 子弹弹墙火花
- `spark_impact.png` (`48×48`) — 命中星光火花
- `scorch_mark.png` (`64×64`) — 爆炸地面焦痕

## 3. 音效清单 (`assets/audio/`)

格式统一使用 `.wav`（短音效，低延迟）或 `.ogg`（BGM/长音效），采样率 `44.1 kHz`：

- `sfx_shoot.wav` — 坦克开火闷响（约 `0.15s`）
- `sfx_bounce.wav` — 子弹撞墙清脆反弹声（约 `0.08s`，建议播放时加 `0.9–1.1` 随机音高偏移）
- `sfx_explode.wav` — 坦克被击毁爆炸声（约 `0.45s`）
- `sfx_round_win.wav` — 回合获胜提示音（约 `0.5s`）
- `sfx_draw.wav` — 同归于尽/平局提示音（约 `0.4s`）
- `sfx_pickup.wav` — 拾取道具音效（Phase 2）
