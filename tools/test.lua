-- Offline check of the Biome Trinkets addon under Lua 5.1 with a stand-in for the game and for Forever Trinket
-- Menu. It proves the lookups, the raid logic and the marking, not that the client or the other addon behave as
-- the stand-ins do. Run through tools\test.py. WITH_MENU is false for the run without the menu.
local DATA, AREAS, MAIN, HUD, OPTIONS, WITH_MENU = ...

-- Secret values: any use of one but passing it on raises, as in game. type() still calls them a string and a
-- number, so only issecretvalue tells.
local function Secret()
  return setmetatable({}, { __tostring = function() error("secret used") end,
    __index = function() error("secret indexed") end })
end
local SECRET, SECRET_ID = Secret(), Secret()
function issecretvalue(v) return rawequal(v, SECRET) or rawequal(v, SECRET_ID) end
local rawtype = type
function type(v)
  if rawequal(v, SECRET) then return "string" end
  if rawequal(v, SECRET_ID) then return "number" end
  return rawtype(v)
end

local game = {
  zone = "Wetlands", subzone = "", minimap = nil, instance = nil, map = nil, difficulty = 0, combat = false,
  worn = {},        -- slot -> item ID
  bags = {},        -- list of item IDs in bag 0
  slots = {},       -- item ID -> where it is worn, when not a trinket
  tooltips = {},    -- item ID -> list of lines
  names = {},
  loading = {},     -- item ID -> true: the client does not have its text yet
  requested = {},   -- item IDs the addon asked the client to load
  lock = {},        -- encounter ID -> true: dead on this lockout, as the raid lock says
  lockAsked = {},   -- the last arguments the raid lock was asked with
  -- What this client calls some areas: raid areas the English lists do not have, and two zones in German.
  areaNames = {
    [11] = "Sumpfland", [15] = "D\195\188stermarschen", [616] = "Mount Hyjal", [2159] = "Onyxia's Lair",
    [16597] = "Hyjal Summit", [16587] = "Southern Peaks", [16590] = "Verdant Labyrinth", [16805] = "The Undergrove",
    [16871] = "The Barrow Deeps", [17180] = "The Barrow Deeps", [17179] = "Shimmering Cavern",
  },
}

local function Widget(protected)
  local w = { scripts = {}, events = {}, shown = true, level = 1, protected = protected, alpha = 1 }
  function w:SetScript(name, fn) self.scripts[name] = fn end
  function w:SetText(text) self.text = text end
  function w:GetText() return self.text end
  function w:GetStringWidth() return #(self.text or "") * 6 end
  function w:SetTexture(texture) self.texture = texture end
  function w:SetAlpha(alpha) self.alpha = alpha end
  function w:SetSize(width, height) self.width, self.height = width, height end
  function w:SetPoint(point, _, relPoint, x, y) self.point = { point, relPoint, x, y } end
  function w:SetWidth(width) self.width = width end
  function w:SetHeight(height) self.height = height end
  function w:GetWidth() return self.width or 0 end
  function w:GetHeight() return self.height or 0 end
  function w:GetPoint() return "TOPLEFT", nil, "TOPLEFT", 40, -200 end
  function w:CreateFontString() return Widget() end
  function w:CreateTexture() return Widget() end
  function w:Show() self.shown = true; if self.scripts.OnShow then self.scripts.OnShow(self) end end
  function w:Hide()
    local was = self.shown
    self.shown = false
    if was and self.scripts.OnHide then self.scripts.OnHide(self) end
  end
  function w:SetShown(on) self.shown = on and true or false end
  function w:IsShown() return self.shown end
  function w:EnableMouse(on) self.mouse = on and true or false end
  function w:IsProtected() return self.protected and true or false end
  function w:GetFrameLevel() return self.level end
  function w:SetFrameLevel(level) self.level = level end
  function w:RegisterEvent(e) self.events[e] = true end
  function w:UnregisterEvent(e) self.events[e] = nil end
  -- Setters do nothing; any other unknown field is nil, as on a real frame.
  return setmetatable(w, { __index = function(_, key)
    if rawtype(key) == "string" and (key:find("^Set") or key:find("^Clear") or key:find("^Register")
      or key:find("^Start") or key:find("^Stop")) then
      return function() end
    end
    return nil
  end })
end

local frames = {}
function CreateFrame(_, name, parent)
  if parent and parent.protected and game.combat then error("frame made on a protected button in combat") end
  local f = Widget()
  frames[#frames + 1] = f
  if name then _G[name] = f end
  return f
end
function hooksecurefunc(object, method, fn)
  local original = object[method]
  object[method] = function(...)
    local a, b, c = original(...)
    fn(...)
    return a, b, c
  end
end
SlashCmdList = {}
local printed = {}
function print(...) printed[#printed + 1] = table.concat({ ... }, " ") end

function GetRealZoneText() return game.zone end
function GetZoneText() return game.zone end
function GetSubZoneText() return game.subzone end
function GetMinimapZoneText() if game.minimap ~= nil then return game.minimap end return game.subzone ~= "" and game.subzone or game.zone end
function IsInInstance() return game.instance ~= nil, game.instance and "raid" or "none" end
function GetInstanceInfo()
  return game.instance or "Kalimdor", game.instance and "raid" or "none", game.difficulty, "", 20, 0, false, game.map or 1
end
function InCombatLockdown() return game.combat end
local raidInfoAsked = 0
function RequestRaidInfo() raidInfoAsked = raidInfoAsked + 1 end
C_Map = { GetAreaInfo = function(areaID) return game.areaNames[areaID] end }
C_RaidLocks = { IsEncounterComplete = function(mapID, id, difficulty)
  game.lockAsked = { mapID, id, difficulty }
  if rawequal(game.lock[id], SECRET) then return SECRET end
  return game.lock[id] == true
end }
function GetInventoryItemID(_, slot) return game.worn[slot] end
C_Container = {
  GetContainerNumSlots = function(bag) return bag == 0 and #game.bags or 0 end,
  GetContainerItemID = function(_, slot) return game.bags[slot] end,
}
C_Item = {
  GetItemNameByID = function(id) return game.names[id] end, GetItemIconByID = function(id) return id end,
  IsItemDataCachedByID = function(id) return not game.loading[id] end,
  GetItemInfoInstant = function(id) return id, "Armor", "Miscellaneous", game.slots[id] or "INVTYPE_TRINKET" end,
  RequestLoadItemDataByID = function(id) game.requested[id] = true end,
}
UIParent, GameTooltip = Widget(), Widget()
C_TooltipInfo = {
  GetItemByID = function(id)
    local lines = game.tooltips[id]
    if not lines then return nil end
    local data = { id = id, lines = {} }
    for i, text in ipairs(lines) do data.lines[i] = { leftText = text } end
    return data
  end,
}
Enum = { TooltipDataType = { Item = 0 } }
local tooltipCalls = {}
TooltipDataProcessor = { AddTooltipPostCall = function(_, fn) tooltipCalls[#tooltipCalls + 1] = fn end }

-- Forever Trinket Menu, as far as this addon touches it.
local REED, WIND, HEART, UTHER, HEROISM, BAND, PLAIN = 12930, 11819, 249469, 11302, 19287, 285089, 55555
local RUNE, EMBLEM, CANNON, SEAL, COLLAR, RING = 19120, 22268, 13382, 13209, 281598, 287043
local SCANNED, AREA_WORD = 999001, 999002
local menu
if WITH_MENU then
  menu = { slotButtons = { [13] = Widget(true), [14] = Widget(true) }, list = {}, pinnedItems = {} }
  local function fill(frame, items)
    for index, id in ipairs(items) do
      frame.buttons[index] = frame.buttons[index] or Widget()
      frame.buttons[index].item = { id = id }
      frame.buttons[index]:Show()
    end
    for index = #items + 1, #frame.buttons do frame.buttons[index]:Hide() end
  end
  function menu:ShowItemMenu()
    self.itemMenu = self.itemMenu or { buttons = {} }
    fill(self.itemMenu, self.list)
  end
  function menu:RefreshPinned()
    self.pinned = self.pinned or { buttons = {} }
    fill(self.pinned, self.pinnedItems)
  end
  ForeverTrinketMenuEventFrame = menu
end

local ns = {}
assert(loadstring(DATA, "@Data.lua"))("BiomeTrinkets", ns)
assert(loadstring(AREAS, "@Areas.lua"))("BiomeTrinkets", ns)
assert(loadstring(MAIN, "@BiomeTrinkets.lua"))("BiomeTrinkets", ns)
assert(loadstring(HUD, "@Hud.lua"))("BiomeTrinkets", ns)
assert(loadstring(OPTIONS, "@Options.lua"))("BiomeTrinkets", ns)

-- As the client does: an event reaches every frame that asked for it, in the order the frames were made.
local function Fire(event, ...)
  for _, frame in ipairs(frames) do
    if frame.events[event] and frame.scripts.OnEvent then frame.scripts.OnEvent(frame, event, ...) end
  end
end
local checks = 0
local function Check(what, got, want)
  checks = checks + 1
  if got ~= want then error(("%s: got %s, want %s"):format(what, tostring(got), tostring(want)), 2) end
end
local function Marked(button)
  local mark = rawget(button, "BiomeTrinketsMark")
  return mark ~= nil and mark.shown == true
end
local function Go(zone, subzone, instance, map)
  game.zone, game.subzone, game.instance, game.map = zone, subzone or "", instance, map
  Fire("ZONE_CHANGED_NEW_AREA")
end
local function Tooltip(itemID)
  local tip = { lines = {} }
  function tip:AddLine(text, r, g) self.lines[#self.lines + 1] = { text = text, r = r, g = g } end
  for _, fn in ipairs(tooltipCalls) do fn(tip, { id = itemID }) end
  return tip.lines
end
local function Names(list)
  local out = {}
  for _, entry in ipairs(list) do out[#out + 1] = entry.boss.name end
  return table.concat(out, ", ")
end
local function Has(set, value) return set[value] == true end

-------------------------------------------------------------------------------
-- The data holds together.
-------------------------------------------------------------------------------
for itemID, biomes in pairs(ns.BIOME_ITEMS) do
  for _, biome in ipairs(biomes) do Check("item " .. itemID .. " names a real biome", ns.BIOME_NAMES[biome] ~= nil, true) end
end
for biome in pairs(ns.BIOME_NAMES) do
  Check(biome .. " has a place list", rawtype(ns.BIOME_PLACES[biome]), "table")
  Check(biome .. " has tooltip words", rawtype(ns.BIOME_WORDS[biome]), "table")
  Check(biome .. " has a short name", rawtype(ns.BIOME_SHORT[biome]), "string")
end
for alias, place in pairs(ns.PLACE_ALIASES) do
  local known = false
  for _, list in pairs(ns.BIOME_PLACES) do
    for _, name in ipairs(list) do if name == place then known = true end end
  end
  Check("alias " .. alias .. " points at a listed place", known, true)
end
local ids = {}
for mapID, raid in pairs(ns.RAIDS) do
  Check(raid.name .. " has its own area", rawtype(raid.area), "number")
  local here = {}
  for _, boss in ipairs(raid.bosses) do here[boss.id] = true end
  for _, boss in ipairs(raid.bosses) do
    Check("encounter " .. boss.id .. " is listed once", ids[boss.id], nil)
    ids[boss.id] = mapID
    Check(boss.name .. " has creatures", #boss.npcs > 0, true)
    Check(boss.name .. " has kinds", #boss.kinds > 0, true)
    for _, kind in ipairs(boss.kinds) do Check(boss.name .. "'s kind " .. kind .. " is known", ns.KIND_NAMES[kind] ~= nil, true) end
    for _, need in ipairs(boss.after or {}) do Check(boss.name .. " waits for a boss of its raid", here[need], true) end
    if boss.area and boss.area ~= raid.area then
      Check(boss.name .. "'s area lies in its raid's", ns.AREA_PARENTS[boss.area], raid.area)
    end
  end
end

-------------------------------------------------------------------------------
-- Login. Settings of earlier versions go; damaged ones are made whole.
-------------------------------------------------------------------------------
Fire("ADDON_LOADED", "SomethingElse")
Check("other addon's load is ignored", BiomeTrinketsDB, nil)
BiomeTrinketsDB = { style = "border", places = {}, probe = { targets = {} }, setups = {}, hud = { mode = "nope" },
  presets = { [3348] = { RUNE } }, seen = "bad" }
Fire("ADDON_LOADED", "BiomeTrinkets")
Check("an earlier version's settings are dropped", BiomeTrinketsDB.style, nil)
Check("and its recorder's notes", BiomeTrinketsDB.probe, nil)
Check("a damaged card setting falls back", BiomeTrinketsDB.hud.mode, "fade")
Check("chosen trinkets are kept", BiomeTrinketsDB.presets[3348][1], RUNE)
Check("damaged notes start empty", rawtype(BiomeTrinketsDB.seen), "table")
BiomeTrinketsDB.presets = {}
Fire("PLAYER_LOGIN")
Fire("PLAYER_ENTERING_WORLD")
Check("the raid lock is asked for, fresh", raidInfoAsked > 0, true)

-------------------------------------------------------------------------------
-- Where you are.
-------------------------------------------------------------------------------
Go("Wetlands")
Check("Wetlands: Marsh and Swamp", Has(ns.Active(), "marsh"), true)
Check("Wetlands: not Mountainous", Has(ns.Active(), "mountain"), false)
Go("Sumpfland")
Check("Wetlands under its German name, from its area ID", Has(ns.Active(), "marsh"), true)
Go("Stranglethorn Vale", "Booty Bay")
Check("a listed subzone adds its biomes (Booty Bay: Stronghold or City)", Has(ns.Active(), "city"), true)
Check("and the zone keeps its own (Mountainous)", Has(ns.Active(), "mountain"), true)
Go("Sunken Temple", "", "Sunken Temple")
Check("a dungeon known only by its other name: Haunted", Has(ns.Active(), "haunted"), true)
Go("Hall of Blackhand", "", "Scholomance")
Check("a room name nobody lists: the instance's name counts (Scholomance: Haunted)", Has(ns.Active(), "haunted"), true)
Go("Deadmines", "", "Deadmines")
Check("a dungeon without its 'The': Cavernous", Has(ns.Active(), "cavern"), true)
-- A raid's areas, known only by ID. Its own name is also the name of an area inside it (The Barrow Deeps).
Go("The Barrow Deeps", "", "The Barrow Deeps", 3052)
Check("The Barrow Deeps: the raid's own biome (Cavernous)", Has(ns.Active(), "cavern"), true)
Check("the zone's name brings no inner area's biome of the same name (Haunted)", Has(ns.Active(), "haunted"), false)
Go("The Barrow Deeps", "The Barrow Deeps", "The Barrow Deeps", 3052)
Check("in the inner area of that name: Haunted", Has(ns.Active(), "haunted"), true)
Go("The Barrow Deeps", "Shimmering Cavern", "The Barrow Deeps", 3052)
Check("a subzone known only by ID: Snowy", Has(ns.Active(), "snowy"), true)
Check("with the raid's own: Cavernous", Has(ns.Active(), "cavern"), true)
game.minimap = "The Rootspire"
Go("Hyjal Summit", "", "Hyjal Summit", 2981)
Check("Hyjal Summit: Forest and Grassland", Has(ns.Active(), "forest"), true)
Check("a minimap name in no list adds nothing", Has(ns.Active(), "haunted"), false)
game.minimap = nil
game.zone, game.subzone, game.instance, game.map = SECRET, SECRET, nil, nil
Fire("ZONE_CHANGED")
Check("hidden place names: no biome, no error", next(ns.Active()), nil)

-------------------------------------------------------------------------------
-- Items: their bonus from the lists, the game's tables, or their own tooltip.
-------------------------------------------------------------------------------
Check("a biome item", Has(ns.Bonus(REED).biomes, "marsh"), true)
Check("a kind item listed by hand", Has(ns.Bonus(CANNON).kinds, "undead"), true)
Check("a kind item from the game's tables", Has(ns.Bonus(EMBLEM).kinds, "dragonkin"), true)
Check("an item of named places has no biome", next(ns.Bonus(BAND).biomes), nil)
Check("a place item's areas", Has(ns.Bonus(COLLAR).areas, 16597), true)
Check("a plain item has no bonus", ns.Bonus(PLAIN), nil)
Check("a hidden item ID has none", ns.Bonus(SECRET_ID), nil)
game.tooltips[SCANNED] = { "Trinket", "Equip: Increases frost damage by 20. This effect is doubled in Snowy areas." }
game.tooltips[AREA_WORD] = { "Trinket", "Use: Burns every enemy in the area of the desert wind." }
Check("an unlisted item read from its tooltip", Has(ns.Bonus(SCANNED).biomes, "snowy"), true)
Check("'the area of the desert wind' is not 'Desert areas'", ns.Bonus(AREA_WORD), nil)
game.tooltips[999003] = { "Trinket", "Equip: Increases attack power by 30 in Strongholds and Cities." }
Check("a biome named without 'areas'", Has(ns.Bonus(999003).biomes, "city"), true)
game.tooltips[999010] = { "Trinket", "Equip: +150 Attack Power when fighting Undead and Demons." }
game.tooltips[999011] = { "Trinket", "Use: Summons a Fire Elemental to fight for you for 1 min." }
game.tooltips[999012] = { "Trinket", "Equip: Increases stamina by 10. Strong against nothing. Undead hate it." }
Check("'when fighting' a kind", Has(ns.Bonus(999010).kinds, "demon"), true)
Check("a kind named without being fought: no bonus", ns.Bonus(999011), nil)
Check("a kind in another sentence than 'against': no bonus", ns.Bonus(999012), nil)
-- An item whose text the client has not loaded yet is read again when it arrives (seen in game, 2026-12-06).
local LATE = 999030
game.loading[LATE], game.tooltips[LATE] = true, { "Trinket" }
Check("text not loaded yet: no bonus", ns.Bonus(LATE), nil)
Check("and the client was asked for it", game.requested[LATE], true)
game.loading[LATE], game.tooltips[LATE] = nil, { "Trinket", "Equip: Spell damage is doubled against Dragonkin." }
Check("the earlier 'no' was not kept", Has(ns.Bonus(LATE).kinds, "dragonkin"), true)
game.tooltips[999031] = { "Trinket", SECRET }
Check("a hidden line: no bonus, no error", ns.Bonus(999031), nil)
game.tooltips[999031] = { "Trinket", "Equip: Increases attack power in Volcanic areas." }
Check("readable later: recognised", Has(ns.Bonus(999031).biomes, "volcanic"), true)
-- Armour sets count once enough pieces are worn (Rotmender's Raiment: 4 for Haunted and Wasteland).
local ROT = { 286978, 286980, 271207, 271214 }
game.worn[1], game.worn[3], game.worn[5] = ROT[1], ROT[2], ROT[3]
Go("Stratholme", "", "Stratholme")
Check("three pieces of four: no bonus yet", ns.Works(ROT[1]), nil)
Check("its tooltip says what is missing", Tooltip(ROT[1])[1].text, "Rotmender's Raiment: its bonus needs 4 pieces worn")
game.worn[7] = ROT[4]
Fire("PLAYER_EQUIPMENT_CHANGED")
Check("four pieces in Stratholme: active", ns.Works(ROT[1]), true)
game.worn[8], game.worn[9] = 285331, 285330 -- Blessing of Kalimdor: 2 pieces, The Barrens and Stonetalon Mountains
Go("The Barrens")
Check("a set of named places, in one of them", ns.Works(285331), true)
Check("its tooltip names them", Tooltip(285331)[1].text, "Biome bonus active here (The Barrens, Stonetalon Mountains)")
game.worn[9] = nil
Fire("PLAYER_EQUIPMENT_CHANGED")
Check("one piece is not enough", ns.Works(285331), nil)
Check("and its tooltip says so", Tooltip(285331)[1].text, "Blessing of Kalimdor: its bonus needs 2 pieces worn")
for slot = 1, 10 do game.worn[slot] = nil end
Fire("PLAYER_EQUIPMENT_CHANGED")

-------------------------------------------------------------------------------
-- Tooltips outside a raid.
-------------------------------------------------------------------------------
Go("Wetlands")
local lines = Tooltip(REED)
Check("tooltip: active line", lines[1].text, "Biome bonus active here (Marsh and Swamp)")
Check("tooltip: active line is green", lines[1].g, 1)
Check("tooltip: elsewhere", Tooltip(WIND)[1].text, "Biome bonus not active here (Mountainous)")
Check("tooltip: two biomes", Tooltip(UTHER)[1].text, "Biome bonus not active here (Haunted, Wasteland)")
Check("tooltip: a place item names its places", Tooltip(BAND)[1].text,
  "Biome bonus not active here (Dustwallow Marsh, Swamp of Sorrows)")
Check("tooltip: a kind outside a raid is grey", Tooltip(CANNON)[1].text, "Bonus against Undead")
Check("tooltip: nothing on a plain item", #Tooltip(PLAIN), 0)
Check("tooltip: nothing for a hidden item ID", #Tooltip(SECRET_ID), 0)

-------------------------------------------------------------------------------
-- Your trinkets: those with a bonus, worn first; other slots are not trinkets.
-------------------------------------------------------------------------------
game.slots[RING] = "INVTYPE_FINGER"
game.worn[13], game.worn[14] = RUNE, PLAIN
game.bags = { HEART, SECRET_ID, EMBLEM, RING, SEAL, RUNE, COLLAR, CANNON }
Fire("BAG_UPDATE_DELAYED")
local owned = ns.Owned()
Check("worn trinket first", owned[1].id, RUNE)
Check("and marked worn", owned[1].worn, true)
Check("a plain trinket is left out, a hidden ID skipped", owned[2].id, HEART)
Check("a carried one is not worn", owned[2].worn, false)
local listedRing = false
for _, item in ipairs(owned) do listedRing = listedRing or item.id == RING end
Check("a ring is no trinket", listedRing, false)
Check("each once (the worn one is in the bags too)", #owned, 6)

-------------------------------------------------------------------------------
-- The raid: who is next.
-------------------------------------------------------------------------------
local card = function() return ns.Card() end
Go("Hyjal Summit", "", "Hyjal Summit", 2981)
Check("in Hyjal Summit", (ns.Raid()), 2981)
local next1 = ns.Upcoming()
Check("first: Bandalar", next1[1].boss.name, "Bandalar, Summit Guardian")
Check("then the first boss of each wing, not two of one (seen in game, 2026-12-16)",
  Names({ next1[2], next1[3], next1[4] }), "Old Gloomlurker, Ancient of Decay, Priestess of the Eclipse")
Check("the raid lock was asked about this raid's difficulty", game.lockAsked[1] == 2981 and game.lockAsked[3], 0)
Check("the card shows in a raid", card().shown, true)
Check("its first row names Bandalar", select(2, ns.Card())[1].name.text, "Bandalar, Summit Guardian")
-- Bandalar dies: each wing's first boss is next.
Fire("ENCOUNTER_START", 3337, "Bandalar, Summit Guardian", 0, 20)
Check("a fight: that boss first", ns.Upcoming()[1].boss.name, "Bandalar, Summit Guardian")
Check("and alone on the card", card().height, 22 + 32)
Check("the card shows the fight", card().title.text:find("fighting", 1, true) ~= nil, true)
Fire("ENCOUNTER_END", 3337, "Bandalar, Summit Guardian", 0, 20, 1)
Check("Bandalar dead: the three wings' first bosses lead",
  Names({ ns.Upcoming()[1], ns.Upcoming()[2], ns.Upcoming()[3] }), "Old Gloomlurker, Ancient of Decay, Priestess of the Eclipse")
Check("the last three still wait", ns.Upcoming()[#ns.Upcoming()].boss.name, "The Wild King")
-- In a wing, its bosses lead, in the order they are met.
Go("Hyjal Summit", "Southern Peaks", "Hyjal Summit", 2981)
Check("in Southern Peaks: its bosses lead",
  Names({ ns.Upcoming()[1], ns.Upcoming()[2], ns.Upcoming()[3] }), "Priestess of the Eclipse, The Restoration of Ala'ro, Tracker Stillwind")
-- A wipe keeps the boss first.
Fire("ENCOUNTER_START", 3341, "Priestess of the Eclipse", 0, 20)
Check("the pull's subzone is noted", BiomeTrinketsDB.seen[3341].sub, "Southern Peaks")
Fire("ENCOUNTER_END", 3341, "Priestess of the Eclipse", 0, 20, 0)
Go("Hyjal Summit", "", "Hyjal Summit", 2981)
Check("after a wipe, out of the wing: still first", ns.Upcoming()[1].boss.name, "Priestess of the Eclipse")
-- The raid lock says who is dead, also for a kill not seen (another night, a reload).
game.lock[3338], game.lock[3345], game.lock[3346] = true, true, true
game.lock[3344], game.lock[3339], game.lock[3340] = true, true, true
game.lock[3341], game.lock[3342], game.lock[3343] = true, true, true
Fire("UPDATE_INSTANCE_INFO")
Check("every wing dead: the Council", ns.Upcoming()[1].boss.name, "Council of Thorns")
Check("the lock's word on Bandalar is not needed: seen killed", game.lock[3337], nil)
game.lock[3347] = true
Fire("UPDATE_INSTANCE_INFO")
Check("then Nythus", ns.Upcoming()[1].boss.name, "Nythus the Dreambound")
game.lock[3338] = SECRET
Fire("UPDATE_INSTANCE_INFO")
Check("a hidden answer from the lock counts as alive", ns.Upcoming()[1].boss.name, "Old Gloomlurker")
game.lock[3338] = true
Fire("ENCOUNTER_START", SECRET_ID, SECRET, 0, 20)
Check("a hidden encounter ID changes nothing", ns.Upcoming()[1].boss.name, "Nythus the Dreambound")
-- Leaving forgets the kills seen, not the lock's.
Go("Mount Hyjal")
Check("out of the raid: none", (ns.Raid()), nil)
Check("the card hides outside a raid", card().shown, false)
Go("Hyjal Summit", "", "Hyjal Summit", 2981)
Check("back in: Bandalar's kill was only seen, not locked", ns.Upcoming()[1].boss.name, "Bandalar, Summit Guardian")
game.lock[3337] = true
Fire("UPDATE_INSTANCE_INFO")
Check("the lock says so: Nythus again", ns.Upcoming()[1].boss.name, "Nythus the Dreambound")
-- The lock is asked outside the raid too (the window lists who is dead).
Go("Mount Hyjal")
Check("outside, the window's list knows the dead", ns.Bosses(2981)[1].dead, true)
Check("and asks for any difficulty", game.lockAsked[3], nil)

-------------------------------------------------------------------------------
-- Where a boss is fought, and what fits it.
-------------------------------------------------------------------------------
local hyjal, barrow = ns.RAIDS[2981].bosses, ns.RAIDS[3052].bosses
local function Boss(list, name)
  for _, boss in ipairs(list) do if boss.name == name then return boss end end
end
local nythus, gharalis, stillwind = Boss(hyjal, "Nythus the Dreambound"), Boss(hyjal, "Gharalis the Abyssal"), Boss(hyjal, "Tracker Stillwind")
Check("Nythus: the raid's biomes", ns.BossLine(nythus, 2981), "Dragonkin  \194\183  Forest, Mountain")
Check("Gharalis: its wing's too", ns.BossLine(gharalis, 2981), "Undead  \194\183  Cavern, Forest, Haunted, Marsh, Mountain")
Check("Tracker Stillwind: Snowy from Southern Peaks", ns.BossLine(stillwind, 2981), "Humanoid  \194\183  Forest, Mountain, Snowy")
local chillhowl = Boss(barrow, "Chillhowl")
Check("a boss whose subzone is not known: the raid's, and '+?'", ns.BossLine(chillhowl, 3052), "Beast  \194\183  Cavern +?")
BiomeTrinketsDB.seen[3491] = { sub = "Shimmering Cavern" }
Check("once pulled there: that subzone's", ns.BossLine(chillhowl, 3052), "Beast  \194\183  Cavern, Snowy")
-- Two open bosses known to share a subzone: the first leads, the second waits behind the other parts' first.
BiomeTrinketsDB.seen[3486] = { sub = "Shimmering Cavern" }
for _, id in ipairs({ 3491, 3486, 3489, 3483, 3484 }) do BiomeTrinketsDB.seen[id] = { sub = "Shimmering Cavern" } end
Check("an open boss before one behind the door, even of another part",
  Names({ ns.Upcoming(3052)[1], ns.Upcoming(3052)[2], ns.Upcoming(3052)[3] }), "Chillhowl, Elder Tangleclaw, Khalith the Dreadspinner")
for _, id in ipairs({ 3489, 3483, 3484 }) do BiomeTrinketsDB.seen[id] = nil end
Check("the Barrow Deeps from outside: one boss a part",
  Names({ ns.Upcoming(3052)[1], ns.Upcoming(3052)[2], ns.Upcoming(3052)[3] }), "Chillhowl, Khalith the Dreadspinner, Well of Sorrow")
BiomeTrinketsDB.seen[3486] = nil
BiomeTrinketsDB.seen[stillwind.id] = { sub = "Moonwell Ledge" }
Check("pulled in a room the tables do not have: the listed subzone stays", ns.BossLine(stillwind, 2981),
  "Humanoid  \194\183  Forest, Mountain, Snowy")
BiomeTrinketsDB.seen[stillwind.id] = { sub = "The Undergrove" }
Check("pulled in another area of the tables: that one", ns.BossLine(stillwind, 2981),
  "Humanoid  \194\183  Cavern, Forest, Haunted, Marsh, Mountain")
BiomeTrinketsDB.seen[stillwind.id] = nil
Check("a kind item fits its kind", ns.Fits(EMBLEM, nythus, 2981), "kind")
Check("a place item fits a raid in its place (Mount Hyjal)", ns.Fits(COLLAR, nythus, 2981), "place")
Check("a biome item fits a boss of its biome", ns.Fits(HEART, stillwind, 2981), "biome")
Check("not one of another wing", ns.Fits(HEART, gharalis, 2981), nil)
local forGharalis = ns.ForBoss(gharalis, 2981, 3)
Check("for Gharalis: the Undead item first", forGharalis[1].id, SEAL)
Check("then the other Undead one", forGharalis[2].id, CANNON)
Check("then the place item, before a biome's", forGharalis[3].id, COLLAR)
Check("at most as many as asked", #forGharalis, 3)
-- Trinkets you chose for a boss come first, two at most.
ns.TogglePreset(nythus.id, HEART)
Check("a chosen trinket leads", ns.ForBoss(nythus, 2981)[1].why, "preset")
ns.TogglePreset(nythus.id, RUNE)
ns.TogglePreset(nythus.id, CANNON)
Check("a third takes the second's place", ns.Preset(nythus.id)[2], CANNON)
Check("two at most", #ns.Preset(nythus.id), 2)
Check("a chosen one is not listed again", ns.ForBoss(nythus, 2981)[3].id ~= HEART, true)
ns.TogglePreset(nythus.id, HEART)
Check("chosen again: taken out", ns.Preset(nythus.id)[1], CANNON)
ns.TogglePreset(nythus.id, CANNON)
Check("none left: nothing saved", BiomeTrinketsDB.presets[nythus.id], nil)

-------------------------------------------------------------------------------
-- The card.
-------------------------------------------------------------------------------
Go("Hyjal Summit", "", "Hyjal Summit", 2981) -- everyone but Nythus and The Wild King is dead
Check("the card lists the bosses left", card().title.text, "Hyjal Summit")
Check("its height fits two bosses", card().height, 22 + 2 * 32)
game.worn[13] = EMBLEM
Fire("PLAYER_EQUIPMENT_CHANGED")
Check("the card's height is unchanged by gear", card().height, 22 + 2 * 32)
for id in pairs(game.lock) do game.lock[id] = nil end
Fire("UPDATE_INSTANCE_INFO")
Check("three bosses at most", card().height, 22 + 3 * 32)
-- In combat: stays, fades or hides; off is off.
game.combat = true
Fire("PLAYER_REGEN_DISABLED")
Check("fades in combat by default", card().alpha, 0.35)
BiomeTrinketsDB.hud.mode = "hide"
Fire("PLAYER_REGEN_DISABLED")
Check("or hides", card().shown, false)
BiomeTrinketsDB.hud.mode = "show"
Fire("PLAYER_REGEN_DISABLED")
Check("or stays", card().alpha == 1 and card().shown, true)
game.combat = false
Fire("PLAYER_REGEN_ENABLED")
BiomeTrinketsDB.hud.mode = "off"
ns.Refresh()
Check("off: hidden out of combat too", card().shown, false)
BiomeTrinketsDB.hud.mode = "fade"
ns.Refresh()
Check("locked: clicks pass through", card().mouse, false)
-- Moving it: shown outside a raid while unlocked, its place kept.
Go("Mount Hyjal")
BiomeTrinketsDB.hud.locked = false
ns.Refresh()
Check("unlocked: shown outside a raid, to be moved", card().shown, true)
Check("and takes the mouse", card().mouse, true)
card().scripts.OnDragStop(card())
Check("its new place is kept", BiomeTrinketsDB.hud.point[3], 40)
ns.ResetCard()
Check("and can be put back", BiomeTrinketsDB.hud.point, nil)
BiomeTrinketsDB.hud.locked = true
ns.Refresh()
Check("locked again: hidden outside a raid", card().shown, false)

-------------------------------------------------------------------------------
-- Marks in Forever Trinket Menu.
-------------------------------------------------------------------------------
if WITH_MENU then
  game.worn[13], game.worn[14] = REED, PLAIN
  menu.list = { REED, WIND, PLAIN }
  Go("Wetlands")
  menu:ShowItemMenu()
  local list = menu.itemMenu.buttons
  Check("Wetlands: Briarwood Reed marked", Marked(list[1]), true)
  Check("Wetlands: Second Wind not marked", Marked(list[2]), false)
  Check("a plain trinket gets no mark frame at all", rawget(list[3], "BiomeTrinketsMark"), nil)
  menu.pinnedItems = { REED, WIND, HEART }
  menu:RefreshPinned()
  Go("Dun Morogh")
  local pinned = menu.pinned.buttons
  Check("riding on: the open list follows", Marked(list[1]), false)
  Check("Dun Morogh: Second Wind marked", Marked(list[2]), true)
  Check("Dun Morogh: pinned Frozen Heart marked (Snowy)", Marked(pinned[3]), true)
  Check("worn Reed not marked here", Marked(menu.slotButtons[13]), false)
  Go("Wetlands")
  Check("worn Reed marked on the bar", Marked(menu.slotButtons[13]), true)
  Check("a bar button has its mark made ahead of need", rawget(menu.slotButtons[14], "BiomeTrinketsMark") ~= nil, true)
  -- A bar button first met in combat (a /reload during a fight) waits for its end.
  menu.slotButtons[11] = Widget(true)
  game.worn[11] = REED
  game.combat = true
  Fire("PLAYER_EQUIPMENT_CHANGED")
  Check("in combat no frame is made on a protected button", rawget(menu.slotButtons[11], "BiomeTrinketsMark"), nil)
  game.combat = false
  Fire("PLAYER_REGEN_ENABLED")
  Check("after combat the waiting mark is drawn", Marked(menu.slotButtons[11]), true)
  menu.slotButtons[11], game.worn[11] = nil, nil
  -- In a raid: an item against the next boss's kind is marked too.
  menu.list = { EMBLEM, CANNON, RUNE }
  game.lock[3337] = nil
  Go("Hyjal Summit", "", "Hyjal Summit", 2981)
  menu:ShowItemMenu()
  Check("Bandalar next: the Dragonkin item not marked", Marked(list[1]), false)
  Check("the raid's biome: Forest item marked", Marked(list[3]), true)
  for _, boss in ipairs(hyjal) do if boss.name ~= "Nythus the Dreambound" and boss.name ~= "The Wild King" then game.lock[boss.id] = true end end
  Fire("UPDATE_INSTANCE_INFO")
  Check("Nythus next: the Dragonkin item marked", Marked(list[1]), true)
  Check("the Undead one not", Marked(list[2]), false)
  Check("its tooltip says why", Tooltip(EMBLEM)[1].text, "Bonus against Dragonkin: Nythus the Dreambound is next")
  Go("Tanaris")
  Check("out of the raid: no kind is marked", Marked(list[1]), false)
else
  Go("Wetlands")
  Check("tooltips work without the menu", Tooltip(REED)[1].text, "Biome bonus active here (Marsh and Swamp)")
end

-------------------------------------------------------------------------------
-- The window.
-------------------------------------------------------------------------------
for _, boss in ipairs(hyjal) do game.lock[boss.id] = boss.name ~= "Nythus the Dreambound" and boss.name ~= "The Wild King" or nil end
Go("Hyjal Summit", "", "Hyjal Summit", 2981)
ns.preview = 249
SlashCmdList.BIOMETRINKETS("")
local window = ns.Window()
Check("/biome opens the window", window.shown, true)
Check("on the raid you are in", ns.preview, 2981)
Check("it is as tall as Hyjal's thirteen bosses", window.height, 164 + 13 * 30)
SlashCmdList.BIOMETRINKETS("")
Check("/biome again closes it", window.shown, false)
SlashCmdList.BIOMETRINKETS("")
-- Its rows are made on the window: find Nythus's and choose a trinket of yours for him there.
local function FindRow(name)
  for _, frame in ipairs(frames) do
    if frame.name and frame.name.text and frame.name.text:find(name, 1, true) and frame.slots then return frame end
  end
end
local row = FindRow("Nythus")
Check("Nythus has a row", row ~= nil, true)
Check("dead bosses say so", FindRow("Old Gloomlurker").name.text, "Old Gloomlurker  (dead)")
Check("its kinds", row.kinds.text, "Dragonkin")
local function Heading(prefix) return ns.Window().mineHead.text:sub(1, #prefix) == prefix end
Check("the last column's heading says what it holds", Heading("Your trinkets with a bonus"), true)
Check("trinkets that fit the boss come first, bright", row.mine[1].alpha, 1)
local bags = game.bags
game.bags = { HEART, EMBLEM, SEAL, RUNE, COLLAR, CANNON, SCANNED, 999003, 999010, 999030, 999031, REED }
Fire("BAG_UPDATE_DELAYED")
local visible = 0
for _, button in ipairs(row.mine) do visible = visible + (button.shown and 1 or 0) end
Check("no more than the row holds", visible, 8)
game.bags = bags
Fire("BAG_UPDATE_DELAYED")
local wornNow = { game.worn[13], game.worn[14] }
game.bags, game.worn[13], game.worn[14] = {}, nil, nil
Fire("BAG_UPDATE_DELAYED")
Check("carrying none: the heading says so, in the same place", Heading("You carry no trinket"), true)
game.bags, game.worn[13], game.worn[14] = bags, wornNow[1], wornNow[2]
Fire("BAG_UPDATE_DELAYED")
local mine = row.mine[1]
mine.scripts.OnClick(mine)
Check("a click on one of yours chooses it", ns.Preset(nythus.id)[1], mine.itemID)
Check("its slot shows it", row.slots[1].itemID, mine.itemID)
row.slots[1].scripts.OnClick(row.slots[1])
Check("a click on the chosen one takes it out", ns.Preset(nythus.id)[1], nil)
-- The card's setting from the window.
Go("Mount Hyjal")
for _, frame in ipairs(frames) do
  if frame.label and frame.label.text == "Hides" then frame.scripts.OnClick(frame) end
end
Check("the window sets the card's combat behaviour", BiomeTrinketsDB.hud.mode, "hide")
BiomeTrinketsDB.hud.mode = "fade"
for _, frame in ipairs(frames) do
  if frame.label and frame.label.text == "The Barrow Deeps" then frame.scripts.OnClick(frame) end
end
Check("a raid chip shows that raid", ns.preview, 3052)
Check("the window's height follows", window.height, 164 + 9 * 30)
-- The preview: the card for the raid in view, outside raids; a boss's name plays its fight.
local function Click(text)
  for _, frame in ipairs(frames) do
    if frame.label and frame.label.text == text and frame.scripts.OnClick then
      frame.scripts.OnClick(frame)
      return frame
    end
  end
  error("no chip " .. text)
end
Check("no preview: no card outside a raid", card().shown, false)
local previewChip = Click("Preview the card")
Check("the preview shows the card", card().shown, true)
Check("for the raid in view", card().title.text, "The Barrow Deeps  \194\183  preview")
Check("the chip says how to end it", previewChip.label.text, "End the preview")
local tangleclaw = FindRow("Elder Tangleclaw")
tangleclaw.pick.scripts.OnClick(tangleclaw.pick)
Check("a boss's name plays its fight: that boss alone", card().height, 22 + 32)
Check("named on the card", select(2, ns.Card())[1].name.text, "Elder Tangleclaw")
Check("and on the card's title", card().title.text, "The Barrow Deeps  \194\183  fighting  \194\183  preview")
Check("as in combat: faded", card().alpha, 0.35)
BiomeTrinketsDB.hud.mode = "hide"
ns.Refresh()
Check("set to hide: hidden in the fight", card().shown, false)
BiomeTrinketsDB.hud.mode = "fade"
tangleclaw.pick.scripts.OnClick(tangleclaw.pick)
Check("its name again: the fight ends", card().height, 22 + 3 * 32)
Check("out of combat again", card().alpha, 1)
tangleclaw.pick.scripts.OnClick(tangleclaw.pick)
Go("Hyjal Summit", "", "Hyjal Summit", 2981)
Check("in a raid the card is the raid's, not the preview", card().title.text, "Hyjal Summit")
Go("Mount Hyjal")
BiomeTrinkets_OnAddonCompartmentClick()
Check("the addon list's button toggles it", window.shown, false)
Check("closing the window ends the preview", card().shown, false)
Check("and its fight", ns.previewFight, nil)

-------------------------------------------------------------------------------
-- /biome where
-------------------------------------------------------------------------------
game.names[RUNE] = "Rune of the Guard Captain"
Go("Hyjal Summit", "Southern Peaks", "Hyjal Summit", 2981)
printed = {}
SlashCmdList.BIOMETRINKETS("where")
Check("where: the place", printed[1]:find("Southern Peaks", 1, true) ~= nil, true)
Check("where: its biomes", printed[2], "  biomes: Forest and Grassland, Mountainous, Snowy")
Check("where: the bosses next", printed[3]:find("Hyjal Summit, next: ", 1, true) ~= nil, true)
local noted = false
for _, line in ipairs(printed) do noted = noted or line == "  pulled Priestess of the Eclipse in: Southern Peaks" end
Check("where: the pulls noted", noted, true)
printed = {}
SlashCmdList.BIOMETRINKETS("help")
Check("anything else prints help", #printed, 1)

return checks
