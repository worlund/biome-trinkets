# Biome Trinkets

A WoW Forever addon (client 1.60.1, interface 16001). It marks the items whose bonus is active right now:

- **Biome items**: stronger in one kind of area (Briarwood Reed in Marsh and Swamp areas).
- **Place items**: only work in named zones (Swamp Roamer's Band in Dustwallow Marsh).
- **Creature items**: stronger against one kind of enemy (Cannonball Runner against Undead).
- **Armour sets** with such a bonus, once enough pieces are worn.

It draws a mark on those items in the trinket menu addon it supports (bar, lists, pinned lists) and adds a line
to their tooltips. That addon is optional and is not modified; the `.toc` names it under `OptionalDeps`.

## Install

1. Download `BiomeTrinkets-<version>.zip` from the [latest release](https://github.com/worlund/biome-trinkets/releases/latest).
2. Extract it into `World of Warcraft\_forever_\Interface\AddOns`, so that you get
   `AddOns\BiomeTrinkets\BiomeTrinkets.toc`.
3. Restart the game fully and tick **Biome Trinkets** in the AddOns list.

Type `/biome` in game to check it sees where you are.

## What to wear: setups and the next-boss card

The marks show which items have a bonus. This part says what to put on, and does it in one click.

- **The Plan page** (`/biome setups`): one dungeon or raid, the one you are in or any other from its list.
  A row a boss: what it is, and the trinkets you would wear against it. Under the rows your setups, and
  every trinket you wear or carry.

  | On the page | Does |
  |---|---|
  | A boss's row | Picks the boss: your trinkets with a bonus against it light up |
  | A trinket | Into the setup in view, or out of it. With no setup yet, starts one |
  | **Save the suggested as setups** | A setup for each kind or biome you own a trinket for. Nothing to tick |
  | A setup's chip | Brings it into view: its rows light up, and the trinkets with a bonus for what it is for |
  | **Tie to this boss** | The setup in view for the boss picked (`*`), whatever the boss is |
  | A square | Click: the next trinket goes here. Right-click: empty. An item can be dropped on it |
  | **Advanced** | The kinds and biomes of the setup in view, to set by hand |

  A setup you start yourself is for what its trinkets have a bonus for ("In Marsh and Swamp (from its
  trinkets)"), in dungeons and out. Advanced overrides that; one started for a boss is for that boss alone.
  | `?` on a row, or a right-click on it | The Mappings page on that boss, to say what it is |
- **The card** (`/biome card`): a small movable window inside dungeons and raids. It names the next boss,
  shows the setup that fits it, and **Wear** puts it on. With no setup it suggests your trinkets with a bonus.
- **Which boss is next** is a guess: the first still alive after the last kill. Click the boss's name to pick
  another. A fight under way, or the one you last wiped on, is known for certain.
- **Reminder**: on a ready check or a pull countdown the card blinks if the setup is not on.
- A setup tied to the boss wins over one for its kind; a kind and a biome on one setup mean both.

## Use

| Do | How |
|---|---|
| See what it sees | `/biome` |
| The window (pages: Plan, Mappings, Settings) | minimap button |
| Straight to a page | `/biome setups` (Plan), `/biome config` (Settings) |
| The next-boss card on or off | `/biome card`, or its chip on the Settings page |
| The card lost under something | Settings page: **Put it back at its first place**, then drag it where you want it |
| What the client reveals about your target | `/biome target` |
| Tooltip line / minimap button on or off | `/biome tooltip`, `/biome minimap` |
| Drop all your own mappings | `/biome reset` |
| The recorder off or on, or emptied | `/biome record`, `/biome record clear` |

The mark: five styles (Border, Brackets, Dashes, Glow, Dot), sizes 1 to 4, six colours, and an optional pulse.
The settings window shows a live preview of what you pick.

Own mappings: open the settings, pick **This place** or **An item**, click the biomes or enemy kinds that apply.
A chip with `*` is one you changed.

Bosses: inside a dungeon or raid the game hides what your target is, so the addon goes by the bosses.

- Until a boss is known, an item is marked if it is strong against **any boss still alive** there, and its
  tooltip names those bosses.
- Once a fight starts the boss is known, and stays known after a wipe.
- To narrow it before the pull, open the **Bosses** tab and click the boss you are about to fight.
- A `?` marks a boss whose kind is not set yet: click it, then click its kind.

The recorder: to learn how a boss can be recognised before the pull, the addon notes what the game reveals
about the first 60 different enemies you target inside dungeons (level, rank, what is hidden) and which fights
it announces. The notes stay in the addon's saved settings on your computer; it then stops by itself.

## Project

| Path | What |
|---|---|
| `addon/BiomeTrinkets/Data.lua` | The lists: biome places, items, sets, creature kinds. **Edit this to extend.** |
| `addon/BiomeTrinkets/Areas.lua` | Area IDs per biome, and the creature-kind items. Generated, never edited by hand. |
| `addon/BiomeTrinkets/BiomeTrinkets.lua` | Logic: place, target, item lookup, marks, tooltips, `/biome`. |
| `addon/BiomeTrinkets/Options.lua` | The window, its Mappings and Settings pages, the minimap button. |
| `addon/BiomeTrinkets/Setups.lua` | Setups, the window's Plan page, the next-boss card, putting trinkets on. |
| `tools/` | Tests, the game-data audit, the generator. |
| `docs/extending.md` | How to add zones, creatures, items and sets after a game update. |
| `docs/learnings.md` | What was learned about the client, the data and the trinket menu. |

## Commands

For changing the addon. Needs Python 3 with `lupa` (`pip install lupa`). Run from the project root, for example
`python tools\test.py`.

| Command | Does |
|---|---|
| `tools\test.py` | Runs the addon under Lua 5.1 against a stand-in client. Must print `ok`. |
| `tools\mutate.py` | Breaks the addon on purpose; every break must be caught by the test. |
| `tools\fetch_db.py <folder> [build]` | Downloads the game's data tables. |
| `tools\gen_areas.py <folder>` | Writes `Areas.lua` (areas, creature-kind items) from the tables. |
| `tools\audit_db.py <folder> [-v]` | Compares the addon with the tables. Must print `no problems`. |

## Releases

Automatic. Every pull request is tested; every merge to `main` with a `fix:` or `feat:` commit becomes a new
release with the zip attached. The version comes from the commit messages
([Conventional Commits](https://www.conventionalcommits.org)), never from a hand edit.
