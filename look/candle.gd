class_name Candle

# One candle on its own, for when candles are being counted.
#
# The clusters on the floor are a sheet of painted wax (candles.png). This is
# the same wax a candle at a time, because in the Chapel each one is something
# you did for somebody, and a row of eight with three of them lit has to read as
# "three of eight" before you have read anything.

const WAX := [Color(0.98, 0.91, 0.76), Color(0.90, 0.78, 0.60), Color(0.74, 0.58, 0.44), Color(0.50, 0.37, 0.31)]


# `foot` is the middle of its base, `k` pixels to a texel, `burn` 0 unlit to 1.
static func draw(ci: CanvasItem, foot: Vector2, k: float, burn: float, t: float, which: int,
		alpha := 1.0) -> void:
	var tall := 9 + (which * 5) % 4
	var dull := Color(0.46, 0.47, 0.58) if burn <= 0.0 else Color.WHITE
	for x in 4:
		var c: Color = WAX[x] * dull
		c.a = alpha
		var short := 1 if x == 3 else 0
		ci.draw_rect(Rect2(foot + Vector2(float(x) - 2.0, -float(tall - short)) * k, Vector2(1.0, float(tall - short)) * k), c)
	# one run of wax down the near side, and the plate it has made for itself
	var run := Color(WAX[0] * dull, alpha)
	ci.draw_rect(Rect2(foot + Vector2(-3.0, -float(tall) * 0.7) * k, Vector2(1.0, 3.0 + float(which % 3)) * k), run)
	ci.draw_rect(Rect2(foot + Vector2(-4.0, -1.0) * k, Vector2(8.0, 1.0) * k), Color(WAX[2] * dull, alpha))
	ci.draw_rect(Rect2(foot + Vector2(-0.5, -float(tall) - 2.0) * k, Vector2(1.0, 2.0) * k), Color(0.10, 0.08, 0.09, alpha))
	if burn <= 0.0:
		return
	ci.draw_rect(Rect2(foot + Vector2(-2.0, -float(tall)) * k, Vector2(4.0, 1.0) * k), Color(1.0, 0.90, 0.62, alpha))
	var cell := Vector2(12.0, 18.0)
	var size := cell * k * burn * 0.92
	var f := (int(t * 12.0) + which * 3) % 10
	ci.draw_texture_rect_region(SpriteAnim.texture_for("res://assets/look/flame.png"),
		Rect2(foot + Vector2(0.0, -float(tall) - 0.5) * k - Vector2(size.x * 0.5, size.y), size),
		Rect2(float(f) * cell.x, 0.0, cell.x, cell.y), Color(1.0, 1.0, 1.0, alpha))
