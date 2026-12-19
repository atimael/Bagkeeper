local _, inv = ...
Bagkeeper = Bagkeeper or {}
Bagkeeper.API = Bagkeeper.API or {}
local api = Bagkeeper.API
local junk, upgrades, widgets = {}, {}, {}
local function Register(registry, name, callback)
    assert(type(name) == "string" and type(callback) == "function", "Expected a name and item callback")
    registry[name] = callback
    api.RequestRefresh()
end
function api.RequestRefresh()
    if inv.bags then inv.bags:RequestLayout(); inv.bank:RequestLayout() end
end
function api.RegisterJunkProvider(name, callback) Register(junk,name,callback) end
function api.RegisterUpgradeProvider(name, callback) Register(upgrades,name,callback) end
function api.RegisterCornerText(name, callback) Register(widgets,name,callback) end

local function Call(callback, entry)
    if callback and entry and entry.info then
        local ok, result = pcall(callback,entry)
        if ok then return result end
    end
end
function inv.IsJunk(e)
    if not e or not e.info then return false end
    local id = inv.features.junkProvider
    if id == "none" then return false end
    if id == "quality" or not e.live then return e.info.quality == 0 end
    return Call(junk[id],e) == true
end
function inv.ProviderUpgrade(e)
    local id = inv.features.upgradeProvider
    if id == "auto" then
        for _, name in ipairs({"Simple Item Level","Pawn"}) do
            if upgrades[name] then return Call(upgrades[name],e) == true end
        end
    end
    return Call(upgrades[id],e) == true
end
local function Discover()
    if Scrap and Scrap.IsJunk then junk.Scrap = function(e) return Scrap:IsJunk(e.info.itemID,e.bag,e.slot) end end
    if SellJunk and SellJunk.CheckItemIsJunk then junk.SellJunk = function(e) return SellJunk:CheckItemIsJunk(e.info.hyperlink,e.bag,e.slot) end end
    if DejunkApi and DejunkApi.IsJunk then junk.Dejunk = function(e) return DejunkApi:IsJunk(e.bag,e.slot) end end
    if Vendor and Vendor.EvaluateItem then junk.Vendor = function(e) return Vendor.EvaluateItem(e.bag,e.slot) ~= 0 end end
    if SimpleItemLevel and SimpleItemLevel.API and SimpleItemLevel.API.ItemIsUpgrade then
        upgrades["Simple Item Level"] = function(e) return SimpleItemLevel.API.ItemIsUpgrade(e.info.hyperlink) end
    end
    if PawnShouldItemLinkHaveUpgradeArrow then upgrades.Pawn = function(e) return PawnShouldItemLinkHaveUpgradeArrow(e.info.hyperlink,false) end end
end

widgets["Bind on equip"] = function(e)
    if e.info.isBound or (inv.features.hideCommonBoE and (e.info.quality or 0)<=1) then return end
    if C_Item.GetItemInfo and select(14,C_Item.GetItemInfo(e.info.hyperlink or e.info.itemID))==2 then return "BoE" end
end
widgets["Bind on use"] = function(e)
    if not e.info.isBound and C_Item.GetItemInfo and select(14,C_Item.GetItemInfo(e.info.hyperlink or e.info.itemID))==3 then return "BoU" end
end
widgets["Account bound"] = function(e)
    local bind=C_Item.GetItemInfo and select(14,C_Item.GetItemInfo(e.info.hyperlink or e.info.itemID))
    local t=Enum.ItemBind or {}
    if bind and ((t.ToWoWAccount and bind==t.ToWoWAccount) or (t.ToBnetAccount and bind==t.ToBnetAccount) or (t.ToAccount and bind==t.ToAccount)) then return "BoA" end
end
widgets["Tradeable loot"] = function(e)
    if not (e.live and e.info.isBound and BIND_TRADE_TIME_REMAINING and C_TooltipInfo and C_TooltipInfo.GetBagItem) then return end
    local tooltip=C_TooltipInfo.GetBagItem(e.bag,e.slot)
    local prefix=BIND_TRADE_TIME_REMAINING:match("^(.-)%%")
    if prefix and prefix~="" and tooltip then
        for _,line in ipairs(tooltip.lines or {}) do
            if type(line.leftText)=="string" and line.leftText:sub(1,#prefix)==prefix then return "TL" end
        end
    end
end
widgets["Equipment set name"] = function(e) return inv.SetName(e) end
widgets["Expansion"] = function(e)
    local id=C_Item.GetItemInfo and select(15,C_Item.GetItemInfo(e.info.hyperlink or e.info.itemID))
    if id then return _G["EXPANSION_NAME"..id] or tostring(id) end
end
widgets["Bag type"] = function(e) return e.subType~="" and e.equipLoc=="INVTYPE_BAG" and e.subType or nil end
local corners = {"TOPLEFT","TOPRIGHT","BOTTOMLEFT","BOTTOMRIGHT"}
local labels = {bagkeeperJunk="Junk",bagkeeperGearMark="Set / upgrade",bagkeeperBound="Binding",bagkeeperLevel="Item level",Count="Quantity"}
local function Place(region, anchor, button)
    if not region or not anchor then return end
    region:ClearAllPoints()
    region:SetPoint(anchor,button,anchor,anchor:find("LEFT") and 2 or -2,anchor:find("TOP") and -2 or 2)
end
function inv.PaintWidgets(b,e)
    local f = inv.features
    if not b.bkOriginal then
        b.bkOriginal = {}
        for key in pairs(labels) do
            local r = b[key]
            if r and r.GetPoint then b.bkOriginal[key] = {r:GetPoint(1)} end
        end
    end
    for key in pairs(labels) do
        local r = b[key]
        local anchor = f.corners[key]
        if anchor == "hidden" then if r then r:Hide() end
        elseif r and r.GetPoint then
            if anchor then Place(r,anchor,b)
            elseif b.bkOriginal[key] and b.bkOriginal[key][1] then
                r:ClearAllPoints(); r:SetPoint(unpack(b.bkOriginal[key]))
            end
            if r.GetFont and key ~= "bagkeeperJunk" then
                local font,_,flags = r:GetFont()
                if type(font)=="string" then r:SetFont(font,f.fontSize,flags) end
            end
        end
    end
    for name, callback in pairs(widgets) do
        local anchor = f.corners[name]
        local value = anchor and anchor ~= "hidden" and Call(callback,e)
        b.bkExtras = b.bkExtras or {}
        local region = b.bkExtras[name]
        if value and not region then region = b:CreateFontString(nil,"OVERLAY","NumberFontNormalSmall"); b.bkExtras[name]=region end
        if region then
            if value then Place(region,anchor,b); region:SetText(tostring(value)) end
            region:SetShown(not not value)
        end
    end
    if f.gearBorder and e and inv.InSet(e) then b.bagkeeperRim:SetBackdropBorderColor(0.1,0.85,0.6,1) end
    if f.unusable and e and e.info and C_Item.GetItemInfo and b.bagkeeperIcon then
        local minLevel = select(5,C_Item.GetItemInfo(e.info.hyperlink or e.info.itemID))
        if minLevel and UnitLevel and minLevel > UnitLevel("player") then b.bagkeeperIcon:SetVertexColor(1,0.25,0.25) end
    end
end
local contexts = {Banker="Bank",GuildBanker="Guild bank",Auctioneer="Auction house",Merchant="Merchant",MailInfo="Mailbox",
    TradePartner="Trade",ScrappingMachine="Scrapper",ItemUpgrade="Item upgrade",ItemInteraction="Item interaction",
    character="Character panel",craft="Professions",socket="Socketing"}
local directEvents = {BANKFRAME_OPENED={"Banker",true},BANKFRAME_CLOSED={"Banker",false},TRADE_SKILL_SHOW={"craft",true},
    TRADE_SKILL_CLOSE={"craft",false},SOCKET_INFO_UPDATE={"socket",true},SOCKET_INFO_CLOSE={"socket",false}}
function inv.StartFeatures()
    Discover()
    for _,v in ipairs({inv.bags,inv.bank}) do
        v.frame:HookScript("OnUpdate",function()
            if v.nextRecentExpiry and time()>=v.nextRecentExpiry then v.nextRecentExpiry=nil; v:RequestLayout() end
        end)
    end
    local active, owned = {},false
    local function Context(id,opened)
        if inv.companion or not contexts[id] then return end
        if opened then
            if active[id] or not inv.features.interaction[id] then return end
            active[id]=true
            if not inv.bags.frame:IsShown() then
                owned=true
                if OpenAllBags then OpenAllBags() end
                inv.bags:SetOpen(true)
            end
        else
            active[id]=nil
            if owned and not next(active) then
                owned=false
                if CloseAllBags then CloseAllBags() end
                inv.bags:SetOpen(false)
            end
        end
    end
    inv.bags.frame:HookScript("OnHide",function() owned=false end)
    local watched
    local function WatchCharacter()
        if watched or not CharacterFrame then return end
        watched=true
        CharacterFrame:HookScript("OnShow",function() Context("character",true) end)
        CharacterFrame:HookScript("OnHide",function() Context("character",false) end)
    end
    WatchCharacter()
    local events=CreateFrame("Frame")
    for event in pairs(directEvents) do pcall(events.RegisterEvent,events,event) end
    for _, event in ipairs({"ADDON_LOADED","PLAYER_INTERACTION_MANAGER_FRAME_SHOW","PLAYER_INTERACTION_MANAGER_FRAME_HIDE"}) do
        pcall(events.RegisterEvent,events,event)
    end
    events:SetScript("OnEvent",function(_,event,value)
        if event=="ADDON_LOADED" then Discover(); WatchCharacter(); return end
        local def=directEvents[event]
        if def then Context(def[1],def[2]); return end
        for id in pairs(contexts) do
            if Enum.PlayerInteractionType and Enum.PlayerInteractionType[id]==value then
                Context(id,event=="PLAYER_INTERACTION_MANAGER_FRAME_SHOW"); break
            end
        end
    end)
end
local function Names(t)
    local list={}
    for k in pairs(t) do table.insert(list,k) end
    table.sort(list)
    return list
end
function inv.FeatureMenu(menu,view,refresh)
    Discover()
    local f=inv.features
    local function Toggle(m,k,label,settings)
        settings=settings or f
        m:CreateCheckbox(label,function() return settings[k] end,function() settings[k]=not settings[k]; refresh() end)
    end
    local function Choose(m,k,label,values,settings)
        settings=settings or f
        local sub=m:CreateButton(label)
        for _,value in ipairs(values) do
            sub:CreateCheckbox(value,function() return settings[k]==value end,function() settings[k]=value; refresh() end)
        end
    end
    Choose(menu,"bankMode","Bank layout",{"inherit","single","categories"})
    Toggle(menu,"grouped","Group identical stacks")
    Toggle(menu,"emptyFirst","Show empty slots first")
    Toggle(menu,"bankSlots","Show equipped bank bags")
    Toggle(menu,"toolbarAlt","Show toolbar only while holding Alt")
    Toggle(menu,"showBankButton","Show bank shortcut")
    Toggle(menu,"showSearch","Show search box")
    Toggle(menu,"hideKeyring","Hide keys")
    -- the same switch as clicking the Ammo name in the bag window
    local ammo=(inv.bags and inv.bags.name or "BagkeeperFrame").."/ammo"
    menu:CreateCheckbox("Collapse ammo",function() return BagkeeperDB.collapsed[ammo] end,
        function() BagkeeperDB.collapsed[ammo]=not BagkeeperDB.collapsed[ammo] or nil; refresh() end)
    Toggle(menu,"hideReagent","Hide reagent bag slots")
    local recent=menu:CreateButton("Recent items")
    Toggle(recent,"recent","Show recent items as a category")
    Toggle(recent,"includeOwned","Include additional copies of owned items")
    recent:CreateButton("Time limit (minutes)",function()
        inv.Prompt("Recent items: minutes",tostring(f.recentMinutes),function(value)
            local n=tonumber(value); if not n or n<1 or n>1440 then return false end
            f.recentMinutes=math.floor(n); refresh()
        end,4)
    end)
    local shortcuts=menu:CreateButton("Toolbar shortcuts")
    for _,opt in ipairs({"Guild","Account","Wallet","Group","Layout","Transfer"}) do Toggle(shortcuts,opt,opt,f.toolbar) end
    local cornersMenu=menu:CreateButton("Item icons")
    Toggle(cornersMenu,"gearBorder","Highlight equipment set borders")
    Toggle(cornersMenu,"qualityText","Color item level by rarity")
    Toggle(cornersMenu,"hideCommonBoE","Hide BoE on common items")
    if LibStub and LibStub("Masque",true) then Toggle(cornersMenu,"masque","Use Masque button skins") end
    Toggle(cornersMenu,"unusable","Tint items above your level")
    Toggle(cornersMenu,"contextFade","Dim items unavailable for mail or trade")
    cornersMenu:CreateButton("Icon text size",function()
        inv.Prompt("Icon text size (8–24)",tostring(f.fontSize),function(value)
            local n=tonumber(value); if not n or n<8 or n>24 then return false end
            f.fontSize=math.floor(n); refresh()
        end,2)
    end)
    local function Corner(key,label)
        local sub=cornersMenu:CreateButton(label)
        sub:CreateButton("Default",function() f.corners[key]=nil; refresh() end)
        for _, pos in ipairs(corners) do sub:CreateButton(pos,function() f.corners[key]=pos; refresh() end) end
        sub:CreateButton("Hide",function() f.corners[key]="hidden"; refresh() end)
    end
    for _,key in ipairs(Names(labels)) do Corner(key,labels[key]) end
    for _,key in ipairs(Names(widgets)) do Corner(key,key) end
    local j,u=Names(junk),Names(upgrades)
    table.insert(j,1,"quality"); table.insert(j,2,"none")
    table.insert(u,1,"auto"); table.insert(u,2,"none")
    Choose(cornersMenu,"junkProvider","Junk detection",j)
    Choose(cornersMenu,"upgradeProvider","Upgrade detection",u)
    local auto=menu:CreateButton("Open backpack automatically")
    for _,key in ipairs(Names(contexts)) do Toggle(auto,key,contexts[key],f.interaction) end
end

function inv.Toolbar(view)
    local visible=not inv.features.toolbarAlt or IsAltKeyDown()
    view.gear:SetShown(visible)
    if view.bankButton then view.bankButton:SetShown(visible and inv.features.showBankButton) end
    view.bkShortcuts=view.bkShortcuts or {}
    local previous
    -- On small grids the search box needs the full row. Put Sort above it
    -- alongside the optional shortcuts instead of squeezing the text field.
    local sort = view.sortButton
    sort:ClearAllPoints()
    if view.narrow then
        sort:SetPoint("BOTTOMLEFT",view.frame,"TOPLEFT",6,1+(view.toolbarLift or 0))
        previous = sort
    else
        sort:SetPoint("RIGHT",view.gear,"LEFT",-6,0)
    end
    sort:SetShown(visible)
    view.search:SetPoint("RIGHT",view.narrow and view.gear or sort,"LEFT",-8,0)
    for _,label in ipairs({"Guild","Account","Wallet","Group","Layout","Transfer"}) do
        local b=view.bkShortcuts[label]
        if inv.features.toolbar[label] and visible then
            if not b then
                b=inv.SmallButton(view.frame,label,64)
                b:SetHeight(23)
                b:SetScript("OnClick",function(anchor)
                    if label=="Guild" then inv.OpenGuild()
                    elseif label=="Wallet" then inv.OpenWallet(anchor)
                    elseif label=="Account" then inv.Browse(nil,inv.Trim(view.search:GetText()))
                    elseif label=="Transfer" then inv.ActionMenu(anchor,view)
                    elseif label=="Group" then inv.features.grouped=not inv.features.grouped; api.RequestRefresh()
                    else
                        if view==inv.bank then inv.features.bankMode=inv.IsSingle(view,BagkeeperDB) and "categories" or "single"
                        else BagkeeperDB.singleView=not BagkeeperDB.singleView end
                        api.RequestRefresh()
                    end
                end)
                view.bkShortcuts[label]=b
            end
            b:ClearAllPoints()
            if previous then b:SetPoint("LEFT",previous,"RIGHT",2,0) else b:SetPoint("BOTTOMLEFT",view.frame,"TOPLEFT",6,1+(view.toolbarLift or 0)) end
            b:Show(); previous=b
        elseif b then b:Hide() end
    end
end
