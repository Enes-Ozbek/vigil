class_name LightField
extends SubViewport

# What the light in the room looks like from where the player is standing.
#
# A small picture, redrawn every frame, of nothing but light: the moon, every
# candle, whatever you are carrying, and every spell for as long as it burns.
# The floor and the creatures are then multiplied by it (chapel.gdshader,
# creature.gdshader). That is the whole lighting system -- no Light2D nodes, no
# occluders, one texture -- and it is why a Cinder going off lights the faces
# of the things around it without anyone writing code to make that happen.
#
# HOW TO USE IT. Nothing here remembers anything. Each frame Look calls
# begin(), everyone who is giving off light calls lamp(), and that is the room.
# Something that stops calling lamp() stops shining, so a light can never be
# left on by mistake.
#
# 0.5 in the picture means "lit normally", so a flash has headroom to burn
# twice as bright as that before it clips.

const SIZE := Vector2i(640, 360)

var ambient := Color(0.2, 0.2, 0.3)

var _screen := Vector2(1920.0, 1080.0)
var _root: Node2D
var _air: Node2D            # the moon, flat over everything
var _shafts: Node2D         # moonlight through windows
var _lamps: Node2D          # everything round
var _shade: Node2D          # what stands in the way

var _pos := PackedVector2Array()
var _reach := PackedFloat32Array()
var _col := PackedColorArray()
var _beams: Array = []      # [Transform2D, Texture2D, Color]
var _casts: Array = []      # [SpriteAnim, Transform2D, float]
var _blobs: Array = []      # [Vector2, Vector2, float]
var _view := Rect2()


func _init() -> void:
	size = SIZE
	disable_3d = true
	transparent_bg = false
	gui_disable_input = true
	handle_input_locally = false
	render_target_update_mode = SubViewport.UPDATE_ALWAYS
	canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_LINEAR

	_air = Node2D.new()
	add_child(_air)
	_air.draw.connect(func() -> void:
		_air.draw_rect(Rect2(Vector2.ZERO, Vector2(SIZE)),
			Color(ambient.r * 0.5, ambient.g * 0.5, ambient.b * 0.5)))

	_root = Node2D.new()
	add_child(_root)
	_shafts = _layer(null)
	_shafts.draw.connect(_draw_beams)
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_shafts.material = add
	var round_light := ShaderMaterial.new()
	round_light.shader = preload("res://look/light.gdshader")
	_lamps = _layer(round_light)
	_lamps.draw.connect(_draw_lamps)
	_shade = _layer(null)
	_shade.draw.connect(_draw_shade)


func _layer(mat: Material) -> Node2D:
	var n := Node2D.new()
	n.material = mat
	_root.add_child(n)
	return n


# Start a new frame, seen through the same transform as the world itself --
# including any screen shake -- so the light never slides against the floor.
func begin(world_xf: Transform2D, screen: Vector2, view: Rect2) -> void:
	_screen = screen
	var k := Vector2(SIZE) / screen
	_root.transform = Transform2D(world_xf.x * k, world_xf.y * k, world_xf.origin * k)
	_view = view
	_pos.clear()
	_reach.clear()
	_col.clear()
	_beams.clear()
	_casts.clear()
	_blobs.clear()


func commit() -> void:
	_air.queue_redraw()
	_shafts.queue_redraw()
	_lamps.queue_redraw()
	_shade.queue_redraw()


# A round light. `strength` 1.0 is a good candle.
func lamp(at: Vector2, reach: float, col: Color, strength := 1.0) -> void:
	if strength <= 0.004 or not _view.grow(reach).has_point(at):
		return
	_pos.append(at)
	_reach.append(reach)
	_col.append(Color(col.r, col.g, col.b, strength))


# A patch of light with a shape to it.
func beam(xf: Transform2D, tex: Texture2D, col: Color) -> void:
	_beams.append([xf, tex, col])


# The shadow something with a sprite throws, away from a light at `from`.
func cast(anim: SpriteAnim, at: Vector2, flip: bool, from: Vector2, dark: float) -> void:
	if anim == null or anim.texture == null or dark <= 0.01:
		return
	var away := at - from
	var d := away.length()
	if d < 4.0:
		return
	away /= d
	# The sprite stands up; its shadow lies down. Its "up" axis is laid along
	# the floor away from the light, longer the further away the light is.
	var k := anim.scale
	var tall := k * clampf(0.55 + d / 150.0, 0.6, 1.7)
	var side := Vector2(-away.y, away.x)
	if side.x < 0.0:
		side = -side
	# Lying nearly edge-on it would vanish to a line, so it keeps some width.
	side = (side + Vector2(0.55, 0.0)).normalized()
	_casts.append([anim, Transform2D(side * (-k if flip else k), -away * tall, at), dark])


# The soft dark directly under a thing, which is what stands it on the floor.
func blob(at: Vector2, half: Vector2, dark: float) -> void:
	if _view.grow(60.0).has_point(at):
		_blobs.append([at, half, dark])


func _draw_beams() -> void:
	for b in _beams:
		var tex: Texture2D = b[1]
		_shafts.draw_set_transform_matrix(b[0])
		_shafts.draw_texture(tex, -tex.get_size() * 0.5, b[2])


func _draw_lamps() -> void:
	var tex := Rose.white()
	for i in _pos.size():
		var r := _reach[i]
		_lamps.draw_texture_rect(tex, Rect2(_pos[i].x - r, _pos[i].y - r, r * 2.0, r * 2.0),
			false, _col[i])


func _draw_shade() -> void:
	for c in _casts:
		var a: SpriteAnim = c[0]
		_shade.draw_set_transform_matrix(c[1])
		# Darkest at the feet and gone by the head, because that end of it is
		# further from the floor and there are other lights in the room.
		var p0 := -a.pivot
		var p1 := p0 + Vector2(a.frame_size)
		var src := a.frame_rect()
		var sheet := a.texture.get_size()
		var u0 := src.position / sheet
		var u1 := src.end / sheet
		var near := Color(0.0, 0.0, 0.0, c[2])
		var far := Color(0.0, 0.0, 0.0, float(c[2]) * 0.12)
		_shade.draw_polygon(
			PackedVector2Array([p0, Vector2(p1.x, p0.y), p1, Vector2(p0.x, p1.y)]),
			PackedColorArray([far, far, near, near]),
			PackedVector2Array([u0, Vector2(u1.x, u0.y), u1, Vector2(u0.x, u1.y)]), a.texture)
	for b in _blobs:
		var half: Vector2 = b[1]
		_shade.draw_set_transform(b[0], 0.0, half)
		# Two discs rather than one: a hard edge at this size reads as a hole.
		_shade.draw_circle(Vector2.ZERO, 1.0, Color(0.0, 0.0, 0.0, float(b[2]) * 0.5))
		_shade.draw_circle(Vector2.ZERO, 0.68, Color(0.0, 0.0, 0.0, float(b[2]) * 0.6))
	_shade.draw_set_transform_matrix(Transform2D.IDENTITY)
