local _, inv = ...

-- Several ranks of food and drink share the same localized use spell. Classic
-- items can have the generic Consumable subclass, including food and potions.
local FOOD, DRINK, HEAL, MANA, POTION, OTHER = 1, 2, 3, 4, 5, 6
local known = {}
local function Remember(kind, ids)
    for _, id in ipairs(ids) do known[id] = kind end
end
Remember(FOOD, {117, 414, 724, 1113, 1114, 2888, 4540, 4541, 4599, 4601, 8075, 8076, 8948, 8952, 13930, 16971})
Remember(DRINK, {159, 1179, 1205, 1645, 1708, 2136, 2288, 3772, 5350, 8077, 8078, 8079, 8766, 17404})
Remember(HEAL, {118, 858, 929, 1710, 3928, 13446})
Remember(MANA, {2455, 3385, 3827, 6149, 13443, 13444})

local effects = {food = FOOD, drink = DRINK, ["healing potion"] = HEAL, ["restore mana"] = MANA}
local referenceSpells = {433, 430, 439, 438}
local lower = strlower or string.lower
local function FoodEffect(e)
    -- Some cooked foods use a unique buff spell and the generic subclass.
    if not (C_TooltipInfo and C_TooltipInfo.GetHyperlink and e.info.hyperlink) then return end
    local tip = C_TooltipInfo.GetHyperlink(e.info.hyperlink)
    for _, line in ipairs(tip and tip.lines or {}) do
        local text = type(line.leftText) == "string" and lower(line.leftText) or ""
        if text:find("while eating", 1, true) or text:find("во время еды", 1, true) then return FOOD end
        if text:find("while drinking", 1, true) or text:find("во время питья", 1, true) then return DRINK end
    end
end

local function ConsumableKind(e)
    local id = e.info.itemID
    if known[id] then return known[id] end
    local use = C_Item.GetItemSpell and C_Item.GetItemSpell(id)
    if use and referenceSpells and C_Spell and C_Spell.GetSpellName then
        local loaded = true
        for kind, spellID in ipairs(referenceSpells) do
            local name = C_Spell.GetSpellName(spellID)
            if name then effects[lower(name)] = kind else loaded = false end
        end
        if loaded then referenceSpells = nil end
    end
    local kind = use and effects[lower(use)]
    local name = e.lname
    if not kind then
        if name:find("potion", 1, true) or name:find("зелье", 1, true) or e.subclassID == 1 then
            if name:find("healing", 1, true) or name:find("health", 1, true) or name:find("лечебн", 1, true) then kind = HEAL
            elseif name:find("mana", 1, true) or name:find("маны", 1, true) then kind = MANA
            else kind = POTION end
        elseif e.subclassID == 0 or e.subclassID == 5 then
            if use then kind = FoodEffect(e) end
            if not kind and e.subclassID == 5 then
                local drink = name:find("water", 1, true) or name:find("juice", 1, true) or name:find("milk", 1, true)
                kind = drink and DRINK or FOOD
            end
        end
    end
    if use then known[id] = kind or OTHER end
    return kind or OTHER
end

local function SlotOrder(a, b)
    if a.bag ~= b.bag then return a.bag < b.bag end
    return a.slot < b.slot
end

local function ItemOrder(a, b)
    if a.kind ~= b.kind then return a.kind < b.kind end
    if a.tier ~= b.tier then return a.tier < b.tier end
    if a.tier and a.ilvl ~= b.ilvl then return a.ilvl < b.ilvl end
    local qa, qb = a.info.quality or 1, b.info.quality or 1
    if qa ~= qb then return qa > qb end
    if a.ilvl ~= b.ilvl then return a.ilvl > b.ilvl end
    if a.classID ~= b.classID then return a.classID < b.classID end
    if a.subclassID ~= b.subclassID then return a.subclassID < b.subclassID end
    if a.equipLoc ~= b.equipLoc then return a.equipLoc < b.equipLoc end
    if a.lname ~= b.lname then return a.lname < b.lname end
    if a.info.itemID ~= b.info.itemID then return a.info.itemID < b.info.itemID end
    local ca, cb = a.info.stackCount or 1, b.info.stackCount or 1
    if ca ~= cb then return ca > cb end
    return SlotOrder(a, b)
end

function inv.SortCategory(list, key)
    -- Calculate the keys once. A comparison must never trigger item loading.
    for _, e in ipairs(list) do
        e.tier = nil
        if key == "trade" then
            e.kind, e.tier = inv.TradeOrder(e)
        elseif key == "consumable" then
            e.kind = e.classID == 0 and ConsumableKind(e) or OTHER
        elseif key == "recipe" or key == "container" or key == "misc" then
            e.kind = e.classID * 256 + e.subclassID
            e.tier = e.ilvl
        else
            -- In particular, keep the best gear and ammunition first.
            e.kind = 0
        end
    end
    table.sort(list, ItemOrder)
end

-- A pass uses a fresh, complete inventory. Each physical slot may participate
-- in only one move until the client has confirmed both ends of that move.
local BATCH = 8
local function StackLimit(info)
    if info.hasLoot or info.isReadable then return 1 end
    local limit = C_Item.GetItemMaxStackSizeByID and C_Item.GetItemMaxStackSizeByID(info.itemID)
    if not limit and C_Item.GetItemInfo then limit = select(8, C_Item.GetItemInfo(info.itemID)) end
    return limit
end

local function Fits(e, family)
    if e.classID == 1 or e.classID == 11 then return false end -- a bag can itself have a family
    if family == "reagent" then
        return C_Item.GetItemInfo and select(17, C_Item.GetItemInfo(e.info.itemID)) == true
    end
    local familyOf = C_Item.GetItemFamily or GetItemFamily
    local mask = familyOf and familyOf(e.info.itemID)
    return mask and bit.band(mask, family) ~= 0
end

local function SameStack(info, expected, count)
    return info and info.itemID == expected.itemID and info.hyperlink == expected.hyperlink
        and info.isBound == expected.isBound and info.stackCount == (count or expected.stackCount)
end

local function PreferTarget(a, b)
    if (a.family == 0) ~= (b.family == 0) then return a.family ~= 0 end
    if a.info.stackCount ~= b.info.stackCount then return a.info.stackCount > b.info.stackCount end
    return SlotOrder(a, b)
end

local function Plan(view, data)
    local items, slots, partials, empty = {}, {}, {}, {}
    local moves, used = {}, {}
    local function Add(a, b, limit)
        if a == b or used[a] or used[b] or #moves >= BATCH then return end
        moves[#moves+1] = {from = a, to = b, limit = limit}
        used[a], used[b] = true, true
    end
    local function Include(e)
        if e.bag == Enum.BagIndex.Keyring then return true end
        if e.inPlan then return false end -- duplicate category in an imported layout
        e.inPlan = true
        local family = e.family
        slots[family] = slots[family] or {}
        table.insert(slots[family], e)
        local info = e.info
        if not info then
            if family ~= 0 then empty[#empty+1] = e end
            return true
        end
        if info.isLocked or not info.hyperlink or not info.stackCount or e.classID == 99 then return false end
        local limit = StackLimit(info)
        if not limit then return false end
        if limit > 1 and info.stackCount < limit then
            local key = info.itemID .. "/" .. info.hyperlink .. (info.isBound and "/bound" or "/free")
            local group = partials[key] or {limit = limit}
            partials[key] = group
            group[#group+1] = e
        end
        items[#items+1] = e
        return true
    end
    for _, run in ipairs(view:ItemRuns(data, true)) do
        if not run.heading then
            for _, e in ipairs(run.list) do if not Include(e) then return end end
        end
    end
    for _, e in ipairs(data.emptyList) do Include(e) end
    if #items + #data.emptyList ~= data.total then return end

    -- Consolidate before assigning positions. Dropping on a partial stack fills
    -- it to the real item limit and leaves any excess at the source.
    for _, group in pairs(partials) do
        if #group > 1 then
            table.sort(group, PreferTarget)
            for i = 1, math.floor(#group/2) do Add(group[#group+1-i], group[i], group.limit) end
        end
    end
    if #moves > 0 then return moves end

    -- Only move into a special bag when the game says the item fits. Never
    -- infer that an item fits a reagent bag from its display category.
    local nextItem = {}
    for _, target in ipairs(empty) do
        local family = target.family
        for i = nextItem[family] or 1, #items do
            local e = items[i]
            nextItem[family] = i + 1
            if e.family == 0 and not used[e] and Fits(e, target.family) then
                Add(e, target)
                break
            end
        end
        if #moves == BATCH then break end
    end
    if #moves > 0 then return moves end

    -- The category order already includes sections, splits and manual assignments.
    -- Compact each compatible set of slots in that order, including full bags.
    local index, targets = {}, {}
    for _, list in pairs(slots) do table.sort(list, SlotOrder) end
    for _, e in ipairs(items) do
        local family = e.family
        index[family] = (index[family] or 0) + 1
        local target = slots[family][index[family]]
        target.want = e
        target.correct = SameStack(target.info, e.info)
        if not target.correct then targets[#targets+1] = target end
    end
    -- If a full stack is already in place, take the identical copy that the
    -- ordering assigned to its slot instead. Every source has just one target.
    for _, target in ipairs(targets) do
        local source = target.want
        while source.correct do source = source.want end
        Add(source, target)
        if #moves == BATCH then break end
    end
    return moves
end

local active
local function Live(view)
    return view.laidOutLive and (not view.ModeChanged or not view:ModeChanged())
end

function inv.UpdateSortButton(view)
    local b = view.sortButton
    local running = active and active.view == view
    b.text:SetText(running and "Stop" or "Sort")
    b:SetEnabled(Live(view) and (not active or running) or false)
    if running then
        b.tip = "Stop sorting after the current moves."
    elseif not Live(view) then
        b.tip = "Visit a banker to sort your bank."
    else
        b.tip = view == inv.bank and "Sort the entire character bank." or "Sort all carried bags."
        b.tip = b.tip .. "\nCombine partial stacks, fill specialty bags and arrange items by category. Includes hidden items."
    end
end

local function UpdateButtons()
    inv.UpdateSortButton(inv.bags)
    inv.UpdateSortButton(inv.bank)
end

function inv.CancelSort(view, reason)
    if not active or active.view ~= view then return end
    active = nil
    UpdateButtons()
    view:RequestLayout()
    if reason then print("|cffcc9957Bagkeeper:|r " .. reason) end
end

local function CanMove(view)
    return Live(view) and view.frame:IsVisible() and not InCombatLockdown()
        and not GetCursorInfo() and not CursorHasItem() and not (SpellIsTargeting and SpellIsTargeting())
        and not (UnitIsDeadOrGhost and UnitIsDeadOrGhost("player"))
end

local function Matches(slot, expected, count)
    local info = C_Container.GetContainerItemInfo(slot.bag, slot.slot)
    if not expected or count == 0 then
        return not info and not C_Container.GetContainerItemID(slot.bag, slot.slot)
    end
    return info and not info.isLocked and SameStack(info, expected, count)
end

local function Confirmed(moves)
    for _, move in ipairs(moves) do
        local a, b = move.from, move.to
        if move.limit then
            local total = a.info.stackCount + b.info.stackCount
            if not Matches(a, a.info, math.max(0, total - move.limit))
                or not Matches(b, b.info, math.min(total, move.limit)) then return false end
        elseif not Matches(a, b.info) or not Matches(b, a.info) then
            return false
        end
    end
    return true
end

local function Move(move)
    local a, b = move.from, move.to
    if not Matches(a, a.info) or not Matches(b, b.info) then return false end
    C_Container.PickupContainerItem(a.bag, a.slot)
    if not CursorHasItem() then return false end
    C_Container.PickupContainerItem(b.bag, b.slot)
    if CursorHasItem() then ClearCursor() end
    return true
end

local function Step(job)
    if active ~= job then return end
    local view = job.view
    if not CanMove(view) then return inv.CancelSort(view) end
    if GetTime() > job.deadline then
        return inv.CancelSort(view, "Sort stopped while waiting for item updates. Try again when the bags are ready.")
    end
    if not job.pending or Confirmed(job.pending) then
        job.pending = nil
        local data = view:Collect()
        local moves = data.live and data.ready and Plan(view, data)
        if moves then
            if #moves == 0 then return inv.CancelSort(view) end
            -- Bound retries even for custom categories whose rules depend on bag position.
            job.remaining = (job.remaining or data.total * 4) - #moves
            if job.remaining < 0 then return inv.CancelSort(view, "Sort stopped because the item order kept changing.") end
            job.pending, job.deadline = moves, GetTime() + 3
            for _, move in ipairs(moves) do
                if active ~= job or not CanMove(view) or not Move(move) then
                    return inv.CancelSort(view, "Sort stopped because a slot changed or was busy.")
                end
            end
        end
    end
    if active == job then C_Timer.After(0.06, function() Step(job) end) end
end

function inv.Sort(view)
    if active then return inv.CancelSort(view) end
    if not CanMove(view) then
        if Live(view) then print("|cffcc9957Bagkeeper:|r Sort requires an empty cursor and a living character out of combat.") end
        return
    end
    active = {view = view, deadline = GetTime() + 3}
    UpdateButtons()
    Step(active)
end
