extends SceneTree
## Soak test: a naive bot plays all 12 waves. Catches runtime errors and gives a rough balance read.
##   godot --headless --path . --fixed-fps 60 --script res://tests/soak.gd


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game: Game = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	await process_frame
	var smart := OS.get_environment("SOAK_BOT") == "smart"
	while game.is_running():
		if smart:
			_play_smart(game)
		else:
			_play_build_phase(game)
		var lords_before := game.lords.size()
		game.start_wave()
		var frames := 0
		while game.phase == Game.Phase.WAVE and frames < 60 * 600:
			await physics_frame
			frames += 1
			if frames == 60 * 60 and OS.get_environment("SOAK_VERBOSE") != "":
				print("  [60s in] enemies:")
				for e in game.enemies():
					var tgt := "none"
					if e._target_alive():
						tgt = "castle %s" % e.target.hex if e.target is Castle else "unit %s" % e.target.hex()
					print("    %s at %s pos %s spotted %s target %s" % [e.letter, e.hex(), e.position.round(), e.spotted, tgt])
		print("wave %2d: %5.1fs  home %3d/%3d  troops %2d  lords %d->%d  castles %d  gold %d  income %d" % [
			game.wave, frames / 60.0, game.home_castle.hp if is_instance_valid(game.home_castle) else 0,
			game.home_castle.max_hp if is_instance_valid(game.home_castle) else 0,
			game.friendlies().size(), lords_before, game.lords.size(), game.castles.size(), game.money,
			game.income(HexMap.PLAYER)])
		if frames >= 60 * 600:
			print("wave timed out; stuck enemies:")
			for e in game.enemies():
				var tgt := "none"
				if e._target_alive():
					tgt = "castle %s" % e.target.hex if e.target is Castle else "unit %s" % e.target.hex()
				var castle := game.nearest_castle(e.position)
				print("  %s at %s  target %s  path-to-nearest-castle %d pts  passable-here %s" % [
					e.letter, e.hex(), tgt, game.hex_map.find_path(e.position, castle.position).size(),
					game.hex_map.is_passable_at(e.position)])
			break
	print("RESULT: ", Game.Phase.keys()[game.phase])
	quit()


## A reasonable player (SOAK_BOT=smart): grows compactly around home, pushes mountains
## out to the edges as walls, claims the richest land, seats up to three lords a little
## way out as buffers, builds extra castles, upgrades home. Troops come from the land.
func _play_smart(game: Game) -> void:
	var map := game.hex_map
	# Take the free cards, then buy a few more while gold is plentiful.
	while game.free_draws > 0 and game.can_buy_draw():
		game.buy_draw()
	var buys := 0
	while buys < 3 and game.money > 40 and game.can_buy_draw():
		game.buy_draw()
		buys += 1
	var guard := 0
	while guard < 50:
		guard += 1
		var best_i := -1
		var best_h := Vector2i.ZERO
		var best_score := -INF
		for i in game.deck.hand.size():
			var card: Card = game.deck.hand[i]
			for h in HexCoord.in_radius(HexMap.HOME, Balance.MAP_RADIUS):
				if not game.card_valid_at(i, h):
					continue
				var d := HexCoord.distance(HexMap.HOME, h)
				var score := 0.0
				if card.kind == Card.Kind.LAND:
					score = float(d) if card.terrain == Terrain.Type.MOUNTAINS else 10.0 - d
				elif card.kind != Card.Kind.CHARACTER:
					score = _effect_score(game, card, h)
				elif game.can_seat_lord(h):
					if game.lords.size() >= 3 or d < 2:
						continue
					var free := 0
					for n in HexCoord.neighbors(h):
						if map.is_placed(n) and map.owner_of(n) == HexMap.NO_OWNER:
							free += 1
					score = 5.0 + free - absf(d - 3)
				else:
					score = 3.0 - game.lord_at(h).retainers.size()
				if score > best_score:
					best_score = score
					best_i = i
					best_h = h
		if best_i < 0:
			break
		game.play_card(best_i, best_h)
		if not game.hoard_choices.is_empty():
			game.take_hoard(game.hoard_choices[0])
	# Throw away cards with nowhere useful to go (discards are free).
	var i := 0
	while i < game.deck.hand.size():
		var playable := false
		for h in game.hex_map.tiles:
			if game.card_valid_at(i, h):
				playable = true
				break
		if not playable and game.deck.hand[i].kind != Card.Kind.LAND:
			game.discard_card(i)
		else:
			i += 1
	# Claim richest land nearest home first, then hand the rest to adjacent lords.
	var unowned: Array = []
	for h in map.tiles:
		if map.owner_of(h) == HexMap.NO_OWNER:
			unowned.append(h)
	unowned.sort_custom(func(a, b): return _land_value(map, a) > _land_value(map, b))
	for h in unowned:
		var lords := game.grantable_lords(h)
		if not lords.is_empty() and HexCoord.distance(HexMap.HOME, h) >= 2:
			game.grant(h, lords[0])
		elif game.can_claim(h):
			game.claim(h)
		elif not lords.is_empty():
			game.grant(h, lords[0])
	# Extra castles raise the land cap: build one on owned land 2 hexes out when affordable.
	if game.player_castles().size() < 4:
		for h in map.tiles_owned_by(HexMap.PLAYER):
			if HexCoord.distance(HexMap.HOME, h) == 2 and game.can_build_castle(h):
				game.build_castle(h)
				break
	for h in unowned:
		if game.can_claim(h):
			game.claim(h)
	var c: Castle = game.home_castle
	if game.can_upgrade(c):
		game.upgrade_castle(c)
	# Spare gold raises the best land near home.
	var owned := map.tiles_owned_by(HexMap.PLAYER)
	owned.sort_custom(func(a, b): return _land_value(map, a) > _land_value(map, b))
	for h in owned:
		if game.money < 60:
			break
		if game.can_level_tile(h):
			game.level_tile(h)


## Plays every card it can, claims land, builds a second castle when affordable.
func _play_build_phase(game: Game) -> void:
	var played := true
	while played:
		played = false
		for i in game.deck.hand.size():
			for h in HexCoord.in_radius(HexMap.HOME, Balance.MAP_RADIUS):
				if game.card_valid_at(i, h):
					game.play_card(i, h)
					if not game.hoard_choices.is_empty():
						game.take_hoard(game.hoard_choices[0])
					played = true
					break
			if played:
				break
	for h in game.hex_map.tiles.keys():
		game.claim(h)
		var lords := game.grantable_lords(h)
		if not lords.is_empty():
			game.grant(h, lords[0])
	for h in game.hex_map.tiles_owned_by(HexMap.PLAYER):
		if game.player_castles().size() < 2 and game.can_build_castle(h) and HexCoord.distance(HexMap.HOME, h) >= 2:
			game.build_castle(h)


## How much the smart bot wants to play an event or improvement on a hex.
static func _effect_score(game: Game, card: Card, h: Vector2i) -> float:
	var map := game.hex_map
	var mine := map.owner_of(h) == HexMap.PLAYER
	match card.effect_id:
		"aid":
			return game.lord_at(h).gold / 5.0
		"muster":
			return 4.0 if mine else 2.0
		"harvest":
			return 2.0
		"drain_fields", "terrace_hills", "coppice_woods", "sink_shaft", "master_mason":
			return 4.0
		"fortify":
			var c := game.castle_at(h)
			return 6.0 * (1.0 - c.hp / c.max_hp) + (1.0 if c.is_home else 0.0)
		"mine", "lumber_camp":
			return 5.0 if mine else 3.0
		"agriculture", "smithy", "armorer":
			return 4.0 if map.terrain_at(h) == Terrain.Type.PLAINS else 2.0
		"church":
			return 3.0
		"reliquary":
			return 1.0 if mine and map.terrain_at(h) == Terrain.Type.WOODS else -1.0
	return 0.0


## How much the smart bot wants a tile: gold and troop quota (knights weigh most), near home.
static func _land_value(map: HexMap, h: Vector2i) -> int:
	var q: Dictionary = Balance.TERRAIN_QUOTA[map.terrain_at(h)]
	var troops: int = q[Balance.UnitType.LIGHT] + 2 * q[Balance.UnitType.HEAVY] + 4 * q[Balance.UnitType.KNIGHT]
	return Balance.TERRAIN_MONEY[map.terrain_at(h)] * 2 + troops * 2 - HexCoord.distance(HexMap.HOME, h) * 2
