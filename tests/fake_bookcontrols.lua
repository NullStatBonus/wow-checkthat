-- Shared/SpellFlyout.lua and Classic + Vanilla SpellBookFrame.lua.
local st,installed,era=...
local function bind(name,methods,target)
    local t=target or (not name and _G or rawget(_G,name))
    if not t then return end
    for k,fn in pairs(methods) do
        local path=name and name.."."..k or k
        -- Source spellbook code captures private page numbers and XML globals.
        if st.generated[path] and st.generated[path]==t[k] or era and st.installedFrom[path]=="blizzard-ui" then
            t[k]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_bookcontrols.lua"
            installed[#installed+1]=path
        end
    end
end
local popup={}
local function count(b) return era and _G[b:GetName().."Count"] or b.Count end
function popup:OnLoad()
    self:RegisterForDrag("LeftButton")
    count(self):SetPoint("BOTTOMRIGHT",0,0)
    self.maxDisplayCount=99
end
function popup:UpdateCount() count(self):SetText(C_Spell.GetSpellDisplayCount(self.spellID,self.maxDisplayCount)) end
function popup:UpdateState() self:SetChecked(not not C_Spell.IsCurrentSpell(self.spellID)) end
function popup:UpdateCooldown() ActionButton_UpdateCooldown(self) end
function popup:UpdateUsable()
    local usable,mana=C_Spell.IsSpellUsable(self.spellID)
    local icon=era and _G[self:GetName().."Icon"] or self.icon
    if usable or not self.isActionBar then icon:SetVertexColor(1,1,1)
    elseif mana then icon:SetVertexColor(.5,.5,1)
    else icon:SetVertexColor(.4,.4,.4) end
end
function popup:OnDragStart()
    if self.spellID and (not self.isActionBar or not Settings.GetValue("lockActionBars") or IsModifiedClick("PICKUPACTION")) then
        C_Spell.PickupSpell(self.spellID)
    end
end
function popup:OnLeave() GameTooltip:Hide() end
function popup:SetTooltip()
    if GetCVar("UberTooltips")=="1" or self.showFullTooltip then
        if self.isActionBar then GameTooltip_SetDefaultAnchor(GameTooltip,self)
        else GameTooltip:SetOwner(self,"ANCHOR_RIGHT",4,4) end
        local ok
        if era then ok=GameTooltip:SetSpellByID(self.spellID)
        else ok=GameTooltip:SetSpellByID(self.spellID,false,true) end
        self.UpdateTooltip=ok and self.SetTooltip or nil
    else
        local p=self:GetParent():GetParent():GetParent()
        local c=HIGHLIGHT_FONT_COLOR
        GameTooltip:SetOwner(self,(p==MultiBarBottomRight or p==MultiBarRight or p==MultiBarLeft) and "ANCHOR_LEFT" or "ANCHOR_RIGHT")
        GameTooltip:SetText(C_Spell.GetSpellName(self.spellID),c.r,c.g,c.b)
        self.UpdateTooltip=nil
    end
end
function popup:OnClick()
    EventRegistry:TriggerEvent("SpellFlyoutPopupButtonMixin.OnClick",self)
    local id=self.spellID
    if IsModifiedClick("CHATLINK") then
        if MacroFrameText and MacroFrameText:HasFocus() then
            if self.spellName then ChatFrameUtil.InsertLink(self.spellName) end
        else
            ChatFrameUtil.InsertLink(C_Spell.GetSpellTradeSkillLink(id) or C_Spell.GetSpellLink(id))
        end
        self:UpdateState()
    elseif HasPendingGlyphCast() then
        if not HasAttachedGlyph(id) then AttachGlyphToSpell(id)
        elseif IsPendingGlyphRemoval() then
            StaticPopup_Show("CONFIRM_GLYPH_REMOVAL",nil,nil,{id=id,name=GetCurrentGlyphNameForSpell(id)})
        else
            StaticPopup_Show("CONFIRM_GLYPH_PLACEMENT",nil,nil,{id=id,name=GetPendingGlyphName(),currentName=GetCurrentGlyphNameForSpell(id)})
        end
    else
        local spell=C_Spell.GetSpellIDForSpellIdentifier(id)
        if self.offSpec then return end
        if spell then CastSpellByID(spell)
        elseif self.spellName then CastSpellByName(self.spellName)
        else return end
        self:ClosePopup()
    end
end
function popup:UpdateGlyphState(reason)
    self.GlyphIcon:SetShown(HasAttachedGlyph(self.spellID))
    if not (HasPendingGlyphCast() and IsSpellValidForPendingGlyph(self.spellID)) then
        self.AbilityHighlightAnim:Stop()
        self.AbilityHighlight:Hide()
        return
    end
    self.AbilityHighlight:Show()
    self.AbilityHighlightAnim:Play()
    if reason~=SpellFlyoutOpenReason.GlyphActivated then return end
    if IsPendingGlyphRemoval() then self.GlyphIcon:Hide() return end
    self.AbilityHighlightAnim:Stop()
    self.AbilityHighlight:Hide()
    self.GlyphIcon:Show()
    self.GlyphActivate:Show()
    self.GlyphTranslation:Show()
    self.GlyphActivateAnim:Play()
    SpellFlyout.glyphActivating=true
end
function popup:HasAction() return true end
function popup:GetActionButtonInfo() return {id=self.spellID} end
bind("SpellFlyoutPopupButtonMixin",popup)
if not era then return end

local book,api,button,core={},{},{},{}
local function pageKey()
    local f=SpellBookFrame
    if f.bookType==BOOKTYPE_SPELL then return f.selectedSkillLine end
    return f.bookType
end
function book:OnLoad()
    self:RegisterEvent("SPELLS_CHANGED")
    self:RegisterEvent("LEARNED_SPELL_IN_SKILL_LINE")
    SpellBookFrame.bookType,SpellBookFrame.selectedSkillLine,SpellBookFrame.flashTabs=BOOKTYPE_SPELL,1,nil
    for i=1,8 do SPELLBOOK_PAGENUMBERS[i]=1 end
    SPELLBOOK_PAGENUMBERS[BOOKTYPE_PET]=1
end
function book:OnEvent(event,id,line,guild)
    local f=SpellBookFrame
    if event=="SPELLS_CHANGED" and f:IsVisible() then
        if GetNumSpellTabs()<f.selectedSkillLine then f.selectedSkillLine=2 end
        self:Update()
    elseif event=="LEARNED_SPELL_IN_SKILL_LINE" then
        self:Update()
        local flash=_G["SpellBookSkillLineTab"..line.."Flash"]
        if f.bookType~=BOOKTYPE_PET and not guild and line<=GetNumSpellTabs() and flash then
            flash:Show()
            f.flashTabs=1
        end
    end
end
function api.SpellBook_GetButtonForID(i) return _G["SpellButton"..(i>6 and (i-6)*2 or i*2-1)] end
function api.SpellBook_GetCurrentPage()
    local f=SpellBookFrame
    local pets=HasPetSpells() or 0
    if f.bookType==BOOKTYPE_PET then return SPELLBOOK_PAGENUMBERS[BOOKTYPE_PET],math.ceil(pets/SPELLS_PER_PAGE) end
    if f.bookType==BOOKTYPE_SPELL then
        local _,_,_,n=GetSpellTabInfo(f.selectedSkillLine)
        return SPELLBOOK_PAGENUMBERS[f.selectedSkillLine],math.ceil(n/SPELLS_PER_PAGE)
    end
    if f.bookType==BOOKTYPE_CORE_ABILITIES then return 1,1 end
    return nil,nil
end
local function turn(step)
    local page=SpellBook_GetCurrentPage()+step
    PlaySound(SOUNDKIT.IG_ABILITY_PAGE_TURN)
    SPELLBOOK_PAGENUMBERS[pageKey()]=page
    SpellBookFrame:Update()
end
function api.SpellBookNextPageButton_OnClick() turn(1) end
function api.SpellBookPrevPageButton_OnClick() turn(-1) end
function api.SpellBookSkillLineTab_OnClick(tab)
    if tab:GetID()==SpellBookFrame.selectedSkillLine then tab:SetChecked(true)
    else
        PlaySound(SOUNDKIT.IG_ABILITY_PAGE_TURN)
        SpellBookFrame.selectedSkillLine=tab:GetID()
        SpellBookFrame:Update()
    end
    local flash=_G[tab:GetName().."Flash"]
    if flash then flash:Hide() end
end
function api.SpellBookFrameTabButton_OnClick(tab)
    tab:Disable()
    if SpellBookFrame.currentTab then SpellBookFrame.currentTab:Enable() end
    SpellBookFrame.currentTab=tab
    ToggleSpellBook(tab.bookType)
end
function book:UpdatePages()
    local page,max=SpellBook_GetCurrentPage()
    if not max or max==0 then return end
    if page>max then page,SPELLBOOK_PAGENUMBERS[pageKey()]=max,max end
    SpellBookPrevPageButton:SetEnabled(page~=1)
    SpellBookNextPageButton:SetEnabled(page~=max)
    SpellBookPageText:SetFormattedText(PAGE_NUMBER,page)
    local _,class=UnitClass("player")
    ShowAllSpellRanksCheckbox:SetShown(SpellBookFrame.bookType==BOOKTYPE_SPELL and class~="ROGUE" and class~="WARRIOR")
end
function book:UpdateSkillLineTabs()
    local n=GetNumSpellTabs()
    for i=1,MAX_SKILLLINE_TABS do
        local tab,prev=_G["SpellBookSkillLineTab"..i],_G["SpellBookSkillLineTab"..(i-1)]
        local show=i<=n and SpellBookFrame.bookType==BOOKTYPE_SPELL
        if show then
            local name,tex,_,_,_,off,hide=GetSpellTabInfo(i)
            tab.isOffSpec=off~=0
            show=not hide
            if show then
                if tex then
                    tab:SetNormalTexture(tex)
                    tab:GetNormalTexture():SetDesaturated(tab.isOffSpec)
                else tab:ClearNormalTexture() end
                tab.tooltip=name
                if prev and tab.isOffSpec and not prev.isOffSpec and OFFSPEC_TAB_OFFSET then
                    tab:SetPoint("TOPLEFT",prev,"BOTTOMLEFT",0,-OFFSPEC_TAB_OFFSET)
                end
                tab:SetChecked(i==SpellBookFrame.selectedSkillLine)
            end
        end
        if not show then _G["SpellBookSkillLineTab"..i.."Flash"]:Hide() end
        tab:SetShown(show)
    end
end
function book:UpdateSpells()
    for i=1,SPELLS_PER_PAGE do
        local b=_G["SpellButton"..i]
        b:Show()
        b:UpdateButton()
    end
    if SpellBookPage1 and SpellBookPage2 then
        local off=SpellBookFrame.bookType==BOOKTYPE_SPELL and _G["SpellBookSkillLineTab"..SpellBookFrame.selectedSkillLine].isOffSpec
        SpellBookPage1:SetDesaturated(off)
        SpellBookPage2:SetDesaturated(off)
    end
end
local function readLine(f)
    local _,_,offset,n=GetSpellTabInfo(f.selectedSkillLine)
    f.selectedSkillLineOffset,f.selectedSkillLineNumSlots=offset,n
end
function api.SpellBook_UpdatePlayerTab()
    readLine(SpellBookFrame)
    SpellBookFrame:UpdatePages()
    SpellBookFrame:UpdateSkillLineTabs()
    SpellBookFrame:UpdateSpells()
end
function api.SpellBook_UpdatePetTab()
    SpellBookFrame.numPetSpells=HasPetSpells() or 0
    SpellBookFrame:UpdatePages()
    SpellBookFrame:UpdateSpells()
end
function book:SetTabType(tab,kind,token)
    tab.bookType=kind
    if kind==BOOKTYPE_SPELL then
        tab.Text:SetText(SpellBookInfo.spell.title)
        tab.binding="TOGGLESPELLBOOK"
    else
        SpellBookFrame.petTitle=_G["PET_TYPE_"..token]
        tab.Text:SetText(SpellBookFrame.petTitle)
        tab.binding="TOGGLEPETBOOK"
    end
    tab:SetEnabled(SpellBookFrame.bookType~=kind)
    tab:Show()
end
function book:Update()
    local f=SpellBookFrame
    for i=1,3 do _G["SpellBookFrameTabButton"..i]:Hide() end
    local pets,token=HasPetSpells()
    f.petTitle=nil
    if pets and PetHasSpellbook() then
        self:SetTabType(SpellBookFrameTabButton1,BOOKTYPE_SPELL)
        self:SetTabType(SpellBookFrameTabButton2,BOOKTYPE_PET,token)
    elseif f.bookType==BOOKTYPE_PET then
        HideUIPanel(f)
        f.bookType=BOOKTYPE_SPELL
    end
    SpellBookTitleText:SetText(f.bookType==BOOKTYPE_SPELL and SPELLBOOK or f.petTitle)
    for i=1,3 do
        local tab=_G["SpellBookFrameTabButton"..i]
        if tab.bookType==f.bookType then f.currentTab=tab end
    end
    local info=SpellBookInfo[f.bookType]
    for _,name in ipairs(SpellBookFrames) do
        _G[name]:SetShown(tContains(info.showFrames,name))
    end
    if info.updateFunc then info.updateFunc() end
end
-- The census omits nested arrays under SpellBookInfo.
local frames={spell=SpellBookFrames,pet={"SpellBookSpellIconsFrame","SpellBookPageNavigationFrame"},
    core={"SpellBookCoreAbilitiesFrame","SpellBookPageNavigationFrame"},changed={"SpellBookWhatHasChanged"},
    professions={"SpellBookProfessionFrame"}}
for kind,fn in pairs({spell="SpellBook_UpdatePlayerTab",pet="SpellBook_UpdatePetTab",core="SpellBook_UpdateCoreAbilitiesTab",
    changed="SpellBook_UpdateWhatHasChangedTab",professions="SpellBook_UpdateProfTab"}) do
    local info=SpellBookInfo and SpellBookInfo[kind]
    if info then
        info.showFrames=info.showFrames or frames[kind]
        bind("SpellBookInfo."..kind,{updateFunc=function() _G[fn]() end},info)
    end
end
function core:OnLoad()
    self:RegisterForDrag("LeftButton")
    self:RegisterForClicks("LeftButtonUp","RightButtonUp")
end
function core:OnClick()
    if IsModifiedClick() then ChatFrameUtil.InsertLink(GetSpellLink(self.spellID)) else ClearCursor() end
end
function core:OnDragStart() if self.draggable then PickupSpell(self.spellID) end end
core.OnReceiveDrag=core.OnDragStart
function core:OnEnter()
    GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
    GameTooltip:SetSpellByID(self.spellID,false,false,true)
end
core.OnLeave=popup.OnLeave
function button:OnLoad()
    FlyoutButtonMixin.OnLoad(self)
    core.OnLoad(self)
end
local events={"SPELLS_CHANGED","SPELL_UPDATE_COOLDOWN","CRAFT_SHOW","CRAFT_CLOSE","UPDATE_SHAPESHIFT_FORM",
    "CURRENT_SPELL_CAST_CHANGED","TRADE_SKILL_SHOW","TRADE_SKILL_CLOSE","PET_BAR_UPDATE","CURSOR_CHANGED"}
function button:OnShow() for _,e in ipairs(events) do self:RegisterEvent(e) end end
function button:OnHide() for _,e in ipairs(events) do self:UnregisterEvent(e) end end
function button:OnEvent(e)
    if e=="SPELLS_CHANGED" or e=="UPDATE_SHAPESHIFT_FORM" or e=="PET_BAR_UPDATE" and SpellBookFrame.bookType==BOOKTYPE_PET then
        self:UpdateButton()
    elseif e=="SPELL_UPDATE_COOLDOWN" then
        self:UpdateCooldown()
        if GameTooltip:GetOwner()==self then self:OnEnter() end
    elseif e=="CURRENT_SPELL_CAST_CHANGED" or e=="CRAFT_SHOW" or e=="CRAFT_CLOSE" or e=="TRADE_SKILL_SHOW" or e=="TRADE_SKILL_CLOSE" then
        self:UpdateSelection()
    elseif e=="CURSOR_CHANGED" and self.spellGrabbed then
        self:UpdateButton()
        self.spellGrabbed=false
    end
end
function button:OnEnter()
    FlyoutButtonMixin.OnEnter(self)
    local slot=SpellBook_GetSpellBookSlot(self)
    GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
    self.UpdateTooltip=GameTooltip:SetSpellBookItem(slot,SpellBookFrame.bookType) and self.OnEnter or nil
    GameTooltip:Show()
end
function button:OnLeave()
    FlyoutButtonMixin.OnLeave(self)
    GameTooltip:Hide()
end
function button:PreClick() self:SetChecked(false) end
function button:OnClick(key)
    if IsModifiedClick() then self:OnModifiedClick(key) else self:OnIconClick(key) end
end
function button:OnIconClick(key)
    local slot,kind=SpellBook_GetSpellBookSlot(self),SpellBookFrame.bookType
    if slot>MAX_SPELLS or self.isPassive then return end
    if key~="LeftButton" and kind==BOOKTYPE_PET then ToggleSpellAutocast(slot,kind)
    else
        GetSpellBookItemInfo(slot,kind)
        if kind~=BOOKTYPE_SPELLBOOK then CastSpell(slot,kind) end
        self:UpdateSelection()
    end
end
function button:OnModifiedClick()
    local slot,kind=SpellBook_GetSpellBookSlot(self),SpellBookFrame.bookType
    if slot>MAX_SPELLS then return end
    if IsModifiedClick("CHATLINK") then
        if MacroFrameText and MacroFrameText:HasFocus() then
            local name,rank=GetSpellBookItemName(slot,kind)
            if name and not IsPassiveSpell(slot,kind) then
                ChatFrameUtil.InsertLink(rank and rank~="" and name.."("..rank..")" or name)
            end
        else
            local link,id=GetSpellTradeSkillLink(slot,kind)
            if id then ChatFrameUtil.InsertLink(link) else ChatFrameUtil.InsertLink(GetSpellLink(slot,kind)) end
        end
    elseif IsModifiedClick("PICKUPACTION") then PickupSpellBookItem(slot,kind)
    elseif IsModifiedClick("SELFCAST") then
        CastSpell(slot,kind,true)
        self:UpdateSelection()
    end
end
function button:UpdateSelection()
    local slot=SpellBook_GetSpellBookSlot(self)
    self:SetChecked(not not (slot and IsSelectedSpellBookItem(slot,SpellBookFrame.bookType)))
end
function button:UpdateDragSpell()
    local slot,kind=SpellBook_GetSpellBookSlot(self)
    if not slot or slot>MAX_SPELLS or not _G[self:GetName().."IconTexture"]:IsShown() or kind=="FUTURESPELL" then return end
    self:SetChecked(false)
    PickupSpellBookItem(slot,SpellBookFrame.bookType)
end
function button:OnDragStart()
    if self.isPassive then return end
    self.spellGrabbed=true
    self:UpdateDragSpell()
    if self.SpellHighlightTexture then self.SpellHighlightTexture:Hide() end
end
function button:OnDragStop() self.dragStopped=true end
function button:OnReceiveDrag() if not self.isPassive then self:UpdateDragSpell() end end
function button:UpdateCooldown()
    local slot=SpellBook_GetSpellBookSlot(self)
    if not slot then return end
    local start,duration,enabled,rate=GetSpellCooldown(slot,SpellBookFrame.bookType)
    local v=enabled==1 and 1 or .4
    _G[self:GetName().."IconTexture"]:SetVertexColor(v,v,v)
    if self.cooldown and start and duration then
        self.cooldown:SetShown(enabled~=1)
        CooldownFrame_Set(self.cooldown,start,duration,enabled,false,rate)
    else self.cooldown:Hide() end
end
function button:UpdateButton()
    local f,name=SpellBookFrame,self:GetName()
    f.selectedSkillLine=f.selectedSkillLine or 2
    readLine(f)
    if not self.SpellName.shadowX then self.SpellName.shadowX,self.SpellName.shadowY=self.SpellName:GetShadowOffset() end
    local slot,kind=SpellBook_GetSpellBookSlot(self)
    local icon,label,sub=_G[name.."IconTexture"],_G[name.."SpellName"],_G[name.."SubSpellName"]
    local overlay,normal,highlight=_G[name.."AutoCastOverlay"],_G[name.."NormalTexture"],_G[name.."Highlight"]
    local texture=slot and GetSpellTexture(slot,f.bookType)
    local hidden=slot and IsSpellHidden(slot,f.bookType)
    local square="Interface\\Buttons\\ButtonHilight-Square"
    if not texture or texture=="" or kind=="FUTURESPELL" and Kiosk.IsEnabled() or hidden then
        icon:Hide()
        label:Hide()
        sub:Hide()
        _G[name.."Cooldown"]:Hide()
        overlay:Hide()
        highlight:SetTexture(square)
        self:SetChecked(false)
        self:Disable()
        self:ClearPopup()
        normal:SetVertexColor(1,1,1)
        return
    end
    self:Enable()
    self:UpdateCooldown()
    local allowed,enabled=GetSpellAutocast(slot,f.bookType)
    overlay:SetShown(allowed)
    overlay:ShowAutoCastEnabled(enabled)
    local title,_,id=GetSpellBookItemName(slot,f.bookType)
    local passive=IsPassiveSpell(slot,f.bookType)
    self.isPassive=passive
    icon:SetTexture(texture)
    label:SetText(title)
    self.SpellSubName:SetHeight(6)
    sub:SetText("")
    if id then
        local spell=Spell:CreateFromSpellID(id)
        spell:ContinueOnSpellLoad(function()
            local rank=spell:GetSpellSubtext()
            sub:SetText(rank=="" and passive and SPELL_PASSIVE or rank)
        end)
    end
    label:SetPoint("LEFT",self,"RIGHT",5,subSpellName=="" and 1 or 3)
    icon:Show()
    label:Show()
    sub:Show()
    local v=passive and 0 or 1
    normal:SetVertexColor(v,v,v)
    highlight:SetTexture(passive and "Interface\\Buttons\\UI-PassiveHighlight" or square)
    local color=passive and PASSIVE_SPELL_FONT_COLOR or NORMAL_FONT_COLOR
    label:SetTextColor(color.r,color.g,color.b)
    self:UpdateSelection()
end
function book:PlayOpenSound()
    PlaySound(SpellBookFrame.bookType==BOOKTYPE_PET and SOUNDKIT.IG_ABILITY_OPEN or SOUNDKIT.IG_SPELLBOOK_OPEN)
end
function book:PlayCloseSound()
    PlaySound(SpellBookFrame.bookType==BOOKTYPE_SPELL and SOUNDKIT.IG_SPELLBOOK_CLOSE or SOUNDKIT.IG_ABILITY_CLOSE)
end
function book:OnShow()
    if SpellBookCoreAbilitiesFrame then
        SpellBookCoreAbilitiesFrame.selectedSpec=not IsPlayerInitialSpec() and C_SpecializationInfo.GetSpecialization() or 1
    end
    self:Update()
    if self.flashTabs then UIFrameFlash(SpellBookTabFlashFrame,.5,.5,30,nil) end
    MultiActionBar_ShowAllGrids(ACTION_BUTTON_SHOW_GRID_REASON_SPELLCOLLECTION)
    UpdateMicroButtons()
    self:PlayOpenSound()
    MicroButtonPulseStop(SpellbookMicroButton)
end
function book:OnHide()
    self:PlayCloseSound()
    UIFrameFlashStop(SpellBookTabFlashFrame)
    for i=1,MAX_SKILLLINE_TABS do _G["SpellBookSkillLineTab"..i.."Flash"]:Hide() end
    MultiActionBar_HideAllGrids(ACTION_BUTTON_SHOW_GRID_REASON_SPELLCOLLECTION)
    UpdateMicroButtons()
end
function book:ClearAbilityHighlights()
    for i=1,SPELLS_PER_PAGE do
        local b=_G["SpellButton"..i]
        b.AbilityHighlightAnim:Stop()
        b.AbilityHighlight:Hide()
    end
end
function book:OpenToPageForSlot(slot,reason)
    local f=SpellBookFrame
    local shown=f:IsShown()
    f.bookType=BOOKTYPE_SPELL
    ShowUIPanel(f)
    if f.selectedSkillLine~=2 then
        f.selectedSkillLine=2
        self:Update()
    end
    if shown and reason==OPEN_REASON_PENDING_GLYPH then
        local start=f.selectedSkillLineOffset+SPELLS_PER_PAGE*(SPELLBOOK_PAGENUMBERS[f.selectedSkillLine]-1)
        for i=1,12 do
            local kind,id=GetSpellBookItemInfo(start+i,f.bookType)
            if kind=="SPELL" and IsSpellValidForPendingGlyph(id) then
                self:Update()
                return
            end
        end
    end
    GetSpellBookItemInfo(slot,f.bookType)
    SPELLBOOK_PAGENUMBERS[f.selectedSkillLine]=math.floor((slot-f.selectedSkillLineOffset-1)/SPELLS_PER_PAGE)+1
    self:Update()
end
bind(nil,api)
bind("SpellBookFrameMixin",book)
bind("CoreAbilitySpellMixin",core)
bind("SpellButtonMixin",button)
