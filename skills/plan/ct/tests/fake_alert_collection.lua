-- Classic and Mainline AlertFrameSystems.lua. Resolve journal and achievement
-- records at display time, including after a queued alert has waited for login.
local setup, forever, _, globals, st, install = ...
local function sound(key)
    if SOUNDKIT[key] then PlaySound(SOUNDKIT[key]) end
end
local function unavailable(system, frame)
    if st.onEmpty then st.onEmpty(system..".setUpFunction", frame) end
    return false
end
-- AchievementShield_SetPoints belongs to the load-on-demand achievement UI.
-- Both source trees can reach the toast before that helper is available.
setup.force.Achievement = true
function setup.Achievement(f, id, earned)
    local found, name, points, _, _, _, _, _, _, icon, _, guild = GetAchievementInfo(id)
    if not found then return unavailable("AchievementAlertSystem", f) end
    local shield, score = f.Shield.Icon, f.Shield.Points
    f.Name:SetText(name)
    f.Icon.Texture:SetTexture(icon)
    f.id = id
    f:SetHeight(guild and 104 or forever and 101 or 88)
    f.GuildName:SetShown(guild)
    f.GuildBanner:SetShown(guild)
    f.GuildBorder:SetShown(guild)
    if guild then f.GuildName:SetText(GetGuildInfo("player")) end
    f.Unlocked:SetText(guild and GUILD_ACHIEVEMENT_UNLOCKED or ACHIEVEMENT_UNLOCKED)
    f.Unlocked:SetPoint("TOP", guild and 0 or earned and 27 or 7, guild and -38 or -23)
    score:SetShown(guild or not earned)
    shield:SetShown(guild or not earned)
    score:SetVertexColor(guild and 0 or 1, 1, guild and 0 or 1)
    if points and points > 0 then score:SetFontObject(points < 100 and GameFontNormal or GameFontNormalSmall) end
    score:SetText(points == 0 and "" or tostring(points))
    if forever then
        shield:SetAtlas(points == 0 and "UI-Achievement-Shield-NoPoints" or "ui-achievement-shield-2")
        f.Background:SetAtlas(guild and "ui-achievement-guild-background" or "ui-achievement-alert-background")
    else
        local path = "Interface\\AchievementFrame\\UI-Achievement-"
        shield:SetTexture(path .. (points == 0 and "Shields-NoPoints" or "Shields"))
        f.Background:SetTexture(path .. (guild and "Guild" or "Alert-Background"))
    end
    return true
end
function setup.Criteria(f, id, text)
    local _, _, _, _, _, _, _, _, _, icon = GetAchievementInfo(id)
    f.Name:SetText(text)
    f.Icon.Texture:SetTexture(icon)
    f.id = id
end
function setup.HonorAwarded(f, amount)
    f.Amount:SetText(string.format(MERCHANT_HONOR_POINTS, amount))
    sound("UI_EPICLOOT_TOAST")
end
local function delivery(f, kind, icon, name, id, guid)
    f.Icon:SetTexture(icon)
    f.Title:SetFontObject(GameFontNormalLarge)
    f.Title:SetText(name)
    f.type, f.payloadID = kind, id
    if not forever then f.payloadGUID = guid end
    if f.Title:IsTruncated() then f.Title:SetFontObject(GameFontNormal) end
    sound("UI_IG_STORE_PURCHASE_DELIVERED_TOAST_01")
end
setup.StorePurchase, setup.EntitlementDelivered = delivery, delivery

local function display(f, icon, quality, name, label, overlay)
    f.Icon:SetTexture(icon)
    f.IconBorder:SetAtlas(LOOT_BORDER_BY_QUALITY[quality] or LOOT_BORDER_BY_QUALITY[2])
    local color = forever and ColorManager.GetColorDataForItemQuality(quality) or ITEM_QUALITY_COLORS[quality]
    f.Name:SetText(color and name and color.hex..name.."|r" or name)
    f.Label:SetText(label)
    if forever then
        if overlay then f.IconOverlay:SetAtlas(overlay) end
        f.IconOverlay:SetShown(overlay ~= nil)
    end
end
local function member(mixin, key, fn)
    local t = rawget(_G, mixin)
    if not t then return end
    local path = mixin.."."..key
    -- The private Item loader rejects IDs supplied through the public fixture.
    -- Vanilla lacks the challenge time helper referenced by the shared script.
    if (path == "NewCosmeticAlertFrameMixin.SetUp" or path == "ChallengeModeAlertFrameMixin.SetUp")
        and st.installedFrom[path] == "blizzard-ui" then
        t[key], st.installedFrom[path] = fn, "fake_alerts.lua"
    else
        install(t, mixin, key, fn)
    end
end
local function collection(name, fn)
    local mixin = name.."AlertFrameMixin"
    member(mixin, "SetUpDisplay", display)
    member(mixin, "SetUp", fn)
    setup[name] = function(f, ...) f:SetUp(...) end
end
member("ItemAlertFrameMixin", "SetUpDisplay", display)
if forever then
    member("ColorManager", "GetAtlasDataForLootBorderItemQuality", function(quality) return LOOT_BORDER_BY_QUALITY[quality] end)
    member("NewMountAlertFrameMixin", "GetMountItemQuality", function() return Enum.ItemQuality.Common end)
end
collection("NewMount", function(f, id)
    f.mountID = id
    local name, _, icon = C_MountJournal.GetMountInfoByID(id)
    local quality = forever and f:GetMountItemQuality() or LE_ITEM_QUALITY_EPIC
    f:SetUpDisplay(icon, quality, name, forever and YOU_COLLECTED_LABEL or YOU_EARNED_LABEL)
end)
collection("NewToy", function(f, id)
    f.toyID = id
    local _, name, icon, _, _, quality = C_ToyBox.GetToyInfo(id)
    f:SetUpDisplay(icon, quality, name, YOU_COLLECTED_LABEL)
end)
collection("NewPet", function(f, id)
    f.petID = id
    local species, custom, _, _, _, _, _, name, icon = C_PetJournal.GetPetInfoByPetID(id)
    local health, _, _, _, rarity = C_PetJournal.GetPetStats(id)
    if rarity and (not forever or (species and health)) then
        f:SetUpDisplay(icon, rarity-1, custom or name, forever and YOU_COLLECTED_LABEL or YOU_EARNED_LABEL)
    end
end)

if not forever then
    member("ChallengeModeAlertFrameMixin", "SetReward", function(f, index, reward)
        local slot = f["reward"..index]
        local icon
        if reward.isCurrency then
            local info = C_CurrencyInfo.GetBasicCurrencyInfo(reward.rewardID)
            icon = info and info.icon or 0
        else
            icon = C_Item.GetItemIconByID(reward.rewardID)
        end
        slot.texture:SetTexture(icon)
        slot.itemID, slot.isCurrency = reward.rewardID, reward.isCurrency
        slot:Show()
    end)
    member("ChallengeModeAlertFrameMixin", "SetUp", function(f, map, medal, time, money, rewards)
        sound("LFG_REWARDS")
        f.mapID = map
        local used = 0
        if money > 0 then
            f.reward1.texture:SetTexture("Interface\\Icons\\inv_misc_coin_02")
            f.reward1.itemID, f.reward1.moneyAmount = 0, money
            f.reward1:Show()
            used = 1
        end
        for _, reward in ipairs(rewards) do
            used = used + 1
            local key = "reward"..used
            if not f[key] then
                f[key] = CreateFrame("Frame", "ChallengeModeRewardToast"..used, f, "ChallengeModeAlertFrameRewardTemplate")
                CHALLENGE_MODE_MAX_REWARDS = used
            end
            f:SetReward(used, reward)
        end
        for i = used+1, CHALLENGE_MODE_MAX_REWARDS or 2 do
            if f["reward"..i] then f["reward"..i]:Hide() end
        end
        if used > 0 then f.reward1:SetPoint("TOP", f, "TOP", 41-18*used, 10) end
        for i=2,used do f["reward"..i]:SetPoint("CENTER", f["reward"..(i-1)], "CENTER", 36, 0) end
        local texture = CHALLENGE_MEDAL_TEXTURES[medal]
        if texture then f.medalIcon:SetTexture(texture) end
        f.medalIcon:SetShown(texture ~= nil)
        local seconds = math.floor(time/1000)
        f.time:SetFormattedText(HOURS_MINUTES_SECONDS_MILLISECONDS, math.floor(seconds/3600),
            math.floor(seconds/60)%60, seconds%60, time%1000)
        f.dungeonTexture:SetTexture("Interface\\Icons\\achievement_bg_wineos_underxminutes")
    end)
    function setup.ChallengeMode(f, ...) f:SetUp(...) end
    return
end

function setup.RafRewardDelivered(f, kind, icon, name, id, fancy, version)
    delivery(f, kind, icon, name, id)
    local legacy = version == Enum.RecruitAFriendRewardsVersion.VersionTwo
    f.StandardBackground:SetShown(not fancy)
    f.FancyBackground:SetShown(fancy)
    if fancy then
        f.FancyBackground:SetAtlas(legacy and f.legacyFancyToastAtlas or f.fancyToastAtlas, true)
        f.Icon:SetPoint("LEFT", f, "LEFT", 34, -5)
    else
        f.StandardBackground:SetAtlas(legacy and f.legacyStandardToastAtlas or f.standardToastAtlas, true)
        f.Icon:SetPoint("LEFT", f, "LEFT", 35, -3)
    end
    if not legacy then
        if version == Enum.RecruitAFriendRewardsVersion.VersionThree then f.Watermark:SetAtlas("recruitafriend_V3_watermark_small", true) end
        f.Watermark:SetPoint("RIGHT", f, "RIGHT", fancy and -38 or -36, fancy and -13 or -10)
    end
    f.Watermark:SetShown(not legacy)
    local color = kind == Enum.WoWEntitlementType.GameTime and HEIRLOOM_BLUE_COLOR or EPIC_PURPLE_COLOR
    if color and color.GetRGBA then f.Title:SetTextColor(color:GetRGBA()) end
end
local function rays(f, method)
    f.LightRays:SetAlpha(0)
    f.LightRays2:SetAlpha(0)
    for _, anim in ipairs({f.glowAnimIn, f.sparklesAnimIn, f.lightRaysAnimIn}) do anim[method](anim) end
end
function setup.HousingItemEarned(f, reward)
    local t, category = reward.itemType, Enum.HousingItemToastType
    sound("HOUSING_ITEM_ACQUIRED")
    f.Icon:SetTexture(reward.icon or t == category.Room and "Interface\\Icons\\INV_12PH_ArtisanalRooms"
        or t == category.Fixture and "Interface\\Housing\\INV_12PH_GenericFixture"
        or t == category.Customization and "Interface\\Housing\\INV_12PH_GenericCustomization"
        or "Interface\\Icons\\INV_Misc_QuestionMark")
    f.DecorName:SetText(reward.itemName)
    rays(f, "Play")
end
function setup.InitiativeTaskComplete(f, task)
    sound("HOUSING_ENDEAVORS_TASK_COMPLETE_TOAST")
    f.TaskName:SetText(task)
    rays(f, "Restart")
end
function setup.MonthlyActivity(f, id)
    local info = C_PerksActivities.GetPerksActivityInfo(id)
    if not info then return unavailable("MonthlyActivityAlertSystem", f) end
    f.Name:SetText(info.activityName)
    f.id = id
    sound("TRADING_POST_UI_COMPLETED_ACTIVITY_TOAST")
end
member("SkillLineSpecsUnlockedAlertFrameMixin", "SetUp", function(f, skill, trade)
    sound("UI_PROFESSIONS_NEW_RECIPE_LEARNED_TOAST")
    f.Icon:SetMask("Interface\\CharacterFrame\\TempPortraitAlphaMask")
    f.Icon:SetTexture(C_TradeSkillUI.GetTradeSkillTexture(trade))
    f.Title:SetText(LEVEL_UP_FEATURE2)
    f.Name:SetFormattedText(PROFESSIONS_SPECIALIZATION_TITLE, C_TradeSkillUI.GetTradeSkillDisplayName(skill))
    f.tradeSkillID, f.skillLineID = trade, skill
    return true
end)
function setup.SkillLineSpecsUnlocked(f, ...) f:SetUp(...) end
collection("NewWarbandScene", function(f, id)
    f.warbandSceneID = id
    local info = C_WarbandScene.GetWarbandSceneEntry(id)
    if not info then return unavailable("NewWarbandSceneAlertSystem", f) end
    f:SetUpDisplay("Interface\\ICONS\\UI_CampCollection", info.quality, info.name, YOU_COLLECTED_LABEL)
end)
local power = "NewRuneforgePowerAlertFrameMixin"
member(power, "GetPowerID", function(f) return f.powerID end)
member(power, "GetPowerInfo", function(f) return f.powerInfo end)
member(power, "OnPowerSet", function(f)
    local info = f:GetPowerInfo()
    if info then f:SetUpDisplay(info.iconFileID, Enum.ItemQuality.Legendary, info.name, YOU_EARNED_LABEL) end
end)
member(power, "SetPowerID", function(f, id)
    local old = f.powerID
    f.powerID, f.slotNames = id, nil
    f.powerInfo = id and C_LegendaryCrafting.GetRuneforgePowerInfo(id) or nil
    if id then f:RegisterEvent("RUNEFORGE_POWER_INFO_UPDATED") else f:UnregisterEvent("RUNEFORGE_POWER_INFO_UPDATED") end
    f:OnPowerSet(old, id)
    if f.CovenantSigil then f.CovenantSigil:OnPowerSet(old, id) end
end)
collection("NewRuneforgePower", function(f, id) f:SetPowerID(id) end)

collection("NewCosmetic", function(f, id)
    sound("UI_COSMETIC_ITEM_TOAST_SHOW")
    f.itemModifiedAppearanceID = id
    local info = C_TransmogCollection.GetSourceInfo(id)
    local icon = C_TransmogCollection.GetSourceIcon(id)
    f:SetUpDisplay(icon, Enum.ItemQuality.Epic, "", YOU_COLLECTED_LABEL, "CosmeticIconFrame")
    if info and info.itemID then
        local item = Item:CreateFromItemID(info.itemID)
        item:ContinueOnItemLoad(function()
            if f.itemModifiedAppearanceID == id then
                f:SetUpDisplay(icon, item:GetItemQuality(), item:GetItemName(), YOU_COLLECTED_LABEL, "CosmeticIconFrame")
            end
        end)
    end
    f.timers = {}
    local function effect(scene, delay, effectID)
        f.timers[#f.timers+1] = C_Timer.NewTimer(delay, function() scene:AddEffect(effectID, scene) end)
    end
    f.LeftModelScene:AddEffect(135, f.LeftModelScene)
    effect(f.LeftModelScene, .25, 136)
    effect(f.LeftModelScene, .5, 135)
    effect(f.RightModelScene, .3, 135)
    effect(f.RightModelScene, .55, 136)
    effect(f.RightModelScene, .8, 135)
end)
member("NewCosmeticAlertFrameMixin", "OnRelease", function(f)
    f.LeftModelScene:ClearEffects()
    f.RightModelScene:ClearEffects()
    for _, timer in ipairs(f.timers or {}) do timer:Cancel() end
    f.timers = {}
end)
