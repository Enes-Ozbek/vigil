class_name UiTheme

# One Theme for every Control in the game.
#
# This is the point of using Control nodes instead of draw_string: styling is
# declared once here and every button, label and checkbox picks it up. The
# lettering is look/lettering.gd's and the glass is the HUD's, so a menu is
# written in the same hand as the game it is on top of.
#
# There are no boxes. A choice is a line of blackletter; the one you are on is
# lit, and menu.gd burns a candle beside it.

const GOLD := Color(1.00, 0.80, 0.40)
const EDGE := Color(0.02, 0.02, 0.035, 0.85)      # the dark round every letter

static var _cached: Theme = null


static func get_theme() -> Theme:
	if _cached != null:
		return _cached

	var t := Theme.new()
	t.default_font = Lettering.body()
	t.default_font_size = 26

	for state in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
		t.set_stylebox(state, "Button", _room(4.0))
		t.set_stylebox(state, "CheckButton", _room(6.0))
	t.set_font("font", "Button", Lettering.title())
	t.set_font_size("font_size", "Button", 46)
	t.set_font("font", "CheckButton", Lettering.body())
	t.set_font_size("font_size", "CheckButton", 30)
	for kind in ["Button", "CheckButton"]:
		t.set_color("font_color", kind, Color(Palette.BONE, 0.74))
		t.set_color("font_hover_color", kind, GOLD)
		t.set_color("font_focus_color", kind, GOLD)
		t.set_color("font_pressed_color", kind, Color(1.0, 0.95, 0.80))
		t.set_color("font_hover_pressed_color", kind, GOLD)
		t.set_color("font_disabled_color", kind, Palette.ASH_DIM)
		t.set_color("font_outline_color", kind, EDGE)
		t.set_constant("outline_size", kind, 8)

	t.set_color("font_color", "Label", Palette.BONE)
	t.set_color("font_outline_color", "Label", EDGE)
	t.set_constant("outline_size", "Label", 6)
	t.set_font_size("font_size", "Label", 26)

	# A switch is a little window with a light on behind it, or not.
	for icon in ["checked", "checked_disabled", "checked_mirrored", "checked_disabled_mirrored"]:
		t.set_icon(icon, "CheckButton", _window(true))
	for icon in ["unchecked", "unchecked_disabled", "unchecked_mirrored", "unchecked_disabled_mirrored"]:
		t.set_icon(icon, "CheckButton", _window(false))

	# A slider is a bar of the same glass your life is kept in.
	t.set_stylebox("slider", "HSlider", _bar(Hud.DARK_GLASS))
	t.set_stylebox("grabber_area", "HSlider", _bar(Hud.EMBER[1]))
	t.set_stylebox("grabber_area_highlight", "HSlider", _bar(Hud.EMBER[2]))
	t.set_icon("grabber", "HSlider", _lozenge(Hud.EMBER[2]))
	t.set_icon("grabber_highlight", "HSlider", _lozenge(Hud.EMBER[3]))
	t.set_icon("grabber_disabled", "HSlider", _lozenge(Palette.ASH_DIM))

	_cached = t
	return t


static func _room(above: float) -> StyleBox:
	var sb := StyleBoxEmpty.new()
	sb.content_margin_top = above
	sb.content_margin_bottom = above
	return sb


static func _bar(fill: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill
	sb.border_color = Hud.LEAD
	sb.set_border_width_all(3)
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	return sb


# Drawn here rather than shipped as files: they are twenty pixels of lead and a
# colour, and they have to be the HUD's colours.
static func _lozenge(glass: Color) -> ImageTexture:
	var half := Vector2(11.0, 15.0)
	return _paint(Vector2i(26, 34), func(p: Vector2) -> Color:
		var d := 1.0 - (absf(p.x) / half.x + absf(p.y) / half.y)
		if d < 0.0:
			return Color(0, 0, 0, 0)
		if d < 0.24:
			return Hud.LEAD
		return glass.lightened(0.45 * clampf(-p.y / half.y + 0.25, 0.0, 1.0)))


static func _window(on: bool) -> ImageTexture:
	return _paint(Vector2i(34, 46), func(p: Vector2) -> Color:
		var w := 14.0
		var q := Vector2(absf(p.x), p.y + 4.0)
		var d := w - q.x if q.y > 0.0 else 2.0 * w - Vector2(q.x + w, q.y).length()
		d = minf(d, 20.0 - p.y)
		if d < 0.0:
			return Color(0, 0, 0, 0)
		if d < 1.5:
			return Hud.LEAD_WORN
		if d < 4.0:
			return Hud.LEAD
		if absf(absf(p.x) + absf(p.y - 4.0) * 0.8 - 9.0) < 1.0:
			return Hud.LEAD
		if not on:
			return Color(0.10, 0.10, 0.16)
		var near := clampf(1.0 - Vector2(p.x, p.y - 4.0).length() / 22.0, 0.0, 1.0)
		return (Hud.EMBER[1] as Color).lerp(Hud.EMBER[3], near))


static func _paint(size: Vector2i, at: Callable) -> ImageTexture:
	var img := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	var mid := Vector2(size) * 0.5 - Vector2(0.5, 0.5)
	for y in size.y:
		for x in size.x:
			img.set_pixel(x, y, at.call(Vector2(x, y) - mid))
	return ImageTexture.create_from_image(img)
