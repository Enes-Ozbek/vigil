extends Control

# The main menu AND the in-game pause menu -- same scene, two modes, so there
# is one settings panel and one visual style rather than two of each.
#
# This is the first part of the project built the way Godot intends: the layout
# lives in menu.tscn and can be dragged around in the editor, the buttons are
# real Control nodes with focus and keyboard navigation for free, and the
# styling comes from one Theme instead of being repeated at every draw call.

enum Mode { MAIN, PAUSE }

@export var mode: Mode = Mode.MAIN

@onready var _buttons: VBoxContainer = $Buttons
@onready var _settings_panel: VBoxContainer = $SettingsPanel
@onready var _backdrop: ColorRect = $Backdrop
@onready var _title: Label = $Title
@onready var _subtitle: Label = $Subtitle
@onready var _stats: HBoxContainer = $Stats

# The run being paused, handed over by main before this is added to the tree.
# Display only -- the pause screen never writes to it. Null on the main menu,
# where there is no run to describe.
var player = null
var vigil := 1

# What is behind the words. On the main menu it is the chapel from the door
# (look/nave.gd); on the pause screen it is the fight you walked away from, and
# only the sheet your numbers are written on.
var _nave: Nave
var _rose: Rose
var _under: Control
# What is written over them: the title, the smaller hand, and the candle that
# burns beside whatever you are about to choose.
var _words: Control
var _dark: ColorRect

var _asides := {}                      # button -> what it says after its name
var _flame := Vector2.ZERO
var _flame_lit := 0.0
var _mouse_was := Vector2.ZERO
var _mouse_rest := 99.0                # seconds since the mouse last moved
var _leaving := false
var _t := 0.0


func _ready() -> void:
	# The pause menu has to keep running while the tree is frozen.
	process_mode = Node.PROCESS_MODE_ALWAYS
	theme = UiTheme.get_theme()

	Settings.load_all()
	Profile.load_all()
	if mode == Mode.MAIN:
		Settings.apply()

	_wire()
	_build_scene()
	_apply_mode()
	_show_settings(false)


func _wire() -> void:
	$Buttons/Resume.pressed.connect(_on_resume)
	$Buttons/Continue.pressed.connect(_on_continue)
	$Buttons/NewVigil.pressed.connect(_on_new_vigil)
	$Buttons/Restart.pressed.connect(_on_restart)
	$Buttons/Chapel.pressed.connect(_on_chapel)
	$Buttons/SettingsBtn.pressed.connect(_show_settings.bind(true))
	$Buttons/MainMenu.pressed.connect(_on_main_menu)
	$Buttons/Quit.pressed.connect(_on_quit)
	$SettingsPanel/Back.pressed.connect(_show_settings.bind(false))

	var fs: CheckButton = $SettingsPanel/Fullscreen
	var vs: CheckButton = $SettingsPanel/VSync
	fs.button_pressed = Settings.fullscreen
	vs.button_pressed = Settings.vsync
	fs.toggled.connect(func(on): Settings.fullscreen = on; Settings.apply_and_save())
	vs.toggled.connect(func(on): Settings.vsync = on; Settings.apply_and_save())

	# Volume is applied live while dragging and only written to disk when the
	# handle is let go -- a config write per slider step would hammer the file.
	var sfx: HSlider = $SettingsPanel/Sfx
	var mus: HSlider = $SettingsPanel/Music
	sfx.value = Settings.sfx_volume
	mus.value = Settings.music_volume
	sfx.value_changed.connect(func(v): Settings.sfx_volume = v; Audio.apply_volumes())
	mus.value_changed.connect(func(v): Settings.music_volume = v; Audio.apply_volumes())
	sfx.drag_ended.connect(func(_c): Settings.save_all())
	mus.drag_ended.connect(func(_c): Settings.save_all())

	# One light, whichever way you are pointing it: whatever the mouse is over
	# is also what enter will press.
	for list in [_buttons, _settings_panel]:
		for c: Control in list.get_children():
			if c.focus_mode != Control.FOCUS_NONE:
				c.mouse_entered.connect(c.grab_focus)


func _apply_mode() -> void:
	var paused := mode == Mode.PAUSE
	$Buttons/Resume.visible = paused
	# Only offered when there is something to continue, and never mid-run --
	# the pause menu already has RESUME for that, and two buttons meaning almost
	# the same thing is how a player ends up abandoning a run by accident.
	var carry := RunSave.summary()
	$Buttons/Continue.visible = not paused and not carry.is_empty()
	if $Buttons/Continue.visible:
		_asides[$Buttons/Continue] = "%s, %s" % [
			carry["character"], Lettering.vigil_name(int(carry["wave"])).to_lower()]
	$Buttons/NewVigil.visible = not paused
	# A run in progress makes starting another an act of abandonment, so say so.
	$Buttons/NewVigil.text = "Begin Anew" if $Buttons/Continue.visible else "Begin the Vigil"
	# The Chapel is a between-runs place; reaching it mid-run would mean
	# abandoning the vigil, which the pause menu already offers separately.
	$Buttons/Chapel.visible = not paused
	_asides[$Buttons/Chapel] = "%d gold to spend" % Profile.gold if Profile.gold > 0 else ""
	$Buttons/Restart.visible = paused
	$Buttons/MainMenu.visible = paused
	$Buttons/Quit.visible = true

	# YOUR MEASURE. Every pact moves a number the player has never been shown --
	# which is how "5% chance to take nothing at all" ends up baffling the person
	# who chose it twice. Pausing is the moment they are already asking.
	_stats.visible = paused and player != null
	if _stats.visible:
		_build_stats()
	if _rose != null:
		_rose.show_vigil(vigil, 0.0)

	if paused:
		_backdrop.color = Color(0.012, 0.012, 0.026, 0.86)
		_subtitle.text = "it is still out there, waiting"
		_subtitle.position.y = 226.0
		_buttons.position.y = 322.0
		_settings_panel.position.y = 322.0
		$Hint.text = "esc to go back to it"
	else:
		_backdrop.color = Color(0.012, 0.012, 0.026)


func _show_settings(on: bool) -> void:
	_settings_panel.visible = on
	_buttons.visible = not on
	if _stats != null:
		_stats.visible = not on and mode == Mode.PAUSE and player != null
	_subtitle.visible = not on
	# Give the keyboard something sensible to start on.
	if on:
		$SettingsPanel/Fullscreen.grab_focus()
	else:
		_first_visible_button()


# What the keyboard starts on.
#
# NOT simply the first visible button. CONTINUE sits above BEGIN in the scene,
# so "first visible" meant pressing Enter on the menu silently resumed an old
# run instead of starting a new one -- which is exactly the wrong default, since
# resuming is the choice you want to make deliberately and starting fresh is the
# one you want to fall into.
func _first_visible_button() -> void:
	for want in ["Resume", "NewVigil", "Chapel"]:
		var b := _buttons.get_node_or_null(want) as Button
		if b != null and b.visible:
			b.grab_focus()
			return
	for b in _buttons.get_children():
		if b is Button and b.visible:
			b.grab_focus()
			return


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("ui_cancel"):
		return
	if _settings_panel.visible:
		_show_settings(false)
	elif mode == Mode.PAUSE:
		_on_resume()
	get_viewport().set_input_as_handled()


# --- actions ---------------------------------------------------------------

func _on_resume() -> void:
	get_tree().paused = false
	queue_free()


func _on_chapel() -> void:
	_leave(func() -> void: get_tree().change_scene_to_file("res://chapel.tscn"))


func _on_continue() -> void:
	_leave(func() -> void:
		RunSave.pending = true
		get_tree().change_scene_to_file("res://main.tscn"))


func _on_new_vigil() -> void:
	# Beginning again throws the old run away. It is already lost the moment a
	# new one saves over it at vigil 1; clearing here just makes that honest.
	_leave(func() -> void:
		RunSave.clear()
		get_tree().paused = false
		get_tree().change_scene_to_file("res://main.tscn"))


func _on_restart() -> void:
	get_tree().paused = false
	get_tree().reload_current_scene()


func _on_main_menu() -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file("res://menu.tscn")


func _on_quit() -> void:
	if _nave != null:
		_nave.wide = 0.0               # it has seen enough of you
	_leave(func() -> void: get_tree().quit())


# The dark comes down before anything changes. Only once, however many times
# somebody clicks.
func _leave(then: Callable) -> void:
	if _leaving:
		return
	_leaving = true
	_dark.mouse_filter = Control.MOUSE_FILTER_STOP
	var fall := create_tween()
	fall.tween_property(_dark, "color:a", 1.0, 0.34).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	fall.tween_callback(then)


# --- the scene, and the words over it ----------------------------------------

func _build_scene() -> void:
	if mode == Mode.MAIN:
		_nave = Nave.new()
		add_child(_nave)
		move_child(_nave, 1)           # index 0 is Backdrop; the text follows
		_nave.setup(Profile.best_vigil, _who_is_standing_there())
	else:
		# The same window, from underneath, with the same thing looking through it.
		_rose = Rose.new()
		_rose.position = Vector2(1270.0, 880.0)
		_rose.radius = 330.0
		_rose.param("opacity", 0.62)
		_rose.param("energy", 0.62)
		_rose.param("unlit", 0.16)
		add_child(_rose)
		move_child(_rose, 1)
		_under = _layer(_draw_sheet)
		move_child(_under, 2)
		# The sheet is drawn around wherever the columns ended up, and a container
		# does not know its own size until it has sorted its children -- which
		# happens after _ready.
		_stats.sort_children.connect(_under.queue_redraw)
	_words = _layer(_draw_words)
	_title.visible = false             # written by hand, in _draw_words
	for l: Label in [_subtitle, $Hint]:
		l.add_theme_font_override("font", Lettering.aside())
	_subtitle.add_theme_color_override("font_color", Color(Palette.BONE, 0.86))
	$Hint.add_theme_color_override("font_color", Color(Palette.BONE, 0.50))

	_dark = ColorRect.new()
	_dark.color = Color(0.012, 0.012, 0.026, 0.0)
	_dark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dark.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_dark)


func _layer(drawer: Callable) -> Control:
	var c := Control.new()
	# It covers the screen, so it must never take a click meant for a button.
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.draw.connect(drawer)
	add_child(c)
	return c


# Whoever you left in there. With nobody waiting, the three of them take turns.
func _who_is_standing_there() -> Dictionary:
	var carry := RunSave.summary()
	for c in Characters.ALL:
		if not carry.is_empty() and String(c["name"]) == String(carry["character"]):
			return c
	return Characters.ALL[Profile.runs % Characters.ALL.size()]


func _process(delta: float) -> void:
	_t += delta
	var on := get_viewport().gui_get_focus_owner()
	if on != null and is_ancestor_of(on):
		var at := on.get_global_rect().position + Vector2(-32.0, on.size.y * 0.5 + 12.0)
		_flame = at if _flame_lit <= 0.0 else _flame.lerp(at, 1.0 - exp(-delta * 22.0))
		_flame_lit = minf(1.0, _flame_lit + delta * 5.0)
	else:
		_flame_lit = 0.0
	_let_it_watch(on, delta)
	_words.queue_redraw()


# It looks at your hand; when your hand is still it looks at what you are about
# to choose. It does not like being asked to let you go.
func _let_it_watch(on: Control, delta: float) -> void:
	var mouse := get_local_mouse_position()
	_mouse_rest = 0.0 if mouse.distance_to(_mouse_was) > 1.0 else _mouse_rest + delta
	_mouse_was = mouse
	var at := mouse if _mouse_rest < 2.5 or on == null else on.get_global_rect().get_center()
	var lid := 0.46 if on == $Buttons/Quit else 1.0
	if _nave != null:
		_nave.watching = at
		if not _leaving:
			_nave.wide = lid
	elif _rose != null:
		_rose.look = _rose.look.lerp((at - _rose.position) / Vector2(620.0, 520.0), 1.0 - exp(-delta * 6.0))
		_rose.eye_open = lerpf(_rose.eye_open, lid * 0.8, 1.0 - exp(-delta * 9.0))


func _draw_words() -> void:
	var title := Lettering.title()
	if mode == Mode.MAIN:
		Lettering.write(_words, title, Vector2(148.0, 238.0), "The Long", 116, Palette.BONE, 14)
		Lettering.write(_words, title, Vector2(138.0, 424.0), "Vigil", 236, Color(1.0, 0.97, 0.90), 18)
	else:
		Lettering.write(_words, title, Vector2(148.0, 206.0),
			"Settings" if _settings_panel.visible else "The Vigil Pauses", 88, Palette.BONE, 12)

	if _buttons.visible:
		for b: Button in _asides:
			if not b.visible or _asides[b] == "":
				continue
			var wide := Lettering.width(title, b.text, b.get_theme_font_size("font_size"))
			Lettering.write(_words, Lettering.aside(), b.get_global_rect().position + Vector2(wide + 20.0, b.size.y * 0.5 + 11.0),
				_asides[b], 27, Color(1.0, 0.86, 0.60, 0.92 if b.has_focus() else 0.55), 6)

	if _flame_lit > 0.0:
		var tall := Vector2(12.0, 18.0) * 2.6 * _flame_lit
		for i in 3:
			_words.draw_circle(_flame + Vector2(0.0, -16.0), (30.0 - 8.0 * float(i)) * _flame_lit, Color(1.0, 0.55, 0.16, 0.055))
		_words.draw_texture_rect_region(SpriteAnim.texture_for("res://assets/look/flame.png"),
			Rect2(_flame - Vector2(tall.x * 0.5, tall.y), tall),
			Rect2(float(int(_t * 12.0) % 10) * 12.0, 0.0, 12.0, 18.0))


# The page your numbers are on: dark glass in lead, one light for each column.
func _draw_sheet() -> void:
	if not _stats.visible:
		return
	var r := _stats.get_rect().grow_individual(38.0, 34.0, 38.0, 40.0)
	_under.draw_rect(r.grow(7.0), Color(0, 0, 0, 0.5))
	_under.draw_rect(r, Color(0.050, 0.052, 0.088, 0.94))
	var cols := _stats.get_children()
	for i in range(1, cols.size()):
		var c: Control = cols[i]
		var x := _stats.position.x + c.position.x - float(_stats.get_theme_constant("separation")) * 0.5
		_under.draw_line(Vector2(x, r.position.y), Vector2(x, r.end.y), Hud.LEAD, 7.0)
		_under.draw_line(Vector2(x - 3.0, r.position.y), Vector2(x - 3.0, r.end.y), Color(Hud.LEAD_WORN, 0.35), 1.0)
	_under.draw_rect(r, Hud.LEAD, false, 9.0)
	_under.draw_rect(r.grow(5.0), Color(Hud.LEAD_WORN, 0.75), false, 1.0)


# --- your measure ------------------------------------------------------------

# Built from Labels rather than a custom _draw, the same way the settings panel
# is: the theme supplies the font and the containers do the alignment, so this
# stays legible if either changes. The arithmetic is all in StatSheet.
func _build_stats() -> void:
	var cols := [$Stats/Col0, $Stats/Col1, $Stats/Col2]
	for c in cols:
		for old in c.get_children():
			c.remove_child(old)
			old.queue_free()
	var sections: Array = StatSheet.sections(player)
	_stats.set_deferred("size", Vector2(_stats.size.x, 0.0))     # as tall as what is on it
	for i in mini(sections.size(), cols.size()):
		cols[i].add_child(_stat_head(String(sections[i]["title"]).capitalize()))
		for row in sections[i]["rows"]:
			cols[i].add_child(_stat_row(row))


func _stat_head(text: String) -> Control:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", Lettering.title())
	l.add_theme_font_size_override("font_size", 34)
	l.add_theme_color_override("font_color", UiTheme.GOLD)
	return l


# key on the left, the number on the right, and where a number needs saying in
# words -- armour especially -- the plain-language form trails it, dimmer.
func _stat_row(row: Dictionary) -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 9)
	var k := Label.new()
	k.text = String(row["k"])
	k.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	k.add_theme_font_size_override("font_size", 23)
	k.modulate = Color(1.0, 1.0, 1.0, 0.66)
	h.add_child(k)
	var v := Label.new()
	v.text = String(row["v"])
	v.add_theme_font_override("font", Lettering.strong())
	v.add_theme_font_size_override("font_size", 24)
	h.add_child(v)
	if String(row["n"]) != "":
		var note := Label.new()
		note.text = String(row["n"])
		note.add_theme_font_override("font", Lettering.aside())
		note.add_theme_font_size_override("font_size", 20)
		note.modulate = Color(1.0, 1.0, 1.0, 0.55)
		h.add_child(note)
	return h
