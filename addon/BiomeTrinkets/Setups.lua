-- Biome Trinkets: setups, and the card that puts the next one on.
--
-- The marks say which of your items have a bonus. This says what to wear:
--   * A setup is two trinkets with what it is for: kinds of enemy, biomes,
--     bosses tied to it.
--   * The Setups window is a plan for one dungeon or raid: a row a boss, with
--     what it is and what you would wear against it. What is suggested there
--     is saved as setups in one click.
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
local card, window, bossList, instanceList, trinketList, rules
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
-- The biomes are those of where you stand, unless others are given: a dungeon planned from outside it.
function ns.SetupFor(bossKey, biomes)
  local active, kinds = ns.Now()
  biomes = biomes or active
  local bossKinds = bossKey and ns.BossKinds(bossKey) or kinds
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

-- Your trinkets with a bonus against these kinds, in these biomes or in these places (key -> name): those
-- against the kinds first.
local function Suggest(kinds, biomes, where)
  local forKind, forBiome = {}, {}
  for _, itemID in ipairs(OwnedTrinkets()) do
    local itemBiomes, itemPlaces, against = ns.ItemNeeds(itemID)
    local hit
    for _, kind in ipairs(against or {}) do hit = hit or kinds[kind] end
    if hit then
      forKind[#forKind + 1] = itemID
    else
      for _, biome in ipairs(itemBiomes or {}) do hit = hit or biomes[biome] end
      for place in pairs(itemPlaces or {}) do hit = hit or (where or {})[place] end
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

-- What to wear against a boss (with none: against what you fight) in these biomes and places.
--   a setup fits: its two trinkets, and the setup.
--   none does: your trinkets with a bonus there, as a suggestion.
local function PlanFor(bossKey, biomes, where)
  local setup = ns.SetupFor(bossKey, biomes)
  if setup then return { setup.t1, setup.t2 }, setup end
  local _, kinds = ns.Now()
  local found = Suggest(bossKey and ns.BossKinds(bossKey) or kinds, biomes, where)
  if #found > 0 then return { found[1], found[2] } end
end

-- What to wear now: the two trinkets, the name of the setup that says so (none: a suggestion), and the boss
-- it is for.
function ns.Recommend()
  local bossKey, how = ns.NextBoss()
  local items, setup = PlanFor(bossKey, (ns.Now()), ns.Places())
  return items, setup and setup.name, bossKey, how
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
-- A plan for one dungeon or raid, read off the data: a row a boss, with what it is and what you would wear
-- against it. Under the rows your setups. What a setup is for is told in one line; the chips that set its
-- kinds and biomes by hand open at the side, and only when asked for ("Advanced").
local WIDTH, LINE = 500, 20
local NAME_MAX = 24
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
  return list[editing]
end

-- The names of what is in a set, in the order the chips have.
local function Names(set, order, names)
  local out = {}
  for _, value in ipairs(order) do
    if set[value] then out[#out + 1] = names[value] end
  end
  return out
end

-- The dungeon or raid whose bosses the window lists: the one picked there, else the one you are in.
local function ViewedInstance()
  local _, _, here = ns.Instance()
  if here ~= lastInstance then chosenInstance, lastInstance = nil, here end
  local name, bosses, id = ns.Instance(chosenInstance)
  return name, bosses, id
end

-- The biomes and places the plan goes by. For the dungeon you are in: those of where you stand, as the card
-- has it. For another: what its name tells.
local function ViewedPlace(id)
  local _, _, here = ns.Instance()
  if not id or id == here then return (ns.Now()), ns.Places() end
  return ns.InstancePlace(id)
end

local function SamePair(setup, items)
  return (setup.t1 == items[1] and setup.t2 == items[2]) or (setup.t1 == items[2] and setup.t2 == items[1])
end

local function FreeName(name)
  name = name:sub(1, NAME_MAX)
  local taken = {}
  for _, setup in ipairs(Setups()) do taken[setup.name] = true end
  local try, count = name, 1
  while taken[try] do
    count = count + 1
    try = name:sub(1, NAME_MAX - 3) .. " " .. count
  end
  return try
end

-- A setup out of what is suggested against a boss that has none. It is for what its two trinkets have their
-- bonus for there (the boss's kinds, the place's biomes), not for the boss alone: so it serves every boss
-- alike, here and elsewhere. Where no rule can say it, the boss is tied to it.
local function MakeFor(bossKey, biomes, where, instance)
  local items, fits = PlanFor(bossKey, biomes, where)
  if not items or fits then return false end
  for _, setup in ipairs(Setups()) do
    if SamePair(setup, items) then -- these two are a setup already, one its rules keep from this boss
      setup.bosses[bossKey] = true
      return true
    end
  end
  local bossKinds, kinds, inBiomes = ns.BossKinds(bossKey), {}, {}
  for index = 1, 2 do
    local itemBiomes, _, against = ns.ItemNeeds(items[index])
    for _, kind in ipairs(against or {}) do kinds[kind] = bossKinds[kind] end
    for _, biome in ipairs(itemBiomes or {}) do inBiomes[biome] = biomes[biome] end
  end
  local against = Names(kinds, KIND_ORDER, ns.KIND_NAMES)
  local name = #against > 0 and table.concat(against, " + ") or Names(inBiomes, BIOME_ORDER, ns.BIOME_NAMES)[1]
  local setup = NewSetup()
  setup.t1, setup.t2, setup.kinds, setup.biomes = items[1], items[2], kinds, inBiomes
  if not name then -- a bonus for the place itself
    setup.bosses[bossKey] = true
    name = instance or ns.BossName(bossKey) or setup.name
  end
  setup.name = FreeName(name)
  return true
end

-- Every boss in view that goes by a suggestion gets a setup. A second click finds nothing left to do.
local function MakeAll()
  local instance, bosses, id = ViewedInstance()
  local biomes, where = ViewedPlace(id)
  for _, entry in ipairs(bosses or {}) do MakeFor(entry.key, biomes, where, instance) end
  Changed()
end

-- A click on a boss ties the setup in view to it, and no other; again lets go. With no setup yet, one is made
-- out of what is suggested against that boss.
local function Tie(bossKey)
  local setup = Current()
  if not setup then
    local instance, _, id = ViewedInstance()
    local biomes, where = ViewedPlace(id)
    if not MakeFor(bossKey, biomes, where, instance) then NewSetup().bosses[bossKey] = true end
    Changed()
    return
  end
  local tied = setup.bosses[bossKey]
  for _, other in ipairs(Setups()) do other.bosses[bossKey] = nil end
  if not tied then setup.bosses[bossKey] = true end
  Changed()
end

-- A trinket into a square of the setup in view. One that is in the other square changes places with it.
local function Put(slot, itemID)
  local setup = Current()
  if not setup then return end
  local _, _, _, where = C_Item.GetItemInfoInstant(itemID)
  if Plain(where) ~= "INVTYPE_TRINKET" then
    print(ns.TITLE .. "a setup holds trinkets only")
    return
  end
  local mine, other = "t" .. slot, "t" .. (3 - slot)
  if setup[other] == itemID then setup[other] = setup[mine] end
  setup[mine] = itemID
end

-- What a setup is for, in a line.
local function WhatFor(setup)
  local parts = {}
  local against = Names(setup.kinds, KIND_ORDER, ns.KIND_NAMES)
  local inBiomes = Names(setup.biomes, BIOME_ORDER, ns.BIOME_NAMES)
  if #against > 0 then parts[#parts + 1] = "against " .. table.concat(against, ", ") end
  if #inBiomes > 0 then parts[#parts + 1] = "in " .. table.concat(inBiomes, ", ") end
  local tied = 0
  for _ in pairs(setup.bosses) do tied = tied + 1 end
  if tied > 0 then parts[#parts + 1] = "tied to " .. tied .. (tied == 1 and " boss" or " bosses") end
  if #parts == 0 then return "For nothing yet: click a boss above" end
  return (table.concat(parts, ", "):gsub("^%l", string.upper))
end

-- Every dungeon and raid, to pick one from: a plan can be made from anywhere.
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
  instanceList:SetPoint("TOPLEFT", window.instance, "BOTTOMLEFT", 0, -4)
  instanceList:Show()
end

-- Your trinkets, to fill a square from: those with a bonus in the dungeon in view first, the rest dimmed.
local function ShowTrinketList(slot)
  if not trinketList then
    trinketList = CreateFrame("Frame", "BiomeTrinketsTrinketList", UIParent, "BackdropTemplate")
    trinketList:SetFrameStrata("FULLSCREEN_DIALOG")
    trinketList:SetClampedToScreen(true)
    Backdrop(trinketList)
    trinketList.buttons = {}
    UISpecialFrames = UISpecialFrames or {}
    table.insert(UISpecialFrames, "BiomeTrinketsTrinketList")
  end
  local _, bosses, id = ViewedInstance()
  local biomes, where = ViewedPlace(id)
  local _, kinds = ns.Now()
  if bosses then
    kinds = {}
    for _, entry in ipairs(bosses) do
      for kind in pairs(ns.BossKinds(entry.key)) do kinds[kind] = true end
    end
  end
  local order, listed = Suggest(kinds, biomes, where), {}
  local good = #order
  for _, itemID in ipairs(order) do listed[itemID] = true end
  for _, itemID in ipairs(OwnedTrinkets()) do
    if not listed[itemID] then order[#order + 1] = itemID end
  end
  if #order == 0 then
    print(ns.TITLE .. "you wear and carry no trinket")
    return
  end
  local size, columns = 30, 6
  trinketList.slot = slot
  for index, itemID in ipairs(order) do
    local button = trinketList.buttons[index]
    if not button then
      button = ItemButton(trinketList, size, function(self)
        Put(trinketList.slot, self.itemID)
        trinketList:Hide()
        Changed()
      end)
      button:SetPoint("TOPLEFT", trinketList, "TOPLEFT", PAD + ((index - 1) % columns) * (size + 4),
        -PAD - math.floor((index - 1) / columns) * (size + 4))
      trinketList.buttons[index] = button
    end
    button:SetItem(itemID)
    button:SetAlpha(index <= good and 1 or 0.4)
    button:Show()
  end
  for index = #order + 1, #trinketList.buttons do trinketList.buttons[index]:Hide() end
  trinketList:SetSize(2 * PAD + math.min(#order, columns) * (size + 4) - 4,
    2 * PAD + math.ceil(#order / columns) * (size + 4) - 4)
  trinketList:ClearAllPoints()
  trinketList:SetPoint("TOPLEFT", window.slots[slot], "BOTTOMLEFT", 0, -4)
  trinketList:Show()
end

-- Advanced: the kinds and biomes of the setup in view, set by hand. At the window's side, out of the way.
local function BuildRules()
  local width = 340
  local inner = width - 2 * PAD
  rules = CreateFrame("Frame", nil, window, "BackdropTemplate")
  rules:SetPoint("TOPLEFT", window, "TOPRIGHT", 4, 0)
  rules:EnableMouse(true)
  Backdrop(rules)
  local y = -PAD
  local function heading(text)
    local label = Text(rules, 9, 0.5, 0.5, 0.5)
    label:SetPoint("TOPLEFT", rules, "TOPLEFT", PAD, y)
    label:SetText(text)
    y = y - 16
    return label
  end
  local function chips(order, names, field, columns)
    local each = (inner - (columns - 1) * 4) / columns
    local made = {}
    for index, value in ipairs(order) do
      local chip = Chip(rules, names[value], each, function()
        local setup = Current()
        if not setup then return end
        setup[field][value] = not setup[field][value] or nil
        Changed()
      end)
      chip:SetPoint("TOPLEFT", rules, "TOPLEFT", PAD + ((index - 1) % columns) * (each + 4),
        y - math.floor((index - 1) / columns) * ROW)
      made[value] = chip
    end
    y = y - math.ceil(#order / columns) * ROW - 8
    return made
  end
  rules.title = heading("")
  local help = Text(rules, 10, 0.5, 0.5, 0.5)
  help:SetPoint("TOPLEFT", rules, "TOPLEFT", PAD, y)
  help:SetWidth(inner)
  help:SetJustifyH("LEFT")
  help:SetText("Lit: the setup is for a boss of that kind, or in that biome.\nKinds and biomes both lit: both must fit.")
  y = y - 34
  heading("AGAINST")
  window.kinds = chips(KIND_ORDER, ns.KIND_NAMES, "kinds", 4)
  heading("IN")
  window.biomes = chips(BIOME_ORDER, ns.BIOME_NAMES, "biomes", 2)
  rules:SetSize(width, -y + PAD - 8)
  window.rules = rules
end

-- A boss's row: its name, what it is, the two trinkets you would wear and what says so.
local function BuildRow(index)
  local inner = WIDTH - 2 * PAD
  local row = CreateFrame("Button", nil, window)
  row:SetSize(inner, LINE)
  row:SetPoint("TOPLEFT", window, "TOPLEFT", PAD, -window.rowsTop - (index - 1) * LINE)
  row.fill = row:CreateTexture(nil, "BACKGROUND")
  row.fill:SetAllPoints(row)
  row.fill:SetColorTexture(1, 1, 1, 0.07)
  row.bar = row:CreateTexture(nil, "ARTWORK")
  row.bar:SetPoint("TOPLEFT", row, "TOPLEFT", 0, -1)
  row.bar:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 1)
  row.bar:SetWidth(2)
  local hover = row:CreateTexture(nil, "HIGHLIGHT")
  hover:SetAllPoints(row)
  hover:SetColorTexture(1, 1, 1, 0.05)
  local function column(size, x, width)
    local text = Text(row, size)
    text:SetPoint("LEFT", row, "LEFT", x, 0)
    text:SetWidth(width)
    text:SetJustifyH("LEFT")
    text:SetWordWrap(false)
    return text
  end
  row.name = column(11, 8, 164)
  row.kind = column(10, 178, 112)
  row.items = {}
  for slot = 1, 2 do
    row.items[slot] = ItemButton(row, 16, function() Tie(row.bossKey) end)
    row.items[slot]:SetPoint("LEFT", row, "LEFT", 294 + (slot - 1) * 18, 0)
  end
  row.wears = column(10, 336, inner - 336)
  row:SetScript("OnClick", function(self) Tie(self.bossKey) end)
  window.rows[index] = row
  return row
end

local function BuildWindow()
  window = CreateFrame("Frame", "BiomeTrinketsSetups", UIParent, "BackdropTemplate")
  window:SetFrameStrata("DIALOG")
  window:SetClampedToScreen(true)
  window:SetPoint("TOP", UIParent, "TOP", -60, -70) -- held by its top: a longer list of bosses grows it downwards
  Backdrop(window)
  window:EnableMouse(true)
  window:SetMovable(true)
  window:RegisterForDrag("LeftButton")
  window:SetScript("OnDragStart", window.StartMoving)
  window:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local left, top = self.GetLeft and self:GetLeft(), self.GetTop and self:GetTop()
    if left and top then -- the game holds a dragged frame by whichever corner is nearest: back to the top
      self:ClearAllPoints()
      self:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
    end
  end)
  UISpecialFrames = UISpecialFrames or {}
  table.insert(UISpecialFrames, "BiomeTrinketsSetups")
  window:SetScript("OnHide", function()
    if instanceList then instanceList:Hide() end
    if trinketList then trinketList:Hide() end
  end)
  local inner = WIDTH - 2 * PAD
  local function label(parent, text, x, y)
    local made = Text(parent, 9, 0.5, 0.5, 0.5)
    made:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    made:SetText(text)
    return made
  end

  window.title = Text(window, 13)
  window.title:SetPoint("TOPLEFT", window, "TOPLEFT", PAD, -PAD)
  window.title:SetText("Setups")
  local close = Chip(window, "x", 20, function() window:Hide() end)
  close:SetPoint("TOPRIGHT", window, "TOPRIGHT", -PAD + 4, -PAD + 3)
  window.cardChip = Chip(window, "Card", 44, function() ns.ToggleCard() end)
  window.cardChip:SetPoint("RIGHT", close, "LEFT", -4, 0)

  -- Which dungeon or raid: the one you are in, or any other from the list this opens. Beside it, its biomes.
  window.instance = Chip(window, "", 200, function()
    if instanceList and instanceList:IsShown() then instanceList:Hide() else ShowInstanceList() end
  end)
  window.instance:SetPoint("TOPLEFT", window, "TOPLEFT", PAD, -PAD - 24)
  window.place = Text(window, 10, 0.5, 0.5, 0.5)
  window.place:SetPoint("LEFT", window.instance, "RIGHT", 8, 0)
  window.place:SetWidth(inner - 208)
  window.place:SetJustifyH("LEFT")
  window.place:SetWordWrap(false)

  window.heads = { label(window, "BOSS", PAD + 8, -PAD - 52), label(window, "IS", PAD + 178, -PAD - 52),
    label(window, "YOU WOULD WEAR", PAD + 294, -PAD - 52) }
  window.none = Text(window, 10, 0.5, 0.5, 0.5)
  window.none:SetPoint("TOPLEFT", window, "TOPLEFT", PAD, -PAD - 52)
  window.none:SetText("Pick a dungeon or raid: its bosses show here, each with what you own against it.")
  window.rowsTop = PAD + 66
  window.rows = {}
  window.make = Chip(window, "", 220, MakeAll)

  -- Your setups, and the one in view. The frame hangs under the rows, wherever those end.
  local editor = CreateFrame("Frame", nil, window)
  editor:SetSize(WIDTH, 10)
  window.editor = editor
  label(editor, "YOUR SETUPS", PAD, 0)
  window.tabs = {} -- one chip per setup, made as needed
  window.add = Chip(editor, "+ New", 60, function()
    NewSetup()
    Changed()
  end)
  window.empty = Text(editor, 10, 0.5, 0.5, 0.5)
  window.empty:SetWidth(inner)
  window.empty:SetJustifyH("LEFT")
  window.empty:SetText("None yet: against each boss you get your trinkets with a bonus there.\nA setup is your own pick instead.")

  local body = CreateFrame("Frame", nil, editor)
  body:SetSize(WIDTH, 10)
  window.body = body
  -- The two trinkets: a click opens your trinkets, an item dropped on a square goes in, a right-click empties it.
  window.slots = {}
  for index = 1, 2 do
    window.slots[index] = ItemButton(body, 30, function(_, mouseButton)
      if not Current() then return end
      local kind, itemID = GetCursorInfo()
      if kind == "item" and type(itemID) == "number" then
        Put(index, itemID)
        ClearCursor()
      elseif mouseButton == "RightButton" then
        Current()["t" .. index] = nil
      elseif trinketList and trinketList:IsShown() and trinketList.slot == index then
        trinketList:Hide()
        return
      else
        ShowTrinketList(index)
        return
      end
      Changed()
    end)
    window.slots[index]:SetPoint("TOPLEFT", body, "TOPLEFT", PAD + (index - 1) * 34, 0)
  end
  window.name = CreateFrame("EditBox", nil, body, "BackdropTemplate")
  window.name:SetPoint("TOPLEFT", body, "TOPLEFT", PAD + 74, 0)
  window.name:SetSize(180, ROW - 4)
  window.name:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8" })
  window.name:SetBackdropColor(1, 1, 1, 0.07)
  window.name:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 11, "")
  window.name:SetTextInsets(6, 6, 0, 0)
  window.name:SetAutoFocus(false)
  window.name:SetMaxLetters(NAME_MAX)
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
  window.delete = Chip(body, "Delete", 52, function()
    table.remove(Setups(), editing)
    Changed()
  end)
  window.delete:SetPoint("TOPRIGHT", body, "TOPRIGHT", -PAD, 0)
  window.advanced = Chip(body, "Advanced", 68, function()
    db.advanced = not db.advanced or nil
    UpdateWindow()
  end)
  window.advanced:SetPoint("RIGHT", window.delete, "LEFT", -4, 0)
  window.what = Text(body, 10, 0.7, 0.7, 0.7)
  window.what:SetPoint("TOPLEFT", body, "TOPLEFT", PAD + 74, -ROW)
  window.what:SetWidth(inner - 74)
  window.what:SetJustifyH("LEFT")
  window.what:SetWordWrap(false)
  local hint = Text(body, 10, 0.5, 0.5, 0.5)
  hint:SetPoint("TOPLEFT", body, "TOPLEFT", PAD, -40)
  hint:SetWidth(inner)
  hint:SetJustifyH("LEFT")
  hint:SetText("Click a square to pick a trinket, right-click to empty it.\nClick a boss to tie this setup to it (*): then it is worn there whatever the boss is.")
  window.bodyHeight = 40 + 26

  BuildRules()
  window:Hide()
end

function UpdateWindow()
  if not (window and window:IsShown()) then return end
  local list, setup = Setups(), Current()
  local inner = WIDTH - 2 * PAD
  local accent = ns.Accent()
  window.title:SetTextColor(accent[1], accent[2], accent[3])
  window.cardChip:SetState(db.card.show)

  -- The dungeon or raid in view, and a row for each of its bosses.
  local instance, bosses, id = ViewedInstance()
  local biomes, where = ViewedPlace(id)
  window.instance.label = instance and (instance .. "   (change)") or "Pick a dungeon or raid"
  window.instance:SetState(false)
  window.place:SetText(instance and table.concat(Names(biomes, BIOME_ORDER, ns.BIOME_NAMES), ", ") or "")
  for _, head in ipairs(window.heads) do head:SetShown(instance ~= nil) end
  window.none:SetShown(instance == nil)
  bosses = bosses or {}
  local suggested = 0
  for index, entry in ipairs(bosses) do
    local row = window.rows[index] or BuildRow(index)
    local items, used = PlanFor(entry.key, biomes, where)
    local kinds = Names(ns.BossKinds(entry.key), KIND_ORDER, ns.KIND_NAMES)
    row.bossKey = entry.key
    row.name:SetText(entry.name)
    row.kind:SetText(#kinds > 0 and table.concat(kinds, ", ") or "?")
    row.kind:SetTextColor(0.6, 0.6, 0.6)
    for slot = 1, 2 do
      row.items[slot]:SetItem(items and items[slot] or nil)
      row.items[slot]:SetShown(items ~= nil and items[slot] ~= nil)
    end
    if used then -- a setup of yours: lit when it is the one in view, starred when tied to this boss
      row.wears:SetText(used.name .. (used.bosses[entry.key] and " *" or ""))
      if used == setup then row.wears:SetTextColor(accent[1], accent[2], accent[3]) else row.wears:SetTextColor(0.85, 0.85, 0.85) end
    elseif items then
      suggested = suggested + 1
      row.wears:SetText("suggested")
      row.wears:SetTextColor(0.5, 0.5, 0.5)
    else
      row.wears:SetText("-")
      row.wears:SetTextColor(0.3, 0.3, 0.3)
    end
    row.fill:SetShown(used ~= nil and used == setup)
    row.bar:SetColorTexture(accent[1], accent[2], accent[3], 1)
    row.bar:SetShown(setup ~= nil and setup.bosses[entry.key] == true)
    row:SetAlpha(entry.dead and 0.35 or 1)
    row:Show()
  end
  for index = #bosses + 1, #window.rows do window.rows[index]:Hide() end
  local y = window.rowsTop + #bosses * LINE + (instance and 6 or 4)

  -- One click turns what is suggested into setups; gone when nothing is.
  window.make:SetShown(suggested > 0)
  if suggested > 0 then
    window.make.label = "Save the suggested as setups (" .. suggested .. ")"
    window.make:SetState(false)
    window.make:ClearAllPoints()
    window.make:SetPoint("TOPLEFT", window, "TOPLEFT", PAD, -y)
    y = y + ROW
  end
  y = y + 10

  -- Your setups: a chip each, four to a row, then "+ New".
  window.editor:ClearAllPoints()
  window.editor:SetPoint("TOPLEFT", window, "TOPLEFT", 0, -y)
  local width = (inner - 12) / 4
  local function place(chip, index)
    chip:ClearAllPoints()
    chip:SetPoint("TOPLEFT", window.editor, "TOPLEFT", PAD + ((index - 1) % 4) * (width + 4), -16 - math.floor((index - 1) / 4) * ROW)
  end
  for index, entry in ipairs(list) do
    local chip = window.tabs[index]
    if not chip then
      chip = Chip(window.editor, "", width, function(self)
        editing = self.index
        if trinketList then trinketList:Hide() end
        UpdateWindow()
      end)
      place(chip, index)
      window.tabs[index] = chip
    end
    chip.index, chip.label = index, entry.name
    chip:SetState(index == editing)
    chip:Show()
  end
  for index = #list + 1, #window.tabs do window.tabs[index]:Hide() end
  place(window.add, #list + 1)
  local height = 16 + (math.floor(#list / 4) + 1) * ROW + 6

  window.body:SetShown(setup ~= nil)
  window.empty:SetShown(setup == nil)
  rules:SetShown(setup ~= nil and db.advanced == true)
  if trinketList and not setup then trinketList:Hide() end
  if setup then
    window.body:ClearAllPoints()
    window.body:SetPoint("TOPLEFT", window.editor, "TOPLEFT", 0, -height)
    if window.name:GetText() ~= setup.name then window.name:SetText(setup.name) end
    window.slots[1]:SetItem(setup.t1)
    window.slots[2]:SetItem(setup.t2)
    window.what:SetText(WhatFor(setup))
    window.advanced:SetState(db.advanced)
    rules.title:SetText("WHAT " .. setup.name:upper() .. " IS FOR")
    for kind, chip in pairs(window.kinds) do chip:SetState(setup.kinds[kind]) end
    for biome, chip in pairs(window.biomes) do chip:SetState(setup.biomes[biome]) end
    height = height + window.bodyHeight
  else
    window.empty:ClearAllPoints()
    window.empty:SetPoint("TOPLEFT", window.editor, "TOPLEFT", PAD, -height)
    height = height + 26
  end
  window:SetSize(WIDTH, y + height + PAD)
end

function ns.ToggleSetups()
  if not window then BuildWindow() end
  window:SetShown(not window:IsShown())
  UpdateWindow()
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
