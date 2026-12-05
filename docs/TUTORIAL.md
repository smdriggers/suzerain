# Tutorial plan

Status: **built (Dec 4).** The code is `scripts/game/tutorial.gd` (the steps and scripted waves), with hooks in `game.gd` and the narrator panel and highlights in `hud.gd`. `tests/tutorial_run.gd` plays it through. The lines below are the plan; the shipped lines are in `tutorial.gd`.

**How it was built, where it differs from the plan:**
- It's started from the Esc menu ("Tutorial"); the game has no title screen yet. Restarting from the menu during the tutorial restarts the tutorial.
- No portrait: the panel shows Sir Guillaume's name, his line, and Continue (Enter) or "Skip this step". The game pauses only for lines said during a wave (the build timer is frozen anyway).
- Highlights are gold boxes round cards, tile buttons, stance buttons, the draw pile, the top bar and Start wave, and gold rings on hexes.
- If the player rushes ahead (starts a wave early), the steps left behind are skipped but their setup still happens (cards dealt, the treasury opened).
- Castles can't drop below 10% HP while the tutorial runs, in every castle, so Cedric can't be lost either. If you have no soldiers when a wave starts, four of Guillaume's household ride out.
- The land limit is 4 until chapter 5, then the normal 9.
- If Cedric ends up with no unowned land beside him, Guillaume hands over a Plains card to place there.
- Waves: 3 lights from the north; then 3 from Cedric's side and 3 from the side with most of your land; then 19 from three sides (7, 7, and 5 on Cedric's side). After wave 3 the next wave can't start until you choose Keep playing (or New game).
- Keep playing restores everything normal: the hourglass, the land limit, calamities in the deck, rolled waves.

## Decided

- **Narrator:** Sir Guillaume, your late father's castellan. His voice is matter-of-fact: short sentences, what things are and what to do, no flourish. (Not Aldric: Lord Aldric is the marshal card in the deck.)
- **Rails are loose.** Each step points at one thing and waits for it to happen; the player is free to do anything else meanwhile. Nothing is locked.
- **The tutorial can't be lost.** The home castle can't fall below a sliver of HP, and the waves are scripted small enough to beat. If the player has no soldiers left when a wave comes, Guillaume's household (a few of his own men) rides out to hold the keep.
- **The final battle is just a big wave**, no named leader.
- **After the final wave** the player chooses: keep playing this realm as a normal game (the wave count carries on toward 50, at normal difficulty), or back to the menu.

## Shape

- **A separate scenario** from the main menu ("Tutorial"): fixed map, fixed card order, scripted waves.
- **Seven short chapters**, one idea each, about 15–20 minutes in all.
- **A narrator panel** (portrait, name, text, Continue) above the hand. It pauses the game while it talks.
- **Show, then wait.** A step highlights one thing (a glowing hex, card or button), says what it does, and waits for it to happen. If the player does something else first, that's fine; if they try something the game refuses, the existing refusal reason says why.
- **The build timer is frozen** in the tutorial; each wave starts when the player presses Start wave (Guillaume asks them to).
- **Escape** opens the menu as usual, with "Skip tutorial".

## Story

You are the heir of a small frontier holding. Your father is dead. Sir Guillaume, his castellan, has kept the keep and now teaches you to hold it. The country around is unmapped fog. Raiders in black come out of the north.

The arc: from one castle and three soldiers to a small realm with a vassal and a second castle, standing against the raiders' whole force in the last chapter.

## Chapters

### 1. The land: cards, tiles, gold, troops, terrain

**Teaches:** land cards, placing tiles, claiming land, gold, troops raised from land, terrain bonuses, the draw pile.

**Setup:** only the home hex explored. 80 gold. Hand: Plains, Woods, Hills. Draw pile scripted.

**Steps:**
1. *Guillaume:* "My lord. This keep is what your father left you. Everything past it is unmapped."
2. Highlight the hand. *"Land cards map the country. Pick the Plains and set it next to the keep."* Player places it.
3. *"Plains. Four gold a season. It raises two light troops, a heavy and a knight."* Point at the card's yield text.
4. Highlight the new tile; the Claim button glows. *"Claim it. Its gold comes to you, and its soldiers serve your castle. Five gold."* Player claims it.
5. *"Now the Woods and the Hills. Claim them too."* On each: *"Woods: poor in gold, good for light troops."* / *"Hills: ten gold, and heavies."*
6. **Terrain bonus:** *"Each type of unit fights best on one terrain: light troops in woods, heavy troops in the hills, and knights on the plains."* An icon over each of the three tiles.
7. Highlight the draw pile. *"You get two cards free each season. More cost five gold each. Take your two."* (Scripted: a Plains and a Mountains.)
8. Point at the top bar. *"Gold comes in at the start of each build phase. Soldiers grow back on the land you hold, up to its quota."*

**Done when:** four tiles explored, three claimed.

### 2. The first wave

**Teaches:** starting a wave, spotting, the fog rules, castles shooting, troops defending.

**Setup:** wave 1 scripted: 3 light raiders from the north, where the player has explored.

**Steps:**
1. *"Raiders, from the north. Three. Start the wave when you're ready."* Highlight Start wave / Space.
2. While the first raider is still in the fog: *"They can move through the fog unseen. They can't strike from it. To reach us, they have to step onto our land."*
3. When it's spotted: *"There. Your soldiers go for anything that comes close. The castle's archers shoot whatever comes in range."*
4. *"Lights beat heavies, heavies beat knights, knights beat lights."*
5. Wave over: *"Wounded men heal between waves. The dead stay dead. Your land raises new soldiers each season."*

**Done when:** wave 1 is over.

### 3. More land, and your first vassal

**Teaches:** the land limit, character cards, seating a lord, granting land.

**Setup:** Hand: two land cards and Cedric (Captain). The tutorial's land limit is set low enough to be hit here.

**Steps:**
1. *"Place both."* When the player can't claim another tile (or Guillaume points at the land count): *"That's as much as you can hold yourself. Land past that limit can be given to your vassals."*
2. Highlight Cedric. *"Play a character on unowned land and he becomes your vassal: a lord with his own castle and his own soldiers."* Player seats him on a highlighted tile.
3. *"Cedric's land pays Cedric and raises his soldiers. He defends his own land and nothing else. Anyone who comes at you through it meets him first."*
4. Highlight an unowned tile touching Cedric's; the Grant button glows. *"Grant him this one. Five gold. More land, more men."*

**Done when:** a vassal holding two tiles.

### 4. Fighting together: stances and command

**Teaches:** selecting troops, stances, posts and orders, commanding a vassal's troops on the clock.

**Setup:** wave 2 scripted: raiders from two sides, one through Cedric's land, one at yours.

**Steps (build phase):**
1. *"Select your soldiers. Click one, or drag a box."*
2. Stances, with the matching button highlighted:
   - *"Aggressive: they go after any enemy near their post or castle. That's the default."*
   - *"Defensive: they fight within a hex and a half of their post, then come back."*
   - *"Stand ground: they stay put and fight only what reaches them."*
   - *"No attack: they don't fight at all. Use it to pull men back."*
   *"Set them to Defensive and right-click the highlighted tile to post them there."*
3. **During the wave**, when Cedric's land is hit: *"Cedric fights for his own land only. You can command his men for a few seconds each wave. Select them and right-click where you need them."* The timer shows in the panel. *"When the time runs out, they go back to his land. Favor and Crusade cards buy more."*

**Done when:** wave 2 is over, a stance has been set, and the vassal's troops have been commanded once.

### 5. Building up: upgrades, castles, improvements

**Teaches:** upgrading land, building castles (and the land they let you hold), upgrading castles, improvements.

**Setup:** 200 gold. Hand: Manor Houses (an improvement) and a land card.

**Steps:**
1. Highlight an owned plains tile; the Upgrade button glows. *"Upgrading land gives more gold and more soldiers. Twenty-five gold."*
2. Highlight an owned tile two hexes out; Build castle glows. *"A second castle. Soldiers report to the nearest one, it shoots at raiders, and each castle lets you hold more land."* After: *"Build castles on land you haven't upgraded. A castle's tile grows with the castle; upgrades already on the land are lost."*
3. Highlight the home castle. *"Upgrade the keep. Stronger walls, harder arrows, more soldiers. At the top level it lets you hold more land again."*
4. Highlight Manor Houses and an owned tile. *"Improvements. Whoever owns the land pays: you, or your vassal from his own purse."*

**Done when:** one land upgrade, a second castle, one castle upgrade, one improvement.

### 6. Fortune: events and calamities

**Teaches:** event cards (played on click, on a tile, and any time), calamities.

**Setup:** Hand: Good Harvest, Muster, Favor. A mild calamity waits on the draw pile.

**Steps:**
1. *"Events. One-off. Good Harvest is played just by clicking it."*
2. *"Muster is played on your land. It raises that tile's soldiers now."*
3. Point at Favor's "Any time" tag. *"Any-time cards work in the middle of a wave. Keep that one."*
4. *"Take a card."* The calamity resolves. *"Calamities happen the moment they're drawn. You can't refuse them. Be ready for them."*

**Done when:** two events played, one calamity drawn.

### 7. The raiders' whole force

**Teaches:** nothing new. It puts everything together.

**Setup:** a free build phase, then the biggest wave yet, from three sides. Tuned so a player who did the chapters wins, with Favor in hand to help.

**Steps:**
1. *"They're coming with everything they have. Three directions. Get ready, and start the wave when you are."* No highlights; short hints only if the player sits idle.
2. During the wave, one line per beat: first contact (*"Here they come."*); Cedric's land under attack (*"Cedric's land. Send his men, or play Favor."*); the last raiders (*"That's the last of them."*).
3. Victory: *"It's over. The land is yours, my lord."*
4. End screen: "Tutorial complete", with **Keep playing this realm** and **Back to menu**.

**Done when:** the wave is beaten.

## What has to be built

- **Tutorial director:** a node that runs a list of steps (say, highlight, wait for a condition, give cards, set the next wave) and lasts across phases.
- **Scripted setup:** fixed map and card order, scripted wave sizes and directions, a frozen build timer, a lower land limit for chapter 3.
- **Highlights:** a glow on a hex, a hand card, a tile action button or a HUD element.
- **Narrator panel** (portrait, text, Continue) in the HUD.
- **Can't lose:** a floor on the home castle's HP and Guillaume's household riding out if the player has no soldiers.
- **Main menu entry**, Skip tutorial, and the end screen with Keep playing.
