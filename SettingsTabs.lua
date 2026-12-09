local _, inv = ...
local tabs = {"General","Display","Item icons","Auto-open","Categories","Search","Profiles","Account","Wallet","Transfers"}
local branches = {["Item icons"]="Item icons",["Auto-open"]="Open backpack automatically"}
local rowsPerPage = 16

-- Settings and contextual actions share their builders so both entry points save the same values.
local Node={}
Node.__index=Node
local function New(label,action,checked,title)
    return setmetatable({label=label,action=action,checked=checked,title=title,children={}},Node)
end
function Node:Add(child)
    table.insert(self.children,child)
    return child
end
function Node:CreateButton(label,action) return self:Add(New(label,action)) end
function Node:CreateTitle(label) return self:Add(New(label,nil,nil,true)) end
function Node:CreateCheckbox(label,checked,action) return self:Add(New(label,action,checked)) end
function Node:Find(label)
    for _,child in ipairs(self.children) do if child.label==label then return child end end
end
function inv.SettingsTabs(window,shell,general,button,paint)
    local view=inv.bags
    local current,path,page="General",{},1
    local nav,rows={},{}
    local panel=CreateFrame("Frame",nil,shell)
    panel:SetPoint("TOPLEFT",164,-52)
    panel:SetPoint("BOTTOMRIGHT",-18,48)
    local heading=panel:CreateFontString(nil,"OVERLAY","GameFontNormalLarge")
    heading:SetPoint("TOPLEFT",1,-3)
    heading:SetPoint("RIGHT",-83,0)
    heading:SetJustifyH("LEFT")
    local back=button(panel,"Back",65)
    back:SetPoint("TOPRIGHT",0,0)
    local prev=button(panel,"Previous",76)
    prev:SetPoint("BOTTOMLEFT",0,1)
    local nextButton=button(panel,"Next",64)
    nextButton:SetPoint("LEFT",prev,"RIGHT",6,0)
    local pageLabel=panel:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
    pageLabel:SetPoint("LEFT",nextButton,"RIGHT",12,0)
    local refresh
    local function Select(name)
        if not nav[name] then return end
        current,path,page=name,{},1
        refresh()
    end
    for i,name in ipairs(tabs) do
        local b=button(shell,name,131)
        b:SetPoint("TOPLEFT",15,-55-(i-1)*31)
        b:SetHeight(26)
        b:SetScript("OnClick",function() Select(name) end)
        nav[name]=b
    end
    for i=1,rowsPerPage do
        local row=button(panel,"",460,"row")
        row:SetHeight(27)
        row:SetPoint("TOPLEFT",0,-38-(i-1)*30)
        row.text:ClearAllPoints()
        row.text:SetPoint("LEFT",26,0)
        row.text:SetPoint("RIGHT",-23,0)
        row.text:SetJustifyH("LEFT")
        row.box=row:CreateTexture(nil,"ARTWORK")
        row.box:SetTexture("Interface\\Buttons\\UI-CheckBox-Up")
        row.box:SetSize(24,24); row.box:SetPoint("LEFT",1,0)
        row.check=row:CreateTexture(nil,"OVERLAY")
        row.check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
        row.check:SetSize(18,18)
        row.check:SetPoint("LEFT",4,0)
        row.mark=row:CreateFontString(nil,"OVERLAY","GameFontNormal")
        row.mark:SetPoint("RIGHT",-10,0)
        row:SetScript("OnClick",function()
            local entry=row.entry
            if not entry or entry.title then return end
            if #entry.children>0 then
                path[#path+1]=entry.label
                page=1
            elseif entry.action then entry.action() end
            refresh()
        end)
        rows[i]=row
    end
    local pages=1
    local function Page(delta)
        page=math.max(1,math.min(pages,page+delta)); refresh()
    end
    prev:SetScript("OnClick",function() Page(-1) end)
    nextButton:SetScript("OnClick",function() Page(1) end)
    panel:EnableMouseWheel(true)
    panel:SetScript("OnMouseWheel",function(_,delta) if delta~=0 then Page(delta>0 and -1 or 1) end end)
    back:SetScript("OnClick",function() table.remove(path);page=1;refresh() end)
    refresh=function()
        general:SetShown(current=="General")
        panel:SetShown(current~="General")
        for name,b in pairs(nav) do b.selected=name==current; paint(b,false) end
        if current=="General" then return end
        local node=New(current)
        inv.SettingsContent(current,node,view)
        if branches[current] then node=node:Find(branches[current]) or node
        elseif current=="Display" then
            for i=#node.children,1,-1 do
                local name=node.children[i].label
                if name==branches["Item icons"] or name==branches["Auto-open"] then table.remove(node.children,i) end
            end
        end
        for i,label in ipairs(path) do
            local child=node:Find(label)
            if not child then for j=#path,i,-1 do path[j]=nil end;break end
            node=child
        end
        if #node.children==0 then
            node:CreateTitle(current=="Transfers" and "Open your bags at a bank, merchant, mailbox or trade window." or "No entries yet.")
        end
        heading:SetText(#path>0 and table.concat(path,"  /  ") or current)
        back:SetShown(#path>0)
        pages=math.max(1,math.ceil(#node.children/rowsPerPage))
        page=math.min(page,pages)
        for i,row in ipairs(rows) do
            local child=node.children[(page-1)*rowsPerPage+i]
            row.entry=child
            row:SetShown(child~=nil)
            if child then
                row.text:SetText(child.label)
                row.selected=child.checked and not not child.checked() or false
                row.box:SetShown(child.checked~=nil)
                row.check:SetShown(row.selected)
                row.mark:SetText(#child.children>0 and ">" or "")
                row:SetEnabled(not child.title)
                paint(row,false)
            end
        end
        prev:SetShown(pages>1); nextButton:SetShown(pages>1); pageLabel:SetShown(pages>1)
        prev:SetEnabled(page>1); nextButton:SetEnabled(page<pages)
        pageLabel:SetText(page.." / "..pages)
    end
    function inv.OpenTab(name,source)
        view=source or inv.bags
        if name then Select(name) end
        window:Show(); window:Raise(); refresh()
    end
    function inv.RefreshSettings() if window:IsShown() then refresh() end end
    window.tabs,window.tabRows,window.tabNext,window.tabBack=nav,rows,nextButton,back
    refresh()
    return refresh
end
