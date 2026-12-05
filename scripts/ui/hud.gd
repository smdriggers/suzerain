class_name Hud
extends CanvasLayer
## The UI, built in code: status bar, hand, inspector, pause menu, end screen, debug panel.

## Space between cards in the hand.
const HAND_GAP := 4
const HELP_TEXT := """Survive 50 waves. You lose if your home castle falls.

EACH ROUND
Build phase: the hourglass counts down. Play cards, spend gold, set up. Space starts the wave early.
Wave: enemies march in from the map's edge on the nearest castle. Troops and castles fight back.

CARDS
Click a card (or press 1-9), then click a highlighted hex. Events that need no tile (Harvest, Crusade, Hoard) play as soon as you click them.
Each build phase, click the draw pile (or press C) for your 2 free cards. More cost 5 gold each. You can hold 8.
Select a card and press Delete to discard it for free.
• Land: place it on any open hex touching land you know. Mountains block movement.
• Character (costs gold): on an unowned tile they become a lord with a castle and their own troops; on a lord's tile they join as a champion and add their trait; on your own castle they become your champion.
• Improvement: build on an owned tile; its owner pays.
• Event: play when you like, some even mid-wave. Calamities strike the moment they're drawn.

LAND, GOLD AND TROOPS
Every tile you own gives gold each build phase and trains its own lights, heavies and knights up to its quota. Troops cost no gold.
You can own only so many tiles yourself (more with extra castles); land past that limit can be given to your vassals.
Click a tile to claim it, grant it to a neighbouring lord, upgrade it or build a castle. Upgrading land or a castle raises its gold and the troops it trains.

BATTLE
Lights beat heavies, heavies beat knights, knights beat lights. Each fights better on its own terrain: lights in woods, heavies on hills, knights on plains.
Your vassals defend only their own land. You can command their troops for a few seconds each wave.

CONTROLS
Click or drag: select troops. Double-click a soldier: select every soldier of that kind on screen.
Right-click: direct the selected troops (posts them in the build phase). Right-click your castle: station them there. X cancels orders.
Stances for your own troops: Q aggressive, E defensive (stay within a hex and a half), R stand ground, T no attack. Troops only go where you've explored.
Space: start the wave.  P: pause.  Esc: clear the selection, or open the menu.  H: this page.
WASD, arrows or middle-drag: pan.  Mouse wheel: zoom.  M: mute.  F1: debug tools (F2 unlimited gold, F3 unlimited build time)."""

var game: Game

## Stance buttons for selected troops: label, stance, what it does (tooltip).
const STANCE_BUTTONS := [
	["Aggressive  [Q]", Unit.Stance.AGGRESSIVE, "Answer any enemy that comes near their post or castle."],
	["Defensive  [E]", Unit.Stance.DEFENSIVE, "Fight only within a hex and a half of their post or castle, then come back."],
	["Stand ground  [R]", Unit.Stance.STAND_GROUND, "Hold this spot: fight only enemies within reach, never chase."],
	["No attack  [T]", Unit.Stance.NO_ATTACK, "Never fight, even when hit. For pulling troops back."],
]

var _status: Label
var _start_button: Button
var _pause_button: Button
var _inspector_panel: PanelContainer
## The pause screen: a dimmed, click-blocking layer with a panel that shows one of
## the Overlay pages.
enum Overlay { NONE, PAUSED, MENU, HOW_TO }
var _overlay := Overlay.NONE
var _overlay_layer: Control
var _overlay_box: VBoxContainer
var _message: Label
var _hover_hint: Label
## The big countdown to the next wave, shown in the build phase.
var _clock: Label
var _hourglass: Hourglass
var _hand_box: HBoxContainer
var _inspector_title: Label
var _inspector_body: Label
var _inspector_buttons: VBoxContainer
var _end_panel: PanelContainer
## Ancient Hoard: the cards to choose from, and which ones it was built for.
var _choice_panel: PanelContainer
var _choice_row: HBoxContainer
var _shown_choices: Array[Card] = []
var _end_label: Label
## Under the end title: on defeat, the wave you fell on.
var _end_detail: Label
var _debug_panel: PanelContainer
var _debug_type: OptionButton
var _debug_gold_box: CheckBox
var _debug_build_box: CheckBox
var _drag_layer: Control
var _drag_rect := Rect2()
var _inspector_timer := 0.0
var _draw_pile: PileView
var _discard_pile: PileView
## Cards in flight between the piles and the hand are drawn here, above everything.
var _fly_layer: Control
## The hand and discard pile as last shown, to see what was drawn, played or discarded.
var _shown_hand: Array[Card] = []
var _shown_discard: Array[Card] = []
## Cards flying in from the draw pile: their hand slot stays hidden until they land.
var _arriving: Dictionary = {}
## Icon buttons for the selected tile's actions, floating over the tile.
var _tile_bar: PanelContainer
var _tile_actions: HBoxContainer
var _tile_bar_hex := Vector2i.ZERO
## The tutorial: Sir Guillaume's panel, and the gold boxes round what he points at.
var _narrator: PanelContainer
var _narrator_text: Label
var _narrator_button: Button
var _highlight_layer: Control
var _highlights: Array[Rect2] = []
var _tutorial_end: PanelContainer
## The narrator panel's bottom edge, this far above the bottom of the screen (over the hand).
const NARRATOR_BOTTOM := 186.0


func setup(g: Game) -> void:
	game = g
	_build()
	game.state_changed.connect(refresh, CONNECT_DEFERRED)
	refresh()


func _process(delta: float) -> void:
	if game == null:
		return
	refresh_bar()
	_place_tile_bar()
	_place_hover_hint()
	_update_highlights()
	if game.phase == Game.Phase.WAVE:
		_inspector_timer -= delta
		if _inspector_timer <= 0.0:
			_inspector_timer = 0.5
			_refresh_inspector()


func refresh() -> void:
	if game == null:
		return
	_refresh_tile_bar()
	_refresh_hand()
	_refresh_inspector()
	_refresh_choice()
	refresh_bar()


## Lays out an Ancient Hoard's cards; clicking one takes it into your hand.
func _refresh_choice() -> void:
	var choices := game.hoard_choices
	_choice_panel.visible = not choices.is_empty()
	if choices == _shown_choices:
		return
	_shown_choices = choices.duplicate()
	_clear(_choice_row)
	for card in choices:
		var view := CardView.new()
		view.setup(card, 0, false, true)
		view.pressed.connect(game.take_hoard.bind(card))
		_choice_row.add_child(view)


func refresh_bar() -> void:
	var g := game
	var phase_text := ""
	match g.phase:
		Game.Phase.BUILD:
			phase_text = "BUILD — next wave %d/%d" % [g.wave + 1, Balance.WAVE_COUNT]
		Game.Phase.WAVE:
			phase_text = "WAVE %d/%d — %d enemies left" % [g.wave, Balance.WAVE_COUNT, g.enemies_remaining()]
		Game.Phase.WON:
			phase_text = "VICTORY"
		Game.Phase.LOST:
			phase_text = "DEFEAT"
	var troops := g.troop_totals(HexMap.PLAYER)
	_status.text = "   %s      Gold %d (+%d)      Land %d/%d      Troops %d (quota %d)      Hand %d/%d" % [
		phase_text, g.money, g.income(HexMap.PLAYER),
		g.player_tile_count(), g.player_tile_cap(),
		troops.x, troops.y, g.deck.hand.size(), g.hand_limit(),
	]
	_start_button.visible = g.phase == Game.Phase.BUILD
	var offer := ""
	if g.can_buy_draw():
		offer = ("Take %d free" % g.free_draws) if g.free_draws > 0 else ("+1 for %dg" % Balance.DRAW_COST)
	_draw_pile.set_state(g.deck.draw_pile.size(), null, offer)
	_discard_pile.set_state(g.deck.discard_pile.size(), g.deck.discard_pile.back() if not g.deck.discard_pile.is_empty() else null)
	_message.text = g.message if g.message_time_left > 0.0 else ""
	# The debug boxes follow F2 / F3 too.
	_debug_gold_box.set_pressed_no_signal(g.debug_infinite_gold)
	_debug_build_box.set_pressed_no_signal(g.debug_infinite_build)
	_clock.visible = g.phase == Game.Phase.BUILD
	if _clock.visible:
		var secs := ceili(g.build_time_left)
		_clock.text = "Wave %d in %d:%02d" % [g.wave + 1, secs / 60, secs % 60] if not g.build_timer_frozen() 			else "Wave %d: press Space" % (g.wave + 1)
		_hourglass.fraction = g.build_time_left / Balance.BUILD_PHASE_SECONDS
		# Warms from parchment to amber to red as the wave nears.
		var warn := Color("f2e6c8")
		if secs <= 5:
			warn = Color("ff5a4a") if int(g.build_time_left * 4.0) % 2 == 0 else Color("ffb0a0")
		elif secs <= 10:
			warn = Color("ffb347")
		_clock.add_theme_color_override("font_color", warn)
		_hourglass.sand_color = Hourglass.SAND if secs > 10 else warn
	_hourglass.visible = _clock.visible


func set_drag_rect(r: Rect2) -> void:
	_drag_rect = r
	_drag_layer.queue_redraw()


func toggle_debug() -> void:
	_debug_panel.visible = not _debug_panel.visible


func show_end(won: bool) -> void:
	_end_label.text = "Victory! The realm endures." if won else "Your castle has fallen."
	# Decided (Dec 3): defeat says which wave you fell on.
	_end_detail.text = "All %d waves survived" % Balance.WAVE_COUNT if won 		else "You fell on wave %d of %d" % [game.wave, Balance.WAVE_COUNT]
	_end_panel.visible = true


# --- Hand --------------------------------------------------------------------

func _refresh_hand() -> void:
	var deck := game.deck
	# Where each card sat, so cards that leave the hand fly from their slot.
	var slots := {}
	for v in _hand_box.get_children():
		slots[(v as CardView).card] = Rect2(v.global_position, v.size)
	_clear(_hand_box)
	# A hand over its limit (gift cards) overlaps so it keeps a full hand's width.
	var room := game.hand_limit()
	var gap := HAND_GAP
	if deck.hand.size() > room:
		gap = int(floor((room * CardView.SIZE.x + (room - 1) * HAND_GAP - deck.hand.size() * CardView.SIZE.x) / (deck.hand.size() - 1)))
	_hand_box.add_theme_constant_override("separation", gap)
	var fresh: Array[CardView] = []
	for i in deck.hand.size():
		var card := deck.hand[i]
		var view := CardView.new()
		view.setup(card, i + 1, i == game.selected_card, game.card_playable_now(card))
		view.pressed.connect(game.select_card.bind(i))
		_hand_box.add_child(view)
		if not _shown_hand.has(card):
			_arriving[card] = true
			fresh.append(view)
		if _arriving.has(card):
			view.modulate.a = 0.0
	# Played and discarded cards fly to the discard pile.
	for card in _shown_hand:
		if not deck.hand.has(card) and deck.discard_pile.has(card) and slots.has(card):
			_fly(card, slots[card], _discard_pile.card_rect(), 0.0, 0.3)
	# Calamities go from the draw pile to the middle of the screen, then to the discard.
	var shown := 0
	for card in deck.discard_pile:
		if not _shown_discard.has(card) and not _shown_hand.has(card):
			_fly_calamity(card, shown * 0.6)
			shown += 1
	for i in fresh.size():
		_fly_in(fresh[i], 0.08 * i + shown * 0.6)
	_shown_hand = deck.hand.duplicate()
	_shown_discard = deck.discard_pile.duplicate()


## A card face that flies from one screen rect to another, then disappears.
func _fly(card: Card, from: Rect2, to: Rect2, delay: float, time: float, vanish := true) -> Control:
	var ghost := CardView.new()
	ghost.setup(card, 0, false, true)
	ghost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ghost.size = CardView.SIZE
	ghost.position = from.position
	ghost.scale = from.size / CardView.SIZE
	ghost.visible = delay <= 0.0
	_fly_layer.add_child(ghost)
	var tw := ghost.create_tween()
	if delay > 0.0:
		tw.tween_interval(delay)
		tw.tween_callback(ghost.show)
	tw.tween_property(ghost, "position", to.position, time).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tw.parallel().tween_property(ghost, "scale", to.size / CardView.SIZE, time)
	if vanish:
		tw.tween_callback(ghost.queue_free)
	return ghost


## A drawn card flies from the draw pile into its slot in the hand.
## The hand may be rebuilt while the card is in the air, so its slot is looked up again
## after layout and on landing; the slot is always revealed in the end.
func _fly_in(view: CardView, delay: float) -> void:
	var card := view.card
	await get_tree().process_frame
	var slot := _view_for(card)
	if slot != null:
		var ghost := _fly(card, _draw_pile.card_rect(), Rect2(slot.global_position, slot.size), delay, 0.35)
		await ghost.tree_exited
	_arriving.erase(card)
	slot = _view_for(card)
	if slot != null:
		slot.modulate.a = 1.0


func _view_for(card: Card) -> CardView:
	for v in _hand_box.get_children():
		if (v as CardView).card == card and not v.is_queued_for_deletion():
			return v
	return null


## A calamity is shown big in the middle of the screen before it goes to the discard pile.
func _fly_calamity(card: Card, delay: float) -> void:
	var middle_size := CardView.SIZE * 1.6
	var middle := Rect2(get_viewport().get_visible_rect().size * 0.5 - middle_size * 0.5, middle_size)
	var ghost := _fly(card, _draw_pile.card_rect(), middle, delay, 0.35, false)
	var tw := ghost.create_tween()
	tw.tween_interval(delay + 0.35 + 1.1)
	tw.tween_property(ghost, "position", _discard_pile.card_rect().position, 0.35).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tw.parallel().tween_property(ghost, "scale", _discard_pile.card_rect().size / CardView.SIZE, 0.35)
	tw.tween_callback(ghost.queue_free)


# --- Inspector ---------------------------------------------------------------

func _refresh_inspector() -> void:
	_clear(_inspector_buttons)
	var g := game
	_inspector_panel.visible = true
	if not g.selected_units.is_empty():
		_inspect_units()
	elif g.selected_card >= 0 and g.selected_card < g.deck.hand.size():
		_inspect_card(g.deck.hand[g.selected_card])
	elif g.has_selected_hex:
		_inspect_hex(g.selected_hex)
	else:
		_inspector_panel.visible = false


# --- Pause and menu ----------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.is_pressed() and not event.is_echo()):
		return
	var key := (event as InputEventKey).keycode
	if key == KEY_P and game.is_running():
		toggle_pause()
	elif key == KEY_H:
		show_overlay(Overlay.NONE if _overlay == Overlay.HOW_TO else Overlay.HOW_TO)
	elif (key == KEY_ENTER or key == KEY_KP_ENTER) and _overlay == Overlay.NONE and game.tutorial_running() \
			and game.tutorial.current_kind() == "say":
		game.tutorial.dismiss()
	elif key == KEY_ESCAPE:
		if _overlay == Overlay.HOW_TO:
			show_overlay(Overlay.MENU)
		elif _overlay != Overlay.NONE:
			show_overlay(Overlay.NONE)
		elif _has_selection():
			return  # the game clears it
		else:
			show_overlay(Overlay.MENU)
	else:
		return
	get_viewport().set_input_as_handled()


func _has_selection() -> bool:
	return game.selected_card >= 0 or not game.selected_units.is_empty() or game.has_selected_hex


func toggle_pause() -> void:
	show_overlay(Overlay.NONE if _overlay != Overlay.NONE else Overlay.PAUSED)


func is_paused() -> bool:
	return _overlay != Overlay.NONE


## Shows a pause page (the game is paused while any is up), or resumes with NONE.
func show_overlay(page: int) -> void:
	_overlay = page
	get_tree().paused = page != Overlay.NONE
	_overlay_layer.visible = page != Overlay.NONE
	_pause_button.text = "Resume  [P]" if page != Overlay.NONE else "Pause  [P]"
	_clear(_overlay_box)
	match page:
		Overlay.PAUSED:
			_overlay_title("Paused")
			_overlay_button("Resume  [P]", show_overlay.bind(Overlay.NONE))
			_overlay_button("Menu  [Esc]", show_overlay.bind(Overlay.MENU))
		Overlay.MENU:
			_overlay_title("Suzerain")
			if game.is_running():
				_overlay_button("Resume", show_overlay.bind(Overlay.NONE))
			_overlay_button("How to play  [H]", show_overlay.bind(Overlay.HOW_TO))
			if game.tutorial_running():
				_overlay_button("Skip tutorial", _skip_tutorial)
			else:
				_overlay_button("Tutorial", _start_tutorial)
			_overlay_button("Restart this game", _restart.bind(true))
			_overlay_button("New game", _restart.bind(false))
			_overlay_button("Quit to desktop", func(): get_tree().quit())
		Overlay.HOW_TO:
			_overlay_title("How to play")
			var scroll := ScrollContainer.new()
			scroll.custom_minimum_size = Vector2(640, 420)
			scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
			var text := Label.new()
			text.text = HELP_TEXT
			text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			text.custom_minimum_size = Vector2(620, 0)
			scroll.add_child(text)
			# A dark inset so the text reads cleanly over the wood grain.
			var inset := PanelContainer.new()
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color(0.1, 0.06, 0.03, 0.72)
			sb.set_corner_radius_all(3)
			sb.set_content_margin_all(12)
			inset.add_theme_stylebox_override("panel", sb)
			inset.add_child(scroll)
			_overlay_box.add_child(inset)
			_overlay_button("Back", show_overlay.bind(Overlay.MENU))


func _overlay_title(text: String) -> void:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 30)
	l.add_theme_constant_override("outline_size", 6)
	_overlay_box.add_child(l)


func _overlay_button(text: String, callback: Callable) -> void:
	var b := _button(text, callback)
	b.custom_minimum_size = Vector2(260, 40)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.add_theme_font_size_override("font_size", 18)
	_overlay_box.add_child(b)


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
			if g.crusading():
				lines.append("%s's troops: unlimited command (Crusade)" % lord.lord_name)
			else:
				lines.append("%s's troops: %.0fs of command left" % [lord.lord_name, lord.command_time_left])
	var stances := {}
	var any_mine := false
	for u in g.selected_units:
		if u.owner_id == HexMap.PLAYER:
			any_mine = true
			stances[Unit.STANCE_NAMES[u.stance]] = stances.get(Unit.STANCE_NAMES[u.stance], 0) + 1
	if any_mine:
		lines.append("Stance: " + _count_text(stances))
	lines.append("")
	lines.append("Build phase: right-click ground to post them there (vassals only on their lord's land). X sends them home.")
	lines.append("During a wave: right-click ground to direct them.")
	lines.append("Right-click one of your castles to station your troops there.")
	_inspector_body.text = "\n".join(lines)
	_add_action("Cancel orders  [X]", g.clear_selected_orders, true)
	var why := "" if any_mine else "Vassal troops fight their lord's way. Stances are for your own troops."
	for s in STANCE_BUTTONS:
		_add_action(s[0], g.set_selected_stance.bind(s[1]), any_mine, why if why != "" else s[2])


func _inspect_card(card: Card) -> void:
	var g := game
	_inspector_title.text = card.title()
	_inspector_body.text = card.description() + "\n\nClick a highlighted hex to play it."
	_add_action("Discard  [Del]",
		func(): g.discard_card(g.selected_card), g.can_discard(), g.why_not_discard())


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
		if castle.owner_id == HexMap.PLAYER:
			var mine: Array[String] = []
			for r in g.player_retainers:
				mine.append("%s (%s)" % [r.character_name, r.trait_id.capitalize()])
			lines.append("Your champions: " + (", ".join(mine) if not mine.is_empty() else "none — play a character here"))
	if tile_owner > 0 and g.lords.has(tile_owner):
		var lord: Lord = g.lords[tile_owner]
		var troops := g.troop_totals(lord.id)
		lines.append("")
		lines.append("%s (%s)" % [lord.title(), lord.trait_id.capitalize()])
		lines.append("Gold %d · Troops %d (quota %d) · Land %d" % [
			lord.gold, troops.x, troops.y, g.hex_map.tiles_owned_by(lord.id).size()])
		var names: Array[String] = []
		for r in lord.retainers:
			names.append("%s (%s)" % [r.character_name, r.trait_id.capitalize()])
		lines.append("Champions: " + (", ".join(names) if not names.is_empty() else "none"))
		lines.append("Spends gold above %d on castle and land upgrades" % Balance.LORD_GOLD_RESERVE)
		if lord.count_trait("steward") > 0:
			lines.append("Pays you %d gold per phase" % (Balance.STEWARD_PAYS_YOU * lord.count_trait("steward")))
		lines.append("Your command time per wave: %.0fs" % g.vassal_command_duration(lord))
		if lord.favor_bonus > 0.0:
			lines.append("Favor: +%.0fs next wave" % lord.favor_bonus)
		if lord.defiant:
			lines.append("DEFIANT: ignores your summons next wave")
	if _tile_actions.get_child_count() > 0:
		lines.append("")
		lines.append("Actions: the buttons over the tile (hover one to see what it does).")
	_inspector_body.text = "\n".join(lines)


# --- Tile actions ------------------------------------------------------------

## Rebuilds the icon buttons over the selected tile (build phase only).
func _refresh_tile_bar() -> void:
	_clear(_tile_actions)
	var g := game
	if g.phase != Game.Phase.BUILD or not g.has_selected_hex or not g.selected_units.is_empty() or g.selected_card >= 0:
		_tile_bar.visible = false
		return
	var hex := g.selected_hex
	_tile_bar_hex = hex
	var tile_owner := g.hex_map.owner_of(hex)
	var castle := g.castle_at(hex)
	if tile_owner == HexMap.NO_OWNER:
		_tile_action(ActionButton.Icon.CLAIM, "Claim this land for yourself.\nYou get its gold and it raises troops for your nearest castle.",
			Balance.CLAIM_COST, Game.PLAYER_COLOR, g.claim.bind(hex), g.why_not_claim(hex))
		for lord in g.grantable_lords(hex):
			_tile_action(ActionButton.Icon.GRANT, "Grant this land to %s.\nThey get its gold and it raises troops for them." % lord.lord_name,
				Balance.GRANT_COST, lord.color, g.grant.bind(hex, lord), g.why_not_grant(hex, lord))
	elif tile_owner == HexMap.PLAYER:
		if castle == null:
			if g.hex_map.level_of(hex) < Balance.TILE_MAX_LEVEL:
				_tile_action(ActionButton.Icon.LEVEL, "Upgrade the land to level %d.\n%s" % [g.hex_map.level_of(hex) + 1, _level_line(hex)],
					Balance.TILE_UPGRADE_COST, Color.WHITE, g.level_tile.bind(hex), g.why_not_level_tile(hex))
			var castle_build_tip := "Build a castle here.\nTroops can report to it, and it shoots at enemies in range."
			if g.hex_map.level_of(hex) > 1:
				castle_build_tip += "\nThis land's upgrades (level %d) will be lost: a castle tile grows by upgrading the castle." % g.hex_map.level_of(hex)
			_tile_action(ActionButton.Icon.CASTLE, castle_build_tip,
				Balance.CASTLE_BUILD_COST, Color.WHITE, g.build_castle.bind(hex), g.why_not_build_castle(hex))
			_tile_action(ActionButton.Icon.RELEASE, "Release this land: it lies fallow, unowned.",
				Balance.RELEASE_COST, Color.WHITE, g.release.bind(hex), g.why_not_release(hex))
		else:
			var castle_tip := "Upgrade the castle to level %d: more HP, harder arrows, more troops." % (castle.level + 1)
			if castle.owner_id == HexMap.PLAYER and castle.level + 1 == Balance.CASTLE_MAX_LEVEL:
				castle_tip += "
Top level: you can hold %d more land." % Balance.CAP_PER_MAX_CASTLE
			_tile_action(ActionButton.Icon.UPGRADE_CASTLE, castle_tip,
				Balance.CASTLE_UPGRADE_COST, Color.WHITE, g.upgrade_castle.bind(castle), g.why_not_upgrade(castle))
	_tile_bar.visible = _tile_actions.get_child_count() > 0
	_tile_bar.reset_size()
	_place_tile_bar()


## `why_not`: why the action can't be taken now ("" if it can); shown in the tooltip.
func _tile_action(id: int, tip: String, cost: int, col: Color, callback: Callable, why_not: String) -> void:
	var b := ActionButton.new()
	if why_not != "":
		tip += "\n\nCan't right now: " + why_not
	b.setup(id, tip, "%dg" % cost if cost > 0 else "free", col, why_not == "")
	b.pressed.connect(callback)
	_tile_actions.add_child(b)


## Shows why the selected card can't go where the mouse is.
func _place_hover_hint() -> void:
	var why := game.hover_reason
	_hover_hint.visible = why != ""
	if not _hover_hint.visible:
		return
	if _hover_hint.text != why:
		_hover_hint.text = why
		_hover_hint.reset_size()
	var p := get_viewport().get_mouse_position() + Vector2(18, 18)
	var screen := get_viewport().get_visible_rect().size
	p.x = minf(p.x, screen.x - _hover_hint.size.x - 8)
	p.y = minf(p.y, screen.y - _hover_hint.size.y - 8)
	_hover_hint.position = p


## Keeps the action bar floating just above the selected tile.
func _place_tile_bar() -> void:
	if not _tile_bar.visible or _tile_actions.get_child_count() == 0:
		return
	var center := game.hex_map.hex_center(_tile_bar_hex)
	if not game.camera.is_visible_point(center, 0.9):
		return
	var p := game.camera.screen_point(center, 0.9)
	_tile_bar.position = (p - Vector2(_tile_bar.size.x * 0.5, _tile_bar.size.y)).round()


## "Land level 2/3 (next level: +2 gold, +1 knight)", or a note on castle tiles.
func _level_line(hex: Vector2i) -> String:
	var g := game
	if g.castle_at(hex) != null:
		return "Castle tile: upgrade the castle instead; no improvements"
	var level := g.hex_map.level_of(hex)
	if level >= Balance.TILE_MAX_LEVEL:
		return "Land level %d/%d (fully upgraded)" % [level, Balance.TILE_MAX_LEVEL]
	var terrain := g.hex_map.terrain_at(hex)
	var parts: Array[String] = []
	var gold: int = Balance.TILE_LEVEL_BONUS[terrain]["gold"]
	if gold > 0:
		parts.append("+%d gold" % gold)
	var step := Balance.next_level_troops(terrain, level)
	for t in Balance.TROOP_TYPES:
		var n: int = step.get(t, 0)
		if n > 0:
			var unit_name := (Balance.UNITS[t]["name"] as String).to_lower()
			parts.append("+%d %s" % [n, unit_name if n == 1 else unit_name + "s"])
	return "Land level %d/%d (next level: %s)" % [level, Balance.TILE_MAX_LEVEL, ", ".join(parts)]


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


## `tip`: the tooltip (when disabled, why the action can't be taken).
func _add_action(text: String, callback: Callable, enabled: bool, tip := "") -> void:
	var b := _button(text, callback)
	b.disabled = not enabled
	if tip != "":
		b.tooltip_text = tip
	_inspector_buttons.add_child(b)


# --- Construction ------------------------------------------------------------

func _build() -> void:
	# The HUD keeps running while the game is paused, so the menu works.
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().root.theme = WoodBox.make_theme()
	# Status bar
	var top := _panel()
	(top.get_theme_stylebox("panel") as WoodBox).nails = false
	top.get_theme_stylebox("panel").set_content_margin_all(6)
	_anchor(top, 0, 0, 1, 0, 0, 0, 0, 44)
	add_child(top)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	top.add_child(row)
	_status = Label.new()
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(_status)
	_start_button = _button("Start wave  [Space]", game.start_wave)
	row.add_child(_start_button)
	_pause_button = _button("Pause  [P]", toggle_pause)
	row.add_child(_pause_button)
	row.add_child(_button("Menu  [Esc]", show_overlay.bind(Overlay.MENU)))

	# Transient message
	_message = Label.new()
	_anchor(_message, 0.5, 0, 0.5, 0, -400, 162, 400, 188)
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_message.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_message.add_theme_font_size_override("font_size", 18)
	_message.add_theme_color_override("font_outline_color", Color.BLACK)
	_message.add_theme_constant_override("outline_size", 5)
	add_child(_message)
	# Why the selected card can't go on the hovered hex, beside the cursor.
	_hover_hint = Label.new()
	_hover_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hover_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hover_hint.custom_minimum_size = Vector2(300, 0)
	_hover_hint.add_theme_font_size_override("font_size", 15)
	var hint_box := StyleBoxFlat.new()
	hint_box.bg_color = Color(0.1, 0.07, 0.05, 0.9)
	hint_box.set_corner_radius_all(4)
	hint_box.set_content_margin_all(7)
	_hover_hint.add_theme_stylebox_override("normal", hint_box)
	_hover_hint.visible = false
	add_child(_hover_hint)
	_clock = Label.new()
	_anchor(_clock, 0.5, 0, 0.5, 0, -200, 122, 200, 158)
	_clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_clock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_clock.add_theme_font_size_override("font_size", 26)
	_clock.add_theme_color_override("font_outline_color", Color.BLACK)
	_clock.add_theme_constant_override("outline_size", 8)
	add_child(_clock)
	_hourglass = Hourglass.new()
	_hourglass.process_mode = Node.PROCESS_MODE_PAUSABLE
	_anchor(_hourglass, 0.5, 0, 0.5, 0, -26, 46, 26, 122)
	_hourglass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hourglass)

	# Inspector
	var insp := _panel()
	_anchor(insp, 1, 0, 1, 0, -360, 50, -10, 50)
	add_child(insp)
	_inspector_panel = insp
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
	var hand_row := HBoxContainer.new()
	hand_row.add_theme_constant_override("separation", 8)
	hand_panel.add_child(hand_row)
	_draw_pile = PileView.new(true)
	hand_row.add_child(_draw_pile)
	_draw_pile.pressed.connect(func(): game.buy_draw())
	_hand_box = HBoxContainer.new()
	hand_row.add_child(_hand_box)
	_discard_pile = PileView.new(false)
	hand_row.add_child(_discard_pile)

	# Ancient Hoard chooser
	_choice_panel = _panel()
	_anchor(_choice_panel, 0.5, 0.5, 0.5, 0.5, -330, -130, 330, 110)
	_choice_panel.visible = false
	add_child(_choice_panel)
	var cv := VBoxContainer.new()
	cv.alignment = BoxContainer.ALIGNMENT_CENTER
	_choice_panel.add_child(cv)
	var ct := Label.new()
	ct.text = "Ancient Hoard — take one card back into your hand"
	ct.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ct.add_theme_font_size_override("font_size", 18)
	cv.add_child(ct)
	_choice_row = HBoxContainer.new()
	_choice_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_choice_row.add_theme_constant_override("separation", 10)
	cv.add_child(_choice_row)

	# End screen
	_end_panel = _panel()
	_anchor(_end_panel, 0.5, 0.5, 0.5, 0.5, -200, -85, 200, 85)
	_end_panel.visible = false
	add_child(_end_panel)
	var ev := VBoxContainer.new()
	ev.alignment = BoxContainer.ALIGNMENT_CENTER
	_end_panel.add_child(ev)
	_end_label = Label.new()
	_end_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_end_label.add_theme_font_size_override("font_size", 26)
	ev.add_child(_end_label)
	_end_detail = Label.new()
	_end_detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_end_detail.add_theme_font_size_override("font_size", 18)
	ev.add_child(_end_detail)
	var end_row := HBoxContainer.new()
	end_row.alignment = BoxContainer.ALIGNMENT_CENTER
	end_row.add_theme_constant_override("separation", 8)
	ev.add_child(end_row)
	end_row.add_child(_button("New game", _restart.bind(false)))
	end_row.add_child(_button("Try this game again", _restart.bind(true)))
	end_row.add_child(_button("Quit", func(): get_tree().quit()))

	_build_tutorial_ui()

	# Pause screen and menu: dims the game and blocks clicks while up.
	_overlay_layer = Control.new()
	_anchor(_overlay_layer, 0, 0, 1, 1, 0, 0, 0, 0)
	_overlay_layer.mouse_filter = Control.MOUSE_FILTER_STOP
	_overlay_layer.visible = false
	add_child(_overlay_layer)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	_anchor(dim, 0, 0, 1, 1, 0, 0, 0, 0)
	_overlay_layer.add_child(dim)
	var center := CenterContainer.new()
	_anchor(center, 0, 0, 1, 1, 0, 0, 0, 0)
	_overlay_layer.add_child(center)
	var menu_panel := _panel()
	menu_panel.get_theme_stylebox("panel").set_content_margin_all(22)
	center.add_child(menu_panel)
	_overlay_box = VBoxContainer.new()
	_overlay_box.add_theme_constant_override("separation", 10)
	menu_panel.add_child(_overlay_box)

	_build_debug_panel()

	_tile_bar = _panel()
	var bar_box := _tile_bar.get_theme_stylebox("panel") as WoodBox
	bar_box.set_content_margin_all(6)
	bar_box.nails = false
	_tile_bar.visible = false
	add_child(_tile_bar)
	_tile_actions = HBoxContainer.new()
	_tile_actions.add_theme_constant_override("separation", 4)
	_tile_bar.add_child(_tile_actions)

	# Selection box overlay
	_drag_layer = Control.new()
	_anchor(_drag_layer, 0, 0, 1, 1, 0, 0, 0, 0)
	_drag_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_drag_layer.draw.connect(_draw_drag)
	add_child(_drag_layer)

	_fly_layer = Control.new()
	_anchor(_fly_layer, 0, 0, 1, 1, 0, 0, 0, 0)
	_fly_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fly_layer)
	# The tutorial's boxes go over the tile buttons they point at.
	move_child(_highlight_layer, -1)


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
	_debug_gold_box = CheckBox.new()
	_debug_gold_box.text = "Unlimited gold  [F2]"
	_debug_gold_box.focus_mode = Control.FOCUS_NONE
	_debug_gold_box.toggled.connect(game.set_debug_infinite_gold)
	v.add_child(_debug_gold_box)
	_debug_build_box = CheckBox.new()
	_debug_build_box.text = "Unlimited build time  [F3]"
	_debug_build_box.focus_mode = Control.FOCUS_NONE
	_debug_build_box.toggled.connect(game.set_debug_infinite_build)
	v.add_child(_debug_build_box)


func _draw_drag() -> void:
	if _drag_rect.has_area():
		_drag_layer.draw_rect(_drag_rect, Color(1, 1, 1, 0.12))
		_drag_layer.draw_rect(_drag_rect, Color(1, 1, 1, 0.7), false, 1.0)


## Starts over: the same game again (`same_seed`) or a freshly dealt one. Restarting
## the tutorial restarts the tutorial.
func _restart(same_seed: bool) -> void:
	Engine.time_scale = 1.0
	get_tree().paused = false
	Game.replay_next = same_seed
	Game.tutorial_next = same_seed and game.tutorial != null and game.tutorial.active
	get_tree().reload_current_scene()


func _start_tutorial() -> void:
	Engine.time_scale = 1.0
	get_tree().paused = false
	Game.tutorial_next = true
	get_tree().reload_current_scene()


func _skip_tutorial() -> void:
	show_overlay(Overlay.NONE)
	game.tutorial.finish()
	game.notify("Tutorial skipped. The hourglass runs again: wave %d is coming." % (game.wave + 1))


# --- Tutorial ----------------------------------------------------------------

## Shows Sir Guillaume's line ("" hides the panel). `kind`: "say" has Continue, "task"
## has Skip, "brief" has no button.
func show_narrator(text: String, kind: String) -> void:
	_narrator.visible = text != ""
	if text == "":
		return
	_narrator_button.visible = kind == "say" or kind == "task"
	_narrator_button.text = "Continue  [Enter]" if kind == "say" else "Skip this step"
	_narrator_button.flat = kind == "task"
	if _narrator_text.text != text:
		_narrator_text.text = text
		_narrator.reset_size()
	# Sits just above the hand, growing upward with the text.
	_narrator.position = Vector2(10, get_viewport().get_visible_rect().size.y - NARRATOR_BOTTOM - _narrator.size.y)


func _narrator_pressed() -> void:
	if game.tutorial != null:
		game.tutorial.dismiss()


## The tutorial's last panel: keep going as a normal game, or start fresh.
func show_tutorial_end() -> void:
	_tutorial_end.visible = true


func _keep_playing() -> void:
	_tutorial_end.visible = false
	game.tutorial.finish()
	game.notify("The realm is yours. The hourglass runs again: wave %d is coming." % (game.wave + 1))


## Where the tutorial is pointing: gold rings on hexes, gold boxes round HUD parts.
func _update_highlights() -> void:
	_highlights.clear()
	var mark: Dictionary = {}
	if game.tutorial_running() and _overlay == Overlay.NONE:
		mark = game.tutorial.current_mark()
	game.hex_map.set_marked(mark.get("hexes", []))
	for id in mark.get("ui", []):
		match id:
			"start":
				if _start_button.is_visible_in_tree():
					_highlights.append(_start_button.get_global_rect())
			"draw":
				_highlights.append(_draw_pile.get_global_rect())
			"bar":
				_highlights.append(_status.get_global_rect())
	if mark.has("card") and game.selected_card < 0:
		var wants: Callable = mark["card"]
		for v in _hand_box.get_children():
			if wants.call((v as CardView).card):
				_highlights.append(v.get_global_rect())
	if mark.has("action") and _tile_bar.visible:
		for b in _tile_actions.get_children():
			if (b as ActionButton).icon_id == mark["action"]:
				_highlights.append(b.get_global_rect())
	if mark.has("stance") and _inspector_panel.visible:
		for b in _inspector_buttons.get_children():
			for s in STANCE_BUTTONS:
				if (b as Button).text == s[0] and (mark["stance"] == -1 or mark["stance"] == s[1]):
					_highlights.append(b.get_global_rect())
	_highlight_layer.queue_redraw()


func _draw_highlights() -> void:
	var a := 0.75 + 0.25 * sin(Time.get_ticks_msec() * 0.006)
	for r in _highlights:
		var box := r.grow(9)
		_highlight_layer.draw_rect(box, Color(1.0, 0.86, 0.35, a), false, 4.0)
		_highlight_layer.draw_rect(box.grow(3), Color(0.95, 0.83, 0.42, a * 0.35), false, 2.0)


func _build_tutorial_ui() -> void:
	_narrator = _panel()
	_narrator.get_theme_stylebox("panel").set_content_margin_all(14)
	_anchor(_narrator, 0, 1, 0, 1, 10, -186, 590, -186)
	_narrator.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_narrator.visible = false
	add_child(_narrator)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	_narrator.add_child(v)
	var who := Label.new()
	who.text = Tutorial.NARRATOR
	who.add_theme_font_size_override("font_size", 15)
	who.add_theme_color_override("font_color", Color("f2d36b"))
	v.add_child(who)
	_narrator_text = Label.new()
	_narrator_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_narrator_text.custom_minimum_size = Vector2(550, 0)
	_narrator_text.add_theme_font_size_override("font_size", 18)
	v.add_child(_narrator_text)
	_narrator_button = _button("Continue", _narrator_pressed)
	_narrator_button.size_flags_horizontal = Control.SIZE_SHRINK_END
	v.add_child(_narrator_button)

	_tutorial_end = _panel()
	_anchor(_tutorial_end, 0.5, 0.5, 0.5, 0.5, -240, -85, 240, 85)
	_tutorial_end.visible = false
	add_child(_tutorial_end)
	var ev := VBoxContainer.new()
	ev.alignment = BoxContainer.ALIGNMENT_CENTER
	ev.add_theme_constant_override("separation", 8)
	_tutorial_end.add_child(ev)
	var title := Label.new()
	title.text = "Tutorial complete"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 26)
	ev.add_child(title)
	var detail := Label.new()
	detail.text = "Keep this realm and play on toward wave %d,\nor start a fresh game." % Balance.WAVE_COUNT
	detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ev.add_child(detail)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 8)
	ev.add_child(row)
	row.add_child(_button("Keep playing this realm", _keep_playing))
	row.add_child(_button("New game", _restart.bind(false)))
	row.add_child(_button("Quit", func(): get_tree().quit()))

	_highlight_layer = Control.new()
	_anchor(_highlight_layer, 0, 0, 1, 1, 0, 0, 0, 0)
	_highlight_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_highlight_layer.draw.connect(_draw_highlights)
	add_child(_highlight_layer)


func _panel() -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", WoodBox.new())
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
