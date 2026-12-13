-- Level 9. Blizzard_UIPanels_Game/{Vanilla,Mainline}/QuestInfo.lua and QuestInfo.xml.
local st, installed, era = ...
local info, rewards = QuestInfoFrame, QuestInfoRewardsFrame
if not info or not rewards or not QuestInfoObjectivesFrame then return end
local function bind(target, key, path, fn)
    -- Vanilla's Lua references GetQuestLogCriteriaSpell, absent in the Era census.
    local missing = era and path=="QuestInfo_ShowSpecialObjectives" and not GetQuestLogCriteriaSpell
    if target and (st.generated[path] and target[key] == st.generated[path] or missing and st.installedFrom[path]=="blizzard-ui") then
        installed[#installed+1] = path
        target[key] = fn
        st.generated[path], st.installedFrom[path] = nil, "fake_questinfo.lua"
    end
end

-- XML parentArray and OnLoad bindings are absent in the captured frames.
info.material, info.rewardsFrame = "Parchment", rewards
QuestInfoObjectivesFrame.Objectives = {QuestInfoObjective1}
QuestInfoTimerFrame:SetSize(1,1)
QuestInfoTimerFrame:SetPoint("CENTER",UIParent)
QuestInfoTimerText:SetParent(QuestInfoTimerFrame)
QuestInfoTimerText:SetPoint("TOPLEFT",QuestInfoTimerFrame)
local function rewardSetup(frame, size, prefix)
    frame.buttonTemplate = size.."QuestRewardItemButtonTemplate"
    frame.RewardButtons = {_G[frame:GetName().."QuestInfoItem1"]}
    frame.spellHeaderPool = CreateFontStringPool(frame,"BACKGROUND",0,prefix.."QuestInfoSpellHeaderTemplate")
end
rewardSetup(rewards,"Large","")
rewardSetup(MapQuestInfoRewardsFrame,"Small","Map")
local api, active, contrast = {}, nil, false
local function selectedID()
    if info.questLog then return C_QuestLog.GetSelectedQuest() end
    return GetQuestID()
end
local function isDungeon(tag)
    local t = Enum.QuestTag
    return tag==t.Dungeon or tag==t.Raid or tag==t.Raid10 or tag==t.Raid25
end
if not era then
    local function contrastValue(value) return tonumber(value or GetCVarNumberOrDefault("QuestTextContrast")) end
    bind(QuestTextContrast,"IsEnabled","QuestTextContrast.IsEnabled",function(value) return contrastValue(value)>0 end)
    bind(QuestTextContrast,"UseLightText","QuestTextContrast.UseLightText",function(value) return contrastValue(value)==4 end)
    -- Blizzard_FrameXMLUtil/Mainline/QuestUtils.lua
    function api.QuestUtils_GetQuestDecorationLink(kind,id,icon,w,h)
        return ("|H%s:%d|h%s|h"):format(kind,id,CreateAtlasMarkup(icon,w,h))
    end
    function api.QuestUtils_GetReplayQuestDecoration(id,large)
        return QuestUtils_GetQuestDecorationLink("questReplay",id,large and "QuestSharing-ReplayIcon" or "QuestSharing-QuestLog-Replay",large and 18 or 19,16)
    end
    function api.QuestUtils_GetDisabledQuestDecoration(id,large)
        local size = large and 10 or 20
        return QuestUtils_GetQuestDecorationLink("questDisabled",id,"QuestSharing-QuestDetails-Padlock",size,size)
    end
    function api.QuestUtils_DecorateQuestText(id,text,large,skipReplay,skipDisabled,skipTypes)
        if not text then return "" end
        local prefix = ""
        if not skipReplay and C_QuestLog.IsQuestReplayable(id) then
            prefix = QuestUtils_GetReplayQuestDecoration(id,large)
        elseif not skipDisabled and C_QuestLog.IsQuestDisabledForSession(id) then
            prefix = QuestUtils_GetDisabledQuestDecoration(id,large)
        end
        if not skipTypes then
            local tag,label,icon = QuestUtil.GetQuestTypeDetails(id)
            local size = 14
            if not isDungeon(tag) then
                local kind
                kind,label,icon = QuestUtil.GetQuestClassificationDetails(id,true)
                if not kind or kind==Enum.QuestClassification.Normal then return prefix..text end
                if kind==Enum.QuestClassification.Campaign then size=11 end
            end
            prefix = prefix..QuestUtils_GetQuestDecorationLink(label,id,icon,size,size).." "
        end
        return prefix..text
    end
    function api.QuestInfo_OnHyperlinkEnter(self,link)
        local kind,id=LinkUtil.SplitLinkData(link)
        local title, body
        if kind=="questReplay" then
            title,body=QUEST_SESSION_REPLAY_TOOLTIP_TITLE_ENABLED,QUEST_SESSION_REPLAY_TOOLTIP_BODY_ENABLED
        elseif kind=="questDisabled" then
            title,body=QUEST_SESSION_ON_HOLD_TOOLTIP_TITLE,QUEST_SESSION_ON_HOLD_TOOLTIP_TEXT
        else
            local tag, label=QuestUtil.GetQuestTypeDetails(id)
            if isDungeon(tag) then title=label
            else
                local class=C_QuestInfoSystem.GetQuestClassification(id)
                local data=QuestUtil.GetQuestClassificationInfo(class)
                if not data then return end
                title=data.text
                if class==Enum.QuestClassification.Questline then
                    local line=C_QuestLine.GetQuestLineInfo(id,nil,true)
                    if line then body=line.questLineName end
                elseif class==Enum.QuestClassification.Recurring then
                    local time=C_TaskQuest.GetQuestTimeLeftSeconds(id)
                    if time then body=BONUS_OBJECTIVE_TIME_LEFT:format(QuestTimeRemainingFormatter:Format(time)) end
                end
            end
        end
        if title then
            GameTooltip:SetOwner(self,"ANCHOR_CURSOR_RIGHT")
            GameTooltip_SetTitle(GameTooltip,title)
            GameTooltip_AddNormalLine(GameTooltip,body)
            GameTooltip:Show()
        end
    end
    function api.QuestInfo_OnHyperlinkLeave() GameTooltip:Hide() end
end

-- Vanilla uses a fixed table for the quest parchment instead of a theme API.
local function vanillaSeal(id)
    if id==47221 or id==47835 then return "QuestBG-TheHandofFate" end
    local side, king, seal
    if id==40519 then side,king="Alliance",QUEST_KING_VARIAN_WRYNN
    elseif id==43926 then side,king="Horde",QUEST_WARCHIEF_VOLJIN
    elseif id==49929 or id==46727 or id==52058 or id==53370 then side,king="Alliance",QUEST_KING_ANDUIN_WRYNN
    elseif id==49930 or id==50668 or id==53372 then side,king="Horde",QUEST_WARCHIEF_SYLVANAS_WINDRUNNER
    elseif id==50476 then side,seal="Horde",true
    elseif id==51795 then side="Alliance"
    elseif id==51796 then side="Horde"
    else return end
    local bg="QuestBG-"..side
    if not (king or seal) then return bg end
    local color=side=="Alliance" and "|cff042c54" or "|cff480404"
    return bg,{bgAtlas=bg,text=king and color..king.."|r",sealAtlas="Quest-"..side.."-WaxSeal"}
end
local function materialBackground(parent)
    local outer=parent:GetParent():GetParent()
    local bg=outer.SealMaterialBG
    if not era and QuestTextContrast.IsEnabled() then bg:Hide(); return end
    local id=outer.questID
    if not active.questLog then id=GetQuestID() end
    if era then
        local atlas,seal=vanillaSeal(id)
        bg:Hide()
        QuestInfoSealFrame.sealInfo=seal
        if atlas then bg:SetAtlas(atlas); bg:Show() end
    else
        local theme=C_QuestLog.GetQuestDetailsTheme(id)
        QuestInfoSealFrame.theme=theme
        bg:SetShown(theme and theme.background)
        if theme and theme.background then bg:SetAtlas(theme.background) end
    end
end
local function colors(material)
    local light=not era and QuestTextContrast.UseLightText()
    if info.material==material and contrast==light then return end
    info.material,contrast=material,light
    local body,header=GetMaterialTextColors(light and "Stone" or material)
    for _,region in ipairs({QuestInfoTitleHeader,QuestInfoDescriptionHeader,QuestInfoObjectivesHeader,rewards.Header}) do
        region:SetTextColor(unpack(header))
    end
    for _,region in ipairs({QuestInfoDescriptionText,QuestInfoObjectivesText,QuestInfoGroupSize,QuestInfoRewardText,
        rewards.ItemChooseText,rewards.ItemReceiveText,rewards.PlayerTitleText,rewards.XPFrame.ReceiveText}) do
        region:SetTextColor(unpack(body))
    end
    if not era then
        QuestInfoTimerText:SetTextColor(unpack(body))
        QuestInfoSpellObjectiveLearnLabel:SetTextColor(unpack(body))
        rewards.QuestSessionBonusReward:SetTextColor(unpack(body))
    end
    local pool=rewards.spellHeaderPool
    pool.textR,pool.textG,pool.textB=unpack(body)
end
function api.QuestInfo_Display(template,parent,accept,material,map)
    active=template
    if template.canHaveSealMaterial then materialBackground(parent) end
    info.questLog,info.chooseItems,info.acceptButton=template.questLog,template.chooseItems,accept
    if info.mapView~=map then
        info.mapView=map
        info.rewardsFrame=map and MapQuestInfoRewardsFrame or rewards
        if map then rewards:Hide() else MapQuestInfoRewardsFrame:Hide() end
    end
    colors(material)
    if not era and not parent.questInfoHyperlinksInstalled then
        parent.questInfoHyperlinksInstalled=true
        assert(parent:GetScript("OnHyperlinkEnter")==nil)
        parent:SetHyperlinksEnabled(true)
        parent:SetScript("OnHyperlinkEnter",QuestInfo_OnHyperlinkEnter)
        parent:SetScript("OnHyperlinkLeave",QuestInfo_OnHyperlinkLeave)
    end
    local elements,last=template.elements
    for i=1,#elements,3 do
        local frame,bottom=elements[i](parent)
        if frame then
            frame:SetParent(parent)
            frame:ClearAllPoints()
            frame:SetPoint("TOPLEFT",last or parent,last and "BOTTOMLEFT" or "TOPLEFT",elements[i+1],elements[i+2])
            last=bottom or frame
        end
    end
end
function api.QuestInfo_ShowSeal(parent)
    local frame=QuestInfoSealFrame
    local text,atlas
    if era then
        frame:SetPoint("CENTER",parent or UIParent)
        if not frame.sealInfo then frame:Hide(); return nil end
        text,atlas=frame.sealInfo.text,frame.sealInfo.sealAtlas
        frame.Text:SetShown(text~=nil)
    else
        local theme=frame.theme
        if not theme or (theme.signature=="" and not theme.seal) then frame:Hide(); return nil end
        frame:SetPoint("CENTER",parent or UIParent)
        text,atlas=theme.signature,theme.seal
    end
    if text then frame.Text:SetText(text) end
    frame.Texture:SetShown(atlas~=nil)
    if atlas then
        frame.Texture:SetAtlas(atlas,true)
        frame.Texture:SetPoint("TOPLEFT",active.sealXOffset,active.sealYOffset)
    end
    frame:Show()
    return frame
end
function api.QuestInfo_ShowTitle()
    local title
    if info.questLog then
        if era then title=GetQuestLogTitle(GetQuestLogSelection()) or ""
        else title=C_QuestLog.GetTitleForQuestID(C_QuestLog.GetSelectedQuest()) end
    else title=GetTitleText() end
    if not era then title=QuestUtils_DecorateQuestText(selectedID(),title,true) end
    if info.questLog and IsCurrentQuestFailed() then
        title=era and title.." - ("..FAILED..")" or QUEST_TITLE_FORMAT_FAILED:format(title)
    end
    QuestInfoTitleHeader:SetText(title)
    QuestInfoTitleHeader:SetWidth(active.contentWidth)
    return QuestInfoTitleHeader
end
function api.QuestInfo_AdjustTitleWidth(delta) QuestInfoTitleHeader:SetWidth(active.contentWidth+delta) end
local function normalText(region)
    local color=GetMaterialTextColors(QuestTextContrast.UseLightText() and "Stone" or "Default")
    region:SetTextColor(unpack(color))
end
function api.QuestInfo_ShowType()
    local label=QuestInfoQuestType
    if era then
        local id=select(8,GetQuestLogTitle(GetQuestLogSelection()))
        local markup=QuestUtils_GetQuestTypeTextureMarkupString(id)
        label:SetShown(markup~=nil)
        if markup then label:SetText(markup); return label end
    else
        local added=QuestUtil.SetQuestLegendToFontString(selectedID(),label)
        label:SetShown(added)
        if added then normalText(label); return label end
    end
end
function api.QuestInfo_ShowDescriptionText()
    local source=info.questLog and GetQuestLogQuestText or GetQuestText
    QuestInfoDescriptionText:SetText((source()))
    QuestInfoDescriptionText:SetWidth(era and 270 or active.contentWidth)
    return QuestInfoDescriptionText
end
function api.QuestInfo_ShowObjectivesText()
    local text
    if info.questLog then text=select(2,GetQuestLogQuestText()) else text=GetObjectiveText() end
    QuestInfoObjectivesText:SetText(text)
    QuestInfoObjectivesText:SetWidth(era and 270 or active.contentWidth)
    return QuestInfoObjectivesText
end
function api.QuestInfo_ShowObjectives()
    local frame=QuestInfoObjectivesFrame
    local rows,count=frame.Objectives,0
    local function show(text,done)
        count=count+1
        local row=rows[count]
        if not row then
            row=frame:CreateFontString("QuestInfoObjective"..count,"BACKGROUND","QuestFontNormalSmall")
            row:SetPoint("TOPLEFT",rows[count-1],"BOTTOMLEFT",0,-2)
            row:SetJustifyH("LEFT")
            rows[count]=row
        end
        if era then
            local c=done and .2 or 0
            row:SetTextColor(c,c,c)
        elseif done then
            local c=QuestTextContrast.UseLightText() and QUEST_OBJECTIVE_COMPLETED_FONT_COLOR_DARK_BACKGROUND or QUEST_OBJECTIVE_COMPLETED_FONT_COLOR
            row:SetTextColor(c:GetRGB())
        else normalText(row) end
        row:SetText(done and text.." ("..COMPLETE..")" or text)
        row:SetWidth(active.contentWidth)
        row:Show()
    end
    if not era then
        local waypoint=C_QuestLog.GetNextWaypointText(selectedID())
        if waypoint then show(WAYPOINT_OBJECTIVE_FORMAT_OPTIONAL:format(waypoint)) end
    end
    for i=1,GetNumQuestLeaderBoards() do
        local text,kind,done=GetQuestLogLeaderBoard(i)
        if kind~="spell" and kind~="log" and count<MAX_OBJECTIVES then
            show(text and text~="" and text or kind,done)
        end
    end
    for i=count+1,#rows do rows[i]:Hide() end
    frame:SetShown(count>0)
    if count>0 then return frame,rows[count] end
    return nil
end
function api.QuestInfo_ShowSpecialObjectives()
    local id,name,texture,done
    if info.questLog then
        if GetQuestLogCriteriaSpell then id,name,texture,done=GetQuestLogCriteriaSpell() end
    else id,name,texture,done=GetCriteriaSpell() end
    local frame,spell,label=QuestInfoSpecialObjectivesFrame,QuestInfoSpellObjectiveFrame,QuestInfoSpellObjectiveLearnLabel
    if not id then spell:Hide(); label:Hide(); frame:Hide(); return nil end
    spell.Icon:SetTexture(texture)
    spell.Name:SetText(name)
    spell.spellID=id
    spell:ClearAllPoints()
    label:SetPoint("TOPLEFT",0,0)
    spell:SetPoint("TOPLEFT",label,"BOTTOMLEFT",0,-4)
    done=done and info.questLog
    label:SetText(done and LEARN_SPELL_OBJECTIVE.." ("..COMPLETE..")" or LEARN_SPELL_OBJECTIVE)
    if era then
        local c=done and .2 or 0
        label:SetTextColor(c,c,c)
    elseif done then label:SetTextColor(QUEST_OBJECTIVE_DISABLED_FONT_COLOR:GetRGB()) end
    label:Show()
    spell:Show()
    frame:SetHeight(spell:GetHeight()+label:GetHeight())
    frame:Show()
    return frame
end
function api.QuestInfoTimerFrame_OnUpdate(self,elapsed)
    if self.timeLeft then
        self.timeLeft=math.max(self.timeLeft-elapsed,0)
        QuestInfoTimerText:SetText(TIME_REMAINING.." "..SecondsToTime(self.timeLeft))
    end
end
function api.QuestInfo_ShowTimer()
    local frame,text=QuestInfoTimerFrame,QuestInfoTimerText
    frame.timeLeft=GetQuestLogTimeLeft()
    if not frame.timeLeft then frame:Hide(); return nil end
    text:SetText(TIME_REMAINING.." "..SecondsToTime(frame.timeLeft))
    text:SetWidth(active.contentWidth)
    frame:SetHeight(frame:GetTop()-text:GetTop()+text:GetHeight())
    frame:Show()
    return frame
end
function api.QuestInfo_ShowRequiredMoney()
    local get=era and GetQuestLogRequiredMoney or C_QuestLog.GetRequiredMoney
    local amount=get()
    if amount<=0 then QuestInfoRequiredMoneyFrame:Hide(); return nil end
    MoneyFrame_Update("QuestInfoRequiredMoneyDisplay",amount)
    local enough=amount<=GetMoney()
    local c=enough and .2 or 0
    QuestInfoRequiredMoneyText:SetTextColor(c,c,c)
    SetMoneyFrameColor("QuestInfoRequiredMoneyDisplay",enough and "white" or "red")
    QuestInfoRequiredMoneyFrame:Show()
    return QuestInfoRequiredMoneyFrame
end
if not era then
    function api.QuestInfo_ShowGroupSize()
        local n
        if info.questLog then n=C_QuestLog.GetSuggestedGroupSize(C_QuestLog.GetSelectedQuest())
        else n=GetSuggestedGroupSize() end
        if n<=0 then QuestInfoGroupSize:Hide(); return nil end
        QuestInfoGroupSize:SetText(QUEST_SUGGESTED_GROUP_NUM:format(n))
        QuestInfoGroupSize:Show()
        return QuestInfoGroupSize
    end
end
function api.QuestInfo_ShowDescriptionHeader() return QuestInfoDescriptionHeader end
function api.QuestInfo_ShowObjectivesHeader() return QuestInfoObjectivesHeader end
function api.QuestInfo_ShowAnchor() return QuestInfoAnchor end
function api.QuestInfo_ShowSpacer()
    if not era then QuestInfo_AdjustSpacerHeight(5) end
    return QuestInfoSpacerFrame
end
function api.QuestInfo_AdjustSpacerHeight(height) QuestInfoSpacerFrame:SetHeight(height) end
function api.QuestInfo_ShowRewardText()
    QuestInfoRewardText:SetText(GetRewardText())
    return QuestInfoRewardText
end
function api.QuestInfoItem_OnClick(button)
    if button.type=="choice" then
        QuestInfoItemHighlight:SetPoint("TOPLEFT",button,"TOPLEFT",-8,7)
        QuestInfoItemHighlight:Show()
        info.itemChoice=button:GetID()
    end
end
function api.QuestInfoItem_IsSelected(button) return button.type=="choice" and info.itemChoice==button:GetID() end
function api.QuestInfo_GetNumRewardRows() return info.rewardsFrame.numRows-info.rewardsFrame.numHeaders end
function api.QuestInfo_ShowAlphaDependentText(parent)
    for _,frame in ipairs(parent.alphaDependentText or {}) do frame:SetAlpha(1) end
end
function api.QuestInfo_HideAlphaDependentText(parent)
    for _,frame in ipairs(parent.alphaDependentText or {}) do frame:SetAlpha(0) end
end
function api.QuestInfo_FadeInAlphaDependentText(parent,duration)
    for _,frame in ipairs(parent.alphaDependentText or {}) do
        if frame:IsShown() then UIFrameFadeIn(frame,duration) end
    end
end

for name, fn in pairs(api) do bind(_G,name,name,fn) end

-- Captured function values in template arrays are detached from installed handlers.
-- Preserve offsets and per-run template edits, including custom reward callbacks.
local function attach(template, order)
    if not template then return end
    local i = 1
    for name in order:gmatch("%S+") do
        template.elements[i] = _G["QuestInfo_Show"..name]
        i = i+3
    end
end
local log = (era and "Title Type " or "Title ").."ObjectivesText Timer Objectives SpecialObjectives RequiredMoney GroupSize DescriptionHeader DescriptionText Seal "
attach(QUEST_TEMPLATE_LOG,log.."Rewards Spacer")
attach(QUEST_TEMPLATE_MAP_DETAILS,log.."Spacer")
attach(QUEST_TEMPLATE_MAP_REWARDS,"Rewards")
attach(QUEST_TEMPLATE_DETAIL,"Title DescriptionText Seal ObjectivesHeader ObjectivesText SpecialObjectives GroupSize Rewards Spacer")
attach(QUEST_TEMPLATE_REWARD,"Title RewardText Rewards Spacer")
