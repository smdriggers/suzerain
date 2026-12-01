# Suzerain

A tower defense game built on feudal politics: explore the fog with land cards, seat vassal lords, and survive 12 waves. Design: [docs/DESIGN.md](docs/DESIGN.md) · Progress: [docs/CHECKLIST.md](docs/CHECKLIST.md)

## Running

Open the folder in Godot 4.7 and press F5.

## Controls

| Input | Action |
|---|---|
| Click a card / `1`–`9` | Select a card; click a hex to play it |
| Esc / right-click | Cancel card or selection |
| Click a tile | Inspect it: claim, grant to a lord, build or upgrade castles, recruit |
| Drag | Box-select troops |
| Right-click ground (during a wave) | Direct selected troops there |
| Right-click your castle | Station selected troops at that castle |
| `X` | Cancel orders for selected troops |
| Space | Start the wave early |
| WASD / arrows / middle-drag, wheel | Pan, zoom |
| M | Mute / unmute sound |
| F1 | Debug panel: spawn enemies, time scale, target lines, test layout, gold |

## Tests

From the project folder, with `godot` being the Godot 4.7 console executable:

```
godot --headless --path . --fixed-fps 60 --script res://tests/run_tests.gd
godot --headless --path . --fixed-fps 60 --script res://tests/soak.gd
godot --path . --script res://tests/screenshot.gd -- shot.png
```

`run_tests.gd` exits non-zero on failure. `soak.gd` has a bot play all 12 waves and prints a line per wave. By default it's a naive bot that plays cards anywhere; set the environment variable `SOAK_BOT=smart` for a bot with a sensible strategy (compact growth, mountains as outer walls, lords as buffers, extra castles, counter mix).
