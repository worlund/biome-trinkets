-- Biome Trinkets: the settings window and the minimap button.
--
-- One flat panel. Everything on it is a chip you click: lit means on.
--   Highlight: the mark's style, size, pulse and colour, and what is shown at all.
--   Mappings: your own corrections, for the place you are in, for an item
--     you drop on the panel, or for a boss of the dungeon you are in. A chip
--     with a * differs from the built-in lists.
--   Bosses: the game hides what a dungeon's enemies are, so click the boss
--     you are about to fight (a ? marks one whose kind nobody has set yet).
local ADDON, ns = ...

local WIDTH, PAD, ROW = 380, 14, 22
local LABEL = 56                      -- width of the row labels on the left
local FONT = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
local ICON = 134413                   -- Briarwood Reed's icon
local PREVIEW_ICONS = { 134413, 133712, 135229 } -- a pink, a grey and a green icon to judge the mark on
local BIOME_ORDER = { "forest", "marsh", "wasteland", "desert", "snowy", "mountain", "haunted", "cavern", "city",
  "volcanic" }
-- The game's creature types first, then the kinds it has no type for, by name.
local KIND_ORDER = { "beast", "demon", "dragonkin", "elemental", "giant", "humanoid", "mechanical", "undead" }
do
  local narrow = {}
  for kind in pairs(ns.KIND_WITHIN) do narrow[#narrow + 1] = kind end
  table.sort(narrow, function(a, b) return ns.KIND_NAMES[a] < ns.KIND_NAMES[b] end)
  for _, kind in ipairs(narrow) do KIND_ORDER[#KIND_ORDER + 1] = kind end
end

-- The flat pieces and the order of the kinds, for the other window (Setups.lua).
ns.UI = { KIND_ORDER = KIND_ORDER }

local panel
local tab = "places"   -- "places": the place you are in. "items": an item you picked. "bosses": this dungeon's.
local placeIndex = 1   -- which of the names of where you are (dungeon or zone first, then subzone)
local pickedItem       -- item ID

-------------------------------------------------------------------------------
-- Small flat widgets
-------------------------------------------------------------------------------
local function Text(parent, size, r, g, b)
  local text = parent:CreateFontString(nil, "OVERLAY")
  text:SetFont(FONT, size, "")
  text:SetTextColor(r or 0.85, g or 0.85, b or 0.85)
  return text
end

-- A chip: a flat button that is lit when on. `changed` adds a * to its text.
local function Chip(parent, label, width, onClick)
  local chip = CreateFrame("Button", nil, parent)
  chip:SetSize(width, ROW - 4)
  chip.fill = chip:CreateTexture(nil, "BACKGROUND")
  chip.fill:SetAllPoints(chip)
  chip.text = Text(chip, 10)
  chip.text:SetPoint("CENTER", chip, "CENTER", 0, 0)
  chip.label = label
  function chip:SetState(on, changed)
    local color = ns.Accent()
    self.on = on and true or false
    if on then
      self.fill:SetColorTexture(color[1], color[2], color[3], 0.9)
      self.text:SetTextColor(0.05, 0.05, 0.05)
    else
      self.fill:SetColorTexture(1, 1, 1, 0.07)
      self.text:SetTextColor(0.7, 0.7, 0.7)
    end
    self.text:SetText(self.label .. (changed and " *" or ""))
  end
  chip:SetScript("OnClick", function(self) onClick(self) end)
  chip:SetState(false)
  return chip
end

ns.UI.Chip, ns.UI.Text = Chip, Text

-------------------------------------------------------------------------------
-- What the mappings part is about
-------------------------------------------------------------------------------
-- The place or item the chips edit: subject, id, name. Nothing when no item is picked.
local function Subject()
  if tab == "bosses" then -- the boss in effect: targeted, being fought, or picked here
    local key = ns.Boss()
    if not key then return nil end
    return "bosses", key, ns.BossName(key)
  end
  if tab == "items" then
    if not pickedItem then return nil end
    return "items", pickedItem, ns.ItemName(pickedItem)
  end
  local seen = ns.Seen()
  if #seen == 0 then return nil end
  if placeIndex > #seen then placeIndex = 1 end
  return "places", seen[placeIndex].key, seen[placeIndex].name
end

local function PickFromCursor()
  local kind, itemID = GetCursorInfo()
  if kind == "item" and type(itemID) == "number" then
    pickedItem = itemID
    ClearCursor()
    return true
  end
end

-------------------------------------------------------------------------------
-- The window
-------------------------------------------------------------------------------
-- The bosses of the dungeon you are in, two to a row, where the biome chips are on the other tabs. Returns
-- the height they take. A click says "this one is next"; the one in effect is lit.
local function ShowBosses(bosses, current)
  local width = (WIDTH - 2 * PAD - 4) / 2
  for index, entry in ipairs(bosses) do
    local chip = panel.bossChips[index]
    if not chip then
      chip = Chip(panel, "", width, function(self) ns.PickBoss(self.bossKey) end)
      chip:SetPoint("TOPLEFT", panel, "TOPLEFT", PAD + ((index - 1) % 2) * (width + 4),
        panel.upperTop - 16 - math.floor((index - 1) / 2) * ROW)
      panel.bossChips[index] = chip
    end
    chip.bossKey = entry.key
    chip.label = entry.name .. (next(ns.Effective("bosses", entry.key, "kinds")) and "" or " ?")
    chip:SetState(entry.key == current, ns.HasOwn("bosses", entry.key))
    chip:SetAlpha(entry.dead and 0.35 or 1) -- dead in this run: no longer counted
    chip:Show()
  end
  for index = #bosses + 1, #panel.bossChips do panel.bossChips[index]:Hide() end
  return 16 + math.ceil(#bosses / 2) * ROW + 8
end

local function Update()
  if not panel or not panel:IsShown() then return end
  local db, color = ns.DB(), ns.Accent()
  panel.title:SetTextColor(color[1], color[2], color[3])
  for style, chip in pairs(panel.styles) do chip:SetState(db.style == style) end
  for size, chip in pairs(panel.sizes) do chip:SetState(db.size == size) end
  for name, swatch in pairs(panel.colors) do swatch.ring:SetShown(db.color == name) end
  panel.pulse:SetState(db.pulse)
  panel.tooltip:SetState(db.tooltip)
  panel.creature:SetState(db.creature)
  panel.minimap:SetState(not db.minimap.hide)
  panel.tabs.places:SetState(tab == "places")
  panel.tabs.items:SetState(tab == "items")
  panel.tabs.bosses:SetState(tab == "bosses")

  local subject, id, name = Subject()
  local isItem, isBoss = tab == "items", tab == "bosses"
  local upper = panel.biomeHeight -- how tall the part between the name and the kinds is
  panel.slot:SetShown(isItem)
  panel.pick13:SetShown(isItem)
  panel.pick14:SetShown(isItem)
  panel.name:ClearAllPoints()
  panel.name:SetPoint("LEFT", isItem and panel.slot or panel.subjectRow, isItem and "RIGHT" or "LEFT", isItem and 8 or 0, 0)
  panel.name:SetWidth(WIDTH - 2 * PAD - (isItem and 30 + 8 + 22 + 4 + 22 + 8 or 0))
  if isItem then
    panel.slot.icon:SetTexture(pickedItem and C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(pickedItem) or nil)
    for slotID, pick in pairs({ [13] = panel.pick13, [14] = panel.pick14 }) do
      pick.itemID = GetInventoryItemID("player", slotID)
      pick.icon:SetTexture(pick.itemID and C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(pick.itemID) or nil)
    end
    panel.name:SetText(name or "Drop an item on the square,\nor click one of your trinkets")
    panel.kindsLabel:SetText("STRONGER AGAINST")
  elseif isBoss then
    local instance, bosses = ns.Instance()
    local key, how = ns.Boss()
    local why = { target = "your target", fight = "this fight", picked = "picked: until it dies or you leave" }
    panel.name:SetText(not instance and "No boss list for this place"
      or key and (name .. "  |cff808080(" .. why[how] .. ")|r")
      or "Every boss still alive counts.\nClick the one you are about to fight to narrow it.")
    panel.kindsLabel:SetText("THIS BOSS IS")
    panel.biomesLabel:SetText(instance and ("BOSSES OF " .. instance:upper()) or "BOSSES")
    upper = ShowBosses(bosses or {}, key)
  else
    local more = #ns.Seen() > 1 and "  |cff808080(click: zone / subzone)|r" or ""
    panel.name:SetText(name and (name .. more) or "No place name here")
    panel.kindsLabel:SetText("ENEMIES HERE ARE MOSTLY")
  end
  if not isBoss then
    ShowBosses({}, nil)
    panel.biomesLabel:SetText(isItem and "STRONGER IN" or "BIOMES OF THIS PLACE")
  end

  local biomes = subject and ns.Effective(subject, id, "biomes") or {}
  local kinds = subject and ns.Effective(subject, id, "kinds") or {}
  for biome, chip in pairs(panel.biomes) do
    chip:SetState(biomes[biome], subject and ns.Changed(subject, id, "biomes", biome))
    chip:SetAlpha(subject and 1 or 0.4)
    chip:SetShown(not isBoss) -- a boss has no biome: its dungeon's bosses are listed there instead
  end
  for kind, chip in pairs(panel.kinds) do
    chip:SetState(kinds[kind], subject and ns.Changed(subject, id, "kinds", kind))
    chip:SetAlpha(subject and 1 or 0.4)
  end
  local own = subject and ns.HasOwn(subject, id)
  panel.reset:SetShown(own and true or false)
  panel.reset:SetState(false)
  local count = ns.CountOwn()
  panel.note:SetText(own and "* changed by you" or (count > 0 and (count .. " of your own mappings in use") or "Built-in lists in use"))
  -- The kinds and what is under them hang below whatever the part above them takes.
  panel.lower:ClearAllPoints()
  panel.lower:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, panel.upperTop - upper)
  panel:SetHeight(upper - panel.upperTop + panel.lowerHeight + PAD)
end

local function Build()
  panel = CreateFrame("Frame", "BiomeTrinketsOptions", UIParent, "BackdropTemplate")
  panel:SetFrameStrata("DIALOG")
  panel:SetClampedToScreen(true)
  panel:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
  panel:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
  panel:SetBackdropColor(0.04, 0.04, 0.05, 0.95)
  panel:SetBackdropBorderColor(0, 0, 0, 1)
  panel:EnableMouse(true)
  panel:SetMovable(true)
  panel:RegisterForDrag("LeftButton")
  panel:SetScript("OnDragStart", panel.StartMoving)
  panel:SetScript("OnDragStop", panel.StopMovingOrSizing)
  panel:SetScript("OnShow", Update)
  -- An item dropped anywhere on the window is the one to map.
  local function drop()
    if PickFromCursor() then
      tab = "items"
      Update()
    end
  end
  panel:SetScript("OnReceiveDrag", drop)
  panel:SetScript("OnMouseUp", drop)
  UISpecialFrames = UISpecialFrames or {}
  table.insert(UISpecialFrames, "BiomeTrinketsOptions") -- Escape closes it

  local y = -PAD
  local inner = WIDTH - 2 * PAD

  panel.title = Text(panel, 13)
  panel.title:SetPoint("TOPLEFT", panel, "TOPLEFT", PAD, y)
  panel.title:SetText("Biome Trinkets")
  local close = Chip(panel, "x", 20, function() panel:Hide() end)
  close:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -PAD + 4, y + 3)
  -- What to wear for which boss is a window of its own.
  panel.setups = Chip(panel, "Setups", 52, function() ns.ToggleSetups() end)
  panel.setups:SetPoint("RIGHT", close, "LEFT", -4, 0)
  y = y - 26

  -- Things are hung on `parent`, `base` below the panel's top: the panel itself, until the part that moves.
  local parent, base = panel, 0
  local function heading(text)
    local label = Text(parent, 9, 0.5, 0.5, 0.5)
    label:SetPoint("TOPLEFT", parent, "TOPLEFT", PAD, y - base)
    label:SetText(text)
    y = y - 16
    return label
  end
  local function rowLabel(text)
    local label = Text(panel, 10, 0.7, 0.7, 0.7)
    label:SetPoint("TOPLEFT", panel, "TOPLEFT", PAD, y - 4)
    label:SetText(text)
  end
  -- Chips side by side from `left`, each `width` wide.
  local function place(chip, column, width, left)
    chip:SetPoint("TOPLEFT", panel, "TOPLEFT", PAD + (left or 0) + column * (width + 4), y)
  end
  local function setting(key, value)
    return function()
      ns.DB()[key] = value
      ns.Restyle()
      ns.Refresh()
    end
  end

  heading("HIGHLIGHT")
  rowLabel("Style")
  panel.styles = {}
  for index, style in ipairs(ns.STYLE_ORDER) do
    panel.styles[style] = Chip(panel, ns.STYLE_NAMES[style], 54, setting("style", style))
    place(panel.styles[style], index - 1, 54, LABEL)
  end
  y = y - ROW
  rowLabel("Size")
  panel.sizes = {}
  for size = 1, ns.MAX_SIZE do
    panel.sizes[size] = Chip(panel, tostring(size), 30, setting("size", size))
    place(panel.sizes[size], size - 1, 30, LABEL)
  end
  panel.pulse = Chip(panel, "Pulse", 58, function()
    ns.DB().pulse = not ns.DB().pulse
    ns.Restyle()
    ns.Refresh()
  end)
  panel.pulse:SetPoint("TOPLEFT", panel, "TOPLEFT", PAD + LABEL + ns.MAX_SIZE * 34 + 12, y)
  y = y - ROW
  rowLabel("Colour")
  panel.colors = {}
  for index, name in ipairs(ns.COLOR_ORDER) do
    local rgb = ns.COLORS[name]
    local swatch = CreateFrame("Button", nil, panel)
    swatch:SetSize(ROW - 4, ROW - 4)
    swatch.ring = swatch:CreateTexture(nil, "BACKGROUND")
    swatch.ring:SetPoint("TOPLEFT", swatch, "TOPLEFT", -2, 2)
    swatch.ring:SetPoint("BOTTOMRIGHT", swatch, "BOTTOMRIGHT", 2, -2)
    swatch.ring:SetColorTexture(1, 1, 1, 0.9)
    local fill = swatch:CreateTexture(nil, "ARTWORK")
    fill:SetAllPoints(swatch)
    fill:SetColorTexture(rgb[1], rgb[2], rgb[3], 1)
    swatch:SetScript("OnClick", setting("color", name))
    place(swatch, index - 1, ROW - 4 + 4, LABEL)
    panel.colors[name] = swatch
  end
  y = y - ROW
  -- The mark as it is drawn on an item, on three icons of different colours: what you pick above shows here.
  rowLabel("Preview")
  panel.previews = {}
  for index, icon in ipairs(PREVIEW_ICONS) do
    local sample = CreateFrame("Frame", nil, panel)
    sample:SetSize(36, 36)
    sample:SetPoint("TOPLEFT", panel, "TOPLEFT", PAD + LABEL + (index - 1) * 48 + 6, y - 4)
    local picture = sample:CreateTexture(nil, "ARTWORK")
    picture:SetAllPoints(sample)
    picture:SetTexture(icon)
    picture:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    ns.Preview(sample)
    panel.previews[index] = sample
  end
  y = y - 36 - 12
  rowLabel("Show")
  local function toggle(read, write)
    return function()
      write(not read())
      if ns.ApplyMinimap then ns.ApplyMinimap() end
      ns.Refresh()
    end
  end
  local db = ns.DB()
  panel.tooltip = Chip(panel, "Tooltip line", 84, toggle(function() return db.tooltip end, function(on) db.tooltip = on end))
  panel.creature = Chip(panel, "Enemy bonuses", 92, toggle(function() return db.creature end, function(on) db.creature = on end))
  panel.minimap = Chip(panel, "Minimap", 60,
    toggle(function() return not db.minimap.hide end, function(on) db.minimap.hide = not on end))
  panel.tooltip:SetPoint("TOPLEFT", panel, "TOPLEFT", PAD + LABEL, y)
  panel.creature:SetPoint("LEFT", panel.tooltip, "RIGHT", 4, 0)
  panel.minimap:SetPoint("LEFT", panel.creature, "RIGHT", 4, 0)
  y = y - ROW - 10

  local rule = panel:CreateTexture(nil, "ARTWORK")
  rule:SetColorTexture(1, 1, 1, 0.08)
  rule:SetPoint("TOPLEFT", panel, "TOPLEFT", PAD, y)
  rule:SetSize(inner, 1)
  y = y - 12

  heading("YOUR OWN MAPPINGS")
  panel.tabs = {}
  panel.tabs.places = Chip(panel, "This place", 80, function() tab = "places" Update() end)
  panel.tabs.items = Chip(panel, "An item", 80, function() tab = "items" Update() end)
  panel.tabs.bosses = Chip(panel, "Bosses", 80, function() tab = "bosses" Update() end)
  place(panel.tabs.places, 0, 80)
  place(panel.tabs.items, 1, 80)
  place(panel.tabs.bosses, 2, 80)
  y = y - ROW - 6

  -- The subject: a place's name (click: the next of its names), or an item.
  panel.subjectRow = CreateFrame("Button", nil, panel)
  panel.subjectRow:SetPoint("TOPLEFT", panel, "TOPLEFT", PAD, y)
  panel.subjectRow:SetSize(inner, 30)
  panel.subjectRow:SetScript("OnClick", function()
    if PickFromCursor() then tab = "items" elseif tab == "places" then placeIndex = placeIndex + 1 end
    Update()
  end)
  local function itemButton(size, onClick)
    local button = CreateFrame("Button", nil, panel.subjectRow)
    button:SetSize(size, size)
    local back = button:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints(button)
    back:SetColorTexture(1, 1, 1, 0.07)
    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetPoint("TOPLEFT", button, "TOPLEFT", 1, -1)
    button.icon:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -1, 1)
    button.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    button:SetScript("OnClick", onClick)
    button:SetScript("OnReceiveDrag", onClick)
    return button
  end
  panel.slot = itemButton(30, function()
    PickFromCursor()
    Update()
  end)
  panel.slot:SetPoint("LEFT", panel.subjectRow, "LEFT", 0, 0)
  local function quickPick(self)
    if not PickFromCursor() and self.itemID then pickedItem = self.itemID end
    Update()
  end
  panel.pick14 = itemButton(22, quickPick)
  panel.pick14:SetPoint("RIGHT", panel.subjectRow, "RIGHT", 0, 0)
  panel.pick13 = itemButton(22, quickPick)
  panel.pick13:SetPoint("RIGHT", panel.pick14, "LEFT", -4, 0)
  panel.name = Text(panel.subjectRow, 12, 1, 1, 1)
  panel.name:SetJustifyH("LEFT")
  y = y - 30 - 8

  local function chips(order, names, field, columns)
    local width = (inner - (columns - 1) * 4) / columns
    local made = {}
    for index, value in ipairs(order) do
      local chip = Chip(parent, names[value], width, function()
        local subject, id, name = Subject()
        if subject then ns.Toggle(subject, id, field, value, name) end
      end)
      chip:SetPoint("TOPLEFT", parent, "TOPLEFT", PAD + ((index - 1) % columns) * (width + 4),
        y - base - math.floor((index - 1) / columns) * ROW)
      made[value] = chip
    end
    y = y - math.ceil(#order / columns) * ROW - 8
    return made
  end
  panel.upperTop = y
  panel.biomesLabel = heading("")
  panel.biomes = chips(BIOME_ORDER, ns.BIOME_NAMES, "biomes", 2)
  panel.biomeHeight = panel.upperTop - y
  panel.bossChips = {}
  -- From here down everything hangs on one frame that Update moves: the Bosses tab's list is taller.
  panel.lower = CreateFrame("Frame", nil, panel)
  panel.lower:SetSize(WIDTH, 10)
  parent, base = panel.lower, y
  panel.kindsLabel = heading("")
  panel.kinds = chips(KIND_ORDER, ns.KIND_NAMES, "kinds", 4)

  panel.note = Text(parent, 10, 0.5, 0.5, 0.5)
  panel.note:SetPoint("TOPLEFT", parent, "TOPLEFT", PAD, y - base - 4)
  panel.reset = Chip(parent, "Reset this one", 96, function()
    local subject, id = Subject()
    if subject then ns.Reset(subject, id) end
  end)
  panel.reset:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -PAD, y - base)
  y = y - ROW
  panel.lowerHeight = base - y

  panel:SetSize(WIDTH, -y + PAD) -- Update sets the height again, by what the tab shows
  panel:Hide()
end

function ns.ToggleOptions()
  if not panel then Build() end
  panel:SetShown(not panel:IsShown())
  Update()
end

-- The window follows the game while it is open: a new zone, a new target.
function ns.OnRefresh()
  Update()
end

function BiomeTrinkets_OnAddonCompartmentClick()
  ns.ToggleOptions()
end

-------------------------------------------------------------------------------
-- The minimap button
-------------------------------------------------------------------------------
local NAME = "BiomeTrinkets"
local button -- our own button, when LibDBIcon is not there to make one

local function FillTooltip(tooltip)
  local color = ns.Accent()
  local here, biomes, fighting = ns.Summary()
  tooltip:AddLine("Biome Trinkets", color[1], color[2], color[3])
  tooltip:AddLine(here, 1, 1, 1)
  tooltip:AddLine("Biomes: " .. biomes, 0.85, 0.85, 0.85, true)
  if fighting then tooltip:AddLine("Enemies: " .. fighting, 0.85, 0.85, 0.85, true) end
  tooltip:AddLine("Click: settings. Right-click: list your items in chat.", 0.5, 0.5, 0.5, true)
end

local function Click(_, mouseButton)
  if mouseButton == "RightButton" then SlashCmdList.BIOMETRINKETS("") else ns.ToggleOptions() end
end

local function PlaceButton()
  local angle = math.rad(ns.DB().minimap.minimapPos or 215)
  local radius = math.min(Minimap:GetWidth(), Minimap:GetHeight()) / 2 + 5
  button:ClearAllPoints()
  button:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

function ns.ApplyMinimap()
  local hide = ns.DB().minimap.hide and true or false
  local icons = LibStub and LibStub("LibDBIcon-1.0", true)
  if icons and icons.IsRegistered and icons:IsRegistered(NAME) then
    if hide then icons:Hide(NAME) else icons:Show(NAME) end
  elseif button then
    button:SetShown(not hide)
  end
end

-- With LibDataBroker and LibDBIcon loaded (another addon brings them) the
-- button is theirs, and sits with the others wherever your minimap addon puts
-- them. Without them it is a plain round button of our own.
function ns.OnLogin()
  local broker = LibStub and LibStub("LibDataBroker-1.1", true)
  local icons = LibStub and LibStub("LibDBIcon-1.0", true)
  if broker and icons then
    local object = broker:GetDataObjectByName(NAME) or broker:NewDataObject(NAME, {
      type = "launcher", text = "Biome Trinkets", icon = ICON, OnClick = Click, OnTooltipShow = FillTooltip,
    })
    if not icons:IsRegistered(NAME) then icons:Register(NAME, object, ns.DB().minimap) end
    ns.ApplyMinimap()
    return
  end

  button = CreateFrame("Button", "LibDBIcon10_" .. NAME, Minimap)
  button:SetSize(31, 31)
  button:SetFrameStrata("MEDIUM")
  button:SetFrameLevel(8)
  button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
  local border = button:CreateTexture(nil, "OVERLAY")
  border:SetSize(53, 53)
  border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
  border:SetPoint("TOPLEFT", button, "TOPLEFT", 0, 0)
  local icon = button:CreateTexture(nil, "BACKGROUND")
  icon:SetSize(20, 20)
  icon:SetPoint("CENTER", button, "CENTER", 0, 1)
  icon:SetTexture(ICON)
  icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

  local dragging = false
  button:RegisterForDrag("LeftButton")
  button:SetScript("OnDragStart", function(self)
    dragging = true
    self:SetScript("OnUpdate", function()
      local mapX, mapY = Minimap:GetCenter()
      local x, y = GetCursorPosition()
      local scale = UIParent:GetEffectiveScale()
      ns.DB().minimap.minimapPos = math.deg(math.atan2(y / scale - mapY, x / scale - mapX)) % 360
      PlaceButton()
    end)
  end)
  button:SetScript("OnDragStop", function(self)
    dragging = false
    self:SetScript("OnUpdate", nil)
  end)
  button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  button:SetScript("OnClick", function(self, mouseButton)
    if not dragging then Click(self, mouseButton) end
  end)
  button:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    FillTooltip(GameTooltip)
    GameTooltip:Show()
  end)
  button:SetScript("OnLeave", function() GameTooltip:Hide() end)
  -- Something else showing the button (a minimap button collector) does not undo "hidden".
  button:HookScript("OnShow", function(self)
    if ns.DB().minimap.hide then self:Hide() end
  end)
  PlaceButton()
  if Minimap.HookScript then Minimap:HookScript("OnSizeChanged", PlaceButton) end
  ns.ApplyMinimap()
end
