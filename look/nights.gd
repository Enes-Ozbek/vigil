class_name Nights

# What the room looks like at each hour of the night. Data only.
#
# Fifteen vigils used to be fifteen identical rooms. A run is one night, so the
# light says how far through it you are: it starts at dusk, the moon gets up and
# crosses the windows, the small hours go the colour of dishwater, and the last
# vigil is fought with the sun already in the glass.
#
#   at     the vigil this row is exactly true at; everything between is blended
#   moon   the light that is simply IN the room, and how much of it there is
#   glass  what comes through the windows, and how much
#   lean   where the moon has got to: +1 low in the east, -1 low in the west.
#          Every patch of light on the floor slants by it, so they swing across
#          the room as the night goes on.
#   haze   what the air at the edges of the screen is made of
#
# The levels are not free choices. A lit floor has to land between 20% and 44%
# value (docs/STYLE.md) -- high enough that a near-black creature is a shape on
# it, low enough that every effect in the game can still outshine it.
const HOURS := [
	{"at": 1, "name": "dusk",
		"moon": Color(0.80, 0.56, 0.80), "dim": 0.58,
		"glass": Color(1.00, 0.50, 0.42), "shaft": 0.62, "lean": 1.0,
		"haze": Color(0.120, 0.050, 0.110)},
	{"at": 3, "name": "nightfall",
		"moon": Color(0.52, 0.62, 1.00), "dim": 0.56,
		"glass": Color(0.50, 0.56, 1.00), "shaft": 0.55, "lean": 0.72,
		"haze": Color(0.050, 0.055, 0.130)},
	{"at": 7, "name": "midnight",
		"moon": Color(0.42, 0.56, 1.00), "dim": 0.54,
		"glass": Color(0.56, 0.80, 1.00), "shaft": 0.85, "lean": 0.12,
		"haze": Color(0.030, 0.045, 0.120)},
	{"at": 9, "name": "the witching hour",
		"moon": Color(0.56, 0.46, 1.00), "dim": 0.52,
		"glass": Color(0.72, 0.52, 1.00), "shaft": 0.60, "lean": -0.15,
		"haze": Color(0.060, 0.025, 0.120)},
	{"at": 12, "name": "the small hours",
		"moon": Color(0.52, 0.78, 0.86), "dim": 0.52,
		"glass": Color(0.60, 0.92, 0.92), "shaft": 0.42, "lean": -0.55,
		"haze": Color(0.030, 0.070, 0.080)},
	{"at": 14, "name": "false dawn",
		"moon": Color(0.82, 0.62, 0.86), "dim": 0.56,
		"glass": Color(1.00, 0.58, 0.60), "shaft": 0.60, "lean": -0.85,
		"haze": Color(0.110, 0.045, 0.080)},
	{"at": 15, "name": "first light",
		"moon": Color(0.80, 0.72, 0.84), "dim": 0.52,
		"glass": Color(1.00, 0.78, 0.40), "shaft": 1.05, "lean": -1.0,
		"haze": Color(0.120, 0.070, 0.050)},
]

# Weather, laid over the hour. Some vigils are not like the others, and the room
# knows before you do.
#
#   blood   something with a name is in here with you
#   horde   there are so many of them that the air is thick with it
#   alone   there are very few of them, and you can see every one
const MOODS := {
	"blood": {"moon": Color(0.80, 0.42, 0.62), "dim": 0.50, "glass": Color(1.00, 0.18, 0.24),
		"shaft": 0.95, "haze": Color(0.130, 0.012, 0.045), "fog": 0.25},
	"horde": {"moon": Color(0.70, 0.66, 0.74), "dim": 0.50, "glass": Color(0.72, 0.66, 0.80),
		"shaft": 0.30, "haze": Color(0.095, 0.085, 0.115), "fog": 1.00},
	"alone": {"moon": Color(0.62, 0.80, 1.00), "dim": 0.40, "glass": Color(0.78, 0.94, 1.00),
		"shaft": 1.35, "haze": Color(0.008, 0.014, 0.036), "fog": 0.10},
}

# One pane of the rose for every vigil held, coldest first. By the end of a run
# the middle of the floor has gone from the bottom of a well to a sunrise.
const PANES: Array[Color] = [
	Color(0.150, 0.330, 0.800), Color(0.170, 0.440, 0.900), Color(0.220, 0.600, 0.950),
	Color(0.270, 0.440, 0.950), Color(0.340, 0.310, 0.900), Color(0.470, 0.280, 0.900),
	Color(0.610, 0.250, 0.860), Color(0.730, 0.220, 0.740), Color(0.810, 0.180, 0.560),
	Color(0.860, 0.170, 0.360), Color(0.880, 0.210, 0.200), Color(0.930, 0.370, 0.150),
	Color(0.960, 0.540, 0.130), Color(0.980, 0.720, 0.220), Color(1.000, 0.910, 0.640),
]


# The hour at a vigil, blended. Vigils past the last row stay at the last row.
static func hour(vigil: float) -> Dictionary:
	var a: Dictionary = HOURS[0]
	for b in HOURS:
		if float(b["at"]) >= vigil:
			var span := float(b["at"]) - float(a["at"])
			var t := 0.0 if span <= 0.0 else clampf((vigil - float(a["at"])) / span, 0.0, 1.0)
			return {
				"name": a["name"] if t < 0.5 else b["name"],
				"moon": (a["moon"] as Color).lerp(b["moon"], t),
				"dim": lerpf(a["dim"], b["dim"], t),
				"glass": (a["glass"] as Color).lerp(b["glass"], t),
				"shaft": lerpf(a["shaft"], b["shaft"], t),
				"lean": lerpf(a["lean"], b["lean"], t),
				"haze": (a["haze"] as Color).lerp(b["haze"], t),
				"fog": 0.0,
			}
		a = b
	var last := a.duplicate()
	last["fog"] = 0.0
	return last


# An hour with a mood over it. `k` is how much of the mood has arrived.
static func under(h: Dictionary, mood: String, k: float) -> Dictionary:
	var m: Dictionary = MOODS[mood]
	for key in m:
		h[key] = (h[key] as Color).lerp(m[key], k) if h[key] is Color else lerpf(h[key], m[key], k)
	return h


static func pane(vigil: int) -> Color:
	return PANES[clampi(vigil - 1, 0, PANES.size() - 1)]
