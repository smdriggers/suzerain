extends SceneTree
## Plays the tutorial start to finish, doing what Sir Guillaume points at: the card,
## hex, button or stance each step marks. Fails if a step can't be done, if a castle
## falls, or if the end screen never comes.
##   godot --headless --path . --fixed-fps 60 --script res://tests/tutorial_run.gd
## TUT_RUSH=1: ignore every step and just start each wave (the tutorial must cope).

const STUCK_FRAMES := 60 * 20
const MAX_FRAMES := 60 * 60 * 15

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _fail(text: String) -> void:
	_failures += 1
	printerr("  FAIL  ", text)


func _run() -> void:
	Game.tutorial_next = true
	var game: Game = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	await process_frame
	var tut := game.tutorial
	if tut == null:
		_fail("no tutorial started")
		quit(1)
		return
	var hand := []
	for c in game.deck.hand:
		hand.append(c.title())
	print("opening hand: ", hand)
	var last_text := ""
	var same_frames := 0
	var frames := 0
	var rush := OS.get_environment("TUT_RUSH") != ""
	var phase := game.phase
	var low_hp := 1.0
	while not tut.ended() and frames < MAX_FRAMES:
		await process_frame
		frames += 1
		if game.phase == Game.Phase.LOST:
			_fail("the home castle fell")
			break
		for c in game.castles:
			low_hp = minf(low_hp, c.hp / c.max_hp)
		if game.phase != phase:
			if phase == Game.Phase.WAVE:
				print("  -- wave %d over: troops %d, lowest castle HP %.0f%%" % [game.wave, game.friendlies().size(), low_hp * 100.0])
			elif game.phase == Game.Phase.WAVE:
				print("  -- wave %d: %d raiders, %d troops" % [game.wave, game.enemies_remaining(), game.friendlies().size()])
				low_hp = 1.0
			phase = game.phase
		var text := tut.current_text()
		var kind := tut.current_kind()
		if rush:
			# A player who ignores Guillaume and just starts every wave.
			if game.phase == Game.Phase.BUILD:
				game.start_wave()
			if kind == "say":
				tut.dismiss()
			continue
		if text != last_text:
			if text != "":
				print("[stage %d, wave %d, %s] %s" % [tut.stage(), game.wave, kind, text])
			last_text = text
			same_frames = 0
			continue
		same_frames += 1
		if kind == "say":
			if same_frames > 2:
				tut.dismiss()
		elif kind == "task":
			if same_frames % 10 == 5:
				_do_task(game, tut, text)
			if same_frames > STUCK_FRAMES:
				_fail("stuck on: " + text)
				tut.dismiss()
	if not tut.ended():
		_fail("the tutorial never reached its end (stage %d, wave %d)" % [tut.stage(), game.wave])
	else:
		print("end screen up after %.0fs; gold %d, land %d/%d, castles %d, lords %d, troops %d" % [
			frames / 60.0, game.money, game.player_tile_count(), game.player_tile_cap(),
			game.player_castles().size(), game.lords.size(), game.friendlies().size()])
		for c in game.castles:
			if not c.alive:
				_fail("a castle fell")
		game.hud._keep_playing()
		await process_frame
		var before := game.build_time_left
		for i in 30:
			await process_frame
		if tut.active:
			_fail("Keep playing didn't end the tutorial")
		if game.build_time_left >= before:
			_fail("the hourglass didn't start again after Keep playing")
		if game.player_tile_cap() < Balance.PLAYER_TILE_CAP:
			_fail("the land limit wasn't restored")
		print("kept playing: wave %d next, %.0fs on the hourglass" % [game.wave + 1, game.build_time_left])
	print("RESULT: %s" % ("PASS" if _failures == 0 else "%d FAILURES" % _failures))
	quit(0 if _failures == 0 else 1)


## Does whatever the current step points at.
func _do_task(game: Game, tut: Tutorial, text: String) -> void:
	var mark := tut.current_mark()
	var ui: Array = mark.get("ui", [])
	var hexes: Array = mark.get("hexes", [])
	if ui.has("start"):
		game.start_wave()
		return
	if ui.has("draw"):
		game.buy_draw()
		return
	if text.begins_with("Now your soldiers"):
		game._set_selected_units(game.units_of(HexMap.PLAYER))
		return
	if text.begins_with("Set them to Defensive"):
		if game.selected_units.is_empty():
			game._set_selected_units(game.units_of(HexMap.PLAYER))
		game.set_selected_stance(Unit.Stance.DEFENSIVE)
		var spot := HexMap.HOME
		for h in game.hex_map.tiles_owned_by(HexMap.PLAYER):
			if h != HexMap.HOME and Terrain.is_passable(game.hex_map.terrain_at(h)):
				spot = h
				break
		game._right_click(game.hex_map.hex_center(spot))
		return
	if text.begins_with("Select Cedric's men"):
		var lord: Lord = game.lords.values()[0]
		game._set_selected_units(game.units_of(lord.id))
		var target := game.hex_map.hex_center(hexes[0]) if not hexes.is_empty() else Vector2.ZERO
		for e in game.enemies():
			if e.spotted:
				target = e.position
				break
		game._right_click(target)
		return
	if mark.has("card"):
		if game.selected_card < 0:
			var wants: Callable = mark["card"]
			for i in game.deck.hand.size():
				if wants.call(game.deck.hand[i]):
					game.select_card(i)
					return
		elif not hexes.is_empty():
			for h in hexes:
				if game.card_valid_at(game.selected_card, h):
					game.play_card(game.selected_card, h)
					return
			_fail("no marked hex takes the card (%s): %s" % [game.deck.hand[game.selected_card].title(), text])
			game.selected_card = -1
			return
	if mark.has("action"):
		for h in hexes:
			if _act(game, mark["action"], h):
				return
	if mark.has("card") and game.selected_card >= 0:
		return


func _act(game: Game, action: int, h: Vector2i) -> bool:
	game._select_hex(h, true)
	match action:
		ActionButton.Icon.CLAIM:
			if game.can_claim(h):
				game.claim(h)
				return true
		ActionButton.Icon.GRANT:
			var lords := game.grantable_lords(h)
			if not lords.is_empty() and game.can_grant(h, lords[0]):
				game.grant(h, lords[0])
				return true
		ActionButton.Icon.LEVEL:
			if game.can_level_tile(h):
				game.level_tile(h)
				return true
		ActionButton.Icon.CASTLE:
			if game.can_build_castle(h):
				game.build_castle(h)
				return true
		ActionButton.Icon.UPGRADE_CASTLE:
			var c := game.castle_at(h)
			if c != null and game.can_upgrade(c):
				game.upgrade_castle(c)
				return true
	return false
