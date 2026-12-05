# Extending the addon

All lists are in `addon/BiomeTrinkets/Data.lua`. `Areas.lua` is generated.

## After a game update

1. Find the build: open `https://wago.tools/api/builds`, key `wowf`, newest `version`.
2. `tools\fetch_db.py <folder> <build>`
3. `tools\gen_areas.py <folder>`
4. `tools\audit_db.py <folder>` and fix each line it prints (table below).
5. `tools\test.py`, `tools\mutate.py`
6. Copy `addon\BiomeTrinkets` into the game's `Interface\AddOns` and test in game with `/biome`.
7. Commit on a branch as `feat: ...` (new data) or `fix: ...` (a correction), open a pull request, merge.
   The release action sets the version, tags it and attaches the zip. Do not edit `## Version` by hand.

## What the audit prints, and the fix

| Audit line | Fix in `Data.lua` |
|---|---|
| `MISSING in the addon: <area>` | Add the name to `BIOME_PLACES[<biome>]` |
| `IN THE ADDON ONLY: <area>` | Remove it from `BIOME_PLACES`, or add its other name to `PLACE_ALIASES` |
| `PROBLEM <item>` under biome items | Add `[itemID] = { "<biome>" }` to `BIOME_ITEMS` |
| `NOT LISTED <item>` under named places | Add to `PLACE_ITEMS`, then run `gen_areas.py` again |
| `NOT LISTED set` | Add to `SETS`: `name`, `need` (pieces), `pieces`, and `biomes`, `places` or `kinds` |
| A capitalised word that is a creature | New creature kind, below |

## Adding by hand

| New thing | Steps |
|---|---|
| **Zone or dungeon in a biome** | Name into `BIOME_PLACES[<biome>]`. If the client calls it something else, `PLACE_ALIASES` |
| **Biome item** | `BIOME_ITEMS[itemID] = { "<biome>", ... }` |
| **Place item** | `PLACE_ITEMS[itemID] = { "<zone>", ... }` |
| **Creature item** | Usually nothing: `gen_areas.py` lists it from the tables, and an item newer than the tables is read from its tooltip. To overrule both, `KIND_ITEMS[itemID] = { "<kind>" }` |
| **Dungeon's enemy kind** | `PLACE_KINDS["<dungeon>"] = { "<kind>" }`. Only where the dungeon is plainly one kind |
| **New dungeon, raid or boss** | Nothing by hand: `gen_areas.py` lists them from the tables (`INSTANCES` in `Areas.lua`) |
| **A boss's kind** | `BOSS_KINDS["<boss name as the table writes it>"] = { "<kind>", ... }`. Not in the tables: from knowledge or from players' corrections |
| **Creature kind the game has a type for** | `KIND_NAMES`, `KIND_WORDS`, and its type number in `KIND_IDS` |
| **Creature kind with no type** (Trolls) | `KIND_NAMES`, `KIND_WORDS`, and `KIND_WITHIN` = its creature type, or `"any"`. If enemies of the kind do not carry its word in their name, the parts that do: `KIND_NAME_PARTS` ("saur" for Dinosaurs) |
| **New wording in tooltips** | Biome: `BIOME_WORDS` (with "areas") or `BIOME_PHRASES` (without). Creature: `VERSUS_WORDS` / `VERSUS_PHRASES` in `BiomeTrinkets.lua` |
| **Whole new biome** | Its AreaGroup into `BIOME_GROUPS` in `tools/gamedata.py`; then `BIOME_NAMES`, `BIOME_PLACES`, `BIOME_WORDS`; and `BIOME_ORDER` in `Options.lua` |

Finding a new biome's AreaGroup: take an item whose text names it, look up its spells in
`SpellCastingRequirements.csv`, and read `RequiredAreasID`. `AreaGroupMember.csv` lists that group's areas.

## Without the tables

- A wrong or missing place or item can be fixed in game: `/biome config`, own mappings. Nothing to release.
- `/biome` in the place prints the names the client uses. Use exactly those in `Data.lua`.
- `/biome target` on an enemy shows whether its kind is readable there.

## Rules for the lists

- Item IDs, not names. Names in comments only; `(s)` marks a spell's name where the item's is unknown.
- Place names in English, as the tables write them. `Areas.lua` covers other languages by ID.
- Skip items and sets of other game modes that the client also carries: item IDs 2xxxxx, set IDs 16xx to 19xx.
- `PLACE_KINDS` and `BOSS_KINDS` are judgement, not game data. Leave out what is not known: an unset boss shows
  a `?` in the settings, which is better than a wrong kind.
