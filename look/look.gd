class_name Look
extends Node2D

# How the game looks, in one place. docs/STYLE.md says why; this is the how.
#
# main.gd runs the game and knows nothing about light. It owns one of these and
# tells it when something happens. Everything here only ever READS the run --
# no number that decides a fight is written from this folder.
#
# WHAT IS DRAWN OVER WHAT, back to front:
#
#   world   (-20)   the chapel, marks on its floor, everything alive, the air
#   veil    (-8)    the dark at the edges, and the red of being hit
#   hud     (-6)    what you need to know while you are fighting
#   curtain (-4)    every other screen's dark, and the window in it
#   main    (0)     words, and cards

const WORLD_Z := -20
const VEIL_Z := -8
const HUD_Z := -6
const CURTAIN_Z := -4

# How long the light takes to cross the floor when a vigil is held. main.gd
# starts the tally this far behind, so nothing is written over it.
const DAWN_TIME := 0.95

# Creatures whose art has pure white in it that is LIGHT, not paint: a sword
# stroke, a spell. White belongs to nobody, so each is told whose it is.
# Anything not here keeps its whites -- the Skeleton Knight's are bones.
const WHITE_IS := {
	"vessel": Color(0.80, 0.95, 1.00),
	"mage": Color(1.00, 0.22, 0.32),
	"nightborne": Color(0.83, 0.52, 1.00),
}

var light: LightField
var vfx: Vfx
var main: Node2D

var stone_mat: ShaderMaterial
var creature_mat: ShaderMaterial
var hud: Hud
var curtain: Curtain
var _windows: Array[Lancet] = []
var _special_mats := {}
var _veil: Node2D
var _veil_mat: ShaderMaterial

# What kind of night it is on top of the hour: see Nights.MOODS. `_mood_k` is
# how far into it the room has got, so it arrives like weather.
var _mood := ""
var _mood_next := ""
var _mood_k := 0.0

var _hurt := 0.0             # the last blow, dying away
var _dark := 0.0             # 1 once you are dead and your light has gone out
var _is_dead := false
var _bodies := {}              # sprite and row -> where the body is in the frame
var _met_boss := true
var _beat := 0.0

static var _here: Look = null


# Every creature asks for its material here, so there is exactly one place that
# knows what a creature is made of. Outside a run -- the balance sim builds
# enemies with no room to stand in -- there is nothing to give, and that is fine.
static func dress(ci: CanvasItem, id := "") -> void:
	if _here == null:
		return
	var m: ShaderMaterial = _here._special_mats.get(id, _here.creature_mat)
	if ci is Player:
		# The same stuff as anybody else, with a light of its own to carry.
		m = m.duplicate()
		_here._special_mats["you"] = m
	ci.material = m


func setup(owner_main: Node2D) -> void:
	main = owner_main
	_here = self
	light = LightField.new()
	add_child(light)
	var tex := light.get_texture()

	stone_mat = _mat("res://look/chapel.gdshader")
	stone_mat.set_shader_parameter("light", tex)
	stone_mat.set_shader_parameter("surface", load("res://assets/look/chapel_n.png"))
	creature_mat = _creature(tex)
	for id in WHITE_IS:
		var m := _creature(tex)
		var c: Color = WHITE_IS[id]
		m.set_shader_parameter("white_glow", 1.0)
		m.set_shader_parameter("white_is", Vector3(c.r, c.g, c.b))
		_special_mats[id] = m
	var ghost := _creature(tex)
	ghost.set_shader_parameter("burn_edge", Color(1.0, 0.80, 0.36))
	_special_mats["ghost"] = ghost

	vfx = Vfx.new()
	main.world.add_child(vfx)
	vfx.setup(main, tex, ghost)

	_veil = Node2D.new()
	_veil.z_index = VEIL_Z
	_veil_mat = _mat("res://look/veil.gdshader")
	_veil_mat.set_shader_parameter("light", tex)
	_veil.material = _veil_mat
	_veil.draw.connect(func() -> void:
		_veil.draw_texture_rect(Rose.white(), Rect2(Vector2.ZERO, main.screen), false))
	add_child(_veil)

	hud = Hud.new()
	hud.z_index = HUD_Z
	add_child(hud)
	hud.setup(main)
	curtain = Curtain.new()
	curtain.z_index = CURTAIN_Z
	add_child(curtain)
	curtain.setup(main)
	for c in Characters.ALL:
		var w := Lancet.new(String(c["id"]))
		w.z_index = CURTAIN_Z + 1
		add_child(w)
		_windows.append(w)

	main.world.z_index = WORLD_Z
	main.dungeon.dress(stone_mat, creature_mat, tex)
	set_vigil(main.wave)


func _mat(path: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(path)
	return m


func _creature(tex: Texture2D) -> ShaderMaterial:
	var m := _mat("res://look/creature.gdshader")
	m.set_shader_parameter("light", tex)
	return m


func _exit_tree() -> void:
	if _here == self:
		_here = null


# ---------------------------------------------------------------------------
# WHAT main.gd SAYS HAPPENED
# ---------------------------------------------------------------------------

# A vigil is about to begin. Whatever kind of vigil it is has been decided.
func set_vigil(_vigil: int) -> void:
	_mood_next = ""
	match main.vigil_kind:
		main.VigilKind.HORDE: _mood_next = "horde"
		main.VigilKind.ELITE: _mood_next = "alone"
	main.dungeon.kindle(main.arena.size * 0.5, 700.0)


# Something with a name has come in. Every candle in the room goes out, nearest
# to it first, and then they come back up as if they would rather not.
func boss_called(e: Enemy) -> void:
	_mood_next = "blood"
	_met_boss = false
	main.dungeon.snuff(e.position, 1100.0)
	vfx.boss_arrive(e.position)


func boss_down(at: Vector2) -> void:
	_mood_next = ""
	main.dungeon.kindle(at, 520.0)


# `share` is how much of everything you had it took.
func hurt(share: float) -> void:
	_hurt = clampf(maxf(_hurt, 0.42 + share * 1.9), 0.0, 0.92)
	vfx.player_hurt(main.player.position)


# The vigil is held, or you have refused to die. Light, from you, outward.
func dawn() -> void:
	vfx.dawn_wave(main.player.position, main.enemies)
	main.dungeon.kindle(main.player.position, 900.0)
	_mood_next = ""


func fell() -> void:
	_is_dead = true
	vfx.player_fall(main.player.position)
	main.dungeon.snuff(main.player.position, 420.0)


# ---------------------------------------------------------------------------
# EVERY FRAME
# ---------------------------------------------------------------------------

func _process(delta: float) -> void:
	var player: Player = main.player
	if player == null:
		return
	var pixels: float = get_viewport().get_visible_rect().size.x / main.screen.x
	_hurt = maxf(0.0, _hurt - delta * 1.9)
	_dark = move_toward(_dark, 1.0 if _is_dead else 0.0, delta * 0.75)

	vfx.tick(delta)
	light.begin(main.world.transform, main.screen, main.view_rect())
	vfx.aim_at_world(main.world.transform, pixels)
	_tell_the_time(delta)

	for b in main.bullets:
		vfx.trail(b, light)
	for b in main.foe_bullets:
		vfx.trail(b, light)
	_watch_enemies(delta)
	_light_treasure()
	vfx.shine(light)
	main.dungeon.shine(light)
	if player.visible:
		_carry_a_light(player)
	light.commit()
	vfx.keep_clear_of(_body_of(player))
	_draw_the_veil(player, delta, pixels)
	for i in _windows.size():
		_windows[i].visible = main.state == main.State.CHARACTER
		if _windows[i].visible:
			_windows[i].box = main._card_rect(i)
			_windows[i].chosen = main._hover == i


# The hour does not wait for the end of a vigil: it goes by while you fight.
func _tell_the_time(delta: float) -> void:
	var through := 1.0 - clampf(main.wave_time_left / main.vigil_length(main.wave), 0.0, 1.0)
	var h := Nights.hour(float(main.wave) + through * 0.9)
	if _mood != _mood_next:
		_mood_k = move_toward(_mood_k, 0.0, delta * 1.4)
		if _mood_k <= 0.0:
			_mood = _mood_next
	elif _mood != "":
		_mood_k = move_toward(_mood_k, 1.0, delta * 0.8)
	if _mood != "":
		h = Nights.under(h, _mood, smoothstep(0.0, 1.0, _mood_k))

	main.dungeon.set_hour(h)
	var m: Color = h["moon"]
	var dim: float = h["dim"] * (1.0 - 0.80 * _dark)
	light.ambient = Color(m.r * dim, m.g * dim, m.b * dim)
	var rim := Vector3(m.r, m.g, m.b) * 0.9 * (1.0 - 0.6 * _dark)
	creature_mat.set_shader_parameter("moon", rim)
	for id in _special_mats:
		_special_mats[id].set_shader_parameter("moon", rim)
	var haze: Color = h["haze"]
	_veil_mat.set_shader_parameter("haze", Vector3(haze.r, haze.g, haze.b))
	_veil_mat.set_shader_parameter("fog", h["fog"])

	var rose: Rose = main.dungeon.rose
	rose.show_vigil(main.wave, through)
	var target: Vector2 = main.player.position
	if main.boss != null and is_instance_valid(main.boss):
		target = target.lerp(main.boss.position, 0.5)
	rose.look = (target - rose.position) / 160.0
	if _is_dead:
		# The one in the floor goes out along with the one in the window.
		rose.current = -1
		for i in Rose.COUNT:
			rose.lit[i] = minf(rose.lit[i], curtain.rose.lit[i])


func _watch_enemies(delta: float) -> void:
	for e: Enemy in main.enemies:
		if e.windup <= 0.0 or e.is_dying:
			continue
		if e.has_swing():
			vfx.swing_warning(e.position, e.swing_reach(),
				1.0 - e.windup / maxf(float(e.melee_attack.get("windup", 0.5)), 0.05))
		else:
			vfx.foe_gather(e, 1.0 - e.windup / maxf(float(e.ranged.get("windup", 0.45)), 0.05), delta, light)
	if not _met_boss and main.boss != null and main.view_rect().grow(-30.0).has_point(main.boss.position):
		_met_boss = true
		vfx.boss_stands(main.boss.position)
		main.dungeon.kindle(main.boss.position, 260.0, 0.42)


# Everything worth walking to is a small light on the floor, which is what
# makes it worth walking to from across a dark room.
func _light_treasure() -> void:
	for o: Orb in main.orbs:
		light.lamp(o.position, 20.0 + o.radius() * 3.0, Vfx.LAMP[Vfx.Ramp.SOUL], 0.42)
	for c: Coin in main.coins:
		light.lamp(c.position, 28.0, Vfx.LAMP[Vfx.Ramp.GOLD], 0.36)
	for c: Chest in main.chests:
		if c.cursed:
			light.lamp(c.position, 150.0, Vfx.LAMP[Vfx.Ramp.RUBY], 0.85 + 0.15 * sin(_beat * 2.1))
		else:
			light.lamp(c.position + Vector2(0.0, 6.0), 132.0, Vfx.LAMP[Vfx.Ramp.GOLD], 1.05 + 0.10 * sin(_beat * 2.3))
		light.blob(c.position + Vector2(0.0, 12.0), Vector2(18.0, 6.0), 0.6)


# The light you carry is how alive you are.
func _carry_a_light(player: Player) -> void:
	var hp := clampf(float(player.hp) / float(maxi(player.max_hp, 1)), 0.0, 1.0)
	var alive := 1.0 - smoothstep(0.0, 0.55, _dark)
	light.lamp(player.position + Vector2(0.0, -14.0), lerpf(150.0, 235.0, hp),
		Color(1.0, 0.76, 0.47), lerpf(0.80, 1.30, hp) * alive)
	var edge := Color(1.0, 0.74, 0.36) * (lerpf(0.45, 0.85, hp) * alive)
	(_special_mats["you"] as ShaderMaterial).set_shader_parameter("halo", Vector3(edge.r, edge.g, edge.b))
	for e: Enemy in main.enemies:
		var d: float = e.position.distance_to(player.position)
		if d < 170.0:
			light.cast(e._anim, e.position, e._face_left, player.position,
				0.62 * smoothstep(170.0, 90.0, d) * alive * e._wholeness())
		light.blob(e.position + Vector2(0.0, -1.0), Vector2(e.radius * 1.05, e.radius * 0.42),
			0.55 * e._wholeness())
	light.blob(player.position + Vector2(0.0, -1.0), Vector2(15.0, 5.5), 0.55)


# The part of the screen you take up, as a middle and a half-size. Measured off
# the art, once for each way it can be standing, because the Vessel is a post
# and the Poacher is a bush.
func _body_of(player: Player) -> Vector4:
	var a: SpriteAnim = player._anim
	if a == null or a.texture == null or not player.visible:
		return Vector4(player.position.x, player.position.y, 15.0, 15.0) if player.visible else Vector4.ZERO
	var key := "%s %d" % [a.texture.resource_path, a.row]
	if not _bodies.has(key):
		var fs := a.frame_size
		var used := a.texture.get_image().get_region(Rect2i(0, a.row * fs.y, fs.x, fs.y)).get_used_rect()
		_bodies[key] = Rect2((Vector2(used.position) - a.pivot) * a.scale, Vector2(used.size) * a.scale)
	var r: Rect2 = _bodies[key]
	var mid := r.get_center()
	if player._face_left:
		mid.x = -mid.x
	mid += player.position
	return Vector4(mid.x, mid.y, clampf(r.size.x * 0.5, 9.0, 17.0), clampf(r.size.y * 0.5, 14.0, 30.0))


func _draw_the_veil(player: Player, delta: float, pixels: float) -> void:
	# A heart, once there is not much left of you to hear it over.
	var hp := clampf(float(player.hp) / float(maxi(player.max_hp, 1)), 0.0, 1.0)
	var low := smoothstep(0.38, 0.12, hp) if player.visible and not _is_dead else 0.0
	_beat += delta * (1.0 + 0.9 * low)
	var thump := pow(maxf(0.0, sin(_beat * 5.2)), 6.0) + 0.6 * pow(maxf(0.0, sin(_beat * 5.2 - 0.9)), 6.0)
	_veil_mat.set_shader_parameter("hurt", maxf(_hurt * _hurt, low * (0.30 + 0.30 * thump)))
	_veil_mat.set_shader_parameter("dark", _dark)
	_veil_mat.set_shader_parameter("origin", main.world.transform.origin * pixels)
	_veil_mat.set_shader_parameter("zoom", main.world.transform.x.length() * pixels)
