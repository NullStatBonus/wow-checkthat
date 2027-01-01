-- Offline level 9: the idle character (money, channels, spellbook, currency), animation groups, nine-slice panels, undocumented globals, census frame fields and the second batch of Blizzard Lua ports.
-- Split from the former tests/test_level9.lua by area; the helpers every area shares are in tests/level9_helpers.lua.
local ns, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local Runner, FAKE_MEASURED, withRealData, FX, ERA, FOREVER, at, ok, helpers2 = W.Runner, W.FAKE_MEASURED, W.withRealData, W.FX, W.ERA, W.FOREVER, W.at, W.ok, W.helpers2
local helpers, snippet, HB = W.helpers, W.snippet, W.HB

for _, client in ipairs({"era","forever"}) do
    local function flow(w,h)
        T.finally(H.snapshot())
        H.stubClient({client=H.clientSurface(client,"."),widgets=true,gameData=true,level8=true,level9=true,
            uiSource=H.uiSourceDir(client)})
        local box=CreateFrame("Frame",nil,UIParent)
        box:SetSize(w,h)
        FlowContainer_Initialize(box)
        return box,function(width,height,kind)
            local f=CreateFrame("Frame",nil,box)
            f:SetSize(width,height)
            f.frameType=kind
            FlowContainer_AddObject(box,f)
            return f
        end
    end
    local function position(f,x,y)
        local point,parent,relative,dx,dy=f:GetPoint()
        T.eq(point,"TOPLEFT"); T.eq(parent,f:GetParent()); T.eq(relative,"TOPLEFT")
        T.eq(dx,x); T.eq(dy,y)
    end
    test("flow container: "..client.." retry atomic rows, pause, remove and measure",function()
        local box,add=flow(60,80)
        FlowContainer_PauseUpdates(box)
        FlowContainer_SetHorizontalSpacing(box,2)
        FlowContainer_SetVerticalSpacing(box,3)
        local a=add(30,10)
        FlowContainer_BeginAtomicAdd(box)
        local b,c=add(20,12),add(20,7)
        FlowContainer_EndAtomicAdd(box)
        T.eq(a:GetNumPoints(),0)
        FlowContainer_ResumeUpdates(box)
        position(a,0,0); position(b,0,-15); position(c,22,-15)
        T.same({FlowContainer_GetUsedBounds(box)},{44,27})
        FlowContainer_RemoveObject(box,a)
        position(b,0,0); position(c,22,0)
        T.same({FlowContainer_GetUsedBounds(box)},{44,12})
        FlowContainer_RemoveAllObjects(box)
        FlowContainer_DoLayout(box)
        T.same({FlowContainer_GetUsedBounds(box)},{0,0})
    end)
    test("flow container: "..client.." vertical offsets, spacers and explicit breaks",function()
        local box,add=flow(120,70)
        FlowContainer_SetOrientation(box,"vertical")
        FlowContainer_SetStartingOffset(box,3,-4)
        FlowContainer_SetVerticalSpacing(box,2)
        FlowContainer_SetHorizontalSpacing(box,1)
        FlowContainer_AddSpacer(box,5)
        FlowContainer_AddPrimarySpacer(box,7)
        local a=add(12,10)
        FlowContainer_AddLineBreak(box)
        local b=add(4,8)
        position(a,10,-9); position(b,23,-4)
        T.same({FlowContainer_GetUsedBounds(box)},{27,21})
    end)
    test("flow container: "..client.." target stacking, flagged count and oversized atomic groups",function()
        local box,add=flow(100,80)
        H.stub(InputUtil,"IsGamepadUIEnabled",function() return true end)
        FlowContainer_SetMaxPerLine(box,1)
        local a,b,c,d=add(10,4,"target"),add(10,9,"flagged"),add(30,10),add(20,10)
        position(a,0,0); position(b,client=="era" and 0 or 14,-4)
        position(c,10,0); position(d,0,-10)
        FlowContainer_RemoveAllObjects(box)
        FlowContainer_BeginAtomicAdd(box)
        local first,second=add(70,10),add(70,10)
        FlowContainer_EndAtomicAdd(box)
        position(first,0,0); position(second,70,0)
        T.same({FlowContainer_GetUsedBounds(box)},{140,10})
    end)
end

for _, toc in ipairs({ERA, FOREVER}) do
    test("scroll drag: "..toc.." tree drops exclude descendants and preserve parentage", function()
        T.eq(ok(9,function(ctx)
            local box=CreateFrame("Frame",nil,UIParent,"WowScrollBoxList")
            box.DragDelegate=CreateFrame("Frame",nil,box)
            box:SetPoint("BOTTOMLEFT",UIParent,"BOTTOMLEFT",20,20)
            box:SetSize(100,90)
            local rows,dp={},CreateTreeDataProvider()
            local a,b=dp:Insert({}),dp:Insert({})
            local child=a:Insert({})
            box.GetDataProvider=function() return dp end
            box.EnumerateFrames=function() return ipairs(rows) end
            box.ForEachFrame=function(_,visit)
                for _,f in ipairs(rows) do
                    if visit(f,f:GetElementData())==ScrollBoxConstants.StopIteration then break end
                end
            end
            box.GetDerivedScrollOffset=function() return 0 end
            box.ScrollToOffset=function(_,v) assert(v==0) end
            local d=ScrollUtil.InitDefaultTreeDragBehavior(box)
            d:SetReorderable(true)
            d:SetCursorFactory(function() return "ScrollBoxDragBoxTemplate" end)
            for i,node in ipairs({a,child,b}) do
                local f=CreateFrame("Button",nil,box)
                rows[i]=f
                f:SetPoint("TOPLEFT",box,"TOPLEFT",0,-30*(i-1)); f:SetSize(100,30)
                f:EnableMouse(true)
                f.GetElementData=function() return node end
                f.GetElementDataIndex=function() return i end
                box:TriggerEvent("OnInitializedFrame",f,node)
            end
            ctx.drag(rows[1],0,-30)
            assert(a:GetParent()==dp:GetRootNode() and child:GetParent()==a)
            ctx.drag(rows[1],0,-60)
            return a:GetParent()==b,child:GetParent()==a,d:GetDragging()
        end,toc),"returned [true, true, false]")
    end)
    test("scroll drag: "..toc.." configuration, child ownership, edge panning and release", function()
        T.eq(ok(9, function()
            local box = CreateFrame("Frame", nil, UIParent, "WowScrollBoxList")
            box.DragDelegate = CreateFrame("Frame",nil,box)
            box:SetPoint("BOTTOMLEFT",UIParent,"BOTTOMLEFT",10,20)
            box:SetSize(90,100)
            local d = CreateScrollBoxDragBehavior(box)
            assert(d and box.dragBehavior == d and d:IsDragEnabled() and not d:GetDragging())
            assert(d:GetAreaIntersectMargin() == 5 and d:ScrollBoxContainsCursor(100,120) and not d:ScrollBoxContainsCursor(101,120))
            d:SetAreaIntersectMargin(function(a,b,c) return a+b+c end)
            d:SetCursorHitInsets(2,4)
            local a,b=d:GetCursorHitInsets()
            assert(a==2 and b==4 and d:GetAreaIntersectMargin(1,2,3)==6)
            local up,down
            box.ScrollDecrease=function(_,v) up=v end
            box.ScrollIncrease=function(_,v) down=v end
            d:TryVerticalEdgeScroll(.5,20,145)
            d:TryVerticalEdgeScroll(.5,20,-50)
            local parent,child = CreateFrame("Button",nil,box),CreateFrame("Button",nil,box)
            parent.GetElementData=function() return "parent" end
            box.EnumerateFrames=function() return ipairs({parent}) end
            d:SetGetChildrenFrames(function() return {child} end)
            assert(not d:RebuildOnDrop())
            d:SetGetChildrenElementData(function() return {"child"} end)
            d:Register(function() return false end,function() return false end)
            box:TriggerEvent("OnInitializedFrame",parent,"parent")
            assert(d:FindFrame("child")==parent and child:GetElementDataIndex()==1 and parent:GetScript("OnDragStart"))
            box:TriggerEvent("OnReleasedFrame",parent,"parent")
            return up,down,d:RebuildOnDrop(),parent:GetScript("OnDragStart")==nil
        end,toc),"returned [0.25, 2, true, true]")
    end)
    test("scroll drag: "..toc.." delegated row swap, insert, veto and finalization", function()
        T.eq(ok(9,function(ctx)
            local box=CreateFrame("Frame",nil,UIParent,"WowScrollBoxList")
            box.DragDelegate=CreateFrame("Frame",nil,box)
            box:SetPoint("BOTTOMLEFT",UIParent,"BOTTOMLEFT",20,20)
            box:SetSize(100,90)
            local rows,dp={},CreateDataProvider({"a","b","c"})
            box.GetDataProvider=function() return dp end
            box.GetFrames=function() return rows end
            box.EnumerateFrames=function() return ipairs(rows) end
            box.GetDerivedScrollOffset=function() return 4 end
            box.ScrollToOffset=function(_,v) assert(v==4) end
            local d=ScrollUtil.InitDefaultLinearDragBehavior(box)
            d:SetReorderable(true)
            d:SetCursorFactory(function() return "ScrollBoxDragBoxTemplate" end)
            local events={}
            d:SetPostDrop(function(data)
                assert(data.dataProvider==dp)
                events[#events+1]=(data.isSwap and "swap" or "move")..data.newSourceData.elementDataIndex
            end)
            d:SetFinalizeDrop(function() events[#events+1]="done" end)
            for i=1,3 do
                local f=CreateFrame("Button",nil,box)
                f:SetPoint("TOPLEFT",box,"TOPLEFT",0,-30*(i-1)); f:SetSize(100,30)
                f:EnableMouse(true)
                f.GetElementData=function() return dp:Find(i) end
                f.GetElementDataIndex=function() return i end
                rows[i]=f
                box:TriggerEvent("OnInitializedFrame",f,dp:Find(i))
            end
            d:SetDragPredicate(function() return false end)
            ctx.drag(rows[1],0,-30)
            assert(not next(events))
            d:SetDragPredicate(nil)
            d:SetDropPredicate(function() return false end)
            ctx.drag(rows[1],0,-30)
            assert(not next(events))
            d:SetDropPredicate(nil)
            ctx.drag(rows[1],0,-30)
            assert(dp:Find(1)=="b" and dp:Find(2)=="a","swap")
            ctx.drag(rows[1],0,-73)
            assert(dp:Find(3)=="b" and dp:Find(1)=="a","insert")
            assert(not d:GetDragging() and not d.dropPreview and not d.cursorFrame and not next(d.candidate))
            return table.concat(events,"/"),rows[1]:GetAlpha()
        end,toc),"returned [swap2/done/move3/done, 1]")
    end)
end

for _,toc in ipairs({ERA,FOREVER}) do
    test("item confirmation: "..toc.." protected items require text, escape preserves and enter deletes",function()
        T.eq(ok(9,function(ctx)
            ctx.character({bags={[0]={size=2,slots={{id=2589,count=2},{id=2592}}}}})
            local function show(which,slot)
                C_Container.PickupContainerItem(0,slot)
                local dialog=StaticPopup_Show(which,"Cloth")
                local edit=dialog:GetEditBox()
                assert(edit:IsShown() and edit:HasFocus() and not dialog:GetButton1():IsEnabled(),"confirmation focus")
                return dialog,edit
            end
            local d,b=show("DELETE_GOOD_ITEM",1)
            b:SetText("no")
            b:GetScript("OnEnterPressed")(b)
            assert(d:IsShown() and CursorHasItem(),"early accept")
            b:SetText(DELETE_ITEM_CONFIRM_STRING:lower())
            assert(d:GetButton1():IsEnabled())
            b:GetScript("OnEscapePressed")(b)
            assert(not d:IsShown() and not CursorHasItem() and b:GetText()=="" and C_Item.GetItemCount(2589)==2)
            local q,e=show("DELETE_GOOD_QUEST_ITEM",2)
            e:SetText(DELETE_ITEM_CONFIRM_STRING)
            assert(q:GetButton1():IsEnabled(),"quest confirmation disabled")
            e:GetScript("OnEnterPressed")(e)
            ctx.advance(0)
            return q:IsShown(),CursorHasItem(),C_Item.GetItemCount(2592)
        end,toc),"returned [false, false, 0]")
    end)
    test("item confirmation: "..toc.." cancel, lost cursor and accept clear the merchant refund selection",function()
        T.eq(ok(9,function(ctx)
            ctx.character({bags={[0]={size=2,slots={{id=2589,count=2}}}}})
            local function show(which)
                C_Container.PickupContainerItem(0,1)
                MerchantFrame_SetRefundItem(4,true)
                assert(MerchantFrame.refundItem==4 and MerchantFrame.refundItemEquipped)
                return StaticPopup_Show(which,"Cloth")
            end
            local d=show("DELETE_ITEM")
            d:GetButton2():Click()
            assert(not CursorHasItem() and not MerchantFrame.refundItem and C_Item.GetItemCount(2589)==2)
            d=show("DELETE_QUEST_ITEM")
            ClearCursor()
            StaticPopup_OnUpdate(d,.1)
            assert(not d:IsShown() and not MerchantFrame.refundItemEquipped)
            d=show("DELETE_ITEM")
            d:GetButton1():Click()
            return C_Item.GetItemCount(2589),CursorHasItem(),d:IsShown()
        end,toc),"returned [0, false, false]")
    end)
end

test("item confirmation: Forever deletes only the matching GUID and rejects stale or locked rows",function()
    T.eq(ok(9,function(ctx)
        local function seed() ctx.character({bags={[0]={size=3,slots={{id=2589,count=2},{id=2589,count=4}}}}}) end
        seed()
        local item=C_Item
        local loc=ItemLocation:CreateFromBagAndSlot(0,2)
        local old=item.GetItemGUID(loc)
        seed()
        local current=item.GetItemGUID(loc)
        C_Container.PickupContainerItem(0,1)
        StaticPopup_Show("DELETE_ITEM","Cloth",nil,{itemGUID=old}):GetButton1():Click()
        assert(item.GetItemCount(2589)==6 and CursorHasItem(),"stale GUID fell back to cursor")
        item.LockItem(loc)
        item.DeleteItem(current)
        assert(item.GetItemGUID(loc)==current)
        item.UnlockItem(loc)
        StaticPopup_Show("DELETE_QUEST_ITEM","Cloth",nil,{itemGUID=current}):GetButton1():Click()
        assert(item.GetItemCount(2589)==2 and CursorHasItem(),"unrelated pickup")
        local held=item.GetItemGUID(C_Cursor.GetCursorItem())
        item.DeleteItem(held)
        return item.GetItemCount(2589),CursorHasItem(),item.IsItemGUIDInInventory(held)
    end,FOREVER),"returned [0, false, false]")
end)

test("item confirmation: equipment deletion preserves nonempty bags and locked gear",function()
    for _,toc in ipairs({ERA,FOREVER}) do
        T.eq(ok(9,function(ctx)
            ctx.character({equipment={[5]={id=10001}},bags={[1]={item={id=4496},size=6,slots={{id=2589}}}}})
            PickupInventoryItem(20)
            assert(CursorHasItem())
            DeleteCursorItem()
            assert(GetInventoryItemID("player",20)==4496 and CursorHasItem(),"nonempty bag")
            ClearCursor()
            PickupInventoryItem(5)
            local loc=C_Cursor.GetCursorItem()
            C_Item.LockItem(loc)
            DeleteCursorItem()
            assert(CursorHasItem() and C_Item.GetItemID(loc)==10001,"locked gear")
            C_Item.UnlockItem(loc)
            StaticPopup_Show("DELETE_ITEM","Gear"):GetButton1():Click()
            return CursorHasItem(),C_Item.DoesItemExist(loc)
        end,toc),"returned [false, false]")
    end
end)

test("item confirmation: delayed Forever deletion rechecks the GUID at commit",function()
    T.eq(ok(9,function(ctx)
        local function seed() ctx.character({bags={[0]={size=3,slots={{id=2589,count=2}}}}}) end
        seed()
        local loc=ItemLocation:CreateFromBagAndSlot(0,1)
        C_Item.DeleteItem(C_Item.GetItemGUID(loc))
        seed()
        ctx.settle()
        local current=C_Item.GetItemGUID(loc)
        assert(current)
        C_Item.DeleteItem(current)
        assert(C_Item.GetItemGUID(loc)==current)
        C_Container.PickupContainerItem(0,1)
        C_Container.PickupContainerItem(0,2)
        ctx.settle()
        return C_Item.GetItemCount(2589),C_Item.IsItemGUIDInInventory(current)
    end,FOREVER,{delayedServer=true}),"returned [0, false]")
end)

for _,client in ipairs({"era","forever"}) do
    local function search()
        T.finally(H.snapshot())
        local st=H.stubClient({client=H.clientSurface(client,"."),level8=true,level9=true,widgets=true,
            gameData=true,uiSource=H.uiSourceDir(client)})
        st.onUIFailure=function(path) error(path) end
        if not SEARCH_RESULTS_SHOW_COUNT then
            H.stub(_G,"SEARCH_RESULTS_SHOW_COUNT","Show All %d Results")
        end
        st.frames.addonTemplates.CTSearchList={name="CTSearchList",inherits="SearchBoxListTemplate",keyValues={
            {"buttonTemplate","SearchBoxListAllButtonTemplate","string"},
            {"showAllButtonTemplate","SearchBoxListAllButtonTemplate","string"},
            {"buttonCount","2","number"},{"minCharacters","3","number"}}}
        return CreateFrame("EditBox",nil,UIParent,"CTSearchList")
    end
    test("list search: "..client.." autocomplete keys and highlighted suffix",function()
        local edit=search()
        edit:SetPoint("CENTER",UIParent,"CENTER")
        AutoCompleteButton1:SetHeight(14)
        AutoComplete_OnLoad(AutoCompleteBox)
        T.eq(AutoCompleteBox.maxHeight,5*AutoCompleteButton1:GetHeight())
        T.ok(AutoCompleteBox:IsEventRegistered("GUILD_ROSTER_UPDATE"))
        AutoCompleteEditBox_OnKeyDown(edit,"BACKSPACE")
        T.eq(edit.disallowAutoComplete,true)
        AutoCompleteEditBox_OnKeyUp(edit,"A")
        T.eq(edit.disallowAutoComplete,true)
        AutoCompleteEditBox_OnKeyUp(edit,"BACKSPACE")
        T.eq(edit.disallowAutoComplete,false)
        T.eq(AutoComplete_GetNumResults({numResults=3}),3)
        edit:SetText("Al")
        edit:SetCursorPosition(2)
        edit.autoCompleteParams={}
        edit.autoCompleteSource=function() return {{name="Alpha",priority=1}} end
        edit.addHighlightedText=true
        AutoCompleteEditBox_OnChar(edit)
        T.eq(edit:GetText(),"Alpha")
        T.eq(edit:GetCursorPosition(),2)
        AutoCompleteBox.parent,AutoCompleteBox.numResults=edit,3
        AutoCompleteBox:Show()
        AutoComplete_SetSelectedIndex(AutoCompleteBox,1)
        T.ok(AutoCompleteEditBox_OnArrowPressed(edit,"UP"))
        T.eq(AutoComplete_GetSelectedIndex(AutoCompleteBox),3)
        T.ok(AutoCompleteEditBox_OnArrowPressed(edit,"DOWN"))
        T.eq(AutoComplete_GetSelectedIndex(AutoCompleteBox),1)
    end)
    test("list search: "..client.." focus, minimum length, wrap and activation",function()
        local box=search()
        T.eq(box:GetSearchButtonCount(),2)
        local results=CreateFrame("Frame",nil,UIParent)
        box:SetSearchResultsFrame(results)
        box:SetFocus()
        T.eq(results:IsShown(),false)
        box:SetText("ab")
        T.eq(box:IsCurrentTextValidForSearch(),false)
        box:SetText("abc")
        T.same({box:OnTextChanged()},{true,"abc"})
        local rows=box:GetButtons()
        rows[1]:Show(); rows[2]:Show()
        box:UpdateSearchPreview(true,true,2)
        T.ok(box:IsSearchPreviewShown())
        T.eq(box:GetAllResultsButton():IsShown(),false)
        box:OnKeyDown("UP")
        T.eq(box.selectedIndex,2)
        T.ok(rows[2].selectedTexture:IsShown())
        box:OnKeyDown("DOWN")
        T.eq(box.selectedIndex,1)
        rows[2]:OnEnter()
        local activated
        rows[2]:HookScript("OnClick",function(f) activated=f:GetID() end)
        box:OnEnterPressed()
        T.eq(activated,2)
        T.eq(box:IsSearchPreviewShown(),false)
    end)
    test("list search: "..client.." progress, overflow, reset and close",function()
        local box=search()
        box:SetFocus()
        box:SetText("Find")
        local p,all=box.searchProgress,box:GetAllResultsButton()
        box:UpdateSearchPreview(false,false,0)
        T.ok(p.loading:IsShown() and not p.bar:IsShown())
        box:UpdateSearchPreview(false,true,0)
        T.ok(p.bar:IsShown() and not p.loading:IsShown())
        p.bar:SetValue(500); p.bar.previousResults=2
        box:UpdateSearchPreview(false,false,0)
        T.eq(p.bar:GetValue(),0); T.eq(p.bar.previousResults,nil)
        box:HideSearchProgress()
        T.eq(box:IsSearchPreviewShown(),false)
        for _,b in ipairs(box:GetButtons()) do b:Show() end
        box:UpdateSearchPreview(true,true,9)
        box:SetSearchPreviewSelectionToAllResults()
        T.eq(all.text:GetText(),SEARCH_RESULTS_SHOW_COUNT:format(9))
        T.ok(all:IsShown() and all.selectedTexture:IsShown())
        local _,relative=box.searchPreviewContainer.botLeftCorner:GetPoint(2)
        T.eq(relative,all)
        box:Close()
        T.ok(not box:HasFocus() and not box:IsSearchPreviewShown())
        box:Clear()
        T.eq(box:GetText(),"")
    end)
end

test("template events: OnLoad keeps unit filters and registration order", function()
    for _, toc in ipairs({ERA, FOREVER}) do
        T.eq(ok(9, function(ctx)
            local calls = 0
            local templates = CreateFrame("Frame")._frames8.addonTemplates
            templates.CTEventTemplate = {name="CTEventTemplate", scripts={
                {handler="OnLoad", compiled=function(self)
                    self:RegisterEvent("PLAYER_MONEY")
                    self:RegisterUnitEvent("UNIT_AURA", "player", "target")
                    self:SetScript("OnEvent", function() calls = calls+1 end)
                end},
            }}
            local f = CreateFrame("Frame", nil, UIParent, "CTEventTemplate")
            T.ok(f:IsEventRegistered("PLAYER_MONEY"))
            T.same({f:IsEventRegistered("UNIT_AURA")}, {true, "player", "target"})
            ctx.fire("UNIT_AURA", "pet", {isFullUpdate=true})
            ctx.fire("UNIT_AURA", "target", {isFullUpdate=true})
            ctx.fire("PLAYER_MONEY")
            return calls
        end, toc), "returned [2]")
    end
end)

local function customAura()
    T.finally(H.snapshot())
    local st = H.stubClient({client = assert(H.clientSurface("forever", ".")), widgets = true, gameData = true,
        level8 = true, level9 = true, uiSource = H.uiSourceDir("forever")})
    return CreateFrame("AuraContainer", nil, UIParent, "CustomAuraContainerTemplate"), st
end

if H.uiSourceDir("forever") then
    test("custom aura: stock table security lowers confidence only for the calling addon", function()
        local create = assert(loadstring([[
            local f = CreateFrame("AuraContainer", nil, UIParent, "CustomAuraContainerTemplate")
            f:AddAuraGroup("buff", "HELPFUL", {})
        ]], "@" .. H.foldPath("tests/fixtures/MockAddon/Aura.lua")))
        local trace = { wanted = { settablesecurity = true }, rows = {}, seen = {} }
        local result = Runner.run({ toc = FOREVER, level = 9, steps = {{hook = "check"}} }, {
            uiSource = H.uiSourceDir("forever"), gapTrace = trace, testDir = "tests",
            hooks = { check = function()
                create()
                local helper = CreateFrame("AuraContainer", nil, UIParent, "CustomAuraContainerTemplate")
                helper:AddAuraGroup("buff", "HELPFUL", {})
            end },
        })
        T.ok(result.ok, result.loadError or result.steps[1].detail)
        T.eq(#trace.rows, 2)
        T.eq(trace.rows[1].via, "addon")
        T.eq(trace.rows[2].via, "test")
        local row = trace.rows[1]
        T.eq(row.owner, "stock")
        T.ok(row.file:match("Blizzard_AuraContainer/Blizzard_AuraContainerGroups.lua$"))
        T.eq(row.line, 28)
        local hits = 0
        for _, e in ipairs(result.emptyCalls) do
            if e.name == "settablesecurity" then
                hits = hits + e.count
                T.ok(e.defaulted)
                T.eq(e.args, nil)
            end
        end
        T.eq(hits, 1)
    end)

    test("custom aura: pinned group manager owns frame assignments across refreshes", function()
        local f, st = customAura()
        local original = st.stockAuraGroups.CreateAuraGroupManager
        local calls, group = 0
        st.stockAuraGroups.CreateAuraGroupManager = function(...)
            local manager = original(...)
            local refresh = manager.RefreshAuraGroup
            function manager:RefreshAuraGroup(g, unit)
                calls, group = calls + 1, g
                return refresh(self, g, unit)
            end
            return manager
        end
        local function show(auras)
            st.character.set({auras={player=auras}})
            f:GetScript("OnEvent")(f, "UNIT_AURA", "player")
            f:GetScript("OnUpdate")(f, .1)
        end
        f:SetUnit("player")
        f:SetEnabled(true)
        f:AddAuraGroup("buff", "HELPFUL", {maxFrameCount=2, sortMethod=AuraContainerSortMethod.NameOnly})
        local a = {name="A", instanceID=1, spellId=10, icon=1}
        local b = {name="B", instanceID=2, spellId=20, icon=2}
        show({b,a})
        T.eq(calls, 1)
        local first, second = group:GetFramesByAura()[1], group:GetFramesByAura()[2]
        T.ok(first and second and first ~= second)
        T.eq(group:GetFramesByIndex()[1], first)
        show({b})
        T.eq(group:GetFramesByIndex()[1], second)
        T.eq(first:IsShown(), false)
        T.eq(second:IsShown(), true)
        show({a,b})
        T.eq(group:GetFramesByAura()[1], first)
        T.eq(group:GetFramesByAura()[2], second)
        T.eq(f:GetAuraGroupFrameCount("buff"), 10)
        local key = secretwrap(1)
        T.raises(function() return group:GetFramesByAura()[key] end, "secret key")
        T.eq(calls, 3)
        T.eq(secretunwrap, nil)
    end)
end

test("custom aura: measured frame type, independent flow settings and reset", function()
    local f = customAura()
    T.eq(f:GetObjectType(), "Frame")
    T.ok(f:IsObjectType("Frame"))
    T.eq(f:GetUnit(), nil)
    T.eq(f:IsEnabled(), false)
    T.eq(f:IsEditModePreviewEnabled(), true)
    f:SetEditModePreviewEnabled(false)
    T.eq(f:IsEditModePreviewEnabled(), false)
    f:SetFlowLayoutPadding(2, 3, 4, 5)
    T.same({f:GetFlowLayoutPadding()}, {2, 3, 4, 5})
    f:SetFlowLayoutGrowthDirection(-1, 1)
    T.same({f:GetFlowLayoutGrowthDirection()}, {-1, 1})
    f:SetFlowLayoutAxis(AnchorUtil.FlowLayoutAxis.Vertical)
    T.eq(f:GetFlowLayoutAxis(), AnchorUtil.FlowLayoutAxis.Vertical)
    f:SetFlowLayoutAnchorPoint("BOTTOMRIGHT")
    f:SetFlowLayoutMaximumLineSize(80)
    T.eq(f:GetFlowLayoutMaximumLineSize(), 80)
    local other = CreateFrame("AuraContainer", nil, UIParent, "CustomAuraContainerTemplate")
    T.eq(other:GetFlowLayoutAnchorPoint(), "TOPLEFT")
    T.eq(f:GetFlowLayoutAnchorPoint(), "BOTTOMRIGHT")
    f:ResetFlowLayoutOptions()
    T.same({f:GetFlowLayoutPadding()}, {0, 0, 0, 0})
    T.eq(f:GetFlowLayoutMaximumLineSize(), math.huge)
    T.eq(f:GetFlowLayoutAxis(), AnchorUtil.FlowLayoutAxis.Horizontal)
    T.raises(function() f:SetFlowLayoutAxis(999) end, "layoutAxis")
end)

test("custom aura: registration validates before callbacks and preserves frame ownership", function()
    local f = customAura()
    local created = {}
    local function init(button) created[#created + 1] = button end
    T.eq(f:GetAuraGroupFrameCount("buff"), 0)
    T.eq(f:GetAuraGroupFrame("buff", 1), nil)
    T.raises(function() f:AddAuraGroup("buff", "HELPFUL", {initializeFrame=init, maxFrameCount=-1}) end, "maxFrameCount")
    T.eq(f:HasAuraGroup("buff"), false)
    T.eq(#created, 0)
    f:AddAuraGroup("buff", "HELPFUL", {initializeFrame=init, maxFrameCount=1})
    T.eq(f:HasAuraGroup("buff"), true)
    T.eq(#created, 10)
    T.eq(f:GetAuraGroupFrameCount("buff"), 10)
    T.eq(f:GetAuraGroupFrame("buff", 1), created[1])
    T.eq(created[1]:GetParent(), f)
    T.eq(f:IsAuraGroupEnabled("buff"), true)
    f:SetAuraGroupEnabled("buff", false)
    T.eq(f:IsAuraGroupEnabled("buff"), false)
    T.raises(function() f:AddAuraGroup("buff", "HELPFUL") end, "already exists")
    T.raises(function() f:SetAuraSlotEnabled("absent", false) end, "not found")
    T.raises(function() f:AddAuraSlot("tag", "NONSENSE") end, "filter")
    local slot = f:AddAuraSlot("tag", "HARMFUL", {initializeFrame=init})
    T.eq(slot, created[11])
    T.eq(f:GetAuraSlotFrame("tag"), slot)
    T.eq(f:GetAuraSlotFrame("absent"), nil)
    local hand = AuraContainerItemEnchantmentSlot.MainHand
    local weapon = f:AddItemEnchantment(hand, {initializeFrame=init})
    T.eq(weapon, created[12])
    T.eq(f:GetItemEnchantmentFrame(hand), weapon)
    f:SetItemEnchantmentEnabled(hand, false)
    T.eq(f:IsItemEnchantmentEnabled(hand), false)
    T.raises(function() f:AddItemEnchantment(hand) end, "already exists")
end)

test("custom aura: visible frame counts follow the active unit and copied filters on updates", function()
    T.eq(ok(9, function(ctx)
        ctx.character({auras = {player = {{name="A", spellId=10, instanceID=1}, {name="B", spellId=11, instanceID=2}}}})
        local f = CreateFrame("AuraContainer", nil, UIParent, "CustomAuraContainerTemplate")
        local function count()
            ctx.advance(.1)
            local n = 0
            for i=1,f:GetAuraGroupFrameCount("buff") do if f:GetAuraGroupFrame("buff", i):IsShown() then n=n+1 end end
            return n
        end
        f:SetUnit("player")
        f:AddAuraGroup("buff", "HELPFUL", {maxFrameCount=1})
        local filters = {includeSpellIDs={[10]=true}}
        local slot = f:AddAuraSlot("one", "HELPFUL", {candidateFilters=filters})
        filters.includeSpellIDs[10] = nil
        assert(count() == 0 and not slot:IsShown())
        f:SetEnabled(true)
        assert(f:IsEnabled() and f:GetUnit() == "player" and count() == 1 and slot:IsShown())
        T.same({f:IsEventRegistered("UNIT_AURA")}, {true, "player"})
        f:Hide()
        T.eq(f:IsEventRegistered("UNIT_AURA"), false)
        f:Show()
        T.ok(f:IsEventRegistered("UNIT_FLAGS"))
        f:SetAuraGroupMaxFrameCount("buff", 2)
        f:SetAuraSlotCandidateFilters("one", filters)
        assert(count() == 2 and not slot:IsShown())
        f:SetAuraGroupFilterString("buff", "HARMFUL")
        assert(count() == 0)
        f:SetAuraSlotCandidateFilters("one", nil)
        f:SetUnit("none")
        assert(count() == 0 and not slot:IsShown())
        return "ok"
    end, FOREVER), "returned [ok]")
end)

test("custom aura: capped groups sort before selecting and refresh icons on aura events", function()
    T.eq(ok(9, function(ctx)
        local f = CreateFrame("AuraContainer", nil, UIParent, "CustomAuraContainerTemplate")
        local auras = {{name="B", icon=11, instanceID=2, spellId=20}, {name="A", icon=22, instanceID=1, spellId=10}}
        ctx.character({auras={player=auras}})
        local function init(button)
            button:SetIcon(button:CreateTexture())
        end
        f:SetUnit("player")
        f:SetEnabled(true)
        f:AddAuraGroup("sorted", "HELPFUL", {initializeFrame=init, maxFrameCount=1, sortMethod=AuraContainerSortMethod.NameOnly})
        local function active()
            ctx.advance(.1)
            for i=1,10 do
                local button = f:GetAuraGroupFrame("sorted", i)
                if button:IsShown() then return button end
            end
        end
        local first = active()
        T.eq(first:GetObjectType(), "Button")
        T.eq(first:GetIcon():GetTexture(), 22)
        f:SetAuraGroupSortMethod("sorted", AuraContainerSortMethod.NameOnly, AuraContainerSortDirection.Reverse)
        local second = active()
        T.eq(second:GetIcon():GetTexture(), 11)
        auras[1].icon = 33
        ctx.character({auras={player=auras}})
        T.eq(C_UnitAuras.GetAuraDataByIndex("player", 1, "HELPFUL").icon, 33)
        T.ok(f:IsEventRegistered("UNIT_AURA"))
        ctx.fire("UNIT_AURA", "player", {isFullUpdate=true})
        T.eq(active(), second)
        T.eq(second:GetIcon():GetTexture(), 33)
        T.raises(function() second:SetIcon(f:CreateTexture()) end, "descendant")
        second:ClearIcon()
        T.eq(second:GetIcon(), nil)
        return "ok"
    end, FOREVER), "returned [ok]")
end)

test("custom aura: policies, sort rules, enchantment events and invalid updates", function()
    T.eq(ok(9, function(ctx)
        local f = CreateFrame("AuraContainer", nil, UIParent, "CustomAuraContainerTemplate")
        local p = CustomAuraContainerAuraProcessingPolicy
        assert(f:GetAuraProcessingPolicy() == p.None)
        f:SetAuraProcessingPolicy(p.ProcessAura, {ignoreDebuffs=true})
        T.raises(function() f:SetAuraProcessingPolicy(p.None, {}) end, "options")
        T.eq(f:GetAuraProcessingPolicy(), p.ProcessAura)
        f:SetAuraProcessingPolicy(p.None)
        local slot = f:AddAuraSlot("one", "HELPFUL")
        f:SetAuraSlotFilterString("one", "HARMFUL")
        f:SetAuraSlotSortMethod("one", AuraContainerSortMethod.Name, AuraContainerSortDirection.Normal)
        T.raises(function() f:SetAuraSlotSortMethod("one", 999, 1) end, "sortMethod")
        f:SetAuraSlotEnabled("one", false)
        T.eq(f:IsAuraSlotEnabled("one"), false)
        f:AddAuraGroup("many", "HELPFUL")
        f:SetAuraGroupCandidateFilters("many", {maxDuration=60})
        f:SetAuraGroupLayout("many", {elementWidth=10, layoutIndex=1})
        T.raises(function() f:SetAuraGroupLayout("many", {elementWidth=-1}) end, "non-negative")
        T.raises(function() f:SetAuraGroupCandidateFilters("many", {isStealable=1}) end, "isStealable")
        local hand = f:AddItemEnchantment(AuraContainerItemEnchantmentSlot.MainHand, {hidePermanent=true})
        f:SetItemEnchantmentSortMethod(AuraContainerItemEnchantmentSortMethod.Slot, AuraContainerSortDirection.Normal)
        f:SetItemEnchantmentLayout({placement=CustomAuraContainerItemEnchantmentPlacement.AfterAuraGroups})
        f:ResetItemEnchantmentLayout()
        f:SetEnabled(true)
        ctx.advance(.1)
        assert(not hand:IsShown() and not slot:IsShown())
        ctx.character({player={weaponEnchants={main={id=5, expires=5000}}}})
        T.ok(C_PaperDollInfo.GetTemporaryEnchantmentInfo(16).hasExpirationTime)
        T.ok(f:IsEventRegistered("WEAPON_ENCHANT_CHANGED"))
        ctx.fire("WEAPON_ENCHANT_CHANGED")
        ctx.advance(.1)
        assert(hand:IsShown())
        f:SetEnabled(false)
        T.eq(f:IsEventRegistered("WEAPON_SLOT_CHANGED"), false)
        ctx.advance(.1)
        assert(not hand:IsShown())
        return "ok"
    end, FOREVER), "returned [ok]")
end)

for _, client in ipairs({"era", "forever"}) do
    local function backdropClient()
        T.finally(H.snapshot())
        local src = H.uiSourceDir(client)
        local st = H.stubClient({client = assert(H.clientSurface(client, ".")), widgets = true, gameData = true,
            level8 = true, level9 = true, uiSource = src})
        if src then
            T.eq(st.installedFrom["BackdropTemplateMixin.SetupTextureCoordinates"], "blizzard-ui")
            T.eq(st.installedFrom["TooltipBackdropTemplateMixin.TooltipBackdropOnLoad"], "blizzard-ui")
        end
    end
    test("backdrop templates: " .. client .. " tiled center and edges update at the effective scale", function()
        backdropClient()
        local f = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
        f:SetSize(80, 48)
        f:SetBackdrop({edgeFile = "edge", bgFile = "bg", edgeSize = 8, tile = true, tileSize = 16})
        T.same({f.Center:GetTexCoord()}, {0,0,0,3,5,0,5,3})
        T.same({f.TopLeftCorner:GetTexCoord()}, {.5078125,.0625,.5078125,.9375,.6171875,.0625,.6171875,.9375})
        T.eq(f.TopEdge:GetHeight(), 8)
        T.eq(f.LeftEdge:GetWidth(), 8)
        T.eq(f.TopLeftCorner:GetTexture(), "edge")
        T.eq(f.Center:GetTexture(), "bg")
        f:SetBorderBlendMode("ADD")
        T.eq(f.TopEdge:GetBlendMode(), "ADD")
        T.eq(f.Center:GetBlendMode(), "BLEND")
        f:SetScale(.5)
        f:SetSize(96, 16)
        f:OnBackdropSizeChanged()
        T.same({f.Center:GetTexCoord()}, {0,0,0,.5,3,0,3,.5})
        T.eq(select(2, f.TopEdge:GetTexCoord()), 3.9375)
        T.eq(select(4, f.RightEdge:GetTexCoord()), 0)
    end)
    test("backdrop templates: " .. client .. " nine pieces have their places", function()
        backdropClient()
        local f = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
        f:SetSize(200, 100)
        f:SetPoint("CENTER")
        local function places(names)
            local out = {}
            for _, name in ipairs(names) do
                local p = f[name]
                out[name] = { p:GetLeft() - f:GetLeft(), f:GetTop() - p:GetTop(), p:GetWidth(), p:GetHeight() }
            end
            return out
        end
        f:SetBackdrop({edgeFile = "edge", bgFile = "bg", edgeSize = 16, insets = {left = 4, right = 5, top = 6, bottom = 7}})
        T.same(places({"Center", "TopLeftCorner", "TopRightCorner", "BottomLeftCorner", "BottomRightCorner", "TopEdge", "BottomEdge",
            "LeftEdge", "RightEdge"}), {
            Center = {4, 6, 191, 87},
            TopLeftCorner = {0, 0, 16, 16}, TopRightCorner = {184, 0, 16, 16},
            BottomLeftCorner = {0, 84, 16, 16}, BottomRightCorner = {184, 84, 16, 16},
            TopEdge = {16, 0, 168, 16}, BottomEdge = {16, 84, 168, 16},
            LeftEdge = {0, 16, 16, 68}, RightEdge = {184, 16, 16, 68},
        })
        T.eq(f.Center:GetDrawLayer(), "BACKGROUND")
        T.eq(f.TopEdge:GetDrawLayer(), "BORDER")
        f:SetBackdrop({bgFile = "bg"}) -- without insets the background fills the frame
        T.same(places({"Center"}), { Center = {0, 0, 200, 100} })
        f:SetBackdrop({edgeFile = "edge", edgeSize = 1}) -- without a background file the center stays between the edges
        T.same(places({"Center", "RightEdge"}), { Center = {1, 1, 198, 98}, RightEdge = {199, 1, 1, 98} })
    end)
    test("backdrop templates: " .. client .. " colors read through textures and clear removes files", function()
        backdropClient()
        local f = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
        f:SetSize(24, 16)
        f:SetBackdrop({bgFile = "bg", edgeFile = "edge", edgeSize = 8, tile = true, tileSize = 0})
        T.same({f.Center:GetTexCoord()}, {0,0,0,2,3,0,3,2})
        f:SetBackdropColor(.2, .3, .4)
        f:SetBackdropBorderColor(.5, .6, .7, .8)
        T.same({f.Center:GetVertexColor()}, {.2,77/255,.4,1})
        T.same({f.BottomEdge:GetVertexColor()}, {128/255,.6,179/255,.8})
        f.Center:SetVertexColor(.1, .2, .3, .4)
        T.same({f:GetBackdropColor()}, {26/255,51/255,77/255,102/255})
        f:ClearBackdrop()
        T.eq(f.Center:GetTexture(), nil)
        T.eq(f.TopLeftCorner:GetTexture(), nil)
        f:SetBackdrop({bgFile = "new"})
        T.same({f.Center:GetTexCoord()}, {0,0,0,1,1,0,1,1})
        T.same({f.Center:GetVertexColor()}, {1,1,1,1})
    end)
    test("backdrop templates: " .. client .. " file tiling and edge sizes follow piece type", function()
        backdropClient()
        local f = Mixin(CreateFrame("Frame"), BackdropTemplateMixin)
        local p = { SetTexture = function(self, ...) self.texture = {...} end, SetSize = function(self, ...) self.size = {...} end }
        f.backdropInfo = {edgeFile = "edge", bgFile = "bg", tile = true, tileEdge = false, edgeSize = 11}
        f:SetupPieceVisuals(p, {pieceName = "TopEdge"})
        T.same(p.texture, {"edge", false, false})
        T.same(p.size, {0,11})
        f:SetupPieceVisuals(p, {pieceName = "Center"})
        T.same(p.texture, {"bg", true, true})
        T.same(p.size, {0,0})
        f:SetupPieceVisuals(p, {pieceName = "BottomRightCorner"})
        T.same(p.size, {11,11})
    end)
    test("backdrop templates: " .. client .. " tooltip colors, blend exclusions and layout inheritance", function()
        backdropClient()
        local tip = Mixin(CreateFrame("Frame"), TooltipBackdropTemplateMixin)
        local n = Mixin(CreateFrame("Frame", nil, tip), NineSlicePanelMixin)
        tip.NineSlice, tip.layoutType, tip.theme = n, "Custom", "Tooltip"
        n.atlasKey = "theme"
        T.eq(n:GetFrameLayoutType(), "Custom")
        T.eq(n:GetFrameLayoutTextureKit(), "Tooltip")
        n.layoutType, n.layoutTextureKit = "Other", "Local"
        T.eq(n:GetFrameLayoutType(), "Other")
        T.eq(n:GetFrameLayoutTextureKit(), "Local")
        tip.backdropColor, tip.backdropColorAlpha = CreateColor(.1, .2, .3), .4
        tip.backdropBorderColor = CreateColor(.7, .8, .9)
        tip:TooltipBackdropOnLoad()
        T.same({tip:GetBackdropColor()}, {26/255,51/255,77/255,102/255})
        T.same({tip:GetBackdropBorderColor()}, {179/255,204/255,230/255,1})
        T.eq(n.Center:GetTexelSnappingBias(), 0)
        T.eq(n.RightEdge:IsSnappingToPixelGrid(), false)
        n:SetBlendMode("ADD", {Center = true})
        T.eq(n.RightEdge:GetBlendMode(), "ADD")
        tip:SetBorderBlendMode("MOD")
        T.eq(n.TopLeftCorner:GetBlendMode(), "MOD")
        T.eq(n.Center:GetBlendMode(), "BLEND")
    end)
end

for _, client in ipairs({"era", "forever"}) do
    test("aura inbound: " .. client .. " nine-slice color handles missing corners", function()
        T.finally(H.snapshot())
        H.stubClient({client = assert(H.clientSurface(client, ".")), widgets = true, gameData = true, level8 = true, level9 = true})
        local n = Mixin(CreateFrame("Frame"), NineSlicePanelMixin)
        n.RightEdge, n.Center = n:CreateTexture(), n:CreateTexture()
        n:SetVertexColor(.1, .2, .3)
        n:SetCenterColor(1, .5, .2, .7)
        T.same({n:GetBorderColor()}, {26/255, 51/255, 77/255, 1})
        T.same({n:GetCenterColor()}, {1, 128/255, 51/255, 179/255})
    end)
end

local function auraClient(source)
    T.finally(H.snapshot())
    return H.stubClient({client = assert(H.clientSurface("forever", ".")), widgets = true, gameData = true,
        level8 = true, level9 = true, clock = {start = 10}, uiSource = source})
end

test("aura inbound: timed signals replace, cancel and expire before dispatch", function()
    local st = auraClient()
    local map, seen
    map = C_Timer.NewTimedSignalMap(function(key) seen = {key, map:HasSignal(key)} end)
    map:SignalAfter(4, 1)
    map:SignalAt(4, 13)
    map:SignalAfter(2, 2)
    T.same({map:GetNextSignal()}, {2, 12})
    T.eq(map:GetSignalCount(), 2)
    T.eq(map:GetSignalTime(4), 13)
    map:CancelSignal(2)
    st.advance(2)
    T.eq(seen, nil)
    st.advance(1)
    T.same(seen, {4, false})
    map:SignalAfter(5, 0)
    map:CancelAllSignals()
    st.advance(1)
    T.eq(map:GetSignalCount(), 0)
    T.eq(seen[1], 4)
end)

test("aura inbound: option processors return independent offsets, colors and insets", function()
    auraClient()
    local options = {backdropInfo = {edgeFile = "border", insets = {left = 2}},
        borderColor = {r = 1, g = 0, b = 0, a = .5}, anchorOffsets = {bottom = -1}}
    local copy = C_AuraContainerUtil.ProcessAuraTooltipBackdropOptions(options)
    T.same(copy.anchorOffsets, {left = 0, top = 0, right = 0, bottom = -1})
    T.same({copy.borderColor:GetRGBA()}, {1, 0, 0, .5})
    T.eq(copy.backdropInfo.insets.right, 0)
    copy.backdropInfo.insets.left = 8
    T.eq(options.backdropInfo.insets.left, 2)
    T.eq(options.anchorOffsets.top, nil)
    T.eq(C_AuraContainerUtil.ProcessAuraTooltipTextureSliceOptions({asset = 7}).drawLayerSublevel, 0)
    T.eq(C_AuraContainerUtil.ProcessAuraTooltipNineSliceOptions({layoutName = "Dialog"}).anchorOffsets.left, 0)
end)

for _, auraSource in ipairs({false, H.uiSourceDir("forever")}) do
    local source = auraSource and "blizzard-ui" or "fake_final.lua"
    test("aura inbound: " .. source .. " duration curve promotes on exact thresholds", function()
        auraClient(auraSource)
        local f = AuraContainerInbound.GetDefaultAuraDurationFormatter()
        T.eq(f, AuraContainerInbound.GetDefaultAuraDurationFormatter())
        T.eq(f:GetDesiredUnitCount(), 1)
        T.eq(f:GetRounding(), Enum.SecondsFormatterRounding.Truncate)
        local curve, band = f:GetMaxIntervalCurve(), Enum.SecondsFormatterInterval
        T.same({curve:Evaluate(90), curve:Evaluate(91), curve:Evaluate(5401), curve:Evaluate(129601)},
            {band.Seconds, band.Minutes, band.Hours, band.Days})
        T.same({f:Format(90), f:Format(91), f:Format(5401), f:Format(129601)}, {"90s", "2m", "2h", "2d"})
    end)
    test("aura inbound: " .. source .. " delegates swap styles on the private aura tooltip", function()
        local st = auraClient(auraSource)
        local failures = {}
        st.onUIFailure = function(path) failures[#failures + 1] = path end
        for _, method in ipairs({"SetTooltipBackdrop", "SetTooltipTextureSlice", "SetTooltipNineSlice"}) do
            T.eq(st.installedFrom["AuraContainerInbound." .. method], source)
        end
        AuraContainerInbound.SetTooltipBackdrop({backdropInfo = {bgFile = "fill"}, anchorOffsets = {left = -7}})
        T.same(failures, {})
        local tip = st.auraButtonTooltip
        T.eq(tip.BackdropContainer:GetBackdrop().bgFile, "fill")
        T.eq(select(4, tip.BackdropContainer:GetPoint()), -7)
        AuraContainerInbound.SetTooltipTextureSlice({asset = 123, color = CreateColor(1, .5, 0, 1)})
        T.same(failures, {})
        T.eq(tip.BackdropContainer:IsShown(), false)
        T.eq(tip.TextureSliceBackground:GetTexture(), 123)
        T.eq(select(2, tip.TextureSliceBackground:GetVertexColor()), 128/255)
        AuraContainerInbound.SetTooltipNineSlice({layoutName = "TooltipDefaultLayout", centerColor = CreateColor(.25, .5, 1, .75)})
        T.same({tip.NineSlice:GetCenterColor()}, {64/255, 128/255, 1, 191/255})
        AuraContainerInbound.ResetTooltipStyle()
        T.same(failures, {})
        T.eq(tip.TextureSliceBackground:IsShown(), false)
        T.eq(tip.NineSlice:IsShown(), true)
        T.eq(AuraButtonTooltip, nil)
    end)
end

for _, toc in ipairs({ ERA, FOREVER }) do
    test("history inventory: " .. toc .. " bounded recall restores draft and respects focus", function()
        T.eq(ok(9, function(ctx)
            local e = CreateFrame("EditBox", nil, UIParent)
            e:EnableKeyboard(true)
            e:SetHistoryLines(2)
            for _, line in ipairs({"old", "first", "last"}) do e:AddHistoryLine(line) end
            e:SetText("draft")
            local function key(k) ctx.key(e, k); return e:GetText() end
            local unfocused = key("UP")
            e:SetFocus()
            e:SetAltArrowKeyMode(true)
            local plain = key("UP")
            ctx.modifier("alt", true)
            local recalled = W.J(key("UP"), key("UP"), key("UP"), key("DOWN"), key("DOWN"))
            ctx.modifier("alt", false)
            e:SetAltArrowKeyMode(false)
            e:SetHistoryLines(1)
            local trimmed = W.J(key("UP"), key("UP"))
            e:ClearHistory()
            e:SetText("new")
            return W.J(unfocused, plain, recalled, trimmed, key("UP"), e:GetHistoryLines())
        end, toc), "returned [draft|draft|last|first|first|last|draft|last|last|new|1]")
    end)
    test("texture inventory: " .. toc .. " reset clears only the texcoord override", function()
        T.eq(ok(9, function()
            local t = CreateFrame("Frame"):CreateTexture()
            t:SetTexture(123)
            t:SetTexCoord(.1, .8, .2, .9)
            local n = select("#", t:ResetTexCoord())
            local once = W.J(t:GetTexCoord())
            t:SetTexCoord(1, 1, 1, 0, 0, 1, 0, 0)
            t:ResetTexCoord()
            return W.J(n, t:GetTexture(), once, t:GetTexCoord())
        end, toc), "returned [0|123|0|0|0|1|1|0|1|1|0|0|0|1|1|0|1|1]")
    end)
    test("texture inventory: " .. toc .. " frame rotation only affects its own textures", function()
        T.eq(ok(9, function()
            local f = CreateFrame("Frame")
            local a, b = f:CreateTexture(), f:CreateTexture()
            local label = f:CreateFontString()
            label:SetRotation(2)
            local child = CreateFrame("Frame", nil, f):CreateTexture()
            child:SetRotation(3)
            f:RotateTextures(1, .5, 0)
            local r, pivot = a:GetRotation()
            local before = W.J(r, pivot:GetXY())
            pivot.x = 1
            local _, same = a:GetRotation()
            local rb, pb = b:GetRotation()
            local other = W.J(rb, pb:GetXY())
            local n = select("#", f:RotateTextures(4))
            local rr, center = b:GetRotation()
            return W.J(before, same.x, other, label:GetRotation(), select("#", label:GetRotation()),
                child:GetRotation(), n, rr, center:GetXY())
        end, toc), "returned [1|0.5|0|0.5|1|0.5|0|2|1|3|0|4|0.5|0.5]")
    end)
    test("texture inventory: " .. toc .. " texture rotation snapshots its pivot", function()
        T.eq(ok(9, function()
            local t = CreateFrame("Frame"):CreateTexture()
            local p = CreateVector2D(0, .75)
            t:SetRotation(3, p)
            p.y = 1
            local r, saved = t:GetRotation()
            t:SetRotation(0)
            local _, center = t:GetRotation()
            return W.J(r, saved.x, saved.y, center:GetXY())
        end, toc), "returned [3|0|0.75|0.5|0.5]")
    end)
    test("edit inventory: " .. toc .. " selection, cursor and replacement", function()
        T.eq(ok(9, function()
            local e = CreateFrame("EditBox", nil, UIParent)
            e:SetText("à中y")
            e:HighlightText(2, 5)
            e:Insert("x")
            local replaced = W.J(e:GetText(), e:GetCursorPosition(), e:GetUTF8CursorPosition())
            e:SetCursorPosition(2)
            e:Insert("!")
            local inserted = e:GetText()
            e:HighlightText()
            e:Insert("all")
            local all = e:GetText()
            e:HighlightText()
            e:SetText("new")
            e:Insert("+")
            return W.J(replaced, inserted, all, e:GetText())
        end, toc), "returned [àxy|3|2|à!xy|all|new+]")
    end)
    test("edit inventory: " .. toc .. " census font copies a snapshot", function()
        T.eq(ok(9, function()
            local src = CreateFont("CtCopySource")
            src:SetFont("sample.ttf", 21, "OUTLINE")
            src:SetShadowOffset(2, -3)
            GameFontNormal:CopyFontObject("CtCopySource")
            src:SetFont("other.ttf", 10, "")
            return W.J(W.J(GameFontNormal:GetFont()), GameFontNormal:GetShadowOffset())
        end, toc), "returned [sample.ttf|21|OUTLINE|2|-3]")
    end)
end

test("order flow: cancellable callbacks exist independently of the order namespace", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function()
            local handle = C_FunctionContainers.CreateCallback(function() end)
            handle:Cancel()
            handle:Cancel()
            return type(handle.Cancel)
        end, toc), "returned [function]")
    end
end)

test("order flow: delayed results, cancellation, page offsets and independent customer views", function()
    T.eq(ok(9, function(ctx)
        local a, log = C_CraftingOrders, {}
        ctx.state({ orders = { pageSize = 1, rows = {
            { orderID = 1, orderType = 0, skillLineAbilityID = 31, tipAmount = 20 },
            { orderID = 2, orderType = 0, skillLineAbilityID = 31, tipAmount = 60 },
            { orderID = 3, orderType = 0, skillLineAbilityID = 32, tipAmount = 10 },
            { orderID = 4, orderType = 2, skillLineAbilityID = 31, tipAmount = 80 },
        } } })
        local function callback(...)
            log[#log + 1] = W.J(...)
        end
        local canceled = C_FunctionContainers.CreateCallback(callback)
        a.RequestCrafterOrders({ orderType = 0, selectedSkillLineAbility = 31, callback = canceled })
        canceled:Cancel()
        a.RequestCrafterOrders({ orderType = 0, callback = C_FunctionContainers.CreateCallback(callback) })
        local start = #log
        ctx.advance(0)
        local b = a.GetCrafterBuckets()[1]
        local page = W.J(start, #log, log[1], b.numAvailable, b.tipAmountAvg, b.tipAmountMax)
        local req = { orderType = 0, selectedSkillLineAbility = 31, offset = 1, primarySort = { sortType = 5, reversed = true },
            callback = C_FunctionContainers.CreateCallback(callback) }
        a.RequestCrafterOrders(req)
        req.offset = 0
        a.RequestCustomerOrders(req)
        ctx.advance(0)
        local orders = a.GetCrafterOrders()
        orders[1].orderID = -1
        return W.J(page, log[2], a.GetCrafterOrders()[1].orderID, a.GetCustomerOrders()[1].orderID)
    end, FOREVER), "returned [0|1|0|0|true|true|0|true|2|40|60|0|0|false|false|1|true|1|2]")
end)

test("order flow: only the correct claimed recipe can be crafted and fulfilled", function()
    T.eq(ok(9, function(ctx)
        local a = C_CraftingOrders
        ctx.character({ tradeskill = { recipes = { { recipeID = 77, skillLineAbilityID = 7, learned = true, item = 88 },
            { recipeID = 78, learned = true, item = 89 } } } })
        ctx.state({ orders = { claims = { [3] = { claimsRemaining = 1 } }, rows = {
            { orderID = 1, orderType = 0, profession = 3, spellID = 77, skillLineAbilityID = 7, customerGuid = UnitGUID("player") },
            { orderID = 2, orderType = 0, profession = 3, spellID = 77, skillLineAbilityID = 7 },
            { orderID = 3, orderType = 0, profession = 3, spellID = 77, skillLineAbilityID = 7 },
        } } })
        a.ClaimOrder(1, 3)
        local own = a.GetClaimedOrder() == nil
        a.ClaimOrder(2, 3)
        a.ClaimOrder(3, 3)
        a.FulfillOrder(2, "", 3)
        C_TradeSkillUI.CraftRecipe(78, 1, nil, nil, 2)
        local before = W.J(own, a.GetClaimedOrder().orderID, a.GetClaimedOrder().isFulfillable)
        C_TradeSkillUI.CraftRecipe(77, 1, nil, nil, 2)
        local ready = a.GetClaimedOrder().isFulfillable
        a.ReleaseOrder(2, 3)
        a.FulfillOrder(2, "Ready", 3)
        a.FulfillOrder(2, "Duplicate", 3)
        a.ClaimOrder(3, 3)
        local r = ctx.state().orders.rows[2]
        return W.J(before, ready, r.orderState, r.crafterNote, a.GetOrderClaimInfo(3).claimsRemaining, a.GetClaimedOrder() == nil)
    end, FOREVER), "returned [true|2|false|true|11|Ready|0|true]")
end)

test("order flow: customer filters, favorites, placement, cancellation and stale callbacks", function()
    T.eq(ok(9, function(ctx)
        local a = C_CraftingOrders
        ctx.state({ orders = { skillLineID = 8, options = {
            { skillLineAbilityID = 17, spellID = 72, skillUpSkillLineID = 8, itemID = 10, itemName = "Blue Belt", quality = 3, canUse = true, fee = 6 },
            { skillLineAbilityID = 18, spellID = 73, itemID = 11, itemName = "Green Belt", quality = 2 } } } })
        a.SetCustomerOptionFavorited(72, true)
        a.SetCustomerOptionFavorited(72, true)
        local opts = a.GetCustomerOptions({ searchText = "belt", usableOnly = true, isFavoritesSearch = true }).options
        local first = W.J(#opts, opts[1].itemID, a.HasFavoriteCustomerOptions(), a.GetNumFavoriteCustomerOptions(),
            a.CanOrderSkillAbility(17), a.CalculateCraftingOrderPostingFee(17, 0, 1), a.SkillLineHasOrders(8))
        a.PlaceNewOrder({ skillLineAbilityID = 17, orderType = 0, orderDuration = 1, tipAmount = 20 })
        local result
        a.ListMyOrders({ callback = C_FunctionContainers.CreateCallback(function(...) result = W.J(...) end) })
        ctx.advance(0)
        local row = a.GetMyOrders()[1]
        a.CancelOrder(row.orderID)
        local state = ctx.state().orders.rows[1].orderState
        a.ListMyOrders({ callback = C_FunctionContainers.CreateCallback(function() result = "stale" end) })
        ctx.state({ orders = false })
        ctx.advance(0)
        return W.J(first, row.spellID, row.orderState, state, result, #a.GetMyOrders(), a.HasFavoriteCustomerOptions())
    end, FOREVER), "returned [1|10|true|1|true|6|true|72|2|13|0|false|0|true|0|false]")
end)

test("order flow: foreign claims, wrong profession and failed casts cannot complete an order", function()
    T.eq(ok(9, function(ctx)
        local a, codes = C_CraftingOrders, {}
        local f = CreateFrame("Frame")
        f:RegisterEvent("CRAFTINGORDERS_CRAFT_ORDER_RESPONSE")
        f:SetScript("OnEvent", function(_, _, code, id) codes[#codes + 1] = W.J(code, id) end)
        ctx.character({ tradeskill = { recipes = { { recipeID = 77, learned = true, item = 88 } } } })
        ctx.state({ orders = { rows = {
            { orderID = 1, profession = 3, orderState = 4, spellID = 77, crafterGuid = "SomeoneElse" },
            { orderID = 2, profession = 3, spellID = 77 }
        } } })
        a.FulfillOrder(1, "", 3)
        a.ClaimOrder(2, 9)
        local wrong = a.GetClaimedOrder() == nil
        a.ClaimOrder(2, 3)
        C_TradeSkillUI.CraftRecipe(77, 0, nil, nil, 2)
        C_TradeSkillUI.CraftRecipe(77, 1, nil, nil, 1)
        ctx.advance(0)
        return W.J(wrong, a.GetClaimedOrder().isFulfillable, ctx.state().orders.rows[1].orderState, codes[1], codes[2])
    end, FOREVER), "returned [true|false|4|8|2|36|1]")
end)

test("order flow: owner auctions sort sparse item keys without replacing auction IDs", function()
    T.eq(ok(9, function(ctx)
        local a = C_AuctionHouse
        ctx.state({ auctions = { owned = { { auctionID = 3, itemID = 80, itemLevel = 8 }, { auctionID = 8, itemID = 81, itemLevel = 3 } } } })
        a.QueryOwnedAuctions({ { sortOrder = 2 } })
        ctx.advance(0)
        return W.J(a.GetOwnedAuctionInfo(1).auctionID, a.GetOwnedAuctionInfo(2).itemKey.itemLevel)
    end, FOREVER), "returned [8|8]")
end)

test("order flow: public stale threshold, skill line and order output agree across APIs", function()
    T.eq(ok(9, function(ctx)
        local a, t = C_CraftingOrders, C_TradeSkillUI
        ctx.character({ tradeskill = { recipes = {
            { recipeID = 77, learned = true, skillLineAbilityID = 9, orderOutputs = { [2] = { itemID = 102, hyperlink = "item:102" } } },
            { recipeID = 78, learned = false, skillLineAbilityID = 10 }
        } } })
        local cutoff = GetServerTime() + Constants.ProfessionConsts.PUBLIC_CRAFTING_ORDER_STALE_THRESHOLD
        ctx.state({ orders = { claims = { [3] = { claimsRemaining = 0 } }, rows = {
            { orderID = 1, orderType = 0, profession = 3, spellID = 77, expirationTime = cutoff + 1 },
            { orderID = 2, orderType = 0, profession = 3, spellID = 77, expirationTime = cutoff },
            { orderID = 3, orderType = 2, profession = 3, spellID = 78 },
        } } })
        a.ClaimOrder(3, 3)
        local unknown = a.GetClaimedOrder() == nil
        a.ReleaseOrder(3, 3)
        a.ClaimOrder(1, 3)
        local noQuota = a.GetClaimedOrder() == nil
        a.ClaimOrder(2, 3)
        local order = a.GetClaimedOrder()
        local info = t.GetRecipeInfoForSkillLineAbility(9)
        return W.J(unknown, noQuota, order and order.orderID, info.skillLineAbilityID,
            t.GetRecipeOutputItemData(77, nil, nil, 1, 2).itemID, C_TooltipInfo.GetRecipeResultItemForOrder(77, {}, 2, 1, 1).id)
    end, FOREVER), "returned [true|true|2|9|102|102]")
end)

test("order flow: timeouts, ignored customers and personal requests", function()
    T.eq(ok(9, function(ctx)
        local a = C_CraftingOrders
        ctx.character({ social = { ignores = { "Muted" } } })
        ctx.state({ orders = { claimDuration = 3, rows = {
            { orderID = 1, orderType = 2, profession = 3, customerName = "Muted" },
            { orderID = 2, orderType = 2, profession = 3, recraftable = true },
            { orderID = 3, orderType = 2, profession = 3, expirationTime = GetServerTime() + 1 },
        } } })
        a.UpdateIgnoreList()
        local first = a.GetPersonalOrdersInfo()[1].numPersonalOrders
        a.ClaimOrder(2, 3)
        local expires = a.GetClaimedOrder().claimEndTime
        ctx.advance(4)
        local timed = W.J(a.GetClaimedOrder() == nil, a.GetCraftingOrderTime() >= expires, a.GetPersonalOrdersInfo()[1].numPersonalOrders)
        a.RejectOrder(2, "Sorry", 3)
        return W.J(first, timed, ctx.state().orders.rows[2].orderState, #a.GetPersonalOrdersInfo())
    end, FOREVER), "returned [2|true|true|1|6|0]")
end)

-- === fix/l9-idle2: idle character's money, channels, spellbook, currency; ItemButton regions; ChatFrame hash tables; ScrollFrame pan extent ===
test("level 9: GetMoneyString builds the gold, silver and copper texture string; level 8 answers nothing", function()
    local function f()
        return GetMoneyString(1234567, true), GetMoneyString(0), GetMoneyString(0, false, false, true), GetMoneyString(100000000, true, true)
    end
    local d = ok(9, f, FOREVER)
    T.ok(d:find("123|TInterface\\MoneyFrame\\UI-GoldIcon:0:0:2:0|t 45|TInterface\\MoneyFrame\\UI-SilverIcon:0:0:2:0|t 67|TInterface\\MoneyFrame\\UI-CopperIcon:0:0:2:0|t", 1, true), d)
    T.ok(d:find("0|TInterface\\MoneyFrame\\UI-CopperIcon:0:0:2:0|t, 0|TInterface\\MoneyFrame\\UI-GoldIcon", 1, true), d) -- zero: copper alone, then gold
    T.eq((ok(8, function() return GetMoneyString(1234567, true) end, FOREVER)), "returned []")
end)

test("level 9: GetMoneyString separates thousands of gold with commas", function()
    local d = ok(9, function() return (GetMoneyString(12345670000, true):match("^([%d,]+)|T")) end, FOREVER)
    T.eq(d, "returned [1,234,567]")
end)

test("level 9: an idle character has no channel and no currency; level 8 answers nothing", function()
    local f = function() return GetNumDisplayChannels(), GetCurrencyListSize and GetCurrencyListSize() end
    T.eq(ok(9, f, ERA), "returned [0, 0]")
    T.eq(ok(8, f, ERA), "returned [nil, nil]")
end)

test("level 9: a spell the idle character has not learned is in no spellbook slot", function()
    local f = function() return C_SpellBook.FindSpellBookSlotForSpell(1234) == nil end
    T.eq(ok(9, f, FOREVER), "returned [true]")
end)

test("level 9: an ItemButton has the icon, Count and overlay regions of Blizzard's template; level 8 has none", function()
    local f = function()
        local b = CreateFrame("ItemButton", "CTL9Item", UIParent)
        local t = { type(b.icon), type(b.Count), type(b.IconBorder), type(b.IconOverlay2), type(b.searchOverlay) }
        if type(b.icon) == "table" then b.icon:SetAlpha(1) end
        return table.concat(t, ","), tostring(CTL9ItemIconTexture == b.icon)
    end
    T.eq(ok(9, f, FOREVER), "returned [table,table,table,table,table, true]")
    local d = ok(8, f, FOREVER)
    T.ok(not d:find("^returned %[table,"), d)
end)

test("level 9: an ItemButton lists the regions CTProbe measured, a Mask on Forever only (gap W11)", function()
    local f = function()
        local b = CreateFrame("ItemButton", nil, UIParent)
        local keys = {}
        for i = 1, select("#", b:GetRegions()) do keys[#keys + 1] = tostring((select(i, b:GetRegions()):GetParentKey())) end
        return table.concat(keys, ",")
    end
    T.eq(ok(9, f, FOREVER), "returned [Mask,icon,Count,Stock,searchOverlay,ItemContextOverlay,IconBorder,IconOverlay,IconOverlay2,NormalTexture,PushedTexture,HighlightTexture]")
    T.eq(ok(9, f, ERA), "returned [icon,Count,Stock,searchOverlay,ItemContextOverlay,IconBorder,IconOverlay,IconOverlay2,NormalTexture,PushedTexture,HighlightTexture]")
end)

test("level 9: a plain Button has no regions and no children, as measured (gap W11)", function()
    local f = function()
        local b = CreateFrame("Button", nil, UIParent)
        return select("#", b:GetRegions()), select("#", b:GetChildren())
    end
    T.eq(ok(9, f, FOREVER), "returned [0, 0]")
    T.eq(ok(9, f, ERA), "returned [0, 0]")
end)

test("level 9: CreateFrame with a census template that has no UI source fails as the game does (gap W12)", function()
    local f = function(name)
        return function()
            local made, err = pcall(CreateFrame, "Frame", nil, UIParent, name)
            return tostring(made), tostring(err):match("^[^\n]*CreateFrame%(%): [%w ]+") or "made"
        end
    end
    T.eq(ok(9, f("StoreButtonTemplate"), ERA), "returned [false, CreateFrame(): Cannot create a forbidden frame from a tainted context]")
    T.eq(ok(9, f("PrivateAuraTemplate"), FOREVER), "returned [false, CreateFrame(): Cannot create a forbidden frame from a tainted context]")
    T.eq(ok(9, f("StoreCardTemplate_NoSuchThing"), FOREVER), "returned [true, made]")
end)

test("level 9: an ItemButton made with an addon template keeps its icon region", function()
    local f = function()
        local b = CreateFrame("ItemButton", nil, UIParent, "BackdropTemplate")
        return type(b.icon)
    end
    T.eq(ok(9, f, FOREVER), "returned [table]")
end)

test("level 9: hash_ChatTypeInfoList maps a slash command's upper-case text to its key, hash_EmoteTokenList an emote", function()
    local f = function()
        return type(hash_ChatTypeInfoList), hash_ChatTypeInfoList["/S"], type(hash_EmoteTokenList), type(hash_SlashCmdList), next(hash_SlashCmdList) == nil
    end
    local d = ok(9, f, FOREVER)
    T.eq(d, "returned [table, SAY, table, table, true]")
    T.eq(ok(8, function() return type(hash_ChatTypeInfoList) end, FOREVER), "returned [nil]")
end)

test("level 9: a ScrollFrameTemplate frame has a ScrollBar, GetPanExtent (30) and SetPanExtent; level 8 has no SetPanExtent", function()
    local f = function()
        local s = CreateFrame("ScrollFrame", nil, UIParent, "ScrollFrameTemplate")
        local first = s:GetPanExtent()
        s:SetPanExtent(7)
        return type(s.ScrollBar), first, s:GetPanExtent()
    end
    T.eq(ok(9, f, FOREVER), "returned [table, 30, 7]")
    local _, s8 = at(8, f, FOREVER)
    T.ok(not s8.ok, "level 8 raises")
end)

test("level 9: every frame carries [0], its userdata handle", function()
    local f = function() return type(CreateFrame("Frame")[0]), type(UIParent:CreateTexture()[0]) end
    T.eq(ok(9, f, FOREVER), "returned [userdata, userdata]")
    T.eq(ok(8, f, FOREVER), "returned [nil, nil]")
end)

test("level 9: a census frame's key that ends in Button is a child button, not a method", function()
    local f = function() return type(WorldMapFrame.BorderFrame.CloseButton) end
    T.eq(ok(9, f, FOREVER), "returned [table]")
end)

-- fix/l9-idle2 (cont.): animation groups, nine-slice panels, quest info, world map fields, secure drivers, widget metatables
local function frameQuery(label, fn, expected)
    test("frame queries: " .. label, function()
        for _, toc in ipairs({ ERA, FOREVER }) do T.eq(ok(9, fn, toc), "returned [" .. expected .. "]") end
    end)
end
frameQuery("intersection compares the same screen space across scales and moves", function()
    local f = CreateFrame("Frame", nil, UIParent)
    f:SetSize(20, 10); f:SetScale(2); f:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 10, 10)
    local t = UIParent:CreateTexture()
    t:SetSize(5, 5)
    local before = f:Intersects(t)
    t:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 55, 35)
    local hit, reverse = f:Intersects(t), t:Intersects(f)
    t:ClearAllPoints(); t:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 60, 40)
    local edge = f:Intersects(t)
    t:ClearAllPoints(); t:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 55, 41)
    local above = f:Intersects(t)
    t:ClearAllPoints(); t:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 61, 35)
    return W.J(before, hit, reverse, edge, above, f:Intersects(t))
end, "false|true|true|true|false|false")

frameQuery("layout collapse flag is per region and independent of collapsed state", function()
    local f = CreateFrame("Frame", nil, UIParent)
    local t = f:CreateTexture()
    f:SetCollapsesLayout(true)
    local enabled, other, collapsed = f:CollapsesLayout(), t:CollapsesLayout(), f:IsCollapsed()
    t:SetCollapsesLayout(true)
    f:SetCollapsesLayout(false)
    return W.J(enabled, other, collapsed, f:CollapsesLayout(), t:CollapsesLayout())
end, "true|false|false|false|true")

test("frame queries: Forever scripted focus delivers scripts and hooks without moving keyboard focus", function()
    local function focus()
        local f, e = CreateFrame("Frame"), CreateFrame("EditBox")
        local log = {}
        local function add(self, motion) log[#log+1] = tostring(self == f and motion) end
        f:SetScript("OnEnter", add); f:HookScript("OnEnter", add)
        f:SetScript("OnLeave", add)
        e:SetFocus()
        f:FocusEnter(); f:FocusExit(false)
        f:AddForbiddenAspects(Enum.ForbiddenAspect.ScriptedInput)
        local allowed = pcall(f.FocusEnter, f)
        return W.J(table.concat(log, ","), e:HasFocus(), allowed)
    end
    T.eq(ok(9, focus, FOREVER), "returned [true,true,false|true|false]")
    T.eq(ok(9, function() local f = CreateFrame("Frame"); return type(f.FocusEnter), type(f.FocusExit) end, ERA),
        "returned [nil, nil]")
end)

frameQuery("protected layout cannot change in combat", function(ctx)
    local f = CreateFrame("Button", nil, UIParent, "SecureActionButtonTemplate")
    ctx.combat(true)
    local allowed = pcall(f.SetCollapsesLayout, f, true)
    ctx.combat(false)
    return W.J(allowed, f:CollapsesLayout())
end, "false|false")

frameQuery("geometry uses effective scale and includes visible overhang", function()
    local f = CreateFrame("Frame", nil, UIParent)
    local before = f:IsRectValid()
    f:SetScale(2); f:SetSize(30, 10); f:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 4, 8)
    local t = f:CreateTexture()
    t:SetSize(10, 10); t:SetPoint("LEFT", f, "RIGHT")
    local w = select(3, f:GetBoundsRect())
    t:Hide()
    local hidden = select(3, f:GetBoundsRect())
    return W.J(before, f:IsRectValid(), w, hidden, f:GetScaledRect())
end, "false|true|40|30|8|16|60|20")

test("frame queries: Forever resizes to visible child bounds", function()
    local function resize(ctx)
        local f = CreateFrame("Frame", nil, UIParent, "SecureActionButtonTemplate")
        f:SetSize(100, 100)
        f:SetScale(2)
        f:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT")
        local a = CreateFrame("Frame", nil, f)
        a:SetSize(10, 8)
        a:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT")
        local b = CreateFrame("Frame", nil, f)
        b:SetSize(10, 8)
        b:SetScale(2)
        b:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 10, 11)
        ctx.combat(true)
        local allowed, why = pcall(f.ResizeToBoundsRect, f)
        ctx.combat(false)
        f:ResizeToBoundsRect()
        local w, h = f:GetSize()
        b:Hide()
        f:ResizeToBoundsRect()
        return W.J(allowed, tostring(why):find("ResizeToBoundsRect", 1, true) ~= nil, w, h, f:GetSize())
    end
    T.eq(ok(9, resize, FOREVER), "returned [false|true|40|38|10|8]")
end)

frameQuery("text measurement leaves the label intact and cursor offsets count UTF8 characters", function()
    local f = CreateFrame("Frame", nil, UIParent)
    local s = f:CreateFontString()
    s:SetFont("font", 10); s:SetText("abcde"); s:SetWidth(15)
    local e = CreateFrame("EditBox", nil, f)
    e:SetText("à中y"); e:SetCursorPosition(5)
    return W.J(s:GetUnboundedStringWidthForText("|cffff0000à中|r"), s:GetWrappedWidth(), s:GetText(), e:GetUTF8CursorPosition())
end, "10|15|abcde|2")

frameQuery("event enumeration tracks unit registrations and removal", function()
    local a, b = CreateFrame("Frame"), CreateFrame("Frame")
    local function found()
        local x, y = false, false
        for _, f in ipairs({ GetFramesRegisteredForEvent("UNIT_HEALTH") }) do
            x, y = x or f == a, y or f == b
        end
        return W.J(x, y)
    end
    a:RegisterEvent("UNIT_HEALTH"); b:RegisterUnitEvent("UNIT_HEALTH", "player")
    local both = found()
    a:UnregisterEvent("UNIT_HEALTH")
    local one = found()
    b:UnregisterAllEvents()
    return W.J(both, one, found())
end, "true|true|false|true|false|false")

frameQuery("cooldown setters share millisecond times and distinguish modified duration", function()
    local f = CreateFrame("Cooldown", nil, UIParent)
    f:SetCooldown(1.25, 3, 2)
    local a = W.J(f:GetCooldownDuration(), f:GetCooldownDisplayDuration(), f:GetCooldownTimes())
    f:SetCooldownFromExpirationTime(14, 4)
    local b = W.J(f:GetCooldownTimes())
    f:Clear()
    return W.J(a, b, f:GetCooldownTimes())
end, "6000|3000|1250|3000|10000|4000|0|0")

frameQuery("alternate cooldown setters replace stale values", function()
    local f = CreateFrame("Cooldown", nil, UIParent)
    f:SetCooldownUNIX(GetServerTime() - 2, 6)
    local a = W.J(f:GetCooldownTimes() == (GetTime() - 2) * 1000, f:GetCooldownDuration())
    f:SetCooldownDuration(3)
    local b = W.J(f:GetCooldownTimes() == GetTime() * 1000, f:GetCooldownDisplayDuration())
    local d = C_DurationUtil.CreateDuration()
    d:SetTimeFromStart(4, 7, 2)
    f:SetCooldownFromDurationObject(d)
    return W.J(a, b, f:GetCooldownDuration(), f:GetCooldownTimes())
end, "true|6000|true|3000|14000|4000|7000")

test("frame queries: XML animations use the group timeline", function()
    local X = dofile("tests/fake_xml.lua")
    local xml = [[<Ui><Button name="OfflineAnim" virtual="true"><Animations><AnimationGroup parentKey="flash">
        <Alpha parentKey="fade" duration="2" startDelay="1" endDelay="1" order="1"/>
        <Scale duration="1" order="2"/></AnimationGroup></Animations></Button></Ui>]]
    local def = X.items(X.parse(xml), nil, true)[1].def
    T.eq(W.withState(9, function(ctx, st)
        st.frames.addonTemplates.OfflineAnim = def
        local f = CreateFrame("Button", nil, UIParent, "OfflineAnim")
        f.flash:Play()
        ctx.advance(2)
        return W.J(f.flash:GetAnimations() == f.flash.fade, f.flash:GetDuration(), f.flash.fade:GetProgress())
    end, ERA), "returned [true|5|0.5]")
end)

for _, toc in ipairs({ ERA, FOREVER }) do
    test("animation inventory: " .. toc .. " translations retain separate offsets on replay",function()
        T.eq(ok(9,function()
            local g=CreateFrame("Frame"):CreateAnimationGroup()
            local a,b=g:CreateAnimation("Translation"),g:CreateAnimation("Translation")
            a:SetOffset(1,2)
            b:SetOffset(3,4)
            g:Play()
            g:Stop()
            a:SetOffset(-5,6)
            g:Play()
            local x,y=a:GetOffset()
            return W.J(x,y,b:GetOffset())
        end,toc),"returned [-5|6|3|4]")
    end)

    test("animation inventory: " .. toc .. " SetPlaying shares the group clock and cancels stale finishes",function()
        T.eq(ok(9,function(ctx)
            local g=CreateFrame("Frame"):CreateAnimationGroup()
            local a=g:CreateAnimation("Alpha")
            a:SetDuration(4)
            local calls={}
            g:SetScript("OnPlay",function() calls[#calls+1]="play" end)
            g:SetScript("OnStop",function() calls[#calls+1]="stop" end)
            g:SetPlaying(true)
            ctx.advance(1)
            g:SetPlaying(true)
            local start=W.J(g:IsPlaying(),a:IsPlaying(),g:GetElapsed())
            g:Pause()
            ctx.advance(1)
            local paused=W.J(g:IsPaused(),a:IsPaused(),a:IsPlaying())
            g:SetPlaying(true)
            local resumed=W.J(g:GetElapsed(),a:GetProgress())
            g:SetLooping("REPEAT")
            g:Finish()
            g:SetPlaying(false)
            g:SetPlaying(false)
            ctx.advance(5)
            return W.J(start,paused,resumed,g:IsPlaying(),a:IsStopped(),g:IsPendingFinish(),table.concat(calls,","))
        end,toc),"returned [true|true|1|true|true|false|1|0.25|false|true|false|play,play,stop]")
    end)

    test("animation inventory: " .. toc .. " child controls keep separate clocks until group replay",function()
        T.eq(ok(9,function(ctx)
            local g=CreateFrame("Frame"):CreateAnimationGroup()
            local a,b=g:CreateAnimation("Alpha"),g:CreateAnimation("Scale")
            a:SetDuration(4)
            b:SetDuration(4)
            a:SetPlaying(true)
            ctx.advance(1)
            local first=W.J(a:IsPlaying(),a:GetProgress(),b:IsStopped(),g:IsPlaying())
            a:Pause()
            ctx.advance(1)
            local second=W.J(a:IsPaused(),a:GetProgress())
            a:SetPlaying(true)
            ctx.advance(1)
            local third=W.J(a:IsPaused(),a:GetProgress())
            a:SetPlaying(false)
            local stopped=W.J(a:IsStopped(),a:GetProgress())
            g:Play()
            ctx.advance(1)
            a:Stop()
            local last=W.J(a:IsStopped(),b:IsPlaying(),b:GetProgress())
            g:Restart()
            return W.J(first,second,third,stopped,last,a:IsPlaying(),a:GetProgress())
        end,toc),"returned [true|0.25|true|false|true|0.25|false|0.5|true|0|true|true|0.25|true|0]")
    end)

    test("animation inventory: " .. toc .. " stop owned groups and cancel a scheduled finish", function()
        T.eq(ok(9, function(ctx)
            local f = CreateFrame("Frame")
            local g, paused = f:CreateAnimationGroup(), f:CreateAnimationGroup()
            local other = CreateFrame("Frame"):CreateAnimationGroup()
            local stops, finishes = 0, 0
            for _, group in ipairs({ g, paused, other }) do
                group:CreateAnimation("Alpha"):SetDuration(group == other and 3 or 1)
                group:SetScript("OnStop", function() stops = stops + 1 end)
                group:SetScript("OnFinished", function(_, requested) if not requested then finishes = finishes + 1 end end)
                group:Play()
            end
            g:SetLooping("REPEAT"); g:Finish(); paused:Pause()
            f:StopAnimating(); f:StopAnimating()
            ctx.advance(2)
            return W.J(g:IsPlaying(), g:IsPendingFinish(), paused:IsPaused(), other:IsPlaying(), stops, finishes,
                select("#", f:GetAnimationGroups()))
        end, toc), "returned [false|false|false|true|2|0|2]")
    end)

    test("animation inventory: " .. toc .. " removed animations stay detached on replay", function()
        T.eq(ok(9, function(ctx)
            local g = CreateFrame("Frame"):CreateAnimationGroup()
            local a = g:CreateAnimation("Alpha")
            a:SetDuration(3)
            g:CreateAnimation("Scale"):SetDuration(4)
            g:Play()
            g:RemoveAnimations()
            local empty = W.J(g:IsPlaying(), g:GetDuration(), select("#", g:GetAnimations()))
            local b = g:CreateAnimation("Rotation")
            b:SetDuration(2); g:Play()
            ctx.advance(1)
            return W.J(empty, g:GetAnimations() == b, g:GetDuration(), a:GetParent() == nil,
                a:GetRegionParent() == nil, a:IsStopped(), a:GetProgress(), b:GetProgress())
        end, toc), "returned [false|0|0|true|2|true|true|true|0|0.5]")
    end)
end

frameQuery("animation orders, delays, pause and resume share one clock", function(ctx)
    local f = CreateFrame("Frame", nil, UIParent)
    local g = f:CreateAnimationGroup()
    local a, b = g:CreateAnimation("Alpha"), g:CreateAnimation("Scale")
    a:SetStartDelay(1); a:SetDuration(2); a:SetEndDelay(1); a:SetOrder(1)
    b:SetOrder(2); b:SetDuration(4)
    g:Play()
    local delay = a:IsDelaying()
    ctx.advance(2)
    g:Pause(); ctx.advance(1)
    local first = W.J(g:GetDuration(), g:GetProgress(), a:GetProgress(), b:GetProgress())
    g:Resume(); ctx.advance(4)
    local second = W.J(a:GetProgress(), b:GetProgress())
    g:Finish()
    return W.J(f:GetAnimationGroups() == g, a:GetRegionParent() == f, delay, first, second, g:GetProgress())
end, "true|true|true|8|0.25|0.5|0|1|0.5|1")

test("level 9: an animation group keeps whether it plays; level 8 answers a frame", function()
    local f = function()
        local g = UIParent:CreateAnimationGroup()
        local log = {}
        g:SetScript("OnPlay", function() log[#log + 1] = "play" end)
        g:SetScript("OnFinished", function(_, requested) log[#log + 1] = "fin" .. tostring(requested) end)
        local a = tostring(g:IsPlaying())
        g:Play()
        local b = tostring(g:IsPlaying())
        g:Stop()
        local c = tostring(g:IsPlaying())
        g:Play(); g:Pause()
        local d = tostring(g:IsPaused())
        g:Finish()
        return a .. "," .. b .. "," .. c .. "," .. d .. "," .. tostring(g:IsDone()) .. " " .. table.concat(log, ",")
    end
    T.eq(ok(9, f, FOREVER), "returned [false,true,false,true,true play,fintrue,play,finfalse]")
    T.eq(ok(8, function() local g = UIParent:CreateAnimationGroup(); g:Play(); return tostring(g:IsPlaying()) end, FOREVER), "returned [false]")
end)

test("level 9: the XML reader keeps an AnimationGroup and its animations as children only when asked", function()
    local X = dofile("tests/fake_xml.lua")
    local xml = [[<Ui><Button name="B" virtual="true"><Animations><AnimationGroup parentKey="flashAnim"><Alpha parentKey="a1"/><Alpha/></AnimationGroup></Animations></Button></Ui>]]
    local function kids(on)
        local d = X.items(X.parse(xml), nil, on)[1].def
        return d.children
    end
    T.eq(#kids(false), 0)
    T.eq(X.animations, nil, "no module flag: the argument decides")
    local c = kids(true)
    T.eq(#c, 1); T.eq(c[1].type, "AnimationGroup"); T.eq(c[1].parentKey, "flashAnim"); T.eq(#c[1].children, 2); T.eq(c[1].children[1].parentKey, "a1")
end)

test("level 9: Blizzard's ContainerFrameItemButtonTemplate has flashAnim and newitemglowAnim (era)", function()
    local f = function()
        local b = CreateFrame("Button", "CTL9Cont", UIParent, "ContainerFrameItemButtonTemplate")
        local before = tostring(b.flashAnim and b.flashAnim:IsPlaying())
        b.flashAnim:Play()
        return type(b.flashAnim), type(b.newitemglowAnim), before, tostring(b.flashAnim:IsPlaying())
    end
    T.eq(ok(9, f, ERA), "returned [table, table, false, true]")
    local d = ok(8, function() return type(CreateFrame("Button", "CTL9Cont", UIParent, "ContainerFrameItemButtonTemplate").flashAnim) end, ERA)
    T.ok(d ~= "returned [table]", d)
end)

test("level 9: a panel with a layout type makes its nine-slice pieces, so GetRegions is not nil", function()
    local f = function()
        local p = CreateFrame("Frame", nil, UIParent)
        p.layoutType = "TestLayout"
        local n = CreateFrame("Frame", nil, p, "NineSlicePanelTemplate")
        return tostring(select("#", n:GetRegions()) >= 9), type(n.TopLeftCorner), type(n.Center)
    end
    T.eq(ok(9, f, FOREVER), "returned [true, table, table]")
    local g = function() return tostring(CreateFrame("Frame", nil, UIParent, "NineSlicePanelTemplate"):GetRegions() == nil) end
    T.eq(ok(9, g, FOREVER), "returned [true]")
end)

test("level 9: a nine-slice layout CTProbe measured without a Center makes eight pieces (gap W10)", function()
    local f = function(layout)
        return function()
            local p = CreateFrame("Frame", nil, UIParent)
            p.layoutType = layout
            local n = CreateFrame("Frame", nil, p, "NineSlicePanelTemplate")
            return tostring(n:GetNumRegions()), type(n.TopLeftCorner), type(n.Center), tostring(n:GetNumChildren())
        end
    end
    T.eq(ok(9, f("Dialog"), ERA), "returned [8, table, nil, 0]")
    T.eq(ok(9, f("Dialog"), FOREVER), "returned [8, table, nil, 0]")
    T.eq(ok(9, f("TooltipDefaultLayout"), ERA), "returned [9, table, table, 0]")
    -- the same name differs by client: ButtonFrameTemplateNoPortrait has a Center on Forever only
    T.eq(ok(9, f("ButtonFrameTemplateNoPortrait"), ERA), "returned [8, table, nil, 0]")
    T.eq(ok(9, f("ButtonFrameTemplateNoPortrait"), FOREVER), "returned [9, table, table, 0]")
end)

test("level 9: an empty container slot has a quest info table with no quest", function()
    local f = function() local q = C_Container.GetContainerItemQuestInfo(0, 1); return tostring(q.isQuestItem), tostring(q.isActive), tostring(q.questID) end
    T.eq(ok(9, f, ERA), "returned [false, false, nil]")
end)

test("level 9: WorldMapFrame has questLogWidth 333 (forever), overlayFrames and measured canvas scale (gap W22)", function()
    local f = function() return tostring(WorldMapFrame.questLogWidth), type(WorldMapFrame.overlayFrames), string.format("%.3f", WorldMapFrame:GetCanvasScale()) end
    T.eq(ok(9, f, FOREVER), "returned [333, table, 0.696]")
    T.eq(ok(9, f, ERA), "returned [nil, nil, 0.579]") -- measured (gap W22): Era 1.15.9 has neither questLogWidth nor overlayFrames
    local d = ok(8, function() return type(WorldMapFrame.questLogWidth) end, FOREVER)
    T.ok(d ~= "returned [number]", d)
end)

test("#425 level 9: GetNumLanguages and GetLanguageByIndex answer measured defaults (gap M15)", function()
    local f = function() local n = GetNumLanguages(); local l1, id1 = GetLanguageByIndex(1); return n, l1, id1 end
    T.eq(ok(9, f, ERA), "returned [2, Common, 7]")
    T.eq(ok(9, f, FOREVER), "returned [2, Common, 7]")
end)

test("level 9: a secure snippet can call RegisterAttributeDriver on a frame handle", function()
    local f = function()
        local got
        local old = RegisterAttributeDriver
        RegisterAttributeDriver = function(frame, attr, values) got = { frame, attr, values } end
        local a = CreateFrame("Frame", "CTL9Drv", UIParent, "SecureHandlerBaseTemplate")
        a:Execute([[ RegisterAttributeDriver(self, "state-x", "[combat] a; b") ]])
        RegisterAttributeDriver = old
        return tostring(got and got[1] == a), got and got[2], got and got[3]
    end
    T.eq(ok(9, f, FOREVER), "returned [true, state-x, [combat] a; b]")
end)

test("level 9: the restricted environment answers the types CTProbe measured (gap W19)", function()
    local f = function()
        local a = CreateFrame("Frame", nil, UIParent, "SecureHandlerBaseTemplate")
        a:Execute([[ self:SetAttribute("t", type(math) .. "," .. type(string) .. "," .. type(table) .. "," .. type(self) .. "," .. type(owner) .. "," .. type(control)
                .. "," .. type(print) .. "," .. type(GetBindingKey) .. "," .. type(GetActionInfo) .. "," .. type(newtable()) .. "," .. type(error) .. "," .. type(PickupSpell)) ]])
        return a:GetAttribute("t")
    end
    local want = "returned [userdata,userdata,userdata,userdata,userdata,userdata,function,function,function,table,nil,nil]"
    T.eq(ok(9, f, ERA), want)
    T.eq(ok(9, f, FOREVER), want)
end)

test("level 9: a new widget answers the per-type getter defaults CTProbe measured (gap W23)", function()
    local f = function()
        local host = CreateFrame("Frame", nil, UIParent)
        local s, e, c, m, h = CreateFrame("Slider", nil, UIParent), CreateFrame("EditBox", nil, UIParent), CreateFrame("Cooldown", nil, UIParent),
            CreateFrame("MessageFrame", nil, UIParent), CreateFrame("SimpleHTML", nil, UIParent)
        e:SetAutoFocus(false)
        local out = { s:GetOrientation(), e:GetJustifyH(), s:GetValueStep(), tostring(e:IsKeyboardEnabled()), tostring(host:IsKeyboardEnabled()),
            tostring(c:GetDrawSwipe()), c:GetCountdownAbbrevThreshold(), m:GetFadeDuration(), m:GetInsertMode(), tostring(h:GetHyperlinksEnabled()),
            tostring(host:GetHyperlinksEnabled()), tostring(host:CanChangeProtectedState()), tostring(host:IsObjectLoaded()), host:GetHighestFrameLevel(),
            tostring(CreateFrame("Button", nil, UIParent):IsMouseClickEnabled()), tostring(host:IsMouseMotionEnabled()), e:GetInputLanguage() }
        return unpack(out)
    end
    local want = "returned [VERTICAL, LEFT, 0.0010000000474975, true, false, true, 120, 3, BOTTOM, true, false, true, true, 1, true, false, ROMAN]"
    T.eq(ok(9, f, ERA), want)
    T.eq(ok(9, f, FOREVER), want)
end)

test("level 9: a widget type's metatable __index lists every method, so next() sees SetWidth", function()
    local f = function()
        local idx = getmetatable(CreateFrame("Frame")).__index
        return tostring(type(idx) == "table" and rawget(idx, "SetWidth") ~= nil and rawget(idx, "SetPoint") ~= nil)
    end
    T.eq(ok(9, f, FOREVER), "returned [true]")
    T.eq(ok(8, f, FOREVER), "returned [false]")
end)
-- === end of fix/l9-idle2 (cont.) ===
-- === end of fix/l9-idle2 ===
-- === feat/l9-undoc2: more undocumented globals and the GameTooltip widget methods ===
test("level 9: UnitStat answers the base stats of the profile's level, level 8 answers nothing (feat/l9-undoc2)", function()
    local function f()
        local lvl = UnitLevel("player")
        local s1, e1, p1, n1 = UnitStat("player", 1)
        local s3 = UnitStat("player", 3)
        return lvl, s1, e1, p1, n1, s3 > 0, UnitStat("target", 1), UnitStat("player", 9)
    end
    local d = ok(9, f)
    local lvl = tonumber(d:match("returned %[(%d+),"))
    T.eq(d, ("returned [%d, %d, %d, 0, 0, true, 0]"):format(lvl, math.floor(23 + 1.5 * (lvl - 1)), math.floor(23 + 1.5 * (lvl - 1))))
    T.eq(ok(8, function() return UnitStat("player", 1) end), "returned []")
    -- gap U2: Era's UnitDefense answers five for each level above the first, at least 1 (two readings, CTProbe v19: 1 at level 1, 45 at level 10)
    T.eq(ok(9, function() return UnitDefense("player") end), "returned [295, 0]")
    T.eq(ok(9, function() return type(UnitDefense) end, W.FOREVER), "returned [nil]") -- Forever has no UnitDefense
end)

test("level 9: an idle character has no new mail, no ready check, no title, no focus and no meta key (feat/l9-undoc2)", function()
    local function f()
        return HasNewMail(), IsMetaKeyDown(), GetCurrentKeyBoardFocus(), GetReadyCheckStatus("player"), UnitBuff("player", 1), UnitDebuff("player", 1),
            GetActiveTitle and GetActiveTitle(1), GetAvailableTitle and GetAvailableTitle(1), GetQuestLogSelection(), GetNumGuildBankTabs()
    end
    T.eq(ok(9, f), "returned [false, false, nil, nil, nil, nil, nil, nil, 0, 0]")
    T.eq(ok(8, function() return HasNewMail() end), "returned []")
end)

test("level 9: an undocumented action that returns nothing counts as answered (feat/l9-undoc2)", function()
    -- Keep a synthetic fallback so a new character model cannot retire the positive control.
    local install = dofile("tests/fake_typed.lua")
    -- The empty-call report excludes calls from test files. Run all three in the same addon chunk.
    local probe = assert(loadstring([[
        return select("#", CTVoidFixture(1)), select("#", (C_SkillInfo or _G).AbandonSkill(1)), select("#", AcceptTrade())
    ]], "@" .. H.foldPath("tests/fixtures/MockAddon/Actions.lua")))
    for _, client in ipairs(W.BOTH) do
        local _, report = W.final(function(_, st)
            local stub = function() error("fallback not installed") end
            H.stub(_G, "CTVoidFixture", stub)
            install({ generated = { CTVoidFixture = stub }, onDefault = st.onDefault },
                { CTVoidFixture = { { "number", true } } }, nil, nil, { CTVoidFixture = true })
            T.same({ probe() }, { 0, 0, 0 })
        end, client[2])
        local defaults = {}
        for _, entry in ipairs(report.emptyCalls or {}) do
            if entry.defaulted then defaults[entry.name] = true end
        end
        T.eq(defaults.CTVoidFixture, true)
        T.eq(defaults[client[1] == "era" and "AbandonSkill" or "C_SkillInfo.AbandonSkill"], nil)
        T.eq(defaults.AcceptTrade, nil)
    end
end)

test("level 9: EnumerateFrames walks the frames in the order they were made and ends with nil (feat/l9-undoc2)", function()
    local function f()
        local a, b = CreateFrame("Frame"), CreateFrame("Frame")
        local f1, seenA, seenB, n = EnumerateFrames(), false, false, 0
        while f1 do
            n = n + 1
            if f1 == a then seenA = true elseif f1 == b then seenB = true end
            f1 = EnumerateFrames(f1)
        end
        return seenA, seenB, n >= 2, EnumerateFrames(b)
    end
    T.eq(ok(9, f), "returned [true, true, true, nil]")
    T.eq(ok(8, function() return EnumerateFrames() end), "returned []")
end)

test("level 9: undocumented list and string helpers answer tables and compares (feat/l9-undoc2)", function()
    withRealData()
    local function f()
        local parts = strsplittable(",", "a,b,c")
        local limited = strsplittable(",", "a,b,c", 2)
        local t = FillLocalizedClassList({})
        return #GetSpellPowerCost(133), #parts, parts[3], #limited, limited[2], strcmputf8i("ABC", "abc"), strcmputf8i("a", "b"), strcmputf8i("b", "a"),
            type(t), next(GetQuestsCompleted()), #GetCategoryList(), difftime(10, 4)
    end
    T.eq(ok(9, f), "returned [1, 3, c, 2, b,c, 0, -1, 1, table, nil, 0, 6]") -- GetSpellPowerCost(133): the recorded Era cost of Fireball
end)

local TIPSPELL = { mocks = { GetSpellInfo = { args = { 133 }, returns = { "Fireball" } } } }
test("level 9: GameTooltip:SetSpellByID fills the first line with the spell name and GetSpell answers name, id (feat/l9-undoc2)", function()
    local function f()
        GameTooltip:SetOwner(UIParent, "ANCHOR_NONE")
        GameTooltip:SetSpellByID(133)
        local n, id = GameTooltip:GetSpell()
        local line, count, shown = GameTooltip:GetName() and _G[GameTooltip:GetName() .. "TextLeft1"]:GetText(), GameTooltip:NumLines(), GameTooltip:IsShown()
        GameTooltip:SetSpellByID(999999)
        return n, id, line, count, shown, GameTooltip:GetSpell(), GameTooltip:NumLines()
    end
    T.eq(ok(9, f, nil, TIPSPELL), "returned [Fireball, 133, Fireball, 1, true, nil, 0]")
end)

test("tooltip records: Era compares equipped rings and resets unit and item identity", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ equipment = { [11] = { id = 901, name = "Left" }, [12] = { id = 902, name = "Right" } },
            bags = { [0] = { slots = { { id = 903, name = "New", equipLoc = "INVTYPE_FINGER" } } } } })
        local a = CreateFrame("GameTooltip", "CompareA", UIParent, "GameTooltipTemplate")
        local b = CreateFrame("GameTooltip", "CompareB", UIParent, "GameTooltipTemplate")
        local t = GameTooltip
        t:SetBagItem(0, 1)
        local first, second = a:SetCompareItem(b, t)
        local left, right, worn = a:GetItem(), b:GetItem(), a:IsEquippedItem()
        t:AdvanceSecondaryCompareItem()
        a:SetCompareItem(b, t)
        local swapped = a:GetItem()
        t:ResetSecondaryCompareItem()
        a:SetCompareItem(b, t)
        local reset = a:GetItem()
        t:SetUnit("player")
        local unit = t:IsUnit("player")
        a:SetCompareItem(b, t)
        t:ClearLines()
        return first, second, left, right, worn, swapped, reset, unit, t:IsUnit("player"), a:NumLines(), b:NumLines()
    end, ERA), "returned [true, true, Left, Right, true, Right, Left, true, false, 0, 0]")
end)

test("tooltip records: Era resolves attachments, trades, vendor costs and auction listings without stale lines", function()
    T.eq(ok(9, function(ctx)
        local x = { id = 90001, name = "Parcel", tooltip = { "Note" } }
        ctx.character({ mail = { { items = { x } } }, trade = { targetItems = { x } },
            merchant = { items = { { id = 90002, name = "Book", costs = { x } } } } })
        ctx.state({ auctions = { owner = { { itemID = 90003, name = "Ring" } }, sell = { itemID = 90004, name = "Coin" } } })
        local t = GameTooltip
        t:SetInboxItem(1, 1)
        local n = t:NumLines()
        t:SetTradeTargetItem(1)
        local trade = t:GetItem()
        t:SetMerchantItem(1)
        local sale = t:GetItem()
        t:SetMerchantCostItem(1, 1)
        local cost = t:GetItem()
        t:SetAuctionItem("owner", 1)
        local auction = t:GetItem()
        t:SetAuctionSellItem()
        local sell = t:GetItem()
        t:SetInboxItem(1, 2)
        return n, trade, sale, cost, auction, sell, t:NumLines(), t:GetItem() == nil
    end, ERA), "returned [2, Parcel, Book, Parcel, Ring, Coin, 0, true]")
end)

test("tooltip records: copied lines and identity survive source changes on both clients", function()
    for _, c in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ equipment = { [5] = { id = 90005, name = "Vest", tooltip = { "Armor" } } } })
            local t = CreateFrame("GameTooltip", "SnapshotTip", UIParent, "GameTooltipTemplate")
            GameTooltip:SetInventoryItem("player", 5)
            t:CopyTooltip(GameTooltip)
            GameTooltip:AppendText("changed")
            GameTooltip:ClearLines()
            return t:GetItem(), SnapshotTipTextLeft1:GetText(), SnapshotTipTextLeft2:GetText(), GameTooltip:NumLines()
        end, c), "returned [Vest, Vest, Armor, 0]")
    end
end)

test("tooltip records: Forever keeps the atlas on its line and honors empty visibility", function()
    T.eq(ok(9, function()
        local t = GameTooltip
        t:SetAllowShowWithNoLines(false)
        t:Hide()
        t:Show()
        local empty = t:IsShown()
        t:SetAllowShowWithNoLines(true)
        t:Show()
        local allowed = t:IsShown()
        t:SetText("Title")
        t:AddAtlas("groupfinder-icon-friend", { width = 12 })
        return empty, allowed, t.lines[1].atlas, t.lines[1].textureSettings.width
    end, FOREVER), "returned [false, true, groupfinder-icon-friend, 12]")
end)

test("tooltip lookups: duplicate item IDs respect GUID, attachment and child identity", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ equipment = { [1] = { id = 999101, name = "Worn" } },
            bags = { [0] = { slots = { { id = 999101, name = "Held", link = "item:999101:3", tooltip = { "Special" },
                childItem = { id = 999102, name = "Child" } } } } }, mail = { { items = { { id = 999103, name = "Gift" } } } } })
        local t = C_TooltipInfo
        GameTooltip:SetText("Unchanged")
        local id = C_Item.GetItemGUID(ItemLocation:CreateFromBagAndSlot(0, 1))
        local a = t.GetItemByGUID(id)
        a.lines[1].leftText = "edit"
        return t.GetItemByGUID(id).lines[1].leftText, a.id, a.hyperlink, t.GetBagItem(0, 1).lines[2].leftText,
            t.GetBagItemChild(0, 1).id, t.GetInboxItem(1, 1).lines[1].leftText, t.GetBagItem(0, 2) == nil,
            t.GetOwnedItemByID(999101).lines[1].leftText, t.GetItemByID(999101).id, t.GetItemByGUID("broken") == nil,
            GameTooltipTextLeft1:GetText()
    end, FOREVER), "returned [Held, 999101, item:999101:3, Special, 999102, Gift, true, Worn, 999101, true, Unchanged]")
end)

test("tooltip lookups: indexed aura filters, spell definitions and currency sources", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ auras = { player = { { name = "Chill", spellId = 3, harmful = true, instanceID = 11 },
            { name = "Guard", spellId = 4, dispelName = "Magic", instanceID = 12 } } },
            currencies = { list = { { id = 9, name = "Coins", watched = true } } },
            spellbook = { tabs = { { name = "General", spells = { { id = 999911, name = "Strike" } } } } },
            traits = { entries = { [2] = { definitionID = 3 } }, definitions = { [3] = { spellID = 999911 } } } })
        local t = C_TooltipInfo
        return t.GetUnitAura("player", 1, "HARMFUL").id, t.GetUnitBuff("player", 1).lines[1].rightText,
            t.GetUnitDebuff("player", 1).lines[1].leftText, t.GetUnitDebuff("player", 2) == nil,
            t.GetSpellByID(999911).lines[1].leftText, t.GetTraitEntry(2, 1).id, t.GetBackpackToken(1).lines[1].leftText,
            t.GetCurrencyByID(9).type == Enum.TooltipDataType.Currency, t.GetCurrencyToken(1).lines[1].leftText
    end, FOREVER), "returned [3, Magic, Chill, true, Strike, 999911, Coins, true, Coins]")
end)

test("tooltip lookups: journal and profession results use exact source records and clear on replacement", function()
    T.eq(ok(9, function(ctx)
        ctx.state({ transmog = { sources = { [17] = { itemID = 999011, name = "Robe" } }, outfits = { [2] = { name = "Blue" } } },
            mounts = { { mountID = 4, spellID = 9, name = "Horse" } }, petJournal = { pets = { { petID = "Pet-A", name = "Cat" } } },
            auctions = { rows = { { itemKey = { itemID = 999012, itemLevel = 5 }, name = "Cloth" } } } })
        ctx.character({ tradeskill = { recipes = { { recipeID = 12, name = "Sew", item = { id = 999013, name = "Boots" },
            reagents = { { id = 999012, name = "Cloth" } }, qualityItems = { [3] = 999016 }, orderOutputs = { [5] = { itemID = 999017, hyperlink = "item:999017:4" } } } } } })
        local t = C_TooltipInfo
        local m = t.GetMountBySpellID(9)
        ctx.state({ mounts = false })
        return t.GetItemByItemModifiedAppearanceID(17).id, t.GetOutfit(2).lines[1].leftText, m.lines[1].leftText, t.GetMountBySpellID(9) == nil,
            t.GetCompanionPet("Pet-A").lines[1].leftText, t.GetItemKey(999012, 5).lines[1].leftText,
            t.GetRecipeResultItem(12).id, t.GetRecipeReagentItem(12, 1).id, t.GetRecipeResultItemForOrder(12, {}, 3, 1, 3).id,
            t.GetRecipeResultItemForOrder(12, {}, 5, 1, 3).hyperlink, t.GetRecipeReagentItem(12, 2) == nil
    end, FOREVER), "returned [999011, Blue, Horse, true, Cat, Cloth, 999013, 999012, 999016, item:999017:4, true]")
end)

test("tooltip lookups: sparse world, conduit and artifact records never bleed between requests", function()
    T.eq(ok(9, function(ctx)
        ctx.state({ tooltipData = { worldCursor = { name = "Chest", description = "Locked" },
            artifact = { item = { id = 999001, name = "Staff" }, powers = { [2] = { name = "Spark" } } },
            conduits = { [7] = { [3] = { name = "Pulse" } } }, weekly = { [11] = { id = 999002, name = "Award" } } } })
        local t = C_TooltipInfo
        local w = t.GetWorldCursor()
        local a, b, c, d = t.GetArtifactItem(), t.GetArtifactPowerByID(2), t.GetConduit(7, 3), t.GetWeeklyReward(11)
        ctx.state({ tooltipData = false })
        return w.lines[2].leftText, w.type == Enum.TooltipDataType.Object, a.id, b.lines[1].leftText,
            c.lines[1].leftText, d.id, t.GetWorldCursor() == nil, t.GetConduit(7, 3) == nil
    end, FOREVER), "returned [Locked, true, 999001, Spark, Pulse, 999002, true, true]")
end)

test("tooltip lookups: paired comparison returns equipped identities, signed deltas and event arguments", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ equipment = { [16] = { id = 991101, name = "Main", stats = { Strength = 5 } },
                [17] = { id = 991102, name = "Off", stats = { Strength = 3 } } },
            bags = { [0] = { slots = { { id = 991103, name = "New", equipLoc = "INVTYPE_2HWEAPON", stats = { Strength = 10 } } } } } })
        local t, item = C_TooltipComparison, { guid = C_Item.GetItemGUID(ItemLocation:CreateFromBagAndSlot(0, 1)) }
        local event, listener = false, CreateFrame("Frame")
        listener:RegisterEvent("TOOLTIP_SHOW_ITEM_COMPARISON")
        listener:SetScript("OnEvent", function(_, _, arg, tip, anchor) event = arg.guid == item.guid and tip == GameTooltip and anchor == UIParent end)
        t.CompareItem(item, GameTooltip, UIParent)
        local info = t.GetItemComparisonInfo(item)
        local a, b = info.item, info.additionalItems[1]
        return event, info.method == Enum.TooltipComparisonMethod.WithBothHands, C_TooltipInfo.GetItemByGUID(a.guid).id,
            C_TooltipInfo.GetItemByGUID(b.guid).id, t.GetItemComparisonDelta(item, a, b, false)[1], t.GetItemComparisonDelta(item, a, b, true)[1],
            t.GetItemComparisonInfo({ guid = "bad" }) == nil
    end, FOREVER), "returned [true, true, 991101, 991102, +2 Strength, +8 Strength, true]")
end)

test("tooltip sources: Forever item and aura queries are detached and respect instance IDs and filters", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ equipment = { [5] = { id = 991123, name = "Coat", quality = 2, link = "item:991123:88",
            tooltip = { { left = "Armor", right = "21" } } } }, auras = { player = {
            { name = "Chill", harmful = true, instanceID = 22 }, { name = "Ward", spellId = 13, instanceID = 42,
            source = "target", dispelName = "Magic", tooltip = { "Protected" } } } } })
        local c = C_TooltipInfo
        local t = c.GetInventoryItem("player", 5)
        t.lines[2].rightText = "changed"
        local buff = c.GetUnitBuffByAuraInstanceID("player", 42)
        GameTooltip:SetUnitBuffByAuraInstanceID("player", 42)
        local title = GameTooltipTextLeft1:GetText()
        GameTooltip:SetUnitBuffByAuraInstanceID("player", 22)
        local empty = GameTooltip:NumLines()
        GameTooltip:SetUnitDebuffByAuraInstanceID("player", 22)
        return t.type == Enum.TooltipDataType.Item, t.id, t.hyperlink, c.GetInventoryItem("player", 5).lines[2].rightText,
            c.GetInventoryItem("target", 5) == nil, buff.type == Enum.TooltipDataType.UnitAura, buff.lines[1].rightText,
            buff.lines[2].leftText, c.GetUnitBuffByAuraInstanceID("player", 42, "PLAYER") == nil,
            c.GetUnitBuffByAuraInstanceID("player", 22) == nil, title, empty, GameTooltipTextLeft1:GetText()
    end, FOREVER), "returned [true, 991123, item:991123:88, 21, true, true, Magic, Protected, true, true, Ward, 0, Chill]")
end)

test("tooltip sources: Forever trainer rows and party progress follow selection options", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ trainer = { services = { { name = "First", category = "available", description = "Learn it" } } },
            quests = { { id = 91, title = "Visit", partyProgress = { { unit = "player", left = "Mine" }, { unit = "party1", left = "Friend", right = "2/3" } } } } })
        local c = C_TooltipInfo
        local t, q = c.GetTrainerService(1), c.GetQuestPartyProgress(91)
        local group = c.GetQuestPartyProgress(91, true, true)
        return t.lines[1].leftText, t.lines[2].leftText, c.GetTrainerService(2) == nil, q.type == Enum.TooltipDataType.QuestPartyProgress,
            #q.lines, q.lines[1].leftText, #group.lines, group.lines[1].leftText, group.lines[1].rightText, c.GetQuestPartyProgress(90) == nil
    end, FOREVER), "returned [First, Learn it, true, true, 3, Visit, 1, Friend, 2/3, true]")
end)

test("tooltip sources: Era setters replace stale text with the requested character record", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ equipment = { [1] = { id = 991124, name = "Cap" } },
            quests = { { id = 42, title = "Buy", rewards = { { id = 991125, name = "Cape" } }, rewardCurrencies = { { name = "Coins" } } } },
            craft = { recipes = { { name = "Craft", item = { id = 991126, name = "Ink" }, reagents = { { id = 991127, name = "Dust" } } } } },
            player = { forms = { { name = "Cat" } } }, pet = { name = "Wolf", actions = { { name = "Bite" } } },
            currencies = { list = { { id = 99, name = "Marks", watched = true } } },
            trainer = { services = { { name = "Train", category = "available" } } } })
        local tip = GameTooltip
        local function show(method, ...)
            tip:SetText("old")
            tip[method](tip, ...)
            return GameTooltipTextLeft1:GetText()
        end
        local a, b, c = show("SetInventoryItemByID", 991124), show("SetQuestLogItem", "reward", 1, 42), show("SetQuestLogCurrency", "reward", 1, 42)
        local e, f, g = show("SetCraftItem", 1, 1), show("SetShapeshift", 1), show("SetPetAction", 1)
        local h, i, j = show("SetBackpackToken", 1), show("SetCurrencyToken", 1), show("SetCurrencyTokenByID", 99)
        local k = show("SetTrainerService", 1)
        tip:SetQuestLogItem("choice", 1, 42)
        return a, b, c, e, f, g, h, i, j, k, tip:NumLines()
    end, ERA), "returned [Cap, Cape, Coins, Dust, Cat, Bite, Marks, Marks, Marks, Train, 0]")
end)

test("tooltip sources: client load state and shopping tooltip cleanup stay owner specific", function()
    local function f()
        local a, b = CreateFrame("Frame"), CreateFrame("Frame")
        local tip = CreateFrame("GameTooltip", "ShopOwner", UIParent, "GameTooltipTemplate")
        tip.shoppingTooltips, tip.supportsDataRefresh = { a, b }, true
        GameTooltip_OnLoad(tip)
        a:Show(); b:Show(); tip:Show()
        GameTooltip_HideShoppingTooltips(tip)
        GameTooltip_HideShoppingTooltips(GameTooltip)
        return a:IsShown(), b:IsShown(), tip:IsShown(), tip.needsReset == true, tip.updateTooltipTimer or tip.updateTooltip, GameTooltip_UnitColor("player")
    end
    T.eq(ok(9, f, ERA), "returned [false, false, true, true, 0.2, 1, 1, 1]")
    T.eq(ok(9, f, FOREVER), "returned [false, false, true, false, 0.2, 1, 1, 1]")
end)

test("level 9: an empty slot, bag slot, action or aura shows nothing in the tooltip and GetUnit answers nil, nil (feat/l9-undoc2)", function()
    local function f()
        GameTooltip:SetText("old")
        local has = GameTooltip:SetInventoryItem("player", 16)
        local a = GameTooltip:NumLines()
        GameTooltip:SetText("old")
        GameTooltip:SetBagItem(0, 1)
        local b = GameTooltip:NumLines()
        GameTooltip:SetText("old")
        GameTooltip:SetAction(1)
        GameTooltip:SetText("old")
        GameTooltip:SetUnitAura("player", 1)
        GameTooltip:SetUnitBuffByAuraInstanceID("player", 1)
        GameTooltip:SetUnitDebuffByAuraInstanceID("player", 1)
        return has, a, b, GameTooltip:NumLines(), select("#", GameTooltip:GetUnit()), (GameTooltip:GetUnit())
    end
    T.eq(ok(9, f), "returned [nil, 0, 0, 0, 2, nil]") -- gap T2: an empty slot answers nil, nil, 0 on Era 1.15.9 (measured)
    T.eq(ok(9, f, W.FOREVER), "returned [false, 0, 0, 0, 2, nil]") -- and false on Forever 1.60.1
end)

test("level 9: menu tooltip uses the owner's window, runs the callback before Show and ignores another owner", function()
    local function f()
        local owner, other = CreateFrame("Button"), CreateFrame("Button")
        local tip = CreateFrame("GameTooltip", "MenuExTip", UIParent, "GameTooltipTemplate")
        local window = {}
        owner:SetWindow(window)
        tip:Hide()
        local ready
        local n = select("#", MenuUtil.ShowTooltipEx(owner, tip, function(t, ...)
            ready = t == tip and t:GetOwner() == owner and t:GetWindow() == window and t:GetAnchorType() == "ANCHOR_RIGHT"
                and not t:IsShown() and select("#", ...) == 3 and select(2, ...) == nil
            t:AddLine(select(1, ...) .. select(3, ...))
            return true
        end, "My", nil, "Menu"))
        MenuUtil.HideTooltipEx(other, tip)
        local shown, line = tip:IsShown(), MenuExTipTextLeft1:GetText()
        MenuUtil.HideTooltipEx(owner, tip)
        local hidden = not tip:IsShown()
        local success = pcall(MenuUtil.ShowTooltipEx, owner, tip, function() error("initializer failed") end)
        return n, ready, shown, line, hidden, success, tip:IsShown()
    end
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, f, client), "returned [0, true, true, MyMenu, true, false, false]")
    end
end)

test("level 9: menu tooltip fallback follows the client's methods and resolves the appropriate tooltip", function()
    local function f()
        if not MenuUtil.ShowTooltip then return type(MenuUtil.HideTooltip) end
        local owner, other = CreateFrame("Button"), CreateFrame("Button")
        local tip = CreateFrame("GameTooltip", "MenuLegacyTip", UIParent, "GameTooltipTemplate")
        local original = GetAppropriateTooltip
        GetAppropriateTooltip = function() return tip end
        local routed
        MenuUtil.ShowTooltip(owner, function(t, text) routed = t == tip and text == "Menu" end, "Menu")
        MenuUtil.HideTooltip(other)
        local shown = tip:IsShown()
        MenuUtil.HideTooltip(owner)
        GetAppropriateTooltip = original
        return routed, shown, tip:IsShown()
    end
    T.eq(ok(9, f, ERA), "returned [nil]")
    T.eq(ok(9, f, FOREVER), "returned [true, true, false]")
end)

test("level 9: tooltip insertion reserves lines, anchors at the first blank and retains the widest frame", function()
    local function f()
        local t = CreateFrame("GameTooltip", "InsertTip", UIParent, "GameTooltipTemplate")
        t:AddDoubleLine("Item", "Amount")
        local first, second = CreateFrame("Frame"), CreateFrame("Frame")
        first:SetSize(90, 22.8)
        first:SetPoint("CENTER")
        first:Hide()
        second:SetSize(40, 12)
        t:GetLeftLine(2):SetFont("Fonts/FRIZQT__.TTF", 10.6, "")
        if t.SetCustomLineSpacing then t:SetCustomLineSpacing(3) end
        local height = GameTooltip_InsertFrame(t, first, 6)
        local p, region, relative, x, y = first:GetPoint()
        local start = t:NumLines() + 1
        GameTooltip_InsertFrame(t, second)
        local ordered = t.insertedFrames[1] == first and t.insertedFrames[2] == second
        local anchored = first:GetNumPoints() == 1 and p == "TOPLEFT" and relative == p and x == 0
            and region == InsertTipTextLeft2 and region:GetText() == " " and select(2, second:GetPoint()) == t:GetLeftLine(start)
        return height, y, t:NumLines(), (t:GetMinimumWidth()), first:IsShown(), first:GetParent() == t,
            t:GetRightLine(1) == InsertTipTextRight1, ordered, anchored
    end
    T.eq(ok(9, f, ERA), "returned [23.2, 0, 4, 90, true, true, true, true, true]")
    T.eq(ok(9, f, FOREVER), "returned [39, -6, 5, 90, true, true, true, true, true]")
end)

test("level 9: global tooltip insertion uses default spacing and respects zero spacing when available", function()
    local function f()
        local frame, t = CreateFrame("Frame"), GameTooltip
        t:ClearLines()
        t:GetLeftLine(2):SetFont("Fonts/FRIZQT__.TTF", 12, "")
        frame:SetSize(50, 13)
        local first = GameTooltip_InsertFrame(t, frame, 2)
        SharedTooltip_ClearInsertedFrames(t)
        if not t.SetCustomLineSpacing then return first end
        t:SetCustomLineSpacing(0)
        return first, GameTooltip_InsertFrame(t, frame)
    end
    T.eq(ok(9, f, ERA), "returned [12]")
    T.eq(ok(9, f, FOREVER), "returned [26, 24]")
end)

test("level 9: shared tooltip cleanup keeps parents and Classic cleanup detaches inserted frames", function()
    local function f()
        local t = CreateFrame("GameTooltip", nil, UIParent, "GameTooltipTemplate")
        local a, b = CreateFrame("Frame"), CreateFrame("Frame")
        a:SetSize(20, 20)
        b:SetSize(10, 10)
        GameTooltip_InsertFrame(t, a)
        GameTooltip_InsertFrame(t, b)
        SharedTooltip_ClearInsertedFrames(t)
        SharedTooltip_ClearInsertedFrames(t)
        local shared = not a:IsShown() and not b:IsShown() and a:GetParent() == t and b:GetParent() == t and t.insertedFrames == nil
        if not GameTooltip_ClearInsertedFrames then return shared end
        GameTooltip_InsertFrame(t, a)
        GameTooltip_ClearInsertedFrames(t)
        GameTooltip_ClearInsertedFrames(t)
        return shared, not a:IsShown(), a:GetParent() == nil, t.insertedFrames == nil
    end
    T.eq(ok(9, f, ERA), "returned [true, true, true, true]")
    T.eq(ok(9, f, FOREVER), "returned [true]")
end)

test("level 9: map pins apply normalized positions to a sized canvas and translate inset positions", function()
    local function f()
        local m = WorldMapFrame
        local canvas = m:GetCanvas()
        canvas:SetSize(400, 200)
        local pin = m:AcquirePin("BackdropTemplate")
        assert(pin.SetPosition == nil, "plain template acquired map pin methods")
        Mixin(pin, MapCanvasPinMixin)
        pin:SetScale(2)
        pin:SetPosition(.25, .75)
        local anchor, parent, relative, dx, dy = pin:GetPoint()
        local first = anchor == "CENTER" and relative == "TOPLEFT" and parent == canvas and pin:GetParent() == canvas
        pin:SetPosition(nil, nil)
        local cleared = pin:GetNumPoints()
        local inset
        m.mapInsetsByIndex = { [3] = {
            GetGlobalPosition = function(_, x, y) return x / 2, y / 2 end,
            SetLocalPinPosition = function(_, p, x, y) inset = p == pin and x == .5 and y == .8 end,
        } }
        pin:SetPosition(.5, .8, 3)
        local x, y = pin:GetGlobalPosition()
        return first, dx, dy, cleared, inset, x, y, pin:GetPosition()
    end
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, f, client), "returned [true, 50, -75, 0, true, 0.25, 0.4, 0.5, 0.8, 3]")
    end
end)

test("level 9: map pins interpolate scale and alpha with canvas zoom and reapply their anchor", function()
    local function f()
        local m = WorldMapFrame
        m:GetCanvas():SetSize(400, 200)
        m.ScrollContainer.zoomLevels = { { scale = 1 }, { scale = 3 } }
        m.ScrollContainer.currentScale = 2
        local pin = m:AcquirePin("BackdropTemplate")
        Mixin(pin, MapCanvasPinMixin)
        pin:SetPosition(.25, .5)
        pin:SetScalingLimits(1, 1, 3)
        pin:SetAlphaLimits(1, .2, .8)
        pin:OnCanvasScaleChanged()
        local a, b = pin:GetScale(), string.format("%.2f", pin:GetAlpha())
        m:SetGlobalPinScale(2)
        local c, d = pin:GetScale(), select(4, pin:GetPoint())
        pin:SetIgnoreGlobalPinScale(true)
        pin:SetAlphaStyle(AM_PIN_ALPHA_STYLE_VISIBLE_WHEN_ZOOMED_OUT)
        pin:OnCanvasScaleChanged()
        local e, h = pin:GetScale(), pin:IsShown()
        pin:SetScaleStyle(AM_PIN_SCALE_STYLE_VISIBLE_WHEN_ZOOMED_IN)
        pin:SetAlphaLimits(5, 0, 1)
        pin:OnCanvasScaleChanged()
        return a, b, c, d, e, h, pin.startScale, pin:GetAlpha(), pin:IsShown()
    end
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, f, client), "returned [1, 0.50, 2, 50, 1, false, 0.01, 1, true]")
    end
end)

test("level 9: pin release retains ownership through the callback and reuse passes new arguments", function()
    local function f()
        local m = WorldMapFrame
        m:SetMapID(42)
        local pin = m:AcquirePin("BackdropTemplate")
        Mixin(pin, MapCanvasPinMixin)
        local released, acquired
        pin.OnReleased = function(self) released = self:GetMap() == m and not self:IsShown() end
        pin.OnAcquired = function(self, x, y) acquired = self:IsShown() and self:GetMap() == m and x + y end
        m:RemovePin(pin)
        local gone = pin:GetMap() == nil
        local other = m:AcquirePin("BackdropTemplate", 2, 3)
        local provider = {}
        pin:SetDataProvider(provider)
        return released, gone, acquired, pin == other, pin:GetDataProvider() == provider,
            pin.GetOwningMap and pin:GetOwningMap() == m, pin.GetLastDisplayMap and pin:GetLastDisplayMap()
    end
    T.eq(ok(9, f, ERA), "returned [true, true, 5, true, true, nil, nil]")
    T.eq(ok(9, f, FOREVER), "returned [true, true, 5, true, true, true, 42]")
end)

test("level 9: Forever item tooltip callbacks edit, consume and index lines before showing", function()
    local function f(ctx)
        local proc, kind = TooltipDataProcessor, Enum.TooltipDataLineType
        ctx.character({ bags = { [0] = { slots = { [1] = { id = 118, name = "Potion", tooltip = {
            "Skip", { left = "Use", right = "Heal", type = kind.ItemSpellTriggerOnUse } } } } } } })
        local out, stop = {}, true
        local function log(x) out[#out + 1] = x end
        proc.AddTooltipPreCall(Enum.TooltipDataType.Item, function(tip, data)
            log("pre" .. tip:NumLines())
            data.lines[1].leftText = "Edited"
            return stop
        end)
        proc.AddLinePreCall(kind.ItemName, function(_, line) log(line.leftText); line.leftText = "New" end)
        proc.AddLinePreCall(proc.AllTypes, function(_, line) log("any"); return line.leftText == "Skip" end)
        proc.AddLinePreCall(kind.None, function() log("consumed") end)
        proc.AddLinePreCall(kind.ItemSpellTriggerOnUse, function(_, line) line.rightText = "Health" end)
        proc.AddLinePostCall(kind.ItemName, function(_, line) log("name" .. line.lineIndex) end)
        proc.AddLinePostCall(proc.AllTypes, function(tip, line) log(line.lineIndex .. "/" .. tip:NumLines()); return true end)
        proc.AddTooltipPostCall(proc.AllTypes, function(tip) log("post" .. tip:NumLines()) end)
        GameTooltip:Hide()
        local canceled = GameTooltip:SetBagItem(0, 1)
        local shown = GameTooltip:IsShown()
        stop = false
        local found = GameTooltip:SetBagItem(0, 1)
        return canceled, shown, found, GameTooltipTextLeft1:GetText(), GameTooltipTextRight2:GetText(), table.concat(out, "|")
    end
    T.eq(ok(9, f, FOREVER), "returned [false, false, true, New, Health, pre0|pre0|any|Edited|1/1|name1|any|any|2/2|post2]")
end)

test("level 9: Forever refresh replays item lines without stacking or retaining cleared callbacks", function()
    local function f(ctx)
        ctx.character({ equipment = { [7] = { id = 3000, name = "Pants" } } })
        local calls = 0
        TooltipDataProcessor.AddLinePreCall(Enum.TooltipDataLineType.ItemName, function(_, line)
            calls = calls + 1
            line.leftText = line.leftText .. calls
        end)
        GameTooltip:SetInventoryItem("player", 7)
        GameTooltip:RefreshData()
        local text, count = GameTooltipTextLeft1:GetText(), GameTooltip:NumLines()
        GameTooltip:ClearLines()
        GameTooltip:RefreshData()
        return text, count, calls, GameTooltip:NumLines()
    end
    T.eq(ok(9, f, FOREVER), "returned [Pants2, 1, 2, 0]")
end)

test("level 9: a character's gear, bag item and aura show their tooltip lines, name first (gap T3)", function()
    local function f(ctx)
        ctx.character({
            equipment = { [7] = { id = 3000, name = "Journeyman's Pants", quality = 2, tooltip = { "Soulbound", { left = "Legs", right = "Cloth" }, "17 Armor" } } },
            bags = { [0] = { slots = { [2] = { id = 118, name = "Minor Healing Potion", tooltip = { { left = "Use: Restores 88 to 112 health.", color = { 0, 1, 0 } } } } } } },
            auras = { player = { { name = "Power Word: Fortitude", spellId = 1243, dispelName = "Magic", tooltip = { "Increases Stamina by 10." } } } },
        })
        local out = {}
        local function dump(label, tip)
            local parts = {}
            for i = 1, tip:NumLines() do
                local l, r = _G[tip:GetName() .. "TextLeft" .. i], _G[tip:GetName() .. "TextRight" .. i]
                local c = { l:GetTextColor() }
                parts[#parts + 1] = (l:GetText() or "") .. (r:IsShown() and ("/" .. r:GetText()) or "") .. "@" .. ("%.2f,%.2f,%.2f"):format(c[1], c[2], c[3])
            end
            out[#out + 1] = label .. "=" .. table.concat(parts, ";")
        end
        GameTooltip:SetOwner(UIParent, "ANCHOR_NONE")
        local has = GameTooltip:SetInventoryItem("player", 7)
        dump("gear", GameTooltip)
        GameTooltip:SetBagItem(0, 2)
        dump("bag", GameTooltip)
        local a = GameTooltip:SetUnitAura("player", 1)
        dump("aura", GameTooltip)
        GameTooltip:SetUnitBuff("player", 1)
        local buff = GameTooltip:NumLines()
        GameTooltip:SetUnitDebuff("player", 1)
        local debuff = GameTooltip:NumLines()
        GameTooltip:SetInventoryItem("player", 8)
        return tostring(has), tostring(a), buff, debuff, GameTooltip:NumLines(), table.concat(out, " | ")
    end
    local gear = "gear=Journeyman's Pants@0.12,1.00,0.00;Soulbound@1.00,1.00,1.00;Legs/Cloth@1.00,1.00,1.00;17 Armor@1.00,1.00,1.00"
    local bag = "bag=Minor Healing Potion@1.00,1.00,1.00;Use: Restores 88 to 112 health.@0.00,1.00,0.00"
    T.eq(ok(9, f, ERA), "returned [true, nil, 2, 0, 0, " .. gear .. " | " .. bag
        .. " | aura=Power Word: Fortitude@1.00,0.82,0.00;Increases Stamina by 10.@1.00,1.00,1.00]")
    T.eq(ok(9, f, FOREVER), "returned [true, true, 2, 0, 0, " .. gear .. " | " .. bag
        .. " | aura=Power Word: Fortitude/Magic@1.00,0.82,0.00;Increases Stamina by 10.@1.00,1.00,1.00]")
end)

test("level 9: GameTooltip keeps its padding and anchor type, appends to the title and fades out (feat/l9-undoc2)", function()
    local function f()
        local p0 = { GameTooltip:GetPadding() }
        GameTooltip:SetPadding(1, 2, 3, 4)
        local r, b, l, t = GameTooltip:GetPadding()
        local anchor0 = GameTooltip:GetAnchorType()
        GameTooltip:SetAnchorType("ANCHOR_CURSOR", 5, 6)
        local anchor1 = GameTooltip:GetAnchorType()
        GameTooltip:AppendText("x")
        local none = GameTooltip:NumLines()
        GameTooltip:SetText("Title")
        GameTooltip:AppendText(" (rank 2)")
        GameTooltip:AddLine("body")
        GameTooltip:AddTexture("icon")
        local title = _G[GameTooltip:GetName() .. "TextLeft1"]:GetText()
        GameTooltip:FadeOut()
        return #p0, r, b, l, t, anchor0, anchor1, none, title, GameTooltip:IsShown()
    end
    -- gap T1: Era's GetPadding answers two numbers and FadeOut leaves a shown tooltip shown (measured, CTProbe v19)
    T.eq(ok(9, f), "returned [2, 1, 2, nil, nil, ANCHOR_NONE, ANCHOR_CURSOR, 0, Title (rank 2), true]")
    T.eq(ok(9, f, W.FOREVER), "returned [4, 1, 2, 3, 4, ANCHOR_NONE, ANCHOR_CURSOR, 0, Title (rank 2), true]")
end)

test("level 9: SetOwner sets the anchor type of the tooltip (feat/l9-undoc2)", function()
    T.eq(ok(9, function() GameTooltip:SetOwner(UIParent, "ANCHOR_RIGHT"); return GameTooltip:GetAnchorType() end), "returned [ANCHOR_RIGHT]")
end)

test("level 8: the GameTooltip widget methods keep answering as stub widgets (feat/l9-undoc2)", function()
    T.eq(ok(8, function() return type(GameTooltip:GetSpell()), type(GameTooltip:SetInventoryItem("player", 1)) end), "returned [table, table]")
end)
-- === end of feat/l9-undoc2 ===
-- === census frames: fields and nested keys from Blizzard's source (fix/l9-399) === #399
test("fix/l9-399 level 9: SkillsFrame.SkillDetailFrame has the rowPools its OnLoad makes; level 8 has none", function()
    local function f()
        local d = SkillsFrame.SkillDetailFrame
        local n = 0
        for _ in d.rowPools:EnumerateActiveByTemplate("CharacterFrameSidePaneCategoryTemplate") do n = n + 1 end
        return type(d.rowPools), n, d.layoutIndex
    end
    local detail = ok(9, f, FOREVER)
    T.ok(detail:find("table, 0", 1, true), detail)
    T.eq(ok(8, function() return type(SkillsFrame.SkillDetailFrame.rowPools) end, FOREVER), "returned [function]")
end)

test("fix/l9-399 level 9: a parentKey chain of the XML is real frames and regions of their type", function()
    T.eq(ok(9, function()
        local d = SkillsFrame.SkillDetailFrame
        return d.Content:GetObjectType(), d.Title:GetObjectType(), d.Divider:GetObjectType(), d.Description.ScrollBox:GetObjectType()
    end, FOREVER), "returned [Frame, FontString, Texture, Frame]")
end)

test("fix/l9-399: a frame pool collection has CreatePool, HasPool and the by-template calls of Pools.lua", function()
    T.eq(ok(9, function()
        local c = CreateFramePoolCollection()
        c:CreatePool("Frame", UIParent, "BackdropTemplate")
        local n = 0
        for _ in c:EnumerateActiveByTemplate("NoSuchTemplate") do n = n + 1 end
        c:ReleaseAllByTemplate("NoSuchTemplate")
        local f = c:Acquire("BackdropTemplate")
        return n, c:GetNumActive(), type(f)
    end), "returned [0, 1, table]")
end)

test("fix/l9-399 level 9: frame.CloseButton is a key, not a method, and GetChildren leaves out a guessed key", function()
    T.eq(ok(9, function()
        local f = SkillsFrame
        local before = f:GetNumChildren()
        local cb, sb = f.CloseButton, f.SearchBox
        return type(cb), type(sb), f:GetNumChildren() == before
    end, FOREVER), "returned [table, table, true]")
    T.eq(ok(8, function() return type(SkillsFrame.CloseButton) end, FOREVER), "returned [function]")
end)

test("fix/l9-399: SetParent moves a frame in GetChildren", function()
    T.eq(ok(9, function()
        local a, b = CreateFrame("Frame"), CreateFrame("Frame")
        local c = CreateFrame("Frame", nil, a)
        local x = a:GetNumChildren()
        c:SetParent(b)
        return x, a:GetNumChildren(), b:GetNumChildren(), select(1, b:GetChildren()) == c
    end), "returned [1, 0, 1, true]")
end)

test("fix/l9-399 level 9: GetParent of a census frame is its XML parent or the census frame it is named after", function()
    T.eq(ok(9, function() return rawequal(AddonListClearButton:GetParent(), AddonList), rawequal(AddFriendFrame:GetParent(), UIParent) end, FOREVER), "returned [true, true]")
    T.eq(ok(8, function() return ChatFrame2EditBox:GetParent() == nil end, FOREVER), "returned [true]")
end)

test("level 9 (#399, gap W13): GetParent of a census frame the probe read is the parent it had in game, not the name-prefix guess", function()
    local f = function()
        return rawequal(ActionButton1:GetParent(), MainActionBarButtonContainer1), -- the prefix rule would find no frame
            ActionBarActionEventsFrame:GetParent() == nil, -- a root in game
            rawequal(AddonListClearButton:GetParent(), AddonList) -- not in the measured map: the prefix rule still answers
    end
    T.eq(ok(9, f, FOREVER), "returned [true, true, true]")
    T.eq(ok(9, f, ERA), "returned [true, true, true]")
    T.eq(ok(8, function() return ActionButton1:GetParent() == nil end, FOREVER), "returned [true]")
end)

test("level 9 (#399, gap W13): frame-fields.json keeps format 1 and adds parents (a name, or \"\" for none) per client", function()
    local jns = {}
    assert(loadfile("CheckThat/Model/Json.lua"))("CheckThat", jns)
    local fh = assert(io.open("tools/clients/frame-fields.json", "r"))
    local data = jns.Json.Decode(fh:read("*a")); fh:close()
    T.eq(data.format, 1)
    T.eq(data.parents.era.ActionButton10, "MainActionBarButtonContainer10")
    T.eq(data.parents.forever.ActionBarActionEventsFrame, "")
    T.eq(data.parents.forever.ChatFrame2EditBox, "UIParent") -- measured, where the prefix rule said ChatFrame2
    local eraN, forN = 0, 0
    for _ in pairs(data.parents.era) do eraN = eraN + 1 end
    for _ in pairs(data.parents.forever) do forN = forN + 1 end
    T.ok(eraN > 14000, "full Era W13 parents imported: " .. eraN)
    T.ok(forN > 7000, "full Forever W13 parents imported: " .. forN)
end)

test("level 9 (#418, gaps C1 and C2): ConsoleGetAllCommands and GetMacroIcons return the full CTProbe v21 lists", function()
    T.eq(ok(9, function()
        local cmds = ConsoleGetAllCommands()
        local icons, items = GetMacroIcons({}), GetMacroItemIcons({})
        return #cmds >= 1644, #icons, icons[1], #items
    end, ERA), "returned [true, 1106, 132089, 4532]")
    T.eq(ok(9, function()
        local cmds = ConsoleGetAllCommands()
        local icons, items = GetMacroIcons({}), GetMacroItemIcons({})
        return #cmds >= 1876, #icons, icons[1], #items
    end, FOREVER), "returned [true, 2688, 236285, 25038]")
end)

test("fix/l9-399: frame-fields.json keeps format 1, a node is a type or { t, f, c }", function()
    local f = assert(io.open("tools/clients/frame-fields.json", "r"))
    local m = dofile("tests/harness.lua") and nil
    f:close()
    local jns = {}
    assert(loadfile("CheckThat/Model/Json.lua"))("CheckThat", jns)
    local fh = assert(io.open("tools/clients/frame-fields.json", "r"))
    local data = jns.Json.Decode(fh:read("*a")); fh:close()
    T.eq(data.format, 1)
    local node = data.clients.forever.SkillsFrame.c.SkillDetailFrame
    T.eq(type(node), "table")
    T.eq(node.f.rowPools[1], "CreateFramePoolCollection")
    T.eq(node.c.Content.f.spacing, 2)
    T.eq(data.clients.forever.SkillsFrame.c.ScrollBox ~= nil, true)
end)
-- === end of census frame fields ===
-- === Blizzard Lua ports, second batch (feat/l9-blizzlua) ===
-- CooldownFrame_*, SetDesaturation, SetRaidTargetIconTexture, difficulty colors, color and math helpers, drop-down toggling, the deprecated
-- action bar answers and the no-op hook targets. Level 8 keeps the stubs.
helpers("level 9: CooldownFrame_Set starts the cooldown and CooldownFrame_Clear clears it", function()
    local log = {}
    local f = { SetDrawEdge = function(_, e) log[#log + 1] = "edge" .. tostring(e) end, SetCooldown = function(_, s, d) log[#log + 1] = "cd" .. s .. "/" .. d end,
        Clear = function() log[#log + 1] = "clear" end }
    CooldownFrame_Set(f, 5, 10, 1, true)
    CooldownFrame_Set(f, 0, 10, 1)
    CooldownFrame_Clear(f)
    return table.concat(log, ",")
end, "returned [edgetrue,cd5/10,clear,clear]", "returned []")

helpers2("level 9: SetDesaturation and SetRaidTargetIconTexture set the texture", "SetDesaturation", function()
    local got = {}
    local t = { SetDesaturated = function(_, v) got.d = v end, SetTexCoord = function(_, ...) got.c = table.concat({ ... }, ",") end }
    SetDesaturation(t, true)
    SetRaidTargetIconTexture(t, 6)
    return got.d, got.c
end, "returned [true, 0.25,0.5,0.25,0.5]", "returned [nil, nil]")

helpers2("level 9: WrapTextInColorCode, CreateColorFromHexString, Wrap, MergeTable, GetClassAtlas", "WrapTextInColorCode", function()
    local c = CreateColorFromHexString("ff0000ff")
    local t = { a = 1 }
    MergeTable(t, { b = 2 })
    return WrapTextInColorCode("hi", "ffff0000"), c and c.r, c and c.b, c and c.a, Wrap(5, 4), Wrap(0, 4), t.b, GetClassAtlas("MAGE")
end, "returned [|cffff0000hi|r, 0, 1, 1, 1, 4, 2, classicon-MAGE]", "returned [nil, nil, nil, nil, nil, nil, nil]")

helpers2("level 9: SecondsToTimeAbbrev picks the unit and GetMoneyString joins the coins", "SecondsToTimeAbbrev", function()
    local a1, n1 = SecondsToTimeAbbrev(30)
    local a2, n2 = SecondsToTimeAbbrev(7200)
    local money = GetMoneyString(10203) or ""
    return n1, n2, money:find("1|T", 1, true) ~= nil and money:find("2|T", 1, true) ~= nil and money:find("3|T", 1, true) ~= nil, (GetMoneyString(0, false, false, true) or ""):find("0|T", 1, true) ~= nil
end, "returned [30, 2, true, true]", "returned [nil, nil, false, false]")

helpers2("level 9: the difficulty colors follow the level gap", "GetRelativeDifficultyColor", function()
    local imp = GetRelativeDifficultyColor(10, 15)
    local very = GetRelativeDifficultyColor(10, 13)
    local diff = GetRelativeDifficultyColor(10, 10)
    local triv = GetRelativeDifficultyColor(60, 1)
    local c1, c2 = GetQuestDifficultyColor(1), GetCreatureDifficultyColor(1)
    return imp == QuestDifficultyColors.impossible, very == QuestDifficultyColors.verydifficult, diff == QuestDifficultyColors.difficult,
        triv == QuestDifficultyColors.trivial, c1 ~= nil and c2 ~= nil
end, "returned [true, true, true, true, true]", "returned [false, false, false, false, false]")

helpers2("level 9: ToggleDropDownMenu opens a menu and fills its buttons, a second call closes it, CloseDropDownMenus closes it", "ToggleDropDownMenu", function()
    local menu = CreateFrame("Frame")
    menu.initialize = function(_, level) UIDropDownMenu_AddButton({ text = "One", value = 1 }, level) end
    ToggleDropDownMenu(1, nil, menu)
    local open, count = UIDROPDOWNMENU_OPEN_MENU == menu, menu.dropDownButtons and #menu.dropDownButtons[1]
    ToggleDropDownMenu(1, nil, menu)
    local closed = UIDROPDOWNMENU_OPEN_MENU == nil
    ToggleDropDownMenu(1, nil, menu)
    CloseDropDownMenus()
    return open, count, closed, UIDROPDOWNMENU_OPEN_MENU == nil
end, "returned [true, 1, true, true]", "returned [false, nil, true, true]")

helpers2("level 9: an idle character has no action, no weapon enchant and no encounter", "HasAction", function()
    local usable, nomana = IsUsableAction(1)
    return HasAction(1), usable, nomana, GetActionTexture(1), GetActionCount(1), IsActionInRange(1), GetBonusBarOffset(), IsEncounterInProgress()
end, "returned [false, false, false, nil, 0, nil, 0, false]", "returned [nil, nil, nil, nil, nil, nil, nil]")

helpers2("level 9: hook targets and SetItemRef leave chat closed", "SetItemRef", function()
    ContainerFrameItemButton_OnClick({}, "LeftButton")
    SetItemRef("item:6948", "|Hitem:6948|h[Hearthstone]|h", "LeftButton")
    ToggleCharacter("PaperDollFrame")
    local ran
    RunNextFrame(function() ran = true end)
    return ran, ChatEdit_GetActiveWindow(), HandleModifiedItemClick("x"), type(MergeTable)
end, "returned [nil, nil, false, function]", "returned [nil, nil, nil, function]")

test("level 9: GetWeaponEnchantInfo answers false for each slot in forever", function()
    T.eq(ok(9, function() return select("#", GetWeaponEnchantInfo()), (GetWeaponEnchantInfo()) end, FOREVER), "returned [12, false]")
end)
-- === end of Blizzard Lua ports, second batch ===

-- === fix/l9-last: ScrollFrame scroll child, restricted tables, restricted-environment functions, UnitNameUnmodified ===
test("fix/l9-last level 9: a census ScrollFrame answers GetScrollChild with its XML ScrollChild frame, level 8 with nothing", function()
    local function f()
        local c = ItemTextScrollFrame:GetScrollChild()
        return c ~= nil and c:GetName(), c ~= nil and rawequal(c:GetParent(), ItemTextScrollFrame)
    end
    T.eq(ok(9, f, FOREVER), "returned [ItemTextPageScrollChild, true]")
    T.eq(ok(8, function() return ItemTextScrollFrame:GetScrollChild() == nil end, FOREVER), "returned [true]")
    T.eq(ok(9, function()
        local other = CreateFrame("Frame")
        ItemTextScrollFrame:SetScrollChild(other)
        return rawequal(ItemTextScrollFrame:GetScrollChild(), other)
    end, FOREVER), "returned [true]")
end)

test("fix/l9-last: frame-fields.json records the ScrollChild name (s), also for a ScrollFrame nested in another frame", function()
    local jns = {}
    assert(loadfile("CheckThat/Model/Json.lua"))("CheckThat", jns)
    local fh = assert(io.open("tools/clients/frame-fields.json", "r"))
    local data = jns.Json.Decode(fh:read("*a")); fh:close()
    T.eq(data.format, 1)
    T.eq(data.clients.forever.ItemTextScrollFrame.s, "ItemTextPageScrollChild")
    T.eq(data.clients.forever.ItemTextScrollFrame.t, "ScrollFrame")
    T.eq(data.clients.era.QuestLogDetailScrollFrame.s, "QuestLogDetailScrollChildFrame")
end)

test("fix/l9-last: a ScrollBar answers GetTrack and GetThumb from its Track and Thumb keys", function()
    T.eq(ok(9, function()
        local bar = CreateFrame("Frame")
        bar.Track = CreateFrame("Frame"); bar.Track.Thumb = CreateFrame("Frame")
        for k, v in pairs(ScrollBarMixin) do bar[k] = v end
        return rawequal(bar:GetTrack(), bar.Track), rawequal(bar:GetThumb(), bar.Track.Thumb)
    end, FOREVER), "returned [true, true]")
end)


test("fix/l9-last level 9: newtable() makes a restricted table, a userdata outside the environment and a table inside", function()
    T.eq(ok(9, function()
        local f, env = snippet("T = newtable(10, 20, 30); N = type(T); L = #T; S = strmatch('ab1', '%d')")
        return type(env.T), env.N, env.L, env.T[2], env.S, rtable.type(env.T)
    end, FOREVER), "returned [userdata, table, 3, 20, 1, table]")
end)

test("fix/l9-last level 9: restricted tables work with the restricted pairs, ipairs, next, unpack, wipe, insert and rtgsub", function()
    T.eq(ok(9, function()
        local f, env = snippet([[T = newtable("a", "b"); tinsert(T, "c"); local s = ""
            for i, v in ipairs(T) do s = s .. i .. v end
            for k in pairs(newtable(1)) do s = s .. "k" .. k end
            R = s .. select("#", unpack(T)) .. tostring(next(T) == 1)
            C = copytable(T); C[1] = "z"; W = wipe(newtable(1, 2))
            local map = newtable(); map.x = "1"; G = rtgsub("x-y", "%a", map)]])
        return env.R, env.T[1], env.C[1], rtable.next(env.W), env.G, type(env.C)
    end, FOREVER), "returned [1a2b3ck13true, a, z, nil, 1-y, userdata]")
end)

test("fix/l9-last level 9: a Ware-style handle writes into the restricted table it reads back (a table, not the function written)", function()
    T.eq(ok(9, function()
        local f, env = snippet("A = newtable(); A.inner = newtable(1)")
        local inner = env.A.inner
        return type(inner), inner[1]
    end, FOREVER), "returned [userdata, 1]")
end)

-- gap U7 (measured, CTProbe v19): Era 1.15.9 answers nil for the server, Forever 1.60.1 a non-empty realm string
test("fix/l9-last: UnitNameUnmodified answers nil for the server on Era and the realm on Forever at level 9, nil at level 8", function()
    T.eq(ok(9, function() local n, r = UnitNameUnmodified("player"); return n, r end), "returned [Tester, nil]")
    T.eq(ok(9, function() local n, r = UnitNameUnmodified("player"); return n, r end, FOREVER), "returned [Tester, Realm]")
    T.eq(ok(8, function() local n, r = UnitNameUnmodified("player"); return n, r end), "returned [Tester, nil]")
end)
-- === end of fix/l9-last ===
W.finish()
