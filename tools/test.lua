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
  slots = {},       -- item ID -> where it is worn, when not a trinket ("" for an item not worn)
  kinds = {},       -- item ID -> { item class, subclass } (armour 4, weapon 2)
  levels = {},      -- item ID -> item level
  bank = {},        -- item ID -> how many in the bank
  binds = {},       -- item ID -> 2: binds when equipped
  auras = {},       -- spell ID -> true: a buff on you
  weaponEnchant = nil, enchant = nil, -- a temporary enchant on the main hand; the permanent one of slot 16
  class = "WARRIOR", className = "Warrior", classID = 1, level = 60,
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
    [17181] = "Vor'danar Prison", [17182] = "Vault of Chains", [17184] = "Seat of the Raven", [17185] = "Fungi Forest",
    [17187] = "Silken Hollow", [17188] = "Lair of the Seer", [17845] = "Dreambound Pinnacle",
  },
}

local function Widget(protected)
  local w = { scripts = {}, events = {}, shown = true, level = 1, protected = protected, alpha = 1 }
  function w:SetScript(name, fn) self.scripts[name] = fn end
  function w:SetText(text) self.text = text end
  function w:GetText() return self.text end
  function w:GetStringWidth() return #(self.text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") * 6 end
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
  function w:EnableMouseWheel(on) self.wheel = on and true or false end
  function w:SetAttribute(key, value)
    if game.combat then error("attribute set in combat") end
    self.attributes = self.attributes or {}
    self.attributes[key] = value
  end
  function w:GetAttribute(key) return self.attributes and self.attributes[key] end
  function w:SetAllPoints(rel) self.point = { "ALL", rel } end
  function w:ClearAllPoints() self.point = nil end
  function w:IsProtected() return self.protected and true or false end
  function w:GetFrameLevel() return self.level end
  function w:SetFrameLevel(level) self.level = level end
  function w:RegisterEvent(e) self.events[e] = true end
  function w:HookScript(name, fn)
    local before = self.scripts[name]
    self.scripts[name] = before and function(...) before(...) fn(...) end or fn
  end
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
  f.parent = parent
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
local equipped -- the last item put on through the client: { item ID, slot }
local function Count(id)
  local n = 0
  for _, b in ipairs(game.bags) do if b == id then n = n + 1 end end
  for _, w in pairs(game.worn) do if w == id then n = n + 1 end end
  return n
end
C_Item = {
  GetItemNameByID = function(id) return game.names[id] end, GetItemIconByID = function(id) return id end,
  IsItemDataCachedByID = function(id) return not game.loading[id] end,
  GetItemInfoInstant = function(id)
    local kind = game.kinds[id] or {}
    return id, "Armor", "Miscellaneous", game.slots[id] or "INVTYPE_TRINKET", id, kind[1], kind[2]
  end,
  GetItemInfo = function(id)
    if not game.names[id] then return nil end
    return game.names[id], "|Hitem:" .. id .. "|h", 3, game.levels[id] or 60, 0, "", "", 1, "", id, 0, nil, nil,
      game.binds[id]
  end,
  EquipItemByName = function(id, slot) equipped = { id, slot } end,
  GetItemCount = function(id, bank) return Count(id) + (bank and game.bank[id] or 0) end,
  RequestLoadItemDataByID = function(id) game.requested[id] = true end,
}
function UnitClass() return game.className, game.class, game.classID end
function UnitLevel() return game.level end
function UnitName() return "Tester", "Realm" end
ITEM_CLASSES_ALLOWED = "Classes: %s"
C_UnitAuras = { GetPlayerAuraBySpellID = function(id) return game.auras[id] and { spellId = id } or nil end }
function GetWeaponEnchantInfo()
  return game.weaponEnchant ~= nil, 0, 0, game.weaponEnchant, game.offEnchant ~= nil, 0, 0, game.offEnchant
end
function GetInventoryItemLink(_, slot)
  local id = game.worn[slot]
  return id and ("|cffffffff|Hitem:" .. id .. ":" .. (slot == 16 and game.enchant or "") .. ":::|h[x]|h|r") or nil
end
local linked
function IsShiftKeyDown() return game.shift == true end
function ChatEdit_InsertLink(link) linked = link return true end
UIParent, GameTooltip = Widget(), Widget()
GameTooltip.lines = {}
function GameTooltip:SetOwner(owner) self.owner, self.lines = owner, {} end
function GameTooltip:AddLine(text) self.lines[#self.lines + 1] = text end
-- The minimap: 140 across, its centre at 500, 400 in its own coordinates, at a scale of 0.8.
Minimap = Widget()
Minimap:SetSize(140, 140)
function Minimap:GetCenter() return 500, 400 end
function Minimap:GetEffectiveScale() return 0.8 end
game.cursor = { 0, 0 } -- in screen pixels
function GetCursorPosition() return game.cursor[1], game.cursor[2] end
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
-- LibDataBroker and LibDBIcon, as another addon may bring them: in the run with the trinket menu only.
local icons
if WITH_MENU then
  local broker = { objects = {} }
  function broker:NewDataObject(name, object) self.objects[name] = object return object end
  function broker:GetDataObjectByName(name) return self.objects[name] end
  icons = { registered = {}, hidden = {} }
  function icons:Register(name, object, settings)
    self.registered[name] = { object = object, db = settings }
    self.hidden[name] = settings.hide
  end
  function icons:IsRegistered(name) return self.registered[name] ~= nil end
  function icons:Hide(name) self.hidden[name] = true end
  function icons:Show(name) self.hidden[name] = false end
  local libs = { ["LibDataBroker-1.1"] = broker, ["LibDBIcon-1.0"] = icons }
  LibStub = setmetatable({}, { __call = function(_, major, silent)
    if not libs[major] and not silent then error("no library " .. major) end
    return libs[major]
  end })
end

local ns = {}
assert(loadstring(DATA, "@Data.lua"))("BiomeTrinkets", ns)
assert(loadstring(AREAS, "@Areas.lua"))("BiomeTrinkets", ns)
-- Two weapon coatings against Undead, which wait for the Scourge Invasion and are not listed (LEFT_OUT in
-- tools/gamedata.py): put in here, so that the rules for coatings stay checked. And the one potion against Undead is
-- a paladin's: for every class here, but where that is what is checked.
local LISTED = { stone = ns.KIND_CONSUMABLES[23122], oil = ns.KIND_CONSUMABLES[23123], might = ns.ITEM_CLASSES[20620] }
ns.KIND_CONSUMABLES[23122], ns.CONSUMABLE_EFFECTS[23122] = { "undead" }, { enchant = 2684, ["for"] = "ap" }
ns.KIND_CONSUMABLES[23123], ns.CONSUMABLE_EFFECTS[23123] = { "undead" }, { enchant = 2685, ["for"] = "spell" }
ns.ITEM_CLASSES[20620] = nil
assert(loadstring(MAIN, "@BiomeTrinkets.lua"))("BiomeTrinkets", ns)
assert(loadstring(HUD, "@Hud.lua"))("BiomeTrinkets", ns)
assert(loadstring(OPTIONS, "@Options.lua"))("BiomeTrinkets", ns)
-- An item with two bonuses, one for physical damage (against Undead), one for no role (run speed in Forest).
local MIXED = 99960
ns.KNOWN_KIND_ITEMS[MIXED], ns.BIOME_ITEMS[MIXED] = { "undead" }, { "forest" }
game.tooltips[MIXED] = { "Mixed", "Equip: +40 Attack Power against Undead.",
  "Equip: Movement speed increased by 5% in Forest and Grassland areas." }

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
      -- An area in no biome (Dreambound Pinnacle) is not in the generated list: audit_db.py checks its map.
      local biome = false
      for _, list in pairs(ns.BIOME_AREAS) do for _, id in ipairs(list) do biome = biome or id == boss.area end end
      Check(boss.name .. "'s area lies in its raid's", ns.AREA_PARENTS[boss.area], biome and raid.area or nil)
    end
  end
end

-------------------------------------------------------------------------------
-- Login. Settings of earlier versions go; damaged ones are made whole.
-------------------------------------------------------------------------------
Fire("ADDON_LOADED", "SomethingElse")
Check("other addon's load is ignored", BiomeTrinketsDB, nil)
BiomeTrinketsDB = { style = "border", places = {}, probe = { targets = {} }, setups = {}, hud = { mode = "off", locked = "x" },
  presets = { [3348] = { RUNE } }, seen = "bad", minimap = { hide = "x" } }
Fire("ADDON_LOADED", "BiomeTrinkets")
Check("an earlier version's settings are dropped", BiomeTrinketsDB.style, nil)
Check("and its recorder's notes", BiomeTrinketsDB.probe, nil)
Check("the card's old off setting is kept as off", BiomeTrinketsDB.hud.off, true)
Check("with the combat setting back at its default", BiomeTrinketsDB.hud.mode, "fade")
Check("a damaged card setting falls back", BiomeTrinketsDB.hud.locked, true)
Check("a damaged minimap setting falls back", BiomeTrinketsDB.minimap.hide, false)
Check("its place too", BiomeTrinketsDB.minimap.minimapPos, 215)
BiomeTrinketsDB.hud.off = false
Check("chosen trinkets are kept, now this character's", ns.Mine("presets")[3348][1], RUNE)
Check("no longer the whole account's", BiomeTrinketsDB.presets[3348], nil)
Check("kept under this character's name", BiomeTrinketsDB.presets["Tester-Realm"][3348][1], RUNE)
BiomeTrinketsDB.presets["Other-Realm"] = { [3349] = { CANNON } }
Check("another character's plans are not yours", ns.Mine("presets")[3349], nil)
Check("damaged notes start empty", rawtype(BiomeTrinketsDB.seen), "table")
BiomeTrinketsDB.presets = {}
Check("no minimap button before login", rawget(_G, "LibDBIcon10_BiomeTrinkets"), nil)
Fire("PLAYER_LOGIN")
Fire("PLAYER_ENTERING_WORLD")
Check("the raid lock is asked for, fresh", raidInfoAsked > 0, true)
local mini = rawget(_G, "LibDBIcon10_BiomeTrinkets")
if WITH_MENU then
  Check("with LibDBIcon there, the minimap button is its", icons:IsRegistered("BiomeTrinkets"), true)
  Check("and not one of ours as well", mini, nil)
  Check("it keeps its place in our settings", icons.registered.BiomeTrinkets.db, BiomeTrinketsDB.minimap)
  Check("a launcher with our icon", icons.registered.BiomeTrinkets.object.icon, 134413)
else
  Check("without LibDBIcon, a minimap button of our own", mini ~= nil and mini.shown, true)
  Check("on the minimap", mini.parent, Minimap)
  Check("at its place: 215 degrees, just outside the edge", ("%.1f %.1f"):format(mini.point[3], mini.point[4]),
    "-61.4 -43.0")
end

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
-- Your gear: what has a bonus, any slot, worn first. Consumables are not gear.
-------------------------------------------------------------------------------
local OIL, STONE, PURGE, DEMONIC = 23123, 23122, 250954, 9224 -- Blessed Wizard Oil, Consecrated Sharpening Stone (Undead)
local MIGHT, SLAYER = 20620, 273507 -- Holy Mightstone (Undead), Enchant Weapon - Lesser Elemental Slayer
local ACCURACY, AGGRESSION, PRECISION, SWIFTNESS = 274273, 274274, 274275, 274276 -- the Flasks of Natural ...
for _, id in ipairs({ OIL, STONE, PURGE, DEMONIC, MIGHT, SLAYER, ACCURACY, AGGRESSION, PRECISION, SWIFTNESS }) do game.slots[id] = "" end
game.slots[RING] = "INVTYPE_FINGER"
game.worn[13], game.worn[14] = RUNE, PLAIN
game.bags = { HEART, SECRET_ID, EMBLEM, RING, SEAL, RUNE, COLLAR, CANNON, STONE, PURGE }
Fire("BAG_UPDATE_DELAYED")
local owned = ns.Owned()
Check("worn trinket first", owned[1].id, RUNE)
Check("and marked worn", owned[1].worn, true)
Check("a plain trinket is left out, a hidden ID skipped", owned[2].id, HEART)
Check("a carried one is not worn", owned[2].worn, false)
local listed = {}
for _, item in ipairs(owned) do listed[item.id] = true end
Check("a ring is gear too", listed[RING], true)
local trinkets = {}
for _, item in ipairs(ns.Trinkets()) do trinkets[item.id] = item.state end
Check("every trinket you have, a bonus or not: the plain one you wear", trinkets[PLAIN], "worn")
Check("and those in your bags", trinkets[HEART], "bags")
Check("not a ring", trinkets[RING], nil)
Check("any item you wear is worn", ns.State(PLAIN), "worn")
Check("its slot is known", owned[4].loc, "INVTYPE_FINGER")
Check("a consumable is not gear", listed[OIL], nil)
Check("each once (the worn one is in the bags too)", #owned, 7)
Check("what you carry has a bonus against: an item's kind", ns.Covered().kinds.dragonkin, true)
Check("not a consumable for another role (a spell potion, physical damage)", ns.Covered().kinds.elemental, nil)
Check("your role: your class's usual one", ns.Role(), "physical")
Check("not set yet", ns.RoleSet(), false)
game.class = "PRIEST"
Check("a priest: a healer, most often", ns.Role(), "healer")
game.class = "WARRIOR"
ns.SetRole("spells")
Check("set in the window: kept for this character", BiomeTrinketsDB.roles["Tester-Realm"], "spells")
Check("and known to be set", ns.RoleSet(), true)
Check("a consumable for your role", ns.Covered().kinds.elemental, true)
ns.SetRole("physical")
Check("and the biomes of your gear", ns.Covered().biomes.snowy, true)
Check("not a biome nothing of yours has", ns.Covered().biomes.desert, nil)

-------------------------------------------------------------------------------
-- The raid: who is next.
-------------------------------------------------------------------------------
local card = function() return ns.Card() end
local function CardRows()
  local n = 0
  for _, row in ipairs(select(2, ns.Card())) do if row.shown then n = n + 1 end end
  return n
end
Go("Hyjal Summit", "", "Hyjal Summit", 2981)
Check("in Hyjal Summit", (ns.Raid()), 2981)
local next1 = ns.Upcoming()
Check("first: Bandalar", next1[1].boss.name, "Bandalar, Summit Guardian")
Check("alone: every other boss waits for him", #next1, 1)
Check("the raid lock was asked about this raid's difficulty", game.lockAsked[1] == 2981 and game.lockAsked[3], 0)
Check("the card shows in a raid", card().shown, true)
Check("its first row names Bandalar", select(2, ns.Card())[1].name.text, "Bandalar, Summit Guardian")
Check("and no row for a boss that waits", CardRows(), 1)
-- A boss pulled before the list says it can be (a wing's order is not known to be forced): it leads.
Fire("ENCOUNTER_START", 3346, "Kathris the Haunted", 0, 20)
Check("a fight with a boss that waits: that boss first", ns.Upcoming()[1].boss.name, "Kathris the Haunted")
Fire("ENCOUNTER_END", 3346, "Kathris the Haunted", 0, 20, 0)
Check("lost: still first", ns.Upcoming()[1].boss.name, "Kathris the Haunted")
Check("then the open one", Names({ ns.Upcoming()[1], ns.Upcoming()[2] }), "Kathris the Haunted, Bandalar, Summit Guardian")
Go("Mount Hyjal")
Go("Hyjal Summit", "", "Hyjal Summit", 2981)
BiomeTrinketsDB.seen[3346] = nil
Check("left and back: the wipe forgotten", #ns.Upcoming(), 1)
-- Bandalar dies: each wing's first boss is next.
Fire("ENCOUNTER_START", 3337, "Bandalar, Summit Guardian", 0, 20)
Check("a fight: that boss first", ns.Upcoming()[1].boss.name, "Bandalar, Summit Guardian")
Check("and alone on the card", CardRows(), 1)
Check("no title: in a raid the card speaks for itself", card().title.text, "")
Fire("ENCOUNTER_END", 3337, "Bandalar, Summit Guardian", 0, 20, 1)
Check("Bandalar dead: the three wings' first bosses lead",
  Names({ ns.Upcoming()[1], ns.Upcoming()[2], ns.Upcoming()[3] }), "Old Gloomlurker, Ancient of Decay, Priestess of the Eclipse")
Check("and no other: the rest wait", #ns.Upcoming(), 3)
-- In a wing, its open boss leads.
Go("Hyjal Summit", "Southern Peaks", "Hyjal Summit", 2981)
Check("in Southern Peaks: its open boss alone", Names(ns.Upcoming()), "Priestess of the Eclipse")
Check("alone on the card too", CardRows(), 1)
Check("with what it is under its name", select(2, ns.Card())[1].info.shown, true)
-- Inside a wing the client may name the room: The Undergrove's are listed.
Go("Hyjal Summit", "The Sunken Monolith", "Hyjal Summit", 2981)
Check("in a room of The Undergrove: that wing's boss alone", Names(ns.Upcoming()), "Old Gloomlurker")
-- A room nobody listed, where a boss of the wing was pulled before.
Go("Hyjal Summit", "Rotting Glade", "Hyjal Summit", 2981)
Check("a room not known: every wing's", #ns.Upcoming(), 3)
BiomeTrinketsDB.seen[3340] = { sub = "Rotting Glade" }
Check("once a boss was pulled there: its wing's", Names(ns.Upcoming()), "Ancient of Decay")
BiomeTrinketsDB.seen[3340] = nil
Go("Hyjal Summit", "Southern Peaks", "Hyjal Summit", 2981)
-- A wipe keeps the boss first.
Fire("ENCOUNTER_START", 3341, "Priestess of the Eclipse", 0, 20)
Check("the pull's subzone is noted", BiomeTrinketsDB.seen[3341].sub, "Southern Peaks")
Fire("ENCOUNTER_END", 3341, "Priestess of the Eclipse", 0, 20, 0)
Go("Hyjal Summit", "", "Hyjal Summit", 2981)
Check("after a wipe, out of the wing: still first", ns.Upcoming()[1].boss.name, "Priestess of the Eclipse")
Check("the other wings' after it", #ns.Upcoming(), 3)
Go("Hyjal Summit", "Verdant Labyrinth", "Hyjal Summit", 2981)
Check("off to another wing instead: that wing's alone", Names(ns.Upcoming()), "Ancient of Decay")
game.lock[3344], game.lock[3339], game.lock[3340] = true, true, true
Fire("UPDATE_INSTANCE_INFO")
Check("a wing with nobody left: the others'", Names(ns.Upcoming()), "Priestess of the Eclipse, Old Gloomlurker")
Go("Hyjal Summit", "", "Hyjal Summit", 2981)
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
Check("Chillhowl: Snowy from Shimmering Cavern", ns.BossLine(chillhowl, 3052), "Beast  \194\183  Cavern, Snowy")
Check("Ravus and Darlissa: Vor'danar Prison's", ns.BossLine(Boss(barrow, "Torment of the Sayaad"), 3052),
  "Demon  \194\183  Cavern, City, Wasteland")
local chillhowlArea = chillhowl.area
chillhowl.area = nil -- as in a raid still to be mapped
Check("a boss whose subzone is not known: the raid's, and '+?'", ns.BossLine(chillhowl, 3052), "Beast  \194\183  Cavern +?")
BiomeTrinketsDB.seen[3491] = { sub = "Shimmering Cavern" }
Check("once pulled there: that subzone's", ns.BossLine(chillhowl, 3052), "Beast  \194\183  Cavern, Snowy")
BiomeTrinketsDB.seen[3491], chillhowl.area = nil, chillhowlArea
Check("the Barrow Deeps from outside: the five in front of the door, in order", Names(ns.Upcoming(3052)),
  "Chillhowl, Elder Tangleclaw, Khalith the Dreadspinner, Well of Sorrow, Amethrax")
Go("The Barrow Deeps", "", "The Barrow Deeps", 3052)
Check("inside: a line for each on the card", CardRows(), 5)
Go("The Barrow Deeps", "Shimmering Cavern", "The Barrow Deeps", 3052)
Check("in Shimmering Cavern: its two", Names(ns.Upcoming()), "Chillhowl, Amethrax")
for _, id in ipairs({ 3491, 3486, 3489, 3483, 3484 }) do game.lock[id] = true end
Go("The Barrow Deeps", "Prison of Desire", "The Barrow Deeps", 3052)
Check("in a room of the prison: the prison's two", Names(ns.Upcoming()), "Del'lynar Songwood, Torment of the Sayaad")
Go("The Barrow Deeps", "", "The Barrow Deeps", 3052)
Check("behind the door: Umbrinoth waits for Sonya Darkhallow", Names(ns.Upcoming()),
  "Del'lynar Songwood, Torment of the Sayaad, Sonya Darkhallow")
for _, boss in ipairs(barrow) do game.lock[boss.id] = true end
Fire("UPDATE_INSTANCE_INFO")
Check("every boss dead: no card in the raid", card().shown, false)
for _, boss in ipairs(barrow) do game.lock[boss.id] = nil end
Go("Mount Hyjal")
BiomeTrinketsDB.seen[stillwind.id] = { sub = "Moonwell Ledge" }
Check("pulled in a room the tables do not have: the listed subzone stays", ns.BossLine(stillwind, 2981),
  "Humanoid  \194\183  Forest, Mountain, Snowy")
BiomeTrinketsDB.seen[stillwind.id] = { sub = "The Undergrove" }
Check("pulled in another area of the tables: that one", ns.BossLine(stillwind, 2981),
  "Humanoid  \194\183  Cavern, Forest, Haunted, Marsh, Mountain")
BiomeTrinketsDB.seen[stillwind.id] = nil
Check("a kind item fits its kind", ns.Fits(EMBLEM, nythus, 2981), "kind")
Check("and says which", select(2, ns.Fits(EMBLEM, nythus, 2981)), "dragonkin")
Check("a place item fits a raid in its place (Mount Hyjal)", ns.Fits(COLLAR, nythus, 2981), "place")
Check("a biome item fits a boss of its biome", ns.Fits(HEART, stillwind, 2981), "biome")
Check("and says which", select(2, ns.Fits(HEART, stillwind, 2981)), "snowy")
Check("not one of another wing", ns.Fits(HEART, gharalis, 2981), nil)
local fitting = ns.Fitting(gharalis, 2981)
Check("for Gharalis: the Undead items first", fitting[1].id == SEAL and fitting[2].id == CANNON, true)
Check("then the place item, before a biome's", fitting[3].id, COLLAR)
Check("a ring of its biome too", fitting[5].id, RING)
-- The plan, chosen for you: your two best trinkets that fit (not other slots: a weapon swap is yours to choose),
-- and the consumables you carry that fit.
local plan = ns.Plan(gharalis, 2981)
Check("chosen for you", plan.autoGear and plan.autoUse, true)
Check("two trinkets at most: the Undead ones", plan.gear[1].id == SEAL and plan.gear[2].id == CANNON, true)
Check("no ring chosen for you: only trinkets", #plan.gear, 2)
Check("a trinket in the bags: to put on", plan.gear[1].state, "bags")
Check("both in the bags", plan.gear[2].state, "bags")
Check("the consumables you carry that fit", plan.use[1].id, STONE)
Check("only those", #plan.use, 1)
Check("carried, not on you yet", plan.use[1].state, "bags")
Check("what is left to do", (ns.ToDo(plan)), ns.Hex(ns.AMBER, "2 to equip") .. ns.Hex(ns.DIM, "  \194\183  ")
  .. ns.Hex(ns.AMBER, "1 to use"))
local function Offered(id, boss)
  for _, item in ipairs(ns.ConsumablesFor(boss or gharalis)) do if item.id == id then return item end end
end
Check("every consumable against Undead for a warrior is offered", Offered(MIGHT).count, 0)
Check("with how many you carry", Offered(STONE).count, 1)
Check("not a spell-damage oil: a warrior has no use for it", Offered(OIL), nil)
Check("unless everything is asked for", ns.ConsumablesFor(gharalis, true)[1] ~= nil and (function()
  for _, item in ipairs(ns.ConsumablesFor(gharalis, true)) do if item.id == OIL then return true end end
end)(), true)
Check("none against another kind", Offered(PURGE), nil)
Check("those you carry first", ns.ConsumablesFor(gharalis)[1].id, STONE)
Check("one you do not have", Offered(MIGHT).state, "missing")
Check("what each is", ns.UseKind(OIL) .. "," .. ns.UseKind(PURGE) .. "," .. ns.UseKind(SLAYER), "Weapon,Buff,Enchant")
game.bank[MIGHT] = 2
Check("one in the bank", Offered(MIGHT).state, "bank")
game.bank[MIGHT] = nil
game.weaponEnchant = 2684
Check("a stone on your weapon: on you", ns.Plan(gharalis, 2981).use[1].state, "applied")
game.weaponEnchant = SECRET_ID
Check("hidden in a fight: still on, as last seen", ns.Plan(gharalis, 2981).use[1].state, "applied")
game.weaponEnchant = nil
game.auras[1252558] = true
Check("a potion's buff on you", ns.Applied(PURGE), true)
game.auras[1252558] = nil
Check("and not, once it is gone", ns.Applied(PURGE), false)
game.worn[16], game.enchant = 55556, 854
Check("an enchant scroll's enchant on your weapon", ns.Applied(SLAYER), true)
game.worn[16], game.enchant = nil, nil
-- One coating per weapon; an enchant is never in a plan (it is for good, not for one boss).
game.class, game.className, game.classID = "PALADIN", "Paladin", 2
table.insert(game.bags, OIL)
table.insert(game.bags, SLAYER)
Fire("BAG_UPDATE_DELAYED")
-- A second coating for physical damage (none is in the game's data yet): one of them in the plan.
local COATING = 99950
ns.KIND_CONSUMABLES[COATING], ns.CONSUMABLE_EFFECTS[COATING], game.slots[COATING] = { "undead" }, { enchant = 9999, ["for"] = "ap" }, ""
table.insert(game.bags, COATING)
Fire("BAG_UPDATE_DELAYED")
local coatings = 0
for _, item in ipairs(ns.Plan(gharalis, 2981).use) do
  if item.id == COATING or item.id == STONE then coatings = coatings + 1 end
end
Check("two coatings carried: one of them in the plan", coatings, 1)
table.remove(game.bags)
ns.KIND_CONSUMABLES[COATING], ns.CONSUMABLE_EFFECTS[COATING] = nil, nil
Fire("BAG_UPDATE_DELAYED")
ns.ToggleUse(gharalis.id, OIL)
Check("choosing the other coating takes the first's place", table.concat(ns.Mine("use")[gharalis.id], ","), tostring(OIL))
ns.ResetPlan(gharalis.id)
-- Two weapons: a coating is on when it is on both.
local SWORD = 55558
game.slots[SWORD] = "INVTYPE_WEAPON"
game.worn[17], game.weaponEnchant = SWORD, 2684
Check("dual wielding, one weapon coated: not on yet", ns.Applied(STONE), false)
game.offEnchant = 2684
Check("both: on", ns.Applied(STONE), true)
game.worn[17], game.weaponEnchant, game.offEnchant = nil, nil, nil
Check("one weapon: on when it is on it", ns.Applied(STONE), false)
local gloom = Boss(hyjal, "Old Gloomlurker")
Check("an enchant scroll you carry is offered", Offered(SLAYER, gloom).permanent, true)
local inPlan = false
for _, item in ipairs(ns.Plan(gloom, 2981).use) do inPlan = inPlan or item.id == SLAYER end
Check("but not in the plan", inPlan, false)
ns.ToggleUse(gloom.id, SLAYER)
Check("and cannot be chosen for it", ns.Mine("use")[gloom.id], nil)
game.class = "HUNTER"
Check("a hunter: no melee weapon's enchant", Offered(SLAYER, gloom), nil)
Check("nor a weapon coating", Offered(STONE), nil)
Check("but a potion", Offered(MIGHT) ~= nil, true)
game.class = "WARRIOR"
table.remove(game.bags)
table.remove(game.bags)
game.class, game.className, game.classID = "WARRIOR", "Warrior", 1
Fire("BAG_UPDATE_DELAYED")
Check("the card's gear, as the plan has it", ns.ForBoss(gharalis, 2981, 2)[2].id, CANNON)
-- The flasks of Hyjal: for every boss of the two raids there, one at a time.
local function Flasks(boss, all)
  local out = {}
  for _, item in ipairs(ns.ConsumablesFor(boss, all)) do if item.flask then out[#out + 1] = item.id end end
  table.sort(out)
  return table.concat(out, ",")
end
local FOUR = table.concat({ ACCURACY, AGGRESSION, PRECISION, SWIFTNESS }, ",")
local onyxiaBoss, chillhowl = ns.RAIDS[249].bosses[1], ns.RAIDS[3052].bosses[1]
Check("the flasks of Hyjal fit Hyjal Summit", Flasks(gharalis), FOUR)
Check("and The Barrow Deeps", Flasks(chillhowl), FOUR)
Check("not Onyxia's Lair", Flasks(onyxiaBoss), "")
Check("for their place", Offered(ACCURACY).why, "place")
Check("what it is", ns.UseKind(ACCURACY), "Flask")
ns.SetRole("spells")
Check("spells: not the one against dodges", Flasks(gharalis), table.concat({ ACCURACY, AGGRESSION, SWIFTNESS }, ","))
ns.SetRole("healer")
Check("a healer: crit and haste", Flasks(gharalis), table.concat({ AGGRESSION, SWIFTNESS }, ","))
ns.SetRole("physical")
table.insert(game.bags, AGGRESSION)
table.insert(game.bags, SWIFTNESS)
Fire("BAG_UPDATE_DELAYED")
Check("carrying some: no other to get", Flasks(gharalis), table.concat({ AGGRESSION, SWIFTNESS }, ","))
Check("all of them when everything is asked for", Flasks(gharalis, true), FOUR)
local function PlanFlasks()
  local out = {}
  for _, item in ipairs(ns.Plan(gharalis, 2981).use) do if item.flask then out[#out + 1] = item.id end end
  return table.concat(out, ",")
end
Check("one flask in the plan", PlanFlasks(), tostring(AGGRESSION))
game.auras[1293743] = true
Check("the one on you, if one is", PlanFlasks(), tostring(SWIFTNESS))
game.auras[1293743] = nil
ns.ToggleUse(gharalis.id, SWIFTNESS)
local chosen = table.concat(ns.Mine("use")[gharalis.id], ",")
Check("choosing the other takes the first's place", chosen:find(tostring(AGGRESSION), 1, true) == nil
  and chosen:find(tostring(SWIFTNESS), 1, true) ~= nil, true)
ns.ResetPlan(gharalis.id)
local lockedNow = {}
for id, value in pairs(game.lock) do lockedNow[id] = value end
for id in pairs(game.lock) do game.lock[id] = nil end
local flaskNeed
for _, item in ipairs(ns.Packing(2981).use) do if item.id == AGGRESSION then flaskNeed = item end end
Check("for the whole raid: it is for every boss", flaskNeed.bosses, 13)
Check("and one is enough", flaskNeed.need, 1)
for id, value in pairs(lockedNow) do game.lock[id] = value end
table.remove(game.bags)
table.remove(game.bags)
Fire("BAG_UPDATE_DELAYED")
local WHILE = "Use: Increases your Stamina by 30. While in Mount Hyjal, Hyjal Summit, and the Barrow Deeps, you also gain 2% "
local HYJAL_AREA = 16597
for id, words in pairs({ [ACCURACY] = "Hit Chance", [AGGRESSION] = "Critical Strike Chance", [SWIFTNESS] = "Haste",
  [PRECISION] = "reduced chance to be dodged or parried" }) do game.tooltips[id] = { "Flask", WHILE .. words .. "." } end
Check("what a flask gives here: hit", ns.BonusText(ACCURACY, "place", HYJAL_AREA, true), "+2% hit")
Check("crit", ns.BonusText(AGGRESSION, "place", HYJAL_AREA, true), "+2% crit")
Check("haste", ns.BonusText(SWIFTNESS, "place", HYJAL_AREA, true), "+2% haste")
Check("not dodge, for fewer dodges by the enemy", ns.BonusText(PRECISION, "place", HYJAL_AREA, true), "+2% expertise")

-- What is not in this version of the game is in no list; a paladin's quest gives the potion against Undead.
Check("the Scourge Invasion's stone and oil are not listed", LISTED.stone == nil and LISTED.oil == nil, true)
local gone = {}
for _, id in ipairs({ 227967, 20147, 279851, 289302, 3278, 23206 }) do
  for _, list in ipairs({ ns.BIOME_ITEMS, ns.PLACE_ITEMS, ns.KIND_ITEMS, ns.KNOWN_KIND_ITEMS, ns.KIND_CONSUMABLES }) do
    if list[id] then gone[#gone + 1] = id end
  end
end
Check("nor items the server refuses, test items, Naxxramas's", #gone, 0)
ns.ITEM_CLASSES[MIGHT] = LISTED.might
Check("Holy Mightstone: not for a warrior", Offered(MIGHT), nil)
game.class, game.className, game.classID = "PALADIN", "Paladin", 2
Check("but for a paladin", Offered(MIGHT) ~= nil, true)
game.class, game.className, game.classID = "WARRIOR", "Warrior", 1
ns.ITEM_CLASSES[MIGHT] = nil
-- Gear with a stat against a kind (no spell): listed, and its size read in the client's words.
Check("a raid drop with attack power against Beasts", ns.Fits(278222, chillhowl, 3052), "kind")
Check("one with both, against Undead", ns.Fits(278504, gharalis, 2981), "kind")
game.tooltips[278222] = { "Beastbreaker", "+42 Attack Power Vs Beasts" }
game.tooltips[278504] = { "Gharalis' Nightmare", "+30 Attack Power Vs Undead", "+18 Spell Damage Vs Undead" }
Check("how much", ns.BonusText(278222, "kind", "beast"), "+42 AP")
Check("the one for your role", ns.BonusText(278504, "kind", "undead"), "+30 AP")
ns.SetRole("spells")
Check("and for spells", ns.BonusText(278504, "kind", "undead"), "+18 SP")
ns.SetRole("physical")

-- The trinkets a plan takes off: as many as it puts on, one whose bonus does nothing here first.
game.worn[14] = CANNON
Fire("PLAYER_EQUIPMENT_CHANGED")
local out = ns.Out(gloom, 2981, ns.Plan(gloom, 2981))
Check("an Undead trinket makes way for an Elemental boss", out[1] and out[1].id, CANNON)
Check("from its slot", out[1].slot, 14)
Check("only as many as the plan puts on", #out, 1)
ns.Mine("presets")[gloom.id] = { HEART } -- one to put on, two worn
out = ns.Out(gloom, 2981, ns.Plan(gloom, 2981))
Check("one to put on: one taken off", #out, 1)
Check("the one whose bonus does nothing here", out[1].id, CANNON)
ns.Mine("presets")[gloom.id] = nil
out = ns.Out(gharalis, 2981, ns.Plan(gharalis, 2981))
Check("for an Undead boss the Forest one makes way", out[1] and out[1].id, RUNE)
game.bank[HEART] = 1
ns.Mine("presets")[gloom.id] = { 19812 } -- one in the bank: nothing to put on now
game.bank[19812] = 1
Check("a trinket in the bank takes nothing off", #ns.Out(gloom, 2981, ns.Plan(gloom, 2981)), 0)
game.bank[19812], game.bank[HEART], ns.Mine("presets")[gloom.id] = nil, nil, nil
ns.Equip(SEAL, out[1].slot)
Check("a click puts the plan's trinket in its place", equipped and equipped[1] == SEAL and equipped[2], 13)
equipped = nil
game.combat = true
ns.Equip(SEAL, 13)
Check("not in combat", equipped, nil)
game.combat = false
-- Nothing far below what you wear: a trinket 10 item levels below yours is not chosen for you.
game.names[RUNE], game.levels[RUNE], game.names[CANNON], game.levels[CANNON] = "Rune", 80, "Cannon", 80
game.names[SEAL], game.levels[SEAL] = "Seal", 61
Check("wearing better: the lower trinket is left out", ns.Plan(gharalis, 2981).gear[1].id, CANNON)
Check("the Seal, 19 levels below, is not in it", (function()
  for _, item in ipairs(ns.Plan(gharalis, 2981).gear) do if item.id == SEAL then return true end end
  return false
end)(), false)
game.names[RUNE], game.levels[RUNE], game.names[CANNON], game.levels[CANNON] = nil, nil, nil, nil
game.names[SEAL], game.levels[SEAL] = nil, nil
game.worn[14] = PLAIN
Fire("PLAYER_EQUIPMENT_CHANGED")
-- Gear in the bank is yours too, and says where it is.
game.bank[19812] = 1
Fire("BAG_UPDATE_DELAYED")
local banked
for _, item in ipairs(ns.Fitting(gharalis, 2981)) do if item.id == 19812 then banked = item end end
Check("a trinket in the bank fits, from the bank", banked and banked.state, "bank")
Check("and is not wished for", ns.Missing(gharalis, 2981)[1].id ~= 19812, true)
game.bank[19812] = nil
Fire("BAG_UPDATE_DELAYED")
-- How big a bonus is, from the item's text.
game.tooltips[SEAL] = { "Seal of the Dawn", "Equip: +78 Attack Power against Undead." }
game.tooltips[RUNE] = { "Rune", "Equip: Improves your chance to hit by 0.7%.",
  "Equip: +14 Attack Power. This effect is tripled in Forest and Grassland areas." }
game.tooltips[CANNON] = { "Cannon", "Use: Deals 85 Holy damage. This effect deals 2 times as much damage to Undead enemies." }
game.tooltips[HEART] = { "Heart", "Use: Increases damage by 10, halved in Snowy areas." }
Check("a bonus against a kind", ns.BonusText(SEAL, "kind", "undead"), "+78 AP")
Check("a biome's: its value there", ns.BonusText(RUNE, "biome", "forest"), "+42 AP")
Check("a multiplier, of an item you use", ns.BonusText(CANNON, "kind", "undead"), "x2 dmg use")
Check("nothing it cannot say short", ns.BonusText(HEART, "biome", "snowy"), nil)
-- The number of the stat your role cares for, where a sentence raises two.
game.tooltips[MIGHT] = { "Holy Mightstone", "Use: Shatters the Holy Mightstone, increasing Attack Power by 300 against "
  .. "Undead and increasing Holy damage from spells and effects by up to 400 against Undead for 10 min." }
Check("physical damage: its attack power", ns.BonusText(MIGHT, "kind", "undead"), "+300 AP use")
ns.SetRole("spells")
Check("spell damage: its spell damage", ns.BonusText(MIGHT, "kind", "undead"), "+400 SP use")
ns.SetRole("physical")
-- More ways a bonus is written.
local function Says(id, line, why, what)
  game.tooltips[id] = { "Item", line }
  return ns.BonusText(id, why, what, true)
end
Check("additional damage", Says(273507, "Use: Permanently enchant a Melee Weapon to do 6 additional damage against Elementals.",
  "kind", "elemental"), "+6 dmg")
Check("damage made bigger", Says(867, "Equip: Smite your target for 100 Holy damage. Damage is tripled against Undead.",
  "kind", "undead"), "x3 dmg")
Check("mana every 5 seconds", Says(18472, "Equip: Restores 9 Mana per 5 sec in Haunted areas.", "biome", "haunted"), "+9 mp5")
ns.SetRole("healer")
Check("damage and healing: healing, for a healer", Says(278433,
  "Equip: Increases damage and healing done by magical spells and effects by up to 20 in Haunted areas.",
  "biome", "haunted"), "+20 healing")
ns.SetRole("physical")
-- What your role cares for most first: for spell damage, spell damage before mana, whatever else.
local SP, MANA = 99961, 99962
ns.BIOME_ITEMS[SP], ns.BIOME_ITEMS[MANA] = { "forest" }, { "forest" }
game.tooltips[SP] = { "Jewel", "Equip: Increases damage and healing done by magical spells and effects by up to 24 in Forest "
  .. "and Grassland areas." }
game.tooltips[MANA] = { "Wind", "Use: Restores 126 mana. This effect is doubled in Forest and Grassland areas." }
game.names[MANA], game.levels[MANA], game.names[SP], game.levels[SP] = "Wind", 70, "Jewel", 51
table.insert(game.bags, MANA)
table.insert(game.bags, SP)
ns.SetRole("spells")
Fire("BAG_UPDATE_DELAYED")
local fitSpells = ns.Fitting(stillwind, 2981, true)
local at = {}
for index, item in ipairs(fitSpells) do at[item.id] = index end
Check("spell damage before mana, though its item level is lower", at[SP] < at[MANA], true)
Check("and it goes in the plan first", ns.Plan(stillwind, 2981).gear[1].id, SP)
ns.SetRole("physical")
table.remove(game.bags)
table.remove(game.bags)
ns.BIOME_ITEMS[SP], ns.BIOME_ITEMS[MANA] = nil, nil
Fire("BAG_UPDATE_DELAYED")
-- A text hidden in a fight is not read: not remembered, read when it shows.
local VEILED = 99963
ns.BIOME_ITEMS[VEILED] = { "forest" }
game.tooltips[VEILED] = { "Veiled", SECRET }
Check("a hidden line: not read", select(2, ns.BonusInfo(VEILED, "biome", "forest")), false)
Check("counts for your role until it is", ns.ForRole(VEILED, "biome", "forest"), "yes")
game.tooltips[VEILED] = { "Veiled", "Equip: Increases Spirit by 10 in Forest and Grassland areas." }
Check("readable later: read then", ns.BonusText(VEILED, "biome", "forest"), "+10 Spi")
game.loading[VEILED], game.tooltips[VEILED] = true, { "Veiled" }
ns.BIOME_ITEMS[VEILED] = nil
-- Some of a kind only: "Earth Elementals".
local HAMMER = 8708
game.tooltips[HAMMER] = { "Hammer", "Chance on hit: Deal 112 Fire damage. Deals 3 times as much damage to Earth "
  .. "Elementals, Fire Elementals, and Mountain Giants." }
local info = ns.BonusInfo(HAMMER, "kind", "elemental")
Check("a proc's multiplier", ns.BonusText(HAMMER, "kind", "elemental"), "x3 dmg proc")
Check("on only some of a kind", info.partial, true)
Check("a weapon's proc: physical damage", info.roles.physical, true)
Check("not on all of a kind (Undead)", ns.BonusInfo(CANNON, "kind", "undead").partial, false)
table.insert(game.bags, HAMMER)
game.slots[HAMMER] = "INVTYPE_2HWEAPON"
Fire("BAG_UPDATE_DELAYED")
local fit = ns.Fitting(gloom, 2981)
Check("some of a kind ranks after a biome's", fit[#fit].id, HAMMER)
Check("and does not light the kind", ns.Covered().kinds.elemental, nil)
table.remove(game.bags)
Fire("BAG_UPDATE_DELAYED")
-- Gear for another role is left out, unless everything is asked for.
local SNOWY = 274760 -- Everlook Delivery Bot: Snowy
table.insert(game.bags, SNOWY)
Fire("BAG_UPDATE_DELAYED")
game.tooltips[SNOWY] = { "Bot", "Use: Increases Frost and Shadow spell damage done by up to 29 for 15 sec. This effect "
  .. "is doubled in Snowy areas." }
Check("a spell-damage trinket's bonus", ns.BonusText(SNOWY, "biome", "snowy"), "+58 SP use")
local function Fitted(list, id)
  for _, item in ipairs(list) do if item.id == id then return true end end
  return false
end
Check("not for physical damage", Fitted(ns.Fitting(stillwind, 2981), SNOWY), false)
Check("shown when everything is asked for", Fitted(ns.Fitting(stillwind, 2981, true), SNOWY), true)
table.remove(game.bags)
Fire("BAG_UPDATE_DELAYED")
game.tooltips[RING] = { "Band", "Equip: Movement speed increased by 2% in Forest and Grassland areas." }
Check("run speed", ns.BonusText(RING, "biome", "forest"), "+2% run speed")
Check("is for no role", Fitted(ns.Fitting(stillwind, 2981), RING), false)
game.tooltips[HEART], game.tooltips[RING], game.tooltips[HAMMER] = nil, nil, nil
-- What a bonus is for: yes, no, or not understood. Only what is surely for you goes in a plan chosen for you.
local RESIST, ODD = 270275, 270226 -- two Forest trinkets
game.tooltips[RESIST] = { "Medallion", "Equip: Increases all resistances by 8 in Forest and Grassland areas." }
game.tooltips[ODD] = { "Banana", "Equip: Something strange happens in Forest and Grassland areas." }
local UNREAD = 270276 -- a Forest trinket whose text is not read yet
table.insert(game.bags, RESIST)
table.insert(game.bags, ODD)
table.insert(game.bags, UNREAD)
game.names[ODD], game.levels[ODD] = "Banana", 99 -- the highest item level: last only for not being understood
Fire("BAG_UPDATE_DELAYED")
Check("resistances: for no role", ns.ForRole(RESIST, "biome", "forest"), "no")
Check("a text not understood", ns.ForRole(ODD, "biome", "forest"), "unknown")
Check("a text not read yet: counts until it is", ns.ForRole(COLLAR, "place", 616), "yes")
local fitted = ns.Fitting(stillwind, 2981)
Check("not for your role: not listed", Fitted(fitted, RESIST), false)
Check("not understood: after everything understood", (function()
  local seen = false
  for _, item in ipairs(fitted) do
    if item.id == ODD then seen = true elseif seen and item.match ~= "unknown" then return false end
  end
  return seen
end)(), true)
local carried3 = game.bags
game.bags = { ODD } -- a free trinket slot beside the worn Rune
Fire("BAG_UPDATE_DELAYED")
Check("and never chosen for you, even for a free slot", Fitted(ns.Plan(stillwind, 2981).gear, ODD), false)
game.bags = carried3
table.remove(game.bags)
table.remove(game.bags)
table.remove(game.bags)
game.names[ODD], game.levels[ODD] = nil, nil
-- A trinket against only some of a kind is not chosen for you either (Onyxia: two trinkets fit).
local BLACK = 12463
game.tooltips[BLACK] = { "Talisman", "Equip: +50 Attack Power against Black Dragonkin." }
table.insert(game.bags, BLACK)
Fire("BAG_UPDATE_DELAYED")
local onyxia = ns.RAIDS[249].bosses[1]
Check("Onyxia: the whole kind's trinket in the plan", Fitted(ns.Plan(onyxia, 249).gear, EMBLEM), true)
Check("not the one against some Dragonkin", Fitted(ns.Plan(onyxia, 249).gear, BLACK), false)
table.remove(game.bags)
Fire("BAG_UPDATE_DELAYED")
local UTHER = 11302
game.tooltips[UTHER] = { "Uther's Strength", "Equip: 2% chance when struck by a melee attack to absorb 216 damage. "
  .. "This chance is doubled in Haunted areas." }
Check("a chance made bigger", ns.BonusText(UTHER, "biome", "haunted"), "x2 chance proc")
Check("when struck: for a tank", ns.BonusInfo(UTHER, "biome", "haunted").roles.tank, true)
Check("not for physical damage", ns.ForRole(UTHER, "biome", "haunted"), "no")
-- Choosing: the first click starts from what was shown, and changes only the item clicked.
ns.ToggleGear(gharalis.id, HEART)
Check("a third trinket takes the last one's place", table.concat(ns.Preset(gharalis.id), ","),
  table.concat({ SEAL, HEART }, ","))
Check("the gear is yours now", ns.Plan(gharalis, 2981).autoGear, nil)
Check("its consumables still chosen for you", ns.Plan(gharalis, 2981).autoUse, true)
ns.ToggleGear(gharalis.id, SEAL)
Check("chosen again: taken out", ns.Preset(gharalis.id)[1], HEART)
ns.ToggleGear(gharalis.id, RING)
Check("a ring can be chosen", ns.Preset(gharalis.id)[2], RING)
ns.ToggleGear(gharalis.id, RING)
ns.ToggleGear(gharalis.id, HEART)
Check("none left: the plan has none, not what fits", #ns.Plan(gharalis, 2981).gear, 0)
ns.ToggleGear(gharalis.id, 55557)
Check("chosen, then no longer had: not owned", ns.Plan(gharalis, 2981).gear[1].state, "missing")
game.bank[55557] = 1
Check("or left in the bank", ns.Plan(gharalis, 2981).gear[1].state, "bank")
game.bank[55557] = nil
ns.ToggleGear(gharalis.id, 55557)
ns.ToggleUse(gharalis.id, STONE)
Check("a consumable taken out", #ns.Plan(gharalis, 2981).use, 0)
ns.ToggleUse(gharalis.id, MIGHT)
Check("one you do not carry can be chosen", ns.Plan(gharalis, 2981).use[1].count, 0)
ns.ResetPlan(gharalis.id, "use")
Check("the consumables back to auto, alone", ns.Plan(gharalis, 2981).autoUse and not ns.Plan(gharalis, 2981).autoGear, true)
ns.ResetPlan(gharalis.id)
Check("back to what fits", #ns.Plan(gharalis, 2981).gear, 2)
Check("nothing saved", ns.Mine("presets")[gharalis.id] == nil and ns.Mine("use")[gharalis.id] == nil, true)

-- What you do not have: every item of the lists that fits, for your class and level.
local function Wished(boss, all)
  local out = {}
  for _, item in ipairs(ns.Missing(boss, 2981, all)) do out[item.id] = item end
  return out
end
local wish = Wished(gharalis)
Check("what you carry is not wished for", wish[SEAL] == nil and wish[CANNON] == nil, true)
Check("an Undead item you lack is", wish[19812] ~= nil, true)
Check("a kind's first", ns.Missing(gharalis, 2981)[1].why, "kind")
Check("no consumable", wish[STONE], nil)
game.slots[867], game.kinds[867] = "INVTYPE_CHEST", { 4, 4 } -- plate
game.tooltips[10805] = { "Trinket", "Classes: Druid" }
game.names[11920], game.levels[11920] = "Low Blade", 30
game.names[273049], game.names[273817] = "Twin", "Twin"
game.levels[273049], game.levels[273817] = 60, 62
wish = Wished(gharalis)
Check("plate for a warrior", wish[867] ~= nil, true)
Check("not an item its tooltip gives to another class", wish[10805], nil)
Check("not one 20 levels below yours", wish[11920], nil)
Check("one of each name: the higher item level", wish[273817] ~= nil and wish[273049] == nil, true)
local all = Wished(gharalis, true)
Check("everything, when asked", all[10805] ~= nil and all[11920] ~= nil, true)
game.class, game.className, game.classID = "MAGE", "Mage", 8
Check("no plate for a mage", Wished(gharalis)[867], nil)
game.class, game.className, game.classID = "PALADIN", "Paladin", 2
local gloomlurker = Boss(hyjal, "Old Gloomlurker")
Check("a paladin's own item (the tables' class list)", Wished(gloomlurker)[6953] ~= nil, true)
game.class, game.className, game.classID = "WARRIOR", "Warrior", 1
Check("not for a warrior", Wished(gloomlurker)[6953], nil)
game.slots[13246], game.kinds[13246] = "INVTYPE_LEGS", { 4, 3 } -- mail
Check("mail for a warrior at 60: one kind below plate", Wished(gharalis)[13246] ~= nil, true)
game.kinds[13246] = { 4, 2 } -- leather
Check("not leather", Wished(gharalis)[13246], nil)
game.kinds[13246] = { 4, 4 } -- plate
game.level = 30
Check("no plate below level 40", Wished(gharalis)[13246], nil)
game.level = 60
game.slots[13246], game.kinds[13246] = "INVTYPE_RANGEDRIGHT", { 2, 19 } -- a wand
Check("no wand for a warrior", Wished(gharalis)[13246], nil)
game.class, game.className, game.classID = "MAGE", "Mage", 8
Check("a wand for a mage", Wished(gharalis)[13246] ~= nil, true)
game.class, game.className, game.classID = "WARRIOR", "Warrior", 1
game.slots[13246], game.kinds[13246] = nil, nil
game.bank[19812] = 1
Check("not what is in your bank", Wished(gharalis)[19812], nil)
game.bank[19812] = nil
Check("how many of the bosses still alive it helps: none is Undead now", Wished(gharalis)[19812].helps, 0)
game.names[RUNE], game.levels[RUNE], game.names[PLAIN], game.levels[PLAIN] = "Rune", 80, "Plain", 80
game.names[19812], game.levels[19812] = "Rune of the Dawn", 61
Check("not a trinket 10 levels below the ones you wear", Wished(gharalis)[19812], nil)
game.names[RUNE], game.levels[RUNE], game.names[PLAIN], game.levels[PLAIN] = nil, nil, nil, nil
game.names[19812], game.levels[19812] = nil, nil
game.tooltips[278229] = { "Soulrip Staff", "Equip: Chance on harmful spell cast to deal 82 Shadow damage. Deals 3 "
  .. "times as much damage to Undead." }
Check("not what is for another role (a caster's staff)", Wished(gharalis)[278229], nil)
Check("unless everything is asked for", Wished(gharalis, true)[278229] ~= nil, true)
-- The biggest bonus of its kind first.
game.tooltips[19812] = { "Rune of the Dawn", "Equip: +48 Attack Power against Undead." }
game.tooltips[13246] = { "Argent Avenger", "Equip: +200 Attack Power against Undead." }
game.names[19812], game.names[13246] = "Rune of the Dawn", "Argent Avenger"
local order = {}
for index, item in ipairs(ns.Missing(gharalis, 2981)) do order[item.id] = index end
Check("+200 AP before +48 AP", order[13246] < order[19812], true)
game.names[19812], game.names[13246] = nil, nil
-- How many bosses an item helps: only where its bonus is for your role.
local locked2 = {}
for id, value in pairs(game.lock) do locked2[id] = value end
for id in pairs(game.lock) do game.lock[id] = nil end
Check("an item for your role against Undead, for no role in Forest: it helps the two Undead bosses",
  Wished(gharalis)[MIXED].helps, 2)
Check("counted everywhere when everything is asked for", Wished(gharalis, true)[MIXED].helps > 2, true)
for id, value in pairs(locked2) do game.lock[id] = value end
local sets = {}
for _, entry in ipairs(ns.SetsFor(gharalis, 2981)) do sets[entry.set.name] = entry end
Check("armour sets against Undead are offered", sets["Chain of the Scarlet Crusade"] ~= nil, true)
Check("with how many pieces you carry", sets["Chain of the Scarlet Crusade"].have, 0)
Check("not those for another kind", sets["Demonheart Raiment"], nil)
game.kinds[10332] = { 4, 2 } -- one piece of leather
sets = {}
for _, entry in ipairs(ns.SetsFor(gharalis, 2981)) do sets[entry.set.name] = entry end
Check("not a set one of whose pieces your class would not wear", sets["Chain of the Scarlet Crusade"], nil)
game.kinds[10332] = nil
-- The whole raid: what its plans need, and what would help the most bosses.
local locked = {}
for id, value in pairs(game.lock) do locked[id] = value end
for id in pairs(game.lock) do game.lock[id] = nil end
local pack = ns.Packing(2981)
Check("the whole raid: every boss still alive", pack.bosses, 13)
local packed = {}
for _, item in ipairs(pack.gear) do packed[item.id] = item end
Check("the gear of every plan, with how many bosses use it", packed[SEAL].bosses, 2)
Check("and where it is", packed[SEAL].state, "bags")
Check("the consumables of every plan", pack.use[1].id, STONE)
Check("a coating lasts the raid: one is enough", pack.use[1].need, 1)
Check("what would help the most bosses first", pack.wish[1].helps >= pack.wish[#pack.wish].helps, true)
Check("armour sets that would help, for the whole raid", #pack.sets > 0 and pack.sets[1].helps >= pack.sets[#pack.sets].helps, true)
Check("an Undead item helps the two Undead bosses", (function()
  for _, item in ipairs(pack.wish) do if item.id == 19812 then return item.helps end end
end)(), 2)
for id, value in pairs(locked) do game.lock[id] = value end

-------------------------------------------------------------------------------
-- The card.
-------------------------------------------------------------------------------
Go("Hyjal Summit", "", "Hyjal Summit", 2981) -- everyone but Nythus and The Wild King is dead
Check("it shows Nythus alone: The Wild King waits for him", CardRows(), 1)
game.worn[13] = EMBLEM
Fire("PLAYER_EQUIPMENT_CHANGED")
Check("the card's rows are unchanged by gear", CardRows(), 1)
for id in pairs(game.lock) do game.lock[id] = nil end
Fire("UPDATE_INSTANCE_INFO")
Check("a fresh raid: Bandalar alone", CardRows(), 1)
-- Each boss's plan: a boss alone has big icons on a line of their own, one of several small ones after its name.
ns.Refresh()
local cardRows = select(2, ns.Card())
Check("the next boss's plan on the card: the trinket for your role's stat first (+42 AP)", cardRows[1].icons[1].itemID, RUNE)
Check("then the place item (its text not read)", cardRows[1].icons[2].itemID, COLLAR)
Check("in your bags", cardRows[1].icons[1].stateName, "bags")
Check("an amber edge says so", cardRows[1].icons[1].todo.shown, true)
Check("and no badge", cardRows[1].icons[1].badge.shown, false)
Check("nothing after the plan: what it takes off is not drawn", cardRows[1].icons[3].shown, false)
Check("its tooltip names what it takes the place of", cardRows[1].icons[1].hint,
  "Click: put it on in place of " .. ns.ItemName(EMBLEM) .. " (out of combat).")
Check("the second, the other", cardRows[1].icons[2].hint,
  "Click: put it on in place of " .. ns.ItemName(PLAIN) .. " (out of combat).")
Check("the icons left to right", cardRows[1].icons[2].point[3] > cardRows[1].icons[1].point[3], true)
Check("the card is as wide as what is in it", card().width, #"Bandalar, Summit Guardian" * 6 + 16)
cardRows[1].icons[1].scripts.OnClick(cardRows[1].icons[1])
Check("a click on one to put on: in the place of the first to take off", equipped and equipped[1] == RUNE
  and equipped[2], 13)
equipped = nil
game.worn[13] = RUNE
Fire("PLAYER_EQUIPMENT_CHANGED")
Check("worn: no edge", cardRows[1].icons[1].itemID == RUNE and cardRows[1].icons[1].todo.shown, false)
game.worn[13] = EMBLEM
Fire("PLAYER_EQUIPMENT_CHANGED")
-- A consumable you carry, used with a click on the card, out of combat: a secure button laid over its icon.
local bandalar = Boss(hyjal, "Bandalar, Summit Guardian")
table.insert(game.bags, MIGHT)
ns.Mine("use")[bandalar.id] = { STONE, MIGHT }
Fire("BAG_UPDATE_DELAYED")
local users = ns.CardUsers()
Check("a use button over the stone", users[1] and users[1].shown and users[1].point and users[1].point[2] ~= nil, true)
Check("it puts the stone on the weapon", users[1]:GetAttribute("macrotext"), "/use item:" .. STONE .. "\n/use 16")
Check("and one over the potion: it uses it", users[2]:GetAttribute("macrotext"), "/use item:" .. MIGHT)
Check("its icon says so", users[2].icon.hint, "Click: use it (out of combat).")
game.worn[17], game.slots[55558], game.weaponEnchant = 55558, "INVTYPE_WEAPON", 2684
game.worn[16] = 55556
ns.Refresh()
Check("two weapons, the first coated: the stone goes on the second", users[1]:GetAttribute("macrotext"), "/use item:" .. STONE .. "\n/use 17")
game.worn[17], game.worn[16] = nil, nil
ns.Refresh()
Check("a stone already on: no button for it, the potion's first", users[1]:GetAttribute("macrotext"), "/use item:" .. MIGHT)
game.weaponEnchant = nil
ns.Refresh()
Fire("PLAYER_REGEN_DISABLED") -- before the lockdown: they go
Check("combat begins: the use buttons hidden", users[1].shown, false)
Check("and unanchored from the card", users[1].point, nil)
game.combat = true
Fire("UNIT_AURA", "player")
Fire("BAG_UPDATE_DELAYED")
Check("in combat they stay off (and nothing is set on them)", users[1].shown, false)
game.combat = false
Fire("PLAYER_REGEN_ENABLED")
Check("after combat: back", users[1].shown, true)
ns.Mine("use")[bandalar.id] = nil
table.remove(game.bags)
Fire("BAG_UPDATE_DELAYED")
Check("nothing to use: none shown", users[1].shown, false)
Check("one you have nothing for, grey", cardRows[1].info.text:find(ns.Hex(ns.DIM, "Humanoid"), 1, true) ~= nil, true)
Check("a biome you have something for", cardRows[1].info.text:find(ns.Hex(ns.LIT, "Forest"), 1, true) ~= nil, true)
Check("not one you have nothing for", cardRows[1].info.text:find("Mountain", 1, true), nil)
-- The rows after the first: Bandalar dead, each wing's first boss can be pulled.
game.lock[bandalar.id] = true
Fire("UPDATE_INSTANCE_INFO")
Check("Bandalar dead: a row for each wing's first boss", CardRows(), 3)
Check("the second, Ancient of Decay", cardRows[2].name.text, "Ancient of Decay")
ns.Mine("use")[3344] = { STONE } -- a consumable chosen for Ancient of Decay
ns.Refresh()
local function IconOf(row, itemID)
  for slot, icon in ipairs(row.icons) do if icon.shown and icon.itemID == itemID then return icon, slot end end
end
local stone, last = IconOf(cardRows[2], STONE)
Check("its consumable last, at the right edge", stone ~= nil and not cardRows[2].icons[last + 1].shown and stone.point[3], -2)
Check("with the count you carry", stone.count.text, "1")
Check("small icons", stone.width, 20)
Check("one line each: no kinds", cardRows[2].info.shown, false)
local over = false
for _, user in ipairs(ns.CardUsers()) do over = over or (user.shown and user.icon == stone) end
Check("a use button over it too", over, true)
ns.Mine("use")[3344] = nil
ns.Refresh()
Check("physical damage: no spell-damage potion on the card", IconOf(cardRows[2], PURGE), nil)
Go("Hyjal Summit", "Verdant Labyrinth", "Hyjal Summit", 2981)
Check("in its wing: alone, with its kind. Only a spell potion of yours is for it: grey for physical damage",
  cardRows[1].info.shown and cardRows[1].info.text:find(ns.Hex(ns.DIM, "Elemental"), 1, true) ~= nil, true)
Check("big icons", cardRows[1].icons[1].width, 26)
Go("Hyjal Summit", "", "Hyjal Summit", 2981)
-- A buff that comes or goes shows at once.
ns.Mine("use")[3344] = { STONE }
ns.Refresh()
game.weaponEnchant = 2684
Fire("UNIT_AURA", "target")
Check("another's buffs change nothing", IconOf(cardRows[2], STONE).stateName, "bags")
Fire("UNIT_INVENTORY_CHANGED", "player")
Check("your weapon's do", IconOf(cardRows[2], STONE).stateName, "applied")
game.weaponEnchant = nil
ns.Mine("use")[3344] = nil
game.lock[bandalar.id] = nil
Fire("UPDATE_INSTANCE_INFO")
Fire("UNIT_AURA", "player")
-- In combat: stays, fades or hides; off is off. The client calls PLAYER_REGEN_DISABLED before its lockdown begins.
Fire("PLAYER_REGEN_DISABLED")
Check("fades as combat begins, by default", card().alpha, 0.35)
Check("its icons let clicks through", cardRows[1].icons[1].mouse, false)
game.combat = true
BiomeTrinketsDB.hud.mode = "hide"
Fire("PLAYER_REGEN_DISABLED")
Check("or hides", card().shown, false)
BiomeTrinketsDB.hud.mode = "show"
Fire("PLAYER_REGEN_DISABLED")
Check("or stays", card().alpha == 1 and card().shown, true)
game.combat = false
Fire("PLAYER_REGEN_ENABLED")
BiomeTrinketsDB.hud.mode = "fade"
Check("after combat: whole again", card().alpha, 1)
BiomeTrinketsDB.hud.off = true
ns.Refresh()
Check("off: hidden out of combat too", card().shown, false)
BiomeTrinketsDB.hud.off = false
ns.Refresh()
Check("locked: clicks pass through", card().mouse, false)
-- Moving it: shown outside a raid while unlocked, its place kept.
Go("Mount Hyjal")
BiomeTrinketsDB.hud.locked = false
ns.Refresh()
Check("unlocked: shown outside a raid, to be moved", card().shown, true)
Check("and takes the mouse", card().mouse, true)
Check("its title says how", card().title.text, "Drag me, then Lock in /biome")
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
game.worn[13], game.worn[14] = RUNE, PLAIN
Go("Hyjal Summit", "", "Hyjal Summit", 2981)
ns.preview = 249
SlashCmdList.BIOMETRINKETS("")
local window = ns.Window()
local bossRows, lines, planIcons, tags = ns.WindowParts()
local function Visible(frame)
  while frame do
    if not frame.shown then return false end
    frame = frame.parent
  end
  return true
end
-- A chip, tab or button by its label: the one on screen.
local function Click(text)
  for _, frame in ipairs(frames) do
    if frame.label and frame.label.text == text and frame.scripts.OnClick and Visible(frame) then
      frame.scripts.OnClick(frame)
      return frame
    end
  end
  error("no button " .. text, 2)
end
local function Shown(list)
  local n = 0
  for _, frame in ipairs(list) do n = n + (frame.shown and 1 or 0) end
  return n
end
-- A line of the lists on screen, by what it shows.
local function Line(kind, id)
  for _, line in ipairs(lines) do
    if line.shown and line.data and line.data.kind == kind and (id == nil or line.data.id == id) then return line end
  end
end
local function Data(kind, id)
  for _, data in ipairs(select(5, ns.WindowParts())) do
    if data.kind == kind and (id == nil or data.id == id) then return data end
  end
end
Check("/biome opens the window", window.shown, true)
Check("on the raid you are in", ns.preview, 2981)
Check("a row for the whole raid, and one for each of Hyjal's thirteen bosses", Shown(bossRows), 14)
Check("the whole raid first", bossRows[1].name.text, "Whole raid")
Check("dead ones say so", bossRows[3].sub.text, ns.Hex(ns.DIM, "Defeated"))
Check("and how many are", window.bossCount.text, "11 of 13 defeated")
Check("the boss shown is the next one", window.detail.name.text, "Nythus the Dreambound")
Check("its row is marked", bossRows[13].selected.shown and not bossRows[12].selected.shown, true)
Check("and says it is next", bossRows[13].sub.text:find("Next", 1, true) ~= nil, true)
Check("as does the boss's own heading", window.detail.status.text:find("Next boss", 1, true) ~= nil, true)
Check("what it is, as a tag", tags[1].label.text, "Dragonkin")
Check("where: the raid's biomes, as tags", tags[2].label.text .. "," .. tags[3].label.text, "Forest,Mountain")
Check("a row shows what its plan has for that boss alone", bossRows[13].icons[1].shown, true)
Check("not what every boss of the raid shares (a Forest trinket)", bossRows[14].icons[1].shown, false)
ns.Select(3349)
Check("a boss waiting for one other says which", window.detail.status.text, ns.Hex(ns.DIM, "After Nythus the Dreambound"))
SlashCmdList.BIOMETRINKETS("")
Check("/biome again closes it", window.shown, false)
SlashCmdList.BIOMETRINKETS("")
Check("open again: back on the next boss", window.detail.name.text, "Nythus the Dreambound")
-- The lists: your gear that fits, ticked when the plan has it. A click on a line changes the plan.
local emblem = Line("gear", EMBLEM)
Check("your gear that fits is listed", emblem ~= nil, true)
Check("ticked: in the plan", emblem.tick.shown, true)
Check("why it fits", emblem.why.text:find("vs Dragonkin", 1, true) ~= nil, true)
Check("in your bags", emblem.state.text, ns.Hex(ns.AMBER, "in bags"))
Check("its slot and item level", emblem.slot.text, "Trinket")
local slots = ns.TrinketSlots()
Check("the plan's two trinkets in their slots: the worn +42 AP Rune, then it", slots[1].item.itemID == RUNE
  and slots[2].item.itemID, EMBLEM)
Check("chosen for you", window.plan.reset.shown, false)
emblem.scripts.OnClick(emblem)
Check("a click takes it out of the plan", ns.Plan(nythus, 2981).gear[1].id ~= EMBLEM, true)
Check("unticked", Line("gear", EMBLEM).tick.shown, false)
Check("the plan is yours now: it can go back", window.plan.reset.shown, true)
Line("gear", EMBLEM).scripts.OnClick(Line("gear", EMBLEM))
Check("a click puts it back", ns.Plan(nythus, 2981).gear[#ns.Plan(nythus, 2981).gear].id, EMBLEM)
Check("the plan says it is edited", window.plan.mode.text:find("Edited: gear", 1, true) ~= nil, true)
Check("the plan's second slot", slots[2].item.itemID, EMBLEM)
-- A slot: a click lists every trinket you have, those with a bonus for the boss first; the one picked takes it.
local function PickerRow(test)
  for _, row in ipairs(ns.Picker().rows) do
    if row.shown and row.data and test(row.data) then return row end
  end
end
equipped = nil
slots[2].item.scripts.OnClick(slots[2].item, "LeftButton")
local picker = ns.Picker()
Check("a click on a slot opens the list of your trinkets", picker.shown, true)
Check("nothing is put on from the window", equipped, nil)
Check("those with a bonus here first", picker.lines[2].kind == "pick" and picker.lines[2].why ~= nil, true)
Check("the one in the slot marked", PickerRow(function(d) return d.id == EMBLEM end).mark.shown, true)
local plainRow = PickerRow(function(d) return d.id == PLAIN end)
Check("a trinket with no bonus here is listed too", plainRow ~= nil, true)
Check("saying so", plainRow.why.text, ns.Hex(ns.DIM, "no bonus here"))
Check("among your other trinkets", plainRow.data.plain, true)
plainRow.scripts.OnClick(plainRow)
Check("picked: it takes the slot", slots[2].item.itemID, PLAIN)
Check("the list closes", picker.shown, false)
Check("a worn trinket with no bonus: worn", slots[2].item.stateName, "worn")
Check("and not taken off", #ns.Out(nythus, 2981, ns.Plan(nythus, 2981)), 0)
slots[2].item.scripts.OnClick(slots[2].item, "RightButton")
Check("a right-click empties the slot", slots[2].item.itemID, nil)
Check("the rest of the plan stays", ns.Plan(nythus, 2981).gear[1].id, RUNE)
slots[2].scripts.OnClick(slots[2], "LeftButton")
local emblemRow = PickerRow(function(d) return d.id == EMBLEM end)
emblemRow.scripts.OnClick(emblemRow)
Check("an empty slot lists them too; the one picked fills it", slots[2].item.itemID, EMBLEM)
ns.SetTrinket(nythus.id, 1, EMBLEM)
Check("a trinket picked for the other slot: the two swap", slots[1].item.itemID == EMBLEM and slots[2].item.itemID, RUNE)
slots[1].scripts.OnClick(slots[1], "LeftButton")
local clearRow = PickerRow(function(d) return d.kind == "clear" end)
clearRow.scripts.OnClick(clearRow)
Check("the list's last line empties the slot", ns.Plan(nythus, 2981).gear[1].id == RUNE and #ns.Plan(nythus, 2981).gear, 1)
slots[1].scripts.OnClick(slots[1], "LeftButton")
slots[1].scripts.OnClick(slots[1], "LeftButton")
Check("the same slot again closes the list", picker.shown, false)
local plainPlan = planIcons[1]
ns.Mine("presets")[nythus.id] = { RUNE, RING }
ns.Refresh()
Check("other gear beside the slots", plainPlan.itemID, RING)
plainPlan.scripts.OnClick(plainPlan, "LeftButton")
Check("a click on it does nothing in the window", equipped, nil)
plainPlan.scripts.OnClick(plainPlan, "RightButton")
Check("a right-click takes it out", #ns.Plan(nythus, 2981).gear, 1)
ns.Mine("presets")[nythus.id] = { RUNE }
ns.Refresh()
game.shift, game.names[EMBLEM] = true, "Draconic Infused Emblem"
Line("gear", EMBLEM).scripts.OnClick(Line("gear", EMBLEM))
Check("shift-click links the item instead", linked, "|Hitem:" .. EMBLEM .. "|h")
game.shift = false
game.names[EMBLEM] = nil
Click("Reset to auto")
Check("back to automatic", ns.Mine("presets")[nythus.id], nil)
local carried = game.bags
game.bags, game.worn[13] = {}, nil
Fire("BAG_UPDATE_DELAYED")
Check("carrying nothing that fits: the list says so", Line("empty").empty.text, "Nothing you carry has a bonus for this boss.")
game.bags, game.worn[13] = carried, RUNE
Fire("BAG_UPDATE_DELAYED")
local flaskLines = ns.PLACE_CONSUMABLES
Check("no consumable against a dragon, but a flask of the raid's", Line("use", ACCURACY).slot.text, "Flask")
Check("with why it fits", Line("use", ACCURACY).why.text:find("Hyjal Summit", 1, true) ~= nil, true)
ns.PLACE_CONSUMABLES = {}
ns.Refresh()
Check("no consumable fits: the list says so", Line("empty") ~= nil
  and Line("empty").empty.text == "No consumable has a bonus against Dragonkin.", true)
ns.PLACE_CONSUMABLES = flaskLines
ns.Refresh()
-- An Undead boss: its consumables, with how many you carry.
ns.Select(gharalis.id)
Check("a boss chosen in the list is shown", window.detail.name.text, "Gharalis the Abyssal")
Check("dead: its heading says so", window.detail.status.text, ns.Hex(ns.DIM, "Defeated"))
Check("and its subzone", window.detail.where.text, "The Undergrove  \194\183  Hyjal Summit")
Check("a consumable you carry", Line("use", STONE).state.text, ns.Hex(ns.AMBER, "1 in bags"))
Check("the plan says which consumable you do not have", window.plan.todo.text:find("no item " .. MIGHT, 1, true) ~= nil, true)
Check("what it is", Line("use", STONE).slot.text, "Weapon")
Check("in the plan, chosen for you", Line("use", STONE).tick.shown, true)
Check("not one for another class", Line("use", OIL), nil)
local might = Line("use", MIGHT)
Check("one you do not carry says so", might.state.text, ns.Hex(ns.RED, "none"))
might.scripts.OnClick(might)
Check("a click puts it in the plan", ns.Plan(gharalis, 2981).use[2].id, MIGHT)
local mightIcon
for _, icon in ipairs(planIcons) do if icon.shown and icon.itemID == MIGHT then mightIcon = icon end end
Check("the plan shows it, as one you do not have", mightIcon and mightIcon.stateName, "missing")
Check("in the window with a badge", mightIcon.badge.shown, true)
ns.ResetPlan(gharalis.id)
-- What fits that you lack: for your class and level, or everything.
Check("what you lack is listed", Data("wish", 19812) ~= nil, true)
Check("not what your class cannot use", Data("wish", 10805), nil)
Click("Only what I would use")
Check("the filter off: everything", Data("wish", 10805) ~= nil, true)
Check("saved", BiomeTrinketsDB.window.allClasses, true)
Click("Only what I would use")
Check("armour sets that fit", Data("set") ~= nil, true)
-- The lists scroll with the mouse wheel.
local first = lines[1].data
window.list.scripts.OnMouseWheel(window.list, -1)
Check("the wheel scrolls them", lines[1].data ~= first and lines[1].data == select(5, ns.WindowParts())[4], true)
Check("a scroll bar shows there is more", window.bar.shown, true)
ns.Scroll(1000)
Check("no further than the end", lines[1].data, select(5, ns.WindowParts())[#select(5, ns.WindowParts()) - #lines + 1])
-- The card's settings, at the bottom.
Go("Mount Hyjal")
Click("Hides")
Check("the window sets the card's combat behaviour", BiomeTrinketsDB.hud.mode, "hide")
BiomeTrinketsDB.hud.mode = "fade"
Click("The Barrow Deeps")
Check("a raid's tab shows that raid", ns.preview, 3052)
Check("its nine bosses", Shown(bossRows), 10)
Check("from its next boss", window.detail.name.text, "Chillhowl")
Check("its subzone's biomes", tags[3].label.text, "Snowy")
ns.Select(3488)
Check("Umbrinoth waits for Sonya", window.detail.status.text, ns.Hex(ns.DIM, "After Sonya Darkhallow"))
local sonya = Boss(barrow, "Sonya Darkhallow")
local sonyaArea = sonya.area
sonya.area = nil -- as in a raid still to be mapped
ns.Select(3490)
Check("its subzone not known yet: a tag says so", tags[3].label.text, "?")
Check("and its heading", window.detail.where.text, "Subzone unknown until its first pull  \194\183  The Barrow Deeps")
Check("waiting for others: its heading says for whom", window.detail.status.text, ns.Hex(ns.DIM, "After 5 bosses"))
sonya.area = sonyaArea
game.names[DEMONIC] = "Potion of Demon Slaying"
ns.Select(3485) -- Ravus and Darlissa: Demons, nothing of yours fits
Check("an empty plan says what to get", window.plan.empty.text, "Nothing you have helps here. Get Potion of Demon Slaying or Hyjal flask.")
Check("and not how it is chosen", window.plan.mode.shown, false)
-- The preview: the card for the raid in view, outside raids; and a boss's fight.
Check("no preview: no card outside a raid", card().shown, false)
ns.Mine("use")[3491] = { STONE } -- Chillhowl: a stone you carry
ns.Select(3491)
local previewChip = Click("Preview")
Check("the preview shows the card", card().shown, true)
Check("at the boss chosen", cardRows[1].name.text, "Chillhowl")
Check("with the stone", IconOf(cardRows[1], STONE) ~= nil, true)
local anyUser = false
for _, user in ipairs(ns.CardUsers()) do anyUser = anyUser or user.shown end
Check("but nothing to click to use: it is not a raid", anyUser, false)
ns.Mine("use")[3491] = nil
ns.Refresh()
Check("it says it is a preview", card().title.text, "Preview")
Check("where Chillhowl is fought: Amethrax with it", CardRows(), 2)
Check("the chip is lit", previewChip.label.text == "Preview" and Visible(previewChip), true)
bossRows[3].scripts.OnClick(bossRows[3])
Check("a click on a boss shows it", window.detail.name.text, "Elder Tangleclaw")
Check("the preview follows: that boss alone", CardRows() == 1 and cardRows[1].name.text, "Elder Tangleclaw")
Click("Outside its wing")
Check("before you walk there: the five in front of the door", CardRows(), 5)
Click("Outside its wing")
Check("and back at the boss", CardRows(), 1)
-- Any boss, also with the whole raid dead on the lock.
for _, boss in ipairs(barrow) do game.lock[boss.id] = true end
ns.Select(3488)
ns.Refresh()
Check("a cleared raid: Umbrinoth previewed all the same", CardRows() == 1 and cardRows[1].name.text, "Umbrinoth")
Click("Show as in combat")
Check("his fight too", card().alpha == 0.35 and cardRows[1].name.text, "Umbrinoth")
Click("Show as in combat")
Click("Outside its wing")
Check("outside: Sonya and all before her dead, the other two behind the door still there", Names(ns.Upcoming(3052, ns.Checkpoint())),
  "Del'lynar Songwood, Torment of the Sayaad, Umbrinoth")
Click("Outside its wing")
ns.Select(3491)
Click("Show as in combat")
Check("Chillhowl's fight: without Amethrax, who is near", CardRows(), 1)
Click("Show as in combat")
ns.Select(3490)
Click("Outside its wing")
Check("outside Sonya's: the three behind the door", CardRows(), 3)
ns.Select(ns.RAID_ROW)
ns.Refresh()
Check("the whole raid chosen: its start", CardRows() == 5 and cardRows[1].name.text, "Chillhowl")
Check("the list still tells the lock", bossRows[2].sub.text, ns.Hex(ns.DIM, "Defeated"))
for _, boss in ipairs(barrow) do game.lock[boss.id] = nil end
ns.Select(3486)
Click("Outside its wing")
Click("Show as in combat")
Check("its fight: that boss alone on the card", CardRows(), 1)
Check("named on the card", select(2, ns.Card())[1].name.text, "Elder Tangleclaw")
Check("as in combat: faded", card().alpha, 0.35)
Check("the list says it is fought", bossRows[3].sub.text:find("Fighting", 1, true) ~= nil, true)
Check("and not that another is next", bossRows[2].sub.text:find("Next", 1, true), nil)
BiomeTrinketsDB.hud.mode = "hide"
ns.Refresh()
Check("set to hide: hidden in the fight", card().shown, false)
BiomeTrinketsDB.hud.mode = "fade"
Click("Show as in combat")
Check("again: the fight ends", bossRows[3].sub.text:find("Fighting", 1, true), nil)
Check("out of combat again", card().alpha, 1)
Click("Move")
Check("the card can be moved", BiomeTrinketsDB.hud.locked, false)
Click("Lock")
Check("and locked", BiomeTrinketsDB.hud.locked, true)
BiomeTrinketsDB.hud.point = { "TOPLEFT", "TOPLEFT", 1, 1 }
Click("Reset position")
Check("and put back", BiomeTrinketsDB.hud.point, nil)
Click("Show it")
Check("the card can be turned off", BiomeTrinketsDB.hud.off, true)
Check("then the preview shows nothing", card().shown, false)
Click("Show it")
Check("and on", card().shown, true)
-- The whole raid: what to bring, and what would help most.
Click("The Barrow Deeps")
Click("Hyjal Summit")
local held = {}
for id, value in pairs(game.lock) do held[id] = value end
for id in pairs(game.lock) do game.lock[id] = nil end
ns.Select(ns.RAID_ROW)
local more
for _, tag in ipairs(tags) do if tag.shown and tag.label.text:sub(1, 1) == "+" then more = tag end end
Check("tags that do not fit: one says how many more", more ~= nil, true)
Check("and names them", more.tip ~= nil and more.tip ~= "", true)
for id, value in pairs(held) do game.lock[id] = value end
ns.Refresh()
Check("the whole raid chosen", window.detail.name.text, "Whole raid")
-- What you play: the window says it and changes it.
BiomeTrinketsDB.roles["Tester-Realm"] = nil
ns.Refresh()
local roles = window.roles
Check("your class's usual role, lit and asking", roles.physical.label.text, "Physical?")
Check("the others not lit", roles.spells.label.text, "Spells")
Click("Physical?")
Check("a click on it confirms it", ns.RoleSet() and roles.physical.label.text, "Physical")
Click("Spells")
Check("a click on another: that one", ns.Role(), "spells")
Click("Physical")
Check("and back", ns.Role(), "physical")
Check("its row marked", bossRows[1].selected.shown, true)
Check("no plan of its own", window.plan.shown, false)
Check("but what is left to do", window.raidBox.shown, true)
local function TagWith(text)
  for _, tag in ipairs(tags) do if tag.shown and tag.label.text:find(text, 1, true) then return tag end end
end
Check("what its bosses are, as tags", TagWith("Dragonkin") ~= nil, true)
Check("what you have something for first", tags[1].label.text:find("Forest", 1, true) ~= nil, true)
Check("what to bring", Data("head").text, "Gear your plans use")
Check("armour sets among what would help", Data("set") ~= nil, true)
Go("Hyjal Summit", "", "Hyjal Summit", 2981)
Check("in a raid the card is the raid's, not the preview", card().title.text == "" and cardRows[1].name.text, "Nythus the Dreambound")
Go("Mount Hyjal")
BiomeTrinkets_OnAddonCompartmentClick()
Check("the addon list's button toggles it", window.shown, false)
Check("closing the window ends the preview", card().shown, false)
Check("and its fight", ns.previewFight, false)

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

-------------------------------------------------------------------------------
-- The minimap button: ours without LibDBIcon, LibDBIcon's with it.
-------------------------------------------------------------------------------
local launcher = WITH_MENU and icons.registered.BiomeTrinkets.object
local function MiniClick(button)
  if launcher then launcher.OnClick(nil, button) else mini.scripts.OnClick(mini, button) end
end
local function MiniTip()
  if launcher then
    GameTooltip:SetOwner(nil)
    launcher.OnTooltipShow(GameTooltip)
  else
    mini.scripts.OnEnter(mini)
  end
  return table.concat(GameTooltip.lines, "\n")
end
local function MiniShown()
  if launcher then return not icons.hidden.BiomeTrinkets end
  return mini.shown
end
Check("the window closed before", window.shown, false)
MiniClick("LeftButton")
Check("a click on the minimap button opens the window", window.shown, true)
Check("its box there ticked", window.minimap.tick.shown, true)
MiniClick("LeftButton")
Check("a click again closes it", window.shown, false)
printed = {}
MiniClick("RightButton")
Check("a right-click says what the addon sees", printed[1] ~= nil and printed[1]:find("you are in", 1, true) ~= nil, true)
Check("and leaves the window", window.shown, false)
local tip = MiniTip()
Check("its tooltip: where you are", tip:find("Southern Peaks", 1, true) ~= nil, true)
Check("the biomes", tip:find("Biomes: Forest and Grassland, Mountainous, Snowy", 1, true) ~= nil, true)
Check("in a raid, the bosses next", tip:find("Hyjal Summit, next: ", 1, true) ~= nil, true)
Check("what a click does", tip:find("Click: the window.", 1, true) ~= nil, true)
Go("Mount Hyjal")
Check("outside a raid, no bosses", MiniTip():find("next:", 1, true), nil)

ns.Open()
Click("Minimap button")
Check("the window's box hides it", MiniShown(), false)
Check("saved", BiomeTrinketsDB.minimap.hide, true)
Check("the box unticked", window.minimap.tick.shown, false)
if not launcher then
  mini:Show()
  Check("shown by something else while hidden: hidden again", mini.shown, false)
end
ns.Open()
printed = {}
SlashCmdList.BIOMETRINKETS("minimap")
Check("/biome minimap shows it again", MiniShown(), true)
Check("and says so", printed[1], ns.TITLE .. "minimap button shown")
Check("the help names it", (function()
  printed = {}
  SlashCmdList.BIOMETRINKETS("help")
  return printed[1]:find("/biome minimap", 1, true) ~= nil
end)(), true)
-- A minimap addon that tucks the button away keeps it there: a refresh changes nothing that did not change.
if launcher then icons.hidden.BiomeTrinkets = true else mini.shown = false end
ns.Refresh()
Check("a refresh does not pull it back from a minimap addon", MiniShown(), false)
if launcher then icons.hidden.BiomeTrinkets = false else mini.shown = true end

if not launcher then
  local saved = BiomeTrinketsDB.minimap
  mini.scripts.OnDragStart(mini)
  Check("dragged: it follows the cursor", mini.scripts.OnUpdate ~= nil, true)
  game.cursor = { 500 * 0.8, 400 * 0.8 + 50 } -- straight above the centre
  mini.scripts.OnUpdate(mini)
  Check("above the minimap: 90 degrees", ("%.1f"):format(saved.minimapPos), "90.0")
  Check("and placed there", ("%.1f %.1f"):format(mini.point[3], mini.point[4]), "0.0 75.0")
  game.cursor = { 500 * 0.8 - 40, 400 * 0.8 - 40 } -- down and left, in screen pixels: the scale counts
  mini.scripts.OnUpdate(mini)
  Check("below and left: 225 degrees", ("%.1f"):format(saved.minimapPos), "225.0")
  game.cursor = { SECRET_ID, 1 }
  mini.scripts.OnUpdate(mini)
  Check("a hidden cursor position moves nothing", ("%.1f"):format(saved.minimapPos), "225.0")
  mini.scripts.OnDragStop(mini)
  Check("dropped: it stops following", mini.scripts.OnUpdate, nil)
end

return checks
