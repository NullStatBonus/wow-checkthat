-- SharedXML/TemplatedList and Camelot SkillsFrame / StatisticsFrame.
local st,installed,era=...
if era then return end
local g=_G
local function hook() end
local function mix(name,methods)
    local t=g[name]
    for k,fn in pairs(methods) do
        local path=name.."."..k
        if fn==hook then
            st.clientHooks=st.clientHooks or {}
            st.clientHooks[path]=true
        end
        if st.generated[path] and t[k]==st.generated[path] then
            t[k]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_statrows.lua"
            installed[#installed+1]=path
        end
    end
end

mix("TemplatedListElementMixin",{
    InitElement=hook, UpdateDisplay=hook, OnSelected=hook, OnEnter=hook, OnLeave=hook,
    Populate=function(s,i) s.listIndex=i; s:UpdateDisplay() end,
    OnClick=function(s) s:GetList():SetSelectedListIndex(s.listIndex); s:OnSelected() end,
    IsSelected=function(s) return s:GetListIndex()==s:GetList():GetSelectedListIndex() end,
    GetListIndex=function(s) return s.listIndex end,
    GetList=function(s) return s:GetParent() end,
})
local function abstract()
    error("This must be implemented for a templated list to function.")
end
local list={InitializeList=abstract,GetNumElementFrames=abstract,GetElementFrame=abstract,
    GetListOffset=abstract,ResetDisplay=hook}
function list:SetElementTemplate(template,...)
    if self.elementTemplate~=nil then return end
    self.elementTemplate,self.elementTemplateInitArgs=template,SafePack(...)
end
function list:SetGetNumResultsFunction(fn) self.getNumResultsFunction=fn; self:ResetList() end
function list:SetSelectionCallback(fn) self.selectionCallback=fn end
function list:SetRefreshCallback(fn) self.refreshCallback=fn end
function list:GetSelectedHighlight() return self.ArtOverlay.SelectedHighlight end
function list:OnShow() self:CheckListInitialization(); self:RefreshListDisplay() end
function list:IsInitialized() return self.isInitialized end
function list:CanInitialize() return true end
function list:CheckListInitialization()
    if self.isInitialized or self:GetElementTemplate()==nil or not self:CanInitialize() then return end
    self:InitializeList()
    self:InitializeElements()
    self.isInitialized=true
end
function list:GetElementTemplate() return self.elementTemplate end
function list:GetElementInitializationArgs() return SafeUnpack(self.elementTemplateInitArgs) end
function list:InitializeElements()
    local function init(...)
        for i=1,self:GetNumElementFrames() do self:GetElementFrame(i):InitElement(...) end
    end
    init(self:GetElementInitializationArgs())
end
function list:UpdatedSelectedHighlight()
    local h=self:GetSelectedHighlight()
    h:ClearAllPoints()
    h:Hide()
    local i=self:GetSelectedListIndex()
    if self.isInitialized and i~=nil then
        i=i-self:GetListOffset()
        if i>=1 and i<=self:GetNumElementFrames() then self:AttachHighlightToElementFrame(h,self:GetElementFrame(i)) end
    end
end
function list:AttachHighlightToElementFrame(h,b) h:SetPoint("CENTER",b,"CENTER",0,0); h:Show() end
function list:SetSelectedListIndex(i,skip)
    -- Client compares against the global, even though it writes the instance field.
    local same=rawget(g,"selectedListIndex")==i
    self.selectedListIndex=i
    if skip then return end
    if self.selectionCallback then self.selectionCallback(i) end
    if not same then self:RefreshListDisplay() end
end
function list:GetSelectedListIndex() return self.selectedListIndex end
function list:ResetList() if self.isInitialized then self:ResetDisplay() end end
function list:CanDisplay()
    if self.elementTemplate==nil then return false,"Templated list elementTemplate not set. Use SetElementTemplate." end
    if self.getNumResultsFunction==nil then return false,"Templated list getNumResultsFunction not set. Use SetGetNumResultsFunction." end
    if not self.isInitialized then return false,"Templated list has not been initialized. This should generally happen in OnShow." end
    return true,nil
end
function list:RefreshListDisplay()
    if not self:IsVisible() then return end
    local ok,why=self:CanDisplay()
    if not ok then error(why) end
    local last=self:DisplayList(self.getNumResultsFunction())
    self:UpdatedSelectedHighlight()
    if self.refreshCallback then self.refreshCallback(last) end
end
function list:DisplayList(n)
    local offset,last=self:GetListOffset(),0
    for i=1,self:GetNumElementFrames() do
        local b=self:GetElementFrame(i)
        if offset+i<=n then
            b:Populate(offset+i)
            b:Show()
            last=i
        else b:Hide() end
    end
    return last
end
function list:EnumerateElementFrames()
    local n,i=self:GetNumElementFrames(),0
    return function()
        i=i+1
        if i<=n then return self:GetElementFrame(i) end
    end
end
mix("TemplatedListMixin",list)

local function icon(s,collapsed)
    s.StateIcon:SetAtlas(collapsed and "common-button-list-plus" or "common-button-list-minus",TextureKitConstants.UseAtlasSize)
end
local function toggleIcon(s,collapsed)
    local art=collapsed and "campaign_headericon_closed" or "campaign_headericon_open"
    s:GetNormalTexture():SetAtlas(art,TextureKitConstants.UseAtlasSize)
    s:GetPushedTexture():SetAtlas(art.."pressed",TextureKitConstants.UseAtlasSize)
end
local function headerDown(s) s.Name:AdjustPointsOffset(1,-1) end
local function headerUp(s) s.Name:AdjustPointsOffset(-1,1) end
local function entryLoad(s) s.Content.BackgroundHighlight:SetFrameLevel(s:GetFrameLevel()-1) end
local common={
    OnMouseDown=function(s) s.Content:AdjustPointsOffset(1,-1) end,
    OnMouseUp=function(s) s.Content:AdjustPointsOffset(-1,1) end,
    RefreshHighlightVisuals=function(s) s:RefreshBackgroundHighlight() end,
    RefreshBackgroundHighlight=function(s)
        s:RefreshBackgroundHighlightColor()
        s:RefreshBackgroundHighlightOpacity()
    end,
    RefreshBackgroundHighlightColor=function(s)
        for _,region in ipairs(s.Content.BackgroundHighlight.TextureRegions) do
            region:SetVertexColor(WHITE_FONT_COLOR:GetRGB())
        end
    end,
}
local function subHeader(s,right,point,offset)
    s.Content.Name:ClearAllPoints()
    s.Content.Name:SetPoint("LEFT",s.ToggleCollapseButton,"RIGHT",4,0)
    s.Content.Name:SetPoint("RIGHT",right,point,offset,0)
    s.ToggleCollapseButton:RefreshIcon()
end
mix("SkillsBarMixin",{
    OnLoad=function(s)
        ColoredProgressBarMixin.OnLoad(s)
        s:SetFillTextureByColorType(ColoredProgressBarMixin.ColorType.Blue)
    end,
    UpdateBarValues=function(s,_,max,value) s:SetFillPercent(max~=0 and value/max or 0) end,
    UpdateBarColor=function(s,c) s.Fill:SetVertexColor(c:GetRGB()) end,
    UpdateBarProgressText=function(s,text) s.barProgressText=text end,
    TryShowBarProgressText=function(s) if s.barProgressText then s:SetText(s.barProgressText) end end,
})
local skill=Mixin({},common)
function skill:OnLoad()
    CallbackRegistryMixin.OnLoad(self)
    self:AddDynamicEventMethod(EventRegistry,"SkillsFrame.NewSkillLineSelected",self.RefreshHighlightVisuals)
    entryLoad(self)
end
function skill:Initialize(data)
    self.data,self.skillIndex=data,data.skillIndex
    self.Content.Name:SetText(data.name or "")
    self:InitializeBarForStandardSkill(data,self.Content.SkillsBar)
    self:RefreshHighlightVisuals()
    self.Content.SkillsBar:TryShowBarProgressText()
end
function skill:InitializeBarForStandardSkill(data,bar)
    bar:SetFillTextureByColorType(ColoredProgressBarMixin.ColorType.Blue)
    bar:UpdateBarColor(WHITE_FONT_COLOR)
    bar:UpdateBarValues(0,data.maxRank,data.rank)
    local bonus=data.modifier==0 and "" or " |cnPURE_GREEN_COLOR:(+"..data.modifier..")|r"
    bar:UpdateBarProgressText(data.rank..bonus.." / "..data.maxRank)
end
function skill:IsSelected() return C_SkillInfo.GetSelectedSkill()==self.skillIndex end
function skill:OnClick()
    C_SkillInfo.SetSelectedSkill(self.skillIndex or 0)
    if self:IsSelected() then CharacterFrame:SetRightPaneCollapsed(false) end
    EventRegistry:TriggerEvent("SkillsFrame.NewSkillLineSelected")
end
function skill:OnEnter() self.Content.SkillsBar:TryShowBarProgressText(); self:RefreshHighlightVisuals() end
function skill:OnLeave() self:RefreshHighlightVisuals() end
function skill:RefreshBackgroundHighlightOpacity()
    self.Content.BackgroundHighlight:SetAlpha(self:IsSelected() and .2 or self:IsMouseOver() and .1 or 0)
end
mix("SkillsEntryMixin",skill)
local skillHeader={
    IsCollapsed=function(s) return s.data.isCollapsed end,
    ToggleCollapsed=function(s)
        if s:IsCollapsed() then C_SkillInfo.ExpandSkillHeader(s.skillIndex)
        else C_SkillInfo.CollapseSkillHeader(s.skillIndex) end
    end,
    OnClick=function(s) s:ToggleCollapsed() end,
}
mix("SkillsHeaderMixin",Mixin({},skillHeader,{
    Initialize=function(s,data)
        s.data,s.skillIndex=data,data.skillIndex
        s.Name:SetText(data.name or "")
        icon(s,s:IsCollapsed())
    end,
    OnMouseDown=headerDown,OnMouseUp=headerUp,
}))
mix("SkillsSubHeaderMixin",Mixin({},skill,skillHeader,{
    Initialize=function(s,data)
        SkillsEntryMixin.Initialize(s,data)
        subHeader(s,s.Content.SkillsBar,"LEFT",-10)
    end,
}))
mix("SkillsSubHeaderToggleCollapseButtonMixin",{
    GetHeader=function(s) return s:GetParent() end,
    RefreshIcon=function(s) toggleIcon(s,s:GetHeader():IsCollapsed()) end,
    OnClick=function(s) s:GetHeader():ToggleCollapsed() end,
})

local function tooltip(s,name)
    if not name:IsTruncated() then return end
    local text=name:GetText()
    if not text or text=="" then return end
    GameTooltip:SetOwner(s,"ANCHOR_RIGHT")
    GameTooltip:SetText(text)
    GameTooltip:Show()
end
local function leave(s) if GameTooltip:GetOwner()==s then GameTooltip_Hide() end end
local function toggle(s)
    s.treeNode:ToggleCollapsed(TreeDataProviderConstants.RetainChildCollapse,TreeDataProviderConstants.DoInvalidation)
end
mix("StatisticsHeaderMixin",{
    Initialize=function(s,node)
        s.treeNode,s.data=node,node:GetData()
        s.Name:SetText(s.data.name)
        s:RefreshStateIcon()
    end,
    RefreshStateIcon=function(s) icon(s,s.treeNode:IsCollapsed()) end,
    OnMouseDown=headerDown,OnMouseUp=headerUp,
    OnClick=function(s) toggle(s); s:RefreshStateIcon() end,
    OnEnter=function(s) tooltip(s,s.Name) end,OnLeave=leave,
})
local stat=Mixin({},common,{
    OnLoad=entryLoad,OnClick=hook,
    Initialize=function(s,node)
        s.treeNode,s.data=node,node:GetData()
        s.Content.Name:SetText(s.data.name)
        s.Content.Value:SetText(s.data.value or "--")
        s:RefreshHighlightVisuals()
    end,
    RefreshBackgroundHighlightOpacity=function(s) s.Content.BackgroundHighlight:SetAlpha(s:IsMouseOver() and .1 or 0) end,
    OnEnter=function(s) s:RefreshHighlightVisuals(); tooltip(s,s.Content.Name) end,
    OnLeave=function(s) s:RefreshHighlightVisuals(); leave(s) end,
})
mix("StatisticsEntryMixin",stat)
mix("StatisticsSubHeaderMixin",Mixin({},stat,{
    Initialize=function(s,node)
        StatisticsEntryMixin.Initialize(s,node)
        s.Content.Value:SetText("")
        subHeader(s,s.Content,"RIGHT",-24)
    end,
    OnClick=function(s) toggle(s); s.ToggleCollapseButton:RefreshIcon() end,
}))
mix("StatisticsSubHeaderToggleCollapseButtonMixin",{
    GetHeader=function(s) return s:GetParent() end,
    RefreshIcon=function(s) toggleIcon(s,s:GetHeader().treeNode:IsCollapsed()) end,
    OnClick=function(s) toggle(s:GetHeader()); s:RefreshIcon() end,
})

local frame={}
function frame:OnLoad()
    local view=CreateScrollBoxListTreeListView(20,10,10,10,10,3)
    local function init(button,node) button:Initialize(node) end
    view:SetElementFactory(function(factory,node)
        local template=not node:GetData().isCategory and "StatisticsEntryTemplate"
            or node:GetDepth()>1 and "StatisticsSubHeaderTemplate" or "StatisticsHeaderTemplate"
        factory(template,init)
    end)
    ScrollUtil.InitScrollBoxListWithScrollBar(self.ScrollBox,self.ScrollBar,view)
    CharacterFrame.ModeTabs.StatisticsTab:SetShown(true)
    CharacterFrame:UpdateTabLayout()
end
function frame:OnShow() self:RegisterEvent("CRITERIA_UPDATE"); self:Update() end
function frame:OnHide() self:UnregisterEvent("CRITERIA_UPDATE") end
function frame:OnEvent(event) if event=="CRITERIA_UPDATE" then self:Update() end end
function frame:BuildCategoryData()
    local source,keys,children=GetStatisticsCategoryList(),{},{}
    for k,id in next,source do
        if type(k)=="number" and id then keys[#keys+1]=k end
    end
    table.sort(keys)
    for _,key in ipairs(keys) do
        local id=source[key]
        local _,p=GetCategoryInfo(id)
        children[p]=children[p] or {}
        table.insert(children[p],id)
    end
    local result,seen={},{}
    local function visit(parent)
        for _,id in ipairs(children[parent or -1] or {}) do
            if not seen[id] then
                seen[id]=true
                result[#result+1]={categoryID=id,parentCategoryID=parent,isChild=parent~=nil}
                visit(id)
            end
        end
    end
    visit(nil)
    return result
end
function frame:AppendStatisticRows(node,entry)
    for i=1,GetCategoryNumAchievements(entry.categoryID) do
        local quantity,skip,id=GetStatistic(entry.categoryID,i)
        if not skip and id then
            local _,name=GetAchievementInfo(id)
            local n=tonumber(quantity)
            node:Insert({isCategory=false,statID=id,name=name or UNKNOWN,value=n and n>0 and tostring(n) or "--"})
        end
    end
end
function frame:Update()
    self.categoryEntries=self:BuildCategoryData()
    local tree,nodes=CreateTreeDataProvider(),{}
    for _,entry in ipairs(self.categoryEntries) do
        local id,p=entry.categoryID,entry.parentCategoryID
        local parent=nodes[p] or tree
        nodes[id]=parent:Insert({isCategory=true,categoryID=id,parentCategoryID=p,name=GetCategoryInfo(id) or UNKNOWN})
        self:AppendStatisticRows(nodes[id],entry)
    end
    self.ScrollBox:SetDataProvider(tree,ScrollBoxConstants.RetainScrollPosition)
end
mix("StatisticsFrameMixin",frame)
