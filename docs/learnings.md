# Learnings

Client 1.60.1, interface 16001. Tables of build 71542. Rewritten 2026-12-16 for the raid card; the plans added
2026-12-17.

## How it works

1. **Place**: instance, zone, subzone and minimap names from the client, normalised (`Key`), looked up in the biome
   lists. Zone names count only a zone's biomes; subzone names also an inner area's (`innerBiomes`).
2. **Item**: its biomes, places and kinds from `Data.lua` and `Areas.lua`, else read from its own tooltip text.
   Set pieces count at `need` worn.
3. **Raid** (`ns.RAIDS`, by `GetInstanceInfo`'s 8th return): dead from the raid lock and from `ENCOUNTER_END`; the
   fight from `ENCOUNTER_START`; the bosses to pull from `ns.Upcoming` (README, "Which boss is next"). The window's
   preview gives it a checkpoint (`ns.Checkpoint`) in place of the lock and of where you are.
4. **A boss's biomes**: its subzone's and those of every area it lies in (`AREA_PARENTS`), else the subzone noted
   at its last pull (`BiomeTrinketsDB.seen`), else the raid's own area's.
5. **Mark**: an item is marked when its biome or place bonus is active here, or its kind fits the first upcoming
   boss. Runs after each redraw of the trinket menu's lists and after every refresh.
6. The core calls each function in `ns.listeners` after a refresh: the card (`Hud.lua`) and the window
   (`Options.lua`) follow through that.
7. **Your gear**: worn, in the bags and (as `GetItemCount(id, true)` counts it) in the bank; any slot with a bonus.
8. **A bonus's worth**: read from the item's tooltip line that names why it counts here (`ns.BonusInfo`): its size,
   the stat, on use or by chance, the roles it is for, and whether it names only some of a kind ("Earth Elementals").
   English only. A text hidden or still loading is not read (and not remembered as unread).
9. **Plan** (`ns.Plan`), per character and boss: the gear and consumables you chose, or chosen for you: the two
   trinkets your role cares for most (`PRIORITY`), not far below those you wear, and the consumables for your role you
   carry (one coating per weapon). Enchant scrolls are never in a plan.
10. **Minimap button**, made at `PLAYER_LOGIN` (every addon's libraries loaded): LibDBIcon's when LibDataBroker and
    LibDBIcon are there, else our own named `LibDBIcon10_BiomeTrinkets`. Place and hiding in `BiomeTrinketsDB.minimap`
    (LibDBIcon's field names). Shown or hidden only when that setting changes, so a minimap addon's choice stands.

Removed with the raid card: reading the target's kind, place kinds, per-dungeon boss kinds, the recorder, setups, own mappings,
mark styles. Inside dungeons and raids the target says nothing (below), so all of it guessed. The minimap button came back
2026-12-17.

## What the client allows

| Wanted | Result |
|---|---|
| Biome of where you are | **No API.** Derived from the place names |
| Zone, subzone, instance name | Readable, in and out of combat |
| Area name from an area ID | `C_Map.GetAreaInfo(id)`, in the client's language |
| Target's name, creature type, tooltip lines in a dungeon | **Hidden**, in and out of combat (recorder, Razorfen Kraul, 2026-12-06 to 2026-12-14) |
| Target's level and rank in a dungeon | Readable |
| Which fight starts and ends | `ENCOUNTER_START` / `ENCOUNTER_END`: encounter ID, name and `success` readable in dungeons (recorder, Razorfen Kraul and Ragefire Chasm, 2026-12-06 and 2026-12-14) and in all three raids (pulls noted, 2026-12-21) |
| Which wing you are in | The subzone's name. Inside a building the client gives the room's (The Sunken Monolith), which is in `WMOAreaTable`, not in `AreaTable`. At Old Gloomlurker and Bandalar there is none |
| Which bosses are dead on the lockout | `C_RaidLocks.IsEncounterComplete(mapID, encounterID, difficultyID)`, seen in game (The Barrow Deeps, 2026-12-21). `RequestRaidInfo()` refreshes it |
| Trolls, Plants, Dwarves... | **Not creature types.** A Troll is a Humanoid to the client |
| Item tooltip text | `C_TooltipInfo.GetItemByID(id).lines[i].leftText`. Incomplete until the item is loaded |
| Combat starting | `PLAYER_REGEN_DISABLED` fires before `InCombatLockdown()` is true: take combat from the event |
| A consumable on you | Buff: `C_UnitAuras.GetPlayerAuraBySpellID(spell)`. Oil or stone: `GetWeaponEnchantInfo()` 4th and 8th returns (enchant IDs). Enchant scroll: the item link's enchant field (slots 16, 17). IDs from `SpellEffect` (`CONSUMABLE_EFFECTS`) |
| Items in the bank | `GetItemCount(id, true)` minus `GetItemCount(id)`, once the bank was opened |
| Putting gear on | `C_Item.EquipItemByName(id, slot)`, out of combat only |
| Using an item | Only a secure button (`SecureActionButtonTemplate`, `type` "macro", `macrotext` "/use item:ID" and for a coating "/use 16"). Made, placed and set out of combat only; on `PLAYER_REGEN_DISABLED` (before the lockdown) unanchored and hidden, so the card is never tied to a protected frame in a fight |
| Line in every item tooltip | `TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, fn)` |

- Anything may come back as a **secret value**: no comparing, arithmetic, indexing or string methods on it.
  `type()` still says "string" or "number", so only `issecretvalue()` tells. Use `Plain()`.
- A new addon folder, or a new file in the `.toc`, needs a full client restart. Otherwise `/reload`.
- The client's API docs and UI source: `forever` branch of github.com/Gethe/wow-ui-source.

## Game data

Source: `https://wago.tools`, product `wowf`. CSV per table: `/db2/<Table>/csv?build=<build>`. Builds:
`https://wago.tools/api/builds`, key `wowf`.

| Fact | Where |
|---|---|
| A biome is an AreaGroup | `AreaGroupMember`: 9161 forest, 9162 marsh, 9163 wasteland, 9164 snowy, 9165 mountain, 9202 haunted, 9203 volcanic, 9324 cavern, 9326 city, 9097 desert |
| An area inside another | `AreaTable.ParentAreaID`. A group holding a zone covers its subzones: Hyjal Summit (16597) makes every Hyjal wing Forest and Mountain |
| An item's spells | `ItemXItemEffect` → `ItemEffect.SpellID` |
| A spell's area list | `SpellCastingRequirements.RequiredAreasID`, also on spells it triggers (`SpellEffect.EffectTriggerSpell`) |
| Set bonuses | `ItemSetSpell` (`Threshold` = pieces needed), pieces in `ItemSet` |
| Bosses per raid | `DungeonEncounter` (`MapID`, the encounter number as `ID`); `Map` names the map |
| A boss's creatures | `Criteria` type 0 (kill creature, `Asset` = creature ID) under the raid achievements' `CriteriaTree` |
| A creature's type | **Not in the tables** (`Creature` has a few hundred rows, no raid boss). Wowhead's WoW Forever tooltips have it: `https://nether.wowhead.com/forever/tooltip/npc/<id>` (JSON; `www.wowhead.com` refuses plain downloads). The client caches it: `Cache\WDB\<locale>\creaturecache.wdb` |
| Which subzone a boss is in | **Not in the tables** (`UiMapAssignment` has no raid rows). Wowhead's tooltip JSON carries map coordinates. The addon notes it at the pull |
| The rooms of a subzone | `WMOAreaTable`: `AreaName_lang`, `AreaTableID` (the area it lies in), `WMOID` (the building) |
| Encounter journal | `JournalEncounter`, `JournalInstance`: not in `wowf` |

- The creature cache: header 24 bytes (`BOMW`, build, locale, record size, record version 4). Records: creature ID,
  size, data. Data: 15 bytes of bit lengths (29 bits of title lengths, then 4 × name and alt name, 11 bits each),
  the names, then the type byte 12 bytes on. Written when the game closes. `boss_kinds.py` reads it.
- Some biome items have no area list on their spells: the biome is only in the text. Check both.
- Items changed by hotfix have no `ItemSparse` row, so no name, stats or classes. Their IDs and spells are there. The
  client has the rest: `Cache\ADB\<locale>\DBCache.bin`, read by `sent_items.py`. Header 44 bytes; a record is `XFTH`,
  region, push, unique ID, table hash, record ID, size, status, then the row. ItemSparse is `0x919BE54E`.
- Status 1: sent. Status 3: refused, the item is not in the game for players. On 2026-12-21, 7,977 items sent, 1,034 refused.
- A bonus against a kind can be a stat, with no spell: `StatModifier_bonusStat` 125 to 132 attack power, 133 to 140 spell
  damage, against Humanoid, Elemental, Demon, Undead, Dragonkin, Giant, Beast, Mechanical (order of `GlobalStrings`,
  `ITEM_MOD_*_VS_*`). 163 items were missing until these were read.
- Wowhead's item list is not proof either way: it lacks 278915, which the server sends. It refuses many requests in a row (403).
- Open raids: Onyxia's Lair, Hyjal Summit, The Barrow Deeps (guide sites, 2026-12-11). The Scourge Invasion: no source says
  it has come; its items are left out.
- The enchant scrolls (273472, 273506, 273507, 273533): nothing in the tables makes the item. The enchants themselves have
  formulas that drop. Not settled whether a player can hold one.
- The client also carries items and sets of other game modes. Presence in the tables is not proof of existence.
- Guide sites were incomplete: no Volcanic list, 17 biome items and all sets missing. One gave Time-Lost Battalion
  four types; the game has two (Giant, Humanoid).

## The trinket menu addon

- The marks are drawn on another addon's buttons without editing it: its lists hang off one global frame, each
  button carries the item it shows, and every redraw goes through a few of its methods (`hooksecurefunc`).
- Its bar buttons are protected: their mark frame is made ahead of need, never in combat.
- These are its internals. If an update renames them the marks stop, without errors. Re-read its source then.
- Which addon, which fields and which version: `MarkAll` and `HookMenu` in `BiomeTrinkets.lua`, and
  `docs/local/other-addons.md` where that exists (not committed).

## Seen in game

| Seen | Not yet seen |
|---|---|
| Addon loads; zone and subzone read (Western Plaguelands, 2026-12-05) | The raid card of 2026-12-21 in a raid: following you from wing to wing |
| Instance name read (Scholomance: Haunted, Stronghold or City) | |
| The raid card of 2026-12-21, previewed with Hyjal Summit cleared: Bandalar alone, kind, biome, the amber edge, a worn trinket without one; outside The Undergrove a line for each wing | |
| The raid card in a raid (2.2.0); `C_RaidLocks.IsEncounterComplete`; `ENCOUNTER_START` in raids (2026-12-21) | |
| The mark on the bar and in the hover list, for an active biome bonus (1.3.0) | |
| The border on its black backing (2026-12-06) | A creature bonus marked against a boss |
| Tooltip line; unlisted item read from its tooltip (Rune of the Dawn) | Area names from IDs; sets |
| Encounter events with readable IDs; the target hidden (dungeons, 2026-12-06 to 2026-12-14) | |
| The card's preview for Hyjal Summit: title, three bosses, kinds, biomes, "no trinket fits" (outside a raid, 2026-12-16) | |
| The window: chips, thirteen rows, kinds, biomes, empty Wear slots, footer (2026-12-16). Five biomes were cut off and two headings printed over each other: fixed | |
| The tooltip line "Bonus against Demons" on Royal Seal of Eldre'Thalas (2.1, 2026-12-17) | The window and card of 2026-12-17 (plans, roles, whole raid, trinket picker): only offline renders so far |
| | Equipping from a click; the 30 s lock on a trinket's use after it is put on |
| The minimap button through LibDBIcon (other addons bring it), gathered by a minimap button collector; its tooltip: place, biomes, what a click does (2026-12-17) | Our own minimap button (no LibDBIcon): its look, its drag. Hiding it from the window or `/biome minimap` |
| | Using a consumable from the card (its secure button); an oil or stone landing on the weapon |
| | Aura and enchant IDs of the consumables against what the client returns; the last state kept in combat |
| | Whether tooltip lines are readable in a raid and in combat; `GetItemCooldown`'s third return |

## CurseForge

Same calls as the BigWigs packager's `release.sh` (v2.7.0).

| Fact | Value |
|---|---|
| Upload API | `https://wow.curseforge.com/api`, header `X-Api-Token`. `GET /api/game/versions`; `POST /api/projects/<id>/upload-file` (multipart: `metadata` JSON, `file`) |
| WoW Forever | Game version type 88568, version `1.60.1` (Interface 16001) |
| A missing or wrong token | 401 or 403 from `/api/game/versions` (seen 2026-12-17): `--check` proves the token |

## Pitfalls

| Trap | Rule |
|---|---|
| An item in the tables taken as in the game | Refused items stood in the lists, and the client asked the server for them again and again. `audit_db.py` names them |
| The first of two stat lines read | Gharalis' Nightmare: attack power, then spell damage. `BonusInfo` takes the line for your role |
| Lists from guide sites | Use the game tables and `audit_db.py`. Boss kinds: `boss_kinds.py` |
| A creature type from a guide | One guide was wrong for a boss of several creatures. Read the creatures' types (Wowhead's Forever data, the cache) |
| The table's `OrderIndex` taken as the order of a raid | It is the achievement's list. Hyjal's east wing is met in another order |
| A zone and an area inside it with one name (The Barrow Deeps) | A zone's name brings only the zone's biomes; the minimap shows the zone's name where there is no subzone |
| Expecting the target to say which boss it is | Nothing does before the pull. The encounter events name the fight; the raid lock names the dead |
| A tooltip read once and remembered | An item still loading shows part of its text. Keep an answer only when `C_Item.IsItemDataCachedByID` is true and no line was hidden; read again on `ITEM_DATA_LOAD_RESULT` |
| A mark in one flat colour | It vanishes on an icon of that colour (seen in game). The edge sits on a black backing |
| Gear swapped on a guess | The card suggests; the player chooses |
| A frame in the `MEDIUM` layer | Other addons' bars drew over it (seen in game). The card is in `HIGH`; the window can put it back |
| A function called by the name in the docs, without its `Namespace` | `EquipItemByName` is nil; it is `C_Item.EquipItemByName`. The stand-in client gets only what the client has, where it has it |
| A saved table that is there but partial | Check each field (`hud.locked` missing left the card unlocked: caught by the test) |
| Bosses waiting for another on the card | Two of one wing showed before the others' first (seen in game), and a look-ahead past what can be pulled is not wanted. Only open bosses are listed, plus the fight and the last wipe |
| Two texts anchored on one line | They print over each other (seen in game). One text that changes |
| Test stub returning a function for every unknown field | Frames return nil for unknown fields; the stub must too |
| Secret stand-in caught by `type()` checks | The stand-in must report "string" / "number", or guards go untested |
| Test firing events the addon never registered | The test's `Fire` only delivers registered events |
| Python in a Bash heredoc with apostrophes | Fails. Write the script to a file and run it |
| `/reload` after adding a file to the `.toc` | Not enough. Restart the client |
| A number read from a tooltip line with two stats | Holy Mightstone: 300 AP and 400 spell damage. Take the number tied to the stat (`Anchored`), the one your role cares for first |
| "This chance is doubled" read as the doubled amount | Uther's Strength showed "+432 dmg". A chance made bigger is "x2 chance" |
| A bonus not understood counted for every role | A resistance seal went into a warrior's plan. Three answers: yes, no, not understood (`ForRole`) |
| A tooltip read in a fight remembered | Its lines were secret: the item stayed "not understood" all session. Read only a whole, visible text |
| Plans for the account | An alt saw the main's plan. Plans are per character (`ns.Mine`) |
| A sort comparing values of different stats | `table.sort` needs one order: compare by fixed keys (`Worth`), never "only when the stats match" |
