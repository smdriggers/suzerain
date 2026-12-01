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
## way out as buffers, keeps troops at the support cap with a counter mix, upgrades home.
func _play_smart(game: Game) -> void:
	var map := game.hex_map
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
	# Claim richest land nearest home first, then hand the rest to adjacent lords.
	var unowned: Array = []
	for h in map.tiles:
		if map.owner_of(h) == HexMap.NO_OWNER:
			unowned.append(h)
	unowned.sort_custom(func(a, b):
		var va: int = Balance.TERRAIN_MONEY[map.terrain_at(a)] * 2 + Balance.TERRAIN_SUPPORT[map.terrain_at(a)] * 3 - HexCoord.distance(HexMap.HOME, a) * 2
		var vb: int = Balance.TERRAIN_MONEY[map.terrain_at(b)] * 2 + Balance.TERRAIN_SUPPORT[map.terrain_at(b)] * 3 - HexCoord.distance(HexMap.HOME, b) * 2
		return va > vb)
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
	# Troops: keep a counter mix; then upgrade home with what's left.
	var c: Castle = game.home_castle
	var guard2 := 0
	while guard2 < 100:
		guard2 += 1
		var counts := {Balance.UnitType.LIGHT: 0, Balance.UnitType.HEAVY: 0, Balance.UnitType.KNIGHT: 0}
		for u in game.units_of(HexMap.PLAYER):
			counts[u.type] += 1
		for e in c.training:
			counts[e["type"]] += 1
		var want: int = Balance.UnitType.HEAVY
		if counts[Balance.UnitType.KNIGHT] * 4 < counts[Balance.UnitType.LIGHT] + counts[Balance.UnitType.HEAVY]:
			want = Balance.UnitType.KNIGHT
		elif counts[Balance.UnitType.LIGHT] < counts[Balance.UnitType.HEAVY]:
			want = Balance.UnitType.LIGHT
		if game.can_recruit(c, want):
			game.recruit(c, want)
		elif game.can_recruit(c, Balance.UnitType.LIGHT):
			game.recruit(c, Balance.UnitType.LIGHT)
		else:
			break
	if game.can_upgrade(c):
		game.upgrade_castle(c)


## Plays every card it can, claims land, recruits a mix, builds a second castle when affordable.
func _play_build_phase(game: Game) -> void:
	var played := true
	while played:
		played = false
		for i in game.deck.hand.size():
			for h in HexCoord.in_radius(HexMap.HOME, Balance.MAP_RADIUS):
				if game.card_valid_at(i, h):
					game.play_card(i, h)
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
	var pattern := [Balance.UnitType.HEAVY, Balance.UnitType.LIGHT, Balance.UnitType.KNIGHT]
	var i := 0
	var c: Castle = game.home_castle
	while game.can_recruit(c, pattern[i % 3]) or game.can_recruit(c, Balance.UnitType.LIGHT):
		var t: int = pattern[i % 3] if game.can_recruit(c, pattern[i % 3]) else Balance.UnitType.LIGHT
		game.recruit(c, t)
		i += 1
