-- Level 9. Classic ComboFrame.lua and Forever Shared/MultiCastActionBarFrame.lua.
local st,installed,era=...
local api={}
local function bind(name,fn,replace)
    local tableName,key=name:match("^([^.]+)%.(.+)$")
    local dest=tableName and _G[tableName] or _G
    key=key or name
    if st.generated[name] and dest[key]==st.generated[name] or replace and st.installedFrom[name]=="blizzard-ui" then
        installed[#installed+1]=name
        dest[key]=fn
        st.generated[name],st.installedFrom[name]=nil,"fake_multicast.lua"
    end
end
if era then
    function api.ComboFrame_OnLoad(f)
        for _,event in ipairs({"PLAYER_TARGET_CHANGED","COMBO_TARGET_CHANGED","UNIT_POWER_FREQUENT","UNIT_MAXPOWER","PLAYER_ENTERING_WORLD"}) do f:RegisterEvent(event) end
        f:RegisterUnitEvent("UNIT_ENTERED_VEHICLE","player")
        f:RegisterUnitEvent("UNIT_EXITED_VEHICLE","player")
        f.ComboPoints[1].Highlight:SetAlpha(0)
        f.ComboPoints[1].Shine:SetAlpha(0)
        f.unit="player"
        ComboFrame_UpdateMax(f)
    end
    function api.ComboFrame_OnEvent(f,event,unit)
        if event=="PLAYER_TARGET_CHANGED" or event=="COMBO_TARGET_CHANGED" or event=="UNIT_POWER_FREQUENT" and unit==f.unit then
            ComboFrame_Update(f)
        elseif event=="UNIT_ENTERED_VEHICLE" or event=="UNIT_EXITED_VEHICLE" then
            ComboFrame_SetUnit(f,event=="UNIT_ENTERED_VEHICLE" and "vehicle" or "player")
            ComboFrame_UpdateMax(f)
        elseif event=="UNIT_MAXPOWER" or event=="PLAYER_ENTERING_WORLD" then ComboFrame_UpdateMax(f) end
    end
    function api.ComboFrame_SetUnit(f,unit)
        if unit~="vehicle" or not UnitIgnoresVehicleComboPoints(f.unit) then f.unit=unit end
    end
    function api.ComboFrame_UpdateMax(f)
        f.maxComboPoints=UnitPowerMax(f.unit,Enum.PowerType.ComboPoints)
        for _,p in ipairs(f.ComboPoints) do p:Hide() end
        ComboFrame_Update(f)
    end
    function api.ComboFrame_Update(f)
        if not f.maxComboPoints then return end
        local n=GetComboPoints(f.unit,"target")
        if n>0 then
            if not f:IsShown() then f:Show(); UIFrameFadeIn(f,COMBOFRAME_FADE_IN) end
            for i=1,f.maxComboPoints do
                local p=f.ComboPoints[i]
                if i>n then
                    if ENABLE_COLORBLIND_MODE=="1" then p:Hide() end
                    p.Highlight:SetAlpha(0)
                    p.Shine:SetAlpha(0)
                elseif i>COMBO_FRAME_LAST_NUM_POINTS then
                    UIFrameFade(p.Highlight,{mode="IN",timeToFade=COMBOFRAME_HIGHLIGHT_FADE_IN,finishedFunc=ComboPointShineFadeIn,finishedArg1=p.Shine})
                end
                p:Show()
            end
        else
            f.ComboPoints[1].Highlight:SetAlpha(0)
            f.ComboPoints[1].Shine:SetAlpha(0)
            f:Hide()
        end
        COMBO_FRAME_LAST_NUM_POINTS=n
    end
    function api.ComboPointShineFadeIn(frame)
        UIFrameFade(frame,{mode="IN",timeToFade=COMBOFRAME_SHINE_FADE_IN,finishedFunc=ComboPointShineFadeOut,finishedArg1=frame})
    end
    function api.ComboPointShineFadeOut(frame) UIFrameFadeOut(frame,COMBOFRAME_SHINE_FADE_OUT) end
    for name,fn in pairs(api) do bind(name,fn) end
    return
end
if not rawget(_G,"MultiCastActionBarFrame_Update") then return end
local perPage,pages=NUM_MULTI_CAST_BUTTONS_PER_PAGE,NUM_MULTI_CAST_PAGES
local function slotFor(id) return (id-1)%perPage+1 end
-- UI-TotemBar pixel origins for empty, overlay, open and flyout textures.
local coords={
    [EARTH_TOTEM_SLOT]={66,3,1,172,160,0,46},
    [FIRE_TOTEM_SLOT]={67,100,36,172,122,33,46},
    [WATER_TOTEM_SLOT]={39,209,1,207,199,0,1},
    [AIR_TOTEM_SLOT]={66,36,36,137,237,0,91},
    summon={0,0,0,0,84,33,1},
}
local function rect(tex,x,y,w,h) tex:SetTexCoord(x/128,(x+w)/128,y/256,(y+h)/256) end
local function overlay(b,slot)
    local c=coords[slot]
    rect(b.overlayTex,c[3],c[4],34,slot==WATER_TOTEM_SLOT and 33 or 34)
end
local bar=MultiCastActionBarFrame
local totem={}
function totem:OnLoad() self.inMainActionBarState=true end
function totem:SetIsInEditMode(on) self.isInEditMode=on; self:UpdateShownState() end
function totem:MainActionBarStateOverridden(over) self.inMainActionBarState=not over; self:UpdateShownState() end
function totem:UpdateShownState()
    local old=self:IsShown()
    self:SetShown((self.isInEditMode or self.numActiveSlots>0) and self.inMainActionBarState)
    if old~=self:IsShown() then EventRegistry:TriggerEvent("EditModeManager.UpdateBottomActionBarPositions") end
end
for name,fn in pairs(totem) do bind("TotemActionBarMixin."..name,fn) end
function api.MultiCastActionBarFrame_OnLoad(f)
    f:RegisterEvent("PLAYER_ENTERING_WORLD")
    f:RegisterEvent("UPDATE_MULTI_CAST_ACTIONBAR")
    f.currentPage,f.numActiveSlots=1,0
    MultiCastSummonSpellButton:SetID(1)
    f:OnSystemLoad()
    EventRegistry:RegisterCallback("ActionBarController.MainActionBarStateOverridden",f.MainActionBarStateOverridden,f)
end
function api.MultiCastActionBarFrame_OnEvent(f,event)
    if event=="PLAYER_ENTERING_WORLD" or event=="UPDATE_MULTI_CAST_ACTIONBAR" then MultiCastActionBarFrame_Update(f) end
end
function api.MultiCastActionBarFrame_OnUpdate(f,dt)
    local moving=f.slideTimer and f.slideTimer<f.timeToSlide
    f.completed=not moving
    if f.mode=="show" or f.mode=="hide" then
        local show=f.mode=="show"
        local fraction=moving and f.slideTimer/f.timeToSlide or 1
        f:SetPoint("BOTTOMLEFT",f:GetParent(),"TOPLEFT",MULTICASTACTIONBAR_XPOS,(show and fraction or 1-fraction)*MULTICASTACTIONBAR_YPOS)
        if show then f.state=moving and "showing" or "top"; if moving then f:Show() end
        else f.state=moving and "hiding" or "bottom"; if not moving then f:Hide() end end
    end
    if moving then f.slideTimer=f.slideTimer+dt else f.mode="none" end
end
function api.MultiCastActionBarFrame_Update(f)
    local nextIndex=1
    for i=1,perPage do
        local slot=SHAMAN_TOTEM_PRIORITIES[i]
        local active=GetTotemInfo(slot) and GetMultiCastTotemSpells(slot)
        local pos=active and nextIndex or perPage-i+nextIndex
        local button=_G["MultiCastSlotButton"..pos]
        MultiCastSlotButton_Update(button,active and slot or 0)
        for j=1,pages do
            local offset=(j-1)*perPage
            local b=_G["MultiCastActionButton"..(offset+pos)]
            b.slotButton=active and button or nil
            MultiCastActionButton_Update(b,offset+slot,offset+pos,active and slot or 0)
            if j==f.currentPage then button.actionButton=active and b or nil end
        end
        if active then nextIndex=nextIndex+1 else button.actionButton=nil end
    end
    f.numActiveSlots=nextIndex-1
    f:UpdateShownState()
    if f:IsShown() then
        MultiCastSummonSpellButton_Update(MultiCastSummonSpellButton)
        MultiCastRecallSpellButton_Update(MultiCastRecallSpellButton)
    end
end
local known={}
function api.HasMultiCastActionBar() return bar.numActiveSlots and bar.numActiveSlots>0 end
function api.HasMultiCastActionPage(page) return page>=1 and page<=pages and known[page] end
function api.ChangeMultiCastActionPage(page)
    local old=bar.currentPage
    if page==old or not HasMultiCastActionPage(page) then return end
    bar.currentPage=page
    MultiCastSummonSpellButton:SetID(page)
    _G["MultiCastActionPage"..old]:Hide()
    _G["MultiCastActionPage"..page]:Show()
    MultiCastActionBarFrame_Update(bar)
end
local function modifier(b,event,enter)
    if event=="MODIFIER_STATE_CHANGED" and IsModifiedClick("SHOWMULTICASTFLYOUT") and b:IsMouseOver() then enter(b) end
end
local function enterFlyout(b,kind)
    if MultiCastFlyoutFrame.parent~=b then MultiCastFlyoutFrameOpenButton_Show(MultiCastFlyoutFrameOpenButton,kind,b) end
end
function api.MultiCastSlotButton_OnEvent(b,event) modifier(b,event,MultiCastSlotButton_OnEnter) end
function api.MultiCastSlotButton_OnEnter(b) enterFlyout(b,"slot") end
function api.MultiCastSlotButton_OnLeave()
    GameTooltip:Hide()
    MultiCastFlyoutFrameOpenButton_Hide(MultiCastFlyoutFrameOpenButton)
end
function api.MultiCastSlotButton_Update(b,slot)
    b:SetID(slot)
    if slot==0 then b:Hide(); return end
    overlay(b,slot)
    rect(b.background,coords[slot][1],coords[slot][2],30,30)
    b:Show()
end
function api.MultiCastButton_ApplyOverrides(b)
    for _,key in ipairs({"NewActionTexture","SpellHighlightTexture","Border","Flash"}) do b[key]:SetSize(b:GetSize()) end
end
local function sizeButton(b)
    _G[b:GetName().."NormalTexture"]:SetSize(30,30)
    for _,key in ipairs({"HighlightTexture","CheckedTexture","PushedTexture"}) do b[key]:SetSize(30,30) end
    b.Arrow:Hide()
    MultiCastButton_ApplyOverrides(b)
end
function api.MultiCastActionButton_OnLoad(b)
    sizeButton(b)
    b.buttonType,b.buttonIndex="MULTICASTACTIONBUTTON",b:GetID()
    ActionBarActionButtonDerivedMixin.ActionBarActionButtonDerivedMixin_OnLoad(b)
end
function api.MultiCastActionButton_OnEvent(b,event,...)
    ActionBarActionButtonDerivedMixin.ActionBarActionButtonDerivedMixin_OnEvent(b,event,...)
    modifier(b,event,MultiCastActionButton_OnEnter)
end
function api.MultiCastActionButton_OnShow(b) if not b.slotButton then b:Hide() end end
function api.MultiCastActionButton_OnEnter(b) MultiCastSlotButton_OnEnter(b.slotButton); b:SetTooltip() end
api.MultiCastActionButton_OnLeave=api.MultiCastSlotButton_OnLeave
function api.MultiCastActionButton_OnPostClick(b) b:UpdateState(); MultiCastFlyoutFrame_Hide(MultiCastFlyoutFrame,true) end
function api.MultiCastActionButton_Update(b,id,index,slot)
    b:SetID(id)
    b.buttonIndex=index
    if slot==0 then b:Hide(); return end
    b:UpdateAction()
    ActionBarActionButtonDerivedMixin.Update(b)
    b:UpdateHotkeys(b.buttonType)
    overlay(b,slot)
    b:Show()
end
function api.MultiCastActionButtonDown(id)
    local b=_G["MultiCastActionButton"..id]
    if b:GetButtonState()=="NORMAL" then b:SetButtonState("PUSHED") end
    TryUseActionButton(b,true)
end
function api.MultiCastActionButtonUp(id)
    local b=_G["MultiCastActionButton"..id]
    if b:GetButtonState()=="PUSHED" then b:SetButtonState("NORMAL"); TryUseActionButton(b,false) end
    MultiCastFlyoutFrame_Hide(MultiCastFlyoutFrame,true)
end

function api.MultiCastFlyoutButton_OnLoad(b)
    b:RegisterForClicks("AnyUp")
    table.insert(b:GetParent().buttons,b)
end
function api.MultiCastFlyoutButton_OnClick(b)
    local f=b:GetParent()
    if b.spellId then
        if f.type=="page" then ChangeMultiCastActionPage(b.page)
        elseif f.type=="slot" then SetMultiCastSpell(f.parent.actionButton:CalculateAction(),b.spellId) end
    end
    MultiCastFlyoutFrame_Hide(f,true)
end
function api.MultiCastFlyoutButton_OnEnter(b) MultiCastFlyoutButton_SetTooltip(b) end
function api.MultiCastFlyoutButton_OnLeave() GameTooltip:Hide() end
local function tooltip(b,refresh,empty)
    if GetCVarBool("UberTooltips") then GameTooltip_SetDefaultAnchor(GameTooltip,b) else GameTooltip:SetOwner(b,"ANCHOR_RIGHT") end
    if empty then
        GameTooltip:SetText(MULTI_CAST_TOOLTIP_NO_TOTEM,HIGHLIGHT_FONT_COLOR:GetRGB())
        b.UpdateTooltip=nil
    else b.UpdateTooltip=GameTooltip:SetSpellByID(b.spellId,false,true) and refresh or nil end
end
function api.MultiCastFlyoutButton_SetTooltip(b)
    if b.spellId then tooltip(b,MultiCastFlyoutButton_SetTooltip,b.spellId==0) end
end
function api.MultiCastFlyoutFrame_OnShow() MultiCastFlyoutFrameOpenButton_Hide(MultiCastFlyoutFrameOpenButton,true) end
function api.MultiCastFlyoutFrame_OnHide(f) f.type,f.parent=nil,nil end
-- OnEnter is empty. The leave countdown and timer are commented out in both flyout scripts.
function api.MultiCastFlyoutFrame_Hide(f,force)
    if not force and f:IsMouseOver() then return end
    if f.parent then
        if f.parent:IsMouseOver() then MultiCastFlyoutFrameOpenButton_Show(MultiCastFlyoutFrameOpenButton,f.type,f.parent)
        else f.parent:UnregisterEvent("MODIFIER_STATE_CHANGED") end
    end
    f:Hide()
end
function api.MultiCastFlyoutFrame_ToggleFlyout(f,kind,parent)
    if f:IsShown() and f.parent==parent then MultiCastFlyoutFrame_Hide(f,true); return end
    local c
    if kind=="slot" then
        local slot=slotFor(parent:GetID())
        if MultiCastFlyoutFrame_LoadSlotSpells(f,slot,GetMultiCastTotemSpells(parent:GetID())) then c=coords[slot] end
    elseif kind=="page" and MultiCastFlyoutFrame_LoadPageSpells(f) then c=coords.summon end
    if not c then return end
    f.type,f.parent=kind,parent
    f:SetPoint("BOTTOM",parent,"TOP",0,0)
    f:Show()
    rect(f.top,c[6],c[7],32,22)
    rect(f.middle,c[6],c[7]+22,32,20)
    rect(MultiCastFlyoutFrameCloseButton.normalTexture,99,c[5]-19,28,18)
end
local function loadChoices(f,ids,slot,page)
    if #ids==0 then return false end
    f.buttons=f.buttons or {}
    local buttons,height=f.buttons,2+MultiCastFlyoutFrameCloseButton:GetHeight()
    for i,id in ipairs(ids) do
        local b=buttons[i]
        local offset=i==1 and 4 or 2
        if not b then
            b=CreateFrame("Button","MultiCastFlyoutButton"..i,f,"MultiCastFlyoutButtonTemplate")
            -- The inline XML scripts and dimensions are absent from the census.
            if not buttons[i] then
                b:SetSize(24,24)
                MultiCastFlyoutButton_OnLoad(b)
                for _,event in ipairs({"OnClick","OnEnter","OnLeave"}) do b:SetScript(event,_G["MultiCastFlyoutButton_"..event]) end
            end
            if slot then b:ClearAllPoints() end
            b:SetPoint("BOTTOM",buttons[i-1] or f,i==1 and "BOTTOM" or "TOP",0,offset)
        end
        height=height+offset+b:GetHeight()
        b.spellId=id
        if page then b.page=page[i] end
        if slot and i==1 then
            b.icon:SetTexture("Interface\\Buttons\\UI-TotemBar")
            rect(b.icon,coords[slot][1],coords[slot][2],30,30)
        else
            b.icon:SetTexture(C_Spell.GetSpellTexture(id))
            b.icon:SetTexCoord(0,1,0,1)
        end
        b:Show()
    end
    for i=#ids+1,#buttons do buttons[i]:Hide() end
    f:SetHeight(height)
    return true
end
function api.MultiCastFlyoutFrame_LoadPageSpells(f)
    local ids,page={},{}
    for i,id in ipairs(TOTEM_MULTI_CAST_SUMMON_SPELLS) do
        if known[i] then ids[#ids+1],page[#page+1]=id,i end
    end
    return loadChoices(f,ids,nil,page)
end
function api.MultiCastFlyoutFrame_LoadSlotSpells(f,slot,...)
    if select("#",...)==0 then return false end
    return loadChoices(f,{0,...},slot)
end
function api.MultiCastFlyoutFrameCloseButton_OnClick(b) b:GetParent():Hide() end
function api.MultiCastFlyoutFrameOpenButton_OnClick(b) MultiCastFlyoutFrame_ToggleFlyout(MultiCastFlyoutFrame,b.type,b.parent) end
function api.MultiCastFlyoutFrameOpenButton_OnLeave(b) b:Hide() end
function api.MultiCastFlyoutFrameOpenButton_Show(b,kind,parent)
    local c=kind=="page" and coords.summon or kind=="slot" and coords[slotFor(parent:GetID())]
    if not c then return end
    rect(b.normalTexture,99,c[5],28,18)
    b.type,b.parent=kind,parent
    b:SetParent(parent)
    b:SetPoint("BOTTOM",parent,"TOP",0,0)
    b:Show()
end
function api.MultiCastFlyoutFrameOpenButton_Hide(b,force)
    if force or not b:IsMouseOver() and not b.parent:IsMouseOver() then b.type=nil; b:Hide() end
end
function api.MultiCastSpellButton_OnLoad(b) b:RegisterForClicks("AnyUp"); sizeButton(b) end
function api.MultiCastSpellButton_OnEvent(b,event)
    if event=="UPDATE_BINDINGS" or event=="GAME_PAD_ACTIVE_CHANGED" then b:UpdateHotkeys(b.buttonType)
    elseif event=="ACTIONBAR_UPDATE_COOLDOWN" then MultiCastSpellButton_UpdateCooldown(b)
    elseif event=="ACTIONBAR_UPDATE_STATE" then MultiCastSpellButton_UpdateState(b) end
end
function api.MultiCastSpellButton_OnEnter(b)
    if b.spellId and b.spellId>0 then MultiCastSpellButton_SetTooltip(b) end
end
api.MultiCastSpellButton_OnLeave=api.MultiCastFlyoutButton_OnLeave
function api.MultiCastSpellButton_SetTooltip(b) tooltip(b,MultiCastSpellButton_SetTooltip) end
function api.MultiCastSpellButton_UpdateCooldown(b)
    local cd=_G[b:GetName().."Cooldown"]
    local info=C_Spell.GetSpellCooldown(b.spellId)
    if info then CooldownFrame_Set(cd,info.startTime,info.duration,info.isEnabled)
    else CooldownFrame_Clear(cd) end
end
function api.MultiCastSpellButton_UpdateState(b) b:SetChecked(not not C_Spell.IsCurrentSpell(b.spellId)) end
function api.MultiCastSummonSpellButton_OnEvent(b,event,...)
    MultiCastSpellButton_OnEvent(b,event,...)
end
function api.MultiCastSummonSpellButton_OnEnter(b) MultiCastSpellButton_OnEnter(b); enterFlyout(b,"page") end
function api.MultiCastSummonSpellButton_OnLeave(b)
    MultiCastSpellButton_OnLeave(b)
    MultiCastFlyoutFrameOpenButton_Hide(MultiCastFlyoutFrameOpenButton)
end
local spellEvents={"UPDATE_BINDINGS","GAME_PAD_ACTIVE_CHANGED","ACTIONBAR_UPDATE_STATE","ACTIONBAR_UPDATE_COOLDOWN"}
for kind,ids in pairs({Summon=TOTEM_MULTI_CAST_SUMMON_SPELLS,Recall=TOTEM_MULTI_CAST_RECALL_SPELLS}) do
    local name="MultiCast"..kind.."SpellButton"
    local summon=kind=="Summon"
    api[name.."_OnLoad"]=function(b)
        b.buttonType="MULTICAST"..kind:upper().."BUTTON"
        MultiCastSpellButton_OnLoad(b)
    end
    api[name.."_OnClick"]=function(b) _G[name.."Up"](b:GetID()) end
    api[name.."Up"]=function(index) CastSpellByID(ids[index]) end
    api[name.."_Update"]=function(b)
        local spells=summon and known or {}
        for i,id in ipairs(ids) do
            spells[i]=C_SpellBook.IsSpellInSpellBook(id,Enum.SpellBookSpellBank.Player,false) and id or nil
        end
        b.spellId=spells[b:GetID()]
        local show=HasMultiCastActionBar() and b.spellId~=nil
        if show then
            _G[b:GetName().."Icon"]:SetTexture(C_Spell.GetSpellTexture(b.spellId))
            if not b.eventsRegistered then
                for _,event in ipairs(spellEvents) do b:RegisterEvent(event) end
                b.eventsRegistered=true
            end
            b:UpdateHotkeys(b.buttonType)
            MultiCastSpellButton_UpdateCooldown(b)
            if GameTooltip:GetOwner()==b then MultiCastSpellButton_SetTooltip(b) end
        elseif b.eventsRegistered then
            for _,event in ipairs(spellEvents) do b:UnregisterEvent(event) end
            b.eventsRegistered=false
        end
        if summon then
            local x=show and b:GetWidth()+11 or 3
            for i=1,pages do
                local p=_G["MultiCastActionPage"..i]
                p:SetPoint("BOTTOMLEFT",p:GetParent(),"BOTTOMLEFT",x,3)
            end
            MultiCastSlotButton1:SetPoint("BOTTOMLEFT",b:GetParent(),"BOTTOMLEFT",x,3)
        elseif show then b:SetPoint("LEFT",_G["MultiCastSlotButton"..bar.numActiveSlots],"RIGHT",8,0) end
        b:SetShown(show)
    end
end

-- Share the known page cache with the replacement flyout loader. The
-- configured source otherwise creates unregistered, zero-sized buttons.
local replace={MultiCastFlyoutFrame_LoadSlotSpells=true,MultiCastFlyoutFrame_LoadPageSpells=true,
    MultiCastSummonSpellButton_Update=true,HasMultiCastActionPage=true,ChangeMultiCastActionPage=true,
    MultiCastActionBarFrame_Update=true,MultiCastActionBarFrame_OnEvent=true,MultiCastFlyoutFrame_ToggleFlyout=true,
    MultiCastFlyoutFrameOpenButton_OnClick=true,MultiCastFlyoutButton_OnClick=true}
for name,fn in pairs(api) do bind(name,fn,replace[name]) end
-- Named census frames lack the XML initial IDs and handlers.
Mixin(bar,TotemActionBarMixin)
bar:OnLoad()
bar.numActiveSlots,bar.currentPage=0,1
bar:Hide()
for i=1,pages do _G["MultiCastActionPage"..i]:SetShown(i==1) end
for i=1,pages*perPage do
    local b=_G["MultiCastActionButton"..i]
    b:SetID(i)
    b:SetSize(30,30)
    b.buttonType,b.buttonIndex="MULTICASTACTIONBUTTON",i
    b.CalculateAction=SecureActionButtonMixin.CalculateAction
end
for kind,b in pairs({Summon=MultiCastSummonSpellButton,Recall=MultiCastRecallSpellButton}) do
    b:SetID(1)
    b:SetSize(30,30)
    b.buttonType="MULTICAST"..kind:upper().."BUTTON"
    b.UpdateHotkeys=ActionBarActionButtonMixin.UpdateHotkeys
    b:SetScript("OnEvent",kind=="Summon" and MultiCastSummonSpellButton_OnEvent or MultiCastSpellButton_OnEvent)
end
local f=MultiCastFlyoutFrame
f:Hide()
MultiCastFlyoutFrameOpenButton:Hide()
MultiCastFlyoutFrameCloseButton:SetSize(28,18)
MultiCastFlyoutFrameCloseButton:SetParent(f)
for _,event in ipairs({"OnShow","OnHide"}) do f:SetScript(event,_G["MultiCastFlyoutFrame_"..event]) end
