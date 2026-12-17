-- Blizzard_GameTooltip Classic/Mainline and Blizzard_SharedXML SharedTooltipTemplates.
local st,installed,era=...
local api={}
function api.GameTooltip_SetBasicTooltip(t,text,x,y,wrap)
    t:SetOwner(UIParent,"ANCHOR_NONE")
    t:ClearAllPoints()
    t:SetPoint("BOTTOMLEFT",UIParent,"BOTTOMLEFT",x,y)
    local r,g,b=HIGHLIGHT_FONT_COLOR:GetRGB()
    t:SetText(text,r,g,b,1,wrap)
end
function api.GameTooltip_ShowSimpleTooltip(t,text,color,wrap,owner,point,x,y)
    t:SetOwner(owner,point,x,y)
    GameTooltip_SetTitle(t,text,color,wrap)
    t:Show()
end
function api.GameTooltip_HideResetCursor() GameTooltip:Hide();ResetCursor() end
function api.GameTooltip_HideTooltip(t) t:Hide() end
function api.GameTooltip_SetBottomText(t,text,color)
    local f=t.BottomFontString
    if f then f:Show();f:SetText(text);f:SetVertexColor(color:GetRGBA()) end
end
function api.GameTooltip_SetBottomInstructions(t,...)
    GameTooltip_SetBottomText(t,table.concat({...},"\n"),GREEN_FONT_COLOR)
end
function api.GameTooltip_CalculatePadding(t)
    local item,footer=t.ItemTooltip,t.BottomFontString
    local hasItem=(era or item) and item:IsShown()
    local hasFooter=footer and footer:IsShown()
    if not era and not hasItem and not hasFooter then
        if t.ClearPadding then t:ClearPadding() end
        return
    end
    local width,height=0,0
    if hasItem then
        width,height=item:GetSize()
        width=width+9
    end
    if hasFooter then
        local w,h=footer:GetSize()
        width=math.max(width,w+20)
        height=height+h+7
        if item then item:SetPoint("BOTTOMLEFT",footer,"TOPLEFT",0,10) end
    elseif item then item:SetPoint("BOTTOMLEFT",10,13) end
    if not era and t:GetObjectType()~="GameTooltip" then return end
    local right,bottom=t:GetPadding()
    width=math.max(0,width-(t:GetWidth()-right))
    if height>0 then height=height+5 end
    if math.abs(width-right)>.5 or math.abs(height-bottom)>.5 then
        if era then t:SetPadding(width,height) else t:SetPadding(width,height,0,0) end
    end
end
function api.GameTooltip_OnTooltipAddMoney(t,cost,maximum)
    local function line(prefix,label,amount)
        GameTooltip_AddHighlightLine(t,prefix..label..": "..MoneyFormatterUtil.FormatMoney(amount,GameTooltipMoneyFormat))
    end
    if not maximum or maximum<1 then line("",SELL_PRICE,cost)
    else
        GameTooltip_AddColoredLine(t,SELL_PRICE..":",HIGHLIGHT_FONT_COLOR)
        line("    ",MINIMUM,cost)
        line("    ",MAXIMUM,maximum)
    end
end
function api.GameTooltip_ClearAllStatusBars(t)
    GameTooltip_ClearStatusBars(t)
    GameTooltip_ClearStatusBarWatch(t)
end
function api.GameTooltip_ShowStatusBar(t,lo,hi,value,text)
    if t.statusBarPool then GameTooltip_ClearStatusBars(t)
    else t.statusBarPool=CreateFramePool("STATUSBAR",t,"TooltipStatusBarTemplate") end
    GameTooltip_AddStatusBar(t,lo,hi,value,text)
end
function api.GameTooltip_AddStatusBar(t,lo,hi,value,text)
    GameTooltip_AddBlankLinesToTooltip(t,1)
    local line=t:NumLines()
    local bar=t.statusBarPool:Acquire()
    bar.Text:SetText(text or "")
    bar:SetMinMaxValues(lo,hi)
    bar:SetValue(value)
    bar:Show()
    bar:SetPoint("LEFT",t:GetLeftLine(line),"LEFT",0,-2)
    bar:SetPoint("RIGHT",t,"RIGHT",-9,0)
    bar:Show()
    t:SetMinimumWidth(140)
end
function api.GameTooltip_AddProgressBar(tip,min,max,value,text)
    local frame=tip.progressBarPool:Acquire()
    frame.Bar.Label:SetText(text)
    frame.Bar:SetMinMaxValues(min,max)
    frame.Bar:SetValue(value)
    frame:SetAlpha(1)
    if era then frame:Show() end
    GameTooltip_InsertFrame(tip,frame)
end
function api.GameTooltip_ShowProgressBar(tip,min,max,value,text)
    if not tip.progressBarPool then tip.progressBarPool=CreateFramePool("FRAME",tip,"TooltipProgressBarTemplate")
    else GameTooltip_ClearProgressBars(tip) end
    GameTooltip_AddProgressBar(tip,min,max,value,text)
end
function api.EmbeddedItemTooltip_UpdateSize(f)
    if f.Tooltip:IsShown() then
        f:SetSize(f.Tooltip:GetWidth()+f.Icon:GetWidth(),math.max(f.Tooltip:GetHeight()-22,f.Icon:GetHeight()))
    elseif f.FollowerTooltip:IsShown() then f:SetSize(f.FollowerTooltip:GetSize()) end
    if not era then GameTooltip_CalculatePadding(f:GetParent()) end
end
function api.EmbeddedItemTooltip_Hide(f)
    f:Hide()
    GameTooltip_CalculatePadding(f:GetParent())
end
function api.EmbeddedItemTooltip_Clear(f)
    f.Icon:Hide()
    f.IconBorder:Hide()
    f.Tooltip:Hide()
    f.FollowerTooltip:Hide()
end
function api.EmbeddedItemTooltip_PrepareForItem(f)
    EmbeddedItemTooltip_Clear(f)
    f.Icon:Show()
    f.IconBorder:Show()
    f.Tooltip:Show()
end
function api.EmbeddedItemTooltip_PrepareForSpell(f)
    EmbeddedItemTooltip_Clear(f)
    f.Icon:Show()
    f.Tooltip:Show()
end
function api.EmbeddedItemTooltip_PrepareForFollower(f)
    EmbeddedItemTooltip_Clear(f)
    f.FollowerTooltip:Show()
end
local function anchor(f) f.Tooltip:SetPoint("TOPLEFT",f.Icon,"TOPRIGHT",0,10) end
local function startItem(f,id)
    f.itemID,f.spellID=id,nil
    f:Show()
    EmbeddedItemTooltip_PrepareForItem(f)
    f.Tooltip:SetOwner(f,"ANCHOR_NONE")
end
local function finishItem(f,id,quality,texture,count)
    SetItemButtonQuality(f,quality,id)
    SetItemButtonCount(f,count)
    f.Icon:SetTexture(texture)
    f.itemTextureSet=texture~=nil
    anchor(f)
    EmbeddedItemTooltip_UpdateSize(f)
end
function api.EmbeddedItemTooltip_OnTooltipSetItem(f)
    if f.itemID and not f.itemTextureSet then
        local texture=select(10,C_Item.GetItemInfo(f.itemID))
        if texture then f.Icon:SetTexture(texture) end
    end
end
function api.EmbeddedItemTooltip_SetItemByID(f,id,count)
    local _,_,quality,_,_,_,_,_,_,texture=C_Item.GetItemInfo(id)
    startItem(f,id)
    f.Tooltip:SetItemByID(id)
    finishItem(f,id,quality,texture,era and 1 or count or 1)
end
function api.EmbeddedItemTooltip_SetItemByQuestReward(f,index,quest,kind,collection)
    if not era and not index then return false end
    kind=era and "reward" or kind or "reward"
    local getter=kind=="choice" and GetQuestLogChoiceInfo or GetQuestLogRewardInfo
    local name,texture,count,quality,_,id=getter(index,quest)
    if not name or not texture then return false end
    startItem(f,id)
    if era then f.Tooltip:SetQuestLogItem(kind,index,quest)
    else f.Tooltip:SetQuestLogItem(kind,index,quest,collection) end
    finishItem(f,id,quality,texture,count)
    return true
end
function api.EmbeddedItemTooltip_SetCurrencyByID(f,id,quantity)
    local info=C_CurrencyInfo.GetCurrencyInfo(id)
    if not info.name or not info.iconFileID then return false end
    f.itemID,f.spellID,f.itemTextureSet=nil,nil,false
    EmbeddedItemTooltip_PrepareForItem(f)
    f.Tooltip:SetOwner(f,"ANCHOR_NONE")
    anchor(f)
    local _,texture,count,quality=CurrencyContainerUtil.GetCurrencyContainerInfo(id,quantity,info.name,info.iconFileID,info.quality)
    f.Tooltip:SetCurrencyByID(id,quantity)
    SetItemButtonQuality(f,quality,id)
    f.Icon:SetTexture(texture)
    SetItemButtonCount(f,count)
    f:Show()
    EmbeddedItemTooltip_UpdateSize(f)
    return true
end
local function spell(f,id,texture,quest)
    if not texture then return false end
    f.itemID,f.spellID=nil,id
    f:Show()
    EmbeddedItemTooltip_PrepareForSpell(f)
    f.Tooltip:SetOwner(f,"ANCHOR_NONE")
    if quest then f.Tooltip:SetSpellByID(id,nil,true)
    else f.Tooltip:ProcessInfo(CreateBaseTooltipInfo("GetSpellByID",id)) end
    SetItemButtonQuality(f,Enum.ItemQuality.Common)
    SetItemButtonCount(f,0)
    f.Icon:SetTexture(texture)
    anchor(f)
    EmbeddedItemTooltip_UpdateSize(f)
    return true
end
function api.EmbeddedItemTooltip_SetSpellWithTextureByID(f,id,texture)
    return spell(f,id,texture,false)
end
function api.EmbeddedItemTooltip_SetSpellByFirstQuestReward(f,quest)
    local spells=C_QuestInfoSystem.GetQuestRewardSpells(quest)
    if spells and spells[1] then return EmbeddedItemTooltip_SetSpellByQuestReward(f,spells[1],quest) end
    return false
end
function api.EmbeddedItemTooltip_SetSpellByQuestReward(f,id,quest)
    local info=C_QuestInfoSystem.GetQuestRewardSpellInfo(quest,id)
    if not info then return false end
    if info.garrFollowerID then
        f:Show()
        EmbeddedItemTooltip_PrepareForFollower(f)
        local data=GarrisonFollowerTooltipTemplate_BuildDefaultDataForID(info.garrFollowerID)
        if data then GarrisonFollowerTooltipTemplate_SetGarrisonFollower(f.FollowerTooltip,data) end
        EmbeddedItemTooltip_UpdateSize(f)
        return true
    end
    if info.name then return spell(f,id,info.texture,true) end
    return false
end
function api.ExtractQuestRewardID(link) return link:match("^questreward:(%d+)$") end
if era then
    function api.GameTooltip_OnUpdate(t,elapsed)
        if t.recalculatePadding then
            t.recalculatePadding=nil
            GameTooltip_CalculatePadding(t)
        end
        t.updateTooltip=(t.updateTooltip or TOOLTIP_UPDATE_TIME)-elapsed
        if t.updateTooltip>0 then return end
        t.updateTooltip=TOOLTIP_UPDATE_TIME
        if not t.shoppingTooltips[1]:IsShown() then t.needsReset=true end
        local owner=t:GetOwner()
        if owner and owner.UpdateTooltip then owner:UpdateTooltip()
        elseif t.UpdateTooltip then t:UpdateTooltip() end
    end
    function api.GameTooltip_OnTooltipSetUnit(t)
        if t:IsUnit("mouseover") then t:GetLeftLine(1):SetTextColor(GameTooltip_UnitColor("mouseover")) end
        GameTooltip_HideBattlePetTooltip()
    end
    function api.GameTooltip_UpdateStyle(t) SharedTooltip_SetBackdropStyle(t,nil) end
    function api.GameTooltip_OnTooltipSetShoppingItem(t) GameTooltip_UpdateStyle(t) end
    function api.GameTooltip_OnTooltipSetItem(t)
        if IsModifiedClick("COMPAREITEMS") or GetCVarBool("alwaysCompareItems") and not t:IsEquippedItem() then
            GameTooltip_ShowCompareItem(t)
        else GameTooltip_HideShoppingTooltips(t) end
        GameTooltip_HideBattlePetTooltip()
        GameTooltip_UpdateStyle(t)
    end
    function api.GameTooltip_ShowCompareSpell() return false end
    function api.GameTooltip_OnTooltipSetSpell(t)
        if not IsModifiedClick("COMPAREITEMS") and not GetCVarBool("alwaysCompareItems") or not GameTooltip_ShowCompareSpell(t) then
            GameTooltip_HideShoppingTooltips(t)
        end
        GameTooltip_HideBattlePetTooltip()
    end
else
    function api.GameTooltip_OnShow(t)
        NarratableTooltipMixin.OnShow(t)
        if EditModeManagerFrame and GameTooltipDefaultContainer and EditModeManagerFrame:IsEditModeActive()
            and GameTooltipDefaultContainer:IsShown() and select(2,t:GetPoint())==GameTooltipDefaultContainer then
            t:Hide()
            return
        end
        GameTooltip_CalculatePadding(t)
    end
    function api.GameTooltip_ShowHyperlink(t,link,class,spec,clear)
        local quest=ExtractQuestRewardID(link)
        if quest then GameTooltip_AddQuestRewardsToTooltip(t,quest,TOOLTIP_QUEST_REWARDS_STYLE_NO_HEADER)
        else
            local info=CreateBaseTooltipInfo("GetHyperlink",link,class,spec)
            info.append=not clear
            t:ProcessInfo(info)
        end
    end
    function api.WorldMap_GetQuestTimeForTooltip(id)
        local seconds=C_TaskQuest.GetQuestTimeLeftSeconds(id)
        if seconds then
            local color=QuestUtils_GetQuestTimeColor(seconds)
            return WorldQuestsSecondsFormatter:Format(seconds),color,seconds
        end
    end
    function api.GameTooltip_AddQuestTimeToTooltip(t,id)
        local text,color=WorldMap_GetQuestTimeForTooltip(id)
        if text and color then GameTooltip_AddNormalLine(t,MAP_TOOLTIP_TIME_LEFT:format(color:WrapTextInColorCode(text))) end
    end
    function api.GameTooltip_CheckAddQuestTimeToTooltip(t,id)
        if C_QuestLog.ShouldDisplayTimeRemaining(id) then GameTooltip_AddQuestTimeToTooltip(t,id) end
    end
end
local function widgetLayout(container,rows)
    if not era then
        DefaultWidgetLayout(container,rows)
        container.shownWidgetCount=#rows
        return
    end
    local width,height=0,0
    for i,row in ipairs(rows) do
        row:SetPoint("TOPLEFT",rows[i-1] or container,i==1 and "TOPLEFT" or "BOTTOMLEFT",0,-10)
        height=height+row:GetHeight()+10
        width=math.max(width,row:GetWidth())
        row:EnableMouse(false)
    end
    container:SetHeight(height)
    container:SetWidth(width)
end
function api.GameTooltip_AddWidgetSet(t,id,padding)
    if era then
        if t.widgetSetID==id then GameTooltip_InsertFrame(t,t.widgetContainer);return end
        GameTooltip_ClearWidgetSet(t)
        if id then
            if t.widgetContainer then t.widgetContainer:SetParent(t)
            else t.widgetContainer=CreateFrame("FRAME",nil,t) end
            UIWidgetManager:RegisterWidgetSetContainer(id,t.widgetContainer,widgetLayout)
            GameTooltip_InsertFrame(t,t.widgetContainer)
        end
        t.widgetSetID=id
    elseif id then
        local f=t.widgetContainer
        if not f then
            f=CreateFrame("FRAME",nil,t,"UIWidgetContainerTemplate")
            t.widgetContainer=f
            f.verticalAnchorPoint,f.verticalRelativePoint="TOPLEFT","BOTTOMLEFT"
            f.showAndHideOnWidgetSetRegistration,f.disableWidgetTooltips=false,true
            f:Hide()
        end
        f:RegisterForWidgetSet(id,widgetLayout)
        if f.shownWidgetCount>0 then
            local used=GameTooltip_InsertFrame(t,f,padding)
            return used-(f:GetHeight()+(padding or 0))
        end
    end
end
for path,fn in pairs(api) do
    if st.generated[path] and _G[path]==st.generated[path] then
        _G[path]=fn
        st.generated[path],st.installedFrom[path]=nil,"fake_tipcontrols.lua"
        installed[#installed+1]=path
    end
end
