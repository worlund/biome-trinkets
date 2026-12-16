# Biome Trinkets

A WoW Forever addon (client 1.60.1, interface 16001) for trinkets with a biome, place or creature bonus.

- **Raid card**: in Onyxia's Lair, Hyjal Summit and The Barrow Deeps, a small card at the top left names the bosses
  likely next. For each it shows what it is (creature type), the biomes where it is fought, and your trinkets that
  fit it.
- **Marks**: items whose bonus is active get a green edge in the trinket menu addon it supports (bar, lists, pinned
  lists) and a line in their tooltips. That means a biome or place bonus where you are, and in a raid a creature bonus
  against the next boss. The trinket menu addon is optional and not modified (`OptionalDeps` in the `.toc`).

## Install

1. Download `BiomeTrinkets-<version>.zip` from the [latest release](https://github.com/worlund/biome-trinkets/releases/latest).
2. Extract it into `World of Warcraft\_forever_\Interface\AddOns`, so that you get
   `AddOns\BiomeTrinkets\BiomeTrinkets.toc`.
3. Restart the game fully and tick **Biome Trinkets** in the AddOns list.

## Use

| Do | How |
|---|---|
| Open the window | `/biome`, or its entry in the addon list's menu |
| Choose trinkets for a boss | Window, the boss's row: click one of your trinkets (two at most). Click a chosen one to take it out |
| Set the card in combat | Window: **Stays**, **Fades**, **Hides** or **Card off** |
| Move the card | Window: **Move the card**, drag it, **Lock the card**. **Put it back** returns it to its first place |
| See the card outside a raid | Window: **Preview the card** (the raid in view). Click a boss's name to see its fight, in combat as set; again to end it. Closing the window ends the preview |
| See what the addon sees | `/biome where`: place, biomes, next bosses, the subzone of each boss pulled |

On the card, a boss's trinkets are those you chose for it, else your trinkets that fit it (creature first, then place,
then biome). A green line under an icon: you wear it. `+?` after the biomes: that fight's subzone is not known yet. The
addon adds it once the boss is pulled.

## Which boss is next

| Order | Bosses |
|---|---|
| Left out | Dead on your raid lock (the game's), or killed since you came in |
| 1 | The fight under way |
| 2 | The boss last lost to, until it dies |
| 3 | Bosses of the subzone you stand in |
| 4 | The first open boss of each wing |
| 5 | Other open bosses |
| 6 | Bosses waiting for another (a wing behind Bandalar, Hyjal's last three, the Barrow Deeps' door): each wing's first, then the rest |

The card shows three, or only the boss being fought. Routes, sources and what is not known yet: [docs/raids.md](docs/raids.md).

## Project

| Path | What |
|---|---|
| `addon/BiomeTrinkets/Data.lua` | The lists: biome places, items, sets, creature kinds, raids. **Edit this to extend.** |
| `addon/BiomeTrinkets/Areas.lua` | Area IDs per biome, the areas they lie in, creature-kind items. Generated, never edited by hand. |
| `addon/BiomeTrinkets/BiomeTrinkets.lua` | Logic: place, items, raid state, next bosses, marks, tooltips, `/biome`. |
| `addon/BiomeTrinkets/Hud.lua` | The raid card. |
| `addon/BiomeTrinkets/Options.lua` | The window. |
| `tools/` | Tests, the game-data audit, the generator, the boss-kind check. |
| `docs/raids.md` | Each raid: bosses, kinds, subzones, routes, sources. |
| `docs/extending.md` | How to add zones, items, sets and raids after a game update. |
| `docs/learnings.md` | What was learned about the client, the data and the trinket menu. |

## Commands

For changing the addon. Needs Python 3 with `lupa` (`pip install lupa`). Run from the project root, for example
`python tools\test.py`.

| Command | Does |
|---|---|
| `tools\test.py` | Runs the addon under Lua 5.1 against a stand-in client. Must print `ok`. |
| `tools\mutate.py` | Breaks the addon on purpose; every break must be caught by the test. |
| `tools\fetch_db.py <folder> [build]` | Downloads the game's data tables. |
| `tools\gen_areas.py <folder>` | Writes `Areas.lua` from the tables. |
| `tools\audit_db.py <folder> [-v]` | Compares the addon with the tables, raids included. Must print `no problems`. |
| `tools\boss_kinds.py --wowhead` | Compares each raid boss's kinds with Wowhead's WoW Forever data. |
| `tools\boss_kinds.py <creaturecache.wdb>` | The same against the game's own creature cache (`Cache\WDB\enUS`), after a raid. |

## Releases

Automatic. Every pull request is tested; every merge to `main` with a `fix:` or `feat:` commit becomes a new
release with the zip attached. The version comes from the commit messages
([Conventional Commits](https://www.conventionalcommits.org)), never from a hand edit.
