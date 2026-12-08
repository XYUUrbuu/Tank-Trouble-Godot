extends Node
## Global configuration constants, collision masks, palette colors, asset paths, and tuning defaults.

# Physics layer bitmasks (match [layer_names] in project.godot)
const LAYER_WALLS: int = 1
const LAYER_TANKS: int = 2
const LAYER_BULLETS: int = 4
const LAYER_PICKUPS: int = 8

# Scene tree group names
const GROUP_WALLS: StringName = &"walls"
const GROUP_TANKS: StringName = &"tanks"
const GROUP_BULLETS: StringName = &"bullets"
const GROUP_PICKUPS: StringName = &"pickups"

# Arena / maze layout dimensions
const CELL_SIZE: float = 96.0
const WALL_THICKNESS: float = 12.0
const DEFAULT_MAZE_COLS: int = 10
const DEFAULT_MAZE_ROWS: int = 7
const MIN_MAZE_COLS: int = 8
const MAX_MAZE_COLS: int = 12
const MIN_MAZE_ROWS: int = 6
const MAX_MAZE_ROWS: int = 8
const HUD_TOP_BAR_HEIGHT: float = 58.0

# Visual palette
const COLOR_BACKGROUND: Color = Color("#232A35")
const COLOR_FLOOR: Color = Color("#F7F8FA")
const COLOR_GRID_LINE: Color = Color("#E1E4E8")
const COLOR_WALL: Color = Color("#3A414C")
const COLOR_BLUE: Color = Color("#2D7FF9")
const COLOR_RED: Color = Color("#E5484D")
const COLOR_GREEN: Color = Color("#2EB872")
const COLOR_YELLOW: Color = Color("#F5A623")

# Imported PNG asset paths (res://)
const TEXTURE_COVER_BG: String = "res://assets/art/ui/cover_bg.png"
const TEXTURE_FLOOR: String = "res://assets/art/map/floor_tile.png"
const TEXTURE_WALL_H: String = "res://assets/art/map/wall_horizontal.png"
const TEXTURE_WALL_V: String = "res://assets/art/map/wall_vertical.png"
const TEXTURE_WALL_CORNER: String = "res://assets/art/map/wall_corner.png"
const TEXTURE_BULLET: String = "res://assets/art/projectiles/bullet.png"
const TEXTURE_EXPLOSION_SHEET: String = "res://assets/art/fx/explosion_sheet.png"
const TEXTURE_MUZZLE_FLASH: String = "res://assets/art/fx/muzzle_flash.png"
const TEXTURE_SPARK_RICOCHET: String = "res://assets/art/fx/spark_ricochet.png"
const TEXTURE_SPARK_IMPACT: String = "res://assets/art/fx/spark_impact.png"
const TEXTURE_SCORCH_MARK: String = "res://assets/art/fx/scorch_mark.png"
const TEXTURE_PICKUP_LASER: String = "res://assets/art/pickups/pickup_laser.png"
const TEXTURE_PICKUP_FRAG: String = "res://assets/art/pickups/pickup_frag.png"
const TEXTURE_PICKUP_SHIELD: String = "res://assets/art/pickups/pickup_shield.png"
const TEXTURE_PICKUP_MISSILE: String = "res://assets/art/pickups/pickup_missile.png"
const TEXTURE_PROJ_LASER: String = "res://assets/art/projectiles/projectile_laser.png"
const TEXTURE_PROJ_FRAG: String = "res://assets/art/projectiles/projectile_frag.png"
const TEXTURE_PROJ_MISSILE: String = "res://assets/art/projectiles/projectile_missile.png"

const PICKUP_DEFS: Dictionary = {
	&"laser": {
		"label": "激光束",
		"short": "激光",
		"color": Color("#FF3B6B"),
		"texture": TEXTURE_PICKUP_LASER,
	},
	&"frag": {
		"label": "破片弹",
		"short": "破片",
		"color": Color("#FF9F1C"),
		"texture": TEXTURE_PICKUP_FRAG,
	},
	&"shield": {
		"label": "护盾",
		"short": "护盾",
		"color": Color("#38BDF8"),
		"texture": TEXTURE_PICKUP_SHIELD,
	},
	&"missile": {
		"label": "追踪导弹",
		"short": "导弹",
		"color": Color("#FF4D4F"),
		"texture": TEXTURE_PICKUP_MISSILE,
	},
}

const MAP_THEME_ORDER: Array[StringName] = [
	&"classic",
	&"new_year",
	&"christmas",
	&"dragon_boat",
	&"west_lake",
	&"alpine",
]

const MAP_THEME_DEFS: Dictionary = {
	&"classic": {
		"id": &"classic",
		"label": "经典工坊",
		"short": "经典",
		"subtitle": "装甲靶场",
		"accent_color": Color("#38BDF8"),
		"swatch_color": Color("#64748B"),
		"bg_outer": Color("#232A35"),
		"bg_edge": Color("#171C24"),
		"bezel_color": Color("#151A22"),
		"bezel_rim": Color("#4D596C"),
		"floor_color": Color("#F0F2F5"),
		"floor_alt": Color("#E4E8EE"),
		"grid_color": Color("#475569"),
		"wall_color": Color("#3A414C"),
		"wall_dark": Color("#22272F"),
		"wall_highlight": Color("#5D6878"),
		"wall_trim": Color("#7B889A"),
		"corner_color": Color("#2E3540"),
		"corner_accent": Color("#6E7B8C"),
		"shadow_color": Color(0.04, 0.06, 0.10, 0.30),
		"track_color": Color(0.14, 0.17, 0.22, 0.20),
		"vignette_color": Color(0.04, 0.06, 0.10, 1.0),
		"showcase_bg": Color("#090E18"),
		"bg_texture": "res://assets/art/themes/theme_classic.png",
		"safe_area": Vector2(0.76, 0.72),
		"tag": "经典",
		"use_classic_sprites": true,
	},
	&"new_year": {
		"id": &"new_year",
		"label": "新春佳节",
		"short": "新年",
		"subtitle": "朱墙灯笼",
		"accent_color": Color("#F59E0B"),
		"swatch_color": Color("#E63946"),
		"bg_outer": Color("#360D14"),
		"bg_edge": Color("#1B0509"),
		"bezel_color": Color("#541118"),
		"bezel_rim": Color("#F4C857"),
		"floor_color": Color("#F7EFE1"),
		"floor_alt": Color("#EFE2CC"),
		"grid_color": Color("#8B5E34"),
		"wall_color": Color("#A81C26"),
		"wall_dark": Color("#560A10"),
		"wall_highlight": Color("#DA3E44"),
		"wall_trim": Color("#F5C852"),
		"corner_color": Color("#7E121B"),
		"corner_accent": Color("#F7D15C"),
		"shadow_color": Color(0.22, 0.05, 0.06, 0.28),
		"track_color": Color(0.36, 0.23, 0.14, 0.18),
		"vignette_color": Color(0.18, 0.03, 0.04, 1.0),
		"showcase_bg": Color("#2B0C12"),
		"bg_texture": "res://assets/art/themes/theme_new_year.png",
		"safe_area": Vector2(0.78, 0.72),
		"tag": "节日",
		"use_classic_sprites": false,
	},
	&"christmas": {
		"id": &"christmas",
		"label": "圣诞雪夜",
		"short": "圣诞",
		"subtitle": "松林飞雪",
		"accent_color": Color("#34D399"),
		"swatch_color": Color("#22C55E"),
		"bg_outer": Color("#0F2436"),
		"bg_edge": Color("#07121C"),
		"bezel_color": Color("#17382A"),
		"bezel_rim": Color("#E6F3FF"),
		"floor_color": Color("#ECF4FB"),
		"floor_alt": Color("#DFECF7"),
		"grid_color": Color("#466D92"),
		"wall_color": Color("#1D633E"),
		"wall_dark": Color("#0D2F1D"),
		"wall_highlight": Color("#F4FAFF"),
		"wall_trim": Color("#D9383A"),
		"corner_color": Color("#4E301C"),
		"corner_accent": Color("#F5FAFF"),
		"shadow_color": Color(0.08, 0.18, 0.30, 0.26),
		"track_color": Color(0.34, 0.49, 0.65, 0.24),
		"vignette_color": Color(0.04, 0.11, 0.20, 1.0),
		"showcase_bg": Color("#0C1B2A"),
		"bg_texture": "res://assets/art/themes/theme_christmas.png",
		"safe_area": Vector2(0.70, 0.72),
		"tag": "节日",
		"use_classic_sprites": false,
	},
	&"dragon_boat": {
		"id": &"dragon_boat",
		"label": "端午龙舟",
		"short": "端午",
		"subtitle": "翠竹江澜",
		"accent_color": Color("#2DD4BF"),
		"swatch_color": Color("#14B8A6"),
		"bg_outer": Color("#0D2F32"),
		"bg_edge": Color("#06191C"),
		"bezel_color": Color("#4F3419"),
		"bezel_rim": Color("#D9A74A"),
		"floor_color": Color("#EBF2E8"),
		"floor_alt": Color("#DFE9DC"),
		"grid_color": Color("#2E6652"),
		"wall_color": Color("#1E6B50"),
		"wall_dark": Color("#0E3527"),
		"wall_highlight": Color("#4BA682"),
		"wall_trim": Color("#D8A447"),
		"corner_color": Color("#6B4423"),
		"corner_accent": Color("#E4B65B"),
		"shadow_color": Color(0.05, 0.16, 0.14, 0.28),
		"track_color": Color(0.18, 0.29, 0.24, 0.19),
		"vignette_color": Color(0.03, 0.13, 0.14, 1.0),
		"showcase_bg": Color("#0A2225"),
		"bg_texture": "res://assets/art/themes/theme_dragon_boat.png",
		"safe_area": Vector2(0.68, 0.75),
		"tag": "节日",
		"use_classic_sprites": false,
	},
	&"west_lake": {
		"id": &"west_lake",
		"label": "烟雨西湖",
		"short": "西湖",
		"subtitle": "荷风断桥",
		"accent_color": Color("#67D5C9"),
		"swatch_color": Color("#F288A8"),
		"bg_outer": Color("#164B52"),
		"bg_edge": Color("#0C2B30"),
		"bezel_color": Color("#DCE4E2"),
		"bezel_rim": Color("#32414D"),
		"floor_color": Color("#EDF2F1"),
		"floor_alt": Color("#E0E9E8"),
		"grid_color": Color("#40656C"),
		"wall_color": Color("#334350"),
		"wall_dark": Color("#1A242C"),
		"wall_highlight": Color("#F3F6F4"),
		"wall_trim": Color("#5D7384"),
		"corner_color": Color("#E9EEEC"),
		"corner_accent": Color("#2D3B46"),
		"shadow_color": Color(0.08, 0.16, 0.19, 0.26),
		"track_color": Color(0.22, 0.30, 0.34, 0.18),
		"vignette_color": Color(0.06, 0.17, 0.20, 1.0),
		"showcase_bg": Color("#11363C"),
		"bg_texture": "res://assets/art/themes/theme_west_lake.png",
		"safe_area": Vector2(0.65, 0.71),
		"tag": "风景",
		"use_classic_sprites": false,
	},
	&"alpine": {
		"id": &"alpine",
		"label": "云海高山",
		"short": "高山",
		"subtitle": "雪峰松岭",
		"accent_color": Color("#93C5FD"),
		"swatch_color": Color("#7CA7E8"),
		"bg_outer": Color("#1A2B3E"),
		"bg_edge": Color("#1E3348"),
		"bezel_color": Color("#2B3542"),
		"bezel_rim": Color("#CBDCEB"),
		"floor_color": Color("#E7EBF0"),
		"floor_alt": Color("#DCE2E9"),
		"grid_color": Color("#47586E"),
		"wall_color": Color("#424D5B"),
		"wall_dark": Color("#1E252E"),
		"wall_highlight": Color("#EAF3FA"),
		"wall_trim": Color("#6B7B8F"),
		"corner_color": Color("#38424F"),
		"corner_accent": Color("#E1EDF7"),
		"shadow_color": Color(0.07, 0.10, 0.16, 0.30),
		"track_color": Color(0.20, 0.24, 0.30, 0.22),
		"vignette_color": Color(0.06, 0.10, 0.16, 1.0),
		"showcase_bg": Color("#131E2D"),
		"bg_texture": "res://assets/art/themes/theme_alpine.png",
		"safe_area": Vector2(0.68, 0.73),
		"tag": "风景",
		"use_classic_sprites": false,
	},
}


## Returns the dictionary definition for a map theme ID, falling back cleanly to classic.
static func get_map_theme_def(theme_id: StringName) -> Dictionary:
	if MAP_THEME_DEFS.has(theme_id):
		return MAP_THEME_DEFS[theme_id] as Dictionary
	return MAP_THEME_DEFS[&"classic"] as Dictionary

# Optional external audio override base paths (checks .wav then .ogg before procedural fallback)
const SFX_BASE_PATHS: Dictionary = {
	&"shoot": "res://assets/audio/sfx_shoot",
	&"bounce": "res://assets/audio/sfx_bounce",
	&"explode": "res://assets/audio/sfx_explode",
	&"round_win": "res://assets/audio/sfx_round_win",
	&"draw": "res://assets/audio/sfx_draw",
	&"pickup": "res://assets/audio/sfx_pickup",
	&"ui_hover": "res://assets/audio/sfx_ui_hover",
	&"ui_click": "res://assets/audio/sfx_ui_click",
	&"countdown_tick": "res://assets/audio/sfx_countdown_tick",
	&"bullet_expire": "res://assets/audio/sfx_bullet_expire",
	&"radar_ping": "res://assets/audio/sfx_radar_ping",
	&"match_start": "res://assets/audio/sfx_match_start",
	&"laser_fire": "res://assets/audio/sfx_laser_fire",
	&"frag_burst": "res://assets/audio/sfx_frag_burst",
	&"shield_break": "res://assets/audio/sfx_shield_break",
	&"missile_fire": "res://assets/audio/sfx_missile_fire",
	&"portal_warp": "res://assets/audio/sfx_portal_warp",
	&"sudden_death": "res://assets/audio/sfx_sudden_death",
}

# Faction slot definitions (1 Player + 3 AI Bots)
const TANK_SLOTS: Array[Dictionary] = [
	{
		"id": 0,
		"name": "玩家",
		"short_name": "P1",
		"is_player": true,
		"personality": &"player",
		"role_label": "人类操控",
		"color": COLOR_BLUE,
		"texture": "res://assets/art/tanks/tank_blue.png",
	},
	{
		"id": 1,
		"name": "红狼",
		"short_name": "红狼",
		"is_player": false,
		"personality": &"aggro",
		"role_label": "激进追击",
		"color": COLOR_RED,
		"texture": "res://assets/art/tanks/tank_red.png",
	},
	{
		"id": 2,
		"name": "绿蛇",
		"short_name": "绿蛇",
		"is_player": false,
		"personality": &"sniper",
		"role_label": "弹射狙击",
		"color": COLOR_GREEN,
		"texture": "res://assets/art/tanks/tank_green.png",
	},
	{
		"id": 3,
		"name": "黄蜂",
		"short_name": "黄蜂",
		"is_player": false,
		"personality": &"evader",
		"role_label": "谨慎游走",
		"color": COLOR_YELLOW,
		"texture": "res://assets/art/tanks/tank_yellow.png",
	},
]

# Default gameplay feel constants (see docs/01_GAME_DESIGN.md)
const TANK_RADIUS: float = 18.0
const TANK_FORWARD_SPEED: float = 185.0
const TANK_BACKWARD_SPEED: float = 125.0
const TANK_TURN_SPEED: float = 3.6
const TANK_MAX_BULLETS: int = 5
const TANK_FIRE_COOLDOWN: float = 0.22

const BULLET_RADIUS: float = 4.5
const BULLET_SPEED: float = 340.0
const BULLET_LIFETIME: float = 8.0
const BULLET_SELF_HIT_GRACE: float = 0.12

const ROUND_END_DELAY: float = 2.5
const DEFAULT_WIN_SCORE: int = 5
