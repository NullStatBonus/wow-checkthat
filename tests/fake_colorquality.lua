-- Blizzard_Colors/Classic and Mainline ColorManager.lua. Preserve references
-- between related tables that the serialized census stores independently.
local st,installed,era=...
local g=_G
local m=g.ColorManager
if not m or not g.ITEM_QUALITY_COLORS then return end
local q=g.Enum.ItemQuality
local function bind(key,fn,live)
    local path="ColorManager."..key
    if st.generated[path] and st.generated[path]==m[key] or live and st.installedFrom[path]=="blizzard-ui" then
        m[key]=fn
        st.generated[path],st.installedFrom[path]=nil,"fake_colorquality.lua"
        installed[#installed+1]=path
    end
end
local function lookup(key,field,live)
    bind(key,function(quality) return g[field][quality] end,live)
end
lookup("GetColorDataForItemQuality","ITEM_QUALITY_COLORS",true)
lookup("GetColorDataForWorldQuestQuality","WORLD_QUEST_QUALITY_COLORS",true)
-- At login the client itself writes these tables, so each value it writes is the game's own. A later replacement, also one by a hook or a
-- listener of the refresh, is the addon's.
local atLogin=false
local function publish(name,rows)
    g[name]=rows
    if atLogin and st.secureValue and st.secureValue[name]~=nil then st.secureValue[name]=rows end
end
local function worldColors()
    local rows={}
    for _,name in ipairs({"Common","Rare","Epic"}) do
        local id=era and g["LE_WORLD_QUEST_QUALITY_"..name:upper()] or Enum.WorldQuestQuality[name]
        rows[id]=ITEM_QUALITY_COLORS[era and g["LE_ITEM_QUALITY_"..name:upper()] or q[name]]
    end
    publish("WORLD_QUEST_QUALITY_COLORS",rows)
end
if era then
    worldColors()
    local atlas={[q.Rare]="blue",[q.Epic]="purple"}
    -- This Era census calls quality 2 Good. The source only checks Uncommon.
    if q.Uncommon then atlas[q.Uncommon]="green" end
    bind("GetAtlasDataForWardrobeSetItemQuality",function(quality)
        local color=atlas[quality]
        return {atlas=color and "loottab-set-itemborder-"..color}
    end)
    return
end

local function record(color)
    if color then return {r=color.r,g=color.g,b=color.b,hex=color:GenerateHexColorMarkup(),color=color} end
end
local function followers()
    local rows={}
    for _,name in ipairs({"Common","Uncommon","Rare","Epic","Legendary","Title"}) do
        rows[Enum.GarrFollowerQuality[name]]=ITEM_QUALITY_COLORS[name=="Title" and q.Epic or q[name]]
    end
    publish("FOLLOWER_QUALITY_COLORS",rows)
end
bind("GetDefaultColorDataForItemQuality",function(quality)
    return record(C_ColorOverrides.GetDefaultColorForQuality(quality))
end)
lookup("GetColorDataForFollowerQuality","FOLLOWER_QUALITY_COLORS",true)
lookup("GetColorDataForDressUpFrameQuality","DRESS_UP_FRAME_QUALITY_COLORS")
lookup("GetAtlasDataForNewItemQuality","NEW_ITEM_ATLAS_BY_QUALITY")
lookup("GetAtlasDataForLootUpgradeQuality","LOOTUPGRADEFRAME_QUALITY_TEXTURES")
lookup("GetAtlasDataForGarrisonFollowerQuality","GARRISON_FOLLOWER_QUALITY_TEXTURE_SUFFIXES")
lookup("GetAtlasDataForGarrisonShipyardFollowerQuality","GARRISON_SHIPYARD_FOLLOWER_QUALITY_ATLASES")
local function override(quality)
    local key=ITEM_QUALITY_OVERRIDES[quality]
    local info=key and C_ColorOverrides.GetColorOverrideInfo(key)
    return info and info.overrideColor
end
local function border(name,field,atlas)
    bind("GetAtlasDataFor"..name,function(quality)
        local color=override(quality)
        return {atlas=color and atlas or field and g[field][quality],overrideColor=color}
    end)
end
border("AuctionHouseItemQuality","AUCTION_HOUSE_ITEM_QUALITY_ICON_BORDER_ATLASES","auctionhouse-itemicon-border-color")
border("ProfessionsItemQuality","PROFESSIONS_ITEM_QUALITY_ICON_BORDER_ATLASES","professions-slot-frame-white")
border("WardrobeSetItemQuality","WARDROBE_SETS_ITEM_QUALITY_ICON_BORDER_ATLASES","loottab-set-itemborder-color")
border("LootJournalSetItemQuality","LOOT_JOURNAL_ITEM_SETS_QUALITY_ICON_BORDER_ATLASES","loottab-set-itemborder-color")
border("SpellDisplayColor","SPELL_DISPLAY_BORDER_COLOR_ATLASES","wowlabs-in-world-item-common")
border("MawBuff",nil,"jailerstower-animapowerlist-powerborder-white")
bind("GetAtlasDataForPlayerChoice",function(quality)
    local color=override(quality)
    local parts=color and {circleBorder="-border-white",portraitBackgroundGlow1="-portrait-qualitywhite-01",
        portraitBackgroundGlow2="-portrait-qualitywhite-02",portraitBackgroundTorghast="",portraitBackgroundCypher="-white"}
        or PLAYER_CHOICE_ATLAS_POSTFIXES[quality]
    return {postfixData=parts,overrideColor=color}
end)

-- The source loader isolates writes to its own globals. Publish updates to
-- the live simulated tables before notifying listeners.
bind("UpdateColorsForItemQuality",function()
    local rows={}
    for i=0,Enum.ItemQualityMeta.NumValues-1 do rows[i]=record(C_ColorOverrides.GetColorForQuality(i)) end
    publish("ITEM_QUALITY_COLORS",rows)
end,true)
bind("UpdateColorsForWorldQuestQuality",worldColors,true)
bind("UpdateColorsForFollowerQuality",followers,true)
bind("UpdateColorData",function()
    m.UpdateColorsForItemQuality()
    if C_Glue.IsOnGlueScreen() then
        publish("WORLD_QUEST_QUALITY_COLORS",{})
        publish("FOLLOWER_QUALITY_COLORS",{})
    else
        m.UpdateColorsForWorldQuestQuality()
        m.UpdateColorsForFollowerQuality()
    end
    atLogin=false
    EventRegistry:TriggerEvent("OnColorDataUpdated")
end,true)
worldColors()
followers()
local updateColors=m.UpdateColorData
local function loginColors()
    if st.checkTaint then st.checkTaint() end -- an addon's earlier replacement still counts as taint
    atLogin=true
    local ok,err=pcall(updateColors,m)
    atLogin=false
    if not ok then error(err,0) end
end
for _,event in ipairs({"ACCOUNT_CVARS_LOADED","VARIABLES_LOADED"}) do
    EventRegistry:RegisterFrameEventAndCallback(event,loginColors,m)
end
