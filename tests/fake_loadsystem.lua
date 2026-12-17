-- SharedXML/Shared/LoadSystem/LoadSystemTemplates.lua, identical on both clients.
local st,installed=...
local function bind(name,methods)
    local target=rawget(_G,name or "_G")
    if not target then return end
    for key,fn in pairs(methods) do
        local path=name and name.."."..key or key
        -- The private source popup registry does not own the harness input dialog.
        if st.generated[path] and target[key]==st.generated[path] then
            installed[#installed+1]=path
        elseif key~="SetNewEntryCallback" or st.installedFrom[path]~="blizzard-ui" then fn=nil end
        if fn then
            target[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_loadsystem.lua"
        end
    end
end

local load={}
function load:OnLoad() self.sentinelInfos={} end
function load:SetDropdownDefaultText(text) self.dropdownDefaultText=text end
function load:GetDropdown() return self.Dropdown end
function load:SetEnabledState(enabled) self.Dropdown:SetEnabled(enabled) end
function load:SetMenuTag(tag) self.menuTag=tag end
function load:SetLoadCallback(fn) self.loadCallback=fn end
function load:SetSelectionEnabled(fn) self.selectionEnabledCallback=fn end
function load:GetLastValidSelectionID() return self.lastValidSelectionID end
function load:GetSelectionID() return self.selectionID end
function load:SetSelectionIDInternal(id)
    self.selectionID=id
    self.Dropdown:Update()
end
function load:ClearSelection() self:SetSelectionIDInternal(nil) end
function load:SetSelectionID(id,user)
    self.lastValidSelectionID=id
    self:SetSelectionIDInternal(id)
    if self.loadCallback then self.loadCallback(id,user) end
end
function load:IsSelectionIDValid(id)
    return self.possibleSelections==nil or tContains(self.possibleSelections,id)
end
function load:IsSelectionIDValidAndEnabled(id)
    if self.possibleSelections==nil then return true end
    return self:IsSelectionIDValid(id) and (not self.selectionEnabledCallback or not not self.selectionEnabledCallback(id,false))
end
function load:GetDefaultSelectionID()
    local last=self.lastValidSelectionID
    if last and self:IsSelectionIDValidAndEnabled(last) then return last end
    if self.possibleSelections and self:IsSelectionIDValidAndEnabled(self.possibleSelections[1]) then return self.possibleSelections[1] end
    return nil
end
local function radio(self,root,id)
    local desc=root:CreateRadio(self.nameTranslation(id),function(key) return key==self:GetSelectionID() end,
        function(key) self:SetSelectionID(key,true) end,id)
    desc:AddInitializer(function(row,_,menu)
        row.leftTexture1:Hide()
        if row.leftTexture2 then row.leftTexture2:Hide() end
        local text=row.fontString
        text:SetHeight(16)
        text:SetPoint("LEFT",row.leftTexture1,"LEFT")
        text:SetTextColor(self.selectionColor:GetRGBA())
        if self:GetSelectionID()==id then
            local check=row:AttachFontString()
            check:SetPoint("LEFT",text,"RIGHT")
            check:SetHeight(16)
            check:SetTextToFit(CreateSimpleTextureMarkup([[Interface\Buttons\UI-CheckBox-Check]],20,20))
        end
        if self.editEntryCallback and (not self.canEditCallback or self.canEditCallback(id)) then
            local gear=MenuTemplates.AttachAutoHideGearButton(row)
            gear:SetPoint("RIGHT")
            gear:SetScript("OnClick",function() self.editEntryCallback(id);menu:Close() end)
            if self.editEntryTooltip then
                MenuUtil.HookTooltipScripts(gear,function(tip) GameTooltip_SetTitle(tip,self.editEntryTooltip) end)
            end
        end
    end)
    if self.selectionEnabledCallback then desc:SetEnabled(function() return self.selectionEnabledCallback(id,true) end) end
    if self.tooltipTranslation then
        desc:SetTooltip(function(tip) GameTooltip_SetTitle(tip,self.tooltipTranslation(id)) end)
    end
end
local function sentinel(self,root,info)
    if info.sentinelInfos then
        local group=root:CreateButton(info.text)
        for _,item in ipairs(info.sentinelInfos) do group:CreateButton(item.text,item.callback) end
        return
    end
    local disabled=info.disabledCallback
    local desc=root:CreateButton(info.text,function()
        local id=info.callback(self:GetLastValidSelectionID(),self) or self:GetDefaultSelectionID()
        if id~=nil then self:SetSelectionIDInternal(id) end
    end)
    desc:AddInitializer(function(row)
        if info.icon then
            local icon=row:AttachTexture()
            icon:SetSize(16,16)
            icon:SetPoint("LEFT")
            icon:SetAtlas(info.icon)
            row.fontString:SetPoint("LEFT",icon,"RIGHT",3,0)
        end
        row.fontString:SetTextColor((info.color or HIGHLIGHT_FONT_COLOR):GetRGBA())
    end)
    desc:SetEnabled(function() return not (disabled and disabled()) end)
    if disabled then
        desc:SetTooltip(function(tip)
            local off,title,text,warning=disabled()
            if not off then return end
            if title then GameTooltip_SetTitle(tip,title) end
            if text then GameTooltip_AddNormalLine(tip,text) end
            if warning then GameTooltip_AddColoredLine(tip,warning,RED_FONT_COLOR) end
        end)
    end
end
function load:UpdateSelectionOptions()
    self.Dropdown:SetDefaultText(self.dropdownDefaultText)
    self.Dropdown:SetupMenu(function(_,root)
        if self.menuTag then root:SetTag(self.menuTag) end
        for _,id in ipairs(self.possibleSelections) do radio(self,root,id) end
        for _,info in pairs(self.sentinelInfos) do sentinel(self,root,info) end
    end)
end
function load:SetSelectionOptions(ids,name,color,tip)
    self.possibleSelections=CopyTable(ids)
    self.nameTranslation,self.selectionColor,self.tooltipTranslation=name,color or HIGHLIGHT_FONT_COLOR,tip
    self:UpdateSelectionOptions()
end
function load:AddSentinelValue(info)
    table.insert(self.sentinelInfos,info)
    self:UpdateSelectionOptions()
end
function load:SetEditEntryCallback(edit,tip,canEdit)
    self.editEntryCallback,self.editEntryTooltip,self.canEditCallback=edit,tip,canEdit
    self:UpdateSelectionOptions()
end
function load:CreateAndSelectNewEntry(create,name)
    local id=create(name)
    if id then
        table.insert(self.possibleSelections,id)
        self:SetSelectionID(id,true)
        self:UpdateSelectionOptions()
    end
    return id
end
function load:SetNewEntryCallbackInternal(create,text,disabled,show)
    self:AddSentinelValue({text=text,color=GREEN_FONT_COLOR,icon="communities-icon-addchannelplus",
        disabledCallback=disabled,callback=function()
            show(function(name) if name~="" then self:CreateAndSelectNewEntry(create,name) end end)
        end})
end
function load:SetNewEntryCallback(create,text,prompt,disabled)
    self:SetNewEntryCallbackInternal(create,text,disabled,function(accept)
        StaticPopup_ShowCustomGenericInputBox({text=prompt,callback=accept,acceptText=ACCEPT})
    end)
end
function load:SetNewEntryCallbackCustomPopup(create,text,popup,disabled)
    self:SetNewEntryCallbackInternal(create,text,disabled,function(accept) popup:ShowDialog(accept) end)
end
bind("DropdownLoadSystemMixin",load)

-- Blizzard_SavedSets.lua. The store is local to this simulated client.
local sets=rawget(_G,"SavedSetsUtil")
if not sets then return end
local store,pending={},{}
GlobalBlizzardSavedSets=store
st.savedSets=store
local catalog="SeenShopCatalogProductIDs"
sets.RegisteredSavedSets={SeenShopCatalogProductIDs=catalog,SeenHousingMarketDecorIDs="SeenHousingMarketDecorIDs"}
local function get(key)
    store[key]=store[key] or {}
    return store[key]
end
local api={}
function api.IsLoaded() return pending==nil end
function api.ContinueOnLoad(fn)
    if pending then pending[#pending+1]=fn;return false end
    fn()
    return true
end
function api.HasAny(key) return pending~=nil or next(get(key))~=nil end
function api.Check(key,ids)
    if pending then return true end
    local row=get(key)
    if type(ids)~="table" then return row[ids] end
    for _,id in ipairs(ids) do if not row[id] then return false end end
    return true
end
function api.Set(key,ids)
    -- The stock pre-load path calls MarkSeen by name, even though Set is the public writer.
    if pending then sets.ContinueOnLoad(function() sets.MarkSeen(key,ids) end);return end
    local row=get(key)
    if type(ids)=="table" then for _,id in ipairs(ids) do row[id]=true end
    else row[ids]=true end
end
function api.Empty(key) sets.ContinueOnLoad(function() store[key]={} end) end
function api.Print(key)
    sets.ContinueOnLoad(function()
        for id,v in pairs(get(key)) do print(id.." "..tostring(v)) end
    end)
end
bind("SavedSetsUtil",api)
bind(nil,{
    SavedSet_IsLoaded=function() return sets.IsLoaded() end,
    SavedSet_HasAny=function() return sets.HasAny(catalog) end,
    SavedSet_Check=function(ids) return sets.Check(catalog,ids) end,
    SavedSet_Set=function(ids) return sets.Set(catalog,ids) end,
})
EventUtil.ContinueOnVariablesLoaded(function()
    local queued=pending
    pending=nil
    for _,fn in ipairs(queued) do fn() end
end)
