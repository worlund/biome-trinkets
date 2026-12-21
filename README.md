# Biome Trinkets

A WoW Forever addon (client 1.60.1, interface 16001) for trinkets with a biome, place or creature bonus.

- **Raid card**: in Onyxia's Lair, Hyjal Summit and The Barrow Deeps, a small card names the bosses you can pull now,
  each with the icons of its **plan**: the gear to wear and the consumables to use. In a wing: that wing's boss alone,
  with what it is (creature type) and the biomes you have something for. Every boss dead: no card.
- **Window** (`/biome`): per raid, each boss's plan and the lists to change it from: your gear that fits (any slot,
  bank included), the boss-specific consumables, and what fits that you do not have. **Whole raid**: what the plans
  need you to bring, and what would help the most bosses.
- **Marks**: items whose bonus is active get a green edge in the trinket menu addon it supports (bar, lists, pinned
  lists) and a line in their tooltips. That means a biome or place bonus where you are, and in a raid a creature bonus
  against the next boss. The trinket menu addon is optional and not modified (`OptionalDeps` in the `.toc`).

## Install

| How | Steps |
|---|---|
| CurseForge app (updates itself; not every release goes there) | World of Warcraft, **Forever**: search "Biome Trinkets", **Install** |
| By hand | Download `BiomeTrinkets-<version>.zip` from the [latest release](https://github.com/worlund/biome-trinkets/releases/latest). Extract it into `World of Warcraft\_forever_\Interface\AddOns`, so that you get `AddOns\BiomeTrinkets\BiomeTrinkets.toc` |

Then restart the game fully and tick **Biome Trinkets** in the AddOns list.

## Use

| Do | How |
|---|---|
| Open the window | `/biome`, the minimap button, or its entry in the addon list's menu |
| Use the minimap button | Click: the window. Right-click: `/biome where`. Drag: around the minimap. Tooltip: where you are, its biomes, the bosses next |
| Hide or show the minimap button | Window, top: **Minimap button**, or `/biome minimap` |
| Set your role | Window, top right: **Role** (click to change; a `?` means not set yet). Plans and lists keep to it |
| See a boss's plan | Window: the boss in the list. The plan is chosen for you (**Auto**: your two best trinkets for it, the consumables you carry) |
| Choose a boss's trinkets | Click one of the plan's two trinket slots: every trinket you have, those with a bonus for the boss first. Right-click a slot to empty it |
| Change a plan | Tick or untick gear and consumables in the lists. **Reset to auto** goes back. Right-click a plan icon: out of the plan |
| Put gear on | Click an icon with an amber edge on the card, out of combat. Its tooltip names the trinket it takes the place of |
| Use a consumable | Click its icon with an amber edge on the card, in a raid, out of combat. An oil or stone goes on your weapon (the second weapon once the first has it) |
| Prepare for the raid | Window: **Whole raid**. **Before you go** says what to fetch, get or stock up on |
| See everything | Untick **Only what I would use** (your class, role and level) |
| Set the card | Window, bottom: **Show it**; **In combat**: **Stays**, **Fades** or **Hides**; **Move**, **Reset position** |
| See the card outside a raid | Window: **Preview**, then click through the bosses: the card as it looks when each is next, also one already dead. **Outside its wing**: before you walk there. **Show as in combat**: its fight. **Whole raid**: the raid's start. Closing the window ends it |
| See what the addon sees | `/biome where`: place, biomes, next bosses, the subzone of each boss pulled |
| Link an item | Shift-click its line |

| On the card | In the window | Means |
|---|---|---|
| Plain icon | Tick | On you: worn, or the buff or weapon enchant is on |
| Amber edge | Question mark | In your bags: put it on, or use it before the pull |
| Grey icon | Cross | Not with you: in the bank, or not owned |
| | Minus, grey | Worn, and the plan takes it off |

Tags and kinds are lit when something of yours (for your role) has a bonus for them. A bonus's size ("+42 AP",
"x3 dmg proc") is read from the item's English tooltip; on another client language it is not shown. `?` among a
boss's biomes: that fight's subzone is not known yet; the addon adds it once the boss is pulled.

## Which boss is next

| Where you are | The card lists |
|---|---|
| In a fight | That boss alone |
| In a wing with a boss you can pull | That wing's only |
| Elsewhere (the entrance, a wing already cleared) | Every boss you can pull |

| Rule | |
|---|---|
| Left out | Dead on your raid lock (the game's), or killed since you came in |
| Left out | Waiting for another boss (a wing behind Bandalar, Hyjal's last three, the Barrow Deeps' door, Umbrinoth) |
| First | The boss last lost to, until it dies |

A wing is known by its subzone, or by the room you stand in (`rooms` in `RAIDS`, or where a boss was pulled). Routes, sources and what is not known yet: [docs/raids.md](docs/raids.md).

## Project

| Path | What |
|---|---|
| `addon/BiomeTrinkets/Data.lua` | The lists: biome places, items, sets, creature kinds, raids. **Edit this to extend.** |
| `addon/BiomeTrinkets/Areas.lua` | Area IDs per biome, the areas they lie in, creature-kind items, consumables. Generated, never edited by hand. |
| `addon/BiomeTrinkets/BiomeTrinkets.lua` | Logic: place, items, raid state, next bosses, marks, tooltips, `/biome`. |
| `addon/BiomeTrinkets/Hud.lua` | The raid card. |
| `addon/BiomeTrinkets/Options.lua` | The window, the minimap button. |
| `tools/` | Tests, the game-data audit, the generator, the boss-kind check, the release zip and its CurseForge upload. |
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
| `tools\sent_items.py <game folder> <folder>` | Reads which items the server sent to your client or refused, into the tables' folder. |
| `tools\gen_areas.py <folder>` | Writes `Areas.lua` from the tables. |
| `tools\audit_db.py <folder> [-v]` | Compares the addon with the tables, raids included. Must print `no problems`. |
| `tools\boss_kinds.py --wowhead` | Compares each raid boss's kinds with Wowhead's WoW Forever data. |
| `tools\boss_kinds.py <creaturecache.wdb>` | The same against the game's own creature cache (`Cache\WDB\enUS`), after a raid. |

## Releases

Automatic. Every pull request is tested; every merge to `main` with a `fix:` or `feat:` commit becomes a new
release with the zip attached. The version comes from the commit messages
([Conventional Commits](https://www.conventionalcommits.org)), never from a hand edit.
