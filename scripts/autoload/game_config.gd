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

# Arena / maze layout dimensions
const CELL_SIZE: float = 96.0
const WALL_THICKNESS: float = 12.0
const DEFAULT_MAZE_COLS: int = 10
const DEFAULT_MAZE_ROWS: int = 7
const MIN_MAZE_COLS: int = 8
const MAX_MAZE_COLS: int = 12
const MIN_MAZE_ROWS: int = 6
const MAX_MAZE_ROWS: int = 8
const HUD_TOP_BAR_HEIGHT: float = 68.0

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
