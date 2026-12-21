# Raids

`RAIDS` in `addon/BiomeTrinkets/Data.lua`. Checked 2026-12-21 against build 1.60.1.71427.

## Sources

| Field | Source | Check |
|---|---|---|
| Encounter ID, name, map | `DungeonEncounter` | `audit_db.py` |
| Creatures (`npcs`) | `CriteriaTree` → `Criteria` of the raid achievements: type 0 is "kill creature" (asset: creature ID), type 165 "defeat encounter" (asset: encounter ID) | `audit_db.py` notes a creature in no criterion |
| Kinds | Each creature's type: Wowhead's WoW Forever data, or the client's own creature cache | `boss_kinds.py --wowhead`, `boss_kinds.py <creaturecache.wdb>` |
| Biomes | `AreaGroupMember`: the fight's subzone and every area around it | `audit_db.py` |
| Subzone (`area`) | Where each boss was pulled in game (every boss of both raids, by 2026-12-21; `/biome where` lists them) | `audit_db.py` |
| Rooms (`rooms`) | `WMOAreaTable`: the names the client shows inside a building, and the area each lies in (`AreaTableID`) or the building it shares (`WMOID`) | `audit_db.py` |
| Order, `after` | Guides (Warcraft Tavern, Gamingcy, Rankedboost, Timesaver). Order inside a wing: Wowhead's coordinates, distance from the hub | In game |

Not used: the game's `OrderIndex`. In Hyjal's east wing the table puts Ancient of Decay last; on the map it is met first.

## Hyjal Summit (map 2981, area 16597: Forest, Mountain)

Bandalar first. Then three wings in any order. The last three need every wing dead, then go in order.

| Encounter | Shown as | Creatures | Type | Subzone (biomes added) | After |
|---|---|---|---|---|---|
| 3337 Bandalar, Summit Guardian | | 249790 | Humanoid | Rootspire: none | — |
| 3338 Old Gloomlurker | | 250070 | Elemental | The Undergrove 16805 (Marsh, Haunted, Cavern) | Bandalar |
| 3345 Gharalis the Abyssal | | 250075 | Undead | The Undergrove (room: The Sunken Monolith) | Gloomlurker |
| 3346 Kathris the Haunted | | 250077 | Undead | The Undergrove (room: Burial Chamber) | Gharalis |
| 3344 Ancient of Decay | | 250076 | Elemental | Verdant Labyrinth 16590 (Haunted) | Bandalar |
| 3339 Time-Lost Battalion | | 250080 Basaltus, 250081 Vaelorian | Giant, Humanoid | Verdant Labyrinth | Ancient |
| 3340 Sylvestris and Stormwraith | | 257638, 250071 | Humanoid, Beast | Verdant Labyrinth | Battalion |
| 3341 Priestess of the Eclipse | Anara Chillwind | 249787 | Humanoid | Southern Peaks 16587 (Snowy) | Bandalar |
| 3342 The Restoration of Ala'ro | Elder Minderel | 253861 | Humanoid | Southern Peaks | Anara |
| 3343 Tracker Stillwind | | 250074 | Humanoid | Southern Peaks | Minderel |
| 3347 Council of Thorns | | 250082 to 250085 | Humanoid | Rootspire (room: Emerald Antechamber) | all nine |
| 3348 Nythus the Dreambound | | 250078 | Dragonkin | Rootspire (room: Emerald Antechamber) | Council |
| 3349 The Wild King | | 250079 Valdrus Blackthorne | Humanoid | Dreambound Pinnacle 17845: none | Nythus |

"The Rootspire" is no area in `AreaTable`, only a building's name (`WMOAreaTable`).

## The Barrow Deeps (map 3052, area 16871: Cavern)

Three entrances (Mount Hyjal, Winterspring, Blackmaw Hold) reach the first five, in any order. A door opens to the rest
with the Brooch of the Wardens, forged from fragments the five drop (Honored with The Watchers).

| Encounter | Shown as | Creatures | Type | Subzone (biomes with the raid's Cavern) | After |
|---|---|---|---|---|---|
| 3491 Chillhowl | | 259867 | Beast | Shimmering Cavern 17179 (Snowy) | — |
| 3486 Elder Tangleclaw | | 259904 | Humanoid | Lair of the Seer 17188 (Marsh, Forest) | — |
| 3489 Khalith the Dreadspinner | | 259902 | Beast | Silken Hollow 17187 (Marsh) | — |
| 3483 Well of Sorrow | | 259866 | Elemental | Fungi Forest 17185 (Marsh, Forest) | — |
| 3484 Amethrax | | 259907 | Giant | Shimmering Cavern | — |
| 3487 Del'lynar Songwood | | 259911 | Humanoid | Vor'danar Prison 17181 (Wasteland, City), room: Enfeeblement Chamber | the five |
| 3485 Torment of the Sayaad | Ravus and Darlissa | 259905, 259906 | Demon | Vor'danar Prison, room: Prison of Desire | the five |
| 3490 Sonya Darkhallow | | 259912 | Humanoid | Seat of the Raven 17184 (Snowy, City) | the five |
| 3488 Umbrinoth | | 259913 | Demon | Vault of Chains 17182 (Wasteland, City) | Sonya |

- Umbrinoth: Sonya's body, resurrected, opens the way (warcraft.wiki.gg, 2026-12-20; Kami Labs, 2026-12-17).
- Both prison bosses: one on each side of the prison (Kami Labs), as the rooms' table has it.
- Subzones without a boss: Lucent Grotto (Snowy), The Barrow Deeps 17180 (Haunted), Blackmaw Den (Marsh, Forest), The
  Shadow Expanse (none).

## Onyxia's Lair (map 249, area 2159: Cavern, Volcanic)

| Encounter | Creatures | Type |
|---|---|---|
| 1084 Onyxia | 10184 | Dragonkin |

## Open

| What | How to settle it |
|---|---|
| The Undergrove's biomes (Marsh, Haunted, Cavern) in its rooms: `WMOAreaTable` puts The Sunken Monolith and Burial Chamber in Hyjal Summit itself (Forest, Mountain), and Old Gloomlurker's pull had no subzone name | Wear a Marsh or Haunted item at each of the three: is its bonus on? If not, their `area` is the raid's |
| Whether Sonya must be the last of the three behind the door (one guide says so), and whether a Brooch once made opens it in later weeks before the five are dead | In game |
| Whether a wing's order is forced | Kill out of order in game, or a guide that says so |
| Race kinds of bosses (Furbolg, Elves...) | Neither source has them. Choose such a trinket for the boss in the window |
| The Wild King's forms (Spider, Raven, Lizard in guides) | Wowhead lists only Valdrus Blackthorne. A form may be another creature: read the cache after a kill |
| A type the cache disagrees with | `boss_kinds.py <cache>` after a raid: the cache wins |

## Seen in game

| Seen | Not yet seen |
|---|---|
| The card's preview for Hyjal Summit (2026-12-16) | The card of 2026-12-21 in a raid (wings, rooms); any boss's type in the cache |
| The card in a raid; every boss's pull noted with its subzone; the raid lock (9 of 9 defeated) (2026-12-21) | |
