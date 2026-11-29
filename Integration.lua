local _, inv = ...
local api=Bagkeeper.API
local groups, listeners, sets = {},{},{}
local function ActivePad()
    return InputUtil and InputUtil.IsGamepadUIEnabled and InputUtil.IsGamepadUIEnabled()
        and SmartNavigation and SMART_NAV_INPUT_DIRECTION
end
function inv.AttachNavigation(view)
    if not view.bkPadHook then
        view.bkPadHook=true
        view.frame:HookScript("OnShow",function(f)
            if ActivePad() and GamepadMode and GamepadMode.FrameControlsManager then
                GamepadMode.FrameControlsManager:FrameShown(f,false,true)
            end
        end)
        view.frame:HookScript("OnHide",function(f)
            if ActivePad() and GamepadMode and GamepadMode.FrameControlsManager then GamepadMode.FrameControlsManager:FrameHidden(f) end
        end)
    end
    if not ActivePad() or not SmartNavigation_AddBidirectionalJumpNavigationOverride then return end
    local rows,heights={},{}
    for b in pairs(view.shown) do
        local _,_,_,x,y=b:GetPoint()
        if x and y then
            if not rows[y] then rows[y]={}; heights[#heights+1]=y end
            rows[y][#rows[y]+1]={x=x,b=b}
            SmartNavigation_ClearJumpNavigationOverrides(b)
            SmartNavigation_MarkFrameFocusable(b)
        end
    end
    table.sort(heights,function(a,b)return a>b end)
    local previous
    for _,y in ipairs(heights) do
        local row=rows[y]
        table.sort(row,function(a,b)return a.x<b.x end)
        for i,item in ipairs(row) do
            if i>1 then SmartNavigation_AddBidirectionalJumpNavigationOverride(row[i-1].b,SMART_NAV_INPUT_DIRECTION.RIGHT,item.b) end
            if previous then
                local nearest=previous[1]
                for _,other in ipairs(previous) do if math.abs(other.x-item.x)<math.abs(nearest.x-item.x) then nearest=other end end
                SmartNavigation_AddBidirectionalJumpNavigationOverride(item.b,SMART_NAV_INPUT_DIRECTION.UP,nearest.b)
            end
        end
        previous=row
    end
    if heights[1] then SmartNavigation:SetTargetButtonForFrame(view.frame,rows[heights[1]][1].b) end
end

function api.RegisterItemSetSource(name,callback)
    assert(type(name)=="string" and type(callback)=="function")
    sets[name]=callback
    api.RequestRefresh()
end
function inv.SetName(entry)
    if not entry.info then return end
    for _,callback in pairs(sets) do
        local ok,value=pcall(callback,entry)
        if ok and type(value)=="string" and value~="" then return value end
    end
    if entry.live and C_Container.GetContainerItemEquipmentSetInfo then
        local ok,member,name=pcall(C_Container.GetContainerItemEquipmentSetInfo,entry.bag,entry.slot)
        if ok and not (issecretvalue and issecretvalue(member)) and member and type(name)=="string" then return name end
    end
end
api.Skins={}
function api.Skins.GetCurrentSkin() return BagkeeperDB and BagkeeperDB.theme end
function api.Skins.RegisterListener(callback)
    assert(type(callback)=="function")
    table.insert(listeners,callback)
    for _,view in ipairs({inv.bags,inv.bank}) do callback(view.frame,api.Skins.GetCurrentSkin()) end
end
function inv.SkinChanged(frame)
    for _,fn in ipairs(listeners) do pcall(fn,frame,api.Skins.GetCurrentSkin()) end
end
function api.RegisterRegion(id,view,position,frame)
    assert(type(id)=="string" and (view=="backpack" or view=="bank") and (position=="bottom_left" or position=="bottom_right") and frame)
    groups[view]=groups[view] or {}
    local old=groups[view][id]
    if old and old.frame~=frame then old.frame:Hide() end
    groups[view][id]={frame=frame,position=position}
    api.RequestRefresh()
end
function inv.PlaceRegions(view)
    local group=groups[view==inv.bank and "bank" or "backpack"]
    if not group then return end
    local ids={}
    for id in pairs(group) do ids[#ids+1]=id end
    table.sort(ids)
    local last={}
    for _,id in ipairs(ids) do
        local item=group[id]
        local r,pos=item.frame,item.position
        local left=pos=="bottom_left"
        r:SetParent(view.frame); r:ClearAllPoints()
        if last[pos] then r:SetPoint(left and "LEFT" or "RIGHT",last[pos],left and "RIGHT" or "LEFT",left and 4 or -4,0)
        else r:SetPoint(left and "TOPLEFT" or "TOPRIGHT",view.frame,left and "BOTTOMLEFT" or "BOTTOMRIGHT",0,0) end
        r:Show(); last[pos]=r
    end
end
function api.GetInventoryInfo(item)
    if not BagkeeperDB then return {} end
    local id=tonumber(item) or C_Item.GetItemInfoInstant(item)
    local result={}
    for _,src in ipairs(inv.Sources(BagkeeperDB)) do
        local count=0
        for _,list in ipairs(src.lists) do
            for _,v in pairs(list) do
                if type(v)=="table" and v.itemID==id then count=count+(v.count or v.itemCount or 1) end
            end
        end
        if count>0 then
            result[src.owner]=result[src.owner] or {}
            result[src.owner][src.location]=count
        end
    end
    return result
end
local masque
function inv.MasqueButton(button)
    if not inv.features.masque and not button.bkMasque then return end
    if not masque and LibStub then
        local lib=LibStub("Masque",true)
        if lib then masque=lib:Group("Bagkeeper") end
    end
    if not masque then return end
    if inv.features.masque and not button.bkMasque then
        masque:AddButton(button,{Icon=button.bagkeeperIcon,Count=button.Count},"Item")
        button.bkMasque=true
    elseif not inv.features.masque and button.bkMasque then
        masque:RemoveButton(button)
        button.bkMasque=nil
    end
end
