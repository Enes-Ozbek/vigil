class_name Lettering

# The two hands everything is written in.
#
#   title   Grenze Gotisch. Blackletter, for the things carved over a door: the
#           name of the game, the vigil, whatever has just walked in.
#   body    Grenze. The same letters taught to be read quickly, for everything
#           with a number in it.
#   strong  Grenze, heavier. Numbers over glass.
#   aside   Grenze italic. For when the dark is the one talking.
#
# Both are by Omnibus-Type under the Open Font License; the licences sit next
# to them in assets/fonts. Blackletter in capitals is unreadable, so nothing
# written in `title` is ever shouted: "The Skeleton Knight", never "THE
# SKELETON KNIGHT".

const DIR := "res://assets/fonts/"

static var _cache := {}


static func title() -> Font: return _font("GrenzeGotisch-SemiBold.woff2")
static func body() -> Font: return _font("Grenze-Medium.woff2")
static func strong() -> Font: return _font("Grenze-SemiBold.woff2")
static func aside() -> Font: return _font("Grenze-Italic.woff2")


# See SpriteAnim.clear_cache: only the headless tools ever need it.
static func clear_cache() -> void:
	_cache.clear()


static func _font(file: String) -> Font:
	if not _cache.has(file):
		var f: FontFile = load(DIR + file)
		if f == null:
			return ThemeDB.fallback_font
		# Anything these alphabets lack comes from the engine's own font.
		f.fallbacks = [ThemeDB.fallback_font]
		_cache[file] = f
	return _cache[file]


const ORDINALS := ["", "First", "Second", "Third", "Fourth", "Fifth", "Sixth", "Seventh",
	"Eighth", "Ninth", "Tenth", "Eleventh", "Twelfth", "Thirteenth", "Fourteenth", "Fifteenth"]


static func vigil_name(v: int) -> String:
	return "The %s Vigil" % ORDINALS[v] if v > 0 and v < ORDINALS.size() else "Vigil %d" % v


# --- drawing ----------------------------------------------------------------

static func width(font: Font, msg: String, size: int) -> float:
	return font.get_string_size(msg, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x


# Text over a lit floor needs a dark edge, not a dark box.
static func write(ci: CanvasItem, font: Font, at: Vector2, msg: String, size: int, col: Color,
		edge := 0) -> void:
	if edge > 0:
		ci.draw_string_outline(font, at, msg, HORIZONTAL_ALIGNMENT_LEFT, -1, size, edge,
			Color(0.02, 0.02, 0.035, 0.85 * col.a))
	ci.draw_string(font, at, msg, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


static func centred(ci: CanvasItem, font: Font, cx: float, y: float, msg: String, size: int,
		col: Color, edge := 0) -> void:
	write(ci, font, Vector2(cx - width(font, msg, size) * 0.5, y), msg, size, col, edge)


static func right(ci: CanvasItem, font: Font, x: float, y: float, msg: String, size: int,
		col: Color, edge := 0) -> void:
	write(ci, font, Vector2(x - width(font, msg, size), y), msg, size, col, edge)
