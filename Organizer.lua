local _, inv = ...
-- Each category has independent presentation settings. The base item category is
-- retained on the entry so temporary views never change saved bank snapshots.
local options = {
    categoryOrder = {}, sections = {}, membership = {}, hiddenBags = {}, hiddenBank = {},
    breaks = {}, colors = {}, splits = {}, stackOverrides = {}, corners = {}, interaction = {},
    grouped = false, recent = false, recentMinutes = 15, includeOwned = true,
    bankMode = "inherit", recentSeen = false, showSearch = true, showBankButton = true,
    hideKeyring = false, hideReagent = false, emptyFirst = false, gearBorder = false,
    contextFade = false, unusable = false, fontSize = 12, qualityText = true,
    junkProvider = "quality", upgradeProvider = "auto", masque = false, hideCommonBoE = false,
    toolbarAlt = false, bankSlots = true, guildColumns=14, toolbar={},
}
inv.featureDefaults = options

function inv.FeatureSettings(input)
    if type(input) ~= "table" then input = {} end
    local flags = {hiddenBags=true,hiddenBank=true,breaks=true,stackOverrides=true,interaction=true,toolbar=true}
    local positions = {TOPLEFT=true,TOPRIGHT=true,BOTTOMLEFT=true,BOTTOMRIGHT=true,hidden=true}
    local out = CopyTable(options)
    for key, default in pairs(options) do
        local value = input and input[key]
        if type(value) == type(default) then
            if type(value) == "table" then
                for k, v in pairs(value) do
                    if key == "categoryOrder" or key == "sections" then
                        if type(k) == "number" and k >= 1 and k <= 2000 and k == math.floor(k)
                            and type(v) == "string" then out[key][k] = v end
                    elseif type(k) == "string" then
                        if flags[key] and type(v)=="boolean" then out[key][k]=v
                        elseif not flags[key] and type(v)=="string" and #v<=128 then
                            if key=="colors" and v:match("^%x%x%x%x%x%x$") then out[key][k]=v
                            elseif key=="corners" and positions[v] then out[key][k]=v
                            elseif key=="membership" or key=="splits" then out[key][k]=v end
                        end
                    end
                end
            elseif type(value) ~= "number" or (value >= 0 and value <= 1440) then out[key] = value end
        end
    end
    out.fontSize = math.max(8, math.min(24, out.fontSize))
    out.guildColumns=math.max(8,math.min(20,math.floor(out.guildColumns)))
    return out
end

-- The hearthstone and keys always come first, ahead of recent items, custom categories and
-- sections, so they keep their place at the top left of the window. Ammo always comes last,
-- just above the empty slots.
local FIRST, LAST = { "hearthstone", "key" }, { "ammo" }
local place = {}
for _, key in ipairs(FIRST) do place[key] = "first" end
for _, key in ipairs(LAST) do place[key] = "last" end
-- "first", "last", or nil for a category the player can move
function inv.FixedPlace(key) return place[key] end

function inv.OrderCategories(display, order)
    local byKey, result, used = {}, {}, {}
    for _, c in ipairs(display) do byKey[c.key] = c end
    local function Add(key)
        if not used[key] and byKey[key] then result[#result+1] = byKey[key]; used[key] = true end
    end
    for _, key in ipairs(FIRST) do Add(key) end
    for _, key in ipairs(order) do if place[key] ~= "last" then Add(key) end end
    for _, c in ipairs(display) do if place[c.key] ~= "last" then Add(c.key) end end
    for _, key in ipairs(LAST) do Add(key) end
    return result
end

local function GroupStacks(list)
    local seen, result = {}, {}
    for _, entry in ipairs(list) do
        local info = entry.info
        local link = info.hyperlink
        -- Binding, variants, charges and timers can change what a click does.
        local key = link and not info.isLocked and not info.isReadable and not info.hasLoot
            and (C_Item.GetItemMaxStackSizeByID and (C_Item.GetItemMaxStackSizeByID(info.itemID) or 1) > 1)
            and link .. (info.isBound and "/bound" or "/free") .. (entry.isNew and "/new" or "")
        local first = key and seen[key]
        if first then
            first.members = first.members or {first}
            first.members[#first.members+1] = entry
            first.displayCount = (first.displayCount or first.info.stackCount or 1) + (info.stackCount or 1)
        else
            result[#result+1] = entry
            if key then seen[key] = entry end
        end
    end
    return result
end

inv.GroupStacks = GroupStacks

local function SubLabel(e, kind)
    if kind == "set" then return inv.SetName(e) end
    if kind == "type" then return e.subType ~= "" and e.subType or e.itemType end
    if kind == "slot" then return _G[e.equipLoc or ""] or e.itemType end
    if kind == "quality" then return _G["ITEM_QUALITY" .. (e.info.quality or 1) .. "_DESC"] or tostring(e.info.quality or 1) end
    if kind == "expansion" and C_Item.GetItemInfo and e.info.hyperlink then
        local exp = select(15, C_Item.GetItemInfo(e.info.hyperlink))
        if exp then return _G["EXPANSION_NAME" .. exp] or tostring(exp) end
    end
    return ""
end

function inv.CategoryRuns(view, display, groups, physical)
    local f = inv.features
    local hidden = view == inv.bank and f.hiddenBank or f.hiddenBags
    local head, sections, loose, tail = {}, {}, {}, {}
    for _, cat in ipairs(inv.OrderCategories(display, f.categoryOrder)) do
        local list = groups[cat.key]
        if list and #list > 0 and (physical or not hidden[cat.key]) then
            local section = f.membership[cat.key]
            local runs = place[cat.key] == "first" and head or place[cat.key] == "last" and tail or loose
            if section and tContains(f.sections, section) then
                sections[section] = sections[section] or {}
                runs = sections[section]
            end
            inv.SortCategory(list, cat.key)
            local subsets, labels = {}, {}
            for _, e in ipairs(list) do
                local label = SubLabel(e, f.splits[cat.key]) or ""
                if not subsets[label] then subsets[label] = {}; labels[#labels+1] = label end
                table.insert(subsets[label], e)
            end
            table.sort(labels)
            for _, sub in ipairs(labels) do
                local label = sub == "" and cat.label or cat.label .. " · " .. sub
                local items = subsets[sub]
                for _, e in ipairs(items) do e.label = label end
                local group = f.stackOverrides[cat.key]
                if group == nil then group = f.grouped end
                runs[#runs+1] = {key = cat.key, label = label, list = group and not physical and GroupStacks(items) or items,
                    count = #items, color = f.colors[cat.key], newRow = f.breaks[cat.key]}
            end
        end
    end
    local result = head
    for _, section in ipairs(f.sections) do
        local children = sections[section]
        if children then
            local count = 0
            for _, child in ipairs(children) do count = count + child.count end
            local key = "section:" .. section
            result[#result+1] = {key = key, label = section, count = count, list = {{}}, heading = true, newRow = true}
            if physical or not BagkeeperDB.collapsed[view.name .. "/" .. key] then
                for _, child in ipairs(children) do result[#result+1] = child end
            end
        end
    end
    for _, run in ipairs(loose) do result[#result+1] = run end
    for _, run in ipairs(tail) do result[#result+1] = run end
    return result
end

function inv.IsSingle(view, db)
    if view == inv.bank and inv.features.bankMode ~= "inherit" then return inv.features.bankMode == "single" end
    return db.singleView
end

function inv.ArrangeMenu(menu, view, db, catalog, prompt, refresh)
    local f = inv.features
    local categories = {}
    for _, rule in ipairs(inv.rules) do categories[#categories+1] = rule end
    for _, c in ipairs(catalog) do categories[#categories+1] = c end
    categories = inv.OrderCategories(categories, f.categoryOrder)
    local function Move(key, index)
        local order = {}
        for _, c in ipairs(categories) do if c.key ~= key then order[#order+1] = c.key end end
        table.insert(order, index, key)
        f.categoryOrder = order
        refresh()
    end
    local sections = menu:CreateButton("Sections")
    sections:CreateButton("New section…", function()
        prompt("Section name", "", function(name)
            if tContains(f.sections, name) then return false end
            table.insert(f.sections, name)
            refresh()
        end)
    end)
    for i, name in ipairs(f.sections) do
        local item = sections:CreateButton(name)
        if i > 1 then item:CreateButton("Move up", function() f.sections[i], f.sections[i-1] = f.sections[i-1], name; refresh() end) end
        if i < #f.sections then item:CreateButton("Move down", function() f.sections[i], f.sections[i+1] = f.sections[i+1], name; refresh() end) end
        item:CreateButton("Remove section", function()
            table.remove(f.sections,i)
            for key, n in pairs(f.membership) do if n == name then f.membership[key] = nil end end
            refresh()
        end)
    end
    local function Toggle(menu, label, map, key)
        menu:CreateCheckbox(label, function() return map[key] end, function() map[key] = not map[key]; refresh() end)
    end
    -- the fixed categories open and close the list and stay put; the rest move between them
    local first, last = 0, #categories + 1
    while categories[first+1] and place[categories[first+1].key] == "first" do first = first + 1 end
    while categories[last-1] and place[categories[last-1].key] == "last" do last = last - 1 end
    for i, c in ipairs(categories) do
        local sub, key = menu:CreateButton(c.label), c.key
        local movable = i > first and i < last
        if movable and i > first + 1 then sub:CreateButton("Move up", function() Move(key,i-1) end) end
        if movable and i < last - 1 then sub:CreateButton("Move down", function() Move(key,i+1) end) end
        local section = sub:CreateButton("Section")
        section:CreateButton("Outside sections", function() f.membership[key] = nil; refresh() end)
        for _, name in ipairs(f.sections) do
            section:CreateButton(name, function() f.membership[key] = name; refresh() end)
        end
        Toggle(sub,"Hide in backpack",f.hiddenBags,key)
        Toggle(sub,"Hide in bank",f.hiddenBank,key)
        Toggle(sub,"Start on a new row",f.breaks,key)
        local group = sub:CreateButton("Identical stacks")
        for _, mode in ipairs({"Use global setting", "Group", "Separate"}) do
            group:CreateButton(mode, function()
                if mode == "Use global setting" then f.stackOverrides[key] = nil else f.stackOverrides[key] = mode == "Group" end
                refresh()
            end)
        end
        local split = sub:CreateButton("Subcategories")
        for _, kind in ipairs({"none","quality","type","slot","expansion","set"}) do
            split:CreateButton(kind, function() f.splits[key] = kind; refresh() end)
        end
        sub:CreateButton("Label color…", function()
            prompt("Label color (RRGGBB or default)", f.colors[key] or "default", function(value)
                if value == "default" then f.colors[key] = nil
                elseif value:match("^%x%x%x%x%x%x$") then f.colors[key] = value
                else return false end
                refresh()
            end)
        end)
    end
end
