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
#   world (-20)   the chapel, marks on its floor, everything alive, the air
#   veil  (-8)    the dark at the edges, the red of being hit
#   main  (0)     words

const WORLD_Z := -20

var light: LightField
var vfx: Vfx
var main: Node2D

var stone_mat: ShaderMaterial
var creature_mat: ShaderMaterial

static var _here: Look = null


# Every creature asks for its material here, so there is exactly one place that
# knows what a creature is made of. Outside a run -- the balance sim builds
# enemies with no room to stand in -- there is nothing to give, and that is fine.
static func dress(ci: CanvasItem) -> void:
	if _here != null:
		ci.material = _here.creature_mat


func setup(owner_main: Node2D) -> void:
	main = owner_main
	_here = self
	light = LightField.new()
	add_child(light)
	var tex := light.get_texture()

	stone_mat = _mat("res://look/chapel.gdshader")
	stone_mat.set_shader_parameter("light", tex)
	stone_mat.set_shader_parameter("surface", load("res://assets/look/chapel_n.png"))
	creature_mat = _mat("res://look/creature.gdshader")
	creature_mat.set_shader_parameter("light", tex)

	vfx = Vfx.new()
	main.world.add_child(vfx)
	vfx.setup(main, tex)

	main.world.z_index = WORLD_Z
	main.dungeon.dress(stone_mat, creature_mat, tex)
	set_vigil(main.wave)


func _mat(path: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(path)
	return m


func _exit_tree() -> void:
	if _here == self:
		_here = null


func set_vigil(vigil: int) -> void:
	var h := Nights.hour(float(vigil))
	main.dungeon.set_hour(h)
	var m: Color = h["moon"]
	light.ambient = Color(m.r, m.g, m.b) * float(h["dim"])
	creature_mat.set_shader_parameter("moon", Vector3(m.r, m.g, m.b) * 0.9)


func _process(delta: float) -> void:
	var player: Player = main.player
	if player == null:
		return
	vfx.tick(delta)
	light.begin(main.world.transform, main.screen, main.view_rect())
	vfx.aim_at_world(main.world.transform, get_viewport().get_visible_rect().size.x / main.screen.x)
	for b in main.bullets:
		vfx.trail(b, light)
	for b in main.foe_bullets:
		vfx.trail(b, light)
	for e in main.enemies:
		if e.windup > 0.0 and not e.is_dying:
			if e.has_swing():
				vfx.swing_warning(e.position, e.swing_reach(),
					1.0 - e.windup / maxf(float(e.melee_attack.get("windup", 0.5)), 0.05))
			else:
				vfx.foe_gather(e, delta)
	vfx.shine(light)
	main.dungeon.shine(light)
	main.dungeon.rose.show_vigil(main.wave, 1.0 - main.wave_time_left / main.vigil_length(main.wave))
	var to_me: Vector2 = player.position - main.dungeon.rose.position
	main.dungeon.rose.look = to_me / 160.0

	if player.visible:
		# The light you carry is how alive you are.
		var hp := clampf(float(player.hp) / float(maxi(player.max_hp, 1)), 0.0, 1.0)
		light.lamp(player.position + Vector2(0.0, -14.0), lerpf(150.0, 235.0, hp),
			Color(1.0, 0.76, 0.47), lerpf(0.80, 1.30, hp))
		for e in main.enemies:
			var d: float = e.position.distance_to(player.position)
			if d < 170.0:
				light.cast(e._anim, e.position, e._face_left, player.position,
					0.62 * smoothstep(170.0, 90.0, d))
			light.blob(e.position + Vector2(0.0, -1.0), Vector2(e.radius * 1.05, e.radius * 0.42), 0.55)
		light.blob(player.position + Vector2(0.0, -1.0), Vector2(15.0, 5.5), 0.55)
	light.commit()
