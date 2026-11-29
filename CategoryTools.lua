local _, inv = ...
local basic = {default_questitem="quest", default_consumable="consumable",default_tradegoods="trade",
    default_recipe="recipe",default_container="container",default_projectile="ammo",default_key="key",
    default_miscellaneous="misc",default_other="misc",default_junk="junk",default_auto_recents="recent"}
local presets = {
    default_hearthstone={"Hearthstones","hearthstone"},default_weapon={"Weapons","weapon"},
    default_armor={"Armor","armor"},default_reagent={"Crafting reagents","reagent"},
    default_spell_reagent={"Spell reagents","#spell reagent"},default_keyring={"Keyring","keyring"},
    default_quiver={"Quivers","type:quiver"},default_auto_equipment_sets={"Equipment sets","set"},
    default_gem={"Gems","#gem"},default_potion={"Potions","#potion"},default_food={"Food","#food"},
}
local function AddRule(rules,name,query)
    for _,r in ipairs(rules) do if r.name==name and r.query==query then return "custom:"..name end end
    local label=name
    local used={}
    for _,r in ipairs(rules) do used[r.name]=true end
    local i=1
    while used[label] do i=i+1; label=name:sub(1,40).." ("..i..")" end
    rules[#rules+1]={name=label,query=query}
    return "custom:"..label
end
local function Import(data)
    assert(type(data)=="table" and type(data.categories)=="table" and (data.kind=="categories" or data.version==1 or data.version==2))
    local db=BagkeeperDB
    local f,rules,manual=inv.FeatureSettings(db.features),CopyTable(db.customCategories),CopyTable(db.manualCategories)
    local map, rank = CopyTable(basic),{}
    for _,c in ipairs(data.categories) do
        assert(type(c.name)=="string" and #c.name>0 and #c.name<=48 and type(c.search)=="string" and #c.search<=255)
        map[c.source or c.name]=AddRule(rules,c.name,c.search)
    end
    local function Resolve(source)
        local p=presets[source]
        if not map[source] and p then map[source]=AddRule(rules,p[1],p[2]) end
        return map[source]
    end
    for _,m in ipairs(data.modifications or data.categories) do
        local key=Resolve(m.source or m.name)
        if key then
            for _,id in ipairs(m.items or {}) do
                assert(type(id)=="number" and id>0 and id==math.floor(id))
                manual[id]=key
            end
            if m.color then assert(type(m.color)=="string" and m.color:match("^%x%x%x%x%x%x$")); f.colors[key]=m.color end
            if m.group then assert(type(m.group)=="string"); f.splits[key]=m.group end
            if m.priority then assert(type(m.priority)=="number"); rank[key]=m.priority end
            for _,location in ipairs(m.hideIn or {}) do
                if location=="backpack" then f.hiddenBags[key]=true end
                if location=="character_bank" then f.hiddenBank[key]=true end
            end
        end
    end
    local section,divider,order=nil,false,{}
    for _,source in ipairs(data.order or {}) do
        assert(type(source)=="string")
        if source=="__end" then section=nil
        elseif source=="----" then divider=true
        elseif source:sub(1,1)=="_" then
            local details=data.sections and data.sections[source:sub(2)]
            section=details and details.name or source:sub(2)
            assert(type(section)=="string" and section~="" and #section<=64)
            if not tContains(f.sections,section) then table.insert(f.sections,section) end
        else
            local key=Resolve(source)
            if key then
                if key=="recent" then f.recent=true end
                f.membership[key]=section
                if divider then f.breaks[key]=true; divider=false end
                if not tContains(order,key) then order[#order+1]=key end
            end
        end
    end
    for _,source in ipairs(data.hidden or {}) do
        local key=Resolve(source)
        if key then f.hiddenBank[key]=true; f.hiddenBags[key]=true end
    end
    for _,key in ipairs(f.categoryOrder) do if not tContains(order,key) then order[#order+1]=key end end
    f.categoryOrder=order
    local stable={}
    for i,r in ipairs(rules) do stable[r]=i end
    table.sort(rules,function(a,b)
        local x,y=rank["custom:"..a.name] or 0,rank["custom:"..b.name] or 0
        return x>y or (x==y and stable[a]<stable[b])
    end)
    db.customCategories,db.manualCategories,db.features=rules,manual,f
    inv.features=f
end
inv.ImportCategories=Import
function inv.ExportCategories()
    local db,f=BagkeeperDB,inv.features
    local data={addon="Baganator",version=3,kind="categories",categories={},sections={},order={},modifications={}}
    local map,keys={},{}
    for source,key in pairs(basic) do map[key]=source end
    map.misc="default_other"
    local function Include(key) if not tContains(keys,key) then keys[#keys+1]=key end end
    for _,key in ipairs(f.categoryOrder) do Include(key) end
    for i,r in ipairs(db.customCategories) do
        local key="custom:"..r.name
        map[key]=tostring(i); Include(key)
        data.categories[i]={name=r.name,search=r.query,source=map[key]}
    end
    if f.recent then Include("recent") end
    for _,c in ipairs(inv.catalog) do Include(c.key) end
    local items={}
    for id,key in pairs(db.manualCategories) do items[key]=items[key] or {}; table.insert(items[key],id) end
    local function Emit(section)
        for _,key in ipairs(keys) do
            local ref=map[key]
            if ref and f.membership[key]==section then
                if f.breaks[key] then table.insert(data.order,"----") end
                table.insert(data.order,ref)
                local hidden={}
                if f.hiddenBags[key] then hidden[#hidden+1]="backpack" end
                if f.hiddenBank[key] then hidden[#hidden+1]="character_bank" end
                data.modifications[#data.modifications+1]={source=ref,items=items[key],color=f.colors[key],group=f.splits[key],
                    priority=tonumber(ref) and (#data.categories-tonumber(ref)) or nil,hideIn=hidden}
            end
        end
    end
    for i,name in ipairs(f.sections) do
        local index=tostring(i)
        data.sections[index]={name=name}
        table.insert(data.order,"_"..index); Emit(name); table.insert(data.order,"__end")
    end
    Emit(nil)
    table.insert(data.order,"default_special_empty")
    return data
end

local builder
function inv.BuildSearch(initial,save)
    if not builder then
        builder=inv.Window("BagkeeperSearchBuilder","Build search",500,144)
        local holder=CreateFrame("Frame",nil,builder)
        holder:SetPoint("TOPLEFT",14,-45); holder:SetPoint("TOPRIGHT",-14,-45); holder:SetHeight(34)
        if Syndicator and Syndicator.Search and Syndicator.Search.GetSearchBuilderScrollable then
            builder.input=Syndicator.Search.GetSearchBuilderScrollable(holder,function() end)
        else
            builder.input=inv.Input(holder,315)
            builder.input:SetPoint("LEFT",6,0)
            local insert=inv.Button(holder,"Add term",102,function(anchor)
                MenuUtil.CreateContextMenu(anchor,function(_,menu)
                    local text=builder.input:GetText()
                    for _,term in ipairs({"bound","new","junk","set","upgrade","weapon","armor","reagent","empty","count>=2","quality:rare"}) do
                        local sub=menu:CreateButton(term)
                        for _,op in ipairs({"AND","OR","EXCLUDE"}) do
                            sub:CreateButton(op,function()
                                local word=(op=="EXCLUDE" and "!" or "")..term
                                builder.input:SetText(text=="" and word or "("..text..")"..(op=="OR" and " | " or " & ")..word)
                            end)
                        end
                    end
                end)
            end)
            insert:SetPoint("RIGHT",-5,0)
        end
        local button=inv.Button(builder,"Apply",90,function()
            local value=builder.input:GetText() or ""
            if #value<=255 and builder.save(value)~=false then builder:Hide() end
        end)
        button:SetPoint("BOTTOMRIGHT",-18,15)
    end
    builder.save=save
    builder:Show()
    builder.input:SetText(initial or "")
    builder:Raise()
end
function inv.CategoryTools(menu,refresh)
    local pre=menu:CreateButton("Add preset category")
    for source,p in pairs(presets) do
        pre:CreateButton(p[1],function() AddRule(BagkeeperDB.customCategories,p[1],p[2]); refresh() end)
    end
    local codec=C_EncodingUtil
    if not (codec and codec.CompressString and codec.DecompressString and codec.SerializeCBOR and codec.DeserializeCBOR) then return end
    menu:CreateButton("Import Baganator categories…",function()
        inv.Prompt("Paste BGR!1! category code","",function(code)
            local ok=pcall(function()
                assert(code:sub(1,6)=="BGR!1!")
                local raw=codec.DecompressString(codec.DecodeBase64(code:sub(7)))
                assert(type(raw)=="string" and #raw<=1024*1024)
                Import(codec.DeserializeCBOR(raw))
            end)
            if not ok then print("Bagkeeper: invalid or unsupported category data."); return false end
            refresh()
        end,65536)
    end)
    menu:CreateButton("Export Baganator categories…",function()
        local code="BGR!1!"..codec.EncodeBase64(codec.CompressString(codec.SerializeCBOR(inv.ExportCategories())))
        inv.Prompt("Copy category code",code,function() end,#code)
    end)
end
