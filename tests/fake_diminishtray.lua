-- Forever Blizzard_SpellDiminishUITemplates.lua/.xml and SpellDiminishUIDocumentation.lua.
local st,installed,era=...
local function bind(name,methods)
    local target=rawget(_G,name)
    if not target then return end
    for key,fn in pairs(methods) do
        local path=name.."."..key
        if st.generated[path] and target[key]==st.generated[path] then
            target[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_diminishtray.lua"
            installed[#installed+1]=path
        end
    end
end

-- The enum supplies IDs only. The test supplies localized names, order and ruleset membership.
local function info(row)
    if row then return {category=row.category,name=row.name,icon=row.icon} end
end
local function enumID(enum,n)
    for _,id in pairs(enum) do if n==id then return true end end
    return false
end
local api={}
if st.capi then
    local state=st.capi.get()
    function st.capi.areas.spellDiminish(value)
        if value==false then state.spellDiminish=nil; return end
        assert(type(value)=="table" and type(value.supported)=="boolean","spellDiminish requires a supported flag")
        local rows=value.categories
        if rows==nil then rows={} end
        assert(type(rows)=="table","spellDiminish categories must be a list")
        local entries,count={},0
        for index,row in pairs(rows) do
            count=count+1
            assert(type(index)=="number" and index%1==0 and index>=1 and index<=#rows and type(row)=="table"
                and enumID(Enum.SpellDiminishCategory,row.category) and type(row.name)=="string"
                and (row.icon==nil or type(row.icon)=="number") and type(row.rulesets)=="table","invalid spellDiminish category")
            assert(not entries[row.category],"duplicate spellDiminish category")
            entries[row.category]=true
            for id,enabled in pairs(row.rulesets) do
                assert(enumID(Enum.SpellDiminishRuleset,id) and type(enabled)=="boolean","invalid spellDiminish ruleset")
            end
        end
        assert(count==#rows,"spellDiminish categories must be a dense list")
        state.spellDiminish=CopyTable(value)
    end
    function api.IsSystemSupported()
        local data=state.spellDiminish
        return data and data.supported or false
    end
    local function find(category)
        local data=state.spellDiminish
        if data and data.supported then
            for _,row in ipairs(data.categories or {}) do if row.category==category then return row end end
        end
    end
    function api.GetSpellDiminishCategoryInfo(category)
        return info(find(category))
    end
    function api.ShouldTrackSpellDiminishCategory(category,ruleset)
        local row=find(category)
        return row and row.rulesets[ruleset] or false
    end
    function api.GetAllSpellDiminishCategories(ruleset)
        local data=state.spellDiminish
        local out={}
        if data and data.supported then
            for _,row in ipairs(data.categories or {}) do
                if ruleset==nil or row.rulesets[ruleset] then out[#out+1]=info(row) end
            end
        end
        return out
    end
    -- Report at the API boundary so the caller is the addon, not a lookup helper.
    for method,fn in pairs(api) do
        api[method]=function(...)
            if not state.spellDiminish and st.onDefault then st.onDefault("C_SpellDiminish."..method) end
            return fn(...)
        end
    end
    bind("C_SpellDiminish",api)
end

if era then return end
local item={}
local fallback="Interface\\Icons\\INV_Misc_QuestionMark"
function item:OnLoad()
    -- These XML attributes are absent from the harvested template.
    self:SetSize(26,26)
    self.Icon:SetTexture(fallback..".blp")
    self.Cooldown:SetReverse(true)
    self.Cooldown:SetSwipeColor(0,0,0,.72)
    self.ImmunityIndicator:SetSize(26,26)
    self.ImmunityIndicator.Icon:SetAtlas("GM-icon-role-tank")
    self:SetupImmunityIndicator()
end
function item:SetupImmunityIndicator()
    self.ImmunityIndicator:SetFrameLevel(self.Cooldown:GetFrameLevel()+1)
end
function item:SetCategoryInfo(row)
    self.categoryInfo=row
    self.Icon:SetTexture(row.icon or fallback)
end
function item:GetCategory() return self.categoryInfo and self.categoryInfo.category end
function item:GetCategoryName() return self.categoryInfo and self.categoryInfo.name end
-- The widget stores the interval. Drive its completion script on the virtual clock.
local function cancel(item)
    if item.diminishTimer then item.diminishTimer:Cancel(); item.diminishTimer=nil end
end
function item:UpdateState(data)
    cancel(self)
    self.ImmunityIndicator:SetShown(data.isImmune)
    local cd=self.Cooldown
    CooldownFrame_Set(cd,data.startTime,data.duration,data.showCountdown)
    if st.queue and data.showCountdown and data.startTime>0 and data.duration>0 then
        self.diminishTimer=C_Timer.NewTimer(math.max(0,data.startTime+data.duration-GetTime()),function()
            self.diminishTimer=nil
            local done=cd:GetScript("OnCooldownDone")
            if done then done(cd) end
        end)
    end
end
function item:Reset()
    cancel(self)
    self.ImmunityIndicator:Hide()
    self.Cooldown:SetScript("OnCooldownDone",nil)
    self.isEditModePreview=nil
end
bind("SpellDiminishStatusTrayItemMixin",item)

local tray={}
local event="UNIT_SPELL_DIMINISH_CATEGORY_STATE_UPDATED"
-- The packaged template has no ResizeLayoutMixin implementation. Its children
-- form a single row with two pixels between adjacent 26px frames.
local function layout(self)
    local width,height=0,0
    for _,category in ipairs(self.trayItemOrder) do
        local f=self:GetActiveTrayItemForCategory(category)
        if f and f:IsShown() then
            width=width+(width>0 and 2 or 0)+f:GetWidth()
            height=math.max(height,f:GetHeight())
        end
    end
    self:SetSize(math.max(self.minimumWidth,width+self.widthPadding),math.max(self.minimumHeight,height+self.heightPadding))
end
function tray:OnLoad()
    self:InitializeTrayItemPool()
    if self.Layout and self.Layout==st.generated["ResizeLayoutMixin.Layout"] then self.Layout=layout end
    -- The template loader calls OnLoad without the initial OnShow.
    if self:IsVisible() and self:GetScript("OnShow") then self:OnShow() end
end
function tray:OnShow()
    self:RegisterEvent(event)
    self:Layout()
    if EditModeManagerFrame and EditModeManagerFrame:IsEditModeActive() then self:SetIsInEditMode(true) end
end
function tray:OnHide()
    self:UnregisterEvent(event)
    self:SetIsInEditMode(false)
    self:RemoveAllTrayItems()
end
function tray:OnEvent(name,unit,data)
    if name==event then self:TryUpdateOrAddTrayItem(unit,data) end
end
function tray:SetUnit(unit) self.unitToken=unit end
function tray:InitializeTrayItemPool()
    self.trayItemPool=CreateUnsecuredFramePool("FRAME",self,"SpellDiminishStatusTrayItemTemplate",function(pool,f)
        f:Reset()
        Pool_HideAndClearAnchors(pool,f)
    end)
    self.trayItemOrder,self.activeItemForCategory={},{}
end
function tray:AddCategoryToOrder(category) tInsertUnique(self.trayItemOrder,category) end
function tray:RemoveCategoryFromOrder(category) tDeleteItem(self.trayItemOrder,category) end
function tray:GetActiveTrayItemForCategory(category) return self.activeItemForCategory[category] end
function tray:TryUpdateOrAddTrayItem(unit,data)
    if self.unitToken and self.unitToken==unit and self:ShouldTrackSpellDiminishCategory(data.category) then
        self:UpdateOrAddTrayItem(data)
    end
end
function tray:ShouldTrackSpellDiminishCategory(category)
    return C_SpellDiminish.ShouldTrackSpellDiminishCategory(category,self.spellDiminishRuleset)
end
function tray:UpdateOrAddTrayItem(data)
    local current=self:GetActiveTrayItemForCategory(data.category)
    if current then current:UpdateState(data); return end
    local row=C_SpellDiminish.GetSpellDiminishCategoryInfo(data.category)
    if row then self:AddNewItemToTray(row,data) end
end
function tray:AddNewItemToTray(row,data)
    self:CreateTrayItemForCategory(row):UpdateState(data)
    self:RefreshTrayLayout()
end
local function acquire(self,row,preview)
    local f=self.trayItemPool:Acquire()
    self:AddCategoryToOrder(row.category)
    self.activeItemForCategory[row.category]=f
    if preview then
        f.isEditModePreview=true
        row={category=row.category,name=row.name,icon=fallback}
    else
        f.Cooldown:SetScript("OnCooldownDone",GenerateClosure(self.OnTrayItemCooldownDone,self,f))
    end
    f:SetCategoryInfo(row)
    f:Show()
    return f
end
function tray:CreateTrayItemForCategory(row) return acquire(self,row) end
local function release(self,f)
    local category=f:GetCategory()
    self.trayItemPool:Release(f)
    self:RemoveCategoryFromOrder(category)
    self.activeItemForCategory[category]=nil
end
function tray:OnTrayItemCooldownDone(f)
    if f then release(self,f); self:RefreshTrayLayout() end
end
function tray:RefreshTrayLayout()
    self:UpdateTrayItemAnchoring()
    self:Layout()
end
function tray:RemoveAllTrayItems()
    self.trayItemPool:ReleaseAll()
    wipe(self.trayItemOrder)
    wipe(self.activeItemForCategory)
    self:Layout()
end
function tray:UpdateTrayItemAnchoring()
    local prev
    for _,category in ipairs(self.trayItemOrder) do
        local f=self:GetActiveTrayItemForCategory(category)
        if f then
            if prev then self:AnchorNextTrayItem(f,prev) else self:AnchorFirstTrayItem(f) end
            prev=f
        end
    end
end
function tray:AnchorFirstTrayItem(f) f:SetPoint("LEFT",self,"LEFT",2,0) end
function tray:AnchorNextTrayItem(f,prev) f:SetPoint("LEFT",prev,"RIGHT",2,0) end
function tray:UpdateShownState() self:SetShown(C_CVar.GetCVarBool("spellDiminishPVPEnemiesEnabled")) end
function tray:SetIsInEditMode(value)
    if self.isInEditMode==value then return end
    self.isInEditMode=value
    if value then self:PopulateEditModePreviewItems() else self:ClearEditModePreviewItems() end
end
function tray:IsInEditMode() return self.isInEditMode end
function tray:PopulateEditModePreviewItems()
    for _,row in ipairs(C_SpellDiminish.GetAllSpellDiminishCategories(self.spellDiminishRuleset)) do
        if not self:GetActiveTrayItemForCategory(row.category) then acquire(self,row,true) end
    end
    self:RefreshTrayLayout()
end
function tray:ClearEditModePreviewItems()
    for _,row in ipairs(C_SpellDiminish.GetAllSpellDiminishCategories(self.spellDiminishRuleset)) do
        local f=self:GetActiveTrayItemForCategory(row.category)
        if f and f.isEditModePreview then release(self,f) end
    end
    self:RefreshTrayLayout()
end
bind("SpellDiminishStatusTrayMixin",tray)
