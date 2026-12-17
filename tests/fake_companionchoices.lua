-- Blizzard_DelvesCompanionConfiguration, Forever. Trait trees and spell data
-- are provided by the active fixture.
local st,installed,era=...
if era then return end
local function hook() end
local function bind(name,methods)
    local target=name and _G[name] or _G
    for key,fn in pairs(methods) do
        local path=name and name.."."..key or key
        if fn==hook then
            st.clientHooks=st.clientHooks or {}
            st.clientHooks[path]=true
        end
        if st.generated[path] and target[key]==st.generated[path] then
            target[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_companionchoices.lua"
            installed[#installed+1]=path
        end
    end
end
local function companion() return DelvesCompanionConfigurationFrame.playerCompanionID or nil end
local function tooltip(frame,data,x)
    GameTooltip:SetOwner(frame,"ANCHOR_RIGHT",x,-30)
    if data.spellID then GameTooltip:SetSpellByID(data.spellID,false)
    elseif data.name and data.description then
        GameTooltip_SetTitle(GameTooltip,data.name)
        GameTooltip_AddNormalLine(GameTooltip,data.description)
    end
    if data.tooltipError then GameTooltip_AddErrorLine(GameTooltip,data.tooltipError) end
    GameTooltip:Show()
end
local function link(config,id,spell)
    local entry=C_Traits.GetEntryInfo(config,id)
    local condition=entry and C_Traits.GetConditionInfo(config,entry.conditionIDs[1])
    if not condition then return false end
    local rarity=C_DelvesUI.GetCurioRarityByTraitCondAccountElementID(condition.traitCondAccountElementID)
    ChatFrameUtil.InsertLink(C_DelvesUI.GetCurioLink(spell,rarity))
    return true
end
local function hideNew(b)
    if b.NewLabel:IsShown() then b.NewLabel:Hide(); b.NewGlowHighlight:Hide() end
end
local function needsSupplies()
    local _,_,distance=ClosestUnitPosition(207283)
    return C_PartyInfo.IsDelveInProgress() and (not distance or distance>10)
end
local function sortNames(a,b) return strcmputf8i(a.name,b.name)<0 end
local slot={}
function slot:OnLoad()
    local view=CreateScrollBoxListLinearView(1,0,0,0,0,1)
    view:SetElementFactory(function(factory,node)
        factory("CompanionConfigListButtonTemplate",function(b)
            b.data={configID=self.configID,selectionNodeID=self.selectionNodeID,entryID=node.entryID,spellID=node.spellID,
                name=node.name,description=node.description,isUnseen=node.isUnseen}
            if node.atlas then b.Icon:SetAtlas(node.atlas); b.Border:Hide()
            elseif node.textureID then b.Icon:SetTexture(node.textureID) end
            b.Name:SetText(node.name)
            b.selected=node.selected
            if node.borderColor then b.Border:SetVertexColor(node.borderColor:GetRGB())
            else b.Border:SetVertexColor(1,1,1) end
        end)
    end)
    self.OptionsList.ScrollBox:Init(view)
    EventRegistry:RegisterCallback("CompanionConfiguration.ListShown",self.Hide,self.OptionsList)
    EventRegistry:RegisterCallback("CompanionConfigListButton.Commit",self.Refresh,self)
    self.selectionNodeID=self:GetSelectionNodeID()
    self:SetSeenCurios()
end
function slot:GetSlotLabelText()
    if self.type=="Role" then return DELVES_CONFIG_SLOT_LABEL_COMBAT_ROLE end
    if self.type=="Utility" then return DELVES_CONFIG_SLOT_UTILITY_CURIO end
    if self.type=="Combat" then return DELVES_CONFIG_SLOT_COMBAT_CURIO end
    if self.type=="Flavor" then return C_DelvesUI.GetFlavorNodeNameForCompanion(companion()) end
end
function slot:GetSelectionNodeID()
    if self.type=="Role" then return C_DelvesUI.GetRoleNodeForCompanion(companion()) end
    if self.type=="Utility" or self.type=="Combat" then return C_DelvesUI.GetCurioNodeForCompanion(Enum.CurioType[self.type],companion()) end
    if self.type=="Flavor" then return C_DelvesUI.GetFlavorNodeForCompanion(companion()) end
end
function slot:SetSeenCurios()
    C_Timer.After(.5,function()
        self.configID=C_Traits.GetConfigIDByTreeID(C_DelvesUI.GetTraitTreeForCompanion(companion()))
        if not self.configID or not self.type then return end
        local kind=Enum.CompanionConfigSlotTypes[self.type]
        self.selectionNodeInfo=C_Traits.GetNodeInfo(self.configID,self.selectionNodeID)
        local ids=self.selectionNodeInfo.entryIDs
        if #C_DelvesUI.GetUnseenCuriosBySlotType(kind,ids)>0 and not DelvesCompanionConfigurationFrame.unseenCuriosAcknowledged then return end
        C_DelvesUI.SaveSeenCuriosBySlotType(kind,ids)
    end)
end
function slot:OnShow()
    self:RegisterEvent("GLOBAL_MOUSE_DOWN")
    self.configID=C_Traits.GetConfigIDByTreeID(C_DelvesUI.GetTraitTreeForCompanion(companion()))
    self.NewLabel:Hide()
    self.NewGlowHighlight:Hide()
    self:Refresh()
end
function slot:OnHide() self:UnregisterEvent("GLOBAL_MOUSE_DOWN"); self.OptionsList:Hide() end
function slot:OnEvent(event)
    if event=="GLOBAL_MOUSE_DOWN" and self.OptionsList:IsShown() and not self:IsMouseOver() and not self.OptionsList:IsMouseOver() then
        self.OptionsList:Hide()
        hideNew(self)
    end
end
function slot:HasActiveEntry()
    if not self.selectionNodeInfo then return false end
    local entry=self.selectionNodeInfo.activeEntry
    return entry and entry.entryID
end
function slot:HasSelectionAndInfo()
    local id=self:HasActiveEntry()
    return id and self.selectionNodeOptions and self.selectionNodeOptions[id]
end
function slot:CheckToggleAllowed()
    local supplies=needsSupplies()
    self.toggleNotAllowed,self.tooltipError=false,nil
    if UnitAffectingCombat("player") then self.toggleNotAllowed,self.tooltipError=true,ERR_NOT_IN_COMBAT
    elseif supplies then self.toggleNotAllowed,self.tooltipError=true,DELVES_ERR_MUST_USE_SUPPLIES end
end
function slot:OnEnter()
    self:CheckToggleAllowed()
    local entry=self:HasSelectionAndInfo()
    if not self.toggleNotAllowed and entry then
        tooltip(self,{spellID=entry.overriddenSpellID or entry.spellID,name=entry.name,description=entry.description},-5)
    elseif self.toggleNotAllowed and self.tooltipError then tooltip(self,{tooltipError=self.tooltipError},-5) end
    self.HighlightTexture:Show()
    self.BorderHighlight:Show()
end
function slot:OnLeave() GameTooltip:Hide(); self.HighlightTexture:Hide(); self.BorderHighlight:Hide() end
function slot:OnMouseDown()
    if not self:IsEnabled() then return end
    local entry=self:HasSelectionAndInfo()
    if IsModifiedClick("CHATLINK") and entry and entry.spellID and link(self.configID,self:HasActiveEntry(),entry.spellID) then return end
    self:CheckToggleAllowed()
    if self.toggleNotAllowed then return end
    if self.OptionsList:IsShown() then
        self.OptionsList:Hide()
        hideNew(self)
    else
        EventRegistry:TriggerEvent("CompanionConfiguration.ListShown")
        self.OptionsList:Show()
        DelvesCompanionConfigurationFrame.unseenCuriosAcknowledged=true
        self:SetSeenCurios()
    end
end
function slot:BuildSelectionNodeOptions()
    self.selectionNodeOptions={}
    local node=self.selectionNodeInfo
    if not node then return end
    for _,id in ipairs(node.entryIDs) do
        local entry=C_Traits.GetEntryInfo(self.configID,id)
        if node.type==Enum.TraitNodeType.SubTreeSelection then
            local tree=C_Traits.GetSubTreeInfo(self.configID,entry.subTreeID)
            self.selectionNodeOptions[id]={name=tree.name,atlas=tree.iconElementID,description=tree.description}
        elseif node.type==Enum.TraitNodeType.Selection then
            local def=C_Traits.GetDefinitionInfo(entry.definitionID)
            local spellID=def.overriddenSpellID or def.spellID
            local spell=C_Spell.GetSpellInfo(spellID)
            self.selectionNodeOptions[id]={name=spell.name,textureID=spell.iconID,spellID=spellID}
        end
    end
end
local rarityQuality={}
for _,name in ipairs({"Common","Uncommon","Rare","Epic","EpicTier2"}) do
    rarityQuality[Enum.CurioRarity[name]]=Enum.ItemQuality[name=="EpicTier2" and "Epic" or name]
end
function slot:PopulateOptionsList()
    C_Timer.After(.5,function()
        local active=self:HasActiveEntry()
        local data=CreateDataProvider()
        for id,entry in pairs(self.selectionNodeOptions) do
            local rarity=Enum.CurioRarity.Common
            local extra=C_Traits.GetEntryInfo(self.configID,id)
            for _,key in ipairs(extra and extra.conditionIDs or {}) do
                local condition=C_Traits.GetConditionInfo(self.configID,key,true)
                if condition and condition.traitCondAccountElementID then
                    rarity=C_DelvesUI.GetCurioRarityByTraitCondAccountElementID(condition.traitCondAccountElementID)
                end
            end
            local color=ColorManager.GetColorDataForItemQuality(rarityQuality[rarity])
            data:Insert({entryID=id,name=entry.name,atlas=entry.atlas,textureID=entry.textureID,selected=active==id,
                spellID=entry.spellID,description=entry.description,isUnseen=not not tContains(self.unseenCurios,id),
                borderColor=color and color.color})
        end
        data:SetSortComparator(sortNames)
        self.OptionsList.ScrollBox:SetDataProvider(data)
        self.OptionsList:SetHeight(data:GetSize()*C_XMLUtil.GetTemplateInfo("CompanionConfigListButtonTemplate").height)
    end)
end
function slot:Refresh()
    self:SetEnabled(true)
    self.selectionNodeID=self:GetSelectionNodeID()
    local node=C_Traits.GetNodeInfo(self.configID,self.selectionNodeID)
    self.selectionNodeInfo=node
    self.Label:SetText(self:GetSlotLabelText())
    self:BuildSelectionNodeOptions()
    self.unseenCurios=C_DelvesUI.GetUnseenCuriosBySlotType(Enum.CompanionConfigSlotTypes[self.type],node.entryIDs)
    local entry=self:HasSelectionAndInfo()
    if not node.isVisible then
        local text=DELVES_CURIO_LOCKED
        for _,id in ipairs(node.conditionIDs) do
            local condition=C_Traits.GetConditionInfo(self.configID,id,true)
            if condition and condition.tooltipText then text=condition.tooltipText; break end
        end
        self:SetEnabled(false)
        self.Value:SetText(text)
        self.Value:SetTextColor(GRAY_FONT_COLOR:GetRGB())
        self.Label:SetTextColor(GRAY_FONT_COLOR:GetRGB())
        self.Border:SetAtlas("talents-node-pvp-locked")
        self.Texture:SetAtlas(nil)
        self.Texture:SetTexture(nil)
        self.HighlightTexture:SetAtlas(nil)
        self.HighlightTexture:SetTexture(nil)
    else
        self.Label:SetTextColor(WHITE_FONT_COLOR:GetRGB())
        local border=entry and "talents-node-choice-yellow" or "talents-node-pvp-green"
        self.Border:SetAtlas(border)
        self.BorderHighlight:SetAtlas(border)
        if entry then
            self.Value:SetTextColor(NORMAL_FONT_COLOR:GetRGB())
            self.Value:SetText(entry.name)
            for _,texture in ipairs({self.Texture,self.HighlightTexture}) do
                if entry.atlas then texture:SetAtlas(entry.atlas); texture:SetSize(62,68)
                elseif entry.textureID then texture:SetTexture(entry.textureID); texture:SetSize(50,55) end
            end
        else
            self.Value:SetText(GREEN_FONT_COLOR:WrapTextInColorCode(DELVES_CURIO_SLOT_EMPTY))
            self.Texture:SetAtlas(nil)
            self.Texture:SetTexture(nil)
            self.HighlightTexture:SetTexture(nil)
        end
        if #self.unseenCurios>0 then
            self.NewLabel:Show()
            self.NewGlowHighlight:Show()
            self.NewGlowHighlightAnimIn:Play()
        end
    end
    self:PopulateOptionsList()
    self:SetSeenCurios()
end
bind("CompanionConfigSlotTemplateMixin",slot)
bind("CompanionConfigSlotOptionsListMixin",{
    OnShow=function() PlaySound(MenuVariants.GetDropdownOpenSoundKit()) end,
    OnHide=function(self) hideNew(self:GetParent()); PlaySound(MenuVariants.GetDropdownCloseSoundKit()) end,
})
local row={}
function row:OnClick()
    local options=self:GetParent():GetParent():GetParent()
    if needsSupplies() or UnitAffectingCombat("player") then options:Hide(); return end
    local d=self.data
    if IsModifiedClick("CHATLINK") and d and d.spellID and d.entryID and d.configID and link(d.configID,d.entryID,d.spellID) then return end
    if C_Traits.SetSelection(d.configID,d.selectionNodeID,d.entryID) and C_Traits.IsReadyForCommit() and C_Traits.CommitConfig(d.configID) then
        PlaySound(SOUNDKIT.UI_CLASS_TALENT_NODE_SPEND_MAJOR)
        EventRegistry:TriggerEvent("CompanionConfigListButton.Commit")
    end
    options:Hide()
end
function row:OnEnter() tooltip(self,self.data,2) end
local function normalRow(self)
    self.Name:SetShadowColor(0,0,0,0)
    self.Name:SetTextColor((self.selected and NORMAL_FONT_COLOR or WHITE_FONT_COLOR):GetRGB())
    self.NewGlow:Hide()
end
function row:HideNewGlowIfShown() if self.NewGlow:IsShown() then normalRow(self) end end
function row:OnLeave()
    GameTooltip:Hide()
    if self.data.isUnseen then self.data.isUnseen=false end
    self:HideNewGlowIfShown()
end
function row:OnHide() self:HideNewGlowIfShown() end
function row:OnShow()
    if not self.data or not self.data.isUnseen then normalRow(self); return end
    self.Name:SetTextColor(WHITE_FONT_COLOR:GetRGB())
    self.Name:SetShadowColor(NEW_FEATURE_SHADOW_COLOR:GetRGBA())
    local width=self.Name:GetStringWidth()
    self.NewGlow:SetWidth(width*2)
    self.NewGlow:SetPoint("CENTER",self.Name,"LEFT",math.ceil(width/2+1),-1)
    self.NewGlow:Show()
end
bind("CompanionConfigListButtonMixin",row)

-- Blizzard_DelvesCompanionAbilityList.lua
local ability,pages,dropdown={}, {}, {}
local events={"UPDATE_FACTION","QUEST_LOG_UPDATE"}
local cvar="lastLockedTieredEntranceCompanionAbilities"
local function id() return DelvesCompanionAbilityListFrame.playerCompanionID or nil end
local function recordLocks()
    C_Timer.After(.2,function()
        local tree=C_DelvesUI.GetTraitTreeForCompanion(id())
        local config=C_Traits.GetConfigIDByTreeID(tree)
        if not config then return end
        local locked={}
        for _,node in ipairs(C_Traits.GetTreeNodes(tree)) do
            local info=C_Traits.GetNodeInfo(config,node)
            if info and info.activeRank<1 then locked[node]=1 end
        end
        local player=C_DelvesUI.GetPlayerCompanionPDEID(id())
        if player then SetCVarTableValue(cvar,player,locked) end
    end)
end
function ability:ClearButtons() self.buttons={nodeIDs={}} end
function ability:SetConfigID(value) self.configID=value end
function ability:GetConfigID() return self.configID end
function ability:GetTemplateForTalentType() return "DelvesCompanionAbilityTemplate" end
ability.AddConditionsToTooltip=hook
function ability:OnLoad()
    RegisterUIPanel(self,{area="left",pushable=2,allowOtherPanels=1,whileDead=0})
    TalentFrameBaseMixin.OnLoad(self)
    self.DelvesCompanionAbilityListPagingControls:Init()
    self:ClearButtons()
    self:SetTitle(DELVES_COMPANION_ABILITY_LIST_TITLE)
    recordLocks()
end
local function setupTree(self)
    local tree=C_DelvesUI.GetTraitTreeForCompanion(id())
    self:SetConfigID(C_Traits.GetConfigIDByTreeID(tree))
    self:SetTalentTreeID(tree)
end
function ability:OnShow()
    FrameUtil.RegisterFrameForEvents(self,events)
    PlaySound(SOUNDKIT.IG_CHARACTER_INFO_OPEN)
    setupTree(self)
    TalentFrameBaseMixin.OnShow(self)
    self.DelvesCompanionAbilityListPagingControls:SetCurrentPage(1)
    SetPortraitTextureFromCreatureDisplayID(self:GetPortrait(),C_DelvesUI.GetCreatureDisplayInfoForCompanion(id()))
    self:Refresh()
end
function ability:OnHide()
    recordLocks()
    FrameUtil.UnregisterFrameForEvents(self,events)
    PlaySound(SOUNDKIT.IG_CHARACTER_INFO_CLOSE)
    TalentFrameBaseMixin.OnHide(self)
    self:RollbackConfig(true)
    self:MarkTreeDirty()
end
function ability:OnEvent(event,...)
    if not self:IsShown() then return end
    if event=="TRAIT_CONFIG_UPDATED" then
        TalentFrameBaseMixin.OnEvent(self,event,...)
        self.DelvesCompanionAbilityListPagingControls:SetCurrentPage(1)
        self:Refresh()
    elseif event=="UPDATE_FACTION" or event=="QUEST_LOG_UPDATE" then self:Refresh() end
end
function ability:OnUpdate(...) TalentFrameBaseMixin.OnUpdate(self,...) end
function ability:UpdatePaginatedButtonDisplay()
    self.buttonHeight=self.buttonHeight or C_XMLUtil.GetTemplateInfo(self:GetTemplateForTalentType()).height
    local start=(self.DelvesCompanionAbilityListPagingControls.currentPage-1)*12+1
    for i=start,math.min(start+11,#self.buttons) do
        local b=self.buttons[i]
        b:ClearAllPoints()
        if (i-start)%2==0 then b:SetPoint("TOPLEFT",self.ButtonsParent,"TOPLEFT",20,-(self.buttonHeight+10)*((i-start)/2))
        else b:SetPoint("LEFT",self.buttons[i-1],"RIGHT",35,0) end
        b:Show()
    end
end
local function hideGlow(b) b.NewGlow:Hide() end
function ability:Refresh(ignoreDropdown,ignoreLoadTree)
    if not ignoreLoadTree then
        setupTree(self)
        self:ClearButtons()
        self:LoadTalentTree()
    else
        for _,b in ipairs(self.buttons) do b:Hide() end
    end
    table.sort(self.buttons,function(a,b) return a.index<b.index end)
    local locked=GetCVarTableValue(cvar,C_DelvesUI.GetPlayerCompanionPDEID(id()))
    if locked then
        for _,b in ipairs(self.buttons) do
            if b.locked then b.NewGlow:Hide()
            elseif locked[b.nodeID] then b.NewGlow:Show(); b:SetScript("OnHide",hideGlow) end
        end
    end
    self.ButtonsParent:ClearAllPoints()
    self.ButtonsParent:SetPoint("TOPLEFT",self.CompanionAbilityListBackground,"TOPLEFT",0,-25)
    self.ButtonsParent:SetPoint("BOTTOMRIGHT",self.CompanionAbilityListBackground,"BOTTOMRIGHT")
    self:UpdatePaginatedButtonDisplay()
    local paging=self.DelvesCompanionAbilityListPagingControls
    paging:SetMaxPages(math.max(math.ceil(#self.buttons/12),1))
    paging:Refresh()
    local roles=self.DelvesCompanionRoleDropdown
    if not ignoreDropdown then roles:Refresh() end
    if #self.buttons==0 and #roles.options>0 then
        -- A static talent fixture cannot always rebuild after selecting the
        -- fallback role. Surface that missing state instead of recursing forever.
        assert(not self.refreshingRole,"companion role has no visible talents")
        self:SetSelection(C_DelvesUI.GetRoleNodeForCompanion(id()),roles.options[1].entryID)
        self.refreshingRole=true
        self:Refresh()
        self.refreshingRole=nil
        self:RollbackConfig(self,true)
    end
end
function ability:InstantiateTalentButton(nodeID,node)
    node=node or self:GetAndCacheNodeInfo(nodeID)
    if node.type~=Enum.TraitNodeType.Single and node.type~=Enum.TraitNodeType.Tiered then return end
    local b=TalentFrameBaseMixin.InstantiateTalentButton(self,nodeID,node)
    if not b then return end
    b.index=self:GetIndexFromNodePosition(node.posX,node.posY)
    b:Hide()
    b:InitAdditionalElements()
    if node.subTreeActive and b.Name:GetText() and b.Icon:GetTexture() and not self.buttons.nodeIDs[b.nodeID] then
        table.insert(self.buttons,b)
        self.buttons.nodeIDs[b.nodeID]=true
    end
end
function ability:OnMouseWheel(direction)
    local p=self.DelvesCompanionAbilityListPagingControls
    if not p:IsShown() then return end
    local page=p.currentPage or 1
    if direction>0 and page>1 then p:SetCurrentPage(page-1)
    elseif direction<0 and page<(p.maxPages or 1) then p:SetCurrentPage(page+1) end
    PlaySound(MenuVariants.GetDropdownOpenSoundKit())
    self:Refresh(true,true)
end
bind("DelvesCompanionAbilityListFrameMixin",ability)
function pages:Init()
    self.currentPage,self.maxPages=1,1
    local function turn(n)
        self.currentPage=Clamp(self.currentPage+n,1,self.maxPages)
        self:GetParent():Refresh(true,true)
        PlaySound(MenuVariants.GetDropdownOpenSoundKit())
    end
    self.NextPageButton:SetScript("OnClick",function() turn(1) end)
    self.PrevPageButton:SetScript("OnClick",function() turn(-1) end)
end
function pages:SetMaxPages(n) self.maxPages=n end
function pages:SetCurrentPage(n) self.currentPage=n end
function pages:Refresh()
    self.PageText:SetText(DELVES_ABILITY_LIST_CURRENT_PAGE:format(self.currentPage,self.maxPages))
    self.NextPageButton:SetEnabled(self.maxPages>1 and self.currentPage<self.maxPages)
    self.PrevPageButton:SetEnabled(self.currentPage>1)
    self:SetShown(self.maxPages~=1)
end
bind("DelvesCompanionAbilityListPagingControlsMixin",pages)
local talent={SetAndApplySize=hook,UpdateStateBorder=hook}
function talent:GetButtonSize() return self:GetSize() end
function talent:SetTooltipInternal() TalentDisplayMixin.SetTooltipInternal(self,self.nodeInfo.maxRanks<=1) end
function talent:InitAdditionalElements()
    self.Name:SetText(self:GetName())
    self.locked=not self:HasProgress()
    local text=""
    if self.locked then
        for _,key in ipairs(self.nodeInfo.conditionIDs) do
            local info=self:GetTalentFrame():GetAndCacheCondInfo(key,true)
            if info.tooltipText then text=info.tooltipText; break end
        end
    end
    self.Icon:SetDesaturated(self.locked)
    self.Name:SetTextColor((self.locked and GRAY_FONT_COLOR or NORMAL_FONT_COLOR):GetRGB())
    self.UnlockCondition:SetText(text)
    self.Rank:SetText(not self.locked and self.nodeInfo.maxRanks>1 and DELVES_ABILITY_RANK_LABEL:format(self.nodeInfo.currentRank) or "")
    EventRegistry:RegisterCallback("TalentDisplay.TooltipCreated",function(frame)
        if GameTooltip:GetOwner()==frame then
            GameTooltip:ClearAllPoints()
            GameTooltip:SetPoint("BOTTOMLEFT",frame.Icon,"TOPRIGHT")
        end
    end,self)
end
bind("DelvesCompanionAbilityMixin",talent)
function dropdown:OnLoad()
    WowStyle1DropdownMixin.OnLoad(self)
    self:SetWidth(150)
    self.selectedEntryID=nil
end
local function roleIcon(entry)
    for _,kind in ipairs({"Dps","Heal","Tank"}) do
        if entry.subTreeID==C_DelvesUI.GetRoleSubtreeForCompanion(Enum.CompanionRoleType[kind],id()) then
            return "ui-lfg-roleicon-"..(kind=="Heal" and "healer" or string.lower(kind)).."-micro-raid"
        end
    end
end
function dropdown:Refresh()
    local parent=self:GetParent()
    local role=parent:GetAndCacheNodeInfo(C_DelvesUI.GetRoleNodeForCompanion(id()))
    self.options={}
    for _,key in ipairs(role.entryIDs) do
        local entry=parent:GetAndCacheEntryInfo(key)
        local tree=parent:GetAndCacheSubTreeInfo(entry.subTreeID)
        if tree.isActive then self.selectedEntryID=key end
        table.insert(self.options,{name=tree.name,entryID=key,isActive=tree.isActive,iconAtlas=roleIcon(entry)})
    end
    table.sort(self.options,sortNames)
    local function selected(option) return self.selectedEntryID==option.entryID end
    local function choose(option)
        if selected(option) then return end
        self.selectedEntryID=option.entryID
        if not option.isActive then parent:SetSelection(C_DelvesUI.GetRoleNodeForCompanion(id()),option.entryID) end
        parent:Refresh(true)
        parent:RollbackConfig(self,true)
    end
    self:SetupMenu(function(_,root)
        root:SetTag("MENU_DELVES_ABILITY_LIST")
        for _,option in ipairs(self.options) do
            local text=option.name
            if option.iconAtlas then text=DELVES_ABILITY_LIST_DROPDOWN_OPTION_LABEL:format(CreateAtlasMarkup(option.iconAtlas,12,12),text) end
            root:CreateRadio(text,selected,choose,option)
        end
    end)
end
bind("DelvesCompanionRoleDropdownMixin",dropdown)

-- Blizzard_PlayerChoice/Blizzard_PlayerChoiceOptionBase.lua and the owning frame.
local choices = {}
local function choiceMethods(name, methods)
    choices[name] = methods
    if rawget(_G, name) then bind(name, methods) end
end
-- Blizzard_PlayerChoice.xml creates the hidden root before ADDON_LOADED.
function st.loadPlayerChoiceUI()
    if rawget(_G, "PlayerChoiceFrame") then return end
    local frame = CreateFrame("Frame", "PlayerChoiceFrame", UIParent)
    if st.publishPlayerChoiceMixin then st.publishPlayerChoiceMixin() end
    for name, methods in pairs(st.surface.playerChoice or {}) do
        local dialog = name:match("^StaticPopupDialogs%.(.+)$")
        local parent, key = dialog and StaticPopupDialogs or _G, dialog or name
        local target = rawget(parent, key)
        if target == nil then target = {}; rawset(parent, key, target) end
        if type(target) == "table" then
            for _, method in ipairs(methods) do
                if target[method] == nil then target[method] = st.choiceStub(name .. "." .. method) end
            end
            if choices[name] then bind(name, choices[name]) end
        end
    end
    if type(rawget(_G, "PlayerChoiceFrameMixin")) == "table" then Mixin(frame, PlayerChoiceFrameMixin) end
    frame:Hide()
    frame:SetFrameStrata("HIGH")
    frame:SetToplevel(true)
    frame:SetSize(600, 544)
    frame:SetPoint("CENTER")
end
local owner={}
function owner:GetObjectGUID() return self.choiceInfo and self.choiceInfo.objectGUID end
function owner:ResetPlayerChoiceOptionHeightData() self.alignedSectionMaxHeights={} end
function owner:GetPlayerChoiceOptionHeightData() return self.alignedSectionMaxHeights end
function owner:AreOptionsAligned() return self.optionsAligned end
function owner:IsLegacy() return self.isLegacy end
function owner:OnSelectionMade() if not self.choiceInfo.keepOpenAfterChoice then HideUIPanel(self) end end
function owner:OnCloseUIFromExitButton()
    if self.choiceInfo.requiresSelection then return end
    if self.textureKitInfo.exitButtonSoundKit then PlaySound(self.textureKitInfo.exitButtonSoundKit) end
    HideUIPanel(self)
end
function owner:AlignOptionHeights(skip)
    local tallest=0
    for option in self.optionPools:EnumerateActiveByTemplate(self.optionFrameTemplate) do
        if not skip then option:AlignSections() end
        option:Layout()
        tallest=math.max(tallest,option:GetHeight())
    end
    for option in self.optionPools:EnumerateActiveByTemplate(self.optionFrameTemplate) do
        option:SetMinHeight(tallest)
        option:Show()
    end
    self.optionsAligned=true
    self:Layout()
end
choiceMethods("PlayerChoiceFrameMixin",owner)
choiceMethods("PlayerChoiceBaseOptionButtonTemplateMixin",{OnConfirm=function(self)
    C_PlayerChoice.SendPlayerChoiceResponse(self.buttonID)
    if self.parentOption then self.parentOption:OnSelected() end
end})
local option={OnShow=hook,SetupHeader=hook,SetupSubHeader=hook,SetupRewards=hook,SetupTextFonts=hook,GetOptionFontInfo=hook}
function option:OnLoad()
    if self.Layout then self:Layout() end
    self.OptionButtonsContainer.buttonFrameTemplate="PlayerChoiceBaseOptionButtonFrameTemplate"
    self.OptionButtonsContainer.listButtonFrameTemplate="PlayerChoiceSmallerOptionButtonFrameTemplate"
end
function option:OnHide() self.WidgetContainer:UnregisterForWidgetSet() end
function option:Reset()
    self:SetHeight(1)
    local filler=self:GetFillerFrame()
    if filler then filler:SetHeight(1) end
end
function option:FadeOut() self:Hide() end
function option:OnSelected() PlayerChoiceFrame:OnSelectionMade() end
function option:Setup(info,kit,layout)
    self.optionInfo,self.uiTextureKit,self.frameTextureKit=info,info.uiTextureKit,kit
    self.playerChoiceLayout,self.soloOption,self.hideAnswerArt=layout.playerChoiceLayout,layout.soloOption,layout.hideAnswerArt
    self:SetupFrame()
    self:SetupHeader()
    self:SetupSubHeader()
    self:SetupTextFonts()
    self:SetupOptionText()
    self:SetupRewards()
    self:SetupWidgets()
    self:SetupButtons()
    self:Layout()
    self:CollectAlignedSectionMaxHeights()
end
local qualities={}
for _,name in ipairs({"Common","Uncommon","Rare","Epic"}) do qualities[Enum.PlayerChoiceRarity[name]]=Enum.ItemQuality[name] end
function option:GetItemQualityForRarity(value) return qualities[value] end
function option:GetAtlasDataForRarity()
    return ColorManager.GetAtlasDataForPlayerChoice(self:GetItemQualityForRarity(self.optionInfo.rarity or Enum.PlayerChoiceRarity.Common))
end
function option:GetFillerFrame() return self.WidgetContainer end
function option:GetMinOptionHeight() return 439 end
function option:GetTextureKit() return self.uiTextureKit or self.frameTextureKit end
function option:SetupTextureKitOnRegions(frame,regions,visible,size)
    if visible==nil then visible=TextureKitConstants.SetVisibility end
    if size==nil then size=TextureKitConstants.UseAtlasSize end
    SetupTextureKitOnRegions(self:GetTextureKit(),frame,regions,visible,size)
end
function option:CollectAlignedSectionMaxHeights()
    local heights=PlayerChoiceFrame:GetPlayerChoiceOptionHeightData()
    for _,s in ipairs(self.AlignedSections) do
        local k=s.alignedSectionKey
        heights[k]=math.max(heights[k] or 0,s:GetHeight())
        self[k]=s
    end
end
function option:AlignSections()
    for k,h in pairs(PlayerChoiceFrame:GetPlayerChoiceOptionHeightData()) do self[k]:SetPaddedHeight(h) end
    self:Layout()
end
function option:SetMinHeight(height)
    local filler=self:GetFillerFrame()
    if not filler then return end
    local desired,current=math.max(self:GetMinOptionHeight(),height),self:GetHeight()
    if not ApproximatelyEqual(desired,current,.1) then
        filler:SetHeight(filler:GetHeight()+desired-current)
        self:Layout()
    end
end
function option:SetupFrame() self.fixedWidth=240 end
function option:SetupOptionText()
    if self.optionInfo.description=="" then self.OptionText:Hide(); return end
    self.OptionText:Show()
    self.OptionText:ClearText()
    self.OptionText:SetWidth(196)
    self.OptionText:SetText(self.optionInfo.description)
end
local widget={}
function widget.PlayerChoice_WidgetsLayout(c,sorted,consolidate)
    local top,bottom={},{}
    for _,w in ipairs(sorted) do
        if consolidate or w.widgetType==Enum.UIWidgetVisualizationType.SpellDisplay then top[#top+1]=w
        else bottom[#bottom+1]=w end
    end
    if #top>0 then
        c.verticalAnchorPoint,c.verticalRelativePoint="TOP","BOTTOM"
        c.horizontalAnchorPoint,c.horizontalRelativePoint="LEFT","RIGHT"
        DefaultWidgetLayout(c,top,true)
    end
    if #bottom>0 then
        table.sort(bottom,function(a,b)
            if a.orderIndex==b.orderIndex then return a.widgetID>b.widgetID end
            return a.orderIndex>b.orderIndex
        end)
        c.verticalAnchorPoint,c.verticalRelativePoint="BOTTOM","TOP"
        c.horizontalAnchorPoint,c.horizontalRelativePoint="RIGHT","LEFT"
        DefaultWidgetLayout(c,bottom,true,true)
    end
    c.heightPadding=#top>0 and #bottom>0 and 20 or nil
    c:Layout()
end
function widget.PlayerChoice_WidgetInit(w,font)
    if w.SetFontStringColor and font then w:SetFontStringColor(font.widgetColor or font.descriptionColor) end
end
function widget.PlayerChoice_SetupWidgets(info,c,layout,init)
    if info.widgetSetID~=c.widgetSetID then
        c:RegisterForWidgetSet(info.widgetSetID,layout,init,{unit=PlayerChoiceFrame:GetObjectGUID(),isGuid=true})
    elseif c:GetNumWidgetsShowing()>0 then c:UpdateWidgetLayout() end
end
bind(nil,widget)
function option:WidgetsLayout(c,sorted)
    PlayerChoice_WidgetsLayout(c,sorted,self.optionInfo.consolidateWidgets)
    if PlayerChoiceFrame:AreOptionsAligned() then PlayerChoiceFrame:AlignOptionHeights(true) end
end
function option:WidgetInit(w) PlayerChoice_WidgetInit(w,self:GetOptionFontInfo()) end
function option:SetupWidgets()
    PlayerChoice_SetupWidgets(self.optionInfo,self.WidgetContainer,GenerateClosure(self.WidgetsLayout,self),GenerateClosure(self.WidgetInit,self))
end
function option:SetupButtons() self.OptionButtonsContainer:Setup(self.optionInfo,self.playerChoiceLayout,self) end
choiceMethods("PlayerChoiceBaseOptionTemplateMixin",option)
choiceMethods("PlayerChoiceBaseOptionAlignedSectionMixin",{SetPaddedHeight=function(self,height) self:SetHeight(height) end})
local text={}
function text:OnLoad()
    self:SetUseHTML(true)
    local setWidth=self.SetWidth
    self.SetWidth=function(frame,...) frame.textObject:SetWidth(...); setWidth(frame,...) end
end
function text:SetUseHTML(value)
    self.useHTML=value
    self.HTML:SetShown(value)
    self.String:SetShown(not value)
    self.textObject=value and self.HTML or self.String
end
function text:ClearText()
    self.textObject:SetText("")
    self.textObject:SetHeight(0)
    self:SetHeight(10)
end
function text:SetText(...)
    self.textObject:SetText(...)
    if self.useHTML then self:SetHeight(self.HTML:GetHeight()) end
end
for _,key in ipairs({"SetFontObject","SetTextColor","SetJustifyH"}) do
    text[key]=function(self,...)
        local obj=self.textObject
        if self.useHTML then obj[key](obj,"P",...) else obj[key](obj,...) end
    end
end
function text:SetStringHeight(h) self.String:SetHeight(h); self:SetHeight(h) end
function text:IsTruncated() return not self.useHTML and self.String:IsTruncated() end
choiceMethods("PlayerChoiceBaseOptionTextTemplateMixin",text)
