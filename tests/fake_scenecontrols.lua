-- Blizzard_SharedXML/ModelSceneControlFrame.lua and its XML, Era and Forever.
local st,installed,era=...
local frame,button,zoom,rotate,reset={},{},{},{},{}
local function buttons(self)
    return {self.zoomInButton,self.zoomOutButton,self.rotateLeftButton,self.rotateRightButton,self.resetButton}
end
function frame:OnLoad()
    if self.enableZoom then
        local step=self:GetZoomIncrement()
        self.zoomInButton:SetZoomAmount(step)
        self.zoomInButton:Init()
        self.zoomOutButton:SetZoomAmount(-step)
        self.zoomOutButton:Init()
    end
    self.zoomInButton:SetShown(self.enableZoom)
    self.zoomOutButton:SetShown(self.enableZoom)
    if self.enableRotate then
        local step=self:GetRotateIncrement()
        self.rotateLeftButton:SetRotation("left")
        self.rotateLeftButton:SetRotationIncrement(step)
        self.rotateLeftButton:Init()
        self.rotateRightButton:SetRotation("right")
        self.rotateRightButton:SetRotationIncrement(step)
        self.rotateRightButton:Init()
    end
    self.rotateLeftButton:SetShown(self.enableRotate)
    self.rotateRightButton:SetShown(self.enableRotate)
    if self.enableReset then self.resetButton:Init() end
    self.resetButton:SetShown(self.enableReset)
end
function frame:OnShow() self:UpdateLayout() end
function frame:OnEnter() self:SetAlpha(1) end
function frame:OnLeave() self:SetAlpha(.5) end
function frame:SetZoomIncrement(step) self.zoomIncrement=step or 1 end
function frame:GetZoomIncrement() return self.zoomIncrement or 1 end
function frame:SetRotateIncrement(step) self.rotationIncrement=step or .05 end
function frame:GetRotateIncrement() return self.rotationIncrement or .05 end
function frame:SetModelScene(scene)
    self.modelScene=scene
    for _,child in ipairs(buttons(self)) do child:SetModelScene(scene) end
end
function frame:UpdateLayout()
    local previous,width,padding=nil,2,self.buttonHorizontalPadding or 0
    local function place(child)
        child:ClearAllPoints()
        if previous then child:SetPoint("LEFT",previous,"RIGHT",padding,0)
        else child:SetPoint("LEFT",0,0) end
        width=width+32+padding
        previous=child
    end
    if self.enableZoom then
        if self.modelScene then
            local camera=self.modelScene:GetActiveCamera()
            self.canZoom=camera~=nil and camera:GetZoomAvailable()
            self.zoomInButton:SetShown(self.canZoom)
            self.zoomOutButton:SetShown(self.canZoom)
        end
        if self.canZoom then place(self.zoomInButton); place(self.zoomOutButton) end
    end
    if self.enableRotate then place(self.rotateLeftButton); place(self.rotateRightButton) end
    if self.enableReset then place(self.resetButton) end
    self:SetSize(width,32)
end

function button:Init(clicks,atlas,title,body)
    self:RegisterForClicks(clicks)
    if atlas then self.Icon:SetAtlas(atlas) end
    self.tooltip,self.tooltipText=title,body
end
function button:SetModelScene(scene) self.modelScene=scene end
function button:OnMouseDown()
    self.Icon:AdjustPointsOffset(1,-1)
    self:GetParent().buttonDown=self
end
function button:OnMouseUp()
    self.Icon:AdjustPointsOffset(-1,1)
    self:GetParent().buttonDown=nil
end
function button:OnClick() end -- Override hook.
function button:OnEnter()
    self:GetParent():SetAlpha(1)
    if GetCVar("UberTooltips")=="1" then
        local tip=GetAppropriateTooltip()
        GameTooltip_SetDefaultAnchor(tip,GetAppropriateTopLevelParent())
        GameTooltip_SetTitle(tip,self.tooltip)
        if self.tooltipText then GameTooltip_AddBodyLine(tip,self.tooltipText) end
        tip:Show()
    end
end
function button:OnLeave()
    self:GetParent():SetAlpha(.5)
    GetAppropriateTooltip():Hide()
end

local function act(self,action,...)
    if self.modelScene then self.modelScene[action](self.modelScene,...)
    else assertsafe(false,"Model Scene not specified") end
    PlaySound(SOUNDKIT.IG_INVENTORY_ROTATE_CHARACTER)
end
function zoom:OnLoad() self.zoomAmount=0 end
function zoom:Init()
    if self.zoomAmount<0 then
        ModelSceneControlButtonMixin.Init(self,"AnyUp","common-icon-zoomout",ZOOM_OUT,KEY_MOUSEWHEELDOWN)
    else
        ModelSceneControlButtonMixin.Init(self,"AnyUp","common-icon-zoomin",ZOOM_IN,KEY_MOUSEWHEELUP)
    end
end
function zoom:SetZoomAmount(amount) self.zoomAmount=amount end
function zoom:OnClick() act(self,"OnMouseWheel",self.zoomAmount) end

-- The client XML initializes buttons via the parent's OnLoad. Neither source
-- defines the base OnLoad referenced by these two standalone methods.
function rotate:OnLoad()
    ModelSceneControlButtonMixin.OnLoad(self)
    self.rotateDirection="none"
end
function rotate:Init()
    if self.rotateDirection=="left" then
        ModelSceneControlButtonMixin.Init(self,"AnyUp","common-icon-rotateleft",ROTATE_LEFT,ROTATE_TOOLTIP)
    elseif self.rotateDirection=="right" then
        ModelSceneControlButtonMixin.Init(self,"AnyUp","common-icon-rotateright",ROTATE_RIGHT,ROTATE_TOOLTIP)
    else assertsafe(false,"Invalid rotation specified: "..tostring(self.rotateDirection)) end
end
function rotate:SetRotation(direction) self.rotateDirection=direction end
function rotate:SetRotationIncrement(step) self.rotationIncrement=step or .05 end
function rotate:OnMouseDown()
    ModelSceneControlButtonMixin.OnMouseDown(self)
    act(self,"AdjustCameraYaw",self.rotateDirection,self.rotationIncrement)
end
function rotate:OnMouseUp()
    ModelSceneControlButtonMixin.OnMouseUp(self)
    if self.modelScene then self.modelScene:StopCameraYaw() end
end
if not era then
    function rotate:OnSmartNavClick() self:RotateStep() end
    function rotate:RotateStep()
        local camera=self.modelScene and self.modelScene:GetActiveCamera()
        if not camera then return end
        local step=self.rotateDirection=="left" and -1 or 1
        camera:AdjustYaw(step,step,.25)
    end
end
function reset:OnLoad() ModelSceneControlButtonMixin.OnLoad(self) end
function reset:Init()
    ModelSceneControlButtonMixin.Init(self,"AnyUp","common-icon-undo",RESET_POSITION,nil)
end
function reset:OnClick() act(self,"Reset") end

local function bind(name,methods)
    local t=_G[name]
    if not t then return end
    if methods~=frame and methods~=button then
        for key,fn in pairs(button) do methods[key]=methods[key] or fn end
    end
    for key,fn in pairs(methods) do
        local path=name.."."..key
        if (fn==reset.OnLoad or fn==rotate.OnLoad) and not ModelSceneControlButtonMixin.OnLoad then
            st.missingDependencies=st.missingDependencies or {}
            st.missingDependencies[path]="ModelSceneControlButtonMixin.OnLoad"
        elseif fn==button.OnClick then
            st.clientHooks=st.clientHooks or {}
            st.clientHooks[path]=true
        end
        -- The source environment captures tooltip functions on both clients and PlaySound on Era.
        local sound=fn==zoom.OnClick or fn==rotate.OnMouseDown or fn==reset.OnClick
        local live=fn==button.OnEnter or fn==button.OnLeave or era and sound
        if st.generated[path] and t[key]==st.generated[path] or live and st.installedFrom[path]=="blizzard-ui" then
            t[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_scenecontrols.lua"
            installed[#installed+1]=path
        end
    end
end
bind("ModelSceneControlFrameMixin",frame)
bind("ModelSceneControlButtonMixin",button)
bind("ModelSceneZoomButtonMixin",zoom)
bind("ModelScenelRotateButtonMixin",rotate)
bind("ModelSceneResetButtonMixin",reset)
