-- SharedXML InputBoxTemplates, RingedFrameTemplate and SecureUIPanelTemplates.
local st, installed, era = ...
local function bind(name,methods)
    local t=name=="_G" and _G or rawget(_G,name)
    if not t then return end
    for key,fn in pairs(methods) do
        local path=name=="_G" and key or name.."."..key
        if st.generated[path] and t[key]==st.generated[path] then
            t[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_spinnercontrols.lua"
            installed[#installed+1]=path
        end
    end
end

bind("_G",{GetEditBoxMetatable=function()
    return st.frames.meta8.editbox or getmetatable(CreateFrame("EditBox"))
end})
bind("LoadingSpinnerMixin",{
    OnShow=function(self) self.Anim:Play() end,
    OnHide=function(self) self.Anim:Stop() end,
})

local spin={}
function spin:GetValue() return self.currentValue or self.min or 0 end
function spin:GetMinValue() return self.min end
function spin:GetMaxValue() return self.max end
function spin:SetOnValueChangedCallback(fn) self.onValueChangedCallback=fn end
function spin:SetValue(value)
    local n=Clamp(value,self.min or -math.huge,self.max or math.huge)
    local restore=self.clampIfInputExceedsRange and value~=n
    local changed=n~=self.currentValue
    if not (restore or changed) then return end
    self.currentValue=n
    self:SetNumber(n)
    if restore and self.highlightIfInputExceedsRange then self:HighlightText() end
    if changed and self.onValueChangedCallback then self.onValueChangedCallback(self,self:GetNumber()) end
end
function spin:SetMinMaxValues(lo,hi)
    if lo==self.min and hi==self.max then return end
    self.min,self.max=lo,hi
    self:SetValue(self:GetValue())
end
function spin:Increment(n) self:SetValue(self:GetValue()+(n or 1)) end
function spin:Decrement(n) self:SetValue(self:GetValue()-(n or 1)) end
function spin:OnTextChanged() self:SetValue(self:GetNumber()) end
function spin:SetEnabled(on)
    self.IncrementButton:SetEnabled(on)
    self.DecrementButton:SetEnabled(on)
    GetEditBoxMetatable().__index.SetEnabled(self,on)
end
function spin:Enable() self:SetEnabled(true) end
function spin:Disable() self:SetEnabled(false) end
local function step(self)
    if self.incrementing then self:Increment() else self:Decrement() end
end
local function start(self,up)
    self.incrementing,self.startTime,self.nextUpdate=up,GetTime(),.5
    self:SetScript("OnUpdate",self.OnUpdate)
    step(self)
    self:ClearFocus()
end
function spin:StartIncrement() start(self,true) end
function spin:StartDecrement() start(self,false) end
function spin:EndIncrement() self:SetScript("OnUpdate",nil) end
spin.EndDecrement=spin.EndIncrement
function spin:OnUpdate(dt)
    self.nextUpdate=self.nextUpdate-dt
    if self.nextUpdate<=0 then
        step(self)
        self.nextUpdate=self.nextUpdate+Lerp(.5,.075,Saturate((GetTime()-self.startTime)/3))
    end
end
bind("NumericInputSpinnerMixin",spin)

local range={}
function range:OnLoad()
    local lo,hi=self.MinLevel,self.MaxLevel
    lo.nextEditBox,hi.nextEditBox=hi,lo
    local function changed() self:OnLevelRangeChanged() end
    lo:SetScript("OnTextChanged",changed)
    hi:SetScript("OnTextChanged",changed)
end
function range:SetLevelRangeChangedCallback(fn) self.levelRangeChangedCallback=fn end
function range:OnLevelRangeChanged()
    if self.levelRangeChangedCallback then self.levelRangeChangedCallback(self:GetLevelRange()) end
end
function range:OnHide() self:FixLevelRange() end
function range:FixLevelRange()
    local hi=self.MaxLevel:GetNumber()
    if hi~=0 and self.MinLevel:GetNumber()>hi then self:SetMinLevel(hi) end
end
function range:SetMinLevel(n) self.MinLevel:SetNumber(n) end
function range:SetMaxLevel(n) self.MaxLevel:SetNumber(n) end
function range:GetLevelRange() return self.MinLevel:GetNumber(),self.MaxLevel:GetNumber() end
function range:Reset()
    self.MinLevel:SetText("")
    self.MaxLevel:SetText("")
end
bind("LevelRangeFrameMixin",range)

local ring={}
function ring:OnLoad()
    if self.simpleTooltipLine then self:AddTooltipLine(self.simpleTooltipLine,HIGHLIGHT_FONT_COLOR) end
end
function ring:ClearTooltipLines() self.tooltipLines=nil end
function ring:AddTooltipLine(text,color)
    self.tooltipLines=self.tooltipLines or {}
    table.insert(self.tooltipLines,{text=text,color=color or NORMAL_FONT_COLOR})
end
function ring:AddBlankTooltipLine() self:AddTooltipLine(" ") end
function ring:GetAppropriateTooltip() error("You must implement GetAppropriateTooltip on your mixin!") end
function ring:SetupAnchors(tip)
    local a,x,y=self.tooltipAnchor,self.tooltipXOffset,self.tooltipYOffset
    local left=a=="ANCHOR_TOPLEFT" or a=="ANCHOR_BOTTOMLEFT"
    if left or a=="ANCHOR_TOPRIGHT" or a=="ANCHOR_BOTTOMRIGHT" then
        tip:SetOwner(self,"ANCHOR_NONE")
        tip:SetPoint(left and "TOPRIGHT" or "TOPLEFT",self,a:sub(8),left and -x or x,y)
    else
        tip:SetOwner(self,a,x,y)
    end
end
function ring:AddExtraStuffToTooltip() end
function ring:ShowTooltip()
    if not self.tooltipLines then return end
    local tip=self:GetAppropriateTooltip()
    self:SetupAnchors(tip)
    if self.tooltipMinWidth then tip:SetMinimumWidth(self.tooltipMinWidth) end
    local p=self.tooltipPadding
    if p then tip:SetPadding(p,p,p,p) end
    for _,line in ipairs(self.tooltipLines) do GameTooltip_AddColoredLine(tip,line.text,line.color) end
    self:AddExtraStuffToTooltip()
    tip:Show()
end
function ring:HideTooltip()
    local tip=self:GetAppropriateTooltip()
    if era or tip then tip:Hide() end
end
function ring:OnEnter() self:ShowTooltip() end
function ring:OnLeave() self:HideTooltip() end
if era then ring.OnEnter,ring.OnLeave=ring.ShowTooltip,ring.HideTooltip end
bind("RingedFrameWithTooltipMixin",ring)

local function mask(self,target)
    local d=self.circleMaskSizeOffset
    self.CircleMask:SetPoint("TOPLEFT",target,"TOPLEFT",d,-d)
    self.CircleMask:SetPoint("BOTTOMRIGHT",target,"BOTTOMRIGHT",-d,d)
end
local selected="charactercreate-ring-select"
function ring:OnLoad()
    RingedFrameWithTooltipMixin.OnLoad(self)
    mask(self,self)
    self.New:SetPoint("CENTER",self,"BOTTOM",0,self.newTagYOffset)
    for _,tex in ipairs({self.Ring,self.Flash.Ring,self.Flash.Ring2}) do
        if self.ringWidth and self.ringHeight then
            tex:SetAtlas(self.ringAtlas)
            tex:SetSize(self.ringWidth,self.ringHeight)
        else
            tex:SetAtlas(self.ringAtlas,true)
        end
    end
    if not era then
        self.checkedAtlas=self.checkedAtlas or selected
        self.CheckedTexture:SetAtlas(self.checkedAtlas)
        self.highlightAtlas=self.highlightAtlas or selected
        if self.maskAtlas then self.CircleMask:SetAtlas(self.maskAtlas) end
    end
    for _,tex in ipairs({self.NormalTexture,self.PushedTexture,self.Flash.Portrait}) do
        tex:AddMaskTexture(self.CircleMask)
        if self.flipTextures then tex:SetTexCoord(1,0,0,1) end
    end
    self.DisabledOverlay:AddMaskTexture(self.CircleMask)
    self.DisabledOverlay:SetAlpha(self.disabledOverlayAlpha)
    self.CheckedTexture:SetSize(self.checkedTextureSize,self.checkedTextureSize)
    if self.BlackBG then self.BlackBG:AddMaskTexture(self.CircleMask) end
end
function ring:SetIconAtlas(atlas)
    self:SetNormalAtlas(atlas)
    self:SetPushedAtlas(atlas)
    self.Flash.Portrait:SetAtlas(atlas)
end
function ring:ClearFlashTimer()
    if self.FlashTimer then self.FlashTimer:Cancel() end
end
function ring:StartFlash()
    self:ClearFlashTimer()
    self.FlashTimer=C_Timer.NewTimer(.8,function()
        self.Flash:Show()
        self.Flash.Anim:Play()
    end)
end
function ring:StopFlash()
    self:ClearFlashTimer()
    self.Flash.Anim:Stop()
    self.Flash:Hide()
end
function ring:SetEnabledState(on)
    self:SetEnabled(on or self.allowSelectionOnDisable)
    local normal,pushed=self:GetNormalTexture(),self:GetPushedTexture()
    if normal then normal:SetDesaturated(not on) end
    if pushed then pushed:SetDesaturated(not on) end
    self.Ring:SetAtlas(self.ringAtlas..(on and "" or "-disabled"))
    self.DisabledOverlay:SetShown(not on)
end
function ring:OnMouseDown()
    if not self:IsEnabled() then return end
    self.CheckedTexture:SetPoint("CENTER",self,"CENTER",1,-1)
    mask(self,self.PushedTexture)
    self.Ring:SetPoint("CENTER",self,"CENTER",1,-1)
    self.Flash:SetPoint("CENTER",self,"CENTER",1,-1)
end
function ring:OnMouseUp()
    self.CheckedTexture:SetPoint("CENTER")
    mask(self,self.NormalTexture)
    self.Ring:SetPoint("CENTER")
    self.Flash:SetPoint("CENTER")
end
function ring:UpdateHighlightTexture()
    local checked=self:GetChecked()
    local target=checked and self.CheckedTexture or self.Ring
    local atlas=self.ringAtlas
    if checked then atlas=era and selected or self.highlightAtlas end
    self.HighlightTexture:SetAtlas(atlas)
    self.HighlightTexture:SetPoint("TOPLEFT",target)
    self.HighlightTexture:SetPoint("BOTTOMRIGHT",target)
end
bind("RingedMaskedButtonMixin",ring)
