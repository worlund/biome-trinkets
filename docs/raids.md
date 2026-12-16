# Raids

`RAIDS` in `addon/BiomeTrinkets/Data.lua`. Checked 2026-12-16 against build 1.60.1.71427.

## Sources

| Field | Source | Check |
|---|---|---|
| Encounter ID, name, map | `DungeonEncounter` | `audit_db.py` |
| Creatures (`npcs`) | `CriteriaTree` → `Criteria` of the raid achievements: type 0 is "kill creature" (asset: creature ID), type 165 "defeat encounter" (asset: encounter ID) | `audit_db.py` notes a creature in no criterion |
| Kinds | Each creature's type: Wowhead's WoW Forever data, or the client's own creature cache | `boss_kinds.py --wowhead`, `boss_kinds.py <creaturecache.wdb>` |
| Biomes | `AreaGroupMember`: the fight's subzone and every area around it | `audit_db.py` |
| Subzone (`area`) | Hyjal: the guides' wing names are the game's subzone names, and Wowhead's coordinates put each wing where the guides do. Barrow Deeps: unknown | `/biome where` after pulls |
| Order, `after` | Guides (Warcraft Tavern, Gamingcy, Rankedboost, Timesaver). Order inside a wing: Wowhead's coordinates, distance from the hub | In game |

Not used: the game's `OrderIndex`. In Hyjal's east wing the table puts Ancient of Decay last; on the map it is met first.

## Hyjal Summit (map 2981, area 16597: Forest, Mountain)

Bandalar first. Then three wings in any order. The last three need every wing dead, then go in order.

| Encounter | Shown as | Creatures | Type | Subzone (biomes added) | After |
|---|---|---|---|---|---|
| 3337 Bandalar, Summit Guardian | | 249790 | Humanoid | Rootspire: none | — |
| 3338 Old Gloomlurker | | 250070 | Elemental | The Undergrove 16805 (Marsh, Haunted, Cavern) | Bandalar |
| 3345 Gharalis the Abyssal | | 250075 | Undead | The Undergrove | Gloomlurker |
| 3346 Kathris the Haunted | | 250077 | Undead | The Undergrove | Gharalis |
| 3344 Ancient of Decay | | 250076 | Elemental | Verdant Labyrinth 16590 (Haunted) | Bandalar |
| 3339 Time-Lost Battalion | | 250080 Basaltus, 250081 Vaelorian | Giant, Humanoid | Verdant Labyrinth | Ancient |
| 3340 Sylvestris and Stormwraith | | 257638, 250071 | Humanoid, Beast | Verdant Labyrinth | Battalion |
| 3341 Priestess of the Eclipse | Anara Chillwind | 249787 | Humanoid | Southern Peaks 16587 (Snowy) | Bandalar |
| 3342 The Restoration of Ala'ro | Elder Minderel | 253861 | Humanoid | Southern Peaks | Anara |
| 3343 Tracker Stillwind | | 250074 | Humanoid | Southern Peaks | Minderel |
| 3347 Council of Thorns | | 250082 to 250085 | Humanoid | Rootspire | all nine |
| 3348 Nythus the Dreambound | | 250078 | Dragonkin | Rootspire | Council |
| 3349 The Wild King | | 250079 Valdrus Blackthorne | Humanoid | Rootspire | Nythus |

"The Rootspire" is no area in `AreaTable`. Dreambound Pinnacle (17845) is, with no biome.

## The Barrow Deeps (map 3052, area 16871: Cavern)

Three entrances (Mount Hyjal, Winterspring, Blackmaw Hold) reach the first five, in any order. A door opens to the rest
with the Brooch of the Wardens, forged from fragments the five drop (Honored with The Watchers).

| Encounter | Shown as | Creatures | Type | After |
|---|---|---|---|---|
| 3491 Chillhowl | | 259867 | Beast | — |
| 3486 Elder Tangleclaw | | 259904 | Humanoid | — |
| 3489 Khalith the Dreadspinner | | 259902 | Beast | — |
| 3483 Well of Sorrow | | 259866 | Elemental | — |
| 3484 Amethrax | | 259907 | Giant | — |
| 3487 Del'lynar Songwood | | 259911 | Humanoid | the five |
| 3485 Torment of the Sayaad | Ravus and Darlissa | 259905, 259906 | Demon | the five |
| 3490 Sonya Darkhallow | | 259912 | Humanoid | the five |
| 3488 Umbrinoth | | 259913 | Demon | the five |

Subzones and their biomes (any boss): Shimmering Cavern, Lucent Grotto (Snowy, Cavern); The Barrow Deeps 17180 (Haunted,
Cavern); Vor'danar Prison, Vault of Chains (Wasteland, City, Cavern); Seat of the Raven (Snowy, City, Cavern); Blackmaw
Den, Fungi Forest, Lair of the Seer (Marsh, Forest); Silken Hollow (Marsh); The Shadow Expanse (none).

## Onyxia's Lair (map 249, area 2159: Cavern, Volcanic)

| Encounter | Creatures | Type |
|---|---|---|
| 1084 Onyxia | 10184 | Dragonkin |

## Open

| What | How to settle it |
|---|---|
| Barrow Deeps: each boss's subzone | The addon notes the subzone at every pull. `/biome where` lists them: put them in `area` |
| Whether a wing's order is forced | Kill out of order in game, or a guide that says so |
| Race kinds of bosses (Furbolg, Elves...) | Neither source has them. Choose such a trinket for the boss in the window |
| The Wild King's forms (Spider, Raven, Lizard in guides) | Wowhead lists only Valdrus Blackthorne. A form may be another creature: read the cache after a kill |
| Umbrinoth's place | Its own achievement ("Kill Umbrinoth"); listed last |
| A type the cache disagrees with | `boss_kinds.py <cache>` after a raid: the cache wins |

## Seen in game

| Seen | Not yet seen |
|---|---|
| The card's preview for Hyjal Summit (2026-12-16) | The card in a raid; the raid lock; a pull noted; any boss's type in the cache |
