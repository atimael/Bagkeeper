local ADDON_NAME, inventory = ...

--------------------------------------------------
-- BAGKEEPER
-- Bag and bank windows, items grouped by category, in four looks: FlareUI, Forever, Modern and
-- Blizzard.
-- Categories flow through a fixed-width grid. Its height follows the last visible row.
-- Live item buttons are Blizzard's own ContainerFrameItemButtonTemplate under a plain holder frame
-- whose ID is the bag, as FlareUI does for its keyring section: clicking, dragging, selling, using and
-- moving items to and from the bank all run Blizzard's code.
-- The bank is remembered: away from the banker the bank window shows the last saved copy.
--------------------------------------------------

local floor, ceil, max, min = math.floor, math.ceil, math.max, math.min
local tinsert, sort = table.insert, table.sort

--------------------------------------------------
-- 1. LOOK
--------------------------------------------------
-- FlareUI's palette (Core.lua ns.PALETTE)
local P = {
    bronze1  = { 0.32, 0.24, 0.13 },   -- shadow: slider tracks
    bronze2  = { 0.50, 0.38, 0.21 },   -- chrome: dividers, idle controls
    bronze3  = { 0.65, 0.49, 0.27 },   -- frame: every border
    bronze4  = { 0.80, 0.60, 0.34 },   -- accent: titles, category tags
    bronze5  = { 0.85, 0.68, 0.47 },   -- light: hovered text
    goldOn   = { 1, 0.82, 0.25 },      -- switched-on states
    warmGrey = { 0.56, 0.51, 0.46 },   -- counts, inactive things
    ground   = { 0.05, 0.04, 0.03 },   -- backgrounds
    gold     = { 1, 0.82, 0 },         -- Blizzard's own title yellow
    grey     = { 0.55, 0.55, 0.55 },
    white    = { 1, 1, 1 },
    goldHighlight = { 1, 0.84, 0.50 },
    edgeHover = { 0.98, 0.74, 0.36 },
}

local FLARE = "Interface\\AddOns\\FlareUI\\Media\\"
local hasFlare = false
do
    if C_AddOns and C_AddOns.GetAddOnMetadata then
        local ok, title = pcall(C_AddOns.GetAddOnMetadata, "FlareUI", "Title")
        hasFlare = ok and title ~= nil
    end
end
local TOOLTIP_BORDER = "Interface\\Tooltips\\UI-Tooltip-Border"
local WHITE = "Interface\\Buttons\\WHITE8X8"
local ROCK = "Interface\\FrameGeneral\\UI-Background-Rock"
local GEAR = hasFlare and FLARE .. "Icons\\DMSettings.tga" or "Interface\\Buttons\\UI-OptionsButton"
-- FlareUI's own border art when it is installed, the tooltip border otherwise
local THICK_BORDER = hasFlare and { file = FLARE .. "Borders\\FlareUI-Thick.tga", edge = 16 }
                              or { file = TOOLTIP_BORDER, edge = 16 }
local THIN_BORDER = hasFlare and { file = FLARE .. "Borders\\FlareUI-Thin.tga", edge = 8 }
                             or { file = TOOLTIP_BORDER, edge = 12 }
-- slot rims: edge size and outset so the art's bright band lands on the slot's edge (FlareUI Bags.lua)
local SLOT_RIM = hasFlare and { file = FLARE .. "Borders\\FlareUI-Thin.tga", edge = 8, outset = 3 }
                          or { file = WHITE, edge = 1, outset = 1 }
local SLOT_FLAT = { file = WHITE, edge = 1, outset = 0 }

-- The themes. bg: rock (FlareUI's bronze-tinted rock), natural (the rock as it is), flat (a dark
-- gradient) or blizzard (Blizzard's window); slot: rim (FlareUI Thin), flat (1 px) or blizzard
-- (Blizzard's slot art and quality glow)
local THEMES = {
    { key = "flareui", label = "FlareUI",
      tip = "FlareUI's look: a bronze edge over dark rock, thin bronze rims round the slots." },
    { key = "forever", label = "Forever",
      tip = "Forever's heavy bronze frame with rivets, over natural rock." },
    { key = "modern", label = "Modern",
      tip = "Plain dark frames with a thin edge and flat slot borders." },
    { key = "blizzard", label = "Blizzard",
      tip = "The game's own window frame and item slots." },
}
local THEME = {
    flareui  = { bg = "rock", border = THICK_BORDER, borderColor = P.bronze3, slot = "rim",
                 accent = P.bronze4, sep = P.bronze3, topH = 38,
                 card = hasFlare and "thinbox" or "flat", button = hasFlare and "thinplate" or "filled" },
    forever  = { bg = "natural", heavy = true, slot = "rim",
                 accent = P.bronze4, sep = P.bronze3, topH = 38, card = "plate", button = "red", toolbarLift = 16 },
    modern   = { bg = "flat", border = THIN_BORDER, borderColor = P.bronze3, slot = "flat",
                 accent = P.bronze4, sep = P.bronze2, topH = 38, card = "flat", button = "filled" },
    blizzard = { bg = "blizzard", blizzard = true, slot = "blizzard",
                 accent = P.gold, sep = P.grey, topH = 54, rowY = -38, card = "inset", button = "panel" },
}
local heavyOK, blizzOK = false, false
local db

local function Theme()
    local key = db and db.theme or "flareui"
    if (key == "forever" and not heavyOK) or (key == "blizzard" and not blizzOK) or not THEME[key] then
        key = "flareui"
    end
    return THEME[key], key
end

local function RowY(t) return t.rowY or -t.topH / 2 end

local SLOT = 37          -- Blizzard's item button size; Icon Size scales the buttons from it
local PAD = 10           -- window edge to content
local MIN_COLS, MAX_COLS = 8, 24

-- The grid's measures from the Layout settings: S the icon size, G the space between slots, CG the
-- extra space between two categories in a row, L the category tag strip above each row
local function M()
    local S = db.iconSize
    local G = db.spacing
    local L = db.labelSize + 5
    return {
        S = S, G = G, CG = db.categoryGap, L = L,
        step = S + G,
        rowH = L + S + G,
        foot = S + 14,      -- footer: free-slot tiles, money
    }
end

--------------------------------------------------
-- 2. SAVED SETTINGS
-- The bag window's own settings sit at the top level (columns, point); the bank window's in
-- db.bankWindow. Saved banks: db.banks["Name-Realm"].
--------------------------------------------------
local DEFAULTS = {
    theme = "flareui",
    columns = 12,
    scale = 1,
    locked = false,
    itemLevel = true,
    rarity = true,
    emptyEach = true,       -- every empty slot in the grid; off: one tile per bag type in the footer
    -- Layout
    iconSize = 37,          -- Blizzard's own
    spacing = 4,            -- between slots
    categoryGap = 10,       -- extra space between two categories sharing a row
    labelSize = 11,         -- category name font size
    newRow = false,         -- every category starts its own row
    groupStyle = "cards",   -- how a category is set apart: cards | lines | plain
    catOff = {},            -- categories folded into Miscellaneous
    point = { "BOTTOMRIGHT", "BOTTOMRIGHT", -90, 120 },
    bankWindow = {
        columns = 14,
        point = { "TOPLEFT", "TOPLEFT", 40, -110 },
    },
    settingsPoint = { "CENTER", "CENTER", 0, 0 },
    banks = {}, seen = {}, characters = {}, guilds = {},
    customCategories = {}, manualCategories = {}, savedSearches = {}, profiles = {}, collapsed = {},
    bagSlots = false, singleView = false, greyJunk = false, boundMark = false,
    flashNew = true, showSimilar = false, setMark = false, upgradeMark = false,
}

local function FillDefaults(target, defaults)
    for k, v in pairs(defaults) do
        if type(target[k]) ~= type(v) then
            target[k] = type(v) == "table" and CopyTable(v) or v
        elseif type(v) == "table" and next(v) ~= nil and k ~= "point" and k ~= "settingsPoint" then
            FillDefaults(target[k], v)
        end
    end
end

local function LoadDB()
    if type(BagkeeperDB) ~= "table" then BagkeeperDB = {} end
    FillDefaults(BagkeeperDB, DEFAULTS)
    db = BagkeeperDB
    db.features = inventory.FeatureSettings(db.features)
    inventory.features = db.features
    db.columns = floor(max(MIN_COLS, min(MAX_COLS, db.columns)))
    db.iconSize = floor(max(24, min(56, db.iconSize)))
    db.scale = max(0.6, min(1.5, db.scale))
    db.spacing = floor(max(0, min(12, db.spacing)))
    db.categoryGap = floor(max(0, min(40, db.categoryGap)))
    db.labelSize = floor(max(8, min(16, db.labelSize)))
    -- the earlier shading switch: off meant plain
    if db.shade == false then db.groupStyle = "plain" end
    db.shade = nil
    db.bankWindow.columns = floor(max(MIN_COLS, min(MAX_COLS, db.bankWindow.columns)))
    db.rows, db.rowsKey, db.bankWindow.rows, db.bankWindow.rowsKey = nil, nil, nil, nil
    db.gridH, db.gridKey, db.bankWindow.gridH, db.bankWindow.gridKey = nil, nil, nil, nil
end

-- WoW Forever reports an empty realm name, so the key is then "Name-". Without a key there is no
-- saved bank and no new-item baseline, so only a missing character name gives none.
local function CharacterKey()
    local name = UnitName("player")
    if name and name ~= "" and name ~= UNKNOWNOBJECT then return name .. "-" .. (GetRealmName() or "") end
end

--------------------------------------------------
-- 3. BAGS AND CATEGORIES
--------------------------------------------------
local BAG_INDEX = Enum.BagIndex or {}
local KEYRING = BAG_INDEX.Keyring
local REAGENT = BAG_INDEX.ReagentBag
local NUM_BAGS = NUM_BAG_SLOTS or 4

local IC = Enum.ItemClass or {}
local CLASS = {
    Consumable = IC.Consumable or 0, Container = IC.Container or 1, Weapon = IC.Weapon or 2,
    Gem = IC.Gem or 3, Armor = IC.Armor or 4, Reagent = IC.Reagent or 5, Projectile = IC.Projectile or 6,
    Tradegoods = IC.Tradegoods or 7, ItemEnhancement = IC.ItemEnhancement or 8, Recipe = IC.Recipe or 9,
    Quiver = IC.Quiver or 11, Questitem = IC.Questitem or 12, Key = IC.Key or 13,
}

-- shown in this order; an empty category is left out; empty slots come last. The hearthstone and
-- the keys always lead and ammo always closes (Organizer.lua keeps them there), so they stay at the
-- top left of the window and just above the empty slots.
local CATEGORIES = {
    { key = "hearthstone", label = "Hearthstone" },
    { key = "key",        label = "Keys" },
    { key = "quest",      label = "Quest" },
    { key = "equipment",  label = "Equipment" },
    { key = "consumable", label = "Consumables" },
    { key = "trade",      label = "Trade Goods" },
    { key = "recipe",     label = "Recipes" },
    { key = "container",  label = "Bags" },
    { key = "misc",       label = "Miscellaneous" },
    { key = "junk",       label = "Junk" },
    { key = "ammo",       label = "Ammo" },
}
local CATEGORY_LABEL = { empty = "Empty" }
for _, c in ipairs(CATEGORIES) do CATEGORY_LABEL[c.key] = c.label end
inventory.catalog = CATEGORIES

local function SlotCount(bag)
    if bag == KEYRING and GetKeyRingSize then return GetKeyRingSize() or 0 end
    return C_Container.GetContainerNumSlots(bag) or 0
end

-- every bag the bag window shows: the backpack, the four bags, the crafting bag and the keyring
local function BagList()
    local list = {}
    for bag = 0, NUM_BAGS do list[#list + 1] = bag end
    if REAGENT and (REAGENT < 0 or REAGENT > NUM_BAGS) then list[#list + 1] = REAGENT end
    if KEYRING then list[#list + 1] = KEYRING end
    return list
end

-- the bank's bags: Forever's bank keeps each bank bag as a character bank tab (Syndicator's
-- Constants.lua); a client without them has the old bank and bank bags
local function BankList()
    local list = {}
    if BAG_INDEX.CharacterBankTab_1 then
        local tabs = C_Bank and C_Bank.FetchPurchasedBankTabData and Enum.BankType and Enum.BankType.Character
            and C_Bank.FetchPurchasedBankTabData(Enum.BankType.Character)
        for i = 1, tabs and #tabs or 9 do
            local id = BAG_INDEX["CharacterBankTab_" .. i]
            if id and SlotCount(id) > 0 then list[#list + 1] = id end
        end
    else
        local bank = BAG_INDEX.Bank or BANK_CONTAINER or -1
        if SlotCount(bank) > 0 then list[#list + 1] = bank end
        for i = 1, (NUM_BANKBAGSLOTS or 7) do
            local id = NUM_BAGS + i
            if id ~= REAGENT and SlotCount(id) > 0 then list[#list + 1] = id end
        end
    end
    return list
end

-- the bags whose Blizzard windows Bagkeeper replaces
local OWN_BAGS = {}
for bag = 0, NUM_BAGS do OWN_BAGS[bag] = true end
if REAGENT then OWN_BAGS[REAGENT] = true end
if KEYRING then OWN_BAGS[KEYRING] = true end

local GetItemInfoInstant = C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
local GetDetailedItemLevelInfo = C_Item and C_Item.GetDetailedItemLevelInfo or GetDetailedItemLevelInfo

-- the item level the game shows for this copy; 0 while the item's data is still loading. Each
-- copy's level is asked for once: the question can make the client load the item's data again.
local levels = {}
local function ItemLevelOf(info)
    local link = info.hyperlink
    if not (GetDetailedItemLevelInfo and link) then return 0 end
    if levels[link] then return levels[link] end
    local ok, level = pcall(GetDetailedItemLevelInfo, link)
    level = ok and type(level) == "number" and level or 0
    if level > 0 then levels[link] = level end
    return level
end

-- an item in the grid: where it is, what it is, and the fields it sorts by
local function MakeEntry(bag, slot, info, cat)
    local _, itemType, subType, equipLoc, _, classID, subclassID = GetItemInfoInstant(info.itemID)
    local name = info.hyperlink and info.hyperlink:match("%[(.-)%]") or ""
    return {
        bag = bag, slot = slot, info = info, cat = cat, ilvl = ItemLevelOf(info),
        classID = classID or 99, subclassID = subclassID or 0, equipLoc = equipLoc or "",
        name = name, lname = (strlower or string.lower)(name), label = CATEGORY_LABEL[cat],
        itemType = (strlower or string.lower)(itemType or ""), subType = (strlower or string.lower)(subType or ""),
    }
end

local function EmptyEntry(bag, slot)
    return { bag = bag, slot = slot, cat = "empty", empty = true, lname = "", label = "Empty" }
end

-- A bag type: 0 for general bags, "reagent" for the crafting bag, otherwise the special bag's
-- family flags (what it can hold). Only those items fit in its free slots.
local FAMILY_NAMES = {
    { 1, "Ammo" }, { 2, "Ammo" }, { 4, "Soul Shards" }, { 8, "Leatherworking" }, { 16, "Inscription" },
    { 32, "Herbs" }, { 64, "Enchanting" }, { 128, "Engineering" }, { 512, "Gems" }, { 1024, "Mining" },
}
local function FamilyName(key)
    if key == 0 or key == nil then return nil end
    if key == "reagent" then return "Reagents" end
    if key == "unknown" then return "Type unknown" end
    if type(key) == "number" then
        for _, f in ipairs(FAMILY_NAMES) do
            if floor(key / f[1]) % 2 == 1 then return f[2] end
        end
    end
    return "Special"
end
-- general bags first, then special bags, the crafting bag last
local function FamilyRank(key)
    return key == "reagent" and 1e9 or tonumber(key) or 0
end

-- a category the settings turned off folds into Miscellaneous
local function On(key) return not db.catOff[key] end
local function Shown(cat) return (cat ~= "empty" and CATEGORY_LABEL[cat] and On(cat)) and cat or "misc" end

-- The Hearthstone category: the hearthstone and Forever's sleeping bag, whose rest pairs with the
-- inn. The bag is known by its name (lower case), as its item ID was not at hand.
local HEARTHSTONE_IDS = { [6948] = true }
local HEARTHSTONE_NAMES = { ["cozy sleeping bag"] = true }
local function IsHearthItem(info)
    if HEARTHSTONE_IDS[info.itemID] then return true end
    local link = info.hyperlink or info.itemLink
    local name = link and link:match("%[(.-)%]")
    return name ~= nil and HEARTHSTONE_NAMES[(strlower or string.lower)(name)] == true
end

-- The Waylaid Crates are filled with crafting materials and the game keeps them in the reagent bag,
-- but their item class is Consumable. They belong with the trade goods.
local function IsTradeCrate(id) return (id >= 248682 and id <= 248699) or (id >= 248702 and id <= 248713) end

local function CategoryOf(bag, info, quest)
    local _, _, _, equipLoc, _, classID = GetItemInfoInstant(info.itemID)
    if IsHearthItem(info) then return "hearthstone" end
    if bag == KEYRING or classID == CLASS.Key then return "key" end
    if classID == CLASS.Questitem or (quest and (quest.isQuestItem or quest.questID)) then return "quest" end
    if info.quality == 0 then return "junk" end
    if equipLoc == "INVTYPE_BAG" or equipLoc == "INVTYPE_QUIVER"
        or classID == CLASS.Container or classID == CLASS.Quiver then return "container" end
    if classID == CLASS.Projectile or equipLoc == "INVTYPE_AMMO" then return "ammo" end
    if classID == CLASS.Weapon or classID == CLASS.Armor
        or (equipLoc and equipLoc ~= "" and equipLoc ~= "INVTYPE_NON_EQUIP_IGNORE") then return "equipment" end
    if IsTradeCrate(info.itemID) then return "trade" end
    if classID == CLASS.Consumable then return "consumable" end
    if classID == CLASS.Tradegoods or classID == CLASS.Reagent or classID == CLASS.Gem
        or classID == CLASS.ItemEnhancement then return "trade" end
    if classID == CLASS.Recipe then return "recipe" end
    return "misc"
end

-- itemID -> how many, over every live item in the groups
local function TotalsOf(groups)
    local totals = {}
    for _, list in pairs(groups) do
        for _, e in ipairs(list) do
            local id = e.info.itemID
            totals[id] = (totals[id] or 0) + (e.info.stackCount or 1)
        end
    end
    return totals
end

local function NewGroups()
    local groups = {}
    for _, c in ipairs(CATEGORIES) do groups[c.key] = {} end
    return groups
end

-- Every bag's items and free space, live from the game. Returns
--   groups: category -> entries; emptyList: one entry per empty slot;
--   tiles: one per bag type (the first empty slot and how many); free; total;
local asked = {}   -- itemID -> when its data may be asked for again
local function CollectLive(bagList)
    local groups, emptyList, tiles, byKey = NewGroups(), {}, {}, {}
    local free, total, ready, missing = 0, 0, true, nil
    local mainFree, mainTotal = 0, 0   -- general bags only: what any item can go into
    local ammoSlots   -- quivers and ammo pouches
    for _, bag in ipairs(bagList) do
        local slots = SlotCount(bag)
        local reported, family
        if slots > 0 then reported, family = C_Container.GetContainerNumFreeSlots(bag) end
        local before = free
        if slots == 0 and bag > 0 and OWN_BAGS[bag] and C_Container.ContainerIDToInventoryID and GetInventoryItemID then
            local invSlot = C_Container.ContainerIDToInventoryID(bag)
            if invSlot and GetInventoryItemID("player", invSlot) then ready = false end
        end
        if bag ~= KEYRING then total = total + slots end
        local key = bag == REAGENT and "reagent" or (family or 0)
        local general = bag ~= KEYRING and key == 0
        if general then mainTotal = mainTotal + slots end
        for slot = 1, slots do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and info.itemID then
                local cat = CategoryOf(bag, info, C_Container.GetContainerItemQuestInfo(bag, slot))
                local e = MakeEntry(bag, slot, info, Shown(cat))
                e.category = cat
                e.live, e.family = true, key
                if inventory.features.junkProvider ~= "quality" and inventory.IsJunk(e) then e.cat, e.category, e.label = Shown("junk"), "junk", CATEGORY_LABEL[Shown("junk")] end
                tinsert(groups[e.cat], e)
            else
                local id = C_Container.GetContainerItemID and C_Container.GetContainerItemID(bag, slot)
                if info or id then
                    ready = false
                    -- An item the client has not seen yet has no data. Ask for it, once every few
                    -- seconds; its answer or the retry draws the window again.
                    if id then
                        missing = missing or {}
                        missing[id] = true
                        if C_Item.RequestLoadItemDataByID and (asked[id] or 0) <= GetTime() then
                            asked[id] = GetTime() + 2
                            C_Item.RequestLoadItemDataByID(id)
                        end
                    end
                end
            end
            if bag ~= KEYRING and not (info and info.itemID) then
                free = free + 1
                local e = EmptyEntry(bag, slot)
                e.live, e.family = true, key
                emptyList[#emptyList + 1] = e
                if general then mainFree = mainFree + 1 end
                local g = byKey[key]
                if not g then
                    g = { bag = bag, slot = slot, count = 0, key = key }
                    byKey[key] = g
                    tiles[#tiles + 1] = g
                end
                g.count = g.count + 1
            end
        end
        if bag ~= KEYRING and slots > 0 and reported ~= free - before then ready = false end
        if FamilyName(family) == "Ammo" then
            local name = family == 1 and "Quiver" or family == 2 and "Pouch" or "Ammo bags"
            ammoSlots = ammoSlots or { used = 0, total = 0, name = name, bags = {} }
            if ammoSlots.name ~= name then ammoSlots.name = "Ammo bags" end
            ammoSlots.bags[bag] = true
            ammoSlots.total = ammoSlots.total + slots
            ammoSlots.used = ammoSlots.used + slots - (free - before)
        end
    end
    -- the general bags' free space first, then special bags, the crafting bag last
    sort(tiles, function(a, b) return FamilyRank(a.key) < FamilyRank(b.key) end)
    return { groups = groups, emptyList = emptyList, tiles = tiles, free = free, total = total,
             mainFree = mainFree, mainTotal = mainTotal, live = true, ready = ready and total > 0,
             missing = missing, ammoSlots = ammoSlots }
end

--------------------------------------------------
-- 4. ITEM BUTTONS
--------------------------------------------------
local function Try(obj, method, ...)
    local f = obj[method]
    if f then pcall(f, obj, ...) end
end

local function HideBlizzardNew(b)
    -- Stopping an idle animation can light its flash. Keep the textures dark even if Blizzard
    -- updates the button again after it is shown.
    if b.newitemglowAnim and b.newitemglowAnim:IsPlaying() then b.newitemglowAnim:Stop() end
    if b.flashAnim and b.flashAnim:IsPlaying() then b.flashAnim:Stop() end
    for _, key in ipairs({ "NewItemTexture", "BattlepayItemTexture", "flash" }) do
        if b[key] then b[key]:SetAlpha(0) b[key]:Hide() end
    end
end

local function FreeTip(b)
    GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
    GameTooltip:SetText(b.bagkeeperFreeLabel)
    GameTooltip:AddLine(("%d free"):format(b.bagkeeperFreeCount), 1, 1, 1)
    if not b.bagkeeperCached then
        GameTooltip:AddLine("Drop an item here to put it in this bag.", P.warmGrey[1], P.warmGrey[2], P.warmGrey[3], true)
    end
    GameTooltip:Show()
end

-- Keep the entire highlight inside the button and above the slot rim. Both layers
-- stay below the item markers and leave the centre of the icon untouched.
local function HighlightRing(parent, inset, thickness, r, g, b, minAlpha, duration)
    local ring = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    ring:SetFrameLevel(parent:GetFrameLevel() + 2)
    ring:EnableMouse(false)
    ring:SetPoint("TOPLEFT", parent, "TOPLEFT", inset, -inset)
    ring:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -inset, inset)
    ring:SetBackdrop({ edgeFile = WHITE, edgeSize = thickness })
    ring:SetBackdropBorderColor(r, g, b, 1)
    local pulse = ring:CreateAnimationGroup()
    pulse:SetLooping("BOUNCE")
    local fade = pulse:CreateAnimation("Alpha")
    fade:SetFromAlpha(1)
    fade:SetToAlpha(minAlpha)
    fade:SetDuration(duration)
    fade:SetSmoothing("IN_OUT")
    ring:Hide()
    return ring, pulse
end

local function NewItemLight(b, ov)
    local art = "Interface\\AddOns\\Bagkeeper\\Art\\"
    local light = CreateFrame("Frame", nil, b)
    light:SetAllPoints()

    local inside = CreateFrame("Frame", nil, light)
    -- one level under the rim, so the rim keeps showing the quality color
    inside:SetFrameLevel(b:GetFrameLevel() + 1)
    inside:SetPoint("TOPLEFT", 1, -1)
    inside:SetPoint("BOTTOMRIGHT", -1, 1)
    inside:SetClipsChildren(true)

    local glow = inside:CreateTexture(nil, "ARTWORK")
    glow:SetAllPoints()
    glow:SetTexture(art .. "Glow.tga")
    glow:SetBlendMode("ADD")
    local breathe = glow:CreateAnimationGroup()
    breathe:SetLooping("BOUNCE")
    local dim = breathe:CreateAnimation("Alpha")
    dim:SetFromAlpha(1)
    dim:SetToAlpha(0.45)
    dim:SetDuration(1.2)
    dim:SetSmoothing("IN_OUT")

    local sheen = inside:CreateTexture(nil, "ARTWORK", nil, 1)
    sheen:SetSize(SLOT - 2, SLOT - 2)
    sheen:SetPoint("LEFT", 1 - SLOT, 0)
    sheen:SetTexture(art .. "Sheen.tga")
    sheen:SetBlendMode("ADD")
    local sweep = sheen:CreateAnimationGroup()
    sweep:SetLooping("REPEAT")
    local cross = sweep:CreateAnimation("Translation")
    cross:SetOffset(2 * (SLOT - 1), 0)
    cross:SetDuration(0.7)
    cross:SetEndDelay(1.7)

    local flash = inside:CreateTexture(nil, "ARTWORK", nil, 2)
    flash:SetSize(SLOT * 2, SLOT * 2)
    flash:SetPoint("CENTER")
    flash:SetAtlas("bags-glow-flash")
    flash:SetBlendMode("ADD")
    flash:SetAlpha(0)
    local pop = flash:CreateAnimationGroup()
    pop:SetToFinalAlpha(true)
    local fade = pop:CreateAnimation("Alpha")
    fade:SetFromAlpha(1)
    fade:SetToAlpha(0)
    fade:SetDuration(0.6)
    fade:SetSmoothing("OUT")

    local above = CreateFrame("Frame", nil, light)
    -- over the rim and under the item markers
    above:SetFrameLevel(ov:GetFrameLevel() + 2)
    above:SetAllPoints()
    local spark = above:CreateTexture(nil, "ARTWORK")
    spark:SetSize(23, 23)
    spark:SetPoint("CENTER", above, "TOPRIGHT", -2.5, -2.5)
    spark:SetTexture(art .. "Spark.tga")
    spark:SetBlendMode("ADD")
    spark:SetVertexColor(1, 0.94, 0.75)
    local twinkle = spark:CreateAnimationGroup()
    twinkle:SetLooping("BOUNCE")
    local grow = twinkle:CreateAnimation("Scale")
    grow:SetScaleFrom(0.55, 0.55)
    grow:SetScaleTo(1.1, 1.1)
    local turn = twinkle:CreateAnimation("Rotation")
    turn:SetDegrees(-45)
    local brighten = twinkle:CreateAnimation("Alpha")
    brighten:SetFromAlpha(0.5)
    brighten:SetToAlpha(1)
    for _, part in ipairs({ grow, turn, brighten }) do
        part:SetDuration(0.8)
        part:SetSmoothing("IN_OUT")
    end

    local groups = { breathe, sweep, pop, twinkle }
    light:SetScript("OnShow", function()
        for _, group in ipairs(groups) do group:Play() end
    end)
    light:SetScript("OnHide", function()
        for _, group in ipairs(groups) do
            if group:IsPlaying() then group:Stop() end
        end
    end)
    light.glow = glow
    light:Hide()
    return light
end

local function SkinButton(b)
    if b.bagkeeperSkinned then return end
    b.bagkeeperSkinned = true
    b:SetSize(SLOT, SLOT)
    b.bagkeeperIcon = b.icon or b.Icon or (b.GetItemButtonIconTexture and b:GetItemButtonIconTexture())
    -- the slot's own ground, seen when it is empty
    b.bagkeeperBg = b:CreateTexture(nil, "BACKGROUND", nil, -2)
    b.bagkeeperBg:SetAllPoints()
    -- the rim, on an overlay so it draws over the icon
    local ov = CreateFrame("Frame", nil, b)
    ov:SetAllPoints()
    ov:SetFrameLevel(b:GetFrameLevel() + 2)
    b.bagkeeperRim = CreateFrame("Frame", nil, ov, "BackdropTemplate")
    local ilvl = ov:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
    ilvl:SetPoint("BOTTOMLEFT", 3, 3)
    b.bagkeeperLevel = ilvl
    local free = ov:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    free:SetPoint("CENTER")
    free:SetTextColor(P.bronze5[1], P.bronze5[2], P.bronze5[3])
    free:Hide()
    b.bagkeeperFree = free
    -- Junk: the gold coin in the corner, as the default bags show it, but always (theirs only while
    -- a merchant is open). On its own level so the rim never covers it.
    local marks = CreateFrame("Frame", nil, ov)
    marks:SetAllPoints()
    marks:SetFrameLevel(ov:GetFrameLevel() + 3)
    local junk = marks:CreateTexture(nil, "OVERLAY")
    junk:SetPoint("TOPLEFT", 1, -1)
    junk:SetAtlas("bags-junkcoin", true)
    if not junk:GetAtlas() then
        junk:SetTexture("Interface\\MoneyFrame\\UI-GoldIcon")
        junk:SetSize(14, 14)
    end
    junk:Hide()
    b.bagkeeperJunk = junk
    b.bagkeeperBound = marks:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
    b.bagkeeperBound:SetPoint("TOPRIGHT", -2, -2)
    b.bagkeeperBound:SetText("B")
    b.bagkeeperGearMark = marks:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
    b.bagkeeperGearMark:SetPoint("TOPLEFT", 2, -2)
    b.bagkeeperGearMark:SetTextColor(0.45, 1, 0.45)
    b.bagkeeperBound:Hide()
    b.bagkeeperNew = NewItemLight(b, ov)
    b.bagkeeperHit, b.bagkeeperHitPulse = HighlightRing(ov, 3, 1, 1, 1, 1, 0.65, 0.5)
    if b.UpdateNewItem then hooksecurefunc(b, "UpdateNewItem", HideBlizzardNew) end
    b:HookScript("OnShow", HideBlizzardNew)
    b:HookScript("OnHide", function(self)
        self.bagkeeperNew:Hide()
        self.bagkeeperHitPulse:Stop()
        self.bagkeeperHit:Hide()
        if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end)
    b:HookScript("OnEnter", function(self)
        if self.bagkeeperBankSlot then
            -- a bank bag slot with no bag in it
            if not C_Container.GetContainerItemInfo(self:GetBagID(), self:GetID()) then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetText("Empty bank bag slot")
                GameTooltip:AddLine("Drag a bag here to use it in your bank.", 1, 1, 1, true)
                GameTooltip:Show()
            end
        elseif self.bagkeeperFreeCount and not self.bagkeeperCached then
            FreeTip(self)
        end
    end)
end

-- a slot's look for the theme: rim, flat or Blizzard's own
local function ApplySlotStyle(b, style)
    b.bagkeeperStyle = style
    local rim, icon, bg = b.bagkeeperRim, b.bagkeeperIcon, b.bagkeeperBg
    if style == "blizzard" then
        rim:Hide()
        bg:SetAtlas("bags-item-slot64")
        bg:SetVertexColor(1, 1, 1, 1)
        if icon then
            icon:ClearAllPoints()
            icon:SetAllPoints(b)
        end
        return
    end
    local def = style == "flat" and SLOT_FLAT or SLOT_RIM
    rim:ClearAllPoints()
    rim:SetPoint("TOPLEFT", -def.outset, def.outset)
    rim:SetPoint("BOTTOMRIGHT", def.outset, -def.outset)
    rim:SetBackdrop({ edgeFile = def.file, edgeSize = def.edge })
    rim:Show()
    bg:SetColorTexture(P.ground[1], P.ground[2], P.ground[3], 0.75)
    if icon then
        icon:ClearAllPoints()
        icon:SetPoint("TOPLEFT", 1, -1)
        icon:SetPoint("BOTTOMRIGHT", -1, 1)
    end
end

local function NewLiveButton(holder, slot)
    local b = CreateFrame("ItemButton", nil, holder, "ContainerFrameItemButtonTemplate")
    b:SetID(slot)
    SkinButton(b)
    b:Hide()
    return b
end

-- a saved bank item, away from the banker: a picture with its tooltip; shift-click links it
local function NewCachedButton(parent)
    local b = CreateFrame("ItemButton", nil, parent)
    b.bagkeeperCached = true
    SkinButton(b)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetScript("OnEnter", function(self)
        if self.bagkeeperFreeCount then FreeTip(self) return end
        if not self.bagkeeperLink then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetHyperlink(self.bagkeeperLink)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:SetScript("OnClick", function(self)
        if self.bagkeeperLink and IsModifiedClick() then HandleModifiedItemClick(self.bagkeeperLink) end
    end)
    b:Hide()
    return b
end

local function Holder(list, parent, bag)
    local h = list[bag]
    if not h then
        h = CreateFrame("Frame", nil, parent)
        h:SetSize(1, 1)
        h:SetPoint("TOPLEFT")
        h:SetID(bag)
        list[bag] = h
    end
    return h
end

local function ItemLevelText(b, entry)
    local fs = b.bagkeeperLevel
    if not (db.itemLevel and GetDetailedItemLevelInfo and entry and (entry.classID == CLASS.Weapon or entry.classID == CLASS.Armor)
        and entry.info and entry.info.hyperlink) then
        fs:Hide()
        return
    end
    local level = ItemLevelOf(entry.info)
    if level <= 1 then fs:Hide() return end
    local r, g, bl = C_Item.GetItemQualityColor(entry.info.quality or 1)
    fs:SetText(level)
    if inventory.features.qualityText then fs:SetTextColor(r, g, bl) else fs:SetTextColor(1,1,1) end
    fs:Show()
end

local function Dress(b, info, entry)
    local t = Theme()
    if b.bagkeeperStyle ~= t.slot then ApplySlotStyle(b, t.slot) end
    local normal = b:GetNormalTexture()
    if t.slot == "blizzard" then
        -- Blizzard's slot frame and quality glow, as its own bags have them
        if b.IconBorder then b.IconBorder:SetAlpha(db.rarity and info and (info.quality or 0) >= 2 and 1 or 0) end
        if normal then normal:SetAlpha(1) end
        if b.bagkeeperIcon then b.bagkeeperIcon:SetTexCoord(0, 1, 0, 1) end
    else
        -- Bagkeeper's rim replaces Blizzard's quality glow and slot frame
        if b.IconBorder then b.IconBorder:SetAlpha(0) end
        if normal then normal:SetAlpha(0) end
        if b.bagkeeperIcon then b.bagkeeperIcon:SetTexCoord(0.07, 0.93, 0.07, 0.93) end
        local quality = info and info.quality
        local base = t.slot == "flat" and P.bronze2 or P.bronze3
        local r, g, bl, a = base[1], base[2], base[3], 1
        if db.rarity and quality and quality >= 2 then
            r, g, bl = C_Item.GetItemQualityColor(quality)
        elseif not info then
            a = 0.55   -- empty slots: a quieter rim
        end
        b.bagkeeperRim:SetBackdropBorderColor(r, g, bl, a)
    end
    ItemLevelText(b, entry)
    local junk = inventory.IsJunk(entry)
    b.bagkeeperJunk:SetShown(junk and info and not info.hasNoValue or false)
    b.bagkeeperBound:SetShown(db.boundMark and info and info.isBound or false)
    local status = ""
    if entry and info and (entry.classID == CLASS.Weapon or entry.classID == CLASS.Armor) and info.quality ~= 0 then
        if db.upgradeMark and inventory.Upgrade(entry) then status = "↑" end
        if db.setMark and inventory.InSet(entry) then status = status .. "S" end
    end
    b.bagkeeperGearMark:SetText(status)
    inventory.MasqueButton(b)
    inventory.PaintWidgets(b,entry)
    if db.greyJunk and junk and b.bagkeeperIcon then b.bagkeeperIcon:SetDesaturated(true) end
    local isNew = db.flashNew and entry and entry.isNew or false
    if isNew then
        local r, g, bl = 1, 1, 1
        local quality = info and info.quality or 0
        if db.rarity and quality >= 2 then r, g, bl = C_Item.GetItemQualityColor(quality) end
        b.bagkeeperNew.glow:SetVertexColor(r + (1 - r) * 0.2, g + (1 - g) * 0.2, bl + (1 - bl) * 0.2)
    end
    b.bagkeeperNew:SetShown(isNew)
end

-- Both kinds of button can be filled again with an empty slot. Reset the template's state too.
local function FillItem(b, info)
    local texture = info and info.iconFileID
    if ClearItemButtonOverlay then pcall(ClearItemButtonOverlay, b) end
    Try(b, "SetHasItem", texture)
    if b.SetItemButtonTexture then b:SetItemButtonTexture(texture)
    elseif SetItemButtonTexture then SetItemButtonTexture(b, texture) end
    Try(b, "SyncAppearanceWithHasItem")
    if SetItemButtonQuality then
        pcall(SetItemButtonQuality, b, info and info.quality, info and info.hyperlink, false, info and info.isBound)
    end
    if SetItemButtonCount then pcall(SetItemButtonCount, b, info and info.stackCount) end
    if SetItemButtonDesaturated then SetItemButtonDesaturated(b, info and info.isLocked or false) end
    Try(b, "SetMatchesSearch", true)
    for _, key in ipairs({ "searchOverlay", "ItemContextOverlay", "JunkIcon", "UpgradeIcon", "IconQuestTexture", "BagIndicator" }) do
        if b[key] then b[key]:Hide() end
    end
    if not info and b.IconOverlay then b.IconOverlay:Hide() end
    if b.IconBorder and not (info and info.quality) then b.IconBorder:Hide() end
    if b.bagkeeperIcon then b.bagkeeperIcon:SetVertexColor(1, 1, 1) end
    HideBlizzardNew(b)
end

local function FillLive(b, info, entry)
    FillItem(b, info)
    if info then
        Try(b, "UpdateCooldown", info.iconFileID)
    elseif b.Cooldown then
        Try(b.Cooldown, "Clear")
        b.Cooldown:Hide()
    end
    if not (InputUtil and InputUtil.IsGamepadUIEnabled and InputUtil.IsGamepadUIEnabled()) then
        Try(b, "SetReadable", info and info.isReadable or false)
    end
    if b.UpdateQuestItem then
        local q = info and C_Container.GetContainerItemQuestInfo(b:GetBagID(), b:GetID())
        Try(b, "UpdateQuestItem", q and q.isQuestItem, q and q.questID, q and q.isActive)
    end
    Dress(b, info, entry)
end

local function FillCached(b, info, entry)
    b.bagkeeperLink = info and info.hyperlink
    FillItem(b, info)
    Dress(b, info, entry)
end

--------------------------------------------------
-- 5. WINDOW SKINS
-- Every window carries all four looks and shows the chosen one, so the theme switches live.
--------------------------------------------------
local themed = {}   -- windows to restyle when the theme changes: { frame, apply }

local function BuildSkin(f)
    local s = {}
    -- FlareUI: the game's rock tile in warm dark bronze, a glow under the title, a shade toward the
    -- bottom (Settings\Panel.lua BuildWindow); Forever: the same rock as it is
    s.art = f:CreateTexture(nil, "BACKGROUND", nil, 1)
    s.art:SetTexture(ROCK, "REPEAT", "REPEAT")
    s.art:SetHorizTile(true)
    s.art:SetVertTile(true)
    s.wash = f:CreateTexture(nil, "BACKGROUND", nil, 2)
    s.wash:SetAllPoints(s.art)
    s.glow = f:CreateTexture(nil, "BACKGROUND", nil, 3)
    s.glow:SetPoint("TOPLEFT", s.art)
    s.glow:SetPoint("TOPRIGHT", s.art)
    s.glow:SetHeight(140)
    s.glow:SetColorTexture(1, 1, 1)
    s.glow:SetGradient("VERTICAL", CreateColor(0.55, 0.41, 0.22, 0), CreateColor(0.55, 0.41, 0.22, 0.20))
    s.shade = f:CreateTexture(nil, "BACKGROUND", nil, 3)
    s.shade:SetPoint("BOTTOMLEFT", s.art)
    s.shade:SetPoint("BOTTOMRIGHT", s.art)
    s.shade:SetHeight(160)
    s.shade:SetColorTexture(1, 1, 1)
    s.shade:SetGradient("VERTICAL", CreateColor(0, 0, 0, 0.45), CreateColor(0, 0, 0, 0))
    local function FitShading(_, _, height)
        local inside = max(1, (height or 0) - 6)
        s.glow:SetHeight(min(140, inside))
        s.shade:SetHeight(min(160, inside))
    end
    f:HookScript("OnSizeChanged", FitShading)
    FitShading(f, nil, f:GetHeight())
    -- Modern: FlareUI's window gradient, warm dark top to near black (Core.lua ns.WINDOW_STYLE)
    s.flat = f:CreateTexture(nil, "BACKGROUND", nil, 1)
    s.flat:SetPoint("TOPLEFT", 2, -2)
    s.flat:SetPoint("BOTTOMRIGHT", -2, 2)
    s.flat:SetColorTexture(1, 1, 1)
    s.flat:SetGradient("VERTICAL", CreateColor(0.015, 0.015, 0.015, 0.96), CreateColor(0.085, 0.075, 0.060, 0.96))
    -- Forever: the character select's heavy bronze frame, stretched past the edges as Blizzard draws
    -- it, rivets top left and bottom right (FlareUI Settings\Panel.lua TryFrame)
    if heavyOK then
        local h = CreateFrame("Frame", nil, f)
        h:SetAllPoints()
        h:SetFrameLevel(f:GetFrameLevel() + 30)
        local edge = h:CreateTexture(nil, "BORDER")
        edge:SetAtlas("heavybronze-frame-basic")
        edge:SetPoint("TOPLEFT", -9, 15)
        edge:SetPoint("BOTTOMRIGHT", 9, -15)
        for _, c in ipairs({ { "TL", "TOPLEFT" }, { "BR", "BOTTOMRIGHT" } }) do
            local t = h:CreateTexture(nil, "ARTWORK")
            t:SetAtlas("heavybronze-horz-cornerbracket-" .. c[1], true)
            t:SetPoint(c[2], edge, c[2])
        end
        h:Hide()
        s.heavy = h
    end
    -- Blizzard: its own window, under everything else in the frame
    local ok, blizz = pcall(CreateFrame, "Frame", nil, f, "ButtonFrameTemplate")
    if ok and blizz then
        blizz:SetAllPoints()
        blizz:SetFrameLevel(f:GetFrameLevel())
        -- the template puts its border at frame level 500, over the title and the close button
        blizz.NineSlice:SetFrameLevel(f:GetFrameLevel() + 1)
        blizz:EnableMouse(false)
        if ButtonFrameTemplate_HidePortrait then pcall(ButtonFrameTemplate_HidePortrait, blizz) end
        if ButtonFrameTemplate_HideButtonBar then pcall(ButtonFrameTemplate_HideButtonBar, blizz) end
        if blizz.Inset then blizz.Inset:Hide() end
        if blizz.CloseButton then blizz.CloseButton:Hide() end
        blizz:Hide()
        s.blizz = blizz
        blizzOK = true
    end
    f.bagkeeperSkin = s
end

local function ApplySkin(f)
    local s, t = f.bagkeeperSkin, Theme()
    if t.border then
        f:SetBackdrop({ edgeFile = t.border.file, edgeSize = t.border.edge })
        f:SetBackdropBorderColor(t.borderColor[1], t.borderColor[2], t.borderColor[3], 1)
    else
        f:SetBackdrop(nil)
    end
    local rock = t.bg == "rock" or t.bg == "natural"
    s.art:SetShown(rock)
    s.wash:SetShown(rock)
    s.glow:SetShown(t.bg == "rock")
    s.shade:SetShown(rock)
    if rock then
        s.art:ClearAllPoints()
        -- under the heavy frame's top and bottom bars; inside the border otherwise
        local under = t.heavy and 8 or -3
        s.art:SetPoint("TOPLEFT", 3, under)
        s.art:SetPoint("BOTTOMRIGHT", -3, -under)
        local natural = t.bg == "natural"
        s.art:SetDesaturated(not natural)
        if natural then s.art:SetVertexColor(1, 1, 1) else s.art:SetVertexColor(P.bronze5[1], P.bronze5[2], P.bronze5[3]) end
        s.wash:SetColorTexture(0.05, 0.038, 0.026, natural and 0.35 or 0.55)
    end
    s.flat:SetShown(t.bg == "flat")
    if s.heavy then s.heavy:SetShown(t.heavy == true) end
    if s.blizz then s.blizz:SetShown(t.blizzard == true) end
    if t.heavy then f:SetClampRectInsets(-9, 9, 15, -15) else f:SetClampRectInsets(0, 0, 0, 0) end
end

-- the close button in each theme's spot: on the heavy frame's corner, Blizzard's own spot, or the
-- title bar's end
local function PlaceClose(close, f, t)
    close:ClearAllPoints()
    if t.blizzard then
        close:SetPoint("TOPRIGHT", f, "TOPRIGHT", 1, 0)
    elseif t.heavy then
        close:SetPoint("TOPRIGHT", f, "TOPRIGHT", 7, 13)
    else
        close:SetPoint("RIGHT", f, "TOPRIGHT", -5, RowY(t))
    end
end

--------------------------------------------------
-- 6. SHARED PIECES: dividers, small buttons, the gear
--------------------------------------------------
local function Divider(parent)
    local d = parent:CreateTexture(nil, "ARTWORK")
    d:SetHeight(1)
    d:SetColorTexture(P.bronze2[1], P.bronze2[2], P.bronze2[3], 0.6)
    return d
end

local function PlaceDivider(d, parent, anchor, y)
    d:ClearAllPoints()
    d:SetPoint(anchor .. "LEFT", parent, anchor .. "LEFT", 4, y)
    d:SetPoint(anchor .. "RIGHT", parent, anchor .. "RIGHT", -4, y)
    d:SetShown(not Theme().blizzard)
end

local function ShowTip(owner, text, anchor)
    if not text then return end
    GameTooltip:SetOwner(owner, anchor or "ANCHOR_RIGHT")
    GameTooltip:SetText(text, 1, 1, 1, 1, true)
    GameTooltip:Show()
end

-- a small dark button with a thin edge; selected ones light up
local smallButtons = {}

local function Gradient(tex, orientation, from, to)
    tex:SetGradient(orientation, CreateColor(from[1], from[2], from[3], from[4] or 1),
                                 CreateColor(to[1], to[2], to[3], to[4] or 1))
end

local function Fill(b, inset)
    local fill = b:CreateTexture(nil, "BACKGROUND")
    fill:SetPoint("TOPLEFT", inset, -inset)
    fill:SetPoint("BOTTOMRIGHT", -inset, inset)
    fill:SetColorTexture(1, 1, 1)
    return fill
end

local function ThreePieces(b)
    local parts = { left = b:CreateTexture(nil, "BACKGROUND"), mid = b:CreateTexture(nil, "BACKGROUND"),
                    right = b:CreateTexture(nil, "BACKGROUND"), glow = b:CreateTexture(nil, "ARTWORK") }
    parts.mid:SetPoint("TOPLEFT", parts.left, "TOPRIGHT")
    parts.mid:SetPoint("BOTTOMRIGHT", parts.right, "BOTTOMLEFT")
    parts.glow:SetBlendMode("ADD")
    return parts
end

local FACE = {
    flat = { backdrop = { bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 } },
    filled = {
        backdrop = { edgeFile = WHITE, edgeSize = 1 },
        normal   = { top = { 0.23, 0.18, 0.10 }, bottom = { 0.14, 0.11, 0.06 }, edge = P.bronze2, text = P.bronze5 },
        hover    = { top = { 0.30, 0.23, 0.13 }, bottom = { 0.18, 0.13, 0.08 }, edge = P.bronze2, text = P.white },
        pressed  = { top = { 0.11, 0.09, 0.05 }, bottom = { 0.17, 0.13, 0.07 }, edge = P.bronze2, text = P.white },
        selected = { top = { 0.65, 0.49, 0.27 }, bottom = { 0.42, 0.31, 0.16 }, edge = P.bronze5, text = P.white },
        disabled = { top = { 0.14, 0.11, 0.06 }, bottom = { 0.09, 0.07, 0.04 }, edge = P.bronze1, text = P.warmGrey },
    },
    thinplate = {
        backdrop = { edgeFile = THIN_BORDER.file, edgeSize = THIN_BORDER.edge },
        normal   = { "VERTICAL", { 0.11, 0.08, 0.05 }, { 0.24, 0.18, 0.11 }, edge = P.bronze3, text = P.goldHighlight },
        hover    = { "VERTICAL", { 0.16, 0.12, 0.06 }, { 0.33, 0.25, 0.12 }, edge = P.edgeHover, text = P.white },
        pressed  = { "VERTICAL", { 0.16, 0.12, 0.07 }, { 0.09, 0.07, 0.04 }, edge = P.edgeHover, text = P.white },
        selected = { "HORIZONTAL", { 0.80, 0.60, 0.34, 0.8 }, { 0.32, 0.24, 0.13, 0.55 }, edge = P.goldOn, text = P.white },
        disabled = { "VERTICAL", { 0.05, 0.04, 0.03, 0.6 }, { 0.05, 0.04, 0.03, 0.6 }, edge = P.bronze2, text = P.warmGrey },
    },
    red = { suffix = { pressed = "-Pressed", disabled = "-Disabled" }, glow = { hover = 0.18, selected = 0.32 } },
    panel = { file = "Interface\\Buttons\\UI-Panel-Button-", suffix = { pressed = "Down", disabled = "Disabled" } },
}

local function TextColor(b, c)
    b.text:SetTextColor(c[1], c[2], c[3])
end

function FACE.flat.paint(b, _, _, hover)
    local t = Theme()
    local edge = t.blizzard and P.grey or P.bronze2
    local text = t.accent
    if b.selected then edge, text = P.goldOn, P.goldOn
    elseif hover then
        edge, text = (t.blizzard and P.gold or P.bronze4), (t.blizzard and P.white or P.bronze5)
    end
    b:SetBackdropColor(P.ground[1], P.ground[2], P.ground[3], 0.8)
    b:SetBackdropBorderColor(edge[1], edge[2], edge[3], 1)
    TextColor(b, text)
end

function FACE.filled.build(b)
    local shine = b:CreateTexture(nil, "ARTWORK")
    shine:SetPoint("TOPLEFT", 1, -1)
    shine:SetPoint("TOPRIGHT", -1, -1)
    shine:SetHeight(1)
    shine:SetColorTexture(P.goldHighlight[1], P.goldHighlight[2], P.goldHighlight[3], 0.18)
    return { fill = Fill(b, 1), shine = shine }
end

function FACE.filled.paint(b, state, parts)
    local c = FACE.filled[state]
    Gradient(parts.fill, "VERTICAL", c.bottom, c.top)
    b:SetBackdropBorderColor(c.edge[1], c.edge[2], c.edge[3], 1)
    TextColor(b, c.text)
end

function FACE.thinplate.build(b)
    return { fill = Fill(b, 3) }
end

function FACE.thinplate.paint(b, state, parts)
    local c = FACE.thinplate[state]
    Gradient(parts.fill, c[1], c[2], c[3])
    b:SetBackdropBorderColor(c.edge[1], c.edge[2], c.edge[3], 1)
    TextColor(b, c.text)
end

function FACE.red.build(b)
    local parts = ThreePieces(b)
    parts.mid:SetHorizTile(true)
    parts.glow:SetPoint("TOPLEFT", 3, -3)
    parts.glow:SetPoint("BOTTOMRIGHT", -3, 3)
    parts.glow:SetColorTexture(1, 0.25, 0.1)
    return parts
end

function FACE.red.paint(b, state, parts)
    local suffix = FACE.red.suffix[state] or ""
    local height = b:GetHeight()
    local margin, cap = height * 9 / 110, height * 114 / 110
    parts.left:SetAtlas("128-RedButton-Left" .. suffix)
    parts.mid:SetAtlas("_128-RedButton-Center" .. suffix)
    parts.right:SetAtlas("128-RedButton-Right" .. suffix)
    parts.right:SetTexCoord(1 - 114 / 292, 1, 0, 1)
    parts.left:ClearAllPoints()
    parts.left:SetPoint("TOPLEFT", -margin, margin)
    parts.left:SetSize(cap, height + 2 * margin)
    parts.right:ClearAllPoints()
    parts.right:SetPoint("TOPRIGHT", margin, margin)
    parts.right:SetSize(cap, height + 2 * margin)
    parts.glow:SetAlpha(FACE.red.glow[state] or 0)
    TextColor(b, state == "normal" and P.gold or state == "disabled" and P.grey or P.white)
end

function FACE.panel.build(b)
    local parts = ThreePieces(b)
    parts.left:SetPoint("TOPLEFT", 0, 1)
    parts.left:SetPoint("BOTTOMLEFT", 0, -1)
    parts.left:SetWidth(12)
    parts.right:SetPoint("TOPRIGHT", 0, 1)
    parts.right:SetPoint("BOTTOMRIGHT", 0, -1)
    parts.right:SetWidth(12)
    parts.glow:SetPoint("TOPLEFT", 0, 1)
    parts.glow:SetPoint("BOTTOMRIGHT", 0, -1)
    parts.glow:SetTexture(FACE.panel.file .. "Highlight")
    parts.glow:SetTexCoord(0, 0.625, 0, 0.6875)
    return parts
end

function FACE.panel.paint(b, state, parts)
    local file = FACE.panel.file .. (FACE.panel.suffix[state] or "Up")
    parts.left:SetTexture(file)
    parts.left:SetTexCoord(0, 0.09375, 0, 0.6875)
    parts.mid:SetTexture(file)
    parts.mid:SetTexCoord(0.09375, 0.53125, 0, 0.6875)
    parts.right:SetTexture(file)
    parts.right:SetTexCoord(0.53125, 0.625, 0, 0.6875)
    parts.glow:SetShown(state == "hover" or state == "selected")
    TextColor(b, state == "normal" and P.gold or state == "disabled" and P.grey or P.white)
end

local function PaintSmall(b, hover)
    local look = b.kind == "row" and "flat" or Theme().button
    local face = FACE[look]
    if b.look ~= look then
        for name, parts in pairs(b.faces) do
            for _, region in pairs(parts) do region:SetShown(name == look) end
        end
        b.faces[look] = b.faces[look] or (face.build and face.build(b) or {})
        b:SetBackdrop(face.backdrop)
        b.look = look
    end
    local state = not b:IsEnabled() and "disabled" or b.down and "pressed" or b.selected and "selected"
        or hover and "hover" or "normal"
    face.paint(b, state, b.faces[look], hover)
end

local function SmallButton(parent, text, width, kind)
    local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
    b:SetSize(width, 20)
    b.kind, b.faces = kind, {}
    local fs = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    fs:SetPoint("CENTER")
    fs:SetText(text)
    b.text = fs
    b:SetScript("OnEnter", function(self)
        PaintSmall(self, true)
        ShowTip(self, self.tip, "ANCHOR_BOTTOM")
    end)
    b:SetScript("OnLeave", function(self)
        PaintSmall(self, false)
        GameTooltip:Hide()
    end)
    b:SetScript("OnMouseDown", function(self)
        if not self:IsEnabled() then return end
        self.down = true
        PaintSmall(self, true)
    end)
    b:SetScript("OnMouseUp", function(self)
        self.down = nil
        PaintSmall(self, self:IsMouseOver())
    end)
    local function Repaint(self)
        self.down = nil
        PaintSmall(self, self:IsVisible() and self:IsMouseOver())
    end
    b:SetScript("OnHide", Repaint)
    b:SetScript("OnEnable", Repaint)
    b:SetScript("OnDisable", Repaint)
    b:HookScript("OnSizeChanged", Repaint)
    PaintSmall(b, false)
    smallButtons[#smallButtons + 1] = b
    return b
end
inventory.SmallButton = SmallButton

local accentTexts = {}   -- titles and section names: the theme's accent colour
local function Accent(fs)
    accentTexts[#accentTexts + 1] = fs
    local c = Theme().accent
    fs:SetTextColor(c[1], c[2], c[3])
    return fs
end

local OpenSettings   -- section 10

local gears = {}
local function PaintGear(b, hover)
    local c = Theme().accent
    local lift = hover and 0.2 or 0
    b.icon:SetVertexColor(min(1, c[1] + lift), min(1, c[2] + lift), min(1, c[3] + lift))
end

local function GearButton(parent)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(18, 18)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.icon:SetTexture(GEAR)
    b:SetScript("OnEnter", function(self)
        PaintGear(self, true)
        ShowTip(self, "Settings\nRight-click for inventory tools", "ANCHOR_BOTTOM")
    end)
    b:SetScript("OnLeave", function(self)
        PaintGear(self, false)
        GameTooltip:Hide()
    end)
    b:SetScript("OnClick", function() OpenSettings() end)
    PaintGear(b, false)
    gears[#gears + 1] = b
    return b
end

--------------------------------------------------
-- 7. ITEM WINDOWS
-- One builder for both windows: the skin, a title bar with search and the gear, the grid and a
-- footer. Each window brings its own Collect / ButtonFor / FillButton / TileFor / UpdateFooter.
--------------------------------------------------
local View = {}
View.__index = View

local function ContentWidth(cols)
    local m = M()
    return cols * m.S + (cols - 1) * m.G
end
local function WindowWidth(cols) return PAD * 2 + ContentWidth(cols) end
-- gridH: the grid's height in pixels (rows can sit further apart when categories start new rows)
local function WindowHeight(gridH, foot)
    local m = M()
    return Theme().topH + 6 + gridH + 8 + (foot or m.foot)
end

local function SavePosition(f, cfg, key)
    local point, _, relPoint, x, y = f:GetPoint(1)
    if point then cfg[key] = { point, relPoint, x, y } end
end

local function RestorePosition(f, cfg, key, fallback)
    local p = cfg[key]
    f:ClearAllPoints()
    if not (type(p[1]) == "string" and type(p[2]) == "string" and type(p[3]) == "number"
        and type(p[4]) == "number" and pcall(f.SetPoint, f, p[1], UIParent, p[2], p[3], p[4])) then
        p = CopyTable(fallback)
        cfg[key] = p
        f:SetPoint(p[1], UIParent, p[2], p[3], p[4])
    end
end

function View:ApplyGeometry()
    if InCombatLockdown() then self.geometryPending = true return end
    self.geometryPending = nil
    self.frame:SetScale(db.scale)
    self.frame:SetWidth(WindowWidth(self.cfg.columns))
    RestorePosition(self.frame, self.cfg, "point", self.cfg == db and DEFAULTS.point or DEFAULTS.bankWindow.point)
end

-- the title bar's pieces for the theme: Blizzard's title sits centred in its title strip with the
-- search row below; the others keep everything on one row
function View:ApplyTheme()
    if InCombatLockdown() then self.themePending = true return end
    self.themePending = nil
    local t = Theme()
    local f, top = self.frame, self.top
    ApplySkin(f)
    top:SetHeight(t.topH)
    local y = RowY(t)
    PlaceClose(self.close, f, t)
    self.title:ClearAllPoints()
    self.gear:ClearAllPoints()
    if t.blizzard then
        self.title:SetPoint("TOP", f, "TOP", 0, -5)
        self.gear:SetPoint("RIGHT", f, "TOPRIGHT", -PAD - 2, y)
    elseif t.heavy then
        self.title:SetPoint("LEFT", f, "TOPLEFT", PAD + 2, y)
        self.gear:SetPoint("RIGHT", f, "TOPRIGHT", -PAD - 2, y)
    else
        self.title:SetPoint("LEFT", f, "TOPLEFT", PAD + 2, y)
        self.gear:SetPoint("RIGHT", self.close, "LEFT", -4, 0)
    end
    local lead = self.bankButton
    if lead then
        lead:ClearAllPoints()
        if t.blizzard then lead:SetPoint("LEFT", f, "TOPLEFT", PAD + 2, y)
        else lead:SetPoint("LEFT", self.title, "RIGHT", 10, 0) end
    end
    if lead then lead:SetShown(inventory.features.showBankButton) end
    self.search:SetShown(inventory.features.showSearch)
    if not inventory.features.showSearch and self.search:GetText() ~= "" then self.search:SetText("") end
    self.search:ClearAllPoints()
    if lead and inventory.features.showBankButton then
        self.search:SetPoint("LEFT", lead, "RIGHT", 14, 0)
    elseif t.blizzard then
        self.search:SetPoint("LEFT", f, "TOPLEFT", PAD + 8, y)
    else
        self.search:SetPoint("LEFT", self.title, "RIGHT", 14, 0)
    end
    -- Blizzard's search box art, or a dark field with a thin bronze edge
    for _, key in ipairs({ "Left", "Right", "Middle", "Mid" }) do
        if self.search[key] then self.search[key]:SetAlpha(t.blizzard and 1 or 0) end
    end
    self.searchField:SetShown(not t.blizzard and inventory.features.showSearch)
    self.toolbarLift = t.toolbarLift
    self.narrow = ContentWidth(self.cfg.columns) < 280
    inventory.Toolbar(self)
    inventory.SkinChanged(f)
    PlaceDivider(self.topDivider, f, "TOP", -t.topH)
    PlaceDivider(self.footDivider, f, "BOTTOM", M().foot)
    self.grid:ClearAllPoints()
    self.grid:SetPoint("TOPLEFT", PAD, -(t.topH + 6))
end

function View:ApplySearch()
    local text = inventory.Trim(self.search:GetText())
    if text ~= self.query then
        self.query = text
        self.matches = text ~= "" and inventory.Compile(text) or nil
    end
    local searching = self.matches ~= nil
    for b, entry in pairs(self.shown) do
        local similar = self.similarID and entry.info and entry.info.itemID == self.similarID
        local match = not searching or self.matches(entry)
        if searching and not match and entry.members then
            for _, member in ipairs(entry.members) do if self.matches(member) then match = true break end end
        end
        if self.hoverBag and entry.bag~=self.hoverBag then
            local included=false
            for _,member in ipairs(entry.members or {}) do if member.bag==self.hoverBag then included=true; break end end
            match=match and included
        end
        match = match and (not self.similarID or similar)
        local unavailable = inventory.features.contextFade and entry.info and entry.info.isBound and
            ((SendMailFrame and SendMailFrame:IsVisible()) or (TradeFrame and TradeFrame:IsVisible()))
        b:SetAlpha(match and (unavailable and 0.45 or 1) or 0.22)
        local hit = (searching or self.similarID) and match and true or false
        b.bagkeeperHit:SetShown(hit)
        if hit then
            if not b.bagkeeperHitPulse:IsPlaying() then b.bagkeeperHitPulse:Play() end
        elseif b.bagkeeperHitPulse:IsPlaying() then
            b.bagkeeperHitPulse:Stop()
        end
    end
end

local TAG_FONT = (GameFontNormalSmall and GameFontNormalSmall:GetFont()) or STANDARD_TEXT_FONT

function View:Similar()
    if not self.frame:IsShown() then self.similarID = nil return end
    local id
    if db.showSimilar and IsAltKeyDown() then
        for button, e in pairs(self.shown) do
            if e.info and button:IsMouseOver() then id = e.info.itemID break end
        end
    end
    if id ~= self.similarID then self.similarID = id self:ApplySearch() end
end

function View:Tag(i)
    local t = self.tags[i]
    if not t then
        t = self.grid:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        t:SetJustifyH("LEFT")
        t:SetJustifyV("MIDDLE")
        t:SetWordWrap(false)
        self.tags[i] = t
    end
    return t
end

function View:Separator(i)
    local s = self.seps[i]
    if not s then
        s = self.grid:CreateTexture(nil, "ARTWORK")
        self.seps[i] = s
    end
    return s
end

-- Cards: a dark panel with a thin edge behind one category's stretch of a row. Drawn on the grid
-- itself, so it always sits under the item buttons.
local CARD_PARTS = { "fill", "top", "bottom", "left", "right" }

function View:Card(i)
    local c = self.cards[i]
    if not c then
        local g = self.grid
        c = { fill = g:CreateTexture(nil, "BACKGROUND", nil, 1) }
        for _, k in ipairs({ "top", "bottom", "left", "right" }) do c[k] = g:CreateTexture(nil, "BORDER") end
        self.cards[i] = c
    end
    return c
end

local function ShowParts(obj, parts, shown)
    for _, k in ipairs(parts) do obj[k]:SetShown(shown) end
end

local function Rect(tex, grid, x, y, w, h, c, a)
    tex:ClearAllPoints()
    tex:SetPoint("TOPLEFT", grid, "TOPLEFT", x, -y)
    tex:SetSize(w, h)
    tex:SetColorTexture(c[1], c[2], c[3], a)
end

local function PlaceCard(c, grid, x, y, w, h, fill, fillA, edge, edgeA)
    Rect(c.fill, grid, x, y, w, h, fill, fillA)
    Rect(c.top, grid, x, y, w, 1, edge, edgeA)
    Rect(c.bottom, grid, x, y + h - 1, w, 1, edge, edgeA)
    Rect(c.left, grid, x, y, 1, h, edge, edgeA)
    Rect(c.right, grid, x + w - 1, y, 1, h, edge, edgeA)
    ShowParts(c, CARD_PARTS, true)
end

local CARD_FRAME = {
    thinbox = { side = 6, top = 3, bottom = 6 },
    plate = { side = 4, top = 1, bottom = 4, over = 3, centered = true, name = P.gold, count = "e6cfa3",
              atlas = "UI-Character-Info-Title", cap = 32 / 201 },
    -- InsetFrameTemplate draws its bottom edge 1 px below the frame
    inset = { side = 3, top = 1, bottom = 3, drop = 1 },
}

function CARD_FRAME.thinbox.new(under)
    local p = CreateFrame("Frame", nil, under, "BackdropTemplate")
    p:SetFrameLevel(under:GetFrameLevel())
    p:SetBackdrop({ bgFile = WHITE, edgeFile = THIN_BORDER.file, edgeSize = THIN_BORDER.edge,
                    insets = { left = 4, right = 4, top = 4, bottom = 4 } })
    p:SetBackdropColor(0, 0, 0, 0.3)
    p:SetBackdropBorderColor(P.bronze3[1], P.bronze3[2], P.bronze3[3], 1)
    return p
end

function CARD_FRAME.plate.new(under)
    local look = CARD_FRAME.plate
    local p = CreateFrame("Frame", nil, under)
    p:SetFrameLevel(under:GetFrameLevel())
    p.body = p:CreateTexture(nil, "BACKGROUND")
    p.body:SetAtlas("options_frame_child")
    p.body:SetPoint("BOTTOMRIGHT")
    p.left, p.mid, p.right = p:CreateTexture(nil, "BORDER"), p:CreateTexture(nil, "BORDER"), p:CreateTexture(nil, "BORDER")
    for _, piece in ipairs({ { p.left, 0, look.cap }, { p.mid, look.cap, 1 - look.cap }, { p.right, 1 - look.cap, 1 } }) do
        piece[1]:SetAtlas(look.atlas)
        piece[1]:SetTexCoord(piece[2], piece[3], 0, 1)
    end
    p.mid:SetPoint("TOPLEFT", p.left, "TOPRIGHT")
    p.mid:SetPoint("BOTTOMRIGHT", p.right, "BOTTOMLEFT")
    return p
end

function CARD_FRAME.plate.fit(p, width, overSide, roomAbove, tagHeight)
    local height = tagHeight * 1.36
    local overTop = min((height - tagHeight) / 2, roomAbove)
    local cap = min(height, (width + 2 * overSide) / 2 - 4)
    p.left:ClearAllPoints()
    p.left:SetPoint("TOPLEFT", -overSide, overTop)
    p.left:SetSize(cap, height)
    p.right:ClearAllPoints()
    p.right:SetPoint("TOPRIGHT", overSide, overTop)
    p.right:SetSize(cap, height)
    p.body:SetPoint("TOPLEFT", 0, -floor(tagHeight / 2))
end

function CARD_FRAME.inset.new(under)
    local p = CreateFrame("Frame", nil, under, "InsetFrameTemplate")
    p.Bg:SetColorTexture(0, 0, 0, 0.42)
    return p
end

function View:CardFrame(key, i)
    local list = self.cardFrames[key]
    if not list then
        list = {}
        self.cardFrames[key] = list
    end
    list[i] = list[i] or CARD_FRAME[key].new(self.under)
    return list[i]
end

local function PlaceCardFrame(look, p, x, y, w, h, room, tagHeight, quiet)
    local side, top, bottom = min(look.side, room), min(look.top, room), min(look.bottom, room)
    p:ClearAllPoints()
    p:SetPoint("TOPLEFT", x - side, top - y)
    p:SetSize(w + 2 * side, h + top + bottom - (look.drop or 0))
    p:SetAlpha(quiet and 0.5 or 1)
    if look.fit then look.fit(p, w + 2 * side, min(look.over, room - side), room - top, tagHeight) end
    p:Show()
end

-- Lines: a thin rule from the category's name to the end of its stretch, with a small tick down
local RULE_PARTS = { "line", "tick" }

function View:Rule(i)
    local r = self.rules[i]
    if not r then
        r = { line = self.grid:CreateTexture(nil, "BORDER"), tick = self.grid:CreateTexture(nil, "BORDER") }
        self.rules[i] = r
    end
    return r
end

-- The baseline counts copies still owned from the last acknowledged display.
-- Spending a stack lowers that count so reacquiring copies can light them again.
function View:Track(data)
    local key = CharacterKey()
    self.missing = data.live and data.missing or nil
    if not data.ready then
        if data.live then self:Retry() end
        -- Not every slot reads yet. Light what does read against the last acknowledged counts, but
        -- change no counts: a slot still loading would look like an item used up.
        if key and self.baseline then
            local totals = TotalsOf(data.groups)
            for _, list in pairs(data.groups) do
                for _, e in ipairs(list) do e.isNew = totals[e.info.itemID] > (self.baseline[e.info.itemID] or 0) end
            end
        end
        return
    end
    self.retries = 0
    if not key then return end
    local totals = TotalsOf(data.groups)
    self.nextRecentExpiry=nil
    local now=time()
    if not self.baseline then
        local seen = db.seen[key] or {}
        db.seen[key] = seen
        self.baseline = seen[self.name] or (self.InitialBaseline and self:InitialBaseline()) or CopyTable(totals)
        seen[self.name] = self.baseline
    end
    local previous = self.lastTotals or self.baseline
    for id, count in pairs(self.baseline) do
        if (totals[id] or 0) < count then self.baseline[id] = totals[id] end
    end
    for _, list in pairs(data.groups) do
        for _, e in ipairs(list) do
            local id = e.info.itemID
            e.isNew = totals[id] > (self.baseline[id] or 0)
            if inventory.features.recent then
                self.recentTimes = self.recentTimes or {}
                if totals[id] > (previous[id] or 0)
                    and (inventory.features.includeOwned or (self.baseline[id] or 0) == 0) then self.recentTimes[id] = now end
                local expiry = self.recentTimes[id] and self.recentTimes[id]+inventory.features.recentMinutes*60
                e.recent = expiry and expiry>now
                if e.recent then self.nextRecentExpiry=math.min(self.nextRecentExpiry or expiry,expiry)
                elseif expiry then self.recentTimes[id]=nil end
            end
        end
    end
    self.lastTotals = totals
end

-- A loot event may arrive after the last draw but before Close. Acknowledge only
-- the quantities the player had an opportunity to see in this open window.
function View:MarkSeen()
    local key = CharacterKey()
    if not key or not self.presentedTotals then return end
    self.baseline = CopyTable(self.presentedTotals)
    for id, count in pairs(self.baseline) do
        if (self.lastTotals[id] or 0) < count then self.baseline[id] = self.lastTotals[id] end
    end
    db.seen[key] = db.seen[key] or {}
    db.seen[key][self.name] = self.baseline
    self.presentedTotals = nil
end

function View:RefreshFooter(data)
    -- the general bags' free space: special bags (a quiver, a herb bag...) take only their own kind of
    -- item, so counting them would show room the game won't use for loot
    local free = self.footer.free
    local nFree, nTotal = data.mainFree or data.free, data.mainTotal or data.total
    if nTotal == 0 then nFree, nTotal = data.free, data.total end
    free:SetText(nTotal > 0 and ("%d / %d free"):format(nFree, nTotal) or "")
    if nTotal > 0 and nFree == 0 then free:SetTextColor(1, 0.3, 0.25)
    else free:SetTextColor(P.warmGrey[1], P.warmGrey[2], P.warmGrey[3]) end
    self:UpdateFooter()
end

-- Real buttons keep their bag and slot in combat. Repaint those slots as their contents change
-- and let the normal layout place the categories and the footer again after combat.
function View:RefreshInPlace(data)
    if not data.live or not self.laidOutLive then return end
    local entries = {}
    for _, list in pairs(data.groups) do
        for _, e in ipairs(list) do
            entries[e.bag] = entries[e.bag] or {}
            entries[e.bag][e.slot] = e
        end
    end
    for b, old in pairs(self.shown) do
        local e = entries[old.bag] and entries[old.bag][old.slot] or EmptyEntry(old.bag, old.slot)
        e.live = true
        self.shown[b] = e
        FillLive(b, e.info, e)
    end
    for _, b in ipairs(self.shownTiles) do
        local bag, slot = b:GetBagID(), b:GetID()
        local e = entries[bag] and entries[bag][slot]
        FillLive(b, e and e.info, e)
        b.bagkeeperFreeCount = nil
        for _, tile in ipairs(data.tiles) do
            if not e and tile.key == b.bagkeeperFamily then b.bagkeeperFreeCount = tile.count end
        end
        b.bagkeeperFree:SetText(b.bagkeeperFreeCount or "")
    end
    if self.RefreshBankSlots then self:RefreshBankSlots() end
    self:RefreshFooter(data)
    self:ApplySearch()
    if data.ready and self.frame:IsVisible() then self.presentedTotals = self.lastTotals end
end

-- Both the grid and the Sort button use the same assignments, sections and order.
-- Temporary display choices must not omit slots or move recent items out of their category.
function View:ItemRuns(data, physical)
    local display = {}
    for _, rule in ipairs(inventory.rules) do
        display[#display + 1] = rule
        data.groups[rule.key] = {}
    end
    for _, c in ipairs(CATEGORIES) do display[#display + 1] = c end
    if #inventory.rules > 0 or next(db.manualCategories) then
        local grouped, labels = {}, {}
        for _, c in ipairs(display) do grouped[c.key], labels[c.key] = {}, c.label end
        for _, c in ipairs(CATEGORIES) do
            for _, e in ipairs(data.groups[c.key]) do
                -- rules leave the hearthstone, keys and ammo in their fixed places; a drag still moves them
                local target = db.manualCategories[e.info.itemID]
                    or (not inventory.FixedPlace(e.cat) and inventory.Classify(e, inventory.rules))
                if not grouped[target] then target = e.cat end
                if CATEGORY_LABEL[target] then target = Shown(target) end
                e.label = labels[target]
                tinsert(grouped[target], e)
            end
        end
        data.groups = grouped
    end
    if not physical and inventory.features.recent then
        local recent = {}
        for _, cat in ipairs(display) do
            -- a new hearthstone, key or ammo stays in its fixed place
            local list = inventory.FixedPlace(cat.key) and {} or data.groups[cat.key]
            for i = #list, 1, -1 do
                if list[i].recent then recent[#recent + 1] = table.remove(list, i) end
            end
        end
        table.insert(display, 1, {key = "recent", label = "Recent items"})
        data.groups.recent = recent
    end
    return inventory.CategoryRuns(self, display, data.groups, physical)
end

function View:Layout(warm)
    if not warm and not self.frame:IsShown() then self.dirty = true return end
    self.dirty = false
    if self.Prepare then self:Prepare() end

    local theme = Theme()
    local cols = self.cfg.columns
    local data = self:Collect()

    self:Track(data)
    -- An open window waits for a slot that does not read yet rather than flicker, as the retry
    -- follows shortly. A window being opened draws what is there now: the last drawing may be
    -- old, and its contents would stand in for the new loot. So does one that has waited a second:
    -- its buttons would go on showing items that have moved, and clicks on them would do nothing.
    local opening = self.opening
    self.opening = nil
    if data.live and not data.ready and self.laidOutLive and not opening and (self.retries or 0) < 5 then
        self.dirty = true
        return
    end
    if InCombatLockdown() then
        self.dirty = true
        self:RefreshInPlace(data)
        return
    end
    if self.geometryPending then self:ApplyGeometry() end
    if self.themePending then self:ApplyTheme() end
    self.laidOutLive = data.live
    inventory.UpdateSortButton(self)
    self.hasLayout = true

    -- A button placed again stays shown: hiding a button, even for a moment, drops the click or
    -- drag the player has started on it. Buttons not placed again are hidden at the end.
    local previous = {}
    for b in pairs(self.shown) do previous[b] = true end
    for _, b in ipairs(self.shownTiles) do previous[b] = true end
    wipe(self.shown)
    wipe(self.shownTiles)
    -- pairs, not ipairs: separators and rules exist only for some segments, so these lists have holes
    for _, t in pairs(self.tags) do
        t:Hide()
        if t.button then t.button:Hide() end
    end
    for _, s in pairs(self.seps) do s:Hide() end
    for _, c in pairs(self.cards) do ShowParts(c, CARD_PARTS, false) end
    for _, list in pairs(self.cardFrames) do
        for _, p in pairs(list) do p:Hide() end
    end
    for _, r in pairs(self.rules) do ShowParts(r, RULE_PARTS, false) end
    if self.ReleaseAll then self:ReleaseAll() end

    -- the runs, in category order; empty slots last when each is shown
    local runs = {}
    -- Filter only the visible grid. Bank snapshots and ownership totals need all slots.
    -- "Hide keys" hides every key in the bag window, in the keyring or in a bag, wherever it is sorted
    local function IsHidden(e)
        return (inventory.features.hideKeyring and self == inventory.bags
                and (e.bag == KEYRING or (e.category or e.cat) == "key")) or
            (inventory.features.hideReagent and e.bag == REAGENT)
    end
    if inventory.features.hideKeyring or inventory.features.hideReagent then
        local function Filter(list)
            for i=#list,1,-1 do if IsHidden(list[i]) then table.remove(list,i) end end
        end
        for _, list in pairs(data.groups) do Filter(list) end
        Filter(data.emptyList)
        local visibleTiles = {}
        for _,tile in ipairs(data.tiles) do if not IsHidden(tile) then visibleTiles[#visibleTiles+1]=tile end end
        data.tiles=visibleTiles
    end
    if inventory.IsSingle(self, db) then
        local all = {}
        for _, list in pairs(data.groups) do
            for _, e in ipairs(list) do all[#all + 1] = e end
        end
        table.sort(all, function(a, b) return a.bag < b.bag or (a.bag == b.bag and a.slot < b.slot) end)
        if #all > 0 then runs[1] = { key = "all", label = "Items", list = inventory.features.grouped and inventory.GroupStacks(all) or all, count = #all } end
    else
        runs = self:ItemRuns(data)
    end
    -- The category includes ammo in ordinary bags. Count physical stacks before folding,
    -- including those already grouped into a single tile by the display settings.
    local ammoFolded = false
    for _, run in ipairs(runs) do
        if run.key == "ammo" then
            local q = data.ammoSlots
            if q then
                local c = q.used >= q.total and "66dd66" or q.used * 4 <= q.total and "ff8844" or "ffffff"
                run.ammoFill = "|cff" .. c .. q.used .. "/" .. q.total .. "|r"
                local outside = 0
                for _, e in ipairs(run.list) do
                    if e.members then
                        for _, stack in ipairs(e.members) do
                            if not q.bags[stack.bag] then outside = outside + 1 end
                        end
                    elseif not q.bags[e.bag] then
                        outside = outside + 1
                    end
                end
                if outside > 0 or run.count ~= q.used then run.ammoLabel = q.name end
                run.tip = ("%s: %d of %d slots filled."):format(q.name, q.used, q.total)
                if outside == 1 then
                    run.tip = run.tip .. " 1 stack in another bag."
                elseif outside > 1 then
                    run.tip = run.tip .. (" %d stacks in other bags."):format(outside)
                end
            end
            if db.collapsed[self.name .. "/ammo"] then
                run.list, run.compact, ammoFolded = inventory.GroupStacks(run.list), true, true
            end
        end
    end
    if db.emptyEach and #data.emptyList > 0 then
        -- one run per bag type, since a special bag's free slots take only its own kind of item
        local byFamily, order = {}, {}
        for _, e in ipairs(data.emptyList) do
            local k = e.family or 0
            if ammoFolded and FamilyName(k) == "Ammo" then
                -- counted in the folded ammo's name
            elseif not byFamily[k] then
                byFamily[k] = { e }
                order[#order + 1] = k
            else
                tinsert(byFamily[k], e)
            end
        end
        sort(order, function(a, b) return FamilyRank(a) < FamilyRank(b) end)
        local emptyStart = #runs + 1
        if inventory.features.emptyFirst then
            -- first, but after the hearthstone and keys
            emptyStart = 1
            while runs[emptyStart] and inventory.FixedPlace(runs[emptyStart].key) == "first" do emptyStart = emptyStart + 1 end
        end
        for _, k in ipairs(order) do
            local name = FamilyName(k)
            local label = name and ("Empty \194\183 " .. name) or "Empty"
            for _, e in ipairs(byFamily[k]) do e.label = label end
            table.insert(runs, emptyStart, {label = label, list = byFamily[k], quiet = true})
            emptyStart = emptyStart + 1
        end
    end

    -- where everything goes: items flow left to right; a category starts after a gap when all of
    -- it fits there, on the next row otherwise, and only one wider than a row wraps, in one box
    -- from the left edge. A segment is one category's box: it gets the tag and the shading. The
    -- items set a segment's width; a name too long for it is cut short (TagText). "Space between
    -- categories" is the gap beside a category and, when a category starts a new row, the gap
    -- above it.
    local m = M()
    local S, G, L, step = m.S, m.G, m.L, m.step
    local width = ContentWidth(cols)
    local inset = db.groupStyle == "cards" and 3 or 1
    local look = db.groupStyle == "cards" and CARD_FRAME[theme.card] or nil
    local frameRoom = floor((m.CG + G) / 2)
    local measure = self.measure
    measure:SetFont(TAG_FONT, db.labelSize, "")
    local function TextWidth(text)
        measure:SetText(text)
        return measure:GetStringWidth()
    end
    local function NameWidth(text)
        return min(width, ceil(TextWidth(text)) + inset * 2 + 2)
    end
    -- text cut to maxW with "...", keeping at least minChars whole characters (names can be
    -- UTF-8), or "" when even that does not fit
    local function Fit(text, maxW, minChars)
        if TextWidth(text) <= maxW then return text end
        local chars = {}
        for ch in text:gmatch("[%z\1-\127\194-\244][\128-\191]*") do chars[#chars + 1] = ch end
        local lo, hi = 0, #chars
        while lo < hi do
            local mid = floor((lo + hi + 1) / 2)
            if TextWidth(table.concat(chars, "", 1, mid) .. "...") <= maxW then lo = mid else hi = mid - 1 end
        end
        if lo < (minChars or 1) then return "" end
        return (table.concat(chars, "", 1, lo):gsub("%s+$", "")) .. "..."
    end
    -- the tag for a box maxW wide. Where a category begins: its name and count, the name cut short
    -- when needed; with no room for both, the ammo fill alone ("+ 14/14") or the name alone.
    local function TagText(run, first, maxW)
        local function Color(s)
            if s ~= "" and run.color and run.color:match("^%x%x%x%x%x%x$") then return "|cff" .. run.color .. s .. "|r" end
            return s
        end
        if not first then return Color(Fit(run.label, maxW)) end
        local name, count = run.prefix .. run.label, " " .. run.countStr
        local cut = Fit(name, maxW - TextWidth(count), 3)
        if cut ~= "" then return Color(cut) .. count end
        if run.ammoFill then
            if run.ammoLabel then
                local labeled = run.ammoLabel .. " " .. run.ammoFill
                if TextWidth(run.prefix .. labeled) <= maxW then return run.prefix .. labeled end
                if TextWidth(labeled) <= maxW then return labeled end
            end
            local short = run.prefix .. run.ammoFill
            return TextWidth(short) <= maxW and short or run.ammoFill
        end
        return Color(Fit(name, maxW))
    end
    -- rowTop: each row's top; rowLab: its tag strip, L, or 0 on a row that only continues the box
    -- above it
    local places, segs, rowTop, rowLab = {}, {}, { [0] = 0 }, { [0] = L }
    local x, row = 0, 0
    -- A row break between categories gets the category gap, so they are as far apart down as
    -- across. A category that fills its rows from the left edge goes on in the same box instead.
    local function NextRow(gap, lab)
        rowTop[row + 1] = rowTop[row] + rowLab[row] + S + G + (gap and m.CG or 0)
        x, row = 0, row + 1
        rowLab[row] = lab or L
    end
    local afterBox = false   -- the last category was a box of several rows
    for ri, run in ipairs(runs) do
        local collapsed = run.key and db.collapsed[self.name .. "/" .. run.key]
        -- a folded category shows only its name; folded ammo keeps its compact tiles
        local folded = collapsed and not run.compact
        local label = run.label
        if run.color and run.color:match("^%x%x%x%x%x%x$") then label = "|cff" .. run.color .. label .. "|r" end
        run.prefix = collapsed and "+ " or ""
        run.countStr = "|cff" .. (look and look.count or "8f8275") .. (run.count or #run.list) .. "|r"
        if run.ammoLabel then
            run.countStr = run.countStr .. " · " .. run.ammoLabel .. " " .. run.ammoFill
        elseif run.ammoFill then
            run.countStr = run.ammoFill
        end
        run.full = run.prefix .. label .. " " .. run.countStr
        local nameW = NameWidth(run.full)
        -- a folded category or a section heading has no items to size it: its name does
        local named = run.heading or folded
        if x > 0 then
            -- the next category goes beside this one only if all of it fits there: a category is
            -- never split between two rows, one that does not fit starts the next row, and one
            -- wider than a row starts at the left edge and runs on in one box; empty slots always
            -- start at the left edge, with one block per bag family;
            -- nothing goes beside a box of several rows, it would sit inside the box
            local need = named and max(S, nameW) or #run.list * step - G
            if db.newRow or run.newRow or runs[ri-1].heading or afterBox or run.quiet or runs[ri-1].quiet
                or x + m.CG + need > width + 0.5 then NextRow(true)
            else x = x + m.CG end
        end
        local seg
        for i, e in ipairs(run.list) do
            if x + S > width + 0.5 then
                if seg and seg.x1 == 0 then
                    -- the box began at the left edge: its next row goes straight below, in the box
                    NextRow(false, 0)
                    seg.lastRow = row
                else
                    -- it began beside another category, so this row sits under that one
                    NextRow(true)
                    seg = nil
                end
            end
            if not seg then
                seg = { run = run, ri = ri, row = row, lastRow = row, x1 = x, x2 = x, first = i == 1 }
                seg.nameW = seg.first and nameW or NameWidth(run.label)
                segs[#segs + 1] = seg
            end
            seg.x2 = max(seg.x2, x + S)
            if run.heading or folded then
                x = x + step
                break
            end
            places[#places + 1] = { e = e, x = x, row = row }
            x = x + step
        end
        afterBox = seg ~= nil and seg.lastRow > seg.row
        -- a folded category or heading is as wide as its name; the next category starts after it
        if named and seg and seg.x2 - seg.x1 < seg.nameW then
            seg.x2 = min(width, seg.x1 + seg.nameW)
            x = max(x, seg.x2 + G)
        end
    end

    local function RowBottom(r) return rowTop[r] + rowLab[r] + S end
    local usedH = #segs > 0 and RowBottom(row) or 0
    local gridH = max(usedH, (self.minRows or 1) * m.rowH - G)
    local f = self.frame
    f:SetWidth(WindowWidth(cols))
    if self.narrow ~= (width < 280) then
        self.narrow = width < 280
        inventory.Toolbar(self)
    end
    self.grid:SetSize(width, gridH)
    self.footer.top:ClearAllPoints()
    -- (clear of the corner grip)
    self.footer.top:SetPoint("RIGHT", self.footer, "BOTTOMRIGHT", -(PAD + 14), m.foot / 2 + 8)

    local accent, sepC = theme.accent, theme.sep
    local style = db.groupStyle
    -- cards: the same dark panel for every category (empty slots fainter), a thin edge in the
    -- theme's line colour
    local cardFill = theme.blizzard and { 0, 0, 0 } or P.ground
    for si, seg in ipairs(segs) do
        local y = rowTop[seg.row]
        local w = seg.x2 - seg.x1
        local h = RowBottom(seg.lastRow) - y
        local quiet = seg.run.quiet
        -- the tag: name and count where the category begins, the name in grey where it continues
        local t = self:Tag(si)
        t:SetFont(TAG_FONT, db.labelSize, "")
        t:SetHeight(L)
        t:ClearAllPoints()
        local centered = look and look.centered
        t:SetJustifyH(centered and "CENTER" or "LEFT")
        t:SetPoint("TOPLEFT", self.grid, "TOPLEFT", seg.x1 + (centered and 0 or inset), -y)
        t:SetWidth(max(8, centered and w or w - inset))
        t:SetText(TagText(seg.run, seg.first, w - inset * 2 - 2))
        if seg.first then
            local c = quiet and P.warmGrey or look and look.name or accent
            t:SetTextColor(c[1], c[2], c[3])
        else
            t:SetTextColor(P.warmGrey[1], P.warmGrey[2], P.warmGrey[3])
        end
        t:Show()
        if seg.run.key then
            if not t.button then
                local header = CreateFrame("Button", nil, self.grid)
                header:SetFrameLevel(self.grid:GetFrameLevel() + 2)
                header:SetAllPoints(t)
                header:SetScript("OnClick", function(b)
                    local key = self.name .. "/" .. b.key
                    db.collapsed[key] = not db.collapsed[key] or nil
                    self:RequestLayout()
                end)
                header:SetScript("OnReceiveDrag", function(b)
                    local kind, id = GetCursorInfo()
                    if kind ~= "item" or b.key == "all" or b.key == "recent" or b.key:match("^section:") or InCombatLockdown() then return end
                    db.manualCategories[id] = b.key
                    ClearCursor()
                    inventory.bags:RequestLayout()
                    inventory.bank:RequestLayout()
                end)
                header:SetScript("OnEnter", function(b)
                    -- the whole name first: the tag may be cut short
                    ShowTip(b, b.full .. "\n" .. (b.tip and b.tip .. " " or "") .. (b.key == "all" and "Click to collapse or expand." or
                        "Click to collapse or expand. Drop an item here to assign its category."))
                end)
                header:SetScript("OnLeave", function() GameTooltip:Hide() end)
                t.button = header
            end
            t.button.key, t.button.tip, t.button.full = seg.run.key, seg.run.tip, seg.run.full
            t.button:Show()
        end

        if look then
            PlaceCardFrame(look, self:CardFrame(theme.card, si), seg.x1, y, w, h, frameRoom, L, quiet)
        elseif style == "cards" then
            PlaceCard(self:Card(si), self.grid, seg.x1 - 2, y - 1, w + 4, h + 3,
                cardFill, quiet and 0.2 or 0.45, sepC, quiet and 0.25 or 0.6)
        elseif style == "lines" then
            -- from just past the name to the stretch's end, at the name's middle
            local textEnd = seg.x1 + inset + min(t:GetStringWidth(), w - inset) + 6
            if seg.x2 - textEnd > 4 then
                local r = self:Rule(si)
                local a = quiet and 0.35 or 0.8
                local mid = y + floor(L / 2)
                Rect(r.line, self.grid, textEnd, mid, seg.x2 - textEnd, 1, sepC, a)
                Rect(r.tick, self.grid, seg.x2 - 1, mid, 1, 5, sepC, a)
                ShowParts(r, RULE_PARTS, true)
            end
        end
        if style ~= "cards" and seg.first and seg.x1 > 0 then
            -- a line between two categories sharing a row
            local s = self:Separator(si)
            s:SetColorTexture(sepC[1], sepC[2], sepC[3], 0.85)
            s:SetSize(2, h)
            s:ClearAllPoints()
            s:SetPoint("TOPLEFT", self.grid, "TOPLEFT", seg.x1 - (m.CG + G) / 2 - 1, -y)
            s:Show()
        end
    end

    -- the buttons, scaled to the icon size (Blizzard's art inside scales with them); a scaled
    -- button's offsets are in its own scale
    local scale = S / SLOT
    for _, p in ipairs(places) do
        local b = self:ButtonFor(p.e)
        if b then
            b:SetScale(scale)
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", self.grid, "TOPLEFT", p.x / scale, -(rowTop[p.row] + rowLab[p.row]) / scale)
            b.bagkeeperFreeCount = nil
            b.bagkeeperFree:Hide()
            b:Show()
            self:FillButton(b, p.e.info, p.e)
            if p.e.displayCount and SetItemButtonCount then
                SetItemButtonCount(b, p.e.displayCount)
                if b.Count and inventory.features.corners.Count=="hidden" then b.Count:Hide() end
            end
            self.shown[b] = p.e
            if not b.bagkeeperView then
                b.bagkeeperView = self
                b:HookScript("OnEnter", function() self:Similar() end)
                b:HookScript("OnLeave", function()
                    if self.similarID then self.similarID = nil self:ApplySearch() end
                end)
            end
        end
    end
    self.emptyText:SetShown(self.emptyMessage ~= nil)
    if self.emptyMessage then self.emptyText:SetText(self.emptyMessage) end

    -- footer tiles: one per bag type, when empty slots aren't shown one by one
    local fi = 0
    local function PlaceFooter(b)
        b:SetScale(scale)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", self.footer, "TOPLEFT", (PAD + fi % cols * step) / scale,
            -(7 + floor(fi / cols) * step) / scale)
        b:SetAlpha(1)
        b:Show()
        fi = fi + 1
    end
    -- the window's own footer pieces first (the bank's bag slots)
    if self.FooterLead then self:FooterLead(PlaceFooter) end
    if not db.emptyEach then
        for _, g in ipairs(data.tiles) do
            local b = self:TileFor(g)
            if b then
                PlaceFooter(b)
                self:FillButton(b, nil, { live = data.live })
                b.bagkeeperFamily = g.key
                b.bagkeeperFreeCount = g.count
                b.bagkeeperFreeLabel = g.key == 0 and "Free slots" or g.key == "reagent" and "Crafting bag"
                    or (FamilyName(g.key) .. " bag")
                b.bagkeeperFree:SetText(g.count)
                b.bagkeeperFree:Show()
                self.shownTiles[#self.shownTiles + 1] = b
            end
        end
    end
    for b in pairs(self.shown) do previous[b] = nil end
    for _, b in ipairs(self.shownTiles) do previous[b] = nil end
    for b in pairs(previous) do b:Hide() end
    -- Leave the right side of the last footer row free for the balance or bank controls.
    local textSlots = min(cols, ceil(130 / step))
    local footRows = max(1, ceil((fi + textSlots) / cols))
    local foot = m.foot + (footRows - 1) * step
    self.footer:SetHeight(foot)
    f:SetHeight(WindowHeight(gridH, foot))
    PlaceDivider(self.footDivider, f, "BOTTOM", foot)
    self:RefreshFooter(data)
    self:ApplySearch()
    inventory.AttachNavigation(self)
    inventory.PlaceRegions(self)
    if data.ready and self.frame:IsVisible() then self.presentedTotals = self.lastTotals end
end

-- A slot can report its item a moment before the item's data, and no other event has to follow.
-- Look again shortly. An open window keeps looking for as long as it is open (every 0.2 s for a
-- second, then every second), so the loot and its highlight show as soon as the data comes. A
-- closed one looks for 5 s, so it does not miss a stack that was used up and then refilled;
-- opening starts over.
function View:Retry()
    local open = self.frame:IsShown()
    if self.retryQueued or (not open and (self.retries or 0) >= 25) then return end
    self.retries = (self.retries or 0) + 1
    self.retryQueued = true
    C_Timer.After((self.retries > 25 or (open and self.retries > 5)) and 1 or 0.2, function()
        self.retryQueued = false
        if self.frame:IsShown() then self:Layout()
        elseif not self.baseline then self:Layout(true)
        else self:Track(self:Collect()) end
    end)
end

-- An item's data arrived (GET_ITEM_INFO_RECEIVED or ITEM_DATA_LOAD_RESULT). Anything can ask for
-- item data, this window's own drawing included (item levels, markers, tooltips, other addons), and
-- each answer fires these events again. Drawing for every one of them would redraw the window
-- nonstop and swallow the player's clicks and drags. Draw only for an item a slot is waiting on,
-- or the first data of an item the window shows, which can fill in its level and markers.
function View:ItemDataArrived(id, ok)
    if not id then return end
    if self.missing and self.missing[id] then self:RequestLayout() return end
    if ok == false or self.dataSeen[id] then return end
    self.dataSeen[id] = true
    for _, e in pairs(self.shown) do
        if e.info and e.info.itemID == id then self:RequestLayout() return end
    end
end

function View:RequestLayout()
    if not self.frame:IsShown() then self.dirty = true return end
    if self.queued then return end
    self.queued = true
    C_Timer.After(0.05, function()
        self.queued = false
        self:Layout()
    end)
end

-- a live button's item changed in place (lock): update it
function View:RefreshSlot(bag, slot)
    if not self.frame:IsVisible() then return end
    if inventory.features.grouped or next(inventory.features.stackOverrides) then self:RequestLayout(); return end
    local b = self.buttons[bag] and self.buttons[bag][slot]
    local entry = b and self.shown[b]
    if entry and entry.live then
        local info = C_Container.GetContainerItemInfo(bag, slot)
        if info and entry.info and info.itemID == entry.info.itemID then
            entry.info = info
            FillLive(b, info, entry)
        else
            self:RequestLayout()
        end
    end
end

function View:RefreshCooldowns()
    if not self.frame:IsVisible() then return end
    for b, entry in pairs(self.shown) do
        if entry.live and not entry.empty then Try(b, "UpdateCooldown", b.bagkeeperIcon and b.bagkeeperIcon:GetTexture()) end
    end
end

-- every slot of these bags gets its live button ahead of time, out of combat (Blizzard's template is
-- made there only), and every bag a footer tile
function View:EnsureLiveButtons(bagList)
    if InCombatLockdown() then return end
    for _, bag in ipairs(bagList) do
        local h = Holder(self.holders, self.grid, bag)
        self.buttons[bag] = self.buttons[bag] or {}
        local list = self.buttons[bag]
        for slot = 1, SlotCount(bag) do
            if not list[slot] then list[slot] = NewLiveButton(h, slot) end
        end
        if bag ~= KEYRING and not self.tiles[bag] then
            self.tiles[bag] = NewLiveButton(Holder(self.footHolders, self.footer, bag), 1)
        end
    end
end

function View:LiveButtonFor(e)
    return self.buttons[e.bag] and self.buttons[e.bag][e.slot]
end

function View:LiveTileFor(g)
    local b = self.tiles[g.bag]
    if b then b:SetID(g.slot) end
    return b
end

function View:SetOpen(open)
    if InCombatLockdown() and (self.frame:IsProtected() or (open and (not self.hasLayout
        or (self.ModeChanged and self:ModeChanged())))) then
        self.pendingOpen = open
        return
    end
    self.pendingOpen = nil
    self.frame:SetShown(open)
    if not open then self:Closed() end  -- OnHide does not fire when UIParent is already hidden
end

function View:Closed()
    inventory.CancelSort(self)
    if not self.active then return end
    self.active = nil
    self.similarID = nil
    if self.search:GetText() ~= "" then self.search:SetText("") end
    self:MarkSeen()
    for b in pairs(self.shown) do b.bagkeeperNew:Hide() end
    if self.OnHide then self:OnHide() end
end

function View:Toggle()
    if self.pendingOpen ~= nil then self:SetOpen(not self.pendingOpen)
    else self:SetOpen(not self.frame:IsShown()) end
end

local function CreateView(name, titleText, cfg)
    local self = setmetatable({
        name = name, cfg = cfg, shown = {}, shownTiles = {}, tags = {}, seps = {}, cards = {}, rules = {}, cardFrames = {},
        holders = {}, buttons = {}, footHolders = {}, tiles = {}, dirty = true, dataSeen = {},
    }, View)

    local f = CreateFrame("Frame", name, UIParent, "BackdropTemplate")
    self.frame = f
    f:SetFrameStrata("MEDIUM")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:Hide()
    tinsert(UISpecialFrames, name)   -- Escape closes it
    BuildSkin(f)
    local base = f:GetFrameLevel()

    -- title bar: drag to move
    local top = CreateFrame("Frame", nil, f)
    self.top = top
    top:SetPoint("TOPLEFT")
    top:SetPoint("TOPRIGHT")
    top:SetFrameLevel(base + 10)
    top:EnableMouse(true)
    top:RegisterForDrag("LeftButton")
    top:SetScript("OnDragStart", function() if not db.locked and not InCombatLockdown() then f:StartMoving() end end)
    top:SetScript("OnDragStop", function()
        f:StopMovingOrSizing()
        f:SetUserPlaced(false)
        SavePosition(f, self.cfg, "point")
    end)
    self.title = Accent(top:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge"))
    self.title:SetText(titleText)
    local close = CreateFrame("Button", nil, top, "UIPanelCloseButton")
    close:SetSize(26, 26)
    close:SetFrameLevel(base + 40)   -- above the heavy frame
    close:SetScript("OnClick", function() self:SetOpen(false) end)
    self.close = close
    self.gear = GearButton(top)
    self.gear:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    self.gear:SetScript("OnClick", function(_, button)
        if button == "RightButton" then inventory.Menu(self.gear, self) else inventory.OpenTab(nil,self) end
    end)
    self.sortButton = SmallButton(top, "Sort", 44)
    self.sortButton:SetScript("OnClick", function() inventory.Sort(self) end)

    local search = CreateFrame("EditBox", name .. "SearchBox", top, "SearchBoxTemplate")
    self.search = search
    search:SetHeight(20)
    search:HookScript("OnTextChanged", function() self:ApplySearch() end)
    local field = CreateFrame("Frame", nil, search, "BackdropTemplate")
    field:SetPoint("TOPLEFT", -6, 1)
    field:SetPoint("BOTTOMRIGHT", 0, -1)
    field:SetFrameLevel(max(0, search:GetFrameLevel() - 1))
    field:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    field:SetBackdropColor(P.ground[1], P.ground[2], P.ground[3], 0.8)
    field:SetBackdropBorderColor(P.bronze2[1], P.bronze2[2], P.bronze2[3], 0.9)
    self.searchField = field
    self.topDivider = Divider(f)
    self.footDivider = Divider(f)

    -- the grid
    local grid = CreateFrame("Frame", nil, f)
    self.grid = grid
    grid:SetFrameLevel(base + 4)
    grid:SetSize(ContentWidth(cfg.columns), M().rowH)
    local under = CreateFrame("Frame", nil, f)
    under:SetFrameLevel(base + 3)
    under:SetAllPoints(grid)
    self.under = under
    local emptyText = grid:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    emptyText:SetPoint("TOPLEFT", 4, -8)
    emptyText:SetPoint("TOPRIGHT", grid, "TOPRIGHT", -4, -8)
    emptyText:SetJustifyH("LEFT")
    emptyText:SetTextColor(P.warmGrey[1], P.warmGrey[2], P.warmGrey[3])
    emptyText:Hide()
    self.emptyText = emptyText
    -- measures category names before they are placed
    self.measure = grid:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    self.measure:Hide()

    -- footer: free-slot tiles (real slots: drop items on them), free count, the window's own extras
    local footer = CreateFrame("Frame", nil, f)
    self.footer = footer
    footer:SetPoint("BOTTOMLEFT")
    footer:SetPoint("BOTTOMRIGHT")
    footer:SetHeight(M().foot)
    footer:SetFrameLevel(base + 10)
    footer.top = footer:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    footer.top:SetPoint("RIGHT", -(PAD + 2), 8)
    footer.top:SetJustifyH("RIGHT")
    footer.free = footer:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    footer.free:SetPoint("TOPRIGHT", footer.top, "BOTTOMRIGHT", 0, -4)
    footer.free:SetJustifyH("RIGHT")

    f:SetScript("OnShow", function()
        if not self.active and self.OnShow then self:OnShow() end
        self.active = true
        self.opening, self.retries = true, 0
        self:Layout()
    end)
    f:SetScript("OnHide", function()
        if not f:IsShown() then self:Closed() end
    end)

    -- the corner grip: drag sideways to change the column count (the height follows the items)
    local grip = CreateFrame("Button", nil, f)
    self.grip = grip
    grip:SetSize(16, 16)
    grip:SetPoint("BOTTOMRIGHT", -3, 3)
    grip:SetFrameLevel(base + 45)
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    grip:SetScript("OnEnter", function(b)
        GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
        GameTooltip:SetText("Drag to change the number of columns")
        GameTooltip:Show()
    end)
    grip:SetScript("OnLeave", function() GameTooltip:Hide() end)
    grip:SetScript("OnMouseDown", function(b, button)
        if button ~= "LeftButton" or InCombatLockdown() then return end
        -- pin the top-left corner so the window grows and shrinks toward the grip
        local left, top = f:GetLeft(), f:GetTop()
        if not (left and top) then return end
        f:ClearAllPoints()
        f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
        SavePosition(f, self.cfg, "point")
        local startX = GetCursorPosition() / f:GetEffectiveScale()
        local startCols = self.cfg.columns
        b:SetScript("OnUpdate", function()
            if InCombatLockdown() then return end
            local dx = GetCursorPosition() / f:GetEffectiveScale() - startX
            local cols = max(MIN_COLS, min(MAX_COLS, startCols + floor(dx / M().step + 0.5)))
            if cols ~= self.cfg.columns then
                self.cfg.columns = cols
                self:ApplyGeometry()
                self:Layout()
            end
        end)
    end)
    grip:SetScript("OnMouseUp", function(b)
        b:SetScript("OnUpdate", nil)
        SavePosition(f, self.cfg, "point")
        if self.OnColumnsChanged then self:OnColumnsChanged() end
    end)

    self:ApplyGeometry()
    f:SetHeight(WindowHeight(M().rowH - M().G))
    themed[#themed + 1] = function() self:ApplyTheme() self:RequestLayout() end
    return self
end

--------------------------------------------------
-- 8. THE BAG WINDOW
--------------------------------------------------
local bags, bank
local watched = {}

function inventory.RememberMoney()
    local key = CharacterKey()
    if key then
        db.characters[key] = db.characters[key] or {}
        db.characters[key].money = GetMoney()
        local api = Syndicator and Syndicator.API
        if api and api.IsReady() then db.characters[key].providerName = api.GetCurrentCharacter() end
    end
    return key
end

function inventory.RememberBags()
    local key = inventory.RememberMoney()
    local api = Syndicator and Syndicator.API
    if key and not (api and api.IsReady()) then
        local data = bags:Collect()
        if data.ready then db.characters[key].bags = inventory.Snapshot(data) end
    end
end

local function CloseBlizzardBags()
    if CloseBackpack then CloseBackpack() end
    for frame in pairs(watched) do
        local bag = frame:GetID()
        if frame ~= _G.ContainerFrameCombinedBags and frame:IsShown() and OWN_BAGS[bag] and CloseBag then CloseBag(bag) end
    end
end

local function BuildBagWindow()
    bags = CreateView("BagkeeperFrame", "Bags", db)

    local equipped = {}
    function bags:Prepare()
        self:EnsureLiveButtons(BagList())
    end
    function bags:FooterLead(place)
        for _, button in pairs(equipped) do button:Hide() end
        if not db.bagSlots then return end
        for _, bagID in ipairs(BagList()) do
            if bagID > 0 and bagID ~= KEYRING then
                local slot = C_Container.ContainerIDToInventoryID(bagID)
                if slot then
                    local b = equipped[bagID]
                    if not b then
                        b = CreateFrame("Button", nil, self.footer)
                        b:SetSize(SLOT, SLOT)
                        b.icon = b:CreateTexture(nil, "ARTWORK")
                        b.icon:SetAllPoints()
                        b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square")
                        b:SetScript("OnEnter", function(frame)
                            self.hoverBag=bagID; self:ApplySearch()
                            GameTooltip:SetOwner(frame, "ANCHOR_RIGHT")
                            if GetInventoryItemID("player", slot) then GameTooltip:SetInventoryItem("player", slot)
                            else GameTooltip:SetText("Empty bag slot") end
                            GameTooltip:Show()
                        end)
                        b:SetScript("OnLeave", function() self.hoverBag=nil; self:ApplySearch(); GameTooltip:Hide() end)
                        local function Pickup()
                            if not InCombatLockdown() then PickupInventoryItem(slot) end
                        end
                        b:RegisterForDrag("LeftButton")
                        b:SetScript("OnDragStart", Pickup)
                        b:SetScript("OnReceiveDrag", Pickup)
                        b:SetScript("OnClick", Pickup)
                        equipped[bagID] = b
                    end
                    b.icon:SetTexture(GetInventoryItemTexture("player", slot) or "Interface\\PaperDoll\\UI-PaperDoll-Slot-Bag")
                    place(b)
                end
            end
        end
    end
    function bags:Collect()
        local data = CollectLive(BagList())
        data.ready = self.inWorld and data.ready and SlotCount(0) > 0
        return data
    end
    bags.ButtonFor = View.LiveButtonFor
    bags.TileFor = View.LiveTileFor
    function bags:FillButton(b, info, e) FillLive(b, info, e) end
    function bags:UpdateMoney()
        self.footer.top:SetText(GetMoneyString(GetMoney(), true))
    end
    local wallet = CreateFrame("Button", nil, bags.footer)
    wallet:SetAllPoints(bags.footer.top)
    wallet:SetScript("OnEnter", function(button)
        GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
        GameTooltip:SetText("Gold and tracked currencies")
        GameTooltip:AddLine(GetMoneyString(GetMoney(), true))
        if C_CurrencyInfo and C_CurrencyInfo.GetBackpackCurrencyInfo then
            for i = 1, 100 do
                local currency = C_CurrencyInfo.GetBackpackCurrencyInfo(i)
                if not currency or not currency.name then break end
                GameTooltip:AddDoubleLine(currency.name, tostring(currency.quantity or 0))
            end
        end
        GameTooltip:Show()
    end)
    wallet:SetScript("OnLeave", function() GameTooltip:Hide() end)
    wallet:SetScript("OnClick", function(button) inventory.OpenWallet(button) end)
    function bags:UpdateFooter() self:UpdateMoney() end
    function bags:OnShow()
        self.closePending = nil
        PlaySound(SOUNDKIT and SOUNDKIT.IG_BACKPACK_OPEN or 862)
    end
    function bags:OnHide()
        PlaySound(SOUNDKIT and SOUNDKIT.IG_BACKPACK_CLOSE or 863)
        if not inventory.companion and not self.followingNative then
            if InCombatLockdown() then self.closePending = true else CloseBlizzardBags() end
        end
    end

    -- the Bank button, before the search box
    local bankButton = SmallButton(bags.top, "Bank", 46)
    bankButton.tip = "Open your bank. Away from a banker it shows what was in it last time."
    bankButton:SetScript("OnClick", function() inventory.ToggleBank() end)
    bags.bankButton = bankButton
    bags:ApplyTheme()
end

--------------------------------------------------
-- 9. THE BANK WINDOW
-- At a banker: live buttons, items move between bank and bags with a right-click or a drag, and the
-- footer holds the bank's bag slots: drag a bag in or out, or buy the next slot.
-- Blizzard's bank window stays open (Blizzard sends right-clicked bag items to the bank only while it
-- is), but always out of sight.
-- Anywhere else: the copy saved at the last visit, read-only.
--------------------------------------------------
local bankOpen = false
function inventory.ToggleBank()
    if inventory.companion and bankOpen then Baganator.CallbackRegistry:TriggerEvent("BankShow")
    else bank:Toggle() end
end
local parking, parked

local function ParkBankFrame()
    if inventory.companion then return end
    local f = _G.BankFrame
    if not f or parking or (InCombatLockdown() and f:IsProtected()) then return end
    parking = true
    if bankOpen then
        if not parked then
            parked = { alpha = f:GetAlpha(), clamp = f:IsClampedToScreen(), points = {} }
            for i = 1, f:GetNumPoints() do parked.points[i] = { f:GetPoint(i) } end
        end
        f:SetAlpha(0)
        f:SetClampedToScreen(false)
        f:ClearAllPoints()
        f:SetPoint("TOPRIGHT", UIParent, "TOPLEFT", -4000, 0)
    elseif parked then
        local point, parent, rel, x = f:GetPoint(1)
        if point == "TOPRIGHT" and parent == UIParent and rel == "TOPLEFT" and x == -4000 then
            f:ClearAllPoints()
            for _, p in ipairs(parked.points) do f:SetPoint(p[1], p[2], p[3], p[4], p[5]) end
        end
        f:SetClampedToScreen(parked.clamp)
        f:SetAlpha(parked.alpha)
        parked = nil
    end
    parking = false
end

-- The bank's bag slots (Forever: bank bags are bank tabs). Tab 1 is the bank itself; tab N (2 and up)
-- is the bag in slot N of the Characterbanktab container, holding bank bag CharacterBankTab_N. The
-- same calls Syndicator's BagCache.lua and Baganator's BankContainerTabSlots.lua use.
local TABS_BAG = BAG_INDEX.Characterbanktab
local BANK_TYPE = Enum.BankType and Enum.BankType.Character
if BANK_TYPE and C_Bank and C_Bank.AutoDepositItemsIntoBank then
    function inventory.DepositReagents()
        if bankOpen and not InCombatLockdown() and not GetCursorInfo() then
            C_Bank.AutoDepositItemsIntoBank(BANK_TYPE)
        end
    end
end

local function BankBagSlotsSupported()
    return TABS_BAG and BANK_TYPE and C_Bank and C_Bank.FetchPurchasedBankTabData and C_Bank.FetchMaxNumBankTabs
        and C_Bank.ShouldUsePlayerBagsInBank and C_Bank.ShouldUsePlayerBagsInBank() or false
end

local bankHooked = false
local function HookBankFrame()
    if inventory.companion then return end
    local f = _G.BankFrame
    if bankHooked or not f then return end
    bankHooked = true
    -- Let Blizzard finish all its anchors before moving the open frame.
    local queued = false
    local function AfterPlacement()
        if parking or queued or not bankOpen then return end
        queued = true
        C_Timer.After(0, function()
            queued = false
            if bankOpen then ParkBankFrame() end
        end)
    end
    hooksecurefunc(f, "SetPoint", AfterPlacement)
    f:HookScript("OnShow", AfterPlacement)
end

-- Syndicator stores one table per visited slot, including {} for an empty slot.
-- It has no visit timestamp or reliable bag-family mask for every recorded tab.
local function RecordedBank()
    local api = Syndicator and Syndicator.API
    if not (api and api.IsReady and api.IsReady() and api.GetCurrentCharacter and api.GetCharacter) then return end
    local owner = api.GetCurrentCharacter()
    local record = owner and api.GetCharacter(owner)
    if not record then return end
    local saved = { items = {}, tiles = {}, total = 0, free = 0, fromProvider = true }
    local function ReadSlots(slots, bagID, family)
        if type(slots) ~= "table" then return end
        local empty = 0
        for slot, item in pairs(slots) do
            if type(slot) == "number" and type(item) == "table" then
                if item.itemID then
                    local cat = CategoryOf(bagID, item)
                    saved.items[#saved.items + 1] = { bag = bagID, slot = slot, cat = cat, itemID = item.itemID,
                        count = item.itemCount, link = item.itemLink, icon = item.iconTexture,
                        quality = item.quality, bound = item.isBound }
                    saved.total = saved.total + 1
                elseif not next(item) then
                    empty = empty + 1
                    saved.total = saved.total + 1
                end
            end
        end
        if empty > 0 then
            for _, tile in ipairs(saved.tiles) do
                if tile.key == family then tile.count = tile.count + empty return end
            end
            saved.tiles[#saved.tiles + 1] = { key = family, count = empty }
        end
    end
    for index, tab in ipairs(record.bankTabs or {}) do
        ReadSlots(tab.slots, BAG_INDEX["CharacterBankTab_" .. index] or index, index == 1 and 0 or "unknown")
    end
    if saved.total == 0 then
        for index, slots in ipairs(record.bank or {}) do
            ReadSlots(slots, index == 1 and (BAG_INDEX.Bank or -1) or NUM_BAGS + index - 1, index == 1 and 0 or "unknown")
        end
    end
    if saved.total == 0 then return end
    saved.free = saved.total - #saved.items
    return saved
end

local bankRetry, retryCount = nil, 0
local function ResetBankRetry()
    if bankRetry then bankRetry:Cancel() bankRetry = nil end
    retryCount = 0
end

local function ReadBank()
    local data = CollectLive(BankList())
    if BAG_INDEX.CharacterBankTab_1 and SlotCount(BAG_INDEX.CharacterBankTab_1) == 0 then data.ready = false end
    if BankBagSlotsSupported() then
        local tabs = C_Bank.FetchPurchasedBankTabData(BANK_TYPE)
        if not tabs or not tabs[1] then data.ready = false end
        for i = 2, #(tabs or {}) do
            local id = BAG_INDEX["CharacterBankTab_" .. i]
            if id and SlotCount(id) == 0 and C_Container.GetContainerItemInfo(TABS_BAG, i) then data.ready = false end
        end
    end
    local key = CharacterKey()
    if not (key and data.ready) then
        -- A banker can open before the character, tab list and item slots are ready.
        -- Recheck even when a second BAG_UPDATE never comes or the compact view is closed.
        if bankOpen and not bankRetry and retryCount < 6 then
            retryCount = retryCount + 1
            bankRetry = C_Timer.NewTimer(min(2, 0.15 * 2 ^ (retryCount - 1)), function()
                bankRetry = nil
                if bankOpen and ReadBank().ready then bank:RequestLayout() end
            end)
        end
        return data
    end
    ResetBankRetry()
    -- Compare against the last visit before replacing that snapshot, including on the first
    -- update after login. Bank data can already be inaccessible at BANKFRAME_CLOSED.
    if not bank.baseline or not bank.frame:IsVisible() then bank:Track(data) end
    db.banks[key] = inventory.Snapshot(data)
    return data
end

local function Ago(t)
    local s = max(0, time() - (t or 0))
    if s < 3600 then return ("%d min ago"):format(max(1, floor(s / 60))) end
    if s < 48 * 3600 then return ("%d h ago"):format(floor(s / 3600)) end
    return ("%d days ago"):format(floor(s / 86400))
end

local function BuildBankWindow()
    bank = CreateView("BagkeeperBankFrame", "Bank", db.bankWindow)
    bank.pool, bank.poolUsed = {}, 0
    function bank:ModeChanged() return (self.laidOutLive == true) ~= bankOpen end

    function bank:Prepare()
        if bankOpen then self:EnsureLiveButtons(BankList()) end
    end

    function bank:Collect()
        self.emptyMessage, self.minRows = nil, nil
        if bankOpen then
            local live = ReadBank()
            if live.ready then return live end
        end
        local data = { groups = NewGroups(), emptyList = {}, tiles = {}, free = 0, total = 0 }
        local saved = db.banks[CharacterKey()]
        if not (type(saved) == "table" and ((saved.total or 0) > 0 or (saved.items and next(saved.items)))) then
            saved = RecordedBank()
        end
        self.displayedBank = saved
        if type(saved) ~= "table" or (not saved.items and not saved.total) then
            self.emptyMessage = bankOpen and "Waiting for bank data."
                or "Bagkeeper hasn't seen your bank yet. Visit a banker once and it will remember what's inside."
            self.minRows = 2
            return data
        end
        local occupied = 0
        for i, s in ipairs(saved.items or {}) do
            if s.itemID then
                local info = { itemID = s.itemID, hyperlink = s.link, iconFileID = s.icon, quality = s.quality,
                               stackCount = s.count, isBound = s.bound, hasNoValue = s.hasNoValue }
                if not info.hyperlink and C_Item.GetItemInfo then
                    local _, link, quality, _, _, _, _, _, _, icon = C_Item.GetItemInfo(s.itemID)
                    info.hyperlink, info.quality, info.iconFileID = link, info.quality or quality, info.iconFileID or icon
                end
                local cat = s.cat
                -- Older copies stored the displayed category, which could depend on the toggles.
                if not saved.tiles and cat ~= "quest" then cat = CategoryOf(s.bag, info) end
                -- copies saved up to 0.2.8 have the crates as consumables
                if cat == "consumable" and IsTradeCrate(s.itemID) then cat = "trade" end
                local e = MakeEntry(s.bag or 0, s.slot or i, info, Shown(cat))
                e.inSet = s.inSet
                tinsert(data.groups[e.cat], e)
                occupied = occupied + 1
            end
        end
        data.free = saved.free or max(0, (saved.total or 0) - occupied)
        data.total = max(saved.total or 0, occupied + data.free)
        data.ready = not saved.fromProvider and data.total > 0 and data.total == occupied + data.free
        -- Older copies have only the total free count; the next visit records the bag types.
        data.tiles = saved.tiles or (data.free > 0 and { { key = 0, count = data.free } } or {})
        data.mainFree, data.mainTotal = saved.mainFree, saved.mainTotal
        -- the empty slots, grouped by bag type as they were at the banker
        local n = 0
        for _, t in ipairs(data.tiles) do
            for _ = 1, min(t.count or 0, data.free - n) do
                n = n + 1
                data.emptyList[n] = EmptyEntry(0, n)
                data.emptyList[n].family = t.key
            end
        end
        for i = n + 1, data.free do data.emptyList[i] = EmptyEntry(0, i) end
        return data
    end

    function bank:ReleaseAll() self.poolUsed = 0 end

    -- new in the bank = more than the saved copy from the last visit had
    function bank:InitialBaseline()
        local saved = db.banks[CharacterKey()]
        if type(saved) ~= "table" or not saved.items or (saved.total or 0) == 0 then return nil end
        local totals = {}
        for _, s in ipairs(saved.items) do
            if s.itemID then totals[s.itemID] = (totals[s.itemID] or 0) + (s.count or 1) end
        end
        return totals
    end

    function bank:ButtonFor(e)
        if e.live then return self:LiveButtonFor(e) end
        self.poolUsed = self.poolUsed + 1
        local b = self.pool[self.poolUsed]
        if not b then
            b = NewCachedButton(self.grid)
            self.pool[self.poolUsed] = b
        end
        return b
    end

    function bank:FillButton(b, info, e)
        if e.live then FillLive(b, info, e) else FillCached(b, info, e) end
    end

    function bank:TileFor(g)
        if self.laidOutLive then return self:LiveTileFor(g) end
        return self:ButtonFor(g)
    end

    local deposit
    if inventory.DepositReagents then
        deposit = SmallButton(bank.footer, "Deposit reagents", 110)
        deposit.tip = "Move crafting reagents from your bags to your character bank."
        deposit:SetPoint("RIGHT", bank.footer.top, "RIGHT")
        deposit:SetScript("OnClick", inventory.DepositReagents)
        deposit:Hide()
    end

    function bank:UpdateFooter()
        local footer = self.footer
        local showDeposit = deposit and bankOpen and self.laidOutLive
        if deposit then deposit:SetShown(not not showDeposit) end
        footer.top:SetShown(not showDeposit)
        self.title:SetText(self.laidOutLive and "Bank" or "Bank |cff8f8275(saved)|r")
        if self.laidOutLive then
            local c = Theme().accent
            footer.top:SetText("At the banker")
            footer.top:SetTextColor(c[1], c[2], c[3])
        else
            local saved = self.displayedBank
            if saved and saved.fromProvider then
                footer.top:SetText("Recorded by Syndicator")
                footer.free:SetText(("%d / %d occupied"):format(#saved.items, saved.total))
                footer.free:SetTextColor(P.warmGrey[1], P.warmGrey[2], P.warmGrey[3])
            elseif saved then
                footer.top:SetText(saved.time and ("Saved " .. Ago(saved.time)) or "Saved bank")
            else
                footer.top:SetText(bankOpen and "Waiting for bank data" or "Not saved yet")
            end
            footer.top:SetTextColor(P.warmGrey[1], P.warmGrey[2], P.warmGrey[3])
        end
    end

    -- the bag slots at the footer's left, before any free-slot tiles
    local slotHolder = CreateFrame("Frame", nil, bank.footer)
    slotHolder:SetSize(1, 1)
    slotHolder:SetPoint("LEFT")
    if TABS_BAG then slotHolder:SetID(TABS_BAG) end
    local slotButtons, buyButton = {}, nil

    local function BuyButton()
        if buyButton or InCombatLockdown() then return buyButton end
        -- Blizzard's own purchase script (a secure template): it asks to confirm and pays
        local ok, b = pcall(CreateFrame, "ItemButton", nil, slotHolder, "BankPanelPurchaseButtonScriptTemplate")
        if not ok or not b then return nil end
        SkinButton(b)
        b:SetAttribute("overrideBankType", BANK_TYPE)
        if SetItemButtonTexture then pcall(SetItemButtonTexture, b, "Interface\\Icons\\INV_Misc_Bag_10") end
        if b.bagkeeperIcon then
            b.bagkeeperIcon:SetDesaturated(true)
            b.bagkeeperIcon:SetAlpha(0.45)
        end
        b.bagkeeperFree:SetText("+")
        b.bagkeeperFree:SetTextColor(P.goldOn[1], P.goldOn[2], P.goldOn[3])
        b.bagkeeperFree:Show()
        b:HookScript("OnClick", function() PlaySound(SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPTION or 857) end)
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(BankBagSlotsSupported() and "Buy a bank bag slot" or "Buy a bank tab")
            local next = C_Bank.FetchNextPurchasableBankTabData and C_Bank.FetchNextPurchasableBankTabData(BANK_TYPE)
            local cost = next and next.tabCost
            if type(cost) == "number" then
                local money = GetMoneyString(cost, true)
                if cost > GetMoney() then GameTooltip:AddLine("Cost: |cffff4040" .. money .. "|r", 1, 1, 1)
                else GameTooltip:AddLine("Cost: " .. money, 1, 1, 1) end
            end
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        b:Hide()
        buyButton = b
        return b
    end

    local function FillBankSlot(b, index)
        local info = C_Container.GetContainerItemInfo(TABS_BAG, index)
        FillLive(b, info, nil)
        local tabBag = BAG_INDEX["CharacterBankTab_" .. index]
        if b.Count then
            local freeN = info and tabBag and C_Container.GetContainerNumFreeSlots(tabBag)
            b.Count:SetText(freeN or "")
            b.Count:SetShown(freeN ~= nil)
        end
    end

    function bank:RefreshBankSlots()
        for index, b in pairs(slotButtons) do if b:IsShown() then FillBankSlot(b, index) end end
    end

    function bank:RefreshCost()
        if buyButton and buyButton:IsVisible() and GameTooltip:IsOwned(buyButton) then
            buyButton:GetScript("OnEnter")(buyButton)
        end
    end

    function bank:FooterLead(place)
        for _, b in pairs(slotButtons) do b:Hide() end
        if buyButton then buyButton:Hide() end
        if not (self.laidOutLive and BANK_TYPE and C_Bank and C_Bank.FetchPurchasedBankTabData and C_Bank.FetchMaxNumBankTabs) then return end
        local tabs = C_Bank.FetchPurchasedBankTabData(BANK_TYPE)
        if not tabs then return end
        local purchased = #tabs
        local maxTabs = C_Bank.FetchMaxNumBankTabs(BANK_TYPE) or 0
        for index = 2, inventory.features.bankSlots and BankBagSlotsSupported() and purchased or 1 do
            local b = slotButtons[index]
            if not b and not InCombatLockdown() then
                b = NewLiveButton(slotHolder, index)
                b.bagkeeperBankSlot = index
                slotButtons[index] = b
            end
            if b then
                place(b)
                FillBankSlot(b, index)
            end
        end
        if purchased < maxTabs and (not C_Bank.FetchNextPurchasableBankTabData or C_Bank.FetchNextPurchasableBankTabData(BANK_TYPE)) then
            local b = BuyButton()
            if b then
                place(b)
                Dress(b, nil, nil)
                b.bagkeeperFree:SetText("+")
                b.bagkeeperFree:Show()
            end
        end
    end

    function bank:OnShow()
        PlaySound(SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPEN or 850)
    end

    function bank:OnHide()
        PlaySound(SOUNDKIT and SOUNDKIT.IG_MAINMENU_CLOSE or 851)
        -- closing the window ends the visit, as Blizzard's does
        if bankOpen then
            if C_Bank and C_Bank.CloseBankFrame then C_Bank.CloseBankFrame()
            elseif CloseBankFrame then CloseBankFrame() end
        end
    end

    bank:ApplyTheme()
end

--------------------------------------------------
-- 10. SETTINGS
-- A window in the chosen theme: the gear in either window, /bagkeeper config, the addon compartment, or
-- Options > AddOns > Bagkeeper. Every change applies at once.
--------------------------------------------------
local settings

local function BothViews(method, ...)
    bags[method](bags, ...)
    bank[method](bank, ...)
end

local function Relayout() BothViews("RequestLayout") end

local function ApplyAllThemes()
    for _, apply in ipairs(themed) do apply() end
    local c = Theme().accent
    for _, fs in ipairs(accentTexts) do fs:SetTextColor(c[1], c[2], c[3]) end
    for _, b in ipairs(smallButtons) do PaintSmall(b, false) end
    for _, g in ipairs(gears) do PaintGear(g, false) end
end

local function SectionTitle(parent, text, y)
    local fs = Accent(parent:CreateFontString(nil, "OVERLAY", "GameFontNormal"))
    fs:SetPoint("TOPLEFT", 16, y)
    fs:SetText(text)
    local line = parent:CreateTexture(nil, "ARTWORK")
    line:SetHeight(1)
    line:SetPoint("LEFT", fs, "RIGHT", 8, 0)
    line:SetPoint("RIGHT", parent, "RIGHT", -16, 0)
    line:SetColorTexture(1, 1, 1)
    line:SetGradient("HORIZONTAL", CreateColor(P.bronze2[1], P.bronze2[2], P.bronze2[3], 0.9),
                                   CreateColor(P.bronze2[1], P.bronze2[2], P.bronze2[3], 0))
    return fs
end

-- a bronze box that fills gold when on, its label clickable too
local function Checkbox(parent, label, tip, get, set)
    local b = CreateFrame("Button", nil, parent)
    b:SetHeight(20)
    local box = CreateFrame("Frame", nil, b, "BackdropTemplate")
    box:SetSize(16, 16)
    box:SetPoint("LEFT")
    box:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    box:SetBackdropColor(P.ground[1], P.ground[2], P.ground[3], 0.9)
    box:SetBackdropBorderColor(P.bronze3[1], P.bronze3[2], P.bronze3[3], 1)
    local fill = box:CreateTexture(nil, "OVERLAY")
    fill:SetPoint("TOPLEFT", 3, -3)
    fill:SetPoint("BOTTOMRIGHT", -3, 3)
    fill:SetColorTexture(P.goldOn[1], P.goldOn[2], P.goldOn[3], 1)
    local fs = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    fs:SetPoint("LEFT", box, "RIGHT", 8, 0)
    fs:SetText(label)
    b:SetWidth(24 + fs:GetStringWidth() + 4)
    function b:Refresh() fill:SetShown(get() and true or false) end
    b:SetScript("OnClick", function(self)
        set(not get())
        self:Refresh()
        PlaySound(SOUNDKIT and SOUNDKIT.U_CHAT_SCROLL_BUTTON or 1115)
    end)
    b:SetScript("OnEnter", function(self)
        box:SetBackdropBorderColor(P.bronze5[1], P.bronze5[2], P.bronze5[3], 1)
        ShowTip(self, tip)
    end)
    b:SetScript("OnLeave", function()
        box:SetBackdropBorderColor(P.bronze3[1], P.bronze3[2], P.bronze3[3], 1)
        GameTooltip:Hide()
    end)
    b:Refresh()
    return b
end

-- a thin bronze track with a value; changes apply as you drag
local function Slider(parent, label, minV, maxV, stepV, fmt, get, set)
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetSize(220, 36)
    local fs = holder:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    fs:SetPoint("TOPLEFT")
    fs:SetText(label)
    local value = holder:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    value:SetPoint("TOPRIGHT")
    value:SetTextColor(P.goldOn[1], P.goldOn[2], P.goldOn[3])
    local s = CreateFrame("Slider", nil, holder)
    s:SetOrientation("HORIZONTAL")
    s:SetHeight(14)
    s:SetPoint("BOTTOMLEFT")
    s:SetPoint("BOTTOMRIGHT")
    s:SetMinMaxValues(minV, maxV)
    s:SetValueStep(stepV)
    if s.SetObeyStepOnDrag then s:SetObeyStepOnDrag(true) end
    local track = s:CreateTexture(nil, "BACKGROUND")
    track:SetHeight(4)
    track:SetPoint("LEFT")
    track:SetPoint("RIGHT")
    track:SetColorTexture(P.bronze1[1], P.bronze1[2], P.bronze1[3], 0.9)
    local thumb = s:CreateTexture(nil, "OVERLAY")
    thumb:SetSize(10, 14)
    thumb:SetColorTexture(P.bronze4[1], P.bronze4[2], P.bronze4[3], 1)
    s:SetThumbTexture(thumb)
    s:EnableMouseWheel(true)
    s:SetScript("OnMouseWheel", function(self, delta) self:SetValue(self:GetValue() + delta * stepV) end)
    local ready = false
    s:SetScript("OnValueChanged", function(_, v)
        v = floor(v / stepV + 0.5) * stepV
        value:SetText(fmt:format(v))
        if ready and v ~= get() then set(v) end
    end)
    function holder:Refresh()
        ready = false
        s:SetValue(get())
        value:SetText(fmt:format(get()))
        ready = true
    end
    holder:Refresh()
    return holder
end

local function SetColumns(view, v)
    view.cfg.columns = v
    view:RequestLayout()
end

-- the corner grip changed the columns: the open settings window shows the new count
function View:OnColumnsChanged()
    if settings and settings:IsShown() then settings:GetScript("OnShow")(settings) end
end

local function BuildSettings()
    local f = CreateFrame("Frame", "BagkeeperSettings", UIParent, "BackdropTemplate")
    settings = f
    f:SetSize(652, 640)
    RestorePosition(f, db, "settingsPoint", DEFAULTS.settingsPoint)
    f:SetFrameStrata("DIALOG")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        self:SetUserPlaced(false)
        SavePosition(self, db, "settingsPoint")
    end)
    f:Hide()
    tinsert(UISpecialFrames, "BagkeeperSettings")
    BuildSkin(f)
    local base = f:GetFrameLevel()

    -- everything sits on a layer above the skin
    local shell = CreateFrame("Frame", nil, f)
    shell:SetAllPoints()
    shell:SetFrameLevel(base + 5)
    local body = CreateFrame("Frame",nil,shell)
    body:SetPoint("TOPLEFT",152,0)
    body:SetPoint("BOTTOMRIGHT")

    local title = Accent(shell:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge"))
    title:SetText("Bagkeeper Settings")
    local close = CreateFrame("Button", nil, shell, "UIPanelCloseButton")
    close:SetSize(26, 26)
    close:SetFrameLevel(base + 40)
    close:SetScript("OnClick", function() f:Hide() end)
    local divider = Divider(f)

    local controls = {}
    local function Add(c) controls[#controls + 1] = c return c end

    -- Theme
    SectionTitle(body, "Theme", -60)
    local themeButtons = {}
    local function PaintThemeButtons()
        local _, current = Theme()
        for _, b in ipairs(themeButtons) do
            b.selected = b.key == current
            PaintSmall(b, false)
        end
    end
    for i, th in ipairs(THEMES) do
        local b = SmallButton(body, th.label, 106)
        b:SetPoint("TOPLEFT", 20 + (i - 1) * 116, -84)
        b.key = th.key
        b.tip = th.tip
        if (th.key == "forever" and not heavyOK) or (th.key == "blizzard" and not blizzOK) then
            b.tip = th.tip .. "\n\n|cffff6060Not available on this client.|r"
        end
        b:SetScript("OnClick", function(self)
            if (self.key == "forever" and not heavyOK) or (self.key == "blizzard" and not blizzOK) then return end
            db.theme = self.key
            ApplyAllThemes()
            PaintThemeButtons()
        end)
        themeButtons[i] = b
    end

    -- Windows
    SectionTitle(body, "Windows", -122)
    Add(Slider(body, "Bag columns", MIN_COLS, MAX_COLS, 1, "%d",
        function() return db.columns end, function(v) SetColumns(bags, v) end)):SetPoint("TOPLEFT", 20, -146)
    Add(Slider(body, "Bank columns", MIN_COLS, MAX_COLS, 1, "%d",
        function() return db.bankWindow.columns end, function(v) SetColumns(bank, v) end)):SetPoint("TOPLEFT", 260, -146)
    Add(Slider(body, "Scale", 0.6, 1.5, 0.05, "%.2f",
        function() return db.scale end,
        function(v)
            db.scale = v
            BothViews("ApplyGeometry")
        end)):SetPoint("TOPLEFT", 20, -192)
    Add(Checkbox(body, "Lock window positions", "The bag and bank windows can't be dragged.",
        function() return db.locked end, function(v) db.locked = v end)):SetPoint("TOPLEFT", 260, -206)

    -- Layout
    SectionTitle(body, "Layout", -242)
    Add(Slider(body, "Icon size", 24, 56, 1, "%d",
        function() return db.iconSize end, function(v) db.iconSize = v Relayout() end)):SetPoint("TOPLEFT", 20, -266)
    Add(Slider(body, "Space between slots", 0, 12, 1, "%d",
        function() return db.spacing end, function(v) db.spacing = v Relayout() end)):SetPoint("TOPLEFT", 260, -266)
    Add(Slider(body, "Space between categories", 0, 40, 1, "%d",
        function() return db.categoryGap end, function(v) db.categoryGap = v Relayout() end)):SetPoint("TOPLEFT", 20, -312)
    Add(Slider(body, "Category name size", 8, 16, 1, "%d",
        function() return db.labelSize end, function(v) db.labelSize = v Relayout() end)):SetPoint("TOPLEFT", 260, -312)
    Add(Checkbox(body, "Each category on a new row",
        "Every category starts at the left edge of its own row. Clearest, but the window needs more rows.",
        function() return db.newRow end, function(v) db.newRow = v Relayout() end)):SetPoint("TOPLEFT", 20, -358)

    -- Category look: three choices in a row
    local looks = CreateFrame("Frame", nil, body)
    looks:SetSize(222, 20)
    looks:SetPoint("TOPLEFT", 260, -366)   -- its small label above clears the sliders
    local LOOKS = {
        { key = "cards", label = "Cards", tip = "Each category in its own dark panel with a thin edge." },
        { key = "lines", label = "Lines", tip = "A thin line from each category's name to the end of the group." },
        { key = "plain", label = "Plain", tip = "Just the names, with a short line between categories that share a row." },
    }
    looks.buttons = {}
    function looks:Refresh()
        for _, b in ipairs(self.buttons) do
            b.selected = db.groupStyle == b.key
            PaintSmall(b, false)
        end
    end
    for i, l in ipairs(LOOKS) do
        local b = SmallButton(looks, l.label, 70)
        b:SetPoint("LEFT", (i - 1) * 76, 0)
        b.key, b.tip = l.key, l.tip
        b:SetScript("OnClick", function(self)
            db.groupStyle = self.key
            looks:Refresh()
            Relayout()
        end)
        looks.buttons[i] = b
    end
    local looksLabel = body:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    looksLabel:SetPoint("BOTTOMLEFT", looks, "TOPLEFT", 0, 3)
    looksLabel:SetText("Category look")
    looksLabel:SetTextColor(P.warmGrey[1], P.warmGrey[2], P.warmGrey[3])
    Add(looks)

    -- Items
    SectionTitle(body, "Items", -394)
    Add(Checkbox(body, "Show every empty slot",
        "On: each empty slot has its own place in the grid, after the items.\nOff: one tile per bag type in the footer, with how many slots are free.",
        function() return db.emptyEach end, function(v) db.emptyEach = v Relayout() end)):SetPoint("TOPLEFT", 20, -416)
    Add(Checkbox(body, "Item level on gear", "The item level in the corner of weapons and armor.",
        function() return db.itemLevel end, function(v) db.itemLevel = v Relayout() end)):SetPoint("TOPLEFT", 260, -416)
    Add(Checkbox(body, "Rarity-colored rims",
        "Uncommon and better items get a rim in their quality color.",
        function() return db.rarity end, function(v) db.rarity = v Relayout() end)):SetPoint("TOPLEFT", 20, -440)

    -- Categories
    SectionTitle(body, "Categories", -476)
    local note = body:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    note:SetPoint("TOPLEFT", 20, -496)
    note:SetText("Turned off, a category's items go to Miscellaneous.")
    note:SetTextColor(P.warmGrey[1], P.warmGrey[2], P.warmGrey[3])
    local i = 0
    for _, c in ipairs(CATEGORIES) do
        if c.key ~= "misc" then
            local col, row = i % 4, floor(i / 4)
            Add(Checkbox(body, c.label, nil,
                function() return not db.catOff[c.key] end,
                function(v)
                    db.catOff[c.key] = (not v) or nil
                    Relayout()
                end)):SetPoint("TOPLEFT", 20 + col * 118, -516 - row * 24)
            i = i + 1
        end
    end

    -- foot
    local reset = SmallButton(body, "Reset window positions", 170)
    reset:SetPoint("BOTTOMLEFT", 16, 16)
    reset.tip = "Puts the bag, bank and settings windows back in their first places."
    reset:SetScript("OnClick", function()
        db.point = CopyTable(DEFAULTS.point)
        db.bankWindow.point = CopyTable(DEFAULTS.bankWindow.point)
        db.settingsPoint = CopyTable(DEFAULTS.settingsPoint)
        RestorePosition(f, db, "settingsPoint", DEFAULTS.settingsPoint)
        bags:ApplyGeometry()
        bank:ApplyGeometry()
    end)
    local refreshTabs=inventory.SettingsTabs(f,shell,body,SmallButton,PaintSmall)
    local done = SmallButton(shell, "Done", 80)
    done:SetPoint("BOTTOMRIGHT", -16, 16)
    done:SetScript("OnClick", function() f:Hide() end)

    local function ApplySettingsTheme()
        local t = Theme()
        ApplySkin(f)
        PlaceClose(close, f, t)
        title:ClearAllPoints()
        if t.blizzard then title:SetPoint("TOP", f, "TOP", 0, -5)
        else title:SetPoint("LEFT", f, "TOPLEFT", 16, RowY(t)) end
        PlaceDivider(divider, f, "TOP", -38)
    end
    themed[#themed + 1] = ApplySettingsTheme
    ApplySettingsTheme()

    f:SetScript("OnShow", function()
        for _, c in ipairs(controls) do c:Refresh() end
        PaintThemeButtons()
        refreshTabs()
    end)
end

OpenSettings = function()
    if not settings then return end
    settings:SetShown(not settings:IsShown())
end

-- the addon compartment (TOC) and Options > AddOns
function Bagkeeper_OpenSettings() OpenSettings() end

local function RegisterOptionsEntry()
    if not (Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory) then return end
    local canvas = CreateFrame("Frame")
    local text = canvas:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    text:SetPoint("TOPLEFT", 16, -16)
    text:SetText("Bagkeeper's settings have their own window.")
    local open = CreateFrame("Button", nil, canvas, "UIPanelButtonTemplate")
    open:SetSize(180, 24)
    open:SetPoint("TOPLEFT", text, "BOTTOMLEFT", 0, -12)
    open:SetText("Open Bagkeeper settings")
    -- opens above the game's Options (DIALOG strata); Blizzard's panel is left alone
    open:SetScript("OnClick", function()
        if not settings:IsShown() then OpenSettings() end
    end)
    pcall(function()
        local category = Settings.RegisterCanvasLayoutCategory(canvas, "Bagkeeper")
        Settings.RegisterAddOnCategory(category)
    end)
end

--------------------------------------------------
-- 11. BLIZZARD'S BAG WINDOWS
-- Blizzard still opens and closes its bags (the B key, the bag buttons, vendors, the mailbox): its
-- windows for Bagkeeper's bags live under a hidden parent and Bagkeeper's bag window follows their state.
--------------------------------------------------
local hiddenParent = CreateFrame("Frame")
hiddenParent:Hide()

local originalParents = {}
local function ClaimFrame(frame)
    if InCombatLockdown() then return end
    if frame == _G.ContainerFrameCombinedBags or OWN_BAGS[frame:GetID()] then
        if frame:GetParent() ~= hiddenParent then
            originalParents[frame] = frame:GetParent()
            frame:SetParent(hiddenParent)
        end
    elseif frame:GetParent() == hiddenParent then
        frame:SetParent(originalParents[frame] or UIParent)
        originalParents[frame] = nil
    end
end

local function BlizzardBagsOpen()
    for frame in pairs(watched) do
        if frame:IsShown() and (frame == _G.ContainerFrameCombinedBags or OWN_BAGS[frame:GetID()]) then return true end
    end
    return false
end

local syncQueued = false
local function Sync()
    if inventory.companion then
        if bags.pendingOpen ~= nil then bags:SetOpen(bags.pendingOpen) end
        return
    end
    if syncQueued then return end
    syncQueued = true
    C_Timer.After(0, function()
        syncQueued = false
        for frame in pairs(watched) do ClaimFrame(frame) end
        local open = BlizzardBagsOpen()
        if not open then bags.closePending = nil end
        if not bags.closePending then
            bags.followingNative = true
            if bags.frame:IsShown() ~= open or bags.pendingOpen ~= nil then bags:SetOpen(open) end
            bags.followingNative = nil
        end
    end)
end

local function WatchFrame(frame)
    if type(frame) ~= "table" or not frame.GetID or watched[frame] then return end
    watched[frame] = true
    for _, method in ipairs({ "SetID", "Show", "Hide", "SetShown" }) do
        if frame[method] then hooksecurefunc(frame, method, Sync) end
    end
end

local function WatchContainers()
    if inventory.companion then return end
    WatchFrame(_G.ContainerFrameCombinedBags)
    for i = 1, (NUM_CONTAINER_FRAMES or 13) do
        WatchFrame(_G["ContainerFrame" .. i])
    end
    Sync()
end

local function TakeOverBlizzardBags()
    WatchContainers()
    if EventRegistry then
        EventRegistry:RegisterCallback("ContainerFrame.OpenBag", function(_, frame) WatchFrame(frame) Sync() end, bags)
    end
    for _, fn in ipairs({ "OpenAllBags", "CloseAllBags", "ToggleAllBags", "ToggleBackpack", "OpenBackpack",
                          "CloseBackpack", "ToggleBag", "OpenBag", "CloseBag" }) do
        if type(_G[fn]) == "function" then hooksecurefunc(fn, Sync) end
    end
end

--------------------------------------------------
-- 12. EVENTS AND SLASH COMMAND
--------------------------------------------------
local events = CreateFrame("Frame")

local function BankChanged()
    if not bankOpen then return end
    ReadBank()
    bank:RequestLayout()
end

local function OnEvent(_, event, ...)
    if event == "PLAYER_LOGIN" then
        LoadDB()
        if C_AddOns.IsAddOnLoaded("Baganator") then
            if not (Baganator and Baganator.API and Baganator.API.RegisterRegion and Baganator.CallbackRegistry
                and Syndicator and Syndicator.API) then
                print("|cffcc9957Bagkeeper:|r This Baganator installation cannot share its bag controls.")
                return
            end
            inventory.companion = true
        end
        heavyOK = C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo("heavybronze-frame-basic") ~= nil or false
        inventory.rules = inventory.MakeRules(db.customCategories)
        BuildBagWindow()
        BuildBankWindow()
        inventory.Initialize(db, bags, bank, function()
            inventory.rules = inventory.MakeRules(db.customCategories)
            BothViews("ApplyGeometry")
            ApplyAllThemes()
            if not db.showSimilar then bags:Similar() bank:Similar() end
            if settings and settings:IsShown() then settings:GetScript("OnShow")(settings) end
        end, function() return bankOpen end)
        BuildSettings()
        inventory.InstallTooltips(db, CharacterKey, BagList)
        RegisterOptionsEntry()
        ApplyAllThemes()
        if inventory.companion then inventory.ConnectBaganator()
        else TakeOverBlizzardBags() HookBankFrame() end
        for _, e in ipairs({ "ADDON_LOADED", "PLAYER_ENTERING_WORLD", "PLAYER_LOGOUT", "BAG_UPDATE", "BAG_UPDATE_DELAYED", "USE_COMBINED_BAGS_CHANGED",
                             "ITEM_LOCK_CHANGED", "BAG_UPDATE_COOLDOWN", "PLAYER_MONEY", "MODIFIER_STATE_CHANGED",
                             "QUEST_ACCEPTED", "QUEST_REMOVED", "QUEST_LOG_UPDATE", "UNIT_QUEST_LOG_CHANGED", "PLAYER_REGEN_ENABLED",
                             "GET_ITEM_INFO_RECEIVED", "ITEM_DATA_LOAD_RESULT", "PLAYER_EQUIPMENT_CHANGED", "EQUIPMENT_SETS_CHANGED", "PLAYER_LEVEL_UP",
                             "BANKFRAME_OPENED", "BANKFRAME_CLOSED",
                             "PLAYERBANKSLOTS_CHANGED", "PLAYERBANKBAGSLOTS_CHANGED", "BANK_TABS_CHANGED",
                             "BANK_TAB_SETTINGS_UPDATED", "BAG_CONTAINER_UPDATE" }) do
            pcall(events.RegisterEvent, events, e)
        end
    elseif event == "ADDON_LOADED" then
        if bankOpen and not bankHooked then HookBankFrame() ParkBankFrame() end
    elseif event == "PLAYER_LOGOUT" then
        local data, key = bags:Collect(), inventory.RememberMoney()
        if key and data.ready then db.characters[key].bags = inventory.Snapshot(data) end
        if bags.active then bags:MarkSeen() end
        if bank.active then bank:MarkSeen() end
    elseif event == "BANKFRAME_OPENED" then
        if inventory.companion and bank.frame:IsShown() then bank:SetOpen(false) end
        bankOpen = true
        HookBankFrame()
        ParkBankFrame()
        ReadBank()
        if bank.frame:IsShown() then bank:RequestLayout() end
        if not inventory.companion then bank:SetOpen(true) end
    elseif event == "BANKFRAME_CLOSED" then
        if bankOpen then
            bankOpen = false
            inventory.CancelSort(bank)
            ResetBankRetry()
            bank:SetOpen(false)
            ParkBankFrame()
            if not InCombatLockdown() then bank:Layout(true) end
        end
    elseif event == "BAG_UPDATE" then
        local id = ...
        if OWN_BAGS[id] then
            if bags.inWorld and not bags.baseline then bags:Layout(true) else bags:RequestLayout() end
        else
            BankChanged()
        end
    elseif event == "USE_COMBINED_BAGS_CHANGED" then
        WatchContainers()
    elseif event == "PLAYER_ENTERING_WORLD" or event == "BAG_UPDATE_DELAYED" or event == "PLAYER_REGEN_ENABLED" or event == "BAG_CONTAINER_UPDATE" then
        if event == "BAG_UPDATE_DELAYED" and bags.inWorld and bags.baseline then
            bags:Track(bags:Collect())
        end
        if event == "PLAYER_ENTERING_WORLD" then
            bags.inWorld = true
            WatchContainers()
            if not bankOpen then bank:Layout(true) end
        end
        if event == "PLAYER_REGEN_ENABLED" then
            ParkBankFrame()
            if bags.closePending then bags.closePending = nil CloseBlizzardBags() end
            if bank.pendingOpen ~= nil then bank:SetOpen(bank.pendingOpen) end
            bank:Layout(true)
            Sync()
        end
        if bags.inWorld and (not bags.hasLayout or not bags.baseline or event == "BAG_CONTAINER_UPDATE" or event == "PLAYER_REGEN_ENABLED") then
            bags:Layout(true)
        else
            bags:EnsureLiveButtons(BagList())
            bags:RequestLayout()
        end
        BankChanged()
    elseif event == "PLAYERBANKSLOTS_CHANGED" or event == "PLAYERBANKBAGSLOTS_CHANGED"
        or event == "BANK_TABS_CHANGED" or event == "BANK_TAB_SETTINGS_UPDATED" then
        bags:RequestLayout()
        BankChanged()
    elseif event == "ITEM_LOCK_CHANGED" then
        local bag, slot = ...
        if bag and slot then BothViews("RefreshSlot", bag, slot) end
        if bankOpen and bag == TABS_BAG then bank:RequestLayout() end
    elseif event == "MODIFIER_STATE_CHANGED" then
        if db.showSimilar then BothViews("Similar") end
        if inventory.features.toolbarAlt then inventory.Toolbar(bags); inventory.Toolbar(bank) end
    elseif event == "BAG_UPDATE_COOLDOWN" then
        BothViews("RefreshCooldowns")
    elseif event == "PLAYER_MONEY" then
        if bags.frame:IsShown() then bags:UpdateMoney() end
        if bankOpen then bank:RefreshCost() end
    elseif event == "UNIT_QUEST_LOG_CHANGED" then
        if ... == "player" then Relayout() end
    elseif event == "GET_ITEM_INFO_RECEIVED" or event == "ITEM_DATA_LOAD_RESULT" then
        BothViews("ItemDataArrived", ...)
    else
        Relayout()
    end
end
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", OnEvent)

local function Say(msg) print("|cffcc9957Bagkeeper:|r " .. msg) end

BINDING_HEADER_BAGKEEPER = "Bagkeeper"
BINDING_NAME_BAGKEEPER_TOGGLE = "Toggle compact bags"
BINDING_NAME_BAGKEEPER_GUILD = "Open guild bank"
BINDING_NAME_BAGKEEPER_WALLET = "Open gold and currencies"
BINDING_NAME_BAGKEEPER_BANK = "Toggle bank"
BINDING_NAME_BAGKEEPER_SEARCH = "Search bags"
BINDING_NAME_BAGKEEPER_ACCOUNT = "Browse account inventory"

function Bagkeeper_FocusSearch()
    if not bags then return end
    if not bags.frame:IsShown() then
        if inventory.companion then inventory.ToggleCompact() else OpenAllBags() end
    end
    C_Timer.After(0, function()
        if bags.frame:IsVisible() then
            bags.search:Show(); bags.search:SetFocus(); bags.search:HighlightText()
        end
    end)
end

SLASH_BAGKEEPER1 = "/bagkeeper"
SLASH_BAGKEEPER2 = "/bk"
SlashCmdList.BAGKEEPER = function(msg)
    if not bags then Say("Bagkeeper is not ready.") return end
    local cmd = (msg or ""):lower():match("^(%S*)")
    if cmd == "" then
        if inventory.companion then inventory.ToggleCompact() else ToggleAllBags() end
    elseif cmd == "guild" then
        inventory.OpenGuild()
    elseif cmd == "wallet" then
        inventory.OpenWallet()
    elseif cmd == "tools" then
        inventory.OpenTab("Display",bags)
    elseif cmd == "find" or cmd == "browse" then
        inventory.Browse(nil, inventory.Trim(msg:match("^%S+%s*(.*)$")))
    elseif cmd == "search" then
        if not bags.frame:IsShown() then
            if inventory.companion then inventory.ToggleCompact() else OpenAllBags() end
        end
        bags.search:SetText(inventory.Trim(msg:match("^%S+%s*(.*)$")))
    elseif cmd == "bank" then
        inventory.ToggleBank()
    elseif cmd == "config" or cmd == "settings" or cmd == "options" then
        OpenSettings()
    else
        Say("/bagkeeper (or /bk) - open or close the bags")
        Say("/bagkeeper bank - open or close the bank (saved copy away from a banker)")
        Say("/bk tools - inventory tools, /bk find [text] - account inventory, /bk search <text> - search bags")
        Say("/bagkeeper config - settings")
    end
end
