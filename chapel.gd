extends Control

# THE CHAPEL — where gold turns into something permanent.
#
# Two views, not one screen: you choose WHO you are tending, and only then see
# what can be done for them. A wall of every node for every character at once
# is a list; this is a place you walk into.
#
# Drawn rather than assembled from Control children, deliberately: it has to
# match the pact screen's tier colours, glow and shimmer, and that look lives
# in draw calls. A Control root still gives it the scene and the input flow.
#
# Everything you buy here is a candle lit under somebody's window. The row of
# them is the progress bar, the light they throw up the wall is the reward, and
# the window itself brightens as the row fills.

enum View { PICK, TREE }

const COLS := 2
const CARD := Vector2(592.0, 150.0)
const GAP := Vector2(22.0, 18.0)
const WINDOW := Vector2(380.0, 704.0)
const WINDOW_Y := 178.0
const LEDGE := 952.0

# Sized to fill the glass: these are short sprites in a tall window.
const PORTRAIT_SCALE := 5.4

const GOLD := Color(1.00, 0.80, 0.40)

var _view: View = View.PICK
var _char_i := 0
var _hover := -1
var _t := 0.0                          # since this view opened
var _clock := 0.0                      # since the door did
var _flash := ""
var _flash_t := 0.0

var _portraits: Array = []
var _last_click_frame := -1
var _windows: Array[Lancet] = []
var _light: LightField
var _lit_at := {}                      # upgrade id -> when it was bought, for the flare


func _ready() -> void:
	# A Control with the default STOP filter swallows mouse buttons as GUI
	# input, so _unhandled_input never sees them -- which is why clicking here
	# did nothing while the pact screen (a Node2D using _input) worked fine.
	# Mouse goes through _gui_input; keyboard stays in _unhandled_input.
	mouse_filter = Control.MOUSE_FILTER_STOP
	Profile.load_all()
	_build_portraits()
	_build_wall()
	Dusk.lift(self)


func _build_portraits() -> void:
	_portraits.clear()
	for c in Characters.ALL:
		var anims: Dictionary = c.get("anims", {})
		if anims.has("idle"):
			var a := SpriteAnim.new()
			a.frame_size = c.get("frame", Vector2i(64, 64))
			a.pivot = c.get("pivot", Vector2(32.0, 32.0))
			a.scale = float(c.get("scale", 1.0)) * PORTRAIT_SCALE
			a.play("idle", anims["idle"])
			_portraits.append(a)
		else:
			_portraits.append(null)


# Behind everything this file draws: the wall, then the windows set into it.
func _build_wall() -> void:
	_light = LightField.new()
	add_child(_light)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://look/wall.gdshader")
	mat.set_shader_parameter("light", _light.get_texture())
	mat.set_shader_parameter("ledge", LEDGE)
	var wall := Node2D.new()
	wall.material = mat
	wall.show_behind_parent = true
	wall.draw.connect(func() -> void:
		wall.draw_texture_rect(Rose.white(), Rect2(Vector2.ZERO, Vector2(1920.0, 1080.0)), false))
	add_child(wall)
	for i in Characters.ALL.size():
		var w := Lancet.new(String(Characters.ALL[i]["id"]))
		w.show_behind_parent = true
		w.box = _pick_rect(i)
		add_child(w)
		_windows.append(w)


func _character_id() -> String:
	return String(Characters.ALL[_char_i]["id"])


func _nodes() -> Array:
	return Upgrades.for_character(_character_id())


func _owned_count(cid: String) -> int:
	return Profile.owned_for(cid).size()


# --- layout ----------------------------------------------------------------

func _pick_rect(i: int) -> Rect2:
	var gap := 110.0
	var n := float(Characters.ALL.size())
	var x := size.x * 0.5 - (WINDOW.x * n + gap * (n - 1.0)) * 0.5 + float(i) * (WINDOW.x + gap)
	return Rect2(Vector2(x, WINDOW_Y), WINDOW)


# Whoever you chose comes over to the left, and what you can do for them is
# written beside their window.
func _tend_rect() -> Rect2:
	return Rect2(Vector2(size.x * 0.5 - 830.0, WINDOW_Y), WINDOW)


func _card_rect(i: int) -> Rect2:
	var origin := Vector2(size.x * 0.5 - 376.0, 232.0)
	var col := i % COLS
	var row := i / COLS
	return Rect2(origin + Vector2(float(col) * (CARD.x + GAP.x), float(row) * (CARD.y + GAP.y)), CARD)


func _hit(pos: Vector2) -> int:
	var n := Characters.ALL.size() if _view == View.PICK else _nodes().size()
	for i in n:
		var r := _pick_rect(i) if _view == View.PICK else _card_rect(i)
		if r.has_point(pos):
			return i
	return -1


# --- input -----------------------------------------------------------------

func _process(delta: float) -> void:
	_t += delta
	_clock += delta
	_flash_t = maxf(0.0, _flash_t - delta)
	for a in _portraits:
		if a != null:
			a.advance(delta)
	_hover = _hit(get_local_mouse_position())
	_hang_the_windows(delta)
	_shine()
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_click(event.position)


# Both routings are wired, because which one a Control actually receives
# depends on its filter and on what sits above it. The frame guard means the
# click is acted on exactly once even if both fire.
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_click(event.position)
		return

	if event.is_action_pressed("ui_cancel"):
		if _view == View.TREE:
			_go(View.PICK)
		else:
			Dusk.fall(self, func() -> void: get_tree().change_scene_to_file("res://menu.tscn"))
		get_viewport().set_input_as_handled()
		return

	if _view == View.TREE:
		if event.is_action_pressed("ui_right"):
			_open(_char_i + 1)
		elif event.is_action_pressed("ui_left"):
			_open(_char_i - 1)


func _click(pos: Vector2) -> void:
	var frame := Engine.get_process_frames()
	if frame == _last_click_frame:
		return                      # already handled this one
	_last_click_frame = frame
	var i := _hit(pos)
	if i < 0:
		return
	if _view == View.PICK:
		_open(i)
	else:
		_buy(i)


func _go(v: View) -> void:
	_view = v
	_t = 0.0                 # replay the entrance
	_hover = -1
	_flash_t = 0.0


func _open(i: int) -> void:
	_char_i = wrapi(i, 0, Characters.ALL.size())
	_go(View.TREE)


func _buy(i: int) -> void:
	var node: Dictionary = _nodes()[i]
	var cid := _character_id()
	var cost := Upgrades.price(node)
	if Profile.owns(cid, String(node["id"])):
		_say("already yours")
	elif Profile.gold < cost:
		_say("%d gold short" % (cost - Profile.gold))
	elif Profile.buy(cid, String(node["id"]), cost):
		_say("%s is yours" % node["name"])
		_lit_at[String(node["id"])] = _clock


func _say(msg: String) -> void:
	_flash = msg
	_flash_t = 2.2


# --- the wall, and what is burning on it --------------------------------------

func _hang_the_windows(delta: float) -> void:
	var k := 1.0 - exp(-delta * 11.0)
	for i in _windows.size():
		var w := _windows[i]
		var here := _view == View.PICK or i == _char_i
		var want := _tend_rect() if _view == View.TREE and i == _char_i else _pick_rect(i)
		w.box = Rect2(w.box.position.lerp(want.position, k), want.size)
		w.modulate.a = move_toward(w.modulate.a, 1.0 if here else 0.0, delta * 5.0)
		w.visible = w.modulate.a > 0.01
		w.chosen = (_hover == i) if _view == View.PICK else true


# Eight to a window, standing on the ledge below it.
func _candle_at(i: int, n: int, of: int) -> Vector2:
	var cx := _windows[i].box.get_center().x
	return Vector2(cx + (float(n) - float(of - 1) * 0.5) * 42.0, LEDGE + 6.0)


func _shine() -> void:
	_light.ambient = Color(0.025, 0.028, 0.045)
	_light.begin(Transform2D.IDENTITY, Vector2(1920.0, 1080.0), Rect2(0.0, 0.0, 1920.0, 1080.0))
	for i in _windows.size():
		var w := _windows[i]
		if not w.visible:
			continue
		var cid := String(Characters.ALL[i]["id"])
		var of: int = Upgrades.for_character(cid).size()
		var lit := _owned_count(cid)
		var glass: Color = Lancet.GLASS[cid][1] if Lancet.GLASS.has(cid) else Palette.BONE
		_light.lamp(w.box.get_center(), 600.0, glass, (0.80 if w.chosen else 0.36) * w.modulate.a)
		for n in lit:
			var gutter := 0.93 + 0.05 * sin(_clock * 9.0 + float(n) * 2.1) + 0.04 * sin(_clock * 23.0 + float(n) * 5.0)
			_light.lamp(_candle_at(i, n, of) - Vector2(0.0, 58.0), 230.0, Dungeon.GOLD, 0.66 * gutter * w.modulate.a)
	_light.commit()


# --- drawing ---------------------------------------------------------------

func _draw() -> void:
	for i in _windows.size():
		if _windows[i].visible:
			_draw_window(i)
	var gold := "%d" % Profile.gold
	var right := size.x * 0.5 + 830.0
	Lettering.right(self, Lettering.strong(), right, 112.0, gold, 52, GOLD, 9)
	var x := right - Lettering.width(Lettering.strong(), gold, 52) - 52.0
	draw_texture_rect_region(SpriteAnim.texture_for("res://assets/look/pickups.png"),
		Rect2(x, 74.0, 40.0, 40.0), Rect2(float(int(_clock * 9.0) % 8) * 12.0, 0.0, 12.0, 12.0))

	if _view == View.PICK:
		_draw_pick()
	else:
		_draw_tree()
	if _flash_t > 0.0:
		Lettering.centred(self, Lettering.aside(), size.x * 0.5 if _view == View.PICK else _card_rect(0).end.x + GAP.x * 0.5,
			938.0, _flash, 34, Color(GOLD, clampf(_flash_t / 0.8, 0.0, 1.0)), 9)


# Whoever is in it, what they are called, and how many candles are burning.
func _draw_window(i: int) -> void:
	var w := _windows[i]
	var a := w.modulate.a
	var c: Dictionary = Characters.ALL[i]
	var cid := String(c["id"])
	var hot := w.chosen
	var box := w.box
	var cx := box.get_center().x
	var sill := box.end.y - 168.0
	var anim = _portraits[i] if i < _portraits.size() else null
	if anim != null:
		anim.draw_on(self, Vector2(cx, sill - 4.0), false, Color(1, 1, 1, a) if hot else Color(0.62, 0.62, 0.70, a))
	else:
		draw_circle(Vector2(cx, sill - 90.0), 60.0, Color(Palette.BONE if hot else Palette.BONE_DIM, a))

	var slab := Rect2(box.position.x + 14.0, sill, box.size.x - 28.0, 154.0)
	draw_rect(slab, Color(0.040, 0.040, 0.062, 0.94 * a))
	draw_line(slab.position, Vector2(slab.end.x, slab.position.y), Color(Hud.LEAD_WORN, a), 2.0)
	Lettering.centred(self, Lettering.title(), cx, sill + 54.0, String(c["name"]), 48,
		Color(GOLD, a) if hot else Color(Palette.BONE, 0.85 * a))

	var nodes: Array = Upgrades.for_character(cid)
	var lit := _owned_count(cid)
	Lettering.centred(self, Lettering.body(), cx, sill + 94.0,
		"%d of %d candles lit" % [lit, nodes.size()], 25, Color(Palette.BONE, 0.88 * a))
	var remaining := 0
	for n in nodes:
		if not Profile.owns(cid, String(n["id"])):
			remaining += Upgrades.price(n)
	Lettering.centred(self, Lettering.aside(), cx, sill + 126.0,
		"the rest would cost %d" % remaining if remaining > 0 else "wants for nothing", 23,
		Color(GOLD if remaining == 0 else Palette.BONE, 0.72 * a))

	for n in nodes.size():
		Candle.draw(self, _candle_at(i, n, nodes.size()), 4.0, 1.0 if n < lit else 0.0, _clock, n + i * 3, a)


# --- view one: who are you tending -----------------------------------------

func _draw_pick() -> void:
	var cx := size.x * 0.5
	Lettering.centred(self, Lettering.title(), cx, 104.0, "The Chapel", 92, Palette.BONE, 12)
	Lettering.centred(self, Lettering.aside(), cx, 146.0, "light a candle for one of them. it stays lit.", 29,
		Color(Palette.BONE, 0.82), 8)
	Lettering.centred(self, Lettering.body(), cx, size.y - 34.0,
		"click one, or esc to go back", 23, Color(Palette.BONE, 0.50), 6)


# --- view two: what can be done for them ------------------------------------

func _draw_tree() -> void:
	var left := _card_rect(0).position.x
	Lettering.write(self, Lettering.title(), Vector2(left - 4.0, 128.0), "What They Could Be", 80, Palette.BONE, 12)
	Lettering.write(self, Lettering.aside(), Vector2(left + 2.0, 178.0), "every one of these is for good", 29,
		Color(Palette.BONE, 0.82), 8)
	for i in _nodes().size():
		_draw_node(i)
	Lettering.write(self, Lettering.body(), Vector2(left + 2.0, size.y - 34.0),
		"click to light one, left or right for somebody else, esc to go back", 23, Color(Palette.BONE, 0.50), 6)


func _draw_node(i: int) -> void:
	var node: Dictionary = _nodes()[i]
	var id := String(node["id"])
	var tier := int(node.get("tier", 1))
	var tcol := _tier_colour(tier)
	var cost := Upgrades.price(node)
	var owned := Profile.owns(_character_id(), id)
	var afford := Profile.gold >= cost
	var hot := _hover == i

	var appear := clampf((_t - 0.10 - float(i) * 0.045) / 0.28, 0.0, 1.0)
	if appear <= 0.0:
		return
	var a := 1.0 - pow(1.0 - appear, 3.0)
	var box := _card_rect(i)
	box.position.x += (1.0 - a) * 44.0
	# An unaffordable one is dimmed, not hidden: you should see what you are
	# saving for.
	var live := owned or afford
	var dim := 1.0 if live else 0.50
	# The moment it is lit: everything goes to gold and settles.
	var flare: float = exp(-(_clock - float(_lit_at[id])) * 2.6) if _lit_at.has(id) else 0.0

	draw_rect(box.grow(6.0), Color(0, 0, 0, 0.45 * a))
	draw_rect(box, Color(0.050, 0.052, 0.088, 0.95 * a))
	var foot := box.position + Vector2(56.0, box.size.y - 22.0)
	if owned or (hot and afford):
		var warm := (0.16 if owned else 0.07) + 0.5 * flare
		var wide := box.size.x * (0.62 + 0.38 * flare)
		draw_polygon(PackedVector2Array([box.position, box.position + Vector2(wide, 0.0),
			box.position + Vector2(wide, box.size.y), box.position + Vector2(0.0, box.size.y)]),
			PackedColorArray([Color(GOLD, warm * a), Color(GOLD, 0.0), Color(GOLD, 0.0), Color(GOLD, warm * a)]))
	draw_rect(box, Color(Hud.LEAD, a), false, 7.0)
	var rim := GOLD if hot and live else Hud.LEAD_WORN
	draw_rect(box.grow(4.0), Color(rim, (0.95 if hot and live else 0.5) * dim * a), false, 2.0 if hot and live else 1.0)

	Candle.draw(self, foot, 5.0, 1.0 + 0.9 * flare if owned else 0.0, _clock, i, a * (1.0 if live else 0.7))

	var p := box.position + Vector2(108.0, 0.0)
	var room := box.size.x - 108.0 - 128.0
	Lettering.write(self, Lettering.title(), p + Vector2(0.0, 52.0), String(node["name"]),
		_fitted(Lettering.title(), String(node["name"]), 38, room), Color(Palette.BONE.lerp(tcol, 0.55), dim * a))
	Lettering.write(self, Lettering.body(), p + Vector2(0.0, 88.0), String(node["desc"]),
		_fitted(Lettering.body(), String(node["desc"]), 25, room + 96.0), Color(Palette.BONE, 0.86 * dim * a))
	var gem := p + Vector2(8.0, 116.0)
	draw_colored_polygon(PackedVector2Array([gem + Vector2(0, -9), gem + Vector2(7, 0), gem + Vector2(0, 9), gem + Vector2(-7, 0)]),
		Color(tcol, dim * a))
	Lettering.write(self, Lettering.aside(), p + Vector2(24.0, 123.0), String(Pacts.TIER_NAMES[tier]).to_lower(), 22,
		Color(tcol, 0.85 * dim * a))

	var right := box.end.x - 24.0
	if owned:
		Lettering.right(self, Lettering.aside(), right, p.y + 50.0, "lit", 30, Color(GOLD, a))
	else:
		var money := GOLD if afford else Color(0.70, 0.66, 0.62)
		Lettering.right(self, Lettering.strong(), right, p.y + 52.0, "%d" % cost, 36, Color(money, dim * a))
		var w := Lettering.width(Lettering.strong(), "%d" % cost, 36)
		draw_texture_rect_region(SpriteAnim.texture_for("res://assets/look/pickups.png"),
			Rect2(right - w - 34.0, p.y + 27.0, 24.0, 24.0), Rect2(0.0, 0.0, 12.0, 12.0), Color(1, 1, 1, dim * a))


static func _tier_colour(tier: int) -> Color:
	match tier:
		3: return Palette.TIER_DAMNED
		2: return Palette.TIER_GRIM
		_: return Palette.TIER_COMMON


static func _fitted(font: Font, msg: String, sz: int, max_w: float) -> int:
	var s := sz
	while s > 12 and Lettering.width(font, msg, s) > max_w:
		s -= 1
	return s
