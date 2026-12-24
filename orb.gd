class_name Orb
extends Node2D

# A soul mote dropped where something died. Drifts on its scatter for a moment,
# then flies to the player once inside the pickup radius.
#
# A splinter of green glass standing on its point. It used to be a disc with a
# halo and a cross through it, and forty of those were the brightest thing on
# the screen; the reward for a kill should not hide the next thing coming to
# kill you. The glow is real light on the floor now (Look puts it there), and
# the shine is a glint that climbs the glass and then rests. Every mote gets a
# random phase, because nothing reads as fake faster than a hundred lights
# blinking together.

const RADIUS := 3.4
const DRAG := 3.2          # how fast the initial scatter bleeds off
const PULL := 900.0        # acceleration once the player has hold of it

const SHEET := "res://assets/look/pickups.png"
const CELL := Vector2(12.0, 16.0)
const TOP := 12.0          # the motes start below the row of coins

var value := 1
var velocity := Vector2.ZERO
var pulled := false

# Motes and coins are the only things on the floor that animate for their own
# sake, and a big map can hold a lot of them off screen where the animation is
# nobody's business. Two savings: an invisible CanvasItem never runs _draw at
# all, and the twinkle is stepped rather than continuous -- offset by the
# existing random phase so they do not all fall on the same frame and turn the
# saving back into a spike.
const REDRAW_HZ := 20.0

var _t := 0.0
var _phase := 0.0
var _redraw_t := 0.0


func _ready() -> void:
	z_index = -1
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_phase = randf() * TAU
	_t = randf() * 4.0


func tick(delta: float, view: Rect2 = Rect2()) -> void:
	_t += delta
	var seen := view.size == Vector2.ZERO or view.has_point(position)
	if seen != visible:
		visible = seen
	if not seen:
		return
	_redraw_t += delta
	if _redraw_t >= 1.0 / REDRAW_HZ:
		_redraw_t = 0.0
		queue_redraw()


# A mote worth more is visibly worth more.
func radius() -> float:
	return RADIUS * (1.0 + 0.16 * float(value - 1))


func _draw() -> void:
	# Caught, it streaks: the tail says where it was before the head arrives.
	if pulled and velocity.length() > 60.0:
		draw_line(Vector2.ZERO, -velocity * 0.045, Color(Palette.XP_GLOW, 0.55), 2.0)
	var size := 0 if value <= 1 else (1 if value <= 3 else 2)
	# Four frames of glint, then a rest three times as long.
	var glint := mini(int(fmod(_t * 9.0 + _phase * 2.6, 16.0)), 3)
	var bob := roundf(sin(_t * 2.6 + _phase) * 1.4) - 2.0
	draw_texture_rect_region(SpriteAnim.texture_for(SHEET),
		Rect2(Vector2(-CELL.x * 0.5, -CELL.y * 0.5 + bob), CELL),
		Rect2(Vector2(float(glint) * CELL.x, TOP + float(size) * CELL.y), CELL))
