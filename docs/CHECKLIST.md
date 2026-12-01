# Suzerain — Implementation Checklist

Follows the prototype plan in [DESIGN.md](DESIGN.md). Items marked **⚠ open** depend on an undecided design question — build them with a placeholder that's easy to swap.

## Phase 0 — Foundation

- [x] Godot 4.7 project, GDScript
- [x] Axial hex math (neighbors, distance, radius, pixel ↔ hex)
- [x] Terrain types: plains, hills, woods, mountains
- [x] Hex map: placed tiles, map edge, adjacency placement rule
- [x] Placeholder rendering: fog, playable hexes, home castle
- [ ] Camera: pan and zoom
- [ ] Hover highlight on hexes (valid / invalid placement)
- [ ] Central balance data (one resource/file for costs, support, money, unit stats) so tuning doesn't mean editing code

## Phase 1 — Map + cards (no combat)

Goal: does placing land and seating lords feel good?

### Tiles & ownership
- [ ] Tile data: terrain, owner (none / player / lord), castle flag
- [ ] Three tile states: unexplored, unowned (incl. fallow), owned
- [ ] Player ownership cap, enforced when claiming land — ⚠ open: fixed or growing
- [ ] Per-terrain troop support and money yield (placeholder numbers)
- [ ] Ownership display on the map (border/tint per owner)

### Deck & hand
- [ ] Card data: land cards (terrain), character cards
- [ ] Fixed deck definition + shuffle
- [ ] Draw at start of each build phase — ⚠ open: draws per phase, hand limit
- [ ] Hand UI: show cards, select one, cancel selection
- [ ] Play land card: place tile on a valid hex, discard card
- [ ] Play character as **lord** on explored land: create lord, assign land, create lord castle
- [ ] Play character as **retainer** on an existing lord — ⚠ open: retainer effects (start with one simple stat bonus)
- [ ] Lord claiming unowned/fallow land — ⚠ open: allowed or not

### Economy & castles
- [ ] Money: collect from owned tiles each build phase
- [ ] Troop support totals: player and per lord
- [ ] Build an additional player castle (cost)
- [ ] Upgrade a castle (cost, effect TBD)
- [ ] Equip soldiers (light / heavy / knight) at a player castle, within support cap
- [ ] Split player soldiers between castles
- [ ] Lord troop raising — ⚠ open: how lords equip troops, tribute

### HUD
- [ ] Money, player support used/available, owned tiles vs cap
- [ ] Lord inspector: their land, support, troops, retainers
- [ ] Deck / discard counts

## Phase 2 — Combat sandbox

Goal: tune fights on fixed test layouts, independent of cards.

### Movement
- [ ] Navigation mesh built from placed passable tiles; mountains cut out
- [ ] Rebuild nav when tiles change
- [ ] Unexplored fog for movement — ⚠ open: open ground or not
- [ ] Unit scene: sprite, side, type, HP, attack, `NavigationAgent2D` with avoidance

### Enemies
- [ ] Spawn at map edge from a given cardinal direction
- [ ] Move toward nearest castle
- [ ] Spotting: enemy becomes visible on entering a placed, visible tile
- [ ] Attack castles on arrival; castle HP

### Friendly response
- [ ] Soldiers idle at their castle
- [ ] Player troops respond to spotted enemies anywhere — ⚠ open: response radius
- [ ] Vassal troops respond only inside their lord's territory
- [ ] Return to castle when no targets remain

### Fighting
- [ ] Targeting: nearest enemy reachable without pathing through another soldier (shape-cast approximation)
- [ ] Sticky targets: switch only if path cut off or target dies
- [ ] Successive attacks with attack cooldown
- [ ] Counter triangle: knight > light > heavy > knight
- [ ] Terrain bonus from hex the unit stands on; defender's hex wins splits — ⚠ open: definition of "defender"
- [ ] Knight base-attack edge
- [ ] Death and cleanup

### Castle loss
- [ ] Lord castle falls → lord dies, their land goes fallow, their troops removed
- [ ] Home castle falls → game over

### Sandbox tooling
- [ ] Debug scene with preset layouts and a spawn panel (type, count, direction)
- [ ] Time scale control
- [ ] Debug overlay: targets, paths, terrain bonus in effect

## Phase 3 — Full loop

- [ ] Game state machine: build phase → wave → build phase …
- [ ] Build timer, skippable, never extendable
- [ ] Wave definitions for waves 1–12 (amounts per direction)
- [ ] Win on surviving wave 12; lose screen; restart
- [ ] Between-wave troop recovery — ⚠ open: heal/refill or permanent losses
- [ ] Knight recovery limiter — ⚠ open: training time, per-castle limit, or escalating cost

### Player command
- [ ] Select own troops (click / drag box)
- [ ] Direct to a point; targets measured "closest" from that point
- [ ] Take command of vassal troops for a limited time — ⚠ open: how the limit works
- [ ] UI for command time remaining

## Phase 4 — Polish (later)

- [ ] Real art for tiles, units, castles
- [ ] Sound
- [ ] Card art and readable card layout
- [ ] Deck-changing rules between waves
- [ ] Balance pass with playtests
