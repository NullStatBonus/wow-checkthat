-- Blizzard_RestrictedAddOnEnvironment/SecureGroupHeaders.lua. Layout only.
-- Never execute initialConfigFunction or refreshUnitChange snippets.
local st,installed,era=...
local function bind(path,fn)
    if st.generated[path] and _G[path]==st.generated[path] then
        _G[path]=fn
        st.generated[path],st.installedFrom[path]=nil,"fake_headercontrols.lua"
        installed[#installed+1]=path
    end
end

local function child(f,key,suffix,kind,template)
    local b=f:GetAttribute(key)
    if not b then
        local name=f:GetName()
        b=CreateFrame(kind or "Button",name and name..suffix,f,template)
        local old=f:GetAttribute("_ignore")
        f:SetAttribute("_ignore","attributeChanges")
        f:SetAttribute(key,b)
        if key:match("^child") then f:SetAttribute("frameref-"..key,GetFrameHandle(b)) end
        f:SetAttribute("_ignore",old)
    end
    b:ClearAllPoints()
    return b
end
local function hideExtra(f,i,group)
    while f:GetAttribute("child"..i) do
        local b=f:GetAttribute("child"..i)
        b:Hide()
        if group then
            b:ClearAllPoints()
            b:SetAttribute("unit",nil)
        end
        i=i+1
    end
end

local function opposite(point)
    point=point:upper()
    local x=point:find("LEFT") and 1 or point:find("RIGHT") and -1 or 0
    local y=point:find("BOTTOM") and 1 or point:find("TOP") and -1 or 0
    if x==0 and y==0 then return "CENTER",0,0 end
    return (y==0 and "" or y==1 and "TOP" or "BOTTOM")..(x==0 and "" or x==1 and "RIGHT" or "LEFT"),x,y
end
local function layout(f,rows)
    local function attr(k) return f:GetAttribute(k) end
    local start=attr("startingIndex") or 1
    local n=math.max(0,#rows-start+1)
    local per=math.min(attr("unitsPerColumn") or n,n)
    local cols=per>0 and math.min(math.ceil(n/per),attr("maxColumns") or 1) or 1
    n=math.min(n,per*cols)
    local point,column=attr("point") or "TOP",attr("columnAnchorPoint") or "LEFT"
    local relative,x,y=opposite(point)
    local across,cx,cy=opposite(column)
    local dx,dy,gap=attr("xOffset") or 0,attr("yOffset") or 0,attr("columnSpacing") or 0
    for i=1,math.max(n,1) do
        local new=not attr("child"..i)
        local b=child(f,"child"..i,"UnitButton"..i,attr("templateType"),attr("template"))
        f[i]=b
        if new and not era and attr("auraContainerTemplate") then
            b.AuraContainer=CreateFrame("AuraContainer",nil,b,attr("auraContainerTemplate"))
        end
        if i<=n then
            if i==1 then
                b:SetPoint(point,f,point,0,0)
                if cols>1 then b:SetPoint(column,f,column,0,0) end
            elseif (i-1)%per==0 then
                b:SetPoint(column,f[i-per],across,cx*gap,cy*gap)
            else
                b:SetPoint(point,f[i-1],relative,math.abs(x)*dx,math.abs(y)*dy)
            end
            local index=start+i-1
            if attr("sortDir")=="DESC" then index=#rows-index+1 end
            b:SetAttribute("unit",rows[index] and rows[index].unit)
            if not b:GetAttribute("statehidden") then b:Show() end
        end
    end
    hideExtra(f,n+1,true)
    local function span(size,axis,offset,cross,minimum)
        if n==0 then return math.max(.1,minimum or size*math.abs(axis)) end
        size=size+(per-1)*(math.abs(axis)*size+axis*offset)
        return size+(cols-1)*math.abs(cross)*(size+gap)
    end
    f:SetSize(span(f[1]:GetWidth(),x,dx,cx,attr("minWidth")),span(f[1]:GetHeight(),y,dy,cy,attr("minHeight")))
end

local function tokens(list)
    local t,i={},0
    for k in tostring(list or ""):gmatch("[^,]+") do -- strsplit takes a number too
        i=i+1
        t[tonumber(k) or k:match("^%s*(.-)%s*$")]=i
    end
    return t
end
local function member(raid,i)
    if raid then
        local name,_,group,_,_,class,_,_,_,role,_,assigned=GetRaidRosterInfo(i)
        return "raid"..i,name,group,class,role,assigned
    end
    local u=i==0 and "player" or "party"..i
    if not UnitExists(u) then return u end
    local name,realm=UnitName(u)
    if name and realm and realm~="" then name=name.."-"..realm end
    local role=GetPartyAssignment("MAINTANK",u) and "MAINTANK" or GetPartyAssignment("MAINASSIST",u) and "MAINASSIST"
    return u,name,1,select(2,UnitClass(u)),role,UnitGroupRolesAssigned(u)
end
local function groupUpdate(f,pet)
    local function attr(k) return f:GetAttribute(k) end
    local raid=IsInRaid() and attr("showRaid")
    local party=IsInGroup() and attr("showParty")
    local rows={}
    if not (raid or party or attr("showSolo")) then return layout(f,rows) end
    local start=raid and 1 or (not party or attr("showPlayer")) and 0 or 1
    local groups,roles=attr("groupFilter"),not pet and attr("roleFilter")
    local names=not (groups or roles) and attr("nameList")
    if not (names or groups or roles) then groups="1,2,3,4,5,6,7,8" end
    local allowed=tokens(names or groups)
    for key in pairs(tokens(roles)) do allowed[key]=true end
    local order,method=tokens(attr("groupingOrder")),attr("sortMethod")
    for i=start,raid and GetNumGroupMembers() or GetNumSubgroupMembers() do
        local u,name,group,class,role,assigned=member(raid,i)
        if pet then
            local p=raid and "raidpet"..i or i==0 and "pet" or "partypet"..i
            if attr("filterOnPet") then name=UnitName(p) end
            if not UnitExists(p) then name=nil end
            if not attr("useOwnerUnit") then u=p end
            assigned=nil
        end
        local rank,match
        if names then
            match=allowed[name]
            if not pet and method=="NAMELIST" then rank=match end
        else
            local roleMatch=allowed[role] or allowed[assigned]
            if attr("strictFiltering") then
                match=(not groups or allowed[group] and allowed[class]) and (not roles or roleMatch)
            else
                match=allowed[group] or allowed[class] or roleMatch
            end
            rank=order[({GROUP=group,CLASS=class,ROLE=role,ASSIGNEDROLE=assigned})[attr("groupBy")]]
        end
        if name and match then
            rows[#rows+1]={unit=u,key=method=="NAME" and name or i,rank=rank or math.huge}
        end
    end
    table.sort(rows,function(a,b)
        if a.rank~=b.rank then return a.rank<b.rank end
        return a.key<b.key
    end)
    layout(f,rows)
end
for _,pet in ipairs({false,true}) do
    local prefix=pet and "SecureGroupPetHeader_" or "SecureGroupHeader_"
    bind(prefix.."OnLoad",function(f)
        f:RegisterEvent("GROUP_ROSTER_UPDATE")
        f:RegisterEvent("UNIT_NAME_UPDATE")
        if pet then f:RegisterEvent("UNIT_PET") end
    end)
    bind(prefix.."OnEvent",function(f,event)
        if (event=="GROUP_ROSTER_UPDATE" or event=="UNIT_NAME_UPDATE" or pet and event=="UNIT_PET") and f:IsVisible() then
            groupUpdate(f,pet)
        end
    end)
    bind(prefix.."OnAttributeChanged",function(f,k)
        if k~="_ignore" and not f:GetAttribute("_ignore") and f:IsVisible() then groupUpdate(f,pet) end
    end)
    bind(prefix.."Update",function(f) groupUpdate(f,pet) end)
end

if not era then return end
local function unit(f) return SecureButton_GetUnit(f) or "player" end
local function register(f)
    if f:IsVisible() then f:RegisterUnitEvent("UNIT_AURA",unit(f))
    else f:UnregisterEvent("UNIT_AURA") end
end
local function templateInfo(t)
    if not t then return end
    local template,kind=t:match("^%s*([^,]-)%s*,%s*(%w+)%s*$")
    return template or t:match("^%s*([^,%s]+)"),kind
end
local function auraUpdate(f)
    local function attr(k) return f:GetAttribute(k) end
    local function num(k) return tonumber(attr(k)) or 0 end
    local rows,buttons,filters={},{},{}
    local base=attr("filter")
    for group in (attr("groupBy") or base or "HELPFUL"):gmatch("[^,]+") do
        local filter=attr("groupBy") and base and base.."|"..group or group
        filters[#filters+1]=filter:upper():gsub("RAID",""):gsub("|+","|"):gsub("^|",""):gsub("|$","")
    end
    local include=num("includeWeapons")
    if include<0 then include=#filters+include+1 end
    local position
    local method=tostring(attr("sortMethod")):upper()
    local u=unit(f)
    for group,filter in ipairs(filters) do
        if group==include then position=#rows+1 end
        for index,a in ipairs(C_UnitAuras.GetUnitAuras(u,filter,tonumber(attr("maxAuraCount")))) do
            local key=index
            if method=="NAME" then key=a.name
            elseif method=="TIME" or method=="EXPIRES" then
                key=a.expirationTime~=0 and a.expirationTime or math.huge
            end
            rows[#rows+1]={group=group,filter=filter,index=index,key=key,own=a.caster=="player"}
        end
    end
    local own,reverse=num("separateOwn"),attr("sortDirection")=="-"
    table.sort(rows,function(a,b)
        if a.group~=b.group then return a.group<b.group end
        if own~=0 and a.own~=b.own then return a.own==(own>0) end
        if reverse then return a.key>b.key end
        return a.key<b.key
    end)
    local template,kind=templateInfo(attr("template"))
    if template then
        for i,row in ipairs(rows) do
            local b=child(f,"child"..i,"AuraButton"..i,kind,template)
            b:SetID(row.index)
            b:SetAttribute("index",row.index)
            b:SetAttribute("filter",row.filter)
            buttons[i]=b
        end
    end
    hideExtra(f,#buttons+1)
    if include~=0 then
        local main,_,_,_,off=GetWeaponEnchantInfo()
        local enchanted={main,off}
        local t,k=templateInfo(attr("weaponTemplate"))
        for i=2,1,-1 do
            local key="tempEnchant"..i
            if enchanted[i] and (attr(key) or t) then
                local b=child(f,key,"TempEnchant"..i,k,t)
                local slot=GetInventorySlotInfo(i==1 and "MainHandSlot" or "SecondaryHandSlot")
                b:SetAttribute("target-slot",slot)
                b:SetID(slot)
                table.insert(buttons,position or #buttons+1,b)
            elseif attr(key) then attr(key):Hide() end
        end
    end
    local point,wrap,max=attr("point") or "TOPRIGHT",num("wrapAfter"),num("maxWraps")
    local left,right,top,bottom=math.huge,-math.huge,-math.huge,math.huge
    for i,b in ipairs(buttons) do
        if wrap>0 and max>0 and i>wrap*max then b:Hide()
        else
            local col,row=i-1,0
            if wrap>0 then col,row=col%wrap,math.floor(col/wrap) end
            b:SetPoint(point,f,point,col*num("xOffset")+row*num("wrapXOffset"),col*num("yOffset")+row*num("wrapYOffset"))
            b:Show()
            left,right=math.min(left,b:GetLeft() or left),math.max(right,b:GetRight() or right)
            top,bottom=math.max(top,b:GetTop() or top),math.min(bottom,b:GetBottom() or bottom)
        end
    end
    f:SetSize(math.max(num("minWidth"),right-left),math.max(num("minHeight"),top-bottom))
end
bind("SecureAuraHeader_GetUnit",unit)
bind("SecureAuraHeader_UpdateEventRegistrations",register)
bind("SecureAuraHeader_Update",auraUpdate)
-- The client retains this empty compatibility hook. Do not give it modeled credit.
if st.generated.SecureAuraHeader_OnLoad then
    bind("SecureAuraHeader_OnLoad",function() end)
    st.clientHooks=st.clientHooks or {}
    st.clientHooks.SecureAuraHeader_OnLoad=true
end
bind("SecureAuraHeader_OnShow",function(f) register(f) auraUpdate(f) end)
bind("SecureAuraHeader_OnHide",register)
bind("SecureAuraHeader_OnEvent",function(f,event)
    if event=="UNIT_AURA" and f:IsVisible() then auraUpdate(f) end
end)
bind("SecureAuraHeader_OnAttributeChanged",function(f,k)
    if k=="_ignore" or f:GetAttribute("_ignore") then return end
    if k=="unit" or k=="unitsuffix" then register(f) end
    if f:IsVisible() then auraUpdate(f) end
end)
bind("SecureAuraHeader_OnUpdate",function(f)
    local main,_,_,_,off=GetWeaponEnchantInfo()
    if main~=f:GetAttribute("_mainEnchanted") then f:SetAttribute("_mainEnchanted",main) end
    if off~=f:GetAttribute("_secondaryEnchanted") then f:SetAttribute("_secondaryEnchanted",off) end
end)
