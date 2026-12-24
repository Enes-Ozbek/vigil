class_name Nave
extends Node2D

# What stands behind the menu: the chapel from the door, at night, with one
# person in it. nave.gdshader builds the room, the Rose is the window, and this
# puts the candles, the figure and the watchers in the dark where they belong.
#
# The window is not a picture of a window, it is yours. A pane is lit for every
# vigil you have ever held, counted out one at a time as the menu opens -- the
# line under the title says something is still counting, and this is it doing so.
# Every pane throws its own colour down the floor, so the better you have done
# the more light there is in the room.

const ROSE_AT := Vector2(1270.0, 400.0)
const ROSE_R := 350.0
const FLOOR_H := 398.0                 # rose's middle to where the end wall meets the floor
const FIGURE := 1.36                   # how far up the nave they stand; 1 is the wall

# [which side, how far across, how far up the nave, which cluster of candles]
const CANDLES := [
	[-1.0, 118.0, 1.05, 3], [1.0, 126.0, 1.05, 1],
	[-1.0, 304.0, 1.12, 0], [1.0, 298.0, 1.12, 4],
	[-1.0, 318.0, 1.27, 2], [1.0, 326.0, 1.28, 0],
	[-1.0, 330.0, 1.50, 4], [1.0, 322.0, 1.49, 2],
]
const COUNT_FROM := 0.45               # when it starts counting your vigils
const COUNT_EACH := 0.105

var size := Vector2(1920.0, 1080.0)
var rose: Rose

# Where the eye looks, in screen pixels, and how wide it is open. The menu says.
var watching := ROSE_AT
var wide := 1.0

var _held := 0
var _through := 0.0
var _t := 0.0
var _light: LightField
var _stone: Node2D
var _wax: Node2D
var _fire: Node2D
var _shadow: Node2D
var _figure: Node2D
var _air: Node2D
var _stone_mat: ShaderMaterial
var _air_mat: ShaderMaterial
var _who: SpriteAnim
var _who_id := ""
var _eyes: Array = []
var _sparks: Array = []
var _dust: Array = []
var _shown := PackedFloat32Array()


func setup(best_vigil: int, who: Dictionary) -> void:
	# The furthest you have been is the one you fell in, so that pane is only
	# part full and every one before it is yours.
	_held = clampi(best_vigil - 1, 0, Rose.COUNT)
	_through = 0.42 if best_vigil > 0 else 0.0
	_shown.resize(Rose.COUNT)

	_light = LightField.new()
	add_child(_light)
	var tex := _light.get_texture()

	_stone = _layer(_draw_stone)
	_stone_mat = _shader("res://look/nave.gdshader")
	_stone_mat.set_shader_parameter("light", tex)
	_stone.material = _stone_mat

	rose = Rose.new()
	rose.position = ROSE_AT
	rose.radius = ROSE_R
	rose.param("texels", ROSE_R)          # on the same two-pixel grid as the wall
	rose.eye_open = 0.0
	add_child(rose)

	# The beams hang in the air behind whoever is standing in them. In front, a
	# near-black figure turns into fog.
	_air = _layer(_draw_air)
	_air_mat = _shader("res://look/air.gdshader")
	_air.material = _air_mat

	var creature := _shader("res://look/creature.gdshader")
	creature.set_shader_parameter("light", tex)
	_shadow = _layer(_draw_shadow)
	_wax = _layer(_draw_wax)
	_wax.material = creature
	_fire = _layer(_draw_fire)
	_figure = _layer(_draw_figure)
	_dress_figure(who, tex)

	var bits := _layer(_draw_bits)
	bits.name = "Bits"

	for m: ShaderMaterial in [_stone_mat, _air_mat]:
		m.set_shader_parameter("size", size)
		m.set_shader_parameter("rose_at", ROSE_AT)
		m.set_shader_parameter("rose_r", ROSE_R)
		var hues := PackedVector3Array()
		for c in Nights.PANES:
			hues.append(Vector3(c.r, c.g, c.b))
		m.set_shader_parameter("pane", hues)
	_stone_mat.set_shader_parameter("floor_h", FLOOR_H)

	for i in 7:
		_eyes.append({"at": Vector2.ZERO, "wait": randf_range(3.0, 16.0), "open": 0.0, "hold": 0.0, "gap": 7.0, "far": 1.0})
	for i in 46:
		_dust.append({"at": Vector2(randf_range(760.0, 1780.0), randf_range(300.0, 1060.0)), "phase": randf() * TAU,
			"rate": randf_range(0.3, 0.9), "size": 2.0 if randf() < 0.75 else 4.0})
	_process(0.0)


func _layer(drawer: Callable) -> Node2D:
	var n := Node2D.new()
	n.draw.connect(drawer)
	add_child(n)
	return n


static func _shader(path: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(path)
	return m


func _dress_figure(who: Dictionary, tex: Texture2D) -> void:
	var anims: Dictionary = who.get("anims", {})
	_who_id = String(who.get("id", ""))
	if not anims.has("idle"):
		return
	_who = SpriteAnim.new()
	_who.frame_size = who.get("frame", Vector2i(64, 64))
	_who.pivot = who.get("pivot", Vector2(32.0, 32.0))
	_who.scale = float(who.get("scale", 1.0)) * 5.0
	_who.play("idle", anims["idle"])
	var m := _shader("res://look/creature.gdshader")
	m.set_shader_parameter("light", tex)
	m.set_shader_parameter("rim", 0.62)
	if Look.WHITE_IS.has(_who_id):
		var c: Color = Look.WHITE_IS[_who_id]
		m.set_shader_parameter("white_glow", 1.0)
		m.set_shader_parameter("white_is", Vector3(c.r, c.g, c.b))
	_figure.material = m


# Somewhere on the floor, `across` from the middle and `up` the nave.
static func on_floor(across: float, up: float) -> Vector2:
	return ROSE_AT + Vector2(across * up, FLOOR_H * up)


# --- every frame ------------------------------------------------------------

func _process(delta: float) -> void:
	_t += delta
	var in_k := smoothstep(0.0, 0.8, _t)
	_count_the_vigils()

	# Now and then the moon comes out from behind something, and for a few
	# seconds you can see the panes you have not lit yet.
	var pass_by := pow(maxf(0.0, sin((_t - 3.0) * TAU / 21.0)), 5.0)
	var moon := lerpf(0.36, 0.24, clampf(float(_held) / 6.0, 0.0, 1.0)) + 0.42 * pass_by
	moon *= in_k
	rose.param("unlit", 0.10 + 0.85 * moon)
	rose.param("energy", 1.0)
	var opens := COUNT_FROM + COUNT_EACH * float(_held) + 0.35
	var lid := smoothstep(opens, opens + 0.55, _t) * wide
	rose.eye_open = lerpf(rose.eye_open, lid, 1.0 - exp(-delta * 9.0)) if delta > 0.0 else 0.0
	rose.look = rose.look.lerp((watching - ROSE_AT) / Vector2(620.0, 460.0), 1.0 - exp(-delta * 6.0))

	var h := Nights.hour(float(maxi(_held + 1, 1)))
	var dark: Color = h["moon"]
	_stone_mat.set_shader_parameter("night", Vector3(dark.r, dark.g, dark.b) * 0.165 * (0.55 + 0.45 * in_k))
	# A window with two panes lit still has to light the room.
	_stone_mat.set_shader_parameter("flood", lerpf(1.55, 1.0, clampf(float(_held) / 9.0, 0.0, 1.0)) * in_k)
	_air_mat.set_shader_parameter("power", lerpf(5.2, 3.9, clampf(float(_held) / 9.0, 0.0, 1.0)) * in_k)
	for m: ShaderMaterial in [_stone_mat, _air_mat]:
		m.set_shader_parameter("lit", _shown)
		m.set_shader_parameter("moon", moon)
		m.set_shader_parameter("eye_open", rose.eye_open)

	_shine(in_k)
	if _who != null:
		_who.advance(delta)
	_tick_eyes(delta)
	_tick_sparks(delta)
	for n in [_wax, _fire, _shadow, _figure, get_node_or_null("Bits")]:
		if n != null:
			n.queue_redraw()


func _count_the_vigils() -> void:
	for i in Rose.COUNT:
		var since := _t - COUNT_FROM - COUNT_EACH * float(i)
		var on := 0.0
		if i < _held:
			on = smoothstep(0.0, 0.10, since) * (1.0 + 0.75 * exp(-maxf(since, 0.0) * 4.5))
		rose.lit[i] = on
		_shown[i] = on
	rose.current = _held if _held < Rose.COUNT else -1
	var last := smoothstep(0.0, 0.9, _t - COUNT_FROM - COUNT_EACH * float(_held))
	rose.fill = _through * last
	if _held < Rose.COUNT:
		_shown[_held] = _through * last * 0.75


# A candle does not pulse, it gutters: mostly steady, with quick shallow dips.
func _flicker(i: int) -> float:
	var p := float(i) * 2.4
	return 0.93 + 0.05 * sin(_t * 9.0 + p) + 0.04 * sin(_t * 23.0 + p * 3.1) \
		- 0.10 * maxf(0.0, sin(_t * 1.3 + p * 5.0) - 0.86) * 7.0


func _shine(k: float) -> void:
	_light.ambient = Color(0.34, 0.36, 0.52)
	_light.begin(Transform2D.IDENTITY, size, Rect2(Vector2.ZERO, size))
	for i in CANDLES.size():
		var c: Array = CANDLES[i]
		var up: float = c[2]
		var at := on_floor(float(c[0]) * float(c[1]), up) - Vector2(0.0, 34.0 * up)
		_light.lamp(at, 250.0 * up, Dungeon.GOLD, 1.15 * _flicker(i) * k)
	var glow := rose.shine()
	if glow.a > 0.0:
		_light.lamp(ROSE_AT, ROSE_R * 2.1, glow, 0.7)
	_light.commit()


# They open somewhere in the dark, hold on you, and close. Never the same place
# twice: an eye that always comes back to one spot is a decoration, and one that
# moves is something walking.
func _tick_eyes(delta: float) -> void:
	for e in _eyes:
		if e["hold"] > 0.0:
			e["hold"] = float(e["hold"]) - delta
			e["open"] = minf(float(e["open"]) + delta * 5.0, 1.0)
			continue
		if e["open"] > 0.0:
			e["open"] = maxf(float(e["open"]) - delta * 2.4, 0.0)
			continue
		e["wait"] = float(e["wait"]) - delta
		if e["wait"] <= 0.0:
			var left := randf() < 0.6
			e["at"] = Vector2(randf_range(60.0, 700.0), randf_range(800.0, 960.0)) if left \
				else Vector2(randf_range(1735.0, 1870.0), randf_range(610.0, 930.0))
			e["gap"] = randf_range(9.0, 15.0)
			e["far"] = randf_range(0.6, 1.0)
			e["hold"] = randf_range(0.9, 2.8)
			e["wait"] = randf_range(4.0, 17.0)


func _tick_sparks(delta: float) -> void:
	if delta > 0.0 and randf() < delta * 7.0:
		var i := randi() % CANDLES.size()
		var c: Array = CANDLES[i]
		_sparks.append({"at": on_floor(float(c[0]) * float(c[1]), c[2]) + Vector2(randf_range(-40.0, 40.0), -66.0),
			"vel": Vector2(randf_range(-10.0, 10.0), randf_range(-58.0, -26.0)), "life": randf_range(1.2, 2.8), "age": 0.0})
	for s in _sparks:
		s["age"] = float(s["age"]) + delta
		s["at"] += (s["vel"] + Vector2(sin(float(s["age"]) * 3.0 + s["vel"].x) * 14.0, 0.0)) * delta
	_sparks = _sparks.filter(func(s): return s["age"] < s["life"])


# --- drawing ----------------------------------------------------------------

func _draw_stone() -> void:
	_stone.draw_texture_rect(Rose.white(), Rect2(Vector2.ZERO, size), false)


func _draw_air() -> void:
	_air.draw_texture_rect(Rose.white(), Rect2(Vector2.ZERO, size), false)


func _draw_wax() -> void:
	var tex := SpriteAnim.texture_for("res://assets/look/candles.png")
	for c in CANDLES:
		var up: float = c[2]
		var k := _grain(up)
		var cell := Dungeon.CANDLE_CELL
		_wax.draw_texture_rect_region(tex,
			Rect2(on_floor(float(c[0]) * float(c[1]), up) - Vector2(cell.x * 0.5, cell.y - 7.0) * k, cell * k),
			Rect2(Vector2(float(c[3]) * cell.x, 0.0), cell))


# Things further up the nave are smaller, by whole pixels.
static func _grain(up: float) -> float:
	return 3.0 if up < 1.2 else 4.0


func _draw_fire() -> void:
	var tex := SpriteAnim.texture_for("res://assets/look/flame.png")
	var cell := Dungeon.FLAME_CELL
	for n in CANDLES.size():
		var c: Array = CANDLES[n]
		var up: float = c[2]
		var k := _grain(up)
		var tips: Array = Dungeon.CANDLE_TIPS[c[3]]
		var foot := on_floor(float(c[0]) * float(c[1]), up)
		for i in tips.size():
			var f := (int(_t * Dungeon.FLAME_HZ) + n * 7 + i * 3) % Dungeon.FLAME_FRAMES
			_fire.draw_texture_rect_region(tex,
				Rect2(foot + (tips[i] - Vector2(cell.x * 0.5, cell.y - 2.0)) * k, cell * k),
				Rect2(Vector2(float(f) * cell.x, 0.0), cell))


# All the light is behind them, so their shadow comes down the floor at you,
# widening as it comes: one row of the sprite at a time, feet first.
func _draw_shadow() -> void:
	if _who == null or _who.texture == null:
		return
	var src := _who.frame_rect()
	var at := on_floor(0.0, FIGURE)
	var k := _who.scale
	var rows := int(_who.pivot.y)
	for up in rows:
		var spread := k * (1.0 + 0.011 * float(up))
		_shadow.draw_texture_rect_region(_who.texture,
			Rect2(at.x - _who.pivot.x * spread, at.y + float(up) * k * 0.86, src.size.x * spread, k * 0.86 + 0.5),
			Rect2(src.position.x, src.position.y + float(rows - 1 - up), src.size.x, 1.0),
			Color(0.0, 0.0, 0.01, 0.66 * (1.0 - 0.80 * float(up) / float(rows))))


func _draw_figure() -> void:
	if _who == null:
		return
	var at := on_floor(0.0, FIGURE)
	_who.draw_on(_figure, at, false, Color.WHITE)


func _draw_bits() -> void:
	var ci: Node2D = get_node("Bits")
	var glow := rose.shine()
	var cool := Color(glow, 1.0).lerp(Color(0.75, 0.82, 1.0), 0.45) if glow.a > 0.0 else Color(0.6, 0.7, 1.0)
	for d in _dust:
		var p: float = d["phase"]
		var at: Vector2 = d["at"] + Vector2(sin(_t * 0.11 * d["rate"] + p) * 90.0, cos(_t * 0.09 * d["rate"] + p * 2.0) * 60.0)
		var a := 0.42 * pow(0.5 + 0.5 * sin(_t * float(d["rate"]) + p * 3.0), 2.0)
		ci.draw_rect(Rect2((at * 0.5).floor() * 2.0, Vector2.ONE * float(d["size"])), Color(cool, a))
	for s in _sparks:
		var k: float = 1.0 - s["age"] / s["life"]
		ci.draw_rect(Rect2((s["at"] * 0.5).floor() * 2.0, Vector2(2.0, 2.0) if k < 0.6 else Vector2(4.0, 4.0)),
			Color(1.0, 0.42 + 0.46 * k, 0.10 + 0.34 * k, minf(1.0, k * 1.6)))
	for e in _eyes:
		var o: float = e["open"]
		if o <= 0.02:
			continue
		var tall := maxf(2.0, roundf(6.0 * o * 0.5) * 2.0)
		for side in [-1.0, 1.0]:
			var at: Vector2 = ((e["at"] + Vector2(side * float(e["gap"]), 0.0)) * 0.5).floor() * 2.0
			ci.draw_rect(Rect2(at + Vector2(-8.0, -tall), Vector2(20.0, tall * 2.0)), Color(0.9, 0.08, 0.14, 0.10 * o * e["far"]))
			ci.draw_rect(Rect2(at + Vector2(-2.0, -tall * 0.5), Vector2(8.0, tall)), Color(0.93, 0.10, 0.17, 0.85 * o * e["far"]))
			ci.draw_rect(Rect2(at + Vector2(0.0, -tall * 0.25), Vector2(4.0, tall * 0.5)), Color(1.0, 0.62, 0.50, 0.95 * o * e["far"]))
