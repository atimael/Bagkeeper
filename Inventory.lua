local _, inventory = ...
local lower = strlower or string.lower

function inventory.Trim(value)
    return (value or ""):match("^%s*(.-)%s*$")
end

local qualities = { [0] = "poor", "common", "uncommon", "rare", "epic", "legendary", "artifact", "heirloom" }

function inventory.InSet(entry)
    if entry.inSet == nil and entry.live and C_Container.GetContainerItemEquipmentSetInfo then
        local ok, member = pcall(C_Container.GetContainerItemEquipmentSetInfo, entry.bag, entry.slot)
        entry.inSet = ok and not (issecretvalue and issecretvalue(member)) and member == true
    end
    return entry.inSet == true or inventory.SetName(entry) ~= nil
end

function inventory.Upgrade(entry)
    if entry.upgrade == nil and entry.info and entry.info.hyperlink and (entry.classID == 2 or entry.classID == 4) then
        entry.upgrade = inventory.ProviderUpgrade(entry)
    end
    return entry.upgrade == true
end

local function Test(entry, term)
    local info = entry.info or {}
    local literal = term:sub(1,1) == "#" and term:sub(2) or term
    if literal == "junk" then return inventory.IsJunk(entry) end
    if literal == "hearthstone" then return info.itemID == 6948 end
    if literal == "reagent" and (entry.classID == 5 or (C_Item.GetItemInfo and info.hyperlink and select(17,C_Item.GetItemInfo(info.hyperlink)))) then return true end
    if literal == "weapon" then return entry.classID == 2 end
    if literal == "armor" then return entry.classID == 4 end
    if literal == "keyring" then return entry.bag ~= nil and entry.bag == Enum.BagIndex.Keyring end
    local key, value = term:match("^(%a+):(.+)$")
    if key == "id" then return info.itemID == tonumber(value) end
    if key == "bag" then return entry.bag == tonumber(value) end
    if key == "quality" then return info.quality == tonumber(value) or qualities[info.quality] == value end
    if key == "type" then return entry.itemType == value or entry.subType == value end
    if term == "set" then return inventory.InSet(entry) end
    if term == "upgrade" then return inventory.Upgrade(entry) end
    if term == "new" then return entry.isNew == true end
    if term == "bound" then return info.isBound == true end
    if term == "empty" then return entry.empty == true end
    local field, op, number = term:match("^(%a+)%s*([<>=]+)%s*(%d+)$")
    if field == "count" or field == "ilvl" then
        local actual = info.stackCount or 0
        if field == "ilvl" then
            if not info.hyperlink then return false end
            if not C_Item.GetDetailedItemLevelInfo then return false end
            actual = C_Item.GetDetailedItemLevelInfo(info.hyperlink)
            if not actual then return false end
        end
        number = tonumber(number)
        if op == ">" then return actual > number end
        if op == "<" then return actual < number end
        if op == ">=" then return actual >= number end
        if op == "<=" then return actual <= number end
        return op == "=" and actual == number
    end
    if entry.lname:find(term, 1, true) or lower(entry.label or ""):find(term, 1, true) then return true end
    if entry.empty or not info.itemID then return false end
    if qualities[info.quality] == literal or entry.itemType == literal or entry.subType == literal then return true end
    local search = Syndicator and Syndicator.Search
    if search and search.CheckItem and search.GetBaseInfo and info.hyperlink then
        if not entry.searchInfo then
            entry.searchInfo = search.GetBaseInfo({ itemID = info.itemID, itemLink = info.hyperlink,
                itemCount = info.stackCount, isBound = info.isBound, quality = info.quality, hasLoot = info.hasLoot })
            if entry.live then entry.searchInfo.itemLocation = ItemLocation:CreateFromBagAndSlot(entry.bag, entry.slot) end
        end
        return search.CheckItem(entry.searchInfo, term)
    end
    return false
end

-- Parse once per query. Unknown item data remains pending through boolean operators.
function inventory.Compile(query)
    local text = lower(query or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|hitem:(%d+)[^|]*|h%b[]|h", "id:%1"):gsub("|r", "")
    local tokens = {}
    local offset = 1
    while offset <= #text do
        local a = text:find("[!&|()]", offset)
        local word = inventory.Trim(text:sub(offset, a and a-1 or #text))
        if word ~= "" then tokens[#tokens+1] = {word} end
        if not a then break end
        tokens[#tokens+1] = text:sub(a,a)
        offset = a+1
    end
    local index, invalid = 1, false
    local expression
    local function Unary(depth)
        local token = tokens[index]
        index = index+1
        if depth > 64 then invalid = true; return end
        if token == "!" then return {"!",Unary(depth+1)} end
        if token == "(" then
            local group = expression(1,depth+1)
            if tokens[index] ~= ")" then invalid = true else index=index+1 end
            return group
        end
        if type(token) == "table" then return {"term",token[1]} end
        invalid = true
    end
    local precedence = {["|"]=1, ["&"]=2}
    expression = function(minimum,depth)
        local node = Unary(depth)
        while (precedence[tokens[index]] or 0) >= minimum do
            local op = tokens[index]
            index = index+1
            node = {op,node,expression(precedence[op]+1,depth)}
        end
        return node
    end
    if #tokens > 512 then return function() return false end end
    local tree = expression(1,0)
    if invalid or tokens[index] then return function() return false end end
    local function Matches(node,entry)
        local op = node[1]
        if op == "term" then return Test(entry,node[2]) end
        local left = Matches(node[2],entry)
        if op == "!" then if left ~= nil then return not left end; return end
        if op == "&" and left == false then return false end
        if op == "|" and left then return true end
        local right = Matches(node[3],entry)
        if op == "&" then
            if right == false then return false end
            if left and right then return true end
        else
            if right then return true end
            if left == false and right == false then return false end
        end
    end
    return function(entry) return Matches(tree,entry) end
end

function inventory.Classify(entry, rules)
    for _, rule in ipairs(rules) do
        if rule.test(entry) then return rule.key end
    end
    return entry.cat
end

function inventory.MakeRules(records)
    local rules = {}
    for _, r in ipairs(records) do
        if type(r) == "table" and type(r.name) == "string" and type(r.query) == "string" then
            rules[#rules + 1] = { key = "custom:" .. r.name, label = r.name, test = inventory.Compile(r.query) }
        end
    end
    return rules
end

-- Account records use exactly the same snapshot format as the original saved banks.
function inventory.Snapshot(data)
    local items = {}
    for _, list in pairs(data.groups) do
        for _, e in ipairs(list) do
            local info = e.info
            items[#items + 1] = { bag = e.bag, slot = e.slot, cat = e.category, itemID = info.itemID,
                link = info.hyperlink, icon = info.iconFileID, quality = info.quality, count = info.stackCount,
                bound = info.isBound, hasNoValue = info.hasNoValue,
                inSet = (e.classID == 2 or e.classID == 4) and inventory.InSet(e) or nil }
        end
    end
    -- Place snapshots in physical slot order once for subsequent offline browsing.
    table.sort(items, function(a, b) return a.bag < b.bag or (a.bag == b.bag and a.slot < b.slot) end)
    return { time = time(), free = data.free, total = data.total, items = items, tiles = data.tiles,
        mainFree = data.mainFree, mainTotal = data.mainTotal }
end

local counts = setmetatable({}, { __mode = "k" })
local function Count(snapshot, id)
    if not snapshot or not snapshot.items then return 0 end
    local byID = counts[snapshot]
    if not byID then
        byID = {}
        for _, item in ipairs(snapshot.items) do
            byID[item.itemID] = (byID[item.itemID] or 0) + (item.count or 1)
        end
        counts[snapshot] = byID
    end
    return byID[id] or 0
end

function inventory.InstallTooltips(db, characterKey, bagList)
    -- Syndicator already handles all item tooltips when present.
    if Syndicator or not (TooltipDataProcessor and Enum.TooltipDataType) then return end
    local liveCounts
    local changes = CreateFrame("Frame")
    changes:RegisterEvent("BAG_UPDATE")
    changes:SetScript("OnEvent", function() liveCounts = nil end)
    local function LiveCount(id)
        if not liveCounts then
            liveCounts = {}
            for _, bag in ipairs(bagList()) do
                local n
                if bag == Enum.BagIndex.Keyring and GetKeyRingSize then n = GetKeyRingSize()
                else n = C_Container.GetContainerNumSlots(bag) end
                for slot = 1, n or 0 do
                    local item = C_Container.GetContainerItemInfo(bag, slot)
                    if item and item.itemID then liveCounts[item.itemID] = (liveCounts[item.itemID] or 0) + (item.stackCount or 1) end
                end
            end
        end
        return liveCounts[id] or 0
    end
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tip, data)
        if tip ~= GameTooltip or not data or not data.id then return end
        local current = characterKey()
        local owners = {}
        for name in pairs(db.characters) do owners[name] = true end
        for name in pairs(db.banks) do owners[name] = true end
        if current then owners[current] = true end
        local names = {}
        for name in pairs(owners) do names[#names + 1] = name end
        table.sort(names)
        for _, name in ipairs(names) do
            local record = db.characters[name]
            local held = Count(record and record.bags, data.id)
            if name == current then held = LiveCount(data.id) end
            local stored = Count(db.banks[name], data.id)
            if held + stored > 0 then
                tip:AddDoubleLine(name, ("Bags %d   Bank %d"):format(held, stored), 0.8, 0.65, 0.4, 1, 1, 1)
            end
        end
    end)
end

local function Shown(record, field)
    local details = record and record.details
    return record and (not details or not details.show or details.show[field] ~= false)
end

-- Keep a source for each location. The provider's bag/tab order is retained when browsing.
function inventory.Sources(db)
    local sources = {}
    local function Add(owner, location, lists)
        if not lists or not next(lists) then return end
        sources[#sources + 1] = { owner = owner, location = location, lists = lists }
    end
    local function Tabs(owner, prefix, tabs)
        for i, tab in ipairs(tabs or {}) do
            local name = tab.name and tab.name ~= "" and tab.name or tostring(i)
            Add(owner, prefix .. " " .. i .. " · " .. name, { tab.slots })
        end
    end
    local api = Syndicator and Syndicator.API
    local recorded, providerGuilds = {}, {}
    if api and api.IsReady() then
        for _, owner in ipairs(api.GetAllCharacters()) do
            local record = api.GetCharacter(owner)
            local visible = Shown(record, "inventory")
            recorded[owner] = {
                hidden = not visible,
                equipped=record and record.equipped, mail=record and record.mail, auctions=record and record.auctions,
                bags = visible and record.bags and next(record.bags) ~= nil,
                bank = visible and ((record.bankTabs and next(record.bankTabs)) or (record.bank and next(record.bank))) ~= nil,
            }
            if visible then
                Add(owner, "Bags", record.bags)
                Add(owner, "Bank", record.bank)
                Tabs(owner, "Bank tab", record.bankTabs)
                Add(owner, "Equipment", { record.equipped })
                Add(owner, "Mailbox", { record.mail })
                Add(owner, "Auctions", { record.auctions })
                Add(owner, "Void storage", record.void)
            end
        end
        for _, guild in ipairs(api.GetAllGuilds()) do
            providerGuilds[guild] = true
            local record = api.GetGuild(guild)
            if Shown(record, "inventory") then Tabs(guild, "Guild bank", record.bank) end
        end
        local warband = api.GetWarband and api.GetWarband()
        if warband and (not warband.details or warband.details.inventory ~= false) then Tabs("Warband", "Bank tab", warband.bank) end
    end
    for owner, guild in pairs(db.guilds or {}) do
        if not providerGuilds[owner] then
            for i, tab in pairs(guild.tabs) do Add(owner, "Guild bank " .. i .. " · " .. tab.name, {tab.slots}) end
        end
    end
    for owner, record in pairs(db.characters) do
        local name = record.providerName or owner
        local provider = recorded[name]
        for key,label in pairs({equipped="Equipment", mail="Mailbox", auctions="Auctions"}) do
            if record[key] and not (provider and (provider.hidden or provider[key])) then Add(name,label,{record[key]}) end
        end
        if record.bags and not (provider and (provider.hidden or provider.bags)) then
            Add(name, "Bags", { record.bags.items })
        end
    end
    for owner, record in pairs(db.banks) do
        local character = db.characters[owner]
        local name = character and character.providerName or owner
        local provider = recorded[name]
        if not (provider and (provider.hidden or provider.bank)) then Add(name, "Bank", { record.items }) end
    end
    table.sort(sources, function(a, b)
        return a.owner < b.owner or (a.owner == b.owner and a.location < b.location)
    end)
    return sources
end

function inventory.ArchiveEntries(sources, selected)
    local out = {}
    for _, source in ipairs(sources) do
        if not selected or (source.owner == selected.owner and (not selected.location or source.location == selected.location)) then
            for _, list in ipairs(source.lists) do
                local slots = {}
                for slot, item in pairs(list) do
                    if type(item) == "table" and item.itemID then slots[#slots + 1] = slot end
                end
                table.sort(slots)
                for _, slot in ipairs(slots) do
                    local item = list[slot]
                    local link = item.link or item.itemLink or ("item:" .. item.itemID)
                    local _, itemType, subType, _, icon, classID = C_Item.GetItemInfoInstant(item.itemID)
                    local info = { itemID = item.itemID, hyperlink = link, quality = item.quality,
                        iconFileID = item.icon or item.iconTexture or icon, stackCount = item.count or item.itemCount or 1,
                        isBound = item.bound or item.isBound }
                    local name = link:match("%[(.-)%]") or C_Item.GetItemNameByID(item.itemID) or link
                    local e = { info = info, name = name, lname = lower(name), label = source.location,
                        itemType = lower(itemType or ""), subType = lower(subType or ""), bag = item.bag,
                        owner = source.owner, location = source.location, classID = classID, inSet = item.inSet }
                    out[#out + 1] = e
                end
            end
        end
    end
    return out
end
