-- Forever Blizzard_TransmogShared, FrameXMLUtil, TimerunningUtil and SharedXML/Mainline.
local st,installed,era=...
if era then return end
local function bind(name,methods)
    local dest=_G
    if name then dest=rawget(_G,name) end
    if not dest then return end
    for k,fn in pairs(methods) do
        local path=name and name.."."..k or k
        if st.generated[path] and dest[k]==st.generated[path] then
            dest[k]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_collectiongaps.lua"
            installed[#installed+1]=path
        end
    end
end

local slots,names={},{}
-- Populate on first use so the initial slot list includes ctx.state fixtures.
local initialized=false
local function ensureSlots()
    if not initialized then InitializeSlotLocationInfo() end
end
local location={}
function location:Set(data)
    self.slot,self.slotID,self.type=data.slot,data.slotID,data.transmogType
    self.modification=data.isSecondary and Enum.TransmogModification.Secondary or Enum.TransmogModification.Main
end
function location:IsAppearance() return self.type==Enum.TransmogType.Appearance end
function location:IsIllusion() return self.type==Enum.TransmogType.Illusion end
function location:IsMainHand() return self:GetSlotName()=="MAINHANDSLOT" end
function location:IsOffHand() return self:GetSlotName()=="SECONDARYHANDSLOT" end
function location:IsEitherHand() return self:IsMainHand() or self:IsOffHand() end
function location:IsRangedSlot() return self:GetSlotName()=="RANGEDSLOT" end
function location:IsSecondary() return self.modification==Enum.TransmogModification.Secondary end
function location:IsEqual(other)
    return not not other and self.slotID==other.slotID and self.type==other.type and self.modification==other.modification
end
function location:GetSlot() return self.slot end
function location:GetSlotID() return self.slotID end
function location:GetType() return self.type end
function location:GetSlotName() return TransmogUtil.GetSlotName(self.slotID) end
function location:GetLookupKey() return TransmogUtil.GetTransmogLocationLookupKey(self.slotID,self.type,self:IsSecondary()) end
function location:GetArmorCategoryID()
    ensureSlots()
    local slot=slots[self:GetLookupKey()]
    return slot and slot.armorCategoryID
end
function location:GetData() return {slotID=self.slotID,type=self.type,modification=self.modification} end
bind("TransmogLocationMixin",location)

local tm={}
function tm.GetSlotID(name)
    ensureSlots()
    local id=C_PaperDollInfo.GetInventorySlotInfo(name)
    names[id]=name
    return id
end
function tm.GetSlotName(id) ensureSlots() return names[id] end
local function slotID(key)
    if type(key)=="string" then return TransmogUtil.GetSlotID(key) end
    return key
end
function tm.GetTransmogLocationLookupKey(id,kind,secondary) return id*100+kind*10+(secondary and 1 or 0) end
function tm.GetTransmogLocation(key,kind,secondary)
    ensureSlots()
    local info=slots[TransmogUtil.GetTransmogLocationLookupKey(slotID(key),kind,secondary)]
    return info and info.location
end
function tm.CreateTransmogLocation(key,kind,secondary)
    local id=slotID(key)
    local slot=C_TransmogOutfitInfo.GetTransmogOutfitSlotFromInventorySlot(id-1)
    if secondary then
        local linked=C_TransmogOutfitInfo.GetLinkedSlotInfo(slot)
        if linked and linked.secondarySlotInfo then slot=linked.secondarySlotInfo.slot end
    end
    local loc=CreateFromMixins(TransmogLocationMixin)
    loc:Set({slot=slot,slotID=id,transmogType=kind,isSecondary=secondary})
    return loc
end
function tm.GetCorrespondingHandTransmogLocation(loc)
    if loc:IsMainHand() then return TransmogUtil.GetTransmogLocation("MAINHANDSLOT",Enum.TransmogType.Appearance,false)
    elseif loc:IsOffHand() then return TransmogUtil.GetTransmogLocation("SECONDARYHANDSLOT",Enum.TransmogType.Appearance,false) end
end
function tm.GetItemLocationFromTransmogLocation(loc)
    if not loc then return nil end
    return ItemLocation:CreateFromEquipmentSlot(loc:GetSlotID())
end
function tm.IsValidTransmogSlotID(id)
    ensureSlots()
    return slots[TransmogUtil.GetTransmogLocationLookupKey(id,Enum.TransmogType.Appearance,false)]~=nil
end
function tm.IsCategoryLegionArtifact(id) return id==Enum.TransmogCollectionType.Paired end
function tm.IsCategoryRangedWeapon(id)
    local c=Enum.TransmogCollectionType
    return id==c.Bow or id==c.Gun or id==c.Crossbow
end
function tm.GetInfoForEquippedSlot(loc)
    local v=C_Transmog.GetSlotVisualInfo(loc:GetData())
    if not v then return {} end
    local none=Constants.Transmog.NoTransmogID
    local applied,visual=v.appliedSourceID,v.appliedVisualID
    if applied==none then applied,visual=v.baseSourceID,v.baseVisualID end
    local selected,chosen=applied,visual
    if v.pendingSourceID~=none then selected,chosen=v.pendingSourceID,v.pendingVisualID
    elseif v.hasUndo then selected,chosen=v.baseSourceID,v.baseVisualID end
    return {appliedSourceID=applied,appliedVisualID=visual,selectedSourceID=selected,selectedVisualID=chosen,itemSubclass=v.itemSubclass}
end
bind("TransmogUtil",tm)

local function initialize()
    initialized=true
    -- The offline outfit API can lack slotName. Reverse its zero-based inventory map
    -- and use PaperDoll names for those rows, leaving unknown categories unset.
    local outfit=C_TransmogOutfitInfo
    local bySlot={}
    for id=INVSLOT_FIRST_EQUIPPED,INVSLOT_LAST_EQUIPPED do
        local slot=outfit.GetTransmogOutfitSlotFromInventorySlot(id-1)
        if slot and slot>=0 then
            local _,_,_,name=C_PaperDollInfo.GetInventorySlotInfoForInvSlot(id)
            if name then bySlot[slot]=name:upper() end
        end
    end
    local function add(rows)
        for _,row in ipairs(rows or {}) do
            local slot=row.slot
            if row.isSecondary and not row.slotName then
                local link=outfit.GetLinkedSlotInfo(slot)
                if link then slot=link.primarySlotInfo.slot end
            end
            local name=row.slotName or bySlot[slot]
            if name and (row.slot~="RANGEDSLOT" or C_PaperDollInfo.IsRangedSlotShown()) then
                local loc=TransmogUtil.CreateTransmogLocation(name,row.type,row.isSecondary)
                local category=row.collectionType
                if category==Enum.TransmogCollectionType.None then category=nil end
                slots[loc:GetLookupKey()]={location=loc,armorCategoryID=category}
            end
        end
    end
    local appearances,illusions=outfit.GetAllSlotLocationInfo()
    add(appearances)
    add(illusions)
end
bind(nil,{InitializeSlotLocationInfo=initialize})

local az={}
local function equipped(_,id)
    local location=ItemLocation:CreateEmpty()
    for slot=id+1,INVSLOT_LAST_EQUIPPED do
        location:SetEquipmentSlot(slot)
        if C_Item.DoesItemExist(location) and C_AzeriteEmpoweredItem.IsAzeriteEmpoweredItem(location) then return slot,location end
    end
end
function az.EnumerateEquipedAzeriteEmpoweredItems() return equipped,nil,INVSLOT_FIRST_EQUIPPED-1 end
function az.AreAnyAzeriteEmpoweredItemsEquipped()
    for _ in AzeriteUtil.EnumerateEquipedAzeriteEmpoweredItems() do return true end
    return false
end
function az.DoEquippedItemsHaveUnselectedPowers()
    for _,loc in AzeriteUtil.EnumerateEquipedAzeriteEmpoweredItems() do
        if C_AzeriteEmpoweredItem.HasAnyUnselectedPowers(loc) then return true end
    end
    return false
end
function az.GetEquippedItemsUnselectedPowersCount()
    local count=0
    for _,loc in AzeriteUtil.EnumerateEquipedAzeriteEmpoweredItems() do
        if C_AzeriteEmpoweredItem.HasAnyUnselectedPowers(loc) then count=count+1 end
    end
    return count
end
function az.DoesBagContainAnyAzeriteEmpoweredItems(bag)
    local loc=ItemLocation:CreateEmpty()
    for slot=1,ContainerFrame_GetContainerNumSlots(bag) do
        loc:SetBagAndSlot(bag,slot)
        if C_Item.DoesItemExist(loc) and C_AzeriteEmpoweredItem.IsAzeriteEmpoweredItem(loc) then return true end
    end
    return false
end
function az.IsAzeriteItemLocationBankTab(loc) return loc and loc.bagID and loc.bagID>=NUM_TOTAL_EQUIPPED_BAG_SLOTS end
function az.FindAzeritePowerTier(source,id)
    for i,tier in ipairs(source:GetAllTierInfo()) do
        for _,power in ipairs(tier.azeritePowerIDs) do if power==id then return i end end
    end
    return nil
end
local function selected(source,tier)
    if tier then
        for _,id in ipairs(tier.azeritePowerIDs) do if source:IsPowerSelected(id) then return id end end
    end
    return nil
end
function az.GetSelectedAzeritePowerInTier(source,i) return selected(source,source:GetAllTierInfo()[i]) end
function az.HasSelectedAnyAzeritePower(source)
    for _,tier in ipairs(source:GetAllTierInfo()) do if selected(source,tier) then return true end end
    return nil
end
function az.GenerateRequiredSpecTooltipLine(power)
    local specs=C_AzeriteEmpoweredItem.GetSpecsForPower(power)
    if not specs then return nil end
    local sex=UnitSex("player")
    local _,_,class=UnitClass("player")
    local current=C_SpecializationInfo.GetSpecializationInfo(C_SpecializationInfo.GetSpecialization())
    local valid={}
    for _,spec in ipairs(specs) do
        if spec.classID==class then
            if spec.specID==current then return nil end
            local _,name=GetSpecializationInfoByID(spec.specID,sex)
            valid[#valid+1]=name
        end
    end
    if #valid>1 then return REQUIRES_OR_SPECIALIZATIONS:format(table.concat(valid,PLAYER_LIST_DELIMITER,1,#valid-1),valid[#valid]) end
    if #valid==1 then return REQUIRES_SPECIALIZATION:format(valid[1]) end
    return nil
end
bind("AzeriteUtil",az)

local function season()
    local id=TimerunningUtil.GetActiveTimerunningSeasonID()
    local c=Constants.TimerunningConsts
    if id==c.TIMERUNNING_SEASON_PANDARIA then
        return LE_EXPANSION_MISTS_OF_PANDARIA,TIMERUNNING_CHOICE_PANDARIA_DESCRIPTION,TIMERUNNING_BANNER_PANDARIA_HEADER
    elseif id==c.TIMERUNNING_SEASON_LEGION then
        return LE_EXPANSION_LEGION,TIMERUNNING_CHOICE_LEGION_DESCRIPTION,TIMERUNNING_BANNER_LEGION_HEADER
    end
    return LE_EXPANSION_CLASSIC,"",""
end
bind("TimerunningUtil",{
    AddTinyIcon=function(text) return CreateAtlasMarkup("timerunning-glues-icon-small",9,12)..text end,
    AddSmallIcon=function(text) return CreateAtlasMarkup("timerunning-glues-icon",12,12)..text end,
    AddLargeIcon=function(text) return ("%s %s"):format(CreateAtlasMarkup("timerunning-glues-icon",12,12),text) end,
    TimerunningEnabledForPlayer=function() return PlayerIsTimerunning() end,
    GetTimerunningExpansion=function() return (season()) end,
    GetTimerunningChoiceDesc=function() local _,text=season() return text or "" end,
    GetTimerunningBannerHeaderText=function() local _,_,header=season() return header or "" end,
})

bind("SharedCollectionUtil",{ShowWarbandSceneEntryTooltip=function(t,info,owned)
    local color=ColorManager.GetColorDataForItemQuality(info.quality)
    if color then GameTooltip_AddColoredLine(t,info.name,color.color) else GameTooltip_AddHighlightLine(t,info.name) end
    local random=info.warbandSceneID==C_WarbandScene.GetRandomEntryID()
    if not random then GameTooltip_AddColoredLine(t,ACCOUNT_LEVEL_SCENE,ACCOUNT_WIDE_FONT_COLOR) end
    if info.description and info.description~="" then
        GameTooltip_AddBlankLineToTooltip(t)
        GameTooltip_AddNormalLine(t,info.description)
    end
    if not random and not owned and info.source and info.source~="" then
        GameTooltip_AddBlankLineToTooltip(t)
        GameTooltip_AddHighlightLine(t,info.source)
    end
    t:Show()
end})
local scene={}
function scene:Init(data)
    self.elementData=data
    self:UpdateWarbandSceneData()
end
function scene:UpdateWarbandSceneData()
    if not self.elementData then return end
    local info=C_WarbandScene.GetWarbandSceneEntry(self.elementData.warbandSceneID)
    self.warbandSceneInfo=info
    if info then
        self.Name:SetText(info.name)
        self.Icon:SetAtlas(info.textureKit,TextureKitConstants.UseAtlasSize)
        self.Icon:SetDesaturated(not self:GetIsOwned())
        self.SlotFavorite:SetShown(self:GetIsFavorite())
    end
end
function scene:GetWarbandSceneID() return self.warbandSceneInfo and self.warbandSceneInfo.warbandSceneID end
function scene:GetIsOwned() return self.warbandSceneInfo and C_WarbandScene.HasWarbandScene(self.warbandSceneInfo.warbandSceneID) end
function scene:GetIsFavorite() return self.warbandSceneInfo and C_WarbandScene.IsFavorite(self.warbandSceneInfo.warbandSceneID) end
function scene:SetIsFavorite(state)
    if self.warbandSceneInfo then C_WarbandScene.SetFavorite(self.warbandSceneInfo.warbandSceneID,state) end
end
function scene:OnEnter()
    if self.warbandSceneInfo then
        local tip=GetAppropriateTooltip()
        tip:SetOwner(self,"ANCHOR_RIGHT")
        SharedCollectionUtil.ShowWarbandSceneEntryTooltip(tip,self.warbandSceneInfo,self:GetIsOwned())
    end
end
function scene:OnLeave() GetAppropriateTooltip():Hide() end
function scene:OnMouseUp(button,inside)
    local id=self:GetWarbandSceneID()
    if button~="RightButton" or not inside or not id or id==C_WarbandScene.GetRandomEntryID() or not self:GetIsOwned() then return end
    MenuUtil.CreateContextMenu(self,function(_,root)
        root:SetTag("MENU_WARBANDSCENE_FAVORITE")
        local favorite=self:GetIsFavorite()
        root:CreateButton(favorite and BATTLE_PET_UNFAVORITE or BATTLE_PET_FAVORITE,function() self:SetIsFavorite(not favorite) end)
    end)
end
bind("WarbandSceneEntryMixin",scene)
