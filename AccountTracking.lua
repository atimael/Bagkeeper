local _, inv = ...
-- Commit complete snapshots from events which make the relevant inventory readable.
local function Item(link,id,icon,count,quality)
    return {itemID=id,itemLink=link or ("item:"..id),iconTexture=icon,itemCount=count or 1,quality=quality}
end
local function Equipment()
    if not (GetInventoryItemID and GetInventoryItemLink) then return end
    local list={}
    for slot=INVSLOT_FIRST_EQUIPPED or 1,INVSLOT_LAST_EQUIPPED or 19 do
        local id=GetInventoryItemID("player",slot)
        if id then
            local link=GetInventoryItemLink("player",slot)
            if not link then return end
            list[slot]=Item(link,id,GetInventoryItemTexture("player",slot),GetInventoryItemCount("player",slot),GetInventoryItemQuality("player",slot))
        end
    end
    return list
end
local function Mail()
    if not (GetInboxNumItems and GetInboxHeaderInfo and GetInboxItem and GetInboxItemLink) then return end
    local loaded,total=GetInboxNumItems()
    if not loaded or (total and loaded<total) then return end
    local list={}
    for i=1,loaded do
        local _,_,sender,_,_,_,_,attachments=GetInboxHeaderInfo(i)
        if not sender then return end
        if attachments then
            local found=0
            for slot=1,ATTACHMENTS_MAX_RECEIVE or 16 do
                local _,id,icon,count,quality=GetInboxItem(i,slot)
                if id then
                    local link=GetInboxItemLink(i,slot)
                    if not link then return end
                    list[#list+1]=Item(link,id,icon,count,quality)
                    found=found+1
                end
            end
            if type(attachments)=="number" and found<attachments then return end
        end
    end
    return list
end
local function Auctions()
    local list={}
    if C_AuctionHouse and C_AuctionHouse.GetNumOwnedAuctions and C_AuctionHouse.GetOwnedAuctionInfo then
        for i=1,C_AuctionHouse.GetNumOwnedAuctions() do
            local data=C_AuctionHouse.GetOwnedAuctionInfo(i)
            if not (data and data.itemKey and data.itemKey.itemID) then return end
            list[#list+1]=Item(data.itemLink,data.itemKey.itemID,nil,data.quantity)
        end
    elseif GetNumAuctionItems and GetAuctionItemInfo and GetAuctionItemLink then
        for i=1,GetNumAuctionItems("owner") do
            local link=GetAuctionItemLink("owner",i)
            if not link then return end
            local id=C_Item.GetItemInfoInstant(link)
            if not id then return end
            local _,icon,count,quality=GetAuctionItemInfo("owner",i)
            list[#list+1]=Item(link,id,icon,count,quality)
        end
    else return end
    return list
end
local function Currency()
    local api=C_CurrencyInfo
    if not (api and api.GetCurrencyListSize and api.GetCurrencyListInfo and api.GetCurrencyListLink) then return end
    local owner=inv.RememberMoney()
    if not owner then return end
    local record=BagkeeperDB.characters[owner]
    record.currencies=record.currencies or {}
    for i=1,api.GetCurrencyListSize() do
        local v=api.GetCurrencyListInfo(i)
        if v and not v.isHeader then
            local link=api.GetCurrencyListLink(i)
            local id=link and tonumber(link:match("currency:(%d+)"))
            if id then record.currencies[id]=v.quantity or 0 end
        end
    end
end
function inv.TrackLocations()
    local events=CreateFrame("Frame")
    local mailOpen,auctionOpen=false,false
    local types={PLAYER_ENTERING_WORLD="equipped",PLAYER_EQUIPMENT_CHANGED="equipped",MAIL_INBOX_UPDATE="mail",
        OWNED_AUCTIONS_UPDATED="auctions",AUCTION_OWNED_LIST_UPDATE="auctions"}
    local readers={equipped=Equipment,mail=Mail,auctions=Auctions}
    for e in pairs(types) do pcall(events.RegisterEvent,events,e) end
    for _,e in ipairs({"MAIL_SHOW","MAIL_CLOSED","AUCTION_HOUSE_SHOW","AUCTION_HOUSE_CLOSED","CURRENCY_DISPLAY_UPDATE"}) do pcall(events.RegisterEvent,events,e) end
    events:SetScript("OnEvent",function(_,e)
        if e=="PLAYER_ENTERING_WORLD" or e=="CURRENCY_DISPLAY_UPDATE" then Currency() end
        if e=="CURRENCY_DISPLAY_UPDATE" then return end
        if e=="MAIL_SHOW" then mailOpen=true;return end
        if e=="MAIL_CLOSED" then mailOpen=false;return end
        if e=="AUCTION_HOUSE_SHOW" then auctionOpen=true;return end
        if e=="AUCTION_HOUSE_CLOSED" then auctionOpen=false;return end
        local key=types[e]
        if (key=="mail" and not mailOpen) or (key=="auctions" and not auctionOpen) then return end
        local data=readers[key]()
        if data then
            local owner=inv.RememberMoney()
            if owner then BagkeeperDB.characters[owner][key]=data end
        end
    end)
end
