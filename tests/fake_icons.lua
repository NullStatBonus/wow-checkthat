-- Level 9. Blizzard_FrameXMLBase/IconDataProvider.lua and
-- {Classic,Mainline}/IconDataProviderOverrides.lua.
local st,installed,era=...
local mixin=rawget(_G,"IconDataProviderMixin")
if not mixin then return end
local types,extra=IconDataProviderIconType,IconDataProviderExtraType
local base,active=nil,0
local prefix=[[INTERFACE\ICONS\]]
local function allTypes()
    local result={}
    for _,kind in pairs(types) do result[#result+1]=kind end
    table.sort(result)
    return result
end
local function add(map,id)
    if id~=nil then map[id]=true end
end
local provider={}
function provider:FillOutExtraIconsMapWithSpells(map)
    local bank=era and "player" or Enum.SpellBookSpellBank.Player
    local itemType=era and GetSpellBookItemInfo or C_SpellBook.GetSpellBookItemType
    local texture=era and GetSpellBookItemTexture or C_SpellBook.GetSpellBookItemTexture
    local spellTexture=era and GetSpellTexture or C_Spell.GetSpellTexture
    local tabs=era and GetNumSpellTabs() or C_SpellBook.GetNumSpellBookSkillLines()
    for tab=1,tabs do
        local offset,n
        if era then
            offset,n=select(3,GetSpellTabInfo(tab))
        else
            local line=C_SpellBook.GetSpellBookSkillLineInfo(tab)
            if line then offset,n=line.itemIndexOffset,line.numSpellBookItems end
        end
        for i=1,n or 0 do
            local kind,id=itemType(offset+i,bank)
            if kind~="FUTURESPELL" then add(map,texture(offset+i,bank)) end
            if kind=="FLYOUT" then
                local _,_,count,known=GetFlyoutInfo(id)
                if known then
                    for j=1,count do
                        local spell,_,learned=GetFlyoutSlotInfo(id,j)
                        if learned then add(map,spellTexture(spell)) end
                    end
                end
            end
        end
    end
end
function provider:FillOutExtraIconsMapWithTalents(map)
    local function talent(query)
        local info=C_SpecializationInfo.GetTalentInfo(query)
        if info then add(map,info.icon) end
    end
    local system=era and GetSpecializationSystem()
    if not era or system==Enum.SpecializationSystem.ChrSpecialization then
        for spec=1,GetNumSpecGroups(false) do
            for tier=1,Constants.TalentTierConstants.MAX_TALENT_TIERS do
                for col=1,Constants.TalentConsts.NumTalentColumns do
                    talent({tier=tier,column=col,specializationIndex=spec})
                end
            end
        end
    elseif system==Enum.SpecializationSystem.TalentTab then
        for tab=1,MAX_TALENT_TABS do
            for i=1,GetNumTalents(tab) do talent({talentIndex=i,specializationIndex=tab}) end
        end
    end
    if not era then
        for slot=1,3 do
            local info=C_SpecializationInfo.GetPvpTalentSlotInfo(slot)
            if info then
                for _,id in ipairs(info.availableTalentIDs) do add(map,select(3,GetPvpTalentInfoByID(id))) end
            end
        end
    end
end
function provider:FillOutExtraIconsMapWithEquipment(map)
    for slot=INVSLOT_FIRST_EQUIPPED,INVSLOT_LAST_EQUIPPED do add(map,GetInventoryItemTexture("player",slot)) end
end
function provider:FillOutExtraIconsMapWithTransmog(map)
    if TransmogFrame and TransmogFrame:IsShown() then
        for _,icon in ipairs(TransmogFrame:GetViewedOutfitIcons()) do add(map,icon) end
    end
end
function provider:Init(kind,onlyExtras,requested)
    self.extraIconType=kind
    self.requestedIconTypes=requested or IconDataProvider_GetAllIconTypes()
    self.extraIcons={}
    local unique={}
    if kind==extra.Spellbook then
        self:FillOutExtraIconsMapWithSpells(unique)
        self:FillOutExtraIconsMapWithTalents(unique)
    elseif kind==extra.Equipment then self:FillOutExtraIconsMapWithEquipment(unique)
    elseif kind==extra.Transmog then self:FillOutExtraIconsMapWithTransmog(unique) end
    for icon in pairs(unique) do self.extraIcons[#self.extraIcons+1]=icon end
    if onlyExtras then return end
    active=active+1
    if not base then
        local spells,items={},{}
        base={[types.Spell]=spells,[types.Item]=items}
        GetLooseMacroIcons(spells)
        GetLooseMacroItemIcons(items)
        GetMacroIcons(spells)
        GetMacroItemIcons(items)
    end
end
function provider:Release()
    active=active-1
    if active<=0 then base=nil end
end
function provider:SetIconTypes(requested) self.requestedIconTypes=requested or IconDataProvider_GetAllIconTypes() end
function provider:ShouldShowExtraIcons()
    local kind=self.extraIconType
    local needed
    if kind==extra.Spellbook then needed=types.Spell
    elseif kind==extra.Equipment or kind==extra.Transmog then needed=types.Item end
    for _,id in pairs(self.requestedIconTypes) do if id==needed then return true end end
    return false
end
function provider:GetNumIcons()
    local count=1+(self:ShouldShowExtraIcons() and #self.extraIcons or 0)
    if base then
        for _,kind in pairs(self.requestedIconTypes) do count=count+#base[kind] end
    end
    return count
end
function provider:GetIconByIndex(i)
    if i==1 then return prefix.."INV_MISC_QUESTIONMARK" end
    i=i-1
    local n=self:ShouldShowExtraIcons() and #self.extraIcons or 0
    if i<=n then return self.extraIcons[i] end
    if not base then return nil end
    i=i-n
    for _,kind in pairs(self.requestedIconTypes) do
        local icons=base[kind]
        if i<=#icons then return tonumber(icons[i]) or prefix..icons[i] end
        i=i-#icons
    end
    return nil
end
function provider:GetIconByWrappedIndex(i)
    local n=self:GetNumIcons()
    return self:GetIconByIndex(n<2 and 1 or 2+(i-2)%(n-1))
end
function provider:GetRandomIcon()
    local n=self:GetNumIcons()
    if n<2 then
        if not era then return self:GetIconByIndex(1) end
        return nil
    end
    return self:GetIconByIndex(math.random(2,n))
end
function provider:GetIconForSaving(i)
    local icon=self:GetIconByIndex(i)
    if type(icon)=="string" then icon=icon:gsub(prefix,"") end
    return icon
end
function provider:GetIndexOfIcon(icon)
    if icon==134400 then return 1 end
    for i=1,self:GetNumIcons() do if self:GetIconByIndex(i)==icon then return i end end
    return nil
end
local function bind(target,key,path,fn,override)
    if st.generated[path] and target[key]==st.generated[path] or override and st.installedFrom[path]=="blizzard-ui" then
        installed[#installed+1]=path
        target[key]=fn
        st.generated[path],st.installedFrom[path]=nil,"fake_icons.lua"
    end
end
bind(_G,"IconDataProvider_GetAllIconTypes","IconDataProvider_GetAllIconTypes",allTypes)
for key,fn in pairs(provider) do
    -- Forever's configured UI exposes the empty base methods without its family overrides.
    local override=not era and (key=="FillOutExtraIconsMapWithSpells" or key=="FillOutExtraIconsMapWithTalents")
    bind(mixin,key,"IconDataProviderMixin."..key,fn,override)
end
