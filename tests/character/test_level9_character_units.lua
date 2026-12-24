local shared = type((...)) == "table" and (...)
local suite = shared or dofile("tests/character/parts.lua").suite()
local W, test, T, H = suite.W, suite.test, suite.T, suite.H
local Runner, FAKE_MEASURED, withRealData, FX, ERA, FOREVER, at, ok = W.Runner, W.FAKE_MEASURED, W.withRealData, W.FX, W.ERA, W.FOREVER, W.at, W.ok

for _,client in ipairs({"era","forever"}) do
    local function social(label,fn)
        test("popup social: "..client.." "..label,function()
            T.finally(H.snapshot())
            local g=_G
            local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,
                level8=true,level9=true,uiSource=H.uiSourceDir(client),clock={start=1},
                inspectUISource=function(_,env) g=env end})
            st.onUIFailure=function(path) error(path) end
            fn(g.UnitPopupSharedUtil,g)
        end)
    end
    social("channel actions and whisper routing",function(u,g)
        local c={channelName="Trade",name="Ada",chatType="WHISPER",chatTarget="Ada",chatFrame={}}
        H.stub(u,"GetFullPlayerName",function() return "Ada-Realm" end)
        for action,api in pairs({Owner="SetChannelOwner",Promote="ChannelModerator",Demote="ChannelUnmoderator"}) do
            local args
            H.stub(g,api,function(...) args={...} end)
            _G["UnitPopupChat"..action.."ButtonMixin"]:OnClick(c)
            T.same(args,{"Trade",action=="Promote" and "Ada" or "Ada-Realm"})
        end
        local last
        local function record(...) last={...} end
        H.stub(g,"FCFManager_GetNumDedicatedFrames",function() return 0 end)
        H.stub(g,"FCF_OpenTemporaryWindow",record)
        T.ok(UnitPopupPopoutChatButtonMixin:CanShow(c))
        UnitPopupPopoutChatButtonMixin:OnClick(c)
        T.same(last,{"WHISPER","Ada",c.chatFrame,true})
        c.chatType="SAY"
        T.eq(UnitPopupPopoutChatButtonMixin:CanShow(c),false)
        H.stub(g,"ChatFrameUtil",{SendTell=record,SendBNetTell=record})
        H.stub(u,"GetIsLocalPlayer",function() return false end)
        H.stub(u,"IsPlayerOffline",function() return false end)
        H.stub(g,"NameUtil",{IsPlayerMe=function() return false end,
            GetFullNameWithoutRealm=function(name,surname) return name.." "..surname end})
        c.isMobile=true
        T.eq(UnitPopupWhisperButtonMixin:CanShow(c),client=="era")
        UnitPopupWhisperButtonMixin:OnClick(c)
        T.same(last,{"Ada-Realm",c.chatFrame})
        c.bnetIDAccount=42
        UnitPopupWhisperButtonMixin:OnClick(c)
        T.same(last,{"Ada"})
        H.stub(g,"CopyToClipboard",record)
        c.surname="Vale"
        UnitPopupCopyCharacterNameButtonMixin:OnClick(c)
        T.same(last,{client=="era" and "Ada" or "Ada Vale"})
    end)
    social("friend checks, invites and blocking",function(u,g)
        local c={name="Ada",clubInfo={clubId=5},clubMemberInfo={memberId=6,name="Ada"}}
        local last,tag,friend
        local function record(...) last={...} end
        H.stub(u,"HasBattleTag",function() return tag end)
        H.stub(u,"GetIsLocalPlayer",function() return false end)
        for _,name in ipairs({"CanCooperate","IsPlayer","IsSameServerFromSelf","CanAddBNetFriend"}) do
            H.stub(u,name,function() return true end)
        end
        H.stub(g,"UnitNameUnmodified",function() return "Ada" end)
        H.stub(g,"C_FriendList",{IsLegacyFriendSystemEnabled=function() return true end,
            GetFriendInfo=function() return friend end,AddFriend=record,AddOrDelIgnore=record})
        T.ok(UnitPopupAddFriendButtonMixin:CanShow(c))
        T.ok(UnitPopupAddCharacterFriendButtonMixin:IsEnabled(c))
        tag,friend=true,{}
        T.eq(UnitPopupAddFriendButtonMixin:CanShow(c),false)
        T.eq(UnitPopupAddCharacterFriendButtonMixin:IsEnabled(c),false)
        T.ok(UnitPopupAddFriendMenuButtonMixin:CanShow(c))
        for _,action in ipairs({"AddFriend","AddCharacterFriend","Ignore"}) do
            last=nil
            _G["UnitPopup"..action.."ButtonMixin"]:OnClick(c)
            T.same(last,{"Ada"})
        end
        H.stub(g,"BNGetInfo",function() return 1,"Tag" end)
        H.stub(g,"BNFeaturesEnabledAndConnected",function() return true end)
        H.stub(C_Club,"SendBattleTagFriendRequest",record)
        T.ok(UnitPopupAddBtagFriendButtonMixin:IsEnabled(c))
        T.eq(UnitPopupAddBtagFriendButtonMixin:OnClick(c),MenuResponse.Close)
        T.same(last,{5,6})
        c.accountInfo={bnetAccountID=42,accountName="Ada",gameAccountInfo={characterName="Ada",clientProgram=BNET_CLIENT_WOW,wowProjectID=WOW_PROJECT_ID}}
        c.bnetIDAccount=42
        H.stub(g,"BLOCK_FRIEND_CONFIRMATION","Block %s?")
        H.stub(g,"StaticPopup_Show",record)
        UnitPopupBnetBlockButtonMixin:OnClick(c)
        T.same(last,{"CONFIRM_BLOCK_FRIEND","Block Ada?",nil,42})
        if client=="era" then H.stub(g,"BNSetBlocked",record) else H.stub(C_BattleNet,"SetBlocked",record) end
        UnitPopupBnetUnblockButtonMixin:OnClick(c)
        T.same(last,{42,false})
        H.stub(g,"FriendsFriendsFrame_Show",record)
        UnitPopupViewBnetFriendsButtonMixin:OnClick(c)
        T.same(last,{42})
        H.stub(g,"TargetUnit",record)
        T.ok(UnitPopupBnetTargetButtonMixin:IsEnabled(c))
        c.isMobile=true
        T.eq(UnitPopupBnetTargetButtonMixin:CanShow(c),false)
        UnitPopupBnetTargetButtonMixin:OnClick(c)
        T.same(last,{"Ada"})
    end)
    social("recent allies and reports",function(u,g)
        local ally={characterData={name="Ada",fullName="Ada-Realm",guid="G"}}
        local c={name="Ada",guid="G",recentAllyData=ally}
        local last
        local function record(...) last={...} end
        H.stub(g,"C_RecentAllies",{CanSetRecentAllyNote=function(g) return g=="G" end,
            IsRecentAllyPinned=function() return false end,SetRecentAllyPinned=record})
        H.stub(g,"RECENT_ALLIES_MENU_BUTTON_LABEL_PIN","Pin")
        H.stub(g,"RegionalUniqueNamesEnabled",function() return true end)
        H.stub(g,"StaticPopup_Show",record)
        T.ok(UnitPopupRecentAllyNoteButtonMixin:CanShow(c))
        UnitPopupRecentAllyNoteButtonMixin:OnClick(c)
        T.same(last,{"SET_RECENT_ALLY_NOTE",client=="era" and "Ada" or "Ada-Realm",nil,ally})
        T.ok(UnitPopupRecentAllyPinButtonMixin:CanShow(c))
        T.eq(UnitPopupRecentAllyPinButtonMixin:GetText(c),"Pin")
        UnitPopupRecentAllyPinButtonMixin:OnClick(c)
        T.same(last,{"G",true})
        H.stub(C_BattleNet,"BNCheckBattleTagInviteToRecentAlly",record)
        H.stub(g,"BNFeaturesEnabledAndConnected",function() return true end)
        T.ok(UnitPopupAddRecentAllyBattleTagFriendButtonMixin:IsEnabled(c))
        UnitPopupAddRecentAllyBattleTagFriendButtonMixin:OnClick(c)
        T.same(last,{"G"})
        local function report(_,kind,guid) return {kind=kind,guid=guid,SetReportTarget=function(self,g) self.guid=g end} end
        H.stub(g,"ReportInfo",{CreateReportInfoFromType=report,CreatePetReportInfo=report})
        H.stub(g,"ReportFrame",{InitiateReport=function(_,...) record(...) end})
        H.stub(u,"TryCreatePlayerLocation",function() return "here" end)
        u.CreateUnitPopupReport(9,"Ada","G","here")
        T.eq(last[1].guid,"G")
        T.eq(last[3],"here")
        u.CreateUnitPopupReportPet(10,"Ada","P")
        T.eq(last[1].guid,"P")
        for _,name in ipairs({"Chat","ClubMember","Friend","InWorld","PvpScoreboard","RecentAlly","Pet","BattlePet"}) do
            local button=_G["UnitPopupReport"..name.."ButtonMixin"]
            last=nil
            button:OnClick(c)
            T.eq(last[1].kind,button:GetReportType())
            T.eq(last[2],"Ada")
            if name:find("Pet") then T.eq(last[1].guid,"G") else T.eq(last[4],false) end
        end
    end)
    social("mute state, events and volume controls",function(_,g)
        local ctx={playerLocation="location"}
        local parent={GetContextData=function() return ctx end,GetVoiceChannelID=function() return 5 end,
            GetVoiceMemberID=function() return 7 end,GetVoiceChannel=function() return "public" end}
        local last
        H.stub(g,"IsPublicVoiceChannel",function(ch) return ch=="public" end)
        H.stub(g,"C_VoiceChat",{IsMemberMuted=function(loc) return loc=="location" end,
            IsMemberSilenced=function(ch,id) return ch==5 and id==7 end,ToggleMemberMuted=function(loc) last=loc end})
        H.stub(g.VoiceToggleButtonMixin,"OnLoad",function(self) self.loaded=true end)
        for _,m in ipairs({g.VoiceToggleMuteMixin,g.RosterMemberMuteButtonMixin}) do
            H.stub(m,"SetupMuteButton",function(self) self.setup=m end)
        end
        for _,m in ipairs({UnitPopupToggleMuteMixin,UnitPopupToggleUserMuteMixin}) do
            local events,icons={},{}
            local b=setmetatable({GetParent=function() return parent end,AddStateAtlas=function(_,i,a) icons[i]=a end,
                SetUseIconAsHighlight=function(self,v) self.highlight=v end,
                RegisterStateUpdateEvent=function(_,e) events[e]=true end,
                UnregisterStateUpdateEvent=function(_,e) events[e]=nil end},{__index=m})
            b:OnLoad()
            T.ok(b.loaded and b.highlight)
            b:RegisterEvents()
            if m==UnitPopupToggleMuteMixin then
                T.ok(b:IsForPublicChannel() and b.setup==g.VoiceToggleMuteMixin)
                T.eq(icons[5],"voicechat-icon-mic-mutesilenced")
                T.ok(events.VOICE_CHAT_MUTED_CHANGED and events.VOICE_CHAT_SILENCED_CHANGED)
            else
                T.ok(b:IsMuted() and b:IsSilenced() and b.setup==g.RosterMemberMuteButtonMixin)
                T.eq(icons[1],"voicechat-icon-speaker-mute")
                T.ok(events.VOICE_CHAT_CHANNEL_MEMBER_MUTE_FOR_ME_CHANGED and events.VOICE_CHAT_CHANNEL_MEMBER_MUTE_FOR_ALL_CHANGED
                    and events.VOICE_CHAT_CHANNEL_MEMBER_SILENCED_CHANGED)
                b:ToggleMuted()
                T.eq(last,"location")
                ctx.playerLocation=nil
                T.eq(b:IsMuted(),false)
            end
            b:UnregisterEvents()
            T.eq(next(events),nil)
        end
        H.stub(g,"ChannelFrame",{ToggleVoiceSettings=function() last="settings" end})
        UnitPopupVoiceChatSettingsButtonMixin:OnClick()
        T.eq(last,"settings")
        for _,kind in ipairs({"Microphone","Speaker","User"}) do
            local button=_G["UnitPopupVoiceChat"..kind.."VolumeButtonMixin"]
            local root={CreateFrame=function() return {AddInitializer=function(self,f) self.init=f end} end}
            local attached={SetPoint=function(_,point) T.eq(point,"TOPLEFT") end,SetContextData=function(_,data) last=data end,
                OnAttach=function(self) self.attached=true end,GetDesiredSize=function() return 43,14 end,
                OnEnter=function(self) last=self end}
            local frame={AttachTemplate=function(_,t) T.eq(t,button:GetFrameTemplate()) return attached end}
            T.same({button:CreateMenuDescription(root,ctx).init(frame)},{43,14})
            T.ok(last==ctx and attached.attached)
            if client=="forever" then frame:OnEnter() T.ok(last==attached) else T.eq(frame.OnEnter,nil) end
        end
    end)
    local function headerTest(label,fn)
        test("header controls: "..client.." "..label,function()
            T.finally(H.snapshot())
            local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,
                level8=true,level9=true,uiSource=H.uiSourceDir(client),clock={start=1}})
            st.onUIFailure=function(path) error(path) end
            local f=CreateFrame("Frame")
            fn(f,st.character.set)
        end)
    end
    headerTest("raid sorting, column anchors and reuse",function(f,set)
        set({group={type="raid",members={{name="Zen",class="MAGE",role="DAMAGER",subgroup=2},
            {name="Ada",class="MAGE",role="HEALER",subgroup=2},{name="Kit",class="DRUID",role="HEALER"}}}})
        SecureGroupHeader_OnLoad(f)
        T.ok(f:IsEventRegistered("GROUP_ROSTER_UPDATE"))
        f:SetAttribute("showRaid",true)
        f:SetAttribute("strictFiltering",true)
        f:SetAttribute("groupFilter","2,MAGE")
        f:SetAttribute("roleFilter","HEALER")
        SecureGroupHeader_OnEvent(f,"GROUP_ROSTER_UPDATE")
        local first=f:GetAttribute("child1")
        T.eq(UnitName(first:GetAttribute("unit")),"Ada")
        T.eq(f:GetAttribute("child2"),nil)
        T.eq(GetFrameHandleFrame(f:GetAttribute("frameref-child1")),first)
        first:SetSize(10,8)
        f:SetAttribute("strictFiltering",false)
        f:SetAttribute("groupBy","CLASS")
        f:SetAttribute("groupingOrder","DRUID,MAGE")
        f:SetAttribute("sortMethod","NAME")
        f:SetAttribute("unitsPerColumn",2)
        f:SetAttribute("maxColumns",2)
        f:SetAttribute("columnAnchorPoint","LEFT")
        f:SetAttribute("columnSpacing",3)
        SecureGroupHeader_OnAttributeChanged(f,"groupBy")
        T.eq(UnitName(first:GetAttribute("unit")),"Kit")
        T.eq(UnitName(f[2]:GetAttribute("unit")),"Ada")
        T.eq(UnitName(f[3]:GetAttribute("unit")),"Zen")
        T.eq(f:GetWidth(),23)
        T.eq(f:GetHeight(),16)
        local point,anchor,relative,x=f[3]:GetPoint()
        T.eq(point,"LEFT") T.eq(anchor,first) T.eq(relative,"RIGHT") T.eq(x,3)
        f:SetAttribute("showRaid",false)
        SecureGroupHeader_OnAttributeChanged(f,"_ignore")
        T.ok(first:IsShown())
        SecureGroupHeader_Update(f)
        T.eq(first:GetAttribute("unit"),nil)
        T.eq(f[3]:IsShown(),false)
    end)
    headerTest("party order and starting index",function(f,set)
        set({group={members={{name="Zen"},{name="Ada"},{name="Kit"}}}})
        f:SetAttribute("showParty",true)
        f:SetAttribute("nameList","Ada,Zen,Kit")
        f:SetAttribute("sortMethod","NAMELIST")
        f:SetAttribute("sortDir","DESC")
        f:SetAttribute("startingIndex",2)
        SecureGroupHeader_Update(f)
        T.eq(f[1]:GetAttribute("unit"),"party1")
        T.eq(f[2]:GetAttribute("unit"),"party2")
        T.eq(f[3],nil)
    end)
    headerTest("pet name and owner",function(f,set)
        set({pet={name="Fox"}})
        SecureGroupPetHeader_OnLoad(f)
        T.ok(f:IsEventRegistered("UNIT_PET"))
        f:SetAttribute("showSolo",true)
        f:SetAttribute("filterOnPet",true)
        f:SetAttribute("nameList","Fox")
        SecureGroupPetHeader_OnEvent(f,"UNIT_PET")
        T.eq(f[1]:GetAttribute("unit"),"pet")
        f:SetAttribute("useOwnerUnit",true)
        SecureGroupPetHeader_OnAttributeChanged(f,"useOwnerUnit")
        T.eq(f[1]:GetAttribute("unit"),"player")
        f:SetAttribute("nameList","Cat")
        SecureGroupPetHeader_Update(f)
        T.eq(f[1]:IsShown(),false)
    end)
    if client=="era" then
        headerTest("aura streams, wrap and events",function(f,set)
            set({player={weaponEnchants={main={id=1,expires=5000,charges=1}}}})
            SecureAuraHeader_OnLoad(f)
            T.eq(SecureAuraHeader_GetUnit(f),"player")
            f:SetAttribute("unit","party1")
            f:SetAttribute("unitsuffix","pet")
            f:SetAttribute("filter","raid")
            f:SetAttribute("groupBy","helpful,harmful")
            f:SetAttribute("template","SecureActionButtonTemplate, Button")
            f:SetAttribute("sortMethod","TIME")
            f:SetAttribute("wrapAfter",2)
            f:SetAttribute("wrapYOffset",-20)
            f:SetAttribute("maxAuraCount",3)
            H.stub(C_UnitAuras,"GetUnitAuras",function(unit,filter,max)
                T.eq(unit,"partypet1") T.eq(max,3)
                if filter=="HELPFUL" then return {{expirationTime=0,caster="player"},{expirationTime=20}} end
                T.eq(filter,"HARMFUL")
                return {{expirationTime=10}}
            end)
            SecureAuraHeader_OnShow(f)
            T.ok(f:IsEventRegistered("UNIT_AURA"))
            local first,third=f:GetAttribute("child1"),f:GetAttribute("child3")
            T.eq(first:GetID(),2)
            T.eq(third:GetAttribute("filter"),"HARMFUL")
            T.eq(select(5,third:GetPoint()),-20)
            f:SetAttribute("separateOwn",1)
            SecureAuraHeader_OnAttributeChanged(f,"unit")
            T.eq(first:GetAttribute("index"),1)
            SecureAuraHeader_OnUpdate(f)
            T.ok(f:GetAttribute("_mainEnchanted"))
            f:SetAttribute("includeWeapons",2)
            f:SetAttribute("weaponTemplate","SecureActionButtonTemplate")
            f:SetAttribute("xOffset",-16)
            SecureAuraHeader_Update(f)
            T.eq(f:GetAttribute("tempEnchant1"):GetAttribute("target-slot"),16)
            T.eq(select(4,third:GetPoint()),-16)
            H.stub(C_UnitAuras,"GetUnitAuras",function() return {} end)
            SecureAuraHeader_OnEvent(f,"UNIT_AURA")
            T.eq(first:IsShown(),false)
            f:Hide()
            SecureAuraHeader_OnHide(f)
            T.eq(f:IsEventRegistered("UNIT_AURA"),false)
        end)
    end
end

local J, watch, charError, withState = W.J, W.watch, W.charError, W.withState
W.both("player queries follow faction, guild rank, Battle.net login and raid marker availability", function(ctx)
    local function read()
        return J(IsPlayerNeutral(), IsInAuthenticatedRank(), IsBNLogin(), BNConnected(), IsRaidMarkerSystemEnabled())
    end
    local idle = read()
    ctx.character({ player = { faction = "Neutral" }, guild = { name = "Team", rankIndex = 1,
        rankFlags = { [2] = { [18] = true } } }, social = { bnLogin = true, featuresEnabled = false, connected = false },
        group = { members = {}, raidMarkerSystemEnabled = true } })
    local enabled = read()
    ctx.character({ player = { faction = "Horde" }, guild = { name = "Team", rankIndex = 0,
        rankFlags = { [2] = { [18] = true } } }, social = { bnLogin = false, featuresEnabled = true, connected = true },
        group = { members = {}, raidMarkerSystemEnabled = false } })
    return J(idle, enabled, read())
end, "returned [false|false|false|false|false|true|true|true|false|true|false|false|false|true|false]", nil, true)

W.both("UnitSexBase uses Enum.UnitSex and resolves existing unit tokens", function(ctx)
    local idle = UnitSexBase("player")
    ctx.character({ player = { sex = 3 }, target = { name = "Boar", sex = 1 } })
    local configured = J(UnitSexBase("player"), UnitSex("player"), UnitSexBase("target"))
    ctx.character({ target = false })
    return J(idle, configured, UnitSexBase("target"))
end, "returned [0|1|3|2|nil]", nil, true)

for _,client in ipairs({"era","forever"}) do
    local era=client=="era"
    local env,source=_G,H.uiSourceDir(client)
    local function editTest(name,fn)
        test("edit systems: "..client.." "..name,function()
            T.finally(H.snapshot())
            local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,
                level8=true,level9=true,uiSource=source,clock={start=1},
                inspectUISource=source and function(_,scope) env=scope end})
            st.onUIFailure=function(path) error(path) end
            local function set(key,value)
                H.stub(_G,key,value)
                if env~=_G then H.stub(env,key,value) end
            end
            local function skip() end
            set("EditModeSystemMixin",{OnSystemLoad=skip,OnEditModeEnter=skip,OnEditModeExit=skip,
                AddExtraButtons=skip,OnUpdateSystem=skip,UpdateSystemSetting=skip,
                ShouldShowSetting=function(self,k) return self:HasSetting(k) end})
            fn(set)
        end)
    end
    editTest("dirty settings and layout batches",function()
        local function system(mixin,enum,settings,resource)
            local f=CreateFromMixins(mixin)
            local value,dirty,layouts,shown=37,true,0,0
            function f:IsSettingDirty() return dirty end
            function f:ClearDirtySetting(key) T.eq(key,self.key) dirty=false end
            function f:HasSetting() return not self.missing end
            function f:GetSettingValue(k) T.eq(k,self.key) return value end
            function f:GetSettingValueBool(k) return self:GetSettingValue(k)==1 end
            function f:RefreshLayout() layouts=layouts+1 end
            function f:UpdateShownState() shown=shown+1 end
            function f:GetHeight() return 12 end
            function f:GetWidth() return 23 end
            for _,row in ipairs(settings) do
                local key,target,expect=row[1],row[2],row[3]
                f.key=assert(enum[key],key)
                local setter=target:match("^Set")
                if setter then
                    f[target]=function(_,...) f.result={...} end
                end
                dirty=true
                f.result=nil
                f:UpdateSystemSetting(f.key,true)
                T.eq(dirty,false)
                if setter then
                    T.same(f.result,expect or {37})
                    if expect and expect[1]==false then
                        value,dirty=1,true
                        f:UpdateSystemSetting(f.key,true)
                        T.same(f.result,{true})
                        value=37
                    end
                else
                    T.eq(f[target],expect or 37)
                end
            end
            T.eq(shown,resource and 0 or 1)
            f.result=nil
            f:UpdateSystemSetting(f.key,false)
            T.eq(f.result,nil)
            T.eq(layouts,0)
            dirty,f.missing=true,true
            f:UpdateSystemSetting(f.key,false)
            T.eq(f.result,nil)
            T.eq(dirty,false)
            if not resource then
                f:OnUpdateSystem(false)
                T.eq(layouts,1)
                f:OnUpdateSystem(true)
                T.eq(layouts,2)
            else T.eq(layouts,0) end
        end
        system(EditModeCooldownViewerSystemMixin,Enum.EditModeCooldownViewerSetting,{
            {"Orientation","orientationSetting"},{"IconLimit","iconLimit"},{"IconDirection","iconDirection"},
            {"IconSize","iconScale",.37},{"IconPadding","iconPadding"},{"Opacity","SetAlpha",{.37}},
            {"VisibleSetting","visibleSetting"},{"BarContent","SetBarContent"},{"BarWidthScale","SetBarWidthScale",{.37}},
            {"HideWhenInactive","SetHideWhenInactive",{false}},{"ShowTimer","SetTimerShown",{false}},
            {"ShowTooltips","SetTooltipsShown",{false}},
        })
        system(EditModeDamageMeterSystemMixin,Enum.EditModeDamageMeterSetting,{
            {"Visibility","visibility"},{"Style","SetStyle"},{"Numbers","SetNumberDisplayType"},
            {"FrameWidth","SetSize",{37,12}},{"FrameHeight","SetSize",{23,37}},{"BarHeight","SetBarHeight"},
            {"Padding","SetBarSpacing"},{"Transparency","SetWindowTransparency"},{"TextSize","SetTextSize"},
            {"ShowSpecIcon","SetShowBarIcons",{false}},{"ShowClassColor","SetUseClassColor",{false}},
            {"BackgroundTransparency","SetBackgroundTransparency"},
        })
        system(EditModePersonalResourceDisplaySystemMixin,Enum.EditModePersonalResourceDisplaySetting,{
            {"HideHealth","SetHideHealth",{false}},{"HidePower","SetHidePower",{false}},
            {"HideAltPower","SetHideAltPower",{false}},{"HideClassInfo","SetHideClassInfo",{false}},
            {"HideClassInfoOnPlayerFrame","SetHideClassInfoOnPlayerFrame",{false}},
            {"VisibleSetting","SetVisibleSetting"},{"HealthBarHeight","SetHealthBarHeight"},
            {"PowerBarHeight","SetPowerBarHeight"},{"Padding","SetBarPadding"},{"Opacity","SetAlpha",{.37}},
            {"Size","SetSize"},{"ShowClassColor","SetShowClassColor",{false}},
            {"BarWidth","SetBarWidth"},{"ShowBarText","SetShowBarText",{false}},
        },true)
    end)
    editTest("viewer buttons, directions and unavailable resources",function(set)
        local v=CreateFromMixins(EditModeCooldownViewerSystemMixin)
        local i,s=Enum.EditModeCooldownViewerSystemIndices,Enum.EditModeCooldownViewerSetting
        function v:HasSetting(k) return k~=s.IconSize end
        for _,index in ipairs({i.Essential,i.Utility,i.BuffIcon,i.BuffBar}) do
            v.systemIndex=index
            T.eq(v:ShouldShowSetting(s.IconSize),false)
            T.eq(v:ShouldShowSetting(s.BarContent),index==i.BuffBar)
            T.eq(v:ShouldShowSetting(s.IconDirection),index~=i.BuffBar)
            T.eq(v:ShouldShowSetting(s.IconLimit),index==i.Essential or index==i.Utility)
            T.eq(v:ShouldShowSetting(s.HideWhenInactive),index==i.BuffIcon or index==i.BuffBar)
        end
        for _,dir in ipairs({"LEFT","RIGHT","DOWN","UP"}) do
            set("HUD_EDIT_MODE_SETTING_COOLDOWN_VIEWER_ICON_DIRECTION_"..dir,dir)
        end
        function v:DoesSettingValueEqual(k,value) T.eq(k,s.Orientation) return value==self.orientation end
        local info={setting=s.IconDirection,options={{},{}}}
        v.orientation=Enum.CooldownViewerOrientation.Horizontal
        T.eq(v:UseSettingAltName(s.IconLimit),true)
        T.same(v:UpdateDisplayInfoOptions(info).options,{{text="LEFT"},{text="RIGHT"}})
        v.orientation=Enum.CooldownViewerOrientation.Vertical
        T.eq(v:UseSettingAltName(s.IconLimit),false)
        T.same(v:UpdateDisplayInfoOptions(info).options,{{text="DOWN"},{text="UP"}})
        T.same(info.options,{{},{}})
        local kiosk,buttons,opened=false,{},{}
        set("Kiosk",{IsEnabled=function() return kiosk end})
        set("CooldownViewerSettings",{ShowUIPanel=function(_,edit) opened.settings=edit end,
            ShowOptionsPanel=function(_,edit) opened.options=edit end})
        function buttons:Acquire()
            local b={}
            function b:SetText(text) self.text=text end
            function b:SetOnClickHandler(fn) self.click=fn end
            function b:SetNewTagID(tag) self.tag=tag end
            function b:Show() self.shown=true end
            self[#self+1]=b
            return b
        end
        T.eq(v:AddExtraButtons(buttons),true)
        T.eq(buttons[1].layoutIndex,5)
        T.eq(buttons[1].tag,not era and "ADVANCED_COOLDOWN_SETTINGS1" or nil)
        buttons[1].click()
        buttons[2].click()
        T.same(opened,{settings=true,options=true})
        kiosk=true
        v:AddExtraButtons(buttons)
        T.eq(#buttons,3)
        T.eq(buttons[3].layoutIndex,6)
        function v:SetIsEditing(value) self.edit=value end
        v:OnEditModeExit()
        T.eq(v.edit,false)
        local r=CreateFromMixins(EditModePersonalResourceDisplaySystemMixin)
        if not era then
            function r:HasSetting() return true end
            T.eq(r:ShouldShowSetting(Enum.EditModePersonalResourceDisplaySetting.HideClassInfoOnPlayerFrame),false)
            T.eq(r:ShouldShowSetting(Enum.EditModePersonalResourceDisplaySetting.HideClassInfo),true)
        end
        function r:SetIsInEditMode(value) self.edit=value end
        r:OnEditModeExit()
        T.eq(r.edit,false)
        function r:HasClassInfo() return self.enabled end
        r.HasAlternatePowerBar=r.HasClassInfo
        set("HUD_EDIT_MODE_PERSONAL_RESOURCE_DISPLAY_NO_ALT_POWER_BAR_TOOLTIP","alt")
        set("HUD_EDIT_MODE_PERSONAL_RESOURCE_DISPLAY_NO_CLASS_RESOURCES_TOOLTIP","class")
        for _,key in ipairs({"HideClassInfo","HideClassInfoOnPlayerFrame","HideAltPower"}) do
            local row={setting=Enum.EditModePersonalResourceDisplaySetting[key]}
            r.enabled=false
            local disabled=r:UpdateDisplayInfoOptions(row)
            T.eq(disabled.disabled,true)
            T.eq(disabled.disabledTooltipText,key=="HideAltPower" and "alt" or "class")
            T.eq(row.disabled,nil)
            r.enabled=true
            T.eq(r:UpdateDisplayInfoOptions(row),row)
        end
    end)
    editTest("meter resize limits and saved dimensions",function(set)
        local m=CreateFromMixins(EditModeDamageMeterSystemMixin)
        local b,s,changes={},Enum.EditModeDamageMeterSetting,{}
        function m:HasSetting(k) return k==s.BackgroundTransparency end
        function m:DoesSettingValueEqual() return true end
        T.eq(m:ShouldShowSetting(s.BackgroundTransparency),true)
        T.eq(m:ShouldShowSetting(s.Style),false)
        m.EditModeResizeButton=b
        m.settingDisplayInfoMap={[s.FrameWidth]={minValue=20,maxValue=90},[s.FrameHeight]={minValue=10,maxValue=70}}
        function b:SetScript(key,fn) self[key]=fn end
        function b:SetButtonState(state,lock) self.state={state,lock} end
        function b:GetHighlightTexture() return self end
        function b:Show() self.shown=true end
        function b:Hide() self.shown=false end
        function m:SetResizeBounds(...) self.bounds={...} end
        function m:SetResizable(value) self.resizable=value end
        function m:SetIsEditing(value) self.edit=value end
        function m:StartSizing(point) self.point=point end
        function m:StopMovingOrSizing() self.point=nil end
        function m:SetUserPlaced(value) self.placed=value end
        function m:GetWidth() return 52 end
        function m:GetHeight() return 32 end
        set("EditModeManagerFrame",{OnSystemSettingChange=function(_,frame,k,n)
            T.eq(frame,m)
            changes[#changes+1]={k,n}
        end})
        m:OnSystemLoad()
        T.same(m.bounds,{20,10,90,70})
        m:OnEditModeEnter()
        T.eq(m.resizable,true)
        T.eq(b.shown,true)
        b:OnMouseDown()
        T.eq(m.point,"BOTTOMRIGHT")
        T.same(b.state,{"PUSHED",true})
        T.eq(b.shown,false)
        b:OnMouseUp()
        T.eq(m.point,nil)
        T.eq(m.placed,false)
        T.same(b.state,{"NORMAL",false})
        T.eq(b.shown,true)
        T.same(changes,{{s.FrameWidth,52},{s.FrameHeight,32}})
        m:OnEditModeExit()
        T.eq(b.shown,false)
        T.eq(m.resizable,false)
        T.eq(m.edit,false)
    end)
    local function capstoneTest(name,fn)
        test("capstone controls: "..client.." "..name,function()
            T.finally(H.snapshot())
            local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,
                level8=true,level9=true,uiSource=source,clock={start=1},
                inspectUISource=source and function(_,scope) env=scope end})
            st.onUIFailure=function(path) error(path) end
            fn(TalentButtonUtil.BaseVisualState)
        end)
    end
    capstoneTest("spending crosses tiers and respects parent state",function(s)
        local node={entryIDs={11,12,13},ranksPurchased=1,totalMaxRanks=5}
        local track=CreateFromMixins(TalentButtonCapstoneWithTrackMixin)
        function track:GetNodeInfo() return node end
        function track:GetVisualState() return self.state end
        function track:GetTalentFrame() return self end
        function track:GetAndCacheEntryInfo(id) return {maxRanks=id==11 and 1 or 2,definitionID=id} end
        function track:GetAndCacheDefinitionInfo(id) if id~=12 then return {spellID=id+90} end end
        function track:CanPurchaseRank() return true end
        track.Track={trackType="Round"}
        local pip=CreateFromMixins(TalentButtonCapstonePipMixin)
        function pip:GetParent() return track end
        function pip:GetTalentFrame() return track end
        function pip:GetEntryID() return 12 end
        T.same(track:GetPipSpellIDs(),{101,103})
        T.eq(track:GetProgressBarAtlas(),"talents-node-apex-bar-base")
        T.eq(pip:CalculateSpendText(),"0")
        T.eq(pip:CalculateVisualState(),s.Disabled)
        node.ranksPurchased=0
        T.eq(pip:CalculateSpendText(),nil)
        node.ranksPurchased=2
        T.eq(track:GetProgressBarAtlas(),"talents-node-apex-bar-half")
        T.eq(pip:CalculateSpendText(),"1")
        T.eq(pip:CalculateVisualState(),s.Normal)
        track.state=s.Gated
        T.eq(pip:CalculateVisualState(),s.Gated)
        T.eq(pip:CalculateSpendText(),nil)
        track.state=s.DisplayError
        T.eq(pip:CalculateVisualState(),s.DisplayError)
        node.ranksPurchased=5
        track.Track.trackType="Line"
        T.eq(track:GetProgressBarAtlas(),"talents-node-apex-active-bar-full")
        T.same(pip:CalculateSpendStateForPip(),{ranksSpent=2,isActivePip=false})
        node=nil
        T.same(pip:CalculateSpendStateForPip(),{ranksSpent=0,isActivePip=false})
        T.eq(track:IsMaxed(),false)
    end)
    capstoneTest("track rebuild releases every pip and anchors only three",function()
        local node={entryIDs={11,12,13,14},ranksPurchased=0,totalMaxRanks=4}
        local b=Mixin(CreateFrame("Frame"),TalentButtonCapstoneWithTrackMixin)
        b.Track={trackType="Round",ProgressBar=b:CreateTexture()}
        b.trackPipArray={}
        local released={}
        function b:GetTalentFrame() return self end
        function b:GetNodeInfo() return node end
        function b:GetAndCacheEntryInfo() return {maxRanks=1} end
        function b:ReleaseTalentDisplayFrame(p) released[#released+1]=p.id end
        function b:AcquireTalentDisplayFrame(kind,mixin)
            T.eq(kind,Enum.TraitNodeEntryType.SpendCapstoneCircle)
            T.eq(mixin,env.TalentButtonCapstonePipMixin)
            local p=CreateFrame("Frame")
            p:Hide()
            function p:Init(frame) T.eq(frame,b) end
            function p:SetEntryID(id) self.id=id end
            function p:SetLayoutIndex(i) self.i=i end
            function p:UpdateVisualState() self.updated=true end
            function p:UpdateSpendText() T.eq(self.updated,true) end
            return p,true
        end
        b:UpdateTrack()
        T.eq(#b.trackPipArray,4)
        T.eq(b.trackPipArray[4]:IsShown(),false)
        local p=b.trackPipArray[2]
        T.eq(p.i,2)
        T.eq(p:GetParent(),b)
        T.eq(p:IsShown(),true)
        local function point(row)
            local anchor,to,relative,x,y=row:GetPoint()
            T.eq(to,b.Track.ProgressBar)
            return {anchor,relative,x,y}
        end
        T.same(point(p),{"CENTER","BOTTOM",0,4})
        b.Track.trackType="Line"
        b:UpdateTrack()
        T.same(released,{11,12,13,14})
        T.same(point(b.trackPipArray[3]),{"CENTER","RIGHT",0,0})
        node=nil
        b:UpdateTrack()
        T.eq(#b.trackPipArray,0)
        T.eq(#released,8)
    end)
    capstoneTest("art scales regions, dims gated icons and resets effects",function(s)
        local b=Mixin(CreateFrame("Frame"),TalentButtonArtMixin)
        for _,key in ipairs({"Icon","DisabledOverlay","StateBorder","StateBorderHover","Glow","Ghost"}) do
            b[key]=b:CreateTexture()
        end
        b.artSet={locked="gate",disabled="off",refundInvalid="refund"}
        b.sizingAdjustment={{region="Icon",adjust=-2,scale=.75}}
        b.buttonSizeScaleOverride=2
        b:SetAndApplySize(10,15)
        T.same({b.Icon:GetSize()},{18,28})
        T.eq(b.Icon:GetScale(),.75)
        b:ApplyVisualState(s.Gated)
        T.eq(math.abs(b.DisabledOverlay:GetAlpha()-.7)<1/255,true)
        T.eq(b.StateBorder:GetAtlas(),"gate")
        b:ApplyVisualState(s.Locked)
        T.eq(b.StateBorderHover:GetAtlas(),"off")
        b:ApplyVisualState(s.RefundInvalid)
        T.eq(math.abs(b.DisabledOverlay:GetAlpha()-.3)<1/255,true)
        b:OnLeaveVisuals()
        TalentButtonCapstonePipMixin.OnEnterVisuals(b)
        T.eq(b.StateBorderHover:IsShown(),false)
        b:OnEnterVisuals()
        TalentButtonCapstonePipMixin.OnLeaveVisuals(b)
        T.eq(b.StateBorderHover:IsShown(),true)
        local cancelled={}
        function b:ShouldBeVisible() return true end
        function b:AddEffect(id,owner,relative,x,y,scale)
            T.eq(scale,2)
            return {CancelEffect=function() cancelled[#cancelled+1]=id end}
        end
        b.animEffectScaleMultiplier=2
        b:PlayPurchaseInProgressEffect(b,{3,4})
        b:PlayPurchaseCompleteEffect(b,{5})
        b:ResetActiveVisuals()
        T.same(cancelled,{3,4,5})
    end)
    capstoneTest("rank preview and purchased tooltip lines",function()
        for _,suffix in ipairs({"NORMAL","PREVIEW"}) do
            local key="TALENT_BUTTON_TOOLTIP_CAPSTONE_RANK_STAGE_FORMAT_"..suffix
            H.stub(_G,key,suffix.." %d/%d %s")
            if env~=_G then H.stub(env,key,_G[key]) end
        end
        local tip=CreateFromMixins(TalentButtonCapstoneTooltipMixin)
        local info={}
        local line={type=Enum.TooltipDataLineType.SpellDescription,leftText="text"}
        function tip:StripColorsFromText(text) return "plain" end
        local function check(rank,bought,value)
            tip:InitCapstoneEntryTooltipInfo(info,rank,3,bought)
            T.eq(info.append,true)
            info.linePreCall(nil,line)
            T.eq(line.leftText,value)
            T.eq(line.leftColor,bought and NORMAL_FONT_COLOR or DISABLED_FONT_COLOR)
        end
        check(1,true,TALENT_BUTTON_TOOLTIP_CAPSTONE_RANK_STAGE_FORMAT_NORMAL:format(1,3,"text"))
        check(1,false,TALENT_BUTTON_TOOLTIP_CAPSTONE_RANK_STAGE_FORMAT_PREVIEW:format(0,3,"plain"))
        check(2,false,TALENT_BUTTON_TOOLTIP_CAPSTONE_RANK_STAGE_FORMAT_PREVIEW:format(2,3,"plain"))
    end)
    local function playerTest(name,fn)
        test("player controls: "..client.." "..name,function()
            T.finally(H.snapshot())
            local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,
                level8=true,level9=true,uiSource=source,clock={start=1},
                inspectUISource=source and function(_,scope) env=scope end})
            st.onUIFailure=function(path) error(path) end
            fn(PlayerFrame,not era and PlayerFrame_GetPlayerFrameContentContextual(),st)
        end)
    end
    local function trackingTest(name,fn)
        test("tracking bars: "..client.." "..name,function()
            T.finally(H.snapshot())
            local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,
                level8=true,level9=true,uiSource=source,clock={start=1},
                inspectUISource=source and function(_,scope) env=scope end})
            st.onUIFailure=function(path) error(path) end
            local function set(key,value)
                H.stub(_G,key,value)
                if env~=_G then H.stub(env,key,value) end
            end
            local function bar(mixin)
                local row=Mixin(CreateFrame("Frame"),mixin)
                row.StatusBar=CreateFrame("StatusBar")
                row.StatusBar:SetStatusBarTexture(1234)
                function row:SetBarValues(...) self.values={...} end
                function row:SetBarText(text) self.label=text end
                function row:UpdateTextVisibility() self.updated=true end
                function row.StatusBar:ProcessChangesInstantly() self.flush=(self.flush or 0)+1 end
                function row.StatusBar:SetBarTexture(texture,defer) self.texture,self.defer=texture,defer end
                function row.StatusBar:SetAnimationTextures(a,b) self.flare,self.fill=a,b end
                function row.StatusBar:InitializeTextStatusBar() self.ready=true end
                return row
            end
            fn(bar,set)
        end)
    end
    trackingTest("XP and trial cap",function(bar,set)
        local row=bar(ExpBarMixin)
        local trial=false
        set("GameLimitedMode_IsBankedXPActive",function() return trial end)
        set("GameLimitedMode_GetLevelLimit",function() return 20 end)
        set("UnitLevel",function() return 20 end)
        set("UnitXP",function() return 13 end)
        set("UnitXPMax",function() return 80 end)
        set("UnitTrialXP",function() return 21 end)
        set("XP_STATUS_BAR_TEXT","XP %d/%d")
        H.stub(GameRulesUtil,"GetEffectiveMaxLevelForPlayer",function() return 60 end)
        row.ExhaustionLevelFillBar=row:CreateTexture()
        row.ExhaustionTick={Highlight=row:CreateTexture()}
        row:OnLoad()
        T.same(row.values,{13,0,80,20,60})
        T.eq(row.label,era and "(17%) 13 / 80" or "XP 13/80")
        T.ok(row:IsEventRegistered("PLAYER_XP_UPDATE"))
        trial=true
        row:OnEvent("PLAYER_XP_UPDATE")
        T.same(row.values,{1,0,1,20,60})
        T.eq(row.currXP,21)
        row:OnEvent("CVAR_UPDATE","xpBarText")
        T.ok(row.updated)
        if era then T.eq(row.StatusBar:GetStatusBarColor(),0.58)
        else T.eq(row.StatusBar.texture,"UI-HUD-ExperienceBar-Fill-Experience") end
    end)
    trackingTest("watched faction thresholds and cap",function(bar,set)
        local row=bar(ReputationStatusBarMixin)
        local d={factionID=7,reaction=5,name="Guild",currentStanding=3350,currentReactionThreshold=3000,nextReactionThreshold=9000}
        H.stub(C_Reputation,"GetWatchedFactionData",function() return d end)
        H.stub(C_GossipInfo,"GetFriendshipReputation",function() return {friendshipFactionID=0} end)
        set("MAX_REPUTATION_REACTION",8)
        set("FACTION_BAR_COLORS",{[5]={r=0.2,g=1,b=0},[8]={r=0,g=1,b=0}})
        row:Update()
        T.same(row.values,{350,0,6000,5,8})
        T.eq(row.label,"Guild 350 / 6000")
        if era then T.eq(row.StatusBar:GetStatusBarColor(),0.2)
        else T.ok(row.StatusBar.defer) end
        d.reaction,d.nextReactionThreshold=8,3000
        row:Update()
        T.eq(row.StatusBar.flush,1)
        T.same(row.values,{1,0,1,8,8})
        T.eq(row.label,"Guild")
    end)
    trackingTest("rested overflow and disabled XP",function(bar,set)
        local row=bar(ExpBarMixin)
        row:SetWidth(200)
        row.ExhaustionLevelFillBar=row:CreateTexture()
        local tick=Mixin(CreateFrame("Frame",nil,row),ExhaustionTickMixin)
        row.ExhaustionTick=tick
        tick.Highlight=row:CreateTexture()
        local rested=30
        set("UnitXP",function() return 50 end)
        set("UnitXPMax",function() return 100 end)
        set("GetXPExhaustion",function() return rested end)
        set("GetRestState",function() return 1 end)
        set("IsPlayerAtEffectiveMaxLevel",function() return false end)
        H.stub(GameRulesUtil,"IsPlayerAtEffectiveMaxLevel",function() return false end)
        set("IsXPUserDisabled",function() return false end)
        row:UpdateTick()
        T.eq(row.ExhaustionLevelFillBar:GetWidth(),160)
        rested=75
        tick:UpdateTickPosition()
        T.eq(row.ExhaustionLevelFillBar:IsShown(),not era)
        if not era then T.eq(row.ExhaustionLevelFillBar:GetWidth(),200) end
        set("IsXPUserDisabled",function() return true end)
        tick:UpdateTickPosition()
        T.eq(tick:IsShown(),false)
    end)
    trackingTest("container layout",function(_,set)
        local c=Mixin(CreateFrame("Frame"),StatusTrackingBarContainerMixin)
        c:SetSize(500,15)
        function c:UpdateDividers(n) self.segments=n end
        if not era then H.stub(InputUtil,"IsGamepadUIEnabled",function() return true end) end
        local create=CreateFrame
        set("CreateFrame",function(_,_,parent,template)
            local row=create("Frame",nil,parent)
            row.StatusBar=create("StatusBar",nil,row)
            row.template=template
            return row
        end)
        c:StatusTrackingBarContainer_OnLoad()
        T.eq(c.shownBarIndex,-1)
        T.eq(c.bars[1].template,"ReputationStatusBarTemplate")
        T.eq(c.bars[4].template,"ExpStatusBarTemplate")
        T.eq(c.bars[4]:IsShown(),false)
        T.eq(c.bars[4].StatusBar:GetWidth(),era and 500 or 593)
        if era then
            c.MainMenuBarTextures,c.StandaloneTextures={c:CreateTexture()},{c:CreateTexture()}
            c:UseMainMenuBarArt(false)
            T.eq(c.MainMenuBarTextures[1]:IsShown(),false)
            T.ok(c.StandaloneTextures[1]:IsShown())
        else
            T.eq(c.segments,10)
            c:SetWidth(400)
            c:ResizeContainerBars()
            T.eq(c.bars[6]:GetWidth(),397)
        end
    end)
    trackingTest("defer switch until fade completes",function()
        local c=Mixin(CreateFrame("Frame"),StatusTrackingBarContainerMixin)
        local a,b=CreateFrame("Frame"),CreateFrame("Frame")
        b:Hide()
        function b:UpdateAll() self.updated=true end
        c.shownBarIndex,c.bars=1,{a,b}
        c.FadeOutAnimation={IsPlaying=function() return false end,Restart=function(self) self.started=true end}
        c.MaxLevelFadeOutAnimation,c.FadeInAnimation=c.FadeOutAnimation,c.FadeOutAnimation
        function c:UpdateShownState() self.updated=true end
        c:SetShownBar(2)
        T.ok(c.FadeOutAnimation.started)
        T.eq(c:GetShownBar(),a)
        StatusTrackingBarContainerFadeOutAnimationMixin.OnFinished({GetParent=function() return c end})
        T.ok(c.updated and b.updated and b:IsShown())
        T.eq(a:IsShown(),false)
        T.eq(c:GetShownBar(),b)
        T.eq(c.pendingBarToShowIndex,nil)
    end)
    if not era then
        trackingTest("pet XP updates",function(bar,set)
            local row=bar(PetExpBarMixin)
            row.OverlayFrame=CreateFrame("Frame")
            row:SetWidth(250)
            local value=4
            set("GetPetExperience",function() return value,30 end)
            set("UnitLevel",function(unit) T.eq(unit,"pet"); return 12 end)
            set("XP_STATUS_BAR_TEXT","XP %d/%d")
            row:OnLoad()
            T.same(row.values,{4,0,30,12})
            T.eq(row.StatusBar:GetWidth(),250)
            value=7
            row:OnEvent("UNIT_PET_EXPERIENCE")
            T.eq(row.label,"XP 7/30")
        end)
    end
    playerTest("cast bar attachment and item drops",function(player)
        local cast,pet=PlayerCastingBarFrame,PetCastingBarFrame
        local removed,item,equipped
        local manager={RemoveManagedFrame=function(_,bar) removed=bar end}
        UIParentBottomManagedFrameContainer=manager
        GetBottomManagedFrameContainer=function() return manager end
        H.stub(env,"GetBottomManagedFrameContainer",GetBottomManagedFrameContainer)
        cast.SetLook=function(self,look) self.look=look end
        pet.SetLook=cast.SetLook
        PlayerFrame_AttachCastBar()
        T.ok(removed==cast and cast:GetParent()==player and cast.attachedToPlayerFrame and cast.ignoreFramePositionManager)
        T.same({cast.look,pet.look,pet:GetWidth(),pet:GetHeight(),(cast:GetPoint())},{"UNITFRAME","UNITFRAME",150,10,"TOPRIGHT"})
        PlayerFrame_DetachCastBar()
        T.eq(cast.attachedToPlayerFrame,false)
        T.eq(cast.ignoreFramePositionManager,nil)
        T.same({cast.look,pet.look,pet:GetWidth(),pet:GetHeight(),cast:GetFrameStrata()},{"CLASSIC","CLASSIC",195,13,"HIGH"})
        CursorHasItem=function() return item end
        AutoEquipCursorItem=function() equipped=item end
        PlayerFrame_OnReceiveDrag()
        T.eq(equipped,nil)
        item=123
        PlayerFrame_OnReceiveDrag()
        T.eq(equipped,123)
    end)
    playerTest("raid group, leader and ready states",function(_,context)
        local group=era and PlayerFrameGroupIndicator or context.GroupIndicator
        local ready=era and PlayerFrameReadyCheck or context.ReadyCheck
        local leader=era and PlayerLeaderIcon or context.LeaderIcon
        local other=era and PlayerMasterIcon or context.GuideIcon
        IsInRaid=function() return true end
        GetNumGroupMembers=function() return 2 end
        GetRaidRosterInfo=function(i) return i==1 and "other" or UnitName("player"),0,i+2 end
        PlayerFrame_UpdateGroupIndicator()
        T.ok(group:IsShown())
        T.eq(PlayerFrameGroupIndicatorText:GetText(),GROUP.." 4")
        T.eq(group:GetWidth(),PlayerFrameGroupIndicatorText:GetWidth()+40)
        IsInRaid=function() return false end
        PlayerFrame_UpdateGroupIndicator()
        T.ok(not group:IsShown())
        UnitIsGroupLeader=function() return true end
        IsInGroup=function() return true end
        H.stub(C_PartyInfo,"GetLootMethod",function() return 1,0 end)
        HasLFGRestrictions=function() return true end
        PlayerFrame_UpdatePartyLeader()
        T.eq(leader:IsShown(),era)
        T.ok(other:IsShown())
        local status
        GetReadyCheckStatus=function() return status end
        ReadyCheck_Start=function(f) f:Show() end
        H.stub(env,"ReadyCheck_Start",ReadyCheck_Start)
        ReadyCheck_Confirm=function(f,v) f.answer=v end
        H.stub(env,"ReadyCheck_Confirm",ReadyCheck_Confirm)
        PlayerFrame_UpdateReadyCheck()
        T.ok(not ready:IsShown())
        status="waiting"
        PlayerFrame_UpdateReadyCheck()
        T.ok(ready:IsShown())
        for i,key in ipairs({"ready","notready"}) do
            status=key
            PlayerFrame_UpdateReadyCheck()
            T.eq(ready.answer,2-i)
        end
        PlayerSpeakerFrame=CreateFrame("Frame")
        PlayerFrame_UpdateVoiceStatus(true)
        T.ok(not PlayerSpeakerFrame:IsShown())
    end)
    playerTest("trial account queries share the character snapshot",function(_,_,st)
        T.same({GetExpansionTrialInfo()}, {false})
        T.eq(select("#", GetExpansionTrialInfo()), 2)
        T.eq(IsExpansionTrial(), false)
        T.eq(C_ClassTrial.IsClassTrialCharacter(), false)
        st.character.set({player={trial=true, restrictedAccount={maxLevel=20, maxMoney=100, professionCap=50}}})
        T.eq(GameLimitedMode_GetLevelLimit(), 20)
        T.eq(IsExpansionTrial(), false)
        st.character.set({player={expansionTrial=true, expansionTrialRemainingSeconds=120, classTrial=true}})
        T.same({GetExpansionTrialInfo()}, {true, 120})
        T.eq(IsExpansionTrial(), true)
        T.eq(C_ClassTrial.IsClassTrialCharacter(), true)
        T.eq(GameLimitedMode_IsActive(), false)
        T.eq(GameLimitedMode_IsBankedXPActive(), true)
        st.character.set({player={veteranTrial=true, restrictedAccount={maxLevel=10}}})
        T.same({GetExpansionTrialInfo()}, {false})
        T.eq(IsExpansionTrial(), false)
        T.eq(C_ClassTrial.IsClassTrialCharacter(), false)
        T.eq(GameLimitedMode_GetLevelLimit(), 10)
    end)
    if not era and source then
        playerTest("subscription entry points run the pinned bootstrap",function(_,_,st)
            T.eq(st.installedFrom.SubscriptionInterstitial_LoadUI, "blizzard-ui")
            T.eq(st.installedFrom.SubscriptionInterstitial_ShowSubscriptionPeriod, "blizzard-ui")
            local loads, shown, available = {}, nil, false
            H.stub(_G,"SubscriptionInterstitialFrame",nil)
            H.stub(C_AddOns,"LoadAddOn",function(name)
                loads[#loads+1] = name
                if not available then return false, "MISSING" end
                H.stub(_G,"SubscriptionInterstitialFrame",{ShowInterstitial=function(_,kind) shown=kind end})
                return true
            end)
            SubscriptionInterstitial_LoadUI()
            T.eq(SubscriptionInterstitialFrame, nil)
            available = true
            SubscriptionInterstitial_ShowSubscriptionPeriod()
            T.same(loads, {"Blizzard_SubscriptionInterstitialUI","Blizzard_SubscriptionInterstitialUI"})
            T.eq(shown, Enum.SubscriptionInterstitialType.SubscriptionPeriod)
        end)
    end
    playerTest("help requests use fixture responses and keep event payloads",function(_,_,st)
        local events = {}
        st.fireEvent = function(event,...)
            events[#events+1] = {event,{n=select("#",...),...}}
        end
        T.eq(IsGMClient(), false)
        GetGMStatus()
        GetWebTicket()
        st.advance(.01)
        T.same(events, {})
        st.character.set({player={gmClient=true, gmStatus=GMTICKET_QUEUE_STATUS_ENABLED,
            webTicket={numTickets=1,ticketStatus=LE_TICKET_STATUS_NMI,caseIndex=5,caseTitle="A ticket"}}})
        T.eq(IsGMClient(), true)
        GetGMStatus()
        GetWebTicket()
        T.same(events, {})
        st.advance(.01)
        T.same(events, {
            {"UPDATE_GM_STATUS",{GMTICKET_QUEUE_STATUS_ENABLED,n=1}},
            {"UPDATE_WEB_TICKET",{true,1,LE_TICKET_STATUS_NMI,5,[7]="A ticket",n=8}},
        })
        st.character.set({player={webTicket=false}})
        T.eq(IsGMClient(), false)
        GetWebTicket()
        st.advance(.01)
        T.same(events[3], {"UPDATE_WEB_TICKET",{false,n=8}})
    end)
    playerTest("invalid account fixtures preserve the last valid snapshot",function(_,_,st)
        st.character.set({player={expansionTrial=true,expansionTrialRemainingSeconds=60,gmClient=true}})
        for _,bad in ipairs({
            {webTicket=0,key="webTicket"}, {webTicket="open",key="webTicket"},
            {webTicket={waitTimeMinutes="soon"},key="webTicket.waitTimeMinutes"},
            {webTicket={caseTitle=true},key="webTicket.caseTitle"}, {gmStatus=true,key="gmStatus"},
            {expansionTrialRemainingSeconds="60",key="expansionTrialRemainingSeconds"},
        }) do
            local key = bad.key
            bad.key = nil
            T.raises(function() st.character.set({player=bad}) end, "player."..key)
            T.same({GetExpansionTrialInfo()},{true,60})
            T.eq(IsGMClient(),true)
        end
    end)
    playerTest("framerate diagnostics preserve unsupported, CPU and GPU reports",function(_,_,st)
        T.eq(IsCpuBound(), nil)
        st.character.set({screen={framerate=83,cpuBound=true}})
        T.eq(GetFramerate(), 83)
        T.eq(IsCpuBound(), true)
        st.character.set({screen={cpuBound=false}})
        T.eq(IsCpuBound(), false)
        st.character.set({screen=false})
        T.eq(IsCpuBound(), nil)
    end)
    playerTest("stat bindings: shared unit modifiers, combat and attack power",function(_,_,st)
        st.character.set({stats={dodgeFromAttribute=.12,parryFromAttribute=.15,healthModifier=1.2,powerModifier=.9,
            hpPerStamina=10,overrideAPBySpellPower=.4,overrideSpellPowerByAP=.6,dualWieldPenalty=true,
            ignoreDualWieldWeapon=true,effectiveAttackPower={101,52,73,80,60}},
            pet={name="Cat",stats={healthModifier=1.5,powerModifier=.8,hpPerStamina=8,meleeHaste=3,spellDamage=7}}})
        T.eq(GetDodgeChanceFromAttribute(),.12)
        T.eq(GetParryChanceFromAttribute(),.15)
        T.eq(GetUnitHealthModifier("pet"),1.5)
        T.eq(GetUnitHealthModifier("player"),1.2)
        T.eq(GetUnitPowerModifier("player"),.9)
        T.eq(GetUnitPowerModifier("pet"),.8)
        T.eq(UnitHPPerStamina("pet"),8)
        T.eq(UnitHPPerStamina("player"),10)
        T.eq(GetPetMeleeHaste(),3)
        T.eq(GetPetSpellBonusDamage(),7)
        T.eq(GetOverrideAPBySpellPower(),.4)
        T.eq(GetOverrideSpellPowerByAP(),.6)
        T.ok(HasDualWieldPenalty() and HasIgnoreDualWieldWeapon())
        T.same({PlayerEffectiveAttackPower()},{101,52,73,80,60})
        T.eq(PlayerIsInCombat(),false)
        st.setCombat(true)
        T.ok(PlayerIsInCombat())
        st.setCombat(false)
        st.character.set({player={combat=true},pet=false,stats={}})
        T.ok(PlayerIsInCombat())
        T.eq(GetPetMeleeHaste(),0)
        T.eq(GetOverrideAPBySpellPower(),0)
        T.eq(HasIgnoreDualWieldWeapon(),false)
    end)
    playerTest("stat bindings: health by GUID tracks live units only",function(_,_,st)
        st.character.set({target={name="One",health=1,maxHealth=4}})
        local id=UnitGUID("target")
        T.ok(id)
        local value=UnitPercentHealthFromGUID(id)
        if era then T.eq(value,.25) else T.ok(issecretvalue(value)) end
        st.character.set({target=false})
        T.eq(UnitPercentHealthFromGUID(id),nil)
    end)
    playerTest("movement predicates: submerged units and client-specific controls", function(_, _, st)
        T.eq(IsSubmerged(), false)
        st.character.set({player={submerged=true}, target={name="Enemy", hostile=true},
            mouseover={name="Other", hostile=true, submerged=true}})
        T.eq(IsSubmerged(), true)
        T.eq(IsSubmerged("target"), false)
        T.eq(IsSubmerged("mouseover"), true)
        T.eq(IsSubmerged("focus"), false)
        if era then
            T.eq(IsPlayerAttacking("mouseover"), false)
            StartAttack("mouseover")
            T.eq(IsPlayerAttacking("mouseover"), true)
            T.eq(IsPlayerAttacking("target"), false)
            StopAttack()
            T.eq(IsPlayerAttacking("mouseover"), false)
        else
            T.eq(IsVehicleAimAngleAdjustable(), false)
            T.eq(IsVehicleAimPowerAdjustable(), false)
            st.character.set({player={vehicle=true, controllingVehicle=true, vehicleAimAngleAdjustable=true}})
            T.eq(IsVehicleAimAngleAdjustable(), true)
            T.eq(IsVehicleAimPowerAdjustable(), false)
            st.character.set({player={vehicle=true, controllingVehicle=true, vehicleAimPowerAdjustable=true}})
            T.eq(IsVehicleAimAngleAdjustable(), false)
            T.eq(IsVehicleAimPowerAdjustable(), true)
            st.character.set({player={vehicle=true, vehicleAimPowerAdjustable=true}})
            T.eq(IsVehicleAimPowerAdjustable(), false)
        end
    end)
    playerTest("binding motion: pitch, swimming and ground intent",function(_,_,st)
        local function p() return st.character.state().player end
        st.character.set({player={swimming=true}})
        JumpOrAscendStart()
        T.ok(IsPlayerMoving())
        PitchDownStart()
        TurnLeftStart()
        PitchDownStop()
        T.ok(p().turning)
        TurnLeftStop()
        T.eq(p().turning,false)
        PitchUpStart()
        T.ok(p().turning)
        PitchUpStop()
        SitStandOrDescendStart()
        AscendStop()
        T.ok(IsPlayerMoving())
        DescendStop()
        T.eq(IsPlayerMoving(),false)
        st.character.set({player={}})
        SitStandOrDescendStart()
        DescendStop()
        T.ok(p().sitting)
        if not era then ToggleSit() else SitStandOrDescendStart() end
        T.eq(p().sitting,false)
        JumpOrAscendStart()
        T.ok(p().jumping)
        AscendStop()
        T.eq(p().jumping,false)
        T.eq(IsPlayerMoving(),false)
    end)
    playerTest("input build options preserve false and unknown",function(_,_,st)
        T.eq(GetBuildOption("CanChangeAutoRangedCombatSpell"),nil)
        st.character.set({buildOptions={CanChangeAutoRangedCombatSpell=true,RestrictedAuraAPI=false}})
        T.eq(GetBuildOption("CanChangeAutoRangedCombatSpell"),true)
        T.eq(GetBuildOption("RestrictedAuraAPI"),false)
        T.eq(GetBuildOption("Unknown"),nil)
        st.character.set({buildOptions={}})
        T.eq(GetBuildOption("CanChangeAutoRangedCombatSpell"),nil)
    end)
    playerTest("binding motion: RunBinding dispatches jump edges and screenshot",function(_,_,st)
        local events={}
        H.stub(st,"fireEvent",function(event) events[#events+1]=event end)
        st.character.set({player={swimming=true}})
        wipe(events)
        RunBinding("JUMP","down")
        T.ok(IsPlayerMoving())
        RunBinding("JUMP","up")
        T.eq(IsPlayerMoving(),false)
        RunBinding("SCREENSHOT","up")
        RunBinding("SCREENSHOT")
        T.same(events,{"PLAYER_STARTED_MOVING","PLAYER_STOPPED_MOVING","SCREENSHOT_STARTED","SCREENSHOT_SUCCEEDED"})
        local unsupported={}
        H.stub(st,"onEmpty",function(...) unsupported={...} end)
        RunBinding("UNKNOWN","down")
        T.same(unsupported,{"RunBinding","UNKNOWN","down"})
        if not era then
            local gamepad={}
            H.stub(GamepadMode,"OpenRadial",function() gamepad[#gamepad+1]="radial" end)
            H.stub(GamepadMode,"ToggleUIFocus",function() gamepad[#gamepad+1]="focus" end)
            RunBinding("OPENRADIAL","up")
            RunBinding("OPENRADIAL")
            RunBinding("TOGGLEUIFOCUS","down")
            T.same(gamepad,{"radial","focus"})
        end
    end)
    playerTest("binding motion: walk, sheath and five camera presets",function(_,_,st)
        st.character.set({player={sheathState=3,runSpeed=9,walkSpeed=3},input={zoom=6}})
        T.eq(GetSheathState(),3)
        ToggleSheath()
        T.eq(GetSheathState(),1)
        ToggleSheath()
        T.eq(GetSheathState(),3)
        MoveForwardStart()
        T.eq(GetUnitSpeed("player"),9)
        ToggleRun()
        T.eq(GetUnitSpeed("player"),3)
        MoveForwardStop()
        T.eq(GetUnitSpeed("player"),0)
        ToggleRun()
        SaveView(5)
        SetView(1)
        PrevView()
        T.eq(tonumber(GetCVar("cameraView")),5)
        T.eq(GetCameraZoom(),6)
        NextView()
        T.eq(GetCameraZoom(),0)
        T.eq(tonumber(GetCVar("cameraView")),1)
    end)
    playerTest("binding motion: world mouse holds share look and clear hover",function(_,_,st)
        st.character.set({mouseover={name="Unit"},input={}})
        TurnOrActionStart()
        T.eq(UnitExists("mouseover") and true or false,false)
        T.ok(IsMouselooking() and IsMouseButtonDown("RightButton"))
        CameraOrSelectOrMoveStart()
        TurnOrActionStop()
        T.ok(IsMouselooking() and IsMouseButtonDown("LeftButton"))
        T.eq(IsMouseButtonDown("RightButton"),false)
        CameraOrSelectOrMoveStop()
        T.eq(IsMouselooking(),false)
        MouselookStart()
        TurnOrActionStart()
        TurnOrActionStop()
        T.ok(IsMouselooking())
        MouselookStop()
        T.eq(IsMouselooking(),false)
    end)
    playerTest("binding motion: independent keys, turning and snapshot reset",function(_,_,st)
        local log={}
        H.stub(st,"fireEvent",function(event,...)
            if event:match("^PLAYER_.*ING$") then
                T.eq(select("#",...),0)
                log[#log+1]={event,IsPlayerMoving()}
            end
        end)
        MoveForwardStart()
        T.ok(IsPlayerMoving())
        MoveForwardStart()
        StrafeLeftStart()
        TurnLeftStart()
        TurnRightStart()
        MoveBackwardStop()
        MoveForwardStop()
        TurnLeftStop()
        T.ok(IsPlayerMoving())
        StrafeLeftStop()
        T.eq(IsPlayerMoving(),false)
        TurnRightStop()
        TurnRightStop()
        T.same(log,{{"PLAYER_STARTED_MOVING",true},{"PLAYER_STARTED_TURNING",true},
            {"PLAYER_STOPPED_MOVING",false},{"PLAYER_STOPPED_TURNING",false}})
        MoveBackwardStart()
        st.character.set({player={moving=false}})
        T.eq(IsPlayerMoving(),false)
        StrafeRightStart()
        StrafeRightStop()
        T.eq(IsPlayerMoving(),false)
        st.character.set({player={moving=true}})
        MoveBackwardStop()
        T.ok(IsPlayerMoving())
    end)
    playerTest("binding motion: autorun, steering and reentrant stop",function(_,_,st)
        local count=0
        H.stub(st,"fireEvent",function(event)
            if event=="PLAYER_STARTED_MOVING" or event=="PLAYER_STOPPED_MOVING" then count=count+1 end
        end)
        ToggleAutoRun()
        StartAutoRun()
        MoveAndSteerStart()
        ToggleAutoRun()
        StopAutoRun()
        T.ok(IsPlayerMoving())
        MoveAndSteerStop()
        T.eq(count,2)
        H.stub(st,"fireEvent",function(event)
            if event=="PLAYER_STARTED_MOVING" then
                T.ok(IsPlayerMoving())
                StopAutoRun()
            elseif event=="PLAYER_STOPPED_MOVING" then
                T.eq(IsPlayerMoving(),false)
                count=count+1
            end
        end)
        StartAutoRun()
        T.eq(count,3)
        T.eq(IsPlayerMoving(),false)
    end)
    playerTest("player conditions change with the snapshot",function(_,_,st)
        T.ok(HasFullControl())
        st.character.set({player={fullControl=false,outOfBounds=true,newlyBoosted=true,threatWarnings=true}})
        T.eq(HasFullControl(),false)
        T.ok(IsOutOfBounds() and IsCharacterNewlyBoosted() and IsThreatWarningEnabled())
        st.character.set({player={}})
        T.ok(HasFullControl())
        T.ok(not IsOutOfBounds() and not IsCharacterNewlyBoosted() and not IsThreatWarningEnabled())
        T.raises(function() st.character.set({player={playTime="invalid"}}) end,"playTime")
        T.raises(function() st.character.set({player={billingRestMinutes=-1}}) end,"billingRestMinutes")
    end)
    playerTest("playtime and level refresh",function(player,context,st)
        local play=era and PlayerPlayTime or context.PlayerPlayTime
        st.character.set({player={playTime="partial",billingRestMinutes=120}})
        T.eq(NoPlayTime(),false)
        PLAYTIME_TIRED,REQUIRED_REST_HOURS="rest %d",5
        PlayerFrame_UpdatePlaytime()
        T.ok(play:IsShown())
        T.eq(play.tooltip,"rest 3")
        PLAYTIME_UNHEALTHY="blocked %d"
        st.character.set({player={playTime="none",billingRestMinutes=65}})
        T.eq(PartialPlayTime(),false)
        PlayerFrame_UpdatePlaytime()
        T.eq(play.tooltip,"blocked 4")
        st.character.set({player={}})
        T.eq(GetBillingTimeRested(),0)
        PlayerFrame_UpdatePlaytime()
        T.ok(not play:IsShown())
        UnitExists=function() return true end
        UnitLevel=function() return 35 end
        UnitEffectiveLevel=function() return 30 end
        UNIT_LEVEL_NON_ATTACKABLE={r=1,g=.82,b=0}
        PlayerFrame_UpdatePartyLeader,PlayerFrame_UpdatePvPStatus,PlayerFrame_UpdateStatus=function() end,function() end,function() end
        PlayerFrame_UpdateGroupIndicator,PlayerFrame_UpdateLayout=function() end,function() end
        PlayerFrame_Update()
        T.eq(PlayerLevelText:GetText(),era and 35 or 30)
        T.ok(not play:IsShown())
        if era then return end
        T.same({PlayerFrame_GetLevelRGBA()},{1,1,1,1})
        T.eq(PlayerFrame_ShowRoleIconInsideInstances(),false)
        PlayerFrame_UpdateRolesAssigned()
        T.ok(PlayerLevelText:IsShown() and not context.RoleIcon:IsShown())
        PlayerFrame_UpdatePlayerNameTextAnchor()
        local point,parent,to,x,y=PlayerName:GetPoint()
        T.ok(parent==player.PlayerFrameContent.PlayerFrameContentMain)
        T.same({point,to,x,y},{"CENTER","TOPLEFT",149,-37})
    end)
    if era then
        playerTest("drag and vehicle animation",function(player)
            local moved,updated
            player.StartMoving=function() moved=true end
            player.StopMovingOrSizing=function() moved=false end
            PlayerFrame_OnDragStart(player)
            T.ok(moved and player:IsUserPlaced())
            PlayerFrame_OnDragStop(player)
            T.eq(moved,false)
            PetFrame.Update=function() updated=true end
            PlayerFrame_AnimateOut(player)
            T.ok(PlayerFrame_IsAnimatedOut(player) and player.animFinished and player.inSequence)
            PlayerFrame_SequenceFinished(player)
            T.ok(updated and not player.inSequence and not PlayerFrame_IsAnimatedOut(player))
            local animation,canceled,repositioned
            player:SetUserPlaced(false)
            player:SetPoint("TOPLEFT",UIParent,"TOPLEFT",5,-10)
            SetUpAnimation=function(_,data) animation=data end
            CancelAnimations=function(f) canceled=f end
            UIParent_UpdateTopFramePositions=function() repositioned=true end
            PlayerFrame_AnimateOut(player)
            T.eq(select(5,animation.getPosFunc(player,.5)),60)
            H.stub(env,"CancelAnimations",CancelAnimations)
            H.stub(env,"UIParent_UpdateTopFramePositions",UIParent_UpdateTopFramePositions)
            PlayerFrame_ResetPosition(player)
            T.ok(canceled==player and repositioned and not player.inSequence and not player.isAnimatedOut)
            local setup
            player.classPowerBar=CreateFrame("Frame")
            player.classPowerBar.Setup=function() setup=true end
            PlayerFrame_ShowVehicleTexture()
            T.ok(PlayerFrameVehicleTexture:IsShown() and not player.classPowerBar:IsShown())
            PlayerFrame_HideVehicleTexture()
            T.ok(setup and not PlayerFrameVehicleTexture:IsShown())
        end)
    else
        playerTest("prestige, faction and alternate power",function(player,c)
            T.ok(PlayerFrame_ShowPrestigeWithAtlas("badge","Horde",{badgeFileDataID=321})==c.PrestigePortrait)
            T.ok(c.PrestigeBadge:IsShown() and not c.PVPIcon:IsShown())
            T.eq(c.PrestigeBadge:GetTexture(),321)
            T.ok(PlayerFrame_ShowPvPIcon("FFA")==c.PVPIcon)
            T.eq(c.PVPIcon:GetAtlas(),"UI-HUD-UnitFrame-Player-PVP-FFAIcon")
            T.ok(not c.PrestigePortrait:IsShown())
            PlayerPVPTimerText.timeLeft=20
            PlayerFrame_HidePvPFrames()
            T.ok(not c.PVPIcon:IsShown() and not PlayerPVPTimerText:IsShown())
            T.eq(PlayerPVPTimerText.timeLeft,nil)
            local count,bar=0,{}
            UnitHasVehiclePlayerFrameUI=function() return false end
            PlayerFrame_ToPlayerArt=function(f) T.ok(f==player) count=count+1 end
            H.stub(env,"PlayerFrame_ToPlayerArt",PlayerFrame_ToPlayerArt)
            PlayerFrame_OnAlternatePowerBarEnabled(bar)
            PlayerFrame_OnAlternatePowerBarDisabled({})
            T.ok(PlayerFrame_GetAlternatePowerBar()==bar)
            PlayerFrame_OnAlternatePowerBarDisabled(bar)
            T.eq(PlayerFrame_GetAlternatePowerBar(),nil)
            T.eq(count,2)
        end)
    end
    local function audioTest(name,fn)
        test("combat audio gaps: "..client.." "..name,function()
            T.finally(H.snapshot())
            local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,
                level8=true,level9=true,uiSource=H.uiSourceDir(client),clock={start=1}})
            st.onUIFailure=function(path) error(path) end
            fn(CombatAudioAlertUtil,CombatAudioAlertManager,st)
        end)
    end
    audioTest("menu order, zero-based settings and changing format choices",function(u,m)
        local count=0
        for i,row in u.EnumeratePartyHealthPercentInfo() do
            T.eq(row,u.GetPartyHealthPercentInfo(i-1))
            count=i
        end
        T.eq(count,11)
        T.eq(u.GetPercentInfo(3).str,EVERY_X_PERCENT:format(30))
        T.eq(u.GetPartyHealthPercentInfo(1).percentVal,100)
        T.eq(u.GetPartyHealthPercentInfo(11),nil)
        T.eq(u.GetSayCastInfo(2).str,CAA_SAY_CASTS_END_OF_CAST)
        T.eq(u.GetSayIfTargetedInfo(1).str,CAA_SAY_IF_TARGETED_FORMAT_AGGRO)
        SetCVar("CAASayYourDebuffsFormat",1)
        T.eq(u.GetPlayerDebuffFormattedString("Slow"),CAA_SAY_YOUR_DEBUFFS_FORMAT_NO_SPELLNAME)
        local kind=Enum.CombatAudioAlertType
        local who=Enum.CombatAudioAlertUnit
        T.eq(u.ConvertToAlertUnitEnum("target"),who.Target)
        T.eq(u.ConvertToAlertUnitEnum(who.Player),who.Player)
        T.ok(C_CombatAudioAlert.SetFormatSetting(who.Player,kind.Health,5))
        T.eq(m:GetUnitHealthThreshold("player"),0)
        SetCVar("CAAPlayerHealthPercent",3)
        T.eq(m:GetUnitHealthThreshold("player"),30)
        T.eq(u.GetUnitFormattedString("player",kind.Health,nil,49),CAA_SAY_HEALTH_FORMAT_NUM_ONLY:format(4))
        T.ok(C_CombatAudioAlert.SetFormatSetting(who.Target,kind.Cast,6))
        local cast=m:GetUnitCastTextInfo("target","Bolt")
        T.eq(cast.text,CAA_SAY_CASTS_FORMAT_SPELLNAME_ONLY:format("Bolt"))
        T.eq(cast.throttleType,Enum.CombatAudioAlertThrottle.TargetCast)
        T.eq(cast.categoryType,Enum.CombatAudioAlertCategory.TargetCast)
    end)
    audioTest("threshold direction, cast duration and current health",function(u,m,st)
        st.character.set({player={health=1,maxHealth=3}})
        T.eq(m:GetUnitHealthPercent("player"),34)
        T.eq(m:GetPercentageBand(69,30),70)
        T.eq(m:GetPercentageBand(0,0),0)
        T.eq(m:GetAnnouncePercentage(69,70,100,30),70)
        T.eq(m:GetAnnouncePercentage(71,100,70,30),70)
        T.eq(m:GetAnnouncePercentage(100,100,70,30),100)
        T.eq(m:GetAnnouncePercentage(79,100,100,30),nil)
        T.eq(m:GetAnnouncePercentage(31,40,nil,30),31)
        SetCVar("CAATargetCastMinTime",2)
        T.eq(m:CheckUnitCastTime("target",1999),false)
        T.eq(m:CheckUnitCastTime("target",2000),true)
        T.eq(m:CheckUnitCastTime("target",0),nil)
        SetCVar("CAATargetCastMode",2)
        T.eq(m:IsCastModeSet("target",2),true)
        SetCVar("CAASayCombatEnd",1)
        T.eq(m:IsSayCombatEndEnabled(),true)
        SetCVar("CAASayCombatEnd",0)
        T.eq(m:IsSayCombatEndEnabled(),false)
    end)
    audioTest("resource tokens and specializations use independent settings",function(u,m)
        local power,token=UnitPowerType("player")
        local other=token=="MANA" and "RAGE" or "MANA"
        local s=Enum.CombatAudioAlertSpecSetting
        T.eq(u.IsPlayerResource1(token),true)
        T.eq(u.IsPlayerResource1(power),true)
        T.eq(u.ConvertToResourceSettingEnum(other,true),s.Resource2Percent)
        T.eq(u.GetResourceCategoryType(other),Enum.CombatAudioAlertCategory.PlayerResource2)
        T.ok(C_CombatAudioAlert.SetSpecSetting(s.Resource2Percent,4))
        T.eq(m:GetPlayerPowerThreshold(other),40)
        T.eq(m:IsSayPlayerResource2Enabled(),true)
        T.ok(C_CombatAudioAlert.SetSpecSetting(s.Resource1Format,5))
        local info=m:GetPlayerResourceTextInfo(token,37)
        T.eq(info.text,CAA_SAY_RESOURCE_FORMAT_NUM_ONLY:format(3))
        T.eq(info.throttleType,Enum.CombatAudioAlertThrottle.PlayerResource1)
        T.eq(u.GetPlayerResourceFormatInfo(power),u.GetPlayerResourceFormatInfoFromCVarVal(5))
    end)
    audioTest("party cadence retains elapsed time and stops on recovery",function(u,m)
        SetCVar("CAAPartyHealthPercent",3)
        SetCVar("CAAPartyHealthFrequency",0)
        T.eq(m:GetSayPartyHealthPercent(),80)
        T.eq(m:GetPartyUnitIndex("party4"),5)
        T.eq(m:IsPartyUnit("party5"),false)
        local hp=50
        m.GetUnitHealthPercent=function() return hp end
        m.ShouldConsiderUnitDead=function() return false end
        m:ProcessPartyUnitHealthChange("party1")
        local row=m.partyHealthInfo.unitInfo.party1
        T.eq(row.updateAfter,3)
        m:OnUpdate(.5)
        hp=25
        m:ProcessPartyUnitHealthChange("party1")
        T.eq(m.partyHealthInfo.unitCount,1)
        T.eq(row.updateAfter,1.5)
        T.eq(row.partyIndex,2)
        hp=80
        m:ProcessPartyUnitHealthChange("party1")
        T.eq(m.partyHealthInfo.unitCount,0)
        T.eq(m:GetScript("OnUpdate"),nil)
        T.eq(m.lastUnitHealthPercent.party1,80)
    end)
    if client=="forever" then
        audioTest("pulse tiers, replacement and sample cleanup",function(u,m,st)
            if H.uiSourceDir(client) then
                T.eq(st.installedFrom["CombatAudioAlertUtil.GetPulseHealthSoundKit"],"blizzard-ui")
                T.eq(st.installedFrom["CombatAudioAlertUtil.SetPulseHealthSoundKit"],"blizzard-ui")
            end
            SetCVar("CAAPulsePlayerHealthPercent",1)
            T.eq(m:GetPulsePlayerHealthPercent(),90)
            T.eq(u.GetPulseHealthSoundKit(91),nil)
            T.eq(u.GetPulseHealthSoundKit(42),359348)
            T.eq(u.GetPulseHealthSoundKit(40),359349)
            T.eq(m:CAAValueToCooldownViewerSound(106),6)
            T.eq(u.GetWhenTargetDiesInfo(1).str,CAA_WHEN_TARGET_DIES_VOICE_TARGET_DEAD)
            local _,rows=u.EnumeratetWhenTargetDiesInfo()
            T.eq(rows[1],u.GetWhenTargetDiesInfo(0))
            local refresh=0
            m.UpdateHealthPulse=function() refresh=refresh+1 end
            H.stub(CombatAudioAlertPulseSoundData,50,92)
            T.eq(u.GetPulseHealthSoundKit(41),92)
            u.SetPulseHealthSoundKit(50,91)
            T.eq(CombatAudioAlertPulseSoundData[50],91)
            T.eq(u.GetPulseHealthSoundKit(41),91)
            T.eq(refresh,1)
            m:StartHealthPulseSampleTimer()
            st.advance(2)
            m:StartHealthPulseSampleTimer()
            st.advance(1.5)
            T.ok(m.healthPulseSampleTimer)
            st.advance(1.5)
            T.eq(m.healthPulseSampleTimer,nil)
        end)
    end
end

for _,client in ipairs({"era","forever"}) do
    local function areaTest(name,fn)
        test("area map gaps: "..client.." "..name,function()
            T.finally(H.snapshot())
            local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,
                level8=true,level9=true,uiSource=H.uiSourceDir(client),clock={start=100}})
            st.onUIFailure=function(path) error(path) end
            local layer={pois={{areaPoiID=8,name="Pass",timerSeconds=3720,hideTimerInTooltip=true},
                {areaPoiID=9,name="Gate",isTimed=true},{areaPoiID=10,name="Road"}},
                banners={{areaPoiID=8,name="Pass",atlasName="Unknown"}}}
            st.character.set({location={maps={[4]=layer}}})
            fn(st)
        end)
    end
    areaTest("timer units, static flags and missing server readings",function(st)
        local a=C_AreaPoiInfo
        local left=client=="era" and a.GetAreaPOITimeLeft or a.GetAreaPOISecondsLeft
        T.eq(left(8),client=="era" and 62 or 3720)
        T.eq(a.IsAreaPOITimed(9),true)
        T.eq(left(9),nil)
        T.eq(a.IsAreaPOITimed(10),false)
        T.eq(left(123),nil)
        T.eq(select("#",a.IsAreaPOITimed(8)),client=="era" and 1 or 2)
        if client=="forever" then T.eq(select(2,a.IsAreaPOITimed(8)),true) end
        st.advance(60)
        T.eq(left(8),client=="era" and 61 or 3660)
        T.raises(function() st.character.set({location={maps={[1]={pois={{areaPoiID=2,timerSeconds=-1}}}}}}) end,"timerSeconds")
        T.eq(left(8),client=="era" and 61 or 3660)
    end)
    areaTest("provider removes stale pins and tracks the active map",function()
        local index,events,pins=4,{},{}
        local map={GetMapID=function() return index end}
        function map:RemoveAllPinsByTemplate(name) T.eq(name,"AreaPOIPinTemplate");pins={} end
        function map:AcquirePin(name,info) T.eq(name,"AreaPOIPinTemplate");pins[#pins+1]=info end
        local p=CreateFromMixins(AreaPOIDataProviderMixin)
        function p:GetMap() return map end
        function p:RegisterEvent(k) events[k]=true end
        function p:UnregisterEvent(k) events[k]=nil end
        p:OnShow()
        T.eq(events.AREA_POIS_UPDATED,true)
        p:OnEvent("AREA_POIS_UPDATED")
        T.eq(#pins,3)
        T.eq(pins[1].dataProvider,p)
        T.eq(pins[1].areaPoiID,8)
        index=5
        p:OnEvent("OTHER")
        T.eq(#pins,3)
        p:OnEvent("AREA_POIS_UPDATED")
        T.eq(#pins,0)
        if client=="forever" then
            index=4
            p:SetBounty(41,3,2)
            T.same({p:GetBountyInfo()},{41,3,2})
            T.eq(#pins,3)
        end
        p:OnHide()
        T.eq(events.AREA_POIS_UPDATED,nil)
    end)
    areaTest("banner clears first and observes client-specific timer updates",function(st)
        local calls={}
        local map={GetMapID=function() return 4 end,TriggerEvent=function(_,...) calls[#calls+1]={...} end}
        local p=CreateFromMixins(BannerDataProvider)
        function p:GetMap() return map end
        p:RefreshAllData()
        T.eq(calls[1][1],"ClearAreaLabel")
        local row=calls[2]
        T.eq(row[1],"SetAreaLabel")
        T.eq(row[3],"Pass")
        T.eq(row[7].atlas,"Unknown")
        if client=="era" then T.eq(row[4],INVASION_TIME_FORMAT:format(1,2))
        else
            T.eq(row[4](),SecondsToTime(3720,true))
            st.advance(3700)
            T.eq(row[4](),SecondsToTime(60,true))
            st.advance(20)
            T.eq(row[4](),"")
        end
    end)
    if client=="forever" then
        areaTest("independent quest, task and area cache invalidation",function(st)
            st.character.set({quests={{id=42,title="Scout",mapID=4,x=.4,y=.7,isMapIndicatorQuest=true}}})
            local ids=GetAreaPOIsForPlayerByMapIDCached(4)
            local quests=GetQuestsOnMapCached(4)
            local tasks=GetTasksOnMapCached(4)
            T.eq(tasks[1],quests[1])
            T.eq(tasks[1].isCombatAllyQuest,false)
            T.eq(GetTasksOnMapCached(4),tasks)
            T.eq(GetQuestsOnMapCached(4),quests)
            ClearCachedQuestsForPlayer()
            T.eq(GetTasksOnMapCached(4)==tasks,false)
            T.eq(GetAreaPOIsForPlayerByMapIDCached(4),ids)
            local fresh=GetQuestsOnMapCached(4)
            ClearCachedAreaPOIsForPlayer()
            T.eq(GetQuestsOnMapCached(4),fresh)
            T.eq(GetAreaPOIsForPlayerByMapIDCached(4)==ids,false)
            local before=GetAreaPOIsForPlayerByMapIDCached(4)
            ClearCachedActivitiesForPlayer()
            T.eq(GetAreaPOIsForPlayerByMapIDCached(4)==before,false)
            T.eq(GetQuestsOnMapCached(4)==fresh,false)
            st.character.set({location={maps={}}})
            T.eq(#GetAreaPOIsForPlayerByMapIDCached(4),0)
            st.character.set({quests={}})
            T.eq(#GetQuestsOnMapCached(4),0)
            T.eq(#GetTasksOnMapCached(4),0)
        end)
        areaTest("hidden timers, explicit time and custom tooltip lines",function()
            local region=CreateFrame("Frame")
            function region:HasDisplayName() return false end
            local function show(info,custom) return AreaPoiUtil.TryShowTooltip(region,"ANCHOR_RIGHT",info,custom) end
            T.eq(show({areaPoiID=8}),false)
            T.eq(show({areaPoiID=8,secondsLeft=12,forceHideTimer=true}),false)
            local tip
            T.eq(show({areaPoiID=8,description="Gate",secondsLeft=12},function(t) tip=t end),true)
            T.eq(tip:GetOwner(),region)
            T.eq(tip:IsShown(),true)
            T.eq(tip:NumLines(),2)
        end)
    end
end

test("layout callbacks: deliver independent saved and active layout snapshots", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local f, seen = CreateFrame("Frame"), {}
            f:RegisterEvent("EDIT_MODE_LAYOUTS_UPDATED")
            f:SetScript("OnEvent", function(_, _, info, reconcile)
                seen[#seen + 1] = J(info.activeLayout, info.layouts[1].layoutName, reconcile)
                info.layouts[1].layoutName = "Changed"
            end)
            C_EditMode.SaveLayouts({ activeLayout = 1, layouts = { { layoutName = "Local" } } })
            C_EditMode.SetActiveLayout(3)
            ctx.advance(0)
            return table.concat(seen, ",")
        end, client), "returned [1|Local|false,3|Local|false]")
    end
end)

test("layout reload gaps: account sets and settings transfer, selected character layout stays local",function()
    for _,client in ipairs({ERA,FOREVER}) do
        T.eq(ok(9,function(ctx)
            ctx.state({editMode={active=1,layouts={{layoutName="Initial"}}}})
            C_EditMode.SaveLayouts({activeLayout=2,layouts={{layoutName="Initial"},{layoutName="Local",layoutType=Enum.EditModeLayoutType.Character}}})
            C_EditMode.SetAccountSetting(5,11)
            SavedSet_Set({4,5})
            local old=GlobalBlizzardSavedSets
            ctx.reload()
            local set=SavedSetsUtil.RegisteredSavedSets.SeenShopCatalogProductIDs
            old[set][4]=nil
            local current=C_EditMode.GetLayouts()
            local before=J(current.activeLayout,current.layouts[2] and current.layouts[2].layoutName,SavedSet_Check(4))
            SavedSet_Set(6)
            ctx.reload({character={name="Other",realm="Realm"}})
            local settings=C_EditMode.GetAccountSettings()
            return J(before,SavedSet_Check({4,5,6}),settings[1] and settings[1].value,C_EditMode.GetLayouts().activeLayout)
        end,client),"returned [2|Local|true|true|11|1]")
        T.eq(ok(9,function() return J(SavedSet_HasAny(),#C_EditMode.GetAccountSettings()) end,client),"returned [false|0]")
    end
end)

test("layout reload gaps: shared layouts follow switches and local selection follows its character",function()
    for _,client in ipairs({ERA,FOREVER}) do
        T.eq(ok(9,function(ctx)
            local types=Enum.EditModeLayoutType
            local base={layoutType=types.Preset,layoutName="Base"}
            ctx.state({editMode={active=1,layouts={base}}})
            C_EditMode.SaveLayouts({activeLayout=3,layouts={base,{layoutType=types.Account,layoutName="Shared"},
                {layoutType=types.Character,layoutName="Local"}}})
            ctx.reload({character={name="Other",realm="Realm"}})
            local info=C_EditMode.GetLayouts()
            local first=J(#info.layouts,info.layouts[2] and info.layouts[2].layoutName,info.activeLayout)
            info.layouts[2]={layoutType=types.Account,layoutName="Changed"}
            info.layouts[3]={layoutType=types.Account,layoutName="More"}
            C_EditMode.SaveLayouts(info)
            ctx.reload({character={name="Tester",realm="Realm"}})
            local restored=C_EditMode.GetLayouts()
            return J(first,restored.layouts[2] and restored.layouts[2].layoutName,restored.activeLayout,
                restored.layouts[4] and restored.layouts[4].layoutName)
        end,client),"returned [2|Shared|1|Changed|4|Local]")
    end
end)

test("layout reload gaps: map countdown continues across a same-character reload",function()
    for _,client in ipairs({ERA,FOREVER}) do
        T.eq(ok(9,function(ctx)
            ctx.character({location={maps={[4]={pois={{areaPoiID=8,timerSeconds=180}}}}}})
            ctx.advance(60)
            ctx.reload()
            local read=C_AreaPoiInfo.GetAreaPOISecondsLeft or C_AreaPoiInfo.GetAreaPOITimeLeft
            return J(read(8))
        end,client),client==ERA and "returned [2]" or "returned [120]")
    end
end)

test("global callback delivery: nil owner, unit filter and removal by container identity", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local calls = {}
            local function record(owner, ...)
                calls[#calls+1] = J(owner, select("#", ...), ...)
            end
            local keep = C_FunctionContainers.CreateCallback(record)
            local drop = C_FunctionContainers.CreateCallback(function() calls[#calls+1] = "removed" end)
            RegisterEventCallback("BAG_UPDATE", keep)
            RegisterEventCallback("BAG_UPDATE", drop)
            UnregisterEventCallback("BAG_UPDATE", drop)
            ctx.fire("BAG_UPDATE", 2)
            UnregisterEventCallback("BAG_UPDATE", keep)
            ctx.fire("BAG_UPDATE", 3)
            RegisterUnitEventCallback("UNIT_POWER_UPDATE", keep, "player")
            RegisterUnitEventCallback("UNIT_POWER_UPDATE", drop, "player")
            UnregisterUnitEventCallback("UNIT_POWER_UPDATE", drop, "player")
            ctx.fire("UNIT_POWER_UPDATE", "target", "MANA")
            ctx.fire("UNIT_POWER_UPDATE", "player", "MANA")
            UnregisterUnitEventCallback("UNIT_POWER_UPDATE", keep, "player")
            ctx.fire("UNIT_POWER_UPDATE", "player", "RAGE")
            return table.concat(calls, ",")
        end, client), "returned [nil|1|2,nil|2|player|MANA]")
    end
end)

test("game events: listener replacement and removal isolate addon frames", function()
    T.eq(ok(9, function(ctx)
        local n, saved, args = 0
        local f = CreateFrame("Frame")
        f:RegisterEvent("BAG_UPDATE")
        f:SetScript("OnEvent", function() n = n + 1 end)
        local valid, why = pcall(GameEvent.RegisterInternalEvent, "NOT_A_GAME_EVENT", function() end)
        GameEvent.RegisterInternalEvents({ BAG_UPDATE = function() error("replaced") end })
        GameEvent.RegisterInternalEvent("BAG_UPDATE", function(frame, event, ...)
            saved, args = frame, J(event, select("#", ...), ...)
            GameEvent.UnregisterInternalEvent(event)
        end)
        ctx.fire("BAG_UPDATE", 1)
        ctx.fire("BAG_UPDATE", 3)
        return J(valid, tostring(why):find("unknown event") ~= nil, n, saved ~= f, saved:IsEventRegistered("BAG_UPDATE"), args)
    end, FOREVER), "returned [false|true|2|true|false|BAG_UPDATE|1|1]")
end)

test("game events: explicit startup routes login, one settings callback and GM whispers", function()
    T.eq(ok(9, function(ctx)
        local log = {}
        local function record(_, event) log[#log+1] = event end
        GameEvent.InitEvents()
        GameEvent.RegisterHardcoreEvents()
        GameEvent.HandlePlayerLogin, GameEvent.HandlePlayerEnteringWorld = record, record
        GameEvent.HandleSettingsLoaded, GameEvent.HandleGMChatWhisper = record, record
        local npe = 0
        GameEvent.CheckNPETutorial = function() npe = npe + 1 end
        ctx.fire("PLAYER_LOGIN")
        ctx.fire("PLAYER_ENTERING_WORLD", true, false)
        ctx.fire("SETTINGS_LOADED")
        ctx.fire("SETTINGS_LOADED")
        local payload = { "ignored" }
        ctx.fire("CHAT_MSG_WHISPER", unpack(payload, 1, 18))
        payload[6] = "GM"
        ctx.fire("CHAT_MSG_WHISPER", unpack(payload, 1, 18))
        return J(npe, unpack(log))
    end, FOREVER), "returned [1|PLAYER_LOGIN|PLAYER_ENTERING_WORLD|SETTINGS_LOADED|SETTINGS_LOADED|CHAT_MSG_WHISPER]")
end)

test("game events: shared routes absent from the API docs deliver without guessing a payload", function()
    T.eq(ok(9, function(ctx)
        local log = {}
        local function record(_, event) log[#log+1] = event end
        GameEvent.InitEvents()
        GameEvent.HandleBillingNagDialog = record
        GameEvent.HandleIgrBillingNagDialog = record
        GameEvent.HandleExperimentalCVarConfirmationNeeded = record
        GameEvent.HandleTrialCapReached = record
        for _, event in ipairs({"BILLING_NAG_DIALOG", "IGR_BILLING_NAG_DIALOG",
                               "EXPERIMENTAL_CVAR_CONFIRMATION_NEEDED", "TRIAL_CAP_REACHED_LEVEL"}) do
            ctx.fire(event)
        end
        return table.concat(log, ",")
    end, FOREVER), "returned [BILLING_NAG_DIALOG,IGR_BILLING_NAG_DIALOG,EXPERIMENTAL_CVAR_CONFIRMATION_NEEDED,TRIAL_CAP_REACHED_LEVEL]")
end)

for _, toc in ipairs({ERA,FOREVER}) do
    test("event dialogs: "..toc.." prompt snapshots detach and responses consume only the chosen spell", function()
        T.eq(ok(9,function(ctx)
            local kind = Enum.ConfirmationPromptUIType
            ctx.character({player={spellConfirmations={
                {spellID=11,confirmType=kind.StaticText,text="First",duration=9},
                {spellID=12,confirmType=kind.SimpleWarning,text="Second"},
                {spellID=13,confirmType=kind.StaticText,text="Expired",duration=1}}}})
            local old = GetSpellConfirmationPromptsInfo()
            old[1].text = "changed"
            ctx.advance(2)
            local active = GetSpellConfirmationPromptsInfo()
            DeclineSpellConfirmationPrompt(12)
            DeclineSpellConfirmationPrompt(12)
            AcceptSpellConfirmationPrompt(99)
            local count = #GetSpellConfirmationPromptsInfo()
            AcceptSpellConfirmationPrompt(11)
            return J(#active,active[1].text,active[1].duration,active[2].spellID,count,#GetSpellConfirmationPromptsInfo())
        end,toc), "returned [2|First|7|12|1|0]")
    end)
    test("event dialogs: "..toc.." summon timer, eligibility and acceptance stay in sync", function()
        T.eq(ok(9,function(ctx)
            ctx.character({player={summon={timeLeft=65,summoner="Guide",areaName="Hall",canTeleport=true}}})
            local d = StaticPopup_Show("CONFIRM_SUMMON")
            local before = J(d.timeleft,d:GetButton2():IsEnabled())
            ctx.advance(1)
            local ready = J(d:GetText():find("Guide",1,true)~=nil,d:GetText():find("Hall",1,true)~=nil,
                d:GetButton1():IsEnabled(),d:GetButton2():IsEnabled())
            d:GetButton1():Click()
            return J(before,ready,C_SummonInfo.GetSummonConfirmTimeLeft(),C_IncomingSummon.IncomingSummonStatus("player")==Enum.SummonStatus.Accepted)
        end,toc), "returned [65|false|true|true|true|true|0|true]")
    end)
    test("event dialogs: "..toc.." spell text is literal and warning clicks acknowledge the spell", function()
        T.eq(ok(9,function(ctx)
            ctx.character({player={spellConfirmations={{spellID=19,confirmType=Enum.ConfirmationPromptUIType.SimpleWarning,text="25% bonus"}}}})
            local d = StaticPopup_Show("SPELL_CONFIRMATION_WARNING","25% bonus",nil,19)
            local text = d:GetText()
            d:GetButton1():Click()
            return J(text,#GetSpellConfirmationPromptsInfo())
        end,toc), "returned [25% bonus|0]")
    end)
end
test("event dialogs: Forever restores a prompt at login and dismisses it through the dialog", function()
    T.eq(ok(9,function(ctx)
        ctx.character({player={spellConfirmations={{spellID=41,confirmType=Enum.ConfirmationPromptUIType.StaticText,text="Enter?",duration=12}}}})
        GameEvent.InitEvents()
        ctx.fire("PLAYER_ENTERING_WORLD",true,false)
        local d=StaticPopup_FindVisible("SPELL_CONFIRMATION_PROMPT")
        local shown = J(d:GetText(),d.timeleft,d.data)
        ctx.advance(1)
        local timer = d:GetText():find(TIME_REMAINING,1,true)~=nil
        d:GetButton2():Click()
        return J(shown,timer,#GetSpellConfirmationPromptsInfo(),not StaticPopup_Visible("SPELL_CONFIRMATION_PROMPT"))
    end,FOREVER),"returned [Enter?|12|41|true|0|true]")
end)
test("event dialogs: Forever summon variants, teleport restrictions and cancellation", function()
    T.eq(ok(9,function(ctx)
        GameEvent.InitEvents()
        ctx.character({player={summon={timeLeft=30,reason=Enum.SummonReason.Scenario,canTeleport=false}}})
        local d=StaticPopup_FindVisible("CONFIRM_SUMMON_SCENARIO")
        ctx.advance(.1)
        local blocked=not d:GetButton1():IsEnabled()
        d:GetButton2():Click()
        local declined=C_IncomingSummon.IncomingSummonStatus("player")==Enum.SummonStatus.Declined
        ShowSummonConfirmationDialog(Enum.SummonReason.Scenario,true)
        local which=IsSummonConfirmationDialogVisible()==StaticPopup_Visible("CONFIRM_SUMMON_STARTING_AREA")
        ctx.fire("CANCEL_SUMMON")
        return J(blocked,declined,which,not IsSummonConfirmationDialogVisible())
    end,FOREVER),"returned [true|true|true|true]")
end)
test("event dialogs: Forever loot roll waits for acceptance and preserves choice", function()
    T.eq(ok(9,function(ctx)
        ctx.character({lootRolls={{item={id=2592,name="Cloth",quality=2},timeLeft=99,confirmReason="bind"}}})
        GameEvent.InitEvents()
        RollOnLoot(1,2)
        local d = StaticPopup_FindVisible("CONFIRM_LOOT_ROLL")
        local before=J(d.data,d.data2,d:GetText():find("Cloth",1,true)~=nil,#GetActiveLootRollIDs())
        d:GetButton1():Click()
        return J(before,#GetActiveLootRollIDs())
    end,FOREVER),"returned [1|2|true|1|0]")
end)
test("event dialogs: incomplete and duplicate prompt fixtures fail validation",function()
    charError({player={spellConfirmations={{spellID=12}}}}, "spellConfirmations")
    local row={spellID=1,text="prompt",confirmType=0}
    charError({player={spellConfirmations={[2]=row}}},"dense list")
    charError({player={spellConfirmations={row,row}}},"spellConfirmations")
    charError({player={summon={timeLeft=5,canTeleport=1}}},"canTeleport")
end)

test("game events: startup and resize reach real frame callbacks and preserve nested gaps", function()
    local source, requested = H.uiSourceDir("forever")
    local result, run = ok(9, function(ctx)
        GameEvent.InitEvents()
        ctx.fire("VARIABLES_LOADED")
        ctx.fire("PLAYER_LOGIN")
        ctx.fire("SETTINGS_LOADED")
        local frame = CreateFrame("Frame","EventScalePanel",UIParent)
        frame:Hide()
        frame:SetSize(GetScreenWidth()*2-20,100)
        RegisterUIPanel(frame,{area="left"})
        ShowUIPanel(frame)
        ctx.fire("UI_SCALE_CHANGED")
        local load = LoadAddOnWithErrorHandling
        if source then LoadAddOnWithErrorHandling = function(name) requested = name; return false end end
        GameEvent.HandleGMChatWhisper(nil, "CHAT_MSG_WHISPER", "fixture message", "fixture sender")
        if source then LoadAddOnWithErrorHandling = load end
        local scale = frame:GetScale()
        ctx.fire("PLAYER_ENTERING_WORLD", true, false)
        return J(scale, frame:IsShown(), GetUIPanel("left")==nil, not StaticPopup_Visible("RESURRECT_NO_TIMER"))
    end, FOREVER)
    T.eq(result, "returned [0.5|false|true|true]")
    local empty = {}
    for _, row in ipairs(run.emptyCalls or {}) do empty[row.name]=row end
    T.eq(empty["GameEvent.HandlePlayerEnteringWorld"], nil)
    T.eq(empty["GameEvent.HandleUiScaleChanged"], nil)
    T.eq(empty.GetSpellConfirmationPromptsInfo, nil, "the pending prompt list is modeled")
    if source then
        T.eq(requested, "Blizzard_GMChatUI")
        T.eq(empty.GMChatFrame_OnWhisperFromGM, nil)
    else
        T.ok(empty.GMChatFrame_OnWhisperFromGM, "missing whisper destination remains visible")
        T.eq(empty.GMChatFrame_OnWhisperFromGM.args, nil, "internal event calls omit payloads")
    end
end)

test("game events: dispatched camp cancellation and quest item confirmation", function()
    T.eq(ok(9, function(ctx)
        GameEvent.InitEvents()
        ctx.fire("PLAYER_CAMPING")
        local camp = StaticPopup_FindVisible("CAMP")
        ctx.fire("LOGOUT_CANCEL")
        ctx.fire("DELETE_ITEM_CONFIRM", "Relic", Enum.ItemQuality.Rare, nil, 1, "item-7")
        local d = StaticPopup_FindVisible("DELETE_GOOD_QUEST_ITEM")
        return J(camp ~= nil, StaticPopup_FindVisible("CAMP") == nil, d and d.data.itemGUID)
    end, FOREVER), "returned [true|true|item-7]")
end)

test("game events: dropping a bag item into the world requests deletion", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            if GameEvent then GameEvent.RegisterCamelotEvents() end
            local event
            local watcher = CreateFrame("Frame")
            watcher:RegisterEvent("DELETE_ITEM_CONFIRM")
            watcher:SetScript("OnEvent", function(_, _, ...) event = { n = select("#", ...), ... } end)
            local loc = ItemLocation:CreateFromBagAndSlot(0, 1)
            local quality, bonding = Enum.ItemQuality.Rare, Enum.ItemBind.OnAcquire
            ctx.character({ bags = { [0] = { slots = {
                { id = 2589, name = "Relic", quality = quality, bindType = bonding, questWarn = 1 },
                { id = 2589, count = 3 },
            } } } })
            local guid = C_Item.GetItemGUID(loc)
            local key = GameEvent and "DELETE_GOOD_QUEST_ITEM" or "DELETE_GOOD_ITEM"
            ctx.click("WorldFrame")
            assert(event == nil, "empty world click requested deletion")
            C_Container.PickupContainerItem(0, 1)
            ctx.click("WorldFrame", "RightButton")
            assert(event == nil, "right click requested deletion")
            ctx.click("WorldFrame")
            assert(event and event.n == (GameEvent and 5 or 4), "missing deletion event or wrong payload size")
            assert(event[1] == "Relic" and event[2] == quality and event[3] == bonding and event[4] == 1)
            assert(not GameEvent or event[5] == guid)
            local dialog = assert(StaticPopup_FindVisible(key), "missing deletion popup")
            assert(C_Item.GetItemGUID(loc) == guid and CursorHasItem())
            ctx.click(dialog:GetButton2())
            assert(C_Item.GetItemGUID(loc) == guid and not CursorHasItem(), "cancel changed the item")
            C_Container.PickupContainerItem(0, 1)
            ctx.click("WorldFrame")
            dialog = assert(StaticPopup_FindVisible(key))
            assert(not dialog:GetButton1():IsEnabled())
            dialog:GetEditBox():SetText(DELETE_ITEM_CONFIRM_STRING)
            ctx.click(dialog:GetButton1())
            ctx.advance(0)
            assert(not C_Item.GetItemGUID(loc) and not CursorHasItem(), "accept did not delete the item")
            C_Container.SplitContainerItem(0, 2, 1)
            ctx.click("WorldFrame")
            dialog = assert(StaticPopup_FindVisible("DELETE_ITEM"), "missing split stack popup")
            assert(event[5] == nil, "split deletion used the whole stack's GUID")
            ctx.click(dialog:GetButton1())
            ctx.advance(0)
            assert(C_Container.GetContainerItemInfo(0, 2).stackCount == 2, "accept deleted the whole stack")
            return true
        end, client), "returned [true]")
    end
end)

-- === feat/l9-charstate: the character state model (tests/fake_character.lua, ctx.character) ===
test("inventory deletion: GUID requests confirmation without moving or deleting the item", function()
    T.eq(ok(9, function(ctx)
        GameEvent.RegisterCamelotEvents()
        ctx.character({ bags = { [0] = { slots = { { id = 2589, name = "Cloth" }, 6948 } } } })
        local loc = ItemLocation:CreateFromBagAndSlot(0, 1)
        local guid = C_Item.GetItemGUID(loc)
        C_Container.PickupContainerItem(0, 2)
        C_Item.ConfirmDeleteItem(guid)
        local dialog = assert(StaticPopup_FindVisible("DELETE_ITEM"), "missing GUID deletion popup")
        assert(dialog.data.itemGUID == guid and C_Item.GetItemGUID(loc) == guid and CursorHasItem())
        ctx.click(dialog:GetButton1())
        ctx.advance(0)
        assert(not C_Item.GetItemGUID(loc) and CursorHasItem(), "deletion changed the held item")
        C_Item.ConfirmDeleteItem(guid)
        return StaticPopup_FindVisible("DELETE_ITEM") == nil
    end, FOREVER), "returned [true]")
end)

-- Each area: the idle answer, then the answer with a filled state, then the level 8 answer (ctx.character needs level 9).

for _, client in ipairs({ "era", "forever" }) do
    local function menuClient(strict)
        T.finally(H.snapshot())
        local source, env = H.uiSourceDir(client), nil
        local st = H.stubClient({ client = assert(H.clientSurface(client, ".")), widgets = true, gameData = true,
            level8 = true, level9 = true, uiSource = source, inspectUISource = source and function(_, scope) env = scope end })
        if strict then st.onUIFailure = function(path) error("client callback failed: "..path) end end
        -- Stock handlers call their delegates from the UI source scope, which can hold its own.
        local function delegate(name, value)
            H.stub(_G, name, value)
            if env then H.stub(env, name, value) end
        end
        return st, delegate
    end
    if client == "forever" then
        test("game event start: one-shot callbacks preserve payloads and registration order", function()
            local _, delegate = menuClient(true)
            local trace = {}
            local function mark(...) trace[#trace+1] = J(...) end
            local frame = { UnregisterEvent = function(_, event) mark("off", event) end }
            delegate("BehavioralMessagingTray_OnNotification", mark)
            delegate("ArcheologyDigsiteProgressBar_OnSurveyCast", mark)
            delegate("ChallengeModeCompleteBanner_OnChallengeModeCompleted", mark)
            GameEvent.HandleBehavioralNotification(frame, "BEHAVIORAL_NOTIFICATION", 1, nil, 2)
            GameEvent.HandleArchaeologySurveyCast(frame, "ARCHAEOLOGY_SURVEY_CAST", 3)
            GameEvent.HandleChallengeModeCompleted(frame, "CHALLENGE_MODE_COMPLETED", 4)
            T.same(trace, {"off|BEHAVIORAL_NOTIFICATION", "BEHAVIORAL_NOTIFICATION|1|nil|2",
                "ARCHAEOLOGY_SURVEY_CAST|3", "off|ARCHAEOLOGY_SURVEY_CAST",
                "CHALLENGE_MODE_COMPLETED|4", "off|CHALLENGE_MODE_COMPLETED"})
        end)

        test("game event start: packaged UI delegates receive exactly the arguments their handlers select", function()
            -- Configured source can bind private UI delegates. Exercise the packaged boundary directly.
            local handlers = {}
            assert(loadfile("tests/fake_gameevent_start.lua"))(handlers)
            menuClient(true)
            local cases = {
                AdventureMapOpen={"ShowAdventureMapFrameForFollowerType",1}, AlliedRaceOpen={"AlliedRacesFrame_TryShow",1},
                AnimaDiversionOpen={"TryShowAnimaDiversionFrame",4}, ArchaeologyToggle={"ArchaeologyFrame_ToggleUI",0},
                ArtifactEndgameRefund={"ArtifactFrame_OnTraitsRefunded",2}, ArtifactRelicForgeUpdate={"ShowArtifactRelicForgeFrame",0},
                ArtifactUpdate={"ShowArtifactFrame",0}, AuctionHouseClosed={"HideAuctionHouseFrame",0},
                BarberShopOpen={"ShowBarberShopFrame",0}, BarberShopClose={"HideBarberShopFrame",0},
                CancelSummon={"HideSummonConfirmationDialogs",0}, ChallengeModeKeystoneReceptableOpen={"ShowChallengesKeystoneFrame",0},
                ConfirmDisenchantRoll={"ConfirmDisenchantRollDialog_Show",2}, ConfirmLootRoll={"ConfirmLootRollDialog_Show",2},
                ConfirmSummon={"ShowSummonConfirmationDialog",2}, CovenantPreviewOpen={"TryShowCovenantPreviewFrame",4},
                CraftingOrdersHideCustomer={"HideProfessionsCustomerOrdersFrame",0},
            }
            local expected = {[0]="", [1]="first", [2]="first|second", [4]="first|second|nil|fourth"}
            for suffix, spec in pairs(cases) do
                local calls = {}
                H.stub(_G, spec[1], function(...) calls[#calls+1] = J(...) end)
                handlers["Handle"..suffix]({}, "event", "first", "second", nil, "fourth")
                T.same(calls, {expected[spec[2]]}, suffix)
            end
        end)

        test("game event start: missing UI delegate remains visible", function()
            local st = menuClient()
            H.stub(_G, "ShowAdventureMapFrameForFollowerType", nil)
            local failure
            st.onUIFailure = function(path) failure = path end
            local success, why = pcall(GameEvent.HandleAdventureMapOpen, nil, nil, 4)
            if success then T.eq(failure, "GameEvent.HandleAdventureMapOpen")
            else T.ok(tostring(why):find("ShowAdventureMapFrameForFollowerType")) end
        end)

        test("game event start: restricted auction closes, crafting only reports restriction", function()
            local st = menuClient(true)
            local limited, trace = true, {}
            H.stub(_G, "GameLimitedMode_IsActive", function() return limited end)
            H.stub(UIErrorsFrame, "AddExternalErrorMessage", function(_, message) trace[#trace+1] = message end)
            H.stub(C_AuctionHouse, "CloseAuctionHouse", function() trace[#trace+1] = "close" end)
            if st.installedFrom.ShowAuctionHouseFrame == "blizzard-ui" then
                -- Stock handlers resolve their own bootstrap functions. Observe the panel load boundary.
                H.stub(_G, "LoadAddOnWithErrorHandling", function(name)
                    trace[#trace+1] = name
                    return false
                end)
            else
                H.stub(_G, "ShowAuctionHouseFrame", function() trace[#trace+1] = "Blizzard_AuctionHouseUI" end)
                H.stub(_G, "ShowProfessionsCustomerOrdersFrame", function() trace[#trace+1] = "Blizzard_ProfessionsCustomerOrders" end)
            end
            GameEvent.HandleAuctionHouseShow()
            GameEvent.HandleCraftingOrdersShowCustomer()
            limited = false
            GameEvent.HandleAuctionHouseShow()
            GameEvent.HandleCraftingOrdersShowCustomer()
            T.same(trace, {ERR_FEATURE_RESTRICTED_TRIAL, "close", ERR_FEATURE_RESTRICTED_TRIAL, "Blizzard_AuctionHouseUI", "Blizzard_ProfessionsCustomerOrders"})
        end)

        test("game event start: guild handoff takes precedence and sickness time is dialog data", function()
            menuClient(true)
            local leader, level, shown = true, 1, {}
            H.stub(_G, "CheckHardcoreGuildLeadStatus", function() return leader end)
            H.stub(_G, "UnitIsDead", function() return true end)
            H.stub(_G, "ShowHardcoreGuildHandoff", function() shown[#shown+1] = "handoff" end)
            H.stub(_G, "GetReleaseTimeRemaining", function() return -1 end)
            H.stub(_G, "GetDeathStaticPopup", function() return "DEATH" end)
            H.stub(_G, "GetResSicknessDuration", function() return 60 end)
            H.stub(_G, "UnitLevel", function() return level end)
            H.stub(_G, "StaticPopup_Show", function(...) shown[#shown+1] = J(...) end)
            GameEvent.CheckPlayerEnteringWorldDeath()
            leader = false
            GameEvent.CheckPlayerEnteringWorldDeath()
            GameEvent.HandleConfirmXpLoss()
            level = Constants.LevelConstsExposed.MIN_RES_SICKNESS_LEVEL
            GameEvent.HandleConfirmXpLoss()
            T.same(shown, {"handoff", "DEATH", "XP_LOSS_NO_SICKNESS_NO_DURABILITY|60|nil|60", "XP_LOSS|60|nil|60"})
        end)

        test("game event start: enchant selection distinguishes bags and character, casts clean up dialogs", function()
            menuClient(true)
            local frame, character, trace = {}, false, {}
            local function mark(s) trace[#trace+1] = s end
            H.stub(ItemButtonUtil, "ShouldOpenBagsForEnchantSelection", function() return true end)
            H.stub(ItemButtonUtil, "ShouldOpenCharacterFrameForEnchantSelection", function() return character end)
            H.stub(ItemButtonUtil, "OpenAndFilterBags", function(owner) if frame == owner then mark("bags") end end)
            H.stub(ItemButtonUtil, "OpenAndFilterCharacterFrame", function() mark("character") end)
            H.stub(ItemButtonUtil, "ConsumePendingItemSelectionSource", function() mark("consume") end)
            H.stub(ItemButtonUtil, "TriggerEvent", mark)
            H.stub(_G, "StaticPopup_IsAnyDialogShown", function() return true end)
            H.stub(_G, "StaticPopup_Hide", mark)
            H.stub(_G, "SpellCanTargetGarrisonFollower", function() return false end)
            GameEvent.HandleEnchantSpellSelected(frame)
            character = true
            GameEvent.HandleEnchantSpellSelected(frame)
            GameEvent.HandleCurrentSpellCastChanged(frame, nil, false)
            T.same(trace, {"bags", "bags", "character", "consume", "TRADE_REPLACE_ENCHANT",
                "END_BOUND_TRADEABLE", "REPLACE_TRADESKILL_ENCHANT", "CONFIRM_FOLLOWER_UPGRADE",
                "CONFIRM_FOLLOWER_TEMPORARY_ABILITY", ItemButtonUtil.Event.ItemContextChanged})
        end)

        test("game events: variables and login load dependencies in order", function()
            local _, delegate = menuClient(true)
            local trace, cvars = {}, {timeMgrAlarmEnabled="1", showBattlefieldMinimap="0", lastTalkedToGM="X"}
            for k, v in pairs(cvars) do SetCVar(k, v) end
            H.stub(C_ChatInfo, "AreOutgoingAddonChatMessagesRestricted", function() return false end)
            H.stub(_G, "LoadAddOnWithErrorHandling", function(addon) trace[#trace+1] = addon end)
            for _, name in ipairs({"LocalizeFrames", "BattlefieldMap_LoadUI", "CooldownBroadcaster_LoadUI",
                "RestoreGMChatFrameSession", "CheckActiveStoreForFree", "CombatLog_LoadUI"}) do
                local function record(arg) trace[#trace+1] = name..(arg or "") end
                -- In source mode the stock restore runs, and the addon it loads is recorded.
                if name == "RestoreGMChatFrameSession" then H.stub(_G, name, record) else delegate(name, record) end
            end
            H.stub(EventUtil, "TriggerOnVariablesLoaded", function() trace[#trace+1] = "ready" end)
            GameEvent.HandleVariablesLoaded(nil, "VARIABLES_LOADED")
            GameEvent.HandlePlayerLogin(nil, "PLAYER_LOGIN")
            local restore = H.uiSourceDir(client) and "Blizzard_GMChatUI" or "RestoreGMChatFrameSessionX"
            T.same(trace, {"LocalizeFrames","Blizzard_TimeManager","CooldownBroadcaster_LoadUI",restore,
                "CheckActiveStoreForFreeVARIABLES_LOADED","ready","Blizzard_TimeManager","CombatLog_LoadUI"})
        end)

        test("game events: popup arguments, bind replacement and hardcore cleanup", function()
            menuClient(true)
            local active = {}
            H.stub(_G, "StaticPopup_Show", function(d, a, b, data) active[d] = {a, b, data} end)
            H.stub(_G, "StaticPopup_Hide", function(d) active[d] = nil end)
            GameEvent.HandleEquipBindConfirm(nil, nil, 1, "A")
            GameEvent.HandleEquipBindTradeableConfirm(nil, nil, 2, "B")
            T.eq(active.EQUIP_BIND, nil)
            T.same(active.EQUIP_BIND_TRADEABLE[3], {slot=2, itemLocation="B"})
            GameEvent.HandleChannelPasswordRequest(nil, nil, "channel")
            GameEvent.HandleReplaceEnchant(nil, nil, "old", "new")
            GameEvent.HandleGossipEnterCode(nil, nil, 10)
            T.same(active.CHAT_CHANNEL_PASSWORD, {"channel",nil,"channel"})
            T.same(active.REPLACE_ENCHANT, {"old","new"})
            T.eq(active.GOSSIP_ENTER_CODE[3], 10)
            GameEvent.HandleGossipConfirmCancel()
            T.eq(active.GOSSIP_ENTER_CODE, nil)
            H.stub(C_GameRules, "IsHardcoreActive", function() return true end)
            H.stub(_G, "IsGuildLeader", function() return false end)
            GameEvent.HandleCorpseInRange()
            T.ok(active.HARDCORE_RECOVER_CORPSE)
            GameEvent.HandleCorpseOutOfRange()
            T.eq(active.HARDCORE_RECOVER_CORPSE, nil)
        end)
    end
    test("action bar controls: " .. client .. " lookup follows override visibility and its six-button limit", function()
        menuClient(true)
        T.eq(GetActionButtonForID(1), ActionButton1)
        OverrideActionBar:Show()
        T.eq(GetActionButtonForID(1), OverrideActionBarButton1)
        T.eq(GetActionButtonForID(NUM_OVERRIDE_BUTTONS), _G["OverrideActionBarButton"..NUM_OVERRIDE_BUTTONS])
        T.eq(select("#", GetActionButtonForID(NUM_OVERRIDE_BUTTONS+1)), 0)
        OverrideActionBar:Hide()
        T.eq(GetActionButtonForID(7), ActionButton7)
    end)

    test("action bar controls: " .. client .. " only the range dot controls hotkey visibility", function()
        menuClient(true)
        local hotkey = ActionButton1.HotKey
        local function color(c)
            local r, g, b = hotkey:GetVertexColor()
            T.same({r,g,b}, W.widgetColor(c:GetRGB()))
        end
        hotkey:SetText(RANGE_INDICATOR)
        ActionButton_UpdateRangeIndicator(ActionButton1, true, false)
        color(RED_FONT_COLOR)
        ActionButton_UpdateRangeIndicator(ActionButton1, false)
        T.ok(not hotkey:IsShown())
        color(RED_FONT_COLOR)
        ActionButton_UpdateRangeIndicator(ActionButton1, true, true)
        T.ok(hotkey:IsShown())
        color(ACTIONBAR_HOTKEY_FONT_COLOR)
        hotkey:SetText("F2")
        hotkey:Hide()
        ActionButton_UpdateRangeIndicator(ActionButton1, true, false)
        T.ok(not hotkey:IsShown())
        color(RED_FONT_COLOR)
        ActionButton_UpdateRangeIndicator(ActionButton1, false)
        color(ACTIONBAR_HOTKEY_FONT_COLOR)
    end)

    test("action bar controls: " .. client .. " sorted slot ranks replace marks without clearing new actions", function()
        T.eq(ok(9, function(ctx)
            ctx.character({actionbars = {
                [7]={type="spell",id=10}, [2]={type="spell",id=10},
                [3]={type="flyout",id=10}, [4]={type="petaction",id=9},
            }})
            for _, slot in ipairs({2,3,7}) do MarkNewActionHighlight(slot) end
            UpdateOnBarHighlightMarksBySpell(10)
            local spells = J(GetOnBarHighlightMark(7), GetOnBarHighlightMark(2))
            ClearNewActionHighlight(2, true)
            -- Era has the shared UI function but no native flyout finder.
            if not C_ActionBar.FindFlyoutActionButtons then
                C_ActionBar.FindFlyoutActionButtons = function(id) if id == 10 then return {3} end end
            end
            UpdateOnBarHighlightMarksByFlyout(10)
            local flyout = J(GetOnBarHighlightMark(7), GetOnBarHighlightMark(3), GetNewActionHighlightMark(7))
            MarkNewActionHighlight(2)
            ClearNewActionHighlight(7)
            UpdateOnBarHighlightMarksByPetAction(9)
            local pet = J(GetOnBarHighlightMark(4), GetNewActionHighlightMark(2), GetNewActionHighlightMark(3))
            UpdateOnBarHighlightMarksByPetAction(99)
            local absent = GetOnBarHighlightMark(4)
            UpdateOnBarHighlightMarksBySpell(10)
            ClearOnBarHighlightMarks()
            return J(spells, flyout, pet, absent, (GetOnBarHighlightMark(2)))
        end, client == "era" and ERA or FOREVER), "returned [2|1|nil|1|true|1|nil|true|nil|nil]")
    end)

    test("action bar controls: " .. client .. " forced extra action cleanup keeps active bars and other abilities", function()
        menuClient(true)
        local c, bar = ExtraAbilityContainer, ExtraActionBarFrame
        local other = CreateFrame("Frame")
        c:AddFrame(other, ZoneAbilityFramePriority)
        T.eq(other.layoutIndex, 1)
        T.eq(c.dirty, true)
        ExtraActionBar_ForceShowIfNeeded()
        if client == "forever" then
            T.ok(not bar:IsShown())
            c:AddFrame(bar, ExtraActionButtonPriority)
            ExtraActionBar_ForceEmpty()
        end
        T.ok(bar:IsShown() and not bar.button.style:IsShown())
        T.eq(bar.button.icon:GetAlpha(), 0)
        T.eq(other.layoutIndex, 2)
        c:AddFrame(bar, ZoneAbilityFramePriority + 1)
        T.eq(bar.layoutIndex, 2)
        local active = true
        H.stub(C_ActionBar, "HasExtraActionBar", function() return active end)
        ExtraActionBar_CancelForceShow()
        T.ok(bar:IsShown())
        active = false
        ExtraActionBar_CancelForceShow()
        T.ok(not bar:IsShown() and bar.button.style:IsShown())
        T.eq(bar:GetAlpha(), 0)
        T.eq(bar.button.icon:GetAlpha(), 1)
        T.eq(bar.layoutIndex, nil)
        T.eq(other.layoutIndex, 1)
        T.eq(#c.frames, 1)
        c:RemoveFrame(other)
        T.ok(not c:IsShown())
    end)

    test("tracker gaps: " .. client .. " compact mini frame uses half height, name and absorb overlays", function()
        menuClient(true)
        local f = CreateFrame("Button", nil, UIParent, "CompactUnitFrameTemplate")
        f.healthBar:SetStatusBarTexture(111)
        f.TempMaxHealthLoss:SetStatusBarTexture(112)
        EditModeManagerFrame.GetRaidFrameWidth = function() return 110 end
        EditModeManagerFrame.GetRaidFrameHeight = function() return 62 end
        DefaultCompactMiniFrameSetup(f)
        T.eq(f.optionTable, DefaultCompactMiniFrameOptions)
        T.eq(f.powerBarUsedHeight, 0)
        T.same({f:GetSize()}, {110,31})
        T.eq(f.name:GetHeight(), 12)
        T.eq(f.healthBar:GetStatusBarTexture():GetDrawLayer(), "BORDER")
        T.eq(f.totalAbsorb.overlay, f.totalAbsorbOverlay)
        T.eq(f.overHealAbsorbGlow:GetWidth(), 16)
    end)
    if client == "forever" then
        test("tracker gaps: Forever ordered modules, fonts, opacity and pool reuse", function()
            menuClient(true)
            local m, updates = ObjectiveTrackerManager, 0
            local frame = CreateFrame("Frame")
            function frame:OnAdded(alpha) self.alpha=alpha end
            function frame:AddModule(v) self.module=v end
            function frame:HasAnyModules() return self.module ~= nil end
            function frame:RemoveAllModules() self.module=nil end
            function frame:ForEachModule(fn) if self.module then fn(self.module) end end
            function frame:SetBackgroundAlpha(alpha) self.alpha=alpha end
            function frame:Update() updates=updates+1 end
            local module = { MatchesTag=function(_, tag) return tag == "quest" end,
                EnumerateActiveBlocks=function(_, fn) fn("block") end }
            m:AssignModulesOrder({{},module})
            T.eq(module.uiOrder, 2)
            m:SetModuleContainer(module, frame)
            T.eq(m:GetContainerForModule(module), nil)
            m:AddContainer(frame)
            m:SetModuleContainer(module, frame)
            T.ok(m:HasAnyModules())
            local seen
            m:EnumerateActiveBlocksByTag("quest", function(block) seen=block end)
            T.eq(seen, "block")
            m:SetOpacity(65)
            T.eq(frame.alpha, .65)
            m:SetTextSize(11)
            m:SetTextSize(19)
            T.eq(ObjectiveTrackerLineFont:GetFontObject(), "ObjectiveTrackerFont19")
            T.eq(ObjectiveTrackerHeaderFont:GetFontObject(), "ObjectiveTrackerFont21")
            T.eq(updates, 1)
            local row, new = m:AcquireFrame(frame,"QuestObjectiveLineTemplate")
            T.ok(new and row.template == "QuestObjectiveLineTemplate")
            m:ReleaseFrame(row)
            local reused, fresh = m:AcquireFrame(frame,row.template)
            T.ok(reused == row and not fresh)
            m:RemoveAllModules()
            T.eq(m:HasAnyModules(), false)
            T.eq(updates, 2)
        end)
        test("tracker gaps: Forever tracker initializes only after world and variables events", function()
            menuClient(true)
            local m = ObjectiveTrackerManager
            EventRegistry:TriggerEvent("PLAYER_ENTERING_WORLD")
            T.eq(m:HasAnyModules(), false)
            EventRegistry:TriggerEvent("VARIABLES_LOADED")
            T.ok(m:HasAnyModules())
            T.eq(QuestObjectiveTracker:GetParent(), ObjectiveTrackerFrame)
        end)
        test("tracker gaps: Forever manager initializes main tracker and updates POI listeners", function()
            menuClient(true)
            local m = ObjectiveTrackerManager
            m:SetCanAddModules(false)
            m:Init()
            T.eq(m:HasAnyModules(), false)
            m:SetCanAddModules(true)
            m:Init()
            T.eq(m:GetContainerForModule(QuestObjectiveTracker), ObjectiveTrackerFrame)
            T.eq(QuestObjectiveTracker.uiOrder, 4)
            T.eq(#ObjectiveTrackerFrame.modules, 11)
            m:UpdateModule(QuestObjectiveTracker)
            T.ok(QuestObjectiveTracker.isDirty)
            local count = 0
            local module = {MarkDirty=function() count=count+1 end}
            SetCVar("questPOI", "0")
            T.eq(m:CanShowPOIs(module), false)
            m:OnCVarChanged("other", "1")
            T.eq(count, 0)
            EventRegistry:TriggerEvent("CVAR_UPDATE", "questPOI", "1")
            T.ok(m:CanShowPOIs(module))
            T.eq(count, 1)
            m:RemoveAllModules()
            T.eq(#ObjectiveTrackerFrame.modules, 0)
        end)
        test("tracker gaps: Forever rewards toast anchors to block and releases after callback", function()
            menuClient(true)
            local m, module, block, count = ObjectiveTrackerManager, {}, CreateFrame("Frame"), 0
            local parent = {OnAdded=function() end, AddModule=function() end, IsCollapsed=function() return false end}
            m:AddContainer(parent)
            m:SetModuleContainer(module, parent)
            m:ShowRewardsToast({}, module, block)
            T.eq(m:HasRewardsToastForBlock(block), false)
            m:ShowRewardsToast({{label="Prize",count=2,texture=123,font=GameFontNormal}}, module, block, "Earned", function() count=count+1 end)
            T.ok(m:HasRewardsToastForBlock(block))
            local function first(pool) for f in pool:EnumerateActive() do return f end end
            local toast = first(m.rewardsToastPool)
            T.eq(toast.Header:GetText(), "Earned")
            T.eq(toast:GetFrameLevel(), 1010)
            T.eq(select(2,toast:GetPoint()), block)
            T.eq(first(toast.framePool).Label:GetText(), "Prize")
            toast:OnAnimateRewardsDone()
            T.eq(count, 1)
            T.eq(m:HasRewardsToastForBlock(block), false)
        end)
        test("tracker gaps: Forever honor setting and PvP queue type reset ready dialog", function()
            menuClient(true)
            SetCVar("showHonorAsExperience", "1")
            T.ok(IsWatchingHonorAsXP())
            SetCVar("showHonorAsExperience", "0")
            T.eq(IsWatchingHonorAsXP(), false)
            local d = PVPReadyDialog
            PVPReadyDialog_Display(d, 2, "Round", false, "BATTLEGROUND", "Game", "HEALER")
            T.eq(d.activeIndex, 2)
            T.ok(d:IsShown() and d.leaveButton:IsShown() and d.roleIcon:IsShown())
            T.eq(d.roleLabel:GetText(), HEALER)
            T.eq(d.instanceInfo.name:GetText(), "Round")
            T.eq(d:GetHeight(), 210)
            StaticPopupSpecial_Hide(d)
            PVPReadyDialog_Display(d, 3, "Arena", true, "ARENA", "Match")
            T.eq(d:GetHeight(), 150)
            T.eq(d.leaveButton:IsShown(), false)
            T.eq(d.roleIcon:IsShown(), false)
            T.eq(d.instanceInfo:IsShown(), false)
            T.eq(d.enterButton:GetPoint(), "BOTTOM")
        end)
        test("tracker gaps: Forever managed anchors and bar scale follow available space", function()
            menuClient(true)
            UIParent:SetSize(1000, 800)
            MainActionBar:SetWidth(900)
            MicroButtonAndBagsBar:SetWidth(350)
            MinimapCluster:SetHeight(160)
            MainActionBar:SetUserPlaced(false)
            MicroButtonAndBagsBar:SetUserPlaced(false)
            ManageFramePositions()
            T.eq(MainActionBar:GetScale(), .8)
            T.eq(BottomManagedFrameContainer.fixedWidth, 573)
            T.eq(BottomManagedFrameContainer:GetPoint(), "BOTTOM")
            T.eq(RightManagedFrameContainer.fixedHeight, 540)
            T.eq(RightManagedFrameContainer:GetPoint(), "TOPRIGHT")
            T.eq(select(5,RightManagedFrameContainer:GetPoint()), RIGHT_CONTAINER_OFFSET_Y)
            MainActionBar:SetUserPlaced(true)
            MainActionBar:SetScale(.55)
            MultiBarBottomLeft:SetHeight(40)
            MultiBarBottomLeft:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 8)
            MultiBarBottomLeft.systemInfo = {isInDefaultPosition=true}
            MultiBarBottomLeft:Show()
            ManageFramePositions()
            T.eq(MainActionBar:GetScale(), .55)
            T.eq(select(5,BottomManagedFrameContainer:GetPoint()), 63)
        end)
    end
    test("unit display: " .. client .. " name rules honor focus, simplified plates and game objects", function()
        local s = menuClient(true).character.state()
        s.target = {name="Marker", guid="Creature-0-1", showName=false, gameObject=true}
        local options = {displayName=false}
        local f = {unit="target", optionTable=options, forceShowUnitName=true}
        T.eq(ShouldShowName(f), false)
        options.displayName = true
        T.ok(ShouldShowName(f))
        options.displayNameByPlayerNameRules = true
        T.eq(ShouldShowName(f), client == "era")
        f.IsSimplified = function() return true end
        T.eq(ShouldShowName(f), false)
        options.displayNameWhenSelected = true
        SetCVar("UnitNameFocused", "1")
        T.ok(ShouldShowName(f))
        f.unit = "player"
        T.eq(ShouldShowName(f), false)
    end)
    test("unit display: " .. client .. " portrait and client-specific mana or class replacement", function()
        local s = menuClient(true).character.state()
        local portrait = UIParent:CreateTexture()
        local f = {unit="player", portrait=portrait, disablePortraitMask=true}
        SetCVar("ReplaceMyPlayerPortrait", "0")
        UnitFramePortrait_Update(f)
        T.eq(s.portraits[portrait].unit, "player")
        if client == "era" then
            s.target = { powerType=0, maxPower=30 }
            T.eq(UnitHasMana("target"), 1)
            s.target.maxPower = 0
            T.eq(UnitHasMana("target"), nil)
        else
            SetCVar("ReplaceMyPlayerPortrait", "1")
            T.ok(UnitFrame_ShouldReplacePortrait(f))
            UnitFramePortrait_Update(f)
            T.eq(portrait:GetAtlas(), GetClassAtlas(select(2, UnitClass("player"))))
            f.unit = "target"
            s.target = { player=true, ai=true, class="MAGE" }
            SetCVar("ReplaceOtherPlayerPortraits", "1")
            T.eq(UnitFrame_ShouldReplacePortrait(f), false)
            s.target.ai = false
            T.ok(UnitFrame_ShouldReplacePortrait(f))
        end
    end)
    test("unit display: " .. client .. " player status combat, rest, threat and idle priority", function()
        local s = menuClient(true).character.state()
        local era = client == "era"
        local c = not era and PlayerFrame.PlayerFrameContent.PlayerFrameContentContextual
        local attack = era and PlayerAttackIcon or c.AttackIcon
        local rest = era and PlayerRestIcon or c.PlayerRestLoop
        local status = era and PlayerStatusTexture or PlayerFrame.PlayerFrameContent.PlayerFrameContentMain.StatusTexture
        s.rest = {resting=true}
        PlayerFrame.inCombat, PlayerFrame.onHateList = true, false
        PlayerFrame_UpdateStatus()
        T.eq(attack:IsShown(), not era)
        T.eq(rest:IsShown(), era)
        PlayerFrame.inCombat = false
        PlayerFrame_UpdateStatus()
        T.ok(rest:IsShown() and status:IsShown())
        if not era then T.ok(rest.PlayerRestLoopAnim:IsPlaying()) end
        s.rest.resting = false
        PlayerFrame.onHateList = true
        PlayerFrame_UpdateStatus()
        T.ok(attack:IsShown())
        T.eq(rest:IsShown(), false)
        PlayerFrame.onHateList = false
        PlayerFrame_UpdateStatus()
        T.eq(attack:IsShown(), false)
        T.eq(status:IsShown(), false)
        if era then
            s.player.vehicle, PlayerFrame.inCombat = true, true
            PlayerFrame_UpdateStatus()
            T.eq(attack:IsShown(), false)
        else
            T.ok(c.PlayerPortraitCornerIcon:IsShown())
            T.eq(rest.PlayerRestLoopAnim:IsPlaying(), false)
        end
    end)
    test("unit display: " .. client .. " tooltip refresh, missing unit and player help", function()
        menuClient(true)
        local f = CreateFrame("Frame", nil, UIParent)
        f.unit = "player"
        SetCVar("showNewbieTips", "0")
        UnitFrame_OnEnter(f)
        T.eq(GameTooltip:GetOwner(), f)
        T.eq(GameTooltipTextLeft1:GetText(), UnitName("player"))
        T.eq(type(f.UpdateTooltip), "function")
        if client == "forever" then
            T.eq(_G["GameTooltipTextLeft"..GameTooltip:NumLines()]:GetText(), UNIT_POPUP_RIGHT_CLICK)
        end
        f.unit = "target"
        f:UpdateTooltip()
        T.eq(f.UpdateTooltip, nil)
        if client == "era" then
            SetCVar("showNewbieTips", "1")
            UnitFrame_OnEnter(PlayerFrame)
            T.eq(GameTooltip:GetOwner(), PlayerFrame)
            T.eq(GameTooltipTextLeft1:GetText(), PARTY_OPTIONS_LABEL)
            T.eq(GameTooltipTextLeft2:GetText(), NEWBIE_TOOLTIP_PARTYOPTIONS)
        end
    end)
    test("status helpers: " .. client .. " status value and range dispatch once per change", function()
        menuClient()
        local bar, log = CreateFrame("StatusBar"), {}
        bar:SetScript("OnMinMaxChanged", function(_, lo, hi) log[#log+1] = {lo,hi} end)
        bar:SetScript("OnValueChanged", function(_, v) log[#log+1] = {v} end)
        for i = 1, 2 do bar:SetMinMaxValues(0, 80); bar:SetValue(20) end
        T.same(log, {{0,80},{20}})
    end)
    test("status helpers: " .. client .. " text bar template routes value, hover, prefix and zero updates", function()
        menuClient()
        local bar = CreateFrame("StatusBar", nil, UIParent, "TextStatusBar")
        T.eq(bar.lockShow, 0)
        T.ok(bar:IsEventRegistered("CVAR_UPDATE"))
        bar:SetBarText(bar:CreateFontString(nil, nil, "GameFontNormal"))
        bar:SetBarTextPrefix("Power")
        bar:SetBarTextZeroText("Empty")
        bar.showNumeric = true
        bar:SetMinMaxValues(0, 30)
        bar:SetValue(10)
        T.eq(bar.TextString:IsShown(), false)
        bar:GetScript("OnEnter")(bar)
        T.eq(bar.TextString:GetText(), "Power 10 / 30")
        bar:SetValue(0)
        T.eq(bar.TextString:GetText(), "Empty")
        bar:SetValue(15)
        T.eq(bar.TextString:GetText(), "Power 15 / 30")
        bar:ShowStatusBarText()
        bar:GetScript("OnLeave")(bar)
        T.eq(bar.lockShow, 1)
        T.ok(bar.TextString:IsShown())
        bar:HideStatusBarText()
        T.eq(bar.TextString:IsShown(), false)
        bar:SetForceShow(true)
        bar.showNumeric, bar.showPercentage = false, true
        bar:SetValue(1)
        T.eq(bar.TextString:GetText(), "Power 4%")
        bar.pauseUpdates = true
        bar:UpdateTextString()
        T.eq(bar:IsShown(), false)
    end)
    test("status helpers: " .. client .. " split percentages, lock settings and numeric transform", function()
        menuClient()
        local bar = Mixin(CreateFrame("StatusBar"), TextStatusBarMixin)
        bar.controlsShownState, bar.cvar, bar.textLockable = false, "statusText", true
        bar:InitializeTextStatusBar()
        bar:SetBarText(bar:CreateFontString(nil, nil, "GameFontNormal"), bar:CreateFontString(nil, nil, "GameFontNormal"), bar:CreateFontString(nil, nil, "GameFontNormal"))
        bar:SetBarTextPrefix("Unit")
        bar:SetMinMaxValues(0, 20)
        bar:SetValue(3)
        SetCVar("statusText", "1")
        SetCVar("statusTextDisplay", "BOTH")
        bar:TextStatusBarOnEvent("CVAR_UPDATE", "statusText", "1")
        T.eq(bar.LeftText:GetText(), "15%")
        T.eq(tostring(bar.RightText:GetText()), "3")
        T.eq(bar.TextString:IsShown(), false)
        bar.powerToken = "RAGE"
        bar:UpdateTextString()
        T.eq(bar.LeftText:IsShown(), false)
        bar.disablePercentages, bar.showPercentage = true, true
        bar.numericDisplayTransformFunc = function(v, max) return "n"..v, "m"..max end
        bar:UpdateTextString()
        T.eq(bar.TextString:GetText(), "n3 / m20")
        bar.disableMaxValue, bar.alwaysPrefix = true, true
        bar:UpdateTextString()
        T.eq(bar.TextString:GetText(), "Unit n3")
        bar.pauseUpdates = true
        bar:UpdateTextString()
        T.ok(bar:IsShown())
        T.eq(bar:GetValue(), 0)
    end)
    test("status helpers: " .. client .. " spark and overlay track fill extent and layer", function()
        menuClient()
        local bar = CreateFrame("StatusBar", nil, UIParent, "TextStatusBar")
        bar:SetSize(240, 20)
        bar:SetMinMaxValues(0, 100)
        bar:SetStatusBarTexture(1234)
        local fill = bar:GetStatusBarTexture()
        fill:SetHeight(20)
        fill:SetDrawLayer("ARTWORK", 1)
        local spark = Mixin(bar:CreateTexture(), TextStatusBarSparkMixin)
        spark:Initialize(bar)
        bar.Spark = spark
        spark:SetVisuals({atlas="test", xOffset=2, barHeight=10})
        T.ok(spark:GetIsActive())
        T.eq(spark:GetScale(), 2)
        T.eq(spark:IsShown(), false)
        bar:SetValue(50)
        T.ok(spark:IsShown())
        bar:SetMinMaxValues(0, 50)
        T.eq(spark:IsShown(), false)
        spark:SetVisuals(nil)
        T.eq(spark:GetIsActive(), false)
        local f = Mixin(CreateFrame("Frame", nil, bar), StatusBarOverlaySegmentMixin)
        f.Fill, f.FillMask, f.TiledOverlay = f:CreateTexture(), f:CreateMaskTexture(), f:CreateTexture()
        f.fillTexture, f.fillOverlays, f.tiledOverlaySize = 99, {f.TiledOverlay}, 10
        f:OnLoad()
        T.eq(f.Fill:GetTexture(), 99)
        T.eq(f:UpdateFillPosition(fill, 5, -.1), f.FillMask)
        T.eq(f.FillMask:GetWidth(), 24)
        T.eq(select(4, f.FillMask:GetPoint()), -24)
        T.eq(select(2, f.Fill:GetDrawLayer()), 2)
        T.eq(select(2, f.TiledOverlay:GetDrawLayer()), 3)
        T.eq(f:UpdateFillPosition(fill, 0), fill)
        T.eq(f:IsShown(), false)
    end)
    test("status helpers: " .. client .. " smoothed values rescale targets, clamp and reset", function()
        T.eq(ok(9, function(ctx)
            local bar = Mixin(CreateFrame("StatusBar"), SmoothStatusBarMixin)
            bar:SetMinMaxSmoothedValue(0, 100)
            bar:SetValue(0)
            bar:SetSmoothedValue(80)
            ctx.advance(1/32)
            local partial = bar:GetValue()
            bar:SetMinMaxSmoothedValue(0, 200)
            bar:ResetSmoothedValue()
            local doubled = bar:GetValue()
            bar:SetSmoothedValue(500)
            ctx.advance(1)
            local clamped = bar:GetValue()
            bar:SetSmoothedValue(0)
            bar:ResetSmoothedValue(7)
            ctx.advance(.1)
            return J(partial, doubled, clamped, bar:GetValue())
        end, client == "era" and ERA or FOREVER), "returned [37.5|160|200|7]")
    end)
    if client == "era" then
        test("status helpers: Era deferred player movement fade and restoration", function()
            T.eq(ok(9, function(ctx)
                local frame, fade = CreateFrame("Frame"), PlayerMovementFrameFader
                ctx.character({player={moving=false}})
                fade.AddDeferredFrame(frame, 0, .75)
                ctx.advance(.1)
                local start = frame:GetAlpha()
                MoveForwardStart()
                ctx.advance(1/32)
                local faded = frame:GetAlpha()
                fade.RemoveFrame(frame)
                return J(start, math.abs(faded - .8125) < 1/255, math.abs(frame:GetAlpha() - .75) < 1/255)
            end, ERA), "returned [1|true|true]")
        end)
    end
    test("reward alerts: " .. client .. " rolls, currency and pooled loot visuals", function()
        local state = menuClient(true).character.state()
        state.currencies.list = {{ id=81, name="Marks", icon=1234, quality=3 }}
        local q = LootAlertSystem
        local name, link = C_Item.GetItemInfo(6948)
        local forever = client == "forever"
        T.ok(q:ShowAlert(link, 3, LOOT_ROLL_TYPE_NEED, 94, nil, false, false, 0, false, false, not forever, forever))
        local f
        for frame in q.alertFramePool:EnumerateActive() do f = frame end
        local icon = forever and f.lootItem or f
        T.eq(f.ItemName:GetText(), name)
        T.eq(f.Label:GetText(), YOU_WON_LABEL)
        T.eq(f.hyperlink, link)
        T.eq(icon.Icon:GetTexture(), 134414)
        T.eq(icon.IconBorder:GetAtlas(), forever and "loottoast-itemborder-white" or "loottoast-itemborder-gold")
        T.eq(tonumber(f.RollValue:GetText()), 94)
        T.ok(f.RollTypeIcon:IsShown())
        if forever then T.eq(tonumber(icon.Count:GetText()), 3) end
        f:Hide()
        T.ok(q:ShowAlert("currency:81", 2, nil, nil, nil, true, false, 0, true))
        T.eq(f.hyperlink, "currency:81")
        T.eq(f.ItemName:GetText(), CURRENCY_QUANTITY_TEMPLATE:format(2, "Marks"))
        T.eq(icon.Icon:GetTexture(), 1234)
        T.eq(icon.IconBorder:GetAtlas(), "loottoast-itemborder-blue")
        T.ok(f.isCurrency and f.glow.suppressGlow)
        T.eq(f.RollValue:IsShown(), false)
        T.eq(f.BGAtlas:GetAtlas(), "LootToast-LessAwesome")
        f:Hide()
        T.ok(q:ShowAlert(link, 1, nil, nil, nil, false, false, 0, false, true))
        T.eq(f.Label:GetText(), ITEM_UPGRADED_LABEL)
        T.eq(f.glow.suppressGlow, nil)
        if forever then T.eq(icon.Count:IsShown(), false) end
    end)
    test("reward alerts: " .. client .. " money, upgraded and legendary item details", function()
        menuClient(true)
        local name, link = C_Item.GetItemInfo(12640)
        local function display(queue, ...)
            T.ok(queue:ShowAlert(...))
            for frame in queue.alertFramePool:EnumerateActive() do return frame end
        end
        local upgrade = display(LootUpgradeAlertSystem, link, 1, nil, 1)
        T.eq(upgrade.TitleText:GetText(), LOOTUPGRADEFRAME_TITLE:format(ITEM_QUALITY4_DESC))
        T.eq(upgrade.BaseQualityItemName:GetText(), name)
        T.eq(upgrade.UpgradeQualityItemName:GetText(), name)
        T.eq(upgrade.BaseQualityBorder:GetAtlas(), "loottoast-itemborder-green")
        T.eq(upgrade.UpgradeQualityBorder:GetAtlas(), "loottoast-itemborder-purple")
        T.eq(upgrade.Arrow5:GetAtlas(), "loottoast-arrow-purple")
        T.eq(upgrade.hyperlink, link)
        local legendary = display(LegendaryItemAlertSystem, link)
        T.eq(legendary.ItemName:GetText(), name)
        T.eq(legendary.Icon:GetTexture(), 133138)
        T.eq(legendary.hyperlink, link)
        T.ok(legendary.Background2.animIn:IsPlaying())
        T.ok(legendary.Background3.animIn:IsPlaying())
        T.eq(display(MoneyWonAlertSystem, 10052).Amount:GetText(), GetMoneyString(10052))
    end)
    test("reward alerts: " .. client .. " recipe requires a skill line and spell and stays disabled on Era", function()
        local state = menuClient(true).character.state()
        local q = NewRecipeLearnedAlertSystem
        T.eq(q:ShowAlert(780001), false)
        state.tradeskill = {skillLine=71, parentSkillLine=70, icon=770, recipes={{recipeID=780001}}}
        T.eq(q:ShowAlert(780001), false)
        T.eq(q:GetNumVisibleAlerts(), 0)
        H.stub(C_Spell, "GetSpellName", function() return "Linen" end)
        H.stub(C_Spell, "GetSpellSkillLineAbilityRank", function() return 2 end)
        T.eq(q:ShowAlert(780001, 3), client == "forever")
        T.eq(q:GetNumVisibleAlerts(), client == "forever" and 1 or 0)
        for f in q.alertFramePool:EnumerateActive() do
            T.same({f.recipeID, f.tradeSkillID, f.skillLineID}, {780001,70,71})
            T.eq(f.Icon:GetTexture(), 770)
            T.eq(f.Title:GetText(), UPGRADED_RECIPE_LEARNED_TITLE)
            T.ok(f.Name:GetText():find(TRADESKILL_RECIPE_LEVEL_RECIPE_FORMAT:format("Linen", 3), 1, true))
            T.ok(f.Name:GetText():find("toast-star-2", 1, true))
        end
    end)
    test("shared helpers: " .. client .. " grid coordinates and localized elapsed clock", function()
        menuClient()
        T.same({GetTexCoordsByGrid(3, 2, 128, 256, 32, 16)}, {.5, .75, .0625, .125})
        T.same({GetTexCoordsByGrid(1, 1, 32, 16, 32, 16)}, {0, 1, 0, 1})
        T.eq(SecondsToClock(90061.75), string.format(HOURS_MINUTES_SECONDS, 1, 1, 1))
        T.eq(SecondsToClock(-3), string.format(MINUTES_SECONDS, 0, 0))
        T.eq(SecondsToClock(73, true), string.format(HOURS_MINUTES_SECONDS, 0, 1, 13))
    end)
    test("shared helpers: " .. client .. " numeric CVar fallback keeps zero and unknown values", function()
        menuClient()
        local key = "Sound_MasterVolume"
        SetCVar(key, "0")
        T.eq(GetCVarNumberOrDefault(key), 0)
        SetCVar(key, ".25")
        T.eq(GetCVarNumberOrDefault(key), .25)
        SetCVar(key, "off")
        T.eq(GetCVarNumberOrDefault(key), 1)
        -- CvarUtil passes the zero-result default directly to tonumber.
        T.eq(select("#", GetCVarDefault("CTMissingCVar")), 0)
        T.raises(function() GetCVarNumberOrDefault("CTMissingCVar") end, "tonumber")
    end)
    test("shared helpers: " .. client .. " hybrid offsets and scrolling edit text changes", function()
        menuClient()
        T.same({HybridScrollFrame_GetOffset({})}, {0, 0})
        T.same({HybridScrollFrame_GetOffset({offset=-.5})}, {-1, -.5})
        local frame = CreateFrame("ScrollFrame", nil, UIParent)
        local edit = CreateFrame("EditBox", nil, frame)
        ScrollingEdit_OnLoad(edit)
        T.same({edit.cursorOffset, edit.cursorHeight}, {0, 0})
        frame:SetHeight(40)
        frame.GetVerticalScrollRange = function() return 0 end
        ScrollingEdit_OnTextChanged(edit)
        T.ok(edit.handleCursorChange)
        frame.GetVerticalScrollRange = function() return 65 end
        ScrollingEdit_SetCursorOffsets(edit, -80, 10)
        ScrollingEdit_OnTextChanged(edit, frame)
        T.eq(frame:GetVerticalScroll(), 60)
        T.eq(edit.handleCursorChange, false)
    end)
    if client == "era" then
        test("shared helpers: Era colored list pairs condition flags with each label", function()
            menuClient()
            T.eq(select("#", BuildColoredListString()), 1)
            T.eq(BuildColoredListString(), nil)
            local function red(s) return RED_FONT_COLOR_CODE .. s .. FONT_COLOR_CODE_CLOSE end
            T.eq(BuildColoredListString("a", false, "b", true, "c"), red("a") .. ", b, " .. red("c"))
        end)
    end
    if H.uiSourceDir(client) then
        test("preset gaps: " .. client .. " packaged anchors and settings match every source preset", function()
            local undo = H.snapshot()
            T.finally(undo)
            local st = H.stubClient({ client = assert(H.clientSurface(client, ".")), widgets = true, gameData = true,
                level8 = true, level9 = true, uiSource = H.uiSourceDir(client) })
            T.eq(st.installedFrom["EditModePresetLayoutManager.GetPresetLayoutMapByIndex"], "blizzard-ui")
            local expected = {}
            for _, layout in ipairs(EditModePresetLayoutManager:GetCopyOfPresetLayouts()) do
                expected[layout.layoutIndex] = EditModePresetLayoutManager:GetPresetLayoutMapByIndex(layout.layoutIndex)
            end
            undo()
            H.stubClient({ client = assert(H.clientSurface(client, ".")), widgets = true, gameData = true,
                level8 = true, level9 = true, uiSource = false })
            for id, map in pairs(expected) do T.same(EditModePresetLayoutManager:GetPresetLayoutMapByIndex(id), map) end
        end)
    end
    test("preset gaps: " .. client .. " indexed and single systems, defaults and isolated layout copies", function()
        menuClient()
        local era, m, e = client == "era", EditModePresetLayoutManager, Enum.EditModePresetLayouts
        local bar, index = Enum.EditModeSystem.ActionBar, Enum.EditModeActionBarSystemIndices.MainBar
        local layouts = m:GetCopyOfPresetLayouts()
        T.eq(#layouts, era and 2 or 3)
        T.eq(#m:GetModernSystems(), era and 31 or 59)
        T.eq(m:GetModernSystemMap(), m:GetPresetLayoutMapByIndex(e.Modern))
        T.eq(layouts[1].layoutName, LAYOUT_STYLE_MODERN)
        layouts[1].systems[1].anchorInfo.offsetY = 123456
        T.ok(m:GetModernSystems()[1].anchorInfo.offsetY ~= 123456)
        local a = m:GetDefaultSystemAnchorInfo(bar, index)
        T.eq(a.relativeTo, era and "MainMenuBarArtFrame" or "MicroMenuContainer")
        a.offsetX = 999
        T.eq(m:GetPresetLayoutSystemAnchorInfo(e.Classic, bar, index).offsetX, era and 8 or -4.5)
        local setting = Enum.EditModeActionBarSetting.IconPadding
        local settings = m:GetAllDefaultSettingsForSystem(bar, index)
        T.eq(settings[setting], era and 6 or 2)
        settings[setting] = -1
        T.eq(m:GetDefaultSettingForSystem(bar, index, setting), era and 6 or 2)
        T.eq(m:GetDefaultSystemAnchorInfo(1).point, "CENTER")
        T.same(m:GetCopyOfOverrideLayouts(), {})
        T.eq(m:GetOverrideLayoutSystemAnchorInfo(999, bar, index), nil)
        if era then T.eq(m.GetGamepadSystems, nil)
        else
            T.eq(#m:GetGamepadSystems(), 52)
            T.eq(m:GetGamepadSystemMap()[bar][index], nil)
            T.eq(layouts[3].interfaceStyle, Enum.InputDeviceInterfaceType.Gamepad)
        end
    end)
    if client == "forever" then
        test("preset gaps: Forever filter cache, labels and invalidation", function()
            local st = menuClient()
            st.character.state().bags[1] = { size = 6, slots = {} }
            OpenBag(1)
            local b, flags = ContainerFrameSettingsManager, Enum.BagSlotFlags
            local equipment, junk = flags.ClassEquipment, flags.ClassJunk
            C_Container.SetBagSlotFlag(1, equipment, true)
            T.eq(b:GetFilterFlags(1), equipment)
            b:SetFilterFlag(1, junk, true)
            T.eq(ContainerFrameUtil_GetShownFrameForID(1).FilterIcon.Icon:GetAtlas(), "bags-icon-multiple")
            T.eq(b:GenerateFilterList(1), BAG_FILTER_EQUIPMENT .. LIST_DELIMITER .. BAG_FILTER_JUNK)
            b:SetFilterFlag(1, equipment, false)
            T.eq(b:GetFilterFlags(1), junk)
            b:ClearFilterFlag(1)
            T.eq(b:GetFilterFlags(1), equipment)
            for _, id in ipairs({0, 5, Enum.BagIndex.CharacterBankTab_1, Enum.BagIndex.AccountBankTab_1}) do
                T.eq(b:GetFilterFlags(id), nil)
            end
        end)
        test("preset gaps: Forever bags reopen after change and refresh cached visibility", function()
            local st = menuClient()
            st.character.state().bags[1] = { size = 6, slots = {} }
            local b = ContainerFrameSettingsManager
            OpenBag(1)
            T.eq(#b:GetBagsShown(), 1)
            local frame = b:GetBagsShown()[1]
            T.eq(frame:GetBagID(), 1)
            b:OnBagClosed(1, frame)
            T.eq(IsBagOpen(1), false)
            T.eq(#b:GetBagsShown(), 0)
            b:CheckReopenBags()
            T.ok(IsBagOpen(1))
            EventRegistry:TriggerEvent("USE_COMBINED_BAGS_CHANGED", true)
            T.ok(b:IsUsingCombinedBags())
            T.eq(b:GetBagsShown()[1], ContainerFrameCombinedBags)
            b:OnBagContainerUpdate(ContainerFrameCombinedBags)
            T.ok(IsBagOpen(1))
            b:OnCombinedBagSettingChanged(false)
            T.ok(IsBagOpen(1))
            T.eq(ContainerFrameCombinedBags:IsShown(), false)
            CloseAllBags()
            T.eq(#b:GetBagsShown(), 0)
        end)
        test("preset gaps: Forever token and money owners move with combined bag settings", function()
            menuClient()
            local b = ContainerFrameSettingsManager
            b:OnAddonLoaded("Blizzard_TokenUI")
            b:MarkBagSetupDirty()
            b:CheckBagSetup()
            T.eq(b:GetTokenTracker(ContainerFrame1), BackpackTokenFrame)
            T.eq(b.MoneyFrameOwner, ContainerFrame1)
            T.eq(BackpackTokenFrame:GetParent(), ContainerFrame1)
            T.ok(BackpackTokenFrame.dirty)
            b:OnCombinedBagSettingChanged(true)
            b:CheckBagSetup()
            OpenBag(0)
            BackpackTokenFrame.numWatchedTokens = 1
            T.eq(b:GetTokenTrackerIfShown(ContainerFrameCombinedBags), BackpackTokenFrame)
            T.eq(b:GetTokenTracker(ContainerFrame1), nil)
            T.eq(b.MoneyFrameOwner, ContainerFrameCombinedBags)
            T.eq(BackpackTokenFrame.isCombined, true)
        end)
    end
    test("frame utility: " .. client .. " creates and specializes frames with standard scripts", function()
        menuClient()
        local u, log = FrameUtil, ""
        local parent = CreateFrame("Frame", nil, UIParent)
        local frame = u.CreateFrame(nil, parent, "UIPanelButtonTemplate")
        T.ok(frame:IsObjectType("Button"))
        T.eq(u.GetRootParent(frame), UIParent)
        T.eq(u.GetRootParent(UIParent), nil)
        local old = function() end
        frame:SetScript("OnUpdate", old)
        u.SpecializeFrameWithMixins(frame, {
            OnLoad = function() log = log .. "L" end, OnShow = function() log = log .. "S" end,
            OnHide = function() log = log .. "H" end, OnUpdate = function() end,
        }, { OnClick = function() log = log .. "C" end })
        T.eq(log, "LS")
        T.eq(frame:GetScript("OnUpdate"), old)
        frame:Click()
        frame:Hide()
        T.eq(log, "LSCH")
    end)
    test("frame utility: " .. client .. " update throttling, event batches and callback fields", function()
        menuClient()
        local u, frame = FrameUtil, CreateFrame("Frame", nil, UIParent)
        local total, events = 0, {"PLAYER_LOGIN", "ZONE_CHANGED"}
        u.RegisterUpdateFunction(frame, 1, function(f, dt) assert(f == frame) total = total + dt end)
        local tick = frame:GetScript("OnUpdate")
        tick(frame, .75)
        T.eq(total, 0)
        tick(frame, .5)
        tick(frame, .75)
        u.UnregisterUpdateFunction(frame)
        tick(frame, 1)
        T.eq(total, .5)
        T.eq(frame:GetScript("OnUpdate"), nil)
        u.RegisterFrameForEvents(frame, events)
        T.ok(frame:IsEventRegistered(events[2]))
        u.UnregisterFrameForEvents(frame, events)
        T.eq(frame:IsEventRegistered(events[2]), false)
        u.RegisterFrameForUnitEvents(frame, {"UNIT_HEALTH"}, "player", "target")
        T.ok(frame:IsEventRegistered("UNIT_HEALTH"))
        local callbacks = {}
        function frame:RegisterEventCallback(key, fn) callbacks[key] = fn end
        function frame:UnregisterEventCallback(key) callbacks[key] = nil end
        frame.handler = function() end
        u.RegisterFrameForEventCallbackFields(frame, {first = "handler"})
        u.RegisterFrameForEventCallbacks(frame, {second = tick})
        T.same(callbacks, { first=frame.handler, second=tick })
        u.UnregisterFrameForEventCallbacks(frame, {first=true, second=true})
        T.same(callbacks, {})
    end)
    test("frame utility: " .. client .. " fit, render layering, loading and outside click", function()
        menuClient()
        local u, frame = FrameUtil, CreateFrame("Frame", nil, UIParent)
        local panel = CreateFrame("Frame", nil, UIParent)
        frame:SetFrameStrata("DIALOG")
        frame:SetFrameLevel(9)
        u.SetParentMaintainRenderLayering(frame, panel)
        T.eq(frame:GetParent(), panel)
        u.RegisterForTopLevelParentChanged(frame)
        EventRegistry:TriggerEvent("UI.AlternateTopLevelParentChanged")
        T.eq(frame:GetParent(), UIParent)
        T.eq(frame:GetFrameStrata(), "DIALOG")
        T.eq(frame:GetFrameLevel(), 9)
        UIParent:SetSize(1024, 768)
        frame:SetSize(UIParent:GetWidth(), UIParent:GetHeight())
        u.UpdateScaleForFit(frame, frame:GetWidth(), 0)
        T.eq(frame:GetScale(), .5)
        u.UpdateScaleForFitSpecific(frame, 1, 1)
        T.eq(frame:GetScale(), 1)
        if client == "forever" then
            frame.GetCenter = function() return 0, UIParent:GetHeight() end
            T.eq(u.GetScreenQuadrant(frame), 3)
        else T.eq(u.GetScreenQuadrant, nil) end
        local focus, loaded = CreateFrame("Frame", nil, panel)
        H.stub(_G, "GetMouseFoci", function() return {focus} end)
        u.DialogStyleGlobalMouseDown(frame, "LeftButton", panel)
        T.ok(frame:IsShown())
        u.DialogStyleGlobalMouseDown(frame, "LeftButton")
        T.eq(frame:IsShown(), false)
        H.stub(EventUtil, "ContinueOnVariablesLoaded", function(cb) cb() end)
        u.RegisterForVariablesLoaded(frame, function(f) loaded = f end)
        T.eq(loaded, frame)
        T.raises(function() u.RegisterForVariablesLoaded(frame, function() end) end, "Cannot re-register")
    end)
    test("frame utility: " .. client .. " transition config and direction belong to each frame", function()
        menuClient()
        local frame = CreateFrame("Frame", nil, UIParent)
        local config = {distanceX=13}
        FrameUtil.InitFrameAnimTransition(frame, config)
        config.distanceX = 99
        T.eq(frame.animTransitionConfig.duration, .3)
        T.eq(frame.animTransitionConfig.hideOnAnimOut, false)
        T.same({frame:GetTranslationDeltas(AnimTransitionMixinTransitionType.SlideRight, false)}, {-13,0})
        frame:SetHeight(41)
        T.same({frame:GetTranslationDeltas(AnimTransitionMixinTransitionType.SlideBottom, true)}, {0,-41})
    end)
    test("help gaps: " .. client .. " flags, priority, duplicate tips and system filters", function()
        menuClient()
        local h, owner = HelpTip, CreateFrame("Frame", nil, UIParent)
        h:SetHelpTipsEnabled("test", false)
        T.eq(h:Show(owner, { text = "blocked" }), false)
        h:SetHelpTipsEnabled("test", true)
        T.ok(h:IsPointVertical(h.Point.BottomEdgeCenter))
        T.eq(h:IsPointVertical(h.Point.LeftEdgeCenter), false)
        T.ok(h:Show(owner, { text = "one", system = "x", systemPriority = 1 }))
        T.eq(h:Show(owner, { text = "two", system = "x", systemPriority = 1 }), false)
        T.ok(h:Show(owner, { text = "two", system = "x", systemPriority = 2 }))
        T.eq(h:IsShowing(owner, "one"), false)
        for i = 1, 2 do T.ok(h:Show(owner, { text = "note", system = "x" })) end
        T.eq(h.framePool:GetNumActive(), 2)
        h:HideAllSystem("x", "two")
        T.ok(h:IsShowingAnyInSystem("x"))
        h:HideAll(owner)
        T.eq(h:IsShowingAny(owner), false)
    end)
    test("help gaps: " .. client .. " target hide and acknowledgement callbacks respect CVars", function()
        menuClient()
        local h, owner, target, calls = HelpTip, CreateFrame("Frame", nil, UIParent), CreateFrame("Frame", nil, UIParent), {}
        local info = { text = "hint", system = "y", callbackArg = "arg", autoHideWhenTargetHides = true,
            cvar = "alwaysCompareItems", cvarValue = "1", checkCVars = true,
            onHideCallback = function(ack, arg, reason) table.insert(calls, {ack, arg, reason}) end,
            onAcknowledgeCallback = function(arg) table.insert(calls, arg) end }
        SetCVar(info.cvar, "0")
        T.ok(h:Show(owner, info, target))
        target:Hide()
        T.same(calls, {{false, "arg", h.HideReason.TargetHidden}})
        T.ok(h:Show(owner, info))
        h:AcknowledgeSystem("y", "hint")
        T.same(calls[2], {true, "arg", h.HideReason.Acknowledged})
        T.eq(calls[3], "arg")
        T.eq(h:Show(owner, info), false)
        h:Show(owner, { text = "last" })
        h:ForceHideAll()
        T.eq(h:IsShowingAny(owner), false)
        T.ok(h:AreHelpTipsEnabled())
    end)
    test("help gaps: " .. client .. " plate tracks tutorial, canvas and hovered tile", function()
        menuClient()
        local h, button = HelpPlate, CreateFrame("Button", nil, UIParent)
        button.mainHelpPlateButtonTooltipText = "tutorial"
        local info = { FramePos = {x=1,y=2}, FrameSize = {width=300,height=200},
            {HighLightBox={width=52,height=33,x=0,y=0}, ButtonPos={x=5,y=6}, ToolTipText="tile", ToolTipDir="UP"} }
        h.ShowTutorialTooltip(info, button)
        T.ok(h.IsShowingTutorialTooltip(info))
        T.eq(HelpPlateTooltip.Text:GetText(), "tutorial")
        h.HideTooltip()
        T.eq(h.IsShowingTutorialTooltip(info), false)
        h.Show(info, UIParent, button)
        T.ok(h.IsShowingHelpInfo(info))
        T.eq(HelpPlateCanvas:GetWidth(), 300)
        T.eq(h.GetEffectiveScale(), HelpPlateCanvas:GetEffectiveScale())
        local tile = HelpPlateCanvas:GetChildren()
        tile:GetScript("OnEnter")(tile)
        T.eq(HelpPlateTooltip.Text:GetText(), "tile")
        T.eq(HelpPlateTooltip:GetPoint(), "BOTTOM")
        h.Hide(false)
        T.eq(h.IsShowingHelpInfo(info), false)
        T.eq(HelpPlateCanvas:IsShown(), false)
    end)
    test("menu gaps: " .. client .. " tagged menu callbacks, disabled choices and owner lifetime", function()
        menuClient()
        local owner, chosen = CreateFrame("Frame", nil, UIParent)
        local manage = Menu.GetManager()
        local handle = Menu.ModifyMenu("CT_TAG", function(region, root, data)
            assert(region == owner)
            root:CreateButton("Extra", function(value, input, proxy)
                chosen = { value, input.context, input.buttonName, proxy:GetOwnerRegion() == owner }
            end, data)
        end)
        local function generate(_, root) root:SetTag("CT_TAG", 91); root:CreateTitle("Title") end
        local menu = MenuUtil.CreateContextMenu(owner, generate)
        T.eq(manage:GetOpenMenu(), menu)
        T.same(Menu.GetOpenMenuTags(), { "CT_TAG" })
        if client == "forever" then T.ok(Menu.IsMenuProxy(menu)); T.eq(Menu.IsMenuProxy(owner), false) end
        local rows = {}
        menu:EnumerateElementDescriptions(function(i, row) rows[i] = row end)
        local row = rows[2]
        T.eq(row:GetData(), 91)
        row:SetEnabled(false)
        T.eq(row:Pick(MenuInputContext.MouseButton, "LeftButton"), false)
        T.eq(chosen, nil)
        row:SetEnabled(true)
        T.ok(row:Pick(MenuInputContext.MouseButton, "RightButton"))
        T.same(chosen, { 91, MenuInputContext.MouseButton, "RightButton", true })
        T.eq(manage:IsAnyMenuOpen(), false)
        handle:Unregister()
        menu = MenuUtil.CreateContextMenu(owner, generate)
        T.eq(#menu.description.elements, 1)
        owner:Hide()
        T.eq(manage:GetOpenMenu(), nil)
        T.same(Menu.GetOpenMenuTags(), {})
    end)
    test("menu gaps: " .. client .. " variadic and ordered enum choices regenerate and route data", function()
        menuClient()
        local dd, selected = CreateFrame("DropdownButton", nil, UIParent), 1
        local function read(v) return v == selected end
        local function set(v) selected = v end
        local function label(v) return "Choice " .. v end
        local enum = { A = 1, B = 3 }
        MenuUtil.CreateEnumRadioMenu(dd, enum, label, read, set, { [1] = 2, [3] = 1 })
        local root = dd:GetMenuDescription()
        T.eq(root.elements[1]:GetData(), 3)
        T.eq(MenuUtil.GetElementText(root.elements[2]), "Choice 1")
        T.ok(dd:Pick(1))
        T.eq(selected, 3)
        dd:GenerateMenu()
        T.ok(dd:GetMenuDescription().elements[1]:IsSelected())
        local menu = MenuUtil.CreateEnumRadioContextMenu(dd, enum, label, read, set)
        T.eq(menu.description.elements[1]:GetData(), 1)
        local check = MenuUtil.CreateCheckboxContextMenu(dd, read, set, { "Check", 1 })
        local box = check.description.elements[1]
        T.eq(box:IsSelected(), false)
        T.ok(box:Pick(MenuInputContext.MouseButton, "LeftButton"))
        T.ok(box:IsSelected())
        T.eq(Menu.GetManager():GetOpenMenu(), check)
        MenuUtil.CreateCheckboxMenu(dd, read, set, { "Box", 3 })
        T.ok(dd:Pick(1))
        T.eq(selected, 3)
        MenuUtil.CreateButtonMenu(dd, { "Reset", set, 4 })
        T.ok(dd:Pick("Reset"))
        T.eq(selected, 4)
        local first = MenuUtil.CreateButtonContextMenu(dd, { "Zero", set, 0 })
        T.ok(first.description.elements[1]:Pick(MenuInputContext.MouseButton))
        T.eq(selected, 0)
        T.eq(Menu.GetManager():HandleESC(), false)
    end)
    test("stock indicator gaps: "..client.." durability separates offhand, shield and full armor warnings",function()
        local st=menuClient(true)
        if VehicleSeatIndicator then VehicleSeatIndicator:Hide() end
        if CompactArenaFrame then CompactArenaFrame:Hide() end
        if client=="era" then
            H.stub(_G,"REPAIR_ARMOR_TOOLTIP_TITLE","Repair")
            H.stub(_G,"REPAIR_ARMOR_TOOLTIP_BROKEN","Broken")
            H.stub(_G,"REPAIR_ARMOR_TOOLTIP_BREAKING","Low")
        end
        local f=DurabilityFrame
        T.ok(f:IsEventRegistered("UPDATE_INVENTORY_ALERTS"))
        st.character.set({equipment={[1]={id=1,alertStatus=1},[16]={id=2,durability=0},
            [17]={id=3,durability=0,equipLoc="INVTYPE_WEAPONOFFHAND"}}})
        f:GetScript("OnEvent")(f,"UPDATE_INVENTORY_ALERTS")
        for _,key in ipairs(st.frames.guessedKeysList or {}) do
            T.ok(not key:match("%.Layout$"),key)
        end
        if client=="forever" then
            local container,calls=BottomManagedFrameContainer,0
            container.Layout=function(self)
                T.eq(self,container)
                calls=calls+1
            end
            f:OnEvent("UPDATE_INVENTORY_ALERTS")
            T.eq(calls,1)
        end
        T.ok(f:IsShown() and f.anyItemBroken and f.anyItemBreaking)
        T.ok(DurabilityChest:IsShown() and DurabilityWeapon:IsShown() and DurabilityOffWeapon:IsShown())
        T.eq(DurabilityShield:IsShown(),false)
        T.eq(f:GetWidth(),92)
        T.eq(select(2,DurabilityHead:GetVertexColor()),209/255)
        T.eq(select(4,DurabilityChest:GetVertexColor()),128/255)
        f:GetScript("OnEnter")(f)
        T.eq(GameTooltip:GetOwner(),f)
        f:GetScript("OnLeave")(f)
        T.eq(GameTooltip:IsShown(),false)
        st.character.set({equipment={[17]={id=4,equipLoc="INVTYPE_SHIELD",alertStatus=1}}})
        f:SetAlerts()
        T.eq(f.anyItemBroken,false)
        T.ok(DurabilityShield:IsShown())
        T.eq(DurabilityOffWeapon:IsShown(),false)
        T.eq(DurabilityHead:IsShown(),false)
        T.eq(f:GetWidth(),78)
        st.capi.set({gameRules={[Enum.GameRule.RepairArmorDisabled]=true}})
        f:SetAlerts()
        T.eq(f:IsShown(),false)
    end)
    test("stock indicator gaps: "..client.." durability applies dirty edit size and restores ordinary visibility on exit",function()
        menuClient(true)
        local f,key=DurabilityFrame,Enum.EditModeDurabilityFrameSetting.Size
        f.systemInfo,f.settingDisplayInfoMap={},{}
        f.dirtySettings,f.settingMap={[key]=true},{[key]={value=125,displayValue=125}}
        f:UpdateSystemSetting(key,true)
        T.eq(f:GetScale(),1.25)
        T.eq(f:IsSettingDirty(key),nil)
        f.isInEditMode,f.shouldShow=true,false
        f:UpdateShownState()
        T.ok(f:IsShown())
        f:OnEditModeExit()
        T.eq(f:IsShown(),false)
    end)
    test("stock indicator gaps: "..client.." subtitle events follow playback, subtitle settings and letterbox mode",function()
        menuClient(true)
        local f,movie=SubtitlesFrame,CreateFrame("Frame")
        T.ok(f:IsEventRegistered("SHOW_SUBTITLE"))
        movie:SetFrameLevel(15)
        SetCVar("movieSubtitle","1")
        SetCVar("movieSubtitleBackground","2")
        SetCVar("movieSubtitleBackgroundAlpha","60")
        EventRegistry:TriggerEvent("Subtitles.OnMovieCinematicPlay",movie)
        T.eq(f:GetFrameLevel(),16)
        f:GetScript("OnEvent")(f,"SHOW_SUBTITLE","Ready","Guide")
        T.eq(f.Subtitle1:GetText(),SUBTITLE_FORMAT:format("Guide","Ready"))
        T.eq(f.SubtitleBackground:GetAlpha(),.6)
        T.eq(f.SubtitleBackground:GetWidth(),math.min(800,f.Subtitle1:GetStringWidth()+20))
        f:OnEvent("SHOW_SUBTITLE","Next")
        T.eq(f.Subtitle1:GetText(),"Next")
        f:OnEvent("HIDE_SUBTITLE")
        T.eq(f.Subtitle1:IsShown(),false)
        movie.forcedAspectRatio=Enum.CameraModeAspectRatio.Cinemascope_2_Dot_4_X_1
        EventRegistry:TriggerEvent("Subtitles.OnMovieCinematicPlay",movie)
        f:OnEvent("SHOW_SUBTITLE","Wide")
        T.ok(f.Subtitle1:IsShown())
        T.eq(f.SubtitleBackground:IsShown(),false)
        EventRegistry:TriggerEvent("Subtitles.OnMovieCinematicStop")
        T.eq(f:IsShown(),false)
        SetCVar("movieSubtitle","0")
        EventRegistry:TriggerEvent("Subtitles.OnMovieCinematicPlay",movie)
        f:OnEvent("SHOW_SUBTITLE","Hidden")
        T.eq(f.Subtitle1:IsShown(),false)
    end)
    test("stock indicator gaps: "..client.." settings preview respects opacity, enabled state and category",function()
        menuClient(true)
        SetCVar("movieSubtitle","1")
        SetCVar("movieSubtitleBackground","3")
        SetCVar("movieSubtitleBackgroundAlpha","80")
        local preview
        if client=="era" then
            preview=SettingsPanel.SubtitlePreview
            H.stub(SettingsPanel,"GetCurrentCategory",function() return {name=CINEMATIC_SUBTITLES_OPTIONS_HEADER} end)
        else preview=CreateFrame("Frame",nil,UIParent,"SubtitlePreviewTemplate").Preview end
        preview:OnShow()
        T.eq(preview.PreviewFontStringBackground:GetAlpha(),.8)
        T.eq(preview.NineSlice:IsShown(),false)
        preview:UpdatePreview({subtitleBackground=1})
        T.eq(preview.PreviewFontStringBackground:GetAlpha(),0)
        if client=="era" then
            EventRegistry:TriggerEvent("Settings.CategoryChanged",{name="Other"})
            T.eq(preview:IsShown(),false)
        end
        SetCVar("movieSubtitle","0")
        preview:UpdatePreview({})
        T.eq(preview:IsShown(),false)
    end)
    test("stock indicator gaps: "..client.." expanding button updates direction before invoking callbacks",function()
        menuClient(true)
        local b=CreateFrame("Button",nil,UIParent,"UIExpandingButtonTemplate")
        local calls={}
        b:RegisterCallback(function(self,expanded)
            T.eq(self,b)
            calls[#calls+1]={expanded,self.icon:GetTexCoord()}
        end)
        b:SetLabel("Details")
        T.eq(b.Label:GetText(),"Details")
        b:SetUp(false,"RIGHT")
        b:Click()
        T.ok(b:IsCurrentlyExpanded())
        b:Update(false)
        T.eq(b:IsCurrentlyExpanded(),false)
        T.eq(#calls,3)
        T.eq(calls[1][2],SQUARE_BUTTON_TEXCOORDS.RIGHT[1])
        T.eq(calls[2][2],SQUARE_BUTTON_TEXCOORDS.LEFT[1])
        T.eq(calls[3][1],false)
    end)
    test("combat log util gaps: "..client.." colors preserve fallbacks, masks and shared highlight scratch space",function()
        menuClient(true)
        local u=CombatLogUtil
        local blue,red=CreateColor(0,.5,1,.5),CreateColor(1,0,0,1)
        local settings={colors={eventColoring={SPELL_DAMAGE=blue},unitColoring={[17]=red},
            schoolColoring={[4]=red,default=blue},defaults={spell=red}}}
        T.eq(u.GetColorByEventType("SPELL_DAMAGE",settings),blue)
        T.eq(u.GetColorByUnitType(19,settings),red)
        T.eq(u.GetColorByUnitType(1,settings),u.GetColorByEventType("unknown",settings))
        T.eq(u.GetColorBySchool(nil,settings),blue)
        T.eq(u.GetColorBySchool(32,settings),red)
        T.eq(u.WrapTextInColor("Fire",blue),"|cff007fffFire|r")
        T.eq(CombatLog_Color_ColorStringByEventType("SPELL_DAMAGE",settings),"7f007fff")
        T.eq(CombatLog_Color_ColorStringBySchool(4,settings),"ffff0000")
        T.eq(CombatLog_Color_ColorStringByUnitType(17,settings),"ffff0000")
        local tmp=u.HighlightColor(blue)
        T.eq(tmp.g,.75)
        T.eq(tmp.b,1)
        T.eq(CombatLog_Color_HighlightColorArray(red),tmp)
        T.eq(tmp.g,0)
    end)
    test("combat log util gaps: "..client.." damage modifiers use source order and zero thresholds",function()
        menuClient(true)
        local u=CombatLogUtil
        T.eq(u.GenerateDamageResultString(nil,nil,0,false,false,false,0,nil,nil,-1,0),nil)
        local expected={TEXT_MODE_A_STRING_RESULT_VULNERABILITY:format("2"),TEXT_MODE_A_STRING_RESULT_BLOCK:format("0"),
            TEXT_MODE_A_STRING_RESULT_ABSORB:format("1"),TEXT_MODE_A_STRING_RESULT_GLANCING,TEXT_MODE_A_STRING_RESULT_CRUSHING,
            TEXT_MODE_A_STRING_RESULT_OVERHEALING:format("3"),TEXT_MODE_A_STRING_RESULT_OVERKILLING:format("4"),
            TEXT_MODE_A_STRING_RESULT_OVERENERGIZE:format("5"),TEXT_MODE_A_STRING_RESULT_CRITICAL_SPELL}
        T.eq(CombatLog_String_DamageResultString(-2,0,1,true,true,true,3,nil,77,4,5),table.concat(expected," "))
        T.eq(u.GenerateDamageResultString(0),TEXT_MODE_A_STRING_RESULT_RESIST:format("0"))
        T.eq(u.GetSpellSchoolString(0),STRING_SCHOOL_UNKNOWN)
        T.eq(CombatLog_String_SchoolString(4),C_Spell.GetSchoolString(4))
        T.eq(u.GetPowerTypeString(nil),"")
        T.eq(CombatLog_String_PowerType(0),COMBAT_LOG_POWER_TYPE_STRINGS[0])
        T.eq(u.GetPowerTypeString(999),nil)
        H.stub(_G,"GetUnitPowerBarStringsByID",function(id) return "name","tooltip","cost"..id end)
        T.eq(u.GetPowerTypeString(Enum.PowerType.Alternate,20,7),"cost7")
        local mask=Enum.CombatLogObjectTarget.Raidtarget8
        T.eq(u.GetRaidTargetIcon(mask),COMBATLOG_ICON_RAIDTARGET8)
        T.eq(Blizzard_CombatLog_BitToBraceCode(mask),"{"..RAID_TARGET_8:lower().."}")
        T.eq(u.GetUnitIcon(mask+256,"source"),TEXT_MODE_A_STRING_SOURCE_ICON:format(mask,COMBATLOG_ICON_RAIDTARGET8))
        T.eq(CombatLog_String_GetIcon(mask),TEXT_MODE_A_STRING_DEST_ICON:format(mask,COMBATLOG_ICON_RAIDTARGET8))
        T.eq(u.GetUnitIcon(3),"")
    end)
    test("combat log util gaps: "..client.." event lists and quick buttons select active source and destination filters",function()
        local st=menuClient(true)
        local cfg={name="By source",hasQuickButton=true,quickButtonDisplay={solo=true},settings={showHistory=client=="forever"}}
        Blizzard_CombatLog_InitializeFilters(cfg)
        cfg.filters[1].sourceFlags={["Player-1"]=true}
        cfg.filters[2]={destFlags={["Player-1"]=true}}
        Blizzard_CombatLog_EnableEvent(cfg,"SPELL_DAMAGE","SWING_DAMAGE")
        T.ok(Blizzard_CombatLog_HasEvent(cfg,"MISS","SPELL_DAMAGE"))
        T.eq(cfg.filters[2].eventList.SWING_DAMAGE,true)
        Blizzard_CombatLog_DisableEvent(cfg,"SWING_DAMAGE")
        T.eq(cfg.filters[1].eventList.SWING_DAMAGE,false)
        T.eq(Blizzard_CombatLog_HasEvent(cfg,"SWING_DAMAGE"),nil)
        T.eq(Blizzard_CombatLog_GenerateFullEventList().SPELL_DAMAGE,true)
        local mask=next(COMBATLOG_FLAG_LIST)
        T.eq(Blizzard_CombatLog_GenerateFullFlagList(false)[mask],false)
        st.capi.set({combatLog={entries={{1,"SPELL_DAMAGE",false,"Player-1"},{2,"SWING_DAMAGE",false,"Player-1"},
            {3,"SPELL_DAMAGE",false,"Other","Name",0,0,"Player-1"},{4,"SPELL_DAMAGE",false,"Other"}}}})
        H.stub(_G,"Blizzard_CombatLog_Filters",{currentFilter=1,filters={{},cfg}})
        ChatFrame2:SetWidth(400)
        Blizzard_CombatLog_QuickButton_OnClick(2)
        T.eq(Blizzard_CombatLog_CurrentSettings,cfg)
        if client=="era" then T.eq(C_CombatLog.GetEntryCount(),2)
        else T.eq(#st.capi.get().combatLog.visible,2) end
        T.ok(cfg.onQuickBar)
        T.eq(CombatLogQuickButtonFrameButton1:GetID(),2)
        ChatFrame2:SetWidth(32)
        Blizzard_CombatLog_Update_QuickButtons()
        T.eq(cfg.onQuickBar,false)
        T.ok(CombatLogQuickButtonFrame_CustomAdditionalFilterButton:IsShown())
        SlashCmdList.COMBATLOG()
        T.ok(LoggingCombat())
        SlashCmdList.COMBATLOG()
        T.eq(LoggingCombat(),false)
    end)
    test("combat log util gaps: "..client.." stock selections and temporary unit filters keep original events",function()
        menuClient(true)
        local defaults=Blizzard_CombatLog_Filters.filters
        T.eq(#defaults,2)
        T.eq(CombatLog_Color_ColorStringBySchool(4),"ffff7f00")
        T.eq(defaults[1].filters[1].eventList.SPELL_ENERGIZE,client=="era")
        ChatFrame2:SetWidth(640)
        Blizzard_CombatLog_Update_QuickButtons()
        CombatLogQuickButtonFrameButton2:Click()
        T.eq(Blizzard_CombatLog_CurrentSettings,defaults[2])
        Blizzard_CombatLog_UnitMenuClick("BOTH","Name","Player-2")
        local temp=Blizzard_CombatLog_CurrentSettings
        T.ok(temp.isTemp)
        T.ok(temp.filters[1].destFlags["Player-2"])
        T.ok(temp.filters[2].sourceFlags["Player-2"])
        Blizzard_CombatLog_SpellMenuClick("HIDE",nil,nil,"SPELL_DAMAGE")
        T.eq(temp.filters[1].eventList.SPELL_DAMAGE,false)
        T.eq(defaults[2].filters[1].eventList.SPELL_DAMAGE,true)
        Blizzard_CombatLog_QuickButtonRightClick("REVERT",2)
        T.eq(Blizzard_CombatLog_CurrentSettings,defaults[2])
    end)
    test("combat log util gaps: "..client.." quick frame binds the combat tab and follows visibility",function()
        menuClient(true)
        local bar=CombatLogQuickButtonFrame_Custom
        T.eq(GENERAL_CHAT_DOCK.overflowButton.width,16) -- the XML OnLoad stores it; the stock tab sizing reads it
        ChatFrame2:Hide()
        Blizzard_CombatLog_QuickButtonFrame_OnLoad(bar)
        T.eq(bar:GetParent(),ChatFrame2Tab)
        T.ok(bar:IsEventRegistered("ADDON_LOADED"))
        Blizzard_CombatLog_QuickButtonFrame_OnEvent(bar,"ADDON_LOADED","Blizzard_CombatLog")
        T.eq(Blizzard_CombatLog_CurrentSettings,Blizzard_CombatLog_Filters.filters[1])
        ChatFrame2:Show()
        T.ok(bar:IsShown())
        T.ok(C_CombatLog.AreFilteredEventsEnabled())
        ChatFrame2:Hide()
        T.eq(bar:IsShown(),false)
        T.eq(C_CombatLog.AreFilteredEventsEnabled(),false)
    end)
    test("combat log util gaps: "..client.." history callbacks backfill in chronological order and report progress",function()
        local st=menuClient(true)
        local bar=CombatLogQuickButtonFrame_CustomProgressBar
        T.eq(COMBATLOG,ChatFrame2)
        if client=="era" then
            H.stub(_G,"Blizzard_CombatLog_CurrentSettings",{settings={}})
            local function row(i) return {i,"SWING_DAMAGE",false,"src","Speaker",0,0,"dst","Target",0,0,i} end
            st.capi.set({combatLog={entries={row(1),row(2)},limit=3}})
            Blizzard_CombatLog_Refilter()
            T.eq(COMBATLOG:GetMaxLines(),3)
            T.ok(bar:IsShown())
            T.eq(bar:GetValue(),1)
            CombatLogUpdateFrame:GetScript("OnUpdate")(CombatLogUpdateFrame)
            T.eq(CombatLogUpdateFrame:GetScript("OnUpdate"),nil)
            T.eq(bar:IsShown(),false)
            CombatLog_AddEvent(unpack(row(3)))
            T.eq(COMBATLOG:GetNumMessages(),3)
            for i=1,3 do T.ok(COMBATLOG:GetMessageInfo(i):find(tostring(i),1,true)) end
        else
            local d=CombatLogDriverFrame
            T.ok(d:IsEventRegistered("COMBAT_LOG_MESSAGE"))
            EventRegistry:TriggerEvent("OnCombatLogRefilterStarted")
            T.ok(bar:IsShown())
            d:OnEvent("COMBAT_LOG_MESSAGE_LIMIT_CHANGED",4)
            T.eq(COMBATLOG:GetMaxLines(),4)
            d:OnEvent("COMBAT_LOG_MESSAGE","new",1,0,0,Enum.CombatLogMessageOrder.Newest)
            d:OnEvent("COMBAT_LOG_MESSAGE","old",0,0,1,Enum.CombatLogMessageOrder.Oldest)
            EventRegistry:TriggerEvent("OnCombatLogRefilterUpdate",.75)
            T.eq(bar:GetValue(),.75)
            EventRegistry:TriggerEvent("OnCombatLogRefilterFinished")
            T.eq(bar:IsShown(),false)
            T.eq(COMBATLOG:GetMessageInfo(1),"old")
            T.eq(COMBATLOG:GetMessageInfo(2),"new")
            d:OnEvent("COMBAT_LOG_ENTRIES_CLEARED")
            T.eq(COMBATLOG:GetNumMessages(),0)
        end
    end)
    local function activity()
        local st=menuClient(true)
        H.clock(st)
        local members={}
        for i=1,4 do members[i]={memberID=i,guid="Player-1-"..i,name="Speaker"..i,isLocalPlayer=i==4,portrait=100+i} end
        st.capi.set({voice={communicationMode=Enum.CommunicationMode.PushToTalk,channels={
            {channelType=2,channelID=21,isActive=true,members=members},
            {channelType=3,channelID=22,members={{memberID=1,guid="Player-1-5",name="Other"}}}}}})
        return VoiceActivityManager,st
    end
    test("voice activity gaps: "..client.." speech updates volume and resumes within the release delay",function()
        local m,st=activity()
        local event="VOICE_CHAT_CHANNEL_MEMBER_SPEAKING_STATE_CHANGED"
        T.ok(m:IsEventRegistered(event))
        m:GetScript("OnEvent")(m,event,1,21,true)
        local n=m:GetShowingInternalNotificationForGuid("Player-1-1")
        T.eq(n.Name:GetText(),"Speaker1")
        T.eq(n.Portrait:GetTexture(),101)
        T.eq(n.Volume.Level1:IsShown(),false)
        m:OnEvent("VOICE_CHAT_CHANNEL_MEMBER_ENERGY_CHANGED",1,21,.8)
        T.ok(n.Volume.Level2:IsShown())
        T.eq(n.Volume.Level3:IsShown(),false)
        m:OnEvent(event,1,21,false)
        st.advance(.5)
        m:OnEvent(event,1,21,true)
        st.advance(.6)
        T.eq(m:GetShowingInternalNotificationForGuid("Player-1-1"),n)
        T.eq(m.alertNotificationList.nodeCount,1)
        m:OnEvent(event,1,21,false)
        st.advance(1)
        T.eq(m:GetShowingInternalNotificationForGuid("Player-1-1"),nil)
        T.eq(n:IsShown(),false)
    end)
    test("voice activity gaps: "..client.." push to talk takes priority and releases on key up",function()
        local m,st=activity()
        for i=1,3 do m:ShowNotifications(i,21) end
        local third=m:GetShowingInternalNotificationForGuid("Player-1-3")
        T.ok(third:IsShown())
        m:OnEvent("VOICE_CHAT_CHANNEL_TRANSMIT_CHANGED",21,true)
        local player=m:GetShowingInternalNotificationForGuid("Player-1-4")
        T.eq(m.alertNotificationList.front,player)
        T.eq(player:GetHeight(),43)
        T.eq(player:GetAlertSystem().anchorPriority,20)
        T.eq(third:IsShown(),false)
        m:OnVoiceChannelMemberSpeakingStateChanged(4,21,false)
        st.advance(2)
        T.ok(player:IsShown())
        m:OnEvent("VOICE_CHAT_CHANNEL_TRANSMIT_CHANGED",21,false)
        T.eq(player:IsShown(),false)
        T.ok(third:IsShown())
        m:ShowNotifications(1,22)
        m:OnEvent("VOICE_CHAT_CHANNEL_DEACTIVATED",21)
        T.eq(m.alertNotificationList.nodeCount,1)
        T.ok(m:MemberHasExistingNotification(1,22))
        m:OnEvent("VOICE_CHAT_CHANNEL_REMOVED",22)
        T.eq(m.alertNotificationList.nodeCount,0)
    end)
    test("voice activity gaps: "..client.." roster subscriptions filter channels and detach recycled rows",function()
        local m=activity()
        local row=CreateFrame("Frame")
        local notices={}
        local function subscribe(channel)
            m:RegisterFrameForVoiceActivityNotifications(row,"Player-1-1",channel,"VoiceActivityNotificationRosterTemplate","Button",
                function(owner,n) T.eq(owner,row) n:SetParent(row) n:Show() notices[#notices+1]=n end)
        end
        subscribe(22)
        m:ShowNotifications(1,21)
        T.eq(#notices,0)
        subscribe(21)
        T.eq(#notices,1)
        local icon=notices[1]
        T.eq(icon:IsAnAlert(),false)
        m:OnVoiceChatChannelMemberEnergyChanged(1,21,.9)
        T.ok(icon.Volume.Level3:IsShown())
        m:UnregisterFrameForVoiceActivityNotifications(row)
        T.eq(icon:IsShown(),false)
        T.ok(m:MemberHasExistingNotification(1,21))
        m:OnEvent("VOICE_CHAT_CHANNEL_MEMBER_REMOVED",1,21)
        m:ShowNotifications(1,21)
        T.eq(#notices,1)
    end)
    test("voice button gaps: "..client.." headset follows matching streams, pending dots and connection failures",function()
        local st=menuClient(true)
        local kind,status=Enum.ChatChannelType.Communities,Enum.VoiceChatStatusCode
        st.capi.set({voice={enabled=true,channels={{channelType=kind,clubId=4,streamId=8,channelID=22}}}})
        local h=CreateFrame("Frame",nil,UIParent,"VoiceChatHeadsetTemplate")
        local b,dots=h.Button,h.PendingDots.PendingAnim
        T.ok(b:IsEventRegistered("VOICE_CHAT_CHANNEL_JOINED"))
        h:SetCommunityInfo(4,{streamId=7,name="Hall"})
        T.eq(b:GetChannelName(),"Hall")
        b:OnEvent("VOICE_CHAT_PENDING_CHANNEL_JOIN_STATE",kind,4,7,true)
        T.ok(dots:IsPlaying())
        b:OnEvent("VOICE_CHAT_CHANNEL_JOINED",status.Success,22,kind,4,8)
        T.eq(b:GetVoiceChannel(),nil)
        b:OnEvent("VOICE_CHAT_PENDING_CHANNEL_JOIN_STATE",Enum.ChatChannelType.None,nil,nil,false)
        T.eq(dots:IsPlaying(),false)
        h:SetCommunityInfo(4,{streamId=8,name="Lobby"})
        T.eq(h.Transcription.Button:GetVoiceChannelID(),22)
        local clicked
        h:SetOnClickCallback(function(self) clicked=self end)
        b:Click()
        T.eq(clicked,b)
        T.eq(C_VoiceChat.GetActiveChannelID(),22)
        b:OnEvent("VOICE_CHAT_CHANNEL_ACTIVATED",22)
        T.ok(b:IsVoiceActive())
        b:OnEvent("VOICE_CHAT_ERROR",0,status.Disabled)
        T.eq(b:GetVoiceChannelID(),22)
        b:OnEvent("VOICE_CHAT_ERROR",0,status.ProxyConnectionTimeOut)
        T.eq(b:GetVoiceChannelID(),nil)
        T.eq(h.Transcription.Button:GetVoiceChannelID(),nil)
    end)
    test("voice button gaps: "..client.." stock community headset routes events to its transcription button",function()
        local st=menuClient(true)
        local kind=Enum.ChatChannelType.Communities
        st.capi.set({voice={transcriptionAllowed=true,channels={{channelType=kind,channelID=91,clubId=1,streamId=3}}}})
        SetCVar("speechToText","1")
        local h=CommunitiesFrame.VoiceChatHeadset
        h.Button:SetCommunityInfo(1,{streamId=3,name="Battle"})
        local t=h.Transcription.Button
        T.eq(t:GetVoiceChannelID(),91)
        T.eq(t:IsShown(),false)
        t:GetScript("OnEvent")(t,"VOICE_CHAT_CHANNEL_ACTIVATED",91)
        T.ok(t:IsShown())
        h.Button:GetScript("OnEvent")(h.Button,"VOICE_CHAT_CHANNEL_REMOVED",91)
        T.eq(t:GetVoiceChannelID(),nil)
        T.eq(t:IsShown(),false)
    end)
    test("voice button gaps: "..client.." transcription waits for confirmation and stops when disabled",function()
        local st=menuClient(true)
        st.capi.set({voice={transcriptionAllowed=true,channels={{channelType=2,channelID=19,isActive=true}}}})
        SetCVar("speechToText","1")
        local t=CreateFrame("Frame",nil,UIParent,"VoiceChatTranscriptionTemplate")
        local b=t.Button
        t:SetVoiceChannel(C_VoiceChat.GetChannel(19))
        T.ok(b:IsShown())
        b:Click()
        T.ok(C_VoiceChat.GetChannel(19).isTranscribing)
        T.ok(t.PendingDots.PendingAnim:IsPlaying())
        b:OnEvent("VOICE_CHAT_CHANNEL_TRANSCRIBING_CHANGED",20,true)
        T.ok(t.PendingDots.PendingAnim:IsPlaying())
        b:OnEvent("VOICE_CHAT_CHANNEL_TRANSCRIBING_CHANGED",19,true)
        T.ok(b:IsTranscriptionActive())
        T.eq(t.PendingDots.PendingAnim:IsPlaying(),false)
        SetCVar("speechToText","0")
        b:OnEvent("CVAR_UPDATE","speechToText")
        T.eq(b:IsShown(),false)
        T.eq(C_VoiceChat.GetChannel(19).isTranscribing,false)
    end)
    test("voice button gaps: "..client.." join requests distinguish login from another pending channel",function()
        menuClient(true)
        local h=CreateFrame("Frame",nil,UIParent,"VoiceChatHeadsetTemplate")
        local calls=0
        H.stub(ChannelFrame,"TryJoinVoiceChannelByType",function(_,kind,activate)
            T.eq(kind,Enum.ChatChannelType.PrivateParty)
            T.ok(activate)
            calls=calls+1
            return false
        end)
        h:SetChannelType(Enum.ChatChannelType.PrivateParty)
        h.Button:Click()
        T.eq(calls,1)
        T.eq(h.PendingDots.PendingAnim:IsPlaying(),client=="forever")
        if client=="forever" then
            H.stub(ChannelFrame,"IsVoiceChannelRequestInProgress",function() return true end)
            h.Button:Click()
            T.eq(calls,1)
            EventRegistry:TriggerEvent("ChannelFrame.VoiceChannelRequestCompleted")
            T.eq(h.PendingDots.PendingAnim:IsPlaying(),false)
            H.stub(C_SocialRestrictions,"IsAgeVerificationRestricted",function() return true end)
            h.Button:Update()
            T.ok(h.Button:IsShown())
            T.eq(h.Button:IsEnabled(),false)
        end
    end)
    test("channel frame gaps: " .. client .. " stock list refresh keeps selection and renders text roster", function()
        local st = menuClient(true)
        st.character.set({ channels={{name="Blue"}, {name="Red", roster={{name="Scout",guid="Player-1-12",moderator=true}}}} })
        local f = ChannelFrame
        f:Hide()
        f:Show()
        T.eq(f:IsEventRegistered("CHANNEL_UI_UPDATE"),true)
        f:Update()
        local list, roster = f:GetList(), f:GetRoster()
        T.eq(list:GetSelectedChannelButton():GetChannelName(),"Blue")
        local red = list:GetButtonForName("Red")
        T.ok(red.Text:GetText():find("2. Red",1,true))
        red:Click()
        T.eq(list:GetSelectedChannelButton(),red)
        f:Update()
        T.eq(roster.ChannelName:GetText(),"Red")
        T.eq(roster.count,1)
        local row
        if client=="era" then
            row=roster.ScrollFrame.buttons[1]
        else
            row=CreateFrame("Button",nil,CreateFrame("Frame",nil,roster.ScrollBox),"ChannelRosterButtonTemplate")
            roster.updateChannelRosterEntryFn(roster.opaqueChannel,1,roster.voiceChannelID,row)
        end
        T.eq(row:GetMemberName(),"Scout")
        T.eq(row:IsMemberModerator(),true)
        f:OnEvent("CHANNEL_UI_UPDATE")
        f:Update()
        T.eq(list:GetSelectedChannelButton():GetChannelID(),2)
        f:Hide()
        T.eq(f:IsEventRegistered("CHANNEL_UI_UPDATE"),false)
        T.eq(roster:IsEventRegistered("UNIT_CONNECTION"),false)
    end)
    test("channel frame gaps: " .. client .. " community headers collapse and stream focus releases on hide", function()
        local st = menuClient(true)
        st.character.set({channels={{name="Trade"}}, social={clubsEnabled=true, clubs={
            {clubId=17, name="Guild", clubType=Enum.ClubType.Guild, streams={{streamId=4,name="General",memberIds={5}}},
                members={{memberId=5,role=Enum.ClubRoleIdentifier.Owner,name="Aria",guid="Player-1-1",presence=Enum.ClubMemberPresence.Online}}}
        }}})
        local f = ChannelFrame
        f:Hide()
        f:Show()
        f:Update()
        local list = f:GetList()
        T.eq(list.buttons[1]:IsHeader(),true)
        local stream = list:GetButtonForCommunityStream(17,4)
        T.eq(stream:GetChannelName(),"General")
        T.eq(stream:ChannelSupportsVoice(),true)
        stream:Click()
        f:GetRoster():Update()
        T.eq(f.focusedClubId,17)
        T.eq(f:GetRoster().count,1)
        list.buttons[1]:Click()
        T.eq(list:GetButtonForCommunityStream(17,4),nil)
        T.eq(list:GetSelectedChannelButton():GetChannelName(),"Trade")
        f:Hide()
        T.eq(f.focusedClubId,nil)
    end)
    test("channel frame gaps: " .. client .. " login queues voice commands and clears failed requests", function()
        menuClient(true)
        local f, calls = ChannelFrame, 0
        local status = Enum.VoiceChatStatusCode
        H.stub(C_VoiceChat,"IsLoggedIn",function() return false end)
        H.stub(C_VoiceChat,"Login",function() return status.OperationPending end)
        local function command() calls=calls+1 end
        f:TryExecuteCommand(command)
        f:TryExecuteCommand(command)
        T.eq(calls,0)
        T.eq(#f.queuedVoiceChannelCommands,client=="era" and 2 or 1)
        f:OnEvent("VOICE_CHAT_LOGIN",status.Success)
        T.eq(calls,client=="era" and 2 or 1)
        T.eq(f.queuedVoiceChannelCommands,nil)
        f:TryExecuteCommand(command)
        f:OnEvent("VOICE_CHAT_LOGIN",status.OperationPending)
        T.eq(f.queuedVoiceChannelCommands,nil)
        T.eq(calls,client=="era" and 2 or 1)
    end)
    test("chat config gaps: " .. client .. " subscriptions follow the selected window across every message panel", function()
        menuClient(true)
        CURRENT_CHAT_FRAME_ID = 4
        for _, list in ipairs({ CHAT_CONFIG_CHAT_LEFT, CHAT_CONFIG_CHAT_CREATURE_LEFT,
            CHAT_CONFIG_OTHER_COMBAT, CHAT_CONFIG_OTHER_PVP, CHAT_CONFIG_OTHER_SYSTEM }) do
            local row = list[1]
            local group = list == CHAT_CONFIG_OTHER_PVP and "BG_HORDE" or row.type
            T.eq(row.checked(), false)
            row.func(nil, true)
            T.eq(row.checked(), true)
            T.eq(GetChatWindowMessages(4), group)
            T.ok(ChatFrame4:IsEventRegistered(ChatTypeGroup[group][1]))
            CURRENT_CHAT_FRAME_ID = 5
            T.eq(row.checked(), false)
            CURRENT_CHAT_FRAME_ID = 4
            row.func(nil, false)
            T.eq(row.checked(), false)
            T.eq(select("#", GetChatWindowMessages(4)), 0)
        end
        local voice = CHAT_CONFIG_CHAT_LEFT[#CHAT_CONFIG_CHAT_LEFT]
        T.eq(voice.type, "VOICE_TEXT")
        voice.func(nil, true)
        T.ok(ChatFrame4:IsEventRegistered("VOICE_CHAT_CHANNEL_TRANSCRIBING_CHANGED"))
        voice.func(nil, false)
        T.eq(ChatFrame4:IsEventRegistered("VOICE_CHAT_CHANNEL_TRANSCRIBING_CHANGED"), false)
    end)
    test("chat config gaps: " .. client .. " stock chat checkbox, color and account restrictions", function()
        local st = menuClient(true)
        CURRENT_CHAT_FRAME_ID = 4
        local panel = ChatConfigFrame
        ChatConfigChatSettings_OnShow()
        local button = ChatConfigChatSettingsLeftCheckbox1Check
        T.eq(button:GetChecked(), false)
        button:Click()
        T.eq(GetChatWindowMessages(4), "SAY")
        CURRENT_CHAT_FRAME_ID = 5
        ChatConfigChatSettings_OnShow()
        T.eq(button:GetChecked(), false)
        local r, g, b, group = GetMessageTypeColor("SAY")
        T.eq(group, ChatTypeGroup.SAY)
        T.same({r,g,b}, {ChatTypeInfo.SAY.r, ChatTypeInfo.SAY.g, ChatTypeInfo.SAY.b})
        st.capi.set({social={canReceive=false}})
        T.eq(CHAT_CONFIG_CHAT_LEFT[1].disabled(), client=="forever")
        st.capi.set({social={disabled=true}})
        ChatConfigFrame_ReplaceChatConfigLeftTooltips(true)
        ChatConfigChatSettings_OnShow()
        T.eq(button:IsEnabled(), false)
        T.eq(button.tooltip, RESTRICT_CHAT_CONFIG_TOOLTIP:format(RESTRICT_CHAT_CONFIG_ENABLE))
        ChatConfigFrame_ReplaceChatConfigLeftTooltips(false)
        T.eq(CHAT_CONFIG_CHAT_LEFT[1].tooltip, nil)
        T.eq(panel.DefaultButton:IsShown(), true)
    end)
    test("chat config gaps: " .. client .. " channel holes, current subscriptions and separate speech settings", function()
        local st = menuClient(true)
        CURRENT_CHAT_FRAME_ID = 4
        st.character.set({channels={{name="Blue"},{name="Red"}}})
        CreateChatChannelList(ChatConfigChannelSettings, 1, "Blue", false, 3, "Red", false)
        local channels = CHAT_CONFIG_CHANNEL_LIST
        T.eq(channels[2].isBlank, true)
        T.eq(channels[3].type, "CHANNEL3")
        local button = CreateFrame("CheckButton")
        button:SetID(3)
        channels[3].func(button, true)
        T.ok(ChatFrame4:ContainsChannel("Red"))
        CreateChatTextToSpeechChannelList(ChatConfigTextToSpeechChannelSettings, 1, "Blue", false, 3, "Red", false)
        T.eq(CHAT_CONFIG_TEXT_TO_SPEECH_CHANNEL_LIST[2].isBlank, true)
        CHAT_CONFIG_TEXT_TO_SPEECH_CHANNEL_LIST[3].func(button, true)
        local info = C_ChatInfo.GetChannelInfoFromIdentifier("Red")
        T.eq(C_TTSSettings.GetChannelEnabled(info), true)
        channels[3].func(button, false)
        T.eq(ChatFrame4:ContainsChannel("Red"), false)
        T.eq(C_TTSSettings.GetChannelEnabled(info), true)
    end)
    test("chat config gaps: " .. client .. " channel moves refresh visible rows and preserve boundary order", function()
        local st = menuClient(true)
        CURRENT_CHAT_FRAME_ID = 4
        local panel = ChatConfigFrame
        st.character.set({channels={{name="Blue"},{name="Red"}}})
        ChatConfigChannelSettings_OnShow()
        T.eq(CHAT_CONFIG_CHANNEL_LIST[1].channelName, "Blue")
        ChatConfigChannelSettings_MoveChannelUp(1)
        T.eq(CHAT_CONFIG_CHANNEL_LIST[1].channelName, "Blue")
        ChatConfigChannelSettings_MoveChannelDown(1)
        T.eq(CHAT_CONFIG_CHANNEL_LIST[1].channelName, "Red")
        T.eq(ChatConfigChannelSettingsLeftCheckbox1CheckText:GetText(), "1.Red")
        ChatConfigChannelSettings_MoveChannelDown(2)
        T.eq(CHAT_CONFIG_CHANNEL_LIST[2].channelName, "Blue")
        ChatConfigChannelSettings_MoveChannelUp(2)
        T.eq(CHAT_CONFIG_CHANNEL_LIST[1].channelName, "Blue")
        ChatConfigTextToSpeechChannelSettings_OnShow()
        T.eq(panel.DefaultButton:IsShown(), false)
        T.eq(TextToSpeechDefaultButton:IsShown(), true)
        ChatConfigOtherSettings_OnShow()
        T.eq(panel.DefaultButton:IsShown(), true)
        if client=="forever" then
            T.eq(ChatConfigOtherSettingsAdditionalColorsSwatch1ColorSwatch.type, CHAT_CONFIG_ADDITIONAL_COLORS[1].type)
        end
    end)
    local loadLabel="load system gaps: "..client.." "
    local function picker()
        menuClient(true)
        local p=CreateFrame("Frame",nil,UIParent,"DropdownLoadSystemTemplate")
        T.eq(p:IsSelectionIDValidAndEnabled(47),true)
        p:SetMenuTag("Layout")
        p:SetDropdownDefaultText("Choose")
        local ids={12,23,34}
        p:SetSelectionEnabled(function(id,user) return id~=23 or not user end)
        p:SetSelectionOptions(ids,function(id) return "Layout "..id end)
        ids[1]=0
        return p,p:GetDropdown()
    end
    test(loadLabel.."menu selection, disabled rows, last selection and internal changes",function()
        local p,d=picker()
        local seen={}
        p:SetLoadCallback(function(id,user) seen[#seen+1]={id,user} end)
        T.eq(p:GetDefaultSelectionID(),12)
        T.eq(p:IsSelectionIDValid(0),false)
        T.eq(p:IsSelectionIDValidAndEnabled(23),true)
        local root=d:GetMenuDescription()
        T.eq(root:GetTag(),"Layout")
        T.eq(root.elements[2]:IsEnabled(),false)
        T.eq(d:Pick(2),false)
        p:SetSelectionID(12,false)
        T.ok(d:Pick(3))
        T.eq(p:GetSelectionID(),34)
        p:ClearSelection()
        T.eq(p:GetSelectionID(),nil)
        T.eq(p:GetLastValidSelectionID(),34)
        T.eq(p:GetDefaultSelectionID(),34)
        p:SetSelectionEnabled(function(id) return id==23 end)
        T.eq(p:GetDefaultSelectionID(),nil)
        p:SetSelectionIDInternal(23)
        T.same(seen,{{12,false},{34,true}})
        p:SetEnabledState(false)
        T.eq(d:IsEnabled(),false)
    end)
    test(loadLabel.."sentinel fallback, nested actions and deferred create",function()
        local p,d=picker()
        p:SetSelectionID(34)
        local calls,sub,accept=0
        p:SetLoadCallback(function() calls=calls+1 end)
        p:AddSentinelValue({text="Restore",callback=function(id,owner) T.eq(owner,p);T.eq(id,34) end})
        p:AddSentinelValue({text="Actions",sentinelInfos={{text="Save",callback=function() sub=true end}}})
        p:ClearSelection()
        T.ok(d:Pick("Restore"))
        T.eq(p:GetSelectionID(),34)
        T.eq(calls,0)
        d:GetMenuDescription().elements[5].elements[1]:Pick(MenuInputContext.MouseButton)
        T.eq(sub,true)
        p:SetNewEntryCallbackCustomPopup(function(name) return name=="New" and 45 or nil end,"Add",
            {ShowDialog=function(_,cb) accept=cb end})
        T.ok(d:Pick("Add"))
        accept("")
        accept("Bad")
        T.eq(calls,0)
        accept("New")
        T.eq(calls,1)
        T.eq(p:GetSelectionID(),45)
        T.eq(p:IsSelectionIDValid(45),true)
    end)
    test(loadLabel.."generic name popup waits for Enter and honors disabled actions",function()
        local p,d=picker()
        local disabled=true
        p:SetNewEntryCallback(function(name) return name=="Fourth" and 45 end,"Add","Enter name",function() return disabled,"Full" end)
        T.eq(d:Pick("Add"),false)
        disabled=false
        T.ok(d:Pick("Add"))
        local _,dlg=StaticPopup_Visible("GENERIC_INPUT_BOX")
        T.eq(dlg:GetText(),"Enter name")
        T.eq(p:IsSelectionIDValid(45),false)
        local e=dlg:GetEditBox()
        e:SetText("Fourth")
        e:GetScript("OnEnterPressed")(e)
        T.eq(p:GetSelectionID(),45)
    end)
    test(loadLabel.."live menu exposes the gear only on editable entries",function()
        local p,d=picker()
        local edited
        p:SetSelectionID(12)
        p:SetEditEntryCallback(function(id) edited=id end,"Edit",function(id) return id==34 end)
        d:OpenMenu()
        local rows=Menu.GetManager():GetOpenMenu().rows
        T.eq(rows[1].leftTexture1:IsShown(),false)
        T.eq(rows[1].fontString:GetHeight(),16)
        T.eq(rows[1].fontString:GetText(),"Layout 12")
        local function gear(row)
            for _,child in ipairs({row:GetChildren()}) do
                if child:GetScript("OnClick") then return child end
            end
        end
        T.eq(gear(rows[1]),nil)
        gear(rows[3]):Click()
        T.eq(edited,34)
        T.eq(Menu.GetManager():GetOpenMenu(),nil)
    end)
    test(loadLabel.."saved sets isolate keys and preserve single versus list answers",function()
        menuClient(true)
        local s=SavedSetsUtil
        T.eq(SavedSet_IsLoaded(),true)
        T.eq(SavedSet_HasAny(),false)
        T.eq(SavedSet_Check(8),nil)
        T.eq(SavedSet_Check({}),true)
        SavedSet_Set({8,9})
        T.eq(SavedSet_Check(8),true)
        T.eq(SavedSet_Check({8,10}),false)
        T.eq(SavedSet_HasAny(),true)
        s.Set("Other",10)
        s.Empty("Other")
        T.eq(s.HasAny("Other"),false)
        T.eq(SavedSet_Check({8,9}),true)
        local called=0
        T.eq(s.ContinueOnLoad(function() called=called+1 end),true)
        T.eq(called,1)
    end)
    test(loadLabel.."saved set callbacks queue before variables load and run once",function()
        T.finally(H.snapshot())
        local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,
            level8=true,level9=true,loggedIn=false,uiSource=H.uiSourceDir(client)})
        local s,log=SavedSetsUtil,{}
        T.eq(s.IsLoaded(),false)
        T.eq(s.HasAny("Other"),true)
        T.eq(s.Check("Other",43),true)
        local deferred
        H.stub(s,"MarkSeen",function(key,id) deferred={key,id} end)
        s.Set("Other",42)
        T.eq(deferred,nil)
        T.eq(s.ContinueOnLoad(function() log[#log+1]=s.IsLoaded();s.Set("Other",43) end),false)
        s.Empty("Other")
        s.ContinueOnLoad(function() log[#log+1]=s.HasAny("Other") end)
        T.eq(#log,0)
        st.variablesLoaded()
        st.variablesLoaded()
        T.same(log,{true,false})
        T.same(deferred,{"Other",42})
    end)
    test("dropdown button gaps: " .. client .. " recursive navigation ignores disabled and excluded radios", function()
        menuClient(true)
        local d = CreateFrame("DropdownButton", nil, UIParent)
        local value, context, updates = 2, nil, 0
        local function read(id) return id == value end
        local function write(id, input) value, context = id, input.context end
        d:RegisterCallback(DropdownButtonMixin.Event.OnUpdate, function(_, prev, nextRow, selected)
            updates = updates + 1
            d.prev, d.nextRow, d.selected = prev, nextRow, selected
        end, d)
        d:SetupMenu(function(_, root)
            root:CreateRadio("One", read, write, 1)
            local group = root:CreateButton("Group")
            group:CreateRadio("Two", read, write, 2)
            group:CreateRadio("Disabled", read, write, 3):SetEnabled(false)
            group:CreateRadio("Ignored", read, write, 4):SetSelectionIgnored()
            root:CreateRadio("Five", read, write, 5)
        end)
        local prev, nextRow, selected = d:CollectSelectionData()
        T.eq(prev:GetData(), 1)
        T.eq(nextRow:GetData(), 5)
        T.eq(#selected, 1)
        T.eq(d.selected[1], selected[1])
        T.eq(d.prev, prev)
        T.eq(d.nextRow, nextRow)
        T.eq(d:HasAnyRadioDescriptions(), true)
        if client == "forever" then T.eq(d:HasOnlyRadioDescriptions(), true) end
        d:GetMenuDescription():CreateCheckbox("Check", function() return true end, function() end)
        T.eq(updates, 2)
        if client == "forever" then T.eq(d:HasOnlyRadioDescriptions(), false) end
        d:Rotate(true)
        T.eq(value, 5)
        T.eq(context, MenuInputContext.MouseWheel)
        d:Increment()
        T.eq(value, 5)
        d:Rotate(false)
        T.eq(value, 2)
    end)
    test("dropdown button gaps: " .. client .. " registration refreshes an open menu without closing it", function()
        menuClient(true)
        local d, calls = CreateFrame("DropdownButton", nil, UIParent), 0
        d:SetWidth(123)
        d:EnableRegenerateOnResponse()
        d:SetupMenu(function(_, root)
            calls = calls + 1
            root:CreateCheckbox("Toggle " .. calls, function() return false end, function() end)
        end)
        T.eq(d:GetMenuDescription():GetMinimumWidth(), 123)
        d:SetMenuOpen(true)
        local menu = Menu.GetManager():GetOpenMenu()
        T.eq(calls, 2)
        local oldRow = menu.rows[1]
        oldRow:Click()
        T.eq(calls, 3)
        T.eq(menu, Menu.GetManager():GetOpenMenu())
        T.eq(menu.description, d:GetMenuDescription())
        T.eq(menu.rows[1].description.text, "Toggle 3")
        T.eq(oldRow:IsShown(), false)
        d:ClearMenuState()
        T.eq(d:IsMenuOpen(), false)
        T.eq(d:HasElements(), false)
        T.eq(d:GetMenuDescription(), nil)
        T.eq(d.menuGenerator, nil)
    end)
    test("dropdown button gaps: " .. client .. " intrinsic mouse scripts, wheel throttle and sibling routing", function()
        menuClient(true)
        local parent = CreateFrame("Frame")
        local d, value = CreateFrame("DropdownButton", nil, parent), 1
        parent.Drop = d
        local proxy = Mixin(CreateFrame("Button", nil, parent), DropdownButtonProxyMixin)
        proxy.routeToSibling = "Drop"
        d:SetupMenu(function(_, root)
            for i = 1, 3 do
                root:CreateRadio(tostring(i), function(id) return id == value end, function(id) value = id end, i)
            end
        end)
        T.eq(proxy:GetRouteSibling(), d)
        T.eq(d:HandlesGlobalMouseEvent("RightButton", "GLOBAL_MOUSE_DOWN"), false)
        T.eq(proxy:HandlesGlobalMouseEvent("LeftButton", "GLOBAL_MOUSE_DOWN"), true)
        local wheel = d:GetScript("OnMouseWheel")
        wheel(d, -1)
        wheel(d, -1)
        T.eq(value, 2)
        d:GetScript("OnUpdate")(d)
        wheel(d, -1)
        T.eq(value, 3)
        d.canOpenOnEnter = true
        proxy:OnEnter()
        T.eq(d:IsMenuOpen(), true)
        proxy:OnMouseDown("LeftButton")
        T.eq(d:IsMenuOpen(), false)
        d:Disable()
        d:GetScript("OnMouseDown")(d, "LeftButton")
        T.eq(d:IsMenuOpen(), false)
    end)
    test("menu gaps: " .. client .. " dropdown regenerates tags and closes through manager", function()
        menuClient()
        local dd, manager = CreateFrame("DropdownButton", nil, UIParent), Menu.GetManager()
        local value = 1
        dd:SetupMenu(function(_, root)
            root:SetTag("CT_DROPDOWN", value)
            root:CreateButton("Value " .. value, function() end)
        end)
        local registration = Menu.ModifyMenu("CT_DROPDOWN", function(_, root, n) root:CreateTitle("Added " .. n) end)
        T.eq(dd:GetMenuDescription().elements[2].text, "Added 1")
        value = 2
        dd:OpenMenu()
        T.same(Menu.GetOpenMenuTags(), { "CT_DROPDOWN" })
        T.eq(manager:GetOpenMenu():GetOwnerRegion(), dd)
        T.eq(dd:GetMenuDescription().elements[2].text, "Added 2")
        T.ok(manager:HandleESC())
        T.eq(dd:IsMenuOpen(), false)
        registration:Unregister()
        dd:OpenMenu()
        T.eq(#dd:GetMenuDescription().elements, 1)
        dd:CloseMenu()
        T.eq(manager:IsAnyMenuOpen(), false)
    end)
    test("menu gaps: " .. client .. " utility controls preserve anchors, texture, click and initializers", function()
        menuClient()
        local owner = CreateFrame("Frame", nil, UIParent)
        local M, V = MenuTemplates, MenuVariants
        local clicked, initialized = 0
        local menu = MenuUtil.CreateContextMenu(owner, function(_, root)
            root:Insert(M.CreateFrame(function(frame, desc)
                initialized = desc:GetData()
                local gear = M.AttachAutoHideGearButton(frame)
                M.SetUtilityButtonClickHandler(gear, function() clicked = clicked + 1 end)
                M.SetUtilityButtonAnchor(gear, V.CancelButtonAnchor, frame, 5, -1)
                owner.gear, owner.row = gear, frame
            end, 17))
        end)
        T.eq(initialized, 17)
        local gear, row = owner.gear, owner.row
        T.eq(gear:IsShown(), false)
        row:OnEnter()
        T.ok(gear:IsShown())
        local point, relative, rp, x, y = gear:GetPoint()
        T.eq(relative, row)
        T.same({point, rp, x, y}, client == "era" and {"RIGHT", "LEFT", -3, 0} or {"RIGHT", "LEFT", 2, -1})
        gear:GetScript("OnClick")(gear, "RightButton")
        gear:GetScript("OnClick")(gear, "LeftButton")
        T.eq(clicked, 1)
        row:OnLeave()
        T.eq(gear:IsShown(), false)
        T.eq(V.GetCheckboxCheckSoundKit(), SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
        T.eq(V.GetDropdownCloseSoundKit(), SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
        menu:Close()
        T.eq(Menu.GetManager():IsAnyMenuOpen(), false)
    end)
    test("menu gaps: " .. client .. " templates render selection, hierarchy and optional search", function()
        local st = menuClient()
        local failures = {}
        st.onUIFailure = function(key) failures[#failures + 1] = key end
        local M, selected = MenuTemplates, true
        local menu = MenuUtil.CreateContextMenu(UIParent, function(_, root)
            root:CreateTitle("Title")
            root:CreateDivider()
            root:CreateSpacer(19)
            root:Insert(M.CreateCheckbox("Check", function() return selected end, function() selected = not selected end))
            root:CreateRadio("Choice", function() return true end, function() end)
            if client == "forever" then root:CreateSearchEntry("Find", function() end) end
        end)
        local rows = menu.rows
        T.eq(rows[1].fontString:GetText(), "Title")
        T.eq(rows[2].divider:GetHeight(), 13)
        T.eq(rows[3]:GetHeight(), 19)
        T.eq(rows[4].fontString:GetText(), "Check")
        if client == "forever" then
            T.ok(rows[4].leftTexture2)
            T.ok(rows[5].leftTexture2)
            T.eq(rows[6].fontString:GetText(), "Find")
        else
            T.eq(rows[4].leftTexture1:GetWidth(), 20)
        end
        rows[4]:GetScript("OnClick")(rows[4], "LeftButton")
        T.eq(selected, false)
        T.eq(rows[4].leftTexture2, nil)
        local frame = CreateFrame("Frame", nil, UIParent)
        local text = frame:CreateFontString()
        text:SetTextColor(.31, .32, .33, 1)
        M.RecurseSetupFontString(frame)
        M.SetHierarchyEnabled(frame, false)
        T.eq(text:GetTextColor(), W.widgetColor(DISABLED_FONT_COLOR:GetRGB())[1])
        M.SetHierarchyEnabled(frame, true)
        T.eq(text:GetTextColor(), 79/255)
        T.same(failures, {})
    end)
end

for _, client in ipairs({ "era", "forever" }) do
    local function linkClient()
        T.finally(H.snapshot())
        return H.stubClient({ client = assert(H.clientSurface(client, ".")), widgets = true, gameData = true,
            level8 = true, level9 = true, uiSource = H.uiSourceDir(client) })
    end
    test("item ref: " .. client .. " measured Hearthstone panel and client-specific repeat", function()
        local st = linkClient()
        local failures = {}
        st.onUIFailure = function(path) failures[#failures + 1] = path end
        st.character.state().player.bindLocation = "Example Inn"
        local tip, link = ItemRefTooltip, "item:6948::::::::1:::::::"
        local text = "|cffffffff|H" .. link .. "|h[Hearthstone]|h|r"
        T.eq(tip:IsShown(), false)
        SetItemRef(link, text, "LeftButton")
        T.ok(tip:IsShown())
        T.eq(tip:GetOwner(), UIParent)
        T.eq(tip:GetNumPoints(), 1)
        local point, _, _, x, y = tip:GetPoint()
        T.same({point, x, y}, {"BOTTOM", 0, 80})
        T.eq(tip:NumLines(), 4)
        T.eq(ItemRefTooltipTextLeft1:GetText(), "Hearthstone")
        T.ok(ItemRefTooltipTextLeft4:GetText():find("Example Inn", 1, true))
        T.eq(tip:GetItem(), "Hearthstone")
        if client == "forever" then
            tip:RefreshData()
            T.ok(tip:IsShown())
        end
        SetItemRef(link, text, "LeftButton")
        T.eq(tip:IsShown(), client == "era")
        st.character.state().bags[0].slots[2] = { id = 730001, name = "Other", tooltip = { "Fixture" } }
        SetItemRef("item:730001")
        T.ok(tip:IsShown())
        T.eq(tip:GetItem(), "Other")
        T.eq(tip:NumLines(), 2)
        T.eq(ItemRefTooltipTextLeft2:GetText(), "Fixture")
        tip:Hide()
        SetItemRef("item:730001")
        T.ok(tip:IsShown())
        T.ok(tip:IsOwned(UIParent))
        T.eq(tip:GetNumPoints(), 1)
        T.same(failures, {})
    end)
    test("item ref: " .. client .. " registered handlers and modified links suppress display", function()
        linkClient()
        local got
        LinkUtil.RegisterLinkHandler("ctprobe", function(link, text, info, context)
            got = { link, text, info.options, context.button, context.frame == ChatFrame1 }
        end)
        SetItemRef("ctprobe:42", "Example", "MiddleButton", ChatFrame1)
        T.same(got, { "ctprobe:42", "Example", "42", "MiddleButton", true })
        T.eq(ItemRefTooltip:IsShown(), false)
        H.stub(_G, "IsModifiedClick", function() return true end)
        H.stub(_G, "HandleModifiedItemClick", function(text) got = text end)
        local quest = "|Hquest:12|h[Quest]|h"
        SetItemRef("quest:12", quest, "LeftButton")
        T.eq(got, "|cffffff00" .. quest .. "|r")
        T.eq(GetFixedLink(got), got)
        T.eq(GetFixedLink(quest, 2), ITEM_QUALITY_COLORS[2].hex .. quest .. "|r")
        T.eq(ItemRefTooltip:IsShown(), false)
    end)
end

for _, toc in ipairs({ERA, FOREVER}) do
    test("settings options: " .. toc .. " slider bounds, rate and label formatters", function()
        T.eq(ok(9, function()
            local defaults = Settings.CreateSliderOptions()
            local options = Settings.CreateSliderOptions(-1, 2, 0.25)
            assert(options.steps == 12 and defaults.steps == 100)
            local double = function(v) return v * 2 end
            options:SetLabelFormatter(1, double)
            options:SetLabelFormatter(2, "end")
            options:SetLabelFormatter(3)
            assert(options.formatters[1] == double and defaults.formatters == nil)
            SettingsSliderOptionsMixin.SetLabelFormatter(options, 2, false)
            return J(defaults.minValue, defaults.maxValue, options.minValue, options.maxValue,
                options.formatters[1](3), options.formatters[2](3), options.formatters[3](3))
        end, toc), "returned [0|1|-1|2|6|false|3]")
    end)

    test("settings options: " .. toc .. " control rows preserve false values, identity and insertion order", function()
        T.eq(ok(9, function()
            local container = Settings.CreateControlTextContainer()
            local rows = container:GetData()
            local radio = container:Add(0, "Zero", "tip")
            assert(radio and radio == rows[1] and radio.controlType == Settings.ControlType.Radio)
            local check = container:AddCheckbox(false, "Off")
            assert(check == rows[2] and check.controlType == Settings.ControlType.Checkbox)
            container:Init()
            return J(radio.text, radio.label, radio.value, radio.tooltip, check.text, check.value, check.tooltip,
                #rows, #container:GetData())
        end, toc), "returned [Zero|Zero|0|tip|Off|false|nil|2|0]")
    end)

    test("macro picker census: " .. toc .. " character slots survive account deletion", function()
        T.eq(ok(9, function(ctx)
            ctx.character({macros = {
                {name = "First", icon = 12345}, {name = "Next"},
                {name = "Local", character = true, icon = 98765},
            }})
            local m = C_Macro
            local before = J(m.GetMacroName(1), m.GetSelectedMacroIcon(1), m.GetMacroName(121),
                m.GetSelectedMacroIcon(121), select("#", m.GetMacroName(99)))
            DeleteMacro(1)
            return J(before, m.GetMacroName(1), m.GetSelectedMacroIcon(1), m.GetMacroName(121), m.GetMacroName(2))
        end, toc), "returned [First|12345|Local|98765|1|Next|134400|Local|nil]")
    end)
    test("macro picker census: " .. toc .. " icon count follows the client catalog", function()
        T.eq(ok(9, function()
            if not C_Macro.GetNumIcons then return "absent" end
            local icons = GetMacroIcons({})
            local n = #icons
            icons[n] = nil
            return J(C_Macro.GetNumIcons(), n)
        end, toc), toc == ERA and "returned [1106|1106]" or "returned [absent]")
    end)

    test("frame scripts census: " .. toc .. " dispatch forwards self and nils and finds the nearest ancestor", function()
        T.eq(ok(9, function()
            local root = CreateFrame("Frame")
            local middle = CreateFrame("Frame", nil, root)
            local child = CreateFrame("Frame", nil, middle)
            function root:Read() return "root" end
            function middle:Read(value) return self == middle, value end
            local result
            child:SetScript("OnEvent", function(self, ...) result = J(self == child, select("#", ...), ...) end)
            ExecuteFrameScript(child, "OnHide")
            local ret = ExecuteFrameScript(child, "OnEvent", "EVENT", nil, 8)
            local found = J(CallMethodOnNearestAncestor(child, "Read", 7))
            return J(result, ret, found, CallMethodOnNearestAncestor(child, "MissingMethod"))
        end, toc), "returned [true|3|EVENT|nil|8|nil|true|true|7|false]")
    end)

    test("frame scripts census: " .. toc .. " tab direction, highlight and numeric callbacks", function()
        T.eq(ok(9, function(ctx)
            local a, b, c = CreateFrame("EditBox", "CTEditA"), CreateFrame("EditBox", "CTEditB"), CreateFrame("EditBox", "CTEditC")
            local focus, changed, final, highlight
            local function focused(self) focus = self:GetName() end
            a.SetFocus, b.SetFocus, c.SetFocus = focused, focused, focused
            a.previousEditBox, a.nextEditBox = c, b
            EditBox_OnTabPressed(a)
            local first = focus
            ctx.modifier("shift", true)
            EditBox_OnTabPressed(a)
            local back = focus
            EditBox_SetFocus(b)
            EditBox_HandleTabbing(a, {"CTEditA", "CTEditB", "CTEditC"})
            function a:HighlightText(...) highlight = J(select("#", ...), ...) end
            function a:GetNumber() return 47 end
            EditBox_HighlightText(a)
            local all = highlight
            NumericInputBoxMixin.SetOnValueChangedCallback(a, function(...) changed = J(...) end)
            NumericInputBoxMixin.SetOnValueFinalizedCallback(a, function(v) final = v end)
            NumericInputBoxMixin.OnTextChanged(a, true)
            NumericInputBoxMixin.OnEditFocusLost(a)
            return J(first, back, focus, all, changed, final, highlight)
        end, toc), "returned [CTEditB|CTEditC|CTEditC|0|47|true|47|2|0|0]")
    end)

    test("frame scripts census: " .. toc .. " instructions, search text and focus state", function()
        T.eq(ok(9, function()
            local box = CreateFrame("EditBox")
            box.searchIcon, box.clearButton = box:CreateTexture(), CreateFrame("Button")
            box.Instructions, box.instructionText = box:CreateFontString(nil, nil, "GameFontNormal"), "Type"
            box.disabledColor = CreateColor(0, 0, 1, 1)
            function box:SetTextColor(...) self.tint = J(...) end
            InputBoxInstructions_OnDisable(box)
            InputBoxInstructions_OnEnable(box)
            SearchBoxTemplate_OnLoad(box)
            box:SetText("value")
            SearchBoxTemplate_OnTextChanged(box)
            local used = J(box.Instructions:IsShown(), box.clearButton:IsShown())
            SearchBoxTemplate_ClearText(box)
            InputBoxInstructions_OnTextChanged(box)
            SearchBoxTemplate_OnEditFocusLost(box)
            local empty = J(box.Instructions:IsShown(), box.clearButton:IsShown())
            SearchBoxTemplate_OnEditFocusGained(box)
            return J(box.tint, box.Instructions:GetText(), used, empty, box.clearButton:IsShown())
        end, toc), "returned [0|0|1|1|Type|false|true|true|false|true]")
    end)

    test("frame scripts census: " .. toc .. " portrait anchors and attic visibility", function()
        local expected = toc == ERA and "false|true|true|false" or "false|ButtonFrameTemplateNoPortrait|true|PortraitFrameTemplate"
        T.eq(ok(9, function()
            local f = CreateFrame("Frame")
            f.Inset, f.TopTileStreaks = CreateFrame("Frame"), f:CreateTexture()
            f.portrait, f.PortraitFrame, f.TopLeftCorner = f:CreateTexture(), f:CreateTexture(), f:CreateTexture()
            f.TopBorder, f.LeftBorder = f:CreateTexture(), f:CreateTexture()
            function f:SetBorder(border) self.border = border end
            function f:SetPortraitShown(show) self.portrait:SetShown(show) end
            ButtonFrameTemplate_HideAttic(f)
            local hidden = f.TopTileStreaks:IsShown()
            ButtonFrameTemplate_ShowAttic(f)
            local _, _, _, x, y = f.Inset:GetPointByName("TOPLEFT")
            ButtonFrameTemplate_HidePortrait(f)
            local off = J(f.portrait:IsShown(), f.border or f.TopLeftCorner:IsShown())
            ButtonFrameTemplate_ShowPortrait(f)
            return J(hidden, f.TopTileStreaks:IsShown(), x, y, off, f.portrait:IsShown(), f.border or f.TopLeftCorner:IsShown())
        end, toc), "returned [false|true|4|-60|" .. expected .. "]")
    end)
end

test("quest panel: Era refreshes visible rows and handles an empty log", function()
    T.eq(ok(9, function(ctx)
        assert(not QuestLogFrame:IsShown())
        ToggleQuestLog()
        assert(QuestLogFrame:IsVisible())
        QuestLog_Update()
        assert(EmptyQuestLogFrame:IsShown() and not QuestLogFrameAbandonButton:IsEnabled())
        assert(not QuestLogDetailScrollFrame:IsShown() and not QuestLogTitle1:IsShown())
        ctx.character({ quests = { { title = "Zone", header = true }, { id = 71, title = "First" }, { id = 72, title = "Second" } } })
        QuestLog_Update()
        assert(not EmptyQuestLogFrame:IsShown() and QuestLogFrameAbandonButton:IsEnabled())
        assert(QuestLogDetailScrollFrame:IsShown() and QuestLogTitle3:IsShown() and not QuestLogTitle4:IsShown())
        assert(QuestLogQuestCount:GetText() == string.format(QUEST_LOG_COUNT_TEMPLATE, 2, MAX_QUESTLOG_QUESTS))
        assert(QuestLogTitle2:GetText() == "  First")
        ctx.character({ quests = { { title = "Zone", header = true }, { id = 71, title = "First", displayQuestID = true }, { id = 72, title = "Second" } } })
        QuestLogListScrollFrame.offset = 1
        QuestLog_Update()
        ToggleQuestLog()
        return J(GetQuestLogSelection(), QuestLogQuestTitle:GetText(), QuestLogTitle1:GetText(), QuestLogFrame:IsShown())
    end, ERA), "returned [2|First|  71 - First|false]")
end)

test("quest panel: Era details use the selected quest and preserve scroll only on request", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ quests = { { id = 71, title = "First", failed = true }, { id = 72, title = "Second", description = "Story",
            objectiveText = "Gather", timeLeft = 90, requiredMoney = 50, rewardMoney = 10,
            objectives = { { text = "Found", done = true }, { text = "", type = "item" } } } } })
        QuestLog_SetSelection(2)
        assert(GetNumQuestLeaderBoards() == 2 and GetQuestLogLeaderBoard(1) == "Found")
        local bar = QuestLogDetailScrollFrameScrollBar
        bar:SetMinMaxValues(0, 100)
        bar:SetValue(42)
        QuestLog_UpdateQuestDetails(true)
        assert(bar:GetValue() == 42 and QuestLogFrame.hasTimer == 1 and QuestLogTimerText:IsShown())
        assert(QuestLogTimerText:GetText() == TIME_REMAINING .. " " .. SecondsToTime(90))
        assert(QuestLogRequiredMoneyFrame:IsShown() and QuestLogRewardTitleText:IsShown())
        assert(QuestLogObjective1:GetText() == "Found (" .. COMPLETE .. ")" and QuestLogObjective2:GetText() == "item")
        local text = J(QuestLogQuestTitle:GetText(), QuestLogQuestDescription:GetText(), QuestLogObjectivesText:GetText())
        QuestLog_SetSelection(1)
        assert(not QuestLogObjective1:IsShown() and not QuestLogTimerText:IsShown() and not QuestLogFrame.hasTimer)
        assert(not QuestLogRequiredMoneyFrame:IsShown() and not QuestLogRewardTitleText:IsShown())
        return J(text, QuestLogQuestTitle:GetText(), bar:GetValue())
    end, ERA), "returned [Second|Story|Gather|First - (Failed)|0]")
end)

test("quest panel: Forever opens the side panel before closing the map and respects the map rule", function()
    T.eq(ok(9, function()
        local map = WorldMapFrame
        assert(not map:IsShown())
        map:Show()
        QuestMapFrame:Hide()
        ToggleQuestLog()
        assert(map:IsShown() and QuestMapFrame:IsVisible())
        ToggleQuestLog()
        assert(not map:IsShown() and not QuestMapFrame:IsVisible())
        local active = C_GameRules.IsGameRuleActive
        C_GameRules.IsGameRuleActive = function(rule) return rule == Enum.GameRule.WorldMapDisabled end
        ToggleQuestLog()
        OpenQuestLog(42)
        local blocked = not map:IsShown()
        C_GameRules.IsGameRuleActive = active
        ToggleQuestLog()
        OpenQuestLog(51)
        assert(map:GetMapID() == 51 and map.QuestLog == QuestMapFrame)
        return J(blocked, map:IsShown(), QuestMapFrame:IsVisible())
    end, FOREVER), "returned [true|true|true]")
end)

test("quest ui census: Era selects visible rows and toggles headers", function()
    T.eq(ok(9, function(ctx)
        local empty = QuestLog_GetFirstSelectableQuest()
        ctx.character({ quests = { { header = true, title = "A" }, { id = 71, title = "First", tag = { worldQuestType = 0 } },
            { id = 72, title = "Second" } } })
        QuestLog_SetSelection(1)
        local collapsed = GetNumQuestLogEntries()
        QuestLog_SetSelection(1)
        QuestLog_SetFirstValidSelection()
        local first = GetQuestLogSelection()
        QuestLog_SetSelection(3)
        QuestLog_SetSelection(0)
        return J(empty, collapsed, first, GetQuestLogSelection(), QuestUtils_GetQuestName(72),
            QuestUtils_IsQuestWorldQuest(71), QuestUtils_IsQuestWorldQuest(72))
    end, ERA), "returned [0|1|2|3|Second|true|false]")
end)

test("quest ui census: Era watch lines require watched objectives", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ quests = { { id = 71, title = "Blank", watched = true },
            { id = 72, title = "Work", watched = true, objectives = { { text = "Find" } } } } })
        QuestWatchFrame = CreateFrame("Frame")
        QuestWatchLine1 = QuestWatchFrame:CreateFontString(nil, nil, "GameFontNormal")
        QuestWatchLine2 = QuestWatchFrame:CreateFontString(nil, nil, "GameFontNormal")
        QuestWatch_Update()
        local lines = J(QuestWatchFrame:IsShown(), QuestWatchLine1:GetText(), QuestWatchLine2:GetText(), QuestWatchFrame:GetHeight())
        RemoveQuestWatch(2)
        QuestWatch_Update()
        return J(lines, QuestWatchFrame:IsShown())
    end, ERA), "returned [true|Work| - Find|39|false]")
end)

test("quest ui census: Forever details and log selection have separate lifetimes", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ quests = { { id = 71, title = "World", isWorldQuest = true, watched = true },
            { id = 72, title = "Task", isTask = true } } })
        QuestMapFrame_OpenToQuestDetails(71)
        local first = J(QuestMapFrame_GetDetailQuestID(), C_QuestLog.GetSelectedQuest(), QuestUtils_GetQuestName(71),
            QuestUtils_IsQuestWorldQuest(71), QuestUtils_IsQuestBonusObjective(71), QuestUtils_IsQuestWatched(71))
        QuestMapFrame_ShowQuestDetails(72)
        local nextID = QuestMapFrame_GetFocusedQuestID()
        QuestMapFrame_CloseQuestDetails()
        return J(first, nextID, QuestMapFrame_GetDetailQuestID(), C_QuestLog.GetSelectedQuest(),
            QuestUtils_IsQuestWorldQuest(72), QuestUtils_IsQuestBonusObjective(72), QuestUtils_IsQuestWatched(72))
    end, FOREVER), "returned [71|71|World|true|false|true|72|nil|72|false|true|false]")
end)

for _, toc in ipairs({ ERA, FOREVER }) do
    test("button ui census: " .. toc .. " modified units inherit attributes and respect no-op", function()
        T.eq(ok(9, function(ctx)
            local bar = CreateFrame("Frame")
            local b = CreateFrame("Button", nil, bar)
            bar:SetAttribute("unit", "raid2")
            bar:SetAttribute("shift-unit2", "player")
            b:SetAttribute("useparent-unit", true)
            b:SetAttribute("*unitsuffix*", "pet")
            ctx.modifier("shift", true)
            local out = J(SecureButton_GetUnit(b), SecureButton_GetModifiedUnit(b, "RightButton"),
                SecureButton_GetModifierPrefix(b), SecureButton_GetButtonSuffix("Button31"), SecureButton_GetButtonSuffix("custom"))
            b:SetAttribute("shift-unit2", "")
            return J(out, SecureButton_GetModifiedAttribute(b, "unit", "RightButton"), SecureButton_GetEffectiveButton(b))
        end, toc), "returned [raidpet2|pet|shift-|31|-custom|nil|LeftButton]")
    end)

    test("button ui census: " .. toc .. " cooldowns switch between slot, spell charges and loss of control", function()
        T.eq(ok(9, function(ctx)
            ctx.character({ actionbars = { [1] = { type = "spell", id = 78 } },
                cooldowns = { spells = { [78] = { start = 5, duration = 9, modRate = 2,
                    charges = { current = 1, max = 2, start = 3, duration = 4 } } } } })
            local function timer()
                return { SetCooldown = function(self, ...) self.value = J(...) end, Clear = function(self) self.value = "-" end }
            end
            local b = { action = 1, cooldown = timer(), chargeCooldown = timer(), lossOfControlCooldown = timer() }
            ActionButton_UpdateCooldown(b)
            local slot = J(b.cooldown.value, b.chargeCooldown.value)
            b.spellID = 78
            ActionButton_UpdateCooldown(b)
            local spell = J(b.cooldown.value, b.chargeCooldown.value)
            local active = { isActive = true, shouldReplaceNormalCooldown = true, startTime = 7, duration = 8, modRate = 1 }
            ActionButton_ApplyCooldown(b.cooldown, active, b.chargeCooldown, active, b.lossOfControlCooldown, active)
            return J(slot, spell, b.cooldown.value, b.chargeCooldown.value, b.lossOfControlCooldown.value)
        end, toc), "returned [5|9|2|-|5|9|2|3|4|1|-|-|7|8|1]")
    end)
end

for _, toc in ipairs({ ERA, FOREVER }) do
    test("party census: " .. toc .. " leader waits for session start and stop", function()
        T.eq(ok(9, function(ctx)
            local q = C_QuestSession
            ctx.state({ questSession = { canStart = true, maxLevel = 30 } })
            local got = watch("QUEST_SESSION_CREATED", "QUEST_SESSION_JOINED", "QUEST_SESSION_LEFT", "QUEST_SESSION_DESTROYED")
            local a = J(q.CanStart(), q.GetAvailableSessionCommand(), q.GetProposedMaxLevelForSession())
            q.RequestSessionStart()
            q.RequestSessionStart()
            local b = J(q.GetPendingCommand(), q.HasPendingCommand(), q.Exists(), q.GetSessionBeginDetails().guid == UnitGUID("player"))
            ctx.advance(0)
            q.SetQuestIsSuperTracked(70, true)
            q.SetQuestIsSuperTracked(80, false)
            local c = J(q.Exists(), q.HasJoined(), q.CanStop(), q.GetSuperTrackedQuest(), q.GetAvailableSessionCommand())
            q.RequestSessionStop()
            local pending = q.GetPendingCommand()
            ctx.advance(0)
            return J(a, b, c, pending, q.GetSuperTrackedQuest(), q.Exists(), q.HasJoined(), q.HasPendingCommand(), #got)
        end, toc), "returned [true|1|30|1|true|false|true|true|true|true|70|2|2|nil|false|false|false|4]")
    end)

    test("party census: " .. toc .. " remote invitation can be declined or joined only once", function()
        T.eq(ok(9, function(ctx)
            local q = C_QuestSession
            local invite = { questSession = { pending = 1, details = { guid = "Player-1-2", name = "Friend" } } }
            ctx.state(invite)
            q.GetSessionBeginDetails().name = "Changed"
            local name = q.GetSessionBeginDetails().name
            q.SendSessionBeginResponse(false)
            q.SendSessionBeginResponse(true)
            ctx.advance(0)
            local declined = J(q.GetPendingCommand(), q.HasJoined(), q.GetSessionBeginDetails() == nil)
            ctx.state(invite)
            q.SendSessionBeginResponse(true)
            ctx.advance(0)
            q.RequestSessionStop()
            return J(name, declined, q.Exists(), q.HasJoined(), q.CanStop(), q.GetAvailableSessionCommand())
        end, toc), "returned [Friend|0|false|true|true|true|false|3]")
    end)

    test("finder calibration: " .. toc .. " realm availability is independent of eligibility and explicit settings reset", function()
        T.eq(ok(9, function(ctx)
            local f, l = C_LFGInfo, C_LFGList
            local function read()
                return J(f.IsGroupFinderEnabled(), f.IsLFDEnabled(), f.IsLFREnabled(), l.IsPremadeGroupFinderEnabled())
            end
            local initial = read()
            ctx.character({ lfg = { eligibility = { GroupFinder = { canUse = false, failureReason = "Level" },
                PremadeGroup = { canUse = false } } } })
            local locked = J(read(), f.CanPlayerUseGroupFinder())
            ctx.character({ lfg = { style = Enum.PremadeGroupFinderStyle.Disabled, enabled = { LFR = true },
                eligibility = { GroupFinder = { canUse = true } } } })
            local disabled = J(read(), (f.CanPlayerUseGroupFinder()))
            ctx.character({ lfg = false })
            return J(initial, locked, disabled, read())
        end, toc), toc == ERA and "returned [true|false|false|true|true|false|false|true|false|Level|false|false|true|false|true|true|false|false|true]"
            or "returned [true|true|true|true|true|true|true|true|false|Level|false|false|true|false|true|true|true|true|true]")
    end)
    test("LFD locks: " .. toc .. " self precedes the party leader and only matching dungeons lock", function()
        T.eq(ok(9, function(ctx)
            ctx.character({ group = { type = "party", members = {
                { name = "Ann", leader = true, lfgLocks = { { lfgID = 12, reason = 8 } } } } },
                lfg = { dungeons = { [11] = {}, [12] = {} }, locks = { { lfgID = 11, reason = 7,
                    subReason1 = 29, subReason2 = 4, secondReasonID = 9, secondReasonString = "Wait" } } } })
            local name, reason, first, second, id, text = GetLFDLockInfo(11, 1)
            local other, unlocked = GetLFDLockInfo(11, 2)
            return J(GetLFDLockPlayerCount(), name == UnitName("player"), reason, first, second, id, text, other, unlocked,
                select(2, GetLFDLockInfo(12, 1)), select(2, GetLFDLockInfo(12, 2)),
                GetLFDLockInfo(11, 0) == nil, GetLFDLockInfo(11, 3) == nil, #C_LFGInfo.GetLFDLockStates())
        end, toc), "returned [2|true|7|29|4|9|Wait|Ann|0|0|8|true|true|1]")
    end)
    test("LFD locks: " .. toc .. " requests deliver fixture lock information", function()
        T.eq(ok(9, function(ctx)
            local events = watch("LFG_LOCK_INFO_RECEIVED")
            RequestLFDPlayerLockInfo()
            RequestLFDPartyLockInfo()
            ctx.advance(0)
            local withoutData = #events
            ctx.character({ group = { members = { { name = "Ally", lfgLocks = { { lfgID = 11, reason = 8 } } } } },
                lfg = { locks = { { lfgID = 11, reason = 7 } } } })
            RequestLFDPlayerLockInfo()
            local pending = #events
            ctx.advance(0)
            local player = #events
            RequestLFDPartyLockInfo()
            ctx.advance(0)
            return J(withoutData, pending, player, #events, select(2, GetLFDLockInfo(11, 2)))
        end, toc), "returned [0|0|1|2|8|nil|nil|nil|nil]")
    end)
    test("LFD locks: " .. toc .. " role reasons are copied and invite restrictions combine selected slots", function()
        T.eq(ok(9, function(ctx)
            local dungeons = {
                [11] = { roleLocks = { [1] = { { reason_id = 7, sub_reason = 3, reason_string = "Level" } },
                    [2] = { { reason_id = 8 } } } },
                [12] = { roleLocks = { [2] = { { reason_id = 8 }, { reason_id = 9 } } } },
                [13] = { roleLocks = { [3] = { { reason_id = 10 } } } },
            }
            ctx.character({ lfg = { dungeons = dungeons, roleCheck = { slots = { 11, 12 } } } })
            local flags = J(GetLFDRoleRestrictions(11)) .. "/" .. J(GetLFDRoleRestrictions(13))
            local mixed = J(GetLFGInviteRoleAvailability(1))
            local locked = J(GetLFGInviteRoleAvailability(2))
            local open = J(GetLFGInviteRoleAvailability(3))
            local ids = GetLFGInviteRoleRestrictions(2) or {}
            local reasons = table.concat(ids, ",")
            ids[1] = 99
            local rows = GetLFDRoleLockInfo(11, 1) or {}
            if rows[1] then rows[1].reason_id = 99 end
            local row = (GetLFDRoleLockInfo(11, 1) or {})[1] or {}
            local copied = (GetLFGInviteRoleRestrictions(2) or {})[1]
            local free = GetLFDRoleLockInfo(11, 3)
            ctx.character({ lfg = { dungeons = dungeons, roleCheck = { slots = {} } } })
            return J(flags, mixed, locked, open, reasons, copied, row.reason_id, row.sub_reason, row.reason_string,
                free and #free, GetLFGInviteRoleAvailability(2))
        end, toc), "returned [true|true|false/false|false|true|true|true|false|false|true|false|8,9|8|7|3|Level|0|true|false]")
    end)
    test("party census: " .. toc .. " finder eligibility, locks and dungeon lists remain distinct", function()
        T.eq(ok(9, function(ctx)
            local f = C_LFGInfo
            ctx.character({ lfg = { enabled = { GroupFinder = true, LFD = true }, eligibility = {
                GroupFinder = { failureReason = "Level" }, LFR = { canUse = true }, ScenarioFinder = { canUse = true } },
                locks = { { lfgID = 11, reason = 7, hideEntry = true } }, roleCheck = { maxLevel = 35, reduced = true },
                dungeons = { [11] = { minLevel = 30, category = 1, followerDungeon = true, hideName = true },
                    [12] = { minLevel = 30, category = 2, isRaid = true } } } })
            f.GetLFDLockStates()[1].reason = 2
            return J(f.IsGroupFinderEnabled(), f.IsLFDEnabled(), f.IsLFREnabled(), J(f.CanPlayerUseGroupFinder()),
                f.CanPlayerUseLFR(), f.CanPlayerUseScenarioFinder(), f.GetLFDLockStates()[1].reason, f.GetAllEntriesForCategory(2)[1],
                f.GetLevelUpInstances(30, false)[1], f.GetLevelUpInstances(30, true)[1], f.HideNameFromUI(11),
                f.IsLFGFollowerDungeon(11), f.GetRoleCheckDifficultyDetails())
        end, toc), "returned [true|true|false|false|Level|true|true|7|12|11|12|true|true|35|true]")
    end)
end

test("finder calibration: Forever raid list support and access do not grant raid membership", function()
    T.eq(ok(9, function(ctx)
        local p = C_PartyInfo
        local function read() return J(p.IsRaidListSupported(), p.IsRaidListEnabled(), IsInRaid()) end
        local solo = read()
        ctx.character({ group = { type = "party", members = {{name="A"}}, raidListEnabled = false } })
        local limited = read()
        ctx.character({ group = { type = "raid", members = {{name="B"}}, raidListSupported = false, raidListEnabled = true } })
        return J(solo, limited, read())
    end, FOREVER), "returned [true|true|false|true|false|false|false|false|true]")
end)

test("party census: Forever cross faction queue and one expansion confirmation", function()
    T.eq(ok(9, function(ctx)
        local f = C_LFGInfo
        ctx.character({ lfg = { dungeons = { [11] = { name = "Hall", crossFaction = true, fullPremade = true, maxPlayers = 5 } },
            activeDungeonID = 11, queue = { id = 11, category = 1, expandPrompt = true },
            eligibility = { PVP = { canUse = true } }, matchmadeRaidWithoutRoles = true } })
        ctx.advance(0)
        local got = watch("LFG_QUEUE_STATUS_UPDATE")
        f.ConfirmLfgExpandSearch()
        f.ConfirmLfgExpandSearch()
        ctx.advance(0)
        return J(f.GetActiveLFGDungeonName(), f.AreCrossFactionGroupQueuesAllowed(11),
            f.DoesCrossFactionQueueRequireFullPremade(11), f.DoesActivePartyMeetPremadeLaunchCount(11),
            f.IsInMatchmadeRaidWithoutRoleRequirements(), f.CanPlayerUsePVP(), #got)
    end, FOREVER), "returned [Hall|true|true|false|true|true|1]")
end)

for _, toc in ipairs({ERA, FOREVER}) do
    test("finder responses: " .. toc .. " role and ready checks only accept one valid reply", function()
        T.eq(ok(9, function(ctx)
            ctx.character({lfg={roleCheck={battlegroundName="Basin"}, readyCheck={battlegroundName="Basin"}}})
            ctx.advance(0)
            local roles = watch("LFG_ROLE_CHECK_ROLE_CHOSEN")
            local roleHide = watch("LFG_ROLE_CHECK_HIDE")
            local ready = watch("LFG_READY_CHECK_DECLINED")
            local readyHide = watch("LFG_READY_CHECK_HIDE")
            local pvpUpdate = watch("PVP_ROLE_UPDATE")
            SetLFGRoles(true, true, false, false)
            local missing = CompleteLFGRoleCheck(true)
            SetPVPRoles(false, true, true)
            SetPVPRoles(false, true, true)
            local accepted = CompleteLFGRoleCheck(true)
            local repeatRole = CompleteLFGRoleCheck(false)
            local name = UnitName("player")
            CompleteLFGReadyCheck("yes")
            local pending = GetLFGReadyCheckUpdate()
            CompleteLFGReadyCheck(false)
            CompleteLFGReadyCheck(true)
            ctx.advance(0)
            return J(missing, accepted, repeatRole, pending, GetLFGReadyCheckUpdate(),
                J(GetPVPRoles()), J(GetLFGRoles()), #roles, #roleHide, #ready, #readyHide, #pvpUpdate,
                roles[1] == J("LFG_ROLE_CHECK_ROLE_CHOSEN", name, false, true, true),
                ready[1] == J("LFG_READY_CHECK_DECLINED", name))
        end, toc), "returned [false|true|false|true|false|false|true|true|true|true|false|false|1|1|1|1|1|true|true]")
    end)
    test("finder responses: " .. toc .. " boot votes are counted once and cooldowns expire", function()
        T.eq(ok(9, function(ctx)
            ctx.character({lfg={deserterExpiration=GetTime()+2, randomCooldownExpiration=GetTime()+4,
                bootProposal={targetName="Alice", totalVotes=2, bootVotes=1, reason="Absent", expiration=GetTime()+3}}})
            ctx.advance(0)
            local updates = watch("LFG_BOOT_PROPOSAL_UPDATE")
            local expires = GetLFGDeserterExpiration() == GetTime()+2 and GetLFGRandomCooldownExpiration() == GetTime()+4
            local function vote()
                local active, didVote, votedYes, target, count, yes, left, reason = GetLFGBootProposal()
                return J(active, didVote, votedYes, target, count, yes, left, reason)
            end
            local first = vote()
            SetLFGBootVote(true)
            SetLFGBootVote(false)
            local second = vote()
            ctx.advance(2)
            local cooldown = GetLFGDeserterExpiration() == nil
                and (GetLFGRandomCooldownExpiration() or 0) > GetTime()
            ctx.advance(2)
            return J(expires, first, second, cooldown, GetLFGRandomCooldownExpiration(), GetLFGBootProposal(), #updates)
        end, toc), "returned [true|true|false|false|Alice|2|1|3|Absent|true|true|true|Alice|3|2|3|Absent|true|nil|false|1]")
    end)
end

test("dungeon details: Forever links follow reward and shortage indices", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ lfg = { dungeons = { [80] = {
            rewards = { items = { {}, { link = "item:9" } } },
            shortages = { {}, { items = { { link = "item:7" } } } },
        } } } })
        return J(GetLFGDungeonRewardLink(80, 2), GetLFGDungeonShortageRewardLink(80, 2, 1),
            GetLFGDungeonRewardLink(80, 1), GetLFGDungeonShortageRewardLink(80, 1, 2), GetLFGDungeonRewardLink(81, 2) == nil)
    end, FOREVER), "returned [item:9|item:7|nil|nil|true]")
end)

test("dungeon details: Forever counts killed encounters by dungeon", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ lfg = { dungeons = { [80] = { encounters = {
            { name = "First", texture = 11, killed = true }, { name = "Last" },
        } }, [81] = {} } } })
        local count, done = GetLFGDungeonNumEncounters(80)
        local name, texture, killed = GetLFGDungeonEncounterInfo(80, 1)
        local _, _, last = GetLFGDungeonEncounterInfo(80, 2)
        return J(count, done, name, texture, killed, last, GetLFGDungeonEncounterInfo(80, 3), GetLFGDungeonNumEncounters(81))
    end, FOREVER), "returned [2|1|First|11|true|false|nil|0|0]")
end)

test("dungeon details: Forever random slots use dungeon IDs and preserve pool order", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ lfg = { random = { 80, 81 }, bestChoice = 81, dungeons = {
            [80] = {}, [81] = { randomCategory = 1, pool = { 42, 21 } }, [42] = {}, [21] = {},
        } } })
        local id = GetLFGRandomDungeonInfo(2)
        return J(GetRandomDungeonBestChoice(), DungeonAppearsInRandomLFD(id), DungeonAppearsInRandomLFD(42),
            GetNumDungeonForRandomSlot(80), GetNumDungeonForRandomSlot(id), GetDungeonForRandomSlot(id, 1),
            GetDungeonForRandomSlot(id, 2), GetDungeonForRandomSlot(id, 3) == nil)
    end, FOREVER), "returned [81|1|nil|0|2|42|21|true]")
end)

test("dungeon details: Era keeps census stubs", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ lfg = { random = { 80 }, bestChoice = 80, dungeons = {
            [80] = { randomCategory = 1, pool = { 42 }, encounters = { { name = "First" } },
                rewards = { items = { { link = "item:9" } } }, shortages = { { items = { { link = "item:7" } } } } },
            [42] = {},
        } } })
        return J(GetLFGDungeonRewardLink(80, 1), GetLFGDungeonShortageRewardLink(80, 1, 1),
            GetLFGDungeonNumEncounters(80), GetLFGDungeonEncounterInfo(80, 1), GetRandomDungeonBestChoice(),
            DungeonAppearsInRandomLFD(80), GetNumDungeonForRandomSlot(80), GetDungeonForRandomSlot(80, 1) == nil)
    end, ERA), "returned [nil|nil|nil|nil|nil|nil|nil|true]")
end)

test("party census: Era finder alias follows premade style", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ lfg = { style = 1 } })
        return J(C_LFGInfo.IsPremadeGroupEnabled(), C_LFGList.IsPremadeGroupFinderEnabled())
    end, ERA), "returned [true|true]")
end)

for _, toc in ipairs({ ERA, FOREVER }) do
    local client = toc == ERA and "Era" or "Forever"
    test("premade groups: " .. client .. " search filters preserve backing results and copies", function()
        T.eq(ok(9, function(ctx)
            local c = C_LFGList
            ctx.character({ lfg = { availableLanguages = { "enUS", "frFR" }, groups = { [3] = { name = "Run", categoryID = 2 } },
                activities = { [7] = { fullName = "Hall", categoryID = 2, groupFinderActivityGroupID = 3, questID = 76 },
                    [8] = { categoryID = 2, fullName = "Cave" } },
                results = { { searchResultID = 11, activityIDs = { 7 }, encounters = { "Boss" }, language = "enUS",
                    members = { { assignedRole = "TANK", classFilename = "DRUID", isLeader = true } } },
                    { searchResultID = 12, activityIDs = { 8 }, language = "frFR" } } } })
            local languages = { enUS = true }
            c.SaveLanguageSearchFilter(languages); languages.enUS = false
            c.SetSearchToQuestID(76)
            c.Search(2)
            local total, ids = c.GetFilteredSearchResults()
            local role = c.GetSearchResultMemberInfo and c.GetSearchResultMemberInfo(11, 1) or c.GetSearchResultPlayerInfo(11, 1).assignedRole
            local a = J(c.GetAvailableLanguageSearchFilter()[2], c.GetLanguageSearchFilter().enUS, c.HasActivityList(),
                c.GetActivityIDForQuestID(76), c.GetActivityFullName(7), c.GetAvailableActivityGroups(2)[1], total, ids[1], role,
                c.GetSearchResultEncounterInfo(11)[1])
            c.ClearSearchResults()
            local b = J(c.HasSearchResultInfo(11), c.GetSearchResultInfo(11) == nil, (c.GetSearchResults()))
            c.ClearSearchTextFields()
            c.SaveLanguageSearchFilter({})
            c.Search(2)
            c.ReportGroupAsAdvertisement(11)
            local n, hits = c.GetFilteredSearchResults()
            return J(a, b, n, hits[1], c.HasSearchResultInfo(12))
        end, toc), "returned [frFR|true|true|7|Hall|3|1|11|TANK|Boss|false|true|0|1|12|true]")
    end)
    test("premade groups: " .. client .. " applications reject invalid transitions and publish status", function()
        T.eq(ok(9, function(ctx)
            local c = C_LFGList
            ctx.character({ lfg = { results = { { searchResultID = 9, name = "Nine" }, { searchResultID = 10, isDelisted = true },
                { searchResultID = 11, application = { status = "invited" } }, { searchResultID = 12, application = { status = "invited" } } } } })
            local events = watch("LFG_LIST_APPLICATION_STATUS_UPDATED")
            c.ApplyToGroup(10, true, false, false); c.ApplyToGroup(9, false, true, false)
            c.ApplyToGroup(9, true, false, false); c.AcceptInvite(9)
            local a = J(c.GetApplications()[1], select(2, c.GetApplicationInfo(9)), c.GetNumApplications())
            c.CancelApplication(9); c.AcceptInvite(11); c.DeclineInvite(12)
            return J(a, select(2, c.GetApplicationInfo(9)), select(2, c.GetApplicationInfo(11)),
                select(2, c.GetApplicationInfo(12)), #events, events[1], c.GetNumApplications())
        end, toc), "returned [9|applied|3|3|cancelled|inviteaccepted|invitedeclined|4|LFG_LIST_APPLICATION_STATUS_UPDATED|9|applied|none|Nine|3|0]")
    end)
    test("premade groups: " .. client .. " listing activity, rating and privacy transitions", function()
        T.eq(ok(9, function(ctx)
            local c = C_LFGList
            ctx.character({ lfg = { style = 1, authenticated = true, dungeonScore = 700,
                activities = { [7] = { fullName = "Hall", categoryID = 2, groupFinderActivityGroupID = 5, questID = 42,
                    pvpRating = 1200, allowAutoAccept = true, isMythicPlusActivity = true } },
                keystone = { activityID = 7, level = 5 } } })
            c.SetEntryTitle(7, 5)
            local form = { activityIDs = { 7 }, requiredDungeonScore = 701, isPrivateGroup = true, isAutoAccept = true }
            local rejected = c.CreateListing(form)
            form.requiredDungeonScore = 700
            local created = c.CreateListing(form)
            local a = J(rejected, created, c.DoesEntryTitleMatchPrebuiltTitle(7, 5), c.CanActiveEntryUseAutoAccept(), c.GetActiveEntryInfo().privateGroup,
                c.ValidateRequiredPvpRatingForActivity(7, 1201), c.GetOwnedKeystoneActivityAndGroupAndLevel())
            c.ClearCreationTextFields(); c.CopyActiveEntryInfoToCreationFields()
            form.isPrivateGroup = false
            local updated = c.UpdateListing(form)
            form.activityIDs[1] = 99
            local row = c.GetActiveEntryInfo()
            c.RemoveListing()
            return J(a, updated, row.activityIDs[1], row.privateGroup, row.name, c.HasActiveEntryInfo(), c.IsPremadeGroupFinderEnabled(),
                c.IsPlayerAuthenticatedForLFG(2), c.CanCreateQuestGroup(42), c.GetKeystoneForActivity(7))
        end, toc), "returned [false|true|true|true|true|false|7|5|5|true|7|false|Hall|false|true|true|true|5]")
    end)
    test("premade groups: " .. client .. " applicants count groups and members separately", function()
        T.eq(ok(9, function(ctx)
            local c = C_LFGList
            ctx.character({ lfg = { activeEntry = { activityIDs = { 7 } }, applicants = {
                [4] = { applicationStatus = "applied", members = { { name = "One", healer = true, stats = { [17] = 5 },
                    dungeonScores = { [7] = { bestRunLevel = 8 } }, pvpRatings = { [7] = { rating = 100 } } }, { name = "Two" } } },
                [8] = { applicationStatus = "applied", members = { { name = "Three" } } },
            } } })
            c.SetApplicantMemberRole(4, 1, "HEALER")
            c.GetApplicantMemberStats(4, 1)[17] = 88
            local a = J(c.GetApplicants()[1], c.GetApplicantInfo(4).numMembers, select(10, c.GetApplicantMemberInfo(4, 1)),
                c.GetApplicantMemberStats(4, 1)[17], c.GetApplicantDungeonScoreForListing(4, 1, 7).bestRunLevel, c.GetApplicantPvpRatingInfoForListing(4, 1, 7).rating)
            c.InviteApplicant(4); c.DeclineApplicant(8); c.InviteApplicant(8)
            local b = J(c.GetNumInvitedApplicantMembers(), c.GetApplicantInfo(8).applicationStatus, c.GetNumApplicants())
            c.RemoveApplicant(8)
            return J(a, b, c.GetApplicantInfo(8) == nil, #c.GetApplicants())
        end, toc), "returned [4|2|HEALER|5|8|100|2|declined|2|1|true|1]")
    end)
end

test("premade groups: Forever scenario, advanced filters and censorship", function()
    T.eq(ok(9, function(ctx)
        local c = C_LFGList
        ctx.character({ lfg = { activities = { [7] = { categoryID = 2, scenarioID = 3, fullName = "Camp" } },
            results = { { searchResultID = 8, activityIDs = { 7 }, scenarioID = 3, leaderOverallDungeonScore = 30, censored = true },
                { searchResultID = 9, activityIDs = { 7 }, scenarioID = 3, leaderOverallDungeonScore = 10 } } } })
        c.SaveAdvancedFilter({ minimumRating = 20 })
        c.GetAdvancedFilter().minimumRating = 0
        c.SetSearchToScenarioID(3); c.Search(2)
        c.RevealCensoredSearchResult(8)
        local a = J(c.GetSearchResultInfo(8).censored, c.CanCreateScenarioGroup(3), c.CreateScenarioListing(7, 45, false, true, 3),
            c.GetActiveEntryInfo().requiredItemLevel, (c.GetFilteredSearchResults()))
        ctx.character({ lfg = { activeEntry = { name = "Title", comment = "Text", censored = true } } })
        local before = J(c.IsCensoredActiveEntryUnresolved(), c.DoesCensoredTextMatch("Title", "Text"))
        c.ConfirmCensoredActiveEntry(); c.RevealCensoredActiveEntry()
        return J(a, before, c.IsCensoredActiveEntryUnresolved(), c.GetActiveEntryInfo().censored)
    end, FOREVER), "returned [false|true|true|45|1|true|true|false|false]")
end)

test("social UI: LFG roles, languages, listing eligibility and category filters", function()
    local function f(ctx)
        local c = C_LFGList
        ctx.character({ player = { level = 20 }, lfg = { languages = { enUS = true }, activeEntry = { activityIDs = { 19 } },
            eligibility = { LFD = { canUse = false, failureReason = "level" }, PremadeGroup = { canUse = true } },
            results = { { searchResultID = 12, members = { { assignedRole = "TANK" }, { assignedRole = "DAMAGER" }, { assignedRole = "NONE" } } } },
            categories = { [5] = { name = "Find" } }, activities = { [19] = { categoryID = 5, minLevelSuggestion = 40 },
            [20] = { categoryID = 5, maxLevelSuggestion = 10 } } } })
        c.GetLanguageSearchFilter().enUS = false
        local counts = c.GetSearchResultMemberCounts(12)
        local owner, b = CreateFrame("Frame"), CreateFrame("Button")
        b.Icon = b:CreateTexture()
        owner.CategoryButtons = { b }
        local a = J(counts.TANK, counts.DAMAGER, counts.HEALER, counts.NOROLE, c.GetLanguageSearchFilter().enUS, c.HasActiveEntryInfo(),
            table.concat(LFGUtil_GetFilteredActivities(5), ","), LFGListingCategorySelection_AddButton(owner, 1, 5), b:GetText(),
            C_LFGInfo.CanPlayerUsePremadeGroup(), C_LFGInfo.CanPlayerUseLFD())
        ctx.character({ lfg = {} })
        return J(a, c.HasActiveEntryInfo(), c.GetSearchResultMemberCounts(12) == nil, LFGListingCategorySelection_AddButton(owner, 1, 5))
    end
    for _, c in ipairs({ ERA, FOREVER }) do T.eq(ok(9, f, c), "returned [1|1|0|1|true|true|19|2|Find|true|false|level|false|true|1]") end
end)

test("social UI: chat color events, voice channel colors and mute override", function()
    local function f(ctx)
        local events = watch("UPDATE_CHAT_COLOR")
        local info = ChatTypeInfo.PARTY
        local r, g, b = info.r, info.g, info.b
        ChangeChatColor("PARTY", .1, .2, .3)
        ctx.advance(0)
        local v = { channels = { { channelID = 7, isActive = true, channelType = Enum.ChatChannelType.PrivateParty } },
            speakForMe = true, voices = { { voiceID = 1 }, { voiceID = 9 } }, voiceOptions = { [1] = 9 } }
        ctx.state({ voice = v })
        local frame = { Tab = ChatFrame3Tab, editBox = CreateFrame("EditBox") }
        frame.editBox.prompt = frame.editBox:CreateFontString(nil, nil, "GameFontNormal")
        frame.editBox.SetChatType = function(self, value) self.selected = value end
        frame.editBox.SetStickyType = function(self, value) self.sticky = value end
        VoiceTranscriptionFrame_UpdateVoiceTab(frame)
        VoiceTranscriptionFrame_UpdateEditBox(frame)
        local a = J(#events, frame.editBox.disableActivate, frame.editBox.selected, frame.Tab.selectedColorTable.g, Voice_GetVoiceChannelNotificationColor(7))
        v.muted = true; ctx.state({ voice = v })
        VoiceTranscriptionFrame_UpdateEditBox(frame)
        ChangeChatColor("PARTY", r, g, b)
        return J(a, frame.editBox.disableActivate, frame.Tab.selectedColorTable.g)
    end
    for _, c in ipairs({ ERA, FOREVER }) do T.eq(ok(9, f, c), "returned [1|false|VOICE_TEXT|0.2|0.1|0.2|0.3|true|0.2]") end
end)

test("social UI: Era voice selection falls back and ready listeners exclude the initiator", function()
    T.eq(ok(9, function(ctx)
        ctx.state({ voice = { voices = { { voiceID = 1 }, { voiceID = 9 } }, voiceOptions = { [1] = 9 } } })
        ShowReadyCheck("player", 10)
        local self = ReadyCheckFrame:IsShown() and not ReadyCheckListenerFrame:IsShown()
        ShowReadyCheck("party1", 8)
        local a = J(self, ReadyCheckListenerFrame:IsShown(), ReadyCheckFrame.initiator, TextToSpeech_GetSelectedVoice(1).voiceID, TextToSpeech_GetSelectedVoice(2).voiceID)
        ctx.state({ voice = false })
        return J(a, TextToSpeech_GetSelectedVoice(1) == nil)
    end, ERA), "returned [true|true|party1|9|1|true]")
end)

test("social UI: Forever invitation route and restrictions follow the matching game account", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ player = { faction = "Alliance" }, social = { connected = true, groups = { { groupGUID = "Team", members = { { guid = "Friend" } } } },
            bnet = { { games = { { clientProgram = "App" } } }, { games = {
                { clientProgram = "WoW", wowProjectID = WOW_PROJECT_ID, factionName = "Alliance", hasRealmInfo = false },
                { gameAccountID = 33, clientProgram = "WoW", wowProjectID = WOW_PROJECT_ID, factionName = "Alliance", hasRealmInfo = true, isOnline = true } } } } } })
        FriendsFrame_InviteOrRequestToJoin("Friend", 33)
        FriendsFrame_InviteOrRequestToJoin(nil, 33)
        local invites = ctx.character().social.gameInvites
        return J(invites[1].request, invites[2].request, FriendsFrame_GetInviteRestriction(1), FriendsFrame_GetInviteRestriction(2),
            FriendsFrame_GetInviteRestriction(3), FriendsFrame_GetFormattedCharacterName("", "Friend#1234", "WoW"))
    end, FOREVER), "returned [true|false|1|9|0|Friend]")
end)

test("social UI: Battle.net markup defaults, dropdown delegation and chat checkbox feedback", function()
    local function f()
        local old, play = UnitPopupManager, PlaySound
        local context, sounds = {}, {}
        UnitPopupManager = { OpenMenu = function(self, key, data) if data == context then return key end end }
        PlaySound = function(id) sounds[#sounds + 1] = id end
        local menu = UnitPopup_OpenMenu("PARTY", context)
        ChatConfigFrame_PlayCheckboxSound(true); ChatConfigFrame_PlayCheckboxSound(false)
        UnitPopupManager, PlaySound = old, play
        return J(menu, #sounds, sounds[1] ~= sounds[2], BNet_GetClientEmbeddedAtlas(nil, 16) == CreateAtlasMarkup("UI-ChatIcon-App", 16, 16, 0, 0),
            BNet_GetClientEmbeddedTexture(123, 64, 64, 14) == CreateTextureMarkup(123, 64, 64, 14, 14, 0, 1, 0, 1, 0, 0))
    end
    for _, c in ipairs({ ERA, FOREVER }) do T.eq(ok(9, f, c), "returned [PARTY|2|true|true|true]") end
end)

test("social UI: Forever channel display order and per-channel colors swap together", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ channels = { { name = "Blue" }, { name = "Red" } } })
        local a, b = ChatTypeInfo.CHANNEL1, ChatTypeInfo.CHANNEL2
        ChatConfigChannelSettings_SwapChannelsByIndex(1, 2)
        local name = select(2, GetChannelName(1))
        local changed = ChatTypeInfo.CHANNEL2 == a and ChatTypeInfo.CHANNEL1 == b
        ChatConfigChannelSettings_SwapChannelsByIndex(1, 2)
        return J(name, changed, ChatTypeInfo.CHANNEL1 == a)
    end, FOREVER), "returned [Red|true|true]")
end)

test("level 9 character: the idle character is the same as before (no gear, empty bags, no group, no target)", function()
    T.eq(ok(9, function()
        return J(GetInventoryItemLink("player", 1), C_Container.GetContainerNumSlots(0), J(C_Container.GetContainerNumFreeSlots(0)), C_Container.GetContainerNumSlots(1),
            GetNumGroupMembers(), IsInGroup(), UnitExists("target"), UnitExists("player"), GetMoney(), J(GetNumQuestLogEntries()), GetNumSpellTabs(),
            UnitName("target"), IsInGuild(), GetNumFactions(), HasNewMail(), GetInboxNumItems(), GetCursorInfo(), GetNumSkillLines(), IsInInstance(),
            UnitName("player"), UnitHealth("player"), UnitHealth("target"), GetCursorPosition())
    end, ERA), "returned [nil|20|20|0|0|0|false|false|true|0|0|0|1|nil|false|0|false|0|nil|0|false|Tester|100|0|960|540]")
end)

for _, toc in ipairs({ERA, FOREVER}) do
    test("resurrection engine: " .. toc .. " each new offer sends its inviter once while dead", function()
        T.eq(ok(9, function(ctx)
            local events = watch("RESURRECT_REQUEST")
            local offer = {name="Guide"}
            ctx.character({player={resurrectOffer=offer}})
            ctx.character({player={dead=true,resurrectOffer=offer}})
            ctx.character({player={dead=true,resurrectOffer=offer}})
            DeclineResurrect()
            ctx.character({player={dead=true,resurrectOffer=offer}})
            ctx.character({player=false})
            return J(unpack(events))
        end, toc), "returned [RESURRECT_REQUEST|Guide|RESURRECT_REQUEST|Guide]")
    end)

    test("resurrection engine: " .. toc .. " interacting with a spirit healer as a ghost requests confirmation", function()
        T.eq(ok(9, function(ctx)
            local events = watch("CONFIRM_XP_LOSS")
            local healer = Enum.PlayerInteractionType.SpiritHealer
            ctx.character({interaction={type=healer}})
            ctx.character({interaction=false})
            ctx.character({player={ghost=true},interaction={type=healer,closed=true}})
            C_PlayerInteractionManager.ReopenInteraction()
            ctx.character({interaction={type=healer}})
            ctx.character({interaction=false})
            ctx.character({interaction={type=healer,valid=false}})
            ctx.character({interaction=false})
            ctx.character({interaction={type=healer}})
            return J(unpack(events))
        end, toc), "returned [CONFIRM_XP_LOSS|CONFIRM_XP_LOSS]")
    end)

    test("binder engine: " .. toc .. " pending bind locations request confirmation before binding", function()
        T.eq(ok(9, function(ctx)
            local events = watch("CONFIRM_BINDER")
            ctx.character({player={bindLocation="Old",pendingBindLocation="Inn"}})
            ctx.character({player={bindLocation="Old",pendingBindLocation="Inn"}})
            assert(GetBindLocation() == "Old")
            ctx.character({player={bindLocation="Old",pendingBindLocation="Camp"}})
            ctx.character({player={bindLocation="Old"}})
            return J(unpack(events))
        end, toc), "returned [CONFIRM_BINDER|Inn|CONFIRM_BINDER|Camp]")
    end)

    test("resurrection engine: " .. toc .. " release countdown and suppression use separate clocks", function()
        T.eq(ok(9, function(ctx)
            ctx.character({player={dead=true,releaseTime=5,noReleaseDuration=2}})
            local before = J(GetReleaseTimeRemaining(),HasNoReleaseAura())
            RepopMe()
            assert(UnitIsDead("player"))
            ctx.advance(2)
            local after = J(GetReleaseTimeRemaining(),HasNoReleaseAura())
            ctx.state({flags={encounterSuppressingRelease=true}})
            RepopMe()
            assert(UnitIsDead("player"))
            ctx.state({flags={encounterSuppressingRelease=false}})
            RepopMe()
            assert(UnitIsGhost("player") and GetReleaseTimeRemaining()==0)
            ctx.character({player={dead=true,noReleaseUntilCancelled=true}})
            local indefinite = J(GetReleaseTimeRemaining(),HasNoReleaseAura())
            RepopMe()
            assert(UnitIsDead("player"))
            ctx.character({player={dead=true,cannotBeResurrected=true,resurrectOffer={name="Guide"}}})
            AcceptResurrect()
            assert(CannotBeResurrected() and UnitIsDead("player"))
            return before,after,indefinite
        end, toc), "returned [5|true|2|false, 3|false|0|false, -1|true|0|true]")
    end)
    test("resurrection engine: " .. toc .. " decline and timeout clear only the offer, acceptance revives once", function()
        T.eq(ok(9, function(ctx)
            local function offer()
                ctx.character({player={dead=true,health=0,resurrectOffer={name="Guide"},
                    selfResurrectOptions={{id=4,optionType=0,canUse=true}}}})
            end
            offer()
            DeclineResurrect()
            AcceptResurrect()
            local declined = J(ResurrectGetOfferer()==nil,UnitIsDead("player"),#C_DeathInfo.GetSelfResurrectOptions())
            offer()
            TimeoutResurrect()
            local expired = J(ResurrectGetOfferer()==nil,UnitIsDead("player"))
            offer()
            local got = watch("PLAYER_ALIVE","UNIT_HEALTH")
            AcceptResurrect()
            AcceptResurrect()
            return J(declined,expired,UnitIsDeadOrGhost("player"),UnitHealth("player")>0,
                ResurrectGetOfferer()==nil,C_DeathInfo.GetSelfResurrectOptions()==nil,#got)
        end, toc), "returned [true|true|1|true|true|false|true|true|true|2]")
    end)
    test("resurrection engine: " .. toc .. " only timed and sickness offers wait for corpse recovery", function()
        T.eq(ok(9, function(ctx)
            local function accept(timer, sickness)
                ctx.character({player={ghost=true,health=0,resurrectOffer={name="Guide",timer=timer,sickness=sickness}},
                    location={corpse={recoveryDelay=2}}})
                AcceptResurrect()
                return UnitIsGhost("player") and ResurrectGetOfferer() or "alive"
            end
            local timed = accept(true,false)
            local sick = accept(false,true)
            ctx.advance(2)
            AcceptResurrect()
            return J(timed,sick,UnitIsGhost("player"),accept(false,false),GetCorpseRecoveryDelay())
        end, toc), "returned [Guide|Guide|false|alive|0]")
    end)
    test("resurrection engine: " .. toc .. " corpse recovery needs a ghost and an expired delay", function()
        T.eq(ok(9, function(ctx)
            ctx.character({player={dead=true,health=0}})
            RetrieveCorpse()
            local dead = UnitIsDead("player")
            RepopMe()
            RetrieveCorpse()
            local missing = UnitIsGhost("player")
            ctx.character({location={corpse={mapID=1411,x=.5,y=.6,recoveryDelay=2}}})
            local got = watch("PLAYER_UNGHOST")
            RetrieveCorpse()
            local early = UnitIsGhost("player")
            ctx.advance(2)
            RetrieveCorpse()
            RetrieveCorpse()
            return J(dead,missing,early,UnitIsDeadOrGhost("player"),UnitHealth("player")>0,
                C_DeathInfo.GetCorpseMapPosition(1411)==nil,#got)
        end, toc), "returned [true|true|true|false|true|true|1]")
    end)
    test("death inventory: " .. toc .. " death release, corpse, selectable graveyards and detached map pins", function()
        T.eq(ok(9, function(ctx)
            local d = C_DeathInfo
            ctx.character({location = {mapID = 1411, corpse = {mapID=1411,x=.5,y=.6}, deathRelease = {mapID=1411,x=.3,y=.4},
                maps = {[1411] = {graveyards = {
                    {graveyardID=40,position={x=.1,y=.2},name="North",isGraveyardSelectable=true},
                    {graveyardID=41,position={x=.7,y=.8},name="South",isGraveyardSelectable=false}}}}}})
            local rows = d.GetGraveyardsForMap(1411)
            rows[1].position.x, rows[1].name = .9, "Changed"
            local first = d.GetGraveyardsForMap(1411)[1]
            local got = watch("CEMETERY_PREFERENCE_UPDATED")
            SetCemeteryPreference(40)
            SetCemeteryPreference(40)
            SetCemeteryPreference(41)
            return J(first.name, J(first.position:GetXY()), #d.GetGraveyardsForMap(1412), J(d.GetDeathReleasePosition(1411):GetXY()),
                J(d.GetCorpseMapPosition(1411):GetXY()), d.GetDeathReleasePosition(1412)==nil, IsCemeterySelectionAvailable(), GetCemeteryPreference(), #got)
        end, toc), "returned [North|0.1|0.2|0|0.3|0.4|0.5|0.6|true|true|40|1]")
    end)
    test("death inventory: " .. toc .. " absent offer is falsey and recovery clears the offer", function()
        T.eq(ok(9, function(ctx)
            local idle = ResurrectGetOfferer() == nil
            ctx.character({player={dead=true, health=0, resurrectOffer={name="Guide", timer=true},
                selfResurrectOptions={{id=4,optionType=0,canUse=true}}}})
            local offered = J(ResurrectGetOfferer(),ResurrectHasSickness(),ResurrectHasTimer())
            C_DeathInfo.UseSelfResurrectOption(0,4)
            local clear = J(ResurrectGetOfferer()==nil,ResurrectHasTimer())
            ctx.character({player={ghost=true,resurrectOffer={name="Friend",sickness=true}}})
            return J(idle,offered,clear,ResurrectGetOfferer(),ResurrectHasSickness(),ResurrectHasTimer())
        end, toc), "returned [true|Guide|false|true|true|false|Friend|true|false]")
    end)
    test("death inventory: " .. toc .. " resurrection rechecks type, id and usability and consumes a valid choice once", function()
        T.eq(ok(9, function(ctx)
            local d = C_DeathInfo
            local idle = select("#", d.GetSelfResurrectOptions())
            ctx.character({player = {dead=true,health=0,maxHealth=30,selfResurrectOptions={
                {id=12,optionType=1,name="Item",canUse=false,isLimited=false,priority=1},
                {id=12,optionType=0,name="Spell",canUse=true,isLimited=true,priority=2,health=20},
                {id=13,optionType=0,name="Other",canUse=true,isLimited=false,priority=3}}}})
            d.GetSelfResurrectOptions()[1].canUse = true
            local got = watch("PLAYER_ALIVE")
            d.UseSelfResurrectOption(1,12)
            d.UseSelfResurrectOption(0,99)
            local before = J(UnitIsDead("player"), #got, d.GetSelfResurrectOptions()[1].canUse)
            local choice = GameDialogDefsUtil.GetSelfResurrectDialogOptions()
            d.UseSelfResurrectOption(0,12)
            d.UseSelfResurrectOption(0,12)
            return J(idle, before, choice.id, UnitIsDead("player"), UnitHealth("player"), #got, d.GetSelfResurrectOptions()==nil)
        end, toc), "returned [0|true|0|false|13|false|20|1|true]")
    end)
    test("death inventory: " .. toc .. " summon prompt and unit status agree on acceptance, cancellation and expiry", function()
        T.eq(ok(9, function(ctx)
            local s, i = C_SummonInfo, C_IncomingSummon
            local got = watch("CONFIRM_SUMMON")
            local function read() return J(s.GetSummonConfirmTimeLeft(), i.HasIncomingSummon("player"), i.IncomingSummonStatus("player")) end
            local idle = read()
            local spec = {player={summon={timeLeft=5, reason=1, areaName="Hall", summoner="Friend", skippingStartExperience=true}}}
            ctx.character(spec)
            ctx.advance(2)
            local prompt = J(read(), s.GetSummonConfirmAreaName(), s.GetSummonConfirmSummoner(), s.GetSummonReason(),
                s.IsSummonSkippingStartExperience(), got[1])
            s.ConfirmSummon()
            s.CancelSummon()
            local accepted = read()
            ctx.character(spec)
            s.CancelSummon()
            local declined = read()
            ctx.character(spec)
            ctx.advance(6)
            s.ConfirmSummon()
            return J(idle, prompt, accepted, declined, read(), s.GetSummonConfirmSummoner()==nil, #got)
        end, toc), "returned [0|false|0|3|true|1|Hall|Friend|1|true|CONFIRM_SUMMON|1|true|0|true|2|0|true|3|0|false|0|true|3]")
    end)
end

test("death inventory: reject incomplete or mistyped offers", function()
    charError({player={releaseTime=-1}}, "releaseTime")
    charError({player={noReleaseDuration="2"}}, "noReleaseDuration")
    charError({player={noReleaseUntilCancelled=1}}, "noReleaseUntilCancelled")
    charError({player={cannotBeResurrected="yes"}}, "cannotBeResurrected")
    charError({player={resurrectOffer={name=""}}}, "resurrectOffer")
    charError({player={resurrectOffer={name="Guide",timer=1}}}, "resurrectOffer")
end)

test("encounter state: death recaps keep historical health and events separate from corpse recovery", function()
    local function f(ctx)
        ctx.character({ player = { maxHealth = 15, dead = true }, location = { corpse = { recoveryDelay = 4 } },
            encounters = { latestRecapID = 8, recaps = { [8] = { link = "death:8", maxHealth = 300, events = { { amount = 45 }, { amount = 10 } } },
            [9] = { maxHealth = 490, events = { { amount = 17 } } } } } })
        local c = C_DeathRecap
        c.GetRecapEvents()[1].amount = 0
        local a = J(c.GetRecapMaxHealth(), c.GetRecapMaxHealth(9), c.GetRecapLink(), #c.GetRecapEvents(), DeathRecap_GetEvents(8)[1].amount,
            c.GetRecapEvents(9)[1].amount, c.HasRecapEvents(), c.HasRecapEvents(99), #c.GetRecapEvents(99), GetCorpseRecoveryDelay())
        ctx.advance(2)
        local half = GetCorpseRecoveryDelay()
        ctx.advance(3)
        return J(a, half, GetCorpseRecoveryDelay())
    end
    for _, client in ipairs({ ERA, FOREVER }) do T.eq(ok(9, f, client), "returned [300|490|death:8|2|45|17|true|false|0|4|2|0]") end
end)

for _, toc in ipairs({ ERA, FOREVER }) do
    test("journal census: " .. toc .. " boss pins and section ancestry exclude siblings and cycles", function()
        T.eq(ok(9, function(ctx)
            local c = C_EncounterJournal
            ctx.character({ journal = { tiers = { { instances = { { id = 12, mapID = 9, dungeonAreaMapID = 21, name = "Raid", encounters = {
                { id = 15, name = "First", rootSectionID = 4, mapX = 0.3, mapY = 0.5, complete = true },
                { id = 16, uiMapID = 22, mapX = 0, mapY = 1 },
            } } } } }, entrances = { [3] = { { areaPoiID = 10, journalInstanceID = 12, position = { x = 0.4, y = 0.2 } } } },
                sections = { [4] = { firstChildSectionID = 5 }, [5] = { siblingSectionID = 6 },
                    [6] = { firstChildSectionID = 7 }, [7] = { siblingSectionID = 6 } } } })
            local rows = c.GetEncountersOnMap(21)
            c.GetDungeonEntrancesForMap(3)[1].position.x = 0
            local a = J(#rows, rows[1].encounterID, c.GetEncountersOnMap(22)[1].mapX, #c.GetEncountersOnMap(9),
                c.GetDungeonEntrancesForMap(3)[1].position.x, c.IsEncounterComplete(15), c.IsEncounterComplete(16))
            return J(a, select(4, EJ_GetMapEncounter(21, 1)), select(6, EJ_GetMapEncounter(21, 1)), J(EJ_GetSectionPath(7)),
                select("#", EJ_GetSectionPath(99)), c.GetEncounterJournalLink(Enum.JournalLinkTypes.Encounter, 15, "First", 2))
        end, toc), "returned [1|15|0|0|0.4|true|false|First|15|7|6|4|0||cff66bbff|Hjournal:1:15:2|h[First]|h|r]")
    end)

    test("journal census: " .. toc .. " search indexes sections and loot independently of class filters", function()
        T.eq(ok(9, function(ctx)
            local c = C_EncounterJournal
            ctx.character({ journal = { tiers = { { instances = { { id = 1, name = "Cave", isRaid = true, contentTuningID = 8,
                encounters = { { id = 2, name = "Troll", rootSectionID = 3, creatures = { { id = 4, name = "Guard" } } } },
                loot = { { lootID = 5, itemID = 41, name = "Helm", link = "Link", classID = 2, encounterID = 2 } } } } } },
                sections = { [3] = { title = "Cry" } } } })
            EJ_SelectInstance(1)
            EJ_SetDifficulty(3)
            EJ_SetLootFilter(1, 0)
            EJ_SetSearch("hELM")
            local a = J(EJ_GetNumLoot(), c.InstanceHasLoot(), EJ_InstanceIsRaid(), EJ_GetContentTuningID(),
                EJ_GetSearchSize(), EJ_GetSearchProgress(), EJ_IsSearchFinished(), EJ_GetNumSearchResults(), EJ_GetSearchResult(1))
            c.GetLootInfo(5).name = "changed"
            EJ_ResetLootFilter()
            EJ_SetSearch("cry")
            local b = J(c.GetLootInfo(5).name, c.GetLootInfo(41) == nil, EJ_GetNumLoot(), EJ_GetNumSearchResults(), J(EJ_GetSearchResult(1)))
            EJ_ClearSearch()
            local n = EJ_GetNumSearchResults()
            EJ_SetSearch("Guard")
            local t = select(2, EJ_GetSearchResult(1))
            EJ_EndSearch()
            c.SetTab(3)
            return J(a, b, n, t, EJ_GetNumSearchResults(), EJ_GetSearchSize(), EJ_GetInvTypeSortOrder(18),
                EJ_GetInvTypeSortOrder(21), ctx.character().journal.tab)
        end, toc), "returned [0|true|true|8|5|5|true|1|5|0|3|1|2|Link|Helm|true|1|1|3|3|3|1|2|nil|0|2|0|0|1|14|3]")
    end)
end

test("journal census: Forever previews invalidate loot and close resets transient state", function()
    T.eq(ok(9, function(ctx)
        local c = C_EncounterJournal
        ctx.character({ journal = { tiers = { {}, { instances = { { id = 12, difficulties = { 3 } } } } }, defaultTier = 2,
            baseDifficulties = { [17] = 3 } } })
        c.OnOpen()
        c.InitalizeSelectedTier()
        EJ_SelectInstance(12)
        c.SetPreviewMythicPlusLevel(4)
        c.SetPreviewPvpTier(6)
        c.StartArathiRPE()
        local x = ctx.character().journal
        local a = J(x.open, EJ_GetCurrentTier(), c.GetBaseDifficultyID(17), c.InstanceHasDifficultyID(3),
            c.InstanceHasDifficultyID(4), x.previewMythicPlusLevel, x.previewPvpTier, x.arathiRPE, EJ_IsLootListOutOfDate())
        c.OnClose()
        x = ctx.character().journal
        return J(a, x.open, x.previewMythicPlusLevel, x.previewPvpTier, EJ_IsLootListOutOfDate())
    end, FOREVER), "returned [true|2|3|true|false|4|6|true|true|false|nil|nil|false]")
end)

test("encounter state: journal selections, shared loot, filters and section links use one catalog", function()
    local function f(ctx)
        local j = C_EncounterJournal
        ctx.character({ journal = { tiers = { { instances = {} }, { instances = { {
            id = 10, name = "Vault", mapID = 101, difficulties = { 1, 2 },
            encounters = { { id = 11, name = "Left", rootSectionID = 14, creatures = { { id = 33 } } }, { id = 12, name = "Right" } },
            loot = { { itemID = 90, encounterIDs = { 11, 12 }, name = "Ring", filterType = 12 },
                { itemID = 91, encounterID = 11, name = "Hat", filterType = 0, specID = 71, classID = 1 },
                { itemID = 92, encounterID = 12, name = "Glove", filterType = 6, difficultyID = 2 } }
        } } } }, sections = { [14] = { title = "Phase", firstChildSectionID = 15 }, [15] = { title = "Dance", iconFlags = { 3, 1 } } } } })
        EJ_SelectTier(2); EJ_SelectInstance(10); EJ_SetDifficulty(1)
        local first = j.GetLootInfoByIndex(1)
        first.name = "changed"
        local a = J(EJ_GetInstanceByIndex(1, false), EJ_GetInstanceInfo(), EJ_GetEncounterInfoByIndex(1), EJ_GetNumLoot(),
            EJ_GetNumEncountersForLootByIndex(1), j.GetLootInfoByIndex(1).name, j.GetLootInfoByIndex(1, 2).encounterID,
            j.GetLootInfoByIndex(1, 3) == nil, j.GetInstanceForGameMap(101), EJ_HandleLinkPath(Enum.JournalLinkTypes.Section, 15))
        EJ_SelectEncounter(11)
        j.SetSlotFilter(Enum.ItemSlotFilterType.Head)
        local hat = j.GetLootInfoByIndex(1).itemID
        EJ_SetLootFilter(1, 72)
        local b = J(hat, EJ_GetNumLoot(), EJ_GetCreatureInfo(1), EJ_GetLootFilter())
        j.ResetSlotFilter(); EJ_SetLootFilter(0, 0); EJ_SelectEncounter(12); EJ_SetDifficulty(2)
        local c = J(EJ_GetNumLoot(), j.GetLootInfoByIndex(2).itemID, table.concat(j.GetSectionIconFlags(15), ","))
        EJ_SelectTier(1)
        return J(a, b, c, EJ_GetNumLoot())
    end
    for _, client in ipairs({ ERA, FOREVER }) do T.eq(ok(9, f, client), "returned [10|Vault|Left|2|2|Ring|12|true|10|10|11|15|2|91|0|33|1|72|2|92|3,1|0]") end
end)

test("encounter state: encounter controls round trip independently of warning visibility", function()
    local function f(ctx)
        ctx.state({ flags = { encounterInProgress = true, encounterSuppressingRelease = true, encounterLimitingResurrections = true,
            showTimelineForEncounter = true } })
        local c, w = C_InstanceEncounter, C_EncounterWarnings
        w.SetPlayCustomSoundsWhenHidden(true); w.SetWarningsShown(false)
        local a = J(IsEncounterInProgress(), IsEncounterSuppressingRelease(), IsEncounterLimitingResurrections(), c.ShouldShowTimelineForEncounter(),
            w.GetPlayCustomSoundsWhenHidden(), w.GetWarningsShown())
        w.SetWarningsShown(true); w.SetPlayCustomSoundsWhenHidden(false)
        ctx.state({ flags = {} })
        return J(a, c.IsEncounterInProgress(), c.IsEncounterSuppressingRelease(), c.IsEncounterLimitingResurrections(),
            c.ShouldShowTimelineForEncounter(), w.GetWarningsShown(), w.GetPlayCustomSoundsWhenHidden())
    end
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, f, client), "returned [true|true|true|true|true|false|false|false|false|false|true|false]")
    end
end)

test("encounter state: lifecycle notifies only when the in-progress flag changes", function()
    local function f(ctx)
        local results = {}
        local frame = CreateFrame("Frame")
        frame:RegisterEvent("ENCOUNTER_STATE_CHANGED")
        frame:SetScript("OnEvent", function(_, _, inProgress)
            results[#results + 1] = J(inProgress, C_InstanceEncounter.IsEncounterInProgress())
        end)
        local lifecycle = { encounterID = 42, encounterName = "Keeper", difficultyID = 2, groupSize = 2 }
        ctx.character({ encounters = { lifecycle = lifecycle } })
        ctx.character({ encounters = { lifecycle = lifecycle } })
        ctx.advance(0)
        lifecycle.success, lifecycle.encounterUnitStatus = 0, {}
        ctx.character({ encounters = { lifecycle = lifecycle } })
        ctx.character({ encounters = false })
        ctx.advance(0)
        lifecycle.success, lifecycle.encounterUnitStatus = nil, nil
        ctx.character({ encounters = { lifecycle = lifecycle } })
        ctx.advance(0)
        ctx.character({ encounters = false })
        ctx.character({ encounters = false })
        ctx.advance(0)
        return table.concat(results, ",")
    end
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, f, client), "returned [true|true,false|false,true|true,false|false]")
    end
end)

test("encounter state: Forever opens only a loaded recap frame", function()
    T.eq(ok(9, function()
        local savedLoad, savedFrame = DeathRecap_LoadUI, DeathRecapFrame
        local opened = {}
        DeathRecapFrame = { OpenRecap = function(_, id) opened[#opened + 1] = id end }
        DeathRecap_LoadUI = function() return false end
        OpenDeathRecapUI(31)
        DeathRecap_LoadUI = function() return true end
        OpenDeathRecapUI(32)
        DeathRecap_LoadUI, DeathRecapFrame = savedLoad, savedFrame
        return table.concat(opened, ",")
    end, FOREVER), "returned [32]")
end)

test("encounter state: modified map and follower status track the active instance", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ instance = { instanceID = 45, type = "party", followerDungeon = true, modified = { normalItemLevel = 50 } } })
        local get = C_ModifiedInstance.GetModifiedInstanceInfoFromMapID
        get(45).normalItemLevel = 0
        local a = J(C_LFGInfo.IsInLFGFollowerDungeon(), get(45).normalItemLevel, get(99) == nil)
        ctx.character({ instance = false })
        return J(a, C_LFGInfo.IsInLFGFollowerDungeon(), get(45) == nil)
    end, FOREVER), "returned [true|50|true|false|true]")
end)

test("panel edges: open transitions leave background datasets quiet", function()
    -- With the UI source an open auction state loads the stock auction house, which needs the recorded item class names.
    withRealData()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local got = watch("TRADE_SKILL_SHOW", "TRAINER_SHOW", "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED")
            local function panels(open)
                ctx.character({ tradeskill = { name = "Cooking", open = open }, trainer = { services = {}, open = open } })
                ctx.state({ auctions = { open = open } })
            end
            panels(false)
            assert(#got == 0)
            panels(true)
            panels(true)
            panels(false)
            if CloseCraft then
                local craft = watch("CRAFT_SHOW")
                ctx.character({ craft = { open = true, name = "Craft" } })
                ctx.character({ craft = { open = true, name = "Craft" } })
                assert(#craft == 1)
            end
            return table.concat(got, ",")
        end, client, {}), "returned [TRADE_SKILL_SHOW,TRAINER_SHOW,AUCTION_HOUSE_SHOW,AUCTION_HOUSE_CLOSED]") -- {}: a client built now
    end
end)

test("spell edges: Era legacy queries follow spellbook and pet slots", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ spellbook = { tabs = { { spells = {
            { id = 777710, name = "Spark", levelLearned = 8, abilityRank = 2, autoAttack = true },
            { id = 777711, name = "Bolt", levelLearned = 8, consumable = true, classTalent = true },
        } } } }, pet = { name = "Pet", actions = { { spellID = 777712, levelLearned = 4 } } },
            cooldowns = { spells = { [777710] = { lossOfControl = { start = 2, duration = 7 } },
                [777712] = { lossOfControl = { start = 3, duration = 5 } } } } })
        local levels = J(GetSpellLevelLearned("Spark"), GetSpellAvailableLevel(2, "spell"),
            GetSpellLevelLearned(1, "pet"), GetSpellRank(777710), GetCurrentLevelSpells(8))
        local flags = J(DoesSpellExist("Bolt"), DoesSpellExist(777710), DoesSpellExist(99999999),
            IsAttackSpell("Spark"), IsAttackSpell(2, "spell"), IsTalentSpell(2, "spell"), IsConsumableSpell("Bolt"))
        return J(levels, flags, J(GetSpellLossOfControlCooldown("Spark")), GetSpellLossOfControlCooldown(1, "pet"))
    end, ERA), "returned [8|8|4|2|777710|777711|true|true|false|true|false|true|true|2|7|3|5]")
end)

test("spell edges: Era pet commands and bank slots share autocast state", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ spellbook = { tabs = { { spells = { { id = 10, name = "Bolt", hidden = true, autoCastAllowed = true } } } } },
            pet = { name = "Pet", actions = { { name = "Bite", spellID = 22, autoCastAllowed = true }, { name = "Wait" } } } })
        local got = watch("PET_BAR_UPDATE")
        EnableSpellAutocast("Bite")
        EnableSpellAutocast(22)
        assert(select(6, GetPetActionInfo(1)))
        DisableSpellAutocast(1, "pet")
        ToggleSpellAutocast(22)
        ToggleSpellAutocast(2, "pet")
        EnableSpellAutocast(1, "spell")
        local a = J(GetSpellAutocast(10))
        ToggleSpellAutocast("Bolt")
        return J(a, IsSpellHidden(1, "spell"), IsSpellHidden(1, "pet"), #got,
            select(2, GetSpellAutocast("Bite")), select(2, GetSpellAutocast(1, "spell")))
    end, ERA), "returned [true|true|true|false|3|true|false]")
end)

test("spell edges: Forever level link reads the book and action slots", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ spellbook = { tabs = { { spells = { { id = 12, levelLinkLocked = true } } } } },
            actionbars = { [4] = { type = "spell", id = 71, levelLinkLocked = true } } })
        local locked = C_LevelLink.IsSpellLocked
        return J(locked(12), locked(71), locked(72))
    end, FOREVER), "returned [true|true|false]")
end)

test("spell edges: automatic repeat transitions only notify on changes", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ spellbook = { tabs = { { spells = { { id = 75, autoRepeat = true }, 76 } } } } })
            local events = watch("START_AUTOREPEAT_SPELL", "STOP_AUTOREPEAT_SPELL")
            ctx.character({ active = { 76 } })
            ctx.character({ active = { 75 } })
            ctx.character({ active = { 75, 76 } })
            if C_Spell.CancelAutoRepeatSpell then C_Spell.CancelAutoRepeatSpell() end
            ctx.character({ active = false })
            return table.concat(events, ",")
        end, toc), "returned [START_AUTOREPEAT_SPELL,STOP_AUTOREPEAT_SPELL]")
    end
end)

test("spell dispatch: targeting rejects invalid units, commits once and stops a player cast", function()
    local function f(ctx)
        ctx.character({ spellbook = { tabs = { { spells = { { id = 99, name = "Bolt", harmful = true, castTime = 2000 },
            { id = 100, name = "Heal", helpful = true, castTime = 1500 }, { id = 101, passive = true } } } } },
            focus = { name = "Foe", hostile = true }, mouseover = { name = "Far", hostile = true, inRange = false } })
        local got = watch("UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP")
        CastSpell(1, "spell")
        local pending = J(SpellIsTargeting(), SpellCanTargetUnit("player"), SpellCanTargetUnit("focus"), SpellCanTargetUnit("mouseover"),
            IsSelectedSpellBookItem(1, "spell"), IsSelectedSpellBookItem(2, "spell"))
        SpellTargetUnit("player")
        local rejected = SpellIsTargeting()
        SpellTargetUnit("focus")
        local started = J(SpellIsTargeting(), UnitCastingInfo("player"), UnitSpellTargetName("player"), SpellStopCasting(), UnitCastingInfo("player") == nil)
        CastSpellByName("Heal", "player")
        local heal = UnitCastingInfo("player")
        SpellStopCasting()
        CastSpellByID(99)
        local cancel = SpellStopTargeting()
        CastSpellByID(101); CastSpellByID(999)
        return J(pending, rejected, started, heal, cancel, SpellIsTargeting(), #got)
    end
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, f, client), "returned [true|false|true|false|true|false|true|false|Bolt|Foe|true|true|Heal|true|false|4]")
    end
end)

test("spell dispatch: accepted player requests share a GUID with their cast", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ spellbook = { tabs = { { spells = {
                { id = 99, harmful = true, castTime = 2000 }, 100, { id = 101, passive = true } } } } },
                focus = { name = "Foe", hostile = true } })
            local seen, request = {}, nil
            local f = CreateFrame("Frame")
            for _, name in ipairs({ "UNIT_SPELLCAST_SENT", "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_SUCCEEDED" }) do
                f:RegisterEvent(name)
            end
            f:SetScript("OnEvent", function(_, event, unit, a, b, c)
                assert(unit == "player")
                if event == "UNIT_SPELLCAST_SENT" then
                    assert(not request and type(b) == "string" and b ~= "")
                    request = { guid = b, id = c }
                    seen[#seen + 1] = a .. ":" .. c
                else
                    assert(request and request.guid == a and request.id == b)
                    request = nil
                    seen[#seen + 1] = event
                end
            end)
            CastSpellByID(101)
            CastSpellByID(99)
            SpellTargetUnit("player")
            assert(#seen == 0)
            SpellTargetUnit("focus")
            SpellStopCasting()
            CastSpellByID(100)
            return table.concat(seen, ",")
        end, client), "returned [Foe:99,UNIT_SPELLCAST_START,:100,UNIT_SPELLCAST_SUCCEEDED]")
    end
end)

for _, toc in ipairs({ ERA, FOREVER }) do
    test("spell transitions: " .. toc .. " queue cancellation leaves the running spell alone", function()
        T.eq(ok(9, function(ctx)
            local cast = { name = "Test", spellID = 77, queuedSpellID = 88, duration = 2 }
            ctx.character({ casting = { player = cast } })
            local before = J(C_Spell.IsCurrentSpell(77), C_Spell.IsCurrentSpell(88))
            SpellCancelQueuedSpell()
            SpellCancelQueuedSpell()
            local after = J(C_Spell.IsCurrentSpell(77), C_Spell.IsCurrentSpell(88), (UnitCastingInfo("player")))
            ctx.advance(3)
            return J(before, after, C_Spell.IsCurrentSpell(77))
        end, toc), "returned [true|true|true|false|Test|false]")
    end)
    test("spell transitions: " .. toc .. " reticle identity survives until cancellation or placement", function()
        T.eq(ok(9, function(ctx)
            ctx.character({ spellbook = { tabs = { { spells = { { id = 92, name = "Ground", groundTarget = true } } } } } })
            local got, current, first = {}, nil, nil
            local f = CreateFrame("Frame")
            for _, event in ipairs({ "UNIT_SPELLCAST_RETICLE_TARGET", "UNIT_SPELLCAST_RETICLE_CLEAR",
                "CURRENT_SPELL_CAST_CHANGED", "UNIT_SPELLCAST_SENT" }) do f:RegisterEvent(event) end
            f:SetScript("OnEvent", function(_, event, unit, id, spell)
                if event == "CURRENT_SPELL_CAST_CHANGED" then
                    got[#got + 1] = J(unit, SpellIsTargeting())
                elseif event == "UNIT_SPELLCAST_SENT" then
                    assert(spell == current)
                    got[#got + 1] = "sent"
                else
                    assert(unit == "player" and spell == 92 and type(id) == "string")
                    if event == "UNIT_SPELLCAST_RETICLE_TARGET" then
                        assert(first ~= id)
                        first, current = id, id
                    else assert(current == id) end
                end
            end)
            CastSpellByID(92)
            assert(SpellStopTargeting() and not SpellStopTargeting())
            CastSpellByID(92)
            CastSpellByID(92, "cursor")
            return table.concat(got, ",")
        end, toc), "returned [false|true,true|false,false|true,false|false,sent]")
    end)
    test("spell transitions: " .. toc .. " explicit staged channels use empower callbacks", function()
        T.eq(ok(9, function(ctx)
            local got = watch("UNIT_SPELLCAST_EMPOWER_START", "UNIT_SPELLCAST_EMPOWER_UPDATE",
                "UNIT_SPELLCAST_EMPOWER_STOP", "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_STOP")
            local cast = { name = "Test", channel = true, castID = "Cast-2", spellID = 92, castBarID = 7,
                duration = 2, empower = { stages = { 1, 1 } } }
            ctx.character({ casting = { player = cast } })
            cast.duration = 3
            ctx.character({ casting = { player = cast } })
            ctx.character({ casting = { player = cast } })
            SpellStopCasting()
            return table.concat(got, ",")
        end, toc), "returned [UNIT_SPELLCAST_EMPOWER_START|player|Cast-2|92|7,UNIT_SPELLCAST_EMPOWER_UPDATE|player|Cast-2|92|7,"
            .. "UNIT_SPELLCAST_EMPOWER_STOP|player|Cast-2|92|false|nil|7]")
    end)
    test("spell transitions: " .. toc .. " cursor swaps preserve the grid until cleared", function()
        T.eq(ok(9, function(ctx)
            ctx.character({ actionbars = { { type = "spell", id = 92 }, { type = "macro", id = 1 } },
                pet = { name = "Pet", actions = { { name = "Bite", spellID = 17 } } } })
            local got = watch("ACTIONBAR_SHOWGRID", "ACTIONBAR_HIDEGRID", "PET_BAR_SHOWGRID", "PET_BAR_HIDEGRID")
            PickupAction(1)
            PlaceAction(2)
            ClearCursor()
            PickupPetAction(1)
            ClearCursor()
            ClearCursor()
            return table.concat(got, ",")
        end, toc), "returned [ACTIONBAR_SHOWGRID,ACTIONBAR_HIDEGRID,PET_BAR_SHOWGRID,PET_BAR_HIDEGRID]")
    end)
end

test("spell transitions: Forever records resolved action release arguments", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ actionbars = { { type = "spell", id = 92 } } })
        UseAction(1, "target", "LeftButton", true)
        ReleaseAction(1, "target", "LeftButton")
        ReleaseAction(2, "target", "LeftButton")
        local used = ctx.state().used
        return J(#used, used[1].kind, used[2].kind, used[2].slot, used[2].unit, used[2].button)
    end, FOREVER), "returned [2|action|actionrelease|1|target|LeftButton]")
end)

test("spell dispatch: item targeting follows a pending enchant", function()
    local function f(ctx)
        ctx.character({ spellbook = { tabs = { { spells = {
            { id = 91, name = "Enchant", tradeEnchant = true },
            { id = 92, name = "Ground", groundTarget = true },
            { id = 93, name = "Bolt", harmful = true },
        } } } } })
        local idle = SpellCanTargetItem()
        CastSpellByID(91)
        local enchant = SpellCanTargetItem()
        SpellStopTargeting()
        local stopped = SpellCanTargetItem()
        CastSpellByID(92)
        local ground = J(SpellIsTargeting(), SpellCanTargetItem())
        CastSpellByID(93)
        return J(idle, enchant, stopped, ground, SpellIsTargeting(), SpellCanTargetItem())
    end
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, f, client), "returned [false|true|false|true|false|true|false]")
    end
end)

test("spell dispatch: explicit item targets commit only accepted items", function()
    local function f(ctx)
        ctx.character({ equipment = { [16] = { id = 42, name = "Blade" } }, spellbook = { tabs = { { spells = {
            { id = 91, name = "Enchant", tradeEnchant = true },
            { id = 92, name = "Upgrade", targetItemID = 42 },
        } } } } })
        local got = watch("UNIT_SPELLCAST_SUCCEEDED")
        local idle = SpellCanTargetItemID()
        CastSpellByID(92)
        local pending = J(SpellCanTargetItemID(), SpellCanTargetItem(), SpellCanTargetUnit("player"))
        SpellTargetItem("item:43")
        local rejected = SpellIsTargeting()
        SpellTargetItem("item:42")
        local committed = J(SpellIsTargeting(), #got)
        CastSpellByID(91)
        SpellTargetItem("Missing")
        local enchanting = J(SpellIsTargeting(), SpellCanTargetItemID())
        SpellTargetItem("Blade")
        SpellTargetItem("Blade")
        return J(idle, pending, rejected, committed, enchanting, SpellIsTargeting(), #got)
    end
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, f, client), "returned [false|true|false|false|true|false|1|true|false|false|2]")
    end
end)

test("spell dispatch: Forever quest targeting commits only listed quest IDs", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ spellbook = { tabs = { { spells = {
            { id = 92, name = "Complete", targetQuestIDs = { [17] = true } },
        } } } } })
        local got = watch("UNIT_SPELLCAST_SUCCEEDED")
        local idle = J(SpellCanTargetQuest(), IsQuestIDValidSpellTarget(17))
        CastSpellByID(92)
        local pending = J(SpellCanTargetQuest(), IsQuestIDValidSpellTarget(17), IsQuestIDValidSpellTarget(18), SpellCanTargetUnit("player"))
        UseWorldMapActionButtonSpellOnQuest(18)
        local rejected = SpellIsTargeting()
        UseWorldMapActionButtonSpellOnQuest(17)
        return J(idle, pending, rejected, SpellCanTargetQuest(), IsQuestIDValidSpellTarget(17), #got)
    end, FOREVER), "returned [false|false|true|true|false|false|true|false|false|1]")
end)

test("spell dispatch: enabled range checks track changed targets and stop after unsubscribe", function()
    local function f(ctx)
        ctx.character({ spellbook = { tabs = { { spells = { { id = 99, name = "Bolt", hasRange = true } } } } },
            actionbars = { [1] = { type = "spell", id = 99 } }, focus = { name = "Far", inRange = false } })
        local got = watch("SPELL_RANGE_CHECK_UPDATE")
        C_Spell.EnableSpellRangeCheck(99, true)
        ctx.character({ target = { name = "Near", inRange = true } })
        ctx.character({ target = { name = "Still near", inRange = true } })
        TargetUnit("focus"); ClearTarget()
        C_Spell.EnableSpellRangeCheck(99, false)
        TargetUnit("focus")
        return J(ActionHasRange(1), C_ActionBar.HasRangeRequirements(2), table.concat(got, ","))
    end
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, f, client), "returned [true|false|SPELL_RANGE_CHECK_UPDATE|99|true|true,SPELL_RANGE_CHECK_UPDATE|99|false|true,SPELL_RANGE_CHECK_UPDATE|99|false|false]")
    end
end)

test("spell dispatch: macro deletion preserves character slots and renumbers account actions", function()
    local function f(ctx)
        ctx.character({ macros = { { name = "Gone" }, { name = "Potion", body = "/use [help] Red" },
            { name = "Own", character = true, body = "/use item:951" } },
            bags = { [0] = { slots = { { id = 951, name = "Red", link = "item:951" } } } },
            actionbars = { [1] = { type = "macro", id = 1 }, [2] = { type = "macro", id = 2 }, [3] = { type = "macro", id = 121 } } })
        local got = watch("UPDATE_MACROS")
        DeleteMacro(1); DeleteMacro(99)
        local a = J(GetMacroIndexByName("Potion"), GetMacroIndexByName("Own"), J(GetMacroItem(1)), GetMacroItem("Own"),
            HasAction(1), (select(2, GetActionInfo(2))), (select(2, GetActionInfo(3))), GetNumMacros())
        DeleteMacro("Own")
        return J(a, GetMacroIndexByName("Own"), HasAction(3), #got, GetNumMacros())
    end
    for _, client in ipairs({ ERA, FOREVER }) do T.eq(ok(9, f, client), "returned [1|121|Red|item:951|Red|false|1|121|1|1|0|false|2|1|0]") end
end)

test("spell dispatch: action outfits, profession quality and autocast consult their own slots", function()
    local function f(ctx)
        ctx.character({ player = { gearOutfitID = 13 }, actionbars = { [1] = { type = "outfit", id = 13 },
            [2] = { type = "item", id = 13, professionQuality = { quality = 2 } } },
            spellbook = { tabs = { { spells = { { id = 71, autoCastAllowed = true, autoCastEnabled = false, tradeSkillLink = "trade:71" } } } } } })
        local b = C_ActionBar
        local a = J(b.IsEquippedGearOutfitAction(1), b.IsEquippedGearOutfitAction(2))
        if GetSpellAutocast then return J(a, GetSpellTradeSkillLink(71), GetSpellAutocast(1, "spell")) end
        b.GetProfessionQualityInfo(2).quality = 3
        return J(a, b.GetProfessionQualityInfo(1) == nil, b.GetProfessionQualityInfo(2).quality)
    end
    T.eq(ok(9, f, ERA), "returned [true|false|trade:71|true|false]")
    T.eq(ok(9, f, FOREVER), "returned [true|false|true|2]")
end)

test("spell dispatch: assisted rotation is distinct from its action spell and cursor placement swaps slots", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ player = { assistedCombat = { actionSpell = 133, rotation = { 99, 100 } }, nextCast = 100 },
            spellbook = { tabs = { { spells = { 99 } } } }, actionbars = { [4] = { type = "spell", id = 100, assisted = true } } })
        local a = C_AssistedCombat
        a.GetRotationSpells()[1] = 77
        C_ActionBar.PutActionInSlot(4)
        local before = J(a.GetActionSpell(), table.concat(a.GetRotationSpells(), ","), a.GetNextCastSpell(), C_ActionBar.IsAssistedCombatAction(4))
        C_SpellBook.PickupSpellBookItem(1, 0)
        C_ActionBar.PutActionInSlot(4)
        return J(before, C_ActionBar.GetSpell(4), C_ActionBar.IsAssistedCombatAction(4), CursorHasSpell())
    end, FOREVER), "returned [133|99,100|100|true|99|false|true]")
end)

test("level 9 character: Era cast fallbacks follow the player through a cast, channel and expiry", function()
    T.eq(ok(9, function(ctx)
        local idle = CastingInfo() == nil and ChannelInfo() == nil
        ctx.character({ casting = {
            player = { name = "Fireball", spellID = 133, castID = "Cast-1", duration = 3, delay = 150 },
            target = { name = "Other", spellID = 116, duration = 8 },
        } })
        local cast = J(CastingInfo("target")) == J(UnitCastingInfo("player"))
        local name, count, other = CastingInfo(), select("#", CastingInfo()), ChannelInfo()
        ctx.character({ casting = { player = { name = "Arcane Missiles", channel = true, spellID = 5143, duration = 2 } } })
        local channel = J(ChannelInfo()) == J(UnitChannelInfo("player"))
        local ch, n, missing = ChannelInfo(), select("#", ChannelInfo()), CastingInfo()
        ctx.advance(2)
        return J(idle, cast, name, count, other, channel, ch, n, missing, (ChannelInfo()))
    end, ERA), "returned [true|true|Fireball|11|nil|true|Arcane Missiles|11|nil|nil]")
    T.eq(ok(9, function() return type(CastingInfo), type(ChannelInfo) end, FOREVER), "returned [nil, nil]")
end)

test("level 9 character: Era cast fallbacks resolve overridden unit globals at call time", function()
    T.eq(ok(9, function()
        local enabled = GetCVarBool("loadDeprecationFallbacks")
        SetCVar("loadDeprecationFallbacks", "0")
        local cast, channel = UnitCastingInfo, UnitChannelInfo
        UnitCastingInfo = function(unit) return unit, nil, "cast" end
        UnitChannelInfo = function(unit) return unit, nil, "channel" end
        local result = J(enabled, J(CastingInfo()), J(ChannelInfo("target")))
        UnitCastingInfo, UnitChannelInfo = cast, channel
        return result
    end, ERA), "returned [true|player|nil|cast|player|nil|channel]")
end)

test("level 9 money cleanup reuses named tooltip rows with new labels and amounts", function()
    local function run()
        local t = GameTooltip
        SetTooltipMoney(t, 12345, "AUCTION_TOOLTIP", "Bid", "each")
        SetTooltipMoney(t, 200)
        local a, b = GameTooltipMoneyFrame1, GameTooltipMoneyFrame2
        if not (a and b) then return "no money rows" end
        local before = J(t:NumLines(), t.shownMoneyFrames, t.numMoneyFrames, t.hasMoney, a.moneyType, a.staticMoney, b.staticMoney,
            GameTooltipMoneyFrame1PrefixText:GetText(), GameTooltipMoneyFrame1SuffixText:GetText(), a.GoldButton:GetText(),
            a.SilverButton:GetText(), a.CopperButton:GetText())
        GameTooltip_ClearMoney(t)
        local hidden = not a:IsShown() and not b:IsShown()
        SetTooltipMoney(t, 50)
        return J(before, hidden, t.shownMoneyFrames, t.numMoneyFrames, a == GameTooltipMoneyFrame1, a.moneyType, a.staticMoney,
            a:IsShown(), b:IsShown(), a.CopperButton:GetText(), GameTooltipMoneyFrame1PrefixText:GetText() ~= "Bid")
    end
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, run, client), "returned [2|2|2|1|AUCTION_TOOLTIP|12345|200|Bid|each|1|23|45|true|1|2|true|STATIC|50|true|false|50|true]")
    end
end)

test("level 9 money cleanup hides existing frame slots, resets pickup and clears alignment only on Era", function()
    local function run()
        local tip = { shownMoneyFrames = 3, GetName = function() return "ScanTip" end }
        local function button() return { EnableMouse = function(self, enabled) self.mouse = enabled end } end
        local function frame()
            return { Hide = function(self) self.hidden = true end, GoldButton = button(), SilverButton = button(), CopperButton = button(),
                staticMoney = 1001, alignPrefixWidth = 1, alignGoldWidth = 2, alignSilverWidth = 3, alignCopperWidth = 4, alignMoneyWidth = 5 }
        end
        local a, b, extra = frame(), frame(), frame()
        _G.ScanTipMoneyFrame1, _G.ScanTipMoneyFrame3, _G.ScanTipMoneyFrame4 = a, b, extra
        MoneyFrame_SetType(a, "PLAYER")
        local pickup = a.GoldButton.mouse
        GameTooltip_ClearMoney(tip)
        GameTooltip_ClearMoney(tip)
        local result = J(tip.shownMoneyFrames, a.hidden, b.hidden, extra.hidden, pickup, a.moneyType, b.moneyType, a.info == b.info,
            a.info and a.info.UpdateFunc(a), a.GoldButton.mouse, a.SilverButton.mouse, a.CopperButton.mouse,
            a.alignPrefixWidth, a.alignGoldWidth, a.alignSilverWidth, a.alignCopperWidth, a.alignMoneyWidth)
        if MoneyFrame_ResetAlignment then MoneyFrame_ResetAlignment("ScanTipMoneyFrame4") end
        _G.ScanTipMoneyFrame1, _G.ScanTipMoneyFrame3, _G.ScanTipMoneyFrame4 = nil, nil, nil
        return J(result, extra.alignMoneyWidth)
    end
    local prefix = "returned [nil|true|true|nil|true|STATIC|STATIC|true|1001|false|false|false|"
    T.eq(ok(9, run, ERA), prefix .. "nil|nil|nil|nil|nil|nil]")
    T.eq(ok(9, run, FOREVER), prefix .. "1|2|3|4|5|5]")
end)

test("level 9 money cleanup runs before inserted frames when the Era tooltip clears", function()
    T.eq(ok(9, function()
        local money, inserted = GameTooltip_ClearMoney, GameTooltip_ClearInsertedFrames
        local calls = {}
        GameTooltip_ClearMoney = function(tip) calls[#calls + 1] = tip == GameTooltip and "money" end
        GameTooltip_ClearInsertedFrames = function(tip) calls[#calls + 1] = tip == GameTooltip and "inserted" end
        GameTooltipMixin.OnTooltipCleared(GameTooltip)
        GameTooltip_ClearMoney, GameTooltip_ClearInsertedFrames = money, inserted
        return table.concat(calls, ",")
    end, ERA), "returned [money,inserted]")
end)

test("level 9 registered settings apply pending false values only on commit and can revert or force them", function()
    local function run()
        local category, db = Settings.RegisterVerticalLayoutCategory("CT"), { enabled = true }
        local s = Settings.RegisterAddOnSetting(category, "CT_APPLY", "enabled", db, "boolean", "Show", true)
        s:SetCommitFlags(Settings.CommitFlag.Apply, Settings.CommitFlag.Revertable)
        local log = ""
        s:SetValueChangedCallback(function(_, value) log = log .. (value and "Y" or "N") end)
        Settings.SetValue("CT_APPLY", false)
        assert(Settings.GetValue("CT_APPLY") == false and db.enabled and s:IsModified())
        s:NotifyUpdate()
        s:Revert()
        assert(s:GetValue() and not s:IsModified())
        s:SetValue(false)
        s:LockPendingValue()
        assert(s:Revert() == false)
        s:Commit()
        assert(db.enabled == false and not s:IsModified())
        Settings.SetValue("CT_APPLY", true, true)
        local n = Settings.RegisterAddOnSetting(category, "CT_COUNT", "count", db, "number", "Count", 1)
        n:AddCommitFlag(Settings.CommitFlag.Apply)
        n:SetValue(1.0000001)
        local old, warning = geterrorhandler
        geterrorhandler = function() return function(msg) warning = msg end end
        n:Commit()
        geterrorhandler = old
        assert(warning and warning:find("without a pending value", 1, true), "empty commit did not warn")
        return db.enabled, log, n:GetValue(), n:IsModified(), ApproximatelyEqual(0, 0.5, 0.5)
    end
    for _, client in ipairs({ERA, FOREVER}) do T.eq(ok(9, run, client), "returned [true, NYYNNY, 1, false, false]") end
end)

test("level 9 registered settings seed missing defaults once, keep false and resolve callbacks by variable", function()
    local function run()
        local cat = Settings.RegisterVerticalLayoutCategory("CT")
        local db, owner, log = { saved = false }, {}, {}
        local setting
        local handle = Settings.SetOnValueChangedCallback("CT_OPT", function(o, s, v)
            if o == owner and s == setting then log[#log + 1] = tostring(v) end
        end, owner)
        setting = Settings.RegisterAddOnSetting(cat, "CT_OPT", "opt", db, "boolean", "Opt", false)
        Settings.RegisterAddOnSetting(cat, "CT_SAVED", "saved", db, "boolean", "Saved", true)
        local initial = J(db.opt, Settings.GetValue("CT_SAVED"), Settings.GetSetting("CT_OPT") == setting)
        local direct = {}
        setting:SetValueChangedCallback(function(s, v) if s == setting then direct[#direct + 1] = tostring(v) end end)
        Settings.SetValue("CT_OPT", true)
        Settings.SetValue("CT_OPT", true)
        local reset = setting:SetValueToDefault()
        handle:Unregister()
        db.opt = nil
        Settings.NotifyUpdate("CT_OPT")
        local missing = Settings.GetValue("CT_OPT")
        return J(initial, reset, table.concat(log, "/"), table.concat(direct, "/"), missing)
    end
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, run, client), "returned [false|false|true|true|true/true/false|true/true/false/nil|nil]")
    end
end)

test("level 9 registered settings guard proxy writes and read live defaults and external updates", function()
    local function run()
        local cat = Settings.RegisterVerticalLayoutCategory("CT")
        local current, default, writes, seen = nil, false, 0, {}
        local s = Settings.RegisterProxySetting(cat, "CT_P", "boolean", "P", function() return default end,
            function() return current end, function(v)
                writes, current = writes + 1, v
                Settings.SetValue("CT_P", not v)
            end)
        local initial = J(Settings.GetValue("CT_P"), s:GetDefaultValue())
        Settings.SetOnValueChangedCallback("CT_P", function(_, setting, value)
            if setting == s then seen[#seen + 1] = tostring(value) end
        end)
        Settings.SetValue("CT_P", false)
        Settings.SetValue("CT_P", false, true)
        default = true
        s:SetValueToDefault()
        current = false
        Settings.NotifyUpdate("CT_P")
        return J(initial, writes, current, table.concat(seen, "/"))
    end
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, run, client), "returned [nil|false|2|false|false/false/true/false]")
    end
end)

test("level 9 registered settings reject unknown writes and type errors without changing stored data", function()
    local function run()
        local cat = Settings.RegisterVerticalLayoutCategory("CT")
        local db = { number = 0 }
        local s = Settings.RegisterAddOnSetting(cat, "CT_N", "number", db, "number", "Number")
        Settings.NotifyUpdate("MISSING")
        return J(select("#", Settings.GetValue("MISSING")), (pcall(Settings.SetValue, "MISSING", true)),
            (pcall(Settings.SetValue, "CT_N", false)), s:SetValueToDefault(), db.number)
    end
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, run, client), "returned [1|false|false|false|0]")
    end
end)

test("level 9 registered settings keep the original variable and replace a callback by owner", function()
    local function run()
        local cat = Settings.RegisterVerticalLayoutCategory("CT")
        local owner, calls = {}, 0
        local s = Settings.RegisterAddOnSetting(cat, "CT_S", "flag", {}, nil, "S", false)
        local duplicate = pcall(Settings.RegisterAddOnSetting, cat, "CT_S", "flag", {}, "boolean", "S", true)
        local invalid = pcall(Settings.RegisterProxySetting, cat, "CT_BAD", "string", "Wrong", false,
            function() return "" end, function() end)
        Settings.SetOnValueChangedCallback("CT_S", function() calls = calls + 10 end, owner)
        local handle = Settings.SetOnValueChangedCallback("CT_S", function() calls = calls + 1 end, owner)
        s:SetValue(true)
        handle:Unregister()
        s:SetValue(false)
        return J(duplicate, invalid, Settings.GetSetting("CT_S") == s, s:GetVariableType(), calls)
    end
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, run, client), "returned [false|false|true|boolean|1]")
    end
end)

test("level 9 character: every function the model answers is installed from character-state", function()
    local restore = H.snapshot()
    local st = H.stubClient({ client = assert(H.clientSurface("era", ".")), widgets = true, gameData = true, level8 = true, level9 = true,
        clock = { start = 1, precise = true, frameStep = H.FRAME_STEP } })
    for _, name in ipairs({ "UnitExists", "UnitName", "UnitHealth", "GetInventoryItemLink", "C_Container.GetContainerItemInfo", "UnitAura", "GetQuestLogTitle",
        "GetSpellBookItemName", "GetActionInfo", "GetRaidRosterInfo", "GetFactionInfo", "GetSkillLineInfo", "GetInboxHeaderInfo", "GetGuildRosterInfo",
        "GetSpellCooldown", "GetCursorInfo", "GetInstanceInfo", "IsInGroup", "GetMoney" }) do
        T.eq(st.installedFrom[name], "character-state", name)
    end
    T.ok(st.character and st.character.set, "st.character")
    T.eq(st.installedFrom.GetCVar, "fake_defaults.lua (behavior)")
    restore()
end)

test("level 9 character: ctx.character needs level 9, and a bad area or item raises", function()
    local d8, s8 = at(8, function(ctx) ctx.character({ money = 1 }) end, ERA)
    T.eq(s8.ok, false)
    T.ok(tostring(s8.detail):find("needs offline level 9", 1, true), s8.detail)
    charError({ nonsense = 1 }, "unknown area nonsense")
    charError({ equipment = { [30] = 1 } }, "not an inventory slot")
    charError({ equipment = { [1] = "x" } }, "an item is an id")
    charError({ bags = { [0] = { slots = { [99] = 1 } } } }, "outside its 20 slots")
    charError({ group = { type = "guild", members = {} } }, "party")
    charError({ money = -1 }, "number of copper")
    charError({ auras = { player = { { spellId = 1 } } } }, "needs a name")
end)

test("level 9 character: equipment answers from the slots and fires its events", function()
    T.eq(ok(9, function(ctx)
        local got = watch("PLAYER_EQUIPMENT_CHANGED", "UNIT_INVENTORY_CHANGED")
        ctx.character({ equipment = { [1] = { id = 12640, quality = 4, durability = 30, maxDurability = 60, texture = 133070 }, [16] = 19019 } })
        local dur, max = GetInventoryItemDurability(1)
        return J(GetInventoryItemLink("player", 1), GetInventoryItemID("player", 1), GetInventoryItemTexture("player", 1), GetInventoryItemQuality("player", 1),
            dur, max, GetInventoryItemID("player", 16), GetInventoryItemLink("player", 2), GetInventoryItemID("target", 1), (GetInventorySlotInfo("HEADSLOT")),
            (GetRepairAllCost()), table.concat(got, ","))
    end, ERA), "returned [|cffa335ee|Hitem:12640::::::::60::::::::::|h[Lionheart Helm]|h|r|12640|133070|4|30|60|19019|nil|nil|1|300|PLAYER_EQUIPMENT_CHANGED|1|false,PLAYER_EQUIPMENT_CHANGED|16|false,UNIT_INVENTORY_CHANGED|player]")
end)

-- gap I3: measured on Era 1.15.9 and Forever 1.60.1: one value away from a repair vendor, two at one, the second true only when something needs repair.
test("level 9 character: GetRepairAllCost answers one value without a repair vendor, and two at one with true only for a cost", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ equipment = { [1] = { id = 12640, durability = 30, maxDurability = 60 } } })
        local a = select("#", GetRepairAllCost())
        ctx.character({ merchant = { canRepair = true } })
        local b, c = GetRepairAllCost()
        ctx.character({ equipment = { [1] = { id = 12640, durability = 60, maxDurability = 60 } } })
        local d, e = GetRepairAllCost()
        return J(a, select("#", GetRepairAllCost()), b, c, d, e)
    end, ERA), "returned [1|2|300|true|0|false]")
end)

-- gap I4: measured on Era 1.15.9 and Forever 1.60.1: an id that does not exist answers no value (not nil); a nil argument is an error.
test("level 9 character: GetItemInfo and GetItemInfoInstant answer no value for an id that does not exist and fail on nil", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function()
            local function count(f, ...) return select("#", f(...)) end
            local a = J(count(C_Item.GetItemInfo, 999999999), count(C_Item.GetItemInfo, 0), count(C_Item.GetItemInfo, -1), count(C_Item.GetItemInfo, "notanitem"),
                count(C_Item.GetItemInfoInstant, 999999999), count(C_Item.GetItemInfoInstant, "item:999999999"))
            local e1, e2 = select(2, pcall(C_Item.GetItemInfo, nil)), select(2, pcall(C_Item.GetItemInfoInstant, nil))
            return J(a, tostring(e1):find("Usage", 1, true) ~= nil, tostring(e2):find("Usage", 1, true) ~= nil)
        end, client), "returned [0|0|0|0|0|0|true|true]")
    end
end)

-- gap I20: the link of a real item on Era 1.15.9 and Forever 1.60.1 (empty fields; Forever has a colour name and 1482 after the level).
test("level 9 character: an item the test names gets the link format measured on each client", function()
    local function link() return function(ctx)
        ctx.character({ equipment = { [1] = { id = 12640, quality = 3, name = "Helm" } } })
        return GetInventoryItemLink("player", 1)
    end end
    T.eq(ok(9, link(), ERA), "returned [|cff0070dd|Hitem:12640::::::::60::::::::::|h[Helm]|h|r]")
    T.eq(ok(9, link(), FOREVER), "returned [|cnIQ3:|Hitem:12640::::::::60:1482:::::::::|h[Helm]|h|r]")
end)

-- gap I9: GetLootSlotInfo of an item answers nine values on Era and ten on Forever, the quality fifth; LOOT_OPENED has one argument on Era and two on Forever.
test("level 9 character: a loot slot answers the measured values and LOOT_OPENED the measured arguments", function()
    local function f(ctx)
        local got = watch("LOOT_OPENED")
        ctx.character({ loot = { { id = 2592, count = 3, quality = 2, name = "Cloth" } } })
        return J(select("#", GetLootSlotInfo(1)), select(4, GetLootSlotInfo(1)), select(5, GetLootSlotInfo(1)), table.concat(got, ","))
    end
    T.eq(ok(9, f, ERA), "returned [9|nil|2|LOOT_OPENED|false]")
    T.eq(ok(9, f, FOREVER), "returned [10|nil|2|LOOT_OPENED|false|false]")
end)

test("artifact census: bag view, equipped and respec records stay distinct", function()
    T.eq(ok(9, function(ctx)
        local c = C_ArtifactUI
        local bag, main = { bagID = 0, slotIndex = 1 }, { equipmentSlotIndex = 16 }
        ctx.character({ bags = { [0] = { slots = { { id = 71, quality = 6, artifactDisabled = true,
            artifact = { tier = 3, art = { titleName = "Bag" } } } } } },
            equipment = { [16] = { id = 72, quality = 6, artifact = { art = { titleName = "Main" } } } } })
        ctx.state({ progression = { artifactUI = { location = bag, respecLocation = main, obtained = 2 } } })
        local before = J(c.IsArtifactItem(bag), c.GetArtifactItemID(), c.GetEquippedArtifactItemID(), (c.GetRespecArtifactInfo()),
            c.IsViewedArtifactEquipped(), c.IsArtifactDisabled(), c.GetArtifactTier(), c.GetNumObtainedArtifacts(),
            c.GetArtifactArtInfo().titleName, c.GetRespecArtifactArtInfo().titleName)
        c.Clear()
        return J(before, select("#", c.GetArtifactInfo()), c.GetEquippedArtifactItemID())
    end, FOREVER), "returned [true|71|72|72|false|true|3|2|Bag|Main|0|72]")
end)

test("artifact census: forge purchase consumes rank costs and rejects repeats", function()
    T.eq(ok(9, function(ctx)
        local c = C_ArtifactUI
        ctx.character({ equipment = { [16] = { id = 70, quality = 6, artifact = {
            tier = 1, xp = 15, powerIDs = { 7, 9 }, powers = { [7] = { maxRank = 1, currentRank = 0 },
            [9] = { prereqsMet = false, maxRank = 1 } }, links = { [7] = { 9 } } } } } })
        ctx.state({ progression = { artifactUI = { location = { equipmentSlotIndex = 16 }, atForge = true },
            artifactCosts = { [1] = { [0] = 10, [1] = 20 } } } })
        local before = J(c.GetTotalPowerCost(1, 2, 1), c.GetPowers()[1], c.GetPowerLinks(7)[1],
            c.AddPower(9), c.AddPower(7), c.AddPower(7), c.IsPowerKnown(7))
        local info = c.GetPowerInfo(7)
        info.currentRank = 8
        local _, _, _, _, xp = c.GetEquippedArtifactInfo()
        return J(before, c.GetPointsRemaining(), c.GetTotalPurchasedRanks(), c.GetPowerInfo(7).currentRank, xp)
    end, FOREVER), "returned [30|7|9|false|true|false|true|5|1|1|5]")
end)

test("artifact census: locked matching slots preserve cursor until accepted", function()
    T.eq(ok(9, function(ctx)
        local c = C_ArtifactUI
        ctx.character({ bags = { [0] = { slots = { { id = 73 } } } },
            equipment = { [16] = { id = 72, quality = 6, artifact = { relicSlots = {
                { slotTypeName = "Void", lockedReason = "Locked" }, { slotTypeName = "Void" } } } } } })
        ctx.state({ progression = { artifactUI = { location = { equipmentSlotIndex = 16 },
            relics = { [73] = { slotTypeName = "Void", name = "Stone", powerIDs = { 9, 2 }, itemLevelIncrease = 5 } } } } })
        C_Container.PickupContainerItem(0, 1)
        c.ApplyCursorRelicToSlot(1)
        local a = J(c.GetNumRelicSlots(true), c.GetEquippedArtifactNumRelicSlots(false),
            c.GetEquippedRelicLockedReason(1), CursorHasItem(), c.CanApplyCursorRelicToSlot(2),
            c.CanApplyRelicItemIDToSlot(73, 1), c.CanApplyArtifactRelic(73, true))
        c.ApplyCursorRelicToSlot(2)
        return J(a, CursorHasItem(), C_Container.GetContainerItemID(0, 1), c.DoesEquippedArtifactHaveAnyRelicsSlotted(),
            (c.GetRelicInfo(2)), c.GetItemLevelIncreaseProvidedByRelic("item:73"), c.GetPowersAffectedByRelic(2))
    end, FOREVER), "returned [1|2|Locked|true|true|false|true|false|nil|true|Stone|5|9|2]")
end)

test("artifact census: locked previews stay separate from applied appearances", function()
    T.eq(ok(9, function(ctx)
        local c = C_ArtifactUI
        ctx.character({ equipment = { [16] = { id = 70, quality = 6, artifact = { artifactAppearanceID = 1,
            appearanceSets = { { artifactAppearanceSetID = 30, appearances = {
                { artifactAppearanceID = 3 }, { artifactAppearanceID = 4, unlocked = true } } } } } } } })
        ctx.state({ progression = { artifactUI = { location = { equipmentSlotIndex = 16 }, atForge = true } } })
        c.SetPreviewAppearance(3)
        c.SetAppearance(3)
        local a = J(c.GetPreviewAppearance(), (select(8, c.GetArtifactInfo())), (c.GetAppearanceInfoByID(4)),
            (c.GetAppearanceInfo(1, 2)), select("#", c.GetAppearanceInfoByID(4)), select("#", c.GetAppearanceInfo(1, 2)))
        c.SetAppearance(4)
        c.SetPreviewAppearance(nil)
        c.SetForgeCamera()
        c.SetForgeRotation(1, 2, 3)
        return J(a, c.GetPreviewAppearance(), (select(8, c.GetEquippedArtifactInfo())), c.GetForgeRotation())
    end, FOREVER), "returned [3|1|30|4|14|13|nil|4|1|2|3]")
end)

test("paper doll: cursor moves real copies, rejects wrong slots and releases equipment locks", function()
    local function f(ctx)
        local b, p = C_Container, C_PaperDollInfo
        local fits = p.CursorCanGoInSlot or CursorCanGoInSlot
        ctx.character({ bags = { [0] = { slots = { { id = 991007, equipLoc = "INVTYPE_FINGER", link = "item:991007:42", isNew = true } } } },
            equipment = { [11] = { id = 991008, equipLoc = "INVTYPE_FINGER" }, [5] = { id = 991009, locked = true } } })
        PickupInventoryItem(5)
        local a = J(CursorHasItem(), IsInventoryItemLocked(5))
        b.PickupContainerItem(0, 1)
        EquipCursorItem(5)
        local x = J(fits(11), fits(5), p.CanAutoEquipCursorItem(), CursorHasItem(), b.GetContainerItemID(0, 1))
        AutoEquipCursorItem()
        local y = J(GetInventoryItemID("player", 11), GetInventoryItemLink("player", 12), CursorHasItem(), (b.GetContainerItemID(0, 1)))
        local loc = ItemLocation:CreateFromEquipmentSlot(12)
        PickupInventoryItem(12)
        local z = J(IsInventoryItemLocked(12), C_Item.IsLocked(loc), select(3, GetCursorInfo()))
        ClearCursor()
        local unlocked = not C_Item.IsLocked(loc)
        PickupInventoryItem(12); b.PickupContainerItem(0, 2)
        b.PickupContainerItem(0, 2); PickupInventoryItem(11)
        return J(a, x, y, z, unlocked, C_Item.GetItemID(loc), GetInventoryItemID("player", 11), b.GetContainerItemID(0, 2), CursorHasItem())
    end
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, f, client), "returned [false|true|true|false|true|true|991007|991008|item:991007:42|false|nil|true|true|item:991007:42|true|nil|991007|991008|false]")
    end
end)

test("paper doll: new item flags follow the copy and clear independently", function()
    local function f(ctx)
        local n, b = C_NewItems, C_Container
        ctx.character({ bags = { [0] = { slots = { { id = 25, isNew = true }, { id = 25, isNew = true } } } } })
        n.RemoveNewItem(0, 1)
        b.PickupContainerItem(0, 2); b.PickupContainerItem(0, 3)
        local a = J(n.IsNewItem(0, 1), n.IsNewItem(0, 2), n.IsNewItem(0, 3))
        n.RemoveNewItem(0, 2); n.ClearAll()
        return J(a, n.IsNewItem(0, 3))
    end
    for _, client in ipairs({ ERA, FOREVER }) do T.eq(ok(9, f, client), "returned [false|false|true|false]") end
end)

test("inventory engine: paper doll distinguishes broken and unusable equipment", function()
    local function f(ctx)
        ctx.character({ equipment = { [1] = { id = 12640, durability = 0, maxDurability = 60 }, [16] = { id = 19019, usable = false } } })
        local broken, unusable = GetInventoryItemBroken, GetInventoryItemEquippedUnusable
        local before = J(broken("player", 1), not unusable("player", 1), not broken("player", 16), unusable("player", 16))
        ctx.character({ equipment = {} })
        return J(before, not broken("player", 1), not unusable("player", 16))
    end
    for _, client in ipairs({ ERA, FOREVER }) do T.eq(ok(9, f, client), "returned [true|true|true|true|true|true]") end
end)

test("inventory engine: flyout lists compatible item links by packed location", function()
    local function f(ctx)
        ctx.character({ equipment = { [11] = { id = 991001, equipLoc = "INVTYPE_FINGER" } },
            bags = { [0] = { slots = { 12640 } }, [1] = { slots = { [2] = { id = 991002, equipLoc = "INVTYPE_FINGER" } } } } })
        local rings, heads, other = {}, {}, {}
        GetInventoryItemsForSlot(11, rings)
        GetInventoryItemsForSlot(1, heads)
        GetInventoryItemsForSlot(12, other)
        local link = C_Container.GetContainerItemLink
        return J(rings[0x10000b] == GetInventoryItemLink("player", 11), rings[0x300102] == link(1, 2),
            rings[0x300001], heads[0x300001] == link(0, 1), heads[0x300102], other[0x10000b] == rings[0x10000b])
    end
    for _, client in ipairs({ ERA, FOREVER }) do T.eq(ok(9, f, client), "returned [true|true|nil|true|nil|true]") end
end)

test("paper doll: alerts use display indices, bags use inventory ids and item use forwards its target", function()
    local function f(ctx)
        ctx.character({ bags = { [1] = { item = { id = 991004 }, bagType = 32, size = 6 } },
            equipment = { [18] = { id = 991003, classID = 2, subClassID = 19 }, [5] = { id = 991002, durability = 0, maxDurability = 50 } } })
        local a = J(GetInventoryAlertStatus(3), HasWandEquipped(), IsInventoryItemProfessionBag("player", 20), IsInventoryItemProfessionBag("player", 19))
        PickupBagFromSlot(20)
        local id = select(2, GetCursorInfo())
        ClearCursor()
        local use = UseItemByName or C_Item.UseItemByName
        use("item:991002", "target")
        local u = ctx.state().used[1]
        ctx.character({ equipment = {} })
        return J(a, id, u.id, u.target, HasWandEquipped(), GetInventoryAlertStatus(3))
    end
    for _, client in ipairs({ ERA, FOREVER }) do T.eq(ok(9, f, client), "returned [2|true|true|false|991004|991002|target|false|0]") end
end)

test("paper doll: equipped bags cannot contain themselves or discard contents", function()
    local function f(ctx)
        ctx.character({ bags = { [1] = { item = 991010, size = 6 }, [2] = { item = 991011, slots = { 25 } } } })
        PickupBagFromSlot(20)
        C_Container.PickupContainerItem(1, 1)
        local a = J(GetInventoryItemID("player", 20), C_Container.GetContainerNumSlots(1))
        ClearCursor(); PickupBagFromSlot(21); PutItemInBackpack()
        local b = J(C_Container.GetContainerItemID(2, 1), GetInventoryItemID("player", 21))
        ClearCursor(); PickupBagFromSlot(20); PutItemInBackpack()
        return J(a, b, C_Container.GetContainerItemID(0, 1), GetInventoryItemID("player", 20))
    end
    for _, client in ipairs({ ERA, FOREVER }) do T.eq(ok(9, f, client), "returned [991010|6|25|991011|991010|nil]") end
end)

for _, toc in ipairs({ ERA, FOREVER }) do
    test("appearance census: " .. toc .. " dye ownership, swatches and item variants", function()
        T.eq(ok(9, function(ctx)
            local c = C_DyeColor
            ctx.character({ bags = { [0] = { slots = { { id = 42 } } } } })
            ctx.state({ dyes = { categories = { { ID = 9, name = "Bright" }, { ID = 10, name = "Dark" } },
                colors = { { ID = 3, name = "Red", itemID = 42, dyeColorCategoryID = 9, numOwned = 0 },
                    { ID = 5, name = "Pink", itemID = 42, dyeColorCategoryID = 9, numOwned = 2, swatchColorStart = { r = 1, g = 0, b = 0.5 } },
                    { ID = 8, name = "Black", dyeColorCategoryID = 10, numOwned = 1 } } } })
            local loc = { bagID = 0, slotIndex = 1 }
            local info = c.GetDyeColorInfo(5)
            info.name = "updated"
            c.GetDyeColorCategoryInfo(9).name = "updated"
            if c.GetDyeColorsForItem then
                assert(table.concat(c.GetDyeColorsForItem("item:42"), ",") == "3,5")
                assert(#c.GetDyeColorsForItemLocation(loc) == 2)
            end
            return J(c.GetDyeColorCategoryInfo(9).name, c.GetAllDyeColorCategories()[2], c.GetDyeColorInfo(5).name,
                J(info.swatchColorStart:GetRGB()), #c.GetAllDyeColors(), #c.GetAllDyeColors(true), c.GetDyeColorsInCategory(9, true)[1],
                c.IsDyeColorOwned(5), c.IsDyeColorOwned(3), c.GetDyeColorForItem("item:42"), c.GetDyeColorForItemLocation(loc),
                c.GetDyeColorForItem(1) == nil, c.GetDyeColorInfo(99) == nil)
        end, toc), "returned [Bright|10|Pink|1|0|0.5|3|2|5|true|false|3|3|true|true]")
    end)

    test("appearance census: " .. toc .. " scene references, independent registration and metadata copies", function()
        T.eq(ok(9, function(ctx)
            local m = C_ModelInfo
            ctx.state({ modelInfo = { scenes = { [10] = { modelSceneType = 2, modelCameraIDs = { 3 }, modelActorsIDs = { 6 }, flags = 5 } },
                actors = { [6] = { modelActorID = 6, modelActorDisplayID = 8, position = { x = 7, y = 2, z = 1 } } },
                displays = { [8] = { scale = 2 } }, cameras = { [3] = { zoomDistance = 11 } } } })
            local scene, actor = {}, {}
            m.AddActiveModelScene(scene, 10)
            m.AddActiveModelSceneActor(actor, 6)
            local kind, cameras, actors, flags = m.GetModelSceneInfoByID(10)
            local info = m.GetModelSceneActorInfoByID(actors[1])
            info.position.x = 99
            actors[1] = 0
            local _, _, ids = m.GetModelSceneInfoByID(10)
            m.ClearActiveModelSceneActor(actor)
            local s = ctx.state().modelInfo
            local a = J(s.activeScenes[scene], s.activeActors[actor] == nil)
            m.ClearActiveModelScene(scene)
            return J(kind, flags, m.GetModelSceneCameraInfoByID(cameras[1]).zoomDistance, m.GetModelSceneActorInfoByID(ids[1]).position.x,
                m.GetModelSceneActorDisplayInfoByID(info.modelActorDisplayID).scale, select("#", m.GetModelSceneInfoByID(99)), a, s.activeScenes[scene] == nil)
        end, toc), "returned [2|5|11|7|2|0|10|true|true]")
    end)

    test("appearance census: " .. toc .. " offhand, slot enablement, armor and inspect data", function()
        T.eq(ok(9, function(ctx)
            local p = C_PaperDollInfo
            ctx.character({ equipment = { [17] = { id = 14, equipLoc = "INVTYPE_WEAPONOFFHAND" } },
                player = { disabledSlots = { [17] = true }, minItemLevel = 15 }, stats = { armorConstants = { [30] = 300 } },
                target = { name = "Scout", level = 30, guildName = "Group", guildMembers = 9, guildPoints = 61,
                    guildRealm = "Realm", ratedBG = { rating = 711, played = 5, won = 3 } } })
            NotifyInspect("target")
            p.GetInspectRatedBGData().rating = 0
            local a = J(p.OffhandHasWeapon(), p.IsInventorySlotEnabled("SecondaryHandSlot"), p.IsInventorySlotEnabled("HeadSlot"),
                p.GetMinItemLevel(), p.GetArmorEffectiveness(100, 30), p.GetArmorEffectivenessAgainstTarget(300),
                J(p.GetInspectGuildInfo("target")), p.GetInspectRatedBGData().rating)
            ClearInspectPlayer()
            ctx.character({ target = false, equipment = false })
            return J(a, p.GetInspectRatedBGData().rating, p.GetArmorEffectivenessAgainstTarget(300) == nil, p.OffhandHasWeapon())
        end, toc), "returned [true|false|true|15|0.25|0.5|61|9|Group|Realm|711|0|true|false]")
    end)
end

test("appearance census: Forever slot lookup, inspections and enchant cancellation", function()
    T.eq(ok(9, function(ctx)
        local p, types = C_PaperDollInfo, Enum.ItemEnchantType
        ctx.character({ player = { ammoNeeded = true, staggerPercentage = 6, staggerAgainstTarget = 5, weaponEnchants = { main = { enchants = {
            { hasEnchant = true, enchantID = 4, enchantType = types.Temporary }, { hasEnchant = true, enchantID = 7, enchantType = types.Imbue } } } } },
            target = { name = "Scout", ratedBGBlitz = { gamesWon = 9 }, ratedSoloShuffle = { roundsWon = 3 },
                azeriteChoices = { [5] = { 8, 12 } } } })
        NotifyInspect("target")
        local id, _, _, name = p.GetInventorySlotInfoForInvSlot(16)
        p.CancelTemporaryEnchantment(id)
        local left = p.GetTemporaryEnchantmentInfo(id)
        p.CancelTemporaryEnchantment(id)
        return J(id, name, p.GetInventorySlotInfo(name), select("#", p.GetInventorySlotInfoForInvSlot(999)), left.enchantID,
            p.GetTemporaryEnchantmentInfo(id) == nil, p.AmmoNeeded(), J(p.GetStaggerPercentage("player")),
            p.GetInspectRatedBGBlitzData().gamesWon, p.GetInspectRatedSoloShuffleData().roundsWon, p.GetInspectAzeriteItemEmpoweredChoices("target", 5)[2])
    end, FOREVER), "returned [16|MainHandSlot|16|0|4|true|true|6|5|9|3|12]")
end)

test("paper doll: Forever prioritizes imbues, uses inventory slot numbers and returns detached data", function()
    T.eq(ok(9, function(ctx)
        local p, types = C_PaperDollInfo, Enum.ItemEnchantType
        ctx.character({ player = { weaponEnchants = { main = { enchants = {
            { hasEnchant = true, enchantID = 4, timeLeft = 10, enchantType = types.Temporary },
            { hasEnchant = true, enchantID = 7, charges = 2, timeLeft = 6500, enchantType = types.Imbue } } } } } })
        local slot = p.GetInventorySlotInfo("mainhandslot")
        p.GetTemporaryEnchantmentInfo(slot).enchantID = 0
        local e = p.GetTemporaryEnchantmentInfo(slot)
        return J(slot, e.enchantID, e.chargesRemaining, e.remainingTimeMs, e.hasExpirationTime, p.GetTemporaryEnchantmentInfo(17) == nil)
    end, FOREVER), "returned [16|7|2|6500|true|true]")
end)

test("item instances: equip swaps exactly one carried copy and keeps its appearance and refund data until confirmation", function()
    local function f(ctx)
        local c, b = C_Item, C_Container
        ctx.character({ bags = { [0] = { slots = {
            { id = 991001, link = "item:991001:1", equipLoc = "INVTYPE_CHEST", locked = true },
            { id = 991001, link = "item:991001:2", equipLoc = "INVTYPE_CHEST", transmog = { base = { appearanceID = 10 },
                applied = { appearanceID = 20, illusionID = 42 }, errorCode = 0 },
                purchase = { money = 99, refundSeconds = 120, items = { { hyperlink = "item:25", itemCount = 3 } },
                    currencies = { { name = "Marks", currencyCount = 2 } } } }
        } } }, equipment = { [5] = { id = 991002, name = "Old", equipLoc = "INVTYPE_CHEST" } } })
        local loc, slot = ItemLocation:CreateFromBagAndSlot(0, 2), ItemLocation:CreateFromEquipmentSlot(5)
        local changed = watch("PLAYER_EQUIPMENT_CHANGED")
        c.EquipItemByName("item:991001:1", 5); c.EquipItemByName("item:991001:2", 8)
        local before = J(c.GetItemID(slot), c.CanBeRefunded(loc), b.GetContainerItemPurchaseInfo(0, 2, false).refundSeconds)
        c.EquipItemByName("item:991001:2")
        ctx.advance(0)
        assert(c.GetItemID(slot) == 991002 and #changed == 0)
        local info = b.GetContainerItemPurchaseInfo(0, 2, false)
        local cost = b.GetContainerItemPurchaseItem(0, 2, 1, false)
        local currency = b.GetContainerItemPurchaseCurrency(0, 2, 1, false)
        EquipPendingItem(5)
        ctx.advance(0)
        assert(b.GetContainerItemPurchaseInfo(0, 5, true) == nil)
        local base = c.GetBaseItemTransmogInfo(slot)
        base.appearanceID = 0
        local after = J(c.GetItemID(slot), c.GetItemID(loc), #changed, c.CanBeRefunded(loc), c.CanBeRefunded(slot), info.money,
            info.itemCount, info.currencyCount, cost.itemCount,
            currency.name, c.GetBaseItemTransmogInfo(slot).appearanceID,
            c.GetAppliedItemTransmogInfo(slot).illusionID, c.GetCurrentItemTransmogInfo(slot).appearanceID, c.CanItemTransmogAppearance(slot))
        c.EquipItemByName("Old", 5)
        return J(before, after, c.GetItemID(slot), c.GetItemID(loc), c.GetCurrentItemTransmogInfo(slot) == nil)
    end
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, f, client), "returned [991002|true|120|991001|991002|1|false|false|99|1|1|3|Marks|10|42|20|true|0|991002|991001|true]")
    end
end)

test("item instances: pending equip cancels, rejects stale sources and binds on accept", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local c = C_Item
            local function inventory()
                ctx.character({ bags = { [0] = { slots = {
                    { id = 991001, equipLoc = "INVTYPE_CHEST", bindType = Enum.ItemBind.OnEquip },
                } } }, equipment = { [5] = { id = 991002, equipLoc = "INVTYPE_CHEST" } } })
            end
            inventory()
            local worn = ItemLocation:CreateFromEquipmentSlot(5)
            local bag = ItemLocation:CreateFromBagAndSlot(0, 1)
            local slot, location
            local frame = CreateFrame("Frame")
            frame:RegisterEvent("EQUIP_BIND_CONFIRM")
            frame:SetScript("OnEvent", function(_, _, target, itemLocation)
                slot, location = target, itemLocation
            end)
            local changes = watch("PLAYER_EQUIPMENT_CHANGED")
            c.EquipItemByName(991001, 5)
            ctx.advance(0)
            local sourceBag, sourceSlot
            if location then sourceBag, sourceSlot = location:GetBagAndSlot() end
            local event = J(slot, sourceBag, sourceSlot, #changes)
            EquipPendingItem(8)
            CancelPendingEquip(5)
            EquipPendingItem(5)
            local canceled = J(c.GetItemID(worn), c.IsBound(bag))
            c.EquipItemByName(991001, 5)
            inventory()
            EquipPendingItem(5)
            local stale = c.GetItemID(worn)
            ctx.advance(0)
            local prior = #changes
            c.EquipItemByName(991001, 5)
            CancelPendingEquip(8)
            EquipPendingItem(5)
            CancelPendingEquip(5)
            ctx.advance(0)
            return J(event, canceled, stale, c.GetItemID(worn), c.IsBound(worn), c.GetItemID(bag), #changes - prior)
        end, client), client == ERA and "returned [5|nil|nil|0|991002|false|991002|991001|true|991002|1]"
            or "returned [5|0|1|0|991002|false|991002|991001|true|991002|1]")
    end
end)

test("item instances: spells, children and gems distinguish links and slot filters", function()
    local function f(ctx)
        ctx.character({ bags = { [0] = { slots = {
            { id = 991010, link = "item:991010:0:12640", helpful = true, harmful = false, children = { { id = 41, slotID = 5 }, { id = 42, slotID = 6 } } },
            { id = 991010, link = "item:991010:1", helpful = false, harmful = true }
        } } } })
        local c, a, b = C_Item, "item:991010:0:12640", "item:991010:1"
        return J(c.IsHelpfulItem(a), c.IsHarmfulItem(a), c.IsHelpfulItem(b), c.IsHarmfulItem(b),
            table.concat(c.GetItemChildInfo(a), ","), table.concat(c.GetItemChildInfo(a, 6), ","), #c.GetItemChildInfo(a, 7),
            (GetItemGem or c.GetItemGem)(a, 1))
    end
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, f, client), "returned [true|false|false|true|41,42|42|0|Lionheart Helm|item:12640]")
    end
end)

test("item instances: weapon enchants, item spells, sets and limited currencies follow character state", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ player = { class = "WARRIOR", weaponEnchants = { main = { id = 123, expires = 45000, charges = 2, icon = 77 } } },
            currencies = { list = { { id = 81, name = "Marks", icon = 25, count = 6, max = 15, totalEarned = 8 } } },
            equipment = { [16] = { id = 991020, limitedCurrencyID = 81, class = "WARRIOR", triggeredSpells = { [3] = { 51, 52 } },
                transmog = { base = { appearanceID = 73 }, errorCode = 2 }, learnTransmogSet = 34, setBonuses = { [71] = { 3, 4 } },
                conversion = { icon = 93, valid = true } } } })
        local c, loc = C_Item, ItemLocation:CreateFromEquipmentSlot(16)
        local buffs = c.GetWeaponEnchantInfo(Enum.WeaponSlot.MainHand)
        buffs[1].timeLeft = 1
        local e = c.GetWeaponEnchantInfo(Enum.WeaponSlot.MainHand)[1]
        local before = J(e.hasEnchant, e.timeLeft, e.enchantID, e.enchantIconID, e.charges, #c.GetWeaponEnchantInfo(Enum.WeaponSlot.OffHand),
            c.GetFirstTriggeredSpellForItem(991020, 3), c.GetFirstTriggeredSpellForItem(991020, 4) == nil,
            c.IsItemSpecificToPlayerClass(991020), table.concat(c.GetSetBonusesForSpecializationByItemID(71, 991020), ","),
            #c.GetSetBonusesForSpecializationByItemID(72, 991020), c.GetItemLearnTransmogSet(991020), c.IsDressableItemByID(991020),
            c.GetItemConversionOutputIcon(loc), c.IsItemConvertibleAndValidForPlayer(loc), J(c.CanItemTransmogAppearance(loc)), c.GetLimitedCurrencyItemInfo(991020))
        ctx.character({ player = { class = "MAGE" }, currencies = { list = { { id = 81, count = 12 } } } })
        return J(before, #c.GetWeaponEnchantInfo(Enum.WeaponSlot.MainHand), c.IsItemSpecificToPlayerClass(991020), (select(3, c.GetLimitedCurrencyItemInfo(991020))))
    end, FOREVER), "returned [true|45000|123|77|2|0|51|true|true|3,4|0|34|true|93|true|false|2|Marks|25|6|15|8|0|false|12]")
end)

test("item metadata: inventory types resolve through the census, worn item and bag location", function()
    local function f(ctx)
        local c, types = C_Item, Enum.InventoryType
        ctx.character({ equipment = { [16] = { id = 990001, equipLoc = "INVTYPE_2HWEAPON", itemType = "Weapon", itemSubType = "Swords" } },
            bags = { [0] = { slots = { { id = 990002, equipLoc = "INVTYPE_PROFESSION_TOOL" } } } } })
        local a, b = ItemLocation:CreateFromEquipmentSlot(16), ItemLocation:CreateFromBagAndSlot(0, 1)
        local before = J(c.GetItemInventoryType(a), c.GetItemInventoryType(b), c.GetItemInventoryTypeByID("item:990001"),
            c.GetItemInventorySlotKey(types.Index2HweaponType), c.GetItemInventorySlotInfo(types.IndexChestType) == INVTYPE_CHEST,
            c.GetItemInventorySlotKey(types.IndexNonEquipType), c.IsEquippedItemType("Weapon"), c.IsEquippedItemType("Swords"),
            c.IsEquippedItemType("Armor"))
        ctx.character({ equipment = {} })
        return J(before, c.GetItemInventoryType(a), c.IsEquippedItemType("Weapon"), (c.GetItemInventoryTypeByID(987654)))
    end
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, f, client), "returned [17|29|17|INVTYPE_2HWEAPON|true|INVTYPE_NON_EQUIP|true|true|false|nil|false|nil]")
    end
end)

test("item metadata: recorded inventory types include class, subclass and localized slot", function()
    local function f(ctx)
        ctx.character({ equipment = { [16] = 90001 } })
        return J(C_Item.GetItemInventoryTypeByID("Test Blade"), C_Item.GetItemInventoryTypeByID(90002),
            C_Item.IsEquippedItemType("Two-Handed Swords"), C_Item.IsEquippedItemType("Bows"),
            C_Item.GetItemInventorySlotInfo(17) == INVTYPE_2HWEAPON)
    end
    T.eq(ok(9, f, ERA, { recordings = "tests/fixtures/Level9/rec" }), "returned [17|26|true|false|true]")
end)

test("item metadata: sockets, category limits and spec eligibility use the selected item, not an unrelated slot", function()
    local function f(ctx)
        local c = C_Item
        local link = "item:990010:0:42"
        ctx.character({ bags = { [0] = { slots = {
            { id = 990010, link = link, sockets = 2, addedSockets = 1, creationContext = "Raid",
                uniqueness = { isUnique = true, limitCategoryName = "Ring", limitCategoryCount = 2, limitCategoryID = 501 },
                specs = { { classID = 1, specID = 71 }, { classID = 1, specID = 72 }, { classID = 2, specID = 65 } } },
            { id = 990011, stats = { EMPTY_SOCKET_RED = 1, EMPTY_SOCKET_YELLOW = 2 }, specs = {} }
        } } } })
        local specs = c.GetItemSpecInfo(link)
        specs[1] = 999
        return J(c.GetItemNumSockets(link), c.GetItemNumAddedSockets(990010), c.GetItemNumSockets(990011),
            J(c.GetItemUniqueness(link)), J(c.GetItemUniquenessByID(990010)), select("#", c.GetItemUniqueness(990011)),
            J(c.GetItemCreationContext(link)), table.concat(c.GetItemSpecInfo(link), ","), c.DoesItemContainSpec(link, 1),
            c.DoesItemContainSpec(link, 2, 71), c.DoesItemContainSpec(link, 2, 65), #c.GetItemSpecInfo(990011))
    end
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, f, client), "returned [3|1|3|501|2|true|Ring|2|501|0|990010|Raid|71,72,65|true|false|true|0]")
    end
end)

test("item identity: location checks follow slot reuse while GUIDs follow their records", function()
    T.eq(W.final(function(ctx, st)
        ctx.character({bags={[0]={slots={{id=990020,bindType=8},{id=990021,bindType=9}}}}})
        st.character.state().scrapping={items={[990021]=true}}
        local a,b=ItemLocation:CreateFromBagAndSlot(0,1),ItemLocation:CreateFromBagAndSlot(0,2)
        local c=C_Item
        local guid=c.GetItemGUID(b)
        local function check(loc)
            return J(c.GetItemGUID(loc)==guid,c.IsBoundToAccountUntilEquip(loc),c.CanScrapItem(loc))
        end
        local before=check(b)
        local function move(src,dest)
            C_Container.PickupContainerItem(0,src)
            C_Container.PickupContainerItem(0,dest)
        end
        move(1,3)
        move(2,1)
        move(3,2)
        return J(before,check(a),check(b))
    end, FOREVER), "returned [true|true|true|true|true|true|false|false|false]")
end)

test("item metadata: account-bound and until-equipped bind types are distinct", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ bags = { [0] = { slots = { { id = 990020, bindType = 8 }, { id = 990021, bindType = 9 } } } },
            equipment = { [7] = { id = 990022, bindType = 9 } } })
        local c = C_Item
        return J(c.IsItemBindToAccountUntilEquip(990020), c.IsItemBindToAccountUntilEquip("item:990021"),
            c.IsBoundToAccountUntilEquip(ItemLocation:CreateFromBagAndSlot(0, 2)),
            c.IsBoundToAccountUntilEquip(ItemLocation:CreateFromEquipmentSlot(7)))
    end, FOREVER), "returned [false|true|true|false]")
end)

test("item factory: bag and equipment objects track current slots and explicit backing changes", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ bags = { [0] = { slots = { { id = 118, name = "Red", quality = 2, texture = 42, itemLevel = 6 } } } },
                equipment = { [7] = { id = 120, name = "Legs", equipLoc = "INVTYPE_LEGS" } } })
            local loc = ItemLocation:CreateFromBagAndSlot(0, 1)
            local obj, bag, worn = Item:CreateFromItemLocation(loc), Item:CreateFromBagAndSlot(0, 1), Item:CreateFromEquipmentSlot(7)
            assert(obj:GetItemLocation() == loc and obj:HasItemLocation() and not obj:GetStaticBackingItem())
            assert(obj:GetItemLink() == C_Item.GetItemLink(loc) and bag:GetItemGUID() == C_Item.GetItemGUID(loc))
            assert(obj:IsItemInPlayersControl() and obj:IsItemDataCached() and obj:GetItemQualityColor().hex == ITEM_QUALITY_COLORS[2].hex)
            obj:LockItem()
            assert(bag:IsItemLocked())
            bag:UnlockItem()
            local before = J(obj:GetItemName(), obj:GetItemQuality(), obj:GetItemIcon(), obj:GetCurrentItemLevel(),
                obj:IsItemLocked(), worn:GetItemID(), worn:GetInventoryType())
            loc:SetEquipmentSlot(7)
            assert(obj:GetItemName() == "Legs")
            ctx.character({ bags = { [0] = { slots = { { id = 121, name = "Blue" } } } }, equipment = {} })
            assert(obj:IsItemEmpty() and worn:IsItemEmpty() and worn:GetItemName() == nil and worn:IsItemDataCached())
            obj:SetItemLink("item:6948")
            assert(not obj:HasItemLocation() and obj:GetItemID() == 6948)
            obj:SetItemLocation(bag:GetItemLocation())
            assert(obj:GetItemID() == 121)
            obj:Clear()
            return J(before, bag:GetItemName(), obj:IsItemEmpty(), obj:HasItemLocation())
        end, client), "returned [Red|2|42|6|false|120|7|Blue|true|false]")
    end
end)

test("item factory: Forever GUID lookup is live and matches by ID or equivalent location", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ bags = { [0] = { slots = { { id = 118, count = 3, maxStack = 5, quality = 2 }, 118 } } } })
        local slot, other = Item:CreateFromBagAndSlot(0, 1), Item:CreateFromBagAndSlot(0, 2)
        local guid = slot:GetItemGUID()
        local obj = Item:CreateFromItemGUID(guid)
        assert(obj:GetItemGUID() == guid and not obj:HasItemLocation() and obj:GetItemLocation():IsEqualTo(slot:GetItemLocation()))
        assert(Item:DoItemsMatch(obj, other) and Item:DoItemsMatch(slot, Item:CreateFromItemID(118)))
        assert(not Item:DoItemsMatch(obj, nil) and not Item:DoItemsMatch(nil, obj) and not obj:Matches(nil))
        assert(obj:IsRecordDataCached() and obj:IsStackable())
        local r, g, b = obj:GetItemQualityColorRGB()
        assert(r == ITEM_QUALITY_COLORS[2].r and g == ITEM_QUALITY_COLORS[2].g and b == ITEM_QUALITY_COLORS[2].b)
        local before = J(obj:GetItemID(), obj:GetStackCount(), obj:GetItemMaxStackSize())
        local cancel = obj:ContinueWithCancelOnRecordLoad(function() error("cancelled") end)
        assert(cancel())
        ctx.character({ bags = {} })
        assert(obj:IsItemEmpty() and obj:GetItemLocation() == nil and obj:GetItemGUID() == guid)
        assert(not obj:Matches(slot) and not slot:Matches(other))
        assert(Item:DoItemsMatch(slot, Item:CreateFromBagAndSlot(0, 1)))
        obj:SetItemID(118)
        return J(before, obj:GetItemGUID(), obj:GetItemID())
    end, FOREVER), "returned [118|3|5|nil|118]")
end)

test("item factory: empty slots are valid locations and malformed factory arguments raise Usage errors", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function()
            local function bad(fn, value)
                local success, msg = pcall(fn, Item, value)
                return not success and msg:find("Usage: Item:", 1, true) ~= nil
            end
            local loc = ItemLocation:CreateFromBagAndSlot(0, 2)
            assert(Item:CreateFromItemLocation(loc):IsItemEmpty())
            loc:Clear()
            return J(bad(Item.CreateFromItemLocation, loc), bad(Item.CreateFromItemLocation, {}),
                bad(Item.CreateFromBagAndSlot, "bag"), bad(Item.CreateFromEquipmentSlot, false),
                Item.CreateFromItemGUID == nil or bad(Item.CreateFromItemGUID, 7))
        end, client), "returned [true|true|true|true|true]")
    end
end)

test("item locations follow individual stacks, empty slots and equipment changes", function()
    local function f(ctx)
        ctx.character({ bags = { [0] = { slots = { [1] = { id = 118, name = "Red", quality = 0, count = 2, maxStack = 5, texture = 42 },
            [2] = { id = 118, count = 3 } } } }, equipment = { [7] = { id = 12, name = "Legs", quality = 3 } } })
        local loc = ItemLocation:CreateFromBagAndSlot(0, 1)
        local first = J(C_Item.GetItemID(loc), C_Item.GetItemName(loc), C_Item.GetItemQuality(loc), C_Item.GetStackCount(loc),
            C_Item.GetItemMaxStackSize(loc), C_Item.GetItemIcon(loc), C_Item.GetStackCount({ bagID = 0, slotIndex = 2 }))
        ctx.character({ bags = { [0] = { slots = {} } } })
        local empty = J(loc:IsValid(), C_Item.GetItemID(loc), C_Item.GetStackCount(loc), C_Item.IsItemDataCached(loc))
        loc:SetEquipmentSlot(7)
        return J(first, empty, loc:IsValid(), C_Item.GetItemID(loc), C_Item.GetItemName(loc), C_Item.GetItemQuality(loc),
            C_Item.GetStackCount(loc), (C_Item.GetItemMaxStackSize(loc)))
    end
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, f, client), "returned [118|Red|0|2|5|42|3|false|nil|nil|false|true|12|Legs|3|1|nil]")
    end
end)

test("item locations defer cached data until the requested item loads", function()
    local function f(ctx)
        local got = watch("ITEM_DATA_LOAD_RESULT")
        ctx.character({ bags = { [0] = { slots = { [1] = { id = 987654, name = "Delayed", quality = 2, maxStack = 8 } } } } })
        local loc = ItemLocation:CreateFromBagAndSlot(0, 1)
        local before = J(C_Item.GetItemID(loc), C_Item.IsItemDataCached(loc), C_Item.GetItemName(loc), C_Item.GetItemQuality(loc),
            C_Item.GetItemMaxStackSize(loc), C_Item.GetItemLink(loc), (C_Item.GetItemIcon(loc)))
        C_Item.RequestLoadItemData(loc)
        local n = #got
        ctx.advance(0)
        return J(before, n, table.concat(got, ","), C_Item.IsItemDataCached(loc), C_Item.GetItemName(loc), C_Item.GetItemQuality(loc),
            C_Item.GetItemMaxStackSize(loc), C_Item.GetItemMaxStackSizeByID(987654), C_Item.GetItemLink(loc) == C_Container.GetContainerItemLink(0, 1))
    end
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, f, client, { uncachedItems = { 987654 } }),
            "returned [987654|false|nil|nil|nil|nil|nil|0|ITEM_DATA_LOAD_RESULT|987654|true|true|Delayed|2|8|8|true]")
    end
end)

test("item locations resolve recorded stack limits by ID and slot", function()
    local function f(ctx)
        ctx.character({ equipment = { [1] = 905003 } })
        local loc = ItemLocation:CreateFromEquipmentSlot(1)
        return J(C_Item.GetItemName(loc), C_Item.GetItemMaxStackSize(loc), C_Item.GetItemMaxStackSizeByID("item:905003"))
    end
    T.eq(ok(9, f, ERA, { recordings = "tests/fixtures/Level9Rec" }), "returned [Fixture Cloth|5|5]")
end)

if not shared then W.finish() end
