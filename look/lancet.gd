class_name Lancet
extends Node2D

# One tall window, with room for somebody to stand in front of it. See
# lancet.gdshader. Whoever is being looked at has the sky come up behind them.

# deep, mid, pale: what each of the three carries, as glass.
const GLASS := {
	"necromancer": [Color(0.26, 0.07, 0.06), Color(0.88, 0.36, 0.10), Color(1.00, 0.84, 0.50)],
	"vessel": [Color(0.06, 0.11, 0.32), Color(0.24, 0.52, 0.88), Color(0.80, 0.96, 1.00)],
	"poacher": [Color(0.04, 0.17, 0.16), Color(0.16, 0.60, 0.48), Color(0.78, 0.97, 0.80)],
}

var box := Rect2():
	set(v):
		if v != box:
			box = v
			_mat.set_shader_parameter("size", v.size)
			queue_redraw()
var chosen := false

var _glow := 0.0
var _mat: ShaderMaterial


func _init(id := "necromancer") -> void:
	_mat = ShaderMaterial.new()
	_mat.shader = preload("res://look/lancet.gdshader")
	material = _mat
	var g: Array = GLASS.get(id, GLASS["vessel"])
	_mat.set_shader_parameter("deep", g[0])
	_mat.set_shader_parameter("mid", g[1])
	_mat.set_shader_parameter("pale", g[2])


func _process(delta: float) -> void:
	_glow = lerpf(_glow, 1.0 if chosen else 0.30, 1.0 - exp(-delta * 9.0))
	_mat.set_shader_parameter("glow", _glow)


func _draw() -> void:
	draw_texture_rect(Rose.white(), box, false)
