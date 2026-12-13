-- Blizzard_AchievementUI (Classic shared and Mainline) uses the catalog and
-- pending comparison from fake_final.lua, including its sorted category index.
local st,installed=...
local defs={}
local function records()
    return st.character and st.character.state().achievements or {}
end
local function comparison(a)
    local request=a.comparison
    if request and request.guid==UnitGUID(request.unit) then return a.comparisons[request.unit] end
end
function defs.GetAchievementCriteriaInfoByID(id,criterion)
    local row=records()[id]
    for index,c in ipairs(row and row.criteria or {}) do
        if (c.criteriaID or index)==criterion then return GetAchievementCriteriaInfo(id,index) end
    end
end
function defs.IsAchievementEligible(id)
    local row=records()[id]
    return row~=nil and row.eligible~=false
end
function defs.GetNextAchievement(id)
    local a=records()
    local nextID=a[id] and a[id].nextAchievementID
    if nextID and a[nextID] then return nextID,a[nextID].completed==true end
end
function defs.GetPreviousAchievement(id)
    local row=records()[id]
    return row and row.previousAchievementID
end
-- SharedXML LinkUtil.GetAchievementInfoFromHyperlink reads the sender's completion.
function defs.GetAchievementInfoFromHyperlink(link)
    local kind,id,_,done=strsplit(":",link)
    if kind and kind:match("|Hachievement") then return tonumber(id),done=="1" end
end
function defs.GetAchievementSearchSize()
    local a,n=records(),0
    if a.results then
        for id in pairs(a) do if type(id)=="number" then n=n+1 end end
    end
    return n
end
-- SetAchievementSearchString computes results synchronously.
defs.GetAchievementSearchProgress=defs.GetAchievementSearchSize

local function categories(flag)
    local result={}
    for _,cat in ipairs(records().categories or {}) do
        if cat[flag] then result[#result+1]=cat.id end
    end
    return result
end
function defs.GetGuildCategoryList() return categories("isGuild") end
function defs.GetStatisticsCategoryList() return categories("isStatistic") end
function defs.GetStatistic(id,index)
    if index then id=GetAchievementInfo(id,index) end
    local row=records()[id]
    if row and row.statistic~=nil then return tostring(row.statistic),row.skip==true,id end
end
function defs.GetComparisonStatistic(id)
    local rows=comparison(records())
    local row=rows and rows[id]
    if row and row.statistic~=nil then return tostring(row.statistic) end
end
local function totals(guild,inspect,category,recent)
    local a,total,done=records(),0,0
    local rows=a
    if inspect then rows=comparison(a) or {} end
    for id,row in pairs(a) do
        if type(id)=="number" and row.statistic==nil and (row.isGuild==true)==(guild==true)
            and (not category or row.categoryID==category) then
            total=total+1
            if rows[id] and rows[id].completed then
                done=done+1
                if recent then recent[done]=id end
            end
        end
    end
    if not recent then return total,done end
    local function date(row) return ((row.year or 0)*100+(row.month or 0))*100+(row.day or 0) end
    table.sort(recent,function(x,y)
        local first,second=date(rows[x]),date(rows[y])
        return first>second or first==second and x<y
    end)
    return unpack(recent)
end
function defs.GetNumCompletedAchievements(guild) return totals(guild) end
function defs.GetNumComparisonCompletedAchievements() return totals(false,true) end
function defs.GetLatestCompletedAchievements(guild) return totals(guild,false,nil,{}) end
function defs.GetLatestCompletedComparisonAchievements() return totals(false,true,nil,{}) end
function defs.GetComparisonCategoryNumAchievements(category)
    local _,done=totals(false,true,category)
    return done
end
function defs.GetCategoryAchievementPoints(category,includeChildren)
    local a,points,parent=records(),0,{}
    if includeChildren then
        for _,cat in ipairs(a.categories or {}) do parent[cat.id]=cat.parentID end
    end
    for id,row in pairs(a) do
        if type(id)=="number" and row.completed and row.statistic==nil then
            local current,seen=row.categoryID,{}
            while current and not seen[current] do
                if current==category then points=points+(row.points or 0) break end
                seen[current],current=true,parent[current]
            end
        end
    end
    return points
end

-- Forever AchievementUI checks standing and refreshes its tooltip after
-- RECEIVED_ACHIEVEMENT_MEMBER_LIST. A different fixture invalidates a request.
function defs.GetAchievementGuildRep(id)
    local row=records()[id]
    local level=row and row.guildRepLevel
    if not level or level==0 then return false,false,0 end
    local faction=C_Reputation.GetGuildFactionData()
    return true,(faction and faction.reaction or 0)>=level,level
end
local function members(id)
    local row=records()[id]
    return row and row.guildMembersLoaded and row.guildMembers or {}
end
function defs.GetGuildAchievementNumMembers(id) return #members(id) end
function defs.GetGuildAchievementMemberInfo(id,index) return members(id)[index] end
function defs.GetGuildAchievementMembers(id)
    local row=records()[id]
    if not row or not row.guildMembers or row.guildMembersLoaded then return end
    C_Timer.After(0,function()
        if records()[id]~=row or row.guildMembersLoaded then return end
        row.guildMembersLoaded=true
        if st.fireEvent then st.fireEvent("RECEIVED_ACHIEVEMENT_MEMBER_LIST",id) end
    end)
end
for path,fn in pairs(defs) do
    if st.generated[path] and (rawget(_G,path)==st.generated[path] or st.installedFrom[path]=="fake_defaults.lua") then
        _G[path]=fn
        st.generated[path],st.installedFrom[path]=nil,"fake_guildachievements.lua"
        installed[#installed+1]=path
    end
end
