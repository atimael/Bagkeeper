local _, inv = ...
local panel, currentTab, atGuild, queued
local width, perRow, perPage = 540, 14, 98
local slotsPerTab = MAX_GUILDBANK_SLOTS_PER_TAB or 98

local function Owner()
    local name, _, _, realm
    if GetGuildInfo then name, _, _, realm = GetGuildInfo("player") end
    return name and name .. "-" .. ((realm and realm ~= "" and realm) or GetRealmName() or "")
end

local function Store()
    local key = Owner()
    if not key then return end
    local db = BagkeeperDB.guilds
    if not db[key] then
        local cache={tabs={}}
        local api=Syndicator and Syndicator.API
        if api and api.IsReady and api.IsReady() and api.GetGuild then
            local source=api.GetGuild(key)
            local show=source and source.details and source.details.show
            if source and (not show or show.inventory~=false) then
                for tab,r in ipairs(source.bank or {}) do
                    if type(r.slots)=="table" then cache.tabs[tab]={name=r.name or tostring(tab),icon=r.icon,slots=CopyTable(r.slots)} end
                end
                if not show or show.gold~=false then cache.money=source.money end
            end
        end
        db[key]=cache
    end
    return db[key]
end

local function Access(tab)
    if not atGuild or not tab or tab < 1 or tab > GetNumGuildBankTabs() then return end
    return GetGuildBankTabInfo(tab)
end

local function Scan(tab)
    local name, icon, canRead = Access(tab)
    local store = Store()
    if not name or not store then return end
    if not canRead then store.tabs[tab] = nil return end
    local items = {}
    for slot = 1, slotsPerTab do
        local texture, count, locked, _, quality = GetGuildBankItemInfo(tab,slot)
        if texture then
            local link = GetGuildBankItemLink(tab,slot)
            if not link then return end
            local id = C_Item.GetItemInfoInstant(link)
            if not id then return end
            items[slot] = {itemID = id, itemLink = link, iconTexture = texture, itemCount = count, quality = quality}
        end
    end
    store.tabs[tab] = {name=name, icon=icon, slots=items, time=time()}
end

local function SelectTab(tab)
    currentTab = tab
    if atGuild and tab > 0 and select(3, Access(tab)) then
        SetCurrentGuildBankTab(tab)
        QueryGuildBankTab(tab)
    end
    panel.page = 1
    inv.RefreshGuild()
end

local function RefreshSoon()
    if queued or not panel or not panel:IsShown() then return end
    queued = true
    C_Timer.After(0, function() queued = false; if panel:IsShown() then inv.RefreshGuild() end end)
end

local function OpenHistory(kind, tab)
    local f = panel
    f.history, f.historyTab, f.page = kind, tab, 1
    if atGuild then
        if kind == "Note" then QueryGuildBankText(tab)
        else QueryGuildBankLog(kind == "Money log" and (MAX_GUILDBANK_TABS or 8) + 1 or tab) end
    end
    inv.RefreshGuild()
end

local function History()
    local f, lines = panel, {}
    local tab = f.historyTab
    if not select(3, Access(tab)) then return lines end
    if f.history == "Note" then
        lines[1] = GetGuildBankText(tab) or ""
    elseif f.history == "Item log" then
        for i = GetNumGuildBankTransactions(tab), 1, -1 do
            local action, who, link, count, from, to = GetGuildBankTransaction(tab,i)
            lines[#lines+1] = ("%s   %s   %s × %d   %s"):format(who or "?", action or "", link or "", count or 0,
                from and to and (from .. " → " .. to) or "")
        end
    else
        for i = GetNumGuildBankMoneyTransactions(), 1, -1 do
            local action, who, amount = GetGuildBankMoneyTransaction(i)
            lines[#lines+1] = ("%s   %s   %s"):format(who or "?", action or "", GetMoneyString(amount or 0,true))
        end
    end
    return lines
end

function inv.RefreshGuild()
    local f = panel
    if not f or not f:IsShown() then return end
    local cols = inv.features.guildColumns
    f:SetSize(math.max(width,34+36*cols), 120+36*math.ceil(perPage/cols))
    for i,b in ipairs(f.cells) do
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT",17+((i-1)%cols)*36,-76-math.floor((i-1)/cols)*36)
    end
    local store = Store()
    local tabs = store and store.tabs or {}
    local tab = currentTab or 0
    local name = tab == 0 and "All tabs" or (select(1,Access(tab)) or (tabs[tab] and tabs[tab].name) or tostring(tab))
    f.tabs:SetText(name)
    f.title:SetText(atGuild and "Guild bank" or "Guild bank (saved)")
    if atGuild and store then store.money = GetGuildBankMoney() end
    f.money:SetText(GetMoneyString(store and store.money or 0,true))
    local items = {}
    local query = inv.Trim(f.search:GetText())
    local test = query ~= "" and inv.Compile(query)
    local function Add(index)
        local record = tabs[index]
        if atGuild and not select(3,Access(index)) then return end
        if not record then return end
        for slot = 1, slotsPerTab do
            local item = record.slots[slot]
            if tab ~= 0 or item then
                local e = {tab=index, slot=slot, item=item}
                if item and test then
                    local _, class, sub = C_Item.GetItemInfoInstant(item.itemID)
                    local lower = strlower or string.lower
                    e.match = test({ lname=lower((item.itemLink or ""):match("%[(.-)%]") or ""), label=record.name,
                        itemType=lower(class or ""), subType=lower(sub or ""), info={itemID=item.itemID,
                        hyperlink=item.itemLink, stackCount=item.itemCount, quality=item.quality} })
                end
                items[#items+1] = e
            end
        end
    end
    if tab ~= 0 then Add(tab)
    else for i=1,(MAX_GUILDBANK_TABS or 8) do Add(i) end end
    local history = f.history and History()
    local n, size = history and #history or #items, history and 10 or perPage
    local pages = math.max(1,math.ceil(n/size))
    f.page = math.max(1,math.min(pages,f.page))
    for i, b in ipairs(f.cells) do
        local e = not history and items[(f.page-1)*perPage+i]
        b.entry = e
        b:SetShown(not not e)
        if e then
            b.icon:SetTexture(e.item and e.item.iconTexture or "Interface\\Buttons\\UI-EmptySlot")
            b.count:SetText(e.item and (e.item.itemCount or 1)>1 and e.item.itemCount or "")
            b:SetAlpha((not test or e.match) and 1 or 0.25)
        end
    end
    local lines = {}
    if history then
        for i=(f.page-1)*10+1,math.min(n,f.page*10) do lines[#lines+1] = history[i] end
    end
    f.details:SetText(history and (#lines>0 and table.concat(lines,"\n\n") or "No entries") or (n==0 and "No recorded slots for this tab." or ""))
    f.status:SetText((f.history or (atGuild and "At guild bank" or "Saved inventory")) .. "    " .. f.page .. " / " .. pages)
    f.prev:SetEnabled(f.page>1)
    f.next:SetEnabled(f.page<pages)
end

local function LiveSlot(b)
    local e = b.entry
    if not e or not atGuild or InCombatLockdown() then return end
    local _, _, view, deposit, _, withdrawals = Access(e.tab)
    if not view then return end
    local link = GetGuildBankItemLink(e.tab,e.slot)
    if link ~= (e.item and e.item.itemLink) or select(3,GetGuildBankItemInfo(e.tab,e.slot)) then return end
    if GetCursorInfo() then
        if not deposit or GetCursorInfo()~="item" then return end
    elseif withdrawals == 0 or not link then return end
    return e
end

local function Manage(anchor)
    local f, tab = panel, currentTab or 0
    MenuUtil.CreateContextMenu(anchor,function(_,root)
        root:CreateButton("Columns…",function()
            inv.Prompt("Guild bank columns (8–20)",tostring(inv.features.guildColumns),function(value)
                local n=tonumber(value)
                if not n or n~=math.floor(n) or n<8 or n>20 then return false end
                inv.features.guildColumns=n; inv.RefreshGuild()
            end,2)
        end)
        root:CreateButton("Items",function() f.history=nil; inv.RefreshGuild() end)
        if not atGuild then return end
        local function Money(label, withdraw)
            root:CreateButton(label .. "…",function()
                inv.Prompt(label .. " (gold)", "", function(value)
                    if not atGuild or InCombatLockdown() or not value:match("^%d+%.?%d?%d?%d?%d?$") then return false end
                    local amount = math.floor(tonumber(value)*10000+0.5)
                    if amount<=0 then return false end
                    if withdraw then
                        local available = GetGuildBankWithdrawMoney()
                        if not CanWithdrawGuildBankMoney() or amount>GetGuildBankMoney() or (available>=0 and amount>available) then return false end
                        WithdrawGuildBankMoney(amount)
                    elseif amount<=GetMoney() then DepositGuildBankMoney(amount) else return false end
                end,16)
            end)
        end
        Money("Deposit gold",false)
        if CanWithdrawGuildBankMoney() then Money("Withdraw gold",true) end
        if tab>0 and select(3,Access(tab)) then
            local matches = {}
            for _, b in ipairs(f.cells) do
                local e=b.entry
                if b:IsShown() and e and e.item and (f.search:GetText()=="" or e.match) then matches[#matches+1]=e end
            end
            if #matches>0 then
                local action=root:CreateButton("Withdraw matching stacks (" .. #matches .. ")")
                action:CreateButton("Confirm withdrawal",function()
                    if not atGuild or InCombatLockdown() or GetCursorInfo() or currentTab~=tab then return end
                    for _, e in ipairs(matches) do
                        local _,_,read,_,_,left=Access(tab)
                        if not read or left==0 then break end
                        if e.tab==tab and GetGuildBankItemLink(tab,e.slot)==e.item.itemLink and not select(3,GetGuildBankItemInfo(tab,e.slot)) then
                            AutoStoreGuildBankItem(tab,e.slot)
                        end
                    end
                end)
            end
            for _, mode in ipairs({"Item log","Money log","Note"}) do
                root:CreateButton(mode,function() OpenHistory(mode,tab) end)
            end
            if CanEditGuildTabInfo and CanEditGuildTabInfo(tab) then
                root:CreateButton("Edit tab note…",function()
                    inv.Prompt("Guild tab note",GetGuildBankText(tab) or "",function(value)
                        if atGuild and CanEditGuildTabInfo(tab) then SetGuildBankText(tab,value) end
                    end,500)
                end)
            end
            if CanEditGuildBankTabInfo and CanEditGuildBankTabInfo(tab) then
                root:CreateButton("Rename tab…",function()
                    local name = Access(tab)
                    inv.Prompt("Tab name",name,function(value)
                        local _,icon = Access(tab)
                        if icon and CanEditGuildBankTabInfo(tab) then SetGuildBankTabInfo(tab,value,icon) end
                    end,16)
                end)
                root:CreateButton("Change tab icon…",function()
                    local _,icon=Access(tab)
                    inv.Prompt("Tab icon (file ID or texture path)",tostring(icon or ""),function(value)
                        local name=Access(tab)
                        if name and CanEditGuildBankTabInfo(tab) then SetGuildBankTabInfo(tab,name,tonumber(value) or value) end
                    end,140)
                end)
            end
        end
        local nextTab=GetNumGuildBankTabs()+1
        if IsGuildLeader() and nextTab<=(MAX_BUY_GUILDBANK_TABS or 6) then
            local cost=GetGuildBankTabCost(nextTab)
            if cost then
                local confirm=root:CreateButton("Buy guild tab · " .. GetMoneyString(cost,true))
                confirm:CreateButton("Confirm purchase",function()
                    if atGuild and IsGuildLeader() and GetNumGuildBankTabs()+1==nextTab and GetGuildBankTabCost(nextTab)==cost then BuyGuildBankTab() end
                end)
            end
        end
    end)
end

local function Build()
    local f=inv.Window("BagkeeperGuildFrame","Guild bank",width,375)
    panel=f
    local pos=BagkeeperDB.guildPoint
    if type(pos)=="table" and type(pos.x)=="number" and type(pos.y)=="number" then
        f:ClearAllPoints(); f:SetPoint("CENTER",UIParent,"CENTER",pos.x,pos.y)
    end
    f:HookScript("OnDragStop",function()
        local x,y=f:GetCenter()
        local cx,cy=UIParent:GetCenter()
        if x and cx then BagkeeperDB.guildPoint={x=x-cx,y=y-cy} end
    end)
    f.page=1
    f.search=inv.Input(f,218)
    f.search:SetPoint("TOPLEFT",20,-42)
    f.search:HookScript("OnTextChanged",RefreshSoon)
    f.tabs=inv.Button(f,"Tabs",138,function(b)
        MenuUtil.CreateContextMenu(b,function(_,root)
            root:CreateButton("All tabs",function() f.history=nil; SelectTab(0) end)
            local store=Store()
            for i=1,(MAX_GUILDBANK_TABS or 8) do
                local r=store and store.tabs[i]
                local name,_,allowed=Access(i)
                if (atGuild and allowed) or (not atGuild and r) then
                    root:CreateButton(name or r.name,function() f.history=nil; SelectTab(i) end)
                end
            end
        end)
    end)
    f.tabs:SetPoint("TOPLEFT",250,-41)
    inv.Button(f,"Guild tools",125,Manage):SetPoint("LEFT",f.tabs,"RIGHT",6,0)
    f.cells={}
    for i=1,perPage do
        local b=CreateFrame("Button",nil,f)
        b:SetSize(33,33)
        b:SetPoint("TOPLEFT",17+((i-1)%perRow)*36,-76-math.floor((i-1)/perRow)*36)
        b.icon=b:CreateTexture(nil,"ARTWORK")
        b.icon:SetAllPoints()
        b.count=b:CreateFontString(nil,"OVERLAY","NumberFontNormalSmall")
        b.count:SetPoint("BOTTOMRIGHT")
        b:RegisterForClicks("LeftButtonUp","RightButtonUp")
        b:RegisterForDrag("LeftButton")
        local function Pick(button)
            local e=LiveSlot(button)
            if e then PickupGuildBankItem(e.tab,e.slot) end
        end
        b:SetScript("OnDragStart",Pick)
        b:SetScript("OnReceiveDrag",Pick)
        b:SetScript("OnClick",function(button,mouse)
            local e=button.entry
            if e and e.item and e.item.itemLink and IsModifiedClick() and HandleModifiedItemClick(e.item.itemLink) then return end
            e=LiveSlot(button)
            if not e then return end
            if mouse=="RightButton" and not GetCursorInfo() then AutoStoreGuildBankItem(e.tab,e.slot)
            elseif IsShiftKeyDown() and e.item and (e.item.itemCount or 0)>1 and not GetCursorInfo() then
                local original=e
                inv.Prompt("Split stack (quantity)","1",function(text)
                    local count=tonumber(text)
                    if LiveSlot(button)~=original or not count or count~=math.floor(count) or count<1 or count>=e.item.itemCount then return false end
                    SplitGuildBankItem(e.tab,e.slot,count)
                end,6)
            else Pick(button) end
        end)
        b:SetScript("OnEnter",function(button)
            local e=button.entry
            if e and e.item then
                GameTooltip:SetOwner(button,"ANCHOR_RIGHT")
                GameTooltip:SetHyperlink(e.item.itemLink or ("item:"..e.item.itemID))
                GameTooltip:Show()
            end
        end)
        b:SetScript("OnLeave",function() GameTooltip:Hide() end)
        f.cells[i]=b
    end
    f.details=f:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
    f.details:SetPoint("TOPLEFT",17,-80)
    f.details:SetWidth(width-34)
    f.details:SetJustifyH("LEFT")
    f.money=f:CreateFontString(nil,"OVERLAY","GameFontNormal")
    f.money:SetPoint("BOTTOMRIGHT",-18,15)
    f.status=f:CreateFontString(nil,"OVERLAY","GameFontNormalSmall")
    f.status:SetPoint("BOTTOMLEFT",110,18)
    f.prev=inv.Button(f,"<",34,function() f.page=f.page-1; inv.RefreshGuild() end)
    f.prev:SetPoint("BOTTOMLEFT",16,12)
    f.next=inv.Button(f,">",34,function() f.page=f.page+1; inv.RefreshGuild() end)
    f.next:SetPoint("LEFT",f.prev,"RIGHT",5,0)
end

function inv.OpenGuild()
    if not panel then Build() end
    panel:Show()
    panel:Raise()
    panel.history=nil
    SelectTab(atGuild and GetCurrentGuildBankTab() or 0)
end

function inv.GuildTarget()
    if not atGuild then return end
    local tab = panel and panel:IsShown() and currentTab or GetCurrentGuildBankTab()
    if tab and tab>0 and GetCurrentGuildBankTab()==tab and select(4,Access(tab)) then return tab end
end

function inv.InitializeGuild()
    local events=CreateFrame("Frame")
    for _,event in ipairs({"GUILDBANKFRAME_OPENED","GUILDBANKFRAME_CLOSED","GUILDBANKBAGSLOTS_CHANGED","GUILDBANK_UPDATE_TABS",
        "GUILDBANK_UPDATE_MONEY","GUILDBANKLOG_UPDATE","GUILDBANK_TEXT_CHANGED","PLAYER_INTERACTION_MANAGER_FRAME_SHOW","PLAYER_INTERACTION_MANAGER_FRAME_HIDE"}) do
        pcall(events.RegisterEvent,events,event)
    end
    events:SetScript("OnEvent",function(_,event,arg)
        if event:find("PLAYER_INTERACTION",1,true) then
            if not Enum.PlayerInteractionType or arg~=Enum.PlayerInteractionType.GuildBanker then return end
            event = event:find("SHOW",1,true) and "GUILDBANKFRAME_OPENED" or "GUILDBANKFRAME_CLOSED"
        end
        if event=="GUILDBANKFRAME_OPENED" then
            if atGuild then return end
            atGuild=true
            local cache=Store()
            if cache then for i in pairs(cache.tabs) do if not select(3,Access(i)) then cache.tabs[i]=nil end end end
            local tab = GetCurrentGuildBankTab()
            if panel and panel:IsShown() then currentTab=tab or 0 end
            if tab and tab>0 then QueryGuildBankTab(tab) end
            C_Timer.After(0,function()
                if not atGuild or inv.companion then return end
                if GuildBankFrame then
                    if not GuildBankFrame.bagkeeperButton then
                        local button=inv.Button(GuildBankFrame,"Bagkeeper",90,inv.OpenGuild)
                        -- Sit left of Blizzard's search box instead of on top of it.
                        local search=_G.GuildItemSearchBox
                        if not search then
                            for _,child in ipairs({GuildBankFrame:GetChildren()}) do
                                if child:GetObjectType()=="EditBox" then search=child break end
                            end
                        end
                        if search then button:SetPoint("RIGHT",search,"LEFT",-12,0)
                        else button:SetPoint("TOPRIGHT",-45,-30) end
                        GuildBankFrame.bagkeeperButton=button
                    end
                else inv.OpenGuild() end
            end)
        elseif event=="GUILDBANKFRAME_CLOSED" then
            atGuild=false
            if panel then panel.history=nil end
        elseif atGuild and event=="GUILDBANKBAGSLOTS_CHANGED" then
            Scan(GetCurrentGuildBankTab())
        elseif atGuild and event=="GUILDBANK_UPDATE_TABS" then
            local s=Store()
            if s then for i in pairs(s.tabs) do if not select(3,Access(i)) then s.tabs[i]=nil end end end
        end
        RefreshSoon()
    end)
end
