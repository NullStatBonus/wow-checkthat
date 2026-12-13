-- Blizzard_UIPanels_Game/Camelot/PaperDollFrame.lua and PaperDollFrameStats.lua.
local st,installed,era=...
if era then return end
local function bind(t,key,path,fn)
    if st.generated[path] and t[key]==st.generated[path] then
        t[key]=fn
        st.generated[path],st.installedFrom[path]=nil,"fake_statcontrols.lua"
        installed[#installed+1]=path
    end
end
local api={}
local routes={
    HEALTH="Health", POWER="Power", ALTERNATEMANA="AlternateMana", ITEMLEVEL="ItemLevel", MOVESPEED="MovementSpeed",
    CRITCHANCE="CritChance", HASTE="Haste", MASTERY="Mastery", VERSATILITY="Versatility", LIFESTEAL="Lifesteal",
    AVOIDANCE="Avoidance", SPEED="Speed", ARMORPEN="ArmorPenetration", ATTACK_DAMAGE="Damage",
    ATTACK_AP="AttackPower", RANGED_ATTACK_AP="RangedAttackPower", ATTACK_ATTACKSPEED="AttackSpeed",
    ENERGY_REGEN="EnergyRegen", RUNE_REGEN="RuneRegen", FOCUS_REGEN="FocusRegen", MAINHAND_DAMAGE="MainhandDamage",
    OFFHAND_DAMAGE="OffhandDamage", RANGED_DAMAGE="RangedDamage", EXPERTISE="Expertise", HITCHANCE="HitChance",
    HITCHANCE_MELEE="MeleeHitChance", HITCHANCE_RANGED="RangedHitChance", HITCHANCE_SPELL="SpellHitChance",
    SPELLPOWER="SpellPower", SPELLHEALING="SpellHealing", MANAREGEN="ManaRegen", SPELLPENETRATION="SpellPenetration",
    DEFENSE="Defense", ARMOR="Armor", DODGE="Dodge", PARRY="Parry", BLOCK="Block", STAGGER="Stagger", WEAPON_SKILL="WeaponSkill",
}
local function route(key,name,extra)
    bind(PAPERDOLL_STATINFO[key],"updateFunc","PAPERDOLL_STATINFO."..key..".updateFunc",function(f,u,id)
        local fn=_G["PaperDollFrame_Set"..name]
        if extra then return fn(f,u,extra) end
        if name=="WeaponSkill" then return fn(f,u,id) end
        return fn(f,u)
    end)
end
for k,v in pairs(routes) do route(k,v,k=="EXPERTISE") end
for _,k in ipairs({"STRENGTH","AGILITY","INTELLECT","STAMINA","SPIRIT"}) do route(k,"Stat",_G["LE_UNIT_STAT_"..k]) end
for _,k in ipairs({"Holy","Fire","Nature","Frost","Shadow","Arcane"}) do route(k:upper().."_RESIST","Resistance",Enum.Damageclass[k]) end

local function label(f,key,n,text,pct)
    PaperDollFrame_SetLabelAndText(f,key,text or BreakUpLargeNumbers(n),pct or false,n)
    return n
end
local function tip(key,text)
    return HIGHLIGHT_FONT_COLOR_CODE..PAPERDOLLFRAME_TOOLTIP_FORMAT:format(key).." "..text..FONT_COLOR_CODE_CLOSE
end
local function percent(n) return ("%.1f%%"):format(n) end
local function player(fn)
    return function(f,u,...)
        if u~="player" then f:Hide() return end
        return fn(f,u,...)
    end
end
function api.SetWeaponSkill(f,u,id)
    local s=C_SkillInfo.GetSkillLineInfoByID(id)
    local mod=s.modifier~=0 and " ("..s.modifier..")" or ""
    label(f,s.name,s.value,s.rank..mod.."/"..s.maxRank)
    return s.value or 0
end
function api.SetAlternateMana(f,u)
    u=u or "player"
    local _,class=UnitClass(u)
    if (class~="DRUID" and (class~="MONK" or C_SpecializationInfo.GetSpecialization()~=SPEC_MONK_MISTWEAVER))
        or select(2,UnitPowerType(u))=="MANA" then f:Hide() return end
    local n=UnitPowerMax(u,0)
    f.tooltip,f.tooltip2=tip(MANA,BreakUpLargeNumbers(n)),STAT_MANA_TOOLTIP
    f:Show()
    return label(f,MANA,n)
end
for _,token in ipairs({"Energy","Focus","Rune"}) do
    api["Set"..token.."Regen"]=player(function(f,u)
        local name=token:upper()
        local key="STAT_"..name.."_REGEN"
        local n,text
        if token=="Rune" then
            if select(2,UnitClass(u))~="DEATHKNIGHT" then f:Hide() return end
            n=select(2,GetRuneCooldown(1))
            text=STAT_RUNE_REGEN_FORMAT:format(n)
        else
            if select(2,UnitPowerType(u))~=name then f:Hide() return end
            n=GetPowerRegen()
            text=BreakUpLargeNumbers(n)
        end
        f.tooltip,f.tooltip2=tip(_G[key],text),_G[key.."_TOOLTIP"]
        f:Show()
        return label(f,_G[key],n,text)
    end)
end
local function mana(f,n,description)
    f.tooltip,f.tooltip2=tip(MANA_REGEN,BreakUpLargeNumbers(n)),description
    f:Show()
    return label(f,MANA_REGEN,n)
end
function api.SetWarlockPetManaRegen(f)
    if select(2,UnitClass("player"))~="WARLOCK" or UnitPowerMax("pet",Enum.PowerType.Mana)<=0 then f:Hide() return 0 end
    local pct=select(2,UnitCreatureFamily("pet"))==23 and .3 or .1
    local _,int=UnitStat("player",LE_UNIT_STAT_INTELLECT)
    return mana(f,math.floor(int*pct),STAT_WARLOCK_PET_MANA_REGEN_TOOLTIP:format(pct*100))
end
function api.SetManaRegen(f,u)
    if u=="pet" then return PaperDollFrame_SetWarlockPetManaRegen(f) end
    if u~="player" then f:Hide() return end
    if UnitPowerMax(u,Enum.PowerType.Mana)<=0 then label(f,MANA_REGEN,0,NOT_APPLICABLE) f.tooltip=nil return end
    local base,combat=GetManaRegen()
    return mana(f,math.floor(combat*5),MANA_REGEN_TOOLTIP:format(BreakUpLargeNumbers(math.floor(base*5))))
end
function api.SetHaste(f,u)
    local melee,ranged,spell=0,0,UnitSpellHaste(u)
    if u=="player" then
        local base,ammo=GetRangedHaste()
        melee,ranged=GetMeleeHaste(),base+ammo
    elseif u=="pet" then melee=GetPetMeleeHaste() end
    local n=math.max(melee,ranged,spell)
    label(f,STAT_HASTE,percent(n),percent(n))
    f.unit=u
    f.onEnterFunc=function(self) CharacterHasteFrame_OnEnter(self,melee,ranged,spell) end
    return n
end
function api.SetCritChance(f,u)
    local melee,ranged,spell
    if u=="pet" then melee,spell=GetPetCritChance() ranged=melee
    else melee,ranged,spell=GetCritChance(),GetRangedCritChance(),GetSpellCritChance() end
    local text=percent(math.max(melee,ranged,spell))
    f.unit=u
    f.onEnterFunc=function(self) CharacterCritChanceFrame_OnEnter(self,melee,ranged,spell) end
    f:Show()
    return label(f,STAT_CRITICAL_STRIKE,text,text)
end
function api.SetHitChance(f,u)
    local melee=GetCombatRatingBonus(CR_HIT_MELEE)+GetHitModifier()
    local spell=GetCombatRatingBonus(CR_HIT_SPELL)+GetSpellHitModifier()
    local n
    if u=="pet" then
        n=math.max(melee+GetPetHitChanceModifier(),spell+GetPetSpellHitChanceModifier())
        f.tooltip,f.tooltip2,f.onEnterFunc=tip(STAT_HIT_CHANCE,percent(n)),STAT_PET_HIT_TOOLTIP,nil
    else
        local off=GetCombatRatingBonus(CR_HIT_MELEE)+GetOffhandHitModifier()
        local ranged=GetCombatRatingBonus(CR_HIT_RANGED)+GetRangedHitModifier()
        n=math.max(melee,ranged,spell,off)
        f.onEnterFunc=function(self) CharacterHitFrame_OnEnter(self,melee,ranged,spell,STAT_HIT_CHANCE,off) end
    end
    return label(f,STAT_HIT_CHANCE,n,percent(n))
end
function api.ExpertiseOnEnter(f)
    if MOVING_STAT_CATEGORY then return end
    local main,off=GetExpertise()
    local text=percent(main)..(IsDualWielding() and " / "..percent(off) or "")
    GameTooltip:SetOwner(f,"ANCHOR_RIGHT")
    GameTooltip:SetText(tip(_G["COMBAT_RATING_NAME"..CR_EXPERTISE],text))
    GameTooltip:AddLine(CR_RANGED_EXPERTISE_TOOLTIP:format(text),NORMAL_FONT_COLOR.r,NORMAL_FONT_COLOR.g,NORMAL_FONT_COLOR.b,true)
    GameTooltip:Show()
end
function api.SetExpertise(f,u,pct)
    if u~="player" and u~="pet" then return 0 end
    local main,off,ranged=GetExpertise()
    if u=="pet" then
        f.tooltip,f.tooltip2,f.onEnterFunc=tip(STAT_EXPERTISE,percent(main)),CR_PET_EXPERTISE_TOOLTIP,nil
        return label(f,STAT_EXPERTISE,main,percent(main))
    end
    local n=math.max(main,off,ranged)
    if pct then main,off=percent(main),percent(off) end
    label(f,STAT_EXPERTISE,main,select(2,UnitAttackSpeed(u)) and main.." / "..off or main)
    PaperDollFrame_SetOnEnter(f,PaperDollFrame_ExpertiseOnEnter)
    return n
end
function api.GetDamage(u,damage,slot)
    local main,off,ranged=UnitAttackSpeed(u)
    local a,b,c,d,pos,neg,mult=damage(u)
    if slot==INVTYPE_WEAPONOFFHAND then a,b,main=c,d,off
    elseif slot==INVTYPE_RANGED then main=ranged
    elseif slot~=INVTYPE_WEAPONMAINHAND then error("expected a weapon inventory type") end
    local function bounds(x,y) return math.max(math.floor(x),1),math.max(math.ceil(y),1) end
    local low,high=bounds(a,b)
    local x,y=a/mult-pos-neg,b/mult-pos-neg
    local l,h=bounds(x,y)
    local text=BreakUpLargeNumbers(low)..(low<100 and high<100 and " - " or "-")..BreakUpLargeNumbers(high)
    local detail=BreakUpLargeNumbers(l).." - "..BreakUpLargeNumbers(h)
    local delta=(a+b-x-y)/2
    local green,red="|cff20ff20","|cffff2020"
    if math.abs(delta)>=.1 then
        text=(delta>0 and green or red)..text.."|r"
        if pos>0 then detail=detail..green.." +"..pos.."|r" end
        if neg<0 then detail=detail..red.." "..neg.."|r" end
        if mult~=1 then detail=detail..(mult>1 and green or red).." x"..math.floor(mult*100+.5).."%|r" end
    end
    return text,low,high,detail,main
end
local function rangedDamage(u)
    local _,lo,hi,_,_,pct=UnitRangedDamage(u)
    return lo,hi,nil,nil,0,0,pct
end
local function damageRow(f,u,slot)
    local text,lo,hi,detail,speed=PaperDollFrame_GetDamage(u,slot==INVTYPE_RANGED and rangedDamage or UnitDamage,slot)
    f.damage,f.attackSpeed,f.unit,f.onEnterFunc=detail,speed,u,CharacterDamageFrame_OnEnter
    f.dps=("%.1f"):format((lo+hi)/(2*(speed or 1)))
    return label(f,slot==INVTYPE_WEAPONMAINHAND and u=="pet" and DAMAGE or slot,hi,text)
end
function api.SetMainhandDamage(f,u) return damageRow(f,u,INVTYPE_WEAPONMAINHAND) end
function api.SetOffhandDamage(f,u)
    if not IsDualWielding() then return 0 end
    return damageRow(f,u,INVTYPE_WEAPONOFFHAND)
end
function api.SetRangedDamage(f,u)
    if not PAPER_DOLL_FRAME_SHOW_RANGED_IF_UNEQUIPPED and u=="player" and IsRangedWeapon()==false then return 0 end
    return damageRow(f,u,INVTYPE_RANGED)
end
function api.SetAttackSpeed(f,u)
    local n,off=UnitAttackSpeed(u)
    local text=("%.2f"):format(n)..(off and (" / %.2f"):format(off) or "")
    f.tooltip,f.tooltip2=tip(ATTACK_SPEED,text),STAT_ATTACK_SPEED_BASE_TOOLTIP:format(BreakUpLargeNumbers(GetMeleeHaste()))
    f:Show()
    return label(f,WEAPON_SPEED,n,text)
end
local function formatStat(name,base,pos,neg)
    local text=BreakUpLargeNumbers(math.max(0,base+pos+neg))
    local detail=tip(name,text)
    if pos>0 or neg<0 then
        local close=FONT_COLOR_CODE_CLOSE
        detail=detail:sub(1,-#close-1).." ("..base..close
        if pos>0 then detail=detail..close..GREEN_FONT_COLOR_CODE.."+"..pos..close end
        if neg<0 then detail=detail..RED_FONT_COLOR_CODE.." "..neg..close end
        detail=detail..HIGHLIGHT_FONT_COLOR_CODE..")"..close
        if neg<0 and not GetPVPGearStatRules() then text=RED_FONT_COLOR_CODE..text..close
        elseif pos>0 then text=GREEN_FONT_COLOR:WrapTextInColorCode(text) end
    end
    return text,detail
end
bind(_G,"PaperDollFormatStat","PaperDollFormatStat",formatStat)
function api.SetDefense(f,u)
    local n,mod=UnitDefenseSkill(u or "player")
    local text,detail=PaperDollFormatStat(DEFENSE,n,math.max(0,mod),math.min(0,mod))
    f.tooltip=detail
    return label(f,DEFENSE,n,text)
end
function api.SetArmor(f,u)
    local _,n,_,bonus=UnitArmor(u)
    local reduction=PaperDollFrame_GetArmorReduction(n,UnitEffectiveLevel(u))
    local target=PaperDollFrame_GetArmorReductionAgainstTarget(n)
    f.effectiveArmor,f.unit,f.onEnterFunc=n,u,CharacterArmorFrame_OnEnter
    f.tooltip=tip(ARMOR,BreakUpLargeNumbers(n))
    f.tooltip2=u=="pet" and STAT_ARMOR_PET_TOOLTIP:format(reduction,ComputePetBonus("PET_BONUS_ARMOR",100)) or STAT_ARMOR_TOOLTIP:format(reduction)
    f.tooltip3=target and STAT_ARMOR_TARGET_TOOLTIP:format(target) or nil
    f.tooltip4=ARMOR_MAX_EFFECTIVENESS_TOOLTIP
    f:Show()
    return label(f,STAT_ARMOR,n,PaperDollFrame_FormatBonusValue(BreakUpLargeNumbers(n),bonus))
end
for _,key in ipairs({"Dodge","Parry"}) do
    local token=key:upper()
    local name="Set"..key
    api[name.."Tooltip"]=function(f,n) f.tooltip=tip(_G[token.."_CHANCE"],percent(n)) end
    api[name.."Tooltip2"]=function(f,n) f.tooltip2=_G["CR_"..token.."_BASE_STAT_TOOLTIP"]:format(n) end
    api[name]=function(f,u)
        local pet=u=="pet" and key=="Dodge"
        if u~="player" and not pet then f:Hide() return end
        local n=pet and GetPetDodgeChance() or _G["Get"..key.."Chance"]()
        _G["PaperDollFrame_"..name.."Tooltip"](f,n)
        if pet then f.tooltip2=CR_PET_DODGE_BASE_STAT_TOOLTIP:format(n)
        else _G["PaperDollFrame_"..name.."Tooltip2"](f,n) end
        f:Show()
        return label(f,_G["STAT_"..token],n,percent(n))
    end
end
function api.SetStagger(f,u)
    local n,target=C_PaperDollInfo.GetStaggerPercentage(u)
    f.tooltip,f.tooltip2=tip(STAGGER,("%.2f%%"):format(n)),STAT_STAGGER_TOOLTIP:format(n)
    f.tooltip3=target and STAT_STAGGER_TARGET_TOOLTIP:format(target) or nil
    f:Show()
    return label(f,STAT_STAGGER,n,BreakUpLargeNumbers(n),true)
end
api.SetBlock=player(function(f)
    local n=GetBlockChance()
    f.tooltip,f.tooltip2,f.tooltip3=tip(BLOCK_CHANCE,percent(n)),STAT_BLOCK_VALUE_FLAT_TOOLTIP:format(n,GetShieldBlock()),nil
    f:Show()
    return label(f,STAT_BLOCK,n,n,true)
end)
api.SetArmorPenetration=player(function(f)
    local n=GetArmorPenetration()
    local text=("%d"):format(n)
    f.tooltip,f.tooltip2=tip(STAT_ARMOR_PENETRATION,text),ARMOR_PENETRATION_TOOLTIP:format(n)
    f:Show()
    return label(f,STAT_ARMOR_PENETRATION,n,text)
end)
local function spells(values)
    local lo,hi=GetSpellBonusDamage(2),0
    values[2]=lo
    for i=3,MAX_SPELL_SCHOOLS do
        values[i]=GetSpellBonusDamage(i)
        lo,hi=math.min(lo,values[i]),math.max(hi,values[i])
    end
    return lo,hi
end
function api.SetAttackPower(f,u,ranged)
    local _,class=UnitClass("player")
    local useRanged=ranged and u~="pet"
    local n,pos,neg=(useRanged and UnitRangedAttackPower or UnitAttackPower)(u)
    local effective=math.max(0,n+pos+neg)
    local override=GetOverrideAPBySpellPower()
    local damage=effective
    if override>0 then
        n=math.min((spells({})),GetSpellBonusHealing())*override
        damage,pos,neg=n,0,0
    end
    local text,detail=PaperDollFormatStat(useRanged and RANGED_ATTACK_POWER or MELEE_ATTACK_POWER,n,pos,neg)
    f.tooltip=detail
    local bonus=BreakUpLargeNumbers(damage/ATTACK_POWER_MAGIC_NUMBER)
    if u=="pet" then
        f.tooltip2=(_G["MELEE_ATTACK_POWER_PET_"..class.."_TOOLTIP"] or ""):format(bonus,ComputePetBonus("PET_BONUS_AP_CONVERSION",100))
    elseif GetOverrideSpellPowerByAP()>0 and u=="player" then
        f.tooltip2=MELEE_ATTACK_POWER_SPELL_POWER_TOOLTIP:format(bonus,BreakUpLargeNumbers(effective*GetOverrideSpellPowerByAP()+.5))
    else
        f.tooltip2=(ranged and RANGED_ATTACK_POWER_TOOLTIP or _G[class.."_MELEE_ATTACK_POWER_TOOLTIP"] or MELEE_ATTACK_POWER_TOOLTIP):format(bonus)
    end
    f:Show()
    return label(f,ranged and RANGED_ATTACK_POWER or STAT_ATTACK_POWER,n,text)
end
function api.SetRangedAttackPower(f,u) return PaperDollFrame_SetAttackPower(f,u,true) end
function api.SetSpellPower(f,u)
    local lo,hi=0,0
    if u=="player" then
        f.bonusDamage=f.bonusDamage and wipe(f.bonusDamage) or {}
        lo,hi=spells(f.bonusDamage)
    elseif u=="pet" then lo=GetPetSpellBonusDamage() hi=lo f.bonusDamage=nil end
    f.tooltip,f.tooltip2=STAT_SPELLPOWER,(u=="pet" and STAT_SPELLPOWER_PET_TOOLTIP or STAT_SPELLPOWER_TOOLTIP):format(hi)
    f.minModifier,f.unit,f.onEnterFunc=lo,u,CharacterSpellBonusDamage_OnEnter
    f:Show()
    return label(f,STAT_SPELLPOWER,lo)
end
function api.SetSpellHealing(f)
    local n=GetSpellBonusHealing()
    f.tooltip,f.tooltip2=tip(STAT_SPELLHEALING,BreakUpLargeNumbers(n)),STAT_SPELLHEALING_TOOLTIP:format(n)
    return label(f,STAT_SPELLHEALING,n)
end
function api.SetSpellPenetration(f,u)
    local n=GetSpellPenetration()
    if not UnitIsPlayer(u) or n==0 then return 0 end
    local avg=n*.75/(UnitLevel("player")*5)
    f.tooltip=HIGHLIGHT_FONT_COLOR_CODE..PAPERDOLLFRAME_TOOLTIP_FORMAT:format(STAT_SPELL_PENETRATION.." "..n)..FONT_COLOR_CODE_CLOSE
    f.tooltip2=SPELL_PENETRATION_TOOLTIP:format(n,avg,avg/2)
    label(f,PAPERDOLLFRAME_TOOLTIP_FORMAT:format(STAT_SPELL_PENETRATION),n,n)
    return tonumber(n)
end
for _,key in ipairs({"Speed","Lifesteal","Avoidance","Resilience","Versatility","Mastery"}) do
    api["Set"..key]=player(function(f)
        local token=key:upper()
        local title=_G["STAT_"..token]
        local n
        if key=="Mastery" then
            n=GetMasteryEffect()
            f.onEnterFunc=Mastery_OnEnter
        elseif key=="Versatility" then
            local a,b=CR_VERSATILITY_DAMAGE_DONE,CR_VERSATILITY_DAMAGE_TAKEN
            n=GetCombatRatingBonus(a)+GetVersatilityBonus(a)
            local reduction=GetCombatRatingBonus(b)+GetVersatilityBonus(b)
            f.tooltip=HIGHLIGHT_FONT_COLOR_CODE..PAPERDOLLFRAME_TOOLTIP_FORMAT:format(title)..FONT_COLOR_CODE_CLOSE
            f.tooltip2=CR_VERSATILITY_TOOLTIP:format(n,reduction,BreakUpLargeNumbers(GetCombatRating(a)),n,reduction)
        else
            local rating=key=="Resilience" and COMBAT_RATING_RESILIENCE_PLAYER_DAMAGE_TAKEN or _G["CR_"..token]
            local value,bonus=BreakUpLargeNumbers(GetCombatRating(rating)),GetCombatRatingBonus(rating)
            if key=="Resilience" then
                n=bonus+GetModResilienceDamageReduction()
                f.tooltip2=RESILIENCE_TOOLTIP..STAT_RESILIENCE_BASE_TOOLTIP:format(value,bonus)
            else
                n=_G["Get"..key]()
                f.tooltip2=_G["CR_"..token.."_TOOLTIP"]:format(value,bonus)
            end
            f.tooltip=tip(title,("%.2f%%"):format(n))
        end
        f:Show()
        return label(f,title,n,n,true)
    end)
end
api.SetItemLevel=player(function(f)
    local avg,equipped,pvp=GetAverageItemLevel()
    local n=math.floor(math.max(C_PaperDollInfo.GetMinItemLevel() or 0,equipped))
    avg=math.floor(avg)
    local extra=n~=avg and "  "..STAT_AVERAGE_ITEM_LEVEL_EQUIPPED:format(equipped) or ""
    f.tooltip=tip(STAT_AVERAGE_ITEM_LEVEL,avg..extra)
    f.tooltip2=STAT_AVERAGE_ITEM_LEVEL_TOOLTIP
    if pvp~=avg then f.tooltip2=f.tooltip2.."\n\n"..STAT_AVERAGE_PVP_ITEM_LEVEL:format(pvp) end
    return label(f,STAT_AVERAGE_ITEM_LEVEL,n,n)
end)
function api.ShowFlightSpeed() return false end
bind(_G,"MovementSpeed_OnUpdate","MovementSpeed_OnUpdate",function(f)
    local u=f.unit
    local _,run,fly,swim=GetUnitSpeed(u)
    f.runSpeed,f.flightSpeed,f.swimSpeed=run/BASE_MOVEMENT_SPEED*100,fly/BASE_MOVEMENT_SPEED*100,(u=="pet" and run or swim)/BASE_MOVEMENT_SPEED*100
    local swimming=IsSwimming(u)
    f.speed=swimming and f.swimSpeed or IsFlying(u) and f.flightSpeed or f.runSpeed
    if IsFalling(u) then
        if f.wasSwimming then f.speed=f.swimSpeed end
    else f.wasSwimming=swimming end
    label(f,STAT_MOVEMENT_SPEED,f.speed,("%d%%"):format(f.speed+.5))
end)
function api.SetMovementSpeed(f,u)
    f.wasSwimming,f.unit=nil,u
    f:Show()
    MovementSpeed_OnUpdate(f)
    f.onEnterFunc=MovementSpeed_OnEnter
    return true
end
local unitChanges={UNIT_DAMAGE=true,UNIT_ATTACK_SPEED=true,UNIT_RANGEDDAMAGE=true,UNIT_ATTACK=true,UNIT_STATS=true,
    UNIT_RANGED_ATTACK_POWER=true,UNIT_SPELL_HASTE=true,UNIT_MAXHEALTH=true,UNIT_AURA=true,UNIT_RESISTANCES=true}
local changes={COMBAT_RATING_UPDATE=true,MASTERY_UPDATE=true,SPEED_UPDATE=true,LIFESTEAL_UPDATE=true,
    AVOIDANCE_UPDATE=true,BAG_UPDATE=true,PLAYER_EQUIPMENT_CHANGED=true,PLAYER_AVG_ITEM_LEVEL_UPDATE=true,
    PLAYER_DAMAGE_DONE_MODS=true,PLAYER_TARGET_CHANGED=true,PLAYER_TALENT_UPDATE=true,SPELL_POWER_CHANGED=true}
function api.OnLoad(f)
    for event in pairs(unitChanges) do f:RegisterUnitEvent(event,"player") end
    for event in pairs(changes) do f:RegisterEvent(event) end
    for _,event in ipairs({"UNIT_PET","UNIT_PET_EXPERIENCE"}) do f:RegisterUnitEvent(event,"player") end
    for _,event in ipairs({"PLAYER_ENTERING_WORLD","CHARACTER_POINTS_CHANGED","UNIT_LEVEL","PET_STATS_UPDATE",
        "PLAYER_GUILD_UPDATE","SKILL_LINES_CHANGED","KNOWN_TITLES_UPDATE","UNIT_NAME_UPDATE","ACTIVE_TALENT_GROUP_CHANGED",
        "CHARACTER_ITEM_FIXUP_NOTIFICATION","TRIAL_STATUS_UPDATE","GX_RESTARTED","UNIT_PORTRAIT_UPDATE","PORTRAITS_UPDATED"}) do
        f:RegisterEvent(event)
    end
    PaperDollItemsFrame.flyoutSettings={onClickFunc=PaperDollFrameItemFlyoutButton_OnClick,getItemsFunc=PaperDollFrameItemFlyout_GetItems,
        postGetItemsFunc=PaperDollFrameItemFlyout_PostGetItems,hasPopouts=true,parent=PaperDollFrame,anchorX=0,anchorY=-3,
        verticalAnchorX=0,verticalAnchorY=0}
    for _,i in ipairs({1,3}) do
        local icon=_G["PaperDollSidebarTab"..i].Icon
        if icon then
            if i==1 then icon:SetTexCoord(.03125,.96875,.03125,.96875) end
            icon:SetSize(36,33)
            icon:SetPoint("CENTER",0,0)
        end
    end
end
function api.OnEvent(f,e,u)
    if e=="PLAYER_ENTERING_WORLD" or e=="PORTRAITS_UPDATED" or (e=="UNIT_PORTRAIT_UPDATE" and u=="player") then
        SetPortraitTexture(PaperDollSidebarTab1.Icon,"player")
    elseif e=="UNIT_MODEL_CHANGED" and u=="player" then PaperDollFrame_SetPlayer()
    elseif e=="KNOWN_TITLES_UPDATE" or (e=="UNIT_NAME_UPDATE" and u=="player") then
        if PaperDollFrame.TitleManagerPane:IsShown() then PaperDollTitlesPane_Update() end
    end
    if not f:IsVisible() then return end
    if e=="TRIAL_STATUS_UPDATE" or e=="PLAYER_TALENT_UPDATE" or (u=="player" and e=="UNIT_LEVEL") then PaperDollFrame_SetLevel() end
    if e=="UNIT_PET" or e=="UNIT_PET_EXPERIENCE" then
        PaperDollFrame_UpdateSidebarTabs()
        if HasPetUI() then
            if PetPaperDollPetHappinessInfo:IsShown() then
                if e=="UNIT_PET" then PaperDollFrame_SetPet() end
                PaperDollFrame_SetPetLevel()
            end
        elseif e=="UNIT_PET" then PaperDollFrame_SetSidebar(PaperDollSidebarTabs,PaperDollSidebarTab1:GetID()) end
    end
    if changes[e] or (u=="player" and unitChanges[e]) or (e=="PET_STATS_UPDATE" and CharacterStatsPanePetScrollBox:IsShown()) then
        f:SetScript("OnUpdate",PaperDollFrame_QueuedUpdate)
    elseif e=="ACTIVE_TALENT_GROUP_CHANGED" then PaperDollFrame_UpdateStats() end
end
function api.OnShow(f)
    CharacterStatsPane.initialOffsetY=0
    PaperDollLevelInfo:Show()
    PaperDollPetLevelInfo:Hide()
    PaperDollFrame_SetLevel()
    PaperDollFrame_UpdateStats()
    CharacterAmmoSlot:SetShown(UnitUsesAmmo("player"))
    PaperDollFrame_SetSidebar(PaperDollSidebarTabs,PaperDollSidebarTab1:GetID())
    CharacterFrame:Expand()
    SetPaperDollBackground(CharacterModelScene,"player")
    PaperDollBgDesaturate(true)
    PaperDollSidebarTabs:SetShown(not CharacterFrame:IsRightPaneCollapsed())
    if not InputUtil.IsGamepadUIEnabled() then CharacterModelScene.ControlFrame:Show() end
    CharacterModelScene.ControlFrame:SetModelScene(CharacterModelScene)
    PaperDollFrame_SetPlayer()
    f:RegisterEvent("UNIT_MODEL_CHANGED")
    EventRegistry:TriggerEvent("PaperDollFrame.VisibilityUpdated",true)
end
function api.HideInventoryFixupComplete(f)
    HelpTip:Hide(f,PAPERDOLL_INVENTORY_FIXUP_COMPLETE)
    MicroButtonPulseStop(CharacterMicroButton)
end
function api.OnHide(f)
    CharacterStatsPane.initialOffsetY=0
    CharacterFrame:Collapse()
    PaperDollSidebarTabs:Hide()
    PaperDollFrame_HideInventoryFixupComplete(f)
    f:UnregisterEvent("UNIT_MODEL_CHANGED")
    EventRegistry:TriggerEvent("PaperDollFrame.VisibilityUpdated",false)
end
bind(_G,"GetPaperDollSideBarFrame","GetPaperDollSideBarFrame",function(i)
    if i==1 then return CharacterFrame:GetStatsPane()
    elseif i==2 then return PaperDollFrame.EquipmentManagerPane
    elseif i==3 then return PaperDollFrame.TitleManagerPane
    elseif i==4 then return CharacterStatsPanePetScrollBox end
end)
function api.UpdateSidebarTabLayout()
    local a,b,c,d=PaperDollSidebarTab1,PaperDollSidebarTab2,PaperDollSidebarTab3,PaperDollSidebarTab4
    if not (a and b and c and d) then return end
    local pet=HasPetUI()
    d:SetShown(pet)
    for _,tab in ipairs({a,b,c,d}) do tab:ClearAllPoints() end
    b:SetPoint(pet and "TOPRIGHT" or "TOP",PaperDollSidebarTabs,"TOP",0,-5)
    a:SetPoint("RIGHT",b,"LEFT",0,0)
    c:SetPoint("LEFT",b,"RIGHT",0,0)
    if pet then d:SetPoint("LEFT",c,"RIGHT",0,0) end
end
function api.UpdateSidebarTabs()
    PaperDollFrame_UpdateSidebarTabLayout()
    for i,info in ipairs(PAPERDOLL_SIDEBARS) do
        local tab=_G["PaperDollSidebarTab"..i]
        if tab and tab:IsShown() then
            if i==1 and tab.Icon then SetPortraitTexture(tab.Icon,"player") end
            local checked=GetPaperDollSideBarFrame(i):IsShown()
            tab:SetChecked(checked)
            if checked then PaperDollFrame.selectedTab=i end
            tab.isDisabled=not info.IsActive()
            if tab.isDisabled then tab:Disable() else tab:Enable() end
        end
    end
end
function api.SetSidebar(_,i)
    local pane=GetPaperDollSideBarFrame(i)
    if pane:IsShown() then return end
    for j=1,#PAPERDOLL_SIDEBARS do GetPaperDollSideBarFrame(j):Hide() end
    pane:Show()
    PaperDollFrame_ShowSidebar(pane)
    PaperDollFrame.currentSideBar=pane
    PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
    PaperDollFrame_UpdateSidebarTabs()
end
local function eligible(stat,spec,role)
    if stat.primary and spec and stat.primary~=select(6,C_SpecializationInfo.GetSpecializationInfo(spec,false,false,nil,UnitSex("player"))) then return false end
    if stat.roles then
        local match=false
        for _,v in pairs(stat.roles) do if v==role then match=true end end
        if not match then return false end
    end
    return not stat.showFunc or stat.showFunc()
end
function api.UpdateStatsInternal()
    local pane=CharacterStatsPane
    local high=UnitLevel("player")>=MIN_PLAYER_LEVEL_FOR_ITEM_LEVEL_DISPLAY
    local item=pane.ItemLevelFrame
    if high then
        PaperDollFrame_SetItemLevel(item,"player")
        item.Value:SetTextColor(GetItemLevelColor())
    end
    pane.ItemLevelCategory:SetShown(high)
    item:SetShown(high)
    pane.AttributesCategory:ClearAllPoints()
    pane.AttributesCategory:SetPoint("TOP",high and item or pane,high and "BOTTOM" or "TOP",0,high and 0 or -2)
    local spec=C_SpecializationInfo.GetSpecialization()
    local role=spec and GetSpecializationRoleEnum(spec)
    local pool=pane.statsFramePool
    pool:ReleaseAll()
    local row=pool:Acquire()
    local last
    for _,group in ipairs(PAPERDOLL_STATCATEGORIES) do
        local cat,count=pane[group.categoryFrame],0
        for _,stat in ipairs(group.stats) do
            if eligible(stat,spec,role) then
                row.onEnterFunc,row.UpdateTooltip=nil,nil
                PAPERDOLL_STATINFO[stat.stat].updateFunc(row,"player")
                if not stat.hideAt or stat.hideAt~=row.numericValue then
                    if count==0 and last then cat:SetPoint("TOP",last,"BOTTOM",0,high and 0 or -11) end
                    row:SetPoint("TOP",count==0 and cat or last,"BOTTOM",0,count==0 and -2 or high and 0 or -5)
                    count=count+1
                    row.Background:SetShown(count%2==0)
                    last,row=row,pool:Acquire()
                end
            end
        end
        cat:SetShown(count>0)
    end
    pool:Release(row)
end
-- The XML item button registry is private. Resolve the same named equipment rows by slot.
local function slotButton(id)
    local _,_,_,name=C_PaperDollInfo.GetInventorySlotInfoForInvSlot(id)
    return name and _G["Character"..name]
end
local function ignore(id,value)
    if value then C_EquipmentSet.IgnoreSlotForSave(id) else C_EquipmentSet.UnignoreSlotForSave(id) end
    local button=slotButton(id)
    if button then
        button.ignored=value
        PaperDollItemSlotButton_Update(button)
    end
end
function api.IgnoreSlot(id) ignore(id,true) end
function api.IgnoreSlotsForSet(set)
    for id,v in pairs(C_EquipmentSet.GetIgnoredSlots(set)) do ignore(id,not not v) end
end
function api.ClearIgnoredSlots()
    C_EquipmentSet.ClearIgnoredSlotsForSave()
    for i=0,INVSLOT_LAST_EQUIPPED do
        local button=slotButton(i)
        if button and button.ignored then
            button.ignored=nil
            PaperDollItemSlotButton_Update(button)
        end
    end
end
function api.UpdateCorruptedItemGlows(glow)
    for i=0,INVSLOT_LAST_EQUIPPED do
        local button=slotButton(i)
        if button and button.HasPaperDollAzeriteItemOverlay then
            button:UpdateCorruptedGlow(ItemLocation:CreateFromEquipmentSlot(button:GetID()),glow)
        end
    end
end
for key,fn in pairs(api) do
    local path="PaperDollFrame_"..key
    bind(_G,path,path,fn)
end
