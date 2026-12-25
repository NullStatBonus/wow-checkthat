-- Blizzard_CharacterFrame/Vanilla/PaperDollFrame.lua and
-- Blizzard_UIPanels_Game/Camelot/PaperDollFrame.lua plus Vanilla and Camelot PaperDollFrameStats.lua.
local st,installed,era = ...
local g = _G
local function bind(name,fn,force)
    if st.generated[name] and g[name] == st.generated[name] or force and st.installedFrom[name] == "blizzard-ui" then
        g[name] = fn
        installed[#installed+1] = name
        st.generated[name],st.installedFrom[name] = nil,"fake_paperdoll.lua"
    end
end
local function doll(key,fn,force) bind("PaperDollFrame_"..key,fn,force) end
local attributes = {"STRENGTH","AGILITY","STAMINA","INTELLECT","SPIRIT"}
local function statTooltip(f,name,stat,text,positive,negative)
    local close = g.FONT_COLOR_CODE_CLOSE
    local tip = g.HIGHLIGHT_FONT_COLOR_CODE..name.." "..text
    if positive == 0 and negative == 0 then f.tooltip = tip..close; return end
    tip = tip.." ("..(stat-positive-negative)..close
    if positive > 0 then tip = tip..close..g.GREEN_FONT_COLOR_CODE.."+"..positive..close end
    if negative < 0 then tip = tip..g.RED_FONT_COLOR_CODE.." "..negative..close end
    f.tooltip = tip..g.HIGHLIGHT_FONT_COLOR_CODE..")"..close
end
local function classTip(key)
    local _,class = g.UnitClass("player")
    return g[class.."_"..key.."_TOOLTIP"] or g["DEFAULT_"..key.."_TOOLTIP"],class
end
bind("PaperDoll_IsEquippedSlot",function(slot)
    local id = tonumber(slot)
    return id ~= nil and id >= (g.EQUIPPED_FIRST or g.INVSLOT_FIRST_EQUIPPED)
        and id <= (g.EQUIPPED_LAST or g.INVSLOT_LAST_EQUIPPED)
end)
doll("QueuedUpdate",function(f)
    f:SetScript("OnUpdate",nil)
    g.PaperDollFrame_UpdateStats()
end)
doll("GetArmorReduction",function(armor,level)
    local fraction = g.C_PaperDollInfo.GetArmorEffectiveness(armor,level)
    if fraction then return fraction*100 end
end)
if era then
    -- XML OnLoad supplies these stat tokens and resistance school IDs.
    for i,key in ipairs(attributes) do
        local f = g["CharacterStatFrame"..i]
        if f then f.stat = key end
        local res = g["MagicResFrame"..i]
        if res then res:SetID(i==1 and 6 or i) end
    end
    local changes = {UNIT_DAMAGE=true,PLAYER_DAMAGE_DONE_MODS=true,UNIT_ATTACK_SPEED=true,UNIT_RANGEDDAMAGE=true,
        UNIT_ATTACK=true,UNIT_RESISTANCES=true,UNIT_STATS=true,UNIT_ATTACK_POWER=true,UNIT_RANGED_ATTACK_POWER=true,
        SKILL_LINES_CHANGED=true}
    doll("OnLoad",function(f)
        for event in pairs(changes) do f:RegisterEvent(event) end
        f:RegisterEvent("PLAYER_ENTERING_WORLD")
        f:RegisterEvent("PLAYER_GUILD_UPDATE")
        f:RegisterEvent("UNIT_LEVEL")
        f:RegisterEvent("UNIT_MODEL_CHANGED")
    end)
    doll("OnEvent",function(f,event,unit)
        if event == "PLAYER_ENTERING_WORLD" or event == "UNIT_MODEL_CHANGED" and unit == "player" then
            g.CharacterModelFrame:SetUnit("player",false)
        elseif f:IsVisible() then
            if event == "PLAYER_GUILD_UPDATE" then g.PaperDollFrame_SetGuild()
            elseif unit == "player" then
                if event == "UNIT_LEVEL" then g.PaperDollFrame_SetLevel()
                elseif changes[event] then f:SetScript("OnUpdate",g.PaperDollFrame_QueuedUpdate) end
            end
        end
    end)
    doll("SetLevel",function()
        g.CharacterLevelText:SetFormattedText(g.PLAYER_LEVEL,g.UnitLevel("player"),g.UnitRace("player"),g.UnitClass("player"))
    end)
    doll("SetGuild",function()
        local guild,title = g.GetGuildInfo("player")
        g.CharacterGuildText:SetShown(not not guild)
        if guild then g.CharacterGuildText:SetFormattedText(g.GUILD_TITLE_TEMPLATE,title,guild) end
    end)
    doll("OnShow",function()
        g.PaperDollFrame_SetGuild()
        g.PaperDollFrame_SetLevel()
        g.PaperDollFrame_UpdateStats()
        g.CharacterAmmoSlot:SetShown(not g.UnitHasRelicSlot("player"))
        g.ToggleEngravingFrame()
        g.RefreshRuneFrameControlButton()
    end)
    doll("OnHide",function()
        if g.EngravingFrame and g.EngravingFrame:IsVisible() then
            g.EngravingFrame:Hide()
            g.RuneFrameControlButton:SetChecked(false)
        end
    end)
    local function modified(value,delta)
        if delta == 0 then return value end
        return (delta < 0 and g.RED_FONT_COLOR_CODE or g.GREEN_FONT_COLOR_CODE)..value..g.FONT_COLOR_CODE_CLOSE
    end
    bind("PaperDollFormatStat",function(name,base,pos,neg,f,text)
        local value = math.max(0,base+pos+neg)
        statTooltip(f,name,base+pos+neg,value,pos,neg)
        text:SetText(modified(value,neg<0 and neg or pos))
    end)
    doll("SetPrimaryStats",function()
        for i,key in ipairs(attributes) do
            local f = g["CharacterStatFrame"..i]
            local stat,value,pos,neg = g.UnitStat("player",i)
            statTooltip(f,g["SPELL_STAT"..i.."_NAME"],stat,value,pos,neg)
            f.tooltip2 = classTip(f.stat or key)
            g["CharacterStatFrame"..i.."StatText"]:SetText(modified(value,neg<0 and neg or pos))
        end
    end)
    doll("SetResistances",function()
        local level = math.max(g.UnitLevel("player"),20)
        for i=1,g.NUM_RESISTANCE_TYPES do
            local f = g["MagicResFrame"..i]
            local school = f:GetID()
            local base,value,pos,neg = g.UnitResistance("player",school)
            g["MagicResText"..i]:SetText(modified(value,pos-math.abs(neg)))
            local tip = g["RESISTANCE"..school.."_NAME"].." "..value
            if pos ~= 0 or neg ~= 0 then
                tip = tip.." ( "..g.HIGHLIGHT_FONT_COLOR_CODE..base
                if pos > 0 then tip=tip..g.GREEN_FONT_COLOR_CODE.." +"..pos end
                if neg < 0 then tip=tip.." "..g.RED_FONT_COLOR_CODE..neg end
                tip = tip..g.FONT_COLOR_CODE_CLOSE.." )"
            end
            local per = value/level
            local rating = per>5 and g.RESISTANCE_EXCELLENT or per>3.75 and g.RESISTANCE_VERYGOOD
                or per>2.5 and g.RESISTANCE_GOOD or per>1.25 and g.RESISTANCE_FAIR or per>0 and g.RESISTANCE_POOR or g.RESISTANCE_NONE
            f.tooltip = tip
            f.tooltip2 = g.RESISTANCE_TOOLTIP_SUBTEXT:format(g["RESISTANCE_TYPE"..school],level,rating)
        end
    end)
    local function row(prefix,key)
        local name = (prefix or "Character")..key.."Frame"
        return g[name],g[name.."StatText"]
    end
    doll("SetArmor",function(unit,prefix)
        unit = unit or "player"
        local base,armor,_,pos,neg = g.UnitArmor(unit)
        if unit ~= "player" then base,pos,neg = armor,0,0 end
        local f,text = row(prefix,"Armor")
        g.PaperDollFormatStat(g.ARMOR,base,pos,neg,f,text)
        local level = g.UnitLevel(unit)
        local percent = g.PaperDollFrame_GetArmorReduction(armor,level)
        f.tooltip2 = percent and g.ARMOR_TOOLTIP:format(level,percent) or nil
    end)
    doll("SetDefense",function(unit,prefix)
        local base,delta = g.UnitDefense(unit or "player")
        g.PaperDollFormatStat(g.DEFENSE_COLON,base,math.max(0,delta),math.min(0,delta),row(prefix,"Defense"))
    end)
    local function attack(ranged,unit,prefix)
        unit = unit or "player"
        if ranged and unit=="pet" then return end
        local f,text = row(prefix,ranged and "RangedAttack" or "Attack")
        if ranged then
            if not g.GetInventoryItemTexture("player",18) or g.UnitHasRelicSlot(unit) then
                text:SetText(g.NOT_APPLICABLE)
                g.PaperDollFrame.noRanged,f.tooltip = 1,nil
                return
            end
            g.PaperDollFrame.noRanged = nil
        end
        local base,delta = (ranged and g.UnitRangedAttack or g.UnitAttackBothHands)(unit)
        text:SetText(modified(base+delta,delta))
        f.tooltip = ranged and g.RANGED_ATTACK_TOOLTIP or g.ATTACK_TOOLTIP
        f.tooltip2 = g.ATTACK_TOOLTIP_SUBTEXT
    end
    doll("SetAttackBothHands",function(...) attack(false,...) end)
    doll("SetRangedAttack",function(...) attack(true,...) end)
    doll("SetAttackPower",function(unit,prefix)
        local f,text = row(prefix,"AttackPower")
        local base,pos,neg = g.UnitAttackPower(unit or "player")
        g.PaperDollFormatStat(g.MELEE_ATTACK_POWER,base,pos,neg,f,text)
        f.tooltip2 = g.MELEE_ATTACK_POWER_TOOLTIP:format(math.max(base+pos+neg,0)/g.ATTACK_POWER_MAGIC_NUMBER)
    end)
    doll("SetRangedAttackPower",function(unit,prefix)
        if unit == "pet" then return end
        local f,text = row(prefix,"RangedAttackPower")
        if g.PaperDollFrame.noRanged or g.HasWandEquipped() then
            text:SetText(g.PaperDollFrame.noRanged and g.NOT_APPLICABLE or "--")
            f.tooltip = nil
            return
        end
        local base,pos,neg = g.UnitRangedAttackPower(unit or "player")
        g.PaperDollFormatStat(g.RANGED_ATTACK_POWER,base,pos,neg,f,text)
        f.tooltip2 = g.RANGED_ATTACK_POWER_TOOLTIP:format(base/g.ATTACK_POWER_MAGIC_NUMBER)
    end)
    local function range(lo,hi) return math.max(1,math.floor(lo)),math.max(1,math.ceil(hi)) end
    local function damage(text,speed,lo,hi,pos,neg,mult,ranged)
        local min,max = range(lo,hi)
        local baseLo,baseHi = 0,0
        if mult ~= 0 then baseLo,baseHi = lo/mult-pos-neg,hi/mult-pos-neg end
        local base = (baseLo+baseHi)/2
        local full = (base+pos+neg)*mult
        local delta = full-base
        if not ranged and math.abs(delta)<.1 then delta=0 end
        local dps = speed == 0 and (ranged and math.huge or 0) or math.max(full,1)/speed
        local green,red = "|cff20ff20","|cffff2020"
        if text then
            local value = min..(min<100 and max<100 and " - " or "-")..max
            if delta ~= 0 then value = (delta>0 and green or red)..value.."|r" end
            text:SetText(value)
        end
        local left,right = range(baseLo,baseHi)
        local tip = left.." - "..right
        if not text or delta ~= 0 then
            if pos>0 then tip=tip..green.." +"..pos.."|r" end
            if neg<0 then tip=tip..red.." "..neg.."|r" end
            if mult~=1 then tip=tip..(mult>1 and green or red).." x"..math.floor(mult*100+.5).."%|r" end
        end
        return tip,dps,delta
    end
    doll("SetDamage",function(unit,prefix)
        unit = unit or "player"
        local f,text = row(prefix,"Damage")
        local lo,hi,offLo,offHi,pos,neg,mult = g.UnitDamage(unit)
        f.attackSpeed,f.offhandAttackSpeed = g.UnitAttackSpeed(unit)
        f.damage,f.dps = damage(text,f.attackSpeed,lo,hi,pos,neg,mult)
        if f.offhandAttackSpeed then
            f.offhandDamage,f.offhandDps = damage(nil,f.offhandAttackSpeed,offLo,offHi,pos,neg,mult)
        end
    end)
    doll("SetRangedDamage",function(unit,prefix)
        if unit == "pet" then return end
        local f,text = row(prefix,"RangedDamage")
        if g.PaperDollFrame.noRanged then text:SetText(g.NOT_APPLICABLE); f.damage=nil; return end
        local speed,lo,hi,pos,neg,mult = g.UnitRangedDamage(unit or "player")
        local tip,dps,delta = damage(text,speed,lo,hi,pos,neg,mult,true)
        f.attackSpeed,f.damage,f.dps = speed,tip,dps
        if delta ~= 0 then f.tooltip = tip.." "..g.DPS_TEMPLATE:format(dps) end
    end)
    doll("UpdateStats",function()
        g.PaperDollFrame_SetPrimaryStats()
        g.PaperDollFrame_SetResistances()
        g.PaperDollFrame_SetArmor()
        g.PaperDollFrame_SetAttackBothHands()
        g.PaperDollFrame_SetDamage()
        g.PaperDollFrame_SetAttackPower()
        g.PaperDollFrame_SetRangedAttack()
        g.PaperDollFrame_SetRangedDamage()
        g.PaperDollFrame_SetRangedAttackPower()
    end)
    bind("PaperDollItemSlotButton_UpdateLock",function(b)
        g.SetItemButtonDesaturated(b,not not g.IsInventoryItemLocked(b:GetID()))
    end,true)
    bind("PaperDollItemSlotButton_Update",function(b)
        local slot = b:GetID()
        local icon = g.GetInventoryItemTexture("player",slot)
        local cd = g[b:GetName().."Cooldown"]
        local background = b.backgroundTextureName
        if not icon and b.checkRelic and g.UnitHasRelicSlot("player") then background = "Interface\\Paperdoll\\UI-PaperDoll-Slot-Relic.blp" end
        g.SetItemButtonTexture(b,icon or background)
        g.SetItemButtonCount(b,icon and g.GetInventoryItemCount("player",slot) or 0)
        local broken = icon and (g.GetInventoryItemBroken("player",slot) or g.GetInventoryItemEquippedUnusable("player",slot))
        local r,gb = broken and .9 or 1,broken and 0 or 1
        g.SetItemButtonTextureVertexColor(b,r,gb,gb)
        g.SetItemButtonNormalTextureVertexColor(b,r,gb,gb)
        if cd then
            if icon then
                local start,duration,enable = g.GetInventoryItemCooldown("player",slot)
                g.CooldownFrame_Set(cd,start,duration,enable)
            else cd:Hide() end
        end
        b.hasItem = icon and 1 or nil
        g.PaperDollItemSlotButton_UpdateLock(b)
        g.MerchantFrame_UpdateCanRepairAll()
    end,true) -- UI source captures the merchant and item-button helpers from its private frame tree.
    return
end

-- Forever uses the Camelot character sheet and its scroll boxes.
bind("ComputePetBonus",function(stat,value)
    local class = string.upper((select(2,g.UnitClass("player"))))
    local bonuses = class=="HUNTER" and g.HUNTER_PET_BONUS or class=="WARLOCK" and g.WARLOCK_PET_BONUS
    if bonuses and bonuses[stat] then return value*bonuses[stat] end
    return 0
end)
doll("GetArmorReductionAgainstTarget",function(armor)
    local fraction = g.C_PaperDollInfo.GetArmorEffectivenessAgainstTarget(armor)
    if fraction then return fraction*100 end
end)
doll("SetLevel",function()
    local spec = g.C_SpecializationInfo.GetSpecialization()
    local name,class,id = g.UnitClass("player")
    local color,specialty = g.RAID_CLASS_COLORS[class].colorStr
    if spec and g.C_SpecializationInfo.IsSpecSelectionEnabled(id) then
        specialty = select(2,g.C_SpecializationInfo.GetSpecializationInfo(spec,false,false,nil,g.UnitSex("player")))
    end
    local level,effective = g.UnitLevel("player"),g.UnitEffectiveLevel("player")
    if level ~= effective then level = g.EFFECTIVE_LEVEL_FORMAT:format(effective,level) end
    if specialty and specialty ~= "" then g.CharacterLevelText:SetFormattedText(g.PLAYER_LEVEL,level,color,specialty,name)
    else g.CharacterLevelText:SetFormattedText(g.PLAYER_LEVEL_NO_SPEC,level,color,name) end
end)
doll("SetPetLevel",function()
    if not g.HasPetUI() then return end
    local _,needed = g.GetPetExperience()
    g.PetPaperDollFrameExpBar:SetShown(needed>0)
    local text = g.UNIT_TYPE_LEVEL_TEMPLATE:format(g.UnitLevel("pet"),g.UnitCreatureFamily("pet") or "")
    local loyalty = g.C_PetInfo.GetPetLoyalty()
    if loyalty and loyalty ~= "" then
        text = text.." "..g.HIGHLIGHT_FONT_COLOR:WrapTextInColorCode(g.PARENS_TEMPLATE:format(loyalty))
    end
    g.PetCharacterLevelText:SetText(text)
end)
doll("OnModelLoaded",function(_,actor) actor:Show() end)
doll("SetPet",function()
    if not g.HasPetUI() then return end
    local scene,id = g.CharacterModelScene,g.C_PetInfo.GetPetUIModelSceneID()
    if not id or id==0 then id=g.DEFAULT_PET_MODEL_SCENE_ID end
    scene:ReleaseAllActors()
    scene:TransitionToModelSceneID(id,g.CAMERA_TRANSITION_TYPE_IMMEDIATE,g.CAMERA_MODIFICATION_TYPE_DISCARD,true)
    local actor = scene:GetActorByTag("pet")
    if actor then
        actor:Hide()
        actor:SetOnModelLoadedCallback(function() g.PaperDollFrame_OnModelLoaded(nil,actor) end)
        actor:SetModelByUnitCreatureDisplayID("pet")
    end
end)
doll("SetPlayer",function() g.ModelSceneUtil.SetUpCharacterSheetScene(g.CharacterModelScene) end)
doll("ShowSidebar",function(pane)
    local pet = pane == g.CharacterStatsPanePetScrollBox
    g.PaperDollLevelInfo:SetShown(not pet)
    g.PaperDollPetLevelInfo:SetShown(pet)
    g.PaperDollItemsFrame:SetShown(not pet)
    g.PetPaperDollFrameExpBar:SetShown(pet)
    if pet then
        g.PaperDollFrame_SetPetLevel()
        g.PaperDollFrame_SetPet()
    else
        g.PaperDollFrame_SetLevel()
        g.PaperDollFrame_SetPlayer()
        if g.InputUtil.IsGamepadUIEnabled() then g.SmartNavigation:SelectTopLeftButton() end
    end
end,true) -- The source sandbox retains its own model callbacks.
doll("SetLabelAndText",function(f,label,text,percentage,value)
    if f.Label then f.Label:SetText(g.STAT_FORMAT:format(label)) end
    f.Value:SetText(percentage and string.format("%d%%",value+.5) or text)
    f.numericValue = value
end)
doll("SetOnEnter",function(f,fn) f.onEnterFunc = fn end)
doll("FormatBonusValue",function(text,bonus)
    if bonus>0 then return g.GREEN_FONT_COLOR:WrapTextInColorCode(text) end
    return text
end)
doll("SetHealth",function(f,unit)
    unit = unit or "player"
    local value = g.UnitHealthMax(unit)
    local text = g.BreakUpLargeNumbers(value)
    g.PaperDollFrame_SetLabelAndText(f,g.HEALTH,text,false,value)
    f.tooltip = g.HIGHLIGHT_FONT_COLOR_CODE..g.PAPERDOLLFRAME_TOOLTIP_FORMAT:format(g.HEALTH).." "..text..g.FONT_COLOR_CODE_CLOSE
    if unit=="player" then f.tooltip2=g.STAT_HEALTH_TOOLTIP
    elseif unit=="pet" then
        f.tooltip2 = select(2,g.UnitClass("player"))=="WARLOCK" and g.STAT_WARLOCK_HEALTH_PET_TOOLTIP or g.STAT_HEALTH_PET_TOOLTIP
    end
    f:Show()
    return value
end)
doll("SetPower",function(f,unit)
    unit = unit or "player"
    local _,token = g.UnitPowerType(unit)
    local value = g.UnitPowerMax(unit) or 0
    if token and g[token] then
        local text = g.BreakUpLargeNumbers(value)
        g.PaperDollFrame_SetLabelAndText(f,g[token],text,false,value)
        f.tooltip = g.HIGHLIGHT_FONT_COLOR_CODE..g.PAPERDOLLFRAME_TOOLTIP_FORMAT:format(g[token]).." "..text..g.FONT_COLOR_CODE_CLOSE
        f.tooltip2 = unit=="pet" and token=="MANA" and g.STAT_WARLOCK_PET_MANA_TOOLTIP or g["STAT_"..token.."_TOOLTIP"]
        f:Show()
    else f:Hide() end
    return value
end)
local function onEnter(f)
    if not f.tooltip then return end
    local tip,color = g.GameTooltip,g.NORMAL_FONT_COLOR
    tip:SetOwner(f,"ANCHOR_RIGHT")
    tip:SetText(f.tooltip)
    if f.tooltip2 then tip:AddLine(f.tooltip2,color.r,color.g,color.b,f.lineWrap) end
    tip:Show()
end
local function classDescription(i,value)
    local text,class = classTip(attributes[i])
    if not text then return end
    local physical = class=="WARRIOR" or class=="ROGUE"
    -- Scaling is fixture-driven. Do not invent an unmeasured crit or attack bonus. (gap R6)
    if i==g.LE_UNIT_STAT_STRENGTH then
        local ap = g.GetAttackPowerForStat(i,value)
        if ap then return text:format(ap,math.floor(value/20)) end
    elseif i==g.LE_UNIT_STAT_STAMINA then
        local base,per = math.min(g.STAMINA_BREAK,value),g.UnitHPPerStamina("player")
        if per then return text:format(tostring(base+(value-base)*per)) end
    elseif i==g.LE_UNIT_STAT_INTELLECT then
        local crit = g.GetSpellCritChanceFromStat(i,value)
        if not crit then return end
        if physical then return text:format(crit*100) end
        local base = math.min(g.INTELLECT_BREAK,value)
        return text:format(tostring(base+(value-base)*g.MANA_PER_INTELLECT),crit*100)
    elseif i==g.LE_UNIT_STAT_SPIRIT then
        local hp = g.GetHealthRegenFromSpirit()*.75*5
        if physical then text=text:format(hp,g.GetHealthRegen()*5)
        else text=text:format(hp,g.GetManaRegenFromSpirit()*5,g.GetHealthRegen()*5,g.GetManaRegen()*5) end
        return text.."\n\n"..g.SPIRIT_STANDING_WARNING
    elseif i==g.LE_UNIT_STAT_AGILITY then
        local crit = g.GetCritChanceFromStat(i,value)
        if not crit then return end
        local dodge,armor = g.GetDodgeChanceFromAttribute()*100,value*2
        local ap,ranged = g.GetAttackPowerForStat(i,value),g.GetRangedAttackPowerForStat(i,value)
        if class=="ROGUE" or class=="HUNTER" then
            if ap and ranged then return text:format(crit*100,ap,ranged,armor,dodge) end
        elseif class=="DRUID" then return text:format(crit*100,value,armor,dodge)
        elseif class=="WARRIOR" then
            if ranged then return text:format(crit*100,ranged,armor,dodge) end
        else return text:format(crit*100,armor,dodge) end
    end
end
doll("SetStatTooltip",statTooltip)
doll("SetStatTooltip2",function(f,_,index,value)
    f.lineWrap = index==g.LE_UNIT_STAT_SPIRIT
    f.tooltip2 = classDescription(index,value)
    f.onEnterFunc = onEnter
end,true)
doll("SetStat",function(f,unit,index)
    local stat,value,pos,neg = g.UnitStat(unit,index)
    local name = g["SPELL_STAT"..index.."_NAME"]
    local text = g.BreakUpLargeNumbers(value)
    g.PaperDollFrame_SetStatTooltip(f,name,stat,text,pos,neg)
    if neg<0 and not g.GetPVPGearStatRules() then text=g.RED_FONT_COLOR_CODE..text..g.FONT_COLOR_CODE_CLOSE
    elseif pos>0 then text=g.GREEN_FONT_COLOR:WrapTextInColorCode(text) end
    g.PaperDollFrame_SetLabelAndText(f,name,text,false,value)
    g.PaperDollFrame_SetStatTooltip2(f,name,index,value,unit)
    f:Show()
    return value
end,true)
bind("ExpectedSpellResistance",function(level,resistance) return .75*resistance/(level*5) end)
doll("SetResistanceTooltips",function(f,name,value,unit,school)
    local level = g.UnitLevel(unit)
    f.tooltip = g.HIGHLIGHT_FONT_COLOR_CODE..name.." "..value..g.FONT_COLOR_CODE_CLOSE
    f.tooltip2 = g.RESISTANCE_TOOLTIP_SUBTEXT:format(g["RESISTANCE_TYPE"..school],level,math.floor(g.ExpectedSpellResistance(level,value)*100))
end)
doll("SetResistance",function(f,unit,school)
    local _,_,value,bonus = g.UnitResistance(unit,school)
    local name = g["RESISTANCE"..school.."_NAME"]
    local text = g.PaperDollFrame_FormatBonusValue(g.BreakUpLargeNumbers(value),bonus)
    g.PaperDollFrame_SetLabelAndText(f,name,text,false,value)
    g.PaperDollFrame_SetResistanceTooltips(f,name,value,unit,school)
    return value
end)

-- Camelot/CharacterFrame.lua. The census retains category names but omits the
-- nested stat definitions and XML pool. Supply rows for modeled categories.
local function statsPane(self)
    local unit = self:GetUnit()
    local data = {}
    self.elementData = data
    local function header(name) data[#data+1]={isHeader=true,name=name} end
    local function stat(name,i) data[#data+1]={isHeader=false,unit=unit,name=name,statIndex=i} end
    header(g.STAT_CATEGORY_GENERAL)
    stat("HEALTH",1)
    if unit=="player" or select(2,g.UnitClass("player"))=="WARLOCK" then stat("POWER",2) end
    if unit=="player" then
        header(g.STAT_CATEGORY_PRIMARY_ATTRIBUTES)
        for i,key in ipairs(attributes) do stat(key,i) end
    end
    header(g.STAT_CATEGORY_RESISTANCE)
    for i,key in ipairs({"Arcane","Fire","Frost","Nature","Shadow"}) do
        local school = g.Enum.Damageclass[key]
        local name = g["DAMAGE_SCHOOL"..(school+1)]
        local _,_,value,bonus = g.UnitResistance(unit,school)
        local row = {isHeader=false,statIndex=i,atlas="UI-Character-Info-Resistance-"..key,labelText=name,
            valueText=g.PaperDollFrame_FormatBonusValue(g.BreakUpLargeNumbers(value),bonus),numericValue=value}
        g.PaperDollFrame_SetResistanceTooltips(row,name,value,unit,school)
        data[#data+1] = row
    end
    local view = self.ScrollBox:GetView()
    if view and not view.elementFactory then
        local function init(button,row) button:Init(row) end
        view:SetElementFactory(function(factory,row)
            local template = row.isHeader and "CharacterStatFrameCategoryScrollBoxElementTemplate"
                or (row.texture or row.atlas) and "CharacterStatFrameScrollBoxIconElementTemplate"
                or "CharacterStatFrameScrollBoxLabelElementTemplate"
            factory(template,init)
        end)
    end
    self.ScrollBox:SetDataProvider(g.CreateDataProvider(data),g.ScrollBoxConstants.RetainScrollPosition)
end
local function member(name,key,fn)
    local t = g[name]
    local path = name.."."..key
    if st.generated[path] and t[key]==st.generated[path] then
        t[key] = fn
        installed[#installed+1] = path
        st.generated[path],st.installedFrom[path] = nil,"fake_paperdoll.lua"
    end
    return t[key]
end
if g.CharacterFrame and g.CharacterFrameMixin then
    g.CharacterFrame.GetStatsPane = member("CharacterFrameMixin","GetStatsPane",function() return g.CharacterStatsPaneScrollBox end)
end
for _,unit in ipairs({"player","pet"}) do
    local name = unit=="player" and "CharacterStatsPaneScrollBox" or "CharacterStatsPanePetScrollBox"
    local pane = g[name]
    if pane and g[name.."Mixin"] then
        pane.GetUnit = member(name.."Mixin","GetUnit",function() return unit end)
        pane.UpdateStats = statsPane
    end
end
doll("UpdateStats",function()
    local pane = g.CharacterFrame:GetStatsPane()
    if pane == g.CharacterStatsPaneScrollBox then pane:UpdateStats()
    else g.PaperDollFrame_UpdateStatsInternal() end
    if g.HasPetUI() and g.UnitExists("pet") and g.CharacterStatsPanePetScrollBox then
        g.CharacterStatsPanePetScrollBox:UpdateStats()
    end
end)
