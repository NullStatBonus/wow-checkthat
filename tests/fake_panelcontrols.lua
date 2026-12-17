-- Blizzard_SharedXML/{Classic,Mainline}/SharedUIPanelTemplates.lua
local st,installed,era=...
local function bind(name,methods)
    local t=rawget(_G,name)
    if not t then return end
    for key,fn in pairs(methods) do
        local path=name.."."..key
        if st.generated[path] and t[key]==st.generated[path] then
            t[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_panelcontrols.lua"
            installed[#installed+1]=path
        end
    end
end
local function setter(field)
    return function(self,value) self[field]=value end
end
local function cursor(value)
    if SetCursor then SetCursor(value) end
end

local drag={
    SetDragSuspended=setter("suspendDrag"),
    SetOnDragStartCallback=setter("onDragStartCallback"),
    SetOnDragStopCallback=setter("onDragStopCallback"),
}
function drag:SetTarget(target)
    self.target=target
    if not era then self.isMovingTarget=false end
end
function drag:Init(target) self:SetTarget(target) end
function drag:OnLoad()
    self:RegisterForDrag("LeftButton")
    self:SetTarget(self:GetParent())
    self.suspendDrag=false
end
function drag:UpdateCursor()
    local show=self.isMovingTarget or (self.showCursorOnHover and self:IsMouseMotionFocus())
    cursor(show and "UI_MOVE_CURSOR" or nil)
end
function drag:OnEnter() if self.showCursorOnHover then self:UpdateCursor() end end
drag.OnLeave=drag.OnEnter
local function move(self,start)
    if self.suspendDrag then return end
    local target,key=self.target,start and "onDragStartCallback" or "onDragStopCallback"
    local allow=true
    if target[key] then allow=target[key](self) end
    if self[key] then allow=self[key](self) end
    if allow then
        if not era then self.isMovingTarget=start end
        if start then target:StartMoving() else target:StopMovingOrSizing() end
    end
    if era then cursor(start and "UI_MOVE_CURSOR" or nil) else self:UpdateCursor() end
end
function drag:OnDragStart() move(self,true) end
function drag:OnDragStop() move(self,false) end
bind("PanelDragBarMixin",drag)

local resize={
    SetMinWidth=setter("minWidth"),SetMaxWidth=setter("maxWidth"),
    SetMinHeight=setter("minHeight"),SetMaxHeight=setter("maxHeight"),
    SetOnResizeCallback=setter("resizeCallback"),SetOnResizeStoppedCallback=setter("resizeStoppedCallback"),
}
local function bound(value,low,high)
    if value<low then return low end
    if high and value>high then return high end
    return value
end
function resize:Init(target,minW,minH,maxW,maxH,degrees)
    self.target,self.minWidth,self.minHeight,self.maxWidth,self.maxHeight=target,minW,minH,maxW,maxH
    local previous=target:GetScript("OnSizeChanged")
    target:SetScript("OnSizeChanged",function(frame,w,h)
        if previous then previous(frame,w,h) end
        if not era and not self.isActive then return end
        local width=bound(w,self.minWidth,self.maxWidth)
        if w~=width then frame:SetWidth(width) end
        local height=bound(h,self.minHeight,self.maxHeight)
        if h~=height then frame:SetHeight(height) end
        if self.resizeCallback then self.resizeCallback(self,width,height,self.isActive) end
    end)
    if degrees~=nil then self:SetRotationDegrees(degrees) end
end
function resize:OnMouseDown()
    if not era and not self:IsEnabled() then return end
    self.isActive=true
    local t=self.target
    if t and (not t.onResizeStartCallback or t.onResizeStartCallback(self)) then t:StartSizing("BOTTOMRIGHT",true) end
end
function resize:OnMouseUp()
    self.isActive=false
    local t=self.target
    if not t then return end
    if not t.onResizeStopCallback or t.onResizeStopCallback(self) then t:StopMovingOrSizing() end
    if self.resizeStoppedCallback then self.resizeStoppedCallback(t) end
end
function resize:IsActive() return not not self.isActive end
function resize:OnEnter() cursor("UI_RESIZE_CURSOR") end
function resize:OnLeave() cursor(nil) end
function resize:SetRotationDegrees(v) self:SetRotationRadians(math.rad(v)) end
function resize:SetRotationRadians(v)
    for _,region in ipairs({self:GetRegions()}) do
        if region.SetRotation then region:SetRotation(v) end
    end
end
bind("PanelResizeButtonMixin",resize)

local tab={}
function tab:OnLoad()
    self:SetFrameLevel(self:GetFrameLevel()+4)
    self:RegisterEvent("DISPLAY_SIZE_CHANGED")
end
function tab:OnShow()
    local p=self:GetParent()
    PanelTemplates_TabResize(self,p.tabPadding,nil,p.minTabWidth,p.maxTabWidth)
end
function tab:OnEvent() if self:IsVisible() then tab.OnShow(self) end end
function tab:OnEnter()
    local tip=era and GameTooltip or GetAppropriateTooltip()
    if not era then tip:Hide() end
    if self.Text:IsTruncated() then
        tip:SetOwner(self,"ANCHOR_RIGHT")
        tip:SetText(self.Text:GetText())
        if not era then tip:Show() end
    end
end
function tab:OnLeave()
    if era then GameTooltip_Hide() else GetAppropriateTooltip():Hide() end
end
bind("PanelTabButtonMixin",tab)
bind("PanelTopTabButtonMixin",{OnLoad=function(self)
    PanelTabButtonMixin.OnLoad(self)
    for _,tex in ipairs(self.TabTextures) do
        tex:SetTexCoord(0,1,1,0.25)
        tex:SetHeight(tex:GetHeight()*0.75)
    end
    local function anchor(region,point,x)
        region:ClearAllPoints()
        region:SetPoint(point,self,point,x,0)
    end
    anchor(self.Left,"BOTTOMLEFT",-3)
    anchor(self.Right,"BOTTOMRIGHT",7)
    anchor(self.LeftActive,"BOTTOMLEFT",-1)
    anchor(self.RightActive,"BOTTOMRIGHT",8)
    self.isTopTab=true
end})
bind("AlphaHighlightButtonMixin",{
    OnMouseDown=function(self) self:SetPressed(true) end,
    OnMouseUp=function(self) self:SetPressed(false) end,
    SetPressed=function(self,v) self.isPressed=v; self:UpdateHighlightForState() end,
    UpdateHighlightForState=function(self) self:SetHighlightAtlas(self:GetHighlightForState()) end,
    GetHighlightForState=function(self) return (self.isPressed and self.PushedTexture or self.NormalTexture):GetAtlas() end,
})

local bar={SetOnToggleCallback=setter("onToggleCallback")}
function bar:OnLoad() self.ExpandButton:SetToggleCallback(function() return self:Toggle(true) end) end
function bar:OnEnter() self.ExpandButton:LockHighlight() end
function bar:OnLeave() self.ExpandButton:UnlockHighlight() end
function bar:OnClick()
    if not self:IsLocked() then
        PlaySound(self.ExpandButton:GetOnClickSoundKit())
        self:Toggle(true)
    end
end
function bar:Toggle(user)
    local nextState=not self.target:IsShown()
    self:SetExpandedState(nextState)
    if self.onToggleCallback then self.onToggleCallback(nextState,user) end
    return nextState
end
function bar:SetExpanded(flag,user) if flag~=self:IsExpanded() then self:Toggle(user) end end
function bar:IsExpanded() return self.target:IsShown() end
function bar:IsLocked() return self.locked end
function bar:SetExpandedState(expanded,locked)
    self.ExpandButton:SetExpandedState(expanded)
    self.target:SetShown(expanded)
    if locked~=nil then
        self.locked=locked
        self.ExpandButton:SetShown(not locked)
    end
end
function bar:UpdateExpandedState() self:SetExpandedState(self.target and self.target:IsShown()) end
function bar:SetExpandTarget(target) self.target=target; self:UpdateExpandedState() end
function bar:SetEnabledState(flag) self:SetEnabled(flag); self.ExpandButton:SetEnabled(flag) end
bind("ExpandBarMixin",bar)

bind("ClickToDragMixin",{
    OnLoad=function(self) self:RegisterForDrag("LeftButton") end,
    OnDragStart=function(self) self:StartMoving() end,
    OnDragStop=function(self) self:StopMovingOrSizing() end,
})
bind("ButtonControllerMixin",{
    OnLoad=function(self) local p=self:GetParent(); if p.InitButton then p:InitButton() end end,
    OnShow=function(self) local p=self:GetParent(); if p.UpdateButton then p:UpdateButton() end end,
})
bind("SliderControlFrameMixin",{SetupSlider=function(self,low,high,value,step,label)
    self.minValue,self.maxValue=low,high
    self.Slider:SetMinMaxValues(low,high)
    self.valueStep=step
    self.Slider:SetValueStep(step)
    self.value=value
    self.Slider:SetValue(value)
    self.Label:SetText(label)
end})
local edit={SetCallback=setter("callback")}
function edit:SetupSlider(low,high,value,step,label)
    SliderControlFrameMixin.SetupSlider(self,low,high,value,step,label)
    self.ValueBox:SetNumber(value)
    self.ValueBox:SetOnValueFinalizedCallback(function(v) self:SetValue(v,true) end)
end
function edit:SetValue(value,user)
    self.Slider:SetValue(bound(value,self.minValue,self.maxValue),user)
end
function edit:OnSliderValueChanged(value,user)
    self.ValueBox:SetNumber(value)
    if self.callback then self.callback(value,user) end
end
bind("SliderAndEditControlMixin",edit)
bind("SliderWithButtonsAndLabelMixin",{
    OnSliderValueChanged=function(self,v)
        self.value=v
        self.IncrementButton:SetEnabled(v<self.maxValue)
        self.DecrementButton:SetEnabled(v>self.minValue)
    end,
    Increment=function(self) self.Slider:SetValue(self.value+self.valueStep,true) end,
    Decrement=function(self) self.Slider:SetValue(self.value-self.valueStep,true) end,
})
