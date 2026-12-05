class_name Tutorial
extends Node
## The tutorial (docs/TUTORIAL.md): Sir Guillaume walks a new player through seven
## short chapters over three scripted waves. It runs a list of steps:
##   say   — a line with a Continue button (pauses the game during a wave)
##   brief — a line shown for a few seconds, nothing to press, no pause
##   task  — a line that stays up until its `done` test passes (or Skip)
##   wait  — nothing shown until its `done` test passes
##   do    — a setup action (give cards, stack the draw pile, open the treasury)
## Each step belongs to a stage of the game: 0 the first build phase, 1 wave 1, 2 the
## build phase after it, ... 6 after the last wave. When the game moves on (the player
## starts a wave early, or a wave ends) the steps left behind are skipped, except `do`
## steps, which always run. Rails are loose: a step points at one thing and waits for
## it; nothing else is locked.

const NARRATOR := "Sir Guillaume"
## Castles can't drop below this share of their HP while the tutorial runs.
const CASTLE_FLOOR := 0.1
## Who rides out from the keep if you have no soldiers when a wave starts.
const HOUSEHOLD := [Balance.UnitType.LIGHT, Balance.UnitType.LIGHT, Balance.UnitType.HEAVY, Balance.UnitType.KNIGHT]
## Land you can hold yourself until chapter 5 (so chapter 3 runs into the limit).
const EARLY_LAND_CAP := 4
const LAST_WAVE := 3
const BRIEF_SECONDS := 6.0
## How close (in hexes) an enemy must be to a lord's land to count as "at Cedric's land".
const NEAR_LORD_HEXES := 1

var game: Game
var active := true
## 0 = the normal limit.
var land_cap := EARLY_LAND_CAP

var _steps: Array[Dictionary] = []
var _index := 0
## The step on screen has been dismissed (Continue / Skip) or a brief has run out.
var _dismissed := false
var _brief_left := BRIEF_SECONDS
var _paused_by_me := false
## Tiles explored when a step started counting, for "place two land cards".
var _tiles_mark := 0
var _ended := false


func _ready() -> void:
	# Keeps running while the game is paused for a line.
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_steps()


## The deck for the tutorial: no calamities (one is put on top in chapter 6) and no
## Cedric (he's dealt in chapter 3). The opening hand is Plains, Woods and Hills.
func setup_deck() -> void:
	var d := game.deck
	var keep: Array[Card] = []
	for c in d.draw_pile:
		if c.kind == Card.Kind.CALAMITY or (c.kind == Card.Kind.CHARACTER and c.character_name == "Cedric"):
			continue
		keep.append(c)
	d.draw_pile = keep
	d.hand.clear()
	for t in [Terrain.Type.PLAINS, Terrain.Type.WOODS, Terrain.Type.HILLS]:
		d.hand.append(Card.land(t))


## Scripted waves: {direction: [unit types]}. Empty = the normal roll.
func wave_composition(wave: int) -> Dictionary:
	var L := Balance.UnitType.LIGHT
	var H := Balance.UnitType.HEAVY
	var K := Balance.UnitType.KNIGHT
	match wave:
		1:
			return {"N": [L, L, L]}
		2:
			var dirs := _wave2_directions()
			return {dirs[0]: [L, L, H], dirs[1]: [L, L, H]}
		3:
			var dirs: Array = ["N", "E", "S", "W"]
			var lord_dir := _lord_direction()
			# The three sides: Cedric's, and the two that aren't straight across from it.
			if lord_dir != "":
				dirs.erase(_opposite(lord_dir))
			else:
				dirs.erase("S")
			var out := {}
			for d in dirs:
				out[d] = [L, L, H, L, K, H, L] if d != lord_dir else [L, H, L, H, K]
			return out
	return {}


## Wave 2 comes from Cedric's side and from the side with most of your own land.
func _wave2_directions() -> Array:
	var lord_dir := _lord_direction()
	var mine := Vector2.ZERO
	for h in game.hex_map.tiles_owned_by(HexMap.PLAYER):
		if h != HexMap.HOME:
			mine += game.hex_map.hex_center(h)
	var my_dir := _direction_of(mine) if mine != Vector2.ZERO else "N"
	if lord_dir == "":
		return [my_dir, _opposite(my_dir)]
	if my_dir == lord_dir:
		my_dir = _opposite(lord_dir)
	return [lord_dir, my_dir]


func _lord_direction() -> String:
	var lord := _first_lord()
	if lord == null or lord.castle == null:
		return ""
	return _direction_of(lord.castle.position)


static func _direction_of(v: Vector2) -> String:
	var best := "N"
	var best_d := INF
	for d in Waves.DIRECTIONS:
		var diff := absf(angle_difference(deg_to_rad(Waves.DIRECTIONS[d]), v.angle()))
		if diff < best_d:
			best_d = diff
			best = d
	return best


static func _opposite(d: String) -> String:
	return {"N": "S", "S": "N", "E": "W", "W": "E"}[d]


# --- Running the steps -------------------------------------------------------

## Where the game is: 0 first build phase, 1 wave 1, 2 build after wave 1, ... 6 done.
func stage() -> int:
	if game.wave >= LAST_WAVE and game.phase != Game.Phase.WAVE:
		return 2 * LAST_WAVE
	if game.phase == Game.Phase.WAVE:
		return 2 * game.wave - 1
	return 2 * game.wave


func _process(delta: float) -> void:
	if not active or game.hud.is_paused():
		return
	var s := stage()
	var guard := 0
	while _index < _steps.size() and guard < 100:
		guard += 1
		var step: Dictionary = _steps[_index]
		if step["stage"] > s:
			break
		var kind: String = step["kind"]
		if kind == "do":
			step["run"].call()
			_next()
			continue
		if step["stage"] < s:
			_next()
			continue
		var finished := false
		match kind:
			"say":
				finished = _dismissed
			"brief":
				_brief_left -= delta
				finished = _dismissed or _brief_left <= 0.0
			"task", "wait":
				finished = _dismissed or (step["done"] as Callable).call()
		if not finished:
			break
		_next()
	_hold_pause()
	game.hud.show_narrator(current_text(), current_kind())


func _next() -> void:
	_index += 1
	_dismissed = false
	_brief_left = BRIEF_SECONDS


## A line is up mid-wave: hold the game still until it's read.
func _hold_pause() -> void:
	var want := current_kind() == "say" and game.phase == Game.Phase.WAVE
	if want and not get_tree().paused:
		get_tree().paused = true
		_paused_by_me = true
	elif not want and _paused_by_me:
		_paused_by_me = false
		if not game.hud.is_paused():
			get_tree().paused = false


func _current() -> Dictionary:
	if not active or _index >= _steps.size():
		return {}
	var step: Dictionary = _steps[_index]
	if step["stage"] != stage() or step["kind"] == "wait" or step["kind"] == "do":
		return {}
	return step


## The narrator's line now ("" = nothing on screen).
func current_text() -> String:
	var step := _current()
	return step.get("text", "")


## "say", "brief", "task", or "" when nothing is shown.
func current_kind() -> String:
	return _current().get("kind", "")


## What to point at now: {"hexes": [...], "ui": [...], "card": Callable(Card)->bool,
## "action": ActionButton.Icon, "stance": Unit.Stance}. Any key may be missing.
func current_mark() -> Dictionary:
	var step := _current()
	if step.is_empty() or not step.has("mark"):
		return {}
	return (step["mark"] as Callable).call()


## Continue (on a line) or Skip (on a task).
func dismiss() -> void:
	_dismissed = true


## Skip tutorial, or Keep playing at the end: the guide goes, the normal rules come back
## (the build timer, the land limit, calamities in the deck, rolled waves).
func finish() -> void:
	if not active:
		return
	active = false
	land_cap = 0
	if _paused_by_me:
		_paused_by_me = false
		get_tree().paused = false
	for id in Balance.CALAMITIES:
		for i in Balance.CALAMITIES[id]["count"]:
			game.deck.draw_pile.append(Card.of_kind(Card.Kind.CALAMITY, id))
	game.deck.draw_pile.shuffle()
	game.build_time_left = Balance.BUILD_PHASE_SECONDS
	game.hud.show_narrator("", "")
	game.state_changed.emit()


# --- Helpers for the steps ---------------------------------------------------

func _first_lord() -> Lord:
	for l in game.lords.values():
		return l
	return null


func _give(cards: Array) -> void:
	for c in cards:
		game.deck.hand.append(c)
	game.state_changed.emit()


## Puts cards on top of the draw pile; the first in the list is drawn first.
func _stack(cards: Array) -> void:
	for i in range(cards.size() - 1, -1, -1):
		game.deck.draw_pile.append(cards[i])


func _offer_draws(n: int) -> void:
	game.free_draws = maxi(game.free_draws, n)
	game.state_changed.emit()


func _count(key: String) -> int:
	return game.tally.get(key, 0)


func _land_in_hand() -> bool:
	for c in game.deck.hand:
		if c.kind == Card.Kind.LAND:
			return true
	return false


static func _is_land(t: int) -> Callable:
	return func(c: Card) -> bool: return c.kind == Card.Kind.LAND and c.terrain == t


static func _is_effect(id: String) -> Callable:
	return func(c: Card) -> bool: return c.effect_id == id


## Open hexes a land card could go on, within `max_d` of home (or anywhere).
func _placeable(max_d := 99, min_d := 0) -> Array:
	var out: Array = []
	for h in HexCoord.in_radius(HexMap.HOME, mini(max_d, game.hex_map.map_radius)):
		var d := HexCoord.distance(HexMap.HOME, h)
		if d >= min_d and game.hex_map.can_place(h):
			out.append(h)
	return out


func _unowned(terrain := -1) -> Array:
	var out: Array = []
	for h in game.hex_map.tiles:
		if game.hex_map.owner_of(h) != HexMap.NO_OWNER:
			continue
		if terrain >= 0 and game.hex_map.terrain_at(h) != terrain:
			continue
		if terrain < 0 and not Terrain.is_passable(game.hex_map.terrain_at(h)):
			continue
		out.append(h)
	return out


func _mine_without_castle(terrain := -1) -> Array:
	var out: Array = []
	for h in game.hex_map.tiles_owned_by(HexMap.PLAYER):
		if game.castle_at(h) != null or not Terrain.is_passable(game.hex_map.terrain_at(h)):
			continue
		if terrain >= 0 and game.hex_map.terrain_at(h) != terrain:
			continue
		out.append(h)
	return out


## Where a second castle should go: your unimproved, un-upgraded land, the farther out
## the better.
func _castle_sites() -> Array:
	var best: Array = []
	var best_d := -1
	for h in _mine_without_castle():
		if game.improvements.has(h) or game.hex_map.level_of(h) > 1:
			continue
		var d := HexCoord.distance(HexMap.HOME, h)
		if d > best_d:
			best_d = d
			best = [h]
		elif d == best_d:
			best.append(h)
	return best


func _grant_sites() -> Array:
	var out: Array = []
	for h in _unowned():
		if not game.grantable_lords(h).is_empty():
			out.append(h)
	return out


## Where Cedric can be seated; places with unowned land beside them (to grant him
## next) come first, and are the only ones shown if there are any.
func _seat_sites() -> Array:
	var all: Array = []
	var roomy: Array = []
	for h in _unowned():
		if not game.can_seat_lord(h):
			continue
		all.append(h)
		for n in HexCoord.neighbors(h):
			var open: bool = game.hex_map.is_placed(n) and game.hex_map.owner_of(n) == HexMap.NO_OWNER
			if open and Terrain.is_passable(game.hex_map.terrain_at(n)):
				roomy.append(h)
				break
	return roomy if not roomy.is_empty() else all


## Open hexes touching a lord's land, for a land card to grant him.
func _beside_lord() -> Array:
	var lord := _first_lord()
	var out: Array = []
	if lord == null:
		return out
	for h in _placeable():
		for n in HexCoord.neighbors(h):
			if game.hex_map.owner_of(n) == lord.id:
				out.append(h)
				break
	return out


func _any_spotted() -> bool:
	for e in game.enemies():
		if e.spotted:
			return true
	return false


func _enemy_near_lord_land() -> bool:
	var lord := _first_lord()
	if lord == null:
		return false
	for e in game.enemies():
		if e.spotted and game.hex_map.near_land_of(game.hex_map.hex_at(e.position), lord.id, NEAR_LORD_HEXES):
			return true
	return false


func _player_selected() -> bool:
	for u in game.selected_units:
		if u.owner_id == HexMap.PLAYER:
			return true
	return false


# --- The script --------------------------------------------------------------

func _say(st: int, text: String, mark := Callable()) -> void:
	var s := {"stage": st, "kind": "say", "text": text}
	if mark.is_valid():
		s["mark"] = mark
	_steps.append(s)


func _brief(st: int, text: String) -> void:
	_steps.append({"stage": st, "kind": "brief", "text": text})


func _task(st: int, text: String, done: Callable, mark := Callable()) -> void:
	var s := {"stage": st, "kind": "task", "text": text, "done": done}
	if mark.is_valid():
		s["mark"] = mark
	_steps.append(s)


func _wait(st: int, done: Callable) -> void:
	_steps.append({"stage": st, "kind": "wait", "done": done})


func _do(st: int, run: Callable) -> void:
	_steps.append({"stage": st, "kind": "do", "run": run})


func _build_steps() -> void:
	var map := game.hex_map
	var P := Terrain.Type.PLAINS
	var W := Terrain.Type.WOODS
	var H := Terrain.Type.HILLS

	# 1. The land: cards, tiles, gold, troops, terrain ---------------------------
	_say(0, "My lord. This keep is what your father left you. Everything past it is unmapped.")
	_task(0, "Land cards map the country. Click the Plains card, then click a glowing hex next to the keep.",
		func(): return not _unowned(P).is_empty() or map.tiles_owned_by(HexMap.PLAYER).size() > 1,
		func(): return {"card": _is_land(P), "hexes": _placeable(1) if game.selected_card >= 0 else []})
	_say(0, "Plains. Four gold a season. It raises two light troops, a heavy and a knight.")
	_task(0, "Claim it: click the tile, then the flag. Its gold comes to you, and its soldiers serve your castle. Five gold.",
		func(): return map.tiles_owned_by(HexMap.PLAYER).size() >= 2,
		func(): return {"hexes": _unowned(P), "action": ActionButton.Icon.CLAIM})
	_say(0, "Woods: poor in gold, good for light troops. Hills: ten gold, and heavies.")
	_task(0, "Place the Woods and the Hills, and claim them too.",
		func(): return map.tiles_owned_by(HexMap.PLAYER).size() >= 4,
		func(): return {"card": func(c: Card) -> bool: return c.kind == Card.Kind.LAND,
			"hexes": _unowned() if game.selected_card < 0 else _placeable(2),
			"action": ActionButton.Icon.CLAIM})
	_say(0, "Each type of unit fights best on one terrain: light troops in woods, heavy troops in the hills, and knights on the plains.",
		func(): return {"hexes": map.tiles_owned_by(HexMap.PLAYER)})
	_do(0, func():
		_stack([Card.land(P), Card.land(Terrain.Type.MOUNTAINS)])
		_offer_draws(2))
	_task(0, "You get two cards free each season. More cost five gold each. Click the draw pile and take your two.",
		func(): return game.free_draws == 0,
		func(): return {"ui": ["draw"]})
	_say(0, "Mountains are rich, but they raise no soldiers and nothing can cross them. Put them where you want a wall.")
	_say(0, "Gold comes in at the start of each build phase. Soldiers grow back on the land you hold, up to its quota. It's all in the bar up top.",
		func(): return {"ui": ["bar"]})

	# 2. The first wave --------------------------------------------------------
	_task(0, "Raiders, from the north. Three. Start the wave when you're ready.",
		func(): return false,
		func(): return {"ui": ["start"]})
	_wait(1, func(): return not game.enemies().is_empty())
	_say(1, "They move through the fog unseen. They can't strike from it. To reach us, they have to step onto our land.")
	_wait(1, _any_spotted)
	_say(1, "There. Your soldiers go for anything that comes close. The castle's archers shoot whatever comes in range.")
	_say(1, "Lights beat heavies, heavies beat knights, knights beat lights.")

	# 3. More land, and your first vassal --------------------------------------
	_say(2, "Wounded men heal between waves. The dead stay dead. Your land raises new soldiers each season.")
	_do(2, func():
		_stack([Card.land(W), Card.land(P), Card.character("Cedric", "captain")])
		_offer_draws(Balance.DRAW_PER_PHASE)
		_tiles_mark = map.tiles.size())
	_task(2, "A new season. Take your two free cards.",
		func(): return game.free_draws == 0,
		func(): return {"ui": ["draw"]})
	# The third card (Cedric) is bought: the extra-card rule from chapter 1, used.
	_task(2, "Buy one more. Five gold. Click the pile again.",
		func(): return not game.lords.is_empty() or game.deck.hand.any(
			func(c: Card) -> bool: return c.kind == Card.Kind.CHARACTER),
		func(): return {"ui": ["draw"]})
	_task(2, "Place both land cards.",
		func(): return map.tiles.size() >= _tiles_mark + 2 or not _land_in_hand(),
		func(): return {"card": func(c: Card) -> bool: return c.kind == Card.Kind.LAND,
			"hexes": _placeable(3) if game.selected_card >= 0 else []})
	_say(2, "You can hold %d tiles yourself for now. You can't claim those two. Land past that limit can be given to your vassals." % EARLY_LAND_CAP,
		func(): return {"ui": ["bar"]})
	_task(2, "Play Cedric on unowned land. He becomes your vassal: a lord with his own castle and his own soldiers.",
		func(): return not game.lords.is_empty(),
		func(): return {"card": func(c: Card) -> bool: return c.kind == Card.Kind.CHARACTER,
			"hexes": _seat_sites() if game.selected_card >= 0 else []})
	_say(2, "Cedric's land pays Cedric and raises his soldiers. He defends his own land and nothing else. Anyone who comes at you through it meets him first.")
	# No unowned land beside him: a land card to make some.
	_do(2, func():
		if _grant_sites().is_empty() and not game.lords.is_empty():
			_give([Card.land(P)]))
	_task(2, "Grant him land that touches his: click the tile, then his flag. Five gold. More land, more men.",
		func():
			var lord := _first_lord()
			return lord != null and map.tiles_owned_by(lord.id).size() >= 2,
		func():
			if not _grant_sites().is_empty():
				return {"hexes": _grant_sites(), "action": ActionButton.Icon.GRANT}
			# Nothing to grant yet: place the land card beside him first.
			return {"card": func(c: Card) -> bool: return c.kind == Card.Kind.LAND,
				"hexes": _beside_lord() if game.selected_card >= 0 else []})

	# 4. Fighting together: stances and command --------------------------------
	_task(2, "Now your soldiers. Select them: click one, or drag a box around several.",
		_player_selected)
	_say(2, "Stances. Aggressive: they go after any enemy near their post or castle. That's the default. Defensive: they fight within a hex and a half of their post, then come back. Stand ground: they stay put and fight only what reaches them. No attack: they don't fight at all. Use it to pull men back.",
		func(): return {"stance": -1})
	_task(2, "Set them to Defensive (E), then right-click one of your tiles to post them there.",
		func(): return _count("stance") > 0 and _count("post") > 0,
		func(): return {"stance": Unit.Stance.DEFENSIVE})
	_task(2, "Raiders from two sides this time. One lot comes through Cedric's land. Start the wave when you're ready.",
		func(): return false,
		func(): return {"ui": ["start"]})
	_wait(3, func(): return _enemy_near_lord_land() or (game.lords.is_empty() and _any_spotted()))
	_say(3, "Cedric fights for his own land only. You can command his men for a few seconds each wave. The time left shows in the panel when they're selected.")
	_task(3, "Select Cedric's men and right-click where you need them.",
		func(): return _count("vassal_order") > 0 or game.lords.is_empty(),
		func():
			var lord := _first_lord()
			return {"hexes": map.tiles_owned_by(lord.id) if lord != null else []})
	_brief(3, "When the time runs out, they go back to his land. Favor and Crusade cards buy more.")

	# 5. Building up: upgrades, castles, improvements --------------------------
	_do(4, func():
		land_cap = 0
		game.money = maxi(game.money, 200)
		_give([Card.of_kind(Card.Kind.IMPROVEMENT, "agriculture"), Card.land(P)]))
	_say(4, "They'll come back stronger. Time to build. I've opened the treasury, and you can hold more land now: up to %d tiles." % Balance.PLAYER_TILE_CAP,
		func(): return {"ui": ["bar"]})
	_task(4, "Upgrading land gives more gold and more soldiers. Select one of your plains and press the arrow. Twenty-five gold.",
		func(): return _count("land_upgraded") > 0,
		func(): return {"hexes": _mine_without_castle(P), "action": ActionButton.Icon.LEVEL})
	_task(4, "Place the new Plains two hexes out from the keep, and claim it.",
		func(): return _castle_sites().any(func(h): return HexCoord.distance(HexMap.HOME, h) >= 2) or _count("castle_built") > 0,
		func(): return {"card": _is_land(P), "hexes": _placeable(3, 2) if game.selected_card >= 0 else _unowned(),
			"action": ActionButton.Icon.CLAIM})
	_task(4, "A second castle. Soldiers report to the nearest one, it shoots at raiders, and each castle lets you hold more land. Select that tile and press the tower. Forty-five gold.",
		func(): return _count("castle_built") > 0,
		func(): return {"hexes": _castle_sites(), "action": ActionButton.Icon.CASTLE})
	_say(4, "Build castles on land you haven't upgraded. A castle's tile grows with the castle; upgrades already on the land are lost.")
	_task(4, "Upgrade the keep. Stronger walls, harder arrows, more soldiers. At the top level it lets you hold more land again.",
		func(): return _count("castle_upgraded") > 0,
		func(): return {"hexes": [HexMap.HOME], "action": ActionButton.Icon.UPGRADE_CASTLE})
	_task(4, "Improvements. Play Manor Houses on one of your tiles. Whoever owns the land pays: you, or your vassal from his own purse.",
		func(): return _count("improvement") > 0,
		func(): return {"card": _is_effect("agriculture"),
			"hexes": _mine_without_castle() if game.selected_card >= 0 else []})

	# 6. Fortune: events and calamities ----------------------------------------
	_do(4, func():
		_give([Card.of_kind(Card.Kind.EVENT, "harvest"), Card.of_kind(Card.Kind.EVENT, "muster"),
			Card.of_kind(Card.Kind.EVENT, "favor")])
		_tiles_mark = _count("event"))
	_task(4, "Events. One-off. Good Harvest is played just by clicking it.",
		func(): return _count("event") >= _tiles_mark + 1,
		func(): return {"card": _is_effect("harvest")})
	_task(4, "Muster is played on your land. It raises that tile's soldiers now.",
		func(): return _count("event") >= _tiles_mark + 2,
		func(): return {"card": _is_effect("muster"),
			"hexes": map.tiles_owned_by(HexMap.PLAYER) if game.selected_card >= 0 else []})
	_say(4, "Favor says \"Any time\". Any-time cards work in the middle of a wave. Keep that one.",
		func(): return {"card": _is_effect("favor")})
	_do(4, func():
		_stack([Card.of_kind(Card.Kind.CALAMITY, "pay_vassals"), Card.land(H)])
		_offer_draws(1))
	_task(4, "Take a card.",
		func(): return _count("calamity") > 0,
		func(): return {"ui": ["draw"]})
	_say(4, "Calamities happen the moment they're drawn. You can't refuse them. Be ready for them.")

	# 7. The raiders' whole force ----------------------------------------------
	_task(4, "They're coming with everything they have. Three directions. Get ready, and start the wave when you are.",
		func(): return false,
		func(): return {"ui": ["start"]})
	_wait(5, _any_spotted)
	_brief(5, "Here they come.")
	_wait(5, _enemy_near_lord_land)
	_brief(5, "Cedric's land. Send his men, or play Favor.")
	_wait(5, func(): return game.enemies_remaining() <= 3)
	_brief(5, "That's the last of them.")
	_say(6, "It's over. The land is yours, my lord.")
	_do(6, func():
		_ended = true
		game.hud.show_tutorial_end())


func ended() -> bool:
	return _ended
