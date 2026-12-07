extends Node
## Global configuration constants, collision masks, palette colors, and tuning defaults.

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
const WALL_THICKNESS: float = 8.0

# Visual palette
const COLOR_BACKGROUND: Color = Color("#EAECEF")
const COLOR_FLOOR: Color = Color("#F7F8FA")
const COLOR_GRID_LINE: Color = Color("#E1E4E8")
const COLOR_WALL: Color = Color("#3A414C")
const COLOR_BLUE: Color = Color("#2D7FF9")
const COLOR_RED: Color = Color("#E5484D")
const COLOR_GREEN: Color = Color("#2EB872")
const COLOR_YELLOW: Color = Color("#F5A623")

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
