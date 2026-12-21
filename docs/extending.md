# Extending the addon

All lists are in `addon/BiomeTrinkets/Data.lua`. `Areas.lua` is generated.

## After a game update

1. Find the build: open `https://wago.tools/api/builds`, key `wowf`, newest `version`.
2. `tools\fetch_db.py <folder> <build>`
3. Copy the last folder's `ItemSent.csv` into the new one, start the game once, then
   `tools\sent_items.py <the game's _forever_ folder> <folder>`
4. `tools\gen_areas.py <folder>`
5. `tools\audit_db.py <folder>` and fix each line it prints (table below).
6. `tools\boss_kinds.py --wowhead` if `RAIDS` changed.
7. `tools\test.py`, `tools\mutate.py`
8. Copy `addon\BiomeTrinkets` into the game's `Interface\AddOns` and test in game with `/biome where`.
9. Commit on a branch as `feat: ...` (new data) or `fix: ...` (a correction), open a pull request, merge.
   The release action sets the version, tags it and attaches the zip. Do not edit `## Version` by hand.

## What the audit prints, and the fix

| Audit line | Fix in `Data.lua` |
|---|---|
| `MISSING in the addon: <area>` | Add the name to `BIOME_PLACES[<biome>]` |
| `IN THE ADDON ONLY: <area>` | Remove it from `BIOME_PLACES`, or add its other name to `PLACE_ALIASES` |
| `PROBLEM <item>` under biome items | Add `[itemID] = { "<biome>" }` to `BIOME_ITEMS` |
| `NOT LISTED <item>` under named places | Add to `PLACE_ITEMS`, then run `gen_areas.py` again |
| `NOT LISTED set` | Add to `SETS`: `name`, `need` (pieces), `pieces`, and `biomes`, `places` or `kinds` |
| `PROBLEM <item>` under items not in this version | Remove it from its list in `Data.lua`; a set with such a piece too |
| `MISSING in <raid>: <encounter>` | Add the boss to that raid in `RAIDS` (below) |
| `PROBLEM <raid>: ...` | An encounter ID, name, area or `after` that the tables do not back |
| A capitalised word that is a creature | New creature kind, below |

## A new raid, or a new boss

1. Map number and encounters: `DungeonEncounter` rows with that `MapID` (`Map` names it).
2. Creatures: the raid achievement's `CriteriaTree` rows name each boss; their `Criteria` with `Type` 0 give the
   creature ID (`Asset`). A boss of several creatures: Wowhead's IDs next to the one found.
3. Kinds: `boss_kinds.py --wowhead` after writing `npcs`; it prints what the game says. Write that in `kinds`.
4. Subzones: `AreaTable` rows with `ContinentID` = the map. `area` only where a source places the boss there;
   otherwise leave it out and read `/biome where` after the pulls. A pull noted in a room that is no `AreaTable` row:
   its `WMOAreaTable` row names the subzone (`AreaTableID`); add the room to the raid's `rooms`.
5. `after` and the order of the list: from guides and Wowhead's coordinates (`docs/raids.md`, Sources).
6. A row in `docs/raids.md`.

## Adding by hand

| New thing | Steps |
|---|---|
| **Zone or dungeon in a biome** | Name into `BIOME_PLACES[<biome>]`. If the client calls it something else, `PLACE_ALIASES` |
| **Biome item** | `BIOME_ITEMS[itemID] = { "<biome>", ... }` |
| **Place item** | `PLACE_ITEMS[itemID] = { "<zone>", ... }` |
| **Creature item** | Usually nothing: `gen_areas.py` lists it from its text or its stats (tables and `ItemSent.csv`), and an item newer than the tables is read from its tooltip. To overrule both, `KIND_ITEMS[itemID] = { "<kind>" }` |
| **Creature consumable** | Nothing: `gen_areas.py` writes `KIND_CONSUMABLES` (consumables, class 0 or 15, whose text names a kind), `CONSUMABLE_EFFECTS` (its buff's spell or weapon enchant, and what it raises: `ap`, `spell`, `melee`, `hit` or `any`) and `ITEM_CLASSES` (bonus items one class may use) |
| **Place consumable** | Nothing: `gen_areas.py` writes `PLACE_CONSUMABLES` ("While in ..., you also gain", a raid among the places) |
| **Content that opens** (Scourge Invasion, Naxxramas, Molten Core) | Its items out of `LEFT_OUT` in `tools/gamedata.py`, `gen_areas.py` again; the four Undead Slaying sets back into `SETS` once the server sends their pieces |
| **An item only one class's quest gives** | `QUEST_CLASSES` in `tools/gamedata.py` |
| **New wording of a bonus** | `STATS` in `BiomeTrinkets.lua` (stat word, short name, roles); words for no role in `NO_ROLE` |
| **Creature kind** | `KIND_NAMES`, `KIND_WORDS`; for a creature type also `KIND_ONE` |
| **New wording in tooltips** | Biome: `BIOME_WORDS` (with "areas") or `BIOME_PHRASES` (without). Creature: `VERSUS_WORDS` / `VERSUS_PHRASES` in `BiomeTrinkets.lua` |
| **Whole new biome** | Its AreaGroup into `BIOME_GROUPS` in `tools/gamedata.py`; then `BIOME_NAMES`, `BIOME_SHORT`, `BIOME_PLACES`, `BIOME_WORDS` |

Finding a new biome's AreaGroup: take an item whose text names it, look up its spells in
`SpellCastingRequirements.csv`, and read `RequiredAreasID`. `AreaGroupMember.csv` lists that group's areas.

## Rules for the lists

- Item IDs, not names. Names in comments only.
- Place names in English, as the tables write them. `Areas.lua` covers other languages by ID.
- Skip items and sets of other game modes that the client also carries: item IDs 2xxxxx (unless the server sent the
  item), set IDs 16xx to 19xx.
- Skip what players cannot have: refused by the server, or in `LEFT_OUT` with its reason.
- A boss's kinds are its creatures' types, read from the game's data, never from a guide.
