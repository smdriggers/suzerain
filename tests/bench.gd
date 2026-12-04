extends SceneTree
## Frame-time benchmark for big fights. Needs a window (no --headless):
##   godot --path . --script res://tests/bench.gd
## About 300 soldiers in three clumps on a late-game sized map. Prints frame rate, time
## spent in game logic per physics tick, GPU time and draw calls over 8 seconds.
## BENCH=mountains makes the map a maze; noushadow, split2, nossao, nohp switch off
## render features to compare.


## Times every _physics_process callback in a tick: one runs first, one last.
class Bracket extends Node:
	static var t0 := 0
	static var total := 0
	static var ticks := 0
	var is_end := false

	func _physics_process(_d: float) -> void:
		if is_end:
			total += Time.get_ticks_usec() - t0
			ticks += 1
		else:
			t0 = Time.get_ticks_usec()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var game: Game = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	await process_frame
	game.debug_test_layout()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	# A late-game sized map: radius 6 of mixed land, much of it upgraded.
	var terrains := [Terrain.Type.PLAINS, Terrain.Type.WOODS, Terrain.Type.HILLS, Terrain.Type.PLAINS, Terrain.Type.MOUNTAINS]
	if OS.get_environment("BENCH").contains("mountains"):
		# A maze of mountains: two in five tiles.
		terrains = [Terrain.Type.PLAINS, Terrain.Type.WOODS, Terrain.Type.MOUNTAINS, Terrain.Type.HILLS, Terrain.Type.MOUNTAINS]
	for h in HexCoord.in_radius(HexMap.HOME, 6):
		if not game.hex_map.is_placed(h):
			game.hex_map.place_tile(h, terrains[rng.randi() % terrains.size()])
		if HexCoord.distance(HexMap.HOME, h) <= 4 and game.hex_map.is_passable_hex(h):
			game.hex_map.levels[h] = 1 + rng.randi() % 3
	for h in HexCoord.in_radius(HexMap.HOME, 2):
		if game.hex_map.terrain_at(h) == Terrain.Type.MOUNTAINS and h != HexMap.HOME:
			game.hex_map.place_tile(h, Terrain.Type.PLAINS, game.hex_map.owner_of(h))
	game.start_wave()
	game._spawn_queue.clear()
	var types := [Balance.UnitType.LIGHT, Balance.UnitType.LIGHT, Balance.UnitType.HEAVY, Balance.UnitType.KNIGHT]
	var friendly_n := int(OS.get_environment("BENCH_F")) if OS.get_environment("BENCH_F") != "" else 110
	var enemy_n := int(OS.get_environment("BENCH_E")) if OS.get_environment("BENCH_E") != "" else 190
	for i in friendly_n:
		game._spawn_friendly(types[i % types.size()], game.home_castle, HexMap.HOME)
	# Three enemy clumps, like a late wave arriving from several sides.
	var clumps: Array = []
	for h in HexCoord.in_radius(HexMap.HOME, 5):
		if HexCoord.distance(HexMap.HOME, h) == 5 and game.hex_map.is_passable_hex(h):
			clumps.append(h)
	for i in enemy_n:
		var h: Vector2i = clumps[(i % 3) * clumps.size() / 3]
		var p: Vector2 = game.hex_map.hex_center(h) + Vector2(rng.randf_range(-30, 30), rng.randf_range(-30, 30))
		if not game.hex_map.is_passable_at(p):
			p = game.hex_map.hex_center(h)
		var e := game.spawn_enemy(types[i % types.size()], p)
		e.max_hp *= 3.0
		e.hp = e.max_hp
	# Frame the whole fight.
	for i in 30:
		await process_frame
	var mode := OS.get_environment("BENCH")
	if mode.contains("noushadow"):
		for u in game.units:
			for mi in u.find_children("*", "MeshInstance3D", true, false):
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if mode.contains("split2"):
		var sun := game.find_child("Sun", true, false) as DirectionalLight3D
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	if mode.contains("nossao"):
		var we := game.find_children("*", "WorldEnvironment", true, false)[0] as WorldEnvironment
		we.environment.ssao_enabled = false
	if mode.contains("nohp"):
		for u in game.units:
			u._hp_bar.hide()
			u._hp_bar.set_process(false)
	print("units: %d (enemies %d)" % [game.units.size(), game.enemies().size()])
	var b0: Node = Bracket.new()
	b0.process_physics_priority = -100000
	var b1: Node = Bracket.new()
	b1.is_end = true
	b1.process_physics_priority = 100000
	root.add_child(b0)
	root.add_child(b1)
	var frames := 0
	var proc := 0.0
	var phys := 0.0
	var draws := 0.0
	var gpu := 0.0
	var rcpu := 0.0
	var vp := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	var start := Time.get_ticks_usec()
	while Time.get_ticks_usec() - start < 8_000_000:
		await process_frame
		frames += 1
		proc += Performance.get_monitor(Performance.TIME_PROCESS)
		phys += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
		rcpu += RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.get_frame_setup_time_cpu()
		draws += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	var secs := (Time.get_ticks_usec() - start) / 1e6
	print("frames %d in %.1fs: %.1f fps, %.2f ms/frame" % [frames, secs, frames / secs, secs * 1000.0 / frames])
	print("  process %.2f ms  physics %.2f ms  draw calls %d  units left %d" % [
		proc * 1000.0 / frames, phys * 1000.0 / frames, int(draws / frames), game.units.size()])
	print("  render cpu %.2f ms  gpu %.2f ms" % [rcpu / frames, gpu / frames])
	print("  all _physics_process: %.2f ms per tick over %d ticks" % [Bracket.total / 1000.0 / Bracket.ticks, Bracket.ticks])
	quit()
