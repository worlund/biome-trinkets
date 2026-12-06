-- Offline check of the Biome Trinkets addon under Lua 5.1 with a stand-in for
-- the game and for Forever Trinket Menu. It proves the lookups and the marking
-- logic, not that the client or the other addon behave as the stand-ins do.
-- Run through tools\test.py. WITH_MENU is false for the run without the menu.
local DATA, AREAS, MAIN, OPTIONS, SETUPS, WITH_MENU = ...

-- Secret values: any use of one but passing it on raises, as in game. type()
-- still calls them a string and a number, so only issecretvalue tells.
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
  zone = "Wetlands", subzone = "", instance = nil, combat = false,
  worn = {},        -- slot -> item ID
  bags = {},        -- list of item IDs in bag 0
  tooltips = {},    -- item ID -> list of lines
  names = {},
  now = 1700000000,
  loading = {},     -- item ID -> true: the client does not have its text yet
  requested = {},   -- item IDs the addon asked the client to load
  -- What this client calls some areas: a raid wing the English lists do not know, and two zones in German.
  areaNames = { [17179] = "Frozen Vault", [11] = "Sumpfland", [15] = "D\195\188stermarschen", [618] = "\208\151\208\184\208\188\208\189\208\184\208\181 \208\154\208\187\209\142\209\135\208\184" },
}

local function Widget(protected)
  local w = { scripts = {}, hooks = {}, events = {}, shown = true, level = 1, protected = protected, children = 0 }
  function w:SetScript(name, fn) self.scripts[name] = fn end
  function w:HookScript(name, fn) self.hooks[name] = fn end
  function w:SetText(text) self.text = text end
  function w:GetText() return self.text end
  function w:SetTexture(texture) self.texture = texture end
  function w:SetAlpha(alpha) self.alpha = alpha end
  function w:SetSize(width, height) self.width, self.height = width, height end
  function w:SetPoint(point, _, _, x, y) self.point = { point, x, y } end
  function w:SetWidth(width) self.width = width end
  function w:SetHeight(height) self.height = height end
  function w:GetWidth() return self.width or 0 end
  function w:GetHeight() return self.height or 0 end
  function w:GetCenter() return 0, 0 end
  function w:GetPoint() return "CENTER", nil, "CENTER", 0, 0 end
  function w:GetEffectiveScale() return 1 end
  function w:CreateFontString() return Widget() end
  function w:CreateAnimationGroup()
    local group = Widget()
    group.playing = false
    function group:Play() self.playing = true end
    function group:Stop() self.playing = false end
    function group:IsPlaying() return self.playing end
    function group:CreateAnimation() return Widget() end
    return group
  end
  function w:AddLine(text) self.lines = self.lines or {}; self.lines[#self.lines + 1] = text end
  function w:Show() self.shown = true end
  function w:Hide() self.shown = false end
  function w:SetShown(on) self.shown = on and true or false end
  function w:IsShown() return self.shown end
  function w:IsProtected() return self.protected and true or false end
  function w:GetFrameLevel() return self.level end
  function w:SetFrameLevel(level) self.level = level end
  function w:RegisterEvent(e) self.events[e] = true end
  function w:UnregisterEvent(e) self.events[e] = nil end
  function w:CreateTexture() return Widget() end
  -- Setters do nothing; any other unknown field is nil, as on a real frame.
  return setmetatable(w, { __index = function(_, key)
    if type(key) == "string" and (key:find("^Set") or key:find("^Clear") or key:find("^Enable")
      or key:find("^Register") or key:find("^Start") or key:find("^Stop")) then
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
  if parent then parent.children = parent.children + 1 end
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
function GetMinimapZoneText() return game.subzone end
function IsInInstance() return game.instance ~= nil, game.instance and "party" or "none" end
function GetInstanceInfo()
  return game.instance or "Eastern Kingdoms", game.instance and "party" or "none", 1, "", 5, 0, false, game.instanceMap or 0
end
function InCombatLockdown() return game.combat end
function time() return game.now end
C_Map = { GetAreaInfo = function(areaID) return game.areaNames[areaID] end }
function GetInventoryItemID(_, slot) return game.worn[slot] end
C_Container = {
  GetContainerNumSlots = function(bag) return bag == 0 and #game.bags or 0 end,
  GetContainerItemID = function(_, slot) return game.bags[slot] end,
}
C_Item = {
  GetItemNameByID = function(id) return game.names[id] end, GetItemIconByID = function(id) return id end,
  IsItemDataCachedByID = function(id) return not game.loading[id] end,
  GetItemInfoInstant = function(id) return id, "Armor", "Miscellaneous", "INVTYPE_TRINKET" end,
  RequestLoadItemDataByID = function(id) game.requested[id] = true end,
}
UIParent, Minimap, GameTooltip = Widget(), Widget(), Widget()
Minimap:SetSize(140, 140)
STANDARD_TEXT_FONT = "Fonts/FRIZQT__.TTF"
function GetCursorInfo() if game.cursor then return "item", game.cursor end end
function ClearCursor() game.cursor = nil end
function GetCursorPosition() return 0, 0 end
-- game.target: { kind name, kind id, rank, attackable, tooltip lines, name } or nil.
function UnitExists() return game.target ~= nil end
function UnitCanAttack() return game.target ~= nil and game.target[4] ~= false end
function UnitCreatureType() return game.target[1], game.target[2] end
function UnitClassification() return game.target[3] end
function UnitName() return game.target and game.target[6] end
function UnitLevel() return game.level end
C_TooltipInfo = {
  GetUnit = function()
    local lines = game.target and game.target[5]
    if not lines then return nil end
    if issecretvalue(lines) then return { lines = lines } end
    local data = { lines = {} }
    for i, text in ipairs(lines) do data.lines[i] = { leftText = text } end
    return data
  end,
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
TooltipDataProcessor = { AddTooltipPostCall = function(kind, fn) tooltipCalls[#tooltipCalls + 1] = fn end }

-- Forever Trinket Menu, as far as this addon touches it.
local REED, WIND, HEART, UTHER, HEROISM, BAND, PLAIN = 12930, 11819, 249469, 11302, 19287, 285089, 55555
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
assert(loadstring(OPTIONS, "@Options.lua"))("BiomeTrinkets", ns)
assert(loadstring(SETUPS, "@Setups.lua"))("BiomeTrinkets", ns)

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
  game.zone, game.subzone, game.instance, game.instanceMap = zone, subzone or "", instance, map
  Fire("ZONE_CHANGED_NEW_AREA")
end

-- The data holds together.
for itemID, biomes in pairs(ns.BIOME_ITEMS) do
  for _, biome in ipairs(biomes) do Check("item " .. itemID .. " names a real biome", ns.BIOME_NAMES[biome] ~= nil, true) end
end
for biome in pairs(ns.BIOME_PLACES) do Check(biome .. " has a name", ns.BIOME_NAMES[biome] ~= nil, true) end
for biome in pairs(ns.BIOME_NAMES) do
  Check(biome .. " has a place list", type(ns.BIOME_PLACES[biome]), "table")
  Check(biome .. " has tooltip words", type(ns.BIOME_WORDS[biome]), "table")
end
for alias, place in pairs(ns.PLACE_ALIASES) do
  local known = false
  for _, list in pairs(ns.BIOME_PLACES) do
    for _, name in ipairs(list) do if name == place then known = true end end
  end
  Check("alias " .. alias .. " points at a listed place", known, true)
end

-- Every boss given a kind is a boss the game's table has, and every kind is one the addon knows.
local tableBosses = {}
for _, instance in pairs(ns.INSTANCES) do
  for _, entry in ipairs(instance.bosses) do tableBosses[entry[1]] = true end
end
for name, list in pairs(ns.BOSS_KINDS) do
  Check("boss " .. name .. " is in the game's table", tableBosses[name], true)
  for _, kind in ipairs(list) do Check(name .. "'s kind " .. kind .. " is known", ns.KIND_NAMES[kind] ~= nil, true) end
end

-- Login.
Fire("ADDON_LOADED", "SomethingElse")
Check("other addon's load is ignored", BiomeTrinketsDB, nil)
if not WITH_MENU then BiomeTrinketsDB = { style = "nope", color = 7, size = 9, places = "bad", tooltip = true } end
Fire("ADDON_LOADED", "BiomeTrinkets")
Check("settings created", BiomeTrinketsDB.tooltip, true)
Check("a damaged style falls back", BiomeTrinketsDB.style, "border")
Check("a damaged colour falls back", BiomeTrinketsDB.color, "green")
Check("a size out of range is brought in (9 becomes 4; a fresh install starts at 2)", BiomeTrinketsDB.size, WITH_MENU and 2 or 4)
Check("damaged mappings start empty", type(BiomeTrinketsDB.places), "table")
Fire("PLAYER_LOGIN")
Fire("PLAYER_ENTERING_WORLD")

local function Tooltip(itemID)
  local tip = { lines = {} }
  function tip:AddLine(text, r, g, b) self.lines[#self.lines + 1] = { text = text, r = r, g = g } end
  for _, fn in ipairs(tooltipCalls) do fn(tip, { id = itemID }) end
  return tip.lines
end

if not WITH_MENU then
  -- Without Forever Trinket Menu: nothing to mark, nothing raises, tooltips and /biome still work.
  Go("Wetlands")
  Check("tooltip line without the menu", Tooltip(REED)[1].text, "Biome bonus active here (Marsh and Swamp)")
  SlashCmdList.BIOMETRINKETS("")
  Check("status says the menu is missing", printed[#printed]:find("Forever Trinket Menu is not loaded", 1, true) ~= nil, true)
  SlashCmdList.BIOMETRINKETS("config")
  Check("the settings window opens without the menu", BiomeTrinketsOptions.shown, true)
  BiomeTrinketsOptions.biomes.snowy.scripts.OnClick(BiomeTrinketsOptions.biomes.snowy)
  Check("and takes a mapping", BiomeTrinketsDB.places.wetlands.biomes.snowy, true)
  return checks
end

-- Wetlands is Marsh and Swamp (and Forest and Grassland), not Mountainous.
menu.list = { REED, WIND, PLAIN }
menu:ShowItemMenu()
local list = menu.itemMenu.buttons
Check("Wetlands: Briarwood Reed marked", Marked(list[1]), true)
Check("Wetlands: Second Wind not marked", Marked(list[2]), false)
Check("Wetlands: a plain trinket not marked", Marked(list[3]), false)
Check("a plain trinket gets no mark frame at all", rawget(list[3], "BiomeTrinketsMark"), nil)

-- Riding into Dun Morogh: the open lists follow without being redrawn by the menu.
menu.pinnedItems = { REED, WIND, HEART }
menu:RefreshPinned()
Go("Dun Morogh")
local pinned = menu.pinned.buttons
Check("Dun Morogh: Reed unmarked in the open list", Marked(list[1]), false)
Check("Dun Morogh: Second Wind marked (Mountainous)", Marked(list[2]), true)
Check("Dun Morogh: pinned Reed not marked", Marked(pinned[1]), false)
Check("Dun Morogh: pinned Frozen Heart marked (Snowy)", Marked(pinned[3]), true)

-- A city inside that zone is its own place: Ironforge is not Snowy.
Go("Ironforge")
Check("Ironforge: Frozen Heart not marked", Marked(pinned[3]), false)
Check("Ironforge: Second Wind not marked", Marked(pinned[2]), false)

-- A listed subzone adds its biomes to its zone's.
menu.list = { HEROISM, WIND, REED }
Go("Stranglethorn Vale", "Booty Bay")
menu:ShowItemMenu()
Check("Booty Bay: Darkmoon Card: Heroism marked (Stronghold or City)", Marked(list[1]), true)
Check("Booty Bay: Second Wind marked (the zone is Mountainous)", Marked(list[2]), true)
Go("Stranglethorn Vale", "Nesingwary's Expedition")
Check("elsewhere in Stranglethorn: Heroism not marked", Marked(list[1]), false)

-- A dungeon, under the name the map uses and under the one the instance has.
menu.list = { UTHER, REED, WIND }
Go("The Temple of Atal'Hakkar", "", "Sunken Temple")
menu:ShowItemMenu()
Check("Sunken Temple: Uther's Strength marked (Haunted)", Marked(list[1]), true)
Check("Sunken Temple: Reed marked (Marsh and Swamp)", Marked(list[2]), true)
Check("Sunken Temple: Second Wind not marked", Marked(list[3]), false)
Go("Sunken Temple", "", "Sunken Temple")
Check("known only by its other name: Reed still marked", Marked(list[2]), true)
Go("Hall of Blackhand", "", "Scholomance")
Check("a room name nobody lists: the instance's name counts (Scholomance is Haunted)", Marked(list[1]), true)
Check("Scholomance: Reed not marked", Marked(list[2]), false)
Go("Deadmines", "", "Deadmines")
Check("Deadmines without 'The': Reed not marked", Marked(list[2]), false)
menu.list = { 18469 }
menu:ShowItemMenu()
Check("Deadmines without 'The': Priest's Royal Seal marked (Cavernous)", Marked(list[1]), true)
Check("a shorter list hides the spare buttons' marks", Marked(list[2]), false)

-- An item of named places only.
menu.list = { BAND, REED }
Go("Dustwallow Marsh")
menu:ShowItemMenu()
Check("Dustwallow: Swamp Roamer's Band marked", Marked(list[1]), true)
Go("Wetlands")
Check("Wetlands: the Band is not marked, though it is a swamp", Marked(list[1]), false)
Check("Wetlands: Reed marked", Marked(list[2]), true)

-- An item the data does not list: read from its own tooltip.
game.tooltips[SCANNED] = { "Trinket", "Equip: Increases frost damage by 20. This effect is doubled in Snowy areas." }
game.tooltips[AREA_WORD] = { "Trinket", "Use: Burns every enemy in the area of the desert wind." }
menu.list = { SCANNED, AREA_WORD, 999003 }
Go("Winterspring")
menu:ShowItemMenu()
Check("tooltip names Snowy areas: marked in Winterspring", Marked(list[1]), true)
Check("an item with no tooltip yet: not marked", Marked(list[3]), false)
Go("Tanaris")
Check("tooltip item unmarked outside its biome", Marked(list[1]), false)
Check("'the area of the desert wind' is not 'Desert areas': not marked in a desert", Marked(list[2]), false)
game.tooltips[999003] = { "Trinket", "Equip: Mount speed increased by 7% in Desert areas." }
menu:ShowItemMenu()
Check("a tooltip that arrives later is read then", Marked(list[3]), true)

-- The bar shows what you wear; its buttons are protected.
game.worn[13], game.worn[14] = REED, PLAIN
Go("Wetlands")
Check("worn Reed marked on the bar", Marked(menu.slotButtons[13]), true)
Check("worn plain trinket not marked", Marked(menu.slotButtons[14]), false)
Check("a bar button has its mark made ahead of need", rawget(menu.slotButtons[14], "BiomeTrinketsMark") ~= nil, true)
game.worn[14] = WIND
game.combat = true
Go("Arathi Highlands")
Check("in combat a mark made earlier comes on", Marked(menu.slotButtons[14]), true)
Check("in combat a mark made earlier goes off", Marked(menu.slotButtons[13]), false)
-- A bar button first met in combat (a /reload during a fight) waits for its end.
menu.slotButtons[11] = Widget(true)
game.worn[11] = WIND
Fire("PLAYER_EQUIPMENT_CHANGED")
Check("in combat no frame is made on a protected button", rawget(menu.slotButtons[11], "BiomeTrinketsMark"), nil)
game.combat = false
Fire("PLAYER_REGEN_ENABLED")
Check("after combat the waiting mark is drawn", Marked(menu.slotButtons[11]), true)
game.worn[14] = PLAIN
Fire("PLAYER_EQUIPMENT_CHANGED")
Check("taking the trinket off clears the mark", Marked(menu.slotButtons[14]), false)
menu.slotButtons[11], game.worn[11] = nil, nil

-- What the client hides is treated as missing, not looked at.
game.zone, game.subzone = SECRET, SECRET
game.worn[13] = SECRET_ID
menu.list = { SECRET_ID, REED }
Fire("ZONE_CHANGED")
menu:ShowItemMenu()
Check("hidden zone: nothing marked", Marked(list[2]), false)
game.worn[13] = REED

-- Tooltip line.
Go("Wetlands")
local lines = Tooltip(REED)
Check("tooltip: active line", lines[1].text, "Biome bonus active here (Marsh and Swamp)")
Check("tooltip: active line is green", lines[1].g, 1)
Check("tooltip: elsewhere line", Tooltip(WIND)[1].text, "Biome bonus not active here (Mountainous)")
Check("tooltip: two biomes named", Tooltip(UTHER)[1].text, "Biome bonus not active here (Haunted, Wasteland)")
Check("tooltip: a place item names its places", Tooltip(BAND)[1].text,
  "Biome bonus not active here (Dustwallow Marsh, Swamp of Sorrows)")
Check("tooltip: nothing on a plain item", #Tooltip(PLAIN), 0)
Check("tooltip: a hidden item ID adds nothing", #Tooltip(SECRET_ID), 0)
SlashCmdList.BIOMETRINKETS("tooltip")
Check("tooltip line off", #Tooltip(REED), 0)
Check("setting saved", BiomeTrinketsDB.tooltip, false)
SlashCmdList.BIOMETRINKETS("tooltip")
Check("tooltip line back on", #Tooltip(REED), 1)

-- /biome
game.bags = { WIND, PLAIN, REED }
game.names[REED], game.names[WIND] = "Briarwood Reed", "Second Wind"
printed = {}
SlashCmdList.BIOMETRINKETS("")
Check("status: place", printed[1]:find("you are in Wetlands", 1, true) ~= nil, true)
Check("status: biomes", printed[2], "  biomes: Forest and Grassland, Marsh and Swamp")
Check("status: worn Reed active, listed once", printed[3], "  |cff40ff66active|r Briarwood Reed (Marsh and Swamp)")
Check("status: carried Second Wind not here", printed[4], "  |cff999999not here|r Second Wind (Mountainous)")
Check("status: nothing else", #printed, 4)
printed = {}
SlashCmdList.BIOMETRINKETS("help")
Check("anything else prints help", #printed, 1)

-- Items that are stronger against one kind of creature.
local CANNON, CHAMPION, SUMMONER, BEASTBAND = 13382, 999010, 999011, 999012
game.tooltips[CHAMPION] = { "Trinket", "Equip: +150 Attack Power when fighting Undead and Demons." }
game.tooltips[SUMMONER] = { "Trinket", "Use: Summons a Fire Elemental to fight for you for 1 min." }
game.tooltips[BEASTBAND] = { "Finger", "Equip: Increases attack power by 18 against Beasts.",
  "Equip: Increases movement speed in Forest and Grassland areas." }
game.names[CANNON] = "Cannonball Runner"
local function Target(target)
  game.target = target
  Fire("PLAYER_TARGET_CHANGED")
end
menu.list = { CANNON, CHAMPION, SUMMONER, BEASTBAND, REED }
Go("Tanaris")
menu:ShowItemMenu()
Check("no target, open world: Cannonball Runner not marked", Marked(list[1]), false)
Target({ "Undead", 6, "normal" })
Check("Undead targeted: Cannonball Runner marked without a redraw", Marked(list[1]), true)
Check("Undead targeted: 'fighting Undead and Demons' marked", Marked(list[2]), true)
Check("Undead targeted: the Beast ring not marked", Marked(list[4]), false)
Check("tooltip: active on your target", Tooltip(CANNON)[1].text, "Bonus against Undead: active on your target")
Target({ "Demon", 3, "normal" })
Check("Demon targeted: Cannonball Runner not marked", Marked(list[1]), false)
Check("Demon targeted: 'Undead and Demons' marked", Marked(list[2]), true)
Check("tooltip: not active", Tooltip(CANNON)[1].text, "Bonus against Undead: not active now")
Target({ "Elemental", 4, "normal" })
Check("Elemental targeted: an item that summons an Elemental is not one against them", Marked(list[3]), false)
Target({ "Wildtier", 1, "normal" })
Check("another language: the kind's number counts (Beast)", Marked(list[4]), true)
Check("tooltip: two lines for an item with both", #Tooltip(BEASTBAND), 2)
Check("tooltip: its biome line", Tooltip(BEASTBAND)[1].text, "Biome bonus not active here (Forest and Grassland)")
Check("tooltip: its creature line", Tooltip(BEASTBAND)[2].text, "Bonus against Beasts: active on your target")
-- An item listed for its biome whose tooltip also names a kind: both count.
game.tooltips[287043] = { "Finger", "Equip: +18 Attack Power when fighting Beasts." }
menu.list[6] = 287043
menu:ShowItemMenu()
Check("a listed biome item is still read for a kind (Predaceous Band, Beasts)", Marked(list[6]), true)
Check("and keeps its listed biome", Tooltip(287043)[1].text, "Biome bonus not active here (Forest and Grassland)")
menu.list[6] = nil
menu:ShowItemMenu()
Target({ "Undead", 6, "normal", false })
Check("a friendly target does not count", Marked(list[1]), false)
Target(nil)

-- Trolls: a kind the game has no type for. To the client they are Humanoids.
local ESSENCE = 10455
game.tooltips[ESSENCE] = { "Trinket", "Use: Creates a cloud of poison in a 6 yard radius around the caster. Enemies"
  .. " inside the cloud suffer 144 Nature damage every 2 sec. Deals 2 times as much damage to Trolls. Lasts for 20 sec." }
menu.list[6] = ESSENCE
Go("The Hinterlands")
menu:ShowItemMenu()
Target({ "Humanoid", 7, "normal", true, nil, "Witherbark Troll" })
Check("a Humanoid named a Troll: Chained Essence marked", Marked(list[6]), true)
Check("tooltip: by the target", Tooltip(ESSENCE)[1].text, "Bonus against Trolls: active on your target")
Target({ "Humanoid", 7, "normal", true, nil, "Defias Thug" })
Check("any other Humanoid: not marked", Marked(list[6]), false)
Target({ "Beast", 1, "normal", true, nil, "Trollbane's Hound" })
Check("a Beast is no Troll whatever its name", Marked(list[6]), false)
Target(nil)
Go("Zul'Gurub", "", "Zul'Gurub")
Check("Zul'Gurub, no target: marked", Marked(list[6]), true)
Check("tooltip: by the place", Tooltip(ESSENCE)[1].text, "Bonus against Trolls: active (most of this place)")
Target({ SECRET, SECRET_ID, "elite", true, { SECRET, "Level 60 Humanoid (Elite)" }, SECRET })
Check("Zul'Gurub, a Humanoid with a hidden name: the place says Troll", Marked(list[6]), true)
printed = {}
SlashCmdList.BIOMETRINKETS("")
Check("status: who said what", printed[3], "  enemies: Humanoids (your target), Trolls (most of this place)")
Target({ SECRET, SECRET_ID, "elite", true, { SECRET, "Level 60 Beast (Elite)" }, SECRET })
Check("Zul'Gurub, a Beast: not marked", Marked(list[6]), false)
Target(nil)
menu.list[6] = nil
menu:ShowItemMenu()

-- Inside a dungeon the client hides the target's kind (seen in Scholomance): the dungeon decides.
Go("Scholomance", "", "Scholomance")
Check("Scholomance, no target: Cannonball Runner marked", Marked(list[1]), true)
Check("tooltip: by the place", Tooltip(CANNON)[1].text, "Bonus against Undead: active (most of this place)")
Target({ SECRET, SECRET_ID, "elite" })
Check("Scholomance, hidden target: still marked", Marked(list[1]), true)
Check("Scholomance, hidden target: the Beast ring not marked", Marked(list[4]), false)
Target({ SECRET, SECRET_ID, "elite", true, { "Risen Guard", "Level 58 Undead (Elite)" } })
Check("hidden kind, readable tooltip: by the target", Tooltip(CANNON)[1].text, "Bonus against Undead: active on your target")
Target({ SECRET, SECRET_ID, "elite", true, { "Undead Summoner", "Level 58 Humanoid (Elite)" } })
Check("tooltip says Humanoid: not marked though the place is Undead and the name says so", Marked(list[1]), false)
Target({ SECRET, SECRET_ID, "elite", true, SECRET })
Check("tooltip hidden too: back to the place", Marked(list[1]), true)
printed = {}
SlashCmdList.BIOMETRINKETS("")
Check("status: enemies by the place", printed[3], "  enemies: Undead (most of this place)")
game.bags = { CANNON }
printed = {}
SlashCmdList.BIOMETRINKETS("")
Check("status: Cannonball Runner active", printed[5], "  |cff40ff66active|r Cannonball Runner (against Undead)")

-- A dungeon with no known kind and a hidden target: nothing is claimed.
Go("Uldaman", "", "Uldaman")
Check("unknown dungeon, hidden target: not marked", Marked(list[1]), false)
Check("tooltip says why", Tooltip(CANNON)[1].text, "Bonus against Undead: the game hides what your target is here")
Target(nil)
game.bags = { WIND, PLAIN, REED }
Go("Wetlands")

-- /biome target: says what the client tells, and says "hidden" without looking at what it hides.
printed = {}
SlashCmdList.BIOMETRINKETS("target")
Check("no target", printed[1]:find("no target", 1, true) ~= nil, true)
game.target = { "Undead", 6, "elite", true, { "Risen Guard", "Level 58 Undead (Elite)" } }
printed = {}
SlashCmdList.BIOMETRINKETS("target")
Check("target readable", printed[1]:find("target kind: Undead (id 6), rank: elite, out of combat", 1, true) ~= nil, true)
Check("its tooltip's kind", printed[2], "  kind from its tooltip: Undead")
Check("its tooltip's lines", printed[4], "  tooltip line 2: Level 58 Undead (Elite)")
game.target = { SECRET, SECRET_ID, "elite", true, SECRET }
game.combat = true
printed = {}
SlashCmdList.BIOMETRINKETS("target")
Check("target hidden", printed[1]:find("target kind: |cffff6060hidden|r (id |cffff6060hidden|r), rank: elite, in combat", 1, true) ~= nil, true)
Check("tooltip not readable", printed[2], "  kind from its tooltip: |cffff6060not readable|r")
Check("tooltip lines hidden", printed[3], "  tooltip lines: |cffff6060hidden|r")
game.combat = false
game.target = nil

-- What the game's own tables added (2026-12-05) -------------------------------
-- Volcanic has places after all.
local MOLTEN = 249470
menu.list = { MOLTEN, REED, HEART, 999020, 999021, 999022, 999023, 999024 }
Go("Molten Core", "", "Molten Core")
menu:ShowItemMenu()
Check("Molten Core is Volcanic: Molten Heart of the Mountain marked", Marked(list[1]), true)
Go("Searing Gorge")
Check("Searing Gorge is Volcanic", Marked(list[1]), true)
Go("Wetlands")
Check("Wetlands is not", Marked(list[1]), false)

-- An area the English lists have no name for, named by this client from its ID.
Go("Hyjal Summit", "Frozen Vault", "Hyjal Summit")
Check("a raid wing known only by ID: Snowy", Marked(list[3]), true)
Check("and not Marsh and Swamp", Marked(list[2]), false)
Go("Hyjal Summit", "Some Other Wing", "Hyjal Summit")
Check("its other wings are not", Marked(list[3]), false)
-- A client in another language: the zone's name comes from the same ID.
Go("Sumpfland")
Check("Wetlands under its German name: Reed marked", Marked(list[2]), true)
menu.list[2] = BAND
Go("D\195\188stermarschen")
menu:ShowItemMenu()
Check("a place item under the zone's German name (Dustwallow Marsh)", Marked(list[2]), true)
menu.list[2] = REED
Go("\208\151\208\184\208\188\208\189\208\184\208\181 \208\154\208\187\209\142\209\135\208\184")
menu:ShowItemMenu()
Check("a zone whose name has no English letter at all (Winterspring in Russian)", Marked(list[3]), true)

-- Ways a tooltip names a biome without "areas", and a kind without "to <kind>".
game.tooltips[999020] = { "Trinket", "Equip: Increases maximum health by 50. This effect is doubled in Strongholds and Cities." }
game.tooltips[999021] = { "Shield", "Equip: Deals 12 Nature damage every time you block. Damage is doubled in swamps." }
game.tooltips[999022] = { "Two-Hand", "Use: Ignite the target, dealing 40 damage. Deals 3 times as much damage to Fire Elementals and Earth Elementals." }
game.tooltips[999023] = { "Trinket", "Use: Deals 50 Fire damage to all enemies in front of you. Summons an Elemental to guard you." }
game.tooltips[999024] = { "Trinket", "Use: Flick the lighter, dealing 30 Fire damage. Deals 2 times as much damage to Plants." }
Go("Stormwind City")
menu:ShowItemMenu()
Check("'Strongholds and Cities': marked in Stormwind", Marked(list[4]), true)
Check("'in swamps': not in Stormwind", Marked(list[5]), false)
Go("Wetlands")
Check("'in swamps': marked in Wetlands", Marked(list[5]), true)
Check("'Strongholds and Cities': not in Wetlands", Marked(list[4]), false)
Go("Tanaris")
Target({ "Elemental", 4, "normal", true, nil, "Dust Devil" })
Check("'damage to Fire Elementals and Earth Elementals': marked on an Elemental", Marked(list[6]), true)
Check("damage in one sentence and an Elemental in the next: not marked", Marked(list[7]), false)
Check("a Plant is no creature type: an Elemental is not one by itself", Marked(list[8]), false)
Target({ "Elemental", 4, "normal", true, nil, "Thorny Plant" })
Check("an enemy of any type named a Plant is one", Marked(list[8]), true)
Target({ "Not specified", 10, "normal", true, nil, "Corrupted Plant" })
Check("even of a type no item cares about", Marked(list[8]), true)
Target(nil)

-- Armour sets: the bonus is the pieces' once enough of them are worn.
local ROT = { 286978, 286980, 271207, 271214 }   -- Rotmender's Raiment: 4 pieces for Haunted and Wasteland
menu.list = { ROT[1], 285331, 10329 }
Go("Stratholme", "", "Stratholme")
game.worn[1], game.worn[3], game.worn[5] = ROT[1], ROT[2], ROT[3]
Fire("PLAYER_EQUIPMENT_CHANGED")
menu:ShowItemMenu()
Check("three pieces of a four-piece bonus: not marked", Marked(list[1]), false)
Check("its tooltip says what is missing", Tooltip(ROT[1])[1].text, "Rotmender's Raiment: its bonus needs 4 pieces worn")
game.worn[7] = ROT[4]
Fire("PLAYER_EQUIPMENT_CHANGED")
Check("four pieces in Stratholme: marked", Marked(list[1]), true)
Check("and the tooltip says why", Tooltip(ROT[1])[1].text, "Biome bonus active here (Haunted, Wasteland)")
Go("Wetlands")
Check("four pieces in Wetlands: not marked", Marked(list[1]), false)
-- A set of named places (Blessing of Kalimdor: 2 pieces, The Barrens and Stonetalon Mountains).
game.worn[8], game.worn[9] = 285331, 285330
Go("The Barrens")
Check("a set of named places, enough worn, in one of them", Marked(list[2]), true)
Check("its tooltip names them", Tooltip(285331)[1].text, "Biome bonus active here (The Barrens, Stonetalon Mountains)")
game.worn[9] = nil
Fire("PLAYER_EQUIPMENT_CHANGED")
Check("one piece is not enough", Marked(list[2]), false)
-- A set against a kind (Chain of the Scarlet Crusade: 3 pieces against Undead).
game.worn[8], game.worn[9], game.worn[10] = 10329, 10332, 10328
Fire("PLAYER_EQUIPMENT_CHANGED")
Target({ "Undead", 6, "normal" })
Check("a set against Undead, enough worn, Undead targeted", Marked(list[3]), true)
Target({ "Beast", 1, "normal" })
Check("not against a Beast", Marked(list[3]), false)
Target(nil)
for slot = 1, 10 do game.worn[slot] = nil end
Fire("PLAYER_EQUIPMENT_CHANGED")

-- An item whose text the client has not loaded yet is read again when it arrives (2026-12-06).
local LATE, HIDDEN, EMBLEM = 999030, 999031, 22268
game.loading[LATE] = true
game.tooltips[LATE] = { "Trinket" } -- only its first line so far
menu.list = { LATE, EMBLEM }
Go("Tanaris")
Target({ "Dragonkin", 2, "normal" })
menu:ShowItemMenu()
Check("text not loaded yet: not marked", Marked(list[1]), false)
Check("and the client was asked for it", game.requested[LATE], true)
Check("an item listed from the game tables needs no tooltip at all (Draconic Infused Emblem)", Marked(list[2]), true)
game.tooltips[LATE] = { "Trinket", "Equip: Spell damage is doubled against Dragonkin." }
game.loading[LATE] = nil
Fire("ITEM_DATA_LOAD_RESULT", 424242, true) -- an item nothing here ever asked about
Check("another item's text arriving changes nothing", Marked(list[1]), false)
Fire("ITEM_DATA_LOAD_RESULT", LATE, true)
Check("its own text arriving: marked, without a redraw", Marked(list[1]), true)
-- The same when the text is there but hidden (combat).
game.tooltips[HIDDEN] = { "Trinket", SECRET }
menu.list[1] = HIDDEN
menu:ShowItemMenu()
Check("text hidden: not marked", Marked(list[1]), false)
game.tooltips[HIDDEN] = { "Trinket", "Equip: +30 Attack Power when fighting Dragonkin." }
menu:ShowItemMenu()
Check("readable later: recognised, the earlier 'no' was not kept", Marked(list[1]), true)
Target(nil)

-- Bosses: inside a dungeon the game hides what an enemy is, so each boss has kinds of its own (2026-12-06).
menu.list = { CANNON, EMBLEM, ESSENCE } -- against Undead, Dragonkin, Trolls
local function EnterTemple() Go("Sunken Temple", "", "Sunken Temple", 109) end
EnterTemple()
menu:ShowItemMenu()
-- No boss in effect: before the pull the game names nothing, so every boss still alive counts.
Check("no boss picked: an item for bosses ahead is marked (Dragonkin)", Marked(list[2]), true)
Check("and one for other bosses ahead (Trolls)", Marked(list[3]), true)
Check("but not one that no boss here is (Undead)", Marked(list[1]), false)
Check("the tooltip names the bosses it is for", Tooltip(ESSENCE)[1].text,
  "Bonus against Trolls: for bosses here (Jammal'an the Prophet, Atal'ai Defenders, Jammal'an and Ogom)")
Check("more than four are counted, not listed", Tooltip(EMBLEM)[1].text,
  "Bonus against Dragonkin: for bosses here (Dreamscythe, Weaver, Shade of Eranikus, Dreamscythe and Weaver and 3 more)")
printed = {}
SlashCmdList.BIOMETRINKETS("")
Check("status says where the enemies come from", printed[3], "  enemies: Dragonkin, Humanoids, Trolls (bosses still alive here)")
-- A fight names its boss, and then only that boss counts.
Fire("ENCOUNTER_START", 3585, "Hazzas", 1, 5)
Check("the fight with Hazzas starts: the Dragonkin item is marked", Marked(list[2]), true)
Check("its tooltip names the boss", Tooltip(EMBLEM)[1].text, "Bonus against Dragonkin: active (boss: Hazzas)")
Check("the Troll item is not: one boss is in effect now", Marked(list[3]), false)
Fire("ENCOUNTER_END", 3585, "Hazzas", 1, 5, 0)
Check("a wipe: the boss stays in effect, for the next try", Marked(list[3]), false)
Fire("ENCOUNTER_END", 3585, "Hazzas", 1, 5, 1)
Check("the boss dies: the others ahead count again", Marked(list[3]), true)
Check("and the dead one is off the list", Tooltip(EMBLEM)[1].text,
  "Bonus against Dragonkin: for bosses here (Dreamscythe, Weaver, Shade of Eranikus, Dreamscythe and Weaver and 2 more)")
Fire("ENCOUNTER_START", 490, "Morphaz", 1, 5)
Check("a boss under another game mode's encounter number", Tooltip(EMBLEM)[1].text, "Bonus against Dragonkin: active (boss: Morphaz)")
Fire("ENCOUNTER_START", 999999, "Somebody New", 1, 5)
Check("an encounter no list knows: the bosses ahead count", Marked(list[3]), true)
-- Kills thin the list out: with every Troll boss dead the Troll item has no use left here.
Fire("ENCOUNTER_END", 3589, "Jammal'an the Prophet", 1, 5, 1)
Check("one Troll boss dead: two to go", Tooltip(ESSENCE)[1].text, "Bonus against Trolls: for bosses here (Atal'ai Defenders, Jammal'an and Ogom)")
Fire("BOSS_KILL", 2954, "Atal'ai Defenders")
Fire("BOSS_KILL", 2957, "Jammal'an and Ogom")
Check("every Troll boss dead (two reported as kills only): the Troll item is not marked", Marked(list[3]), false)
-- The run is kept: across a reload (it is saved), and when you walk out and back in.
Check("the kills are saved with the settings", BiomeTrinketsDB.run.killed.jammalantheprophet, true)
Go("Wetlands")
EnterTemple()
Check("back inside soon after: the same run, the dead stay dead", Marked(list[3]), false)
Go("Wetlands")
game.now = game.now + 4 * 3600
EnterTemple()
Check("hours later: a new run, everyone is alive again", Marked(list[3]), true)
-- Where a target's name can be read, targeting the boss is enough.
Target({ SECRET, SECRET_ID, "elite", true, SECRET, "Jammal'an the Prophet" })
Check("a boss targeted by name: its kinds (a Troll)", Marked(list[3]), true)
Check("and nobody else's", Marked(list[2]), false)
printed = {}
SlashCmdList.BIOMETRINKETS("")
Check("status: the enemies come from the boss", printed[3], "  enemies: Humanoids, Trolls (boss: Jammal'an the Prophet)")
Check("status: the boss and why", printed[4], "  boss: Jammal'an the Prophet (your target)")
Target({ SECRET, SECRET_ID, "elite", true, SECRET, SECRET })
Check("its name hidden too: the bosses ahead count", Marked(list[2]) and Marked(list[3]), true)
Target(nil)
Fire("ENCOUNTER_START", 3585, "Hazzas", 1, 5)
Go("Wetlands")
Check("leaving the dungeon: nothing of it carries over", Marked(list[2]) or Marked(list[3]), false)
game.now = game.now + 4 * 3600

-- A kind told by the enemy's name, even where the game hides its type (The Shaper's Terrace, 2026-12-06).
local EYEBALL = 280032 -- Bolt's Charged Eyeball: 3 times as much damage to Dinosaurs
menu.list = { EYEBALL, CANNON }
Go("Uldaman", "", "Uldaman", 70)
menu:ShowItemMenu()
Target({ SECRET, SECRET_ID, "normal", true, SECRET, "Ravasaur Juvenile" })
Check("type hidden, name readable: a Ravasaur is a Dinosaur", Marked(list[1]), true)
Check("the tooltip credits the target", Tooltip(EYEBALL)[1].text, "Bonus against Dinosaurs: active on your target")
Target({ SECRET, SECRET_ID, "normal", true, SECRET, "Stonevault Brawler" })
Check("a name that says nothing: not marked", Marked(list[1]), false)
Target({ SECRET, SECRET_ID, "normal", true, SECRET, SECRET })
Check("name hidden as well: not marked", Marked(list[1]), false)
Target({ "Beast", 1, "normal", true, nil, "Venomhide Ravasaur" })
Check("type readable too: still a Dinosaur", Marked(list[1]), true)
Target({ "Humanoid", 7, "normal", true, nil, "Witherbark Troll" })
Check("a Troll is no Dinosaur", Marked(list[1]), false)
Target({ SECRET, SECRET_ID, "normal", true, SECRET, "Skeletal Troll" })
Check("type hidden: a kind's own word in the name counts too", Tooltip(ESSENCE)[1].text, "Bonus against Trolls: active on your target")
Target(nil)
-- The dungeon made of them.
Go("The Shaper's Terrace", "", "The Shaper's Terrace", 3001)
Check("The Shaper's Terrace, nothing targeted: the Dinosaur item is marked", Marked(list[1]), true)
Check("and nothing for Undead", Marked(list[2]), false)
Target({ SECRET, SECRET_ID, "normal", true, SECRET, SECRET })
Check("an enemy there whose name and type are hidden: still marked, by the place", Marked(list[1]), true)
Target(nil)
Go("Wetlands")

-- The recorder: what the game reveals about an enemy targeted in a dungeon, noted in the saved settings.
local probe = BiomeTrinketsDB.probe
probe.targets, probe.events, probe.last = {}, {}, nil
Go("Wetlands")
Target({ "Beast", 1, "normal", true, nil, "Young Wetlands Crocolisk" })
Check("outside a dungeon nothing is noted", #probe.targets, 0)
Go("Blackrock Spire", "Tazz'Alaor", "Blackrock Spire", 229)
game.level = 59
Target({ SECRET, SECRET_ID, "elite", true, SECRET, SECRET })
Check("an enemy targeted in a dungeon is noted", #probe.targets, 1)
Check("what is hidden is noted as hidden, never kept", probe.targets[1].name == "hidden" and probe.targets[1].kind == "hidden", true)
Check("what can be read is kept (rank)", probe.targets[1].rank, "elite")
Check("what can be read is kept (level)", probe.targets[1].level, 59)
Check("with where it was", probe.targets[1].map == 229 and probe.targets[1].sub == "Tazz'Alaor", true)
Target(nil)
Target({ SECRET, SECRET_ID, "elite", true, SECRET, SECRET })
Check("the same enemy again adds nothing", #probe.targets, 1)
game.level = 57
Target({ SECRET, SECRET_ID, "elite", true, SECRET, SECRET })
Check("a different one does", #probe.targets, 2)
Fire("ENCOUNTER_START", 269, "War Master Voone", 1, 5)
Check("a fight starting is noted", probe.events[1].event == "ENCOUNTER_START" and probe.events[1].id == 269, true)
Check("and what was targeted at the pull", #probe.targets == 3 and probe.targets[3].why, "pull")
Fire("ENCOUNTER_END", 269, "War Master Voone", 1, 5, 1)
Check("and its end, with how it went", probe.events[2].success, 1)
Target(nil)
SlashCmdList.BIOMETRINKETS("record")
Check("/biome record turns it off", probe.off, true)
game.level = 60
Target({ SECRET, SECRET_ID, "elite", true, SECRET, SECRET })
Check("off: nothing more is noted", #probe.targets, 3)
SlashCmdList.BIOMETRINKETS("record")
Check("/biome record again turns it on", probe.off, nil)
for level = 1, 70 do
  game.level = level
  Target({ SECRET, SECRET_ID, "elite", true, SECRET, SECRET })
end
Check("it stops by itself at sixty", #probe.targets, 60)
SlashCmdList.BIOMETRINKETS("record clear")
Check("/biome record clear empties it", #BiomeTrinketsDB.probe.targets + #BiomeTrinketsDB.probe.events, 0)
SlashCmdList.BIOMETRINKETS("record")
Target(nil)
game.now = game.now + 4 * 3600
Go("Wetlands")

-- The settings window ---------------------------------------------------------
local function Click(widget, ...) widget.scripts.OnClick(widget, ...) end
local db = BiomeTrinketsDB
menu.list = { CANNON, REED, HEART, PLAIN }
Go("Wetlands")
menu:ShowItemMenu()
local reedMark = rawget(list[2], "BiomeTrinketsMark")
Check("default style: the border's edges show", reedMark.edges[1].shown, true)
Check("default style: no glow", reedMark.glow.shown, false)
Check("the border has a black backing, so it shows on an icon of its own colour", reedMark.edgeBacks[1].shown, true)
Check("the backing is one pixel wider on each side", reedMark.edgeBacks[1].height, reedMark.edges[1].height + 2)
SlashCmdList.BIOMETRINKETS("config")
local panel = BiomeTrinketsOptions
Check("/biome config opens the window", panel.shown, true)
Check("on its Settings page", panel.nav.settings.on and panel.pages.settings.shown and not panel.pages.mappings.shown, true)
do
  local tall = panel.height
  Click(panel.nav.mappings)
  Check("a page's chip brings that page", panel.nav.mappings.on and panel.pages.mappings.shown and not panel.pages.settings.shown, true)
  Check("and the window takes its height", panel.height > tall, true)
  Click(panel.nav.mappings)
  Check("a click on the chip of the page in view keeps the window open", panel.shown, true)
  SlashCmdList.BIOMETRINKETS("config")
  Check("/biome config with another page in view goes to Settings", panel.shown and panel.nav.settings.on, true)
  SlashCmdList.BIOMETRINKETS("config")
  Check("and on Settings closes the window", panel.shown, false)
  BiomeTrinkets_OnAddonCompartmentClick()
  Check("opened again another way, it is on the page it was on", panel.shown and panel.nav.settings.on, true)
end
Check("the chip of the style in use is lit", panel.styles.border.on, true)
Click(panel.styles.glow)
Check("style saved", db.style, "glow")
Check("marks already drawn change style: glow on", reedMark.glow.shown, true)
Check("marks already drawn change style: edges off", reedMark.edges[1].shown, false)
Check("the lit chip moves", panel.styles.glow.on and not panel.styles.border.on, true)
Click(panel.styles.corner)
Check("corner style", reedMark.dot.shown and not reedMark.glow.shown, true)
Check("corner style: the border and its backing are gone", reedMark.edges[1].shown or reedMark.edgeBacks[1].shown, false)
Click(panel.styles.brackets)
Check("brackets style saved", db.style, "brackets")
Check("brackets: all eight bars and their backings show", reedMark.brackets[8].shown and reedMark.bracketBacks[8].shown, true)
Check("brackets: nothing else", reedMark.edges[1].shown or reedMark.glow.shown or reedMark.dot.shown, false)
Check("brackets: a bar reaches a third of the side", reedMark.brackets[1].width, 12)
Click(panel.styles.glow)
local halo = reedMark.glow.width
Check("glow at size 2: one layer", reedMark.glows[1].shown and not reedMark.glows[2].shown, true)
Click(panel.sizes[4])
Check("size 4 saved", db.size, 4)
Check("a larger size adds a second layer", reedMark.glows[2].shown, true)
Check("and leaves the halo where it was, at the icon's edge", reedMark.glow.width, halo)
Click(panel.sizes[2])
-- Dashes: short lines that march round the icon.
local function Shown(list)
  local count = 0
  for _, texture in ipairs(list) do count = count + (texture.shown and 1 or 0) end
  return count
end
Click(panel.styles.dashes)
Check("dashes style saved", db.style, "dashes")
Check("dashes: every dash is drawn", Shown(reedMark.dashes) >= 8, true)
Check("dashes: each on its black backing", Shown(reedMark.dashBacks) >= 8, true)
Check("dashes: nothing else", reedMark.edges[1].shown or reedMark.glow.shown or reedMark.brackets[1].shown, false)
local before = reedMark.dashes[1].point[2]
reedMark.scripts.OnUpdate(reedMark, 0.5)
Check("dashes march: half a second on, the first has moved 13 pixels along the top", reedMark.dashes[1].point[2], before + 13)
reedMark.travel = 34 -- two pixels short of the corner
reedMark.scripts.OnUpdate(reedMark, 0)
Check("a dash at a corner: the part still on its side", reedMark.dashes[1].shown and reedMark.dashes[1].width, 2)
Check("and the rest of it round the corner, down the right side", reedMark.dashes[2].shown and reedMark.dashes[2].point[1], "TOPRIGHT")
Click(panel.styles.border)
Check("another style: the dashes are gone", Shown(reedMark.dashes) + Shown(reedMark.dashBacks), 0)
Check("and nothing marches on", reedMark.scripts.OnUpdate, nil)
-- The preview: three sample icons in the window that always carry the mark.
local sample = rawget(panel.previews[1], "BiomeTrinketsMark")
Check("the preview shows the mark", sample ~= nil and sample.shown, true)
Check("in the style picked", sample.edges[1].shown, true)
Click(panel.styles.brackets)
Check("and follows a change of style", sample.brackets[1].shown and not sample.edges[1].shown, true)
Click(panel.sizes[4])
Click(panel.styles.border)
-- Pulse: only a mark that shows pulses.
Check("pulse is off to begin with", reedMark.pulse.playing, false)
Click(panel.pulse)
Check("pulse saved", db.pulse, true)
Check("pulse chip lit", panel.pulse.on, true)
Check("a mark that shows pulses", reedMark.pulse.playing, true)
Go("Tanaris")
Check("a mark that goes away stops pulsing", reedMark.pulse.playing, false)
Go("Wetlands")
Check("and pulses again when it is back", reedMark.pulse.playing, true)
Click(panel.pulse)
Check("pulse off: stopped", reedMark.pulse.playing, false)
Check("pulse off: full strength again", reedMark.alpha, 1)
Click(panel.styles.corner)
Click(panel.sizes[3])
Check("size saved", db.size, 3)
Click(panel.colors.gold)
Check("colour saved", db.color, "gold")
Check("the chosen colour is ringed", panel.colors.gold.ring.shown and not panel.colors.green.ring.shown, true)
Click(panel.tooltip)
Check("tooltip line off from the window", #Tooltip(REED), 0)
Click(panel.tooltip)
Check("and on again", #Tooltip(REED), 1)

-- Your own mapping for a place: a dungeon the lists have no creature kind for.
Click(panel.nav.mappings)
Go("Uldaman", "", "Uldaman")
Check("Uldaman: Cannonball Runner not marked", Marked(list[1]), false)
Check("the window names the place", panel.name.text, "Uldaman")
Check("its built-in biomes are lit", panel.biomes.desert.on and panel.biomes.cavern.on and not panel.biomes.snowy.on, true)
Click(panel.kinds.undead)
Check("mapping saved under the place", db.places.uldaman.kinds.undead, true)
Check("its name is kept with it", db.places.uldaman.name, "Uldaman")
Check("Uldaman said to be Undead: Cannonball Runner marked", Marked(list[1]), true)
Check("the chip is lit and starred", panel.kinds.undead.on and panel.kinds.undead.text.text == "Undead *", true)
Check("the reset chip appears", panel.reset.shown, true)
Click(panel.kinds.undead)
Check("clicking it back leaves nothing saved", db.places.uldaman, nil)
Check("and the mark goes", Marked(list[1]), false)
Check("the reset chip goes", panel.reset.shown, false)

-- Taking a built-in biome away, and resetting.
Go("Wetlands")
Check("Wetlands: Reed marked", Marked(list[2]), true)
Click(panel.biomes.marsh)
Check("Marsh and Swamp taken off Wetlands: saved as off", db.places.wetlands.biomes.marsh, false)
Check("Reed no longer marked", Marked(list[2]), false)
Check("chip dark and starred", not panel.biomes.marsh.on and panel.biomes.marsh.text.text == "Marsh and Swamp *", true)
Click(panel.reset)
Check("reset: nothing saved", db.places.wetlands, nil)
Check("reset: Reed marked again", Marked(list[2]), true)

-- A place no list knows.
Go("Barrow Deeps", "", "Barrow Deeps")
Check("unknown raid: no biome lit", panel.biomes.snowy.on, false)
Click(panel.biomes.snowy)
Check("said to be Snowy: Frozen Heart marked", Marked(list[3]), true)
Go("Wetlands")
Check("the mapping is that place's only", Marked(list[3]), false)

-- A zone and its subzone are mapped apart: clicking the name moves to the next.
Go("Stranglethorn Vale", "Booty Bay")
Check("zone first", panel.name.text:find("Stranglethorn Vale", 1, true) ~= nil, true)
Click(panel.subjectRow)
Check("then the subzone", panel.name.text:find("Booty Bay", 1, true) ~= nil, true)
Click(panel.biomes.marsh)
Check("saved under the subzone", db.places.bootybay.biomes.marsh, true)
Check("active in the subzone", Marked(list[2]), true)
Go("Stranglethorn Vale", "Nesingwary's Expedition")
Check("not active in the rest of the zone", Marked(list[2]), false)

-- Your own mapping for an item: dropped on the window, or one of your trinkets.
Go("Wetlands")
Click(panel.tabs.items)
Check("no item picked: chips dark", panel.biomes.marsh.on, false)
Click(panel.biomes.marsh)
Check("no item picked: a click saves nothing", next(db.items), nil)
game.cursor = PLAIN
game.names[PLAIN] = "Plain Trinket"
Click(panel.slot)
Check("item taken from the cursor", game.cursor, nil)
Check("the window names it", panel.name.text, "Plain Trinket")
Click(panel.biomes.marsh)
Check("item mapping saved", db.items[PLAIN].biomes.marsh, true)
Check("a plain trinket said to be Marsh and Swamp: marked in Wetlands", Marked(list[4]), true)
Check("its tooltip says so", Tooltip(PLAIN)[1].text, "Biome bonus active here (Marsh and Swamp)")
game.worn[13] = REED
Click(panel.tabs.items)
Click(panel.pick13)
Check("a worn trinket picked by its icon", panel.name.text, "Briarwood Reed")
Check("its built-in biome is lit", panel.biomes.marsh.on, true)
Click(panel.kinds.beast)
Check("a kind added to a listed item", db.items[REED].kinds.beast, true)
Target({ "Beast", 1, "normal" })
Go("Tanaris")
Check("Reed marked for the Beast targeted, outside any swamp", Marked(list[2]), true)
Target(nil)
game.cursor = HEART
Click(panel.nav.settings)
panel.scripts.OnReceiveDrag(panel)
Check("an item dropped on another page stays on the cursor", game.cursor, HEART)
Click(panel.nav.mappings)
panel.scripts.OnReceiveDrag(panel)
Check("an item dropped anywhere on the Mappings page is picked", panel.name.text ~= "Briarwood Reed" and game.cursor == nil, true)

-- Enemy bonuses can be turned off as a whole.
Click(panel.tabs.places)
Go("Scholomance", "", "Scholomance")
Check("Scholomance: Cannonball Runner marked", Marked(list[1]), true)
Click(panel.creature)
Check("enemy bonuses off: not marked", Marked(list[1]), false)
Check("enemy bonuses off: no tooltip line", #Tooltip(CANNON), 0)
Click(panel.creature)
Check("enemy bonuses on again", Marked(list[1]), true)

-- /biome reset drops every mapping.
printed = {}
SlashCmdList.BIOMETRINKETS("")
Check("status counts your mappings", printed[#printed], "  4 of your own mappings in use")
SlashCmdList.BIOMETRINKETS("reset")
Check("reset: places", next(db.places), nil)
Check("reset: items", next(db.items), nil)
Check("the window follows", panel.note.text, "Built-in lists in use")

-- The Bosses tab: click the boss you are about to fight; fix its kind where it is wrong or not set.
menu.list = { CANNON, EMBLEM, ESSENCE }
game.now = game.now + 4 * 3600
Go("Sunken Temple", "", "Sunken Temple", 109)
menu:ShowItemMenu()
Click(panel.tabs.bosses)
local function BossChip(name)
  for _, chip in ipairs(panel.bossChips) do
    if chip.shown and chip.label:gsub(" %?$", "") == name then return chip end
  end
end
Check("the tab lists this dungeon's bosses", BossChip("Hazzas") ~= nil and BossChip("Jammal'an the Prophet") ~= nil, true)
Check("a boss nobody has set a kind for carries a ?", BossChip("Atal'alarion").label, "Atal'alarion ?")
Check("one with a kind does not", BossChip("Hazzas").label, "Hazzas")
Check("the biome chips make way for the list", panel.biomes.marsh.shown, false)
Check("nothing picked: the window says every boss counts", panel.name.text:find("Every boss still alive counts", 1, true) ~= nil, true)
Check("nothing picked: no kind lit", panel.kinds.dragonkin.on, false)
Click(BossChip("Hazzas"))
Check("picked: its chip is lit", BossChip("Hazzas").on, true)
Check("picked: its kind is lit", panel.kinds.dragonkin.on, true)
Check("picked: the Dragonkin item is marked", Marked(list[2]), true)
Check("picked: narrowed to that boss, so the Troll item is not", Marked(list[3]), false)
Check("the window says what holds", panel.name.text:find("picked", 1, true) ~= nil, true)
-- A boss with no kind set: set it by hand.
Click(BossChip("Atal'alarion"))
Check("an unset boss picked: nothing marked, the other bosses do not fill in", Marked(list[1]) or Marked(list[2]) or Marked(list[3]), false)
Click(panel.kinds.undead)
Check("its kind set by hand: saved under the boss", db.bosses.atalalarion.kinds.undead, true)
Check("and the Undead item is marked", Marked(list[1]), true)
Check("its chip loses the ? and gains the *", BossChip("Atal'alarion").text.text, "Atal'alarion *")
-- A boss whose built-in kind is wrong: take it off.
Click(BossChip("Hazzas"))
Click(panel.kinds.dragonkin)
Check("a built-in kind taken off a boss", db.bosses.hazzas.kinds.dragonkin, false)
Check("the Dragonkin item is no longer marked", Marked(list[2]), false)
Click(panel.reset)
Check("reset: the built-in kind is back", Marked(list[2]), true)
Click(BossChip("Hazzas"))
Check("clicking the picked boss again takes the pick back: every boss counts again", Marked(list[3]), true)
-- A fight overrules the pick, and a kill clears it.
Click(BossChip("Atal'alarion"))
Fire("ENCOUNTER_START", 3585, "Hazzas", 1, 5)
Check("the fight under way wins over the pick", BossChip("Hazzas").on and not BossChip("Atal'alarion").on, true)
Fire("ENCOUNTER_END", 3585, "Hazzas", 1, 5, 1)
Check("after the kill the pick holds again", BossChip("Atal'alarion").on, true)
Check("the dead boss's chip is dimmed", BossChip("Hazzas").alpha, 0.35)
Check("a live one's is not", BossChip("Morphaz").alpha, 1)
Fire("ENCOUNTER_START", 3582, "Atal'alarion", 1, 5)
Fire("ENCOUNTER_END", 3582, "Atal'alarion", 1, 5, 1)
Check("killing the picked boss clears the pick", BossChip("Atal'alarion").on, false)
local tall = panel.height
Go("Onyxia's Lair", "", "Onyxia's Lair", 249)
Check("another instance: its own list", BossChip("Onyxia") ~= nil and BossChip("Hazzas") == nil, true)
Click(BossChip("Onyxia"))
Check("a chip reused from the last dungeon picks its new boss", panel.name.text:find("Onyxia", 1, true) ~= nil, true)
Click(BossChip("Onyxia"))
Check("a shorter list makes a shorter window", panel.height < tall, true)
Go("Wetlands")
Check("outside: the window says there is no list", panel.name.text, "No boss list for this place")
Click(panel.tabs.places)
Check("back on the place tab the biome chips return", panel.biomes.marsh.shown, true)
SlashCmdList.BIOMETRINKETS("reset")
Check("/biome reset drops the boss mappings too", next(db.bosses), nil)
Go("Scholomance", "", "Scholomance") -- where the checks below expect to be

-- Setups and the next-boss card -------------------------------------------------
local setups = BiomeTrinketsDB.setups
local EYE = 280032
Check("the card is on to begin with", setups.card.show, true)
game.now = game.now + 4 * 3600
game.worn = { [13] = PLAIN, [14] = REED }
game.bags = { CANNON, EMBLEM, ESSENCE, EYE }
local equipped = {}
-- In C_Item, as in the client: a call to a global of that name fails here as it does there.
function C_Item.EquipItemByName(itemID, slot)
  equipped[#equipped + 1] = itemID .. ">" .. slot
  game.worn[slot] = itemID
  Fire("PLAYER_EQUIPMENT_CHANGED")
end
Target(nil)
Go("Wetlands")
Check("outside a dungeon, with no setup for the place: no card", BiomeTrinketsCard == nil or BiomeTrinketsCard.shown == false, true)
Go("Blackrock Spire", "", "Blackrock Spire", 229)
local card = BiomeTrinketsCard
Check("inside a dungeon the card shows", card.shown, true)
Check("it names the first boss, as a guess", card.boss.text.text, "Highlord Omokk")
Check("and says how it knows", card.label.text, "NEXT BOSS  (next in order)")
Check("none of your trinkets has a bonus against it: nothing to put on", card.wear.shown, false)
Fire("ENCOUNTER_END", 267, "Highlord Omokk", 1, 5, 1)
Check("a kill moves the card to the next boss", card.boss.text.text, "Shadow Hunter Vosh'gajin")
Check("no setup yet: your trinket with a bonus against it is offered", card.items[1].itemID, ESSENCE)
Check("as a suggestion", card.setup.text, "Suggested")
Check("it is not on: the Wear chip shows", card.wear.shown, true)
Click(card.wear)
Check("one click puts it on, in a slot that holds nothing wanted", equipped[1], ESSENCE .. ">13")
Check("now on: the Wear chip goes", card.wear.shown, false)

-- The Plan page: a dungeon read off the data, your setups, your trinkets.
SlashCmdList.BIOMETRINKETS("setups")
local window = BiomeTrinketsSetups
local function Row(name)
  for _, row in ipairs(window.rows) do
    if row.shown and row.name.text == name then return row end
  end
end
local function Trinket(itemID)
  for _, button in ipairs(window.trinkets) do
    if button.shown and button.itemID == itemID then return button end
  end
end
do
  local VOSH = "Shadow Hunter Vosh'gajin"
  Check("/biome setups brings the Plan page of the one window", panel.shown and panel.nav.plan.on and window.shown and not panel.pages.mappings.shown, true)
  Check("and makes no setup for you", #setups.list, 0)
  Check("no setup: it says what you get without one", window.empty.shown and not window.body.shown, true)
  Check("it is on the dungeon you are in", window.instance.text.text, "Blackrock Spire   (change)")
  Check("and names its biomes", window.place.text, "Cavernous or Underground, Stronghold or City, Volcanic")
  Check("a row a boss, in the game's order", window.rows[1].name.text == "Highlord Omokk" and window.rows[14].name.text == "Lord Valthalak", true)
  Check("and no row more", window.rows[15], nil)
  Check("each says what the boss is", Row(VOSH).kind.text == "Humanoids, Trolls" and Row(VOSH).fix.shown == false, true)
  Check("or has a ? where the data does not say", Row("Lord Valthalak").kind.text == "" and Row("Lord Valthalak").fix.shown, true)
  Check("a dead boss is dimmed", window.rows[1].alpha == 0.35 and Row(VOSH).alpha == 1, true)
  Check("your trinket with a bonus against a boss is on its row", Row(VOSH).items[1].itemID == ESSENCE and Row(VOSH).items[1].shown, true)
  Check("as a suggestion", Row(VOSH).wears.text, "suggested")
  Check("one trinket: one square", Row(VOSH).items[2].shown, false)
  Check("nothing of yours against a boss: an empty row", Row("Mother Smolderweb").wears.text == "-" and not Row("Mother Smolderweb").items[1].shown, true)
  Check("the chips for kinds and biomes are out of sight", window.rules.shown, false)
  local tall = panel.height
  Click(panel.nav.settings)
  Check("the window is as tall as the page in view", panel.height < tall, true)
  Click(panel.nav.plan)
  Check("and back", panel.height, tall)

  -- One click turns what is suggested into setups.
  Check("a chip offers to save what is suggested, and counts the bosses", window.make.shown and window.make.text.text, "Save the suggested as setups (4)")
  Click(window.make)
  Check("a setup a kind, not a setup a boss", #setups.list, 2)
  Check("named after the kind", setups.list[1].name == "Trolls" and setups.list[2].name == "Dragonkin", true)
  Check("holding your trinket against it", setups.list[1].t1 == ESSENCE and setups.list[2].t1 == EMBLEM, true)
  Check("for the kind the trinket and the boss share", setups.list[1].kinds.troll == true and setups.list[1].kinds.humanoid == nil, true)
  Check("with no boss tied", next(setups.list[1].bosses), nil)
  Check("every boss of the kind goes by it", Row("War Master Voone").wears.text, "Trolls")
  Check("nothing is left to save: the chip goes", window.make.shown, false)
  Click(window.make)
  Check("a second click makes nothing more", #setups.list, 2)
  Check("and ties no boss", next(setups.list[1].bosses) == nil and next(setups.list[2].bosses) == nil, true)
  Check("the setup in view lights the rows that go by it", Row("General Drakkisath").fill.shown == true and Row(VOSH).fill.shown == false, true)
  Check("what it is for, in a line", window.what.text, "Against Dragonkin")
  window.name.text = "Dragons"
  window.name.scripts.OnEnterPressed(window.name)
  Check("named", setups.list[2].name, "Dragons")
  Check("its chip carries the name", window.tabs[2].text.text, "Dragons")
  Check("and so do its rows", Row("General Drakkisath").wears.text, "Dragons")

  -- The two squares of a setup.
  Click(window.tabs[1])
  Check("a click on a setup's chip brings it into view", window.tabs[1].on and window.slots[1].itemID == ESSENCE, true)
  game.cursor = CANNON
  Click(window.slots[2], "LeftButton")
  Check("a trinket dropped on the other square", setups.list[1].t2 == CANNON and game.cursor == nil, true)
  Check("the card offers the setup for the Troll boss", card.setup.text, "Trolls")
  Check("with both its trinkets", card.items[1].itemID == ESSENCE and card.items[2].itemID == CANNON, true)
  Click(card.wear)
  Check("wear: the one already on stays, the other goes in the slot left", equipped[#equipped], CANNON .. ">14")
  Check("and nothing is put on twice", #equipped, 2)
  Check("worn in either slot counts as on", card.setup.text:find("on", 1, true) ~= nil and not card.wear.shown, true)
  game.cursor = ESSENCE
  Click(window.slots[2], "LeftButton")
  Check("one dropped that is in the other square changes places with it", setups.list[1].t1 == CANNON and setups.list[1].t2 == ESSENCE, true)
  local HELM, instant = 999040, C_Item.GetItemInfoInstant
  C_Item.GetItemInfoInstant = function(id)
    if id == HELM then return id, "Armor", "Plate", "INVTYPE_HEAD" end
    return instant(id)
  end
  game.cursor, printed = HELM, {}
  Click(window.slots[2], "LeftButton")
  Check("what is no trinket does not go in", setups.list[1].t2 == ESSENCE and printed[1]:find("trinkets only", 1, true) ~= nil, true)
  C_Item.GetItemInfoInstant, game.cursor = instant, nil

  -- Your trinkets, under the setups: lit where they have a bonus for what is picked.
  Check("every trinket you wear or carry, each once", window.trinkets[1].itemID == ESSENCE and window.trinkets[4].itemID == EYE and not window.trinkets[5].shown, true)
  Check("lit: a bonus for what the setup in view is for", Trinket(ESSENCE).lit == true and Trinket(EMBLEM).lit == false, true)
  Check("the rest dimmed", Trinket(EMBLEM).alpha == 0.35 and Trinket(ESSENCE).alpha == 1, true)
  Check("lit ones framed", Trinket(ESSENCE).edge.shown == true and Trinket(EMBLEM).edge.shown == false, true)
  Check("the line over them says what for", window.why.text, "Lit: a bonus for what Trolls is for. Click: add or remove.")
  Check("those in the setup are dotted", Trinket(CANNON).dot.shown == true and Trinket(EYE).dot.shown == false, true)
  Click(Row("Overlord Wyrmthalak"))
  Check("a click on a boss picks it", Row("Overlord Wyrmthalak").bar.shown == true and Row(VOSH).bar.shown == false, true)
  Check("the trinkets are lit for that boss", Trinket(EMBLEM).lit == true and Trinket(ESSENCE).lit == false, true)
  Check("and the line says so", window.why.text, "Lit: a bonus against Overlord Wyrmthalak. Click: add or remove.")
  Check("the setup the boss goes by comes into view", window.tabs[2].on, true)
  Click(Row("Overlord Wyrmthalak").items[1], "LeftButton")
  Check("a second click lets go of the boss, on the trinkets of its row as well", Row("Overlord Wyrmthalak").bar.shown, false)
  Click(window.tabs[1])
  Click(Trinket(CANNON), "LeftButton")
  Check("a click on a trinket that is in the setup takes it out", setups.list[1].t1 == nil and setups.list[1].t2 == ESSENCE, true)
  Check("with a square empty none is marked", window.slots[1].edge.shown or window.slots[2].edge.shown, false)
  Click(Trinket(EMBLEM), "LeftButton")
  Check("a click on another puts it in the empty square", setups.list[1].t1, EMBLEM)
  Check("both taken: the square the next one goes in is marked, the first to begin with", window.slots[1].edge.shown == true and window.slots[2].edge.shown == false, true)
  Click(Trinket(EYE), "LeftButton")
  Check("and that is where it goes", setups.list[1].t1 == EYE and setups.list[1].t2 == ESSENCE, true)
  Click(window.slots[2], "LeftButton")
  Check("a click on a square marks that one", window.slots[2].edge.shown == true and window.slots[1].edge.shown == false, true)
  Click(Trinket(CANNON), "LeftButton")
  Check("and the next trinket goes there", setups.list[1].t1 == EYE and setups.list[1].t2 == CANNON, true)
  Click(window.slots[1], "LeftButton")
  Click(Trinket(ESSENCE), "LeftButton")

  -- A boss tied to a setup: worn there whatever the boss is. One boss, one tie.
  Click(window.add)
  Check("+ New: an empty setup, in view", #setups.list == 3 and window.tabs[3].on, true)
  Check("for nothing yet, and it says so", window.what.text, "For nothing yet: click a trinket below")
  Check("a setup for nothing and no boss picked: lit for the whole dungeon", Trinket(ESSENCE).lit and Trinket(EMBLEM).lit and not Trinket(EYE).lit, true)
  Check("and the line says so", window.why.text, "Lit: a bonus somewhere in Blackrock Spire. Click: add or remove.")
  Check("no boss picked: nothing to tie", window.tie.shown, false)
  Click(Row(VOSH))
  Check("a boss picked: the chip to tie shows", window.tie.shown and not window.tie.on and window.tie.text.text, "Tie to this boss")
  Click(window.tabs[3])
  Click(window.tie)
  Check("it ties the setup in view to the boss picked", setups.list[3].bosses.shadowhuntervoshgajin, true)
  Check("and says so", window.tie.on and window.tie.text.text, "Tied to this boss")
  Check("an empty setup does not stand in the way of a filled one", Row(VOSH).wears.text == "Trolls" and card.setup.text:find("Trolls", 1, true) ~= nil, true)
  Click(Trinket(EYE), "LeftButton")
  Check("filled: the setup tied to the boss wins over the one for its kind", card.items[1].itemID, EYE)
  Check("its row says so, with a star", Row(VOSH).wears.text, "Setup 3 *")
  Check("and the line under the name", window.what.text, "Against Dinosaurs (from its trinkets), tied to 1 boss")
  Click(window.tabs[1])
  Click(window.tie)
  Check("tied to another setup: the first lets go", setups.list[1].bosses.shadowhuntervoshgajin == true and setups.list[3].bosses.shadowhuntervoshgajin == nil, true)
  Click(window.tie)
  Check("a second click lets go", setups.list[1].bosses.shadowhuntervoshgajin, nil)
  Click(Row(VOSH))
  Click(Row("Mother Smolderweb"))
  Click(window.add)
  Check("+ New with a boss picked: the new setup is for that boss", #setups.list == 4 and setups.list[4].bosses.mothersmolderweb, true)
  Click(Trinket(CANNON), "LeftButton")
  Check("and for that boss alone, whatever its trinkets have a bonus for", window.what.text, "Tied to 1 boss")
  Click(window.delete)
  Check("deleted", #setups.list, 3)
  Click(Row("Mother Smolderweb"))
  Click(window.tabs[3])
  Click(window.slots[1], "RightButton")
  Check("a right-click empties the square", setups.list[3].t1, nil)
  Click(window.delete)

  -- Advanced: the kinds and biomes of a setup, by hand.
  Click(window.tabs[1])
  Click(window.advanced)
  Check("Advanced opens the chips, lit as the setup has them", window.rules.shown and window.kinds.troll.on and not window.kinds.undead.on, true)
  Click(window.kinds.undead)
  Check("a kind lit by hand", setups.list[1].kinds.undead, true)
  Check("the line follows", window.what.text, "Against Undead, Trolls")
  Check("and so do the trinkets", Trinket(CANNON).lit, true)
  Click(window.kinds.undead)
  Click(window.biomes.marsh)
  Check("a biome lit by hand", window.what.text, "Against Trolls, in Marsh and Swamp")
  Click(window.biomes.marsh)
  Check("and put out again", next(setups.list[1].biomes), nil)

  -- A setup is for what its trinkets have a bonus for, until its chips are set by hand.
  Click(window.add)
  Check("a new setup: its chips follow its trinkets", window.follow.on, true)
  Click(Trinket(CANNON), "LeftButton")
  Check("a trinket in: the setup is for what that has a bonus for", window.what.text, "Against Undead (from its trinkets)")
  Check("the chip of that kind is lit, nothing saved on the setup", window.kinds.undead.on and next(setups.list[3].kinds) == nil, true)
  Check("and it is what you would wear against such a boss", ns.SetupFor("baronrivendare").name, "Setup 3")
  Check("the trinkets with a bonus for the same are lit", Trinket(CANNON).lit and not Trinket(ESSENCE).lit, true)
  Click(window.kinds.beast)
  Check("a chip lit by hand: the setup keeps what it was for, and gains that", setups.list[3].kinds.undead == true and setups.list[3].kinds.beast == true, true)
  Check("it follows its trinkets no longer", window.follow.on == false and window.what.text == "Against Beasts, Undead", true)
  Click(window.kinds.beast)
  Click(window.kinds.undead)
  Check("emptied by hand it stays empty", ns.SetupFor("baronrivendare") == nil and window.what.text == "For nothing yet: tie it to a boss, or say what for under Advanced", true)
  Click(window.follow)
  Check("the chip over them hands them back to the trinkets", window.follow.on and window.what.text, "Against Undead (from its trinkets)")
  Click(window.follow)
  Check("and again to you, as they are lit", window.follow.on == false and setups.list[3].kinds.undead == true and window.what.text == "Against Undead", true)
  Click(window.follow)
  Check("back to the trinkets: nothing is kept on the setup", window.follow.on and next(setups.list[3].kinds), nil)
  Click(window.delete)
  Click(window.tabs[1])
  Click(window.advanced)
  Check("a second click puts the chips away", window.rules.shown, false)

  -- What a boss is, corrected from the plan.
  Click(Row("Lord Valthalak").fix)
  Check("a click on the ? opens the Mappings page on that boss", panel.nav.mappings.on and panel.tabs.bosses.on and panel.name.text:find("Lord Valthalak", 1, true) ~= nil, true)
  Check("picked to correct, not as the boss you fight next", ns.Boss(), nil)
  Click(panel.kinds.undead)
  Check("what it is, set there", db.bosses.lordvalthalak.kinds.undead, true)
  Click(panel.nav.plan)
  Check("the plan follows", Row("Lord Valthalak").kind.text == "Undead" and Row("Lord Valthalak").items[1].itemID == CANNON, true)
  Click(Row("Lord Valthalak"), "RightButton")
  Check("a right-click on a boss goes there too", panel.nav.mappings.on and panel.name.text:find("Lord Valthalak", 1, true) ~= nil, true)
  Click(panel.reset)
  Check("reset there: the data's again", db.bosses.lordvalthalak, nil)
  Click(panel.tabs.bosses)
  Check("the Bosses chip goes back to the boss in effect: none", panel.name.text:find("Every boss still alive counts", 1, true) ~= nil, true)
  Click(panel.nav.plan)
end

-- Bosses are not always done in order: the next is counted from the last kill, and skips the dead.
Fire("ENCOUNTER_END", 270, "Mother Smolderweb", 1, 5, 1)
Check("a boss killed out of order: the next is the one after it", card.boss.text.text, "Urok Doomhowl")
Fire("ENCOUNTER_END", 269, "War Master Voone", 1, 5, 1)
Check("the one after the last kill is dead already: the next alive after that", card.boss.text.text, "Urok Doomhowl")

-- Kinds and biomes together mean both.
setups.list[2] = { name = "Swamp dragons", t1 = EMBLEM, bosses = {}, kinds = { dragonkin = true }, biomes = { marsh = true } }
setups.list[3] = { name = "Swamp", t1 = REED, bosses = {}, kinds = {}, biomes = { marsh = true } }
Check("a Dragonkin boss where the biome does not fit: no setup", ns.SetupFor("overlordwyrmthalak"), nil)
game.now = game.now + 4 * 3600
Go("Sunken Temple", "", "Sunken Temple", 109)
Check("a Dragonkin boss in a swamp: the setup for both", ns.SetupFor("hazzas").name, "Swamp dragons")
Check("a boss of no kind it names, in a swamp: the setup for the biome", ns.SetupFor("atalalarion").name, "Swamp")
Check("a Troll boss there: the setup for its kind, over the one for the biome", ns.SetupFor("jammalantheprophet").name, "Trolls")

-- The boss can be picked on the card; a fight is known for certain.
Check("the first boss of the Temple", card.boss.text.text, "Avatar of Hakkar")
Click(card.boss)
local list = BiomeTrinketsBossList
Check("a click on the name opens the list", list.shown, true)
for _, chip in ipairs(list.chips) do
  if chip.shown and chip.label == "Hazzas" then Click(chip) end
end
Check("picked from the list", card.boss.text.text == "Hazzas" and card.label.text == "NEXT BOSS  (picked)", true)
Check("the list closes", list.shown, false)
Check("its setup is offered", card.setup.text, "Swamp dragons")
Fire("ENCOUNTER_START", 3586, "Morphaz", 1, 5)
Check("a fight under way wins over the pick", card.boss.text.text, "Morphaz")

-- In combat the card is away and nothing is swapped until the fight ends.
game.combat = true
Fire("PLAYER_REGEN_DISABLED")
Check("in combat: no card", card.shown, false)
local before = #equipped
ns.Wear({ EMBLEM })
Check("in combat: nothing is put on", #equipped, before)
game.combat = false
Fire("PLAYER_REGEN_ENABLED")
Check("when the fight ends: it is put on", equipped[#equipped]:find("^" .. EMBLEM .. ">") ~= nil, true)
Check("and the card is back", card.shown, true)
Fire("ENCOUNTER_END", 3586, "Morphaz", 1, 5, 1)

-- A ready check or a pull countdown with the setup not on: the card says so.
ns.PickBoss("jammalantheprophet")
Check("the Troll setup is wanted and not on", card.setup.text == "Trolls" and card.wear.shown, true)
printed = {}
Fire("READY_CHECK")
Check("a ready check: it says so", printed[1]:find("your trinkets for Jammal'an the Prophet are not on", 1, true) ~= nil, true)
Check("and blinks", card.blink.playing, true)
Click(card.wear)
printed = {}
Fire("START_PLAYER_COUNTDOWN")
Check("with it on, a countdown says nothing", #printed, 0)
Check("and the blinking has stopped", card.blink.playing, false)

-- Out in the world the card only shows where a setup of yours fits.
Go("Wetlands")
Check("a setup for this biome: the card shows it", card.shown and card.label.text == "HERE" and card.setup.text, "Swamp")
Go("Tanaris")
Check("no setup fits: no card", card.shown, false)
SlashCmdList.BIOMETRINKETS("card")
Go("Wetlands")
Check("/biome card turns it off", card.shown, false)
SlashCmdList.BIOMETRINKETS("card")
Check("and on again", card.shown, true)
-- A plan for any dungeon or raid, from anywhere.
do
  local worn, bags = game.worn, game.bags
  Go("Tanaris")
  Click(window.tabs[1])
  Check("outside a dungeon the page asks which one", window.instance.text.text, "Pick a dungeon or raid")
  Check("and has no row", Row("Hakkar") == nil and window.none.shown and not window.heads[1].shown, true)
  Check("outside a dungeon your trinkets are lit for what the setup in view is for", window.why.text:find("for what Trolls is for", 1, true) ~= nil, true)
  Click(window.instance)
  local picker = BiomeTrinketsInstanceList
  Check("a click opens the list of dungeons and raids", picker.shown, true)
  Check("dungeons come first", picker.chips[1].label:find("(raid)", 1, true), nil)
  local function Pick(label)
    for _, chip in ipairs(picker.chips) do
      if chip.shown and chip.label == label then
        Click(chip)
        return true
      end
    end
    return false
  end
  Check("raids are in it, marked as such", Pick("Zul'Gurub (raid)"), true)
  Check("picked: the list closes", picker.shown, false)
  Check("the page names it", window.instance.text.text, "Zul'Gurub   (change)")
  Check("and its biomes, which its name tells", window.place.text, "Forest and Grassland, Haunted, Stronghold or City")
  Check("and has its bosses", Row("Hakkar") ~= nil and window.heads[1].shown and not window.none.shown, true)
  Check("a setup for their kind is on their rows", Row("High Priest Thekal").wears.text, "Trolls")
  Check("a boss the data says nothing of counts as most of its dungeon does", Row("Hakkar").kind.text == "Trolls" and Row("Hakkar").wears.text == "Trolls", true)
  Click(Row("Gahz'ranka"))
  Click(window.tabs[3])
  Click(window.tie)
  Check("a setup tied to a boss without being in the raid", setups.list[3].bosses.gahzranka, true)
  Check("tied: starred on its row", Row("Gahz'ranka").wears.text, "Swamp *")
  Click(window.tie)
  Click(window.instance)
  Pick("Sunken Temple")
  Check("another dungeon: the boss picked is let go", window.tie.shown, false)
  Check("a dungeon is planned by its own biomes, wherever you stand", Row("Atal'alarion").wears.text, "Swamp")
  Click(window.instance)
  Pick("Zul'Gurub (raid)")
  Go("Sunken Temple", "", "Sunken Temple", 109)
  Check("walking into a dungeon shows that one instead", Row("Hazzas") ~= nil and Row("Hakkar") == nil, true)
  Click(window.instance)
  Pick("Zul'Gurub (raid)")
  Check("another can still be picked from inside", Row("Hakkar") ~= nil, true)
  Check("nobody is dead in a raid you are not in", Row("Hakkar").alpha, 1)
  Check("and it is not planned by the biomes you stand in", Row("Gahz'ranka").wears.text, "-")

  -- What a boss is, corrected from anywhere.
  Click(Row("Hakkar"), "RightButton")
  Check("a right-click on a boss of a raid you are not in: the Mappings page on it", panel.nav.mappings.on and panel.name.text:find("Hakkar  ", 1, true) == 1, true)
  Check("with the bosses of its raid, not of where you are", BossChip("High Priest Thekal") ~= nil and BossChip("Hazzas") == nil, true)
  Click(panel.kinds.demon)
  Check("what it is, set from outside", db.bosses.hakkar.kinds.demon, true)
  Click(BossChip("Gahz'ranka"))
  Check("a click on another boss of that list picks it to correct", panel.name.text:find("Gahz'ranka", 1, true) == 1 and panel.kinds.beast.on, true)
  Check("and not as the boss you fight next", ns.Boss(), nil)
  Click(panel.nav.plan)
  Check("the plan follows", Row("Hakkar").kind.text, "Demons")
  Click(Row("Hakkar"), "RightButton")
  Click(panel.reset)
  Click(panel.tabs.bosses)
  Check("the Bosses chip goes back to the dungeon you are in", BossChip("Hazzas") ~= nil and BossChip("High Priest Thekal") == nil, true)
  Click(panel.nav.plan)

  -- Saving what is suggested: a kind and a biome together, a biome alone, a name taken, a setup you have.
  setups.list = {}
  game.worn, game.bags = {}, { ESSENCE, UTHER }
  Fire("BAG_UPDATE_DELAYED")
  Check("a trinket for the kind and one for the biome, both on the row", Row("High Priest Thekal").items[1].itemID == ESSENCE and Row("High Priest Thekal").items[2].itemID == UTHER, true)
  Click(window.make)
  Check("saved as a setup for both", setups.list[1].name == "Trolls" and setups.list[1].kinds.troll == true and setups.list[1].biomes.haunted == true, true)
  Check("of its biomes, the one the dungeon has", setups.list[1].biomes.wasteland, nil)
  Check("a boss with the biome only: a second setup, named after the biome", #setups.list == 2 and setups.list[2].name == "Haunted" and setups.list[2].t1 == UTHER and next(setups.list[2].kinds) == nil, true)
  Check("the line of one for a biome", window.what.text, "In Haunted")
  Click(window.tabs[1])
  Check("the line of one for both", window.what.text, "Against Trolls, in Haunted")
  setups.list = { { name = "Trolls", t1 = EYE, bosses = {}, kinds = {}, biomes = {} } }
  game.bags = { ESSENCE }
  Fire("BAG_UPDATE_DELAYED")
  Click(window.make)
  Check("a name already taken gets a number", setups.list[2].name, "Trolls 2")
  setups.list = { { name = "Mine", t1 = ESSENCE, bosses = {}, kinds = {}, biomes = { marsh = true } } }
  Fire("BAG_UPDATE_DELAYED")
  Check("a setup of the same trinket that is for elsewhere: a suggestion here", Row("High Priest Thekal").wears.text, "suggested")
  Click(window.make)
  Check("saving ties the bosses to the setup you have, and makes no second", #setups.list == 1 and setups.list[1].bosses.highpriestthekal, true)
  Check("starred on their rows", Row("High Priest Thekal").wears.text, "Mine *")
  Check("and counted in its line", window.what.text, "In Marsh and Swamp, tied to 9 bosses")
  local AXE = 11816 -- against Orcs and Trolls
  setups.list = {}
  game.bags = { AXE }
  Fire("BAG_UPDATE_DELAYED")
  Click(window.make)
  Check("of the kinds a trinket is against, the setup is for the one the boss is", setups.list[1].name == "Trolls" and setups.list[1].kinds.orc, nil)
  local SEAL = 6321
  setups.list = {}
  game.bags = { SEAL }
  Click(window.instance)
  Pick("Shadowfang Keep")
  Check("a trinket with a bonus in the dungeon itself is suggested against every boss", window.make.text.text, "Save the suggested as setups (8)")
  Check("and lit among your trinkets", Trinket(SEAL).lit, true)
  Click(window.make)
  Check("no kind or biome says that: one setup, named after the dungeon", #setups.list == 1 and setups.list[1].name, "Shadowfang Keep")
  Check("with every boss tied", window.what.text, "Tied to 8 bosses")
  setups.list = {}
  game.now = game.now + 4 * 3600
  Go("Shadowfang Keep", "", "Shadowfang Keep", 33)
  Check("the card suggests it there too", card.items[1].itemID == SEAL and card.setup.text, "Suggested")

  -- With no setup yet, a click on a trinket starts one.
  game.bags = { AXE }
  Click(window.instance)
  Pick("Zul'Gurub (raid)")
  Click(Row("Jin'do the Hexxer"))
  Check("no setup: picking a boss makes none", #setups.list, 0)
  Check("your trinkets are lit for it all the same", Trinket(AXE).lit, true)
  Click(Trinket(AXE), "LeftButton")
  Check("a click on a trinket starts a setup, for the boss picked", #setups.list == 1 and setups.list[1].t1 == AXE and setups.list[1].bosses.jindothehexxer, true)
  Click(Row("Jin'do the Hexxer"))
  setups.list = {}
  Fire("BAG_UPDATE_DELAYED")
  Click(Trinket(AXE), "LeftButton")
  Check("with no boss picked: a setup tied to none", #setups.list == 1 and setups.list[1].t1 == AXE and next(setups.list[1].bosses), nil)
  Check("for what the trinket has a bonus for", window.what.text, "Against Orcs, Trolls (from its trinkets)")
  game.bags = {}
  Fire("BAG_UPDATE_DELAYED")
  Check("no trinket at all: the page says so", window.why.text, "You wear and carry none.")
  Click(window.instance)
  Check("the list of dungeons open", picker.shown, true)
  window.scripts.OnHide(window)
  Check("leaving the page closes it", picker.shown, false)

  -- The card's chip is with the other things shown, on the Settings page.
  Click(panel.card)
  Check("the Next-boss card chip turns the card off", setups.card.show == false and panel.card.on == false, true)
  Click(panel.card)
  Check("and on", setups.card.show == true and panel.card.on == true, true)
  card.scripts.OnDragStop(card)
  Check("the card dragged: where it was let go is kept", setups.card.x == 0 and setups.card.y == 0, true)
  card.point, printed = nil, {}
  Click(panel.cardPlace)
  Check("the chip under it forgets that", setups.card.x == nil and setups.card.point == nil, true)
  Check("and puts the card back at its first place at once", card.point[2] == 280 and card.point[3] == -20, true)
  Check("saying so", printed[1]:find("back at its first place", 1, true) ~= nil, true)
  game.worn, game.bags = worn, bags
end
setups.list = {}
game.now = game.now + 4 * 3600
Go("Scholomance", "", "Scholomance")

-- The minimap button (our own: no LibDBIcon here).
local mini = LibDBIcon10_BiomeTrinkets
Check("minimap button made at login", mini ~= nil and mini.shown, true)
Click(mini, "LeftButton")
Check("a click closes the open window", panel.shown, false)
Click(mini, "LeftButton")
Check("and opens it again", panel.shown, true)
GameTooltip.lines = nil
mini.scripts.OnEnter(mini)
Check("its tooltip names the place", GameTooltip.lines[2], "Scholomance")
Check("and the biomes", GameTooltip.lines[3], "Biomes: Haunted, Stronghold or City")
Check("and the enemies", GameTooltip.lines[4], "Enemies: Undead (most of this place)")
printed = {}
Click(mini, "RightButton")
Check("right-click lists in chat", printed[1]:find("you are in Scholomance", 1, true) ~= nil, true)
Click(panel.minimap)
Check("hidden from the window", mini.shown, false)
Check("saved", db.minimap.hide, true)
mini:Show()
mini.hooks.OnShow(mini)
Check("shown by something else: hidden again", mini.shown, false)
SlashCmdList.BIOMETRINKETS("minimap")
Check("/biome minimap shows it", mini.shown, true)

return checks
