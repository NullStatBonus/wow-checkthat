-- Blizzard_FrameXML/{Classic,Mainline}/AlertFrameSystems.lua and Mainline ItemDisplay.lua.
local setup, forever, _, globals = ...
-- Era source calls the absent GetCurrencyIDFromLink and its private money formatter
-- treats a placeholder CVar callback result as colorblind mode even when disabled.
if not forever then setup.force.Loot, setup.force.MoneyWon = true, true end

local function color(quality)
    if forever then return ColorManager.GetColorDataForItemQuality(quality) end
    return ITEM_QUALITY_COLORS[quality]
end
local function qualityTexture(quality)
    return LOOTUPGRADEFRAME_QUALITY_TEXTURES[quality] or LOOTUPGRADEFRAME_QUALITY_TEXTURES[2]
end
local function paintName(frame, name, quality)
    frame.ItemName:SetText(name)
    local c = color(quality)
    if c then frame.ItemName:SetVertexColor(c.r, c.g, c.b) end
end
local function arrows(frame, texture)
    for i = 1, frame.numArrows or #frame.arrows do
        local arrow = frame["Arrow" .. i]
        if texture then arrow:SetAtlas(texture.arrow, true) else arrow:SetAlpha(0) end
    end
end

function setup.MoneyWon(frame, amount)
    frame.Amount:SetText(GetMoneyString(amount))
    PlaySound(SOUNDKIT.UI_EPICLOOT_TOAST)
end

function setup.LegendaryItem(frame, item)
    local name, link, rarity, _, _, _, _, _, _, icon = C_Item.GetItemInfo(item)
    frame.Icon:SetTexture(icon)
    paintName(frame, name, rarity)
    frame.hyperlink = link
    frame.Background2.animIn:Play()
    frame.Background3.animIn:Play()
    PlaySound(SOUNDKIT.UI_LEGENDARY_LOOT_TOAST)
end

function setup.LootUpgrade(frame, item, quantity, specID, baseQuality)
    local name, link, rarity, _, _, _, _, _, _, icon = C_Item.GetItemInfo(item)
    local base, upgrade = color(baseQuality), color(rarity)
    if base then frame.BaseQualityItemName:SetTextColor(base.r, base.g, base.b) end
    if upgrade then
        frame.UpgradeQualityItemName:SetTextColor(upgrade.r, upgrade.g, upgrade.b)
        frame.TitleText:SetTextColor(upgrade.r, upgrade.g, upgrade.b)
    end
    frame.Icon:SetTexture(icon)
    frame.BaseQualityItemName:SetText(name)
    frame.UpgradeQualityItemName:SetText(name)
    frame.WhiteText:SetText(name)
    frame.WhiteText2:SetText(name)
    frame.TitleText:SetFormattedText(LOOTUPGRADEFRAME_TITLE, _G["ITEM_QUALITY" .. rarity .. "_DESC"])
    frame.BaseQualityBorder:SetAtlas(qualityTexture(baseQuality).border, true)
    frame.UpgradeQualityBorder:SetAtlas(qualityTexture(rarity).border, true)
    arrows(frame, qualityTexture(rarity))
    frame.hyperlink = link
    PlaySound(SOUNDKIT.UI_EPICLOOT_TOAST)
end

local function details(item, quantity, currency, source)
    if forever or not currency then
        local name, texture, count, quality, link = ItemUtil.GetItemDetails(item,quantity,currency,source)
        return name, link, quality, texture, count
    end
    -- Era's stock currency toast uses a fallback because GetCurrencyIDFromLink is absent.
    local info = C_CurrencyInfo.GetCurrencyInfoFromLink(item)
    local name, texture, quality = info.name, info.iconFileID, info.quality
    if source == 10 then name = GARRISON_RESOURCES_LOOT:format(quantity)
    elseif quantity > 1 then name = CURRENCY_QUANTITY_TEMPLATE:format(quantity, name) end
    return name, item, quality, texture, quantity
end

local function lootIcon(f, texture, quality, quantity, background, specID, upgraded, currency, azerite, conduit)
    local atlas = LOOT_BORDER_BY_QUALITY[quality]
    f.Icon:SetTexture(texture)
    f.Icon:SetDrawLayer(background.iconUnderBG and "BACKGROUND" or "BORDER")
    f.IconBorder:SetShown(not background.noIconBorder)
    f.IconBorder:SetAtlas(atlas or (forever and "loottoast-itemborder-white" or "loottoast-itemborder-gold"))
    f.IconOverlay:Hide()
    if forever then
        f.IconBorderDropShadow:Hide()
        f.IconOverlay2:Hide()
        f.IconOverlay:SetVertexColor(1, 1, 1)
        f.IconOverlay:SetScale(conduit and .8 or 1)
        f.IconOverlay2:SetScale(conduit and .8 or 1)
        if conduit then
            f.IconOverlay:SetAtlas("ConduitIconFrame")
            f.IconOverlay:Show()
            f.IconOverlay2:SetAtlas("ConduitIconFrame-Corners")
            f.IconOverlay2:Show()
            local tint = ColorManager.GetColorDataForBagItemQuality(quality)
            if tint then f.IconOverlay:SetVertexColor(tint.r, tint.g, tint.b) end
        elseif azerite and not currency and not background.noIconBorder then
            f.IconOverlay:SetAtlas("LootToast-Azerite-Border")
            f.IconOverlay:Show()
        end
        local count = quantity or 1
        if count > 1 then f.Count:SetText(count > 9999 and "*" or count) end
        f.Count:SetShown(count > 1)
        f.ItemBurst:SetAlpha(0)
        f.ItemBorderGlow:SetAlpha(0)
        f.GlowSmokeBurst:SetAlpha(0)
    else
        f.IconBorder:SetDesaturated(not atlas)
    end
    -- Forever's SetSpecIconTexture tests the global atlas instead of its texture argument.
    local spec = specID and specID > 0 and not currency
    local visible = (forever and rawget(_G, "atlas") ~= nil) or (not forever and spec)
    if visible then f.SpecIcon:SetTexture(select(4, GetSpecializationInfoByID(specID))) end
    f.SpecIcon:SetShown(not not visible)
    f.SpecRing:SetShown(not not visible)
    f.animArrows:Stop()
    local upgrade = upgraded and (LOOTUPGRADEFRAME_QUALITY_TEXTURES[quality] or not forever and qualityTexture(quality))
    arrows(f, upgrade)
    if upgrade then f.animArrows:Play() end
end

function setup.Loot(frame, item, quantity, rollType, roll, specID, currency, faction, source, lesser, upgraded, corrupted, won, rated, secondary)
    if not forever then won, rated, corrupted, secondary = corrupted, won, nil, nil end
    local name, link, quality, texture, count = details(item, quantity, currency, source)
    local azerite = forever and C_AzeriteEmpoweredItem.IsAzeriteEmpoweredItemByID(link)
    local conduit = forever and C_Soulbinds.IsItemConduitByItemInfo(link)
    local key = won and "WonRoll" or "Default"
    if faction or rated then key = (faction and "" or "Rated") .. UnitFactionGroup("player")
    elseif source == 10 then key = "GarrisonCache"
    elseif forever and source == LOOT_SOURCE_TRADING_POST then key = "TradingPostCurrency"
    elseif corrupted then key = "Corrupted"
    elseif lesser then key = "LessAwesome"
    elseif upgraded then key = "Upgraded"
    elseif azerite then key = "Azerite"
    elseif conduit then key = "Conduit" end
    local info = LOOTWONALERTFRAME_VALUES[key]
    local bg = faction and frame.PvPBackground or rated and frame.RatedPvPBackground or info.bgAtlas and frame.BGAtlas or frame.Background
    for _, region in ipairs({frame.PvPBackground, frame.RatedPvPBackground, frame.BGAtlas, frame.Background}) do
        region:SetShown(region == bg)
    end
    if info.pvpAtlas then bg:SetAtlas(info.pvpAtlas, true)
    elseif info.bgAtlas then bg:SetAtlas(info.bgAtlas) end
    bg:SetPoint("CENTER", info.bgOffsetX, info.bgOffsetY)
    if info.glowAtlas then frame.glow:SetAtlas(info.glowAtlas); frame.glow.suppressGlow = nil
    else frame.glow.suppressGlow = true end
    frame.isCurrency, frame.hyperlink = currency, link
    local display = forever and frame.lootItem or frame
    frame.Label:SetText(secondary and YOU_RECEIVED_LABEL or info.labelText)
    frame.Label:SetPoint("TOPLEFT", display.Icon, "TOPRIGHT", info.labelOffsetX, info.labelOffsetY)
    paintName(frame, name, quality)
    lootIcon(display, texture, quality, count, info, specID, upgraded, currency, azerite, conduit)
    local need = rollType == LOOT_ROLL_TYPE_NEED
    local showRoll = need or rollType == LOOT_ROLL_TYPE_GREED
    if showRoll then
        frame.RollTypeIcon:SetTexture("Interface\\Buttons\\UI-GroupLoot-" .. (need and "Dice" or "Coin") .. "-Up")
        frame.RollValue:SetText(roll)
    end
    frame.RollTypeIcon:SetShown(showRoll)
    frame.RollValue:SetShown(showRoll)
    local sound = info.soundKit
    if not forever then
        sound = lesser and SOUNDKIT.UI_RAID_LOOT_TOAST_LESSER_ITEM_WON or upgraded and SOUNDKIT.UI_WARFORGED_ITEM_LOOT_TOAST
    end
    PlaySound(sound or SOUNDKIT.UI_EPICLOOT_TOAST)
end

local stars = {
    "|TInterface\\LootFrame\\toast-star:12:12:0:0:32:32:0:21:0:21|t",
    "|TInterface\\LootFrame\\toast-star-2:12:24:0:0:64:32:0:42:0:21|t",
    "|TInterface\\LootFrame\\toast-star-3:12:36:0:0:64:32:0:64:0:21|t",
}
function globals.NewRecipeLearnedAlertFrame_GetStarTextureFromRank(rank) return stars[rank] end
function setup.NewRecipeLearned(frame, id, level)
    if not forever then return false end
    local skill, _, parent = C_TradeSkillUI.GetTradeSkillLineForRecipe(id)
    local name = skill and C_Spell.GetSpellName(id)
    if not name then return false end
    if level ~= nil then name = TRADESKILL_RECIPE_LEVEL_RECIPE_FORMAT:format(name, level) end
    PlaySound(SOUNDKIT.UI_PROFESSIONS_NEW_RECIPE_LEARNED_TOAST)
    frame.Icon:SetMask("Interface\\CharacterFrame\\TempPortraitAlphaMask")
    frame.Icon:SetTexture(C_TradeSkillUI.GetTradeSkillTexture(skill))
    local rank = C_Spell.GetSpellSkillLineAbilityRank(id)
    frame.Title:SetText(rank and rank > 1 and UPGRADED_RECIPE_LEARNED_TITLE or NEW_RECIPE_LEARNED_TITLE)
    frame.Name:SetText(stars[rank] and name .. " " .. stars[rank] or name)
    frame.tradeSkillID, frame.skillLineID, frame.recipeID = parent or skill, skill, id
    return true
end

-- Blizzard_UIPanels_Game/{Classic/LootFrame,Mainline/GroupLootFrame}.xml
local container = GroupLootContainer
if container and BonusRollFrame then
    container.rollFrames, container.maxIndex, container.reservedSize = {}, 0, 100
    container.layoutParent = forever and BottomManagedFrameContainer or UIParentBottomManagedFrameContainer
    if forever then container.waitingRolls = {} end
    container:Hide()
    BonusRollFrame:Hide()
    for i = 1, 4 do
        local roll = _G["GroupLootFrame" .. i]
        if roll then roll:Hide() end
    end
end

function globals.GroupLootContainer_CalcMaxIndex(self)
    self.maxIndex = 0
    for index in pairs(self.rollFrames) do self.maxIndex = math.max(index, self.maxIndex) end
end

function globals.GroupLootContainer_Update(self)
    if forever and InputUtil.IsGamepadUIEnabled() then return end
    local last
    for i = 1, self.maxIndex do
        local frame = self.rollFrames[i]
        if frame then
            frame:ClearAllPoints()
            frame:SetPoint("CENTER", self, "BOTTOM", 0, self.reservedSize * (i - .5))
            last = i
        end
    end
    if not last then self:Hide(); return end
    self:SetHeight(self.reservedSize * last)
    self:Show()
    if self.layoutParent and type(self.layoutParent.Layout) == "function" then self.layoutParent:Layout() end
end

function globals.GroupLootContainer_AddFrame(self, frame)
    local index = 1
    while index <= self.maxIndex and self.rollFrames[index] do index = index + 1 end
    self.rollFrames[index] = frame
    self.maxIndex = math.max(index, self.maxIndex)
    GroupLootContainer_Update(self)
    frame:Show()
end

function globals.GroupLootContainer_ReplaceFrame(self, old, new)
    for index, frame in pairs(self.rollFrames) do
        if frame == old then
            old:Hide()
            self.rollFrames[index] = new
            GroupLootContainer_Update(self)
            new:Show()
            return true
        end
    end
    return false
end

function globals.GroupLootContainer_RemoveFrame(self, frame, cancellingAll)
    local index
    for i, roll in pairs(self.rollFrames) do
        if roll == frame then index = i; break end
    end
    if forever then frame:Hide() end
    if index then
        self.rollFrames[index] = nil
        if index == self.maxIndex then GroupLootContainer_CalcMaxIndex(self) end
        if forever and #self.waitingRolls > 0 and not cancellingAll then
            local nextRoll = table.remove(self.waitingRolls, 1)
            GroupLootContainer_AddRoll(nextRoll.rollID, nextRoll.rollTime)
        end
    end
    if not forever then frame:Hide() end
    GroupLootContainer_Update(self)
end

local function openRoll(id, duration)
    for i = 1, 4 do
        local frame = _G["GroupLootFrame" .. i]
        if not frame:IsShown() then
            frame.rollID, frame.rollTime = id, duration
            frame.Timer:SetMinMaxValues(0, duration)
            GroupLootContainer_AddFrame(GroupLootContainer, frame)
            return true
        end
    end
    return false
end
if forever then
    globals.GroupLootContainer_OpenNewFrame = openRoll
    function globals.GroupLootContainer_AddRoll(id, duration)
        if not GroupLootContainer_OpenNewFrame(id, duration) then
            table.insert(GroupLootContainer.waitingRolls, { rollID = id, rollTime = duration })
        end
    end
else
    function globals.GroupLootFrame_OpenNewFrame(id, duration) openRoll(id, duration) end
end

-- Blizzard_FrameXML/Timer.lua and Timer.xml, both clients.
if TimerTracker then
    local types = Enum.StartTimerType
    local data = {
        [types.PvPBeginTimer] = {medium=11,large=6,interval=10},
        [types.ChallengeModeCountdown] = {medium=100,large=100,interval=100},
        [types.PlayerCountdown] = {medium=31,large=11,interval=10,countdown=true},
        [types.PlunderstormCountdown] = {medium=11,large=11,interval=10,countdown=true},
    }
    local gold = TIMER_NUMBERS_SETS.BigGold
    if not gold.numberHalfWidths then
        gold.numberHalfWidths = {35/128,14/128,33/128,32/128,36/128,32/128,33/128,29/128,31/128,31/128}
    end
    function globals.TimerTracker_OnLoad(tracker)
        tracker.timerList = {}
        for _,event in ipairs({"START_TIMER","START_PLAYER_COUNTDOWN","CANCEL_PLAYER_COUNTDOWN","STOP_TIMER_OF_TYPE","PLAYER_ENTERING_WORLD"}) do
            tracker:RegisterEvent(event)
        end
    end
    function globals.FreeTimerTrackerTimer(f)
        f.time,f.type,f.isFree,f.barShowing = nil,nil,true,false
        f:SetScript("OnUpdate",nil)
        f.fadeBarOut:Stop()
        f.fadeBarIn:Stop()
        f.startNumbers:Stop()
        f.GoTextureAnim:Stop()
        f.bar:SetAlpha(0)
    end
    function globals.StartTimer_OnShow(f)
        f.time = f.endTime-GetTime()
        if f.time <= 0 then
            FreeTimerTrackerTimer(f)
            f:Hide()
        elseif f.startNumbers:IsPlaying() then
            f.startNumbers:Stop()
            f.startNumbers:Play()
        end
    end
    function globals.StartTimer_SwitchToLargeDisplay(f)
        if f.anchorCenter then return end
        f.anchorCenter = true
        for _,digit in ipairs({f.digit1,f.digit2}) do
            digit.width = f.style.w
            digit:SetSize(f.style.w,f.style.h)
        end
        if data[f.type].countdown then PlaySound(SOUNDKIT.UI_COUNTDOWN_MEDIUM_NUMBER_FINISHED) end
    end
    function globals.StartTimer_SetGoTexture(f)
        local logo
        if f.type == types.PvPBeginTimer then
            if C_Commentator.IsSpectating() or IsInLFDBattlefield() then
                f.GoTexture:SetAtlas("countdown-swords")
                f.GoTextureGlow:SetAtlas("countdown-swords-glow")
                StartTimer_SwitchToLargeDisplay(f)
                return
            end
            logo = GetPlayerFactionGroup()
            if not logo or logo == "Neutral" then return end
        elseif f.type == types.ChallengeModeCountdown then logo = "Challenges"
        elseif f.type == types.PlayerCountdown then
            f.GoTexture:SetTexture("")
            f.GoTextureGlow:SetTexture("")
        end
        if logo then
            f.GoTexture:SetTexture("Interface\\Timer\\"..logo.."-Logo")
            f.GoTextureGlow:SetTexture("Interface\\Timer\\"..logo.."Glow-Logo")
        end
    end
    local function updateBar(f)
        f.bar:SetValue(f.time)
        f.bar.timeText:SetText(string.format(TIMER_MINUTES_DISPLAY,math.floor(f.time/60),math.floor(math.fmod(f.time,60))))
    end
    function globals.StartTimer_BarOnlyOnUpdate(f)
        f.time = f.endTime-GetTime()
        updateBar(f)
        if f.time < 0 then FreeTimerTrackerTimer(f); f:Hide() end
        if not f.barShowing then f.fadeBarIn:Play(); f.barShowing = true end
    end
    function globals.StartTimer_BigNumberOnUpdate(f,elapsed)
        f.time = f.endTime-GetTime()
        local cfg = data[f.type]
        if C_Commentator.IsSpectating() then
            if f.time >= cfg.medium then f.bar:Hide(); return end
            f:SetAlpha(1)
        end
        f.updateTime = f.updateTime-elapsed
        if f.time < cfg.medium then
            f.anchorCenter = false
            if f.time < cfg.large then StartTimer_SwitchToLargeDisplay(f) end
            f:SetScript("OnUpdate",nil)
            if f.barShowing then
                f.barShowing = false
                f.fadeBarOut:Play()
                if cfg.countdown then PlaySound(SOUNDKIT.UI_COUNTDOWN_BAR_STATE_FINISHED) end
            else f.startNumbers:Play() end
        elseif not f.barShowing then
            f.fadeBarIn:Play()
            f.barShowing = true
            if cfg.countdown then PlaySound(SOUNDKIT.UI_COUNTDOWN_BAR_STATE_STARTS) end
        elseif f.updateTime <= 0 then f.updateTime = cfg.interval end
        updateBar(f)
    end
    function globals.StartTimer_NumberAnimOnFinished(f)
        f.time = f.time-1
        local cfg = data[f.type]
        if f.time > 0 then
            if f.time < cfg.large then StartTimer_SwitchToLargeDisplay(f) end
            f.startNumbers:Play()
        else
            PlaySound(cfg.countdown and SOUNDKIT.UI_COUNTDOWN_FINISHED or SOUNDKIT.UI_BATTLEGROUND_COUNTDOWN_FINISHED)
            if f.type == types.PlunderstormCountdown then EventRegistry:TriggerEvent("PlunderstormCountdown.TimerFinished") end
            FreeTimerTrackerTimer(f)
            f.GoTextureAnim:Play()
        end
    end
    function globals.StartTimer_SetTexNumbers(f,...)
        local digits,style,remaining = {...},f.style,math.floor(f.time)
        local cfg,offset,count = data[f.type],0,0
        if f.type == types.PlunderstormCountdown then
            if remaining == 10 then
                PlaySound(SOUNDKIT.PLUNDERSTORM_COUNTDOWN1)
                PlaySound(SOUNDKIT.PLUNDERSTORM_COUNTDOWN2)
                PlaySound(SOUNDKIT.PLUNDERSTORM_COUNTDOWN_MUSIC)
            elseif remaining == 5 then PlaySound(SOUNDKIT.PLUNDERSTORM_COUNTDOWN3)
            elseif remaining == 3 then PlaySound(SOUNDKIT.PLUNDERSTORM_COUNTDOWN4) end
        end
        local w,h,cols = style.w/style.texW,style.h/style.texH,math.floor(style.texW/style.w)
        for _,digit in ipairs(digits) do
            local l,r,t,b = 0,0,0,0
            if remaining > 0 then
                local n = remaining%10
                digit.hw = style.numberHalfWidths[n+1]*digit.width
                offset,count = offset+digit.hw,count+1
                l,t = (n%cols)*w,math.floor(n/cols)*h
                r,b = l+w,t+h
                remaining = math.floor(remaining/10)
            end
            digit:SetTexCoord(l,r,t,b)
            digit.glow:SetTexCoord(l,r,t,b)
        end
        if offset <= 0 then return end
        if cfg.countdown and count < cfg.large then PlaySound(SOUNDKIT.UI_COUNTDOWN_TIMER)
        else PlaySound(SOUNDKIT.UI_BATTLEGROUND_COUNTDOWN_TIMER,"SFX") end
        local center = (f.anchorCenter or C_Commentator.IsSpectating()) and TimerTracker or f
        for i=1,count do
            local d,prev = digits[i],digits[i-1]
            d:ClearAllPoints()
            d:SetPoint("CENTER",prev or center,"CENTER",(prev and -prev.hw or offset)-d.hw,0)
        end
    end
    function globals.TimerTracker_StartTimerOfType(tracker,kind,time,total,inform,guid,name)
        local timer,free
        for _,f in pairs(tracker.timerList) do
            if f.type == kind and not f.isFree then timer=f; break end
            if f.isFree and not free then free=f end
        end
        if timer and kind ~= types.PlayerCountdown then
            if not timer.startNumbers:IsPlaying() then timer.time,timer.endTime = time,GetTime()+time end
        else
            local count = #tracker.timerList
            if timer then FreeTimerTrackerTimer(timer)
            elseif free then timer,count = free,count-1
            else
                timer = CreateFrame("Frame",tracker:GetName().."Timer"..(count+1),tracker,"StartTimerBar")
                tracker.timerList[count+1] = timer
            end
            timer:ClearAllPoints()
            timer:SetPoint("TOP",0,-155-24*count)
            timer.isFree,timer.type,timer.time,timer.endTime = false,kind,time,GetTime()+time
            timer.bar:SetMinMaxValues(0,total)
            timer.style = gold
            for i=1,2 do
                local d = timer["digit"..i]
                d:SetTexture(gold.texture)
                d:SetSize(gold.w/2,gold.h/2)
                d.width,d.glow = gold.w/2,timer["glow"..i]
                d.glow:SetTexture(gold.texture.."Glow")
            end
            timer.updateTime = data[kind].interval
            timer:SetScript("OnUpdate",StartTimer_BigNumberOnUpdate)
            timer:Show()
        end
        StartTimer_SetGoTexture(timer)
        if inform then
            local message
            if not guid then message = COUNTDOWN_CANCEL_ENCOUNTER_START
            elseif name then message = (total > 0 and COUNTDOWN_SET or COUNTDOWN_CLEAR):format(name,name) end
            if message then ChatFrameUtil.DisplaySystemMessageInPrimary(message) end
        end
        if kind == types.PlunderstormCountdown and C_GameRules.IsGameRuleActive(Enum.GameRule.PlunderstormAreaSelection)
            and not C_WowLabsDataManager.GetConfirmedWoWLabsArea() then OpenWorldMap() end
    end
    function globals.TimerTracker_OnEvent(tracker,event,a,b,c,d,e)
        tracker:SetParent(C_Commentator.IsSpectating() and WorldFrame or UIParent)
        if event == "START_TIMER" then TimerTracker_StartTimerOfType(tracker,a,b,c)
        elseif event == "START_PLAYER_COUNTDOWN" then TimerTracker_StartTimerOfType(tracker,types.PlayerCountdown,b,c,d,a,e)
        elseif event == "CANCEL_PLAYER_COUNTDOWN" then TimerTracker_StartTimerOfType(tracker,types.PlayerCountdown,0,0,b,a,c)
        elseif event == "STOP_TIMER_OF_TYPE" or event == "PLAYER_ENTERING_WORLD" then
            local stop = event == "STOP_TIMER_OF_TYPE"
            for _,f in pairs(tracker.timerList) do
                if f.type == (stop and a or types.PvPBeginTimer) then
                    FreeTimerTrackerTimer(f)
                    if stop then f:Hide() end
                end
            end
        end
    end
end

-- Classic/MirrorTimer.lua. Slots are hidden by MirrorTimerTemplate on load.
if not forever and MirrorTimer1 then
    for i=1,MIRRORTIMER_NUMTIMERS do _G["MirrorTimer"..i]:Hide() end
    function globals.MirrorTimer_Show(kind,value,maximum,scale,paused,label)
        local dialog
        for i=1,MIRRORTIMER_NUMTIMERS do
            local f = _G["MirrorTimer"..i]
            if f:IsShown() then
                if f.timer == kind then dialog=f; break end
            elseif not dialog then dialog=f end
        end
        if not dialog then return nil end
        dialog.timer,dialog.value,dialog.scale = kind,value/1000,scale
        dialog.paused = paused > 0 and 1 or nil
        local name = dialog:GetName()
        _G[name.."Text"]:SetText(label)
        local bar,color = _G[name.."StatusBar"],MirrorTimerColors[kind]
        bar:SetMinMaxValues(0,maximum/1000)
        bar:SetValue(dialog.value)
        bar:SetStatusBarColor(color.r,color.g,color.b)
        dialog:Show()
        return dialog
    end
    function globals.MirrorTimerFrame_OnLoad(f)
        f:RegisterEvent("MIRROR_TIMER_PAUSE")
        f:RegisterEvent("MIRROR_TIMER_STOP")
        f:RegisterEvent("PLAYER_ENTERING_WORLD")
        f.timer = nil
    end
    function globals.MirrorTimerFrame_OnEvent(f,event,kind)
        if event == "PLAYER_ENTERING_WORLD" then
            for i=1,MIRRORTIMER_NUMTIMERS do
                local timer,value,maximum,scale,paused,label = GetMirrorTimerInfo(i)
                if timer == "UNKNOWN" then f:Hide(); f.timer=nil
                else MirrorTimer_Show(timer,value,maximum,scale,paused,label) end
            end
        end
        if not f:IsShown() or kind ~= f.timer then return end
        if event == "MIRROR_TIMER_STOP" then f:Hide(); f.timer=nil
        elseif event == "MIRROR_TIMER_PAUSE" then
            -- Classic compares the first event argument to both the timer key and zero.
            f.paused = kind > 0 and 1 or nil
        end
    end
    function globals.MirrorTimerFrame_OnUpdate(f)
        if f.paused then return end
        f.value = GetMirrorTimerProgress(f.timer)/1000
        _G[f:GetName().."StatusBar"]:SetValue(f.value)
    end
end

-- Blizzard_UIPanels_Game/{Classic/LootFrame,Mainline/GroupLootFrame}.lua
local function lootButton(button,enabled)
    if enabled then button:Enable() else button:Disable() end
    button:SetAlpha(enabled and 1 or .35)
    local texture = button:GetNormalTexture()
    if forever then texture:SetDesaturated(not enabled) else SetDesaturation(texture,not enabled) end
end
function globals.GroupLootFrame_EnableLootButton(button) lootButton(button,true) end
function globals.GroupLootFrame_DisableLootButton(button) lootButton(button,false) end

local function updateSpec(frame)
    local spec = GetLootSpecialization()
    local show = spec and spec > 0
    if show then frame.SpecIcon:SetTexture((select(4, GetSpecializationInfoByID(spec)))) end
    frame.SpecIcon:SetShown(show)
    frame.SpecRing:SetShown(show)
end
function globals.BonusRollFrame_OnEvent(frame,event,...)
    if event == "BONUS_ROLL_FAILED" then
        frame.state = "finishing"
        frame.rewardType,frame.rewardLink,frame.rewardQuantity,frame.rewardSpecID = nil,nil,nil,nil
        frame.RollingFrame.LootSpinner:Hide()
        frame.RollingFrame.LootSpinnerFinal:Hide()
        frame.FinishRollAnim:Play()
    elseif event == "BONUS_ROLL_STARTED" then
        frame.state,frame.animFrame,frame.animTime = "rolling",0,0
        PlaySound(forever and SOUNDKIT.UI_BONUS_LOOT_ROLL_START or 31579)
        if frame.rollSound then StopSound(frame.rollSound) end
        frame.rollSound = select(2,PlaySound(forever and SOUNDKIT.UI_BONUS_LOOT_ROLL_LOOP or 31580))
        frame.RollingFrame.LootSpinner:Show()
        frame.RollingFrame.LootSpinnerFinal:Hide()
        if forever then frame.LootSpinnerBG:Show(); frame.IconBorder:Show() end
        frame.StartRollAnim:Play()
    elseif event == "BONUS_ROLL_RESULT" then
        frame.state = "slowing"
        frame.rewardType,frame.rewardLink,frame.rewardQuantity,frame.rewardSpecID = ...
        if forever then frame.currencyID,frame.isSecondaryResult,frame.isCorrupted = select(7,...) end
        frame.StartRollAnim:Finish()
    elseif event == "PLAYER_LOOT_SPEC_UPDATED" then
        updateSpec(frame)
    elseif event == "BONUS_ROLL_DEACTIVATE" then
        frame.PromptFrame.RollButton:Disable()
    elseif event == "BONUS_ROLL_ACTIVATE" and frame.state == "prompt" then
        frame.PromptFrame.RollButton:Enable()
    end
end

-- Forever's sandboxed Item continuation misses updates from the live item cache.
if forever then setup.force.BonusRollFrame_StartBonusRoll = true end
function globals.BonusRollFrame_StartBonusRoll(spell, text, duration, currency, cost, difficulty, itemID, context, level)
    local frame = BonusRollFrame
    if forever and frame:IsShown() and frame.spellID == spell then return end
    if currency == 0 or not forever and not currency then currency = BONUS_ROLL_REQUIRED_CURRENCY end
    local info = C_CurrencyInfo.GetCurrencyInfo(currency)
    if not forever and not info then return end
    if info.quantity == 0 then return end
    frame.StartRollAnim:Stop()
    frame.state, frame.spellID = "prompt", spell
    frame.endTime, frame.remaining = time() + duration, duration
    local prompt = frame.PromptFrame
    if forever then
        frame.CurrentCountFrame.currencyID, frame.difficultyID = currency, difficulty
        local link = prompt.EncounterJournalLinkButton
        link.displayItemID, link.itemContext, link.treasureContextLevel = itemID, context, level
        prompt.Icon:SetAtlas("BonusLoot-Chest", TextureKitConstants.IgnoreAtlasSize)
        if itemID and itemID ~= 0 then
            Item:CreateFromItemID(itemID):ContinueOnItemLoad(function()
                if link.displayItemID ~= itemID then return end
                local icon = select(10, C_Item.GetItemInfo(itemID))
                if icon then prompt.Icon:SetTexture(icon) end
            end)
        end
        frame.instanceID, frame.encounterID = GetJournalInfoForSpellConfirmation(spell)
    else
        frame.currencyID, cost = currency, 1
    end
    prompt.InfoFrame.Cost:SetFormattedText(BONUS_ROLL_COST, cost, info.iconFileID)
    frame.CurrentCountFrame.Text:SetFormattedText(BONUS_ROLL_CURRENT_COUNT, info.quantity, info.iconFileID)
    prompt.Timer:SetMinMaxValues(0, duration)
    prompt.Timer:SetValue(duration)
    prompt.RollButton:Enable()
    prompt:Show()
    if forever then prompt:SetAlpha(1) end
    frame.RollingFrame:Hide()
    updateSpec(frame)
    GroupLootContainer_AddFrame(GroupLootContainer, frame)
end

function globals.BonusRollFrame_CloseBonusRoll()
    if BonusRollFrame.state == "prompt" then GroupLootContainer_RemoveFrame(GroupLootContainer, BonusRollFrame) end
end
