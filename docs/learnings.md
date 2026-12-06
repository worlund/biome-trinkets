# Learnings

Client 1.60.1 (build 71309), interface 16001. Written 2026-12-05.

## How it works

1. **Place**: zone, subzone and instance names from the client, normalised (`Key`), looked up in the biome lists.
2. **Target**: creature type if readable, else the target's tooltip, else the place's usual kind (`PLACE_KINDS`).
3. **Item**: its biomes, places and kinds from `Data.lua`, else read from its own tooltip text.
4. **Own mappings** (`BiomeTrinketsDB.places` / `.items`) are laid over the lists, saved as differences only.
5. **Mark**: runs after each redraw of the trinket menu addon's lists, and on zone, target and gear changes.

Inside a dungeon the target's kind is hidden, so step 2 falls back in this order:

1. The **boss in effect**: the one targeted where its name is readable, else the fight under way or last
   wiped on, else the one picked in the settings. If it has no kind set, the place's usual kind.
2. With no boss in effect: the place's usual kind, and the kinds of **every boss still alive** there. An
   item's tooltip then names the bosses it is for. Kills are kept for the run (three hours, saved).

## Setups and the card (`Setups.lua`)

- A setup: `{ name, t1, t2, bosses, kinds, biomes }` in `BiomeTrinketsDB.setups.list`. `Fit` scores it for a
  boss: 4 assigned to the boss, 3 kinds and biomes both fit, 2 kinds, 1 biomes. Empty setups are skipped.
- What a setup is for (`Rules`): its `kinds` and `biomes`. With both empty and `manual` not set, those its
  own trinkets have a bonus for, worked out each time, never stored. A chip set by hand copies them in and
  sets `manual`.
- The next boss: the boss in effect (`ns.Boss`), else the first alive after the last kill, in the game's order.
- `PlanFor(boss, biomes, places)` gives the setup's trinkets, or with no setup the owned trinkets with a bonus
  there. The card (`ns.Recommend`) and every row of the window go through it, so they cannot disagree.
- A dungeon not stood in is planned by its name: `ns.InstancePlace` (biomes, place). A boss with no kind of
  its own counts as what most of its dungeon is: `ns.BossKinds`.
- Saving a suggestion (`MakeFor`) makes a setup for the kinds and biomes its trinkets have their bonus for
  there, not for the boss. Only where no rule can say it (a bonus in the place itself, a setup of the same
  trinkets that is for elsewhere) is the boss tied.
- `ns.Wear` uses `C_Item.EquipItemByName(itemID, slot)`: out of combat only; asked in combat, it waits for the end.
- One window (`Options.lua`: `ns.Open(page)`), three pages. `Setups.lua` supplies the Plan page through
  `ns.BuildPlan` (its frame) and `ns.UpdatePlan` (draws it, returns its height); the window's `Update` calls
  it only while that page shows.
- The trinkets on the Plan page are lit by `Focus`: the boss picked; else what the setup in view is for;
  else every boss and biome of the dungeon in view; else where you are.
- The core calls every function in `ns.listeners` after a refresh; the card and the window follow through that.

## What the client allows

| Wanted | Result |
|---|---|
| Biome of where you are | **No API.** Derived from the place name |
| Zone, subzone, instance name | Readable, in and out of combat |
| Area name from an area ID | `C_Map.GetAreaInfo(id)`, in the client's language |
| Target's creature type | **Hidden inside dungeons**, even out of combat. Expected readable outdoors |
| Target's name | Its own restriction (`SecretWhenUnitNameIdentityRestricted`), not the type's. In a dungeon it looks hidden before the pull as well: with a boss targeted in Blackrock Spire, 1.5.0 found no boss by name (a player's screenshot, 2026-12-06). `/biome target` prints it |
| Which boss is being fought | `ENCOUNTER_START` / `ENCOUNTER_END` give the encounter's number; `GetInstanceInfo`'s 8th return is the dungeon's map number. Not yet seen firing in a Forever dungeon |
| What else a dungeon target reveals (level, health, model...) | Unknown. The recorder notes it in `BiomeTrinketsDB.probe`: read that file after a dungeon run, then build on what is really there |
| Target's rank (elite, boss) | Readable inside dungeons |
| Trolls, Plants, Dwarves... | **Not creature types.** A Troll is a Humanoid to the client |
| Item tooltip text | `C_TooltipInfo.GetItemByID(id).lines[i].leftText`. Incomplete until the item is loaded |
| Line in every item tooltip | `TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, fn)` |
| Putting an item on | `C_Item.EquipItemByName(itemID, slot)` (no global of that name: it failed in game on 1.7.0), documented without restrictions; not in combat. Not yet seen in game from this addon, nor how the trinket menu's own rotation reacts to it |
| A pull coming | Events `READY_CHECK`, `START_PLAYER_COUNTDOWN`, `START_TIMER` exist in the client's docs. Not yet seen firing |

- Anything may come back as a **secret value**: no comparing, arithmetic, indexing or string methods on it.
  `type()` still says "string" or "number", so only `issecretvalue()` tells. Use `Plain()`.
- A new addon folder, or a new file in the `.toc`, needs a full client restart. Otherwise `/reload`.
- The client's API docs and UI source: `forever` branch of github.com/Gethe/wow-ui-source.

## Game data

Source: `https://wago.tools`, product `wowf`. CSV per table: `/db2/<Table>/csv?build=<build>`.

| Fact | Where |
|---|---|
| A biome is an AreaGroup | `AreaGroupMember`: 9161 forest, 9162 marsh, 9163 wasteland, 9164 snowy, 9165 mountain, 9202 haunted, 9203 volcanic, 9324 cavern, 9326 city, 9097 desert |
| An item's spells | `ItemXItemEffect` → `ItemEffect.SpellID` |
| A spell's area list | `SpellCastingRequirements.RequiredAreasID`, also on spells it triggers (`SpellEffect.EffectTriggerSpell`) |
| A spell's text | `Spell.Description_lang` |
| Set bonuses | `ItemSetSpell` (`Threshold` = pieces needed), pieces in `ItemSet` |
| Bosses per dungeon and raid | `DungeonEncounter` (`MapID`, `OrderIndex`, the encounter number as `ID`); `Map` names the map |

- Some biome items have no area list on their spells: the biome is only in the text. Check both.
- Items changed by hotfix have no `ItemSparse` row, so no name. Their IDs and spells are there.
- Some areas in the biome lists have no name in `AreaTable` (new raid wings). `Areas.lua` carries their IDs.
- The tables do not say which creatures a "Troll" or "Plant" bonus applies to. Only item text names the kind.
- The tables do not say what kind of creature a boss is (`Creature` holds a few hundred rows, not the bosses).
  `BOSS_KINDS` in `Data.lua` is written from general knowledge and unverified: 212 of 343 bosses set.
- The client also carries items and sets of other game modes. Presence in the tables is not proof of existence.
- Guide sites were incomplete: no Volcanic list, 17 biome items and all sets missing.

## The trinket menu addon

- The marks are drawn on another addon's buttons without editing it: its lists hang off one global frame, each
  button carries the item it shows, and every redraw goes through a few of its methods (`hooksecurefunc`).
- Its bar buttons are protected: their mark frame is made ahead of need, never in combat.
- These are its internals. If an update renames them the marks stop, without errors. Re-read its source then.
- Which addon, which fields and which version: `MarkAll` and `HookMenu` in `BiomeTrinkets.lua`, and
  `docs/local/other-addons.md` where that exists (not committed).

## Seen in game

| Seen (2026-12-05) | Not yet seen |
|---|---|
| Addon loads; `/biome` reads zone and subzone (Western Plaguelands) | Brackets, pulse, size 4, the black backing |
| Instance name read (Scholomance: Haunted, Stronghold or City) | A creature bonus shown as active |
| The mark on the bar and in the hover list, for an active biome bonus (1.3.0) | |
| The border on its black backing; an item for a kind with no type recognised (Dinosaurs); the tooltip saying the game hides the target, in The Shaper's Terrace (2026-12-06) | Whether a target's name is readable in a dungeon |
| Target's kind hidden in Scholomance, rank readable | Whether the target's tooltip is readable in a dungeon |
| Settings window draws; own-mapping chips shown | Target's kind outdoors |
| The plan as its own window (2026-12-06): rows, kinds, suggested trinkets and the save chip for Stratholme, picked from the Southern Barrens | Putting trinkets on; the card inside a dungeon, its reminder |
| The card in the open world, for a setup of the biome stood in (2026-12-06, Swamp of Sorrows): its trinket, the setup's name, Wear | |
| The one window on its Plan page (2026-12-06, The Drowned City): pages' chips, `?` on bosses without a kind, a saved setup on the rows, your trinkets lit and dimmed, the Advanced chips at the side | The Mappings and Settings pages in the one window; a setup that follows its trinkets |
| Tooltip line; unlisted item read from its tooltip (Rune of the Dawn) | Minimap button; area names from IDs; sets |

## Pitfalls

| Trap | Rule |
|---|---|
| Lists from guide sites | Use the game tables and `audit_db.py` |
| A tooltip read once and remembered | An item still loading shows part of its text; a "no" from that hid a real bonus (seen in game). Keep an answer only when `C_Item.IsItemDataCachedByID` is true and no line was hidden; read again on `ITEM_DATA_LOAD_RESULT` |
| Recognising known items from their tooltip at run time | `gen_areas.py` writes them into `Areas.lua` from the tables (`KNOWN_KIND_ITEMS`). The tooltip rule is for items the tables do not have yet |
| A mark in one flat colour | It vanishes on an icon of that colour (pink border, pink icon: seen in game). Every style sits on a black backing |
| A halo made wider and given a dark copy behind it | It veiled the icon (seen in game). The halo stays at the icon's edge, as the action bars draw it; strength is a second layer, not size |
| Judging a mark's look without seeing it | Every style is a guess until drawn. The settings window has a live preview on three icons of different colours: ask for a screenshot of it |
| Static dotted borders | Read as "selected". Dashes that march round the edge read as "look here": the Dashes style |
| "Troll" treated as a creature type | Kinds without a type go in `KIND_WITHIN`: name or place decides |
| Trash in a dungeon expected to be recognised | Its type is hidden and it is no boss. Only its name (if readable: `KIND_WORDS`, `KIND_NAME_PARTS`) or the place (`PLACE_KINDS`, or the player's own mapping) can say what it is |
| Expecting the target to say which boss it is | In a dungeon nothing does before the pull. So every boss still alive counts until a fight names one or the player picks one; a wipe keeps the boss |
| Asking the player to pick the boss first | Nobody did (the first player to try it targeted the boss and waited). The default has to work with no click |
| Making the player stand in a dungeon to set something up for it | Setups are planned beforehand. Anything listed per dungeon has a picker over every dungeon and raid |
| A window of every kind and biome to tick (37 chips) before any boss | The data already says what each boss is: the window leads with that, a row a boss. Rules by hand sit behind Advanced |
| Two windows, one for setups and one for settings | One job, one window: pages. What a boss is gets corrected from its row (`?`, right-click), not by finding it in another window |
| A list of your trinkets that opens on a click and shows only the best two a boss | All of them, always on the page, lit for what is picked: the choice is seen, not looked up |
| A setup with two trinkets in it and nothing it is for, until chips are found behind Advanced (seen in game) | The trinkets say what it is for. Advanced only overrides |
| The card under the character, in the `MEDIUM` layer | Other addons' bars sit there and drew over it: the player asked where it was (seen in game). It is in `HIGH`, starts right of the middle, and Settings can put it back |
| A function called by the name in the docs, without the `Namespace` its docs file gives | `EquipItemByName` is nil; it is `C_Item.EquipItemByName`. The test's stand-in for the client had the global, so the test passed. A stand-in is given only what the client has, where the client has it |
| Assuming bosses are done in order | True in most raids, not in many dungeons. The order is only the card's first guess; the name on it is a button |
| Swapping gear automatically on a guess | A wrong guess would change gear unasked. The card offers; the player clicks Wear |
| One encounter number per boss | The table has several (other game modes' versions of a dungeon). `INSTANCES` lists every number under one boss name |
| A set piece marked when one piece is worn | A set counts only at `need` pieces (`wornPieces`) |
| A kind word anywhere in a tooltip counts | Only in a sentence that says against / fighting / damage to / as much |
| Biome phrases without "areas" ("Strongholds and Cities", "in swamps") | `BIOME_PHRASES` |
| Place names compared raw | Always through `Key`: lower case, no leading "the", no spaces or punctuation |
| Test stub returning a function for every unknown field | Frames return nil for unknown fields; the stub must too |
| Secret stand-in caught by `type()` checks | The stand-in must report "string" / "number", or guards go untested |
| Test firing events the addon never registered | The test's `Fire` only delivers registered events |
| lupa's `%a` matches bytes above 127 | A non-Latin name test cannot tell `%a` rules apart offline |
| Python in a Bash heredoc with apostrophes | Fails. Write the script to a file and run it |
| `/reload` after adding a file to the `.toc` | Not enough. Restart the client |
