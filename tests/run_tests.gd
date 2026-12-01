extends SceneTree
## Headless test suite. Run from the project folder:
##   godot --headless --path . --fixed-fps 60 --script res://tests/run_tests.gd

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func check(cond: bool, label: String) -> void:
	_checks += 1
	if cond:
		print("  ok    ", label)
	else:
		_failures += 1
		printerr("  FAIL  ", label)


func _run() -> void:
	print("== hex math")
	_test_hex()
	print("== waves")
	_test_waves()
	print("== vassal troop ratio")
	_test_troop_ratio()
	print("== pathing")
	await _test_pathing()
	print("== game")
	await _test_game()
	print("\n%d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _test_hex() -> void:
	check(HexCoord.distance(Vector2i.ZERO, Vector2i(3, -1)) == 3, "distance")
	check(HexCoord.in_radius(Vector2i.ZERO, 2).size() == 19, "radius 2 has 19 hexes")
	var roundtrip := true
	for h in HexCoord.in_radius(Vector2i.ZERO, 6):
		if HexCoord.from_pixel(HexCoord.to_pixel(h, 40.0), 40.0) != h:
			roundtrip = false
	check(roundtrip, "pixel <-> hex roundtrip")


func _test_waves() -> void:
	var w1 := Waves.composition(1)
	check(w1.size() == 1, "wave 1 comes from one direction")
	var total := 0
	for d in w1:
		total += w1[d].size()
	check(total == 4, "wave 1 has 4 enemies")
	var w12 := Waves.composition(12)
	check(w12.size() == 4, "wave 12 comes from four directions")
	for d in w12:
		check(not w12[d].is_empty(), "wave 12 direction %s has enemies" % d)


func _test_troop_ratio() -> void:
	var ratio := Balance.LORD_TROOP_RATIO
	var counts := {Balance.UnitType.KNIGHT: 0, Balance.UnitType.HEAVY: 0, Balance.UnitType.LIGHT: 0}
	for i in 14:
		var t: int = Game.types_by_need(counts, ratio)[0]
		counts[t] += 1
		if i == 6:
			check(counts[Balance.UnitType.KNIGHT] == 1 and counts[Balance.UnitType.HEAVY] == 2 \
				and counts[Balance.UnitType.LIGHT] == 4, "first 7 vassal recruits are 1:2:4")
	check(counts[Balance.UnitType.KNIGHT] == 2 and counts[Balance.UnitType.HEAVY] == 4 \
		and counts[Balance.UnitType.LIGHT] == 8, "first 14 vassal recruits are 2:4:8")
	# Drift: a lord that lost its lights rebuilds lights first.
	var skewed := {Balance.UnitType.KNIGHT: 1, Balance.UnitType.HEAVY: 2, Balance.UnitType.LIGHT: 0}
	check(Game.types_by_need(skewed, ratio)[0] == Balance.UnitType.LIGHT, "lord missing lights recruits lights first")


func _test_pathing() -> void:
	var map := HexMap.new()
	root.add_child(map)
	# Wall of mountains along q = 2, with a single gap at (2, -3).
	for r in range(-8, 9):
		var h := Vector2i(2, r)
		if map.is_in_bounds(h) and h != Vector2i(2, -3):
			map.place_tile(h, Terrain.Type.MOUNTAINS)
	var a := map.hex_center(Vector2i(0, 0))
	var b := map.hex_center(Vector2i(4, 0))
	check(not map.segment_passable(a, b), "mountain wall blocks straight line")
	var path := map.find_path(a, b)
	check(not path.is_empty(), "path exists around wall")
	var through_gap := false
	var hits_mountain := false
	for p in path:
		if map.hex_at(p) == Vector2i(2, -3):
			through_gap = true
		if not map.is_passable_at(p):
			hits_mountain = true
	check(through_gap, "path goes through the gap")
	check(not hits_mountain, "path avoids mountains")
	map.place_tile(Vector2i(2, -3), Terrain.Type.MOUNTAINS)
	check(map.find_path(a, b).is_empty(), "sealed wall: no path")
	map.queue_free()
	await process_frame


func _test_game() -> void:
	var game: Game = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	await process_frame
	await process_frame

	check(game.phase == Game.Phase.BUILD, "starts in build phase")
	check(game.deck.hand.size() == Balance.STARTING_HAND, "starting hand")
	check(game.friendlies().size() == Balance.STARTING_TROOPS.size(), "starting troops")
	check(game.home_castle != null and game.home_castle.alive, "home castle exists")

	# --- Land cards
	_set_hand(game, [Card.land(Terrain.Type.PLAINS), Card.land(Terrain.Type.WOODS)])
	check(not game.play_card(0, Vector2i(3, 0)), "can't place land away from known tiles")
	check(game.play_card(0, Vector2i(1, 0)), "place land next to home")
	check(game.hex_map.is_placed(Vector2i(1, 0)), "tile placed")
	check(game.hex_map.owner_of(Vector2i(1, 0)) == HexMap.NO_OWNER, "new land starts unowned")

	# --- Ownership cap
	for h in HexCoord.in_radius(HexMap.HOME, 2):
		if not game.hex_map.is_placed(h):
			game.hex_map.place_tile(h, Terrain.Type.PLAINS)
	for h in HexCoord.in_radius(HexMap.HOME, 2):
		game.claim(h)
	check(game.player_tile_count() == game.player_tile_cap(), "claiming stops at the cap")

	# --- Lords
	var lord_hex := Vector2i.ZERO
	for h in HexCoord.in_radius(HexMap.HOME, 2):
		if game.can_seat_lord(h):
			lord_hex = h
			break
	_set_hand(game, [Card.character("Tester", "marshal"), Card.character("Helper", "castellan")])
	check(game.play_card(0, lord_hex), "seat a lord")
	check(game.lords.size() == 1, "lord created")
	var lord: Lord = game.lords.values()[0]
	check(game.castle_at(lord_hex) != null and game.castle_at(lord_hex).owner_id == lord.id, "lord has a castle")
	check(game.units_of(lord.id).size() > 0, "lord recruited troops")
	var hp_before := lord.castle.max_hp
	check(game.play_card(0, lord_hex), "add a retainer")
	check(lord.retainers.size() == 1, "retainer recorded")
	check(lord.castle.max_hp == hp_before + Balance.TRAIT_CASTLE_HP, "castellan raises castle HP")
	var grant_hex := Vector2i(999, 999)
	for h in HexCoord.in_radius(HexMap.HOME, 2):
		if game.grantable_lords(h).has(lord):
			grant_hex = h
			break
	if grant_hex != Vector2i(999, 999):
		game.grant(grant_hex, lord)
		check(game.hex_map.owner_of(grant_hex) == lord.id, "grant land to lord")

	# --- Recruiting & knight training
	game.money = 1000
	check(game.can_recruit(game.home_castle, Balance.UnitType.KNIGHT), "can recruit a knight")
	var knights_before := _count(game, HexMap.PLAYER, Balance.UnitType.KNIGHT)
	game.recruit(game.home_castle, Balance.UnitType.KNIGHT)
	check(game.home_castle.training.size() == 1, "knight is in training")
	game._begin_build_phase()
	check(_count(game, HexMap.PLAYER, Balance.UnitType.KNIGHT) == knights_before, "knight not ready after 1 phase")
	game._begin_build_phase()
	check(_count(game, HexMap.PLAYER, Balance.UnitType.KNIGHT) == knights_before + 1, "knight ready after 2 phases")
	while game.can_recruit(game.home_castle, Balance.UnitType.HEAVY):
		game.recruit(game.home_castle, Balance.UnitType.HEAVY)
	check(game.support_used(HexMap.PLAYER) <= game.support_cap(HexMap.PLAYER), "recruiting respects support cap")

	# --- Combat math
	var f := game._spawn_friendly(Balance.UnitType.LIGHT, game.home_castle)
	var e := game.spawn_enemy(Balance.UnitType.HEAVY, game.home_castle.position)
	f.position = game.home_castle.position
	check(is_equal_approx(Combat.damage(f, e, game.hex_map), 5.0 * Balance.COUNTER_MULT), "light beats heavy")
	check(is_equal_approx(Combat.damage(e, f, game.hex_map), 6.0), "heavy has no bonus vs light")
	var k := game.spawn_enemy(Balance.UnitType.KNIGHT, game.home_castle.position)
	check(is_equal_approx(Combat.damage(k, f, game.hex_map), 11.0 * Balance.COUNTER_MULT * Balance.TERRAIN_MULT),
		"knight beats light, with plains bonus from the defender's hex")
	f.die()
	e.die()
	k.die()

	# --- A real wave
	game.start_wave()
	check(game.phase == Game.Phase.WAVE, "wave started")
	var frames := 0
	while game.phase == Game.Phase.WAVE and frames < 60 * 300:
		await physics_frame
		frames += 1
	check(game.phase == Game.Phase.BUILD, "wave 1 resolved back to build phase (%d frames)" % frames)
	check(game.wave == 1, "wave counter advanced")

	# --- Directed orders
	var spot := game.hex_map.hex_center(Vector2i(2, 0))
	game.start_wave()
	game._spawn_queue.clear()
	var target := game.spawn_enemy(Balance.UnitType.LIGHT, spot)
	var player_units := game.units_of(HexMap.PLAYER)
	game._set_selected_units(player_units)
	game._right_click(spot)
	check(player_units[0].has_order, "player troops accept orders during a wave")
	frames = 0
	while is_instance_valid(target) and target.alive and frames < 60 * 30:
		await physics_frame
		frames += 1
	check(not is_instance_valid(target) or not target.alive, "directed troops kill the target")
	frames = 0
	while game.phase == Game.Phase.WAVE and frames < 60 * 10:
		await physics_frame
		frames += 1

	# --- Lord castle falls -> land goes fallow
	var lord_tiles := game.hex_map.tiles_owned_by(lord.id)
	lord.castle.take_damage(99999.0)
	await process_frame
	check(game.lords.is_empty(), "lord dies with their castle")
	var all_fallow := true
	for h in lord_tiles:
		if game.hex_map.owner_of(h) != HexMap.NO_OWNER:
			all_fallow = false
	check(all_fallow, "lord's land goes fallow")
	check(game.units_of(lord.id).is_empty(), "lord's troops are gone")
	check(game.can_seat_lord(lord_tiles[0]), "fallow land can seat a new lord")

	# --- Home castle falls -> defeat
	game.home_castle.take_damage(99999.0)
	check(game.phase == Game.Phase.LOST, "losing the home castle loses the game")

	game.queue_free()
	await process_frame


func _set_hand(game: Game, cards: Array) -> void:
	game.deck.hand.clear()
	for c in cards:
		game.deck.hand.append(c)


func _count(game: Game, owner_id: int, t: int) -> int:
	var n := 0
	for u in game.units_of(owner_id):
		if u.type == t:
			n += 1
	return n
