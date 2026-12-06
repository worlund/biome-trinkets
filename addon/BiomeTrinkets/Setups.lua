-- Biome Trinkets: setups, and the card that puts the next one on.
--
-- The marks say which of your items have a bonus. This says what to wear:
--   * A setup is two trinkets with what it is for: bosses, kinds of enemy,
--     biomes. Made in the Setups window, which also suggests the trinkets you
--     own that have a bonus there.
--   * The card is a small window you can move. In a dungeon or raid it names
--     the next boss, shows the setup for it, and one click puts it on. It
--     speaks up on a ready check or a pull countdown if it is not on.
--
-- Which boss is next is a guess: the game hides what you target. The guess is
-- the first boss still alive after the last one killed, in the game's order;
-- a click on the boss's name picks another. A fight under way, or the one you
-- last wiped on, is known for certain and wins.
local ADDON, ns = ...

local Chip, Text = ns.UI.Chip, ns.UI.Text
local PAD, ROW = 12, 22
local TRINKET_SLOTS = { 13, 14 }
local BIOME_ORDER = { "forest", "marsh", "wasteland", "desert", "snowy", "mountain", "haunted", "cavern", "city",
  "volcanic" }

local db          -- BiomeTrinketsDB.setups
local card, window, bossList, instanceList
local chosenInstance -- the dungeon or raid picked in the Setups window; nothing: the one you are in
local lastInstance   -- the one you were in when that was picked: walking in or out lets go of the pick
local editing = 1 -- which setup the window shows
local waiting     -- { item, item }: asked for in combat, put on when it ends

local function Plain(value)
  if issecretvalue and issecretvalue(value) then return nil end
  return value
end

-------------------------------------------------------------------------------
-- Setups
-------------------------------------------------------------------------------
-- { name, t1, t2, bosses = { boss key = true }, kinds = { kind = true }, biomes = { biome = true } }
local function Setups()
  return db.list
end

local function Any(set)
  return type(set) == "table" and next(set) ~= nil
end

local function Overlap(a, b)
  for key in pairs(a or {}) do
    if b[key] then return true end
  end
  return false
end

-- How well a setup fits a boss (its key and kinds) in the biomes of where you are. Nothing if it does not.
--   4: the boss is assigned to it.   3: its kinds and its biomes both fit.
--   2: its kinds fit.                1: its biomes fit.
local function Fit(setup, bossKey, bossKinds, biomes)
  if bossKey and setup.bosses[bossKey] then return 4 end
  local hasKinds, hasBiomes = Any(setup.kinds), Any(setup.biomes)
  local kindsFit, biomesFit = Overlap(setup.kinds, bossKinds), Overlap(setup.biomes, biomes)
  if hasKinds and hasBiomes then return kindsFit and biomesFit and 3 or nil end
  if hasKinds then return kindsFit and 2 or nil end
  if hasBiomes then return biomesFit and 1 or nil end
  return nil
end

-- The setup for a boss, or for where you are and what you fight when there is none. The first of the best fits.
function ns.SetupFor(bossKey)
  local biomes, kinds = ns.Now()
  local bossKinds = bossKey and ns.Effective("bosses", bossKey, "kinds") or kinds
  local best, bestFit
  for _, setup in ipairs(Setups()) do
    -- One with no trinket in it yet says nothing, and must not stand in the way of one that does.
    local fit = (setup.t1 or setup.t2) and Fit(setup, bossKey, bossKinds, biomes)
    if fit and (not bestFit or fit > bestFit) then best, bestFit = setup, fit end
  end
  return best
end

-- The trinkets you wear or carry, each once, those you wear first.
local function OwnedTrinkets()
  local owned, order = {}, {}
  local function add(itemID)
    itemID = Plain(itemID)
    if type(itemID) ~= "number" or owned[itemID] then return end
    local _, _, _, where = C_Item.GetItemInfoInstant(itemID)
    if Plain(where) == "INVTYPE_TRINKET" then
      owned[itemID] = true
      order[#order + 1] = itemID
    end
  end
  for _, slotID in ipairs(TRINKET_SLOTS) do add(GetInventoryItemID("player", slotID)) end
  if C_Container and C_Container.GetContainerNumSlots then
    for bag = 0, 4 do
      for slot = 1, Plain(C_Container.GetContainerNumSlots(bag)) or 0 do
        add(C_Container.GetContainerItemID(bag, slot))
      end
    end
  end
  return order
end

-- Your trinkets with a bonus against these kinds or in these biomes: those against the kinds first.
local function Suggest(kinds, biomes)
  local forKind, forBiome = {}, {}
  for _, itemID in ipairs(OwnedTrinkets()) do
    local itemBiomes, _, against = ns.ItemNeeds(itemID)
    local hit
    for _, kind in ipairs(against or {}) do hit = hit or kinds[kind] end
    if hit then
      forKind[#forKind + 1] = itemID
    else
      for _, biome in ipairs(itemBiomes or {}) do hit = hit or biomes[biome] end
      if hit then forBiome[#forBiome + 1] = itemID end
    end
  end
  for _, itemID in ipairs(forBiome) do forKind[#forKind + 1] = itemID end
  return forKind
end

-------------------------------------------------------------------------------
-- The next boss, and what to wear for it
-------------------------------------------------------------------------------
-- The boss to prepare for and how it is known: "target", "fight", "picked" (the three the marks go by), or
-- "next": the first still alive after the last kill, a guess. Nothing outside a dungeon, or with all dead.
function ns.NextBoss()
  local key, how = ns.Boss()
  if key then return key, how end
  local _, bosses = ns.Instance()
  if not bosses then return nil end
  local from = 0
  for index, entry in ipairs(bosses) do
    if entry.key == ns.LastKill() then from = index end
  end
  for step = 1, #bosses do
    local entry = bosses[(from + step - 1) % #bosses + 1]
    if not entry.dead then return entry.key, "next" end
  end
  return nil
end

-- What to wear now: the two trinkets, what says so, and the boss it is for.
--   a setup: its trinkets and its name.
--   no setup fits: your trinkets with a bonus there, as a suggestion.
function ns.Recommend()
  local bossKey, how = ns.NextBoss()
  local setup = ns.SetupFor(bossKey)
  if setup and (setup.t1 or setup.t2) then
    return { setup.t1, setup.t2 }, setup.name, bossKey, how
  end
  local biomes, kinds = ns.Now()
  local found = Suggest(bossKey and ns.Effective("bosses", bossKey, "kinds") or kinds, biomes)
  if #found > 0 then return { found[1], found[2] }, nil, bossKey, how end
  return nil, nil, bossKey, how
end

local function Wearing(items)
  local worn = {}
  for _, slotID in ipairs(TRINKET_SLOTS) do
    local itemID = Plain(GetInventoryItemID("player", slotID))
    if itemID then worn[itemID] = true end
  end
  for index = 1, 2 do
    if items[index] and not worn[items[index]] then return false end
  end
  return true
end

-- Puts two trinkets on. One already worn stays where it is; the other goes in the slot that is left. In
-- combat nothing can be changed: it waits for the end of the fight.
function ns.Wear(items)
  if InCombatLockdown and InCombatLockdown() then
    waiting = items
    print(ns.TITLE .. "in combat: your trinkets are swapped when the fight ends")
    return
  end
  waiting = nil
  local wanted, free = {}, {}
  for index = 1, 2 do
    if items[index] then wanted[items[index]] = true end
  end
  for _, slotID in ipairs(TRINKET_SLOTS) do
    local worn = Plain(GetInventoryItemID("player", slotID))
    if worn and wanted[worn] then wanted[worn] = nil else free[#free + 1] = slotID end
  end
  for index = 1, 2 do
    local itemID = items[index]
    if itemID and wanted[itemID] and #free > 0 then
      wanted[itemID] = nil
      EquipItemByName(itemID, table.remove(free, 1))
    end
  end
end

-------------------------------------------------------------------------------
-- Small pieces both windows use
-------------------------------------------------------------------------------
local function Backdrop(frame)
  frame:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
  frame:SetBackdropColor(0.04, 0.04, 0.05, 0.95)
  frame:SetBackdropBorderColor(0, 0, 0, 1)
end

-- A square that shows an item: its picture, and its tooltip under the mouse.
local function ItemButton(parent, size, onClick)
  local button = CreateFrame("Button", nil, parent)
  button:SetSize(size, size)
  local back = button:CreateTexture(nil, "BACKGROUND")
  back:SetAllPoints(button)
  back:SetColorTexture(1, 1, 1, 0.07)
  button.icon = button:CreateTexture(nil, "ARTWORK")
  button.icon:SetPoint("TOPLEFT", button, "TOPLEFT", 1, -1)
  button.icon:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -1, 1)
  button.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  function button:SetItem(itemID)
    self.itemID = itemID
    self.icon:SetTexture(itemID and C_Item.GetItemIconByID(itemID) or nil)
  end
  button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  button:SetScript("OnClick", function(self, mouseButton) onClick(self, mouseButton) end)
  button:SetScript("OnReceiveDrag", function(self) onClick(self, "LeftButton") end)
  button:SetScript("OnEnter", function(self)
    if not self.itemID then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetHyperlink("item:" .. self.itemID)
    GameTooltip:Show()
  end)
  button:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return button
end

local UpdateCard, UpdateWindow

local function Changed()
  ns.Refresh() -- marks, the settings window, and through its listeners the card and this window
end

-------------------------------------------------------------------------------
-- The card
-------------------------------------------------------------------------------
local HOW = { target = "your target", fight = "this fight", picked = "picked", next = "next in order" }

local function ShowBossList()
  local _, bosses = ns.Instance()
  if not bosses then return end
  if not bossList then
    bossList = CreateFrame("Frame", "BiomeTrinketsBossList", UIParent, "BackdropTemplate")
    bossList:SetFrameStrata("DIALOG")
    Backdrop(bossList)
    bossList.chips = {}
    UISpecialFrames = UISpecialFrames or {}
    table.insert(UISpecialFrames, "BiomeTrinketsBossList")
  end
  local width = 168
  for index, entry in ipairs(bosses) do
    local chip = bossList.chips[index]
    if not chip then
      chip = Chip(bossList, "", width, function(self)
        bossList:Hide()
        if self.bossKey ~= ns.Boss() then ns.PickBoss(self.bossKey) end
      end)
      chip:SetPoint("TOPLEFT", bossList, "TOPLEFT", PAD + ((index - 1) % 2) * (width + 4), -PAD - math.floor((index - 1) / 2) * ROW)
      bossList.chips[index] = chip
    end
    chip.bossKey, chip.label = entry.key, entry.name
    chip:SetState(entry.key == ns.NextBoss(), false)
    chip:SetAlpha(entry.dead and 0.35 or 1)
    chip:Show()
  end
  for index = #bosses + 1, #bossList.chips do bossList.chips[index]:Hide() end
  bossList:SetSize(2 * PAD + 2 * width + 4, 2 * PAD + math.ceil(#bosses / 2) * ROW)
  bossList:ClearAllPoints()
  bossList:SetPoint("BOTTOMLEFT", card, "TOPLEFT", 0, 4)
  bossList:Show()
end

local function BuildCard()
  card = CreateFrame("Frame", "BiomeTrinketsCard", UIParent, "BackdropTemplate")
  card:SetSize(236, 74)
  card:SetFrameStrata("MEDIUM")
  card:SetClampedToScreen(true)
  Backdrop(card)
  card:EnableMouse(true)
  card:SetMovable(true)
  card:RegisterForDrag("LeftButton")
  card:SetScript("OnDragStart", card.StartMoving)
  card:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local point, _, relPoint, x, y = self:GetPoint()
    db.card.point, db.card.relPoint, db.card.x, db.card.y = point, relPoint, x, y
  end)
  card:SetPoint(db.card.point or "CENTER", UIParent, db.card.relPoint or "CENTER", db.card.x or 0, db.card.y or -180)

  card.label = Text(card, 9, 0.5, 0.5, 0.5)
  card.label:SetPoint("TOPLEFT", card, "TOPLEFT", PAD, -8)
  -- The boss's name: a click opens the list of this dungeon's bosses.
  card.boss = CreateFrame("Button", nil, card)
  card.boss:SetPoint("TOPLEFT", card, "TOPLEFT", PAD, -19)
  card.boss:SetSize(170, 16)
  card.boss.text = Text(card.boss, 12, 1, 1, 1)
  card.boss.text:SetPoint("LEFT", card.boss, "LEFT", 0, 0)
  card.boss:SetScript("OnClick", function()
    if bossList and bossList:IsShown() then bossList:Hide() else ShowBossList() end
  end)
  card.close = Chip(card, "x", 16, function() ns.ToggleCard() end)
  card.close:SetPoint("TOPRIGHT", card, "TOPRIGHT", -6, -6)
  card.gear = Chip(card, "Setups", 44, function() ns.ToggleSetups() end)
  card.gear:SetPoint("RIGHT", card.close, "LEFT", -4, 0)

  card.items = {}
  for index = 1, 2 do
    card.items[index] = ItemButton(card, 28, function() end)
    card.items[index]:SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT", PAD + (index - 1) * 32, 8)
  end
  card.setup = Text(card, 10, 0.7, 0.7, 0.7)
  card.setup:SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT", PAD + 68, 16)
  card.setup:SetWidth(96)
  card.setup:SetJustifyH("LEFT")
  card.wear = Chip(card, "Wear", 48, function()
    if card.wanted then ns.Wear(card.wanted) end
  end)
  card.wear:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -8, 12)

  if card.CreateAnimationGroup then -- the reminder: a few slow blinks
    card.blink = card:CreateAnimationGroup()
    card.blink:SetLooping("BOUNCE")
    local fade = card.blink:CreateAnimation("Alpha")
    fade:SetFromAlpha(1)
    fade:SetToAlpha(0.35)
    fade:SetDuration(0.5)
  end
  card:Hide()
end

-- The card shows where it has something to say: in a dungeon or raid with bosses, or where a setup of yours
-- fits the place. Never in combat.
function UpdateCard()
  if not db then return end
  if not db.card.show or (InCombatLockdown and InCombatLockdown()) then
    if card then card:Hide() end
    if bossList then bossList:Hide() end
    return
  end
  local items, setupName, bossKey, how = ns.Recommend()
  local instance = ns.Instance()
  if not instance and not setupName then
    if card then card:Hide() end
    return
  end
  if not card then BuildCard() end
  card.wanted = items
  card.label:SetText(instance and (bossKey and ("NEXT BOSS  (" .. HOW[how] .. ")") or "EVERY BOSS HERE IS DEAD") or "HERE")
  card.boss.text:SetText(bossKey and ns.BossName(bossKey) or (instance or "This place"))
  for index = 1, 2 do card.items[index]:SetItem(items and items[index] or nil) end
  local worn = items and Wearing(items)
  card.setup:SetText(not items and "No setup, and none of your trinkets has a bonus here"
    or (setupName or "Suggested") .. (worn and "\n|cff808080on|r" or ""))
  card.setup:SetWidth(items and 96 or 200)
  card.wear:SetShown(items ~= nil and not worn)
  card.wear:SetState(true)
  if card.blink and (worn or not items) then card.blink:Stop() end
  card:Show()
end

-- A ready check or a pull countdown with the setup not on: the card blinks and says so.
local function Remind()
  UpdateCard()
  if not (card and card:IsShown() and card.wanted) or Wearing(card.wanted) then return end
  if card.blink then card.blink:Play() end
  print(ns.TITLE .. "your trinkets for " .. card.boss.text:GetText() .. " are not on")
end

function ns.ToggleCard()
  db.card.show = not db.card.show
  print(ns.TITLE .. "the next-boss card is " .. (db.card.show and "on (it shows inside dungeons and raids)" or "off"))
  Changed()
end

-------------------------------------------------------------------------------
-- The Setups window
-------------------------------------------------------------------------------
local WIDTH = 380
local KIND_ORDER = ns.UI.KIND_ORDER

local function Current()
  local list = Setups()
  if editing > #list then editing = #list end
  if editing < 1 then editing = 1 end
  return list[editing]
end

local function NewSetup()
  local list = Setups()
  list[#list + 1] = { name = "Setup " .. (#list + 1), bosses = {}, kinds = {}, biomes = {} }
  editing = #list
  Changed()
end

-- The dungeon or raid whose bosses the window lists: the one picked there, else the one you are in.
local function ViewedInstance()
  local _, _, here = ns.Instance()
  if here ~= lastInstance then chosenInstance, lastInstance = nil, here end
  local name, bosses, id = ns.Instance(chosenInstance)
  return name, bosses, id
end

-- Every dungeon and raid, to pick one from: so a setup can be tied to a boss from anywhere.
local function ShowInstanceList()
  local instances = ns.InstanceList()
  if not instanceList then
    instanceList = CreateFrame("Frame", "BiomeTrinketsInstanceList", UIParent, "BackdropTemplate")
    instanceList:SetFrameStrata("FULLSCREEN_DIALOG")
    instanceList:SetClampedToScreen(true)
    Backdrop(instanceList)
    instanceList.chips = {}
    UISpecialFrames = UISpecialFrames or {}
    table.insert(UISpecialFrames, "BiomeTrinketsInstanceList")
  end
  local width, columns = 132, 3
  local _, _, viewed = ViewedInstance()
  for index, entry in ipairs(instances) do
    local chip = instanceList.chips[index]
    if not chip then
      chip = Chip(instanceList, "", width, function(self)
        chosenInstance = self.instanceID
        instanceList:Hide()
        UpdateWindow()
      end)
      chip:SetPoint("TOPLEFT", instanceList, "TOPLEFT", PAD + ((index - 1) % columns) * (width + 4),
        -PAD - math.floor((index - 1) / columns) * ROW)
      instanceList.chips[index] = chip
    end
    chip.instanceID, chip.label = entry.id, entry.name .. (entry.raid and " (raid)" or "")
    chip:SetState(entry.id == viewed)
    chip:Show()
  end
  for index = #instances + 1, #instanceList.chips do instanceList.chips[index]:Hide() end
  instanceList:SetSize(2 * PAD + columns * width + (columns - 1) * 4, 2 * PAD + math.ceil(#instances / columns) * ROW)
  instanceList:ClearAllPoints()
  instanceList:SetPoint("TOPLEFT", window, "TOPRIGHT", 4, 0)
  instanceList:Show()
end

local function BuildWindow()
  window = CreateFrame("Frame", "BiomeTrinketsSetups", UIParent, "BackdropTemplate")
  window:SetFrameStrata("DIALOG")
  window:SetClampedToScreen(true)
  window:SetPoint("CENTER", UIParent, "CENTER", 60, 20)
  Backdrop(window)
  window:EnableMouse(true)
  window:SetMovable(true)
  window:RegisterForDrag("LeftButton")
  window:SetScript("OnDragStart", window.StartMoving)
  window:SetScript("OnDragStop", window.StopMovingOrSizing)
  UISpecialFrames = UISpecialFrames or {}
  table.insert(UISpecialFrames, "BiomeTrinketsSetups")
  window:SetScript("OnHide", function()
    if instanceList then instanceList:Hide() end
  end)
  local inner = WIDTH - 2 * PAD

  window.title = Text(window, 13)
  window.title:SetPoint("TOPLEFT", window, "TOPLEFT", PAD, -PAD)
  window.title:SetText("Setups")
  local close = Chip(window, "x", 20, function() window:Hide() end)
  close:SetPoint("TOPRIGHT", window, "TOPRIGHT", -PAD + 4, -PAD + 3)
  window.cardChip = Chip(window, "Card", 44, function() ns.ToggleCard() end)
  window.cardChip:SetPoint("RIGHT", close, "LEFT", -4, 0)
  window.help = Text(window, 10, 0.5, 0.5, 0.5)
  window.help:SetPoint("TOPLEFT", window, "TOPLEFT", PAD, -PAD - 20)
  window.help:SetWidth(inner)
  window.help:SetJustifyH("LEFT")
  window.help:SetText("Two trinkets and what they are for. The card offers the one that fits the next boss.")

  window.tabs = {}   -- one chip per setup, made as needed
  window.add = Chip(window, "+ New", 60, NewSetup)

  -- Everything about the setup in view hangs on one frame, moved down as the rows of setups above it grow.
  local body = CreateFrame("Frame", nil, window)
  body:SetSize(WIDTH, 10)
  window.body = body
  local y = 0
  local function heading(text)
    local label = Text(body, 9, 0.5, 0.5, 0.5)
    label:SetPoint("TOPLEFT", body, "TOPLEFT", PAD, y)
    label:SetText(text)
    y = y - 16
    return label
  end

  heading("NAME")
  window.name = CreateFrame("EditBox", nil, body, "BackdropTemplate")
  window.name:SetPoint("TOPLEFT", body, "TOPLEFT", PAD, y)
  window.name:SetSize(200, ROW - 2)
  window.name:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8" })
  window.name:SetBackdropColor(1, 1, 1, 0.07)
  window.name:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 11, "")
  window.name:SetTextInsets(6, 6, 0, 0)
  window.name:SetAutoFocus(false)
  window.name:SetMaxLetters(24)
  local function keepName(self)
    local setup, text = Current(), self:GetText()
    if setup and type(text) == "string" and text ~= "" and text ~= setup.name then
      setup.name = text
      Changed()
    end
    self:ClearFocus()
  end
  window.name:SetScript("OnEnterPressed", keepName)
  window.name:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  window.name:SetScript("OnEditFocusLost", keepName)
  window.delete = Chip(body, "Delete", 56, function()
    table.remove(Setups(), editing)
    Changed()
  end)
  window.delete:SetPoint("TOPRIGHT", body, "TOPRIGHT", -PAD, y)
  y = y - ROW - 8

  -- The two trinkets: drop an item on a square, or click one of the suggestions. Right-click empties it.
  heading("TRINKETS")
  window.slots = {}
  for index = 1, 2 do
    window.slots[index] = ItemButton(body, 36, function(_, mouseButton)
      local setup = Current()
      if not setup then return end
      local kind, itemID = GetCursorInfo()
      if kind == "item" and type(itemID) == "number" then
        setup["t" .. index] = itemID
        ClearCursor()
      elseif mouseButton == "RightButton" then
        setup["t" .. index] = nil
      end
      Changed()
    end)
    window.slots[index]:SetPoint("TOPLEFT", body, "TOPLEFT", PAD + (index - 1) * 42, y)
  end
  window.slotHint = Text(body, 10, 0.5, 0.5, 0.5)
  window.slotHint:SetPoint("TOPLEFT", body, "TOPLEFT", PAD + 92, y - 4)
  window.slotHint:SetWidth(inner - 92)
  window.slotHint:SetJustifyH("LEFT")
  window.slotHint:SetText("Drop a trinket on a square, or click one below.\nRight-click a square to empty it.")
  y = y - 36 - 10

  -- Your trinkets with a bonus for what this setup is for.
  window.suggestLabel = heading("YOURS WITH A BONUS THERE")
  window.suggestions = {}
  for index = 1, 8 do
    window.suggestions[index] = ItemButton(body, 30, function(self)
      local setup = Current()
      if not (setup and self.itemID) then return end
      if setup.t1 == self.itemID or setup.t2 == self.itemID then return end
      if not setup.t1 then setup.t1 = self.itemID elseif not setup.t2 then setup.t2 = self.itemID else setup.t1 = self.itemID end
      Changed()
    end)
    window.suggestions[index]:SetPoint("TOPLEFT", body, "TOPLEFT", PAD + (index - 1) * 34, y)
  end
  window.noSuggestion = Text(body, 10, 0.5, 0.5, 0.5)
  window.noSuggestion:SetPoint("TOPLEFT", body, "TOPLEFT", PAD, y - 8)
  window.noSuggestion:SetText("Pick what it is for below, and your trinkets with a bonus there show here.")
  y = y - 30 - 10

  local function chips(order, names, field, columns)
    local width = (inner - (columns - 1) * 4) / columns
    local made = {}
    for index, value in ipairs(order) do
      local chip = Chip(body, names[value], width, function()
        local setup = Current()
        if not setup then return end
        setup[field][value] = not setup[field][value] or nil
        Changed()
      end)
      chip:SetPoint("TOPLEFT", body, "TOPLEFT", PAD + ((index - 1) % columns) * (width + 4), y - math.floor((index - 1) / columns) * ROW)
      made[value] = chip
    end
    y = y - math.ceil(#order / columns) * ROW - 8
    return made
  end
  heading("AGAINST")
  window.kinds = chips(KIND_ORDER, ns.KIND_NAMES, "kinds", 4)
  heading("IN")
  window.biomes = chips(BIOME_ORDER, ns.BIOME_NAMES, "biomes", 2)
  window.bossLabel = heading("FOR BOSSES OF")
  -- Which dungeon or raid: the one you are in, or any other from the list this opens.
  window.instance = Chip(body, "", inner, function()
    if instanceList and instanceList:IsShown() then instanceList:Hide() else ShowInstanceList() end
  end)
  window.instance:SetPoint("TOPLEFT", body, "TOPLEFT", PAD, y)
  y = y - ROW - 4
  window.bossTop = y
  window.bossChips = {}
  window.bodyHeight = -y
  window:Hide()
end

function UpdateWindow()
  if not (window and window:IsShown()) then return end
  local list, setup = Setups(), Current()
  local inner = WIDTH - 2 * PAD
  window.title:SetTextColor(ns.Accent()[1], ns.Accent()[2], ns.Accent()[3])
  window.cardChip:SetState(db.card.show)

  -- One chip per setup, three to a row, then "+ New".
  local width = (inner - 8) / 3
  for index, entry in ipairs(list) do
    local chip = window.tabs[index]
    if not chip then
      chip = Chip(window, "", width, function(self)
        editing = self.index
        UpdateWindow()
      end)
      chip:SetPoint("TOPLEFT", window, "TOPLEFT", PAD + ((index - 1) % 3) * (width + 4), -PAD - 52 - math.floor((index - 1) / 3) * ROW)
      window.tabs[index] = chip
    end
    chip.index, chip.label = index, entry.name
    chip:SetState(index == editing)
    chip:Show()
  end
  for index = #list + 1, #window.tabs do window.tabs[index]:Hide() end
  window.add:ClearAllPoints()
  window.add:SetPoint("TOPLEFT", window, "TOPLEFT", PAD + (#list % 3) * (width + 4), -PAD - 52 - math.floor(#list / 3) * ROW)
  local top = PAD + 52 + (math.floor(#list / 3) + 1) * ROW + 10

  window.body:SetShown(setup ~= nil)
  if not setup then
    window:SetSize(WIDTH, top + PAD)
    return
  end
  window.body:ClearAllPoints()
  window.body:SetPoint("TOPLEFT", window, "TOPLEFT", 0, -top)
  if window.name:GetText() ~= setup.name then window.name:SetText(setup.name) end
  window.slots[1]:SetItem(setup.t1)
  window.slots[2]:SetItem(setup.t2)
  for kind, chip in pairs(window.kinds) do chip:SetState(setup.kinds[kind]) end
  for biome, chip in pairs(window.biomes) do chip:SetState(setup.biomes[biome]) end

  -- Suggestions: for the kinds and biomes ticked, and for the kinds of the bosses assigned.
  local kinds, biomes = {}, {}
  for kind in pairs(setup.kinds) do kinds[kind] = true end
  for biome in pairs(setup.biomes) do biomes[biome] = true end
  for bossKey in pairs(setup.bosses) do
    for kind in pairs(ns.Effective("bosses", bossKey, "kinds")) do kinds[kind] = true end
  end
  local found = Suggest(kinds, biomes)
  for index, button in ipairs(window.suggestions) do
    button:SetItem(found[index])
    button:SetShown(found[index] ~= nil)
    button:SetAlpha((found[index] == setup.t1 or found[index] == setup.t2) and 0.35 or 1)
  end
  window.noSuggestion:SetShown(#found == 0)
  window.noSuggestion:SetText((next(kinds) or next(biomes)) and "None of your trinkets has a bonus there."
    or "Pick what it is for below, and your trinkets with a bonus there show here.")

  -- The bosses of the dungeon or raid in view: a click assigns this setup to one.
  local instance, bosses = ViewedInstance()
  window.instance.label = instance and (instance .. "   (click for another)") or "Pick a dungeon or raid"
  window.instance:SetState(false)
  bosses = bosses or {}
  local half = (inner - 4) / 2
  for index, entry in ipairs(bosses) do
    local chip = window.bossChips[index]
    if not chip then
      chip = Chip(window.body, "", half, function(self)
        local current = Current()
        if not current then return end
        current.bosses[self.bossKey] = not current.bosses[self.bossKey] or nil
        Changed()
      end)
      chip:SetPoint("TOPLEFT", window.body, "TOPLEFT", PAD + ((index - 1) % 2) * (half + 4), window.bossTop - math.floor((index - 1) / 2) * ROW)
      window.bossChips[index] = chip
    end
    chip.bossKey, chip.label = entry.key, entry.name
    chip:SetState(setup.bosses[entry.key])
    chip:Show()
  end
  for index = #bosses + 1, #window.bossChips do window.bossChips[index]:Hide() end
  window:SetSize(WIDTH, top + window.bodyHeight + math.ceil(#bosses / 2) * ROW + PAD)
end

function ns.ToggleSetups()
  if not window then BuildWindow() end
  window:SetShown(not window:IsShown())
  if window:IsShown() and #Setups() == 0 then
    NewSetup()
  else
    UpdateWindow()
  end
end

-------------------------------------------------------------------------------
-- Events
-------------------------------------------------------------------------------
table.insert(ns.listeners, function()
  UpdateCard()
  UpdateWindow()
end)

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(self, event)
  if event == "PLAYER_LOGIN" then
    local saved = ns.DB()
    if type(saved.setups) ~= "table" then saved.setups = {} end
    db = saved.setups
    if type(db.list) ~= "table" then db.list = {} end
    if type(db.card) ~= "table" then db.card = { show = true } end
    for _, setup in ipairs(db.list) do -- a setup saved by an older version, or damaged
      setup.name = type(setup.name) == "string" and setup.name or "Setup"
      for _, field in ipairs({ "bosses", "kinds", "biomes" }) do
        if type(setup[field]) ~= "table" then setup[field] = {} end
      end
    end
    for _, other in ipairs({ "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED", "READY_CHECK", "START_PLAYER_COUNTDOWN",
      "START_TIMER", "BAG_UPDATE_DELAYED" }) do
      pcall(self.RegisterEvent, self, other)
    end
    UpdateCard()
    return
  end
  if event == "READY_CHECK" or event == "START_PLAYER_COUNTDOWN" or event == "START_TIMER" then
    Remind()
    return
  end
  if event == "PLAYER_REGEN_ENABLED" and waiting then ns.Wear(waiting) end
  UpdateCard()
  UpdateWindow()
end)
