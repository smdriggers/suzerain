# Suzerain — Design Doc

Living document. **Decided** items are settled for the prototype; **Open** items are undecided — don't build around a guess.

## Pitch

A tile defense game built on feudal politics. Your home castle sits on a hex in the middle of fog of war. Each turn you draw land and character cards: land explores the map outward, characters become lords who own that land and defend it with their own troops. Survive 50 enemy waves.

The core tension: lords on the frontier are buffer states. Enemies march on the *nearest* castle, and vassal troops only defend their own lord's territory — so who you seat where is your defensive layout.

## Core loop

1. **Build phase** — timed. Play cards, spend money. Skippable if you finish early; never extendable.
2. **Wave** — real-time. Enemies spawn at the map edge and march on castles. Troops fight.
3. Repeat. Win by surviving wave 50 (was 12; decided Dec 3). Lose if the home castle falls.

## Map

- **Decided:** Hex grid. Home castle on the center hex. Everything else starts as fog.
- **Decided:** Land tiles may be played on any open hex adjacent to at least one known tile.
- **Decided:** The playable area has a fixed edge; waves spawn there.
- **Decided:** Terrain is tracked per hex, but units move fluidly across hexes (not hex-to-hex steps).
- **Decided:** Mountains block movement. Placing them is how the player shapes enemy approaches.
- **Decided (Dec 4):** Fog is open ground only for enemies marching in from the edge. Once an enemy stands on explored land it can't go back into the fog, and nobody attacks from the fog: an enemy in reach but still in the fog keeps coming until it stands on explored land. Your troops (and vassals') never enter the fog, and can only be ordered or posted onto explored, open ground.

### Tile states

| State | Meaning |
|---|---|
| Unexplored | Fog. Not yet placed. |
| Unowned | Placed, owned by nobody. Includes land not yet assigned, and **fallow** land whose lord died. |
| Owned | Owned by the player or by one lord. |

- **Open:** Can a newly played character claim existing unowned/fallow land, or only freshly placed tiles?

## Cards

- **Decided:** Fixed deck for the prototype. Deck-changing rules come later.
- **Decided (Dec 3):** In the build phase you can discard a card from your hand for free (no replacement), and buy one more card from the draw pile for gold, up to your hand limit.
- **Event cards** are held in your hand and played when you choose. Events that need no tile (Good Harvest, Crusade, Ancient Hoard) play as soon as you click the card (decided Dec 3). **Calamity cards** resolve the moment they're drawn and are announced with their effect; they never take a hand slot and never appear in the opening hand.
- **Improvement cards** build an improvement on an owned tile (see Terrain).
- **Land cards** — place a tile of a given terrain (see Terrain).
- **Character cards**, two uses:
  - **Lord** — play on explored land; the character becomes a lord who owns it and gets a castle.
  - **Retainer** — play on an existing lord; enters their service, gives the lord their trait, and **takes the field as a champion** with the lord's troops. If the champion dies, the lord loses that trait.
  - **Your champion** — play on one of your own castles (decided Dec 3); they ride as your champion and the trait is yours: Marshal lances on your home tile, Castellan HP on your home castle, Captain attack for your troops, Herald command time over every vassal, Steward gold, Bishop 125% tile gold, Banneret/Woodsman/Sergeant attack for your knights/lights/heavies, Prospector mountain gold. Lose the champion, lose the trait.
- **Decided (Dec 3):** You open with 5 cards. Each later build phase brings 2 free cards, which you take by clicking the draw pile (unclaimed ones are lost when the wave starts), never past the hand limit (8, +1 per reliquary). Calamities drawn on the way resolve and don't take a slot.
- **Open:** Specific retainer effects. (Ideas: +troop support, +money, castle defense, unit-type bonus, longer player command duration.)

## Ownership & economy

- **Decided:** The player can directly own only a limited number of tiles. That cap is the reason lords exist.
- Each tile produces gold **for its owner**; terrain sets how much.
- **Decided:** Troops come from land, not gold. Each owned tile has a quota per unit type and one training timer per type: a light every turn, a heavy every 2 turns, a knight every 3 (a turn is one build phase). Timers start at a random point, idle at quota, and restart on losses. Lights get more than one slot per tile. Lords raise troops from their land the same way.
- **Decided:** Gold pays for settling lords, Claim, Grant, cards, castles and upgrades, church tithes and calamities. Land cards are free.
- **Decided:** Lords pay no yearly tribute — only one-off aids (event cards) and tithes. Their own gold pays for improvements on their land.
- **Open:** Is the ownership cap fixed or does it grow (e.g. from castles/upgrades)?
- **Open:** All gold costs, where new troops appear, whether timers carry over when land changes hands.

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
- **Decided:** Vassals respond to anything on their lord's land (see the vassal leash). Your troops respond according to their stance (below).

## Player command

- **Decided:** The player can directly command their own troops.
- **Decided:** Troops can be moved during the build phase. Placeholder: right-click posts selected troops at a spot; they wait there and respond to enemies around it (your troops within the response radius of the post). Vassal troops can only be posted on their lord's land. Posts last until you station the troops at a castle or press X.
- **Decided:** The player can take command of vassal troops and give them targets, but only for a limited time.
- **Decided:** When directed, selected troops measure "closest target" from the point they were directed at.
- **Open:** How the time limit works — per wave, cooldown, resource.
- **Decided (Dec 4): stances** for your own troops (vassal troops always fight their lord's way). Set with buttons when troops are selected, or Q/E/R/T:
  - **Aggressive** (default): answer spotted enemies within 4 hexes of the post or castle.
  - **Defensive:** only within 1.5 hexes of the post or castle, then go back. (When rivers exist: defensive troops won't cross them.)
  - **Stand ground:** never move on their own; fight only what comes into reach. An order moves them, and they hold where it leaves them.
  - **No attack:** never fight, even when hit. For pulling troops back.
- **Decided (Dec 4): every refusal explains itself.** Anything you can't do (claim, grant, build, upgrade, play a card, draw, discard, order or post troops) says what's in the way and how to get past it: in the tooltip of a disabled button, beside the cursor while aiming a card, and as a message if you click anyway.

## Combat

- **Decided:** Simple successive attacks back and forth, modified by the counter triangle and terrain.
- **Decided:** Targeting — attack the nearest enemy reachable without pathing through another soldier. Don't switch targets unless the path is cut off or the target dies; then pick the next.
- **Decided:** Terrain bonus uses the hex the unit stands on. When a fight genuinely straddles hexes, the **defender's** hex counts.
- **Open:** Exact definition of "defender" in a straddled fight. (Proposal: the side that holds the land.)
- **Decided:** Units are single 3D models (not squads).

### Soldier types

| Type | Beats | Cost | Terrain bonus | Notes |
|---|---|---|---|---|
| Knight | Light | — | Plains | 4× a light's damage. Rare: small quota, 1 per 3 turns. |
| Heavy | Knight | — | Hills | 1 per 2 turns. |
| Light | Heavy | — | Woods | 1 per turn; more than one slot per tile. |

- **Decided:** Knights are rare and hit four times as hard as a light. That answers "slow to recover": small quotas and the slowest timer.
- **Open:** Knight HP, attack and cooldown. At 4× damage the heavy's counter may no longer hold.

## Terrain

| Terrain | Passable | Unit bonus | Troop quota (L/H/K) | Money |
|---|---|---|---|---|
| Plains | Yes | Knight | 2 / 1 / 1 | ? |
| Hills | Yes | Heavy | 2 / 2 / 0 | ? |
| Woods | Yes | Light | 3 / 1 / 0 | ? |
| Mountains | No | — | none | ? |

- **Decided:** troop quotas cut to about a third of the first defaults (8/4/2, 4/4/1, 8/2/1) so each soldier matters. The split above is a placeholder: knights come only from plains (plus agriculture and a Marshal's lance). **Open:** money numbers. Possibly more terrain types. Current placeholders live in `scripts/data/balance.gd`.
- **Decided:** Terrain matters more: a bigger favoured-unit bonus (+50%), movement speed by terrain (plains fast, woods and hills slow), and wider gold differences. Numbers are placeholders.
- **Decided:** Improvements: church, manor houses (renamed from intensive agriculture, Dec 3), smithy, armorer, mine (hills/mountains), lumber camp (woods), and the **reliquary** — the tile yields no gold and raises no troops, forever, but while you own it your hand holds one more card. Built by playing an improvement card on an owned tile; the owner pays. An improvement sits in the middle of its tile. Castle tiles take no improvements, and a castle or new lord can't go on an improved tile.
- **Decided:** Every land tile can be upgraded, like castles: level 1 to 3, bought from the tile panel with gold or for free with an upgrade event card. Castle tiles upgrade the castle instead. Levels stay with the tile when it changes hands. Decided (Dec 3): a level changes the whole tile model (`assets/models/level_tiles/<terrain>_NN_L.glb`, same ground as the level 1 variant): farmland spreads over plains, mines open in hills and mountains (a quarry and shed join at level 3), and a village grows in woods: one house at level 2, three at level 3, kept to one side so the middle stays free for an improvement such as a lumber camp. The old per-level buildings are used only for a terrain without level tiles.

## Prototype placeholders (not yet design decisions)

Rules the prototype needed to be playable. Each is in `scripts/data/balance.gd` or noted in code — confirm, change, or cut.

| Question | Placeholder in the prototype |
|---|---|
| How is land assigned? | Placed land starts unowned. Click a tile to **claim** it (up to your cap) or **grant** it to a lord whose land touches it. |
| Ownership cap growth | Base 9 tiles, +3 per extra player castle (castles cost 45g), +3 per player castle at level 3, home included (decided Dec 3). Lords have no cap. |
| Lords upgrading | Each build phase a lord spends their gold above 20 on their own castle (first) and land (lowest level first, most troops per level), at your costs. Improvements on their land still come only from your cards; they pay for those if they can. |
| Land levels | 25 gold per level, your own land only, max level 3. Gold per level: plains +2g, hills +2g, woods +1g, mountains +4g. Troops (decided Dec 3), level 2 then level 3, adding up: plains +1 heavy then +1 knight; hills +1 heavy then +1 heavy; woods +2 lights then +1 knight; mountains none. A reliquary still zeroes the tile. |
| Lord colours | Decided (Dec 3): a lord's banner and land outline use their card's colour; every character has their own (Balance.TRAIT_COLORS). |
| Pause and menu | P pauses; Esc (with nothing selected) opens the menu: Resume, How to play, Restart this game (same seed), New game, Quit. The always-on help panel is gone; its text is the How to play page. |
| Wave countdown | An hourglass at the top centre during the build phase, its sand draining with the time left, and "Wave N in 0:SS" beneath it; amber under 10s, flashing red under 5s. |
| Castle upgrade quota | Decided (Dec 3): each castle level adds the same troops a land level would on the castle's terrain (e.g. a level 3 hill castle: +2 heavies). Was 1 light per level. |
| Where new troops appear | A lord's troops at the lord's castle; yours at your castle nearest the tile. |
| Timers when land changes hands | Restart at a random point. |
| Starting troops | Home: 2 lights, 1 heavy; any beyond the home tile's quota are never replaced. A new lord arrives with 1 light and 1 heavy (decided); the rest of their castle tile trains on random-start timers. |
| Gold costs | Character card 15 (lord or retainer), Claim 5, Grant 5, Release free. Lords start with 30 gold, which has no use until improvements exist. |
| Knight stats | HP 65, attack 22, cooldown 1.1 (20 damage/s = 4× a light). |
| Events (held) | Aid ×2 (a lord pays you up to 30g), Muster ×2 (a tile trains 2 turns at once), Good Harvest ×2 (+3g per plains you own), Fortify ×1 (castle full repair, +50 max HP), and one free upgrade each: Drain the Fields (plains), Terrace the Hills (hills), Coppice the Woods (woods), Sink a Shaft (mountains), Master Mason (one of your castles). Scout ×2 (an open hex and one beside it are revealed as random terrain), and two that can be played mid-wave as well (decided Dec 3): Favor ×2 (+15s command of one lord) and Crusade ×1 (no command limit on any vassal for a wave). Free to play. |
| Calamities (instant) | Pay Your Vassals ×2 (10g to each lord), Defiant Vassal ×2 (a random lord gives no command time next wave), Desertion ×1 (a tenth of your troops, at least one). |
| Improvements | One per tile. Church 20g (lights/heavies train 1.5× faster; 2g tithe per phase), Manor Houses 25g (+1 knight slot), Smithy 25g (+25% attack) and Armorer 25g (+25% HP) for heavies and knights raised on that tile, Mine 20g (+6g), Lumber Camp 15g (+5g), Reliquary 20g. Improvements stay with the tile when it changes hands. |
| Discard / buy | Discards are free. An extra card from the draw pile costs 5 gold. |
| Improvements under attack (decided: enemies attack them) | 80 HP; enemies passing within 70 px stop to wreck them, dealing half damage as to castles; they repair 25% per build phase. Destroyed improvements are gone (a reliquary's gold and troops return). Mines on mountains can't be reached. |
| Champions | Mounted. HP 180, attack 26, cooldown 1.0, speed 85 — more HP and attack than a knight (decided; numbers are placeholders); no counter or favoured terrain. Bound to the lord's castle, under the vassal leash. |
| Terrain | Gold: plains 4, hills 10, woods 2, mountains 8. Speed: plains ×1.2, hills ×0.75, woods ×0.7. Favoured-unit bonus ×1.5. |
| Retainer effects | Marshal (+1 lance: 1 knight, 1 heavy, 2 lights of quota — halved with the quota cut, was 1/2/4 — trained by the lord's castle tile), Castellan (+100 castle HP), Captain (+20% attack — renamed from "Champion" so it isn't confused with champion units), Herald (+8s command time), Steward (pays you 6 gold per phase), Bishop (each of the lord's tiles yields 125% gold, rounded up per tile; decided Dec 3, character Bishop Hugh), Banneret (Roland: knights +25% attack), Woodsman (Daffyd: lights +25% attack), Sergeant (Douglass: heavies +25% attack), Prospector (Frederick: +4 gold per mountain tile), Pathfinder (Tristan: no ongoing effect). A lord's own trait applies too. |
| Vassal leash | Vassals fight enemies on their lord's land or attacking them, and drop the chase more than 1 hex from that land. |
| Between waves | Surviving soldiers heal fully; castles repair 25%; dead soldiers stay dead. |
| Character arrivals | Decided Dec 3: however they're played (lord, retainer or your champion), Roland brings 2 plains cards, Daffyd 2 woods, Douglass 2 hills, Frederick 3 mountains — added to your hand as one-offs that leave the deck once played. Tristan is free and reveals the two unknown hexes nearest where he's played (ties: farthest from your home castle, then clockwise from north). |
| Ancient Hoard | Decided Dec 3: play anywhere in the build phase; five random cards from the discard pile (never calamities) are laid out and you take one into your hand. Nothing else can be played, and the wave can't start, until you choose. Two in the deck. |
| Deck mix | 96 land (36 plains, 24 hills, 24 woods, 12 mountains; doubled Dec 3), 11 characters (one per trait), 22 events (5 Scout, 2 Ancient Hoard), 5 calamities, 11 improvements (1 Reliquary): 145 cards. Land is the most common card, characters rare (decided); counts are placeholders. |
| Draws | Open with 5; 2 free per later build phase (click the draw pile to take them), up to the hand limit (8, +1 per reliquary). Discard reshuffles when the deck runs out. |
| Fog & movement | Fog is open ground for enemies until they first stand on explored land; then it's closed to them. Your troops never enter it. Mountains block everyone. Nobody attacks from the fog. |
| Response radius | Aggressive troops respond to spotted enemies within 4 hexes of their post or castle; defensive ones within 1.5 hexes. |
| Defender in a split fight | The friendly side's hex (the side holding the land). |
| Vassal command limit | 12s of direct command per lord per wave, draining only while their troops are under your orders. |
| **Castles shoot** | Castles fire at the nearest spotted enemy in range. Added because defenders otherwise lose every even fight. |
| **Siege is slow** | Soldiers deal half damage to castles. |
| **Attacking reveals** | An enemy that strikes is spotted for 2s. (Before Dec 4 this let you answer enemies grinding a castle from an adjacent fog hex; now nobody attacks from the fog at all.) |
| Unreachable castles | If mountains wall off every castle, enemies give up and leave the field (so a wave can always end). |
| Wave sizes | Enemies in wave w: 2 + 2w + ⌊0.3·w²⌋ (4 at wave 1, 24 at wave 6, 69 at wave 12), one spawn every 0.15 s. Decided (Dec 3): after wave 12, +3 enemies per wave and enemies 2% tougher (HP and damage) per wave: 93 at ×1.16 by wave 20, 123 at ×1.36 by wave 30, 183 at ×1.76 by wave 50. Retuned for land-raised armies: a scripted smart bot wins about half its runs; a naive one falls around wave 8. Type mix unchanged. |

## Tech

- **Decided:** Godot 4.7 (standard build) → GDScript.
- Hex math: axial coordinates (`scripts/hex/hex_coord.gd`), pointy-top hexes.
- **Decided:** 3D presentation over 2D logic. The simulation (positions, pathing, combat, waves) runs in 2D map coordinates; a 3D view mirrors it on the ground plane, one hex = one world unit (`scripts/view/view3d.gd`). Each logic node (`Unit`, `Castle`, `Improvement`, `HexMap`) builds and syncs its own 3D model; an angled `Camera3D` (`camera_rig.gd`) pans and zooms, and mouse clicks are cast onto the ground plane. Keeps the tests and balance bots independent of the art. Models are placeholder primitives for now; real ones come from Blender as `.glb`.
- Movement: units move freely in continuous space. When a straight line is blocked by mountains they route via `AStar2D` over hex centers, skipping ahead whenever a straight shortcut is clear. (Simpler and easier to test than a baked navigation mesh; revisit if movement looks wrong.)
- Crowding: simple separation push between units, not `NavigationAgent2D` avoidance.
- "Don't path through a soldier" approximation: a target is blocked if another soldier sits on the straight line to it. If every candidate is blocked, take the nearest anyway.
- Tests: `tests/run_tests.gd` (unit + integration), `tests/soak.gd` (a bot plays up to 50 waves), `tests/screenshot.gd` (renders a frame). Commands in the README.

## Prototype plan

Task-level breakdown: [CHECKLIST.md](CHECKLIST.md).

1. **Map + cards** — hex grid, fog, deck/hand, tile placement, lords and ownership, troop/money readout. No combat. Goal: does placement feel good?
2. **Combat sandbox** — spawns, nearest-castle pathing, targeting rule, counters, terrain. Tune on fixed layouts.
3. **Join them** — wave timer, 12-wave win, command takeover, retainers.
