class_name Vfx
extends Node2D

# Every effect in the game.
#
# Two halves. The bottom half is a very small paint box: a stroke (Bit) has a
# brush, a ramp and somewhere to go, a ring is a circle on the floor, a flash is
# a light that dies away. The top half is what gets made out of them, and each
# function up there is named for the thing in the game that causes it.
#
# THE RULES EVERY EFFECT KEEPS (docs/STYLE.md has the reasons):
#
#   Whose is it?   Yours have a light heart, theirs have a dark one. The ramp
#                  decides that, so picking a ramp IS picking a side.
#   How big a deal is it?   Look in LOUD. The light an event throws on the room
#                  comes from there and nowhere else, so nothing small can be
#                  blinding and nothing enormous can be missed.
#   Where does it hurt?     Anything with an area draws a ring() at exactly the
#                  radius main.gd uses to decide who was hit.
#   And then it leaves.     Everything is mostly over in its first third. What
#                  is left is dimmer, slower and smaller than what came before.
#
# Nothing in here changes the run. It is told what happened and paints it.

enum Brush {GLOW, PUFF_A, PUFF_B, WISP, FLAME_A, FLAME_B, FLAME_C, EMBER,
	NEEDLE, STAR, BURST, SHARD_A, SHARD_B, SHARD_C, PANE, CHIP,
	CRESCENT, CRESCENT_THIN, CURL, COMET_A, COMET_B, COMET_C, CLAW, FANG,
	SCORCH, SPLAT_A, SPLAT_B, CRACK, RAYS, PILLAR, TENDRIL, SKULL,
	LEAF, THORN, BONE, DROP, MOTE, DASH, MOON, FEATHER,
	RUBBLE = 48}               # the one that is two cells by two
enum Ramp {EMBER, MOONSTONE, WAIL, BONE, SOUL, GOLD, RUBY, AMETHYST,
	SMOKE, LEAD, STONE, GRAVE, BLOOD, MOSS, DAWN, PLAIN}

const FLAMES := [Brush.FLAME_A, Brush.FLAME_B, Brush.FLAME_C]
const SHARDS := [Brush.SHARD_A, Brush.SHARD_B, Brush.SHARD_C]
const PUFFS := [Brush.PUFF_A, Brush.PUFF_B]
const COMETS := [Brush.COMET_A, Brush.COMET_B, Brush.COMET_C]

const CELL := 64.0
const ACROSS := 8

# The light each ramp throws on the room.
const LAMP := {
	Ramp.EMBER: Color(1.00, 0.55, 0.20), Ramp.MOONSTONE: Color(0.50, 0.80, 1.00),
	Ramp.WAIL: Color(0.36, 0.95, 0.74), Ramp.BONE: Color(0.95, 0.88, 0.76),
	Ramp.SOUL: Color(0.55, 1.00, 0.34), Ramp.GOLD: Color(1.00, 0.74, 0.28),
	Ramp.RUBY: Color(1.00, 0.16, 0.24), Ramp.AMETHYST: Color(0.66, 0.26, 1.00),
	Ramp.GRAVE: Color(0.62, 0.52, 0.90), Ramp.DAWN: Color(1.00, 0.72, 0.42),
}

# HOW BIG A DEAL IS IT. The one place an effect's weight is decided, quietest
# first. Something that happens eight times a second is a whisper however much
# damage it does, or a late vigil is a strobe.
#
#   reach   how far its light carries, in world units
#   bright  how hard it hits the floor; 1.0 is a good candle
#   life    seconds until the room is dark again
enum Tier {WHISPER, TAP, HIT, HEAVY, GREAT}
const LOUD := {
	Tier.WHISPER: {"reach": 44.0, "bright": 0.45, "life": 0.17},    # a mote, a coin
	Tier.TAP: {"reach": 86.0, "bright": 0.75, "life": 0.20},        # a basic attack
	Tier.HIT: {"reach": 136.0, "bright": 1.20, "life": 0.28},       # a spell; being hit
	Tier.HEAVY: {"reach": 240.0, "bright": 1.60, "life": 0.42},     # a finisher, a boss's blow
	Tier.GREAT: {"reach": 480.0, "bright": 2.20, "life": 0.90},     # it changes the run
}

# How the things you throw look on the way there. A bolt asks for one of these
# by name with "fx" in characters.gd; one that does not is drawn as it always
# was, so a new weapon works before anybody has designed it an effect.
#
#   bare   the effect IS the projectile, so its sprite is not drawn on top
const SHOTS := {
	"cinder": {"ramp": Ramp.EMBER, "bare": true, "tier": Tier.HIT},
	"skull": {"ramp": Ramp.GRAVE, "bare": true, "tier": Tier.HIT},
	"sever": {"ramp": Ramp.MOONSTONE, "bare": false, "tier": Tier.HIT},
	"arrow": {"ramp": Ramp.WAIL, "bare": false, "tier": Tier.TAP},
	"spite": {"ramp": Ramp.EMBER, "bare": false, "tier": Tier.HIT},
	"hex": {"ramp": Ramp.RUBY, "bare": true, "tier": Tier.TAP},
}

# The mark each attack goes by when it is not in the air: brush, material, tilt.
const SIGNS := {
	"cinder": [Brush.FLAME_A, Ramp.EMBER, 0.0],
	"skull": [Brush.SKULL, Ramp.GRAVE, 0.0],
	"cut": [Brush.CRESCENT_THIN, Ramp.MOONSTONE, -0.55],
	"moonfall": [Brush.MOON, Ramp.MOONSTONE, -0.45],
	"sever": [Brush.DASH, Ramp.MOONSTONE, -0.78],
	"arrow": [Brush.THORN, Ramp.WAIL, -0.78],
	"spite": [Brush.COMET_A, Ramp.EMBER, -0.78],
}

# What each creature is made of when it comes apart.
const FLESH := {
	"bat": Ramp.AMETHYST, "nightborne": Ramp.AMETHYST,
	"skeleton_knight": Ramp.BONE, "dreadknight": Ramp.BLOOD,
}

# Most strokes alive at once. Past this the oldest gives way, which in a crowd
# is always something that had already said what it had to say.
const CAP := 460


class Bit:
	var at := Vector2.ZERO
	var vel := Vector2.ZERO
	var t := 0.0
	var life := 1.0
	var drag := 0.0
	var fall := 0.0            # down is positive; smoke and sparks go the other way
	var rot := 0.0
	var spin := 0.0
	var big := 8.0             # half its width to begin with...
	var big_end := 8.0         # ...and by the end
	var long := 1.0            # stretched along its own x
	var follow := false        # always points where it is going
	var flip := 1.0
	var brush := 0
	var ramp := 0
	var hot := 1.0
	var hot_end := 0.55
	var stay := 0.35           # how much of its life it is whole for
	var wipe := 0.0            # how much of its life it takes to arrive
	var thick := 1.0
	var adds := false


class Ring:
	var at := Vector2.ZERO
	var t := 0.0
	var life := 0.4
	var from := 4.0
	var to := 30.0
	var width := 4.0           # world units
	var ramp := 0
	var kind := 0.0            # see ring.gdshader
	var thick := 1.0
	var turn := 0.0
	var rush := 0.45           # how much of its life it takes to reach full size


class Flash:
	var at := Vector2.ZERO
	var t := 0.0
	var life := 0.2
	var reach := 100.0
	var bright := 1.0
	var col := Color.WHITE


# A body the game has finished with and the eye has not. It stands where it was
# until the light reaches it, and then it burns away.
class Ghost:
	var anim: SpriteAnim
	var at := Vector2.ZERO
	var flip := false
	var t := 0.0
	var life := 0.42


var main: Node2D
var _ghosts: Array[Ghost] = []
var _ghost_layer: Node2D
var _low: Array[Bit] = []      # on the floor, under everybody's feet
var _high: Array[Bit] = []     # in the air, over everybody's heads
var _rings: Array[Ring] = []
var _flashes: Array[Flash] = []

var _floor_layer: Node2D
var _ring_layer: Node2D
var _air_layer: Node2D
var _sheet: Texture2D
var _paint: ShaderMaterial
var _paint_high: ShaderMaterial  # the same, but it keeps off whoever is playing
var _ink: ShaderMaterial
var _t := 0.0
var _healed := 0.0             # when the next claw mark may land on you


func setup(owner_main: Node2D, light_tex: Texture2D, ghost_mat: Material) -> void:
	main = owner_main
	_sheet = load("res://assets/look/fx.png")
	var ramps: Texture2D = load("res://assets/look/ramps.png")
	_paint = ShaderMaterial.new()
	_paint.shader = preload("res://look/paint.gdshader")
	_paint.set_shader_parameter("ramps", ramps)
	_paint.set_shader_parameter("light", light_tex)
	_paint_high = _paint.duplicate()
	_paint_high.set_shader_parameter("spare", 0.14)
	_ink = ShaderMaterial.new()
	_ink.shader = preload("res://look/ring.gdshader")
	_ink.set_shader_parameter("ramps", ramps)

	_ring_layer = _layer(-42, _ink, _draw_rings)
	_floor_layer = _layer(-40, _paint, _draw_low)
	_air_layer = _layer(8, _paint_high, _draw_high)
	_ghost_layer = _layer(-1, ghost_mat, _draw_ghosts)
	_ghost_layer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func _layer(z: int, mat: Material, drawer: Callable) -> Node2D:
	var n := Node2D.new()
	n.z_index = z
	n.material = mat
	n.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_child(n)
	n.draw.connect(drawer)
	return n


static func sign_of(bolt: Dictionary) -> Array:
	return SIGNS.get(String(bolt.get("fx", "")), [Brush.STAR, Ramp.PLAIN, 0.0])


# The same brushes for somebody who is not in the world -- the HUD. Nothing is
# lighting them there, so the light they see is a plain even grey.
static func brush_material() -> ShaderMaterial:
	var even := Image.create(4, 4, false, Image.FORMAT_RGB8)
	even.fill(Color(0.46, 0.46, 0.46))
	var m := ShaderMaterial.new()
	m.shader = preload("res://look/paint.gdshader")
	m.set_shader_parameter("ramps", load("res://assets/look/ramps.png"))
	m.set_shader_parameter("light", ImageTexture.create_from_image(even))
	return m


func clear() -> void:
	_low.clear()
	_high.clear()
	_rings.clear()
	_flashes.clear()
	_ghosts.clear()


# How much is being painted right now, for the tools that ask.
func busy() -> int:
	return _low.size() + _high.size() + _rings.size()


# ---------------------------------------------------------------------------
# WHAT HAPPENED
# ---------------------------------------------------------------------------

# --- the Necromancer --------------------------------------------------------

# A flame landing. The ring is the splash, drawn at the splash's own radius:
# everything inside it was burned, nothing outside it was.
func cinder_land(at: Vector2, radius: float, crit := false) -> void:
	var r := maxf(radius, 14.0)
	flash(at, Tier.HEAVY if crit else Tier.HIT, Ramp.EMBER, r / 28.0)
	glow(at, r * 1.25, Ramp.EMBER, 0.12, 0.95)
	var star := bit(Brush.BURST, Ramp.EMBER, at, 0.17, r * 0.95, r * 1.30)
	star.rot = randf() * TAU
	star.stay = 0.25
	if radius > 0.0:
		var edge := ring(at, r * 0.45, r, Ramp.EMBER, 0.36, r * 0.30)
		edge.rush = 0.30
	# tongues of it standing up off the floor, all the way round
	var n := 7
	for i in n:
		var d := Vector2.RIGHT.rotated(TAU * (float(i) + randf() * 0.6) / float(n))
		var f := bit(FLAMES.pick_random(), Ramp.EMBER, at + d * r * randf_range(0.25, 0.72),
			randf_range(0.24, 0.42), r * randf_range(0.34, 0.50), r * 0.16)
		f.vel = d * 22.0 + Vector2(0.0, -34.0)
		f.drag = 3.0
		f.flip = 1.0 if randf() < 0.5 else -1.0
		f.hot_end = 0.35
	sparks(at, Vector2.ZERO, Ramp.EMBER, 8, 120.0, 0.50)
	smoke(at, 3, r * 0.42, 0.62)
	mark(Brush.SCORCH, Ramp.LEAD, at, r * 0.95, 3.2, 0.62)


func skull_land(at: Vector2, dir: Vector2, crit := false) -> void:
	flash(at, Tier.HEAVY if crit else Tier.HIT, Ramp.GRAVE)
	# Its own face, let out all at once.
	var face := bit(Brush.SKULL, Ramp.GRAVE, at + Vector2(0.0, -6.0), 0.40, 11.0, 25.0 if crit else 21.0)
	face.vel = Vector2(0.0, -26.0)
	face.hot = 1.15
	face.stay = 0.22
	var hit := bit(Brush.STAR, Ramp.BONE, at, 0.14, 17.0, 7.0)
	hit.rot = 0.4
	hit.hot = 1.2
	for i in 5:
		var b := bit(Brush.BONE if i < 3 else Brush.CHIP, Ramp.BONE, at, randf_range(0.34, 0.55), 4.2, 2.6)
		b.vel = (dir * 0.6 + Vector2.RIGHT.rotated(randf() * TAU)) * randf_range(60.0, 150.0)
		b.vel.y -= 40.0
		b.fall = 380.0
		b.drag = 1.6
		b.spin = randf_range(-14.0, 14.0)
	smoke(at, 4, 9.0, 0.55, Ramp.GRAVE)


# --- the Vessel -------------------------------------------------------------

# A cut. The crescent fills the damage box exactly: its bright edge stops where
# the blade stops, and it is as tall as the swing is.
func cut(at: Vector2, left: bool, reach: float, half_h: float, heavy: bool) -> void:
	var s := -1.0 if left else 1.0
	var mid := at + Vector2(s * reach * 0.5, 0.0)
	var c := bit(Brush.CRESCENT if heavy else Brush.CRESCENT_THIN, Ramp.MOONSTONE, mid,
		0.34 if heavy else 0.20, half_h * 1.04, half_h * 1.04)
	c.long = reach * 0.5 / half_h * 1.03
	c.flip = s
	c.wipe = 0.24
	c.stay = 0.42
	c.hot_end = 0.70
	flash(mid, Tier.HEAVY if heavy else Tier.TAP, Ramp.MOONSTONE, reach / (125.0 if heavy else 78.0))
	if not heavy:
		return
	# The heavy one is the moon coming down, so there is a moon, and it breaks.
	var echo := bit(Brush.CRESCENT, Ramp.MOONSTONE, mid - Vector2(s * reach * 0.12, 0.0),
		0.46, half_h * 0.86, half_h * 0.80)
	echo.long = c.long
	echo.flip = s
	echo.wipe = 0.40
	echo.hot = 0.62
	echo.hot_end = 0.30
	echo.thick = 0.80
	for i in 10:
		var a := randf_range(-1.1, 1.1)
		var p := at + Vector2(s * cos(a) * reach * 0.92, sin(a) * half_h * 0.95)
		var g := bit(SHARDS.pick_random(), Ramp.MOONSTONE, p, randf_range(0.36, 0.62),
			randf_range(3.0, 6.0), 1.5)
		g.vel = Vector2(s * cos(a), sin(a)) * randf_range(50.0, 150.0)
		g.drag = 3.4
		g.rot = randf() * TAU
		g.spin = randf_range(-9.0, 9.0)
	mark(Brush.CRACK, Ramp.LEAD, at + Vector2(s * reach * 0.72, 0.0), half_h * 0.8, 2.4, 0.75)


# --- the Poacher ------------------------------------------------------------

func arrow_land(at: Vector2, dir: Vector2, spite: bool, crit := false) -> void:
	var ramp := Ramp.EMBER if spite else Ramp.WAIL
	flash(at, Tier.HIT if spite or crit else Tier.TAP, ramp)
	var hit := bit(Brush.STAR, ramp, at, 0.15, 17.0 if spite or crit else 12.0, 5.0)
	hit.rot = dir.angle() + 0.78
	for i in (6 if spite else 3):
		var l := bit([Brush.LEAF, Brush.THORN, Brush.FEATHER].pick_random(),
			Ramp.MOSS if i % 2 == 0 else Ramp.WAIL, at, randf_range(0.40, 0.75), 4.0, 2.6)
		l.vel = (Vector2.RIGHT.rotated(randf() * TAU) - dir * 0.7) * randf_range(40.0, 110.0)
		l.fall = 90.0
		l.drag = 3.6
		l.rot = randf() * TAU
		l.spin = randf_range(-7.0, 7.0)
	if spite:
		sparks(at, -dir * 60.0, Ramp.EMBER, 5, 90.0, 0.4)


# --- anything of yours leaving, and landing ---------------------------------

# At the muzzle. Small, because it happens constantly and it is you doing it.
func let_fly(style: String, at: Vector2, dir: Vector2) -> void:
	match style:
		"cinder":
			flash(at, Tier.TAP, Ramp.EMBER, 1.2)
			for i in 3:
				var f := bit(FLAMES[i], Ramp.EMBER, at, 0.20, 8.0, 3.0)
				f.rot = dir.angle() + PI * 0.5 + randf_range(-0.5, 0.5)
				f.vel = dir.rotated(randf_range(-0.5, 0.5)) * 46.0
		"skull":
			flash(at, Tier.TAP, Ramp.GRAVE)
			smoke(at, 2, 6.0, 0.36, Ramp.GRAVE)
		"sever":
			flash(at, Tier.TAP, Ramp.MOONSTONE)
			var m := bit(Brush.CRESCENT_THIN, Ramp.MOONSTONE, at + dir * 8.0, 0.18, 15.0, 19.0)
			m.rot = dir.angle()
			m.wipe = 0.3
		"arrow", "spite":
			var c := bit(Brush.CURL, Ramp.WAIL, at, 0.26, 6.0, 13.0)
			c.rot = dir.angle()
			c.spin = -5.0
			c.thick = 0.85
			c.hot = 0.85
			for i in 2:
				var d := bit(Brush.DASH, Ramp.WAIL, at, 0.14, 2.0, 0.8)
				d.long = 7.0
				d.rot = dir.angle() + (0.30 if i == 0 else -0.30)
				d.vel = Vector2.RIGHT.rotated(d.rot) * 150.0


# Something of yours touched something of theirs.
func strike(at: Vector2, dir: Vector2, style: String, splash: float, crit: bool) -> void:
	match style:
		"cinder": cinder_land(at, splash, crit)
		"skull": skull_land(at, dir, crit)
		"arrow": arrow_land(at, dir, false, crit)
		"spite": arrow_land(at, dir, true, crit)
		_: slashed(at, dir, crit)


# A body opened by a blade: one line through it, along the way the blade went.
func slashed(at: Vector2, dir: Vector2, crit := false) -> void:
	var a := dir.angle() + randf_range(-0.35, 0.35)
	var n := bit(Brush.NEEDLE, Ramp.MOONSTONE, at, 0.17, 7.0 if crit else 4.6, 1.2)
	n.long = 4.4
	n.rot = a
	if crit:
		var s := bit(Brush.STAR, Ramp.MOONSTONE, at, 0.18, 20.0, 6.0)
		s.rot = a + 0.78
		flash(at, Tier.TAP, Ramp.MOONSTONE)
	splinters(at, dir, Ramp.MOONSTONE, 2, 90.0, 3.0)


# --- them -------------------------------------------------------------------

func _flesh(e: Enemy) -> int:
	return FLESH.get(String(e.kind.get("id", "")), Ramp.RUBY)


# Where a creature's middle is on screen, as opposed to where its feet are.
static func chest_of(e: Enemy) -> Vector2:
	var b: Rect2 = e._body_rect()
	var c := b.get_center()
	return e.position + Vector2(-c.x if e._face_left else c.x, c.y)


func foe_arrive(e: Enemy) -> void:
	if e.is_boss or not _near(e.position):
		return
	var t := bit(Brush.TENDRIL, Ramp.LEAD, e.position + Vector2(0.0, -e.radius * 0.6),
		0.62, e.radius * 1.5, e.radius * 1.1)
	t.wipe = 0.35
	smoke(e.position, 2, e.radius * 0.8, 0.6, Ramp.LEAD)


# Lead and glass: the dark it was made of drops, and what was lit in it goes up.
func foe_fall(e: Enemy) -> void:
	if e.is_boss:
		boss_fall(e)
		return
	var at := chest_of(e)
	if not _near(at):
		return
	var r := e.radius
	var ramp := _flesh(e)
	flash(at, Tier.TAP, ramp, 0.6 + r / 26.0)
	var pop := bit(Brush.BURST, ramp, at, 0.16, r * 0.9, r * 1.7)
	pop.rot = randf() * TAU
	pop.stay = 0.2
	splinters(at, Vector2.ZERO, Ramp.LEAD, 3 + int(r * 0.25), 130.0, 3.0 + r * 0.16)
	splinters(at, Vector2.ZERO, ramp, 2 + int(r * 0.12), 160.0, 2.4 + r * 0.12)
	smoke(at, 2 + int(r * 0.08), r * 0.85, 0.60, Ramp.LEAD)
	mark(Brush.SPLAT_A if randf() < 0.5 else Brush.SPLAT_B, Ramp.LEAD, e.position, r * 1.25, 4.0, 0.66)


# It fills its hands while it winds up. Everything flows INWARD, which is the
# one motion nothing of yours ever makes, so it reads as a threat before the
# colour has even been noticed. `soon` goes 0 to 1, and at 1 it lets go.
func foe_gather(e: Enemy, soon: float, delta: float, light: LightField) -> void:
	var at := throw_point(e)
	light.lamp(at, 50.0 + 60.0 * soon, LAMP[Ramp.RUBY], 0.25 + 0.75 * soon)
	if not _near(at) or randf() > delta * 46.0:
		return
	var d := Vector2.RIGHT.rotated(randf() * TAU)
	var p := bit(Brush.EMBER, Ramp.RUBY, at + d * randf_range(20.0, 34.0), 0.26, 3.2, 1.2)
	p.vel = -d * 96.0
	p.stay = 0.8
	p.hot = 0.5
	p.hot_end = 1.0


# Where a throw leaves from. main._foe_throw uses it too, so the thing that has
# been swelling in its hand is the thing that comes out of it.
static func throw_point(e: Enemy) -> Vector2:
	return e.position + Vector2(0.0, -8.0)


func foe_throw(at: Vector2, dir: Vector2) -> void:
	flash(at, Tier.TAP, Ramp.RUBY)
	var b := bit(Brush.BURST, Ramp.RUBY, at, 0.18, 9.0, 16.0)
	b.rot = dir.angle()


# The arc a swing covers, on the floor, filling as it comes. It closes on the
# frame the blow lands, so "get out before it is full" is the whole lesson.
func swing_warning(at: Vector2, reach: float, soon: float) -> void:
	var w := Ring.new()
	w.at = at
	w.from = reach
	w.to = reach
	w.width = 3.0
	w.ramp = Ramp.RUBY
	w.kind = 0.25
	w.t = soon
	w.life = 0.0               # redrawn by its owner every frame, not kept
	_rings.append(w)


func swing_land(at: Vector2, reach: float) -> void:
	flash(at, Tier.HEAVY, Ramp.RUBY)
	ring(at, reach * 0.55, reach, Ramp.RUBY, 0.42, 16.0).rush = 0.22
	broken_floor(at, reach * 0.95, 4.5)
	for i in 12:
		var d := Vector2.RIGHT.rotated(TAU * (float(i) + randf()) / 12.0)
		var c := bit(Brush.CHIP, Ramp.STONE, at + d * reach * randf_range(0.3, 0.8),
			randf_range(0.35, 0.60), randf_range(2.0, 4.5), 1.4)
		c.vel = d * randf_range(30.0, 90.0) + Vector2(0.0, -110.0)
		c.fall = 520.0
		c.spin = randf_range(-12.0, 12.0)
	for i in 8:
		var d := Vector2.RIGHT.rotated(TAU * float(i) / 8.0)
		var p := bit(PUFFS.pick_random(), Ramp.STONE, at + d * reach * 0.8, 0.55, 7.0, 13.0)
		p.vel = d * 44.0
		p.drag = 3.0
		p.hot = 0.75
		p.thick = 0.7


# Stone that has given way: the cracks stay, and for a moment they are lit from
# underneath by whatever did it.
func broken_floor(at: Vector2, wide: float, life: float) -> void:
	var c := mark(Brush.RUBBLE, Ramp.LEAD, at, wide, life, 0.95)
	var hot := mark(Brush.RUBBLE, Ramp.RUBY, at, wide, 0.55, 1.0)
	hot.rot = c.rot
	hot.stay = 0.1


# --- the boss ---------------------------------------------------------------

# Its name is still being read out when the floor starts to open.
func boss_arrive(at: Vector2) -> void:
	var s := ring(at, 78.0, 78.0, Ramp.RUBY, 2.2, 1.4)
	s.kind = 0.5
	s.rush = 0.36
	for i in 6:
		var d := Vector2.RIGHT.rotated(TAU * float(i) / 6.0)
		var t := bit(Brush.TENDRIL, Ramp.LEAD, at + d * 34.0 + Vector2(0.0, -14.0), 1.5, 26.0, 20.0)
		t.wipe = 0.5
		t.flip = 1.0 if i % 2 == 0 else -1.0
	flash(at, Tier.GREAT, Ramp.RUBY)


# The first moment you can both see each other.
func boss_stands(at: Vector2) -> void:
	flash(at, Tier.GREAT, Ramp.RUBY)
	ring(at, 20.0, 150.0, Ramp.RUBY, 0.6, 26.0).rush = 0.5
	broken_floor(at, 84.0, 9.0)
	for i in 14:
		var d := Vector2.RIGHT.rotated(TAU * float(i) / 14.0)
		var p := bit(PUFFS.pick_random(), Ramp.STONE, at + d * 30.0, randf_range(0.6, 1.0), 9.0, 17.0)
		p.vel = d * randf_range(70.0, 120.0)
		p.drag = 3.2
		p.hot = 0.7
		p.thick = 0.7
	splinters(at, Vector2.ZERO, Ramp.RUBY, 14, 260.0, 6.0)


# Two beats. First everything it had is dragged back INTO it, in its own
# colour; then it goes, and what comes out is yours.
const LAST_BREATH := 0.30

func boss_fall(e: Enemy) -> void:
	var at := chest_of(e)
	flash(at, Tier.HEAVY, Ramp.RUBY)
	ring(e.position, 150.0, 14.0, Ramp.RUBY, LAST_BREATH, 22.0).rush = 1.0
	for i in 26:
		var d := Vector2.RIGHT.rotated(TAU * (float(i) + randf()) / 26.0)
		var p := bit(Brush.EMBER if i % 3 else Brush.NEEDLE, Ramp.RUBY, at + d * randf_range(70.0, 130.0),
			LAST_BREATH, 5.0, 2.0)
		p.vel = -d * 330.0
		p.rot = d.angle()
		p.stay = 0.9
		p.long = 2.2

	# Smoke first, so the light goes off in front of it rather than behind.
	for p in smoke(at, 9, 15.0, 0.95, Ramp.LEAD):
		p.vel *= 3.4
		p.thick = 0.7
		later(p, LAST_BREATH)
	later(flash(at, Tier.GREAT, Ramp.GOLD), LAST_BREATH)
	later(glow(at, 82.0, Ramp.GOLD, 0.30, 0.9), LAST_BREATH)
	for r in rays(at, 128.0, Ramp.GOLD, 0.9):
		later(r, LAST_BREATH)
	var b := bit(Brush.BURST, Ramp.GOLD, at, 0.26, 40.0, 78.0)
	b.rot = randf() * TAU
	b.stay = 0.2
	later(b, LAST_BREATH)
	for k in 2:
		var r := ring(e.position, 12.0, 130.0 + 100.0 * float(k), Ramp.GOLD, 0.75 + 0.2 * float(k), 18.0 - 6.0 * float(k))
		r.rush = 0.6
		later(r, LAST_BREATH)
	for p in splinters(at, Vector2.ZERO, Ramp.BONE, 18, 260.0, 7.0) + splinters(at, Vector2.ZERO, Ramp.RUBY, 14, 320.0, 6.0) \
			+ sparks(at, Vector2(0.0, -60.0), Ramp.GOLD, 26, 240.0, 1.3):
		later(p, LAST_BREATH)
	broken_floor(e.position, 112.0, 14.0)


# --- being hit --------------------------------------------------------------

func player_hurt(at: Vector2) -> void:
	# One mark at a time. With a crowd on you this is called several times a
	# second, and a stack of claw marks is a red fence with you behind it.
	if _t < _healed:
		return
	_healed = _t + 0.42
	flash(at, Tier.HIT, Ramp.RUBY)
	var c := bit(Brush.CLAW, Ramp.RUBY, at + Vector2(0.0, -16.0), 0.26, 19.0, 23.0)
	c.rot = randf_range(-0.9, -0.3)
	c.flip = 1.0 if randf() < 0.5 else -1.0
	c.wipe = 0.25
	c.hot = 0.75
	splinters(at + Vector2(0.0, -14.0), Vector2.ZERO, Ramp.RUBY, 4, 130.0, 3.4)


func player_dodge(at: Vector2) -> void:
	smoke(at + Vector2(0.0, -10.0), 4, 9.0, 0.42)
	var c := bit(Brush.CURL, Ramp.BONE, at + Vector2(0.0, -14.0), 0.34, 10.0, 22.0)
	c.spin = 6.0
	c.thick = 0.8


# The light you carry goes out. There is one last spark, and it goes up.
func player_fall(at: Vector2) -> void:
	flash(at, Tier.HEAVY, Ramp.RUBY)
	var r := ring(at, 6.0, 90.0, Ramp.RUBY, 0.7, 14.0)
	r.rush = 0.5
	splinters(at + Vector2(0.0, -16.0), Vector2.ZERO, Ramp.EMBER, 12, 170.0, 4.0)
	smoke(at, 6, 12.0, 1.4)
	var soul := bit(Brush.MOTE, Ramp.GOLD, at + Vector2(0.0, -18.0), 3.0, 9.0, 3.0)
	soul.vel = Vector2(0.0, -26.0)
	soul.stay = 0.75
	soul.hot_end = 0.9


func rise_again(at: Vector2) -> void:
	flash(at, Tier.GREAT, Ramp.GOLD)
	pillar(at, 34.0, Ramp.GOLD, 0.9)
	for k in 2:
		ring(at, 10.0, 170.0 + 110.0 * float(k), Ramp.GOLD, 0.7 + 0.2 * float(k), 18.0).rush = 0.6
	sparks(at, Vector2(0.0, -80.0), Ramp.GOLD, 24, 200.0, 1.1)


# --- what you pick up -------------------------------------------------------

func take_mote(at: Vector2) -> void:
	var s := bit(Brush.STAR, Ramp.SOUL, at, 0.20, 7.0, 2.0)
	s.vel = Vector2(0.0, -20.0)
	flash(at, Tier.WHISPER, Ramp.SOUL)


func take_coin(at: Vector2) -> void:
	var s := bit(Brush.STAR, Ramp.GOLD, at, 0.24, 9.0, 2.0)
	s.spin = 5.0
	s.vel = Vector2(0.0, -26.0)
	flash(at, Tier.WHISPER, Ramp.GOLD)


func chest_open(at: Vector2, cursed: bool) -> void:
	var ramp := Ramp.AMETHYST if cursed else Ramp.GOLD
	flash(at, Tier.HEAVY, ramp, 1.2)
	glow(at, 40.0, Ramp.GOLD, 0.25, 1.0)
	rays(at + Vector2(0.0, -6.0), 78.0, Ramp.GOLD, 0.8)
	var r := ring(at, 8.0, 62.0, ramp, 0.55, 12.0)
	r.rush = 0.5
	var s := bit(Brush.STAR, Ramp.GOLD, at + Vector2(0.0, -6.0), 0.35, 34.0, 10.0)
	s.spin = 1.5
	s.hot = 1.7
	s.hot_end = 1.0
	sparks(at, Vector2(0.0, -120.0), Ramp.GOLD, 16, 110.0, 0.9)
	if cursed:
		smoke(at, 7, 14.0, 0.9, Ramp.LEAD)
		splinters(at, Vector2(0.0, -1.0), Ramp.AMETHYST, 10, 190.0, 4.0)


func level_up(at: Vector2) -> void:
	flash(at, Tier.HEAVY, Ramp.SOUL, 1.2)
	pillar(at, 26.0, Ramp.SOUL, 0.85)
	var s := ring(at, 46.0, 46.0, Ramp.SOUL, 1.1, 1.0)
	s.kind = 0.5
	s.rush = 0.42
	ring(at, 8.0, 74.0, Ramp.SOUL, 0.6, 10.0).rush = 0.5
	for i in 12:
		var a := TAU * float(i) / 12.0
		var m := bit(Brush.MOTE, Ramp.SOUL, at + Vector2(cos(a) * 30.0, sin(a) * 13.0),
			randf_range(0.6, 1.05), 4.4, 1.4)
		m.vel = Vector2(-cos(a) * 14.0, randf_range(-95.0, -45.0))
		m.stay = 0.55


# --- the shape of a night ---------------------------------------------------

# The vigil is held. Light goes out from you across the whole floor, and what it
# crosses does not get to stay.
const WAVE_SPEED := 1150.0

func dawn_wave(at: Vector2, standing: Array[Enemy]) -> void:
	for e in standing:
		if not e.is_dying:
			burn_away(e, e.position.distance_to(at) / WAVE_SPEED)
	for k in 3:
		var r := ring(at, 20.0, 1150.0, Ramp.GOLD if k != 1 else Ramp.DAWN, 1.25 + 0.14 * float(k),
			130.0 - 40.0 * float(k))
		r.rush = 0.95
		r.thick = 0.85 - 0.22 * float(k)
	flash(at, Tier.GREAT, Ramp.GOLD, 2.0)
	sparks(at, Vector2(0.0, -50.0), Ramp.GOLD, 22, 330.0, 1.2)


# The game takes its enemies off the field in one frame. This leaves the
# picture of each standing until its turn comes.
func burn_away(e: Enemy, wait: float) -> void:
	var at := chest_of(e)
	if e._anim == null or not _near(at):
		return
	var g := Ghost.new()
	g.anim = e._anim
	g.at = e.position
	g.flip = e._face_left
	later(g, wait)
	_ghosts.append(g)
	var r := e.radius
	for i in 3 + int(r * 0.12):
		var f := bit(FLAMES.pick_random(), Ramp.GOLD, at + Vector2(randf_range(-r, r), randf_range(-r, r) * 0.7),
			randf_range(0.30, 0.6), r * 0.75, r * 0.2)
		f.vel = Vector2(randf_range(-14.0, 14.0), randf_range(-70.0, -30.0))
		later(f, wait + 0.04 * float(i))
	for i in 5:
		var a := bit(Brush.CHIP, Ramp.LEAD, at, randf_range(0.6, 1.1), randf_range(1.6, 3.0), 0.8)
		a.vel = Vector2(randf_range(-50.0, 50.0), randf_range(-90.0, -20.0))
		a.drag = 1.8
		a.spin = randf_range(-8.0, 8.0)
		later(a, wait + 0.1)
	later(flash(at, Tier.TAP, Ramp.GOLD, 0.7 + r / 24.0), wait)


# ---------------------------------------------------------------------------
# THE PAINT BOX
# ---------------------------------------------------------------------------

func bit(brush: int, ramp: int, at: Vector2, life: float, big: float, big_end: float) -> Bit:
	var b := Bit.new()
	b.brush = brush
	b.ramp = ramp
	b.at = at
	b.life = maxf(life, 0.02)
	b.big = big
	b.big_end = big_end
	_high.append(b)
	if _high.size() > CAP:
		_high.pop_front()
	return b


# Something left behind on the stone. Under everyone's feet, slow to go.
func mark(brush: int, ramp: int, at: Vector2, big: float, life: float, thick := 0.7) -> Bit:
	var b := Bit.new()
	b.brush = brush
	b.ramp = ramp
	b.at = at
	b.big = big
	b.big_end = big
	b.life = life
	b.thick = thick
	b.rot = randf() * TAU
	b.hot_end = 0.8
	b.stay = 0.45
	_low.append(b)
	if _low.size() > 90:
		_low.pop_front()
	return b


func ring(at: Vector2, from: float, to: float, ramp: int, life: float, width: float) -> Ring:
	var r := Ring.new()
	r.at = at
	r.from = from
	r.to = to
	r.ramp = ramp
	r.life = life
	r.width = width
	_rings.append(r)
	return r


# The room lighting up. `wide` is for events that come in sizes.
func flash(at: Vector2, tier: Tier, ramp: int, wide := 1.0) -> Flash:
	var loud: Dictionary = LOUD[tier]
	var f := Flash.new()
	f.at = at
	f.reach = float(loud["reach"]) * wide
	f.col = LAMP.get(ramp, Color.WHITE)
	f.bright = loud["bright"]
	f.life = loud["life"]
	_flashes.append(f)
	return f


# The white-hot middle of something, for as long as you can blink.
func glow(at: Vector2, big: float, ramp: int, life: float, thick := 1.0) -> Bit:
	var g := bit(Brush.GLOW, ramp, at, life, big, big * 1.25)
	g.adds = true
	g.thick = thick
	g.stay = 0.1
	return g


func sparks(at: Vector2, push: Vector2, ramp: int, n: int, speed: float, life: float) -> Array:
	var made := []
	for i in n:
		var s := bit(Brush.EMBER, ramp, at, life * randf_range(0.6, 1.15), randf_range(1.6, 3.0), 0.6)
		s.vel = push + Vector2.RIGHT.rotated(randf() * TAU) * speed * randf_range(0.35, 1.0)
		s.drag = 2.6
		s.fall = -46.0
		s.stay = 0.7
		s.hot_end = 0.45
		made.append(s)
	return made


# Broken glass. It flies the way the blow went, if the blow went anywhere.
func splinters(at: Vector2, dir: Vector2, ramp: int, n: int, speed: float, big: float) -> Array:
	var made := []
	for i in n:
		var s := bit(SHARDS.pick_random(), ramp, at, randf_range(0.30, 0.55), big * randf_range(0.7, 1.25), big * 0.35)
		var a := randf() * TAU if dir == Vector2.ZERO else dir.angle() + randf_range(-0.9, 0.9)
		s.vel = Vector2.RIGHT.rotated(a) * speed * randf_range(0.45, 1.0)
		s.drag = 2.4
		s.fall = 190.0
		s.rot = randf() * TAU
		s.spin = randf_range(-13.0, 13.0)
		s.stay = 0.6
		made.append(s)
	return made


func smoke(at: Vector2, n: int, big: float, life: float, ramp := Ramp.SMOKE) -> Array:
	var made := []
	for i in n:
		var d := Vector2.RIGHT.rotated(randf() * TAU)
		var p := bit(PUFFS.pick_random(), ramp, at + d * big * 0.6, life * randf_range(0.75, 1.2),
			big * randf_range(0.6, 0.9), big * randf_range(1.1, 1.5))
		p.vel = d * big * 1.6 + Vector2(0.0, -20.0)
		p.drag = 2.2
		p.fall = -18.0
		p.flip = 1.0 if randf() < 0.5 else -1.0
		p.thick = 0.82
		p.hot = 0.95
		p.hot_end = 0.55
		p.stay = 0.12
		made.append(p)
	return made


func rays(at: Vector2, big: float, ramp: int, life: float) -> Array:
	var made := []
	for i in 2:
		var r := bit(Brush.RAYS, ramp, at, life, big * 0.55, big)
		r.adds = true
		r.spin = 0.55 if i == 0 else -0.35
		r.rot = randf() * TAU
		r.thick = 0.75
		r.stay = 0.2
		made.append(r)
	return made


# Nothing big happens all at once. Anything made here can be told to hold its
# breath first, which is how an effect gets a wind-up without a timer.
func later(thing: Object, wait: float) -> void:
	thing.set("t", -wait)


func pillar(at: Vector2, wide: float, ramp: int, life: float) -> void:
	for i in 2:
		var tall := 3.4
		var p := bit(Brush.PILLAR, ramp, at + Vector2(0.0, -wide * tall + 6.0), life * (1.0 - 0.3 * float(i)),
			wide * tall, wide * tall)
		p.long = (0.34 if i == 0 else 0.16)
		p.adds = true
		p.wipe = 0.0
		p.stay = 0.25
		p.thick = 0.85


# Not worth painting what nobody can see.
func _near(at: Vector2) -> bool:
	return main.view_rect().grow(90.0).has_point(at)


# --- time passing -----------------------------------------------------------

func tick(delta: float) -> void:
	_t += delta
	_age(_high, delta)
	_age(_low, delta)
	var i := _rings.size() - 1
	while i >= 0:
		var r := _rings[i]
		r.t += delta
		if r.t >= r.life:              # a warning has no life at all: it is
			_rings.remove_at(i)        # asked for again every frame it is true
		i -= 1
	i = _flashes.size() - 1
	while i >= 0:
		_flashes[i].t += delta
		if _flashes[i].t >= _flashes[i].life:
			_flashes.remove_at(i)
		i -= 1
	i = _ghosts.size() - 1
	while i >= 0:
		_ghosts[i].t += delta
		if _ghosts[i].t >= _ghosts[i].life:
			_ghosts.remove_at(i)
		i -= 1
	_ghost_layer.queue_redraw()
	_floor_layer.queue_redraw()
	_ring_layer.queue_redraw()
	_air_layer.queue_redraw()


# Dropping the dead by moving the last one into the gap would reorder what is
# drawn over what and make smoke flicker, so the list is closed up in order.
func _age(list: Array[Bit], delta: float) -> void:
	var kept := 0
	for i in list.size():
		var b := list[i]
		b.t += delta
		if b.t >= b.life:
			continue
		if b.t >= 0.0:
			if b.drag > 0.0:
				b.vel *= maxf(0.0, 1.0 - b.drag * delta)
			b.vel.y += b.fall * delta
			b.at += b.vel * delta
			b.rot = b.vel.angle() if b.follow else b.rot + b.spin * delta
		list[kept] = b
		kept += 1
	list.resize(kept)


# Every flash, handed to the room.
func shine(light: LightField) -> void:
	for f in _flashes:
		if f.t < 0.0:
			continue
		var k := 1.0 - f.t / f.life
		light.lamp(f.at, f.reach * (0.75 + 0.25 * k), f.col, f.bright * k * k)


# --- painting ---------------------------------------------------------------

func _draw_low() -> void:
	_draw_bits(_floor_layer, _low)


func _draw_high() -> void:
	_draw_bits(_air_layer, _high)
	_draw_shots()
	_draw_held()


# creature.gdshader takes a body apart as its alpha falls.
func _draw_ghosts() -> void:
	for g in _ghosts:
		g.anim.draw_on(_ghost_layer, g.at, g.flip,
			Color(1.0, 1.0, 1.0, 1.0 - clampf(g.t / g.life, 0.0, 1.0)))


# What a mage is holding: the bolt itself, growing to the size it will be.
func _draw_held() -> void:
	for e: Enemy in main.enemies:
		if e.windup <= 0.0 or e.is_dying or not e.is_ranged():
			continue
		var soon: float = 1.0 - e.windup / maxf(float(e.ranged.get("windup", 0.45)), 0.05)
		var half: float = float(e.ranged.get("bolt_size", 6.0)) * 1.15 * (0.35 + 0.65 * soon) * 2.0
		_stroke(_air_layer, Brush.BURST, Ramp.RUBY, throw_point(e), _t * 5.0, Vector2(half, half), 0.75 + 0.25 * soon, 0.0, 1.0)


func _draw_bits(ci: Node2D, list: Array[Bit]) -> void:
	for b in list:
		if b.t < 0.0:
			continue
		var k := b.t / b.life
		# Fast at first, then settling. Nothing in the real world moves linearly
		# and nothing here does either.
		var ease := 1.0 - (1.0 - k) * (1.0 - k)
		var big := lerpf(b.big, b.big_end, ease)
		var gone := 0.0
		if k < b.wipe:
			gone = k / b.wipe - 1.0
		elif k > b.stay:
			gone = (k - b.stay) / (1.0 - b.stay)
		_stroke(ci, b.brush, b.ramp, b.at, b.rot, Vector2(big * b.long * b.flip, big),
			lerpf(b.hot, b.hot_end, k), gone, b.thick, b.adds)


func _stroke(ci: Node2D, brush: int, ramp: int, at: Vector2, rot: float, half: Vector2,
		hot: float, gone: float, thick: float, adds := false) -> void:
	stroke(ci, _sheet, brush, ramp, at, rot, half, hot, gone, thick, adds)


static func stroke(ci: Node2D, sheet: Texture2D, brush: int, ramp: int, at: Vector2, rot: float,
		half: Vector2, hot: float, gone: float, thick: float, adds := false) -> void:
	var cell := CELL * 2.0 if brush == Brush.RUBBLE else CELL
	ci.draw_set_transform(at, rot, half / (cell * 0.5))
	ci.draw_texture_rect_region(sheet, Rect2(-cell * 0.5, -cell * 0.5, cell, cell),
		Rect2(float(brush % ACROSS) * CELL, float(brush / ACROSS) * CELL, cell, cell),
		Color(float(ramp) + (0.5 if adds else 0.0), hot, gone, thick))


func _draw_rings() -> void:
	var tex := Rose.white()
	for r in _rings:
		if r.t < 0.0:
			continue
		var k := r.t if r.life <= 0.0 else r.t / r.life
		var size := r.to
		var gone := k
		if r.life > 0.0 and r.kind < 0.2:
			var grow := clampf(k / r.rush, 0.0, 1.0)
			size = lerpf(r.from, r.to, 1.0 - pow(1.0 - grow, 2.6))
			gone = clampf((k - r.rush * 0.6) / (1.0 - r.rush * 0.6), 0.0, 1.0)
		var thick := r.thick
		if r.life > 0.0 and r.kind > 0.4:
			gone = clampf(k / r.rush, 0.0, 1.0)
			thick *= 1.0 - smoothstep(0.62, 1.0, k)
		_ring_layer.draw_texture_rect(tex, Rect2(r.at - Vector2(size, size), Vector2(size, size) * 2.0),
			false, Color(float(r.ramp) + r.kind, r.width / maxf(size, 1.0), gone, thick))


# --- things in flight -------------------------------------------------------

# A shot is drawn from where it is rather than remembered, so it can never come
# apart from the thing that actually hits.
func _draw_shots() -> void:
	for b in main.bullets:
		_draw_shot(b)
	for b in main.foe_bullets:
		_draw_shot(b)


func _draw_shot(b: Bullet) -> void:
	if b.fx == "":
		return
	var dir := b.velocity.normalized()
	var ang := dir.angle()
	var boil: int = COMETS[int(_t * 15.0 + float(b.get_instance_id() % 7)) % 3]
	# How far it has come. A tail longer than that would stick out behind the
	# hand that threw it.
	var gone := clampf(b.flown / 40.0, 0.25, 1.0)
	match b.fx:
		"cinder":
			# The head of the comet brush is a circle 0.36 of its half-width
			# across, sitting 0.52 of the way along. These two numbers put that
			# circle exactly on the circle that does the damage.
			var half := b.size / 0.36
			_stroke(_air_layer, boil, Ramp.EMBER, b.position - dir * half * 0.52 * gone, ang,
				Vector2(half * gone, half), 1.08, 0.04, 1.0)
		"hex":
			var half := b.size * 1.15 / 0.36
			_stroke(_air_layer, boil, Ramp.RUBY, b.position - dir * half * 0.52 * gone, ang,
				Vector2(half * gone, half), 1.0, 0.0, 1.0)
		"skull":
			# The bone is bone and only the cold behind it is magic, so what is
			# coming at them is a skull and not a purple smear.
			_stroke(_air_layer, boil, Ramp.GRAVE, b.position - dir * 17.0 * gone, ang,
				Vector2(29.0 * gone, 15.0), 0.98, 0.04, 0.92)
			var head := b.size * 1.55
			_stroke(_air_layer, Brush.SKULL, Ramp.BONE, b.position, b.angle,
				Vector2(head, head), 1.06, 0.0, 1.0)
		"sever":
			_stroke(_air_layer, Brush.CRESCENT_THIN, Ramp.MOONSTONE, b.position - dir * 3.0, ang,
				Vector2(15.0, 17.0), 1.0, 0.0, 0.92)
			_stroke(_air_layer, Brush.DASH, Ramp.MOONSTONE, b.position - dir * 24.0 * gone, ang,
				Vector2(24.0 * gone, 7.0), 0.75, 0.12, 0.75)
		"arrow":
			_stroke(_air_layer, Brush.DASH, Ramp.WAIL, b.position - dir * 19.0 * gone, ang,
				Vector2(19.0 * gone, 6.5), 0.92, 0.08, 0.85)
		"spite":
			_stroke(_air_layer, Brush.DASH, Ramp.WAIL, b.position - dir * 25.0 * gone, ang,
				Vector2(25.0 * gone, 9.0), 0.95, 0.05, 0.90)
			_stroke(_air_layer, boil, Ramp.EMBER, b.position - dir * 5.0, ang,
				Vector2(15.0, 9.0), 1.05, 0.10, 0.95)


# What a shot leaves in the air behind it, laid down by DISTANCE so a fast one
# has the same trail as a slow one, only longer.
func trail(b: Bullet, light: LightField) -> void:
	if b.fx == "":
		return
	var style: Dictionary = SHOTS.get(b.fx, {})
	var ramp: int = style.get("ramp", Ramp.EMBER)
	var reach: float = LOUD[style.get("tier", Tier.TAP)]["reach"]
	light.lamp(b.position, reach, LAMP[ramp], 0.95 if b.fx != "hex" else 0.85)
	if b.flown < b.dropped or not _near(b.position):
		return
	var dir := b.velocity.normalized()
	var side := Vector2(-dir.y, dir.x)
	match b.fx:
		"cinder":
			b.dropped = b.flown + 9.0
			var e := bit(Brush.EMBER, Ramp.EMBER, b.position - dir * 8.0 + side * randf_range(-7.0, 7.0),
				randf_range(0.28, 0.58), randf_range(1.6, 2.9), 0.6)
			e.vel = b.velocity * 0.12 + side * randf_range(-18.0, 18.0)
			e.fall = -60.0
			e.drag = 1.5
			e.hot_end = 0.35
			if randf() < 0.34:
				var p := bit(PUFFS.pick_random(), Ramp.SMOKE, b.position - dir * 15.0, 0.46, 3.6, 7.0)
				p.vel = Vector2(0.0, -16.0)
				p.thick = 0.6
				p.stay = 0.0
		"skull":
			b.dropped = b.flown + 12.0
			var g := bit(PUFFS.pick_random(), Ramp.GRAVE, b.position - dir * 9.0 + side * randf_range(-4.0, 4.0),
				randf_range(0.34, 0.55), 5.2, 2.0)
			g.vel = side * randf_range(-12.0, 12.0) + Vector2(0.0, -9.0)
			g.thick = 0.75
			g.hot = 0.8
			g.hot_end = 0.35
			g.stay = 0.05
		"sever":
			b.dropped = b.flown + 17.0
			var s := bit(SHARDS.pick_random(), Ramp.MOONSTONE, b.position + side * randf_range(-10.0, 10.0),
				randf_range(0.26, 0.46), 3.0, 1.0)
			s.vel = b.velocity * 0.10 + side * randf_range(-26.0, 26.0)
			s.rot = randf() * TAU
			s.spin = randf_range(-9.0, 9.0)
		"arrow", "spite":
			b.dropped = b.flown + (30.0 if b.fx == "arrow" else 20.0)
			var c := bit(Brush.CURL if randf() < 0.55 else Brush.LEAF,
				Ramp.WAIL, b.position - dir * 14.0 + side * randf_range(-3.0, 3.0), 0.34, 3.2, 5.4)
			if c.brush == Brush.LEAF:
				c.ramp = Ramp.MOSS
				c.big_end = 2.4
			c.vel = side * randf_range(-22.0, 22.0)
			c.spin = randf_range(-9.0, 9.0)
			c.thick = 0.8
			c.stay = 0.1
		"hex":
			b.dropped = b.flown + 11.0
			var h := bit(Brush.EMBER, Ramp.RUBY, b.position - dir * 6.0 + side * randf_range(-4.0, 4.0),
				randf_range(0.25, 0.45), 2.8, 0.8)
			h.vel = side * randf_range(-10.0, 10.0)
			h.hot = 0.6


# Where not to paint. Without this the best moments are the worst to play:
# the middle of your own explosion is exactly where you are standing.
func keep_clear_of(body: Vector4) -> void:
	_paint_high.set_shader_parameter("you", body)


func aim_at_world(world_xf: Transform2D, pixels: float) -> void:
	for m: ShaderMaterial in [_paint, _paint_high, _ink]:
		m.set_shader_parameter("origin", world_xf.origin * pixels)
		m.set_shader_parameter("zoom", world_xf.x.length() * pixels)
