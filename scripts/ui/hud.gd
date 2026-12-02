class_name Hud
extends CanvasLayer
## Placeholder UI, built in code: status bar, hand, inspector, end screen, debug panel.

const HELP_TEXT := """Click a card (or press 1-9), then click a hex to play it.
Land: any open hex touching known land.
Character (costs gold): an unowned tile seats a new lord; a lord's tile adds a
retainer, who fights as a champion (lose the champion, lose the trait).
Events: play when you like. Calamities strike the moment they're drawn.
Improvements: play on an owned tile; its owner pays.
Select a card and press Delete to discard it for a new one (costs gold).

Troops come from land: every owned tile trains its own lights, heavies and
knights each build phase, up to its quota. Click a tile to see its quota,
claim it, or grant it to a neighbouring lord. Click your castle to upgrade it.

Drag to select troops. In the build phase, right-click to post them somewhere;
during a wave, right-click to direct them. Enemies wreck improvements they pass.
Right-click one of your castles to station your troops there.
X cancels orders. Space starts the wave. Esc clears selection.
WASD / middle-drag to pan, mouse wheel to zoom. M mutes sound. F1 for debug tools."""

var game: Game

var _status: Label
var _start_button: Button
var _message: Label
var _hand_box: HBoxContainer
var _inspector_title: Label
var _inspector_body: Label
var _inspector_buttons: VBoxContainer
var _end_panel: PanelContainer
var _end_label: Label
var _debug_panel: PanelContainer
var _debug_type: OptionButton
var _drag_layer: Control
var _drag_rect := Rect2()
var _inspector_timer := 0.0


func setup(g: Game) -> void:
	game = g
	_build()
	game.state_changed.connect(refresh, CONNECT_DEFERRED)
	refresh()


func _process(delta: float) -> void:
	if game == null:
		return
	refresh_bar()
	if game.phase == Game.Phase.WAVE:
		_inspector_timer -= delta
		if _inspector_timer <= 0.0:
			_inspector_timer = 0.5
			_refresh_inspector()


func refresh() -> void:
	if game == null:
		return
	_refresh_hand()
	_refresh_inspector()
	refresh_bar()


func refresh_bar() -> void:
	var g := game
	var phase_text := ""
	match g.phase:
		Game.Phase.BUILD:
			phase_text = "BUILD — %ds until wave %d/%d" % [ceili(g.build_time_left), g.wave + 1, Balance.WAVE_COUNT]
		Game.Phase.WAVE:
			phase_text = "WAVE %d/%d — %d enemies left" % [g.wave, Balance.WAVE_COUNT, g.enemies_remaining()]
		Game.Phase.WON:
			phase_text = "VICTORY"
		Game.Phase.LOST:
			phase_text = "DEFEAT"
	var troops := g.troop_totals(HexMap.PLAYER)
	_status.text = "   %s      Gold %d (+%d)      Land %d/%d      Troops %d (quota %d)      Hand %d/%d · Deck %d · Discard %d" % [
		phase_text, g.money, g.income(HexMap.PLAYER),
		g.player_tile_count(), g.player_tile_cap(),
		troops.x, troops.y, g.deck.hand.size(), g.hand_limit(),
		g.deck.draw_pile.size(), g.deck.discard_pile.size(),
	]
	_start_button.visible = g.phase == Game.Phase.BUILD
	_message.text = g.message if g.message_time_left > 0.0 else ""


func set_drag_rect(r: Rect2) -> void:
	_drag_rect = r
	_drag_layer.queue_redraw()


func toggle_debug() -> void:
	_debug_panel.visible = not _debug_panel.visible


func show_end(won: bool) -> void:
	_end_label.text = "Victory! The realm endures." if won else "Your castle has fallen."
	_end_panel.visible = true


# --- Hand --------------------------------------------------------------------

func _refresh_hand() -> void:
	_clear(_hand_box)
	for i in game.deck.hand.size():
		var view := CardView.new()
		view.setup(game.deck.hand[i], i + 1, i == game.selected_card, game.phase == Game.Phase.BUILD)
		view.pressed.connect(game.select_card.bind(i))
		_hand_box.add_child(view)


# --- Inspector ---------------------------------------------------------------

func _refresh_inspector() -> void:
	_clear(_inspector_buttons)
	var g := game
	if not g.selected_units.is_empty():
		_inspect_units()
	elif g.selected_card >= 0 and g.selected_card < g.deck.hand.size():
		_inspect_card(g.deck.hand[g.selected_card])
	elif g.has_selected_hex:
		_inspect_hex(g.selected_hex)
	else:
		_inspector_title.text = "Suzerain"
		_inspector_body.text = HELP_TEXT


func _inspect_units() -> void:
	var g := game
	var counts := {}
	var lord_ids := {}
	for u in g.selected_units:
		var key: String = Balance.UNITS[u.type]["name"]
		counts[key] = counts.get(key, 0) + 1
		if u.owner_id > 0:
			lord_ids[u.owner_id] = true
	_inspector_title.text = "%d troops selected" % g.selected_units.size()
	var lines: Array[String] = [_count_text(counts)]
	for id in lord_ids:
		var lord: Lord = g.lords.get(id)
		if lord != null:
			lines.append("%s's troops: %.0fs of command left" % [lord.lord_name, lord.command_time_left])
	lines.append("")
	lines.append("Build phase: right-click ground to post them there (vassals only on their lord's land). X sends them home.")
	lines.append("During a wave: right-click ground to direct them.")
	lines.append("Right-click one of your castles to station your troops there.")
	_inspector_body.text = "\n".join(lines)
	_add_action("Cancel orders  [X]", g.clear_selected_orders, true)


func _inspect_card(card: Card) -> void:
	var g := game
	_inspector_title.text = card.title()
	_inspector_body.text = card.description() + "\n\nClick a highlighted hex to play it."
	_add_action("Discard and draw a new card (%dg)  [Del]" % Balance.DISCARD_COST,
		func(): g.discard_card(g.selected_card), g.can_discard())


func _inspect_hex(hex: Vector2i) -> void:
	var g := game
	var terrain := g.hex_map.terrain_at(hex)
	var tile_owner := g.hex_map.owner_of(hex)
	var castle := g.castle_at(hex)
	_inspector_title.text = Terrain.NAMES[terrain] + (" — Castle" if castle != null else "")
	var lines: Array[String] = [
		"Yields %d gold" % g.tile_gold(hex),
		_level_line(hex),
		"Owner: %s" % g.owner_name(tile_owner),
		"",
	]
	if g.improvements.has(hex):
		var imp: Dictionary = Balance.IMPROVEMENTS[g.improvements[hex]]
		lines.insert(0, "%s: %s" % [imp["name"], imp["text"]])
	lines.append_array(_quota_lines(hex))
	if castle != null:
		lines.append("")
		lines.append("Castle HP %d/%d · Level %d" % [castle.hp, castle.max_hp, castle.level])
		lines.append("Garrison: " + _unit_counts(g.units_at(castle)))
	if tile_owner > 0 and g.lords.has(tile_owner):
		var lord: Lord = g.lords[tile_owner]
		var troops := g.troop_totals(lord.id)
		lines.append("")
		lines.append("Lord %s (%s)" % [lord.lord_name, lord.trait_id.capitalize()])
		lines.append("Gold %d · Troops %d (quota %d) · Land %d" % [
			lord.gold, troops.x, troops.y, g.hex_map.tiles_owned_by(lord.id).size()])
		var names: Array[String] = []
		for r in lord.retainers:
			names.append("%s (%s)" % [r.character_name, r.trait_id.capitalize()])
		lines.append("Champions: " + (", ".join(names) if not names.is_empty() else "none"))
		lines.append("Spends gold above %d on castle and land upgrades" % Balance.LORD_GOLD_RESERVE)
		if lord.count_trait("steward") > 0:
			lines.append("Pays you %d gold per phase" % (Balance.STEWARD_PAYS_YOU * lord.count_trait("steward")))
		lines.append("Your command time per wave: %.0fs" % lord.command_duration())
		if lord.defiant:
			lines.append("DEFIANT: ignores your summons next wave")
	_inspector_body.text = "\n".join(lines)

	if tile_owner == HexMap.NO_OWNER:
		_add_action("Claim for yourself (%dg)" % Balance.CLAIM_COST, g.claim.bind(hex), g.can_claim(hex))
		for lord in g.grantable_lords(hex):
			_add_action("Grant to %s (%dg)" % [lord.lord_name, Balance.GRANT_COST], g.grant.bind(hex, lord), g.can_grant(hex, lord))
	elif tile_owner == HexMap.PLAYER:
		if castle == null:
			if g.hex_map.level_of(hex) < Balance.TILE_MAX_LEVEL:
				_add_action("Upgrade land to level %d (%dg)" % [g.hex_map.level_of(hex) + 1, Balance.TILE_UPGRADE_COST],
					g.level_tile.bind(hex), g.can_level_tile(hex))
			_add_action("Build castle (%dg)" % Balance.CASTLE_BUILD_COST, g.build_castle.bind(hex), g.can_build_castle(hex))
			var release_text := "Release land" + (" (%dg)" % Balance.RELEASE_COST if Balance.RELEASE_COST > 0 else "")
			_add_action(release_text, g.release.bind(hex), g.can_release(hex))
		else:
			_add_action("Upgrade castle (%dg)" % Balance.CASTLE_UPGRADE_COST, g.upgrade_castle.bind(castle), g.can_upgrade(castle))


## "Land level 2/3 (each level: +2 gold, +1 light)", or a note on castle tiles.
func _level_line(hex: Vector2i) -> String:
	var g := game
	if g.castle_at(hex) != null:
		return "Castle tile: upgrade the castle instead; no improvements"
	var bonus: Dictionary = Balance.TILE_LEVEL_BONUS[g.hex_map.terrain_at(hex)]
	var parts: Array[String] = []
	if bonus["gold"] > 0:
		parts.append("+%d gold" % bonus["gold"])
	for t in Balance.TROOP_TYPES:
		if bonus[t] > 0:
			parts.append("+%d %s" % [bonus[t], (Balance.UNITS[t]["name"] as String).to_lower()])
	return "Land level %d/%d (each level: %s)" % [g.hex_map.level_of(hex), Balance.TILE_MAX_LEVEL, ", ".join(parts)]


## Per type: troops this tile has raised for its owner / quota, and turns to the next one.
func _quota_lines(hex: Vector2i) -> Array[String]:
	var g := game
	var quota := g.tile_quota(hex)
	var owned := g.hex_map.owner_of(hex) != HexMap.NO_OWNER
	var have := g.tile_troops(hex) if owned else {}
	var progress := g.tile_progress(hex) if owned else {}
	var out: Array[String] = ["Raises troops (quota):" if owned else "Would raise (quota):"]
	for t in [Balance.UnitType.LIGHT, Balance.UnitType.HEAVY, Balance.UnitType.KNIGHT]:
		var stats: Dictionary = Balance.UNITS[t]
		if quota[t] <= 0:
			continue
		var every := "every turn" if stats["train_turns"] == 1 else "every %d turns" % stats["train_turns"]
		if not owned:
			out.append("  %s ×%d, one %s" % [stats["name"], quota[t], every])
			continue
		var status := "full"
		if have[t] < quota[t]:
			var left := ceili(stats["train_turns"] - progress[t] - 0.0001)
			status = "next in %d turn%s" % [maxi(1, left), "" if maxi(1, left) == 1 else "s"]
		out.append("  %s %d/%d (%s)" % [stats["name"], have[t], quota[t], status])
	if out.size() == 1:
		out.append("  none")
	return out


func _unit_counts(list: Array) -> String:
	var counts := {}
	for u in list:
		var key: String = Balance.UNITS[u.type]["name"]
		counts[key] = counts.get(key, 0) + 1
	return _count_text(counts)


func _count_text(counts: Dictionary) -> String:
	if counts.is_empty():
		return "none"
	var parts: Array[String] = []
	for k in counts:
		parts.append("%d %s" % [counts[k], k])
	return ", ".join(parts)


func _add_action(text: String, callback: Callable, enabled: bool) -> void:
	var b := _button(text, callback)
	b.disabled = not enabled
	_inspector_buttons.add_child(b)


# --- Construction ------------------------------------------------------------

func _build() -> void:
	# Status bar
	var top := _panel()
	_anchor(top, 0, 0, 1, 0, 0, 0, 0, 40)
	add_child(top)
	var row := HBoxContainer.new()
	top.add_child(row)
	_status = Label.new()
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(_status)
	_start_button = _button("Start wave  [Space]", game.start_wave)
	row.add_child(_start_button)

	# Transient message
	_message = Label.new()
	_anchor(_message, 0.5, 0, 0.5, 0, -400, 50, 400, 76)
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_message.add_theme_font_size_override("font_size", 18)
	_message.add_theme_color_override("font_outline_color", Color.BLACK)
	_message.add_theme_constant_override("outline_size", 5)
	add_child(_message)

	# Inspector
	var insp := _panel()
	_anchor(insp, 1, 0, 1, 0, -360, 50, -10, 50)
	add_child(insp)
	var iv := VBoxContainer.new()
	insp.add_child(iv)
	_inspector_title = Label.new()
	_inspector_title.add_theme_font_size_override("font_size", 18)
	iv.add_child(_inspector_title)
	_inspector_body = Label.new()
	_inspector_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_inspector_body.custom_minimum_size = Vector2(340, 0)
	iv.add_child(_inspector_body)
	_inspector_buttons = VBoxContainer.new()
	iv.add_child(_inspector_buttons)

	# Hand
	var hand_panel := _panel()
	_anchor(hand_panel, 0, 1, 0, 1, 10, -178, 10, -10)
	add_child(hand_panel)
	_hand_box = HBoxContainer.new()
	hand_panel.add_child(_hand_box)

	# End screen
	_end_panel = _panel()
	_anchor(_end_panel, 0.5, 0.5, 0.5, 0.5, -200, -70, 200, 70)
	_end_panel.visible = false
	add_child(_end_panel)
	var ev := VBoxContainer.new()
	ev.alignment = BoxContainer.ALIGNMENT_CENTER
	_end_panel.add_child(ev)
	_end_label = Label.new()
	_end_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_end_label.add_theme_font_size_override("font_size", 26)
	ev.add_child(_end_label)
	ev.add_child(_button("Play again", _restart))

	_build_debug_panel()

	# Selection box overlay
	_drag_layer = Control.new()
	_anchor(_drag_layer, 0, 0, 1, 1, 0, 0, 0, 0)
	_drag_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_drag_layer.draw.connect(_draw_drag)
	add_child(_drag_layer)


func _build_debug_panel() -> void:
	_debug_panel = _panel()
	_anchor(_debug_panel, 0, 0, 0, 0, 10, 50, 250, 50)
	_debug_panel.visible = false
	add_child(_debug_panel)
	var v := VBoxContainer.new()
	_debug_panel.add_child(v)
	var title := Label.new()
	title.text = "Debug  [F1]"
	v.add_child(title)

	_debug_type = OptionButton.new()
	_debug_type.focus_mode = Control.FOCUS_NONE
	for t in [Balance.UnitType.LIGHT, Balance.UnitType.HEAVY, Balance.UnitType.KNIGHT]:
		_debug_type.add_item("Spawn enemy " + Balance.UNITS[t]["name"], t)
	v.add_child(_debug_type)
	var dirs := HBoxContainer.new()
	v.add_child(dirs)
	for d in Waves.DIRECTIONS:
		dirs.add_child(_button("5 " + d, func(): game.debug_spawn(d, _debug_type.get_selected_id(), 5)))

	var speeds := HBoxContainer.new()
	v.add_child(speeds)
	for s in [0.5, 1.0, 2.0, 4.0]:
		speeds.add_child(_button("%sx" % s, func(): Engine.time_scale = s))

	var overlay := CheckBox.new()
	overlay.text = "Show targets"
	overlay.focus_mode = Control.FOCUS_NONE
	overlay.toggled.connect(func(on: bool): game.debug_overlay = on)
	v.add_child(overlay)
	v.add_child(_button("Test layout", game.debug_test_layout))
	v.add_child(_button("+200 gold", game.debug_add_gold))


func _draw_drag() -> void:
	if _drag_rect.has_area():
		_drag_layer.draw_rect(_drag_rect, Color(1, 1, 1, 0.12))
		_drag_layer.draw_rect(_drag_rect, Color(1, 1, 1, 0.7), false, 1.0)


func _restart() -> void:
	Engine.time_scale = 1.0
	get_tree().reload_current_scene()


func _panel() -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.11, 0.12, 0.15, 0.94)
	sb.set_content_margin_all(8)
	sb.set_corner_radius_all(4)
	p.add_theme_stylebox_override("panel", sb)
	return p


func _button(text: String, callback: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(callback)
	return b


func _clear(container: Node) -> void:
	for c in container.get_children():
		container.remove_child(c)
		c.queue_free()


func _anchor(c: Control, l: float, t: float, r: float, b: float, ol: float, ot: float, or_: float, ob: float) -> void:
	c.anchor_left = l
	c.anchor_top = t
	c.anchor_right = r
	c.anchor_bottom = b
	c.offset_left = ol
	c.offset_top = ot
	c.offset_right = or_
	c.offset_bottom = ob
