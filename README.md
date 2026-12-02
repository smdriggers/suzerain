Suzerain — Game Design Document
Dec 1, 2026 · @SeanD
Overview
Suzerain is a tower defense game built on feudal politics: you hold a home castle in the fog, explore outward with land cards, seat vassal lords on that land, and survive the enemy waves (12 in the test build).
The core tension is that lords are buffer states. Enemies march on the nearest castle, and vassal troops only defend their own lord's land. A lord seated on the frontier soaks the first hit and shields your heartland, but won't ride to your aid. Who you seat where is your defensive layout.
Core loop
1.  Build phase (45 s, skippable with Space, never extendable): draw cards, play land and characters, claim or grant land, build and upgrade castles, play improvement and event cards (troops train from your land, not from gold).
2.  Wave (real time): enemies spawn at the map edge from one to four cardinal directions and march on castles. Troops and castles fight.
3.  Repeat.
Win: clear the last wave (wave 12 in the test build; the full game will be longer). Lose: your home castle falls.
Status of this document (revised Dec 1, 2026). Headings marked (revised) describe the new design: troops come from land, not gold, with new improvements, event cards and calamities. None of that is built yet. Everything else is current as of the prototype on branch polish-and-vassal-ratio; every prototype number lives in scripts/data/balance.gd. TBD marks a value not yet chosen, and every number is a placeholder until playtested.
Map and tiles (revised)
The map is a pointy-top hex grid of radius 8 (217 hexes) around the home castle on the center hex; everything else starts as fog.
• Placement rule: a land tile goes on any open hex inside the map that touches at least one placed tile.
• Map edge: the outer ring (distance 8) is where waves spawn; it's tinted red in the fog.
• Fog and movement: unexplored fog counts as open ground. Only placed mountains block movement.
• Movement is fluid: terrain is tracked per hex, but units move freely across hexes, routing around mountains.
Tile states
State
Meaning
Unexplored
Fog; no tile placed yet
Unowned
Placed but owned by nobody: new land, or fallow land whose lord died
Owned
Owned by you or by one lord
Terrain (gold goes to the tile's owner every build phase; troops come from the tile's own quotas)
Terrain
Gold per phase
Passable
Favoured unit (+30% damage)
Land cards in test deck
Plains
5
Yes
Knight
10
Hills
8
Yes
Heavy
7
Woods
3
Yes
Light
7
Mountains
4
No
—
4
The home tile is plains and starts owned by you.
Terrain no longer sets troop support. Each tile carries its own troop quotas and training timers instead (see Ownership and economy). The quota per terrain is TBD, but lights get more than one slot per tile. Two improvements are locked to terrain: mines (hills and mountains only) and lumber camps (woods only). The land-card counts are the test deck's; the full deck will be larger.
Cards and deck (revised)
The test deck is fixed at 38 cards: 28 land and 10 characters. The full deck will be larger, with improvement and event cards added; the 12-wave limit is only for testing. Cards can only be played during a build phase.
• Land card: places a tile of its terrain on a valid hex. New land starts unowned.
• Character card, two uses:
    ◦ On an unowned, passable tile without a castle (including fallow land): seats that character as a lord, who owns the tile and gets a castle there.
    ◦ On a lord's tile: the character becomes that lord's retainer, adding their trait to the lord.
Land cards are free. Characters and the new card types below cost gold (amounts TBD).
New card types
• Improvement card: builds an improvement on a tile (see Improvements). It costs gold, paid by the tile's owner: you on your own land, a lord on theirs.
• Event card: an occasion such as an aid, where a lord pays you gold once. Lords pay no yearly tribute.
• Calamity card: a bad card, such as having to pay your vassals, or a vassal ignoring your summons for the next round. Calamities are random by design, and each is announced with its effect when it appears. Open: whether an event or calamity resolves when drawn or sits in your hand until played.
Rule
Value
Starting hand
Drawn up to the hand limit
Draw per build phase
Draw up to the hand limit (calamities drawn along the way don't take a slot)
Hand limit
8 cards, +1 per reliquary you own
Empty draw pile
Discard pile is shuffled back in
Characters in the deck
Character
Trait
Aldric
Marshal
Brenna
Castellan
Cedric
Champion
Dunstan
Herald
Elowen
Steward
Fulke
Marshal
Gisela
Champion
Hamon
Castellan
Isolde
Steward
Jory
Champion
Trait effects are under Lords and retainers. Rules for changing the deck between waves are not designed yet. Open: whether played cards go to the discard pile (this decides whether the reshuffle rule can ever trigger), and whether draws skipped at the hand limit are lost or stay on the pile.
Ownership and economy (revised)
You can directly own at most 9 tiles, plus 3 more for each extra castle you hold; land beyond that must go to lords, which is the reason lords exist.
Land actions (build phase, from the tile inspector)
• Claim: take an unowned tile for yourself, if you're under your cap. Costs gold (amount TBD).
• Grant: give an unowned tile to a lord whose land touches it. Costs gold (amount TBD), paid by you.
• Release: give up one of your tiles (not one with a castle on it). Cost TBD.
Gold
• You start with 80 gold.
• At the start of every build phase after the first, each owner collects the gold of every tile it owns (see the terrain table). Stewards add to a lord's income. Mines and lumber camps raise a tile's gold.
• Your gold pays for settling lords, Claim and Grant, improvement and other cards, castles and castle upgrades, church tithes on your land, and calamities such as paying your vassals. It no longer buys troops.
• A lord's gold stays with the lord. It pays for improvements on their land, church tithes there, and one-off aids through event cards. Lords pay no yearly tribute: feudal lords owed occasional fees (an aid when the liege's son was knighted, a relief on taking a fief) and tithes to the church, not annual tribute.
Troops from land. Troops cost no gold. Every tile you own raises troops for you by itself:
• Each tile has a quota for each unit type: how many of that type it can support. Quotas depend on terrain and are changed by improvements. The values per terrain are TBD, but lights get more than one slot per tile.
• Each tile trains toward its quotas with one timer per type: a light every turn, a heavy every 2 turns, a knight every 3 turns (a turn is one build phase).
• Every timer starts at a random point of progress, so a tile's troops don't all appear together.
• At quota the timers idle. Losses restart them, so the rates set how fast an army recovers after a fight.
• Knights are meant to be rare: a small quota and the slowest training, in return for four times a light's damage.
• Open: where a tile's new troops appear; whether timer progress carries over when a tile is granted or goes fallow; and the home tile's starting garrison (the prototype used 2 lights and 1 heavy).
Lords and retainers (revised)
A lord owns land, a castle, their own gold and their own troops. Their troops come from their own tiles' quotas and timers, exactly like yours; lords don't recruit with gold.
Seating a lord
• Play a character on an unowned, passable tile without a castle. They own that tile and get a castle there with 150 HP.
• Seating costs gold, paid by you (amount TBD). A lord's starting gold is TBD.
• Each lord gets a banner colour (purple, teal, orange, pink, yellow, brown, in seating order). Colours past the sixth are TBD, since up to 10 characters can be seated in the test deck.
• A lord's own trait applies to them, just as a retainer's does.
Lord troops (replaces gold-based recruiting)
A lord's tiles raise troops under the same quota and timer rules as yours (see Ownership and economy). A Marshal adds one lance to the lord's quotas: a full 1:2:4 set of 1 knight, 2 heavies and 4 lights. Open: which tile's timers fill a Marshal's extra quota. On certain lords, lights have range (see Soldiers and combat).
Retainer traits (stack: two Champions give +40%)
Trait
Effect on the lord
Marshal
+1 lance of troop quota (1 knight, 2 heavies, 4 lights)
Castellan
+100 castle HP (max and current)
Champion
+20% attack for the lord's troops
Herald
+8 s of your command time over their troops per wave
Steward
+4 gold per build phase
Bishop
Church improvements on the lord's land cost less. An alternative under consideration is +HP for the lord's knights; TBD which. Which characters are bishops is TBD
Longbow lord (name TBD)
The lord's lights gain range (longbowmen). Which characters carry it is TBD
When a lord's castle falls: the lord dies, their remaining troops are removed, and all their land goes fallow (unowned). Fallow land can seat a new lord.
Open: whether the land's improvements survive for the next lord or are lost.
Lords pay you no yearly tribute. Their only payments are one-off: aids through event cards, and the tithe on churches built on their land. You pay for settling them, for granting them land, and when a calamity makes you pay your vassals.
Improvements (new)
An improvement is built by playing an improvement card on a tile. The tile's owner pays the gold (amount TBD): you on your land, a lord on theirs from their own gold, so a lord with no gold can't afford one. Costs and the number of improvements a tile can hold are TBD.
Improvement
Terrain
Effect
Church
TBD
The owner pays a tithe each phase (amount TBD). Troops on the tile are replenished faster (amount TBD, with a floor so knights stay rare).
Intensive agriculture
TBD
A higher knight quota on the tile.
Smithy
TBD
More attack for heavies and knights.
Armorer
TBD
More HP for heavies and knights.
Mine
Hills, mountains
More gold from the tile.
Lumber camp
Woods
More gold from the tile.
Open: whether the smithy and armorer buff the units made by that tile or all of the owner's units, and how bonuses stack.
Castles (revised)
Castles hold soldiers, shoot the nearest spotted enemy within 110 px (about 1.6 hexes), and take half damage from soldiers.
Castle
Starting HP
Arrow damage (per 1 s)
How you get it
Home
400
10
Start of game
Extra player castle
200
6
Build on your own passable tile, 45 gold
Lord castle
150 (+100 per Castellan)
6
Seating a lord
Upgrades (your castles only, 50 gold each, up to level 3)
Per level above 1
Value
Max and current HP
+100
Troop quota
TBD (replaces +2 troop support, which no longer exists)
Arrow damage
+2
Other rules
• Every extra castle you hold raises your land cap by 3.
• At each build phase every castle repairs 25% of its max HP.
• Soldiers deal 50% of their attack to castles.
• When one of your extra castles falls, its surviving troops fall back to the home castle. When your home castle falls, you lose.
• You can move your troops between your castles: select them and right-click a castle.
Soldiers and combat (revised)
Soldiers have no gold cost and no support cost: they come from land. Knights hit four times as hard as a light and are rare, with small quotas and the slowest training. Lights beat heavies, heavies beat knights, knights beat lights. Enemies use the same base stats as your soldiers. Open: at four times a light's damage the heavy's counter may no longer hold against a knight, and the enemy knight chance in Waves was tuned for a knight at twice a light's damage.
Unit
HP
Attack
Cooldown (s)
Damage per second
Speed (px/s)
Beats
Favoured terrain
Training
Light
30
5
1.0
5.0
70
Heavy
Woods
1 per turn
Heavy
55
6
1.2
5.0
50
Knight
Hills
1 per 2 turns
Knight
TBD (65 in the prototype)
TBD
TBD
20.0 (4× a light)
85
Light
Plains
1 per 3 turns
A hex is 40 px from center to corner (about 69 px across), so a light crosses a hex in about one second.
Damage per hit
\text{damage} = \text{attack} \times \text{lord bonus} \times \text{counter} \times \text{terrain}
• Lord bonus: 1 + 0.2 per Champion on the soldier's lord (1 for your troops and enemies).
• Counter: 1.5 when the attacker beats the defender's type, otherwise 1.
• Terrain: 1.3 when the fight's hex is the attacker's favoured terrain, otherwise 1. The fight's hex is the friendly soldier's hex (the side holding the land). Fog gives no bonus.
• Against castles, soldiers deal attack × lord bonus × 0.5.
Open: how the smithy's bonus (heavies and knights) enters this formula.
Targeting
• A soldier attacks the nearest enemy it can walk to without another soldier standing in the straight line between them. If every candidate is blocked, it takes the nearest reachable one anyway.
• Targets are sticky: a soldier switches only when its target dies or its path is cut off.
• Attacks land within 20 px (36 px against a castle). Soldiers re-check for targets every 0.3 s while they have none.
• Soldiers that crowd together push apart.
Spotting
• An enemy is visible, and can be targeted by your troops and castles, while it stands on a placed tile.
• An enemy that attacks is also visible for 2 s afterwards, even in the fog.
Who responds to a spotted enemy
• Your troops: any spotted enemy within 4 hexes of their castle (they chase to 6 once engaged).
• Vassal troops: enemies standing on their lord's land, and enemies that are attacking them. They chase at most 1 hex beyond their lord's land, then walk home when the target dies or breaks off. They never defend another lord's troops or land.
• With no target, troops walk back to their castle.
• Under your orders, vassal troops can go anywhere until their command time runs out.
Deaths are permanent, but a tile's training timers replace the dead (see Ownership and economy). Between waves, surviving soldiers heal to full.
Longbowmen
• Longbowmen are not a new unit: they are lights with range, on certain lords. Their range is 60 px (about 0.9 hex; a melee attack reaches 20 px) and their damage is the same as a light's. What the extra reach costs them, such as lower HP or a minimum range, is TBD.
• Like all vassal troops they attack only enemies on their lord's land or enemies attacking them, so range matters most on lords with several tiles.
• They are still lights for the counter triangle and favoured terrain. Open: whether arrows are blocked by soldiers in the line of fire.
Waves (revised)
There are 12 waves in the test build, each preceded by a 45 s build phase. A wave's size, directions and mix are rolled when it starts, with no warning.
Rules behind the chart
• Enemies in wave w: 2 + 2w + ⌊w² ÷ 24⌋.
• Directions: 1 + ⌊w ÷ 4⌋, capped at 4, picked at random from north, east, south and west. Each direction gets at least one enemy; the rest are spread at random.
• Type of each enemy: knight with chance 0 before wave 3, then 5% × (w − 2), capped at 30%; heavy with chance 25% + 2% × w, capped at 40%; otherwise light.
Open: the formulas and the chart above were tuned for gold-bought armies and a knight at twice a light's damage. They need a retune after the troop changes, especially the knight chance, and again for a game longer than 12 waves.
Spawning and behaviour
• Enemies spawn on passable hexes of the map edge within 35° of their direction, one every 0.35 s, alternating between directions so they arrive together.
• Each marches on the nearest castle it can reach (any castle: yours or a lord's).
• It breaks off to fight any of your soldiers within 70 px, and gives up the chase beyond 140 px.
• If mountains wall off every castle, it leaves the field.
• The wave ends when every enemy has spawned and died; then the next build phase starts.
Player command
You can direct your own troops freely during a wave, and each lord's troops for 12 seconds per wave.
• Select: click a soldier, or drag a box. Your troops and vassal troops can both be selected.
• Direct (waves only): right-click the ground. Selected troops walk there and attack the nearest spotted enemy within 120 px of that point; when it dies they pick the next nearest to the point. Orders last until you cancel them (X) or the wave ends.
• Station: right-click one of your castles to bind selected troops of yours to it (works in either phase).
• Vassal command time: each lord starts every wave with 12 s, plus 8 s per Herald. It drains only while that lord's troops are under your orders. At zero, their orders are cleared and they go back to defending their lord's land. A lord with no time left refuses new orders.
• The inspector shows each selected lord's remaining command time.
A calamity card can make a lord ignore your summons for the next round. What exactly that cancels (the lord's command time for a wave, or all orders to them) is TBD.
Controls
Input
Action
Click a card, or 1–9
Select a card; click a hex to play it (green outline = valid, red = not)
Esc, or right-click
Cancel the selected card or selection
Click a tile
Inspect it: claim, grant, release, build or upgrade a castle, recruit
Click / drag
Select troops
Right-click ground
Direct selected troops (during a wave)
Right-click your castle
Station selected troops there
X
Cancel orders for selected troops
Space
Start the wave early
WASD, arrows, middle-drag
Pan
Mouse wheel
Zoom (0.4× to 2.5×)
M
Mute or unmute sound
F1
Debug panel: spawn enemies, game speed, target lines, test layout, +200 gold
Decided versus placeholder (revised)
The rules below were decided by you; everything else in this document is a prototype placeholder that you can confirm, change or cut. Every number is a placeholder until playtested.
Decided
• Hex map, home castle in the center, fog explored by playing land next to known tiles.
• Land, character, improvement, event and calamity cards. Characters become lords on land or retainers on lords. Land cards are free; the other types cost gold.
• Limited land you can own directly; the rest goes to lords.
• Troops come from land, not gold. Each tile has per-type quotas and its own training timers (light 1 per turn, heavy 1 per 2 turns, knight 1 per 3 turns), each starting at a random point of progress. Lights have more than one slot per tile.
• Knights are rare and hit four times as hard as a light.
• Gold pays for settling lords, Claim, Grant, cards, castles and upgrades, church tithes and calamities. Land produces gold; mines and lumber camps raise it.
• Lords pay no yearly tribute. They pay one-off aids through event cards and tithes, and pay for their own improvements from their own gold.
• Improvements: church, intensive agriculture, smithy, armorer, mine (hills and mountains), lumber camp (woods).
• Calamity cards are bad, random and announced with their effects.
• Waves come in varying amounts from cardinal directions, with no warning.
• Enemies march on the nearest castle; spotted on placed tiles; nearby troops respond.
• Vassals attack only enemies on their lord's land or attacking them, chase at most 1 hex beyond it, and never defend other lords' troops or land. You can command vassal troops for a limited time.
• Longbowmen are lights with range, on certain lords.
• Targeting: nearest reachable enemy not behind another soldier, sticky until dead or cut off; directed troops measure from the order point.
• Counter triangle and terrain bonuses as in the unit table.
• Mountains block movement. In a split fight, the defender's hex counts.
• A fallen lord dies and their land goes fallow. The deck is fixed, not built by the player, and grows beyond the 38-card test deck. Twelve waves is the test-build limit. Godot 4.7, GDScript.
Placeholders in the prototype
Open question
Current placeholder
Land cap growth
9, +3 per extra castle
Per-tile troop quotas
TBD per terrain; lights above 1 per tile
Gold costs
TBD for settling, Claim, Grant, Release, improvements, tithes and calamities; castles 45 and upgrades 50 as before
Lord starting gold
TBD (30 in the prototype)
Retainer effects
Marshal (+1 lance), Castellan, Champion, Herald, Steward, Bishop (cheaper churches, or knight HP)
Knight stats
4× a light's damage; HP, attack and cooldown TBD
Longbow trade-off
Range 60 px, same damage as a light; cost of the reach TBD
Vassal leash
1 hex beyond the lord's land
Between waves
Survivors heal fully, castles repair 25%, deaths permanent
Draws and hand limit
5 to start, 3 per phase, limit 8
Fog and movement
Fog is open ground
Response radius
4 hexes from the castle (your troops)
Who counts as "defender"
The friendly side
Vassal command limit
12 s per lord per wave, +8 s per Herald
Wave sizes and mix
Formula in Waves; needs a retune
Added by me to make the prototype playable (not in your design)
• Castles shoot: without it, defenders lost every even fight.
• Siege is slow: soldiers deal half damage to castles.
• Attacking reveals: otherwise enemies could grind a castle down unseen from an adjacent fog hex.
• Unreachable castles: if mountains wall off every castle, enemies give up and leave, so a wave can always end.
Still to design: the open items marked in each section; deck-changing rules between waves; a larger deck and a game longer than 12 waves; real art and sound; the target difficulty. A scripted strategic bot reached waves 6–12 (usually about 9) and never won, but it predates the new troop rules.