# 05 · 视觉全面升级方案：独立地图选择页 + 高清主题实景 + 新封面

本方案用于解决当前版本（`a1d16cdd`）的三大视觉痛点：
1. 地图主题挤在开始封面的 2 排小按钮里，过于拥挤廉价；
2. 局内 6 大主题全靠 `_draw()` 代码画简陋几何图形，且大部分画在 `outer_rect` 外侧被 `Camera2D` 裁切，进场后几乎看不到主题特色；
3. 开始封面的暗黑六边形赛博风与局内卡通坦克画风割裂。

## 1. 新增高清美术资产（解压 `tank_trouble_themes_and_cover.zip` 至仓库根目录）

全部为 `1280 × 720` 高清 PNG，统一粗描边赛璐璐街机卡通画风：

| 资源路径 | 用途 | 视觉说明 |
| :--- | :--- | :--- |
| `assets/art/ui/cover_bg.png` | 开始封面全屏主视觉 | 蓝/红/绿/黄 4 坦克跳弹激战主视觉，右侧留出深色呼吸区放置标题与按钮 |
| `assets/art/themes/theme_classic.png` | 经典工坊 (`classic`) | 中央明亮浅灰装甲地板 + 四周工业廊道、警戒条纹与探照灯 |
| `assets/art/themes/theme_new_year.png` | 新春佳节 (`new_year`) | 中央暖米白祥云石庭 + 四周朱红屋檐、宫灯、梅花与祥云 |
| `assets/art/themes/theme_christmas.png` | 圣诞雪夜 (`christmas`) | 中央明亮雪地广场 + 四周挂满暖色灯串的雪松、木栅栏与礼盒 |
| `assets/art/themes/theme_dragon_boat.png` | 端午龙舟 (`dragon_boat`) | 中央淡玉青竹木庭台 + 四周碧绿江水、竞渡龙舟、翠竹与粽叶 |
| `assets/art/themes/theme_west_lake.png` | 烟雨西湖 (`west_lake`) | 中央淡青石板露台 + 四周西湖碧水、荷花荷叶、垂柳、石栏与三潭印月 |
| `assets/art/themes/theme_alpine.png` | 云海高山 (`alpine`) | 中央浅灰花岗岩山顶平台 + 四周雪崖、高山松林、翻涌云海与登山旗 |

> **关键设计**：这 6 张主题图**全部采用正俯视 90° 构图，中央约 72% 区域为明亮、低干扰的高对比度战斗场地，四周约 14% 边缘为精致主题景致**。因此它们**同时**作为「独立地图选择页」的卡片封面图 + 「局内战场」的全屏实景底图。

## 2. 界面流程拆分（改为两页式高级结构）

### 页面 A：全新开始封面 (`scenes/ui/title_cover.tscn`)
- **视觉升级**：
  - 删除旧版 `ShaderBg`（暗黑赛博六边形 Shader）以及拥挤的地图主题按钮、弹道预览小框。
  - 背景铺满 `assets/art/ui/cover_bg.png`（`TextureRect`，`STRETCH_KEEP_ASPECT_COVERED`），右侧叠加一层轻柔的水平暗色渐变遮罩（左透明 → 右深蓝黑 `alpha=0.78`），保证按钮与文字清晰锐利。
- **右侧精简操作区**：
  - 大标题：**坦克动荡** + 副标 `TANK TROUBLE`
  - 4 个极简阵营徽章（仅显示小坦克图标 + 名字，不占大面积）
  - 3 个清晰按钮：
    1. **「选择地图与开战 ▸」**（主按钮，进入独立地图选择页）
    2. **「快速开始（随机主题）」**（次按钮，跳过选图直接开打）
    3. **「音效：开 / 关」**（右上角或底部小按钮）

### 页面 B：独立地图选择界面 (`scenes/ui/map_select_screen.tscn`)
- **新增独立全屏界面**，作为 `Main/CanvasLayer` 下的独立节点，在 `TITLE` 和 `PLAYING` 之间过渡（`GameState.MAP_SELECT`）。
- **布局结构（1280×720 黄金比例）**：
  - **顶部栏（64 px）**：左侧 `← 返回封面` 按钮；中间标题 `选择战场主题`；右侧紧凑配置条（目标胜场 `3/5/7/10` + 地图尺寸 `随机/小/中/大` + AI 难度 `休闲/精英/大师`，用胶囊分段开关呈现）。
  - **中央主体（3 列 × 2 行 大尺寸实景卡片网格）**：
    - 6 张卡片直接展示对应 `theme_<id>.png` 的高清缩略图（圆角裁剪 `12px`），底部叠一层半透明渐变信息条显示 **主题名（如「新春佳节」）+ 副标（如「朱墙灯笼」）**。
    - 交互效果：鼠标悬停卡片轻微放大（`1.03x`）+ 主题色描边发光；选中态显示醒目高亮边框与右上角「已选」徽章；支持双击卡片直接进入战斗。
  - **底部操作栏（72 px）**：
    - 左侧：**「每回合随机轮换主题」** 独立开关按钮（开启时 6 张卡呈现柔和轮换高亮状态，关闭时锁定当前选中的主题）。
    - 右侧：大号主按钮 **「进入战场 ▸」**。

## 3. 局内地图实景渲染改造 (`maze_generator.gd` & `map_theme_renderer.gd`)

1. **用实景 PNG 彻底替换简陋的 `_draw()` 风景和纯色地板**：
   - 在 `GameConfig.MAP_THEME_DEFS` 中为每个主题新增 `"bg_texture": "res://assets/art/themes/theme_<id>.png"`。
   - `maze_generator.gd` 生成迷宫时，在 `z_index = -5` 放置一个全屏实景 `Sprite2D` 加载 `bg_texture`：
     - **对齐技巧（最关键！）**：将 `theme_<id>.png` 的中央 72% 安全区与迷宫的 `outer_rect` 对齐——即设置该 `Sprite2D` 的尺寸约为 `Vector2(outer_rect.size.x / 0.72, outer_rect.size.y / 0.72)`（或按 16:9 等比放大至完全覆盖 `outer_rect` 并在四周留出 14% 风景边），同时把 `fit_camera()` 的 `padding` 适当调大（让迷宫外圈四周能完整露出灯笼、雪松、龙舟、西湖荷花、云海山峰！）。
   - **去掉不透明纯色 `FloorBase` 遮挡**：
     - 不再在迷宫内部画实心 `Polygon2D` 盖住底图！改为仅绘制极淡的网格参考线（`alpha <= 0.14`），让插画里精致的青石板、雪地、竹木、祥云庭院地板完整透出来！
   - **保留并精简真正加分的动态层**：
     - 保留 `ThemeWallCanvas`（或让墙体视觉更精致且与各主题色彩协调）+ 墙体阴影 + 柔和环境天气粒子（`ThemeAmbientParticles`：新年火星、圣诞飘雪、端午竹叶、西湖花瓣、高山风雪）。
     - 删除 `map_theme_renderer.gd` 中 700+ 行简陋的 `_draw_palace_lantern` / `_draw_christmas_tree` / `_draw_dragon_boat` / `_draw_west_lake_scenery` / `_draw_alpine_scenery` 代码，大幅减重并显著提升帧率与美观度。
2. **局内 HUD 美化**：
   - 将顶部 `TopBar` 改为轻盈悬浮玻璃质感（半透明深色胶囊卡片 + 圆角 `10px`），高度压缩至 `56–60px`，把更多画面留给精美的实景战场。
