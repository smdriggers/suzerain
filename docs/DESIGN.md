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
- **Open:** How lords equip their troops, and whether they pay the player anything (tribute).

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

- **Open:** All support/money numbers. Possibly more terrain types.

## Tech

- **Decided:** Godot 4.7 (standard build) → GDScript.
- Hex math: axial coordinates (`scripts/hex/hex_coord.gd`), pointy-top hexes.
- Movement: `NavigationServer2D`, with mountain hexes cut out of the nav mesh; `NavigationAgent2D` avoidance between units.
- "Don't path through a soldier" approximation: treat a target as blocked if a shape cast along the first path segment hits a friendly unit.

## Prototype plan

Task-level breakdown: [CHECKLIST.md](CHECKLIST.md).

1. **Map + cards** — hex grid, fog, deck/hand, tile placement, lords and ownership, troop/money readout. No combat. Goal: does placement feel good?
2. **Combat sandbox** — spawns, nearest-castle pathing, targeting rule, counters, terrain. Tune on fixed layouts.
3. **Join them** — wave timer, 12-wave win, command takeover, retainers.
