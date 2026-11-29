local _, inventory = ...

local function Visible(frame)
    return frame and frame:IsVisible()
end

local function CanAct()
    return not InCombatLockdown() and not GetCursorInfo()
end

-- Revalidate the precise stack when a menu has been sitting open. A different item may
-- already occupy its slot, or one of two copies with different enchantments may have moved.
local function Current(e)
    local info = C_Container.GetContainerItemInfo(e.bag, e.slot)
    return info and not info.isLocked and info.itemID == e.info.itemID
        and info.hyperlink == e.info.hyperlink and info.stackCount == e.info.stackCount and info
end

local function AvailableSlot(limit, lookup, reserved)
    for i = 1, limit do
        if not reserved[i] and not select(2, lookup(i)) then
            reserved[i] = true
            return i
        end
    end
end

local function Deliver(e, mode, reserved)
    if mode == "mail" and Visible(SendMailFrame) then
        if e.info.isBound then return end
        local target = AvailableSlot(ATTACHMENTS_MAX_SEND, GetSendMailItem, reserved)
        if not target then return end
        C_Container.PickupContainerItem(e.bag, e.slot)
        if CursorHasItem() then ClickSendMailItemButton(target) end
    elseif mode == "trade" and Visible(TradeFrame) then
        if e.info.isBound then return end
        local target = AvailableSlot((MAX_TRADE_ITEMS or 7) - 1, GetTradePlayerItemInfo, reserved)
        if not target then return end
        C_Container.PickupContainerItem(e.bag, e.slot)
        if CursorHasItem() then ClickTradeButton(target) end
    elseif mode == "vendor" and Visible(MerchantFrame) and not e.info.hasNoValue then
        C_Container.PickupContainerItem(e.bag, e.slot)
        if CursorHasItem() then SellCursorItem() end
    end
    if CursorHasItem() then ClearCursor() end
end

local function BankTargets(view)
    local data = view:Collect()
    if not data.live or not data.ready then return {} end
    local targets = {}
    for _, list in pairs(data.groups) do
        for _, e in ipairs(list) do
            if not e.info.isLocked then targets[#targets + 1] = e end
        end
    end
    for _, e in ipairs(data.emptyList) do targets[#targets + 1] = e end
    return targets
end

local function BankMove(e, targets)
    local getFamily = C_Item.GetItemFamily or GetItemFamily
    local family = getFamily and getFamily(e.info.hyperlink) or 0
    local limit = C_Item.GetItemMaxStackSizeByID(e.info.itemID) or 1
    for i, target in ipairs(targets) do
        local other = C_Container.GetContainerItemInfo(target.bag, target.slot)
        local fits = other and not other.isLocked and other.hyperlink == e.info.hyperlink
            and (other.stackCount or 1) + (e.info.stackCount or 1) <= limit
        if not other then
            local _, mask = C_Container.GetContainerNumFreeSlots(target.bag)
            fits = (mask or 0) == 0 or bit.band(mask, family or 0) ~= 0
            if target.bag == Enum.BagIndex.ReagentBag and (mask or 0) == 0 then
                local _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, reagent = C_Item.GetItemInfo(e.info.hyperlink)
                fits = reagent == true
            end
        end
        if fits then
            table.remove(targets, i)
            C_Container.PickupContainerItem(e.bag, e.slot)
            if CursorHasItem() then C_Container.PickupContainerItem(target.bag, target.slot) end
            if CursorHasItem() then ClearCursor() end
            return
        end
    end
end

local function Execute(items, mode, other, atBank)
    if not CanAct() then return end
    local targets, reserved = nil, {}
    if mode == "bank" then
        if not atBank() then return end
        targets = BankTargets(other)
    end
    for _, e in ipairs(items) do
        if not CanAct() then break end
        if Current(e) then
            if targets then BankMove(e, targets) else Deliver(e, mode, reserved) end
        end
    end
end

function inventory.Actions(root, view, query, atBank)
    if not CanAct() or not view.laidOutLive or not view.frame:IsShown() then return end
    local bags, bank = inventory.bags, inventory.bank
    local mode, label
    if atBank() then
        mode, label = "bank", view == bags and "Deposit" or "Withdraw"
    elseif view == bags then
        if Visible(SendMailFrame) then mode, label = "mail", "Attach to mail"
        elseif Visible(TradeFrame) then mode, label = "trade", "Offer in trade"
        elseif Visible(MerchantFrame) then mode, label = "vendor", "Sell" end
    end
    if not mode then return end
    local byCategory, matches = {}, {}
    local test = query ~= "" and inventory.Compile(query)
    for _, e in pairs(view.shown) do
        if e.live and e.info and e.info.hyperlink and not (mode == "vendor" and e.info.hasNoValue) then
            local group = byCategory[e.label] or {}
            byCategory[e.label] = group
            group[#group + 1] = e
            if test and test(e) then matches[#matches + 1] = e end
        end
    end
    local menu = root:CreateButton(label .. " items")
    local function Add(text, items)
        if #items == 0 then return end
        if mode == "vendor" then
            -- Keep one operation within the merchant's buyback capacity.
            local limit = BUYBACK_ITEMS_PER_PAGE or 12
            while #items > limit do items[#items] = nil end
        end
        menu:CreateButton(("%s · %d stacks"):format(text, #items), function()
            Execute(items, mode, view == bags and bank or bags, atBank)
        end)
    end
    Add("Search matches", matches)
    local names = {}
    for name in pairs(byCategory) do names[#names + 1] = name end
    table.sort(names)
    for _, name in ipairs(names) do Add(name, byCategory[name]) end
end
