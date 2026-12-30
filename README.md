# ZIsland

A cartoon zombie game on an open island, for one to six players. Ten minutes of daylight to gather and build,
then the horde comes, and every wave is bigger than the last. Made with Godot 4.8.

![Wave 5: a runner has reached the house](docs/night.jpg)

## Download

The finished game is on the [releases page](https://git.novora.ai/james/ZIsland/-/releases). Unpack it and start it,
nothing has to be installed.

| System | File | Start |
|---|---|---|
| Linux from 2022 or newer, such as Ubuntu 22.04 or Debian 12, x86_64 | `ZIsland-…-linux-x86_64.tar.gz` | `ZIsland.x86_64` |
| Windows 10 or newer, x86_64 | `ZIsland-…-windows-x86_64.zip` | `ZIsland.exe` |
| macOS 13 or newer on Apple silicon, 12 or newer on Intel | `ZIsland-…-macos-universal.zip` | `ZIsland.app` |

The programs carry no certificate that Microsoft or Apple know, so both systems object to the first start:

- **Windows** says "Windows protected your PC". Click *More info*, then *Run anyway*.
- **macOS** says that it could not check the app. Close the message, open *System Settings > Privacy & Security*, and click
  *Open Anyway* further down. Every new version of the game needs this once.

The first start takes longer than the later ones. Should the game close at once on Windows, start it with
`ZIsland.exe --rendering-driver vulkan`. Some Intel Macs with Iris Plus graphics (2020) cannot run it at the moment, because
of [a fault in Godot](https://github.com/godotengine/godot/issues/123421).

To change the game, open its source in Godot 4.8, the standard edition, and press F5. Godot imports everything when it opens
the project for the first time.

## How a run goes

- You start in an empty clearing with 400 points, 20 wood, a wooden axe and pickaxe, a few planks, a door, two Boom
  Fruits and the Pea Shooter, a pistol that never runs dry.
- **By day** chop trees for wood (axe, or bare hands if you have to), mine boulders for stone and ore for metal
  (pickaxe). All of it grows back. Craft, build, and visit a Brain-O-Matic, the pink vending machine that sells guns.
- **After ten minutes** the zombies walk in from everywhere. A Snooze Button (1,000 points) adds five minutes each time.
- Every zombie is worth points. Heads, arms and legs come off; a zombie without legs crawls on.
- Only the best score and the best wave are remembered. Everything else starts fresh.

![Day 1: ten minutes to gather, craft and build](docs/day.jpg)

### Building

There is no build mode: put a plank, a door or anything else that can be set down in a hand and click. **R** tilts a
plank (wall, ramp, ceiling), **Q** turns it, and it snaps to its neighbours. Build as high as you like.

| | Wood | Stone | Metal |
|---|---|---|---|
| Wall | 900 | 4,500 | zombie-proof, they walk around it |
| Door | 2,600 | 10,000 | 26,000 |

Metal doors and the holes in metal windows are the only metal things the horde can get through. Boarding up a window or
a door costs wood and earns points. A broken part leaves its outline behind and can be built again. The pickaxe takes your
own parts down again, and knocks a home-made Brain-O-Matic loose so it can stand somewhere else.

### Buttons

| | |
|---|---|
| Left / right mouse button | left / right hand. The first click only chooses the hand, the next ones use what it holds |
| 1 to 9 | swap the chosen hand with that hotbar slot |
| C, I | craft, inventory |
| R, Q | tilt and turn a part while building. Otherwise reload, and look over the other shoulder |
| E | open, use; hold it at a window or a door to board it up |
| T | trade with a friend next to you. Y takes an offer, N turns it down |
| Ctrl (Option on a Mac), or hold right mouse while the right hand is empty | aim |
| F | swing the bat |
| N | bring on the night early |
| M, Tab | map, scores |
| WASD, Space, Shift | move, jump, sprint |
| Esc | pause, with every button on one page |

These are the keys of a US keyboard. On others the keys in the same places do the same, and the game shows what is printed on
them. A gamepad works as well: touch it, and the screen shows its buttons instead.

Guns get better in the Brain-O-Matic: drag one into its slot and press Upgrade.

### Trading

Walk up to a friend and press T. Click on up to four of your things and four of theirs: points, wood, stone, metal, parts,
tools, Boom Fruit, guns. A click puts more on the table, a right click takes some back, Shift makes it ten times as much. Guns
keep their level and what is left in them, tools stay as worn as they are. Nobody can carry the same gun twice, so that only
works as a swap. One empty side is fine too: a present, or a request. When somebody owns more than fits, the arrows beside the
squares (or the mouse wheel) turn the page.

### Playing together

One player hosts from the menu, the others join. Games on the same network show up by themselves. For friends elsewhere the
host switches on *Let friends join over the internet*: the game asks the router to open UDP port 24565, and the pause menu then
shows the address to pass on. Port 24566 is for the list of games. The host runs the world. Everybody needs the same version of
the game.

**Windows and macOS ask whether the game may use the network.** Allow it, otherwise friends cannot join and the list of games
stays empty.

- **Windows:** after a No, look for ZIsland in the inbound rules of the Windows firewall and delete them, then it asks again.
  On an account without administrator rights it blocks the game whatever you answer. An administrator has to allow it there.
- **macOS:** after a No, switch it on in *System Settings > Privacy & Security > Local Network*. A Mac may refuse the first
  attempt while it is still asking: just try again. It asks once more after every new version.

When the network fails for a moment, the game goes on as soon as it is back. After 15 to 30 seconds without a sign of life a
player is out, and can join again.

## How it is put together

| Folder | What is in it |
|---|---|
| `scripts/game` | `main` swaps the menu for a game, `game` holds the rules, `loot` crates and power-ups |
| `scripts/player` | `player` moves, `arsenal` hands and guns, `builder` placing parts, `pack` the slots, `rig` the body |
| `scripts/building` | `build_grid` every built part and what holds it up, `build_nav` where the horde can walk among them |
| `scripts/zombie` | `horde` runs them all, `flow` the shared way-finding field, `zombie` one body |
| `scripts/world` | the baked island, trees and rocks that can be used up, effects |
| `scripts/ui` | every screen, painted in code. `style` holds colours, fonts and shapes |
| `scripts/data` | the tables to change when balancing: `weapons`, `parts`, `foes` |
| `scripts/autoload` | `Net` connections (`link` carries the messages), `Settings` preferences, `Sfx` sound and music |

Everything that is saved lives in `user://`: `best.json` (score and wave) and `settings.cfg` (preferences, name, looks).

## Rebuilding things

The finished files are in `assets/` and `scenes/world/`; none of this is needed to play or to change the rules. The commands with
`godot` need a project that was opened in the editor once, or imported with `ci/import.sh`.

**Models.** Every model is written in Python and built by Blender 5.3. In Blender's Python console:

```python
import sys; sys.path.insert(0, "<project>/art_source")
import workshop; workshop.sale_sign()      # or nature, props, props2, buildings, weapons, characters
```

Each function writes its own GLB to `assets/models`. `art_source/zisland_assets.blend` holds the lot.

**Island.** `tools/worldgen/layout.py` places things, `island_shape.py` shapes the land. Needs numpy, scipy and pillow.

```sh
cd tools/worldgen && python gen_island.py map.png
godot --path ../.. --script res://tools/bake_island.gd      # not --headless: the plants would come out empty
```

A new model needs its box in `tools/worldgen/aabb.json` before it can be placed. Things added after `foliage()` leave the
woods as they are; things added before it shuffle every plant on the island.

**Icons.** Photographed from the models, then given a sticker rim. Needs numpy, scipy, pillow and rsvg-convert.

```sh
mkdir -p /tmp/raw
godot --path . --script res://tools/make_icons.gd -- out=/tmp/raw only=axe,roof
python art_source/ui/stickers.py /tmp/raw assets/ui/icons
```

**Sound.** Zombie voices, reload clicks and music are cut from the recordings in `art_source/audio/raw`, all others are
made from scratch. Needs numpy, scipy and ffmpeg.

```sh
python -I art_source/audio/make_audio.py voices music effects ambience only=pistol,boom
```

## Tests

Each test starts the real game and plays it. With `--headless` they skip the pictures, otherwise those end up in the folder
given with `out=`. They never touch your own record.

```sh
ci/import.sh        # once, if the project was never open in the editor
godot --headless res://tests/run.tscn -- test=craft do=solo,hands,chop,mine
```

| Test | Steps |
|---|---|
| `craft` | `solo`, then `start hands chop mine wear craft bag place tower ramp pry board door shop clock vendor fruit metal shoulder rich marks` |
| `keys` | `pages play`, then `walk clicks fists wheel build bag pad shop escape map trade night`, with real key presses and clicks |
| `play` | `solo`, then pictures (`day home results guns` …), endurance (`soak`), sieges (`siege`), jams (`stuck`), speed (`perf`) |
| `pair` | `part=build`, `trade`, `barter`, `swap`, `fight` or `night`; start one with `role=host` and one with `role=join`, for `night` a third with `role=late`. They share a new, empty folder: `out=` |
| `save` | `saving`. Set `XDG_DATA_HOME` to a folder of its own and pass `keep=1` |
| `flow_test`, `paths`, `gpu` | way-finding, how trees cut up the map, where the graphics chip spends its time |

`test=check` only compiles every script. `flat=1` takes pictures of the screens without the world behind them, which is quick.

## Builds

The project lives on [GitLab](https://git.novora.ai/james/ZIsland), and GitHub gets a copy of everything. GitLab builds the
game after every push (`.gitlab-ci.yml`), for all three systems on one Linux machine: Godot's own exporters can do that.
`ci/get_godot.sh` fetches Godot and its export templates, `ci/test.sh` runs the tests above without a screen, and
`ci/export.sh` exports with one of the presets of the project and packs the result together with the licences.

```sh
ci/import.sh && ci/export.sh windows test      # or linux, or macos. Ends up in release/
```

**A new version** needs its number in the project settings (Application > Config > Version). Then push a tag with the same number,
such as `v1.0.0`, and the three archives appear on the releases page.

## License

```
Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
```

This program is free software: you can redistribute it and/or modify it under the terms of the GNU General Public License as
published by the Free Software Foundation, either version 3 of the License, or (at your option) any later version
(`GPL-3.0-or-later`). It is distributed in the hope that it will be useful, but without any warranty. See [LICENSE](LICENSE).

That goes for everything made for this game: code, shaders, models, pictures and sounds. The work of others keeps its own licence:

| What | Licence |
|---|---|
| Music, zombie voices and reload clicks from OpenGameArt (`art_source/audio/raw`, and what is cut from them in `assets/audio`) | CC0 1.0, each one is listed in [CREDITS.md](art_source/audio/CREDITS.md) |
| Luckiest Guy (`assets/fonts`), Copyright (c) 2010 Brian J. Bonislawsky DBA Astigmatic | [Apache License 2.0](assets/fonts/LuckiestGuy-LICENSE.txt) |
| Bangers (`assets/fonts`), Copyright 2010 The Bangers Project Authors | [SIL Open Font License 1.1](assets/fonts/Bangers-OFL.txt) |
| Lilita One (`assets/fonts`), Copyright (c) 2011 Juan Montoreano, with Reserved Font Name Lilita | [SIL Open Font License 1.1](assets/fonts/LilitaOne-OFL.txt) |
| [Godot Engine](https://godotengine.org), which every download contains | MIT. `THIRD-PARTY.txt` in the download lists it with all its parts and their licences |
