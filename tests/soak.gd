extends SceneTree
## Soak test: a naive bot plays all 12 waves. Catches runtime errors and gives a rough balance read.
##   godot --headless --path . --fixed-fps 60 --script res://tests/soak.gd


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game: Game = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	await process_frame
	while game.is_running():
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
