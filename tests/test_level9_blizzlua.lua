-- Offline level 9: the Blizzard Lua helpers, load on demand, XML and region semantics, census frames of measured kind, typed arrays, error handler, secure handlers, undocumented globals and the ButtonGroup and $parent fixes.
-- Split from the former tests/test_level9.lua by area; the helpers every area shares are in tests/level9_helpers.lua.
local ns, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local Runner, FAKE_MEASURED, withRealData, FX, ERA, FOREVER, at, ok = W.Runner, W.FAKE_MEASURED, W.withRealData, W.FX, W.ERA, W.FOREVER, W.at, W.ok
local both, helpers, handled, HB = W.both, W.helpers, W.handled, W.HB
for _,toc in ipairs({ERA,FOREVER}) do
    test("camera engine: "..toc.." independent movement and elapsed zoom",function()
        local result=ok(9,function(ctx)
            ctx.character({input={zoom=7}})
            SetCVar("cameraZoomSpeed",4)
            SetCVar("cameraPitchMoveSpeed",90)
            MoveViewOutStart(.5)
            MoveViewUpStart(1)
            ctx.advance(.5)
            local first=ctx.character().input
            assert(first.viewOut==.5 and first.viewUp==1 and first.pitch==45)
            MoveViewUpStop()
            MoveViewOutStop()
            MoveViewDownStart(.5)
            MoveViewInStart()
            ctx.advance(1)
            MoveViewInStop()
            MoveViewDownStop()
            ctx.advance(.25)
            local last=ctx.character().input
            assert(not last.viewIn and not last.viewDown and last.pitch==0)
            return first.zoom,GetCameraZoom()
        end,toc)
        T.eq(result,"returned [8, 4]")
    end)
    test("camera engine: "..toc.." speed changes only affect subsequent movement",function()
        local result=ok(9,function(ctx)
            ctx.character({input={zoom=3}})
            SetCVar("cameraZoomSpeed",4)
            SetCVar("cameraDistanceMaxZoomFactor",1)
            MoveViewOutStart()
            ctx.advance(.5)
            C_CVar.SetCVar("cameraZoomSpeed",2)
            ctx.advance(.5)
            MoveViewOutStop()
            local changed=GetCameraZoom()
            CameraZoomOut(50)
            return changed,GetCameraZoom()
        end,toc)
        T.eq(result,"returned [6, 15]")
    end)
    test("camera engine: "..toc.." saved zoom and yaw survive view changes",function()
        local result=ok(9,function(ctx)
            ctx.character({input={zoom=6}})
            CameraZoomIn()
            CameraZoomOut(2)
            FlipCameraYaw(180)
            SaveView(3)
            CameraZoomIn(50)
            assert(GetCameraZoom()==0)
            FlipCameraYaw(90)
            SaveView(1)
            SetView(3)
            assert(tonumber(GetCVar("cameraView"))==3)
            local saved=ctx.character().input
            ResetView(3)
            SetView(1)
            local first=GetCameraZoom()
            SetView(3)
            assert(GetCameraZoom()~=saved.zoom)
            return saved.zoom,saved.yaw,first
        end,toc)
        T.eq(result,"returned [7, 180, 0]")
    end)
    test("camera engine: "..toc.." centers orientation without changing the view slot",function()
        local result=ok(9,function(ctx)
            SetView(3)
            ctx.character({input={zoom=6}})
            FlipCameraYaw(180)
            SetCVar("cameraPitchMoveSpeed",90)
            MoveViewUpStart()
            ctx.advance(.5)
            MoveViewUpStop()
            CenterCamera()
            local input=ctx.character().input
            return input.yaw,input.pitch,GetCameraZoom(),tonumber(GetCVar("cameraView"))
        end,toc)
        T.eq(result,"returned [0, 0, 6, 3]")
    end)
    test("camera engine: "..toc.." gamepad cursor follows automatic and manual changes",function()
        local result=ok(9,function(ctx)
            ctx.character({input={gamepad={enabled=false}}})
            SetGamePadCursorControl(true)
            assert(CanGamePadControlCursor()==false)
            assert(IsGamePadCursorControlEnabled()==false and not CanAutoSetGamePadCursorControl(true))
            ctx.character({input={gamepad={enabled=true,activeDeviceID=7}}})
            SetCVar("GamePadCursorAutoEnable",0)
            assert(CanGamePadControlCursor()==true and not CanAutoSetGamePadCursorControl(true))
            SetGamePadCursorControl(true)
            assert(IsGamePadCursorControlEnabled())
            SetGamePadCursorControl(false)
            SetCVar("GamePadCursorAutoEnable",1)
            assert(CanAutoSetGamePadCursorControl(true))
            SetGamePadCursorControl(true)
            assert(CanAutoSetGamePadCursorControl(false))
            SetGamePadCursorControl(false)
            return IsGamePadCursorControlEnabled(),GetMouseButtonName(1),GetMouseButtonName(3)
        end,toc)
        T.eq(result,"returned [false, LeftButton, MiddleButton]")
    end)
    test("camera engine: "..toc.." gamepad free look follows the requested state",function()
        local result=ok(9,function(ctx)
            ctx.character({input={gamepad={enabled=true}}})
            assert(IsGamePadFreelookEnabled()==false)
            SetGamePadFreeLook(true)
            assert(IsGamePadFreelookEnabled()==true)
            SetGamePadFreeLook(false)
            return IsGamePadFreelookEnabled()
        end,toc)
        T.eq(result,"returned [false]")
    end)
end

test("numeric extensions: Forever classifies nonfinite numbers and remaps without clamping",function()
    local result=ok(9,function()
        for _,v in ipairs({0,-1,1e300}) do
            assert(math.isfinite(v)==true and math.isinf(v)==false and math.isnan(v)==false)
        end
        for _,v in ipairs({math.huge,-math.huge}) do
            assert(math.isfinite(v)==false and math.isinf(v)==true and math.isnan(v)==false)
        end
        local nan=0/0
        assert(math.isfinite(nan)==false and math.isinf(nan)==false and math.isnan(nan)==true)
        return math.remap(5,0,10,20,30),math.remap(15,0,10,20,30),math.remap(2,4,0,1,-1)
    end,FOREVER)
    T.eq(result,"returned [25, 35, 0]")
end)

for _,toc in ipairs({ERA,FOREVER}) do
    test("tutorial engine: completed navigation " .. toc, function()
        local result = ok(9, function()
            ResetTutorials()
            assert(GetNextCompleatedTutorial(2) == nil)
            FlagTutorial(10)
            FlagTutorial(2)
            FlagTutorial(5)
            FlagTutorial(5)
            assert(GetNextCompleatedTutorial(2) == 5)
            assert(GetNextCompleatedTutorial(5) == 10)
            assert(GetNextCompleatedTutorial(10) == nil)
            assert(GetPrevCompleatedTutorial(11) == 10)
            assert(GetPrevCompleatedTutorial(10) == 5)
            assert(GetPrevCompleatedTutorial(5) == 2)
            assert(GetPrevCompleatedTutorial(2) == nil)
            ResetTutorials()
            assert(GetPrevCompleatedTutorial(10) == nil)
            return true
        end, toc)
        T.eq(result, "returned [true]")
    end)
    test("tutorial engine: flags and trigger delivery "..toc,function()
        local result=ok(9,function(ctx)
            local seen={}
            local f=CreateFrame("Frame")
            f:RegisterEvent("TUTORIAL_TRIGGER")
            f:SetScript("OnEvent",function(_,_,id,force)
                assert(force==false)
                seen[#seen+1]=id
                FlagTutorial(id)
            end)
            SetCVar("showTutorials","0")
            assert(GetTutorialsEnabled()==false)
            TriggerTutorial(2)
            assert(not IsTutorialFlagged(2) and #seen==0)
            SetCVar("showTutorials","1")
            assert(GetTutorialsEnabled()==true)
            TriggerTutorial(2)
            assert(IsTutorialFlagged(2) and not IsTutorialFlagged(10))
            TriggerTutorial(2)
            ClearTutorials()
            assert(IsTutorialFlagged(10))
            TriggerTutorial(10)
            ResetTutorials()
            assert(not IsTutorialFlagged(2) and not IsTutorialFlagged(10))
            TriggerTutorial(10)
            return table.concat(seen,",")
        end,toc)
        T.eq(result,"returned [2,10]")
    end)
end

if H.uiSourceDir("forever") then
    test("boost tutorial: bootstrap detects a scenario and requests its addon", function()
        T.finally(H.snapshot())
        local envs = {}
        local st = H.stubClient({client=assert(H.clientSurface("forever", ".")), widgets=true, gameData=true,
            level8=true, level9=true, uiSource=H.uiSourceDir("forever"),
            inspectUISource=function(_, env) envs[#envs+1] = env end})
        T.eq(IsBoostTutorialScenario(), false)
        st.capi.set({scenario={type=assert(LE_SCENARIO_TYPE_BOOST_TUTORIAL)}})
        T.eq(GetCurrentScenarioType(), LE_SCENARIO_TYPE_BOOST_TUTORIAL)
        T.eq(IsBoostTutorialScenario(), true)
        local request = function(name) return name end
        H.stub(_G, "LoadAddOnWithErrorHandling", request)
        for _, env in ipairs(envs) do H.stub(env, "LoadAddOnWithErrorHandling", request) end
        T.eq(BoostTutorial_LoadUI(), "Blizzard_BoostTutorial")
    end)

    test("tutorial frame: navigation skips completed tutorials without a page", function()
        T.finally(H.snapshot())
        H.stubClient({client=assert(H.clientSurface("forever", ".")), widgets=true, gameData=true,
            level8=true, level9=true, uiSource=H.uiSourceDir("forever")})
        ResetTutorials()
        TutorialFrame.id = 18
        FlagTutorial(17)
        FlagTutorial(20)
        TutorialFrame_CheckNextPrevButtons()
        T.eq(TutorialFramePrevButton:IsEnabled(), true)
        T.eq(TutorialFrameNextButton:IsEnabled(), false)
        FlagTutorial(22)
        TutorialFrame_CheckNextPrevButtons()
        T.eq(TutorialFrameNextButton:IsEnabled(), true)
    end)
end

for _,client in ipairs({"era","forever"}) do
    local function check(name,fn)
        if not H.uiSourceDir(client) then return end
        test("help and dialogs: "..client.." "..name,function()
            T.finally(H.snapshot())
            local dir,envs=H.uiSourceDir(client),{}
            local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,
                level8=true,level9=true,clock={start=1},uiSource=dir,inspectUISource=dir and function(_,env) envs[#envs+1]=env end})
            st.onUIFailure=function(path,err) error(path.." "..tostring(err)) end
            fn(st,StaticPopupDialogs,function(key,value)
                H.stub(_G,key,value)
                for _,env in ipairs(envs) do H.stub(env,key,value) end
            end)
        end)
    end
    check("main button interrupts the shared tooltip fade",function()
        local button=Mixin(CreateFrame("Button"),MainHelpPlateButtonMixin)
        button.mainHelpPlateButtonTooltipText="Guide"
        local tip=HelpPlateTooltip
        tip.LingerAndFade:Play()
        button:OnEnter()
        assert(not tip.LingerAndFade:IsPlaying() and tip:IsShown())
        assert(tip.ArrowRight:IsShown() and not tip.ArrowUp:IsShown() and tip.Text:GetText()=="Guide")
        button:OnHide()
        assert(not tip:IsShown())
    end)
    check("rename buttons show the second prompt before changing the name",function(st)
        st.character.set({pet={name="Old",canRename=true}})
        local d=assert(StaticPopup_Show("RENAME_PET"))
        d:GetEditBox():SetText("New")
        d:GetButton1():Click()
        local confirm=assert(StaticPopup_FindVisible("PETRENAMECONFIRM"))
        T.eq(UnitName("pet"),"Old")
        confirm:GetButton1():Click()
        T.eq(UnitName("pet"),"New")
    end)
    check("stable slot charge and battlefield departure use current dialog state",function(st,D,set)
        local amount,paid,left
        local function cost() return 500 end
        local function buy() paid=true end
        set("BuyStableSlot",buy)
        set("GetNextStableSlotCost",cost)
        set("C_StableInfo",{BuyStableSlot=buy,GetNextStableSlotCost=cost})
        set("MoneyFrame_Update",function(_,n) amount=n end)
        D.CONFIRM_BUY_STABLE_SLOT.OnShow({})
        T.eq(amount,500)
        assert(not paid)
        D.CONFIRM_BUY_STABLE_SLOT.OnAccept({})
        assert(paid)
        set("C_PvP",{IsInBrawl=function() return false end,GetPVPActiveRatedMatchDeserterPenalty=function() end})
        set("IsActiveBattlefieldArena",function() return true end)
        set("CONFIRM_LEAVE_ARENA","Leave arena?")
        set("LeaveBattlefield",function() left=true end)
        local b=CreateFrame("Button")
        D.CONFIRM_LEAVE_BATTLEFIELD.OnShow(b)
        T.eq(b:GetText(),"Leave arena?")
        D.CONFIRM_LEAVE_BATTLEFIELD.OnAccept(b)
        assert(left)
    end)
    check("pet name waits for confirmation and clears abandoned input",function(st,D,set)
        st.character.set({pet={name="Old",canRename=true}})
        local key,text,data
        set("StaticPopup_Show",function(k,t,_,v)
            key,text,data=k,t,v
            return setmetatable({},{__newindex=function(_,k,v) if k=="data" then data=v end end})
        end)
        local d=CreateFrame("Frame")
        local box=CreateFrame("EditBox",nil,d)
        d.GetEditBox=function() return box end
        local edit,confirm=D.RENAME_PET,D.PETRENAMECONFIRM
        edit.OnShow(d)
        box:SetText("New")
        edit.OnAccept(d)
        T.eq(key,"PETRENAMECONFIRM")
        T.eq(text,"New")
        T.eq(UnitName("pet"),"Old")
        confirm.OnAccept(d,data)
        T.eq(UnitName("pet"),"New")
        edit.OnHide(d)
        T.eq(box:GetText(),"")
        d:Show()
        box:SetText("Other")
        edit.EditBoxOnEnterPressed(box,{petNumber=7})
        assert(not d:IsShown())
        if client=="forever" then T.same(data,{petNumber=7,newName="Other"}) else T.eq(data,"Other") end
        set("UnitExists",function() return false end)
        d:Show()
        edit.OnUpdate(d,0)
        assert(not d:IsShown())
        d:Show()
        d.data=data
        confirm.OnUpdate(d,0)
        T.eq(d:IsShown(),client=="forever")
    end)
    check("queue countdown, decline delay and response types",function(st,D,set)
        local d=CreateFrame("Frame")
        local cancel=CreateFrame("Button",nil,d)
        cancel:SetText("Decline")
        d.GetButton2=function() return cancel end
        d.GetTextFontString=function() return {text_arg1="Vale"} end
        d.dialogInfo={text="%s %d %s"}
        local id,value
        local function record(i,v) id,value=i,v end
        set("MAX_WORLD_PVP_QUEUES",2)
        set("GetWorldPVPQueueStatus",function(i) return "confirm","Vale",i,61 end)
        set("BattlefieldMgrQueueInviteResponse",record)
        set("BattlefieldMgrEntryInviteResponse",record)
        local entry=D.BFMGR_INVITED_TO_ENTER
        entry.OnShow(d,2)
        T.eq(d.timeleft,61)
        assert(not cancel:IsEnabled())
        T.eq(entry.GetExpirationText(d,nil,61),"Vale 2 "..MINUTES)
        T.eq(entry.GetExpirationText(d,nil,59),"Vale 59 "..SECONDS)
        st.advance(.5)
        assert(cancel:IsEnabled())
        entry.OnAccept(d,2)
        assert(id==2 and value==true)
        entry.OnCancel(d,2)
        T.eq(value,false)
        for _,q in ipairs({D.BFMGR_INVITED_TO_QUEUE,D.BFMGR_INVITED_TO_QUEUE_WARMUP}) do
            q.OnShow(d,1)
            assert(not cancel:IsEnabled())
            st.advance(.5)
            q.OnAccept(d,1)
            assert(id==1 and value==1)
            q.OnCancel(d,1)
            T.eq(value,0)
        end
    end)
    check("UI startup, logout cancellation and browser dispatch",function(st,D,set)
        T.eq((st.frames.templateErrors or {})[1],nil,"UI template startup")
        T.eq(st.installedFrom["StaticPopupDialogs.EXTERNAL_LINK.OnAlt"],"blizzard-ui")
        local help=Mixin(CreateFrame("Frame"),HelpFrameMixin)
        help.SpinnerOverlay=CreateFrame("Frame")
        help:SetInitialLoading(true)
        assert(help:GetInitialLoading() and help.SpinnerOverlay:IsShown())
        help:SetInitialLoading(false)
        assert(not help:GetInitialLoading() and not help.SpinnerOverlay:IsShown())
        local cancelled,quit=0,0
        set("ForceQuit",function() quit=quit+1 end)
        set("CancelLogout",function() cancelled=cancelled+1 end)
        local d=CreateFrame("Frame")
        d.timeleft=3
        D.QUIT.OnHide(d)
        assert(not d:IsShown() and cancelled==1)
        D.QUIT.OnAccept(d)
        D.QUIT.OnHide(d)
        D.CAMP.OnCancel(d)
        D.CAMP.OnAccept(d)
        assert(cancelled==3 and quit==1 and d.timeleft==0)
        local browser={OpenExternalLink=function(self) self.open=true end,CopyExternalLink=function(self) self.copy=true end}
        D.EXTERNAL_LINK.OnAlt(d,{browser=browser})
        assert(browser.copy and not browser.open)
        D.EXTERNAL_LINK.OnAccept(d,{browser=browser})
        assert(browser.open)
    end)
    check("tutorial tile glow, exit callback and reuse",function()
        local tile=Mixin(CreateFrame("Frame"),HelpPlateTileMixin)
        local b=Mixin(CreateFrame("Button",nil,tile),HelpPlateButtonMixin)
        tile.Button,tile.Box,tile.BoxHighlight=b,Mixin(CreateFrame("Frame"),HelpPlateBoxMixin),tile:CreateTexture()
        tile.Box.BG=tile:CreateTexture()
        tile.Box.Textures={tile.Box.BG}
        tile.Box:OnLoad()
        T.eq(select(2,tile.Box.BG:GetVertexColor()),209/255)
        b.HelpIGlow,b.BgGlow,b.Pulse=b:CreateTexture(),b:CreateTexture(),b:CreateAnimationGroup()
        b:SetPoint("CENTER",tile,"CENTER",12,-8)
        b:OnLoad()
        b:OnShow()
        T.eq(b.slideAnimGroup.alphaAnimation:GetDuration(),.5)
        b:ConfigureForTutorial()
        assert(b.forTutorial and b.HelpIGlow:IsShown())
        tile:OnEnter()
        assert(not b.HelpIGlow:IsShown() and not tile.Box.BG:IsShown() and tile.BoxHighlight:IsShown())
        tile:OnLeave()
        assert(tile.Box.BG:IsShown() and not tile.BoxHighlight:IsShown())
        b:OnHide()
        assert(not b.forTutorial)
        local owner
        b:AnimateOut(function(button) owner=button end)
        local slide=b.slideAnimGroup
        T.eq(slide.alphaAnimation:GetDuration(),.3)
        slide:GetScript("OnFinished")(slide)
        assert(owner==b and not slide:GetScript("OnFinished"))
        tile:Reset()
        assert(not tile:IsShown() and not slide:IsPlaying())
    end)
    check("tooltip direction and main button state",function(st,D,set)
        local t=Mixin(CreateFrame("Frame"),HelpPlateTooltipMixin)
        t.Text,t.LingerAndFade=t:CreateFontString(nil, nil, "GameFontNormal"),t:CreateAnimationGroup()
        for _,dir in ipairs({"Up","Down","Left","Right"}) do
            t["Arrow"..dir],t["ArrowGlow"..dir]=t:CreateTexture(),t:CreateTexture()
        end
        set("HelpPlateTooltip",t)
        set("GetAppropriateTopLevelParent",function() return UIParent end)
        local b=Mixin(CreateFrame("Button"),MainHelpPlateButtonMixin)
        b.I=b:CreateTexture()
        b.mainHelpPlateButtonTooltipText="Help"
        t:OnLoad()
        t:Init(b,"Up","UP")
        assert(t.ArrowUp:IsShown() and not t.ArrowRight:IsShown())
        b:OnEnter()
        assert(t.ArrowRight:IsShown() and not t.ArrowGlowUp:IsShown() and t.Text:GetText()=="Help")
        b:OnMouseDown()
        T.eq(select(4,b.I:GetPoint()),1)
        b:OnMouseUp()
        T.eq(select(4,b.I:GetPoint()),0)
        b:OnLeave()
        assert(not t:IsShown())
        if client=="forever" then b:OnShow() assert(not b:IsShown()) end
    end)
end
for _,client in ipairs({"era","forever"}) do
    local function merchant(label,fn)
        test("merchant actions: "..client.." "..label,function()
            T.finally(H.snapshot())
            local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,
                level8=true,level9=true,clock={start=1},uiSource=H.uiSourceDir(client)})
            st.onUIFailure=function(path) error(path) end
            fn(st)
        end)
    end
    merchant("a full bag only makes space when the complete payment succeeds",function(st)
        st.character.set({money=20,bags={[0]={size=1,slots={{id=42,count=2}}}},
            merchant={items={{id=44,price=7,costs={{id=42,count=1}}},{id=45,price=8,costs={{id=42,count=2}}}}}})
        BuyMerchantItem(1)
        T.eq(GetMoney(),20)
        T.eq(C_Item.GetItemCount(42),2)
        BuyMerchantItem(2)
        T.eq(GetMoney(),12)
        T.eq(C_Container.GetContainerItemID(0,1),45)
    end)
    if client=="forever" then
        merchant("junk popup sells only after confirmation",function(st)
            local callback
            H.stub(_G,"StaticPopup_ShowCustomGenericConfirmation",function(data) callback=data.callback end)
            st.character.set({money=5,merchant={},bags={[0]={slots={{id=42,quality=0,sellPrice=3}}}}})
            MerchantFrame_OnSellAllJunkButtonClicked()
            T.eq(GetMoney(),5)
            assert(callback)
            callback()
            T.eq(GetMoney(),8)
            T.eq(GetNumBuybackItems(),1)
        end)
    end
    test("merchant actions: "..client.." cancelled sale and competing token purchases recheck at settlement",function()
        local r=Runner.run({toc=client=="era" and ERA or FOREVER,level=9,delayedServer=true,steps={{hook="t"}}},{hooks={t=function(ctx)
            ctx.character({money=50,merchant={items={{id=44,price=10,costs={{id=42,count=1}}}}},
                bags={[0]={slots={{id=42,count=1,sellPrice=2}}}}})
            C_Container.PickupContainerItem(0,1)
            SellCursorItem()
            ClearCursor()
            BuyMerchantItem(1)
            BuyMerchantItem(1)
            ctx.settle()
            return W.J(GetMoney(),C_Item.GetItemCount(42),C_Item.GetItemCount(44),GetNumBuybackItems())
        end}})
        T.eq(r.steps[#r.steps].detail,"returned [40|0|1|0]")
    end)
    merchant("extended costs are atomic across repeated tokens, currencies and gold",function(st)
        st.character.set({money=100,currencies={list={{id=55,name="Marks",count=5}}},
            bags={[0]={size=4,slots={{id=42,count=3},{id=42,count=2}}}},
            merchant={items={{id=123,price=25,maxStack=10,quantity=2,numAvailable=8,costs={
                {link="item:42",count=1},{id=42,count=1},{currencyName="Marks",count=2}}},
                {id=124,extendedCost=true},{id=125,price=105}}}})
        T.eq(GetMerchantItemMaxStack(1),10)
        T.eq(CanAffordMerchantItem(1),true)
        T.eq(CanAffordMerchantItem(2),nil)
        T.eq(CanAffordMerchantItem(3),false)
        BuyMerchantItem(2)
        BuyMerchantItem(1,6)
        T.eq(GetMoney(),100)
        T.eq(C_Item.GetItemCount(42),5)
        T.eq(C_Item.GetItemCount(124),0)
        BuyMerchantItem(1,4)
        T.eq(GetMoney(),50)
        T.eq(C_Item.GetItemCount(42),1)
        T.eq(C_Item.GetItemCount(123),4)
        T.eq(st.character.state().currencies.list[1].count,1)
        T.eq(CanAffordMerchantItem(1),false)
        BuyMerchantItem(1)
        T.eq(GetMoney(),50)
        T.eq(C_Item.GetItemCount(42),1)
    end)
    merchant("cursor sales and buyback preserve split counts and close cancels a pending purchase",function(st)
        st.character.set({money=20,bags={[0]={slots={{id=42,count=5,sellPrice=3}}}},merchant={items={{id=43,price=7}}}})
        C_Container.SplitContainerItem(0,1,2)
        SellCursorItem()
        T.eq(GetCursorInfo(),nil)
        T.eq(GetMoney(),26)
        T.eq(C_Item.GetItemCount(42),3)
        T.eq(select(4,GetBuybackItemInfo(1)),2)
        BuybackItem(1)
        T.eq(GetMoney(),20)
        T.eq(C_Item.GetItemCount(42),5)
        C_Container.PickupContainerItem(0,1)
        SellCursorItem()
        T.eq(GetNumBuybackItems(),1)
        PickupMerchantItem(1)
        T.eq(GetCursorInfo(),"merchant")
        CloseMerchant()
        T.eq(GetCursorInfo(),nil)
        T.eq(GetMerchantNumItems(),0)
        T.eq(GetNumBuybackItems(),0)
    end)
end
for _,client in ipairs({"era","forever"}) do
    local function loot(name,fn)
        test("popup loot: "..client.." "..name,function()
            T.finally(H.snapshot())
            local dir,envs=H.uiSourceDir(client),{}
            local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,
                level8=true,level9=true,uiSource=dir,inspectUISource=dir and function(_,env) envs[#envs+1]=env end})
            st.onUIFailure=function(path) error(path) end
            fn(st,Enum.LootMethod,function(key,value)
                H.stub(_G,key,value)
                for _,env in ipairs(envs) do H.stub(env,key,value) end
            end)
        end)
    end
    loot("group conversion, raid assignment cleanup and removal",function(st)
        st.character.set({group={members={{name="Lee"},{name="Sam"}}}})
        UnitPopupConvertToRaidButtonMixin:OnClick()
        assert(IsInRaid())
        local c={name="Lee"}
        UnitPopupSetRaidAssistButtonMixin:OnClick(c)
        UnitPopupSetRaidMainTankButtonMixin:OnClick(c)
        assert(UnitIsGroupAssistant("raid2") and GetPartyAssignment("MAINTANK","raid2"))
        assert(GetPartyAssignment("MAINTANK","Lee",true) and not GetPartyAssignment("MAINTANK","Le",true))
        c.unit="raid2"
        UnitPopupSetRaidDemoteButtonMixin:OnClick(c)
        assert(not UnitIsGroupAssistant("raid2") and not GetPartyAssignment("MAINTANK","raid2"))
        UnitPopupSetRaidMainAssistButtonMixin:OnClick(c)
        assert(GetPartyAssignment("MAINASSIST","raid2"))
        UnitPopupSetRaidDemoteButtonMixin:OnClick(c)
        assert(not GetPartyAssignment("MAINASSIST","raid2"))
        UnitPopupSetRaidRemoveButtonMixin:OnClick({name="Sam"})
        T.eq(GetNumGroupMembers(),2)
        UnitPopupConvertToPartyButtonMixin:OnClick()
        assert(IsInGroup() and not IsInRaid())
        assert(UnitPopupUninviteButtonMixin:IsEnabled() and not UnitPopupVoteToKickButtonMixin:IsEnabled())
        UnitPopupPartyLeaveButtonMixin:OnClick()
        assert(not IsInGroup())
    end)
    loot("group choices, master transfer and leadership",function(st,m,set)
        local menu=UnitPopupLootMethodButtonMixin
        assert(not menu:CanShow())
        st.character.set({group={members={{name="June"},{name="Troy"}},lootMethod="Group"}})
        assert(menu:CanShow() and menu:IsEnabled())
        T.eq(menu:GetSelectedLootMixin():GetLootMethod(),m.Group)
        set("LOOT_GROUP_LOOT","Group")
        set("NEWBIE_TOOLTIP_UNIT_GROUP_LOOT","Roll")
        T.eq(menu:GetText(),"Group")
        T.eq(menu:GetTooltipText(),"Roll")
        local entries=menu:GetEntries()
        for i,method in ipairs({m.Freeforall,m.Roundrobin,m.Masterlooter,m.Group,m.Needbeforegreed}) do
            local item=entries[i]
            T.eq(item:GetLootMethod(),method)
            assert(item:CanShow())
            item:OnClick({name="June"})
            assert(item:IsChecked() and menu:GetSelectedLootMixin():GetLootMethod()==method)
            if i==3 then
                T.eq(select(2,C_PartyInfo.GetLootMethod()),1)
                if client=="era" then
                    local promote=UnitPopupLootPromoteButtonMixin
                    assert(not promote:CanShow({unit="party1"}) and not promote:IsEnabled({unit="party1"}))
                    assert(promote:CanShow({unit="party2"}) and promote:IsEnabled({unit="party2"}))
                    promote:OnClick({name="Troy"})
                    T.eq(select(2,C_PartyInfo.GetLootMethod()),2)
                end
            end
        end
        C_PartyInfo.PromoteToLeader("Troy")
        assert(not menu:IsEnabled() and not entries[1]:CanShow())
        st.character.set({group={members={{name="June"}},lootMethods={m.Personal},lootMethod="Personal"}})
        T.eq(menu:CanShow(),client=="era")
        T.eq(entries[1]:CanShow(),client=="era")
        if client=="forever" then
            assert(entries[6]:IsChecked() and not UnitPopupOptOutLootTitleMixin:CanShow())
        end
    end)
    loot("opt out persists per client and threshold uses the quality color",function(st,m,set)
        set("OPT_OUT_LOOT_TITLE","Pass %s")
        set("YES","yes")
        set("NO","no")
        local yes,no,title=UnitPopupOptOutLootEnableMixin,UnitPopupOptOutLootDisableMixin,UnitPopupOptOutLootTitleMixin
        T.eq(GetOptOutOfLoot(),nil)
        T.eq(yes:OnClick(),MenuResponse.Close)
        assert(yes:IsChecked() and not no:IsChecked())
        T.eq(title:GetText(),"Pass yes")
        T.eq(no:OnClick(),MenuResponse.Close)
        assert(no:IsChecked() and not yes:IsChecked())
        T.eq(title:GetText(),"Pass no")
        set("GetLootThreshold",function() return 3 end)
        set("ITEM_QUALITY_COLORS",{[3]={r=1,g=2,b=3,color={r=4,g=5,b=6}}})
        T.same({UnitPopupLootThresholdButtonMixin:GetColor()},client=="era" and {1,2,3} or {4,5,6})
        set("HasLootSpecializations",function() return true end)
        set("C_SpecializationInfo",{GetSpecialization=function() return 2 end})
        T.eq(UnitPopupSelectLootSpecializationButtonMixin:CanShow(),2)
        yes:OnClick() -- next client must start with no recorded choice
    end)
end
for _,client in ipairs({"era","forever"}) do
    test("slice controls: "..client.." cropping, disabled tooltip, bullet height and dialog close",function()
        T.finally(H.snapshot())
        local dir,envs=H.uiSourceDir(client),{}
        local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,
            level8=true,level9=true,uiSource=dir,inspectUISource=dir and function(_,env) envs[#envs+1]=env end})
        st.onUIFailure=function(path) error(path) end
        local function set(k,v)
            H.stub(_G,k,v)
            for _,env in ipairs(envs) do H.stub(env,k,v) end
        end
        set("C_Texture",{GetAtlasInfo=function(name) return {width=name=="Tab-Left" and 30 or 10,height=20} end})
        local b=Mixin(CreateFrame("Button"),ThreeSliceButtonMixin,DisabledTooltipButtonMixin)
        b.Left,b.Right,b.Center=b:CreateTexture(),b:CreateTexture(),b:CreateTexture()
        b.atlasName="Tab"
        b.SetHighlightAtlas=function(self,name) self.highlight=name end
        b:InitButton()
        assert(b.highlight=="Tab-Highlight")
        b:SetSize(50,40)
        b:OnMouseDown()
        assert(b.Left:GetWidth()==15 and b.Right:GetWidth()==10 and b.Center:GetAtlas()=="_Tab-Center-Pressed")
        b:SetWidth(24)
        b:OnMouseUp()
        assert(b.Left:GetWidth()==6 and b.Right:GetWidth()==6)
        b:SetWidth(100)
        local tip=CreateFrame("Frame")
        set("GetAppropriateTooltip",function() return tip end)
        set("GameTooltip_ShowDisabledTooltip",function(t,owner,text,anchor)
            assert(t==tip and owner==b and anchor=="ANCHOR_LEFT")
            t.message=text
        end)
        b:SetDisabledState(true,"Locked","ANCHOR_LEFT")
        b:UpdateButton("PUSHED")
        assert(b.Left:GetWidth()==30 and b.Right:GetAtlas()=="Tab-Right-Disabled")
        DisabledTooltipButtonMixin.OnEnter(b)
        assert(tip.message=="Locked")
        DisabledTooltipButtonMixin.OnLeave(b)
        assert(not tip:IsShown())

        local row=Mixin(CreateFrame("Frame",nil,b),BulletPointWithTextureMixin)
        b.MarkDirty=function(self) self.invalid=true end
        row.Texture,row.Text,row.bulletPointTextureOffset=row:CreateTexture(),row:CreateFontString(nil, nil, "GameFontNormal"),3
        row.Texture:SetHeight(32)
        row.Text:SetHeight(12)
        row.Text.IsRectValid=function() return true end
        row.IsRectValid=row.Text.IsRectValid
        row:OnLoad()
        row:SetContent("Hint")
        assert(b.invalid and row:IsDirty() and row:GetHeight()==32)
        row:OnUpdate()
        assert(not row:IsDirty() and row.Text:GetNumPoints()==2)

        local d=Mixin(CreateFrame("Frame"),BaseNineSliceDialogMixin)
        d.Contents={Title=d:CreateFontString(nil, nil, "GameFontNormal"),Description=d:CreateFontString(nil, nil, "GameFontNormal"),DescriptionDuplicate=d:CreateFontString(nil, nil, "GameFontNormal"),
            ParchmentTop=d:CreateTexture(),ParchmentBottom=d:CreateTexture()}
        d.topYOffset,d.parchmentXOffset,d.parchmentYPaddingTop,d.parchmentYPaddingBottom=0,1,2,3
        d.CenterBackground,d.Underlay,d.showUnderlay=d:CreateTexture(),CreateFrame("Frame"),true
        set("NineSliceUtil",{ApplyUniqueCornersLayout=function() end})
        set("SetupTextureKitsFromRegionInfo",function(_,_,info) assert(info.ParchmentMiddle.useAtlasSize==false) end)
        set("GetAppropriateTopLevelParent",function() return UIParent end)
        local saved
        set("SetCVar",function(key,value) saved=key..value end)
        set("PlaySound",function() end)
        d:SetFrameLevel(6)
        d:OnLoad()
        d:Display("Title","Details","seen")
        d:OnShow()
        assert(d.Contents.Title:GetText()=="TITLE" and d.Contents.DescriptionDuplicate:GetText()=="Details")
        assert(not d.CenterBackground:IsShown() and d.Underlay:GetFrameLevel()==5)
        BaseNineSliceDialog_OnCloseClick(CreateFrame("Button",nil,CreateFrame("Frame",nil,d)))
        assert(saved=="seen1" and not d:IsShown())
    end)
end
for _,client in ipairs({"era","forever"}) do
    local function check(name,fn)
        test("unit indicators: "..client.." "..name,function()
            T.finally(H.snapshot())
            local dir,g=H.uiSourceDir(client)
            local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,
                level8=true,level9=true,clock={start=1},uiSource=dir,inspectUISource=dir and function(_,env) g=env end})
            st.onUIFailure=function(path) error(path) end
            fn(function(key,value)
                H.stub(_G,key,value)
                if g and g~=_G then H.stub(g,key,value) end
            end)
        end)
    end
    check("pet event routing, vehicle visibility, attack pulse and hover",function(set)
        local f=Mixin(CreateFrame("Frame"),PetFrameMixin)
        local attack=f:CreateTexture()
        local p={vehicleHidesPet=true}
        set("PlayerFrame",p)
        set("PetAttackModeTexture",attack)
        set("PetUsesPetFrame",function() return true end)
        set("UnitIsVisible",function() return true end)
        local tip=CreateFrame("Frame")
        tip.UpdateTooltip=function(self,owner) self.owner=owner end
        set("PartyMemberBuffTooltip",tip)
        for _,name in ipairs({"CombatFeedback_OnUpdate","UnitFrame_OnEvent","UnitFrame_OnEnter","UnitFrame_OnLeave"}) do
            set(name,function() end)
        end
        f.unit,f.attackModeCounter,f.attackModeSign="pet",0,-1
        f.UpdateMemberAuras=function(self,info) self.info=info end
        f:UpdateShownState()
        assert(not f:IsShown())
        f.isInEditMode=true
        f:UpdateShownState()
        assert(f:IsShown())
        f:OnEvent("UNIT_AURA","pet",42)
        f:OnEvent("UNIT_AURA","player",99)
        assert(f.info==42)
        attack:Hide()
        f:OnEvent("PET_ATTACK_START")
        f:OnUpdate(.625)
        local _,g,_,a=attack:GetVertexColor()
        assert(attack:IsShown() and f.attackModeSign==1 and g==(client=="era" and 1 or 0) and math.abs(a-105/255)<.001)
        f:OnEvent("PET_ATTACK_STOP")
        assert(not attack:IsShown())
        f:OnEnter()
        assert(tip.owner==f)
        f:OnLeave()
        assert(not tip:IsShown())
    end)
    check("health pulse respects loading, threshold, fade and combat priority",function(set)
        local hp,max,now,disabled,full,dead,flashes=35,100,1,false,false,false,0
        set("UnitHealth",function() return hp end)
        set("UnitHealthMax",function() return max end)
        set("UnitIsGhost",function() return false end)
        set("UnitIsDead",function() return dead end)
        set("MovieFrame",false)
        set("CinematicFrame",false)
        set("GetTime",function() return now end)
        set("FlashClientIcon",function() flashes=flashes+1 end)
        set("GetUIPanel",function(key) return key=="fullscreen" and full end)
        set("GetCVarBool",function(key) return key=="screenEdgeFlash" or disabled end)
        local f=Mixin(CreateFrame("Frame"),LowHealthFrameMixin)
        f:Hide()
        local alpha={SetFromAlpha=function(a,v) a.low=v end,SetToAlpha=function(a,v) a.high=v end}
        f.pulseAnim={AlphaAnim=alpha,Play=function(a) a.on=true end,Stop=function(a) a.on=false end,IsPlaying=function(a) return a.on end}
        f:OnLoad()
        assert(f:IsShown() and alpha.high==1 and alpha.low==.15 and f.fadeStart==3)
        f:OnEvent("VARIABLES_LOADED")
        f:OnEvent("PLAYER_ENTERING_WORLD")
        assert(f:IsEventRegistered("UNIT_HEALTH") and not f:IsEventRegistered("VARIABLES_LOADED"))
        now=3.5
        f:GetScript("OnUpdate")(f)
        assert(alpha.high==.75)
        hp=36
        f:GetScript("OnUpdate")(f)
        assert(not f:IsShown() and not f:GetScript("OnUpdate"))
        max=0
        assert(f:GetHealthPercent()==1)
        full=true
        f:OnEvent("PLAYER_REGEN_DISABLED")
        f:SetInCombat(true)
        assert(flashes==1 and f:IsShown() and alpha.low==.2)
        dead=true
        f:OnEvent("UNIT_HEALTH")
        assert(not f:IsShown())
        dead,full,max,hp,disabled=false,false,100,20,true
        f:OnEvent("PLAYER_REGEN_ENABLED")
        f:OnEvent("CVAR_UPDATE","doNotFlashLowHealthWarning")
        assert(not f:IsEventRegistered("UNIT_HEALTH") and not f:IsShown())
    end)
    check("stance changes drive buttons, cooldowns, grid and visibility",function(set)
        local n,cast,busy,mkb,grids=1,nil,false,true,0
        set("GetNumShapeshiftForms",function() return n end)
        set("GetShapeshiftFormInfo",function(i) return i+10,i==1,false,20+i end)
        set("GetShapeshiftFormCooldown",function() return 2,3,1 end)
        set("CooldownFrame_Set",function(c,start,duration) c.finish=start+duration end)
        set("ActionBarBusy",function() return busy end)
        set("C_ActionBar",{IsPossessBarVisible=function() return false end})
        set("InputUtil",{IsMKBUIEnabled=function() return mkb end})
        set("ActionBarController_GetCurrentActionBarState",function() return 0 end)
        set("LE_ACTIONBAR_STATE_OVERRIDE",2)
        set("CastShapeshiftForm",function(id) cast=id end)
        set("MainMenuBar",CreateFrame("Frame"))
        local f=Mixin(CreateFrame("Frame"),StanceBarMixin)
        f.SetShowGrid=function(self,v) self.grid=v end
        f.UpdateShownButtons=function() end
        f.UpdateGridLayout=function() grids=grids+1 end
        f.IsInDefaultPosition=function() return true end
        f.IsSystemSettingDefault=f.IsInDefaultPosition
        f.BackgroundArtLeft,f.BackgroundArtMiddle,f.BackgroundArtRight=f:CreateTexture(),f:CreateTexture(),f:CreateTexture()
        local b=Mixin(CreateFrame("CheckButton"),StanceButtonMixin)
        b.icon,b.cooldown,b.index=b:CreateTexture(),CreateFrame("Cooldown"),1
        b:SetID(1)
        f.actionButtons={b}
        f:OnLoad()
        assert(f.grid and f.numForms==0)
        f:OnShow()
        assert(f:IsShown() and f.lastSelected==1 and b:GetChecked() and b.spellID==21 and b.cooldown.finish==5)
        assert(b:HasAction()==11)
        if client=="forever" then assert(b:GetActionButtonInfo().isCastable==false) end
        f:OnEvent("UPDATE_SHAPESHIFT_COOLDOWN")
        assert(grids==2)
        f:Select(2)
        assert(cast==2 and f.lastSelected==2)
        n,mkb=4,false
        f:Update()
        if client=="era" then assert(f:IsShown() and f.BackgroundArtMiddle:GetWidth()==74)
        else assert(not f:IsShown()) end
        busy,n=true,0
        f:Show()
        f:Update()
        assert(f:IsShown())
        busy=false
        f:Update()
        assert(not f:IsShown())
    end)
end
do
    for _,client in ipairs({"era","forever"}) do
        local function check(name,fn)
            test("roster dialogs: "..client.." "..name,function()
                T.finally(H.snapshot())
                local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,
                    level8=true,level9=true,clock={start=1},uiSource=H.uiSourceDir(client)})
                st.onUIFailure=function(path) error(path) end
                fn(st,StaticPopupDialogs)
            end)
        end
        check("autocomplete combines flags before filtering and returns independent results",function(st,dialogs)
            st.character.set({social={friends={{name="Ash",connected=true},{name="Aspen",connected=false}},
                bnet={{bnetAccountID=47,accountName="Aster",battleTag="Ast#1234",games={{isOnline=true}}}}},
                group={members={{name="Ash"},{name="Atlas"}}},
                guild={name="Guild",members={{name="ASH",online=true},{name="Alder",online=true}}}})
            local f,p=Enum.AutoCompleteEntryFlag,Enum.AutoCompletePriority
            local both=bit.bor(f.Friend,f.InGuild)
            local function search(name,n,pos,full,inc,exc)
                return dialogs.ADD_FRIEND.autoCompleteSource(name,n,pos,full,inc,exc)
            end
            T.same(search("as",5,2,true,both,0),{{name="Ash",priority=p.Friend,bnetID=0},
                {name="Aspen",priority=p.Friend,bnetID=0}})
            T.same(search("a",5,1,true,f.Online,bit.bor(f.Bnet,f.InGroup)),
                {{name="Alder",priority=p.Guild,bnetID=0}})
            T.eq(#search("Ash",2,3,false,f.Friend,0),0)
            T.eq(#search("Ash",1,0,true,f.Friend,0),1)
            T.eq(#search("Asx",1,2,true,both,0),1)
            T.eq(#search("a",0,1,true,both,0),0)
            T.eq(IsRecognizedName("ASh",both,0),true)
            T.eq(IsRecognizedName("as",both,0),false)
            T.eq(IsRecognizedName("Ash",both,f.InGuild),false)
            T.eq(GetAutoCompletePresenceID("Aster"),47)
            local row=GetAutoCompleteResults("Aster",2,5,1,f.Bnet,0)[1]
            T.eq(row.bnetID,47)
            row.name="changed"
            T.eq(C_AutoComplete.GetAutoCompleteResults("Aster",2,5,true,f.Bnet,0)[1].name,"Aster")
            T.raises(function() C_AutoComplete.GetAutoCompleteResults("a",1,1,1,f.Friend,0) end,"allowFullMatch")
            for _,key in ipairs({"ADD_IGNORE","ADD_GUILDMEMBER","CHANNEL_INVITE"}) do
                T.eq(dialogs[key].autoCompleteSource("At",1,2,true,f.InGroup,0)[1].name,"Atlas")
            end
            st.character.state().social.clubs={{clubId=12,clubType=0,candidates={{memberId=7,name="Scout"}}}}
            local hits=dialogs.INVITE_COMMUNITY_MEMBER.autoCompleteSource("Sc",5,2,true,12)
            T.eq(hits[1].name,"Scout")
            st.character.set({social={bnet={{bnetAccountID=21,accountName="Élo",online=true},
                {bnetAccountID=18,accountName="Éli",online=true}}}})
            T.eq(search("Élox",2,3,true,f.Online,0)[1].name,"Élo")
            T.eq(search("Él",1,2,true,f.Online,0)[1].bnetID,18)
        end)
        check("roster edit saves on enter and clears the reused field",function(st,dialogs)
            st.character.set({guild={name="Gather",motd="Old",canEditMOTD=true},social={bnet={{bnetAccountID=7,customName="Old",friendLevel=3}}}})
            local era=client=="era"
            local key=era and "SET_GUILDMOTD" or "SET_CUSTOM_TITLE_FRIEND_NAME"
            local d=StaticPopup_Show(key,nil,nil,{bnetIDAccount=7})
            local box=d:GetEditBox()
            T.eq(box:GetText(),"Old")
            box:SetText("New")
            box:GetScript("OnEnterPressed")(box)
            T.eq(d:IsShown(),false)
            T.eq(box:GetText(),"")
            if era then T.eq(C_GuildInfo.GetMOTD(),"New")
            else
                T.eq(C_BattleNet.GetCustomTitleFriendName(7),"New")
                dialogs.CONFIRM_BLOCK_FRIEND.OnAccept(nil,7)
                T.eq(BNIsBlocked(7),true)
            end
        end)
        check("invite decisions consume only the requested confirmation",function(st,dialogs)
            st.character.set({group={members={{name="Scout"}},confirmations={{id=22,name="Guest",guid="G"},{id=25,name="Ally",guid="A"}}}})
            local info=dialogs.GROUP_INVITE_CONFIRMATION
            info.OnCancel(nil,25)
            T.eq(GetNextPendingInviteConfirmation(),22)
            T.eq(GetInviteConfirmationInfo(25),nil)
            info.OnAccept(nil,22)
            T.eq(GetNextPendingInviteConfirmation(),nil)
            T.eq(GetInviteConfirmationInfo(22),nil)
        end)
        check("pending group confirmations advance on hide and avoid duplicate dialogs",function(st)
            local k="GROUP_INVITE_CONFIRMATION"
            st.character.set({group={members={{name="Scout"}},confirmations={
                {id=1,name="Guest",guid="G",confirmationType=LE_INVITE_CONFIRMATION_REQUEST,willConvertToRaid=true},
                {id=2,name="Other",guid="O",confirmationType=LE_INVITE_CONFIRMATION_SUGGEST,referredByName="Scout",referredByGuid="S"}}}})
            UpdateInviteConfirmationDialogs()
            local first=StaticPopup_FindVisible(k)
            T.ok(first and first.data==1)
            T.ok(first:GetText():find("Guest",1,true))
            T.ok(first:GetText():find(LFG_LIST_CONVERT_TO_RAID_WARNING,1,true))
            UpdateInviteConfirmationDialogs()
            T.eq(StaticPopup_FindVisible(k),first)
            first:GetButton2():Click()
            local second=StaticPopup_FindVisible(k)
            T.ok(second and second.data==2)
            T.ok(second:GetText():find("Other",1,true))
            second:GetButton2():Click()
            T.eq(StaticPopup_FindVisible(k),nil)
            T.eq(GetNextPendingInviteConfirmation(),nil)
        end)
        if client=="forever" then
            check("quick join requires a relationship and opt-in",function(st)
                local function invite(id)
                    return {id=id,name="Scout",guid="S",isQuickJoin=true,confirmationType=LE_INVITE_CONFIRMATION_REQUEST}
                end
                local k="GROUP_INVITE_CONFIRMATION"
                st.character.set({social={friends={{name="Scout",guid="S"}}},
                    group={members={{name="Friend"}},confirmations={invite(3)}}})
                SetCVar("autoAcceptQuickJoinRequests",1)
                UpdateInviteConfirmationDialogs()
                T.eq(GetNextPendingInviteConfirmation(),nil)
                T.eq(StaticPopup_FindVisible(k),nil)
                st.character.set({group={members={{name="Friend"}},confirmations={invite(4)}}})
                SetCVar("autoAcceptQuickJoinRequests",0)
                UpdateInviteConfirmationDialogs()
                T.eq(StaticPopup_FindVisible(k).data,4)
                StaticPopup_FindVisible(k):GetButton2():Click()
                st.character.set({social={friends={}},group={members={{name="Friend"}},confirmations={invite(5)}}})
                SetCVar("autoAcceptQuickJoinRequests",1)
                UpdateInviteConfirmationDialogs()
                T.eq(StaticPopup_FindVisible(k).data,5)
            end)
        end
        check("invite tooltip retries missing details and clears on leave",function(st,dialogs)
            local info=dialogs.GROUP_INVITE_CONFIRMATION
            local d,region={},CreateFrame("Frame")
            if client=="forever" then
                info.OnHyperlinkEnter(d,"item:1","ignore",region)
                T.eq(d.linkRegion,nil)
            end
            info.OnHyperlinkEnter(d,"player:Guest","Guest",region)
            T.eq(d.linkRegion,region)
            T.eq(d.nextUpdateTime,GetTime()+.5)
            st.advance(.2)
            info.OnUpdate(d,.2)
            T.eq(d.nextUpdateTime,GetTime()+.3)
            info.OnHyperlinkLeave(d)
            T.eq(d.nextUpdateTime,nil)
            T.eq(d.linkRegion,nil)
            T.eq(GameTooltip:IsShown(),false)
        end)
        check("community removal requires the correct confirmation",function(st,dialogs)
            local info=dialogs.CONFIRM_DESTROY_COMMUNITY
            local club={clubId=12,name="Circle",clubType=Enum.ClubType.Character}
            local d=StaticPopup_Show("CONFIRM_DESTROY_COMMUNITY",nil,nil,club)
            local button=d:GetButton1()
            T.eq(button:IsEnabled(),false)
            if client=="era" then
                local box=d:GetEditBox()
                box:SetText("wrong")
                info.EditBoxOnTextChanged(box,club)
                info.EditBoxOnEnterPressed(box,club)
                T.ok(d:IsShown() and not button:IsEnabled())
                box:SetText(DELETE_ITEM_CONFIRM_STRING:lower())
                info.EditBoxOnTextChanged(box,club)
                T.ok(button:IsEnabled())
            else
                T.eq(info.requiresConfirmation,true)
                T.eq(info.confirmationString,COMMUNITIES_DELETE_CONFIRM_STRING)
            end
            d:Hide()
        end)
    end
end
do
    local function tutorial(name,fn)
        test("bag tutorials: "..name,function()
            T.finally(H.snapshot())
            local st=H.stubClient({client=assert(H.clientSurface("forever",".")),widgets=true,gameData=true,
                level8=true,level9=true,clock={start=1},uiSource=H.uiSourceDir("forever")})
            st.onUIFailure=function(path) error(path) end
            fn(st)
        end)
    end
    tutorial("profession acquired, dismissed and acknowledged",function(st)
        st.variablesLoaded()
        local learned,queued,finished,tip=false
        H.stub(_G,"GetProfessions",function() if learned then return 3 end end)
        H.stub(TutorialManager,"Queue",function(_,key) queued=key end)
        H.stub(TutorialManager,"Finished",function(_,key) finished=key end)
        H.stub(_G,"MicroButtonPulse",function() end)
        H.stub(_G,"ProfessionMicroButton",CreateFrame("Button"))
        H.stub(_G,"PrimaryProfession1SpellButtonBottom",CreateFrame("Button"))
        H.stub(_G,"ProfessionsBookFrame",nil)
        H.stub(HelpTip,"Show",function(_,parent,info,button) tip={info,button} end)
        H.stub(HelpTip,"HideAllSystem",function() tip=nil end)
        local w=Class_FirstProfessionWatcher:new()
        local t=Class_FirstProfessionTutorial:new()
        T.ok(H.emptyBody(w.OnBegin) and H.emptyBody(t.OnInitialize))
        w:SKILL_LINES_CHANGED()
        T.eq(queued,nil)
        learned=true
        w:SKILL_LINES_CHANGED()
        T.eq(queued,t:Name())
        T.ok(t:CanBegin())
        t:Begin()
        T.eq(tip[1].system,"First Time Profession")
        T.eq(tip[2],ProfessionMicroButton)
        H.stub(_G,"ProfessionsBookFrame",{IsVisible=function() return true end})
        EventRegistry:TriggerEvent("ProfessionsBookFrame.Show")
        T.eq(tip[2],PrimaryProfession1SpellButtonBottom)
        learned=false
        t:SKILL_LINES_CHANGED()
        T.eq(finished,t:Name())
        t:Complete()
        learned=true
        T.ok(t:CanBegin())
        t:Begin()
        tip[1].onAcknowledgeCallback()
        t:Complete()
        T.eq(tip,nil)
        T.eq(t:CanBegin(),false)
    end)
    tutorial("inventory watcher stops once both gear examples were shown",function()
        local queued,stopped
        H.stub(TutorialManager,"Queue",function(_,key) queued=key end)
        H.stub(TutorialManager,"StopWatcher",function(_,key,remove) stopped={key,remove} end)
        SetCVar("professionToolSlotsExampleShown",0)
        SetCVar("professionAccessorySlotsExampleShown",1)
        local w=Class_ProfessionInventoryWatcher:new()
        T.ok(H.emptyBody(w.OnBegin))
        w:Begin()
        w:StartWatching()
        w:BAG_UPDATE_DELAYED()
        T.eq(queued,Class_ProfessionGearCheckingService.name)
        SetCVar("professionToolSlotsExampleShown",1)
        w:SKILL_LINES_CHANGED()
        T.same(stopped,{w:Name(),true})
        w:Interrupt()
        T.eq(w.IsActive,false)
    end)
    if H.uiSourceDir("forever") then
        tutorial("profession watchers source: service queues the first item and finishes",function(st)
            T.eq(st.installedFrom["Class_ProfessionGearCheckingService.__instanceDict.OnBegin"],"blizzard-ui")
            local service=Class_ProfessionGearCheckingService:new()
            local item=service:STRUCT_ItemContainer("item:1",21,2,3,true)
            T.same(item,{ItemLink="item:1",CharacterSlot=21,Container=2,ContainerSlot=3,IsTool=true})
            local trace={}
            H.stub(service,"GetProfessionGear",function() return {item} end)
            H.stub(TutorialManager,"Queue",function(_,key,data) trace[#trace+1]={key,data} end)
            H.stub(TutorialManager,"Finished",function(_,key) trace[#trace+1]=key end)
            SetCVar("professionToolSlotsExampleShown",0)
            SetCVar("professionAccessorySlotsExampleShown",1)
            T.ok(service:CanBegin())
            service:OnBegin()
            T.same(trace,{{Class_EquipProfessionGear.name,item},service:Name()})
            SetCVar("professionToolSlotsExampleShown",1)
            T.eq(service:CanBegin(),false)
        end)
        tutorial("profession watchers source: equipment checks the example for its gear type",function(st)
            T.eq(st.installedFrom["Class_EquipProfessionGear.__instanceDict.CheckAlreadyShown"],"blizzard-ui")
            local gear=Class_EquipProfessionGear:new()
            local finished
            H.stub(TutorialManager,"Finished",function(_,key) finished=key end)
            SetCVar("professionToolSlotsExampleShown",0)
            SetCVar("professionAccessorySlotsExampleShown",1)
            gear.data={IsTool=true}
            T.eq(gear:CheckAlreadyShown(),false)
            T.eq(finished,nil)
            gear.data.IsTool=false
            T.eq(gear:CheckAlreadyShown(),true)
            T.eq(finished,gear:Name())
        end)
    end
    tutorial("leave runs before transition and unknown states deactivate",function()
        local m=CreateFromMixins(TutorialStateMachineMixin)
        local trace={}
        function m:Enter(x)
            T.eq(self:GetActiveStateName(),nil)
            trace[#trace+1]=x
        end
        function m:Leave()
            T.eq(self:GetActiveStateName(),nil)
            trace[#trace+1]="end"
        end
        m:AddState("one","Enter","Leave")
        m:BeginState("one",1)
        T.eq(m:GetActiveStateName(),"one")
        m:BeginState("one",2)
        m:BeginState("missing")
        T.eq(m:GetActiveStateName(),nil)
        T.same(trace,{1,"end",2,"end"})
    end)
    tutorial("generated help phases preserve overrides and completion bits",function(st)
        local m=CreateFromMixins(HelpTipStateMachineBasedTutorialMixin)
        local trace={}
        H.stub(_G,"HelpTip",{
            Show=function(_,parent,info,region) trace[#trace+1]=parent..info.text..region end,
            Hide=function(_,parent,text) trace[#trace+1]=parent..text end,
            HideAllSystem=function(_,system) trace[#trace+1]=system end,
            IsShowingAnyInSystem=function(_,system) return system=="Hints" end,
        })
        function m:StartPhase_B() trace[#trace+1]="override" end
        function m:StopPhase_B() trace[#trace+1]="stop" end
        m:Init({A={parent="p",text="a",relativeRegion="r"}},"Hints",{"A","B"},"A","closedInfoFrames",7)
        SetCVarBitfield("closedInfoFrames",7,false)
        m:BeginInitialState()
        m:CheckComplete()
        T.eq(m:GetActiveStateName(),"A")
        m:BeginState("B")
        m:AcknowledgeTutorial()
        st.cvarsLoaded=false
        T.eq(m:IsComplete(),false)
        st.variablesLoaded()
        T.eq(m:IsComplete(),true)
        T.eq(m:GetActiveStateName(),nil)
        T.same(trace,{"par","pa","override","Hints","stop"})
    end)
    tutorial("bag changes, item lock and completion advance the waiting tutorial",function(st)
        st.variablesLoaded()
        local shown,open={},false
        H.stub(_G,"HelpTip",{Show=function(_,parent,info,anchor) shown[#shown+1]={info.text,anchor} end,
            HideAllSystem=function() end})
        H.stub(_G,"IsAnyStandardHeldBagOpen",function() return open end)
        H.stub(_G,"ContainerFrameUtil_GetItemButtonAndContainer",function(b,s) return b.."/"..s end)
        local function new(flag)
            local t=CreateFromMixins(BagTutorialBaseMixin)
            t:Init({OpenBagsInfo={text="open"},ItemInfo={text="use"}},"Bags","closedInfoFrames",flag)
            function t:IsValidItem(link) return link=="item:5512" end
            t:BeginInitialState()
            return t
        end
        local a,b=new(9),new(10)
        T.eq(BagTutorialQueue.GetQueueFront(),a)
        T.eq(b:GetActiveStateName(),nil)
        st.character.set({bags={[0]={size=3,slots={{id=1,link="item:1"},{id=5512,link="item:5512"}}}}})
        a:OnBagUpdate()
        a:OnBagUpdate()
        T.eq(a:GetActiveStateName(),"TellPlayerToOpenBags")
        T.eq(#shown,1)
        open=true
        EventRegistry:TriggerEvent("ContainerFrame.OpenBag")
        T.same(shown[2],{"use","0/2"})
        open=false
        EventRegistry:TriggerEvent("ContainerFrame.CloseAllBags")
        T.eq(a:GetActiveStateName(),"TellPlayerToOpenBags")
        open=true
        EventRegistry:TriggerEvent("ContainerFrame.OpenBag")
        T.same(shown[4],{"use","0/2"})
        EventRegistry:TriggerEvent("ITEM_LOCKED",0,1)
        T.eq(a:GetActiveStateName(),"PointAtItem")
        EventRegistry:TriggerEvent("ITEM_LOCKED",0,2)
        T.eq(a:GetActiveStateName(),"ListenForBagUpdate")
        T.eq(#BagTutorialQueue.queue,2)
        function a:IsComplete() return true end
        EventRegistry:TriggerEvent("BAG_CONTAINER_UPDATE")
        T.eq(BagTutorialQueue.GetQueueFront(),b)
        T.eq(a:GetActiveStateName(),nil)
        T.eq(b:GetActiveStateName(),"ListenForBagUpdate")
        T.eq(a:IsTutorialFlagSet(),true)
        b:AcknowledgeTutorial()
        T.eq(BagTutorialQueue.GetQueueFront(),nil)
    end)
end
do
    for _,client in ipairs({"era","forever"}) do
        local function check(name,fn)
            test("map vignettes: "..client.." "..name,function()
                T.finally(H.snapshot())
                local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,
                    level8=true,level9=true,clock={start=1},uiSource=H.uiSourceDir(client)})
                st.onUIFailure=function(path) error(path) end
                fn(st)
            end)
        end
        check("show starts one update per frame and hide stops the ticker",function(st)
            local map={}
            function map:AddDataProviderEvent(name) self.event=name end
            function map:RemoveDataProviderEvent(name) if name==self.event then self.event=nil end end
            local count=0
            local d=CreateFromMixins(VignetteDataProviderMixin)
            function d:GetMap() return map end
            function d:UpdatePinPositions() count=count+1 end
            d:OnShow()
            local ticker=d.ticker
            T.eq(map.event,"VIGNETTES_UPDATED")
            st.advance(.1)
            T.eq(count,1)
            d:OnHide()
            T.eq(ticker:IsCancelled(),true)
            T.eq(d.ticker,nil)
            T.eq(map.event,nil)
            st.advance(.1)
            T.eq(count,1)
        end)
        check("refresh reuses pins and removes the correct duplicate",function()
            local map={removed={},callbacks={}}
            function map:GetMapID() return 9 end
            function map:RegisterCallback(k,fn) self.callbacks[k]=fn end
            function map:UnregisterCallback(k) self.callbacks[k]=nil end
            function map:SetPinTemplateType(k,v) self[k]=v end
            function map:GetNumActivePinsByTemplate() return 3 end
            function map:AcquirePin(template,id,info,index)
                local pin={template=template,id=id,index=index}
                function pin:IsUnique() return info.isUnique end
                function pin:GetVignetteID() return info.vignetteID end
                function pin:GetVignetteGUID() return id end
                function pin:UpdatePosition(best) self.best=best end
                function pin:UpdateFogOfWar(row) self.fog=row.inFogOfWar end
                function pin:UpdateSupertrackedHighlight() self.highlighted=true end
                function pin:Remove() map.removed[id]=true end
                return pin
            end
            function map:RemovePin(pin) pin:Remove() end
            function map:RemoveAllPinsByTemplate(k) self.removed[k]=true end
            local ids={"a","b","c"}
            local fog=false
            H.stub(_G,"C_VignetteInfo",{
                GetVignettes=function() return ids end,
                GetVignetteInfo=function(id) return {vignetteID=42,isUnique=true,onWorldMap=id~="c",
                    mapPin=id=="b",type=1,inFogOfWar=fog} end,
                FindBestUniqueVignette=function(list) return #list end,
            })
            local flags=0
            H.stub(C_Map,"GetMapInfo",function() return {flags=flags} end)
            local d=CreateFromMixins(VignetteDataProviderMixin)
            d:OnAdded(map)
            d:OnEvent("VIGNETTES_UPDATED")
            local a,b=d.vignetteGuidsToPins.a,d.vignetteGuidsToPins.b
            T.eq(d.vignetteGuidsToPins.c,nil)
            d:UpdatePinPositions()
            T.eq(a.best,false)
            T.eq(b.best,true)
            ids,fog={"b"},true
            d:OnMapChanged()
            T.eq(d.vignetteGuidsToPins.b,b)
            T.eq(b.fog,true)
            T.eq(map.removed.a,true)
            T.same(d.uniqueVignettesGUIDs[42],{"b"})
            T.eq(d.uniqueVignettesPins[42][1],b)
            if client=="forever" then
                T.eq(b.template,"VignettePinPOIButtonTemplate")
                T.eq(b.index,4)
                T.eq(b.highlighted,true)
                map.callbacks.SetBounty(d,7,2,1)
                d:SetBounty(8,2,3)
                T.same({d:GetBountyInfo()},{7,2,1})
                flags=Enum.UIMapFlag.HideVignettes
                d:RefreshAllData()
                T.eq(map.removed.VignettePinPOIButtonTemplate,true)
                T.eq(map.removed.VignettePinTemplate,true)
                d:OnRemoved(map)
                T.same(map.callbacks,{})
            else
                T.eq(b.template,"VignettePinTemplate")
                ids={}
                d:RefreshAllData()
                T.eq(map.removed.b,true)
                d:OnRemoved(map)
                T.eq(d:GetMap(),nil)
            end
            T.same(d.uniqueVignettesGUIDs,{})
            T.same(d.uniqueVignettesPins,{})
        end)
        if client=="era" then
            check("unique visibility and fog on release",function()
                local p=Mixin(CreateFrame("Frame"),VignettePinMixin)
                p.Texture,p.HighlightTexture=p:CreateTexture(),p:CreateTexture()
                p.ShowAnim=p:CreateAnimationGroup()
                function p:GetMap() return {GetMapID=function() return 9 end,GetNumActivePinsByTemplate=function() return 1 end} end
                function p:UseFrameLevelType(k,n) self.index=n end
                function p:SetPosition(x,y) self.x,self.y=x,y end
                H.stub(_G,"C_VignetteInfo",{GetVignettePosition=function() return CreateVector2D(.5,.25) end})
                H.stub(Enum,"VignetteType",{Normal=0,PvpBounty=1})
                p:OnAcquired("a",{name="Rare",isUnique=true,atlasName="icon",type=1,inFogOfWar=true,rewardQuestID=0})
                T.eq(p:IsShown(),false)
                T.eq(p:GetRewardQuestID(),0)
                T.eq(p.Texture:GetAlpha(),140/255)
                T.eq(p.index,1)
                p:UpdatePosition(true)
                T.eq(p:IsShown(),true)
                T.eq(p.y,.25)
                p:OnReleased()
                T.eq(p.ShowAnim:IsPlaying(),false)
            end)
        end
    end
end
do
    local function target(name,fn)
        test("target controls: forever "..name,function()
            T.finally(H.snapshot())
            local st=H.stubClient({client=assert(H.clientSurface("forever",".")),widgets=true,gameData=true,
                level8=true,level9=true,clock={start=1},uiSource=H.uiSourceDir("forever")})
            st.onUIFailure=function(path) error(path) end
            fn(GamepadTargetLogic,st)
        end)
    end
    target("marker order skips occupied slots without wrapping",function(_,st)
        st.character.set({target={name="Current",guid="T"},focus={name="Other",guid="F",dead=true,hostile=true},
            markers={target=2,focus=3,player=1}})
        T.eq(GetNextAvailableRaidTargetMarkerIndex(1),4)
        T.eq(GetNextAvailableRaidTargetMarkerIndex(3,true),0)
        T.eq(GetNextAvailableRaidTargetMarkerIndex(3,true,true),8)
        T.eq(GetNextFriendlyRaidTargetMarkerIndex(),3)
        T.eq(GetNextHostileRaidTargetMarkerIndex(),nil)
        SetRaidTarget("target",8)
        T.eq(GetNextFriendlyRaidTargetMarkerIndex(),nil)
        SetRaidTarget("focus",7)
        T.eq(GetNextHostileRaidTargetMarkerIndex(),7)
        T.eq(GetNextAvailableRaidTargetMarkerIndex(8,true),6)
        RemoveRaidTargets()
        T.eq(GetNextFriendlyRaidTargetMarkerIndex(),1)
        T.eq(GetNextHostileRaidTargetMarkerIndex(),8)
    end)
    target("filter changes, cancellation and explicit selection suppress duplicate tabs",function(m,st)
        local calls={}
        local f=Enum.GamepadTargetingFilters
        SetCVar("GamepadTabFriendlyTargetAction",1)
        SetCVar("GamepadTabHostileTargetAction",0)
        SetCVar("cameraZoomSpeed",4)
        m:Init()
        T.eq(m.zoomSpeed,4)
        H.stub(_G,"TargetNearestFriend",function(prev) calls[#calls+1]=prev end)
        m:BeginTargeting(f.Friendly)
        m:BeginTargeting(f.Friendly)
        T.eq(m.activeTargetFilter,f.Friendly)
        m:EndTargeting()
        T.same(calls,{false})
        m:BeginTargeting(f.Friendly)
        m:OnTargetModifierCancelled()
        T.eq(m.activeTargetFilter,nil)
        st.character.set({focus={name="Focus",guid="F"}})
        m:BeginTargeting(f.Friendly)
        TargetUnit("focus")
        m:EndTargeting()
        T.same(calls,{false})
        m:BeginTargeting(f.Hostile)
        m:BeginTargeting(f.Friendly)
        m:ConsumeModifier()
        m:EndTargeting()
        T.same(calls,{false})
        T.eq(C_GamepadTargeting.Disable(),false)
    end)
    target("camera release and soft targets follow modifier state",function(m)
        local calls={}
        for _,key in ipairs({"FlipCameraYaw","CameraZoomIn","CameraZoomOut","TargetUnit"}) do
            H.stub(_G,key,function(value) calls[#calls+1]={key,value} end)
        end
        m:FlipCamera(true)
        m:FlipCamera(false)
        m:UnflipCamera()
        m.zoomSpeed=4
        m:ZoomCamera(0,-.5)
        m:UpdateCameraZoom(.5)
        m:ZoomCamera(0,.25)
        m:UpdateCameraZoom(2)
        H.stub(_G,"UnitExists",function(u) return u=="softenemy" end)
        H.stub(C_Spell,"IsSpellHarmful",function(id) return id==5 end)
        m:OnAbilityUsed("party1",nil,nil,5)
        m:OnAbilityUsed("player",nil,nil,1)
        m:OnAbilityUsed("player",nil,nil,5)
        T.same(calls,{{"FlipCameraYaw",180},{"FlipCameraYaw",180},{"CameraZoomOut",1},{"CameraZoomIn",2},{"TargetUnit","softenemy"}})
        H.stub(_G,"UnitExists",function() return true end)
        H.stub(_G,"UnitAffectingCombat",function() return true end)
        H.stub(_G,"UnitCanAttack",function() return true end)
        m:OnCombatEnter()
        T.eq(GetCVar("SoftTargetInteract"),"0")
        H.stub(_G,"UnitAffectingCombat",function() return false end)
        m:OnCombatExit()
        T.eq(GetCVar("SoftTargetInteract"),"1")
    end)
    target("releasing a buried group restores the remaining key owner",function()
        local manager=GamepadSharedUtility.InputBindingManager
        local function add(name)
            local group=GamepadMode.CreateBindingGroup(name)
            group:AddFunctionBinding("PAD1",function() end,nil,function() group.lost=(group.lost or 0)+1 end)
            GamepadMode.ActivateBindingGroup(group)
            return group
        end
        local a=add("A")
        local first=manager.activeBindings.PAD1
        local b=add("B")
        T.eq(a.lost,1)
        local c=add("C")
        T.eq(b.lost,1)
        local last=manager.activeBindings.PAD1
        GamepadMode.DeactivateBindingGroup(b)
        T.eq(manager.activeBindings.PAD1,last)
        GamepadMode.DeactivateBindingGroup(c)
        T.eq(manager.activeBindings.PAD1,first)
        T.eq(first.isActive,true)
        T.eq(c.lost,1)
        manager:ClearBindings()
        T.eq(manager:PeekName(),nil)
        T.eq(GamepadMode.IsBindingGroupActive(a),false)
    end)
    target("temporary overrides clear independently from the saved value",function()
        SetCVar("SoftTargetInteract",2)
        SetCVar("SoftTargetEnemy",0)
        C_CVar.SetTempCVar("softtargetinteract",0)
        C_CVar.SetTempCVar("SoftTargetEnemy",1)
        T.eq(C_CVar.GetCVarBool("SoftTargetInteract"),false)
        C_CVar.RemoveTempCVar("SOFTTARGETINTERACT")
        T.eq(GetCVar("SoftTargetInteract"),"2")
        C_CVar.RemoveTempCVar("SoftTargetInteract")
        T.eq(GetCVar("SoftTargetInteract"),"2")
        T.eq(GetCVar("SoftTargetEnemy"),"1")
        C_CVar.SetTempCVar("SoftTargetInteract",0)
        C_CVar.SetTempCVar("SoftTargetInteract",nil)
        T.eq(GetCVar("SoftTargetInteract"),"2")
    end)
    target("core binding groups yield to sticky overlays and resume",function(m)
        local manager=GamepadSharedUtility.InputBindingManager
        local seen={}
        manager:BindToCoreBindingActive(function(value) seen[#seen+1]=value end)
        local group=m.hudModifierBindings
        T.eq(group.treatBindsAsCore,true)
        group.axes[GAMEPAD_STICK_RIGHT](0,.125)
        T.eq(m.zoomMagnitude,.125)
        local modal=GamepadMode.CreateBindingGroup("Modal")
        GamepadMode.ActivateBindingGroup(modal,true)
        GamepadMode.ActivateBindingGroup(group)
        T.eq(manager:PeekName(),modal.name)
        T.eq(manager:IsOnlyCoreBindingSetActive(),false)
        m:OnTargetModifierChanged(nil,GamepadTargetingState.FRIENDLY)
        T.eq(m.activeTargetFilter,nil)
        GamepadMode.DeactivateBindingGroup(modal)
        T.eq(manager:PeekName(),group.name)
        T.same(seen,{false,true})
        m:OnTargetModifierChanged(nil,GamepadTargetingState.FRIENDLY)
        T.eq(m.activeTargetFilter,Enum.GamepadTargetingFilters.Friendly)
        m:OnTargetModifierCancelled()
    end)
end
for _,client in ipairs({"era","forever"}) do
    local function tooltip(name,fn)
        test("tooltip controls: "..client.." "..name,function()
            T.finally(H.snapshot())
            local g,dir=_G,H.uiSourceDir(client)
            local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,
                level8=true,level9=true,clock={start=1},uiSource=dir,inspectUISource=dir and function(_,env) g=env end})
            st.onUIFailure=function(path) error(path) end
            local t=CreateFrame("GameTooltip","ControlTip",UIParent,"GameTooltipTemplate")
            t:SetOwner(UIParent,"ANCHOR_NONE")
            fn(t,g)
        end)
    end
    tooltip("status bars add lines and reset text on reuse",function(t)
        GameTooltip_ShowStatusBar(t,1,10,3,"Gold")
        local pool=t.statusBarPool
        local row=pool:GetNextActive()
        T.eq(row.Text:GetText(),"Gold")
        T.eq(row:GetValue(),3)
        T.eq(t:GetMinimumWidth(),140)
        GameTooltip_AddStatusBar(t,1,10,9,"Silver")
        T.eq(pool:GetNumActive(),2)
        GameTooltip_ShowStatusBar(t,2,8,4)
        T.eq(pool:GetNumActive(),1)
        T.eq(pool:GetNextActive().Text:GetText(),"")
        if client=="forever" then GameTooltip_ClearAllStatusBars(t) else GameTooltip_ClearStatusBars(t) end
        T.eq(pool:GetNumActive(),0)
        GameTooltip_ShowProgressBar(t,0,40,8,"Rank")
        T.eq(t.progressBarPool:GetNextActive().Bar:GetValue(),8)
    end)
    tooltip("padding follows item and footer visibility",function(t)
        local f=CreateFrame("Frame",nil,t)
        t.ItemTooltip=f
        t.BottomFontString=t:CreateFontString(nil, nil, "GameFontNormal")
        t:SetWidth(120)
        f:SetSize(130,44)
        GameTooltip_SetBottomText(t,"More",GREEN_FONT_COLOR)
        t.BottomFontString:SetSize(150,16)
        H.stub(f,"GetSize",function() return 130,45 end)
        T.eq(t.BottomFontString:GetText(),"More")
        GameTooltip_CalculatePadding(t)
        local w,h=t:GetPadding()
        T.eq(w,50)
        T.eq(h,73)
        t.BottomFontString:Hide()
        f:Hide()
        GameTooltip_CalculatePadding(t)
        w,h=t:GetPadding()
        T.eq(w,0)
        T.eq(h,0)
    end)
    tooltip("money ranges and anchors preserve line order",function(t)
        GameTooltip_SetBasicTooltip(t,"Price",3,7,true)
        T.eq(t:GetLeftLine(1):GetText(),"Price")
        local anchor,_,_,x,y=t:GetPoint()
        T.eq(anchor,"BOTTOMLEFT")
        T.eq(x,3)
        T.eq(y,7)
        GameTooltip_OnTooltipAddMoney(t,123,200)
        T.eq(t:NumLines(),4)
        T.eq(t:GetLeftLine(2):GetText(),SELL_PRICE..":")
        T.ok(t:GetLeftLine(3):GetText():find("    "..MINIMUM,1,true))
        T.ok(t:GetLeftLine(4):GetText():find("    "..MAXIMUM,1,true))
        GameTooltip_ShowSimpleTooltip(t,"Other",nil,false,UIParent,"ANCHOR_RIGHT",2,3)
        T.eq(t:GetLeftLine(1):GetText(),"Other")
        T.eq(t:IsShown(),true)
    end)
    tooltip("embedded rewards retain quantity and switch display modes",function(t,g)
        local f=CreateFrame("Frame",nil,t,"InternalEmbeddedItemTooltipTemplate")
        if client=="era" then f.FollowerTooltip=CreateFrame("Frame",nil,f) end
        t.ItemTooltip=f
        f.Icon:SetSize(16,16)
        f.Tooltip:SetSize(120,64)
        local count,choice
        H.stub(g,"SetItemButtonCount",function(_,n) count=n end)
        H.stub(g,"SetItemButtonQuality",function() end)
        H.stub(f.Tooltip,"SetQuestLogItem",function(_,...) choice={...} end)
        H.stub(g,"GetQuestLogRewardInfo",function(i) if i==2 then return "Boots",888,3,2,true,45 end end)
        H.stub(g,"GetQuestLogChoiceInfo",function(i) if i==2 then return "Hat",999,5,2,true,46 end end)
        T.eq(EmbeddedItemTooltip_SetItemByQuestReward(f,2,77,"choice",true),true)
        T.eq(f.itemID,client=="era" and 45 or 46)
        T.eq(count,client=="era" and 3 or 5)
        T.same(choice,client=="era" and {"reward",2,77} or {"choice",2,77,true})
        T.eq(f:GetWidth(),136)
        T.eq(f:GetHeight(),42)
        T.eq(EmbeddedItemTooltip_SetItemByQuestReward(f,3,77),false)
        EmbeddedItemTooltip_PrepareForSpell(f)
        T.eq(f.IconBorder:IsShown(),false)
        T.eq(f.Icon:IsShown(),true)
        EmbeddedItemTooltip_PrepareForFollower(f)
        f.FollowerTooltip:SetSize(200,150)
        EmbeddedItemTooltip_UpdateSize(f)
        T.eq(f.Tooltip:IsShown(),false)
        T.eq(f:GetHeight(),150)
        EmbeddedItemTooltip_Clear(f)
        T.eq(f.FollowerTooltip:IsShown(),false)
    end)
    tooltip("embedded items clear spell state and defer missing textures",function(t,g)
        local f=CreateFrame("Frame",nil,t,"InternalEmbeddedItemTooltipTemplate")
        if client=="era" then f.FollowerTooltip=CreateFrame("Frame",nil,f) end
        t.ItemTooltip=f
        local texture,count
        H.stub(g,"SetItemButtonCount",function(_,n) count=n end)
        H.stub(g,"SetItemButtonQuality",function() end)
        H.stub(C_Item,"GetItemInfo",function() return "Item",nil,2,nil,nil,nil,nil,nil,nil,texture end)
        H.stub(f.Tooltip,"SetItemByID",function() end)
        f.spellID=88
        EmbeddedItemTooltip_SetItemByID(f,70,6)
        T.eq(f.spellID,nil)
        T.eq(f.itemTextureSet,false)
        T.eq(count,client=="era" and 1 or 6)
        texture=55
        if client=="era" then EmbeddedItemTooltip_OnTooltipSetItem(f)
        else EmbeddedItemTooltip_SetItemByID(f,70,6) end
        T.eq(f.Icon:GetTexture(),55)
        H.stub(C_CurrencyInfo,"GetCurrencyInfo",function() return {name="Coins",iconFileID=90,quality=2} end)
        H.stub(CurrencyContainerUtil,"GetCurrencyContainerInfo",function() return "Pack",91,30,3 end)
        local cost
        H.stub(f.Tooltip,"SetCurrencyByID",function(_,id,n) cost={id,n} end)
        T.eq(EmbeddedItemTooltip_SetCurrencyByID(f,5,3),true)
        T.eq(f.itemID,nil)
        T.eq(count,30)
        T.eq(f.Icon:GetTexture(),91)
        T.same(cost,{5,3})
        if client=="forever" then
            H.stub(C_QuestInfoSystem,"GetQuestRewardSpells",function() return {42} end)
            H.stub(C_QuestInfoSystem,"GetQuestRewardSpellInfo",function() return {name="Heal",texture=44} end)
            local args
            H.stub(f.Tooltip,"SetSpellByID",function(_,...) args={...} end)
            T.eq(EmbeddedItemTooltip_SetSpellByFirstQuestReward(f,100),true)
            T.same(args,{42,nil,true})
            T.eq(f.spellID,42)
            T.eq(count,0)
        end
    end)
    if client=="forever" then
        tooltip("quest timer and hyperlink routing",function(t,g)
            H.stub(C_TaskQuest,"GetQuestTimeLeftSeconds",function() return 7200 end)
            H.stub(C_QuestLog,"ShouldDisplayTimeRemaining",function(id) return id==5 end)
            GameTooltip_CheckAddQuestTimeToTooltip(t,4)
            T.eq(t:NumLines(),0)
            GameTooltip_CheckAddQuestTimeToTooltip(t,5)
            T.eq(t:NumLines(),1)
            T.ok(t:GetLeftLine(1):GetText():find("2",1,true))
            local reward,info
            H.stub(g,"GameTooltip_AddQuestRewardsToTooltip",function(_,id) reward=id end)
            H.stub(t,"ProcessInfo",function(_,v) info=v end)
            GameTooltip_ShowHyperlink(t,"questreward:123")
            T.eq(reward,"123")
            GameTooltip_ShowHyperlink(t,"item:1",2,3,true)
            T.eq(info.getterName,"GetHyperlink")
            T.eq(info.append,false)
        end)
    else
        tooltip("refresh owner only after timer and clear comparison",function(t,g)
            local calls=0
            local owner=CreateFrame("Frame")
            function owner:UpdateTooltip() calls=calls+1 end
            t:SetOwner(owner,"ANCHOR_NONE")
            t.shoppingTooltips={CreateFrame("Frame")}
            t.shoppingTooltips[1]:Hide()
            t.updateTooltip=.5
            GameTooltip_OnUpdate(t,.25)
            T.eq(calls,0)
            GameTooltip_OnUpdate(t,.25)
            T.eq(calls,1)
            T.eq(t.needsReset,true)
            H.stub(g,"IsModifiedClick",function() return true end)
            H.stub(g,"GameTooltip_HideShoppingTooltips",function() calls=calls+1 end)
            H.stub(g,"GameTooltip_HideBattlePetTooltip",function() calls=calls+1 end)
            GameTooltip_OnTooltipSetSpell(t)
            T.eq(calls,3)
        end)
    end
    tooltip("widget layout and registration reuse",function(t,g)
        local a,b=CreateFrame("Frame"),CreateFrame("Frame")
        a:SetSize(40,10)
        b:SetSize(60,20)
        local registrations=0
        if client=="era" then
            H.stub(UIWidgetManager,"RegisterWidgetSetContainer",function(_,id,container,layout)
                registrations=registrations+1
                layout(container,{a,b})
            end)
            GameTooltip_AddWidgetSet(t,55)
            GameTooltip_AddWidgetSet(t,55)
            T.eq(registrations,1)
            T.eq(t.widgetContainer:GetHeight(),50)
            T.eq(t.widgetContainer:GetWidth(),60)
            T.eq(a:IsMouseEnabled(),false)
        else
            t.widgetContainer=CreateFrame("Frame",nil,t)
            function t.widgetContainer:RegisterForWidgetSet(id,layout)
                self:SetHeight(18)
                self.shownWidgetCount=id==55 and 2 or 0
            end
            H.stub(g,"GameTooltip_InsertFrame",function() return 30 end)
            T.eq(GameTooltip_AddWidgetSet(t,55,2),10)
            T.eq(GameTooltip_AddWidgetSet(t,56,2),nil)
        end
    end)
    if client=="forever" then
        tooltip("narration skips empty regions and excludes the title",function(t)
            local f=CreateFrame("Frame")
            local mix=NarratableTooltipMixin
            f:CreateFontString():SetText("")
            f:CreateTexture()
            f:CreateFontString(nil, nil, "GameFontNormal"):SetText("Name")
            T.eq(mix.NarrationGetName(f),"Name")
            T.eq(mix.NarrationGetDescription(f),nil)
            f:CreateFontString(nil, nil, "GameFontNormal"):SetText("First")
            f:CreateFontString(nil, nil, "GameFontNormal"):SetText("Second")
            T.eq(mix.NarrationGetDescription(f),"First"..NARRATION_SEPARATOR.."Second")
        end)
    end
    local function command(name,fn)
        test("command controls: "..client.." "..name,function()
            T.finally(H.snapshot())
            local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,
                level8=true,level9=true,clock={start=1},uiSource=H.uiSourceDir(client)})
            st.onUIFailure=function(path) error(path) end
            local seen={}
            local function watch(k,t)
                H.stub(t or _G,k,function(...) seen[k]={...} end)
            end
            fn(SlashCmdList,st,seen,watch)
        end)
    end
    if client=="era" then
        command("unbound summon row avoids friend lookup",function()
            H.stub(C_FriendList,"GetFriendInfoByIndex",function() error("unbound row") end)
            local row=CreateFrame("Frame")
            row.buttonType=3
            T.same({FriendsFrame_ShouldShowSummonButton(CreateFrame("Button",nil,row))},{false,false})
        end)
    end
    command("logging and played time affect client state",function(c,st)
        LoggingChat(false)
        c.CHATLOG("")
        T.eq(LoggingChat(),true)
        c.CHATLOG("")
        T.eq(LoggingChat(),false)
        local received
        st.fireEvent=function(event,total,level)
            if event=="TIME_PLAYED_MSG" then received={total,level} end
        end
        st.character.state().player.timePlayed={total=888,level=77}
        c.PLAYED("")
        T.eq(received,nil)
        st.advance(.1)
        T.same(received,{888,77})
    end)
    command("marker prefixes preserve assignments and reject invalid choices",function(c,st,s,watch)
        watch("SetRaidTarget")
        H.stub(_G,"GetRaidTargetIndex",function() return 2 end)
        H.stub(_G,"SecureCmdOptionParse",function(msg) return msg,"focus" end)
        c.TARGET_MARKER("!2")
        c.TARGET_MARKER("~3")
        c.TARGET_MARKER("invalid")
        T.eq(s.SetRaidTarget,nil)
        c.TARGET_MARKER("!4")
        T.same(s.SetRaidTarget,{"focus",4})
        c.TARGET_MARKER("0")
        T.same(s.SetRaidTarget,{"focus",0})
    end)
    command("ignore distinguishes friends, accounts and characters",function(c,st,s,watch)
        watch("AddOrDelIgnore",C_FriendList)
        watch("DelIgnore",C_FriendList)
        local received
        st.fireEvent=function(event,message)
            if event=="CHAT_MSG_SYSTEM" then received=message end
        end
        if client=="era" then watch("BNSetBlocked") else
            watch("SetBlocked",C_BattleNet)
            H.stub(C_Glue,"IsOnGlueScreen",function() return false end)
            H.stub(C_AutoComplete,"IsRecognizedName",function() return false end)
        end
        H.stub(_G,"UnitIsHumanPlayer",function() return false end)
        H.stub(_G,"BNet_GetBNetIDAccount",function(name) if name=="Friend" then return 9 end end)
        H.stub(_G,"BNIsFriend",function() return true end)
        c.IGNORE("Friend")
        T.eq(received,ERR_CANNOT_IGNORE_BN_FRIEND)
        H.stub(_G,"BNIsFriend",function() return false end)
        H.stub(_G,"BNIsBlocked",function() return true end)
        c.IGNORE("Friend")
        T.same(s.BNSetBlocked or s.SetBlocked,{9,false})
        c.IGNORE("Name-Realm")
        c.UNIGNORE("Name-Realm")
        T.eq(s.AddOrDelIgnore[1],"Name-Realm")
        T.eq(s.DelIgnore[1],"Name-Realm")
    end)
    command("panel and action dispatch respects conditions",function(c,st,s,watch)
        for _,k in ipairs({"ShowMacroFrame","InitiateTrade","InspectUnit","FollowUnit","Dismount","SetTaxiBenchmarkMode","PVEFrame_ToggleFrame"}) do watch(k) end
        H.stub(Kiosk,"IsEnabled",function() return true end)
        H.stub(C_LFGInfo,"IsLFREnabled",function() return false end)
        H.stub(_G,"SecureCmdOptionParse",function() end)
        c.MACRO("");c.RAIDFINDER("");c.DISMOUNT("")
        T.same(s,{})
        H.stub(Kiosk,"IsEnabled",function() return false end)
        H.stub(C_LFGInfo,"IsLFREnabled",function() return true end)
        H.stub(_G,"SecureCmdOptionParse",function() return "" end)
        c.MACRO("");c.RAIDFINDER("");c.DISMOUNT("")
        T.same(s.ShowMacroFrame,{})
        T.same(s.Dismount,{})
        T.eq(s.PVEFrame_ToggleFrame[1],"GroupFinderFrame")
        c.TRADE("other");c.INSPECT("other");c.FOLLOW("other")
        T.eq(s.InitiateTrade[1],"target")
        T.eq(s.InspectUnit[1],"target")
        T.eq(s.FollowUnit[1],"other")
        c.BENCHMARK("off")
        T.same(s.SetTaxiBenchmarkMode,{false,true})
        T.eq(ValueToBoolean(1),true)
        T.eq(ValueToBoolean("?",true,false),false)
    end)
    command("speech fallback and combat alert help",function(c,st,s,watch)
        H.stub(_G,"TextToSpeechCommands",{EvaluateTextToSpeechCommand=function() return {},false end,
            GetCommandHelpText=function() return "visual","spoken" end})
        watch("SpeakConfirmation",TextToSpeechCommands)
        c.TEXTTOSPEECH("bad")
        T.eq(s.SpeakConfirmation[3],"spoken")
        H.stub(_G,"CAACommands",{EvaluateTextToSpeechCommand=function() return {},false end,
            GetCommandHelpText=function()
                if client=="era" then return "help","audio" end
                return {{displayText="help",narratedText="audio"}}
            end})
        watch("SpeakConfirmation",CAACommands)
        c.CAA("bad")
        T.eq(s.SpeakConfirmation[3],"audio")
    end)
    command("error display and tools route arguments",function(c,st,s,watch)
        H.stub(_G,"UIErrorsFrame",CreateFrame("Frame"))
        watch("SetCVar")
        c.UI_ERRORS_ON()
        T.eq(UIErrorsFrame:IsEventRegistered("UI_ERROR_MESSAGE"),true)
        T.same(s.SetCVar,{"Sound_EnableSFX","1"})
        c.UI_ERRORS_OFF()
        T.eq(UIErrorsFrame:IsEventRegistered("UI_ERROR_MESSAGE"),false)
        T.same(s.SetCVar,{"Sound_EnableSFX","0"})
        watch("UIParentLoadAddOn")
        H.stub(_G,"EventTrace",{})
        watch("ProcessChatCommand",EventTrace)
        c.EVENTTRACE("start")
        T.eq(s.UIParentLoadAddOn[1],"Blizzard_EventTrace")
        T.eq(s.ProcessChatCommand[2],"start")
        H.stub(_G,"APIDocumentation",{})
        watch("APIDocumentation_LoadUI")
        watch("HandleSlashCommand",APIDocumentation)
        c.API("search")
        T.eq(s.HandleSlashCommand[2],"search")
    end)
    local function nav(name,fn)
        test("navigation controls: "..client.." "..name,function()
            T.finally(H.snapshot())
            local g,dir=_G,H.uiSourceDir(client)
            local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,
                level8=true,level9=true,clock={start=1},uiSource=dir,inspectUISource=dir and function(_,env) g=env end})
            st.onUIFailure=function(path) error(path) end
            fn(g,st)
        end)
    end
    nav("tab order respects reverse and bounded navigation",function(g,st)
        local a,b=CreateFrame("EditBox"),CreateFrame("EditBox")
        local tabs=CreateTabGroup(a)
        tabs:AddFrame(b)
        T.eq(tabs:HasFocus(),false)
        tabs:SetFocus()
        T.eq(tabs:GetFocusIndex(),1)
        st.mods.shift=true
        T.eq(tabs:OnTabPressed(true),false)
        T.ok(a:HasFocus())
        tabs:OnTabPressed()
        T.ok(b:HasFocus())
        T.eq(tabs:GetFocusIndex(),2)
        st.mods.shift=false
        tabs:OnTabPressed()
        T.eq(tabs:DiscoverFocusIndex(),1)
    end)
    nav("grid invalidates once per frame and detaches removed controls",function(g,st)
        local tray=CreateFrame("Frame")
        Mixin(tray,BaseButtonTrayMixin,GridButtonTrayMixin)
        tray.templateType,tray.xPadding,tray.yPadding="Button",2,3
        tray:SetSize(90,40)
        local n=0
        function tray:MarkDirty() n=n+1 end
        tray:OnLoad()
        local a,b=CreateFrame("Button"),CreateFrame("Button")
        a:SetSize(60,10)
        b:SetSize(60,10)
        tray:AddControlsExternal(a,b)
        T.eq(tray:IsTrayLayoutDirty(),true)
        T.eq(a:GetParent(),tray)
        st.advance(.1)
        T.eq(n,1)
        T.eq(tray:IsTrayLayoutDirty(),nil)
        T.ok(b:GetNumPoints()>0)
        tray:SetWidth(90.05)
        tray:OnSizeChanged()
        T.eq(tray:IsTrayLayoutDirty(),nil)
        tray:SetWidth(130)
        tray:OnSizeChanged()
        T.eq(tray:IsTrayLayoutDirty(),true)
        tray:RemoveControl(b)
        T.eq(b:GetParent(),nil)
        T.eq(b:IsShown(),false)
        tray:RemoveAllControls()
        st.advance(.1)
        T.eq(n,2)
        T.eq(#tray.controls,0)
    end)
    nav("horizontal tray configures pooled buttons",function()
        local tray=CreateFrame("Frame")
        Mixin(tray,BaseButtonTrayMixin,HorizontalButtonTrayMixin)
        tray.templateType,tray.spacing="Button",4
        function tray:MarkDirty() self.dirty=true end
        tray:OnLoad()
        T.eq(tray:AddControl("Unset"),nil)
        tray:SetButtonSetup(ButtonTrayUtil.TestButtonTraySetup)
        local clicks=0
        local b=tray:AddControl("Pick",function() clicks=clicks+1 end,"Select")
        T.eq(b.layoutIndex,1)
        T.eq(b.spacing,4)
        T.eq(b.tooltipText,"Select")
        b:Click()
        T.eq(clicks,1)
        T.eq(tray:AddControl("Next").layoutIndex,2)
        tray:SetFramePoolSetup("Button")
        T.eq(b:IsShown(),false)
    end)
    local function makeBar()
        local bar=CreateFrame("Frame")
        bar:SetWidth(600)
        local home=CreateFrame("Button",nil,bar)
        home:SetWidth(40)
        local overflow=CreateFrame("DropdownButton",nil,bar)
        overflow:SetWidth(30)
        function overflow:SetupMenu(fn) self.menu=fn end
        NavBar_Initialize(bar,"NavButtonTemplate",{name="Home"},home,overflow)
        return bar
    end
    nav("button text preserves the XML label",function()
        local button=CreateFrame("Button",nil,UIParent,"NavButtonTemplate")
        local label=button.text
        button:SetFormattedText("%s %d","Region",3)
        T.eq(button.text,label)
        T.eq(button:GetFontString(),label)
        T.eq(label:GetText(),"Region 3")
        T.eq(button:GetText(),"Region 3")
        button:SetText("Area")
        T.eq(label:GetText(),"Area")
    end)
    nav("overflow retains path order and reuses trailing buttons",function()
        local bar=makeBar()
        local clicks=0
        NavBar_AddButton(bar,{name="One",id=1,OnClick=function() clicks=clicks+1 end})
        NavBar_AddButton(bar,{name="Two",id=2})
        local a,b=bar.navList[2],bar.navList[3]
        a:SetWidth(50)
        b:SetWidth(50)
        bar:SetWidth(125)
        NavBar_CheckLength(bar)
        T.ok(bar.overflowButton:IsShown())
        local list=NavBar_ListOverFlowButtons(bar.overflowButton)
        T.eq(#list,2)
        T.eq(list[2].text,"One")
        T.eq(b:IsEnabled(),false)
        list[2].func(nil,list[2].id,bar)
        T.eq(clicks,1)
        T.eq(#bar.navList,2)
        bar:SetWidth(600)
        NavBar_AddButton(bar,{name="Three",id=3,listFunc=function() return {} end})
        T.eq(bar.navList[3],b)
        T.eq(b.id,3)
        T.ok(b.MenuArrowButton:IsShown())
        NavBar_OpenTo(bar,1)
        T.eq(#bar.navList,2)
        NavBar_Reset(bar)
        T.eq(#bar.navList,1)
        T.eq(#bar.freeButtons,2)
    end)
    nav("floor menu selects a sibling and hides when the group ends",function(g)
        local map=CreateFrame("Frame")
        map.id=20
        function map:GetMapID() return self.id end
        function map:SetMapID(id) self.id=id end
        local floors=CreateFrame("DropdownButton",nil,map)
        Mixin(floors,WorldMapFloorNavigationFrameMixin)
        local rows={}
        local menu={SetTag=function(_,tag) T.eq(tag,"MENU_WORLD_MAP_FLOOR_NAV") end}
        function menu:CreateRadio(text,selected,choose,data)
            rows[#rows+1]={label=text,selected=selected(data),choose=function() choose(data) end}
        end
        function floors:SetupMenu(fn) fn(self,menu) end
        H.stub(C_Map,"GetMapGroupID",function(id) if id==20 then return 5 end end)
        H.stub(C_Map,"GetMapGroupMembersInfo",function() return {{mapID=20,name="Top"},{mapID=21,name="Base"}} end)
        if client=="forever" then
            H.stub(C_EncounterJournal,"GetEncountersOnMap",function() return {} end)
            H.stub(g.ContentTrackingUtil,"IsContentTrackingEnabled",function() return false end)
        end
        floors:Refresh()
        T.eq(#rows,2)
        T.eq(rows[1].selected,true)
        T.eq(rows[2].selected,false)
        rows[2].choose()
        T.eq(map.id,21)
        floors:Refresh()
        T.eq(floors:IsShown(),false)
    end)
    nav("map hierarchy filters and sorts siblings before selection",function(g)
        local bar=makeBar()
        Mixin(bar,WorldMapNavBarMixin)
        local map=CreateFrame("Frame")
        bar:SetParent(map)
        function map:GetMapID() return 3 end
        function map:SetMapID(id) self.id=id end
        local kind=Enum.UIMapType
        local rows={{mapID=1,parentMapID=0},{name="Land",mapID=2,parentMapID=1,mapType=kind.Continent},
            {name="Zone",mapID=3,parentMapID=2,mapType=kind.Zone},{name="Bay",mapID=4,parentMapID=2,mapType=kind.Zone},
            {name="Excluded",mapID=5,parentMapID=2,mapType=kind.Micro}}
        H.stub(C_Map,"GetMapInfo",function(id) return rows[id] end)
        H.stub(C_Map,"GetMapChildrenInfo",function() return {rows[3],rows[5],rows[4]} end)
        H.stub(C_Map,"GetMapGroupID",function() end)
        H.stub(C_Map,"IsMapValidForNavBarDropdown",function(id) return id~=5 end)
        bar:Refresh()
        T.eq(bar.navList[2].id,2)
        local choices=bar.navList[3]:listFunc()
        T.eq(#choices,2)
        T.eq(choices[1].text,"Bay")
        choices[1].func(nil,choices[1].id)
        T.eq(map.id,4)
    end)
end
for _,client in ipairs({"era","forever"}) do
    local function addon(name,fn)
        test("addon controls: "..client.." "..name,function()
            T.finally(H.snapshot())
            local g,dir=_G,H.uiSourceDir(client)
            local list={{name="Base",fields={title="Main"}},{name="Child",fields={defaultstate="disabled"},
                deps={{name="Base",required=true}}}}
            local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,
                level8=true,level9=true,clock={start=1},addons=list,uiSource=dir,inspectUISource=dir and function(_,env) g=env end})
            st.onUIFailure=function(path) error(path) end
            local panel=CreateFrame("Frame")
            Mixin(panel,AddonListMixin)
            panel.startStatus,panel.outOfDateIndexes={true,true},{}
            H.stub(_G,"AddonList",panel)
            if g~=_G then H.stub(g,"AddonList",panel) end
            fn(g,panel,st)
        end)
    end
    addon("cancel restores saved choices, save persists them",function(g,panel)
        H.stub(g,"AddonList_Update",function() end)
        T.eq(AddonList_HasAnyChanged(),false)
        AddonList_Enable(2,false)
        T.eq(AddonList_HasAnyChanged(),true)
        panel:OnHide()
        T.eq(AddonList_HasAnyChanged(),false)
        AddonList_DisableAll()
        panel.save=true
        panel:OnHide()
        T.eq(panel.save,false)
        AddonList_EnableAll()
        T.ok(AddOnUtil.IsAddOnEnabledForCurrentCharacter("Child"))
        panel:OnHide()
        T.eq(AddOnUtil.IsAddOnEnabledForCurrentCharacter("Child"),false)
    end)
    addon("dependency traversal loads shared prerequisites once and restores state",function(g)
        local deps={Root={"Left","Right"},Left={"Shared"},Right={"Shared"}}
        local calls,enabled,loaded={},{Left=true},{}
        local api=C_AddOns
        H.stub(api,"GetAddOnDependencies",function(name) return unpack(deps[name] or {}) end)
        H.stub(api,"GetAddOnEnableState",function(name) return enabled[name] and 2 or 0 end)
        H.stub(api,"EnableAddOn",function(name) enabled[name]=true end)
        H.stub(api,"DisableAddOn",function(name) enabled[name]=nil end)
        H.stub(api,"IsAddOnLoaded",function(name) return loaded[name] end)
        H.stub(api,"LoadAddOn",function(name)
            T.ok(enabled[name])
            calls[#calls+1]=name
            if name=="Root" then return false,"FAILED" end
            loaded[name]=true
            return true
        end)
        T.same({AddOnUtil.LoadAddOn("Root",true)},{false,"FAILED"})
        T.same(calls,{"Shared","Left","Right","Root"})
        T.same(enabled,{Left=true})
        AddOnUtil.SetEnableStateForAddOnAndDependencies("Root",nil,true)
        T.same(enabled,{Left=true,Right=true,Shared=true,Root=true})
        T.same({AddOnUtil.LoadAddOn("Shared")},{true})
        T.eq(#calls,4)
    end)
    addon("load on demand and dependency-disabled status",function(g,panel)
        local loaded=false
        H.stub(g,"AddonList_Update",function() end)
        H.stub(C_AddOns,"IsAddOnLoadOnDemand",function() return true end)
        H.stub(C_AddOns,"IsAddOnLoaded",function() return loaded end)
        H.stub(C_AddOns,"GetAddOnInfo",function() return "Child","Child",nil,false,"DEP_DISABLED" end)
        H.stub(C_AddOns,"LoadAddOn",function() loaded=true end)
        panel.startStatus[2]=false
        T.eq(AddonList_HasAnyChanged(),false)
        AddonList_LoadAddOn(2)
        T.eq(panel.startStatus[2],false)
        loaded=true
        AddonList_LoadAddOn(2)
        T.eq(panel.startStatus[2],true)
    end)
    addon("memory updates are throttled and profiler ratios use different totals",function(g,panel,st)
        local n=0
        H.stub(g,"UpdateAddOnMemoryUsage",function() n=n+1 end)
        panel:UpdateAddOnMemoryUsage()
        st.advance(15)
        panel:UpdateAddOnMemoryUsage()
        T.eq(n,1)
        st.advance(.1)
        panel:UpdateAddOnMemoryUsage()
        T.eq(n,2)
        H.stub(g,"GetCVarNumberOrDefault",function() return .4 end)
        H.stub(C_AddOnProfiler,"GetApplicationMetric",function() return 100 end)
        H.stub(C_AddOnProfiler,"GetOverallMetric",function() return 60 end)
        H.stub(C_AddOnProfiler,"GetAddOnMetric",function() return 10 end)
        T.same({panel:GetOverallMetric("%s",1)},{"60%",true})
        T.same({panel:GetAddonMetricPercent("Main","%s %s",1)},{"20% Main",false})
    end)
    addon("changed rows distinguish disabled, reload and load on demand",function(g,panel)
        local row=CreateFrame("Frame")
        row.Title,row.Status,row.Reload=row:CreateFontString(nil, nil, "GameFontNormal"),row:CreateFontString(nil, nil, "GameFontNormal"),row:CreateFontString(nil, nil, "GameFontNormal")
        row.Enabled=CreateFrame("CheckButton",nil,row)
        row.Enabled.CheckedTexture=row.Enabled:CreateTexture()
        row.LoadAddonButton=CreateFrame("Button",nil,row)
        local node={GetData=function() return {addonIndex=2} end}
        H.stub(g,"AddOnPerformance",{AddOnHasPerformanceWarning=function() return false end})
        H.stub(g,"CreateSimpleTextureMarkup",function() return "icon" end)
        local lod=false
        H.stub(C_AddOns,"IsAddOnLoadOnDemand",function() return lod end)
        H.stub(C_AddOns,"IsAddOnLoaded",function() return true end)
        AddonList_InitAddon(row,node)
        T.eq(row:GetID(),2)
        T.eq(row.Title:GetText(),"icon Child")
        T.ok(row.Status:IsShown())
        T.eq(row.LoadAddonButton:IsShown(),false)
        panel.startStatus[2]=false
        AddonList_InitAddon(row,node)
        T.ok(row.Reload:IsShown())
        lod=true
        AddonList_InitAddon(row,node)
        T.ok(row.LoadAddonButton:IsShown())
        T.eq(row.Reload:IsShown(),false)
        C_AddOns.DisableAddOn(2)
        AddonList_InitAddon(row,node)
        T.eq(row.Enabled:GetChecked(),false)
        T.eq(row.LoadAddonButton:IsShown(),false)
        T.ok(row.Status:IsShown())
    end)
    addon("accept reloads changed settings only, escape cancels",function(g,panel)
        local reload,hides=0,{}
        H.stub(g,"HideUIPanel",function(frame) hides[#hides+1]=frame.save end)
        H.stub(g,"ReloadUI",function() reload=reload+1 end)
        panel.shouldReload=false
        AddonList_OnKeyDown(panel,"ENTER")
        T.eq(reload,0)
        panel.shouldReload=true
        AddonList_OnKeyDown(panel,"ESCAPE")
        T.eq(reload,0)
        AddonList_OnKeyDown(panel,"ENTER")
        T.eq(reload,1)
        T.same(hides,{true,false,true})
    end)
    addon("dependency tooltip preserves source order",function()
        T.eq(AddonTooltip_BuildDeps(),"")
        T.eq(AddonTooltip_BuildDeps("Base","Shared"),ADDON_DEPENDENCIES.."Base, Shared")
    end)
    test("addon controls: "..client.." indexed metadata and loaded state start at level nine",function()
        T.finally(H.snapshot())
        local list={{name="Base",fields={title="Main"},state=function() return true,true end},
            {name="Child",fields={group="Base"},state=function() return false,false end}}
        H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,level8=true,addons=list})
        T.eq(C_AddOns.GetAddOnMetadata(1,"Title"),nil)
        T.eq(C_AddOns.IsAddOnLoaded(1),false)
        H.addons(list,true)
        T.eq(C_AddOns.GetAddOnMetadata(1,"Title"),"Main")
        T.eq(C_AddOns.GetAddOnMetadata("Base","Group"),"Base")
        T.eq(C_AddOns.GetAddOnMetadata(2,"Group"),"Base")
        T.eq(C_AddOns.GetAddOnMetadata(3,"Group"),nil)
        T.same({C_AddOns.IsAddOnLoaded(1)},{true,true})
        T.same({C_AddOns.IsAddOnLoaded(2)},{false,false})
    end)
    addon("list update toggles the reload label when a change is reversed",function(g,panel)
        panel.SearchBox=CreateFrame("EditBox")
        panel.OkayButton=CreateFrame("Button")
        panel.ScrollBox={SetDataProvider=function(self,data) self.data=data end}
        AddonList_Update()
        T.eq(panel.shouldReload,false)
        AddonList_Enable(2,false)
        T.eq(panel.shouldReload,true)
        T.eq(panel.OkayButton:GetText(),RELOADUI)
        AddonList_Enable(2,true)
        T.eq(panel.shouldReload,false)
        T.eq(panel.OkayButton:GetText(),OKAY)
    end)
    addon("row actions change only the selected group",function(g)
        local refresh=0
        H.stub(g,"AddonList_Update",function() refresh=refresh+1 end)
        local function node(index) return {GetData=function() return {addonIndex=index} end,nodes={}} end
        local group=node(1)
        group.nodes[1]=node(2)
        local row=CreateFromMixins(AddonListEntryMixin)
        row.treeNode=group
        row:SetEnabledAll(nil)
        T.eq(refresh,1)
        T.eq(C_AddOns.GetAddOnEnableState(1),2)
        T.eq(C_AddOns.GetAddOnEnableState(2),0)
        row:SetEnabledAll(true)
        T.eq(C_AddOns.GetAddOnEnableState(2),2)
        local clicked=0
        row.Enabled={Click=function() clicked=clicked+1 end}
        row:OnClick("LeftButton")
        T.eq(clicked,1)
    end)
end
for _,client in ipairs({"era","forever"}) do
    local function check(name,fn)
        test("transaction dialogs: "..client.." "..name,function()
            T.finally(H.snapshot())
            local g,dir=_G,H.uiSourceDir(client)
            local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,
                level8=true,level9=true,clock={start=1},uiSource=dir,inspectUISource=dir and function(_,env) g=env end})
            st.onUIFailure=function(path) error(path) end
            local seen={}
            local function watch(k,t)
                H.stub(t or g,k,function(...) seen[k]={...} end)
            end
            watch("MoneyFrame_Update")
            fn(g,StaticPopupDialogs,seen,watch,st)
        end)
    end
    check("instance clocks use elapsed time and pending encounters",function(g,p,s,watch,st)
        st.frameStep=.5
        for _,bad in ipairs({{boot=-1},{pending={duration=-1}},{pending={duration=4,encounters={{name=4}}}}}) do
            T.raises(function() st.character.set({lockouts=bad}) end,"lockouts")
        end
        st.character.set({instance={name="Hall",difficultyName="Hard"},lockouts={boot=61,pending={
            duration=4,extending=true,encounters={{name="One",texture="icon",killed=true},{name="Two",ineligible=true}}}}})
        T.same({GetInstanceLockTimeRemaining()},{4,true,2,1})
        T.same({GetInstanceLockTimeRemainingEncounter(2)},{"Two","",false,true})
        T.eq(GetInstanceLockTimeRemainingEncounter(3),nil)
        local d=StaticPopup_Show("INSTANCE_BOOT")
        T.eq(d.timeleft,61)
        T.eq(select(2,st.advance(2)),nil)
        T.eq(GetInstanceBootTimeRemaining(),59)
        T.ok(d.Text:GetText()~=" ")
        d:Hide()
        local lock=StaticPopup_Show("INSTANCE_LOCK",nil,nil,{enforceTime=true})
        T.eq(lock.lockTimeleft,2)
        T.eq(select(2,st.advance(.5)),nil)
        T.eq(lock.data.encountersComplete,1)
        T.eq(lock.data.encountersTotal,2)
        T.ok(lock.Text:GetText():find("Hall",1,true))
        T.eq(select(2,st.advance(2)),nil)
        T.eq(lock:IsShown(),false)
        T.eq(st.character.state().lockouts.pending.response,nil)
        T.eq(GetInstanceLockTimeRemaining(),0)
    end)
    check("instance warnings distinguish missing and false choices",function(g,p,s,watch,st)
        for _,accepted in ipairs({true,false}) do
            st.character.set({instance={name="Hall",difficultyName=""},lockouts={pending={
                duration=30,encounters={{name="One",killed=true},{name="Two"}}}}})
            local d=StaticPopup_Show("INSTANCE_LOCK",nil,nil,{enforceTime=false})
            T.eq(d:GetButton2():IsShown(),true)
            T.ok(d.Text:GetText():find("Hall",1,true))
            local lines={}
            H.stub(GameTooltip,"AddDoubleLine",function(_,boss,status) lines[boss]=status end)
            d.Text:GetScript("OnEnter")(d.Text)
            T.same(lines,{One=BOSS_DEAD,Two=BOSS_ALIVE})
            d.Text:GetScript("OnLeave")(d.Text)
            d:GetButton(accepted and 1 or 2):Click()
            RespondInstanceLock(not accepted) -- ignore a late second reply
            T.eq(st.character.state().lockouts.pending.response,accepted)
            T.eq(d.Text:GetScript("OnEnter"),nil)
            T.eq(GetInstanceLockTimeRemaining(),0)
        end
        T.eq(p.INSTANCE_LOCK.DisplayButton2(nil,{}),false)
    end)
    check("delist keeps edit and confirm but removes expired listing",function(g,p,s,watch,st)
        st.frameStep=.5
        local key="PREMADE_GROUP_LEADER_CHANGE_DELIST_WARNING"
        -- Era's string census lacks these two labels. Supply them only in this fixture.
        if client=="era" then
            H.stub(p[key],"subText","Time %s")
            H.stub(p[key],"button2","Edit")
        end
        watch("LFGListUtil_OpenBestWindow")
        H.stub(C_LFGList,"HasActiveEntryInfo",function() return true end)
        watch("RemoveListing",C_LFGList)
        local function show()
            return StaticPopup_Show(key,nil,nil,{listingTitle="Hall",delistTime=3})
        end
        show():GetButton1():Click()
        T.eq(s.RemoveListing,nil)
        show():GetButton2():Click()
        T.eq(s.LFGListUtil_OpenBestWindow[1],true)
        T.eq(s.RemoveListing,nil)
        local d=show()
        T.eq(d.timeleft,3)
        T.eq(select(2,st.advance(1)),nil)
        T.eq(d.SubText:GetText(),p[key].subText:format(g.SecondsToTime(2)))
        T.eq(select(2,st.advance(3)),nil)
        T.same(s.RemoveListing,{})
    end)
    check("equipment confirmations clear icons and use current set",function(g,p,s,watch)
        local popup=CreateFrame("Frame")
        H.stub(g,client=="era" and "GearManagerDialogPopup" or "GearManagerPopupFrame",popup)
        watch("SaveEquipmentSet",C_EquipmentSet)
        watch("DeleteEquipmentSet",C_EquipmentSet)
        local d=StaticPopup_Show("CONFIRM_OVERWRITE_EQUIPMENT_SET","old",nil,5)
        d.selectedIcon=19
        d:GetButton1():Click()
        T.same(s.SaveEquipmentSet,{5,19})
        T.eq(d.selectedIcon,nil)
        T.eq(popup:IsShown(),false)
        StaticPopup_Show("CONFIRM_SAVE_EQUIPMENT_SET","new",nil,7):GetButton1():Click()
        T.same(s.SaveEquipmentSet,{7})
        StaticPopup_Show("CONFIRM_DELETE_EQUIPMENT_SET","old",nil,5):GetButton1():Click()
        T.same(s.DeleteEquipmentSet,{5})
    end)
    check("direct confirmation works before the wrapper is used",function()
        local result
        local d=StaticPopup_Show("GENERIC_CONFIRMATION",nil,nil,{text="Keep %s?",text_arg1="item",
            acceptText="Keep",callback=function() result=true end})
        T.eq(d:GetButton1():GetText(),"Keep")
        d:GetButton1():Click()
        T.eq(result,true)
    end)
    check("settings buttons route defaults, commit and timeout choices",function(g,p,s,watch)
        for _,key in ipairs({"SetAllSettingsToDefaults","SetCurrentCategorySettingsToDefaults","ExitWithCommit",
                "ExitWithoutCommit","DiscardRevertableSettings","RevertSettings"}) do watch(key,SettingsPanel) end
        StaticPopup_Show("GAME_SETTINGS_APPLY_DEFAULTS"):GetButton3():Click()
        T.eq(s.SetCurrentCategorySettingsToDefaults[1],SettingsPanel)
        StaticPopup_Show("GAME_SETTINGS_CONFIRM_DISCARD"):GetButton2():Click()
        T.eq(s.ExitWithCommit[1],SettingsPanel)
        T.eq(s.ExitWithoutCommit,nil)
        local d=StaticPopup_Show("GAME_SETTINGS_TIMED_CONFIRMATION",nil,nil,8)
        T.eq(d.duration,8)
        p.GAME_SETTINGS_TIMED_CONFIRMATION.OnUpdate(d,2)
        T.eq(d.duration,6)
        d:GetButton2():Click()
        T.eq(d.duration,nil)
        T.eq(s.RevertSettings[1],SettingsPanel)
        StaticPopup_Show("GAME_SETTINGS_TIMED_CONFIRMATION",nil,nil,8):GetButton1():Click()
        T.eq(s.DiscardRevertableSettings[1],SettingsPanel)
    end)
    check("channel invitation remembers successful joins only",function(g,p,s,watch)
        local f=CreateFrame("Frame")
        f.channelList,f.zoneChannelList={"old"},{1}
        H.stub(g,"DEFAULT_CHAT_FRAME",f)
        local zone
        H.stub(g,"JoinPermanentChannel",function() return zone,"canonical" end)
        watch("DeclineChannelInvite")
        local row=p.CHAT_CHANNEL_INVITE
        local d=StaticPopup_Show("CHAT_CHANNEL_INVITE","host","chat","chat")
        row.EditBoxOnEnterPressed(d:GetEditBox(),"chat")
        T.eq(row.inviteAccepted,nil)
        T.eq(d:IsShown(),true)
        zone=22
        row.EditBoxOnEnterPressed(d:GetEditBox(),"chat")
        T.eq(row.inviteAccepted,1)
        T.eq(f.channelList[2],"canonical")
        T.eq(f.zoneChannelList[2],22)
        StaticPopup_Show("CHAT_CHANNEL_INVITE","host","other","other"):GetButton2():Click()
        T.eq(row.inviteAccepted,nil)
        T.eq(s.DeclineChannelInvite[1],"other")
    end)
    check("combat filters retain copy source and clear the edit box",function(g,p,s,watch)
        watch("CombatConfig_CreateCombatFilter")
        local d=StaticPopup_Show("COPY_COMBAT_FILTER",nil,nil,7)
        local box=d:GetEditBox()
        box:SetText("copy")
        p.COPY_COMBAT_FILTER.EditBoxOnEnterPressed(box,7)
        T.same(s.CombatConfig_CreateCombatFilter,{"copy",7})
        T.eq(box:GetText(),"")
        d=StaticPopup_Show("CREATE_COMBAT_FILTER")
        d:GetEditBox():SetText("fresh")
        d:GetButton1():Click()
        T.same(s.CombatConfig_CreateCombatFilter,{"fresh"})
    end)
    check("group vote and invite rejection dispatch decisions",function(g,p,s,watch)
        watch("SetLFGBootVote")
        T.eq(p.VOTE_BOOT_PLAYER.StartDelay({}),3)
        T.eq(p.VOTE_BOOT_PLAYER.StartDelay({},true),0)
        p.VOTE_BOOT_PLAYER.OnCancel()
        T.eq(s.SetLFGBootVote[1],false)
        p.VOTE_BOOT_PLAYER.OnAccept()
        T.eq(s.SetLFGBootVote[1],true)
        if client=="era" then watch("BNSetBlocked") else watch("SetBlocked",C_BattleNet) end
        watch("BNDeclineFriendInvite")
        p.CONFIRM_BLOCK_INVITES.OnAccept({},77)
        T.same(s.BNSetBlocked or s.SetBlocked,{77,true})
        T.eq(s.BNDeclineFriendInvite[1],77)
    end)
    check("chat restrictions and reset use the current settings panel",function(g,p,s,watch)
        watch("AcknowledgeRegionalChatDisabled",C_SocialRestrictions)
        watch("SetChatDisabled",C_SocialRestrictions)
        watch("ChatConfigFrame_OnChatDisabledChanged")
        p.REGIONAL_CHAT_DISABLED.OnShow()
        T.eq(type(s.AcknowledgeRegionalChatDisabled),"table")
        p.CHAT_CONFIG_DISABLE_CHAT.OnAccept()
        T.eq(s.SetChatDisabled[1],true)
        T.eq(s.ChatConfigFrame_OnChatDisabledChanged[1],true)
        local reset=client=="era" and "ChatConfig_UpdateChatSettings" or "ChatConfig_ResetChatSettings"
        watch("FCF_ResetChatWindows")
        watch(reset)
        H.stub(g,"ChatConfigFrame",CreateFrame("Frame"))
        p.RESET_CHAT.OnAccept()
        T.eq(type(s[reset]),"table")
    end)
    check("quest buttons unlock on cancel and rewards use current choice",function(g,p,s,watch)
        local accept,decline=CreateFrame("Button"),CreateFrame("Button")
        H.stub(g,"QuestFrameAcceptButton",accept)
        H.stub(g,"QuestFrameDeclineButton",decline)
        for _,key in ipairs({"PlaySound","AcceptQuest","DeclineQuest","GetQuestReward"}) do watch(key) end
        local d=StaticPopup_Show("CONFIRM_ACCEPT_PVP_QUEST","Quest")
        T.eq(accept:IsEnabled(),false)
        T.eq(decline:IsEnabled(),false)
        d:GetButton2():Click()
        T.same(s.DeclineQuest,{})
        T.eq(s.AcceptQuest,nil)
        T.ok(accept:IsEnabled() and decline:IsEnabled())
        local info={acceptButton=accept,itemChoice=3}
        H.stub(g,"QuestInfoFrame",info)
        d=StaticPopup_Show("CONFIRM_COMPLETE_EXPENSIVE_QUEST","Quest")
        T.eq(accept:IsEnabled(),false)
        info.itemChoice=2
        d:GetButton1():Click()
        T.same(s.GetQuestReward,{2})
    end)
    check("abandon and log capacity respect the client",function(g,p,s,watch)
        local era=client=="era"
        local button=CreateFrame("Button")
        H.stub(g,"MAX_QUESTS",25)
        H.stub(g.C_QuestLog,"GetNumQuestLogEntries",function() return 30,24 end)
        p.QUEST_ACCEPT_LOG_FULL.OnShow({GetButton1=function() return button end})
        T.eq(button:IsEnabled(),not era)
        watch("AbandonQuest",era and g or g.C_QuestLog)
        watch("PlaySound")
        watch("HideUIPanel")
        if era then H.stub(g,"ClassicExpansionAtLeast",function() return false end)
        else H.stub(g,"QuestLogPopupDetailFrame",{IsShown=function() return true end}) end
        p.ABANDON_QUEST_WITH_ITEMS.OnAccept()
        T.same(s.AbandonQuest,{})
        T.eq(s.HideUIPanel~=nil,not era)
    end)
    check("healer requires a second confirmation and invalid binder closes",function(g,p,s,watch)
        local api=g.C_PlayerInteractionManager
        watch("ConfirmationInteraction",api)
        watch("ClearInteraction",api)
        H.stub(api,"IsValidNPCInteraction",function() return false end)
        local d=CreateFrame("Frame")
        function d:SetFormattedText(fmt,v) self.shownValue=v end
        d.data=12
        T.eq(p.XP_LOSS.OnAccept(d,d.data),1)
        T.eq(d.shownValue,12)
        T.eq(d.data,nil)
        T.eq(s.ConfirmationInteraction,nil)
        p.XP_LOSS.OnAccept(d,d.data)
        T.same(s.ConfirmationInteraction,{Enum.PlayerInteractionType.SpiritHealer})
        d:Show()
        p.CONFIRM_BINDER.OnUpdate(d,0)
        T.eq(d:IsShown(),false)
        T.same(s.ClearInteraction,{Enum.PlayerInteractionType.Binder})
    end)
    check("self resurrection rechecks the selected option",function(g,p,s,watch)
        -- The public utility is installed separately from the private dialog environment.
        local option={optionType=1,id=42,canUse=true}
        g=_G
        H.stub(g.C_DeathInfo,"GetSelfResurrectOptions",function() return {option} end)
        H.stub(g,"CannotBeResurrected",function() return true end)
        watch("UseSelfResurrectOption",g.C_DeathInfo)
        watch("RepopMe",g)
        local click=GameDialogDefsUtil.OnResurrectButtonClick
        click(option,"timeout")
        T.eq(s.RepopMe,nil)
        T.eq(s.UseSelfResurrectOption,nil)
        T.eq(click(option,"clicked"),true)
        T.same(s.UseSelfResurrectOption,{1,42})
        option.canUse=false
        click(option,"clicked")
        T.same(s.RepopMe,{})
    end)
    check("death button consumes the current character choice once",function(g,p,s,watch,st)
        local player=st.character.state().player
        player.dead,player.health,player.maxHealth=true,0,100
        player.selfResurrectOptions={{id=12,optionType=0,name="Stone",canUse=true,health=22}}
        local d=StaticPopup_Show("DEATH")
        StaticPopup_OnUpdate(d,.1)
        T.eq(d:GetButton2():GetText(),"Stone")
        d:GetButton2():Click()
        T.eq(UnitIsDead("player"),false)
        T.eq(UnitHealth("player"),22)
        T.eq(C_DeathInfo.GetSelfResurrectOptions(),nil)
        T.eq(d:IsShown(),false)
    end)
    check("death controls react to encounter release and falling",function(g,p,s,watch)
        local falling,suppressed=false,true
        H.stub(g,"GetReleaseTimeRemaining",function() return -1 end)
        H.stub(g,"IsActiveBattlefieldArena",function() return false end)
        H.stub(g,"IsFalling",function() return falling end)
        H.stub(g,"IsOutOfBounds",function() return false end)
        H.stub(g,"HasNoReleaseAura",function() return false end)
        H.stub(g.C_InstanceEncounter,"IsEncounterSuppressingRelease",function() return suppressed end)
        local option={name="Stone",canUse=true,id=1}
        H.stub(g.GameDialogDefsUtil,"GetSelfResurrectDialogOptions",function() return option end)
        local d=StaticPopup_Show("DEATH")
        T.eq(d.timeleft,-1)
        p.DEATH.OnUpdate(d,.1)
        T.eq(d:GetButton1():IsEnabled(),false)
        T.eq(d:GetButton2().option,option)
        suppressed=false
        p.DEATH.OnUpdate(d,.1)
        T.ok(d:GetButton1():IsEnabled())
        falling=true
        p.DEATH.OnUpdate(d,.1)
        T.eq(d:GetButton2():IsEnabled(),false)
        d:Hide()
        T.eq(d:GetButton2().option,nil)
    end)
    check("resurrection lock and timeout",function(g,p,s,watch,st)
        H.stub(g,"GetCorpseRecoveryDelay",function() return 3 end)
        H.stub(g.C_DeathInfo,"GetSelfResurrectOptions",function() return {{canUse=true}} end)
        H.stub(g,"UnitIsDead",function() return false end)
        watch("DeclineResurrect")
        watch("TimeoutResurrect")
        local d=StaticPopup_Show("RESURRECT_NO_TIMER","Healer")
        T.eq(d.timeleft,63)
        T.eq(d:GetButton2():IsEnabled(),false)
        st.advance(.5)
        T.eq(d:GetButton2():IsEnabled(),false)
        st.advance(.5)
        T.ok(d:GetButton2():IsEnabled())
        p.RESURRECT.OnCancel(d,nil,"timeout")
        T.same(s.TimeoutResurrect,{})
        T.eq(s.DeclineResurrect,nil)
        d:GetButton2():Click()
        T.same(s.DeclineResurrect,{})
    end)
    check("pooled controls change between purchase and deposit",function(g,p,s,watch)
        H.stub(g,"MerchantFrame",{price=31,count=2,itemIndex=4})
        watch("BuyMerchantItem")
        watch("DepositGuildBankMoney")
        local d=StaticPopup_Show("CONFIRM_HIGH_COST_ITEM","Item")
        T.ok(d.MoneyFrame:IsShown())
        T.eq(s.MoneyFrame_Update[1],d.MoneyFrame)
        T.eq(s.MoneyFrame_Update[2],62)
        d:GetButton1():Click()
        T.same(s.BuyMerchantItem,{4,2})
        local deposit=StaticPopup_Show("GUILDBANK_DEPOSIT")
        T.eq(d,deposit)
        T.eq(d.MoneyFrame:IsShown(),false)
        local input=d.MoneyInputFrame
        T.ok(input:IsShown())
        input.gold:SetText("2")
        input.silver:SetText("3")
        input.copper:SetText("4")
        input.gold:GetScript("OnEnterPressed")(input.gold)
        T.same(s.DepositGuildBankMoney,{20304})
        T.eq(d:IsShown(),false)
        T.eq(input.gold:GetText(),"")
        local trade=StaticPopup_Show("TRADE","Scout")
        T.eq(trade.MoneyInputFrame:IsShown(),false)
        StaticPopup_Hide("TRADE")
    end)
    check("pickup owner changes and insufficient funds",function(g,p,s,watch)
        watch("StaticPopup_Show")
        watch("StaticPopup_Hide")
        watch("PickupPlayerMoney")
        local a,b={info={canPickup=true}},{info={canPickup=true}}
        MoneyInputFrame_OpenPopup(a)
        T.same(s.StaticPopup_Show,{"PICKUP_MONEY"})
        MoneyInputFrame_OpenPopup(b)
        T.eq(a.hasPickup,0)
        T.eq(b.hasPickup,1)
        MoneyInputFrame_ClosePopup()
        T.same(s.StaticPopup_Hide,{"PICKUP_MONEY"})
        local amount=21
        H.stub(g,"GetMoney",function() return 20 end)
        H.stub(g,"MoneyInputFrame_GetCopper",function() return amount end)
        local errors=0
        H.stub(g,"UIErrorsFrame",{AddMessage=function() errors=errors+1 end})
        p.PICKUP_MONEY.OnAccept({MoneyInputFrame=b})
        T.eq(errors,1)
        T.eq(s.PickupPlayerMoney,nil)
        amount=20
        p.PICKUP_MONEY.OnAccept({MoneyInputFrame=b})
        T.same(s.PickupPlayerMoney,{20})
    end)
    check("trade decline and personal versus guild repair",function(g,p,s,watch)
        for _,k in ipairs({"BeginTrade","CancelTrade","RepairAllItems","PlaySound","ConfirmLootSlot"}) do watch(k) end
        p.TRADE.OnCancel()
        T.same(s.CancelTrade,{})
        T.eq(s.BeginTrade,nil)
        p.USE_GUILDBANK_REPAIR.OnAccept()
        T.same(s.RepairAllItems,{})
        p.USE_GUILDBANK_REPAIR.OnCancel()
        T.same(s.RepairAllItems,{true})
        p.LOOT_BIND.OnAccept(nil,7)
        T.same(s.ConfirmLootSlot,{7})
    end)
    check("merchant total and refund arguments",function(g,p,s,watch)
        H.stub(g,"MerchantFrame",{price=110,count=3,itemIndex=7,refundBag=0,refundSlot=2,refundItemEquipped=true})
        local d={MoneyFrame={}}
        watch("BuyMerchantItem")
        watch("ContainerRefundItemPurchase",g.C_Container)
        watch("MerchantFrame_ResetRefundItem")
        local stack=CreateFrame("Frame")
        H.stub(g,"StackSplitFrame",stack)
        p.CONFIRM_HIGH_COST_ITEM.OnShow(d)
        T.same(s.MoneyFrame_Update,{d.MoneyFrame,330})
        p.CONFIRM_HIGH_COST_ITEM.OnAccept(d)
        T.same(s.BuyMerchantItem,{7,3})
        p.CONFIRM_REFUND_TOKEN_ITEM.OnAccept(d)
        T.same(s.ContainerRefundItemPurchase,{0,2,true})
        T.eq(stack:IsShown(),false)
        p.CONFIRM_REFUND_MAX_HONOR.OnAccept(d)
        T.same(s.ContainerRefundItemPurchase,{0,2})
        p.CONFIRM_REFUND_MAX_HONOR.OnHide(d)
        T.same(s.MerchantFrame_ResetRefundItem,{})
    end)
    check("mail keeps attachment and letter indices distinct",function(g,p,s,watch)
        H.stub(g,"InboxFrame",{openMailID=6})
        H.stub(g,"OpenMailFrame",{lastTakeAttachment=3,cod=782,money=77})
        for _,k in ipairs({"TakeInboxItem","AutoLootMailItem","DeleteInboxItem","HideUIPanel","RespondMailLockSendItem"}) do watch(k) end
        local d={MoneyFrame={}}
        p.COD_CONFIRMATION.OnShow(d)
        T.same(s.MoneyFrame_Update,{d.MoneyFrame,782})
        p.COD_CONFIRMATION.OnAccept(d)
        T.same(s.TakeInboxItem,{6,3})
        p.COD_CONFIRMATION_AUTO_LOOT.OnAccept(d,5)
        T.same(s.AutoLootMailItem,{5})
        p.CONFIRM_MAIL_ITEM_UNREFUNDABLE.OnCancel(d,{slot=1})
        T.same(s.RespondMailLockSendItem,{1,false})
        p.DELETE_MONEY.OnShow(d)
        T.same(s.MoneyFrame_Update,{d.MoneyFrame,77})
        p.DELETE_MONEY.OnAccept(d)
        T.same(s.DeleteInboxItem,{6})
        T.eq(g.InboxFrame.openMailID,nil)
        T.eq(s.HideUIPanel[1],g.OpenMailFrame)
    end)
    check("pending equipment and lost cursor",function(g,p,s,watch)
        watch("EquipPendingItem")
        watch("CancelPendingEquip")
        local data=client=="era" and 12 or {slot=12}
        local d=CreateFrame("Frame")
        for _,k in ipairs({"EQUIP_BIND","EQUIP_BIND_REFUNDABLE","EQUIP_BIND_TRADEABLE"}) do
            s.EquipPendingItem,s.CancelPendingEquip=nil,nil
            p[k].OnAccept(d,data)
            p[k].OnHide(d,data)
            T.same(s.EquipPendingItem,{12})
            T.same(s.CancelPendingEquip,{12})
        end
        local has=true
        H.stub(g,"CursorHasItem",function() return has end)
        d:Show()
        p.CONFIRM_MERCHANT_TRADE_TIMER_REMOVAL.OnUpdate(d,0)
        T.ok(d:IsShown())
        has=false
        p.CONFIRM_MERCHANT_TRADE_TIMER_REMOVAL.OnUpdate(d,0)
        T.eq(d:IsShown(),false)
    end)
    check("money input commits once on Enter",function(g,p,s,watch)
        watch("DepositGuildBankMoney")
        watch("MoneyInputFrame_ResetMoney")
        local d=CreateFrame("Frame")
        d:Show()
        d.MoneyInputFrame=CreateFrame("Frame",nil,d)
        local box=CreateFrame("EditBox",nil,d.MoneyInputFrame)
        H.stub(g,"MoneyInputFrame_GetCopper",function(f) T.eq(f,d.MoneyInputFrame) return 900 end)
        p.GUILDBANK_DEPOSIT.EditBoxOnEnterPressed(box)
        T.same(s.DepositGuildBankMoney,{900})
        T.eq(d:IsShown(),false)
        p.GUILDBANK_DEPOSIT.OnHide(d)
        T.eq(s.MoneyInputFrame_ResetMoney[1],d.MoneyInputFrame)
    end)
end
for _,client in ipairs({"era","forever"}) do
    local function model(name,fn)
        test("preview gaps: "..client.." "..name,function()
            T.finally(H.snapshot())
            local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,
                level8=true,level9=true,uiSource=H.uiSourceDir(client)})
            st.onUIFailure=function(path) error(path) end
            fn(st)
        end)
    end
    model("split appearances without mutating source entries",function()
        local split={displayTransmogItemsIndividually=true,itemModifiedAppearanceIDs={17,22},title="pair"}
        local single={displayID=5,displayTransmogItemsIndividually=true,itemModifiedAppearanceIDs={1,2}}
        local f={displayInfoEntries={split,single}}
        ModelPreviewFrame_BuildCarousel(f)
        T.eq(#f.carouselEntries,3)
        T.same(f.carouselEntries[1].itemModifiedAppearanceIDs,{17})
        T.same(f.carouselEntries[2].itemModifiedAppearanceIDs,{22})
        T.eq(f.carouselEntries[3],single)
        T.same(split.itemModifiedAppearanceIDs,{17,22})
    end)
    model("scene setup, carousel navigation and forced refresh",function()
        local f=CreateFrame("Frame")
        H.stub(_G,"ModelPreviewFrame",f)
        local scene={CarouselLeftButton=CreateFrame("Button"),CarouselRightButton=CreateFrame("Button")}
        f.Display={ModelScene=scene,Name=f:CreateFontString(nil, nil, "GameFontNormal"),CarouselText=f:CreateFontString(nil, nil, "GameFontNormal")}
        local actor={}
        function actor:SetModelByCreatureDisplayID(id) self.id=id end
        function actor:SetAnimationBlendOperation(value) self.blend=value end
        function scene:ClearScene() self.cleared=true end
        function scene:GetActorByTag(tag) if tag=="item" then return actor end end
        function scene:SetFromModelSceneID(id,force) self.id,self.force=id,force end
        local rows={{creatureDisplayInfoID=21,modelSceneID=8,title="one"},{creatureDisplayInfoID=42,modelSceneID=9,title="two"}}
        ModelPreviewFrame_ShowModels(rows,true,false)
        T.eq(actor.id,21)
        T.eq(scene.force,false)
        T.eq(f.style,"carousel")
        ModelPreviewFrame_MoveCarousel(f,true)
        T.eq(actor.id,42)
        T.eq(f.Display.Name:GetText(),"two")
        T.eq(scene.id,9)
        T.eq(scene.force,true)
        ModelPreviewFrame_MoveCarousel(f,false)
        T.eq(actor.id,21)
        ModelPreviewFrame_OnEvent(f,"UI_MODEL_SCENE_INFO_UPDATED")
        T.eq(f.Display.CarouselText:IsShown(),false)
        T.eq(ModelPreviewFrame_TryHide(),true)
        T.eq(ModelPreviewFrame_TryHide(),false)
        ModelPreviewFrame_OnModelSceneReset()
        T.eq(f.Display.allowZoom,false)
        T.eq(scene.CarouselRightButton:IsShown(),true)
    end)
    model("delayed setup, inset scale and actor offsets",function()
        local scene=CreateFromMixins(ScriptAnimatedModelSceneMixin)
        scene.delayedActions={}
        local n=0
        scene:ExecuteOrDelayUntilSceneSet(function() n=n+1 end)
        function scene:GetRect() return self.ready and 0 or nil end
        function scene:GetCenter() return 10,20 end
        function scene:GetViewInsets() return 0,0,0,0 end
        function scene:GetSize() return 300,400 end
        function scene:GetActiveCamera() return {GetZoomDistance=function() return 2.45 end} end
        function scene:SetFromModelSceneID(id) self.id=id end
        function scene:GetEffectiveScale() return 2 end
        scene:RefreshModelScene()
        T.eq(n,0)
        scene.ready=true
        scene:RefreshModelScene()
        scene:RefreshModelScene()
        T.eq(n,1)
        T.eq(scene.id,343)
        T.ok(math.abs(scene:GetPixelsPerSceneUnit()-2)<0.0001)
        local actor=CreateFromMixins(ScriptAnimatedModelSceneActorMixin)
        actor.baseOffsetX,actor.baseOffsetY,actor.baseOffsetZ=1,2,3
        function actor:GetScale() return 2 end
        function actor:SetPosition(x,y,z) self.pos={x,y,z} end
        scene:SetActorPositionFromPixels(actor,28,56,12)
        T.same(actor.pos,{2,4,6})
        T.same({GetScaledCenter(scene)},{20,40})
        function scene:GetCenter() end
        T.same({GetScaledCenter(scene)},{0,0,true})
    end)
    model("effect fade and finish wait for behaviors",function()
        local scene=CreateFromMixins(ScriptAnimatedModelSceneMixin)
        scene.effectControllers={}
        scene:SetEffectSpeed(2)
        local a=CreateFromMixins(ScriptAnimatedModelSceneActorMixin)
        function a:GetParent() return scene end
        function a:SetAlpha(v) self.alpha=v end
        function a:SetAnimation(_,_,speed) self.speed=speed end
        for _,key in ipairs({"SetModelByFileID","SetPitch","SetRoll","SetScale","SetParticleOverrideScale","SetYaw"}) do
            a[key]=function() end
        end
        local effect={visualScale=1,duration=4,animationSpeed=0,startAlphaFadeDuration=1,endAlphaFadeDuration=1}
        local calls={}
        local ctrl=CreateAndInitFromMixin(ScriptAnimatedEffectControllerMixin,scene,8,nil,nil,
            function(n,c) calls[#calls+1]={n,c} end,function(n,c) calls[#calls+1]={n,c} end)
        function ctrl:GetEffect() return effect end
        function scene:InternalAddEffect() a:SetEffect(effect) return a end
        function scene:ReleaseActor(actor) T.eq(actor,a) end
        ctrl:StartEffect()
        T.eq(a.speed,2)
        T.eq(a.alpha,0)
        ctrl:DeltaUpdate(0.5)
        T.eq(a.alpha,0.5)
        ctrl:DeltaUpdate(0.5)
        ctrl:DeltaUpdate(2.5)
        T.eq(a.alpha,0.5)
        ctrl:BeginBehavior(function() return function() end,10 end)
        ctrl:DeltaUpdate(0.5)
        T.same(calls,{{1,false}})
        ctrl.activeBehaviors[1].finishTime=GetTime()
        ctrl:DeltaUpdate(0)
        T.same(calls,{{1,false},{1,false}})
        T.eq(ctrl:IsActive(),false)
    end)
    model("cancelling delayed and active effects",function(st)
        local scene=CreateFromMixins(ScriptAnimatedModelSceneMixin)
        scene.delayedActions,scene.effectControllers={},{}
        local count=0
        function scene:ReleaseActor() count=count+1 end
        local delayed=scene:AddEffect(3)
        delayed:CancelEffect()
        scene.delayedActions[1]()
        T.eq(scene:HasActiveEffects(),false)
        local calls={}
        local function callback(n,cancelled) calls[#calls+1]={n,cancelled} end
        local ctrl=CreateAndInitFromMixin(ScriptAnimatedEffectControllerMixin,scene,7,nil,nil,callback,callback)
        ctrl.effectStarted,ctrl.actor,ctrl.effectCount=true,{},1
        ctrl.activeBehaviors={{cancelFunction=function() count=count+1 end}}
        scene.effectControllers={ctrl}
        ctrl:CancelEffect()
        T.eq(count,2)
        T.eq(ctrl:IsActive(),false)
        T.eq(scene:HasActiveEffects(),false)
        T.same(calls,{{1,true},{1,true}})
        local active={scene:AddEffect(4)}
        scene.effectControllers=active
        scene:ClearEffects()
        T.eq(#active,1)
        T.eq(scene:HasActiveEffects(),false)
    end)
end
do
    local function pad()
        T.finally(H.snapshot())
        local dir,source=H.uiSourceDir("forever")
        local st=H.stubClient({client=assert(H.clientSurface("forever",".")),widgets=true,gameData=true,
            level8=true,level9=true,uiSource=dir,inspectUISource=dir and function(_,env) source=env end})
        st.onUIFailure=function(path,err) error(path.." "..tostring(err)) end
        return Mixin(CreateFrame("CheckButton"),GamepadActionBarStandardButtonMixin),source or _G
    end
    test("pad button gaps: storage, mouse and pet input",function()
        local b,source=pad()
        b:SetGamepadPageUnitSlotID(7)
        T.eq(b:GetGamepadPageUnitSlotID(),7)
        H.stub(source.GamepadActionBarBindingUtil,"GetGamepadStorageSlotIndexFromPageAndPageUnitSlotID",function(page,id)
            if page==3 and id==7 then return 39 end
        end)
        function b:UpdateAction(force) self.force=force end
        b:UpdatePageableGamepadButtonAction(3)
        T.eq(b:GetID(),39)
        T.eq(b.force,true)
        b:UpdatePageableGamepadButtonAction(2)
        T.eq(b:GetID(),0)
        function b:ApplyExtraButtonStylesForState(state) self.style=state end
        H.stub(source,"SecureActionButton_OnClick",function(_,key,down,press,secure) b.click={key,down,press,secure} end)
        b:OnMouseDown()
        b:TriggerSecureClick("LeftButton",true)
        T.eq(b.style,nil)
        T.same(b.click,{"LeftButton",true,false,true})
        b:TriggerSecureClick("LeftButton",false)
        T.eq(b.style,"NORMAL")
        b:TriggerSecureClick("LeftButton",true)
        T.eq(b.style,"PUSHED")
        T.same(b.click,{"LeftButton",true,true,true})
        Mixin(b,GamepadActionBarPetButtonMixin)
        b:SetID(5)
        H.stub(source,"GetPetActionInfo",function(id) return "pet"..id,true end)
        T.same({b:HasAction()},{"pet5",true})
        H.stub(source,"IsModifiedClick",function() return false end)
        H.stub(source,"CastPetAction",function(id) b.cast=id end)
        b:OnMouseDown()
        b:OnClick("LeftButton",false)
        T.eq(b.cast,5)
        T.eq(b.clickedUsingMouse,false)
    end)
    test("pad button gaps: arrow, known spells and cache cancellation",function()
        local b,source=pad()
        GamepadActionBarButtonFlyoutMixin.OnLoad(b)
        b.Arrow,b.icon,b.Count=b:CreateTexture(),b:CreateTexture(),b:CreateFontString(nil, nil, "GameFontNormal")
        b:SetSize(40,40)
        b.openArrowOffset,b.closedArrowOffset=4,-2
        function b:IsPopupOpen() return self.open end
        b.open=true
        b:SetArrowRotationRadians(math.pi/2)
        T.eq(b:GetArrowRotation(),90)
        T.eq(select(4,b.Arrow:GetPoint()),24)
        b.open=false
        b:OnPopupToggled()
        T.eq(b:GetArrowRotation(),0)
        T.eq(b.Arrow:GetPoint(),"TOP")
        local callbacks,known={},false
        H.stub(source,"SpellEventListener",{AddCallback=function(_,id,fn) callbacks[id]=fn end})
        H.stub(source,"GetFlyoutInfo",function() return nil,nil,2 end)
        H.stub(source,"GetFlyoutSlotInfo",function(_,i) return i,i+10,i==2 or known end)
        function b:Update() self.updated=true end
        b.isFlyoutAction=false
        b:UpdateFlyoutActionInfo(true,6)
        T.eq(b:IsEventRegistered("BAG_UPDATE"),true)
        T.eq(b:GetSingleSpellID(),12)
        callbacks[11]()
        T.eq(b.updated,nil)
        callbacks[12]()
        T.eq(b.updated,true)
        H.stub(C_Spell,"IsActiveSpell",function(id) return id==12 end)
        H.stub(C_Spell,"CancelSpellByID",function(id) b.cancelled=id end)
        T.eq(b:HandleFlyoutClickOverride("LeftButton",true),true)
        T.eq(b.cancelled,12)
        known=true
        b:CacheFlyoutSpellInfo()
        T.eq(b:GetSingleSpellID(),nil)
        T.eq(b:GetActiveSpellID(),12)
        H.stub(C_Spell,"GetSpellTexture",function(id) return 100+id end)
        b:UpdateFlyoutActionIcon()
        T.eq(b.icon:GetTexture(),112)
        H.stub(C_Spell,"IsConsumableSpell",function() return true end)
        H.stub(C_Spell,"GetSpellDisplayCount",function(id) return tostring(id) end)
        b:UpdateCount()
        T.eq(b.Count:GetText(),"11")
        H.stub(C_Spell,"IsSpellUsable",function(id) return id==12,id==11 end)
        H.stub(C_LevelLink,"IsSpellLocked",function(id) return id==11 end)
        H.stub(source.ActionBarActionButtonMixin,"UpdateUsable",function(_,...) b.usability={...} end)
        b:UpdateUsable(9)
        T.same(b.usability,{9,true,false,false})
        H.stub(source,"GetFlyoutSlotInfo",function(_,i) return i,i+20,true end)
        b.updated=nil
        b:CacheFlyoutSpellInfo()
        b:UpdateFlyoutActionInfo(false)
        callbacks[21]()
        callbacks[22]()
        T.eq(b.updated,nil)
        T.eq(b:IsEventRegistered("BAG_UPDATE"),false)
    end)
    test("pad button gaps: shape, channel direction and collapsed size",function()
        local b,source=pad()
        b:SetSize(40,42)
        local function frame(keys)
            local f=CreateFrame("Frame",nil,b)
            for k in keys:gmatch("%S+") do f[k]=f:CreateTexture() end
            return f
        end
        local function offset(f,x,y) f.x,f.y=x,y end
        b.TargetReticleAnimFrame=frame("Highlight Mask Base")
        b.AutoCastOverlay=frame("Corners Mask Shine")
        b.InterruptDisplay=frame("")
        b.InterruptDisplay.Base=frame("Base")
        b.InterruptDisplay.Highlight=frame("Mask HighlightTexture")
        b.InterruptDisplay.Highlight.AnimIn={Translation={SetOffset=offset}}
        b.SpellCastAnimFrame=frame("")
        local fill=frame("CastFill FillMask InnerGlowTexture")
        fill.CastingAnim={CastFillTranslation={SetOffset=offset}}
        b.SpellCastAnimFrame.Fill,b.SpellCastAnimFrame.EndBurst=fill,frame("EndMask GlowRing")
        b.cooldown=CreateFrame("Cooldown",nil,b)
        for k in ("SlotBackground SlotArt IconMask CircleMask SquareMask CircleShadow SquareShadow CooldownFlash "
            .."HighlightTexture SpellHighlightTexture Border Flash RangeIndicator icon"):gmatch("%S+") do b[k]=b:CreateTexture() end
        H.stub(source,"InputDeviceIconSetManager",{GetActiveInputDeviceIconSet=function() return "Shapes" end})
        GamepadActionBarButtonMixin.OnLoad(b)
        b:SetShapeToSquare()
        T.eq(b.SlotArt:GetAtlas(),"gamepad-actionbar-squareslot-generic-dpadleft-normal")
        b.SpellCastAnimFrame:SetupAnimAtlases(false)
        T.eq(fill.CastingAnim.CastFillTranslation.x,40)
        T.eq(fill.FillMask:GetWidth(),50)
        b:SetButtonIndexOnActionBar(6)
        b:SetShapeToCircle()
        T.eq(b.SlotArt:GetAtlas(),"gamepad-actionbar-circleslot-ps-triangle-normal")
        b.SpellCastAnimFrame:SetupAnimAtlases(true)
        T.eq(fill.CastFill:GetWidth(),32)
        T.eq(fill.CastingAnim.CastFillTranslation.x,-40)
        T.eq(fill.CastFill:GetAtlas(),"gamepad-hud-actionbar-channel-fill")
        b:Collapse()
        T.eq(b:IsCollapsed(),true)
        T.eq(fill.CastFill:GetHeight(),36)
        b:Expand()
        T.eq(b.SpellCastAnimFrame.EndBurst.EndMask:GetHeight(),45)
        b.ButtonIcon={SetPressable=function() b.enabled=true end,SetDisabled=function() b.enabled=false end}
        H.stub(source.ActionBarActionButtonMixin,"OnEvent",function() end)
        H.stub(source,"ACTIONBAR_HOTKEY_FONT_COLOR",{GetRGB=function() return .2,.5,.7 end})
        b:OnEvent("ACTION_RANGE_CHECK_UPDATE",7,true,true)
        T.eq(b.enabled,true)
        T.eq(b.RangeIndicator:GetVertexColor(),.2)
        b.isGamepadPossessBarButton=true
        H.stub(source,"UnitExists",function() return false end)
        b:RefreshRange(true,true)
        T.eq(b.enabled,false)
        T.eq(b.RangeIndicator:IsShown(),false)
        b:DisableGameplayFeedback()
        b.Flash:Show()
        T.eq(b.Flash:IsShown(),false)
    end)
end
do
    local function pin(kind)
        T.finally(H.snapshot())
        local st=H.stubClient({client=assert(H.clientSurface("forever",".")),widgets=true,gameData=true,
            level8=true,level9=true,uiSource=H.uiSourceDir("forever")})
        st.onUIFailure=function(path,err) error(path.." "..tostring(err)) end
        local p=Mixin(CreateFrame("Button"),_G[kind or "VignettePinMixin"])
        p.Texture,p.HighlightTexture=p:CreateTexture(),p:CreateTexture()
        function p:GetMap() return self.map end
        p.map={GetMapID=function() return 19 end,RemovePin=function(self,b) self.removed=b end}
        function p:SetPosition(x,y) self.x,self.y=x,y end
        function p:ApplyCurrentAlpha() self:Show() end
        function p:ApplyCurrentScale() self.scaled=true end
        function p:AddIconWidgets() self.widgets=self.iconWidgetSet end
        function p:UseFrameLevelType(key,i) self.levelKey,self.index=key,i end
        function p:IsSuperTrackingExternallyHandled() return true end
        H.stub(C_VignetteInfo,"GetVignettePosition",function(id,map)
            if id=="v" and map==19 then return CreateVector2D(.2,.6),1 end
        end)
        return p,{type=Enum.VignetteType.Normal,name="Rare",objectGUID="npc",vignetteID=42,atlasName="icon",
            inFogOfWar=true,isUnique=true,iconWidgetSet=7,dataProvider={forcedPinHighlightType=5}}
    end
    test("vignette pin gaps: acquisition, tracking, fog and unique visibility",function()
        local p,i=pin()
        T.eq(p:DoesSuperTrackDataMatch(nil),false)
        p.Texture:SetSize(20,30)
        p:OnAcquired("v",i,4)
        T.eq(p:GetSuperTrackAccessorAPIName(),"GetSuperTrackedVignette")
        T.eq(p:GetSuperTrackMutatorAPIName(),"SetSuperTrackedVignette")
        T.eq(p:DoesSuperTrackDataMatch("v"),true)
        T.eq(p:DoesSuperTrackDataMatch("x"),false)
        T.eq(p:GetVignetteName(),"Rare")
        T.eq(p:GetVignetteID(),42)
        T.eq(p:GetObjectGUID(),"npc")
        T.eq(p:GetVignetteGUID(),"v")
        T.eq(p:GetVignetteType(),i.type)
        T.eq(p:IsUnique(),true)
        T.eq(p.widgets,7)
        T.eq(p:GetHighlightType(),5)
        T.eq(p:GetPinHighlightTexture(),p.Texture)
        T.eq(p.levelKey,"PIN_FRAME_LEVEL_VIGNETTE")
        T.eq(p.index,4)
        T.eq(p.HighlightTexture:GetAtlas(),"icon")
        T.eq(p:GetHeight(),p.Texture:GetHeight())
        T.eq(p.Texture:GetAlpha(),140/255)
        p:UpdateFogOfWar({})
        T.eq(p.Texture:GetAlpha(),1)
        T.eq(p.x,.2)
        T.eq(p.y,.6)
        T.eq(p:IsShown(),false)
        p:OnCanvasScaleChanged()
        T.eq(p.scaled,true)
        T.eq(p:IsShown(),false)
        p:UpdatePosition(true)
        T.eq(p:IsShown(),true)
        p:SetAlpha(.04)
        p:UpdatePosition(true)
        T.eq(p:IsShown(),false)
        p.vignetteGUID="missing"
        p:OnCanvasScaleChanged()
        T.eq(p:IsShown(),false)
        p:Remove()
        T.eq(p.map.removed,p)
    end)
    test("vignette pin gaps: quest highlights and tooltip data",function()
        local p,i=pin("VignettePinPOIButtonMixin")
        function p:SetVignette(v) self.id=v end
        function p:SetMapPinInfo(info) self.pinInfo=info end
        function p:ApplyTextures() end
        i.mapPin,i.type,i.rewardQuestID={},Enum.VignetteType.PvPBounty,0
        p:OnAcquired("v",i,3)
        T.eq(p.id,"v")
        T.eq(p.pinInfo,i.mapPin)
        T.eq(p.hasTooltip,true)
        T.eq(p:GetRewardQuestID(),nil)
        T.eq(p:GetHighlightType(),MapPinHighlightType.None)
        i.rewardQuestID=71
        function i.dataProvider:GetBountyInfo() return nil,2,BountyFrameType.ActivityTracker end
        H.stub(C_TaskQuest,"GetQuestInfoByQuestID",function(q) if q==71 then return "Quest",2 end end)
        T.eq(p:GetHighlightType(),MapPinHighlightType.SupertrackedHighlight)
        H.stub(C_VignetteInfo,"GetHealthPercent",function(v) if v=="v" then return .41 end end)
        T.eq(p:GetRemainingHealthPercentageString(),FormatPercentage(.41,true))
        H.stub(_G,"VIGNETTE_SUGGESTED_GROUP_NUM_RANGE","%d to %d")
        H.stub(C_VignetteInfo,"GetRecommendedGroupSize",function(v) if v=="v" then return 2,5 end end)
        T.eq(p:GetRecommendedGroupSizeString(),"2 to 5")
        local title
        H.stub(_G,"GameTooltip_SetTitle",function(_,s) title=s end)
        function p:DisplayPvpBountyTooltip() return false end
        function p:OnLegendPinMouseEnter() self.hover=true end
        function p:OnLegendPinMouseLeave() self.hover=false end
        p:OnMouseEnter()
        T.eq(title,RETRIEVING_DATA)
        T.eq(p.hover,true)
        i.type=Enum.VignetteType.Normal
        p:UpdateTooltip()
        T.eq(title,"Rare")
        p:OnMouseLeave()
        T.eq(p.hover,false)
        T.eq(GameTooltip:IsShown(),false)
    end)
    test("vignette pin gaps: flight rotation, anchors and removal",function()
        local p=pin("FyrakkFlightVignettePinMixin")
        p.Textures={p.Texture}
        p.Texture:SetSize(20,40)
        p.Texture:SetPoint("CENTER",p,"CENTER",5,-10)
        p.Anim={Play=function(self) self.played=true end}
        function p:SetScalingLimits(a,b,c) self.maximum=c end
        p:OnLoad()
        T.eq(p.maximum,1.2)
        T.eq(p.Anim.played,true)
        T.eq(p.Texture.rotationVector.x,.25)
        T.eq(p.Texture.rotationVector.y,.75)
        p.vignetteGUID="v"
        p:UpdatePosition()
        T.eq(p.Texture:GetRotation(),1)
        T.eq(p:IsShown(),true)
        p.SuperTrackGlow,p.SuperTrackMarker=p.Texture,p.HighlightTexture
        function p:IsSuperTracked() return true end
        p:UpdateSuperTrackTextureAnchors()
        T.eq(p.SuperTrackGlow:GetNumPoints(),2)
        T.eq(select(5,p.SuperTrackMarker:GetPoint()),-15)
        p:Remove()
        T.eq(p:IsShown(),false)
        T.eq(p.map.removed,nil)
    end)
end


do
    local function start(client)
        T.finally(H.snapshot())
        local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,
            level8=true,level9=true,uiSource=H.uiSourceDir(client)})
        st.onUIFailure=function(path,err) error(path.." "..tostring(err)) end
        if client=="era" then return end
        local parent=CreateFrame("Frame")
        parent.marks=0
        function parent:MarkDirty() self.marks=self.marks+1 end
        function parent:IsCollapsed() return self.closed end
        function parent:ForceExpand() self.closed=false end
        local module=CreateFrame("Frame",nil,parent,"ObjectiveTrackerModuleTemplate")
        module.events={"PLAYER_LOGIN"}
        function module:InitModule() self.initialized=(self.initialized or 0)+1 end
        module:SetContainer(parent)
        return module,parent
    end
    local function layout(m,list)
        function m:LayoutContents()
            for _,id in ipairs(list) do
                local b=self:GetBlock(id)
                b.height=20
                self:LayoutBlock(b)
            end
        end
    end
    test("tracker module gaps: era has no module template mixin",function()
        start("era")
        T.eq(ObjectiveTrackerModuleMixin,nil)
    end)
    test("tracker module gaps: container event ownership, labels and collapse",function()
        local m,c=start("forever")
        m:SetContainer(c)
        T.eq(m.initialized,1)
        T.ok(m:IsEventRegistered("PLAYER_LOGIN"))
        m:SetHeader("Things")
        T.eq(m.Header.Text:GetText(),"Things")
        m:AddTag("test")
        T.ok(m:MatchesTag("test"))
        T.eq(m:MatchesTag("other"),false)
        T.eq(m:IsDirty(),false)
        T.eq(m:IsCollapsed(),false)
        m.Header.MinimizeButton:Click()
        T.ok(m:IsCollapsed())
        T.eq(m.ContentsFrame:IsShown(),false)
        T.eq(m.Header.MinimizeButton:GetNormalTexture():GetAtlas(),"ui-questtrackerbutton-secondary-expand")
        T.ok(m:IsDirty())
        T.eq(c.marks,1)
        c.closed=true
        m:ForceExpand()
        T.eq(c.closed,false)
        T.eq(m:IsCollapsed(),false)
        T.eq(c.marks,3)
    end)
    test("tracker module gaps: truncation, dirty skip and zero budget release",function()
        local m,c=start("forever")
        local state=ObjectiveTrackerModuleState
        local released=0
        function m:OnFreeBlock() released=released+1 end
        layout(m,{1,2})
        m:SetNeedsFanfare("start")
        T.ok(m:NeedsFanfare("start"))
        T.same({m:Update(54)},{0,true})
        T.eq(m.state,state.NotShown)
        T.eq(released,2)
        T.eq(m:NeedsFanfare("start"),nil)
        T.same({m:Update(55)},{55,true})
        T.eq(m.state,state.ShownPartially)
        T.eq(m:GetExistingBlock(2),nil)
        T.ok(m:HasSkippedBlocks())
        T.same({m:Update(85)},{85,false})
        T.eq(m.state,state.ShownFully)
        T.eq(m.firstBlock.nextBlock,m:GetExistingBlock(2))
        T.eq(m:GetLastBlock(),m:GetExistingBlock(2))
        local count=0
        m:EnumerateActiveBlocks(function() count=count+1 end)
        T.eq(count,2)
        layout(m,{})
        T.same({m:Update(86,true)},{85,false})
        m:MarkDirty()
        T.same({m:Update(86,true)},{0,false})
        T.eq(m.state,state.NoObjectives)
        T.ok(m:IsComplete())
        layout(m,{1})
        m:SetCollapsed(true)
        T.same({m:Update(55)},{25,false})
        T.ok(m:HasContents())
        T.eq(m:GetLastBlock(),m.Header)
        T.same({m:Update(0)},{0,false})
        T.eq(m.state,state.Skipped)
        T.eq(m:IsShown(),false)
    end)
    test("tracker module gaps: cached order survives new inserts and removal",function()
        local m,c=start("forever")
        layout(m,{1,2,3})
        T.eq(m:Update(200),115)
        local b=m:GetExistingBlock(2)
        m:AddBlockToCache(b)
        m:AddBlockToCache(b)
        T.eq(m.numCachedBlocks,1)
        layout(m,{1,4,3})
        T.eq(m:Update(200),145)
        T.eq(m:GetExistingBlock(4).nextBlock,b)
        T.eq(b.nextBlock,m:GetExistingBlock(3))
        m:RemoveBlockFromCache(b)
        T.eq(c.marks,1)
        m:AddBlockToCache(b)
        m:ForceRemoveBlock(b)
        T.eq(m.numCachedBlocks,0)
        T.eq(m:GetExistingBlock(2),nil)
        T.eq(c.marks,2)
        T.eq(m:Update(200),115)
    end)
    test("tracker module gaps: lines, managed decorations and progress reset",function()
        local m=start("forever")
        m:BeginLayout()
        local b,active=m:GetBlock(7)
        T.eq(active,false)
        T.eq(b.parentModule,m)
        T.eq(b:GetParent(),m.ContentsFrame)
        local line=b:AddObjective("x","Collect",nil,false,OBJECTIVE_DASH_STYLE_HIDE,nil,nil,14)
        T.eq(line.Text:GetText(),"Collect")
        T.eq(line.Dash:IsShown(),false)
        T.eq(b.height,18)
        T.eq(line.parentBlock,b)
        T.eq(b:GetExistingLine("x"),line)
        local extra=CreateFrame("Frame")
        extra:SetHeight(7)
        b:AddCustomRegion(extra)
        T.eq(b.height,29)
        local p=b:AddProgressBar(42)
        T.eq(extra.progressBar,p)
        local got
        function p:OnGet(fresh,key) got={fresh,key} end
        T.eq(m:GetProgressBar(extra,9),p)
        T.same(got,{false,9})
        local timer=b:AddTimerBar(10,5)
        T.eq(timer.parentLine,p)
        T.eq(timer.duration,10)
        T.eq(timer.startTime,5)
        local freed=0
        function p:OnFree() freed=freed+1 end
        m:FreeBlock(b)
        T.eq(b:GetExistingLine("x"),nil)
        T.eq(extra:IsShown(),false)
        m:FreeUnusedProgressBars()
        m:FreeUnusedTimerBars()
        T.eq(freed,1)
        T.eq(m.usedProgressBars[extra],nil)
        T.eq(m.usedTimerBars[p],nil)
    end)
    test("tracker module gaps: inherited defaults, highlight pairs and header dispatch",function()
        local m=start("forever")
        for _,owner in ipairs({QuestObjectiveTrackerMixin,CampaignQuestObjectiveTrackerMixin,AchievementObjectiveTrackerMixin}) do
            local copy=CreateFromMixins(owner)
            T.eq(copy:IsDirty(),false)
            T.eq(copy:HasContents(),false)
            T.eq(copy:HasSkippedBlocks(),false)
            T.eq(copy:IsCollapsed(),false)
        end
        local b=m:GetBlock(9)
        b.isHighlighted=true
        local line=b:AddObjective("q","Objective",nil,true,OBJECTIVE_DASH_STYLE_SHOW,OBJECTIVE_TRACKER_COLOR.Normal)
        T.eq(line.Text.colorStyle,OBJECTIVE_TRACKER_COLOR.NormalHighlight)
        T.eq(line.Text.colorStyle.reverse,OBJECTIVE_TRACKER_COLOR.Normal)
        local events={}
        function m:OnBlockHeaderClick(owner,key) T.eq(owner,b); events[#events+1]=key end
        function m:OnBlockHeaderEnter(owner) events[#events+1]=owner.isHighlighted end
        function m:OnBlockHeaderLeave(owner) events[#events+1]=owner.isHighlighted end
        b.HeaderButton:OnEnter()
        b.HeaderButton:OnClick("RightButton")
        b.HeaderButton:OnLeave()
        T.same(events,{true,"RightButton",false})
        line:UpdateModule()
        T.ok(m:IsDirty())
    end)
    test("tracker module gaps: right edge reservation and timer thresholds",function()
        local m=start("forever")
        local b=m:GetBlock(8)
        local settings={template="ObjectiveTrackerLineTemplate",offsetX=-3,offsetY=0}
        local frame=m:GetRightEdgeFrame(settings,5)
        function frame:SetUp(id,width) self.last=id; self:SetWidth(width) end
        T.eq(b:AddRightEdgeFrame(settings,5,20),frame)
        T.eq(frame.last,5)
        T.eq(b.rightEdgeOffset,-23)
        T.eq(b:AddRightEdgeFrame(settings,5,20),nil)
        T.eq(b.rightEdgeOffset,-23)
        m:MarkRightEdgeFramesUnused()
        m:FreeUnusedRightEdgeFrames()
        T.eq(next(m.usedRightEdgeFrames),nil)
        local timer=m:GetTimerBar("sample")
        timer.duration=100
        T.same({timer:GetTextColor(70)},{1,1,1})
        T.same({timer:GetTextColor(0)},{1,0,0})
        local _,green,blue=timer:GetTextColor(50)
        T.eq(green,1)
        T.ok(blue>0 and blue<1)
    end)
    test("tracker module gaps: slide delays, cancellation and additive modifiers",function()
        local m=start("forever")
        layout(m,{1})
        T.eq(m:Update(100),55)
        m:SetHeightModifier("padding",5)
        local result
        function m:OnEndSlide(out,done) result={out,done} end
        m:Slide({travel=20,duration=1,startDelay=.5,endDelay=.5,adjustModule=true})
        T.ok(m:IsSliding())
        T.eq(m:GetHeight(),40)
        m:OnSlideUpdate(1)
        T.eq(m:GetHeight(),50)
        m:OnSlideUpdate(.5)
        T.ok(m:IsSliding())
        m:OnSlideUpdate(.5)
        T.same(result,{false,true})
        T.eq(m:GetHeight(),60)
        T.eq(m:GetScript("OnUpdate"),nil)
        m:Slide({travel=-12,duration=1,adjustModule=true})
        m:OnSlideUpdate(.5)
        T.eq(m:GetHeight(),54)
        m:Hide()
        T.eq(m:IsSliding(),false)
        T.eq(m:GetHeight(),60)
        T.same(result,{true})
    end)
end

local function groupClient(packaged)
    T.finally(H.snapshot())
    -- Load only the event implementations so frame helper spies remain visible to the source sandbox.
    local folder = not packaged and H.uiSourceDir("forever")
    if folder then
        local prefix = "Interface/AddOns/Blizzard_Game/"
        local files = {
            ["Interface/AddOns/Blizzard_SharedXMLBase/Blizzard_SharedXMLBase.toc"]="",
            [prefix.."Blizzard_Game.toc"]="Shared/GameEvent.lua\nShared/EventImplementation.lua\n[Family]/EventImplementation.lua\n[Game]/EventImplementation.lua\n",
            [prefix.."Shared/GameEvent.lua"]="GameEvent = {}",
        }
        for _,kind in ipairs({"Shared","Mainline","Camelot"}) do
            local path = "/Blizzard_Game/"..kind.."/EventImplementation.lua"
            local file = assert(io.open(folder.."/Interface/AddOns"..path) or io.open(folder.."/AddOns"..path) or io.open(folder..path))
            files["Interface/AddOns"..path] = file:read("*a")
            file:close()
        end
        folder = W.tmpTree(files)
    end
    local st = H.stubClient({client=assert(H.clientSurface("forever",".")), widgets=true, gameData=true,
        level8=true, level9=true, uiSource=folder})
    if folder then T.eq(st.installedFrom["GameEvent.HandleGarrisonFollowerTargetSpell"],"blizzard-ui") end
    st.onUIFailure = function(path,err) error(path.." "..tostring(err)) end
    return GameEvent
end

test("event group: dispatch forwards only client payloads to frame and dialog helpers",function()
    local g = groupClient()
    for _,row in ipairs({
        {"GMChatWhisper","GMChatFrame_OnWhisperFromGM","CHAT_MSG_WHISPER",1,2,3,4},
        {"GossipConfirm","GossipConfirmDialog_Show",1,2,3},
        {"GarrisonMissionNpcOpened","ShowGarrisonMissionFrameForFollowerType",1},
        {"GarrisonMissionNpcClosed","HideGarrisonMissionFrames"},
        {"GarrisonShipyardNpcOpened","ShowGarrisonShipyardFrame",1,2,3,4},
        {"GarrisonShipyardNpcClosed","HideGarrisonShipyardFrame"},
        {"GarrisonRecruitmentNpcOpened","ShowGarrisonRecruiterFrame"},
        {"GarrisonTalentNpcOpened","OpenOrderHallTalentUI",1,2,3,4},
        {"GroupInviteConfirmation","UpdateInviteConfirmationDialogs"},
        {"HideHyperlinkTooltip","GameTooltip_HideEventHyperlink"},
        {"InstanceBootStart","ShowInstanceBootDialog"},
        {"InstanceBootStop","HideInstanceBootDialog"},
        {"InstanceLockStart","ShowInstanceLockDialog",true},
        {"InstanceLockWarning","ShowInstanceLockDialog",false},
        {"InstanceLockStop","HideInstanceLockDialog"},
        {"InviteToPartyConfirmation","OnInviteToPartyConfirmation",1,2,3,4},
        {"IslandCompleted","IslandsPartyPoseFrame_TryShow",1,2},
        {"LoadingScreenEnabled","TopBannerManager_LoadingScreenEnabled"},
        {"LoadingScreenDisabled","TopBannerManager_LoadingScreenDisabled"},
        {"NotchedDisplayModeChanged","UpdateUIParentPosition"},
    }) do
        local seen
        H.stub(_G,row[2],function(...) seen={...} end)
        g["Handle"..row[1]]({},"CHAT_MSG_WHISPER",1,2,3,4)
        T.same(seen,{unpack(row,3)},row[1])
    end
end)

test("event group: invite roles, quest session, queue warning, cancel and roster update",function()
    local g = groupClient()
    local flash,roles,shown,quest,hidden,special,updates = 0,nil,nil,nil,nil,nil,0
    H.stub(_G,"FlashClientIcon",function() flash=flash+1 end)
    H.stub(_G,"SocialQueueUtil_GetRelationshipInfo",function(id) return nil,"|cff001122",id=="friend" end)
    H.stub(_G,"StaticPopupSpecial_Show",function(f) special=f end)
    H.stub(_G,"StaticPopupSpecial_Hide",function(f) if special==f then special=nil end end)
    H.stub(_G,"LFGInvitePopup",{})
    H.stub(_G,"LFGInvitePopup_Update",function(...) roles={...} end)
    H.stub(_G,"GetPartyInviteString",function(x,y) return x and not y and "Invite %s" or "Wrong" end)
    H.stub(_G,"WillAcceptInviteRemoveQueues",function() return true end)
    H.stub(_G,"ACCEPTING_INVITE_WILL_REMOVE_QUEUE","Leave queue")
    H.stub(_G,"StaticPopup_Show",function(...) shown={...} end)
    H.stub(_G,"ShowQuestSessionGroupInviteReceivedConfirmation",function(...) quest={...} end)
    H.stub(_G,"StaticPopup_Hide",function(id) hidden=id end)
    g.HandlePartyInviteRequest(nil,nil,"A",true,false,true,false,false,true,"friend",false)
    T.eq(special==LFGInvitePopup,true)
    T.same(roles,{"|cff001122A"..FONT_COLOR_CODE_CLOSE,true,false,true,true,false})
    T.eq(shown,nil)
    g.HandlePartyInviteCancel()
    T.eq(special,nil)
    T.eq(hidden,"PARTY_INVITE")
    g.HandlePartyInviteRequest(nil,nil,"B",false,false,false,true,false,false,"other",true)
    T.same(quest,{"B","Invite B\n\nLeave queue"})
    g.HandlePartyInviteRequest(nil,nil,"C",false,false,false,true,false,false,"other",false)
    T.same(shown,{"PARTY_INVITE","Invite C\n\nLeave queue"})
    T.eq(flash,3)
    local grouped=true
    H.stub(_G,"UpdateRaidAndPartyFrames",function() updates=updates+1 end)
    H.stub(_G,"IsInGroup",function(category) T.eq(category,LE_PARTY_CATEGORY_INSTANCE); return grouped end)
    g.HandleGroupRosterUpdate()
    T.eq(hidden,"PARTY_INVITE")
    grouped=false
    g.HandleGroupRosterUpdate()
    T.eq(hidden,"CONFIRM_LEAVE_INSTANCE_PARTY")
    T.eq(updates,2)
end)

test("event group: packaged Garrison dispatch surfaces missing UI dependencies",function()
    local g = groupClient(true)
    for name, helper in pairs({
        MissionNpcOpened = "ShowGarrisonMissionFrameForFollowerType",
        MissionNpcClosed = "HideGarrisonMissionFrames",
        RecruitmentNpcOpened = "ShowGarrisonRecruiterFrame",
        ShipyardNpcOpened = "ShowGarrisonShipyardFrame",
        ShipyardNpcClosed = "HideGarrisonShipyardFrame",
    }) do
        H.stub(_G,helper,nil)
        T.raises(function() g["HandleGarrison"..name](nil,nil,1) end,helper)
    end
end)

test("event group: follower targeting selects mission, boat and in-progress tabs",function()
    local g = groupClient()
    local selected,landing,tab,mission,list,report
    local frame = {IsShown=function() return true end, HasMission=function() return true end,
        SelectTab=function(_,id) selected=id end}
    local kind = Enum.GarrisonType.Type_6_0_Garrison
    local boat = Enum.GarrisonFollowerType.FollowerType_6_0_Boat
    local temporary,targetMission = true,false
    H.stub(_G,"SpellCanTargetGarrisonFollower",function() return not targetMission end)
    H.stub(_G,"SpellCanTargetGarrisonFollowerAbility",function() return false end)
    H.stub(_G,"SpellCanTargetGarrisonMission",function() return targetMission end)
    H.stub(_G,"GetFollowerTypeIDFromSpell",function() return boat end)
    H.stub(_G,"GarrisonFollowerOptions",{[boat]={missionFrame="TestFollowerFrame",garrisonType=kind}})
    H.stub(_G,"TestFollowerFrame",frame)
    H.stub(C_Garrison,"TargetSpellHasFollowerTemporaryAbility",function() return temporary end)
    H.stub(C_Garrison,"GetLandingPageGarrisonType",function() return kind end)
    H.stub(C_Garrison,"HasGarrison",function(id) return id==kind end)
    H.stub(_G,"PanelTemplates_GetSelectedTab",function() return 0 end)
    H.stub(_G,"ShowGarrisonLandingPage",function(id) landing=id end)
    H.stub(_G,"GarrisonLandingPageTab_SetTab",function(t) tab=t end)
    H.stub(_G,"GarrisonLandingPageTab3",3)
    H.stub(_G,"GarrisonLandingPageTab1",1)
    g.HandleGarrisonFollowerTargetSpell()
    T.eq(selected,nil)
    temporary=false
    g.HandleGarrisonFollowerTargetSpell()
    T.eq(selected,2)
    frame.IsShown=function() return false end
    g.HandleGarrisonFollowerTargetSpell()
    T.eq(landing,kind)
    T.eq(tab,3)
    targetMission=true
    H.stub(_G,"Garrison_LoadUI",function() return true end)
    H.stub(_G,"GarrisonMissionFrame",{IsShown=function() return true end,MissionTab={MissionList={Tab2=2}}})
    H.stub(_G,"GarrisonMissionFrame_SelectTab",function(t) mission=t end)
    H.stub(_G,"GarrisonMissionListTab_SetTab",function(t) list=t end)
    g.HandleGarrisonFollowerTargetSpell()
    T.eq(mission,1)
    T.eq(list,2)
    GarrisonMissionFrame.IsShown=function() return false end
    H.stub(_G,"GarrisonLandingPageReport",{InProgress=11})
    H.stub(_G,"GarrisonLandingPageReport_SetTab",function(t) report=t end)
    g.HandleGarrisonFollowerTargetSpell()
    T.eq(tab,1)
    T.eq(report,11)
end)

test("event group: mouse focus respects sticky descendants, modifier and ping release",function()
    local g = groupClient()
    local pings,closed,cleared={},0,0
    local region = {HandlesGlobalMouseEvent=function() return true end}
    local box = {IsShown=function() return true end}
    H.stub(_G,"GetMouseFoci",function() return {region} end)
    H.stub(_G,"GetBindingKey",function() return GetConvertedKeyOrButton("LeftButton") end)
    H.stub(C_Ping,"TogglePingListener",function(down) pings[#pings+1]=down end)
    H.stub(_G,"UIDropDownMenu_HandleGlobalMouseEvent",function() closed=closed+1 end)
    H.stub(_G,"GetCurrentKeyBoardFocus",function() return {ClearFocus=function() cleared=cleared+1 end} end)
    H.stub(_G,"DoesAncestryInclude",function(parent,child) return parent==box and child==region end)
    H.stub(EventRegistry,"TriggerEvent",function(_,key,req) if key=="UI.QueryStickyFocusFrames" then req:AddFrame(box) end end)
    H.stub(_G,"IsModifierKeyDown",function() return false end)
    g.HandleGlobalMouseEvent(nil,"GLOBAL_MOUSE_DOWN","LeftButton")
    g.HandleGlobalMouseEvent(nil,"GLOBAL_MOUSE_UP","LeftButton")
    T.same(pings,{true,false})
    T.eq(closed,0)
    T.eq(cleared,0)
    region.HandlesGlobalMouseEvent=nil
    box.IsShown=function() return false end
    g.HandleGlobalMouseEvent(nil,"GLOBAL_MOUSE_DOWN","LeftButton")
    T.eq(cleared,1)
    T.eq(closed,1)
    H.stub(_G,"IsModifierKeyDown",function() return true end)
    g.HandleGlobalMouseEvent(nil,"GLOBAL_MOUSE_DOWN","LeftButton")
    T.eq(cleared,1)
end)

test("event group: heirloom queue and targeting, loot quality, macro, reset and LFG availability",function()
    local g = groupClient()
    local dispatcher,opened,shown,blocked,message,enabled={},0
    H.stub(_G,"CollectionsJournal",false)
    g.HandleHeirloomsUpdated(dispatcher,nil,7,"NEW")
    g.HandleHeirloomsUpdated(dispatcher,nil,8,"UPGRADED")
    H.stub(_G,"CollectionsJournal",{})
    g.HandleHeirloomsUpdated(dispatcher,nil,9,"NEW")
    T.same(dispatcher.newHeirlooms,{[7]=true})
    H.stub(_G,"ShowHeirloomsJournalToClosestUpgradeablePage",function() opened=opened+1 end)
    H.stub(_G,"DISALLOW_FRAME_TOGGLING",true)
    g.HandleHeirloomUpgradeTargetingChanged(nil,nil,true)
    H.stub(_G,"DISALLOW_FRAME_TOGGLING",false)
    g.HandleHeirloomUpgradeTargetingChanged(nil,nil,false)
    g.HandleHeirloomUpgradeTargetingChanged(nil,nil,true)
    T.eq(opened,1)
    H.stub(_G,"StaticPopup_Show",function(...) shown={...} end)
    H.stub(_G,"GetLootSlotInfo",function() return 1,"Gloves",1,nil,3 end)
    H.stub(ColorManager,"GetColorDataForItemQuality",function(q) if q==3 then return {hex="|cff0070dd"} end end)
    g.HandleLootBindConfirm(nil,nil,6)
    T.same(shown,{"LOOT_BIND","|cff0070ddGloves|r",nil,6})
    H.stub(_G,"AddonTooltip_ActionBlocked",function(name) blocked=name end)
    g.HandleMacroActionForbidden(nil,nil,"Example")
    T.same(shown,{"MACRO_ACTION_FORBIDDEN"})
    T.eq(blocked,"Example")
    H.stub(ChatFrameUtil,"AddSystemMessage",function(msg) message=msg end)
    H.stub(_G,"SecondsToTime",function(seconds,_,count) return seconds.."/"..count end)
    g.HandleInstanceResetWarning(nil,nil,"Reset in %s",30)
    T.eq(message,"Reset in 30/1")
    H.stub(C_LFGInfo,"IsGroupFinderEnabled",function() return false end)
    H.stub(_G,"SetLookingForGroupUIAvailable",function(value) enabled=value end)
    g.HandleLFGEnabledStateChanged()
    T.eq(enabled,false)
end)

for _,client in ipairs({"era","forever"}) do
    local label="time controls gaps: "..client.." "
    local function start()
        T.finally(H.snapshot())
        local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,
            level8=true,level9=true,uiSource=H.uiSourceDir(client)})
        st.onUIFailure=function(path) error("time controls source failed: "..path) end
        T.eq(rawget(_G,"TimeManagerClockButton"),nil)
        T.eq(rawget(_G,"StopwatchFrame"),nil)
        H.clock(st,{precise=true})
        st.frameStep=H.FRAME_STEP
        return st
    end
    test(label.."alarm controls persist minutes and switch between 12 and 24 hours",function()
        local st=start()
        SetCVar("timeMgrUseMilitaryTime","0")
        SetCVar("timeMgrAlarmTime","785")
        local f=TimeManagerFrame
        T.eq(f:IsShown(),false)
        T.eq(#st.queue,1)
        TimeManagerClockButton:Click()
        T.eq(f:IsShown(),true)
        local alarm=f.AlarmTimeFrame
        T.eq(alarm.HourDropdown:GetWidth(),client=="era" and 50 or 60)
        T.eq(alarm.AMPMDropdown:GetWidth(),client=="era" and 60 or 65)
        T.eq(#alarm.HourDropdown:GetMenuDescription().elements,12)
        T.eq(#alarm.MinuteDropdown:GetMenuDescription().elements,12)
        alarm.MinuteDropdown:Pick(4)
        T.eq(tonumber(GetCVar("timeMgrAlarmTime")),795)
        alarm.AMPMDropdown:Pick(1)
        alarm.HourDropdown:Pick(3)
        T.eq(tonumber(GetCVar("timeMgrAlarmTime")),195)
        TimeManagerMilitaryTimeCheck:Click()
        T.eq(GetCVar("timeMgrUseMilitaryTime"),"1")
        T.eq(#alarm.HourDropdown:GetMenuDescription().elements,24)
        T.eq(alarm.AMPMDropdown:IsShown(),false)
        TimeManagerLocalTimeCheck:Click()
        T.eq(GetCVar("timeMgrUseLocalTime"),"1")
        local box=TimeManagerAlarmMessageEditBox
        box:SetFocus()
        box:SetText("Break")
        box:GetScript("OnEnterPressed")(box)
        T.eq(GetCVar("timeMgrAlarmMessage"),"Break")
        TimeManagerFrameCloseButton:Click()
        T.eq(f:IsShown(),false)
    end)
    test(label.."midnight warning, alarm and dismissal restore the clock",function()
        local st=start()
        st.now=86400 -- 23:59:59, virtual midnight at GetTime 1
        SetCVar("timeMgrAlarmTime","0")
        SetCVar("timeMgrAlarmEnabled","0")
        SetCVar("timeMgrUseLocalTime","0")
        SetCVar("showMinimapClock","0")
        local clock=TimeManagerClockButton
        TimeManagerAlarmEnabledButton:Click()
        T.eq(TimeManager_ShouldCheckAlarm(),true)
        T.eq(clock.warningTime,1440-2/60)
        TimeManager_CheckAlarm(58)
        TimeManager_CheckAlarm(1)
        T.eq(clock.checkAlarmWarning,false)
        T.eq(select(2,st.advance(1)),nil)
        T.eq(TimeManager_IsAlarmFiring(),true)
        T.eq(TimeManager_ShouldCheckAlarm(),false)
        T.eq(clock:IsShown(),true)
        if client=="forever" then
            T.eq(clock:GetFrameLevel(),11)
            T.eq(TimeManagerAlarmFiredTexture:IsShown(),false)
        end
        clock:Click()
        T.eq(TimeManager_IsAlarmFiring(),false)
        T.eq(clock:IsShown(),client=="forever")
    end)
    test(label.."stopwatch follows play, hide, pause, reset and slash countdown",function()
        local st=start()
        local frame=StopwatchFrame
        T.eq(frame:IsShown(),false)
        SlashCmdList.STOPWATCH("1:05")
        T.eq(frame:IsShown(),true)
        T.eq(TimeManagerStopwatchCheck:GetChecked(),true)
        T.eq(StopwatchTicker.timer,65)
        StopwatchPlayPauseButton:Click()
        T.eq(Stopwatch_IsPlaying(),true)
        T.eq(select(2,st.advance(1)),nil)
        T.eq(StopwatchTicker.timer,64)
        StopwatchCloseButton:Click()
        T.eq(TimeManagerStopwatchCheck:GetChecked(),false)
        T.eq(select(2,st.advance(1)),nil)
        T.eq(StopwatchTicker.timer,client=="era" and 64 or 63)
        SlashCmdList.STOPWATCH(SLASH_STOPWATCH_PARAM_PAUSE1)
        T.eq(Stopwatch_IsPlaying(),false)
        StopwatchResetButton:Click()
        T.eq(StopwatchTicker.timer,0)
        T.eq(StopwatchTicker.reverse,false)
        T.eq(StopwatchTabFrame:GetAlpha(),0)
    end)
    test(label.."drag handlers and saved stopwatch position round trip",function()
        start()
        local f=StopwatchFrame
        BlizzardStopwatchOptions={position={x=180,y=210}}
        local event=f:GetScript("OnEvent")
        event(f,"ADDON_LOADED","Blizzard_TimeManager")
        local point,_,relative,x,y=f:GetPoint()
        T.eq(point,"CENTER")
        T.eq(relative,"BOTTOMLEFT")
        T.eq(x,180)
        T.eq(y,210)
        T.ok(f:IsUserPlaced())
        f:GetScript("OnMouseDown")(f)
        T.eq(f:GetScript("OnUpdate"),nil)
        f:GetScript("OnDragStart")(f)
        f:GetScript("OnDragStop")(f)
        T.eq(type(f:GetScript("OnUpdate")),"function")
        f:SetUserPlaced(true)
        local cx,cy=f:GetCenter()
        event(f,"PLAYER_LOGOUT")
        T.same(BlizzardStopwatchOptions.position,{x=cx,y=cy})
        T.eq(f:IsUserPlaced(),false)
        event(f,"PLAYER_LOGOUT")
        T.eq(BlizzardStopwatchOptions.position,nil)
    end)
end

for _,client in ipairs({"era","forever"}) do
    local label="edit dialog gaps: "..client.." "
    local function start()
        T.finally(H.snapshot())
        local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,
            level8=true,level9=true,uiSource=H.uiSourceDir(client)})
        st.onUIFailure=function(path) error("edit dialog source failed: "..path) end
        local m,t=EditModeManagerFrame,Enum.EditModeLayoutType
        m.layoutInfo={layouts={{layoutName="Shared",layoutType=t.Account,systems={}},
            {layoutName="Solo",layoutType=t.Character,systems={}}},activeLayout=1}
        m:UpdateLayoutCounts(m.layoutInfo.layouts)
        st.capi.set({editMode={rejectedNames={Rejected=true},layoutStrings={sample=m.layoutInfo.layouts[1]}}})
        return m,t,st
    end
    test(label.."layout replay validates pairs before replacing valid data",function()
        local m,t,st=start()
        T.raises(function() st.capi.set({editMode={layoutStrings={sample="bad"}}}) end,"layoutStrings")
        T.raises(function() st.capi.set({editMode={rejectedNames={Rejected=1}}}) end,"rejectedNames")
        m:ShowImportLayoutDialog()
        local d=EditModeImportLayoutDialog
        d:GetImportEditBox():SetText("sample")
        T.eq(d:GetLayoutInfo().layoutName,"Shared")
        d:GetEditBox():SetText("Rejected")
        T.eq(d:CanAccept(),false)
        d:GetEditBox():SetText("Copy")
        T.eq(d:CanAccept(),true)
        T.eq(C_EditMode.ConvertLayoutInfoToString(d:GetLayoutInfo()),"sample")
    end)
    test(label.."unknown layout encodings report missing evidence",function()
        local m,_,st=start()
        local chosen={}
        st.onChosen=function(name) chosen[#chosen+1]=name end
        T.eq(C_EditMode.ConvertLayoutInfoToString(m.layoutInfo.layouts[2]),"")
        T.eq(select("#",C_EditMode.ConvertStringToLayoutInfo("unknown")),0)
        T.same(chosen,{"C_EditMode.ConvertLayoutInfoToString","C_EditMode.ConvertStringToLayoutInfo"})
    end)
    test(label.."unsaved changes has no name, accept or scope controls",function()
        start()
        local d=EditModeUnsavedChangesDialog
        T.eq(d:GetEditBox(),nil)
        T.eq(d:GetAcceptButton(),nil)
        T.eq(d:GetCharacterSpecificButton(),nil)
        T.ok(d.SaveAndProceedButton and d.ProceedButton and d.CancelButton)
    end)
    test(label.."new layout validates names, preserves scope and cancels on manager exit",function()
        local m,t=start()
        local d=EditModeLayoutDialog
        local cancelled=0
        EventRegistry:RegisterCallback("EditMode.NewLayoutCancel",function() cancelled=cancelled+1 end)
        m:ShowNewLayoutDialog(m.layoutInfo.layouts[2])
        T.eq(d:GetLayoutManager(),m)
        T.eq(d:IsShown(),true)
        T.eq(d:GetHeight(),150)
        T.eq(d:GetDesiredLayoutType(),t.Character)
        local box=d:GetEditBox()
        for _,name in ipairs({"  ","Shared","Rejected"}) do box:SetText(name); T.eq(d:CanAccept(),false) end
        box:SetText("Other")
        T.eq(d:CanAccept(),true)
        d:GetCharacterSpecificButton():SetControlChecked(false)
        T.eq(d:GetDesiredLayoutType(),t.Account)
        EventRegistry:TriggerEvent("EditMode.Exit")
        T.eq(d:IsShown(),false)
        T.eq(cancelled,1)
        EventRegistry:TriggerEvent("EditMode.Exit")
        T.eq(cancelled,1)
    end)
    test(label.."rename and delete dispatch to the selected layout",function()
        local m=start()
        local d=EditModeLayoutDialog
        local renamed,deleted
        m.RenameLayout=function(_,index,name) renamed={index,name} end
        m.DeleteLayout=function(_,index) deleted=index end
        m:ShowRenameLayoutDialog(2,m.layoutInfo.layouts[2])
        -- Neither client's rename mode sets useLayoutNameForEditBox.
        T.eq(d:GetEditBoxText(),"")
        T.eq(d:GetHeight(),130)
        T.eq(d:CanAccept(),false)
        local box=d:GetEditBox()
        box:GetScript("OnEnterPressed")(box)
        T.eq(renamed,nil)
        box:SetText("Fresh")
        box:GetScript("OnEnterPressed")(box)
        T.same(renamed,{2,"Fresh"})
        T.eq(d:IsShown(),false)
        m:ShowDeleteLayoutDialog(1,m.layoutInfo.layouts[1])
        T.eq(d:GetHeight(),120)
        T.eq(d:GetEditBox():IsShown(),false)
        d:GetAcceptButton():Click()
        T.eq(deleted,1)
        T.eq(d:IsShown(),false)
    end)
    test(label.."import rejects invalid text, ignores repeats and clears stale names",function()
        local m,t=start()
        local info,decoded,accepted={systems={}},0
        H.stub(C_EditMode,"ConvertStringToLayoutInfo",function(text)
            decoded=decoded+1
            if text=="layout" then return info end
        end)
        m.ImportLayout=function(_,layout,kind,name) accepted={layout,kind,name} end
        m:ShowImportLayoutDialog()
        local d=EditModeImportLayoutDialog
        T.eq(d:GetHeight(),370)
        local box=d:GetImportEditBox()
        box:SetText("bad")
        T.eq(d:GetEditBox():IsEnabled(),false)
        box:SetText("layout")
        T.eq(d:GetLayoutInfo(),info)
        T.eq(d:GetEditBox():IsEnabled(),true)
        d:GetEditBox():SetText("New")
        local count=decoded
        d:OnImportTextChanged(box,true)
        T.eq(decoded,count)
        T.eq(d:GetEditBoxText(),"New")
        box:SetText("bad")
        T.eq(d:GetEditBoxText(),"")
        T.eq(d:CanAccept(),false)
        box:SetText("layout")
        d:GetEditBox():SetText("Copy")
        d:GetAcceptButton():Click()
        T.same(accepted,{info,t.Account,"Copy"})
    end)
    test(label.."unsaved switch waits for saved event and unsubscribes after proceeding",function()
        local m=start()
        local d=EditModeUnsavedChangesDialog
        local called={}
        m.SaveLayoutChanges=function() called[#called+1]="save" end
        m.SelectLayout=function(_,index) called[#called+1]=index end
        m:ShowRevertWarningDialog(2)
        T.eq(d:HasPendingSelectedLayout(),true)
        T.eq(d.ProceedButton:GetText(),HUD_EDIT_MODE_SWITCH)
        d.SaveAndProceedButton:Click()
        T.same(called,{"save"})
        EventRegistry:TriggerEvent("EditMode.SavedLayouts")
        T.same(called,{"save",2})
        T.eq(d:IsShown(),false)
        T.eq(d:HasPendingSelectedLayout(),false)
        EventRegistry:TriggerEvent("EditMode.SavedLayouts")
        T.same(called,{"save",2})
    end)
    test(label.."dropdown separates presets by interface and warns before a dirty switch",function()
        local m,t=start()
        m.layoutInfo.layouts[3]={layoutType=t.Preset,layoutName="Wrong interface",interfaceStyle=999}
        m.hasActiveChanges=true
        m:UpdateDropdownOptions()
        local drop=m.LayoutDropdown
        T.ok(drop:Pick("Solo"))
        T.eq(EditModeUnsavedChangesDialog:HasPendingSelectedLayout(),true)
        T.eq(EditModeUnsavedChangesDialog.selectedLayoutIndex,2)
        EditModeUnsavedChangesDialog.CancelButton:Click()
        T.eq(EditModeUnsavedChangesDialog:HasPendingSelectedLayout(),false)
        local found=false
        for _,e in ipairs(drop:GetMenuDescription().elements) do
            if e.text==HUD_EDIT_MODE_PRESET_LAYOUT:format("Wrong interface") then found=true end
        end
        T.eq(found,client=="era")
    end)
end

do
    local label="poi button gaps: forever "
    local function start()
        T.finally(H.snapshot())
        local st=H.stubClient({client=assert(H.clientSurface("forever",".")),widgets=true,gameData=true,
            level8=true,level9=true,uiSource=H.uiSourceDir("forever")})
        st.onUIFailure=function(path) error("POI source failed: "..path) end
        return st.character.state()
    end
    local function theme()
        return {outerGlow="outer",underlay="under",
            button={icon="icon",normal="normal",pressed="pressed",highlight="highlight"},
            buttonSelected={icon="selectedIcon",normal="selectedNormal",pressed="selectedPressed",highlight="selectedHighlight"}}
    end
    test(label.."quest theme follows selection, then resets before pool reuse",function()
        local state=start()
        state.quests={{id=42,title="Quest",theme={mapPinInfo=theme()}}}
        local owner=Mixin(CreateFrame("Frame"),POIButtonOwnerMixin)
        local created=0
        owner:Init(function() created=created+1 end,true)
        SetCVar("questPOI","0")
        T.eq(owner:GetButtonForQuest(42,POIButtonUtil.Style.QuestInProgress),nil)
        SetCVar("questPOI","1")
        local b=owner:GetButtonForQuest(42,POIButtonUtil.Style.QuestInProgress)
        T.eq(created,1)
        T.eq(b:GetQuestID(),42)
        T.eq(b.NormalTexture:GetAtlas(),"normal")
        T.eq(b.Display.Icon:GetAtlas(),"icon")
        T.eq(b.UnderlayAtlas:GetAtlas(),"under")
        C_SuperTrack.SetSuperTrackedQuestID(42)
        owner:SelectSuperTrackedButton()
        T.eq(b.Display.Icon:GetAtlas(),"selectedIcon")
        T.eq(b.PushedTexture:GetAtlas(),"selectedPressed")
        T.eq(b.Glow:IsShown(),true)
        owner:ResetUsage()
        T.eq(b:GetQuestID(),nil)
        T.eq(b:GetMapPinInfo(),nil)
        T.eq(b:IsShown(),false)
        local c=owner:GetButtonForTrackable(1,7)
        T.eq(c,b)
        T.eq(created,1)
        T.eq(owner:FindButtonByTrackable(1,7),c)
        T.eq(c.NormalTexture:GetAtlas(),"waypoint-mappin-minimap-untracked")
        owner:HideAllButtons()
        T.eq(owner.buttonPool:GetNumActive(),0)
    end)
    test(label.."highlight manager orders replacement, ignores duplicates and clears on leave",function()
        start()
        local events={}
        EventRegistry:RegisterCallback("SetHighlightedQuestPOI",function(_,id) events[#events+1]=id end)
        EventRegistry:RegisterCallback("ClearHighlightedQuestPOI",function(_,id) events[#events+1]=-id end)
        local parent=CreateFrame("Frame")
        parent.useHighlightManager=true
        local b=CreateFrame("Button",nil,parent,"POIButtonTemplate")
        b:SetQuestID(7)
        b:OnEnter()
        b:OnEnter()
        b:EvaluateManagedHighlight()
        T.eq(b.HighlightTexture:IsShown(),true)
        POIButtonHighlightManager:SetHighlight(9)
        T.eq(POIButtonHighlightManager:GetQuestID(),9)
        b:OnLeave()
        T.eq(POIButtonHighlightManager:HasHighlight(),false)
        T.same(events,{7,-7,9,-9})
    end)
    test(label.."disabled quest alpha, press offset, watch and map ping",function()
        local state=start()
        state.quests={{id=31,title="Quest"}}
        local b=CreateFrame("Button",nil,UIParent,"POIButtonTemplate")
        b:SetQuestID(31)
        b:SetStyle(POIButtonUtil.Style.QuestDisabled)
        b:UpdateButtonStyle()
        T.eq(b.NormalTexture:GetAlpha(),0)
        T.eq(b.Display.Icon:GetAtlas(),"QuestSharing-QuestLog-Padlock")
        b:SetStyle(POIButtonUtil.Style.QuestInProgress)
        b:UpdateButtonStyle()
        T.eq(b.NormalTexture:GetAlpha(),1)
        b.Display:SetIconShown(false)
        b:OnMouseDown()
        local _,_,_,x,y=b.Glow:GetPoint()
        T.eq(x,1)
        T.eq(y,-1)
        b:OnMouseUp()
        local ping
        EventRegistry:RegisterCallback("MapCanvas.PingQuestID",function(_,id) ping=id end)
        b:SetPingWorldMap(true)
        b:Click("LeftButton")
        T.eq(ping,31)
        T.eq(state.quests[1].watched,true)
        T.eq(C_SuperTrack.GetSuperTrackedQuestID(),31)
    end)
    test(label.."event locks, click tracking, visibility callbacks and clearing",function()
        start()
        local b=CreateFrame("Button",nil,UIParent,"POIButtonTemplate")
        b:SetStyle(POIButtonUtil.Style.AreaPOI)
        b:SetAreaPOIInfo({areaPoiID=22,isCurrentEvent=true,isLocked=true,atlasName="event"})
        b:UpdateButtonStyle()
        T.eq(b:GetButtonType(),POIButtonUtil.Type.AreaPOI)
        T.eq(b.Display.Icon:GetAtlas(),"event")
        T.eq(b.Display.Icon:GetScale(),.72)
        T.eq(b.Display.LockIcon:GetAtlas(),"ui-eventpoi-lock")
        T.eq(b.Display.SubTypeIcon:IsShown(),true)
        b:Show()
        b:Click("RightButton")
        T.eq(C_SuperTrack.GetSuperTrackedMapPin(),nil)
        b:Click("LeftButton")
        local kind,id=C_SuperTrack.GetSuperTrackedMapPin()
        T.eq(kind,Enum.SuperTrackingMapPinType.AreaPOI)
        T.eq(id,22)
        EventRegistry:TriggerEvent("Supertracking.OnChanged")
        T.eq(b:IsSuperTracked(),true)
        b:Click("LeftButton")
        T.eq(C_SuperTrack.GetSuperTrackedMapPin(),nil)
        b:Hide()
        EventRegistry:TriggerEvent("Supertracking.OnChanged")
        T.eq(b:IsSelected(),true)
        b:SetAreaPOIInfo({areaPoiID=23})
        b:UpdateSelected()
        T.eq(b.Display.LockIcon:IsShown(),false)
        T.eq(b.Display.SubTypeIcon:IsShown(),false)
        T.eq(b.Display.Icon:GetAtlas(),"UI-EventPoi-Horn-big")
    end)
    test(label.."vignette inherits selection and forwards a supplied tracker",function()
        start()
        local b=CreateFrame("Button",nil,UIParent,"VignettePinPOIButtonTemplate")
        b:SetMapPinInfo(theme())
        b:SetVignette("example")
        b:ApplyTextures()
        T.eq(b:GetButtonType(),POIButtonUtil.Type.Vignette)
        T.eq(b.Display.Icon:GetAtlas(),"icon")
        local tracker={id="example",GetSuperTrackedVignette=function(self) return self.id end}
        b:OnSuperTrackingChanged(tracker)
        T.eq(b.NormalTexture:GetAtlas(),"selectedNormal")
        T.eq(b:GetPinHighlightTexture(),b:GetNormalTexture())
        b:SetPinScale(2)
        b.Display:SetTextureSize(12,15)
        T.eq(b.Display.Icon:GetWidth(),24)
        T.eq(b.Display.Icon:GetHeight(),30)
    end)
end

for _,client in ipairs({"era","forever"}) do
    local label="advanced settings gaps: "..client.." "
    local function start()
        T.finally(H.snapshot())
        local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,
            level8=true,level9=true,uiSource=H.uiSourceDir(client)})
        st.onUIFailure=function(path) error("advanced settings source failed: "..path) end
    end
    test(label.."restart notice follows the selected text language",function()
        start()
        local template="SettingsLanguageRestartNeededTemplate"
        local i=Settings.CreateElementInitializer(template,{textLocaleOriginal="enUS"})
        local f=CreateFrame("Frame",nil,UIParent,template)
        f.GetElementData=function() return i end
        if not f.cbrHandles then f:OnLoad() end
        f:Init(i)
        SetCVar("textLocale","deDE")
        f:EvaluateState()
        T.eq(f.RestartNeeded:IsShown(),true)
        T.eq(f.RestartNeeded:GetAtlas(),"lang-alert-deDE")
        T.eq(f.RestartNeeded:GetScale(),.5)
        SetCVar("textLocale","enUS")
        f:EvaluateState()
        T.eq(f.RestartNeeded:IsShown(),false)
        f:Release()
        T.ok(f.cbrHandles:IsEmpty())
    end)
    test(label.."quality tabs switch, reset on category changes and release handles",function()
        start()
        local f=CreateFrame("EventFrame",nil,UIParent,"SettingsAdvancedQualitySectionTemplate")
        local i={data={settings={id=1},raidSettings={id=2}},GetExtent=function() return 242 end}
        f.GetElementData=function() return i end
        local seen={}
        local function init(self,settings,raid,handles)
            seen[settings.id]={raid,handles==f.cbrHandles}
        end
        f.BaseQualityControls.Init,f.RaidQualityControls.Init=init,init
        if not f.tabsGroup then f:OnLoad() end
        f:Init(i)
        T.same(seen,{{false,true},{true,true}})
        T.eq(f:CalculateHeight(),242)
        T.eq(f.BaseQualityControls:IsShown(),true)
        T.eq(f.RaidQualityControls:IsShown(),false)
        f.tabsGroup:SelectAtIndex(2)
        T.eq(f.RaidQualityControls:IsShown(),true)
        T.eq(f.BaseQualityControls:IsShown(),false)
        EventRegistry:TriggerEvent("Settings.CategoryChanged")
        T.eq(f.BaseQualityControls:IsShown(),true)
        f:Release(i)
        T.ok(f.cbrHandles:IsEmpty())
    end)
    test(label.."sliders anchor tooltips and count separate checkbox narration",function()
        start()
        for index,template in ipairs({"SettingsAdvancedSliderTemplate","SettingsAdvancedWideCheckboxSliderTemplate"}) do
            local f=CreateFrame("Frame",nil,UIParent,template)
            f:OnLoad()
            local slider=f.SliderWithSteppers.Slider
            T.eq(f.tooltipAnchorParent,f.SliderWithSteppers)
            T.eq(f.tooltipXOffset,-40)
            T.eq(slider:GetScript("OnLeave"),slider.OnLeave)
            if client=="forever" then
                T.eq(f:GetNarrationControlCount(),index)
                f:SetNarrationDescription("quality")
                T.eq(slider:NarrationGetDescription(),"quality")
                f:SetNarrationIndexInfo("Graphics",2,4)
                if index==2 then
                    T.eq(f.settingsSliderNarrationIndexString,"Graphics "..NARRATION_INDEX_INFO_FORMAT:format(3,4))
                    local count=0
                    f.Checkbox:SetScript("OnClick",function() count=count+1 end)
                    f:GetScript("OnMouseUp")(f)
                    f.Checkbox:Disable()
                    f:GetScript("OnMouseUp")(f)
                    T.eq(count,1)
                end
            end
        end
    end)
    test(label.."keybinding headers expand, size, mark seen and release prefaced rows",function()
        start()
        local f=CreateFrame("EventFrame",nil,UIParent,"SettingsKeybindingSectionTemplate")
        local seen=0
        local i=CreateKeybindingSectionInitializer("Test",{{prefaceText="BACK"},{prefaceText="NEXT"}},nil,false)
        T.eq(i:GetExtent(),25)
        if client=="forever" then
            T.eq(i:IsNewTagShown(),false)
            i.MarkBindingsAsSeen=function() seen=seen+1 end
        end
        f.GetElementData=function() return i end
        if not f.bindingsPool then f:OnLoad() end
        f:Init(i)
        T.eq(f.Button.Text:GetText(),"Test")
        T.eq(f:GetHeight(),25)
        T.eq(f.Controls[1].text:GetText(),BACK)
        T.eq(f.Controls[2]:IsShown(),false)
        f.Button:Click()
        T.eq(f.Controls[1]:IsShown(),true)
        T.eq(f.Button.Right:GetAtlas(),"Options_ListExpand_Right_Expanded")
        T.eq(f:GetHeight(),95)
        T.eq(seen,client=="forever" and 1 or 0)
        f:Release(i)
        T.eq(f.prefacePool:GetNumActive(),0)
    end)
    test(label.."pooled keybinding rows use Settings buttons and receive the binding index",function()
        start()
        local f=CreateFrame("EventFrame",nil,UIParent,"SettingsKeybindingSectionTemplate")
        local i=CreateKeybindingSectionInitializer("Test",{{},{7,"JUMP"}},nil,true)
        f.GetElementData=function() return i end
        if not f.bindingsPool then f:OnLoad() end
        local index,released
        H.stub(KeyBindingFrameBindingTemplateMixin,"Init",function(self,data) index=data.data.bindingIndex end)
        H.stub(KeyBindingFrameBindingTemplateMixin,"Release",function() released=true end)
        f:Init(i)
        T.eq(f.spacerPool:GetNumActive(),1)
        T.eq(index,7)
        local row=f.Controls[2]
        T.eq(row.Button1.SlotIndex,1)
        T.eq(row.Button2.SlotIndex,2)
        row.Button1:SetSelected(true)
        T.eq(row.Button1.SelectedHighlight:IsShown(),true)
        T.eq(row.Button1:GetHighlightTexture():GetAlpha(),0)
        row.Button1:SetSelected(false)
        T.eq(row.Button1.SelectedHighlight:IsShown(),false)
        T.eq(row:GetParent(),f)
        f:Release(i)
        T.eq(released,true)
        T.eq(f.bindingsPool:GetNumActive(),0)
    end)
end

for _,client in ipairs({"era","forever"}) do
    local label="settings registrar gaps: "..client.." "
    local function start()
        T.finally(H.snapshot())
        local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,
            level8=true,level9=true,uiSource=H.uiSourceDir(client)})
        st.onUIFailure=function(path) error("settings source failed: "..path) end
    end
    test(label.."queue waits for both events and then permits nested registration",function()
        start()
        local calls={}
        local function record(key) return function() calls[#calls+1]=key end end
        local r={OnLoad=SettingsRegistrar.OnLoad,AddRegistrant=SettingsRegistrar.AddRegistrant}
        H.stub(C_SettingsUtil,"NotifySettingsLoaded",record("loaded"))
        r:OnLoad()
        r:AddRegistrant(function() record("a")(); r:AddRegistrant(record("inside")) end)
        r:AddRegistrant(record("b"))
        T.eq(#r.registrants,2)
        EventRegistry:TriggerEvent("PLAYER_ENTERING_WORLD")
        T.eq(#calls,0)
        EventRegistry:TriggerEvent("VARIABLES_LOADED")
        EventRegistry:TriggerEvent("VARIABLES_LOADED")
        r:AddRegistrant(record("late"))
        T.same(calls,{"a","inside","b","loaded","late"})
    end)
    test(label.."glue screen runs immediately without allocating a queue",function()
        start()
        H.stub(C_Glue,"IsOnGlueScreen",function() return true end)
        local r,called={},0
        SettingsRegistrar.OnLoad(r)
        SettingsRegistrar.AddRegistrant(r,function() called=called+1 end)
        T.eq(r.registrants,nil)
        T.eq(called,1)
    end)
    test(label.."checkbox updates the dropdown and detaches on release",function()
        start()
        local cat=Settings.RegisterVerticalLayoutCategory("Test")
        local values={toggle=false,mode=1}
        local toggle=Settings.RegisterAddOnSetting(cat,"CT_TOGGLE","toggle",values,"boolean","Toggle",false)
        local mode=Settings.RegisterAddOnSetting(cat,"CT_MODE","mode",values,"number","Mode",1)
        local function options() return {{value=1,label="One",text="One",controlType=Settings.ControlType.Radio}} end
        local i=CreateSettingsCheckboxDropdownInitializer(toggle,"Toggle","hint",mode,options,"Mode","choose")
        local row=CreateFrame("Frame",nil,UIParent,"SettingsCheckboxDropdownControlTemplate")
        row.GetElementData=function() return i end
        if not row.Control then row:OnLoad() end
        row:Init(i)
        if client=="forever" then T.eq(SettingsCheckboxMixin.NarrationNavigationShouldSkipTooltips(row.Checkbox),true) end
        T.eq(row:GetSettings()[1],toggle)
        T.eq(row:GetSettings()[2],mode)
        T.eq(row.Control.Dropdown:IsEnabled(),false)
        row.Checkbox:Click()
        T.eq(toggle:GetValue(),true)
        T.eq(row.Control.Dropdown:IsEnabled(),true)
        toggle:SetValue(false)
        T.eq(row.Checkbox:GetChecked(),false)
        row:Release()
        T.eq(row.Checkbox:GetScript("OnClick"),nil)
        T.ok(row.cbrHandles:IsEmpty())
    end)
    if client=="forever" then
        test(label.."gamepad dropdown bindings require a checked row",function()
            start()
            local hits,checked={},false
            local function hit(s) return function() hits[#hits+1]=s end end
            local row={Checkbox={GetChecked=function() return checked end,Click=function() checked=not checked end},
                Control={IncrementButton={Click=hit("+")},DecrementButton={Click=hit("-")},
                    Dropdown={MouseDown=hit("down"),MouseUp=hit("up")}}}
            H.stub(SmartNavigation,"GetCurrentButton",function() return row end)
            local keys=SettingsCheckboxDropdownControlMixin.bindingGroup.promptedBindingsByKey
            for _,key in ipairs({GAMEPAD_DPAD_RIGHT,GAMEPAD_FACE_TOP,GAMEPAD_FACE_BOTTOM,
                GAMEPAD_DPAD_RIGHT,GAMEPAD_DPAD_LEFT,GAMEPAD_FACE_TOP}) do
                keys[key][1]:TriggerBinding(1,true)
            end
            T.same(hits,{"+","-","down","up"})
        end)
    end
    test(label.."audio language follows text locale until release",function()
        start()
        local cat=Settings.RegisterVerticalLayoutCategory("Language")
        SetCVar("textLocale","enUS")
        local text=Settings.RegisterCVarSetting(cat,"textLocale",Settings.VarType.String,"Text")
        local audio=Settings.RegisterAddOnSetting(cat,"CT_AUDIO","name",{name="enUS"},"string","Audio","enUS")
        local function locales() return {{value="enUS",text="English"},{value="deDE",text="Deutsch"}} end
        local i=Settings.CreateControlInitializer("SettingsAudioLocaleTemplate",audio,locales,"Audio")
        local row=CreateFrame("Frame",nil,UIParent,"SettingsAudioLocaleTemplate")
        row.GetElementData=function() return i end
        if not row.Control then row:OnLoad() end
        row:Init(i)
        text:SetValue("deDE")
        T.eq(audio:GetValue(),"deDE")
        row:Release()
        text:SetValue("enUS")
        T.eq(audio:GetValue(),"deDE")
    end)
    test(label.."advanced tooltip anchor and language selection atlas",function()
        start()
        local advanced=CreateFrame("Frame",nil,UIParent,"SettingsAdvancedDropdownTemplate")
        advanced:OnLoad()
        T.eq(advanced.tooltipAnchorParent,advanced.Control)
        T.eq(advanced.tooltipAnchoring,"ANCHOR_TOPLEFT")
        T.eq(advanced.tooltipXOffset,-40)
        T.eq(advanced.Control.Dropdown:GetScript("OnEnter"),advanced.Control.Dropdown.OnEnter)
        local d=CreateFrame("DropdownButton",nil,UIParent,"SettingsLanguageDropdownTemplate")
        d:OnLoad()
        T.eq(d.Text:IsShown(),false)
        local cat=Settings.RegisterVerticalLayoutCategory("Language")
        local setting=Settings.RegisterAddOnSetting(cat,"CT_LANG","name",{name="deDE"},"string","Language","enUS")
        local frame={Control={Dropdown=d}}
        local function locales() return {{value="enUS",text="English"},{value="deDE",text="Deutsch"}} end
        SettingsLanguageDropdownControlMixin.SetupDropdownMenu(frame,d,setting,locales)
        T.ok(setting:HasCommitFlag(Settings.CommitFlag.KioskProtected))
        T.eq(frame.forceSteppersHidden,true)
        T.eq(d.Language:GetAtlas(),LocaleUtil.GetLanguageAtlas("deDE"))
        setting:SetValue("enUS")
        d:GenerateMenu()
        T.eq(d.Language:GetAtlas(),LocaleUtil.GetLanguageAtlas("enUS"))
        d:Disable()
        d:OnButtonStateChanged()
        T.eq(d.Background:GetAtlas(),"common-dropdown-c-button-disabled")
    end)
end

for _,client in ipairs({"era","forever"}) do
    local label="lfg listing gaps: "..client.." "
    local function listing()
        T.finally(H.snapshot())
        local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,
            level8=true,level9=true,uiSource=H.uiSourceDir(client)})
        st.onUIFailure=function(path) error("listing source failed: "..path) end
        local function activity(name,category,group)
            return {fullName=name,shortName=name,categoryID=category,groupFinderActivityGroupID=group,
                minLevelSuggestion=0,maxLevelSuggestion=0,maxNumPlayers=5,orderIndex=1}
        end
        st.character.state().lfg={authenticated=true,categories={[2]={name="Dungeons",autoChooseActivity=false},
            [120]={name="Custom",autoChooseActivity=true}},groups={[3]={name="Instances",categoryID=2,orderIndex=1}},
            activities={[11]=activity("A",2,3),[12]=activity("B",2,3),[21]=activity("C",120,0)},
            savedRoles={tank=true,healer=false,dps=false}}
        local f=LFGListingFrame
        LFGParentFrame:Show()
        f:Show()
        st.fireEvent=function(event,...)
            for _,b in ipairs({f,f.PostButton,f.BackButton,f.GroupRoleButtons.RolePollButton}) do
                if b:IsEventRegistered(event) then b:GetScript("OnEvent")(b,event,...) end
            end
            return 1
        end
        return f
    end
    test(label.."category, activity group, solo roles and back",function()
        local f=listing()
        T.eq(f.viewState,1)
        T.eq(f.SoloRoleButtons.Tank.CheckButton:GetChecked(),true)
        f.SoloRoleButtons.Healer:Click()
        T.eq(C_LFGListRoles.GetRoles().healer,true)
        f.SoloRoleButtons.Tank:Click()
        f.SoloRoleButtons.Healer:Click()
        T.eq(C_LFGListRoles.GetRoles().tank,false)
        T.eq(f.SoloRoleButtons.Healer.CheckButton:GetChecked(),true)
        T.eq(f.BackButton:IsEnabled(),false)
        f.CategoryView.CategoryButtons[1]:Click()
        T.eq(f:GetCategorySelection(),2)
        T.eq(f.viewState,2)
        f:ToggleActivity(88,false,true)
        T.eq(f.selectedActivities,0)
        f:ToggleActivity(11,false,true)
        T.eq(f:IsAnyActivityForActivityGroupSelected(3),true)
        T.eq(f:AreAllActivitiesForActivityGroupSelected(3),false)
        f:SetAllActivitiesForActivityGroup(3,true,true)
        T.eq(f.selectedActivities,2)
        T.eq(f:AreAllActivitiesSelected(),true)
        T.eq(f.dirty,true)
        f.BackButton:Click()
        T.eq(f:GetCategorySelection(),nil)
        T.eq(f.dirty,false)
    end)
    test(label.."activity provider, group checks and filtered rows",function()
        local f=listing()
        f:Show()
        f:SetCategorySelection(2)
        local nodes=f.ActivityView.ScrollBox:GetDataProvider():GetRootNode():GetNodes()
        local group=nodes[#nodes]
        T.eq(group:GetData().activityGroupID,3)
        T.eq(#group:GetNodes(),2)
        T.eq(group:GetNodes()[1]:GetData().name,"A")
        local row=CreateFrame("Frame",nil,f.ActivityView,"LFGListingActivityRowTemplate")
        LFGListingActivityView_InitActivityGroupButton(row,group:GetData(),false)
        T.eq(row.CheckButton:GetChecked(),false)
        f:SetActivity(11,true,false,true)
        LFGListingActivityView_InitActivityGroupButton(row,group:GetData(),false)
        T.eq(row.CheckButton:GetChecked(),true)
        LFGListingActivityView_InitActivityButton(row,group:GetNodes()[1]:GetData())
        T.eq(row.NameButton.Name:GetText(),"A")
        T.eq(row.Level:IsShown(),true)
        f:ActivityFiltersChanged()
        T.eq(f:IsActivitySelected(11),false)
    end)
    test(label.."only the registered listing box follows clear and copy",function()
        local edit=listing().ActivityView.Comment.EditBox
        local other=CreateFrame("EditBox")
        other:SetText("Separate")
        StoreSecureReference("LFGListingComment",other)
        StoreSecureReference("Unrelated",edit)
        edit:SetText("Draft")
        C_LFGList.ClearCreationTextFields()
        T.eq(edit:GetText(),"")
        T.eq(other:GetText(),"Separate")
        edit:SetText("Script")
        edit:GetScript("OnTextChanged")(edit,false)
        T.ok(C_LFGList.CreateListing({activityIDs={11}}))
        T.eq(C_LFGList.GetActiveEntryInfo().comment,"")
        edit:SetText("Second")
        edit:GetScript("OnTextChanged")(edit,true)
        T.ok(C_LFGList.UpdateListing({activityIDs={11}}))
        C_LFGList.ClearCreationTextFields()
        C_LFGList.CopyActiveEntryInfoToCreationFields()
        T.eq(edit:GetText(),"Second")
        T.eq(other:GetText(),"Separate")
    end)
    test(label.."custom comment gates post, active listing reloads and unlists",function()
        local f=listing()
        f:SetCategorySelection(120)
        T.eq(f:IsActivitySelected(21),true)
        if client=="forever" then
            LFGListingActivityView_OnPlayStyleSelectedInternal(f.ActivityView,Enum.LFGEntryGeneralPlaystyle.Learning)
        end
        local edit=f.ActivityView.Comment.EditBox
        f:SetDirty(true)
        T.eq(f.PostButton:IsEnabled(),false)
        edit:SetText("Welcome")
        edit:GetScript("OnTextChanged")(edit,true)
        T.eq(f.PostButton:IsEnabled(),true)
        f.NewPlayerFriendlyButton:Click()
        f.PostButton:Click()
        local entry=C_LFGList.GetActiveEntryInfo()
        T.eq(entry.activityIDs[1],21)
        T.eq(entry.comment,"Welcome")
        T.eq(entry.newPlayerFriendly,true)
        T.eq(LFGParentFrame.selectedTab,2)
        T.eq(f.dirty,false)
        T.eq(f.BackButton:GetText(),LFG_LIST_UNLIST)
        f.BackButton:Click()
        T.eq(C_LFGList.HasActiveEntryInfo(),false)
    end)
end

for _,client in ipairs({"era","forever"}) do
    local label="portrait gaps: "..client.." "
    local function start()
        T.finally(H.snapshot())
        local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,
            level8=true,level9=true,uiSource=H.uiSourceDir(client)})
        st.onUIFailure=function(path) error("portrait source failed: "..path) end
        return st.character.state()
    end
    test(label.."shared and inherited panels use their own title and offsets",function()
        start()
        for _,template in ipairs({"DefaultPanelBaseTemplate","PortraitFrameBaseTemplate","PortraitFrameTemplate"}) do
            local f=CreateFrame("Frame",nil,UIParent,template)
            local title=client=="era" and template=="PortraitFrameTemplate" and f.TitleText or f.TitleContainer.TitleText
            T.eq(f:GetTitleText(),title)
            f:SetTitle("Inventory")
            T.eq(title:GetText(),"Inventory")
            f:SetTitleFormatted("Bag %d",4)
            T.eq(title:GetText(),"Bag 4")
            f:SetTitleColor(CreateColor(.1,.2,.3,.4))
            T.same({title:GetTextColor()},{26/255,.2,77/255,.4})
            f:SetTitleMaxLinesAndHeight(2,21)
            T.eq(title:GetMaxLines(),2)
            T.eq(title:GetHeight(),21)
            f:SetTitleOffsets()
            T.eq(select(4,f.TitleContainer:GetPointByName("TOPLEFT")),58)
            T.eq(select(4,f.TitleContainer:GetPointByName("TOPRIGHT")),-24)
            f:SetTitleOffsets(7,-8)
            T.eq(select(4,f.TitleContainer:GetPointByName("TOPLEFT")),7)
            T.eq(select(4,f.TitleContainer:GetPointByName("TOPRIGHT")),-8)
        end
    end)
    test(label.."class fallback, specialization, player and bag portraits",function()
        local state=start()
        local f=CreateFrame("Frame",nil,UIParent,"PortraitFrameBaseTemplate")
        local p=f:GetPortrait()
        T.eq(p,f.PortraitContainer.portrait)
        f:SetPortraitToClassIcon("mAgE")
        local left,right,bottom,top=unpack(CLASS_ICON_TCOORDS.MAGE)
        T.same({p:GetTexCoord()},{left,bottom,left,top,right,bottom,right,top})
        state.talents={tabs={}}
        f:SetPortraitToSpecIcon()
        T.eq(f:HasPortraitTexture(),"Interface/TargetingFrame/UI-Classes-Circles")
        T.eq(select(1,p:GetTexCoord()),CLASS_ICON_TCOORDS[select(2,UnitClass("player"))][1])
        state.talents={selectedSpec=1,tabs={{id=1,name="Fire",icon=888}}}
        f:SetPortraitToSpecIcon()
        T.eq(f:HasPortraitTexture(),888)
        T.same({p:GetTexCoord()},{0,0,0,1,1,0,1,1})
        f:SetPortraitToUnit("player")
        T.eq(state.portraits[p].unit,"player")
        state.bags[1]={slots={},item={texture=999}}
        f:SetPortraitToBag(1)
        T.eq(f:HasPortraitTexture(),999)
    end)
    test(label.."portrait visibility, position and optional panel layers",function()
        start()
        local f=CreateFrame("Frame",nil,UIParent,"PortraitFrameTemplate")
        local p=f:GetPortrait()
        f:SetPortraitTextureSizeAndOffset(28,5,-6)
        T.same({p:GetSize()},{28,28})
        T.eq(select(2,p:GetPointByName("TOPLEFT")),f)
        T.same({select(4,p:GetPointByName("TOPLEFT"))},{5,-6})
        f:SetPortraitShown(false)
        T.eq(p:IsShown(),false)
        f:SetPortraitShown(true)
        f:SetPortraitAtlasRaw("UI-Frame-Portrait-2x",true)
        T.eq(p:GetAtlas(),"UI-Frame-Portrait-2x")
        f:SetFrameLevelsFromBaseLevel(22)
        T.eq(f.NineSlice:GetFrameLevel(),522)
        T.eq(f.PortraitContainer:GetFrameLevel(),422)
        T.eq(f.TitleContainer:GetFrameLevel(),532)
        T.eq(f.CloseButton:GetFrameLevel(),532)
        local base=CreateFrame("Frame",nil,UIParent,"PortraitFrameBaseTemplate")
        base:SetFrameLevelsFromBaseLevel(10)
        T.eq(base.TitleContainer:GetFrameLevel(),520)
        local atlas="UI-Frame-DiamondMetal-CornerTopLeft"
        NineSliceUtil.AddLayout("SamplePanel",{TopLeftCorner={atlas=atlas,x=-4,y=3}})
        base:SetBorder("SamplePanel")
        T.eq(base.NineSlice.TopLeftCorner:GetAtlas(),atlas)
        T.same({select(4,base.NineSlice.TopLeftCorner:GetPoint())},{-4,3})
    end)
    if client=="era" then
        test(label.."high resolution classic edge atlas selection",function()
            start()
            C_CVar.SetCVar("useHighResolutionUITextures","1")
            local f=CreateFrame("Frame",nil,UIParent,"PortraitFrameTemplate")
            T.eq(f.PortraitFrame:GetAtlas(),"UI-Frame-Portrait-2x")
            T.eq(f.TopBorder:GetAtlas(),"_UI-Frame-TittleTile2x")
            T.eq(f.RightBorder:GetAtlas(),"!UI-Frame-RightTile2x")
            C_CVar.SetCVar("useHighResolutionUITextures","0")
            f.RightBorder:SetAtlas("original")
            f:OnLoad()
            T.eq(f.RightBorder:GetAtlas(),"original")
        end)
    else
        test(label.."flat panel background colors reset all four sections",function()
            start()
            local f=CreateFrame("Frame",nil,UIParent,"PortraitFrameFlatTemplate")
            local bg=f.Bg
            local bottom,top
            function bg.BottomEdge:SetColorTexture(...) bottom={...} end
            function bg.TopSection:SetColorTexture(...) top={...} end
            f:SetBackgroundColor(CreateColor(.2,.3,.4,.5))
            T.same({bg.BottomLeft:GetVertexColor()},{.2,77/255,.4,128/255})
            T.same({bg.BottomRight:GetVertexColor()},{.2,77/255,.4,128/255})
            T.same(bottom,{.2,.3,.4,.5})
            T.same(top,bottom)
            f:SetBackgroundColor()
            T.same(top,{PANEL_BACKGROUND_COLOR:GetRGBA()})
            T.same(bottom,top)
        end)
    end
end

for _, client in ipairs({ "era", "forever" }) do
    local function scrollList()
        T.finally(H.snapshot())
        local st = H.stubClient({client=assert(H.clientSurface(client,".")), widgets=true, gameData=true, clock={},
            level8=true, level9=true, uiSource=H.uiSourceDir(client)})
        return CreateFrame("Frame",nil,UIParent,"WowScrollBoxList"), st
    end
    local function linearBox(horizontal)
        local _,st=scrollList()
        st.onUIFailure=function(path) error("scroll base failed at "..path) end
        local box=CreateFrame("Frame",nil,UIParent,"WowScrollBox")
        box:SetSize(80,80)
        local first=CreateFrame("Frame",nil,box)
        local second=CreateFrame("Frame",nil,box)
        first:SetSize(40,40)
        second:SetSize(120,120)
        first.scrollable,second.scrollable=true,true
        local view=CreateScrollBoxLinearView(2,3,4,5,7)
        view:SetHorizontal(horizontal)
        box:Init(view)
        return box,view,first,second
    end
    local label="scroll base gaps: "..client.." "
    test(label.."linear children reparent and preserve offset when extents change",function()
        local box,view,first,second=linearBox(false)
        T.eq(first:GetParent(),box:GetScrollTarget())
        T.eq(second:GetParent(),first:GetParent())
        T.eq(#view:GetFrames(),2)
        T.eq(view:GetPanExtent(),47)
        T.eq(select(5,second:GetPointByName("TOPLEFT")),-47)
        box:FullUpdate(true)
        T.eq(box:GetDerivedExtent(),172)
        T.eq(box:GetDerivedScrollRange(),92)
        box:SetScrollPercentage(.5,true)
        T.eq(box:GetDerivedScrollOffset(),46)
        T.eq(select(5,box:GetScrollTarget():GetPointByName("TOPLEFT")),44)
        second:SetHeight(212)
        box:FullUpdate(true)
        T.eq(box:GetDerivedExtent(),264)
        T.eq(box:GetScrollPercentage(),.25)
        T.eq(box:GetDerivedScrollOffset(),46)
        second:SetHeight(10)
        box:FullUpdate(true)
        T.eq(box:GetScrollPercentage(),0)
        T.eq(box:HasScrollableExtent(),false)
    end)
    test(label.."deferred updates coalesce and restore the size script",function()
        local box,view=linearBox(false)
        local layouts,sizes=0,0
        local handler=box:GetScript("OnSizeChanged")
        box:RegisterCallback("OnLayout",function()
            layouts=layouts+1
            T.eq(box:GetScript("OnSizeChanged"),nil)
        end,box)
        box:RegisterCallback("OnSizeChanged",function(_,w,h,pct)
            T.eq(w,80)
            T.eq(h,80)
            T.eq(pct,80/172)
            sizes=sizes+1
        end,box)
        box:FullUpdate(false)
        box:FullUpdate(false)
        T.eq(layouts,0)
        box:GetScript("OnUpdate")(box,.02)
        T.eq(layouts,1)
        T.eq(box:GetScript("OnUpdate"),nil)
        T.eq(box:GetScript("OnSizeChanged"),handler)
        box:FullUpdate(false)
        box:FullUpdate(true)
        T.eq(box:GetScript("OnUpdate"),nil)
        T.eq(layouts,2)
        box:OnScrollTargetSizeChanged()
        T.eq(layouts,3)
        box:OnSizeChanged(80,80)
        T.eq(layouts,4)
        T.eq(sizes,1)
    end)
    test(label.."horizontal scrolling, directional movement and shadows",function()
        local box,view,first,second=linearBox(true)
        box:FullUpdate(true)
        T.eq(box:GetDerivedExtent(),176)
        T.eq(select(4,second:GetPointByName("TOPLEFT")),47)
        box:SetUpperShadowAtlas("upper")
        box:SetLowerShadowAtlas("lower")
        box:SetShadowsFrameLevel(12)
        box:SetShadowsScale(.75)
        T.eq(box:GetUpperShadowTexture():GetAtlas(),"upper")
        T.eq(box:GetLowerShadowTexture():GetAtlas(),"lower")
        T.eq(box.Shadows:GetFrameLevel(),12)
        T.eq(box.Shadows:GetScale(),.75)
        box:ScrollInDirection(.25,1)
        T.eq(box:GetScrollPercentage(),.25)
        T.eq(select(4,box:GetScrollTarget():GetPointByName("TOPLEFT")),-20)
        T.ok(box:GetUpperShadowTexture():IsShown())
        T.ok(box:GetLowerShadowTexture():IsShown())
        box:SetScrollPercentageInternal(2)
        T.eq(box:GetScrollPercentage(),1)
        T.eq(box:GetLowerShadowTexture():IsShown(),false)
        box:ScrollToFrame(second,1,true)
        T.eq(box:GetDerivedScrollOffset(),47)
        box:SetAlignmentOverlapIgnored(true)
        box:ScrollToFrame(second,.5,true)
        T.eq(box:GetDerivedScrollOffset(),67)
        box:SetUpdateLocked(true)
        box:SetScrollPercentageInternal(.5)
        T.eq(select(4,box:GetScrollTarget():GetPointByName("TOPLEFT")),-63)
        box:SetUpdateLocked(false)
        box:Update()
        T.eq(select(4,box:GetScrollTarget():GetPointByName("TOPLEFT")),-44)
        local fade={}
        function box:SetAlphaGradient(index,vector) fade[index]=vector.x end
        box:SetEdgeFadeLength(12)
        box:ApplyEdgeFade(-1,.5,2)
        T.same(fade,{[0]=0,6,12})
    end)
    test("scroll list: "..client.." alignment, nearest visibility and reverse subranges", function()
        local s,st = scrollList()
        local source = st.installedFrom["ScrollBoxListMixin.ScrollToNearest"] == "blizzard-ui"
        T.eq(st.installedFrom["ScrollBoxListMixin.ScrollToElementData"],source and "blizzard-ui" or "fake_scrolllist.lua")
        local v = CreateScrollBoxListLinearView()
        v:SetElementExtent(10)
        v:SetPadding(2,2,0,0,2)
        local dp = CreateDataProvider({"a","b","c","d","e","f"})
        if source then
            -- Isolate list dispatch from partially loaded view dependencies.
            v = {GetExtentUntil=function(_,_,i) return (i-1)*12 end, GetElementExtent=function() return 10 end,
                PrepareScrollToElementData=function() end, PrepareScrollToElementDataByPredicate=function() end,
                IsScrollToDataIndexSafe=function() return true end,
                ReverseEnumerateDataProvider=function(_,a,b) return CreateTableReverseEnumerator({"a","b","c","d","e","f"},a,b) end,
                ReverseEnumerateDataProviderEntireRange=function() return dp:ReverseEnumerate() end}
            s.GetView=function() return v end
            s.GetUpperPadding=function() return 2 end
            s.FindElementData=function(_,i) return dp:Find(i) end
            s.FindElementDataIndex=function(_,d) return dp:FindIndex(d) end
            s.FindElementDataIndexByPredicate=function(_,p) return dp:FindIndexByPredicate(p) end
        else
            local stock = SettingsPanel.Container.SettingsList.ScrollBox
            T.eq(stock.ScrollToNearest == ScrollBoxListMixin.ScrollToNearest,true)
            s:SetHeight(30)
            s:Init(v)
            s:SetDataProvider(dp)
            s:ScrollToNearest(6)
            s:Update()
            T.eq(select(5,s:GetScrollTarget():GetPointByName("TOPLEFT")),42)
            local p
            s:Interpolate(.25,function(value) p=value end)
            T.eq(s:GetScrollInterpolator():GetInterpolateTo(),.25)
            T.eq(p > .25 and p < s:GetScrollPercentage(),true)
            for i=1,5 do st.advance(.03) end
            T.eq(p,.25)
            T.eq(s:GetScrollInterpolator():GetInterpolateTo(),nil)
        end
        local pos = 0
        s.GetDerivedScrollOffset=function() return pos end
        s.GetVisibleExtent=function() return 30 end
        s.ScrollToOffset=function(_,off) pos=off end
        T.eq(s:IsScrollToDataIndexSafe(),true)
        T.eq(s:ScrollToElementDataIndex(4),"d")
        T.eq(pos,28)
        s:ScrollToNearest(4)
        T.eq(pos,28)
        s:ScrollToNearest(6)
        T.eq(pos,42)
        s:ScrollToNearest(2)
        T.eq(pos,14)
        T.eq(s:ScrollToElementData("e",0,3),"e")
        T.eq(pos,47)
        T.eq(s:ScrollToElementDataByPredicate(function(d) return d=="c" end,1),"c")
        T.eq(pos,6)
        T.eq(s:ScrollToElementDataIndex(99),nil)
        local rev = ""
        for i,d in s:ReverseEnumerateDataProvider(2,4) do rev = rev..i..d end
        T.eq(rev,"4d3c2b")
        for _,d in s:ReverseEnumerateDataProviderEntireRange() do rev = rev..d end
        T.eq(rev,"4d3c2bfedcba")
        s.ScrollToElementDataByPredicate=function(_,_,align,arg) T.eq(align,-1); T.eq(arg,true); pos=99 end
        s:ScrollToNearestByPredicate(function() end,7,true)
        T.eq(pos,99)
    end)
    test("scroll list: "..client.." axes, wheel snap, interpolation and overlap", function()
        local s = scrollList()
        local row = CreateFrame("Frame",nil,UIParent)
        row:SetPoint("TOPLEFT",UIParent,"TOPLEFT",12,-20)
        row:SetSize(40,50)
        s:SetHorizontal(false)
        T.eq(s:GetFrameExtent(row),50)
        T.eq(s:SelectPointComponent(row),-20)
        T.eq(s:GetUpper(row),row:GetTop())
        s:SetHorizontal(true)
        s:SetFrameExtent(row,80)
        T.eq(row:GetWidth(),80)
        T.eq(s:GetLower(row),row:GetRight())
        T.eq(s:SelectCursorComponent(UIParent),(InputUtil.GetCursorPosition(UIParent)))
        s.GetVisibleExtent=function() return 60 end
        local off
        s.ScrollToOffset=function(_,x) off=x end
        s:ScrollToFrame(row,1)
        T.eq(off,12)
        s:SetAlignmentOverlapIgnored(true)
        s:ScrollToFrame(row,2)
        T.eq(off,32)
        s.GetVisibleExtentPercentage=function() return .2 end
        s.GetWheelPanPercentage=function() return .01 end
        s.SetScrollPercentage=function(self,p) self:SetScrollPercentageInternal(p) end
        s:EnableSnapToInterval()
        s:SetScrollPercentageInternal(.26)
        T.eq(s:GetScrollPercentage(),.25)
        s:OnMouseWheel(-1)
        T.eq(s:GetScrollPercentage(),.5)
        s:OnMouseWheel(1)
        T.eq(s:GetScrollPercentage(),.25)
        s:SetScrollAllowed(false)
        s:ScrollIncrease()
        T.eq(s:GetScrollPercentage(),.25)
        s:SetInterpolateScroll(true)
        T.eq(s:CanInterpolateScroll(),true)
        s.GetScrollInterpolator=function() return {Interpolate=function(_,a,b,t,set) set({a,b,t}) end} end
        local interpolation
        s:Interpolate(.8,function(args) interpolation=args end)
        T.same(interpolation,{.25,.8,.11})
    end)
    test("scroll list: "..client.." update locks, shadows, fade, size and view callbacks",function()
        local s = scrollList()
        local events,layout,initialized={},0,0
        local v = {IsAcquireLocked=function(self) return self.locked end,IsInitialized=function() return true end,
            ValidateDataRange=function() return true end, GetDataScrollOffset=function() return 3 end,
            HasBiaxalLayout=function(self) return self.grid end, GetDataProvider=function() return 11 end,
            Layout=function(_,box) layout=layout+1; box:Update() end,
            InvokeInitializers=function() initialized=initialized+1 end}
        s.GetView=function() return v end
        s.GetVisibleExtentPercentage=function() return .5 end
        s.GetScrollPercentage=function() return .5 end
        s.GetDerivedScrollOffset=function() return 12 end
        s.GetLeftPadding=function() return 2 end
        s.GetRightPadding=function() return 4 end
        s.HasScrollableExtent=function() return true end
        s.GetDataIndexBegin=function() return 2 end
        s.GetDataIndexEnd=function() return 4 end
        s.CalculatePanExtentPercentage=function() return .2 end
        s.CalculateEdgeFade=function() return 0,1 end
        s.TriggerEvent=function(_,name,...) events[#events+1]={name,...} end
        s:SetUpdateLocked(true)
        s:Update()
        s:SetUpdateLocked(false)
        v.locked=true
        s:Update()
        T.eq(layout,0)
        v.locked=false
        s:SetShadowsShown(false,false)
        s:SetShadowsFrameLevel(9)
        s:SetShadowsScale(.7)
        s:SetUpperShadowAtlas("a")
        s:SetLowerShadowAtlas("b")
        s:OnSizeChanged(10,20)
        T.eq(layout,1)
        T.eq(initialized,1)
        T.eq(s:GetScrollTarget():GetHeight(),1)
        T.eq(select(5,s:GetScrollTarget():GetPointByName("TOPLEFT")),9)
        T.eq(s:GetUpperShadowTexture():IsShown(),true)
        T.eq(s:GetLowerShadowTexture():GetAtlas(),"b")
        T.eq(s:GetUpperShadowTexture():GetAtlas(),"a")
        T.eq(s.Shadows:GetScale(),.7)
        T.eq(s.Shadows:GetFrameLevel(),9)
        T.same(events[2],{"OnDataRangeChanged",2,4})
        T.same(events[3],{"OnUpdate"})
        T.same(events[4],{"OnSizeChanged",10,20,.5})
        s:OnViewAcquiredFrame(7,"old",true)
        s:OnViewInitializedFrame(7,"old")
        s:OnViewReleasedFrame(7,"old")
        s:OnViewDataProviderReassigned()
        T.same(events[5],{"OnAcquiredFrame",7,"old",true})
        T.same(events[6],{"OnInitializedFrame",7,"old"})
        T.same(events[7],{"OnReleasedFrame",7,"old"})
        T.same(events[8],{"OnDataProviderReassigned"})
        local calls=0
        s.FullUpdate=function(_,now) T.eq(now,true); calls=calls+1 end
        v.grid=true
        s:OnScrollTargetSizeChanged()
        s:OnViewDataChanged()
        T.eq(calls,2)
        s.SetDataProvider=function(_,dp,retain) T.eq(dp,11); T.eq(retain,true); calls=calls+1 end
        s:Rebuild(true)
        T.eq(calls,3)
        local fades={}
        s.SetAlphaGradient=function(_,i,vec) fades[i]=vec.y end
        s:SetEdgeFadeLength(10)
        s:ApplyEdgeFade(-1,.5,2)
        T.same(fades,{[0]=0,5,10})
    end)

    local function editClient()
        T.finally(H.snapshot())
        local st = H.stubClient({client=assert(H.clientSurface(client,".")), widgets=true, gameData=true,
            level8=true, level9=true, uiSource=H.uiSourceDir(client)})
        return st,ChatFrame1EditBox
    end
    test("chat editing: "..client.." drafts parse without sending and enter records the target and history",function()
        local st,b = editClient()
        local history = {}
        b.AddHistoryLine = function(_,line) history[#history+1]=line end
        b:SetGameLanguage("Other",9)
        b.text,b.setText,b.desiredCursorPosition = "/w Example hello",1,2
        b:OnUpdate(.1)
        T.eq(b:GetChatType(),"WHISPER")
        T.eq(b:GetTellTarget(),"Example")
        T.eq(b:GetText(),"hello")
        T.eq(b:GetCursorPosition(),2)
        T.eq(ChatFrame1EditBoxHeader:GetText(),CHAT_WHISPER_SEND:format("Example"))
        T.eq(#st.sent,0)
        b:OnEnterPressed()
        T.eq(#st.sent,1)
        T.same(st.sent[1],{message="hello",chatType="WHISPER",language=9,target="Example"})
        T.eq(ChatFrameUtil.GetLastToldTarget(),"Example")
        T.eq(history[1],SLASH_WHISPER1.." Example hello")
        T.eq(b:GetText(),"")
        b:SetText("  ")
        b:SendText(1)
        T.eq(#st.sent,1)
    end)
    test("chat editing: "..client.." base parser, numeric and named channels, and inert command text",function()
        local st = editClient()
        local b = Mixin(CreateFrame("EditBox"),ChatFrameEditBoxBaseMixin)
        b:SetStickyType("SAY")
        b:SetChatType("SAY")
        b:SetText("/yell")
        b:ParseText(0)
        T.eq(b:GetChatType(),"SAY")
        b:ParseText(0,true)
        T.eq(b:GetChatType(),"YELL")
        b:SetText("/say    hi")
        b:SendText(false)
        T.eq(st.sent[1].message,"hi")
        JoinPermanentChannel("Workshop")
        local id = GetChannelName("Workshop")
        T.eq(id>0,true)
        T.eq(b:HandleChatType("go","/"..id,0),true)
        T.eq(b:GetChannelTarget(),id)
        b:SendText(false)
        T.eq(st.sent[2].target,id)
        b:ExtractChannel("Workshop again")
        T.eq(b:GetText(),"again")
        T.eq(b:HandleChatType("ignored","/999",0),false)
        b:SetText("/run CTUnexpectedExecution = true")
        b:SendText(true)
        T.eq(_G.CTUnexpectedExecution,nil)
        T.eq(#st.sent,2)
        T.eq(b:GetText(),"")
        T.eq(b:GetChatType(),"SAY")
        T.eq(b:IsShown(),false)
        for _,name in ipairs({"OnPreSendText","UpdateHeader","AddHistory"}) do
            T.eq(st.clientHooks["ChatFrameEditBoxBaseMixin."..name],true)
        end
    end)
    test("chat editing: "..client.." custom tabs, whisper cycling, reply and slash completion",function()
        local st,b = editClient()
        T.eq(st.clientHooks.ChatEdit_CustomTabPressed,true)
        T.eq(select("#",ChatEdit_CustomTabPressed(b)),0)
        local custom = false
        H.stub(_G,"ChatEdit_CustomTabPressed",function(box) custom=box==b;return true end)
        b:SetText("/say")
        b:OnTabPressed()
        T.eq(custom,true)
        T.eq(b.lastTabComplete,nil)
        b:SecureTabPressed()
        T.eq(b.lastTabComplete,"/SAY")
        b:OnTextChanged(false)
        T.eq(b.ignoreTextChange,nil)
        b:SecureTabPressed()
        T.eq(b:GetText(),"/say")
        T.eq(b.tabCompleteTableIndex,1)
        ChatFrameUtil.SetLastTellTarget("First","WHISPER")
        ChatFrameUtil.SetLastTellTarget("Second","WHISPER")
        T.eq(b:ProcessChatType("Hello","REPLY",0),true)
        T.eq(b:GetTellTarget(),"Second")
        b:SecureTabPressed()
        T.eq(b:GetTellTarget(),"First")
        T.eq(b:ExtractTellTarget("|Kprivate hello","WHISPER"),false)
        T.eq(b:ExtractTellTarget("NoSpace","WHISPER"),false)
        T.eq(#st.sent,0)
    end)
    test("chat editing: "..client.." focus events, gamepad states, reset, and header visibility",function()
        local st,b = editClient()
        local events = {}
        H.stub(EventRegistry,"TriggerEvent",function(_,name,box) if box==b then events[name]=true end end)
        b:OnLoad()
        T.eq(b:GetParent()==UIParent,true)
        T.eq(b:IsEventRegistered("UPDATE_CHAT_COLOR"),true)
        b:SetChatType("PARTY")
        b:OnShow()
        T.eq(b:GetChatType(),"SAY")
        T.eq(ChatFrame1EditBoxLanguage:GetText(),_G["INPUT_"..b:GetInputLanguage()])
        b:OnEditFocusGained()
        T.eq(ChatFrameUtil.GetActiveWindow()==b,true)
        b:SetText("draft")
        T.eq(b:ShouldDeactivateChatOnEditFocusLost(),client=="era")
        b:OnEditFocusLost()
        T.eq(ChatFrameUtil.GetActiveWindow()==b,client=="forever")
        b:OnPreSendText()
        b:OnHide()
        for _,suffix in ipairs({"Show","FocusGained","FocusLost","PreSendText","Hide"}) do
            T.eq(events["ChatFrame.OnEditBox"..suffix],true)
        end
        local focus = {HasStickyFocus=function() return true end}
        ChatFrameUtil.RegisterForStickyFocus(focus)
        T.eq(b:HasStickyFocus(),true)
        ChatFrameUtil.UnregisterForStickyFocus(focus)
        T.eq(b:HasStickyFocus(),false)
        if client=="forever" then
            b:SetFocusRegionVertexColors({r=.5,g=.4,b=.3})
            T.eq(b.focusLeft:GetVertexColor(),128/255)
            b:SetFocusRegionsShown(false)
            T.eq(b.focusRight:IsShown(),false)
            T.eq(b:UpdateLanguageHeader(),0)
            T.eq(b.languageHeader:IsShown(),false)
        else
            T.eq(st.clientHooks["ChatFrameEditBoxMixin.SetFocusRegionsShown"],true)
            T.eq(st.clientHooks["ChatFrameEditBoxMixin.SetFocusRegionVertexColors"],true)
        end
    end)
    test("chat editing: "..client.." autocomplete handles linked names, matching text, and cancellation",function()
        local st,b = editClient()
        b:OnLoad()
        b:SetText("/w Ex")
        b:OnTextChanged(true)
        T.eq(b.autoCompleteXOffset,35)
        b.autoCompleteSource = function() return {{name="Example"},{name="ExampleTwo"}} end
        b.autoCompleteParams = {}
        b:OnChar()
        T.eq(b.command,"/w")
        T.eq(b:GetText(),"/w Example")
        b:OnTabPressed()
        T.eq(AutoComplete_GetSelectedIndex(AutoCompleteBox),2)
        T.eq(AutoComplete_IncrementSelection(b,true),true)
        T.eq(AutoComplete_GetSelectedIndex(AutoCompleteBox),1)
        b:OnEscapePressed()
        T.eq(AutoCompleteBox:IsShown(),false)
        T.eq(b:GetText(),"/w Example")
        b:SetText("/w Ex")
        b.autoCompleteSource = function() return {{name="|Kprivate"}} end
        b:OnChar()
        T.eq(b:GetText(),"/w Ex")
        AutoCompleteEditBox_OnEditFocusLost(b)
        T.eq(AutoCompleteBox:IsShown(),false)
        T.eq(b.customAutoCompleteFunction(b,"",{name="Example",bnetID=0},"Guest"),true)
        T.eq(b:GetTellTarget(),"Guest")
        T.eq(b:GetChatType(),"WHISPER")
        b:SetText("/say draft")
        b:OnSpacePressed()
        T.eq(b:GetText(),"draft")
        b:SetText("/yell hi")
        b:OnTextSet()
        T.eq(b:GetChatType(),"YELL")
        b:OnEscapePressed()
        T.eq(b:GetText(),"")
        T.eq(#st.sent,0)
        local updated = 0
        b.UpdateHeader = function() updated=updated+1 end
        b:Show()
        b:OnEvent("UPDATE_CHAT_COLOR","SAY")
        T.eq(updated,1)
        b:Hide()
        b:OnEvent("UPDATE_CHAT_COLOR","SAY")
        T.eq(updated,1)
    end)

    local function questWindowClient()
        T.finally(H.snapshot())
        local source = H.uiSourceDir(client)
        local st = H.stubClient({client=assert(H.clientSurface(client,".")), widgets=true, gameData=true,
            level8=true, level9=true, uiSource=source})
        return st.character.state(),st.installedFrom,source and "blizzard-ui" or "fake_blizzard.lua"
    end
    if H.uiSourceDir(client) then
        test("quest timer source: "..client.." shows timed quests and clears expired rows",function()
            local state,from = questWindowClient()
            T.eq(from["QuestTimerMixin.UpdateQuestTimers"],"blizzard-ui")
            T.eq(from["QuestTimerButtonMixin.OnClick"],"blizzard-ui")
            state.quests = {{id=101,expiresAt=GetTime()+45},{id=102}}
            local f = QuestTimerFrame
            assert(f:IsEventRegistered("QUEST_LOG_UPDATE"))
            f:GetScript("OnEvent")(f,"QUEST_LOG_UPDATE")
            T.eq(f.numTimers,1)
            T.eq(f:GetHeight(),59)
            assert(f:IsShown())
            local row = client=="era" and QuestTimer1 or f.activeElements[1]
            local label = client=="era" and QuestTimer1Text or row.Name
            assert(row:IsShown())
            T.eq(label:GetText():match("^%d+"),"45")
            if client=="forever" then T.eq(row.questID,101) end
            state.quests[1].expiresAt = GetTime()
            f:GetScript("OnUpdate")(f,1)
            T.eq(f.numTimers,0)
            assert(not row:IsShown() and not f:IsShown())
        end)
    end
    if client == "era" then
        test("quest windows: Era replaces the last shortest timer and retains permanent watches", function()
            local state = questWindowClient()
            state.quests = {}
            for i=1,7 do state.quests[i] = {id=100+i,title="Row "..i} end
            T.eq(GetQuestIDFromLogIndex("1"),nil)
            T.eq(GetQuestIDFromLogIndex(1),101)
            T.eq(GetQuestIDFromLogIndex(20),0) -- Vanilla returns field 8 even for a missing row.
            T.eq(#QUEST_WATCH_LIST,0)
            for i,timer in ipairs({999,30,20,20,999}) do AutoQuestWatch_Insert(i,timer) end
            T.eq(GetNumQuestWatches(),5)
            AutoQuestWatch_Insert(6,55)
            T.eq(#QUEST_WATCH_LIST,5)
            T.same(QUEST_WATCH_LIST[5],{id=106,timer=55})
            T.eq(QUEST_WATCH_LIST[3].id,103)
            T.eq(state.quests[4].watched,false)
            T.eq(state.quests[6].watched,true)
            for _,watch in ipairs(QUEST_WATCH_LIST) do watch.timer = QUEST_WATCH_NO_EXPIRE end
            AutoQuestWatch_Insert(7,10)
            T.eq(QUEST_WATCH_LIST[5].id,106)
            T.eq(not state.quests[7].watched,true)
        end)
    end
    test("quest windows: "..client.." reward buttons keep identity and reset context on Forever", function()
        local _,from,provider = questWindowClient()
        local frame = QuestInfoRewardsFrame
        T.eq(H.guessedKeys[frame.RewardButtons], nil)
        T.eq(H.guessedKeys[MapQuestInfoRewardsFrame.RewardButtons], nil)
        local button = QuestInfo_GetRewardButton(frame,3)
        T.eq(button:GetName(),"QuestInfoRewardsFrameQuestInfoItem3")
        T.eq(button:GetParent()==frame,true)
        T.eq(button==frame.RewardButtons[3],true)
        button.currencyInfo,button.questRewardContextFlags = 88,3
        if client == "forever" then button.QuestRewardContextIcon:Show() end
        local again = QuestInfo_GetRewardButton(frame,3)
        T.eq(again==button,true)
        T.eq(again.currencyInfo,client=="era" and 88 or nil)
        T.eq(again.questRewardContextFlags,client=="era" and 3 or nil)
        if client == "forever" then T.eq(again.QuestRewardContextIcon:IsShown(),false) end
        T.eq(QuestInfo_GetRewardButton(frame,4)==button,false)
        T.eq(from.QuestInfo_GetRewardButton,provider)
    end)
    test("quest windows: "..client.." greeting separates active and offered rows and clears old buttons", function()
        local state,from,provider = questWindowClient()
        state.questgiver = {greeting="Hello",active={{id=11,title="Current",trivial=true}},
            available={{id=12,title="Offer"},{id=13,title="Extra"}}}
        QuestFrameProgressPanel:Show()
        QuestFrameGreetingPanel_OnShow()
        T.eq(QuestFrameProgressPanel:IsShown(),false)
        T.eq(GreetingText:GetText(),"Hello")
        T.eq(QuestGreetingFrameHorizontalBreak:IsShown(),true)
        local pool = QuestFrameGreetingPanel.titleButtonPool
        local active,offer
        if client == "era" then
            active,offer = QuestTitleButton1,QuestTitleButton2
            T.eq(QuestTitleButton3:GetID(),2)
        else
            T.eq(pool:GetNumActive(),3)
            for button in pool:EnumerateActive() do
                if button.isActive==1 then active=button elseif button:GetID()==1 then offer=button end
            end
            T.eq(active.Icon:GetVertexColor(),191/255)
        end
        T.eq(active:GetText(),client=="era" and NORMAL_QUEST_DISPLAY:format("Current") or "Current")
        T.eq(offer:GetText(),client=="era" and NORMAL_QUEST_DISPLAY:format("Offer") or "Offer")
        T.eq(active.isActive,1)
        T.eq(offer.isActive,0)
        T.eq(offer:GetID(),1)
        state.questgiver = {greeting="Again",available={{title="New",id=99}}}
        QuestFrameGreetingPanel_OnShow()
        T.eq(CurrentQuestsText:IsShown(),false)
        T.eq(QuestGreetingFrameHorizontalBreak:IsShown(),false)
        T.eq(AvailableQuestsText:IsShown(),true)
        if client=="era" then
            T.eq(QuestTitleButton1.isActive,0)
            T.eq(QuestTitleButton2:IsShown(),false)
        else T.eq(pool:GetNumActive(),1) end
        state.questgiver = {}
        QuestFrameGreetingPanel_OnShow()
        T.eq(AvailableQuestsText:IsShown(),false)
        if pool then T.eq(pool:GetNumActive(),0) end
        T.eq(from.QuestFrameGreetingPanel_OnShow,provider)
    end)

    local function gridClient()
        T.finally(H.snapshot())
        local source = H.uiSourceDir(client)
        local st = H.stubClient({client=assert(H.clientSurface(client,".")), widgets=true, gameData=true,
            level8=true, level9=true, uiSource=source})
        return st.installedFrom, source and "blizzard-ui" or "fake_grid.lua"
    end
    local function applyLayout(layout, legacy)
        local regions, offsets = {}, {}
        for i,size in ipairs({{10,10},{20,20},{30,16},{12,8}}) do
            local frame = CreateFrame("Frame")
            frame:SetSize(unpack(size))
            frame:SetID(i)
            regions[i] = frame
        end
        local anchor = {SetPointWithExtraOffset=function(_,frame,clear,x,y)
            T.eq(clear,true)
            offsets[frame:GetID()] = {x,y}
        end}
        local apply = legacy and GridLayoutUtil.GridLayoutRegions or GridLayoutUtil.ApplyGridLayout
        apply(regions,anchor,layout)
        return offsets
    end
    test("grid shapes: " .. client .. " standard and vertical layouts honor asymmetric padding and unequal sizes", function()
        local from, provider = gridClient()
        local u = GridLayoutUtil
        local defaults = u.CreateGridLayout()
        T.eq(defaults.primaryMultiplier,1)
        T.eq(defaults.secondaryMultiplier,-1)
        T.eq(defaults.isColumnBased,false)
        T.same(applyLayout(u.CreateStandardGridLayout(2,3,4)),{{20,-5},{33,0},{0,-24},{41,-28}})
        T.same(applyLayout(u.CreateVerticalGridLayout(2,3,4,1,-1)),{{5,-6},{0,-20},{23,0},{32,-32}})
        T.eq(from["GridLayoutUtil.ApplyGridLayout"],provider)
        T.eq(from["GridLayoutManagerMixin.ApplyToRegions"],provider)
        u.ApplyGridLayout({},nil,nil)
        u.GridLayoutRegions({},nil,nil)
    end)
    test("grid shapes: " .. client .. " natural and cell wrapping use different units", function()
        gridClient()
        local u = GridLayoutUtil
        T.same(applyLayout(u.CreateNaturalGridLayout(33,3,4)),{{0,-5},{13,0},{0,-24},{0,-44}})
        local layout = u.CreateCellSizeGridLayout(3,3,4,1,-1,function(f) return f:GetID() < 3 and 2 or 1 end)
        T.same(applyLayout(layout),{{0,0},{0,-14},{23,-16},{0,-38}})
        layout.primarySizeCalculator = function() return 5 end
        layout.minimumPrimarySize = 21
        layout.primaryPaddingStrategy = GridLayoutUtilPrimaryPaddingStrategy.EvenSpacing
        layout.minimumSecondarySize = 30
        layout.secondaryPaddingStrategy = GridLayoutUtilSecondaryPaddingStrategy.AllPadding
        T.same(applyLayout(layout),{{8,-20},{0,-24},{16,-28},{8,-60}})
        layout.secondaryPaddingStrategy = GridLayoutUtilSecondaryPaddingStrategy.AllSpacing
        T.same(applyLayout(layout),{{8,0},{0,-14},{16,-14},{8,-38}})
    end)
    test("grid shapes: " .. client .. " legacy vertical order and custom sections preserve entries and cache sizes", function()
        gridClient()
        local layout = {direction={x=1,y=-1,isVertical=true},paddingX=3,paddingY=4,stride=2}
        T.same(applyLayout(layout,true),{{10,-3},{0,-20},{23,0},{41,-26}})
        local manager = CreateAndInitFromMixin(GridLayoutManagerMixin,function(r) return r.x end,function(r) return r.y end,1,-1,2,5)
        local group = CreateAndInitFromMixin(GridLayoutSectionGroupMixin,manager)
        local section = group:AddEmptySection()
        section:AddRegion({x=12,y=11})
        local entry = section:GetRegionEntry(1)
        T.eq(entry:GetCellSize(),1)
        T.eq(entry:GetExtraSecondarySpacing(),0)
        entry:SetExtraSecondarySpacing(6)
        T.eq(entry:GetExtraSecondarySpacing(),6)
        T.eq(group:GetCachedSecondarySize(),11)
        T.eq(group:GetCachedPrimarySize(),12)
        section:AddRegion({x=4,y=21})
        T.eq(group:GetPrimarySize(),18)
        T.eq(group:GetSecondarySize(),21)
        T.eq(group:GetCachedPrimarySize(),12)
        T.eq(group:GetCachedSecondarySize(),11)
        local n = 0
        local bounded = GridLayoutUtilSectionStrategy.SplitRegionsIntoSectionsBySize(1000,manager,
            function() n=n+1; return {x=1,y=2} end,function() return 1 end)
        T.eq(n,1000)
        T.eq(bounded.sections[1]:GetNumRegionEntries(),1000)
    end)
    local function bounds(l,r,b,t)
        return {GetScaledSelectionSides=function() return l,r,b,t end,
            GetScaledSelectionCenter=function() return (l+r)/2,(b+t)/2 end,
            GetFrameMagneticEligibility=function(_,other) return other.h,other.v end}
    end
    local function editGrid()
        local from,provider = gridClient()
        local m = EditModeMagnetismManager
        UIParent.GetRect = function() return 0,0,1000,800 end
        UIParent.GetCenter = function() return 500,400 end
        UpdateUIParentPosition()
        T.eq(m[client == "era" and "uiParentWidth" or "topLevelParentWidth"],1000)
        m:SetMagnetismRange(8)
        T.eq(from["EditModeMagnetismManager.ApplyMagnetism"],provider)
        return m
    end
    test("grid shapes: " .. client .. " registered lines snap both axes and give precedence to parent ties", function()
        local m = editGrid()
        local f = bounds(76,120,200,250)
        local check = m.GetUIParentCheckPoints or m.GetTopLevelParentCheckPoints
        local points = check(m,f,true)
        T.eq(#points,5)
        T.eq(points[5].target,500)
        T.eq(points[5].source,120)
        T.eq(#m:GetGridLineCheckPoints(f,false),3)
        m:RegisterGrid()
        m:RegisterGridLine({},true,-378)
        m:RegisterGridLine({},false,-153)
        T.same({m:FindClosestGridLine(f,true)},{2,"RIGHT","RIGHT",-878})
        T.same({m:FindClosestGridLine(f,false)},{3,"TOP","TOP",-553})
        local snaps = {}
        f.SnapToFrame = function(_,info) snaps[#snaps+1] = info.point end
        m:ApplyMagnetism(f)
        T.same(snaps,{"RIGHT","TOP"})
        m:RegisterGridLine({},true,-496)
        T.same({m:FindClosestGridLine(bounds(2,34,40,52),true)},{2,"LEFT","LEFT",0})
        m:UnregisterGrid()
        T.eq(m:GetMagneticFrameInfos(f),nil)
    end)
    test("grid shapes: " .. client .. " corners beat closer lines and ineligible or opposite corners do not snap", function()
        local m = editGrid()
        local f, other = bounds(100,150,100,150),bounds(40,98,130,151)
        other.h, other.v = true,false
        other.IsToTheLeftOfFrame = function() return true end
        m:RegisterFrame(other)
        local candidates = m:GetEligibleMagneticFrames(f)
        T.eq(#candidates.horizontal,2)
        T.eq(#candidates.vertical,1)
        m:RegisterGrid()
        m:RegisterGridLine({},true,-400)
        local h,v,corner = m:GetMagneticFrameInfoOptions(f)
        T.eq(h.distance,0)
        T.eq(v,nil)
        T.eq(corner.distance,math.sqrt(5))
        T.eq(corner.point,"TOPLEFT")
        T.eq(corner.relativePoint,"TOPRIGHT")
        local info = m:GetMagneticFrameInfos(f)
        T.eq(#info,1)
        T.eq(info[1].isCornerSnap,true)
        T.same(m:GetPreviewLineAnchors(info[1]),{"Top","Right"})
        m:UnregisterFrame(other)
        T.eq(#m:GetEligibleMagneticFrames(f).horizontal,1)
        T.eq(m:GetCornerMagneticFrameInfo(f,{frame=bounds(10,99,151,250)}),nil)
        T.eq(m:ShouldReplaceClosestCorner(nil,128),true)
        T.eq(m:ShouldReplaceClosestCorner(12,12),false)
    end)
    test("grid shapes: " .. client .. " scaled distances, competing frames and center previews", function()
        local m = editGrid()
        UIParent.GetEffectiveScale = function() return 2 end
        local f,above,right = bounds(100,150,100,150),bounds(60,190,154,200),bounds(154,200,60,190)
        above.v, right.h = true,true
        above.IsAboveFrame = function() return true end
        right.IsToTheLeftOfFrame = function() return false end
        m:RegisterFrame(above)
        m:RegisterFrame(right)
        local info = m:GetMagneticFrameInfos(f)[1]
        T.eq(info.distance,8)
        T.eq(info.point,"TOP")
        T.eq(info.frame==above,true)
        T.eq(m:CheckReplaceMagneticFrameInfo(info,right,"RIGHT","LEFT",4,0,true)==info,true)
        m:SetMagnetismRange(7)
        T.eq(m:GetMagneticFrameInfos(f),nil)
        T.same(m:GetPreviewLineAnchors({relativePoint="CENTER",isHorizontal=true}),{"CenterVertical"})
        T.same(m:GetPreviewLineAnchors({relativePoint="CENTER",isHorizontal=false}),{"CenterHorizontal"})
        T.same(m:GetPreviewLineAnchors({relativePoint="BOTTOMLEFT"}),{"Bottom","Left"})
    end)

    local function alertClient()
        T.finally(H.snapshot())
        local st = H.stubClient({client=assert(H.clientSurface(client,".")), widgets=true, gameData=true,
            level8=true, level9=true, uiSource=H.uiSourceDir(client)})
        st.onUIFailure = function(path) error("client callback failed: "..path) end
        return st.installedFrom,st.activeSounds,st
    end
    if client == "forever" and H.uiSourceDir(client) then
        test("quest text source: preview uses its accessor and updates background and text colors",function()
            local from=alertClient()
            for _,method in ipairs({"GetValue","OnShow","RegisterWithSettingInitializer","SetValueAccessor","UpdatePreview"}) do
                T.eq(from["QuestTextPreviewMixin."..method],"blizzard-ui")
            end
            local preview=Mixin(CreateFrame("Frame"),QuestTextPreviewMixin)
            preview.Background=preview:CreateTexture()
            preview.TitleText=preview:CreateFontString()
            preview.BodyText=preview:CreateFontString()
            preview:SetValueAccessor(function() return 4 end)
            preview:OnShow()
            local body,title=GetMaterialTextColors("Stone")
            T.eq(preview.Background:GetAtlas(),"QuestBG-Parchment-Accessibility4")
            T.same({preview.TitleText:GetTextColor()},W.widgetColor(title[1],title[2],title[3],1))
            T.same({preview.BodyText:GetTextColor()},W.widgetColor(body[1],body[2],body[3],1))
            preview:UpdatePreview(0)
            body,title=GetMaterialTextColors("Parchment")
            T.eq(preview.Background:GetAtlas(),"QuestBG-Parchment")
            T.same({preview.TitleText:GetTextColor()},W.widgetColor(title[1],title[2],title[3],1))
            T.same({preview.BodyText:GetTextColor()},W.widgetColor(body[1],body[2],body[3],1))
        end)
    end
    local function freshCanvas()
        alertClient()
        local m=Mixin(CreateFrame("Frame"),MapCanvasMixin)
        m.BorderFrame=CreateFrame("Frame",nil,m)
        m.BorderFrame.Underlay=CreateFrame("Frame",nil,m.BorderFrame)
        m.ScrollContainer=Mixin(CreateFrame("ScrollFrame",nil,m),MapCanvasScrollControllerMixin)
        local sc=m.ScrollContainer
        sc.Child=CreateFrame("Frame",nil,sc)
        sc.Child:SetSize(800,400)
        m:OnLoad()
        return m,sc
    end
    local canvasLabel="canvas controls gaps: "..client.." "
    test(canvasLabel.."zoom, sizing, lock ownership and mouse settings belong to the canvas",function()
        local m,sc=freshCanvas()
        T.eq(m:GetCanvas(),sc.Child)
        T.eq(m:GetCanvasContainer(),sc)
        sc.currentScale=1.5
        sc.targetScale=2
        sc.zoomLevels={{scale=1},{scale=2}}
        T.eq(m:GetCanvasScale(),1.5)
        T.ok(m:IsZoomingIn())
        T.eq(m:GetCanvasZoomPercent(),.5)
        T.eq(m:NormalizeHorizontalSize(400),.5)
        T.eq(m:DenormalizeVerticalSize(.25),100)
        m:SetShouldZoomInstantly(true)
        m:SetShouldNavigateOnClick(true)
        m:SetShouldZoomInOnClick(false)
        m:SetShouldPanOnClick(true)
        T.ok(m:ShouldZoomInstantly() and m:ShouldNavigateOnClick() and m:ShouldPanOnClick())
        T.eq(m:ShouldZoomInOnClick(),false)
        T.eq(m.BorderFrame.Underlay:IsShown(),false)
        m:AddLockReason("a")
        m:AddLockReason("b")
        m:RemoveLockReason("a")
        T.ok(m.BorderFrame.Underlay:IsShown())
        m:RemoveLockReason("b")
        T.eq(m.BorderFrame.Underlay:IsShown(),false)
    end)
    test(canvasLabel.."providers share subscriptions and refresh only on alpha changes",function()
        local m=freshCanvas()
        local function attach()
            local p=CreateFromMixins(MapCanvasDataProviderMixin)
            p.seen=0
            function p:OnEvent(event,value) self.seen=self.seen+value end
            function p:OnGlobalAlphaChanged() self.alpha=(self.alpha or 0)+1 end
            function p:RemoveAllData() self.removed=true end
            function p:RefreshAllData(fromShow) self.refresh=fromShow end
            m:AddDataProvider(p)
            p:RegisterEvent("PLAYER_ENTERING_WORLD")
            return p
        end
        local a,b=attach(),attach()
        T.eq(a:GetMap(),m)
        m:RefreshAllDataProviders(true)
        if client=="era" then T.ok(a.refresh) else T.eq(a.refresh,nil) end
        m:OnEvent("PLAYER_ENTERING_WORLD",2)
        T.eq(a.seen,2)
        T.eq(b.seen,2)
        T.eq(m:GetGlobalAlpha(),1)
        m:SetGlobalAlpha(.4)
        m:SetGlobalAlpha(.4)
        T.eq(b.alpha,1)
        a:UnregisterEvent("PLAYER_ENTERING_WORLD")
        m:RemoveDataProvider(a)
        T.ok(a.removed and m:IsEventRegistered("PLAYER_ENTERING_WORLD"))
        m:RemoveDataProvider(b)
        T.eq(m:IsEventRegistered("PLAYER_ENTERING_WORLD"),false)
        -- OnRemoved unregisters directly. A provider that failed to unsubscribe leaves the count intact.
        T.eq(m.dataProviderEventsCount.PLAYER_ENTERING_WORLD,1)
    end)
    test(canvasLabel.."area triggers fire once per crossing and honor predicates and namespaces",function()
        local m,sc=freshCanvas()
        local dirties,seen=0,{}
        function sc:MarkAreaTriggersDirty() dirties=dirties+1 end
        local a=m:AcquireAreaTrigger("quest")
        local b=m:AcquireAreaTrigger("poi")
        a:SetSides(1,3,1,3)
        local allowed=true
        m:SetAreaTriggerPredicate(a,function() return allowed end)
        m:SetAreaTriggerIntersectsCallback(a,function(_,v) seen[#seen+1]=v and "in" or "out" end)
        m:SetAreaTriggerEnclosedCallback(a,function(_,v) seen[#seen+1]=v and "full" or "part" end)
        T.eq(dirties,5)
        m:UpdateAreaTriggers(CreateRectangle(0,2,0,2))
        m:UpdateAreaTriggers(CreateRectangle(0,2,0,2))
        m:UpdateAreaTriggers(CreateRectangle(0,4,0,4))
        allowed=false
        m:UpdateAreaTriggers(CreateRectangle(0,4,0,4))
        T.same(seen,{"in","full","out","part"})
        m:ReleaseAreaTrigger("quest",a)
        m:ReleaseAreaTriggers("quest")
        T.eq(m.activeAreaTriggers.quest,nil)
        T.ok(m.activeAreaTriggers.poi[b])
    end)
    test(canvasLabel.."pin iteration, scale, inset coordinates and dirty state",function()
        local m,sc=freshCanvas()
        local pool=CreateFramePool("Frame",sc.Child)
        local pin=pool:Acquire()
        m.pinPools.one=pool
        pin.pinTemplate="one"
        function pin:ApplyCurrentScale() self.applied=(self.applied or 0)+1 end
        function pin:GetNudgeSourceRadius() return 1 end
        function pin:OnMapInsetSizeChanged(index,expanded) self.expanded=expanded and index end
        T.eq(m:GetNumActivePinsByTemplate("one"),1)
        T.eq(m:GetNumActivePinsByTemplate("two"),0)
        m:SetPinTemplateType("one","BUTTON")
        T.eq(m:GetPinTemplateType("one"),"BUTTON")
        m:SetGlobalPinScale(2)
        m:SetGlobalPinScale(2)
        T.eq(pin.applied,1)
        m.expandedMapInsetsByMapID={}
        m.mapInsetsByIndex={[2]={GetGlobalPosition=function(_,x,y) return y,x end}}
        m:OnMapInsetSizeChanged(123,2,true)
        T.eq(m.expandedMapInsetsByMapID[123],true)
        T.eq(pin.expanded,2)
        T.same({m:GetGlobalPosition(.2,.3,2)},{.3,.2})
        m:RemovePin(pin)
        T.eq(m:GetNumActivePinsByTemplate("one"),0)
        T.ok(m:IsPinNudgingDirty())
        m:MarkPinNudgingClean()
        T.eq(m:IsPinNudgingDirty(),false)
    end)
    test(canvasLabel.."click priorities stop lower handlers and preserve result arity",function()
        local m=freshCanvas()
        local seen={}
        m:AddCanvasClickHandler(function() seen[#seen+1]="later" end)
        local function first(_,button,x,y) seen[#seen+1]=button; return x==1 and y==2 end
        m:AddCanvasClickHandler(first,5)
        local result={m:ProcessCanvasClickHandlers("LeftButton",1,2)}
        T.same(seen,{"LeftButton"})
        T.eq(result[1],true)
        T.eq(#result,client=="era" and 1 or 2)
        if client=="era" then
            -- Era passes only the index to table.remove. No matching handler is harmless.
            m:RemoveCanvasClickHandler(first,1)
            local ok=pcall(m.RemoveCanvasClickHandler,m,first,5)
            T.eq(ok,false)
        else
            m:RemoveCanvasClickHandler(first,5)
            T.eq(m:ProcessCanvasClickHandlers("LeftButton",1,2),false)
            T.same(seen,{"LeftButton","later"})
        end
    end)
    if client=="forever" then
        test(canvasLabel.."mask replacement, opt out and deferred provider updates",function()
            local m=freshCanvas()
            local a,b,t=m:CreateMaskTexture(),m:CreateMaskTexture(),m:CreateTexture()
            m:SetMaskTexture(a)
            m:AddMaskableTexture(t)
            m:SetUseMaskTexture(true)
            m:AddMaskableTexture(t)
            T.eq(t:GetNumMaskTextures(),1)
            m:SetMaskTexture(b)
            T.eq(t:GetMaskTexture(1),b)
            m:SetUseMaskTexture(false)
            T.eq(t:GetNumMaskTextures(),0)
            local seen=0
            local p={}
            function p:OnUpdate() seen=seen+1; m:UnregisterDataProviderOnUpdate(self) end
            m:RegisterDataProviderOnUpdate(p)
            T.eq(seen,0)
            m:RunDataProviderOnUpdate()
            m:RunDataProviderOnUpdate()
            T.eq(seen,1)
        end)
    end
    test("alert and gossip gaps: "..client.." quest buttons resize, reset title and route click by ID",function()
        local from=alertClient()
        local calls={}
        for _,kind in ipairs({"Available","Active"}) do
            H.stub(C_GossipInfo,"Select"..kind.."Quest",function(id) calls[#calls+1]={kind,id} end)
            local b=CreateFrame("Button",nil,UIParent,"GossipTitle"..kind.."QuestButtonTemplate")
            b:Hide()
            b.Icon:SetHeight(20)
            b.GetTextHeight=function() return 7 end
            b:SetTextAndResize("Short")
            T.eq(b:GetText(),"Short")
            T.eq(b:GetHeight(),20)
            b.GetTextHeight=function() return 32 end
            b:Setup({questID=21,title="Daily",frequency=Enum.QuestFrequency.Daily,isComplete=false,isIgnored=true,isTrivial=true})
            T.eq(b:GetID(),21)
            T.eq(b:IsShown(),true)
            T.eq(b:GetHeight(),34)
            T.eq(b:GetText(),IGNORED_QUEST_DISPLAY:format("Daily"))
            T.ok(math.abs(b.Icon:GetVertexColor()-.5)<.01)
            if client=="era" then
                T.eq(b.Icon:GetTexture(),"Interface\\GossipFrame\\"..(kind=="Active" and "DailyActiveQuestIcon" or "DailyQuestIcon"))
            else
                T.eq(b.Icon:GetAtlas(),kind=="Active" and "RepeatableInProgressquesticon" or "Recurringavailablequesticon")
            end
            b:Setup({questID=22,title="Story",isLegendary=true,isTrivial=true,isComplete=true})
            T.eq(b:GetText(),TRIVIAL_QUEST_DISPLAY:format("Story"))
            if client=="era" then T.eq(b.Icon:GetTexture(),"Interface\\GossipFrame\\"..kind.."LegendaryQuestIcon") end
            b:UpdateTitleForQuest(22,"Hero",false,false)
            T.eq(b:GetText(),NORMAL_QUEST_DISPLAY:format("Hero"))
            T.eq(b.Icon:GetVertexColor(),1)
            b:OnEnter()
            b:OnLeave()
            b:OnClick("LeftButton")
            T.eq(from["Gossip"..kind.."QuestButtonMixin.Setup"],H.uiSourceDir(client) and "blizzard-ui" or "fake_alerts.lua")
        end
        T.same(calls,{{"Available",22},{"Active",22}})
    end)
    if client=="forever" then
        test("alert and gossip gaps: forever quest offer and active icon priorities",function()
            alertClient()
            local t=CreateFrame("Frame"):CreateTexture()
            local daily=Enum.QuestFrequency.Daily
            QuestUtil.ApplyQuestIconOfferToTexture(t,true,daily,true,true)
            T.eq(t:GetAtlas(),"CampaignAvailableQuestIcon")
            QuestUtil.ApplyQuestIconActiveToTexture(t,true,true,daily,false,false,false)
            T.eq(t:GetAtlas(),"Recurringactivequesticon")
            T.same({QuestUtil.GetQuestIconActive(false,false,daily,false,false,false,false,true)},{"WrapperInProgressquesticon",true})
            T.same({QuestUtil.GetQuestIconOffer(false,0,true)},{"Interface/GossipFrame/DailyActiveQuestIcon",false})
            T.same({QuestUtil.GetQuestIconOfferForQuestID(21,false,daily)},{"Recurringavailablequesticon",true})
            T.same({QuestUtil.GetQuestIconActiveForQuestID(21,true,false,daily)},{"Recurringactivequesticon",true})
        end)
    end
    test("alert and gossip gaps: "..client.." reward builders preserve quest currency and scenario bonuses",function()
        alertClient()
        local f=AlertFrameMixin
        H.stub(_G,"GetLFGCompletionReward",function() return "Cave",7,8,99,20,3,30,4,2,1 end)
        H.stub(_G,"GetLFGCompletionRewardItem",function() return 123,2,false,0 end)
        H.stub(_G,"GetLFGCompletionRewardItemLink",function() return "item:123" end)
        H.stub(C_Scenario,"GetInfo",function() return "Cave",nil,nil,nil,true,false end)
        local r=f:BuildScenarioRewardData()
        T.eq(r.moneyAmount,26)
        T.eq(r.experienceGained,38)
        T.eq(r.subtypeID,8)
        T.eq(r.hasBonusStep,true)
        T.eq(r.isBonusStepComplete,false)
        T.same(r.rewards,{{texturePath=123,quantity=2,isBonus=false,bonusQuantity=0,rewardItemLink="item:123",rewardID=1}})
        H.stub(C_TaskQuest,"GetQuestInfoByQuestID",function() return "Local",nil,nil,true end)
        H.stub(_G,"GetQuestLogRewardMoney",function() return 8 end)
        H.stub(_G,"GetQuestLogRewardXP",function() return 9 end)
        if client=="era" then
            H.stub(_G,"GetNumQuestLogRewardCurrencies",function() return 2 end)
            H.stub(_G,"GetQuestLogRewardCurrencyInfo",function(i) return "Item",i+10 end)
        else H.stub(C_QuestLog,"GetQuestRewardCurrencies",function() return {{texture=11},{texture=12}} end) end
        local q=f:BuildQuestData(19)
        T.same({q.questID,q.taskName,q.money,q.xp,q.currencyRewards},{19,"Local",8,9,{11,12}})
        T.eq(q.displayAsObjective,client=="forever" and true or nil)
        H.stub(_G,"IslandsPartyPoseFrame",{IsVisible=function() return false end})
        H.stub(_G,"WarfrontsPartyPoseFrame",{IsVisible=function() return true end})
        T.eq(f:ShouldSupressDungeonOrScenarioAlert(),false)
        H.stub(_G,"IslandsPartyPoseFrame",false)
        T.eq(f:ShouldSupressDungeonOrScenarioAlert(),true)
    end)
    test("alert and gossip gaps: "..client.." startup gates and loot dispatch preserve argument positions",function()
        alertClient()
        local f=CreateFrame("Frame")
        Mixin(f,AlertContainerMixin,AlertFrameMixin)
        f:OnLoad()
        T.eq(f:IsEventRegistered("NEW_TOY_ADDED"),true)
        T.eq(f:IsEventRegistered("STORE_PRODUCT_DELIVERED"),client=="era")
        T.eq(f:IsEventRegistered("SHOW_LOOT_TOAST"),client=="forever")
        T.eq(f:AreAlertsEnabled(),false)
        if client=="era" then
            f:OnEvent("VARIABLES_LOADED")
            T.eq(f:IsEventRegistered("VARIABLES_LOADED"),false)
            f:OnEvent("PLAYER_ENTERING_WORLD")
            T.eq(f:AreAlertsEnabled(),true)
        end
        local seen
        H.stub(LootAlertSystem,"AddAlert",function(_,...) seen={n=select("#",...),...} end)
        f:OnEvent("SHOW_LOOT_TOAST","currency","coins",8,4,nil,false,7)
        T.eq(seen,nil)
        f:OnEvent("SHOW_LOOT_TOAST","currency","coins",8,4,nil,true,7)
        T.same(seen,{n=8,"coins",8,nil,nil,4,true,false,7})
        f:OnEvent("SHOW_LOOT_TOAST","item","loot",3,4,nil,true,7,false,true,true)
        T.eq(seen[9],false)
        T.eq(seen[10],true)
        T.eq(seen.n,client=="forever" and 11 or 10)
        f:OnEvent("SHOW_RATED_PVP_REWARD_TOAST","currency","coins",4,1)
        T.eq(seen[12],true)
        H.stub(NewToyAlertSystem,"AddAlert",function(_,id) seen=id end)
        f:OnEvent("NEW_TOY_ADDED",123)
        if client=="forever" then T.eq(seen,123) else T.eq(seen[12],true) end
    end)

    test("alert and gossip gaps: "..client.." seeded dungeon rewards wait for item continuations and respect suppression",function()
        local _,_,st=alertClient()
        local state=st.character.state()
        state.lfg={dungeons={[15]={name="Tower",typeID=1,subtypeID=3,iconID=20}},
            completion={id=15,money=50,strangers=2,items={{texture=8,id=6948,quantity=1,rewardType="item"}}}}
        local seen,ready
        H.stub(C_Scenario,"IsInScenario",function() return false end)
        H.stub(DungeonCompletionAlertSystem,"AddAlert",function(_,data) seen=data end)
        local visible=true
        H.stub(_G,"IslandsPartyPoseFrame",{IsVisible=function() return visible end})
        if client=="forever" then
            local container=CreateContinuableContainerForLFGRewards()
            T.eq(type(container.ContinueOnLoad),"function")
            H.stub(_G,"CreateContinuableContainerForLFGRewards",function()
                return {ContinueOnLoad=function(_,callback) ready=callback end}
            end)
        end
        AlertFrame:OnEvent("LFG_COMPLETION_REWARD")
        T.eq(seen,nil)
        T.eq(ready,nil)
        visible=false
        AlertFrame:OnEvent("LFG_COMPLETION_REWARD")
        if client=="forever" then T.eq(seen,nil); ready() end
        T.eq(seen.name,"Tower")
        T.eq(seen.rewards[1].texturePath,8)
        T.eq(seen.moneyAmount,50)
        local coalesced
        H.stub(InvasionAlertSystem,"AddCoalesceData",function(_,id,link) coalesced={id,link} end)
        if client=="forever" then H.stub(C_QuestInfoSystem,"GetQuestShouldToastCompletion",function() return false end)
        else H.stub(_G,"QuestUtils_IsQuestWorldQuest",function() return false end) end
        AlertFrame:OnEvent("QUEST_LOOT_RECEIVED",12,"item:6948")
        T.same(coalesced,{12,"item:6948"})
    end)

    if client=="forever" then
        test("quest log gaps: tooltip identity and active title pool follow the scroll frame",function()
            local from=alertClient()
            local s=QuestScrollFrame
            T.eq(QuestMapLog_GetCampaignTooltip(),s.CampaignTooltip)
            T.eq(QuestMapLog_GetStoryTooltip(),s.StoryTooltip)
            T.ok(s.CampaignTooltip~=s.StoryTooltip)
            local b=s.titleFramePool:Acquire()
            b.questID=45
            T.eq(QuestLogQuests_GetQuestButton(45),b)
            T.eq(QuestLogQuests_GetQuestButton(46),nil)
            s.titleFramePool:Release(b)
            T.eq(QuestLogQuests_GetQuestButton(45),nil)
            T.eq(from.QuestLogQuests_GetQuestButton,H.uiSourceDir(client) and "blizzard-ui" or "fake_questlog.lua")
        end)
        test("quest log gaps: abandon pins ID, switches popup, filters missing items and restores selection",function()
            local _,_,st=alertClient()
            local qs=st.character.state().quests
            qs[1]={id=32,title="A job",abandonItems={6948,999999,6948}}
            qs[2]={id=33,title="Other",abandonItems={999999}}
            C_QuestLog.SetSelectedQuest(33)
            local calls={}
            H.stub(_G,"StaticPopup_Hide",function(name) calls[#calls+1]={name} end)
            H.stub(_G,"StaticPopup_Show",function(...) calls[#calls+1]={...} end)
            QuestMapQuestOptions_AbandonQuest(32)
            T.eq(C_QuestLog.GetSelectedQuest(),33)
            T.eq(C_QuestLog.GetAbandonQuest(),32)
            T.same(calls,{{"ABANDON_QUEST"},{"ABANDON_QUEST_WITH_ITEMS","A job","Hearthstone, Hearthstone"}})
            calls={}
            QuestMapQuestOptions_AbandonQuest(33)
            T.same(calls,{{"ABANDON_QUEST_WITH_ITEMS"},{"ABANDON_QUEST","Other"}})
            T.eq(#qs,2)
        end)
        test("quest log gaps: sharing uses log index and tracking honors player restriction and limit",function()
            local _,_,st=alertClient()
            local profile=st.character.state()
            local qs=profile.quests
            qs[1]={id=71,title="Solo"}
            qs[2]={id=75,title="Group",pushable=true}
            local err
            -- Stock Lua can play a sound while it loads (MailFrame's OnLoad clicks a radio button): look at the new one only.
            for handle in pairs(st.activeSounds) do st.activeSounds[handle]=nil end
            QuestMapQuestOptions_ShareQuest(75)
            local _,sound=next(st.activeSounds)
            T.eq(sound and sound.kit,SOUNDKIT.IG_QUEST_LOG_OPEN)
            T.eq(qs.pushedID,nil)
            profile.group={}
            QuestMapQuestOptions_ShareQuest(71)
            T.eq(qs.pushedID,nil)
            QuestMapQuestOptions_ShareQuest(75)
            T.eq(qs.pushedID,75)
            QuestMapQuestOptions_TrackQuest(75)
            T.eq(QuestUtils_IsQuestWatched(75),true)
            H.stub(C_PlayerInfo,"IsPlayerNPERestricted",function() return true end)
            QuestMapQuestOptions_TrackQuest(75)
            T.eq(QuestUtils_IsQuestWatched(75),true)
            H.stub(C_PlayerInfo,"IsPlayerNPERestricted",function() return false end)
            QuestMapQuestOptions_TrackQuest(75)
            T.eq(QuestUtils_IsQuestWatched(75),false)
            H.stub(UIErrorsFrame,"AddMessage",function(_,...) err={...} end)
            H.stub(C_QuestLog,"GetNumQuestWatches",function() return Constants.QuestWatchConsts.MAX_QUEST_WATCHES end)
            QuestMapQuestOptions_TrackQuest(71)
            T.same(err,{OBJECTIVES_WATCH_TOO_MANY,1,0.1,0.1,1})
            T.eq(QuestUtils_IsQuestWatched(71),false)
        end)
        test("quest log gaps: world type overrides tag and Camelot hides icons but preserves dungeon text",function()
            alertClient()
            local tag,world=Enum.QuestTag,Enum.QuestTagType
            local dungeon=QUEST_TAG_ATLAS[tag.Dungeon]
            T.eq(QuestUtils_GetQuestTagAtlas(tag.Dungeon),dungeon)
            T.eq(QuestUtils_GetQuestTagAtlas(tag.Dungeon,world.Raid),QUEST_TAG_ATLAS[tag.Raid])
            T.eq(QuestUtils_GetQuestTagAtlas(tag.Dungeon,0),nil)
            T.eq(QuestUtils_GetQuestTagAtlas("DAILY"),"questlog-questtypeicon-daily")
            local tags={{tagID=tag.Dungeon,tagName="Vault"},{tagID=tag.Dungeon,worldQuestType=0},{tagID=tag.Group,tagName="Party"}}
            H.stub(C_QuestLog,"GetQuestTagInfo",function(id) return tags[id] end)
            T.eq(QuestUtils_IsQuestDungeonQuest(1),true)
            T.eq(QuestUtils_IsQuestDungeonQuest(2),nil)
            T.eq(QuestUtils_IsQuestDungeonQuest(4),nil)
            T.same({QuestUtil.GetQuestTypeDetails(1)},{tag.Dungeon,"Vault",dungeon})
            T.eq(QuestUtils_GetQuestTypeIconMarkupString(1),"Vault")
            T.eq(QuestUtils_GetQuestTypeIconMarkupString(4),nil)
            local lines={}
            local tip={AddLine=function(_,...) lines[#lines+1]={...} end}
            QuestUtils_AddQuestTypeToTooltip(tip,3,WHITE_FONT_COLOR)
            QuestUtils_AddQuestTypeToTooltip(tip,1,WHITE_FONT_COLOR)
            T.same(lines,{{"Vault",WHITE_FONT_COLOR:GetRGB()}})
            H.stub(QuestUtilsOverrides,"questTagIconHidden",false)
            QuestUtils_AddQuestTagLineToTooltip(tip,"Party",tag.Group,nil,WHITE_FONT_COLOR,12,13)
            T.eq(lines[2][1],CreateAtlasMarkup(QUEST_TAG_ATLAS[tag.Group],12,13).." Party")
        end)
        test("quest log gaps: ordinary rows refresh, hide filtered quests, release titles and reset layout",function()
            local _,_,st=alertClient()
            local qs=st.character.state().quests
            qs[1]={header=true,title="Valley"}
            qs[2]={id=92,title="Wolves",elite=true,level=13,watched=true}
            qs[3]={id=93,title="Hidden",hidden=true}
            qs[4]={id=94,title="Bounty",isBounty=true}
            H.stub(C_QuestLog,"GetQuestTagInfo",function(id)
                if id==92 then return {tagID=Enum.QuestTag.Dungeon,tagName="Dungeon"} end
            end)
            QuestLogQuests_Update()
            local s=QuestScrollFrame
            T.eq(s.titleFramePool:GetNumActive(),1)
            T.eq(s.headerFramePool:GetNumActive(),1)
            local b=QuestLogQuests_GetQuestButton(92)
            T.eq(b.questLogIndex,2)
            T.eq(b.info.header.title,"Valley")
            T.eq(b:GetParent(),s.Contents)
            T.eq(b.Text:GetText(),"[13+] Wolves")
            T.eq(b.TagText:GetText(),"(Dungeon)")
            T.ok(b.Checkbox.CheckMark:IsShown())
            T.eq(b.layoutIndex,3)
            T.eq(QuestMapFrame:GetLastLayoutIndex(),3)
            qs[1].collapsed=true
            QuestLogQuests_Update()
            T.eq(QuestLogQuests_GetQuestButton(92),nil)
            T.eq(b.info,nil)
            T.eq(b:IsShown(),false)
            qs[1].collapsed=false
            qs[2]={id=99,title="Farm",level=2}
            QuestLogQuests_Update()
            local other=QuestLogQuests_GetQuestButton(99)
            T.eq(other.Text:GetText(),"[2] Farm")
            T.eq(other.TagText:IsShown(),false)
            T.eq(other.Checkbox.CheckMark:IsShown(),false)
            T.eq(QuestLogQuests_GetQuestButton(92),nil)
            T.eq(QuestMapFrame:GetLastLayoutIndex(),3)
        end)
        test("quest log gaps: literal objective search and count include quests outside the filter",function()
            local _,_,st=alertClient()
            local qs=st.character.state().quests
            qs[1]={id=551,title="Explore",objectives={{text="Find [A]"},{text="Return",done=true}}}
            qs[2]={id=552,title="Wolves"}
            qs[3]={id=553,title="World",isTask=true}
            local s=QuestScrollFrame
            s.SearchBox:SetText("[a]")
            QuestLogQuests_Update()
            T.eq(s.titleFramePool:GetNumActive(),1)
            T.eq(s.objectiveFramePool:GetNumActive(),1)
            for row in s.objectiveFramePool:EnumerateActive() do
                T.eq(row.Text:GetText(),"Find [A]")
                T.eq(row.questID,551)
            end
            local _,count=C_QuestLog.GetNumQuestLogEntries()
            T.eq(QuestLogQuestCount:GetText(),QUEST_LOG_COUNT_TEMPLATE:format("|cffffffff",count,Constants.QuestLogConsts.MAXIMUM_NUM_QUESTS_LOG_CAN_ACCEPT))
            s.SearchBox:SetText("")
            QuestLogQuests_Update()
            T.eq(s.titleFramePool:GetNumActive(),2)
            T.eq(QuestLogQuests_GetQuestButton(553),nil)
        end)
        local function campaignFixture()
            local _,_,st=alertClient()
            H.clock(st)
            local qs=st.character.state().quests
            qs[1]={header=true,title="Campaign",campaignID=41,classification=Enum.QuestClassification.Campaign}
            qs[2]={id=711,title="An errand",level=10,campaignID=41}
            qs[3]={header=true,title="Zone"}
            qs[4]={id=712,title="Homecoming",level=11}
            qs.campaigns={[41]={state=Enum.CampaignState.InProgress,info={name="Journey",hideFutureChapters=true,uiTextureKit="Forest"},
                chapterIDs={81,82,83},currentChapterID=82}}
            qs.chapters={[81]={info={name="The past"},complete=true},
                [82]={info={name="The present",description="Find a path",rewardQuestID=0},questIDs={711}},
                [83]={info={name="The future"}}}
            return qs,st
        end
        test("quest log gaps: campaign header precedes ordinary quests and journey tooltip hides spoilers",function()
            local qs,st=campaignFixture()
            local s=QuestScrollFrame
            T.eq(C_QuestLog.GetInfo(1).questClassification,Enum.QuestClassification.Campaign)
            QuestLogQuests_Update()
            T.eq(s.campaignHeaderFramePool:GetNumActive(),1)
            local b=s.campaignHeaderFramePool:GetNextActive()
            T.eq(b:GetCampaign(),CampaignCache:Get(41))
            T.eq(b:GetQuestLogIndex(),1)
            T.eq(b.Text:GetText(),"Journey")
            T.eq(b.Background:GetAtlas(),"Campaign_Forest")
            T.eq(b.CollapseButton.Icon:GetAtlas(),"common-button-list-minus")
            T.eq(b.LoreButton.mode,"overview")
            T.eq(b.Progress:GetText(),CAMPAIGN_PROGRESS_CHAPTERS:format(1,3))
            T.eq(b.layoutIndex,1)
            T.eq(QuestLogQuests_GetQuestButton(711).layoutIndex,2)
            T.ok(s.Contents.Separator:IsShown())
            T.eq(s.Contents.Separator.layoutIndex,3)
            T.eq(QuestLogQuests_GetQuestButton(712).layoutIndex,5)
            b:OnEnter()
            local t=QuestMapLog_GetCampaignTooltip()
            T.ok(t:IsShown())
            T.eq(t.Title:GetText(),"Journey")
            T.eq(t.ChapterTitle:GetText(),CAMPAIGN_PROGRESS_CHAPTERS_PERCENT_TOOLTIP:format(33))
            local text=t.Description:GetText()
            T.ok(text:find(GREEN_FONT_COLOR:WrapTextInColorCode("The past"),1,true))
            T.ok(text:find(HIGHLIGHT_FONT_COLOR:WrapTextInColorCode("The present"),1,true))
            T.eq(text:find("The future",1,true),nil)
            local ticker=t.ticker
            T.ok(ticker)
            qs.chapters[82].complete=true
            st.advance(0.25)
            T.eq(t.ChapterTitle:GetText(),CAMPAIGN_PROGRESS_CHAPTERS_PERCENT_TOOLTIP:format(66))
            b:OnLeave()
            T.ok(ticker:IsCancelled())
            T.eq(t:IsShown(),false)
            T.eq(t.ticker,nil)
            qs[1].collapsed=true
            QuestLogQuests_Update()
            T.eq(QuestLogQuests_GetQuestButton(711),nil)
            T.eq(s.campaignHeaderFramePool:GetNumActive(),1)
            T.eq(s.campaignHeaderFramePool:GetNextActive().CollapseButton.Icon:GetAtlas(),"common-button-list-plus")
        end)
        test("quest log gaps: stalled and minimal campaign headers, first chapter fallback and container suppression",function()
            local qs=campaignFixture()
            local c=qs.campaigns[41]
            c.state=Enum.CampaignState.Stalled
            c.failureReason={text="Visit town",mapID=947,questID=19}
            c.chapterIDs={83}
            QuestLogQuests_Update()
            local s=QuestScrollFrame
            local b=s.campaignHeaderFramePool:GetNextActive()
            T.ok(b)
            T.eq(b.NextObjective.Text:GetText(),"Visit town")
            T.eq(b.NextObjective.mapID,947)
            T.eq(b.NextObjective.questID,19)
            T.ok(b.NextObjective:IsShown())
            b:ShowTooltip()
            local t=QuestMapLog_GetCampaignTooltip()
            T.eq(t.Description:GetText(),LIGHTGRAY_FONT_COLOR:WrapTextInColorCode("The future"))
            b:OnLeave()
            b:GetCampaign().isContainerCampaign=true
            b:ShowTooltip()
            T.eq(t:IsShown(),false)
            qs[1].useMinimalHeader=true
            T.eq(C_QuestLog.GetInfo(1).useMinimalHeader,true)
            QuestLogQuests_Update()
            T.eq(s.campaignHeaderFramePool:GetNumActive(),0)
            local small=s.campaignHeaderMinimalFramePool:GetNextActive()
            T.eq(small.Text:GetText(),"Journey")
            T.eq(small:GetButtonType(),QuestLogButtonTypes.HeaderCampaignMinimal)
        end)
        test("quest log gaps: war campaign tooltip switches between active, missing and completed chapters",function()
            local qs=campaignFixture()
            local c=qs.campaigns[41]
            c.info.isWarCampaign=true
            c.failureReason={text="Need a key"}
            QuestLogQuests_Update()
            local b=QuestScrollFrame.campaignHeaderFramePool:GetNextActive()
            T.ok(b)
            b:ShowTooltip()
            local t=QuestMapLog_GetCampaignTooltip()
            T.eq(t.ChapterTitle:GetText(),"The present")
            T.eq(t.Description:GetText(),"Find a path")
            T.eq(t.ItemTooltip:IsShown(),false)
            c.currentChapterID=84
            t:SetCampaign(b:GetCampaign())
            T.eq(t.ChapterTitle:GetText(),"Journey")
            T.eq(t.Description:GetText(),"Need a key")
            c.currentChapterID=nil
            c.state=Enum.CampaignState.Complete
            t:SetCampaign(b:GetCampaign())
            T.eq(t.Description:GetText(),WAR_CAMPAIGN_DONE_DESCRIPTION)
            T.eq(t.CompleteRewardText:IsShown(),false)
            b:OnLeave()
        end)
        test("quest log gaps: story header and tooltip track achievement progress and clear stale checkmarks",function()
            local _,_,st=alertClient()
            local profile=st.character.state()
            local map=QuestMapFrame:GetParent():GetMapID()
            profile.quests.zoneStories={[map]={achievementID=9001,storyMapID=947}}
            local criteria={{criteriaString="First",completed=true},{criteriaString="Second"}}
            profile.achievements={[9001]={criteria=criteria}}
            QuestLogQuests_Update()
            local contents=QuestScrollFrame.Contents
            local h=contents.StoryHeader
            T.ok(h:IsShown())
            T.eq(h.Text:GetText(),C_Map.GetMapInfo(947).name)
            T.eq(h.Progress:GetText(),QUEST_STORY_STATUS:format(1,2))
            T.eq(contents.Separator:IsShown(),false)
            h:OnEnter()
            local t=QuestMapLog_GetStoryTooltip()
            T.ok(t:IsShown())
            T.ok(h.HighlightTexture:IsShown())
            T.eq(t.Title:GetText(),h.Text:GetText())
            T.eq(t.ProgressCount:GetText(),STORY_CHAPTERS:format(1,2))
            T.eq(t.Lines[1]:GetText(),GREEN_FONT_COLOR_CODE.."First"..FONT_COLOR_CODE_CLOSE)
            T.eq(t.Lines[2]:GetText(),"Second")
            T.ok(t.CheckMarks[1]:IsShown())
            criteria[1].completed=false
            criteria[2]=nil
            h:ShowTooltip()
            T.eq(t.CheckMarks[1]:IsShown(),false)
            T.eq(t.Lines[2]:IsShown(),false)
            T.eq(t.ProgressCount:GetText(),STORY_CHAPTERS:format(0,1))
            h:OnLeave()
            T.eq(t:IsShown(),false)
            T.eq(h.HighlightTexture:IsShown(),false)
            profile.quests.zoneStories={}
            QuestLogQuests_Update()
            T.eq(h:IsShown(),false)
        end)
        test("quest log gaps: search expands and restores campaign headers without skipping following rows",function()
            local qs,st=campaignFixture()
            qs[1].headerSortKey=83
            qs[1].collapsed=true
            T.eq(C_QuestLog.GetInfo(1).headerSortKey,83)
            T.eq(C_QuestLog.GetInfo(2).headerSortKey,"Zone")
            local s=QuestScrollFrame
            T.eq(QuestMapFrame.QuestsFrame.ScrollFrame,s)
            T.eq(st.installedFrom.QuestLogQuests_Update,H.uiSourceDir(client) and "blizzard-ui" or "fake_questlog.lua")
            QuestLogQuests_Update()
            s.SearchBox:SetText("unmatched")
            T.eq(qs[1].collapsed,false)
            T.eq(s.titleFramePool:GetNumActive(),0)
            T.ok(s.NoSearchResultsText:IsShown())
            T.eq(s.EmptyText:IsShown(),false)
            s.SearchBox:SetText("ERRAND")
            T.ok(QuestLogQuests_GetQuestButton(711))
            T.eq(QuestLogQuests_GetQuestButton(712),nil)
            T.eq(s.NoSearchResultsText:IsShown(),false)
            s.SearchBox:Clear()
            T.eq(qs[1].collapsed,true)
            T.eq(QuestLogQuests_GetQuestButton(711),nil)
            T.ok(QuestLogQuests_GetQuestButton(712))
        end)
        test("quest log gaps: campaign texture kits hide missing art and collapse icons change with state",function()
            alertClient()
            local b=CreateFrame("Button",nil,UIParent)
            b.Icon=b:CreateTexture()
            CollapseButtonMixin.UpdateCollapsedState(b,true)
            T.eq(b.Icon:GetAtlas(),"common-button-list-plus")
            T.eq(b.collapsed,true)
            local regions={Icon="Campaign_%s",Absent="%s"}
            SetupTextureKitOnRegions("Forest",b,regions)
            T.eq(b.Icon:GetAtlas(),"Campaign_Forest")
            SetupTextureKitOnRegions(nil,b,regions,true)
            T.eq(b.Icon:IsShown(),false)
        end)
        test("quest log gaps: title text moves one pixel then returns to its offset",function()
            alertClient()
            local b=CreateFrame("Button",nil,UIParent)
            b.Text=b:CreateFontString()
            b.Text:SetPoint("LEFT",8,-2)
            QuestMapLogTitleButton_OnMouseDown(b)
            local function offsets() local _,_,_,x,y=b.Text:GetPoint(1) return {x,y} end
            T.same(offsets(),{9,-3})
            QuestMapLogTitleButton_OnMouseUp(b)
            T.same(offsets(),{8,-2})
        end)
    end

    test("scroll controller gaps: "..client.." axis selection includes both horizontal point offsets",function()
        local from=alertClient()
        local c=CreateFromMixins(ScrollControllerMixin)
        local frame=CreateFrame("Frame",nil,UIParent)
        frame:SetPoint("TOPLEFT",UIParent,"TOPLEFT",13,-27)
        frame:SetSize(51,43)
        c:SetHorizontal(false)
        T.eq(c:IsHorizontal(),false)
        c:SetFrameExtent(frame,67)
        T.eq(c:GetFrameExtent(frame),67)
        T.eq(c:GetUpper(frame),frame:GetTop())
        T.eq(c:GetLower(frame),frame:GetBottom())
        T.same({c:SelectPointComponent(frame)},{-27})
        local x,y=InputUtil.GetCursorPosition(frame)
        T.eq(c:SelectCursorComponent(frame),y)
        c:SetHorizontal(true)
        c:SetFrameExtent(frame,82)
        T.same({frame:GetSize()},{82,67})
        T.eq(c:GetUpper(frame),frame:GetLeft())
        T.eq(c:GetLower(frame),frame:GetRight())
        T.same({c:SelectPointComponent(frame)},{13,-27})
        T.eq(c:SelectCursorComponent(frame),x)
        T.eq(ScrollDirectionUtil.GetFrameExtent(frame,true),82)
        T.eq(ScrollDirectionMixin.GetLower(c,frame),frame:GetRight())
        T.eq(from["ScrollControllerMixin.SetHorizontal"],H.uiSourceDir(client) and "blizzard-ui" or "fake_scrollcontroller.lua")
    end)
    test("scroll controller gaps: "..client.." wheel direction, explicit pan factor, lock and saturation",function()
        alertClient()
        local c=CreateFromMixins(ScrollControllerMixin)
        T.eq(IsScrollController(c),nil)
        c:OnLoad()
        T.ok(IsScrollController(c))
        T.eq(c:GetPanExtentPercentage(),.1)
        T.eq(c:GetWheelPanPercentage(),.2)
        T.ok(c:IsScrollAllowed())
        T.ok(c:IsAtBegin())
        c:OnMouseWheel(-4)
        T.eq(c:GetScrollPercentage(),.2)
        c:ScrollDecrease(.5)
        T.eq(c:GetScrollPercentage(),.1)
        c:SetScrollAllowed(false)
        c:ScrollIncrease(10)
        T.eq(c:GetScrollPercentage(),.1)
        c:SetScrollAllowed(true)
        c:SetPanExtentPercentage(-1)
        T.eq(c:GetPanExtentPercentage(),0)
        c:SetPanExtentPercentage(1.1)
        T.eq(c:GetPanExtentPercentage(),1)
        T.eq(c:GetWheelPanPercentage(),1)
        c:ScrollIncrease()
        T.ok(c:IsAtEnd())
        c:OnMouseWheel(0)
        T.ok(c:IsAtBegin())
        c:SetScrollPercentage(1-MathUtil.Epsilon/2)
        T.ok(c:IsAtEnd())
        c.wheelPanScalar=0
        c:OnLoad()
        T.eq(c:GetWheelPanPercentage(),0)
    end)
    test("scroll controller gaps: "..client.." snap rounds once, enforces minimum movement and handles zero range",function()
        alertClient()
        local c=CreateFromMixins(ScrollControllerMixin)
        c:OnLoad()
        local visible=.2
        c.GetVisibleExtentPercentage=function() return visible end
        c:EnableSnapToInterval()
        T.eq(c:GetIntervalRange(),4)
        c:SetScrollPercentage(.375)
        T.eq(c:GetScrollPercentage(),.5)
        c:SetPanExtentPercentage(.01)
        c:ScrollIncrease()
        T.eq(c:GetScrollPercentage(),.75)
        c:OnMouseWheel(1)
        T.eq(c:GetScrollPercentage(),.5)
        c:ScrollInDirection(1,ScrollControllerMixin.Directions.Decrease)
        T.eq(c:GetScrollPercentage(),0)
        visible=0
        T.eq(c:GetIntervalRange(),0)
        c:SetScrollPercentage(.37)
        T.eq(c:GetScrollPercentage(),.37)
        visible=1
        T.eq(c:GetIntervalRange(),0)
        c:SetScrollPercentage(1.5)
        T.eq(c:GetScrollPercentage(),1)
    end)
    test("scroll controller gaps: "..client.." cached ease-out progresses over 110 milliseconds and can be cancelled",function()
        local _,_,st=alertClient()
        H.clock(st)
        st.character.state().player.tick=.055
        local c=CreateFromMixins(ScrollControllerMixin)
        c:OnLoad()
        c:SetInterpolateScroll(true)
        T.eq(c:CanInterpolateScroll(),true)
        local it=c:GetScrollInterpolator()
        T.ok(it)
        T.eq(c:GetScrollInterpolator(),it)
        local values={}
        c:Interpolate(1,function(x) values[#values+1]=x end)
        T.eq(it:GetInterpolateTo(),1)
        T.ok(math.abs(values[1]-math.sqrt(.5))<1e-6)
        st.advance(.055)
        T.eq(values[2],1)
        T.eq(it:GetInterpolateTo(),nil)
        T.eq(c:GetScrollPercentage(),0)
        c:Interpolate(.4,function(x) values[#values+1]=x end)
        it:Cancel()
        st.advance(.055)
        T.eq(#values,3)
        T.eq(it:GetInterpolateTo(),nil)
    end)
    test("scroll controller gaps: "..client.." linear retarget cancels old timer and finishes synchronous changes once",function()
        local _,_,st=alertClient()
        H.clock(st)
        st.character.state().player.tick=.125
        local it=CreateInterpolator(InterpolatorUtil.InterpolateLinear)
        T.ok(it)
        local values,done={},0
        local function set(x) values[#values+1]=x end
        local function finish() done=done+1 end
        it:Interpolate(2,10,.5,set,finish)
        T.same(values,{4})
        it:Interpolate(4,4,.125,set,finish)
        T.eq(it:GetInterpolateTo(),10)
        it:Interpolate(4,0,.25,set,finish)
        T.same(values,{4,2})
        st.advance(.125)
        T.same(values,{4,2,0})
        T.eq(done,1)
        it:Interpolate(0,3,-1,set,finish)
        T.eq(done,2)
        T.same(values,{4,2,0,3})
        T.eq(it:GetInterpolateTo(),nil)
        T.eq(it.timer,nil)
    end)

    local function mapScrollFixture()
        local from=alertClient()
        local map=CreateFrame("Frame",nil,UIParent)
        local s=Mixin(CreateFrame("ScrollFrame",nil,map),MapCanvasScrollControllerMixin)
        s:SetSize(200,100)
        s.Child=CreateFrame("Frame",nil,s)
        s.Child:SetSize(400,200)
        s.Child.TiledBackground=s.Child:CreateTexture()
        s:SetScrollChild(s.Child)
        s.Child.GetLeft=function() return 0 end
        s.Child.GetTop=function() return 200 end
        s.GetCursorPosition=function() return s.cx or 100,s.cy or 100 end
        function map:OnCanvasScaleChanged() self.scales=(self.scales or 0)+1 end
        function map:OnCanvasPanChanged() self.pan=true end
        function map:UpdateAreaTriggers(rect) self.area=rect end
        function map:SetPinPostProcessDirty() self.dirty=true end
        function map:OnCanvasSizeChanged() self.sizeChanged=true end
        function map:AddMaskableTexture(t) self.mask=t end
        s:OnLoad()
        s.zoomLevels={{scale=.5,layerIndex=1},{scale=1,layerIndex=1},{scale=2,layerIndex=2}}
        s.baseScale=.5
        s.targetScale=1
        return s,map,from
    end
    test("map scroll gaps: "..client.." normalized centers, bounds, cached view and rectangle mutations",function()
        local s,map,from=mapScrollFixture()
        T.eq(s:GetMap(),map)
        s:SetNormalizedHorizontalScroll(.625)
        s:SetNormalizedVerticalScroll(.5)
        T.eq(s:GetHorizontalScroll(),150)
        T.eq(s:GetNormalizedVerticalScroll(),.5)
        local view=s:GetViewRect()
        T.eq(view:GetWidth(),.5)
        T.same({view:GetCenter()},{.625,.5})
        T.eq(s:GetViewRect(),view)
        s:MarkViewRectDirty()
        T.ok(s:GetViewRect()~=view)
        T.ok(s:GetMinZoomViewRect():EnclosesRect(s:GetMaxZoomViewRect()))
        view:SetSize(.2,.4)
        view:SetCenter(.5,.5)
        view:Move(.1,0)
        view:Stretch(.01,.01)
        T.ok(view:IntersectsRect(CreateRectangle(.5,.55,.25,.35)))
        view:Reset()
        T.ok(view:IsEmpty())
        T.same({s:NormalizeUIPosition(500,220)},{1,0})
        T.same({s:CalculateZoomScaleAndPositionForAreaInViewRect(.25,.75,.25,.75,0,1,1,0)},{1,.5,.5})
        local x=s:CalculateScrollExtentsAtScale(.25)
        T.eq(x,client=="era" and 1 or .5)
        T.eq(from["MapCanvasScrollControllerMixin.GetViewRect"],H.uiSourceDir(client) and "blizzard-ui" or "fake_mapscroll.lua")
    end)
    test("map scroll gaps: "..client.." zoom requests clamp, smooth update pans and dispatches changes",function()
        local s,map=mapScrollFixture()
        T.eq(s:GetCanvasScale(),1)
        s:OnUpdate(.02)
        T.eq(map.area,s:GetViewRect())
        T.ok(map.pan)
        T.eq(s:GetCurrentLayerIndex(),1)
        T.same({s:GetCurrentZoomRange()},{.5,2})
        s:SetZoomTarget(8)
        T.eq(s.targetScale,2)
        T.ok(s:IsZoomingIn())
        s:SetPanTarget(.625,.5)
        s:OnUpdate(.02)
        T.ok(s.currentScale>1 and s.currentScale<2)
        T.ok(s.currentScrollX>.5 and s.currentScrollX<.625)
        s:SetShouldZoomInstantly(true)
        s:ZoomIn()
        T.ok(s:IsAtMaxZoom())
        T.eq(s.Child:GetScale(),2)
        s:ResetZoom()
        T.ok(s:IsAtMinZoom())
        T.eq(s:CanPan(),false)
        s:MarkCanvasDirty()
        T.eq(s.currentScale,nil)
        T.eq(s:GetCurrentScrollX(),.5)
        s:OnHide()
        T.eq(s.currentScrollY,nil)
    end)
    test("map scroll gaps: "..client.." wheel targeting, navigation fallback and click distance",function()
        local s,map=mapScrollFixture()
        s:OnUpdate(.01)
        s.mapID=999999
        s:SetShouldNavigateOnClick(true)
        s:SetShouldZoomInOnClick(true)
        map.ProcessCanvasClickHandlers=function() return false end
        map.NavigateToCursor=function() map.nav=true; return false end
        H.stub(C_Map,"GetMapInfoAtPosition",function() end)
        s:OnMouseDown("LeftButton")
        T.ok(s:IsPanning())
        T.eq(s:WouldCursorPositionBeClick("LeftButton",104,100),client=="forever")
        s:OnMouseUp("LeftButton")
        T.ok(map.nav)
        T.eq(s.targetScale,client=="era" and 1 or 2)
        s:SetMouseWheelZoomMode(MAP_CANVAS_MOUSE_WHEEL_ZOOM_BEHAVIOR_NONE)
        s:OnMouseWheel(-1)
        T.eq(s.targetScale,client=="era" and 1 or 2)
        s:SetMouseWheelZoomMode(MAP_CANVAS_MOUSE_WHEEL_ZOOM_BEHAVIOR_SMOOTH)
        s:OnMouseWheel(1)
        T.eq(s.targetScale,1.075)
        T.eq(s.targetScrollX,.25)
        s:OnMouseDown("LeftButton")
        s.cx=80
        s:OnUpdate(.01)
        T.eq(s.targetScrollX,.55)
        T.ok(s.accumulatedMouseDeltaX>0)
        s:AccumulateMouseDeltas(.01,-.05,0)
        T.ok(s.accumulatedMouseDeltaX<0)
    end)
    test("map scroll gaps: "..client.." art layers determine zoom steps and crossfade",function()
        local s,map=mapScrollFixture()
        H.stub(C_Map,"GetMapArtLayers",function()
            return {{layerWidth=400,layerHeight=200,minScale=1,maxScale=2,additionalZoomSteps=1},
                {minScale=4,maxScale=4}}
        end)
        H.stub(C_Map,"GetMapArtBackgroundAtlas",function() return "TestMap" end)
        if client=="forever" then SoftCursor:Hide() end
        s:SetMapID(947)
        T.eq(s.zoomLevels[2].scale,.75)
        T.eq(#s.zoomLevels,4)
        T.ok(map.sizeChanged and map.dirty)
        T.eq(s.Child.TiledBackground:GetWidth(),800)
        s.currentScale,s.targetScale=1.5,2
        local layers={}
        for i=1,3 do layers[{GetLayerIndex=function() return i end,SetLayerAlpha=function(self,a) self.a=a end}]=true end
        s:AdjustDetailLayerAlpha({EnumerateActive=function() return pairs(layers) end})
        for layer in pairs(layers) do T.eq(layer.a,({1,.5,0})[layer:GetLayerIndex()]) end
    end)
    if client=="forever" then
        test("map scroll gaps: forever gamepad speed, zoom, hidden cursor and instant movement",function()
            local s=mapScrollFixture()
            s:OnUpdate(.01)
            s:SetGamepadPanMagnitude(-1)
            T.eq(s:GetTraversalSpeedMultiplier(),.5)
            s.gamepadZoomSpeed=2
            s:GamepadZoom(-1)
            T.ok(s:IsGamepadZoomingOut())
            s:SetGamepadZoom(0)
            s:SetGamepadScrollSpeed(20,-10)
            s:OnUpdate(.5)
            T.same({s.currentScrollX,s.currentScrollY},{.55,.55})
            SoftCursor:Hide()
            T.same({s:GetGamepadCursorPosition()},{0,0})
            s:CreateGamepadCursorLines()
            s:UpdateGamepadCursorLines()
            T.eq(s.gamepadOverlayFrame:IsShown(),false)
        end)
    end

    test("map scroll gaps: "..client.." stock world map uses measured scale and accepts seeded scroll bounds",function()
        alertClient()
        local map=WorldMapFrame
        local sc=map:GetCanvasContainer()
        T.eq(sc:GetMap(),map)
        T.eq(sc:GetCanvasScale(),map:GetCanvasScale())
        T.eq(sc:GetCurrentScrollX(),.5)
        sc:SetSize(200,100)
        sc.Child:SetSize(400,200)
        sc.zoomLevels={{scale=1},{scale=3}}
        sc.currentScale=1
        sc:SetNormalizedHorizontalScroll(.625)
        T.eq(sc:GetViewRect():GetCenterH(),.625)
        map:PanAndZoomTo(.625,.25)
        T.eq(sc.targetScale,3)
        T.eq(sc.targetScrollY,.25)
    end)
    local function castFixture(plate)
        local from,_,st=alertClient()
        H.clock(st)
        local b=CreateFrame("StatusBar",nil,UIParent,plate and "NamePlateCastingBarTemplate" or "CastingBarFrameTemplate")
        b:SetPoint("TOPLEFT",UIParent,"TOPLEFT",15,-5)
        b:SetSize(200,12)
        if not plate then b:OnLoad() end
        b:SetUnit("player",false,true)
        local state=st.character.state()
        local cast={name="Forest",text="Forest spell",startTime=GetTime(),duration=2,spellID=45,castID="A",texture=123}
        state.casting={player=cast}
        return b,cast,from
    end
    test("cast bar gaps: "..client.." cast events filter unit and ID, refresh delays, expose time and unregister",function()
        local b,c,from=castFixture()
        T.ok(b:IsEventRegistered("UNIT_SPELLCAST_START"))
        b:SetCastTimeTextShown(true)
        b:OnEvent("UNIT_SPELLCAST_START","target")
        T.eq(b.casting,nil)
        b:OnEvent("PLAYER_ENTERING_WORLD")
        T.ok(b.casting and b:IsShown())
        T.eq(b.spellID,45)
        T.eq(b.castID,"A")
        T.eq(b.Text:GetText(),"Forest spell")
        T.eq(b.Icon:GetTexture(),123)
        T.eq(b:GetTypeInfo(b.barType).filling,"ui-castingbar-filling-standard")
        T.eq(issecretvalue(b.barType),client=="era")
        b:OnUpdate(.5)
        T.eq(b:GetValue(),.5)
        if client=="forever" then T.eq(b.CastTimeText:GetText(),CAST_BAR_CAST_TIME:format(1.5)) end
        c.duration=3
        b:OnEvent("UNIT_SPELLCAST_DELAYED","player")
        T.eq(b.maxValue,3)
        b:OnEvent("UNIT_SPELLCAST_STOP","player","B")
        T.ok(b.casting)
        b:OnEvent("UNIT_SPELLCAST_STOP","player","A")
        T.eq(b.casting,nil)
        T.eq(b:GetValue(),3)
        T.eq(b.Spark:IsShown(),false)
        b:SetUnit(nil)
        T.eq(b:IsEventRegistered("UNIT_SPELLCAST_START"),false)
        T.eq(b:IsShown(),false)
        T.eq(from["CastingBarMixin.HandleCastStart"],H.uiSourceDir(client) and "blizzard-ui" or "fake_castbar.lua")
    end)
    test("cast bar gaps: "..client.." trade filtering, interruptibility, shields and failure guards",function()
        local b,c=castFixture()
        c.tradeskill=true
        b:OnEvent("UNIT_SPELLCAST_START","player")
        T.eq(b:IsShown(),false)
        b.showTradeSkills=true
        c.notInterruptible=true
        b:OnEvent("UNIT_SPELLCAST_START","player")
        T.eq(b:GetTypeInfo(b.barType).sparkFx,"CraftingGlow")
        c.tradeskill=false
        b.HideIconWhenNotInterruptible=true
        b:OnEvent("UNIT_SPELLCAST_NOT_INTERRUPTIBLE","player")
        T.eq(b:IsInterruptable(),false)
        T.eq(b.Icon:IsShown(),false)
        T.ok(b.BorderShield:IsShown())
        b:OnEvent("UNIT_SPELLCAST_INTERRUPTIBLE","player")
        T.ok(b:IsInterruptable() and b.Icon:IsShown())
        b:OnEvent("UNIT_SPELLCAST_FAILED","player","old")
        T.ok(b.casting)
        b:OnEvent("UNIT_SPELLCAST_FAILED","player","A")
        T.eq(b.Text:GetText(),FAILED)
        T.eq(b.casting,nil)
        b:ApplyInterruptFilledState()
        T.eq(b:GetValue(),2)
        T.eq(b.Spark:IsShown(),false)
    end)
    test("cast bar gaps: "..client.." channel counts down, updates on delay and handles interruptions",function()
        local b,c=castFixture()
        c.channel=true
        b:OnEvent("PLAYER_ENTERING_WORLD")
        T.ok(b.channeling)
        T.eq(b:GetValue(),2)
        b:OnUpdate(.25)
        T.eq(b:GetValue(),1.75)
        c.duration=2.5
        b:OnEvent("UNIT_SPELLCAST_CHANNEL_UPDATE","player")
        T.eq(b:GetValue(),2.5)
        b:OnEvent("UNIT_SPELLCAST_CHANNEL_STOP","player","A",45,"unknown")
        T.eq(b.channeling,nil)
        T.eq(b.Text:GetText(),INTERRUPTED)
        b:OnEvent("UNIT_SPELLCAST_CHANNEL_START","player")
        b:OnUpdate(3)
        T.eq(b.channeling,nil)
        T.eq(b.Spark:IsShown(),false)
    end)
    test("cast bar gaps: "..client.." nameplate preview shares alpha, highlights, hides in name and widget modes",function()
        local b=castFixture(true)
        T.ok(b:ShouldShowCastBar())
        local extra=CreateFrame("Frame",nil,UIParent)
        b:AddWidgetForFade(extra)
        b:ApplyAlpha(.4)
        T.ok(math.abs(extra:GetAlpha()-.4)<.001)
        b:SetHighlightImportantCasts(true)
        b:SetHighlightWhenCastTarget(true)
        local data={isImportantSpell=true,isSpellTarget=true,targetName="Ally"}
        b:SimulateCast(data)
        T.eq(data.castTime,3)
        T.eq(b.Text:GetText(),UNIT_NAMEPLATES_SPELL_NAME_PREVIEW)
        T.eq(b.CastTargetNameText:GetText(),"Ally")
        T.ok(b:GetIsHighlightedImportantCast() and b.ImportantCastIndicator:IsShown())
        T.ok(b:GetIsHighlightedCastTarget() and b.CastTargetIndicator:IsShown())
        T.eq(extra:GetAlpha(),1)
        b:SetShowOnlyName(true)
        T.eq(b:IsShown(),false)
        b:SetShowOnlyName(false)
        T.ok(b:IsShown())
        b:SetWidgetsOnlyMode(true)
        T.eq(b:ShouldShowCastBar(),false)
        b:SetWidgetsOnlyMode(false)
        b:SetIconShown(false)
        b:SetNameTextShown(false)
        b:SetTargetNameTextShown(false)
        T.eq(b.Icon:IsShown(),false)
        T.eq(b.Text:IsShown(),false)
        T.eq(b.CastTargetNameText:IsShown(),false)
        b:OnUpdate(3)
        T.eq(b.casting,nil)
    end)
    test("cast bar gaps: "..client.." nameplate style swaps border, shield and spark and restores modern anchoring",function()
        local b=castFixture(true)
        local opts={useClassicCastBar=true,hideIconWhenNotInterruptible=true,horizontalScale=1,verticalScale=1,
            castBarBorderWidth=180,castBarBorderHeight=32,castBarShieldWidth=14,castBarShieldHeight=16,
            castIconWidth=15,castIconHeight=15}
        b:ApplyStyleAndAnchoring(opts)
        T.ok(b.Border:IsShown())
        T.eq(b.Spark.offsetY,-1)
        T.ok(math.abs(b.Border:GetWidth()-180)<1)
        b:OnEvent("UNIT_SPELLCAST_START","player")
        T.ok(b.casting)
        opts.useClassicCastBar=false
        opts.spellNameInsideCastBar=true
        b:ApplyStyleAndAnchoring(opts)
        T.eq(b.Border:IsShown(),false)
        T.eq(b.Spark.offsetY,0)
        T.eq(b.BorderShield:GetAtlas(),"nameplates-InterruptShield")
        T.eq(b.Icon:GetPoint(1),"LEFT")
    end)
    test("cast bar gaps: "..client.." empower stages use milliseconds, strict boundaries and hold time",function()
        local b,c=castFixture()
        c.channel,c.stages,c.hold=true,{.5,1.5},.25
        b:OnEvent("UNIT_SPELLCAST_EMPOWER_START","player")
        T.ok(b.reverseChanneling)
        T.eq(b.maxValue,2.25)
        T.eq(b.NumStages,3)
        T.same(b.StagePoints,{500,2000})
        b:OnUpdate(.5)
        T.eq(b.CurrSpellStage,0)
        b:OnUpdate(.1)
        T.eq(b.CurrSpellStage,1)
        b:OnUpdate(2)
        T.ok(b.reverseChanneling)
        b:OnEvent("UNIT_SPELLCAST_EMPOWER_STOP","player","A",45,true)
        T.eq(b.reverseChanneling,nil)
        b:ClearStages()
        T.eq(b.NumStages,0)
        T.eq(#b.StagePoints,0)
    end)

    test("cast bar gaps: "..client.." unitframe, overlay and edit mode change visibility and dimensions",function()
        local b=castFixture()
        b:SetLook("UNITFRAME")
        T.same({b:GetSize()},{150,10})
        T.ok(b.Icon:IsShown())
        T.eq(b.playCastFX,false)
        b:SetLook("OVERLAY")
        T.same({b:GetSize()},{208,11})
        T.eq(b.Icon:IsShown(),false)
        b:SetLook("CLASSIC")
        T.eq(b:GetWidth(),b.classicStyleCastBar and 195 or 208)
        b.isInEditMode=true
        b:SetAndUpdateShowCastbar(false)
        T.ok(b:IsShown())
        b.isInEditMode=false
        b:UpdateIsShown()
        T.eq(b:IsShown(),false)
    end)
    if client=="forever" then
        test("cast bar gaps: secret cast types stay wrapped while built-in shield and texture update",function()
            local _,_,st=alertClient()
            H.clock(st)
            local b=CreateFrame("StatusBar",nil,UIParent,"CastingBarFrameTemplate")
            b:OnLoad()
            b:SetUnit("player",false,true)
            local state=st.character.state()
            state.secrets={casts=true}
            state.casting={player={name="Shield",startTime=GetTime(),duration=2,castID="A",notInterruptible=true}}
            b.HideIconWhenNotInterruptible=true
            b:OnEvent("UNIT_SPELLCAST_START","player")
            T.ok(issecretvalue(b.barType))
            T.ok(issecretvalue(b:IsInterruptable()))
            T.ok(b.BorderShield:IsShown())
            T.eq(b.Icon:IsShown(),false)
            T.eq(b:GetTypeInfo(b.barType).filling,"ui-castingbar-uninterruptable")
            T.eq(b:GetEffectiveType(false,false,true,false),CastingBarType.ApplyingCrafting)
            b:OnEvent("UNIT_SPELLCAST_INTERRUPTIBLE","player")
            T.ok(b.Icon:IsShown())
            T.eq(b.BorderShield:IsShown(),false)
            b:OnEvent("UNIT_SPELLCAST_INTERRUPTED","player","A")
            T.ok(issecretvalue(b.barType))
            T.eq(b.Text:GetText(),INTERRUPTED)
        end)
    end
    local function editControls()
        T.finally(H.snapshot())
        local dir,env=H.uiSourceDir(client)
        local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,
            level8=true,level9=true,uiSource=dir,inspectUISource=dir and function(_,source) env=source end})
        st.onUIFailure=function(path,err) error(path.." "..tostring(err)) end
        env=env or _G
        for _,name in ipairs({"UpdateSystemSetting","OnEditModeEnter","OnEditModeExit","UpdateSystem"}) do
            H.stub(env.EditModeSystemMixin,name,function() end)
        end
        local function frame(mixin,values)
            local f=Mixin(CreateFrame("Frame"),mixin)
            f.Selection=CreateFrame("Frame",nil,f)
            function f:HasSetting(k) return values[k]~=nil end
            function f:GetSettingValue(k) return values[k] end
            function f:GetSettingValueBool(k) return values[k]==1 end
            function f:DoesSettingValueEqual(k,v) return values[k]==v end
            function f:IsSettingDirty(k) return k~=self.cleared end
            function f:ClearDirtySetting(k) self.cleared=k end
            function f:UpdateClampOffsets() self.clamped=true end
            return f
        end
        return frame,env
    end
    test("edit frame gaps: "..client.." chat size parts batch one position update",function()
        local frame,env=editControls()
        local k=Enum.EditModeChatFrameSetting
        local f=frame(EditModeChatFrameSystemMixin,{[k.WidthHundreds]=3,[k.WidthTensAndOnes]=29.8,[k.HeightHundreds]=2,[k.HeightTensAndOnes]=44})
        function f:OnSystemPositionChange() self.moves=(self.moves or 0)+1 end
        f:UpdateSystemSetting(k.WidthHundreds,true)
        f:UpdateSystemSetting(k.HeightTensAndOnes,true)
        T.eq(f:GetWidth(),329)
        T.eq(f:GetHeight(),244)
        T.eq(f.moves,nil)
        f:UpdateSystem({})
        f:RefreshSystemPosition()
        T.eq(f.moves,1)
        local sizes={}
        H.stub(env.EditModeManagerFrame,"OnSystemSettingChange",function(_,_,key,v) sizes[key]=v end)
        local button=Mixin(CreateFrame("Button",nil,f),EditModeChatFrameResizeButtonMixin)
        local highlight=button:CreateTexture()
        function button:GetHighlightTexture() return highlight end
        function f:StartSizing(edge) self.edge=edge end
        function f:StopMovingOrSizing() self.edge=nil end
        button:OnMouseDown()
        T.eq(f.edge,"BOTTOMRIGHT")
        T.eq(highlight:IsShown(),false)
        f:SetSize(502.7,101.5)
        button:OnMouseUp()
        T.eq(f.edge,nil)
        T.ok(highlight:IsShown())
        T.eq(sizes[Enum.EditModeChatFrameDisplayOnlySetting.Width],502)
        T.eq(sizes[Enum.EditModeChatFrameDisplayOnlySetting.Height],101)
    end)
    test("edit frame gaps: "..client.." cast bar compensates player scale and offsets selection",function()
        local frame,env=editControls()
        local k=Enum.EditModeCastBarSetting
        local v={[k.BarSize]=125,[k.LockToPlayerFrame]=1,[k.ShowCastTime]=1}
        local f=frame(EditModeCastBarSystemMixin,v)
        H.stub(env,"PlayerFrame",{GetScale=function() return 0.5 end})
        H.stub(env,"PlayerFrame_AttachCastBar",function() f.attached=true end)
        function f:SetCastTimeTextShown(value) self.time=value end
        f:UpdateSystemSetting(k.BarSize,true)
        T.eq(f:GetScale(),2.5)
        T.ok(f.attached)
        f:AnchorSelectionFrame()
        T.eq(select(4,f.Selection:GetPoint(1)),-20)
        f:UpdateSystemSetting(k.ShowCastTime,true)
        T.ok(f.time)
        v[k.LockToPlayerFrame]=0
        f:AnchorSelectionFrame()
        T.eq(select(4,f.Selection:GetPoint(1)),0)
        f:UpdateSystemSettingBarSize()
        T.eq(f:GetScale(),1.25)
    end)
    test("edit frame gaps: "..client.." tracker restores collapse and forwards settings",function()
        local frame,env=editControls()
        local k=Enum.EditModeObjectiveTrackerSetting
        local f=frame(EditModeObjectiveTrackerSystemMixin,{[k.Height]=420,[k.TextSize]=13,[k.Opacity]=75})
        H.stub(env,"ObjectiveTrackerFrame",f)
        H.stub(env,"ObjectiveTrackerManager",f)
        function f:Expand() self.collapsed=false end
        function f:Collapse() self.collapsed=true end
        function f:UpdateHeight() self.heightSeen=self.editModeHeight end
        function f:SetTextSize(v) self.textSize=v end
        function f:SetOpacity(v) self.opacity=v end
        f.collapsed=true
        f:OnEditModeEnter()
        T.eq(f.collapsed,false)
        for _,key in ipairs({k.Height,k.Opacity,k.TextSize}) do f:UpdateSystemSetting(key,true) end
        T.same({f.heightSeen,f.opacity,f.textSize},{420,75,13})
        f:AnchorSelectionFrame()
        T.eq(select(4,f.Selection:GetPoint(1)),-30)
        f:OnEditModeExit()
        T.ok(f.collapsed)
    end)
    test("edit frame gaps: "..client.." aura rotation exchanges wrap and direction",function()
        local frame,env=editControls()
        local k=Enum.EditModeAuraFrameSetting
        local v={[k.Orientation]=Enum.AuraFrameOrientation.Horizontal,[k.IconWrap]=Enum.AuraFrameIconWrap.Up,
            [k.IconDirection]=Enum.AuraFrameIconDirection.Left,[k.IconSize]=125,[k.IconPadding]=7,
            [k.IconLimitBuffFrame]=12,[k.Opacity]=50,[k.ShowDispelType]=1}
        local f=frame(EditModeAuraFrameSystemMixin,v)
        f.AuraContainer={}
        function f:GetIconLimitSettingEnum() return k.IconLimitBuffFrame end
        function f:UpdateGridLayout() self.layouts=(self.layouts or 0)+1 end
        function f:UpdateAuraButtons() self.buttons=true end
        function f:UpdatePrivateAuraAnchors() self.private=true end
        H.stub(env.C_UnitAuras,"TriggerPrivateAuraShowDispelType",function(value) f.private=value end)
        H.stub(env.EditModeManagerFrame,"OnSystemSettingChange",function(_,_,key,value) v[key]=value end)
        for key in pairs(v) do f:UpdateSystemSetting(key,true) end
        T.same(f.AuraContainer,{isHorizontal=true,addIconsToTop=true,addIconsToRight=false,
            iconScale=1.25,iconPadding=7,iconStride=12,showDispelType=true})
        T.eq(f:GetAlpha(),128/255)
        T.ok(f.buttons and f.private)
        T.eq(f.layouts,nil)
        v[k.Orientation]=Enum.AuraFrameOrientation.Vertical
        f.cleared=nil
        f:UpdateSystemSetting(k.Orientation,false)
        T.eq(f.AuraContainer.isHorizontal,false)
        T.eq(v[k.IconDirection],Enum.AuraFrameIconDirection.Up)
        T.eq(v[k.IconWrap],Enum.AuraFrameIconWrap.Left)
        f:UpdateSystemSetting(k.Orientation,false)
        T.eq(f.layouts,1)
    end)
    local function editFrame(system,index,x,double)
        local f=Mixin(CreateFrame("Frame",nil,UIParent),EditModeSystemMixin)
        f.system,f.systemIndex=system,index
        f.systemNameString,f.addSystemIndexToName="Widget %d",true
        f:SetSize(80,40)
        f:SetPoint("TOPLEFT",UIParent,"TOPLEFT",x,-100)
        local s=CreateFrame("Frame",nil,f,double and "EditModeSystemSelectionDoubleLabelTemplate" or "EditModeSystemSelectionTemplate")
        s:SetPoint("TOPLEFT",f,"TOPLEFT",-3,4)
        s:SetPoint("BOTTOMRIGHT",f,"BOTTOMRIGHT",3,-4)
        f:OnSystemLoad()
        return f,s
    end
    local function editInfo(f,settings)
        local info={system=f.system,systemIndex=f.systemIndex,settings=settings,isInDefaultPosition=true,
            anchorInfo={point="TOPLEFT",relativeTo="UIParent",relativePoint="TOPLEFT",offsetX=100,offsetY=-100}}
        EditModeManagerFrame.overrideLayoutInfo={systems={info}}
        f:UpdateSystem(info)
        return info
    end
    test("edit system gaps: "..client.." registration, highlight, tooltip and exclusive selection",function()
        local from=alertClient()
        local m=EditModeManagerFrame
        local a,s=editFrame(Enum.EditModeSystem.ActionBar,1,100)
        local b,t=editFrame(Enum.EditModeSystem.ActionBar,2,300,true)
        T.eq(s.system,a)
        T.eq(m:GetRegisteredSystemFrame(a.system,1),a)
        T.eq(a:GetSystemName(),"Widget 1")
        T.eq(b:ShouldResetSettingsDialogAnchors(a),false)
        a:OnEditModeEnter()
        b:OnEditModeEnter()
        T.ok(EditModeMagnetismManager.magneticFrames[a])
        T.eq(s.textureShown,"highlight")
        T.eq(s.Label:IsShown(),false)
        s:OnEnter()
        T.ok(s.MouseOverHighlight:IsShown() and s.Label:IsShown())
        T.ok(GetAppropriateTooltip():IsOwned(s))
        s:OnMouseDown()
        T.ok(a:CanBeMoved() and s:IsSelected())
        T.eq(s.Label:GetText(),"Widget 1")
        T.eq(EditModeMagnetismManager.magneticFrames[a],nil)
        T.eq(EditModeSystemSettingsDialog.attachedToSystem,a)
        T.eq(EditModeSystemSettingsDialog.Title:GetText(),"Widget 1")
        s:OnLeave()
        T.ok(s.Label:IsShown())
        m.editModeLockState=1
        t:OnMouseDown()
        T.eq(t:IsSelected(),false)
        m.editModeLockState=nil
        t:OnMouseDown()
        T.eq(s:IsSelected(),false)
        T.ok(t:IsSelected())
        t:SetVerticalState(true)
        T.ok(t.VerticalLabel:IsShown())
        T.eq(t.HorizontalLabel:IsShown(),false)
        b:OnEditModeExit()
        T.eq(b.isHighlighted,false)
        T.eq(t:IsShown(),false)
        T.eq(EditModeSystemSettingsDialog.attachedToSystem,nil)
        T.eq(from["EditModeSystemMixin.SelectSystem"],H.uiSourceDir(client) and "blizzard-ui" or "fake_editsystem.lua")
    end)
    test("edit system gaps: "..client.." raw and display values, saved snapshot, change detection and clamp offsets",function()
        alertClient()
        local f=editFrame(Enum.EditModeSystem.CastBar,nil,100)
        local setting=Enum.EditModeCastBarSetting.BarSize
        T.eq(f:GetSettingValue(setting),0)
        local info=editInfo(f,{{setting=setting,value=2}})
        T.ok(f:IsInitialized() and f:AnySettingsDirty())
        T.ok(f:DoesSettingValueEqual(setting,2))
        T.ok(f:DoesSettingDisplayValueEqual(setting,120))
        T.same({f:GetClampRectInsets()},{-3,3,4,-4})
        f:ClearDirtySetting(setting)
        f:UpdateSystemSettingValue(setting,120)
        T.eq(f:AnySettingsDirty(),false)
        T.eq(f:HasActiveChanges(),false)
        f:UpdateSystemSettingValue(setting,140)
        T.eq(info.settings[1].value,4)
        T.eq(f.savedSystemInfo.settings[1].value,2)
        T.ok(f:IsSettingDirty(setting))
        T.ok(f:HasActiveChanges() and EditModeManagerFrame.hasActiveChanges)
        f:UpdateSystem(info)
        T.eq(f:AnySettingsDirty(),false)
        f:MarkAllSettingsDirty()
        f:UpdateSettingMap(true)
        T.ok(f:IsSettingDirty(setting))
        T.eq(f:HasSetting(9999),false)
    end)
    test("edit system gaps: "..client.." composite chat width writes two underlying settings only for the active layout",function()
        alertClient()
        local f=editFrame(Enum.EditModeSystem.ChatFrame,nil,100)
        local width=Enum.EditModeChatFrameDisplayOnlySetting.Width
        local height=Enum.EditModeChatFrameDisplayOnlySetting.Height
        local keys=Enum.EditModeChatFrameSetting
        local info=editInfo(f,{{setting=keys.WidthHundreds,value=4},{setting=keys.WidthTensAndOnes,value=12}})
        T.ok(f:HasCompositeNumberSetting(width))
        T.eq(f:HasCompositeNumberSetting(height),false)
        T.eq(f:GetSettingValue(width),412)
        f:UpdateSystemSettingValue(width,678)
        T.eq(info.settings[1].value,6)
        T.eq(info.settings[2].value,78)
        T.eq(f:GetSettingValue(width),678)
        EditModeManagerFrame.overrideLayoutInfo=nil
        f:UpdateSystemSettingValue(width,412)
        T.eq(f:GetSettingValue(width),678)
    end)
    test("edit system gaps: "..client.." scaled anchors, directional movement, drag preview and saved position",function()
        alertClient()
        local f,s=editFrame(Enum.EditModeSystem.ChatFrame,nil,100)
        local info=editInfo(f,{})
        f:SetScale(2)
        local _,_,_,x,y=f:GetPoint(1)
        T.same({x,y},{50,-50})
        f:SetScale(1)
        f:OnEditModeEnter()
        f:SelectSystem()
        f:OnKeyDown("LSHIFT")
        f:OnKeyDown("RIGHT")
        T.eq(info.anchorInfo.offsetX,110)
        T.eq(f:IsInDefaultPosition(),false)
        f:OnKeyUp("LSHIFT")
        f:OnKeyDown("DOWN")
        T.eq(info.anchorInfo.offsetY,-101)
        f.isLocked=true
        f:OnKeyDown("LEFT")
        T.eq(info.anchorInfo.offsetX,110)
        f.isLocked=nil
        s:OnDragStart()
        T.ok(f.isDragging)
        T.eq(EditModeManagerFrame.snapPreviewFrame,f)
        s:OnDragStop()
        T.eq(EditModeManagerFrame.snapPreviewFrame,nil)
        T.eq(f.isDragging,false)
        T.ok(EditModeManagerFrame.editModeSystemAnchorDirty)
        f:ResetToDefaultPosition()
        T.ok(f:IsInDefaultPosition())
        T.same(info.anchorInfo,EditModePresetLayoutManager:GetDefaultSystemAnchorInfo(f.system))
    end)
    test("edit system gaps: "..client.." directional overlap, padded offsets, descendant rejection and snap release",function()
        alertClient()
        local a=editFrame(Enum.EditModeSystem.ActionBar,1,100)
        local b=editFrame(Enum.EditModeSystem.ActionBar,2,300)
        T.same({a:GetFrameMagneticEligibility(b)},{true,false})
        T.eq(a:GetFrameMagneticEligibility(a),nil)
        T.eq(a:GetSelectionOffset("TOPLEFT",false),-5)
        T.eq(a:GetSelectionOffset("TOPLEFT",true),6)
        T.eq(a:GetSelectionOffset("BOTTOMRIGHT",true),-6)
        local info={frame=b,point="RIGHT",relativePoint="LEFT",isHorizontal=true,offset=-1}
        T.same({a:GetSnapOffsets(info)},{-11,0})
        a:SnapToFrame(info)
        T.eq(a.snappedToFrame,b)
        T.ok(b.snappedFrames[a])
        T.eq(b:GetFrameMagneticEligibility(a),nil)
        b:BreakSnappedFrames()
        T.eq(a.snappedToFrame,nil)
        T.eq(b.snappedFrames[a],nil)
    end)

    test("edit system gaps: "..client.." icon scaling and clamped menu values preserve raw data and defaults",function()
        alertClient()
        local a=editFrame(Enum.EditModeSystem.ActionBar,1,100)
        local keys=Enum.EditModeActionBarSetting
        local rows={{setting=keys.IconSize,value=5},{setting=keys.NumRows,value=8},
            {setting=keys.VisibleSetting,value=9},{setting=keys.AlwaysShowButtons,value=1}}
        editInfo(a,rows)
        T.ok(a:IsSystemSettingDefault(keys.IconSize))
        T.eq(a:GetSettingValue(keys.IconSize),100)
        T.eq(a:GetSettingValue(keys.NumRows),4)
        T.eq(a:GetSettingValue(keys.NumRows,true),8)
        T.eq(a:GetSettingValue(keys.VisibleSetting),3)
        T.ok(a:GetSettingValueBool(keys.AlwaysShowButtons))
        a:UpdateSystemSettingValue(keys.IconSize,150)
        T.eq(rows[1].value,10)
        T.eq(a:IsSystemSettingDefault(keys.IconSize),false)
        T.eq(EditModeManagerFrame:GetSettingValue(a.system,a.systemIndex,keys.IconSize),150)
        local mini=editFrame(Enum.EditModeSystem.Minimap,nil,200)
        editInfo(mini,{{setting=Enum.EditModeMinimapSetting.Size,value=2}})
        T.eq(mini:GetSettingValue(Enum.EditModeMinimapSetting.Size),70)
    end)
    test("edit system gaps: "..client.." player and cast bar settings mirror without repeated changes",function()
        alertClient()
        local player=editFrame(Enum.EditModeSystem.UnitFrame,Enum.EditModeUnitFrameSystemIndices.Player,100)
        local bar=editFrame(Enum.EditModeSystem.CastBar,nil,200)
        local lock=Enum.EditModeCastBarSetting.LockToPlayerFrame
        local below=Enum.EditModeUnitFrameSetting.CastBarUnderneath
        editInfo(player,{{setting=below,value=0}})
        editInfo(bar,{{setting=lock,value=0}})
        bar:UpdateSystemSettingValue(lock,1)
        T.ok(player:GetSettingValueBool(below))
        T.ok(bar:GetSettingValueBool(lock))
        player:UpdateSystemSettingValue(below,0)
        T.eq(bar:GetSettingValueBool(lock),false)
    end)
    test("edit manager gaps: "..client.." apply saved layouts, update system, revert and save",function()
        alertClient()
        local m,k=EditModeManagerFrame,Enum.EditModeCastBarSetting.BarSize
        local f=editFrame(Enum.EditModeSystem.CastBar,nil,100)
        local info=editInfo(f,{{setting=k,value=2}})
        m.overrideLayoutInfo=nil
        T.eq(m:IsInitialized(),false)
        local saved={layoutName="Solo",layoutType=Enum.EditModeLayoutType.Character,systems={info}}
        local index=#EditModePresetLayoutManager:GetCopyOfPresetLayouts()+1
        m:UpdateLayoutInfo({layouts={saved},activeLayout=index})
        T.ok(m:IsInitialized() and m:IsLayoutSelected(index) and not m:IsActiveLayoutPreset())
        T.eq(m:GetLayouts()[index],saved)
        T.eq(m.layoutApplyInProgress,false)
        T.eq(m:HasActiveChanges(),false)
        T.ok(m:DoesSettingDisplayValueEqual(f.system,nil,k,120))
        f:UpdateSystemSettingValue(k,140)
        m:CheckForSystemActiveChanges()
        T.ok(m:HasActiveChanges() and m:DoesSettingValueEqual(f.system,nil,k,4))
        m:RevertSystemChanges(f)
        T.eq(m:HasActiveChanges(),false)
        T.eq(m:GetActiveLayoutSystemInfo(f.system,nil).settings[1].value,2)
        local written
        H.stub(C_EditMode,"SaveLayouts",function(v) written=v end)
        f:UpdateSystemSettingValue(k,130)
        m:SaveLayoutChanges()
        T.eq(written,m.layoutInfo)
        T.eq(m:HasActiveChanges(),false)
        T.eq(f:HasActiveChanges(),false)
    end)
    test("edit manager gaps: "..client.." layout order, capacity and duplicate validation",function()
        alertClient()
        local m,t=EditModeManagerFrame,Enum.EditModeLayoutType
        local a={layoutType=t.Account,layoutName="Shared"}
        local c={layoutType=t.Character,layoutName="Solo"}
        local p={layoutType=t.Preset,layoutName="Default"}
        m.layoutInfo={layouts={p,c,a,c},activeLayout=1}
        T.ok(m:IsActiveLayoutPreset() and m:IsCharacterSpecificLayout(c))
        local list,has=m:CreateLayoutTbls()
        T.ok(has)
        T.eq(m.highestLayoutIndexByType[t.Character],4)
        for i=2,#list do
            local x,y=list[i-1],list[i]
            T.ok(x.layoutInfo.layoutType>y.layoutInfo.layoutType or x.layoutInfo.layoutType==y.layoutInfo.layoutType and x.index<y.index)
        end
        local d={GetEditBoxText=function() return "Solo" end,GetDesiredLayoutType=function() return t.Character end}
        local ok,why=m:ValidateLayoutNameFromDialog(d)
        T.eq(ok,false)
        T.eq(why,HUD_EDIT_MODE_ERROR_DUPLICATE_NAME)
        local saved={}
        for i=1,Constants.EditModeConsts.EditModeMaxLayoutsPerType do saved[i]=a end
        m:UpdateLayoutCounts(saved)
        T.ok(m:AreLayoutsOfTypeMaxed(t.Account) and not m:AreLayoutsFullyMaxed())
        for i=1,#saved do saved[#saved+1]=c end
        m:UpdateLayoutCounts(saved)
        T.ok(m:AreLayoutsFullyMaxed())
        local valid,err=m:CanCreateNewLayoutFromDialog(d)
        T.eq(valid,false)
        T.eq(err,m:GetMaxLayoutsErrorText())
    end)
    test("edit manager gaps: "..client.." reconciliation prunes stale keys and deep copies defaults once",function()
        alertClient()
        local m,pm=EditModeManagerFrame,EditModePresetLayoutManager
        local row={system=Enum.EditModeSystem.CastBar,settings={{setting=9999,value=3}}}
        local layout={systems={{system=9999,settings={}},row}}
        m.layoutInfo={layouts={layout}}
        local saves=0
        H.stub(C_EditMode,"SaveLayouts",function() saves=saves+1 end)
        local reconcile=client=="era" and m.ReconcileLayoutsWithModern or m.ReconcileLayouts
        reconcile(m)
        T.eq(saves,1)
        T.eq(#layout.systems,#pm:GetModernSystems())
        T.eq(layout.systems[1],row)
        T.ok(#row.settings>0 and row.settings[1].setting~=9999)
        reconcile(m)
        T.eq(saves,1)
        if client=="forever" then
            layout.interfaceStyle=Enum.InputDeviceInterfaceType.Gamepad
            reconcile(m)
            T.eq(#layout.systems,#pm:GetGamepadSystems())
            T.eq(saves,2)
        end
    end)
    test("edit manager gaps: "..client.." account changes, grid locks and edit blockers",function()
        alertClient()
        local m,k=EditModeManagerFrame,Enum.EditModeAccountSetting
        T.eq(m:CanEnterEditMode(),false)
        m.accountSettings={{setting=k.EnableSnap,value=0},{setting=k.ShowGrid,value=1},{setting=k.EnableAdvancedOptions,value=0}}
        m:UpdateAccountSettingMap()
        T.ok(m:CanEnterEditMode())
        m:BlockEnteringEditMode(UIParent)
        T.eq(m:CanEnterEditMode(),false)
        m:UnblockEnteringEditMode(UIParent)
        T.eq(m:CanEnterEditMode(),true)
        m:SetEditModeLockState("hideSelections")
        T.ok(m:IsEditModeInLockState("hideSelections"))
        m:ClearEditModeLockState()
        T.eq(m:IsEditModeLocked(),false)
        local calls={}
        H.stub(C_EditMode,"SetAccountSetting",function(key,value) calls[#calls+1]={key,value} end)
        m:SetEnableSnap(true,true)
        m:SetEnableSnap(true,true)
        m:SetSnapPreviewFrame(UIParent)
        T.eq(m:ShouldShowSnapPreviewLines(),UIParent)
        m:SetGridShown(false,true)
        m:SetEnableAdvancedOptions(true,true)
        T.ok(m:AreAdvancedOptionsEnabled())
        T.eq(m:GetAccountSettingValueBool(k.ShowGrid),false)
        T.same(calls,{{k.EnableSnap,1},{k.ShowGrid,0},{k.EnableAdvancedOptions,1}})
    end)
    test("edit manager gaps: "..client.." forced raid visibility and sizing use registered system",function()
        alertClient()
        local m,k=EditModeManagerFrame,Enum.EditModeUnitFrameSetting
        local i=Enum.EditModeUnitFrameSystemIndices.Raid
        m.accountSettings={{setting=Enum.EditModeAccountSetting.ShowRaidFrames,value=1}}
        m:UpdateAccountSettingMap()
        local f=editFrame(Enum.EditModeSystem.UnitFrame,i,100)
        editInfo(f,{{setting=k.ViewRaidSize,value=Enum.ViewRaidSize.TwentyFive},{setting=k.FrameWidth,value=130},
            {setting=k.RaidGroupDisplayType,value=Enum.RaidGroupDisplayType.SeparateGroupsHorizontal}})
        T.eq(m:GetNumRaidMembersForcedShown(),0)
        m.editModeActive=true
        T.eq(m:GetNumRaidMembersForcedShown(),25)
        T.eq(m:GetNumRaidGroupsForcedShown(),5)
        T.eq(m:GetRaidFrameWidth(i,80),130)
        T.eq(m:GetRaidFrameWidth(i,180),180)
        T.ok(m:ShouldRaidFrameUseHorizontalRaidGroups(i) and m:ShouldRaidFrameShowSeparateGroups())
    end)
    test("edit manager gaps: "..client.." line pool cleanup and center managed frames",function()
        alertClient()
        local u=EditModeUtil
        local pool=u.CreateLinePool(UIParent,"EditModeGridLineTemplate")
        local line=pool:Acquire()
        line:Show()
        line:SetPoint("CENTER")
        line.calls.ClearAllPoints=nil
        pool:Release(line)
        T.eq(line:IsShown(),false)
        T.ok(line.calls.ClearAllPoints)
        T.raises(function() line:GetNumPoints() end, "Wrong object type")
        if client=="forever" then
            T.ok(u:IsCenterManagedFrame(MicroMenu) and not u:IsCenterManagedFrame(UIParent))
            T.eq(u:CalculateCenterManagedSystemWidth(),MainActionBar:GetWidth()+MicroMenu:GetWidth()+BagsBar:GetWidth())
        end
    end)
    test("edit manager gaps: "..client.." enter and exit alert registered selections",function()
        local _,_,st=alertClient()
        local events={}
        st.fireEvent=function(event,value) if event=="AURA_DATA_PROVIDER_SWITCH" then events[#events+1]=value end end
        local m=EditModeManagerFrame
        local _,s=editFrame(Enum.EditModeSystem.CastBar,nil,100)
        m.layoutInfo={layouts=EditModePresetLayoutManager:GetCopyOfPresetLayouts(),activeLayout=1}
        m:EnterEditMode()
        T.ok(m:IsEditModeActive())
        T.eq(s.textureShown,"highlight")
        m:SetEditModeLockState("hideSelections")
        m:OnHide()
        T.ok(m:IsEditModeActive() and not s:IsShown())
        m:OnShow()
        T.eq(m:IsEditModeLocked(),false)
        T.ok(s:IsShown())
        m:ExitEditMode()
        T.eq(m:IsEditModeActive(),false)
        T.same(events,{false,true})
    end)
    test("edit manager gaps: "..client.." reject invalid names and preserve presets when deleting layouts",function()
        alertClient()
        local m,t=EditModeManagerFrame,Enum.EditModeLayoutType
        local p={layoutName="Default",layoutType=t.Preset}
        local a={layoutName="Shared",layoutType=t.Account}
        m.layoutInfo={activeLayout=1,layouts={p,a}}
        local saves,deleted=0
        H.stub(C_EditMode,"SaveLayouts",function() saves=saves+1 end)
        H.stub(C_EditMode,"OnLayoutDeleted",function(index) deleted=index end)
        H.stub(C_EditMode,"IsValidLayoutName",function(name) return name=="Next" end)
        m:RenameLayout(1,"Next")
        m:RenameLayout(2,"Invalid")
        m:DeleteLayout(1)
        T.eq(saves,0)
        m:RenameLayout(2,"Next")
        T.eq(a.layoutName,"Next")
        m:DeleteAllLayouts()
        T.eq(deleted,2)
        T.eq(saves,2)
        T.same(m:GetLayouts(),{p})
    end)
    local function talentEdgeNodes()
        local owner={updates=0}
        function owner:UpdateEdgeFrameLevel(edge) self.updates=self.updates+1; edge:SetFrameLevel(33) end
        function owner:MarkEdgesDirty(b) self.retry=b end
        local function node(x)
            local b=CreateFrame("Button",nil,UIParent)
            b:SetSize(40,30)
            b:SetPoint("CENTER",UIParent,"CENTER",x,0)
            b.state=TalentButtonUtil.BaseVisualState.Normal
            function b:GetVisualState() return self.state end
            function b:IsGhosted() return self.ghost end
            function b:IsCascadeRepurchasable() return self.cascade end
            function b:GetTalentFrame() return owner end
            return b
        end
        return node(120),node(20),{visualStyle=Enum.TraitEdgeVisualStyle.Straight,isActive=true},owner
    end
    test("talent edge gaps: "..client.." base stores endpoints and straight template reacts to refunds",function()
        local _,_,st=alertClient()
        local a,b,info=talentEdgeNodes()
        local base=CreateFrame("Frame",nil,UIParent,"TalentEdgeBaseTemplate")
        base:Init(a,b,info)
        T.eq(base:GetStartButton(),a)
        T.eq(base:GetEndButton(),b)
        T.eq(base:GetEdgeInfo(),info)
        T.ok(st.clientHooks["TalentEdgeBaseMixin.UpdateState"])
        local line=CreateFrame("Frame",nil,UIParent,"TalentEdgeStraightTemplate")
        line:Init(a,b,info)
        T.ok(line.ScrollAnim:IsPlaying())
        T.eq(line:GetFrameLevel(),100)
        for _,part in ipairs({line.Background,line.Fill,line.FillScroll1,line.FillScroll2}) do
            T.eq(select(2,part:GetStartPoint()),a)
            T.eq(select(2,part:GetEndPoint()),b)
        end
        T.same({line.Fill:GetVertexColor()},W.widgetColor(YELLOW_FONT_COLOR:GetRGBA()))
        local state=TalentButtonUtil.BaseVisualState
        info.isActive,b.state=false,state.Gated
        line:UpdateState()
        T.eq(line:GetFrameLevel(),1)
        T.same({line.FillScroll2:GetVertexColor()},{26/255,26/255,26/255,1})
        b.state=state.RefundInvalid
        line:UpdateState()
        T.same({line.FillScroll1:GetVertexColor()},W.widgetColor(GRAY_FONT_COLOR:GetRGBA()))
        a.state=state.Maxed
        line:UpdateState()
        T.same({line.Fill:GetVertexColor()},W.widgetColor(RED_FONT_COLOR:GetRGBA()))
        -- The mutual exclusion branch passes a color object to SetLineColor.
        local color
        function line:SetLineColor(value) color=value end
        info.type,b.state=Enum.TraitEdgeType.MutuallyExclusive,state.Gated
        line:UpdateState()
        T.eq(color,DIM_RED_FONT_COLOR)
        b.state=state.Normal
        line:UpdateState()
        T.eq(color,RED_FONT_COLOR)
    end)
    test("talent edge gaps: "..client.." arrow ghosting, invalid refunds and reusable anchors",function()
        alertClient()
        local a,b,info,owner=talentEdgeNodes()
        local state=TalentButtonUtil.BaseVisualState
        local arrow=CreateFrame("Frame",nil,UIParent,"TalentEdgeArrowTemplate")
        a.cascade,b.ghost=true,true
        arrow:Init(a,b,info)
        T.eq(arrow:GetFrameLevel(),33)
        T.eq(arrow:IsPositionDirty(),false)
        T.eq(arrow:GetDiameterOffsetForAngle(0),TalentButtonUtil.CircleEdgeDiameterOffset)
        T.eq(arrow.Line:GetAtlas(),"talents-arrow-line-yellow")
        T.ok(arrow.GhostLine:IsShown() and arrow.GhostArrowHead:IsShown())
        T.eq(select(3,arrow.Line:GetEndPoint()),24)
        T.eq(arrow.ArrowHead:GetRotation(),-math.pi/2)
        function b:GetEdgeDiameterOffset(angle) return angle==0 and .5 or 1 end
        b.state=state.Gated
        arrow:MarkPositionDirty()
        arrow:UpdateState()
        T.eq(arrow.ArrowHead:GetAtlas(),"talents-arrow-head-locked")
        T.eq(select(3,arrow.GhostLine:GetEndPoint()),10)
        a.state=state.RefundInvalid
        arrow:UpdateState()
        T.eq(arrow.GhostLine:IsShown(),false)
        T.eq(arrow.Line:GetAtlas(),"talents-arrow-line-red")
        a.state,b.state,info.isActive=state.Normal,state.RefundInvalid,false
        arrow:UpdateState()
        T.eq(arrow.ArrowHead:GetAtlas(),"talents-arrow-head-gray")
        T.eq(owner.updates,4)
    end)
    test("talent edge gaps: "..client.." invalid geometry retries after layout",function()
        alertClient()
        local a,b,info,owner=talentEdgeNodes()
        local arrow=CreateFrame("Frame",nil,UIParent,"TalentEdgeArrowTemplate")
        local ready=false
        function b:IsRectValid() return ready end
        arrow:Init(a,b,info)
        T.eq(owner.retry,a)
        T.ok(arrow:IsPositionDirty())
        ready=true
        arrow:UpdateState()
        T.eq(arrow:IsPositionDirty(),false)
        T.eq(select(2,arrow.Line:GetEndPoint()),b)
    end)
    test("talent edge gaps: "..client.." gate uses refreshed spend condition and clears reused text",function()
        alertClient()
        local owner={GetAndCacheCondInfo=function(_,id) T.eq(id,42); return {spentAmountRequired=7} end}
        local gate=CreateFrame("Frame",nil,UIParent,"TalentFrameGateTemplate")
        gate:Init(owner,UIParent,{condID=42,spentAmountRequired=3})
        T.eq(gate:GetTalentFrame(),owner)
        T.eq(gate:GetAnchorButton(),UIParent)
        T.ok(gate.GateText:IsShown())
        T.eq(tonumber(gate.GateText:GetText()),3)
        if client=="era" then H.stub(_G,"TALENT_FRAME_GATE_TOOLTIP_FORMAT","Need %d points") end
        gate:GetScript("OnEnter")(gate)
        T.ok(GameTooltip:IsOwned(gate) and GameTooltip:IsShown())
        T.eq(GameTooltip:NumLines(),1)
        T.eq(GameTooltip.lines[1].left,TALENT_FRAME_GATE_TOOLTIP_FORMAT:format(7))
        gate:GetScript("OnLeave")(gate)
        T.eq(GameTooltip:IsShown(),false)
        gate:Init(owner,UIParent,{condID=42})
        T.eq(gate.GateText:IsShown(),false)
    end)
    test("widget bar gaps: "..client.." base scale, effects, fade and removal",function()
        alertClient()
        local f=CreateFrame("Frame",nil,UIParent,"UIWidgetBaseTemplate")
        local cancelled,removed=0
        local container={RemoveWidget=function(_,id) removed=id end}
        container.BackModelScene={AddEffect=function(_,id,origin,target)
            T.eq(id,19); T.eq(origin,target)
            return {CancelEffect=function() cancelled=cancelled+1 end}
        end}
        f:SetSize(200,40)
        f.widgetID=41
        f:Hide()
        f.inAnimType=Enum.WidgetAnimationType.Fade
        f:Setup({widgetScale=Enum.UIWidgetScale.Eighty,orderIndex=3,layoutDirection=1},container)
        T.eq(f:GetWidgetWidth(),160)
        T.eq(f:GetWidgetHeight(),32)
        T.eq(f.orderIndex,3)
        T.ok(f:IsShown() and f.FadeInAnim:IsPlaying())
        f:ApplyEffects({scriptedAnimationEffectID=19,modelSceneLayer=Enum.UIWidgetModelSceneLayer.Back})
        T.ok(f.effectController)
        f:ApplyEffects({modelSceneLayer=Enum.UIWidgetModelSceneLayer.None})
        T.eq(cancelled,1)
        T.eq(f.effectController,nil)
        f:AnimOut()
        T.eq(removed,41)
        T.eq(f.FadeInAnim:IsPlaying(),false)
        f:OnReset()
        T.eq(f:IsShown(),false)
    end)
    test("widget bar gaps: "..client.." status template clamps values, updates labels and handles reuse",function()
        alertClient()
        local f=CreateFrame("Frame",nil,UIParent,"UIWidgetTemplateStatusBar")
        local bar=f.Bar
        bar:SetStatusBarTexture("fake")
        local w={widgetSizeSetting=0,text="Progress",textFontType=Enum.UIWidgetFontType.Normal,textSizeType=Enum.UIWidgetTextSizeType.Standard14Pt,
            barMin=10,barMax=110,barValue=35,barValueTextType=Enum.StatusBarValueTextType.ValueOverMaxNormalized,
            fillMinOpacity=Enum.WidgetOpacityType.Zero,fillMaxOpacity=Enum.WidgetOpacityType.OneHundred,
            colorTint=Enum.StatusBarColorTintValue.Green,overrideBarText="Hover",overrideBarTextShownType=Enum.StatusBarOverrideBarTextShownType.OnlyOnMouseover}
        f:Setup(w,{})
        T.eq(f.frameTextureKit,"widgetstatusbar")
        T.eq(f.textureKit,"white")
        T.eq(f.Label:GetText(),"Progress")
        T.eq(bar:GetWidth(),215)
        T.eq(bar:GetValue(),35)
        T.eq(bar.Label:GetText(),GENERIC_FRACTION_STRING:format(25,100))
        T.ok(bar.Spark:IsShown())
        T.eq(bar:GetStatusBarTexture():GetAlpha(),64/255)
        bar:OnEnter()
        T.eq(bar.Label:GetText(),"Hover")
        bar:OnLeave()
        T.eq(bar.Label:GetText(),GENERIC_FRACTION_STRING:format(25,100))
        w.text,w.widgetSizeSetting,w.barValue="",140,160
        f:Setup(w,{})
        T.eq(f:GetWidth(),156)
        T.eq(bar:GetValue(),110)
        T.eq(bar.Spark:IsShown(),false)
        w.barMin,w.barMax,w.barValue=5,5,5
        f:Setup(w,{})
        T.same({bar.barMin,bar.barMax,bar.value,bar.range},{0,1,1,0})
        f:OnReset()
        T.eq(bar.displayedValue,nil)
        T.eq(f:IsShown(),false)
    end)
    test("widget bar gaps: "..client.." smooth values and partition crossing",function()
        alertClient()
        local b=CreateFrame("Frame",nil,UIParent,"UIWidgetTemplateStatusBar").Bar
        b:SetStatusBarTexture("fake")
        b:SetWidth(200)
        local w={barMin=0,barMax=100,barValue=20,barValueTextType=Enum.StatusBarValueTextType.Value,
            fillMotionType=Enum.UIWidgetMotionType.Smooth,frameTextureKit="ui-frame-dastardlyduos-progressbar",partitionValues={80,60,40}}
        b:Setup({},w)
        T.eq(b:GetBarFillTextureKit(80),"Yellow")
        T.eq(b:GetBarFillTextureKit(81),"Green")
        T.eq(b:GetBarFillTextureKit(0),"Red")
        T.eq(b.displayedValue,20)
        w.barValue=90
        b:Setup({},w)
        T.eq(b.displayedValue,20)
        T.ok(b:GetScript("OnUpdate"))
        b:UpdateBar(.01)
        T.ok(b.displayedValue>20 and b.displayedValue<90)
        b.displayedValue=90
        b:UpdateBar(.01)
        T.eq(b:GetScript("OnUpdate"),nil)
        local part=CreateFrame("Frame",nil,b,"UIWidgetBaseStatusBarPartitionTemplate")
        part:Setup(60,"junkyard-scorebar")
        part.hasFullAtlas=true
        part:UpdateForBarValue(59)
        T.eq(part.Tex:GetAtlas(),"junkyard-scorebar-BorderTick")
        part:UpdateForBarValue(60)
        T.ok(part.wasFull and part.FlashAnim:IsPlaying())
        part:UpdateForBarValue(40)
        T.eq(part.FlashAnim:IsPlaying(),false)
        T.eq(part.FlashOverlay:GetAlpha(),0)
    end)
    test("widget bar gaps: "..client.." capture direction, neutral zone, shadows and exit",function()
        alertClient()
        local f=CreateFrame("Frame",nil,UIParent,"UIWidgetTemplateCaptureBar")
        local w={textureKit="factions",barMinValue=0,barMaxValue=100,barValue=25,neutralZoneSize=20,neutralZoneCenter=50,
            glowAnimType=Enum.WidgetGlowAnimType.Pulse,tooltip="Capture|nDefend",tooltipLoc=Enum.UIWidgetTooltipLocation.Left}
        if client=="era" then H.stub(_G,"IsInLFDBattlefield",function() return true end) end
        local removed
        local c={RemoveWidget=function(_,id) removed=id end}
        f.widgetID=22
        f:Setup(w,c)
        T.eq(f.oldValue,67)
        T.eq(f.NeutralBar:GetWidth(),24.8)
        T.eq(f.LeftBar:GetWidth(),49.6)
        T.eq(f.tooltipAnchor,"ANCHOR_NONE")
        T.eq(f.Bar:GetAtlas(),"worldstate-capturebar-framebar-"..(client=="era" and "lfd" or "factions"))
        T.ok(f.GlowPulseAnim:IsPlaying())
        T.eq(f.RightArrowAnim:IsPlaying(),false)
        w.fillDirectionType=Enum.CaptureBarWidgetFillDirectionType.RightToLeft
        f:Setup(w,c)
        T.eq(f.oldValue,129)
        T.ok(f.RightArrowAnim:IsPlaying() and not f.LeftArrowAnim:IsPlaying())
        w.barValue,w.neutralZoneSize=50,0
        f:Setup(w,c)
        T.ok(f.LeftArrowAnim:IsPlaying() and not f.RightArrowAnim:IsPlaying())
        T.eq(f.NeutralBar:IsShown(),false)
        f.hasLeftBarShadow,f.hasRightBarShadow=true,true
        f:AdjustCaptureBarShadows(true,false)
        T.ok(f.LeftBar:IsShown() and f.RightBarShadow:IsShown() and not f.RightBar:IsShown())
        f:AnimOut()
        T.eq(f.GlowPulseAnim:IsPlaying(),false)
        T.eq(removed,22)
    end)
    test("widget bar gaps: "..client.." tooltip parsing, disabled mouse and label formats",function()
        alertClient()
        local f=CreateFrame("Frame",nil,UIParent,"UIWidgetBaseTemplate")
        f:Setup({tooltipLoc=Enum.UIWidgetTooltipLocation.Top},{disableWidgetTooltips=true})
        f:SetTooltip("One|nTwo")
        T.eq(f:IsMouseEnabled(),false)
        f:Setup({tooltipLoc=Enum.UIWidgetTooltipLocation.Top},{})
        T.eq(f.tooltipAnchor,"ANCHOR_TOP")
        f:OnEnter()
        T.ok(EmbeddedItemTooltip:IsOwned(f))
        T.eq(EmbeddedItemTooltip:NumLines(),2)
        f:OnLeave()
        T.eq(EmbeddedItemTooltip:IsShown(),false)
        f:SetTooltip("Before |Hitem:123|h after")
        T.same({f.tooltipContainsHyperLink,f.preString,f.hyperLinkString,f.postString},{true,"Before ","item:123"," after"})
        local l=CreateFrame("Frame",nil,UIParent,"UIWidgetTemplateStatusBar").Label
        l:Setup("Level 7",Enum.UIWidgetFontType.Shadow,Enum.UIWidgetTextSizeType.Small10Pt,Enum.WidgetEnabledState.Red,
            Enum.WidgetTextHorizontalAlignmentType.Right,Enum.UIWidgetTextFormatType.LeadingZeroesWithSixDigits)
        T.eq(l:GetText(),"Level "..GRAY_FONT_COLOR:WrapTextInColorCode("00000").."7")
        T.eq(l:GetJustifyH(),"RIGHT")
        T.eq(l.enabledState,Enum.WidgetEnabledState.Red)
    end)
    test("movie state: "..client.." downloads and playback stay separate from opening cinematics",function()
        local from,_,st=alertClient()
        st.character.set({cinematic={playing=true,scene=true,movies={
            [1]={downloaded=25,total=100,summary="First",playable=true,readable=true},
            [2]={downloaded=60,total=60,isLocal=true,summary="Second"},
        }}})
        local function progress(id) return {GetMovieDownloadProgress(id)} end
        T.same(progress(99),{false,0,0})
        PreloadMovie(1)
        PreloadMovie(2)
        T.same(progress(1),{true,25,100})
        T.same(progress(2),{false,60,60})
        T.eq(IsMovieLocal(1),false)
        T.eq(IsMovieLocal(2),true)
        T.eq(IsMoviePlayable(1),true)
        T.eq(IsMoviePlayable(2),false)
        if client=="forever" then T.eq(IsMovieReadable(1),true) end
        if H.uiSourceDir(client) then
            T.eq(from.MainMenu_GetMovieDownloadProgress,"blizzard-ui")
            T.same({MainMenu_GetMovieDownloadProgress(1)},{true,85,160})
        end
        CancelPreloadingMovie(1)
        T.same(progress(1),{false,25,100})
        CinematicStarted(Enum.CinematicType.GameMovie,1,false)
        T.eq(GetCurrentCinematicSummary(),"First")
        CinematicFinished(Enum.CinematicType.GlueMovie)
        T.eq(GetCurrentCinematicSummary(),"First")
        CinematicStarted(Enum.CinematicType.GameMovie,2)
        StopCinematic()
        T.eq(GetCurrentCinematicSummary(),"Second")
        CinematicFinished(Enum.CinematicType.GameMovie)
        T.eq(GetCurrentCinematicSummary(),"")
        T.ok(IsInCinematicScene())
        T.raises(function() st.character.set({cinematic={movies={[1]={downloaded=11,total=10}}}}) end,"downloaded")
        T.same(progress(1),{false,25,100})
        st.character.set({cinematic=false})
        T.same(progress(1),{false,0,0})
    end)
    test("movie events: "..client.." deliver a movie ID at start and no arguments at stop",function()
        local _,_,st=alertClient()
        T.same(st.character.set({cinematic={movieID=19}}),{{"PLAY_MOVIE",19,n=2}})
        T.same(st.character.set({cinematic={movieID=19}}),{})
        T.same(st.character.set({cinematic={}}),{{"STOP_MOVIE",n=1}})
        T.same(st.character.set({cinematic=false}),{})
    end)
    test("sound completion: "..client.." clears playback and reports only opted-in handles",function()
        local _,_,st=alertClient()
        local kit=SOUNDKIT.IG_MAINMENU_OPTION
        local _,silent=PlaySound(kit)
        local _,reported=C_Sound.PlaySound(kit,nil,nil,true)
        local _,stopped=PlaySound(kit,nil,nil,true)
        StopSound(stopped)
        local function finish(handle)
            local events=st.character.set({sounds={finishHandle=handle}})
            T.eq(C_Sound.IsPlaying(handle),false)
            return events
        end
        T.same(finish(reported),{{"SOUNDKIT_FINISHED",reported,n=2}})
        T.same(finish(reported),{})
        T.same(finish(silent),{})
        T.same(finish(stopped),{})
    end)
    test("petition actions: "..client.." sign and rename through the UI",function()
        local _,_,st=alertClient()
        local p={petitionType="guild",title="Order",originatorName="Founder",minSignatures=2,maxSignatures=2,signatures={}}
        st.capi.set({petition=p})
        PetitionFrame_Update(PetitionFrame)
        PetitionFrameSignButton_OnClick(PetitionFrameSignButton)
        PetitionFrame_Update(PetitionFrame)
        T.eq(GetNumPetitionNames(),1)
        T.eq(PetitionFrameMemberName1:GetText(),UnitName("player"))
        T.eq(PetitionFrameSignButton:IsEnabled(),false)
        p.isOriginator=true
        st.capi.set({petition=p})
        local dialog=StaticPopup_Show("RENAME_GUILD")
        dialog:GetEditBox():SetText("New Order")
        StaticPopupDialogs.RENAME_GUILD.OnAccept(dialog)
        PetitionFrame_Update(PetitionFrame)
        T.eq(PetitionFrameCharterName:GetText(),"New Order")
    end)
    test("trade frame gaps: "..client.." charter roles, capacity and reused signature rows",function()
        local _,_,st=alertClient()
        local p={petitionType="guild",title="Order",originatorName="Founder",minSignatures=3,maxSignatures=3,signatures={"First","Second"}}
        st.capi.set({petition=p})
        T.eq(GetNumPetitionNames(),2)
        T.eq(GetPetitionNameInfo(2),"Second")
        T.eq(GetPetitionNameInfo(3),nil)
        PetitionFrame_Update(PetitionFrame)
        T.ok(PetitionFrameSignButton:IsEnabled() and PetitionFrameSignButton:IsShown())
        T.eq(PetitionFrameRequestButton:IsShown(),false)
        T.eq(PetitionFrameMasterName:GetText(),"Founder")
        T.eq(PetitionFrameCharterName:GetText(),"Order")
        T.eq(PetitionFrameInstructions:GetText(),GUILD_PETITION_MEMBER_INSTRUCTIONS)
        T.eq(PetitionFrameMemberName2:GetText(),"Second")
        T.eq(PetitionFrameMemberName3:GetText(),NOT_YET_SIGNED)
        p.isOriginator,p.minSignatures,p.maxSignatures=true,2,2
        st.capi.set({petition=p})
        PetitionFrame_Update(PetitionFrame)
        T.ok(PetitionFrameRequestButton:IsShown() and not PetitionFrameRequestButton:IsEnabled())
        T.ok(PetitionFrameRenameButton:IsShown() and not PetitionFrameSignButton:IsShown())
        T.eq(PetitionFrameMemberName3:IsShown(),false)
        T.eq(PetitionFrameInstructions:GetText(),GUILD_PETITION_LEADER_INSTRUCTIONS)
        if client=="era" then
            p.petitionType="arena"
            st.capi.set({petition=p})
            PetitionFrame_Update(PetitionFrame)
            T.eq(PetitionFrameCharterName:GetText(),"Order, "..PVP_TEAMSIZE:format(3,3))
        end
    end)
    test("trade frame gaps: "..client.." offer refresh updates empty slots, enchant, warning and quantity alerts",function()
        local _,_,st=alertClient()
        local state=st.character.state()
        local offer={id=111,name="Ore",texture=42,quality=1,count=2}
        state.trade={playerItems={[1]=offer},targetItems={[7]={id=222,name="Ring",texture=44,quality=2,enchantment="Polish"}},offerChanged=true}
        TradeFrame_OnEvent(TradeFrame,"TRADE_UPDATE")
        T.ok(TradeFrame:IsShown())
        T.eq(TradePlayerItem1Name:GetText(),"Ore")
        T.eq(TradePlayerItem1ItemButton.hasItem,1)
        T.eq(TradeFrame_GetAvailableSlot(),2)
        T.eq(TradeRecipientItem7Name:GetText(),GREEN_FONT_COLOR_CODE.."Polish"..FONT_COLOR_CODE_CLOSE)
        T.ok(TradeFrameTradeButton.warningTooltip and TradeFrameTradeButton.WarningIcon:IsShown())
        TradeFrameTradeButtonMixin.OnEnter(TradeFrameTradeButton)
        T.ok(GameTooltip:IsOwned(TradeFrameTradeButton))
        local alert=TradePlayerItem1ItemButton.Alert
        T.eq(alert.itemKey.quantity,2)
        T.eq(alert.ItemIconAlertAnim:IsPlaying(),false)
        TradeFrame_OnEvent(TradeFrame,"GET_ITEM_INFO_RECEIVED",111)
        T.eq(alert.ItemIconAlertAnim:IsPlaying(),false)
        offer.count=3
        TradeFrame_OnEvent(TradeFrame,"TRADE_PLAYER_ITEM_CHANGED",1)
        T.eq(alert.itemKey.quantity,3)
        T.ok(alert.ItemIconAlertAnim:IsPlaying())
        TradeItemAlertTemplateMixin.OnHide(alert)
        T.eq(alert.ItemIconAlertAnim:IsPlaying(),false)
        state.trade.playerItems[1]=nil
        GameTooltip:SetOwner(TradePlayerItem1ItemButton,"ANCHOR_RIGHT")
        GameTooltip:Show()
        TradeFrame_OnEvent(TradeFrame,"TRADE_PLAYER_ITEM_CHANGED",1)
        T.eq(GameTooltip:IsShown(),false)
        T.eq(TradeFrame_GetAvailableSlot(),1)
        state.trade.offerChanged=false
        TradeFrame_OnEvent(TradeFrame,"TRADE_UPDATE_WARNINGS")
        T.eq(TradeFrameTradeButton.warningTooltip,nil)
        T.eq(TradeFrameTradeButton.WarningIcon:IsShown(),false)
    end)
    test("trade frame gaps: "..client.." acceptance, modal button state, cancelled acceptance and close",function()
        local _,_,st=alertClient()
        local events={}
        st.fireEvent=function(event) events[#events+1]=event end
        st.character.state().trade={playerAccepted=true,targetAccepted=true}
        TradeFrame_OnEvent(TradeFrame,"TRADE_ACCEPT_UPDATE",1,0)
        T.ok(TradeHighlightPlayer:IsShown() and TradeHighlightPlayerEnchant:IsShown())
        T.eq(TradeHighlightRecipient:IsShown(),false)
        T.eq(TradeFrameTradeButton:IsEnabled(),false)
        TradeFrameCancelButton_OnClick()
        T.eq(events[1],"TRADE_ACCEPT_UPDATE")
        local modal=true
        H.stub(_G,"StaticPopup_Visible",function(key) return modal and key=="TRADE_POTENTIAL_BIND_ENCHANT" end)
        TradeFrame_OnEvent(TradeFrame,"TRADE_ACCEPT_UPDATE",0,1)
        T.ok(TradeHighlightRecipient:IsShown() and TradeHighlightRecipientEnchant:IsShown())
        T.eq(TradeHighlightPlayer:IsShown(),false)
        T.eq(TradeFrameTradeButton.enabled,true)
        T.eq(TradeFrameTradeButton:IsEnabled(),false)
        modal=false
        TradeFrameTradeButton_SetToEnabledState()
        T.ok(TradeFrameTradeButton:IsEnabled())
        TradeFrame_OnEvent(TradeFrame,"TRADE_CLOSED")
        T.eq(TradeFrame:IsShown(),false)
    end)
    test("trade frame gaps: "..client.." registration and over-budget offer reverts to previous copper",function()
        local _,_,st=alertClient()
        st.fireEvent=function() end
        local state=st.character.state()
        state.money,state.trade=100,{playerMoney=12}
        TradeFrame_OnLoad(TradeFrame)
        T.ok(TradeFrame:IsEventRegistered("TRADE_ACCEPT_UPDATE"))
        T.eq(TradeFrame:IsEventRegistered("TRADE_POTENTIAL_REMOVE_TRANSMOG"),client=="forever")
        MoneyInputFrame_SetCopper(TradePlayerInputMoneyFrame,120)
        TradeFrame_UpdateMoney()
        T.eq(MoneyInputFrame_GetCopper(TradePlayerInputMoneyFrame),12)
        T.eq(TradeFrameTradeButton:IsEnabled(),false)
        MoneyInputFrame_SetCopper(TradePlayerInputMoneyFrame,45)
        TradeFrame_OnShow(TradeFrame)
        T.eq(GetPlayerTradeMoney(),45)
        T.ok(TradeFrameTradeButton:IsEnabled())
        TradeFrame_OnHide()
        T.eq(MoneyInputFrame_GetCopper(TradePlayerInputMoneyFrame),0)
        T.eq(state.trade,nil)
    end)
    local function standings()
        local _,_,st=alertClient()
        local rep={watched=2,factions={
            {name="Cities",header=true},
            {id=12,name="Town",description="Merchants",standingID=5,min=3000,max=9000,value=4500,
                atWar=true,canToggleAtWar=true,canSetInactive=true,accountWide=true,hasBonusRepGain=true},
            {id=13,name="Fort",standingID=8,min=42000,max=43000,value=42500},
        }}
        st.character.state().reputation=rep
        st.fireEvent=function() end
        return rep
    end
    if client=="era" then
        test("reputation frame gaps: era header, watched standing, detail toggle and collapse",function()
            local rep=standings()
            ReputationFrame_OnShow(ReputationFrame)
            T.ok(ReputationFrame:IsEventRegistered("UPDATE_FACTION"))
            T.eq(ReputationHeader1.Text:GetText(),"Cities")
            T.eq(ReputationBar1:IsShown(),false)
            T.eq(ReputationBar2FactionName:GetText(),"Town")
            T.eq(ReputationBar2FactionName:GetWidth(),100)
            T.ok(ReputationBar2Check:IsShown() and ReputationBar2AtWarCheck:IsShown())
            T.same({ReputationBar2:GetMinMaxValues()},{0,6000})
            T.eq(ReputationBar2:GetValue(),1500)
            T.eq(ReputationDetailFrame:IsShown(),false)
            ReputationBar_OnClick(ReputationBar2)
            T.eq(GetSelectedFaction(),2)
            T.ok(ReputationDetailFrame:IsShown() and ReputationBar2Highlight1:IsShown())
            T.eq(ReputationDetailFactionDescription:GetText(),"Merchants")
            T.ok(ReputationDetailAtWarCheckbox:GetChecked() and ReputationDetailMainScreenCheckbox:GetChecked())
            ReputationBar_OnClick(ReputationBar2)
            T.eq(ReputationDetailFrame:IsShown(),false)
            rep.watched=nil
            rep.factions[3].active=false
            T.ok(IsFactionInactive(3) and not IsFactionInactive(2))
            CollapseFactionHeader(1)
            ReputationFrame_OnEvent(ReputationFrame,"UPDATE_FACTION")
            T.ok(ReputationHeader1.isCollapsed and not ReputationBar2:IsShown())
            ReputationFrame_OnHide(ReputationFrame)
            T.eq(ReputationFrame:IsEventRegistered("QUEST_LOG_UPDATE"),false)
        end)
        test("reputation frame gaps: era scroll offset shifts row index and hides stale rows",function()
            local rep=standings()
            for i=4,18 do rep.factions[i]={id=i+40,name="Group "..i} end
            FauxScrollFrame_SetOffset(ReputationListScrollFrame,3)
            ReputationFrame_Update()
            T.eq(ReputationBar1.index,4)
            T.eq(ReputationBar1FactionName:GetText(),"Group 4")
            T.eq(ReputationBar15:GetID(),18)
            T.eq(ReputationBar1FactionName:GetWidth(),110)
        end)
    else
        test("reputation frame gaps: forever frame selection, data provider, checkboxes and reselection",function()
            standings()
            local f=ReputationFrame
            f:OnShow()
            T.ok(f:IsEventRegistered("UPDATE_FACTION"))
            T.eq(C_Reputation.GetSelectedFaction(),2)
            local provider=f.ScrollBox:GetDataProvider()
            T.eq(provider:GetSize(),3)
            T.eq(provider:Find(2).factionIndex,2)
            local d=f.ReputationDetailFrame
            T.eq(d.Title:GetText(),"Town")
            T.eq(d.StandingBar.fillPercent,.25)
            T.ok(d.AtWarCheckbox:GetChecked() and d.WatchFactionCheckbox:GetChecked())
            T.eq(d.layoutIndex,1)
            d.MakeInactiveCheckbox:SetChecked(true)
            d.MakeInactiveCheckbox:OnClick()
            T.eq(C_Reputation.GetSelectedFaction(),3)
            T.eq(d.Title:GetText(),"Town")
            f:ReselectFactionByID(13)
            f:OnEvent("QUEST_LOG_UPDATE")
            T.eq(d.Title:GetText(),"Fort")
            T.eq(d.StandingBar.fillPercent,1)
            T.eq(d.StandingBar.Text:GetText(),"")
            f:ReselectFactionByID(999)
            d:Refresh()
            T.ok(d.EmptyText:IsShown() and not d.StandingBar:IsShown())
            f:OnHide()
            T.eq(f:IsEventRegistered("UPDATE_FACTION"),false)
        end)
        test("reputation frame gaps: forever list load, side pane row pools and empty reset",function()
            standings()
            local f=ReputationFrame
            local d=f.ReputationDetailFrame
            f:OnLoad()
            T.eq(f.filterDropdown:IsShown(),false)
            d:OnLoad()
            T.eq(d.Footer:GetHeight(),108)
            d:SetDescription("Details",100)
            T.eq(d.Description:GetFontString():GetText(),"Details")
            local row=d:AddRow("Town","Friendly")
            T.eq(row.Value:GetText(),"Friendly")
            T.eq(d:AddIconRow(0,"None").layoutIndex,2)
            T.eq(d:AddSpacer():GetHeight(),8)
            T.eq(d:AddCategory("Cities").layoutIndex,4)
            d:SetEmpty("Choose")
            T.eq(d.layoutIndex,0)
            T.eq(row:IsShown(),false)
            T.eq(d.EmptyText:GetText(),"Choose")
            d:ClearEmpty()
            T.eq(d.EmptyText:IsShown(),false)
        end)
        test("reputation frame gaps: forever faction entry hover, paragon and capped reuse",function()
            local rep=standings()
            rep.factions[2].paragon={threshold=10000,currentValue=10500,hasRewardPending=true}
            local row=CreateFrame("Button",nil,UIParent,"ReputationEntryTemplate")
            local info=C_Reputation.GetFactionDataByIndex(2)
            info.factionIndex=2
            row:Initialize(info)
            local bar=row.Content.ReputationBar
            T.eq(bar.fillPercent,.25)
            T.eq(bar.Text:GetText(),GetText("FACTION_STANDING_LABEL5",UnitSex("player")))
            T.ok(bar.BonusIcon:IsShown() and row.Content.ParagonIcon.Check:IsShown())
            row:OnEnter()
            T.eq(bar.Text:GetText(),bar.barProgressText)
            row:OnClick()
            row:OnLeave()
            T.ok(row:IsSelected() and row.Content.AccountWideIcon:IsShown())
            T.eq(bar.Text:GetText(),bar.reputationStandingText)
            info=C_Reputation.GetFactionDataByIndex(3)
            info.factionIndex=3
            row:Initialize(info)
            T.eq(bar.fillPercent,1)
            T.eq(bar.barProgressText,nil)
            T.ok(not row.Content.ParagonIcon:IsShown() and not bar.BonusIcon:IsShown())
        end)
        test("reputation frame gaps: forever header collapse and colored progress bounds",function()
            standings()
            local h=CreateFrame("Button",nil,UIParent,"ReputationHeaderTemplate")
            local data=C_Reputation.GetFactionDataByIndex(1)
            data.factionIndex=1
            h:Initialize(data)
            T.eq(h.StateIcon:GetAtlas(),"common-button-list-minus")
            h:OnClick()
            T.eq(C_Reputation.GetNumFactions(),1)
            data.isCollapsed=true
            h:Initialize(data)
            T.eq(h.StateIcon:GetAtlas(),"common-button-list-plus")
            h:OnClick()
            T.eq(C_Reputation.GetNumFactions(),3)
            local b=CreateFrame("Frame",nil,UIParent,"ReputationBarTemplate")
            b.FillArea:SetWidth(100)
            b:UpdateBarValues(0,0,4)
            T.eq(b.Fill:IsShown(),false)
            b:UpdateBarValues(0,10,20)
            T.eq(b.Fill:GetWidth(),100)
            b:SetFillTextureByColorType(ColoredProgressBarMixin.ColorType.Green)
            T.eq(b.Fill:GetAtlas(),"common-stat-bar-green")
        end)
    end
    test("help tip gaps: "..client.." pooled template aligns arrow, button, text and appended frame",function()
        alertClient()
        local h=HelpTip
        local parent=CreateFrame("Frame",nil,UIParent)
        local extra=CreateFrame("Frame",nil,UIParent)
        extra:SetHeight(30)
        local info={text="Read me",appendFrame=extra,appendFrameYOffset=-5,offsetX=4,offsetY=6,extraRightMarginPadding=12,
            alignment=h.Alignment.Top,targetPoint=h.Point.RightEdgeCenter,buttonStyle=h.ButtonStyle.Next,textJustifyH="RIGHT"}
        T.ok(h:Show(parent,info))
        local f=h.framePool:GetNextActive()
        T.eq(f:GetTargetPoint(),h.Point.RightEdgeCenter)
        T.eq(f:GetWidth(),238)
        T.eq(f.Text:GetText(),"Read me")
        T.eq(f.Text:GetJustifyH(),"RIGHT")
        T.ok(f.OkayButton:IsShown() and not f.CloseButton:IsShown())
        T.eq(f.OkayButton:GetText(),NEXT)
        T.eq(f:GetHeight(),96+f.Text:GetHeight())
        T.ok(f:IsEventRegistered("DISPLAY_SIZE_CHANGED"))
        T.eq(f.Arrow.rotation,h.ArrowRotation.Left)
        local point,relative,anchor,x,y=f:GetPoint()
        T.eq(point,"TOPLEFT")
        T.eq(relative,parent)
        T.same({anchor,x,y},{"RIGHT",24,41})
        T.eq(extra:GetParent(),f)
        f:AnchorAndRotate(h.Point.LeftEdgeCenter,h.Alignment.Bottom)
        T.eq(f.Arrow.rotation,h.ArrowRotation.Right)
        T.eq(select(4,f:GetPoint()),-24)
        h:Hide(parent,info.text)
        T.eq(h.framePool:GetNumActive(),0)
        T.eq(extra:IsShown(),false)
        T.eq(extra:GetParent(),client=="era" and UIParent or nil)
        T.eq(f:IsEventRegistered("DISPLAY_SIZE_CHANGED"),false)
        T.ok(h:Show(parent,{text="Another",hideArrow=true,buttonStyle=h.ButtonStyle.Close}))
        T.eq(h.framePool:GetNextActive(),f)
        T.eq(f:GetTargetPoint(),h.Point.BottomEdgeCenter)
        T.eq(f.Arrow:IsShown(),false)
        T.eq(f.Text:GetWidth(),190)
        T.ok(f.CloseButton:IsShown() and not f.OkayButton:IsShown())
        f.CloseButton:OnButtonStateChanged()
        T.eq(f.CloseButton.Texture:GetAtlas(),"common-icon-yellowx")
        f.CloseButton:Click()
        T.eq(h.framePool:GetNumActive(),0)
    end)
    test("help tip gaps: "..client.." automatic flipping and horizontal slide stop on release",function()
        alertClient()
        local h=HelpTip
        local target=CreateFrame("Frame",nil,UIParent)
        local x,y=UIParent:GetLeft()+3,UIParent:GetBottom()+4
        function target:GetCenter() return x,y end
        T.ok(h:Show(UIParent,{text="Auto",autoHorizontalSlide=true,autoEdgeFlipping=true,
            targetPoint=h.Point.BottomEdgeCenter,offsetY=7},target))
        local f=h.framePool:GetNextActive()
        f:OnUpdate()
        T.eq(f.appliedAlignment,h.Alignment.Left)
        T.eq(f.appliedTargetPoint,h.Point.TopEdgeCenter)
        T.eq(select(5,f:GetPoint()),13)
        x,y=UIParent:GetRight()-2,UIParent:GetTop()-3
        f:OnUpdate()
        T.eq(f.appliedTargetPoint,h.Point.BottomEdgeCenter)
        T.eq(f.appliedAlignment,h.Alignment.Right)
        T.eq(select(5,f:GetPoint()),-13)
        f:Close()
        T.eq(f:GetScript("OnUpdate"),nil)
        T.eq(f.appliedAlignment,nil)
    end)
    test("help tip gaps: "..client.." callback ordering, hide reason precedence and release",function()
        alertClient()
        local h=HelpTip
        local calls={}
        local info={text="Notify",buttonStyle=h.ButtonStyle.Okay,callbackArg=9,acknowledgeOnHide=true,
            onHideCallback=function(ack,arg,reason) calls[#calls+1]={ack,arg,reason} end,
            onAcknowledgeCallback=function(arg) calls[#calls+1]=arg end}
        T.ok(h:Show(UIParent,info))
        local f=h.framePool:GetNextActive()
        f:SetHideReason(h.HideReason.TargetHidden)
        f:Close()
        T.same(calls,{{true,9,client=="era" and h.HideReason.Acknowledged or h.HideReason.TargetHidden},9})
        T.eq(f:GetHideReason(),h.HideReason.Closed)
        T.eq(h.framePool:GetNumActive(),0)
        T.ok(h:Show(UIParent,info))
        f.OkayButton:Click()
        T.same(calls[3],{true,9,h.HideReason.Acknowledged})
        T.eq(#calls,4)
    end)
    test("help tip gaps: "..client.." frame watcher keeps one callback pair per target",function()
        alertClient()
        T.eq(type(FrameWatcher.pool.private),"function")
        T.eq(select("#",FrameWatcher.pool.private()),0)
        local target=CreateFrame("Frame",nil,UIParent)
        local calls={}
        FrameWatcher:WatchFrame(target,function() calls[#calls+1]="show" end,function() calls[#calls+1]="hide" end)
        FrameWatcher:WatchFrame(target,nil,function() calls[#calls+1]="duplicate" end)
        target:Hide()
        target:Show()
        FrameWatcher:StopWatchingFrame(target)
        target:Hide()
        T.same(calls,{"hide","show"})
        T.eq(FrameWatcher.watchedFrames[target],nil)
    end)
    test("help tip gaps: "..client.." force hide clears watchers and does not duplicate pooled frames",function()
        alertClient()
        local h=HelpTip
        local target=CreateFrame("Frame",nil,UIParent)
        local extra=CreateFrame("Frame",nil,UIParent)
        T.ok(h:Show(UIParent,{text="Tip",buttonStyle=h.ButtonStyle.GotIt,autoHideWhenTargetHides=true,appendFrame=extra},target))
        T.ok(h.framePool:GetNextActive().OkayButton:IsShown())
        h:ForceHideAll()
        T.eq(h.framePool:GetNumActive(),0)
        T.eq(FrameWatcher.watchedFrames[target],nil)
        T.eq(extra:IsShown(),false)
        T.ok(h:Show(UIParent,{text="One"}))
        T.ok(h:Show(UIParent,{text="Two"}))
        target:Hide()
        T.eq(h.framePool:GetNumActive(),2)
        T.ok(h:IsShowing(UIParent,"One") and h:IsShowing(UIParent,"Two"))
        h:HideAll(UIParent)
    end)
    local function communityData()
        local _,_,st=alertClient()
        local types,presence,streams=Enum.ClubType,Enum.ClubMemberPresence,Enum.ClubStreamType
        local social={clubsEnabled=true,clubs={
            {clubId=11,name="Friends",clubType=types.Character,favoriteTimeStamp=12,streams={
                {name="General",streamType=streams.General,streamId=3,viewMarker=5},
                {name="Planning",streamType=streams.Other,streamId=8,viewMarker=7}},
                notifications={{streamId=3,filter=Enum.ClubStreamNotificationFilter.All}},
                members={{name="Zed",memberId=1,level=20,role=2,presence=presence.Online},
                    {name="Blue",memberId=2,level=40,role=2,presence=presence.Online},
                    {name="Away",memberId=3,level=60,role=1,presence=presence.Offline}}},
            {clubId=12,name="Guild",clubType=types.Guild,streams={{name="Officers",streamType=streams.Officer,streamId=2}}},
            {clubId=13,name="Group",clubType=types.BattleNet,members={
                {name="Sun",memberId=11,presence=presence.Away,role=2},{name="Moon",memberId=12,presence=presence.Away,role=2}}}
        }}
        st.character.state().social=social
        st.fireEvent=function() end
        return social.clubs
    end
    test("community row gaps: "..client.." member sort, offline filters and override fallback",function()
        communityData()
        local u=CommunitiesUtil
        local all=u.GetAndSortMemberInfo(11)
        T.eq(#all,3)
        T.eq(all[1].name,"Blue")
        T.eq(all[3].name,"Away")
        T.eq(#u.GetAndSortMemberInfo(11,nil,true),2)
        T.eq(u.GetAndSortMemberInfo(13)[1].name,"Moon")
        local lookup=u.GetMemberInfoLookup(all)
        T.same(u.SortMembersByList(lookup,{1,5,3}),{lookup[1],lookup[3]})
        u.SortMemberInfoWithOverride(11,all,function(a,b)
            if a.memberId==3 or b.memberId==3 then return a.memberId==3 end
        end)
        T.eq(all[1].name,"Away")
        T.eq(all[2].name,"Blue")
        T.ok(u.CanKickClubMember({kickableRoleIds={1,2}},lookup[1]))
        T.same({u.GetMemberRGB({})},{BATTLENET_FONT_COLOR:GetRGB()})
    end)
    test("community row gaps: "..client.." stream ordering, lookup, ignored streams and unread markers",function()
        local clubs=communityData()
        local u,k=CommunitiesUtil,Enum.ClubStreamType
        u.SortClubs(clubs)
        T.eq(clubs[1].clubId,12)
        T.eq(clubs[2].clubId,11)
        local streams={{streamType=k.Other,creationTime=15},{streamType=k.Officer},{streamType=k.Other,creationTime=3},{streamType=k.Guild}}
        if client=="forever" then table.insert(streams,{streamType=k.Discord}) end
        u.SortStreams(streams)
        T.eq(streams[1].streamType,k.Guild)
        T.eq(streams[#streams].creationTime,15)
        if client=="forever" then T.eq(streams[3].streamType,k.Discord) end
        T.same({u.FindCommunityAndStreamByName("friends")},{11,3})
        T.same({u.FindCommunityAndStreamByName("FRIENDS","planning")},{11,8})
        T.same({u.FindGuildStreamByType(k.Officer)},{12,2})
        T.eq(u.DoesCommunityHaveOtherUnreadMessages(11,3),nil)
        T.ok(u.DoesOtherCommunityHaveUnreadMessages(12))
        T.ok(u.DoesAnyCommunityHaveUnreadMessages())
        u.ClearAllUnreadNotifications(11)
        T.eq(u.DoesCommunityStreamHaveUnreadMessages(11,8),false)
        T.eq(u.DoesCommunityHaveUnreadMessages(11),nil)
    end)
    test("community row gaps: "..client.." channel header updates category, click, disabled and reset state",function()
        alertClient()
        local list=Mixin(CreateFrame("Frame",nil,UIParent),ChannelListMixin)
        list.collapsedStates={}
        function list:Update() self.updated=true end
        local row=CreateFrame("Button",nil,CreateFrame("Frame",nil,list),"ChannelButtonHeaderTemplate")
        row:Setup(nil,"Group",true,nil,2,false,"CHANNEL_CATEGORY_GROUP")
        T.eq(row:GetChannelList(),list)
        T.ok(row:IsHeader())
        T.eq(row:GetMemberCountText(),"(2)")
        T.eq(row.Text:GetText(),NORMAL_FONT_COLOR:WrapTextInColorCode("Group"))
        T.eq(row.Collapsed:GetAtlas(),"voicechat-channellist-category-minus")
        row:OnClick("RightButton")
        T.eq(list.updated,nil)
        row:OnClick("LeftButton")
        T.ok(list.updated and row:IsCollapsed())
        row:Update()
        T.eq(row.Collapsed:GetAtlas(),"voicechat-channellist-category-plus")
        row:SetVoiceChannel({channelID=44,isActive=true})
        T.ok(row:IsVoiceActive())
        T.eq(row:GetVoiceChannelID(),44)
        row:SetRemoved(true)
        T.eq(row:IsVoiceActive(),false)
        row:SetRemoved(false)
        row:ClearVoiceChannel()
        T.eq(row:GetVoiceChannelID(),nil)
        if client=="forever" then
            row:SetActive(true)
            row:SetChannelIsRegional(true)
            T.eq(row:AllowedToLeave(),false)
        end
        row:SetMemberCount(0)
        row:Update()
        T.ok(not row:IsEnabled() and not row.Collapsed:IsShown())
        row:Reset()
        T.ok(row:IsEnabled() and not row:IsShown())
    end)
    test("community row gaps: "..client.." invitation, ticket and add row reuse controls and unread state",function()
        local clubs=communityData()
        local parent=CreateFrame("Frame",nil,UIParent)
        function parent:GetSelectedClubId() return self.selected or 11 end
        function parent:SelectClub(id) self.selected=id end
        local list=Mixin(CreateFrame("Frame",nil,parent),CommunitiesListMixin)
        list.pendingFavorites={}
        function list:ShouldShowNewCommunityFlash() return false end
        parent.CommunitiesList=list
        local target=CreateFrame("Frame",nil,CreateFrame("Frame",nil,list))
        local row=CreateFrame("Button",nil,target,"CommunitiesListEntryTemplate")
        row:Init({clubInfo=clubs[1]})
        T.eq(row:GetClubId(),11)
        T.ok(row.Selection:IsShown() and row.FavoriteIcon:IsShown() and row.UnreadNotificationIcon:IsShown())
        row:OnClick("LeftButton")
        T.eq(parent.selected,11)
        CommunitiesUtil.ClearAllUnreadNotifications(11)
        row:OnEvent("STREAM_VIEW_MARKER_UPDATED",11,3)
        T.eq(row.UnreadNotificationIcon:IsShown(),false)
        row:Init({clubInfo={clubId=13,name="Invite",clubType=Enum.ClubType.BattleNet,isInvitation=true}})
        T.ok(row:IsInvitation() and row.InvitationIcon:IsShown() and row.UnreadNotificationIcon:IsShown())
        row:OnClick("RightButton")
        T.eq(parent.selected,11)
        row:OnClick("LeftButton")
        T.eq(parent.selected,13)
        row:Init({clubInfo={clubInfo=clubs[1],isTicket=true}})
        T.ok(row:IsTicket() and not row.Icon:IsShown())
        row:Init({setJoinCommunity=true})
        T.eq(row:GetClubId(),nil)
        T.eq(row.Icon:GetAtlas(),"communities-icon-addgroupplus")
        T.ok(not row.Selection:IsShown() and not row.UnreadNotificationIcon:IsShown())
        row:SetEntryEnabled(false)
        T.eq(row:IsEnabled(),false)
        row:OnHide()
        T.eq(row:IsEventRegistered("STREAM_VIEW_MARKER_UPDATED"),false)
        row:OnShow()
        T.ok(row:IsEventRegistered("STREAM_VIEW_MARKER_UPDATED"))
    end)
    if client=="era" then
        test("supertracked gaps: Era omits the navigation frame",function()
            alertClient()
            T.eq(SuperTrackedFrame,nil)
            T.eq(SuperTrackedFrameMixin,nil)
        end)
        test("tracking row gaps: era omits Forever-only templates",function()
            alertClient()
            T.eq(ContentTrackingElementMixin,nil)
            T.eq(LootHistoryElementMixin,nil)
            T.eq(DamageMeterEntryMixin,nil)
        end)
    else
        test("supertracked gaps: Forever stock frame installs XML anchors and lifecycle scripts",function()
            alertClient()
            local f=SuperTrackedFrame
            T.eq(f:GetWidth(),100)
            T.eq(f:GetHeight(),100)
            T.eq(f:GetParent(),UIParent)
            T.eq(f:GetFrameStrata(),"BACKGROUND")
            T.eq(f:GetNumChildren(),0)
            T.eq(f:GetNumRegions(),4)
            T.eq(f.Icon:GetObjectType(),"Texture")
            T.eq(f.IconBorder:GetDrawLayer(),"OVERLAY")
            T.eq(f.DistanceText:GetObjectType(),"FontString")
            T.eq(f.DistanceText:GetFontObject(),GameFontNormal)
            T.eq(f.Icon:GetAtlas(),"Navigation-Tracked-Icon")
            T.eq(f.Arrow:GetAtlas(),"Navigation-Tracked-Arrow")
            T.eq(f.Arrow:IsShown(),false)
            T.eq(f.IconBorder:IsShown(),false)
            T.eq(f.IconBorder:GetNumPoints(),2)
            local p,target,r,x,y=f.DistanceText:GetPoint()
            T.eq(p,"TOP")
            T.eq(target,f.Icon)
            T.eq(r,"BOTTOM")
            T.eq(y,-8)
            T.ok(f:IsEventRegistered("NAVIGATION_DESTINATION_REACHED"))
            local point
            H.stub(C_Navigation,"GetFrame",function() return point end)
            f:GetScript("OnUpdate")(f,0.1)
            T.eq(f:IsShown(),false)
            point=CreateFrame("Frame")
            local event=f:GetScript("OnEvent")
            event(f,"NAVIGATION_FRAME_CREATED")
            T.ok(f:IsShown())
            T.eq(f.navFrame,point)
            T.eq(select(2,f:GetPoint()),point)
            event(f,"SUPER_TRACKING_CHANGED")
            T.eq(f:GetAlpha(),0)
            event(f,"NAVIGATION_FRAME_DESTROYED")
            T.eq(f.navFrame,nil)
            T.eq(f:GetNumPoints(),0)
        end)
        test("supertracked gaps: Forever disabled ping stays defaulted and overrides only see clamp changes",function()
            local _,_,st=alertClient()
            local f=SuperTrackedFrame
            local stop=H.recordEmptyCalls(st,{"@tests/"})
            T.eq(select("#",f:PingNavFrame()),0)
            local rows=stop()
            T.eq(rows[1].name,"SuperTrackedFrameMixin.PingNavFrame")
            T.eq(rows[1].defaulted,true)
            local clamped,count=false,0
            H.stub(C_Navigation,"WasClampedToScreen",function() return clamped end)
            function f:PingNavFrame() count=count+1 end
            f:UpdateClampedState()
            f:UpdateClampedState()
            T.eq(count,1)
            clamped=true
            f:UpdateClampedState()
            T.eq(count,2)
            T.eq(f.isClamped,true)
        end)
        test("tracking row gaps: forever shift-click, grouped tracking and recycled elements",function()
            local _,_,st=alertClient()
            local util=ContentTrackingUtil
            local kind=Enum.ContentTrackingType.Mount
            local state=st.capi.get().contentTracking
            state.entries={[kind]={[7]={targetType=Enum.ContentTrackingTargetType.JournalEncounter,targetID=32},[9]={}}}
            state.encounters={[32]={journalEncounterID=21,difficultyID=2}}
            local row=CreateFrame("Frame",nil,UIParent,"ContentTrackingElementTemplate")
            row:SetTrackable(kind,7)
            row:AddTrackable(kind,9)
            T.ok(row:HasTrackableSource())
            T.eq(#row.trackables,2)
            T.eq(row:CheckTrackableClick("LeftButton",kind,7),false)
            H.stub(util,"IsTrackingModifierDown",function() return true end)
            T.eq(row:CheckTrackableClick("RightButton",kind,7),false)
            T.ok(row:CheckTrackableClick("LeftButton",kind,7))
            local check=row.ContentTrackingCheckmark
            T.ok(check:IsShown())
            T.eq(check:GetPoint(),"BOTTOMRIGHT")
            T.ok(util.IsContentTrackedInEncounter(21))
            T.eq(util.GetTrackingMapInfoByEncounterID(21)[1].difficultyID,2)
            local k,id=util.SplitCombinedID(util.MakeCombinedID(kind,7))
            T.eq(k,kind); T.eq(id,7)
            T.ok(row:CheckTrackableClick("LeftButton",kind,9))
            T.ok(row:CheckTrackableClick("LeftButton",kind,7))
            T.ok(check:IsShown())
            C_ContentTracking.StopTracking(kind,9,Enum.ContentTrackingStopType.Manual)
            EventRegistry:TriggerEvent("CONTENT_TRACKING_UPDATE",kind,9,false)
            T.eq(check:IsShown(),false)
            row:Hide()
            T.eq(#row.trackables,0)
            C_ContentTracking.StartTracking(kind,7)
            EventRegistry:TriggerEvent("CONTENT_TRACKING_UPDATE",kind,7,true)
            T.eq(check:IsShown(),false)
            EventRegistry:TriggerEvent("CONTENT_TRACKING_IS_ENABLED_UPDATE",false)
            row:SetTrackable(kind,7)
            T.eq(#row.trackables,0)
        end)
        test("tracking row gaps: forever loot updates only matching drop and clears prior winner",function()
            local _,_,st=alertClient()
            local rolls=Enum.EncounterLootDropRollState
            local leader={playerClass="MAGE",playerName="Winner",roll=71,state=rolls.NeedMainSpec}
            local drop={lootListKey=2,itemHyperlink="item:2589",currentLeader=leader,isTied=true,
                playerRollState=rolls.NeedMainSpec,rollInfos={leader}}
            st.capi.get().lootHistory={encounters={[33]={drop}}}
            local f=CreateFrame("Frame",nil,UIParent,"LootHistoryElementTemplate")
            f:OnShow()
            T.ok(f:IsEventRegistered("LOOT_HISTORY_UPDATE_DROP"))
            f:SetDrop(33,2)
            T.eq(f.ItemName:GetText(),"Linen Cloth")
            T.eq(f.Item.icon:GetTexture(),132889)
            T.eq(f.PendingRollInfo.CurrentWinnerText:GetText(),LOOT_HISTORY_CURRENT_WINNER:format(LOOT_HISTORY_ROLL_TIE,71))
            T.eq(f.PlayerRoll.PlayerRollIcon:GetAtlas(),"lootroll-rollicon-yourolled-need")
            drop.winner=leader
            f:OnEvent("LOOT_HISTORY_UPDATE_DROP",34,2)
            T.ok(f.PendingRollInfo:IsShown())
            f:OnEvent("LOOT_HISTORY_UPDATE_DROP",33,2)
            T.ok(f.WinningRollInfo:IsShown())
            T.eq(f.WinningRollInfo.WinningRoll:GetText(),RAID_CLASS_COLORS.MAGE:WrapTextInColorCode("Winner"))
            drop.winner,drop.allPassed,drop.playerRollState=nil,true,rolls.Pass
            f:OnEvent("LOOT_HISTORY_UPDATE_DROP",33,2)
            T.ok(f.AllPassedInfo:IsShown() and not f.WinningRollInfo:IsShown() and not f.PlayerRoll:IsShown())
            f:OnEnter()
            T.ok(GameTooltip:IsOwned(f))
            local line=GameTooltip.insertedFrames[1]
            T.eq(line.RollIcon:GetAtlas(),"lootroll-icon-pass")
            f:OnLeave()
            T.eq(line:IsShown(),false)
            f:OnHide()
            T.eq(f:IsEventRegistered("LOOT_HISTORY_UPDATE_DROP"),false)
        end)
        test("tracking row gaps: forever damage meter source styles and death reuse",function()
            alertClient()
            local row=CreateFrame("Button",nil,UIParent,"DamageMeterSourceEntryTemplate")
            row:Init({name="Caster",index=2,classFilename="MAGE",classification="elite",totalAmount=120,
                amountPerSecond=12,maxAmount=240,sessionTotalAmount=480,specIconID=123})
            T.eq(row:GetName():GetText(),"2. Caster")
            T.eq(row:GetIcon():GetTexture(),123)
            T.eq(row:GetStatusBar():GetValue(),120)
            T.eq(select(2,row:GetStatusBar():GetMinMaxValues()),240)
            row:SetNumberDisplayType(Enum.DamageMeterNumbers.Complete)
            T.eq(row:GetValue():GetText(),DAMAGE_METER_ENTRY_FORMAT_COMPLETE:format("120","12",25))
            row:SetUseClassColor(true)
            T.eq(row:GetDesiredBarColor(),RAID_CLASS_COLORS.MAGE)
            row:SetBackgroundAlpha(.35)
            row:SetBarHeight(30)
            T.eq(row:GetBarHeight(),30)
            row:SetTextScale(1.2)
            T.eq(row:GetTextScale(),1.2)
            row:SetShowBarIcons(true)
            row:SetStyle(Enum.DamageMeterStyle.Bordered)
            T.eq(row:GetBackground():GetAlpha(),1)
            T.eq(row:GetBackgroundEdge():IsShown(),false)
            T.eq(select(4,row:GetIconAttachmentAnchor()),5)
            row:SetStyle(Enum.DamageMeterStyle.FullBackground)
            T.eq(row:GetBackground():GetAlpha(),1)
            row:SetStyle(Enum.DamageMeterStyle.Thin)
            T.eq(row:GetBackgroundAlpha(),.35)
            T.eq(row:GetBackgroundRegionAlpha(),1)
            T.eq(row:GetBackground():GetAlpha(),1)
            T.eq(select(2,row:GetStatusBar():GetPoint(2)),row:GetName())
            row:Init({name="Other",index=1,sourceCreatureID=6,classFilename="",suppressIcon=true,
                deathRecapID=4,deathTimeSeconds=-1})
            T.eq(row:GetName():GetText(),"Other")
            T.eq(row:GetValue():GetText(),"")
            T.eq(row:GetStatusValue(),1)
            T.eq(row:GetMaxStatusValue(),1)
            T.eq(row:GetDesiredBarColor(),DAMAGE_METER_STATUS_BAR_CREATURE_COLOR)
            T.eq(row:GetIcon():IsShown(),false)
        end)
        test("tracking row gaps: forever spell details, percentage and primary value switch",function()
            alertClient()
            H.stub(C_Spell,"GetSpellName",function() return "Frost" end)
            H.stub(C_Spell,"GetSpellTexture",function() return 666 end)
            local row=CreateFrame("Button",nil,UIParent,"DamageMeterSpellEntryTemplate")
            row:Init({spellID=77,combatSpellDetails={unitName="Target",isMob=true},
                totalAmount=80,amountPerSecond=8,sessionTotalAmount=100,showsValuePerSecondAsPrimary=true})
            T.eq(row:GetSpellID(),77)
            T.eq(row:GetName():GetText(),DAMAGE_METER_SPELL_ENTRY_UNIT:format("Frost","Target"))
            T.eq(row:GetIcon():GetTexture(),666)
            T.eq(row:GetValue():GetText(),DAMAGE_METER_ENTRY_FORMAT_COMPLETE:format("8","80",80))
            T.ok(row:IsCreature())
            row:Init({spellID=77,combatSpellDetails={isPet=true,isMob=true},creatureName="Pet"})
            T.eq(row:GetName():GetText(),DAMAGE_METER_SPELL_ENTRY_CREATURE:format("Frost","Pet"))
            T.eq(row:IsCreature(),false)
        end)
    end
    test("tutorial gaps: "..client.." linked queue preserves insertion and detached nodes",function()
        alertClient()
        local l=CreateFromMixins(DoublyLinkedListMixin)
        local a,b,c,d={},{},{},{}
        l:PushBack(c)
        l:PushFront(a)
        l:InsertBefore(b,c)
        l:InsertAfter(d,c)
        T.eq(l.nodeCount,4)
        local order={}
        for i,node in l:EnumerateNodesReverse() do order[i]=node end
        T.eq(order[1],d)
        T.eq(order[3],b)
        T.eq(l:Remove(b),b)
        T.eq(b.next,nil)
        T.eq(b.prev,nil)
        T.eq(a.next,c)
        T.eq(l:PopFront(),a)
        T.eq(l:PopBack(),d)
        T.eq(l:PopBack(),c)
        T.eq(l:PopBack(),nil)
        T.eq(l.nodeCount,0)
        if client=="era" then T.eq(Dispatcher,nil); T.eq(TutorialManager,nil); T.eq(GameTutorials,nil) end
    end)
    if client=="forever" then
        test("tutorial gaps: forever dispatcher snapshots, one-time callbacks and owner cleanup",function()
            local _,_,st=alertClient()
            H.taint(st)
            local d=Dispatcher
            local owner={n=0}
            function owner:PLAYER_LOGIN(v) self.n=self.n+v end
            d:RegisterEvent("PLAYER_LOGIN",owner)
            d:RegisterEvent("PLAYER_LOGIN",owner)
            local once=0
            d:RegisterEvent("PLAYER_LOGIN",function() once=once+1 end,true)
            d:OnEvent("PLAYER_LOGIN",2)
            d:OnEvent("PLAYER_LOGIN",3)
            T.eq(once,1)
            T.eq(owner.n,5)
            d:RegisterEvent("OnUpdate",function(dt) owner.n=owner.n+dt end,true)
            d.EventFrame:GetScript("OnUpdate")(d.EventFrame,1)
            T.eq(d.EventFrame:GetScript("OnUpdate"),nil)
            local target={Foo=function(x) return x*2 end}
            function owner:Foo(x) self.n=self.n+x end
            d:RegisterFunction(target,"Foo",owner)
            T.eq(target.Foo(4),8)
            T.eq(owner.n,10)
            local f=CreateFrame("Frame")
            function owner:OnHide(frame) self.last=frame end
            d:RegisterScript(f,"OnHide",owner)
            f:Hide()
            T.eq(owner.last,f)
            d:UnregisterAll(owner)
            owner.last=nil
            f:Show(); f:Hide()
            target.Foo(4)
            d:OnEvent("PLAYER_LOGIN",4)
            T.eq(owner.n,10)
            T.eq(owner.last,nil)
            d:ToggleDebugEvent("PLAYER_LOGIN",true)
            T.ok(d.DebugFrame:IsEventRegistered("PLAYER_LOGIN"))
            d:OnSlash_Event("NONE")
            T.eq(d.DebugFrame:IsEventRegistered("PLAYER_LOGIN"),false)
            d:OnSlash_Verbose("enabled")
            T.eq(d.DebugVerbose,true)
            d:OnSlash_Verbose("disabled")
            T.eq(d.DebugVerbose,false)
        end)
        test("tutorial gaps: forever tutorial queue and watcher lifecycle",function()
            alertClient()
            local t=TutorialManager
            T.eq(t:CanShutdownTutorial(),true)
            T.eq(t:CanShowSupertrackTutorial(),false)
            SetCVar("showNPETutorials","0")
            T.eq(t:CanBootstrapNPE(),false)
            local function make(name)
                return {class={name=name},Name=function(s) return s.class.name end,
                    OnAdded=function(s,args) s.args=args end,OnRemoved=function(s) s.removed=true end,
                    CanBegin=function(s,args) return args[1]~=0 end,Begin=function(s,args) s.start=args; s.IsActive=true end,
                    StartWatching=function(s) s.watching=true end,StopWatching=function(s) s.watching=false end,
                    Complete=function(s) s.done=true end,Interrupt=function(s) s.interrupted=true end}
            end
            local a,b=make("one"),make("two")
            t:Begin()
            t:AddTutorial(a,nil,42)
            t:AddTutorial(b,"override")
            T.eq(a.args,42)
            t:Queue("one",0)
            T.eq(TutorialQueue.currentTutorial,nil)
            t:Queue("one",12)
            t:Queue("override",21)
            T.eq(TutorialQueue.currentTutorial,a)
            T.eq(a.start[1],12)
            T.eq(TutorialQueue.queue.nodeCount,1)
            t:Finished("one")
            T.ok(a.done and not a.inProgress)
            T.eq(b.start[1],21)
            t:ShutdownTutorial("override")
            T.ok(b.interrupted and b.removed)
            local w,x=make("watch"),make("watch")
            t:AddWatcher(w,true)
            t:AddWatcher(x,true)
            T.ok(not w.watching and x.watching)
            t:StopWatcher("watch",true)
            T.ok(x.done and not x.watching)
            T.eq(t:GetWatcher("watch"),nil)
            t:AddWatcher(w,true)
            t:OnCVARsUpdated("showTutorials","0")
            T.ok(w.interrupted and not w.watching)
            T.eq(t:GetIsActive(),false)
            T.eq(TutorialQueue.currentTutorial,nil)
        end)
        test("tutorial gaps: forever Camelot settings, bootstrap and profession gating",function()
            local _,_,st=alertClient()
            local t=TutorialManager
            local seen,n=0,0
            for _,k in ipairs({"AddSpecAndTalentTutorials","AddFrameTutorials","AddDragonridingTutorials","AddPerksProgramTutorials"}) do
                H.stub(_G,k,function() n=n+1 end)
            end
            H.stub(_G,"AddEvokerTutorials",function() seen=seen+1 end)
            H.stub(_G,"AddRPETutorials",function() seen=seen+1 end)
            H.stub(_G,"GetProfessions",function() return 3 end)
            H.stub(Settings,"GetSetting",function() return {GetValue=function() return true end} end)
            SetCVar("professionAccessorySlotsExampleShown","1")
            SetCVar("professionToolSlotsExampleShown","1")
            SetCVar("closedInfoFrames",string.char(2))
            H.stub(_G,"NewPlayerExperience",{GetIsActive=function() return true end})
            GameTutorials:Initialize()
            t:OnSettingsLoaded()
            T.eq(seen,2)
            T.eq(n,0)
            NewPlayerExperience.GetIsActive=function() return false end
            t:OnSettingsLoaded()
            T.eq(n,4)
            T.eq(t:GetIsActive(),true)
            local done
            t:CheckHasCompletedFrameTutorial(LE_FRAME_TUTORIAL_FIRST_PROFESSION,function(v) done=v end)
            st.variablesLoaded()
            T.eq(done,true)
            H.stub(_G,"GetProfessions",function() end)
            SetCVar("professionToolSlotsExampleShown","0")
            t:OnSettingsLoaded()
            T.ok(t:GetWatcher("FirstProfessionWatcher").IsActive)
            T.ok(t:GetWatcher("ProfessionInventoryWatcher").IsActive)
            T.ok(t:GetTutorial("EquipProfessionGear"))
            t:Shutdown()
            T.eq(t:GetWatcher("FirstProfessionWatcher"),nil)
        end)
        test("tutorial gaps: forever quest callbacks and range watcher cancellation",function()
            alertClient()
            local q=TutorialQuestManager
            local complete,turned=false,false
            H.stub(C_QuestLog,"GetTitleForQuestID",function() return "Quest" end)
            H.stub(C_QuestLog,"IsComplete",function() return complete end)
            H.stub(C_QuestLog,"IsQuestFlaggedCompleted",function() return turned end)
            q:Initialize()
            Dispatcher:OnEvent("QUEST_ACCEPTED",981)
            local o={}
            function o:Quest_Accepted(data) self.data=data end
            function o:Quest_ObjectivesComplete(data) self.done=data:AreObjectivesComplete() end
            function o:Quest_TurnedIn(data) self.turned=data.IsComplete end
            q:RegisterForCallbacks(o)
            T.eq(o.data.QuestID,981)
            T.ok(q:AreQuestsPending())
            complete=true
            q:QUEST_LOG_UPDATE()
            T.ok(o.done)
            turned=true
            q:QUEST_LOG_UPDATE()
            T.ok(o.turned)
            q:Shutdown()
            local r=TutorialRangeManager
            r:Initialize()
            local n=0
            H.stub(_G,"ClosestUnitPosition",function(id) return 0,0,id end)
            r:StartWatching({3,8},r.Type.Unit,4,function() n=n+1 end,r.Mode.All)
            r:_Check()
            T.eq(n,1)
            T.eq(#r.WatchList,1)
            H.stub(_G,"ClosestUnitPosition",function() return 0,0,2 end)
            r:_Check()
            T.eq(n,2)
            T.eq(#r.WatchList,0)
            T.eq(r.Ticker,nil)
        end)
    end
    local function paged(kind,view,width,height)
        local f=CreateFrame("Frame",nil,UIParent,"Paged"..kind.."ContentFrameTemplate")
        f.ViewFrames={}
        for i=1,2 do
            local v=CreateFrame("Frame",nil,f,view)
            v:SetSize(width,height)
            f.ViewFrames[i]=v
        end
        f:SetPagingControls(CreateFrame("Frame",nil,f,"PagingControlsHorizontalTemplate"))
        f:SetElementTemplateData({square={template="UIPanelSquareButton",
            initFunc=function(b,data) b.id=data.id end}})
        return f
    end
    local function group(count,start)
        local elements={}
        for i=1,count do elements[i]={templateKey="square",id=(start or 0)+i} end
        return {elements=elements}
    end
    test("paged content gaps: "..client.." list splits, retains views and finds off-page frames",function()
        alertClient()
        local f=paged("VerticalList","VerticalLayoutFrame",78,52)
        local updates=0
        f:RegisterCallback("OnUpdate",function() updates=updates+1 end)
        local dp=CreateDataProvider({group(5)})
        f:SetDataProvider(dp)
        local controls=f.PagingControls
        T.eq(controls:GetMaxPages(),3)
        T.eq(#f:GetFrames(),2)
        T.eq(f:GetSize(),5)
        local function fifth(d) return d.id==5 end
        local d,b=f:TryGetElementAndFrameByPredicate(fifth)
        T.eq(d.id,5)
        T.eq(b,nil)
        b=f:GoToElementByPredicate(fifth)
        T.eq(b.id,5)
        T.eq(b.isNew,false)
        T.eq(b.layoutIndex,1)
        T.eq(controls:GetCurrentPage(),3)
        f:SetViewsPerPage(2,true)
        T.eq(controls:GetCurrentPage(),2)
        T.eq(controls:GetMaxPages(),2)
        T.eq(f:GetFrames()[1].id,5)
        f:OnMouseWheel(1)
        T.eq(controls:GetCurrentPage(),1)
        T.eq(#f:GetFrames(),4)
        T.eq(f:GetFrames()[3]:GetParent(),f.ViewFrames[2])
        local n=0
        f:ForEachFrame(function(_,data) n=n+1; return data.id==2 end)
        T.eq(n,2)
        T.ok(updates>=3)
        f:RemoveDataProvider()
        T.eq(#f:GetFrames(),0)
        T.eq(controls:GetMaxPages(),1)
        T.eq(f:GetSize(),0)
    end)
    test("paged content gaps: "..client.." horizontal list keeps header with first row and counts spacers",function()
        alertClient()
        local f=paged("HorizontalList","HorizontalLayoutFrame",88,26)
        local second=group(1,1)
        second.header={templateKey="square",id=9}
        f:SetDataProvider(CreateDataProvider({group(1),second}))
        T.eq(f:GetSize(),4)
        T.ok(f:GetElementDataByIndex(2).isSpacer)
        T.eq(f:FindIndexByPredicate(function(d) return d.isHeader end),3)
        T.eq(#f:GetFrames(),3)
        T.ok(f:GetFrames()[2].expand)
        T.eq(f:GetFrames()[2].layoutIndex,3)
        f.ViewFrames[1]:SetWidth(78)
        f:UpdateLayouts()
        T.eq(#f.viewDataList,2)
        T.eq(#f.viewDataList[1],1)
        T.eq(f.viewDataList[2][1],second.header)
        T.eq(f:GetSize(),3)
        f:SetDataProvider(CreateDataProvider())
        T.eq(f.PagingControls:GetMaxPages(),1)
        T.eq(f:GetSize(),0)
        T.raises(function() f:InternalGetTemplateInfo("bad") end)
    end)
    test("paged content gaps: "..client.." grid stride, cell sizes and padding",function()
        alertClient()
        for _,kind in ipairs({"NaturalSizeGrid","CellSizeGrid"}) do
            local f=paged(kind,nil,78,52)
            f:SetDataProvider(CreateDataProvider({group(7)}))
            T.eq(#f:GetFrames(),6)
            T.eq(f.PagingControls:GetMaxPages(),2)
            local cols,rows=f:TryGetMaxGridCountForTemplateInView("square",1)
            T.eq(cols,3)
            T.eq(rows,2)
            T.eq(f:TryGetMaxGridCountForTemplateInView("square",2),nil)
            f.xPadding=2
            f:UpdateLayouts()
            if kind=="NaturalSizeGrid" then
                T.eq(#f:GetFrames(),4)
            else
                T.eq(f.autoExpandWidthPerCell,74/3)
                local spec={keyValues={{key="cellSize",value="2"}}}
                f:ProcessTemplateInfo(spec)
                T.eq(f:GetElementStride(spec,false,true),2)
                T.eq(f:GetElementStride(spec,true,true),3)
            end
        end
    end)
    test("paged content gaps: "..client.." condensed grid fills columns then starts a fresh view",function()
        alertClient()
        local f=paged("CondensedVerticalGrid","StaticGridLayoutFrame",78,52)
        f:SetDataProvider(CreateDataProvider({group(8)}))
        T.eq(#f.viewDataList,2)
        T.eq(#f:GetFrames(),6)
        T.eq(f:GetFrames()[4].gridColumn,2)
        T.eq(f:GetFrames()[4].gridRow,2)
        f.PagingControls.NextPageButton:Click()
        T.eq(#f:GetFrames(),2)
        T.eq(f:GetFrames()[2].gridColumn,2)
        T.eq(f:GetFrames()[2].gridRow,1)
        T.eq(type(f:GetFrames()[2]:GetElementData().isFiller),client=="forever" and "boolean" or "nil")
        f.ViewFrames[1]:SetHeight(78)
        f.fillerTemplate="UIPanelSquareButton"
        f.dataProvider=CreateDataProvider({group(2)})
        local view=f:SplitElementsIntoViewData()[1]
        if client=="forever" then
            T.eq(#view,8)
            T.ok(view[3].isFiller)
            T.eq(view[3].gridColumn,1)
            T.eq(view[3].gridRow,2)
            T.eq(view[8].gridColumn,3)
        else
            T.eq(#view,2)
        end
    end)
    if client=="era" then
        test("stat row gaps: era omits unloaded list and Camelot row templates",function()
            alertClient()
            T.eq(TemplatedListMixin,nil)
            T.eq(TemplatedListElementMixin,nil)
            T.eq(StatisticsEntryMixin,nil)
            T.eq(SkillsEntryMixin,nil)
        end)
    else
        test("stat row gaps: forever list initialization, shifted selection and partial page",function()
            alertClient()
            -- Stock list containers are hidden until their OnLoad configures the list.
            local parent=CreateFrame("Frame",nil,UIParent)
            parent:Hide()
            local list=CreateFrame("Frame",nil,parent,"TemplatedListTemplate")
            list:Hide()
            local count,offset,selected,last=4,2
            local rows={}
            function list:InitializeList()
                for i=1,3 do
                    local b=CreateFrame("Button",nil,self,self:GetElementTemplate())
                    function b:InitElement(...) self.initCount=select("#",...); self.extra=select(3,...) end
                    function b:UpdateDisplay() self.displayIndex=self:GetListIndex() end
                    function b:OnSelected() self.chosen=true end
                    rows[i]=b
                end
            end
            function list:GetNumElementFrames() return #rows end
            function list:GetElementFrame(i) return rows[i] end
            function list:GetListOffset() return offset end
            function list:ResetDisplay() offset=0 end
            T.eq(list:CanDisplay(),false)
            list:SetElementTemplate("TemplatedListElementTemplate","one",nil,3)
            list:SetElementTemplate("ignored")
            T.eq(list:GetElementTemplate(),"TemplatedListElementTemplate")
            list:SetGetNumResultsFunction(function() return count end)
            list:SetRefreshCallback(function(n) last=n end)
            list:SetSelectionCallback(function(i) selected=i end)
            parent:Show()
            list:Show()
            T.ok(list:IsInitialized())
            T.eq(last,2)
            T.eq(rows[1].displayIndex,3)
            T.eq(rows[1].initCount,3)
            T.eq(rows[1].extra,3)
            T.eq(rows[3]:IsShown(),false)
            rows[2]:Click()
            T.eq(selected,4)
            T.ok(rows[2].chosen and rows[2]:IsSelected())
            local highlight=list:GetSelectedHighlight()
            T.ok(highlight:IsShown())
            T.eq(select(2,highlight:GetPoint()),rows[2])
            list:ResetList()
            list:RefreshListDisplay()
            T.eq(highlight:IsShown(),false)
            T.eq(last,3)
            list:SetSelectedListIndex(1,true)
            T.eq(selected,4)
            T.eq(list:GetSelectedListIndex(),1)
            local n=0
            for b in list:EnumerateElementFrames() do n=n+1; T.eq(b,rows[n]) end
            T.eq(n,3)
            count=0
            list:RefreshListDisplay()
            T.eq(last,0)
            T.eq(rows[1]:IsShown(),false)
        end)
        test("stat row gaps: forever skills row rank, selection and collapse",function()
            local _,_,st=alertClient()
            st.character.state().skills={{name="Professions",header=true},{id=5,name="Cooking",rank=60,max=100,modifier=4}}
            st.fireEvent=function() end
            local row=CreateFrame("Button",nil,UIParent,"SkillsEntryTemplate")
            local data=C_SkillInfo.GetSkillLineInfo(2)
            data.skillIndex=2
            row:Initialize(data)
            local bar=row.Content.SkillsBar
            T.eq(bar.fillPercent,.6)
            T.eq(bar.Text:GetText(),"60 |cnPURE_GREEN_COLOR:(+4)|r / 100")
            T.eq(bar.Fill:GetAtlas(),"common-stat-bar-blue")
            row:OnClick()
            T.ok(row:IsSelected())
            row:RefreshHighlightVisuals()
            T.eq(row.Content.BackgroundHighlight:GetAlpha(),.2)
            data.rank,data.maxRank,data.modifier=0,0,0
            row:Initialize(data)
            T.eq(bar.fillPercent,0)
            T.eq(bar.Text:GetText(),"0 / 0")
            local h=CreateFrame("Button",nil,UIParent,"SkillsHeaderTemplate")
            local title=C_SkillInfo.GetSkillLineInfo(1)
            title.skillIndex=1
            h:Initialize(title)
            T.eq(h.StateIcon:GetAtlas(),"common-button-list-minus")
            h:OnClick()
            T.eq(C_SkillInfo.GetNumSkillLines(),1)
            local sub=CreateFrame("Button",nil,UIParent,"SkillsSubHeaderTemplate")
            title.isCollapsed=true
            sub:Initialize(title)
            T.eq(sub.ToggleCollapseButton:GetNormalTexture():GetAtlas(),"campaign_headericon_closed")
            sub.ToggleCollapseButton:OnClick()
            T.eq(C_SkillInfo.GetNumSkillLines(),2)
            T.eq(C_SkillInfo.GetSelectedSkill(),2)
        end)
        test("stat row gaps: forever statistics headers and subheaders preserve tree state",function()
            alertClient()
            local tree=CreateTreeDataProvider()
            local root=tree:Insert({name="Quests"})
            local child=root:Insert({name="Zones"})
            local node=child:Insert({name="Completed",value="13"})
            local h=CreateFrame("Button",nil,UIParent,"StatisticsHeaderTemplate")
            h:Initialize(root)
            T.eq(h.Name:GetText(),"Quests")
            T.eq(h.StateIcon:GetAtlas(),"common-button-list-minus")
            local sub=CreateFrame("Button",nil,UIParent,"StatisticsSubHeaderTemplate")
            sub:Initialize(child)
            T.eq(sub.Content.Value:GetText(),"")
            sub:OnClick()
            T.ok(child:IsCollapsed())
            T.eq(sub.ToggleCollapseButton:GetNormalTexture():GetAtlas(),"campaign_headericon_closed")
            h:OnClick()
            T.eq(h.StateIcon:GetAtlas(),"common-button-list-plus")
            h:OnClick()
            T.ok(child:IsCollapsed())
            sub.ToggleCollapseButton:OnClick()
            T.eq(child:IsCollapsed(),false)
            local row=CreateFrame("Button",nil,UIParent,"StatisticsEntryTemplate")
            row:Initialize(node)
            T.eq(row.Content.Value:GetText(),"13")
            node:GetData().value=nil
            row:Initialize(node)
            T.eq(row.Content.Value:GetText(),"--")
            function row.Content.Name:IsTruncated() return true end
            row:OnEnter()
            T.ok(GameTooltip:IsOwned(row) and GameTooltip:IsShown())
            row:OnLeave()
            T.eq(GameTooltip:IsShown(),false)
        end)
        test("stat row gaps: forever sparse statistics data preserves root order and filters hidden quantities",function()
            alertClient()
            H.stub(_G,"GetStatisticsCategoryList",function() return {[6]=2,[1]=7,[4]=3,[5]=7,[8]=6} end)
            H.stub(_G,"GetCategoryInfo",function(id) return "Cat"..id,({[7]=-1,[2]=-1,[3]=7,[6]=42})[id] end)
            H.stub(_G,"GetCategoryNumAchievements",function(id) return id==3 and 3 or 0 end)
            H.stub(_G,"GetStatistic",function(_,i) return i==1 and "0" or 7,i==2,100+i end)
            H.stub(_G,"GetAchievementInfo",function(id) return id,"Name"..id end)
            local f=Mixin(CreateFrame("Frame",nil,UIParent),StatisticsFrameMixin)
            f.ScrollBox=CreateFrame("Frame",nil,f,"WowScrollBoxList")
            f.ScrollBar=CreateFrame("EventFrame",nil,f,"MinimalScrollBar")
            f:OnLoad()
            f:OnShow()
            T.ok(f:IsEventRegistered("CRITERIA_UPDATE"))
            T.eq(#f.categoryEntries,3)
            T.eq(f.categoryEntries[2].parentCategoryID,7)
            local roots=f.ScrollBox:GetDataProvider():GetRootNode():GetNodes()
            T.eq(roots[2]:GetData().categoryID,2)
            local rows=roots[1]:GetNodes()[1]:GetNodes()
            T.eq(#rows,2)
            T.eq(rows[1]:GetData().value,"--")
            T.eq(rows[2]:GetData().name,"Name103")
            T.eq(rows[2]:GetData().value,"7")
            f:OnHide()
            T.eq(f:IsEventRegistered("CRITERIA_UPDATE"),false)
        end)
    end
    test("paper doll gaps: "..client.." level labels and armor percentage use the active character",function()
        local from,_,st = alertClient()
        local profile = st.character.state()
        local level = UnitLevel("player")
        local name,class = UnitClass("player")
        profile.stats.armorConstants={[level]=750}
        T.eq(PaperDollFrame_GetArmorReduction(250,level),25)
        T.eq(PaperDollFrame_GetArmorReduction(7500,level),75)
        PaperDollFrame_SetLevel()
        if client=="era" then
            T.eq(CharacterLevelText:GetText(),PLAYER_LEVEL:format(level,UnitRace("player"),name))
            T.eq(PaperDoll_IsEquippedSlot("19"),true)
            T.eq(PaperDoll_IsEquippedSlot("20"),false)
        else
            T.eq(CharacterLevelText:GetText(),PLAYER_LEVEL_NO_SPEC:format(level,RAID_CLASS_COLORS[class].colorStr,name))
            H.stub(C_PaperDollInfo,"GetArmorEffectivenessAgainstTarget",function() return .5 end)
            T.eq(PaperDollFrame_GetArmorReductionAgainstTarget(100),50)
        end
        T.eq(from.PaperDollFrame_SetLevel,H.uiSourceDir(client) and "blizzard-ui" or "fake_paperdoll.lua")
    end)
    if client=="era" then
        test("paper doll gaps: era weapon damage handles precise bonuses, both hands and stalled swings",function()
            local _,_,st = alertClient()
            local stats=st.character.state().stats
            stats.damage={24,32,16,20,3,-1,2}
            stats.attackSpeed={2,1}
            PaperDollFrame_SetDamage()
            T.eq(CharacterDamageFrameStatText:GetText(),"|cff20ff2024 - 32|r")
            T.eq(CharacterDamageFrame.damage,"10 - 14|cff20ff20 +3|r|cffff2020 -1|r|cff20ff20 x200%|r")
            T.eq(CharacterDamageFrame.offhandDamage,"6 - 8|cff20ff20 +3|r|cffff2020 -1|r|cff20ff20 x200%|r")
            T.eq(CharacterDamageFrame.dps,14)
            T.eq(CharacterDamageFrame.offhandDps,18)
            stats.damage={99.9,110.2,0,0,0,0,1}
            stats.attackSpeed={0,0}
            PaperDollFrame_SetDamage()
            T.eq(CharacterDamageFrameStatText:GetText(),"99-111")
            T.eq(CharacterDamageFrame.dps,0)
            T.eq(CharacterDamageFrame.offhandDps,0)
        end)
        test("paper doll gaps: era queued updates refresh attributes, combat rows and resistance slots",function()
            local _,_,st = alertClient()
            local stats=st.character.state().stats
            stats.attributes={101,102,103,104,105}
            stats.damage={10,20,0,0,0,0,1}
            stats.attackSpeed={2,0}
            stats.attackPower={70,14,0}
            stats.attackBothHands={12,-2}
            stats.armorList={250,250,0,0,0}
            stats.armorConstants={[UnitLevel("player")]=750}
            local f=CreateFrame("Frame")
            PaperDollFrame_OnLoad(f)
            T.eq(f:IsEventRegistered("UNIT_STATS"),true)
            PaperDollFrame_OnEvent(f,"UNIT_STATS","target")
            T.eq(f:GetScript("OnUpdate"),nil)
            PaperDollFrame_OnEvent(f,"UNIT_STATS","player")
            T.eq(type(f:GetScript("OnUpdate")),"function")
            f:GetScript("OnUpdate")(f)
            T.eq(f:GetScript("OnUpdate"),nil)
            T.eq(tonumber(CharacterStatFrame1StatText:GetText()),101)
            T.eq(tonumber(CharacterArmorFrameStatText:GetText()),250)
            T.eq(CharacterDamageFrame.dps,7.5)
            T.eq(CharacterAttackFrameStatText:GetText(),RED_FONT_COLOR_CODE.."10|r")
            T.eq(CharacterAttackPowerFrameStatText:GetText(),GREEN_FONT_COLOR_CODE.."84|r")
            T.eq(CharacterRangedDamageFrameStatText:GetText(),NOT_APPLICABLE)
            T.eq(MagicResFrame1:GetID(),6)
            T.eq(tonumber(MagicResText1:GetText()),0)
        end)
        test("paper doll gaps: era inventory refresh resets removed items, tint and cooldown",function()
            alertClient()
            local slot=CreateFrame("Button","DollFixtureSlot",UIParent)
            slot:SetID(18)
            slot.backgroundTextureName="empty"
            local cd=CreateFrame("Cooldown","DollFixtureSlotCooldown",slot)
            local texture,count,tint,locked,icon
            H.stub(_G,"SetItemButtonTexture",function(_,value) texture=value end)
            H.stub(_G,"SetItemButtonCount",function(_,value) count=value end)
            H.stub(_G,"SetItemButtonTextureVertexColor",function(_,r,g,b) tint={r,g,b} end)
            H.stub(_G,"SetItemButtonNormalTextureVertexColor",function() end)
            H.stub(_G,"SetItemButtonDesaturated",function(_,value) locked=value end)
            H.stub(_G,"GetInventoryItemTexture",function() return icon end)
            H.stub(_G,"GetInventoryItemCount",function() return 3 end)
            H.stub(_G,"GetInventoryItemBroken",function() return true end)
            H.stub(_G,"IsInventoryItemLocked",function() return icon~=nil end)
            H.stub(_G,"GetInventoryItemCooldown",function() return 1,10,1 end)
            icon=99
            PaperDollItemSlotButton_Update(slot)
            T.same({texture,count,tint,locked,slot.hasItem},{99,3,{.9,0,0},true,1})
            icon=nil
            PaperDollItemSlotButton_Update(slot)
            T.same({texture,count,tint,locked,slot.hasItem},{"empty",0,{1,1,1},false})
            T.eq(cd:IsShown(),false)
        end)
    else
        test("paper doll gaps: forever pet scaling distinguishes class and unsupported bonuses",function()
            alertClient()
            H.stub(_G,"UnitClass",function() return "Hunter","HUNTER" end)
            T.eq(ComputePetBonus("PET_BONUS_RAP_TO_AP",100),22)
            T.eq(ComputePetBonus("MISSING",100),0)
            H.stub(_G,"UnitClass",function() return "Warlock","WARLOCK" end)
            T.eq(ComputePetBonus("PET_BONUS_STAM",100),WARLOCK_PET_BONUS.PET_BONUS_STAM*100)
            H.stub(_G,"UnitClass",function() return "Warrior","WARRIOR" end)
            T.eq(ComputePetBonus("PET_BONUS_STAM",100),0)
        end)
        test("paper doll gaps: forever primary stats format labels, modifiers and tooltips",function()
            alertClient()
            local f=CreateFrame("Frame")
            f.Value,f.Label=f:CreateFontString(nil, nil, "GameFontNormal"),f:CreateFontString(nil, nil, "GameFontNormal")
            H.stub(_G,"UnitStat",function() return 105,105,10,-5 end)
            H.stub(_G,"GetAttackPowerForStat",function() return 30 end)
            H.stub(_G,"GetPVPGearStatRules",function() return false end)
            T.eq(PaperDollFrame_SetStat(f,"player",1),105)
            T.eq(f.numericValue,105)
            T.eq(f.Label:GetText(),STAT_FORMAT:format(SPELL_STAT1_NAME))
            T.eq(f.Value:GetText(),RED_FONT_COLOR_CODE.."105|r")
            T.ok(f.tooltip:find("(100",1,true))
            T.ok(f.tooltip2:find("30",1,true))
            PaperDollFrame_SetLabelAndText(f,"Hit","unused",true,18.51)
            T.eq(f.Value:GetText(),"19%")
            T.eq(PaperDollFrame_FormatBonusValue("8",1),GREEN_FONT_COLOR:WrapTextInColorCode("8"))
            T.eq(PaperDollFrame_SetHealth(f,"player"),UnitHealthMax("player"))
            T.eq(PaperDollFrame_SetPower(f,"player"),UnitPowerMax("player"))
        end)
        test("paper doll gaps: forever sidebar switches pet and player and refreshes both panes",function()
            alertClient()
            local log={}
            H.stub(_G,"HasPetUI",function() return true end)
            H.stub(_G,"GetPetExperience",function() return 2,0 end)
            H.stub(_G,"UnitExists",function() return true end)
            H.stub(_G,"UnitCreatureFamily",function() return "Cat" end)
            H.stub(C_PetInfo,"GetPetLoyalty",function() return "Happy" end)
            H.stub(_G,"PaperDollFrame_SetPet",function() log.pet=true end)
            H.stub(_G,"PaperDollFrame_SetPlayer",function() log.player=true end)
            PaperDollFrame_ShowSidebar(CharacterStatsPanePetScrollBox)
            T.eq(PaperDollItemsFrame:IsShown(),false)
            T.eq(PaperDollPetLevelInfo:IsShown(),true)
            T.eq(PetPaperDollFrameExpBar:IsShown(),false)
            T.ok(PetCharacterLevelText:GetText():find("Happy",1,true))
            PaperDollFrame_ShowSidebar(CharacterStatsPaneScrollBox)
            T.eq(PaperDollItemsFrame:IsShown(),true)
            T.eq(PaperDollPetLevelInfo:IsShown(),false)
            T.eq(log.pet and log.player,true)
            H.stub(_G,"HasPetUI",function() return false end)
            PaperDollFrame_UpdateStats()
            local pane=CharacterStatsPaneScrollBox
            T.eq(pane:GetUnit(),"player")
            T.eq(pane.elementData[5].name,"STRENGTH")
            T.eq(pane.ScrollBox:GetDataProvider():GetSize(),#pane.elementData)
            H.stub(_G,"HasPetUI",function() return true end)
            H.stub(CharacterStatsPaneScrollBox,"UpdateStats",function() log.stats=true end)
            H.stub(CharacterStatsPanePetScrollBox,"UpdateStats",function() log.petStats=true end)
            PaperDollFrame_UpdateStats()
            T.eq(log.stats and log.petStats,true)
        end)
    end

    local function unitFrameFixture()
        local from=alertClient()
        local f=CreateFrame("Button")
        local function bar()
            local b=CreateFrame("StatusBar",nil,f,"TextStatusBar")
            b.unitFrame=f
            b:SetStatusBarTexture(123)
            return b
        end
        f.healthbar,f.manabar=bar(),bar()
        return f,f.healthbar,f.manabar,from
    end
    test("unit frame gaps: "..client.." health and power register on events or frequent updates",function()
        local f,h,m,from=unitFrameFixture()
        local ht,mt=h:CreateFontString(),m:CreateFontString()
        UnitFrameHealthBar_Initialize("player",h,ht,false)
        UnitFrameManaBar_Initialize("player",m,mt,false)
        T.eq(h.unit,"player")
        T.eq(h.TextString==ht,true)
        T.eq(m.TextString==mt,true)
        T.eq(m.texture==m:GetStatusBarTexture(),true)
        T.eq(h:IsEventRegistered("UNIT_HEALTH"),true)
        T.eq(h:IsEventRegistered("UNIT_MAXHEALTH"),true)
        T.eq(m:IsEventRegistered("UNIT_POWER_UPDATE"),true)
        T.eq(m:IsEventRegistered("UNIT_MAXPOWER"),true)
        T.eq(m:IsEventRegistered("UNIT_DISPLAYPOWER"),true)
        T.eq(m:IsEventRegistered("PLAYER_DEAD"),true)
        T.eq(m:IsEventRegistered("PLAYER_GAINS_VEHICLE_DATA"),client=="forever")
        UnitFrameHealthBar_Initialize("player",h,ht,true)
        UnitFrameManaBar_Initialize("player",m,mt,true)
        T.eq(h:IsEventRegistered("UNIT_HEALTH"),client=="era")
        for _,b in ipairs({h,m}) do
            T.eq(b:IsEventRegistered("VARIABLES_LOADED"),true)
            b:GetScript("OnEvent")(b,"VARIABLES_LOADED")
            T.eq(b:IsEventRegistered("VARIABLES_LOADED"),false)
            T.eq(type(b:GetScript("OnUpdate")),"function")
        end
        T.eq(h:IsEventRegistered("UNIT_HEALTH"),false)
        T.eq(m:IsEventRegistered("UNIT_POWER_UPDATE"),false)
        T.eq(from.UnitFrameHealthBar_Initialize,H.uiSourceDir(client) and "blizzard-ui" or "fake_compact.lua")
    end)
    test("unit frame gaps: "..client.." unit swap updates bindings and refreshes player values",function()
        local f,h,m=unitFrameFixture()
        f.unit="target"
        UnitFrameHealthBar_Initialize("target",h,h:CreateFontString(),false)
        UnitFrameManaBar_Initialize("target",m,m:CreateFontString(),false)
        local loss
        f.PlayerFrameHealthBarAnimatedLoss={SetUnitHealthBar=function(_,unit,bar) if bar==h then loss=unit end end}
        UnitFrame_SetUnit(f,"player",h,m)
        T.same({f.unit,h.unit,m.unit,f:GetAttribute("unit"),loss},{"player","player","player","player","player"})
        T.eq(h.currValue,UnitHealth("player"))
        T.eq(m.powerType,UnitPowerType("player"))
        T.eq(m:GetValue(),UnitPower("player",m.powerType))
        T.same({h:GetMinMaxValues()},{0,UnitHealthMax("player")})
        f.predictedPowerCost=2
        m.forceUpdate=true
        UnitFrameManaBar_OnUpdate(m)
        T.eq(m.currValue,UnitPower("player",m.powerType)-2)
        T.eq(m.forceUpdate,nil)
        h.currValue=-1
        UnitFrameHealthBar_OnUpdate(h)
        T.eq(h.currValue,UnitHealth("player"))
        h.lockValues=true
        h.currValue=-1
        UnitFrameHealthBar_OnUpdate(h)
        T.eq(h.currValue,-1)
        if client=="forever" then
            T.eq(type(f.replacePortraitSettingChangedHandlers),"table")
            f.unit=nil
            UnitFrame_UpdateReplacePortraitSettingRegistration(f)
            T.eq(f.replacePortraitSettingChangedHandlers,nil)
        end
    end)
    test("unit frame gaps: "..client.." threat wrapper preserves previous handler and filters feedback",function()
        local f=unitFrameFixture()
        local calls={}
        f:SetScript("OnEvent",function(_,event) calls[#calls+1]=event end)
        f.threatIndicator=f:CreateTexture()
        f.threatNumericIndicator=CreateFrame("Frame",nil,f)
        local n=f.threatNumericIndicator
        n.bg,n.text=n:CreateTexture(),n:CreateFontString(nil, nil, "GameFontNormal")
        UnitFrameThreatIndicator_Initialize("target",f,"player")
        UnitFrameThreatIndicator_Initialize("target",f,"player")
        T.eq(f:IsEventRegistered("UNIT_THREAT_SITUATION_UPDATE"),true)
        T.eq(f.threatIndicator.unit,"target")
        T.eq(f.threatIndicator.feedbackUnit,"player")
        H.stub(_G,"UnitThreatSituation",function() return 3 end)
        H.stub(_G,"UnitIsDead",function() return false end)
        H.stub(_G,"IsThreatWarningEnabled",function() return true end)
        H.stub(_G,"UnitDetailedThreatSituation",function() return true,3,100,115 end)
        H.stub(_G,"UnitThreatPercentageOfLead",function() return 1200 end)
        H.stub(_G,"UnitClassification",function() return "normal" end)
        SetCVar("threatShowNumeric",1)
        T.eq(ShowNumericThreat(),true)
        f.threatIndicator:Hide()
        local event=f:GetScript("OnEvent")
        event(f,"TEST")
        event(f,"UNIT_THREAT_SITUATION_UPDATE","focus")
        T.eq(f.threatIndicator:IsShown(),false)
        event(f,"UNIT_THREAT_SITUATION_UPDATE","player")
        T.eq(f.threatIndicator:IsShown(),true)
        T.eq(n.text:GetText(),client=="era" and "999%" or "1200%")
        T.same(calls,{"TEST","UNIT_THREAT_SITUATION_UPDATE","UNIT_THREAT_SITUATION_UPDATE"})
        H.stub(_G,"IsThreatWarningEnabled",function() return false end)
        event(f,"UNIT_THREAT_SITUATION_UPDATE","player")
        T.eq(n:IsShown(),false)
        T.eq(f.threatIndicator:IsShown(),false)
    end)
    test("unit frame gaps: "..client.." power color, override reset and tooltip leave",function()
        local f,h,m=unitFrameFixture()
        m.unit="player"
        m:SetBarText(m:CreateFontString())
        local kind,token=UnitPowerType("player")
        UnitFrameManaBar_UpdateType(m)
        T.eq(m.powerType,kind)
        T.eq(m.powerToken,token)
        T.eq(m:GetStatusBarColor(),PowerBarColor[token].r)
        T.eq(select(2,m:GetStatusBarColor()),PowerBarColor[token].g)
        if client=="era" then
            T.eq(m.prefix,_G[token])
            m.lockColor=true
            m:SetStatusBarColor(.7,.8,.9)
            UnitFrameManaBar_UpdateType(m)
            T.ok(math.abs(m:GetStatusBarColor()-.7)<.01)
        else
            f.frameType="Player"
            f.state="player"
            f.activeAlternatePowerBar=true
            m.powerType=nil
            f.predictedPowerCost=50
            local texture
            m.SetStatusBarTexture=function(_,path) texture=path end
            UnitFrameManaBar_SetOverrideInfo(m,{atlasElementName="Energy",hasClassResourceVariant=true})
            T.eq(texture,"UI-HUD-UnitFrame-Player-PortraitOff-ClassResource-Bar-Energy")
            T.eq(f.predictedPowerCost,0)
        end
        local action
        H.stub(GameTooltip,"Hide",function() action="hide" end)
        H.stub(GameTooltip,"FadeOut",function() action="fade" end)
        SetCVar("showNewbieTips",1)
        f.UpdateTooltip=function() end
        UnitFrame_OnLeave(f)
        T.eq(f.UpdateTooltip,nil)
        T.eq(action,client=="era" and "hide" or "fade")
    end)
    test("unit frame gaps: "..client.." full initialization connects bars and status value changes",function()
        local f,h,m=unitFrameFixture()
        local name=f:CreateFontString(nil, nil, "GameFontNormal")
        if client=="era" then UnitFrame_Initialize(f,"player",name,nil,h,h:CreateFontString(),m,m:CreateFontString())
        else UnitFrame_Initialize(f,"player",name,nil,nil,h,h:CreateFontString(),m,m:CreateFontString()) end
        T.eq(f.unit,"player")
        local expected=client=="era" and GetUnitName("player") or NameUtil.FormatUnitNameForDisplay("player")
        T.eq(name:GetText(),expected)
        T.eq(h.capNumericDisplay,true)
        T.eq(m.capNumericDisplay,true)
        T.eq(h.frequentUpdates,true)
        T.eq(m.frequentUpdates,true)
        T.eq(f:IsEventRegistered("UNIT_NAME_UPDATE"),true)
        name:SetText("Old")
        UnitFrame_OnEvent(f,"UNIT_NAME_UPDATE","target")
        T.eq(name:GetText(),"Old")
        UnitFrame_OnEvent(f,"UNIT_NAME_UPDATE","player")
        T.eq(name:GetText(),expected)
        h:SetMinMaxValues(0,100)
        local changed
        h.OnStatusBarValueChanged=function(_,value) changed=value end
        UnitFrameHealthBar_OnValueChanged(h,25)
        T.eq(changed,25)
        T.eq(h:GetStatusBarColor(),0)
        HealthBar_OnValueChanged(h,25,true)
        T.eq(h:GetStatusBarColor(),1)
    end)

    test("timer tracker gaps: "..client.." countdown updates, protects final digits and reuses freed slots",function()
        local from = alertClient()
        local tracker = TimerTracker
        local kind = Enum.StartTimerType
        TimerTracker_OnLoad(tracker)
        T.eq(tracker:IsEventRegistered("START_TIMER"),true)
        TimerTracker_OnEvent(tracker,"START_TIMER",kind.PvPBeginTimer,62,90)
        local f = tracker.timerList[1]
        T.eq(f.type,kind.PvPBeginTimer)
        T.eq(f.endTime,GetTime()+62)
        T.same({f.bar:GetMinMaxValues()},{0,90})
        T.eq(select(5,f:GetPoint()),-155)
        f:GetScript("OnUpdate")(f,.1)
        T.eq(f.bar.timeText:GetText(),"1:02")
        T.eq(f.barShowing,true)
        TimerTracker_StartTimerOfType(tracker,kind.PvPBeginTimer,25,30)
        T.eq(f.time,25)
        T.same({f.bar:GetMinMaxValues()},{0,90})
        f.startNumbers:Play()
        TimerTracker_StartTimerOfType(tracker,kind.PvPBeginTimer,12,30)
        T.eq(f.time,25)
        T.eq(#tracker.timerList,1)
        TimerTracker_OnEvent(tracker,"START_TIMER",kind.ChallengeModeCountdown,5,5)
        local second=tracker.timerList[2]
        T.eq(select(5,second:GetPoint()),-179)
        T.eq(second.GoTexture:GetTexture(),"Interface\\Timer\\Challenges-Logo")
        TimerTracker_OnEvent(tracker,"PLAYER_ENTERING_WORLD")
        T.eq(f.isFree,true)
        T.eq(f:GetScript("OnUpdate"),nil)
        T.eq(f.startNumbers:IsPlaying(),false)
        T.eq(second.isFree,false)
        TimerTracker_OnEvent(tracker,"STOP_TIMER_OF_TYPE",kind.ChallengeModeCountdown)
        T.eq(second:IsShown(),false)
        TimerTracker_OnEvent(tracker,"START_TIMER",kind.ChallengeModeCountdown,4,4)
        T.eq(f.type,kind.ChallengeModeCountdown)
        T.eq(#tracker.timerList,2)
        T.eq(from.TimerTracker_StartTimerOfType,H.uiSourceDir(client) and "blizzard-ui" or "fake_alerts.lua")
    end)
    test("timer tracker gaps: "..client.." player restart, center display, cancellation and expiration",function()
        alertClient()
        local tracker = TimerTracker
        TimerTracker_OnLoad(tracker)
        TimerTracker_OnEvent(tracker,"START_PLAYER_COUNTDOWN","id",21,21,false,"Example")
        local f=tracker.timerList[1]
        T.eq(f.type,Enum.StartTimerType.PlayerCountdown)
        T.eq(f.digit1.width,128)
        f:GetScript("OnUpdate")(f,.1)
        T.eq(f.startNumbers:IsPlaying(),true)
        T.eq(f.anchorCenter,false)
        StartTimer_SetTexNumbers(f,f.digit1,f.digit2)
        T.eq(f.digit1.hw,14)
        T.eq(f.digit2.hw,33)
        TimerTracker_OnEvent(tracker,"START_PLAYER_COUNTDOWN","id",2,2,false,"Example")
        T.eq(#tracker.timerList,1)
        T.eq(f.time,2)
        f:GetScript("OnUpdate")(f,.1)
        T.eq(f.anchorCenter,true)
        T.eq(f.digit1.width,256)
        StartTimer_NumberAnimOnFinished(f)
        T.eq(f.time,1)
        StartTimer_NumberAnimOnFinished(f)
        T.eq(f.isFree,true)
        T.eq(f.GoTextureAnim:IsPlaying(),true)
        TimerTracker_OnEvent(tracker,"CANCEL_PLAYER_COUNTDOWN","id",false,"Example")
        T.eq(f.time,0)
        StartTimer_OnShow(f)
        T.eq(f.isFree,true)
        T.eq(f:IsShown(),false)
        TimerTracker_OnEvent(tracker,"START_PLAYER_COUNTDOWN","id",70,90,false,"Example")
        StartTimer_BarOnlyOnUpdate(f,1)
        T.eq(f.bar.timeText:GetText(),"1:10")
        f.endTime=GetTime()-1
        StartTimer_BarOnlyOnUpdate(f,1)
        T.eq(f.isFree,true)
        T.eq(f:IsShown(),false)
    end)
    if H.uiSourceDir(client) then
        test("display source: "..client.." detailed performance tooltip follows client override",function()
            local from=alertClient()
            T.eq(from.MainMenuBarPerformanceBarFrame_UseDetailedTooltip,"blizzard-ui")
            local setting="1"
            H.stub(_G,"GetCVar",function(name)
                T.eq(name,"showNewbieTips")
                return setting
            end)
            T.eq(MainMenuBarPerformanceBarFrame_UseDetailedTooltip(),client=="era")
            setting="0"
            T.eq(MainMenuBarPerformanceBarFrame_UseDetailedTooltip(),false)
        end)
        if client=="forever" then
            test("display source: Escape uses priority and stops at the first claim",function()
                local from=alertClient()
                T.eq(from.RegisterGameMenuEscHandler,"blizzard-ui")
                T.eq(from.ToggleGameMenu,"blizzard-ui")
                local calls={}
                local function register(priority,n,claim)
                    RegisterGameMenuEscHandler(priority,function()
                        calls[#calls+1]=n
                        return claim
                    end)
                end
                register(GameMenuEscPriority.World,3,true)
                register(GameMenuEscPriority.Dialog,1,false)
                register(GameMenuEscPriority.Menu,2,true)
                ToggleGameMenu()
                T.same(calls,{1,2})
            end)
            test("display source: stacked UI modes combine filters and clear on last exit",function()
                local from=alertClient()
                T.eq(from["UIModeUtil.SetModeActive"],"blizzard-ui")
                T.eq(from["UIModeManagerMixin.ResolveVisibility"],"blizzard-ui")
                UIModeUtil.RegisterMode("first",{rolesetAllowlist={"buffs","minimap"}})
                UIModeUtil.RegisterMode("second",{rolesetAllowlist={"buffs","widgets"},rolesetBlocklist={"pvp"}})
                UIModeUtil.SetModeActive("first",true)
                UIModeUtil.SetModeActive("second",true)
                UIModeUtil.SetModeActive("second",true)
                T.same(C_Roleset.GetActiveAllowedRolesets(),{"buffs"})
                T.same(C_Roleset.GetActiveBlockedRolesets(),{"pvp"})
                UIModeUtil.SetModeActive("second",false)
                T.eq(UIModeUtil.IsModeActive("second"),false)
                T.eq(#C_Roleset.GetActiveAllowedRolesets(),2)
                T.same(C_Roleset.GetActiveBlockedRolesets(),{})
                UIModeUtil.SetModeActive("first",false)
                T.same(C_Roleset.GetActiveAllowedRolesets(),{})
            end)
            test("display source: quest splash uses faction, log and visibility flag",function()
                local from,_,st=alertClient()
                T.eq(from["SplashRightFeatureFrameMixin.Setup"],"blizzard-ui")
                st.character.set({player={faction="Horde"},quests={{id=42,title="Scout"}}})
                local parent=CreateFrame("Frame")
                parent.BottomCloseButton=CreateFrame("Button",nil,parent)
                local f=Mixin(CreateFrame("Frame",nil,parent),SplashRightFeatureFrameMixin)
                f.StartQuestButton=CreateFrame("Button",nil,f)
                f.Title,f.Description=f:CreateFontString(nil, nil, "GameFontNormal"),f:CreateFontString(nil, nil, "GameFontNormal")
                local info={hordeQuestID=42,allianceQuestID=43,shouldShowQuest=true,
                    rightFeatureTitle="Scout",rightFeatureDesc="Quest",rightFeatureDescSubText="Details"}
                f:Setup(info)
                T.eq(f.questID,42)
                T.eq(f.StartQuestButton:IsShown(),true)
                T.eq(parent.BottomCloseButton:IsShown(),false)
                T.eq(f.Description:GetWidth(),300)
                info.shouldShowQuest=false
                info.rightFeatureDescSubText=nil
                f:Setup(info)
                T.eq(f.StartQuestButton:IsShown(),false)
                info.shouldShowQuest=true
                st.character.set({player={faction="Alliance"}})
                f:Setup(info)
                T.eq(f.questID,43)
                T.eq(f.StartQuestButton:IsShown(),false)
                T.eq(parent.BottomCloseButton:IsShown(),true)
                T.eq(f.Description:GetWidth(),228)
                -- With a sub text the stock code anchors Title and Description to each other, and SetPoint refuses the cycle
                -- (the client's answer for this path is not measured).
                info.rightFeatureDescSubText="Details"
                T.raises(function() f:Setup(info) end,"client callback failed")
                T.eq(f.Description:GetText(),"Details")
            end)
            test("display source: framerate updates at quarter second intervals",function()
                local from=alertClient()
                T.eq(from["FramerateFrameMixin.OnUpdate"],"blizzard-ui")
                local f=Mixin(CreateFrame("Frame"),FramerateFrameMixin)
                f.FramerateText=f:CreateFontString(nil, nil, "GameFontNormal")
                local calls=0
                function f:Layout() calls=calls+1 end
                H.stub(_G,"GetFramerate",function() return 42.125 end)
                H.stub(_G,"IsCpuBound",function() return nil end)
                f:OnShow()
                f:OnUpdate(.1)
                T.eq(f.FramerateText:GetText(),"42.1")
                f:OnUpdate(.125)
                T.eq(calls,1)
                f:OnUpdate(.125)
                T.eq(calls,2)
            end)
        end
        test("notification source: "..client.." separate pools release and reanchor",function()
            local from=alertClient()
            T.eq(from["NotificationUtil.AcquireNotification"],"blizzard-ui")
            T.eq(from.NotificationUtil_AcquireLargeNotification,"blizzard-ui")
            local a,b=CreateFrame("Frame"),CreateFrame("Frame")
            local small=NotificationUtil.AcquireNotification("LEFT",a,"RIGHT",1,2)
            local large=NotificationUtil_AcquireLargeNotification("TOP",a,"BOTTOM",3,4)
            T.eq(small:GetWidth(),25)
            T.eq(large:GetWidth(),30)
            T.eq(large:GetParent(),a)
            NotificationUtil_ReleaseNotification(large)
            T.eq(large:IsShown(),false)
            T.ok(small:IsShown())
            local reused=NotificationUtil.AcquireLargeNotification("BOTTOM",b,"TOP",5,6)
            T.eq(reused,large)
            T.eq(reused:GetParent(),b)
            T.eq(reused:GetNumPoints(),1)
            T.eq(reused:GetPoint(),"BOTTOM")
            NotificationUtil.ReleaseNotification(small)
            NotificationUtil.ReleaseNotification(reused)
        end)
        test("display source: "..client.." extra button changes the close button anchor",function()
            local from=alertClient()
            T.eq(from["WidgetCenterDisplayFrameMixin.SetupButtons"],"blizzard-ui")
            local f=Mixin(CreateFrame("Frame"),WidgetCenterDisplayFrameMixin)
            f.ExtraButton=CreateFrame("Button",nil,f)
            f.CloseButton=CreateFrame("Button",nil,f)
            f:SetupButtons({extraButtonText="Details",closeButtonText="Done"})
            T.eq(f.CloseButton:GetText(),"Done")
            T.eq(f.ExtraButton:GetText(),"Details")
            T.eq(f.CloseButton:GetPoint(),"LEFT")
            T.eq(select(2,f.CloseButton:GetPoint()),f.ExtraButton)
            f:SetupButtons({})
            T.eq(f.ExtraButton:IsShown(),false)
            T.eq(f.CloseButton:GetPoint(),"BOTTOM")
            T.eq(f.CloseButton:GetNumPoints(),1)
            T.eq(f.CloseButton:GetText(),CLOSE)
        end)
        test("generic widget display: "..client.." native button handlers acknowledge and close",function()
            local from, _, st = alertClient()
            T.eq(from["UIWidgetCenterDisplayFrameExtraButtonMixin.OnClick"], "blizzard-ui")
            T.eq(from["UIWidgetCenterDisplayFrameButtonMixin.OnClick"], "blizzard-ui")
            local f = CreateFrame("Frame")
            local extra = Mixin(CreateFrame("Button", nil, f), UIWidgetCenterDisplayFrameExtraButtonMixin)
            local close = Mixin(CreateFrame("Button", nil, f), UIWidgetCenterDisplayFrameButtonMixin)
            st.capi.set({ genericWidgetDisplay = { frameWidth = 500, frameHeight = 200, extraButtonText = "Details" } })
            T.ok(f:IsShown())
            extra:OnClick()
            T.ok(f:IsShown())
            T.eq(st.capi.get().genericWidgetDisplayAcknowledged, true)
            close:OnClick()
            T.eq(f:IsShown(), false)
            T.eq(st.capi.get().genericWidgetDisplay, nil)
        end)
        if client=="forever" then
            test("display source: named timer container reuses slots after stop",function()
                local from=alertClient()
                T.eq(from["MirrorTimerContainerMixin.OnEvent"],"blizzard-ui")
                local f=MirrorTimerContainer
                T.ok(f:IsEventRegistered("MIRROR_TIMER_START"))
                T.eq(#f.mirrorTimers,3)
                local event=f:GetScript("OnEvent")
                local function start(timer)
                    event(f,"MIRROR_TIMER_START",timer,5000,10000,-1,false,timer)
                    return f:GetActiveTimer(timer)
                end
                local first=start("BREATH")
                T.eq(first,f.mirrorTimers[1])
                T.eq(start("BREATH"),first)
                T.ok(first:IsShown())
                T.eq(first.Text:GetText(),"BREATH")
                event(f,"MIRROR_TIMER_PAUSE","BREATH",true)
                T.eq(first:GetScript("OnUpdate"),nil)
                T.eq(start("EXHAUSTION"),f.mirrorTimers[2])
                T.eq(start("DEATH"),f.mirrorTimers[3])
                T.eq(start("FEIGNDEATH"),nil)
                event(f,"MIRROR_TIMER_STOP","BREATH")
                T.eq(first:IsShown(),false)
                T.eq(start("FEIGNDEATH"),first)
            end)
            test("display source: breath timer pause, resume and edit preview",function()
                local from,_,st=alertClient()
                T.eq(from["MirrorTimerMixin.Setup"],"blizzard-ui")
                local f=Mixin(CreateFrame("Frame"),MirrorTimerMixin)
                f.StatusBar=CreateFrame("StatusBar",nil,f)
                f.Text=f:CreateFontString(nil, nil, "GameFontNormal")
                f:Setup("BREATH",6500,10000,true,"Air")
                T.eq(f:GetScript("OnUpdate"),nil)
                T.eq(f.Text:GetText(),"Air")
                T.same({f.StatusBar:GetMinMaxValues()},{0,10})
                T.eq(f.StatusBar:GetValue(),6.5)
                st.character.set({mirrors={{timer="BREATH",value=1200,maxvalue=10000,scale=-1,label="Air"}}})
                f:SetPaused(false)
                f:GetScript("OnUpdate")(f,.1)
                T.eq(f.StatusBar:GetValue(),1.2)
                f:Clear()
                T.eq(f:IsShown(),false)
                T.eq(f:GetScript("OnUpdate"),nil)
                f:SetIsInEditMode(true)
                T.ok(f:IsShown())
                T.eq(f:HasTimer(),nil)
            end)
        end
    end
    if client=="era" then
        test("timer tracker gaps: era mirror slots prefer existing type and reject overflow",function()
            alertClient()
            for i=1,3 do _G["MirrorTimer"..i]:Hide() end
            MirrorTimerFrame_OnLoad(MirrorTimer1)
            T.eq(MirrorTimer1:IsEventRegistered("MIRROR_TIMER_STOP"),true)
            local f=MirrorTimer_Show("BREATH",6500,10000,-1,1,"Air")
            T.eq(f==MirrorTimer1,true)
            T.eq(f.paused,1)
            T.eq(MirrorTimer1Text:GetText(),"Air")
            T.eq(MirrorTimer1StatusBar:GetValue(),6.5)
            T.same({MirrorTimer1StatusBar:GetMinMaxValues()},{0,10})
            H.stub(_G,"GetMirrorTimerProgress",function() return 1200 end)
            MirrorTimerFrame_OnUpdate(f,.1)
            T.eq(f.value,6.5)
            T.eq(MirrorTimer_Show("BREATH",3000,10000,-1,0,"Air")==f,true)
            MirrorTimerFrame_OnUpdate(f,.1)
            T.eq(f.value,1.2)
            MirrorTimer_Show("EXHAUSTION",300,1000,-1,0,"Tired")
            MirrorTimer_Show("DEATH",300,1000,-1,0,"Ghost")
            T.eq(MirrorTimer_Show("FEIGNDEATH",30,100,-1,0,"Feign"),nil)
            MirrorTimerFrame_OnEvent(f,"MIRROR_TIMER_STOP","DEATH")
            T.eq(f:IsShown(),true)
            MirrorTimerFrame_OnEvent(f,"MIRROR_TIMER_STOP","BREATH")
            T.eq(f:IsShown(),false)
            T.eq(f.timer,nil)
            T.eq(MirrorTimer_Show("FEIGNDEATH",30,100,-1,0,"Feign")==f,true)
        end)
    end

    test("loot button gaps: "..client.." disabling and re-enabling changes opacity and desaturation",function()
        local from = alertClient()
        local button = CreateFrame("Button")
        button:SetNormalTexture(123)
        GroupLootFrame_DisableLootButton(button)
        T.eq(button:IsEnabled(),false)
        T.ok(math.abs(button:GetAlpha()-.35)<1/255)
        T.eq(button:GetNormalTexture():IsDesaturated(),true)
        GroupLootFrame_EnableLootButton(button)
        T.eq(button:IsEnabled(),true)
        T.eq(button:GetAlpha(),1)
        T.eq(button:GetNormalTexture():IsDesaturated(),false)
        local provider = H.uiSourceDir(client) and "blizzard-ui" or "fake_alerts.lua"
        T.eq(from.GroupLootFrame_EnableLootButton,provider)
        T.eq(from.GroupLootFrame_DisableLootButton,provider)
    end)
    test("loot button gaps: "..client.." bonus roll prompt, specialization, restart, reward and failure",function()
        local from,sounds = alertClient()
        local f = BonusRollFrame
        local function send(event,...) BonusRollFrame_OnEvent(f,event,...) end
        f.state="prompt"
        send("BONUS_ROLL_DEACTIVATE")
        T.eq(f.PromptFrame.RollButton:IsEnabled(),false)
        send("BONUS_ROLL_ACTIVATE")
        T.eq(f.PromptFrame.RollButton:IsEnabled(),true)
        local spec,started,finished,failed=7,0,0,0
        H.stub(_G,"GetLootSpecialization",function() return spec end)
        H.stub(_G,"GetSpecializationInfoByID",function(id) return id,"Spec","",456 end)
        send("PLAYER_LOOT_SPEC_UPDATED")
        T.eq(f.SpecIcon:GetTexture(),456)
        T.eq(f.SpecRing:IsShown(),true)
        spec=0
        send("PLAYER_LOOT_SPEC_UPDATED")
        T.eq(f.SpecIcon:IsShown(),false)
        T.eq(f.SpecRing:IsShown(),false)
        H.stub(f.StartRollAnim,"Play",function() started=started+1 end)
        H.stub(f.StartRollAnim,"Finish",function() finished=finished+1 end)
        H.stub(f.FinishRollAnim,"Play",function() failed=failed+1 end)
        if client=="forever" then f.LootSpinnerBG:Hide(); f.IconBorder:Hide() end
        send("BONUS_ROLL_STARTED")
        local first=f.rollSound
        T.eq(sounds[first-1].kit,client=="era" and 31579 or SOUNDKIT.UI_BONUS_LOOT_ROLL_START)
        T.eq(sounds[first].kit,client=="era" and 31580 or SOUNDKIT.UI_BONUS_LOOT_ROLL_LOOP)
        send("BONUS_ROLL_STARTED")
        T.eq(f.state,"rolling")
        T.eq(started,2)
        T.eq(sounds[first],nil)
        T.eq(sounds[f.rollSound].kit,31580)
        T.eq(f.RollingFrame.LootSpinner:IsShown(),true)
        T.eq(f.RollingFrame.LootSpinnerFinal:IsShown(),false)
        if client=="forever" then T.eq(f.LootSpinnerBG:IsShown(),true); T.eq(f.IconBorder:IsShown(),true) end
        send("BONUS_ROLL_DEACTIVATE")
        send("BONUS_ROLL_ACTIVATE")
        T.eq(f.PromptFrame.RollButton:IsEnabled(),false)
        f.currencyID=5
        send("BONUS_ROLL_RESULT","currency","link",6,7,nil,nil,99,true,false)
        T.same({f.state,f.rewardType,f.rewardLink,f.rewardQuantity,f.rewardSpecID},{"slowing","currency","link",6,7})
        T.eq(finished,1)
        T.eq(f.currencyID,client=="era" and 5 or 99)
        if client=="forever" then T.eq(f.isSecondaryResult,true); T.eq(f.isCorrupted,false) end
        send("BONUS_ROLL_FAILED")
        T.eq(f.state,"finishing")
        T.eq(failed,1)
        T.eq(f.RollingFrame.LootSpinner:IsShown(),false)
        T.same({f.rewardType,f.rewardLink,f.rewardQuantity,f.rewardSpecID},{})
        T.eq(from.BonusRollFrame_OnEvent,H.uiSourceDir(client) and "blizzard-ui" or "fake_alerts.lua")
    end)

    test("garrison alerts: " .. client .. " building and talent reuse replace type, icon and research title", function()
        alertClient()
        local building, talent = GarrisonBuildingAlertSystem, GarrisonTalentAlertSystem
        local f = building.alertFramePool:Acquire()
        building.setUpFunction(f, "Watch", 2)
        T.eq(f.Name:GetText(), GARRISON_BUILDING_COMPLETE_TOAST:format("Watch"))
        T.eq(f.garrisonType, 2)
        building.alertFramePool:Release(f)
        local again = building.alertFramePool:Acquire()
        T.eq(again == f,true)
        GarrisonBuildingAlertFrame_SetUp(again, "Library", 3)
        T.eq(f.garrisonType, 3)
        T.eq(f.Name:GetText(), GARRISON_BUILDING_COMPLETE_TOAST:format("Library"))
        f = talent.alertFramePool:Acquire()
        talent.setUpFunction(f, 111, {icon=145, treeID=474})
        T.eq(f.Icon:GetTexture(), 145)
        T.eq(f.garrisonType, 111)
        if client == "forever" then T.eq(f.Title:GetText(), CYPHER_RESEARCH_TOAST) end
        talent.setUpFunction(f, 3, {icon=146, treeID=12})
        T.eq(f.Icon:GetTexture(), 146)
        T.eq(f.garrisonType, 3)
        if client == "forever" then
            T.eq(f.treeID,12)
            T.eq(f.Title:GetText(), GARRISON_TALENT_ORDER_ADVANCEMENT)
        end
    end)
    test("garrison alerts: " .. client .. " mission types replace encounter overlays and geometry", function()
        alertClient()
        local q = GarrisonMissionAlertSystem
        local f = q.alertFramePool:Acquire()
        local info = {name="Patrol", typeAtlas="Test", followerTypeID=1, missionID=31}
        if client == "forever" then
            local icon = {isRare=true,isElite=false,portraitFileDataID=0}
            H.stub(C_Garrison,"GetMissionEncounterIconInfo",function(id) T.eq(id,31); return icon end)
            info.followerTypeID = 123
            q.setUpFunction(f, info)
            T.eq(f.MissionType:IsShown(),false)
            T.eq(f.EncounterIcon.RareOverlay:IsShown(),true)
            T.eq(f.EncounterIcon.EliteOverlay:IsShown(),false)
            T.eq(f.EncounterIcon.Portrait:GetTexture(), "Interface\\Garrison\\Portraits\\FollowerPortrait_NoPortrait")
            icon.portraitFileDataID, icon.isElite = 302, true
            q.setUpFunction(f, info)
            T.eq(f.EncounterIcon.Portrait:GetTexture(),302)
            T.eq(f.EncounterIcon.EliteOverlay:IsShown(),true)
        end
        info.followerTypeID = 4
        q.setUpFunction(f,info)
        T.eq(f.Name:GetText(),"Patrol")
        T.eq(f.garrisonType,3)
        T.eq(f.MissionType:GetWidth(),50)
        T.eq(f.MissionType:IsShown(),true)
        if client == "forever" then T.eq(f.EncounterIcon:IsShown(),false) end
        info.followerTypeID = 1
        GarrisonMissionAlertFrame_SetUp(f,info)
        T.eq(f.MissionType:GetWidth(),64)
        T.eq(f.garrisonType,2)
        local ship = GarrisonShipMissionAlertSystem.alertFramePool:Acquire()
        info.followerTypeID = 2
        GarrisonShipMissionAlertSystem.setUpFunction(ship,info)
        T.eq(ship.garrisonType,2)
        T.eq(ship.Name:GetText(),"Patrol")
    end)
    test("garrison alerts: " .. client .. " random mission layout follows rare and item level flags", function()
        alertClient()
        local q = GarrisonRandomMissionAlertSystem
        local f = q.alertFramePool:Acquire()
        local info = {level=30,iLevel=105,isRare=true,followerTypeID=1}
        q.setUpFunction(f,info)
        T.eq(f.ItemLevel:GetText(),"(105)")
        T.eq(f.ItemLevel:IsShown(),true)
        T.eq(f.Rare:IsShown(),true)
        T.eq(select(5,f.Level:GetPoint()),-14)
        info.iLevel = 0
        q.setUpFunction(f,info)
        T.eq(f.ItemLevel:IsShown(),false)
        T.eq(select(5,f.Level:GetPoint()),-19)
        info.isRare = false
        q.setUpFunction(f,info)
        T.eq(f.Rare:IsShown(),false)
        T.eq(select(5,f.Level:GetPoint()),-28)
        info.iLevel, info.followerTypeID = 111, client == "forever" and 22 or 1
        q.setUpFunction(f,info)
        T.eq(f.ItemLevel:IsShown(),client=="era")
        T.eq(f.garrisonType,client=="forever" and 9 or 2)
    end)
    test("garrison alerts: " .. client .. " follower upgrade animation and ship portraits reset", function()
        alertClient()
        local q = GarrisonFollowerAlertSystem
        local f = q.alertFramePool:Acquire()
        local troop = {followerTypeID=4,quality=3,isTroop=true,level=17,portraitIconID=455}
        f.PortraitFrame.SetupPortrait = function(self,info) self.last = info end
        q.setUpFunction(f,17,"Scout",17,3,true,troop)
        T.eq(f.Name:GetText(),"Scout")
        T.eq(f.PortraitFrame.last==troop,true)
        T.eq(f.Title:GetText(),ORDER_HALL_TROOP_ADDED_UPGRADED_TOAST)
        T.eq(f.FollowerBG:GetAtlas(),"Garr_FollowerToast-Rare")
        T.eq(f.Arrows.Arrow5:GetAtlas(),LOOTUPGRADEFRAME_QUALITY_TEXTURES[3].arrow)
        T.eq(f.Arrows.ArrowsAnim:IsPlaying(),true)
        T.eq(f.DieIcon:IsShown(),true)
        q.setUpFunction(f,18,"Companion",10,1,false,{followerTypeID=1})
        T.eq(f.followerID,18)
        T.eq(f.Name:GetText(),"Companion")
        T.eq(f.Title:GetText(),GARRISON_FOLLOWER_ADDED_TOAST)
        T.eq(f.DieIcon:IsShown(),false)
        T.eq(f.Arrows.ArrowsAnim:IsPlaying(),false)
        T.eq(f.FollowerBG:IsShown(),false)
        q = GarrisonShipFollowerAlertSystem
        f = q.alertFramePool:Acquire()
        q.setUpFunction(f,55,"Wave","Boat","Hull",11,3,true,{})
        T.eq(f.Portrait:GetAtlas(),"Hull-List")
        T.eq(f.Class:GetText(),"Boat")
        T.eq(f.Arrows.Arrow1:GetAtlas(),LOOTUPGRADEFRAME_QUALITY_TEXTURES[2].arrow)
        T.eq(f.FollowerBG:IsShown(),false)
        if client == "forever" then
            q.setUpFunction(f,56,"New","Carrier",nil,10,1,false,{})
            T.eq(f.Portrait:GetAtlas(),nil)
        end
    end)
    test("garrison alerts: " .. client .. " guild challenges use tabard colors and replace missing designs", function()
        alertClient()
        local q = GuildChallengeAlertSystem
        local f = q.alertFramePool:Acquire()
        local data = {emblemFileID=77, emblemStyle=17, emblemColor=CreateColor(.4,.5,.6),
            borderColor=CreateColor(.3,.4,.5), backgroundColor=CreateColor(.2,.3,.4)}
        H.stub(C_GuildInfo,"GetGuildTabardInfo",function(unit) T.eq(unit,"player"); return data end)
        f.EmblemIcon:SetHeight(80)
        q.setUpFunction(f,1,2,4)
        T.eq(f.Type:GetText(),GUILD_CHALLENGE_TYPE1)
        T.eq(f.Count:GetText(),GUILD_CHALLENGE_PROGRESS_FORMAT:format(2,4))
        T.eq(f.EmblemIcon:GetWidth(),70)
        T.eq(f.EmblemIcon:GetVertexColor(),.4)
        T.eq(f.EmblemBackground:GetVertexColor(),.2)
        T.eq(f.EmblemBorder:GetVertexColor(),77/255)
        data = nil
        q.setUpFunction(f,1,3,4)
        T.eq(f.EmblemIcon:GetWidth(),80)
        T.eq(f.EmblemIcon:GetTexture(),"Interface\\GuildFrame\\GuildLogo-NoLogo")
        if client=="forever" then
            q = GuildRenameAlertSystem
            local calls = {}
            q.AddAlert = function(_,name) calls[#calls+1] = name end
            q:CheckAddAlert("Ignored",-1)
            q:CheckAddAlert("New",Enum.GuildErrorType.Success)
            T.same(calls,{"New"})
            f = q.alertFramePool:Acquire()
            q.setUpFunction(f,"New")
            T.eq(f.GuildName:GetText(),"New")
            T.eq(f.GuildTabardEmblem:GetTexture(),"Interface\\GuildFrame\\GuildLogo-NoLogo")
        end
    end)

    local function floatingClient()
        T.finally(H.snapshot())
        local source = H.uiSourceDir(client)
        local st = H.stubClient({ client = assert(H.clientSurface(client, ".")), widgets = true, gameData = true,
            level8 = true, level9 = true, uiSource = source })
        return st.installedFrom, source and "blizzard-ui" or "fake_chat.lua"
    end
    test("chat usage: "..client.." dedicated frames, legacy channel and built-in windows",function()
        local from,provider = floatingClient()
        local f,b = ChatFrame4,ChatFrame4EditBox
        b:SetChannelTarget(nil)
        T.eq(ChatEdit_GetChannelTarget(b),0)
        b:SetChannelTarget(1)
        T.eq(ChatEdit_GetChannelTarget(b),(GetChannelName(1)))
        f.buttonSide="right"
        T.eq(FCF_GetButtonSide(f),"right")
        T.eq(IsBuiltinChatWindow(DEFAULT_CHAT_FRAME),true)
        T.eq(IsBuiltinChatWindow(ChatFrame2),IsCombatLog(ChatFrame2))
        T.eq(IsBuiltinChatWindow(ChatFrame3),true)
        T.eq(IsBuiltinChatWindow(f),false)
        FCFManager_RegisterDedicatedFrame(f,"WHISPER","A")
        FCFManager_RegisterDedicatedFrame(f,"whisper","a")
        FCFManager_RegisterDedicatedFrame(ChatFrame5,"WHISPER","a")
        FCFManager_UnregisterDedicatedFrame(f,"WHISPER","b")
        T.eq(FCFManager_GetNumDedicatedFrames("Whisper","A"),2)
        FCFManager_UnregisterDedicatedFrame(f,"WHISPER","a")
        FCFManager_UnregisterDedicatedFrame(f,"WHISPER","a")
        T.eq(FCFManager_GetNumDedicatedFrames("WHISPER","A"),1)
        T.eq(from.FCF_GetButtonSide,provider)
    end)
    test("chat usage: "..client.." pop-in restores groups, channels and targeted whispers before closing",function()
        floatingClient()
        local f,main = ChatFrame4,DEFAULT_CHAT_FRAME
        f:Show()
        f.messageTypeList,f.channelList,f.privateMessageList={"SAY"},{"General"},{Alpha=true,Beta=false}
        local groups,channels={},{}
        H.stub(main,"AddMessageGroup",function(_,group) groups[#groups+1]=group end)
        H.stub(main,"AddChannel",function(_,channel) channels[#channels+1]=channel end)
        main.excludePrivateMessageList={alpha=true,beta=true}
        FCF_PopInWindow(f,main)
        T.eq(f:IsShown(),true)
        T.eq(#groups,0)
        FCF_PopInWindow(main,f)
        T.same(groups,{"SAY"})
        T.same(channels,{"General"})
        T.same(main.excludePrivateMessageList,{beta=true})
        T.eq(f:IsShown(),false)
    end)
    test("chat usage: "..client.." background insets and forced dock refresh",function()
        floatingClient()
        local f = ChatFrame4
        f.ScrollBar:SetWidth(11)
        f.CombatLogQuickButtonFrame=CreateFrame("Frame")
        f.CombatLogQuickButtonFrame:SetHeight(6)
        FloatingChatFrame_UpdateBackgroundAnchors(f)
        local _,_,_,x,y = f.Background:GetPointByName("TOPRIGHT")
        T.eq(x,client=="era" and 13 or 15)
        T.eq(y,9)
        T.eq(select(5,f.Background:GetPointByName("BOTTOMLEFT")),-6)
        if client=="era" then T.same({f:GetClampRectInsets()},{-35,46,38,-50}) end
        local forced
        H.stub(_G,"FCFDock_UpdateTabs",function(dock,force) forced=dock==GENERAL_CHAT_DOCK and force end)
        FCF_DockUpdate()
        T.eq(forced,true)
    end)
    test("chat usage: "..client.." alerts, selected tabs and dock-wide fade targets",function()
        floatingClient()
        local f,t = ChatFrame4,ChatFrame4Tab
        f.isDocked=true
        f.oldAlpha=.75
        local dock = GENERAL_CHAT_DOCK
        dock.DOCKED_CHAT_FRAMES={ChatFrame1,f}
        local flashed,pulse,fade={},nil,{}
        H.stub(_G,"FCFDockOverflowButton_UpdatePulseState",function(b) pulse=b end)
        H.stub(_G,"UIFrameFlash",function(glow) flashed[glow]=true end)
        H.stub(ChatFrameUtil,"StartSyncedFlash",function(glow) flashed[glow]=true end)
        H.stub(_G,"UIFrameFadeIn",function(obj,time,initial,target) fade[obj]=target end)
        FCFTab_UpdateAlpha(f)
        T.eq(t:GetAlpha(),CHAT_FRAME_TAB_NORMAL_NOMOUSE_ALPHA)
        FCF_StartAlertFlash(f)
        T.eq(flashed[t.glow],true)
        T.eq(pulse==dock.overflowButton,true)
        T.eq(t:GetAlpha(),CHAT_FRAME_TAB_ALERTING_NOMOUSE_ALPHA)
        dock.selected=f
        FCFTab_UpdateAlpha(f)
        T.eq(t:GetAlpha(),CHAT_FRAME_TAB_SELECTED_NOMOUSE_ALPHA)
        FCF_FadeInChatFrame(f)
        T.eq(f.hasBeenFaded,true)
        T.eq(ChatFrame1.hasBeenFaded,true)
        T.eq(fade[t],CHAT_FRAME_TAB_SELECTED_MOUSEOVER_ALPHA)
        T.eq(fade[ChatFrame4Background],.75)
        T.eq(fade[f.ScrollBar],.6)
    end)
    if client=="forever" then
        test("chat usage: forever chat tabs own their flash animation before the first alert",function()
            floatingClient()
            local temporary=FCF_OpenTemporaryWindow("WHISPER","Friend")
            local regions={ChatFrame1Tab.glow,ChatFrame4Tab.glow,GENERAL_CHAT_DOCK.overflowButton:GetHighlightTexture(),
                _G[temporary:GetName().."Tab"].glow}
            for i,glow in ipairs(regions) do
                T.ok(glow.FlashAnim,"region "..i.." has FlashAnim")
                -- FloatingChatFrame.lua calls these with the animation from the region.
                ChatFrameUtil.StartSyncedFlash(glow,glow.FlashAnim)
                T.eq(glow.FlashAnim:IsPlaying(),true)
                T.eq(glow.FlashAnim:GetDuration(),2)
                ChatFrameUtil.StopFlash(glow,glow.FlashAnim,false)
                T.eq(glow.FlashAnim:IsPlaying(),false)
            end
        end)
    end
    test("chat usage: "..client.." offscreen alerts lock overflow and clearing stops flashing",function()
        floatingClient()
        local frame,tab,dock=ChatFrame4,ChatFrame4Tab,GENERAL_CHAT_DOCK
        local button=dock.overflowButton
        dock.DOCKED_CHAT_FRAMES={frame}
        frame.isDocked=true
        tab.GetLeft,tab.GetRight=function() return 101 end,function() return 130 end
        dock.scrollFrame.GetLeft,dock.scrollFrame.GetRight=function() return 0 end,function() return 100 end
        local locked
        button.LockHighlight=function() locked=true end
        button.UnlockHighlight=function() locked=false end
        FCF_StartAlertFlash(frame)
        T.eq(locked,true)
        FCF_StopAlertFlash(frame)
        T.eq(locked,false)
        T.eq(tab:GetAlpha(),CHAT_FRAME_TAB_NORMAL_NOMOUSE_ALPHA)
    end)

    test("chat usage: "..client.." tab menu includes font, opacity and temporary whisper close actions",function()
        floatingClient()
        CURRENT_CHAT_FRAME_ID=4
        local f,t = ChatFrame4,ChatFrame4Tab
        f.isTemporary,f.chatType=true,"WHISPER"
        SetChatWindowAlpha(4,.3)
        local menu = FCF_Tab_SetupMenu(t)
        local opened = Menu.GetManager():GetOpenMenu()
        T.eq(opened.description.tag,"MENU_FCF_TAB")
        T.eq(menu==opened,client=="forever")
        local options={}
        opened:EnumerateElementDescriptions(function(_,d) options[d.text]=d end)
        T.eq(options[RENAME_CHAT_WINDOW],nil)
        T.eq(options[CHAT_CONFIGURATION],nil)
        T.eq(options[BACKGROUND].colorInfo.opacity,client=="era" and .7 or .3)
        local count=0
        for _ in options[FONT_SIZE]:EnumerateElementDescriptions() do count=count+1 end
        T.eq(count,#CHAT_FONT_HEIGHTS)
        local closed
        H.stub(_G,"FCF_PopInWindow",function(frame) closed=frame end)
        options[CLOSE_CHAT_WHISPER_WINDOW].callback()
        T.eq(closed==f,true)
    end)

    test("floating chat: " .. client .. " saves offsets relative to the nearest corner", function()
        local from, provider = floatingClient()
        local frame = ChatFrame4
        frame:SetSize(100, 80)
        frame:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 12, 18)
        FCF_SavePositionAndDimensions(frame)
        T.same({ GetChatWindowSavedPosition(4) }, { "BOTTOMLEFT", 12/GetScreenWidth(), 18/GetScreenHeight() })
        T.same({ GetChatWindowSavedDimensions(4) }, { 100, 80 })
        frame:ClearAllPoints()
        frame:SetPoint("TOPRIGHT", UIParent, "BOTTOMLEFT", GetScreenWidth()-10, GetScreenHeight()-20)
        FCF_SavePositionAndDimensions(frame)
        T.same({ GetChatWindowSavedPosition(4) }, { "TOPRIGHT", -10/GetScreenWidth(), -20/GetScreenHeight() })
        T.eq(from.FCF_SavePositionAndDimensions, provider)
    end)
    test("floating chat: " .. client .. " dock selection hides overflow and preserves gamepad focus", function()
        floatingClient()
        local dock, focus = GENERAL_CHAT_DOCK, false
        dock.overflowButton.list:Show()
        ChatFrame1.HasGamepadFocus = function() return true end
        ChatFrame2.SetGamepadFocus = function() focus = true end
        FCFDock_SelectWindow(dock, ChatFrame2)
        T.eq(dock.selected == ChatFrame2, true)
        T.eq(dock.overflowButton.list:IsShown(), false)
        T.eq(focus, client == "forever")
        T.eq(ChatFrame1:IsShown(), false)
        T.eq(ChatFrame2:IsShown(), true)
    end)
    test("floating chat: " .. client .. " selected and highlight tint includes permitted conversation icons", function()
        local from, provider = floatingClient()
        local tab = ChatFrame4Tab
        local selected = client == "era" and tab.leftSelectedTexture or tab.ActiveLeft
        local highlight = client == "era" and tab.leftHighlightTexture or tab.HighlightLeft
        tab.selectedColorTable = {r=.2, g=.4, b=.6}
        T.eq(tab:GetID(), 4)
        tab.conversationIcon = tab:CreateTexture()
        tab.conversationIcon.iconDisplayInfo = {allowColorOverride=false}
        FCFTab_UpdateColors(tab, false)
        T.eq(selected:IsShown(), false)
        T.eq(highlight:GetVertexColor(), .2)
        T.eq(tab.glow:GetVertexColor(), .2)
        T.eq(tab.conversationIcon:GetVertexColor(), client == "era" and .2 or 1)
        tab.conversationIcon.iconDisplayInfo.allowColorOverride = true
        FCFTab_UpdateColors(tab, true)
        T.eq(selected:IsShown(), true)
        T.eq(tab.conversationIcon:GetVertexColor(), .2)
        T.eq(tab:GetFontString():GetTextColor(), .2)
        if ChatFrame4Minimized then T.eq(ChatFrame4Minimized.selectedColorTable == tab.selectedColorTable, true) end
        T.eq(from.FCFTab_UpdateColors, provider)
    end)
    test("floating chat: " .. client .. " stop dragging uses scaled cursor and persists geometry", function()
        floatingClient()
        local frame, tab, dock = ChatFrame4, ChatFrame4Tab, GENERAL_CHAT_DOCK
        frame:SetSize(100, 80)
        frame:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 12, 18)
        MOVING_CHATFRAME = frame
        local stopped, unlocked, cursor
        frame.StopMovingOrSizing = function() stopped = true end
        tab.UnlockHighlight = function() unlocked = true end
        dock.IsMouseOver = function() return true end
        UIParent.GetScale = function() return 2 end
        H.stub(_G, "GetCursorPosition", function() return 40,60 end)
        H.stub(_G, "FCFDock_GetInsertIndex", function(_, _, x, y) cursor = { x, y }; return 3 end)
        FCF_StopDragging(frame)
        T.same(cursor, {20, 30})
        T.eq(stopped and unlocked, true)
        T.eq(MOVING_CHATFRAME == nil, true)
        T.eq(select(9, GetChatWindowInfo(4)), 3)
        T.same({ GetChatWindowSavedDimensions(4) }, {100,80})
    end)
    test("floating chat: " .. client .. " single reset clears subscriptions and restores defaults", function()
        floatingClient()
        local frame = ChatFrame4
        frame:AddMessageGroup("SAY")
        frame:AddChannel("Test")
        frame:AddPrivateMessageTarget("Example")
        FCF_DockFrame(frame, 3)
        FCF_ResetChatWindow(frame, "Fresh")
        T.eq(frame.isInitialized, 0)
        T.eq(frame.privateMessageList, nil)
        T.same(frame.messageTypeList, {})
        T.same(frame.channelList, {})
        local name, size, r, green, b, alpha, _, _, docked = GetChatWindowInfo(4)
        T.same({ name, size, r, green, b, alpha }, { "Fresh", CHAT_FRAME_DEFAULT_FONT_SIZE,
            DEFAULT_CHATFRAME_COLOR.r, DEFAULT_CHATFRAME_COLOR.g, DEFAULT_CHATFRAME_COLOR.b, DEFAULT_CHATFRAME_ALPHA })
        T.eq(docked, nil)
    end)
    test("floating chat: " .. client .. " global reset closes extra windows and selects General", function()
        floatingClient()
        FCF_DockFrame(ChatFrame4, 3, true)
        ChatFrame4:AddPrivateMessageTarget("Example")
        local resetSize
        H.stub(_G, "ResetChatWindows", function(size) resetSize = size end)
        FCF_ResetChatWindows()
        T.eq(resetSize, CHAT_FRAME_DEFAULT_FONT_SIZE)
        T.eq(SELECTED_CHAT_FRAME == ChatFrame1, true)
        T.eq(GENERAL_CHAT_DOCK.selected == ChatFrame1, true)
        T.eq(ChatFrame1.buttonSide, "left")
        T.eq(ChatFrame1.init, 0)
        T.eq(ChatFrame4.privateMessageList, nil)
        T.eq(select(9, GetChatWindowInfo(2)), 2)
        T.eq(select(9, GetChatWindowInfo(4)), nil)
    end)
    test("floating chat: " .. client .. " restores undocked windows and respects edit mode lock", function()
        local from, provider = floatingClient()
        T.eq(ChatFrame1.isDocked, 1) -- docked at login, so restoring it does not dock and lock it again
        SetChatWindowShown(4, true)
        SetChatWindowName(4, "Custom")
        SetChatWindowLocked(4, true)
        SetChatWindowUninteractable(4, true)
        SetChatWindowAlpha(4, .45)
        SetChatWindowSavedDimensions(4, 200, 100)
        ChatFrame4:Hide()
        FloatingChatFrame_Update(4, true)
        T.eq(ChatFrame4:IsShown(), true)
        T.eq(ChatFrame4Tab:GetText(), "Custom")
        T.eq(ChatFrame4.isLocked, true)
        T.eq(ChatFrame4.isUninteractable, true)
        T.eq(ChatFrame4.oldAlpha, .45)
        T.eq(ChatFrame4:GetWidth(), 200)
        ChatFrame1.isLocked = true
        SetChatWindowLocked(1, false)
        FloatingChatFrame_Update(1, true)
        T.eq(ChatFrame1.isLocked, client == "forever")
        T.eq(from.FloatingChatFrame_Update, provider)
    end)
end

for _, toc in ipairs({ERA, FOREVER}) do
    test("chat utility: " .. toc .. " player locations clear old identity when changing source", function()
        T.eq(ok(9, function(ctx)
            local p = PlayerLocation:CreateFromUnit("player")
            T.eq(p:IsUnit(),true)
            T.eq(not not p:IsValid(),true)
            if toc == FOREVER then
                ctx.state({mentorship={status=Enum.PlayerMentorshipStatus.Mentor}})
                T.eq(IsActivePlayerGuide(),true)
                T.eq(IsActivePlayerNewcomer(),false)
                T.eq(C_PlayerMentorship.GetMentorshipStatus(p),Enum.PlayerMentorshipStatus.Mentor)
            end
            p:SetGUID(UnitGUID("player"))
            T.eq(p:GetUnit(),nil)
            T.eq(p:IsGUID(),true)
            T.eq(p:IsValid(),true)
            p:SetCommunityInvitation(8,"Player-7")
            T.eq(p:GetGUID(),"Player-7")
            T.eq(p:IsGUID(),false)
            p:SetCommunityData(3,4,0,0)
            T.eq(p:IsCommunityData(),true)
            T.eq(p:GetGUID(),nil)
            p:SetVoiceID(0,2)
            T.eq(p:IsCommunityData(),false)
            T.eq(select(2,p:GetVoiceID()),2)
            p:SetBattleNetID(5)
            T.eq(p:IsVoiceID(),false)
            T.eq(p:GetBattleNetID(),5)
            if toc == ERA then
                local w = PlayerLocation:CreateFromWhoIndex(3)
                w:Clear()
                T.eq(w:GetWhoIndex(),3)
            end
            p:Clear()
            return p:IsBattleNetID(),PlayerLocation:CreateFromChatLineID(3):GetChatLineID()
        end,toc),"returned [false, 3]")
    end)
    test("chat utility: " .. toc .. " selected dock, legacy aliases and repeated channel changes", function()
        T.eq(ok(9, function()
            local u = ChatFrameUtil
            T.eq(FCFDock_GetSelectedWindow(GENERAL_CHAT_DOCK)==ChatFrame1,true)
            FCF_SelectDockFrame(ChatFrame2)
            T.eq(FCFDock_GetSelectedWindow(GENERAL_CHAT_DOCK)==ChatFrame2,true)
            T.eq(u.ChooseBoxForSend()==(GetCVar("chatStyle")=="classic" and ChatFrame1EditBox or ChatFrame2EditBox),true)
            FCF_SelectDockFrame(ChatFrame1)
            ChatEdit_ActivateChat(ChatFrame1EditBox)
            T.eq(u.GetActiveWindow()==ChatFrame1EditBox,true)
            u.DeactivateChat(ChatFrame1EditBox)
            T.eq(ACTIVE_CHAT_EDIT_BOX,nil)
            u.SetLastActiveWindow(ChatFrame2EditBox)
            T.eq(LAST_ACTIVE_CHAT_EDIT_BOX==ChatFrame2EditBox,true)
            T.eq(u.GetLastActiveWindow()==ChatFrame2EditBox,true)
            u.SetLastActiveWindow(nil)
            T.eq(LAST_ACTIVE_CHAT_EDIT_BOX,nil)
            local color = CreateColor(.1,.2,.3)
            local box = ChatFrame1EditBox
            local frame = {editBox=box,AddChannel=function(_,v) return 4 end,AddMessage=function(self,v) self.line=v end}
            COMMUNITIES_CHANNEL_ADDED_TO_CHAT_WINDOW = "added %d %s"
            u.AddCommunitiesChannel(frame,"General",color,true)
            T.eq(frame.line,"added 4 General")
            T.eq(box:GetStickyType(),"CHANNEL")
            return box:GetAttribute("channelTarget"),box:GetChatType()
        end,toc),"returned [4, CHANNEL]")
    end)
    test("chat utility: " .. toc .. " emote and slash imports, chat color and suppression", function()
        T.eq(ok(9, function()
            local u = ChatFrameUtil
            SLASH_TESTC1,SlashCmdList.TESTC = "/trial", function() return 13 end
            u.ImportAllListsToHash()
            T.eq(hash_ChatTypeInfoList["/TRIAL"],"TESTC")
            T.eq(hash_SlashCmdList["/TRIAL"](),13)
            EMOTE1_CMD1,EMOTE1_TOKEN = "/cheertest","TOKEN"
            u.ImportEmoteTokensToHash()
            T.eq(hash_EmoteTokenList["/CHEERTEST"],"TOKEN")
            local old = GetCVar
            GetCVar = function(key) if key=="chatClassColorOverride" then return "1" end; return old(key) end
            T.eq(u.ShouldColorChatByClass({colorNameByClass=true}),false)
            T.eq(u.GetPFlag("GM"):find("UI-ChatIcon-Blizz",1,true) ~= nil,true)
            local count = 0
            FCFManager_ShouldSuppressMessageFlash = function() return false end
            FCF_StartAlertFlash = function() count=count+1 end
            local f = CreateFrame("Frame")
            f:Hide()
            u.FlashTabIfNotShown(f,{flashTab=true},"SAY")
            u.FlashTabIfNotShown(f,{flashTab=true},"WHISPER")
            f:Show()
            u.FlashTabIfNotShown(f,{flashTab=true},"WHISPER")
            return count
        end,toc),"returned [1]")
    end)
    test("chat utility: " .. toc .. " focus, edit text and item links share legacy state", function()
        T.eq(ok(9, function(ctx)
            local u, b = ChatFrameUtil, ChatFrame1EditBox
            T.eq(u.ChooseBoxForSend()==b,true)
            T.eq(u.OpenChat("Hi",nil,1)==b,true)
            T.eq(ChatEdit_GetActiveWindow(),b)
            T.eq(u.GetLastActiveWindow(),b)
            T.eq(u.GetActiveChatType(),"SAY")
            ctx.advance(.02)
            T.eq(b:GetText(),"Hi")
            T.eq(b:GetCursorPosition(),1)
            T.eq(u.InsertLink("X"),true)
            T.eq(b:GetText(),"HXi")
            b:ClearFocus()
            u.FocusActiveWindow()
            T.eq(b:HasFocus(),true)
            ChatEdit_DeactivateChat(b)
            T.eq(u.GetActiveWindow(),nil)
            T.eq(u.InsertLink("nothing"),false)
            ChatFrame_OpenChat("")
            u.LinkItem(1,"[Item]")
            T.eq(b:GetText(),"[Item]")
            u.DeactivateChat(b)
            local extra = CreateFrame("EditBox")
            u.SetChatFocusOverride(extra)
            u.OpenChat("draft")
            T.eq(extra:GetText(),"draft")
            T.eq(ChatFrame_GetChatFocusOverride(),extra)
            u.OpenChat("/say hello")
            T.eq(u.GetChatFocusOverride(),nil)
            T.eq(u.GetActiveWindow()==b,true)
            b:Hide()
            return u.GetActiveWindow()==nil, #ctx.sent()
        end, toc), "returned [true, 0]")
    end)
    test("chat utility: " .. toc .. " whisper order, replies, draft text and sticky focus", function()
        T.eq(ok(9, function(ctx)
            local u, box = ChatFrameUtil, ChatFrame1EditBox
            T.eq(BNet_GetBNetAccountName({accountName="",battleTag="Player#123"}),"Player")
            T.eq(BNet_GetBNetAccountName({accountName="Name",battleTag="Player#123"}),"Name")
            T.eq(IsVoiceTranscription(ChatFrame3),true)
            T.eq(u.GetLastTellTarget(),nil)
            u.SetLastTellTarget("First","WHISPER")
            ChatEdit_SetLastTellTarget("Other","BN_WHISPER")
            u.SetLastTellTarget("FIRST","WHISPER")
            T.eq(u.GetNextTellTarget("first","WHISPER"),"Other")
            T.eq(ChatEdit_GetNextTellTarget("Other","bn_whisper"),"FIRST")
            u.SetLastToldTarget("Sent","WHISPER")
            u.ReplyTell()
            T.eq(box:GetTellTarget(),"FIRST")
            u.ReplyTell2()
            T.eq(box:GetTellTarget(),"Sent")
            u.SendTellWithMessage("Target","draft")
            T.eq(box:GetChatType(),"WHISPER")
            T.eq(box:GetTellTarget(),"Target")
            T.eq(box:GetText(),"draft")
            u.SendBNetTell("Friend")
            T.eq(box:GetTellTarget(),"Friend")
            T.eq(box:GetChatType(),"BN_WHISPER")
            if toc == FOREVER then
                ctx.character({social={bnet={{bnetAccountID=33,accountName="",battleTag="Player#123",friendLevel=3,whisperTarget="Alt"}}}})
                u.SendBNetTell("Player")
                T.eq(box:GetTellTarget(),"Alt")
                T.eq(box:GetChatType(),"WHISPER")
            end
            local sticky = {HasStickyFocus=function() return true end}
            u.RegisterForStickyFocus(sticky)
            T.eq(u.HasStickyFocus(),true)
            u.UnregisterForStickyFocus(sticky)
            for i=1,11 do u.SetLastTellTarget("T"..i, "WHISPER") end
            return u.GetNextTellTarget("T2","WHISPER"), u.HasStickyFocus(), #ctx.sent()
        end, toc), "returned [T11, false, 0]")
    end)
    test("chat utility: " .. toc .. " independent and shared message registries retain argument counts", function()
        T.eq(ok(9, function()
            local u, event = ChatFrameUtil, "CHAT_MSG_SAY"
            local reg = u.CreateMessageEventFilterRegistry()
            local n = 0
            local function rewrite(_,_,msg,...)
                n = n+1
                return false,msg.."!",...
            end
            reg:AddFilter(event,rewrite)
            reg:AddFilter(event,rewrite)
            T.eq(select("#",reg:ProcessFilters(nil,event,"x",nil,2,nil)),toc == ERA and 15 or 5)
            T.eq(n,1)
            local live = u.GetMessageEventFilters()
            ChatFrame_AddMessageEventFilter(event,rewrite)
            T.eq(select(2,live:ProcessFilters(nil,event,"x")),"x!")
            live:RemoveFilter(event,rewrite)
            T.eq(select(2,u.ProcessMessageEventFilters(nil,event,"x")),"x")
            local function drop() return true end
            reg:AddFilter(event,drop)
            reg:AddFilter(event,function() n = 99 end)
            return reg:ProcessFilters(nil,event,"y"),n
        end,toc), "returned [true, 3]")
    end)
    test("chat utility: " .. toc .. " sender filters apply to delivered messages once, in order", function()
        T.eq(ok(9, function()
            local u, event = ChatFrameUtil,"CHAT_MSG_SAY"
            local function mark(e,name,msg) return name.."_"..msg end
            u.AddSenderNameFilter(mark)
            u.AddSenderNameFilter(mark)
            u.GetSenderNameFilters():AddFilter(function() end)
            local function wrap(_,name) return "<"..name..">" end
            u.AddSenderNameFilter(wrap)
            T.eq(u.GetDecoratedSenderName(event,"Hello","Player"),"<Player_Hello>")
            local isolated = u.CreateSenderNameFilterRegistry()
            T.eq(isolated:ProcessFilters(event,"Player","Hello"),"Player")
            local line
            hooksecurefunc(ChatFrame1,"AddMessage",function(_,v) line=v end)
            ChatFrame1:GetScript("OnEvent")(ChatFrame1,event,"Hello","Player")
            T.eq(line:find("<Player_Hello>",1,true) ~= nil,true)
            u.RemoveSenderNameFilter(wrap)
            u.RemoveSenderNameFilter(mark)
            return u.ProcessSenderNameFilters(event,"Player","Hello")
        end,toc), "returned [Player]")
    end)
    test("chat utility: " .. toc .. " system, help, guild and played-time output", function()
        T.eq(ok(9, function()
            local u, lines = ChatFrameUtil, {}
            local frame = {AddMessage=function(_,v,r,g,b,id) lines[#lines+1] = v end}
            T.eq(u.GetChatFrame(1),ChatFrame1)
            local found = false
            u.ForEachChatFrame(function(f) if f==ChatFrame1 then found = true end end)
            T.eq(found,true)
            T.eq(u.GetChatCategory("WHISPER_INFORM"),"WHISPER")
            T.eq(u.GetChatCategory("unknown"),"unknown")
            TIME_PLAYED_TOTAL, TIME_PLAYED_LEVEL, TIME_DAYHOURMINUTESECOND = "total %s", "level %s", "%d/%d/%d/%d"
            GUILD_MOTD_TEMPLATE = "guild %s"
            u.DisplayGMOTD(frame,"")
            u.DisplayGMOTD(frame,"hello")
            u.DisplayTimePlayed(frame,90061,2)
            u.DisplaySystemMessage(frame,"text")
            CHAT_HELP_TEXT_LINE1,CHAT_HELP_TEXT_LINE2,CHAT_HELP_TEXT_LINE3 = "", "help", nil
            u.DisplayChatHelp(frame)
            return table.concat(lines,",")
        end,toc),"returned [guild hello,total 1/1/1/1,level 0/0/0/2,text,help]")
    end)
    test("chat utility: " .. toc .. " channel resolution, expressions and localized tags", function()
        T.eq(ok(9, function()
            local u = ChatFrameUtil
            T.eq(u.GetCommunitiesChannelName(8,2),"Community:8:2")
            T.eq(u.TruncateToMaxLength("abcdefgh",6),"abcd...")
            C_Club.GetClubInfo = function() return {name="Guild",shortName="Short"} end
            C_Club.GetStreamInfo = function() return {name="Talk",streamType=Enum.ClubStreamType.General} end
            T.eq(u.ResolvePrefixedChannelName("1. Community:8:2"),"1. Short")
            T.eq(u.ResolveChannelName("Trade"),"Trade")
            T.eq(u.GetSlashCommandForChannelOpenChat(5),"/5")
            T.eq(u.CanChatGroupPerformExpressionExpansion("RAID"),true)
            T.eq(u.CanChatGroupPerformExpressionExpansion("SAY"),false)
            T.eq(u.GetMobileEmbeddedTexture(1,.5,0):find(":255:127:0|t",1,true) ~= nil,true)
            GROUP_TAG_LIST,GROUP_LANGUAGE_INDEPENDENT_STRINGS = {soleil=1},{"sun"}
            return u.SubstituteChatMessageBeforeSend("{Soleil} {unknown} {Soleil}")
        end,toc),"returned [{sun} {unknown} {sun}]")
    end)
    test("world helpers: " .. toc .. " scrollbar sends percentage and allowed state to its list", function()
        T.eq(ok(9, function()
            local box = CreateFrame("Frame",nil,UIParent,"WowScrollBoxList")
            local view = CreateScrollBoxListLinearView()
            view:SetElementInitializer("Frame",function() end)
            view:SetElementExtent(20)
            box:SetSize(100,30)
            box:Init(view)
            box:SetDataProvider(CreateDataProvider({{}, {}, {}}))
            local bar = CreateFrame("EventFrame",nil,UIParent,"MinimalScrollBar")
            ScrollUtil.InitScrollBar(box, bar)
            bar:SetScrollPercentage(.5, true)
            local layouts = 0
            box:RegisterCallback("OnLayout", function() layouts = layouts+1 end)
            box:FullUpdate(false)
            box:FullUpdate(false)
            T.eq(layouts,0)
            box:GetScript("OnUpdate")(box, .01)
            T.eq(layouts,1)
            T.eq(box:GetScript("OnUpdate"),nil)
            bar:SetScrollAllowed(false)
            return box:GetScrollPercentage(), box:IsScrollAllowed()
        end, toc), "returned [0.5, false]")
    end)
    test("world helpers: " .. toc .. " bind scrollbar once and release resizable children", function()
        T.eq(ok(9, function()
            local function registry()
                local obj = CreateFromMixins(CallbackRegistryMixin)
                obj:OnLoad()
                obj:SetUndefinedEventsAllowed(true)
                return obj
            end
            local box, bar, row = registry(), registry(), registry()
            function box:GetVisibleExtentPercentage() return .4 end
            function box:CalculatePanExtentPercentage() return .1 end
            function box:SetScrollPercentage(p) self.position = p end
            function box:SetScrollAllowed(allowed) self.allowed = allowed end
            function bar:Init(visible, pan) self.visible, self.pan = visible, pan end
            ScrollUtil.InitScrollBar(box, bar)
            T.eq(bar.registeredScrollBox, box)
            T.eq(bar.visible,.4)
            T.eq(bar.pan,.1)
            ScrollUtil.InitScrollBar(box, bar)
            bar:TriggerEvent("OnScroll",.7)
            bar:TriggerEvent("OnAllowScrollChanged",false)
            T.eq(box.position,.7)
            T.eq(box.allowed,false)
            row.Event = {OnSizeChanged="OnSizeChanged"}
            function box:ForEachFrame(fn) fn(row) end
            local calls = 0
            function box:FullUpdate(now) if not now then calls = calls+1 end end
            ScrollUtil.AddResizableChildrenBehavior(box)
            row:TriggerEvent("OnSizeChanged",20,30)
            box:TriggerEvent("OnReleasedFrame",row)
            row:TriggerEvent("OnSizeChanged",30,40)
            T.eq(calls,1)
            box:TriggerEvent("OnAcquiredFrame",row)
            row:TriggerEvent("OnSizeChanged",40,50)
            return calls
        end, toc), "returned [2]")
    end)
    test("world helpers: " .. toc .. " climb map hierarchy and choose explored area and art", function()
        T.eq(ok(9, function()
            local m, kind = MapUtil, Enum.UIMapType
            local function row(id, parent, t) return {mapID=id, parentMapID=parent, mapType=t} end
            local maps = {row(1,0,kind.World), row(2,1,kind.Continent), row(3,2,kind.Zone), row(4,3,kind.Zone)}
            C_Map.GetMapInfo = function(id) return maps[id] end
            C_Map.GetBestMapForUnit = function() return 4 end
            C_Map.MapHasArt = function(id) return id == 2 end
            C_Map.GetFallbackWorldMapID = function() return 90 end
            T.eq(m.IsMapTypeZone(3), true)
            T.eq(m.IsMapTypeZone(99), nil)
            T.eq(m.GetMapParentInfo(4, kind.Zone).mapID, 4)
            T.eq(m.GetMapParentInfo(4, kind.Zone, true).mapID, 3)
            T.eq(m.ShouldMapTypeShowQuests(kind.Continent), false)
            T.eq(m.ShouldMapTypeShowQuests(kind.Zone), true)
            T.eq(m.GetDisplayableMapForPlayer(), 2)
            C_Map.MapHasArt = function() return false end
            T.eq(m.GetDisplayableMapForPlayer(), 90)
            C_MapExplorationInfo.GetExploredAreaIDsAtPosition = function(id, pos)
                if id == 3 and pos.x == .1 and pos.y == .2 then return {61,62} end
            end
            C_Map.GetAreaInfo = function(id) if id == 62 then return "Lake" end end
            return m.FindBestAreaNameAtMouse(3, .1, .2)
        end, toc), "returned [Lake]")
    end)
    test("world helpers: " .. toc .. " task visibility and bounty membership", function()
        T.eq(ok(9, function()
            local m, kind = MapUtil, Enum.UIMapType
            local maps = {{mapID=1,mapType=kind.World,parentMapID=0},{mapID=2,mapType=kind.Continent,parentMapID=1},
                {mapID=3,mapType=kind.Zone,parentMapID=2}}
            C_Map.GetMapInfo = function(id) return maps[id] end
            HaveQuestData = function(id) return id == 17 end
            local task = {mapID=3, questID=17, isQuestStart=true, inProgress=true}
            T.eq(m.ShouldShowTask(3,task), toc == ERA)
            task.inProgress = false
            if toc == ERA then
                C_Map.GetBountySetIDForMap = function(id) return id == 2 and 8 or 0 end
                C_Map.GetMapChildrenInfo = function(id, t, all)
                    if t == kind.Continent and id == 1 then return {maps[2],{mapID=5}} end
                    if t == kind.Zone and all and id == 2 then return {maps[3]} end
                    error("unexpected map")
                end
                T.eq(m.GetRelatedBountyZoneMaps(3)[1], 3)
                T.eq(select("#",m.MapHasEmissaries(3)), 0)
                T.eq(select("#",m.MapHasUnlockedBounties(3)), 0)
            else
                C_QuestLog.IsQuestCalling = function() return true end
                task.mapID = 9
                T.eq(m.ShouldShowTask(3, task), true)
                C_QuestLog.GetBountySetInfoForMapID = function() return 1,88,4 end
                C_QuestLog.GetBountiesForMapID = function() return {{}} end
                C_QuestLog.IsOnQuest = function(id) return id == 88 end
                T.eq(m.MapHasEmissaries(3), true)
                T.eq(m.MapHasUnlockedBounties(3), false)
                C_QuestLog.IsOnQuest = function() return false end
                T.eq(m.MapHasUnlockedBounties(3), true)
                C_Map.GetBountySetMaps = function() return {3} end
                T.eq(m.GetBountySetMaps(8), m.GetBountySetMaps(8))
            end
            task.questID=42
            return m.ShouldShowTask(3,task)
        end, toc), "returned [false]")
    end)
    test("world helpers: " .. toc .. " spell alerts reuse the button and switch alert type", function()
        T.eq(ok(9, function()
            local m = ActionButtonSpellAlertManager
            local b = CreateFrame("Button",nil,UIParent)
            b:SetSize(20,30)
            T.eq(m:HasAlert(b), false)
            m:ShowAlert(b)
            local f = b.SpellActivationAlert
            T.eq(f:GetWidth(), 28)
            T.eq(f.playingAnimation, true)
            T.eq(select(2,m:HasAlert(b)),m.SpellAlertType.Default)
            m:ShowAlert(b, true)
            T.eq(b.SpellActivationAlert, f)
            b.AssistedCombatRotationFrame = CreateFrame("Frame", nil, b)
            b.action = 15
            C_ActionBar.IsAssistedCombatAction = function(id) return id == 15 end
            m:ShowAlert(b,true)
            T.eq(f:IsShown(), false)
            T.eq(select(2,m:HasAlert(b)),m.SpellAlertType.AssistedCombatRotation)
            local alt = b.AssistedCombatRotationFrame.SpellActivationAlert
            T.eq(alt.playingAnimation,true)
            m:HideAlert(b)
            m:HideAlert(b)
            return alt:IsShown(), m:HasAlert(b)
        end, toc), "returned [false, false, nil]")
    end)
    test("control gaps: " .. toc .. " slider callbacks, formatting and release", function()
        T.eq(ok(9, function()
            local s = CreateFrame("Frame", nil, UIParent, "MinimalSliderWithSteppersTemplate")
            local events = {}
            local function record(name) events[#events+1] = name end
            local h = s:RegisterCallbackWithHandle("OnInteractStart", record, "start")
            s:RegisterCallback("OnInteractEnd", record, "end")
            s:Init(4, 0, 10, 5, {[2] = function(v) return v .. "px" end})
            s:SetInteractionFlag(1)
            s:SetInteractionFlag(2)
            s:ClearInteractionFlag(1)
            s:OnStepperClicked(true)
            s:ClearInteractionFlag(2)
            h:Unregister()
            T.eq(s:HasRegistrantsForEvent("OnInteractStart"), false)
            T.eq(s.RightText:GetText(), "6px")
            if toc == FOREVER then
                T.eq(s:GetNarrationValueText(), "6px")
                s:SetEnabled(false)
                T.eq(s:IsSliderEnabled(), false)
            end
            s:Release()
            return table.concat(events, ","), s.RightText:IsShown()
        end, toc), "returned [start,end, false]")
    end)
    test("control gaps: " .. toc .. " scroll row lifecycle, cursor and extent", function()
        T.eq(ok(9, function()
            local b = CreateFrame("Frame", nil, UIParent, "WowScrollBoxList")
            local v = CreateScrollBoxListLinearView()
            v:SetElementInitializer("Frame", function(f,d) f.label = d.id end)
            v:SetElementExtent(10)
            b:SetSize(100, 12)
            b:Init(v)
            local rows, flags = {}, {}
            local builder = {}
            function builder:AddRow(f, id) rows[f] = id end
            function builder:RemoveRow(f, id) rows[f] = nil end
            ScrollUtil.RegisterTableBuilder(b, builder, function(d) return d.id end)
            ScrollUtil.RegisterAlternateRowBehavior(b, function(f, even) flags[f] = even end)
            local a, z = {id=1}, {id=2}
            local dp = CreateDataProvider({a,z})
            b:SetDataProvider(dp)
            local f = b:FindFrame(z)
            T.eq(rows[f], 2)
            T.eq(flags[b:FindFrame(a)], false)
            T.eq(flags[f], true)
            local template, init = ScrollUtil.GenerateCursorFactory(b)(a)
            local cursor = CreateFrame("Frame", nil, UIParent, template)
            init(cursor, f, a)
            T.eq(cursor.label, 1)
            T.eq(cursor:GetHeight(), 10)
            local back, forward = ScrollUtil.GetScrollableDirections(b)
            T.eq(back, false)
            T.eq(forward, true)
            dp:Flush()
            T.eq(next(rows), nil)
            T.eq(b:GetFrameCount(), 0)
            dp:Insert(a)
            T.eq(rows[b:FindFrame(a)], 1)
            b:Flush()
            T.eq(next(rows), nil)
            return ScrollUtil.CalculateScrollBoxElementExtent(3, 20, 2), ScrollUtil.CalculateScrollBoxElementExtent(0, 20, 2)
        end, toc), "returned [64, 0]")
    end)
    test("control gaps: " .. toc .. " scroll data resets at headers and honors pending target", function()
        T.eq(ok(9, function()
            local data = {{}, {}, {header=true}, {}}
            local tree = CreateTreeDataProvider()
            for _,d in ipairs(data) do tree:Insert(d) end
            ScrollUtil.AlternateDataValue(tree, function(d) return d.header end, nil, false)
            T.eq(data[1].odd, true)
            T.eq(data[2].odd, false)
            T.eq(data[3].odd, nil)
            T.eq(data[4].odd, true)
            local function snap(self) self.snap = true end
            local b, bar = {EnableSnapToInterval=snap}, {EnableSnapToInterval=snap}
            ScrollUtil.EnableSnapToInterval(b, bar)
            T.eq(b.snap and bar.snap, true)
            function b:GetScrollPercentage() return 0 end
            function b:GetScrollInterpolator() return self end
            function b:GetInterpolateTo() return 1 - 1e-9 end
            function b:HasScrollableExtent() return true end
            function b:IsScrollAllowed() return true end
            return ScrollUtil.GetScrollableDirections(b)
        end, toc), "returned [true, false]")
    end)
    test("registry dispatch: " .. toc .. " separates bound callbacks and commits registrations after nested triggers", function()
        T.eq(ok(9, function()
            local r = CreateFromMixins(CallbackRegistryMixin)
            r:OnLoad()
            r:SetUndefinedEventsAllowed(true)
            local order = {}
            local function push(v) order[#order+1] = v end
            local function plain(owner, label) push(owner .. label) end
            r:RegisterCallback("Ping", plain, "A")
            T.eq(r:GetCallbackTables()[2].Ping.A, plain)
            T.eq(r:GetCallbackTable(2).Ping, r:GetCallbacksByEvent(2, "Ping"))
            r:RegisterCallback("Ping", function(owner, prefix, empty, label)
                assert(empty == nil)
                push(owner .. prefix .. label)
                if label == "1" then
                    r:RegisterCallback("Ping", plain, "B")
                    r:RegisterCallback("Ping", plain, "C")
                    r:UnregisterCallback("Ping", "C")
                    r:TriggerEvent("Ping", "2")
                end
            end, "bound", ":", nil)
            r:TriggerEvent("Ping", "1")
            T.eq(r:GetCallbacksByEvent(2, "Ping").B, plain)
            T.eq(r:GetCallbacksByEvent(2, "Ping").C, nil)
            T.eq(r.deferredCallbacks.Ping, nil)
            r:UnregisterCallback("Ping", "A")
            r:TriggerEvent("Ping", "3")
            r:UnregisterEventsByEventTable({Ping=true})
            T.eq(r:HasRegistrantsForEvent("Ping"), false)
            return table.concat(order, ",")
        end, toc), "returned [bound:1,bound:2,A2,A1,bound:3,B3]")
    end)
    test("registry dispatch: " .. toc .. " shared frame counts and last handle removal", function()
        T.eq(ok(9, function(ctx)
            local r, n = EventRegistry, 0
            local function inc() n = n+1 end
            local a = r:RegisterFrameEventAndCallbackWithHandle("PLAYER_MONEY", inc)
            local b = r:RegisterFrameEventAndCallbackWithHandle("PLAYER_MONEY", inc)
            T.eq(r:GetEventCounts("PLAYER_MONEY", "CT_UNKNOWN"), "PLAYER_MONEY : 2\nCT_UNKNOWN : ?")
            ctx.fire("PLAYER_MONEY")
            a:Unregister()
            T.eq(r:GetEventCounts("PLAYER_MONEY"), "PLAYER_MONEY : 1")
            ctx.fire("PLAYER_MONEY")
            b:Unregister()
            T.eq(r:GetEventCounts("PLAYER_MONEY"), "PLAYER_MONEY : 0")
            ctx.fire("PLAYER_MONEY")
            return n
        end, toc), "returned [3]")
    end)
end

test("registry dispatch: Forever owner update callbacks share a frame until the last removal", function()
    T.eq(ok(9, function(ctx)
        local r, owner, dt = EventRegistry, {}, 0
        local shared = next(r.onUpdateCallbacksByOwner) ~= nil
        r:RegisterForOnUpdate(owner, function() error("replaced") end)
        r:RegisterForOnUpdate(owner, function(o, elapsed) assert(o==owner); dt = dt + elapsed end)
        ctx.advance(.25)
        T.eq(dt, .25)
        r:UnregisterForOnUpdate(owner)
        T.eq(r.frameEventFrame:GetScript("OnUpdate") ~= nil, shared)
        ctx.advance(.25)
        T.eq(dt, .25)
        return "ok"
    end, FOREVER), "returned [ok]")
end)

-- === Blizzard Lua helpers (feat/l9-helpers) ===
-- Ports of getglobal, FauxScrollFrame_*, MouseIsOver, UIDropDownMenu_*, ChatEdit_InsertLink, CloseSpecialWindows, AuraUtil,
-- ItemLocation, MinimalSliderWithSteppersMixin, MenuVariants and DropdownButton:SetupMenu. Level 8 keeps the stubs (answer nothing).

test("level 9: color conversions preserve hue, alpha and the measured text code", function()
    for _, pair in ipairs(HB) do
        T.eq(ok(9, function()
            local c = CreateColor(1, 0, 0.8, 0.2)
            local h, s, l, a = c:GetHSL()
            local gray = CreateColor(0.25, 0.25, 0.25)
            local gh, gs, gl, ga = gray:GetHSL()
            local rgb = { r = 1, g = 0, b = 0.8, a = 0.2 }
            return math.abs(h - 312) < 1e-6 and s == 1 and l == 0.5 and a == 0.2,
                gh == -1 and gs == 0 and gl == 0.25 and ga == 1,
                C_ColorUtil.GenerateTextColorCode(rgb) == "ffff00cc",
                C_ColorUtil.WrapTextInColor("test", c) == "|cffff00cctest|r",
                type(RAID_CLASS_COLORS.MAGE:GetHSL()) == "number",
                type(NORMAL_FONT_COLOR:GetHSL()) == "number"
        end, pair[2]), "returned [true, true, true, true, true, true]")
    end
end)

test("level 9: color conversions round trip the RGB cube and preserve black and white", function()
    for _, pair in ipairs(HB) do
        T.eq(ok(9, function()
            local util = C_ColorUtil
            for red = 0, 4 do
                for green = 0, 4 do
                    for blue = 0, 4 do
                        local r, g, b = red / 4, green / 4, blue / 4
                        local h, s, v = util.ConvertRGBToHSV(r, g, b)
                        local x, y, z = util.ConvertHSVToRGB(util.ConvertHSLToHSV(util.ConvertHSVToHSL(h, s, v)))
                        if math.abs(x - r) + math.abs(y - g) + math.abs(z - b) > 1e-6 then return false end
                    end
                end
            end
            local h, s, l = util.ConvertHSVToHSL(120, 0.5, 0.5)
            return h == 120 and math.abs(s - 1/3) < 1e-6 and l == 0.375
        end, pair[2]), "returned [true]")
    end
end)

test("level 9: cursor anchors respect the active top level parent", function()
    for _, pair in ipairs(HB) do
        T.eq(ok(9, function()
            local frame = CreateFrame("Frame", nil, UIParent)
            SetAlternateTopLevelParent(frame)
            local active = GetAppropriateTopLevelParent() == frame
            local excluded = GetAppropriateTopLevelParent(frame) == UIParent
            frame:Hide()
            local hidden = GetAppropriateTopLevelParent() == UIParent
            frame:Show()
            ClearAlternateTopLevelParent()
            return active, excluded, hidden, GetAppropriateTopLevelParent() == UIParent
        end, pair[2]), "returned [" .. tostring(pair[1] == "forever") .. ", true, true, true]")
    end
end)

test("level 9: cursor anchors scale pixels and remove the horizontal inset", function()
    for _, pair in ipairs(HB) do
        T.eq(ok(9, function(ctx)
            ctx.character({ input = { pointer = { 200, 100 } } })
            local parent = GetAppropriateTopLevelParent()
            parent:SetScale(2)
            parent:SetPoint("BOTTOMLEFT", 0, 0)
            parent:SetPoint("TOPLEFT", 10, 4)
            local region = CreateFrame("Frame", nil, parent)
            region:SetPoint("CENTER")
            InputUtil.AnchorRegionToCursor(region, "TOP")
            local point, rel, corner, x, y = region:GetPoint()
            local ax, ay
            if InputUtil.GetAnchorPositionAtCursor then
                ax, ay = InputUtil.GetAnchorPositionAtCursor()
            end
            return point == "TOP", rel == parent, corner == "BOTTOMLEFT", x, y, region:GetNumPoints(),
                ax == 100 and ay == 50 - GetScreenHeight()
        end, pair[2]), "returned [true, true, true, 90, 50, 1, " .. tostring(pair[1] == "forever") .. "]")
    end
end)

test("level 9: a panel button changes all three textures only when enabled", function()
    for _, pair in ipairs(HB) do
        T.eq(ok(9, function()
            local b = CreateFrame("Button", nil, UIParent, "UIPanelButtonTemplate")
            local function matches(suffix)
                local path = "Interface\\Buttons\\UI-Panel-Button-" .. suffix
                return b.Left:GetTexture() == path and b.Middle:GetTexture() == path and b.Right:GetTexture() == path
            end
            UIPanelButton_OnMouseDown(b)
            local down = matches("Down")
            UIPanelButton_OnMouseUp(b)
            local up = matches("Up")
            b:Disable()
            b.Left:SetTexture("old")
            UIPanelButton_OnLoad(b)
            local loaded = matches("Disabled")
            UIPanelButton_OnDisable(b)
            UIPanelButton_OnMouseDown(b)
            UIPanelButton_OnMouseUp(b)
            return down, up, matches("Disabled"), loaded
        end, pair[2]), "returned [true, true, true, true]")
    end
end)

test("level 9: panel scroll frame initializes its slider and arrows", function()
    for _, pair in ipairs(HB) do
        T.eq(ok(9, function()
            local f = CreateFrame("ScrollFrame", "CTPanelScroll", UIParent, "UIPanelScrollFrameTemplate")
            local bar = f.ScrollBar
            local up, down = bar.ScrollUpButton, bar.ScrollDownButton
            local loaded = f.offset == 0 and not up:IsEnabled() and not down:IsEnabled() and up:IsShown() and down:IsShown()
            bar:SetMinMaxValues(1, 40)
            bar:SetValue(20)
            up:Enable()
            down:Enable()
            f.ScrollBar = nil -- legacy XML exposes only the named scroll bar
            f.scrollBarHideable, f.noScrollThumb = true, true
            UIPanelScrollFrame_OnLoad(f)
            local lo, hi = bar:GetMinMaxValues()
            return loaded, lo, hi, bar:GetValue(), bar:IsShown(), up:IsShown(), down:IsShown(),
                up:IsEnabled(), down:IsEnabled(), bar.ThumbTexture:IsShown()
        end, pair[2]), "returned [true, 0, 0, 0, false, false, false, false, false, false]")
    end
end)

helpers("level 9: getglobal and setglobal read and write a global", function()
    setglobal("CTHelperVar", 5)
    return getglobal("CTHelperVar"), CTHelperVar, getglobal("NoSuchGlobalAtAll")
end, "returned [5, 5, nil]", "returned [nil, nil]")

helpers("level 9: FauxScrollFrame offset, update and vertical scroll", function()
    local f = CreateFrame("ScrollFrame", "CTOffsetFrame", UIParent, "FauxScrollFrameTemplate")
    local before = FauxScrollFrame_GetOffset(f)
    FauxScrollFrame_SetOffset(f, 4)
    local set = FauxScrollFrame_GetOffset(f)
    local updated
    FauxScrollFrame_OnVerticalScroll(f, 40, 16, function(self) updated = FauxScrollFrame_GetOffset(self) end)
    local show = FauxScrollFrame_Update(f, 30, 10, 16)
    local hide = FauxScrollFrame_Update(f, 5, 10, 16)
    return before, set, updated, show, hide, f:IsShown()
end, "returned [0, 4, 3, 1, nil, false]", "returned [nil, nil, nil, nil, nil, true]")

helpers("level 9: CloseSpecialWindows hides the shown frames named in UISpecialFrames", function()
    local a = CreateFrame("Frame", "CTHelperSpecialA"); a:Show()
    local b = CreateFrame("Frame", "CTHelperSpecialB")
    UISpecialFrames = { "CTHelperSpecialA", "CTHelperSpecialB" }
    local first = CloseSpecialWindows()
    local second = CloseSpecialWindows()
    return first, second, a:IsShown()
end, "returned [1, nil, false]", "returned [nil, nil, true]")

helpers("level 9: ChatEdit_InsertLink is false when no chat edit box is active", function()
    return ChatEdit_InsertLink("|cff0070dd|Hitem:6948::::::::1:::::|h[Hearthstone]|h|r"), ChatEdit_InsertLink()
end, "returned [false, false]", "returned [nil]")

test("level 9: MouseIsOver is false for a region the mouse is not over (era)", function()
    T.eq((ok(9, function() return MouseIsOver(CreateFrame("Frame")), MouseIsOver(CreateFrame("Frame"), 1, -1, -1, 1) end)), "returned [false, false]")
    T.eq((ok(8, function() return select("#", MouseIsOver(CreateFrame("Frame"))) end)), "returned [0]")
end)

helpers("level 9: UIDropDownMenu records buttons, text, width and the selected value", function()
    local dd = CreateFrame("Frame", "CTHelperDropDown", UIParent)
    local seen
    UIDropDownMenu_Initialize(dd, function(self, level, menuList)
        seen = level
        local info = UIDropDownMenu_CreateInfo()
        info.text, info.value = "One", 1
        UIDropDownMenu_AddButton(info)
        info = UIDropDownMenu_CreateInfo()
        info.text, info.value = "Two", 2
        UIDropDownMenu_AddButton(info, 1)
    end)
    UIDropDownMenu_SetWidth(dd, 100)
    UIDropDownMenu_SetSelectedValue(dd, 2)
    local text, value = UIDropDownMenu_GetText(dd), UIDropDownMenu_GetSelectedValue(dd)
    UIDropDownMenu_DisableDropDown(dd)
    local off = dd.dropDownEnabled
    UIDropDownMenu_EnableDropDown(dd)
    UIDropDownMenu_SetText(dd, "Custom")
    return seen, #dd.dropDownButtons[1], dd.dropDownButtons[1][2].text, text, value, off, dd.dropDownEnabled, UIDropDownMenu_GetText(dd), dd:GetWidth()
end, "returned [nil, 2, Two, Two, 2, false, true, Custom, 150]")

helpers("level 9: ToggleDropDownMenu opens DropDownList1 with the buttons added, as measured (gap W15)", function()
    local dd = CreateFrame("Frame", nil, UIParent, "UIDropDownMenuTemplate")
    UIDropDownMenu_Initialize(dd, function(self, level)
        local info = UIDropDownMenu_CreateInfo()
        info.text, info.value = "CTProbe A", 1
        UIDropDownMenu_AddButton(info, level)
        info = UIDropDownMenu_CreateInfo()
        info.text, info.checked = "CTProbe B", true
        UIDropDownMenu_AddButton(info, level)
    end)
    ToggleDropDownMenu(1, nil, dd, "cursor", 0, 0)
    return DropDownList1.numButtons, DropDownList1Button1:GetText(), DropDownList1:GetFrameStrata(), DropDownList1:GetNumPoints(), DropDownList1:GetHeight()
end, "returned [2, CTProbe A, FULLSCREEN_DIALOG, 1, 62]")

helpers("level 9: ShowUIPanel lays a left panel out at TOPLEFT 16, -116 and sets UIPanelLayout-defined (measured, gap W24)", function()
    local f = CreateFrame("Frame", "CTW24Panel", UIParent)
    f:SetPoint("CENTER")
    f:Hide()
    local before = f:GetAttribute("UIPanelLayout-defined")
    UIPanelWindows.CTW24Panel = { area = "left", pushable = 3, whileDead = 1 }
    ShowUIPanel(f)
    local point, rel, relPoint, x, y = f:GetPoint(1)
    local out = { tostring(before), point, tostring(rel == UIParent), relPoint, x, y, f:GetNumPoints(), tostring(f:GetAttribute("UIPanelLayout-defined")), tostring(f:IsShown()) }
    HideUIPanel(f)
    UIPanelWindows.CTW24Panel = nil
    return table.concat(out, ","), tostring(f:IsShown()), type(PixelUtil.SetStatusBarValue)
end, "returned [nil,TOPLEFT,true,TOPLEFT,16,-116,1,true,true, false, nil]")

helpers("level 9: an opened chat box is the active window and takes a link, as measured (gap W18)", function()
    local link = "|cffffffff|Hitem:6948::::::::1:::::::|h[Hearthstone]|h|r"
    local before = ChatEdit_GetActiveWindow()
    ChatFrame_OpenChat("")
    local box = ChatEdit_GetActiveWindow()
    local inserted = ChatEdit_InsertLink(link)
    return before, box:GetObjectType(), box:GetAttribute("chatType"), box:HasFocus(), box:IsShown(), inserted, box:GetText() == link
end, "returned [nil, EditBox, SAY, true, true, true, true]")

helpers("level 9: AuraUtil finds nothing on an idle character and unpacks aura data", function()
    local calls = 0
    AuraUtil.ForEachAura("player", "HELPFUL", nil, function() calls = calls + 1 end)
    local found = AuraUtil.FindAuraByName("Power Word: Fortitude", "player")
    local byPredicate = AuraUtil.FindAura(function() return true end, "player", "HARMFUL")
    local name, icon, count = AuraUtil.UnpackAuraData({ name = "A", icon = 1, applications = 2, points = {} })
    return calls, found, byPredicate, name, icon, count, AuraUtil.UnpackAuraData(nil), AuraUtil.CreateFilterString("HELPFUL", "PLAYER")
end, "returned [0, nil, nil, A, 1, 2, nil, HELPFUL|PLAYER]", "returned [0, nil, nil, nil, nil, nil, nil]")

helpers("level 9: AuraUtil.ForEachAura stops when the callback answers true", function()
    local data = { { name = "A", points = {} }, { name = "B", points = {} }, { name = "C", points = {} } }
    local real = C_UnitAuras
    local seen = {}
    AuraUtil.SetDataProvider(setmetatable({
        GetAuraSlots = function(_, _, _, token) if not token then return nil, 1, 2, 3 end end,
        GetAuraDataBySlot = function(_, slot) return data[slot] end,
        GetAuraDataBySpellName = function(_, n) for _, a in ipairs(data) do if a.name == n then return a end end end,
    }, { __index = real }))
    AuraUtil.ForEachAura("player", "HELPFUL", nil, function(name) seen[#seen + 1] = name; return name == "B" end)
    local byName = AuraUtil.FindAuraByName("C", "player")
    AuraUtil.ClearDataProvider()
    return table.concat(seen, ","), byName
end, "returned [A,B, C]", "returned [, nil]")

-- AuraUtil.lua, classic_era 1.15.9.71313 and forever 1.60.1.71309: the same C_UnitAuras path on both clients (#402).
helpers("level 9: AuraUtil.ForEachAura walks the character's auras, packed or unpacked, and FindAura stops at the predicate (#402)", function(ctx)
    ctx.character({ auras = { player = { { name = "Fort", spellId = 21562, duration = 30, expires = 130, source = "player" },
        { name = "Curse", spellId = 1, harmful = true, dispelName = "Curse", source = "target" } } } })
    local names, packed, harmful = {}, {}, {}
    AuraUtil.ForEachAura("player", "HELPFUL", nil, function(name, icon, count, dispel, duration) names[#names + 1] = name .. ":" .. tostring(duration) end)
    AuraUtil.ForEachAura("player", "HELPFUL|HARMFUL", nil, function(a) packed[#packed + 1] = a.auraInstanceID .. a.name end, true)
    AuraUtil.ForEachAura("player", "HARMFUL", nil, function(name) harmful[#harmful + 1] = name end)
    local seen
    local n, _, _, dispel = AuraUtil.FindAura(function(arg1, arg2, arg3, name) seen = arg1 .. arg2 .. arg3 .. name; return name == "Curse" end, "player", "HELPFUL|HARMFUL", "a", "b", "c")
    return table.concat(names, ","), table.concat(packed, ","), table.concat(harmful, ","), n, dispel, seen
end, "returned [Fort:30, 1Fort,2Curse, Curse, Curse, Curse, abcCurse]", nil, true)

helpers("level 9: AuraUtil.SetDataProvider swaps the aura source and ClearDataProvider restores C_UnitAuras (#402)", function()
    local fake = { GetAuraDataByAuraInstanceID = function(unit, id) return { name = unit .. id } end,
        GetAuraDataBySpellName = function(_, n) return { name = n .. "!" , points = {} } end }
    AuraUtil.SetDataProvider(fake)
    local viaProvider, byName = AuraUtil.GetAuraDataByAuraInstanceID("player", 7).name, AuraUtil.FindAuraByName("X", "player")
    AuraUtil.ClearDataProvider()
    return viaProvider, byName, AuraUtil.FindAuraByName("X", "player")
end, "returned [player7, X!, nil]", nil, true)

helpers("level 9: AuraUtil compare functions order the player's auras, priority, then id (#402)", function()
    local function sorted(cmp, list) table.sort(list, cmp); local o = {} for _, a in ipairs(list) do o[#o + 1] = a.auraInstanceID end return table.concat(o, "") end
    local function A(id, t) t.auraInstanceID = id; return t end
    local default = sorted(AuraUtil.DefaultAuraCompare, { A(1, {}), A(2, { sourceUnit = "player" }), A(3, { isPriorityAura = true }), A(4, { canApplyAura = true }), A(5, { sourceUnit = "target" }) })
    local big = sorted(AuraUtil.BigDefensiveAuraCompare, { A(1, { sourceUnit = "player", expirationTime = 90 }), A(2, { sourceUnit = "target", expirationTime = 10 }), A(3, { sourceUnit = "target", expirationTime = 50 }), A(4, { sourceUnit = "target", expirationTime = 50 }) })
    local frame = sorted(AuraUtil.UnitFrameDebuffComparator, { A(1, { debuffType = 2 }), A(2, { debuffType = 1, sourceUnit = "target" }), A(3, { debuffType = 1, sourceUnit = "player" }) })
    return default, big, frame
end, "returned [23415, 3421, 321]", nil)

helpers("level 9: AuraUtil.ProcessAura sorts an aura into buff, debuff or dispel and sets its type (#402)", function()
    local T_, U = AuraUtil.AuraUpdateChangedType, AuraUtil.UnitFrameDebuffType
    local boss = { isBossAura = true, isHarmful = true, spellId = 1 }
    local debuff = { isHarmful = true, spellId = 2, sourceUnit = "target" }
    local onlyDispel = { isHarmful = true, spellId = 2 }
    local mine = { isHelpful = true, spellId = 3, sourceUnit = "player", canApplyAura = true }
    local other = { isHelpful = true, spellId = 3, sourceUnit = "target" }
    local raid = { isHarmful = true, isRaid = true, dispelName = "Magic", spellId = 4 }
    return AuraUtil.ProcessAura(nil), AuraUtil.ProcessAura({ isNameplateOnly = true, isHarmful = true }), AuraUtil.ProcessAura(boss), boss.debuffType == U.BossDebuff,
        AuraUtil.ProcessAura(debuff), debuff.debuffType == U.NonBossDebuff, AuraUtil.ProcessAura(onlyDispel, true), AuraUtil.ProcessAura(mine), mine.isBuff,
        AuraUtil.ProcessAura(other), AuraUtil.ProcessAura(debuff, false, false, true), AuraUtil.ProcessAura(raid), raid.debuffType == U.NonBossRaidDebuff,
        AuraUtil.ProcessAura({ isHarmful = true, isRaid = true, dispelName = "Magic" }, false, false, false, true), AuraUtil.IsRoleAura({ isHealerRoleAura = true }),
        T_.Dispel
end, "returned [1, 1, 2, true, 2, true, 1, 3, true, 1, 1, 4, true, 1, true, 4]", nil)

test("level 9: AuraUtil.IsPriorityDebuff names Forbearance for a paladin, and Weakened Soul for a priest on Era only (#402)", function()
    local function f(class)
        return function(ctx)
            ctx.character({ player = { class = class } })
            return AuraUtil.IsPriorityDebuff(25771), AuraUtil.IsPriorityDebuff(6788), AuraUtil.IsPriorityDebuff(1)
        end
    end
    T.eq(ok(9, f("PALADIN"), ERA), "returned [true, false, false]")
    T.eq(ok(9, f("PRIEST"), ERA), "returned [false, true, false]")
    T.eq(ok(9, f("PALADIN"), FOREVER), "returned [true, false, false]")
    T.eq(ok(9, f("PRIEST"), FOREVER), "returned [false, false, false]")
end)

test("level 9: AuraUtil carries the compare functions of each client's source: Era has two and Forever has the sorting set (#402)", function()
    local function f() return AuraUtil.DefaultAuraCompare ~= nil, AuraUtil.ExpirationAuraCompare ~= nil, AuraUtil.NameAuraCompare ~= nil, AuraUtil.GetUnitAuras ~= nil end
    T.eq(ok(9, f, ERA), "returned [true, false, false, false]")
    T.eq(ok(9, f, FOREVER), "returned [true, true, true, true]")
    local function g()
        local function A(id, t) t.auraInstanceID = id; return t end
        local function sorted(cmp, list) table.sort(list, cmp); local o = {} for _, a in ipairs(list) do o[#o + 1] = a.auraInstanceID end return table.concat(o) end
        return sorted(AuraUtil.ExpirationOnlyAuraCompare, { A(1, { expirationTime = 0 }), A(2, { expirationTime = 50 }), A(3, { expirationTime = 20 }) }),
            sorted(AuraUtil.NameOnlyAuraCompare, { A(1, { name = "b" }), A(2, { name = "a" }) }), sorted(AuraUtil.NameAuraCompare, { A(1, { name = "a" }), A(2, { name = "b", sourceUnit = "player" }) }),
            sorted(AuraUtil.AuraInstanceIDOnlyAuraCompare, { A(2, {}), A(1, {}) }), sorted(AuraUtil.ExpirationAuraCompare, { A(1, { expirationTime = 0 }), A(2, { expirationTime = 9 }) })
    end
    T.eq(ok(9, g, FOREVER), "returned [321, 21, 21, 12, 21]")
end)

helpers("level 9: AuraUtil.RefreshAuras shows a button for each aura and hides the rest (#402)", function(ctx)
    ctx.character({ auras = { player = { { name = "Fort", icon = 135987, spellId = 21562, duration = 30, expires = 130 }, { name = "Bad", icon = 1, harmful = true, dispelName = "Magic", duration = 10, expires = 20 } } } })
    local function button(name)
        local b = CreateFrame("Frame", name, UIParent)
        b.icon, b.cd = CreateFrame("Frame", name .. "Icon", UIParent), nil
        b.icon.SetTexture = function(self, t) self.tex = t end
        b.border = CreateFrame("Frame", name .. "Border", UIParent)
        b.border.SetVertexColor = function(self, r, g, bl) self.rgb = { r, g, bl } end
        b:Hide()
        return b
    end
    local frame = CreateFrame("Frame", "AUFrame", UIParent)
    local buffs = { button("AUFrameBuff1"), button("AUFrameBuff2") }
    local debuffs = { button("AUFrameDebuff1"), button("AUFrameDebuff2") }
    buffs[2]:Show()
    debuffs[2]:Show()
    AuraUtil.RefreshAuras(frame, "player", 2, nil, false, true)
    AuraUtil.RefreshAuras(frame, "player", 2, nil, false, false)
    return buffs[1]:IsShown(), buffs[1].icon.tex, buffs[2]:IsShown(), debuffs[1]:IsShown(), debuffs[1].icon.tex, debuffs[1].border.rgb ~= nil, debuffs[2]:IsShown(), frame.debuffTotal, frame.hasDispellable
end, "returned [true, 135987, false, true, 1, true, false, 1, 1]", nil, true)

-- AuraUtil.lua, classic_era 1.15.9.71313 and forever 1.60.1.71309 (#402): the debuff display table, symbol, border and dispel icon helpers.
test("level 9: AuraUtil debuff display helpers follow each client's source: Era colors the border, Forever sets atlases and a dispel icon (#402)", function()
    local function f()
        local fs = { SetText = function(s, t) s.text = t end, Show = function(s) s.shown = true end, Hide = function(s) s.shown = false end }
        AuraUtil.SetAuraSymbol(fs, "Magic")
        local symbolOff = tostring(fs.shown) .. tostring(fs.text)
        SetCVar("colorblindMode", "1")
        AuraUtil.SetAuraSymbol(fs, "Magic")
        local symbolOn = tostring(fs.shown) .. tostring(fs.text == DEBUFF_SYMBOL_MAGIC) .. type(fs.text)
        local border = { SetVertexColor = function(s) s.colored = true end, SetAtlas = function(s, a) s.atlas = a end, Show = function(s) s.shown = true end, Hide = function(s) s.shown = false end }
        AuraUtil.SetAuraBorderAtlas(border, "Magic", true)
        local a = tostring(border.atlas) .. tostring(border.colored)
        border.atlas, border.colored = nil, nil
        AuraUtil.SetAuraBorderAtlas(border, "Unknown", true)
        local b = tostring(border.atlas) .. tostring(border.colored)
        border.atlas = nil
        AuraUtil.SetAuraBorderAtlasFromAura(border, { isHarmful = true, dispelName = "Curse" }, false)
        local c = tostring(border.shown) .. tostring(border.atlas)
        AuraUtil.SetAuraBorderAtlasFromAura(border, { isHarmful = false })
        local t = AuraUtil.GetDebuffDisplayInfoTable()
        SetCVar("colorblindMode", "0")
        return symbolOff, symbolOn, a, b, c, tostring(border.shown), t.Magic.basicAtlas, t.Magic.dispelAtlas, tostring(t.None.dispelAtlas), tostring(t.None.basicAtlas), tostring(t.Magic.dispelIconAtlas), t.Bleed.color == DEBUFF_TYPE_BLEED_COLOR
    end
    T.eq(ok(9, f, ERA), "returned [falsenil, truetruestring, niltrue, niltrue, truenil, false, ui-debuff-border-magic-noicon, ui-debuff-border-magic-icon, nil, ui-debuff-border-default-noicon, nil, true]")
    T.eq(ok(9, f, FOREVER), "returned [falsenil, truetruestring, ui-debuff-border-magic-iconnil, ui-debuff-border-default-noiconnil, trueui-debuff-border-curse-noicon, false, ui-debuff-border-magic-noicon, ui-debuff-border-magic-icon, nil, ui-debuff-border-default-noicon, RaidFrame-Icon-DebuffMagic, true]")
end)

test("level 9: AuraUtil dispel type icons and filter string checks exist on Forever only and follow its source (#402)", function()
    local function f()
        local t = { SetAtlas = function(s, a) s.atlas = a end, SetTexture = function(s, v) s.tex = v; s.atlas = nil end }
        local keep = C_Texture.GetAtlasInfo
        C_Texture.GetAtlasInfo = function(name) if name == "RaidFrame-Icon-DebuffMagic" then return { width = 1, height = 1 } end end
        AuraUtil.SetAuraDispelTypeIcon(t, "Magic")
        local known = tostring(t.atlas)
        t.tex = "unset"
        AuraUtil.SetAuraDispelTypeIcon(t, "None")
        C_Texture.GetAtlasInfo = keep
        local none = tostring(t.atlas) .. tostring(t.tex)
        local v1, v2, v3, v4 = AuraUtil.IsValidFilterString("HELPFUL|PLAYER"), AuraUtil.IsValidFilterString("HARMFUL | !PLAYER ||"), AuraUtil.IsValidFilterString("")
        local bad, why = AuraUtil.IsValidFilterString("HELPFUL|BOGUS")
        local bang, why2 = AuraUtil.IsValidFilterString("HELPFUL|!")
        return AuraUtil.GetAuraDispelTypeIcon("Poison"), tostring(AuraUtil.GetAuraDispelTypeIcon("None")), known, none, v1, v2, v3, bad, why, bang, why2
    end
    T.eq(ok(9, f, FOREVER), "returned [RaidFrame-Icon-DebuffPoison, nil, RaidFrame-Icon-DebuffMagic, nilnil, true, true, true, false, Unknown aura filter component: 'BOGUS', false, A negation prefix ('!') must be followed by a filter component.]")
    T.eq(ok(9, function() return AuraUtil.GetAuraDispelTypeIcon, AuraUtil.SetAuraDispelTypeIcon, AuraUtil.IsValidFilterString, AuraUtil.GetAuraBorderColor end, ERA), "returned [nil, nil, nil, nil]")
end)

test("level 9: AuraUtil.IsBigDefensive asks C_UnitAuras itself, not the data provider, and reads isBigDefensive of the aura first (#402)", function()
    local function f()
        local keep = C_UnitAuras.AuraIsBigDefensive
        C_UnitAuras.AuraIsBigDefensive = function(id) return id == 7 end
        AuraUtil.SetDataProvider({ AuraIsBigDefensive = function() return "provider" end })
        local r = { AuraUtil.IsBigDefensive({ spellId = 7 }), AuraUtil.IsBigDefensive({ spellId = 8 }), AuraUtil.IsBigDefensive({ spellId = 8, isBigDefensive = true }) }
        AuraUtil.ClearDataProvider()
        C_UnitAuras.AuraIsBigDefensive = keep
        return r[1], r[2], r[3]
    end
    T.eq(ok(9, f, ERA), "returned [true, false, true]")
    T.eq(ok(9, f, FOREVER), "returned [true, false, true]")
end)

test("level 9: AuraUtil.RefreshAuras tints the status overlay of a party frame, and only of a party frame (#402)", function()
    local function f(ctx)
        ctx.character({ group = { type = "party", members = { { name = "Anna", class = "PRIEST" } } },
            auras = { party1 = { { name = "Bad", icon = 1, harmful = true, dispelName = "Magic", duration = 10, expires = 20 } },
            player = { { name = "Bad", icon = 1, harmful = true, dispelName = "Magic", duration = 10, expires = 20 } } } })
        local function button(name)
            local b = CreateFrame("Frame", name, UIParent)
            CreateFrame("Frame", name .. "Icon", UIParent).SetTexture = function() end
            CreateFrame("Frame", name .. "Border", UIParent).SetVertexColor = function() end
            return b
        end
        local function frame(name)
            local fr = CreateFrame("Frame", name, UIParent)
            button(name .. "Debuff1")
            local status = CreateFrame("Frame", name .. "Status", UIParent)
            status.SetVertexColor = function(s, r, g, b) s.rgb = r .. "," .. g .. "," .. b end
            return fr, status
        end
        local pf, ps = frame("AUParty")
        local qf, qs = frame("AUPlayer")
        AuraUtil.RefreshAuras(pf, "party1", 1, nil, false, false)
        local untinted = tostring(ps.rgb)
        debuffColor = { r = 1, g = 0.5, b = 0 }
        AuraUtil.RefreshAuras(pf, "party1", 1, nil, false, false)
        AuraUtil.RefreshAuras(qf, "player", 1, nil, false, false)
        local r = tostring(ps.rgb) .. "|" .. tostring(qs.rgb)
        debuffColor = nil
        return untinted, r
    end
    T.eq(ok(9, f, ERA), "returned [nil, 1,0.5,0|nil]")
    T.eq(ok(9, f, FOREVER), "returned [nil, 1,0.5,0|nil]")
end)

helpers("level 9: ItemLocation from a bag slot and an equipment slot", function()
    local bag = ItemLocation:CreateFromBagAndSlot(0, 3)
    local eq = ItemLocation:CreateFromEquipmentSlot(16)
    local empty = ItemLocation:CreateEmpty()
    local b, s = bag:GetBagAndSlot()
    return b, s, bag:IsBagAndSlot(), bag:IsEquipmentSlot(), eq:GetEquipmentSlot(), eq:IsEquipmentSlot(), empty:HasAnyLocation(),
        bag:IsEqualTo(ItemLocation:CreateFromBagAndSlot(0, 3)), bag:IsEqualTo(eq), bag:IsEqualToBagAndSlot(0, 4), bag:IsValid() == true
end, "returned [0, 3, true, false, 16, true, false, true, false, false, false]")

test("chat utility: Forever tabs, mentor channels, discord precedence and channel filters", function()
    T.eq(ok(9, function()
        local u, tab, region = ChatFrameUtil, {}, CreateFrame("Frame")
        u.SetTabAlerting(tab,true)
        u.SetTabAlphas(tab,.9,.2)
        T.eq(u.IsTabAlerting(tab),true)
        T.eq(select(2,u.GetTabAlphas(tab)),.2)
        local anim = {IsPlaying=function(self) return self.on end,PlaySynced=function(self) self.on=true end,
            Stop=function(self) self.on=false end}
        u.StartSyncedFlash(region,anim)
        T.eq(anim.on,true)
        T.eq(region:GetAlpha(),0)
        u.StopFlash(region,anim,false)
        T.eq(region:IsShown(),false)
        GetNumDisplayChannels = function() return 3 end
        GetChannelDisplayInfo = function(i) return "title",false,false,i,nil,i>1 end
        C_ChatInfo.GetChannelRuleset = function() return Enum.ChatChannelRuleset.Mentor end
        C_ChatInfo.GetChannelRulesetForChannelID = C_ChatInfo.GetChannelRuleset
        IsActivePlayerNewcomer = function() return true end
        T.eq(u.GetFirstChannelIDOfChannelMatchingRuleset(Enum.ChatChannelRuleset.Mentor,2),3)
        T.eq(select(2,u.GetNewcomerChatTarget({zoneChannelList={1}})),2)
        T.eq(u.FormatDiscordMessage({fromDiscord=false,hasError=true},"ok"),"ok")
        local failed = u.FormatDiscordMessage({fromDiscord=true,hasError=true,hasAttachment=true},"draft")
        T.eq(failed:find("draft",1,true),nil)
        C_ChatInfo.GetColorForChatType = function() return {r=1,g=0,b=0} end
        return u.GetNameForDiscordMessage({type=Enum.DiscordDisplayNameType.GlobalName,globalName="Guest"})
    end,FOREVER),"returned [|cffff0000Guest|r]")
end)

test("world helpers: Forever ancestor cache, rectangle and world quest filters", function()
    T.eq(ok(9, function()
        local m = MapUtil
        C_Map.GetMapInfo = function(id)
            if id == 9 then return {mapType=Enum.UIMapType.Zone,parentMapID=1550} end
        end
        C_QuestLog.GetBountySetInfoForMapID = function() end
        T.eq(m.IsChildMapCached(9,1550),true)
        T.eq(m.IsChildMapCached(9,1),false)
        T.eq(m.IsOribosMap(1673),true)
        T.eq(m.IsShadowlandsZoneMap(9),true)
        T.eq(m.MapShouldShowWorldQuestFilters(9),true)
        C_Map.GetMapInfo = function() return nil end
        T.eq(m.IsChildMapCached(9,1550),true)
        T.eq(m.IsChildMap(9,1550),false)
        C_Map.GetMapRectOnMap = function(id) if id == 9 then return .1,.5,.5,.9 end end
        T.eq(select("#",m.GetMapCenterOnMap(12,1)),2)
        return m.GetMapCenterOnMap(9,1)
    end, FOREVER), "returned [0.3, 0.7]")
end)

test("world helpers: Forever minimap filters distinguish index and settings proxy", function()
    T.eq(ok(9, function()
        local m, proxy = MinimapUtil, Enum.MinimapTrackingFilter.TrivialQuests
        local changes = {}
        C_Minimap.GetNumTrackingTypes = function() return 3 end
        C_Minimap.GetTrackingFilter = function(i)
            if i > 1 then return {filterID=i == 2 and 999 or proxy} end
        end
        C_Minimap.SetTracking = function(i,set) changes[#changes+1] = i .. tostring(set) end
        Settings.GetSetting = function(key) return key == "PROXY_TRIVIAL_QUEST_FILTERING" end
        Settings.SetValue = function(_,set) changes[#changes+1] = "s"..tostring(set) end
        T.eq(m.GetFilterIndexForFilterID(999),2)
        m.SetTrackingFilterByFilterID(999,true)
        m.SetTrackingFilterByFilterID(998,true)
        m.SetTrackingFilterByFilterID(proxy,false)
        m.SetTrackingFilterByFilterIndex(3,true)
        return table.concat(changes,"/")
    end, FOREVER), "returned [2true/sfalse/strue/3true]")
end)

test("control gaps: Forever input priority, setup once and device connection", function()
    T.eq(ok(9, function(ctx)
        local u, e = InputUtil, Enum.InputDeviceInterfaceType
        C_InputInterfaceStyle.GetCurrentStyle = function() return e.Mkb end
        T.eq(u.IsMKBUIEnabled(), true)
        T.eq(u.IsGamepadUISupported(), C_CVar.GetCVar("InputDeviceInterfaceStyle") ~= nil)
        local log = {}
        local function push(v) log[#log+1] = v end
        u.RegisterForHighPrioInterfaceTransitions("high")
        u.RegisterMKBInit("high", function() push("m") end)
        u.RegisterMKBUninit("high", function() push("-") end)
        u.RegisterGamepadSetup("high", function() push("s") end)
        u.RegisterGamepadInit("high", function() push("g") end)
        u.RegisterForInterfaceTransitions("normal", function() push(".") end)
        local count = 0
        u.RegisterInterfaceTransitionCallback(function() count = count + 1 end)
        u.RegisterGamepadDeviceConnectedCallback(function() push("+") end)
        ctx.fire("GAME_PAD_CONNECTED")
        ctx.fire("INPUT_DEVICE_INTERFACE_TRANSITION", e.Gamepad, e.Mkb)
        ctx.fire("INPUT_DEVICE_INTERFACE_TRANSITION", e.Mkb, e.Gamepad)
        ctx.fire("INPUT_DEVICE_INTERFACE_TRANSITION", e.Gamepad, e.Mkb)
        GetCursorDelta = function() return 12, -4 end
        T.eq(count, 3)
        local scheme = {[e.Gamepad]={Uninit=function(self) self.done = true end}, [e.Mkb]={Init=function(self) self.ready = true end}}
        u:Transition(scheme, e.Mkb, e.Gamepad)
        T.eq(scheme[e.Mkb].ready and scheme[e.Gamepad].done, true)
        local x,y = u.GetCursorDelta({GetEffectiveScale=function() return 2 end})
        T.eq(u.IsMouseOver({IsMouseOver=function(_,a,b,c,d) return d end},1,2,3,4),4)
        return table.concat(log), x, y
    end, FOREVER), "returned [m+-sg.m.-g., 6, -2]")
end)

helpers("level 9: MinimalSliderWithSteppersMixin keeps the value and calls OnValueChanged", function()
    local s = CreateFrame("Frame", nil, UIParent, "MinimalSliderWithSteppersTemplate")
    s:Init(5, 0, 10, 10)
    local got = {}
    s:RegisterCallback(MinimalSliderWithSteppersMixin.Event.OnValueChanged, function(owner, v) got[#got + 1] = v end, s)
    s:SetValue(7)
    s:SetValue(7)
    local lo, hi = s.Slider:GetMinMaxValues()
    return s.Slider:GetValue(), table.concat(got, ","), lo, hi, MinimalSliderWithSteppersMixin.Label.Top
end, "returned [7, 7, 0, 10, 3]")

helpers("level 9: MenuVariants has the shared constants", function()
    return MenuVariants.DisabledHighlightOpacity, type(MenuVariants.GetDefaultMenuMixin())
end, "returned [0.4, table]")

helpers("level 9: DropdownButton:SetupMenu runs the generator with a root description", function()
    local d = CreateFrame("DropdownButton", nil, UIParent)
    d:Hide()
    local order = {}
    d:SetupMenu(function(owner, root)
        order[#order + 1] = owner == d and "owner" or "other"
        root:CreateTitle("Pick")
        root:CreateButton("One", function() end)
    end)
    local shownEarly = #order
    d:GenerateMenu()
    local desc = d:GetMenuDescription()
    return shownEarly, table.concat(order, ","), desc and #desc.elements, d:HasElements(), desc.elements[2].text
end, "returned [0, owner, 2, true, One]")
test("level 9: DropdownButton:SetupMenu runs the generator at once for a shown dropdown", function()
    for _, c in ipairs(HB) do
        T.eq((ok(9, function() local n = 0; CreateFrame("DropdownButton", nil, UIParent):SetupMenu(function() n = n + 1 end); return n end, c[2])), "returned [1]", c[1])
    end
end)
test("level 8: the stubbed helpers keep answering nothing", function()
    T.eq((ok(8, function() return CreateFrame("Frame", "CTL8DD", UIParent).dropDownButtons, UIDropDownMenu_Initialize(CreateFrame("Frame", "CTL8DD2", UIParent), function() end), ItemLocation:CreateFromBagAndSlot(0, 3) end)), "returned [nil, nil]")
end)
-- === end of Blizzard Lua helpers ===

-- === load on demand (feat/l9-lod) === #400
local LOADER = FX .. "L9Loader/L9Loader_Vanilla.toc"
local function lodRun(level)
    local seen
    local r = Runner.run({ toc = LOADER, level = level, steps = { { hook = "t" } } }, { hooks = { t = function(ctx)
        local R = rawget(_G, "L9_LOADER")
        local function s(v) local o = {} for i = 1, #v do o[i] = tostring(v[i]) end return table.concat(o, "/") end
        seen = table.concat({ s(R.first), s(R.second), tostring(R.global), s(R.loaded), s(R.legacy), s(R.plain), s(R.bad), s(R.none),
            tostring(rawget(_G, "L9_LOD_CHILD")), tostring(rawget(_G, "L9_LOD_SELF")), table.concat(rawget(_G, "L9_LOD_EVENTS") or {}, ","),
            tostring(C_AddOns.IsAddOnLoaded("L9LodDep")), tostring(C_AddOns.DoesAddOnExist("L9Lod")) }, " | ")
        return seen
    end } })
    return r, r.steps[#r.steps]
end
test("level 9: LoadAddOn loads a load-on-demand sibling, its dependency first, and fires ADDON_LOADED once", function()
    local r, s = lodRun(9)
    T.ok(s.ok, tostring(s.detail))
    T.eq(s.detail:match("returned %[(.*)%]"),
        "true | true | dep first, 2 | true/true | true | false/NOT_DEMAND_LOADED | false/CORRUPT | false/MISSING | true | true | L9Lod,L9LodChild | true | true")
    local warned = false
    for _, w in ipairs(r.warnings or {}) do if w:find("L9BadLod", 1, true) then warned = true end end
    T.ok(warned, "a compile error in the load-on-demand addon is a run warning")
end)
test("level 8: LoadAddOn loads no load-on-demand addon", function()
    local _, s = lodRun(8)
    T.ok(s.ok, tostring(s.detail))
    T.ok(not s.detail:find("dep first", 1, true) and not s.detail:find("L9LodDep", 1, true), s.detail) -- level 8 answers nothing and loads nothing
    T.eq(rawget(_G, "L9_LOD_CHILD"), nil)
end)
-- === end of load on demand ===

-- fix/l9-regress-loads
test("level 9: getmetatable(f).__index of a census frame is a table of methods (EllesmereUI PixelPerfect)", function()
    local function f()
        local mk = getmetatable(SettingsPanel).__index
        local tx = getmetatable(SettingsPanel:CreateTexture()).__index
        return type(mk), type(tx.SetTexture)
    end
    T.eq(ok(9, f, FOREVER), "returned [table, function]")
    -- #410: the metatable is not protected: a library sets its own (DBM-GUI_DropDownNEW).
    T.eq(ok(9, function()
        local fr = CreateFrame("ItemButton")
        setmetatable(fr, { __index = getmetatable(fr).__index })
        return type(fr.GetFoo), type(fr._x), type(fr.Border)
    end, FOREVER), "returned [function, nil, table]")
end)

test("level 9: hooksecurefunc on a mixin method the child-frame guess took for a frame hooks it (GameMenuFrame.Layout, MoveAny)", function()
    local function f()
        local called = 0
        local ok1 = pcall(hooksecurefunc, GameMenuFrame, "Layout", function() called = called + 1 end)
        local fn = type(GameMenuFrame.Layout)
        GameMenuFrame.Layout(GameMenuFrame)
        return ok1, fn, called
    end
    T.eq(ok(9, f, FOREVER), "returned [true, function, 1]")
    -- a real child frame the addon never read as a method still errors in a hook on a non-function
    T.eq(ok(9, function() return (pcall(hooksecurefunc, {}, "Nope", function() end)) end, FOREVER), "returned [false]")
end)

-- === loop until nil (fix/l9-regress-timeouts) ===
test("level 9: an index-taking function returns nil after the third Era Warrior specialization", function()
    withRealData()
    local _, r = ok(9, function()
        if not GetSpecializationInfoForClassID then return "missing" end
        local n = 0
        while GetSpecializationInfoForClassID(1, n + 1) ~= nil do n = n + 1; if n > 100000 then return "endless" end end
        return n
    end)
    local detail = r.steps[#r.steps].detail
    T.eq(detail, "returned [3]") -- S3 records all three Era Warrior specializations.
end)
-- === end of loop until nil ===

test("level 9: the runner's own work while a load-on-demand addon loads is not charged to the running script (EllesmereUI timer)", function()
    local function work() for i = 1, 3000 do math.floor(i) end end
    local ok1 = H.budgeted(20000, function() work() end)
    T.ok(not ok1, "unpaused work trips a small budget")
    local ok2, err = H.budgeted(20000, function() H.budgetPaused = true; work(); H.budgetPaused = false end)
    T.ok(ok2, tostring(err))
    T.eq(H.budgetPaused, false)
    local r, s = (function()
        local rr = Runner.run({ toc = FOREVER, level = 9, steps = { { hook = "t" } } }, { hooks = { t = function() return C_AddOns.LoadAddOn("Nope") end } })
        return rr, rr.steps[#rr.steps]
    end)()
    T.ok(s.ok, tostring(s.detail))
    T.eq(H.budgetPaused, false)
end)

-- === feat/l9-docobj: documented functions that answer nilable values, tables and objects ===
test("level 9: unit queries answer for the player and for a unit that is not there (docobj)", function()
    local function f()
        return UnitHealthPercent("player"), UnitHealthPercent("target"), UnitPowerPercent("player"), UnitReaction("player", "player"),
            UnitReaction("target", "player") == nil, UnitThreatSituation("player") == nil, UnitCastingDuration("player") == nil,
            UnitChannelDuration("player") == nil, GetRaidTargetIndex("player") == nil, UnitTokenFromGUID(UnitGUID("player")),
            UnitTokenFromGUID("Creature-0") == nil, GetPlayerFacing(), GetXPExhaustion() == nil
    end
    T.eq(ok(9, f, FOREVER), "returned [1, 0, 0, 5, true, true, true, true, true, player, true, 0, true]") -- gap U4: a fresh Warrior has no rage
    T.eq(ok(8, function() return UnitHealthPercent("player") end, FOREVER), "returned []")
end)

-- 1006948: an item no data knows (6948 is in the recordings since feat/bar-capi, so it answers its icon).
test("level 9: the nameplate, range and item lookups answer nil and the list functions answer an empty table (docobj)", function()
    local function f()
        return C_NamePlate.GetNamePlateForUnit("target") == nil, C_Spell.IsSpellInRange(133, "target") == nil,
            C_Item.IsItemInRange(6948, "target") == nil, C_Item.GetItemIconByID(1006948) == 134400, C_Spell.GetSpellCharges(133) == nil,
            #C_NamePlate.GetNamePlates(), #C_GossipInfo.GetOptions(), #C_EquipmentSet.GetEquipmentSetIDs(), #C_Spell.GetSpellPowerCost(133),
            C_UnitAuras.GetPlayerAuraBySpellID(133) == nil, C_QuestLog.GetLogIndexForQuestID(1) == nil
    end
    T.eq(ok(9, f, FOREVER), "returned [true, true, true, true, true, 0, 0, 0, 0, true, true]")
end)

test("level 9: a class colour comes from RAID_CLASS_COLORS and an unknown class has none (docobj)", function()
    local function f()
        local c = C_ClassColor.GetClassColor("DRUID")
        local none = C_ClassColor.GetClassColor("NOTACLASS")
        return c and c.r, c and c.g, none == nil, c and type(c.GetRGB)
    end
    T.eq(ok(9, f, FOREVER), "returned [1, 0.48627451062202, true, function]")
end)

test("level 9: a currency the character never earned has zero quantity (docobj)", function()
    local function f()
        local i = C_CurrencyInfo.GetCurrencyInfo(1792)
        return i.quantity, i.maxQuantity, i.discovered, C_CurrencyInfo.GetCurrencyInfo("x") == nil
    end
    T.eq(ok(9, f, FOREVER), "returned [0, 0, false, true]")
end)

for _, toc in ipairs({ ERA, FOREVER }) do
    local label = "manual duration clock: " .. toc .. " "
    test(label .. "advance, rewind and reset drive only the assigned durations", function()
        T.eq(ok(9, function(ctx)
            local clock, other = C_DurationUtil.CreateManualClock(), C_DurationUtil.CreateManualClock()
            local d = C_DurationUtil.CreateDuration()
            d:SetClock(clock)
            d:SetTimeFromStart(2, 4)
            local initial = W.J(clock:GetTime(), d:GetClock() == clock, d:HasStarted(), d:GetRemainingDuration())
            clock:SetTime(3.5)
            ctx.advance(10)
            local active = W.J(d:GetClockTime(), d:IsActive(), d:GetElapsedDuration(), d:GetRemainingPercent())
            clock:AdvanceTime(2.5)
            local done = W.J(d:HasExpired(), d:GetRemainingDuration())
            clock:RewindTime(1)
            local resumed = W.J(d:IsActive(), d:GetElapsedPercent(), other:GetTime())
            clock:ResetTime()
            return W.J(initial, active, done, resumed, d:GetClockTime(), d:HasStarted())
        end, toc), "returned [0|true|false|4|3.5|true|1.5|0.625|true|0|true|0.75|0|0|false]")
    end)
    test(label .. "copy and assign share time, reset keeps the clock, defaults restore game time", function()
        T.eq(ok(9, function()
            local clock, d = C_DurationUtil.CreateManualClock(), C_DurationUtil.CreateDuration()
            d:SetClock(clock)
            d:SetTimeFromEnd(8, 5)
            local copy, assigned = d:Copy(), C_DurationUtil.CreateDuration()
            assigned:Assign(copy)
            copy:SetTimeSpan(1, 9)
            clock:SetTime(5)
            local shared = W.J(copy:GetClock() == clock, assigned:GetClock() == clock,
                d:GetElapsedDuration(), copy:GetElapsedDuration(), assigned:GetElapsedDuration())
            assigned:Reset()
            local reset = W.J(assigned:IsZero(), assigned:GetClock() == clock)
            assigned:SetTimeSpan(9, 1)
            local reversed = W.J(assigned:IsZero(), assigned:GetRemainingDuration(), assigned:GetClockTime())
            assigned:SetToDefaults()
            d:SetClock(nil)
            return W.J(shared, reset, reversed, assigned:GetClock() == nil, d:GetClock() == nil,
                d:GetClockTime() == GetTime(), copy:GetClockTime(), pcall(d.SetClock, d, {}) == false)
        end, toc), "returned [true|true|2|4|2|true|true|true|0|5|true|true|true|5|true]")
    end)
    test(label .. "detaching a clock restores the paused encounter timer", function()
        T.eq(ok(9, function(ctx)
            local api = C_EncounterTimeline
            local id = api.AddScriptEvent({ spellID = 1, iconFileID = 2, duration = 6 })
            local timer = api.GetEventTimer(id)
            ctx.advance(2)
            api.PauseScriptEvent(id)
            local clock = C_DurationUtil.CreateManualClock()
            clock:SetTime(timer:GetEndTime())
            timer:SetClock(clock)
            local expired = W.J(timer:HasExpired(), timer:GetRemainingDuration(), api.GetEventTimeRemaining(id))
            timer:SetClock(nil)
            return W.J(expired, timer:HasExpired(), timer:GetElapsedDuration())
        end, toc), "returned [true|0|4|false|2]")
    end)
end

test("level 9: a duration object keeps its span, a spell off cooldown has a zero one (docobj)", function()
    local function f()
        local z = C_Spell.GetSpellCooldownDuration(133)
        local dur = C_DurationUtil.CreateDuration()
        local now = GetTime()
        dur:SetTimeFromStart(now - 2, 10)
        local c = dur:Copy()
        return z:IsZero(), z:HasExpired(), z:GetRemainingDuration(), dur:GetTotalDuration(), dur:IsActive(), dur:HasExpired(),
            math.floor(dur:GetRemainingDuration() + 0.5), c:GetTotalDuration(), dur:GetEndTime() - dur:GetStartTime()
    end
    T.eq(ok(9, f, FOREVER), "returned [true, false, 0, 10, true, false, 8, 10, 10]")
end)

test("level 9: the numeric rule formatter, abbreviate config, text binding and heal calculator keep what they are given (docobj)", function()
    local function f()
        local fm = C_StringUtil.CreateNumericRuleFormatter()
        fm:AddBreakpoint({ breakpoint = 1000 })
        local cfg = CreateAbbreviateConfig({ { breakpoint = 1 } })
        local bind = C_DurationUtil.CreateDurationTextBinding()
        bind:SetExpiredText("gone")
        local calc = CreateUnitHealPredictionCalculator()
        calc:SetIncomingHealClampMode(2)
        return #fm:GetBreakpoints(), fm:FormatNumber(5), #cfg:GetAbbreviateNumberData(), bind:GetExpiredText(), bind:IsEnabled(),
            calc:GetIncomingHealClampMode(), calc:GetTotalIncomingHeals(), calc:HasSecretValues(), bind.NotAMethod == nil
    end
    T.eq(ok(9, f, FOREVER), "returned [1, 5, 1, gone, false, 2, 0, false, true]")
end)

test("level 9: a loop over the answered idle functions ends (docobj)", function()
    T.eq(ok(9, function() return IsKeyDown and IsKeyDown("A"), C_PlayerInfo.IsConnected and C_PlayerInfo.IsConnected("x") end, FOREVER),
        "returned [false, false]")
end)

-- ===== fix/l9-405: XML and region engine semantics (#405) =====
local X405 = FX .. "L9Xml405/L9Xml405_Vanilla.toc"

test("#405 level 9: a virtual root's parentArray, hidden and parentKey reach an instance that does not set them", function()
    local function f()
        local h = L9Host
        return #h.Layouts, h.Layouts[1]:IsShown(), h.Layouts[2]:IsShown(), type(h.Keyed), type(h.Own), h.Keyed ~= h.Own
    end
    T.eq(ok(9, f, X405), "returned [2, false, true, table, table, true]")
    local function g() return L9Host.Layouts, L9Host.Keyed end
    T.eq(ok(8, g, X405), "returned [nil, nil]")
end)

test("#1037 level 9: a hidden template takes effect before child and parent OnLoad", function()
    T.eq(ok(9, function()
        local f = CreateFrame("Frame", "$parentNamedPanel", UIParent, "L9HiddenPanel")
        local before = f.Child.hides or 0
        f.Child:Show()
        f:Hide()
        return f.Child.namedAtLoad, f.Child.visibleAtLoad, f.shownAtLoad, before, f.Child.hides
    end, X405), "returned [true, false, false, 0, 1]")
end)

test("#405 level 9: template sizes inherit each axis for Lua frames", function()
    local function f()
        local frame = CreateFrame("Frame", nil, UIParent, "L9TallTemplate")
        return frame:GetWidth(), frame:GetHeight()
    end
    T.eq(ok(8, f, X405), "returned [0, 0]")
    T.eq(ok(9, f, X405), "returned [48, 60]")
    T.eq(ok(9, function() return L9Host.Sized:GetWidth(), L9Host.Sized:GetHeight() end, X405), "returned [72, 60]")
end)

test("#405 level 9: a Lua CreateFrame with a template applies the template's parentArray to the parent", function()
    local function f()
        local p = CreateFrame("Frame")
        CreateFrame("Frame", nil, p, "L9RootTemplate")
        return p.Layouts and #p.Layouts, p.Layouts and p.Layouts[1]:IsShown()
    end
    T.eq(ok(9, f, X405), "returned [1, false]")
    T.eq(ok(8, f, X405), "returned [nil, nil]")
end)

test("#405 level 9: element and attribute names are read without regard to case, and DropdownButton is a Button", function()
    local function f()
        local h = L9Host
        return type(h.Lower), type(h.Lowers) == "table" and #h.Lowers, type(h.Menu), h.Menu and h.Menu:IsObjectType("Button")
    end
    T.eq(ok(9, f, X405), "returned [table, 1, table, true]")
    T.eq(ok(8, f, X405), "returned [function, false, nil, nil]")
end)

test("#405 level 9: a named texture or font string is a global with $parent filled in; level 8 sets none", function()
    local function f()
        local p = CreateFrame("Frame", "L9Named")
        local fs = p:CreateFontString("$parentText")
        local tx = p:CreateTexture("L9Tex")
        local mk = p:CreateMaskTexture("$parentMask")
        return L9NamedText == fs, fs:GetName(), L9Tex == tx, L9NamedMask == mk, tx:GetObjectType(), mk:GetObjectType()
    end
    T.eq(ok(9, f), "returned [true, L9NamedText, true, true, Texture, MaskTexture]")
    T.eq(ok(8, function() local p = CreateFrame("Frame", "L9Named"); p:CreateFontString("$parentText"); return L9NamedText end), "returned [nil]")
end)

test("#405 level 9: an EditBox has a text font string and a caret texture; level 8 has none", function()
    local function f()
        local eb = CreateFrame("EditBox")
        local a, b = eb:GetRegions()
        return eb:GetNumRegions(), a and a:GetObjectType(), b and b:GetObjectType()
    end
    T.eq(ok(9, f), "returned [2, FontString, Texture]")
    T.eq(ok(8, f), "returned [0, nil, nil]")
end)
-- === census frames of measured kind (fix/l9-410) === #410
test("fix/l9-410 level 9: a census tooltip has the tooltip model and a census frame has its widget type", function()
    local f = function()
        return type(ItemRefTooltip:NumLines()), ItemRefTooltip:GetObjectType(), type(PlayerFrame.healthBar), type(PlayerFrame._textOverlay),
            type(PlayerFrame.SetAlpha), type(PlayerFrame.UpdateSomething)
    end
    T.eq(ok(9, f, FOREVER), "returned [number, GameTooltip, nil, nil, function, function]")
    T.ok(ok(8, function() return type(PlayerFrame.healthBar) end, FOREVER):find("function", 1, true), "level 8 keeps the stub")
end)

test("fix/l9-410 level 9: a frame of unknown kind answers a function for a method-shaped key only", function()
    T.eq(ok(9, function()
        local f = CreateFrame("ItemButton")
        return type(f.count), type(f._x), type(f:GetFoo()), type(f.UpdateFoo), type(f.Border)
    end, FOREVER), "returned [nil, nil, table, function, table]")
end)
test("fix/l9-410 level 9: Minimap, a type the census lists with no method, keeps the Frame methods", function()
    T.eq(ok(9, function() return type(Minimap.SetScript), type(Minimap.HookScript), type(Minimap._x) end, FOREVER), "returned [function, function, nil]")
end)

test("fix/l9-410 level 9: a census Frame has no method of another widget type (FriendsTooltip:NumLines)", function()
    T.eq(ok(9, function() return type(FriendsTooltip.NumLines), type(FriendsTooltip.UpdateFoo), type(FriendsTooltip.SetAlpha) end, FOREVER),
        "returned [nil, function, function]")
end)

test("fix/l9-410: a registered settings category has SettingsCategoryMixin's methods", function()
    local function f()
        local c = Settings.RegisterCanvasLayoutCategory(CreateFrame("Frame"), "Spoken")
        c:SetExpanded(true)
        local sub = Settings.RegisterCanvasLayoutSubcategory(c, CreateFrame("Frame"), "Page")
        local v = Settings.RegisterVerticalLayoutCategory("V")
        v:SetShouldSortAlphabetically(true)
        return c:IsExpanded(), sub:HasParentCategory(), c:HasSubcategories(), v:ShouldSortAlphabetically(), c:GetOrder() == c:GetID(),
            sub:GetQualifiedName() ~= nil, c:CreateSubcategory("X"):GetParentCategory() == c
    end
    T.eq(ok(9, f, FOREVER), "returned [true, true, true, true, true, true, true]")
    T.eq(ok(9, f, ERA), "returned [true, true, true, true, true, false, true]") -- Era: no SETTINGS_SUBCATEGORY_FMT, no value (gap W21)
end)

test("level 9: a subcategory's qualified name is Child (Parent) on Forever and no value on Era (measured, gap W21)", function()
    local function f()
        local c = Settings.RegisterVerticalLayoutCategory("CTProbe Parent")
        local sub = c:CreateSubcategory("CTProbe Child")
        return select("#", sub:GetQualifiedName()), sub:GetQualifiedName(), c:GetQualifiedName()
    end
    T.eq(ok(9, f, FOREVER), "returned [1, CTProbe Child (CTProbe Parent), CTProbe Parent]")
    T.eq(ok(9, f, ERA), "returned [0, nil, CTProbe Parent]")
end)
test("fix/l9-410 level 9: a walk down a same-named key ends (frame.NineSlice.NineSlice)", function()
    T.eq(ok(9, function()
        local f, n = FriendsTooltip, 0
        while f.NineSlice and n < 50 do f = f.NineSlice; n = n + 1 end
        return n < 50
    end, FOREVER), "returned [true]")
end)
test("fix/l9-410 level 9: a ScrollBox answers its values (ScrollBox.lua)", function()
    local function f()
        local sb = CreateFrame("Frame", nil, UIParent, "WowScrollBoxList")
        local a, b = sb:CalculateEdgeFade()
        local before = sb:HasScrollableExtent()
        local ok1, err = pcall(sb.SetDataProvider, sb, CreateDataProvider({ 1 }))
        local view = CreateScrollBoxListLinearView(1, 2, 3, 4, 0)
        view:SetElementExtent(24)
        view:SetElementInitializer("Frame", function() end)
        sb:Init(view)
        sb:SetDataProvider(CreateDataProvider({ "a", "b", "c" }))
        sb:ScrollToEnd()
        local p1 = sb:GetScrollPercentage()
        local c, d = sb:CalculateEdgeFade()
        sb:ScrollToBegin()
        return a, b, before, ok1, sb:GetVisibleExtentPercentage(), sb:GetDerivedScrollRange(), sb:GetDerivedExtent(), p1, c, d,
            sb:GetDataProviderSize(), sb:FindElementDataByPredicate(function(v) return v == "b" end), sb:GetScrollPercentage(),
            sb:GetTopPadding(), sb:GetRightPadding(), sb:HasEdgeFade(), sb:GetDataProvider():GetSize()
    end
    T.eq(ok(9, f, FOREVER), "returned [0, 1, false, false, 0, 75, 75, 1, 1, 0, 3, b, 0, 1, 4, false, 3]")
end)
test("fix/l9-410 level 9: a child key named ScrollBox has the ScrollBox methods", function()
    T.eq(ok(9, function()
        local sb = SettingsPanel.Container.SettingsList.ScrollBox
        return sb:CalculateEdgeFade()
    end, FOREVER), "returned [0, 1]")
end)
test("fix/l9-410 level 9: a chat frame has the font methods, a ScrollBar has its getters, a CloseButton key is a frame", function()
    T.eq(ok(9, function()
        local sb = SettingsPanel.Container.SettingsList.ScrollBar
        local c = SettingsPanel.Container
        return type(ChatFrame1.SetFont), sb:GetVisibleExtentPercentage(), sb:GetScrollPercentage(), sb:HasScrollableExtent(),
            type(c.CloseButton), type(c.ShowText), type(c.SetTitle), WorldMapFrame.questLogWidth
    end, FOREVER), "returned [function, 0, 0, false, table, table, table, 333]")
end)

test("fix/l9-410 level 9: a number getter answers 0; a stub frame is no number", function()
    T.eq(ok(9, function()
        local frame = CreateFrame("ItemButton")
        local v = frame:UpdateSomething()
        return frame:GetSettingValue(3) > 0, frame:GetValidFrameLevel("X") + 1, type(frame:GetWidth()), (pcall(function() return v + 1 end))
    end, FOREVER), "returned [false, 1, number, false]")
end)
test("fix/l9-410 level 9: a ScrollingMessageFrame and a chat frame keep ScrollingMessageFrameMixin's values", function()
    T.eq(ok(9, function()
        local m = CreateFrame("ScrollingMessageFrame")
        m:SetFading(false); m:SetMaxLines(50); m:SetTimeVisible(12)
        local c = ChatFrame2
        c:SetFading(true); c:SetFadeDuration(3)
        return m:GetFading(), m:GetMaxLines(), m:GetTimeVisible(), c:GetFading(), c:GetFadeDuration(), c:GetNumMessages(), type(c.AtBottom)
    end, FOREVER), "returned [false, 50, 12, true, 3, 0, function]")
    T.eq(ok(8, function() return type(CreateFrame("ScrollingMessageFrame").SetFading) end, FOREVER), "returned [nil]")
end)
-- === end of census frames of measured kind ===

-- ===== #407: typed arrays, spec groups, loaded item names (branch fix/l9-407) =====

test("#407 level 9: a documented non-nilable list defaults to a fresh empty table without a provider", function()
    local path = "C_PartyInfo.GetAvailableLootMethods"
    local returns, args, arrays = H.functionReturns("forever")
    local stub = function() end
    H.stub(_G, "C_PartyInfo", { GetAvailableLootMethods = stub })
    dofile("tests/fake_typed.lua")({ generated = { [path] = stub } }, { [path] = returns[path] }, args, arrays)
    local first = C_PartyInfo.GetAvailableLootMethods()
    T.same(first, {})
    first[1] = "x"
    T.same(C_PartyInfo.GetAvailableLootMethods(), {})
end)

test("#407 level 9: the loot provider returns independent method lists, level 8 answers nothing", function()
    T.eq(ok(9, function()
        local m = Enum.LootMethod
        local expected = { m.Freeforall, m.Roundrobin, m.Masterlooter, m.Group, m.Needbeforegreed }
        local first = C_PartyInfo.GetAvailableLootMethods()
        T.same(first, expected)
        first[1] = "x"
        T.same(C_PartyInfo.GetAvailableLootMethods(), expected)
        return #expected
    end, FOREVER), "returned [5]")
    T.eq(ok(8, function() return C_PartyInfo.GetAvailableLootMethods() end, FOREVER), "returned []")
end)

test("#407 level 9: GetNumSpecGroups and GetActiveSpecGroup answer 1 where the client has them", function()
    local function f() return GetNumSpecGroups and GetNumSpecGroups(), C_SpecializationInfo.GetActiveSpecGroup() end
    T.eq(ok(9, f, FOREVER), "returned [1, 1]")
    T.eq(ok(8, function() return GetNumSpecGroups and GetNumSpecGroups() end, FOREVER), "returned [nil]")
end)

test("#407 level 9: after Item:ContinueOnItemLoad a loaded item has a name, before it has none", function()
    local function f(ctx)
        local before = C_Item.GetItemNameByID(1006948)
        local item = Item:CreateFromItemID(1006948)
        local called
        item:ContinueOnItemLoad(function() called = C_Item.GetItemNameByID(1006948) end)
        ctx.advance(0)
        local name = C_Item.GetItemNameByID(1006948)
        return before, called, name, C_Item.GetItemNameByID(424242)
    end
    T.eq(ok(9, f, FOREVER), "returned [nil, Item 1006948, Item 1006948, nil]")
    T.eq(ok(8, function(ctx)
        Item:CreateFromItemID(1006948):ContinueOnItemLoad(function() end); ctx.advance(0); return C_Item.GetItemNameByID(1006948)
    end, FOREVER), "returned []")
    local function g(ctx)
        Item:CreateFromItemID(1006948):ContinueOnItemLoad(function() end); ctx.advance(0)
        return (GetItemInfo(1006948)), (GetItemInfo(6948))
    end
    T.eq(ok(9, g, ERA), "returned [Item 1006948, Hearthstone]") -- a recorded item has its measured name
end)

test("#407 function-returns.json lists the documented arrays, and an older file without the key still loads", function()
    local _, _, arrays = H.functionReturns("forever")
    T.same(arrays["C_PartyInfo.GetAvailableLootMethods"], { 1 })
    local st, calls = { generated = {} }, nil
    rawset(_G, "C_Fake", { Rows = function() end }); st.generated["C_Fake.Rows"] = C_Fake.Rows
    T.finally(function() rawset(_G, "C_Fake", nil) end)
    local paths = dofile("tests/fake_typed.lua")(st, { ["C_Fake.Rows"] = { { "table", false, "struct" } } }, nil, nil)
    T.eq(#paths, 0, "no arrays key: a table stays nil")
end)

test("#405 level 9: a file an XML names is looked for from the addon folder when it is not beside the XML; level 8 skips it", function()
    local function f() return L9FromAddonRoot end
    local ROOTTOC = FX .. "L9Xml405/L9Xml405Root_Vanilla.toc"
    T.eq(ok(9, f, ROOTTOC), "returned [true]")
    T.eq(ok(8, f, ROOTTOC), "returned [nil]")
end)

test("#405 level 9: CreateScrollBoxListGridView keeps stride, padding and spacing; SetStrideExtent checks its argument", function()
    local function f()
        local v = CreateScrollBoxListGridView(3, 1, 2, 3, 4, 5, 6)
        v:SetElementInitializer("X", function() end)
        local bad = pcall(v.SetStrideExtent, v, 0)
        v:SetStrideExtent(40)
        return v:GetStride(), v:GetStrideExtent(), v:GetHorizontalSpacing(), v:GetVerticalSpacing(), bad, v:GetPadding().top
    end
    T.eq(ok(9, f), "returned [3, 40, 5, 6, false, 1]")
end)

test("#405 level 9: ScrollUtil drag behaviors keep what is set; there is no grid drag function", function()
    local function f()
        local sb = CreateFrame("Frame")
        local d = ScrollUtil.InitDefaultLinearDragBehavior(sb)
        d:SetReorderable(true)
        d:SetAreaIntersectMargin(4)
        local tree = ScrollUtil.InitDefaultTreeDragBehavior(sb)
        ScrollUtil.AddInitializedFrameCallback(sb, function() end, sb)
        return d:GetReorderable(), d:GetAreaIntersectMargin(), tree:GetAreaIntersectMargin(), ScrollUtil.InitDefaultGridDragBehavior
    end
    T.eq(ok(9, f), "returned [true, 4, 5, nil]")
end)

test("calendar records: create, edit, discard, move, copy and remove retain identity across displayed months", function()
    local function f(ctx)
        ctx.state({ calendar = { year = 2027, month = 12 } })
        local c = C_Calendar
        c.CreatePlayerEvent()
        c.EventSetTitle("Raid")
        c.EventSetDate(12, 31, 2027)
        c.EventSetTime(19, 30)
        c.EventSetType(0)
        local add = c.CanAddEvent()
        c.AddEvent()
        local id = c.GetDayEvent(0, 31, 1).eventID
        c.OpenEvent(0, 31, 1)
        c.EventSetTitle("Discard")
        c.CloseEvent()
        c.OpenEvent(0, 31, 1)
        local title = c.GetEventInfo().title
        c.EventSetDate(1, 1, 2028)
        c.EventSetDescription("Bring food")
        local dirty = c.EventHaveSettingsChanged()
        c.UpdateEvent()
        c.SetMonth(1)
        local loc = c.GetEventIndexInfo(id, 0, 1)
        c.ContextMenuSelectEvent(0, 1, loc.eventIndex)
        c.ContextMenuEventCopy()
        c.ContextMenuEventPaste(0, 2)
        local clone = c.GetDayEvent(0, 2, 1)
        c.ContextMenuEventRemove()
        return add, title, dirty, loc.monthDay, c.GetNumDayEvents(-1, 31), c.GetNumDayEvents(0, 1),
            clone.eventID ~= id, clone.startTime.hour, c.OpenEvent(0, 2, 1), c.GetEventInfo().description
    end
    for _, c in ipairs({ ERA, FOREVER }) do T.eq(ok(9, f, c), "returned [true, Raid, true, 1, 0, 0, true, 19, true, Bring food]") end
end)

test("calendar records: open and context selections are independent and invite responses update pending counts", function()
    local function f(ctx)
        ctx.state({ calendar = { year = 2027, month = 3, days = { ["2027-03-05"] = {
            { event = { eventID = 11, calendarType = "PLAYER", title = "First", inviteStatus = 0 } },
            { event = { eventID = 12, calendarType = "PLAYER", title = "Second", inviteStatus = 0 } } } } } })
        local c = C_Calendar
        c.OpenEvent(0, 5, 1)
        c.EventSetTitle("Denied")
        c.ContextMenuSelectEvent(0, 5, 2)
        local count = c.GetNumPendingInvites()
        c.ContextMenuInviteTentative()
        local nextInvite = c.GetFirstPendingInvite(0, 5)
        c.EventAvailable()
        local details = c.GetEventInfo()
        details.title = "Detached"
        return count, nextInvite, c.GetNumPendingInvites(), c.GetEventInfo().title, c.GetEventIndex().eventIndex,
            c.ContextMenuGetEventIndex().eventIndex, c.GetDayEvent(0, 5, 2).inviteStatus, c.EventHasPendingInvite(), c.EventCanEdit()
    end
    for _, c in ipairs({ ERA, FOREVER }) do T.eq(ok(9, f, c), "returned [2, 1, 0, First, 1, 2, 8, false, false]") end
end)

test("calendar records: filter roster, deduplicate and sort invites, preserve selected invite, query club events", function()
    local function f(ctx)
        ctx.state({ calendar = { year = 2027, month = 1, communities = { [42] = {
            { name = "Ann", guid = "A", level = 60, rankOrder = 1 }, { name = "Kid", level = 10, rankOrder = 1 } } } } })
        local c = C_Calendar
        c.SetNextClubId(42)
        c.CreateCommunitySignUpEvent()
        c.EventSetClubId(c.GetNextClubId())
        c.EventSetTitle("Run")
        c.EventSetDate(1, 10, 2027)
        c.EventSetTime(15, 0)
        c.EventInvite("Zed")
        c.EventInvite("zed")
        c.EventSelectInvite(1)
        c.MassInviteCommunity(42, 50, 60, 2)
        c.EventSortInvites("name", false)
        c.EventSetModerator(1)
        c.EventSetInviteStatus(1, 3)
        local n, index, row = c.GetNumInvites(), c.EventGetSelectedInvite(), c.EventGetInvite(1)
        c.EventRemoveInviteByGuid("A")
        local selected = c.EventGetSelectedInvite()
        c.AddEvent()
        local events = c.GetClubCalendarEvents(42, { year = 2027, month = 1, monthDay = 10 }, { year = 2027, month = 1, monthDay = 11 })
        return n, index, row.name, row.modStatus, row.inviteStatus, selected, #events, events[1].title
    end
    for _, c in ipairs({ ERA, FOREVER }) do T.eq(ok(9, f, c), "returned [2, 2, Ann, MODERATOR, 3, 1, 1, Run]") end
end)

test("#405 level 9: C_Calendar answers the month SetAbsMonth names, with no events; GetNumPetSources is a count", function()
    local function f()
        C_Calendar.SetAbsMonth(2, 2024)
        local m, n = C_Calendar.GetMonthInfo(), C_Calendar.GetMonthInfo(1)
        return m.month, m.year, m.numDays, m.firstWeekday, n.month, n.numDays, C_Calendar.GetNumDayEvents(0, 1), C_PetJournal.GetNumPetSources()
    end
    T.eq(ok(9, f), "returned [2, 2024, 29, 5, 3, 31, 0, 12]") -- gap I16: 12 pet sources measured on both clients
    T.eq(ok(8, function() return C_Calendar.GetMonthInfo() end), "returned []")
end)
-- === fix/l9-409: errors that reach the error handler ===
test("an error that reaches the default handler is a warning at every level, and the step still passes (#409)", function()
    for _, lv in ipairs({ 5, 8, 9 }) do
        local r, s = at(lv, function()
            xpcall(function() error("boom409", 0) end, geterrorhandler())
            xpcall(function() error("viaxpcall409", 0) end, geterrorhandler())
            if lv == 9 then CallErrorHandler("called409") end
        end)
        local w = handled(r)
        if lv < 9 then T.eq(#w, 0, "level " .. lv .. " keeps main's report: no handler warning")
        else
            T.ok(#w >= 2, "level " .. lv .. ": " .. #w)
            T.ok(table.concat(w, "\n"):find("viaxpcall409", 1, true), "xpcall")
        end
    end
end)
test("CallErrorHandler calls the current handler; an addon's own handler gets it and nothing is warned (#409)", function()
    local seen
    local r, s = at(9, function() seterrorhandler(function(e) seen = e; return "h" end); return CallErrorHandler("mine409") end)
    T.eq(seen, "mine409")
    T.eq(#handled(r), 0)
    T.ok(s.ok, tostring(s.detail))
end)
-- === end of fix/l9-409 ===

-- === fix/l9-409 (cont.): secure handlers (#408) and template children of an intrinsic type ===
test("level 9: a SecureHandler*Template frame has SetFrameRef, Execute, WrapScript and UnwrapScript; level 8 keeps none (#408)", function()
    local function f()
        local a = CreateFrame("Frame", "CT408A", UIParent, "SecureHandlerStateTemplate")
        local b = CreateFrame("Button", "CT408B", UIParent, "SecureActionButtonTemplate")
        a:SetFrameRef("other", b)
        a:Execute([[ local o = self:GetFrameRef("other"); o:SetAttribute("hit", "x"); count = (count or 0) + 1; seen = count ]])
        a:Execute([[ owner:SetAttribute("count", count) ]])
        a:SetAttribute("_onstate-foo", [[ self:SetAttribute("seen", newstate .. stateid) ]])
        a:SetAttribute("state-foo", "on")
        a:WrapScript(b, "OnClick", [[ return false ]], [[ owner:SetAttribute("post", message) ]])
        local clicked = 0
        local h, pre = a:UnwrapScript(b, "OnClick")
        return tostring(b:GetAttribute("hit")), a:GetAttribute("seen"), a:GetAttribute("count"), h == nil and "nowrap" or "wrapped"
    end
    local d9, r9 = ok(9, f, FOREVER)
    T.eq(d9, "returned [x, onfoo, 1, wrapped]")
    T.eq(#handled(r9), 0)
    local _, s8 = at(8, f, FOREVER)
    T.ok(not s8.ok and tostring(s8.detail):find("SetFrameRef", 1, true), tostring(s8.detail))
end)

test("level 9: a wrapped click runs the pre snippet, can block the handler, and an unwrap restores it (#408)", function()
    local d = ok(9, function()
        local a = CreateFrame("Frame", "CT408H", UIParent, "SecureHandlerBaseTemplate")
        local b = CreateFrame("Button", "CT408C", UIParent, "SecureActionButtonTemplate")
        local ran = 0
        b:SetScript("OnClick", function() ran = ran + 1 end)
        a:WrapScript(b, "OnClick", [[ if button == "RightButton" then return false end ]])
        b:GetScript("OnClick")(b, "LeftButton", false)
        b:GetScript("OnClick")(b, "RightButton", false)
        local header, pre = a:UnwrapScript(b, "OnClick")
        b:GetScript("OnClick")(b, "RightButton", false)
        return ran, header == a, pre ~= nil
    end, FOREVER)
    T.eq(d, "returned [2, true, true]")
end)

test("level 9: a snippet error goes to the error handler as a warning and the caller goes on (#408)", function()
    local d, r = ok(9, function()
        local a = CreateFrame("Frame", "CT408E", UIParent, "SecureHandlerBaseTemplate")
        a:Execute([[ nosuchfunction() ]])
        return "went on"
    end, FOREVER)
    T.eq(d, "returned [went on]")
    T.eq(#handled(r), 1)
end)

test("level 9: SetFrameRef is refused in combat and for a frame that is no frame (#408)", function()
    local d = ok(9, function()
        local a = CreateFrame("Frame", "CT408F", UIParent, "SecureHandlerBaseTemplate")
        local ok1, e1 = pcall(a.SetFrameRef, a, "x", "notaframe")
        return tostring(ok1), tostring(e1):find("Invalid reference frame", 1, true) and "invalid" or tostring(e1)
    end, FOREVER)
    T.eq(d, "returned [false, invalid]")
end)

test("level 9: SetAttributeNoHandler sets the attribute and runs no script (#408)", function()
    local d = ok(9, function()
        local f = CreateFrame("Frame", "CT408N", UIParent)
        local n = 0
        f:SetScript("OnAttributeChanged", function() n = n + 1 end)
        f:SetAttributeNoHandler("k", 5)
        return f:GetAttribute("k"), n
    end, FOREVER)
    T.eq(d, "returned [5, 0]")
end)

test("level 9: UIDropDownMenuTemplate has its Button child; level 8 keeps the old entry (#408)", function()
    local function f()
        CreateFrame("Frame", "CT408D", UIParent, "UIDropDownMenuTemplate")
        local b = _G.CT408DButton
        return b ~= nil and b.GetObjectType ~= nil, b and b:GetObjectType()
    end
    local d9 = ok(9, f, FOREVER)
    T.ok(d9:find("true", 1, true), d9)
    local _, s8 = at(8, f, FOREVER)
    T.ok(s8.ok and tostring(s8.detail):find("returned [false", 1, true), tostring(s8.detail))
end)
-- === end of fix/l9-409 (cont.) ===
-- === feat/l9-undoc: undocumented globals (wiki signatures, tools/clients/undocumented-returns.json) ===
for _, toc in ipairs({ ERA, FOREVER }) do
    test("duel requests: " .. toc .. " outgoing action, incoming decision and finish", function()
        T.eq(ok(9, function(ctx)
            local requested, finished
            local frame = CreateFrame("Frame")
            frame:RegisterEvent("DUEL_REQUESTED")
            frame:RegisterEvent("DUEL_FINISHED")
            frame:SetScript("OnEvent", function(_, event, name)
                if event == "DUEL_REQUESTED" then requested = name else finished = (finished or 0) + 1 end
            end)

            StartDuel("target", true, true)
            local outgoing = ctx.state().duel
            assert(outgoing and outgoing.target == "target" and outgoing.exactMatch and outgoing.toTheDeath)
            StartDuel("Other")
            AcceptDuel()
            ctx.advance(0)
            assert(ctx.state().duel.target == "target" and not ctx.state().duel.accepted and requested == nil)
            ForfeitDuel()
            assert(ctx.state().duel == nil)
            StartDuel("")
            assert(ctx.state().duel.target == "target")
            CancelDuel()
            assert(ctx.state().duel == nil)

            ctx.state({ duel = { name = "Scout" } })
            assert(requested == "Scout" and ctx.state().duel.name == "Scout")
            CancelDuel()
            assert(ctx.state().duel == nil)

            ctx.state({ duel = { name = "Scout" } })
            AcceptDuel()
            CancelDuel()
            assert(ctx.state().duel.accepted)
            ForfeitDuel()
            ctx.advance(0)
            assert(ctx.state().duel == nil and finished == 1)

            ctx.state({ duel = { name = "Scout" } })
            ctx.state({ duel = false })
            return ctx.state().duel == nil, finished
        end, toc), "returned [true, 2]")
    end)
end

test("level 9: an undocumented number answers its typed default, level 8 answers nothing (feat/l9-undoc)", function()
    local function f() return GetParryChance(), GetCritChance() end
    T.eq(ok(9, f), "returned [0, 0]")
    T.eq(ok(8, f), "returned [nil]")
end)

test("level 9: an answer with no values is marked defaulted (feat/l9-undoc)", function()
    local detail, r = ok(9, function() return GetItemLevelColor() end, FOREVER)
    T.eq(detail, "returned []")
    local found
    for _, e in ipairs(r.emptyCalls or {}) do if e.name == "GetItemLevelColor" then found = e end end
    T.ok(found and found.defaulted, "defaulted entry")
end)

test("level 9: an undocumented lookup by index or by id stays a stub, so a loop that reads until nil ends (feat/l9-undoc)", function()
    T.eq(ok(9, function() return GetLootSlotLink(1), GetAchievementInfo and GetAchievementInfo(5) end), "returned [nil, nil]")
end)

test("level 9: a naked idle character has no gear, no auras, no quests, no form and no gold (feat/l9-undoc)", function()
    local function f()
        return GetInventoryItemLink("player", 16), GetInventoryItemID("player", 16), GetInventoryItemTexture("player", 16),
            UnitAura("player", 1), GetNumQuestLogEntries(), GetShapeshiftForm(), GetNumShapeshiftForms(), GetMoney()
    end
    T.eq(ok(9, f), "returned [nil, nil, nil, nil, 0, 0, 0, 0]")
end)

test("level 9: CombatLogGetCurrentEventInfo answers the payload of the last combat log event a hook fired (feat/l9-undoc)", function()
    local function f(ctx)
        local before = { CombatLogGetCurrentEventInfo() }
        ctx.fire("COMBAT_LOG_EVENT_UNFILTERED", 1, "SPELL_DAMAGE", false, "guid")
        local a, b, c, d = CombatLogGetCurrentEventInfo()
        return #before, a, b, c, d
    end
    T.eq(ok(9, f), "returned [0, 1, SPELL_DAMAGE, false, guid]")
end)

test("level 9: an undocumented nilable value stays nil: the first return of UnitSelectionColor is a number, a link is not (feat/l9-undoc)", function()
    T.eq(ok(9, function() return UnitSelectionColor("player") end), "returned [0, 0, 1, 1]") -- the measured Era answer (tools/clients/measured-values.json)
end)

test("the undocumented data has the raid profile, chat window position and static constants globals, each answered as nothing (#413)", function()
    for _, client in ipairs({ "era", "forever" }) do
        local u = H.undocumentedReturns(client)
        for _, name in ipairs({ "SetRaidProfileOption", "SetRaidProfileSavedPosition", "SetChatWindowSavedPosition", "SetChatWindowSavedDimensions", "RegisterStaticConstants" }) do
            T.ok(u.voids[name], client .. " " .. name .. " is a void")
        end
    end
    local f = function()
        SetChatWindowSavedPosition(1, "TOPLEFT", 0, 0); SetChatWindowSavedDimensions(1, 400, 120); SetRaidProfileOption("Primary", "keepGroupsTogether", true)
        SetRaidProfileSavedPosition("Primary", false, "TOP", 0, "BOTTOM", 0); RegisterStaticConstants({})
        return "done"
    end
    T.eq(ok(9, f), "returned [done]")
end)

test("the undocumented data file matches both achievement comparison panels", function()
    for _, client in ipairs({"era", "forever"}) do
        T.same(H.undocumentedReturns(client).returns.GetAchievementComparisonInfo,
            { {"bool", true}, {"number", true}, {"number", true}, {"number", true} })
    end
end)

test("the undocumented data file reads in the shape the harness expects", function()
    local u = H.undocumentedReturns("era")
    T.same(u.returns.GetMoney, { { "number", false } })
    T.ok(u.voids.CloseLoot, "a function with no return is a void")
    T.ok(u.voids.GetLootSlotLink == nil, "an index lookup stays a stub")
    T.ok(u.voids.GetInventoryItemLink, "a function whose returns can all be nil answers nothing")
    T.ok(not u.voids.GetMoney, "a number that cannot be nil is typed")
    T.same(u.args.GetLootSlotLink, { { "index", "number" } })
    T.eq(#H.undocumentedReturns("nothing").returns, 0)
end)
-- === end of feat/l9-undoc ===

-- === AllowLoadGameType on each client (fix/l9-406) ===
test("AllowLoadGameType: Forever reads camelot, forever and mainline but not standard; the companion TOC loads what the wiki says (#406)", function()
    local toc = assert(io.open("tools/ctprobe/CTProbeGameType/CTProbeGameType_Camelot.toc")):read("*a")
    local function loaded(client)
        local set = {}
        for line in toc:gmatch("[^\r\n]+") do
            if line:find("^Types") then
                local kept = H.tocLine(line, client)
                if kept then set[line:match("Types\\(%a+)%.lua")] = true end
            end
        end
        return set
    end
    local f = loaded("forever")
    for _, k in ipairs({ "camelot", "forever", "mainline", "notstandard", "nosuchtype" }) do T.ok(f[k], "forever loads " .. k) end
    for _, k in ipairs({ "standard", "classic", "vanilla", "tbc", "wrath", "cata", "mists" }) do T.ok(not f[k], "forever skips " .. k) end
    local e = loaded("era")
    -- gap H1, measured (CTProbe: Era 1.15.9.71313, Forever 1.60.1.71309): Era does not know forever and camelot, so a file that names only them loads
    for _, k in ipairs({ "classic", "vanilla", "notstandard", "nosuchtype", "forever", "camelot" }) do T.ok(e[k], "era loads " .. k) end
    for _, k in ipairs({ "standard", "mainline", "tbc", "wrath", "cata", "mists" }) do T.ok(not e[k], "era skips " .. k) end
end)
test("AllowLoadGameType: a file for standard only is skipped on Forever (the DBM LibKeystone line)", function()
    T.eq(H.tocLine("Libs\\LibKeystone\\LibKeystone.lua [AllowLoadGameType standard]", "forever"), nil)
end)
-- === end of AllowLoadGameType ===

-- gap H7, measured (CTProbe companion CTProbeQuirks: Era 1.15.9.71313, Forever 1.60.1.71309): a TOC line whose file is missing is skipped and the next line loads, a
-- path with a forward slash loads, XML tags and attributes read in any case, an XML file in a folder finds a file named from the addon folder, and an extension in
-- upper case (real.LUA) runs the file again.
test("the CTProbeQuirks companion loads in the order the game ran it (gap H7)", function()
    local order = "afterMissing,real,tocForwardSlash,xmlMixedCaseTag,xmlUpperCaseAttribute,xmlRootPathInSubfolder,xmlNamesFileInRoot,xmlRootPathBesideXml,xmlNamesFileBesideXml,real"
    local f = function() return table.concat(CTProbeQuirks.order, ",") end
    T.eq(ok(9, f, "tools/ctprobe/CTProbeQuirks/CTProbeQuirks_Vanilla.toc"), "returned [" .. order .. "]")
    T.eq(ok(9, f, "tools/ctprobe/CTProbeQuirks/CTProbeQuirks_Camelot.toc"), "returned [" .. order .. "]")
end)

-- === lower-case <script> and <include> in XML (fix/l9-406) ===
-- DBM's LibLatency.xml and LibDurability.xml are written <script file=...>; DBM-Core needs both libraries, and the game loads them.
test("level 9: <ui>, <script> and <include> in lower case load their files; level 8 skips them", function()
    local f = function() return L9LOWER end
    T.eq(ok(9, f, FX .. "L9LowerXml/L9LowerXml_Vanilla.toc"), "returned [11]")
    T.eq(ok(8, f, FX .. "L9LowerXml/L9LowerXml_Vanilla.toc"), "returned [nil]")
end)
-- === end of lower-case XML tags ===

-- === ButtonGroup (fix/l9-406) ===
test("level 9: CreateRadioButtonGroup selects one button at a time and fires Selected and Unselected; level 8 answers nothing", function()
    local f = function()
        local g = CreateRadioButtonGroup()
        local a, b = CreateFrame("Button"), CreateFrame("Button")
        for _, x in ipairs({ a, b }) do -- a template button: the mixin and its OnClick
            for k, v in pairs(SelectableButtonMixin) do x[k] = v end
            x:SetScript("OnClick", x.OnClick)
        end
        g:AddButton(a); g:AddButton(b)
        local log = {}
        g:RegisterCallback("Selected", function(_, btn, i) log[#log + 1] = "S" .. i end)
        g:RegisterCallback("Unselected", function(_, btn, i) log[#log + 1] = "U" .. i end)
        g:SelectAtIndex(1); g:SelectAtIndex(2)
        a:GetScript("OnClick")(a) -- a click on the first button selects it
        local before = #g:GetSelectedButtons()
        a:GetScript("OnClick")(a) -- the selected button cannot be deselected in a radio group
        return table.concat(log, ",") .. " n=" .. before .. "/" .. #g:GetSelectedButtons() .. " " .. tostring(g:GetButtonIndex(b))
    end
    T.eq(ok(9, f), "returned [S1,U1,S2,U2,S1 n=1/1 2]")
    local _, s = at(8, f)
    T.ok(not (s.detail or ""):find("S1", 1, true), "level 8 keeps the stub")
end)
-- === end of ButtonGroup ===

-- === $parent in a CreateFrame name (fix/l9-406) ===
test("level 9: CreateFrame fills in $parent from the nearest named ancestor; level 8 keeps the literal name", function()
    local f = function()
        local top = CreateFrame("Frame", "L9Top", UIParent)
        local wrap = CreateFrame("Frame", nil, top)
        local child = CreateFrame("ScrollFrame", "$parentBox", wrap)
        local fs = child:CreateFontString("$parentText", "OVERLAY")
        return tostring(child:GetName()) .. " " .. type(_G.L9TopBox) .. " " .. type(_G["$parentBox"]) .. " " .. tostring(_G.L9TopBoxText == fs)
    end
    T.eq(ok(9, f), "returned [L9TopBox table nil true]")
    T.eq(ok(8, f), "returned [$parentBox nil table false]")
end)
for _, toc in ipairs({ ERA, FOREVER }) do
    test("level 9: " .. toc .. " addon name fields do not change widget identity", function()
        T.eq(ok(9, function()
            local top = CreateFrame("Frame", "Panel893", UIParent)
            local row = CreateFrame("Frame", nil, top)
            row.name = row:CreateFontString()
            local label = row.name
            local button = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
            local text = button:CreateFontString("$parentLabel")
            top.name, button.name = "heading", "action"
            local child = CreateFrame("Frame", "$parentIcon", button)
            return top:GetName() == "Panel893" and button:GetName() == nil and row.name == label
                and top:GetDebugName() == "Panel893"
                and _G.Panel893Label == text and _G.Panel893Icon == child and _G.actionIcon == nil
        end, toc), "returned [true]")
    end)
end
-- === end of $parent ===
-- feat/ctprobe-shapes: the harvested items (tools/recordings/<client>-items.json) reach env.data.items, the shape the level 9 loaded item names read.
test("feat/ctprobe-shapes: H.harvestData reads <client>-items.json beside maps and spells", function()
    local dir = os.tmpname(); os.remove(dir); os.execute("mkdir -p " .. dir)
    local f = assert(io.open(dir .. "/era-items.json", "w")); f:write('{"format":1,"client":"era","build":"1","items":{"6948":{"name":"Hearthstone","icon":134414}}}'); f:close()
    local data = H.harvestData("era", { dir })
    T.eq(data.items[6948].name, "Hearthstone"); T.eq(data.items[6948].icon, 134414)
    os.execute("rm -rf " .. dir)
end)

test("#403 level 9: UIDropDownMenu button click, SetSelectedName, DropdownButton Pick/Rotate, MinimalSlider steppers, and ChatEdit_ActivateChat", function()
    local function f()
        -- UIDropDownMenu
        local dd = CreateFrame("Frame", "CT403DD", UIParent, "UIDropDownMenuTemplate")
        local picked
        UIDropDownMenu_Initialize(dd, function(self, level)
            local info = UIDropDownMenu_CreateInfo()
            info.text = "Alpha"; info.value = "a"; info.arg1 = 42
            info.func = function(_, a1) picked = a1 end
            UIDropDownMenu_AddButton(info, level)
        end)
        ToggleDropDownMenu(1, nil, dd)
        DropDownList1Button1:Click()
        UIDropDownMenu_SetSelectedName(dd, "Alpha")
        local ddName = UIDropDownMenu_GetSelectedName(dd)
        -- DropdownButton
        local d = CreateFrame("DropdownButton", nil, UIParent)
        local cur = "One"
        d:SetupMenu(function(_, root)
            root:CreateRadio("One", function() return cur == "One" end, function() cur = "One" end)
            root:CreateRadio("Two", function() return cur == "Two" end, function() cur = "Two" end)
        end)
        d:OpenMenu()
        local wasOpen = d:IsMenuOpen()
        d:Pick("Two")
        local afterPick = cur
        d:Rotate(1)
        local afterRotate = cur
        -- MinimalSliderWithSteppers
        local sl = CreateFrame("Frame", nil, UIParent, "MinimalSliderWithSteppersTemplate")
        sl:Init(5, 0, 10, 10)
        sl.Forward:Click()
        local v1 = sl.Slider:GetValue()
        sl.Back:Click()
        local v2 = sl.Slider:GetValue()
        -- ChatEdit_ActivateChat + ChatEdit_InsertLink
        ChatEdit_ActivateChat(ChatFrame1EditBox)
        local inserted = ChatEdit_InsertLink("|cff00ff00[Link]|r")
        local active = ChatEdit_GetActiveWindow() == ChatFrame1EditBox
        ChatEdit_DeactivateChat(ChatFrame1EditBox)
        return picked, ddName, wasOpen, d:IsMenuOpen(), afterPick, afterRotate, v1, v2, inserted, active
    end
    T.eq(ok(9, f, FOREVER), "returned [42, Alpha, true, false, Two, One, 6, 5, true, true]")
end)

test("#404 level 9: C_AddOns.LoadAddOn loads known Blizzard_* LoD addons and fires ADDON_LOADED", function()
    local function f()
        local loaded = {}
        local fr = CreateFrame("Frame")
        fr:RegisterEvent("ADDON_LOADED")
        fr:SetScript("OnEvent", function(_, _, name) loaded[#loaded + 1] = name end)
        local ok1 = C_AddOns.LoadAddOn("Blizzard_MacroUI")
        local ok2 = C_AddOns.IsAddOnLoaded("Blizzard_MacroUI")
        local ok3, why = C_AddOns.LoadAddOn("Blizzard_Nothing")
        return ok1, ok2, ok3, why, table.concat(loaded, ",")
    end
    T.eq(ok(9, f, FOREVER), "returned [true, true, false, MISSING, Blizzard_MacroUI]")
end)

test("securecallmethod invokes the receiver and returns all results", function()
    local function call()
        local o = { n = 7, add = function(self, n) return self.n + n, true end }
        return securecallmethod(o, "add", 2)
    end
    T.eq(ok(9, call, FOREVER), "returned [9, true]")
end)

test("#377 level 9: ScrollBox lays out row frames on SetDataProvider and provider mutations", function()
    local function f()
        local sb = CreateFrame("Frame", nil, UIParent, "WowScrollBoxList")
        local view = CreateScrollBoxListLinearView(0, 0, 0, 0, 0)
        local resets = 0
        sb:SetSize(200, 120)
        view:SetElementExtent(24)
        view:SetElementInitializer("Frame", function(frame, elem) frame._label = elem.name end)
        view:SetElementResetter(function() resets = resets + 1 end)
        sb:Init(view)
        local a, b = { name = "Alpha" }, { name = "Beta" }
        local dp = CreateDataProvider({ a, b })
        sb:SetDataProvider(dp)
        local seen = {}
        sb:ForEachFrame(function(fr, data) seen[#seen + 1] = fr._label .. ":" .. fr:GetHeight() .. ":" .. data.name end)
        local fB = sb:FindFrame(b)
        local nameB = fB and fB:GetElementData().name -- Flush releases the row and removes its methods.
        local idxB = sb:FindFrameElementDataIndex(fB)
        local fPred = sb:FindFrameByPredicate(function(fr) return fr._label == "Alpha" end)
        dp:Insert({ name = "Gamma" })
        local countAfter = sb:GetFrameCount()
        local beginIdx, endIdx = sb:GetDataIndexBegin(), sb:GetDataIndexEnd()
        sb:Flush()
        return table.concat(seen, ","), nameB, idxB, fPred and fPred._label, countAfter, beginIdx, endIdx, resets > 0, sb:GetFrameCount()
    end
    T.eq(ok(9, f, FOREVER), "returned [Alpha:24:Alpha,Beta:24:Beta, Beta, 2, Alpha, 3, 1, 3, true, 0]")
end)

test("#377 level 8/9: dependency SavedVariables can be seeded in savedVariables and cross-folder XML includes load", function()
    local dir = W.tmpTree({
        ["DepAddon/DepAddon_Vanilla.toc"] = "## Interface: 11509\n## SavedVariables: DepAddonDB\nDep.lua\n",
        ["DepAddon/Dep.lua"] = "local f = CreateFrame('Frame'); f:RegisterEvent('ADDON_LOADED'); f:SetScript('OnEvent', function(_, _, n) if n == 'DepAddon' then DEP_SEEN = DepAddonDB and DepAddonDB.flag or 'empty' end end)\n",
        ["DepAddon/Shared.xml"] = "<Ui><Script>SIBLING_XML_RAN = true</Script></Ui>\n",
        ["MainAddon/MainAddon_Vanilla.toc"] = "## Interface: 11509\n## Dependencies: DepAddon\n## SavedVariables: MainAddonDB\n..\\DepAddon\\Shared.xml\nMain.lua\n",
        ["MainAddon/Main.lua"] = "local f = CreateFrame('Frame'); f:RegisterEvent('ADDON_LOADED'); f:SetScript('OnEvent', function(_, _, n) if n == 'MainAddon' then MAIN_SEEN = tostring(DEP_SEEN) .. ':' .. tostring(SIBLING_XML_RAN) .. ':' .. tostring(MainAddonDB and MainAddonDB.ok) end end)\n",
    })
    local r = Runner.run({
        toc = dir .. "/MainAddon/MainAddon_Vanilla.toc",
        level = 9,
        savedVariables = { DepAddonDB = { flag = "seeded" }, MainAddonDB = { ok = true } },
        steps = { { hook = "check" } },
    }, { hooks = { check = function() return _G.MAIN_SEEN end } })
    local last = r.steps[#r.steps]
    T.ok(last and last.ok, tostring(last and last.detail))
    T.eq(last.detail, "returned [seeded:true:true]")
end)

do
    local function consoleClient(client)
        T.finally(H.snapshot())
        local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,
            level8=true,level9=true,uiSource=H.uiSourceDir(client)})
        st.onUIFailure=function(path,err) error(path.." "..tostring(err)) end
        local c=Mixin(CreateFrame("Frame"),DeveloperConsoleMixin)
        local a=Mixin(CreateFrame("Frame",nil,c),DeveloperConsoleAutoCompleteMixin)
        c.AutoComplete=a
        c.EditBox=CreateFrame("EditBox",nil,c)
        c.MessageFrame=CreateFrame("ScrollingMessageFrame",nil,c)
        c.commandCircularBuffer=CreateCircularBuffer(100)
        c.savedVars={commandHistory={},messageHistory={}}
        c:SetHeight(300)
        a.Background=a:CreateTexture()
        a.BackgroundElements={a.Background}
        a.Tooltip=CreateFrame("Frame",nil,a)
        a.Tooltip.Text=a.Tooltip:CreateFontString(nil, nil, "GameFontNormal")
        a:OnLoad()
        return c,a
    end
    for _,client in ipairs({"era","forever"}) do
        local label="console gaps: "..client.." "
        test(label.."ranking uses literal matches, distance and stable ties",function()
            consoleClient(client)
            T.eq(CommandLineUtil.ScoreStrings("xy","xy"),-24)
            T.eq(CommandLineUtil.ScoreStrings(".","x"),100)
            T.eq(CommandLineUtil.ScoreStrings("cat","cut"),1)
            T.ok(CommandLineUtil.ScoreStrings("cat","cats") < CommandLineUtil.ScoreStrings("cat","scat"))
            local list={{score=0},{score=1},{score=1}}
            local item={score=1}
            CommandLineUtil.BinaryInsert(list,item)
            T.eq(list[4],item)
        end)
        test(label.."search yields, restarts, caps and clears pooled rows",function()
            local c,a=consoleClient(client)
            local rows={}
            for i=1,24 do rows[i]={command="test"..i,commandType=Enum.ConsoleCommandType.Script} end
            H.stub(_G,"ConsoleGetAllCommands",function() return rows end)
            local time=0
            H.stub(_G,"GetTimePreciseSec",function() time=time+.02; return time end)
            a:SetText("old",3)
            a:OnUpdate()
            local prev=a.workingCoroutine
            a:OnUpdate()
            T.eq(coroutine.status(prev),"suspended")
            a:SetText("TEST",4)
            a:OnUpdate()
            T.ok(a.workingCoroutine~=prev)
            a:FinishWork()
            T.eq(a:GetNumEntries(),20)
            T.eq(a:GetSelectedText(),"test1")
            T.eq(a:GetEntryAtIndex(1).Type:GetText(),"Script")
            T.ok(a.Background:IsShown())
            c:SetHeight(720)
            a:OnAvailableHeightChanged()
            a:OnUpdate()
            T.eq(a:GetNumEntries(),2)
            a:SetText("zzzzzz",6)
            a:OnUpdate()
            a:FinishWork()
            T.eq(a:GetNumEntries(),0)
            T.ok(not a.Background:IsShown())
            T.ok(not a:NextEntry())
        end)
        test(label.."navigation changes only current line, preserves arguments and hides until input changes",function()
            local c,a=consoleClient(client)
            c.EditBox:SetText("abc\nfo 123\nend")
            c.EditBox:SetCursorPosition(6)
            T.eq(c:FindBestEditCommand(),"fo")
            c:OnEditBoxTextChanged()
            T.ok(a:IsShown())
            a.bestResults={{command="foo",help="description",commandType=Enum.ConsoleCommandType.Macro,scriptContents="text"},
                {command="food",commandType=Enum.ConsoleCommandType.Script}}
            a:DisplayResults()
            T.ok(not a:HasUserChosenEntryIndex())
            c:OnEditBoxTabPressed()
            T.eq(c.EditBox:GetText(),"abc\nfoo 123\nend")
            T.eq(c.EditBox:GetCursorPosition(),12) -- source advances past the following newline
            c.EditBox:SetCursorPosition(7)
            c:OnEditBoxTabPressed()
            T.eq(c.EditBox:GetText(),"abc\nfood 123\nend")
            T.eq(a:GetEntryIndex(),2)
            T.ok(a:NextEntry())
            T.ok(a:PreviousEntry())
            a:OnEntryClicked(a:GetEntryAtIndex(1))
            T.eq(a:GetEntryIndex(),1)
            a:OnEntryEnter(a:GetEntryAtIndex(1))
            T.ok(a.Tooltip.Text:GetText():find("description",1,true))
            a:OnEntryLeave()
            T.ok(not a.Tooltip:IsShown())
            c:OnEscapePressed()
            T.ok(not a:ShouldTextBeVisible("fo",2))
            a:SetText("new",4)
            T.ok(a:IsShown())
            T.ok(not a:HasUserChosenEntryIndex())
            T.ok(not a:ShouldTextBeVisible("new",5))
        end)
        test(label.."CVar display, height limits and suppression on text replacement",function()
            local c,a=consoleClient(client)
            H.stub(C_CVar,"GetCVarInfo",function() return "12","10",true,false end)
            a.bestResults={{command="example",commandType=Enum.ConsoleCommandType.Cvar}}
            a:DisplayResults()
            local row=a:GetEntryAtIndex(1)
            T.eq(row.Value:GetText(),"12")
            T.ok(row.Value:IsShown())
            a:OnEntryEnter(row)
            T.ok(a.Tooltip.Text:GetText():find('Default: "10"',1,true))
            c:ValidateHeight(999)
            T.eq(c.savedVars.height,768*.85-c:CalculateAnchorOffset())
            c:UpdateAnchors()
            T.ok(a.heightDirty)
            c.ignoreNextTextChange=true
            c:OnEditBoxCursorChanged()
            T.ok(c.ignoreNextTextChange)
            c:OnEditBoxTextChanged()
            T.eq(c.ignoreNextTextChange,nil)
        end)
        test(label.."bounded history restores latest hundred and ignores consecutive duplicates",function()
            local c=consoleClient(client)
            for i=1,103 do c.savedVars.commandHistory[i]="row"..i end
            H.stub(_G,"Blizzard_Console_SavedVars",c.savedVars)
            c:RestoreCommandHistory()
            T.eq(#c.savedVars.commandHistory,100)
            T.eq(c.savedVars.commandHistory[1],"row4")
            c:AddToCommandHistory("row103")
            T.eq(#c.savedVars.commandHistory,100)
            c:AddToCommandHistory("row104")
            T.eq(DeveloperConsole_GetLastCommand(),"row104")
            c:OnEditBoxArrowPressed("UP")
            T.eq(c.EditBox:GetText(),"row104")
            c:OnEditBoxArrowPressed("UP")
            T.eq(c.EditBox:GetText(),"row103")
            c:OnEditBoxArrowPressed("DOWN")
            T.eq(c.EditBox:GetText(),"row104")
            T.ok(c:HasSetCommandHistoryIndex())
            c:ResetCommandHistoryIndex()
            T.eq(c:GetCommandHistoryIndex(),0)
        end)
    end
end
for _,client in ipairs({"era","forever"}) do
    local label="social toast gaps: "..client.." "
    local function start(clock)
        T.finally(H.snapshot())
        local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,
            level8=true,level9=true,uiSource=H.uiSourceDir(client),clock=clock})
        st.onUIFailure=function(path,err) error(path.." "..tostring(err)) end
        local c=Mixin(CreateFrame("Frame"),AlertContainerMixin,ChatAlertFrameMixin)
        H.stub(_G,"ChatAlertFrame",c)
        H.stub(DEFAULT_CHAT_FRAME,"buttonFrame",CreateFrame("Frame"))
        DEFAULT_CHAT_FRAME.buttonFrame:SetWidth(23)
        c:OnLoad()
        return c,st
    end
    local function alert(m)
        local f=Mixin(CreateFrame("Button"),ContainedAlertFrameMixin,SocialToastMixin,m)
        f:Hide()
        f.animIn=f:CreateAnimationGroup()
        f.waitAndAnimOut=f:CreateAnimationGroup()
        f.waitAndAnimOut.animOut=f.waitAndAnimOut:CreateAnimation("Alpha")
        f.waitAndAnimOut.animOut:SetDuration(1)
        f.IsMouseOver=function() return false end
        return f
    end
    local function setup()
        local c=start()
        local f=alert(BNToastMixin)
        for _,name in ipairs({"TopLine","MiddleLine","BottomLine","DoubleLine"}) do f[name]=f:CreateFontString(nil, nil, "GameFontNormal") end
        f.IconTexture=f:CreateTexture()
        H.stub(_G,"BNToastFrameIconTexture",f.IconTexture)
        f.TooltipFrame=CreateFrame("Frame",nil,f)
        f.TooltipFrame.Text=f.TooltipFrame:CreateFontString(nil, nil, "GameFontNormal")
        f.TooltipFrame:Hide()
        f:OnLoad()
        return f,c
    end
    test(label.."registration and separate friend invite events",function()
        local f,c=setup()
        T.ok(f:IsEventRegistered("BN_DISCONNECTED"))
        T.eq(f:IsEventRegistered("CLUB_FINDER_APPLICANT_INVITE_RECIEVED"),client=="forever")
        T.eq(f:GetAlertContainer(),c)
        T.eq(c.alertFrameSubSystems[1].anchorPriority,1)
        H.stub(_G,"GetCVarBool",function(key) return key=="showToastWindow" or key=="showToastOnline" end)
        H.stub(_G,"GetCVar",function(key) if key=="toastDuration" then return "7" end end)
        f:OnEvent("VARIABLES_LOADED")
        T.eq(f.duration,"7")
        T.ok(f:IsEventRegistered("BN_FRIEND_ACCOUNT_ONLINE"))
        T.eq(f:IsEventRegistered("BN_FRIEND_ACCOUNT_OFFLINE"),false)
        f:UpdateToastEvent("showToastFriendRequest","1")
        T.ok(f:IsEventRegistered("BN_FRIEND_INVITE_ADDED"))
        T.ok(f:IsEventRegistered("BN_FRIEND_INVITE_LIST_INITIALIZED"))
        f:UpdateToastEvent("showToastFriendRequest","0")
        T.eq(f:IsEventRegistered("BN_FRIEND_INVITE_ADDED"),false)
        f:SetToastsEnabled(false)
        T.eq(f:IsEventRegistered("BN_FRIEND_ACCOUNT_ONLINE"),false)
        T.ok(f:IsEventRegistered("BN_DISCONNECTED"))
    end)
    test(label.."queue preserves order and handles immediate replacements",function()
        local f=setup()
        f.BNToasts={{toastType=4,toastData=2},{toastType=5},{toastType=4,toastData=3}}
        f:AddToast(5)
        T.eq(f.toastData,2)
        T.eq(f.BNToasts[1].toastData,3)
        T.eq(f.BNToasts[2].toastType,5)
        f:OnHide()
        T.eq(f.toastData,3)
        f:OnEvent("BN_DISCONNECTED")
        T.eq(#f.BNToasts,0)
        T.ok(f:IsShown())
        f:OnEvent("BN_FRIEND_INVITE_ADDED")
        T.eq(f.DoubleLine:GetText(),BN_TOAST_NEW_INVITE)
        f:OnEvent("CLUB_INVITATION_ADDED_FOR_SELF",{club={name="Example",clubId=7}})
        T.ok(f.DoubleLine:GetText():find("Example",1,true))
        T.eq(f:GetHeight(),50)
        f:DisableToasts()
        T.eq(f:IsShown(),false)
    end)
    test(label.."presence and broadcast filters, truncation, close and tell target",function()
        local f=setup()
        local msg=""
        H.stub(_G,"BNGetFriendInfoByID",function(id)
            if id==1 then return id,"Friend","Friend#77",true,"Hero",4,"WoW",true,0,false,false,msg end
        end)
        H.stub(C_BattleNet,"GetAccountInfoByID",function(id)
            if id==1 then return {accountName="Friend",battleTag="Friend#77",customMessage=msg,gameAccountInfo={clientProgram="WoW",characterName="Hero"}} end
        end)
        H.stub(C_Texture,"GetTitleIconTexture",function(_,_,fn) fn(true,123) end)
        f:OnEvent("BN_FRIEND_ACCOUNT_ONLINE",99)
        T.eq(f:IsShown(),false)
        f:OnEvent("BN_FRIEND_ACCOUNT_ONLINE",1,true)
        T.eq(f:IsShown(),client=="era")
        f:OnEvent("BN_FRIEND_ACCOUNT_ONLINE",1,false)
        T.eq(f:GetHeight(),63)
        T.ok(f.MiddleLine:GetText():find("Hero",1,true))
        f:OnEvent("BN_FRIEND_ACCOUNT_OFFLINE",1)
        T.eq(f:GetHeight(),50)
        T.eq(f.BottomLine:GetText(),BN_TOAST_OFFLINE)
        f:OnEvent("BN_CUSTOM_MESSAGE_CHANGED",1)
        T.eq(f.toastType,2)
        msg="message"
        f:OnEvent("BN_CUSTOM_MESSAGE_CHANGED",1)
        T.eq(f.BottomLine:GetText(),msg)
        f.BottomLine.IsTruncated=function() return true end
        local close=Mixin(CreateFrame("Button",nil,f),SocialToastCloseButtonMixin)
        close:OnEnter()
        T.eq(f.TooltipFrame.Text:GetText(),msg)
        T.eq(f.waitAndAnimOut:IsPlaying(),false)
        close:OnLeave()
        T.eq(f.TooltipFrame:IsShown(),false)
        T.eq(f.waitAndAnimOut.animOut:GetStartDelay(),1)
        local tell
        H.stub(ChatFrameUtil,"SendBNetTell",function(name) tell=name end)
        f:OnClick()
        T.eq(tell,"Friend")
        T.eq(f:IsShown(),false)
    end)
    test(label.."container chains visible alerts and handles clicks",function()
        local c=start()
        T.eq(c:GetWidth(),23)
        local a,b=alert({}),alert({})
        c:AddExternallyAnchoredSubSystem(a)
        c:AddAutoAnchoredSubSystem(b)
        b:Show()
        b:OnPostShow()
        local point,relative,other=b:GetPoint()
        T.eq(point,"BOTTOMLEFT")
        T.eq(relative,c)
        T.eq(other,"BOTTOMLEFT")
        a:Show()
        c:SetChatButtonSide("right")
        point,relative,other=b:GetPoint()
        T.eq(point,"BOTTOMRIGHT")
        T.eq(relative,a)
        T.eq(other,"TOPRIGHT")
        if client=="forever" then
            c:BlockLeftClickingAlerts("first")
            c:BlockLeftClickingAlerts("second")
            c:UnblockLeftClickingAlerts("first")
            T.eq(AlertFrame_OnClick(b,"LeftButton"),true)
            c:UnblockLeftClickingAlerts("second")
        end
        T.eq(AlertFrame_OnClick(b,"LeftButton"),false)
        T.eq(AlertFrame_OnClick(b,"RightButton"),true)
        T.eq(b:IsShown(),false)
    end)
    test(label.."session alert defers outro until after expiry",function()
        local _,st=start({start=100})
        T.eq(GetSessionTime(),0)
        T.eq(IsPlayerInWorld(),true)
        st.advance(3600)
        local f=alert(BNetTimeAlertMixin)
        f.Text=f:CreateFontString(nil, nil, "GameFontNormal")
        f:OnLoad()
        T.ok(f:IsEventRegistered("SESSION_TIME_ALERT"))
        f:OnEvent("SESSION_TIME_ALERT",2000)
        f:OnEvent("SESSION_TIME_ALERT",5000)
        T.eq(f.timer,2)
        T.eq(f:ManagesOwnOutroAnimation(),false)
        f:OnUpdate(2)
        T.eq(f.Text:GetText(),TIME_PLAYED_ALERT:format(SecondsToTime(3600,true,true)))
        T.eq(f.timer,0)
        T.eq(f.waitAndAnimOut:IsPlaying(),false)
        f:OnUpdate(.1)
        T.eq(f.timer,nil)
        T.eq(f.waitAndAnimOut.animOut:GetStartDelay(),4)
        T.eq(f:GetHeight(),f.Text:GetStringHeight()+20)
    end)
end
do
    local label="meter menu gaps: forever "
    local function window(index)
        T.finally(H.snapshot())
        local st=H.stubClient({client=assert(H.clientSurface("forever",".")),widgets=true,gameData=true,
            level8=true,level9=true,uiSource=H.uiSourceDir("forever")})
        st.onUIFailure=function(path) error(path) end
        local w=CreateFrame("Frame",nil,UIParent,"DamageMeterSessionWindowTemplate")
        local m=Mixin(CreateFrame("Frame"),DamageMeterMixin)
        m.windowDataList={[index]={sessionWindow=w}}
        w:SetDamageMeterOwner(m,index)
        return w,m,st
    end
    local function root(button,tag)
        button:GenerateMenu()
        local menu=button:GetMenuDescription()
        T.ok(menu)
        T.eq(menu:GetTag(),tag)
        return menu
    end
    local function find(menu,text)
        for _,item in menu:EnumerateElementDescriptions() do
            if MenuUtil.GetElementText(item)==text then return item end
        end
        error("missing menu entry "..text)
    end
    test(label.."metric submenus change the owner and detail window",function()
        local w,m=window(1)
        local menu=root(w:GetDamageMeterTypeDropdown(),"MENU_DAMAGE_METER_WINDOW_TRACKED_TYPE")
        local actions=find(menu,DAMAGE_METER_CATEGORY_ACTIONS)
        T.eq(find(actions,DAMAGE_METER_TYPE_DEATHS):GetData(),Enum.DamageMeterType.Deaths)
        local metric=find(find(menu,DAMAGE_METER_CATEGORY_HEALING),DAMAGE_METER_TYPE_HPS)
        T.eq(metric:IsSelected(),false)
        T.ok(metric:Pick("MouseButton","LeftButton"))
        T.ok(metric:IsSelected())
        T.eq(m:GetSessionWindowDamageMeterType(w),Enum.DamageMeterType.Hps)
        T.eq(w:GetSourceWindow():GetDamageMeterType(),Enum.DamageMeterType.Hps)
    end)
    test(label.."session labels and selection distinguish encounter IDs from live modes",function()
        local w,_,st=window(1)
        st.character.set({encounters={damageMeter={sessions={{sessionID=17,name="",durationSeconds=90,metrics={}}}}}})
        local menu=root(w:GetSessionDropdown(),"MENU_DAMAGE_METER_SESSIONS")
        local session=find(menu,DAMAGE_METER_COMBAT_NUMBER:format(17).." ["..SecondsToClock(90).."]")
        local current=find(menu,DAMAGE_METER_CURRENT_SESSION)
        T.ok(session:Pick("MouseButton","LeftButton"))
        T.eq(w:GetSessionID(),17)
        T.eq(w:GetSessionType(),nil)
        T.ok(session:IsSelected())
        T.ok(current:Pick("MouseButton","LeftButton"))
        T.eq(session:IsSelected(),false)
        T.eq(w:GetSessionID(),nil)
        T.eq(w:GetSessionType(),Enum.DamageMeterSessionType.Current)
        T.ok(current:IsSelected())
    end)
    test(label.."secondary lock toggle and capacity govern available actions",function()
        local w,m=window(2)
        local d=w:GetSettingsDropdown()
        local menu=root(d,"MENU_DAMAGE_METER_WINDOW_SETTINGS")
        local create=find(menu,DAMAGE_METER_SHOW_NEW_WINDOW)
        T.ok(create:IsEnabled())
        m.windowDataList[1]={sessionWindow=CreateFrame("Frame")}
        m.windowDataList[3]={sessionWindow=CreateFrame("Frame")}
        T.eq(create:IsEnabled(),false)
        T.ok(find(menu,DAMAGE_METER_LOCK_WINDOW):Pick("MouseButton","LeftButton"))
        T.ok(w:IsLocked())
        menu=root(d,"MENU_DAMAGE_METER_WINDOW_SETTINGS")
        T.ok(find(menu,DAMAGE_METER_UNLOCK_WINDOW):Pick("MouseButton","LeftButton"))
        T.eq(w:IsLocked(),false)
        T.ok(find(menu,DAMAGE_METER_HIDE_WINDOW):Pick("MouseButton","LeftButton"))
        T.eq(w:IsShown(),false)
    end)
    test(label.."interactivity toggle and reset update the live menu inputs",function()
        local w,_,st=window(1)
        local d=w:GetSettingsDropdown()
        local function activate(text)
            local menu=root(d,"MENU_DAMAGE_METER_WINDOW_SETTINGS")
            T.ok(find(menu,text):Pick("MouseButton","LeftButton"))
        end
        activate(DAMAGE_METER_MAKE_UNINTERACTABLE)
        T.eq(w:GetSessionDropdown():IsMouseEnabled(),false)
        activate(DAMAGE_METER_MAKE_INTERACTABLE)
        T.eq(w:GetSessionDropdown():IsMouseEnabled(),true)
        st.character.set({encounters={damageMeter={sessions={{sessionID=4,name="Test",durationSeconds=31,metrics={}}}}}})
        T.eq(#C_DamageMeter.GetAvailableCombatSessions(),1)
        activate(DAMAGE_METER_RESET_ALL_SESSIONS)
        T.eq(#C_DamageMeter.GetAvailableCombatSessions(),0)
    end)
    test(label.."primary settings disable deletion and update the button atlas",function()
        local w=window(1)
        local d=w:GetSettingsDropdown()
        local menu=root(d,"MENU_DAMAGE_METER_WINDOW_SETTINGS")
        T.eq(find(menu,DAMAGE_METER_HIDE_WINDOW):IsEnabled(),false)
        T.eq(d:GetIcon():GetAtlas(),d.normal)
        d:OnEnter()
        T.eq(d:GetIcon():GetAtlas(),d.hover)
        d:OnMouseDown("LeftButton")
        T.eq(d:GetIcon():GetAtlas(),d.hoverPressed)
        d:OnLeave()
        T.eq(d:GetIcon():GetAtlas(),d.pressed)
        d:OnMouseUp("LeftButton")
        d:OpenMenu()
        T.eq(d:GetIcon():GetAtlas(),d.open)
        d:CloseMenu()
        T.eq(d:GetIcon():GetAtlas(),d.normal)
        d:Disable()
        T.eq(d:GetIconAtlas(),d.disabled)
    end)
end
for _,client in ipairs({"era","forever"}) do
    local label="roster button gaps: "..client.." "
    local function start()
        T.finally(H.snapshot())
        local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,
            level8=true,level9=true,uiSource=H.uiSourceDir(client)})
        st.onUIFailure=function(path) error(path) end
        st.capi.set({voice={loggedIn=true,channels={
            {channelID=7,members={{memberID=11,guid="A",isSilenced=true}}},
            {channelID=8,members={{memberID=11,guid="B"}}},
        }}})
        local parent=Mixin(CreateFrame("Button"),ChannelRosterButtonMixin)
        parent.IsChannelActive=function() return parent.active end
        parent.IsChannelPublic=function() return parent.public end
        parent.IsLocalPlayer=function() return parent.own end
        parent.active,parent.public,parent.own=true,true,false
        parent:SetVoiceActive(true)
        parent:SetVoiceChannelID(7)
        parent:SetVoiceMemberID(11)
        parent:SetMemberPlayerLocationFromGuid("A")
        st.fireEvent=function(event,...)
            for _,b in ipairs({parent:GetChildren()}) do
                if b:IsEventRegistered(event) then b:GetScript("OnEvent")(b,event,...) end
            end
            return 1
        end
        local function click(b)
            b:Click()
            T.eq(st.beforeAdvance(),nil)
        end
        return parent,st.capi.get().voice,click
    end
    test(label.."recycled remote mute follows the new channel and player location",function()
        local row,_,click=start()
        local b=CreateFrame("Button",nil,row,"RosterMemberMuteButtonTemplate")
        T.ok(b:IsEventRegistered("VOICE_CHAT_CHANNEL_MEMBER_MUTE_FOR_ME_CHANGED"))
        T.eq(b:CallAccessor(),2)
        T.eq(b.Icon:GetAtlas(),"voicechat-icon-speaker-silenced")
        click(b)
        T.ok(C_VoiceChat.IsMemberMuted({guid="A"}))
        T.eq(b.Icon:GetAtlas(),"voicechat-icon-speaker-mutesilenced")
        -- Era does not supply the silenced strings. PropertyBindingMixin returns an empty string.
        T.eq(b:GetStateTooltipString(b:CallAccessor()),UNMUTE_SILENCED or "")
        row:SetVoiceChannelID(8)
        row:SetMemberPlayerLocationFromGuid("B")
        b:UpdateVisibleState()
        T.eq(b:CallAccessor(),0)
        click(b)
        T.ok(C_VoiceChat.IsMemberMuted({guid="B"}))
        T.ok(C_VoiceChat.IsMemberMuted({guid="A"}))
        row:SetMemberPlayerLocationFromGuid(nil)
        click(b)
        T.eq(b:IsMuted(),false)
        T.ok(C_VoiceChat.IsMemberMuted({guid="B"}))
    end)
    test(label.."local mute flags respect private channel silence and parental state",function()
        local row,v,click=start()
        row.own=true
        v.silenced=true
        local b=CreateFrame("Button",nil,row,"RosterSelfMuteButtonTemplate")
        T.eq(b:CallAccessor(),2)
        T.eq(b.Icon:GetAtlas(),"voicechat-icon-mic-silenced")
        row.public=false
        b:UpdateVisibleState()
        T.eq(b:CallAccessor(),0)
        click(b)
        T.ok(b:IsMuted())
        T.eq(b.Icon:GetAtlas(),"voicechat-icon-mic-mute")
        v.parentalMuted=true
        b:UpdateVisibleState()
        T.eq(b:CallAccessor(),5)
        T.eq(b.Icon:GetAtlas(),"voicechat-icon-mic-mutesilenced")
        T.eq(b:GetTooltipFunction()(5),MicroButtonTooltipText(VOICE_TOOLTIP_PARENTAL_UNMUTE_MIC,"TOGGLE_VOICE_SELF_MUTE"))
        row.own=false
        b:UpdateVisibleState()
        T.eq(b:IsMuted(),false)
        T.eq(b:IsShown(),false)
    end)
    test(label.."member eligibility requires both identities and active voice",function()
        local row,_,click=start()
        local remote=CreateFrame("Button",nil,row,"RosterMemberMuteButtonTemplate")
        local own=CreateFrame("Button",nil,row,"RosterSelfDeafenButtonTemplate")
        remote:UpdateVisibleState()
        T.ok(remote:IsShown())
        T.eq(own:IsShown(),false)
        row.own=true
        own:UpdateVisibleState()
        remote:UpdateVisibleState()
        T.ok(own:IsShown())
        T.eq(remote:IsShown(),false)
        click(own)
        T.ok(own:IsDeafened())
        T.eq(own.Icon:GetAtlas(),"voicechat-icon-speaker-mute")
        row:SetVoiceMemberID(nil)
        T.eq(own:ShouldShow(),false)
        row:SetVoiceMemberID(11)
        row:SetVoiceChannelID(nil)
        T.eq(own:ShouldShow(),false)
        row:SetVoiceChannelID(7)
        row:SetVoiceActive(false)
        T.eq(own:ShouldShowVoiceActiveOnly(),false)
        row:SetVoiceActive(true)
        row.active=false
        own:UpdateVisibleState()
        T.eq(own:IsShown(),false)
    end)
    test(label.."the roster template refreshes all three controls when voice clears",function()
        start()
        local frame=Mixin(CreateFrame("Frame"),ChannelFrameMixin)
        frame.ChannelList=Mixin(CreateFrame("Frame",nil,frame),ChannelListMixin)
        frame.ChannelList.selectedChannelButton={IsVoiceActive=function() return true end}
        local roster=Mixin(CreateFrame("Frame",nil,frame),ChannelRosterMixin)
        local box=CreateFrame("Frame",nil,roster)
        local target=CreateFrame("Frame",nil,box)
        local row=CreateFrame("Button",nil,target,"ChannelRosterButtonTemplate")
        row:SetMemberName("Test")
        row:SetVoiceChannelID(7)
        row:SetVoiceMemberID(11)
        row:SetVoiceActive(true)
        row:Update()
        T.ok(row.MemberMuteButton:IsShown())
        T.eq(row.MemberMuteButton.Icon:GetAtlas(),"voicechat-icon-speaker-silenced")
        row:ClearVoiceInfo()
        row:Update()
        T.eq(row.MemberMuteButton:IsShown(),false)
        T.eq(row.SelfMuteButton:IsShown(),false)
        T.eq(row.SelfDeafenButton:IsShown(),false)
    end)
    test(label.."chat buttons use login visibility and mute or deafen sounds",function()
        local row,v,click=start()
        local sounds={}
        H.stub(_G,"PlaySound",function(id) sounds[#sounds+1]=id end)
        local mic=CreateFrame("Button",nil,row,"ToggleVoiceMuteButtonTemplate")
        local speaker=CreateFrame("Button",nil,row,"ToggleVoiceDeafenButtonTemplate")
        T.ok(mic:IsEventRegistered("VOICE_CHAT_LOGIN"))
        T.ok(speaker:IsEventRegistered("VOICE_CHAT_LOGOUT"))
        click(mic)
        T.eq(mic.Icon:GetAtlas(),"chatframe-button-icon-mic-off")
        click(mic)
        click(speaker)
        T.eq(speaker.Icon:GetAtlas(),"chatframe-button-icon-speaker-off")
        click(speaker)
        T.same(sounds,{SOUNDKIT.UI_VOICECHAT_MUTEON,SOUNDKIT.UI_VOICECHAT_MUTEOFF,SOUNDKIT.UI_VOICECHAT_DEAFENON,SOUNDKIT.UI_VOICECHAT_DEAFENOFF})
        v.loggedIn=false
        mic:OnEvent("VOICE_CHAT_LOGOUT")
        speaker:OnEvent("VOICE_CHAT_LOGOUT")
        T.eq(mic:IsShown(),false)
        T.eq(speaker:IsShown(),false)
    end)
end
for _,client in ipairs({"era","forever"}) do
    local label="override menu gaps: "..client.." "
    local function start()
        T.finally(H.snapshot())
        local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,
            level8=true,level9=true,uiSource=H.uiSourceDir(client)})
        st.onUIFailure=function(path) error(path) end
    end
    local function yes() return true end
    local function no() return false end
    test(label.."vehicle entry sizes the bar and XP, reverse slide keeps it visible",function()
        start()
        local b=Mixin(CreateFrame("Frame"),OverrideActionBarMixin)
        b.xpBar=CreateFrame("StatusBar")
        b.xpBar.XpMid=b:CreateTexture()
        b.Divider2,b.SpellButton1=b:CreateTexture(),CreateFrame("Button")
        b.pitchFrame,b.leaveFrame=CreateFrame("Frame"),CreateFrame("Frame")
        b.pitchFrame.PitchOverlay,b.pitchFrame.PitchMarker=b:CreateTexture(),b:CreateTexture()
        b.pitchFrame.PitchOverlay:SetHeight(135)
        b.LeaveButton,b.PitchUpButton,b.PitchDownButton=CreateFrame("Button"),CreateFrame("Button"),CreateFrame("Button")
        b.slideOut={IsPlaying=yes,IsReverse=no}
        b:OnLoad()
        T.ok(b:IsEventRegistered("VEHICLE_ANGLE_UPDATE"))
        T.ok(not b:IsShown())
        b.slideOut.IsReverse=yes
        T.ok(b:IsShown())
        H.stub(_G,"UnitFrameHealthBar_Update",no)
        H.stub(_G,"UnitFrameManaBar_Update",no)
        H.stub(_G,"UnitLevel",function() return 8 end)
        H.stub(_G,"UnitXP",function() return -3 end)
        H.stub(_G,"UnitXPMax",function() return 220 end)
        H.stub(_G,"IsXPUserDisabled",no)
        H.stub(_G,"IsLevelAtEffectiveMaxLevel",function(level) return level>=60 end)
        H.stub(GameRulesUtil,"GetEffectiveMaxLevelForPlayer",function() return 60 end)
        for _,row in ipairs({{false,false,860,476,648},{true,false,930,506,643},{false,true,945,516,749},{true,true,1020,596,746}}) do
            b:OnEvent("UNIT_ENTERING_VEHICLE","player",nil,nil,nil,nil,row[1],row[2])
            b:CalcSize()
            T.eq(b:GetWidth(),row[3])
            T.eq(b.xpBar:GetWidth(),row[4])
            T.eq(b:GetMicroButtonAnchor(),row[5])
            T.eq(b.leaveFrame:IsShown(),row[1])
            T.eq(b.pitchFrame:IsShown(),row[2])
        end
        T.same({b.xpBar:GetMinMaxValues()},{-3,220})
        b:OnEvent("PLAYER_LEVEL_UP",60)
        T.ok(not b.xpBar:IsShown())
        b:OnEvent("VEHICLE_ANGLE_UPDATE",0.5)
        T.eq(select(5,b.pitchFrame.PitchMarker:GetPoint()),64)
        b:OnEvent("UNIT_EXITED_VEHICLE","player")
        T.eq(b:GetMicroButtonAnchor(),648)
    end)
    test(label.."override slots suppress empty spells and vehicle forces both resources",function()
        start()
        local b=Mixin(CreateFrame("Frame"),OverrideActionBarMixin)
        function b:SetSkin(skin) self.skin=skin end
        b.CalcSize,b.UpdateXpBar,b.UpdateMicroButtons=no,no,no
        for i=1,6 do
            local button=CreateFrame("Button")
            button.action,button.Update,button.UpdateAction=i,no,no
            b["SpellButton"..i]=button
        end
        H.stub(_G,"GetActionInfo",function(i) return "spell",i==2 and 1 or 0 end)
        H.stub(C_ActionBar,"HasVehicleActionBar",no)
        H.stub(C_ActionBar,"GetOverrideBarSkin",function() return 33 end)
        H.stub(C_ActionBar,"GetOverrideBarIndex",function() return 13 end)
        H.stub(C_ActionBar,"ShouldOverrideBarShowHealthBar",no)
        H.stub(C_ActionBar,"ShouldOverrideBarShowManaBar",yes)
        b:UpdateSkin()
        T.eq(b.skin,33)
        T.eq(b:GetAttribute("actionpage"),13)
        T.ok(b.SpellButton1:GetAttribute("statehidden") and not b.SpellButton6:IsShown())
        T.ok(b.SpellButton2:IsShown() and not b.SpellButton2:GetAttribute("statehidden"))
        T.ok(not OverrideActionBarHealthBar:IsShown() and OverrideActionBarPowerBar:IsShown())
        H.stub(C_ActionBar,"HasVehicleActionBar",yes)
        H.stub(_G,"UnitVehicleSkin",function() return 42 end)
        b:OnEvent("UNIT_ENTERED_VEHICLE","player")
        T.eq(b.skin,42)
        T.ok(OverrideActionBarHealthBar:IsShown() and OverrideActionBarPowerBar:IsShown())
        T.ok(b:IsEventRegistered("PLAYER_XP_UPDATE"))
        local left
        H.stub(_G,"VehicleExit",function() left=true end)
        b:Leave()
        T.ok(left and not b:IsEventRegistered("PLAYER_XP_UPDATE"))
    end)
    test(label.."menu rebuilds pooled sections, applies kiosk restrictions and restores by context",function()
        start()
        local menu=Mixin(CreateFrame("Frame"),MainMenuFrameMixin,GameMenuFrameMixin)
        menu.NewOptionsFrame,menu.NewExternalEventFrame=CreateFrame("Frame"),CreateFrame("Frame")
        menu.MarkDirty,menu.AddStaticEventMethod,menu.RegisterForTransitions=no,no,no
        H.stub(EventRegistry,"RegisterFrameEventAndCallback",no)
        H.stub(C_ExternalEventURL,"HasURL",no)
        H.stub(Kiosk,"IsEnabled",yes)
        H.stub(C_StorePublic,"IsEnabled",yes)
        H.stub(EditModeManagerFrame,"CanEnterEditMode",no)
        H.stub(C_AddOns,"GetNumAddOns",function() return 2 end)
        H.stub(GameRulesUtil,"ShouldShowAddOns",yes)
        H.stub(GameRulesUtil,"GetActiveAccountStore",no)
        H.stub(_G,"CurrentVersionHasNewUnseenSettings",no)
        if client=="forever" then H.stub(InputUtil,"IsGamepadUIEnabled",no) end
        menu:OnLoad()
        menu:SetRatingsButtonShown(true)
        T.eq(menu:GetRatingsButtonShown(),true)
        T.eq(menu:GetLogoutText(),client=="era" and LOGOUT or LOG_OUT)
        menu:OnEvent()
        local function buttons()
            local found={}
            for button in menu.buttonPool:EnumerateActive() do found[button:GetText()]=button end
            return found
        end
        local first=buttons()
        T.ok(first[RATINGS_MENU] and first[RETURN_TO_GAME])
        T.eq(first[GAMEMENU_OPTIONS].layoutIndex,1)
        T.ok(not first[BLIZZARD_STORE]:IsEnabled() and not first[ADDONS]:IsEnabled())
        T.eq(first[ADDONS].topPadding,20)
        menu:SetRatingsButtonShown(false)
        menu:OnEvent()
        T.eq(buttons()[RATINGS_MENU],nil)
        menu:Hide()
        menu:OnUIPanelHidden("other")
        T.ok(not menu:IsShown())
        menu:OnStoreFrameClosed("GameMenuFrame")
        T.ok(menu:IsShown())
    end)
    test(label.."stock panel exposes live buttons and handles store updates only while open",function()
        start()
        local f=GameMenuFrame
        T.ok(not f:IsShown())
        if client=="era" then ShowUIPanel(f) else GameMenuFrame_Show() end
        T.ok(f:IsShown() and f:IsEventRegistered("STORE_STATUS_CHANGED"))
        T.ok(f.nextLayoutIndex>2)
        f:SetRatingsButtonShown(true)
        f:GetScript("OnEvent")(f,"STORE_STATUS_CHANGED")
        local close,ratings
        for b in f.buttonPool:EnumerateActive() do
            if b:GetText()==RETURN_TO_GAME then close=b end
            if b:GetText()==RATINGS_MENU then ratings=b end
        end
        T.ok(close and ratings)
        close:Click()
        T.ok(not f:IsShown() and not f:IsEventRegistered("STORE_STATUS_CHANGED"))
    end)
    if client=="forever" then
        test(label.."gamepad wraps first to last and escape closes only a shown menu",function()
            start()
            local menu=Mixin(CreateFrame("Frame"),MainMenuFrameMixin,GameMenuFrameMixin)
            H.stub(_G,"GameMenuFrame",menu)
            H.stub(C_InputInterfaceStyle,"GetCurrentStyle",function() return Enum.InputDeviceInterfaceType.Gamepad end)
            local first,last=CreateFrame("Button"),CreateFrame("Button")
            menu.buttons={first,CreateFrame("Button"),last}
            local d=SMART_NAV_INPUT_DIRECTION
            menu:SetupGamepad()
            menu:SetupGamepadButtons()
            T.eq(SmartNavigation_GetNavigationOverrideFrame(first,d.UP),last)
            T.eq(SmartNavigation_GetNavigationOverrideFrame(last,d.DOWN),first)
            T.eq(menu:AddCloseButton(),nil)
            menu:UninitializeGamepad()
            T.eq(SmartNavigation_GetNavigationOverrideFrame(first,d.UP),nil)
            T.eq(SmartNavigation_GetNavigationOverrideFrame(last,d.DOWN),nil)
            GameMenuFrame_Show()
            T.ok(GameMenuFrame_IsShown() and GameMenuFrame_EscapePressed())
            T.ok(not GameMenuFrame_EscapePressed())
            GameMenuFrame_Show()
            T.ok(menu:SmartNavigationCloseHandler() and not GameMenuFrame_IsShown())
        end)
    end
end

do
    local label="recruit friend gaps: "
    local function start(raf)
        T.finally(H.snapshot())
        local st=H.stubClient({client=assert(H.clientSurface("forever",".")),widgets=true,gameData=true,
            level8=true,level9=true,uiSource=H.uiSourceDir("forever")})
        st.onUIFailure=function(path) error(path) end
        H.clock(st)
        if raf then st.capi.set({account={raf=raf}}) end
        return st
    end
    test(label.."reward tabs use version art and release on single-version refresh",function()
        start()
        local owner=Mixin(CreateFrame("Frame"),RecruitAFriendFrameMixin)
        local v=Enum.RecruitAFriendRewardsVersion
        owner.selectedRAFVersion=v.VersionThree
        owner.rafInfo={versions={{rafVersion=v.VersionThree},{rafVersion=v.VersionTwo,nextReward={canClaim=true}}}}
        H.stub(C_SocialUI,"IsSystemEnabled",function() return false end)
        H.stub(_G,"RecruitAFriendFrame",owner)
        local panel=Mixin(CreateFrame("Frame"),RecruitAFriendRewardsFrameMixin)
        panel:OnLoad()
        panel:SetUpTabs(owner.rafInfo)
        local tabs={}
        for tab in panel.rewardTabPool:EnumerateActive() do tabs[tab:GetRAFVersion()]=tab end
        T.ok(tabs[v.VersionThree]:GetChecked() and not tabs[v.VersionTwo]:GetChecked())
        T.eq(tabs[v.VersionTwo].Icon:GetAtlas(),"recruitafriend_V2_tab_icon")
        owner.selectedRAFVersion=v.VersionTwo
        panel:RefreshTabs()
        T.ok(tabs[v.VersionTwo]:GetChecked() and not tabs[v.VersionThree]:GetChecked())
        panel:SetUpTabs({versions={{rafVersion=v.VersionThree}}})
        T.eq(panel.rewardTabPool:GetNumActive(),0)
    end)
    test(label.."social template extent cache is rebuilt on a scale change",function()
        start()
        local p=CreateFromMixins(SocialUIScrollableElementExtentPreviewerMixin)
        p:OnLoad()
        H.stub(C_XMLUtil,"GetTemplateInfo",function() return {keyValues={{key="baseHeight",value="30"}}} end)
        local height=41
        p:RegisterScrollableTemplatesForExtentPreview({{template="Card",baseHeightCalculator=function() return height end}})
        T.eq(p:GetTemplateExtent("Unknown"),0)
        T.eq(p:GetTemplateExtent("Card"),TextSizeManager:GetScaledValue(41))
        height=59
        T.eq(p:GetTemplateExtent("Card"),TextSizeManager:GetScaledValue(41))
        p:ClearTemplateExtentCache()
        T.eq(p:GetTemplateExtent("Card"),TextSizeManager:GetScaledValue(59))
    end)
    test(label.."claim legacy reward by version and cancel queued continuation",function()
        local st=start({enabled=true,info={versions={{rafVersion=3,numAffordableRewards=0},
            {rafVersion=2,numAffordableRewards=2,nextReward={rafVersion=2,rewardType=99,canClaim=true,repeatable=true,monthCost=1},
             monthCount={availableMonths=2}}}}})
        local f=Mixin(CreateFrame("Frame"),RecruitAFriendFrameMixin)
        f.rafInfo=C_RecruitAFriend.GetRAFInfo()
        f.RewardClaiming={NextRewardButton={IsUnwrapAnimating=function() return false end}}
        T.eq(f:GetLatestRAFVersion(),3)
        T.ok(f:IsLegacyRAFVersion(2) and f:AreAnyRewardsAffordable())
        local b=Mixin(CreateFrame("Button"),RecruitAFriendClaimRewardButtonBaseMixin,RecruitAFriendClaimLegacyRewardsButtonMixin)
        function b:GetRecruitAFriendFrame() return f end
        b.UnclaimedRewardsAnim=b:CreateAnimationGroup()
        b:OnLoad()
        T.ok(b:IsEventRegistered("RAF_REWARD_CLAIM_FAILED"))
        b:Update(f:GetRAFVersionInfo(2))
        T.ok(b:IsEnabled() and b:IsShown())
        b:OnClick()
        T.ok(b.autoClaimRewards)
        f.rafInfo=C_RecruitAFriend.GetRAFInfo()
        b:Update(f:GetRAFVersionInfo(2))
        T.ok(not b:IsEnabled())
        b:OnEvent("RAF_REWARD_CLAIM_FAILED")
        st.advance(2)
        T.eq(C_RecruitAFriend.GetRAFInfo().versions[2].monthCount.availableMonths,1)
        T.ok(b:IsEnabled() and not b.autoClaimRewards)
    end)
    test(label.."link generation waits for refreshed data and respects use limits",function()
        start({enabled=true,recruiting=true,link={recruitmentURL="fixture",remainingUses=1}})
        local b=Mixin(CreateFrame("Button"),RecruitAFriendGenerateOrCopyLinkButtonMixin)
        b:Update(nil,false)
        T.eq(b:GetText(),RAF_GENERATE_LINK)
        b:OnClick()
        T.ok(b.waitingForRecruitmentInfo and not b:IsEnabled())
        local link=C_RecruitAFriend.GetRAFInfo().recruitmentInfo
        b:Update(link,false)
        T.ok(b:IsEnabled() and not b.waitingForRecruitmentInfo)
        T.eq(b:GetText(),RAF_COPY_LINK)
        b:Update(link,true)
        T.ok(not b:IsEnabled())
        link.remainingUses=0
        b:Update(link,false)
        T.ok(not b:IsEnabled())
    end)
    test(label.."activity claim changes icon only after successful reward delay",function()
        local st=start()
        local state=Enum.RafRecruitActivityState
        local recruit={acceptanceID=21,activities={{activityID=8,rewardQuestID=55,state=state.Complete}}}
        st.capi.set({account={raf={enabled=true,info={recruits={recruit}}}}})
        local b=Mixin(CreateFrame("Button"),RecruitActivityButtonMixin)
        b.Icon,b.ClaimGlow,b.ClaimGlowSpin=b:CreateTexture(),b:CreateTexture(),b:CreateTexture()
        b.Icon_OpenChest,b.Icon_ClaimedChest="open","paid"
        b.ClaimGlowInAnim,b.ClaimGlowOutAnim=b:CreateAnimationGroup(),b:CreateAnimationGroup()
        b.Model,b.ModelFadeOutAnim=CreateFrame("Frame"),b:CreateAnimationGroup()
        b:Setup(recruit.activities[1],recruit)
        T.eq(b.Icon:GetAtlas(),"open")
        b:OnClick()
        T.eq(C_RecruitAFriend.GetRAFInfo().recruits[1].activities[1].state,state.RewardClaimed)
        T.eq(b.Icon:GetAtlas(),"open")
        st.advance(.31)
        T.eq(b.Icon:GetAtlas(),"paid")
        T.ok(not b.lastCanClaim)
    end)
    test(label.."social restrictions hide both lists and restore correct empty state",function()
        start()
        local f=Mixin(CreateFrame("Frame"),RecruitAFriendFrameSocialViewMixin)
        for _,key in ipairs({"TopDivider","Header","Count","RewardClaiming","ScrollBox","ScrollBar","NoRecruitsScrollBox","NoRecruitsScrollBar"}) do
            f[key]=CreateFrame("Frame")
        end
        f.ActionButton=Mixin(CreateFrame("Button"),RecruitAFriendSocialViewActionButtonMixin)
        f.FriendsDisabledText=f:CreateFontString(nil, nil, "GameFontNormal")
        local data={contentFrame=f,tabName="Fixture"}
        local disabled=true
        H.stub(C_SocialRestrictions,"IsFriendsDisabled",function() return disabled end)
        RecruitAFriendFrameSocialViewInitializeAADC(data)
        T.ok(not f.ActionButton:IsEnabled() and f.FriendsDisabledText:IsShown())
        T.ok(not f.ScrollBox:IsShown() and not f.NoRecruitsScrollBox:IsShown())
        disabled=false
        RecruitAFriendFrameSocialViewInitializeAADC(data)
        T.ok(f.ActionButton:IsEnabled() and f.NoRecruitsScrollBox:IsShown())
        f.rafInfo={recruits={{}}}
        RecruitAFriendFrameSocialViewInitializeAADC(data)
        T.ok(f.ScrollBox:IsShown() and not f.NoRecruitsScrollBox:IsShown())
        T.same({f:GetScrollBoxPadding()},{13,15,10,6,2})
    end)
    test(label.."pending flash delays latest reward while regular and social rows differ",function()
        start()
        local f=Mixin(CreateFrame("Frame"),RecruitAFriendFrameMixin)
        local wait,updated=true,nil
        f.RewardClaiming={NextRewardButton={WaitingForFlash=function() return wait end},
            UpdateNextReward=function(_,v) updated=v end}
        f:UpdateNextReward({id=4})
        f:UpdateNextReward({id=8})
        T.eq(updated,nil)
        wait=false
        f:OnUnwrapFlashBegun()
        T.eq(updated.id,8)
        T.eq(f.pendingNextReward,nil)
        T.eq(f:ScrollElementExtentCalculator(1,{isDivider=true}),16)
        T.eq(f:ScrollElementExtentCalculator(2,{}),34)
        T.ok(f:ShouldInsertOnlineOfflineDividerForRecruits())
        T.eq(RecruitAFriendFrameSocialViewMixin:ShouldInsertOnlineOfflineDividerForRecruits(),false)
        local row=Mixin(CreateFrame("Button"),RecruitListButtonMixin)
        row.DividerTexture,row.Background,row.Icon=row:CreateTexture(),row:CreateTexture(),row:CreateTexture()
        row.Name,row.InfoText,row.Activities=row:CreateFontString(nil, nil, "GameFontNormal"),row:CreateFontString(nil, nil, "GameFontNormal"),{}
        row:Init({isDivider=true})
        T.eq(row:GetHeight(),16)
        T.ok(not row:IsEnabled() and row.DividerTexture:IsShown())
        row:Init({isOnline=true,nameText="Recruit",nameColor=WHITE_FONT_COLOR,subStatus=Enum.RafRecruitSubStatus.Active})
        T.ok(row:IsEnabled() and not row.DividerTexture:IsShown())
        T.eq(row.InfoText:GetText(),RAF_ACTIVE_RECRUIT)
    end)
end

do
    local label="social raid gaps: "
    local function start()
        T.finally(H.snapshot())
        local st=H.stubClient({client=assert(H.clientSurface("forever",".")),widgets=true,gameData=true,
            level8=true,level9=true,uiSource=H.uiSourceDir("forever")})
        st.onUIFailure=function(path) error(path) end
        H.clock(st)
        st.character.set({lockouts={extendEnabled=true,instances={
            {name="Citadel",instanceID=12,reset=7200,locked=true,difficultyName="Heroic",link="fixture"},
            {name="Fort",instanceID=13,reset=3600,locked=false,difficultyName="Normal"},
            {name="Keep",instanceID=14,reset=900,locked=true,extendDisabled=true}},
            bosses={{name="Titan",id=91,reset=60}}}})
        return st
    end
    test(label.."roster template groups members, counts unassigned damage and resets ready checks",function()
        local st=start()
        st.character.set({group={type="raid",members={
            {name="Tank",class="WARRIOR",subgroup=2,raidRole="MAINTANK",role="TANK",readyCheck="ready"},
            {name="Healer",class="PRIEST",subgroup=2,role="HEALER",assist=true}}}})
        local f=CreateFrame("Frame",nil,UIParent,"RaidFrameSocialTemplate")
        f:Hide()
        f:Show()
        T.ok(f:IsEventRegistered("READY_CHECK"))
        T.eq(#f.groups,NUM_RAID_GROUPS)
        T.eq(#f.players,3)
        T.eq(f.groups[2].numPlayers,2)
        T.eq(tonumber(f.TankFrame.Count:GetText()),1)
        T.eq(tonumber(f.HealerFrame.Count:GetText()),1)
        T.eq(tonumber(f.DamagerFrame.Count:GetText()),1)
        local tank=f.players[2]
        T.eq(tank.CharacterName:GetText(),"Tank")
        T.eq(tank.RoleIcon.tooltipText,MAIN_TANK)
        T.eq(tank.ReadyCheck.state,"ready")
        T.ok(not tank.RoleIcon:IsShown())
        T.eq(f.players[3].LeaderIcon.tooltipText,RAID_ASSISTANT)
        f:OnEvent("READY_CHECK_FINISHED")
        T.eq(tank.ReadyCheck.fadeTimer,1.5)
        st.character.state().group.members[1].readyCheck=nil
        f:OnEvent("READY_CHECK_CONFIRM")
        T.ok(not tank.ReadyCheck:IsShown() and tank.RoleIcon:IsShown())
        st.character.set({group=false})
        f:OnEvent("GROUP_ROSTER_UPDATE")
        T.eq(#f.groups,0)
        T.ok(f.ConvertToRaidButton:IsShown() and not f.GroupsFrame:IsShown())
        T.eq(tank.ReadyCheck:GetScript("OnUpdate"),nil)
        f:Hide()
        T.ok(not f:IsEventRegistered("READY_CHECK"))
    end)
    test(label.."roster drag prefers a player swap, avoids full groups and refreshes after a missed drop",function()
        local st=start()
        st.character.set({group={type="raid",members={{name="A"},{name="B",subgroup=2}}}})
        local p=CreateFrame("Button",nil,UIParent,"RaidFrameSocialPlayerTemplate")
        local target={id=3,subgroup=2,IsMouseOver=function() return true end}
        local group={id=3,numPlayers=2,IsMouseOver=target.IsMouseOver}
        local dragging,refresh=false,0
        p.raidFrame={players={target},groups={group},UpdateContents=function() refresh=refresh+1 end}
        p.id,p.subgroup=2,1
        function p:StartMoving() dragging=true end
        function p:StopMovingOrSizing() dragging=false end
        function p:IsDragging() return dragging end
        p:OnDragStart()
        T.ok(p.DragBackground:IsShown() and not p.Background:IsShown())
        p:OnDragStop()
        T.ok(not p.DragBackground:IsShown() and p.Background:IsShown())
        T.eq(select(3,GetRaidRosterInfo(2)),2)
        T.eq(select(3,GetRaidRosterInfo(3)),1)
        target.IsMouseOver=function() return false end
        p.subgroup=2
        p:OnDragStop()
        T.eq(select(3,GetRaidRosterInfo(2)),3)
        p.subgroup,group.id,group.numPlayers=3,4,5
        p:OnDragStop()
        st.advance(.11)
        T.eq(refresh,1)
        T.eq(select(3,GetRaidRosterInfo(2)),3)
        st.character.set({group={type="raid",members={{name="Leader",leader=true}}}})
        p:OnDragStart()
        T.ok(not dragging)
    end)
    test(label.."roster assistant toggle follows leadership, side button follows lockouts",function()
        local st=start()
        st.character.set({group={type="raid",members={{name="A"}}}})
        local b=Mixin(CreateFrame("CheckButton"),RaidFrameSocialAllAssistMixin)
        b.AllText=b:CreateFontString(nil, nil, "GameFontNormal")
        b:OnShow()
        T.ok(b:IsEventRegistered("PARTY_LEADER_CHANGED") and b:IsEnabled())
        b:SetChecked(true)
        b:OnClick()
        T.ok(IsEveryoneAssistant())
        st.character.set({group={type="raid",members={{name="A",leader=true}}}})
        b:OnEvent("PARTY_LEADER_CHANGED")
        T.ok(not b:IsEnabled() and not b:GetChecked())
        b:OnHide()
        T.ok(not b:IsEventRegistered("PARTY_LEADER_CHANGED"))
        local side=Mixin(CreateFrame("Button"),SocialRaidInfoMixin)
        side:OnShow()
        T.ok(side:IsEnabled())
        local requested
        function side:SocialUIRequestToggleSideWindow(kind) requested=kind end
        side:OnClick()
        T.eq(requested,SocialUISideWindowType.RaidInfoFrame)
        st.character.set({lockouts={instances={},bosses={}}})
        side:OnEvent("UPDATE_INSTANCE_INFO")
        T.ok(not side:IsEnabled())
        side:OnHide()
        T.ok(not side:IsEventRegistered("UPDATE_INSTANCE_INFO"))
    end)
    test(label.."raid and boss at index one keep distinct selections",function()
        start()
        local f=CreateFrame("Frame",nil,UIParent,"SocialUIRaidInfoFrameTemplate")
        f:Hide()
        f:Show()
        T.ok(f:IsEventRegistered("UPDATE_INSTANCE_INFO"))
        T.eq(f.ScrollBox:GetDataProvider():GetSize(),4)
        local function find(instance)
            return f.ScrollBox:FindFrameByPredicate(function(_,d) return d.index==1 and d.isInstance==instance end)
        end
        local raid,boss=find(true),find(nil)
        T.eq(raid.name:GetText(),"Citadel")
        T.eq(boss.difficulty:GetText(),RAID_INFO_WORLD_BOSS)
        local selected={}
        raid.SetHighlightLocked=function(b,value) selected[b]=value end
        boss.SetHighlightLocked=raid.SetHighlightLocked
        raid:Click()
        T.ok(selected[raid] and f.ExtendButton:IsEnabled())
        boss:Click()
        T.ok(selected[boss] and not selected[raid] and not f.ExtendButton:IsEnabled())
        T.eq(f.selectedIndex,1)
        T.eq(f.selectedIsInstance,nil)
        f:Hide()
        T.ok(not f:IsEventRegistered("UPDATE_INSTANCE_INFO"))
    end)
    test(label.."lockout extension toggles, ignores stale index and honors disabled rows",function()
        local st=start()
        local f=Mixin(CreateFrame("Frame"),SocialUIRaidInfoFrameMixin)
        local b=Mixin(CreateFrame("Button",nil,f),SocialUIRaidInfoExtendMixin)
        f.ExtendButton=b
        b:SetWidth(80)
        b.fitTextWidthPadding=40
        f.selectedIndex,f.selectedIsInstance=1,true
        local refreshes=0
        function f:UpdateScrollAndButtons() refreshes=refreshes+1 self:UpdateButtons() end
        f:UpdateButtons()
        T.eq(b:GetText(),EXTEND_RAID_LOCK)
        T.ok(b:GetWidth()>=80 and b:GetWidth()>=b:GetTextWidth()+40)
        b:OnClick()
        T.eq(select(6,GetSavedInstanceInfo(1)),true)
        T.eq(b:GetText(),UNEXTEND_RAID_LOCK)
        b:OnClick()
        T.eq(select(6,GetSavedInstanceInfo(1)),false)
        f.selectedIndex=2
        f:UpdateButtons()
        T.eq(b:GetText(),REACTIVATE_RAID_LOCK)
        f.selectedIndex=3
        f:UpdateButtons()
        T.ok(not b:IsEnabled())
        f.selectedIndex=4
        b:OnClick()
        T.eq(refreshes,2)
        st.character.set({lockouts={extendSupported=false}})
        f:UpdateButtons()
        T.ok(not b:IsShown())
    end)
    test(label.."recycled raid row drops stale ID and extended display for a world boss",function()
        start()
        local f=Mixin(CreateFrame("Frame"),SocialUIRaidInfoFrameMixin)
        local b=CreateFrame("Button",nil,f,"SocialUIRaidInfoContentFrameTemplate")
        f:InitButton(b,{index=2,isInstance=true})
        T.eq(b.name:GetText(),DISABLED_FONT_COLOR:WrapTextInColorCode("Fort"))
        SetSavedInstanceExtend(2,true)
        f:InitButton(b,{index=2,isInstance=true})
        T.eq(b.instanceID,13)
        T.ok(b.extended:IsShown())
        b:OnMouseDown()
        T.eq(select(4,b.name:GetPoint()),7)
        b:OnMouseUp()
        T.eq(select(4,b.name:GetPoint()),5)
        f:InitButton(b,{index=1})
        T.eq(b.instanceID,nil)
        T.ok(not b.extended:IsShown())
        T.eq(b.name:GetText(),"Titan")
    end)
end

for _,client in ipairs({"era","forever"}) do
    local label="community chat gaps: "..client.." "
    local function start()
        T.finally(H.snapshot())
        local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,
            level8=true,level9=true,uiSource=H.uiSourceDir(client)})
        st.onUIFailure=function(path) error(path) end
        H.stub(_G,"GetServerTime",function() return 4 end)
        local club={clubId=42,name="Test",clubType=Enum.ClubType.Character,broadcast="",
            privileges={canCreateStream=true,canSetStreamName=true,canSetStreamSubject=true,canSetStreamAccess=true,
                canCreateMessage=true,canEditOwnMessage=true,canDestroyOwnMessage=true},
            members={{memberId=4,name="Author",isSelf=true}},
            streams={{streamId=1,name="General",creationTime=1,subject="First",streamType=Enum.ClubStreamType.Other,subscribed=true,
                messages={{messageId={epoch=4,position=1},content="First",author={name="Author",memberId=4}}}},
                {streamId=2,name="Events",creationTime=2,streamType=Enum.ClubStreamType.Other}}}
        st.character.set({social={clubsEnabled=true,clubs={club},clubLimits={[club.clubType]={maximumNumberOfStreams=4}},clubNameErrors={[9]="Invalid"},
            clubTextRules={[club.clubType]={[Enum.ClubFieldType.ClubStreamSubject]={results={Crafts=9}},
                [Enum.ClubFieldType.ClubStreamName]={results={Invalid=9}}}}}})
        local f=CreateFrame("Frame")
        f.sid=1
        function f:GetSelectedClubId() return 42 end
        function f:GetSelectedStreamId() return self.sid end
        function f:GetSelectedStreamForClub(id) return C_Club.GetStreamInfo(id,self.sid) end
        function f:RegisterDialogShown(dialog) self.dialog=dialog end
        function f:RegisterCallback() end
        function f:UnregisterCallback() end
        return f
    end
    test(label.."calendar broadcasts deduplicate per club and distinguish an ongoing event",function()
        local f=start()
        local chat=Mixin(CreateFrame("Frame",nil,f),CommunitiesChatMixin)
        local lines={}
        chat.eventsSent={}
        chat.MessageFrame={AddMessage=function(_,text) lines[#lines+1]=text end}
        local date={year=2027,month=1,monthDay=10,weekday=1,hour=10,minute=15}
        T.ok(CalendarUtil.AreDatesEqual(date,{year=2027,month=1,monthDay=10}))
        T.ok(not CalendarUtil.AreDatesEqual(date,{year=2028,month=1,monthDay=10}))
        T.eq(CalendarUtil.GetCalendarInviteStatusInfo(-1),CALENDAR_INVITESTATUS_INFO.UNKNOWN)
        local event={eventID=32,startTime=date,monthDay=10,inviteStatus=Enum.CalendarStatus.Available}
        H.stub(C_Calendar,"GetClubCalendarEvents",function() return {event} end)
        H.stub(C_Calendar,"GetEventIndexInfo",function() return {offsetMonths=0,monthDay=10,eventIndex=1} end)
        H.stub(C_Calendar,"GetDayEvent",function() return {title="Raid"} end)
        -- Era's shared helper references links and labels absent from its census.
        if client=="era" then
            H.stub(_G,"GetCalendarEventLink",function() return "Raid" end)
            H.stub(_G,"COMMUNITIES_CALENDAR_CHAT_EVENT_TITLE_FORMAT","[%s]")
            H.stub(_G,"COMMUNITIES_CALENDAR_ONGOING_EVENT_PREFIX","Ongoing")
            H.stub(_G,"COMMUNITIES_CALENDAR_TODAY","Today")
            H.stub(_G,"COMMUNITIES_CALENDAR_EVENT_FORMAT","%s %s")
            H.stub(_G,"COMMUNITIES_CALENDAR_CHAT_EVENT_BROADCAST_FORMAT","%s %s %s")
        end
        chat:AddUpcomingEventMessages(42)
        chat:AddUpcomingEventMessages(42)
        chat:AddUpcomingEventMessages(51)
        T.eq(#lines,2)
        T.ok(lines[1]:find("Raid",1,true))
        chat:AddOngoingEventMessages(42)
        T.eq(#lines,3)
        T.ok(lines[3]:find(COMMUNITIES_CALENDAR_ONGOING_EVENT_PREFIX,1,true))
    end)
    if client=="forever" then
        test(label.."Discord links retain large identifiers and redact destroyed content",function()
            start()
            local author={name="Fixture",bnetAccountId=32,discordInfo={fromDiscord=true,globalName="Fixture",userID="999",hasAttachment=true}}
            local m={author=author,content="First",messageId={epoch=1700000000000000,position=22}}
            local text=CommunitiesChatMixin:FormatMessage(42,1,m)
            T.ok(text:find("discorduserCommunity:32:999:42:1:1700000000000000:22",1,true))
            T.ok(text:find(DISCORD_MESSAGE_ATTACHMENT,1,true))
            m.destroyed=true
            local hidden=CommunitiesChatMixin:FormatMessage(42,1,m)
            T.ok(not hidden:find("First",1,true) and not hidden:find(DISCORD_MESSAGE_ATTACHMENT,1,true))
        end)
    end
    test(label.."menus select a stream and attach the active one to chat",function()
        local f=start()
        function f:GetPrivilegesForClub(id) return C_Club.GetClubPrivileges(id) end
        function f:SelectStream(id,sid) self.sid=sid end
        function f:ShowCreateChannelDialog() self.create=true end
        local d=CreateFrame("DropdownButton",nil,f,"StreamDropdownTemplate")
        d:SetupMenu()
        d:GenerateMenu()
        local menu=d:GetMenuDescription()
        T.eq(menu:GetTag(),"MENU_COMMUNITIES_STREAM")
        local second,create
        for _,item in menu:EnumerateElementDescriptions() do
            if item:GetData() and item:GetData().streamId==2 then second=item end
            if MenuUtil.GetElementText(item)==GREEN_FONT_COLOR:WrapTextInColorCode(COMMUNITIES_CREATE_CHANNEL) then create=item end
        end
        T.ok(not second:IsSelected())
        second:Pick("MouseButton","LeftButton")
        T.eq(f.sid,2)
        T.ok(second:IsSelected())
        create:Pick("MouseButton","LeftButton")
        T.ok(f.create)
        local add=CreateFrame("DropdownButton",nil,f,"AddToChatButtonTemplate")
        add:Hide()
        add:Show()
        add:GenerateMenu()
        local root=add:GetMenuDescription()
        T.eq(root:GetTag(),"MENU_COMMUNITIES_ADD_TO_CHAT")
        local first
        for _,item in root:EnumerateElementDescriptions() do if item:GetData()==1 then first=item end end
        T.ok(first)
        first:Pick("MouseButton","LeftButton")
        T.ok(first:IsSelected())
        first:Pick("MouseButton","LeftButton")
        T.ok(not first:IsSelected())
    end)
    test(label.."stream edits reject invalid names and persist a valid description and access flag",function()
        local f=start()
        local d=CreateFrame("Frame",nil,f,"CommunitiesEditStreamDialogTemplate")
        d:ShowCreateDialog(42)
        T.eq(d:GetWidth(),350)
        T.ok(not d.Delete:IsShown())
        d.NameEdit:SetText("Invalid")
        d.Accept:Click()
        T.ok(d:IsShown())
        T.eq(#C_Club.GetStreams(42),2)
        d.NameEdit:SetText("Trade")
        -- The source validates the name twice, even for the subject rule.
        d.Description.EditBox:SetText("Crafts")
        d.Accept:Click()
        T.ok(not d:IsShown())
        local created=C_Club.GetStreamInfo(42,3)
        T.eq(created.subject,"Crafts")
        d:ShowEditDialog(42,created)
        T.ok(d.Delete:IsShown())
        d.NameEdit:SetText("Sales")
        d.TypeCheckbox:SetChecked(true)
        d.Accept:Click()
        local edited=C_Club.GetStreamInfo(42,3)
        T.eq(edited.name,"Sales")
        T.ok(edited.leadersAndModeratorsOnly)
    end)
    test(label.."notification rows save all filters and release on refresh",function()
        local f=start()
        local d=Mixin(CreateFrame("Frame",nil,f),CommunitiesNotificationSettingsDialogMixin)
        local child=CreateFrame("Frame")
        child.QuickJoinButton,child.SettingsLabel,child.Separator=CreateFrame("CheckButton"),child:CreateFontString(),child:CreateTexture()
        d.ScrollFrame={Child=child}
        d.CommunitiesListDropdown=CreateFrame("Frame")
        function d.CommunitiesListDropdown:OnClubSelected() end
        d:OnLoad()
        d:SelectClub(42)
        T.eq(d:GetSelectedClubId(),42)
        T.eq(d.buttonPool:GetNumActive(),2)
        d:SetAll(Enum.ClubStreamNotificationFilter.All)
        d:SaveSettings()
        local settings=C_Club.GetClubStreamNotificationSettings(42)
        T.eq(#settings,2)
        T.eq(settings[1].filter,Enum.ClubStreamNotificationFilter.All)
        d.clubId=nil
        d:Refresh()
        T.eq(d.buttonPool:GetNumActive(),0)
    end)
    test(label.."subscribed edit box sends once, updates by message ID and clears focus",function()
        local f=start()
        local chat=CreateFrame("Frame",nil,f,"CommunitiesChatTemplate")
        f.Chat=chat
        chat:Hide()
        chat:Show()
        T.ok(chat:IsEventRegistered("CLUB_MESSAGE_ADDED"))
        local log=chat.MessageFrame
        T.eq(log:GetNumMessages(),1)
        local edit=CreateFrame("EditBox",nil,f,"CommunitiesChatEditBoxTemplate")
        CommunitiesChatEditBox_OnFocusGained(edit)
        T.eq(ChatFrameUtil.GetChatFocusOverride(),edit)
        edit:SetText("Second")
        CommunitiesChatEditBox_OnEnterPressed(edit)
        T.eq(edit:GetText(),"")
        local id=C_Club.GetMessageRanges(42,1)[1].newestMessageId
        T.eq(C_Club.GetMessageInfo(42,1,id).content,"Second")
        CommunitiesChatEditBox_OnHide(edit)
        T.ok(ChatFrameUtil.GetChatFocusOverride()~=edit)
        chat:DisplayChat()
        T.eq(log:GetNumMessages(),2)
        C_Club.EditMessage(42,1,id,"Fixed")
        chat:OnEvent("CLUB_MESSAGE_UPDATED",42,1,id)
        T.ok(log:GetMessageInfo(2):find("Fixed",1,true))
        T.ok(log:GetMessageInfo(1):find("First",1,true))
        C_Club.DestroyMessage(42,1,id)
        chat:OnEvent("CLUB_MESSAGE_UPDATED",42,1,id)
        T.ok(not log:GetMessageInfo(2):find("Fixed",1,true))
        f.sid=2
        chat:SendMessage("Ignored")
        T.eq(#C_Club.GetMessagesBefore(42,2,nil,10),0)
        chat:Hide()
        T.ok(not chat:IsEventRegistered("CLUB_MESSAGE_ADDED"))
    end)
    test(label.."history pages drop inclusive boundary and member updates unsubscribe after last club",function()
        local f=start()
        local chat=Mixin(CreateFrame("Frame",nil,f),CommunitiesChatMixin)
        chat.pendingMemberInfo={}
        local rows={}
        function chat:AddMessage(id,sid,m,backfill)
            T.ok(backfill)
            rows[#rows+1]=m.content
        end
        -- Equal epoch, distinct position. The source drops this boundary row too.
        chat.messageRangeOldest={epoch=4,position=2}
        H.stub(C_Club,"GetMessagesBefore",function(_,_,_,limit)
            T.eq(limit,100)
            return {{content="Old",messageId={epoch=1,position=1}},
                {content="Middle",messageId={epoch=3,position=1}},
                {content="First",messageId={epoch=4,position=1}}}
        end)
        H.stub(C_Club,"IsBeginningOfStream",function() return false end)
        H.stub(C_Club,"RequestMoreMessagesBefore",function() return true end)
        chat:RequestMoreHistory()
        T.same(rows,{"Middle","Old"})
        T.eq(chat.messageRangeOldest.epoch,1)
        chat:RegisterForMemberUpdate(42,4)
        chat:RegisterForMemberUpdate(42,4)
        chat:RegisterForMemberUpdate(53,1)
        T.eq(#chat.pendingMemberInfo[42],1)
        function chat:RefreshMessages(predicate)
            T.ok(predicate(nil,nil,nil,nil,42,nil,nil,4)~=predicate(nil,nil,nil,nil,53,nil,nil,1))
        end
        chat:OnEvent("CLUB_MEMBER_UPDATED",42,4)
        T.ok(chat:IsEventRegistered("CLUB_MEMBER_UPDATED"))
        chat:OnEvent("CLUB_MEMBER_UPDATED",53,1)
        T.ok(not chat:IsEventRegistered("CLUB_MEMBER_UPDATED"))
    end)
end

for _,client in ipairs({"era","forever"}) do
    local label="club settings gaps: "..client.." "
    local function start(listed,noLocales)
        T.finally(H.snapshot())
        local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,
            level8=true,level9=true,uiSource=H.uiSourceDir(client)})
        st.onUIFailure=function(path) error(path) end
        H.clock(st)
        st.fireEvent=function(event,...)
            local d=CommunitiesSettingsDialog
            if d:IsEventRegistered(event) then d:GetScript("OnEvent")(d,event,...) end
            return 1
        end
        if not noLocales then st.capi.set({locale={available={{localeId=11,localeName="enUS"}}}}) end
        local kind=Enum.ClubType.Character
        st.character.set({social={clubsEnabled=true,clubAvatars={[kind]={31,56}},
            clubAvatarTextures={[kind]={[31]=9001,[56]=9002}},
            clubs={{clubId=12,name="Oak",shortName="OK",description="Tree",broadcast="Hello",avatarId=31,clubType=kind,
                crossFaction=true,privileges={canSetName=true,canSetBroadcast=true,canSetDescription=true,canSetAvatar=true},
                members={{memberId=1,faction=1,isSelf=true,role=Enum.ClubRoleIdentifier.Owner},{memberId=2,faction=2}}}},
            finder={enabled=listed==true,postings=listed and {{clubId=12,clubFinderGUID="A",name="Oak",minILvl=15,
                recruitmentFlags=0,comment="Members wanted",recruitingSpecIds={},recruitmentLocale=11}} or {}}}})
        -- Initialize the Communities panel before opening its standalone dialog.
        T.eq(CommunitiesFrame:IsShown(),false)
        return st
    end
    test(label.."stock dialogs load without locale fixtures and accept a later locale",function()
        local st=start(false,true)
        local f=CommunitiesSettingsDialog
        T.ok(not f:IsShown() and not CommunitiesAvatarPicker_IsShown())
        T.eq(#GetAvailableLocaleInfo(),0)
        st.capi.set({locale={available={{localeId=11,localeName="enUS"}}}})
        OpenCommunitiesSettingsDialog(12)
        T.ok(f.LanguageDropdown:IsLocale(11))
        CloseCommunitiesSettingsDialog()
        T.ok(not f:IsShown())
    end)
    test(label.."settings reject blank names, cancel drafts and persist edits",function()
        start()
        OpenCommunitiesSettingsDialog(12)
        local f=CommunitiesSettingsDialog
        T.eq(f:GetClubId(),12)
        T.eq(f:GetName(),"Oak")
        T.eq(f:GetShortName(),"OK")
        T.eq(f:GetMessageOfTheDay(),"Hello")
        T.ok(f:IsShown() and not f.CrossFactionToggle.CheckButton:IsEnabled())
        T.eq(f:GetHeight(),480)
        f.NameEdit:SetText("")
        f.NameEdit:GetScript("OnTextChanged")(f.NameEdit,true)
        T.ok(not f.Accept:IsEnabled())
        f.NameEdit:SetText("Draft")
        f.NameEdit:GetScript("OnTextChanged")(f.NameEdit,true)
        T.ok(f.Accept:IsEnabled())
        f.Cancel:Click()
        T.ok(not f:IsShown())
        OpenCommunitiesSettingsDialog(12)
        T.eq(f:GetName(),"Oak")
        f.NameEdit:SetText("Birch")
        f.Description.EditBox:SetText("New")
        f.Accept:Click()
        T.ok(not f:IsShown())
        T.eq(C_Club.GetClubInfo(12).name,"Birch")
        T.eq(C_Club.GetClubInfo(12).description,"New")
    end)
    test(label.."avatar grid cancels or commits selection to the draft only",function()
        start()
        OpenCommunitiesSettingsDialog(12)
        local f,p=CommunitiesSettingsDialog,CommunitiesAvatarPickerDialog
        f.ChangeAvatarButton:Click()
        T.ok(CommunitiesAvatarPicker_IsShown() and not f:IsShown())
        T.ok(p:GetAttribute("shown") and p:IsEventRegistered("AVATAR_LIST_UPDATED"))
        T.eq(p:GetAvatarId(),31)
        T.eq(p.ScrollBox:GetDataProvider():GetSize(),2)
        local function choose()
            local b=p.ScrollBox:FindFrame(2)
            T.eq(b.avatarId,56)
            T.eq(b.Icon:GetTexture(),9002)
            b:Click()
            T.eq(p:GetAvatarId(),56)
        end
        choose()
        p.Selector.CancelButton:Click()
        T.ok(f:IsShown() and not p:IsShown())
        T.eq(f:GetAvatarId(),31)
        f.ChangeAvatarButton:Click()
        choose()
        p.Selector.OkayButton:Click()
        T.ok(not p:IsEventRegistered("AVATAR_LIST_UPDATED"))
        T.eq(f:GetAvatarId(),56)
        T.eq(C_Club.GetClubInfo(12).avatarId,31)
        f.Accept:Click()
        T.eq(C_Club.GetClubInfo(12).avatarId,56)
    end)
    test(label.."listing waits for the club finder response then populates controls",function()
        local st=start(true)
        OpenCommunitiesSettingsDialog(12)
        local f=CommunitiesSettingsDialog
        T.ok(f.waitingForResponseToShow and not f:IsShown())
        st.advance(.01)
        T.ok(f:IsShown() and not f.waitingForResponseToShow)
        T.eq(f:GetDescription(),"Members wanted")
        T.eq(f.MinIlvlOnly.EditBox:GetNumber(),15)
        T.ok(f.MinIlvlOnly.Button:GetChecked())
        T.eq(f:GetHeight(),740)
        f:SetDisabledStateOnCommunityFinderOptions(true)
        T.ok(not f.ClubFocusDropdown:IsEnabled())
        f:OnEvent("CLUB_FINDER_POST_UPDATED")
        T.ok(not f:IsShown() and not f:IsEventRegistered("CLUB_FINDER_POST_UPDATED"))
    end)
    test(label.."role selections are idempotent and retain only selected specs",function()
        start()
        local b=CreateFrame("DropdownButton",nil,UIParent,"ClubFinderLookingForDropdownTemplate")
        b:SetupMenu()
        b:ModifyTrackedSpecList("One","Class",7,true)
        b:ModifyTrackedSpecList("One","Class",7,true)
        b:ModifyTrackedSpecList("Two","Class",8,true)
        T.eq(b.checkedCount,2)
        b:ModifyTrackedSpecList("One","Class",7,false)
        T.eq(b.checkedCount,1)
        T.same(b:GetSpecsList(),{8})
        T.eq(b:IsSpecInList(8).specName,"Two")
        b:SetupMenu()
        T.eq(b.checkedCount,0)
    end)
end

for _,client in ipairs({"era","forever"}) do
    local label="guild control gaps: "..client.." "
    local function start()
        T.finally(H.snapshot())
        local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,
            level8=true,level9=true,uiSource=H.uiSourceDir(client)})
        st.onUIFailure=function(path) error(path) end
        H.clock(st)
        if client=="era" then C_CVar.SetCVar("useClassicGuildUI","0") end
        st.character.set({guild={name="Oak",rankIndex=0,ranks={"Leader","Officer","Veteran","Member","Trial","Guest"},
            members={{name="Scout",guid="S",rankIndex=2}},rankFlags={[2]={[15]=true,[22]=true},[5]={[18]=true}},
            bank={tabCost=5000,tabs={{name="Trade",icon=11}},rankPermissions={
                [2]={goldLimit=20,tabs={{canView=true,canDeposit=false,canUpdateText=true,numWithdrawals=4}}},
                [3]={goldLimit=0,tabs={{canView=false,canDeposit=false,numWithdrawals=0}}}}}}})
        return st
    end
    local function pick(d,id)
        d:GenerateMenu()
        for _,item in d:GetMenuDescription():EnumerateElementDescriptions() do
            if item:GetData()==id then item:Pick("MouseButton","LeftButton") return end
        end
        error("missing guild menu choice "..id)
    end
    test(label.."rank rows track member associations, shifting and authenticator restrictions",function()
        start()
        local ui=GuildControlUI
        ui:Show()
        T.eq(ui.selectedTab,1)
        T.ok(ui:IsEventRegistered("GUILD_RANKS_UPDATE"))
        local officer,veteran=GuildControlUIRankOrderFrameRank2,GuildControlUIRankOrderFrameRank3
        T.eq(veteran.nameBox:GetText(),"Veteran")
        T.ok(not veteran.deleteButton:IsEnabled())
        T.eq(veteran.deleteButton.tooltip,ERR_GUILD_RANK_IN_USE)
        T.ok(not GuildControlUIRankOrderFrameRank6.deleteButton:IsEnabled())
        T.eq(GuildControlUIRankOrderFrameRank6.deleteButton.tooltip,AUTHENTICATOR_GUILD_RANK_CHANGE)
        veteran.upButton:Click()
        T.eq(GuildControlGetRankName(2),"Veteran")
        T.eq(C_GuildInfo.GetGuildRankOrder("S"),2)
        T.ok(not officer.downButton:IsEnabled())
        GuildControlUI_OnEvent(ui,"GUILD_RANKS_UPDATE")
        T.eq(officer.nameBox:GetText(),"Veteran")
        T.ok(officer.downButton:IsEnabled())
        ui.orderFrame.newButton:Click()
        GuildControlUI_OnEvent(ui,"GUILD_RANKS_UPDATE")
        T.eq(GuildControlGetNumRanks(),7)
        GuildControlUIRankOrderFrameRank7.deleteButton:Click()
        GuildControlUI_OnEvent(ui,"GUILD_RANKS_UPDATE")
        T.eq(GuildControlGetNumRanks(),6)
        T.ok(not GuildControlUIRankOrderFrameRank7:IsShown())
    end)
    test(label.."permission selection guards occupied ranks, flags and gold withdrawal drafts",function()
        start()
        local ui=GuildControlUI
        ui:Show()
        pick(ui.dropdown,2)
        T.eq(ui.currFrame,GuildControlUIRankSettingsFrame)
        T.ok(ui.rankPermFrame.OfficerCheckbox:GetChecked())
        local gold=ui.rankPermFrame.goldBox
        T.eq(tonumber(gold:GetText()),20)
        T.ok(not gold.mask:IsShown())
        local b=GuildControlUIRankSettingsFrameCheckbox5
        b:Click()
        T.eq(ui.numSkipUpdates,1)
        GuildControlSaveRank("Officer")
        T.ok(C_GuildInfo.GuildControlGetRankFlags(2)[5])
        pick(ui.rankPermFrame.dropdown,3)
        T.eq(GuildControlGetRank(),3)
        T.ok(gold.mask:IsShown())
        T.eq(GuildControlUIRankSettingsFrameCheckbox18.tooltipFrame.tooltip,AUTHENTICATOR_GUILD_RANK_IN_USE)
        pick(ui.rankPermFrame.dropdown,6)
        T.eq(GuildControlUIRankSettingsFrameCheckbox18.tooltipFrame.tooltip,AUTHENTICATOR_GUILD_RANK_LAST)
        pick(ui.rankPermFrame.dropdown,2)
        gold:SetFocus()
        gold:SetText("27")
        gold:ClearFocus()
        T.eq(GetGuildBankWithdrawGoldLimit(),27)
        T.eq(GuildControlGetRankName(2),"Officer")
    end)
    test(label.."bank controls bind the selected rank, mask hidden tabs and honor purchase funds",function()
        start()
        local ui=GuildControlUI
        ui:Show()
        pick(ui.dropdown,3)
        local tab=GuildControlBankTab1
        T.eq(tab.owned.tabName:GetText(),"Trade")
        T.ok(tab.owned.viewCB:GetChecked() and not tab.owned.depositCB:GetChecked())
        T.eq(tonumber(tab.owned.editBox:GetText()),4)
        T.ok(GuildControlBankTab2.buy:IsShown() and not GuildControlBankTab2.buy.button:IsEnabled())
        tab.owned.depositCB:Click()
        T.eq(select(2,GetGuildBankTabPermissions(1)),true)
        tab.owned.editBox:SetText("8")
        GuildControlUI_SetBankTabWithdrawChange(tab.owned.editBox)
        T.eq(select(4,GetGuildBankTabPermissions(1)),8)
        pick(ui.bankTabFrame.dropdown,3)
        T.ok(not tab.owned.depositCB:IsEnabled() and tab.owned.editBox.mask:IsShown())
        T.eq(select(4,GetGuildBankTabPermissions(1)),0)
    end)
    test(label.."packaged purchase controls stay disabled when the price is unknown",function()
        T.finally(H.snapshot())
        local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,level8=true,level9=true})
        st.character.set({guild={name="Oak",rankIndex=0,ranks={"Leader","Officer"},bank={tabs={}}}})
        GuildControlUI:Show()
        pick(GuildControlUI.dropdown,3)
        T.ok(not GuildControlBankTab1.buy.button:IsEnabled())
        T.ok(not GuildControlBankTab1.buy.money:IsShown())
    end)
    if client=="era" then
        test(label.."classic popup isolates pending permissions and commits only on accept",function()
            start()
            local f=GuildControlPopupFrame
            f:Show()
            T.eq(GuildControlGetRank(),1)
            T.ok(not GuildControlPopupFrameCheckbox5:IsEnabled())
            pick(GuildControlPopupFrameDropdown,2)
            T.ok(GuildControlPopupFrameCheckbox5:IsEnabled())
            SetPendingGuildBankTabPermissions(1,2,true)
            SetPendingGuildBankTabWithdraw(1,7)
            T.eq(select(2,GetGuildBankTabPermissions(1)),false)
            pick(GuildControlPopupFrameDropdown,3)
            pick(GuildControlPopupFrameDropdown,2)
            T.eq(PENDING_GUILDBANK_PERMISSIONS[1].withdraw,nil)
            GuildControlTabPermissionsDepositItems:Click()
            GuildControlWithdrawItemsEditBox:SetText("8")
            GuildControlWithdrawItemsEditBox:GetScript("OnTextChanged")(GuildControlWithdrawItemsEditBox,true)
            GuildControlWithdrawGoldEditBox:SetText("12")
            GuildControlWithdrawGoldEditBox:GetScript("OnTextChanged")(GuildControlWithdrawGoldEditBox,true)
            T.eq(f.goldChanged,1)
            GuildControlPopupFrameCheckbox5:Click()
            GuildControlPopupFrameEditBox:SetText("Deputy")
            GuildControlPopupAcceptButton:Click()
            T.eq(GuildControlGetRankName(2),"Deputy")
            T.eq(GetGuildBankWithdrawGoldLimit(),12)
            T.ok(C_GuildInfo.GuildControlGetRankFlags(2)[5])
            T.eq(select(2,GetGuildBankTabPermissions(1)),true)
            T.eq(select(4,GetGuildBankTabPermissions(1)),8)
            T.ok(not GuildControlPopupAcceptButton:IsEnabled())
            f:Hide()
            T.eq(FriendsFrame.guildControlShow,0)
        end)
    else
        test(label.."Discord refresh and guild checkboxes follow settings events",function()
            start()
            local ui=GuildControlUI
            local refreshed=0
            ui.rankUpdate=function() refreshed=refreshed+1 end
            local frame=ui.discordFrame
            T.ok(frame:IsEventRegistered("DISCORD_LINK_UPDATE"))
            frame:GetScript("OnEvent")(frame,"DISCORD_LINK_UPDATE")
            T.eq(refreshed,1)
            ui.selectedDiscordServer,ui.selectedDiscordChannel=2,3
            ResetDiscordSettings()
            T.eq(ui.selectedDiscordChannel,-1)
            T.eq(ui.selectedDiscordServer,-1)
            local linked=CreateFrame("Frame",nil,ui,"DiscordLinkedTemplate")
            H.stub(C_Discord,"IsGuildSettingSet",function(key) return key==Enum.DiscordGuildSettings.SeparateStream end)
            GuildControlDiscord_Loaded_OnEvent(linked,"DISCORD_GUILD_SETTINGS_UPDATE")
            T.ok(linked.SeparateStream.Button:GetChecked())
        end)
    end
end

do
    local label="guild rename gaps: "
    for _,client in ipairs({"era","forever"}) do
        test(label..client.." timed callbacks supersede old checks and allow explicit cancellation",function()
            T.finally(H.snapshot())
            local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,
                level8=true,level9=true,uiSource=H.uiSourceDir(client)})
            H.clock(st)
            local f=CreateFromMixins(TimedCallbackMixin)
            local n=0
            f:SetCheckDelaySeconds(.25)
            f:RunCallbackAsync(function() n=n+1 end)
            f:RunCallbackAsync(function() n=n+2 end)
            st.advance(.24)
            T.eq(n,0)
            st.advance(.02)
            T.eq(n,2)
            f:RunCallbackAsync(function() n=n+4 end)
            f:ClearTimer()
            st.advance(.3)
            T.eq(n,2)
        end)
    end
    local function start(rank,override)
        T.finally(H.snapshot())
        local st=H.stubClient({client=assert(H.clientSurface("forever",".")),widgets=true,gameData=true,
            level8=true,level9=true,uiSource=H.uiSourceDir("forever")})
        st.onUIFailure=function(path) error(path) end
        H.clock(st)
        local rename={isNameChangeEnabled=true,currentGuildMoney=400,renamePrice=200,
            nameErrors={Bad=Enum.GuildErrorType.NameInvalid},errorTokens={Bad="GUILD_RENAME_ERROR_NAME_INVALID"}}
        for k,v in pairs(override or {}) do rename[k]=v end
        st.character.set({interaction={type=Enum.PlayerInteractionType.GuildRename},
            guild={name="Elm",rankIndex=rank,rename=rename}})
        local f=GuildRenameFrame
        st.fireEvent=function(event,...)
            if f:IsEventRegistered(event) then f:GetScript("OnEvent")(f,event,...) end
            return 1
        end
        local function advance(seconds)
            local _,err=st.advance(seconds)
            T.eq(err,nil)
        end
        PlayerInteractionFrameManagerMixin:ShowFrame(Enum.PlayerInteractionType.GuildRename)
        T.ok(f:IsShown() and f.Spinner:IsShown() and not f:HasStatus())
        advance(.01)
        T.ok(f:HasStatus() and not f.Spinner:IsShown())
        return f,advance
    end
    test(label.."name checks debounce input and purchase requires a confirmed valid name",function()
        local f,advance=start(0)
        local flow=f.RenameFlow
        T.ok(flow:IsShown() and not f.TitleFlow:IsShown())
        T.eq(flow:GetManager(),f)
        T.eq(f:GetExecuteNameChangeStatus(),Enum.GuildErrorType.NameInvalid)
        local function enter(text)
            flow.NameBox:SetText(text)
            flow.NameBox:GetScript("OnTextChanged")(flow.NameBox,true)
        end
        enter("Bad")
        advance(.99)
        T.ok(flow.Spinner:IsShown())
        advance(.02)
        T.ok(flow.Spinner:IsShown())
        advance(.01)
        T.eq(flow.StatusText:GetText(),GUILD_RENAME_ERROR_NAME_INVALID)
        T.ok(not f.ContextButton:IsEnabled())
        enter("Oak")
        advance(1.01)
        advance(.01)
        T.eq(f:GetNameCheckStatus(),"Oak")
        T.ok(f.ContextButton:IsEnabled() and not flow.Spinner:IsShown())
        f.ContextButton:Click()
        local d=StaticPopup_FindVisible("CONFIRM_PURCHASE_GUILD_RENAME")
        T.ok(d)
        T.eq(GetGuildInfo("player"),"Elm")
        d:GetButton1():Click()
        T.ok(f:IsShown())
        advance(.01)
        T.eq(GetGuildInfo("player"),"Oak")
        T.ok(not f:IsShown() and not C_PlayerInteractionManager.IsInteractingWithNpcOfType(Enum.PlayerInteractionType.GuildRename))
    end)
    test(label.."cooldown and refund use the virtual clock and wait for a new status",function()
        local f,advance=start(0,{oldGuildName="Oak",nextRenameTime=121,refundEligibleEndTime=61,refundAmount=200})
        local title=f.TitleFlow
        T.ok(title:IsShown() and not title.RenameOption:IsEnabled())
        T.ok(title.RefundOption:IsShown())
        T.eq(f:GetNameChangeRequestStatus(),Enum.GuildErrorType.InCooldown)
        title.RefundOption:Click()
        local d=StaticPopup_FindVisible("CONFIRM_GUILD_RENAME_REFUND")
        T.ok(d and d.timeleft>59 and d.timeleft<=60)
        d:GetButton1():Click()
        T.ok(f:HasStatus())
        advance(.01)
        T.ok(not f:HasStatus() and f.Spinner:IsShown())
        advance(.01)
        title:OnUpdate()
        T.ok(not title.RefundOption:IsShown())
        advance(121)
        title:OnUpdate()
        T.ok(title.RenameOption:IsEnabled())
        title.RenameOption:Click()
        T.ok(f.RenameFlow:IsShown())
    end)
    test(label.."permission denial, disabled renames, insufficient funds and expiring reservations",function()
        local f,advance=start(2)
        f.TitleFlow:OnUpdate()
        T.eq(f.TitleFlow.Description:GetText(),GUILD_RENAME_ERROR_NO_PERMISSION)
        T.ok(not f.TitleFlow.RenameOption:IsShown())
        f:OnGuildRenameStatusUpdate({isPlayerGuildMaster=true,isNameChangeEnabled=false,nextRenameTime=0,refundEligibleEndTime=0})
        T.eq(f.TitleFlow.Description:GetText(),GUILD_RENAME_OPTIONS_DESCRIPTION_DISABLED)
        f:OnGuildRenameStatusUpdate({isPlayerGuildMaster=true,isNameChangeEnabled=true,currentGuildMoney=1,
            renamePrice=2,reservedName="Fir",reservedNameExpirationTime=GetTime()+.5})
        T.eq(f.RenameFlow.NameBox:GetText(),"Fir")
        T.eq(f.RenameFlow:GetDesiredName(),"Fir")
        T.ok(f:NameMatchesExistingReservation("Fir"))
        T.eq(f.ContextButton.renameStatus,Enum.GuildErrorType.NotEnoughMoney)
        f.ContextButton:OnEnter()
        T.eq(f.ContextButton.tooltip,GUILD_RENAME_ERROR_NOT_ENOUGH_MONEY)
        f.ContextButton:OnLeave()
        advance(.51)
        T.eq(f:GetReservedName(),nil)
    end)
    test(label.."rename alerts respect left click restrictions and open guild information",function()
        T.finally(H.snapshot())
        H.stubClient({client=assert(H.clientSurface("forever",".")),widgets=true,gameData=true,
            level8=true,level9=true,uiSource=H.uiSourceDir("forever")})
        local blocked,opened,display=true,0,nil
        local alert=CreateFrame("Button",nil,UIParent,"GuildRenamedAlertFrameTemplate")
        alert.GetAlertContainer=function() return {IsLeftClickingAlertsBlocked=function() return blocked end} end
        H.stub(_G,"GuildFrame",CreateFrame("Frame"))
        GuildFrame:Hide()
        H.stub(_G,"ToggleGuildFrame",function() opened=opened+1 GuildFrame:Show() end)
        H.stub(_G,"CommunitiesFrame",{SetDisplayMode=function(_,mode) display=mode end})
        alert:Click()
        T.eq(opened,0)
        T.eq(display,nil)
        blocked=false
        alert:Click()
        T.eq(opened,1)
        T.eq(display,COMMUNITIES_FRAME_DISPLAY_MODES.GUILD_INFO)
        alert:Click()
        T.eq(opened,1)
    end)
end

for _,client in ipairs({"era","forever"}) do
    local label="resize layout gaps: "..client.." "
    local function start()
        T.finally(H.snapshot())
        local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,
            level8=true,level9=true,uiSource=H.uiSourceDir(client)})
        st.onUIFailure=function(path) error(path) end
        return CreateFrame("Frame",nil,UIParent,"ResizeLayoutFrame")
    end
    test(label.."unanchored frames combine scaled children and regions with padding",function()
        local parent=start()
        parent:SetScale(2)
        parent:SetWidthPadding(7)
        parent:SetHeightPadding(3)
        local icon=parent:CreateTexture()
        icon:SetSize(40,20)
        icon:SetPoint("BOTTOMLEFT",parent,"BOTTOMLEFT",5,6)
        local child=CreateFrame("Frame",nil,parent)
        child:SetSize(10,8)
        child:SetPoint("BOTTOMLEFT",parent,"BOTTOMLEFT",-4,-3)
        parent:Layout()
        T.eq(parent:GetWidth(),56)
        T.eq(parent:GetHeight(),32)
        T.eq(parent:GetNumPoints(),0)
        child:Hide()
        parent:Layout()
        T.eq(parent:GetWidth(),47)
        child.includeAsLayoutChildWhenHidden=true
        parent:SetMinimumWidth(60)
        parent:SetMaximumWidth(75)
        parent:Layout()
        T.eq(parent:GetWidth(),60)
        T.eq(parent:GetHeight(),32)
        parent:SetPoint("CENTER")
        parent:SetFixedWidth(82)
        parent:Layout()
        T.eq(parent:GetWidth(),82)
        T.eq(parent:GetHeight(),32)
        T.eq(parent:GetNumPoints(),1)
        parent:ClearFixedSize()
        icon:SetWidth(150)
        parent:Layout()
        T.eq(parent:GetWidth(),75)
    end)
    test(label.."base sorts indexed children and resize honors ignore, inclusion and additional regions",function()
        local f=start()
        local a,b=CreateFrame("Frame",nil,f),f:CreateTexture()
        local extra=CreateFrame("Frame")
        f.GetAdditionalRegions=function() return extra end
        local rows=f:GetLayoutChildren()
        T.eq(#rows,3)
        local base=Mixin(CreateFrame("Frame"),BaseLayoutMixin)
        base.GetAdditionalRegions=function() return a,extra,b end
        a.layoutIndex,b.layoutIndex=2,1
        local ordered=base:GetLayoutChildren()
        T.eq(#ordered,2)
        T.eq(ordered[1],b)
        T.eq(ordered[2],a)
        f.ignoreAllChildren=true
        extra.includeInLayout=true
        T.eq(f:GetLayoutChildren()[1],extra)
        f:MarkIgnoreInLayout(extra,b)
        T.ok(extra.ignoreInLayout and b.ignoreInLayout)
        T.eq(#f:GetLayoutChildren(),0)
        f:SetWidthPadding(30)
        f:Layout()
        T.eq(f:GetWidth(),1)
        T.eq(f:GetHeight(),1)
        local l,bottom,w,h,defaulted=GetUnscaledFrameRect(extra,2)
        T.same({l,bottom,w,h,defaulted},{1,1,1,1,true})
    end)
    test(label.."dirty propagation crosses intermediate frames and clears only the default update",function()
        local parent=start()
        local middle=CreateFrame("Frame",nil,parent)
        local child=CreateFrame("Frame",nil,middle,"ResizeLayoutFrame")
        local clean=0
        child.OnCleaned=function() clean=clean+1 end
        child:MarkDirty()
        T.ok(child:IsDirty() and parent:IsDirty())
        child:GetScript("OnUpdate")(child)
        T.eq(clean,1)
        T.eq(child:IsDirty(),false)
        T.eq(child:GetScript("OnUpdate"),nil)
        local function custom(self) BaseLayoutMixin.OnUpdate(self) end
        child.OnUpdate=custom
        child:MarkDirty()
        child:GetScript("OnUpdate")(child)
        T.eq(child:GetScript("OnUpdate"),custom)
        T.eq(clean,2)
        parent:GetScript("OnUpdate")(parent)
        T.eq(parent:GetScript("OnUpdate"),nil)
        local base=Mixin(CreateFrame("Frame"),BaseLayoutMixin)
        base:MarkDirty()
        base:MarkClean()
        T.eq(base:GetScript("OnUpdate"),nil)
    end)
    test(label.."nested layout, visibility, fixed dimensions and fractional child sizes",function()
        local parent=start()
        local child=CreateFrame("Frame",nil,parent,"ResizeLayoutFrame")
        child:SetPoint("TOPLEFT")
        child:SetFixedSize(50,12)
        parent:Layout()
        T.eq(parent:GetWidth(),50)
        T.eq(parent:GetHeight(),12)
        child:SetFixedHeight(40)
        parent.skipChildLayout=true
        parent:Layout()
        T.eq(parent:GetHeight(),12)
        parent.skipChildLayout=false
        parent.skipLayoutOnShow=true
        parent:Hide()
        parent:Show()
        T.eq(parent:GetHeight(),12)
        parent.skipLayoutOnShow=false
        parent:Hide()
        parent:Show()
        T.eq(parent:GetHeight(),40)
        child:SetSize(11.04,12.96)
        local w,h=parent:GetChildSize(child)
        T.eq(w,11)
        T.eq(h,13)
        parent.usePreciseChildSizes=true
        T.eq(parent:GetChildWidth(child),11.04)
        T.eq(parent:GetChildHeight(child),12.96)
        parent:SetMinimumWidth(15)
        parent:SetMaximumWidth(10)
        parent:Layout()
        T.eq(parent:GetWidth(),client=="era" and 10 or 15)
    end)
end

do
    local function start()
        T.finally(H.snapshot())
        local st=H.stubClient({client=assert(H.clientSurface("forever",".")),widgets=true,gameData=true,
            level8=true,level9=true,uiSource=H.uiSourceDir("forever")})
        st.onUIFailure=function(path,err) error(path.." "..tostring(err)) end
        local frame=Mixin(CreateFrame("Frame"),ContainerFrameMixin)
        frame.PortraitButton=CreateFrame("Button",nil,frame)
        return frame
    end
    test("bag hierarchy gaps: cached size, backpack extension and layout",function()
        local f=start()
        f:SetBagID(2)
        T.eq(f.PortraitButton:GetID(),2)
        local ids={1}
        f:GetContainedBagIDs(ids)
        T.same(ids,{1,2})
        T.eq(f:MatchesBagID(2),true)
        f.canUseForReagentBag=false
        T.eq(f:CanUseForBagID(5),false)
        T.eq(f:CanUseForBagID(2),true)
        local size=18
        H.stub(C_Container,"GetContainerNumSlots",function(id) T.eq(id,2); return size end)
        T.eq(f:GetBagSize(),18)
        size=22
        T.eq(f:GetBagSize(),18)
        T.eq(f:GetExtraRows(),0)
        T.eq(f:IsPlusTwoBag(),true)
        function f:IsBackpack() return true end
        f:SetBagSize(nil)
        T.eq(f:GetExtraRows(),2)
        T.eq(f:GetRows(),6)
        f.itemButtonPool={GetTemplate=function() return "BagTest" end}
        H.stub(C_XMLUtil,"GetTemplateInfo",function(template) if template=="BagTest" then return {height=30} end end)
        f:UpdateFrameSize()
        T.eq(f:GetWidth(),178)
        T.eq(f:GetHeight(),262)
        T.eq(f:GetAnchorLayout().stride,4)
        f.MoneyFrame=CreateFrame("Frame")
        f:UpdateMoneyFrame()
        T.eq(f.MoneyFrame:GetHeight(),13)
        function f:IsCombinedBagContainer() return true end
        T.eq(f:GetColumns(),10)
        T.eq(f:IsPlusTwoBag(),false)
        f:UpdateMoneyFrame()
        T.eq(f.MoneyFrame:GetHeight(),16)
        H.stub(InputUtil,"IsGamepadUIEnabled",function() return true end)
        f.shownSlots=6
        T.eq(f:GetRows(),2)
    end)
    test("bag hierarchy gaps: descending slots, valid range and search",function()
        local f=start()
        f:SetBagSize(3)
        function f:IsCombinedBagContainer() return true end
        H.stub(C_Container,"GetContainerNumSlots",function(id) return id==2 and 2 or (id==1 or id==0) and 1 or 0 end)
        f.itemButtonPool={ReleaseAll=function(self) self.released=true end,Acquire=function()
            return CreateFrame("ItemButton",nil,f,"ContainerFrameItemButtonTemplate")
        end}
        f:UpdateItemSlots()
        T.eq(f.itemButtonPool.released,true)
        local a,b,c=unpack(f.Items)
        T.eq(a:GetBagID(),2)
        T.eq(a:GetID(),2)
        T.eq(b:GetID(),1)
        T.eq(c:GetBagID(),1)
        f:SetBagSize(2)
        local count=0
        for i in f:EnumerateItems() do count=i end
        T.eq(count,4+(IsAccountSecured() and 0 or 4))
        local backpack=f.Items[count]
        backpack:SyncAppearanceWithHasItem()
        T.eq(backpack.EmptyBagIcon:GetTexture(),[[Interface\Icons\ui-hud-actionbar-bag]])
        H.stub(C_Container,"GetContainerItemInfo",function(id,slot)
            T.eq(id,2)
            if slot==1 then return {isFiltered=true} end
        end)
        for _,button in f:EnumerateItems() do
            function button:SetMatchesSearch(value) self.matches=value end
        end
        f:UpdateSearchResults()
        T.eq(a.matches,true)
        T.eq(b.matches,false)
        T.eq(c.matches,nil)
        function f:LayoutAddSlots() self.laidOut=true end
        f:UpdateItemLayout()
        T.eq(a:GetPoint(),"BOTTOMRIGHT")
        T.eq(f.laidOut,true)
        function a:CheckForTutorials(_,id) self.tutorialID=id; return true end
        function b:CheckForTutorials(check) self.check=check end
        H.stub(C_Container,"GetContainerItemInfo",function(_,slot)
            if slot==2 then return {iconFileID=124,itemID=8,isReadable=true,stackCount=3,quality=1} end
        end)
        H.stub(C_Container,"GetContainerItemQuestInfo",function() return {} end)
        f:UpdateItems()
        T.eq(a:IsReadable(),true)
        T.eq(a.tutorialID,8)
        T.eq(b.check,false)
        T.eq(a:HasItem(),1)
        T.eq(b:HasItem(),nil)
        H.stub(C_Container,"HasContainerItem",function(_,slot) return slot==1 end)
        f:UpdateCooldowns()
        T.eq(a:HasItem(),nil)
        T.eq(b:HasItem(),1)
    end)
    test("bag hierarchy gaps: filters, shared search box and deferred refresh",function()
        local f=start()
        f:SetBagID(1)
        f.FilterIcon=CreateFrame("Frame")
        f.FilterIcon.Icon=f.FilterIcon:CreateTexture()
        local flags=Enum.BagSlotFlags
        H.stub(C_Container,"GetBagSlotFlag",function(id,flag)
            return id<=2 and flag==flags.ClassEquipment or id==2 and flag==flags.ClassConsumables
        end)
        f:UpdateFilterIcon()
        T.eq(f.FilterIcon.Icon:GetAtlas(),"bags-icon-equipment")
        f:SetBagID(2)
        f:UpdateFilterIcon()
        T.eq(f.FilterIcon.Icon:GetAtlas(),"bags-icon-multiple")
        f:SetBagID(3)
        f:UpdateFilterIcon()
        T.eq(f.FilterIcon:IsShown(),false)
        function f:IsBackpack() return self.backpack end
        f.backpack=true
        f:UpdateSearchBox()
        T.eq(BagItemSearchBox.anchorBag,f)
        T.eq(BagItemSearchBox:GetWidth(),96)
        T.eq(BagItemAutoSortButton:GetParent(),f)
        f.backpack=false
        f:UpdateSearchBox()
        T.eq(BagItemSearchBox.anchorBag,nil)
        T.eq(BagItemAutoSortButton:IsShown(),false)
        local old={Cancel=function(self) self.cancelled=true end}
        f.refresh=old
        f:SetBagSize(0)
        function f:UpdateItems() self.updates=(self.updates or 0)+1 end
        local event
        H.stub(EventRegistry,"TriggerEvent",function(_,name,id) event={name,id} end)
        f:Hide()
        f:UpdateIfShown()
        T.eq(f.refresh,old)
        f:Show()
        f:UpdateIfShown()
        T.eq(old.cancelled,true)
        T.eq(f.refresh,nil)
        T.eq(f.updates,1)
        T.same(event,{"ItemButton.UpdateItemContextMatching",3})
    end)
end

for _,client in ipairs({"era","forever"}) do
    local label="merchant control gaps: "..client.." "
    local era=client=="era"
    local function start()
        T.finally(H.snapshot())
        local dir,g=H.uiSourceDir(client)
        local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,
            level8=true,level9=true,uiSource=dir,inspectUISource=dir and function(_,env) g=env end})
        st.onUIFailure=function(path,err) error(path.." "..tostring(err)) end
        g=g or _G
        local f=CreateFrame("Frame")
        H.stub(g,"MerchantFrame",f)
        f.page,f.selectedTab=1,1
        return g,f
    end
    test(label.."paging closes merchant splits and defers visible refresh",function()
        local g,f=start()
        local updates,cancels=0,0
        H.stub(g,"MerchantFrame_Update",function() updates=updates+1 end)
        H.stub(g,"StackSplitFrame",CreateFrame("Frame"))
        H.stub(g,era and "StackSplitFrameCancel_Click" or "StackSplitCancelButton_OnClick",function() cancels=cancels+1 end)
        H.stub(g,"MerchantPrevPageButton",CreateFrame("Button"))
        H.stub(g,"MerchantNextPageButton",CreateFrame("Button"))
        H.stub(g,"MerchantRepairItemButton",CreateFrame("Button"))
        g.MerchantRepairItemButton:Hide()
        g.StackSplitFrame.owner=g._G.MerchantItem1ItemButton
        g.MerchantNextPageButton:Disable()
        MerchantFrame_OnMouseWheel(f,-1)
        T.eq(f.page,1)
        g.MerchantNextPageButton:Enable()
        MerchantFrame_OnMouseWheel(f,-1)
        T.eq(f.page,2)
        T.eq(cancels,1)
        g.StackSplitFrame.owner=f
        MerchantFrame_OnMouseWheel(f,1)
        T.eq(f.page,1)
        T.eq(cancels,1)
        MerchantFrame_OnEvent(f,"MERCHANT_UPDATE")
        T.eq(f.update,true)
        MerchantFrame_OnUpdate(f,0)
        T.eq(updates,3)
        f:Hide()
        MerchantFrame_OnEvent(f,"MERCHANT_UPDATE")
        MerchantFrame_OnUpdate(f,0)
        T.eq(f.update,false)
        T.eq(updates,3)
    end)
    test(label.."item costs, buyback and split limits",function()
        local g,f=start()
        local b=CreateFrame("Button")
        b:SetID(7)
        local purchase,popup,limit
        H.stub(g,"BuyMerchantItem",function(i,n) purchase={i,n} end)
        H.stub(g,"StaticPopup_Show",function(key,link) popup={key,link} end)
        H.stub(g,"BuybackItem",function(i) purchase=i end)
        MerchantItemButton_OnLoad(b)
        b:SplitStack(3)
        T.same(purchase,{7,3})
        b.price,b.link=1500000,"item:42"
        MerchantItemButton_OnClick(b,"RightButton")
        T.same(popup,{"CONFIRM_HIGH_COST_ITEM","item:42"})
        T.same({f.itemIndex,f.count,f.price},{7,1,1500000})
        H.stub(g,"GetMerchantItemMaxStack",function() return 20 end)
        H.stub(g,"GetMerchantItemLink",function() return b.link end)
        H.stub(g,"HandleModifiedItemClick",function() return false end)
        H.stub(g,"IsModifiedClick",function(key) return key=="SPLITSTACK" end)
        H.stub(g,"GetMoney",function() return 42 end)
        H.stub(g,"GetMerchantItemCostInfo",function() return 1 end)
        H.stub(g,"GetMerchantItemCostItem",function(_,i) if i==1 then return 12,3,"item:2" end end)
        H.stub(g.C_Item,"GetItemCount",function() return 8 end)
        if era then
            H.stub(g,"GetMerchantItemInfo",function() return nil,nil,10,2,nil,nil,nil,true end)
            H.stub(g,"OpenStackSplitFrame",function(n) limit=n end)
        else
            H.stub(g.C_MerchantFrame,"GetItemInfo",function() return {price=10,stackCount=2,hasExtendedCost=true} end)
            H.stub(g.StackSplitFrame,"OpenStackSplitFrame",function(_,n) limit=n end)
        end
        MerchantItemButton_OnModifiedClick(b)
        T.eq(limit,5)
        f.selectedTab=2
        function b:SetItemButtonScale(scale) self.scale=scale end
        MerchantItemBuybackButton_OnLoad(b)
        T.eq(b:IsEventRegistered("MERCHANT_UPDATE"),true)
        MerchantItemButton_OnClick(b,"RightButton")
        T.eq(purchase,7)
    end)
    test(label.."currency quantities, tooltip and alternative cost spacing",function()
        local g,f=start()
        local token=CreateFrame("Button")
        H.stub(g._G,"MerchantToken1",token)
        token.currencyID=42
        local count=token:CreateFontString(nil, nil, "GameFontNormal")
        token.count,token.Count=count,count
        H.stub(g.C_CurrencyInfo,"GetCurrencyInfo",function() return {quantity=100000} end)
        MerchantFrame_UpdateCurrencyAmounts()
        T.eq(count:GetText(),"*")
        if not era then
            f.numCurrencies=1
            MerchantFrame_UpdateCurrencyButton(token)
            T.eq(token:GetWidth(),100)
        end
        H.stub(g,"GameTooltip",{SetOwner=function(self,o) self.o=o end,SetCurrencyByID=function(self,id) self.id=id end})
        MerchantFrame_ShowCurrencyTooltip(token)
        T.eq(g.GameTooltip.o,token)
        T.eq(g.GameTooltip.id,42)
        H.stub(g,"GetMerchantItemCostInfo",function() return 2 end)
        H.stub(g,"GetMerchantItemCostItem",function(_,i) if i~=2 then return 12,3,"item:2" end end)
        H.stub(g,"AltCurrencyFrame_Update",function() end)
        for i=1,3 do
            local b=CreateFrame("Button")
            H.stub(g._G,"MerchantItem1AltCurrencyFrameItem"..i,b)
            b:SetWidth(20)
        end
        T.eq(MerchantFrame_UpdateAltCurrency(11,1,true),44)
        T.eq(g._G.MerchantItem1AltCurrencyFrameItem2.item,3)
        T.eq(g._G.MerchantItem1AltCurrencyFrameItem3:IsShown(),false)
    end)
    test(label.."repair state and delayed item quality",function()
        local g,f=start()
        local all,item=CreateFrame("Button"),CreateFrame("Button")
        all.Icon=all:CreateTexture()
        H.stub(g,"MerchantRepairAllButton",all)
        H.stub(g,"MerchantRepairItemButton",item)
        H.stub(g,"CanMerchantRepair",function() return true end)
        H.stub(g,"GetRepairAllCost",function() return 0,false end)
        if era then
            H.stub(g,"MerchantRepairText",f:CreateFontString())
            H.stub(g,"MerchantRepairAllIcon",all.Icon)
        else
            H.stub(g,"CanGuildBankRepair",function() return false end)
            H.stub(g,"MerchantGuildBankRepairButton",CreateFrame("Button"))
            H.stub(g,"MerchantSellAllJunkButton",CreateFrame("Button"))
        end
        MerchantFrame_OnEvent(f,"PLAYER_MONEY")
        T.eq(item:GetWidth(),36)
        T.eq(all:IsEnabled(),false)
        H.stub(g,"GetRepairAllCost",function() return 30,true end)
        MerchantFrame_UpdateCanRepairAll()
        T.eq(all:IsEnabled(),true)
        MerchantFrame_RegisterForQualityUpdates()
        T.eq(f:IsEventRegistered("GET_ITEM_INFO_RECEIVED"),true)
        f.page=2
        local slot
        H.stub(g,"GetMerchantNumItems",function() return 11 end)
        H.stub(g,"GetMerchantItemLink",function(i) slot=i return "item:43" end)
        H.stub(g,"MerchantFrameItem_UpdateQuality",function(_,link) T.eq(link,"item:43") end)
        MerchantFrame_OnEvent(f,"GET_ITEM_INFO_RECEIVED")
        T.eq(slot,11)
        T.eq(f:IsEventRegistered("GET_ITEM_INFO_RECEIVED"),false)
    end)
    test(label.."opening resets page and updates the selected tab",function()
        local g,f=start()
        f.page=3
        local calls={}
        for _,name in ipairs({"ShowUIPanel","MerchantFrame_UpdateCurrencies","MerchantFrame_UpdateMerchantInfo",
            "MerchantFrame_UpdateBuybackInfo","MerchantFrame_CloseStackSplitFrame","StaticPopup_Hide","HideUIPanel"}) do
            H.stub(g,name,function() calls[#calls+1]=name end)
        end
        if not era then
            f.FilterDropdown=CreateFrame("Frame")
            function f.FilterDropdown:Update() self.updated=true end
            H.stub(g.C_GameRules,"IsGameRuleActive",function() return false end)
            H.stub(g.C_MerchantFrame,"GetNumJunkItems",function() return 0 end)
            local junk=CreateFrame("Button")
            junk.Icon=junk:CreateTexture()
            H.stub(g,"MerchantSellAllJunkButton",junk)
        end
        MerchantFrame_MerchantShow()
        T.eq(f.page,1)
        T.eq(f.lastTab,1)
        T.eq(calls[era and 4 or 3],"MerchantFrame_UpdateMerchantInfo")
        f.selectedTab=2
        MerchantFrame_Update()
        T.eq(calls[era and 6 or 5],"MerchantFrame_UpdateBuybackInfo")
        MerchantFrame_MerchantClosed()
        T.eq(calls[8],"HideUIPanel")
    end)
    if not era then
        test(label.."gamepad switches, limited currency and buyback hover",function()
            local g=start()
            for _,name in ipairs({"MerchantFrameCloseButton","MerchantNextPageButton","MerchantPrevPageButton",
                "MerchantPageTurnIndicatorLeft","MerchantPageTurnIndicatorRight","MerchantBuyBackItem"}) do
                H.stub(g,name,CreateFrame("Button"))
            end
            MerchantFrame_InitializeGamepad()
            T.eq(g.MerchantNextPageButton:IsShown(),false)
            MerchantFrame_UninitializeGamepad()
            T.eq(g.MerchantNextPageButton:IsShown(),true)
            T.eq(g.MerchantPageTurnIndicatorLeft:IsShown(),false)
            H.stub(g.C_Item,"GetLimitedCurrencyItemInfo",function() return "Marks",23,4,12,9 end)
            T.same(MerchantFrame_GetLimitedCurrencyItemInfo("item:4"),{name="Marks",iconFileID=23,quantity=4,maxQuantity=12,totalEarned=9})
            local b=CreateFrame("Button")
            b.name,b.texture="Token",45
            b:SetID(2)
            H.stub(g.C_Item,"GetItemQualityColor",function() return 1,1,1 end)
            local info,specs=MerchantFrame_GetProductInfo(b)
            T.same(info,{name="Token",texture=45,index=2,color={1,1,1,1}})
            T.same(specs,{})
            H.stub(g,"GameTooltip",{SetOwner=function() end,SetBuybackItem=function(self,i) self.i=i end})
            H.stub(g,"GameTooltip_HideResetCursor",function() end)
            H.stub(g,"GetNumBuybackItems",function() return 4 end)
            MerchantBuyBackButton_OnEnter(b)
            T.eq(g.GameTooltip.i,4)
            T.eq(g.MerchantBuyBackItem.itemHover,2)
            MerchantBuyBackButton_OnLeave()
            T.eq(g.MerchantBuyBackItem.itemHover,nil)
        end)
    end
end

W.finish()
