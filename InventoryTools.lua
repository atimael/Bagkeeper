local _, inventory = ...
local db, bags, bank, apply, atBank
local archive, editor
local PAGE_SIZE = 12

local function Message(text)
    print("|cffcc9957Bagkeeper|r  " .. text)
end

local function Window(name, title, width, height)
    local f = CreateFrame("Frame", name, UIParent, "BackdropTemplate")
    f:SetSize(width, height)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:SetBackdrop({bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 14})
    f:SetBackdropColor(0.05, 0.04, 0.03, 0.98)
    f:SetBackdropBorderColor(0.65, 0.49, 0.27, 1)
    f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    f.title:SetPoint("TOPLEFT", 16, -12)
    f.title:SetText(title)
    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -2, -2)
    close:SetScript("OnClick", function() f:Hide() end)
    table.insert(UISpecialFrames, name)
    f:Hide()
    return f
end

local function Button(parent, label, width, callback)
    local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    button:SetSize(width, 23)
    button:SetText(label)
    button:SetScript("OnClick", callback)
    return button
end

local function Input(parent, width)
    local box = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    box:SetSize(width, 22)
    box:SetAutoFocus(false)
    return box
end

local function Prompt(title, initial, callback, limit)
    if not editor then
        editor = Window("BagkeeperInputFrame", "", 370, 115)
        editor.box = Input(editor, 330)
        editor.box:SetPoint("TOPLEFT", 21, -42)
        local function Save()
            local value = inventory.Trim(editor.box:GetText())
            if value == "" then return end
            local action = editor.action
            if action(value) ~= false then editor:Hide() end
        end
        editor.box:SetScript("OnEnterPressed", Save)
        editor.box:SetScript("OnEscapePressed", function() editor:Hide() end)
        Button(editor, "Save", 85, Save):SetPoint("BOTTOMRIGHT", -16, 12)
    end
    editor.action = function(value)
        local result=callback(value)
        if result~=false and inventory.RefreshSettings then inventory.RefreshSettings() end
        return result
    end
    editor.title:SetText(title)
    editor.box:SetMaxLetters(limit or 48)
    editor.box:SetText(initial or "")
    editor:Show()
    editor:Raise()
    editor.box:SetFocus()
    editor.box:HighlightText()
end

inventory.Window, inventory.Button, inventory.Input, inventory.Prompt = Window, Button, Input, Prompt

local function ByName(map)
    local names = {}
    for name in pairs(map) do names[#names + 1] = name end
    table.sort(names)
    return names
end

local function SourceMenu(menu, sources, callback)
    menu:CreateButton("All locations", function() callback(nil) end)
    local owners = {}
    for _, source in ipairs(sources) do
        local owner = owners[source.owner]
        if not owner then
            owner = menu:CreateButton(source.owner)
            owners[source.owner] = owner
            owner:CreateButton("All locations",function() callback({owner=source.owner}) end)
        end
        owner:CreateButton(source.location, function() callback(source) end)
    end
end

local function DrawPage()
    local f = archive
    local pages = math.max(1, math.ceil(#f.results / PAGE_SIZE))
    f.page = math.min(pages, math.max(1, f.page))
    for i, row in ipairs(f.rows) do
        local entry = f.results[(f.page - 1) * PAGE_SIZE + i]
        row.entry = entry
        row:SetShown(entry ~= nil)
        if entry then
            row.icon:SetTexture(entry.info.iconFileID or 134400)
            row.item:SetText(entry.info.hyperlink:find("|H", 1, true) and entry.info.hyperlink or entry.name)
            row.quantity:SetText(entry.info.stackCount)
            row.source:SetText(entry.owner .. " · " .. entry.location)
        end
    end
    f.pageText:SetText(("%d stacks    %d / %d"):format(#f.results, f.page, pages))
    f.prev:SetEnabled(f.page > 1)
    f.next:SetEnabled(f.page < pages)
end

local function RefreshArchive()
    local f = archive
    local query = inventory.Trim(f.search:GetText())
    if not f.entries then f.entries = inventory.ArchiveEntries(f.sources, f.selected) end
    if query == "" then f.results = f.entries
    else
        local test = inventory.Compile(query)
        f.results = {}
        for _, entry in ipairs(f.entries) do
            if test(entry) then f.results[#f.results + 1] = entry end
        end
    end
    f.page = 1
    DrawPage()
end

local function BuildArchive()
    local f = Window("BagkeeperAccountFrame", "Account inventory", 590, 430)
    archive = f
    f.search = Input(f, 260)
    f.search:SetPoint("TOPLEFT", 21, -43)
    f.source = Button(f, "All locations", 273, function(b)
        MenuUtil.CreateContextMenu(b, function(_, root)
            SourceMenu(root, f.sources, function(source)
                f.selected, f.entries = source, nil
                f.source:SetText(source and (source.location and (source.owner .. " · " .. source.location) or source.owner) or "All locations")
                RefreshArchive()
            end)
        end)
    end)
    f.source:SetPoint("TOPRIGHT", -16, -42)
    f.rows = {}
    for i = 1, PAGE_SIZE do
        local row = CreateFrame("Button", nil, f)
        row:SetSize(554, 26)
        row:SetPoint("TOPLEFT", 17, -73 - (i - 1) * 26)
        row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(23, 23)
        row.icon:SetPoint("LEFT")
        row.item = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.item:SetPoint("LEFT", 29, 0)
        row.item:SetWidth(228)
        row.item:SetWordWrap(false)
        row.item:SetJustifyH("LEFT")
        row.quantity = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.quantity:SetPoint("RIGHT", row, "LEFT", 302, 0)
        row.source = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        row.source:SetPoint("LEFT", 314, 0)
        row.source:SetWidth(240)
        row.source:SetWordWrap(false)
        row.source:SetJustifyH("LEFT")
        row:SetScript("OnEnter", function(b)
            GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
            GameTooltip:SetHyperlink(b.entry.info.hyperlink)
            GameTooltip:AddLine(b.entry.owner .. " · " .. b.entry.location)
            GameTooltip:Show()
        end)
        row:SetScript("OnLeave", function() GameTooltip:Hide() end)
        row:SetScript("OnClick", function(b) HandleModifiedItemClick(b.entry.info.hyperlink) end)
        f.rows[i] = row
    end
    f.prev = Button(f, "<", 45, function() f.page = f.page - 1 DrawPage() end)
    f.prev:SetPoint("BOTTOMLEFT", 16, 12)
    f.next = Button(f, ">", 45, function() f.page = f.page + 1 DrawPage() end)
    f.next:SetPoint("BOTTOMRIGHT", -16, 12)
    Button(f, "Refresh", 76, function() inventory.Browse(f.selected, f.search:GetText()) end)
        :SetPoint("LEFT", f.prev, "RIGHT", 8, 0)
    f.pageText = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    f.pageText:SetPoint("BOTTOM", 0, 17)
    f.search:HookScript("OnTextChanged", function()
        if f.timer then f.timer:Cancel() end
        f.timer = C_Timer.NewTimer(0.15, function() if f:IsShown() then RefreshArchive() end end)
    end)
    f.search:SetScript("OnEscapePressed", function(b) b:ClearFocus() end)
    f.search:SetScript("OnEnterPressed", function(b) b:ClearFocus() end)
    f:SetScript("OnHide", function() if f.timer then f.timer:Cancel() end end)
end

function inventory.Browse(source, query)
    inventory.RememberBags()
    if not archive then BuildArchive() end
    archive.sources = inventory.Sources(db)
    archive.selected, archive.entries = source, nil
    archive.source:SetText(source and (source.location and (source.owner .. " · " .. source.location) or source.owner) or "All locations")
    archive.search:SetText(query or "")
    archive:Show()
    archive:Raise()
    RefreshArchive()
end

local profileKeys = { "theme", "columns", "scale", "locked", "itemLevel", "rarity", "emptyEach", "iconSize",
    "spacing", "categoryGap", "labelSize", "newRow", "groupStyle", "catOff", "point", "customCategories",
    "manualCategories", "collapsed", "savedSearches", "bagSlots", "singleView", "greyJunk", "boundMark", "flashNew",
    "showSimilar", "setMark", "upgradeMark" }

local function Copy(value) return type(value) == "table" and CopyTable(value) or value end

local function SaveProfile(name)
    local profile = { bankColumns = db.bankWindow.columns, bankPoint = Copy(db.bankWindow.point) }
    for _, key in ipairs(profileKeys) do profile[key] = Copy(db[key]) end
    profile.features = Copy(db.features)
    db.profiles[name] = profile
end

local function LoadProfile(profile)
    for _, key in ipairs(profileKeys) do
        if profile[key] ~= nil then db[key] = Copy(profile[key]) end
    end
    db.features = inventory.FeatureSettings(profile.features)
    inventory.features = db.features
    db.bankWindow.columns = profile.bankColumns
    db.bankWindow.point = Copy(profile.bankPoint)
    apply()
end

local ranges = { columns = {8, 24}, bankColumns = {8, 24}, scale = {0.6, 1.5}, iconSize = {24, 56},
    spacing = {0, 12}, categoryGap = {0, 40}, labelSize = {8, 16} }
local anchors = { TOP = true, LEFT = true, RIGHT = true, BOTTOM = true, CENTER = true,
    TOPLEFT = true, TOPRIGHT = true, BOTTOMLEFT = true, BOTTOMRIGHT = true }

local function ValidPoint(p)
    return type(p) == "table" and anchors[p[1]] and anchors[p[2]] and type(p[3]) == "number"
        and type(p[4]) == "number" and math.abs(p[3]) < 50000 and math.abs(p[4]) < 50000
end

local function ValidateProfile(p)
    if type(p) ~= "table" or not ValidPoint(p.point) or not ValidPoint(p.bankPoint) then return false end
    for k, r in pairs(ranges) do
        local n = p[k]
        if type(n) ~= "number" or not (n >= r[1] and n <= r[2]) or (k ~= "scale" and n ~= math.floor(n)) then return false end
    end
    for _, k in ipairs(profileKeys) do
        if type(p[k]) ~= type(db[k]) then return false end
    end
    if not ({ flareui=true, forever=true, modern=true, blizzard=true })[p.theme]
        or not ({ cards=true, lines=true, plain=true })[p.groupStyle] then return false end
    for i, rule in pairs(p.customCategories) do
        if type(i) ~= "number" or i < 1 or i ~= math.floor(i) or i > #p.customCategories
            or type(rule) ~= "table" or type(rule.name) ~= "string" or #rule.name > 48
            or type(rule.query) ~= "string" or #rule.query > 255 then return false end
    end
    for _, key in ipairs({"savedSearches", "catOff", "collapsed"}) do
        for name, visible in pairs(p[key]) do
            if type(name) ~= "string" or type(visible) ~= "boolean" then return false end
        end
    end
    for id, category in pairs(p.manualCategories) do
        if type(id) ~= "number" or type(category) ~= "string" then return false end
    end
    return true
end

local function ImportProfile(text)
    local codec = C_EncodingUtil
    if text:sub(1, 4) ~= "BK1:" then Message("Expected a Bagkeeper profile code.") return false end
    local ok, data = pcall(function()
        return codec.DeserializeCBOR(codec.DecodeBase64(text:sub(5)))
    end)
    if not ok or type(data) ~= "table" or type(data.name) ~= "string" or #data.name == 0 or #data.name > 48
        or not ValidateProfile(data.profile) then Message("Invalid Bagkeeper profile.") return false end
    local name, copy = data.name, 1
    while db.profiles[name] do copy = copy + 1 name = data.name:sub(1, 40) .. " (" .. copy .. ")" end
    db.profiles[name] = data.profile
    Message("Imported profile: " .. name)
end

local function Profiles(menu)
    menu:CreateButton("Save current settings as…", function()
        Prompt("Profile name", "", function(name)
            if db.profiles[name] then Message("This profile already exists.") return false end
            SaveProfile(name)
        end)
    end)
    local codec = C_EncodingUtil
    local share = codec and codec.SerializeCBOR and codec.DeserializeCBOR and codec.EncodeBase64 and codec.DecodeBase64
    if share then
        menu:CreateButton("Import profile…", function() Prompt("Paste a Bagkeeper profile", "", ImportProfile, 65536) end)
    end
    for _, name in ipairs(ByName(db.profiles)) do
        local sub = menu:CreateButton(name)
        sub:CreateButton("Apply", function() LoadProfile(db.profiles[name]) end)
        sub:CreateButton("Update from current settings", function() SaveProfile(name) end)
        if share then
            sub:CreateButton("Copy profile code…", function()
                local code = "BK1:" .. codec.EncodeBase64(codec.SerializeCBOR({name = name, profile = db.profiles[name]}))
                if #code > 65536 then Message("This profile is too large to share.") return end
                Prompt("Copy the selected Bagkeeper profile code", code, function() end, 65536)
            end)
        end
        sub:CreateButton("Remove profile", function() db.profiles[name] = nil end)
    end
end

local function CreateCategory(query)
    query = query or ""
    Prompt("Category name", "", function(name)
        for _, rule in ipairs(db.customCategories) do
            if rule.name == name then Message("This category already exists.") return false end
        end
        table.insert(db.customCategories, { name = name, query = query })
        apply()
    end)
end

local function ReplaceCategoryKey(old,new)
    for id,key in pairs(db.manualCategories) do if key==old then db.manualCategories[id]=new end end
    local f=db.features
    for _,field in ipairs({"membership","hiddenBags","hiddenBank","breaks","colors","splits","stackOverrides"}) do
        if new then f[field][new]=f[field][old] end
        f[field][old]=nil
    end
    for i=#f.categoryOrder,1,-1 do
        if f.categoryOrder[i]==old then
            if new then f.categoryOrder[i]=new else table.remove(f.categoryOrder,i) end
        end
    end
    for _,v in ipairs({bags,bank}) do
        local prefix=v.name.."/"
        if new then db.collapsed[prefix..new]=db.collapsed[prefix..old] end
        db.collapsed[prefix..old]=nil
    end
end

local function RuleMenu(menu, view, query)
    inventory.CategoryTools(menu,apply)
    menu:CreateButton("Create an empty category…", function() CreateCategory("") end)
    menu:CreateButton("Create from current search…", function() CreateCategory(query) end)
    if next(db.manualCategories) then
        local manual = menu:CreateButton("Clear manual assignments")
        for _, id in ipairs(ByName(db.manualCategories)) do
            local name = C_Item.GetItemNameByID(id) or ("Item " .. id)
            manual:CreateButton(name, function() db.manualCategories[id] = nil apply() end)
        end
    end
    for i, rule in ipairs(db.customCategories) do
        local sub = menu:CreateButton(rule.name)
        sub:CreateButton("Rename category…",function()
            Prompt("Category name",rule.name,function(name)
                if name==rule.name then return end
                for _,r in ipairs(db.customCategories) do if r.name==name then return false end end
                ReplaceCategoryKey("custom:"..rule.name,"custom:"..name)
                rule.name=name; apply()
            end)
        end)
        if i>1 then sub:CreateButton("Increase rule priority",function()
            db.customCategories[i],db.customCategories[i-1]=db.customCategories[i-1],rule
            apply()
        end) end
        if i<#db.customCategories then sub:CreateButton("Decrease rule priority",function()
            db.customCategories[i],db.customCategories[i+1]=db.customCategories[i+1],rule
            apply()
        end) end
        sub:CreateButton("Show matching items", function() view.search:SetText(rule.query) end)
        sub:CreateButton("Assign an item by ID or link…",function()
            Prompt("Item ID or item link","",function(text)
                local id=tonumber(text) or tonumber(text:match("item:(%d+)"))
                if not id or id<1 or id ~= math.floor(id) then return false end
                db.manualCategories[id]="custom:"..rule.name
                apply()
            end,255)
        end)
        sub:CreateButton("Build search rule…",function() inventory.BuildSearch(rule.query,function(text) rule.query=text; apply() end) end)
        sub:CreateButton("Edit search rule…", function()
            Prompt("Search rule for " .. rule.name, rule.query, function(value) rule.query = value apply() end, 255)
        end)
        if i > 1 then sub:CreateButton("Give highest priority", function()
            table.remove(db.customCategories, i)
            table.insert(db.customCategories, 1, rule)
            apply()
        end) end
        sub:CreateButton("Remove category", function()
            table.remove(db.customCategories, i)
            ReplaceCategoryKey("custom:"..rule.name,nil)
            apply()
        end)
    end
end

local function Wallet(menu)
    local api = Syndicator and Syndicator.API
    local balances = {}
    for name, record in pairs(db.characters) do balances[record.providerName or name] = record.money end
    if api and api.IsReady() then
        for _, name in ipairs(api.GetAllCharacters()) do
            local r = api.GetCharacter(name)
            balances[name] = nil
            if r and (not r.details.show or r.details.show.gold ~= false) then balances[name] = r.money end
        end
        for _, name in ipairs(api.GetAllGuilds()) do
            local r = api.GetGuild(name)
            if r and r.details.show and r.details.show.gold then balances[name] = r.money end
        end
    end
    if not (api and api.IsReady()) then
        for name,record in pairs(db.guilds or {}) do if record.money then balances[name]=record.money end end
    end
    local total = 0
    for _, name in ipairs(ByName(balances)) do
        total = total + balances[name]
        menu:CreateTitle(name .. "   " .. GetMoneyString(balances[name], true))
    end
    menu:CreateTitle("Total   " .. GetMoneyString(total, true))
    if C_CurrencyInfo and C_CurrencyInfo.GetCurrencyListSize and C_CurrencyInfo.GetCurrencyListLink then
        local currencies = menu:CreateButton("Character currencies")
        for i = 1, C_CurrencyInfo.GetCurrencyListSize() do
            local info = C_CurrencyInfo.GetCurrencyListInfo(i)
            if info and info.isHeader then currencies:CreateTitle(info.name)
            elseif info then
                local link = C_CurrencyInfo.GetCurrencyListLink(i)
                local id = link and tonumber(link:match("currency:(%d+)"))
                local label = ("%s   %d"):format(info.name, info.quantity or 0)
                if id and C_CurrencyInfo.SetCurrencyBackpackByID then
                    currencies:CreateCheckbox(label, function() return info.isShowInBackpack end, function()
                        C_CurrencyInfo.SetCurrencyBackpackByID(id, not info.isShowInBackpack)
                    end)
                else currencies:CreateTitle(label) end
            end
        end
    end
    if not (api and api.IsReady()) and C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo then
        for _,name in ipairs(ByName(db.characters)) do
            local amounts=db.characters[name].currencies
            if amounts and next(amounts) then
                local sub=menu:CreateButton(name.." · currencies")
                for _,id in ipairs(ByName(amounts)) do
                    local info=C_CurrencyInfo.GetCurrencyInfo(id)
                    if info then sub:CreateTitle(info.name.."   "..amounts[id]) end
                end
            end
        end
    end
    if api and api.IsReady() and C_CurrencyInfo then
        for _, name in ipairs(api.GetAllCharacters()) do
            local record = api.GetCharacter(name)
            if record and record.currencies and next(record.currencies) and (not record.details.show or record.details.show.inventory ~= false) then
                local sub = menu:CreateButton(name .. " · currencies")
                for id, count in pairs(record.currencies) do
                    local currency = C_CurrencyInfo.GetCurrencyInfo(id)
                    if currency then sub:CreateTitle(currency.name .. "   " .. count) end
                end
            end
        end
    end
end

function inventory.ActionMenu(anchor,view)
    MenuUtil.CreateContextMenu(anchor,function(_,root) inventory.Actions(root,view,inventory.Trim(view.search:GetText()),atBank) end)
end

function inventory.OpenWallet(anchor)
    inventory.OpenTab("Wallet",bags)
end

function inventory.SettingsContent(tab, root, view)
    local query = inventory.Trim(view.search:GetText())
    if tab == "Display" or tab == "Item icons" or tab == "Auto-open" then
        local display = root
        for _, option in ipairs({
            {"singleView", "One group for all items"}, {"bagSlots", "Show equipped bags"},
            {"flashNew", "Pulse new items"}, {"greyJunk", "Desaturate junk"}, {"boundMark", "Mark bound items"},
            {"setMark", "Mark equipment sets"}, {"upgradeMark", "Mark upgrades"},
            {"showSimilar", "Highlight matching stacks while holding Alt"},
        }) do
            local key = option[1]
            display:CreateCheckbox(option[2], function() return db[key] end, function() db[key] = not db[key] apply() end)
        end
        inventory.FeatureMenu(display,view,apply)
    elseif tab == "Categories" then
        RuleMenu(root,view,query)
        inventory.ArrangeMenu(root:CreateButton("Arrange categories"),view,db,inventory.catalog,Prompt,apply)
    elseif tab == "Search" then
        local searches=root
        root:CreateButton("Build search…",function() inventory.BuildSearch(query,function(text) view.search:SetText(text) end) end)
        if query ~= "" then searches:CreateButton("Save current search", function() db.savedSearches[query] = true end) end
        for _, text in ipairs(ByName(db.savedSearches)) do
            local s = searches:CreateButton(text)
            s:CreateButton("Search here", function() view.search:SetText(text) end)
            s:CreateButton("Search account", function() inventory.Browse(nil, text) end)
            s:CreateButton("Remove", function() db.savedSearches[text] = nil end)
        end
        if not next(db.savedSearches) and query == "" then searches:CreateTitle("Enter a search in the bag or bank first.") end
    elseif tab == "Profiles" then Profiles(root)
    elseif tab == "Account" then
        root:CreateButton("Browse account inventory",function() inventory.Browse(nil,query) end)
        root:CreateButton("Guild bank",inventory.OpenGuild)
        if inventory.companion then root:CreateButton("Open Baganator",function()
            bags:SetOpen(false); Baganator.CallbackRegistry:TriggerEvent("BagShow")
        end) end
    elseif tab == "Wallet" then inventory.RememberMoney(); Wallet(root)
    elseif tab == "Transfers" then inventory.Actions(root,view,query,atBank) end
end

function inventory.Menu(anchor,view)
    MenuUtil.CreateContextMenu(anchor,function(_,root)
        root:CreateButton("Settings",function() inventory.OpenTab("Display",view) end)
        root:CreateButton("Browse account inventory",function() inventory.Browse(nil,inventory.Trim(view.search:GetText())) end)
        root:CreateButton("Guild bank",inventory.OpenGuild)
        inventory.Actions(root,view,inventory.Trim(view.search:GetText()),atBank)
    end)
end

function inventory.ToggleCompact()
    if not bags.frame:IsShown() then Baganator.CallbackRegistry:TriggerEvent("BagHide") end
    bags:Toggle()
end

-- Baganator retains its normal key bindings and native bank ownership. The compact
-- backpack is an alternate view, with a single return route in each direction.
function inventory.ConnectBaganator()
    local holder = CreateFrame("Frame", nil, UIParent)
    holder:Hide()
    local button = Button(holder, "Bagkeeper", 85, inventory.ToggleCompact)
    Baganator.API.RegisterRegion("Bagkeeper", "bagkeeper", "backpack", "bottom_left", button)
    local function Watch(details)
        if details.regionType == "ButtonFrame" and tContains(details.tags or {}, "backpack") then
            details.region:HookScript("OnShow", function()
                if bags.frame:IsShown() then bags:SetOpen(false) end
            end)
        end
    end
    local skins = Baganator.API.Skins
    if skins and skins.RegisterListener and skins.GetAllFrames then
        for _, details in ipairs(skins.GetAllFrames()) do Watch(details) end
        skins.RegisterListener(Watch)
    end
    -- The host measures and reparents custom regions when it lays out its footer.
    if Baganator.API.RequestLayoutUpdate then Baganator.API.RequestLayoutUpdate() end
end

function inventory.Initialize(saved, bagView, bankView, refresh, bankIsOpen)
    db, bags, bank, apply, atBank = saved, bagView, bankView, refresh, bankIsOpen
    inventory.bags, inventory.bank = bags, bank
    inventory.InitializeGuild()
    inventory.StartFeatures()
    inventory.TrackLocations()
end
