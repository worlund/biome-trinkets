-- Biome Trinkets: setups, and the card that puts the next one on.
--
-- The marks say which of your items have a bonus. This says what to wear:
--   * A setup is two trinkets with what it is for: kinds of enemy, biomes,
--     bosses tied to it.
--   * The Plan page of the window is for one dungeon or raid: a row a boss,
--     with what it is and what you would wear against it. What is suggested
--     there is saved as setups in one click. Under it every trinket you own,
--     lit where it has a bonus for what is picked.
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
local card, window, bossList, instanceList, rules
local chosenInstance -- the dungeon or raid picked on the Plan page; nothing: the one you are in
local lastInstance   -- the one you were in when that was picked: walking in or out lets go of the pick
local editing = 1 -- which setup the Plan page shows
local waiting     -- { item, item }: asked for in combat, put on when it ends

local function Plain(value)
  if issecretvalue and issecretvalue(value) then return nil end
  return value
end

-------------------------------------------------------------------------------
-- Setups
-------------------------------------------------------------------------------
-- { name, t1, t2, bosses = { boss key = true }, kinds = { kind = true }, biomes = { biome = true }, manual }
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

-- What a setup is for: the kinds and biomes lit on it, by hand or by saving a suggestion. With none lit, and
-- not emptied by hand (`manual`), it is for what its own trinkets have a bonus for: against their kinds, in
-- their biomes. The third value says which: true for the trinkets'.
local function Rules(setup)
  if setup.manual or Any(setup.kinds) or Any(setup.biomes) then return setup.kinds, setup.biomes, false end
  local kinds, biomes = {}, {}
  for slot = 1, 2 do
    local itemBiomes, _, against = ns.ItemNeeds(setup["t" .. slot])
    for _, kind in ipairs(against or {}) do kinds[kind] = true end
    for _, biome in ipairs(itemBiomes or {}) do biomes[biome] = true end
  end
  return kinds, biomes, true
end

-- How well a setup fits a boss (its key and kinds) in the biomes of where you are. Nothing if it does not.
--   4: the boss is assigned to it.   3: its kinds and its biomes both fit.
--   2: its kinds fit.                1: its biomes fit.
local function Fit(setup, bossKey, bossKinds, biomes)
  if bossKey and setup.bosses[bossKey] then return 4 end
  local kinds, inBiomes = Rules(setup)
  local hasKinds, hasBiomes = Any(kinds), Any(inBiomes)
  local kindsFit, biomesFit = Overlap(kinds, bossKinds), Overlap(inBiomes, biomes)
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

-- An item's bonus against these kinds, in these biomes or in these places (key -> name): 2 for a kind, 1 for
-- a biome or a place, nothing for none.
local function Bonus(itemID, kinds, biomes, where)
  local itemBiomes, itemPlaces, against = ns.ItemNeeds(itemID)
  for _, kind in ipairs(against or {}) do
    if kinds[kind] then return 2 end
  end
  for _, biome in ipairs(itemBiomes or {}) do
    if biomes[biome] then return 1 end
  end
  for place in pairs(itemPlaces or {}) do
    if (where or {})[place] then return 1 end
  end
end

-- Your trinkets with a bonus there: those against the kinds first.
local function Suggest(kinds, biomes, where)
  local forKind, forPlace = {}, {}
  for _, itemID in ipairs(OwnedTrinkets()) do
    local bonus = Bonus(itemID, kinds, biomes, where)
    if bonus == 2 then forKind[#forKind + 1] = itemID elseif bonus then forPlace[#forPlace + 1] = itemID end
  end
  for _, itemID in ipairs(forPlace) do forKind[#forKind + 1] = itemID end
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
      C_Item.EquipItemByName(itemID, table.remove(free, 1)) -- in C_Item: this client has no global of that name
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
  button.edge = button:CreateTexture(nil, "BACKGROUND", nil, -1) -- under the picture, a line wider: a frame
  button.edge:SetAllPoints(button)
  button.edge:Hide()
  function button:SetEdge(on)
    local color = ns.Accent()
    self.edge:SetColorTexture(color[1], color[2], color[3], 1)
    self.edge:SetShown(on and true or false)
  end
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

local UpdateCard

local function Changed()
  ns.Refresh() -- the marks, the window with its pages, and through the listeners the card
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

-- Where the card is: where you dragged it, else beside the middle of the screen. Not under your character:
-- that is where bars and timers of other addons sit, and the card was lost among them (seen in game).
local function PlaceCard()
  card:ClearAllPoints()
  card:SetPoint(db.card.point or "CENTER", UIParent, db.card.relPoint or "CENTER", db.card.x or 280, db.card.y or -20)
end

-- Forgets where the card was dragged to: for one lost off screen or under something.
function ns.ResetCard()
  db.card.point, db.card.relPoint, db.card.x, db.card.y = nil, nil, nil, nil
  if card then PlaceCard() end
  print(ns.TITLE .. "the card is back at its first place, right of the middle of the screen")
end

local function BuildCard()
  card = CreateFrame("Frame", "BiomeTrinketsCard", UIParent, "BackdropTemplate")
  card:SetSize(236, 74)
  card:SetFrameStrata("HIGH") -- over action bars and other addons' frames: it is there to be seen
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
  PlaceCard()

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
  card.gear = Chip(card, "Plan", 36, function() ns.Open("plan", true) end)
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
-- The Plan page
-------------------------------------------------------------------------------
-- A page of the window (Options.lua), for one dungeon or raid, read off the data:
--   * a row a boss: what it is, and what you would wear against it. A click picks the boss.
--   * your setups, and the one in view: its two trinkets, its name, what it is for in a line.
--   * every trinket you wear or carry. Lit: a bonus for what is picked (the boss; else what the setup in
--     view is for; else anywhere in the dungeon). A click puts one in the setup, or takes it out.
-- A setup is for what its trinkets have a bonus for. The chips that say otherwise, kind by kind and biome by
-- biome, open at the side, only when asked for ("Advanced").
local WIDTH, LINE = ns.UI.WIDTH, 20
local PAD = ns.UI.PAD -- the page's gutter is the window's; the card above keeps its own
local NAME_MAX = 24
local TRAY, TRAY_ROW, TRAY_MAX = 28, 14, 42 -- a trinket in the tray: its size, how many to a row, how many at most
local KIND_ORDER = ns.UI.KIND_ORDER
local chosenBoss -- the boss picked on the page
local armed = 1  -- the square the next trinket goes in when both are taken

local function Redraw()
  ns.UI.Update()
end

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

-- The dungeon or raid whose bosses the page lists: the one picked there, else the one you are in.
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

-- A boss tied to a setup, and so to no other.
local function TieTo(setup, bossKey)
  for _, other in ipairs(Setups()) do other.bosses[bossKey] = nil end
  setup.bosses[bossKey] = true
end

-- The setup in view and the boss picked: tied, or let go again.
local function Tie()
  local setup = Current()
  if not (setup and chosenBoss) then return end
  if setup.bosses[chosenBoss] then setup.bosses[chosenBoss] = nil else TieTo(setup, chosenBoss) end
  Changed()
end

-- A new setup, in view. With a boss picked it is for that boss.
local function StartSetup()
  local setup = NewSetup()
  if chosenBoss then
    TieTo(setup, chosenBoss)
    setup.manual = true -- for that boss alone
  end
  return setup
end

-- A click on a boss picks it; again lets go. The setup it goes by comes into view.
local function Pick(bossKey)
  chosenBoss = bossKey ~= chosenBoss and bossKey or nil
  if chosenBoss then
    local _, _, id = ViewedInstance()
    local used = ns.SetupFor(chosenBoss, (ViewedPlace(id)))
    for index, setup in ipairs(Setups()) do
      if setup == used then editing = index end
    end
  end
  Redraw()
end

-- A trinket dropped on a square of the setup in view. One that is in the other square changes places with it.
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

-- A click on one of your trinkets: out of the setup in view if it is in it; else into its first empty square,
-- and with none empty into the square that is marked. With no setup yet, one is started.
local function Take(itemID)
  local setup = Current() or StartSetup()
  if setup.t1 == itemID then
    setup.t1 = nil
  elseif setup.t2 == itemID then
    setup.t2 = nil
  else
    setup["t" .. ((not setup.t1 and 1) or (not setup.t2 and 2) or armed)] = itemID
  end
  Changed()
end

-- What a setup is for, in a line.
local function WhatFor(setup)
  local parts = {}
  local kinds, biomes, theirs = Rules(setup)
  local against = Names(kinds, KIND_ORDER, ns.KIND_NAMES)
  local inBiomes = Names(biomes, BIOME_ORDER, ns.BIOME_NAMES)
  if #against > 0 then parts[#parts + 1] = "against " .. table.concat(against, ", ") end
  if #inBiomes > 0 then parts[#parts + 1] = "in " .. table.concat(inBiomes, ", ") end
  if theirs and #parts > 0 then parts[#parts] = parts[#parts] .. " (from its trinkets)" end
  local tied = 0
  for _ in pairs(setup.bosses) do tied = tied + 1 end
  if tied > 0 then parts[#parts + 1] = "tied to " .. tied .. (tied == 1 and " boss" or " bosses") end
  if #parts == 0 then
    return (setup.t1 or setup.t2) and "For nothing yet: tie it to a boss, or say what for under Advanced"
      or "For nothing yet: click a trinket below"
  end
  return (table.concat(parts, ", "):gsub("^%l", string.upper))
end

-- What your trinkets are lit for, and how to say it: the boss picked; else what the setup in view is for;
-- else anywhere in the dungeon in view; else where you are.
local function Focus(setup, instance, bosses, biomes, where)
  if chosenBoss then
    return ns.BossKinds(chosenBoss), biomes, where, "against " .. (ns.BossName(chosenBoss) or "this boss")
  end
  local own, inBiomes = {}, {}
  if setup then own, inBiomes = Rules(setup) end
  if setup and (Any(own) or Any(inBiomes) or Any(setup.bosses)) then
    local kinds = {}
    for kind in pairs(own) do kinds[kind] = true end
    for bossKey in pairs(setup.bosses) do
      for kind in pairs(ns.BossKinds(bossKey)) do kinds[kind] = true end
    end
    return kinds, inBiomes, {}, "for what " .. setup.name .. " is for"
  end
  if bosses then
    local kinds = {}
    for _, entry in ipairs(bosses) do
      for kind in pairs(ns.BossKinds(entry.key)) do kinds[kind] = true end
    end
    return kinds, biomes, where, "somewhere in " .. instance
  end
  local _, kinds = ns.Now()
  return kinds, biomes, where, "where you are"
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
        Redraw()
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

-- From here on a setup is for what its chips say, not for what its trinkets have a bonus for. The chips
-- start as they were lit.
local function Freeze(setup)
  local kinds, biomes, theirs = Rules(setup)
  if theirs then setup.kinds, setup.biomes = kinds, biomes end
  setup.manual = true
end

-- Advanced: the kinds and biomes of the setup in view, set by hand. At the window's side, out of the way.
local function BuildRules(shell)
  local width = 340
  local inner = width - 2 * PAD
  rules = CreateFrame("Frame", nil, window, "BackdropTemplate")
  rules:SetPoint("TOPLEFT", shell, "TOPRIGHT", 4, 0)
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
        Freeze(setup)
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
  -- Lit: the chips below follow the setup's trinkets. A click hands them to you, or takes them back.
  window.follow = Chip(rules, "What its trinkets have a bonus for", inner, function()
    local setup = Current()
    if not setup then return end
    local _, _, theirs = Rules(setup)
    if theirs then Freeze(setup) else setup.kinds, setup.biomes, setup.manual = {}, {}, nil end
    Changed()
  end)
  window.follow:SetPoint("TOPLEFT", rules, "TOPLEFT", PAD, y)
  y = y - ROW - 8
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
  row.fill = row:CreateTexture(nil, "BACKGROUND") -- lit: the setup in view is what this boss goes by
  row.fill:SetAllPoints(row)
  row.fill:SetColorTexture(1, 1, 1, 0.05)
  row.picked = row:CreateTexture(nil, "BORDER") -- lit: this boss is the one picked
  row.picked:SetAllPoints(row)
  row.picked:SetColorTexture(1, 1, 1, 0.1)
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
  -- Where the data does not say what the boss is: a "?" to click, which opens the Mappings page on it.
  row.fix = Chip(row, "?", 22, function() ns.EditBoss(row.bossKey) end)
  row.fix:SetPoint("LEFT", row, "LEFT", 178, 0)
  row.items = {}
  for slot = 1, 2 do
    row.items[slot] = ItemButton(row, 16, function() Pick(row.bossKey) end)
    row.items[slot]:SetPoint("LEFT", row, "LEFT", 294 + (slot - 1) * 18, 0)
  end
  row.wears = column(10, 336, inner - 336)
  -- A right-click on any boss: the same, to correct what the data says.
  row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  row:SetScript("OnClick", function(self, mouseButton)
    if mouseButton == "RightButton" then ns.EditBoss(self.bossKey) else Pick(self.bossKey) end
  end)
  window.rows[index] = row
  return row
end

-- One of your trinkets in the tray.
local function BuildTrinket(index)
  local button = ItemButton(window.tray, TRAY, function(self) Take(self.itemID) end)
  button:SetPoint("TOPLEFT", window.tray, "TOPLEFT", PAD + ((index - 1) % TRAY_ROW) * (TRAY + 4),
    -18 - math.floor((index - 1) / TRAY_ROW) * (TRAY + 4))
  button.dot = button:CreateTexture(nil, "OVERLAY") -- in the setup in view
  button.dot:SetSize(7, 7)
  button.dot:SetPoint("TOPRIGHT", button, "TOPRIGHT", 0, 0)
  window.trinkets[index] = button
  return button
end

-- Called by the window when it is built: the page's frame, to hang under its title.
function ns.BuildPlan(shell, head)
  window = CreateFrame("Frame", "BiomeTrinketsSetups", shell)
  window:SetPoint("TOPLEFT", shell, "TOPLEFT", 0, -head)
  window:SetSize(WIDTH, 10)
  window:SetScript("OnHide", function()
    if instanceList then instanceList:Hide() end
  end)
  local inner = WIDTH - 2 * PAD
  local function label(parent, text, x, y)
    local made = Text(parent, 9, 0.5, 0.5, 0.5)
    made:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    made:SetText(text)
    return made
  end

  -- Which dungeon or raid: the one you are in, or any other from the list this opens. Beside it, its biomes.
  window.instance = Chip(window, "", 200, function()
    if instanceList and instanceList:IsShown() then instanceList:Hide() else ShowInstanceList() end
  end)
  window.instance:SetPoint("TOPLEFT", window, "TOPLEFT", PAD, 0)
  window.place = Text(window, 10, 0.5, 0.5, 0.5)
  window.place:SetPoint("LEFT", window.instance, "RIGHT", 8, 0)
  window.place:SetWidth(inner - 208)
  window.place:SetJustifyH("LEFT")
  window.place:SetWordWrap(false)

  window.heads = { label(window, "BOSS", PAD + 8, -28), label(window, "IS", PAD + 178, -28),
    label(window, "YOU WOULD WEAR", PAD + 294, -28) }
  window.none = Text(window, 10, 0.5, 0.5, 0.5)
  window.none:SetPoint("TOPLEFT", window, "TOPLEFT", PAD, -28)
  window.none:SetText("Pick a dungeon or raid: its bosses show here, each with what you own against it.")
  window.rowsTop = 42
  window.rows = {}

  -- Your setups, and the one in view. The frame hangs under the rows, wherever those end.
  local editor = CreateFrame("Frame", nil, window)
  editor:SetSize(WIDTH, 10)
  window.editor = editor
  label(editor, "YOUR SETUPS", PAD, -5)
  -- One click turns what is suggested into setups; gone when nothing is.
  window.make = Chip(editor, "", 220, MakeAll)
  window.make:SetPoint("TOPRIGHT", editor, "TOPRIGHT", -PAD, 0)
  window.tabs = {} -- one chip per setup, made as needed
  window.add = Chip(editor, "+ New", 60, function()
    StartSetup()
    Changed()
  end)
  window.empty = Text(editor, 10, 0.5, 0.5, 0.5)
  window.empty:SetWidth(inner)
  window.empty:SetJustifyH("LEFT")
  window.empty:SetText("None yet: against each boss you get your trinkets with a bonus there.\nA setup is your own pick instead: click a trinket below to start one.")

  local body = CreateFrame("Frame", nil, editor)
  body:SetSize(WIDTH, 10)
  window.body = body
  -- The two trinkets. A click marks the square the next trinket goes in; an item dropped on one goes in; a
  -- right-click empties it.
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
      else
        armed = index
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
    Redraw()
  end)
  window.advanced:SetPoint("RIGHT", window.delete, "LEFT", -4, 0)
  -- With a boss picked: this setup for that boss, whatever the boss is.
  window.tie = Chip(body, "", 124, Tie)
  window.tie:SetPoint("TOPRIGHT", body, "TOPRIGHT", -PAD, -ROW)
  window.what = Text(body, 10, 0.7, 0.7, 0.7)
  window.what:SetPoint("TOPLEFT", body, "TOPLEFT", PAD + 74, -ROW - 3)
  window.what:SetJustifyH("LEFT")
  window.what:SetWordWrap(false)
  window.bodyHeight = 2 * ROW + 4

  -- Every trinket you wear or carry.
  local tray = CreateFrame("Frame", nil, editor)
  tray:SetSize(WIDTH, 10)
  window.tray = tray
  label(tray, "YOUR TRINKETS", PAD, 0)
  window.why = Text(tray, 10, 0.5, 0.5, 0.5)
  window.why:SetPoint("TOPLEFT", tray, "TOPLEFT", PAD + 96, 1)
  window.why:SetWidth(inner - 96)
  window.why:SetJustifyH("LEFT")
  window.why:SetWordWrap(false)
  window.trinkets = {}

  BuildRules(shell)
  return window
end

-- Draws the page, and returns the height it takes.
function ns.UpdatePlan()
  if not window then return 0 end
  local list, setup = Setups(), Current()
  local inner = WIDTH - 2 * PAD
  local accent = ns.Accent()

  -- The dungeon or raid in view, and a row for each of its bosses.
  local instance, bosses, id = ViewedInstance()
  local biomes, where = ViewedPlace(id)
  window.instance.label = instance and (instance .. "   (change)") or "Pick a dungeon or raid"
  window.instance:SetState(false)
  window.place:SetText(instance and table.concat(Names(biomes, BIOME_ORDER, ns.BIOME_NAMES), ", ") or "")
  for _, head in ipairs(window.heads) do head:SetShown(instance ~= nil) end
  window.none:SetShown(instance == nil)
  local listed = false
  for _, entry in ipairs(bosses or {}) do listed = listed or entry.key == chosenBoss end
  if not listed then chosenBoss = nil end -- the boss picked is of another dungeon
  local suggested = 0
  for index, entry in ipairs(bosses or {}) do
    local row = window.rows[index] or BuildRow(index)
    local items, used = PlanFor(entry.key, biomes, where)
    local kinds = Names(ns.BossKinds(entry.key), KIND_ORDER, ns.KIND_NAMES)
    row.bossKey = entry.key
    row.name:SetText(entry.name)
    row.kind:SetText(table.concat(kinds, ", "))
    row.fix:SetShown(#kinds == 0)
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
    row.picked:SetShown(entry.key == chosenBoss)
    row.bar:SetColorTexture(accent[1], accent[2], accent[3], 1)
    row.bar:SetShown(entry.key == chosenBoss)
    row:SetAlpha(entry.dead and 0.35 or 1)
    row:Show()
  end
  for index = #(bosses or {}) + 1, #window.rows do window.rows[index]:Hide() end
  local y = window.rowsTop + #(bosses or {}) * LINE + 12

  -- Your setups: a chip each, four to a row, then "+ New".
  window.editor:ClearAllPoints()
  window.editor:SetPoint("TOPLEFT", window, "TOPLEFT", 0, -y)
  window.make:SetShown(suggested > 0)
  window.make.label = "Save the suggested as setups (" .. suggested .. ")"
  window.make:SetState(false)
  local width = (inner - 12) / 4
  local function place(chip, index)
    chip:ClearAllPoints()
    chip:SetPoint("TOPLEFT", window.editor, "TOPLEFT", PAD + ((index - 1) % 4) * (width + 4), -ROW - 2 - math.floor((index - 1) / 4) * ROW)
  end
  for index, entry in ipairs(list) do
    local chip = window.tabs[index]
    if not chip then
      chip = Chip(window.editor, "", width, function(self)
        editing = self.index
        Redraw()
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
  local height = ROW + 2 + (math.floor(#list / 4) + 1) * ROW + 6

  window.body:SetShown(setup ~= nil)
  window.empty:SetShown(setup == nil)
  rules:SetShown(setup ~= nil and db.advanced == true)
  if setup then
    window.body:ClearAllPoints()
    window.body:SetPoint("TOPLEFT", window.editor, "TOPLEFT", 0, -height)
    if window.name:GetText() ~= setup.name then window.name:SetText(setup.name) end
    window.slots[1]:SetItem(setup.t1)
    window.slots[2]:SetItem(setup.t2)
    -- The square the next trinket goes in is marked only when it would push one out.
    for index = 1, 2 do window.slots[index]:SetEdge(setup.t1 ~= nil and setup.t2 ~= nil and index == armed) end
    window.what:SetText(WhatFor(setup))
    window.what:SetWidth(inner - 74 - (chosenBoss and 132 or 0))
    window.advanced:SetState(db.advanced)
    window.tie:SetShown(chosenBoss ~= nil)
    if chosenBoss then
      window.tie.label = setup.bosses[chosenBoss] and "Tied to this boss" or "Tie to this boss"
      window.tie:SetState(setup.bosses[chosenBoss])
    end
    rules.title:SetText("WHAT " .. setup.name:upper() .. " IS FOR")
    local forKinds, forBiomes, theirs = Rules(setup)
    window.follow:SetState(theirs)
    for kind, chip in pairs(window.kinds) do chip:SetState(forKinds[kind]) end
    for biome, chip in pairs(window.biomes) do chip:SetState(forBiomes[biome]) end
    height = height + window.bodyHeight
  else
    window.empty:ClearAllPoints()
    window.empty:SetPoint("TOPLEFT", window.editor, "TOPLEFT", PAD, -height)
    height = height + 32
  end

  -- Your trinkets: lit, those with a bonus for what is picked.
  window.tray:ClearAllPoints()
  window.tray:SetPoint("TOPLEFT", window.editor, "TOPLEFT", 0, -height - 8)
  local kinds, inBiomes, places, what = Focus(setup, instance, bosses, biomes, where)
  local owned = OwnedTrinkets()
  local shown = math.min(#owned, TRAY_MAX)
  for index = 1, shown do
    local button = window.trinkets[index] or BuildTrinket(index)
    local itemID = owned[index]
    button:SetItem(itemID)
    button.lit = Bonus(itemID, kinds, inBiomes, places) ~= nil
    button.inSetup = setup ~= nil and (setup.t1 == itemID or setup.t2 == itemID)
    button:SetAlpha(button.lit and 1 or 0.35)
    button.icon:SetDesaturated(not button.lit)
    button:SetEdge(button.lit)
    button.dot:SetColorTexture(accent[1], accent[2], accent[3], 1)
    button.dot:SetShown(button.inSetup)
    button:Show()
  end
  for index = shown + 1, #window.trinkets do window.trinkets[index]:Hide() end
  window.why:SetText(shown == 0 and "You wear and carry none."
    or "Lit: a bonus " .. what .. ". Click: add or remove.")
  height = height + 8 + 18 + math.ceil(shown / TRAY_ROW) * (TRAY + 4)
  return y + height
end

function ns.ToggleSetups()
  ns.Open("plan")
end

-------------------------------------------------------------------------------
-- Events
-------------------------------------------------------------------------------
table.insert(ns.listeners, function()
  UpdateCard()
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
  ns.UI.Update() -- bags and combat change what the plan shows
end)
