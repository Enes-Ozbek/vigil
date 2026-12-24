# Style: Leadlight

How the game looks, and the rules that keep it looking like one game. The first
half is the art direction. The second half is how to add something to it.

**The idea in one line: a stained-glass window at night, seen from inside.**

A run is one night in a ruined chapel. A leaded window is black shapes with
colour only where light gets through, and that is already what this game is
made of: the creatures are near-black silhouettes, and nearly everything else
is magic. So the whole look follows from one rule. **Everything is either lead
or light.** Lead is dark, still and matt. Light is coloured, moving and
temporary. Nothing is in between, and nothing is decorated for its own sake.

![The style in one picture: yours have a light heart and theirs a dark one, with and without colour; and the same spot on the floor through the night](screenshots/style.png)

The method comes from Riot's public *League of Legends VFX Style Guide*:
gameplay first, then theme, then surprise. What we took from it and where we
left it is at the end.

---

## 1. Three lights, three meanings

| Light | Means | Where |
|---|---|---|
| **Candle gold** | you, and what helps you | your lamp, your health, chests, coins, dawn, menu focus |
| **Moon indigo** | the room | the ambient light, the windows, the haze at the edges |
| **Ruby** | what hurts you | enemy magic, blows, the boss, the glass at the edge of the screen |

Two exceptions, both on purpose: **soul motes are green-gold**, because a pickup
must never be mistaken for either side, and each character's own magic has its
own colour (ember, moonstone, jade), because that is who you chose.

Your lamp *is* your health. It shrinks as you are hurt and goes out when you
die, so how much trouble you are in is on the floor around your feet as well as
in the corner of the screen.

## 2. Whose is it? Look at the heart

Colour alone is not enough. A lot of people cannot separate red from orange,
and in a crowd nobody can. So the difference is in the **value**:

- **Yours have a light heart.** Dark rim, burning middle.
- **Theirs have a dark heart.** Burning rim, black middle.

It still works with the colour turned off. It is also free: a brush says what
shape a thing is, a **ramp** says what it is made of, and the ramp decides which
way round the light goes. Choosing a ramp *is* choosing a side.

| Ramp | Side | Used for |
|---|---|---|
| `EMBER` | yours | the Necromancer's Cinder, the Poacher's Spite |
| `MOONSTONE` | yours | the Vessel |
| `WAIL` | yours | the Poacher |
| `GRAVE`, `BONE` | yours | the Bound Skull |
| `SOUL` | yours | motes, levelling up |
| `GOLD`, `DAWN` | yours | coins, chests, dawn, coming back |
| `RUBY` | theirs | every enemy bolt, blow and warning; your blood |
| `AMETHYST` | theirs | what comes out of the bats and the NightBorne |
| `SMOKE`, `LEAD`, `STONE`, `BLOOD`, `MOSS` | nobody's | matter: it gives no light, the room has to light it |

The bars on the HUD follow the same rule. Yours climb toward light, the boss's
sinks into dark.

## 3. How bright is anything allowed to be

The creatures are nearly black. If the floor is nearly black too, they are not
frightening, they are missing. So the floor is **not** black: it sits in a
narrow middle band, dark things are shapes on it, and magic is brighter than all
of it.

| Layer | Value | Saturation |
|---|---|---|
| Room | 10 to 44% | 20 to 60% |
| Creatures | 3 to 57% | low, except eyes and blades |
| Effects | the full range, brightest at the heart | the most saturated thing on screen |
| HUD and words | 85 to 100%, or a dark well behind them | gold only for what is yours |

Measured on real frames, the floor's middle value is 19 to 26% in every vigil
and its brightest tenth is 36 to 43%. If you change `nights.gd`, keep it there.

Two rules hold the bottom end up. An enemy's edge catches the nearest light and
never goes below a minimum, so **a bright edge means alive**; a dying one loses
its edge at once. And lights *take over* from each other rather than add up
(`light.gdshader`), so ten spells landing on one slab stay a colour instead of
burning a white hole in the floor.

## 4. How big a deal is it?

An effect is as loud as the event is important, not as loud as it is pretty.
Every event picks a tier in `Vfx.LOUD`, and the tier decides how far its light
carries, how hard, and for how long.

| Tier | Light reaches | Lasts | Events |
|---|---|---|---|
| `WHISPER` | 44 | 0.17 s | a mote, a coin |
| `TAP` | 86 | 0.20 s | letting go of a bolt, a cut, an arrow, a small death |
| `HIT` | 136 | 0.28 s | a spell landing, being hurt |
| `HEAVY` | 240 | 0.42 s | Moonfall, a critical, a boss's blow, a chest, a level |
| `GREAT` | 480 | 0.90 s | a boss arriving or falling, dawn, coming back |

If it happens eight times a second it is a `WHISPER` or a `TAP`, however much
damage it does. That is the rule that keeps vigil 15 from being a strobe light.

## 5. Where does it hurt?

- **Anything with an area draws a ring on the floor at the exact radius
  `main.gd` uses.** Not roughly. The ring's outer edge is the edge.
- **Anything about to hurt you warns first**, on the floor, in ruby, and the
  warning fills as it comes. It closes on the frame the blow lands.
- **Enemies gather inward** before they throw. Nothing of yours ever moves
  inward, so the motion says "threat" before the colour does.

## 6. You can always find yourself

The middle of your own explosion is exactly where you are standing, so without
help the best moments are the worst ones to play.

- **You have a thin gold edge all the way round, and nobody else does.**
  Everyone else is lit from one side, by whatever is nearest. In a church window
  the saint is the one with the halo. It dims as you are hurt, like your lamp.
- You are drawn above the crowd.
- Strokes of **your** effects fade out where they would cover your body
  (`you` in `paint.gdshader`). Fire rings you; it does not hide you.
- **Their** magic is never faded. If something is landing on you, you see it.
- Being hurt leaves one claw mark at a time. The rest of the news is at the
  edge of the screen: ruby glass comes in from the frame, and when you are
  nearly dead it beats like a heart.

## 7. How things move

- **A breath in, the thing itself, and then it leaves.** Something big holds its
  breath first (`later()`): a boss pulls all its light in before it goes off.
- **Nothing moves at a constant speed.** Fast at first, then settling.
- **Mostly over in its first third.** What is left is dimmer, slower and
  smaller, and smoke is always behind light, never in front of it.
- An effect breaks into **glass**, not into dots: shards with straight edges,
  then soft smoke. Hard then soft.

## 8. One pixel grid

Sprites are drawn at two screen pixels to one of theirs. Everything else lands
on that same grid: strokes, rings, light on stone, the window. An effect can
turn and stretch however it likes and still look drawn by whoever drew the
sprites. Only words and the frames around them are smooth.

## 9. One night, fifteen vigils

Every vigil used to be the same room. Now it is the same room later
(`look/nights.gd`):

| Vigils | Hour | Light |
|---|---|---|
| 1 | dusk | rose and plum, windows still warm |
| 3 | nightfall | indigo |
| 7 | midnight | cold blue, the moon overhead |
| 9 | the witching hour | violet |
| 12 | the small hours | grey-green, everything tired |
| 14 | false dawn | pink where there should not be any |
| 15 | first light | gold in the glass |

The light from the windows leans east at first and west by the end, so it swings
across the floor over the run. On top of the hour there can be a **mood**: `blood`
when a boss is in the room (the candles go out and burn low), `horde` (fog),
`alone` for an elite (stark and cold).

## 10. The rose

One window, fifteen panes, one for every vigil held. It is the only ornament in
the game and it always means the same thing: how much of the night is behind
you.

- In the middle of the arena floor, throwing its colours on whoever stands there.
- The clock at the top of the screen. The pane you are fighting for fills.
- Behind the tally, where the pane you have just won lights up.
- Behind the pacts, where the eye in the middle watches what you are about to take.
- On the death screen, where the panes go out one at a time, newest first.
- The whole main menu. A pane is lit for every vigil you have **ever** held,
  counted out as the menu opens. All fifteen is a sunrise.

There is something behind the glass. It is never explained and it only ever
watches.

## 11. Words

Four hands, all from one family (`look/lettering.gd`):

| Hand | For |
|---|---|
| **title**, Grenze Gotisch | names carved over a door: the game, a vigil, a boss |
| **body**, Grenze | anything you have to read quickly |
| **strong**, Grenze SemiBold | numbers |
| **aside**, Grenze Italic | when the dark is the one talking |

Blackletter in capitals is unreadable, so nothing in `title` is ever shouted:
"The Skeleton Knight", never "THE SKELETON KNIGHT". Buttons say what they do in
sentence case. Asides are lower case, short, and never needed to play.

---

# Adding something

## A bolt

In `characters.gd` give it a name for its look:

```gdscript
"fx": "cinder",
```

Then in `look/vfx.gd`: a row in `SHOTS` (what it is made of, how loud), a row in
`SIGNS` (its mark on the HUD), and an arm in `_draw_shot` for how it flies and
in `strike` for how it lands. Until those exist it is drawn with its plain
sprite, so a weapon can be playable long before it is beautiful.

## An effect

Write one function in the top half of `look/vfx.gd`, named after what happened,
and call it from the place in `main.gd` where it happens. Build it out of these:

| Tool | Makes |
|---|---|
| `flash(at, Tier.HIT, Ramp.EMBER)` | light on the room. Start here. |
| `ring(at, from, to, ramp, life, width)` | a circle on the floor, exact to the pixel |
| `bit(Brush.STAR, ramp, at, life, big, big_end)` | one stroke in the air |
| `splinters(at, dir, ramp, n, speed, big)` | broken glass |
| `sparks(...)`, `smoke(...)`, `rays(...)`, `pillar(...)` | what they say |
| `mark(Brush.SCORCH, Ramp.LEAD, at, big, life)` | something left on the stone |
| `later(thing, seconds)` | hold its breath first |

```gdscript
# A bell being struck: one clear ring, a little dust off the stone.
func bell(at: Vector2, radius: float) -> void:
	flash(at, Tier.HIT, Ramp.GOLD)
	ring(at, radius * 0.4, radius, Ramp.GOLD, 0.5, 8.0)
	smoke(at, 3, 10.0, 0.6)
```

Before you call it done, ask it five things:

1. Whose is it, with the colour turned off?
2. Is it louder than something more important?
3. Does the ring match the number in `main.gd`?
4. Is it mostly gone in the first third?
5. Can you still find yourself, with forty enemies on screen?

## A creature

Nothing to do. Anything drawn through `Look.dress()` is lit by the room and gets
its edge. If its art has pure white in it that is meant to be **light** (a sword
stroke, a spell), add it to `WHITE_IS` in `look/look.gd` and say whose light it
is. To change what comes out of it when it dies, add it to `FLESH` in `vfx.gd`.

## A mood

A row in `MOODS` in `look/nights.gd`. Say only what is different from the hour.

## A screen

Everything between fights is the same place: the room goes dark and the rose is
left. Say where the window hangs in `look/curtain.gd`, write over it from
`main.gd`, and use `Dusk.fall()` to leave and `Dusk.lift()` to arrive, so
nothing ever cuts.

---

# Where things live

| File | What it is |
|---|---|
| `look/look.gd` | the front door. `main.gd` tells it what happened and it does the rest. |
| `look/vfx.gd` | every effect |
| `look/nights.gd` | every colour the room can be. Data only. |
| `look/light_field.gd` | the lighting: one small picture of where the light is, redrawn every frame |
| `look/chapel.gdshader` | the floor, relit by that picture |
| `look/creature.gdshader` | anything that stands on the floor |
| `look/paint.gdshader`, `ring.gdshader` | strokes in the air, circles on the floor |
| `look/veil.gdshader` | the dark at the edges, and the ruby glass |
| `look/rose.gd` | the window |
| `look/curtain.gd` | what is behind every screen that is not the fight |
| `look/hud.gd` | what you need while fighting |
| `look/nave.gd` | the main menu |
| `look/lancet.gd`, `candle.gd` | the character windows and the Chapel's candles |
| `look/lettering.gd`, `ui_theme.gd` | words, buttons, sliders |
| `look/dusk.gd` | the fade between screens |

`look/` only ever **reads** the run. No number that decides a fight is written
from in there, so you can break the look without breaking the game.

The art it uses is in `assets/look/` and is made by scripts, not by hand. See
[ASSETS.md](ASSETS.md).

---

# What came from Riot, and what did not

**Taken:** clarity before beauty; a value range for every layer; the brightest
point at the centre of the magic; loudness by importance; areas shown at their
true size on the ground; anticipation, impact, dissipation; one readable main
shape with quieter ones behind it; colour by allegiance.

**Changed:** their effects are painterly and smooth and ours sit on a pixel
grid. They keep dark centres rare; here a dark centre *is* the enemy's
signature, because we have one enemy side and need it to read in greyscale.
They light effects against a bright map; our map is dark, so the floor had to be
lifted before any effect could be judged.
