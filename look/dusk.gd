class_name Dusk
extends CanvasLayer

# The dark between one room and the next.
#
# Every way out of a screen goes through fall() and every screen opens with
# lift(), so nothing in the game ever cuts. It keeps working while the tree is
# paused, because one of the ways out is the pause menu.

const INK := Color(0.008, 0.008, 0.020)

var _sheet: ColorRect


func _init() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	_sheet = ColorRect.new()
	_sheet.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_sheet)


# Your eyes getting used to a new room.
static func lift(over: Node, secs := 0.55) -> void:
	var d := Dusk.new()
	d._sheet.color = INK
	d._sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	over.add_child(d)
	var t := d.create_tween()
	t.tween_property(d._sheet, "color:a", 0.0, secs).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_SINE)
	t.tween_callback(d.queue_free)


# The dark comes down, and then whatever was going to happen happens. Asking
# twice does nothing: you can only leave a room once.
static func fall(over: Node, then: Callable, secs := 0.34) -> void:
	if over.has_meta("leaving"):
		return
	over.set_meta("leaving", true)
	var d := Dusk.new()
	d._sheet.color = Color(INK, 0.0)
	d._sheet.mouse_filter = Control.MOUSE_FILTER_STOP
	over.add_child(d)
	var t := d.create_tween()
	t.tween_property(d._sheet, "color:a", 1.0, secs).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	t.tween_callback(then)
