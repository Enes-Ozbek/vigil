class_name Curtain
extends Node2D

# The dark that falls between one thing and the next, and the window in it.
#
# Every screen that is not the fight is the same place: the room goes out and
# you are left with the rose, and with whatever has been looking at you through
# it. It counts the vigils you have held, it watches your hand while you choose,
# and it goes out one pane at a time when you die.
#
# Nothing here is told what to do. It looks at the state of the run and shows
# that, so a screen can never be left with the wrong thing behind it.

const FALL := 3.4                      # how fast the dark comes down

var main: Node2D
var rose: Rose

var _dim := 0.0
var _show := 0.0
var _dead_t := 0.0
var _rays := 0.0                       # the moment a pane is won
var _iris := Color(0.55, 0.25, 0.85)


func setup(owner_main: Node2D) -> void:
	main = owner_main
	rose = Rose.new()
	rose.z_index = 1
	rose.param("unlit", 0.16)
	add_child(rose)


# How long ago your light went out, for anything that wants to wait until after.
func since_death() -> float:
	return _dead_t


# How much of the big window is up, 0 to 1.
func shown() -> float:
	return _show


# Where the rose hangs on each screen. The cards sit in the lower half of a big
# one with the eye above them; the reckonings get the whole window.
func _process(delta: float) -> void:
	var at := Vector2(main.screen.x * 0.5, 0.0)
	var dim := 0.0
	var want := 0.0
	var radius := 300.0
	var energy := 1.0
	var watch := Vector2.ZERO
	var iris := Color(0.55, 0.25, 0.85)
	match main.state:
		main.State.CHARACTER:
			dim = 0.46
		main.State.SHOP:
			at.y = 128.0
			dim = 0.84
			want = 0.62
			radius = 700.0
			energy = 0.70
			rose.show_vigil(main.wave + 1, 0.0)
			# It is very interested in what you are about to take.
			var target: Vector2 = get_local_mouse_position()
			if main._hover >= 0 and main._hover < main.offers.size():
				target = main._card_rect(main._hover).get_center()
			watch = (target - at) / Vector2(620.0, 520.0)
			if main._pact_reason == main.PactReason.CHEST:
				iris = Color(0.95, 0.16, 0.24)
		main.State.TALLY:
			at.y = 452.0
			var t: float = main._tally_t
			dim = 0.90 if t > 0.0 else 0.0
			want = 1.0 if t > 0.05 else 0.0
			radius = 292.0 + 34.0 * pow(1.0 - clampf(t / 0.5, 0.0, 1.0), 3.0)
			# The light climbs the pane you have just won, and then it is yours.
			var full: float = main.TALLY_PANE
			rose.show_vigil(main.wave, smoothstep(full * 0.25, full, t))
			if t > full:
				rose.lit[mini(main.wave, Rose.COUNT) - 1] = 1.0 + 0.9 * exp(-(t - full) * 3.0)
			_rays = exp(-(t - full) * 1.1) if t > full else 0.0
			watch = Vector2(0.35 * sin(t * 0.7), 0.2)
		main.State.DEAD:
			_dead_t += delta
			at.y = 400.0
			dim = 0.62 * smoothstep(0.5, 1.6, _dead_t)
			want = smoothstep(0.7, 1.5, _dead_t)
			radius = 268.0
			iris = Color(0.95, 0.12, 0.20)
			# Everything you had won, going out, newest first.
			rose.show_vigil(main.wave, 0.0)
			for i in Rose.COUNT:
				var goes := 1.6 + 0.16 * float(main.wave - 1 - i)
				if i < main.wave - 1:
					rose.lit[i] = 1.0 - smoothstep(goes, goes + 0.35, _dead_t)
			rose.current = -1
			watch = Vector2(0.0, 0.55)
	if main.state != main.State.DEAD:
		_dead_t = 0.0
	if main.state != main.State.TALLY:
		_rays = 0.0

	_dim = move_toward(_dim, dim, delta * FALL)
	_show = move_toward(_show, want, delta * FALL)
	visible = _dim > 0.001 or _show > 0.001
	if not visible:
		return
	_iris = _iris.lerp(iris, minf(1.0, delta * 6.0))
	if want > 0.0:
		rose.position = at
		rose.radius = radius
	rose.look = rose.look.lerp(watch, minf(1.0, delta * 7.0))
	rose.param("opacity", _show)
	rose.param("energy", energy)
	rose.param("iris", _iris)
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, main.screen), Color(0.012, 0.012, 0.026, _dim))
	# Light coming through it into the room you are standing in.
	var glow := rose.shine()
	if _show > 0.01 and glow.a > 0.0:
		for i in 6:
			draw_circle(rose.position, rose.radius * (1.06 + 0.11 * float(i)), Color(glow, 0.030 * _show * (0.4 + glow.a)))
	if _rays > 0.01:
		var won := Nights.pane(main.wave)
		var a := (TAU / float(Rose.COUNT)) * float(main.wave - 1) - PI * 0.5
		for i in 5:
			var wide := 0.10 + 0.05 * float(i)
			var far := rose.radius * (1.7 + 1.5 * (1.0 - _rays))
			draw_polygon(PackedVector2Array([rose.position,
				rose.position + Vector2.RIGHT.rotated(a - wide) * far, rose.position + Vector2.RIGHT.rotated(a + wide) * far]),
				PackedColorArray([Color(won.lightened(0.4), 0.20 * _rays), Color(won, 0.0), Color(won, 0.0)]))
