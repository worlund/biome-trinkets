-- Biome Trinkets: which of your items have their bonus where you are, and in a raid, which trinkets to wear
-- for the bosses ahead.
--
-- WoW Forever has items that only work, or work better, in one kind of area (Briarwood Reed in Marsh and
-- Swamp areas), and items that are stronger against one kind of creature (Cannonball Runner against Undead).
-- The game does not tell an addon which kind of area you are in, but it tells where you are, and its data
-- tables say which areas make up each biome (Data.lua, Areas.lua). Inside a raid it hides what an enemy is,
-- so the bosses' kinds are listed (Data.lua, RAIDS). This file
--   * marks the items whose bonus is active in Forever Trinket Menu's bar, lists and pinned lists, and adds
--     a line to their tooltips. That addon is not changed: this one runs after the few methods that redraw;
--   * works out, in a raid, which bosses are dead (the game's raid lock), which is being fought, and which
--     come next. Hud.lua shows that; Options.lua sets which trinkets go with which boss.
local ADDON, ns = ...

local MENU = "ForeverTrinketMenuEventFrame" -- Forever Trinket Menu's own object
local MARK_KEY = "BiomeTrinketsMark"
ns.GREEN = { 0.25, 1, 0.4 }
ns.TITLE = "|cff40ff66Biome Trinkets|r: "
ns.listeners = {} -- called after every refresh: the HUD and the window follow the game through these

local function Defaults()
  return {
    hud = { mode = "fade", locked = true, off = false }, -- mode in combat: "show", "fade" or "hide"; off: never shown
    presets = {}, -- "Name-Realm" -> encounter ID -> item IDs: the gear you chose for that boss. None: chosen for you
    use = {},     -- "Name-Realm" -> encounter ID -> item IDs: the consumables you chose for it. None: what fits
    seen = {},    -- encounter ID -> { sub = the subzone it was pulled in }
    window = { allClasses = false }, -- the lists: everything, or only what your class and role would use
    roles = {},   -- "Name-Realm" -> the role you play: "physical", "spells", "healer" or "tank"
    minimap = { hide = false, minimapPos = 215 }, -- the button; LibDBIcon's names, so it can keep its place here
  }
end

local db
local active = {}       -- biome -> true: where you are now
local places = {}       -- place key -> its name: where you are now
local zoneKeys = {}     -- place key -> true: the zone or instance you are in, not a place inside it
local scanned = {}      -- item ID -> what its tooltip says ({ biomes, kinds }), or false
local waiting = {}      -- item ID -> true: its text was not all there yet; read again when it arrives
local wornPieces = {}   -- armour set -> how many of its pieces you wear
local raid, difficulty  -- the raid you are in: its map number, and the difficulty
local engaged, wiped    -- encounter IDs: the fight under way; the last one lost, until it is won
local killed = {}       -- encounter ID -> true: killed since you came in (the raid lock says it too)
local owned = {}        -- your gear with a bonus, any slot: { id, worn, loc }, worn ones first
local covered = { kinds = {}, biomes = {} } -- what your gear and the consumables you carry have a bonus for
local focus             -- the boss the marks are for: the first of the upcoming ones

-- A value the client will not let addon code look at counts as missing.
local function Plain(value)
  if issecretvalue and issecretvalue(value) then return nil end
  return value
end
ns.Plain = Plain

-- "The Temple of Atal'Hakkar" and "Temple of Atal'Hakkar" are one place.
local function Key(name)
  if type(name) ~= "string" then return nil end
  local key = name:lower():gsub("^the ", ""):gsub("[%s%p%c]", "") -- letters of any alphabet stay
  return key ~= "" and key or nil
end

-- The word (or words) as a whole, not as part of a longer one.
local function HasWord(text, word)
  return text:find("%f[%a]" .. word:gsub("%p", "%%%0") .. "%f[%A]") ~= nil
end

local function SetOf(list)
  local set = {}
  for _, value in ipairs(list or {}) do set[value] = true end
  return set
end

-------------------------------------------------------------------------------
-- Lookups, built once from Data.lua and Areas.lua
-------------------------------------------------------------------------------
local english = {} -- place key -> { biome = true }: Data.lua's English names
for biome, list in pairs(ns.BIOME_PLACES) do
  for _, place in ipairs(list) do
    local key = Key(place)
    english[key] = english[key] or {}
    english[key][biome] = true
  end
end
for alias, place in pairs(ns.PLACE_ALIASES) do english[Key(alias)] = english[Key(place)] end

local areaBiomes = {} -- area ID -> { biome = true }: the game's own lists
for biome, ids in pairs(ns.BIOME_AREAS or {}) do
  for _, areaID in ipairs(ids) do
    areaBiomes[areaID] = areaBiomes[areaID] or {}
    areaBiomes[areaID][biome] = true
  end
end
local parents = ns.AREA_PARENTS or {}

-- The same areas under the names this client gives them (its own language, and areas the English lists have
-- no name for). A zone and an area inside it can share a name (The Barrow Deeps): the zone's name, read as
-- the zone, must not bring the inner area's biomes.
local zoneBiomes, innerBiomes = {}, {} -- place key -> { biome = true }
local areaKey = {}                     -- area ID -> its name's key, or false
local areaNamed = {}                   -- place key -> true: the name of an area of the tables

local itemPlaces, itemAreas = {}, {} -- item ID -> { place key = true }, { area ID = true }
for itemID, list in pairs(ns.PLACE_ITEMS) do
  itemPlaces[itemID] = {}
  for _, place in ipairs(list) do itemPlaces[itemID][Key(place)] = true end
end
for _, list in ipairs({ ns.PLACE_ITEM_AREAS or {}, ns.PLACE_CONSUMABLES or {} }) do
  for itemID, ids in pairs(list) do itemAreas[itemID] = SetOf(ids) end
end

local kindOfWord = {} -- "undead" -> "undead", "beasts" -> "beast"
for kind, words in pairs(ns.KIND_WORDS) do
  for _, word in ipairs(words) do kindOfWord[word] = kind end
end

local setOfItem = {} -- item ID -> the armour set it is a piece of
for _, set in ipairs(ns.SETS) do
  for _, itemID in ipairs(set.pieces) do setOfItem[itemID] = set end
end

local bossOf = {} -- encounter ID -> { boss, map, index }
for mapID, info in pairs(ns.RAIDS) do
  for index, boss in ipairs(info.bosses) do bossOf[boss.id] = { boss = boss, map = mapID, index = index } end
end

local function NameAreas()
  if not (C_Map and C_Map.GetAreaInfo) then return end
  local function named(areaID)
    if areaKey[areaID] == nil then
      local ok, name = pcall(C_Map.GetAreaInfo, areaID)
      areaKey[areaID] = ok and Key(Plain(name)) or false
      if areaKey[areaID] then areaNamed[areaKey[areaID]] = true end
    end
    return areaKey[areaID] or nil
  end
  for areaID, biomes in pairs(areaBiomes) do
    local key = named(areaID)
    if key then
      local into = parents[areaID] and innerBiomes or zoneBiomes
      into[key] = into[key] or {}
      for biome in pairs(biomes) do into[key][biome] = true end
    end
  end
  for itemID, ids in pairs(itemAreas) do
    for areaID in pairs(ids) do
      local key = named(areaID)
      if key then
        itemPlaces[itemID] = itemPlaces[itemID] or {}
        itemPlaces[itemID][key] = true
      end
    end
  end
  for _, info in pairs(ns.RAIDS) do
    named(info.area)
    for _, boss in ipairs(info.bosses) do
      if boss.area then named(boss.area) end
    end
    for _, areaID in pairs(info.rooms or {}) do named(areaID) end
  end
end

-------------------------------------------------------------------------------
-- Items
-------------------------------------------------------------------------------
-- What an item's own tooltip says, for an item Data.lua does not list.
--   biomes: a line with "areas" and a biome's word in it, or one of the ways a biome is named without
--     "areas" ("Strongholds and Cities").
--   kinds: a sentence that names a creature kind as what the item is used on: "against ...", "when
--     fighting ...", "damage to Undead", "as much damage to Fire Elementals".
local VERSUS_WORDS = { "against", "fighting", "versus", "vs", "attacking", "slaying" }
local VERSUS_PHRASES = { "damage to", "done to", "as much" }

local function ScanTooltip(itemID)
  if scanned[itemID] ~= nil then return scanned[itemID] end
  if not (C_TooltipInfo and C_TooltipInfo.GetItemByID) then return false end
  local ok, data = pcall(C_TooltipInfo.GetItemByID, itemID)
  data = ok and Plain(data)
  -- Kept only once the client has the whole item and let every line be read. An item still loading shows part
  -- of its tooltip, and a "no" remembered from that hid a real bonus for good (seen in game, 2026-12-06).
  local whole = true
  if C_Item and C_Item.IsItemDataCachedByID and not Plain(C_Item.IsItemDataCachedByID(itemID)) then
    whole = false
    if C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(itemID) end
  end
  if type(data) ~= "table" or type(data.lines) ~= "table" then
    waiting[itemID] = true
    return false
  end
  local biomes, kinds, has = {}, {}, {}
  for _, line in ipairs(data.lines) do
    if issecretvalue and issecretvalue(line.leftText) then whole = false end -- hidden for now (combat)
    local text = Plain(line.leftText)
    text = type(text) == "string" and text:lower() or ""
    if HasWord(text, "areas") then
      for biome, words in pairs(ns.BIOME_WORDS) do
        for _, word in ipairs(words) do
          if not has[biome] and HasWord(text, word) then
            has[biome] = true
            biomes[#biomes + 1] = biome
          end
        end
      end
    end
    for biome, phrases in pairs(ns.BIOME_PHRASES) do
      for _, phrase in ipairs(phrases) do
        if not has[biome] and text:find(phrase, 1, true) then
          has[biome] = true
          biomes[#biomes + 1] = biome
        end
      end
    end
    for sentence in text:gsub("vs%.", "vs"):gmatch("[^%.]+") do
      local versus = false
      for _, word in ipairs(VERSUS_WORDS) do versus = versus or HasWord(sentence, word) end
      for _, phrase in ipairs(VERSUS_PHRASES) do versus = versus or sentence:find(phrase, 1, true) ~= nil end
      if versus then
        for word, kind in pairs(kindOfWord) do
          if not has[kind] and HasWord(sentence, word) then
            has[kind] = true
            kinds[#kinds + 1] = kind
          end
        end
      end
    end
  end
  local read = (#biomes > 0 or #kinds > 0) and { biomes = biomes, kinds = kinds } or false
  if whole then scanned[itemID] = read end
  waiting[itemID] = not whole or nil
  return read
end

-- What an item has a bonus for: { biomes, kinds, places (keys), areas (IDs) }, each a set; nil for none.
local function Bonus(itemID)
  itemID = Plain(itemID)
  if type(itemID) ~= "number" then return nil end
  local read
  local function scan()
    if read == nil then read = ScanTooltip(itemID) or false end
    return read
  end
  local biomes
  if ns.BIOME_ITEMS[itemID] then
    biomes = SetOf(ns.BIOME_ITEMS[itemID])
  elseif itemPlaces[itemID] or itemAreas[itemID] then
    biomes = {} -- an item of named places is not also read as a biome's
  else
    biomes = SetOf(scan() and read.biomes)
  end
  local listed = ns.KIND_ITEMS[itemID] or (ns.KNOWN_KIND_ITEMS or {})[itemID] or (ns.KIND_CONSUMABLES or {})[itemID]
  local kinds = listed and SetOf(listed) or SetOf(scan() and read.kinds)
  local where, areas = {}, {}
  for key in pairs(itemPlaces[itemID] or {}) do where[key] = true end
  for areaID in pairs(itemAreas[itemID] or {}) do areas[areaID] = true end
  -- A piece of an armour set has the set's bonus once enough of it is worn.
  local set = setOfItem[itemID]
  if set and (wornPieces[set] or 0) >= set.need then
    for _, biome in ipairs(set.biomes or {}) do biomes[biome] = true end
    for _, kind in ipairs(set.kinds or {}) do kinds[kind] = true end
    for _, place in ipairs(set.places or {}) do where[Key(place)] = true end
  end
  if not (next(biomes) or next(kinds) or next(where) or next(areas)) then return nil end
  return { biomes = biomes, kinds = kinds, places = where, areas = areas }
end
ns.Bonus = Bonus

-- A set's members, in the order of their names.
local function Members(set, names)
  local out = {}
  for value in pairs(set or {}) do
    if names[value] then out[#out + 1] = value end
  end
  table.sort(out, function(a, b) return names[a] < names[b] end)
  return out
end

local function Names(set, names, short)
  local out = {}
  for _, value in ipairs(Members(set, names)) do out[#out + 1] = (short and short[value]) or names[value] end
  return table.concat(out, ", ")
end
ns.Names = Names

-- Its bonus for where you are: true here, false elsewhere, nil if it has none.
local function WorksHere(bonus)
  if not bonus or not (next(bonus.biomes) or next(bonus.places) or next(bonus.areas)) then return nil end
  for biome in pairs(bonus.biomes) do
    if active[biome] then return true end
  end
  for key in pairs(bonus.places) do
    if places[key] then return true end
  end
  return false
end

-------------------------------------------------------------------------------
-- Where you are
-------------------------------------------------------------------------------
-- The place inside the zone you stand in: the subzone (or the minimap's name for it), not the zone again.
local function Spot()
  for _, read in ipairs({ GetSubZoneText(), GetMinimapZoneText() }) do
    local name = Plain(read)
    local key = Key(name)
    if key and not zoneKeys[key] then return key, name end
  end
end

local function ReadPlace()
  local now, found, zones = {}, {}, {}
  local function add(name, inner)
    name = Plain(name)
    local key = Key(name)
    if not key then return end
    found[key] = name
    if not inner then zones[key] = true end
    for biome in pairs(english[key] or {}) do now[biome] = true end
    for biome in pairs(zoneBiomes[key] or {}) do now[biome] = true end
    if inner then
      for biome in pairs(innerBiomes[key] or {}) do now[biome] = true end
    end
  end
  -- In the open world the instance is the continent, which is in no list.
  local inside = Plain((IsInInstance()))
  if inside then add((GetInstanceInfo())) end
  add(GetRealZoneText())
  add(GetZoneText())
  zoneKeys = zones
  add(GetSubZoneText(), true)
  -- The minimap names the subzone, or the zone where there is none: only the first is an inner area.
  local mini = Plain(GetMinimapZoneText())
  add(mini, not zones[Key(mini) or ""])
  active, places = now, found
end

-- For tools/audit_db.py: the biomes a place's name stands for, as a zone or as an area inside one.
function ns.PlaceBiomes(name)
  local key, out = Key(name), {}
  for _, from in ipairs({ english, zoneBiomes, innerBiomes }) do
    for biome in pairs(key and from[key] or {}) do out[biome] = true end
  end
  return out
end

-- The raid you are in, if it is one of ns.RAIDS. Another place drops what was known of the last one.
local function ReadRaid()
  local map, level
  if Plain((IsInInstance())) then
    local _, _, difficultyID, _, _, _, _, mapID = GetInstanceInfo()
    map, level = Plain(mapID), Plain(difficultyID)
  end
  map = ns.RAIDS[map] and map or nil
  if map ~= raid then engaged, wiped, killed = nil, nil, {} end
  raid, difficulty = map, level
end

-------------------------------------------------------------------------------
-- The raid
-------------------------------------------------------------------------------
-- Dead this lockout. The game's raid lock knows it in and out of the raid; a kill seen here counts at once.
local function Dead(id, mapID)
  if mapID == raid and killed[id] then return true end
  if C_RaidLocks and C_RaidLocks.IsEncounterComplete then
    local ok, done = pcall(C_RaidLocks.IsEncounterComplete, mapID, id, mapID == raid and difficulty or nil)
    if ok and Plain(done) == true then return true end
  end
  return false
end

local function AreaName(areaID)
  if not (areaID and C_Map and C_Map.GetAreaInfo) then return nil end
  local ok, name = pcall(C_Map.GetAreaInfo, areaID)
  name = ok and Plain(name)
  return type(name) == "string" and name ~= "" and name or nil
end
ns.AreaName = AreaName

-- Where a boss is fought: its biomes, the area IDs around it, the key of its subzone (nil where that is the
-- raid's own area or not known), whether its subzone is known, and that subzone's name.
local function BossPlace(boss, mapID)
  local info = ns.RAIDS[mapID]
  local biomes, ids = {}, {}
  local function within(areaID)
    for _ = 1, 8 do
      if not areaID then return end
      ids[areaID] = true
      for biome in pairs(areaBiomes[areaID] or {}) do biomes[biome] = true end
      areaID = parents[areaID]
    end
  end
  within(info.area)
  -- Where it was last pulled, as this client named it. That wins over the listed subzone when it is an area
  -- of the tables; a name they do not have (a room) does not hide the listed subzone's biomes.
  local seen = db and db.seen[boss.id]
  local sub = type(seen) == "table" and Key(seen.sub) or nil
  local useSub = sub and (areaNamed[sub] or not boss.area or boss.area == info.area)
  if useSub then
    for biome in pairs(innerBiomes[sub] or {}) do biomes[biome] = true end
    for biome in pairs(english[sub] or {}) do biomes[biome] = true end
  elseif boss.area then
    within(boss.area)
  end
  local inner = boss.area and boss.area ~= info.area
  local zone = useSub and sub or (inner and areaKey[boss.area]) or nil
  local name = useSub and Plain(seen.sub) or (inner and AreaName(boss.area)) or nil
  return biomes, ids, zone, (useSub or boss.area) and true or false, name
end
ns.BossPlace = BossPlace

-- All that has to die before a boss can be pulled: what it waits for, what those wait for, and so on.
local function Before(id, dead)
  dead = dead or {}
  for _, need in ipairs(bossOf[id] and bossOf[id].boss.after or {}) do
    if not dead[need] then
      dead[need] = true
      Before(need, dead)
    end
  end
  return dead
end

-- Every boss of a raid in its order: { boss, index, dead, open (all it waits for are dead) }. `at` (a checkpoint,
-- see ns.Upcoming): as the raid stands there, whatever the raid lock says.
function ns.Bosses(mapID, at)
  local info = ns.RAIDS[mapID]
  if not info then return {} end
  local before, dead = at and Before(at.boss), {}
  for _, boss in ipairs(info.bosses) do
    if before then dead[boss.id] = before[boss.id] or false else dead[boss.id] = Dead(boss.id, mapID) end
  end
  local list = {}
  for index, boss in ipairs(info.bosses) do
    local open = true
    for _, need in ipairs(boss.after or {}) do open = open and dead[need] end
    list[index] = { boss = boss, index = index, dead = dead[boss.id], open = open }
  end
  return list
end

-- The part of the raid you stand in, as its subzone's key: the subzone itself, or the one a room lies in (the
-- client names the room there): from the raid's list, else from a boss pulled in that room before.
local function Wing(mapID)
  local spot = Spot()
  if not spot then return nil end
  for room, areaID in pairs(ns.RAIDS[mapID].rooms or {}) do
    if Key(room) == spot then return areaKey[areaID] or nil end
  end
  for _, boss in ipairs(ns.RAIDS[mapID].bosses) do
    local seen = db.seen[boss.id]
    if type(seen) == "table" and Key(seen.sub) == spot then return (select(3, BossPlace(boss, mapID))) end
  end
  return spot
end

-- The bosses you can pull now: alive, and all they wait for dead. In a fight: that boss alone. In a part of the
-- raid with such a boss: that part's only. Elsewhere: every one, in the raid's order. The one last lost leads, and
-- (like the fight) counts even if the list says it waits.
-- A raid you are not in: by the raid lock only. `at`, a checkpoint for the preview, instead of the lock and of where
-- you are: { boss = an encounter ID: all before it are dead (nil: nobody is), outside = true: not in its part of the
-- raid yet, fight = true: it is being fought }.
function ns.Upcoming(mapID, at)
  mapID = mapID or raid
  local now, lost, wing
  if at then
    now = at.fight and at.boss or nil
    if at.boss and not at.outside then wing = select(3, BossPlace(bossOf[at.boss].boss, mapID)) end
  elseif raid and mapID == raid then
    now, lost, wing = engaged, wiped, Wing(mapID)
  end
  local all, near = {}, {}
  for _, entry in ipairs(ns.Bosses(mapID, at)) do
    local id = entry.boss.id
    if not entry.dead and (entry.open or id == now or id == lost) then
      if id == now then return { entry } end
      table.insert(all, id == lost and 1 or #all + 1, entry)
      if wing and select(3, BossPlace(entry.boss, mapID)) == wing then
        table.insert(near, id == lost and 1 or #near + 1, entry)
      end
    end
  end
  return #near > 0 and near or all
end

-- The raid you are in (map number), the fight under way, and the boss the marks are for.
function ns.Raid() return raid, engaged, focus end

-- Your gear with a bonus, any slot: { id, worn, loc }, worn first (trinkets before other slots).
function ns.Owned() return owned end

-- What your gear and the consumables you carry have a bonus for: { kinds = set, biomes = set }.
function ns.Covered() return covered end

-- Why an item fits a boss: "kind", "place" or "biome", and which (the kind, the area ID, the biome); nil if it
-- does not.
local function Fits(bonus, boss, mapID, place)
  if not bonus then return nil end
  for _, kind in ipairs(boss.kinds or {}) do
    if bonus.kinds[kind] then return "kind", kind end
  end
  local biomes, ids
  if place then biomes, ids = place[1], place[2] else biomes, ids = BossPlace(boss, mapID) end
  for areaID in pairs(bonus.areas) do
    if ids[areaID] then return "place", areaID end
  end
  for _, biome in ipairs(Members(bonus.biomes, ns.BIOME_NAMES)) do
    if biomes[biome] then return "biome", biome end
  end
  return nil
end
function ns.Fits(itemID, boss, mapID) return Fits(Bonus(itemID), boss, mapID) end
ns.FitsBonus = Fits

-------------------------------------------------------------------------------
-- Gear and consumables
-------------------------------------------------------------------------------
-- Where an item is worn ("INVTYPE_TRINKET"), its item class and subclass; nil for an item that is not worn.
local NOT_GEAR = { INVTYPE_BAG = true, INVTYPE_AMMO = true, INVTYPE_QUIVER = true, INVTYPE_NON_EQUIP = true,
  INVTYPE_NON_EQUIP_IGNORE = true, INVTYPE_BODY = true, INVTYPE_TABARD = true }
local function EquipInfo(itemID)
  if not (C_Item and C_Item.GetItemInfoInstant) then return nil end
  local _, _, _, loc, _, classID, subclassID = C_Item.GetItemInfoInstant(itemID)
  loc = Plain(loc)
  if type(loc) ~= "string" or loc == "" or NOT_GEAR[loc] then return nil end
  return loc, Plain(classID), Plain(subclassID)
end
ns.EquipInfo = EquipInfo

-- Slots a plan fills: two trinkets and two rings, one of anything else (a one-hand weapon is a weapon).
local GROUP_OF = {
  INVTYPE_WEAPON = "weapon", INVTYPE_2HWEAPON = "weapon", INVTYPE_WEAPONMAINHAND = "weapon",
  INVTYPE_WEAPONOFFHAND = "offhand", INVTYPE_SHIELD = "offhand", INVTYPE_HOLDABLE = "offhand",
  INVTYPE_RANGED = "ranged", INVTYPE_RANGEDRIGHT = "ranged", INVTYPE_THROWN = "ranged", INVTYPE_RELIC = "ranged",
  INVTYPE_ROBE = "INVTYPE_CHEST",
}
ns.GROUP_MAX = { INVTYPE_TRINKET = 2, INVTYPE_FINGER = 2 }
local function GroupOf(itemID)
  local loc = EquipInfo(itemID)
  return loc and (GROUP_OF[loc] or loc) or "other"
end

-- How many you have: in your bags and on you, or also in the bank (the client knows it once you have been there).
local function Count(itemID, bank)
  local get = (C_Item and C_Item.GetItemCount) or GetItemCount
  local count = get and Plain(get(itemID, bank and true or nil)) or 0
  return type(count) == "number" and count or 0
end
ns.Count = Count

-- Where an item of yours is: "worn", "bags", "bank" or "missing". Any item: a trinket with no bonus too.
local function State(itemID)
  for _, item in ipairs(owned) do
    if item.id == itemID then return item.worn and "worn" or item.bank and "bank" or "bags" end
  end
  for slotID = 1, 19 do
    if Plain(GetInventoryItemID("player", slotID)) == itemID then return "worn" end
  end
  if Count(itemID) > 0 then return "bags" end
  if Count(itemID, true) > 0 then return "bank" end
  return "missing"
end
ns.State = State

-- Whether a consumable is on you now: its buff, or its enchant on your weapon. nil where the client does not say.
local function Applied(itemID)
  local effect = (ns.CONSUMABLE_EFFECTS or {})[itemID]
  if not effect then return nil end
  if effect.aura then
    if not (C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID) then return nil end
    local ok, aura = pcall(C_UnitAuras.GetPlayerAuraBySpellID, effect.aura)
    if not ok or (issecretvalue and issecretvalue(aura)) then return nil end
    return aura ~= nil
  end
  if effect.permanent then
    if not GetInventoryItemLink then return nil end
    for _, slotID in ipairs({ 16, 17 }) do
      local link = Plain(GetInventoryItemLink("player", slotID))
      local enchant = type(link) == "string" and tonumber(link:match("item:%-?%d+:(%-?%d+)"))
      if enchant == effect.enchant then return true end
    end
    return false
  end
  if not GetWeaponEnchantInfo then return nil end
  local values = { pcall(GetWeaponEnchantInfo) }
  if not values[1] then return nil end
  if issecretvalue and (issecretvalue(values[5]) or issecretvalue(values[9])) then return nil end
  local main, off = Plain(values[5]) == effect.enchant, Plain(values[9]) == effect.enchant
  if ns.DualWield() then return main and off end
  return main or off
end
ns.Applied = Applied

-- Where an oil or stone goes: the main hand (16), or the off hand (17) once the main hand has it. nil: no coating.
function ns.CoatingSlot(itemID)
  local effect = (ns.CONSUMABLE_EFFECTS or {})[itemID]
  if not (effect and effect.enchant and not effect.permanent) then return nil end
  if ns.DualWield() and GetWeaponEnchantInfo then
    local values = { pcall(GetWeaponEnchantInfo) }
    if values[1] and Plain(values[5]) == effect.enchant then return 17 end
  end
  return 16
end

-- Whether you hold a weapon in each hand.
function ns.DualWield()
  local itemID = Plain(GetInventoryItemID("player", 17))
  local loc = type(itemID) == "number" and EquipInfo(itemID)
  return loc == "INVTYPE_WEAPON" or loc == "INVTYPE_WEAPONOFFHAND"
end

-- A consumable's state: "applied", "bags" (carried, not on you), "bank" or "missing". When the client will not say
-- (a value hidden in a fight), what it said last.
local lastApplied = {}
local function UseState(itemID, count)
  local applied = Applied(itemID)
  if applied == nil then applied = lastApplied[itemID] else lastApplied[itemID] = applied end
  if applied then return "applied" end
  if count > 0 then return "bags" end
  if Count(itemID, true) > 0 then return "bank" end
  return "missing"
end

-- What a consumable is: "Flask", "Buff" (a potion's or stone's effect on you), "Weapon" (an oil or stone on your
-- weapon, for a while) or "Enchant" (an enchant scroll: for good).
function ns.UseKind(itemID)
  local effect = (ns.CONSUMABLE_EFFECTS or {})[itemID] or {}
  return effect.flask and "Flask" or effect.aura and "Buff" or effect.permanent and "Enchant" or effect.enchant and "Weapon" or "Consumable"
end
local function Coating(itemID)
  local effect = (ns.CONSUMABLE_EFFECTS or {})[itemID]
  return effect ~= nil and effect.enchant ~= nil and not effect.permanent
end
-- What only one of can be on: "weapon" (a coating) or "flask"; nil for the rest.
local function OnlyOne(itemID)
  local effect = (ns.CONSUMABLE_EFFECTS or {})[itemID]
  return effect and (effect.flask and "flask" or Coating(itemID) and "weapon") or nil
end
local function Permanent(itemID)
  local effect = (ns.CONSUMABLE_EFFECTS or {})[itemID]
  return effect ~= nil and effect.permanent == true
end
ns.Permanent = Permanent

-- Whether the tables' class list lets your class use an item. Not listed: every class may.
local function ForClass(itemID)
  local mask = (ns.ITEM_CLASSES or {})[itemID]
  local classID = Plain((select(3, UnitClass("player"))))
  return not mask or type(classID) ~= "number" or math.floor(mask / 2 ^ (classID - 1)) % 2 == 1
end

-- Who uses what a consumable raises (attack power, spell damage, a melee weapon's damage, chance to hit, or what
-- anyone uses: crit, haste): by your role.
local USES = { physical = { ap = true, melee = true, hit = true, any = true },
  tank = { ap = true, melee = true, hit = true, any = true }, spells = { spell = true, hit = true, any = true },
  healer = { any = true } }
local RANGED = { physical = { ap = true, hit = true, any = true } } -- a hunter fights with a bow: a melee weapon's enchant or coating is not for him
local function ForYou(itemID)
  if not ForClass(itemID) then return false end
  local _, class = UnitClass("player")
  local uses = (Plain(class) == "HUNTER" and RANGED[ns.Role()]) or USES[ns.Role()]
  local effect = (ns.CONSUMABLE_EFFECTS or {})[itemID]
  if Plain(class) == "HUNTER" and effect and effect.enchant then return false end
  return not (uses and effect and effect["for"]) or uses[effect["for"]] == true
end

-- The consumables with a bonus for a boss, against one of its kinds or in its raid: { id, why, what, count, state,
-- permanent, flask }, those you carry first. Unless `all`: only those for your class and role (no spell-damage oil
-- for physical damage), and no other flask to get when you have one: only one can be on you.
function ns.ConsumablesFor(boss, all)
  local found, flasks = {}, false
  for _, list in ipairs({ ns.KIND_CONSUMABLES or {}, ns.PLACE_CONSUMABLES or {} }) do
    for itemID in pairs(list) do
      local why, what = Fits(Bonus(itemID), boss, bossOf[boss.id].map)
      if why and (all or ForYou(itemID)) then
        local count = Count(itemID)
        local flask = OnlyOne(itemID) == "flask"
        local item = { id = itemID, why = why, what = what, count = count, state = UseState(itemID, count),
          permanent = Permanent(itemID), flask = flask }
        flasks = flasks or flask and item.state ~= "missing"
        found[#found + 1] = item
      end
    end
  end
  local out = {}
  for _, item in ipairs(found) do
    if all or not (flasks and item.flask and item.state == "missing") then out[#out + 1] = item end
  end
  table.sort(out, function(a, b)
    if a.permanent ~= b.permanent then return b.permanent end
    if (a.count > 0) ~= (b.count > 0) then return a.count > 0 end
    if a.flask ~= b.flask then return b.flask end
    if (a.state == "applied") ~= (b.state == "applied") then return a.state == "applied" end
    return a.id < b.id
  end)
  return out
end

-- Your gear that fits a boss, best first: what your role cares for most (AP for physical damage), then a kind's
-- before a place's before a biome's, always on before used, the bigger, the higher item level; a kind named only in
-- part ("Earth Elementals") and a text not understood after all the rest. Unless `all`: not what is for another role. Each { id, why, what, match ("yes", "unknown"), partial, worn, state, loc, level }.
local RANK = { kind = 1, place = 2, biome = 3, partial = 4, unknown = 5 }
local function Rank(item) return RANK[item.match == "unknown" and "unknown" or item.partial and "partial" or item.why] end
ns.Rank = Rank
-- Unsure: against some of a kind, or a text not understood. After everything sure, whatever its stat.
local function Unsure(item) return Rank(item) >= RANK.partial and 1 or 0 end
local function Fitting(boss, mapID, all)
  local out = {}
  for _, item in ipairs(owned) do
    local why, what = Fits(Bonus(item.id), boss, mapID)
    local match = why and ns.ForRole(item.id, why, what)
    if why and (all or match ~= "no") then
      local info = ns.BonusInfo(item.id, why, what)
      local priority, passive, value = ns.Worth(info)
      out[#out + 1] = { id = item.id, why = why, what = what, match = match, partial = info and info.partial or nil,
        worn = item.worn, state = item.worn and "worn" or item.bank and "bank" or "bags", loc = item.loc,
        level = select(3, ns.ItemInfo(item.id)) or 0, priority = priority, passive = passive, value = value }
    end
  end
  table.sort(out, function(a, b) -- the same order whatever you wear: icons do not move when you swap
    if Unsure(a) ~= Unsure(b) then return Unsure(a) < Unsure(b) end
    if a.priority ~= b.priority then return a.priority < b.priority end
    if Rank(a) ~= Rank(b) then return Rank(a) < Rank(b) end
    if a.passive ~= b.passive then return a.passive < b.passive end
    if a.value ~= b.value then return a.value > b.value end
    if a.level ~= b.level then return a.level > b.level end
    return a.id < b.id
  end)
  return out
end
ns.Fitting = Fitting

-- The item level of the trinkets you wear, the lower of the two (nil while either is not known).
local function WornTrinketLevel()
  local lowest
  for _, slotID in ipairs({ 13, 14 }) do
    local itemID = Plain(GetInventoryItemID("player", slotID))
    if type(itemID) == "number" then
      local level = select(3, ns.ItemInfo(itemID))
      if not level then return nil end
      lowest = math.min(lowest or level, level)
    end
  end
  return lowest
end

-- The plan for a boss, which the raid card shows: { gear = { { id, why, what, worn, state, loc } },
-- use = { { id, count, state } }, autoGear, autoUse }. A part you chose nothing in (nil, not an empty list) is chosen
-- for you: your two best trinkets that fit (other slots only when you tick them: a weapon is rarely worth a swap),
-- none more than 10 item levels below the trinkets you wear; and the consumables for your class that you carry,
-- one coating per weapon and one flask, the one on you first. Enchant scrolls are never in a plan: an enchant is for
-- good, not for one boss.
ns.AUTO = { INVTYPE_TRINKET = true }
ns.TRINKET_GAP = 10
function ns.Plan(boss, mapID)
  local plan = { gear = {}, use = {} }
  local chosen = ns.Mine("presets")[boss.id]
  if chosen then
    for _, itemID in ipairs(chosen) do
      local why, what = Fits(Bonus(itemID), boss, mapID)
      local state = State(itemID)
      plan.gear[#plan.gear + 1] = { id = itemID, why = why, what = what, worn = state == "worn", state = state,
        loc = EquipInfo(itemID) }
    end
  else
    plan.autoGear = true
    local taken, worn = {}, WornTrinketLevel()
    for _, item in ipairs(Fitting(boss, mapID)) do
      local group = GroupOf(item.id)
      local enough = item.worn or not worn or item.level == 0 or item.level >= worn - ns.TRINKET_GAP
      local sure = item.match == "yes" and not item.partial -- for your role, against the whole kind
      if ns.AUTO[group] and enough and sure and (taken[group] or 0) < (ns.GROUP_MAX[group] or 1) then
        taken[group] = (taken[group] or 0) + 1
        plan.gear[#plan.gear + 1] = item
      end
    end
  end
  local use = ns.Mine("use")[boss.id]
  if use then
    for _, itemID in ipairs(use) do
      local count = Count(itemID)
      plan.use[#plan.use + 1] = { id = itemID, count = count, state = UseState(itemID, count) }
    end
  else
    plan.autoUse = true
    local on = {}
    for _, item in ipairs(ns.ConsumablesFor(boss)) do
      local one = OnlyOne(item.id)
      if item.count > 0 and not item.permanent and not (one and on[one]) then
        plan.use[#plan.use + 1] = item
        if one then on[one] = true end
      end
    end
  end
  return plan
end

-- The trinkets you wear that the plan would take off: as many as it has trinkets to put on, those whose bonus does
-- nothing here first, then the lowest item level. Each { id, slot }.
function ns.Out(boss, mapID, plan)
  local planned, coming = {}, 0
  for _, item in ipairs(plan.gear) do
    planned[item.id] = true
    if item.loc == "INVTYPE_TRINKET" and item.state == "bags" then coming = coming + 1 end
  end
  local out = {}
  for _, slotID in ipairs({ 13, 14 }) do
    local itemID = Plain(GetInventoryItemID("player", slotID))
    if type(itemID) == "number" and not planned[itemID] then
      out[#out + 1] = { id = itemID, slot = slotID, fits = Fits(Bonus(itemID), boss, mapID) ~= nil,
        level = select(3, ns.ItemInfo(itemID)) or 0 }
    end
  end
  table.sort(out, function(a, b)
    if a.fits ~= b.fits then return not a.fits end
    if a.level ~= b.level then return a.level < b.level end
    return a.slot < b.slot
  end)
  for index = #out, coming + 1, -1 do out[index] = nil end
  return out
end

-- Put an item of a plan on, out of combat: a trinket in the place of one the plan takes off.
function ns.Equip(itemID, slotID)
  if InCombatLockdown and InCombatLockdown() then return false end
  local equip = (C_Item and C_Item.EquipItemByName) or EquipItemByName
  if not equip then return false end
  equip(itemID, slotID)
  return true
end

-- The gear for a boss, as the plan has it (kept for the card and /biome where).
function ns.ForBoss(boss, mapID, most)
  local out = {}
  for index, item in ipairs(ns.Plan(boss, mapID).gear) do
    if not most or index <= most then out[#out + 1] = item end
  end
  return out
end

-- Choosing for a boss. The first choice starts from what the plan showed, so a click changes only the item
-- clicked: chosen again, it is taken out; one more than its slots hold takes the place of the last one there (a
-- second coating or flask, that of the first).
local function Toggle(field, id, itemID, current)
  if field == "use" and Permanent(itemID) then return end
  local mine = ns.Mine(field)
  local list = mine[id]
  if not list then
    list = {}
    for _, item in ipairs(current) do list[#list + 1] = item.id end
  end
  local out, had = {}, false
  for _, other in ipairs(list) do
    if other == itemID then had = true else out[#out + 1] = other end
  end
  if not had then
    local function GroupIn(other)
      if field == "presets" then return GroupOf(other) end
      return OnlyOne(other) or other
    end
    local group, same = GroupIn(itemID), {}
    for index, other in ipairs(out) do
      if GroupIn(other) == group then same[#same + 1] = index end
    end
    local most = field == "presets" and (ns.GROUP_MAX[group] or 1) or 1
    if #same >= most then table.remove(out, same[#same]) end
    out[#out + 1] = itemID
  end
  mine[id] = out
  ns.Refresh()
end

-- A trinket of a boss's plan, by its place (1 or 2): any trinket of yours, a bonus or not; nil empties the place. The
-- rest of the plan stays; a trinket already in the other place swaps.
function ns.SetTrinket(id, index, itemID)
  local entry = bossOf[id]
  local trinkets, others = {}, {}
  for _, item in ipairs(ns.Plan(entry.boss, entry.map).gear) do
    if item.loc == "INVTYPE_TRINKET" then trinkets[#trinkets + 1] = item.id else others[#others + 1] = item.id end
  end
  local other = index == 1 and 2 or 1
  if itemID and trinkets[other] == itemID then trinkets[other] = trinkets[index] end
  trinkets[index] = itemID
  local list = {}
  for place = 1, 2 do
    if trinkets[place] then list[#list + 1] = trinkets[place] end
  end
  for _, kept in ipairs(others) do list[#list + 1] = kept end
  ns.Mine("presets")[id] = list
  ns.Refresh()
end

-- Every trinket you have, to choose from: worn, in your bags, and those of the lists in the bank. { id, state }.
function ns.Trinkets()
  local out, seen = {}, {}
  local function add(itemID, state)
    itemID = Plain(itemID)
    if type(itemID) ~= "number" or seen[itemID] or EquipInfo(itemID) ~= "INVTYPE_TRINKET" then return end
    seen[itemID] = true
    out[#out + 1] = { id = itemID, state = state }
  end
  add(GetInventoryItemID("player", 13), "worn")
  add(GetInventoryItemID("player", 14), "worn")
  if C_Container and C_Container.GetContainerNumSlots then
    for bag = 0, 4 do
      for slot = 1, Plain(C_Container.GetContainerNumSlots(bag)) or 0 do
        add(C_Container.GetContainerItemID(bag, slot), "bags")
      end
    end
  end
  for _, item in ipairs(owned) do
    if item.bank then add(item.id, "bank") end
  end
  return out
end

function ns.ToggleGear(id, itemID)
  local entry = bossOf[id]
  Toggle("presets", id, itemID, ns.Plan(entry.boss, entry.map).gear)
end
function ns.ToggleUse(id, itemID)
  local entry = bossOf[id]
  Toggle("use", id, itemID, ns.Plan(entry.boss, entry.map).use)
end
-- Back to what fits, chosen for you: the gear ("gear"), the consumables ("use"), or both.
function ns.ResetPlan(id, part)
  if part ~= "use" then ns.Mine("presets")[id] = nil end
  if part ~= "gear" then ns.Mine("use")[id] = nil end
  ns.Refresh()
end
function ns.Preset(id) return ns.Mine("presets")[id] or {} end

-------------------------------------------------------------------------------
-- What you do not have: every item of the lists with a bonus, and the armour sets
-------------------------------------------------------------------------------
local catalog
local function Catalog()
  if catalog then return catalog end
  catalog = {}
  for _, list in ipairs({ ns.BIOME_ITEMS, ns.PLACE_ITEMS, ns.KIND_ITEMS, ns.KNOWN_KIND_ITEMS or {}, ns.PLACE_ITEM_AREAS or {} }) do
    for itemID in pairs(list) do catalog[itemID] = true end
  end
  return catalog
end

-- What each class can wear and wield (item subclasses of armour, class 4, and weapons, class 2). Cloth, rings,
-- necks, trinkets and cloaks are for everyone.
local WEAR = {
  WARRIOR = { armor = { 2, 3, 4, 6 }, weapon = { 0, 1, 2, 3, 4, 5, 6, 7, 8, 10, 13, 15, 16, 18 } },
  PALADIN = { armor = { 2, 3, 4, 6, 7 }, weapon = { 0, 1, 4, 5, 6, 7, 8 } },
  HUNTER = { armor = { 2, 3 }, weapon = { 0, 1, 2, 3, 6, 7, 8, 10, 13, 15, 16, 18 } },
  ROGUE = { armor = { 2 }, weapon = { 2, 3, 4, 7, 13, 15, 16, 18 } },
  PRIEST = { armor = {}, weapon = { 4, 10, 15, 19 } },
  SHAMAN = { armor = { 2, 3, 6, 9 }, weapon = { 0, 1, 4, 5, 10, 13, 15 } },
  MAGE = { armor = {}, weapon = { 7, 10, 15, 19 } },
  WARLOCK = { armor = {}, weapon = { 7, 10, 15, 19 } },
  DRUID = { armor = { 2, 8 }, weapon = { 4, 5, 10, 13, 15 } },
}
local wearSets = {}
for class, lists in pairs(WEAR) do wearSets[class] = { [4] = SetOf(lists.armor), [2] = SetOf(lists.weapon) } end

-- The "Classes: ..." line of an item's tooltip (its pattern from the client's own text), false for none.
local classLine = {}
local function ClassesLine(itemID)
  if classLine[itemID] ~= nil then return classLine[itemID] end
  local format = type(ITEM_CLASSES_ALLOWED) == "string" and ITEM_CLASSES_ALLOWED or "Classes: %s"
  local pattern = "^" .. format:gsub("[%(%)%.%+%-%*%?%[%]%^%$]", "%%%0"):gsub("%%s", "(.+)") .. "$"
  if not (C_TooltipInfo and C_TooltipInfo.GetItemByID) then return false end
  local ok, data = pcall(C_TooltipInfo.GetItemByID, itemID)
  data = ok and Plain(data)
  if type(data) ~= "table" or type(data.lines) ~= "table" then return false end
  local found = false
  for _, line in ipairs(data.lines) do
    local text = Plain(line.leftText)
    found = found or (type(text) == "string" and text:match(pattern)) or false
  end
  if not (C_Item and C_Item.IsItemDataCachedByID) or Plain(C_Item.IsItemDataCachedByID(itemID)) then
    classLine[itemID] = found
  end
  return found
end

-- Whether your class would wear an item: not another class's (the tables' class list, or the tooltip's), a weapon
-- it can wield, and armour of its best kind (plate for a warrior from level 40: cloth with a bonus is not for it).
-- Cloth cloaks, rings, necks and trinkets are for everyone.
local BEST_ARMOR = { WARRIOR = { 4, 3 }, PALADIN = { 4, 3 }, HUNTER = { 3, 2 }, SHAMAN = { 3, 2 }, ROGUE = { 2, 2 },
  DRUID = { 2, 2 }, PRIEST = { 1, 1 }, MAGE = { 1, 1 }, WARLOCK = { 1, 1 } } -- from level 40, below it
-- From level 40, the kind below the best counts too for those who raid in it: mail for a warrior, leather for a hunter.
local ALSO_ARMOR = { WARRIOR = 3, PALADIN = 3, HUNTER = 2, SHAMAN = 2 }
function ns.Usable(itemID)
  local name, class = UnitClass("player")
  name, class = Plain(name), Plain(class)
  if not ForClass(itemID) then return false end
  local only = ClassesLine(itemID)
  if only and type(name) == "string" and not HasWord(only:lower(), name:lower()) then return false end
  local loc, itemClass, subclass = EquipInfo(itemID)
  local can = wearSets[class]
  if not (loc and can and can[itemClass]) or loc == "INVTYPE_CLOAK" then return true end
  if itemClass == 4 and (subclass == 0 or subclass == 5) then return true end
  if itemClass == 4 and subclass >= 1 and subclass <= 4 then
    local level = Plain(UnitLevel and UnitLevel("player"))
    local best = BEST_ARMOR[class]
    local young = type(level) == "number" and level < 40
    return best == nil or subclass == best[young and 2 or 1] or (not young and subclass == ALSO_ARMOR[class])
  end
  return can[itemClass][subclass] == true
end

-- The bosses of a raid still alive (or every boss, when all are dead).
local function Alive(mapID)
  local out = {}
  for _, entry in ipairs(ns.Bosses(mapID)) do
    if not entry.dead then out[#out + 1] = entry.boss end
  end
  if #out == 0 then
    for _, boss in ipairs(ns.RAIDS[mapID].bosses) do out[#out + 1] = boss end
  end
  return out
end

-- How many of those an item's bonus works against, in a way your role uses (unless `all`), on the whole of their
-- kind. `placeOf`: each boss's place, worked out once.
local function Helps(itemID, bonus, mapID, alive, placeOf, all)
  local count = 0
  for _, boss in ipairs(alive) do
    placeOf[boss.id] = placeOf[boss.id] or { BossPlace(boss, mapID) }
    local why, what = Fits(bonus, boss, mapID, placeOf[boss.id])
    if why and itemID then
      local info = ns.BonusInfo(itemID, why, what)
      if (info and info.partial) or (not all and ns.ForRole(itemID, why, what) ~= "yes") then why = nil end
    end
    if why then count = count + 1 end
  end
  return count
end

-- Gear that would fit a boss and that you do not have (not even in the bank): { id, why, what, partial, loc, level,
-- helps (how many of the raid's bosses still alive it fits) }. A kind's first, then the highest item level, then the
-- one that helps most. Unless `all`: only what your class would wear and your role would use, and nothing more than
-- 10 item levels below your own level (the level-20 version of a trinket at 60). One of each name.
ns.OUTLEVELED = 10
function ns.Missing(boss, mapID, all, placeOf)
  placeOf = placeOf or {}
  local mine = {}
  for _, item in ipairs(owned) do mine[item.id] = true end
  local yours = Plain(UnitLevel and UnitLevel("player"))
  yours = type(yours) == "number" and yours or 0
  local alive = Alive(mapID)
  local wornTrinkets = WornTrinketLevel()
  local out = {}
  for itemID in pairs(Catalog()) do
    if not mine[itemID] and Count(itemID, true) == 0 then
      local bonus = Bonus(itemID)
      placeOf[boss.id] = placeOf[boss.id] or { BossPlace(boss, mapID) }
      local why, what = Fits(bonus, boss, mapID, placeOf[boss.id])
      local loc = EquipInfo(itemID)
      local match = why and ns.ForRole(itemID, why, what)
      if why and loc and (all or (ns.Usable(itemID) and match ~= "no")) then
        local name, _, level = ns.ItemInfo(itemID)
        local bar = yours - ns.OUTLEVELED
        if loc == "INVTYPE_TRINKET" and wornTrinkets then bar = math.max(bar, wornTrinkets - ns.TRINKET_GAP) end
        if all or not level or level >= bar then
          local info = ns.BonusInfo(itemID, why, what)
          local priority, passive, value = ns.Worth(info)
          out[#out + 1] = { id = itemID, why = why, what = what, loc = loc, level = level or 0, name = name, match = match,
            partial = info and info.partial or nil, priority = priority, passive = passive, value = value,
            helps = Helps(itemID, bonus, mapID, alive, placeOf, all) }
        end
      end
    end
  end
  table.sort(out, function(a, b) -- as your gear: what your role cares for most, then the biggest
    if Unsure(a) ~= Unsure(b) then return Unsure(a) < Unsure(b) end
    if a.priority ~= b.priority then return a.priority < b.priority end
    if Rank(a) ~= Rank(b) then return Rank(a) < Rank(b) end
    if a.passive ~= b.passive then return a.passive < b.passive end
    if a.value ~= b.value then return a.value > b.value end
    if a.helps ~= b.helps then return a.helps > b.helps end
    if a.level ~= b.level then return a.level > b.level end
    return a.id > b.id -- of two IDs for one item, the newer
  end)
  local named, kept = {}, {}
  for _, item in ipairs(out) do
    if not (item.name and named[item.name]) then
      kept[#kept + 1] = item
      if item.name then named[item.name] = true end
    end
  end
  return kept
end

-- Armour sets whose bonus fits a boss: { set, why, what, have (pieces you have, the bank's too), helps }. Not those
-- you wear enough of (their pieces are your gear then). Unless `all`: only those your class would wear, every piece.
function ns.SetsFor(boss, mapID, all)
  local out, placeOf = {}, {}
  local alive = Alive(mapID)
  for _, set in ipairs(ns.SETS) do
    local bonus = { biomes = SetOf(set.biomes), kinds = SetOf(set.kinds), places = {}, areas = {} }
    local why, what = Fits(bonus, boss, mapID)
    local wearable = true
    for _, itemID in ipairs(set.pieces) do wearable = wearable and (all or ns.Usable(itemID)) end
    if why and (wornPieces[set] or 0) < set.need and wearable then
      local have = 0
      for _, itemID in ipairs(set.pieces) do have = have + (Count(itemID, true) > 0 and 1 or 0) end
      out[#out + 1] = { set = set, why = why, what = what, have = have, helps = Helps(nil, bonus, mapID, alive, placeOf, all) }
    end
  end
  table.sort(out, function(a, b)
    if RANK[a.why] ~= RANK[b.why] then return RANK[a.why] < RANK[b.why] end
    return a.set.name < b.set.name
  end)
  return out
end

-- For a whole raid, what its bosses still alive need: the gear and consumables of their plans ({ id, bosses, state,
-- count }), and what you lack that would help the most of them ({ id, why, what, loc, level, helps }).
function ns.Packing(mapID, all)
  local gear, use, gearAt, useAt = {}, {}, {}, {}
  local alive = Alive(mapID)
  for _, boss in ipairs(alive) do
    local plan = ns.Plan(boss, mapID)
    for _, item in ipairs(plan.gear) do
      if not gearAt[item.id] then
        gearAt[item.id] = { id = item.id, bosses = 0, state = item.state, loc = item.loc, names = {} }
        gear[#gear + 1] = gearAt[item.id]
      end
      gearAt[item.id].bosses = gearAt[item.id].bosses + 1
      table.insert(gearAt[item.id].names, boss.shown or boss.name)
    end
    for _, item in ipairs(plan.use) do
      if not useAt[item.id] then
        useAt[item.id] = { id = item.id, bosses = 0, state = item.state, count = item.count, names = {},
          one = OnlyOne(item.id) }
        use[#use + 1] = useAt[item.id]
      end
      useAt[item.id].bosses = useAt[item.id].bosses + 1
      table.insert(useAt[item.id].names, boss.shown or boss.name)
    end
  end
  -- How many you need: one a boss; a coating lasts an hour, one for each weapon does the raid; a flask
  -- survives death.
  for _, item in ipairs(use) do
    item.need = item.one == "weapon" and (ns.DualWield() and 2 or 1) or item.one == "flask" and 1 or item.bosses
  end
  local function byBosses(a, b)
    if a.bosses ~= b.bosses then return a.bosses > b.bosses end
    return a.id < b.id
  end
  table.sort(gear, byBosses)
  table.sort(use, byBosses)
  -- What you lack: the best of each boss's wish list, by how many bosses it helps.
  local wish, seenWish, placeOf = {}, {}, {}
  for _, boss in ipairs(alive) do
    for _, item in ipairs(ns.Missing(boss, mapID, all, placeOf)) do
      if not seenWish[item.id] then
        seenWish[item.id] = true
        wish[#wish + 1] = item
      end
    end
  end
  table.sort(wish, function(a, b)
    if a.helps ~= b.helps then return a.helps > b.helps end
    if Rank(a) ~= Rank(b) then return Rank(a) < Rank(b) end
    if a.level ~= b.level then return a.level > b.level end
    return a.id < b.id
  end)
  -- Consumables for your class that fit a boss still alive and that you have none of: what to buy.
  local buy, seenBuy = {}, {}
  for _, boss in ipairs(alive) do
    for _, item in ipairs(ns.ConsumablesFor(boss)) do
      if not item.permanent and item.state == "missing" and not seenBuy[item.id] then
        seenBuy[item.id] = true
        buy[#buy + 1] = item
      end
    end
  end
  -- Armour sets that would help, by how many bosses.
  local sets, seenSet = {}, {}
  for _, boss in ipairs(alive) do
    for _, entry in ipairs(ns.SetsFor(boss, mapID, all)) do
      if not seenSet[entry.set] then
        seenSet[entry.set] = true
        sets[#sets + 1] = entry
      end
    end
  end
  table.sort(sets, function(a, b)
    if a.helps ~= b.helps then return a.helps > b.helps end
    return a.set.name < b.set.name
  end)
  return { gear = gear, use = use, wish = wish, sets = sets, buy = buy, bosses = #alive }
end

-------------------------------------------------------------------------------
-- Your gear
-------------------------------------------------------------------------------
local function ReadWorn()
  wornPieces = {}
  for slotID = 1, 19 do
    local set = setOfItem[Plain(GetInventoryItemID("player", slotID))]
    if set then wornPieces[set] = (wornPieces[set] or 0) + 1 end
  end
end

local WORN_ORDER = { 13, 14, 1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 15, 16, 17, 18 }
local function ReadOwned()
  local list, seenID = {}, {}
  local function add(itemID, worn)
    itemID = Plain(itemID)
    if type(itemID) == "number" and not seenID[itemID] and EquipInfo(itemID) and Bonus(itemID) then
      seenID[itemID] = true
      list[#list + 1] = { id = itemID, worn = worn, loc = EquipInfo(itemID) }
    end
  end
  for _, slotID in ipairs(WORN_ORDER) do add(GetInventoryItemID("player", slotID), true) end
  if C_Container and C_Container.GetContainerNumSlots then
    for bag = 0, 4 do
      for slot = 1, Plain(C_Container.GetContainerNumSlots(bag)) or 0 do
        add(C_Container.GetContainerItemID(bag, slot), false)
      end
    end
  end
  -- The lists' items in your bank: the client counts them once you have been there.
  for itemID in pairs(Catalog()) do
    if not seenID[itemID] and Count(itemID, true) > Count(itemID) and EquipInfo(itemID) and Bonus(itemID) then
      seenID[itemID] = true
      list[#list + 1] = { id = itemID, worn = false, bank = true, loc = EquipInfo(itemID) }
    end
  end
  owned = list
  local kinds, biomes = {}, {}
  for _, item in ipairs(list) do
    local bonus = Bonus(item.id)
    for kind in pairs(bonus.kinds) do
      local info = ns.BonusInfo(item.id, "kind", kind)
      if not (info and info.partial) and ns.ForRole(item.id, "kind", kind) == "yes" then kinds[kind] = true end
    end
    for biome in pairs(bonus.biomes) do
      if ns.ForRole(item.id, "biome", biome) == "yes" then biomes[biome] = true end
    end
  end
  for itemID, list2 in pairs(ns.KIND_CONSUMABLES or {}) do
    if Count(itemID) > 0 and ForYou(itemID) then
      for _, kind in ipairs(list2) do kinds[kind] = true end
    end
  end
  covered = { kinds = kinds, biomes = biomes }
end

-------------------------------------------------------------------------------
-- What a bonus is worth, and to whom: read from the line of the item's tooltip that names why it counts here.
-- English text only: on another client the size is not shown, and every item counts for every role.
-------------------------------------------------------------------------------
-- Roles: what you play. A bonus is for the roles of the stat it raises.
ns.ROLES = { "physical", "spells", "healer", "tank" }
ns.ROLE_NAMES = { physical = "Physical damage", spells = "Spell damage", healer = "Healer", tank = "Tank" }
local DEFAULT_ROLE = { WARRIOR = "physical", ROGUE = "physical", HUNTER = "physical", MAGE = "spells", WARLOCK = "spells",
  PALADIN = "healer", PRIEST = "healer", SHAMAN = "healer", DRUID = "healer" } -- what most of each class raid as
-- What each role takes: the roles of a bonus that count for it.
local TAKES = { physical = { physical = true, dps = true }, spells = { spells = true, dps = true },
  healer = { healer = true }, tank = { tank = true, physical = true } }

local function CharacterKey()
  local name, realm = UnitName("player")
  name, realm = Plain(name), Plain(realm)
  if type(name) ~= "string" then return nil end
  return name .. "-" .. (type(realm) == "string" and realm ~= "" and realm or (Plain(GetRealmName and GetRealmName()) or ""))
end

-- This character's plans: `field` "presets" or "use", one table per character. Plans saved for the whole account
-- (before 2.2) become those of the first character to log in.
function ns.Mine(field)
  if not db then return {} end
  local key = CharacterKey() or "?"
  local all = db[field]
  local mine = all[key]
  if type(mine) ~= "table" then
    mine = {}
    all[key] = mine
  end
  for id, list in pairs(all) do
    if type(id) == "number" then
      if mine[id] == nil then mine[id] = list end
      all[id] = nil
    end
  end
  return mine
end

-- Whether you set your role for this character (else the window asks, with a "?").
function ns.RoleSet()
  local key = CharacterKey()
  return db ~= nil and key ~= nil and ns.ROLE_NAMES[db.roles[key]] ~= nil
end

-- Your role: as you set it in the window for this character, else your class's usual one.
function ns.Role()
  local key = CharacterKey()
  local set = db and key and db.roles[key]
  if set and ns.ROLE_NAMES[set] then return set end
  local _, class = UnitClass("player")
  return DEFAULT_ROLE[Plain(class)] or "physical"
end
function ns.SetRole(role)
  local key = CharacterKey()
  if db and key and ns.ROLE_NAMES[role] then db.roles[key] = role end
  ns.Refresh()
end

-- stat word, short name, roles ("dps": either damage role; nil: from the rest of the sentence)
local STATS = {
  { "attack power", "AP", "physical" }, { "strength", "Str", "physical" }, { "agility", "Agi", "physical" },
  { "spell damage", "SP", "spells" }, { "spells and effects", "SP", "spells" }, { "damage and healing", "SP", "spells healer" },
  { "healing", "healing", "healer" }, { "intellect", "Int", "spells healer" }, { "spirit", "Spi", "spells healer" },
  { "mana per 5", "mp5", "spells healer" }, { "mana every 5", "mp5", "spells healer" },
  { "mana", "mana", "spells healer" }, { "all attributes", "stats", "physical spells healer tank" },
  { "all stats", "stats", "physical spells healer tank" }, { "critical", "crit" }, { "chance to hit", "hit" },
  { "hit chance", "hit" }, { "haste", "haste" }, { "reduced chance to be dodged", "expertise", "physical" },
  { "block", "block", "tank" }, { "defense", "defense", "tank" }, { "dodge", "dodge", "tank" },
  { "parry", "parry", "tank" }, { "armor", "armor", "tank" }, { "stamina", "Sta", "tank" }, { "health", "health", "tank" },
  { "movement speed", "run speed", "utility" }, { "run speed", "run speed", "utility" },
  { "attack speed", "attack speed", "dps" }, { "casting speed", "cast speed", "spells healer" },
  { "damage", "dmg" },
}
local function RolesOf(spec, sentence, line)
  local out = {}
  if spec then
    for role in spec:gmatch("%a+") do out[role] = true end
    return out
  end
  if line:find("when struck", 1, true) or line:find("absorb", 1, true) then out.tank = true
  elseif sentence:find("spell", 1, true) or line:find("harmful spell", 1, true) or line:find("spellcast", 1, true) then
    out.spells = true
  elseif line:find("chance on hit", 1, true) or line:find("melee", 1, true) or line:find("ranged", 1, true)
    or line:find("attacks", 1, true) or line:find("extra attack", 1, true) then
    out.physical = true
  else out.dps = true end
  return out
end

-- Bonuses for no role: what does not help a fight's damage, healing or survival.
local NO_ROLE = { "resistance", "resistances", "spell penetration", "experience", "reputation", "charm", "charms",
  "root", "roots", "fishing" }
local function ForNoRole(sentence, line)
  if line:find("only works against", 1, true) or line:find("spell pierc", 1, true) then return true end
  for _, word in ipairs(NO_ROLE) do
    if HasWord(sentence, word) then return true end
  end
  return false
end

-- What a bonus is worth to your role: the stats it cares for most first (1), then always on before used or by chance,
-- then the bigger. A bonus not read or not understood last (9).
local PRIORITY = {
  physical = { AP = 1, Str = 1, Agi = 1, stats = 2, crit = 2, hit = 2, haste = 2, expertise = 2, ["attack speed"] = 2, dmg = 3, chance = 3 },
  spells = { SP = 1, stats = 2, crit = 2, hit = 2, haste = 2, ["cast speed"] = 2, Int = 3, dmg = 3, chance = 3, Spi = 4, mana = 4,
    mp5 = 4 },
  healer = { healing = 1, mp5 = 2, mana = 2, Int = 2, ["cast speed"] = 2, haste = 2, stats = 2, Spi = 3, SP = 3, crit = 3 },
  tank = { armor = 1, defense = 1, health = 1, Sta = 1, dodge = 1, parry = 1, block = 1, stats = 1, AP = 2, Str = 2,
    Agi = 2, hit = 2, chance = 2 },
}
function ns.Worth(info)
  if not (info and info.stat) then return 9, 1, 0 end
  return (PRIORITY[ns.Role()] or {})[info.stat] or 5, (info.use or info.proc) and 1 or 0, info.value or 0
end

-- The sentences of a line ("1.0%." does not end one).
local function Sentences(line)
  local out = {}
  for sentence in (line .. " "):gmatch("(.-%.)%s") do out[#out + 1] = sentence end
  local rest = line:match("[^%.]*$")
  if rest and rest:find("%a") and not line:find("%.%s*$") then out[#out + 1] = rest end
  if #out == 0 then out[1] = line end
  return out
end

-- A number tied to a stat in a sentence: "attack power by 300", "by up to 29", "+14 attack power", "2% block".
local function Anchored(sentence, word)
  local w = word:gsub("%-", "%%-")
  for _, pattern in ipairs({ w .. "[^%d]-by up to (%d+%.?%d*)(%%?)", w .. "[^%d]-by (%d+%.?%d*)(%%?)",
    "%+(%d+%.?%d*)(%%?) " .. w, "(%d+%.?%d*)(%%?) " .. w }) do
    local number, percent = sentence:match(pattern)
    if number then return tonumber(number), percent end
  end
end

-- Whether a kind named in a sentence is only some of it: "Earth Elementals", "Mountain Giants".
local OPEN = { ["to"] = true, ["against"] = true, ["vs"] = true, ["versus"] = true, ["fighting"] = true,
  ["attacking"] = true, ["slaying"] = true, ["and"] = true, ["or"] = true, ["all"] = true, ["the"] = true,
  ["an"] = true, ["a"] = true, ["of"] = true }
local function Partly(sentence, kind)
  for _, word in ipairs(ns.KIND_WORDS[kind] or {}) do
    local at = sentence:find("%f[%a]" .. word:gsub("%-", "%%-") .. "%f[%A]")
    if at then
      local before = sentence:sub(1, at - 1):match("([%a%-]+)[%s,]*$")
      if before and not OPEN[before] then return true end
      return false
    end
  end
  return false
end

-- Whether a sentence names why an item counts: its kind, its biome, its place (`why`, `what` as Fits gives them).
local function Mentions(text, bonus, itemID, why, what)
  for kind in pairs(bonus.kinds) do
    if not why or (why == "kind" and what == kind) then
      for _, word in ipairs(ns.KIND_WORDS[kind] or {}) do if HasWord(text, word) then return true end end
    end
  end
  for biome in pairs(bonus.biomes) do
    if not why or (why == "biome" and what == biome) then
      for _, word in ipairs(ns.BIOME_WORDS[biome] or {}) do if HasWord(text, word) then return true end end
      for _, phrase in ipairs(ns.BIOME_PHRASES[biome] or {}) do if text:find(phrase, 1, true) then return true end end
    end
  end
  if not why or why == "place" then
    for _, place in ipairs(ns.PLACE_ITEMS[itemID] or {}) do
      if text:find(place:lower(), 1, true) then return true end
    end
    for areaID in pairs(bonus.areas) do
      local name = AreaName(areaID)
      if name and text:find(name:lower(), 1, true) then return true end
    end
  end
  return false
end

-- Read one line: { text = "+42 AP", roles = { physical = true }, use, proc, partial } or nil.
local function ReadLine(line, bonus, itemID, why, what)
  local sentences = Sentences(line)
  local target
  for index, sentence in ipairs(sentences) do
    if not target and Mentions(sentence, bonus, itemID, why, what) then target = index end
  end
  if not target then return nil end
  local here = sentences[target]
  local use = line:find("^use:") ~= nil
  local info = { use = use, proc = not use and (line:find("chance on", 1, true) ~= nil or line:find("chance when", 1, true)
    ~= nil or line:find("a chance", 1, true) ~= nil or line:find("%d+%% chance") ~= nil) }
  if why == "kind" then info.partial = Partly(here, what) end
  if ForNoRole(here, line) then
    info.roles = {}
    return info
  end
  if here:find("halved", 1, true) then return nil end
  local factor = here:find("doubled", 1, true) and 2 or here:find("tripled", 1, true) and 3 or 1
  -- A chance made bigger ("This chance is doubled"): the chance, not what it does.
  if factor > 1 and here:find("chance", 1, true) and not here:find("%d") then
    info.text, info.value, info.times, info.stat = "x" .. factor .. " chance", factor, true, "chance"
    info.roles = RolesOf(nil, here, line)
    return info
  end
  local likely = here:match("(%d+) times as likely") or (here:find("twice as often", 1, true) and "2")
  if likely then
    info.text, info.value, info.times, info.stat = "x" .. likely .. " chance", tonumber(likely), true, "chance"
    info.roles = RolesOf(nil, here, line)
    return info
  end
  -- "Damage is tripled against Undead": a multiplier on what the item does.
  if factor > 1 and here:find("damage is", 1, true) and not here:find("%d") then
    info.text, info.value, info.times, info.stat = "x" .. factor .. " dmg", factor, true, "dmg"
    info.roles = RolesOf(nil, here, line)
    return info
  end
  -- "6 additional damage against Elementals", "2 additional points of damage to Beasts".
  local extra = here:match("(%d+) additional")
  if extra and here:find("damage", 1, true) then
    info.text, info.value, info.stat = "+" .. extra .. " dmg", tonumber(extra), "dmg"
    info.roles = RolesOf(nil, here, line)
    return info
  end
  -- A multiplier on what the item does: "deals 3 times as much damage".
  local times, after = here:match("(%d+) times as much (%a+)")
  if times then
    local stat
    for _, entry in ipairs(STATS) do
      if not stat and (after == entry[1] or after:find(entry[1], 1, true)) then stat = entry end
    end
    if not stat then
      for _, entry in ipairs(STATS) do if not stat and line:find(entry[1], 1, true) then stat = entry end end
    end
    info.text, info.value, info.times = "x" .. times .. (stat and (" " .. stat[2]) or ""), tonumber(times), true
    info.stat = stat and stat[2] or "dmg"
    info.roles = RolesOf(stat and stat[3], here, line)
    return info
  end
  -- The number and its stat: in this sentence, or in the one before when this one only multiplies it ("This
  -- effect is tripled in Forest areas").
  local base = (factor > 1 and not here:find("%d") and target > 1) and sentences[target - 1] or here
  local heal, damage = base:match("healing done by up to (%d+) and damage done by up to (%d+)")
  if heal then
    local role = ns.Role()
    if role == "healer" then
      info.value, info.stat = tonumber(heal) * factor, "healing"
      info.text, info.roles = ("+%g healing"):format(info.value), { healer = true, spells = true }
    else
      info.value, info.stat = tonumber(damage) * factor, "SP"
      info.text, info.roles = ("+%g SP"):format(info.value), { spells = true, healer = true }
    end
    return info
  end
  -- The stat your role cares for first, when a sentence raises two (Holy Mightstone: attack power and spells).
  local takes = TAKES[ns.Role()] or {}
  local best
  for pass = 1, 2 do
    for _, entry in ipairs(STATS) do
      if not best then
        local roles = RolesOf(entry[3], base, line)
        local mine = false
        for role in pairs(roles) do mine = mine or takes[role] == true end
        if pass == 2 or mine then
          local number, percent = Anchored(base, entry[1])
          if number then best = { entry, number, percent, roles } end
        end
      end
    end
  end
  if not best then
    local number, percent = here:match("gain (%d+%.?%d*)(%%?)")
    if not number then return nil end
    best = { { "", "" }, tonumber(number), percent, { dps = true } }
    for _, entry in ipairs(STATS) do
      if best[1][1] == "" and here:find(entry[1], 1, true) then best[1], best[4] = entry, RolesOf(entry[3], here, line) end
    end
  end
  info.value, info.percent = best[2] * factor, best[3] == "%" or nil
  info.stat = best[1][2] ~= "" and best[1][2] or nil
  -- Spell damage and healing: healing, for a healer.
  if info.stat == "SP" and best[1][1] == "damage and healing" and ns.Role() == "healer" then info.stat = "healing" end
  info.text = ("+%g%s"):format(info.value, best[3]) .. (info.stat and (" " .. info.stat) or "")
  info.roles = best[4]
  return info
end

local bonusInfo = {}
-- What an item's bonus does for why it counts here: { text, value, percent, times, roles, use, proc, partial }, or
-- nil where it says nothing short; and whether its text was read at all (false: not yet, or not this client).
function ns.BonusInfo(itemID, why, what)
  local key = itemID .. ":" .. tostring(why) .. ":" .. tostring(what) .. ":" .. ns.Role()
  if bonusInfo[key] ~= nil then return bonusInfo[key] or nil, true end
  local bonus = Bonus(itemID)
  if not (bonus and C_TooltipInfo and C_TooltipInfo.GetItemByID) then return nil, false end
  local ok, data = pcall(C_TooltipInfo.GetItemByID, itemID)
  data = ok and Plain(data)
  if type(data) ~= "table" or type(data.lines) ~= "table" then return nil, false end
  -- Read only when the client has the whole item and shows every line: a part read in a fight, or while the item
  -- loads, is not remembered as "not understood" (it is read again when it comes).
  local whole = not (C_Item and C_Item.IsItemDataCachedByID) or Plain(C_Item.IsItemDataCachedByID(itemID))
  for _, line in ipairs(data.lines) do
    if issecretvalue and issecretvalue(line.leftText) then whole = false end
  end
  if not whole then
    waiting[itemID] = true
    if C_Item and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(itemID) end
    return nil, false
  end
  -- The first line that says it, or a later one for your role (attack power on one line, spell damage on the next).
  local found, yours
  local takes = TAKES[ns.Role()] or {}
  for _, line in ipairs(data.lines) do
    local text = Plain(line.leftText)
    text = type(text) == "string" and text:lower() or ""
    if not yours and Mentions(text, bonus, itemID, why, what) then
      local info = ReadLine(text, bonus, itemID, why, what)
      for role in pairs(info and info.roles or {}) do yours = yours or takes[role] end
      found = yours and info or found or info
    end
  end
  bonusInfo[key] = found or false
  return found, true
end
-- "+42 AP", with " use" or " proc" unless `plain` (a consumable is always used).
function ns.BonusText(itemID, why, what, plain)
  local info = ns.BonusInfo(itemID, why, what)
  if not (info and info.text) then return nil end
  return info.text .. ((not plain and (info.use and " use" or info.proc and " proc")) or "")
end

-- Whether a bonus is for your role: "yes", "no" (another role's, or none's: run speed, resistances), or "unknown"
-- (its text read but not understood). A bonus not read yet counts as "yes" until it is: the window is drawn again
-- when the item's text comes.
function ns.ForRole(itemID, why, what)
  local info, read = ns.BonusInfo(itemID, why, what)
  if not read then return "yes" end
  if not (info and info.roles) then return "unknown" end
  local takes = TAKES[ns.Role()] or {}
  for role in pairs(info.roles) do
    if takes[role] then return "yes" end
  end
  return "no"
end

-- Name, quality, item level, link and how it binds (2: when equipped, so it can be bought), as the client has
-- them. An item it does not have yet is asked for; the window is drawn again when it comes.
function ns.ItemInfo(itemID)
  local name, link, quality, level, bind
  local info = (C_Item and C_Item.GetItemInfo) or GetItemInfo
  if info then
    local values = { pcall(info, itemID) }
    if values[1] then
      name, link, quality, level, bind = Plain(values[2]), Plain(values[3]), Plain(values[4]), Plain(values[5]),
        Plain(values[15])
    end
  end
  if type(name) ~= "string" then
    name = C_Item and C_Item.GetItemNameByID and Plain(C_Item.GetItemNameByID(itemID))
    if C_Item and C_Item.RequestLoadItemDataByID then
      waiting[itemID] = true
      C_Item.RequestLoadItemDataByID(itemID)
    end
  end
  return type(name) == "string" and name or nil, type(quality) == "number" and quality or nil,
    type(level) == "number" and level or nil, type(link) == "string" and link or nil,
    type(bind) == "number" and bind or nil
end

-------------------------------------------------------------------------------
-- The mark: an edge in green on a black backing one pixel wider, inside the icon. Without the backing a mark
-- in the colour of the icon under it cannot be seen (seen in game, 2026-12-05).
-------------------------------------------------------------------------------
local function MarkOf(button)
  local mark = button[MARK_KEY]
  if mark then return mark end
  -- A button that casts is the game's to guard in combat: leave it until after (the end of combat marks
  -- everything again).
  if button.IsProtected and button:IsProtected() and InCombatLockdown and InCombatLockdown() then return nil end
  mark = CreateFrame("Frame", nil, button)
  mark:SetAllPoints(button)
  mark:SetFrameLevel(button:GetFrameLevel() + 6) -- over the cooldown swipe
  -- Sublevel 0: black, 4 pixels wide, at the icon's edge. Sublevel 1: green, 2 pixels, one pixel in.
  for sublevel, look in pairs({ [0] = { 0, 4, { 0, 0, 0 } }, [1] = { 1, 2, ns.GREEN } }) do
    local inset, thick, color = look[1], look[2], look[3]
    local function strip(from, to, fromX, fromY, toX, toY, width, height)
      local texture = mark:CreateTexture(nil, "OVERLAY", nil, sublevel)
      texture:SetColorTexture(color[1], color[2], color[3], 1)
      texture:SetPoint(from, mark, from, fromX, fromY)
      texture:SetPoint(to, mark, to, toX, toY)
      if width then texture:SetWidth(width) else texture:SetHeight(height) end
    end
    strip("TOPLEFT", "TOPRIGHT", inset, -inset, -inset, -inset, nil, thick)
    strip("BOTTOMLEFT", "BOTTOMRIGHT", inset, inset, -inset, inset, nil, thick)
    strip("TOPLEFT", "BOTTOMLEFT", inset, -inset, inset, inset, thick, nil)
    strip("TOPRIGHT", "BOTTOMRIGHT", -inset, -inset, -inset, inset, thick, nil)
  end
  mark:Hide()
  button[MARK_KEY] = mark
  return mark
end

local function SetMark(button, on)
  if not on and not button[MARK_KEY] then return end
  local mark = MarkOf(button)
  if mark then mark:SetShown(on and true or false) end
end

-- true: the item's bonus is active (here, or against the boss the marks are for). false: not now. nil: none.
local function Works(itemID)
  local bonus = Bonus(itemID)
  if not bonus then return nil end
  if WorksHere(bonus) then return true end
  if focus then
    for _, kind in ipairs(focus.kinds or {}) do
      if bonus.kinds[kind] then return true end
    end
  end
  return false
end
ns.Works = Works

-- A list of Forever Trinket Menu: its buttons each hold the item they show.
local function MarkList(frame)
  if type(frame) ~= "table" or type(frame.buttons) ~= "table" then return end
  for _, button in ipairs(frame.buttons) do
    local item = button:IsShown() and button.item
    SetMark(button, type(item) == "table" and Works(item.id) == true)
  end
end

-- The bar: one button per equipment slot, showing what you wear there. These buttons get their mark made
-- ahead of need, so that it can come on in combat.
local function MarkSlots(buttons)
  if type(buttons) ~= "table" then return end
  for slotID, button in pairs(buttons) do
    MarkOf(button)
    SetMark(button, Works(GetInventoryItemID("player", slotID)) == true)
  end
end

local function MarkAll()
  local menu = _G[MENU]
  if type(menu) ~= "table" then return end
  MarkSlots(menu.slotButtons)
  MarkSlots(type(menu.gearFrame) == "table" and menu.gearFrame.buttons or nil)
  MarkList(menu.itemMenu)
  MarkList(menu.pinned)
  MarkList(menu.pinnedGear)
end

-- Forever Trinket Menu redraws a list by calling one of these on itself: running after each keeps the marks
-- right without touching its files.
local hooked = false
local function HookMenu()
  local menu = _G[MENU]
  if hooked or type(menu) ~= "table" then return end
  hooked = true
  local function after(method, fn)
    if type(menu[method]) == "function" then hooksecurefunc(menu, method, fn) end
  end
  after("ShowItemMenu", function() MarkList(menu.itemMenu) end)
  after("RefreshPinned", function() MarkList(menu.pinned) end)
  after("RefreshPinnedGear", function() MarkList(menu.pinnedGear) end)
end

-- Everything again: where you are, the raid, your gear, every mark, and whoever listens.
local soon = false
local WatchCoatings, CardSoon -- below: they need RefreshSoon
local function Refresh()
  if not db then return end
  soon = false
  HookMenu()
  ReadWorn()
  ReadPlace()
  ReadRaid()
  ReadOwned()
  WatchCoatings()
  local first = raid and ns.Upcoming(raid)[1]
  focus = first and first.boss or nil
  MarkAll()
  for _, listener in ipairs(ns.listeners) do listener() end
end
ns.Refresh = Refresh

-- Once, a moment from now: the window asks for many items at once, and each arrives on its own; buffs change
-- often in a fight.
local function RefreshSoon(delay)
  if soon then return end
  if not (C_Timer and C_Timer.After) then return Refresh() end
  soon = true
  C_Timer.After(delay or 0.2, function() if soon then Refresh() end end)
end

local cardSoon = false
function CardSoon()
  if cardSoon or not ns.UpdateCard then return end
  if not (C_Timer and C_Timer.After) then return ns.UpdateCard() end
  cardSoon = true
  C_Timer.After(1, function() cardSoon = false ; ns.UpdateCard() end)
end

-- An oil or stone wears off without an event of its own: look again when it should have.
local wearsOff
function WatchCoatings()
  if not (GetWeaponEnchantInfo and C_Timer and C_Timer.NewTimer) then return end
  local ok, main, mainLeft, _, _, off, offLeft = pcall(GetWeaponEnchantInfo)
  if not ok then return end
  local left
  for _, pair in ipairs({ { main, mainLeft }, { off, offLeft } }) do
    local has, ms = Plain(pair[1]), Plain(pair[2])
    if has and type(ms) == "number" and ms > 0 then left = math.min(left or ms, ms) end
  end
  if wearsOff then wearsOff:Cancel() end
  wearsOff = left and C_Timer.NewTimer(left / 1000 + 0.5, function() RefreshSoon() end) or nil
end

function ns.DB() return db end
function ns.Active() return active end

-------------------------------------------------------------------------------
-- Tooltips
-------------------------------------------------------------------------------
local function TooltipLine(tooltip, data)
  if not db or type(data) ~= "table" or not tooltip or not tooltip.AddLine then return end
  local color = ns.GREEN
  local function line(on, text)
    if on then tooltip:AddLine(text, color[1], color[2], color[3], true) else tooltip:AddLine(text, 0.6, 0.6, 0.6, true) end
  end
  local itemID = Plain(data.id)
  local set = setOfItem[itemID]
  if set and (wornPieces[set] or 0) < set.need then
    line(false, ("%s: its bonus needs %d pieces worn"):format(set.name, set.need))
  end
  local bonus = Bonus(itemID)
  if not bonus then return end
  local here = WorksHere(bonus)
  if here ~= nil then
    local where = Names(bonus.biomes, ns.BIOME_NAMES)
    if where == "" then
      local list = {}
      for _, place in ipairs(ns.PLACE_ITEMS[itemID] or set and set.places or {}) do list[#list + 1] = place end
      where = table.concat(list, ", ")
    end
    line(here, "Biome bonus " .. (here and "active" or "not active") .. " here" .. (where ~= "" and " (" .. where .. ")" or ""))
  end
  if next(bonus.kinds) then
    local against = "Bonus against " .. Names(bonus.kinds, ns.KIND_NAMES)
    local hit = focus and Fits(bonus, focus, raid) == "kind"
    line(hit, against .. (hit and (": " .. (focus.shown or focus.name) .. " is next") or ""))
  end
end

local function HookTooltips()
  if not (TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType) then
    return
  end
  TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, data)
    pcall(TooltipLine, tooltip, data) -- a tooltip must never break because of this line
  end)
end

-------------------------------------------------------------------------------
-- /biome
-------------------------------------------------------------------------------
function ns.ItemName(itemID)
  local name = C_Item and C_Item.GetItemNameByID and Plain(C_Item.GetItemNameByID(itemID))
  return type(name) == "string" and name or ("item " .. itemID)
end

-- Where you are, its biomes, and in a raid the bosses next (nil outside one): for /biome where and the minimap
-- button.
function ns.Summary()
  local here = {}
  for _, name in pairs(places) do here[#here + 1] = name end
  table.sort(here)
  local biomes = Names(active, ns.BIOME_NAMES)
  local coming
  if raid then
    local names = {}
    for _, entry in ipairs(ns.Upcoming(raid)) do
      if #names < 3 then names[#names + 1] = entry.boss.shown or entry.boss.name end
    end
    coming = ns.RAIDS[raid].name .. ", next: " .. (#names > 0 and table.concat(names, ", ") or "nobody left")
  end
  return #here > 0 and table.concat(here, " / ") or "a place with no name",
    biomes ~= "" and biomes or "none known for this place", coming
end

-- /biome where: what the addon sees, for checking it and for the docs.
local function Where()
  Refresh()
  local here, biomes, coming = ns.Summary()
  print(ns.TITLE .. "you are in " .. here)
  print("  biomes: " .. biomes)
  if coming then print("  " .. coming) end
  local any = false
  for id, seen in pairs(db.seen) do
    local entry = bossOf[id]
    if entry and type(seen) == "table" then
      any = true
      print(("  pulled %s in: %s"):format(entry.boss.name, tostring(seen.sub)))
    end
  end
  if not any and raid then print("  no pull seen yet: each boss's subzone is noted when its fight starts") end
  for _, item in ipairs(owned) do
    local works = Works(item.id)
    print(("  %s %s"):format(works and "|cff40ff66active|r" or "|cff999999not now|r", ns.ItemName(item.id)))
  end
  if type(_G[MENU]) ~= "table" then print("  Forever Trinket Menu is not loaded: tooltips and the raid card only") end
end

SLASH_BIOMETRINKETS1 = "/biome"
SLASH_BIOMETRINKETS2 = "/biometrinkets"
SlashCmdList.BIOMETRINKETS = function(message)
  local command = (message or ""):lower():match("^%s*(%S*)")
  if command == "where" then
    Where()
  elseif command == "" or command == "config" or command == "options" then
    if ns.Open then ns.Open() end
  elseif command == "minimap" then
    db.minimap.hide = not db.minimap.hide
    print(ns.TITLE .. "minimap button " .. (db.minimap.hide and "hidden" or "shown"))
    Refresh() -- the button and the window follow
  else
    print(ns.TITLE .. "/biome: the window (trinkets per boss, the raid card). /biome where: what the addon sees."
      .. " /biome minimap: the minimap button on or off.")
  end
end

-------------------------------------------------------------------------------
-- Events
-------------------------------------------------------------------------------
local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:SetScript("OnEvent", function(self, event, arg1, ...)
  if event == "ADDON_LOADED" then
    if arg1 ~= ADDON then return end
    BiomeTrinketsDB = type(BiomeTrinketsDB) == "table" and BiomeTrinketsDB or {}
    db = BiomeTrinketsDB
    local fresh = Defaults()
    for key in pairs(db) do
      if fresh[key] == nil then db[key] = nil end -- settings of earlier versions
    end
    for key, value in pairs(fresh) do
      if type(db[key]) ~= type(value) then db[key] = value end
    end
    if db.hud.mode == "off" then db.hud.mode, db.hud.off = "fade", true end -- one setting until 2.1
    local modes = { show = true, fade = true, hide = true }
    if not modes[db.hud.mode] then db.hud.mode = "fade" end
    if type(db.hud.locked) ~= "boolean" then db.hud.locked = true end
    if type(db.hud.off) ~= "boolean" then db.hud.off = false end
    if type(db.minimap.hide) ~= "boolean" then db.minimap.hide = false end
    if type(db.minimap.minimapPos) ~= "number" then db.minimap.minimapPos = 215 end
    NameAreas()
    HookTooltips()
    self:UnregisterEvent("ADDON_LOADED")
    for _, other in ipairs({ "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "ZONE_CHANGED", "ZONE_CHANGED_INDOORS",
      "ZONE_CHANGED_NEW_AREA", "PLAYER_EQUIPMENT_CHANGED", "BAG_UPDATE_DELAYED", "PLAYER_REGEN_ENABLED",
      "ITEM_DATA_LOAD_RESULT", "GET_ITEM_INFO_RECEIVED", "ENCOUNTER_START", "ENCOUNTER_END",
      "UPDATE_INSTANCE_INFO", "UNIT_AURA", "UNIT_INVENTORY_CHANGED", "BAG_UPDATE_COOLDOWN" }) do
      pcall(self.RegisterEvent, self, other) -- an event this client does not have must not stop the rest
    end
    return
  end
  if event == "ITEM_DATA_LOAD_RESULT" or event == "GET_ITEM_INFO_RECEIVED" then
    -- These arrive for every item anything asks about: only one we are waiting for matters.
    if not waiting[Plain(arg1)] then return end
    waiting[Plain(arg1)] = nil
    return RefreshSoon()
  elseif event == "BAG_UPDATE_COOLDOWN" then
    return CardSoon() -- the card's cooldown swipes
  elseif event == "UNIT_AURA" or event == "UNIT_INVENTORY_CHANGED" then
    -- A buff or a weapon enchant came or went (a potion, an oil): the plans' ticks follow. Yours only. In a fight
    -- buffs change all the time: then only the card's badges, at most once a second.
    if Plain(arg1) ~= "player" then return end
    if event == "UNIT_AURA" and InCombatLockdown and InCombatLockdown() then return CardSoon() end
    return RefreshSoon(event == "UNIT_AURA" and 1 or 0.2)
  elseif event == "PLAYER_ENTERING_WORLD" then
    if RequestRaidInfo then pcall(RequestRaidInfo) end -- the raid lock, fresh (UPDATE_INSTANCE_INFO follows)
  elseif event == "ENCOUNTER_START" or event == "ENCOUNTER_END" then
    -- Both name the fight by its encounter ID, readable in dungeons (seen in game, 2026-12).
    local id = Plain(arg1)
    if bossOf[id] then
      if event == "ENCOUNTER_START" then
        engaged = id
        local _, sub = Spot()
        db.seen[id] = { sub = sub or "" }
      else
        local success = Plain((select(4, ...)))
        engaged = nil
        if success == 1 then
          killed[id] = true
          if wiped == id then wiped = nil end
        else
          wiped = id
        end
      end
    end
  end
  Refresh()
end)
