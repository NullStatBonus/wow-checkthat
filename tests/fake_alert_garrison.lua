local setup, forever, _, globals = ...
-- Blizzard_FrameXML/GuildUtil.lua. Guild colors can come from live Color objects
-- or plain character fixture records.
local function tint(texture, color)
    if not texture then return end
    if color.GetRGB then texture:SetVertexColor(color:GetRGB())
    else texture:SetVertexColor(color.r,color.g,color.b) end
end
function globals.SetGuildTabardTextures(size, columns, offset, unit, emblem, background, border, data)
    data = data or C_GuildInfo.GetGuildTabardInfo(unit)
    if data and data.emblemFileID then
        tint(background,data.backgroundColor)
        tint(border,data.borderColor)
        if size and data.emblemStyle then
            local x,y = data.emblemStyle % columns * size, math.floor(data.emblemStyle / columns) * size
            emblem:SetTexCoord(x+offset,x+size-offset,y+offset,y+size-offset)
        elseif not size and emblem then emblem:SetTexture(data.emblemFileID) end
        tint(emblem,data.emblemColor)
        return true
    end
    if background then background:SetVertexColor(.2245,.2088,.1794) end
    if border then border:SetVertexColor(.2,.2,.2) end
    if emblem and size then
        emblem:SetTexture("Interface\\GuildFrame\\GuildLogo-NoLogo"..(size == 18/256 and "Sm" or ""))
        emblem:SetTexCoord(0,1,0,1)
        emblem:SetVertexColor(1,1,1,1)
    elseif emblem then emblem:SetTexture("") end
    return false
end
function globals.SetSmallGuildTabardTextures(unit, emblem, background, border, data)
    if emblem then emblem:SetTexture("Interface\\GuildFrame\\GuildEmblems_01") end
    SetGuildTabardTextures(emblem and 18/256,14,1/256,unit,emblem,background,border,data)
end
function globals.SetDoubleGuildTabardTextures(unit, left, right, background, border, data)
    if not left or not right then return end
    SetGuildTabardTextures(nil,nil,nil,unit,left,background,border,data)
    right:SetTexture(left:GetTexture())
    right:SetVertexColor(left:GetVertexColor())
end
function globals.SetLargeGuildTabardTextures(unit, emblem, background, border, data)
    emblem:SetTexture("Interface\\GuildFrame\\GuildEmblemsLG_01")
    local hasDesign = SetGuildTabardTextures(1/16,16,0,unit,emblem,background,border,data)
    emblem:SetWidth(emblem:GetHeight() * (hasDesign and 7/8 or 1))
end

-- Blizzard_FrameXML/{Classic,Mainline}/AlertFrameSystems.lua
function setup.GuildChallenge(frame, kind, count, maximum)
    frame.Type:SetText(_G["GUILD_CHALLENGE_TYPE"..kind])
    frame.Count:SetFormattedText(GUILD_CHALLENGE_PROGRESS_FORMAT,count,maximum)
    SetLargeGuildTabardTextures("player",frame.EmblemIcon,frame.EmblemBackground,frame.EmblemBorder)
end
if forever then
    function setup.GuildRename(frame, name)
        frame.GuildName:SetText(name)
        SetLargeGuildTabardTextures("player",frame.GuildTabardEmblem,frame.GuildTabardBackground,frame.GuildTabardBorder)
    end
    function setup.GuildRenameCheck(queue, name, status)
        if status == Enum.GuildErrorType.Success then queue:AddAlert(name) end
    end
end

-- Blizzard_GarrisonBase/GarrisonBaseUtils.lua. Era has the alert templates but
-- no follower options. Forever's census omits the nested localized string fields.
local types = Enum.GarrisonFollowerType
local garrison, hall, covenant = types.FollowerType_6_0_GarrisonFollower, types.FollowerType_7_0_GarrisonFollower, types.FollowerType_9_0_GarrisonFollower
local sites = {[1]=2,[2]=2,[4]=3,[22]=9,[123]=111}
local function options(id)
    return GarrisonFollowerOptions and GarrisonFollowerOptions[id] or {garrisonType=sites[id]}
end
local function title(id, key)
    local strings = options(id).strings
    if strings and strings[key] then return strings[key] end
    if key == "ALERT_FRAME_TITLE" then
        return id == covenant and COVENANT_MISSIONS_ADVENTURE_COMPLETE or GARRISON_MISSION_COMPLETE
    elseif key == "TALENT_COMPLETE_TOAST_TITLE" then
        return id == covenant and COVENANT_PROGRESS or GARRISON_TALENT_ORDER_ADVANCEMENT
    elseif id == covenant then
        return key:find("UPGRADED") and COVENANT_MISSIONS_FOLLOWER_ADDED_UPGRADED_TOAST or COVENANT_MISSIONS_ADVENTURER_GAINED
    end
    local prefix = id == garrison and "GARRISON_" or id == types.FollowerType_6_0_Boat and "GARRISON_SHIPYARD_" or "ORDER_HALL_"
    return _G[prefix..key]
end
function setup.GarrisonBuilding(frame, name, kind)
    frame.Name:SetFormattedText(GARRISON_BUILDING_COMPLETE_TOAST,name)
    frame.garrisonType = kind
    PlaySound(SOUNDKIT.UI_GARRISON_TOAST_BUILDING_COMPLETE)
end
function setup.GarrisonMission(frame, mission)
    local id, icon = mission.followerTypeID, frame.MissionType
    frame.Name:SetText(mission.name)
    frame.garrisonType = options(id).garrisonType
    icon:SetAtlas(mission.typeAtlas)
    if forever then
        frame.Title:SetText(title(id,"ALERT_FRAME_TITLE"))
        icon:SetShown(id ~= covenant)
        local encounter = frame.EncounterIcon
        if encounter then encounter:SetShown(id == covenant) end
        if id == covenant then
            local info = C_Garrison.GetMissionEncounterIconInfo(mission.missionID) or {}
            encounter.RareOverlay:SetShown(info.isRare)
            encounter.EliteOverlay:SetShown(info.isElite)
            local file = info.portraitFileDataID
            encounter.Portrait:SetTexture(file and file ~= 0 and file or "Interface\\Garrison\\Portraits\\FollowerPortrait_NoPortrait")
            encounter:SetPoint("TOPLEFT",frame,"TOPLEFT",24,-19)
        end
    end
    if id == hall or id == garrison then
        local size = id == hall and 50 or 64
        icon:SetSize(size,size)
        icon:SetPoint("TOPLEFT",frame,"TOPLEFT",id == hall and 21 or 14,id == hall and -14 or -8)
    end
    PlaySound(SOUNDKIT.UI_GARRISON_TOAST_MISSION_COMPLETE)
end
function setup.GarrisonRandomMission(frame, mission)
    local opt = options(mission.followerTypeID)
    local item = mission.iLevel ~= 0 and (not forever or opt.showILevelOnMission)
    local both = item and mission.isRare
    local function place(region,y)
        if forever then region:SetPoint("TOP",-115,y)
        else region:SetPoint("TOP","$parent","TOP",-115,y) end
    end
    frame.Level:SetText(mission.level)
    if item or not forever then frame.ItemLevel:SetText("("..mission.iLevel..")") end
    place(frame.Level,both and -14 or (item or mission.isRare) and -19 or -28)
    if item then place(frame.ItemLevel,both and -37 or -45) end
    if mission.isRare then place(frame.Rare,both and -48 or -45) end
    frame.ItemLevel:SetShown(item)
    frame.Rare:SetShown(mission.isRare)
    frame.garrisonType = opt.garrisonType
    PlaySound(SOUNDKIT.UI_GARRISON_TOAST_MISSION_COMPLETE)
end
function globals.GarrisonCommonFollowerAlertFrame_SetUp(frame, id, name, quality, upgraded)
    frame.followerID = id
    -- Both templates override SetText to shrink long labels. Those mixins rely
    -- on native text measurement, so retain the text on the underlying widget.
    local label = frame.Name
    local shrink = forever and AutoScalingFontStringMixin or ShrinkUntilTruncateFontStringMixin
    if shrink and label.SetText == shrink.SetText then
        getmetatable(label).__index.SetText(label,name)
    else label:SetText(name) end
    -- Mainline ColorManager reads these same tables without overrides.
    local suffix = GARRISON_FOLLOWER_QUALITY_TEXTURE_SUFFIXES[quality]
    if suffix then frame.FollowerBG:SetAtlas("Garr_FollowerToast-"..suffix,true) end
    frame.FollowerBG:SetShown(suffix ~= nil)
    local arrows = frame.Arrows
    arrows.ArrowsAnim:Stop()
    if upgraded then
        local art = LOOTUPGRADEFRAME_QUALITY_TEXTURES[quality] or LOOTUPGRADEFRAME_QUALITY_TEXTURES[Enum.ItemQuality.Uncommon or LE_ITEM_QUALITY_UNCOMMON]
        for i=1,arrows.numArrows do arrows["Arrow"..i]:SetAtlas(art.arrow,true) end
        frame.DieIcon:ClearAllPoints()
        frame.DieIcon:SetPoint("RIGHT",frame.Title,"LEFT",-4,0)
        frame.DieIcon:Show()
        arrows.ArrowsAnim:Play()
    else frame.DieIcon:Hide() end
    PlaySound(SOUNDKIT.UI_GARRISON_TOAST_FOLLOWER_GAINED)
end
function setup.GarrisonFollower(frame, id, name, level, quality, upgraded, info)
    frame.followerInfo = info
    local portrait = frame.PortraitFrame
    if portrait.SetupPortrait then portrait:SetupPortrait(info) end
    local key = (info.isTroop and "TROOP" or "FOLLOWER")..(upgraded and "_ADDED_UPGRADED_TOAST" or "_ADDED_TOAST")
    frame.Title:SetText(title(info.followerTypeID,key))
    portrait:SetPoint("LEFT",23,info.isTroop and -1 or 3)
    GarrisonCommonFollowerAlertFrame_SetUp(frame,id,name,quality,upgraded)
end
function setup.GarrisonShipFollower(frame, id, name, class, kit, level, quality, upgraded, info)
    frame.followerInfo = info
    if forever and not kit then frame.Portrait:SetAtlas(nil) else frame.Portrait:SetAtlas(kit.."-List",false) end
    local color
    if forever then color = ColorManager.GetColorDataForItemQuality(quality) else color = ITEM_QUALITY_COLORS[quality] end
    if color then frame.Name:SetTextColor(color.r,color.g,color.b) end
    frame.Title:SetText(upgraded and GARRISON_SHIPYARD_FOLLOWER_ADDED_UPGRADED_TOAST or GARRISON_SHIPYARD_FOLLOWER_ADDED_TOAST)
    frame.Class:SetText(class)
    GarrisonCommonFollowerAlertFrame_SetUp(frame,id,name,0,upgraded)
end
function setup.GarrisonTalent(frame, kind, talent)
    frame.Icon:SetTexture(talent.icon)
    frame.garrisonType = kind
    if forever then
        local id = GetPrimaryGarrisonFollowerType(kind)
        if not id then
            for follower,site in pairs(sites) do
                if site == kind and follower ~= types.FollowerType_6_0_Boat then id = follower; break end
            end
        end
        frame.Title:SetText(talent.treeID == 474 and CYPHER_RESEARCH_TOAST or title(id,"TALENT_COMPLETE_TOAST_TITLE"))
        frame.treeID = talent.treeID
    end
    PlaySound(SOUNDKIT.UI_ORDERHALL_TALENT_READY_TOAST)
end
setup.force.GarrisonFollower = true
-- Local source lacks the nested strings and Forever's ColorManager atlas functions.
setup.force.GarrisonMission = true
setup.force.GarrisonCommonFollowerAlertFrame_SetUp = true
setup.force.GarrisonShipFollower = forever
setup.force.GarrisonRandomMission = not forever
setup.force.GarrisonTalent = forever
