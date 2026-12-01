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
	game.recruit(game.home_castle, Balance.UnitType.HEAVY)
	game.recruit(game.home_castle, Balance.UnitType.LIGHT)
	game.debug_overlay = true
	game._select_hex(HexMap.HOME, true)
	game.start_wave()
	for i in 60 * 7:
		await physics_frame
	game.hud.refresh()
	await process_frame
	await process_frame
	root.get_texture().get_image().save_png(out_path)
	print("saved ", out_path)
	quit()
