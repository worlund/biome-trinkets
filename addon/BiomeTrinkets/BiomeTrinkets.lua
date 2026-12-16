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
    hud = { mode = "fade", locked = true }, -- mode: "show", "fade" or "hide" in combat, or "off"
    presets = {}, -- encounter ID -> { item ID, item ID }: the trinkets you chose for that boss
    seen = {},    -- encounter ID -> { sub = the subzone it was pulled in }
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
local owned = {}        -- your trinkets with a bonus: { id, worn }, worn ones first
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
for itemID, ids in pairs(ns.PLACE_ITEM_AREAS or {}) do itemAreas[itemID] = SetOf(ids) end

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
  local listed = ns.KIND_ITEMS[itemID] or (ns.KNOWN_KIND_ITEMS or {})[itemID]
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

-- Where a boss is fought: its biomes, the area IDs around it, the key of its subzone (nil where that is the
-- raid's own area or not known), and whether its subzone is known.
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
  local zone = useSub and sub or (boss.area and boss.area ~= info.area and areaKey[boss.area]) or nil
  return biomes, ids, zone, (useSub or boss.area) and true or false
end
ns.BossPlace = BossPlace

-- Every boss of a raid in its order: { boss, index, dead, open (all it waits for are dead) }.
function ns.Bosses(mapID)
  local info = ns.RAIDS[mapID]
  if not info then return {} end
  local dead = {}
  for _, boss in ipairs(info.bosses) do dead[boss.id] = Dead(boss.id, mapID) end
  local list = {}
  for index, boss in ipairs(info.bosses) do
    local open = true
    for _, need in ipairs(boss.after or {}) do open = open and dead[need] end
    list[index] = { boss = boss, index = index, dead = dead[boss.id], open = open }
  end
  return list
end

-- The bosses still alive, the likeliest next first:
--   0 the fight under way; 1 the one last lost; 2 those of the subzone you stand in;
--   3 open, and the first alive of its part of the raid (its subzone or area; a boss with neither known is a
--     part of its own); 4 the other open ones; 5 waiting for another boss, first of its part; 6 the rest.
-- Bosses not in the raid you are in: by the raid lock only, and `fight` (an encounter ID: the window's preview)
-- counts as the fight under way.
function ns.Upcoming(mapID, fight)
  mapID = mapID or raid
  local here = mapID == raid and raid ~= nil
  local spot = here and Spot() or nil
  local now = fight
  if here then now = engaged end
  local fronts, list = {}, {}
  for _, entry in ipairs(ns.Bosses(mapID)) do
    if not entry.dead then
      local boss = entry.boss
      local _, _, zone = BossPlace(boss, mapID)
      local part = zone or boss.area or boss.id
      local front = not fronts[part]
      fronts[part] = true
      local tier
      if boss.id == now then
        tier = 0
      elseif here and boss.id == wiped then
        tier = 1
      elseif zone and zone == spot then
        tier = 2
      elseif entry.open then
        tier = front and 3 or 4
      else
        tier = front and 5 or 6
      end
      entry.tier = tier
      list[#list + 1] = entry
    end
  end
  table.sort(list, function(a, b)
    if a.tier ~= b.tier then return a.tier < b.tier end
    if a.open ~= b.open then return a.open end
    return a.index < b.index
  end)
  return list
end

-- The raid you are in (map number), the fight under way, and the boss the marks are for.
function ns.Raid() return raid, engaged, focus end

-- Your trinkets with a bonus: { id, worn }, worn first.
function ns.Owned() return owned end

-- Why an item fits a boss: "kind", "place" or "biome"; nil if it does not.
local function Fits(bonus, boss, mapID)
  if not bonus then return nil end
  for _, kind in ipairs(boss.kinds or {}) do
    if bonus.kinds[kind] then return "kind" end
  end
  local biomes, ids = BossPlace(boss, mapID)
  for areaID in pairs(bonus.areas) do
    if ids[areaID] then return "place" end
  end
  for biome in pairs(bonus.biomes) do
    if biomes[biome] then return "biome" end
  end
  return nil
end
function ns.Fits(itemID, boss, mapID) return Fits(Bonus(itemID), boss, mapID) end

-- The trinkets to wear for a boss, at most `most`: those you chose for it, then those of yours that fit it,
-- a kind's before a biome's. Each { id, why ("preset", "kind", "place", "biome"), worn }.
local RANK = { kind = 1, place = 2, biome = 3 }
function ns.ForBoss(boss, mapID, most)
  local out, taken = {}, {}
  local worn = {}
  for _, item in ipairs(owned) do worn[item.id] = item.worn end
  for _, itemID in ipairs(db and db.presets[boss.id] or {}) do
    if not taken[itemID] then
      taken[itemID] = true
      out[#out + 1] = { id = itemID, why = "preset", worn = worn[itemID] or false }
    end
  end
  local fitting = {}
  for order, item in ipairs(owned) do
    local why = not taken[item.id] and Fits(Bonus(item.id), boss, mapID)
    if why then fitting[#fitting + 1] = { id = item.id, why = why, worn = item.worn, order = order } end
  end
  table.sort(fitting, function(a, b)
    if RANK[a.why] ~= RANK[b.why] then return RANK[a.why] < RANK[b.why] end
    return a.order < b.order
  end)
  for _, item in ipairs(fitting) do out[#out + 1] = item end
  for index = #out, (most or #out) + 1, -1 do out[index] = nil end
  return out
end

-- The trinkets you chose for a boss: at most two, one per trinket slot. An item chosen again is taken out;
-- a third takes the second's place.
ns.PRESET_MAX = 2
function ns.TogglePreset(id, itemID)
  local list, out, had = db.presets[id] or {}, {}, false
  for _, other in ipairs(list) do
    if other == itemID then had = true else out[#out + 1] = other end
  end
  if not had then out[math.min(#out + 1, ns.PRESET_MAX)] = itemID end
  db.presets[id] = #out > 0 and out or nil
  ns.Refresh()
end
function ns.Preset(id) return db and db.presets[id] or {} end

-------------------------------------------------------------------------------
-- Your trinkets
-------------------------------------------------------------------------------
local function ReadWorn()
  wornPieces = {}
  for slotID = 1, 19 do
    local set = setOfItem[Plain(GetInventoryItemID("player", slotID))]
    if set then wornPieces[set] = (wornPieces[set] or 0) + 1 end
  end
end

local function IsTrinket(itemID)
  if not (C_Item and C_Item.GetItemInfoInstant) then return false end
  local _, _, _, where = C_Item.GetItemInfoInstant(itemID)
  return Plain(where) == "INVTYPE_TRINKET"
end

local function ReadOwned()
  local list, seenID = {}, {}
  local function add(itemID, worn)
    itemID = Plain(itemID)
    if type(itemID) == "number" and not seenID[itemID] and IsTrinket(itemID) and Bonus(itemID) then
      seenID[itemID] = true
      list[#list + 1] = { id = itemID, worn = worn }
    end
  end
  add(GetInventoryItemID("player", 13), true)
  add(GetInventoryItemID("player", 14), true)
  if C_Container and C_Container.GetContainerNumSlots then
    for bag = 0, 4 do
      for slot = 1, Plain(C_Container.GetContainerNumSlots(bag)) or 0 do
        add(C_Container.GetContainerItemID(bag, slot), false)
      end
    end
  end
  owned = list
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

-- Everything again: where you are, the raid, your trinkets, every mark, and whoever listens.
local function Refresh()
  if not db then return end
  HookMenu()
  ReadWorn()
  ReadPlace()
  ReadRaid()
  ReadOwned()
  local first = raid and ns.Upcoming(raid)[1]
  focus = first and first.boss or nil
  MarkAll()
  for _, listener in ipairs(ns.listeners) do listener() end
end
ns.Refresh = Refresh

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

-- /biome where: what the addon sees, for checking it and for the docs.
local function Where()
  Refresh()
  local here = {}
  for _, name in pairs(places) do here[#here + 1] = name end
  table.sort(here)
  print(ns.TITLE .. "you are in " .. (#here > 0 and table.concat(here, " / ") or "a place with no name"))
  local biomes = Names(active, ns.BIOME_NAMES)
  print("  biomes: " .. (biomes ~= "" and biomes or "none known for this place"))
  if raid then
    local names = {}
    for _, entry in ipairs(ns.Upcoming(raid)) do
      if #names < 3 then names[#names + 1] = entry.boss.shown or entry.boss.name end
    end
    print("  " .. ns.RAIDS[raid].name .. ", next: " .. (#names > 0 and table.concat(names, ", ") or "nobody left"))
  end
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
  else
    print(ns.TITLE .. "/biome: the window (trinkets per boss, the raid card). /biome where: what the addon sees.")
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
    local modes = { show = true, fade = true, hide = true, off = true }
    if not modes[db.hud.mode] then db.hud.mode = "fade" end
    if type(db.hud.locked) ~= "boolean" then db.hud.locked = true end
    NameAreas()
    HookTooltips()
    self:UnregisterEvent("ADDON_LOADED")
    for _, other in ipairs({ "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "ZONE_CHANGED", "ZONE_CHANGED_INDOORS",
      "ZONE_CHANGED_NEW_AREA", "PLAYER_EQUIPMENT_CHANGED", "BAG_UPDATE_DELAYED", "PLAYER_REGEN_ENABLED",
      "ITEM_DATA_LOAD_RESULT", "GET_ITEM_INFO_RECEIVED", "ENCOUNTER_START", "ENCOUNTER_END",
      "UPDATE_INSTANCE_INFO" }) do
      pcall(self.RegisterEvent, self, other) -- an event this client does not have must not stop the rest
    end
    return
  end
  if event == "ITEM_DATA_LOAD_RESULT" or event == "GET_ITEM_INFO_RECEIVED" then
    -- These arrive for every item anything asks about: only one we are waiting for matters.
    if not waiting[Plain(arg1)] then return end
    waiting[Plain(arg1)] = nil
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
