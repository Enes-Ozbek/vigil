class_name Rose
extends Node2D

# One rose window. See rose.gdshader for how it is drawn and docs/STYLE.md for
# why there is one: it is the night, counted. Every vigil held lights a pane.
#
# The floor has one, the vigil clock is one, and so is the thing behind the
# menu. They differ only in what is written here.

const COUNT := 15

var radius := 100.0:
	set(v):
		radius = v
		queue_redraw()

var lit := PackedFloat32Array()
var current := -1
var fill := 0.0
var look := Vector2.ZERO              # where the eye is looking, -1..1 each way
var eye_open := 1.0

var _mat: ShaderMaterial
var _blink := 0.0
var _next_blink := 4.0

static var _white: Texture2D = null


# A plain white square. draw_rect gives a shader no UVs to work with, and a
# texture does.
static func white() -> Texture2D:
	if _white == null:
		var img := Image.create(4, 4, false, Image.FORMAT_RGBA8)
		img.fill(Color.WHITE)
		_white = ImageTexture.create_from_image(img)
	return _white


static func clear_cache() -> void:
	_white = null


func _init() -> void:
	_mat = ShaderMaterial.new()
	_mat.shader = preload("res://look/rose.gdshader")
	material = _mat
	lit.resize(COUNT)
	var hues := PackedVector3Array()
	for c in Nights.PANES:
		hues.append(Vector3(c.r, c.g, c.b))
	_mat.set_shader_parameter("pane", hues)


func param(key: String, value: Variant) -> void:
	_mat.set_shader_parameter(key, value)


# Everything before this vigil is won, this one is being fought.
func show_vigil(vigil: int, through: float) -> void:
	for i in COUNT:
		lit[i] = 1.0 if i < vigil - 1 else 0.0
	current = vigil - 1
	fill = clampf(through, 0.0, 1.0)


# How much light is coming out of it, and what colour: the floor's rose lights
# the room, so the light field needs to know.
func shine() -> Color:
	var sum := Color(0, 0, 0, 0)
	for i in COUNT:
		var k := lit[i] if i != current else maxf(lit[i], fill * 0.8)
		sum += Color(Nights.PANES[i], 1.0) * k
	var a := sum.a
	return Color(sum.r / a, sum.g / a, sum.b / a, a / float(COUNT)) if a > 0.01 else Color(0, 0, 0, 0)


func _process(delta: float) -> void:
	# It blinks. Not often; you are not supposed to be sure.
	_next_blink -= delta
	if _next_blink <= 0.0:
		_next_blink = randf_range(3.5, 9.0)
		_blink = 0.22
	_blink = maxf(0.0, _blink - delta)
	var shut := sin(_blink / 0.22 * PI) if _blink > 0.0 else 0.0
	_mat.set_shader_parameter("lit", lit)
	_mat.set_shader_parameter("current", current)
	_mat.set_shader_parameter("fill", fill)
	_mat.set_shader_parameter("eye_open", eye_open * (1.0 - shut))
	_mat.set_shader_parameter("eye_look", look.limit_length(1.0))


func _draw() -> void:
	draw_texture_rect(white(), Rect2(-radius, -radius, radius * 2.0, radius * 2.0), false)
