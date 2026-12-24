class_name Hud
extends Node2D

# What you need to know without looking away from what is trying to kill you.
#
# Everything is glass in lead, like the windows, and everything obeys the same
# three lights as the room: gold is you, ruby is them, and a thing that is only
# information is the colour of the stone.
#
#   top left      the flame that is your life, and what you have done with it
#   top middle    the rose: fifteen vigils, how many are held, and how long is
#                 left of this one
#   top right     what is happening in the parts of the chapel you cannot see
#   bottom left   what you throw, and when you will next throw it
#   bottom middle something with a name, while it lives
#
# It never draws over the middle of the screen, and nothing on it moves unless
# it has changed.

const LEAD := Color(0.050, 0.048, 0.072)
const LEAD_WORN := Color(0.300, 0.305, 0.390)
const DARK_GLASS := Color(0.075, 0.075, 0.120, 0.88)
const EDGE := 7                        # how thick the dark round the letters is

# Dull to bright, along a bar. Yours climb toward light, theirs sink into dark:
# the same rule every spell in the game follows.
const EMBER := [Color(0.42, 0.10, 0.04), Color(0.80, 0.26, 0.06), Color(0.96, 0.54, 0.12), Color(1.00, 0.82, 0.38)]
const SOUL := [Color(0.05, 0.28, 0.12), Color(0.16, 0.56, 0.18), Color(0.46, 0.82, 0.22), Color(0.88, 0.96, 0.46)]

const CLOCK := Vector2(960.0, 88.0)
const CLOCK_R := 78.0
const BAR := Rect2(112.0, 38.0, 392.0, 32.0)
const LEAN := 0.30                     # every upright lead in a bar leans by this
const MAP_W := 212.0                   # its height comes from the arena's own shape

var main: Node2D
var _night: Node2D                     # the clock and the map
var _clock: Rose
var _signs: Node2D                     # anything painted with the effects brushes
var _signs_mat: ShaderMaterial
var _sheet: Texture2D

var _hp := 1.0                         # what the bar shows, catching up
var _lost := 1.0                       # what it showed before that, in ruby
var _lost_wait := 0.0
var _healed := 0.0
var _boss_hp := 1.0
var _boss_lost := 1.0
var _boss_in := 0.0
var _kick := PackedFloat32Array()      # each sigil jumping as it is thrown
var _was := PackedFloat32Array()
var _xp := 0.0
var _t := 0.0


func setup(owner_main: Node2D) -> void:
	main = owner_main
	visible = false                    # until _process has something to show
	_sheet = load("res://assets/look/fx.png")
	_night = Node2D.new()
	_night.draw.connect(_draw_night)
	add_child(_night)
	_clock = Rose.new()
	_clock.radius = CLOCK_R
	_clock.position = CLOCK
	_clock.show_behind_parent = true
	_clock.param("eye", 0.0)
	_clock.param("hub_at", 0.47)
	_clock.param("unlit", 0.42)
	_night.add_child(_clock)
	_signs = Node2D.new()
	_signs_mat = Vfx.brush_material()
	_signs.material = _signs_mat
	_signs.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_signs.draw.connect(_draw_signs)
	add_child(_signs)


func _process(delta: float) -> void:
	var p: Player = main.player
	visible = p != null and p.visible and main.state != main.State.CHARACTER
	if not visible:
		return
	_t += delta
	var pixels: float = get_viewport().get_visible_rect().size.x / main.screen.x
	_signs_mat.set_shader_parameter("zoom", 2.0 * pixels)

	var hp := clampf(float(p.hp) / float(maxi(p.max_hp, 1)), 0.0, 1.0)
	if hp < _hp - 0.0005:
		_lost_wait = 0.40              # let the loss be seen before it is swept up
	elif hp > _hp + 0.002:
		_healed = 1.0
	_hp = hp
	_healed = maxf(0.0, _healed - delta * 2.2)
	_lost_wait -= delta
	_lost = maxf(_hp, _lost if _lost_wait > 0.0 else _lost - delta * 0.85)
	var xp := clampf(float(p.xp) / float(maxi(p.xp_to_next(), 1)), 0.0, 1.0)
	_xp = xp if xp < _xp else move_toward(_xp, xp, delta * 1.6)

	var b: Enemy = main.boss
	if b != null and is_instance_valid(b) and not b.is_dying:
		_boss_in = move_toward(_boss_in, 1.0, delta * 1.5)
		var k := clampf(float(b.hp) / float(maxi(b.max_hp, 1)), 0.0, 1.0)
		_boss_hp = k
		_boss_lost = maxf(k, _boss_lost - delta * 0.35)
	else:
		_boss_in = move_toward(_boss_in, 0.0, delta * 2.5)
		_boss_hp = 0.0
		if _boss_in <= 0.0:
			_boss_lost = 1.0

	_watch_the_hands(p, delta)
	var length: float = main.vigil_length(main.wave)
	_clock.show_vigil(main.wave, 1.0 - clampf(main.wave_time_left / length, 0.0, 1.0))
	# There is only ever one rose to look at. When the big one comes down behind
	# a screen this one goes, and the map with it: neither means anything there.
	var k: float = 1.0 - main.look.curtain.shown()
	_night.visible = k > 0.01
	_night.modulate.a = k
	_clock.param("opacity", k)
	_night.queue_redraw()
	queue_redraw()
	_signs.queue_redraw()


# A cooldown that just went UP is a bolt that just left.
func _watch_the_hands(p: Player, delta: float) -> void:
	var w: Weapon = null if p.weapons.is_empty() else p.weapons[0]
	var n := 0 if w == null else w.bolts().size()
	if _kick.size() != n:
		_kick.resize(n)
		_was.resize(n)
	for i in n:
		_kick[i] = maxf(0.0, _kick[i] - delta * 5.0)
		if w.bolt_cooldowns[i] > _was[i] + 0.02:
			_kick[i] = 1.0
		_was[i] = w.bolt_cooldowns[i]


func _draw() -> void:
	_draw_life()
	_draw_sworn()
	_draw_ways()
	_draw_hands()
	_draw_boss()


# --- glass in lead ----------------------------------------------------------

static func _along(ramp: Array, k: float) -> Color:
	var x := clampf(k, 0.0, 1.0) * float(ramp.size() - 1)
	var i := mini(int(x), ramp.size() - 2)
	return (ramp[i] as Color).lerp(ramp[i + 1], x - float(i))


# One leaning piece of a bar, from x0 to x1 of its width.
func _piece(r: Rect2, x0: float, x1: float, left: Color, right: Color) -> void:
	if x1 - x0 < 0.0005:
		return
	var slant := r.size.y * LEAN
	var w := r.size.x - slant
	var a := r.position.x + x0 * w
	var b := r.position.x + x1 * w
	var y0 := r.position.y
	var y1 := r.end.y
	draw_polygon(PackedVector2Array([Vector2(a + slant, y0), Vector2(b + slant, y0), Vector2(b, y1), Vector2(a, y1)]),
		PackedColorArray([left, right, right, left]))
	# The light catches the top of each pane, whatever is behind it.
	var h := r.size.y * 0.34
	var s := slant * 0.66
	draw_polygon(PackedVector2Array([Vector2(a + slant, y0), Vector2(b + slant, y0), Vector2(b + s, y0 + h), Vector2(a + s, y0 + h)]),
		PackedColorArray([Color(1, 1, 1, 0.20 * left.a), Color(1, 1, 1, 0.20 * right.a), Color(1, 1, 1, 0.05), Color(1, 1, 1, 0.05)]))


# A row of panes. `ramp` runs up to wherever the bar is full to, so the bright
# end is always the end that is about to change.
func _glass_bar(r: Rect2, full: float, lost: float, panes: int, ramp: Array, thick := 3.0) -> void:
	var slant := r.size.y * LEAN
	var w := r.size.x - slant
	var frame := PackedVector2Array([Vector2(r.position.x + slant, r.position.y), Vector2(r.end.x, r.position.y),
		Vector2(r.end.x - slant, r.end.y), Vector2(r.position.x, r.end.y), Vector2(r.position.x + slant, r.position.y)])
	draw_polyline(frame, Color(0, 0, 0, 0.55), thick + 6.0)
	draw_colored_polygon(frame.slice(0, 4), DARK_GLASS)
	for i in panes:
		var a := float(i) / float(panes)
		var b := float(i + 1) / float(panes)
		var age := 0.90 + 0.18 * fposmod(sin(float(i) * 12.99) * 43.7, 1.0)
		if a < full:
			var e := minf(b, full)
			var c0 := _along(ramp, a / maxf(full, 0.001)) * age
			var c1 := _along(ramp, e / maxf(full, 0.001)) * age
			_piece(r, a, e, Color(c0, 1.0), Color(c1, 1.0))
		if b > full and a < lost:
			_piece(r, maxf(a, full), minf(b, lost), Color(0.90, 0.10, 0.18), Color(0.62, 0.04, 0.12))
	for i in range(1, panes):
		var x := r.position.x + float(i) / float(panes) * w
		draw_line(Vector2(x + slant, r.position.y), Vector2(x, r.end.y), LEAD, 2.0)
	draw_polyline(frame, LEAD, thick)
	draw_line(frame[0] + Vector2(0, -thick * 0.5), frame[1] + Vector2(0, -thick * 0.5), LEAD_WORN, 1.0)


func _roundel(at: Vector2, r: float, glass: Color) -> void:
	draw_circle(at, r + 4.0, Color(0, 0, 0, 0.45))
	draw_circle(at, r, LEAD)
	draw_circle(at, r - 3.0, glass)
	draw_arc(at, r - 0.5, PI * 1.08, PI * 1.85, 24, LEAD_WORN, 1.0, true)


# --- you --------------------------------------------------------------------

func _draw_life() -> void:
	var p: Player = main.player
	var at := Vector2(68.0, 64.0)
	_roundel(at, 40.0, Color(0.10, 0.065, 0.075, 0.95))
	# The flame is as big as you are well.
	var gutter := 1.0 if _hp > 0.3 else 0.86 + 0.14 * sin(_t * 23.0) * sin(_t * 7.0)
	var k := (0.40 + 0.60 * _hp) * gutter
	if p.hp > 0:
		for i in 3:
			draw_circle(at + Vector2(0.0, 4.0), (32.0 - 8.0 * float(i)) * k, Color(1.0, 0.55, 0.16, 0.10))
		var tex: Texture2D = SpriteAnim.texture_for("res://assets/look/flame.png")
		var size := Vector2(12.0, 18.0) * 3.4 * k
		draw_texture_rect_region(tex, Rect2(at + Vector2(-size.x * 0.5, 27.0 - size.y), size),
			Rect2(float(int(_t * 12.0) % 10) * 12.0, 0.0, 12.0, 18.0))

	# A pane is ten points of life, so a tougher body is a longer window.
	var each := 10 if p.max_hp <= 240 else 25
	_glass_bar(BAR, _hp, _lost, clampi(ceili(float(p.max_hp) / float(each)), 3, 40), EMBER)
	if _healed > 0.0:
		_piece(BAR, 0.0, _hp, Color(1, 0.95, 0.75, 0.0), Color(1.0, 0.95, 0.75, 0.75 * _healed))
	Lettering.write(self, Lettering.strong(), Vector2(BAR.position.x + 20.0, BAR.end.y - 7.0),
		"%d" % maxi(p.hp, 0), 29, Color(1.0, 0.97, 0.90), EDGE)
	var nw := Lettering.width(Lettering.strong(), "%d" % maxi(p.hp, 0), 29)
	Lettering.write(self, Lettering.body(), Vector2(BAR.position.x + 25.0 + nw, BAR.end.y - 7.0),
		"of %d" % p.max_hp, 21, Color(1.0, 0.92, 0.80, 0.85), EDGE)

	var soul := Rect2(BAR.position.x - 6.0, BAR.end.y + 9.0, BAR.size.x * 0.80, 13.0)
	_glass_bar(soul, _xp, 0.0, 8, SOUL, 2.0)
	Lettering.write(self, Lettering.body(), Vector2(soul.end.x + 12.0, soul.end.y + 1.0),
		"level %d" % p.level, 22, Color(0.80, 0.93, 0.62), EDGE)

	# What the night has come to so far. The icons are in _draw_signs.
	Lettering.write(self, Lettering.body(), Vector2(66.0, 142.0), "%d" % main.kills, 26, Palette.BONE, EDGE)
	var gold := "%d" % main.run_gold
	draw_texture_rect_region(SpriteAnim.texture_for("res://assets/look/pickups.png"),
		Rect2(148.0, 121.0, 24.0, 24.0), Rect2(0.0, 0.0, 12.0, 12.0))
	Lettering.write(self, Lettering.body(), Vector2(178.0, 142.0), gold, 26, Color(1.0, 0.84, 0.46), EDGE)
	# A breath kept back is another candle, unlit.
	for i in mini(p.revives, 5):
		var c := Vector2(262.0 + 20.0 * float(i), 133.0)
		draw_rect(Rect2(c + Vector2(-4.0, -4.0), Vector2(8.0, 15.0)), Color(0.90, 0.80, 0.62))
		draw_rect(Rect2(c + Vector2(-4.0, -4.0), Vector2(3.0, 15.0)), Color(1.0, 0.94, 0.80))
		draw_line(c + Vector2(0.0, -5.0), c + Vector2(0.0, -9.0), LEAD, 2.0)


# Every bargain, by name, for as long as you live with it. Same debt sworn
# twice is one line with a number, so the list stays a list.
func _draw_sworn() -> void:
	var order: Array[String] = []
	var count := {}
	for id in main.held_pacts:
		if not count.has(id):
			order.append(id)
		count[id] = int(count.get(id, 0)) + 1
	var y := 184.0
	var most := 12
	for i in mini(order.size(), most):
		var tier := _tier_of(order[i])
		var c := Vector2(48.0, y - 7.0)
		draw_colored_polygon(PackedVector2Array([c + Vector2(0, -8), c + Vector2(6, 0), c + Vector2(0, 8), c + Vector2(-6, 0)]), LEAD)
		draw_colored_polygon(PackedVector2Array([c + Vector2(0, -5.5), c + Vector2(4, 0), c + Vector2(0, 5.5), c + Vector2(-4, 0)]), tier)
		var label := String(_bargain(order[i]).get("name", order[i]))
		if count[order[i]] > 1:
			label += "  %d" % count[order[i]]
		Lettering.write(self, Lettering.body(), Vector2(66.0, y), label, 21, Color(Palette.BONE, 0.72), 5)
		y += 25.0
	if order.size() > most:
		Lettering.write(self, Lettering.aside(), Vector2(66.0, y), "and %d more" % (order.size() - most), 20,
			Color(Palette.BONE, 0.6), 5)


# Sworn at the end of a vigil or taken out of a chest, it is all one debt.
func _bargain(id: String) -> Dictionary:
	var pact := Pacts.by_id(id)
	return pact if not pact.is_empty() else ChestCards.by_id(id)


func _tier_of(id: String) -> Color:
	match int(_bargain(id).get("tier", 3)):
		1: return Palette.TIER_COMMON
		2: return Palette.TIER_GRIM
	return Palette.TIER_DAMNED


# --- the night --------------------------------------------------------------

func _draw_night() -> void:
	_draw_clock()
	_draw_map()


func _draw_clock() -> void:
	# Drawn over the rose, which is behind us. The dark in the middle of it is
	# where the number goes.
	var left := maxf(main.wave_time_left, 0.0)
	var size := 40
	var col := Palette.BONE
	if left <= 10.0 and main.state == main.State.PLAYING:
		# It is not a threat, it is the sun coming up: gold, one beat a second.
		var beat := pow(0.5 + 0.5 * cos(left * TAU), 2.0)
		col = Palette.BONE.lerp(Color(1.0, 0.80, 0.36), 0.55 + 0.45 * beat)
		size += int(8.0 * beat)
	Lettering.centred(_night, Lettering.strong(), CLOCK.x, CLOCK.y + float(size) * 0.31, "%d" % ceili(left), size, col)
	Lettering.centred(_night, Lettering.title(), CLOCK.x, CLOCK.y + CLOCK_R + 32.0,
		Lettering.vigil_name(main.wave), 32, Color(Palette.BONE, 0.92), 8)


# --- the parts you cannot see ------------------------------------------------

# The map is four screens and you are only ever looking at one. Deliberately
# sparse: no motes, no coins, and no box round what is already in front of you.
# Everything drawn here is something you cannot otherwise know.
func _draw_map() -> void:
	if main.MAP_SCREENS.x <= 1.0 and main.MAP_SCREENS.y <= 1.0:
		return
	var tall: float = MAP_W * main.arena.size.y / maxf(main.arena.size.x, 1.0)
	var r := Rect2(main.screen.x - MAP_W - 38.0, 38.0, MAP_W, tall)
	var k: Vector2 = r.size / main.arena.size
	_night.draw_rect(r.grow(6.0), Color(0, 0, 0, 0.45))
	_night.draw_rect(r, Color(0.045, 0.050, 0.090, 0.90))
	# The floor, as you would scratch it on a wall.
	var mid := r.get_center()
	var ink := Color(0.32, 0.35, 0.52, 0.55)
	_night.draw_arc(mid, Dungeon.ROSE_RADIUS * k.x, 0.0, TAU, 40, ink, 1.0, true)
	_night.draw_arc(mid, Dungeon.ROSE_RADIUS * k.x * 0.24, 0.0, TAU, 20, ink, 1.0, true)
	for i in 15:
		var d := Vector2.UP.rotated(TAU * float(i) / 15.0)
		_night.draw_line(mid + d * Dungeon.ROSE_RADIUS * k.x * 0.24, mid + d * Dungeon.ROSE_RADIUS * k.x, Color(ink, 0.28), 1.0, true)
	_night.draw_rect(r, LEAD, false, 5.0)
	_night.draw_rect(r.grow(3.0), Color(LEAD_WORN, 0.8), false, 1.0)

	# Chests are lozenges, everything alive is a dot. At three pixels a shape
	# difference carries further than a hue difference does.
	for c: Chest in main.chests:
		var at := r.position + c.position * k
		var col := Palette.COIN if not c.cursed else Color(1.0, 0.36, 0.42)
		var s := 4.4 + 0.8 * sin(_t * 4.0)
		_night.draw_colored_polygon(PackedVector2Array([at + Vector2(0, -s - 1.5), at + Vector2(s + 1.5, 0), at + Vector2(0, s + 1.5), at + Vector2(-s - 1.5, 0)]), LEAD)
		_night.draw_colored_polygon(PackedVector2Array([at + Vector2(0, -s), at + Vector2(s, 0), at + Vector2(0, s), at + Vector2(-s, 0)]), col)
	for e: Enemy in main.enemies:
		if e.is_dying:
			continue
		var at := r.position + e.position * k
		if e.is_boss:
			_night.draw_circle(at, 5.4, LEAD)
			_night.draw_circle(at, 4.0, Color(1.0, 0.24, 0.32))
			_night.draw_circle(at, 1.6, LEAD)
		else:
			_night.draw_circle(at, 1.8, Color(0.96, 0.24, 0.34))
	var me: Vector2 = r.position + main.player.position * k
	_night.draw_circle(me, 6.5, Color(1.0, 0.70, 0.30, 0.22))
	_night.draw_circle(me, 3.8, LEAD)
	_night.draw_circle(me, 2.8, Color(1.0, 0.90, 0.62))


# And the way to anything worth walking to that is off the screen.
func _draw_ways() -> void:
	if main.state != main.State.PLAYING:
		return
	var view: Rect2 = main.view_rect()
	for c: Chest in main.chests:
		if view.grow(-20.0).has_point(c.position):
			continue
		var dir: Vector2 = (c.position - main.view_centre()).normalized()
		var at: Vector2 = main.screen * 0.5 + dir * minf(main.screen.x, main.screen.y) * 0.40
		var col := Color(1.0, 0.78, 0.32) if not c.cursed else Color(1.0, 0.34, 0.40)
		var out := 3.0 * sin(_t * 4.0)
		var side := Vector2(-dir.y, dir.x)
		_roundel(at, 19.0, Color(0.10, 0.075, 0.080, 0.92))
		var tip := at + dir * (33.0 + out)
		draw_colored_polygon(PackedVector2Array([tip + dir * 3.0, at + dir * (20.0 + out) + side * 10.0, at + dir * (20.0 + out) - side * 10.0]), LEAD)
		draw_colored_polygon(PackedVector2Array([tip, at + dir * (21.0 + out) + side * 7.0, at + dir * (21.0 + out) - side * 7.0]), col)
		# a scrap of the box's own window
		draw_colored_polygon(PackedVector2Array([at + Vector2(0, -10), at + Vector2(5, -4), at + Vector2(5, 9), at + Vector2(-5, 9), at + Vector2(-5, -4)]), col)
		draw_line(at + Vector2(0, -10), at + Vector2(0, 9), LEAD, 1.5)
		draw_line(at + Vector2(-5, 2), at + Vector2(5, 2), LEAD, 1.5)


# --- what you throw ----------------------------------------------------------

func _sigil_at(i: int) -> Vector2:
	return Vector2(78.0 + 84.0 * float(i), main.screen.y - 74.0)


func _draw_hands() -> void:
	var p: Player = main.player
	if p.weapons.is_empty():
		return
	var w: Weapon = p.weapons[0]
	Lettering.write(self, Lettering.body(), Vector2(42.0, main.screen.y - 128.0),
		String(w.data.get("name", "")), 23, Color(Palette.BONE, 0.80), 6)
	var nw := Lettering.width(Lettering.body(), String(w.data.get("name", "")), 23)
	Lettering.write(self, Lettering.body(), Vector2(56.0 + nw, main.screen.y - 128.0),
		"%d" % p.effective_damage(w), 23, Color(1.0, 0.82, 0.44), 6)
	for i in w.bolts().size():
		var at := _sigil_at(i)
		var r := 32.0 + 3.0 * _kick[i]
		if i >= w.live_bolt_count():
			_roundel(at, 28.0, Color(0.055, 0.055, 0.080, 0.80))
			continue
		var bolt := w.bolt_at(i)
		var lamp: Color = Vfx.LAMP.get(Vfx.sign_of(bolt)[1], Palette.BONE)
		var wait := 1.0 / maxf(p.effective_rate_of(w, bolt), 0.01)
		var ready := 1.0 - clampf(w.bolt_cooldowns[i] / wait, 0.0, 1.0)
		_roundel(at, r, Color(0.070 + lamp.r * 0.05, 0.068 + lamp.g * 0.05, 0.10 + lamp.b * 0.05, 0.94))
		# The lead round it fills with light as the next one comes.
		draw_arc(at, r - 1.5, -PI * 0.5, -PI * 0.5 + TAU * ready, 40, Color(lamp, 0.95), 3.0, true)


# Brushes, borrowed from the effects, so the picture of a thing is the thing.
func _draw_signs() -> void:
	Vfx.stroke(_signs, _sheet, Vfx.Brush.SKULL, Vfx.Ramp.BONE, Vector2(46.0, 133.0), 0.0, Vector2(15.0, 15.0), 0.95, 0.0, 1.0)
	var p: Player = main.player
	if p.weapons.is_empty():
		return
	var w: Weapon = p.weapons[0]
	for i in w.bolts().size():
		var s: Array = Vfx.sign_of(w.bolt_at(i))
		var live := i < w.live_bolt_count()
		var half := 23.0 + 5.0 * _kick[i] if live else 17.0
		Vfx.stroke(_signs, _sheet, s[0], s[1] if live else Vfx.Ramp.LEAD, _sigil_at(i), s[2],
			Vector2(half, half), (0.80 + 0.35 * _kick[i]) if live else 1.0, 0.0, 1.0 if live else 0.75)


# --- something with a name ------------------------------------------------------

func _draw_boss() -> void:
	if _boss_in <= 0.0:
		return
	var k := 1.0 - pow(1.0 - _boss_in, 3.0)
	var cx: float = main.screen.x * 0.5
	var y: float = main.screen.y - 62.0 + 60.0 * (1.0 - k)
	var w := 780.0 * (0.4 + 0.6 * k)
	var r := Rect2(cx - w * 0.5, y, w, 24.0)
	var outline := PackedVector2Array([Vector2(r.position.x - 34.0, y + 12.0), Vector2(r.position.x, y - 4.0), Vector2(r.end.x, y - 4.0),
		Vector2(r.end.x + 34.0, y + 12.0), Vector2(r.end.x, y + 28.0), Vector2(r.position.x, y + 28.0)])
	draw_colored_polygon(outline, Color(LEAD, 0.94 * k))
	draw_polyline(outline + PackedVector2Array([outline[0]]), Color(LEAD_WORN, 0.55 * k), 1.0, true)
	draw_rect(r, Color(0.09, 0.015, 0.035, 0.95 * k))
	if _boss_lost > _boss_hp:
		draw_rect(Rect2(r.position.x + w * _boss_hp, y, w * (_boss_lost - _boss_hp), 24.0), Color(1.0, 0.86, 0.70, 0.85 * k))
	# Bright at the rim and dark at the heart, like everything else of theirs.
	var rim := Color(1.0, 0.34, 0.34, k)
	var heart := Color(0.36, 0.02, 0.09, k)
	var x1 := r.position.x + w * _boss_hp
	for half in 2:
		var ya := y if half == 0 else y + 24.0
		draw_polygon(PackedVector2Array([Vector2(r.position.x, ya), Vector2(x1, ya), Vector2(x1, y + 12.0), Vector2(r.position.x, y + 12.0)]),
			PackedColorArray([rim, rim, heart, heart]))
	for i in range(1, 12):
		var x := r.position.x + w * float(i) / 12.0
		draw_line(Vector2(x, y), Vector2(x, y + 24.0), Color(LEAD, k), 2.0)
	var name := String(main.boss.kind.get("name", "")) if main.boss != null and is_instance_valid(main.boss) else ""
	Lettering.centred(self, Lettering.title(), cx, y - 14.0, name, 40, Color(1.0, 0.80, 0.76, k), 9)
