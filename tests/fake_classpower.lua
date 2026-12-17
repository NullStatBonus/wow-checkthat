-- Forever Blizzard_UnitFrame/Mainline/ClassPowerBar.lua.
local st,installed,era=...
if era or not rawget(_G,"ClassPowerBar") then return end
local bar={}
function bar:OnLoad()
    self:Setup()
end
function bar:GetUnit()
    return self.unit or self:GetParent():GetParent().unit or "player"
end
function bar:SetTooltip(title,body)
    self.tooltipTitle,self.tooltip=title,body
    self:SetScript("OnEnter",title and body and self.OnEnter or nil)
    self:SetScript("OnLeave",title and body and self.OnLeave or nil)
end
function bar:SetPowerTokens(...)
    local tokens={}
    for i=1,select("#",...) do tokens[select(i,...)]=true end
    self.powerTokens=tokens
end
function bar:UsesPowerToken(token)
    return self.powerTokens and self.powerTokens[token]
end
function bar:OnEvent(event,unit,token)
    if event=="UNIT_POWER_FREQUENT" then
        if unit~=self:GetUnit() then return false end
        if not self:UsesPowerToken(token) then return true end
    elseif event=="PLAYER_TALENT_UPDATE" then
        self:Setup()
    elseif event~="PLAYER_ENTERING_WORLD" and event~="UNIT_DISPLAYPOWER" then
        return false
    end
    self:UpdatePower()
    return true
end
function bar:OnEnter()
    GameTooltip:SetOwner(self,"ANCHOR_BOTTOMRIGHT")
    GameTooltip:SetText(self.tooltipTitle,1,1,1)
    GameTooltip:AddLine(self.tooltip,nil,nil,nil,true)
    GameTooltip:Show()
end
function bar:OnLeave()
    GameTooltip:Hide()
end
function bar:ShouldShowBar()
    local _,class=UnitClass("player")
    local spec=C_SpecializationInfo.GetSpecialization()
    return self.class==class and (not self.spec or self.spec==spec)
end
function bar:Setup()
    local _,class=UnitClass("player")
    local show=self:ShouldShowBar()
    if self.class==class then
        if show then
            PlayerFrame.classPowerBar=self
            self:RegisterUnitEvent("UNIT_POWER_FREQUENT","player")
            self:RegisterEvent("PLAYER_ENTERING_WORLD")
            self:RegisterEvent("UNIT_DISPLAYPOWER")
        else
            self:UnregisterEvent("UNIT_POWER_FREQUENT")
            self:UnregisterEvent("PLAYER_ENTERING_WORLD")
            self:UnregisterEvent("UNIT_DISPLAYPOWER")
        end
        self:RegisterEvent("PLAYER_TALENT_UPDATE")
    end
    self:SetShown(show)
    return show
end
local function fade(frame,texture,target,on)
    local current=texture:GetAlpha()
    frame.Fadein:Stop()
    frame.Fadeout:Stop()
    texture:SetAlpha(current)
    frame.on=on
    if on and current>=target or not on and current<=target then return end
    if texture:IsVisible() then
        local group=on and frame.Fadein or frame.Fadeout
        group.AlphaAnim:SetFromAlpha(current)
        group:Play()
    else
        texture:SetAlpha(target)
    end
end
function bar:TurnOn(frame,texture,target)
    fade(frame,texture,target,true)
end
function bar:TurnOff(frame,texture,target)
    fade(frame,texture,target,false)
end
for key,fn in pairs(bar) do
    local path="ClassPowerBar."..key
    if st.generated[path] and ClassPowerBar[key]==st.generated[path] then
        ClassPowerBar[key]=fn
        st.generated[path],st.installedFrom[path]=nil,"fake_classpower.lua"
        installed[#installed+1]=path
    end
end
