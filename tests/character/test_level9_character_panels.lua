local shared = type((...)) == "table" and (...)
local suite = shared or dofile("tests/character/parts.lua").suite()
local W, test, T, H = suite.W, suite.test, suite.T, suite.H
local Runner, FAKE_MEASURED, withRealData, FX, ERA, FOREVER, at, ok = W.Runner, W.FAKE_MEASURED, W.withRealData, W.FX, W.ERA, W.FOREVER, W.at, W.ok
local J, watch, charError, withState = W.J, W.watch, W.charError, W.withState

local function selectionList(...)
    local box=CreateFrame("Frame",nil,UIParent,"WowScrollBoxList")
    local view=CreateScrollBoxListLinearView()
    view:SetElementInitializer("Frame",function() end)
    view:SetElementExtent(20)
    box:SetSize(100,30)
    box:Init(view)
    local a,b,c={id=1},{id=2},{id=3}
    box:SetDataProvider(CreateDataProvider({a,b,c}))
    return ScrollUtil.AddSelectionBehavior(box,...),a,b,c,box
end
for _, client in ipairs({ERA, FOREVER}) do
    local label="scroll selection gaps: "..(client==ERA and "era " or "forever ")
    test(label.."single selection changes, duplicate deselection notices and blocked toggles",function()
        T.eq(ok(9,function()
            local s,a,b,c,box=selectionList()
            local log={}
            s:RegisterCallback(SelectionBehaviorMixin.Event.OnSelectionChanged,function(_,row,on)
                log[#log+1]=row.id..(on and "+" or "-")
            end,log)
            local frame={GetElementData=function() return a end}
            s:Select(frame)
            local before=J(s:IsSelected(frame),a.selected,s:ToggleSelect(frame)==nil)
            s:SelectElementData(b)
            s:SelectElementData(b)
            local chosen=s:GetFirstSelectedElementData()
            s:ClearSelections()
            return J(before,chosen==b,s:HasSelection(),table.concat(log,","))
        end,client),"returned [true|nil|true|true|false|1+,1-,1-,2+,2-,2-]")
    end)
    test(label.."offset navigation, bounds, reverse predicates and provider replacement",function()
        T.eq(ok(9,function()
            local s,a,b,c,box=selectionList(SelectionBehaviorFlags.Deselectable)
            local good,err=pcall(function() s:SelectNextElementData() end)
            s:SelectFirstElementData()
            local first=s:IsFirstElementDataSelected()
            local row,i=s:SelectNextElementData(function(d) return d~=b end)
            local last=s:IsLastElementDataSelected()
            local past=s:SelectNextElementData()
            s:SelectLastElementData(function(d) return d~=c end)
            local second=s:GetFirstSelectedElementData()
            local prev,j=s:SelectPreviousElementData()
            local toggled=s:ToggleSelectElementData(a)
            local match=s:SelectElementDataByPredicate(function(d) return d==b end)
            box:SetDataProvider(CreateDataProvider({b}))
            return J(not good and err:find("without an existing selection",1,true)~=nil,first,row==c,i,last,past,
                second==b,prev==a,j,toggled,match==b,s:HasSelection(),next(s.selections)==nil)
        end,client),"returned [true|true|true|3|true|nil|true|true|1|false|true|false|true]")
    end)
    test(label.."intrusive multiple selections follow provider order and stay on shared rows",function()
        T.eq(ok(9,function()
            local flags=SelectionBehaviorFlags
            local s,a,b,c,box=selectionList(flags.Intrusive,flags.MultiSelect)
            local frame={GetElementData=function() return c end}
            s:Select(frame)
            s:ToggleSelectElementData(a)
            local list=s:GetSelectedElementData()
            local selected=SelectionBehaviorMixin.IsIntrusiveSelected(frame)
            box:SetDataProvider(CreateDataProvider({c}))
            local kept=s:GetFirstSelectedElementData()
            s:Deselect(frame)
            local safe,result=pcall(SelectionBehaviorMixin.IsIntrusiveSelected,{})
            return J(#list,list[1]==a,list[2]==c,selected,kept==c,a.selected,c.selected,s:HasSelection(),safe and result==false)
        end,client),"returned [2|true|true|true|true|true|false|false|"..(client==ERA and "false" or "true").."]")
    end)
end

local function eventEditor()
    local box=Mixin(CreateFrame("EditBox"),EventEditBoxMixin)
    box.fontName,box.defaultFontName="GameFontHighlight","GameFontDisable"
    box:SetText("")
    box:OnLoad_Intrinsic()
    return box
end
for _, client in ipairs({ERA, FOREVER}) do
    local label="event edit gaps: "..(client==ERA and "era " or "forever ")
    test(label.."default text is distinct from user input, colors follow focus",function()
        T.eq(ok(9,function()
            local box=eventEditor()
            local font
            function box:SetFontObject(name) font=name end
            box:ApplyTextColor(CreateColor(1,0,0))
            box:ApplyDefaultText("Search")
            box:ApplyDefaultTextColor(CreateColor(0,1,0))
            box:ApplyTextColor(CreateColor(0,0,1))
            local before=J(box:GetText(),box:GetInputText(),box:IsDefaultTextDisplayed(),box:GetCursorPosition(),font,box:GetTextColor())
            box:SetFocus()
            box:OnEditFocusGained_Intrinsic()
            local focus=J(box:GetText(),box:ShouldDefault(""),box:IsDefaultTextDisplayed(),font,box:GetTextColor())
            box:SetText("Search")
            box:OnTextChanged_Intrinsic(true)
            box:ClearFocus()
            box:OnEditFocusLost_Intrinsic()
            local typed=J(box:GetInputText(),box:IsDefaultTextDisplayed())
            box:SetDefaultTextEnabled(false)
            box:ApplyText("")
            box:SetDefaultTextEnabled(true)
            local blank=box:GetText()
            box:TryApplyDefaultText()
            return J(before,focus,typed,blank,box:GetText(),box:IsDefaultTextDisplayed())
        end,client),"returned [Search||true|0|GameFontDisable|0|1|0|1||false|false|GameFontHighlight|0|0|1|1|Search|false||Search|true]")
    end)
    test(label.."focus transfer masks HasFocus only through the loss callback",function()
        T.eq(ok(9,function()
            local box=eventEditor()
            local log={}
            local function add(value) log[#log+1]=value end
            function box:ClearHighlightText() add("clear") end
            box:RegisterCallback(EventEditBoxMixin.Event.OnEditFocusGained,function(_,self)
                add(J(self==box,self:GetText(),self:ExpectedHasFocus()))
            end,log)
            box:RegisterCallback(EventEditBoxMixin.Event.OnEditFocusLost,function(_,self)
                add(J(self:GetText(),self:HasFocus(),self:ExpectedHasFocus(),self:GetInputText()))
            end,log)
            box:RegisterCallback(EventEditBoxMixin.Event.OnTextChanged,function(_,self,user)
                add(J(user,self.defaulted,self:GetInputText()))
            end,log)
            box:ApplyDefaultText("Hint")
            box:SetFocus()
            box:OnEditFocusGained_Intrinsic()
            box:SetText("text")
            box:OnTextChanged_Intrinsic(false)
            box:OnTextChanged_Intrinsic(true)
            box:SetText("")
            box:OnTextChanged_Intrinsic(true)
            box:OnEditFocusLost_Intrinsic()
            return J(table.concat(log,","),box:ExpectedHasFocus())
        end,client),"returned [true||true,false|true|,true|false|text,true|true|,clear,Hint|true|false||true]")
    end)
    test(label.."cursor caches unfocused metrics and key callbacks preserve arguments",function()
        T.eq(ok(9,function()
            local box=eventEditor()
            local log={}
            for _,key in ipairs({"MouseDown","CursorChanged","MouseUp","KeyDown","EnterPressed","TabPressed","EscapePressed"}) do
                local name="On"..key
                box:RegisterCallback(EventEditBoxMixin.Event[name],function(_,self,...)
                    assert(self==box)
                    log[#log+1]=J(key,self:HasFocus(),...)
                end,log)
            end
            box:SetFont("Fonts\\FRIZQT__.TTF",17,"OUTLINE")
            local initial=J(box:GetCursorOffset(),box:GetCursorHeight(),box:GetFontHeight())
            box:OnCursorChanged_Intrinsic(1,-2,3,4,"hidden")
            local cached=J(box:GetCursorOffset(),box:GetCursorHeight(),#log)
            box:OnMouseDown_Intrinsic("LeftButton")
            box:OnCursorChanged_Intrinsic(2,-6,4,7,"context")
            box:OnMouseUp_Intrinsic()
            box:OnKeyDown_Intrinsic("X")
            box:OnEnterPressed_Intrinsic()
            box:OnTabPressed_Intrinsic()
            box:OnEscapePressed_Intrinsic()
            return J(initial,cached,box:GetCursorOffset(),box:GetCursorHeight(),table.concat(log,","))
        end,client),"returned [0|0|17|OUTLINE|-2|4|0|-6|7|MouseDown|true,CursorChanged|true|2|-6|4|7|context,MouseUp|true,KeyDown|true|X,EnterPressed|true,TabPressed|true,EscapePressed|true]")
    end)
end

for _, client in ipairs({ERA, FOREVER}) do
    local label="buff frame gaps: "..(client==ERA and "era " or "forever ")
    test(label.."allocated buttons skip hidden rows and private anchors and clear stale state",function()
        T.eq(ok(9,function()
            local frame=Mixin(CreateFrame("Frame"),AuraFrameMixin)
            frame.maxAuras=2
            frame.AuraContainer=CreateFrame("Frame",nil,frame)
            function frame.AuraContainer:UpdateGridLayout(rows) self.rows=rows end
            local anchor={isAuraAnchor=true}
            frame.PrivateAuraAnchors={anchor}
            frame:AuraFrame_OnLoad()
            local first,second=unpack(frame.auraFrames)
            function frame:IsExpanded() return false end
            local row={auraType="Buff",index=1,texture=234,count=2,expirationTime=GetTime()+20,timeMod=2}
            frame.auraInfo={{hideUnlessExpanded=true},row}
            frame:UpdateAuraButtons()
            local before=J(#frame.AuraContainer.rows,first.hasValidInfo,first:GetFilter(),first.Icon:GetTexture(),
                first.Count:GetText(),first.timeLeft,second:IsShown(),anchor.hasValidInfo)
            row.expirationTime=0
            row.count=1
            frame:UpdateAuraButtons()
            local cleared=J(first:GetScript("OnUpdate")==nil,first.Count:IsShown(),first.timeLeft)
            frame:Update()
            return J(before,cleared,first:IsShown(),first.hasValidInfo)
        end,client),"returned [3|true|HELPFUL|234|2|10|false|nil|true|false|nil|false|false]")
    end)
    test(label.."unit events require a matching unit and nonempty change set",function()
        T.eq(ok(9,function()
            local f=Mixin(CreateFrame("Frame"),AuraFrameEventListenerMixin)
            local calls={}
            function f:Update(info) calls[#calls+1]=info and "delta" or "full" end
            function f:UpdateShownState() calls[#calls+1]="shown" end
            f:AuraFrameEventListener_OnLoad()
            f:AuraFrameEventListener_OnEvent("UNIT_AURA","vehicle",{isFullUpdate=true})
            f:AuraFrameEventListener_OnEvent("UNIT_AURA","player",{addedAuras={}})
            f:AuraFrameEventListener_OnEvent("UNIT_AURA","player",{updatedAuraInstanceIDs={2}})
            f:AuraFrameEventListener_OnEvent("PLAYER_ENTERING_WORLD")
            f:AuraFrameEventListener_OnEvent("PLAYER_IN_COMBAT_CHANGED")
            return J(PlayerFrame.unit,f:IsEventRegistered("UNIT_AURA"),table.concat(calls,","))
        end,client),"returned [player|true|"..(client==ERA and "full" or "delta")..",full,shown]")
    end)
    test(label.."packed player buffs and debuffs split and hidden buffs cross the warning threshold",function()
        T.eq(ok(9,function(ctx)
            ctx.character({auras={player={{instanceID=6,name="Shield",duration=120,expires=GetTime()+91,count=2,spellId=10},
                {instanceID=7,name="Curse",harmful=true,duration=10,expires=GetTime()+10,spellId=11}}}})
            local buff=Mixin(CreateFrame("Frame"),AuraFrameEditModeMixin,BuffFrameMixin)
            buff.maxAuras=5
            buff.CollapseAndExpandButton={IsEnabled=function() return true end}
            buff.ConsolidatedBuffs={IsEnabled=function() return false end}
            buff.isExpanded=false
            buff.hiddenBuffUpdatePeriod=.2
            local refreshed=0
            function buff:UpdateAuraButtons() refreshed=refreshed+1 end
            buff:UpdateAuras()
            local b=buff.auraInfo[1]
            local debuff=Mixin(CreateFrame("Frame"),AuraFrameEditModeMixin,DebuffFrameMixin)
            debuff.maxAuras=5
            debuff:UpdateAuras()
            local d=debuff.auraInfo[1]
            local initial=J(#buff.auraInfo,b.auraType,b.count,b.index,buff:HasHiddenBuffs(),#debuff.auraInfo,d.auraType,d.auraInstanceID)
            ctx.advance(1)
            buff:OnUpdate(.2)
            return J(initial,b.hideUnlessExpanded,refreshed,buff.numHideableBuffs,buff:GetScript("OnUpdate")==nil)
        end,client),"returned [1|Buff|2|1|true|1|Debuff|"..(client==ERA and "nil" or 7).."|false|1|0|true]")
    end)
    test(label.."collapse control moves the container and updates visible status",function()
        T.eq(ok(9,function()
            local f=Mixin(CreateFrame("Frame"),BuffFrameMixin)
            local c=CreateFrame("Frame",nil,f)
            f.AuraContainer=c
            c.isHorizontal,c.addIconsToRight=true,true
            local b=CreateFrame("CheckButton",nil,f)
            f.CollapseAndExpandButton=b
            function b:IsEnabled() return true end
            function b:UpdateOrientation() self.changed=true end
            f.ConsolidatedBuffs=CreateFrame("Frame",nil,f)
            function f.ConsolidatedBuffs:ShouldShow() return false end
            f.numHideableBuffs=2
            f.isExpanded=true
            f:UpdateAuraContainerAnchor()
            f:RefreshConsolidationFrameVisibility()
            local p,r,q=c:GetPoint()
            return J(p,r==b,q,b.orientation,b.expandDirection,b.changed,b:GetChecked(),f.ConsolidatedBuffs:IsShown())
        end,client),"returned [TOPLEFT|true|TOPRIGHT|0|1|true|true|false]")
    end)
    test(label.."layout caches anchors, scales the visible grid and reorients labels",function()
        T.eq(ok(9,function()
            local f=Mixin(CreateFrame("Frame"),AuraFrameMixin)
            local container=Mixin(CreateFrame("Frame",nil,f),AuraContainerMixin)
            f.ignoreDisabledAurasForSize=true
            container.isHorizontal,container.addIconsToRight=true,true
            container.iconScale,container.iconStride,container.iconPadding=2,3,2
            local rows={}
            for i=1,3 do
                rows[i]=CreateFrame("Button",nil,container,"AuraButtonTemplate")
                rows[i].hasValidInfo=i~=2
            end
            container:UpdateGridLayout(rows,true)
            local anchor=container.currentGridLayoutInfo.anchor
            local initial=J(f:GetWidth(),f:GetHeight(),rows[1]:GetWidth(),(rows[1].Duration:GetPoint()))
            container.isHorizontal=false
            container:UpdateGridLayout(rows,true)
            return J(initial,anchor==container.currentGridLayoutInfo.anchor,f:GetWidth(),f:GetHeight(),(rows[1].Duration:GetPoint()))
        end,client),"returned [128|84|30|TOP|true|124|128|LEFT]")
    end)
end

for _,client in ipairs({ERA,FOREVER}) do
    local label="plate preview gaps: "..(client==ERA and "era " or "forever ")
    test(label.."show and hide reuse the driver pool and detach preview overrides",function()
        T.eq(ok(9,function()
            local driver=NamePlateDriverFrame
            local token=NamePlateConstants.PREVIEW_UNIT_TOKEN
            local icon=100
            IconDataProviderMixin.GetRandomIcon=function() icon=icon+1; return icon end
            local panel=CreateFrame("Frame",nil,UIParent,"NamePlatePreviewTemplate")
            local plate=panel.NamePlate
            plate:OnShow()
            local unit=plate.UnitFrame
            plate:OnShow()
            local before=J(driver:GetNamePlateForUnit(token)==plate,driver.pools:GetNumActive(),unit.unit,plate.previewIconTexture,icon,
                unit.AurasFrame.explicitAuraList:Size(),unit.AurasFrame.explicitPlayerAurasSetting,unit.AurasFrame.explicitAurasFrameShown)
            plate:Hide()
            plate:OnHide()
            local after=J(driver:IsScriptNamePlateRegistered(token),driver.pools:GetNumActive(),plate.UnitFrame==nil,
                unit.AurasFrame.explicitAuraList==nil,unit.UpdateNameOverride==nil,plate:GetPreviewText()==PREVIEW)
            plate:Show()
            local reused=plate.UnitFrame==unit
            plate:Hide()
            return J(before,after,reused,driver.pools:GetNumActive())
        end,client),"returned [true|1|player|101|107|6|false|true|false|0|true|true|true|true|true|0]")
    end)
    test(label.."explicit classifications, friendly and hostile labels, threat and simulated cast",function()
        T.eq(ok(9,function()
            local panel=CreateFrame("Frame",nil,UIParent,"NamePlatePreviewTemplate")
            local p=panel.NamePlate
            p:OnShow()
            local u=p.UnitFrame
            p:OnNamePlateInfoChanged()
            local elite=u.ClassificationFrame.explicitClassification
            p:ToggleEnemyNPCAuraDisplay()
            local hostile=panel.Preview:GetText()==UNIT_NAMEPLATES_PREVIEW_ENEMY_NPC
            p:ToggleEnemyPlayerAuraDisplay()
            local enemy=panel.Preview:GetText()==UNIT_NAMEPLATES_PREVIEW_ENEMY_PLAYER
            p:ToggleFriendlyPlayerAuraDisplay()
            local friendly=panel.Preview:GetText()==UNIT_NAMEPLATES_PREVIEW_FRIENDLY_PLAYER
            p:ToggleSimplifiedType(Enum.NamePlateSimplifiedType.FriendlyNpc)
            local npc=panel.Preview:GetText()==UNIT_NAMEPLATES_PREVIEW_FRIENDLY_NPC
            p:ToggleSimplifiedType(Enum.NamePlateSimplifiedType.Minion)
            local minion=u.explicitIsMinion
            p:OnNamePlateThreatDisplayChanged()
            local threat=J(u.explicitIsMinion==nil,u.explicitThreatSituation,u.explicitAggroFlash,
                panel.Preview:GetText()==UNIT_NAMEPLATES_PREVIEW_ENEMY_NPC)
            local bar=u.CastBarsContainer.castBar
            p:ShowPreviewNamePlateCastBar()
            local cast=J(bar.casting,bar.maxValue,bar.Text:GetText()==UNIT_NAMEPLATES_SPELL_NAME_PREVIEW)
            p:HidePreviewNamePlateCastBar()
            local hidden=not bar:IsShown()
            p:OnHide()
            p:ShowPreviewNamePlateCastBar()
            return J(elite,hostile,enemy,friendly,npc,minion,threat,cast,hidden)
        end,client),"returned [elite|true|true|true|true|true|true|3|true|true|true|3|true|true]")
    end)
end

for _,client in ipairs({ERA,FOREVER}) do
    local label="icon provider gaps: "..(client==ERA and "era " or "forever ")
    test(label.."spellbook icons drive preview casts and auras without a supplied provider",function()
        T.eq(ok(9,function(ctx)
            ctx.character({spellbook={tabs={{spells={{id=71,icon=33221},{id=72,icon=33221}}}}}})
            local t=IconDataProviderIconType
            local p=CreateAndInitFromMixin(IconDataProviderMixin,IconDataProviderExtraType.Spellbook,true)
            local initial=J(p:GetNumIcons(),p:GetIconByIndex(2),p:GetIndexOfIcon(33221),p:GetRandomIcon())
            p:SetIconTypes({t.Item})
            local onlyItems=J(p:GetNumIcons(),p:ShouldShowExtraIcons())
            p:SetIconTypes()
            local panel=CreateFrame("Frame",nil,UIParent,"NamePlatePreviewTemplate")
            local plate=panel.NamePlate
            plate:OnShow()
            plate:ShowPreviewNamePlateCastBar()
            local unit=plate.UnitFrame
            local preview=J(plate.previewIconTexture,unit.CastBarsContainer.castBar.Icon:GetTexture(),
                unit.AurasFrame.explicitAuraList[6].icon)
            plate:OnHide()
            return J(initial,onlyItems,p:GetNumIcons(),preview)
        end,client),"returned [2|33221|2|33221|1|false|2|33221|33221|33221]")
    end)
    test(label.."measured macro icon lists feed the full picker",function()
        T.eq(ok(9,function()
            local spells,items={},{}
            GetLooseMacroIcons(spells)
            GetLooseMacroItemIcons(items)
            GetMacroIcons(spells)
            GetMacroItemIcons(items)
            local p=CreateAndInitFromMixin(IconDataProviderMixin,IconDataProviderExtraType.None,false)
            local check=J(p:GetNumIcons()==1+#spells+#items,p:GetIconByIndex(2)==tonumber(spells[1]),
                p:GetIconByIndex(#spells+2)==tonumber(items[1]))
            p:Release()
            return check
        end,client),"returned [true|true|true]")
    end)
    test(label.."flyout slots skip unknown spells and add talent icons",function()
        T.eq(ok(9,function()
            local function item(i) return i==1 and "FLYOUT" or "FUTURESPELL",14 end
            local function icon(i) return i+100 end
            if GetSpellTabInfo then
                GetNumSpellTabs=function() return 1 end
                GetSpellTabInfo=function() return "Test",1,0,2 end
                GetSpellBookItemInfo,GetSpellBookItemTexture=item,icon
                GetSpellTexture=function(id) return id+200 end
                GetNumTalents=function(i) return i==1 and 1 or 0 end
            else
                C_SpellBook.GetNumSpellBookSkillLines=function() return 1 end
                C_SpellBook.GetSpellBookSkillLineInfo=function() return {itemIndexOffset=0,numSpellBookItems=2} end
                C_SpellBook.GetSpellBookItemType,C_SpellBook.GetSpellBookItemTexture=item,icon
                C_Spell.GetSpellTexture=function(id) return id+200 end
            end
            C_SpecializationInfo.GetTalentInfo=function() return {icon=333} end
            GetFlyoutInfo=function() return "Test",nil,2,true end
            GetFlyoutSlotInfo=function(_,i) return i,nil,i==2 end
            local p=CreateAndInitFromMixin(IconDataProviderMixin,IconDataProviderExtraType.Spellbook,true)
            return J(p:GetNumIcons(),p:GetIndexOfIcon(101)~=nil,p:GetIndexOfIcon(102)==nil,
                p:GetIndexOfIcon(201)==nil,p:GetIndexOfIcon(202)~=nil,p:GetIndexOfIcon(333)~=nil)
        end,client),"returned [4|true|true|true|true|true]")
    end)
    test(label.."requested icon order, loose textures, file IDs and shared cache lifetime",function()
        T.eq(ok(9,function()
            local t=IconDataProviderIconType
            local loads=0
            GetLooseMacroIcons=function(list) list[#list+1]="SPELL_TEST" end
            GetLooseMacroItemIcons=function(list) list[#list+1]="123" end
            GetMacroIcons=function(list) loads=loads+1; list[#list+1]=789 end
            GetMacroItemIcons=function(list) list[#list+1]="ITEM_TEST" end
            local p=CreateAndInitFromMixin(IconDataProviderMixin,IconDataProviderExtraType.None,false,{t.Item,t.Spell})
            local q=CreateAndInitFromMixin(IconDataProviderMixin,IconDataProviderExtraType.None,false,{t.Spell})
            local initial=J(p:GetNumIcons(),p:GetIndexOfIcon(134400),p:GetIconForSaving(1),p:GetIconByIndex(2),
                p:GetIconForSaving(3),p:GetIconByIndex(4),p:GetIndexOfIcon(789),p:GetIconByIndex(6))
            p:Release()
            local retained=J(q:GetNumIcons(),q:GetIconForSaving(2),loads)
            q:Release()
            local cleared=q:GetNumIcons()
            q:Init(IconDataProviderExtraType.None,false)
            local refreshed=q:GetIconForSaving(2)
            q:Release()
            return J(initial,retained,cleared,refreshed,loads)
        end,client),"returned [5|1|INV_MISC_QUESTIONMARK|123|ITEM_TEST|INTERFACE\\ICONS\\SPELL_TEST|5|nil|3|SPELL_TEST|1|1|SPELL_TEST|2]")
    end)
    test(label.."equipment and visible transmog extras are unique, empty icon pools stay distinct",function()
        T.eq(ok(9,function(ctx)
            ctx.character({equipment={[1]={id=12640,texture=133070},[5]={id=12641,texture=133070}}})
            local types=IconDataProviderExtraType
            local p=CreateAndInitFromMixin(IconDataProviderMixin,types.Equipment,true)
            local equipped=J(p:GetNumIcons(),p:GetIconForSaving(2))
            p:SetIconTypes({IconDataProviderIconType.Spell})
            local hidden=p:GetNumIcons()
            TransmogFrame=CreateFrame("Frame")
            function TransmogFrame:GetViewedOutfitIcons() return {111,111} end
            TransmogFrame:Hide()
            local q=CreateAndInitFromMixin(IconDataProviderMixin,types.Transmog,true)
            local empty=J(q:GetNumIcons(),(q:GetRandomIcon())==q:GetIconByIndex(1))
            TransmogFrame:Show()
            q:Init(types.Transmog,true)
            return J(equipped,hidden,empty,q:GetNumIcons(),q:GetIconForSaving(2))
        end,client),"returned [2|133070|1|1|"..(client==ERA and "false" or "true").."|2|111]")
    end)
end
test("icon provider gaps: forever wrapping skips the placeholder in both directions",function()
    T.eq(ok(9,function()
        local p=CreateAndInitFromMixin(IconDataProviderMixin,IconDataProviderExtraType.None,true)
        local only=p:GetIconByWrappedIndex(5)==p:GetIconByIndex(1)
        p.extraIconType=IconDataProviderExtraType.Spellbook
        p.extraIcons={100,200,300}
        return J(only,p:GetIconByWrappedIndex(1),p:GetIconByWrappedIndex(5),p:GetIconByWrappedIndex(-1))
    end,FOREVER),"returned [true|300|100|100]")
end)

local function sceneCamera()
    local c={clicks=0,wheels=0,activated=0,deactivated=0}
    function c:SetOwningScene(scene) self.scene=scene end
    function c:OnActivated() self.activated=self.activated+1 end
    function c:OnDeactivated() self.deactivated=self.deactivated+1 end
    function c:OnMouseDown(button) self.clicks=self.clicks+1 end
    function c:OnMouseUp(button) self.clicks=self.clicks+1 end
    function c:OnMouseWheel(delta) self.wheels=self.wheels+delta end
    function c:AdjustYaw(a,b,inc) self.yaw=J(a,b,inc) end
    function c:OnUpdate(dt) self.elapsed=dt end
    function c:SynchronizeCamera() self.synced=true end
    function c:SetRightMouseButtonXMode(value,force) self.panX=force and value end
    function c:SetRightMouseButtonYMode(value,force) self.panY=force and value end
    function c:GetCameraType() return self.kind end
    function c:ApplyFromModelSceneCameraInfo(info,transition,modification)
        self.kind,self.transition,self.modification=info.cameraType,transition,modification
    end
    return c
end
for _,client in ipairs({ERA,FOREVER}) do
    local label="model scene gaps: "..(client==ERA and "era " or "forever ")
    test(label.."camera ownership, activation, yaw direction and input variants",function()
        T.eq(ok(9,function()
            local function run(template)
                local scene=CreateFrame("ModelScene",nil,UIParent,template)
                local cam=sceneCamera()
                scene:AddCamera(cam)
                scene:OnMouseDown("LeftButton")
                local down=scene:IsLeftMouseButtonDown()
                scene:OnMouseUp("LeftButton")
                scene:OnMouseWheel(2)
                return J(down,scene:IsLeftMouseButtonDown(),cam.clicks,cam.wheels)
            end
            local s=CreateFrame("ModelScene",nil,UIParent,"ModelSceneMixinTemplate")
            local a,b=sceneCamera(),sceneCamera()
            s:AddCamera(a)
            s:AddCamera(b)
            s:SetActiveCamera(b)
            s:SetActiveCamera(b)
            s:AdjustCameraYaw("left",.2)
            s:OnUpdate(.3)
            s:StopCameraYaw()
            s:SynchronizeActiveCamera()
            local before=J(a.scene==s,a.activated,a.deactivated,b.activated,b.yaw,b.elapsed,b.synced,s.yawDirection)
            s:ReleaseAllCameras()
            return J(before,b.deactivated,b.scene==nil,s:HasActiveCamera(),run("ModelSceneMixinTemplate"),
                run("NoZoomModelSceneMixinTemplate"),run("NoCameraControlModelSceneMixinTemplate"))
        end,client),"returned [true|1|1|1|-1|-1|0.2|0.3|true|nil|1|true|false|true|false|2|2|true|false|2|0|false|false|0|0]")
    end)
    test(label.."actor normalization waits for loading and releases callbacks",function()
        T.eq(ok(9,function()
            local actor=CreateFromMixins(ModelSceneActorMixin)
            local count=0
            function actor:IsLoaded() return self.loaded end
            function actor:GetActiveBoundingBox() return 0,0,0,.9984,1.121,4.236 end
            function actor:SetScale(scale) self.scale=scale end
            actor:SetRequestedScale(3)
            actor:SetNormalizedScaleAggressiveness(.5)
            actor:SetOnSizeChangedCallback(function(a) assert(a==actor); count=count+1 end)
            actor:SetOnModelLoadedCallback(function(a) assert(a==actor); count=count+10 end)
            actor:OnUpdate()
            local waiting=actor.scaleDirty
            actor.loaded=true
            actor:OnModelLoaded()
            actor:OnUpdate()
            actor:SetRequestedScale(3)
            actor:OnUpdate()
            actor:OnReleased()
            return J(waiting,actor.scale,count,actor.scaleDirty,actor:GetOnModelLoadedCallback()==nil,actor:GetOnSizeChangedCallback()==nil)
        end,client),"returned [true|2|11|nil|true|true]")
    end)
    test(label.."stock orbit camera accepts fixture coordinates and pooled releases clear actor records",function()
        T.eq(ok(9,function(ctx)
            ctx.state({modelInfo={scenes={{modelSceneType=1,modelCameraIDs={1},modelActorsIDs={1}}},
                actors={{modelActorID=1,position={x=1,y=1,z=1},yaw=0,pitch=0,roll=0,scriptTag="player"}},
                cameras={{cameraType="OrbitCamera",target={x=1,y=2,z=3},zoomedTargetOffset={x=0,y=0,z=2},
                    yaw=0,pitch=0,roll=0,zoomedYawOffset=0,zoomedPitchOffset=0,zoomedRollOffset=0,
                    minZoomDistance=4,maxZoomDistance=12,zoomDistance=8,flags=0}}}})
            local s=CreateFrame("ModelScene",nil,UIParent,"ModelSceneMixinTemplate")
            s:SetFromModelSceneID(1,nil,true)
            local c=s:GetActiveCamera()
            local prev=J(c:GetCameraType(),s:GetNumActiveActors(),c:GetTarget())
            local a=s:CreateActorFromScene(1)
            local before=ctx.state().modelInfo.activeActors[a]
            s:ReleaseActor(a)
            return J(prev,before,ctx.state().modelInfo.activeActors[a]==nil,s:GetActorByTag("player")==nil,s:GetNumActiveActors())
        end,client),"returned [OrbitCamera|0|1|2|3|1|true|true|0]")
    end)
    test(label.."player fallback, rider scaling, delayed animation and projected drop shadows",function()
        T.eq(ok(9,function(ctx)
            local s=CreateFrame("ModelScene",nil,UIParent,"ModelSceneMixinTemplate")
            local a,log={},{}
            function a:SetModelByUnit(unit) self.unit=unit end
            function a:SetRequestedScale(scale) self.scale=scale end
            function a:SetAnimation(_,_,speed) log[#log+1]=tostring(speed) end
            function a:GetPosition() return 2,4,6 end
            function a:GetScale() return self.scale end
            function s:Project3DPointTo2D(x,y,z) return x,y,1 end
            s.tagToActor["player-rider"]=a
            local mount={CalculateMountScale=function() return 2 end}
            function mount:AttachToMount(rider,id,kit) self.ok=rider==a and id==4 and kit==7 end
            local fallback=s:GetPlayerActor(nil,false,"Orc",2)==a
            s:AttachPlayerToMount(mount,4,false,false,7)
            s:AddOrUpdateDropShadow(a,2)
            local shadow=s:GetOrAcquireDropShadow(a)
            s:ShowAndAnimateActors({["player-rider"]={startDelay=1,duration=2,speed=3}},function() log[#log+1]="done" end)
            ctx.advance(1)
            ctx.advance(2)
            return J(fallback,a.unit,a.scale,mount.ok,shadow:IsShown(),shadow:GetScale(),table.concat(log,","))
        end,client),"returned [true|player|0.5|true|true|2|0,3,0,done]")
    end)
    test(label.."transition reuses tagged actors and cameras and removes unmatched actors",function()
        T.eq(ok(9,function(ctx)
            local function actor(id,tag)
                return {scriptTag=tag,modelActorID=id,modelActorDisplayID=9,position={x=1,y=2,z=3},yaw=0,pitch=0,roll=0}
            end
            ctx.state({modelInfo={scenes={
                [1]={modelSceneType=1,modelCameraIDs={1},modelActorsIDs={1,2}},
                [2]={modelSceneType=1,modelCameraIDs={2},modelActorsIDs={3}},
                [3]={modelSceneType=1,modelCameraIDs={},modelActorsIDs={}}},
                actors={actor(1,"player"),actor(2,"other"),actor(3,"player")},
                displays={[9]={scale=2,alpha=.5,animation=0,animationVariation=0,animSpeed=1}},
                cameras={{scriptTag="main",cameraType="TestCamera"},{scriptTag="main",cameraType="TestCamera"}}}})
            CameraRegistry:AddCameraFactory("TestCamera",sceneCamera)
            local s=CreateFrame("ModelScene",nil,UIParent,"PanningModelSceneMixinTemplate")
            s:SetFromModelSceneID(1)
            local p,c=s:GetActorByTag("player"),s:GetCameraByTag("main")
            local before=J(s:GetNumActiveActors(),p:GetRequestedScale(),math.floor(p:GetAlpha()*255+.5),s:GetActiveCamera()==c)
            s:TransitionToModelSceneID(2,5,6)
            s:TransitionToModelSceneID(3)
            local reset=false
            s:SetResetCallback(function(scene) reset=scene==s end)
            s:Reset()
            local after=J(s:GetNumActiveActors(),s:GetActorByTag("other")==nil,s:GetActorByTag("player")==p,
                s:GetCameraByTag("main")==c,c.transition,c.modification,c.panX==ORBIT_CAMERA_MOUSE_PAN_HORIZONTAL,
                c.panY==ORBIT_CAMERA_MOUSE_PAN_VERTICAL,ctx.state().modelInfo.activeScenes[s],reset)
            s:ClearScene()
            return J(before,after,s:GetNumActiveActors(),s:HasActiveCamera(),s:GetModelSceneID()==nil,ctx.state().modelInfo.activeScenes[s]==nil)
        end,client),"returned [2|2|128|true|1|true|true|true|5|6|true|true|2|true|0|false|true|true]")
    end)
end

local function talentButtonFixture(mixin,template)
    local node={type=Enum.TraitNodeType.Tiered,isVisible=true,isAvailable=true,meetsEdgeRequirements=true,
        canPurchaseRank=true,canRefundRank=true,ranksPurchased=1,activeRank=1,currentRank=1,maxRanks=2,
        activeEntry={entryID=11},entryIDs={11,12}}
    local owner={log={}}
    function owner:GetButtonAnimationStates() return {} end
    function owner:GetAndCacheNodeInfo() return node end
    function owner:GetAndCacheEntryInfo(id) return {type=Enum.TraitNodeEntryType.SpendCircle,definitionID=id+10,entryCost={{ID=1,amount=2}}} end
    function owner:GetAndCacheDefinitionInfo(id) return {overrideName="Def"..id,spellID=id,overrideIcon=100+id} end
    function owner:GetNodeCost() return {{ID=1,amount=3}} end
    function owner:CanAfford(cost) return cost[1].amount<=5 end
    function owner:IsInspecting() return not not self.inspect end
    function owner:IsLocked() return false end
    function owner:ShouldShowConfirmation() return self.confirm end
    function owner:ShouldHideSingleRankNumbers() return false end
    function owner:UpdateButtonFrameLevel(b) self.offset=b.frameLevelOffset end
    function owner:OnButtonNodeIDSet(_,old,id) self.from,self.to=old,id end
    function owner:OnButtonUpdateNodeInfo(id) self.updated=id end
    function owner:MarkEdgesDirty(b) self.dirty=b end
    function owner:PlaySelectSoundForButton() table.insert(self.log,"sound+") end
    function owner:PlayDeselectSoundForButton() table.insert(self.log,"sound-") end
    function owner:PurchaseRank(id) table.insert(self.log,"buy"..id) end
    function owner:RefundRank(id) table.insert(self.log,"sell"..id) end
    function owner:SetSelection(id,to,from) table.insert(self.log,J(id,to,from)) end
    function owner:UpdateSelections(_,allow,id) self.allowed,self.selection=allow,id end
    local b=CreateFrame("Button",nil,UIParent,template)
    if not template then
        Mixin(b,TalentDisplayMixin)
        b.Icon=b:CreateTexture()
        b.SpendText=b:CreateFontString(nil, nil, "GameFontNormal")
    end
    Mixin(b,mixin)
    b.spendTextShadows={b:CreateFontString(nil, nil, "GameFontNormal")}
    b:Init(owner)
    b:SetNodeID(42,true)
    return b,node,owner
end
for _,client in ipairs({ERA,FOREVER}) do
    local label="talent button gaps: "..(client==ERA and "era " or "forever ")
    test(label.."template precedence, icon and positioning helpers",function()
        T.eq(ok(9,function()
            local u,t,f=TalentButtonUtil,Enum.TraitNodeEntryType,Enum.TraitNodeFlag
            local n={type=Enum.TraitNodeType.Selection,flags=bit.bor(f.ShowMultipleIcons,f.ShowExpandedSelection)}
            local expanded=J(u.GetTemplateForTalentType(n,t.SpendSquare),u.GetSpecializedMixin(n)==TalentButtonSelectExpandedButtonMixin)
            n.flags=f.ShowMultipleIcons
            local split=J(u.GetTemplateForTalentType(n),u.GetSpecializedMixin(n)==TalentButtonSplitSelectMixin)
            n.type,n.flags=Enum.TraitNodeType.Tiered,f.ShowTierTrack
            local cap=u.GetTemplateForTalentType(n,t.SpendCapstoneSquare)
            local info={overrideIcon=123}
            local icons=J(J(u.CalculateIconTextureFromInfo(info,{iconElementID="atlas"})),J(u.CalculateIconTextureFromInfo(info)))
            local b=CreateFrame("Button")
            b:SetPoint("CENTER",UIParent,"CENTER")
            u.ApplyPosition(b,{GetPanOffset=function() return 3,5 end},150,270)
            local _,_,_,x,y=b:GetPoint()
            local state=u.BaseVisualState
            return J(expanded,split,cap,icons,x,y,u.GetHoverAlphaForVisualStyle(state.Locked),
                u.GetColorForBaseVisualState(state.Normal)==GREEN_FONT_COLOR)
        end,client),"returned [TalentButtonSelectExpandedTemplate|true|TalentButtonChoiceTemplate|true|TalentButtonCapstoneWithTrackSquareTemplate|atlas|true|123|false|12|-22|0.4|"..
            (client==ERA and "false" or "true").."]")
    end)
    test(label.."tiered costs and entry updates drive ranks, visual precedence and hidden hit targets",function()
        T.eq(ok(9,function()
            local b,n,f=talentButtonFixture(TalentButtonSpendMixin)
            b:FullUpdate()
            local start=J(b:GetNodeID(),b:GetEntryID(),b:GetDefinitionID(),b:GetName(),b:GetActiveIcon(),b:GetTraitCurrenciesCost()[1].amount,
                b.SpendText:GetText(),b.spendTextShadows[1]:GetText(),b:GetVisualState(),f.dirty==b,f.to,f.updated,f.offset)
            n.activeRank=2
            local maxed=b:CalculateVisualState()
            n.isDisplayError=true
            local err=b:CalculateVisualState()
            n.meetsEdgeRequirements=false
            local invalid=b:CalculateVisualState()
            n.subTreeID=5
            b:UpdateVisualState()
            local result=J(start,maxed,err,invalid,b:GetVisualState(),b:GetAlpha(),b:IsShown(),f.offset)
            b:OnRelease()
            return J(result,b:GetVisualState()==nil,b:GetEntryInfo()==nil)
        end,client),"returned [42|11|21|Def21|121|5|1|1|5|true|42|42|2|6|9|8|7|0|true|0|true|true]")
    end)
    test(label.."stock circle template receives the entry and updates its art",function()
        T.eq(ok(9,function()
            local b,n,f=talentButtonFixture(TalentButtonSpendMixin,"TalentButtonCircleTemplate")
            n.type=Enum.TraitNodeType.Single
            b:FullUpdate()
            return J(b:GetTalentFrame()==f,b:GetEntryID(),b:GetSpellID(),b:GetActiveIcon(),b:GetVisualState(),b.SpendText:GetText())
        end,client),"returned [true|11|21|121|5|1]")
    end)
    test(label.."tooltip ranks use copies and emit conditions before edge errors",function()
        T.eq(ok(9,function()
            local b,n,f=talentButtonFixture(TalentButtonSpendMixin)
            n.activeEntry.rank=1
            n.nextEntry={entryID=12,rank=2}
            n.ranksIncreased=2
            n.conditionIDs,n.groupIDs={20},{30}
            local log={}
            function f:AddConditionsToTooltip(_,conditions,spacer,groups)
                log[#log+1]=J(conditions[1],spacer,groups and groups[1])
            end
            function f:AddEdgeRequirementsToTooltip(_,id) log[#log+1]=tostring(id) end
            b:AddTooltipErrors(GameTooltip)
            local info=b:GetTooltipEntryInfo()
            return J(info.currEntryInfo.rank,info.nextEntryInfo.rank,n.activeEntry.rank,n.nextEntry.rank,table.concat(log,","))
        end,client),"returned [3|4|1|2|20|true|"..(client==ERA and "nil" or "30")..",42]")
    end)
    test(label.."spending respects confirmation, inspection and refund eligibility",function()
        T.eq(ok(9,function()
            local b,n,f=talentButtonFixture(TalentButtonSpendMixin)
            f.inspect=true
            b:OnClick("LeftButton")
            f.inspect=false
            b:OnClick("LeftButton")
            f.confirm=true
            b:OnClick("LeftButton")
            b:OnClick("RightButton")
            n.ranksPurchased=0
            b:OnClick("RightButton")
            return table.concat(f.log,",")
        end,client),"returned [sound+,buy42,buy42,sound-,sell42]")
    end)
    test(label.."choice changes update cached definitions and defer pending confirmations",function()
        T.eq(ok(9,function()
            local b,n,f=talentButtonFixture(TalentButtonSelectMixin)
            local initial=J(f.allowed,f.selection,b:GetSelectedEntryID(),b:GetSpellID())
            b:SetSelectedEntryID(12)
            b:SetSelectedEntryID(12)
            f.confirm=true
            b:SetSelectedEntryID(11)
            local changed=J(b:GetSelectedEntryID(),b:GetName())
            f.confirm=false
            b:OnClick("RightButton")
            return J(initial,changed,b:HasSelectedEntryID(),b:GetSelectedDefinitionInfo()==nil,table.concat(f.log,","))
        end,client),"returned [true|11|11|21|12|Def22|false|true|sound+,42|12|11,42|11|12,sound-,42|nil|12]")
    end)
end

local function talentChoiceFixture()
    local b,n,f=talentButtonFixture(TalentButtonSelectMixin)
    local get=f.GetAndCacheEntryInfo
    function f:GetAndCacheEntryInfo(id)
        local e=get(self,id)
        e.isAvailable,e.maxRanks=true,2
        return e
    end
    function f:GetSpecializedSelectionChoiceMixin(entry,kind) return TalentButtonUtil.GetSpecializedChoiceMixin(entry,kind) end
    function f:AcquireTalentDisplayFrame(kind,special,large)
        return Mixin(CreateFrame("Button",nil,UIParent,TalentButtonUtil.GetTemplateForTalentType(nil,kind,large)),special)
    end
    function f:ReleaseTalentDisplayFrame(button) button:Hide(); self.released=(self.released or 0)+1 end
    local frame=CreateFrame("Frame",nil,UIParent,"TalentSelectionChoiceFrameTemplate")
    frame:Hide()
    frame:SetTalentFrame(f)
    frame:SetSelectionOptions(b,n.entryIDs,true,11,f:GetNodeCost())
    frame:Show()
    return frame,b,n,f
end
for _,client in ipairs({ERA,FOREVER}) do
    local label="talent choice gaps: "..(client==ERA and "era " or "forever ")
    test(label.."template builds, refreshes and releases choices and handles outside clicks",function()
        T.eq(ok(9,function()
            local frame,b,n,f=talentChoiceFixture()
            local a,c=unpack(frame.selectionFrameArray)
            assert(a.artSet.normal=="talents-node-choiceflyout-circle-gray")
            assert(c.artSet.spendFont=="SystemFont22_Shadow_ThickOutline")
            local start=J(frame:GetSelectionCount(),a:GetParent()==frame,c.layoutIndex,a:GetSpellID(),c:GetSpellID(),
                a.SpendText:GetText(),c.SpendText:GetText(),c:GetCombinedCost()[1].amount,c:CanAffordChoice())
            frame:UpdateSelectionOptions(false,12,{{ID=1,amount=4}})
            local update=J(a:CalculateSpendText(),c.isCurrentSelection,c:CanAffordChoice(),c:CanSelectChoice())
            frame:SetSelectionOptions(b,{11,12,13,14,15,16},true,11,f:GetNodeCost())
            local layout=J(f.released,frame:GetHorizontalSelectionPositionForIndex(1),frame:GetHorizontalSelectionPositionForIndex(3),
                frame:GetHorizontalSelectionPositionForIndex(5),frame:GetHorizontalSelectionPositionForIndex(6),frame:IsEventRegistered("GLOBAL_MOUSE_UP"))
            frame:OnEvent("GLOBAL_MOUSE_UP")
            return J(start,update,layout,frame:IsShown(),frame:IsEventRegistered("GLOBAL_MOUSE_UP"))
        end,client),"returned [2|true|2|21|22|1|0|5|true||true|false|false|2|1|2|3|3|true|nil|false|false|nil]")
    end)
    test(label.."buy current, block inspection, select alternate and refund",function()
        T.eq(ok(9,function()
            local frame,b,n,f=talentChoiceFixture()
            local a,c=unpack(frame.selectionFrameArray)
            a:OnClick("LeftButton")
            f.inspect=true
            c:OnClick("LeftButton")
            local before=J(frame:IsShown(),b:GetSelectedEntryID(),a:CanRefundRank(),c:CalculateVisualState()==TalentButtonUtil.BaseVisualState.Disabled)
            f.inspect=false
            c:OnClick("LeftButton")
            local after=J(frame:IsShown(),b:GetSelectedEntryID(),c:CanRefundRank())
            frame.dialogStyle=false
            frame:Show()
            c:OnClick("RightButton")
            return J(before,after,b:HasSelectedEntryID(),frame:IsShown(),table.concat(f.log,","))
        end,client),"returned [true|11|false|true|false|12|true|false|true|sound+,buy42,sound+,42|12|11,sound-,42|nil|12]")
    end)
    test(label.."alternate ranks are independent of active entry, gated and error states",function()
        T.eq(ok(9,function()
            local frame,b,n,f=talentChoiceFixture()
            local a,c=unpack(frame.selectionFrameArray)
            n.entryIDToRanksIncreased={[12]=2}
            n.activeEntry.rank=1
            local active=a:GetTooltipEntryInfoInternal()
            active.currEntryInfo.rank=4
            local alt,extra=c:GetTooltipEntryInfoInternal()
            a.entryInfo.isDisplayError=true
            b.visualState=TalentButtonUtil.BaseVisualState.Gated
            frame:UpdateVisualState()
            local shown=J(n.activeEntry.rank,alt.currEntryInfo.entryID,alt.currEntryInfo.rank,alt.ranksPurchased,extra,c.SpendText:GetText(),
                a:GetVisualState()==TalentButtonUtil.BaseVisualState.DisplayError,c:GetVisualState()==b.visualState)
            function f:AddCostToTooltip(_,cost) self.amount=cost[1].amount end
            c:AddTooltipCost(GameTooltip)
            return J(shown,f.amount)
        end,client),"returned [1|12|0|0|2|2|true|true|5]")
    end)
end

for _,client in ipairs({ERA,FOREVER}) do
    local label="action button gaps: "..(client==ERA and "era " or "forever ")
    test(label.."small button initializes icon, overlays, cooldown and grid flags",function()
        T.eq(ok(9,function()
            local b=CreateFrame("CheckButton","CTSmallAction",UIParent,"SmallActionButtonTemplate")
            b:SetAttribute("showgrid",2)
            local grid=b:GetShowGrid()
            b:SetAttribute("showgrid",0)
            local _,target,_,x,y=b.cooldown:GetPoint(1)
            return J(b.NormalTexture:GetWidth(),b.AutoCastOverlay:GetWidth(),b.IconMask:GetWidth(),grid,b:GetShowGrid(),
                b.cooldown:GetNumPoints(),target==b.icon,x,y)
        end,client),"returned [35|"..(client==ERA and "26" or "31").."|45|true|false|2|true|1.7|-1.7]")
    end)
    test(label.."template follows action page, clears stale icon and unregisters slot watchers",function()
        T.eq(ok(9,function(ctx)
            ctx.character({actionbars={[1]={type="spell",id=78,texture=12345,count=7,current=true}}})
            local b=CreateFrame("CheckButton","CTAction",UIParent,"ActionBarButtonTemplate")
            b:SetID(1)
            b:OnEvent("UPDATE_BINDINGS")
            local old=J(b:GetPagedID(),b:HasAction(),b:MatchesActiveButtonSpellID(78),b.icon:GetTexture(),b.Count:GetText(),
                b:GetChecked(),b.bindingAction,b:GetAttribute("typerelease"))
            local w=ActionBarButtonUsableWatcherFrame
            w:OnEvent("ACTION_USABLE_CHANGED",{{slot=1,usable=false,noMana=true}})
            local r,g,blue=b.icon:GetVertexColor()
            b:SetAttribute("actionpage",2)
            b:UpdateAction()
            local changed=J(b.action,b.icon:IsShown(),b:GetChecked(),b.Count:GetText(),w.actions[1][b]==nil,w.actions[13][b]==b)
            b:Hide()
            local hidden=w.actions[13][b]==nil
            b:Show()
            return J(old,r,g,blue,changed,hidden,w.actions[13][b]==b)
        end,client),"returned [1|true|true|12345|7|true|ACTIONBUTTON1|actionrelease|0.50196078431373|0.50196078431373|1|13|false|false||true|true|true|true]")
    end)
    test(label.."dirty state, range and flash update routing",function()
        T.eq(ok(9,function(ctx)
            ctx.character({actionbars={[2]={type="spell",id=78,texture=12345}}})
            local b=CreateFrame("CheckButton","CTFlash",UIParent,"ActionBarButtonTemplate")
            b:SetID(2)
            b:UpdateAction()
            b.HotKey:SetText(RANGE_INDICATOR)
            b.HotKey:Hide()
            ActionBarButtonRangeCheckFrame:OnEvent("ACTION_RANGE_CHECK_UPDATE",2,false,true)
            local tick=ActionBarButtonUpdateFrame
            b:StartFlash()
            b.Flash:Hide()
            tick:OnUpdate(0.01)
            local start=J(b:IsFlashing(),tick.frames[b]==b,b.Flash:IsShown(),b.HotKey:IsShown())
            b:StopFlash()
            b:OnEvent("PET_BAR_UPDATE")
            local dirty=b.flashDirty
            tick:OnUpdate(0.01)
            return J(start,dirty,b.flashDirty==nil,b.Flash:IsShown(),tick.frames[b]==nil)
        end,client),"returned [1|true|true|true|true|true|false|true]")
    end)
    test(label.."page lookup and active, disabled and stance status priority",function()
        T.eq(ok(9,function(ctx)
            ctx.character({actionbars={[25]={type="spell",id=78}}})
            local u=ActionButtonUtil
            local get=u.GetActionBarsForSpell or u.GetMkbActionBarsForSpell
            local status=u.GetActionBarStatusFromBars or u.GetActionBarStatusFromMkbBars
            local bars=get(78,true,true)
            local notify={stance={barType=u.ActionBarType.BonusBar,isActive=false}}
            local bonus=status(notify)
            notify[1]={barType=u.ActionBarType.MultiActionBar,isActive=false}
            local disabled=status(notify)
            notify[2]={isActive=true}
            return J(u.GetPageForSlot(12),u.GetPageForSlot(13),bars[3].barType,status(nil),bonus,disabled,status(notify),
                u.GetActionBarStatusForSpell(nil),u.GetActionButtonBySpellID("78")==nil)
        end,client),"returned [1|2|2|2|3|4|1|1|true]")
    end)
end

test("equipment manager gaps: packed locations preserve sentinel, player, bank and bag flags",function()
    T.eq(ok(9,function()
        local get=EquipmentManager_GetLocationData
        local worn,bag,bank,vault=get(0x10000b),get(0x300103),get(0x400007),get(0x600105)
        return J(next(get(-1))==nil,get(0).slot,get(1).slot,worn.slot,worn.isPlayer,worn.isBank,worn.isBags,
            bag.bag,bag.slot,bag.isPlayer,bag.isBags,bank.slot,bank.isBank,vault.bag,vault.slot,vault.isBags)
    end,FOREVER),"returned [true|0|1|11|true|false|false|1|3|true|true|7|true|6|5|true]")
end)

test("equipment manager gaps: locked set and casting block the swap, available set delegates once",function()
    T.eq(ok(9,function(ctx)
        local log=watch("EQUIPMENT_SWAP_FINISHED")
        local errors=0
        H.stub(UIErrorsFrame,"AddMessage",function(_,msg) if msg==ERR_CLIENT_LOCKED_OUT then errors=errors+1 end end)
        ctx.character({equipment={[11]={id=1234,locked=true}}})
        C_EquipmentSet.CreateEquipmentSet("Rings")
        local id=C_EquipmentSet.GetEquipmentSetID("Rings")
        EquipmentManager_EquipSet(id)
        ctx.character({equipment={[11]=1234}})
        local casting=true
        H.stub(_G,"UnitCastingInfo",function(unit) if casting and unit=="player" then return "Cast" end end)
        EquipmentManager_EquipSet(id)
        casting=false
        EquipmentManager_EquipSet(id)
        ctx.advance(0)
        return J(errors,table.concat(log,","))
    end,FOREVER),"returned [2|EQUIPMENT_SWAP_FINISHED|true|0]")
end)

test("equipment manager gaps: bag to empty slot, swap rings and unlock reservations",function()
    T.eq(ok(9,function(ctx)
        ctx.character({equipment={[11]={id=1234,equipLoc="INVTYPE_FINGER"}},bags={[0]={size=2,slots={
            [2]={id=1235,equipLoc="INVTYPE_FINGER",durability=5,maxDurability=10}}}}})
        local bag=EquipmentManager_EquipItemByLocation(0x300002,12)
        local id,_,_,count,d,max,_,_,_,_,_,tip=EquipmentManager_GetItemInfoByLocation(0x300002)
        local put=EquipmentManager_RunAction(bag)
        local first=J(id,count,d,max,type(tip),bag.type,put,bag.run,GetInventoryItemID("player",12),
            EQUIPMENTMANAGER_BAGSLOTS[0][2],EQUIPMENTMANAGER_INVENTORYSLOTS[12])
        local swap=EquipmentManager_EquipItemByLocation(0x10000c,11)
        local ok=EquipmentManager_RunAction(swap)
        local worn={EquipmentManager_GetItemInfoByLocation(0x10000b)}
        ctx.fire("ITEM_UNLOCKED",11)
        ctx.fire("ITEM_UNLOCKED",0,2)
        return J(first,swap.type,ok,worn[1],worn[15],GetInventoryItemID("player",12),
            EQUIPMENTMANAGER_INVENTORYSLOTS[11]==nil,EQUIPMENTMANAGER_BAGSLOTS[0][2]==nil,
            EquipmentManager_EquipItemByLocation(0x10000b,11)==nil)
    end,FOREVER),"returned [1235|1|5|10|function|1|true|true|1235|-2|-1|3|true|1235|true|1234|true|true|true]")
end)

test("equipment manager gaps: unequip skips full backpack and specialty bag, fails safely when full",function()
    T.eq(ok(9,function(ctx)
        ctx.character({equipment={[11]=1234,[12]=1235},bags={[0]={size=1,slots={[1]=118}},
            [1]={size=1,bagType=32},[2]={size=1}}})
        local errors=0
        H.stub(UIErrorsFrame,"AddMessage",function(_,msg) if msg==ERR_EQUIPMENT_MANAGER_BAGS_FULL then errors=errors+1 end end)
        local out=EquipmentManager_UnequipItemInSlot(11)
        local moved=EquipmentManager_RunAction(out)
        local full=EquipmentManager_RunAction(EquipmentManager_UnequipItemInSlot(12))
        return J(moved,out.type,out.bag,out.slot,C_Container.GetContainerItemID(2,1),
            EquipmentManager_UnequipItemInSlot(11)==nil,full==nil,errors,CursorHasItem(),GetInventoryItemID("player",12))
    end,FOREVER),"returned [true|2|2|1|1234|true|true|1|false|1235]")
end)

test("equipment manager gaps: combat defers gear removal and only open bank tabs accept overflow",function()
    T.eq(ok(9,function(ctx)
        ctx.state({bank={[0]={tabs={{ID=6,name="Gear"}}}}})
        ctx.character({equipment={[11]=1234,[12]=1235},bags={[0]={size=1,slots={[1]=118}},[6]={size=2}}})
        local combat=true
        H.stub(_G,"UnitAffectingCombat",function() return combat end)
        local action=EquipmentManager_UnequipItemInSlot(11)
        local deferred=J(EquipmentManager_RunAction(action),action.run==nil,GetInventoryItemID("player",11))
        combat=false
        ctx.fire("BANKFRAME_OPENED")
        local moved=EquipmentManager_RunAction(action)
        ctx.fire("BANKFRAME_CLOSED")
        local failed=EquipmentManager_RunAction(EquipmentManager_UnequipItemInSlot(12))
        return J(deferred,moved,action.bag,action.slot,C_Container.GetContainerItemID(6,1),failed==nil,
            GetInventoryItemID("player",12),CursorHasItem())
    end,FOREVER),"returned [true|true|1234|true|6|1|1234|true|1235|false]")
end)

for _,client in ipairs({ERA,FOREVER}) do
    local label="equipment manager gaps: "..(client==ERA and "era " or "forever ")
    test(label.."seeded set replaces worn gear and swaps rings without losing item identities",function()
        T.eq(ok(9,function(ctx)
            ctx.character({equipment={[1]={id=101,equipLoc="INVTYPE_HEAD"},[11]={id=201,equipLoc="INVTYPE_FINGER"},
                [12]={id=202,equipLoc="INVTYPE_FINGER"},[5]=305},
                bags={[0]={size=1,slots={[1]={id=102,equipLoc="INVTYPE_HEAD",durability=37,maxDurability=40}}}}})
            ctx.state({equipmentSets={{id=4,name="One",items={[1]=102,[11]=202,[12]=201,[5]=500},ignored={[5]=true}}}})
            local e=C_EquipmentSet
            local source=ItemLocation:CreateFromBagAndSlot(0,1)
            local dest=ItemLocation:CreateFromEquipmentSlot(1)
            local head,old=C_Item.GetItemGUID(source),C_Item.GetItemGUID(dest)
            local log=watch("EQUIPMENT_SWAP_FINISHED")
            local used=e.UseEquipmentSet(4)
            local _,_,_,equipped,n,worn=e.GetEquipmentSetInfo(4)
            ctx.advance(0)
            return J(used,equipped,n,worn,GetInventoryItemID("player",1),C_Container.GetContainerItemID(0,1),
                GetInventoryItemID("player",11),GetInventoryItemID("player",12),GetInventoryItemID("player",5),
                head~=nil and head==C_Item.GetItemGUID(dest),old==C_Item.GetItemGUID(source),
                e.GetItemLocations(4)[11]==0x10000b,table.concat(log,","))
        end,client),"returned [true|true|3|3|102|101|202|201|305|true|true|true|EQUIPMENT_SWAP_FINISHED|true|4]")
    end)
    test(label.."reject locked or incompatible gear before committing a partial swap",function()
        T.eq(ok(9,function(ctx)
            ctx.character({equipment={[1]=101,[11]=201},bags={[0]={size=3,slots={
                [1]={id=102,equipLoc="INVTYPE_HEAD"},[2]={id=202,equipLoc="INVTYPE_FINGER",locked=true},
                [3]={id=203,equipLoc="INVTYPE_TRINKET"}}}}})
            ctx.state({equipmentSets={{id=4,name="Locked",items={[1]=102,[11]=202}},
                {id=5,name="Wrong",items={[1]=102,[11]=203}}}})
            local log=watch("EQUIPMENT_SWAP_FINISHED")
            local locked=C_EquipmentSet.UseEquipmentSet(4)
            local incompatible=C_EquipmentSet.UseEquipmentSet(5)
            ctx.advance(0)
            return J(locked,incompatible,GetInventoryItemID("player",1),GetInventoryItemID("player",11),
                C_Container.GetContainerItemID(0,1),C_Container.GetContainerItemID(0,2),table.concat(log,","))
        end,client),"returned [false|false|101|201|102|202|EQUIPMENT_SWAP_FINISHED|false|4,EQUIPMENT_SWAP_FINISHED|false|5]")
    end)
end
test("equipment manager gaps: equip set moves worn ring into second slot and stows displaced ring",function()
    T.eq(ok(9,function(ctx)
        ctx.character({equipment={[11]={id=201,equipLoc="INVTYPE_FINGER"},[12]={id=202,equipLoc="INVTYPE_FINGER"}},
            bags={[0]={size=1,slots={[1]={id=203,equipLoc="INVTYPE_FINGER"}}}}})
        ctx.state({equipmentSets={{id=4,name="One",items={[11]=203,[12]=201}}}})
        EquipmentManager_EquipSet(4)
        return J(GetInventoryItemID("player",11),GetInventoryItemID("player",12),C_Container.GetContainerItemID(0,1))
    end,FOREVER),"returned [203|201|202]")
end)

test("Era unit frame gaps: civilian, vehicle skin, combo unit and known health follow unit state",function()
    T.eq(ok(9,function(ctx)
        ctx.character({player={maxHealth=240,vehicle=true,vehicleSkin=43,vehicleSkinType="Natural",ignoresVehicleComboPoints=true},
            target={name="Vendor",civilian=true,maxHealth=250}})
        local combo={unit="player"}
        ComboFrame_SetUnit(combo,"vehicle")
        local bar=CreateFrame("StatusBar")
        bar.UpdateTextString=function() end
        bar.unit="target"
        UnitFrameHealthBar_Update(bar,"target")
        local before=J(UnitIsCivilian("target"),UnitIsCivilian("focus"),UnitVehicleSkinType("player"),
            UnitVehicleSkin("player"),combo.unit,ShouldKnowUnitHealth("player"),bar.showPercentage)
        ctx.character({target={name="Guard",maxHealth=250,shouldKnowHealth=true}})
        UnitFrameHealthBar_Update(bar,"target")
        local after=J(UnitIsCivilian("target"),bar.showPercentage,ShouldKnowUnitHealth("focus"))
        VehicleExit()
        return J(before,after,UnitVehicleSkinType("player"))
    end,ERA),"returned [true|false|Natural|43|player|true|true|false|false|false|nil]")
end)

test("multicast gaps: Era combo cap resets stale points and chains shine fades",function()
    T.eq(ok(9,function()
        local f=CreateFrame("Frame")
        f.ComboPoints={}
        for i=1,4 do
            local p=CreateFrame("Frame",nil,f)
            p.Highlight,p.Shine=p:CreateTexture(),p:CreateTexture()
            f.ComboPoints[i]=p
        end
        local points,max=2,3
        H.stub(_G,"GetComboPoints",function() return points end)
        H.stub(_G,"UnitPowerMax",function(_,power) if power==Enum.PowerType.ComboPoints then return max end end)
        local fades={}
        H.stub(_G,"UIFrameFade",function(_,info) fades[#fades+1]=info.timeToFade; info.finishedFunc(info.finishedArg1) end)
        H.stub(_G,"UIFrameFadeOut",function(_,time) fades[#fades+1]=time end)
        ComboFrame_OnLoad(f)
        local before=J(f.maxComboPoints,f.ComboPoints[3]:IsShown(),f.ComboPoints[4]:IsShown(),table.concat(fades,","))
        max=2
        ComboFrame_OnEvent(f,"UNIT_ENTERED_VEHICLE","player")
        local change=J(f.unit,f.ComboPoints[3]:IsShown(),#fades)
        points=0
        ComboFrame_OnEvent(f,"UNIT_EXITED_VEHICLE","player")
        return J(before,change,f.unit,f:IsShown(),f.ComboPoints[1].Shine:GetAlpha())
    end,ERA),"returned [3|true|false|0.4,0.3,0.4,0.4,0.3,0.4|vehicle|false|6|player|false|0]")
end)
for _,client in ipairs({ERA,FOREVER}) do
    test("multicast gaps: "..(client==ERA and "era" or "forever").." assign and clear seeded totem actions only",function()
        T.eq(ok(9,function(ctx)
            ctx.character({player={actionBar={multiCastIndex=7},multiCastTotemSpells={[2]={40,41}}},
                actionbars={[1]={type="spell",id=78}}})
            local log=watch("ACTIONBAR_SLOT_CHANGED")
            SetMultiCastSpell(1,41)
            SetMultiCastSpell(78,41)
            SetMultiCastSpell(78,99)
            local assigned=J(GetActionInfo(78))
            SetMultiCastSpell(78,0)
            ctx.advance(0)
            return J(assigned,GetActionInfo(78)==nil,select(2,GetActionInfo(1))==78,table.concat(log,","))
        end,client),"returned [spell|41|spell|true|true|ACTIONBAR_SLOT_CHANGED|78,ACTIONBAR_SLOT_CHANGED|78]")
    end)
end
test("multicast gaps: slot flyout reuses buttons and stays open until explicit dismissal",function()
    T.eq(ok(9,function(ctx)
        ctx.character({player={actionBar={multiCastIndex=7},multiCastTotemSpells={[2]={40,41}}}})
        local f=MultiCastFlyoutFrame
        MultiCastActionBarFrame:Show()
        local parent=MultiCastSlotButton1
        parent:SetID(2)
        parent.actionButton={CalculateAction=function() return 74 end}
        MultiCastFlyoutFrame_ToggleFlyout(f,"slot",parent)
        local b=f.buttons[3]
        local start=J(f:IsShown(),f.type,#f.buttons,f.buttons[1].spellId,b.spellId,f:GetHeight())
        MultiCastFlyoutButton_OnClick(b)
        local closed=J(f:IsShown(),f.parent==nil,select(2,GetActionInfo(74))==41)
        MultiCastFlyoutFrame_ToggleFlyout(f,"slot",parent)
        MultiCastFlyoutFrame_LoadSlotSpells(f,2,40)
        MultiCastFlyoutFrame_OnLeave(f)
        MultiCastFlyoutFrame_OnUpdate(f,4)
        local left=f:IsShown()
        MultiCastFlyoutFrameCloseButton_OnClick(MultiCastFlyoutFrameCloseButton)
        return J(start,closed,b==f.buttons[3],b:IsShown(),left,f.closeCountdownSec==nil,f:IsShown())
    end,FOREVER),"returned [true|slot|3|0|41|100|false|true|true|true|false|true|true|false]")
end)
test("multicast gaps: active totem slots compact in priority order across known pages",function()
    T.eq(ok(9,function(ctx)
        ctx.character({player={actionBar={multiCastIndex=7},multiCastTotemSpells={[1]={40},[3]={42}},
            totems={[1]={name="Fire"},[3]={name="Water"}}}})
        H.stub(C_SpellBook,"IsSpellInSpellBook",function(id) return id==66842 or id==66844 or id==36936 end)
        local f=MultiCastActionBarFrame
        MultiCastActionBarFrame_OnEvent(f,"PLAYER_ENTERING_WORLD")
        local start=J(HasMultiCastActionBar(),f.numActiveSlots,f.currentPage,MultiCastSlotButton1:GetID(),MultiCastSlotButton2:GetID(),
            MultiCastSlotButton3:IsShown(),MultiCastRecallSpellButton.spellId,HasMultiCastActionPage(3))
        ChangeMultiCastActionPage(2)
        local skipped=f.currentPage
        MultiCastFlyoutFrame_ToggleFlyout(MultiCastFlyoutFrame,"page",MultiCastSummonSpellButton)
        MultiCastFlyoutButton_OnClick(MultiCastFlyoutFrame.buttons[2])
        local b=MultiCastSlotButton2.actionButton
        local page=J(f.currentPage,MultiCastActionPage1:IsShown(),MultiCastActionPage3:IsShown(),b==MultiCastActionButton10,b:GetID(),b.buttonIndex)
        f:MainActionBarStateOverridden(true)
        local hidden=not f:IsShown()
        f:MainActionBarStateOverridden(false)
        return J(start,skipped,page,hidden,f:IsShown(),b:CalculateAction())
    end,FOREVER),"returned [true|2|1|1|3|false|36936|66844|1|3|false|true|true|11|10|true|true|83]")
end)

for _,client in ipairs({ERA,FOREVER}) do
    local label="glow emitter gaps: "..(client==ERA and "era " or "forever ")
    test(label.."pool attaches one glow per target, stops it on release and restores dimensions",function()
        T.eq(ok(9,function()
            local fac,anims=GlowEmitterFactory,GlowEmitterMixin.Anims
            local a,b=CreateFrame("Frame"),CreateFrame("Frame")
            collectgarbage() -- the pool must hold its own private half
            fac:Show(a,anims.GreenGlow,0,0,54,32)
            local f=fac:GetExisting(a)
            fac:Show(a,anims.FadeAnim)
            local start=J(fac.pool:GetTemplate(),fac:HasExisting(a),f:GetParent()==a,f:GetWidth(),f:GetHeight(),
                f:GetPoint(1),f.GreenGlow:IsPlaying(),f.FadeAnim:IsPlaying(),fac.pool:GetNumActive())
            fac:SetShown(false,a)
            local released=J(fac:HasExisting(a),f:IsShown(),f.GreenGlow:IsPlaying())
            fac:SetShown(true,b,anims.FaintFadeAnim,nil,3)
            local other=fac:GetExisting(b)
            local left,target,_,x,y=other:GetPoint(1)
            local right,_,_,r=other:GetPoint(2)
            local result=J(start,released,other==f,other:GetParent()==b,other:GetWidth(),other:GetHeight(),left,target==b,x,y,right,r,
                other.FaintFadeAnim:IsPlaying())
            fac:Hide(b)
            return result
        end,client),"returned [GlowEmitterTemplate|true|true|54|32|CENTER|true|false|1|false|false|false|true|true|1|1|LEFT|true|-12|3|RIGHT|12|true]")
    end)
    test(label.."rejects missing animation and invalid playback without activating another group",function()
        T.eq(ok(9,function()
            local f=CreateFrame("Frame",nil,UIParent,"GlowEmitterTemplate")
            local ok1=pcall(GlowEmitterFactory.Show,GlowEmitterFactory,UIParent)
            local ok2=pcall(f.Play,f,99)
            f:Play(GlowEmitterMixin.Anims.NPE_RedButton_GreenGlow)
            return J(ok1,ok2,f.NPE_RedButton_GreenGlow:IsPlaying(),f.FadeAnim:IsPlaying())
        end,client),"returned [false|false|true|false]")
    end)
    test(label.."texture address modes independently wrap horizontal and vertical edges",function()
        T.eq(ok(9,function()
            local tex=CreateFrame("Frame"):CreateTexture()
            local k=TextureKitConstants
            SetTextureWithAddressModeOptions(tex,1248,false,k.AddressModeWrap,k.AddressModeClamp)
            local before=J(tex:GetTexture(),tex:GetHorizTile(),tex:GetVertTile())
            SetTextureWithAddressModeOptions(tex,1249,false,k.AddressModeClamp,k.AddressModeWrap)
            return J(before,tex:GetTexture(),tex:GetHorizTile(),tex:GetVertTile())
        end,client),"returned [1248|true|false|1249|false|true]")
    end)
end
test("glow emitter gaps: Era autocast sparkles travel the edges once per overlay and stop when disabled",function()
    T.eq(ok(9,function()
        local f=CreateFrame("Frame",nil,UIParent,"AutoCastOverlayTemplate")
        f:SetSize(40,40)
        local m=AutoCastOverlayManager
        f:ShowAutoCastEnabled(true)
        f:ShowAutoCastEnabled(true)
        m:OnUpdate(1)
        local _,target,edge,x,y=f.sparkles[1]:GetPoint()
        local start=J(#m.activeShines,#f.sparkles,f.sparkles[16]:IsShown(),target==f,edge,x,y,J(f.sparkles[1]:GetVertexColor()))
        m:OnUpdate(2)
        local _,_,nextEdge,x2,y2=f.sparkles[1]:GetPoint()
        m:OnUpdate(6)
        f:ShowAutoCastEnabled(false)
        m:OnUpdate(1)
        return J(start,nextEdge,x2,y2,#m.activeShines,m.autocastShineTimers[1],f.sparkles[16]:IsShown())
    end,ERA),"returned [1|16|true|true|TOPLEFT|20|0|0.94901960784314|0.94901960784314|0.32156862745098|1|TOPRIGHT|0|-20|0|1|false]")
end)
test("glow emitter gaps: Forever autocast animation follows visibility while remembering enable state",function()
    T.eq(ok(9,function()
        local f=CreateFrame("Frame",nil,UIParent,"AutoCastOverlayTemplate")
        f:ShowAutoCastEnabled(true)
        local active=J(f.Shine:IsShown(),f.Shine.Anim:IsPlaying())
        f:Hide()
        local hidden=J(f.autoCastEnabled,f.Shine:IsShown(),f.Shine.Anim:IsPlaying())
        f:Show()
        local resumed=f.Shine.Anim:IsPlaying()
        f:ShowAutoCastEnabled(false)
        return J(active,hidden,resumed,f.Shine:IsShown(),f.Shine.Anim:IsPlaying())
    end,FOREVER),"returned [true|true|true|false|false|true|false|false]")
end)
test("glow emitter gaps: Forever marching ants reuse parent keys, apply padding and refresh assets next frame",function()
    T.eq(ok(9,function(ctx)
        local p=CreateFrame("Frame")
        local f=MarchingAnts_CreateForTarget(p,nil,3,5,"Edges")
        local tl,target,_,x,y=f:GetPoint(1)
        local br,_,_,x2,y2=f:GetPoint(2)
        local anchors=J(p.Edges==f,MarchingAnts_CreateAsChildOf(p,nil,"Edges")==f,tl,target==p,x,y,br,x2,y2)
        f:Hide()
        f:Show()
        local played=J(f.MarchingAnim:IsPlaying(),f:IsEventRegistered("UI_SCALE_CHANGED"),f.Corners:IsShown())
        f:SetSpeed(-1)
        local paused=J(f:GetSpeed(),f.MarchingAnim:IsPaused())
        f:SetSpeed(2)
        f:SetLineThickness(4,6)
        f:SetCornersAsset("TestCorners")
        f:SetHorizontalAsset(1248)
        local dirty=f.dirty
        ctx.advance(0.1)
        local updates=J(dirty,f.dirty==nil,f.Top:GetTexture(),f.Corners:IsShown(),f.Left:GetWidth(),f.Bottom:GetHeight(),f.MarchingAnim:IsPlaying())
        f:Hide()
        return J(anchors,played,paused,updates,f:IsEventRegistered("DISPLAY_SIZE_CHANGED"),f.MarchingAnim:IsPlaying())
    end,FOREVER),"returned [true|true|TOPLEFT|true|-3|5|BOTTOMRIGHT|3|-5|true|true|false|0|true|true|true|1248|true|4|6|true|false|false]")
end)

for _,client in ipairs({ERA,FOREVER}) do
    test("world pin gaps: "..(client==ERA and "era" or "forever").." map check marks manual watches or the current automatic watch",function()
        T.eq(ok(9,function()
            local p=CreateFromMixins(WorldMap_WorldQuestPinMixin)
            p.questID,p.TrackedCheck=71,CreateFrame("Frame")
            local watch,tracked,refresh=1,72,0
            H.stub(WorldQuestPinMixin,"RefreshVisuals",function() refresh=refresh+1 end)
            if WorldMap_IsWorldQuestEffectivelyTracked then
                H.stub(C_QuestLog,"GetQuestWatchType",function() return watch==1 and Enum.QuestWatchType.Automatic or Enum.QuestWatchType.Manual end)
                H.stub(C_SuperTrack,"GetSuperTrackedQuestID",function() return tracked end)
            else
                H.stub(_G,"IsWorldQuestWatched",function() return true end)
                H.stub(_G,"IsWorldQuestHardWatched",function() return watch==2 end)
                H.stub(_G,"GetSuperTrackedQuestID",function() return tracked end)
            end
            p:RefreshVisuals()
            local old=p.TrackedCheck:IsShown()
            tracked=71
            p:RefreshVisuals()
            local selected=p.TrackedCheck:IsShown()
            watch,tracked=2,72
            p:RefreshVisuals()
            return J(old,selected,p.TrackedCheck:IsShown(),refresh)
        end,client),"returned [false|true|true|3]")
    end)
end
test("world pin gaps: Era world map scaling follows base pin setup",function()
    T.eq(ok(9,function()
        local p=CreateFromMixins(WorldMap_WorldQuestPinMixin)
        function p:SetScalingLimits(...) self.limits=J(...) end
        p:OnLoad()
        return J(p.limits,p.UpdateTooltip==p.OnMouseEnter)
    end,ERA),"returned [1|0.425|0.425|true]")
end)
test("world pin gaps: Forever quest classification, multiline account legend and empty data",function()
    T.eq(ok(9,function(ctx)
        ctx.character({quests={{id=71,title="Scout",classification=Enum.QuestClassification.Questline,isAccountQuest=true},
            {id=72,title="Simple"},questLines={{mapID=1,info={questID=71,questLineID=4,questLineName="Coast"}}}}})
        local q=QuestUtil
        local _,plain,atlas,size=q.GetQuestClassificationDetails(71,true)
        local _,text=q.GetQuestClassificationDetails(71)
        local lines=q.GetQuestLegendStrings(71)
        local label=CreateFrame("Frame"):CreateFontString(nil, nil, "GameFontNormal")
        function label:GetNumLines() return 2 end
        local shown=q.SetQuestLegendToFontString(71,label)
        return J(plain==QUEST_CLASSIFICATION_QUESTLINE,atlas,size,text:find("Coast",1,true)~=nil,#lines,
            shown,label:GetText()==table.concat(lines,"|n"),q.IsQuestActiveButNotComplete(71),q.IsQuestActiveButNotComplete(73),
            q.SetQuestLegendToFontString(72,label),q.GetQuestLegendStrings(72)==nil)
    end,FOREVER),"returned [true|questlog-storylineicon|20|true|2|true|true|true|false|false|true]")
end)
test("world pin gaps: Forever atlas selection handles world bosses, missing texture data and threat themes",function()
    T.eq(ok(9,function()
        H.stub(C_Texture,"GetAtlasInfo",function(name) if name~="worldquest-icon-dungeon" then return {width=22,height=21} end end)
        H.stub(C_QuestLog,"GetQuestDetailsTheme",function(id) if id==71 then return {poiIcon="custom"} end end)
        local q,t=QuestUtil,Enum.QuestTagType
        return J(J(q.GetWorldQuestAtlasInfo(71,{worldQuestType=t.Threat})),
            J(q.GetWorldQuestAtlasInfo(72,{worldQuestType=t.Normal,quality=Enum.WorldQuestQuality.Epic,isElite=true})),
            J(q.GetWorldQuestAtlasInfo(73,{worldQuestType=t.Dungeon})),q.GetThreatPOIIcon(72))
    end,FOREVER),"returned [custom|22|21|worldquest-icon-boss|22|21|Worldquest-icon|32|32|worldquest-icon-nzoth]")
end)
test("world pin gaps: Forever details select and toggle the popup for the same quest",function()
    T.eq(ok(9,function(ctx)
        ctx.character({quests={{id=71,title="Scout"}}})
        QuestUtil.OpenQuestDetails(71)
        local before=J(C_QuestLog.GetSelectedQuest(),QuestUtil.IsShowingQuestDetails(71),QuestUtil.IsShowingQuestDetails(72))
        QuestUtil.OpenQuestDetails(71)
        return J(before,QuestUtil.IsShowingQuestDetails(71))
    end,FOREVER),"returned [71|true|false|false]")
end)
local function navFixture()
    local f=Mixin(CreateFrame("Frame"),SuperTrackedFrameMixin)
    f.Icon,f.IconBorder,f.Arrow=f:CreateTexture(),f:CreateTexture(),f:CreateTexture()
    f.DistanceText=f:CreateFontString(nil, nil, "GameFontNormal")
    f:OnLoad()
    return f
end
test("world pin gaps: Forever navigation clamps to ellipse, restores distance and fades while switching",function()
    T.eq(ok(9,function(ctx)
        local target=CreateFrame("Frame","CTNavTarget")
        H.stub(WorldFrame,"GetCenter",function() return 0,0 end)
        H.stub(target,"GetCenter",function() return 600,0 end)
        H.stub(C_Navigation,"GetDistance",function() return 123.7 end)
        local nav={frameName="CTNavTarget",clamped=true,valid=true,state=Enum.NavigationState.Occluded}
        ctx.character({location={navigation=nav}})
        local f=navFixture()
        H.stub(f,"GetCenter",function() return 500,0 end)
        f:OnEvent("NAVIGATION_FRAME_CREATED")
        f:OnUpdate(0.1)
        local _,anchor,_,x,y=f:GetPoint()
        local clamped=J(f.navFrame==target,anchor==WorldFrame,x,y,f.Arrow:IsShown(),f.DistanceText:IsShown(),f:GetTargetAlphaBaseValue())
        nav.clamped=false
        ctx.character({location={navigation=nav}})
        f:OnUpdate(0.1)
        local straight=J(select(2,f:GetPoint())==target,f.Arrow:IsShown(),f.distance,f.DistanceText:IsShown(),f:GetTargetAlphaBaseValue())
        f:OnEvent("SUPER_TRACKING_CHANGED")
        local hidden=f:GetTargetAlpha()
        f:OnEvent("NAVIGATION_FRAME_DESTROYED")
        return J(clamped,straight,hidden,f.navFrame==nil,f:GetNumPoints())
    end,FOREVER),"returned [true|true|500|0|true|false|1|true|false|124|true|0.6|0|true|0]")
end)
test("world pin gaps: Forever destination ignores intermediate waypoints and clears final area pin once",function()
    T.eq(ok(9,function()
        local f=navFixture()
        local n,w=0,0
        H.stub(C_SuperTrack,"GetHighestPrioritySuperTrackingType",function() return Enum.SuperTrackingType.MapPin end)
        H.stub(C_SuperTrack,"GetSuperTrackedMapPin",function() return Enum.SuperTrackingMapPinType.AreaPOI,71 end)
        H.stub(C_SuperTrack,"ClearAllSuperTracked",function() n=n+1 end)
        H.stub(UIErrorsFrame,"AddExternalWarningMessage",function(_,msg) if msg==NAVIGATION_DESTINATION_REACHED_MESSAGE then w=w+1 end end)
        f:OnEvent("NAVIGATION_DESTINATION_REACHED",true)
        local before=n
        f:OnEvent("NAVIGATION_DESTINATION_REACHED",false)
        return J(before,n,w)
    end,FOREVER),"returned [0|1|1]")
end)

for _,template in ipairs({"ReputationEntryTemplate","ReputationSubHeaderTemplate"}) do
    test("reputation row gaps: "..template.." supports independent callbacks and unregister handles",function()
        T.eq(ok(9,function()
            local row=CreateFrame("Button",nil,UIParent,template)
            row:SetUndefinedEventsAllowed(true)
            local values={}
            local owner={}
            local handle=row:RegisterCallbackWithHandle("Changed",function(o,value)
                if o==owner then values[#values+1]=value end
            end,owner)
            local before=row:HasRegistrantsForEvent("Changed")
            row:TriggerEvent("Changed","A")
            handle:Unregister()
            row:TriggerEvent("Changed","B")
            return J(before,table.concat(values),row:HasRegistrantsForEvent("Changed"))
        end,FOREVER),"returned [true|A|false]")
    end)
end
test("reputation row gaps: friendship tooltip includes rank, account label, reaction progress and options",function()
    T.eq(ok(9,function(ctx)
        ctx.character({reputation={factions={{id=72,name="Town",accountWide=true,friendship={currentLevel=3,maxLevel=6}}}},
            gossip={friendship={friendshipFactionID=72,name="Town",standing=140,reactionThreshold=100,
                nextThreshold=200,text="Nearby",reaction="Pal"}}})
        local row=CreateFrame("Button",nil,UIParent,"ReputationEntryTemplate")
        GameTooltip:ClearLines()
        row:ShowFriendshipReputationTooltip(72,"ANCHOR_RIGHT",true)
        return J(GameTooltip:GetOwner()==row,GameTooltip:IsShown(),GameTooltipTextLeft1:GetText(),
            GameTooltipTextLeft2:GetText()==REPUTATION_TOOLTIP_ACCOUNT_WIDE_LABEL,GameTooltipTextLeft4:GetText(),
            GameTooltipTextLeft5:GetText(),GameTooltipTextLeft7:GetText()==REPUTATION_BUTTON_TOOLTIP_CLICK_INSTRUCTION)
    end,FOREVER),"returned [true|true|Town (3 / 6)|true|Nearby|Pal (40 / 100)|true]")
end)
test("reputation row gaps: faction friendship lookup separates gossip, current rank and unrelated factions",function()
    T.eq(ok(9,function(ctx)
        ctx.character({reputation={factions={{id=72,name="Town",friendship={standing=100,name="City",text="Area",
            reaction="Known",currentLevel=2,maxLevel=5}},{id=73,name="Other"}}},
            gossip={friendship={friendshipFactionID=74,standing=120,name="Port",text="Sea"}}})
        local g=C_GossipInfo
        local first=g.GetFriendshipReputation(72)
        first.standing=12
        local row=CreateFrame("Button",nil,UIParent,"ReputationSubHeaderTemplate")
        GameTooltip:ClearLines()
        row:ShowFriendshipReputationTooltip(72,"ANCHOR_LEFT",false)
        return J(first.friendshipFactionID,g.GetFriendshipReputation(72).standing,g.GetFriendshipReputation(73).friendshipFactionID,
            g.GetFriendshipReputation(74).standing,GameTooltipTextLeft1:GetText(),GameTooltipTextLeft4:GetText())
    end,FOREVER),"returned [72|100|0|120|City (2 / 5)|Known]")
end)
test("reputation row gaps: paragon tooltip wraps threshold and reuses a progress bar",function()
    T.eq(ok(9,function(ctx)
        ctx.character({reputation={factions={{id=72,name="Town",major={renownLevel=5,maxLevel=5},
            paragon={currentValue=245,threshold=100,rewardQuestID=777}}}}})
        GameTooltip:ClearLines()
        ReputationUtil.AddParagonRewardsToTooltip(GameTooltip,72)
        local pool=GameTooltip.progressBarPool
        local frame=pool:GetNextActive()
        local first=J(GameTooltipTextLeft1:GetText()==MAJOR_FACTION_MAX_RENOWN_REACHED,frame.Bar:GetValue(),
            frame.Bar.Label:GetText()==REPUTATION_PROGRESS_FORMAT:format(45,100))
        GameTooltip_ShowProgressBar(GameTooltip,0,80,25,"Next")
        local again=pool:GetNextActive()
        local after=J(pool:GetNumActive(),again==frame,again.Bar.Label:GetText(),again.Bar:GetValue())
        GameTooltip_ClearProgressBars(GameTooltip)
        return J(first,after,pool:GetNumActive())
    end,FOREVER),"returned [true|45|true|1|true|Next|25|0]")
end)
test("reputation row gaps: item, title and explicit reward text keep separate formats",function()
    T.eq(ok(9,function(ctx)
        ctx.character({titles={[3]={name="  Scout  ",known=true}}})
        local u=RenownRewardUtil
        local icon,name,fmt,desc=u.GetRenownRewardDisplayData({itemID=118},nop)
        local _,title=u.GetRenownRewardInfo({titleMaskID=3})
        local a,b,c=u.GetRenownRewardInfo({itemID=118,icon=31,name="Gift",description="Overrides"},nop)
        local _,raw=u.GetUnformattedRenownRewardInfo({titleMaskID=3})
        return J(icon,name,fmt==RENOWN_REWARD_ITEM_NAME_FORMAT,desc==RENOWN_REWARD_ITEM_DESCRIPTION,
            title==RENOWN_REWARD_TITLE_NAME_FORMAT:format("Scout"),raw,a,b,c,select("#",u.GetRenownRewardInfo(nil)))
    end,FOREVER),"returned [134829|Minor Healing Potion|true|true|true|Scout|31|Gift|Overrides|0]")
end)
test("reputation row gaps: landing summary includes next renown rewards until capped",function()
    T.eq(ok(9,function(ctx)
        ctx.character({reputation={factions={{id=72,name="Town",major={renownLevel=2,maxLevel=4,renownLevelThreshold=100,
            renownReputationEarned=18,rewards={[3]={{name="Map",icon=123}}}}},
            {id=73,name="Cap",major={renownLevel=4,maxLevel=4}}}}})
        local u=RenownRewardUtil
        GameTooltip:ClearLines()
        u.AddMajorFactionLandingPageSummaryToTooltip(GameTooltip,72)
        local start=J(GameTooltipTextLeft1:GetText(),GameTooltipTextLeft2:GetText()==MAJOR_FACTION_RENOWN_CURRENT_PROGRESS:format(18,100),
            GameTooltipTextLeft4:GetText()==MAJOR_FACTION_BUTTON_TOOLTIP_NEXT_REWARDS,
            GameTooltipTextLeft5:GetText()==CreateSimpleTextureMarkup(123,16,16).." Map")
        GameTooltip:ClearLines()
        u.AddMajorFactionLandingPageSummaryToTooltip(GameTooltip,73)
        local capped=J(GameTooltipTextLeft1:GetText(),GameTooltip:NumLines())
        GameTooltip:ClearLines()
        u.AddMajorFactionToTooltip(GameTooltip,72)
        return J(start,capped,GameTooltipTextLeft2:GetText()==RENOWN_LEVEL_LABEL:format(2))
    end,FOREVER),"returned [Town|true|true|true|Cap|1|true]")
end)

test("ping frame gaps: unit tokens and portrait versus resources",function()
    T.eq(ok(9,function()
        local f=Mixin(CreateFrame("Frame"),PingableType_UnitFrameMixin)
        f:SetAttribute("unit","player")
        local byAttr=f:GetTargetInfo().guid==UnitGUID("player")
        f.unit="missing"
        local missing=f:GetTargetInfo().guid==nil
        local over=false
        local p=CreateFromMixins(PingableType_PlayerUnitFrameMixin)
        p.unit="player"
        p.PlayerFrameContainer={PlayerPortrait={IsMouseOver=function() return over end}}
        local resource=p:GetTargetInfo()
        local wheel=p:GetAllowRadialWheel()
        over=true
        return J(byAttr,missing,f:GetIsPingable(),f:GetAllowRadialWheel(),resource.guid==UnitGUID("player"),
            resource.isPlayerResource,wheel,p:GetTargetInfo().isPlayerResource,p:GetAllowRadialWheel())
    end,FOREVER),"returned [true|true|true|true|true|true|false|false|true]")
end)

test("ping frame gaps: action receiver, macro validation and cooldown priority",function()
    T.eq(ok(9,function()
        local b=Mixin(CreateFrame("Button"),PingableType_ActionButtonMixin)
        local info={id=12,actionType="item"}
        function b:GetActionButtonInfo() return info end
        function b:HasAction() return info~=nil end
        b:UpdatePingAttributes()
        local attr,item=b:GetAttribute("ping-receiver"),b:GetTargetInfo().itemID
        info.actionType,info.subType="macro","spell"
        H.stub(C_ActionBar,"IsMacroActionWithShowTooltip",function(slot) return slot==3 end)
        local denied=b:GetIsPingable()
        b.action=3
        local macro=b:GetTargetInfo().spellID
        info=nil
        b:UpdatePingAttributes()
        local c=CreateFromMixins(PingableType_CooldownViewerItemMixin)
        function c:GetItemLocation() return self.location end
        function c:GetSpellCategory() return self.category end
        function c:GetSpellID() return 45 end
        c.category=32
        local category=c:GetTargetInfo().spellCategoryID
        c.category=nil
        return J(attr,item,denied,macro,b:GetAttribute("ping-receiver"),b:GetIsPingable(),b:GetAllowRadialWheel(),
            category,c:GetTargetInfo().spellID,c:GetAllowRadialWheel())
    end,FOREVER),"returned [true|12|false|12|nil|false|false|32|45|false]")
end)

test("ping frame gaps: macro data, toggles and disabled settings",function()
    T.eq(ok(9,function(ctx)
        local messages={}
        H.stub(ActionStatus,"DisplayMessage",function(_,v) messages[#messages+1]=v end)
        SetCVar("enablePings",1)
        SetCVar("pingTarget",0)
        PingUtil.SendMacroPing(2)
        PingUtil.TogglePingTarget()
        local mode=GetCVar("pingTarget")
        PingUtil.TogglePingTarget()
        SetCVar("enablePings",0)
        PingUtil.TogglePingTarget()
        return J(ctx.state().ping.lastPing.type,mode,GetCVar("pingTarget"),#messages,
            messages[1]==PING_TARGET_TOGGLED_ENVIRONMENT,messages[2]==PING_TARGET_TOGGLED_ALL)
    end,FOREVER),"returned [2|1|0|2|true|true]")
end)

test("ping frame gaps: protected template and existing raid and target icons",function()
    T.eq(ok(9,function(ctx)
        local allowed=pcall(CreateFrame,"Frame",nil,UIParent,"UnitPingIconFrameTemplate")
        local target=TargetFrame.TargetFrameContent.TargetFrameContentContextual.PingIconFrame
        TargetFrame.unit="player"
        local raid=CreateFrame("Button",nil,UIParent,"CompactUnitFrameTemplate").pingIconFrame
        local id=UnitGUID("player")
        raid:SetGUIDMatch(function(v) return v==id end)
        SetCVar("showPingsOnRaidFrames",0)
        ctx.fire("UNIT_PING_PIN_ADDED",id,"attack")
        local first=J(allowed,raid.IconFrame:IsShown(),target.IconFrame.Icon:GetAtlas())
        SetCVar("showPingsOnRaidFrames",1)
        ctx.fire("UNIT_PING_PIN_ADDED",id,"assist")
        ctx.fire("UNIT_PING_PIN_REMOVED","other")
        local second=J(raid.IconFrame:IsShown(),raid.IconFrame.BackgroundMarker:GetAtlas())
        ctx.fire("UNIT_PING_PIN_REMOVED",id)
        return J(first,second,target.IconFrame:IsShown(),raid.IconFrame:IsShown())
    end,FOREVER),"returned [false|false|Ping_Frame_attack|true|Ping_Frame_BG_assist|false|false]")
end)

test("ping frame gaps: raid restrictions and tutorial category lifecycle",function()
    T.eq(ok(9,function()
        local f=Mixin(CreateFrame("CheckButton"),RaidFrameManagerRestrictPingsButtonMixin)
        f.Text=f:CreateFontString(nil, nil, "GameFontNormal")
        f:OnShow()
        f:UpdateLabel()
        local listening=f:IsEventRegistered("GROUP_ROSTER_UPDATE")
        f:OnHide()
        SetCVar("pingCategoryTutorialShown",0)
        local category={}
        local mouse=false
        H.stub(InputUtil,"IsMKBUIEnabled",function() return mouse end)
        PingSystemInitializer(category)
        EventRegistry:TriggerEvent("Settings.CategoryChanged",category)
        mouse=true
        EventRegistry:TriggerEvent("Settings.CategoryChanged",{})
        local before=GetCVar("pingCategoryTutorialShown")
        EventRegistry:TriggerEvent("Settings.CategoryChanged",category)
        local active=SettingsPanel.activeCategoryTutorial
        PingSystemTutorial:Hide()
        return J(listening,f:IsEventRegistered("GROUP_ROSTER_UPDATE"),f.Text:GetText()==RAID_MANAGER_RESTRICT_PINGS_PARTY,
            before,GetCVar("pingCategoryTutorialShown"),active,SettingsPanel.activeCategoryTutorial)
    end,FOREVER),"returned [true|false|true|0|1|true|false]")
end)

test("reward row gaps: follower swaps title, troop, item and normal level",function()
    T.eq(ok(9,function()
        local f=CreateFrame("Frame",nil,UIParent,"GarrisonFollowerPortraitTemplate")
        local data={quality=Enum.GarrFollowerQuality.Title,portraitIconID=0,level=44,iLevel=99,
            followerTypeID=Enum.GarrisonFollowerType.FollowerType_6_0_GarrisonFollower}
        f:SetupPortrait(data)
        local title=J(f.PortraitRing:GetAtlas(),f.PortraitRingQuality:IsShown(),f.Level:GetText())
        data.isTroop,data.quality,data.portraitIconID=true,2,321
        f:SetupPortrait(data,true)
        local troop=J(f.Level:IsShown(),f.LevelBorder:IsShown(),f.PortraitRingQuality:IsShown())
        data.isTroop=false
        f:SetupPortrait(data,true)
        local ilvl=J(f.Level:GetText()==GARRISON_FOLLOWER_ITEM_LEVEL:format(99),f.LevelBorder:GetWidth())
        f:SetupPortrait(data)
        return J(title,troop,ilvl,f.Level:GetText(),f.LevelBorder:GetWidth(),f.Portrait:GetTexture())
    end,FOREVER),"returned [legionmission-portraitring-epicplus|false|44|false|false|true|true|70|44|58|321]")
end)

test("reward row gaps: recruit months, claim color, item and dressup reset",function()
    T.finally(H.snapshot())
    local source, env = H.uiSourceDir("forever"), nil
    H.stubClient({client=assert(H.clientSurface("forever",".")),widgets=true,gameData=true,level8=true,level9=true,
        uiSource=source,inspectUISource=source and function(_,scope) env=scope end})
    T.eq((function()
        local row=CreateFrame("Frame",nil,UIParent,"RecruitAFriendRewardTemplate")
        local b=row.Button
        local d={monthsRequired=2,monthCost=4,iconID=12,itemID=118,mountInfo={mountID=24},claimed=false}
        row:Setup(d,true,true)
        local locked=J(b.IconOverlay:IsShown(),b.IconBorder:IsDesaturated(),b.dressupReward,b.item:GetItemID(),
            row.Months.Text:GetText()==RAF_MONTHS:format(6),row.Months.Text:GetWidth())
        local mount
        H.stub(_G,"IsModifiedClick",function(key) return key=="DRESSUP" end)
        H.stub(_G,"DressUpMount",function(id) mount=id end)
        -- The stock click handler reads the UI source scope, which has its own DressUpMount.
        if env then H.stub(env,"DressUpMount",_G.DressUpMount) end
        b:OnClick()
        b:OnEnter()
        local tip=GameTooltip:GetOwner()==b and type(b.UpdateTooltip)=="function"
        b:OnLeave()
        d.claimed,d.repeatable,d.itemID,d.mountInfo=true,true,0,nil
        row:Setup(d,false,false)
        return J(locked,mount,tip,b.UpdateTooltip==nil,b.IconOverlay:IsShown(),b.CheckMark:IsShown(),b.dressupReward,b.item,
            row.Months.Text:GetText()==RAF_REPEATABLE_MONTHS:format(4),b.tooltipRightAligned)
    end)(),"true|true|true|118|true|220|24|true|true|false|true|false|nil|true|false")
end)

test("reward row gaps: recruit fanfare waits for flash and completes",function()
    T.eq(ok(9,function(ctx)
        local f=CreateFromMixins(RecruitAFriendRewardButtonWithFanfareMixin)
        local seen={}
        local function mark(v) return function() seen[#seen+1]=v end end
        f.ClaimFlashAnim={Stop=mark("stop"),Play=mark("play")}
        f.owningRecruitAFriendFrame={OnUnwrapFlashBegun=mark("notify")}
        f.ModelScene={StartUnwrapAnimation=function(_,cb) cb() end, Hide=mark("hide")}
        f:PlayClaimRewardFanfare()
        ctx.advance(0.7)
        local before=J(f:WaitingForFlash(),#seen)
        ctx.advance(0.2)
        return J(before,f:WaitingForFlash(),table.concat(seen,","))
    end,FOREVER),"returned [true|1|false|hide,stop,play,notify]")
end)

test("reward row gaps: conquest cap, season, tooltip and clear",function()
    T.eq(ok(9,function()
        local f=CreateFrame("Button",nil,UIParent,"PVPConquestRewardButton")
        local currency={maxQuantity=20,totalEarned=21}
        H.stub(C_CurrencyInfo,"GetCurrencyInfo",function(id) if id==Constants.CurrencyConsts.CONQUEST_CURRENCY_ID then return currency end end)
        local line
        H.stub(_G,"GameTooltip_AddColoredLine",function(_,v) line=v end)
        f:TryShowTooltip()
        local inactive=line==CONQUEST_REQUIRES_PVP_SEASON and EmbeddedItemTooltip:IsShown()
        f:HideTooltip()
        H.stub(_G,"ConquestFrame_HasActiveSeason",function() return true end)
        f:Setup()
        f:OnEnter()
        local full=J(f.CheckMark:IsShown(),f.Ring:IsDesaturated(),f.Icon:GetAlpha(),line==CONQUEST_PVP_WEEK_CONQUEST_COMPLETE)
        f:OnLeave()
        currency.totalEarned=19
        f:Setup()
        f:TryShowTooltip()
        local partial=J(f.CheckMark:IsShown(),f.Ring:IsDesaturated(),line==CONQUEST_PVP_WEEK_NO_CONQUEST)
        f.questID=22
        f:SetTooltipAnchor("TOP")
        f:HideTooltip()
        f:Clear()
        return J(inactive,full,partial,f.questID,f.Icon:GetAlpha(),f.questTooltipAnchor,EmbeddedItemTooltip:IsShown())
    end,FOREVER),"returned [true|true|true|0.2|true|false|false|true|nil|1|TOP|false]")
end)

test("reward row gaps: banner queue exclusivity, stop and resume",function()
    T.eq(ok(9,function()
        local seen={}
        local f={PlayBanner=function(_,v) seen[#seen+1]=v end,StopBanner=function() seen[#seen+1]="stop" end,
            ResumeBanner=function(_,v) seen[#seen+1]="resume"..v end}
        TopBannerManager_Show(f,"A")
        TopBannerManager_Show(f,"B")
        TopBannerManager_Show(f,"B",function(a,b) return a.data==b.data end)
        TopBannerManager_LoadingScreenEnabled()
        TopBannerManager_LoadingScreenDisabled()
        TopBannerManager_BannerFinished()
        local busy=not TopBannerManager_IsIdle()
        TopBannerManager_BannerFinished()
        return J(table.concat(seen,","),busy,TopBannerManager_IsIdle())
    end,FOREVER),"returned [A,stop,resumeA,B|true|true]")
end)

test("reward row gaps: renown rewards clear missing icons and pause on hover",function()
    T.eq(ok(9,function()
        local f=Mixin(CreateFrame("Frame"),CovenantRenownToastMixin)
        local rewards={{name="One",icon=12,toastDescription="A"},{name="Two",toastDescription="B"}}
        H.stub(C_CovenantSanctumUI,"GetRenownRewardsForLevel",function() return rewards end)
        f.RewardIconMouseOver=CreateFrame("Frame",nil,f)
        f.RewardIcon,f.RewardIconRing,f.RewardDescription=f:CreateTexture(),f:CreateTexture(),f:CreateFontString(nil, nil, "GameFontNormal")
        f:SetupRewardVisuals(2,3)
        local icon=J(f.RewardIcon:GetTexture(),f.RewardIcon:GetWidth(),f.RewardDescription:GetText())
        f.bannerData={covenantID=2,renownLevel=3}
        local paused=0
        f.ShowAnim={HoldAlpha={IsPlaying=function() return true end,Pause=function() paused=paused+1 end}}
        f:OnMouseEnter()
        f:OnHoldAnimStarted()
        local owner=GameTooltip:GetOwner()==f.RewardIconMouseOver
        rewards={}
        f:SetupRewardVisuals(2,4)
        return J(icon,paused,owner,f.RewardIcon:GetWidth(),f.RewardIconRing:IsShown(),f.RewardIconMouseOver:IsShown(),
            (f.RewardDescription:GetText() or "")=="")
    end,FOREVER),"returned [12|52|A|nB|2|true|1|false|false|true]")
end)

test("reward row gaps: renown milestone, swirl and cleanup",function()
    T.eq(ok(9,function()
        local f=Mixin(CreateFrame("Frame"),CovenantCelebrationBannerMixin,CovenantRenownToastMixin)
        f:OnLoad()
        local registered=f:IsEventRegistered("COVENANT_SANCTUM_RENOWN_LEVEL_CHANGED")
        H.stub(C_Covenants,"GetActiveCovenantID",function() return 3 end)
        H.stub(C_Covenants,"GetCovenantData",function(id) if id==3 then return {textureKit="NightFae",name="Fae"} end end)
        H.stub(C_CovenantSanctumUI,"GetRenownRewardsForLevel",function() return {} end)
        H.stub(C_CovenantSanctumUI,"GetRenownLevels",function() return {{},{isMilestone=true},{}} end)
        local sound,played,swirls
        H.stub(_G,"PlaySound",function(id) sound=id end)
        f.ShowAnim={Play=function() played=true end,Stop=function() played=false end}
        f.IconSwirlModelScene=CreateFrame("Frame",nil,f)
        function f.IconSwirlModelScene:ClearEffects() swirls={} end
        function f.IconSwirlModelScene:AddDynamicEffect(effect) swirls[#swirls+1]=effect.effectID end
        f.Icon=CreateFrame("Frame",nil,f)
        f.Icon.Tex=f.Icon:CreateTexture()
        for k in ("GlowLineTop GlowLineTopAdditive GlowLineTopBottom ToastBG Stars1 Stars2 RewardIcon RewardIconRing"):gmatch("%S+") do
            f[k]=f:CreateTexture()
        end
        f.RewardIconMouseOver=CreateFrame("Frame",nil,f)
        f.RewardDescription,f.RenownLabel=f:CreateFontString(nil, nil, "GameFontNormal"),f:CreateFontString(nil, nil, "GameFontNormal")
        f:SetScript("OnHide",f.OnHide)
        f:OnEvent("COVENANT_SANCTUM_RENOWN_LEVEL_CHANGED",1,0)
        local skipped=TopBannerManager_IsIdle()
        f:OnEvent("COVENANT_SANCTUM_RENOWN_LEVEL_CHANGED",2,1)
        local banner=J(f.bannerData.name,played,sound,table.concat(swirls,","))
        f:StopBanner()
        return J(registered,skipped,banner,played,#swirls,TopBannerManager_IsIdle())
    end,FOREVER),"returned [true|true|Fae|true|172646|93,96|false|0|true]")
end)

test("collection row gaps: fixture changes remove and restore illusion slots",function()
    T.eq(ok(9,function(ctx)
        local function hand() return TransmogUtil.GetTransmogLocation(16,Enum.TransmogType.Illusion)~=nil end
        local first=hand()
        ctx.state({transmog={outfitSlots={[12]={canHaveIllusions=false}}}})
        local second=hand()
        ctx.state({transmog=false})
        return J(first,second,hand())
    end,FOREVER),"returned [true|false|true]")
end)

test("collection row gaps: linked shoulders, hands, lookup and detached transmog data",function()
    T.eq(ok(9,function(ctx)
        local u,t=TransmogUtil,Enum.TransmogType
        ctx.state({transmog={outfitSlots={[1]={slotName="SHOULDERSLOT",collectionType=12}}}})
        local first=u.GetTransmogLocation("SHOULDERSLOT",t.Appearance,false)
        local second=u.GetTransmogLocation(3,t.Appearance,true)
        local hand=u.GetTransmogLocation(16,t.Illusion)
        local off=u.GetTransmogLocation("SECONDARYHANDSLOT",t.Appearance)
        local data=second:GetData()
        data.slotID=7
        local category=first:GetArmorCategoryID()
        ctx.state({transmog={outfitSlots={[1]={slotName="SHOULDERSLOT",collectionType=13}}}})
        InitializeSlotLocationInfo()
        return J(first:GetSlot(),second:GetSlot(),category,first:GetArmorCategoryID(),first:IsEqual(second),second:IsSecondary(),
            second:GetSlotID(),second:GetType(),second:GetLookupKey(),hand:IsMainHand(),hand:IsIllusion(),hand:IsEitherHand(),
            u.GetCorrespondingHandTransmogLocation(hand):IsAppearance(),off:IsOffHand(),off:IsEqual(u.CreateTransmogLocation(17,t.Appearance)),
            u.IsValidTransmogSlotID(2),u.GetItemLocationFromTransmogLocation(off):GetEquipmentSlot())
    end,FOREVER),"returned [1|2|12|13|false|true|3|0|301|true|true|true|true|true|true|false|17]")
end)

test("collection row gaps: equipped source fallback and pending transmog override",function()
    T.eq(ok(9,function()
        local none=Constants.Transmog.NoTransmogID
        local info={baseSourceID=33,baseVisualID=11,appliedSourceID=none,pendingSourceID=none,itemSubclass=3}
        H.stub(C_Transmog,"GetSlotVisualInfo",function() return info end)
        local loc=TransmogUtil.CreateTransmogLocation(16,Enum.TransmogType.Appearance)
        local a=TransmogUtil.GetInfoForEquippedSlot(loc)
        info.pendingSourceID,info.pendingVisualID=44,22
        local b=TransmogUtil.GetInfoForEquippedSlot(loc)
        return J(a.appliedSourceID,a.selectedVisualID,b.appliedSourceID,b.selectedSourceID,b.selectedVisualID,b.itemSubclass)
    end,FOREVER),"returned [33|11|33|44|22|3]")
end)

test("collection row gaps: azerite equipment, bag and selected tier",function()
    T.eq(ok(9,function(ctx)
        local u=AzeriteUtil
        local tiers={{azeritePowerIDs={11,12}},{azeritePowerIDs={13}}}
        ctx.character({equipment={[1]=92,[2]=21,[3]=92},bags={[0]={slots={92}}}})
        ctx.state({azerite={level=5,empoweredItems={[92]={tiers=tiers}}}})
        local slots={}
        for id,loc in u.EnumerateEquipedAzeriteEmpoweredItems() do slots[id]=loc:GetEquipmentSlot() end
        local chosen
        local source={GetAllTierInfo=function() return tiers end,IsPowerSelected=function(_,id) return id==chosen end}
        local empty=u.HasSelectedAnyAzeritePower(source)
        chosen=13
        return J(slots[1],slots[2],slots[3],u.AreAnyAzeriteEmpoweredItemsEquipped(),u.DoEquippedItemsHaveUnselectedPowers(),
            u.GetEquippedItemsUnselectedPowersCount(),u.DoesBagContainAnyAzeriteEmpoweredItems(0),u.FindAzeritePowerTier(source,13),
            empty,u.HasSelectedAnyAzeritePower(source),u.GetSelectedAzeritePowerInTier(source,2),u.IsAzeriteItemLocationBankTab({bagID=5}))
    end,FOREVER),"returned [1|nil|3|true|true|2|true|2|nil|true|13|true]")
end)

test("collection row gaps: azerite requirements ignore other classes and matching specs",function()
    T.eq(ok(9,function()
        local specs={{classID=1,specID=11},{classID=2,specID=12},{classID=1,specID=13}}
        H.stub(C_AzeriteEmpoweredItem,"GetSpecsForPower",function() return specs end)
        H.stub(_G,"UnitClass",function() return "test","TEST",1 end)
        H.stub(C_SpecializationInfo,"GetSpecializationInfo",function() return 10 end)
        H.stub(_G,"GetSpecializationInfoByID",function(id) return id,"Spec"..id end)
        local line=AzeriteUtil.GenerateRequiredSpecTooltipLine(5)
        specs[3].specID=10
        return J(line==REQUIRES_OR_SPECIALIZATIONS:format("Spec11","Spec13"),AzeriteUtil.GenerateRequiredSpecTooltipLine(5)==nil)
    end,FOREVER),"returned [true|true]")
end)

test("collection row gaps: timerunning season defaults, expansion and icon spacing",function()
    T.eq(ok(9,function()
        local u=TimerunningUtil
        local season=Constants.TimerunningConsts.TIMERUNNING_SEASON_PANDARIA
        H.stub(C_TimerunningUI,"GetActiveTimerunningSeasonID",function() return season end)
        H.stub(_G,"PlayerIsTimerunning",function() return true end)
        local first=u.GetTimerunningExpansion()
        season=Constants.TimerunningConsts.TIMERUNNING_SEASON_LEGION
        local second=u.GetTimerunningExpansion()
        season=91
        return J(first,second,u.GetTimerunningExpansion(),u.GetTimerunningBannerHeaderText()=="",u.GetTimerunningChoiceDesc()=="",
            u.TimerunningEnabledForPlayer(),u.AddLargeIcon("A")==CreateAtlasMarkup("timerunning-glues-icon",12,12).." A",
            u.AddSmallIcon("A")==CreateAtlasMarkup("timerunning-glues-icon",12,12).."A",
            u.AddTinyIcon("A")==CreateAtlasMarkup("timerunning-glues-icon-small",9,12).."A")
    end,FOREVER),"returned [4|6|0|true|true|true|true|true|true]")
end)

test("collection row gaps: warband ownership, contextual favorites, filters and stale selection",function()
    T.eq(ok(9,function(ctx)
        local api=C_WarbandScene
        ctx.state({account={warbandScenes={available=true,randomEntryID=21,entries={
            [4]={name="Camp",quality=2,textureKit="camp",source="Find",description="Desc",owned=true},
            [5]={name="Tower",quality=2,textureKit="tower",source="Quest"},
            [21]={name="Random",quality=2,textureKit="random",owned=true},
        }}}})
        local f=CreateFrame("Button",nil,UIParent,"WarbandSceneTemplate")
        local log=watch("WARBAND_SCENE_FAVORITES_UPDATED")
        local click,count=nil,0
        H.stub(MenuUtil,"CreateContextMenu",function(owner,build)
            count=count+1
            build(owner,{SetTag=function() end,CreateButton=function(_,label,cb) click=cb end})
        end)
        f:Init({warbandSceneID=5})
        f:OnMouseUp("RightButton",true)
        f:OnEnter()
        local locked=J(f.Icon:IsDesaturated(),GetAppropriateTooltip():GetOwner()==f)
        f:OnLeave()
        f:Init({warbandSceneID=21})
        f:OnMouseUp("RightButton",true)
        f:Init({warbandSceneID=4})
        local row=api.GetWarbandSceneEntry(4)
        row.name="mutated"
        f:OnMouseUp("RightButton",false)
        f:OnMouseUp("RightButton",true)
        click()
        f:UpdateWarbandSceneData()
        local found=api.SearchWarbandSceneEntries({favoritesOnly=true,ownedOnly=true})
        local state=J(count,f.Name:GetText(),f.Icon:GetAtlas(),f.SlotFavorite:IsShown(),f:GetIsFavorite(),#found,found[1])
        f:Init({warbandSceneID=999})
        return J(locked,state,f:GetWarbandSceneID(),f:GetIsOwned(),api.WarbandScenesAvailable(),#log)
    end,FOREVER),"returned [true|true|1|Camp|camp|true|true|1|4|nil|nil|true|1]")
end)

test("class power gaps: Era has no class power bar mixin",function()
    T.eq(ok(9,function() return type(rawget(_G,"ClassPowerBar")) end,ERA),"returned [nil]")
end)

test("class power gaps: unit and token filtering preserve handled status",function()
    T.eq(ok(9,function()
        local owner=CreateFrame("Frame")
        local bar=Mixin(CreateFrame("Frame",nil,CreateFrame("Frame",nil,owner)),ClassPowerBar)
        local fallback=bar:GetUnit()
        owner.unit="party1"
        local inherited=bar:GetUnit()
        bar.unit="player"
        local n=0
        function bar:UpdatePower() n=n+1 end
        bar:SetPowerTokens("RAGE","MANA")
        local first=bar:OnEvent("UNIT_POWER_FREQUENT","player","MANA")
        bar:SetPowerTokens("ENERGY")
        local ignored=bar:OnEvent("UNIT_POWER_FREQUENT","player","MANA")
        local other=bar:OnEvent("UNIT_POWER_FREQUENT","party1","ENERGY")
        local valid=bar:OnEvent("UNIT_POWER_FREQUENT","player","ENERGY")
        bar:OnEvent("UNIT_DISPLAYPOWER","party1")
        bar:OnEvent("PLAYER_ENTERING_WORLD")
        return J(fallback,inherited,bar:GetUnit(),first,ignored,other,valid,n,bar:UsesPowerToken("RAGE"),bar:OnEvent("BAG_UPDATE"))
    end,FOREVER),"returned [player|party1|player|true|true|false|true|4|nil|false]")
end)

test("class power gaps: class and spec gate subscriptions through talent changes",function()
    T.eq(ok(9,function(ctx)
        ctx.character({player={class="WARRIOR"},talents={selectedSpec=1,tabs={{id=71},{id=72}}}})
        local bar=Mixin(CreateFrame("Frame"),ClassPowerBar)
        bar.unit,bar.class,bar.spec="player","MAGE",1
        local updates={}
        function bar:UpdatePower() updates[#updates+1]=tostring(self:IsShown()) end
        bar:SetPowerTokens("RAGE")
        bar:SetScript("OnEvent",bar.OnEvent)
        bar:OnLoad()
        local inactive=J(bar:IsShown(),bar:IsEventRegistered("PLAYER_TALENT_UPDATE"))
        bar.class="WARRIOR"
        local active=J(bar:Setup(),PlayerFrame.classPowerBar==bar,bar:IsEventRegistered("UNIT_POWER_FREQUENT"))
        ctx.fire("UNIT_POWER_FREQUENT","player","RAGE")
        bar.spec=2
        ctx.fire("PLAYER_TALENT_UPDATE")
        local hidden=J(bar:IsShown(),bar:IsEventRegistered("PLAYER_TALENT_UPDATE"),bar:IsEventRegistered("UNIT_POWER_FREQUENT"),
            bar:IsEventRegistered("PLAYER_ENTERING_WORLD"),bar:IsEventRegistered("UNIT_DISPLAYPOWER"))
        bar.spec=nil
        ctx.fire("PLAYER_TALENT_UPDATE")
        return J(inactive,active,hidden,table.concat(updates,","))
    end,FOREVER),"returned [false|false|nil|true|true|true|player|false|true|false|false|false|nil|true,false,true]")
end)

test("class power gaps: tooltip scripts require both title and text",function()
    T.eq(ok(9,function()
        local bar=Mixin(CreateFrame("Frame"),ClassPowerBar)
        bar:SetTooltip("Energy","Spend energy")
        bar:GetScript("OnEnter")(bar)
        local shown=J(GameTooltip:GetOwner()==bar,GameTooltip:IsShown(),GameTooltip:NumLines())
        bar:GetScript("OnLeave")(bar)
        bar:SetTooltip("Energy",nil)
        return J(shown,GameTooltip:IsShown(),bar:GetScript("OnEnter"),bar:GetScript("OnLeave"))
    end,FOREVER),"returned [true|true|2|false|nil|nil]")
end)

test("class power gaps: visible fades resume current alpha and hidden textures snap",function()
    T.eq(ok(9,function()
        local bar=Mixin(CreateFrame("Frame"),ClassPowerBar)
        local tex=bar:CreateTexture()
        local function group()
            return {AlphaAnim={SetFromAlpha=function(self,v) self.from=v end},
                Stop=function(self) self.playing=false tex:SetAlpha(0) end,
                Play=function(self) self.playing=true end}
        end
        local frame={Fadein=group(),Fadeout=group()}
        local function byte(v) return math.floor(v*255+.5) end
        tex:SetAlpha(.25)
        bar:TurnOn(frame,tex,1)
        local first=J(frame.on,frame.Fadein.playing,byte(frame.Fadein.AlphaAnim.from),byte(tex:GetAlpha()))
        bar:TurnOff(frame,tex,0)
        local second=J(frame.on,frame.Fadein.playing,frame.Fadeout.playing,byte(frame.Fadeout.AlphaAnim.from))
        tex:Hide()
        bar:TurnOn(frame,tex,.75)
        local third=J(frame.Fadein.playing,frame.Fadeout.playing,byte(tex:GetAlpha()))
        bar:TurnOff(frame,tex,1)
        local unchanged=tex:GetAlpha()
        bar:TurnOff(frame,tex,.5)
        return J(first,second,third,byte(unchanged),byte(tex:GetAlpha()))
    end,FOREVER),"returned [true|true|64|64|false|false|true|64|false|false|191|191|128]")
end)

for _,client in ipairs({"era","forever"}) do
    local label="message history gaps: "..client.." "
    local function messageClient()
        T.finally(H.snapshot())
        local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,
            level8=true,level9=true,uiSource=H.uiSourceDir(client)})
        st.onUIFailure=function(path) error(path) end
        return CreateFrame("ScrollingMessageFrame",nil,UIParent)
    end
    test(label.."circular writes, exhaustion, resizing and iteration order",function()
        messageClient()
        local b=CreateCircularBuffer(3)
        T.ok(b:IsEmpty())
        T.eq(b:RemoveIf(function() return true end),false)
        T.eq(b:PushFront(2),1)
        T.eq(b:PushBack(1),1)
        T.eq(b:PushFront(3),3)
        T.eq(b:PushBack(0),nil)
        T.eq(b:PushFront(4),1)
        T.eq(b:GetEntryAtIndex(0),nil)
        T.eq(b:GetEntryAtIndex(4),nil)
        local newest,oldest={},{}
        for _,v in b:EnumerateIndexedEntries() do newest[#newest+1]=v end
        for _,v in b:ReverseEnumerateIndexedEntries() do oldest[#oldest+1]=v end
        T.same(newest,{4,3,2})
        T.same(oldest,{2,3,4})
        b:SetMaxNumElements(2)
        T.eq(b:GetEntryAtIndex(2),3)
        b:SetMaxNumElements(5)
        T.eq(b:GetEntryAtIndex(1),4)
        T.ok(b:RemoveIf(function(v) return v==3 end))
        T.eq(b:GetNumElements(),1)
        b:Clear()
        T.eq(b:GetNumElements(),0)
    end)
    test(label.."backfill, sparse metadata, transforms and independent history",function()
        local f=messageClient()
        T.ok(IsScrollingMessageFrame(f))
        T.eq(f:GetMaxLines(),120)
        f:SetMaxLines(3)
        f:AddMessage("two",1,0,0,"tag",nil,8,nil)
        f:BackFillMessage("one")
        f:AddMessage("three")
        f:BackFillMessage("ignored")
        T.eq(f:GetNumMessages(),3)
        T.eq(select("#",f:GetMessageInfo(2)),8)
        T.eq(select(7,f:GetMessageInfo(2)),8)
        local visited={}
        f:ForEachMessage(function(entry) visited[#visited+1]=entry.message; return #visited==2 end)
        T.same(visited,{"three","two"})
        f:AdjustMessageColors(function(_,r) return r==1,0,1,0 end)
        f:TransformMessages(function(_,_,g) return g==1 end,function(msg,...) return msg.."!",... end)
        f:RemoveMessagesByPredicate(function(msg) return msg=="one" end)
        local lines={}
        f:ForEachMessageInfoText(function(msg) lines[#lines+1]=msg end)
        T.same(lines,{"two!","three"})
        T.eq(select(3,f:GetMessageInfo(1)),1)
        T.eq(select(7,f:GetMessageInfo(1)),8)
        T.eq(CreateFrame("ScrollingMessageFrame"):GetNumMessages(),0)
    end)
    test(label.."scroll callbacks, anchoring on insertion and clearing",function()
        local f=messageClient()
        for i=1,7 do f:AddMessage(tostring(i)) end
        local offsets={}
        f:SetOnScrollChangedCallback(function(owner,offset)
            T.eq(owner,f)
            offsets[#offsets+1]=offset
        end)
        f:ScrollUp()
        f:AddMessage("8")
        f:SetScrollAllowed(false)
        f:ScrollDown()
        T.eq(f:GetScrollOffset(),2)
        f:ScrollToTop()
        f:SetScrollOffset(100)
        T.ok(f:AtTop())
        f:SetScrollAllowed(true)
        f:PageDown()
        T.eq(f:GetScrollOffset(),6)
        f:Clear()
        T.ok(f:AtBottom())
        T.eq(f:GetNumMessages(),0)
        T.same(offsets,{1,2,7,6,0})
    end)
    test(label.."layout, refresh, fading and pooled lines",function()
        local f=messageClient()
        f:SetSize(160,40)
        f:SetFont("Fonts\\ARIALN.TTF",12,"")
        f:SetTextColor(.3,.5,.7)
        f:SetInsertMode(SCROLLING_MESSAGE_FRAME_INSERT_MODE_TOP)
        local refresh=0
        f:AddOnDisplayRefreshedCallback(function(frame) T.eq(frame,f); refresh=refresh+1 end)
        f:AddMessage("one",1,0,0)
        f:AddMessage("two")
        f:RefreshIfNecessary()
        f:RefreshIfNecessary()
        T.eq(refresh,1)
        T.eq(f:GetNumVisibleLines(),f:CalculateNumVisibleLines()-1)
        local line=f.visibleLines[1]
        T.eq(line:GetText(),"two")
        T.eq(line:GetPoint(),"TOPLEFT")
        T.eq(line:GetTextColor(),77/255)
        T.eq(f.visibleLines[2]:GetTextColor(),1)
        T.eq(f:CalculateLineAlphaValueFromTimestamp(11.5,0),.5)
        line.messageInfo.timestamp=GetTime()-14
        f.overrideFadeTimestamp=line.messageInfo.timestamp
        f.oldestFadingLineTimestamp=line.messageInfo.timestamp
        f:UpdateFading()
        T.eq(line:IsShown(),false)
        f:ResetAllFadeTimes()
        f:RefreshIfNecessary()
        T.ok(line:IsShown())
        f:SetHeight(10)
        f:RefreshIfNecessary()
        T.eq(f:GetNumVisibleLines(),1)
    end)
    test(label.."text selection follows visual order and resets on hide",function()
        local f=messageClient()
        f:SetSize(120,45)
        f:AddMessage("first")
        f:AddMessage("next")
        f:RefreshIfNecessary()
        f:SetTextCopyable(true)
        f.selectingVisibleLineIndex,f.selectingCharacterIndex=2,3
        f.FindCharacterAndLineIndexAtCoordinate=function() return 3,1 end
        T.eq(f:GatherSelectedText(0,0),"rst\nne")
        f:SetInsertMode(SCROLLING_MESSAGE_FRAME_INSERT_MODE_TOP)
        T.eq(f:GatherSelectedText(0,0),"ext\nfir")
        f:Hide()
        T.eq(f:IsSelectingText(),false)
    end)
end
for _,client in ipairs({"era","forever"}) do
    local label="account settings gaps: "..client.." "
    local function start()
        T.finally(H.snapshot())
        local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,
            level8=true,level9=true,uiSource=H.uiSourceDir(client)})
        st.onUIFailure=function(path) error(path) end
        local f=Mixin(CreateFrame("Frame"),EditModeAccountSettingsMixin)
        f.settingsCheckButtons={}
        return f
    end
    local function control(checked,enabled)
        local c=CreateFrame("Frame")
        c.checked=checked
        function c:IsControlChecked() return self.checked end
        function c:SetControlChecked(value) self.checked=value end
        function c:ShouldEnable() return enabled end
        function c:SetCallback(fn) self.changed=fn end
        function c:SetMouseOverCallback(fn) self.hover=fn end
        return c
    end
    local function widget(name)
        local frame=CreateFrame("Frame")
        function frame:HighlightSystem() self.highlight=true end
        function frame:ClearHighlight() self.highlight=false end
        function frame:ShowEditInstructions(...) self.instructions={...} end
        function frame:SetIsInEditMode(value) self.edit=value end
        function frame:SetIsEditing(value) self.edit=value end
        function frame:UpdateShownState() self.updates=(self.updates or 0)+1 end
        function frame:UpdateAuraButtons() self:UpdateShownState() end
        H.stub(_G,name,frame)
        return frame
    end
    test(label.."layout respects advanced groups, flavor and expansion state",function()
        local f=start()
        local manager=EditModeManagerFrame
        local count,advanced,record=0,false
        H.stub(manager,"Layout",function() count=count+1 end)
        H.stub(manager,"AreAdvancedOptionsEnabled",function() return advanced end)
        H.stub(manager,"OnAccountSettingChanged",function(_,key,val) record={key,val} end)
        local function frame() return CreateFrame("Frame") end
        local basic,detail=frame(),frame()
        detail.FramesContainer,detail.CombatContainer,detail.MiscContainer=frame(),frame(),frame()
        f.Expander={Label=f:CreateFontString(nil, nil, "GameFontNormal")}
        local container=frame()
        f.SettingsContainer=container
        container.ScrollChild={BasicOptionsContainer=basic,AdvancedOptionsContainer=detail}
        for key in pairs(EditModeAccountSettingsMixin) do
            local name=key:match("^Set(.-)Shown$")
            if name then container[name]=control(false,true) end
        end
        local cast=container.CastBar
        cast.category,cast.isBasicOption,cast.basicLayoutIndex,cast.advancedLayoutIndex=2,true,6,2
        container.PetFrame.category=1
        f:OnLoad()
        T.eq(count,1)
        T.ok(cast:IsShown() and not container.PetFrame:IsShown())
        T.eq(cast:GetParent(),basic)
        T.eq(cast.layoutIndex,6)
        T.eq(container.EncounterBar.shouldHide,true)
        T.eq(container.TotemActionBar.shouldHide,client=="era")
        T.eq(container.PersonalResourceDisplay.hover,nil)
        local changed,hover
        f.SetCastBarShown=function(_,a,b) changed={a,b} end
        f.SetCastBarMouseOver=function(_,value) hover=value end
        cast.changed(true,false)
        cast.hover(true)
        T.same(changed,{true,false})
        T.eq(hover,true)
        advanced=true
        f:SetExpandedState(true,false)
        T.eq(record,nil)
        T.eq(cast:GetParent(),detail.CombatContainer)
        T.eq(container.PetFrame:GetParent(),detail.FramesContainer)
        T.eq(cast.layoutIndex,2)
        T.ok(detail:IsShown() and not basic:IsShown())
        f:ToggleExpandedState()
        T.same(record,{Enum.EditModeAccountSetting.SettingsExpanded,false})
        T.eq(count,3)
        T.eq(container:IsShown(),false)
    end)
    test(label.."temporary action bar visibility restores original state",function()
        local f=start()
        local bar=widget("StanceBar")
        bar.GetName=function() return "StanceBar" end
        local button=control(true)
        f.settingsCheckButtons.StanceBar=button
        f.oldActionBarSettings={}
        bar:Hide()
        f:SetupActionBar(bar)
        T.ok(bar:IsShown() and bar.highlight and bar.editModeForceShow)
        f:SetStanceBarShown(false,false)
        T.eq(button.checked,false)
        T.eq(bar:IsShown(),true)
        local record
        H.stub(EditModeManagerFrame,"OnAccountSettingChanged",function(_,key,val) record={key,val} end)
        f:SetStanceBarShown(false,true)
        T.same(record,{Enum.EditModeAccountSetting.ShowStanceBar,false})
        T.same({bar:IsShown(),bar.editModeForceShow,bar.highlight},{false,false,false})
        bar:Show()
        f:SetupActionBar(bar)
        T.eq(button.checked,true)
        f:ResetActionBarShown(bar)
        T.ok(bar:IsShown())
    end)
    test(label.."player controls refresh independently and aura highlights honor enablement",function()
        local f=start()
        local cast,pet=widget("PlayerCastingBarFrame"),widget("PetFrame")
        local buff,debuff,defense=widget("BuffFrame"),widget("DebuffFrame"),widget("ExternalDefensivesFrame")
        f.settingsCheckButtons.CastBar=control(false)
        f.settingsCheckButtons.PetFrame=control(false)
        f.settingsCheckButtons.BuffsAndDebuffs=control(true)
        f.settingsCheckButtons.ExternalDefensives=control(true,false)
        f:SetupPetFrame()
        f:RefreshPetFrame()
        T.ok(pet.highlight and pet.isInEditMode)
        f:SetCastBarShown(true,false)
        T.eq(cast.updates,nil)
        local record
        H.stub(EditModeManagerFrame,"OnAccountSettingChanged",function(_,key,value) record={key,value} end)
        f:SetCastBarShown(true,true)
        T.same(record,{Enum.EditModeAccountSetting.ShowCastBar,true})
        T.ok(cast.isInEditMode and cast.highlight)
        f:RefreshBuffsAndDebuffs()
        f:RefreshExternalDefensives()
        T.ok(buff.edit and debuff.highlight)
        T.same({buff.updates,debuff.updates,defense.updates},{1,1,1})
        T.same({defense.edit,defense.highlight},{false,false})
        f:SetBuffsAndDebuffsMouseOver(true,7)
        T.same(buff.instructions,{true,7})
        T.same(debuff.instructions,{true,7})
    end)
    test(label.."cooldowns and resource display use client refresh route",function()
        local f=start()
        local views={widget("EssentialCooldownViewer"),widget("UtilityCooldownViewer"),widget("BuffIconCooldownViewer"),widget("BuffBarCooldownViewer")}
        local personal=widget("PersonalResourceDisplayFrame")
        f.settingsCheckButtons.CooldownViewer=control(true,false)
        f.settingsCheckButtons.PersonalResourceDisplay=control(true)
        local events={}
        H.stub(EventRegistry,"TriggerEvent",function(_,name,value) events[name]=value end)
        f:RefreshCooldownViewer()
        f:RefreshPersonalResourceDisplay()
        f:SetCooldownViewerMouseOver(true)
        for _,view in ipairs(views) do T.same(view.instructions,{true}) end
        if client=="era" then
            T.eq(views[4].edit,false)
            T.ok(personal.edit and personal.highlight)
            T.eq(f.SetupSwingTimer,nil)
        else
            T.eq(events["EditMode.RefreshCooldownViewer"],false)
            T.eq(events["EditMode.RefreshPersonalResourceDisplay"],true)
            T.eq(views[1].edit,nil)
            local meter=widget("DamageMeter")
            f.settingsCheckButtons.DamageMeter=control(true,true)
            f:RefreshDamageMeter()
            T.ok(meter.edit and meter.highlight)
        end
    end)
    test(label.."each toggle writes only on input and delegates to its own refresh",function()
        local f=start()
        local record,refreshed
        H.stub(EditModeManagerFrame,"OnAccountSettingChanged",function(_,key,val) record={key,val} end)
        local count=0
        for key in pairs(EditModeAccountSettingsMixin) do
            local name=key:match("^Set(.-)Shown$")
            if name and name~="ActionBar" and name~="StanceBar" and name~="PossessActionBar" and name~="PetActionBar" then
                count=count+1
                local button=control(false,true)
                f.settingsCheckButtons[name]=button
                f["Refresh"..name]=function() refreshed=name end
                record,refreshed=nil,nil
                f[key](f,true,false)
                T.eq(button.checked,true,key)
                T.eq(record,nil,key)
                T.eq(refreshed,nil,key)
                f[key](f,false,true)
                T.eq(button.checked,true,key)
                T.same(record,{Enum.EditModeAccountSetting["Show"..name],false})
                T.eq(refreshed,name,key)
            end
        end
        T.eq(count,client=="era" and 25 or 29)
    end)
    test(label.."temporary unit changes restore target and clear a removed focus",function()
        local f=start()
        local target,focus=widget("TargetFrame"),widget("FocusFrame")
        target:Hide()
        f.settingsCheckButtons.TargetAndFocus=control(true)
        local units={target="First",focus="Second"}
        local changes={}
        H.stub(_G,"UnitName",function(unit) return units[unit] end)
        H.stub(_G,"TargetUnit",function(unit) changes[#changes+1]="target "..unit end)
        H.stub(_G,"FocusUnit",function(unit) changes[#changes+1]="focus "..unit end)
        H.stub(_G,"ClearFocus",function() changes[#changes+1]="clear focus" end)
        f:RefreshTargetAndFocus()
        T.ok(target.highlight and focus.highlight)
        T.ok(f:IsEventRegistered("PLAYER_TARGET_CHANGED"))
        T.same(changes,{"target player"})
        units.focus=nil
        f:OnEvent("PLAYER_FOCUS_CHANGED")
        T.ok(f:IsEventRegistered("PLAYER_FOCUS_CHANGED"))
        f:ResetTargetAndFocus()
        T.same(changes,{"target player","focus player","target First","clear focus"})
        T.eq(f.oldTargetName,nil)
        T.eq(f.oldFocusName,nil)
        T.eq(f:IsEventRegistered("PLAYER_TARGET_CHANGED"),false)
        T.eq(f:IsEventRegistered("PLAYER_FOCUS_CHANGED"),false)
    end)
    test(label.."mode entry and exit call client specific setup in order",function()
        local f=start()
        local calls={}
        for key in pairs(EditModeAccountSettingsMixin) do
            if key:match("^Setup") or key:match("^Refresh") or key:match("^Reset") then
                f[key]=function() calls[#calls+1]=key end
            end
        end
        f:OnEditModeEnter()
        T.eq(type(f.oldActionBarSettings),"table")
        T.eq(calls[1],"SetupActionBar")
        T.eq(calls[4],"SetupStatusTrackingBar2")
        T.eq(calls[#calls],client=="era" and "RefreshPetFrame" or "RefreshSwingTimer")
        calls={}
        f:OnEditModeExit()
        T.eq(calls[1],"ResetTargetAndFocus")
        T.eq(calls[#calls],"ResetActionBarShown")
        T.eq(#calls,client=="era" and 6 or 9)
    end)
    test(label.."inverted disabled checkboxes enable on shift release and dispatch hover",function()
        start()
        local f=Mixin(CreateFrame("Frame"),EditModeCheckButtonMixin)
        f.Label=f:CreateFontString()
        f.Button=CreateFrame("CheckButton",nil,f)
        local value,seen,click=true,{},0
        f.shouldEnableCVarName,f.shouldEnableCVarInverted,f.allowAutoEnableCVar="ctTest",true,true
        H.stub(CVarCallbackRegistry,"GetCVarValueBool",function() return value end)
        H.stub(_G,"SetCVar",function(key,v) if key=="ctTest" then value=v end end)
        H.stub(_G,"IsShiftKeyDown",function() return true end)
        f:SetMouseOverCallback(function(v) seen[#seen+1]=v end)
        function f:OnCheckButtonClick() click=click+1 end
        f:EditModeCheckButton_OnLoad()
        f:EditModeCheckButton_OnShow()
        T.eq(f.Button:IsEnabled(),false)
        f.Button:GetScript("OnMouseUp")(f.Button)
        T.eq(value,false)
        T.ok(f.Button:IsEnabled())
        f.Button:GetScript("OnClick")(f.Button)
        T.eq(click,1)
        f.Button:GetScript("OnEnter")(f.Button)
        f.Button:GetScript("OnLeave")(f.Button)
        T.same(seen,{true,false})
    end)
end
for _,client in ipairs({"era","forever"}) do
    local label="text size gaps: "..client.." "
    local function start()
        T.finally(H.snapshot())
        local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,
            level8=true,level9=true,uiSource=H.uiSourceDir(client)})
        st.onUIFailure=function(path) error(path) end
        return TextSizeManager
    end
    test(label.."scale bounds, weighting and client settings",function()
        local m=start()
        T.eq(m:GetInitialUpdateEvents(),"VARIABLES_LOADED")
        T.eq(m:GetMinimumScale(),0.8)
        T.eq(m:GetScale(-1),0.8)
        m:SetMinimumScale()
        T.eq(m:GetMinimumScale(),0.5)
        T.eq(m:GetDefaultScaleWeight(),0.5)
        T.eq(m:GetWeightedScale(2,{scaleWeight=0.25}),2)
        T.eq(m:GetWeightedScale(2,{useScaleWeight=true}),1.5)
        T.eq(m:GetWeightedScale(2,{useScaleWeight=true,scaleWeight=0}),1)
        T.eq(m:GetWeightedScale(0.5,{useScaleWeight=true,scaleWeight=0.25}),0.875)
        if client=="era" then
            T.eq(m:GetCVarName(),"userFontScale")
            T.eq(m.GetCVarNames,nil)
            m:SetCVarName("ctScale")
        else
            T.same(m:GetCVarNames(),{"userFontScale","userFontScaleGlue"})
            T.eq(m:GetReadCVarName(),"userFontScale")
            T.eq(m:GetSettingDefaultValue(),1)
            m:SetCVarNames("ctScale","ctGlue")
        end
        m:SetSettingValue(1.5)
        T.eq(tonumber(GetCVar("ctScale")),1.5)
        T.eq(tonumber(GetCVar("ctGlue")),client=="forever" and 1.5 or nil)
        T.eq(m:GetScaledValue(20),30)
        T.eq(m:GetScaledValueWeighted(20,{useScaleWeight=true}),25)
    end)
    test(label.."font info and scalable font snapshots retain base heights",function()
        local m=start()
        local f=CreateFont("CTScaleFont")
        f:SetFont("Fonts/Fixture.ttf",16,"OUTLINE")
        f:SetTextColor(.2,.3,.4,.5)
        f:SetShadowOffset(2,-3)
        f:SetShadowColor(0,0,0,1)
        f.canBeUserScaled=true
        local fixed=CreateFont("CTFixedFont")
        local info=GetFontInfo(f)
        T.eq(info.outline,"OUTLINE")
        T.eq(select(4,info.color:GetRGBA()),.5)
        T.eq(info.shadow.x,2)
        T.eq(info.shadow.y,-3)
        T.eq(select(4,info.shadow.color:GetRGBA()),1)
        T.eq(GetFontInfo("CTScaleFont").fontObject,f)
        T.eq(GetFontInfo("CTMissingFont"),nil)
        m:BuildFonts()
        T.eq(m:GetFonts().CTFixedFont,nil)
        T.eq(m:GetFontBaseHeight("CTFixedFont"),0)
        T.eq(m:GetResizedFontHeight("CTScaleFont",1.5),24)
        m:SetTextScale(2)
        T.eq(GetFontInfo(f).height,32)
        m:UpdateFonts(1.5)
        T.eq(GetFontInfo(f).height,24)
        T.eq(info.height,16)
        T.eq(GetFontInfo(fixed).height,12)
    end)
    test(label.."registration timing, CVar and one-shot startup notifications",function()
        local m=start()
        local log,info={},{}
        local obj={OnTextScaleUpdated=function(self,scale,data)
            T.eq(data,info)
            log[#log+1]=scale
        end}
        EventRegistry:RegisterCallback("TextSizeManager.OnTextScaleUpdated",function(_,scale)
            log[#log+1]="system "..scale
        end)
        m:RegisterObject(obj,info)
        T.same(log,client=="forever" and {1} or {})
        log={}
        EventRegistry:TriggerEvent("VARIABLES_LOADED")
        EventRegistry:TriggerEvent("VARIABLES_LOADED")
        T.same(log,{1,"system 1"})
        log={}
        EventRegistry:TriggerEvent("CVAR_UPDATE","userFontScaleGlue","2")
        EventRegistry:TriggerEvent("CVAR_UPDATE","userFontScale","1.5")
        T.same(log,{1.5,"system 1.5"})
        local other={OnTextScaleUpdated=function(self,scale,data)
            T.eq(data,self)
            self.scale=scale
        end}
        m:RegisterObject(other)
        m:UpdateObject(other)
        T.eq(other.scale,1)
    end)
end
for _,client in ipairs({"era","forever"}) do
    local label="voice test gaps: "..client.." "
    local function start()
        T.finally(H.snapshot())
        local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,
            level8=true,level9=true,uiSource=H.uiSourceDir(client)})
        st.onUIFailure=function(path) error(path) end
    end
    local function row(template)
        local f=CreateFrame("Frame",nil,UIParent,template)
        local initializer={data={},GetIndent=function() return 4 end,GetName=function() return "Test" end,
            GetTooltip=function() return "Tip" end,GetParentInitializer=function() end,
            GetEvaluateStateFrameEvents=function() end,GetEvaluateStateCVars=function() end,
            IsParentInitializerInLayout=function() return false end,IsNewTagShown=function() return false end,
            ShouldShow=function() return true end,EvaluateModifyPredicates=function() return true end}
        function f:GetElementData() return initializer end
        f:Init(initializer)
        return f,initializer
    end
    test(label.."capture restores the saved channel once and consumes client-specific stop events",function()
        start()
        local log={}
        H.stub(C_VoiceChat,"GetActiveChannelID",function() return 5 end)
        H.stub(C_VoiceChat,"BeginLocalCapture",function(listen) log[#log+1]=listen end)
        H.stub(C_VoiceChat,"EndLocalCapture",function() log[#log+1]="stop" end)
        H.stub(C_VoiceChat,"ActivateChannel",function(id) log[#log+1]=id end)
        local f,init=row("VoiceTestMicrophoneTemplate")
        T.eq(f.data,init.data)
        T.ok(f:IsEventRegistered("VOICE_CHAT_AUDIO_CAPTURE_ENERGY"))
        T.eq(f:IsEventRegistered("VOICE_CHAT_AUDIO_CAPTURE_STOPPED"),client=="forever")
        local status=f.VUMeter.Status
        f:UpdateVUMeter(false,.5)
        T.eq(status:GetValue(),0)
        f.ToggleTest:Click()
        f:BeginInputDeviceTest()
        T.same(log,{true})
        T.eq(f.ToggleTest.Texture:GetTexture(),"Interface\\OptionsFrame\\VoiceChat-Record")
        f:OnEvent("VOICE_CHAT_AUDIO_CAPTURE_ENERGY",true,.75)
        T.eq(status:GetValue(),.75)
        T.same({status:GetStatusBarColor()},{0,1,0,1})
        f:OnEvent("VOICE_CHAT_AUDIO_CAPTURE_STOPPED")
        T.eq(f.data.isTesting,client=="era")
        if client=="era" then f.ToggleTest:Click() end
        T.eq(f.ToggleTest.Texture:GetTexture(),"Interface\\OptionsFrame\\VoiceChat-Play")
        f:EndInputDeviceTest()
        T.same(log,{true,"stop",5})
        T.eq(status:GetValue(),0)
        T.eq(f.data.currentActiveChannel,5)
        f:BeginInputDeviceTest()
        f:OnEvent("ADDONS_UNLOADING")
        T.same(log,{true,"stop",5,true,"stop",5})
        f:Release()
        T.eq(f.data,nil)
        T.ok(not f:IsEventRegistered("VOICE_CHAT_AUDIO_CAPTURE_ENERGY"))
    end)
    test(label.."push to talk reuses one key button and applies changes through the manager",function()
        start()
        local log={}
        H.stub(_G,"SettingsPanel",{OnKeybindStartedListening=function(_,key,slot) log[#log+1]=key..slot end,
            OnKeybindStoppedListening=function() log[#log+1]="stop" end,
            OnKeybindRebindSuccess=function() log[#log+1]="bound" end})
        local f,init=row("VoicePushToTalkTemplate")
        local b=f.PushToTalkKeybindButton
        T.eq(b:GetWidth(),140)
        T.eq(b.selectedHighlight:GetWidth(),140)
        b:OnClick("LeftButton",false)
        b:OnKeyDown("LCTRL")
        T.ok(b:IsBindingModeActive())
        b:OnKeyDown("K")
        T.same(log,{"TOGGLE_VOICE_PUSH_TO_TALK1","stop","bound"})
        T.same(C_VoiceChat.GetPushToTalkBinding(),{"LCTRL","K"})
        T.eq(b:IsBindingModeActive(),false)
        b:OnKeyUp("K")
        f:Release()
        init.EvaluateModifyPredicates=function() return false end
        f:Init(init)
        T.eq(f.PushToTalkKeybindButton,b)
        T.eq(b:IsEnabled(),client=="era")
    end)
    test(label.."pending binds fan out by type and Forever locking drops partial changes",function()
        start()
        local m=CustomBindingManager
        local id=Enum.CustomBindingType.VoicePushToTalk
        local function button()
            local h=CustomBindingHandler:CreateHandler(id)
            return m:RegisterHandlerAndCreateButton(h,"CustomBindingButtonTemplate",UIParent)
        end
        local a,b=button(),button()
        C_VoiceChat.SetPushToTalkBinding({"K"})
        a:OnClick("RightButton",false)
        a:OnKeyDown("LALT")
        T.same(m:GetPendingBind(id).keys,{"LALT"})
        T.eq(a:GetText(),b:GetText())
        if client=="forever" then
            m:SetLockedPredicate(id,function() return true end)
            T.eq(a:IsEnabled(),false)
            T.eq(b:IsEnabled(),false)
            T.eq(m:GetPendingBind(id),nil)
            m:SetLockedPredicate(id,nil)
            T.ok(a:IsEnabled())
        else
            a:OnKeyDown("ESCAPE")
            m:OnDismissed(id,false)
        end
        T.eq(a:IsBindingModeActive(),false)
        T.same(C_VoiceChat.GetPushToTalkBinding(),{"K"})
        m:SetHandlerRegistered(b,false)
        b:SetText("detached")
        m:Unbind(id)
        T.eq(b:GetText(),"detached")
        m:OnDismissed(id,true)
        T.same(C_VoiceChat.GetPushToTalkBinding(),{})
    end)
    test(label.."microphone warning names the game and requests access only on click",function()
        start()
        local opened=0
        H.stub(_G,"C_MacOptions",{GetGameBundleName=function() return "Test" end,
            OpenMicrophoneRequestDialogue=function() opened=opened+1 end})
        H.stub(_G,"MAC_MIC_PREMISSIONS_NOTIFICATION","Access %s")
        local f=CreateFrame("Frame",nil,UIParent,"MacMicrophoneAccessWarningTemplate")
        T.eq(f.Label:GetText(),"Access Test")
        T.eq(opened,0)
        f.OpenAccessButton:Click()
        T.eq(opened,1)
    end)
end
for _,client in ipairs({"era","forever"}) do
    local label="panel spell gaps: "..client.." "
    local function start()
        T.finally(H.snapshot())
        local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,
            level8=true,level9=true,uiSource=H.uiSourceDir(client)})
        st.onUIFailure=function(path) error(path) end
        return st
    end
    test(label.."stock template follows replacements, hover and cooldown events",function()
        start()
        local ids,sets,clears={},0,0
        H.stub(C_Spell,"GetSpellInfo",function(id) if id==7 then return {name="Spark",iconID=70} end end)
        H.stub(C_Spell,"GetSpellCooldown",function(id) if id==7 then return {startTime=4,duration=3,isEnabled=true} end end)
        H.stub(_G,"CooldownFrame_Set",function(c,start,duration,enabled)
            T.same({start,duration,enabled},{4,3,true})
            sets=sets+1
        end)
        H.stub(_G,"CooldownFrame_Clear",function() clears=clears+1 end)
        H.stub(GameTooltip,"SetSpellByID",function(_,id) ids[#ids+1]=id end)
        local f=CreateFrame("Frame",nil,UIParent,"UIPanelSpellButtonFrameTemplate")
        local b=f.Button
        f:SetSpellID(7)
        T.eq(b.Icon:GetTexture(),70)
        T.eq(f.Label:GetText(),"Spark")
        T.ok(sets>0)
        b:GetScript("OnEnter")(b)
        T.eq(GameTooltip:GetOwner(),b)
        f:OnEvent("SPELL_UPDATE_COOLDOWN")
        T.same(ids,{7,7})
        GameTooltip:SetOwner(UIParent,"ANCHOR_RIGHT")
        f:OnEvent("SPELL_UPDATE_COOLDOWN")
        T.eq(#ids,2)
        b:GetScript("OnLeave")(b)
        T.eq(GameTooltip:IsShown(),false)
        local previous=clears
        f:SetSpellID(9)
        T.eq(b.Icon:GetTexture(),nil)
        T.eq(f.Label:GetText() or "","")
        T.eq(clears,previous+1)
    end)
    test(label.."layout, lock overrides and extra events respect the show cycle",function()
        start()
        local f=CreateFrame("Frame",nil,UIParent,"UIPanelSpellButtonFrameTemplate")
        f:Hide()
        f:SetHeight(30)
        f.spellButtonJustifyLeft,f.resizeToText,f.labelText=true,true,"Caption"
        f.Label.GetWidth=function() return 45 end
        f:OnLoad()
        T.eq(f:GetWidth(),88)
        T.eq(f.Button:GetWidth(),30)
        T.eq(f.Button:GetPoint(),"LEFT")
        T.eq(f.Label:GetText(),"Caption")
        f:AddUsabilityUpdateEvent("PLAYER_REGEN_DISABLED")
        f.IsLocked=function() return true end
        f:Show()
        T.ok(f:IsEventRegistered("PLAYER_REGEN_DISABLED"))
        T.ok(f.Button.LockIcon:IsShown())
        T.ok(f.Button.Icon:IsDesaturated())
        f.IsAvailable=function() return false end
        f:OnEvent("SPELLS_CHANGED")
        T.eq(f.Button.LockIcon:IsShown(),false)
        T.ok(f.Button.BlackCover:IsShown())
        f.IsAvailable,f.IsLocked=UIPanelSpellButtonFrameMixin.IsAvailable,UIPanelSpellButtonFrameMixin.IsLocked
        f:OnEvent("PLAYER_REGEN_DISABLED")
        T.eq(f.Button.BlackCover:IsShown(),false)
        T.eq(f.Button.Icon:IsDesaturated(),false)
        f:Hide()
        T.eq(f:IsEventRegistered("PLAYER_REGEN_DISABLED"),false)
    end)
    if client=="forever" then
        test(label.."zone button shows the override and acts on the base spell",function()
            local st=start()
            st.character.set({location={mapID=1411,maps={[1411]={zoneAbilities={{spellID=42,iconID=777}}}}}})
            local row=CreateFrame("Frame")
            local calls={}
            function row:CheckShowZoneAbilityTutorial(f) calls[#calls+1]=f:GetSpellID() end
            local b=CreateFrame("Button",nil,CreateFrame("Frame",nil,row),"ZoneAbilityFrameSpellButtonTemplate")
            H.stub(C_SpellBook,"FindSpellOverrideByID",function(id) if id==40 then return 42 end end)
            H.stub(C_Spell,"GetSpellCharges",function(id) if id==42 then return {currentCharges=0} end end)
            H.stub(C_Spell,"GetSpellCooldown",function() return nil end)
            H.stub(C_Spell,"GetSpellCastCount",function() return 3 end)
            H.stub(_G,"CastSpellByID",function(id,unit,toggle) calls[#calls+1]={id,unit or false,toggle} end)
            b:SetContent({spellID=40,zoneAbilityID=1})
            T.eq(b:GetActionButtonInfo().id,42)
            T.eq(b.Icon:GetTexture(),777)
            T.eq(tonumber(b.Count:GetText()),0)
            b:OnClick()
            T.same(calls,{40,{40,false,true}})
            b:SetSpellID(44)
            T.eq(b.Icon:GetTexture(),nil)
            T.eq(tonumber(b.Count:GetText()),3)
        end)
        test(label.."zone template reuses the layout pool across display changes",function()
            local st=start()
            H.stub(ActionButtonUtil,"IsSpellOnAnyActiveMkbActionBar",function() return false end)
            local f=CreateFrame("Frame",nil,UIParent,"ZoneAbilityFrameTemplate")
            f:SetVariablesLoaded()
            local c=f.SpellButtonContainer
            T.raises(function() c:SetTemplate("Button","Other") end,"Cannot change the template")
            local function show(id)
                st.character.set({location={mapID=1411,maps={[1411]={zoneAbilities={{spellID=id,iconID=10,zoneAbilityID=1,uiPriority=1}}}}}})
                f:UpdateDisplayedZoneAbilities()
                T.eq(c.contentFramePool:GetNumActive(),1)
                local btn=c.contentFramePool:GetNextActive()
                T.eq(btn:GetSpellID(),id)
                T.eq(btn.layoutIndex,1)
                return btn
            end
            local first=show(42)
            T.eq(show(43),first)
        end)
        test(label.."priority and texture kit filter zone abilities without repeated layout",function()
            start()
            local shown,contents,dirty={},0,{}
            local f=Mixin(CreateFrame("Frame"),ZoneAbilityFrameMixin)
            f.Style=f:CreateTexture()
            f.SpellButtonContainer={SetContents=function(_,rows) contents=contents+1;shown=rows end}
            local pinned={}
            H.stub(ActionButtonUtil,"IsSpellOnAnyActiveMkbActionBar",function(id,a,b) T.ok(a and b);return pinned[id] end)
            H.stub(C_Texture,"GetAtlasInfo",function(name) if name=="a-2" then return {} end end)
            H.stub(C_ZoneAbility,"GetActiveAbilities",function()
                return {{spellID=4,uiPriority=4},{spellID=3,textureKit="a",uiPriority=3},
                    {spellID=2,textureKit="b",uiPriority=2},{spellID=1,textureKit="a",uiPriority=1}}
            end)
            H.stub(C_Timer,"After",function(delay,cb) T.eq(delay,0);dirty[#dirty+1]=cb end)
            f:MarkDirty()
            f:MarkDirty()
            T.eq(#dirty,1)
            dirty[1]()
            T.eq(f.Style:GetAtlas(),"a-2")
            T.eq(#shown,2)
            T.eq(shown[1].spellID,1)
            T.eq(shown[2].spellID,3)
            f:UpdateDisplayedZoneAbilities()
            T.eq(contents,1)
            pinned[1]=true
            f:UpdateDisplayedZoneAbilities()
            T.eq(#shown,1)
            T.eq(shown[1].spellID,2)
            pinned[2],pinned[3]=true,true
            f:UpdateDisplayedZoneAbilities()
            T.eq(f.Style:GetAtlas(),"revendreth-zone-ability")
            pinned[4]=true
            f:UpdateDisplayedZoneAbilities()
            T.eq(f:IsShown(),false)
        end)
        test(label.."scenario spell shades disabled cooldowns and restores normal color",function()
            start()
            local b=Mixin(CreateFrame("Button"),ScenarioSpellButtonMixin)
            b.Icon=b:CreateTexture()
            b.Cooldown=CreateFrame("Cooldown",nil,b)
            local info={startTime=1,duration=3,isEnabled=false}
            H.stub(C_Spell,"GetSpellCooldown",function() return info end)
            b:SetSpell({spellID=17,spellIcon=71})
            T.eq(b.Icon:GetTexture(),71)
            T.eq(b.Icon:GetVertexColor(),.4)
            info.isEnabled=true
            b:UpdateCooldown()
            T.eq(b.Icon:GetVertexColor(),1)
        end)
    end
end
for _,client in ipairs({"era","forever"}) do
    local label="panel transform gaps: "..client.." "
    local function start(kind,template)
        T.finally(H.snapshot())
        local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,
            level8=true,level9=true,uiSource=H.uiSourceDir(client)})
        st.onUIFailure=function(path) error(path) end
        local f=CreateFrame(kind,nil,UIParent,template)
        f.IsMouseMotionFocus=function() return false end
        return f
    end
    test(label.."rotation arrows report press and release and clear manipulation on hide",function()
        local f=start("Frame","RotateControlFrameTemplate")
        local key="HOUSING_DECOR_PRECISION_MANIPULATION_STATUS_CHANGED"
        local b,log=f.LeftButton,{}
        H.stub(C_HousingExpertMode,"SetPrecisionIncrementingActive",function(id,down)
            log[#log+1]={id,down}
        end)
        f:Hide()
        f:Show()
        T.ok(f:IsEventRegistered(key))
        T.eq(f:GetAlpha(),128/255)
        T.eq(b.Icon:GetAtlas(),"common-icon-backarrow")
        b:OnEnter()
        T.eq(f:GetAlpha(),1)
        T.ok(b.HoverIcon:IsShown())
        b:OnMouseDown()
        T.ok(b.PushedIcon:IsShown())
        T.eq(b.HoverIcon:IsShown(),false)
        b:OnMouseUp()
        T.ok(b.HoverIcon:IsShown())
        b:OnLeave()
        T.eq(f:GetAlpha(),128/255)
        T.same(log,{{Enum.HousingIncrementType.RotateLeft,true},{Enum.HousingIncrementType.RotateLeft,false}})
        f:OnEvent(key,true)
        T.eq(f:GetAlpha(),1)
        f:Hide()
        T.eq(f.isManipulating,nil)
        T.eq(f:IsEventRegistered(key),false)
    end)
    test(label.."slider formats the value and anchors the fill from the default scale",function()
        local f=start("Slider","ScaleControlFrameTemplate")
        local width=4
        f.FillMask.GetWidth=function() return width end
        f:SetWidth(200)
        f:SetMinMaxValues(.5,2.5)
        f:SetValue(1.25)
        f:OnShow()
        T.eq(f.defaultAnchorOffset,50)
        T.eq(f.AmountFrame.Text:GetText(),"125%")
        T.eq(f.FillMask:GetPoint(),"RIGHT")
        T.eq(select(4,f.FillMask:GetPoint(2)),50)
        T.ok(f.Fill:IsShown())
        f:SetValue(.75)
        T.eq(f.FillMask:GetPoint(),"LEFT")
        T.eq(f.lastDirectionUpdate,1)
        f:SetValue(1)
        T.eq(f.Fill:IsShown(),false)
        T.eq(f.FillMask:GetNumPoints(),0)
        f:SetValue(1.00001)
        T.eq(f.Fill:IsShown(),client=="era")
        f:SetValue(1.25)
        width=.5
        f:UpdateFill()
        T.eq(f.Fill:IsShown(),client=="era")
        f:Hide()
        f:SetValue(.75)
        T.eq(f.lastDirectionUpdate,client=="era" and 2 or 0)
    end)
    test(label.."scale arrow callbacks and thumb drag share active state",function()
        local f=start("Slider","ScaleControlFrameTemplate")
        local b=f.AmountFrame.RightButton
        local drag=false
        f.IsDraggingThumb=function() return drag end
        f:UpdateActiveState()
        T.eq(f.ThumbActive:IsShown(),false)
        T.eq(f.AmountFrame:GetAlpha(),128/255)
        b:OnEnter()
        T.ok(f.ThumbActive:IsShown())
        T.eq(f.ThumbActive:GetAlpha(),128/255)
        b:OnMouseDown()
        b:OnLeave()
        T.eq(f.ThumbActive:GetAlpha(),1)
        b:OnMouseUp()
        drag=true
        f:OnMouseDown()
        T.eq(f.ThumbActive:GetAlpha(),1)
        drag=false
        f:OnMouseUp()
        T.eq(f.ThumbActive:IsShown(),false)
    end)
end

for _,client in ipairs({"era","forever"}) do
    local label="bags bar gaps: "..client.." "
    local function start()
        T.finally(H.snapshot())
        local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,level8=true,level9=true,uiSource=H.uiSourceDir(client)})
        st.onUIFailure=function(path) error(path) end
        return st
    end
    test(label.."hidden buttons reserve length but do not anchor the next bag",function()
        start()
        local bar=BagsBar
        T.eq(type(bar.Layout),"function")
        bar.isHorizontal,bar.direction,bar.bagPadding,bar.initialHeight,bar.hideExpandToggle=true,Enum.BagsDirection.Left,3,34,true
        local pack,hidden,last=CreateFrame("Button"),CreateFrame("Button"),CreateFrame("Button")
        H.stub(_G,"MainMenuBarBackpackButton",pack)
        H.stub(MainMenuBarBagManager,"allBagButtons",{pack,hidden,last})
        hidden:Hide()
        for _,btn in MainMenuBarBagManager:EnumerateBagButtons() do btn:SetSize(20,14) end
        bar:Layout()
        T.eq(bar:GetWidth(),66)
        T.eq(bar:GetHeight(),34)
        local point,relative,to,x,y=last:GetPoint()
        T.eq(point,"RIGHT"); T.eq(relative,pack); T.eq(to,"LEFT"); T.eq(x,-3); T.eq(y,0)
        bar.isHorizontal,bar.direction=false,Enum.BagsDirection.Up
        bar:Layout()
        T.eq(bar:GetWidth(),34); T.eq(bar:GetHeight(),48)
        point,relative,to,x,y=last:GetPoint()
        T.eq(point,"BOTTOM"); T.eq(relative,pack); T.eq(to,"TOP"); T.eq(x,0); T.eq(y,3)
    end)
    test(label.."backpack free count updates and tutorial thresholds",function()
        start()
        local pack=CreateFrame("Button")
        pack.FreeSlots=pack:CreateFontString(nil, nil, "GameFontNormal")
        H.stub(_G,"MainMenuBarBackpackButton",pack)
        H.stub(_G,"MainMenuBarBackpackButtonCount",pack.FreeSlots)
        local tutorial,total=nil,3
        H.stub(C_Container,"CalculateTotalNumberOfFreeBagSlots",function() return total end)
        H.stub(_G,"TriggerTutorial",function(id) tutorial=id end)
        local update=client=="era" and MainMenuBarBackpackButton_UpdateFreeSlots or MainMenuBarBackpackMixin.UpdateFreeSlots
        update(pack)
        T.eq(pack.freeSlots,3); T.eq(pack.FreeSlots:GetText(),"(3)"); T.eq(tutorial,59)
        total=0
        update(pack)
        T.eq(pack.freeSlots,0); T.eq(pack.FreeSlots:GetText(),"(0)"); T.eq(tutorial,58)
    end)
    test(label.."keyring restores size and rotation after vertical layout",function()
        start()
        local b=Mixin(CreateFrame("Button"),client=="era" and KeyringMixin or KeyRingMixin)
        b.initialWidth,b.initialHeight=25,17
        b:SetNormalTexture(1); b:SetHighlightTexture(2); b:SetPushedTexture(3)
        b:UpdateOrientation(false)
        T.eq(b:GetWidth(),17); T.eq(b:GetHeight(),25)
        T.eq(b:GetNormalTexture():GetRotation(),math.pi/2)
        b:UpdateOrientation(true)
        T.eq(b:GetWidth(),25); T.eq(b:GetHeight(),17)
        T.eq(b:GetHighlightTexture():GetRotation(),0)
    end)
    if client=="forever" then
        test(label.."gamepad dropdown setup and completed tutorial suppression",function()
            start()
            local dropdown=CreateFrame("Button")
            local setup
            function dropdown:SetupMenu(fn) setup=fn end
            local button=CreateFrame("Button")
            button.BagDropdownButton=dropdown
            local bar=Mixin({BagButtonArray={[2]=button}},GamepadBagBarMixin)
            H.stub(_G,"GamepadBagBar",nil)
            H.stub(_G,"NUM_TOTAL_BAG_FRAMES",1)
            function bar:GetBagButton(id) return self.BagButtonArray[id+1] end
            bar:OnLoad()
            T.eq(type(setup),"function")
            T.eq(select(2,dropdown:GetPoint()),button)
            local seen
            H.stub(_G,"GetCVarBitfield",function(name) seen=name; return true end)
            MainMenuBarBackpackMixin.OnAzeriteEmpoweredItemLooted(button)
            T.eq(seen,"closedInfoFrames")
        end)
        test(label.."gamepad right click consumes empty slots and opens equipped menus",function()
            start()
            local opened,hasBag=0,false
            local b=Mixin({},GamepadBagSlotMixin)
            function b:HasBag() return hasBag end
            b.BagDropdownButton={OpenMenu=function() opened=opened+1 end}
            H.stub(_G,"CursorHasItem",function() return false end)
            T.eq(b:TryOpenBagMenu("RightButton"),true); T.eq(opened,0)
            hasBag=true
            T.eq(b:TryOpenBagMenu("LeftButton"),false)
            T.eq(b:TryOpenBagMenu("RightButton"),true); T.eq(opened,1)
        end)
    end
    if client=="era" then
        test(label.."empty bag tooltip asks for a container",function()
            start()
            local owner,title
            H.stub(_G,"GameTooltip",{
                SetOwner=function(_,button) owner=button end,
                SetInventoryItem=function() return false end,
                SetText=function(_,text) title=text end,
            })
            H.stub(_G,"EQUIP_CONTAINER","Equip a bag")
            local button=CreateFrame("Button")
            BagSlotButton_OnEnter(button)
            T.eq(owner,button); T.eq(title,EQUIP_CONTAINER)
        end)
    end
    test(label.."inventory slots translate to open containers",function()
        start()
        local first,slot,container=CreateFrame("Button"),CreateFrame("CheckButton"),CreateFrame("Frame")
        first:SetID(20); slot:SetID(22); container:SetID(3)
        H.stub(_G,"CharacterBag0Slot",first)
        if client=="era" then
            H.stub(_G,"NUM_CONTAINER_FRAMES",1); H.stub(_G,"ContainerFrame1",container)
            local placed
            H.stub(_G,"PutItemInBag",function(id) placed=id; return true end)
            BagSlotButton_OnClick(slot)
            T.eq(placed,22); T.eq(slot:GetChecked(),true)
            container:Hide()
            BagSlotButton_UpdateChecked(slot)
            T.eq(slot:GetChecked(),false)
        else
            Mixin(slot,BaseBagSlotButtonMixin)
            slot.SlotHighlightTexture=slot:CreateTexture()
            function container:MatchesBagID(id) return self:GetID()==id end
            T.eq(slot:GetBagID(),3)
            container:Hide()
            slot:UpdateBagButtonHighlight(container)
            T.eq(slot.SlotHighlightTexture:IsShown(),false)
            slot:SetID(0)
            T.eq(slot:GetBagID(),0)
            container:Show()
            slot:UpdateBagButtonHighlight(container)
            T.eq(slot.SlotHighlightTexture:IsShown(),false)
        end
    end)
end

do
    local function allies(name,fn)
        test("recent allies gaps: forever "..name,function()
            T.finally(H.snapshot())
            local st=H.stubClient({client=assert(H.clientSurface("forever",".")),widgets=true,gameData=true,
                level8=true,level9=true,uiSource=H.uiSourceDir("forever")})
            st.onUIFailure=function(path) error(path) end
            fn(st)
        end)
    end
    local function ally(name,online,pin,legacy)
        return {characterData={name=name,fullName=name.."-Realm",guid=name},
            stateData={isOnline=online,pinExpirationDate=pin,isConvertedLegacyFriend=legacy},
            interactionData={interactions={}}}
    end
    allies("list waits for data and inserts one divider only between pin groups",function(st)
        local list=Mixin(CreateFrame("Frame"),RecentAlliesListMixin)
        list.ScrollBox,list.ScrollBar,list.LoadingSpinner=CreateFrame("Frame"),CreateFrame("Frame"),CreateFrame("Frame")
        local selected,provider,retain=0
        list.selectionBehavior={SelectFirstElementData=function() selected=selected+1 end}
        function list.ScrollBox:SetDataProvider(p,r) provider,retain=p,r end
        list:Refresh(false)
        T.eq(list.ScrollBox:IsShown(),false); T.eq(provider,nil)
        st.capi.set({account={allies={enabled=true,rows={ally("One",true,8),ally("Two",false)}}}})
        list:OnEvent("RECENT_ALLIES_CACHE_UPDATE")
        T.eq(list.LoadingSpinner:IsShown(),false); T.eq(selected,0)
        T.eq(retain,ScrollBoxConstants.RetainScrollPosition)
        T.eq(provider:GetSize(),3); T.eq(provider:Find(2).isDivider,true)
        C_RecentAllies.SetRecentAllyPinned("One",false)
        list:Refresh(false)
        T.eq(provider:GetSize(),2); T.eq(selected,1)
    end)
    allies("social tree counts legacy, pinned and unpinned allies and filters search",function(st)
        local rows={ally("One",true,10),ally("Two",false,12,true),ally("Three",false,nil,true)}
        st.capi.set({account={allies={enabled=true,rows=rows,categories={One={[2]=true}}}}})
        local view=Mixin({FilterBar={SearchBar=CreateFrame("EditBox")}},RecentAlliesSocialViewMixin)
        local tree=view:GenerateDataProvider()
        T.eq(tree:GetSize(false),11)
        T.eq(tree:Find(1,false):GetData().headerText,SOCIAL_UI_RECENT_ALLIES_VIEW_HEADER_LEGACY_FRIENDS:format(0,1))
        T.eq(tree:Find(4,false):GetData().isSpacer,true)
        T.eq(tree:Find(5,false):GetData().headerText,SOCIAL_UI_RECENT_ALLIES_VIEW_HEADER_PINNED:format(1,1))
        T.eq(tree:Find(11,false):GetData().characterData.guid,"Three")
        view.FilterBar.SearchBar:SetText("ON")
        view.selectedSearchFilterOptions={[{searchInfo={isOnline=true}}]=true,
            [{searchInfo={isOffline=true}}]=false,[{searchInfo={interactionCategoryFilters={2}}}]=true}
        T.same(view:BuildActiveSearchInfo(),{searchText="ON",isOnline=true,isOffline=false,isAFK=false,isDND=false,interactionCategoryFilters={2}})
        tree=view:GenerateDataProvider()
        T.eq(tree:GetSize(false),3); T.eq(tree:Find(3,false):GetData().characterData.guid,"One")
    end)
    allies("recycled entry and card invite current ally and clear old activity",function()
        local invited
        H.stub(C_PartyInfo,"InviteUnit",function(name) invited=name end)
        for _,methods in ipairs({RecentAlliesEntryMixin,RecentAlliesSocialCardMixin}) do
            local b=Mixin(CreateFrame("Button"),methods)
            b.PartyButton=CreateFrame("Button")
            b:OnLoad()
            b.elementData=ally("One",true)
            local event={type=Enum.RolodexType.Trade,description="Trade",contextData={locationName="Town"}}
            b.elementData.interactionData.interactions={event}
            T.eq(b:GetMostRecentInteraction(),event)
            T.eq(b:ConvertInteractionToTooltipString(event),RECENT_ALLY_TOOLTIP_INTERACTION_WITH_CONTEXT_FORMAT:format("Trade","Town"))
            b.elementData=ally("Two",true)
            T.eq(b:HasInteractions(),false)
            invited=nil
            b.PartyButton:Click()
            T.eq(invited,"Two-Realm")
        end
    end)
    allies("presence precedence, expiration boundary and pending icon width",function()
        H.stub(_G,"GetServerTime",function() return 1000 end)
        local state={isOnline=true,isAFK=true,isDND=true,friendRequestSentThisSession=true,
            pinExpirationDate=GetServerTime()+Constants.RecentAlliesConsts.PIN_EXPIRATION_WARNING_DAYS*SECONDS_PER_DAY}
        local display=Mixin(CreateFrame("Frame"),RecentAlliesCardStateDisplayMixin)
        local pin=Mixin(CreateFrame("Frame"),RecentAlliesSocialCardPinDisplayMixin)
        local sent=Mixin(CreateFrame("Frame"),RecentAlliesSocialCardFriendRequestSentDisplayMixin)
        pin.Icon=pin:CreateTexture()
        pin.baseWidth,sent.baseWidth=10,13
        display.PinDisplay,display.FriendRequestSentDisplay=pin,sent
        function display:SetDesiredWidth(value) self.widthWanted=value end
        display:Initialize(state)
        T.eq(display.widthWanted,26); T.eq(pin.Icon:GetAtlas(),"friendslist-recentallies-pin")
        T.eq(RecentAlliesUtil.GetBestSocialUIPresenceTypeForStateData(state),Enum.SocialUIPresenceType.Away)
        state.isOnline,state.friendRequestSentThisSession=false,false
        display:Initialize(state)
        T.eq(display.widthWanted,10); T.eq(pin.Icon:GetAtlas(),"friends-icon-pinned-dis")
        state.pinExpirationDate=nil
        display:Initialize(state)
        T.eq(display.widthWanted,0); T.eq(display:IsShown(),false)
    end)
    allies("stock card wraps scaled text and clamps narrow widths",function()
        local b=CreateFrame("Button",nil,UIParent,"RecentAlliesSocialCardTemplate")
        local size=1
        H.stub(TextSizeManager,"GetSettingValue",function() return size end)
        H.stub(TextSizeManager,"GetSettingDefaultValue",function() return 1 end)
        b.TextHolder:SetWidth(20)
        b.Name:SetText("Long name"); b.Level:SetText("60"); b.Class:SetText("Warrior")
        b.StateDisplay:SetWidth(0)
        b:LayoutScaledContent()
        T.eq(b.GetActiveBaseHeight(),70)
        T.eq(select(2,b.MostRecentInteraction:GetPoint()),b.Name)
        size=2
        b:LayoutScaledContent()
        T.eq(b.GetActiveBaseHeight(),87)
        T.eq(select(2,b.MostRecentInteraction:GetPoint()),b.Level)
        T.eq(b.Level:GetWidth(),0)
    end)
    allies("social system requests toggle and hide for an active side window",function()
        local event,id
        local frame={GetActiveSideWindowType=function() return 2 end,TriggerEvent=function(_,e,i) event,id=e,i end}
        local view=Mixin({},SocialUISystemMixin)
        function view:GetSocialUI() return frame end
        view:SocialUIRequestToggleSideWindow(1)
        T.eq(id,1); T.eq(event,SocialUIFrameMixin.Event.SideWindowShowRequested)
        view:SocialUIRequestToggleSideWindow(2)
        T.eq(id,2); T.eq(event,SocialUIFrameMixin.Event.SideWindowHideRequested)
        view:SocialUIRequestHideSideWindow(3)
        T.eq(id,3); T.eq(event,SocialUIFrameMixin.Event.SideWindowHideRequested)
    end)
end

do
    local function ignore(name,fn)
        test("social ignore gaps: forever "..name,function()
            T.finally(H.snapshot())
            local st=H.stubClient({client=assert(H.clientSurface("forever",".")),widgets=true,gameData=true,
                level8=true,level9=true,uiSource=H.uiSourceDir("forever")})
            st.onUIFailure=function(path) error(path) end
            st.character.set({social={ignores={"Alpha","Beta"},blocked={{bnetAccountID=43,accountName="Gamma"}}}})
            fn(st)
        end)
    end
    ignore("grouped headers and recycled rows resolve the correct name",function()
        local list=CreateFrame("Frame",nil,UIParent,"SocialUIIgnoreListFrameTemplate")
        list:FullRefresh()
        local data=list.ScrollBox:GetDataProvider()
        T.eq(data:GetSize(),5)
        local header=CreateFrame("Frame",nil,list,"SocialUIIgnoreListHeaderTemplate")
        header:Initialize(data:Find(1))
        T.eq(header.Text:GetText(),SOCIAL_UI_IGNORE_LIST_IGNORE_HEADER)
        local row=CreateFrame("Button",nil,list,"SocialUIIgnoreListEntryTemplate")
        row:Initialize(data:Find(3))
        T.eq(row:GetBlockType(),Enum.SocialUIBlockType.Ignore)
        T.eq(row:GetBlockIndex(),2); T.eq(row.Name:GetText(),"Beta")
        header:Initialize(data:Find(4))
        T.eq(header.Text:GetText(),SOCIAL_UI_IGNORE_LIST_BATTLE_NET_BLOCK_HEADER)
        row:Initialize(data:Find(5))
        T.eq(row:GetBlockType(),Enum.SocialUIBlockType.BattleNetInviteBlock)
        T.eq(row:GetBlockIndex(),1); T.eq(row.Name:GetText(),"Gamma")
    end)
    for _,client in ipairs({"era","forever"}) do
        test("social ignore gaps: "..client.." Battle.net selection uses list indices independently of ignores",function()
            T.finally(H.snapshot())
            local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,
                level8=true,level9=true,uiSource=H.uiSourceDir(client)})
            st.character.set({social={ignores={"Alpha"},blocked={{bnetAccountID=43},{bnetAccountID=71}}}})
            T.eq(BNGetSelectedBlock(),0)
            C_FriendList.SetSelectedIgnore(1)
            BNSetSelectedBlock(71)
            T.eq(BNGetSelectedBlock(),0)
            BNSetSelectedBlock(2)
            T.eq(BNGetSelectedBlock(),2)
            T.eq(BNGetBlockedInfo(BNGetSelectedBlock()),71)
            BNSetBlocked(43,false)
            T.eq(BNGetSelectedBlock(),1)
            T.eq(BNGetBlockedInfo(BNGetSelectedBlock()),71)
            BNSetBlocked(71,false)
            T.eq(BNGetSelectedBlock(),0)
            T.eq(C_FriendList.GetSelectedIgnore(),1)
        end)
    end
    ignore("first selection skips headers and unblock routes by account type",function()
        local list=CreateFrame("Frame",nil,UIParent,"SocialUIIgnoreListFrameTemplate")
        list:FullRefresh()
        local data=list.ScrollBox:GetDataProvider()
        T.eq(list.selectionBehavior:GetFirstSelectedElementData(),data:Find(2))
        T.eq(list.UnblockButton:IsEnabled(),true)
        list.selectionBehavior:SelectElementData(data:Find(3))
        T.eq(C_FriendList.GetSelectedIgnore(),2)
        list.UnblockButton:Click()
        T.eq(C_FriendList.GetNumIgnores(),1)
        T.eq(C_FriendList.GetIgnoreName(1),"Alpha")
        list:OnEvent("IGNORELIST_UPDATE")
        data=list.ScrollBox:GetDataProvider()
        list.selectionBehavior:SelectElementData(data:Find(4))
        T.eq(BNGetSelectedBlock(),1)
        list.UnblockButton:Click()
        T.eq(BNGetNumBlocked(),0); T.eq(C_FriendList.GetNumIgnores(),1)
        list:OnEvent("BN_BLOCK_LIST_UPDATED")
        T.eq(list.ScrollBox:GetDataProvider():GetSize(),2)
    end)
    ignore("block button adds a cooperating player by full name",function()
        H.stub(_G,"UnitCanCooperate",function() return true end)
        H.stub(_G,"UnitIsHumanPlayer",function() return true end)
        H.stub(NameUtil,"GetUnmodifiedUnitFullName",function(unit) T.eq(unit,"target"); return "Delta-Realm" end)
        local list=CreateFrame("Frame",nil,UIParent,"SocialUIIgnoreListFrameTemplate")
        list.BlockButton:Click()
        T.eq(C_FriendList.GetIgnoreName(3),"Delta-Realm")
    end)
    ignore("empty list disables unblock and visibility controls event subscriptions",function(st)
        st.character.set({social={ignores={},blocked={}}})
        local list=CreateFrame("Frame",nil,UIParent,"SocialUIIgnoreListFrameTemplate")
        list:Hide(); list:Show()
        T.eq(list:IsEventRegistered("IGNORELIST_UPDATE"),true)
        T.eq(list:IsEventRegistered("BN_BLOCK_LIST_UPDATED"),true)
        T.eq(list.UnblockButton:IsEnabled(),false)
        list:Hide()
        T.eq(list:IsEventRegistered("IGNORELIST_UPDATE"),false)
        T.eq(list:IsEventRegistered("BN_BLOCK_LIST_UPDATED"),false)
    end)
end

for _,client in ipairs({"era","forever"}) do
    local function memberTest(name,fn)
        test("community member gaps: "..client.." "..name,function()
            T.finally(H.snapshot())
            local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,
                level8=true,level9=true,uiSource=H.uiSourceDir(client)})
            st.onUIFailure=function(path) error(path) end
            local presence=Enum.ClubMemberPresence
            local club={clubId=12,clubType=Enum.ClubType.Guild,name="Guild",members={
                {memberId=3,name="Ada",presence=presence.Online,role=1,level=20,profession1ID=7,profession1Name="Alchemy",profession1Rank=50},
                {memberId=4,name="Ben",presence=presence.Offline,role=2,level=60},
                {memberId=5,name="Cora",presence=presence.Away,role=3,level=42,profession2ID=7,profession2Name="Alchemy",profession2Rank=95}},
                streams={{streamId=8,memberIds={4}}}}
            st.character.set({social={clubsEnabled=true,clubs={club}}})
            local frame=CreateFrame("Frame")
            function frame:GetSelectedClubId() return 12 end
            function frame:GetSelectedStreamId() return 8 end
            function frame:GetSelectedClubInfo() return club end
            local list=Mixin(CreateFrame("Frame",nil,frame),CommunitiesMemberListMixin)
            frame.MemberList=list
            list.MemberCount=list:CreateFontString(nil, nil, "GameFontNormal")
            list.ScrollBox=CreateFrame("Frame",nil,list)
            function list.ScrollBox:SetDataProvider(p) self.data=p end
            function list.ScrollBox:ForEachFrame() end
            list.ColumnDisplay=CreateFrame("Frame",nil,list)
            function list.ColumnDisplay:LayoutColumns(columns,extra) self.extra=extra end
            list.invitations,list.professionDisplay={},{}
            list.expandedDisplay,list.showOfflinePlayers=true,false
            fn(list,club,presence)
        end)
    end
    memberTest("stream scope, offline filtering and deferred presence updates",function(list,club,p)
        list:UpdateMemberList()
        T.eq(#list.allMemberList,3); T.eq(#list.sortedMemberList,2)
        T.eq(list.sortedMemberLookup[4],nil)
        list:OnEvent("CLUB_MEMBER_PRESENCE_UPDATED",18,4,p.Online)
        T.ok(not list:IsSortDirty())
        list:OnEvent("CLUB_MEMBER_PRESENCE_UPDATED",12,4,p.Online)
        T.eq(list:IsSortDirty(),true); T.eq(#list.sortedMemberList,2)
        list:OnUpdate()
        T.eq(#list.sortedMemberList,3); T.ok(not list:IsSortDirty())
        list.expandedDisplay=false
        list:UpdateMemberList()
        T.eq(#list.sortedMemberList,1); T.eq(list.sortedMemberList[1].memberId,4)
    end)
    memberTest("column direction survives roster refresh and profession headers collapse",function(list)
        list:UpdateMemberList()
        list:SortByColumnIndex(1)
        T.eq(list.sortedMemberList[1].level,42)
        list:SortByColumnIndex(1)
        T.eq(list.sortedMemberList[1].level,20)
        list:UpdateMemberList()
        T.eq(list.sortedMemberList[1].level,20)
        list:SetGuildColumnIndex(2)
        T.eq(list.ColumnDisplay.extra.attribute,"profession")
        T.eq(list.ScrollBox.data:GetSize(),1)
        T.eq(list.ScrollBox.data:Find(1).memberInfo.professionHeaderId,7)
        list:SetProfessionCollapsed(7,false)
        T.eq(list.ScrollBox.data:GetSize(),3)
        list:SortByColumnIndex(7)
        T.eq(list.sortedProfessionList[2].memberId,5)
        list:SetProfessionCollapsed(7,true)
        T.eq(list.ScrollBox.data:GetSize(),1)
    end)
    memberTest("invitation removal and recycled member rank, status and header",function(list,club,p)
        list.invitations={{invitee={memberId=6,name="Join"}}}
        list:UpdateMemberList()
        T.eq(list.ScrollBox.data:Find(3).invitationHeaderCount,1)
        local row=CreateFrame("Button",nil,CreateFrame("Frame",nil,list.ScrollBox),"CommunitiesMemberListEntryTemplate")
        row:Init({memberInfo=club.members[1]},true)
        T.eq(row:GetMemberId(),3); T.eq(row.NameFrame.RankIcon:IsShown(),true)
        row:OnEvent("CLUB_MEMBER_ROLE_UPDATED",12,3,Enum.ClubRoleIdentifier.Member)
        T.eq(row.NameFrame.RankIcon:IsShown(),false)
        row:Init({memberInfo=club.members[2]},true)
        T.eq(row.Zone:GetText(),COMMUNITIES_PRESENCE_OFFLINE)
        row:Init(list.ScrollBox.data:Find(4),true)
        T.eq(row.CancelInvitationButton:IsShown(),true)
        row:Init(list.ScrollBox.data:Find(3),true)
        T.eq(row:GetMemberId(),nil); T.eq(row.CancelInvitationButton:IsShown(),false)
        list:OnEvent("CLUB_MEMBER_ADDED",12,6)
        T.eq(#list.invitations,0); T.eq(list.ScrollBox.data:GetSize(),2)
    end)
    memberTest("expanded roster hides channel controls without losing voice identity",function(list)
        list:SetVoiceChannel({channelID=17,isActive=true})
        T.eq(list:GetVoiceChannelID(),17); T.eq(list:GetVoiceChannel(),nil)
        list.expandedDisplay=false
        T.eq(list:GetVoiceChannel().isActive,true)
        local dropdown=Mixin(CreateFrame("Frame",nil,list:GetParent()),CommunityMemberListDropdownMixin)
        dropdown.NotificationOverlay=CreateFrame("Frame")
        dropdown.NotificationOverlay.UnreadNotificationIcon=dropdown:CreateTexture()
        dropdown.NotificationOverlay.Flash=dropdown:CreateTexture()
        dropdown:UpdateNotificationFlash(false)
        T.eq(dropdown.NotificationOverlay.Flash:IsShown(),false)
        dropdown:ResetCurrentIndex()
        T.eq(dropdown.currentIndex,1)
    end)
end

for _,client in ipairs({"era","forever"}) do
    local function ticketTest(name,fn)
        test("club ticket gaps: "..client.." "..name,function()
            T.finally(H.snapshot())
            local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,
                level8=true,level9=true,uiSource=H.uiSourceDir(client)})
            st.onUIFailure=function(path) error(path) end
            local clock={now=1700000000}
            H.stub(_G,"GetServerTime",function() return clock.now end)
            st.character.set({social={clubsEnabled=true,clubs={{clubId=24,clubType=Enum.ClubType.Character,name="Group",crossFaction=true,
                privileges={canCreateTicket=true,canDestroyTicket=true,canGetTicket=true},
                members={{memberId=3,name="Host",isSelf=true}},streams={{streamId=5}}}}}})
            fn(clock,st)
        end)
    end
    local function dialog()
        local d=CommunitiesTicketManagerDialog
        d:SetClubId(24); d:SetStreamId(5)
        return d
    end
    ticketTest("duration in seconds produces microsecond timestamps and expires on request",function(clock)
        C_Club.CreateTicket(24,4,120,5,true)
        local ticket=C_Club.GetTickets(24)[1]
        T.eq(ticket.creationTime,clock.now*1e6)
        T.eq(ticket.expirationTime,(clock.now+120)*1e6)
        T.eq(ClubTicketUtil.GetSecondsRemaining(ticket.expirationTime),120)
        C_Club.RequestTicket(ticket.ticketId)
        T.eq(C_Club.GetLastTicketResponse(ticket.ticketId),0)
        clock.now=clock.now+120
        T.eq(ClubTicketUtil.IsTicketExpired(ticket),false)
        clock.now=clock.now+1
        T.eq(ClubTicketUtil.IsTicketExpired(ticket),true)
        C_Club.RequestTicket(ticket.ticketId)
        T.eq(C_Club.GetLastTicketResponse(ticket.ticketId),10)
    end)
    ticketTest("legacy ticket responses with Unix seconds remain usable",function(clock,st)
        st.character.set({social={clubTickets={legacy={club={clubId=32},ticket={expirationTime=clock.now+10}}}}})
        C_Club.RequestTicket("legacy")
        T.eq(C_Club.GetLastTicketResponse("legacy"),0)
        clock.now=clock.now+11
        C_Club.RequestTicket("legacy")
        T.eq(C_Club.GetLastTicketResponse("legacy"),10)
    end)
    ticketTest("dialog open and stream change stay scoped to the same club",function(_,st)
        H.clock(st)
        -- Materialize the Communities panel before opening its standalone dialog.
        T.eq(CommunitiesFrame:IsShown(),false)
        local d=CommunitiesTicketManagerDialog
        st.fireEvent=function(event,...)
            if d:IsEventRegistered(event) then d:GetScript("OnEvent")(d,event,...) end
            return 1
        end
        T.eq(d:IsShown(),false)
        T.eq(d:GetUses(),50); T.eq(d:GetExpirationTime(),1800)
        CommunitiesTicketManagerDialog_Open(24,5)
        T.eq(d:IsShown(),true); T.eq(d:GetClubId(),24); T.eq(d:GetStreamId(),5)
        T.eq(d:GetHeight(),282); T.eq(d:IsEventRegistered("CLUB_TICKET_CREATED"),true)
        T.eq(st.beforeAdvance(),nil) -- Ticket list response creates the default link.
        T.eq(st.beforeAdvance(),nil) -- Creation event inserts it into the dialog.
        T.eq(#d:GetTickets(),1)
        T.eq(d.LinkIDText:GetText(),d:GetFirstTicketInfo().ticketId)
        d.MaximizeButton:Click()
        T.eq(d:GetHeight(),584); T.eq(d.InviteManager:IsShown(),true)
        CommunitiesTicketManagerDialog_OnStreamChanged(25,9)
        T.eq(d:GetStreamId(),5)
        CommunitiesTicketManagerDialog_OnStreamChanged(24,9)
        T.eq(d:GetStreamId(),9)
        d.Close:Click()
        T.eq(d:IsShown(),false); T.eq(d:IsEventRegistered("CLUB_TICKET_CREATED"),false)
        T.eq(d.refreshTicker:IsCancelled(),true)
        T.eq(#d:GetTickets(),0)
    end)
    ticketTest("default and unlimited links sort newest first and expire independently",function(clock)
        local d=dialog()
        d.shouldGenerateDefaultLink=true
        d:UpdateTickets()
        d:UpdateTickets()
        local first=d:GetFirstTicketInfo()
        T.eq(first.allowedRedeemCount,50); T.eq(first.defaultStreamId,5)
        T.eq(ClubTicketUtil.GetSecondsRemaining(first.expirationTime),1800)
        clock.now=clock.now+1
        d:SetUses(0); d:SetExpirationTime(0)
        d:GenerateLink()
        d:UpdateTickets()
        local newest=d:GetFirstTicketInfo()
        T.eq(newest.expirationTime,0); T.eq(newest.allowedRedeemCount,0)
        T.eq(d.UsesText:GetText(),COMMUNITIES_INVITE_MANAGER_USES_UNLIMITED)
        T.eq(d.ExpiresText:GetText(),COMMUNITIES_INVITE_MANAGER_EXPIRES_NEVER)
        clock.now=clock.now+1800
        d:RemoveExpiredTickets()
        T.eq(#d:GetTickets(),1); T.eq(d.LinkIDText:GetText(),newest.ticketId)
        T.eq(d.InviteManager.ScrollBox:GetDataProvider():GetSize(),1)
    end)
    ticketTest("created tickets filter by club and row revocation clears controls",function()
        local d=dialog()
        C_Club.CreateTicket(24,5,nil,5,true)
        local ticket=C_Club.GetTickets(24)[1]
        ticket.currentRedeemCount=2
        d:OnEvent("CLUB_TICKET_CREATED",49,ticket)
        T.eq(#d:GetTickets(),0)
        d:OnEvent("CLUB_TICKET_CREATED",24,ticket)
        T.eq(tostring(d.UsesText:GetText()),"3")
        local row=CreateFrame("Button",nil,CreateFrame("Frame",nil,d.InviteManager.ScrollBox),"CommunitiesTicketEntryTemplate")
        row:SetClubId(24); row:SetTicket(ticket)
        T.eq(row.Creator:GetText(),"Host")
        T.eq(row.Uses:GetText(),COMMUNITIES_INVITE_MANAGER_USES_FORMAT:format(3,5))
        T.eq(row.Link:GetText(),COMMUNITIES_INVITE_MANAGER_TICKET_FORMAT_CHARACTER:format(ticket.ticketId,GetCurrentRegionName(),UnitFactionGroup("player")))
        row:RevokeTicket()
        T.eq(#C_Club.GetTickets(24),0)
        T.eq(d.LinkIDText:GetText(),""); T.eq(d.Copy:IsEnabled(),false); T.eq(d.LinkToChat:IsEnabled(),false)
    end)
end

for _,client in ipairs({"era","forever"}) do
    local function guildTest(name,fn)
        test("guild detail gaps: "..client.." "..name,function()
            T.finally(H.snapshot())
            local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,
                level8=true,level9=true,uiSource=H.uiSourceDir(client)})
            st.onUIFailure=function(path) error(path) end
            local member={memberId=2,name="Scout",guid="Player-0-2",guildRankOrder=3,guildRank="Member",zone="Town"}
            st.character.set({
                guild={name="Guild",rankIndex=0,ranks={"Master","Officer","Member"},members={{name="Scout",rankIndex=2,guid=member.guid}},
                    rewards={{achievementID=0,itemID=88,itemName="Cape",iconTexture=230,repLevel=6,moneyCost=0},
                        {itemID=89},{achievementID=0,itemID=90,itemName="Tabard",iconTexture=231,repLevel=4,moneyCost=0}},
                    perks={{name="Ride",spellID=42,iconTexture=232}}},
                social={clubsEnabled=true,clubs={{clubId=21,clubType=Enum.ClubType.Guild,name="Guild",members={
                    {memberId=1,name="Lead",guildRankOrder=1,isSelf=true},member}}}},
                reputation={factions={{factionID=1168,name="Guild",standingID=5,min=3000,max=9000,value=4500}}}
            })
            fn(st,member)
        end)
    end
    guildTest("open roster details, apply permissions and refresh the selected member",function(st,member)
        local frame=CommunitiesFrame
        local d=frame.GuildMemberDetailFrame
        T.eq(d:IsShown(),false)
        frame:OpenGuildMemberDetailFrame(21,member)
        T.eq(d:GetClubId(),21); T.eq(d:GetMemberInfo().memberId,2)
        T.eq(d:IsShown(),true); T.eq(d.Name:GetText(),"Scout")
        T.eq(d.NoteBackground.PersonalNoteText:GetText(),GUILD_NOTE_EDITLABEL)
        T.eq(d.OfficerNoteBackground.OfficerNoteText:GetText(),GUILD_OFFICERNOTE_EDITLABEL)
        T.eq(d.GroupInviteButton:IsEnabled(),true); T.eq(d.RemoveButton:IsEnabled(),true)
        T.eq(d.RankDropdown:IsShown(),true)
        local state=st.character.state()
        state.guild.rankIndex=2
        local selected=state.social.clubs[1].members[2]
        selected.isRemoteChat,selected.zone=true,"Dock"
        d:OnEvent("GUILD_ROSTER_UPDATE",false)
        T.eq(d.ZoneText:GetText(),"Dock")
        T.eq(d.GroupInviteButton:IsEnabled(),false); T.eq(d.RemoveButton:IsEnabled(),false)
        T.eq(d.OfficerNoteBackground:IsShown(),false); T.eq(d.RankDropdown:IsShown(),false)
        T.eq(d.RankText:GetText(),"Member")
        frame:OpenGuildMemberDetailFrame(21,{name="No rank"})
        T.eq(d:IsShown(),false)
    end)
    guildTest("detail buttons use the selected member for group invite, removal and notes",function(_,member)
        local frame=CommunitiesFrame
        frame:OpenGuildMemberDetailFrame(21,member)
        local d=frame.GuildMemberDetailFrame
        local invited,popup,data
        H.stub(C_PartyInfo,"InviteUnit",function(name) invited=name end)
        H.stub(_G,"StaticPopup_Show",function(which,_,_,payload) popup,data=which,payload end)
        d.GroupInviteButton:Click()
        T.eq(invited,"Scout")
        d.RemoveButton:Click()
        T.eq(popup,"REMOVE_GUILDMEMBER"); T.eq(data.guid,member.guid)
        d.NoteBackground:GetScript("OnMouseUp")(d.NoteBackground)
        T.eq(popup,"SET_GUILD_COMMUNITIY_NOTE"); T.eq(data.isPublic,true)
        d.OfficerNoteBackground:GetScript("OnMouseUp")(d.OfficerNoteBackground)
        T.eq(data.isPublic,false); T.eq(data.guid,member.guid)
    end)
    guildTest("guild standing thresholds and capped reputation",function(st)
        local bar=CommunitiesFrame.GuildBenefitsFrame.FactionFrame.Bar
        bar:SetWidth(184)
        bar:OnShow()
        T.eq(bar.Progress:GetWidth(),46)
        T.eq(bar.Shadow:IsShown(),true)
        T.eq(bar:IsEventRegistered("UPDATE_FACTION"),true)
        local r=st.character.state().reputation.factions[1]
        r.max=r.min
        bar:OnEvent("UPDATE_FACTION")
        T.eq(bar.Progress:GetWidth(),181)
        T.eq(bar.Shadow:IsShown(),false)
        bar:OnHide()
        T.eq(bar:IsEventRegistered("UPDATE_FACTION"),false)
    end)
    guildTest("reward provider skips unresolved entries and row reuse clears requirements",function()
        local rewards=CommunitiesFrame.GuildBenefitsFrame.Rewards
        rewards:OnShow()
        -- The client lays a shown panel out before the list arrives. Without this the first OnSizeChanged runs inside the list update.
        rewards.ScrollBox:GetHeight()
        T.eq(rewards:IsEventRegistered("GUILD_REWARDS_LIST_UPDATE"),true)
        rewards:OnEvent("GUILD_REWARDS_LIST")
        local data=rewards.ScrollBox:GetDataProvider()
        T.eq(data:GetSize(),2); T.eq(data:Find(2).index,3)
        local row=CreateFrame("Button",nil,rewards,"CommunitiesGuildRewardsButtonTemplate")
        row:Init(data:Find(1))
        T.eq(row.itemID,88); T.eq(row.Name:GetText(),"Cape"); T.eq(row.SubText:IsShown(),true)
        row:Init(data:Find(2))
        T.eq(row.itemID,90); T.eq(row.Name:GetText(),"Tabard"); T.eq(row.SubText:IsShown(),false)
        T.eq(row.Money:IsShown(),false)
        rewards:OnHide()
        T.eq(rewards:IsEventRegistered("GUILD_REWARDS_LIST_UPDATE"),false)
    end)
    guildTest("perk display uses the guild spell and hides an empty list",function(st)
        local perks=CommunitiesFrame.GuildBenefitsFrame.Perks
        CommunitiesGuildPerks_Update(perks)
        local data=perks.ScrollBox:GetDataProvider()
        T.eq(data:GetSize(),1)
        local row=CreateFrame("Button",nil,perks,"CommunitiesGuildPerksButtonTemplate")
        row:Init(data:Find(1))
        T.eq(row.spellID,42); T.eq(row.Name:GetText(),"Ride"); T.eq(row.Icon:GetTexture(),232)
        st.character.state().guild.perks={}
        CommunitiesGuildPerks_Update(perks)
        T.eq(perks:IsShown(),false)
    end)
end

test("guild preference gaps: Forever account option lists are separate copies",function()
    T.eq(ok(9,function(ctx)
        ctx.state({account={preferredPlay={localeIDs={4,6},localeNames={"A","B"},datacenterLocalityIDs={9,12},datacenterLocalityNames={"West"}}}})
        local a=C_AccountServices
        local ids,names=a.GetPreferredLocales()
        local regions,labels=a.GetPreferredDatacenterLocalities()
        ids[1],names[2],regions[2],labels[1]=100,"changed",101,"changed"
        ids,names=a.GetPreferredLocales()
        regions,labels=a.GetPreferredDatacenterLocalities()
        return J(ids[1],names[2],regions[2],labels[1],labels[2])
    end,FOREVER),"returned [4|B|12|West|nil]")
end)

do
    local function preferences(name,fn)
        test("guild preference gaps: forever "..name,function()
            T.finally(H.snapshot())
            local st=H.stubClient({client=assert(H.clientSurface("forever",".")),widgets=true,gameData=true,
                level8=true,level9=true,clock=true,uiSource=H.uiSourceDir("forever")})
            st.onUIFailure=function(path) error(path) end
            st.capi.set({account={preferredPlay={localeIDs={4,6},localeNames={"A","B"},datacenterLocalityIDs={9,12},datacenterLocalityNames={"West"}}}})
            st.character.set({guild={name="Guild",rankIndex=0,preferred={loaded=true,canChangeLocale=true,canChangeDatacenterLocality=true,
                preferredLocaleID=4,preferredDatacenterLocalityID=9,changeCooldownDays=1}}})
            fn(st,st.character.state().guild.preferred)
        end)
    end
    preferences("zero skips the unchanged setting even when its feature is disabled",function(st,p)
        local _,_,_,localeTime,regionTime=C_GuildInfo.GetPreferredPlaySettings()
        T.eq(localeTime,0); T.eq(regionTime,0)
        p.canChangeDatacenterLocality=false
        T.eq(C_GuildInfo.SetPreferredPlaySettings(6,0),true)
        T.eq(p.preferredLocaleID,6); T.eq(p.preferredDatacenterLocalityID,9)
        T.eq(p.lastPreferredDatacenterLocalityChangeDate,nil)
        p.canChangeLocale,p.canChangeDatacenterLocality=false,true
        T.eq(C_GuildInfo.SetPreferredPlaySettings(0,12),true)
        T.eq(p.preferredLocaleID,6); T.eq(p.preferredDatacenterLocalityID,12)
    end)
    preferences("named frame stages locale and datacenter separately and respects cooldowns",function(st,p)
        CommunitiesFrame:Show()
        local f=CommunitiesFrame.GuildPreferredPlaySettingsFrame
        T.eq(f,CommunitiesFrameGuildPreferredPlaySettingsFrame)
        T.eq(f:IsShown(),false)
        f:Show()
        T.eq(f:IsEventRegistered("GUILD_PREFERRED_PLAY_SETTINGS_UPDATED"),true)
        T.eq(f.LocaleApplyButton:IsEnabled(),false)
        T.eq(f.DatacenterDropdown:GetMenuDescription().elements[2].text,"12")
        T.ok(f.LocaleDropdown:Pick(2))
        T.eq(f.stagedLocaleID,6); T.eq(p.preferredLocaleID,4)
        T.eq(f.LocaleApplyButton:IsEnabled(),true)
        f.LocaleApplyButton:Click()
        T.eq(p.preferredLocaleID,6); T.eq(p.preferredDatacenterLocalityID,9)
        f:OnEvent("GUILD_PREFERRED_PLAY_SETTINGS_UPDATED")
        T.ok(f.LocaleDropdown:Pick(1))
        T.eq(f.LocaleApplyButton:IsEnabled(),false)
        T.ok(f.LocaleApplyButton.lockoutTooltipText)
        T.ok(f.DatacenterDropdown:Pick(2))
        T.eq(f.DatacenterApplyButton:IsEnabled(),true)
        f.DatacenterApplyButton:Click()
        T.eq(p.preferredLocaleID,6); T.eq(p.preferredDatacenterLocalityID,12)
        p.lastPreferredLocaleChangeDate=time()-86400
        f:RefreshState()
        T.eq(f.LocaleApplyButton:IsEnabled(),true)
        T.eq(f.LocaleApplyButton.lockoutTooltipText,nil)
    end)
    preferences("nonleaders see disabled settings and hidden unsupported fields",function(st,p)
        st.character.state().guild.rankIndex=2
        p.canChangeLocale=false
        CommunitiesFrame:Show()
        local f=CommunitiesFrame.GuildPreferredPlaySettingsFrame
        f:Show()
        T.eq(f.NotGuildMasterNotice:IsShown(),true)
        T.eq(f.LocaleDropdown:IsShown(),false); T.eq(f.LocaleApplyButton:IsShown(),false)
        T.eq(f.DatacenterDropdown:IsEnabled(),false); T.eq(f.DatacenterApplyButton:IsEnabled(),false)
        f:Hide()
        T.eq(f:IsEventRegistered("GUILD_PREFERRED_PLAY_SETTINGS_UPDATED"),true)
    end)
end

for _,toc in ipairs({ERA,FOREVER}) do
    local label="guild achievement gaps: "..toc.." "
    test(label.."criteria IDs, chain ends and hyperlink completion are independent",function()
        T.eq(ok(9,function(ctx)
            ctx.character({achievements={
                [8]={name="One",nextAchievementID=12,eligible=false,criteria={{criteriaID=88,criteriaString="Run"},
                    {criteriaID=55,criteriaString="Win",quantity=3,reqQuantity=4,eligible=false}}},
                [12]={name="Two",previousAchievementID=8,completed=true}}})
            local text,_,_,quantity,required,_,_,_,_,id,eligible=GetAchievementCriteriaInfoByID(8,55)
            local link="|cffffff00|Hachievement:8:Player-1-1:1:1:1:25:0:0:0:0|h[One]|h|r"
            return J(text,quantity,required,id,eligible,GetAchievementCriteriaInfoByID(8,2)==nil,IsAchievementEligible(8),
                J(GetNextAchievement(8)),GetPreviousAchievement(12),GetNextAchievement(12)==nil,
                J(GetAchievementInfoFromHyperlink(link)),GetAchievementInfoFromHyperlink("|Hitem:8|h[Other]|h")==nil)
        end,toc),"returned [Win|3|4|55|false|true|false|12|true|8|true|8|true|true]")
    end)
    test(label.."category points, search progress and recent completions use the current catalog",function()
        T.eq(ok(9,function(ctx)
            ctx.character({achievements={categories={{id=11},{id=12,parentID=11},{id=14,isGuild=true}},
                [1]={name="Race",categoryID=11,points=5,completed=true,month=1,day=3,year=26},
                [2]={name="Rank",categoryID=12,points=10,completed=true,month=12,day=4,year=25},
                [3]={name="Group",categoryID=14,points=30,isGuild=true,completed=true},
                [4]={name="Win",categoryID=12,points=20}}})
            local guild=GetGuildCategoryList()
            local totals=J(J(GetNumCompletedAchievements()),J(GetNumCompletedAchievements(true)),guild[1],
                GetCategoryAchievementPoints(11),GetCategoryAchievementPoints(11,true),
                J(GetLatestCompletedAchievements()),GetLatestCompletedAchievements(true))
            SetAchievementSearchString("ra")
            local search=J(GetAchievementSearchSize(),GetAchievementSearchProgress(),GetNumFilteredAchievements())
            ClearAchievementSearchString()
            return J(totals,search,GetAchievementSearchProgress())
        end,toc),"returned [3|2|1|1|14|5|15|1|2|3|4|4|2|0]")
    end)
    test(label.."statistics and friend totals track the inspected unit",function()
        T.eq(ok(9,function(ctx)
            ctx.character({target={name="Other",player=true,guid="Player-1-10"},achievements={
                categories={{id=1},{id=2,isStatistic=true}},
                [7]={categoryID=1,completed=true},[8]={categoryID=1},[9]={categoryID=2,statistic="71"},
                comparisons={target={[8]={completed=true},[9]={statistic="16"}}}}})
            SetAchievementComparisonUnit("target")
            local stats=GetStatisticsCategoryList()
            local before=J(stats[1],J(GetStatistic(2,1)),GetStatistic(9),GetComparisonStatistic(9),
                J(GetNumComparisonCompletedAchievements()),GetComparisonCategoryNumAchievements(1),GetLatestCompletedComparisonAchievements())
            ClearAchievementComparisonUnit()
            return J(before,GetComparisonStatistic(9)==nil,GetComparisonCategoryNumAchievements(1))
        end,toc),"returned [2|71|false|9|71|16|2|1|1|8|true|0]")
    end)
end

test("guild achievement gaps: Forever contributor requests are deferred and scoped to the achievement",function()
    T.eq(ok(9,function(ctx)
        ctx.character({achievements={[9]={isGuild=true,completed=true,guildMembers={"One","Two"}},
            [10]={isGuild=true,completed=true,guildMembers={"Other"}}}})
        local events=watch("RECEIVED_ACHIEVEMENT_MEMBER_LIST")
        GetGuildAchievementMembers(9)
        local pending=J(#events,GetGuildAchievementNumMembers(9),GetGuildAchievementMemberInfo(9,1)==nil)
        ctx.advance(0)
        return J(pending,#events,events[1],GetGuildAchievementNumMembers(9),GetGuildAchievementMemberInfo(9,2),
            GetGuildAchievementMemberInfo(9,3)==nil,GetGuildAchievementNumMembers(10))
    end,FOREVER),"returned [0|0|true|1|RECEIVED_ACHIEVEMENT_MEMBER_LIST|9|2|Two|true|0]")
end)

test("guild achievement gaps: Forever reputation compares actual guild standing to the required reaction",function()
    T.eq(ok(9,function(ctx)
        ctx.character({guild={name="Guild"},reputation={factions={{factionID=1168,standingID=5}}},
            achievements={[2]={isGuild=true,guildRepLevel=6},[3]={isGuild=true}}})
        local before=J(GetAchievementGuildRep(2))
        ctx.character({reputation={factions={{factionID=1168,standingID=6}}}})
        return J(before,J(GetAchievementGuildRep(2)),GetAchievementGuildRep(3))
    end,FOREVER),"returned [true|false|6|true|true|6|false|false|0]")
end)
for _,client in ipairs({"era","forever"}) do
    local function panel(name,fn)
        test("panel control gaps: "..client.." "..name,function()
            T.finally(H.snapshot())
            local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,
                level8=true,level9=true,uiSource=H.uiSourceDir(client)})
            st.onUIFailure=function(path) error(path) end
            fn(CreateFrame("Frame"),CreateFrame("Button"))
        end)
    end
    panel("slider finalization clamps and preserves input origin",function(f,b)
        Mixin(f,SliderAndEditControlMixin)
        f.ValueBox=CreateFrame("EditBox")
        f.Label=f:CreateFontString(nil, nil, "GameFontNormal")
        f.Slider=CreateFrame("Slider")
        function f.ValueBox:SetOnValueFinalizedCallback(fn) self.commit=fn end
        function f.Slider:SetValue(value,user) self.input={value,user} end
        f:SetupSlider(2,8,4,2,"Size")
        T.eq(f.Label:GetText(),"Size")
        T.eq(f.ValueBox:GetNumber(),4)
        f.ValueBox.commit(9)
        T.same(f.Slider.input,{8,true})
        f:SetValue(-1,false)
        T.same(f.Slider.input,{2,false})
        local result
        f:SetCallback(function(v,user) result={v,user} end)
        f:OnSliderValueChanged(6,false)
        T.same(result,{6,false})
        T.eq(f.ValueBox:GetNumber(),6)
        if client=="forever" then
            Mixin(f,SliderWithButtonsAndLabelMixin)
            f.IncrementButton=b
            f.DecrementButton=CreateFrame("Button")
            f:OnSliderValueChanged(8)
            T.eq(b:IsEnabled(),false)
            f:Decrement()
            T.same(f.Slider.input,{6,true})
        end
    end)
    panel("button controller and direct drag forward to distinct targets",function(f,b)
        b:SetParent(f)
        local trace=""
        function f:InitButton() trace=trace.."init" end
        function f:UpdateButton() trace=trace.."update" end
        function b:StartMoving() trace=trace.."move" end
        function b:StopMovingOrSizing() trace=trace.."stop" end
        ButtonControllerMixin.OnLoad(b)
        ButtonControllerMixin.OnShow(b)
        ClickToDragMixin.OnLoad(b)
        ClickToDragMixin.OnDragStart(b)
        ClickToDragMixin.OnDragStop(b)
        T.eq(trace,"initupdatemovestop")
    end)
    panel("resize preserves the target handler and respects active bounds",function(f,b)
        Mixin(b,PanelResizeButtonMixin)
        local width,stopped,sizing
        f:SetScript("OnSizeChanged",function(_,w) width=w end)
        function f:StartSizing(edge,mouse) sizing=mouse and edge end
        b:Init(f,20,10,80,70)
        b:SetOnResizeStoppedCallback(function(target) stopped=target end)
        b:SetOnResizeCallback(function(_,w,h,active) b.report={w,h,active} end)
        local change=f:GetScript("OnSizeChanged")
        change(f,42,15)
        T.eq(width,42)
        T.eq(b.report~=nil,client=="era")
        b:Disable()
        b:OnMouseDown()
        T.eq(b:IsActive(),client=="era")
        b:Enable()
        b:OnMouseDown()
        T.eq(sizing,"BOTTOMRIGHT")
        b:SetMinWidth(25)
        change(f,18,90)
        T.same(b.report,{25,70,true})
        T.eq(f:GetWidth(),25)
        T.eq(f:GetHeight(),70)
        b:OnMouseUp()
        T.eq(stopped,f)
        T.eq(b:IsActive(),false)
    end)
    panel("drag suspension and callback priority",function(f,b)
        Mixin(b,PanelDragBarMixin)
        local trace=""
        function f:StartMoving() trace=trace.."start" end
        function f:StopMovingOrSizing() trace=trace.."stop" end
        function f.onDragStartCallback() trace=trace.."veto";return false end
        b:Init(f)
        b:SetDragSuspended(true)
        b:OnDragStart()
        T.eq(trace,"")
        b:SetDragSuspended(false)
        b:OnDragStart()
        T.eq(trace,"veto")
        b:SetOnDragStartCallback(function() return true end)
        b:OnDragStart()
        b:SetOnDragStopCallback(function() return false end)
        b:OnDragStop()
        T.eq(trace,"vetovetostart")
        b:SetOnDragStopCallback(nil)
        b:OnDragStop()
        T.eq(trace,"vetovetostartstop")
    end)
    panel("tab events and pressed atlas",function(f,b)
        b:SetParent(f)
        local level=b:GetFrameLevel()
        PanelTabButtonMixin.OnLoad(b)
        T.eq(b:GetFrameLevel(),level+4)
        T.ok(b:IsEventRegistered("DISPLAY_SIZE_CHANGED"))
        Mixin(b,AlphaHighlightButtonMixin)
        b.NormalTexture={GetAtlas=function() return "normal" end}
        b.PushedTexture={GetAtlas=function() return "pushed" end}
        function b:SetHighlightAtlas(v) self.atlas=v end
        b:OnMouseDown()
        T.eq(b.atlas,"pushed")
        b:OnMouseUp()
        T.eq(b.atlas,"normal")
    end)
    if client=="forever" then
        panel("locked bar ignores clicks and explicit updates avoid duplicate callbacks",function(f,b)
            Mixin(b,ExpandBarMixin)
            b.ExpandButton=CreateFrame("Button")
            function b.ExpandButton:SetExpandedState(state) self.state=state end
            local n=0
            b:SetExpandTarget(f)
            b:SetOnToggleCallback(function(value,user) n=n+1;T.eq(value,true);T.eq(user,false) end)
            b:SetExpandedState(false,true)
            b:OnClick()
            T.eq(f:IsShown(),false)
            T.eq(b.ExpandButton:IsShown(),false)
            b:SetExpanded(true,false)
            b:SetExpanded(true,false)
            T.eq(b.ExpandButton.state,true)
            T.eq(n,1)
        end)
    end
end
do
    local function radial(name,fn)
        test("pad flyout gaps: forever "..name,function()
            T.finally(H.snapshot())
            local st=H.stubClient({client=assert(H.clientSurface("forever",".")),widgets=true,gameData=true,
                level8=true,level9=true,uiSource=H.uiSourceDir("forever"),clock={start=1}})
            st.onUIFailure=function(path) error(path) end
            local f=Mixin(CreateFrame("Frame"),GamepadFlyoutMixin)
            f.SelectionArrow=CreateFrame("Frame")
            f.SelectionArrow.Texture=f.SelectionArrow:CreateTexture()
            f.SelectionIndicator=f:CreateTexture()
            f.Background=f:CreateTexture()
            f.buttons,f.SlotBackdrops={},{}
            for i=1,8 do f.SlotBackdrops[i]=f:CreateTexture() end
            function f:Layout() self.laidOut=true end
            local b=CreateFrame("CheckButton")
            b:SetWidth(45)
            b.activeButtonShape="Square"
            fn(f,b,st)
        end)
    end
    if H.uiSourceDir("forever") then
        radial("stock popup methods reach both radial descendants",function(_,b,st)
            b.popupCrossAxisSize=38
            function b:GetPopupDirection() return self.direction end
            function b:ClosePopup() self.closed=true end
            for _,name in ipairs({"GamepadFlyoutMixin","GamepadSpellFlyoutMixin"}) do
                for method in ("IsAttachedToButton GetDirection IsHorizontal GetCrossAxisSize SetBorderColor Close"):gmatch("%S+") do
                    T.eq(st.installedFrom[name.."."..method],"blizzard-ui")
                end
                local popup=CreateFromMixins(_G[name])
                popup.flyoutButton=b
                T.ok(popup:IsAttachedToButton(b))
                T.eq(popup:GetCrossAxisSize(),38)
                b.direction="RIGHT"
                T.ok(popup:IsHorizontal())
                b.direction="UP"
                T.eq(popup:GetDirection(),"UP")
                T.eq(popup:IsHorizontal(),false)
                popup.Background={}
                for _,key in ipairs({"Start","HorizontalMiddle","VerticalMiddle","End"}) do
                    popup.Background[key]=b:CreateTexture()
                end
                popup:SetBorderColor(.25,.5,.75)
                for _,texture in pairs(popup.Background) do
                    local r,g,blue=texture:GetVertexColor()
                    T.same({r,g,blue},{64/255,128/255,191/255})
                end
                b.closed=false
                popup:Close()
                T.ok(b.closed)
            end
        end)
    end
    radial("sparse layout and attachment preserve parent and frame size",function(f,b)
        f:SetSize(180,170)
        local parent=CreateFrame("Frame")
        b:SetParent(parent)
        b.Arrow=b:CreateTexture()
        function b:GetCenter() return 101,42 end
        function b:ReapplyStyle() self.restored=true end
        local child=CreateFrame("Button")
        child.layoutIndex=2
        function child:UpdateButtonArt() self.art=self.style.iconSize end
        function child:UpdateMouseState() self.updated=true end
        f.buttons={child}
        f:UpdateLayout(b)
        T.eq(child.art,36)
        T.ok(child.updated and f.laidOut)
        T.eq(f.SelectionIndicator:GetWidth(),36)
        T.eq(f.Background:GetAtlas(),"gamepad-flyout-square-base")
        T.eq(f.SlotBackdrops[2]:GetAtlas(),"gamepad-flyout-square-slot-backdrop")
        function f:GetChildSize() return 20,30 end
        T.same({f:LayoutChildren({})},{0,0,false})
        T.same({f:LayoutChildren({child})},{20,30,false})
        T.same({select(4,child:GetPoint())},{42,42})
        T.ok(f.SlotBackdrops[1]:IsShown())
        T.eq(f.SlotBackdrops[2]:IsShown(),false)
        T.same({f:CalculateFrameSize()},{180,170})
        f:AttachToButton(b)
        T.eq(f:GetParent(),UIParent)
        T.eq(b:GetParent(),f)
        T.eq(b.Arrow:IsShown(),false)
        T.eq(f:GetFrameStrata(),"DIALOG")
        T.same({select(4,f:GetPoint())},{101,42})
        f:DetatchFromButton()
        T.eq(b:GetParent(),parent)
        T.ok(b.Arrow:IsShown() and b.restored)
        b.activeButtonShape=nil
        b:SetWidth(27)
        f:UpdateLayout(b)
        T.eq(f.SelectionIndicator:GetWidth(),27)
        T.eq(f.Background:GetAtlas(),"gamepad-flyout-circular-base")
    end)
    radial("stick selects clockwise and release commits only occupied slots",function(f,b)
        f:UpdateLayout(b)
        local count=0
        local item={layoutIndex=8,UpdateMouseState=function() count=count+1 end,
            SetTooltip=function(self,t) T.eq(t,GameTooltip) end,Click=function(self) self.clicked=true end}
        f.buttons={item}
        function f:Close() self.closed=true end
        H.stub(_G,"GameTooltip_SetDefaultAnchor",function(t,owner) T.eq(owner,f) end)
        f:UpdateSelection(-1,1)
        T.eq(f.selection,item)
        T.same({select(4,f.SelectionArrow:GetPoint())},{-25,25})
        T.eq(f.SelectionIndicator:GetRotation(),math.pi-7*math.pi/4)
        f:UpdateSelection(-1,1)
        T.eq(count,1)
        f:UpdateSelection(0,.5)
        T.eq(item.isSelected,false)
        T.same({select(4,f.SelectionArrow:GetPoint())},{0,40})
        T.ok(f.SelectionIndicator:IsShown())
        f:UpdateSelection(0,.49)
        T.eq(f.SelectionIndicator:IsShown(),false)
        T.eq(f.closed,nil)
        f:UpdateSelection(-1,1)
        f:UpdateSelection(0,0)
        T.ok(item.clicked and f.closed)
        T.eq(f.selection,nil)
    end)
    radial("popup art, pressed mask and aura cancellation",function(f,b)
        Mixin(b,GamepadFlyoutPopupButtonMixin)
        b:UpdateButtonArt()
        for _,key in ipairs({"icon","CheckedTexture","CheckedOverlayTexture","DisabledTexture","IconMask",
            "HighlightTexture","NormalTexture","PushedTexture","SlotArt","SlotBackground"}) do b[key]=b:CreateTexture() end
        b.AutoCastOverlay=CreateFrame("Frame")
        for _,k in ipairs({"Corners","Mask","Shine"}) do b.AutoCastOverlay[k]=b:CreateTexture() end
        b.cooldown=CreateFrame("Cooldown")
        local active,cancelled=false
        H.stub(C_Spell,"IsActiveSpell",function(id) return id==21 and active end)
        H.stub(C_Spell,"CancelSpellByID",function(id) cancelled=id end)
        b.spellID=21
        f.buttons={b}
        f:UpdateLayout(b)
        T.eq(b.icon:GetWidth(),36)
        T.eq(b.SlotArt:IsShown(),false)
        T.eq(b:GetStateTexture(),b.NormalTexture)
        b:OnEnter()
        b:OnMouseDown("RightButton")
        T.ok(b.HighlightTexture:IsShown())
        b:OnMouseDown("LeftButton")
        T.eq(b.HighlightTexture:IsShown(),false)
        T.eq(b.IconMask:GetAtlas(),"gamepad-flyout-square-slot-down-mask")
        b:OnMouseUp("LeftButton")
        T.ok(b.HighlightTexture:IsShown())
        b:OnLeave()
        T.eq(b.IconMask:GetAtlas(),"gamepad-flyout-square-slot-mask")
        T.eq(b:HandleClick(),false)
        local spell=GamepadSpellFlyoutPopupButtonMixin
        spell.OnShow(b)
        T.ok(b:IsEventRegistered("UNIT_AURA"))
        active=true
        spell.OnEvent(b,"UNIT_AURA")
        T.ok(b.CheckedOverlayTexture:IsShown())
        spell.OnClick(b)
        T.eq(cancelled,21)
        spell.OnHide(b)
        T.eq(b:IsEventRegistered("UNIT_AURA"),false)
    end)
    radial("spell lifecycle and deferred close respect replacement owner",function(f,b,st)
        local calls=""
        for _,key in ipairs({"OnLoad","OnShow","OnHide"}) do
            H.stub(SpellFlyoutMixin,key,function(self) calls=calls..key;T.eq(self,f) end)
        end
        function f:SetUpGamepad() self.setup=true end
        function f:CloseIfWorldMapMaximized() end
        local spell=GamepadSpellFlyoutMixin
        T.eq(spell.ShowAllRanks(f),false)
        spell.OnLoad(f)
        spell.OnShow(f)
        T.ok(GamepadMode.IsBindingGroupActive(f.bindings))
        T.eq(f:GetScript("OnGamePadButtonDown"),f.OnGamePadButtonDown)
        function f:Close() self.closed=true end
        f:Show()
        f.flyoutButton=b
        T.eq(f:OnGamePadButtonDown("PAD1"),true)
        f.flyoutButton={}
        st.advance(.01)
        T.eq(f.closed,nil)
        f:OnGamePadButtonDown("PAD1")
        T.eq(f.closed,nil)
        st.advance(.01)
        T.ok(f.closed)
        spell.OnHide(f)
        if f.setup then T.eq(f.eventsRegistered,false) else T.eq(calls,"OnLoadOnShowOnHide") end
        T.eq(GamepadMode.IsBindingGroupActive(f.bindings),false)
        T.eq(f:GetScript("OnGamePadButtonDown"),nil)
    end)
end
for _,client in ipairs({"era","forever"}) do
    local era=client=="era"
    local function targetTest(name,fn)
        test("target control gaps: "..client.." "..name,function()
            T.finally(H.snapshot())
            local env,source=_G,H.uiSourceDir(client)
            local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,
                level8=true,level9=true,uiSource=source,clock={start=1},
                inspectUISource=source and function(_,scope) env=scope end})
            st.onUIFailure=function(path) error(path) end
            local f=Mixin(CreateFrame("Frame"),TargetFrameMixin)
            local c,m={},{}
            f.TargetFrameContent={TargetFrameContentContextual=c,TargetFrameContentMain=m}
            f.TargetFrameContainer={Portrait=f:CreateTexture(),FrameTexture=f:CreateTexture()}
            f.unit="target"
            fn(f,c,m,env)
        end)
    end
    targetTest("death labels, portrait pulse and threat timer",function(f,c,m,env)
        local dead,down=f:CreateFontString(),f:CreateFontString()
        local bars={DeadText=dead,UnconsciousText=down}
        m.HealthBarsContainer=bars
        f.deadText,f.unconsciousText=dead,down
        local t=Mixin(CreateFrame("Frame",nil,f),TargetOfTargetMixin)
        t.HealthBar,t.background,t.deadText,t.unconsciousText=bars,t:CreateTexture(),dead,down
        local connected=true
        H.stub(_G,"UnitHealth",function() return 0 end)
        H.stub(_G,"UnitIsConnected",function() return connected end)
        H.stub(_G,"UnitIsUnconscious",function() return true end)
        f:CheckDead()
        T.eq(dead:IsShown(),false)
        T.ok(down:IsShown())
        H.stub(_G,"UnitIsUnconscious",function() return false end)
        t:CheckDead()
        T.ok(dead:IsShown())
        T.eq(down:IsShown(),false)
        if era then T.eq(t.background:GetAlpha(),230/255) end
        connected=false
        t:CheckDead()
        T.eq(dead:IsShown(),false)
        H.stub(_G,"UnitIsPlayer",function() return true end)
        f.portrait=f.TargetFrameContainer.Portrait
        f.unitHPPercent,f.statusCounter,f.statusSign=.2,.375,1
        f:HealthUpdate(.25,"target")
        T.eq(f.statusSign,-1)
        T.eq(f.portrait:GetAlpha(),223/255)
        local count=0
        H.stub(env,"UnitFrame_UpdateThreatIndicator",function() count=count+1 end)
        f:OnUpdate(.5)
        T.eq(count,0)
        f:OnUpdate(.01)
        T.eq(count,1)
    end)
    targetTest("level, pet badge and raid marker visibility",function(f,c,m,env)
        f.highLevelTexture,f.levelText,f.petBattleIcon=f:CreateTexture(),f:CreateFontString(nil, nil, "GameFontNormal"),f:CreateTexture()
        c.HighLevelTexture,c.PetBattleIcon,m.LevelText=f.highLevelTexture,f.petBattleIcon,f.levelText
        m.LevelBackgroundCircle=f:CreateTexture()
        local level,pet,index=0,false,nil
        H.stub(env,era and "UnitLevel" or "UnitEffectiveLevel",function() return level end)
        H.stub(env,"UnitIsCorpse",function() return false end)
        H.stub(env,"UnitCanAttack",function() return false end)
        H.stub(env,"UnitIsWildBattlePet",function() return pet end)
        H.stub(env,"UnitIsBattlePetCompanion",function() return false end)
        H.stub(env,"UnitBattlePetType",function() return 1 end)
        H.stub(env,"PET_TYPE_SUFFIX",{"Humanoid"})
        H.stub(env,"UNIT_LEVEL_NON_ATTACKABLE",{r=1,g=.82,b=0})
        f:CheckLevel()
        T.ok(c.HighLevelTexture:IsShown())
        T.eq(m.LevelText:IsShown(),false)
        level=20
        f:CheckLevel()
        T.eq(tostring(m.LevelText:GetText()),"20")
        T.eq(c.HighLevelTexture:IsShown(),false)
        pet=true
        f:CheckBattlePet()
        T.eq(c.PetBattleIcon:IsShown(),era)
        if not era then T.eq(m.LevelBackgroundCircle:IsShown(),false) end
        c.RaidTargetIcon=f:CreateTexture()
        f.raidTargetIcon=c.RaidTargetIcon
        H.stub(env,"GetRaidTargetIndex",function() return index end)
        H.stub(env,"SetRaidTargetIconTexture",function(icon,id) icon.index=id end)
        f:UpdateRaidTargetIcon()
        T.eq(c.RaidTargetIcon:IsShown(),false)
        index=3
        f:UpdateRaidTargetIcon()
        T.ok(c.RaidTargetIcon:IsShown())
        T.eq(c.RaidTargetIcon.index,3)
    end)
    targetTest("cast anchor and cast cancellation",function(f,c)
        local bar=Mixin(CreateFrame("StatusBar",nil,f),TargetSpellBarMixin)
        f.spellbar,f.haveToT,f.auraRows=bar,true,1
        c.Auras=CreateFrame("Frame")
        function c.Auras:GetNumVisibleFlowLayoutLines() return f.auraRows end
        if not era then H.stub(_G,"InputUtil",{IsGamepadUIEnabled=function() return false end}) end
        bar:AdjustPosition()
        T.eq(select(5,bar:GetPoint()),era and -25 or -46)
        f.auraRows,f.spellbarAnchor=3,c.Auras
        function c.Auras:GetInheritableForbiddenAspects() return 4 end
        function bar:AddForbiddenAspects(value) self.aspects=value end
        bar:ClearAllPoints()
        bar:AdjustPosition()
        T.eq(select(2,bar:GetPoint()),c.Auras)
        if not era then T.eq(bar.aspects,4) end
        H.stub(_G,"UnitChannelInfo",function() end)
        H.stub(_G,"UnitCastingInfo",function() end)
        bar.casting,bar.updateEvent=true,"PLAYER_TARGET_CHANGED"
        bar:OnEvent(bar.updateEvent)
        T.eq(bar.casting,nil)
        T.eq(bar:IsShown(),false)
        T.eq(bar:GetValue(),0)
    end)
    if era then
        targetTest("foreign debuffs on hostile creatures",function(f)
            H.stub(_G,"GetCVarBool",function() return false end)
            H.stub(_G,"UnitIsUnit",function(a,b) return a==b end)
            H.stub(_G,"UnitCanAttack",function() return true end)
            H.stub(_G,"UnitIsPlayer",function() return false end)
            H.stub(_G,"UnitIsOtherPlayersPet",function() return false end)
            T.eq(f:ShouldShowDebuffs("target",nil,false,true),false)
            T.ok(f:ShouldShowDebuffs("target","player",false,true))
        end)
    else
        targetTest("target of target constrains mirrored aura rows",function(f,c,m,env)
            local a=CreateFrame("Frame")
            c.Auras=a
            function a:GetUnit() return "target" end
            for _,key in ipairs({"MaxBuffs","MaxDebuffs","PlayerIsTarget","TargetIsFriendly","FlowLayoutMirroredVertically",
                "ShowAuraCount","FlowLayoutMaximumLineSize","ConstrainedFlowLayoutLineSize","NumConstrainedFlowLayoutLines"}) do
                a["Set"..key]=function(self,value) self[key]=value end
            end
            function a:IsFlowLayoutMirroredVertically() return self.FlowLayoutMirroredVertically end
            function a:UpdateAllAuras() self.updated=true end
            H.stub(env,"PlayerFrame",{unit="player"})
            H.stub(env,"UnitIsUnit",function(a,b) return a==b end)
            H.stub(env,"UnitIsFriend",function() return true end)
            f.threatNumericIndicator=CreateFrame("Frame")
            f.threatNumericIndicator:SetHeight(10)
            f.totFrame=Mixin(CreateFrame("Frame",nil,f),TargetOfTargetMixin)
            f.TOT_AURA_ROW_WIDTH,f.buffsOnTop=80,true
            f:UpdateAuras()
            T.ok(a.updated)
            T.eq(a.MaxBuffs,32)
            T.eq(a.MaxDebuffs,16)
            T.eq(a.ConstrainedFlowLayoutLineSize,80)
            T.eq(a.NumConstrainedFlowLayoutLines,2)
            f:UpdateAuraContainerAnchors()
            T.eq(select(5,a:GetPoint()),4)
            f.totFrame:Hide()
            f.totFrame:OnHide()
            T.eq(a.ConstrainedFlowLayoutLineSize,122)
            T.eq(a.NumConstrainedFlowLayoutLines,0)
            f.maxBuffs,f.maxDebuffs=0,0
            f.totFrame:OnShow()
            T.eq(a:IsShown(),false)
        end)
        targetTest("health bar initialization and secondary portrait",function(f,c,m,env)
            local bar=Mixin(CreateFrame("StatusBar",nil,f),TargetFrameHealthBarMixin)
            function bar:InitializeTextStatusBar() self.initialized=true end
            bar:OnLoad()
            T.ok(bar.initialized)
            T.eq(bar.cvarLabel,"STATUS_TEXT_TARGET")
            local calls=""
            H.stub(env,"UnitFrameHealthBar_OnValueChanged",function(b,v) calls=calls..v end)
            H.stub(env,"TargetHealthCheck",function(b) calls=calls.."check" end)
            H.stub(env,"UnitFrameHealPredictionBars_UpdateSize",function(p) T.eq(p,f);calls=calls.."size" end)
            bar:OnValueChanged(12)
            bar:OnSizeChanged()
            T.eq(calls,"12checksize")
            H.stub(env,"UnitIsPlayer",function() return true end)
            H.stub(env,"UnitIsDead",function() return false end)
            H.stub(env,"UnitIsGhost",function() return false end)
            bar:SetMinMaxValues(0,100)
            bar:SetValue(20)
            f.HealthBar,f.Portrait=bar,f:CreateTexture()
            TargetOfTargetMixin.HealthCheck(f)
            T.eq(f.unitHPPercent,.2)
            T.eq(select(2,f.Portrait:GetVertexColor()),0)
        end)
        targetTest("Camelot PvP background, prestige and focus lock",function(f,c)
            for _,key in ipairs({"PvpBackgroundIcon","PvpIcon","PrestigePortrait","PrestigeBadge"}) do
                c[key]=f:CreateTexture()
            end
            T.eq(f:GetPortrait(),f.TargetFrameContainer.Portrait)
            T.eq(f:GetPvPIndicatorElements().pvpIcon,c.PvpBackgroundIcon)
            c.PvpBackgroundIcon:Hide()
            T.eq(f:ArePvPElementsShown(),false)
            f:ShowPrestigeLevel(c,"Horde",{badgeFileDataID=81})
            T.eq(c.PrestigeBadge:GetTexture(),81)
            T.eq(c.PvpIcon:IsShown(),false)
            f:ShowPvPIcon(c,"FFA")
            T.eq(c.PvpIcon:GetAtlas(),"UI-HUD-UnitFrame-Player-PVP-FFAIcon")
            T.eq(c.PrestigeBadge:IsShown(),false)
            f:HidePvPFrames(c)
            T.eq(c.PvpIcon:IsShown(),false)
            FocusFrameMixin.SetLock(f,true)
            T.ok(FocusFrameMixin.IsLocked(f))
            FocusFrameMixin.SetLock(f,false)
            T.eq(FocusFrameMixin.IsLocked(f),false)
        end)
        targetTest("boss layout follows last visible frame and side cast",function(f,c,m,env)
            Mixin(f,BossTargetFrameContainerMixin)
            local a,b=CreateFrame("Frame"),CreateFrame("Frame")
            f.BossTargetFrames={a,b}
            for _,boss in ipairs(f.BossTargetFrames) do
                Mixin(boss,BossTargetFrameMixin)
                boss.powerBarAlt=CreateFrame("Frame")
                boss.spellbar=Mixin(CreateFrame("StatusBar",nil,boss),BossSpellBarMixin)
            end
            function f:Layout() self.layouts=(self.layouts or 0)+1 end
            H.stub(env,"ManageFramePositions",function() end)
            b:Hide()
            f:SetSmallSize(true)
            T.eq(a:GetScale(),.75)
            T.eq(a.bottomPadding,10)
            T.eq(b.bottomPadding,0)
            b:Show()
            f:SetCastBarPosition(true)
            T.eq(a.bottomPadding,-20)
            T.eq(b.bottomPadding,-15)
            T.eq(select(5,a.spellbar:GetPoint()),-57)
            f:SetCastBarPosition(true)
            T.eq(f.layouts,2)
        end)
    end
end
for _,client in ipairs({"era","forever"}) do
    local function compactTest(name,fn,prefix)
        test((prefix or "compact control gaps: ")..client.." "..name,function()
            T.finally(H.snapshot())
            local env,source=_G,H.uiSourceDir(client)
            local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,
                level8=true,level9=true,uiSource=source,clock={start=1},
                inspectUISource=source and function(_,scope) env=scope end})
            st.onUIFailure=function(path) error(path) end
            local f=CreateFrame("Button","CompactControlTest")
            f.unit,f.displayedUnit,f.optionTable="player","player",{}
            fn(f,f.optionTable,env,st)
        end)
    end
    if client=="era" then
        compactTest("initial setup callback",function()
            T.eq(DefaultCompactUnitFrameOptions.updateAllSetupFunc,DefaultCompactUnitFrameSetup)
        end)
    end
    local function partyTest(name,fn)
        if H.uiSourceDir(client) then compactTest(name,fn,"compact party: ") end
    end
    partyTest("sort members, attach pets and update visibility",function(f,_,env)
        Mixin(f,CompactPartyFrameMixin)
        f.memberUnitFrames,f.petUnitFrames={},{}
        f.groupType,f.titleText=1,"Test party"
        f.title,f.borderFrame=CreateFrame("Button"),CreateFrame("Frame")
        f.title:SetHeight(5)
        f.borderFrame:Hide()
        H.stub(env,"MEMBERS_PER_RAID_GROUP",2)
        H.stub(env,"PartyFrame",{UpdatePaddingAndLayout=function() f.updated=true end})
        H.stub(env,"CompactRaidFrameContainer",{displayPets=true})
        local horizontal=false
        H.stub(env,"EditModeManagerFrame",{ShouldRaidFrameUseHorizontalRaidGroups=function() return horizontal end,
            ArePartyFramesForcedShown=function() return false end,UseRaidStylePartyFrames=function() return true end})
        H.stub(env,"IsInRaid",function() return false end)
        H.stub(env,"ShouldShowPartyFrames",function() return true end)
        H.stub(env,"GetNumSubgroupMembers",function() return 1 end)
        H.stub(env,"UnitExists",function() return true end)
        H.stub(env,"CompactUnitFrame_SetUpFrame",function(child,setup) child.setup=setup end)
        H.stub(env,"CompactUnitFrame_SetUnit",function(child,unit) child.unit=unit end)
        H.stub(env,"CompactUnitFrame_SetUpdateAllEvent",function(child,event) child.event=event end)
        for i=1,2 do
            local name=f:GetName().."Member"..i
            H.stub(_G,name,nil)
            f.memberUnitFrames[i]=CreateFrame("Button",name,f)
            f.memberUnitFrames[i]:SetSize(30,10)
            f.petUnitFrames[i]=CreateFrame("Button",nil,f)
            f.petUnitFrames[i]:SetSize(20,6)
        end
        f:OnLoad()
        T.eq(f.title:GetText(),"Test party")
        T.eq(f.title:IsEnabled(),false)
        T.eq(f:GetHeight(),37)
        local pet=f.petUnitFrames[1]
        T.eq(pet.groupType,1)
        T.eq(pet.event,"UNIT_PET")
        T.eq(pet.unit,"partypet1")
        horizontal=true
        f:SetFlowSortFunction(function(a,b) return a>b end)
        T.eq(f:GetHeight(),21)
        T.eq(f.petUnitFrames[2]:GetPoint(),"LEFT")
        T.eq(f.memberUnitFrames[1].unit,"player")
        T.eq(pet.unit,"pet")
        local names={}
        f:ApplyFunctionToAllFrames("all",function(child) names[#names+1]=child.unit end)
        T.same(names,{"player","party1","pet","partypet1"})
        env.CompactRaidFrameContainer.displayPets=false
        f:OnEvent("GROUP_ROSTER_UPDATE")
        T.eq(pet.unit,nil)
        f:Hide()
        f.updated=false
        f:UpdateVisibility()
        T.ok(f.updated and f:IsShown())
        if client=="forever" then
            local changes=0
            H.stub(env,"RaidTargetingFreeSelection",{UpdateVisibility=function() changes=changes+1 end})
            f:OnShow()
            f:OnHide()
            T.eq(changes,2)
        end
    end)
    partyTest("aura tooltips follow owner and boss buffs",function(f,_,env)
        local tip=CreateFrame("GameTooltip")
        H.stub(env,"GameTooltip",tip)
        H.stub(env,"GetAppropriateTooltip",function() return tip end)
        local calls={}
        function tip:SetUnitBuffByAuraInstanceID(unit,id,filter) calls[#calls+1]={unit,id,filter} end
        function tip:SetUnitDebuffByAuraInstanceID(unit,id) calls[#calls+1]={unit,id} end
        local icon=Mixin(CreateFrame("Button",nil,f),CompactDebuffMixin)
        icon.auraInstanceID,icon.filter=7,"HELPFUL"
        icon:OnEnter()
        icon.isBossBuff=true
        icon:GetScript("OnUpdate")(icon)
        tip:SetOwner(f,"ANCHOR_RIGHT")
        icon:GetScript("OnUpdate")(icon)
        icon:OnLeave()
        T.eq(icon:GetScript("OnUpdate"),nil)
        Mixin(icon,CompactBuffMixin)
        icon:OnEnter()
        icon:OnLeave()
        T.same(calls,{{"player",7},{"player",7,"HELPFUL"},{"player",7,"HELPFUL"}})
        Mixin(icon,CompactUnitFrameCenterStatusIconMixin)
        icon.tooltip="Away"
        T.ok(icon:OnEnter() and tip:IsShown())
        T.ok(icon:OnLeave() and not tip:IsShown())
    end)
    partyTest("private aura anchor reuse and removal",function(f)
        Mixin(f,CompactUnitIndividualPrivateAuraAnchorMixin)
        local args,removed
        H.stub(C_UnitAuras,"AddPrivateAuraAnchor",function(a) args=a return 42 end)
        H.stub(C_UnitAuras,"RemovePrivateAuraAnchor",function(id) removed=id end)
        function f:GetAuraSize() return 14 end
        function f:GetBorderScale() return 2 end
        f.GetDebuffAuraSize,f.GetDebuffBorderScale=f.GetAuraSize,f.GetBorderScale
        function f:TriggerPrivateAuraSettingsUpdate() self.changed=true end
        f:SetPrivateAuraAnchorUnit("player")
        T.eq(args.auraIndex,1)
        T.eq(args.isContainer,false)
        T.eq(args.iconInfo.iconWidth,14)
        T.eq(args.iconInfo.iconAnchor.relativeTo,f)
        T.eq(args.showCountdownFrame,client=="era" and true or nil)
        T.eq(args.showCooldownFrame,client=="forever" and true or nil)
        f.avoidPrivateAuraAnchorChange=true
        f:SetPrivateAuraAnchorUnit("player",true,true)
        T.ok(f.changed and not removed)
        f.avoidPrivateAuraAnchorChange=false
        f:SetPrivateAuraAnchorUnit(nil)
        T.eq(removed,42)
        T.eq(f.anchorID,nil)
    end)
    partyTest("cap predictions, show absorbs and hide disabled layers",function(f,o,env)
        f.healthBar=CreateFrame("StatusBar")
        f.healthBar:SetStatusBarTexture("health")
        f.healthBar:SetSize(100,10)
        f.healthBar:SetMinMaxValues(0,100)
        f.healthBar:SetValue(80)
        for _,name in ipairs({"myHealPrediction","otherHealPrediction","myHealAbsorb","totalAbsorb","overHealAbsorbGlow","overAbsorbGlow","myHealAbsorbLeftShadow","TotalAbsorbLeftShadow"}) do
            f[name]=f:CreateTexture()
        end
        o.displayHealPrediction=true
        H.stub(env,"CompactUnitFrame_GetHealthValues",function() return 10,50,30,0 end)
        CompactUnitFrame_UpdateHealPrediction(f)
        T.eq(f.otherHealPrediction:GetWidth(),15)
        T.ok(f.overAbsorbGlow:IsShown() and not f.totalAbsorb:IsShown())
        H.stub(env,"CompactUnitFrame_GetHealthValues",function() return 5,5,30,90 end)
        CompactUnitFrame_UpdateHealPrediction(f)
        T.eq(f.myHealAbsorb:GetWidth(),75)
        T.eq(f.totalAbsorb:GetWidth(),20)
        T.ok(f.overHealAbsorbGlow:IsShown() and f.myHealAbsorbLeftShadow:IsShown())
        o.displayHealPrediction=false
        CompactUnitFrame_UpdateHealPrediction(f)
        T.ok(not f.totalAbsorb:IsShown() and not f.myHealAbsorb:IsShown())
    end)
    partyTest("role icon width and health color precedence",function(f,o,env)
        f.roleIcon=f:CreateTexture()
        f.roleIcon:SetSize(16,16)
        CompactUnitFrame_UpdateRoleIcon(f)
        T.eq(f.roleIcon:GetWidth(),1)
        H.stub(env,"UnitGroupRolesAssigned",function() return "HEALER" end)
        o.displayRoleIcon=true
        CompactUnitFrame_UpdateRoleIcon(f)
        T.eq(f.roleIcon:GetWidth(),16)
        f.healthBar,f.selectionHighlight=CreateFrame("StatusBar"),f:CreateTexture()
        f.healthBar:SetStatusBarTexture(1234)
        o.healthBarColorOverride={r=.2,g=.4,b=.6}
        H.stub(env,"UnitIsConnected",function() return true end)
        CompactUnitFrame_UpdateHealthColor(f)
        T.eq(f.healthBar:GetStatusBarColor(),.2)
        H.stub(env,"UnitIsConnected",function() return false end)
        CompactUnitFrame_UpdateHealthColor(f)
        T.eq(f.healthBar:GetStatusBarColor(),.5)
        f.displayThreatHealthBarColor,f.explicitThreatSituation=true,3
        CompactUnitFrame_UpdateHealthColor(f)
        T.eq(f.healthBar:GetStatusBarColor(),HIGH_THREAT_COLOR:GetRGBA())
    end)
    compactTest("arena overrides party options",function(f,o)
        o.displayBuffs,o.displayDebuffs,o.displayDispelDebuffs=true,true,true
        o.displayOnlyDispellableDebuffs,o.displayLargerRoleSpecificDebuffs=true,true
        o.healthText,o.pvpHealthText="health","perc"
        o.healthBarColor,o.healthBarColorBG={},{}
        o.raidFramesDispelIndicatorType,o.raidFramesCenterBigDefensive=7,true
        o.displayPowerBar,o.displayOnlyHealerPowerBars,o.showDispelIndicatorOverlay=true,true,true
        o.dispelIndicatorOverlayType,o.dispelIndicatorOverlayAnimation,o.dispelIndicatorAnimatedBorder=3,2,true
        o.pvpDisplayPowerBar,o.pvpDisplayOnlyHealerPowerBars=false,false
        T.eq(CompactUnitFrame_GetOptionCustomHealthBarColors(f),o.healthBarColor)
        T.eq(CompactUnitFrame_GetOptionCustomHealthBarColorBG(f),o.healthBarColorBG)
        T.ok(CompactUnitFrame_GetOptionDisplayDispelDebuffs(f))
        o.displayDebuffs=false
        T.eq(CompactUnitFrame_GetOptionDisplayDispelDebuffs(f),false)
        for _,arena in ipairs({false,true}) do
            f.groupType=arena and CompactRaidGroupTypeEnum.Arena or CompactRaidGroupTypeEnum.Party
            T.eq(CompactUnitFrame_GetOptionDisplayBuffs(f),not arena)
            T.eq(CompactUnitFrame_GetOptionDisplayDebuffs(f),arena)
            T.eq(CompactUnitFrame_GetOptionDisplayOnlyDispellableDebuffs(f),not arena)
            T.eq(CompactUnitFrame_GetOptionDisplayLargerRoleSpecificDebuffs(f),not arena)
            T.eq(CompactUnitFrame_GetOptionShowBigDefensive(f),not arena)
            T.eq(CompactUnitFrame_GetOptionHealthText(f,o),arena and "perc" or "health")
            T.eq(CompactUnitFrame_GetOptionDispelIndicatorType(f),arena and Enum.RaidDispelDisplayType.Disabled or 7)
            if client=="era" then
                T.eq(CompactUnitFrame_GetOptionDisplayPowerBar(f,o),not arena)
                T.eq(CompactUnitFrame_GetOptionDisplayOnlyHealerPowerBars(f,o),not arena)
                T.eq(CompactUnitFrame_GetOptionShowDispelIndicatorOverlay(f),not arena)
            else
                T.eq(CompactUnitFrame_GetOptionDispelIndicatorOverlayType(f),not arena and 3)
                T.eq(CompactUnitFrame_GetOptionDispelIndicatorOverlayAnimation(f),not arena and 2)
                T.eq(CompactUnitFrame_GetOptionDispelIndicatorAnimatedBorder(f),not arena)
            end
        end
    end)
    compactTest("click forwarding and visibility subscriptions",function(f,o,env)
        f.centerStatusIcon=CreateFrame("Button")
        CompactUnitFrame_OnLoad(f)
        T.ok(f:IsEventRegistered("GROUP_JOINED"))
        T.eq(f.maxBuffs,0)
        function f:Click(button) self.clicked=button end
        f.centerStatusIcon:GetScript("OnClick")(f.centerStatusIcon,"RightButton")
        T.eq(f.clicked,"RightButton")
        local watcher={}
        CompactUnitFrame_SubscribeToVisibilityChanged(f,watcher,function(w,frame)
            T.eq(w,watcher)
            T.eq(frame,f)
            w.visible=frame:IsShown()
        end)
        f:Hide()
        CompactUnitFrame_OnHide(f)
        T.eq(watcher.visible,false)
        f:Show()
        CompactUnitFrame_OnShow(f)
        T.eq(watcher.visible,true)
        CompactUnitFrame_UnsubscribeToVisibilityChanged(f,watcher)
        f:Hide()
        CompactUnitFrame_OnVisiblityChanged(f)
        T.eq(watcher.visible,true)
        H.stub(env,"CompactUnitFrame_UpdateAll",function(frame,avoid)
            frame.avoided=client=="era" and avoid or frame.avoidPrivateAuraAnchorChange
        end)
        CompactUnitFrame_UpdateAllFromEditMode(f)
        T.ok(f.avoided)
        T.eq(f.avoidPrivateAuraAnchorChange,nil)
    end)
    compactTest("range fading and phase distance boundary",function(f,o,env)
        local distance=62500
        H.stub(env,"UnitDistanceSquared",function() return distance,true end)
        H.stub(env,"UnitInRange",function() return false,true end)
        H.stub(env,"EditModeManagerFrame",{IsEditModeActive=function() return false end})
        H.stub(env,"UnitHasIncomingResurrection",function() return true end)
        o.fadeOutOfRange,o.displayIncomingResurrect=true,true
        f.centerStatusIcon=CreateFrame("Button")
        f.centerStatusIcon.texture=f:CreateTexture()
        T.eq(CompactUnitFrame_GetRangeAlpha(f),.5)
        T.eq(f:GetAlpha(),128/255)
        T.eq(CompactUnitFrame_GetCenterStatusIconState(f),"IncomingResurrection")
        T.eq(f.centerStatusIcon.texture:GetAtlas(),"RaidFrame-Icon-Rez")
        CompactUnitFrame_UpdateDistance(f)
        T.eq(CompactUnitFrame_IsWithinDistanceThreshold(f),false)
        distance=62499
        CompactUnitFrame_UpdateDistance(f)
        T.eq(CompactUnitFrame_IsWithinDistanceThreshold(f),true)
        o.displayIncomingResurrect=false
        H.stub(env,"UnitInRange",function() return false,false end)
        CompactUnitFrame_UpdateInRange(f)
        T.eq(f:GetAlpha(),1)
        T.eq(f.centerStatusIcon:IsShown(),false)
    end)
    compactTest("health percentage, incoming heals and unknown level",function(f,o,env,st)
        st.character.set({player={health=1,maxHealth=3}})
        f.statusText=f:CreateFontString(nil, nil, "GameFontNormal")
        o.displayStatusText,o.healthText=true,"perc"
        H.stub(env,"UnitIsConnected",function() return true end)
        CompactUnitFrame_UpdateStatusText(f)
        T.eq(f.statusText:GetText(),"34%")
        H.stub(env,"UnitGetIncomingHeals",function(_,who) return who and 5 or 9 end)
        H.stub(env,"UnitGetTotalAbsorbs",function() return 3 end)
        H.stub(env,"UnitGetTotalHealAbsorbs",function() end)
        T.same({CompactUnitFrame_GetHealthValuesActual(f)},{5,9,3,0})
        T.same({CompactUnitFrame_GetHealthValues(f)},{5,9,3,0})
        f.LevelFrame=CreateFrame("Frame")
        f.LevelFrame.LevelText,f.LevelFrame.HighLevelTexture=f:CreateFontString(),f:CreateTexture()
        o.showLevel=true
        H.stub(env,"UnitLevel",function() return -1 end)
        CompactUnitFrame_UpdateLevel(f)
        T.eq(f.LevelFrame.LevelText:IsShown(),false)
        T.ok(f.LevelFrame.HighLevelTexture:IsShown())
    end)
    compactTest("threat preview, selected border and disconnected power",function(f,o,env)
        f.aggroHighlight,f.aggroFlash=f:CreateTexture(),f:CreateTexture()
        f.displayAggroFlash,f.explicitAggroFlash=true,true
        f.LoseAggroAnim={IsPlaying=function(self) return self.playing end,Play=function(self) self.playing=true end}
        CompactUnitFrame_UpdateAggroFlash(f)
        T.ok(f.LoseAggroAnim.playing)
        o.displayAggroHighlight,f.explicitThreatSituation=true,3
        f.aggroHighlight:Hide()
        CompactUnitFrame_UpdateAggroHighlight(f)
        T.ok(f.aggroHighlight:IsShown())
        f.explicitThreatSituation=0
        CompactUnitFrame_UpdateAggroHighlight(f)
        T.eq(f.aggroHighlight:IsShown(),false)
        f.HealthBarsContainer={border=f:CreateTexture()}
        o.selectedBorderColor=CreateColor(1,0,0,1)
        H.stub(env,"UnitIsUnit",function(_,b) return b=="target" end)
        CompactUnitFrame_UpdateHealthBorder(f)
        T.eq(select(2,f.HealthBarsContainer.border:GetVertexColor()),0)
        f.powerBar=CreateFrame("StatusBar")
        f.powerBar:SetStatusBarTexture(1234)
        H.stub(env,"UnitIsConnected",function() return false end)
        CompactUnitFrame_UpdatePowerColor(f)
        T.eq(f.powerBar:GetStatusBarColor(),.5)
    end)
    compactTest("loot widget registration and self menu",function(f,o,env)
        H.stub(env,"UnitWidgetSet",function() return 17 end)
        f.WidgetContainer={}
        function f.WidgetContainer:RegisterForWidgetSet(id,layout,_,unit) self.id,self.unit=id,unit end
        function f.WidgetContainer:UnregisterForWidgetSet() self.id=nil end
        f.classificationIndicator,f.PlayerLevelDiffFrame,f.HealthBarsContainer,f.name=f:CreateTexture(),CreateFrame("Frame"),CreateFrame("Frame"),f:CreateFontString()
        CompactUnitFrame_UpdateWidgetSet(f)
        T.eq(f.WidgetContainer.id,17)
        CompactUnitFrame_UpdateLootFrame(f)
        T.eq(f.WidgetContainer.id,561)
        T.eq(f.WidgetContainer.unit,"player")
        T.eq(f:GetScale(),.75)
        T.eq(f.name:IsShown(),false)
        CompactUnitFrame_ClearWidgetSet(f)
        T.eq(f.WidgetContainer.id,nil)
        H.stub(env,"UnitPopup_OpenMenu",function(kind,data) f.menu=kind..data.unit end)
        CompactUnitFrame_OpenMenu(f,"player")
        T.eq(f.menu,"SELFplayer")
    end)
end

for _,client in ipairs({"era","forever"}) do
    local era=client=="era"
    local function raidTest(name,fn)
        test("raid manager gaps: "..client.." "..name,function()
            T.finally(H.snapshot())
            local env,source=_G,H.uiSourceDir(client)
            local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,
                level8=true,level9=true,uiSource=source,clock={start=1},
                inspectUISource=source and function(_,scope) env=scope end})
            st.onUIFailure=function(path) error(path) end
            local m=CreateFrame("Frame")
            m.displayFrame,m.container=CreateFrame("Frame"),CreateFrame("Frame")
            H.stub(env,"CompactRaidFrameManager",m)
            fn(env,m,m.displayFrame,st)
        end)
    end
    raidTest("role and group filters exclude duplicate main tanks",function(g,m)
        T.eq(CRF_GetFilterGroup(8),true)
        T.eq(CRF_GetFilterGroup(9),nil)
        T.eq(CRF_GetFilterRole("NONE"),true)
        H.stub(g,"UnitExists",function(u) return u=="raid1" end)
        H.stub(g,"IsInRaid",function() return true end)
        H.stub(g,"UnitGroupRolesAssigned",function() return "TANK" end)
        H.stub(g,"UnitInRaid",function() return 1 end)
        local role
        H.stub(g,"GetRaidRosterInfo",function() return "A",0,2,nil,nil,nil,nil,nil,false,role end)
        function m.container:ShouldDisplayMainTankAndAssist() return true end
        T.eq(CRFFlowFilterFunc("raid2"),false)
        T.eq(CRFFlowFilterFunc("raid1"),true)
        CRF_SetFilterGroup(2,false)
        T.eq(CRFGroupFilterFunc(2),false)
        T.eq(CRFFlowFilterFunc("raid1"),false)
        CRF_SetFilterGroup(2,true)
        CRF_SetFilterRole("TANK",false)
        T.eq(CRFFlowFilterFunc("raid1"),false)
        CRF_SetFilterRole("TANK",true)
        role="MAINTANK"
        T.eq(CRFFlowFilterFunc("raid1"),false)
        H.stub(g,"IsInRaid",function() return false end)
        T.eq(CRFFlowFilterFunc("raid1"),true)
    end)
    raidTest("roster counts reset and filter controls refresh",function(g,m,d)
        local updates=0
        H.stub(g,"CompactRaidFrameContainer",{TryUpdate=function() updates=updates+1 end})
        H.stub(g,"EditModeManagerFrame",{ShouldRaidFrameShowSeparateGroups=function() return false end})
        H.stub(g,"RaidUtil_GetUsedGroups",function(groups) groups[2]=true end)
        H.stub(g,"ShouldShowRaidFrames",function() return true end)
        H.stub(g,"UnitName",function() return "A1" end)
        H.stub(g,"IsInRaid",function() return true end)
        H.stub(g,"GetNumGroupMembers",function() return 3 end)
        H.stub(g,"GetRaidRosterInfo",function(i)
            if i<3 then return "A"..i,0,2,nil,nil,nil,nil,nil,i==2,nil,false,"TANK" end
        end)
        local opts={filterGroupButtons={}}
        d.filterOptions,d.memberCountLabel=opts,d:CreateFontString(nil, nil, "GameFontNormal")
        local function button()
            local b=CreateFrame("Button")
            b:SetNormalTexture(1)
            b.selectedHighlight,b.PlayerIndicator=b:CreateTexture(),b:CreateTexture()
            return b
        end
        for _,role in ipairs({"Tank","Healer","Damager"}) do
            local b=button()
            opts["filterRole"..role]=b
            if not era then
                _G["RaidFrameFilterRole"..role.."Mixin"].OnLoad(b)
                T.eq(b.role,role:upper())
            end
            b.role,b.roleTexture=role:upper(),role
        end
        for i=1,8 do
            local b=button()
            b:SetID(i)
            opts["filterGroup"..i],opts.filterGroupButtons[i]=b,b
        end
        CRF_AddToCount(false,"HEALER")
        CompactRaidFrameManager_OnEvent(m,"UNIT_FLAGS")
        T.eq(d.memberCountLabel:GetText(),"1/2")
        T.eq(opts.filterRoleTank:GetText(),"Tank 1/2")
        T.eq(opts.filterRoleHealer:IsEnabled(),false)
        T.eq(opts.filterGroup1:IsEnabled(),false)
        T.ok(opts.filterGroup2:IsEnabled())
        if era then
            T.ok(opts.filterGroup2.selectedHighlight:IsShown())
            CompactRaidFrameManager_ToggleGroupFilter(2)
            CompactRaidFrameManager_ToggleRoleFilter("TANK")
            T.eq(opts.filterRoleTank.selectedHighlight:IsShown(),false)
        else
            T.ok(opts.filterGroup2.PlayerIndicator:IsShown())
            T.ok(opts.filterRoleTank.checked)
            CRFManagerFilterGroupButtonMixin.OnClick(opts.filterGroup2)
            RaidFrameFilterRoleTankMixin.OnClick(opts.filterRoleTank)
            CRFManagerFilterRoleButtonMixin.OnEnter(opts.filterRoleTank)
            T.eq(opts.filterRoleTank:GetNormalTexture():GetAtlas(),"common-button-tertiary-hover-small")
            CRFManagerFilterRoleButtonMixin.OnLeave(opts.filterRoleTank)
            T.eq(opts.filterRoleTank.checked,false)
        end
        T.eq(updates,2)
        T.eq(CRF_GetFilterGroup(2),false)
        T.eq(CRF_GetFilterRole("TANK"),false)
    end)
    raidTest("settings, labels, visibility and scale events",function(g,m,d)
        T.eq(CompactRaidFrameManager_GetSettingBeforeLoad("DisplayPets"),false)
        T.eq(CompactRaidFrameManager_GetSettingBeforeLoad("Managed"),true)
        local refreshed=false
        H.stub(g,"CompactPartyFrame",{UpdateVisibility=function() refreshed=true end})
        H.stub(g,"CompactArenaFrame",{UpdateVisibility=function() end})
        H.stub(g,"ShouldShowRaidFrames",function() return true end)
        H.stub(g,"IsInRaid",function() return true end)
        d.label=d:CreateFontString(nil, nil, "GameFontNormal")
        CompactRaidFrameManager_UpdateLabel(m)
        T.eq(d.label:GetText(),era and RAID_MEMBERS or RAID)
        m.container.enabled=false
        CompactRaidFrameManager_UpdateContainerVisibility()
        T.ok(refreshed)
        T.eq(m.container:IsShown(),false)
        function m.container:Layout() self.laidOut=true end
        CompactRaidFrameManager_OnEvent(m,"UI_SCALE_CHANGED")
        T.ok(m.container.laidOut)
        if era then
            m.toggleButton=CreateFrame("Button")
            m.toggleButton:SetNormalTexture(1)
            CompactRaidFrameManager_Toggle(m)
            T.eq(d:IsShown(),false)
            CompactRaidFrameManager_Toggle(m)
            T.eq(select(4,m:GetPoint()),-7)
        end
    end)
    raidTest("party counts and spectator visibility",function(g,m,d)
        H.stub(g,"IsInRaid",function() return false end)
        H.stub(g,"GetNumSubgroupMembers",function() return 1 end)
        H.stub(g,"UnitIsDeadOrGhost",function(u) return u=="party1" end)
        H.stub(g,"UnitGroupRolesAssigned",function() return "HEALER" end)
        if era then H.stub(g,"ClassicExpansionAtLeast",function() return false end) end
        CRF_CountStuff()
        local counts=g.RaidInfoCounts
        T.eq(counts.totalAlive,1)
        T.eq(counts.totalCount,2)
        T.eq(counts.totalRoleHEALER,era and 0 or 2)
        H.stub(g,"C_GameRules",{IsGameRuleActive=function() return false end})
        H.stub(g,"IsInGroup",function() return true end)
        H.stub(g,"C_Commentator",{IsSpectating=function() return true end})
        H.stub(g,"CompactRaidFrameManager_UpdateOptionsFlowContainer",function() end)
        H.stub(g,"CompactRaidFrameManager_UpdateContainerVisibility",function() end)
        if not era then H.stub(g,"CompactRaidFrameManager_RefreshOpenBinding",function() end) end
        CompactRaidFrameManager_UpdateShown(m)
        T.eq(m:IsShown(),false)
    end)
    raidTest("target and world marker selection",function(g,m,d,st)
        local target=2
        H.stub(g,"GetRaidTargetIndex",function() return target end)
        local markers={raidMarkerUnitTab={}}
        d.raidMarkers=markers
        markers.activeTab=markers.raidMarkerUnitTab
        for i=1,10 do
            local b=CreateFrame("Button")
            b:SetID(i)
            b:SetNormalTexture(1)
            b.markerTexture,b.backgroundTexture=b:CreateTexture(),b:CreateTexture()
            local id=i==9 and "Remove" or i==10 and "Reset" or i
            markers["raidMarker"..id]=b
            if era then
                H.stub(g,"CompactRaidFrameManagerDisplayFrameRaidMarkersRaidMarker"..id,b)
            else
                Mixin(b,CRFManagerRaidIconButtonMixin)
            end
        end
        local unmarked=markers.raidMarker1
        CompactRaidFrameManager_OnEvent(m,"PLAYER_TARGET_CHANGED")
        T.eq(unmarked:IsEnabled(),false)
        for _,case in ipairs({{{canBeRaidTarget=false},false},{{outOfPhase=true},false},{{visible=false},false},{{},true}}) do
            local unit,enabled=unpack(case)
            unit.name="Target"
            st.character.set({target=unit})
            CompactRaidFrameManager_OnEvent(m,"PLAYER_TARGET_CHANGED")
            T.eq(unmarked:IsEnabled(),enabled)
        end
        CompactRaidFrameManager_OnEvent(m,"RAID_TARGET_UPDATE")
        local b=markers.raidMarker2
        T.ok(markers.raidMarkerRemove:IsEnabled())
        if era then
            T.eq(b:IsEnabled(),false)
            T.eq(b:GetAlpha(),179/255)
        else
            T.eq(b.backgroundTexture:GetAtlas(),"GM-button-marker-selected")
            b:OnShow()
            T.eq(b.markerTexture:GetAtlas(),"GM-raidMarker7")
            H.stub(g,"SetRaidTarget",function(_,id) target=id end)
            b:OnClick("RightButton")
            T.eq(target,0)
        end
        target=nil
        CompactRaidFrameManager_UpdateRaidIcons()
        T.ok(b:IsEnabled())
        T.eq(markers.raidMarkerRemove:IsEnabled(),false)
        if not era then
            b:OnEnter()
            T.eq(b.backgroundTexture:GetAtlas(),"GM-button-marker-hover")
            b:OnLeave()
            b:OnMouseDown()
            T.eq(b.backgroundTexture:GetAtlas(),"GM-button-marker-pressed")
            b:OnMouseUp()
            T.eq(b.backgroundTexture:GetAtlas(),"GM-button-marker-available")
            markers.activeTab={}
            H.stub(g,"IsRaidMarkerActive",function(id) return id==6 end)
            CompactRaidFrameManager_UpdateRaidIcons()
            T.eq(b.backgroundTexture:GetAtlas(),"GM-button-marker-applied")
            T.ok(markers.raidMarkerReset:IsEnabled())
            local calls={}
            H.stub(g,"ClearRaidMarker",function(id) calls[#calls+1]=-id end)
            H.stub(g,"PlaceRaidMarker",function(id) calls[#calls+1]=id end)
            b:OnClick("LeftButton")
            b:OnClick("RightButton")
            T.same(calls,{-6,6,-6})
        end
    end)
end
for _,client in ipairs({"era","forever"}) do
    local function petTest(name,fn)
        test("pet bar controls: "..client.." "..name,function()
            T.finally(H.snapshot())
            local g,source=_G,H.uiSourceDir(client)
            local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,
                level8=true,level9=true,uiSource=source,clock={start=1},
                inspectUISource=source and function(_,scope) g=scope end})
            st.onUIFailure=function(path) error(path) end
            local bar=Mixin(CreateFrame("Frame"),PetActionBarMixin)
            local b=Mixin(CreateFrame("CheckButton"),PetActionButtonMixin)
            b:SetID(1)
            b.index=2
            b.icon,b.Flash,b.HotKey=b:CreateTexture(),b:CreateTexture(),b:CreateFontString(nil, nil, "GameFontNormal")
            b.cooldown,b.AutoCastOverlay=CreateFrame("Cooldown"),CreateFrame("Frame")
            function b.AutoCastOverlay:ShowAutoCastEnabled(v) self.auto=v end
            b:SetCheckedTexture(123)
            bar.actionButtons={b}
            H.stub(g,"NUM_PET_ACTION_SLOTS",1)
            H.stub(g,"PetActionBar",bar)
            fn(g,bar,b)
        end)
    end
    petTest("slot refresh, timers and pet visibility",function(g,bar,b)
        local visible,mark,range,cd,cancel=true
        H.stub(g,"GetPetActionInfo",function(i)
            if i==2 then return "Bite",321,false,false,true,false,42 end
            return "Attack",123,false,true,true,true,nil,true,false
        end)
        H.stub(g,"PetHasActionBar",function() return visible end)
        H.stub(g,"UnitIsVisible",function() return true end)
        H.stub(g,"IsPetAttackAction",function() return true end)
        H.stub(g,"GetPetActionSlotUsable",function() return false end)
        H.stub(g,"SharedActionButton_RefreshSpellHighlight",function(_,v) mark=v end)
        H.stub(g,"ActionButton_UpdateRangeIndicator",function(_,checks,inRange) range={checks,inRange} end)
        H.stub(g,"GetPetActionCooldown",function() return 2,5,1 end)
        H.stub(g,"CooldownFrame_Set",function(_,...) cd={...} end)
        H.stub(g.C_ActionBar,"GetPetActionPetBarIndices",function() return {4,1} end)
        H.stub(g,"ATTACK_BUTTON_FLASH_TIME",.4)
        H.stub(g,"TOOLTIP_UPDATE_TIME",.2)
        H.stub(g,"PET_ACTION_HIGHLIGHT_MARKS",{})
        T.eq(b:HasAction(),"Bite")
        if client=="forever" then
            T.eq(GamepadActionBarPetButtonMixin.HasAction(b),"Attack")
            T.same(GamepadActionBarPetButtonMixin.GetActionButtonInfo(b),b:GetActionButtonInfo())
            T.same(b:GetActionButtonInfo(),{name="Bite",id=42,texture=321,isToken=false,isActive=false,autoCastAllowed=true,autoCastEnabled=false})
        end
        bar:UpdatePetActionHighlightMarks(3)
        bar:OnLoad()
        T.eq(mark,2)
        T.eq(bar.locked,1)
        T.eq(b.tooltipName,"Attack")
        T.ok(b:GetChecked() and b:IsFlashing() and b.AutoCastOverlay.auto)
        T.eq(b:GetCheckedTexture():GetAlpha(),128/255)
        T.same(cd,{2,5,1})
        b.Flash:Hide()
        b:PetActionButtonMixin_OnUpdate(.1)
        T.ok(b.Flash:IsShown())
        b:PetActionButtonMixin_OnUpdate(.35)
        T.eq(b.Flash:IsShown(),false)
        b:StopFlash()
        T.eq(b:IsFlashing(),false)
        bar:OnUpdate(.1)
        T.same(range,{true,false})
        T.eq(bar.rangeTimer,.2)
        bar:ClearPetActionHighlightMarks()
        bar:OnEvent("UNIT_AURA","pet")
        T.eq(mark,nil)
        visible=false
        bar:OnEvent("UNIT_PET","target")
        T.eq(bar.locked,1)
        bar:OnEvent("UNIT_PET","player")
        T.eq(bar.locked,nil)
        T.eq(bar:IsShown(),false)
        b.spellDataLoadedCancelFunc=function() cancel=true end
        bar:OnHide()
        T.ok(cancel)
        T.eq(b.spellDataLoadedCancelFunc,nil)
    end)
    petTest("bindings, clicks, drags and art",function(g,bar,b)
        local key,down,quick,modified,cursor="F1",false,false,false,"item"
        local calls={}
        H.stub(g,"GetBindingKey",function(name) T.eq(name,"BONUSACTIONBUTTON1") return key end)
        H.stub(g,"GetBindingText",function(k) return k end)
        H.stub(g,"SmallActionButtonMixin",{SmallActionButtonMixin_OnLoad=function() end})
        H.stub(g,"QuickKeybindButtonTemplateMixin",{QuickKeybindButtonOnClick=function() end,
            QuickKeybindButtonOnEnter=function() end,QuickKeybindButtonOnLeave=function() end})
        H.stub(g,"BaseActionButtonMixin",{BaseActionButtonMixin_OnDragStart=function() end,
            BaseActionButtonMixin_OnEnter=function() end,BaseActionButtonMixin_OnLeave=function() end})
        H.stub(g,"KeybindFrames_InQuickKeybindMode",function() return quick end)
        H.stub(g,"GetCVarBool",function() return down end)
        H.stub(g,"IsModifiedClick",function() return modified end)
        H.stub(g,"GetCursorInfo",function() return cursor end)
        H.stub(g,"Settings",{GetValue=function() return true end})
        for _,name in ipairs({"CastPetAction","TogglePetAutocast","PickupPetAction"}) do
            H.stub(g,name,function(i) T.eq(i,1) calls[#calls+1]=name end)
        end
        function bar:Update() calls[#calls+1]="update" end
        b:PetActionButtonMixin_OnLoad()
        T.eq(b.HotKey:GetText(),"F1")
        key=""
        b:PetActionButtonMixin_OnEvent("UPDATE_BINDINGS")
        T.eq(b.HotKey:IsShown(),false)
        b:SetChecked(true)
        b:PetActionButtonMixin_PreClick()
        T.eq(b:GetChecked(),false)
        b:SetButtonState("NORMAL")
        bar:PetActionButtonDown(1)
        T.eq(b:GetButtonState(),"PUSHED")
        T.eq(#calls,0)
        bar:PetActionButtonUp(1)
        down=true
        bar:PetActionButtonDown(1)
        T.eq(#calls,2)
        bar:PetActionButtonUp(1)
        b:PetActionButtonMixin_OnClick("LeftButton")
        b:PetActionButtonMixin_OnClick("RightButton")
        quick=true
        b:PetActionButtonMixin_OnClick("LeftButton")
        quick=false
        b:PetActionButtonMixin_OnDragStart()
        b:PetActionButtonMixin_OnReceiveDrag()
        modified=true
        b:PetActionButtonMixin_OnClick("LeftButton")
        b:PetActionButtonMixin_OnDragStart()
        cursor="petaction"
        b:PetActionButtonMixin_OnReceiveDrag()
        T.same(calls,{"CastPetAction","CastPetAction","CastPetAction","TogglePetAutocast","PickupPetAction",
            "PickupPetAction","update","PickupPetAction","update"})
        H.stub(g,"GetCVar",function() return "0" end)
        b.tooltipName="Bite"
        b:PetActionButtonMixin_OnEnter()
        T.eq(g.GameTooltip:GetOwner(),b)
        b:PetActionButtonMixin_OnLeave()
        T.eq(g.GameTooltip:IsShown(),false)
        bar.BackgroundArtTextures={b.icon}
        bar:SetBackgroundArtShown(false)
        T.eq(b.icon:IsShown(),false)
        H.stub(g,"MainMenuBar",CreateFrame("Frame"))
        function bar:IsInDefaultPosition() return true end
        function bar:IsSystemSettingDefault() return true end
        T.ok(bar:ShouldShowBackgroundArt())
        if client=="forever" then
            local event
            function bar:HideBase() self:Hide() end
            H.stub(g,"EventRegistry",{TriggerEvent=function(_,...) event={...} end})
            bar:GamepadModeVisibilityHandler(false)
            T.same(event,{"PetActionBar.GamepadVisibilityHandler",false})
        end
    end)
end
for _,client in ipairs({"era","forever"}) do
    local function speechTest(name,fn)
        test("speech controls: "..client.." "..name,function()
            T.finally(H.snapshot())
            local g,source=_G,H.uiSourceDir(client)
            local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,
                level8=true,level9=true,uiSource=source,clock={start=1},
                inspectUISource=source and function(_,scope) g=scope end})
            st.onUIFailure=function(path) error(path) end
            fn(g)
        end)
    end
    speechTest("slider bounds and callbacks",function(g)
        local p={}
        for _,key in ipairs({"Rate","Volume"}) do
            local s=Mixin(CreateFrame("Frame"),TTSSettingsSliderMixin)
            s.Slider=CreateFrame("Slider")
            s.Low,s.High,s.Text=s:CreateFontString(nil, nil, "GameFontNormal"),s:CreateFontString(nil, nil, "GameFontNormal"),s:CreateFontString(nil, nil, "GameFontNormal")
            function s:MarkDirty() self.dirty=true end
            p["Adjust"..key.."Slider"]=s
            H.stub(g,"TEXTTOSPEECH_"..key:upper().."_MIN",0)
            H.stub(g,"TEXTTOSPEECH_"..key:upper().."_MAX",10)
            local value
            H.stub(g.C_TTSSettings,"GetSpeech"..key,function() return 3 end)
            H.stub(g.C_TTSSettings,"SetSpeech"..key,function(v) value=v end)
            _G["TextToSpeechFrameAdjust"..key.."Slider_OnLoad"](s)
            T.eq(s.Slider:GetValue(),3)
            s:OnTextScaleUpdated(1.5)
            T.eq(s.Slider:GetWidth(),300)
            T.ok(s.dirty)
            local set,f=_G["TextToSpeech_Set"..key],{PanelContainer=p}
            T.ok(set(f,"10"))
            T.eq(set(f,11),false)
            T.eq(set(f,"bad"),false)
            T.eq(s.Slider:GetValue(),10)
            s.Slider:GetScript("OnValueChanged")(s.Slider,10)
            T.eq(value,10)
        end
        TextToSpeechFrame_UpdateSliders({PanelContainer=p})
        T.eq(p.AdjustRateSlider.Slider:GetValue(),3)
        T.eq(p.AdjustVolumeSlider.Slider:GetValue(),3)
    end)
    speechTest("settings and chat selection",function(g)
        local b=CreateFrame("CheckButton","SpeechOptionsCheckbox1")
        b.text=b:CreateFontString(nil, nil, "UserScaledFontGameHighlight")
        local value,key
        H.stub(g.C_TTSSettings,"SetSetting",function(k,v) key,value=k,v end)
        b:SetChecked(true)
        for name,setting in pairs({PlaySoundSeparatingChatLines="PlaySoundSeparatingChatLineBreaks",
            PlayActivitySoundWhenNotFocused="PlayActivitySoundWhenNotFocused",AddCharacterNameToSpeech="AddCharacterNameToSpeech",
            NarrateMyMessages="NarrateMyMessages"}) do
            _G[name.."CheckButton_OnLoad"](b)
            _G[name.."CheckButton_OnClick"](b)
            T.eq(key,g.Enum.TtsBoolSetting[setting])
            T.eq(value,true)
        end
        local frame=CreateFrame("Frame","SpeechOptions")
        frame.SubTitle=frame:CreateFontString()
        H.stub(g,"SpeechOptionsCheckbox1",b)
        H.stub(g,"TextToSpeechFrame_GetChatTypeEnabled",function(k) return k=="SYSTEM" end)
        H.stub(g,"TextToSpeechFrame_SetChatTypeEnabled",function(k,v) key,value=k,v end)
        H.stub(g,"GetMessageTypeColor",function() return 1,1,1 end)
        TextToSpeechFrame_CreateCheckboxes(frame,{"SAY"},"CheckButtonTemplate")
        T.eq(b.type,"SAY")
        T.eq(b:GetChecked(),false)
        TextToSpeechChatTypeCheckButton_OnClick(b)
        T.eq(key,"SAY")
        T.eq(value,false)
        frame.checkBoxTable={"SYSTEM"}
        TextToSpeechFrame_UpdateMessageCheckboxes(frame)
        T.eq(b:GetChecked(),true)
    end)
    speechTest("voice errors and channels",function(g)
        local codes=g.Enum.VoiceChatStatusCode
        T.eq(Voice_GetGameErrorFromStatusCode(codes.OperationPending),false)
        T.eq(Voice_GetGameErrorFromStatusCode(codes.Success),nil)
        T.eq(Voice_GetGameAlertStringFromStatusCode(codes.Disabled),nil)
        H.stub(g,"VOICE_CHAT_ERROR_CODE_FORMATTER","code %d")
        T.eq(Voice_GetGameErrorStringFromStatusCode(codes.AlreadyInChannel),"code "..codes.AlreadyInChannel)
        local channel={channelType=g.Enum.ChatChannelType.PublicParty}
        T.ok(IsPublicVoiceChannel(channel))
        H.stub(g,"IsChatChannelRaid",function() return true end)
        H.stub(g,"ChatTypeInfo",{INSTANCE_CHAT={},RAID={}})
        T.eq(Voice_GetChatInfoForChannelType(channel),g.ChatTypeInfo.INSTANCE_CHAT)
        channel.channelType=g.Enum.ChatChannelType.PrivateParty
        T.eq(Voice_GetChatInfoForChannelType(channel),g.ChatTypeInfo.RAID)
    end)
    speechTest("load events and voice menus",function(g)
        local p={TtsVoiceDropdown=CreateFrame("Frame"),TtsVoiceAlternateDropdown=CreateFrame("Frame"),
            PlaySampleButton=CreateFrame("Button"),PlaySampleAlternateButton=CreateFrame("Button"),
            UseAlternateVoiceForSystemMessagesCheckButton=CreateFrame("CheckButton")}
        p.UseAlternateVoiceForSystemMessagesCheckButton.text=p.PlaySampleButton:CreateFontString(nil, nil, "GameFontNormal")
        local f=CreateFrame("Frame")
        f.PanelContainer=p
        local commands,updates,menus=0,0,0
        H.stub(g,"TextToSpeechCommands",{AddCommand=function() commands=commands+1 end})
        H.stub(g,"TextToSpeechFrame_Update",function(frame) T.eq(frame,f) updates=updates+1 end)
        H.stub(g,"TextToSpeechFrame_CreateCheckboxes",function() end)
        H.stub(g.C_VoiceChat,"GetTtsVoices",function() return {{name="A",voiceID=2}} end)
        local function menu(self,build)
            menus=menus+1
            build(self,{CreateRadio=function(_,name)
                T.eq(name,"A")
                return {AddInitializer=function() end}
            end,SetScrollMode=function(_,size) T.eq(size,200) end})
        end
        p.TtsVoiceDropdown.SetupMenu,p.TtsVoiceAlternateDropdown.SetupMenu=menu,menu
        TextToSpeechFrame_OnLoad(f)
        T.eq(commands,2)
        T.eq(p.TtsVoiceDropdown:GetWidth(),200)
        f.loadedEvents.PLAYER_ENTERING_WORLD,f.loadedEvents.VARIABLES_LOADED=true,true
        TextToSpeechFrame_CheckLoad(f)
        T.eq(f.loaded,false)
        f.loadedEvents.ADDON_LOADED=true
        TextToSpeechFrame_CheckLoad(f)
        TextToSpeechFrame_CheckLoad(f)
        T.ok(f.loaded)
        T.eq(menus,2)
        T.eq(updates,1)
        H.stub(g,"TextToSpeechFrame",f)
        TextToSpeechFrame_SetToDefaults()
        T.eq(updates,2)
        f:Hide()
        TextToSpeechFrame_Show()
        T.ok(f:IsShown())
    end)
    speechTest("character settings and text size",function(g)
        local b=Mixin(CreateFrame("CheckButton"),TextToSpeechCharacterSpecificButtonMixin)
        local checked,updates=false,0
        H.stub(g,"GetCVarBool",function() return checked end)
        H.stub(g,"SetCVar",function(key,v) T.eq(key,"TTSUseCharacterSettings") checked=v end)
        H.stub(g,"TextToSpeechFrame_Update",function() updates=updates+1 end)
        b:SetChecked(true)
        b:OnClick()
        T.eq(checked,true)
        b:SetChecked(false)
        b:OnShow()
        T.eq(b:GetChecked(),true)
        local f=CreateFrame("Frame")
        local cb
        H.stub(g,"EventRegistry",{RegisterCallback=function(_,_,fn) cb=fn end,UnregisterCallback=function() cb=nil end})
        local scale
        H.stub(g,"TextToSpeechFrame_UpdateElementsForTextScale",function(_,v) scale=v end)
        TextToSpeechFrame_OnShow(f)
        cb(f,1.5)
        T.eq(scale,1.5)
        T.eq(updates,2)
        TextToSpeechFrame_OnHide(f)
        T.eq(cb,nil)
    end)
    speechTest("legacy settings migration",function(g)
        local t,scoped,voices,settings,chat,channels=g.C_TTSSettings,false,{},{},{},{}
        H.stub(g,"GetCVarBool",function() return scoped end)
        H.stub(g,"SetCVar",function(_,value) scoped=value end)
        H.stub(g,"TEXT_TO_SPEECH_CHAT_TYPES",{"SAY","YELL"})
        H.stub(g,"TEXTTOSPEECH_CONFIG",{addCharacterNameToSpeech=true,ttsVoiceOptionStandard="Test",
            enabledChatTypes={CHAT_MSG_SAY=true},enabledChannelTypes={guild=true,trade=false}})
        H.stub(t,"SetDefaultSettings",function() T.ok(scoped) end)
        H.stub(t,"SetSetting",function(k,v) settings[k]=v end)
        H.stub(t,"SetVoiceOptionName",function(k,v) voices[k]=v end)
        H.stub(t,"SetChatTypeEnabled",function(k,v) chat[k]=v end)
        H.stub(t,"SetChannelKeyEnabled",function(k,v) channels[k]=v end)
        TextToSpeechFrame_LoadLegacySettings()
        T.eq(scoped,false)
        T.eq(voices[g.Enum.TtsVoiceType.Standard],"Test")
        T.eq(voices[g.Enum.TtsVoiceType.Alternate],1)
        T.eq(settings[g.Enum.TtsBoolSetting.AddCharacterNameToSpeech],true)
        T.eq(settings[g.Enum.TtsBoolSetting.AlternateSystemVoice],false)
        T.same(chat,{SAY=true})
        T.same(channels,{guild=true})
    end)
    speechTest("speech hint and settings tab",function(g)
        local b=Mixin(CreateFrame("Button"),TextToSpeechButtonMixin)
        local hint,tab,opened
        H.stub(g,"TextToSpeechButton",b)
        H.stub(g,"GetCVarBool",function() return true end)
        H.stub(g,"GetCVarBitfield",function() return false end)
        H.stub(g,"SetCVarBitfield",function(_,_,v) T.ok(v) end)
        H.stub(g,"PropertyBindingMixin",{OnEvent=function() end})
        H.stub(g,"HelpTip",{ButtonStyle={},Point={},Show=function(_,_,v) hint=v end,Hide=function() hint=nil end})
        H.stub(g,"ChatConfigFrame",CreateFrame("Frame"))
        H.stub(g,"ShowUIPanel",function(frame) opened=frame frame:Show() end)
        H.stub(g,"HideUIPanel",function(frame) frame:Hide() end)
        H.stub(g,"VOICE_WINDOW_ID",17)
        H.stub(g,"ChatConfigFrameChatTabManager",{UpdateSelection=function(_,id) tab=id end})
        g.ChatConfigFrame:Hide()
        b:OnEvent("VARIABLES_LOADED")
        T.eq(hint.system,"Chat")
        b:OnClick()
        T.eq(hint,nil)
        T.eq(opened,g.ChatConfigFrame)
        T.eq(tab,17)
        T.eq(ToggleTextToSpeechFrame(),false)
        T.eq(opened:IsShown(),false)
    end)
    speechTest("scaled layout and system voice",function(g)
        local p=CreateFrame("Frame")
        local f={PanelContainer=p}
        for _,name in ipairs({"PlaySoundSeparatingChatLines","PlayActivitySoundWhenNotFocused","AddCharacterNameToSpeech",
            "NarrateMyMessages","UseAlternateVoiceForSystemMessages"}) do
            local b=CreateFrame("CheckButton")
            b.text=b:CreateFontString()
            p[name.."CheckButton"]=b
        end
        function p:GetTop() return 600 end
        function p.NarrateMyMessagesCheckButton:GetBottom() return 420 end
        p.MoreVoicesURLContainer={Text=p:CreateFontString(nil, nil, "UserScaledFontGameHighlight")}
        p.PlaySampleButton,p.PlaySampleAlternateButton=CreateFrame("Button"),CreateFrame("Button")
        p.TtsVoiceDropdown,p.TtsVoiceAlternateDropdown=CreateFrame("Button"),CreateFrame("Button")
        p.TextToSpeechFrameSeparator=CreateFrame("Frame")
        for _,key in ipairs({"AdjustRateSlider","AdjustVolumeSlider"}) do
            local s=CreateFrame("Frame")
            function s:OnTextScaleUpdated(scale) self.scale=scale end
            p[key]=s
        end
        TextToSpeechFrame_UpdateElementsForTextScale(f,1)
        T.eq(p.MoreVoicesURLContainer.Text:GetWidth(),235)
        TextToSpeechFrame_UpdateElementsForTextScale(f,1.5)
        T.eq(p.MoreVoicesURLContainer.Text:GetWidth(),485)
        T.eq(p.AdjustVolumeSlider.scale,1.5)
        function p.TtsVoiceAlternateDropdown:GenerateMenu() end
        local on=false
        H.stub(g,"TextToSpeechFrame_GetChatTypeEnabled",function() return on end)
        H.stub(g.C_TTSSettings,"GetSetting",function() return true end)
        TextToSpeechFrame_UpdateAlternate(f)
        T.eq(p.PlaySampleAlternateButton:IsEnabled(),false)
        on=true
        TextToSpeechFrame_UpdateAlternate(f)
        T.ok(p.PlaySampleAlternateButton:IsEnabled())
    end)
end
for _,client in ipairs({"era","forever"}) do
    local era=client=="era"
    local function gossipTest(name,fn)
        test("gossip controls: "..client.." "..name,function()
            T.finally(H.snapshot())
            local g,source=_G,H.uiSourceDir(client)
            local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,
                level8=true,level9=true,uiSource=source,clock={start=1},
                inspectUISource=source and function(_,scope) g=scope end})
            st.onUIFailure=function(path) error(path) end
            local f=Mixin(CreateFrame("Frame"),GossipFrameMixin)
            H.stub(g,"GossipFrame",f)
            f.GreetingPanel={GoodbyeButton=CreateFrame("Button"),ScrollBox={}}
            fn(f,g,st.character)
        end)
    end
    gossipTest("order, selection and continuation",function(f,g,c)
        c.set({gossip={options={{orderIndex=7},{orderIndex=2}}}})
        GossipFrameSharedMixin.HandleShow(f)
        T.eq(f.gossipOptions[1].orderIndex,2)
        local b=Mixin(CreateFrame("Button"),GossipSharedTitleButtonMixin,GossipOptionButtonMixin)
        b.Icon=b:CreateTexture()
        b:Setup({name="Talk",flags=0,orderIndex=2,spellID=13,icon=15,overrideIconID=17})
        T.eq(b:GetText(),"Talk")
        T.eq(b.Icon:GetTexture(),17)
        T.eq(b.spellID,13)
        b:OnClick()
        T.eq(c.state().gossip.selected.id,2)
        H.stub(g,"HideUIPanel",function(panel) panel:Hide() end)
        f:HandleHide(true)
        T.eq(f:IsShown(),false)
        f:OnHide()
        T.eq(f.interactionIsContinuing,nil)
        T.eq(#f.gossipOptions,0)
        T.eq(#C_GossipInfo.GetOptions(),2)
        f:OnHide()
        T.eq(#C_GossipInfo.GetOptions(),0)
        c.set({gossip={options={{orderIndex=5,gossipOptionID=33,selectOptionWhenOnlyOption=true}}}})
        GossipFrameSharedMixin.HandleShow(f)
        T.eq(c.state().gossip.selected.id,33)
    end)
    gossipTest("quest rows and greeting",function(f,g,c)
        c.set({gossip={text="Hello",availableQuests={{questID=9}},activeQuests={{questID=12}}}})
        local box=f.GreetingPanel.ScrollBox
        function box:SetDataProvider(p) self.provider=p end
        function f:SetTitle(t) self.title=t end
        function f:SetPortraitToAsset(t) self.asset=t end
        function f:UpdateTheme() self.themed=true end
        f.NameFrame={Name=f:CreateFontString(nil, nil, "GameFontNormal")}
        f.gossipOptions={{orderIndex=1}}
        GossipFrameSharedMixin.Update(f)
        T.ok(f.themed)
        T.ok(f.hasActiveQuests)
        local p=box.provider
        T.eq(p:GetSize(),8)
        T.eq(p:Find(4).info.questID,9)
        T.eq(p:Find(6).info.questID,12)
        T.eq(p:Find(8).index,3)
        local t=Mixin(CreateFrame("Frame"),GossipGreetingTextMixin)
        t.GreetingText=t:CreateFontString(nil, nil, "GameFontNormal")
        t:Setup(p:Find(1).text)
        T.eq(t:GetWidth(),270)
        T.eq(t.GreetingText:GetText(),"Hello")
        f:SetGossipTitle("Keeper")
        T.eq(f.title,"Keeper")
        if era then
            GossipFrameSharedMixin.SetGossipTitle(f,"Guide")
            T.eq(f.NameFrame.Name:GetText(),"Guide")
        else
            T.ok(f.hasAvailableQuests)
            f:SetGossipTutorialMode(true)
            local b={Setup=function(self,q) self.id=q.questID end}
            f:AvailableQuestButtonInit(b,p:Find(4))
            T.eq(f:GetTutorialButtons()[1].id,9)
            T.eq(f.GreetingPanel.GoodbyeButton:IsShown(),false)
        end
    end)
    gossipTest("load, refresh and scroll factories",function(f,g)
        local view,changed
        H.stub(g.ScrollUtil,"InitScrollBoxListWithScrollBar",function(_,_,v) view=v end)
        H.stub(g,"CreateScrollBoxListLinearView",function()
            return {SetElementExtentCalculator=function(self,fn) self.extent=fn end,
                SetElementFactory=function(self,fn) self.factory=fn end}
        end)
        if not era then
            H.stub(g.Settings,"SetOnValueChangedCallback",function(_,fn) changed=fn end)
            function f:RegisterForTransitions() self.transitions=true end
        end
        f.Inset=CreateFrame("Frame")
        f:OnLoad()
        T.ok(f:IsEventRegistered("QUEST_LOG_UPDATE"))
        T.eq(view.extent(1,{}),16)
        view.factory(function(name,init)
            T.eq(name,"GossipTitleOptionButtonTemplate")
            T.eq(type(init),"function")
        end,{buttonType=3})
        if not era then
            T.ok(f.transitions)
            local old=view
            changed()
            T.ok(view~=old)
        end
        local updates=0
        function f:Update() updates=updates+1 end
        f.hasAvailableQuests=true
        f:OnEvent("QUEST_LOG_UPDATE")
        T.eq(updates,era and 0 or 1)
        f.hasActiveQuests=true
        f:OnEvent("QUEST_LOG_UPDATE")
        T.eq(updates,era and 1 or 2)
        f.FriendshipStatusBar={Update=function(self) self.updated=true end}
        if era then
            function f:HandleShow() self.opened=true end
            f:OnEvent("GOSSIP_SHOW")
            T.ok(f.opened)
        else
            function f:RegisterBackgroundTexture(_,kit) self.kit=kit end
            f:HandleShow("book")
            T.eq(f.kit,"book")
        end
        T.ok(f.FriendshipStatusBar.updated)
        T.eq(updates,era and 2 or 3)
    end)
    if not era then
        gossipTest("gamepad and quest callbacks",function(f,g)
            local close=CreateFrame("Button")
            H.stub(g,"GossipFrameCloseButton",close)
            f:InitializeGamepad()
            T.eq(close:IsShown(),false)
            f:UninitializeGamepad()
            T.ok(f.GreetingPanel.GoodbyeButton:IsShown())
            T.ok(close:IsShown())
            local b=CreateFromMixins(GossipQuestButtonMixin)
            local cancelled={}
            H.stub(g,"QuestEventListener",{AddCancelableCallback=function(_,id)
                return function() table.insert(cancelled,id) end
            end})
            b:AddCallbackForQuest(1,function() end)
            b:AddCallbackForQuest(2,function() end)
            T.same(cancelled,{1})
            b:OnHide()
            T.same(cancelled,{1,2})
            T.eq(b.cancelCallback,nil)
        end)
    end
end
local function statTest(name,fn)
    test("stat controls: forever "..name,function()
        T.finally(H.snapshot())
        local env=_G
        local source=H.uiSourceDir("forever")
        local st=H.stubClient({client=assert(H.clientSurface("forever",".")),widgets=true,gameData=true,
            level8=true,level9=true,uiSource=source,clock={start=1},
            inspectUISource=source and function(_,scope) env=scope end})
        st.onUIFailure=function(path) error(path) end
        local function set(key,value)
            H.stub(_G,key,value)
            if env~=_G then H.stub(env,key,value) end
        end
        local f=CreateFrame("Frame")
        f.Label,f.Value=f:CreateFontString(nil, nil, "GameFontNormal"),f:CreateFontString(nil, nil, "GameFontNormal")
        fn(f,set,st)
    end)
end
statTest("routes stats, skills and schools to live setters",function(f,set,st)
    for key,args in pairs({AGILITY={"Stat",LE_UNIT_STAT_AGILITY},FIRE_RESIST={"Resistance",Enum.Damageclass.Fire},
        WEAPON_SKILL={"WeaponSkill",327},EXPERTISE={"Expertise",true},HITCHANCE_RANGED={"RangedHitChance"}}) do
        set("PaperDollFrame_Set"..args[1],function(row,unit,arg)
            T.eq(row,f)
            T.eq(unit,"pet")
            T.eq(arg,args[2])
            return 79
        end)
        T.eq(PAPERDOLL_STATINFO[key].updateFunc(f,"pet",327),79,key)
    end
end)
statTest("damage range, speed and dual wielding",function(f,set)
    set("UnitAttackSpeed",function() return 2,1,3 end)
    set("UnitDamage",function() return 20.2,29.8,8.2,11.6,2,0,1 end)
    local ok=pcall(PaperDollFrame_GetDamage,"player",UnitDamage)
    T.eq(ok,false)
    set("IsDualWielding",function() return true end)
    T.eq(PaperDollFrame_SetOffhandDamage(f,"player"),12)
    T.eq(f.Value:GetText(),"|cff20ff208 - 12|r")
    T.eq(f.damage,"6 - 10|cff20ff20 +2|r")
    T.eq(f.dps,"10.0")
    T.eq(PaperDollFrame_SetMainhandDamage(f,"player"),30)
    T.eq(f.attackSpeed,2)
    T.eq(f.dps,"12.5")
    set("IsDualWielding",function() return false end)
    T.eq(PaperDollFrame_SetOffhandDamage(f,"player"),0)
end)
statTest("stat bindings: separate spirit rates and exact attribute samples",function(_,_,st)
    st.character.set({stats={healthRegen={11,3},spiritHealthRegen=6,combatSpiritHealthRegen=2,
        spiritManaRegen=7,combatSpiritManaRegen=1,critByStat={[2]={[28]=.125,[29]=0}},offhandHit=4,
        sturdiness=9,critProvidesParry=true,apAffectsSpellPower=true,spAffectsAttackPower=true,pvpGearRules=true,
        weaponAttackPower={12,13,14}},target={name="Two",stats={weaponAttackPower={42,43,44}}}})
    T.same({GetHealthRegen()},{11,3})
    T.same({GetManaRegenFromSpirit()},{7,1})
    T.same({GetHealthRegenFromSpirit()},{6,2})
    T.eq(GetCritChanceFromStat(2,28),.125)
    T.eq(GetCritChanceFromStat(2,29),0)
    T.eq(GetCritChanceFromStat(2,30),nil)
    T.eq(GetOffhandHitModifier(),4)
    T.eq(GetSturdiness(),9)
    T.ok(GetCritChanceProvidesParryEffect() and HasAPEffectsSpellPower() and HasSPEffectsAttackPower() and GetPVPGearStatRules())
    T.same({UnitWeaponAttackPower("player")},{12,13,14})
    T.same({UnitWeaponAttackPower("target")},{42,43,44})
    st.character.set({secrets={stats=true}})
    T.ok(issecretvalue(GetCritChanceFromStat(2,28)))
    T.ok(issecretvalue(GetOffhandHitModifier()))
    T.eq(GetHealthRegen(),11)
    T.eq(GetCritChanceProvidesParryEffect(),true)
    for _,query in ipairs({{PlayerEffectiveAttackPower,5},{UnitWeaponAttackPower,3},{GetPetCritChance,2}}) do
        local values={query[1]("player")}
        T.eq(#values,query[2])
        for _,v in ipairs(values) do T.ok(issecretvalue(v)) end
    end
    st.character.set({secrets=false,stats={}})
    T.eq(GetCritChanceFromStat(2,28),nil)
    T.eq(GetSturdiness(),0)
    T.eq(GetPVPGearStatRules(),false)
end)
statTest("ratings, regeneration and eligibility",function(f,set,st)
    set("GetMeleeHaste",function() return 4 end)
    set("UnitSpellHaste",function() return 5 end)
    set("GetRangedHaste",function() return 3,4 end)
    T.eq(PaperDollFrame_SetHaste(f,"player"),7)
    T.eq(f.numericValue,"7.0%")
    st.character.set({pet={name="Cat",stats={crit=4,spellCrit=7.5,dodge=5,hit=1,spellHit=2}}})
    T.same({GetPetCritChance()},{4,7.5})
    T.eq(GetPetDodgeChance(),5)
    T.eq(GetPetHitChanceModifier(),1)
    T.eq(GetPetSpellHitChanceModifier(),2)
    T.eq(PaperDollFrame_SetCritChance(f,"pet"),"7.5%")
    set("UnitPowerMax",function() return 50 end)
    set("GetManaRegen",function() return 4.5,2.5 end)
    T.eq(PaperDollFrame_SetManaRegen(f,"player"),12)
    T.eq(f.numericValue,12)
    for _,key in ipairs({"ItemLevel","EnergyRegen","FocusRegen","RuneRegen","Parry","Block","Speed",
        "Mastery","Avoidance","Lifesteal","Versatility","ArmorPenetration","Resilience"}) do
        f:Show()
        _G["PaperDollFrame_Set"..key](f,"pet")
        T.eq(f:IsShown(),false,key)
    end
    T.eq(PaperDollFrame_ShowFlightSpeed(),false)
end)
statTest("visible player events schedule one update",function(f,set)
    local function update() end
    set("PaperDollFrame_QueuedUpdate",update)
    PaperDollFrame_OnEvent(f,"UNIT_STATS","target")
    T.eq(f:GetScript("OnUpdate"),nil)
    PaperDollFrame_OnEvent(f,"UNIT_STATS","player")
    T.eq(f:GetScript("OnUpdate"),update)
    f:SetScript("OnUpdate",nil)
    f:Hide()
    PaperDollFrame_OnEvent(f,"BAG_UPDATE")
    T.eq(f:GetScript("OnUpdate"),nil)
end)
statTest("sidebar responds to pet availability",function(f,set)
    set("PaperDollSidebarTabs",f)
    for i=1,4 do set("PaperDollSidebarTab"..i,CreateFrame("CheckButton")) end
    for _,pet in ipairs({true,false}) do
        set("HasPetUI",function() return pet end)
        PaperDollFrame_UpdateSidebarTabLayout()
        T.eq(PaperDollSidebarTab4:IsShown(),pet)
        T.eq(PaperDollSidebarTab2:GetPoint(),pet and "TOPRIGHT" or "TOP")
        T.eq(select(2,PaperDollSidebarTab1:GetPoint()),PaperDollSidebarTab2)
    end
end)
statTest("weapon skill, spell schools and item level floor",function(f,set)
    set("C_SkillInfo",{GetSkillLineInfoByID=function(id)
        T.eq(id,44)
        return {name="Axes",rank=15,modifier=3,maxRank=25,value=18}
    end})
    T.eq(PaperDollFrame_SetWeaponSkill(f,"player",44),18)
    T.eq(f.Value:GetText(),"15 (3)/25")
    set("GetSpellBonusDamage",function(i) return i==3 and 12 or 35 end)
    T.eq(PaperDollFrame_SetSpellPower(f,"player"),12)
    T.eq(f.bonusDamage[2],35)
    T.eq(f.minModifier,12)
    set("GetAverageItemLevel",function() return 34.5,20.5,34 end)
    set("C_PaperDollInfo",{GetMinItemLevel=function() return 23 end})
    T.eq(PaperDollFrame_SetItemLevel(f,"player"),23)
    T.eq(f.numericValue,23)
end)
if not H.uiSourceDir("forever") then
    statTest("equipment set changes update named slot buttons",function(f,set)
        -- Blizzard's private registry requires XML OnLoad. Exercise the packaged lookup directly.
        local saved,updates={},0
        set("CharacterHeadSlot",f)
        set("C_EquipmentSet",{
            IgnoreSlotForSave=function(id) saved[id]=true end,
            UnignoreSlotForSave=function(id) saved[id]=false end,
            GetIgnoredSlots=function() return {[1]=false} end,
            ClearIgnoredSlotsForSave=function() saved={} end,
        })
        set("PaperDollItemSlotButton_Update",function(row) T.eq(row,f) updates=updates+1 end)
        PaperDollFrame_IgnoreSlot(1)
        T.eq(saved[1],true)
        T.eq(f.ignored,true)
        PaperDollFrame_IgnoreSlotsForSet(8)
        T.eq(saved[1],false)
        T.eq(f.ignored,false)
        PaperDollFrame_IgnoreSlot(1)
        PaperDollFrame_ClearIgnoredSlots()
        T.eq(saved[1],nil)
        T.eq(f.ignored,nil)
        T.eq(updates,4)
    end)
end
for _,client in ipairs({"era","forever"}) do
    local era=client=="era"
    local function regionTest(name,fn)
        test("map regions: "..client.." "..name,function()
            T.finally(H.snapshot())
            local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,
                level8=true,level9=true,clock={start=1},uiSource=H.uiSourceDir(client)})
            st.onUIFailure=function(path) error(path) end
            local map=CreateFrame("Frame")
            function map:GetMapID() return 21 end
            function map:GetCanvasContainer() return self end
            function map:GetCurrentLayerIndex() return self.layer or 1 end
            function map:DenormalizeHorizontalSize(n) return 400*n end
            function map:DenormalizeVerticalSize(n) return 200*n end
            function map:GetNormalizedCursorPosition() return .1,.2 end
            function map:IsCanvasMouseFocus() return self.focus end
            function map:AcquirePin(template,provider)
                self.template=template
                local pin=Mixin(CreateFrame("Frame"),_G[template:gsub("Template","Mixin")])
                function pin:GetMap() return map end
                function pin:SetPosition(x,y) self.pos={x,y} end
                function pin:UseFrameLevelType(level) self.level=level end
                if provider then pin:OnAcquired(provider)
                elseif era and template=="FogOfWarPinTemplate" then
                    -- The Era source calls a missing base mixin. Isolate the subsequent provider update.
                    T.raises(function() pin:OnLoad() end,st.installedFrom["FogOfWarPinMixin.OnLoad"]=="blizzard-ui"
                        and "FogOfWarPinMixin.OnLoad" or "FogOfWarFrameMixin")
                else pin:OnLoad() end
                return pin
            end
            function map:RemoveAllPinsByTemplate(template) self.removed=template end
            H.stub(_G,"InputUtil",{IsGamepadUIEnabled=function() return false end})
            fn(map,st)
        end)
    end
    regionTest("explored tiles, hover groups and loading",function(map,st)
        local d=CreateFromMixins(MapExplorationDataProviderMixin)
        function map:AddMaskableTexture(t) t.masked=true end
        function map:GetGlobalAlpha() return .6 end
        function map:AreDetailLayersLoaded() return self.ready end
        function map:AddDataProviderEvent(event) self.event=event end
        function map:RemoveDataProviderEvent(event) T.eq(self.event,event) self.event=nil end
        if not era then d:SetDrawLayer("OVERLAY",2) end
        d:OnAdded(map)
        local pin=d.pin
        T.same(pin.pos,{.5,.5})
        pin:OnCanvasSizeChanged()
        T.eq(pin:GetWidth(),400)
        d:OnShow()
        T.eq(map.event,"MAP_EXPLORATION_UPDATED")
        local layer={tileWidth=64,tileHeight=64}
        H.stub(C_Map,"GetMapArtLayers",function() return {layer,layer} end)
        H.stub(C_MapExplorationInfo,"GetExploredMapTextures",function(id)
            T.eq(id,21)
            return {{textureWidth=84,textureHeight=64,fileDataIDs={10,11},offsetX=5,offsetY=3,
                isShownByMouseOver=true,hitRect={left=1,right=50,top=2,bottom=30}},
                {textureWidth=64,textureHeight=24,fileDataIDs={12},offsetX=1,offsetY=2,isDrawOnTopLayer=true}}
        end)
        d:OnMapChanged()
        T.eq(pin:GetAlpha(),0)
        local textures={}
        for t in pin.overlayTexturePool:EnumerateActive() do textures[t:GetTexture()]=t end
        T.eq(textures[11]:GetWidth(),20)
        T.eq(textures[10]:IsShown(),false)
        T.eq(textures[12]:IsShown(),true)
        T.eq(textures[12]:GetDrawLayer(),era and "ARTWORK" or "OVERLAY")
        if not era then T.eq(textures[12].masked,true) end
        local hit=true
        for rect in pin.highlightRectPool:EnumerateActive() do
            local over=hit
            function rect:IsMouseOver() return over end
            hit=false
        end
        function pin:IsMouseOver() return true end
        pin:OnUpdate()
        T.eq(textures[10]:IsShown(),true)
        T.eq(textures[11]:IsShown(),true)
        T.eq(pin:GetAlpha(),0)
        map.ready=true
        textures[12].IsObjectLoaded=function() return true end
        pin:OnUpdate()
        T.eq(pin:GetAlpha(),.6)
        map.layer=2
        pin:OnCanvasScaleChanged()
        T.eq(pin.layerIndex,2)
        pin:SetAlpha(.1)
        d:OnGlobalAlphaChanged()
        T.eq(pin:GetAlpha(),.6)
        d:RefreshAllData(true)
        d:RefreshAllData(false)
        T.eq(pin.isWaitingForLoad==true,not era)
        d:RemoveAllData()
        T.eq(pin.overlayTexturePool:GetNumActive(),0)
        d:OnEvent("MAP_EXPLORATION_UPDATED")
        T.eq(pin.overlayTexturePool:GetNumActive(),3)
        d:OnHide()
        T.eq(map.event,nil)
        if era then T.raises(function() d:OnRemoved(map) end,
            st.installedFrom["MapExplorationDataProviderMixin.OnRemoved"]=="blizzard-ui" and "MapExplorationDataProviderMixin.OnRemoved" or "nil")
        else d:OnRemoved(map) T.eq(map.removed,"MapExplorationPinTemplate") end
    end)
    regionTest("highlight sizing and pulse",function(map)
        local d=CreateFromMixins(MapHighlightDataProviderMixin)
        d:OnAdded(map)
        local pin=d.pin
        pin.HighlightTexture,pin.PulseTexture=pin:CreateTexture(),pin:CreateTexture()
        pin.MapPulse={IsPlaying=function(s) return s.playing end,Restart=function(s) s.playing=true end,
            Stop=function(s) s.playing=false end}
        function pin:IsMouseOver() return map.focus end
        pin:OnCanvasSizeChanged()
        H.stub(C_Map,"GetMapHighlightPulseInfo",function() return nil,"Pulse",1,1,.1,.1,.5,.5 end)
        H.stub(C_Map,"GetMapHighlightInfoAtPosition",function(id,x,y)
            T.same({id,x,y},{21,.1,.2})
            if map.focus then return 55,nil,1,1,.5,.25,.1,.1 end
        end)
        d:RefreshAllData()
        T.eq(pin.HighlightTexture:IsShown(),false)
        if not era then T.eq(pin.MapPulse.playing,true) end
        map.focus=true
        pin:OnUpdate()
        T.eq(pin.HighlightTexture:GetTexture(),55)
        T.eq(pin.HighlightTexture:GetHeight(),50)
        map.focus=false
        pin:OnUpdate()
        T.eq(pin.HighlightTexture:IsShown(),era)
        if not era then T.eq(pin.MapPulse.playing,true) end
    end)
    regionTest("label priority and removal",function(map)
        local d=CreateFromMixins(AreaLabelDataProviderMixin)
        function map:RegisterCallback(key,fn) self[key]=fn end
        function map:UnregisterCallback(key) self[key]=nil end
        T.eq(d:GetOffsetY(),-10)
        d:OnAdded(map)
        d:SetOffsetY(9)
        T.eq(d:GetOffsetY(),9)
        local label=d.Label
        map.SetAreaLabel(d,1,"First")
        map.SetAreaLabel(d,4,"Last",era and "Static" or function() return "Live" end)
        label:OnUpdate()
        T.eq(label.Name:GetText(),"Last")
        T.eq(label.Description:GetText(),era and "Static" or "Live")
        map.ClearAreaLabel(d,4)
        label:OnUpdate()
        T.eq(label.Name:GetText(),"First")
        H.stub(C_Map,"GetMapInfoAtPosition",function() return {mapID=22,name="Marsh"} end)
        H.stub(C_Map,"GetMapLevels",function() return 12,20 end)
        H.stub(_G,"UnitLevel",function() return 15 end)
        H.stub(_G,"QuestDifficultyColors",{difficult={r=1,g=1,b=0}})
        map.focus=true
        label:OnUpdate()
        T.eq(label.Name:GetText(),era and "Marsh|cffffff 0 (12-20)|r" or "Marsh|cffffff00 (12-20)|r")
        d:RemoveAllData()
        T.eq(next(label.labelInfoByType),nil)
        d:OnRemoved(map)
        T.eq(label:IsShown(),false)
        T.eq(map.SetAreaLabel,nil)
    end)
    if not era then
        regionTest("separate event and race lists preserve map order",function(_,st)
            local rows={{areaPoiID=6,isEvent=true},{areaPoiID=2,isDragonridingRace=true},
                {areaPoiID=1,isEvent=true,isDragonridingRace=true}}
            st.character.set({location={maps={[21]={pois=rows}}}})
            T.same(C_AreaPoiInfo.GetEventsForMap(21),{6,1})
            T.same(C_AreaPoiInfo.GetDragonridingRacesForMap(21),{2,1})
            T.same(C_AreaPoiInfo.GetEventsForMap(22),{})
            T.raises(function() st.character.set({location={maps={[21]={fogOfWar={fogOfWarID=3}}}}}) end,"fogOfWar")
            T.raises(function() st.character.set({location={maps={[21]={pois={{areaPoiID=3,isEvent=1}}}}}}) end,"isEvent")
            T.same(C_AreaPoiInfo.GetEventsForMap(21),{6,1})
        end)
    end
    regionTest("fog tracks map and forced changes",function(map,st)
        local d=CreateFromMixins(FogOfWarDataProviderMixin)
        d:OnAdded(map)
        local pin=d.pin
        function pin:SetUiMapID(id) self.id=id end
        pin:OnCanvasScaleChanged()
        T.eq(pin:GetHeight(),200)
        d:RefreshAllData()
        T.eq(pin.id,21)
        if era then return end
        local frame=Mixin(CreateFrame("Frame"),FogOfWarFrameMixin)
        function frame:GetUiMapID() return pin.id end
        function frame:SetMaskScalar(v) self.scalar=v end
        function frame:SetFogOfWarBackgroundAtlas(v) self.bg=v end
        function frame:SetFogOfWarMaskAtlas(v) self.mask=v end
        local fog={fogOfWarID=7,backgroundAtlas="Base",maskAtlas="Mask",maskScalar=2}
        local location={maps={[21]={fogOfWar=fog}}}
        st.character.set({location=location})
        T.eq(C_FogOfWar.GetFogOfWarForMap(21),7)
        T.eq(C_FogOfWar.GetFogOfWarInfo(99),nil)
        C_FogOfWar.GetFogOfWarInfo(7).maskScalar=9
        frame:OnShow()
        T.same({frame.bg,frame.mask,frame.scalar},{"Base","Mask",2})
        fog.maskScalar=3
        st.character.set({location=location})
        frame:OnUiMapChanged()
        T.eq(frame.scalar,2)
        frame:OnEvent("FOG_OF_WAR_UPDATED")
        T.eq(frame.scalar,3)
        pin.id=3
        frame:OnUiMapChanged()
        T.eq(frame:IsShown(),false)
    end)
end
for _,client in ipairs({"era","forever"}) do
    local function consoleTest(label,fn)
        test("console controls: "..client.." "..label,function()
            T.finally(H.snapshot())
            local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,
                level8=true,level9=true,uiSource=H.uiSourceDir(client),clock={start=1}})
            st.onUIFailure=function(path,err) error(path.." "..tostring(err)) end
            H.stub(_G,"Blizzard_Console_SavedVars",nil)
            local c=Mixin(CreateFrame("Frame"),DeveloperConsoleMixin)
            c.EditBox=CreateFrame("EditBox",nil,c)
            c.MessageFrame=CreateFrame("ScrollingMessageFrame",nil,c)
            c.AutoComplete={OnAvailableHeightChanged=function() c.changed=true end}
            c.Filters={EditBox=CreateFrame("EditBox",nil,c)}
            c.ScrollBar=CreateFrame("Frame")
            H.stub(ScrollUtil,"InitScrollingMessageFrameWithScrollBar",function(frame,bar) frame.scrollBar=bar end)
            c:OnLoad()
            T.eq(c.MessageFrame.scrollBar,c.ScrollBar)
            c:OnEvent("ADDON_LOADED","Blizzard_Console")
            fn(c,st)
        end)
    end
    consoleTest("load, replay, recolor and clear history",function(c)
        T.eq(c.savedVars.version,3)
        T.eq(c:GetHeight(),300)
        T.eq(c.changed,true)
        T.eq(c:IsEventRegistered("CONSOLE_MESSAGE"),true)
        local m=c.MessageFrame
        c:OnEvent("CONSOLE_MESSAGE","a\r\nb")
        c:OnEvent("SPELL_SCRIPT_ERROR",1,2,"","bad")
        T.same(c.savedVars.messageHistory,{{"a\r\nb",0},{"bad",3}})
        T.eq(m:GetNumMessages(),3)
        H.stub(_G,"ConsoleGetColorFromType",function() return CreateColor(.5,.2,.4) end)
        c:OnEvent("CONSOLE_COLORS_CHANGED")
        T.eq(select(2,m:GetMessageInfo(2)),.5)
        c:OnEvent("CONSOLE_CLEAR")
        T.eq(m:GetNumMessages(),0)
        T.eq(#c.savedVars.messageHistory,0)
        for i=1,1001 do c.savedVars.messageHistory[i]={tostring(i),0} end
        c:RestoreMessageHistory()
        T.eq(c.savedVars.messageHistory[1][1],"2")
        T.ok(c.savedVars.messageHistory[1001][1]:find("Previous Session"))
        H.stub(_G,"ConsoleGetFontHeight",function() return 18 end)
        c:OnEvent("CONSOLE_FONT_SIZE_CHANGED")
        T.eq(c.savedVars.fontHeight,18)
        T.eq(select(2,m:GetFont()),16)
    end)
    consoleTest("filter resumes and rejects invalid patterns",function(c)
        local p={FadeAnim={Play=function(self,done) self.done=done end}}
        function p:SetMinMaxSmoothedValue(_,n) self.n=n end
        function p:ResetSmoothedValue(i) self.i=i end
        function p:SetSmoothedValue(i) self.i=i end
        c.Filters.ProgressBar=p
        for _,s in ipairs({"ABC","xxx","abc2"}) do c:AddMessage(s) end
        local now=0
        H.stub(_G,"GetTimePreciseSec",function() now=now+.1 return now end)
        c:OnFilterEditBoxTextChanged("^Ab")
        T.eq(p.n,3)
        T.eq(p.i,0)
        for i=1,3 do c:OnUpdate() end
        T.eq(p.FadeAnim.done,true)
        T.eq(c.MessageFrame:GetMessageInfo(1),"ABC")
        T.eq(c.MessageFrame:GetMessageInfo(2),"abc2")
        c:OnFilterEditBoxTextChanged("[")
        for i=1,3 do c:OnUpdate() end
        T.eq(c.MessageFrame:GetNumMessages(),0)
    end)
    consoleTest("override, safe command dispatch and links",function(c,st)
        T.raises(function() c:SetExecuteCommandOverrideFunction(1) end,"function")
        c:SetExecuteCommandOverrideFunction(function(text) return text=="x\ny",false end)
        c:ExecuteCommand("x\ny")
        T.same(c.savedVars.messageHistory[1],{"> x > y",1})
        T.eq(DeveloperConsole_GetLastCommand(),nil)
        c:SetExecuteCommandOverrideFunction(nil)
        SetCVar("CAAPlayerHealthPercent",3)
        local cmd="CAAPlayerHealthPercent 2"
        c:ExecuteCommand(cmd)
        T.eq(st.consoleHistory[1],cmd)
        T.eq(DeveloperConsole_GetLastCommand(),cmd)
        SlashCmdList.CONSOLE("CAAPlayerHealthPercent 1")
        T.eq(GetCVar("CAAPlayerHealthPercent"),"1")
        DeveloperConsole_RepeatLastCommand()
        T.eq(GetCVar("CAAPlayerHealthPercent"),"2")
        BlizzardConsoleMessageFrame_OnHyperlinkClick(c.MessageFrame,"!hello","","RightButton")
        T.eq(DeveloperConsole_GetLastCommand(),"hello")
        H.stub(_G,"IsShiftKeyDown",function() return true end)
        BlizzardConsoleMessageFrame_OnHyperlinkClick(c.MessageFrame,"!test","","LeftButton")
        T.eq(c.EditBox:GetText(),"test")
    end)
    consoleTest("focus guards and drag release",function(c)
        T.eq(c:ShouldEditBoxTakeFocus(),false)
        c.savedVars.isShown=true
        H.stub(_G,"ScriptErrorsFrame",{GetEditBox=function() return c.Filters.EditBox end})
        c.Filters.EditBox:SetFocus()
        T.eq(c:ShouldEditBoxTakeFocus(),false)
        c.Filters.EditBox:ClearFocus()
        c:OnEditBoxUpdate()
        T.ok(c.EditBox:HasFocus())
        local y,tick,cancel=50
        H.stub(_G,"GetCursorPosition",function() return 0,y end)
        H.stub(_G,"IsMouseButtonDown",function() return false end)
        H.stub(C_Timer,"NewTicker",function(_,fn) tick=fn return {Cancel=function() cancel=true end} end)
        c:StartDragResizing()
        y=30
        tick()
        T.eq(c.savedVars.height,320)
        T.eq(cancel,true)
        T.eq(c.resizingTicker,nil)
        c:OnEvent("ADDONS_UNLOADING",true)
        T.eq(c.savedVars.isShown,false)
    end)
end
do
    local function targetBarTest(name,mixin,fn)
        test("target bars: "..name,function()
            T.finally(H.snapshot())
            local dir,source=H.uiSourceDir("forever")
            local st=H.stubClient({client=assert(H.clientSurface("forever",".")),widgets=true,
                gameData=true,level8=true,level9=true,uiSource=dir,clock={start=1},
                inspectUISource=dir and function(_,env) source=env end})
            st.onUIFailure=function(path) error(path) end
            source=source or _G
            local main,units={},{}
            function main:SetShoulderIcons(left,right) self.left,self.right=left,right end
            function main:ResetShoulderIcons() self.left,self.right=nil,nil end
            H.stub(source,"GamepadMainActionBarFrame",main)
            H.stub(source,"GamepadActionBarStyleUtil",{ApplyCollapsedActionBarStyle=function() end})
            H.stub(source,"UnitExists",function(unit) return units[unit] end)
            H.stub(source,"SetPortraitTexture",function(icon,unit) icon.unit=unit end)
            H.stub(source,"SecureActionButton_OnClick",function(b,button,down) b.clicked=down end)
            H.stub(source,"GetRaidTargetIndex",function() return main.marker end)
            H.stub(source,"GetNextAvailableRaidTargetMarkerIndex",function(i) return i end)
            H.stub(source,"SetRaidTargetIconTexture",function(icon,i) icon.marker=i end)
            H.stub(source,"SetRaidTarget",function(_,i) main.marker=i end)
            H.stub(source,"Kiosk",{IsEnabled=function() return false end})
            H.stub(source,"ActionButton_UpdateCooldown",function(b) b.updates=(b.updates or 0)+1 end)
            H.stub(source.EventUtil,"ContinueOnVariablesLoaded",function(cb) main.loaded=cb end)
            local parent=CreateFrame("Frame")
            parent.Bar=CreateFrame("Frame",nil,parent)
            local bar=Mixin(CreateFrame("Frame",nil,parent),_G[mixin])
            bar.Left,bar.Right={},{}
            for _,side in ipairs({bar.Left,bar.Right}) do
                for i=1,4 do
                    local b=CreateFrame("CheckButton",nil,bar)
                    side["ActionButton"..i]=b
                    b.ButtonIcon,b.SpecialActionIcon,b.HotKey=b:CreateTexture(),b:CreateTexture(),b:CreateFontString()
                    b.SetButtonIndexOnActionBar,b.SetActionBarParent,b.UpdateAction=nop,nop,nop
                    b.ClearFlash,b.UpdateFlash,b.UpdateState=nop,nop,nop
                    function b:IsFlashing() return self.flashing end
                    function b:StartFlash() self.flashing=true end
                    function b:StopFlash() self.flashing=false end
                    function b:RefreshRange(known,inside) self.known,self.inside=known,inside end
                end
            end
            bar:OnLoad()
            T.eq(bar.dpadLeftButton,bar.Left.ActionButton1)
            main.loaded()
            T.eq(bar:IsBarEmpty(),false)
            fn(bar,main,units,source)
        end)
    end
    targetBarTest("party, raid and swapped buttons","GamepadFriendlyTargetingActionBarMixin",function(bar,main,units,source)
        H.stub(source,"GroupTargeting",{IsActive=function() return main.active end})
        H.stub(source,"RaidTargetingFreeSelection",{SetActive=function(_,active) main.active=active end})
        H.stub(source,"IsInGroup",function() return main.group end)
        H.stub(source,"IsInRaid",function() return main.raid end)
        H.stub(source,"SmartNavigation",{NavigateLeft=function(_,down) main.down=down end})
        bar:OnShow()
        T.eq(main.left,"gamepad-targeting-friendly")
        T.eq(bar.dpadLeftButton:GetAlpha(),77/255)
        T.eq(bar.faceBottomButton:GetAttribute("unit"),"player")
        units.pet,units.party1,bar.usePartyTargeting,main.group=true,true,true,true
        bar:OnEvent("UNIT_PET","player")
        T.eq(bar.faceLeftButton.SpecialActionIcon.unit,"pet")
        bar:OnEvent("GROUP_JOINED")
        T.eq(bar.dpadTopButton:GetAttribute("unit"),"party1")
        T.eq(bar.dpadTopButton:GetAlpha(),1)
        T.eq(bar.dpadRightButton:GetAlpha(),77/255)
        bar.dpadTopButton:GetScript("OnClick")(bar.dpadTopButton,"LeftButton",true)
        T.ok(bar.dpadTopButton.clicked and source.GamepadTargetLogic.wasModifierUsed)
        main.raid=true
        bar:OnEvent("GROUP_ROSTER_UPDATE")
        T.ok(main.active)
        bar.dpadLeftButton:GetScript("OnClick")(bar.dpadLeftButton,"LeftButton",false)
        T.eq(main.down,false)
        local old=bar.faceTopButton
        H.stub(source.CVarCallbackRegistry,"GetCVarValueBool",function() return true end)
        bar:SetUpActionButtons()
        T.eq(old.raidTargetUpdateOwner,nil)
        T.eq(bar.faceBottomButton,bar.Left.ActionButton4)
        T.eq(bar.dpadBottomButton:GetAttribute("unit"),nil)
        bar:OnHide()
        T.eq(main.active,false)
        T.eq(main.left,nil)
    end)
    targetBarTest("hostile markers and repeat state","GamepadHostileTargetingActionBarMixin",function(bar,main,units,source)
        units.target=true
        local marker,b=bar.faceTopButton,bar.faceLeftButton
        main.marker=2
        marker:GetScript("OnClick")(marker,"LeftButton",true)
        T.eq(main.marker,1)
        T.ok(marker.IconOverlay:IsShown())
        marker:GetScript("OnClick")(marker,"LeftButton",true)
        T.eq(main.marker,0)
        H.stub(source,"GetInventoryItemID",function() return 99 end)
        H.stub(source,"UnitClassBase",function() return "HUNTER" end)
        H.stub(source.C_SpellBook,"IsSpellKnown",function() return true end)
        H.stub(source.C_Spell,"GetSpellTexture",function() return 101 end)
        H.stub(source.C_Spell,"IsSpellInRange",function() return false end)
        H.stub(source.C_Spell,"IsAutoRepeatSpell",function() return main.repeatOn end)
        H.stub(source.C_Spell,"CancelAutoRepeatSpell",function() main.repeatOn=false end)
        bar:OnShow()
        T.eq(b:GetAttribute("spell"),75)
        T.ok(bar.rangedSpellRangeTicker and b.known and not b.inside)
        bar:OnEvent("SPELL_UPDATE_COOLDOWN",75)
        T.eq(b.updates,2)
        main.repeatOn=true
        bar:OnEvent("START_AUTOREPEAT_SPELL")
        T.ok(b.flashing and b:GetChecked())
        b:GetScript("OnClick")(b,"LeftButton",true)
        T.eq(main.repeatOn,false)
        bar:OnEvent("STOP_AUTOREPEAT_SPELL")
        T.eq(b.flashing,false)
        H.stub(source,"UnitClassBase",function() return "MAGE" end)
        H.stub(source.C_Item,"GetItemInfoInstant",function()
            return 99,nil,nil,nil,nil,Enum.ItemClass.Weapon,Enum.ItemWeaponSubclass.Wand
        end)
        bar:OnEvent("PLAYER_EQUIPMENT_CHANGED")
        T.eq(b.spellID,5019)
        H.stub(source.C_SpellBook,"IsSpellKnown",function() return false end)
        bar:OnEvent("PLAYER_EQUIPMENT_CHANGED")
        T.eq(b.spellID,nil)
        T.eq(bar.rangedSpellRangeTicker,nil)
        H.stub(source.C_SpellBook,"IsSpellKnown",function() return true end)
        bar:OnEvent("PLAYER_EQUIPMENT_CHANGED")
        T.ok(bar.rangedSpellRangeTicker)
        bar:OnHide()
        T.eq(bar.rangedSpellRangeTicker,nil)
        bar:ResetFaceLeft()
        T.eq(b:GetAttribute("spell"),nil)
        T.eq(b.SetChecked,bar.prevSetChecked)
    end)
    if H.uiSourceDir("forever") then
        test("target bars: source updates the preferred interact target before notifying",function()
            T.finally(H.snapshot())
            local scope
            local st=H.stubClient({client=assert(H.clientSurface("forever",".")),widgets=true,
                gameData=true,level8=true,level9=true,uiSource=H.uiSourceDir("forever"),
                inspectUISource=function(_,env) scope=env end})
            st.onUIFailure=function(path) error(path) end
            T.eq(st.installedFrom["GamepadMainActionBarFrameMixin.UpdateInteractIcons"],"blizzard-ui")
            local core=true
            H.stub(scope,"GamepadSharedUtility",{InputBindingManager={IsOnlyCoreBindingSetActive=function() return core end}})
            local icon=CreateFrame("Frame"):CreateTexture()
            local bar=Mixin({PageUnit={actionBars={topBar={Right={ActionButton1={SpecialActionIcon=icon}}}}}},
                GamepadMainActionBarFrameMixin)
            local notified={}
            EventRegistry:RegisterCallback("Gamepad.PreferredGamepadInteractTargetChanged",function()
                notified[#notified+1]=st.character.state().preferredGamepadInteractTarget or false
            end,bar)
            st.character.set({softinteract={name="Vendor",inInteractRange=true,cursorTexture=111}})
            bar:UpdateInteractIcons()
            T.eq(icon:GetTexture(),111)
            core=false
            bar:UpdateInteractIcons()
            T.same(notified,{"softinteract",false})
        end)
    end
    targetBarTest("shortcuts and stacked overrides","GamepadShortcutsActionBarMixin",function(bar,main,units,source)
        local base=bar:GetParent().Bar
        local other=CreateFrame("Frame",nil,bar:GetParent())
        function other:IsBarActivelyOverridingActionBar(b) return b==base end
        base.modifierIcon=base:CreateTexture()
        base.modifierIcon:SetPoint("CENTER",base,"CENTER",2,3)
        bar.pagingUnitOwner={overrideBars={bar,other},ActionBarModKeyDownStateCheck=nop,
            targetingBarsSharedState={FadeOutInactiveBars=function() main.fade=true end,
                RestoreInactiveBars=function() main.fade=false end}}
        bar:RefreshActionBarVisibility()
        T.ok(not bar:IsShown())
        bar:OnInputModifierStateChanged(true)
        T.ok(bar:IsShown() and not base:IsShown() and not other:IsShown() and main.fade)
        T.eq(base.modifierIcon:GetParent(),bar)
        T.ok(bar:IsBarActivelyOverridingActionBar(base))
        H.stub(source,"RunNextFrame",function(fn) main.refresh=fn end)
        H.stub(source,"BuffFrame",{IsShown=function() return true end,HasActiveAura=function() return false end})
        bar:OnShow()
        main.refresh()
        T.eq(bar.faceTopButton:GetAlpha(),77/255)
        units.focus=true
        bar:OnEvent("UNIT_PORTRAIT_UPDATE","focus")
        T.eq(bar.faceBottomButton.SpecialActionIcon.unit,"focus")
        function main:NextActionBarPage() self.next=true end
        local click=bar.dpadRightButton:GetScript("OnClick")
        click(bar.dpadRightButton,"LeftButton",false)
        T.eq(main.next,nil)
        click(bar.dpadRightButton,"LeftButton",true)
        T.ok(main.next)
        bar:OnHide()
        bar:OnInputModifierStateChanged(false)
        T.ok(other:IsShown() and not bar:IsShown() and not main.fade)
        T.eq(base.modifierIcon:GetParent(),other)
    end)
end
for _,client in ipairs({"era","forever"}) do
    test("lfg browse: "..client.." filters, search and selection",function()
        T.finally(H.snapshot())
        local g,source=_G,H.uiSourceDir(client)
        local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,
            level8=true,level9=true,uiSource=source,clock={start=1},
            inspectUISource=source and function(_,scope) g=scope end})
        st.onUIFailure=function(path) error(path) end
        local function set(k,v)
            H.stub(_G,k,v)
            if g~=_G then H.stub(g,k,v) end
        end
        local f=Mixin(CreateFrame("Frame"),LFGBrowseMixin)
        set("LFGBrowseFrame",f)
        set("LFGBROWSE_ACTIVITY_HEADER","Activities %d")
        set("LFGBROWSE_ACTIVITY_HEADER_DEFAULT","Any")
        local function dropdown(m)
            local d=Mixin(CreateFrame("Button",nil,f),m)
            function d:SetupMenu(fn) self.menu=fn end
            function d:SetDefaultText(text) self.default=text end
            function d:SetSelectionTranslator(fn) self.translate=fn end
            function d:OverrideText(text) self.header=text end
            return d
        end
        local cat,act=dropdown(LFGBrowseCategoryDropdownMixin),dropdown(LFGBrowseActivityDropdownMixin)
        f.CategoryDropdown,f.ActivityDropdown=cat,act
        act.ResetButton=CreateFrame("Button",nil,act)
        cat:OnLoad()
        act:OnLoad()
        T.eq(cat:GetValue(),0)
        T.eq(act.header,"Any")
        T.eq(cat.translate({text="Quest"}),"Quest")
        local rows={
            [1]={categoryID=4,groupFinderActivityGroupID=8,shortName="A",orderIndex=2},
            [2]={categoryID=4,groupFinderActivityGroupID=8,shortName="",fullName="B",orderIndex=1},
            [3]={categoryID=5,groupFinderActivityGroupID=0,shortName="C"},
        }
        H.stub(C_LFGList,"GetActivityInfoTable",function(id) return rows[id] end)
        set("LFGUtil_GetFilteredActivities",function(id) return id==4 and {1,2} or {} end)
        cat:SetValue(4)
        set("LFG_LIST_INDENT","  %s")
        H.stub(C_LFGList,"GetActivityGroupInfo",function() return "Group",1 end)
        local menu={}
        act.menu(act,{SetTag=function(_,tag) T.eq(tag,"MENU_LFG_BROWSE_ACTIVITY") end,
            CreateCheckbox=function(_,text,get,choose,id) menu[#menu+1]={text,get,choose,id} end})
        T.eq(menu[2][1],"  B")
        T.eq(menu[2][4],2)
        menu[2][3](2)
        T.ok(menu[1][2](8))
        menu[2][3](2)
        act:ValueToggleSelected(2)
        T.eq(act.header,"B")
        T.eq(act.ResetButton:IsShown(),client=="era")
        act:SetAllValuesForActivityGroup(8,true)
        T.same(act.selectedValues,{2,1})
        T.eq(act.header,"Activities 2")
        T.ok(act:IsAnyValueSelectedForActivityGroup(8))
        T.same(LFGUtil_OrganizeActivitiesByActivityGroup({1,2})[8],{2,1})
        act:SetAllValuesForActivityGroup(8,false)
        T.eq(act:IsAnyValueSelectedForActivityGroup(8),false)
        for _,key in ipairs({"GroupInviteButton","SendMessageButton","RefreshButton","SearchingSpinner","NoResultsFound"}) do
            f[key]=CreateFrame("Button")
        end
        local selected,searches
        f.selectionBehavior={
            HasSelection=function() return selected~=nil end,
            GetSelectedElementData=function() return {selected} end,
            ClearSelections=function() selected=nil end,
        }
        f.ScrollBox={RemoveDataProvider=function(self) self.rows=nil end,SetDataProvider=function(self,p) self.rows=p end}
        H.stub(C_LFGList,"Search",function(id,filter,preferred,lang,cross,advanced,ids)
            T.eq(id,4)
            T.eq(cross,false)
            searches=(searches or 0)+1
            T.same(ids,searches==1 and {1,2} or {2})
        end)
        LFGBrowseSearchButton_OnClick()
        LFGBrowse_DoSearch()
        T.eq(searches,1)
        T.ok(f.SearchingSpinner:IsShown())
        T.eq(f.RefreshButton:IsEnabled(),false)
        H.stub(C_LFGList,"GetFilteredSearchResults",function() return 0,{} end)
        f:OnEvent("LFG_LIST_SEARCH_FAILED")
        T.ok(f.searchFailed and f.NoResultsFound:IsShown() and f.RefreshButton:IsEnabled())
        H.stub(C_LFGList,"GetActiveEntryInfo",function() return {activityIDs={0,2,3}} end)
        f:SearchActiveEntry()
        T.eq(searches,2)
        T.same(act.selectedValues,{2})
        local result={numMembers=1,leaderName="Lead",activityIDs={2},hasSelf=false}
        H.stub(C_LFGList,"GetSearchResultInfo",function(id) if id==7 then return result end end)
        H.stub(C_LFGList,"GetFilteredSearchResults",function() return 1,{7} end)
        f:OnEvent("LFG_LIST_SEARCH_RESULTS_RECEIVED")
        T.eq(f.searchFailed,false)
        T.ok(f.ScrollBox.rows)
        T.eq(f.NoResultsFound:IsShown(),false)
        selected=client=="era" and {resultID=7} or {data={resultID=7}}
        f:UpdateButtonState()
        T.ok(f.GroupInviteButton.inviteFunc and f.SendMessageButton:IsEnabled())
        result.isDelisted=true
        f:ValidateSelection()
        T.eq(selected,nil)
        local icons={f:CreateTexture(),f:CreateTexture(),f:CreateTexture()}
        LFGBrowseUtil_MapRoleStatesToRoleIcons(icons,false,true,true,true,true)
        T.eq(icons[1]:GetAtlas(),"groupfinder-icon-role-micro-heal")
        T.eq(icons[3]:IsShown(),false)
        local entry=CreateFrame("Button")
        entry.Selected,entry.Highlight=icons[1],icons[2]
        LFGBrowseSearchEntry_OnLoad(entry)
        LFGBrowseSearchEntry_SetSelection(entry,true)
        T.ok(entry.Selected:IsShown() and not entry.Highlight:IsShown())
        H.stub(C_LFGList,"GetActiveEntryInfo",function() return {activityIDs={2}} end)
        local results={
            {hasSelf=false,numMembers=1,activityIDs={2},age=4},
            {hasSelf=false,numMembers=1,activityIDs={3},age=20},
            {hasSelf=true,numMembers=1,activityIDs={3},age=1},
            {hasSelf=false,numMembers=1,activityIDs={2},age=1},
        }
        H.stub(C_LFGList,"GetSearchResultInfo",function(id) return results[id] end)
        H.stub(C_LFGList,"GetSearchResultMemberCounts",function(id) return {LEADER_ROLE_TANK=id==4} end)
        local order={1,2,3,4}
        LFGBrowseUtil_SortSearchResults(order)
        T.same(order,{3,4,1,2})
        f:OnEvent("CVAR_UPDATE","disableSuggestedLevelActivityFilter")
        T.eq(cat:GetValue(),0)
        T.eq(act.header,"Any")
    end)
end
local characterSource = H.uiSourceDir("forever")
if characterSource then
    local function characterSourceClient()
        T.finally(H.snapshot())
        return H.stubClient({ client = assert(H.clientSurface("forever", ".")), widgets = true,
            gameData = true, level8 = true, level9 = true, uiSource = characterSource, clock = { start = 1 } })
    end

    test("archaeology source: skill changes update the portrait and rank from the archaeology profession", function()
        local st = characterSourceClient()
        T.eq(st.installedFrom.ArchaeologyFrame_OnEvent, "blizzard-ui")
        local frame = CreateFrame("Frame")
        function frame:SetPortraitToAsset(icon) self.icon = icon end
        local bar = CreateFrame("StatusBar", nil, frame)
        frame.rankBar, bar.text = bar, bar:CreateFontString(nil, nil, "GameFontNormal")
        st.character.set({ professions = { archaeology = { name = "Archaeology", icon = 42, rank = 17, max = 75 } } })
        ArchaeologyFrame_OnEvent(frame, "SKILL_LINES_CHANGED")
        T.eq(frame.icon, 42)
        T.same({ bar:GetMinMaxValues() }, { 0, 75 })
        T.eq(bar:GetValue(), 17)
        T.eq(bar.text:GetText(), "17/75")
    end)

    test("archaeology source: scrolling back restores the completed projects cursor only when enabled", function()
        local st = characterSourceClient()
        T.eq(st.installedFrom.ArchaeologyFrame_OnMouseWheel, "blizzard-ui")
        T.eq(st.installedFrom.ArchaeologyFrame_PageClick, "blizzard-ui")
        local previous = { raceIndex = 3, projectIndex = 4, onRare = false }
        local page = { currentPage = 2, currData = { onRare = true }, prevData = { previous },
            prevPageButton = CreateFrame("Button") }
        function page:UpdateFrame() self.updated = self.currentPage end
        local frame = { currentFrame = page, completedPage = page }
        H.stub(_G, "ArchaeologyFrame", frame)
        page.prevPageButton:Disable()
        ArchaeologyFrame_OnMouseWheel(frame, 1)
        T.eq(page.updated, nil)
        T.eq(page.currentPage, 2)
        page.prevPageButton:Enable()
        ArchaeologyFrame_OnMouseWheel(frame, 1)
        T.eq(page.updated, 1)
        T.same(page.currData, previous)
    end)

    test("follower source: ships share the landing page but use the shipyard mission frame", function()
        local st = characterSourceClient()
        T.eq(st.installedFrom.GetPrimaryGarrisonFollowerType, "blizzard-ui")
        local types, site = Enum.GarrisonFollowerType, Enum.GarrisonType.Type_6_0_Garrison
        local boat = types.FollowerType_6_0_Boat
        st.capi.set({ garrison = { landingPageType = site } })
        T.eq(GetPrimaryGarrisonFollowerType(site), types.FollowerType_6_0_GarrisonFollower)
        T.eq(GetGarrisonTypeForFollowerType(boat), site)
        T.eq(GetGarrisonMissionFrameNameForFollowerType(boat), "GarrisonShipyardFrame")
        T.eq(DoesFollowerMatchCurrentGarrisonType(boat), true)
        T.eq(DoesFollowerMatchCurrentGarrisonType(types.FollowerType_7_0_GarrisonFollower), false)
    end)

    test("follower source: list item levels and specialization borders depend on follower type", function()
        local st = characterSourceClient()
        T.eq(st.installedFrom.ShouldShowILevelInFollowerList, "blizzard-ui")
        T.eq(st.installedFrom.ShouldShowFollowerAbilityBorder, "blizzard-ui")
        local types = Enum.GarrisonFollowerType
        local info = { followerTypeID = types.FollowerType_7_0_GarrisonFollower, isMaxLevel = true }
        T.eq(ShouldShowILevelInFollowerList(info), true)
        info.isTroop = true
        T.eq(ShouldShowILevelInFollowerList(info), false)
        info.isTroop, info.isMaxLevel = false, false
        T.eq(ShouldShowILevelInFollowerList(info), false)
        T.eq(ShouldShowFollowerAbilityBorder(info.followerTypeID, { isSpecialization = true }), true)
        T.eq(ShouldShowFollowerAbilityBorder(info.followerTypeID, { isSpecialization = false }), false)
        T.eq(ShouldShowFollowerAbilityBorder(types.FollowerType_6_0_Boat, { isSpecialization = true }), false)
    end)

    test("follower source: tooltip reads the follower link and skips empty and unknown abilities", function()
        local st = characterSourceClient()
        T.eq(st.installedFrom.GarrisonFollowerTooltipTemplate_BuildDefaultDataForID, "blizzard-ui")
        T.eq(st.installedFrom.GarrisonFollowerTooltipTemplate_GetValidAbilities, "blizzard-ui")
        st.capi.set({ garrison = { followers = { { garrFollowerID = 17, name = "Scout", followerTypeID = 1,
            link = "|cnIQ3:|Hgarrfollower:17:3:40:650:12:0:99:11:21:0:0:0:4:0|h[Scout]|h|r" } },
            abilities = { [11] = { name = "Guard" }, [12] = { name = "Rush" } } } })
        T.eq(GarrisonFollowerTooltipTemplate_BuildDefaultDataForID(18), nil)
        local data = GarrisonFollowerTooltipTemplate_BuildDefaultDataForID(17)
        T.same({ data.name, data.quality, data.level, data.iLevel, data.trait1, data.spec1 }, { "Scout", 3, 40, 650, 21, 4 })
        T.same(GarrisonFollowerTooltipTemplate_GetValidAbilities({ data.ability1, data.ability2, data.ability3, data.ability4 }),
            { { id = 12, name = "Rush" }, { id = 11, name = "Guard" } })
    end)

    test("stable source: experience follows the selected slot and clears for an empty slot", function()
        local st = characterSourceClient()
        T.eq(st.installedFrom["StableExpBarMixin.GetPetExperience"], "blizzard-ui")
        st.character.set({ pet = { name = "Howl", experience = 13, experienceNeeded = 90 } })
        st.capi.set({ stable = { [2] = { name = "Paws", experience = 4, experienceNeeded = 70 } } })
        local frame = CreateFrame("Frame")
        local bar = Mixin(CreateFrame("StatusBar", nil, frame), StableExpBarMixin)
        T.same({ bar:GetPetExperience() }, { 13, 90 })
        frame.selectedPet = 2
        T.same({ bar:GetPetExperience() }, { 4, 70 })
        frame.selectedPet = 3
        T.same({ bar:GetPetExperience() }, { 0, 0 })
    end)

    test("stable source: cancelling a slot drag clears the cursor and leaves the pet in place", function()
        local st = characterSourceClient()
        T.eq(st.installedFrom["PetStableSlotMixin.OnDragStart"], "blizzard-ui")
        st.capi.set({ stable = { atMaster = true, [2] = { name = "Howl" } } })
        local slot = Mixin(CreateFrame("CheckButton"), PetStableSlotMixin)
        slot:SetID(2)
        slot:OnDragStart()
        T.same({ GetCursorInfo() }, { "pet", 2 })
        StableUtils.ClearPetCursor()
        T.eq(GetCursorInfo(), nil)
        T.eq(C_StableInfo.GetStablePetInfo(2).name, "Howl")
    end)

    test("transmog source: split shoulders select opposite camera angles", function()
        local st = characterSourceClient()
        T.eq(st.installedFrom.InitializeSlotLocationInfo, "blizzard-ui")
        T.eq(st.installedFrom["TransmogUtil.GetCameraVariation"], "blizzard-ui")
        local appearances, illusions = C_TransmogOutfitInfo.GetAllSlotLocationInfo()
        T.eq(appearances[2].slotName, "SHOULDERSLOT")
        T.eq(appearances[3].slotName, "SHOULDERSLOT")
        T.eq(illusions[1].slotName, "MAINHANDSLOT")
        st.character.set({ equipment = { [3] = { id = 991003, equipLoc = "INVTYPE_SHOULDER",
            transmog = { applied = { appearanceID = 10, secondaryAppearanceID = 11 } } } } })
        local u = TransmogUtil
        local primary = u.GetTransmogLocation(3, Enum.TransmogType.Appearance, false)
        local secondary = u.GetTransmogLocation(3, Enum.TransmogType.Appearance, true)
        T.eq(u.GetCameraVariation(primary), 1)
        T.eq(u.GetCameraVariation(secondary), 0)
        T.eq(u.GetCameraVariation(primary, false), nil)
        T.eq(u.GetUseTransmogSkin("HEADSLOT"), false)
        T.eq(u.GetUseTransmogSkin("SHOULDERSLOT"), true)
    end)

    test("transmog source: wardrobe counts alternate sources once per slot and refreshes after clearing", function()
        local st = characterSourceClient()
        T.eq(st.installedFrom["WardrobeSetsDataProviderMixin.GetSetSourceCounts"], "blizzard-ui")
        local provider = CreateFromMixins(WardrobeSetsDataProviderMixin)
        local function collectChest(owned)
            st.capi.set({ transmog = {
                sources = { [7] = { itemID = 97, visualID = 42, isCollected = owned },
                    [8] = { itemID = 98, visualID = 40 }, [9] = { itemID = 99, visualID = 41, isCollected = true } },
                sets = { [3] = { name = "Fox", slots = { [5] = { 7 }, [1] = { 8, 9 } } } } } })
        end
        collectChest(false)
        T.same({ provider:GetSetSourceCounts(3) }, { 1, 2 })
        collectChest(true)
        T.same({ provider:GetSetSourceCounts(3) }, { 1, 2 })
        provider:ClearSets()
        T.same({ provider:GetSetSourceCounts(3) }, { 2, 2 })
    end)
end
local renownSource = H.uiSourceDir("forever")
if renownSource then
    local function renownClient(factions)
        T.finally(H.snapshot())
        local st = H.stubClient({ client = assert(H.clientSurface("forever", ".")), widgets = true,
            gameData = true, level8 = true, level9 = true, uiSource = renownSource, clock = { start = 1 } })
        st.character.set({ reputation = { factions = factions } })
        return st
    end

    test("renown source: landing list filters expansions and sorts visible factions by priority then name", function()
        local st = renownClient({
            { id = 10, name = "Vale", major = { expansionID = 9, uiPriority = 1 } },
            { id = 11, name = "Hill", major = { expansionID = 9, uiPriority = 1 } },
            { id = 12, name = "Wood", major = { expansionID = 9, uiPriority = 2 } },
            { id = 13, name = "Keep", major = { expansionID = 9, uiPriority = 3, hiddenFromExpansionPage = true } },
            { id = 14, name = "Bay", major = { expansionID = 8, uiPriority = 1 } },
        })
        T.eq(st.installedFrom["MajorFactionListMixin.Refresh"], "blizzard-ui")
        local list = CreateFromMixins(MajorFactionListMixin)
        list.ScrollBar = CreateFrame("Frame")
        list.ScrollBox = { SetDataProvider = function(self, data) self.data = data end,
            HasScrollableExtent = function(self) return self.data:GetSize() > 2 end }
        list:SetExpansionFilter(9)
        list:Refresh()
        local data = list.ScrollBox.data
        T.eq(data:GetSize(), 3)
        T.same({ data:Find(1).name, data:Find(2).name, data:Find(3).name }, { "Wood", "Hill", "Vale" })
        T.ok(list.ScrollBar:IsShown())
        list:SetExpansionFilter(8)
        list:OnEvent("MAJOR_FACTION_UNLOCKED")
        T.eq(list.ScrollBox.data:Find(1).name, "Bay")
        T.eq(list.ScrollBar:IsShown(), false)
    end)

    test("renown source: unlock banner is immediate and level gains above one wait a second", function()
        local st = renownClient({
            { id = 72, name = "Town", major = { isUnlocked = true } },
            { id = 73, name = "Hill", major = { isUnlocked = true, hideRenownLevelUpToast = true } },
        })
        T.eq(st.installedFrom["MajorFactionUnlockToastMixin.OnEvent"], "blizzard-ui")
        T.eq(st.installedFrom["MajorFactionsRenownToastMixin.OnEvent"], "blizzard-ui")
        local banners = {}
        local function record(_, data)
            banners[#banners + 1] = data
            TopBannerManager_BannerFinished()
        end
        local unlock = Mixin(CreateFrame("Frame"), MajorFactionUnlockToastMixin)
        unlock.PlayBanner = record
        unlock:Hide()
        unlock:OnEvent("MAJOR_FACTION_UNLOCKED", 73)
        unlock:OnEvent("MAJOR_FACTION_UNLOCKED", 72)
        T.eq(banners[1].name, "Town")
        local toast = CreateFromMixins(MajorFactionsRenownToastMixin)
        toast.PlayBanner = record
        local event = "MAJOR_FACTION_RENOWN_LEVEL_CHANGED"
        toast:OnEvent(event, 72, 1, 0)
        toast:OnEvent(event, 72, 2, 3)
        toast:OnEvent(event, 73, 2, 1)
        toast:OnEvent(event, 72, 3, 2)
        st.advance(.5)
        T.eq(#banners, 1)
        st.advance(.5)
        T.eq(#banners, 2)
        T.eq(banners[2].majorFactionID, 72)
        T.eq(banners[2].renownLevel, 3)
    end)

    test("renown source: toast joins reward descriptions and clears visuals on an empty level", function()
        local st = renownClient({ { id = 72, name = "Town", major = { rewards = {
            [2] = { { icon = 123, toastDescription = "Map" }, { icon = 456, toastDescription = "Mount" } },
        } } } })
        T.eq(st.installedFrom["MajorFactionsRenownToastMixin.SetupRewardVisuals"], "blizzard-ui")
        local toast = Mixin(CreateFrame("Frame"), MajorFactionsRenownToastMixin)
        toast.RewardIcon, toast.RewardIconRing = toast:CreateTexture(), toast:CreateTexture()
        toast.RewardIconMouseOver, toast.RewardDescription = CreateFrame("Frame"), toast:CreateFontString(nil, nil, "GameFontNormal")
        toast:SetupRewardVisuals(72, 2)
        T.eq(toast.RewardIcon:GetTexture(), 123)
        T.eq(toast.RewardIcon:GetWidth(), 52)
        T.eq(toast.RewardDescription:GetText(), "Map|nMount")
        toast:SetupRewardVisuals(72, 3)
        T.eq(toast.RewardIcon:GetWidth(), 1)
        T.eq(toast.RewardIcon:IsShown(), false)
        T.eq(toast.RewardIconRing:IsShown(), false)
        T.eq(toast.RewardIconMouseOver:IsShown(), false)
        T.eq(toast.RewardDescription:GetText(), nil)
    end)
end
for _, client in ipairs({ERA, FOREVER}) do
    local title = "instance reset API: " .. (client == ERA and "era " or "forever ")
    test(title .. "confirmation resets only eligible dungeon saves", function()
        local source = H.uiSourceDir(client == ERA and "era" or "forever")
        T.eq(W.withState(9, function(ctx)
            ctx.character({lockouts={instances={
                {name="Cavern", reset=600, resettable=true},
                {name="Raid", reset=3600, isRaid=true, locked=true},
            }}, instance={type="party"}})
            local inside = CanShowResetInstances()
            ResetInstances()
            local afterInside = GetNumSavedInstances()
            ctx.character({instance=false, group={members={{name="Leader",leader=true}}}})
            local member = CanShowResetInstances()
            ResetInstances()
            local afterMember = GetNumSavedInstances()
            ctx.character({group={player={leader=true},members={{name="Friend"}}}})
            local leader = CanShowResetInstances()
            local afterCancel = GetNumSavedInstances()
            if source then
                UnitPopupResetInstancesButtonMixin:OnClick()
                StaticPopup_FindVisible("CONFIRM_RESET_INSTANCES"):GetButton2():Click()
                afterCancel = GetNumSavedInstances()
                UnitPopupResetInstancesButtonMixin:OnClick()
                StaticPopup_FindVisible("CONFIRM_RESET_INSTANCES"):GetButton1():Click()
            else
                ResetInstances()
            end
            return J(inside, afterInside, member, afterMember, leader, afterCancel,
                GetNumSavedInstances(), (GetSavedInstanceInfo(1)))
        end, client, nil, source), "returned [false|2|false|2|true|2|1|Raid]")
    end)
    test(title .. "low-level raid preference starts false and accepts the documented default", function()
        T.eq(ok(9, function(ctx)
            local unset = GetAllowLowLevelRaid()
            ctx.character({player={allowLowLevelRaid=true}})
            local seeded = GetAllowLowLevelRaid()
            SetAllowLowLevelRaid()
            local cleared = GetAllowLowLevelRaid()
            SetAllowLowLevelRaid(true)
            return J(unset, seeded, cleared, GetAllowLowLevelRaid())
        end, client), "returned [false|true|false|true]")
    end)
end
test("level 9 character: player stat changes deliver client events after state updates", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local unitEvents = { "UNIT_STATS", "UNIT_ATTACK_SPEED", "UNIT_ATTACK", "UNIT_ATTACK_POWER",
                "UNIT_DAMAGE", "UNIT_RANGEDDAMAGE", "UNIT_RANGED_ATTACK_POWER", "UNIT_RESISTANCES",
                "UNIT_DEFENSE", "UNIT_SPELL_HASTE" }
            local globalEvents = { "COMBAT_RATING_UPDATE", "MASTERY_UPDATE", "SPELL_POWER_CHANGED",
                "SPEED_UPDATE", "LIFESTEAL_UPDATE", "AVOIDANCE_UPDATE", "STURDINESS_UPDATE" }
            local player, target, global = CreateFrame("Frame"), CreateFrame("Frame"), CreateFrame("Frame")
            local unitSeen, globalSeen, targetCount, updated = {}, {}, 0, false
            for _, name in ipairs(unitEvents) do
                player:RegisterUnitEvent(name, "player")
                target:RegisterUnitEvent(name, "target")
            end
            for _, name in ipairs(globalEvents) do if C_EventUtils.IsEventValid(name) then global:RegisterEvent(name) end end
            target:SetScript("OnEvent", function() targetCount = targetCount + 1 end)
            player:SetScript("OnEvent", function(_, name, ...)
                assert(select("#", ...) == 1 and (...) == "player")
                unitSeen[#unitSeen + 1] = name
                if name == "UNIT_ATTACK_SPEED" and UnitAttackSpeed("player") == 2 then updated = true end
            end)
            global:SetScript("OnEvent", function(_, name, ...)
                assert(select("#", ...) == 0)
                globalSeen[#globalSeen + 1] = name
            end)
            local stats = { attributes = { 4, 8 }, attackSpeed = { 2, 3 }, attackBothHands = { 5 },
                rangedAttack = { 1 }, attackPower = { 8 }, weaponAttackPower = { 4 }, damage = { 9 },
                rangedDamage = { 10 }, rangedAttackPower = { 11 }, armorList = { 12 }, resistance = { [2] = { 13 } },
                defense = { 14 }, defenseSkill = { 14 }, spellHaste = 15, rating = { 16 }, ratingBonus = { 17 },
                mastery = 18, masteryEffect = { 19 }, spellDamage = { 20 }, spellHealing = 21, speed = 22,
                lifesteal = 23, avoidance = 24, sturdiness = 25 }
            local expected = 0
            for _, name in ipairs(globalEvents) do if C_EventUtils.IsEventValid(name) then expected = expected + 1 end end
            ctx.character({ stats = stats })
            assert(#unitSeen == #unitEvents and #globalSeen == expected and updated)
            local function checkOnce(names, seen)
                for _, name in ipairs(names) do
                    if C_EventUtils.IsEventValid(name) then
                        local count = 0
                        for _, item in ipairs(seen) do if item == name then count = count + 1 end end
                        assert(count == 1, name)
                    end
                end
            end
            checkOnce(unitEvents, unitSeen)
            checkOnce(globalEvents, globalSeen)
            unitSeen, globalSeen = {}, {}
            ctx.character({ stats = stats })
            assert(#unitSeen == 0 and #globalSeen == 0)
            stats.rating[1] = 26
            ctx.character({ stats = stats })
            assert(#unitSeen == 0 and #globalSeen == 1 and globalSeen[1] == "COMBAT_RATING_UPDATE")
            globalSeen = {}
            ctx.character({ stats = false })
            return J(#unitSeen, #unitEvents, #globalSeen, expected, targetCount, updated,
                UnitAttackSpeed("player"), GetCombatRating(1))
        end, client), client == ERA and "returned [10|10|3|3|0|true|0|0]" or "returned [10|10|7|7|0|true|0|0]")
    end
end)

test("Forever unit queries read the unit fixture", function()
    T.eq(ok(9, function(ctx)
        local idle = J(UnitInPartyShard("player"), UnitIsInInteractRange("target"),
            UnitQuestTrivialLevelRangeScaling("player"), UnitUsesAmmo("player"))
        ctx.character({
            player = { usesAmmo = true, questTrivialRange = 4, questTrivialRangeScaling = 8 },
            group = { members = { { name = "Guide", inPartyShard = true } } },
            target = { name = "Vendor", inInteractRange = true },
        })
        return idle .. "/" .. J(UnitInPartyShard("party1"), UnitInPartyShard("player"),
            UnitIsInInteractRange("target"), UnitIsInInteractRange("party1"),
            UnitQuestTrivialLevelRangeScaling("player"), UnitQuestTrivialLevelRange("player"),
            UnitUsesAmmo("player"), UnitUsesAmmo("party1"))
    end, FOREVER), "returned [false|false|0|false/true|false|true|false|8|4|true|false]")
    T.eq(ok(9, function()
        return J(type(UnitInPartyShard), type(UnitIsInInteractRange),
            type(UnitQuestTrivialLevelRangeScaling), type(UnitUsesAmmo))
    end, ERA), "returned [nil|nil|nil|nil]")
end)

if not shared then W.finish() end
