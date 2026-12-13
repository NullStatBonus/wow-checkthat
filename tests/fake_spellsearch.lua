-- Blizzard_SpellSearch/{Util,Filter,NameFilter,TextFilter,ActionBarFilter} in both clients.
local st,installed,era=...
local u=rawget(_G,"SpellSearchUtil")
if not u or not rawget(_G,"BaseSpellSearchFilterMixin") then return end
local source,match=u.SourceType,u.MatchType
local action,status,item=ActionButtonUtil,ActionButtonUtil.ActionBarActionStatus,Enum.SpellBookItemType
local util,base,name,text,bar={},{},{},{},{}
function util.DoStringsMatch(a,b)
    if not a or not b then return not a and not b end
    return strcmputf8i(a,b)==0
end
function util.DoesStringContain(s,query) return strfind(s:lower(),query:lower(),1,true) end
function util.GetTooltipForActionBarStatus(value) return u.ActionBarStatusTooltips[value] end
function util.GetActionbarStatusForSpell(id) return action.GetActionBarStatusForSpell(id,true,false) end
function util.GetActionbarStatusForSpellBookItem(index,bank)
    local info=C_SpellBook.GetSpellBookItemInfo(index,bank)
    return info and u.GetActionbarStatusForSpellBookItemInfo(info) or nil
end
function util.GetActionbarStatusForSpellBookItemInfo(info)
    if info.isPassive or info.isOffSpec or info.itemType==item.FutureSpell then return status.NotMissing end
    if info.itemType==item.Spell then
        if not C_Spell.IsAutoAttackSpell(info.spellID) and not C_Spell.IsRangedAutoAttackSpell(info.spellID) then
            return u.GetActionbarStatusForSpell(info.actionID)
        end
    elseif info.itemType==item.PetAction then return action.GetActionBarStatusForPetAction(info.actionID)
    elseif info.itemType==item.Flyout then return action.GetActionBarStatusForFlyout(info.actionID) end
    return status.NotMissing
end
function util.GetActionBarStatusForTraitNode(node,id)
    local ranks=node and node.entryIDsWithCommittedRanks
    if not ranks or #ranks==0 then return status.NotMissing end
    return u.GetActionbarStatusForSpell(id)
end
function util.GetActionBarStatusForTraitNodeEntry(entry,node,id)
    local ranks=node and node.entryIDsWithCommittedRanks
    if not ranks or not tContains(ranks,entry) then return status.NotMissing end
    return u.GetActionbarStatusForSpell(id)
end
function util.IsActionBarMatchType(value)
    return value==match.NotOnActionBar or value==match.OnInactiveBonusBar or value==match.OnDisabledActionBar
end

function base:Init(controller,enabled)
    self.searchController,self.enabled,self.reverseDefaultMatchTypeSort=controller,enabled,false
end
function base:SetEnabled(enabled)
    self.enabled=enabled
    if not enabled and self.isActive then self:ClearSearchResults() end
end
function base:GetIsEnabled() return self.enabled end
function base:GetIsActive() return self.isActive end
function base:GetIsActiveAndEnabled() return self:GetIsActive() and self:GetIsEnabled() end
function base:SetSearchParams()
    if not self:GetIsEnabled() then return end
    self.isActive=true
    self:UpdateSearchResults()
end
function base:ClearSearchResults()
    self.resultsBySourceType,self.isActive={},false
end
function base:UpdateSearchResults()
    if not self:GetIsActiveAndEnabled() then return end
    self.matchesBySourceType,self.resultsBySourceType={},{}
    self:InternalSearchTraits()
    self:InternalSearchPvPTalents()
    self:InternalSearchSpellBookItems()
end
function base:GetSearchSourceByType(kind) return self.searchController:GetSearchSourceByType(kind) end
function base:GetAllSourceDataEntriesByType(kind)
    local provider=self:GetSearchSourceByType(kind)
    return provider and provider:GetAllSourceDataEntries() or nil
end
function base:InternalSearchTraits()
    local rows=self:GetAllSourceDataEntriesByType(source.Trait)
    local result=rows and {} or nil
    for _,node in pairs(rows or {}) do result[node.ID]=self:DerivedGetMatchTypeForTraitNode(node) end
    self.resultsBySourceType[source.Trait]=result
end
function base:InternalSearchPvPTalents()
    local rows=self:GetAllSourceDataEntriesByType(source.PvPTalent)
    local result=rows and {} or nil
    if rows then
        local selected=C_SpecializationInfo.GetAllSelectedPvpTalentIDs()
        for id,info in pairs(rows) do result[id]=self:DerivedGetMatchTypeForPvPTalent(id,info,selected) end
    end
    self.resultsBySourceType[source.PvPTalent]=result
end
local function bookResult(self,row)
    local result=self:DerivedGetMatchTypeForSpellBookItem(row)
    result.spellBookItemInfo=row.spellBookItemInfo
    return result
end
function base:InternalSearchSpellBookItems()
    local rows=self:GetAllSourceDataEntriesByType(source.SpellBookItem)
    local result=rows and {} or nil
    for _,row in ipairs(rows or {}) do
        local bank=row.spellBank
        result[bank]=result[bank] or {}
        result[bank][row.slotIndex]=bookResult(self,row)
    end
    self.resultsBySourceType[source.SpellBookItem]=result
end
function base:GetMatchTypeForSourceTypeEntry(kind,...)
    if not self:GetIsActiveAndEnabled() or not self:GetSearchSourceByType(kind) then return nil end
    if kind==source.Trait then return self:InternalGetMatchTypeForTrait(...)
    elseif kind==source.PvPTalent then return self:InternalGetMatchTypeForPvPTalent(...)
    elseif kind==source.SpellBookItem then return self:InternalGetMatchTypeForSpellBookItem(...) end
    return nil
end
function base:InternalGetMatchTypeForTrait(id,entry)
    if not id then return nil end
    local cache=self.resultsBySourceType[source.Trait] or {}
    if not cache[id] then
        local provider=self:GetSearchSourceByType(source.Trait)
        local node=provider and provider:GetSourceDataEntry(id)
        if not node then return nil end
        cache[id]=self:DerivedGetMatchTypeForTraitNode(node)
        self.resultsBySourceType[source.Trait]=cache
    end
    if entry then return cache[id].entryResults[entry].matchType or nil end
    return cache[id].matchType or nil
end
function base:InternalGetMatchTypeForPvPTalent(id,info)
    if not id then return nil end
    local cache=self.resultsBySourceType[source.PvPTalent] or {}
    if not cache[id] then
        if not info then
            local provider=self:GetSearchSourceByType(source.PvPTalent)
            info=provider and provider:GetSourceDataEntry(id)
        end
        if not info then return nil end
        -- The client wraps the first return on lazy lookup, unlike bulk enumeration.
        local value,title=self:DerivedGetMatchTypeForPvPTalent(id,info)
        cache[id]={matchType=value,name=title}
        self.resultsBySourceType[source.PvPTalent]=cache
    end
    return cache[id].matchType or nil
end
function base:InternalGetMatchTypeForSpellBookItem(index,bank)
    if not index or not bank then return nil end
    local cache=self.resultsBySourceType[source.SpellBookItem] or {}
    local slots=cache[bank] or {}
    if not slots[index] then
        local provider=self:GetSearchSourceByType(source.SpellBookItem)
        local row=provider and provider:GetSourceDataEntry(index,bank)
        if row then
            -- Both clients reference this undeclared global on a newly discovered slot (Filter.lua:265).
            cachedMatchesBySpellBank[index]=bookResult(self,row)
            cache[bank]=slots
            self.resultsBySourceType[source.SpellBookItem]=cache
        end
    end
    return slots[index] and slots[index].matchType or nil
end
function base:GetDefaultResultSorter()
    local reverse=self.reverseDefaultMatchTypeSort
    return function(a,b)
        local x,y=a.matchType or -10,b.matchType or -10
        if x~=y then
            if reverse then return x<y end
            return x>y
        end
        local cmp=strcmputf8i(a.name,b.name)
        if cmp~=0 then return cmp<0 end
        if a.sourceType~=b.sourceType then return a.sourceType>b.sourceType end
        return a.resultID<b.resultID
    end
end
function base:GetAggregateMatchResults(compare)
    if not self:GetIsActiveAndEnabled() then return nil end
    local cache,results=self.resultsBySourceType,{}
    local function append(kind,id,row,node,bank)
        if row.matchType then
            results[#results+1]={sourceType=kind,resultID=id,matchType=row.matchType,name=row.name,icon=row.icon,
                nodeID=node,spellBank=bank,spellBookItemInfo=bank and row.spellBookItemInfo or nil}
        end
    end
    for node,result in pairs(cache[source.Trait] or {}) do
        for id,row in pairs(result.entryResults or {}) do append(source.Trait,id,row,node) end
    end
    for id,row in pairs(cache[source.PvPTalent] or {}) do append(source.PvPTalent,id,row) end
    for bank,slots in pairs(cache[source.SpellBookItem] or {}) do
        for index,row in pairs(slots) do append(source.SpellBookItem,index,row,nil,bank) end
    end
    table.sort(results,compare or self:GetDefaultResultSorter())
    return results
end

function name:GetMatchTypeForName(title)
    if u.DoStringsMatch(title,self.searchString) then return match.ExactMatch end
    if u.DoesStringContain(title,self.searchString) then return match.NameMatch end
    return nil
end
function text:GetMatchTypeForText(title,extra,description)
    local query=self.searchString
    if u.DoStringsMatch(title,query) then return match.ExactMatch end
    if u.DoesStringContain(title,query) or extra and u.DoesStringContain(extra,query) then return match.NameMatch end
    local body=description()
    if body and u.DoesStringContain(body,query) then return match.DescriptionMatch end
    local related=self.searchStringExactMatchDescription
    if related and u.DoesStringContain(related,title) then return match.RelatedMatch end
    return nil
end
function text:InternalGetExactSearchMatchDescription()
    local nodes=self:GetAllSourceDataEntriesByType(source.Trait)
    if nodes then
        local provider=self:GetSearchSourceByType(source.Trait)
        for _,node in pairs(nodes) do
            for _,id in ipairs(node.entryIDs or {}) do
                local sub=provider:GetEntrySubTreeInfo(id)
                local title,description
                if sub then title,description=sub.name,sub.description
                else
                    local info=provider:GetEntryDefinitionInfo(id)
                    if info then
                        title=TalentUtil.GetTalentNameFromInfo(info)
                        description=TalentUtil.GetTalentDescriptionFromInfo(info)
                    end
                end
                if title and u.DoStringsMatch(title,self.searchString) then return description end
            end
        end
    end
    for _,info in pairs(self:GetAllSourceDataEntriesByType(source.PvPTalent) or {}) do
        if u.DoStringsMatch(info.name,self.searchString) then return C_Spell.GetSpellDescription(info.spellID) or "" end
    end
    for _,row in ipairs(self:GetAllSourceDataEntriesByType(source.SpellBookItem) or {}) do
        if row.spellBookItemInfo and u.DoStringsMatch(row.spellBookItemInfo.name,self.searchString) then
            return C_SpellBook.GetSpellBookItemDescription(row.slotIndex,row.spellBank)
        end
    end
    return nil
end
local function better(value,best) return value and (not best or value>best) end
for _,methods in ipairs({name,text}) do
    local full=methods==text
    function methods:SetSearchParams(query)
        if u.DoStringsMatch(self.searchString,query) then return end
        self.searchString=query
        if full then self.searchStringExactMatchDescription=nil end
        BaseSpellSearchFilterMixin.SetSearchParams(self,query)
    end
    function methods:ClearSearchResults()
        self.searchString=nil
        if full then self.searchStringExactMatchDescription=nil end
        BaseSpellSearchFilterMixin.ClearSearchResults(self)
    end
    function methods:UpdateSearchResults()
        if not self:GetIsActiveAndEnabled() then return end
        if not self.searchString or self.searchString=="" then self:ClearSearchResults() return end
        if full then self.searchStringExactMatchDescription=self:InternalGetExactSearchMatchDescription() end
        BaseSpellSearchFilterMixin.UpdateSearchResults(self)
    end
    local function evaluate(self,title,extra,describe)
        if full then return self:GetMatchTypeForText(title,extra,describe) end
        return self:GetMatchTypeForName(title)
    end
    function methods:DerivedGetMatchTypeForTraitNodeEntry(id)
        local provider=self:GetSearchSourceByType(source.Trait)
        local sub,info=provider:GetEntrySubTreeInfo(id),provider:GetEntryDefinitionInfo(id)
        local title=sub and sub.name or info and TalentUtil.GetTalentNameFromInfo(info)
        if not title then return {} end
        local extra=full and not sub and TalentUtil.GetReplacesSpellNameFromInfo(info) or nil
        local value=evaluate(self,title,extra,function()
            if sub then return sub.description end
            return TalentUtil.GetTalentDescriptionFromInfo(info)
        end)
        return {matchType=value,name=title,icon=TalentButtonUtil.CalculateIconTextureFromInfo(info,sub)}
    end
    function methods:DerivedGetMatchTypeForPvPTalent(_,info)
        if not info or not info.name then return {} end
        local value=evaluate(self,info.name,nil,function() return C_Spell.GetSpellDescription(info.spellID) end)
        return {matchType=value,name=info.name,icon=info.icon}
    end
    function methods:DerivedGetMatchTypeForFlyout(id)
        local count=select(3,GetFlyoutInfo(id))
        if not count or count==0 then return nil end
        local best,title,icon
        for i=1,count do
            local spell,_,known,label=GetFlyoutSlotInfo(id,i)
            if known then
                local value=evaluate(self,label,nil,function() return C_Spell.GetSpellDescription(spell) end)
                if better(value,best) then best,title,icon=value,label,C_Spell.GetSpellTexture(spell) end
            end
        end
        return best,title,icon
    end
    function methods:DerivedGetMatchTypeForSpellBookItem(row)
        if full and not era and row.templateKey=="OUTFIT" then
            local value=self:GetMatchTypeForText(row.name,nil,nop)
            return value and {matchType=value,name=row.name,icon=row.icon} or {}
        end
        local info=row.spellBookItemInfo
        if not info or not info.name then return {} end
        local flyout,label,icon
        if info.itemType==item.Flyout then flyout,label,icon=self:DerivedGetMatchTypeForFlyout(info.actionID) end
        local value=evaluate(self,info.name,info.subName,function()
            return C_SpellBook.GetSpellBookItemDescription(row.slotIndex,row.spellBank)
        end)
        if better(flyout,value) then return {matchType=flyout,name=label,icon=icon} end
        return value and {matchType=value,name=info.name,icon=info.iconID} or {}
    end
end
function bar:Init(controller,enabled)
    BaseSpellSearchFilterMixin.Init(self,controller,enabled)
    self.reverseDefaultMatchTypeSort=true
end
function bar:DerivedGetMatchTypeForTraitNodeEntry(node,id)
    local info=self:GetSearchSourceByType(source.Trait):GetEntryDefinitionInfo(id)
    if not info or not info.spellID then return {} end
    local value=u.GetActionBarStatusForTraitNodeEntry(id,node,info.spellID)
    return {matchType=u.ActionBarStatusMatchTypes[value],name=TalentUtil.GetTalentNameFromInfo(info),
        icon=TalentButtonUtil.CalculateIconTexture(info)}
end
function bar:DerivedGetMatchTypeForPvPTalent(id,info,selected)
    if not info or not selected or not tContains(selected,id) then return {} end
    local value=u.GetActionbarStatusForSpell(info.spellID)
    return {matchType=u.ActionBarStatusMatchTypes[value],name=info.name,icon=info.icon}
end
function bar:DerivedGetMatchTypeForSpellBookItem(row)
    local info=row and row.spellBookItemInfo
    if not info then return {} end
    local value=u.GetActionbarStatusForSpellBookItemInfo(info)
    return {matchType=u.ActionBarStatusMatchTypes[value],name=info.name,icon=info.iconID}
end
for _,methods in ipairs({name,text,bar}) do
    local activeOnly=methods==bar
    function methods:DerivedGetMatchTypeForTraitNode(node)
        local result={entryResults={}}
        for _,id in ipairs(node and node.entryIDs or {}) do
            local row
            if activeOnly then row=self:DerivedGetMatchTypeForTraitNodeEntry(node,id)
            else row=self:DerivedGetMatchTypeForTraitNodeEntry(id) end
            result.entryResults[id]=row
            if activeOnly and node.activeEntry and node.activeEntry.entryID==id
                or not activeOnly and better(row.matchType,result.matchType) then
                result.matchType,result.name,result.icon=row.matchType,row.name,row.icon
            end
        end
        return result
    end
end
local function bind(key,methods)
    local target=rawget(_G,key)
    if not target then return end
    for method,fn in pairs(methods) do
        local path=key.."."..method
        if st.generated[path] and target[method]==st.generated[path] then
            target[method]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_spellsearch.lua"
            installed[#installed+1]=path
        end
    end
end
bind("SpellSearchUtil",util)
bind("BaseSpellSearchFilterMixin",base)
for kind,methods in pairs({Name=name,Text=text,ActionBar=bar}) do
    local key="SpellSearch"..kind.."FilterMixin"
    bind(key,methods)
    bind(key,base)
end
-- Abstract methods assert in both clients. They do not provide matching behavior.
local function abstract() assert(false) end
local hooks={}
for _,kind in ipairs({"TraitNode","TraitNodeEntry","PvPTalent","SpellBookItem"}) do
    local method="DerivedGetMatchTypeFor"..kind
    hooks[method]=abstract
    st.clientHooks["BaseSpellSearchFilterMixin."..method]=true
end
bind("BaseSpellSearchFilterMixin",hooks)
