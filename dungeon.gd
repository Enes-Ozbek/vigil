class_name Dungeon
extends Node2D

# The ruined chapel the whole game is fought in.
#
# The stone itself is a painting (tools/build_chapel_floor.py) relit every frame
# by look/chapel.gdshader, so it costs one draw call however large the arena
# gets. What this file owns is everything in the room that MOVES: the glass, the
# rose set into the middle of the floor, and the candles.
#
# Colour discipline: the room is moon-blue and stone-grey and nothing else. The
# braziers it used to have were red discs with a pale middle, which is also a
# fair description of a Hollow Mage's bolt. Candles are gold, and gold is never
# the thing that is hurting you. See docs/STYLE.md.

# How much wall is painted past each edge of the arena, in world units. The view
# is allowed to run out this far (main.view_centre) so there IS an edge to see.
# tools/build_chapel_floor.py states the same three numbers.
const WALL_TOP := 96.0
const WALL_SIDE := 40.0
const WALL_BOTTOM := 40.0

# The arena the painting was made for. A different MAP_SCREENS stretches it to
# fit, which still plays; re-running the painter is what makes it look right.
const PAINTED := Vector2(1920.0, 1080.0)

const ROSE_RADIUS := 196.0

const LOOK := "res://assets/look/"
const GLASS_FRAME := Vector2(60.0, 74.0)
const GLASS_COUNT := 8

# Where the wicks are in each cluster of candles.png, measured from the middle
# of the wax. build_chapel_props.py prints this table; do not edit it by hand.
const CANDLE_CELL := Vector2(40.0, 32.0)
const CANDLE_TIPS := [
	[Vector2(-7.0, -13.0), Vector2(6.5, -9.0), Vector2(0.5, -15.0), Vector2(10.0, -6.0), Vector2(-11.0, -6.0)],
	[Vector2(-1.5, -15.0), Vector2(7.0, -11.0), Vector2(-7.5, -7.0)],
	[Vector2(-9.0, -8.0), Vector2(-4.0, -13.0), Vector2(3.5, -17.0), Vector2(9.0, -11.0), Vector2(0.5, -7.0), Vector2(13.5, -4.0)],
	[Vector2(0.0, -12.0), Vector2(8.0, -6.0), Vector2(-8.0, -4.0)],
	[Vector2(-6.0, -18.0), Vector2(0.5, -12.0), Vector2(7.0, -14.0), Vector2(-10.0, -10.0), Vector2(11.0, -7.0)],
	[Vector2(-2.5, -10.0), Vector2(4.5, -13.0), Vector2(-8.5, -4.0), Vector2(10.0, -7.0)],
]
const FLAME_CELL := Vector2(12.0, 18.0)
const FLAME_FRAMES := 10
const FLAME_HZ := 12.0

# Somebody has been tending this place. Eight clusters stand round the rose;
# the rest are at the feet of the buttresses, along the walls, and on graves.
const CANDLES := [
	Vector2(240, 24), Vector2(480, 22), Vector2(720, 24), Vector2(1200, 24),
	Vector2(1440, 22), Vector2(1680, 24),
	Vector2(28, 300), Vector2(30, 792), Vector2(1892, 300), Vector2(1890, 792),
	Vector2(236, 1052), Vector2(700, 1056), Vector2(1220, 1056), Vector2(1684, 1052),
	Vector2(466, 322), Vector2(632, 746), Vector2(1290, 338), Vector2(1532, 756),
	Vector2(208, 712), Vector2(1738, 280), Vector2(1140, 936), Vector2(484, 982),
]
const RING_RADIUS := 262.0

const GOLD := Color(1.00, 0.66, 0.30)

var size := PAINTED
var hour := {}

# What the player can currently see, in world units. Anything off it is skipped.
var view := Rect2()

var rose: Rose

var _candles: Array = []       # {pos, kind, phase, burn, want, wait}
var _t := 0.0
var _flame_step := -1

var _stone: Texture2D
var _wax: Node2D
var _fire: Node2D
var _glass: Node2D
var _rays: Node2D
var _tex_wax: Texture2D
var _tex_fire: Texture2D
var _tex_glass: Texture2D
var _tex_gobo: Texture2D


func _ready() -> void:
	z_index = -50             # behind the player, enemies and bullets
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func setup(arena_size: Vector2) -> void:
	size = arena_size
	_stone = load(LOOK + "chapel.png")
	_tex_wax = load(LOOK + "candles.png")
	_tex_fire = load(LOOK + "flame.png")
	_tex_glass = load(LOOK + "windows.png")
	_tex_gobo = load(LOOK + "gobo.png")
	hour = Nights.hour(1.0)

	if rose == null:
		_glass = _child(_draw_glass)
		rose = Rose.new()
		rose.radius = ROSE_RADIUS
		rose.param("in_floor", 1.0)
		rose.param("texels", ROSE_RADIUS * 2.0)
		# Held right down. This is the floor, and the floor does not get to be
		# brighter than a spell going off on top of it.
		rose.param("energy", 0.40)
		rose.param("unlit", 0.95)
		add_child(rose)
		_wax = _child(_draw_wax)
		_fire = _child(_draw_fire)
		# Light standing in the air. Over everybody's heads, so walking under a
		# window is something you can see yourself do.
		_rays = _child(_draw_rays)
		_rays.z_index = 57
		var add := CanvasItemMaterial.new()
		add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		_rays.material = add
	rose.position = size * 0.5
	_place_candles()
	queue_redraw()


func _child(drawer: Callable) -> Node2D:
	var n := Node2D.new()
	add_child(n)
	n.draw.connect(drawer)
	return n


# Hand the room its materials. Look owns them, because they all have to point at
# the same picture of the light.
func dress(stone: Material, lit: Material, light_tex: Texture2D) -> void:
	material = stone
	_wax.material = lit
	rose.param("light", light_tex)


func _place_candles() -> void:
	_candles.clear()
	var spots := []
	for p in CANDLES:
		spots.append(p * (size / PAINTED))
	for i in 8:
		spots.append(size * 0.5 + Vector2.RIGHT.rotated(TAU * (float(i) + 0.5) / 8.0) * RING_RADIUS)
	for i in spots.size():
		_candles.append({"pos": spots[i], "kind": (i * 5 + i / 6) % CANDLE_TIPS.size(),
			"phase": float(i) * 1.73, "burn": 1.0, "want": 1.0, "wait": 0.0})


# --- the candles as a thing that can be frightened --------------------------

# Put every candle in the room out, nearest first, in a ring that travels.
func snuff(from: Vector2, speed := 900.0) -> void:
	for c in _candles:
		c["want"] = 0.0
		c["wait"] = (c["pos"] as Vector2).distance_to(from) / speed


func kindle(from: Vector2, speed := 900.0, to := 1.0) -> void:
	for c in _candles:
		c["want"] = to
		c["wait"] = (c["pos"] as Vector2).distance_to(from) / speed


func _process(delta: float) -> void:
	_t += delta
	for c in _candles:
		if c["wait"] > 0.0:
			c["wait"] = float(c["wait"]) - delta
		elif c["burn"] != c["want"]:
			c["burn"] = move_toward(c["burn"], c["want"], delta * (3.4 if c["want"] < c["burn"] else 1.6))
	# A flame is a flip-book, and it turns its pages at its own speed. Nothing
	# else in this node changes between frames, so nothing else is redrawn.
	var step := int(_t * FLAME_HZ)
	if step != _flame_step:
		_flame_step = step
		_fire.queue_redraw()


# A candle does not pulse, it gutters: mostly steady, with quick shallow dips.
func _flicker(c: Dictionary) -> float:
	var p: float = c["phase"]
	return 0.93 + 0.05 * sin(_t * 9.0 + p) + 0.04 * sin(_t * 23.0 + p * 3.1) \
		- 0.10 * maxf(0.0, sin(_t * 1.3 + p * 5.0) - 0.86) * 7.0


# Everything in the room that gives off light.
func shine(light: LightField) -> void:
	for c in _candles:
		var b: float = c["burn"]
		if b > 0.0:
			light.lamp(c["pos"] + Vector2(0.0, -8.0), 158.0 * (0.80 + 0.20 * b), GOLD, 1.25 * b * _flicker(c))

	var glow := rose.shine()
	if glow.a > 0.0:
		light.lamp(rose.position, ROSE_RADIUS * 1.9, glow, 0.22 + 0.55 * glow.a)

	# Moonlight, thrown down the room by the windows and leaning with the hour.
	var lean: float = hour["lean"]
	var col := Color(hour["glass"], 0.5 * float(hour["shaft"]))
	var k := size / PAINTED
	for i in GLASS_COUNT:
		var x := (120.0 + 240.0 * float(i)) * k.x
		light.beam(Transform2D(Vector2(0.86, 0.0), Vector2(-lean * 0.62, 0.80),
			Vector2(x + lean * 78.0, 124.0)), _tex_gobo, col)
	# The tall windows further back, that you never see, throw a second row.
	for i in 5:
		var x := (190.0 + 385.0 * float(i)) * k.x
		light.beam(Transform2D(Vector2(1.30, 0.0), Vector2(-lean * 0.95, 1.28),
			Vector2(x + lean * 150.0, 800.0 * k.y)), _tex_gobo, Color(col, col.a * 0.62))


# --- drawing ----------------------------------------------------------------

func _draw() -> void:
	var k := size / PAINTED
	draw_texture_rect(_stone, Rect2(-Vector2(WALL_SIDE, WALL_TOP) * k,
		(PAINTED + Vector2(WALL_SIDE * 2.0, WALL_TOP + WALL_BOTTOM)) * k), false)


func _draw_glass() -> void:
	var k := size.x / PAINTED.x
	var g: Color = hour["glass"]
	var s: float = hour["shaft"]
	# Coloured glass keeps its own colours; the night only tints them.
	var tint := Color.WHITE.lerp(g, 0.45) * (0.34 + 0.40 * s)
	for i in GLASS_COUNT:
		var x := (120.0 + 240.0 * float(i)) * k
		_glass.draw_texture_rect_region(_tex_glass,
			Rect2(x - GLASS_FRAME.x * 0.5, -20.0 - GLASS_FRAME.y, GLASS_FRAME.x, GLASS_FRAME.y),
			Rect2(float(i) * GLASS_FRAME.x, 0.0, GLASS_FRAME.x, GLASS_FRAME.y), Color(tint, 1.0))


# The bright end is at the glass and it is gone before it reaches the floor, so
# it says where the patch down there came from without lying on top of it.
func _draw_rays() -> void:
	var k := size.x / PAINTED.x
	var lean: float = hour["lean"]
	var g: Color = hour["glass"]
	var seen := view.grow(160.0)
	for i in GLASS_COUNT:
		var x := (120.0 + 240.0 * float(i)) * k
		if not seen.has_point(Vector2(x, 60.0)):
			continue
		var sway := 0.88 + 0.12 * sin(_t * 0.5 + float(i) * 1.9)
		for layer in 3:
			var w := 25.0 - 7.0 * float(layer)
			var top := Color(g, 0.050 * float(hour["shaft"]) * sway)
			var gone := Color(g, 0.0)
			_rays.draw_polygon(PackedVector2Array([
				Vector2(x - w, -34.0), Vector2(x + w, -34.0),
				Vector2(x + lean * 96.0 + w * 1.25, 196.0), Vector2(x + lean * 96.0 - w * 1.25, 196.0)]),
				PackedColorArray([top, top, gone, gone]))


func _draw_wax() -> void:
	for c in _candles:
		_wax.draw_texture_rect_region(_tex_wax,
			Rect2(c["pos"] - Vector2(CANDLE_CELL.x * 0.5, CANDLE_CELL.y - 7.0), CANDLE_CELL),
			Rect2(Vector2(float(c["kind"]) * CANDLE_CELL.x, 0.0), CANDLE_CELL))


func _draw_fire() -> void:
	var seen := view.grow(40.0)
	for c in _candles:
		var b: float = c["burn"]
		if b <= 0.02 or not seen.has_point(c["pos"]):
			continue
		var tips: Array = CANDLE_TIPS[c["kind"]]
		for i in tips.size():
			var f := (_flame_step + int(float(c["phase"]) * 7.0) + i * 3) % FLAME_FRAMES
			var k := b * (0.80 + 0.08 * float((i * 7) % 4))
			var at: Vector2 = c["pos"] + tips[i]
			_fire.draw_texture_rect_region(_tex_fire,
				Rect2(at - Vector2(FLAME_CELL.x * 0.5, FLAME_CELL.y - 2.0) * k, FLAME_CELL * k),
				Rect2(Vector2(float(f) * FLAME_CELL.x, 0.0), FLAME_CELL))


func set_hour(h: Dictionary) -> void:
	hour = h
	_glass.queue_redraw()
	_rays.queue_redraw()
