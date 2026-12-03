extends SceneTree
## Renders the game mid-wave and saves a screenshot. Needs a window (no --headless):
##   godot --path . --script res://tests/screenshot.gd -- <output.png>


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out_path: String = args[0] if not args.is_empty() else "user://screenshot.png"
	var game: Game = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	await process_frame
	game.debug_test_layout()
	# Show the newer pieces: a champion, an improvement, and event/improvement cards.
	var lord: Lord = game.lords.values()[0]
	game._add_retainer(lord, Card.character("Brenna", "castellan"))
	game._build_improvement("church", Vector2i(1, 0))
	game.hex_map.levels[Vector2i(1, 0)] = 3
	game.hex_map.levels[Vector2i(0, 1)] = 2
	# One castle per tier: home at 3, the lord's at 2, any others at 1.
	game.home_castle.level = 3
	for c in game.castles:
		if c.owner_id == lord.id:
			c.level = 2
	game.deck.hand[0] = Card.of_kind(Card.Kind.EVENT, "aid")
	game.deck.hand[1] = Card.of_kind(Card.Kind.IMPROVEMENT, "reliquary")
	game.debug_overlay = true
	game._select_hex(Vector2i(1, 0), true)
	game.start_wave()
	for i in 60 * 7:
		await physics_frame
	game.hud.refresh()
	await process_frame
	await process_frame
	root.get_texture().get_image().save_png(out_path)
	print("saved ", out_path)
	quit()
