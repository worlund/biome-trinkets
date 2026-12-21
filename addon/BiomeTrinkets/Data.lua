-- Biome Trinkets: which places belong to which biome, and which items care.
--
-- The game has no function that names the biome you are in, but its data
-- tables hold the list of areas for each biome, and say which items need
-- which list. Everything here was checked against the tables of build
-- 1.60.1.71427 on 2026-12-16 (tools/audit_db.py does that again).
--   * Areas.lua (generated) has the same area lists by ID, which the client
--     names in its own language. The English names below are what is used
--     when the client cannot name an ID.
--   * A place can be in several biomes.
local _, ns = ...
ns = ns or {}

-- Display names, as the item tooltips write them.
ns.BIOME_NAMES = {
  forest = "Forest and Grassland",
  marsh = "Marsh and Swamp",
  wasteland = "Wasteland",
  desert = "Desert",
  snowy = "Snowy",
  mountain = "Mountainous",
  haunted = "Haunted",
  cavern = "Cavernous or Underground",
  city = "Stronghold or City",
  volcanic = "Volcanic",
}

-- Zones, subzones, cities, dungeons, raids and battlegrounds of each biome.
ns.BIOME_PLACES = {
  marsh = {
    "Darkshore", "Dustwallow Marsh", "Feralas", "Riverglades", "Swamp of Sorrows", "Un'Goro Crater", "Wetlands",
    "Excavation Site: Wetlands", "Maraudon", "The Drowned City", "The Shaper's Terrace",
    "The Temple of Atal'Hakkar", "Wailing Caverns",
  },
  forest = {
    "Arathi Highlands", "Ashenvale", "Azshara", "Darkshore", "Darkspear Islands", "Dun Morogh", "Duskwood",
    "Dustwallow Marsh", "Eastern Plaguelands", "Elwynn Forest", "Felwood", "Feralas", "Hillsbrad Foothills",
    "Loch Modan", "Moonglade", "Mount Hyjal", "Mulgore", "Redridge Mountains", "Riverglades", "Shen'dralas",
    "Silverpine Forest", "Stonetalon Mountains", "Stranglethorn Vale", "Swamp of Sorrows", "Teldrassil",
    "Thalanaar", "The Hinterlands", "Tirisfal Glades", "Un'Goro Crater", "Western Plaguelands", "Westfall",
    "Wetlands", "Winterspring", "Zephras Isle",
    "Alterac Valley", "Arathi Basin", "Blackmaw Hold", "Booty Bay", "Darnassus", "Dire Maul",
    "Excavation Site: Wetlands", "Gilneas", "Krol'dok Stronghold", "Ruins of Gilneas", "Shadowfang Keep",
    "Stormwind City", "The Shaper's Terrace", "Valanaar", "Warsong Gulch", "Zul'Gurub",
  },
  wasteland = {
    "Badlands", "Blasted Lands", "Burning Steppes", "Deadwind Pass", "Desolace", "Durotar", "Eastern Plaguelands",
    "Felwood", "Searing Gorge", "Shen'dralas", "Silithus", "Silverpine Forest", "Tanaris", "The Barrens",
    "Tirisfal Glades", "Western Plaguelands", "Westfall",
    "Orgrimmar", "Razorfen Downs", "Razorfen Kraul", "Ruins of Lordaeron", "Stratholme", "Undercity", "Zul'Farrak",
  },
  haunted = {
    "Deadwind Pass", "Duskwood", "Eastern Plaguelands", "Felwood", "Shen'dralas", "Silverpine Forest",
    "Swamp of Sorrows", "Tirisfal Glades", "Western Plaguelands",
    "Dire Maul", "Gilneas", "Manor Mistmantle", "Maraudon", "Naxxramas", "Razorfen Downs", "Ruins of Gilneas",
    "Ruins of Lordaeron", "Scarlet Monastery", "Scholomance", "Shadowfang Keep", "Stratholme", "The Drowned City",
    "The Hall of Thanes", "The Temple of Atal'Hakkar", "Undercity", "Zul'Farrak", "Zul'Gurub",
  },
  mountain = {
    "Alterac Mountains", "Arathi Highlands", "Azshara", "Badlands", "Burning Steppes", "Deadwind Pass",
    "Dun Morogh", "Hillsbrad Foothills", "Loch Modan", "Mount Hyjal", "Mulgore", "Redridge Mountains",
    "Searing Gorge", "Stonetalon Mountains", "Stranglethorn Vale", "The Barrens", "The Hinterlands",
    "Thousand Needles", "Winterspring", "Zephras Isle",
    "Alterac Valley", "Arathi Basin", "Blackmaw Hold", "Blackrock Mountain", "Krol'dok Stronghold", "Thunder Bluff",
  },
  snowy = { "Alterac Mountains", "Dun Morogh", "Winterspring", "Alterac Valley" },
  desert = {
    "Badlands", "Blasted Lands", "Desolace", "Durotar", "Silithus", "Tanaris", "The Barrens", "Thousand Needles",
    "Ahn'Qiraj", "Gates of Ahn'Qiraj", "Orgrimmar", "Ruins of Ahn'Qiraj", "Temple of Ahn'Qiraj", "Uldaman",
    "Zul'Farrak",
  },
  city = {
    "Ahn'Qiraj", "Alcaz Prison", "Blackfathom Deeps", "Blackmaw Hold", "Blackrock Depths", "Blackrock Mountain",
    "Blackrock Spire", "Blackwing Lair", "Booty Bay", "City of Dalaran", "Dalaran", "Darnassus", "Dire Maul",
    "Everlook", "Gadgetzan", "Gates of Ahn'Qiraj", "Gilneas", "Gnomeregan", "Ironforge", "Krol'dok Stronghold",
    "Manor Mistmantle", "Naxxramas", "Orgrimmar", "Razorfen Downs", "Razorfen Kraul", "Ruins of Ahn'Qiraj",
    "Ruins of Gilneas", "Ruins of Lordaeron", "Scarlet Monastery", "Scholomance", "Shadowfang Keep",
    "Stormwind City", "Stratholme", "Temple of Ahn'Qiraj", "The Deadmines", "The Drowned City",
    "The Hall of Thanes", "The Stockade", "The Temple of Atal'Hakkar", "Thunder Bluff", "Uldaman", "Undercity",
    "Valanaar", "Warsong Gulch", "Zul'Farrak", "Zul'Gurub",
  },
  cavern = {
    "Alcaz Prison", "Blackmaw Hold", "Blackrock Depths", "Blackrock Spire", "Blackwing Lair", "Gnomeregan",
    "Ironforge", "Maraudon", "Molten Core", "Onyxia's Lair", "Ragefire Chasm", "The Deadmines",
    "The Hall of Thanes", "The Stockade", "Uldaman", "Undercity", "Wailing Caverns",
  },
  volcanic = {
    "Burning Steppes", "Searing Gorge", "Ironforge", "Blackrock Mountain", "Blackrock Depths", "Blackrock Spire",
    "Blackwing Lair", "Molten Core", "Onyxia's Lair",
  },
}

-- Other names the client may use for a place above.
ns.PLACE_ALIASES = {
  ["Stormwind"] = "Stormwind City",
  ["Ahn'Qiraj Temple"] = "Temple of Ahn'Qiraj",
  ["Sunken Temple"] = "The Temple of Atal'Hakkar",
  ["Lower Blackrock Spire"] = "Blackrock Spire",
  ["Upper Blackrock Spire"] = "Blackrock Spire",
  ["The Scarlet Monastery"] = "Scarlet Monastery",
  ["Stormwind Stockade"] = "The Stockade",
}

-- Items that are stronger, or only work, in a biome: item ID -> biomes. Names
-- marked (s) are the name of the item's spell: the tables of this build do
-- not have the item's own.
ns.BIOME_ITEMS = {
  -- Forest and Grassland
  [287043] = { "forest" }, -- Predaceous Band (ring)
  [279891] = { "forest" }, -- Guidance of Ursoc (back)
  [279892] = { "forest" }, -- Wisdom of Ursol (back)
  [278211] = { "forest" }, -- Grovewalker (s) (feet)
  [278480] = { "forest" }, -- Foreststalker (s) (feet)
  [18470] = { "forest" },  -- Royal Seal of Eldre'Thalas (Druid)
  [19120] = { "forest" },  -- Rune of the Guard Captain
  [270275] = { "forest" }, -- Cleansed Vilebranch Medallion
  [270225] = { "forest" }, -- Jewel of the Guard Captain
  [270276] = { "forest" }, -- Cleansed Vilebranch Icon
  [270226] = { "forest" }, -- Golden Banana
  [277910] = { "forest" }, -- Mysticbloom Seed
  [21566] = { "forest" }, [21565] = { "forest" },   -- Rune of Perfection
  [21568] = { "forest" }, [21567] = { "forest" },   -- Rune of Duty
  [271905] = { "forest" }, [271903] = { "forest" }, -- Enriched Seal
  [272059] = { "forest" }, [272061] = { "forest" }, -- Darkspear Voodoo Seal
  [271904] = { "forest" }, [271906] = { "forest" }, -- Volunteer's Lucky Seal
  [272062] = { "forest" }, [272060] = { "forest" }, -- Relentless Raider's Seal
  -- Marsh and Swamp
  [12930] = { "marsh" },   -- Briarwood Reed
  [278250] = { "marsh" },  -- Sporebloom (s) (wrist)
  [286982] = { "marsh" },  -- Unearthed Barrier (shield)
  -- Wasteland, Haunted
  [277950] = { "wasteland" },           -- Wastewanderer Rations
  [278253] = { "wasteland" },           -- Fallen Grove Walker (s) (feet)
  [11302] = { "wasteland", "haunted" }, -- Uther's Strength
  [20512] = { "wasteland", "haunted" }, -- Sanctified Orb (Paladin)
  [18472] = { "haunted" },              -- Royal Seal of Eldre'Thalas (Paladin)
  [278433] = { "haunted" },             -- Loop of Lingering Echoes (s) (ring)
  [278450] = { "haunted" },             -- Phantomspeaker Mask (s) (head)
  -- Desert
  [274648] = { "desert" }, -- The Desert Rose
  [277844] = { "desert" }, -- Mirage Mirror
  [286556] = { "desert" }, -- Winds of Tanaris
  -- Snowy
  [249469] = { "snowy" },  -- Frozen Heart of the Mountain
  [274760] = { "snowy" },  -- Everlook Delivery Bot
  [278223] = { "snowy" },  -- Fang of the Forlorn (s) (main hand)
  [278224] = { "snowy" },  -- Yjn'raathma, Sword of the Still Wind (s) (one-hand)
  [278316] = { "snowy" },  -- Froststrider (s) (feet)
  [278611] = { "snowy" },  -- Bitter Cold (s) (legs)
  [278656] = { "snowy" },  -- Snowrunners (s) (feet)
  -- Mountainous
  [11819] = { "mountain" },  -- Second Wind
  [227967] = { "mountain" }, -- Second Wind (its other item ID)
  [278268] = { "mountain" }, -- Living Granite (s) (waist)
  [278915] = { "mountain" }, -- Pauldrons of Shattered Summits (s) (shoulder)
  [278920] = { "mountain" }, -- Talusguard (s) (legs)
  -- Cavernous or Underground
  [18469] = { "cavern" },  -- Royal Seal of Eldre'Thalas (Priest)
  -- Stronghold or City
  [279863] = { "city" },   -- Black Horn Necklace (neck)
  [19287] = { "city" },    -- Darkmoon Card: Heroism
  [20147] = { "city" },    -- Heroism (s): Darkmoon Card: Heroism's other item ID
  [13966] = { "city" },    -- Mark of Tyranny
  [14557] = { "city" },    -- The Lion Horn of Stormwind
  [274386] = { "city" },   -- Toy Soldier
  [272440] = { "city" },   -- Defender's Grip Stabilizer
  -- Volcanic
  [249470] = { "volcanic" }, -- Molten Heart of the Mountain
}

-- Items that only work in the places named: item ID -> places.
ns.PLACE_ITEMS = {
  [2042] = { "Elwynn Forest", "Westfall", "Redridge Mountains", "The Deadmines" },              -- Staff of Westfall
  [251533] = { "Silverpine Forest", "Hillsbrad Foothills" },                                    -- Forsaken Greataxe
  [251534] = { "Silverpine Forest", "Hillsbrad Foothills" },                                    -- Gnarled Necromancer's Staff
  [6321] = { "Tirisfal Glades", "Silverpine Forest", "Shadowfang Keep" },                       -- Silverlaine's Family Seal
  [6693] = { "The Barrens", "Thousand Needles", "Razorfen Kraul", "Razorfen Downs" },           -- Agamaggan's Clutch
  [285089] = { "Dustwallow Marsh", "Swamp of Sorrows" },                                        -- Swamp Roamer's Band
  [281598] = { "Mount Hyjal" },                                                                 -- Rusthowl's Worn Collar
  [273820] = { "Duskwood" },                                                                    -- Nightskulker (s) (ring)
  [279851] = { "Stranglethorn Vale", "Riverglades" },                                           -- Krol'dok Speed (s) (chest)
  [279861] = { "Stranglethorn Vale", "Riverglades" },                                           -- Krol'dok Speed (s) (feet)
  [279862] = { "Stranglethorn Vale", "Riverglades" },                                           -- Krol'dok Speed (s) (legs)
  [279929] = { "Stranglethorn Vale", "Riverglades" },                                           -- Krol'dok Speed (s) (head)
  [284266] = { "Winterspring" },                                                                -- Mount Speed (s) (hands)
  [18706] = { "Battle Ring", "The Maul" },                                                      -- Arena Master
  [19024] = { "Battle Ring", "The Maul" },                                                      -- Arena Grand Master
}

-- Words an item tooltip uses for a biome, for items not listed above: a line
-- that says "... <word> ... areas" marks the item as that biome's.
ns.BIOME_WORDS = {
  forest = { "forest", "grassland" },
  marsh = { "marsh", "swamp" },
  wasteland = { "wasteland" },
  desert = { "desert" },
  snowy = { "snowy" },
  mountain = { "mountainous" },
  haunted = { "haunted" },
  cavern = { "cavernous", "underground" },
  city = { "stronghold", "city", "cities" },
  volcanic = { "volcanic" },
}

-- Ways a tooltip names a biome without the word "areas".
ns.BIOME_PHRASES = {
  city = { "strongholds and cities", "stronghold or city" },
  marsh = { "in swamps" },
}

-------------------------------------------------------------------------------
-- Creature kinds: items that are stronger against one kind of enemy
-- (Cannonball Runner against Undead).
-------------------------------------------------------------------------------
ns.KIND_NAMES = {
  beast = "Beasts", dragonkin = "Dragonkin", demon = "Demons", elemental = "Elementals", giant = "Giants",
  undead = "Undead", humanoid = "Humanoids", mechanical = "Mechanicals",
  troll = "Trolls", dwarf = "Dwarves", murloc = "Murlocs", orc = "Orcs", ogre = "Ogres", gnome = "Gnomes",
  elf = "Elves", naga = "Naga", furbolg = "Furbolg", wolf = "Wolves", plant = "Plants", satyr = "Satyrs",
  worgen = "Worgen", golem = "Golems", titanforged = "Titan-forged", swine = "Swine", serpent = "Serpents",
  winged = "Winged", silithid = "Silithid", aquatic = "Aquatic", dinosaur = "Dinosaurs",
}

-- The words an item's tooltip uses for each kind ("2 times as much damage to Trolls").
ns.KIND_WORDS = {
  beast = { "beast", "beasts" },
  dragonkin = { "dragonkin", "dragon", "dragons" },
  demon = { "demon", "demons" },
  elemental = { "elemental", "elementals" },
  giant = { "giant", "giants" },
  undead = { "undead" },
  humanoid = { "humanoid", "humanoids" },
  mechanical = { "mechanical", "mechanicals" },
  troll = { "troll", "trolls" },
  dwarf = { "dwarf", "dwarves" },
  murloc = { "murloc", "murlocs" },
  orc = { "orc", "orcs" },
  ogre = { "ogre", "ogres" },
  gnome = { "gnome", "gnomes" },
  elf = { "elf", "elves" },
  naga = { "naga" },
  furbolg = { "furbolg", "furbolgs" },
  wolf = { "wolf", "wolves" },
  plant = { "plant", "plants" },
  satyr = { "satyr", "satyrs" },
  worgen = { "worgen" },
  golem = { "golem", "golems" },
  titanforged = { "titan-forged" },
  swine = { "swine" },
  serpent = { "serpent", "serpents", "serpentine" },
  winged = { "winged" },
  silithid = { "silithid", "silithids" },
  aquatic = { "aquatic" },
  dinosaur = { "dinosaur", "dinosaurs" },
}

-- Items known to be stronger against a kind: item ID -> kinds. Any other item
-- is read from its own tooltip ("... damage to Undead enemies").
ns.KIND_ITEMS = {
  [13382] = { "undead" }, -- Cannonball Runner
}

-------------------------------------------------------------------------------
-- Armour sets whose bonus is one of the above. It counts for the set's pieces
-- once you wear `need` of them.
-------------------------------------------------------------------------------
ns.SETS = {
  { name = "Rotmender's Raiment", need = 4, pieces = { 286978, 286980, 271207, 271214, 286979 },
    biomes = { "haunted", "wasteland" } },
  { name = "Violet Sorcerer's Vestments", need = 4, pieces = { 273051, 286988, 286987, 286989, 273044 },
    biomes = { "city" } },
  { name = "Krol'dok Battlegear", need = 4, pieces = { 275006, 287014, 275005, 287013, 287012 },
    biomes = { "city" } },
  { name = "Defias Enforcer's Garb", need = 5, pieces = { 287019, 276741, 287020, 276746, 287021 },
    biomes = { "marsh" } },
  { name = "Blessing of Kalimdor", need = 2, pieces = { 285331, 285330, 285329 },
    places = { "The Barrens", "Stonetalon Mountains" } },
  { name = "Defias Leather", need = 3, pieces = { 10399, 10403, 10402, 10401, 10400 }, kinds = { "humanoid" } },
  { name = "Chain of the Scarlet Crusade", need = 3, pieces = { 10329, 10332, 10328, 10331, 10330, 10333 },
    kinds = { "undead" } },
  { name = "Scale of the Gods", need = 2, pieces = { 278476, 17064 }, kinds = { "dragonkin" } },
  { name = "Spirit of Eskhandar", need = 2, pieces = { 18203, 18202, 18204, 18205 }, kinds = { "humanoid" } },
  { name = "Battlegear of Undead Slaying", need = 3, pieces = { 23090, 23087, 23078 }, kinds = { "undead" } },
  { name = "Undead Slayer's Armor", need = 3, pieces = { 23081, 23089, 23093 }, kinds = { "undead" } },
  { name = "Garb of the Undead Slayer", need = 3, pieces = { 23088, 23082, 23092 }, kinds = { "undead" } },
  { name = "Regalia of Undead Cleansing", need = 3, pieces = { 23091, 23084, 23085 }, kinds = { "undead" } },
  { name = "Rider of the Plaguelands", need = 2, pieces = { 284102, 284101, 284100 },
    places = { "Eastern Plaguelands", "Western Plaguelands" } },
  { name = "Manaflare Regalia", need = 4, pieces = { 280455, 280454, 280450, 280451, 280453, 280452 },
    kinds = { "elemental" } },
  { name = "Grimstitch Armor", need = 4, pieces = { 280877, 280876, 280879, 280875, 280872, 280878 },
    kinds = { "humanoid" } },
  { name = "Demonheart Raiment", need = 4, pieces = { 280887, 280882, 280883, 280888, 280886, 280889 },
    kinds = { "demon" } },
  { name = "Wildstalker Armor", need = 4, pieces = { 280898, 280897, 280896, 280893, 280895, 280894 },
    kinds = { "beast" } },
  { name = "Battlegear of Glory", need = 4, pieces = { 280904, 280903, 280902, 280899, 280901, 280900 },
    kinds = { "humanoid" } },
  { name = "Raiments of Conviction", need = 4, pieces = { 280924, 280923, 280919, 280920, 280922, 280921 },
    kinds = { "undead" } },
  { name = "Justice Battlegear", need = 4, pieces = { 280930, 280929, 280928, 280925, 280927, 280926 },
    kinds = { "undead" } },
  { name = "The Spiritcaller's Rage", need = 4, pieces = { 280957, 280956, 280955, 280952, 280954, 280953 },
    kinds = { "elemental" } },
  { name = "The Spiritcaller's Storm", need = 4, pieces = { 280963, 280962, 280961, 280958, 280960, 280959 },
    kinds = { "elemental" } },
  { name = "Grovekeeper Eclipse", need = 4, pieces = { 280998, 280999, 281000, 281003, 281001, 281002 },
    kinds = { "demon" } },
  { name = "Grovekeeper Ferocity", need = 4, pieces = { 280992, 280993, 280994, 280997, 280995, 280996 },
    kinds = { "demon" } },
}

-------------------------------------------------------------------------------
-- Raids: map number (GetInstanceInfo's 8th return) -> name, its own area, bosses.
-- Sources (docs/raids.md has each boss's):
--   id, name: DungeonEncounter, the number ENCOUNTER_START gives. npcs: the boss's creatures, from the
--     achievement tables (Criteria). kinds: those creatures' types, from Wowhead's WoW Forever data
--     (tools/boss_kinds.py checks them, and reads the game's own creature cache after a raid).
--   area: the subzone the fight is in, whose biomes count with the raid's own; nil where not known (the
--     addon then learns it at the pull). after: bosses that must be dead first. The list is in the order
--     the bosses are met.
--   rooms: names the client shows inside a subzone (WMOAreaTable), and that subzone.
-------------------------------------------------------------------------------
local BEAST, DEMON, DRAGON, ELEMENTAL, GIANT = "beast", "demon", "dragonkin", "elemental", "giant"
local HUMANOID, UNDEAD = "humanoid", "undead"

-- Area IDs (AreaTable).
local ONYXIAS_LAIR = 2159
local HYJAL_SUMMIT, SOUTHERN_PEAKS, VERDANT_LABYRINTH, THE_UNDERGROVE = 16597, 16587, 16590, 16805
local DREAMBOUND_PINNACLE = 17845
local BARROW_DEEPS = 16871
local SHIMMERING_CAVERN, VORDANAR_PRISON, VAULT_OF_CHAINS = 17179, 17181, 17182
local SEAT_OF_THE_RAVEN, FUNGI_FOREST, SILKEN_HOLLOW, LAIR_OF_THE_SEER = 17184, 17185, 17187, 17188

local HYJAL_WINGS = { 3338, 3345, 3346, 3344, 3339, 3340, 3341, 3342, 3343 }
local BARROW_OPEN = { 3491, 3486, 3489, 3483, 3484 }

ns.RAIDS = {
  [249] = { name = "Onyxia's Lair", area = ONYXIAS_LAIR, bosses = {
    { id = 1084, name = "Onyxia", npcs = { 10184 }, kinds = { DRAGON }, area = ONYXIAS_LAIR },
  } },
  -- Bandalar first. Then three wings, in any order: north (The Undergrove), east (Verdant Labyrinth),
  -- south (Southern Peaks). Then the last three, one after the other, in the Rootspire (no area of its own).
  [2981] = { name = "Hyjal Summit", area = HYJAL_SUMMIT, rooms = {
    ["The Sunken Monolith"] = THE_UNDERGROVE, ["Burial Chamber"] = THE_UNDERGROVE, ["Hyjal Caverns"] = THE_UNDERGROVE,
    ["Pinnacle of the Dream"] = DREAMBOUND_PINNACLE,
  }, bosses = {
    { id = 3337, name = "Bandalar, Summit Guardian", npcs = { 249790 }, kinds = { HUMANOID }, area = HYJAL_SUMMIT },
    { id = 3338, name = "Old Gloomlurker", npcs = { 250070 }, kinds = { ELEMENTAL }, area = THE_UNDERGROVE,
      after = { 3337 } },
    { id = 3345, name = "Gharalis the Abyssal", npcs = { 250075 }, kinds = { UNDEAD }, area = THE_UNDERGROVE,
      after = { 3338 } },
    { id = 3346, name = "Kathris the Haunted", npcs = { 250077 }, kinds = { UNDEAD }, area = THE_UNDERGROVE,
      after = { 3345 } },
    { id = 3344, name = "Ancient of Decay", npcs = { 250076 }, kinds = { ELEMENTAL }, area = VERDANT_LABYRINTH,
      after = { 3337 } },
    { id = 3339, name = "Time-Lost Battalion", npcs = { 250080, 250081 }, kinds = { GIANT, HUMANOID },
      area = VERDANT_LABYRINTH, after = { 3344 } },
    { id = 3340, name = "Sylvestris and Stormwraith", npcs = { 257638, 250071 }, kinds = { HUMANOID, BEAST },
      area = VERDANT_LABYRINTH, after = { 3339 } },
    { id = 3341, name = "Priestess of the Eclipse", shown = "Anara Chillwind", npcs = { 249787 }, kinds = { HUMANOID },
      area = SOUTHERN_PEAKS, after = { 3337 } },
    { id = 3342, name = "The Restoration of Ala'ro", shown = "Elder Minderel", npcs = { 253861 }, kinds = { HUMANOID },
      area = SOUTHERN_PEAKS, after = { 3341 } },
    { id = 3343, name = "Tracker Stillwind", npcs = { 250074 }, kinds = { HUMANOID }, area = SOUTHERN_PEAKS,
      after = { 3342 } },
    { id = 3347, name = "Council of Thorns", npcs = { 250082, 250083, 250084, 250085 }, kinds = { HUMANOID },
      area = HYJAL_SUMMIT, after = HYJAL_WINGS },
    { id = 3348, name = "Nythus the Dreambound", npcs = { 250078 }, kinds = { DRAGON }, area = HYJAL_SUMMIT,
      after = { 3347 } },
    { id = 3349, name = "The Wild King", npcs = { 250079 }, kinds = { HUMANOID }, area = DREAMBOUND_PINNACLE,
      after = { 3348 } },
  } },
  -- Three entrances (Mount Hyjal, Winterspring, Blackmaw Hold), each reaching the first five, in any order.
  -- The rest are behind a door that the Brooch of the Wardens opens, forged from fragments the five drop.
  -- Umbrinoth last: Sonya Darkhallow, killed and then resurrected, opens the way.
  [3052] = { name = "The Barrow Deeps", area = BARROW_DEEPS, rooms = {
    ["Prison of Desire"] = VORDANAR_PRISON, ["Enfeeblement Chamber"] = VORDANAR_PRISON,
    ["Vor'danaar Prison"] = VORDANAR_PRISON, -- the client spells it both ways
  }, bosses = {
    { id = 3491, name = "Chillhowl", npcs = { 259867 }, kinds = { BEAST }, area = SHIMMERING_CAVERN },
    { id = 3486, name = "Elder Tangleclaw", npcs = { 259904 }, kinds = { HUMANOID }, area = LAIR_OF_THE_SEER },
    { id = 3489, name = "Khalith the Dreadspinner", npcs = { 259902 }, kinds = { BEAST }, area = SILKEN_HOLLOW },
    { id = 3483, name = "Well of Sorrow", npcs = { 259866 }, kinds = { ELEMENTAL }, area = FUNGI_FOREST },
    { id = 3484, name = "Amethrax", npcs = { 259907 }, kinds = { GIANT }, area = SHIMMERING_CAVERN },
    { id = 3487, name = "Del'lynar Songwood", npcs = { 259911 }, kinds = { HUMANOID },
      area = VORDANAR_PRISON, after = BARROW_OPEN },
    { id = 3485, name = "Torment of the Sayaad", shown = "Ravus and Darlissa", npcs = { 259905, 259906 },
      kinds = { DEMON }, area = VORDANAR_PRISON, after = BARROW_OPEN },
    { id = 3490, name = "Sonya Darkhallow", npcs = { 259912 }, kinds = { HUMANOID },
      area = SEAT_OF_THE_RAVEN, after = BARROW_OPEN },
    { id = 3488, name = "Umbrinoth", npcs = { 259913 }, kinds = { DEMON }, area = VAULT_OF_CHAINS,
      after = { 3490 } },
  } },
}

-- A boss's kinds as one word each, for the raid card.
ns.KIND_ONE = {
  beast = "Beast", dragonkin = "Dragonkin", demon = "Demon", elemental = "Elemental", giant = "Giant",
  undead = "Undead", humanoid = "Humanoid", mechanical = "Mechanical",
}

-- Biome names as one word each, for the raid card.
ns.BIOME_SHORT = {
  forest = "Forest", marsh = "Marsh", wasteland = "Wasteland", desert = "Desert", snowy = "Snowy",
  mountain = "Mountain", haunted = "Haunted", cavern = "Cavern", city = "City", volcanic = "Volcanic",
}

return ns
