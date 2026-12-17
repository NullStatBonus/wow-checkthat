-- Blizzard_AccessibilityTemplates/{Classic,Mainline}/AccessibilityTemplates.lua.
local st,installed,era=...
local function hook() end
local function bind(name,methods)
    local target=rawget(_G,name)
    if not target then return end
    for key,fn in pairs(methods) do
        local path=name.."."..key
        if fn==hook then
            st.clientHooks=st.clientHooks or {}
            st.clientHooks[path]=true
        end
        if st.generated[path] and target[key]==st.generated[path] then
            target[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_accessibility.lua"
            installed[#installed+1]=path
        end
    end
end
local theme={}
function theme:UIThemeContainerFrame_OnPreLoad()
    self.cvar="questTextContrast"
    self.fontStrings,self.frames={},{}
end
function theme:UIThemeContainerFrame_OnPreShow()
    self:RegisterEvent("CVAR_UPDATE")
    self:RegisterEvent("VARIABLES_LOADED")
end
function theme:UIThemeContainerFrame_OnPostHide()
    self:UnregisterEvent("CVAR_UPDATE")
    self:UnregisterEvent("VARIABLES_LOADED")
end
function theme:UIThemeContainerFrame_OnPostEvent(event,cvar,value)
    if event=="VARIABLES_LOADED" then self:UpdateTheme(self:GetCVarValue())
    elseif event=="CVAR_UPDATE" then self:CheckUpdateTheme(cvar,value) end
end
function theme:CheckUpdateTheme(cvar,value)
    if cvar==self.cvar then self:UpdateTheme(value) end
end
function theme:GetCVarValue() return GetCVarNumberOrDefault(self.cvar) end
function theme:IsDarkMode(value) return QuestTextContrast.UseLightText(value) end
function theme:UpdateTheme(value)
    value=tonumber(value or self:GetCVarValue())
    self:UpdateFontStrings(value)
    self:UpdateFrames(value)
    self:UpdateBackground(value)
end
function theme:UpdateFontStrings(value)
    local dark=self:IsDarkMode(value)
    local color=dark and STONE_MATERIAL_TEXT_COLOR or PARCHMENT_MATERIAL_TEXT_COLOR
    for font in pairs(self.fontStrings) do
        font:SetFixedColor(dark)
        font:SetTextColor(color:GetRGB())
    end
end
function theme:UpdateFrames(value)
    local dark=self:IsDarkMode(value)
    for frame in pairs(self.frames) do frame:UpdateTheme(dark) end
end
function theme:UpdateBackground()
    if self.backgroundTexture then
        self.backgroundTexture:SetAtlas(QuestTextContrast.GetTextureKitBackgroundAtlas(self.textureKit),TextureKitConstants.UseAtlasSize)
    end
end
function theme:RegisterObject(container,obj) container[obj]=true end
function theme:RegisterObjects(container,...)
    for i=1,select("#",...) do self:RegisterObject(container,(select(i,...))) end
end
function theme:RegisterFontString(font) self:RegisterObject(self.fontStrings,font) end
function theme:RegisterFontStrings(...) self:RegisterObjects(self.fontStrings,...) end
function theme:RegisterFrame(frame) self:RegisterObject(self.frames,frame) end
function theme:RegisterFrames(...) self:RegisterObjects(self.frames,...) end
function theme:RegisterBackgroundTexture(texture,kit)
    self.backgroundTexture,self.textureKit=texture,kit
end
if era then
    -- Classic defines empty compatibility hooks for the subset it exports.
    for key in pairs(theme) do theme[key]=UIThemeContainerMixin[key] and hook or nil end
end
bind("UIThemeContainerMixin",theme)
-- AccessibilityIntrinsics.xml runs its own handlers alongside addon scripts.
st.frames.eventTypes.UIThemeContainerFrame={name="UIThemeContainerFrame",type="UIThemeContainerFrame",intrinsic=true,
    mixin={"UIThemeContainerMixin"},scripts={
        {handler="OnLoad",method="UIThemeContainerFrame_OnPreLoad",intrinsicOrder="precall"},
        {handler="OnShow",method="UIThemeContainerFrame_OnPreShow",intrinsicOrder="precall"},
        {handler="OnHide",method="UIThemeContainerFrame_OnPostHide",intrinsicOrder="postcall"},
        {handler="OnEvent",method="UIThemeContainerFrame_OnPostEvent",intrinsicOrder="postcall"},
    }}

-- Blizzard_AccessibilityTemplates/UserScaledElementTemplates.lua
local element={}
function element:OnLoad_UserScaledElement() TextSizeManager:RegisterObject(self) end
function element:UpdateWidth() TextSizeManager:UpdateObject(self) end
function element:GetWeightedScale(context,scale,info)
    info,scale=info or self,scale or TextSizeManager:GetScale()
    if context=="width" or (context=="height" and info.useScaleWeightForHeight) then
        return TextSizeManager:GetWeightedScale(scale,info)
    end
    return scale
end
function element:GetScaledDesiredDimension(context,value,scale,info)
    if value then return value*self:GetWeightedScale(context,scale,info) end
end
function element:SetDesiredWidth(width)
    self.desiredWidth=width
    TextSizeManager:UpdateObject(self)
end
function element:GetDesiredWidth(info) return self.desiredWidth or (info and info.baseWidth) end
function element:GetDesiredHeight(info) return info and info.baseHeight end
function element:GetScaledDesiredWidth(scale,info)
    info=info or self
    local width=self:GetScaledDesiredDimension("width",self:GetDesiredWidth(info),scale,info)
    if not era and info.maxWidth then return math.min(width,info.maxWidth) end
    return width
end
function element:GetScaledDesiredHeight(scale,info)
    info=info or self
    return self:GetScaledDesiredDimension("height",self:GetDesiredHeight(info),scale,info)
end
function element:OnTextScaleUpdated(scale,info)
    local width=self:GetScaledDesiredWidth(scale,info)
    if width then self:SetWidth(width) end
    local height=self:GetScaledDesiredHeight(scale,info)
    if height then self:SetHeight(height) end
end
bind("UserScaledElementMixin",element)

-- Blizzard_SettingsDefinitions_Shared/AccessibilitySettingsPreview.lua
local preview={UpdatePreview=hook}
function preview:SetValueAccessor(accessor) self.accessor=accessor end
function preview:GetValue() return self.accessor() end
function preview:RegisterWithSettingInitializer(initializer)
    initializer.OnShow=function() self:Show() end
    initializer.OnHide=function() self:Hide() end
end
function preview:OnShow() self:UpdatePreview(self:GetValue()) end
bind("AccessibilitySettingsPreviewMixin",preview)
-- Blizzard_SettingsDefinitions_Frame/{Classic,Camelot}/AccessibilityOverrides.lua
local function photosensitivity(category)
    local _,init=Settings.SetupCVarCheckbox(category,"overrideScreenFlash",ALTERNATE_SCREEN_EFFECTS,OPTION_TOOLTIP_ALTERNATE_SCREEN_EFFECTS)
    init:AddSearchTags(ALTERNATE_SCREEN_EFFECTS_SEARCH_TAG)
    init:AddSearchTags(MOTION_SICKNESS_CHECKBOX)
end
bind("AccessibilityOverrides",{CreateArachnophobiaSetting=hook,CreatePhotosensitivitySetting=era and hook or photosensitivity})

-- Blizzard_SharedXML/Spinner.lua. Guild rename registers these for contrast changes.
local spinner={}
function spinner:OnShow()
    if self.Shadow then
        self.Shadow:SetAlpha(self:GetShadowAlpha())
        self:UpdateShadowSize()
        self:SetScript("OnSizeChanged",self.OnSizeChanged)
    end
    self.Anim:Restart()
end
function spinner:OnHide()
    self:SetScript("OnSizeChanged",nil)
    self.Anim:Stop()
end
function spinner:OnSizeChanged() self:UpdateShadowSize() end
function spinner:SetDesaturated(value)
    self.Ring:SetDesaturated(value)
    self.Sparks:SetDesaturated(value)
    if self.Shadow then self.Shadow:SetDesaturated(value) end
end
function spinner:GetShadowAlpha() return self.shadowAlpha or .5 end
function spinner:SetShadowEnabled(enabled)
    if self.shadowEnabled==enabled then return end
    self.shadowEnabled=enabled
    if enabled and not self.Shadow then
        self.Shadow=self:CreateTexture(nil,"BACKGROUND")
        self.Shadow:SetAtlas("Spinner_Shadow",TextureKitConstants.UseAtlasSize)
        self.Shadow:SetAlpha(self:GetShadowAlpha())
        self.Shadow:SetPoint("CENTER")
    end
    self:UpdateShadowSize()
    if self.Shadow then self.Shadow:SetShown(enabled) end
end
function spinner:UpdateShadowSize()
    if not self.Shadow then return end
    if not self.shadowSizeScalar then
        local ring=C_Texture.GetAtlasInfo(self.Ring:GetAtlas())
        local shadow=C_Texture.GetAtlasInfo(self.Shadow:GetAtlas())
        self.shadowSizeScalar=shadow.width/ring.width
    end
    local w,h=self:GetSize()
    self.Shadow:SetSize(w*self.shadowSizeScalar,h*self.shadowSizeScalar)
end
function spinner:UpdateTheme(dark) self:SetShadowEnabled(not dark) end
bind("SpinnerMixin",spinner)
bind("SpinnerWithShadowMixin",{SpinnerWithShadow_OnLoad=function(self) self:SetShadowEnabled(true) end})
function st.setupSpinner(f)
    f:SetSize(142,142)
    f.Ring:SetAtlas("Spinner_Ring")
    f.Sparks:SetAtlas("Spinner_Sparks")
end
if era then return end

local button=Mixin({},element)
function button:OnLoad()
    self:OnLoad_UserScaledElement()
    self:ReanchorTextForScale()
end
function button:ReanchorTextForScale(scale,info)
    self.Text:ClearAllPoints()
    local inset=(self.baseButtonTextInset or 0)*self:GetWeightedScale("width",scale,info)
    self.Text:SetPoint("LEFT",inset,0)
    self.Text:SetPoint("RIGHT",-inset,0)
end
function button:SetText(text)
    self.Text:SetText(text)
    self:UpdateWidth()
end
function button:TryRecalculateDesiredWidth(scale)
    local width=self.Text:GetUnboundedStringWidth()/scale+2*(self.baseButtonTextInset or 0)
    self.desiredWidth=math.max(self.baseWidth,width)
end
function button:OnTextScaleUpdated(scale,info)
    self:TryRecalculateDesiredWidth(scale)
    UserScaledElementMixin.OnTextScaleUpdated(self,scale,info)
    self:ReanchorTextForScale(scale,info)
end
bind("UserScaledButtonFitToTextMixin",button)
local function contributingHeight(frame)
    local height=frame.additionalHeight or 0
    for _,region in ipairs({frame:GetRegions()}) do
        if region:IsObjectType("FontString") and region.heightContributing then height=height+region:GetFontHeight() end
    end
    for _,child in ipairs({frame:GetChildren()}) do height=height+contributingHeight(child) end
    return height
end
bind("UserScaledFrameByHeightMixin",{
    OnLoad_UserScaledByHeight=element.OnLoad_UserScaledElement,
    OnTextScaleUpdated=function(self) self:SetHeight(contributingHeight(self)) end,
})

-- Blizzard_SettingsDefinitions_Shared/Mainline/TextSizePreview.lua and XML
local font=Mixin({},preview)
function font:UpdatePreview(value)
    self.TitleText:SetFontHeight(TextSizeManager:GetResizedFontHeight("UserScaledFontHeader",value))
    self.BodyText:SetFontHeight(TextSizeManager:GetResizedFontHeight("UserScaledFontBody",value))
    self:Layout()
end
bind("AccessibilityFontPreviewMixin",font)
function st.setupAccessibilityFontPreview(panel)
    if not panel then return end
    local f=CreateFrame("Frame",nil,panel,"TooltipBackdropTemplate, ResizeLayoutFrame")
    panel.AccessibilityFontPreview=f
    f:Hide()
    f:SetFrameStrata("TOOLTIP")
    f:SetSize(200,250)
    f:SetPoint("CENTER",panel,"RIGHT")
    f.Spacer=f:CreateTexture(nil,"ARTWORK")
    f.Spacer:SetSize(20,20)
    f.Spacer:SetPoint("TOPLEFT")
    local function text(style,label)
        local region=f:CreateFontString(nil,"ARTWORK",style)
        region:SetJustifyH("LEFT")
        region:SetWidth(250)
        region:SetText(label)
        return region
    end
    f.TitleText=text("UserScaledFontHeader",TEXT_SCALE_PREVIEW_TITLE)
    f.TitleText:SetPoint("TOPLEFT",f.Spacer,"BOTTOMRIGHT")
    f.BodyText=text("UserScaledFontBody",TEXT_SCALE_PREVIEW_BODY)
    f.BodyText:SetPoint("TOPLEFT",f.TitleText,"BOTTOMLEFT",0,-10)
    f.BottomSpacer=f:CreateTexture(nil,"ARTWORK")
    f.BottomSpacer:SetSize(20,20)
    f.BottomSpacer:SetPoint("TOPLEFT",f.BodyText,"BOTTOMRIGHT")
    Mixin(f,AccessibilityFontPreviewMixin)
    f:SetScript("OnShow",f.OnShow)
end
st.setupAccessibilityFontPreview(rawget(_G,"SettingsPanel"))
