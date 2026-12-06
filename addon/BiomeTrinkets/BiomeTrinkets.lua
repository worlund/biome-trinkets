-- Biome Trinkets: marks the items that are stronger where you are, or against
-- what you are fighting.
--
-- WoW Forever has items that only work, or work better, in one kind of area
-- (Briarwood Reed in Marsh and Swamp areas). The game does not tell an addon
-- which kind of area you are in, but it does tell where you are, and the
-- areas of each kind are a fixed list (Data.lua). Other items are stronger
-- against one kind of creature (Cannonball Runner against Undead): that is
-- read from your target where the client allows it, and from the dungeon you
-- are in where it does not. This addon looks both up and then
--   * marks those items in Forever Trinket Menu's bar, its lists and its
--     pinned lists, and
--   * adds a line to their tooltips.
-- Forever Trinket Menu is not changed: its lists are redrawn by a few methods
-- of one global frame, and this addon runs after each of them.
--
-- Where the lists are wrong or short, your own mappings (Options.lua writes
-- them) are laid over them: a place's biomes and creature kinds, and an
-- item's.
local ADDON, ns = ...

local MENU = "ForeverTrinketMenuEventFrame" -- Forever Trinket Menu's own object
local MARK_KEY = "BiomeTrinketsMark"
local TITLE = "|cff40ff66Biome Trinkets|r: "
ns.TITLE = TITLE

ns.COLOR_ORDER = { "green", "gold", "cyan", "white", "pink", "orange" }
ns.COLORS = {
  green = { 0.25, 1, 0.4 }, gold = { 1, 0.82, 0.1 }, cyan = { 0.3, 0.85, 1 },
  white = { 1, 1, 1 }, pink = { 1, 0.4, 0.8 }, orange = { 1, 0.55, 0.15 },
}
ns.STYLE_ORDER = { "border", "brackets", "dashes", "glow", "corner" }
ns.STYLE_NAMES = { border = "Border", brackets = "Brackets", dashes = "Dashes", glow = "Glow", corner = "Dot" }
ns.MAX_SIZE = 4

local function Defaults()
  return {
    tooltip = true,        -- the line in item tooltips
    creature = true,       -- items that are stronger against a kind of creature
    style = "border", color = "green", size = 2,
    pulse = false,         -- the mark slowly fades and returns
    minimap = { hide = false, minimapPos = 215 }, -- the names LibDBIcon uses
    places = {},           -- place key -> { name, biomes = { biome = on }, kinds = { kind = on } }
    items = {},            -- item ID   -> { name, biomes = { ... }, kinds = { ... } }
    bosses = {},           -- boss key  -> { name, kinds = { ... } }
    run = {},              -- the dungeon run under way: { instance, at, killed = { boss key = true } }
    probe = {},            -- the recorder's notes: { off, targets = { ... }, events = { ... } }
  }
end

local db
local active = {}        -- biome -> true, for where you are now
local places = {}        -- place key -> the name the client gave
local seen = {}          -- the same, in order: the dungeon or zone first, then the subzone
local kinds = {}         -- creature kind -> true, for what you are fighting now
local kindSource = {}    -- creature kind -> "target" or "place": what said so
local kindHidden = false -- an enemy is targeted and nothing tells what it is
local scanned = {}       -- item ID -> { biomes, kinds } read from its tooltip, or false
local waiting = {}       -- item ID -> true: its text was not all there yet; read it again when it arrives
local wornPieces = {}    -- armour set -> how many of its pieces you wear
local instanceID         -- the map number of the dungeon or raid you are in
local fightBoss          -- boss key: the fight under way, or the one you last wiped on
local pickedBoss         -- boss key: the one you said you are about to fight
local boss, bossHow      -- the boss in effect, and why: "target", "fight" or "picked"
local killed = {}        -- boss key -> true: dead in this run
local lastKilled         -- boss key: the one killed last in this run, which the next boss is counted from
local RUN_LASTS = 3 * 3600 -- a run picked up again within this long (a reload, a walk back in) keeps its kills

-- A value the client will not let addon code look at counts as missing.
local function Plain(value)
  if issecretvalue and issecretvalue(value) then return nil end
  return value
end

-- "The Temple of Atal'Hakkar" and "Temple of Atal'Hakkar" are one place.
local function Key(name)
  if type(name) ~= "string" then return nil end
  -- Spaces and punctuation go; letters of any alphabet stay.
  local key = name:lower():gsub("^the ", ""):gsub("[%s%p%c]", "")
  return key ~= "" and key or nil
end

-- The word (or words) as a whole, not as part of a longer one.
local function HasWord(text, word)
  return text:find("%f[%a]" .. word:gsub("%p", "%%%0") .. "%f[%A]") ~= nil
end

function ns.Accent()
  return ns.COLORS[db and db.color] or ns.COLORS.green
end

-------------------------------------------------------------------------------
-- Lookups, built once from Data.lua
-------------------------------------------------------------------------------
local placeBiomes = {} -- place key -> { biome, ... }
for biome, list in pairs(ns.BIOME_PLACES) do
  for _, place in ipairs(list) do
    local key = Key(place)
    placeBiomes[key] = placeBiomes[key] or {}
    table.insert(placeBiomes[key], biome)
  end
end

local placeKinds = {} -- place key -> { creature kind, ... }
for place, list in pairs(ns.PLACE_KINDS) do placeKinds[Key(place)] = list end

for alias, place in pairs(ns.PLACE_ALIASES) do
  placeBiomes[Key(alias)] = placeBiomes[Key(place)]
  placeKinds[Key(alias)] = placeKinds[Key(place)]
end

local itemPlaces = {} -- item ID -> { place key = true }
for itemID, list in pairs(ns.PLACE_ITEMS) do
  itemPlaces[itemID] = {}
  for _, place in ipairs(list) do itemPlaces[itemID][Key(place)] = true end
end

local kindOfWord = {} -- "undead" -> "undead", "beasts" -> "beast"
for kind, words in pairs(ns.KIND_WORDS) do
  for _, word in ipairs(words) do kindOfWord[word] = kind end
end

local bossOf = {}          -- boss key -> { name, instance }
local bossOfEncounter = {} -- encounter ID -> boss key
for mapID, instance in pairs(ns.INSTANCES or {}) do
  for _, entry in ipairs(instance.bosses) do
    local key = Key(entry[1])
    bossOf[key] = bossOf[key] or { name = entry[1], instance = mapID }
    for index = 2, #entry do bossOfEncounter[entry[index]] = key end
  end
end

local setOfItem = {} -- item ID -> the armour set it is a piece of
for _, set in ipairs(ns.SETS) do
  for _, itemID in ipairs(set.pieces) do setOfItem[itemID] = set end
end

-- The same area lists by ID (Areas.lua), under the names this client gives
-- them: its own language, and areas the English lists have no name for.
local function NameAreas()
  if not (C_Map and C_Map.GetAreaInfo) then return end
  local function named(areaID)
    local ok, name = pcall(C_Map.GetAreaInfo, areaID)
    return ok and Key(Plain(name)) or nil
  end
  for biome, ids in pairs(ns.BIOME_AREAS or {}) do
    for _, areaID in ipairs(ids) do
      local key = named(areaID)
      if key then
        local list = placeBiomes[key] or {}
        local has = false
        for _, other in ipairs(list) do has = has or other == biome end
        if not has then list[#list + 1] = biome end
        placeBiomes[key] = list
      end
    end
  end
  for itemID, ids in pairs(ns.PLACE_ITEM_AREAS or {}) do
    for _, areaID in ipairs(ids) do
      local key = named(areaID)
      if key then
        itemPlaces[itemID] = itemPlaces[itemID] or {}
        itemPlaces[itemID][key] = true
      end
    end
  end
end

-------------------------------------------------------------------------------
-- What the lists say, and what you say
-------------------------------------------------------------------------------
-- What an item's own tooltip says, for an item Data.lua does not list. Read
-- once per item.
--   biomes: a line with "areas" and a biome's word in it, or one of the ways
--     a biome is named without "areas" ("Strongholds and Cities").
--   kinds: a sentence that names a creature kind as what the item is used
--     on: "against ...", "when fighting ...", "damage to Undead", "as much
--     damage to Fire Elementals".
local VERSUS_WORDS = { "against", "fighting", "versus", "vs", "attacking", "slaying" }
local VERSUS_PHRASES = { "damage to", "done to", "as much" }

local function ScanTooltip(itemID)
  if scanned[itemID] ~= nil then return scanned[itemID] end
  if not (C_TooltipInfo and C_TooltipInfo.GetItemByID) then return false end
  local ok, data = pcall(C_TooltipInfo.GetItemByID, itemID)
  data = ok and Plain(data)
  -- The answer is only kept once the client has the whole item and let every line be read. An item still
  -- loading shows part of its tooltip, and a "no" remembered from that would hide its bonus for good
  -- (Draconic Infused Emblem, 2026-12-06).
  local whole = true
  if C_Item and C_Item.IsItemDataCachedByID and not Plain(C_Item.IsItemDataCachedByID(itemID)) then
    whole = false
    if C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(itemID) end
  end
  if type(data) ~= "table" or type(data.lines) ~= "table" then
    waiting[itemID] = true
    return false
  end
  local biomes, kindList, has = {}, {}, {}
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
            kindList[#kindList + 1] = kind
          end
        end
      end
    end
  end
  local read = (#biomes > 0 or #kindList > 0) and { biomes = biomes, kinds = kindList } or false
  if whole then scanned[itemID] = read end
  waiting[itemID] = not whole or nil
  return read
end

local function SetOf(list)
  local set = {}
  for _, value in ipairs(list or {}) do set[value] = true end
  return set
end

-- What the built-in lists say. subject: "places" (id: a place key) or "items"
-- (id: an item ID). field: "biomes" or "kinds".
local function BaseSet(subject, id, field)
  if subject == "bosses" then -- a boss has kinds only
    local known = bossOf[id]
    return SetOf(field == "kinds" and known and ns.BOSS_KINDS[known.name] or nil)
  end
  if subject == "places" then
    return SetOf(field == "biomes" and placeBiomes[id] or placeKinds[id])
  end
  local set
  local listed
  if field == "biomes" then
    listed = ns.BIOME_ITEMS[id]
  else
    listed = ns.KIND_ITEMS[id] or (ns.KNOWN_KIND_ITEMS or {})[id] -- the second: generated from the game's tables
  end
  if listed then
    set = SetOf(listed)
  elseif field == "biomes" and itemPlaces[id] then
    set = {} -- an item of named places is not also read as a biome's
  else
    local read = ScanTooltip(id)
    set = SetOf(read and read[field] or nil)
  end
  -- A piece of an armour set has the set's bonus once enough of it is worn.
  local worn = setOfItem[id]
  if worn and (wornPieces[worn] or 0) >= worn.need then
    for _, value in ipairs(worn[field] or {}) do set[value] = true end
  end
  return set -- (WornSet says the same further down, for the places a set names)
end

-- The same with your own mappings laid over it.
local function EffectiveSet(subject, id, field)
  local set = BaseSet(subject, id, field)
  local own = db and db[subject] and db[subject][id]
  for value, on in pairs(type(own) == "table" and type(own[field]) == "table" and own[field] or {}) do
    set[value] = on and true or nil
  end
  return set
end

-- A set's members, in the order of their names.
local function Members(set, names)
  local out = {}
  for value in pairs(set) do
    if names[value] then out[#out + 1] = value end
  end
  table.sort(out, function(a, b) return names[a] < names[b] end)
  return out
end

-------------------------------------------------------------------------------
-- Where you are
-------------------------------------------------------------------------------
local function ReadPlace()
  local found, order = {}, {}
  local function add(name)
    name = Plain(name)
    local key = Key(name)
    if key and not found[key] then
      found[key] = name
      order[#order + 1] = { key = key, name = name }
    end
  end
  -- In the open world the instance is the continent, which is in no list.
  local inside = Plain((IsInInstance()))
  if inside then add((GetInstanceInfo())) end
  local map = inside and Plain((select(8, GetInstanceInfo()))) or nil
  if map ~= instanceID then
    instanceID, fightBoss, pickedBoss = map, nil, nil -- another place: no boss carries over
    -- The same dungeon again soon after is the same run: what was killed in it stays killed.
    local now, run = time and time() or 0, db.run
    if map then
      if run.instance ~= map or type(run.killed) ~= "table" or now - (run.at or 0) > RUN_LASTS then
        run.instance, run.killed, run.last = map, {}, nil
      end
      run.at = now
      killed, lastKilled = run.killed, run.last
    else
      killed, lastKilled = {}, nil
    end
  end
  add(GetRealZoneText())
  add(GetZoneText())
  add(GetSubZoneText())
  add(GetMinimapZoneText())

  local now = {}
  for key in pairs(found) do
    for biome in pairs(EffectiveSet("places", key, "biomes")) do now[biome] = true end
  end
  active, places, seen = now, found, order
end

-------------------------------------------------------------------------------
-- What you are fighting
-------------------------------------------------------------------------------
-- The kind in the target's own tooltip ("Level 58 Undead (Elite)"), for where
-- UnitCreatureType is hidden. A kind, false for a kind no item cares about,
-- nil when the tooltip cannot be read either.
local function TooltipKind()
  if not (C_TooltipInfo and C_TooltipInfo.GetUnit) then return nil end
  local ok, result = pcall(function()
    local data = Plain(C_TooltipInfo.GetUnit("target"))
    local lines = type(data) == "table" and Plain(data.lines)
    for index, line in ipairs(type(lines) == "table" and lines or {}) do
      local text = type(Plain(line)) == "table" and Plain(line.leftText)
      text = type(text) == "string" and text:lower() or ""
      if index > 1 and HasWord(text, "level") then -- line 1 is the name, which may hold a kind's word
        for word, kind in pairs(kindOfWord) do
          if HasWord(text, word) then return kind end
        end
        return false
      end
    end
    return nil
  end)
  if ok then return result end
  return nil
end

-- The kind of the enemy you have targeted. Inside dungeons the client hides
-- UnitCreatureType, in and out of combat (seen in Scholomance on 2026-12-05).
-- Then the target's tooltip is tried, and after that, or with no enemy
-- targeted, what most of the place is made of.
--
-- A kind the game has no type for (Trolls, which it calls Humanoids) cannot
-- be read off a target at all. A Humanoid target counts as one when its name
-- says so, or when the place is said to be full of them.
local function ReadTarget()
  local now, from = {}, {}
  local known, enemy = false, false
  local called = ""
  if Plain(UnitExists("target")) and Plain(UnitCanAttack("player", "target")) then
    enemy = true
    called = Plain((UnitName("target")))
    called = type(called) == "string" and called or ""
  end

  -- The boss in effect: the one targeted, where its name can be read; else the fight under way or the one you
  -- last wiped on; else the one you picked in the settings.
  local named = Key(called)
  named = named and bossOf[named] and named or nil
  boss = named or fightBoss or pickedBoss
  bossHow = named and "target" or fightBoss and "fight" or pickedBoss and "picked" or nil

  -- What stands in where the target's own kind cannot be read, and who says so:
  --   a boss in effect: its kinds ("boss"); if it has none set, the place's.
  --   no boss in effect: the place's ("place"), and those of every boss here still alive ("bosses").
  --     Before the pull the game tells neither the name nor the kind of what you target, so an item that
  --     is good against any boss ahead is shown, and its tooltip names those bosses.
  local says = {}
  local bossKinds = boss and EffectiveSet("bosses", boss, "kinds")
  if bossKinds and next(bossKinds) then
    for kind in pairs(bossKinds) do says[kind] = "boss" end
  else
    for key in pairs(places) do
      for kind in pairs(EffectiveSet("places", key, "kinds")) do says[kind] = "place" end
    end
    if not boss then
      for _, entry in ipairs(instanceID and ns.INSTANCES[instanceID] and ns.INSTANCES[instanceID].bosses or {}) do
        local key = Key(entry[1])
        if not killed[key] then
          for kind in pairs(EffectiveSet("bosses", key, "kinds")) do says[kind] = says[kind] or "bosses" end
        end
      end
    end
  end

  if enemy then
    local name, id = UnitCreatureType("target")
    name, id = Plain(name), Plain(id)
    local kind
    if id ~= nil or name ~= nil then
      known = true -- readable: a kind no item cares about still means "not the place's"
      kind = ns.KIND_IDS[id] or (type(name) == "string" and kindOfWord[name:lower()])
    else
      kind = TooltipKind()
      known = kind ~= nil
    end
    if kind then now[kind], from[kind] = true, "target" end
    -- A kind the game has no type for is told by the enemy's name, where that can be read: its own word
    -- ("Witherbark Troll") or a part that means it (a Ravasaur is a Dinosaur). The name counts even where
    -- the type is hidden; where the type is known, it has to be one the kind can have.
    local lower = called:lower()
    for narrow, wide in pairs(ns.KIND_WITHIN) do
      if not known or wide == kind or wide == "any" then
        for _, word in ipairs(ns.KIND_WORDS[narrow]) do
          if HasWord(lower, word) then now[narrow], from[narrow] = true, "target" end
        end
        for _, part in ipairs(ns.KIND_NAME_PARTS[narrow] or {}) do
          if lower:find(part, 1, true) then now[narrow], from[narrow] = true, "target" end
        end
        if known and not now[narrow] and says[narrow] then now[narrow], from[narrow] = true, says[narrow] end
      end
    end
  end
  if not known then
    for kind, who in pairs(says) do now[kind], from[kind] = true, who end
  end
  kinds, kindSource = now, from
  kindHidden = enemy and not known and next(now) == nil
end

-------------------------------------------------------------------------------
-- Items
-------------------------------------------------------------------------------
-- How many pieces of each armour set you wear.
local function ReadWorn()
  wornPieces = {}
  for slotID = 1, 19 do
    local set = setOfItem[Plain(GetInventoryItemID("player", slotID))]
    if set then wornPieces[set] = (wornPieces[set] or 0) + 1 end
  end
end

-- The armour set an item is a piece of, when you wear enough of it for its bonus.
local function WornSet(itemID)
  local set = setOfItem[itemID]
  if set and (wornPieces[set] or 0) >= set.need then return set end
end

-- What an item needs: its biomes, its places and the creature kinds it is
-- stronger against. Nothing for any other item.
local function Needs(itemID)
  itemID = Plain(itemID)
  if type(itemID) ~= "number" then return nil end
  local biomes = Members(EffectiveSet("items", itemID, "biomes"), ns.BIOME_NAMES)
  local against = (db and db.creature) and Members(EffectiveSet("items", itemID, "kinds"), ns.KIND_NAMES) or {}
  local where = itemPlaces[itemID]
  local set = WornSet(itemID)
  if set and set.places then
    where = {}
    for _, place in ipairs(set.places) do where[Key(place)] = true end
  end
  return #biomes > 0 and biomes or nil, where, #against > 0 and against or nil
end

-- Its bonus for a place: true here, false elsewhere, nil if it has none.
local function WorksHere(itemID)
  local biomes, where = Needs(itemID)
  if not biomes and not where then return nil end
  for _, biome in ipairs(biomes or {}) do
    if active[biome] then return true end
  end
  for key in pairs(where or {}) do
    if places[key] then return true end
  end
  return false
end

-- Its bonus against a kind of creature: true now, false not now, nil if it
-- has none. With true, also what said so: "target" or "place".
local function WorksOnTarget(itemID)
  local _, _, against = Needs(itemID)
  if not against then return nil end
  for _, kind in ipairs(against) do
    if kinds[kind] then return true, kindSource[kind] end
  end
  return false
end

-- The bosses still alive here that an item is stronger against: their names, in the game's order.
local function BossesFor(itemID)
  local _, _, against = Needs(itemID)
  local names = {}
  for _, entry in ipairs(against and instanceID and ns.INSTANCES[instanceID] and ns.INSTANCES[instanceID].bosses or {}) do
    local key = Key(entry[1])
    local theirs = not killed[key] and EffectiveSet("bosses", key, "kinds") or {}
    for _, kind in ipairs(against) do
      if theirs[kind] then
        names[#names + 1] = entry[1]
        break
      end
    end
  end
  return names
end

-- true: the item gets a bonus now. false: it has one, not now. nil: no such item.
local function Works(itemID)
  local here, onTarget = WorksHere(itemID), WorksOnTarget(itemID)
  if here == nil and onTarget == nil then return nil end
  return (here or onTarget) and true or false
end

local function NamesOf(list, names)
  local out = {}
  for _, value in ipairs(list or {}) do out[#out + 1] = names[value] end
  return out
end

-- "Marsh and Swamp" / "Dustwallow Marsh, Swamp of Sorrows", for the tooltip and /biome.
local function HereText(itemID)
  local out = NamesOf((Needs(itemID)), ns.BIOME_NAMES)
  local set = WornSet(itemID)
  for _, place in ipairs(ns.PLACE_ITEMS[itemID] or set and set.places or {}) do out[#out + 1] = place end
  return table.concat(out, ", ")
end

-- "Undead" / "Demons, Undead".
local function AgainstText(itemID)
  local _, _, against = Needs(itemID)
  return table.concat(NamesOf(against, ns.KIND_NAMES), ", ")
end

-- Both, for /biome: "Forest and Grassland; against Beasts".
local function NeedsText(itemID)
  local here, against = HereText(itemID), AgainstText(itemID)
  if against ~= "" then against = "against " .. against end
  return here .. ((here ~= "" and against ~= "") and "; " or "") .. against
end

-------------------------------------------------------------------------------
-- The mark
-------------------------------------------------------------------------------
local marks = {}
local BRACKET = 0.34 -- how far along each side a corner bracket reaches
local DASHES = 8     -- how many dashes march round the icon
local DASH_SPEED = 26 -- pixels a second
local HALO = 1.72    -- the halo texture is drawn this much larger than the icon, as the action bars do

-- Border, Brackets, Dashes and Dot are drawn in your colour over a black
-- backing one pixel wider: without it a mark in the colour of the icon under
-- it cannot be seen (a pink border on a pink icon: seen in game, 2026-12-05).
--   Border: an edge inside the icon.
--   Brackets: the four corners only, so the icon stays in view.
--   Dashes: short lines marching round the edge. Movement is the clearest cue.
--   Glow: the action bars' own halo for an item you wear, in your colour. It
--     hugs the icon's edge and never covers the icon; a larger size makes it
--     stronger, not wider (a wider, backed halo veiled the icon: 2026-12-06).
--   Dot ("corner"): a small square in the top right.
-- Pulse: the mark slowly fades and returns, whatever its style.
local function ApplyPulse(mark)
  if not mark.pulse then return end
  if db.pulse and mark:IsShown() then
    if not mark.pulse:IsPlaying() then mark.pulse:Play() end
  else
    mark.pulse:Stop()
    mark:SetAlpha(1)
  end
end

-- One stretch of the icon's edge, from `from` to `to` pixels along side
-- `side` (1 top, 2 right, 3 bottom, 4 left: clockwise, each from its start).
local function Stretch(mark, texture, side, from, to, thick, inset)
  texture:ClearAllPoints()
  if to - from <= 0 then
    texture:Hide()
    return
  end
  texture:Show()
  if side == 1 then
    texture:SetPoint("TOPLEFT", mark, "TOPLEFT", from, -inset)
    texture:SetSize(to - from, thick)
  elseif side == 2 then
    texture:SetPoint("TOPRIGHT", mark, "TOPRIGHT", -inset, -from)
    texture:SetSize(thick, to - from)
  elseif side == 3 then
    texture:SetPoint("BOTTOMRIGHT", mark, "BOTTOMRIGHT", -from, inset)
    texture:SetSize(to - from, thick)
  else
    texture:SetPoint("BOTTOMLEFT", mark, "BOTTOMLEFT", inset, from)
    texture:SetSize(thick, to - from)
  end
end

-- Puts the dashes where they are `mark.travel` pixels into their march. A
-- dash that reaches a corner carries on round it: its two pieces are the
-- part on the side it started on and the part on the next.
local function PlaceDashes(mark)
  local side, thick = mark.side, db.size
  local round = side * 4
  local length = round / DASHES * 0.5
  for index = 1, DASHES do
    local start = (mark.travel + (index - 1) * round / DASHES) % round
    local on = math.floor(start / side)       -- 0 to 3: the side the dash starts on
    local from = start - on * side
    local over = math.max(0, from + length - side) -- what has turned the corner
    local piece = (index - 1) * 2
    Stretch(mark, mark.dashBacks[piece + 1], on + 1, math.max(0, from - 1), math.min(side, from + length + 1), thick + 2, 0)
    Stretch(mark, mark.dashes[piece + 1], on + 1, from, math.min(side, from + length), thick, 1)
    Stretch(mark, mark.dashBacks[piece + 2], (on + 1) % 4 + 1, 0, over > 0 and over + 1 or 0, thick + 2, 0)
    Stretch(mark, mark.dashes[piece + 2], (on + 1) % 4 + 1, 0, over, thick, 1)
  end
end

local function March(mark, elapsed)
  mark.travel = (mark.travel + elapsed * DASH_SPEED) % (mark.side * 4)
  PlaceDashes(mark)
end

local function Style(mark)
  local color, style, size = ns.Accent(), db.style, db.size
  local width = mark.owner.GetWidth and mark.owner:GetWidth() or 0
  if not width or width <= 0 then width = 36 end
  mark.side = width

  for index, edge in ipairs(mark.edges) do
    local back = mark.edgeBacks[index]
    edge:SetShown(style == "border")
    back:SetShown(style == "border")
    edge:SetColorTexture(color[1], color[2], color[3], 1)
    if index <= 2 then
      edge:SetHeight(size)
      back:SetHeight(size + 2)
    else
      edge:SetWidth(size)
      back:SetWidth(size + 2)
    end
  end

  local reach, thick = math.floor(width * BRACKET + 0.5), size + 1
  for index, bar in ipairs(mark.brackets) do
    local back = mark.bracketBacks[index]
    bar:SetShown(style == "brackets")
    back:SetShown(style == "brackets")
    bar:SetColorTexture(color[1], color[2], color[3], 1)
    if index % 2 == 1 then -- odd: the bar along the top or bottom. even: the one along the side.
      bar:SetSize(reach, thick)
      back:SetSize(reach + 2, thick + 2)
    else
      bar:SetSize(thick, reach)
      back:SetSize(thick + 2, reach + 2)
    end
  end

  for index, dash in ipairs(mark.dashes) do
    dash:SetColorTexture(color[1], color[2], color[3], 1)
    dash:Hide()
    mark.dashBacks[index]:Hide()
  end
  if style == "dashes" then
    PlaceDashes(mark)
    mark:SetScript("OnUpdate", March)
  else
    mark:SetScript("OnUpdate", nil)
  end

  -- The halo keeps its place at the icon's edge. Sizes 1 and 2 are one layer, fainter and full; 3 and 4 add
  -- a second layer over it, which is how an additive texture is made stronger.
  for layer, glow in ipairs(mark.glows) do
    local strength = layer == 1 and math.min(1, 0.4 + size * 0.3) or (size - 2) * 0.5
    glow:SetShown(style == "glow" and strength > 0)
    glow:SetSize(width * HALO, width * HALO)
    glow:SetVertexColor(color[1], color[2], color[3], math.max(0, strength))
  end
  mark.glow = mark.glows[1]

  local dot = 4 + size * 2
  mark.dot:SetShown(style == "corner")
  mark.dot:SetSize(dot, dot)
  mark.dot:SetColorTexture(color[1], color[2], color[3], 1)
  mark.dotEdge:SetShown(style == "corner")
  mark.dotEdge:SetSize(dot + 2, dot + 2)
  ApplyPulse(mark)
end

local function MarkOf(button)
  local mark = button[MARK_KEY]
  if mark then return mark end
  -- A button that casts is the game's to guard in combat: leave it until
  -- after (the end of combat marks everything again).
  if button.IsProtected and button:IsProtected() and InCombatLockdown and InCombatLockdown() then
    return nil
  end
  mark = CreateFrame("Frame", nil, button)
  mark:SetAllPoints(button)
  mark:SetFrameLevel(button:GetFrameLevel() + 6) -- over the cooldown swipe
  mark.owner = button
  mark.travel = 0
  -- A black piece (sublevel 0) and the coloured piece one pixel inside it (sublevel 1).
  local function piece(list, sublevel, anchor)
    local texture = mark:CreateTexture(nil, "OVERLAY", nil, sublevel)
    if sublevel == 0 then texture:SetColorTexture(0, 0, 0, 1) end
    if anchor then anchor(texture, sublevel) end
    list[#list + 1] = texture
  end

  mark.edges, mark.edgeBacks = {}, {}
  local function edge(point, relPoint, x, y)
    for sublevel, list in pairs({ [0] = mark.edgeBacks, [1] = mark.edges }) do
      piece(list, sublevel, function(texture, inset)
        texture:SetPoint(point, mark, point, x * inset, y * inset)
        texture:SetPoint(relPoint, mark, relPoint, -x * inset, y * inset)
      end)
    end
  end
  edge("TOPLEFT", "TOPRIGHT", 1, -1)       -- 1, 2: top and bottom, sized by height
  edge("BOTTOMLEFT", "BOTTOMRIGHT", 1, 1)
  local function side(point, relPoint, x)
    for sublevel, list in pairs({ [0] = mark.edgeBacks, [1] = mark.edges }) do
      piece(list, sublevel, function(texture, inset)
        texture:SetPoint(point, mark, point, x * inset, -inset)
        texture:SetPoint(relPoint, mark, relPoint, x * inset, inset)
      end)
    end
  end
  side("TOPLEFT", "BOTTOMLEFT", 1)         -- 3, 4: left and right, sized by width
  side("TOPRIGHT", "BOTTOMRIGHT", -1)

  mark.brackets, mark.bracketBacks = {}, {}
  for _, corner in ipairs({ { "TOPLEFT", 1, -1 }, { "TOPRIGHT", -1, -1 }, { "BOTTOMLEFT", 1, 1 }, { "BOTTOMRIGHT", -1, 1 } }) do
    for _ = 1, 2 do -- the bar along the top or bottom, then the one along the side
      for sublevel, list in pairs({ [0] = mark.bracketBacks, [1] = mark.brackets }) do
        piece(list, sublevel, function(texture, inset)
          texture:SetPoint(corner[1], mark, corner[1], corner[2] * inset, corner[3] * inset)
        end)
      end
    end
  end

  mark.dashes, mark.dashBacks = {}, {}
  for _ = 1, DASHES * 2 do -- each dash: the piece on its side, and the piece round the corner
    piece(mark.dashBacks, 0)
    piece(mark.dashes, 1)
  end

  mark.glows = {}
  for layer = 1, 2 do
    local glow = mark:CreateTexture(nil, "OVERLAY", nil, layer)
    glow:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
    glow:SetBlendMode("ADD")
    glow:SetPoint("CENTER", mark, "CENTER", 0, 0)
    mark.glows[layer] = glow
  end
  mark.dotEdge = mark:CreateTexture(nil, "OVERLAY", nil, 2)
  mark.dotEdge:SetColorTexture(0, 0, 0, 1)
  mark.dotEdge:SetPoint("TOPRIGHT", mark, "TOPRIGHT", 0, 0)
  mark.dot = mark:CreateTexture(nil, "OVERLAY", nil, 3)
  mark.dot:SetPoint("TOPRIGHT", mark, "TOPRIGHT", -1, -1)

  if mark.CreateAnimationGroup then
    mark.pulse = mark:CreateAnimationGroup()
    mark.pulse:SetLooping("BOUNCE")
    local fade = mark.pulse:CreateAnimation("Alpha")
    fade:SetFromAlpha(1)
    fade:SetToAlpha(0.3)
    fade:SetDuration(0.7)
    fade:SetSmoothing("IN_OUT")
  end
  mark:Hide()
  Style(mark)
  button[MARK_KEY] = mark
  marks[#marks + 1] = mark
  return mark
end

local function SetMark(button, on)
  if not on and not button[MARK_KEY] then return end
  local mark = MarkOf(button)
  if mark then
    mark:SetShown(on and true or false)
    ApplyPulse(mark)
  end
end

-- A list of Forever Trinket Menu: its buttons each hold the item they show.
local function MarkList(frame)
  if type(frame) ~= "table" or type(frame.buttons) ~= "table" then return end
  for _, button in ipairs(frame.buttons) do
    local item = button:IsShown() and button.item
    SetMark(button, type(item) == "table" and Works(item.id) == true)
  end
end

-- The bar: one button per equipment slot, showing what you wear there. These
-- buttons get their mark made ahead of need, so that it can come on in combat.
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

-- Forever Trinket Menu redraws a list by calling one of these on itself, so
-- running after each keeps the marks right without touching its files.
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

-- Everything again: where you are, what you fight, and every mark.
local function Refresh()
  HookMenu()
  ReadWorn()
  ReadPlace()
  ReadTarget()
  MarkAll()
  if ns.OnRefresh then ns.OnRefresh() end
  for _, listener in ipairs(ns.listeners) do listener() end
end

-------------------------------------------------------------------------------
-- For the settings window (Options.lua)
-------------------------------------------------------------------------------
ns.Refresh = Refresh
ns.listeners = {} -- called after every refresh: the other files' windows follow the game through these
function ns.DB() return db end
function ns.Seen() return seen end
function ns.Now() return active, kinds, kindSource, kindHidden end
function ns.Effective(subject, id, field) return EffectiveSet(subject, id, field) end

-- The dungeon or raid you are in: its name and its bosses in the game's order, or nothing.
-- With a map number: that dungeon or raid, wherever you are (nobody is dead in one you are not in).
function ns.Instance(mapID)
  local id = mapID or instanceID
  local instance = id and ns.INSTANCES and ns.INSTANCES[id]
  if not instance then return nil end
  local list = {}
  for _, entry in ipairs(instance.bosses) do
    local key = Key(entry[1])
    list[#list + 1] = { key = key, name = entry[1], dead = id == instanceID and killed[key] or false }
  end
  return instance.name, list, id
end

-- Every dungeon and raid with a boss list: { id, name, raid }, dungeons first, each by name.
function ns.InstanceList()
  local list = {}
  for id, instance in pairs(ns.INSTANCES or {}) do
    list[#list + 1] = { id = id, name = instance.name, raid = instance.raid or false }
  end
  table.sort(list, function(a, b)
    if a.raid ~= b.raid then return b.raid end
    if a.name ~= b.name then return a.name < b.name end
    return a.id < b.id
  end)
  return list
end

-- A dungeon or raid by its name, from anywhere: its biomes, and the place it is (for items with a bonus there).
function ns.InstancePlace(mapID)
  local instance = mapID and ns.INSTANCES and ns.INSTANCES[mapID]
  local key = instance and Key(instance.name)
  if not key then return {}, {} end
  return EffectiveSet("places", key, "biomes"), { [key] = instance.name }
end

-- The places you are in: key -> name.
function ns.Places() return places end

-- The kinds a boss counts as, as the marks have it: its own; with none set, what most of its dungeon is.
function ns.BossKinds(key)
  local own = EffectiveSet("bosses", key, "kinds")
  local instance = bossOf[key] and ns.INSTANCES[bossOf[key].instance]
  if next(own) or not instance then return own end
  return EffectiveSet("places", Key(instance.name), "kinds")
end

-- The boss in effect and why ("target", "fight", "picked"), or nothing.
function ns.Boss() return boss, bossHow end
-- The boss killed last in this run, which the next one is counted from.
function ns.LastKill() return lastKilled end
-- What an item needs: its biomes, its places, and the kinds it is stronger against.
function ns.ItemNeeds(itemID) return Needs(itemID) end
function ns.BossName(key) return bossOf[key] and bossOf[key].name end
-- The dungeon or raid a boss is of: its map number.
function ns.BossInstance(key) return bossOf[key] and bossOf[key].instance end

-- Says which boss you are about to fight; the same one again takes that back.
function ns.PickBoss(key)
  pickedBoss = (key ~= pickedBoss and bossOf[key]) and key or nil
  Refresh()
end

-- Shows the mark on a button of the settings window, as it is drawn on an item: a preview.
function ns.Preview(button)
  local mark = MarkOf(button)
  if mark then
    mark:Show()
    ApplyPulse(mark)
  end
end

function ns.Restyle()
  for _, mark in ipairs(marks) do Style(mark) end
end

-- True when you have changed this value for this place or item.
function ns.Changed(subject, id, field, value)
  local own = db[subject][id]
  return type(own) == "table" and type(own[field]) == "table" and own[field][value] ~= nil
end

-- Turns one biome or kind on or off for a place or an item. Only what differs
-- from the built-in lists is kept.
function ns.Toggle(subject, id, field, value, name)
  local base = BaseSet(subject, id, field)[value] or false
  local now = not (EffectiveSet(subject, id, field)[value] or false)
  local own = db[subject][id] or {}
  own.name = name or own.name
  own[field] = own[field] or {}
  if now == base then own[field][value] = nil else own[field][value] = now end
  if not next(own.biomes or {}) and not next(own.kinds or {}) then own = nil end
  db[subject][id] = own
  Refresh()
end

function ns.Reset(subject, id)
  db[subject][id] = nil
  Refresh()
end

function ns.HasOwn(subject, id)
  return db[subject][id] ~= nil
end

function ns.CountOwn()
  local count = 0
  for _ in pairs(db.places) do count = count + 1 end
  for _ in pairs(db.items) do count = count + 1 end
  for _ in pairs(db.bosses) do count = count + 1 end
  return count
end

-- "Scholomance", "Haunted, Stronghold or City", "Undead (most of this place)": for /biome and the minimap button.
function ns.Summary()
  local here, biomes = {}, NamesOf(Members(active, ns.BIOME_NAMES), ns.BIOME_NAMES)
  for _, place in ipairs(seen) do here[#here + 1] = place.name end
  table.sort(here)
  local SAID = { target = " (your target)", place = " (most of this place)", bosses = " (bosses still alive here)",
    boss = boss and (" (boss: " .. bossOf[boss].name .. ")") or "" }
  local members, enemies, mixed = Members(kinds, ns.KIND_NAMES), {}, false
  for _, kind in ipairs(members) do
    if kindSource[kind] ~= kindSource[members[1]] then mixed = true end
  end
  for _, kind in ipairs(members) do
    enemies[#enemies + 1] = ns.KIND_NAMES[kind] .. (mixed and SAID[kindSource[kind]] or "")
  end
  local fighting
  if #enemies > 0 then
    fighting = table.concat(enemies, ", ") .. (mixed and "" or SAID[kindSource[members[1]]])
  elseif kindHidden then
    fighting = "the game hides what your target is here, and this place has no known kind"
  end
  return #here > 0 and table.concat(here, " / ") or "a place with no name",
    #biomes > 0 and table.concat(biomes, ", ") or "none known for this place", fighting
end

-------------------------------------------------------------------------------
-- Tooltips
-------------------------------------------------------------------------------
local function TooltipLine(tooltip, data)
  if not (db and db.tooltip) or type(data) ~= "table" or not tooltip or not tooltip.AddLine then return end
  local itemID = Plain(data.id)
  local color = ns.Accent()
  local function line(on, text)
    if on then tooltip:AddLine(text, color[1], color[2], color[3], true) else tooltip:AddLine(text, 0.6, 0.6, 0.6, true) end
  end
  local set = setOfItem[itemID]
  if set and not WornSet(itemID) then
    line(false, ("%s: its bonus needs %d pieces worn"):format(set.name, set.need))
  end
  local here = WorksHere(itemID)
  if here ~= nil then
    line(here, "Biome bonus " .. (here and "active" or "not active") .. " here (" .. HereText(itemID) .. ")")
  end
  local onTarget, said = WorksOnTarget(itemID)
  if onTarget ~= nil then
    local why
    if onTarget then
      if said == "bosses" then -- no boss picked: which of those ahead it is for
        local names = BossesFor(itemID)
        local more = #names > 4 and (" and " .. (#names - 4) .. " more") or ""
        for index = #names, 5, -1 do names[index] = nil end
        why = "for bosses here (" .. table.concat(names, ", ") .. more .. ")"
      else
        why = said == "target" and "active on your target"
          or said == "boss" and ("active (boss: " .. bossOf[boss].name .. ")") or "active (most of this place)"
      end
    else
      why = kindHidden and "the game hides what your target is here" or "not active now"
    end
    line(onTarget, "Bonus against " .. AgainstText(itemID) .. ": " .. why)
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
-- Every item you wear or carry, once.
local function OwnedItems()
  local owned, order = {}, {}
  local function add(itemID)
    itemID = Plain(itemID)
    if type(itemID) == "number" and not owned[itemID] then
      owned[itemID] = true
      order[#order + 1] = itemID
    end
  end
  for slotID = 1, 19 do add(GetInventoryItemID("player", slotID)) end
  if C_Container and C_Container.GetContainerNumSlots then
    for bag = 0, 4 do
      for slot = 1, Plain(C_Container.GetContainerNumSlots(bag)) or 0 do
        add(C_Container.GetContainerItemID(bag, slot))
      end
    end
  end
  return order
end

function ns.ItemName(itemID)
  local name = C_Item and C_Item.GetItemNameByID and Plain(C_Item.GetItemNameByID(itemID))
  return type(name) == "string" and name or ("item " .. itemID)
end

local function Status()
  Refresh()
  local here, biomes, fighting = ns.Summary()
  print(TITLE .. "you are in " .. here)
  print("  biomes: " .. biomes)
  if fighting then print("  enemies: " .. fighting) end
  if boss then
    local how = { target = "your target", fight = "this fight", picked = "picked by you" }
    print("  boss: " .. bossOf[boss].name .. " (" .. how[bossHow] .. ")")
  end
  local any = false
  for _, itemID in ipairs(OwnedItems()) do
    local works = Works(itemID)
    if works ~= nil then
      any = true
      local label = works and "|cff40ff66active|r"
        or (WorksHere(itemID) ~= nil and "|cff999999not here|r" or "|cff999999not now|r")
      print(("  %s %s (%s)"):format(label, ns.ItemName(itemID), NeedsText(itemID)))
    end
  end
  if not any then print("  you carry no item with a biome or creature bonus") end
  local own = ns.CountOwn()
  if own > 0 then print(("  %d of your own mappings in use"):format(own)) end
  if type(_G[MENU]) ~= "table" then print("  Forever Trinket Menu is not loaded: tooltips only") end
end

-- /biome target: what the client lets an addon know about your target, here
-- and now: its kind and rank, and the first lines of its tooltip.
local function TargetInfo()
  local function show(value)
    if issecretvalue and issecretvalue(value) then return "|cffff6060hidden|r" end
    return value == nil and "none" or tostring(value)
  end
  if not Plain(UnitExists("target")) then
    print(TITLE .. "no target (or the client hides whether there is one)")
    return
  end
  local kind, kindID = UnitCreatureType("target")
  local fighting = InCombatLockdown and InCombatLockdown()
  print(TITLE .. ("target kind: %s (id %s), rank: %s, %s"):format(show(kind), show(kindID),
    show(UnitClassification("target")), fighting and "in combat" or "out of combat"))
  local read = TooltipKind()
  print("  kind from its tooltip: " .. (read and ns.KIND_NAMES[read] or read == false and "one no item cares about"
    or "|cffff6060not readable|r"))
  pcall(function()
    local data = C_TooltipInfo and C_TooltipInfo.GetUnit and C_TooltipInfo.GetUnit("target")
    if issecretvalue and issecretvalue(data) then print("  tooltip: " .. show(data)) return end
    local lines = type(data) == "table" and data.lines
    if issecretvalue and issecretvalue(lines) or type(lines) ~= "table" then print("  tooltip lines: " .. show(lines)) return end
    for index = 1, math.min(#lines, 4) do
      local line = lines[index]
      print(("  tooltip line %d: %s"):format(index, (issecretvalue and issecretvalue(line)) and show(line) or show(line.leftText)))
    end
  end)
  print("  name: " .. show((UnitName("target")))) -- a boss is known by it where it can be read
end

-------------------------------------------------------------------------------
-- The recorder
-------------------------------------------------------------------------------
-- What the game still tells an addon about an enemy targeted inside a dungeon
-- or raid, and which fights it announces. Nobody outside Blizzard documents
-- this for WoW Forever, and recognising a boss before the pull depends on it.
-- Kept in the saved settings, on this computer only: the first RECORD_MAX
-- different enemies and RECORD_MAX fight events, then it stops by itself.
-- /biome record turns it off or on, /biome record clear empties it.
local RECORD_MAX = 60
local recordModel -- a model frame nobody sees: asked which model the target has

-- A value as it can be saved: itself, or the word for why not.
local function Reveal(value)
  if issecretvalue and issecretvalue(value) then return "hidden" end
  if value == nil then return "nil" end
  if type(value) == "table" or type(value) == "function" or type(value) == "userdata" then return type(value) end
  return value
end

local function Record(why)
  local probe = db.probe
  if probe.off or #probe.targets >= RECORD_MAX or not Plain((IsInInstance())) then return end
  if not (Plain(UnitExists("target")) and Plain(UnitCanAttack("player", "target"))) then return end
  local entry = { why = why, map = instanceID or 0, sub = Reveal(GetSubZoneText()),
    combat = (InCombatLockdown and InCombatLockdown()) and true or false }
  local function read(key, fn, ...)
    if type(fn) ~= "function" then return end
    local ok, first, second = pcall(fn, ...)
    entry[key] = ok and Reveal(first) or "error"
    if ok and second ~= nil then entry[key .. "2"] = Reveal(second) end
  end
  read("name", UnitName, "target")
  read("kind", UnitCreatureType, "target")
  read("family", UnitCreatureFamily, "target")
  read("rank", UnitClassification, "target")
  read("level", UnitLevel, "target")
  read("healthMax", UnitHealthMax, "target")
  read("health", UnitHealth, "target")
  read("powerType", UnitPowerType, "target")
  read("powerMax", UnitPowerMax, "target")
  read("sex", UnitSex, "target")
  read("bossMob", UnitIsBossMob, "target")
  read("guid", UnitGUID, "target")
  read("boss1", UnitExists, "boss1")
  read("model", function()
    recordModel = recordModel or CreateFrame("PlayerModel")
    recordModel:SetUnit("target")
    return recordModel:GetModelFileID()
  end)
  read("tip", function()
    local data = C_TooltipInfo.GetUnit("target")
    return Reveal(data.lines[1].leftText), Reveal(data.lines[2].leftText)
  end)
  -- The same enemy looked at twice in a row tells nothing new.
  local parts = {}
  for key, value in pairs(entry) do parts[#parts + 1] = key .. "=" .. tostring(value) end
  table.sort(parts)
  local same = table.concat(parts, ";")
  if same == probe.last then return end
  probe.last = same
  entry.at = time and time() or 0
  probe.targets[#probe.targets + 1] = entry
end

-- A fight starting or ending, as the game announces it (if it does).
local function RecordEvent(event, id, name, _, _, success)
  local probe = db.probe
  if probe.off or #probe.events >= RECORD_MAX then return end
  probe.events[#probe.events + 1] = { event = event, id = Reveal(id), name = Reveal(name), success = Reveal(success),
    map = instanceID or 0, sub = Reveal(GetSubZoneText()), at = time and time() or 0 }
end

SLASH_BIOMETRINKETS1 = "/biome"
SLASH_BIOMETRINKETS2 = "/biometrinkets"
SlashCmdList.BIOMETRINKETS = function(message)
  local command = (message or ""):lower():match("^%s*(%S*)")
  if command == "tooltip" then
    db.tooltip = not db.tooltip
    print(TITLE .. "tooltip line " .. (db.tooltip and "on" or "off"))
    Refresh()
  elseif command == "target" then
    TargetInfo()
  elseif command == "config" or command == "options" or command == "settings" then
    if ns.Open then ns.Open("settings") end
  elseif command == "minimap" then
    db.minimap.hide = not db.minimap.hide
    print(TITLE .. "minimap button " .. (db.minimap.hide and "hidden" or "shown"))
    if ns.ApplyMinimap then ns.ApplyMinimap() end
    Refresh()
  elseif command == "setups" or command == "setup" or command == "plan" then
    if ns.ToggleSetups then ns.ToggleSetups() end
  elseif command == "card" then
    if ns.ToggleCard then ns.ToggleCard() end
  elseif command == "record" then
    local probe = db.probe
    if (message or ""):lower():find("clear", 1, true) then
      probe.targets, probe.events, probe.last = {}, {}, nil
      print(TITLE .. "the recorder's notes are emptied")
    else
      probe.off = not probe.off or nil
      print(TITLE .. "recording what the game reveals about enemies in dungeons: " .. (probe.off and "off" or "on")
        .. (" (%d enemies, %d fight events noted; it stops at %d)"):format(#probe.targets, #probe.events, RECORD_MAX))
    end
  elseif command == "reset" then
    db.places, db.items, db.bosses = {}, {}, {}
    print(TITLE .. "your own mappings are gone; the built-in lists are back in use")
    Refresh()
  elseif command == "" then
    Status()
  else
    print(TITLE .. "/biome: where you are and which of your items work here. /biome config: settings and your own"
      .. " mappings. /biome target: what the client tells about your target. /biome tooltip, /biome minimap:"
      .. " turn the tooltip line or the minimap button on or off. /biome reset: drop your own mappings."
      .. " /biome setups: what to wear for which boss. /biome card: the next-boss card on or off.")
  end
end

-------------------------------------------------------------------------------
-- Events
-------------------------------------------------------------------------------
local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:SetScript("OnEvent", function(self, event, name, ...)
  if event == "ADDON_LOADED" then
    if name ~= ADDON then return end
    BiomeTrinketsDB = type(BiomeTrinketsDB) == "table" and BiomeTrinketsDB or {}
    db = BiomeTrinketsDB
    for key, value in pairs(Defaults()) do
      if type(db[key]) ~= type(value) then db[key] = value end
    end
    if not ns.COLORS[db.color] then db.color = "green" end
    if not ns.STYLE_NAMES[db.style] then db.style = "border" end
    db.size = math.max(1, math.min(ns.MAX_SIZE, math.floor(db.size)))
    if type(db.probe.targets) ~= "table" then db.probe.targets = {} end
    if type(db.probe.events) ~= "table" then db.probe.events = {} end
    NameAreas()
    HookTooltips()
    self:UnregisterEvent("ADDON_LOADED")
    for _, other in ipairs({ "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "ZONE_CHANGED", "ZONE_CHANGED_INDOORS",
      "ZONE_CHANGED_NEW_AREA", "PLAYER_EQUIPMENT_CHANGED", "PLAYER_REGEN_ENABLED", "PLAYER_TARGET_CHANGED",
      "ITEM_DATA_LOAD_RESULT", "GET_ITEM_INFO_RECEIVED", "ENCOUNTER_START", "ENCOUNTER_END", "BOSS_KILL" }) do
      pcall(self.RegisterEvent, self, other) -- an event this client does not have must not stop the rest
    end
    return
  end
  -- PLAYER_REGEN_ENABLED: marks that had to wait for the end of combat, and a
  -- target whose kind was hidden during it.
  if event == "ENCOUNTER_START" or event == "ENCOUNTER_END" or event == "BOSS_KILL" then
    RecordEvent(event, name, ...)
    if event == "ENCOUNTER_START" then Record("pull") end
  end
  if event == "ENCOUNTER_START" then
    fightBoss = bossOfEncounter[Plain(name)] -- name: here the encounter's number
  elseif event == "ENCOUNTER_END" then
    local _, _, _, success = ...
    if Plain(success) == 1 then -- dead: nothing to prepare for. After a wipe the boss stays, for the next try.
      local dead = bossOfEncounter[Plain(name)] or fightBoss
      if pickedBoss == fightBoss or pickedBoss == dead then pickedBoss = nil end
      fightBoss = nil
      if dead then killed[dead], lastKilled, db.run.last = true, dead, dead end
    end
  elseif event == "BOSS_KILL" then -- the same news by another road
    local dead = bossOfEncounter[Plain(name)]
    if dead then
      killed[dead], lastKilled, db.run.last = true, dead, dead
      if fightBoss == dead then fightBoss = nil end
      if pickedBoss == dead then pickedBoss = nil end
    end
  end
  if event == "ITEM_DATA_LOAD_RESULT" or event == "GET_ITEM_INFO_RECEIVED" then
    -- These arrive for every item anything asks about: only one we are waiting for matters.
    if not waiting[Plain(name)] then return end
    waiting[Plain(name)] = nil
  end
  if event == "PLAYER_LOGIN" and ns.OnLogin then ns.OnLogin() end -- every addon is loaded by now
  Refresh()
  if event == "PLAYER_TARGET_CHANGED" then Record("target") end
end)
