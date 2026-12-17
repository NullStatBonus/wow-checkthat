-- Blizzard_TransformManipulator/Blizzard_{Rotate,Scale}ControlFrame.lua.
local st,installed,era=...
if not rawget(_G,"ScaleControlFrameMixin") then return end
local function bind(name,methods)
    local t=rawget(_G,name)
    if not t then return end
    for k,fn in pairs(methods) do
        local path=name.."."..k
        if st.generated[path] and t[k]==st.generated[path] then
            t[k]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_paneltransform.lua"
            installed[#installed+1]=path
        end
    end
end
local arrow,rotate,scale={},{},{}
function arrow:OnLoad()
    self.Icon:SetAtlas(self.atlas)
    self.HoverIcon:SetAtlas(self.atlas)
    self.PushedIcon:SetAtlas(self.atlas)
    ButtonStateBehaviorMixin.OnLoad(self)
end
function arrow:OnButtonStateChanged()
    self.HoverIcon:SetShown(self.over and not self.down)
    self.PushedIcon:SetShown(self.down)
end
function arrow:SetHoverCallbacks(enter,leave)
    self.onEnterCallback,self.onLeaveCallback=enter,leave
end
function arrow:OnEnter()
    ButtonStateBehaviorMixin.OnEnter(self)
    if self.onEnterCallback then self.onEnterCallback() end
end
function arrow:OnLeave()
    ButtonStateBehaviorMixin.OnLeave(self)
    if self.onLeaveCallback then self.onLeaveCallback() end
end
function arrow:OnMouseDown()
    ButtonStateBehaviorMixin.OnMouseDown(self)
    PlaySound(SOUNDKIT.HOUSING_EXPERTMODE_AXIS_SELECT_KEYDOWN)
    C_HousingExpertMode.SetPrecisionIncrementingActive(self.incrementType,true)
end
function arrow:OnMouseUp()
    ButtonStateBehaviorMixin.OnMouseUp(self)
    PlaySound(SOUNDKIT.HOUSING_EXPERTMODE_AXIS_SELECT_KEYUP)
    C_HousingExpertMode.SetPrecisionIncrementingActive(self.incrementType,false)
end
for _,name in ipairs({"RotateControlArrowButtonMixin","ScaleControlArrowButtonMixin"}) do
    bind(name,arrow)
    bind(name,ButtonStateBehaviorMixin)
end
local function hover(self,container)
    local enter,leave=GenerateClosure(self.OnEnter,self),GenerateClosure(self.OnLeave,self)
    container.LeftButton:SetHoverCallbacks(enter,leave)
    container.RightButton:SetHoverCallbacks(enter,leave)
end
local function active(self,container,held)
    local left,right=container.LeftButton,container.RightButton
    local over=self:IsMouseMotionFocus() or left:IsOver() or right:IsOver()
    local pressed=held or left:IsDown() or right:IsDown()
    container:SetAlpha((over or pressed) and 1 or .5)
    return over,pressed
end
local event="HOUSING_DECOR_PRECISION_MANIPULATION_STATUS_CHANGED"
function rotate:OnLoad()
    FrameUtil.RegisterForTopLevelParentChanged(self)
    FrameUtil.UpdateTopLevelParent(self)
    hover(self,self)
end
function rotate:OnShow()
    FrameUtil.UpdateTopLevelParent(self)
    self:RegisterEvent(event)
    self:UpdateActiveState()
end
function rotate:OnHide()
    self:UnregisterEvent(event)
    self.isManipulating=nil
end
function rotate:OnEvent(name,held)
    if name==event then
        self.isManipulating=held
        self:UpdateActiveState()
    end
end
function rotate:OnEnter() self:UpdateActiveState() end
rotate.OnLeave=rotate.OnEnter
function rotate:UpdateActiveState() active(self,self,self.isManipulating) end
bind("RotateControlFrameMixin",rotate)
scale.OnEnter,scale.OnLeave=rotate.OnEnter,rotate.OnLeave
function scale:OnLoad()
    FrameUtil.RegisterForTopLevelParentChanged(self)
    FrameUtil.UpdateTopLevelParent(self)
    self.Fill:SetHeight(self:GetHeight())
    self.ThumbActive:ClearAllPoints()
    self.ThumbActive:SetPoint("TOPLEFT",self.Thumb,"TOPLEFT")
    self.ThumbActive:SetPoint("BOTTOMRIGHT",self.Thumb,"BOTTOMRIGHT")
    hover(self,self.AmountFrame)
end
function scale:OnShow()
    FrameUtil.UpdateTopLevelParent(self)
    self.lastDirectionUpdate=nil
    self:FormatValue(self:GetValue())
    self:UpdateActiveState()
    self:UpdateDefaultAnchor()
    self:UpdateFill()
end
function scale:OnMouseDown()
    self:UpdateActiveState()
    PlaySound(SOUNDKIT.HOUSING_EXPERTMODE_AXIS_SELECT_KEYDOWN)
end
function scale:OnMouseUp()
    self:UpdateActiveState()
    PlaySound(SOUNDKIT.HOUSING_EXPERTMODE_AXIS_SELECT_KEYUP)
end
function scale:UpdateActiveState()
    local over,pressed=active(self,self.AmountFrame,self:IsDraggingThumb())
    if pressed or over then
        self.ThumbActive:Show()
        self.ThumbActive:SetAlpha(pressed and 1 or .5)
    else self.ThumbActive:Hide() end
end
function scale:OnValueChanged(value)
    self:FormatValue(value)
    self:UpdateFill()
end
function scale:FormatValue(value) self.AmountFrame.Text:SetText(FormatPercentage(value,true)) end
function scale:OnMinMaxChanged()
    self:UpdateDefaultAnchor()
    self:UpdateFill()
end
function scale:UpdateDefaultAnchor()
    local low,high=self:GetMinMaxValues()
    self.defaultAnchorOffset=self:GetWidth()*(high==low and 0 or (1-low)/(high-low))
end
function scale:UpdateFill()
    if not self:IsShown() then return end
    local value=self:GetValue()
    if not era then value=math.floor((value+MathUtil.Epsilon)*100)/100 end
    local dir=value>1 and 2 or value<1 and 1 or 0
    if era and dir==self.lastDirectionUpdate then return end
    local mask=self.FillMask
    if dir~=0 and dir~=self.lastDirectionUpdate then
        mask:ClearAllPoints()
        if dir==2 then
            mask:SetPoint("RIGHT",self.Thumb,"CENTER")
            mask:SetPoint("LEFT",self.defaultAnchorOffset,0)
        else
            mask:SetPoint("LEFT",self.Thumb,"CENTER")
            mask:SetPoint("RIGHT",self,"LEFT",self.defaultAnchorOffset,0)
        end
        self.Fill:Show()
    end
    if not era and dir~=0 and mask:GetWidth()<1 then dir=0 end
    if dir==0 then mask:ClearAllPoints();self.Fill:Hide() end
    self.lastDirectionUpdate=dir
end
bind("ScaleControlFrameMixin",scale)
