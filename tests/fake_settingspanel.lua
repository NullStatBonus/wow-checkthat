-- The stock settings panel (Blizzard_Settings_Shared/Blizzard_SettingsPanel.xml). The census frame has the children but not the mixins and
-- scripts, so this file gives it both and runs its OnLoad. Opening a category then shows the panel, its category list and its rows.
local st,installed,era=...
local function bind(name,methods)
    local t=rawget(_G,name)
    for key,fn in pairs(t and methods or {}) do
        local path=name.."."..key
        if st.generated[path] and t[key]==st.generated[path] then
            t[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_settingspanel.lua"
            installed[#installed+1]=path
        end
    end
end
-- Blizzard_SharedXML: Shared/Tabs/MinimalTab.lua, NewFeatureLabel.lua and Shared/Slider/MinimalSlider.lua.
local tab={}
function tab:OnLoad()
    SelectableButtonMixin.OnLoad(self)
    self.Text:SetText(self.tabText)
    self:SetWidth(self.Text:GetStringWidth()+40)
    self:OnSelected(false)
end
function tab:OnSelected(selected) -- without the artwork and the hover colors
    self.Text:SetPoint("BOTTOM",0,selected and 6 or 4)
    self.Text:SetFontObject(selected and "GameFontHighlightSmall" or "GameFontNormalSmall")
end
bind("MinimalTabMixin",tab)
bind("NewFeatureLabelMixin",{OnLoad=function(self)
    for _,label in ipairs({self.BGLabel,self.Label}) do
        label:SetTextToFit(self.label)
        label:SetJustifyH(self.justifyH)
    end
end})
bind("MinimalSliderMixin",{OnLoad=function(self) self:SetObeyStepOnDrag(self.obeyStepOnDrag) end})

-- GameplaySettingsGroup.lua. The census drops keys with a space ("Action Bars"), and the category list sorts by these numbers.
local order=rawget(_G,"CUSTOM_GAMEPLAY_SETTINGS_ORDER")
for label,position in pairs(order and {ACTIONBARS_LABEL=9,GAMEPAD_LABEL=12,PING_SYSTEM_LABEL=13,ADVANCED_OPTIONS_LABEL=15} or {}) do
    local name=rawget(_G,label)
    if name and order[name]==nil and (label=="ACTIONBARS_LABEL" or not era) then order[name]=position end
end

local panel,model=SettingsPanel,st.settingsModel
if not (panel and model and rawget(_G,"SettingsPanelMixin") and rawget(_G,"MinimalTabMixin")) then return end
local function wire(frame,...)
    for i=1,select("#",...) do
        for key,value in pairs((select(i,...))) do frame[key]=value end
    end
end
local function scripts(frame,...)
    for i=1,select("#",...) do
        local name=select(i,...)
        frame:SetScript(name,function(self,...) return self[name](self,...) end)
    end
end
-- The census knows these buttons only as frames. Make them as the XML does, so that they take clicks and have the button methods.
local function button(parent,key,template,width,height,values)
    local old=parent[key]
    local b=CreateFrame("Button",nil,parent,template)
    b:SetSize(width,height)
    for k,v in pairs(values or {}) do b[k]=v end
    old:Hide()
    old:SetParent(nil)
    parent[key]=b
    return b
end
local list,rows=panel.CategoryList,panel.Container.SettingsList
local game=button(panel,"GameTab","MinimalTabTemplate",0,37,{tabText=SETTINGS_TAB_GAME,categorySet=1})
local addons=button(panel,"AddOnsTab","MinimalTabTemplate",0,37,{tabText=SETTINGS_TAB_ADDONS,categorySet=2})
for _,b in ipairs({game,addons}) do b:OnLoad() end -- again, now that the text is known
game:SetPoint("TOPLEFT",32,-27)
addons:SetPoint("TOPLEFT",game,"TOPRIGHT",5,0)
button(panel,"CloseButton","UIPanelButtonTemplate",96,22):SetPoint("BOTTOMRIGHT",-16,16)
button(panel,"ApplyButton","UIPanelButtonTemplate",96,22):SetPoint("RIGHT",panel.CloseButton,"LEFT",-2,0)
button(rows.Header,"DefaultsButton","UIPanelButtonTemplate",96,22):SetPoint("TOPRIGHT",-36,-16)
button(panel,"ClosePanelButton","UIPanelCloseButtonDefaultAnchors",32,32)
wire(list,SettingsCategoryListMixin)
wire(rows,SettingsListMixin)
for _,owner in ipairs({list,rows}) do
    wire(owner.ScrollBox,ScrollBoxListMixin)
    wire(owner.ScrollBar,ScrollBarMixin)
    owner.ScrollBar.thumbAnchor="TOP" -- MinimalScrollBar.xml
    owner.ScrollBox:OnLoad()
    owner.ScrollBar:OnLoad()
    owner:OnLoad()
end
wire(panel,SettingsPanelMixin)
local settings=rawget(panel,"settings") -- the game's own settings register before this file runs
panel:OnLoad()
for obj,cat in pairs(settings or {}) do panel.settings[obj]=cat end
setmetatable(panel.categoryLayouts,{__index=function(_,cat) return cat.layout end})
scripts(panel,"OnEvent","OnShow","OnHide")
local setLayout=panel.SetCurrentLayout
function panel:SetCurrentLayout(layout) setLayout(self,layout); model.setLayout(layout) end -- the rows' initializers read the model's layout
-- The game's own categories come before every addon category, and OnShow selects the first. Here they have a name and no rows.
-- One rebuild of the list for all of them.
local names,rebuild={},list.CreateCategories
list.CreateCategories=function() end
for name in pairs(order or {}) do names[#names+1]=name end
table.sort(names,function(a,b) return order[a]<order[b] end)
list:GetOrCreateGroup(SETTING_GROUP_GAMEPLAY,1)
for _,name in ipairs(names) do
    local cat=Settings.CreateCategory(name)
    cat:SetOrder(order[name])
    panel.categoryLayouts[cat]=CreateVerticalLayout()
    list:AddCategory(cat,SETTING_GROUP_GAMEPLAY)
end
list.CreateCategories=rebuild
list:CreateCategories()
model.list=list -- from now on, a registered category goes in the list
