# Suzerain

A tile defense game about feudal politics. You hold one castle in the middle of a fogged-in land. Explore outward with land cards, seat vassal lords to hold the frontier, and survive 50 waves of invaders.

The catch: your vassals defend only their own land. A lord on the border takes the first blow and shields your heartland, but won't ride to your rescue. Who you seat where is your defense.

> **Test build.** This is an early prototype: art, balance and rules are all still changing. Feedback is very welcome.

## Download and play

**Windows**

1. Go to the [Releases page](https://github.com/smdriggers/suzerain/releases) and download the latest `Suzerain-windows.zip`.
2. Unzip it anywhere and run `Suzerain.exe`. No install needed.
3. Windows may warn that the app is from an **unknown publisher**, because test builds aren't code-signed. Click **More info → Run anyway**.

Needs Windows 10 or 11 (64-bit) and a graphics card with Vulkan support (most from the last several years).

**Mac**

1. Download the latest `Suzerain-macos.zip` from the [Releases page](https://github.com/smdriggers/suzerain/releases) and unzip it.
2. Drag `Suzerain.app` to your Applications folder (or anywhere) and open it.
3. The first time, macOS will refuse to open it, because test builds aren't notarized by Apple. Open **System Settings → Privacy & Security**, scroll down, and click **Open Anyway** next to Suzerain. You only have to do this once.

Needs macOS 11 or later. Runs natively on both Apple Silicon and Intel Macs.

## How to play

New to it? Press **Esc** and choose **Tutorial**. Sir Guillaume walks you through land, waves, vassals, stances, building and cards over three small waves (about 15 minutes). The tutorial can't be lost, and at the end you can keep playing the same realm toward wave 50. **Skip tutorial** is in the Esc menu.

### The goal

Survive all 50 waves. They start small and grow steadily; after wave 12, each wave brings more enemies and they hit harder and last longer. You lose if your **home castle** (the one in the middle) falls.

### Each round

1. **Build phase (45 seconds).** An hourglass at the top counts down. Play cards, spend gold, and set up your defenses. Press **Space** to start the wave early.
2. **Wave.** Enemies march in from the map's edge, from one to four directions, and head for the nearest castle. Your troops and castles fight back.

### Cards

You start with 5 cards. Each build phase, **click the draw pile** (or press **C**) to take your 2 free cards. Extra cards cost 5 gold each. You can hold up to 8.

To play a card, click it, then click a highlighted hex. Some event cards play the moment you click them.

- **Land:** place a new tile next to land you've already explored. Plains, hills, woods and mountains each give different gold and troops. Mountains block movement, so you can use them to wall off approaches.
- **Character:** costs gold, with three uses.
  - On an **unowned tile**, they become a **lord**: they own the tile, get a castle and raise their own troops.
  - On a **lord's tile**, they join that lord as a **champion** and add their trait.
  - On **your own castle**, they become **your** champion.
- **Improvement:** build something on an owned tile, such as a church, smithy or mine. The tile's owner pays.
- **Event:** a helpful card you can play when you like, sometimes even mid-wave.
- **Calamity:** bad luck that strikes the moment it's drawn.

Select a card and press **Delete** to discard it for free.

### Land, gold and troops

- **Gold:** every tile you own gives you gold each build phase.
- **Troops:** troops cost no gold. Each tile you own trains its own lights, heavies and knights, up to that tile's quota.
- **Land limit:** you can own only a limited number of tiles yourself (more with extra castles, and more again for each castle you upgrade to the top level). The rest of the land has to go to lords, which is what lords are for.
- **Tile actions:** click a tile to claim it, grant it to a neighbouring lord, upgrade it, or build a castle.
- **Upgrades:** upgrading land or a castle raises its gold and its troop quota. Upgraded land shows it: farmland spreads over plains, villages grow in woods, and mines open in hills and mountains.

### Troops in battle

Lights beat heavies, heavies beat knights, and knights beat lights. Each type also fights better on its favoured terrain: lights in woods, heavies on hills, knights on plains.

- **Your troops:** drag to select, then right-click to direct them. Right-click one of your castles to station them there. Troops only go where you've explored.
- **Stances:** with your troops selected, pick how they fight. **Aggressive** (the default) answers enemies up to 4 hexes from their post or castle. **Defensive** stays within a hex and a half. **Stand ground** holds its spot and fights only what comes into reach. **No attack** never fights, for pulling troops back.
- **The fog:** enemies march through the fog from the edge of the map, but they can't attack from it, and once they step onto your explored land they can't slip back into it.
- **Vassal troops:** you can command these for only a few seconds each wave. After that, they go back to guarding their lord's land.

### Controls

| Input | Action |
|---|---|
| Click a card, or **1–9** | Select a card, then click a hex to play it |
| **C** | Take a card from the draw pile |
| **Delete** | Discard the selected card |
| Click a tile | Inspect it: claim, grant, upgrade, build |
| Click or drag | Select troops |
| Double-click a soldier | Select every soldier of that kind on screen |
| Right-click | Direct selected troops, or station them at your castle |
| **X** | Cancel the selected troops' orders |
| **Q / E / R / T** | Stance: aggressive / defensive / stand ground / no attack |
| **Space** | Start the wave early |
| **P** | Pause |
| **Esc** | Clear the selection, or open the menu (restart, new game, quit) |
| **H** | How to play |
| **WASD**, arrows, middle-drag | Pan the camera |
| Mouse wheel | Zoom |
| **M** | Mute sound |

## For developers

Suzerain is built with [Godot 4.7](https://godotengine.org/) and GDScript. Open `project.godot` in the Godot editor to run it from source. The design notes are in [docs/DESIGN.md](docs/DESIGN.md), and every balance number is in [scripts/data/balance.gd](scripts/data/balance.gd).

Run the tests:

```
godot --headless --path . --fixed-fps 60 --script res://tests/run_tests.gd
```

Play the tutorial through with a bot (add `TUT_RUSH=1` to ignore every step and just start each wave):

```
godot --headless --path . --fixed-fps 60 --script res://tests/tutorial_run.gd
```

Build the Windows and Mac releases (needs Godot's 4.7.2 export templates):

```
godot --headless --path . --export-release "Windows Desktop" build/Suzerain.exe
godot --headless --path . --export-release "macOS" build/Suzerain-macos.zip
```
