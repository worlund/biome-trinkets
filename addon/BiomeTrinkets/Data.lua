-- Biome Trinkets: which places belong to which biome, and which items care.
--
-- The game has no function that names the biome you are in, but its data
-- tables hold the list of areas for each biome, and say which items need
-- which list. Everything here was checked against the tables of build
-- 1.60.1.71309 on 2026-12-05 (tools/audit_db.py does that again).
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

-- UnitCreatureType's second return, the same in every language.
ns.KIND_IDS = {
  [1] = "beast", [2] = "dragonkin", [3] = "demon", [4] = "elemental", [5] = "giant", [6] = "undead",
  [7] = "humanoid", [9] = "mechanical",
}

-- Kinds the game has no creature type for: to the client a Troll is a
-- Humanoid, and nothing says which Humanoid. Items name them all the same
-- (Chained Essence of Eranikus: "2 times as much damage to Trolls"). Such a
-- kind is taken from the enemy's name where that can be read ("Witherbark
-- Troll"), and otherwise from the place. The value is the creature type an
-- enemy of the kind has, or "any" where that differs from one to the next.
ns.KIND_WITHIN = {
  troll = "humanoid", dwarf = "humanoid", murloc = "humanoid", orc = "humanoid", ogre = "humanoid",
  gnome = "humanoid", elf = "humanoid", naga = "humanoid", furbolg = "humanoid", wolf = "beast",
  plant = "any", satyr = "any", worgen = "any", golem = "any", titanforged = "any", swine = "any",
  serpent = "any", winged = "any", silithid = "any", aquatic = "any", dinosaur = "any",
}

-- The first return of UnitCreatureType on an English client, and the words
-- an item tooltip or an enemy's name uses.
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

-- Parts of an enemy's name that tell its kind, for kinds whose own word is not in the name: a Ravasaur is a
-- Dinosaur. Matched anywhere in the name, so "saur" covers Ravasaur, Devilsaur and Titanosaur.
ns.KIND_NAME_PARTS = {
  dinosaur = { "saur", "raptor", "stegodon", "pterrordax", "diemetradon", "direhorn", "threshadon" },
}

-- Items known to be stronger against a kind: item ID -> kinds. Any other item
-- is read from its own tooltip ("... damage to Undead enemies").
ns.KIND_ITEMS = {
  [13382] = { "undead" }, -- Cannonball Runner
}

-- What most of a dungeon or raid is made of. Only used while you have no
-- enemy targeted, or the client hides what your target is. These are not from
-- the game's data: they are the places nobody would argue about.
ns.PLACE_KINDS = {
  ["Scholomance"] = { "undead" },
  ["Stratholme"] = { "undead" },
  ["Naxxramas"] = { "undead" },
  ["Razorfen Downs"] = { "undead" },
  ["Blackwing Lair"] = { "dragonkin" },
  ["Onyxia's Lair"] = { "dragonkin" },
  ["Zul'Gurub"] = { "troll" },
  ["Zul'Farrak"] = { "troll" },
  ["Blackrock Depths"] = { "dwarf" },
  ["The Shaper's Terrace"] = { "dinosaur" }, -- its trash are ravasaurs, its bosses a Titanosaur and a Direhorn (2026-12-06)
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
-- Bosses. Inside a dungeon or raid the game hides what kind of creature an
-- enemy is, so each boss has its kinds here: boss name (as the game's
-- encounter table writes it) -> kinds. The list of bosses per dungeon is
-- generated (Areas.lua, ns.INSTANCES); this is the part no table holds.
--
-- NOT from the game's data: written from general knowledge of these bosses and
-- unverified on WoW Forever. A boss left out is one not known well enough to
-- guess. Wrong or missing ones are corrected in game (settings, Bosses) and
-- then here.
-------------------------------------------------------------------------------
local BEAST, DEMON, DRAGON, ELEMENTAL, GIANT = "beast", "demon", "dragonkin", "elemental", "giant"
local HUMANOID, MECHANICAL, UNDEAD = "humanoid", "mechanical", "undead"

ns.BOSS_KINDS = {
  -- Ragefire Chasm
  ["Oggleflint"] = { HUMANOID }, ["Taragaman the Hungerer"] = { DEMON },
  ["Jergosh the Invoker"] = { HUMANOID, "orc" }, ["Bazzalan"] = { DEMON },
  -- Wailing Caverns
  ["Lady Anacondra"] = { HUMANOID }, ["Lord Cobrahn"] = { HUMANOID }, ["Lord Pythas"] = { HUMANOID },
  ["Lord Serpentis"] = { HUMANOID }, ["Kresh"] = { BEAST }, ["Skum"] = { BEAST },
  ["Verdan the Everliving"] = { ELEMENTAL, "plant" },
  -- Deadmines
  ["Rhahk'Zor"] = { HUMANOID, "ogre" }, ["Sneed"] = { MECHANICAL, HUMANOID }, ["Miner Johnson"] = { HUMANOID },
  ["Gilnid"] = { HUMANOID }, ["Captain Greenskin"] = { HUMANOID }, ["Mr. Smite"] = { HUMANOID },
  ["Cookie"] = { HUMANOID, "murloc" }, ["Edwin VanCleef"] = { HUMANOID },
  -- Shadowfang Keep
  ["Rethilgore"] = { HUMANOID, "worgen" }, ["Razorclaw the Butcher"] = { HUMANOID, "worgen" },
  ["Baron Silverlaine"] = { UNDEAD }, ["Commander Springvale"] = { UNDEAD },
  ["Odo the Blindwatcher"] = { HUMANOID, "worgen" }, ["Fenrus the Devourer"] = { BEAST, "wolf" },
  ["Wolf Master Nandos"] = { HUMANOID, "worgen" }, ["Archmage Arugal"] = { HUMANOID },
  -- Stormwind Stockade
  ["Targorr the Dread"] = { HUMANOID, "orc" }, ["Kam Deepfury"] = { HUMANOID, "dwarf" },
  ["Hamhock"] = { HUMANOID, "ogre" }, ["Dextren Ward"] = { HUMANOID }, ["Bazil Thredd"] = { HUMANOID },
  -- Blackfathom Deeps
  ["Ghamoo-ra"] = { BEAST }, ["Lady Sarevess"] = { HUMANOID, "naga" }, ["Gelihast"] = { HUMANOID, "murloc" },
  ["Geilhast"] = { HUMANOID, "murloc" }, ["Lorgus Jett"] = { HUMANOID }, ["Old Serra'kis"] = { BEAST },
  ["Twilight Lord Kelris"] = { HUMANOID }, ["Aku'mai"] = { BEAST }, ["Baron Aquanis"] = { ELEMENTAL },
  -- Razorfen Kraul
  ["Roogug"] = { HUMANOID, "swine" }, ["Aggem Thorncurse"] = { HUMANOID, "swine" },
  ["Death Speaker Jargba"] = { HUMANOID, "swine" }, ["Overlord Ramtusk"] = { HUMANOID, "swine" },
  ["Agathelos the Raging"] = { BEAST, "swine" }, ["Charlga Razorflank"] = { HUMANOID, "swine" },
  -- Gnomeregan
  ["Grubbis"] = { HUMANOID }, ["Viscous Fallout"] = { ELEMENTAL }, ["Electrocutioner 6000"] = { MECHANICAL },
  ["Crowd Pummeler 9-60"] = { MECHANICAL }, ["Mekgineer Thermaplugg"] = { HUMANOID, "gnome" },
  ["Mechanical Menagerie"] = { MECHANICAL },
  -- Razorfen Downs
  ["Tuten'kash"] = { UNDEAD }, ["Plaguemaw the Rotting"] = { UNDEAD }, ["Mordresh Fire Eye"] = { UNDEAD },
  ["Glutton"] = { UNDEAD }, ["Amnennar the Coldbringer"] = { UNDEAD },
  -- Scarlet Monastery
  ["Interrogator Vishas"] = { HUMANOID }, ["Bloodmage Thalnos"] = { UNDEAD }, ["Houndmaster Loksey"] = { HUMANOID },
  ["Arcanist Doan"] = { HUMANOID }, ["Herod"] = { HUMANOID }, ["High Inquisitor Fairbanks"] = { UNDEAD },
  ["High Inquisitor Whitemane"] = { HUMANOID },
  -- Uldaman
  ["Revelosh"] = { HUMANOID }, ["The Lost Dwarves"] = { HUMANOID, "dwarf" }, ["Ancient Stone Keeper"] = { ELEMENTAL },
  ["Galgann Firehammer"] = { HUMANOID, "dwarf" }, ["Grimlok"] = { HUMANOID }, ["Archaedas"] = { GIANT },
  -- Zul'Farrak
  ["Hydromancer Velratha"] = { HUMANOID, "troll" }, ["Gahz'rilla"] = { BEAST }, ["Antu'sul"] = { HUMANOID, "troll" },
  ["Theka the Martyr"] = { HUMANOID, "troll" }, ["Witch Doctor Zum'rah"] = { HUMANOID, "troll" },
  ["Shadowpriest Sezz'ziz"] = { HUMANOID, "troll" }, ["Chief Ukorz Sandscalp"] = { HUMANOID, "troll" },
  -- Maraudon
  ["Noxxion"] = { ELEMENTAL }, ["Razorlash"] = { ELEMENTAL, "plant" }, ["Tinkerer Gizlock"] = { HUMANOID },
  ["Lord Vyletongue"] = { DEMON, "satyr" }, ["Celebras the Cursed"] = { HUMANOID }, ["Landslide"] = { ELEMENTAL },
  ["Rotgrip"] = { BEAST }, ["Princess Theradras"] = { ELEMENTAL },
  -- Sunken Temple
  ["Jammal'an the Prophet"] = { HUMANOID, "troll" }, ["Jammal'an and Ogom"] = { HUMANOID, "troll" },
  ["Atal'ai Defenders"] = { HUMANOID, "troll" },
  ["Dreamscythe"] = { DRAGON }, ["Weaver"] = { DRAGON }, ["Dreamscythe and Weaver"] = { DRAGON },
  ["Hazzas"] = { DRAGON }, ["Morphaz"] = { DRAGON }, ["Morphaz and Hazzas"] = { DRAGON },
  ["Shade of Eranikus"] = { DRAGON },
  -- Blackrock Depths
  ["High Interrogator Gerstahn"] = { HUMANOID, "dwarf" }, ["Lord Roccor"] = { ELEMENTAL },
  ["Houndmaster Grebmar"] = { HUMANOID, "dwarf" }, ["Pyromancer Loregrain"] = { HUMANOID, "dwarf" },
  ["Lord Incendius"] = { ELEMENTAL }, ["Warder Stilgiss"] = { HUMANOID, "dwarf" },
  ["Fineous Darkvire"] = { HUMANOID, "dwarf" }, ["General Angerforge"] = { HUMANOID, "dwarf" },
  ["Golem Lord Argelmach"] = { HUMANOID, "dwarf" }, ["Hurley Blackbreath"] = { HUMANOID, "dwarf" },
  ["Ribbly Screwspigot"] = { HUMANOID }, ["Plugger Spazzring"] = { HUMANOID, "gnome" },
  ["Ambassador Flamelash"] = { ELEMENTAL }, ["Magmus"] = { GIANT },
  ["Princess Moira Bronzebeard"] = { HUMANOID, "dwarf" }, ["Emperor Dagran Thaurissan"] = { HUMANOID, "dwarf" },
  -- Blackrock Spire
  ["Highlord Omokk"] = { HUMANOID, "ogre" }, ["Shadow Hunter Vosh'gajin"] = { HUMANOID, "troll" },
  ["War Master Voone"] = { HUMANOID, "troll" }, ["Mother Smolderweb"] = { BEAST },
  ["Urok Doomhowl"] = { HUMANOID, "ogre" }, ["Quartermaster Zigris"] = { HUMANOID, "orc" },
  ["Halycon"] = { BEAST, "wolf" }, ["Gizrul the Slavener"] = { BEAST, "wolf" },
  ["Overlord Wyrmthalak"] = { DRAGON }, ["Pyroguard Emberseer"] = { ELEMENTAL },
  ["Warchief Rend Blackhand"] = { HUMANOID, "orc" }, ["The Beast"] = { BEAST }, ["General Drakkisath"] = { DRAGON },
  -- Scholomance
  ["Jandice Barov"] = { UNDEAD }, ["Rattlegore"] = { UNDEAD }, ["Marduk Blackpool"] = { UNDEAD },
  ["Vectus"] = { UNDEAD }, ["Ras Frostwhisperer"] = { UNDEAD }, ["Instructor Malicia"] = { HUMANOID },
  ["Doctor Theolen Krastinov"] = { HUMANOID }, ["Lorekeeper Polkelt"] = { UNDEAD }, ["The Ravenian"] = { UNDEAD },
  ["Lord Alexei Barov"] = { UNDEAD }, ["Lady Illucia Barov"] = { UNDEAD }, ["Darkmaster Gandling"] = { HUMANOID },
  -- Stratholme
  ["Hearthsinger Forresten"] = { UNDEAD }, ["Timmy the Cruel"] = { UNDEAD }, ["Malor the Zealous"] = { HUMANOID },
  ["Cannon Master Willey"] = { HUMANOID }, ["Archivist Galford"] = { HUMANOID }, ["Balnazzar"] = { DEMON },
  ["The Unforgiven"] = { UNDEAD }, ["Baroness Anastari"] = { UNDEAD }, ["Nerub'enkan"] = { UNDEAD },
  ["Maleki the Pallid"] = { HUMANOID }, ["Magistrate Barthilas"] = { UNDEAD }, ["Ramstein the Gorger"] = { UNDEAD },
  ["Baron Rivendare"] = { UNDEAD },
  -- Dire Maul
  ["Zevrim Thornhoof"] = { DEMON, "satyr" }, ["Hydrospawn"] = { ELEMENTAL }, ["Lethtendris"] = { HUMANOID, "elf" },
  ["Pusillin"] = { DEMON }, ["Alzzin the Wildshaper"] = { DEMON, "satyr" },
  ["Tendris Warpwood"] = { ELEMENTAL, "plant" }, ["Immol'thar"] = { DEMON },
  ["Prince Tortheldrin"] = { HUMANOID, "elf" }, ["Guard Mol'dar"] = { HUMANOID, "ogre" },
  ["Stomper Kreeg"] = { HUMANOID, "ogre" }, ["Guard Fengus"] = { HUMANOID, "ogre" },
  ["Guard Slip'kik"] = { HUMANOID, "ogre" }, ["Captain Kromcrush"] = { HUMANOID, "ogre" },
  ["Cho'Rush the Observer"] = { HUMANOID, "ogre" }, ["King Gordok"] = { HUMANOID, "ogre" },
  -- Raids
  ["Onyxia"] = { DRAGON },
  ["Magmadar"] = { BEAST }, ["Garr"] = { ELEMENTAL }, ["Baron Geddon"] = { ELEMENTAL },
  ["Golemagg the Incinerator"] = { GIANT }, ["Ragnaros"] = { ELEMENTAL },
  ["Razorgore the Untamed"] = { DRAGON }, ["Vaelastrasz the Corrupt"] = { DRAGON },
  ["Broodlord Lashlayer"] = { DRAGON }, ["Firemaw"] = { DRAGON }, ["Ebonroc"] = { DRAGON },
  ["Flamegor"] = { DRAGON }, ["Chromaggus"] = { DRAGON }, ["Nefarian"] = { DRAGON },
  ["High Priestess Jeklik"] = { HUMANOID, "troll" }, ["High Priest Venoxis"] = { HUMANOID, "troll" },
  ["High Priestess Mar'li"] = { HUMANOID, "troll" }, ["Bloodlord Mandokir"] = { HUMANOID, "troll" },
  ["High Priest Thekal"] = { HUMANOID, "troll" }, ["Gahz'ranka"] = { BEAST },
  ["High Priestess Arlokk"] = { HUMANOID, "troll" }, ["Jin'do the Hexxer"] = { HUMANOID, "troll" },
  ["Kurinnaxx"] = { BEAST, "silithid" }, ["Moam"] = { ELEMENTAL }, ["Buru the Gorger"] = { BEAST, "silithid" },
  ["Ayamiss the Hunter"] = { BEAST, "silithid" },
  ["Silithid Royalty"] = { BEAST, "silithid" }, ["Fankriss the Unyielding"] = { BEAST, "silithid" },
  ["Viscidus"] = { ELEMENTAL }, ["Princess Huhuran"] = { BEAST, "silithid" }, ["Ouro"] = { BEAST, "silithid" },
  ["Anub'Rekhan"] = { UNDEAD }, ["Maexxna"] = { BEAST }, ["The Four Horsemen"] = { UNDEAD },
  ["Patchwerk"] = { UNDEAD }, ["Grobbulus"] = { UNDEAD }, ["Gluth"] = { UNDEAD }, ["Thaddius"] = { UNDEAD },
  ["Sapphiron"] = { UNDEAD }, ["Kel'Thuzad"] = { UNDEAD },
  ["Azuregos"] = { DRAGON }, ["Lord Kazzak"] = { DEMON },
  -- The Shaper's Terrace
  ["Titanosaur"] = { BEAST, "dinosaur" }, ["Direhorn Matriarch"] = { BEAST, "dinosaur" },
  ["Emeriss"] = { DRAGON }, ["Lethon"] = { DRAGON }, ["Taerar"] = { DRAGON }, ["Ysondre"] = { DRAGON },
}

return ns
