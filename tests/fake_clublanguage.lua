local st,installed=...
if not rawget(_G,"CommunitiesLanguageDropdownMixin") then return end
local function bind(name,methods)
    local target=name and rawget(_G,name) or _G
    for key,fn in pairs(methods) do
        local path=name and name.."."..key or key
        if st.generated[path] and target[key]==st.generated[path] then
            target[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_clublanguage.lua"
            installed[#installed+1]=path
        end
    end
end

-- Blizzard_SharedXMLBase/LocaleUtil.lua. Only Forever has GetLocaleDisplayName.
bind("LocaleUtil",{
    GetLanguageAtlas=function(name) return string.format("Lang-Regions-%s",name) end,
    GetLanguageRestartAtlas=function(name) return string.format("lang-alert-%s",name) end,
    GetLocaleDisplayName=function(name)
        name=string.upper(name)
        return _G["LOCALE_DISPLAY_NAME_"..name] or _G["LFG_LIST_LANGUAGE_"..name] or name
    end,
})

-- Blizzard_Communities/CommunitiesLanguage.lua. Current locale lookup uses
-- the restricted list, whereas the recruitment menu requests every locale.
local function setAtlas(texture,locale)
    texture:SetAtlas(LocaleUtil.GetLanguageAtlas(locale.localeName),TextureKitConstants.UseAtlasSize)
end
bind(nil,{
    CommunitiesGetCurrentLocale=function()
        local current=GetCVar("textLocale")
        local locales=GetAvailableLocaleInfo()
        for _,locale in ipairs(locales) do
            if locale.localeName==current then return locale end
        end
        return locales[1]
    end,
    CommunitiesAddLanguageInitializer=function(description,locale)
        description:AddInitializer(function(button)
            button.fontString:Hide()
            local icon=button:AttachTexture()
            icon:SetPoint("LEFT",button.leftTexture1,"RIGHT",8,-2)
            setAtlas(icon,locale)
        end)
    end,
})
local dropdown={}
function dropdown:SetLocale(id)
    self.currentLocaleId=id
    C_ClubFinder.SetRecruitmentLocale(id)
end
function dropdown:IsLocale(id) return self.currentLocaleId==id end
function dropdown:SetupMenu(id)
    self:SetLocale(id or CommunitiesGetCurrentLocale().localeId)
    self:SetSelectionText(function(selections)
        if #selections==0 then
            self.Text:Show()
            self.Language:Hide()
        else
            setAtlas(self.Language,selections[1].data)
            self.Language:Show()
            self.Text:Hide()
        end
        return nil
    end)
    DropdownButtonMixin.SetupMenu(self,function(_,root)
        root:SetTag("MENU_COMMUNITIES_LANGUAGE")
        local function checked(locale) return self:IsLocale(locale.localeId) end
        local function choose(locale) self:SetLocale(locale.localeId,not self:IsLocale(locale)) end
        for _,locale in pairs(GetAvailableLocaleInfo(true)) do
            local radio=root:CreateRadio("",checked,choose,locale)
            CommunitiesAddLanguageInitializer(radio,locale)
        end
    end)
end
function dropdown:OnButtonStateChanged()
    WowStyle1DropdownMixin.OnButtonStateChanged(self)
    if self:IsEnabled() then self.Language:SetVertexColor(1,1,1)
    else self.Language:SetVertexColor(DISABLED_FONT_COLOR:GetRGB()) end
end
bind("CommunitiesLanguageDropdownMixin",dropdown)
