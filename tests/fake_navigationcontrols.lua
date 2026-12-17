-- SharedXML TabGroup, ButtonTray, FrameXML NavigationBar and WorldMapTemplates.
local st,installed,era=...
local function bind(name,methods)
    local t=_G
    if name then t=rawget(_G,name) end
    if not t then return end
    for key,fn in pairs(methods) do
        local path=name and name.."."..key or key
        if st.generated[path] and t[key]==st.generated[path] then
            t[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_navigationcontrols.lua"
            installed[#installed+1]=path
        end
    end
end
local api,tabs={},{}
function api.CreateTabGroup(...)
    local group=CreateFromMixins(TabGroupMixin)
    group:OnLoad(...)
    return group
end
function tabs:OnLoad(...) self.isTabGroup,self.frames=true,{...} end
function tabs:AddFrame(f) table.insert(self.frames,f) end
function tabs:HasFocus() return self:GetFocusIndex()~=nil end
function tabs:SetFocus() if self.frames[1] then self.frames[1]:SetFocus() end end
function tabs:GetFocusIndex() return self.focusIndex or self:DiscoverFocusIndex() end
function tabs:DiscoverFocusIndex()
    self.focusIndex=nil
    for i,f in ipairs(self.frames) do
        if f:HasFocus() then self.focusIndex=i return i end
    end
end
function tabs:IsValidFocusIndex(i) return i>0 and i<=#self.frames end
function tabs:WrapFocusIndex(i)
    if i==0 then return #self.frames end
    return i>#self.frames and 1 or i
end
function tabs:OnTabPressed(bounded)
    local i=self:GetFocusIndex()
    local current=self.frames[i]
    if current.isTabGroup and current:OnTabPressed(true) then return true end
    i=i+(IsShiftKeyDown() and -1 or 1)
    if bounded and not self:IsValidFocusIndex(i) then return false end
    self.focusIndex=Wrap(i,#self.frames)
    self.frames[self.focusIndex]:SetFocus()
end
bind("TabGroupMixin",tabs)

local base,horizontal,grid,setup={},{},{},{}
function base:OnLoad() self:SetFramePoolSetup(self.templateType,self.buttonTemplate) end
function base:SetFramePoolSetup(kind,template)
    if self.buttonPool then self.buttonPool:ReleaseAll() end
    self.buttonPool=CreateFramePool(kind,self,template)
end
function base:SetButtonSetup(fn) self.buttonSetup=fn end
function base:AddControl(...)
    if not self.buttonSetup then return nil end
    local b=self.buttonPool:Acquire()
    self.buttonSetup(b,...)
    b:Show()
    return b
end
function base:EnumerateControls() return self.buttonPool:EnumerateActive() end
function horizontal:OnLoad()
    BaseButtonTrayMixin.OnLoad(self)
    self.nextLayoutIndex=1
end
function horizontal:AddControl(...)
    local b=BaseButtonTrayMixin.AddControl(self,...)
    if b then
        b.spacing,b.layoutIndex=self.spacing,self.nextLayoutIndex
        self.nextLayoutIndex=self.nextLayoutIndex+1
        self:MarkDirty()
    end
    return b
end
function grid:OnLoad()
    BaseButtonTrayMixin.OnLoad(self)
    self.controls,self.previousWidth={},self:GetWidth()
end
function grid:OnSizeChanged()
    local width=self:GetWidth()
    if width<2 or ApproximatelyEqual(self.previousWidth or 0,width,.1) then return end
    self.previousWidth=width
    self:MarkTrayLayoutDirty()
end
function grid:MarkTrayLayoutDirty()
    if self.isTrayLayoutDirty~=nil then return end
    self.isTrayLayoutDirty=true
    RunNextFrame(GenerateClosure(self.UpdateTrayLayout,self))
end
function grid:IsTrayLayoutDirty() return self.isTrayLayoutDirty end
local function append(tray,b)
    table.insert(tray.controls,b)
    tray:MarkTrayLayoutDirty()
end
function grid:AddControlExternal(b)
    b:SetParent(self)
    b:Show()
    append(self,b)
end
function grid:AddControl(...)
    local b=BaseButtonTrayMixin.AddControl(self,...)
    if b then append(self,b) end
    return b
end
function grid:AddControlsExternal(...)
    for i=1,select("#",...) do self:AddControlExternal((select(i,...))) end
end
local function detach(b) b:SetParent(nil) b:Hide() end
function grid:RemoveControl(b)
    local index=tIndexOf(self.controls,b)
    if index then
        table.remove(self.controls,index)
        detach(b)
        self:MarkTrayLayoutDirty()
    end
end
function grid:RemoveControls(...)
    for i=1,select("#",...) do self:RemoveControl((select(i,...))) end
end
function grid:RemoveAllControls()
    for _,b in ipairs(self.controls) do detach(b) end
    self.controls={}
    self:MarkTrayLayoutDirty()
end
function grid:UpdateTrayLayout()
    local layout=GridLayoutUtil.CreateNaturalGridLayout(self.baseWidth or self:GetWidth(),self.xPadding,self.yPadding)
    GridLayoutUtil.ApplyGridLayout(self.controls,AnchorUtil.CreateAnchor("TOPLEFT",self,"TOPLEFT"),layout)
    self.isTrayLayoutDirty=nil
    self:MarkDirty()
end
function setup.TestButtonTraySetup(b,label,callback,tooltip)
    b:SetText(label)
    b:SetWidth(b:GetTextWidth()+20)
    b.tooltipText,b.tooltipDisabled=tooltip,false
    b:SetScript("OnClick",function() callback() end)
end
function setup.TestCheckboxTraySetup(b,label,callback,font,tooltip)
    b:SetCallback(callback)
    b:SetLabelText(label)
    b.Label:SetFontObject(font)
    b:SetTooltipText(tooltip)
    b:SetTooltipDisabled(false)
end
function setup.TestDropdownTraySetup(control,label,enum,translate,selected,choose)
    if not label then return end
    control:SetLabelText(label)
    MenuUtil.CreateEnumRadioMenu(control:GetDropdownButton(),enum,translate,selected,choose)
end
function setup.TestSliderTraySetup(slider,label,callback,min,max,value,increment)
    slider:SetupSlider(min,max,value,increment,label)
    slider:SetCallback(callback)
end
bind("BaseButtonTrayMixin",base)
bind("HorizontalButtonTrayMixin",horizontal)
bind("GridButtonTrayMixin",grid)
bind("ButtonTrayUtil",setup)

local function makeButton(bar,kind,suffix)
    local name=bar:GetName()
    return CreateFrame(kind,name and name..suffix,bar,bar.template)
end
local function wire(bar,b)
    b.oldClick=b:GetScript("OnClick")
    b:SetScript("OnClick",NavBar_ButtonOnClick)
    if bar.oldStyle then b:RegisterForClicks("LeftButtonUp","RightButtonUp") else b:RegisterForClicks("LeftButtonUp") end
    if not b:GetScript("OnEnter") then b:SetScript("OnEnter",NavBar_ButtonOnEnter) end
    if not b:GetScript("OnLeave") then b:SetScript("OnLeave",NavBar_ButtonOnLeave) end
end
function api.NavBar_Initialize(bar,template,data,home,overflow)
    bar.template,bar.freeButtons,bar.navList,bar.widthBuffer=template,{},{},NAVBAR_WIDTHBUFFER or 20
    if not home then
        home=makeButton(bar,"Button","HomeButton")
        home:SetWidth(home.text:GetStringWidth()+30)
    end
    home:SetText(data.name or HOME)
    if not overflow then
        overflow=makeButton(bar,"DropdownButton","OverflowButton")
        overflow:SetWidth(30)
    end
    wire(bar,home)
    for _,b in ipairs({home,overflow}) do
        b:ClearAllPoints()
        b:SetPoint("LEFT",bar,"LEFT",0,0)
    end
    overflow.listFunc=NavBar_ListOverFlowButtons
    overflow:Hide()
    NavButtonTemplate_SetupDropdown(overflow,overflow)
    bar.homeButton,bar.overflowButton,bar.navList[1]=home,overflow,home
    home.myclick,home.listFunc,home.data=data.OnClick,data.listFunc,data
    home:Show()
    if Kiosk.IsEnabled() then bar.KioskOverlay:Show() end
end
function api.NavBar_Reset(bar)
    for i=2,#bar.navList do
        local b=bar.navList[i]
        b:Hide()
        table.insert(bar.freeButtons,b)
        bar.navList[i]=nil
    end
    NavBar_CheckLength(bar)
end
function api.NavBar_AddButton(bar,data)
    local b=table.remove(bar.freeButtons)
    if not b then
        b=makeButton(bar,"Button","Button"..(#bar.navList+1))
        wire(bar,b)
        if bar.textMaxWidth then b.text:SetWidth(bar.textMaxWidth) end
    end
    b.navParent=bar.navList[#bar.navList]
    table.insert(bar.navList,b)
    b:SetText(data.name)
    local arrow=data.listFunc and not bar.oldStyle
    b.MenuArrowButton:SetShown(arrow)
    b:SetWidth(b.text:GetStringWidth()+(arrow and 53 or 30))
    b.myclick,b.listFunc,b.id,b.data=data.OnClick,data.listFunc,data.id,data
    b:Show()
    NavBar_CheckLength(bar)
end
function api.NavBar_ClearTrailingButtons(list,free,b)
    for i=#list,1,-1 do
        if not list[i] or list[i]==b then break end
        list[i]:Hide()
        table.insert(free,table.remove(list))
    end
    NavBar_CheckLength(b:GetParent())
end
function api.NavBar_OpenTo(bar,id)
    for _,b in ipairs(bar.navList) do
        if b.id and b.id==id then NavBar_ClearTrailingButtons(bar.navList,bar.freeButtons,b) break end
    end
end
function api.NavBar_ButtonOnClick(b,key)
    if key~="LeftButton" then return end
    local bar=b:GetParent()
    NavBar_ClearTrailingButtons(bar.navList,bar.freeButtons,b)
    if b.oldClick then b:oldClick(key) end
    if b.myclick then b:myclick(key) end
end
function api.NavBar_ButtonOnEnter(b)
    if not b.text:IsTruncated() then return end
    local c=NORMAL_FONT_COLOR
    GameTooltip:SetOwner(b,"ANCHOR_BOTTOMRIGHT")
    GameTooltip:AddLine(b.text:GetText(),c.r,c.g,c.b,true)
    GameTooltip:Show()
end
function api.NavBar_ButtonOnLeave(b) if b.text:IsTruncated() then GameTooltip:Hide() end end
local function link(left,right)
    right:SetPoint("LEFT",left,"RIGHT",left.xoffset or 0,0)
    left:SetFrameLevel(right:GetFrameLevel()+1)
end
function api.NavBar_CheckLength(bar)
    local list,overflow,limit=bar.navList,bar.overflowButton,bar:GetWidth()-bar.widthBuffer
    local width,first=0,#list+1
    for i=#list,1,-1 do
        local b=list[i]
        if width+b:GetWidth()<=limit and first==i+1 then
            width,first=width+b:GetWidth(),i
            b:Show()
            if list[i+1] then link(b,list[i+1]) else b:SetFrameLevel(bar:GetFrameLevel()+1) end
        else b:Hide() end
        if b.selected then b.selected:SetShown(i==#list) end
        if i==#list then b:SetButtonState("NORMAL") b:Disable() else b:Enable() end
    end
    if first<=1 then overflow:Hide() return end
    if list[first] and width+overflow:GetWidth()>limit then
        list[first]:Hide()
        first=first+1
    end
    overflow:Show()
    if list[first] then link(overflow,list[first]) end
end
function api.NavBar_ListOverFlowButtons(button)
    local rows={}
    for i,b in ipairs(button:GetParent().navList) do
        if b:IsShown() then break end
        rows[i]={text=b:GetText(),id=i,func=NavBar_OverflowItemOnClick}
    end
    return rows
end
function api.NavButtonTemplate_SetupDropdown(b,dropdown)
    dropdown:SetupMenu(function(menu,root)
        root:SetTag("MENU_MINIMAP_BATTLEFIELD")
        local bar=b:GetParent()
        for _,row in ipairs(b:listFunc() or {}) do
            root:CreateButton(row.text,function()
                if row.func~=NavBar_OverflowItemOnClick then NavBar_ClearTrailingButtons(bar.navList,bar.freeButtons,b) end
                row.func(menu,row.id,bar)
            end)
        end
    end)
end
function api.NavButtonTemplate_OnShow(b) NavButtonTemplate_SetupDropdown(b,b.MenuArrowButton) end
function api.NavBar_OverflowItemOnClick(_,index,bar)
    local b=bar.navList[index]
    if b then b:Click() end
end
function api.NavBar_GetButton(bar,i) return bar.navList[i] end
function api.NavBar_GetNumButtons(bar) return #bar.navList end
bind(nil,api)

local map,button,floors={},{},{}
local function valid(info)
    if not era then return C_Map.IsMapValidForNavBarDropdown(info.mapID) end
    local t=Enum.UIMapType
    return info.mapType==t.World or info.mapType==t.Continent or info.mapType==t.Zone
end
local function hasMenu(info)
    local group=not era and C_Map.GetMapGroupID(info.mapID)
    if not group then return valid(info) end
    for _,row in ipairs(C_Map.GetMapGroupMembersInfo(group) or {}) do
        if valid(row) then return true end
    end
    return false
end
function map:GetTopMostUIMapType() return Enum.UIMapType.Cosmic end
function map:GoToMap(id) self:GetParent():SetMapID(id) end
function map:OnLoad()
    local function home()
        local top=era and Enum.UIMapType.Cosmic or self:GetTopMostUIMapType()
        local row=MapUtil.GetMapParentInfo(self:GetParent():GetMapID(),top,true)
        if row then self:GoToMap(row.mapID) end
    end
    NavBar_Initialize(self,"NavButtonTemplate",{name=WORLD,OnClick=home},self.home,self.overflow)
end
function map:Refresh()
    local path,seen={},{}
    local info=C_Map.GetMapInfo(self:GetParent():GetMapID())
    while info and info.parentMapID>0 do
        if seen[info.mapID] then error("cycle in map hierarchy") end
        seen[info.mapID]=true
        path[#path+1]={name=info.name,id=info.mapID,OnClick=WorldMapNavBarButtonMixin.OnClick,
            listFunc=hasMenu(info) and WorldMapNavBarButtonMixin.GetDropdownList or nil}
        info=C_Map.GetMapInfo(info.parentMapID)
    end
    NavBar_Reset(self)
    for i=#path,1,-1 do NavBar_AddButton(self,path[i]) end
end
function button:OnClick() self:GetParent():GoToMap(self.data.id) end
function button:GetDropdownList()
    local rows={}
    local info=C_Map.GetMapInfo(self.data.id)
    local function choose(_,id) self:GetParent():GoToMap(id) end
    if info then
        for _,child in ipairs(C_Map.GetMapChildrenInfo(info.parentMapID) or {}) do
            if valid(child) then rows[#rows+1]={text=child.name,id=child.mapID,func=choose} end
        end
        table.sort(rows,function(a,b) return a.text<b.text end)
    end
    return rows
end
function floors:ShouldShowTrackingIconOnFloor(encounters)
    if not ContentTrackingUtil.IsContentTrackingEnabled() or not GetCVarBool("contentTrackingFilter") then return false end
    for _,entry in ipairs(encounters) do
        if ContentTrackingUtil.IsContentTrackedInEncounter(entry.encounterID) then return true end
    end
    return false
end
function floors:RefreshMenu(id)
    local group=id and C_Map.GetMapGroupID(id)
    local members=group and C_Map.GetMapGroupMembersInfo(group)
    if not members then return false end
    local function selected(row) return row.mapID==id end
    local function choose(row) self:GetParent():SetMapID(row.mapID) end
    self:SetupMenu(function(_,root)
        root:SetTag("MENU_WORLD_MAP_FLOOR_NAV")
        for _,row in ipairs(members) do
            local text=row.name
            if not era and self:ShouldShowTrackingIconOnFloor(C_EncounterJournal.GetEncountersOnMap(row.mapID)) then
                text=text..CreateAtlasMarkup("waypoint-mappin-minimap-tracked",20,20,0,0)
            end
            root:CreateRadio(text,selected,choose,row)
        end
    end)
    return true
end
function floors:Refresh() self:SetShown(self:RefreshMenu(self:GetParent():GetMapID())) end
bind("WorldMapNavBarMixin",map)
bind("WorldMapNavBarButtonMixin",button)
bind("WorldMapFloorNavigationFrameMixin",floors)
