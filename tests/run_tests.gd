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
	print("== deck")
	_test_deck()
	print("== pathing")
	await _test_pathing()
	print("== game")
	await _test_game()
	print("== cards mid-wave")
	await _test_anytime_cards()
	print("== ground")
	await _test_ground()
	print("== spawn slots")
	await _test_no_mountain_slots()
	print("== trapped on mountains")
	await _test_mountain_traps()
	print("== clear rules: refusals, fog, stances")
	await _test_clear_rules()
	print("== 3d view")
	await _test_view()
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
	check(total == Waves.size(1), "wave 1 has its full size")
	check(Waves.size(12) > Waves.size(1), "waves grow")
	check(Waves.size(12) == 69 and Waves.size(13) == 72 and Waves.size(50) == 183, "after wave 12, each wave adds 3 enemies")
	check(Waves.toughness(12) == 1.0 and is_equal_approx(Waves.toughness(50), 1.76), "after wave 12, enemies get 2% tougher per wave")
	var late := Unit.new()
	var fake := Game.new()
	fake.wave = 50
	late.setup(fake, Unit.Side.ENEMY, Balance.UnitType.LIGHT, -1, null, Color.WHITE)
	check(is_equal_approx(late.max_hp, Balance.UNITS[Balance.UnitType.LIGHT]["hp"] * 1.76), "a wave 50 enemy has 1.76x HP")
	late.free()
	fake.free()
	var w12 := Waves.composition(12)
	check(w12.size() == 4, "wave 12 comes from four directions")
	for d in w12:
		check(not w12[d].is_empty(), "wave 12 direction %s has enemies" % d)


func _test_deck() -> void:
	var deck := Deck.new()
	var counts := {}
	for c in deck.draw_pile:
		counts[c.kind] = counts.get(c.kind, 0) + 1
	var want := func(table: Dictionary) -> int:
		var n := 0
		for id in table:
			n += table[id]["count"]
		return n
	check(counts.get(Card.Kind.EVENT, 0) == want.call(Balance.EVENTS), "deck holds the event cards")
	check(counts.get(Card.Kind.CALAMITY, 0) == want.call(Balance.CALAMITIES), "deck holds the calamity cards")
	check(counts.get(Card.Kind.IMPROVEMENT, 0) == want.call(Balance.IMPROVEMENTS), "deck holds the improvement cards")
	check(Balance.IMPROVEMENTS.has("reliquary"), "reliquary is an improvement")
	# Opening hand never contains a calamity.
	deck.draw_pile.append(Card.of_kind(Card.Kind.CALAMITY, "desertion"))
	var none := deck.draw(1, false)
	check(none.is_empty() and deck.hand.size() == 1 and deck.hand[0].kind != Card.Kind.CALAMITY, "opening draws skip calamities")
	# Later, a calamity is resolved, not held.
	deck.draw_pile.append(Card.of_kind(Card.Kind.CALAMITY, "desertion"))
	var top_calamity: Card = deck.draw_pile.back()
	var drawn := deck.draw(1)
	# More calamities may lie under it in the shuffled deck; every one drawn is resolved.
	var all_resolved := drawn.has(top_calamity)
	for c in drawn:
		all_resolved = all_resolved and c.kind == Card.Kind.CALAMITY and deck.discard_pile.has(c)
	check(all_resolved and deck.hand.size() == 2, "drawn calamities go to the discard pile for resolving, and don't use up the draw")
	deck.draw_pile.append(Card.of_kind(Card.Kind.CALAMITY, "desertion"))
	deck.fill()
	check(deck.hand.size() == deck.hand_limit, "fill draws up to the hand limit")
	deck.hand.resize(1)
	var before := deck.hand[0]
	deck.discard_and_draw(0)
	check(deck.hand.size() == 1 and deck.discard_pile.has(before), "discard and draw swaps a card")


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
	check(game.deck.hand.size() == Balance.OPENING_HAND, "you open with %d cards" % Balance.OPENING_HAND)
	check(game.friendlies().size() == Balance.STARTING_TROOPS.size(), "starting troops")
	check(game.home_castle != null and game.home_castle.alive, "home castle exists")
	var home_raised := game.tile_troops(HexMap.HOME)
	var home_q := game.tile_quota(HexMap.HOME)
	var within := true
	for t in home_q:
		within = within and home_raised[t] <= home_q[t]
	check(within and home_raised[Balance.UnitType.LIGHT] == 2, "starting garrison fills the home tile's quota, never past it")
	for t in Balance.TERRAIN_QUOTA:
		if Terrain.is_passable(t):
			check(Balance.TERRAIN_QUOTA[t][Balance.UnitType.LIGHT] > 1, "%s has more than one light slot" % Terrain.NAMES[t])

	# --- Land cards
	_set_hand(game, [Card.land(Terrain.Type.PLAINS), Card.land(Terrain.Type.WOODS)])
	check(not game.play_card(0, Vector2i(3, 0)), "can't place land away from known tiles")
	check(game.play_card(0, Vector2i(1, 0)), "place land next to home")
	check(game.hex_map.is_placed(Vector2i(1, 0)), "tile placed")
	check(game.hex_map.owner_of(Vector2i(1, 0)) == HexMap.NO_OWNER, "new land starts unowned")
	var gold := game.money
	_set_hand(game, [Card.character("Pricey", "steward")])
	game.money = Balance.CHARACTER_CARD_COST - 1
	check(game.can_seat_lord(Vector2i(1, 0)) and not game.card_valid_at(0, Vector2i(1, 0)),
		"characters can't be played without the gold")
	game.money = gold
	game.claim(Vector2i(1, 0))
	check(game.money == gold - Balance.CLAIM_COST, "claiming costs gold")
	game.money = 1000

	# --- Ownership cap
	for h in HexCoord.in_radius(HexMap.HOME, 2):
		if not game.hex_map.is_placed(h):
			game.hex_map.place_tile(h, Terrain.Type.PLAINS)
	for h in HexCoord.in_radius(HexMap.HOME, 2):
		game.claim(h)
	check(game.player_tile_count() == game.player_tile_cap(), "claiming stops at the cap")
	var cap_before := game.player_tile_cap()
	var home_level := game.home_castle.level
	game.home_castle.level = Balance.CASTLE_MAX_LEVEL - 1
	check(game.player_tile_cap() == cap_before, "a castle below the top level holds no extra land")
	game.home_castle.level = Balance.CASTLE_MAX_LEVEL
	check(game.player_tile_cap() == cap_before + Balance.CAP_PER_MAX_CASTLE, "a top-level castle lets you hold more land")
	game.home_castle.level = home_level

	# --- Lords
	var lord_hex := Vector2i.ZERO
	for h in HexCoord.in_radius(HexMap.HOME, 2):
		if game.can_seat_lord(h):
			lord_hex = h
			break
	_set_hand(game, [Card.character("Tester", "marshal"), Card.character("Helper", "castellan")])
	gold = game.money
	check(game.play_card(0, lord_hex), "seat a lord")
	check(game.money == gold - Balance.CHARACTER_CARD_COST, "seating a lord costs gold")
	check(game.lords.size() == 1, "lord created")
	var lord: Lord = game.lords.values()[0]
	check(game.castle_at(lord_hex) != null and game.castle_at(lord_hex).owner_id == lord.id, "lord has a castle")
	var arrived := game.units_of(lord.id)
	check(arrived.size() == 2 and arrived[0].type != arrived[1].type, "lord arrives with one light and one heavy")
	var base_q: Dictionary = Balance.TERRAIN_QUOTA[game.hex_map.terrain_at(lord_hex)]
	var lord_q := game.tile_quota(lord_hex)
	check(lord_q[Balance.UnitType.KNIGHT] == base_q[Balance.UnitType.KNIGHT] + Balance.LANCE[Balance.UnitType.KNIGHT]
		and lord_q[Balance.UnitType.HEAVY] == base_q[Balance.UnitType.HEAVY] + Balance.LANCE[Balance.UnitType.HEAVY]
		and lord_q[Balance.UnitType.LIGHT] == base_q[Balance.UnitType.LIGHT] + Balance.LANCE[Balance.UnitType.LIGHT], "a Marshal adds one lance")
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

	# --- Troops from land: per-tile quotas and timers
	var L := Balance.UnitType.LIGHT
	var H := Balance.UnitType.HEAVY
	var K := Balance.UnitType.KNIGHT
	var farm := Vector2i(1, 0)  # a plains tile you claimed above
	check(game.hex_map.owner_of(farm) == HexMap.PLAYER, "test tile is yours")
	var progress := game.tile_progress(farm)
	for t in progress:
		check(progress[t] >= 0.0 and progress[t] < Balance.UNITS[t]["train_turns"], "%s timer starts inside its interval" % Balance.UNITS[t]["name"])
		progress[t] = 0.0
	var q := game.tile_quota(farm)
	game._train_tile(farm, 1.0)
	var raised := game.tile_troops(farm)
	check(raised[L] == 1 and raised[H] == 0 and raised[K] == 0, "turn 1: one light")
	game._train_tile(farm, 1.0)
	raised = game.tile_troops(farm)
	check(raised[L] == mini(2, q[L]) and raised[H] == mini(1, q[H]) and raised[K] == 0, "turn 2: a heavy joins")
	game._train_tile(farm, 1.0)
	raised = game.tile_troops(farm)
	check(raised[K] == mini(1, q[K]), "turn 3: a knight joins")
	for i in 5:
		game._train_tile(farm, 1.0)
	raised = game.tile_troops(farm)
	check(raised[L] == q[L] and raised[H] == q[H] and raised[K] == q[K], "training stops at quota")
	check(game.tile_progress(farm)[L] == 0.0, "timers idle at quota")
	for u in game.units_of(HexMap.PLAYER):
		if u.origin_hex == farm and u.type == L:
			u.die()
			break
	game._train_tile(farm, 1.0)
	check(game.tile_troops(farm)[L] == q[L], "losses are replaced")
	var totals := game.troop_totals(HexMap.PLAYER)
	check(totals.x == game.units_of(HexMap.PLAYER).size() and totals.y > 0, "troop totals")

	# --- Combat math
	var f := game._spawn_friendly(Balance.UnitType.LIGHT, game.home_castle, Game.NO_ORIGIN)
	var e := game.spawn_enemy(Balance.UnitType.HEAVY, game.home_castle.position)
	f.position = game.home_castle.position
	check(is_equal_approx(Combat.damage(f, e, game.hex_map), 5.0 * Balance.COUNTER_MULT), "light beats heavy")
	check(is_equal_approx(Combat.damage(e, f, game.hex_map), 6.0), "heavy has no bonus vs light")
	var k := game.spawn_enemy(Balance.UnitType.KNIGHT, game.home_castle.position)
	check(is_equal_approx(Combat.damage(k, f, game.hex_map), Balance.UNITS[K]["attack"] * Balance.COUNTER_MULT * Balance.TERRAIN_MULT),
		"knight beats light, with plains bonus from the defender's hex")
	var dps := func(t: int) -> float: return Balance.UNITS[t]["attack"] / Balance.UNITS[t]["cooldown"]
	check(is_equal_approx(dps.call(K), 4.0 * dps.call(L)), "knights deal 4x a light's damage")
	f.die()
	e.die()
	k.die()

	# --- Vassal leash
	var vassal: Unit = game.units_of(lord.id)[0]
	var lord_tile: Vector2i = game.hex_map.tiles_owned_by(lord.id)[0]
	var on_land := game.spawn_enemy(L, game.hex_map.hex_center(lord_tile))
	on_land.spotted = true
	check(vassal._wants_target(on_land), "vassals fight enemies on their lord's land")
	var far_hex := Vector2i.ZERO
	for h in HexCoord.in_radius(HexMap.HOME, Balance.MAP_RADIUS):
		if not game.hex_map.near_land_of(h, lord.id, 2):
			far_hex = h
			break
	var far := game.spawn_enemy(L, game.hex_map.hex_center(far_hex))
	far.spotted = true
	check(not vassal._wants_target(far), "vassals ignore enemies away from their land")
	vassal.target = far
	check(not vassal._wants_target(far), "vassals don't chase beyond the leash")
	vassal.target = null
	on_land.die()
	far.die()

	# --- Champions
	var champs: Array = []
	for u in game.units_of(lord.id):
		if u.type == Balance.UnitType.CHAMPION:
			champs.append(u)
	check(champs.size() == 1 and champs[0].champion_card == lord.retainers[0], "a retainer takes the field as a champion")
	var hp_with := lord.castle.max_hp
	champs[0].die()
	check(lord.retainers.is_empty(), "a dead champion's retainer leaves")
	check(lord.castle.max_hp == hp_with - Balance.TRAIT_CASTLE_HP, "and their trait is lost")

	# --- Stewards pay you
	var base_income := game.income(HexMap.PLAYER)
	_set_hand(game, [Card.character("Purse", "steward")])
	game.play_card(0, lord_hex)
	check(game.income(HexMap.PLAYER) == base_income + Balance.STEWARD_PAYS_YOU, "a steward pays you directly")

	# --- Bishops: 125% gold from each of their lord's tiles, rounded up per tile
	var bishop_tiles := game.hex_map.tiles_owned_by(lord.id)
	var plain_gold := {}
	for h in bishop_tiles:
		plain_gold[h] = game.tile_gold(h)
	var lord_income := game.income(lord.id)
	var player_income := game.income(HexMap.PLAYER)
	_set_hand(game, [Card.character("Bishop Test", "bishop")])
	game.play_card(0, lord_hex)
	var expect := 0
	for h in bishop_tiles:
		expect += ceili(plain_gold[h] * 1.25) if plain_gold[h] > 0 else plain_gold[h]
	check(game.income(lord.id) == expect and expect > lord_income, "a bishop raises his lord's tile gold to 125%, rounded up")
	check(game.income(HexMap.PLAYER) == player_income, "but not yours")
	var titled := Lord.new()
	titled.lord_name = "Bishop Hugh"
	var lady := Lord.new()
	lady.lord_name = "Elowen"
	check(lady.title() == "Lady Elowen" and titled.title() == "Bishop Hugh" and lord.title() == "Lord " + lord.lord_name, "ladies are styled Lady; titled names aren't styled Lord")

	# --- Characters who bring land, strengthen a troop type, or scout
	var fresh_deck := Deck.new()
	var land_count := 0
	for card in fresh_deck.draw_pile:
		if card.kind == Card.Kind.LAND:
			land_count += 1
	check(land_count == 96, "the deck holds 96 land cards")
	game.money = 500
	_set_hand(game, [Card.character("Roland", "banneret")])
	game.play_card(0, lord_hex)
	check(game.deck.hand.size() == 2 and game.deck.hand[0].kind == Card.Kind.LAND and game.deck.hand[0].terrain == Terrain.Type.PLAINS and game.deck.hand[0].one_off, "Roland brings two plains cards")
	var gift_hex := Vector2i(999, 999)
	for h in HexCoord.in_radius(HexMap.HOME, game.hex_map.map_radius):
		if game.hex_map.can_place(h):
			gift_hex = h
			break
	var ch_gift: Card = game.deck.hand[0]
	game.play_card(0, gift_hex)
	check(game.hex_map.is_placed(gift_hex) and not game.deck.discard_pile.has(ch_gift), "a gift card is played like land, then leaves the deck")
	var ch_lord_knight := game._spawn_friendly(Balance.UnitType.KNIGHT, lord.castle, Game.NO_ORIGIN)
	var ch_lord_light := game._spawn_friendly(Balance.UnitType.LIGHT, lord.castle, Game.NO_ORIGIN)
	check(is_equal_approx(ch_lord_knight.attack_mult() - ch_lord_light.attack_mult(), Balance.TRAIT_TROOP_ATTACK), "a banneret strengthens his lord's knights only")
	ch_lord_knight.die()
	ch_lord_light.die()
	var mount_hex := Vector2i(999, 999)
	for h in game.hex_map.tiles_owned_by(HexMap.PLAYER):
		if not game.improvements.has(h) and h != HexMap.HOME:
			mount_hex = h
			break
	var ch_was_terrain: int = game.hex_map.tiles[mount_hex]
	game.hex_map.tiles[mount_hex] = Terrain.Type.MOUNTAINS
	var ch_mount_hex_gold := game.tile_gold(mount_hex)
	_set_hand(game, [Card.character("Frederick", "prospector")])
	game.play_card(0, HexMap.HOME)
	check(game.deck.hand.size() == 3 and game.tile_gold(mount_hex) == ch_mount_hex_gold + Balance.PROSPECTOR_GOLD, "Frederick brings three mountains, and your mountains pay more")
	game.hex_map.tiles[mount_hex] = ch_was_terrain
	for u in game.units_of(HexMap.PLAYER):
		if u.type == Balance.UnitType.CHAMPION:
			u.die()
	check(Card.character("Tristan", "pathfinder").play_cost() == 0, "Tristan costs nothing")
	check(is_zero_approx(Game._bearing(Vector2.ZERO, Vector2(0, -1))) and is_equal_approx(Game._bearing(Vector2.ZERO, Vector2(1, 0)), PI / 2), "bearings run clockwise from north")
	var near_unknown := game.nearest_unknown(lord_hex, 2)
	var ch_nearest_ok := near_unknown.size() == 2
	for h in HexCoord.in_radius(HexMap.HOME, game.hex_map.map_radius):
		if not game.hex_map.is_placed(h) and not near_unknown.has(h):
			var ch_d := HexCoord.distance(lord_hex, h)
			var ch_d1 := HexCoord.distance(lord_hex, near_unknown[1])
			ch_nearest_ok = ch_nearest_ok and (ch_d > ch_d1 or (ch_d == ch_d1 and HexCoord.distance(HexMap.HOME, h) <= HexCoord.distance(HexMap.HOME, near_unknown[1])))
	check(ch_nearest_ok, "the nearest unknown tiles come first, ties to the farthest from home")
	var ch_placed_before := game.hex_map.tiles.size()
	var ch_money_before := game.money
	_set_hand(game, [Card.character("Tristan", "pathfinder")])
	game.play_card(0, lord_hex)
	check(game.hex_map.tiles.size() == ch_placed_before + 2 and game.hex_map.is_placed(near_unknown[0]) and game.hex_map.is_placed(near_unknown[1]) and game.money == ch_money_before, "Tristan reveals the two nearest unknown tiles, free")

	# --- Your own champions
	var attack_before := game.player_attack_mult()
	var home_hp_before := game.home_castle.max_hp
	_set_hand(game, [Card.character("Sir Own", "captain"), Card.character("Keeper", "castellan")])
	check(game.card_valid_at(0, HexMap.HOME), "a character can be played on your own castle")
	game.money += 100
	game.play_card(0, HexMap.HOME)
	game.play_card(0, HexMap.HOME)
	var my_champs: Array = []
	for u in game.units_of(HexMap.PLAYER):
		if u.type == Balance.UnitType.CHAMPION:
			my_champs.append(u)
	check(my_champs.size() == 2, "they ride as your champions")
	check(game.player_attack_mult() > attack_before and my_champs[0].attack_mult() == game.player_attack_mult(), "your captain strengthens your troops")
	check(game.home_castle.max_hp == home_hp_before + Balance.TRAIT_CASTLE_HP, "your castellan strengthens your castle")
	for c in my_champs:
		c.die()
	check(game.player_retainers.is_empty() and game.home_castle.max_hp == home_hp_before, "your champions' traits go when they fall")

	# --- Events with no tile play when clicked
	_set_hand(game, [Card.of_kind(Card.Kind.EVENT, "harvest")])
	var click_money := game.money
	var click_plains := 0
	for h in game.hex_map.tiles_owned_by(HexMap.PLAYER):
		if game.hex_map.terrain_at(h) == Terrain.Type.PLAINS:
			click_plains += 1
	game.select_card(0)
	check(game.deck.hand.is_empty() and game.selected_card == -1 and game.money == click_money + click_plains * Balance.HARVEST_PER_PLAINS, "clicking Good Harvest plays it at once")

	# --- Ancient Hoard: take one of five random discards back
	game.deck.discard_pile.clear()
	_set_hand(game, [Card.of_kind(Card.Kind.EVENT, "hoard")])
	check(not game.card_valid_at(0, HexMap.HOME), "an Ancient Hoard needs something in the discard pile")
	for i in 6:
		game.deck.discard_pile.append(Card.land(Terrain.Type.HILLS))
	game.deck.discard_pile.append(Card.of_kind(Card.Kind.CALAMITY, "desertion"))
	game.play_card(0, HexMap.HOME)
	var no_calamity := true
	for c in game.hoard_choices:
		no_calamity = no_calamity and c.kind != Card.Kind.CALAMITY and c.effect_id != "hoard"
	check(game.hoard_choices.size() == Balance.HOARD_CHOICES and no_calamity, "it offers five discards, never a calamity or itself")
	var hoard_wave := game.wave
	game.start_wave()
	check(game.phase == Game.Phase.BUILD and game.wave == hoard_wave, "the wave waits while you choose")
	var picked: Card = game.hoard_choices[2]
	game.take_hoard(picked)
	check(game.deck.hand.has(picked) and not game.deck.discard_pile.has(picked) and game.hoard_choices.is_empty(), "the chosen card goes from the discard pile to your hand")

	# --- Free discards; extra cards cost gold
	_set_hand(game, [Card.land(Terrain.Type.WOODS)])
	gold = game.money
	game.discard_card(0)
	check(game.money == gold and game.deck.hand.is_empty(), "discarding is free and draws nothing")
	game.deck.draw_pile.append(Card.land(Terrain.Type.HILLS))
	game.money = 100
	game.buy_draw()
	check(game.money == 100 - Balance.DRAW_COST and game.deck.hand.size() == 1
		and game.deck.hand[0].terrain == Terrain.Type.HILLS, "a card from the draw pile costs gold")
	var full: Array[Card] = []
	for i in game.hand_limit():
		full.append(Card.land(Terrain.Type.PLAINS))
	_set_hand(game, full)
	game.buy_draw()
	check(game.money == 100 - Balance.DRAW_COST and game.deck.hand.size() == game.hand_limit(), "no buying past the hand limit")
	_set_hand(game, [Card.land(Terrain.Type.PLAINS)])
	for i in 4:
		game.deck.draw_pile.append(Card.land(Terrain.Type.HILLS))
	game._begin_build_phase(false)
	check(game.deck.hand.size() == 1 and game.free_draws == Balance.DRAW_PER_PHASE, "each build phase's new cards wait on the draw pile")
	var draw_money := game.money
	for i in Balance.DRAW_PER_PHASE:
		game.buy_draw()
	check(game.deck.hand.size() == 1 + Balance.DRAW_PER_PHASE and game.money == draw_money, "clicking the pile takes them, free")
	game.buy_draw()
	check(game.deck.hand.size() == 2 + Balance.DRAW_PER_PHASE and game.money == draw_money - Balance.DRAW_COST, "then cards cost gold")

	# --- Events
	lord.gold = 50
	gold = game.money
	_set_hand(game, [Card.of_kind(Card.Kind.EVENT, "aid")])
	check(not game.card_valid_at(0, farm), "aid needs a lord's land")
	check(game.play_card(0, lord_hex), "play aid on a lord")
	check(game.money == gold + Balance.AID_MAX and lord.gold == 50 - Balance.AID_MAX, "aid moves the lord's gold to you")
	var plains_owned := 0
	for h in game.hex_map.tiles_owned_by(HexMap.PLAYER):
		if game.hex_map.terrain_at(h) == Terrain.Type.PLAINS:
			plains_owned += 1
	gold = game.money
	_set_hand(game, [Card.of_kind(Card.Kind.EVENT, "harvest")])
	game.play_card(0, farm)
	check(game.money == gold + plains_owned * Balance.HARVEST_PER_PLAINS, "harvest pays per plains you own")
	game.home_castle.hp -= 100.0
	var home_max := game.home_castle.max_hp
	_set_hand(game, [Card.of_kind(Card.Kind.EVENT, "fortify")])
	game.play_card(0, HexMap.HOME)
	check(game.home_castle.max_hp == home_max + Balance.FORTIFY_HP and game.home_castle.hp == game.home_castle.max_hp, "fortify repairs and strengthens")

	# --- Scout, favor, crusade
	var open_hex := Vector2i(999, 999)
	for h in HexCoord.in_radius(HexMap.HOME, Balance.MAP_RADIUS):
		if game.hex_map.can_place(h):
			open_hex = h
			break
	var placed_before := game.hex_map.tiles.size()
	_set_hand(game, [Card.of_kind(Card.Kind.EVENT, "scout")])
	check(not game.card_valid_at(0, HexMap.HOME), "scouting needs open land")
	check(game.play_card(0, open_hex), "play a scout")
	check(game.hex_map.is_placed(open_hex) and game.hex_map.tiles.size() == placed_before + 2, "a scout reveals two tiles")
	_set_hand(game, [Card.of_kind(Card.Kind.EVENT, "favor")])
	game.play_card(0, lord_hex)
	check(lord.favor_bonus == Balance.FAVOR_SECONDS, "favor in the build phase waits for the wave")
	_set_hand(game, [Card.of_kind(Card.Kind.EVENT, "crusade"), Card.land(Terrain.Type.PLAINS)])
	game.play_card(0, HexMap.HOME)
	check(game.crusade_wave == game.wave + 1, "a crusade from the build phase covers the next wave")

	# --- Calamities
	gold = game.money
	var lord_gold := lord.gold
	game._resolve_calamity("pay_vassals")
	check(game.money == gold - Balance.PAY_VASSALS_EACH and lord.gold == lord_gold + Balance.PAY_VASSALS_EACH, "pay your vassals")
	game._resolve_calamity("defiance")
	check(lord.defiant, "defiant vassal marks a lord")
	var mine_before := game.units_of(HexMap.PLAYER).size()
	game._resolve_calamity("desertion")
	check(game.units_of(HexMap.PLAYER).size() < mine_before, "desertion costs you troops")

	# --- Improvements
	var hills := Vector2i.ZERO
	for h in game.hex_map.tiles:
		if game.hex_map.owner_of(h) == HexMap.NO_OWNER and not game.hex_map.is_placed(h + Vector2i(50, 50)):
			game.hex_map.tiles[h] = Terrain.Type.HILLS
			game.hex_map.set_tile_owner(h, HexMap.PLAYER)
			hills = h
			break
	check(not game.can_improve("mine", farm), "no mines on plains")
	check(game.can_improve("mine", hills), "mines on hills")
	check(not game.can_improve("lumber_camp", hills), "lumber camps need woods")
	gold = game.money
	var hills_gold := game.tile_gold(hills)
	_set_hand(game, [Card.of_kind(Card.Kind.IMPROVEMENT, "mine")])
	check(game.play_card(0, hills), "build a mine")
	check(game.money == gold - Balance.IMPROVEMENTS["mine"]["cost"], "you pay for improvements on your land")
	check(game.tile_gold(hills) == hills_gold + Balance.MINE_GOLD, "mine adds gold")
	check(not game.can_improve("church", hills), "one improvement per tile")
	var limit := game.hand_limit()
	_set_hand(game, [Card.of_kind(Card.Kind.IMPROVEMENT, "reliquary")])
	game.play_card(0, farm)
	check(game.tile_gold(farm) == 0, "a reliquary soaks up the tile's gold")
	var soaked := game.tile_quota(farm)
	check(soaked[L] == 0 and soaked[H] == 0 and soaked[K] == 0, "and its troops")
	check(game.hand_limit() == limit + 1, "a reliquary adds a hand slot")
	game.release(farm)
	check(game.tile_gold(farm) == 0 and game.hand_limit() == limit, "the reliquary stays; the slot goes with the land")
	var lord_plain := Vector2i(999, 999)
	for h in game.hex_map.tiles_owned_by(lord.id):
		if not game.improvements.has(h) and game.castle_at(h) == null and Terrain.is_passable(game.hex_map.terrain_at(h)):
			lord_plain = h
			break
	lord.gold = 100
	gold = game.money
	var knights_q: int = game.tile_quota(lord_plain)[Balance.UnitType.KNIGHT]
	_set_hand(game, [Card.of_kind(Card.Kind.IMPROVEMENT, "agriculture")])
	check(game.play_card(0, lord_plain), "improve a lord's land")
	check(lord.gold == 100 - Balance.IMPROVEMENTS["agriculture"]["cost"] and game.money == gold, "the lord pays for their own land")
	check(game.tile_quota(lord_plain)[Balance.UnitType.KNIGHT] == knights_q + 1, "manor houses add a knight slot")
	# --- Lords upgrade their own castle and land
	var lord_lvl := lord.castle.level
	var lord_tiles_before := 0
	for h in game.hex_map.tiles_owned_by(lord.id):
		lord_tiles_before += game.hex_map.level_of(h)
	lord.gold = Balance.LORD_GOLD_RESERVE + Balance.CASTLE_UPGRADE_COST + Balance.TILE_UPGRADE_COST
	game._lords_invest()
	var lord_tiles_after := 0
	for h in game.hex_map.tiles_owned_by(lord.id):
		lord_tiles_after += game.hex_map.level_of(h)
	if lord_lvl < Balance.CASTLE_MAX_LEVEL:
		check(lord.castle.level == lord_lvl + 1, "a lord upgrades their castle with their own gold")
	var extra := 1 if lord_lvl < Balance.CASTLE_MAX_LEVEL else 3
	check(lord_tiles_after == lord_tiles_before + extra, "then their land")
	check(lord.gold == Balance.LORD_GOLD_RESERVE, "and keeps their reserve")
	game._lords_invest()
	check(lord.gold == Balance.LORD_GOLD_RESERVE, "a lord with only their reserve spends nothing")

	# --- Land levels
	var lvl_hex := Vector2i(999, 999)
	for h in game.hex_map.tiles_owned_by(HexMap.PLAYER):
		if game.castle_at(h) == null and not game.improvements.has(h) and game.hex_map.terrain_at(h) == Terrain.Type.PLAINS:
			lvl_hex = h
			break
	check(game.hex_map.level_of(lvl_hex) == 1, "land starts at level 1")
	check(not game.can_level_tile(HexMap.HOME), "castle tiles upgrade the castle, not the land")
	check(not game.can_improve("church", HexMap.HOME), "no improvements on castle tiles")
	var lvl_gold := game.tile_gold(lvl_hex)
	var lvl_q := game.tile_quota(lvl_hex)
	game.money = 100
	game.level_tile(lvl_hex)
	var plains_bonus: Dictionary = Balance.TILE_LEVEL_BONUS[Terrain.Type.PLAINS]
	check(game.money == 100 - Balance.TILE_UPGRADE_COST and game.hex_map.level_of(lvl_hex) == 2, "upgrade land for gold")
	check(game.tile_gold(lvl_hex) == lvl_gold + plains_bonus["gold"], "a level adds gold")
	check(game.tile_quota(lvl_hex)[Balance.UnitType.HEAVY] == lvl_q[Balance.UnitType.HEAVY] + 1 and game.tile_quota(lvl_hex)[L] == lvl_q[L], "plains level 2 adds a heavy")
	game.money = 0
	_set_hand(game, [Card.of_kind(Card.Kind.EVENT, "drain_fields")])
	check(not game.card_valid_at(0, hills), "a plains upgrade card needs plains")
	check(game.play_card(0, lvl_hex) and game.hex_map.level_of(lvl_hex) == 3 and game.money == 0, "an upgrade card raises land for free")
	check(game.tile_quota(lvl_hex)[Balance.UnitType.KNIGHT] == lvl_q[Balance.UnitType.KNIGHT] + 1 and game.tile_quota(lvl_hex)[Balance.UnitType.HEAVY] == lvl_q[Balance.UnitType.HEAVY] + 1, "plains level 3 adds a knight as well")
	var hills3 := Balance.level_troops(Terrain.Type.HILLS, 3)
	var woods3 := Balance.level_troops(Terrain.Type.WOODS, 3)
	check(hills3[Balance.UnitType.HEAVY] == 2 and woods3[L] == 2 and woods3[Balance.UnitType.KNIGHT] == 1 and Balance.level_troops(Terrain.Type.WOODS, 2)[Balance.UnitType.KNIGHT] == 0, "level troop gains add up: hills +2 heavies, woods +2 lights then a knight")
	var cq_castle: Castle = game.home_castle
	var cq_terrain := game.hex_map.terrain_at(cq_castle.hex)
	var cq_old_level := cq_castle.level
	cq_castle.level = 1
	var cq_base := game.tile_quota(cq_castle.hex)
	cq_castle.level = 3
	var cq_up := game.tile_quota(cq_castle.hex)
	var cq_gain := Balance.level_troops(cq_terrain, 3)
	var cq_ok := true
	for t in Balance.TROOP_TYPES:
		cq_ok = cq_ok and cq_up[t] == cq_base[t] + cq_gain[t]
	cq_castle.level = cq_old_level
	check(cq_ok and cq_gain.values().max() > 0, "castle levels add their terrain's land-level troops")
	check(not game.can_level_tile(lvl_hex, true), "land stops at max level")
	var lvl_castle := game.home_castle.level
	_set_hand(game, [Card.of_kind(Card.Kind.EVENT, "master_mason")])
	if lvl_castle < Balance.CASTLE_MAX_LEVEL:
		check(game.play_card(0, HexMap.HOME) and game.home_castle.level == lvl_castle + 1, "master mason upgrades a castle for free")
	game.money = 200

	game.improvements[hills] = "smithy"
	var smith_k := game._spawn_friendly(Balance.UnitType.KNIGHT, game.home_castle, hills)
	check(is_equal_approx(smith_k.attack, Balance.UNITS[K]["attack"] * Balance.SMITHY_ATTACK_MULT), "smithy sharpens knights raised there")
	smith_k.die()
	game.improvements.erase(hills)

	# --- Enemies wreck improvements
	game._build_improvement("church", hills)
	var imp: Improvement = game.improvement_nodes.get(hills)
	check(imp != null and imp.alive, "an improvement stands on its tile")
	var raider := game.spawn_enemy(L, imp.position + Vector2(25, 0))
	check(raider._nearby_improvement() == imp, "enemies passing by go for improvements")
	raider.target = imp
	raider._strike()
	check(imp.hp < imp.max_hp, "enemies damage improvements")
	raider.die()
	imp.take_damage(99999.0)
	check(not game.improvements.has(hills) and not game.improvement_nodes.has(hills), "a destroyed improvement is gone")

	# --- Posting troops in the build phase
	check(game.phase == Game.Phase.BUILD, "still planning")
	var post_hex := Vector2i(0, 1)
	var mine_units: Array = game.units_of(HexMap.PLAYER).slice(0, 3)
	game._set_selected_units(mine_units)
	game._right_click(game.hex_map.hex_center(post_hex))
	var all_posted := true
	for u in mine_units:
		all_posted = all_posted and u.post != Vector2.INF and game.hex_map.hex_at(u.post) == post_hex
	check(all_posted, "your troops can be posted during planning")
	var lord_unit: Unit = game.units_of(lord.id)[0]
	game._set_selected_units([lord_unit])
	game._right_click(game.hex_map.hex_center(post_hex))
	check(lord_unit.post == Vector2.INF, "vassals can't be posted off their lord's land")
	game._set_selected_units(mine_units)
	game.clear_selected_orders()
	check(mine_units[0].post == Vector2.INF, "X sends posted troops home")
	game._set_selected_units([])

	# --- Double-click picks every soldier of one kind and owner
	var dc_first: Unit = game.units_of(HexMap.PLAYER)[0]
	game.select_same_kind(dc_first)
	var dc_same := game.selected_units.has(dc_first)
	for u in game.selected_units:
		dc_same = dc_same and u.type == dc_first.type and u.owner_id == dc_first.owner_id
	check(dc_same, "double-click selects soldiers of the same kind and owner")
	game._set_selected_units([])

	# --- Debug: unlimited gold and build time
	var dbg_gold := game.money
	game.set_debug_infinite_gold(true)
	game.money -= 500
	await process_frame
	check(game.money >= Game.DEBUG_GOLD, "unlimited gold tops itself back up")
	game.set_debug_infinite_gold(false)
	check(game.money == dbg_gold, "turning unlimited gold off gives back your real gold")
	game.set_debug_infinite_build(true)
	var dbg_time := game.build_time_left
	for i in 30:
		await process_frame
	check(game.build_time_left == dbg_time and game.phase == Game.Phase.BUILD, "unlimited build time stops the clock")
	game.set_debug_infinite_build(false)

	# --- Pause and menu
	var pause_time := game.build_time_left
	game.hud.toggle_pause()
	check(paused and game.hud.is_paused(), "P pauses the game")
	for i in 10:
		await process_frame
	check(is_equal_approx(game.build_time_left, pause_time), "the build timer stops while paused")
	game.hud.show_overlay(Hud.Overlay.MENU)
	check(paused, "the menu keeps the game paused")
	game.hud.show_overlay(Hud.Overlay.NONE)
	check(not paused and not game.hud.is_paused(), "resume unpauses")

	# --- A real wave
	lord.defiant = true
	game.start_wave()
	check(game.phase == Game.Phase.WAVE, "wave started")
	check(lord.command_time_left == 0.0 and not lord.defiant, "a defiant lord gives no command time that wave")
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
	check(game.hud._end_detail.text == "You fell on wave %d of %d" % [game.wave, Balance.WAVE_COUNT],
		"the defeat screen names the wave you fell on")

	game.queue_free()
	await process_frame


func _test_anytime_cards() -> void:
	var game: Game = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	await process_frame
	game.debug_test_layout()
	var lord: Lord = game.lords.values()[0]
	var lord_hex: Vector2i = lord.castle.hex
	game.start_wave()
	_set_hand(game, [Card.land(Terrain.Type.PLAINS), Card.of_kind(Card.Kind.EVENT, "favor"), Card.of_kind(Card.Kind.EVENT, "crusade")])
	game.select_card(0)
	check(game.selected_card == -1, "land can't be played mid-wave")
	game.select_card(1)
	check(game.selected_card == 1, "favor can be picked mid-wave")
	check(game.plays_on_click(game.deck.hand[2]) and not game.plays_on_click(game.deck.hand[1]), "crusade plays on a click; favor needs a lord")
	var left := lord.command_time_left
	check(game.play_card(1, lord_hex) and is_equal_approx(lord.command_time_left, left + Balance.FAVOR_SECONDS), "favor mid-wave adds command time now")
	game.play_card(1, HexMap.HOME)
	check(game.crusading(), "a crusade mid-wave covers this wave")
	lord.command_time_left = 0.0
	for u in game.units_of(lord.id):
		u.give_order(u.position + Vector2(10, 0))
	game._tick_vassal_command(1.0)
	var still := true
	for u in game.units_of(lord.id):
		still = still and u.has_order
	check(still, "crusading vassals keep their orders with no command time")
	game.queue_free()
	await process_frame


## Soldiers stand on the tile models' ground: up on hills, down in fog.
func _test_ground() -> void:
	var game: Game = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	await process_frame
	# The opening hand flies in from the draw pile and ends up visible.
	for i in 60:
		await process_frame
	var hidden := 0
	for v in game.hud._hand_box.get_children():
		if v.modulate.a < 0.5:
			hidden += 1
	check(game.hud._hand_box.get_child_count() == game.deck.hand.size() and hidden == 0, "the opening hand shows once it has flown in")
	var map := game.hex_map
	check(is_equal_approx(map.ground_height(map.hex_center(Vector2i(4, 0))), -HexMap.FOG_DROP), "fog ground sits low")
	var any_raised := false
	for h in HexCoord.neighbors(HexMap.HOME):
		map.place_tile(h, Terrain.Type.HILLS)
		for p in [Vector2.ZERO, Vector2(8, 0), Vector2(0, 8), Vector2(-8, -4)]:
			if map.ground_height(map.hex_center(h) + p) > 0.08:
				any_raised = true
	check(any_raised, "hills raise the ground")
	var spots := map.building_spots(Vector2i(1, 0))
	check(spots.size() == Balance.TILE_MAX_LEVEL, "a tile has a spot for its improvement and each level building")
	var apart := true
	for a in spots.size():
		for b in range(a + 1, spots.size()):
			apart = apart and Vector2(spots[a].x, spots[a].y).distance_to(Vector2(spots[b].x, spots[b].y)) >= spots[a].z + spots[b].z
	check(apart, "building spots don't overlap")
	# A castle on hills is built into a castle tile and stands on its hilltop.
	var hill := Vector2i(1, 0)
	var site := map.castle_site(hill)
	var c := game._create_castle(hill, HexMap.PLAYER, Balance.CASTLE_HP, false)
	check(c.position == site and map.hex_at(site) == hill, "a hill castle stands at its site, inside its hex")
	await process_frame
	check(map.castle_tile_path(hill).ends_with("_1.glb") and map.ground_height(site) > 0.1, "on a castle tile, up on the hill")
	c.level = 3
	await process_frame
	check(map.castle_tile_path(hill).ends_with("_3.glb"), "a castle's tile follows its level")
	c.take_damage(c.hp)
	await process_frame
	check(is_instance_valid(c) and c.is_inside_tree() and game.castle_at(hill) == null and map.castle_tile_path(hill) != "", "a fallen castle stays as a ruin on its castle tile, but isn't a castle")
	var rebuilt := game._create_castle(hill, HexMap.PLAYER, Balance.CASTLE_HP, false)
	await process_frame
	check(not game.ruins.has(hill) and game.castle_at(hill) == rebuilt, "building on a ruin clears it")
	rebuilt.take_damage(rebuilt.hp)
	var built_in := true
	for t in [Terrain.Type.PLAINS, Terrain.Type.WOODS]:
		for lvl in [1, 2, 3]:
			built_in = built_in and Terrain3D.castle_tile_info(Terrain3D.castle_tile_path(t, 5, lvl)).has("castle")
	check(built_in, "plains and woods castles are built into their tiles too")
	# Tile actions are icon buttons floating over the selected tile.
	game._select_hex(Vector2i(1, 0), true)
	await process_frame
	await process_frame
	var bar: HBoxContainer = game.hud._tile_actions
	check(bar.get_child_count() > 0 and bar.get_child(0) is ActionButton and (bar.get_child(0) as ActionButton).tooltip_text.begins_with("Claim"), "an unowned tile offers a claim button")
	game.start_wave()
	await process_frame
	await process_frame
	check(not game.hud._tile_bar.visible, "no tile actions during a wave")
	game.queue_free()
	await process_frame


func _test_no_mountain_slots() -> void:
	var game: Game = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	await process_frame
	await process_frame
	# Ring the home castle with mountains, then fill it with a big garrison.
	for h in HexCoord.neighbors(HexMap.HOME):
		game.hex_map.tiles[h] = Terrain.Type.MOUNTAINS
	var bad := 0
	for i in 40:
		var u := game._spawn_friendly(Balance.UnitType.LIGHT, game.home_castle, HexMap.HOME)
		if not game.hex_map.is_passable_at(u.position):
			bad += 1
	check(bad == 0, "no soldier is placed on a mountain")
	# Wave spawns are spread out over time, not dumped at once.
	var queue := Waves.build_spawn_queue(12, game.hex_map)
	var last: float = queue[queue.size() - 1]["at"]
	var sorted := true
	for i in range(1, queue.size()):
		sorted = sorted and queue[i]["at"] >= queue[i - 1]["at"]
	check(queue.size() == Waves.size(12) and sorted, "spawn queue holds the wave in arrival order")
	check(last >= (Waves.size(12) / 4 - 1) * Balance.SPAWN_INTERVAL - Balance.SPAWN_JITTER, "wave 12 trickles in over time")
	game.queue_free()
	await process_frame


## A mountain can land where soldiers stand or wait (fog counts as open ground). They
## must walk out, and never keep a waiting spot, post or order inside it.
func _test_mountain_traps() -> void:
	var game: Game = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	await process_frame
	await process_frame
	var map := game.hex_map
	var rock := Vector2i(2, -1)
	var rock_center := map.hex_center(rock)
	# Inside: standing deep in the hex when the mountain lands.
	var inside := game._spawn_friendly(Balance.UnitType.LIGHT, game.home_castle, HexMap.HOME)
	inside.position = rock_center + Vector2(3, -2)
	# Waiting spot: the castle slot falls in the new mountain.
	var waiter := game._spawn_friendly(Balance.UnitType.HEAVY, game.home_castle, HexMap.HOME)
	waiter.idle_offset = rock_center - game.home_castle.position
	# Post: posted on ground that becomes a mountain.
	var poster := game._spawn_friendly(Balance.UnitType.KNIGHT, game.home_castle, HexMap.HOME)
	poster.post = rock_center + Vector2(-4, 4)
	# Order: marching to a point that becomes a mountain.
	var marcher := game._spawn_friendly(Balance.UnitType.LIGHT, game.home_castle, HexMap.HOME)
	marcher.give_order(rock_center)
	# Enemy caught in the same hex.
	var foe := game.spawn_enemy(Balance.UnitType.HEAVY, rock_center + Vector2(-6, 0))
	map.place_tile(rock, Terrain.Type.MOUNTAINS)
	for i in 60 * 4:
		await physics_frame
	var soldiers: Array[Unit] = [inside, waiter, poster, marcher]
	var out := true
	for u in soldiers:
		out = out and map.is_passable_at(u.position)
	check(out, "soldiers caught by a new mountain walk out of it")
	check(not is_instance_valid(foe) or not foe.alive or map.is_passable_at(foe.position), "enemies caught by a new mountain walk out of it")
	check(map.is_passable_at(game.home_castle.position + waiter.idle_offset), "a waiting spot on a new mountain moves")
	check(poster.post == Vector2.INF or map.is_passable_at(poster.post), "a post on a new mountain is dropped")
	check(not marcher.has_order or map.is_passable_at(marcher.order_point), "an order into a new mountain is dropped")
	game.queue_free()
	await process_frame


## Refusals explain themselves; nobody fights or walks where they shouldn't in the fog;
## stances change who your troops answer.
func _test_clear_rules() -> void:
	var game: Game = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	await process_frame
	await process_frame
	var map := game.hex_map
	var fog := Vector2i(9999, 9999)
	var unowned := Vector2i(9999, 9999)
	for h in HexCoord.in_radius(HexMap.HOME, map.map_radius):
		if fog.x == 9999 and map.can_place(h):
			fog = h
		elif unowned.x == 9999 and map.can_place(h) and HexCoord.distance(h, fog) > 2:
			unowned = h
	map.place_tile(unowned, Terrain.Type.PLAINS)
	# Every refusal says why.
	check(game.why_not_claim(fog).contains("unexplored"), "claiming fog: says it's unexplored")
	check(game.why_not_build_castle(HexMap.HOME).contains("already a castle"), "a second castle on a castle tile: says why")
	var gold := game.money
	game.money = 0
	check(game.why_not_claim(unowned).contains("you have 0"), "claiming without gold: says the cost and what you have")
	game.claim(unowned)
	check(game.message.contains("you have 0"), "a refused claim shows its reason")
	game.money = gold
	check(game.why_not_claim(unowned) == "", "an allowed claim has no reason")
	# Upgrading land, then building a castle on it: the land's upgrades go.
	game.money = 9999
	game.claim(unowned)
	game.level_tile(unowned)
	game.level_tile(unowned)
	check(map.level_of(unowned) == 3, "(setup) land upgraded to level 3")
	game.build_castle(unowned)
	check(map.level_of(unowned) == 1 and game.tile_gold(unowned) == Balance.TERRAIN_MONEY[Terrain.Type.PLAINS],
		"a castle on upgraded land drops the land's upgrades (no extra gold)")
	game.money = gold
	# Troops only go to explored ground.
	check(game.why_not_destination(fog).contains("explored"), "troops can't be sent into the fog")
	check(map.find_path(map.hex_center(HexMap.HOME), map.hex_center(fog), true).is_empty(), "explored-only paths don't enter the fog")
	check(not map.find_path(map.hex_center(HexMap.HOME), map.hex_center(fog)).is_empty(), "fog paths do")
	# An enemy can't strike from the fog; once out of it, it can't go back.
	var edge := Vector2i(9999, 9999)
	for n in HexCoord.neighbors(fog):
		if map.is_placed(n) and map.is_passable_hex(n):
			edge = n
	var friend := game._spawn_friendly(Balance.UnitType.HEAVY, game.home_castle, HexMap.HOME)
	friend.stance = Unit.Stance.NO_ATTACK
	var border := (map.hex_center(fog) + map.hex_center(edge)) * 0.5
	var dir := (map.hex_center(edge) - map.hex_center(fog)).normalized()
	friend.position = border + dir * 6.0
	var foe := game.spawn_enemy(Balance.UnitType.HEAVY, border - dir * 6.0)
	check(not map.is_placed(foe.hex()) and map.is_placed(friend.hex()), "(setup) foe in the fog, friend on explored land, in reach")
	foe.target = friend
	var hp := friend.hp
	var was := foe.position
	foe._act(1.0 / 60.0)
	check(friend.hp == hp, "an enemy in the fog doesn't strike")
	check(foe.position.distance_to(friend.position) < was.distance_to(friend.position), "an enemy in reach but still in the fog closes in")
	check(not foe.explored_only(), "an enemy still in the fog may move through it")
	foe.position = friend.position - dir * 4.0
	foe._attack_timer = 0.0
	foe._physics_process(1.0 / 60.0)
	check(friend.hp < hp, "an enemy on explored land strikes")
	check(foe.explored_only(), "an enemy that left the fog can't go back into it")
	foe.die()
	# A soldier holding the very edge of explored land doesn't keep an enemy stuck in the
	# fog just outside (crowd spacing would hold it there, in reach but unable to strike).
	var holder := game._spawn_friendly(Balance.UnitType.HEAVY, game.home_castle, HexMap.HOME)
	holder.stance = Unit.Stance.NO_ATTACK
	holder.position = border + dir * 3.0
	holder.post = holder.position
	var lurker := game.spawn_enemy(Balance.UnitType.HEAVY, border - dir * 13.0)
	lurker.target = holder
	var holder_hp := holder.hp
	for i in 60 * 3:
		await physics_frame
	check(holder.hp < holder_hp, "an enemy can't be held in the fog by a soldier at the border")
	lurker.die()
	holder.die()
	# Stances.
	game.money = 999
	var near := game.spawn_enemy(Balance.UnitType.LIGHT, game.home_castle.position + Vector2(60, 0))
	var far := game.spawn_enemy(Balance.UnitType.LIGHT, game.home_castle.position + Vector2(map.hex_size * sqrt(3.0) * 3.0, 0))
	near.spotted = true
	far.spotted = true
	var guard := game._spawn_friendly(Balance.UnitType.LIGHT, game.home_castle, HexMap.HOME)
	check(guard._wants_target(near) and guard._wants_target(far), "aggressive: answers enemies 1 and 3 hexes out")
	game._set_selected_units([guard])
	game.set_selected_stance(Unit.Stance.DEFENSIVE)
	check(guard.stance == Unit.Stance.DEFENSIVE, "the stance hotkey sets the selected troops' stance")
	check(guard._wants_target(near) and not guard._wants_target(far), "defensive: answers 1 hex out, not 3")
	guard.stance = Unit.Stance.STAND_GROUND
	guard.position = near.position + Vector2(-60, 0)
	check(not guard._wants_target(near), "stand ground: ignores an enemy out of reach")
	guard.position = near.position + Vector2(-18, 0)
	check(guard._wants_target(near), "stand ground: fights an enemy in reach")
	guard.stance = Unit.Stance.NO_ATTACK
	check(not guard._wants_target(near), "no attack: fights no one")
	guard.take_damage(0.1, near)
	check(guard.target == null, "no attack: doesn't strike back when hit")
	game.queue_free()
	await process_frame


## The 3D camera maps screen clicks onto the map, and soldiers are picked on screen.
func _test_view() -> void:
	var game: Game = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	await process_frame
	await process_frame
	var cam := game.camera
	var p := game.hex_map.hex_center(Vector2i(2, -1)) + Vector2(7, -3)
	var back := cam.ground_point(cam.screen_point(p))
	check(back != Vector2.INF and back.distance_to(p) < 0.5, "screen <-> ground roundtrip")
	var u: Unit = game.friendlies()[0]
	var screen := cam.screen_point(u.position, Game.PICK_HEIGHT)
	check(game._friendly_at(screen) != null, "clicking a soldier's body picks a soldier")
	check(game._friendly_at(screen + Vector2(300, 300)) == null, "clicking empty ground picks no soldier")
	game._box_select(root.get_visible_rect())
	check(game.selected_units.size() == game.friendlies().size(), "box over the whole screen selects every visible soldier")
	# A stretched line runs exactly from a to b and keeps its width.
	var line := View3D.new_line(game, Color.WHITE)
	var a := Vector3(1, 0.2, -2)
	var b := Vector3(-3, 0.5, 1)
	View3D.stretch_line(line, a, b, 0.04)
	var t := line.global_transform
	check((t * Vector3(0, 0, 0.5)).distance_to(a) < 0.001 and (t * Vector3(0, 0, -0.5)).distance_to(b) < 0.001
		or (t * Vector3(0, 0, -0.5)).distance_to(a) < 0.001 and (t * Vector3(0, 0, 0.5)).distance_to(b) < 0.001,
		"a stretched line ends at its two points")
	check(absf((t.basis * Vector3(1, 0, 0)).length() - 0.04) < 0.001, "a stretched line keeps its width")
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
