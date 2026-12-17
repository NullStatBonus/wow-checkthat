-- SharedXML ThreeSliceButtonTemplate, SharedTooltipTemplates, BulletPoint and SharedBasicControls.
local st,installed=...
local function bind(name,methods)
    local t=name and rawget(_G,name) or (not name and _G)
    if not t then return end
    for key,fn in pairs(methods) do
        local path=name and name.."."..key or key
        if st.generated[path] and t[key]==st.generated[path] then
            t[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_slicebuttons.lua"
            installed[#installed+1]=path
        end
    end
end
local button={}
function button:GetLeftAtlasName() return self.atlasName.."-Left" end
function button:GetRightAtlasName() return self.atlasName.."-Right" end
function button:GetCenterAtlasName() return "_"..self.atlasName.."-Center" end
function button:GetHighlightAtlasName() return self.atlasName.."-Highlight" end
function button:InitButton()
    self.leftAtlasInfo=C_Texture.GetAtlasInfo(self:GetLeftAtlasName())
    self.rightAtlasInfo=C_Texture.GetAtlasInfo(self:GetRightAtlasName())
    self:SetHighlightAtlas(self:GetHighlightAtlasName())
end
function button:UpdateScale()
    local scale=self:GetHeight()/self.leftAtlasInfo.height
    self.Left:SetScale(scale)
    self.Right:SetScale(scale)
    local w=self:GetWidth()/scale
    local l,r=self.leftAtlasInfo.width,self.rightAtlasInfo.width
    if l+r>w then
        -- Trim the larger end first, then split the remaining space equally.
        local a=math.min(l,math.max(w-r,w/2))
        self.Left:SetTexCoord(0,a/l,0,1)
        self.Right:SetTexCoord(1-(w-a)/r,1,0,1)
        l,r=a,w-a
    else
        self.Left:SetTexCoord(0,1,0,1)
        self.Right:SetTexCoord(0,1,0,1)
    end
    self.Left:SetWidth(l)
    self.Right:SetWidth(r)
end
function button:UpdateButton(state)
    state=state or self:GetButtonState()
    if not self:IsEnabled() then state="DISABLED" end
    local suffix=state=="DISABLED" and "-Disabled" or state=="PUSHED" and "-Pressed" or ""
    self.Left:SetAtlas(self:GetLeftAtlasName()..suffix,true)
    self.Center:SetAtlas(self:GetCenterAtlasName()..suffix)
    self.Right:SetAtlas(self:GetRightAtlasName()..suffix,true)
    self:UpdateScale()
end
function button:OnMouseDown() self:UpdateButton("PUSHED") end
function button:OnMouseUp() self:UpdateButton("NORMAL") end
bind("ThreeSliceButtonMixin",button)
local disabled={}
function disabled:OnEnter()
    if self:IsEnabled() then return end
    local text,anchor=self:GetDisabledTooltip()
    if text~=nil then GameTooltip_ShowDisabledTooltip(GetAppropriateTooltip(),self,text,anchor) end
end
function disabled:OnLeave() GetAppropriateTooltip():Hide() end
function disabled:GetDisabledTooltip() return self.disabledTooltip,self.disabledTooltipAnchor end
function disabled:SetDisabledTooltip(text,anchor) self.disabledTooltip,self.disabledTooltipAnchor=text,anchor end
function disabled:SetDisabledState(value,text,anchor)
    self:SetEnabled(not value)
    self:SetDisabledTooltip(text,anchor)
end
bind("DisabledTooltipButtonMixin",disabled)

local bullet={}
function bullet:MarkDirty() self.dirty=true end
function bullet:IsDirty() return self.dirty end
function bullet:SetContent(content)
    self.Text:SetText(content)
    self:UpdateHeight()
    self:MarkDirty()
end
function bullet:UpdateHeight()
    self:SetHeight(self:GetEffectiveHeight())
    self:GetParent():MarkDirty()
    if self.Text:IsRectValid() then self.dirty=false else self:MarkDirty() end
end
function bullet:OnUpdate()
    if self:IsDirty() and self:IsRectValid() then self:UpdateHeight() end
end
function bullet:GetEffectiveHeight() return self.Text:GetHeight(true) end
bind("BulletPointMixin",bullet)
function bullet:OnLoad()
    self.Text:ClearAllPoints()
    self.Text:SetPoint("TOPLEFT",self.Texture,"TOPRIGHT",self.bulletPointTextureOffset,0)
    self.Text:SetPoint("TOPRIGHT",self,"TOPRIGHT")
end
function bullet:GetEffectiveHeight()
    return math.max(self.Texture:GetHeight(),BulletPointMixin.GetEffectiveHeight(self))
end
bind("BulletPointWithTextureMixin",bullet)

local dialog={}
local info={
    ParchmentTop={formatString="%s-Top",useAtlasSize=true},
    ParchmentMiddle={formatString="%s-Middle",useAtlasSize=false},
    ParchmentBottom={formatString="%s-Bottom",useAtlasSize=true},
}
function dialog:OnLoad()
    NineSliceUtil.ApplyUniqueCornersLayout(self.Border,self.nineSliceTextureKit)
    SetupTextureKitsFromRegionInfo(self.parchmentTextureKit,self.Contents,info)
    self:SetPoint("TOP",UIParent,"TOP",0,self.topYOffset)
    self.Contents.ParchmentTop:SetPoint("TOP",self,"TOP",self.parchmentXOffset,-self.parchmentYPaddingTop)
    self.Contents.ParchmentBottom:SetPoint("BOTTOM",self,"BOTTOM",self.parchmentXOffset,self.parchmentYPaddingBottom)
    local bg=self.CenterBackground
    if self.centerBackgroundTexture then
        local x,y=self.centerBackgroundXPadding,self.centerBackgroundYPadding
        bg:SetPoint("TOPLEFT",self,"TOPLEFT",x,-y)
        bg:SetPoint("BOTTOMRIGHT",self,"BOTTOMRIGHT",-x,y)
        bg:SetAtlas(self.centerBackgroundTexture)
        bg:Show()
    else bg:Hide() end
end
function dialog:OnShow()
    local parent=GetAppropriateTopLevelParent()
    self.Underlay:SetPoint("TOPLEFT",parent,"TOPLEFT")
    self.Underlay:SetPoint("BOTTOMRIGHT",parent,"BOTTOMRIGHT")
    self.Underlay:SetFrameLevel(self:GetFrameLevel()-1)
    self.Underlay:SetShown(self.showUnderlay)
end
function dialog:Display(title,description,cvar)
    self.Contents.Title:SetText(title:upper())
    self.Contents.Description:SetText(description)
    self.Contents.DescriptionDuplicate:SetText(description)
    self:Show()
    self.onCloseCvar=cvar
end
function dialog:OnCloseClick()
    if self.onCloseCvar then SetCVar(self.onCloseCvar,"1") end
    PlaySound(SOUNDKIT.IG_MAINMENU_CLOSE)
    self:Hide()
end
bind("BaseNineSliceDialogMixin",dialog)
bind(nil,{BaseNineSliceDialog_OnCloseClick=function(b) b:GetParent():GetParent():OnCloseClick() end})
