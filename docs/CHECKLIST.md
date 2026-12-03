# Suzerain — Implementation Checklist

Follows the prototype plan in [DESIGN.md](DESIGN.md). Items marked **⚠ open** depend on an undecided design question — they're built with a placeholder (see "Prototype placeholders" in DESIGN.md) that's easy to swap.

## Phase 0 — Foundation

- [x] Godot 4.7 project, GDScript
- [x] Axial hex math (neighbors, distance, radius, pixel ↔ hex)
- [x] Terrain types: plains, hills, woods, mountains
- [x] Hex map: placed tiles, map edge, adjacency placement rule
- [x] Placeholder rendering: fog, playable hexes, home castle
- [x] Camera: pan and zoom
- [x] Hover highlight on hexes (valid / invalid placement)
- [x] Central balance data (`scripts/data/balance.gd`)

## Phase 1 — Map + cards

### Tiles & ownership
- [x] Tile data: terrain, owner (none / player / lord), castle
- [x] Three tile states: unexplored, unowned (incl. fallow), owned
- [x] Player ownership cap — ⚠ open: placeholder grows with extra castles
- [x] Per-terrain troop support and money yield
- [x] Ownership display on the map (border per owner)
- [x] Claim / release / grant-to-lord actions

### Deck & hand
- [x] Card data: land cards (terrain), character cards
- [x] Fixed deck definition + shuffle
- [x] Draw each build phase — ⚠ open: placeholder 5 start / 3 per phase / limit 8
- [x] Hand UI: select (click or 1-9), cancel (Esc / right-click)
- [x] Play land card on a valid hex
- [x] Play character as **lord**: create lord, assign land, create lord castle
- [x] Play character as **retainer** — ⚠ open: placeholder trait set
- [x] Lord on fallow land — ⚠ open: placeholder allows it

### Economy & castles
- [x] Money from owned tiles each build phase
- [x] Troop support totals: player and per lord
- [x] Build an additional player castle
- [x] Upgrade a castle (+HP, +support, +arrow damage)
- [x] Equip soldiers at a player castle, within support cap
- [x] Split player soldiers between castles (select, right-click a castle)
- [x] Lord troop raising — ⚠ open: placeholder auto-recruit from lord's own gold

### HUD
- [x] Status bar: phase/timer, gold, land vs cap, troops vs support, deck/discard
- [x] Inspector: tile, castle, lord, selected troops
- [x] Transient messages

## Phase 2 — Combat sandbox

### Movement
- [x] Routing around mountains (AStar2D over hexes; replaces the nav-mesh plan — see DESIGN.md Tech)
- [x] Routing updates when tiles change
- [x] Fog movement — ⚠ open: placeholder treats fog as open ground
- [x] Unit: side, type, HP, attack, separation between units

### Enemies
- [x] Spawn at map edge by cardinal direction
- [x] Move toward nearest (reachable) castle
- [x] Spotting on placed tiles (+ revealed while attacking)
- [x] Attack castles; castle HP

### Friendly response
- [x] Soldiers idle at their castle
- [x] Player troops respond near their castle — ⚠ open: placeholder radius 4
- [x] Vassal troops respond only on their lord's land
- [x] Return to castle when no targets remain

### Fighting
- [x] Targeting: nearest enemy not blocked by another soldier
- [x] Sticky targets: switch only if path cut off or target dies
- [x] Successive attacks with cooldown
- [x] Counter triangle
- [x] Terrain bonus; friendly side's hex wins splits — ⚠ open: definition of "defender"
- [x] Knight base-attack edge
- [x] Death and cleanup
- [x] Castles shoot (placeholder — not in the design)

### Castle loss
- [x] Lord castle falls → lord dies, land goes fallow, their troops removed
- [x] Player castle falls → its troops fall back to the home castle
- [x] Home castle falls → game over

### Sandbox tooling (F1 debug panel, in the main scene rather than a separate one)
- [x] Preset test layout
- [x] Spawn panel (type × direction)
- [x] Time scale control
- [x] Debug overlay: target lines
- [x] Headless test suite, 12-wave bot soak test, screenshot script

## Phase 3 — Full loop

- [x] Game state machine: build → wave → build …
- [x] Build timer, skippable (Space), never extendable
- [x] Waves 1–12, rolled at wave start (no telegraphing)
- [x] Win on clearing wave 12; defeat screen; restart
- [x] Between-wave recovery — ⚠ open: placeholder full heal, permanent deaths
- [x] Knight recovery limiter — ⚠ open: placeholder 2-phase training

### Player command
- [x] Select troops (click / drag box)
- [x] Direct to a point; "closest" measured from that point
- [x] Command vassal troops for a limited time — ⚠ open: placeholder 12s per lord per wave
- [x] Command time shown in the inspector

## Phase 4 — Polish

- [x] 3D view over the 2D simulation: angled camera (pan, zoom, drag), ground-plane mouse picking, screen-space unit selection and box select, positional 3D sound
- [x] Placeholder 3D art from primitives: hex tiles with terrain props (grass, hills, trees, snow-capped peaks), owner borders, level cottages, castles with towers that grow per level and owner banners, improvements with badges, soldier models per type (spear / shield / horse and lance / champion) that face their target, walk bob and strike lunge, hit flash, sparks, death puffs, castle-fall rings, billboard health bars
- [x] Procedural sound effects (synthesized at startup, positional, rate-limited; M to mute)
- [x] Card faces: title, terrain art or character crest, yields or trait, hotkey, tooltip
- [ ] Deck-changing rules between waves — **your design call**
- [ ] Real art and sound assets (3D models from Blender as `.glb`)
- [~] Balance pass: a scripted "smart" bot now reaches waves 6–11 (see README). Needs human playtesting to set the real difficulty target.