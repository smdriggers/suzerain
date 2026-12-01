# Suzerain — Design Doc

Living document. **Decided** items are settled for the prototype; **Open** items are undecided — don't build around a guess.

## Pitch

A tower defense game built on feudal politics. Your home castle sits on a hex in the middle of fog of war. Each turn you draw land and character cards: land explores the map outward, characters become lords who own that land and defend it with their own troops. Survive 12 enemy waves.

The core tension: lords on the frontier are buffer states. Enemies march on the *nearest* castle, and vassal troops only defend their own lord's territory — so who you seat where is your defensive layout.

## Core loop

1. **Build phase** — timed. Play cards, spend money. Skippable if you finish early; never extendable.
2. **Wave** — real-time. Enemies spawn at the map edge and march on castles. Troops fight.
3. Repeat. Win by surviving wave 12. Lose if the home castle falls.

## Map

- **Decided:** Hex grid. Home castle on the center hex. Everything else starts as fog.
- **Decided:** Land tiles may be played on any open hex adjacent to at least one known tile.
- **Decided:** The playable area has a fixed edge; waves spawn there.
- **Decided:** Terrain is tracked per hex, but units move fluidly across hexes (not hex-to-hex steps).
- **Decided:** Mountains block movement. Placing them is how the player shapes enemy approaches.
- **Open:** How does unexplored fog behave for movement — open ground? (If yes, exploring toward danger becomes a way to build walls.)

### Tile states

| State | Meaning |
|---|---|
| Unexplored | Fog. Not yet placed. |
| Unowned | Placed, owned by nobody. Includes land not yet assigned, and **fallow** land whose lord died. |
| Owned | Owned by the player or by one lord. |

- **Open:** Can a newly played character claim existing unowned/fallow land, or only freshly placed tiles?

## Cards

- **Decided:** Fixed deck for the prototype. Deck-changing rules come later.
- **Land cards** — place a tile of a given terrain (see Terrain).
- **Character cards**, two uses:
  - **Lord** — play on explored land; the character becomes a lord who owns it and gets a castle.
  - **Retainer** — play on an existing lord; enters their service and strengthens them in some way.
- **Open:** Cards drawn per build phase; hand limit.
- **Open:** Specific retainer effects. (Ideas: +troop support, +money, castle defense, unit-type bonus, longer player command duration.)

## Ownership & economy

- **Decided:** The player can directly own only a limited number of tiles. That cap is the reason lords exist.
- Each tile supports some number of troops and may produce money **for its owner**. Different terrain gives different amounts.
- **Player money** is spent on equipping soldiers and building/upgrading castles.
- **Open:** Is the ownership cap fixed or does it grow (e.g. from castles/upgrades)?
- **Decided:** Most vassals drift toward a troop mix of **1 knight : 2 heavies : 4 lights**. (Stored per lord, so individual lords can differ later.)
- **Open:** How lords pay for their troops, and whether they pay the player anything (tribute).

## Castles & troops

- **Decided:** Soldiers are bound to a castle.
- **Decided:** A lord's soldiers live at that lord's castle.
- **Decided:** Player soldiers can be split between the home castle and any additional player castles.
- **Decided:** When a lord's castle falls, the lord dies and their land goes **fallow** (unowned).
- **Open:** Do soldiers heal / refill between waves, or are losses permanent?

## Waves

- **Decided:** No telegraphing. Waves come in varying amounts from different cardinal directions; planning for multiple eventualities is the game.
- **Decided:** Enemies spawn at the map edge and move directly toward the nearest castle.
- **Decided:** Enemies are **spotted** when they enter a placed, visible tile. Once spotted, nearby troops respond.
- **Decided:** Vassal troops only defend their lord's territory. Player troops defend all territory.
- **Open:** What "nearby" means for responders. (Proposal: vassals respond to anything in their lord's territory; player troops respond within a radius of their castle.)

## Player command

- **Decided:** The player can directly command their own troops.
- **Decided:** The player can take command of vassal troops and give them targets, but only for a limited time.
- **Decided:** When directed, selected troops measure "closest target" from the point they were directed at.
- **Open:** How the time limit works — per wave, cooldown, resource.

## Combat

- **Decided:** Simple successive attacks back and forth, modified by the counter triangle and terrain.
- **Decided:** Targeting — attack the nearest enemy reachable without pathing through another soldier. Don't switch targets unless the path is cut off or the target dies; then pick the next.
- **Decided:** Terrain bonus uses the hex the unit stands on. When a fight genuinely straddles hexes, the **defender's** hex counts.
- **Open:** Exact definition of "defender" in a straddled fight. (Proposal: the side that holds the land.)
- **Decided:** Units are single sprites (not squads).

### Soldier types

| Type | Beats | Cost | Terrain bonus | Notes |
|---|---|---|---|---|
| Knight | Light | Highest | Plains | Highest base attack. Meant to dominate, but expensive and slow to recover once they start dying. |
| Heavy | Knight | Medium | Hills | |
| Light | Heavy | Lowest | Woods | |

- **Open:** The mechanic behind knights being "slow to recover" — multi-wave training time, per-castle knight limit, or escalating replacement cost.

## Terrain

| Terrain | Passable | Unit bonus | Troop support | Money |
|---|---|---|---|---|
| Plains | Yes | Knight | ? | ? |
| Hills | Yes | Heavy | ? | ? |
| Woods | Yes | Light | ? | ? |
| Mountains | No | — | ? | ? |

- **Open:** All support/money numbers. Possibly more terrain types. Current placeholders live in `scripts/data/balance.gd`.

## Prototype placeholders (not yet design decisions)

Rules the prototype needed to be playable. Each is in `scripts/data/balance.gd` or noted in code — confirm, change, or cut.

| Question | Placeholder in the prototype |
|---|---|
| How is land assigned? | Placed land starts unowned. Click a tile to **claim** it (up to your cap) or **grant** it to a lord whose land touches it. |
| Ownership cap growth | Base 9 tiles, +3 per extra player castle (castles cost 45g). |
| Lord troops | Lords collect their land's gold and auto-recruit up to their support cap, always buying the type they're most short of against the 1:2:4 mix. If that type won't fit their remaining support they take the next-most-needed; if they can't afford it they save. No tribute. |
| Retainer effects | Five traits — Marshal (+3 support), Castellan (+100 castle HP), Champion (+20% attack), Herald (+8s command time), Steward (+4 gold/phase). A lord's own trait applies too. |
| Knight recovery | Knights take 2 build phases to train. |
| Between waves | Surviving soldiers heal fully; castles repair 25%; dead soldiers stay dead. |
| Draws | Start with 5 cards, draw 3 per build phase, hand limit 8. Discard reshuffles when the deck runs out. |
| Fog & movement | Unexplored fog is open ground. Only placed mountains block. |
| Response radius | Player troops respond to spotted enemies within 4 hexes of their castle; vassals respond on their lord's land (or next to the castle). |
| Defender in a split fight | The friendly side's hex (the side holding the land). |
| Vassal command limit | 12s of direct command per lord per wave, draining only while their troops are under your orders. |
| **Castles shoot** | Castles fire at the nearest spotted enemy in range. Added because defenders otherwise lose every even fight. |
| **Siege is slow** | Soldiers deal half damage to castles. |
| **Attacking reveals** | An enemy that strikes is spotted for 2s even in fog — otherwise enemies could grind a castle down from an adjacent fog hex, unseen and unanswered. |
| Unreachable castles | If mountains wall off every castle, enemies give up and leave the field (so a wave can always end). |

## Tech

- **Decided:** Godot 4.7 (standard build) → GDScript.
- Hex math: axial coordinates (`scripts/hex/hex_coord.gd`), pointy-top hexes.
- Movement: units move freely in continuous space. When a straight line is blocked by mountains they route via `AStar2D` over hex centers, skipping ahead whenever a straight shortcut is clear. (Simpler and easier to test than a baked navigation mesh; revisit if movement looks wrong.)
- Crowding: simple separation push between units, not `NavigationAgent2D` avoidance.
- "Don't path through a soldier" approximation: a target is blocked if another soldier sits on the straight line to it. If every candidate is blocked, take the nearest anyway.
- Tests: `tests/run_tests.gd` (unit + integration), `tests/soak.gd` (a bot plays 12 waves), `tests/screenshot.gd` (renders a frame). Commands in the README.

## Prototype plan

Task-level breakdown: [CHECKLIST.md](CHECKLIST.md).

1. **Map + cards** — hex grid, fog, deck/hand, tile placement, lords and ownership, troop/money readout. No combat. Goal: does placement feel good?
2. **Combat sandbox** — spawns, nearest-castle pathing, targeting rule, counters, terrain. Tune on fixed layouts.
3. **Join them** — wave timer, 12-wave win, command takeover, retainers.
