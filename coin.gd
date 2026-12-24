class_name Coin
extends Node2D

# Gold, dropped where something died. Unlike a soul mote it is NOT swept up
# when a vigil ends -- a coin you did not reach is a coin you did not earn.
# See META.md section 2.
#
# Told apart from motes by three things at once: amber rather than green, a disc
# rather than a splinter, and a spin rather than a glint. The spin is the
# strongest of the three -- a disc turning edge-on reads as a coin instantly,
# even glimpsed in a crowd.

const RADIUS := 4.2
const DRAG := 3.2
const PULL := 900.0
const SPIN := 12.0         # frames a second; eight frames to half a turn

const SHEET := "res://assets/look/pickups.png"
const CELL := Vector2(12.0, 12.0)
const FRAMES := 8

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


func _draw() -> void:
	if pulled and velocity.length() > 60.0:
		draw_line(Vector2.ZERO, -velocity * 0.04, Color(Palette.COIN, 0.5), 2.0)
	var f := int(_t * SPIN + _phase * 4.0) % FRAMES
	draw_texture_rect_region(SpriteAnim.texture_for(SHEET),
		Rect2(-CELL * 0.5, CELL), Rect2(Vector2(float(f) * CELL.x, 0.0), CELL))
