-- Offline level 9: Blizzard UI Lua read from a local source, and the widget state model (a setter keeps its state).
-- Split from the former tests/test_level9.lua by area; the helpers every area shares are in tests/level9_helpers.lua.
local ns, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local Runner, FAKE_MEASURED, withRealData, FX, ERA, FOREVER, at, ok = W.Runner, W.FAKE_MEASURED, W.withRealData, W.FX, W.ERA, W.FOREVER, W.at, W.ok

-- === feat/l9-uisource (#157): Blizzard's own UI Lua from a local source, for names the census only stubs ===
local UIS = "tests/fixtures/UISource"
local uisRestore
local function uisClient(client, source, clock, inspect)
    if uisRestore then uisRestore() end -- a client leaves its globals behind: each starts from the state before the first
    uisRestore = H.snapshot()
    T.finally(function() if uisRestore then uisRestore(); uisRestore = nil end end)
    local surface = assert(H.clientSurface(client, "."))
    return H.stubClient({ client = surface, widgets = true, gameData = true, level8 = true, level9 = true, uiSource = source, clock = clock, inspectUISource = inspect })
end

test("Forever panel reveal resizes a labelled tab using stock OnShow", function()
    local source = H.uiSourceDir("forever")
    local st = uisClient("forever", source)
    local panel = CreateFrame("Frame", nil, UIParent)
    local tab = CreateFrame("Button", "CalibrationTab", panel, "PanelTabButtonTemplate")
    tab:SetWidth(116)
    tab:SetText("Sample tab")
    T.eq(tab.Text:GetText(), "Sample tab")
    local events = {}
    tab:HookScript("OnShow", function() events[#events+1] = "show" end)
    tab:HookScript("OnHide", function() events[#events+1] = "hide" end)
    panel:Hide()
    tab:Hide()
    tab:Show()
    T.same(events, {"hide"})
    local child = CreateFrame("Frame", nil, panel)
    child:Hide()
    local reveals = 0
    child:SetScript("OnShow", function() reveals = reveals + 1 end)
    panel:SetScript("OnShow", function() child:Show() end)
    panel:Show()
    panel:Show()
    T.eq(reveals, 1)
    T.same(events, {"hide", "show"})
    if source then
        T.eq(st.installedFrom["PanelTabButtonMixin.OnShow"], "blizzard-ui")
        -- Native 71542 measured 78.33. Font metrics on this pin are approximate.
        T.ok(math.abs(tab:GetWidth() - 78.33) < 5, "stock tab resized to fit the label")
    end
end)

for _, client in ipairs({ "era", "forever" }) do
    test(client .. " missing boolean CVar passes through the public wrapper", function()
        local source = H.uiSourceDir(client)
        local st = uisClient(client, source)
        if source then T.eq(st.installedFrom.GetCVarBool, "blizzard-ui") end
        T.eq(GetCVarBool("player"), nil)
        T.eq(C_CVar.GetCVarBool("player"), nil)
        C_CVar.SetCVar("autoLootDefault", "0")
        T.eq(GetCVarBool("autoLootDefault"), false)
    end)

    test(client .. " key command lookup preserves keyboards, modifiers and overrides", function()
        local source = H.uiSourceDir(client)
        local st = uisClient(client, source)
        SetBinding("1", "ACTIONBUTTON1")
        T.eq(GetBindingFromClick(1), "ACTIONBUTTON1")
        T.eq(GetBindingFromClick("1"), GetBindingFromInput("1"))
        T.eq(st.installedFrom.GetBindingFromClick, source and "blizzard-ui" or "fake_keycontrols.lua")
        st.mods = { shift = true, meta = true }
        SetBinding("SHIFT-META-K", "JUMP")
        SetBinding("SHIFT-META-BUTTON2", "TOGGLEGAMEMENU")
        T.eq(GetBindingFromClick("K"), "JUMP")
        T.eq(GetBindingFromClick("RightButton"), "TOGGLEGAMEMENU")
        SetOverrideBinding("owner", true, "SHIFT-META-K", "SCREENSHOT")
        T.eq(GetBindingFromClick("K"), "SCREENSHOT")
        ClearOverrideBindings("owner")
        T.eq(GetBindingFromClick("K"), "JUMP")
    end)
end

if H.uiSourceDir("forever") then
    test("stock aura maps reject secret keys before lookup or assignment", function()
        local ui
        local st = uisClient("forever", H.uiSourceDir("forever"), nil, function(_, env) ui = env end)
        local group = ui.AuraContainerUtil.CreateAuraGroup({ filterString="HELPFUL", frameProvider={} })
        local map = group:GetFramesByAura()
        st.character.set({ secrets={health=true} })
        local key = UnitHealth("player")
        T.eq(issecretvalue(key), true)
        map[42] = key
        T.eq(map[42], key)
        T.eq(map[43], nil)
        T.raises(function() return map[key] end, "secret key")
        T.raises(function() map[key] = 42 end, "secret key")
        T.eq(rawget(map, key), nil)
        map[42] = nil
        T.eq(next(map), nil)
        T.raises(function() rawset(map, key, true) end, "secret key")
        T.eq(rawget(map, key), nil)
        local ordinary = {}
        ui.settablesecurity(ordinary, Enum.TableSecurityOption.DisallowSecretKeys)
        T.eq(getmetatable(ordinary), nil)
        T.eq(st.installedFrom.settablesecurity, "fake_typed.lua (nothing)")
    end)
end

for _,client in ipairs({"era","forever"}) do
    test("environment access: "..client.." separates addon globals from stock exports",function()
        local st=uisClient(client,UIS)
        T.ok(GetGlobalEnvironment()==_G and GetCurrentEnvironment()==_G)
        local globals = _G
        local current, global = GetCurrentEnvironment, GetGlobalEnvironment
        local stock, exports = st.uiSource.env.CheckThatStockScope()
        T.ok(stock == exports and stock ~= globals and stock.CheckThatScopeExample)
        -- Rebinding a global name does not change the table the addon chunk runs in.
        rawset(globals, "_G", {})
        local okCurrent, addonScope = pcall(current)
        local okGlobal, globalScope = pcall(global)
        rawset(globals, "_G", globals)
        T.ok(okCurrent and addonScope == globals, "current addon environment changed")
        T.ok(okGlobal and globalScope == globals, "global addon environment changed")
        T.eq(st.uiSource.env.CheckThatScopeExample,true)
        T.eq(rawget(_G,"CheckThatScopeExample"),nil)
        T.eq((st.clientHooks or {})["Object.static.subclassed"], nil)
    end)
end

test("environment access: Forever texture methods bypass widget overrides",function()
    uisClient("forever",H.uiSourceDir("forever"))
    local native=GetTextureMetatable().__index
    T.eq(native.SetText,nil)
    T.eq(GetTextureMetatable().__index,native)
    local texture=UIParent:CreateTexture()
    texture.SetTexture=function() error("unexpected override") end
    native.SetTexture(texture,12345)
    T.eq(texture:GetTexture(),12345)
    T.ok(native.IsObjectType(texture,"Texture"))
end)

test("commerce gap: Era product choices are isolated fixture snapshots", function()
    local st = uisClient("era")
    T.same(C_ProductChoice.GetChoices(), {})
    st.capi.set({ account = { productChoices = {{ id = 7, products = {{ id = 9, name = "Reward" }, { id = 10, disabled = true }} }} } })
    C_ProductChoice.GetChoices()[1] = 0
    C_ProductChoice.GetProducts(7)[1].name = "Renamed"
    T.same(C_ProductChoice.GetChoices(), {7})
    T.eq(C_ProductChoice.GetProducts(7)[1].name, "Reward")
    T.same(C_ProductChoice.GetProducts(99), {})
    local events = {}
    st.fireEvent = function(event)
        events[#events + 1] = event
        return 1
    end
    T.eq(C_ProductChoice.MakeSelection(7, 10), false)
    T.eq(C_ProductChoice.MakeSelection(7, 9), true)
    T.same(C_ProductChoice.GetChoices(), {})
    T.eq(C_ProductChoice.MakeSelection(7, 9), false)
    T.same(events, {})
    T.eq(st.beforeAdvance(), nil)
    T.same(events, {"PRODUCT_CHOICE_UPDATE"})
end)

test("commerce gap: Forever account preference requests and partial updates deliver events", function()
    local st = uisClient("forever")
    H.clock(st)
    T.eq(C_AccountServices.RequestPreferredPlaySettings(), false)
    st.capi.set({ account = { preferredPlay = {
        localeIDs = {2, 4}, datacenterLocalityIDs = {8, 9},
        preferredLocaleID = 2, preferredDatacenterLocalityID = 8, canChangeLocale = true, changeCooldownDays = 1,
    } } })
    local frame = CreateFrame("Frame")
    local updates = {}
    st.fireEvent = function(event, ...)
        if frame:IsEventRegistered(event) then frame:GetScript("OnEvent")(frame, event, ...) end
        return 1
    end
    frame:RegisterEvent("PREFERRED_PLAY_SETTINGS_UPDATED")
    frame:SetScript("OnEvent", function()
        updates[#updates + 1] = {C_AccountServices.GetPreferredPlaySettings()}
    end)
    T.eq(C_AccountServices.RequestPreferredPlaySettings(), true)
    T.same(updates, {})
    st.beforeAdvance()
    T.same(updates, {{true, 2, 8, 0, 0, 1}})
    C_AccountServices.SetPreferredPlaySettings(4, 0)
    C_AccountServices.SetPreferredPlaySettings(0, 9)
    C_AccountServices.SetPreferredPlaySettings(2, 0)
    T.eq(st.beforeAdvance(), nil)
    T.same(updates[2], {true, 4, 8, GetServerTime(), 0, 1})
    T.eq(#updates, 2)
end)

for _, client in ipairs({"era", "forever"}) do
    if H.uiSourceDir(client) then
        test("restricted infrastructure: "..client.." public closure calls keep stock rejection and host string methods", function()
            local mt = getmetatable("")
            local index, lock = mt.__index, mt.__metatable
            local st = uisClient(client, H.uiSourceDir(client))
            T.eq(getmetatable(""), mt)
            T.eq(mt.__index, index)
            T.eq(mt.__metatable, lock)
            for _, name in ipairs({"CallRestrictedClosure", "AddReferencedFrame", "PropagateForbiddenToReferencedFrames"}) do
                T.eq(st.installedFrom[name], "blizzard-ui")
            end
            local owner, other = CreateFrame("Frame"), CreateFrame("Frame")
            local function attempt(work)
                CallRestrictedClosure(owner, "self", work, nil, "Changed = true")
            end
            T.raises(function() attempt({}) end, "Invalid working environment")
            local work = rtable.newtable()
            T.raises(function() attempt(work) end, "Cannot declare closure factories from insecure code")
            T.eq(work.Changed, nil)
            AddReferencedFrame(other)
            if client == "forever" then owner:AddForbiddenAspects(2) else owner:SetForbidden(true) end
            T.raises(function() attempt(work) end, "Cannot use SecureHandlers API on forbidden frames")
            PropagateForbiddenToReferencedFrames()
            T.eq(other:IsForbidden(), false)
        end)

        test("restricted infrastructure: "..client.." incomplete execution source keeps all three fallbacks", function()
            local dir = "Interface/AddOns/Blizzard_RestrictedAddOnEnvironment/"
            local root = H.uiSourceDir(client)
            local path = "/Blizzard_RestrictedAddOnEnvironment/RestrictedInfrastructure.lua"
            local file = assert(io.open(root.."/Interface/AddOns"..path) or io.open(root.."/AddOns"..path)
                or io.open(root..path))
            local infrastructure = file:read("*a")
            file:close()
            local st = uisClient(client, W.tmpTree({
                ["Interface/AddOns/Blizzard_SharedXMLBase/Blizzard_SharedXMLBase.toc"] = "",
                [dir.."Blizzard_RestrictedAddOnEnvironment.toc"] = "RestrictedInfrastructure.lua\nRestrictedExecution.lua",
                [dir.."RestrictedInfrastructure.lua"] = infrastructure,
                [dir.."RestrictedExecution.lua"] = "function AddReferencedFrame() end",
            }))
            T.eq(st.installedFrom.IsFrameHandle, "blizzard-ui")
            T.eq(st.installedFrom.AddReferencedFrame, nil)
            T.eq(st.installedFrom.PropagateForbiddenToReferencedFrames, nil)
            T.eq(st.installedFrom.CallRestrictedClosure, nil)
        end)

        test("restricted infrastructure: "..client.." stock handles and readonly tables share snippet identity", function()
            local st = uisClient(client, H.uiSourceDir(client))
            st.onUIFailure = function(path) error(path) end
            local header = CreateFrame("Frame", nil, UIParent, "SecureHandlerBaseTemplate")
            local other = CreateFrame("Frame")
            local h, child = GetFrameHandle(header), GetFrameHandle(other)
            T.ok(IsFrameHandle(h, true))
            T.ok(IsFrameHandle(child))
            T.eq(IsFrameHandle(child, true), false)
            T.eq(IsFrameHandle(other), false)
            T.eq(GetFrameHandleFrame(h), header)
            T.eq(GetFrameHandleFrame(child, true, true), nil)
            header:SetFrameRef("child", other)
            header:Execute([[T = newtable(self, self:GetFrameRef("child"), newtable(7))]])
            local t = GetManagedEnvironment(header).T
            T.eq(t[1], h)
            T.eq(t[2], child)
            T.ok(IsWritableRestrictedTable(t))
            T.eq(IsWritableRestrictedTable({}), false)
            local view = GetReadonlyRestrictedTable(t)
            T.eq(GetReadonlyRestrictedTable(view), view)
            T.eq(view[3][1], 7)
            T.raises(function() view[3][1] = 8 end, "read-only")
            t[3][1] = 9
            T.eq(view[3][1], 9)
            T.raises(function() GetReadonlyRestrictedTable({}) end, "Invalid restricted table")
            local map = rtable.newtable()
            map.a = "x"
            T.eq(string.rtgsub("ab", "%a", map), "xb")
            T.eq(st.installedFrom.IsFrameHandle, "blizzard-ui")
        end)
    end
end

for _,client in ipairs({"era","forever"}) do
    test("commerce gap: "..client.." store availability is scoped to the requested group", function()
        local st = uisClient(client)
        T.eq(C_StorePublic.DoesGroupHavePurchaseableProducts(3), false)
        st.capi.set({ flags = { store = true, storeProductGroups = { [3] = true, [5] = false } } })
        T.eq(C_StorePublic.DoesGroupHavePurchaseableProducts(3), true)
        T.eq(C_StorePublic.DoesGroupHavePurchaseableProducts(5), false)
        T.eq(C_StorePublic.DoesGroupHavePurchaseableProducts(8), false)
        T.raises(function() C_StorePublic.DoesGroupHavePurchaseableProducts("3") end, "groupID")
    end)
    test("restricted infrastructure: "..client.." incomplete module preserves the existing proxy registry", function()
        local dir = "Interface/AddOns/Blizzard_RestrictedAddOnEnvironment/"
        local root = W.tmpTree({
            ["Interface/AddOns/Blizzard_SharedXMLBase/Blizzard_SharedXMLBase.toc"] = "",
            [dir.."Blizzard_RestrictedAddOnEnvironment.toc"] = "RestrictedInfrastructure.lua",
            [dir.."RestrictedInfrastructure.lua"] = "function InitFrameHandleNamespace() end; rtable = {}",
        })
        local st = uisClient(client, root)
        T.eq(st.installedFrom.IsFrameHandle, nil)
        local t = rtable.newtable("sample")
        T.eq(t[1], "sample")
    end)
    test("token inbound: "..client.." partial source cannot publish unbound requests", function()
        local dir = "Interface/AddOns/Blizzard_WowTokenUI/"
        local root = W.tmpTree({
            ["Interface/AddOns/Blizzard_SharedXMLBase/Blizzard_SharedXMLBase.toc"] = "",
            [dir.."Blizzard_WowTokenUI.toc"] = "Blizzard_WowTokenUIInbound.lua",
            [dir.."Blizzard_WowTokenUIInbound.lua"] = "function WowTokenRedemptionFrame_ShowDialog() error('missing frame') end",
        })
        local st = uisClient(client, root)
        T.eq(st.installedFrom.WowTokenRedemptionFrame_ShowDialog, nil)
    end)
    test("shop source: "..client.." partial flows keep unbound controls unavailable", function()
        local dir = "Interface/AddOns/Blizzard_CatalogShopTopUpFlow/"
        local root = W.tmpTree({
            ["Interface/AddOns/Blizzard_SharedXMLBase/Blizzard_SharedXMLBase.toc"] = "",
            [dir.."Blizzard_CatalogShopTopUpFlow.toc"] = "Blizzard_CatalogShopTopUpFlow_Inbound.lua",
            [dir.."Blizzard_CatalogShopTopUpFlow_Inbound.lua"] = "function CatalogShopTopUpFrame_GetFrame() return CatalogShopTopUpFrame end",
        })
        local st = uisClient(client, root)
        T.eq(st.installedFrom.CatalogShopTopUpFrame_GetFrame, nil)
    end)
    test("store inbound: "..client.." incomplete source leaves the bridge unavailable", function()
        local dir = "Interface/AddOns/Blizzard_StoreUI/"
        local inbound = client == "era" and "Classic/Blizzard_StoreUIInbound.lua" or "Blizzard_Shared_StoreUIInbound.lua"
        local root = W.tmpTree({
            ["Interface/AddOns/Blizzard_SharedXMLBase/Blizzard_SharedXMLBase.toc"] = "",
            [dir.."Blizzard_StoreUI.toc"] = inbound,
            [dir..inbound] = "function StoreFrame_SetShown(shown) StoreFrame:SetAttribute('action', shown) end",
        })
        local st = uisClient(client, root)
        T.eq(st.installedFrom.StoreFrame_SetShown, nil)
        T.raises(function() C_StorePublic.EventStoreUISetShown(true, {}) end, "contextKey")
        T.eq(st.capi.get().storeVisibility, nil)
    end)
    if H.uiSourceDir(client) then
        if client == "forever" then
            test("commerce gap: Forever stock store toggle switches between active stores", function()
                local env
                local st = uisClient(client, H.uiSourceDir(client), nil, function(_, e) env = e end)
                T.eq(st.installedFrom.ToggleStoreUI, "blizzard-ui")
                st.capi.set({ flags = { store = true } })
                CheckActiveStoreForFree("PLAYER_LOGIN")
                T.eq(rawget(env, "StoreFrame"):GetAttribute("checkforfree"), "PLAYER_LOGIN")
                ToggleStoreUI("legacy")
                T.eq(StoreFrame_IsShown(), true)
                T.eq(StoreEscapePressed(), true)
                T.eq(StoreFrame_IsShown(), false)
                st.capi.set({ catalogShop = { enabled = true } })
                ToggleStoreUI("catalog")
                T.eq(CatalogShopInboundInterface.IsShown(), true)
                T.eq(StoreFrame_IsShown(), false)
                ToggleStoreUI()
                T.eq(CatalogShopInboundInterface.IsShown(), false)
                SetStoreUIShown(true)
                T.eq(StoreFrame_IsShown(), true)
                SetStoreUIShown(false)
                T.eq(StoreFrame_IsShown(), false)
            end)
        end
        test("panel sources: "..client.." class dropdown uses client classes and selection callbacks", function()
            local st = uisClient(client, H.uiSourceDir(client))
            st.onUIFailure = function(path) error(path) end
            T.eq(st.installedFrom["ClassMenu.InitClassSpecDropdown"], "blizzard-ui")
            local menu, rows, class, spec = {}, {}, 0, 0
            function menu:EnableRegenerateOnResponse() self.regenerate = true end
            function menu:SetSelectionText(fn) self.label = fn end
            function menu:SetupMenu(fn) fn(self,self) end
            function menu:SetTag(tag) self.tag = tag end
            function menu:CreateRadio(label, selected, click, data)
                rows[#rows+1] = {label=label, selected=selected, click=click, data=data}
            end
            ClassMenu.InitClassSpecDropdown(menu, function() return class end, function() return spec end,
                function(c,s) class,spec = c,s end, true)
            T.ok(menu.regenerate)
            T.eq(menu.tag, "MENU_CLASS_FILTER")
            T.eq(menu.label({rows[1]}), ALL_CLASSES)
            T.ok(rows[1].selected(rows[1].data))
            T.ok(#rows > 1)
            rows[2].click(rows[2].data)
            T.ok(rows[2].selected(rows[2].data))
            T.eq(spec,0)
            T.eq(rows[2].label, GetClassInfo(class))
        end)
        test("panel sources: "..client.." checkout consumes escape only while shown", function()
            local env
            local st = uisClient(client, H.uiSourceDir(client), nil, function(_, e) env=e end)
            T.eq(st.installedFrom["SimpleCheckoutInboundInterface.EscapePressed"], "blizzard-ui")
            local api = SimpleCheckoutInboundInterface
            T.eq(api.IsShown(), false)
            T.eq(api.EscapePressed(), false)
            env.SimpleCheckout:Show()
            T.eq(api.IsShown(), true)
            T.eq(api.EscapePressed(), true)
            if client == "forever" then T.eq(SimpleCheckout_EscapePressed(),true) end
            T.eq(env.SimpleCheckout:IsShown(), true)
            env.SimpleCheckout:Hide()
            T.eq(api.EscapePressed(), false)
        end)
        if client == "forever" then
            test("panel sources: Forever challenge notices follow earned categories and ancestors", function()
                T.eq(ok(9, function(ctx)
                    local a = { available = true, categories = { { id = 11, name = "A" }, { id = 12, name = "B", parentID = 11 } },
                        [7] = { categoryID = 12, name = "Explore" } }
                    ctx.character({ achievements = a })
                    local util = LegacyChallengeViewedUtil
                    local before = util.HasAnyUnviewedChallenges()
                    a[7].completed = true
                    ctx.character({ achievements = a })
                    util.MarkCategoryViewed(11)
                    local parent, child = util.CategoryHasUnviewedChallenges(11), util.CategoryHasUnviewedChallenges(12)
                    util.MarkCategoryViewed(12)
                    return W.J(before, parent, child, util.HasAnyUnviewedChallenges())
                end, FOREVER), "returned [false|true|true|false]")
            end)
            test("panel sources: Forever scene manager switches UI mode for minigames only", function()
                T.eq(ok(9, function(ctx)
                    local got = W.watch("CLIENT_SCENE_OPENED", "CLIENT_SCENE_CLOSED")
                    local kind = Enum.ClientSceneType.MinigameSceneType
                    ctx.state({ clientScene = Enum.ClientSceneType.DefaultSceneType })
                    local initial = UIModeUtil.IsModeActive("ClientScene")
                    ctx.state({ clientScene = kind })
                    ctx.state({ clientScene = kind })
                    assert(not pcall(ctx.state, { clientScene = -1 }))
                    local active = UIModeUtil.IsModeActive("ClientScene") and C_ClientScene.IsSceneTypeActive(kind)
                    ctx.state({ clientScene = false })
                    return W.J(initial, active, UIModeUtil.IsModeActive("ClientScene"), table.concat(got, ","))
                end, FOREVER), "returned [false|true|false|CLIENT_SCENE_OPENED|0,CLIENT_SCENE_CLOSED,CLIENT_SCENE_OPENED|1,CLIENT_SCENE_CLOSED]")
            end)
        end
        test("token inbound: "..client.." stock dialog, balance, cancellation and error routing", function()
            local env
            local st = uisClient(client, H.uiSourceDir(client), {precise=true}, function(_, e) env = e end)
            st.onUIFailure = function(path) error("client callback failed: "..path) end
            for _, name in ipairs({"WowTokenRedemptionFrame_EscapePressed", "WowTokenRedemptionFrame_GetBalanceString",
                "WowTokenRedemptionFrame_ShowDialog", "WowToken_IsWowTokenAuctionDialogShown", "RedeemFailed"}) do
                T.eq(st.installedFrom[name], "blizzard-ui", name)
            end
            local rf = env.WowTokenRedemptionFrame
            T.ok(rf, st.uiSource.late.skipped["Blizzard_WowTokenUI/Blizzard_WowTokenUI.lua"] or "not loaded")
            T.eq(WowTokenRedemptionFrame_GetBalanceString(), "")
            st.capi.set({tokenMarket = { balanceAmount = 15, currency = {regionID = 1, formatShort = "$%s"},
                enabled = true, guaranteedPrice = 125000, priceLockDuration = 30 }})
            T.eq(WowTokenRedemptionFrame_GetBalanceString(), "$15")
            T.eq(WowTokenRedemptionFrame_EscapePressed(), false)
            env.WowTokenRedemptionFrame:Show()
            T.eq(WowTokenRedemptionFrame_EscapePressed(), true)
            T.eq(env.WowTokenRedemptionFrame:IsShown(), false)
            T.eq(st.capi.get().tokenMarket.redeemCancelled, true)
            WowTokenRedemptionFrame_ShowDialog("UNKNOWN_DIALOG")
            T.eq(env.WowTokenDialog:IsShown(), false)
            WowTokenRedemptionFrame_ShowDialog("WOW_TOKEN_CREATE_AUCTION", 17)
            T.eq(WowToken_IsWowTokenAuctionDialogShown(), true)
            T.eq(env.WowTokenDialog.dialogData, 17)
            WowTokenRedemptionFrame_ShowDialog("WOW_TOKEN_REDEEM_IN_PROGRESS")
            T.eq(WowToken_IsWowTokenAuctionDialogShown(), false)
            if client == "forever" then
                WowTokenRedemptionFrame_ShowDialog("RAF_GAME_TIME_REDEEM_CONFIRMATION_SUB", 2)
                T.eq(env.WowTokenDialog.dialogData, 2)
                T.ok(env.WowTokenDialog.ConfirmationDesc:GetText())
            end
            local msg
            H.stub(UIErrorsFrame,"AddMessage",function(_, text) msg = text end)
            RedeemFailed(LE_TOKEN_RESULT_ERROR_DISABLED)
            T.eq(msg, TOKEN_AUCTIONS_UNAVAILABLE)
            T.ok(msg)
            T.eq(rawget(_G, "C_WowTokenSecure"), nil)
        end)
        test("shop source: "..client.." item anchors, visibility and model preview lifecycle", function()
            local env
            local st = uisClient(client, H.uiSourceDir(client), nil, function(_, e) env = e end)
            st.onUIFailure = function(path) error(path) end
            for _, name in ipairs({"StoreShowPreviews", "HidePreviewFrame", "StorePreviewFrame_OnShow",
                "StorePreviewFrame_OnHide", "StoreSetItemTooltip", "CatalogShopSetItemTooltip", "CatalogShopVisibilityUpdated"}) do
                T.eq(st.installedFrom[name], "blizzard-ui", name)
            end
            local got = {}
            EventRegistry:RegisterCallback("CatalogShopFrame.VisibilityUpdated", function(_, shown) got[#got+1] = shown end, got)
            CatalogShopVisibilityUpdated(true)
            CatalogShopVisibilityUpdated(false)
            T.same(got, {true, false})
            for _, show in ipairs({StoreSetItemTooltip, CatalogShopSetItemTooltip}) do
                GameTooltip:Hide()
                GameTooltip:ClearAllPoints()
                show(6948, 11, 22, "TOPLEFT")
                T.eq(GameTooltip:GetOwner(), UIParent)
                T.ok(GameTooltip:IsShown())
                local point, parent, relative, x, y = GameTooltip:GetPoint(1)
                T.eq(point,"TOPLEFT")
                T.eq(parent,UIParent)
                T.eq(relative,"BOTTOMLEFT")
                T.eq(x,11)
                T.eq(y,22)
            end
            StoreShowPreviews({{creatureDisplayInfoID=21,modelSceneID=8,title="One"}})
            T.eq(ModelPreviewFrame.Display.Name:GetText(), "One")
            T.eq(ModelPreviewFrame.Display.allowZoom, false)
            T.eq(env.StoreFrame:GetAttribute("previewframeshown"), true)
            HidePreviewFrame()
            T.eq(ModelPreviewFrame:IsShown(), false)
            T.eq(env.StoreFrame:GetAttribute("previewframeshown"), false)
            if client == "era" then
                StoreShowPreview("Two", 42, 9)
                T.eq(ModelPreviewFrame.Display.Name:GetText(), "Two")
                T.eq(ModelPreviewFrame.Display.displayID, 42)
            end
        end)
        test("shop source: "..client.." top-up and refund requests stop at the panel", function()
            local st = uisClient(client, H.uiSourceDir(client))
            st.onUIFailure = function(path) error(path) end
            T.eq(st.installedFrom.CatalogShopTopUpFrame_GetFrame, "blizzard-ui")
            T.eq(st.installedFrom.CatalogShopRefundFlow_Show, "blizzard-ui")
            local api, parent = CatalogShopTopUpFlowInboundInterface, CreateFrame("Frame")
            local f = CatalogShopTopUpFrame_GetFrame()
            T.eq(f, CatalogShopTopUpFrame)
            api.SetShown(true, parent)
            T.eq(f:GetParent(), parent)
            T.eq(api.IsShown(),true)
            api.SetDesiredQuantity(12)
            api.SetCurrentBalance(4)
            api.SetSuggestedProduct(71)
            T.eq(f.desiredQuantity,12)
            T.eq(f.currentBalance,4)
            T.eq(f.TopUpProductContainerFrame.suggestedProductID,71)
            T.eq(api.EscapePressed(),true)
            T.eq(api.IsShown(),false)
            T.eq(api.EscapePressed(),false)
            CatalogShopRefundFlow_Show(23)
            local refund = CatalogShopRefundFlowInboundInterface
            T.eq(refund.IsShown(),true)
            T.eq(CatalogShopRefundFrame:GetAttribute("productid"),23)
            T.eq(refund.EscapePressed(),true)
            refund.SetShown(true)
            T.eq(CatalogShopRefundFrame:GetAttribute("productid"),nil)
            refund.SetShown(false)
            T.eq(refund.IsShown(),false)
        end)
        test("store inbound: "..client.." stock requests stay on the private frame", function()
            local env
            local st = uisClient(client, H.uiSourceDir(client), nil, function(_, e) env = e end)
            T.eq(st.installedFrom.StoreFrame_SetShown, "blizzard-ui")
            local frame = rawget(env, "StoreFrame")
            T.ok(frame and not StoreFrame_IsShown())
            T.eq(StoreFrame_EscapePressed(), false)
            StoreFrame_SetShown(true, 17)
            StoreFrame_SetShown(true, 17)
            T.eq(StoreFrame_IsShown(), true)
            T.eq(frame:GetAttribute("contextkey"), client == "forever" and "17" or nil)
            T.same(st.capi.get().storeVisibility, { { shown = true, contextKey = client == "forever" and "17" or nil } })
            frame.ErrorFrame:Show()
            T.eq(StoreFrame_EscapePressed(), true)
            T.eq(StoreFrame_IsShown(), true)
            frame.ErrorFrame:Hide()
            T.eq(StoreFrame_EscapePressed(), true)
            T.eq(StoreFrame_IsShown(), false)
            local requests = {}
            frame:HookScript("OnAttributeChanged", function(_, key) requests[#requests+1] = key end)
            StoreFrame_PreviewFrameIsShown(true)
            StoreFrame_CheckForFree("PLAYER_LOGIN")
            StoreFrame_SetTokenCategory()
            StoreFrame_OpenGamesCategory()
            StoreFrame_SetGamesCategory()
            StoreFrame_SetServicesCategory()
            StoreFrame_SelectBoost(2, "test", "Player-1")
            StoreFrame_SelectGameTimeProduct()
            T.same(requests, { "previewframeshown", "checkforfree", "settokencategory", "opengamescategory",
                "setgamescategory", "setservicescategory", "selectboost", "selectgametime" })
            T.same(frame:GetAttribute("selectboost"), { boostType = 2, reason = "test", guid = "Player-1" })
            if client == "era" then
                StoreFrame_OpenGameTimeCategory()
                StoreFrame_SelectActivateProduct("Player-1")
                T.eq(requests[9], "opengametimecategory")
                T.eq(frame:GetAttribute("selectactivateproduct"), "Player-1")
            else
                StoreFrame_SelectSubscriptionProduct()
                T.eq(frame:GetAttribute("selectsubscription"), true)
            end
            StoreFrame_SetShown(true)
            StoreFrame_SetShown(false)
            T.eq(st.capi.get().storeVisibility[3].shown, false)
            T.eq(StoreFrame_IsShown(), false)
        end)
        test("Battle.net client atlas: "..client.." resolves available clients and falls back to App",function()
            local st = uisClient(client,H.uiSourceDir(client))
            T.eq(st.installedFrom.BNet_GetBattlenetClientAtlas,"blizzard-ui")
            H.stub(C_Texture,"GetAtlasInfo",function(name) return name=="Battlenet-ClientIcon-WoW" and {} or nil end)
            T.eq(BNet_GetBattlenetClientAtlas("WoW"),"Battlenet-ClientIcon-WoW")
            T.eq(BNet_GetBattlenetClientAtlas("Unknown"),"Battlenet-ClientIcon-App")
            T.eq(BNet_GetBattlenetClientAtlas(nil),"Battlenet-ClientIcon-App")
        end)
    end
    test("palette export: "..client.." rebuilds each captured color and its text code",function()
        local source = H.uiSourceDir(client)
        local loaded
        local st = uisClient(client,source,nil,function(_,env)
            loaded = rawget(env,"NORMAL_FONT_COLOR_CODE") or loaded
        end)
        local data = st.surface.game
        local rows = C_UIColor.GetColors()
        local seen = {}
        for _, row in ipairs(rows) do
            local tag, color = row.baseTag, row.color
            T.eq(seen[tag],nil,tag)
            seen[tag] = true
            local sample = data.fields[tag]
            T.eq(color:GenerateHexColorMarkup(),data.strings[tag.."_CODE"],tag)
            T.same({color:GetRGBA()},{sample.r,sample.g,sample.b,sample.a})
        end
        T.eq(#rows,client=="era" and 201 or 330)
        T.ok(seen.NORMAL_FONT_COLOR and seen.CASTBAR_CLASSIC_GRAY)
        if source then T.eq(loaded,data.strings.NORMAL_FONT_COLOR_CODE) end
        local tag = rows[1].baseTag
        rows[1].color.r, rows[1].baseTag = -1, "mutated"
        local fresh = C_UIColor.GetColors()
        T.eq(fresh[1].baseTag,tag)
        T.eq(fresh[1].color.r,data.fields[tag].r)
    end)
    test("hover driver: "..client.." scrub preserves primitive positions",function()
        uisClient(client,H.uiSourceDir(client))
        local function check(...)
            T.eq(select("#",...),8)
            T.same({...},{[1]=0,[3]=false,[5]="ok"})
        end
        check(scrub(0,{},false,nil,"ok",secretwrap(1),print,nil))
        T.eq(select("#",scrub()),0)
    end)
    if H.uiSourceDir(client) then
        test("hover driver: "..client.." stock child bounds, timeout and cancellation",function()
            local st=uisClient(client,H.uiSourceDir(client),{start=1,frameStep=.05})
            for _,name in ipairs({"RegisterAutoHide","AddToAutoHide","UnregisterAutoHide"}) do
                T.eq(st.installedFrom[name],"blizzard-ui",name)
            end
            local function box(x)
                local f=CreateFrame("Frame",nil,UIParent)
                f:SetSize(40,40)
                f:SetPoint("BOTTOMLEFT",UIParent,"BOTTOMLEFT",x,10)
                f:Show()
                return f
            end
            local parent,child=box(10),box(100)
            local function hover(x,dt)
                st.character.set({input={pointer={x,20}}})
                local _,err=st.advance(dt)
                T.eq(err,nil)
            end
            RegisterAutoHide(parent,.5)
            AddToAutoHide(parent,child)
            hover(20,.1)
            hover(110,.1)
            hover(110,1)
            T.ok(parent:IsShown())
            hover(200,.1)
            hover(200,.6)
            T.eq(parent:IsShown(),false)
            T.eq(parent:GetAttribute("statehidden"),true)
            parent:Show()
            RegisterAutoHide(parent,.5)
            hover(20,.1)
            hover(200,.1)
            UnregisterAutoHide(parent)
            hover(200,1)
            T.ok(parent:IsShown())
            local handle=GetFrameHandle(parent)
            T.raises(function() handle:AddToAutoHide({}) end,"Invalid frame handle")
            handle:RegisterAutoHide(.5)
            hover(20,.1)
            parent:ClearAllPoints()
            parent:SetPoint("BOTTOMLEFT",UIParent,"BOTTOMLEFT",50,10)
            hover(200,.1)
            hover(200,1)
            T.ok(parent:IsShown())
            handle:RegisterAutoHide(.5)
            handle:AddToAutoHide(GetFrameHandle(child))
            hover(110,.1)
            hover(200,.1)
            handle:UnregisterAutoHide()
            hover(200,1)
            T.ok(parent:IsShown())
            handle:RegisterAutoHide(.5)
            handle:AddToAutoHide(GetFrameHandle(child))
            hover(110,.1)
            hover(200,.1)
            hover(200,.6)
            T.eq(parent:IsShown(),false)
        end)
    end
end

test("bootstrap scope: only tagged scripts for the active game run before loading the panel",function()
    local U=dofile("tests/fake_uisource.lua")
    local path="Interface/AddOns/Blizzard_MacroUI/"
    local dir=W.tmpTree({
        [path.."Blizzard_MacroUI.toc"]=[[## LoadOnDemand: 1
Panel.lua
Startup.lua [Bootstrap]
Excluded.lua [Bootstrap] [ExcludeLoadGameType camelot]
Panel.xml
]],
        [path.."Startup.lua"]="function MacroFrame_LoadUI() end",
        [path.."Panel.lua"]="error('body')",
        [path.."Excluded.lua"]="error('excluded')",
        [path.."Panel.xml"]='<Ui><Script file="Panel.lua"/></Ui>',
    })
    T.same(U.index(dir.."/Interface/AddOns","forever",true).files,{"Blizzard_MacroUI/Startup.lua"})
    T.same(U.index(dir.."/Interface/AddOns","era",true).files,{})
end)

test("bootstrap scope: a TOC whose name differs in case from its folder is found",function()
    local U=dofile("tests/fake_uisource.lua")
    local path="Interface/AddOns/Blizzard_BarbershopUI/"
    local dir=W.tmpTree({
        [path.."Blizzard_BarberShopUI.toc"]="## LoadOnDemand: 1\nStartup.lua [Bootstrap]\n",
        [path.."Startup.lua"]="function BarberShopFrame_LoadUI() end",
    })
    T.same(U.index(dir.."/Interface/AddOns","forever",true).files,{"Blizzard_BarbershopUI/Startup.lua"})
end)

test("bootstrap scope: Forever inspect, barber, click binding and choice guards",function()
    local source=H.uiSourceDir("forever")
    if not source then return end
    local scope
    local st=uisClient("forever",source,nil,function(_,env)
        if rawget(env,"ShowBarberShopFrame") then scope=env end
    end)
    for _,fn in ipairs({"InspectFrame_LoadUI","InspectUnit","BarberShopFrame_LoadUI","ShowBarberShopFrame",
        "HideBarberShopFrame","PlayerChoice_LoadUI","PlayerChoiceFrame_TryShow","PlayerChoiceToggle_TryShow",
        "ShowPendingPlayerChoiceResponseUI","ClickBindingFrame_LoadUI","ToggleClickBindingFrame","InClickBindingMode",
        "NarrationManagerMixin.Init","NarrationSourceMouseMixin.OnSystemStatus"}) do
        T.eq(st.installedFrom[fn],"blizzard-ui",fn)
    end
    local loaded,requested,inspected,shown,choices=false,nil,nil,nil,0
    H.stub(_G,"LoadAddOnWithErrorHandling",function(name) requested=name return loaded end)
    H.stub(_G,"InspectFrame_Show",function(unit) inspected=unit end)
    H.stub(_G,"BarberShopFrame",{})
    H.stub(scope,"ShowUIPanel",function(frame) shown=frame end)
    H.stub(_G,"PlayerChoiceFrame",{TryShow=function() choices=choices+1 end})
    InspectUnit("target")
    T.eq(requested,"Blizzard_InspectUI")
    T.eq(inspected,nil)
    ShowBarberShopFrame()
    T.eq(requested,"Blizzard_BarbershopUI")
    T.eq(shown,nil)
    PlayerChoiceFrame_TryShow()
    T.eq(requested,"Blizzard_PlayerChoice")
    T.eq(choices,0)
    ClickBindingFrame_LoadUI()
    T.eq(requested,"Blizzard_ClickBindingUI")
    loaded=true
    InspectUnit("target")
    T.eq(inspected,"target")
    ShowBarberShopFrame()
    T.eq(shown,BarberShopFrame)
    PlayerChoiceFrame_TryShow()
    T.eq(choices,1)
end)

test("bootstrap scope: Forever forwards load requests and skips unavailable panels",function()
    local source=H.uiSourceDir("forever")
    if not source then return end
    local st=uisClient("forever",source)
    T.eq(MacroFrame_LoadUI(),false)
    T.eq(C_AddOns.IsAddOnLoaded("Blizzard_MacroUI"),false)
    local requested,loaded,shown
    H.stub(_G,"LoadAddOnWithErrorHandling",function(name) requested=name return loaded end)
    for fn,addon in pairs({
        AuctionHouseFrame_LoadUI="AuctionHouseUI",ClassTrainerFrame_LoadUI="TrainerUI",GenericTraitUI_LoadUI="GenericTraitUI",
        RaidFrame_LoadUI="RaidUI",CombatText_LoadUI="CombatText",MovePad_LoadUI="MovePad",
        EventTrace_LoadUI="EventTrace",HybridMinimap_LoadUI="HybridMinimap",Commentator_LoadUI="Commentator",
        MacroFrame_LoadUI="MacroUI",BattlefieldMap_LoadUI="BattlefieldMap",GMChatFrame_LoadUI="GMChatUI",
        BehavioralMessaging_LoadUI="BehavioralMessaging",WowSurvey_LoadUI="WowSurveyUI",
    }) do
        T.eq(st.installedFrom[fn],"blizzard-ui",fn)
        loaded=false
        T.eq(_G[fn](),false)
        T.eq(requested,"Blizzard_"..addon)
        loaded=true
        T.eq(_G[fn](),true)
    end
    T.eq(st.installedFrom.ShowAuctionHouseFrame,"blizzard-ui")
    T.eq(st.installedFrom.HideAuctionHouseFrame,"blizzard-ui")
    T.eq(C_AddOns.IsAddOnLoaded("Blizzard_AuctionHouseUI"),false)
    local frame=CreateFrame("Frame","AuctionHouseFrame")
    frame:Hide()
    H.stub(_G,"ShowUIPanel",function(panel) panel:Show() end)
    H.stub(_G,"HideUIPanel",function(panel) panel:Hide() end)
    H.stub(C_AddOns,"IsAddOnLoaded",function(name) return name=="Blizzard_AuctionHouseUI" and loaded end)
    loaded=false
    ShowAuctionHouseFrame()
    T.eq(frame:IsShown(),false)
    loaded=true
    ShowAuctionHouseFrame()
    T.ok(frame:IsShown())
    HideAuctionHouseFrame()
    T.eq(frame:IsShown(),false)
    local trainer=CreateFrame("Frame","ClassTrainerFrame")
    trainer:Hide()
    local manager=Mixin(CreateFrame("Frame"),PlayerInteractionFrameManagerMixin)
    manager:ShowFrame(Enum.PlayerInteractionType.Trainer)
    T.ok(trainer:IsShown())
    manager:HideFrame(Enum.PlayerInteractionType.Trainer)
    T.eq(trainer:IsShown(),false)
    H.stub(_G,"MacroFrame_Show",function() shown=true end)
    loaded=false
    ShowMacroFrame()
    T.eq(shown,nil)
    loaded=true
    ShowMacroFrame()
    T.ok(shown)
    local toggled
    H.stub(_G,"BattlefieldMapFrame",{Toggle=function() toggled=true end})
    ToggleBattlefieldMap()
    T.ok(toggled)
end)

test("bootstrap scope: Forever achievement inspection loads its addon before dispatch", function()
    local source = H.uiSourceDir("forever")
    if not source then return end
    local st = uisClient("forever", source)
    T.eq(st.installedFrom.InspectAchievements, "blizzard-ui")
    T.eq(st.installedFrom.ShowAchievementFrameForAchievement, "blizzard-ui")
    local loaded, inspected
    H.stub(_G, "LoadAddOnWithErrorHandling", function(name)
        T.eq(name, "Blizzard_AchievementUI")
        return loaded
    end)
    H.stub(_G, "AchievementFrame_DisplayComparison", function(unit) inspected = unit end)
    InspectAchievements("target")
    ShowAchievementFrameForAchievement(100, true)
    T.eq(inspected, nil)
    loaded = true
    InspectAchievements("target")
    T.eq(inspected, "target")
    local frame, calls = CreateFrame("Frame"), {}
    frame:Hide()
    H.stub(_G, "AchievementFrame", frame)
    H.stub(C_AchievementInfo, "IsGuildAchievement", function(id) return id == 100 end)
    H.stub(_G, "AchievementFrame_ToggleAchievementFrame", function(stats, guild)
        calls[#calls+1] = {"toggle", stats, guild}
        frame:Show()
    end)
    H.stub(_G, "AchievementFrame_SelectAchievement", function(id) calls[#calls+1] = {"select", id} end)
    ShowAchievementFrameForAchievement(100, false)
    ShowAchievementFrameForAchievement(200, false)
    T.same(calls, {{"toggle", false, true}, {"select", 100}, {"select", 200}})
end)

test("bootstrap scope: Forever profession entry points open the selected skill and customer panel", function()
    local source = H.uiSourceDir("forever")
    if not source then return end
    local st = uisClient("forever", source)
    for _, name in ipairs({"OpenProfessionUIToSkillLine", "ShowProfessionEquipmentHelpTip",
        "ProfessionsCustomerOrders_LoadUI", "ShowProfessionsCustomerOrdersFrame", "HideProfessionsCustomerOrdersFrame"}) do
        T.eq(st.installedFrom[name], "blizzard-ui", name)
    end
    local loaded, skill, tab, visible, help
    local page, orders = {}, {}
    H.stub(_G, "ProfessionsFrame", {
        CraftingPage = page, recipesTabID = 2, SetTab = function(_, id) tab = id end,
    })
    H.stub(_G, "ProfessionsCustomerOrdersFrame", orders)
    H.stub(_G, "LoadAddOnWithErrorHandling", function(name)
        T.ok(name == "Blizzard_Professions" or name == "Blizzard_ProfessionsCustomerOrders")
        return loaded
    end)
    H.stub(C_AddOns, "IsAddOnLoaded", function(name) return name == "Blizzard_ProfessionsCustomerOrders" and loaded end)
    H.stub(C_TradeSkillUI, "GetBaseProfessionInfo", function() return skill and {professionID = skill} end)
    local opened = {}
    H.stub(C_TradeSkillUI, "OpenTradeSkill", function(id) opened[#opened+1] = id; skill = id end)
    H.stub(_G, "ShowUIPanel", function(panel) visible = panel end)
    H.stub(_G, "HideUIPanel", function(panel) T.eq(visible, panel); visible = nil end)
    H.stub(HelpTip, "Show", function(_, owner, info, relative)
        T.eq(owner, page)
        T.eq(relative, page)
        help = info
    end)
    loaded = false
    ShowProfessionsCustomerOrdersFrame()
    HideProfessionsCustomerOrdersFrame()
    OpenProfessionUIToSkillLine(171)
    T.eq(visible, nil)
    T.same(opened, {})
    loaded = true
    ShowProfessionsCustomerOrdersFrame()
    T.eq(visible, orders)
    HideProfessionsCustomerOrdersFrame()
    T.eq(visible, nil)
    OpenProfessionUIToSkillLine(171)
    ShowProfessionEquipmentHelpTip(171)
    T.same(opened, {171})
    T.eq(tab, 2)
    T.eq(visible, ProfessionsFrame)
    T.eq(help.targetPoint, HelpTip.Point.LeftEdgeTop)
end)

test("bootstrap scope: Forever event routes delegate to loaded progression panels", function()
    local source = H.uiSourceDir("forever")
    if not source then return end
    local st = uisClient("forever", source)
    st.onUIFailure = function(path) error("source call failed: " .. path, 0) end
    local loaders = {
        ArtifactFrame_LoadUI = "Blizzard_ArtifactUI",
        AnimaDiversionFrame_LoadUI = "Blizzard_AnimaDiversionUI",
        CovenantPreviewFrame_LoadUI = "Blizzard_CovenantPreviewUI",
        OrderHall_LoadUI = "Blizzard_OrderHallUI",
        RuneforgeFrame_LoadUI = "Blizzard_RuneforgeUI",
    }
    local allowed, requested, calls
    H.stub(_G, "LoadAddOnWithErrorHandling", function(name)
        requested = name
        return allowed, "FIXTURE_REASON"
    end)
    allowed = false
    for api, addon in pairs(loaders) do
        T.eq(st.installedFrom[api], "blizzard-ui", api)
        T.same({_G[api]()}, {false, "FIXTURE_REASON"})
        T.eq(requested, addon)
    end
    local function record(name) return function(_, ...) calls[#calls + 1] = {name, ...} end end
    for _, panel in ipairs({"ArtifactFrame", "ArtifactRelicForgeFrame", "AnimaDiversionFrame", "CovenantPreviewFrame",
        "OrderHallTalentFrame", "RuneforgeFrame"}) do
        T.eq(_G[panel], nil, panel)
        H.stub(_G, panel, { name = panel })
    end
    H.stub(_G, "ShowUIPanel", function(panel) calls[#calls + 1] = {"show", panel.name} end)
    H.stub(ArtifactFrame, "OnTraitsRefunded", record("refund"))
    H.stub(AnimaDiversionFrame, "TryShow", record("anima"))
    H.stub(CovenantPreviewFrame, "TryShow", record("preview"))
    H.stub(OrderHallTalentFrame, "SetGarrisonType", record("talent"))
    H.stub(_G, "OrderHallTalentFrame_ToggleFrame", record("toggle talent"))
    H.stub(_G, "RuneforgeUtil", { RuneforgeState = { Upgrade = 2, Craft = 1 } })
    H.stub(RuneforgeFrame, "SetRuneforgeState", record("runeforge"))
    local function dispatch()
        GameEvent.HandleArtifactUpdate()
        GameEvent.HandleArtifactRelicForgeUpdate()
        GameEvent.HandleArtifactEndgameRefund(nil, "ARTIFACT_ENDGAME_REFUND", 3, 2)
        GameEvent.HandleAnimaDiversionOpen(nil, "ANIMA_DIVERSION_OPEN", 8)
        GameEvent.HandleCovenantPreviewOpen(nil, "COVENANT_PREVIEW_OPEN", 9)
        GameEvent.HandleGarrisonTalentNpcOpened(nil, "GARRISON_TALENT_NPC_OPENED", 4, 13)
        ToggleOrderHallTalentUI()
        GameEvent.HandleRuneforgeLegendaryCraftingOpened(nil, "RUNEFORGE_LEGENDARY_CRAFTING_OPENED", true)
    end
    calls = {}
    dispatch()
    T.same(calls, {})
    allowed = true
    dispatch()
    T.same(calls, {{"show", "ArtifactFrame"}, {"show", "ArtifactRelicForgeFrame"}, {"refund", 3, 2},
        {"anima", 8}, {"preview", 9}, {"talent", 4, 13}, {"toggle talent"}, {"toggle talent"},
        {"runeforge", 2}, {"show", "RuneforgeFrame"}})
end)

test("bootstrap scope: Forever Azerite opens require the matching loaded panel", function()
    local source = H.uiSourceDir("forever")
    if not source then return end
    local st = uisClient("forever", source)
    st.onUIFailure = function(path) error("source call failed: " .. path, 0) end
    for _, api in ipairs({"AzeriteEmpoweredItemUI_LoadUI", "OpenAzeriteEmpoweredItemUIFromItemLocation",
        "OpenAzeriteEmpoweredItemUIFromLink", "AzeriteEssenceUI_LoadUI", "OpenAzeriteEssenceUIFromItemLocation"}) do
        T.eq(st.installedFrom[api], "blizzard-ui", api)
    end
    T.eq(AzeriteEmpoweredItemUI, nil)
    T.eq(AzeriteEssenceUI, nil)
    local allowed, show, shown, calls, requested = false, false, false, {}, {}
    local panel = {
        IsShown = function() return shown end,
        SetToItemAtLocation = function(_, location) calls[#calls + 1] = {"location", location} end,
        SetToItemLink = function(_, ...) calls[#calls + 1] = {"link", ...} end,
    }
    H.stub(_G, "AzeriteEmpoweredItemUI", panel)
    H.stub(_G, "AzeriteEssenceUI", { TryShow = function() calls[#calls + 1] = {"essence"} end })
    H.stub(_G, "ShowUIPanel", function(frame) T.eq(frame, panel); shown = show end)
    H.stub(_G, "LoadAddOnWithErrorHandling", function(name)
        requested[#requested + 1] = name
        return allowed
    end)
    local loc = ItemLocation:CreateFromEquipmentSlot(5)
    local powers = {19}
    local function open()
        OpenAzeriteEmpoweredItemUIFromItemLocation(loc)
        OpenAzeriteEmpoweredItemUIFromLink("item:123", 1, powers)
        OpenAzeriteEssenceUIFromItemLocation(loc)
    end
    open()
    T.same(calls, {})
    T.same(requested, {"Blizzard_AzeriteUI", "Blizzard_AzeriteUI", "Blizzard_AzeriteEssenceUI"})
    allowed = true
    open()
    T.same(calls, {{"essence"}})
    show = true
    open()
    T.same(calls, {{"essence"}, {"location", loc}, {"link", "item:123", 1, powers}, {"essence"}})
end)

test("bootstrap scope: Forever kiosk forwards entry only after a successful load", function()
    local source = H.uiSourceDir("forever")
    if not source then return end
    local st = uisClient("forever", source)
    T.eq(st.installedFrom.Kiosk_LoadUI, "blizzard-ui")
    T.eq(st.installedFrom.Kiosk_HandlePlayerEnteringWorld, "blizzard-ui")
    local loaded, entry = false, nil
    H.stub(_G, "LoadAddOnWithErrorHandling", function(name)
        T.eq(name, "Blizzard_Kiosk")
        return loaded
    end)
    H.stub(_G, "KioskFrame", { HandlePlayerEnteringWorld = function(_, initial, reload)
        entry = { initial, reload }
    end })
    Kiosk_HandlePlayerEnteringWorld(true, false)
    T.eq(entry, nil)
    loaded = true
    Kiosk_HandlePlayerEnteringWorld(false, true)
    T.same(entry, { false, true })
end)

test("bootstrap scope: Forever progression interactions use their stock addon loaders", function()
    local source = H.uiSourceDir("forever")
    if not source then return end
    local st = uisClient("forever", source)
    st.onUIFailure = function(path) error("source call failed: " .. path, 0) end
    local panels = {
        {"AzeriteRespecFrame_LoadUI", "AzeriteRespec", "AzeriteRespecFrame", "Blizzard_AzeriteRespecUI"},
        {"ContributionCollectionFrame_LoadUI", "ContributionCollector", "ContributionCollectionFrame", "Blizzard_Contribution"},
        {"ObliterumForgeFrame_LoadUI", "ObliterumForge", "ObliterumForgeFrame", "Blizzard_ObliterumUI"},
        {"ScrappingMachineFrame_LoadUI", "ScrappingMachine", "ScrappingMachineFrame", "Blizzard_ScrappingMachineUI"},
        {"CovenantRenown_LoadUI", "Renown", "CovenantRenownFrame", "Blizzard_CovenantRenown"},
        {"CovenantSanctum_LoadUI", "CovenantSanctum", "CovenantSanctumFrame", "Blizzard_CovenantSanctum", "InteractionStarted"},
        {"SoulbindViewer_LoadUI", "Soulbind", "SoulbindViewer", "Blizzard_Soulbinds", "Open"},
    }
    local requested, shown, name, panel
    H.stub(_G, "LoadAddOnWithErrorHandling", function(addon)
        requested = addon
        if not panel then return false, "DISABLED" end
        _G[name] = panel
        return true
    end)
    H.stub(_G, "ShowUIPanel", function(frame) if frame then frame:Show() end end)
    local manager = Mixin(CreateFrame("Frame"), PlayerInteractionFrameManagerMixin)
    for _, spec in ipairs(panels) do
        local api, interaction, panelName, addon, showMethod = unpack(spec)
        T.eq(st.installedFrom[api], "blizzard-ui", api)
        T.eq(_G[panelName], nil, panelName)
        name, panel = panelName, nil
        H.stub(_G, name, nil)
        T.same({_G[api]()}, {false, "DISABLED"}, api)
        T.eq(requested, addon)
        panel = CreateFrame("Frame")
        panel:Hide()
        if showMethod then panel[showMethod] = function(self) shown = self end end
        requested, shown = nil, nil
        manager:ShowFrame(Enum.PlayerInteractionType[interaction])
        T.eq(requested, addon, interaction)
        if showMethod then T.eq(shown, panel, interaction)
        else T.eq(panel:IsShown(), true, interaction) end
    end
    T.eq(st.installedFrom.ToggleCovenantRenown, "blizzard-ui")
    local renown = CovenantRenownFrame
    panel = nil
    ToggleCovenantRenown()
    T.eq(renown:IsShown(), true)
    name, panel = "CovenantRenownFrame", renown
    ToggleCovenantRenown()
    T.eq(renown:IsShown(), false)
end)

test("bootstrap scope: Forever item upgrade delegates to its loaded addon", function()
    local source = H.uiSourceDir("forever")
    if not source then return end
    local st = uisClient("forever", source)
    st.onUIFailure = function(path) error("source call failed: " .. path, 0) end
    for _, name in ipairs({"ItemUpgrade_LoadUI", "ShowItemUpgradeFrame", "HideItemUpgradeFrame"}) do
        T.eq(st.installedFrom[name], "blizzard-ui", name)
    end
    local loaded, calls = false, {}
    T.finally(H.stub(_G, "LoadAddOnWithErrorHandling", function(addon)
        T.eq(addon, "Blizzard_ItemUpgradeUI")
        if not loaded then return false, "DISABLED" end
        return true
    end))
    T.finally(H.stub(C_AddOns, "IsAddOnLoaded", function(addon)
        T.eq(addon, "Blizzard_ItemUpgradeUI")
        return loaded
    end))
    T.finally(H.stub(_G, "ItemUpgradeFrame_Show", function() calls[#calls + 1] = "show" end))
    T.finally(H.stub(_G, "ItemUpgradeFrame_Hide", function() calls[#calls + 1] = "hide" end))
    T.same({ItemUpgrade_LoadUI()}, {false, "DISABLED"})
    ShowItemUpgradeFrame()
    HideItemUpgradeFrame()
    T.same(calls, {})
    loaded = true
    local manager = Mixin(CreateFrame("Frame"), PlayerInteractionFrameManagerMixin)
    manager:ShowFrame(Enum.PlayerInteractionType.ItemUpgrade)
    HideItemUpgradeFrame()
    T.same(calls, {"show", "hide"})
end)

test("bootstrap scope: Forever tutorial initialization uses the loaded NPE addon", function()
    local source = H.uiSourceDir("forever")
    if not source then return end
    local st = uisClient("forever", source)
    T.eq(st.installedFrom.NPE_InitializeIfLoaded, "blizzard-ui")
    local loaded, initialized = false, 0
    H.stub(C_AddOns, "IsAddOnLoaded", function(name)
        T.eq(name, "Blizzard_NewPlayerExperience")
        return loaded
    end)
    T.eq(NPE_InitializeIfLoaded(), false)
    H.stub(_G, "NewPlayerExperience", {Initialize = function() initialized = initialized + 1 end})
    loaded = true
    T.eq(NPE_InitializeIfLoaded(), true)
    T.eq(initialized, 1)
end)

test("bootstrap scope: Forever status tray offsets default buffs by tallest visible loaded frame",function()
    local source=H.uiSourceDir("forever")
    if not source then return end
    local st=uisClient("forever",source)
    T.eq(st.installedFrom["StatusTrayManager.UpdateLayout"],"blizzard-ui")
    local function status(name,height)
        local frame=CreateFrame("Frame",nil,UIParent)
        frame:SetHeight(height)
        H.stub(_G,name,frame)
        return frame
    end
    local gm=status("GMChatStatusFrame",12)
    local ticket=status("TicketStatusFrame",22)
    local survey=status("WowSurveyStatusFrame",32)
    status("BehavioralMessagingTray",50)
    local buffs=status("BuffFrame",20)
    H.stub(C_AddOns,"IsAddOnLoaded",function(name) return name=="Blizzard_GMChatUI" or name=="Blizzard_WowSurveyUI" end)
    buffs.IsInDefaultPosition=function() return true end
    H.stub(_G,"EditModeManagerFrame",{GetDefaultAnchor=function() return {
        point="TOPRIGHT",relativeTo=UIParent,relativePoint="TOPRIGHT",offsetX=-10,offsetY=-5} end})
    StatusTrayManager.UpdateTrayAndBuffFrameLayout()
    T.eq(select(2,ticket:GetPoint()),gm)
    T.eq(select(2,survey:GetPoint()),ticket)
    T.eq(select(5,buffs:GetPoint()),-37)
    survey:Hide()
    StatusTrayManager.UpdateTrayAndBuffFrameLayout()
    T.eq(select(5,buffs:GetPoint()),-27)
    buffs.IsInDefaultPosition=function() return false end
    ticket:Hide()
    StatusTrayManager.UpdateTrayAndBuffFrameLayout()
    T.eq(select(5,buffs:GetPoint()),-27)
end)

test("AnimatedShine: Forever stock ticker moves active shines and stops removed shines", function()
    local source = H.uiSourceDir("forever")
    if not source then return end
    local st = uisClient("forever", source, { start = 1, precise = true, frameStep = H.FRAME_STEP })
    for _, method in ipairs({ "Start", "Stop", "Update" }) do
        T.eq(st.installedFrom["AnimatedShineMixin." .. method], "blizzard-ui")
    end

    local shine = CreateFrame("Frame", nil, UIParent, "AnimatedShineTemplate")
    local second = CreateFrame("Frame", nil, UIParent, "AnimatedShineTemplate")
    for i = 1, 4 do T.eq(shine["Shine" .. i]:IsShown(), false) end
    shine:Start(.25, .5, .75)
    for i = 1, 4 do
        local texture = shine["Shine" .. i]
        T.ok(texture:IsShown())
        T.same({ texture:GetVertexColor() }, { 64/255, 128/255, 191/255, 1 })
    end

    st.advance(1.25)
    T.eq(shine.timer, 1.25)
    local point, relative, anchor, x, y = shine.Shine1:GetPoint()
    T.eq(point, "CENTER")
    T.eq(relative, shine)
    T.eq(anchor, "TOPLEFT")
    T.eq(x, 18.5)
    T.eq(y, 0)

    shine:Start()
    second:Start()
    st.advance(2.5)
    T.eq(shine.timer, 3.75)
    point, relative, anchor, x, y = shine.Shine1:GetPoint()
    T.eq(anchor, "TOPRIGHT")
    T.eq(x, 0)
    T.eq(y, -18.5)
    shine:Stop()
    for i = 1, 4 do T.eq(shine["Shine" .. i]:IsShown(), false) end
    st.advance(1.25)
    T.eq(shine.timer, 3.75)
    T.eq(second.timer, 3.75)
end)

for _, client in ipairs({ "era", "forever" }) do
    test("macro feedback: " .. client .. " overrides and clears the selected spell or item", function()
        local st = uisClient(client, H.uiSourceDir(client))
        local body = "/cast Default Spell"
        st.character.set({
            macros = { { name = "Account", body = body }, { name = "Character", character = true, item = "Red" } },
            spellbook = { tabs = { { spells = { { id = 71, name = "Default Spell" }, { id = 72, name = "Other Spell" } } } } },
            bags = { [0] = { slots = { { id = 951, name = "Red", link = "item:951" } } } },
        })
        T.eq(GetMacroSpell(1), 71)
        SetMacroSpell("Account", "Other Spell", "player")
        T.eq(GetMacroSpell(1), 72)
        SetMacroItem(1, "item:951")
        T.same({ GetMacroItem("Account") }, { "Red", "item:951" })
        T.eq(GetMacroSpell("Account"), nil)
        SetMacroSpell(1, "")
        T.eq(GetMacroSpell(1), 71)
        T.eq(GetMacroItem(1), nil)
        T.eq(GetMacroBody(1), body)

        SetMacroSpell(121, 72)
        SetMacroItem("Missing", "item:951")
        T.eq(GetMacroSpell("Character"), 72)
        T.eq(GetMacroItem(121), nil)
        SetMacroItem("Character", nil)
        T.same({ GetMacroItem(121) }, { "Red", "item:951" })
        T.eq(GetMacroSpell(121), nil)
    end)

    test("toy and action requests: " .. client .. " records usable toys and occupied slots", function()
        local st = uisClient(client, H.uiSourceDir(client))
        st.character.set({
            player = { toys = { [102] = true, [103] = true, [104] = true } },
            actionbars = { [1] = { type = "macro", id = 5 } },
        })
        st.capi.set({ toyBox = {
            [101] = { name = "Ball" },
            [102] = { name = "Ball" },
            [103] = { name = "Blocked Toy", usable = false },
            [104] = { name = "Ball" },
        } })
        UseToy(104)
        UseToyByName("Ball")
        UseToy(101)
        UseToy(103)
        UseToyByName("Blocked Toy")
        UseToyByName("Missing Toy")
        UseAction(1, "focus", "RightButton", false)
        UseAction(1)
        UseAction(2, "player", "LeftButton", true)
        T.same(st.capi.get().used, {
            { kind = "toy", id = 104 },
            { kind = "toy", id = 102, name = "Ball" },
            { kind = "action", slot = 1, unit = "focus", button = "RightButton", isKeyPress = false },
            { kind = "action", slot = 1 },
        })
    end)
end

for _,client in ipairs({"era","forever"}) do
    test("raid difficulty: "..client.." menu uses engine legacy size and toggle rules",function()
        local source=H.uiSourceDir(client)
        local st=uisClient(client,source)
        st.onUIFailure=function(path) error(path) end
        if source then T.eq(st.installedFrom.NormalizeLegacyDifficultyID,"blizzard-ui") end
        T.eq(NormalizeLegacyDifficultyID(5),3)
        T.eq(NormalizeLegacyDifficultyID(6),4)
        T.eq(NormalizeLegacyDifficultyID(15),15)
        T.eq(CheckToggleDifficulty(5,3),true)
        T.eq(CheckToggleDifficulty(5,4),false)
        SetLegacyRaidDifficultyID(6)
        T.eq(UnitPopupLegacyRaidDifficulty1ButtonMixin:IsChecked(),false)
        T.eq(UnitPopupLegacyRaidDifficulty2ButtonMixin:IsChecked(),true)
        if source then
            SetRaidDifficultyID(15)
            SetRaidDifficulties(false,3)
            T.eq(GetLegacyRaidDifficultyID(),5)
            SetRaidDifficulties(false,4)
            T.eq(GetLegacyRaidDifficultyID(),6)
        end
    end)
end

test("source assignments span lines and exclude comparisons",function()
    local names={}
    dofile("tests/fake_uisource.lua").scan("Tabs =\n {}\nTabs.More =\n {}\nOther.Key =\n {}\nSkip == true\nlocal Private =\n {}", "ui.lua",names)
    T.same(names,{Tabs={"ui.lua"},Other={"ui.lua"}})
end)

for _,client in ipairs({"era","forever"}) do
    test("vehicle seats: "..client.." indicator positions validate before replacing the player",function()
        local st=uisClient(client,H.uiSourceDir(client))
        local function seed(pos)
            st.character.set({player={vehicle=true,seats={{}},vehicleIndicator={id=5,texture=246,positions={pos}}}})
        end
        seed({seat=1,x=.5,y=.75})
        T.raises(function() st.character.set({player={vehicle=true,seats={false}}}) end,"player.seats")
        T.raises(function() seed({seat=2,x=0,y=0}) end,"vehicleIndicator")
        T.raises(function() seed({seat=1,x=math.huge,y=0}) end,"vehicleIndicator")
        T.same({GetVehicleUIIndicator(5)},{246,1})
        T.same({GetVehicleUIIndicatorSeat(5,1)},{1,.5,.75})
        T.eq(select("#",GetVehicleUIIndicatorSeat(5,2)),0)
        T.eq(select("#",GetVehicleUIIndicator(99)),0)
    end)
end
if H.uiSourceDir("forever") then
    test("vehicle seats: stock indicator uses virtual seat IDs and refreshes player icons",function()
        local st=uisClient("forever",H.uiSourceDir("forever"))
        st.onUIFailure=function(path) error(path) end
        st.character.set({player={vehicle=true,seats={
            {occupantName=UnitName("player"),controlType="None",canSwitchSeats=true},
            {controlType="Root",canSwitchSeats=true}},
            vehicleIndicator={id=8,texture=123,positions={{seat=2,x=.25,y=.5},{seat=1,x=.5,y=.25}}}}})
        local frame=Mixin(CreateFrame("Frame",nil,UIParent),VehicleSeatIndicatorMixin)
        frame.BackgroundTexture=frame:CreateTexture()
        frame:OnEvent("PLAYER_GAINS_VEHICLE_DATA","player",8)
        local button=frame.buttons[1]
        T.eq(button.virtualID,2)
        T.same({select(4,button:GetPoint())},{32,-64})
        T.ok(frame.buttons[2].PlayerIcon:IsShown())
        button:OnClick("LeftButton")
        frame:OnEvent("VEHICLE_PASSENGERS_CHANGED")
        T.ok(button.PlayerIcon:IsShown())
        T.eq(frame.buttons[2].PlayerIcon:IsShown(),false)
        T.ok(UnitInVehicleControlSeat("player"))
        T.ok(UnitControllingVehicle("player"))
        frame:OnEvent("PLAYER_LOSES_VEHICLE_DATA","player")
        T.eq(frame:IsShown(),false)
    end)
    test("paper doll sidebars preserve existing providers and require source identity",function()
        local function custom() return "custom" end
        local st=uisClient("forever",H.uiSourceDir("forever"),nil,function(_,env)
            local rows=rawget(env,"PAPERDOLL_SIDEBARS")
            if rows then
                PAPERDOLL_SIDEBARS[2].disabledTooltip=custom
                rows[4]={IsActive=rows[4].IsActive}
            end
        end)
        T.eq(PAPERDOLL_SIDEBARS[2].disabledTooltip,custom)
        T.eq(st.installedFrom["PAPERDOLL_SIDEBARS.#2.disabledTooltip"],nil)
        T.eq(st.installedFrom["PAPERDOLL_SIDEBARS.#4.IsActive"],nil)
        T.eq(st.installedFrom["PAPERDOLL_SIDEBARS.#1.IsActive"],"blizzard-ui")
    end)

    test("paper doll sidebars share stock callbacks and follow character state",function()
        local st=uisClient("forever",H.uiSourceDir("forever"))
        st.onUIFailure=function(path) error(path) end
        local tabs=PAPERDOLL_SIDEBARS
        for i,key in ipairs({"STATS","EQUIPMENTMANAGER","TITLES","PET"}) do
            local name="PAPERDOLL_SIDEBARTAB_"..key
            T.eq(st.installedFrom[name..".IsActive"],"blizzard-ui")
            T.eq(tabs[i],_G[name])
            for method,fn in pairs(tabs[i]) do
                if type(fn)=="function" then
                    T.eq(st.installedFrom["PAPERDOLL_SIDEBARS.#"..i.."."..method],"blizzard-ui")
                end
            end
        end
        T.ok(tabs[1].IsActive())
        H.stub(C_LFGInfo,"CanPlayerUseLFD",function() return false,"Locked" end)
        H.stub(C_EquipmentSet,"GetNumEquipmentSets",function() return 0 end)
        T.eq(tabs[2].IsActive(),false)
        T.eq(tabs[2].disabledTooltip(),"Locked")
        H.stub(C_EquipmentSet,"GetNumEquipmentSets",function() return 1 end)
        T.ok(tabs[2].IsActive())
        H.stub(_G,"GetNumTitles",function() return 0 end)
        T.eq(tabs[3].IsActive(),false)
        T.eq(tabs[4].IsActive(),false)
        st.character.set({pet={name="Fox"}})
        T.ok(tabs[4].IsActive())
        local tab=CreateFrame("Button")
        tab:SetID(4)
        tab.Icon=tab:CreateTexture()
        tabs[4].OnLoad(tab)
        T.ok(tab:IsEventRegistered("UNIT_PET"))
        T.same({tab.Icon:GetSize()},{29,31})
        local calls=0
        H.stub(_G,"SetPortraitTexture",function(icon,unit)
            T.eq(icon,tab.Icon)
            T.eq(unit,"pet")
            calls=calls+1
        end)
        tabs[4].OnEvent(tab,"UNIT_PORTRAIT_UPDATE","player")
        T.eq(calls,0)
        tabs[4].OnEvent(tab,"UNIT_PORTRAIT_UPDATE","pet")
        T.eq(calls,1)
    end)

    test("tutorial effects reuse quest glow and retarget drag cues",function()
        local st=uisClient("forever",H.uiSourceDir("forever"),{start=1})
        st.onUIFailure=function(path) error(path) end
        T.eq(st.installedFrom["TutorialQuestBangGlow.Show"],"blizzard-ui")
        T.eq(st.installedFrom["TutorialDragButton.Show"],"blizzard-ui")
        local button=CreateFrame("Button",nil,UIParent)
        button.Icon=button:CreateTexture()
        local glow=TutorialQuestBangGlow
        glow:Show(button)
        local active=glow:GetExisting(button)
        T.ok(active.GlowAnim:IsPlaying())
        glow:Show(button)
        T.eq(glow:GetExisting(button),active)
        glow:Hide(button)
        T.eq(glow:GetExisting(button),nil)
        T.eq(active.GlowAnim:IsPlaying(),false)
        local target=CreateFrame("Button",nil,UIParent)
        function button:GetCenter() return 10,20 end
        function target:GetCenter() return 80,90 end
        button.icon=button.Icon
        button.icon:SetTexture(12345)
        local drag=TutorialDragButton
        T.eq(TutorialDragOriginFrame:IsShown(),false)
        T.eq(TutorialDragTargetFrame:IsShown(),false)
        T.eq(TutorialDragAnimationFrame:IsShown(),false)
        T.same({TutorialDragAnimationFrame:GetSize()},{76,76})
        T.eq(TutorialDragAnimationFrame.Anim:GetLooping(),"REPEAT")
        T.eq(TutorialDragAnimationFrame.Anim:GetDuration(),3)
        drag:Show(button,target)
        T.eq(TutorialDragAnimationFrame.Icon:GetTexture(),12345)
        T.ok(TutorialDragAnimationFrame.Anim:IsPlaying())
        T.eq(drag.tx,80*target:GetEffectiveScale())
        function target:GetCenter() return 120,90 end
        drag:OnUpdate()
        T.eq(drag.tx,120*target:GetEffectiveScale())
        local dx,dy=TutorialDragAnimationFrame.Anim.Move:GetOffset()
        T.eq(dx,(drag.tx-drag.ox)/TutorialDragAnimationFrame:GetEffectiveScale())
        T.eq(dy,(drag.ty-drag.oy)/TutorialDragAnimationFrame:GetEffectiveScale())
        drag:Hide()
        T.eq(TutorialDragAnimationFrame:IsShown(),false)
        T.eq(TutorialDragTargetFrame:IsShown(),false)
        T.eq(TutorialDragOriginFrame:IsShown(),false)
    end)

    test("tutorial pointer tracks visibility, cancels delayed arrows and reuses frames",function()
        local st=uisClient("forever",H.uiSourceDir("forever"),{start=1})
        st.onUIFailure=function(path) error(path) end
        T.eq(st.installedFrom["TutorialPointerFrame.Show"],"blizzard-ui")
        local anchor=CreateFrame("Frame",nil,UIParent)
        anchor:SetPoint("CENTER")
        local pointer=TutorialPointerFrame
        local id=pointer:Show("First","UP",anchor)
        local frame=pointer.InUseFrames[id]
        T.eq(frame.Content.Text:GetText(),"First")
        T.eq(frame.Arrow_UP1:IsShown(),true)
        T.eq(frame.Arrow_UP2:IsShown(),false)
        anchor:Hide()
        T.eq(frame:IsShown(),false)
        anchor:Show()
        T.eq(frame:IsShown(),true)
        pointer:Hide(id)
        T.eq(anchor.currentNPEPointer,nil)
        local nextID=pointer:Show("Second","LEFT",anchor)
        T.eq(pointer.InUseFrames[nextID],frame)
        T.eq(frame.Content.Text:GetText(),"Second")
        st.advance(.5)
        T.eq(frame.Arrow_UP2:IsShown(),false)
        T.eq(frame.Arrow_LEFT2:IsShown(),true)
        pointer:Hide(nextID)
        T.eq(frame.Arrow_LEFT2:IsShown(),false)
        T.eq(#pointer.FramePool,1)
    end)

    test("cooldown options inherit stock settings checks and keep distinct anchors",function()
        local st=uisClient("forever",H.uiSourceDir("forever"))
        st.onUIFailure=function(path) error(path) end
        for name,anchor in pairs({CooldownViewerSettingsTabWithNewOptionMixin="TOPRIGHT",
                CooldownViewerSettingsCategoryNewOptionMixin="LEFT"}) do
            for method in ("CheckNewTagID GetNewOptionDisplay GetNewTagID HideNewOptionDisplay MarkSeen NDCM_OnHide NDCM_OnShow SetNewTagID"):gmatch("%S+") do
                T.eq(st.installedFrom[name.."."..method],"blizzard-ui")
            end
            local option=CreateFromMixins(_G[name])
            option:SetNewTagID("test")
            T.eq(option:GetNewTagID(),"test")
            local badge=CreateFrame("Frame")
            option.NewOptionsFrame=badge
            local title=badge:CreateFontString()
            function option:GetTitleRegion() return title end
            option:SetNewOptionAnchor()
            T.eq(badge:GetPoint(),anchor)
            option:SetNewTagID(nil)
            T.eq(badge:IsShown(),false)
        end
    end)

    test("totem lifetime: stock cooldown tick and dismissal use active slot",function()
        local st=uisClient("forever",H.uiSourceDir("forever"),{start=1})
        st.onUIFailure=function(path) error(path) end
        T.eq(st.installedFrom["TotemButtonMixin.OnUpdate"],"blizzard-ui")
        st.character.set({player={totems={{name="Ward",start=1,duration=8,modRate=2,cannotDismiss=true}}}})
        local button=CreateFrame("Button")
        button.slot=1
        button.Duration=button:CreateFontString(nil, nil, "GameFontNormal")
        SetCVar("buffDurations","1")
        st.advance(1.25)
        TotemButtonMixin.OnUpdate(button,0)
        T.eq(button.Duration:GetText(),string.format(SecondsToTimeAbbrev(7)))
        TotemButtonMixin.OnClick(button,"RightButton")
        T.ok(GetTotemInfo(1))
        st.advance(6.75)
        T.eq(GetTotemInfo(1),false)
    end)
end

test("modified click source: load only client declarations and keep overrides local",function()
    local dir="Interface/AddOns/Blizzard_FrameXML/"
    local root=W.tmpTree({
        ["Interface/AddOns/Blizzard_SharedXMLBase/Blizzard_SharedXMLBase.toc"]="",
        [dir.."Bindings_Vanilla.xml"]=[[
            <!-- <ModifiedClick action="IGNORED" default="CTRL"/> -->
            <ModifiedClick action="FIRST" default="ALT"/>
            <ModifiedClick default="SHIFT" action="SECOND"/>
        ]],
        [dir.."Bindings_Camelot.xml"]=[[<ModifiedClick action="ONLY" default="NONE"/>]],
    })
    uisClient("era",root)
    T.eq(GetNumModifiedClickActions(),2)
    T.eq(GetModifiedClickAction(2),"SECOND")
    SetModifiedClick("FIRST","CTRL")
    T.eq(GetModifiedClick("FIRST"),"CTRL")
    uisClient("forever",root)
    T.eq(GetNumModifiedClickActions(),1)
    T.eq(GetModifiedClickAction(1),"ONLY")
    uisClient("era",root)
    T.eq(GetModifiedClick("FIRST"),"ALT")
end)
for _,client in ipairs({"era","forever"}) do
    if H.uiSourceDir(client) then
        test("modified click source: "..client.." packaged catalog matches loaded bindings",function()
            local function catalog(source)
                local st=uisClient(client,source)
                if source then T.ok(st.modifiedClicks,"missing client bindings XML") end
                local rows={}
                for i=1,GetNumModifiedClickActions() do
                    local action=GetModifiedClickAction(i)
                    rows[i]={action,GetModifiedClick(action)}
                end
                return rows
            end
            local packaged=catalog(false)
            T.same(catalog(H.uiSourceDir(client)),packaged)
        end)
    end
end

for _,client in ipairs({"era","forever"}) do
    if H.uiSourceDir(client) then
        test("display scale: "..client.." stock FrameUtil clamps automatic scale independently of UI scale",function()
            local st=uisClient(client,H.uiSourceDir(client))
            st.onUIFailure=function(path) error(path) end
            T.eq(st.installedFrom.ApplyDefaultScale,"blizzard-ui")
            local frame=CreateFrame("Frame")
            st.character.set({screen={width=2048,height=1024,uiScale=.9}})
            ApplyDefaultScale(frame)
            T.eq(frame:GetScale(),.75)
            ApplyDefaultScale(frame,.8)
            T.eq(frame:GetScale(),.8)
            st.character.set({screen={width=1024,height=768}})
            ApplyDefaultScale(frame,nil,.95)
            T.eq(frame:GetScale(),.95)
        end)
    end
end

test("extension declarations: grouped callbacks stop at a new owner or implementation",function()
    local dir="Interface/AddOns/Blizzard_SharedXMLBase/"
    local root=W.tmpTree({
        [dir.."Blizzard_SharedXMLBase.toc"]="Hooks.lua",
        [dir.."Hooks.lua"]=[[
TalentDisplayMixin = {}
TalentButtonSelectMixin = {}
--Override these functions in inherited mixins.
function TalentDisplayMixin:AddTooltipCost()
end

function TalentDisplayMixin:AddTooltipErrors()
end
function TalentButtonSelectMixin:OnEnter()
end
--Override these functions in inherited mixins.
function TalentDisplayMixin:AddTooltipInfo()
    return true
end
function TalentDisplayMixin:UpdateGlow()
end
--Override in custom system.
function TalentDisplayMixin:ApplyVisualState()
end
function TalentDisplayMixin:ResetActiveVisuals()
end
]],
    })
    local st=uisClient("era",root)
    for _,key in ipairs({"AddTooltipCost","AddTooltipErrors","ApplyVisualState"}) do
        T.ok(st.emptyHooks[TalentDisplayMixin[key]],key)
    end
    T.ok(TalentDisplayMixin:AddTooltipInfo())
    T.ok(not st.emptyHooks[TalentButtonSelectMixin.OnEnter])
    T.ok(not st.emptyHooks[TalentDisplayMixin.UpdateGlow])
    T.ok(not st.emptyHooks[TalentDisplayMixin.ResetActiveVisuals])
end)

test("extension declarations: only the installed empty definition qualifies",function()
    local dir="Interface/AddOns/Blizzard_SharedXMLBase/"
    local root=W.tmpTree({
        [dir.."Blizzard_SharedXMLBase.toc"]="Hooks.lua\nPatch.lua",
        [dir.."Hooks.lua"]=[[
TalentDisplayMixin = {}
function TalentDisplayMixin:AddTooltipCost()
    -- Implement in your derived mixin.
end
function TalentDisplayMixin:UpdateGlow()
    -- Implement in your derived mixin.
    return nil
end
function TalentDisplayMixin:ApplyVisualState()
    -- Implement in your derived mixin.
end
function TalentDisplayMixin:ResetActiveVisuals()
    -- TODO implement later
end
function TalentDisplayMixin:UpdateSearchIcon()
    -- Implement in your derived mixin.
end
]],
        [dir.."Patch.lua"]=[[
function TalentDisplayMixin:ApplyVisualState()
    -- placeholder
end
function TalentDisplayMixin:UpdateSearchIcon() return 42 end
]],
    })
    for i=1,2 do
        local st=uisClient("era",root)
        local t=TalentDisplayMixin
        local seen
        st.onDefault=function(path) seen=path end
        T.eq(select("#",t:AddTooltipCost()),0)
        T.eq(seen,"TalentDisplayMixin.AddTooltipCost")
        T.eq(select("#",t:UpdateGlow()),1)
        T.eq(t:UpdateSearchIcon(),42)
        for _,key in ipairs({"UpdateGlow","ApplyVisualState","ResetActiveVisuals","UpdateSearchIcon"}) do
            T.ok(not st.clientHooks["TalentDisplayMixin."..key],key)
        end
    end
end)
for _,client in ipairs({"era","forever"}) do
    if H.uiSourceDir(client) then
        test("extension declarations: "..client.." stock and inherited callbacks",function()
            local st=uisClient(client,H.uiSourceDir(client))
            T.ok(st.emptyHooks[TalentArmorSetMixin.SetAndApplySize])
            T.ok(st.emptyHooks[TalentRedButtonMixin.ApplyVisualState])
            T.ok(st.emptyHooks[TalentRedButtonMixin.SetAndApplySize])
            T.ok(st.emptyHooks[TalentButtonSelectExpandedButtonMixin.OnEnter])
            T.ok(st.emptyHooks[UIWidgetTemplateFillUpFramesMixin.ApplyEffects])
            T.ok(st.emptyHooks[UIWidgetTemplateScenarioHeaderDelvesMixin.ApplyEffects])
            T.ok(st.emptyHooks[UIWidgetTemplateTextColumnRowMixin.UpdateMouseEnabled])
            T.ok(st.emptyHooks[UIWidgetCenterScreenContainerMixin.Layout])
            T.ok(st.emptyHooks[WorldMapZoneTimerMixin.Refresh])
            T.ok(st.emptyHooks[TalentDisplayMixin.UpdateGlow])
            T.ok(st.emptyHooks[UnitPopupAttachableFrameMixin.OnAttach])
            T.ok(st.emptyHooks[EditModeEncounterEventsSystemMixin.UpdateSystemSettingVisibility])
            if client=="forever" then
                T.ok(st.emptyHooks[WorldMapCoordsPanelMixin.Refresh])
                T.ok(st.emptyHooks[MinimapClusterMixin.CreateInstanceDifficultyFrame])
                T.ok(st.emptyHooks[AuraButtonMixin.SetupDebuffBorderTexture])
                T.ok(st.emptyHooks[ContainerFrameCombinedBagsMixin.UpdateBackground])
                T.ok(st.emptyHooks[DelvesCompanionAbilityMixin.UpdateGlow])
                T.ok(st.emptyHooks[QuestLogOwnerMixin.OnQuestLogShow])
                T.ok(st.emptyHooks[CustomGossipFrameBaseMixin.SetupFrames])
                T.ok(st.emptyHooks[EventToastManagerMixin.PlayAnim])
                T.ok(st.emptyHooks[EventToastManagerSideDisplayMixin.PlayAnim])
                T.ok(st.emptyHooks[EventToastManagerFrameMixin.HideAnimatedLines])
                T.ok(not st.emptyHooks[EventToastManagerFrameMixin.PlayAnim])
            end
        end)
    end
end

test("slash source: failed and unrelated files cannot publish commands",function()
    local dir="Interface/AddOns/Blizzard_ChatFrameBase/"
    local function load(body,registry)
        local root=W.tmpTree({
            ["Interface/AddOns/Blizzard_SharedXMLBase/Blizzard_SharedXMLBase.toc"]="",
            [dir.."Blizzard_ChatFrameBase.toc"]="Shared/SlashCommandsRegistry.lua\nShared/SlashCommands.lua",
            [dir.."Shared/SlashCommandsRegistry.lua"]=registry or [[
                _G.SlashCmdList={RANDOMPET=function() return "unreviewed" end}
            ]],
            [dir.."Shared/SlashCommands.lua"]=body,
        })
        return uisClient("era",root)
    end
    local body=[[SlashCmdList.RAID_INFO=function() return "registered" end;]]
    local st=load(body..'error("partial registration")')
    T.eq(SlashCmdList.RAID_INFO,st.generated["SlashCmdList.RAID_INFO"])
    st=load(body)
    T.eq(SlashCmdList.RAID_INFO(),"registered")
    T.eq(SlashCmdList.RANDOMPET,st.generated["SlashCmdList.RANDOMPET"])
    st=load(body,[[error("missing registry")]])
    T.eq(SlashCmdList.RAID_INFO,st.generated["SlashCmdList.RAID_INFO"])
end)

test("managed visibility: Forever updates the query before addon listeners",function()
    T.eq(ok(9,function(ctx)
        local kind=Enum.UIFrameType.InterruptTutorial
        local manager=C_FrameManager
        local observer=CreateFrame("Frame")
        local seen={}
        observer:RegisterEvent("FRAME_MANAGER_UPDATE_FRAME")
        observer:SetScript("OnEvent",function(_,_,id)
            seen[#seen+1]=tostring(manager.GetFrameVisibilityState(id))
        end)
        local initial=manager.GetFrameVisibilityState(kind)
        ctx.fire("FRAME_MANAGER_UPDATE_FRAME",kind,true)
        ctx.fire("FRAME_MANAGER_UPDATE_ALL")
        local current=manager.GetFrameVisibilityState(kind)
        ctx.fire("FRAME_MANAGER_UPDATE_FRAME",kind,false)
        return initial,current,manager.GetFrameVisibilityState(kind),table.concat(seen,",")
    end,FOREVER),"returned [false, true, false, true,false]")
end)

if H.uiSourceDir("forever") then
    test("managed visibility: stock manager registers the interrupt tutorial and refreshes late frames",function()
        T.eq(ok(9,function(ctx)
            local kind=Enum.UIFrameType.InterruptTutorial
            local manager,tip=UIFrameManager,RPETutorialInterrupt_Frame
            assert(manager:IsEventRegistered("FRAME_MANAGER_UPDATE_ALL"))
            assert(manager:IsEventRegistered("FRAME_MANAGER_UPDATE_FRAME"))
            assert(manager.registeredFrames[tip] and tip.frameType==kind)
            assert(tip.NextID==1 and not tip:IsShown())
            local text=tip.ContainerFrame.Text
            text:SetText("Test")
            text:SetHeight(80)
            ctx.fire("FRAME_MANAGER_UPDATE_FRAME",kind,true)
            assert(tip:IsShown() and text:GetText():find(RPE_SPELL_INTERRUPT,1,true))
            assert(not tip.ContainerFrame.Icon:IsShown())
            local second=Mixin(CreateFrame("Frame"),UIFrameManager_ManagedFrameMixin)
            second:Hide()
            second.frameType=kind
            second:OnLoad()
            assert(second:IsShown())
            manager:RegisterFrameForFrameType(second,Enum.UIFrameType.JailersTowerBuffs)
            ctx.fire("FRAME_MANAGER_UPDATE_FRAME",Enum.UIFrameType.JailersTowerBuffs,false)
            assert(second:IsShown())
            second:Hide()
            ctx.fire("FRAME_MANAGER_UPDATE_ALL")
            assert(second:IsShown())
            ctx.fire("FRAME_MANAGER_UPDATE_FRAME",kind,false)
            return tip:IsShown(),second:IsShown()
        end,FOREVER),"returned [false, false]")
    end)
end

for _,client in ipairs({"era","forever"}) do
    test("pet slot state: "..client.." attacks retain target identity and emit transitions once",function()
        local st=uisClient(client,H.uiSourceDir(client))
        st.character.set({pet={name="Paws",actions={{name="PET_ACTION_ATTACK"},{name="PET_MODE_PASSIVE",active=true}}},
            target={name="Friend"},focus={name="Scout",hostile=true}})
        local events={}
        st.fireEvent=function(event)
            if event=="PET_ATTACK_START" or event=="PET_ATTACK_STOP" then
                events[#events+1]={event,IsPetAttackActive()}
            end
        end
        PetAttack()
        T.eq(IsPetAttackActive(),false)
        CastPetAction(1,"focus")
        T.ok(IsPetAttackActive())
        T.ok(UnitIsUnit("pettarget","focus"))
        T.ok(select(4,GetPetActionInfo(1)))
        T.ok(select(4,GetPetActionInfo(2)))
        PetAttack("focus")
        st.character.set({focus={name="Other",hostile=true}})
        T.eq(UnitName("pettarget"),"Scout")
        PetStopAttack()
        PetStopAttack()
        T.eq(UnitExists("pettarget"),false)
        T.eq(select(4,GetPetActionInfo(1)),false)
        T.same(events,{{"PET_ATTACK_START",true},{"PET_ATTACK_STOP",false}})
        st.character.set({pet={name="Paws",dead=true,actions={{name="PET_ACTION_ATTACK"}}}})
        PetAttack("focus")
        T.eq(IsPetAttackActive(),false)
    end)
    test("pet slot state: "..client.." autocast shares the mapped action and modes remain independent",function()
        local st=uisClient(client,H.uiSourceDir(client))
        st.character.set({pet={name="Pet",actions={{name="PET_MODE_PASSIVE"},{name="Growl",spellID=2649,autoCastAllowed=true},
            {name="PET_MODE_DEFENSIVE",active=true},{name="PET_ACTION_WAIT"}}},
            actionbars={[7]={type="spell",id=2649,petSlot=2}}})
        local updates=0
        st.fireEvent=function(event) if event=="PET_BAR_UPDATE" then updates=updates+1 end end
        TogglePetAutocast(1)
        TogglePetAutocast(7)
        T.eq(updates,0)
        TogglePetAutocast(2)
        T.ok(C_ActionBar.IsEnabledAutoCastPetAction(7))
        T.eq(updates,1)
        C_ActionBar.ToggleAutoCastPetAction(7)
        T.eq(select(6,GetPetActionInfo(2)),false)
        CastPetAction(1)
        CastPetAction(4)
        T.ok(select(4,GetPetActionInfo(1)))
        T.eq(select(4,GetPetActionInfo(3)),false)
        T.ok(select(4,GetPetActionInfo(4)))
    end)
    test("pet slot state: "..client.." cooldowns expire and replacing a pet clears its cast",function()
        local st=uisClient(client,H.uiSourceDir(client),{start=12,frameStep=.1})
        st.character.set({pet={name="Paws",actions={{name="Bite",spellID=777001,castTime=1500}}},
            cooldowns={petactions={{duration=10,remaining=1}}}})
        CastPetAction(1)
        T.eq(UnitCastingInfo("pet"),nil)
        st.advance(1.1)
        CastPetAction(1)
        T.eq(UnitCastingInfo("pet"),"Bite")
        st.character.set({pet={name="Other",actions={}}})
        T.eq(UnitCastingInfo("pet"),nil)
        T.raises(function() st.character.set({pet={name="Bad",actions={{castTime="fast"}}}}) end,"castTime")
    end)
    test("pet slot state: "..client.." button casts use pet cooldowns and spell events",function()
        local st=uisClient(client,H.uiSourceDir(client))
        st.onUIFailure=function(path) error(path) end
        st.character.set({pet={name="Paws",actions={{name="Bite",spellID=777001,castTime=1500,harmful=true},
            {name="Growl",spellID=777002},{name="Claw",spellID=777003,usable=false}}},
            target={name="Scout",hostile=true},
            cooldowns={petactions={[2]={duration=10,remaining=10}}}})
        local seen={}
        st.fireEvent=function(event,unit,id,spell)
            if event:match("^UNIT_SPELLCAST") then seen[#seen+1]={event,unit,spell} end
        end
        CastPetAction(1,"player")
        CastPetAction(2)
        CastPetAction(3)
        CastPetAction(9)
        T.eq(#seen,0)
        local bar=Mixin({actionButtons={CreateFrame("CheckButton")}},PetActionBarMixin)
        bar.actionButtons[1]:SetButtonState("NORMAL")
        bar:PetActionButtonDown(1)
        bar:PetActionButtonUp(1)
        T.eq(UnitCastingInfo("pet"),"Bite")
        T.eq(UnitCastingInfo("player"),nil)
        T.eq(UnitSpellTargetName("pet"),"Scout")
        T.same(seen,{{"UNIT_SPELLCAST_START","pet",777001}})
        st.character.set({castResult={unit="pet",outcome="succeeded"}})
        T.eq(UnitCastingInfo("pet"),nil)
        st.character.set({cooldowns=false})
        CastPetAction(2)
        T.same(seen[#seen],{"UNIT_SPELLCAST_SUCCEEDED","pet",777002})
        PetDismiss()
        CastPetAction(1)
        T.eq(UnitCastingInfo("pet"),nil)
    end)
end

for _,client in ipairs({"era","forever"}) do
    test("stock template data: "..client.." action highlight uses XML animation timing",function()
        uisClient(client,H.uiSourceDir(client))
        local f=CreateFrame("Frame",nil,UIParent,"ActionButtonInterruptTemplate")
        T.eq(f.Highlight.AnimIn:GetDuration(),.5)
        T.eq(f.Base.AnimIn:GetDuration(),1.25)
        T.eq(f.Base.AnimIn:GetAnimations():GetStartDelay(),1)
    end)
    test("stock template data: "..client.." chat input and checkbox parts keep XML defaults",function()
        uisClient(client,H.uiSourceDir(client))
        local box=CreateFrame("EditBox","CTHistoryBox",UIParent,"ChatFrameEditBoxTemplate")
        T.eq(box:GetHistoryLines(),32)
        local button=CreateFrame("CheckButton",nil,UIParent,"MinimalCheckboxArtTemplate")
        T.ok(button.CheckedTexture)
        T.eq(button:GetCheckedTexture(),button.CheckedTexture)
        T.eq(button:GetNormalTexture(),button.NormalTexture)
        if client=="era" then
            local listing=CreateFrame("Frame",nil,UIParent,"LFGListGroupDataDisplayTemplate")
            T.ok(rawget(listing,"Comment"))
        else
            local row=CreateFrame("Button",nil,UIParent,"DamageMeterEntryTemplate")
            T.eq(row.StatusBar:GetStatusBarTexture():GetAtlas(),"UI-HUD-CoolDownManager-Bar")
        end
    end)
    test("scroll child templates: "..client.." preserve child identity and nested instructions",function()
        uisClient(client,H.uiSourceDir(client))
        for _,row in ipairs({
            {"InputScrollFrameTemplate","EditBox"},{"UIPanelInputScrollFrameTemplate","EditBox"},
            {"ChannelListTemplate","Child"},{"MapCanvasFrameScrollContainerTemplate","Child"},
            {"FauxScrollFrameTemplate","ScrollChildFrame"},{"HybridScrollFrameTemplate","ScrollChild"},
            {"FauxScrollFrameTemplateLight"},
        }) do
            local f=CreateFrame("ScrollFrame","CT"..row[1],UIParent,row[1])
            local child=f:GetScrollChild()
            T.ok(child,row[1])
            T.eq(child:GetParent(),f)
            T.eq(child,row[2] and rawget(f,row[2]) or _G["CT"..row[1].."ScrollChildFrame"],row[1])
            if row[1]=="InputScrollFrameTemplate" then
                T.ok(rawget(child,"Instructions"))
                T.eq(child.Instructions:GetParent(),child)
            end
        end
    end)
    if H.uiSourceDir(client) then
        test("late mixin defaults: "..client.." settings list binds a view and tooltip health uses a unit range",function()
            local st=uisClient(client,H.uiSourceDir(client))
            st.onUIFailure=function(path) error(path) end
            T.eq(st.installedFrom["SettingsListMixin.OnLoad"],"blizzard-ui")
            local f=CreateFrame("Frame",nil,UIParent,"SettingsListTemplate")
            T.eq(type(f.ScrollBox:GetView():GetElementExtentCalculator()),"function")
            T.eq(f:GetInputBlocker(),f.ScrollBox.InputBlocker)
            if client=="forever" then
                T.eq(st.installedFrom["GameTooltipUnitHealthBarMixin.OnLoad"],"blizzard-ui")
                local bar=CreateFrame("StatusBar")
                bar:SetMinMaxValues(15,45)
                GameTooltipUnitHealthBarMixin.OnLoad(bar)
                T.same({bar:GetMinMaxValues()},{0,1})
            end
        end)
        test("scrolling font: "..client.." stock text updates the XML container and resets scrolling",function()
            local st=uisClient(client,H.uiSourceDir(client))
            st.onUIFailure=function(path) error(path) end
            for _,method in ipairs({"GetScrollBox","GetFontString","SetText"}) do
                T.eq(st.installedFrom["ScrollingFontMixin."..method],"blizzard-ui")
            end
            st.frames.addonTemplates.ScrollTextTest={name="ScrollTextTest",inherits="ScrollingFontTemplate",
                keyValues={{"fontName","GameFontHighlightLeft","string"}},size={140,40}}
            local f=CreateFrame("Frame",nil,UIParent,"ScrollTextTest")
            local box=f:GetScrollBox()
            T.eq(box,f.ScrollBox)
            local container=box.FontStringContainer
            T.eq(f:GetFontString(),container.FontString)
            local text=string.rep("Row\n",20)
            f:SetText(text)
            T.eq(container.FontString:GetText(),text)
            T.eq(container:GetHeight(),container.FontString:GetStringHeight())
            box:ScrollToEnd(ScrollBoxConstants.NoScrollInterpolation)
            T.ok(box:GetScrollPercentage()>0)
            f:SetText("Reset")
            T.eq(box:GetScrollPercentage(),0)
            T.eq(container:GetHeight(),container.FontString:GetStringHeight())
        end)
    end
end

test("enchant cancellation: Era legacy indices affect only the requested slot",function()
    local st=uisClient("era",H.uiSourceDir("era"))
    st.character.set({player={weaponEnchants={main={id=4},off={id=5},thrown={id=6}}}})
    CancelItemTempEnchantment(0)
    CancelItemTempEnchantment(2)
    CancelItemTempEnchantment(2)
    T.same({GetWeaponEnchantInfo()},{true,0,0,4,false,nil,nil,nil,true,0,0,6})
    CancelItemTempEnchantment(3)
    CancelItemTempEnchantment(1)
    T.eq(GetWeaponEnchantInfo(),false)
    T.eq(select(9,GetWeaponEnchantInfo()),false)
end)

test("enchant cancellation: Forever removes one matching type and retains the other",function()
    local st=uisClient("forever",H.uiSourceDir("forever"))
    local t=Enum.ItemEnchantType
    st.character.set({player={weaponEnchants={main={enchants={
        {hasEnchant=true,enchantType=t.Temporary,enchantID=11,timeLeft=9000},
        {hasEnchant=true,enchantType=t.Imbue,enchantID=12}}},
        off={id=13,enchantType=t.Imbue}}}})
    local slot=Enum.WeaponSlot.MainHand
    C_Spell.CancelItemTempEnchantment(slot,t.Temporary)
    local rows=C_Item.GetWeaponEnchantInfo(slot)
    T.eq(#rows,1)
    T.eq(rows[1].enchantID,12)
    C_Spell.CancelItemTempEnchantment(Enum.WeaponSlot.OffHand,t.Temporary)
    T.eq(C_PaperDollInfo.GetTemporaryEnchantmentInfo(17).enchantID,13)
    C_Spell.CancelItemTempEnchantment(slot,t.Imbue)
    T.eq(GetWeaponEnchantInfo(),false)
end)

if H.uiSourceDir("forever") then
    test("legacy source: Forever click aliases call the current global functions",function()
        local st=uisClient("forever",H.uiSourceDir("forever"))
        T.eq(st.installedFrom["C_ClickBindings.MakeModifiers"],"blizzard-ui")
        T.eq(st.installedFrom["C_ClickBindings.GetStringFromModifiers"],"blizzard-ui")
        H.stub(_G,"MakeModifiers",function() return 12 end)
        H.stub(_G,"GetStringFromModifiers",function(mask) return "mask"..mask end)
        T.eq(C_ClickBindings.GetStringFromModifiers(C_ClickBindings.MakeModifiers()),"mask12")
    end)

    test("enchant cancellation: Forever uses the stock compatibility wrapper",function()
        local st=uisClient("forever",H.uiSourceDir("forever"))
        T.eq(st.installedFrom.CancelItemTempEnchantment,"blizzard-ui")
        T.eq(st.installedFrom.GetWeaponEnchantInfo,"blizzard-ui")
        T.eq(select("#",GetWeaponEnchantInfo()),12)
        T.same({GetWeaponEnchantInfo()},{[1]=false,[5]=false,[9]=false})
        local t=Enum.ItemEnchantType
        st.character.set({player={weaponEnchants={main={enchants={
            {hasEnchant=true,enchantType=t.Temporary,enchantID=7},
            {hasEnchant=true,enchantType=t.Imbue,enchantID=7}}},off={id=8}}}})
        CancelItemTempEnchantment(1)
        local rows=C_Item.GetWeaponEnchantInfo(Enum.WeaponSlot.MainHand)
        T.eq(#rows,1)
        T.eq(rows[1].enchantType,t.Temporary)
        T.eq(select(4,GetWeaponEnchantInfo()),7)
        CancelItemTempEnchantment(2)
        T.eq(C_PaperDollInfo.GetTemporaryEnchantmentInfo(17),nil)
    end)
end

test("legacy source: isolated namespaces, disabled aliases and failed scripts",function()
    local surface = H.clientSurface
    H.stub(H, "clientSurface", function(...)
        local client = assert(surface(...))
        client.namespaces.C_Spell.UnmodeledSpellQuery = true
        return client
    end)
    local dir="Interface/AddOns/Blizzard_DeprecatedSpellScript/"
    local function load(source)
        local root=W.tmpTree({
            ["Interface/AddOns/Blizzard_SharedXMLBase/Blizzard_SharedXMLBase.toc"]="",
            [dir.."Blizzard_DeprecatedSpellScript.toc"]="Deprecated_SpellScript.lua",
            [dir.."Deprecated_SpellScript.lua"]=source,
        })
        return uisClient("era",root)
    end
    local body=[[
do
    GetSpellQueueWindow=C_Spell.GetSpellQueueWindow
    GetMaxSpellStartRecoveryOffset=C_Spell.UnmodeledSpellQuery
    function C_Spell.GetSpellQueueWindow() return -1 end
end
]]
    local st=load(body)
    T.eq(GetSpellQueueWindow,C_Spell.GetSpellQueueWindow)
    T.ok(GetSpellQueueWindow()~=-1)
    T.ok(st.generated.GetMaxSpellStartRecoveryOffset)
    T.eq(GetMaxSpellStartRecoveryOffset,st.generated.GetMaxSpellStartRecoveryOffset)
    st=load('if GetCVarBool("loadDeprecationFallbacks") then return end\n'..body)
    T.eq(GetSpellQueueWindow,st.generated.GetSpellQueueWindow)
    st=load(body..'error("broken compatibility file")')
    T.eq(GetSpellQueueWindow,st.generated.GetSpellQueueWindow)
    T.ok(C_Spell.GetSpellQueueWindow()~=-1)
    T.eq(C_Spell.UnmodeledSpellQuery,st.generated["C_Spell.UnmodeledSpellQuery"])
    T.ok(C_Spell.UnmodeledSpellQuery)
end)

test("legacy source: Era talent mastery uses the active specialization shim", function()
    local dir = "Interface/AddOns/Blizzard_DeprecatedSpecialization/"
    local root = W.tmpTree({
        ["Interface/AddOns/Blizzard_SharedXMLBase/Blizzard_SharedXMLBase.toc"] = "",
        [dir.."Blizzard_DeprecatedSpecialization.toc"] = "## AllowLoadGameType: classic, standard\nDeprecated_Specialization_[Game].lua\n",
        [dir.."Deprecated_Specialization_Vanilla.lua"] = [[
if not GetCVarBool("loadDeprecationFallbacks") then return end
GetTalentTreeMasterySpells = function(index, inspect, pet)
    local spells = C_SpecializationInfo.GetSpecializationMasterySpells(index, inspect, pet)
    return spells[1], spells[2]
end
]],
        [dir.."Deprecated_Specialization_Cata.lua"] = "error('inactive talent file')",
    })
    for _, source in ipairs({ root, H.uiSourceDir("era") }) do
        local st = uisClient("era", source)
        st.character.set({ talents = { tabs = { { masterySpells = { 33, 44, 55 } }, { masterySpells = { 66 } } } } })
        T.eq(st.installedFrom.GetTalentTreeMasterySpells, "blizzard-ui")
        T.same({ GetTalentTreeMasterySpells(1) }, { 33, 44 })
        T.same({ GetTalentTreeMasterySpells(2) }, { 66 })
        T.eq(select("#", GetTalentTreeMasterySpells(3)), 2)
    end
end)

if H.uiSourceDir("era") then
    test("report source: Era dialog cancels and forwards only valid locations",function()
        withRealData()
        local st=uisClient("era",H.uiSourceDir("era"))
        st.onUIFailure=function(path) error(path) end
        T.eq(st.installedFrom["PlayerReportFrameMixin.ConfirmReport"],"blizzard-ui")
        local frame=PlayerReportFrame
        local calls={}
        H.stub(C_ChatInfo,"ReportPlayer",function(...) calls[#calls+1]={...} end)
        local location={IsValid=function() return true end}
        T.ok(frame.exclusive and frame.hideOnEscape and not frame:IsShown())
        T.eq(frame.CommentBox,frame.Comment.ScrollFrame.CommentBox)
        frame:InitiateReport(PLAYER_REPORT_TYPE_SPAM,"Example",location)
        T.eq(frame.Name:GetText(),"Example")
        T.eq(frame.Title:GetText(),REPORT_PLAYER_LABEL:format(REPORT_SPAMMING))
        T.ok(frame:IsShown())
        frame.CancelButton:Click()
        T.eq(#calls,0)
        T.ok(not frame:IsShown())
        frame:InitiateReport(PLAYER_REPORT_TYPE_SPAM,"Example",location)
        frame.CommentBox:SetText("note")
        frame.ReportButton:Click()
        T.same(calls[1],{PLAYER_REPORT_TYPE_SPAM,location,"note"})
        T.ok(not frame:IsShown())
        location.IsValid=function() return false end
        frame:InitiateReport(PLAYER_REPORT_TYPE_SPAM,"Example",location)
        frame.CommentBox:SetText("changed")
        frame.ReportButton:Click()
        T.same(calls[2],{PLAYER_REPORT_TYPE_SPAM,nil,"changed"})
        T.ok(not frame:IsShown())
    end)
end

for _,client in ipairs({"era","forever"}) do
    if H.uiSourceDir(client) then
        test("settings slots: "..client.." graphics initializer and text previews",function()
            local st=uisClient(client,H.uiSourceDir(client))
            st.onUIFailure=function(path) error(path) end
            local settings,raid={{},{}},{}
            local section=CreateAdvancedQualitySectionInitializer("Quality",settings,raid)
            T.eq(section.data.settings,settings)
            T.eq(section.data.raidSettings,raid)
            T.eq(section:GetExtent(),127)
            if client=="forever" then
                local options=Settings.CreateControlTextContainer()
                local enter=function() end
                AddTextOptionWithPreview(options,enter,1,"A")
                local data=AddTextOptionsWithPreview(options,enter,{{2,"B"},{3,"C"}})
                T.eq(#data,3)
                T.eq(data[3].value,3)
                for _,row in ipairs(data) do T.eq(row.onEnter,enter) end
                local tab={Text={GetText=function() return "Graphics" end},tabIndex=1,numTabs=2}
                T.eq(SettingsTabNarrationMixin.NarrationGetName(tab),"Graphics")
                T.ok(SettingsTabNarrationMixin.NarrationGetContext(tab))
                T.eq(SettingsTabNarrationMixin.NarrationNavigationShouldSkipTooltips(tab),true)
                T.eq(st.installedFrom.CreateHDSDToggleOptions,"blizzard-ui")
                st.capi.set({gameRules={sdHDToggleEnabled=false}})
                local category,layout=Settings.RegisterVerticalLayoutCategory("Display")
                CreateHDSDToggleOptions(category,layout)
                T.eq(Settings.GetSetting("PROXY_CHARACTER_MODELS_TOGGLE"),nil)
                st.capi.set({gameRules={sdHDToggleEnabled=true}})
                CreateHDSDToggleOptions(category,layout)
                T.ok(Settings.GetSetting("PROXY_CHARACTER_MODELS_TOGGLE"))
            end
        end)
        test("settings slots: "..client.." inconsistent callback origins preserve every stub",function()
            local st=uisClient(client,H.uiSourceDir(client),nil,function(index)
                local defs=index.settings
                if defs then
                    local a,b=defs.files[1],defs.files[2]
                    -- Same total, but one file registered twice in place of the next.
                    H.stub(defs.text,a,{path=defs.text[a].path,text=[[
                        SettingsRegistrar:AddRegistrant(function() return "first" end)
                        SettingsRegistrar:AddRegistrant(function() return "extra" end)
                    ]]})
                    H.stub(defs.text,b,{path=defs.text[b].path,text=""})
                end
            end)
            for i,fn in ipairs(SettingsRegistrar.registrants) do
                T.eq(fn,st.generated["SettingsRegistrar.registrants.#"..i])
            end
            T.eq(NamePlatesTutorialMixin.OnShow,st.generated["NamePlatesTutorialMixin.OnShow"])
        end)
        test("settings slots: "..client.." reject foreign methods and preserve existing controls",function()
            local function custom() return "custom" end
            local st=uisClient(client,H.uiSourceDir(client),nil,function(index)
                if not index.settings then return end
                local id="Blizzard_SettingsDefinitions_Frame/Nameplates.lua"
                H.stub(index.settings.text,id,{path=index.settings.text[id].path,text=[[
                    SettingsRegistrar:AddRegistrant(function() end)
                    NamePlatesTutorialMixin={OnShow=function() end,OnHide=function() end}
                    RaidFramePreviewMixin.OnLoad=function() end
                ]]})
                H.stub(NamePlatesTutorialMixin,"OnShow",custom)
            end)
            T.eq(RaidFramePreviewMixin.OnLoad,st.generated["RaidFramePreviewMixin.OnLoad"])
            T.eq(NamePlatesTutorialMixin.OnShow,custom)
            T.eq(st.installedFrom["NamePlatesTutorialMixin.OnHide"],"blizzard-ui")
        end)
        test("settings slots: "..client.." stock preview and tutorial controls",function()
            local st=uisClient(client,H.uiSourceDir(client))
            st.onUIFailure=function(path) error(path) end
            for _,path in ipairs({"RaidFramePreviewMixin.OnLoad","ArachnophobiaMixin.OnLoad",
                    "NamePlatesTutorialMixin.OnLoad","NamePlatesTutorialMixin.OnShow","NamePlatesTutorialMixin.OnHide"}) do
                T.eq(st.installedFrom[path],"blizzard-ui",path)
            end
            local tutorial=CreateFrame("Frame","TestNamePlatesTutorial",UIParent,"ButtonFrameTemplate")
            tutorial.DragBar=CreateFrame("Frame",nil,tutorial)
            function tutorial.DragBar:Init(owner) self.owner=owner end
            NamePlatesTutorialMixin.OnLoad(tutorial)
            T.eq(tutorial.DragBar.owner,tutorial)
            T.eq(tutorial.Inset:IsShown(),false)
            NamePlatesTutorialMixin.OnShow(tutorial)
            T.eq(SettingsPanel.activeCategoryTutorial,true)
            NamePlatesTutorialMixin.OnHide(tutorial)
            T.eq(SettingsPanel.activeCategoryTutorial,false)
            local check
            if client=="forever" then
                check=CreateFrame("Frame",nil,UIParent,"ArachnophobiaTemplate")
            else
                -- Era loads the Lua alone. Exercise its mixin with a supplied receiver.
                check=CreateFrame("Frame",nil,UIParent,"SettingsCheckboxControlTemplate")
                check.SubTextContainer=CreateFrame("Frame",nil,check)
                check.SubTextContainer.SubText=check.SubTextContainer:CreateFontString()
                ArachnophobiaMixin.OnLoad(check)
            end
            local point,relative,other,x=check.SubTextContainer.SubText:GetPoint()
            T.eq(relative,check.Checkbox)
            T.same({point,other,x},{"LEFT","RIGHT",8})
            local preview=CreateFrame("Frame",nil,UIParent,"RaidFramePreviewTemplate")
            T.eq(preview.RaidFrame.unit,"player")
        end)
        test("settings slots: "..client.." startup order and explicit section registration",function()
            local st=uisClient(client,H.uiSourceDir(client))
            st.onUIFailure=function(path) error(path) end
            local slots=SettingsRegistrar.registrants
            T.eq(#slots,client=="era" and 15 or 20)
            T.eq(SettingsRegistrar.allowCallRegistrants,true)
            T.eq(Settings.GetSetting("UNIT_NAMEPLATES_ENABLE_STACKING"),nil)
            local create=ActionBarsOverrides.CreateActionBarVisibilitySettings
            local calls=0
            H.stub(ActionBarsOverrides,"CreateActionBarVisibilitySettings",function(...)
                calls=calls+1
                return create(...)
            end)
            for i,fn in ipairs(slots) do
                local path="SettingsRegistrar.registrants.#"..i
                T.eq(st.installedFrom[path],"blizzard-ui",path)
                T.eq(st.generated[path],nil,path)
                fn()
                if i==(client=="era" and 8 or 13) then
                    T.eq(calls,1)
                    T.ok(Settings.GetSetting("PROXY_SHOW_ACTIONBAR_2"))
                end
            end
            local stacking=Settings.GetSetting("UNIT_NAMEPLATES_ENABLE_STACKING")
            stacking:SetValue(3)
            T.eq(stacking:GetValue(),3)
            T.ok(GetCVarBitfield("nameplateStackingTypes",Enum.NamePlateStackType.Friendly))
            stacking:SetValue(1)
            T.eq(GetCVarBitfield("nameplateStackingTypes",Enum.NamePlateStackType.Friendly),false)
            local count=0
            SettingsRegistrar:AddRegistrant(function() count=count+1 end)
            T.eq(count,1)
            T.eq(#slots,client=="era" and 15 or 20)
        end)
        test("graphics controls source: "..client.." initializes stock quality rows",function()
            local st=uisClient(client,H.uiSourceDir(client))
            st.onUIFailure=function(path) error(path) end
            local layout
            local register=Settings.RegisterVerticalLayoutCategory
            H.stub(Settings,"RegisterVerticalLayoutCategory",function(name)
                local category, result=register(name)
                if name==GRAPHICS_LABEL then layout=result end
                return category,result
            end)
            SettingsRegistrar.registrants[1]()
            local initializer
            for _,row in ipairs(layout:GetInitializers()) do
                if row.data and row.data.raidSettings then initializer=row end
            end
            T.ok(initializer)
            T.eq(st.installedFrom["SettingsAdvancedQualityControlsMixin.Init"],"blizzard-ui")
            local section=CreateFrame("Frame",nil,UIParent,"SettingsAdvancedQualitySectionTemplate")
            section:Init(initializer)
            local base=section.BaseQualityControls
            T.eq(base.cbrHandles,section.cbrHandles)
            T.ok(base:IsShown())
            T.eq(section.RaidQualityControls:IsShown(),false)
            T.eq(base.GraphicsQuality.SliderWithSteppers.Slider:GetValue(),Settings.GetSetting("PROXY_GRAPHICS_QUALITY"):GetValue())
            if client=="era" then
                T.ok(base.DepthEffects:IsShown())
                T.eq(base.DepthEffects.Text:GetText(),SUNSHAFTS)
            end
            section:Release()
        end)
        test("slash source: "..client.." public callbacks keep providers and exclude evaluation",function()
            local st=uisClient(client,H.uiSourceDir(client))
            st.onUIFailure=function(path) error(path) end
            T.eq(st.installedFrom["SlashCmdList.WHO"],"fake_socialcommands.lua")
            for _,key in ipairs({"SCRIPT","TABLEINSPECT"}) do
                T.eq(st.installedFrom["SlashCmdList."..key],"blizzard-ui",key)
            end
            T.eq(st.installedFrom["SlashCmdList.DUMP"],"blizzard-ui")
            T.eq(st.installedFrom["SlashCmdList.RAID_INFO"],"blizzard-ui")
            T.eq(SecureCmdOptionParse(""),"")
            T.eq(SecureCmdOptionParse("[mod:shift]"),nil)
            ChatFrameUtil.ImportAllListsToHash()
            T.eq(hash_SlashCmdList[SLASH_RAID_INFO1:upper()],SlashCmdList.RAID_INFO)
            if client=="forever" then
                local lines={}
                H.stub(DEFAULT_CHAT_FRAME,"AddMessage",function(_,text) lines[#lines+1]=text end)
                SlashCmdList.VOICECHAT("")
                T.eq(lines[1],VOICE_COMMAND_SYNTAX)
                local calls={}
                H.stub(C_ClassTalents,"SwitchToLoadoutByIndex",function(i) calls[#calls+1]=i end)
                SlashCmdList.TALENT_LOADOUT_BY_INDEX("invalid")
                SlashCmdList.TALENT_LOADOUT_BY_INDEX("2")
                T.same(calls,{2})
            else
                T.eq(st.installedFrom["SlashCmdList.VOICECHAT"],"blizzard-ui")
                T.eq(SLASH_VOICECHAT1,nil)
                T.eq(hash_SlashCmdList["/VOICE"],nil)
                local lines, missing, chosen = {}, 0, 0
                H.stub(DEFAULT_CHAT_FRAME,"AddMessage",function(_,text) lines[#lines+1]=text end)
                st.onEmpty=function(name) if name=="SlashCmdList.VOICECHAT" then missing=missing+1 end end
                st.onChosen=function(name) if name=="SlashCmdList.VOICECHAT" then chosen=chosen+1 end end
                SlashCmdList.VOICECHAT("")
                T.eq(missing,1)
                local strings = {leave="depart",syntax="Voice usage"}
                st.capi.set({voice={commandStrings=strings,enabled=true,loggedIn=true,
                    channels={{channelID=17,channelType=2,isActive=true}}}})
                strings.leave="changed"
                T.raises(function() st.capi.set({voice={commandStrings={leave="bad"}}}) end,"commandStrings")
                SlashCmdList.VOICECHAT("")
                T.same(lines,{"Voice usage"})
                T.eq(C_VoiceChat.GetActiveChannelID(),17)
                SlashCmdList.VOICECHAT("DEPART")
                T.eq(C_VoiceChat.GetActiveChannelID(),nil)
                T.eq(VOICE_COMMAND_SYNTAX,nil)
                T.eq(VOICE_LEAVE_COMMAND,nil)
                st.capi.set({voice=false})
                SlashCmdList.VOICECHAT("depart")
                T.eq(missing,2)
                T.eq(chosen,2)
                T.eq(st.installedFrom["SlashCmdList.TRANSMOG_OUTFIT"],"blizzard-ui")
                T.eq(SLASH_TRANSMOG_OUTFIT1,nil)
                T.eq(hash_SlashCmdList["/OUTFIT"],nil)
                st.capi.set({transmog={equippedOutfitID=1,outfits={
                    [4]={name="Test",playerFacingOutfitIndex=2,outfitID=4},
                }}})
                SlashCmdList.TRANSMOG_OUTFIT("!2")
                T.eq(st.capi.get().transmog.activeOutfitID,4)
                SlashCmdList.TRANSMOG_OUTFIT("2")
                T.eq(st.capi.get().transmog.activeOutfitID,1)
                SlashCmdList.TRANSMOG_OUTFIT("unknown")
                T.eq(st.capi.get().transmog.activeOutfitID,1)
            end
        end)
        test("slash source: "..client.." war game handlers parse requests without starting matches",function()
            local st=uisClient(client,H.uiSourceDir(client))
            st.onUIFailure=function(path) error(path) end
            st.character.set({pvp={}})
            local function request() return st.character.get().pvp.warGameRequest end
            T.eq(st.installedFrom["SlashCmdList.WARGAME"],"blizzard-ui")
            T.eq(st.installedFrom["SlashCmdList.SPECTATOR_WARGAME"],"blizzard-ui")
            SlashCmdList.SPECTATOR_WARGAME("one")
            T.eq(request(),nil)
            SlashCmdList.WARGAME("Rival Nagrand 0")
            T.same(request(),{args="Rival Nagrand 0"})
            SlashCmdList.SPECTATOR_WARGAME("Rival Ally 2 nil 1")
            T.same(request(),{target1="Rival",target2="Ally",bracket="2",tournamentRules=true})
            if client=="forever" then
                SlashCmdList.SOLOSHUFFLE_WARGAME("Ally Nagrand")
                T.same(request(),{args="Ally Nagrand",soloShuffle=true})
                SlashCmdList.SPECTATOR_SOLOSHUFFLE_WARGAME("Rival Ally Nagrand 0")
                T.same(request(),{target1="Rival",target2="Ally",map="Nagrand",tournamentRules=false,soloShuffle=true})
            end
            T.eq(st.character.get().pvp.match,nil)
        end)
        test("slash source: "..client.." runner summons and dismisses a favorite",function()
            T.eq(ok(9,function(ctx)
                ctx.state({petJournal={pets={{petID="A",speciesID=7},{petID="B",speciesID=8,isFavorite=true}}}})
                ctx.slash("/randomfavoritepet")
                local pet=C_PetJournal.GetSummonedPetGUID()
                ctx.slash("/dismisspet")
                return pet,C_PetJournal.GetSummonedPetGUID()==nil
            end,client=="era" and ERA or FOREVER),"returned [B, true]")
        end)
        test("transcription source: "..client.." initializes the named prompt and handles mute changes",function()
            withRealData()
            local st=uisClient(client,H.uiSourceDir(client))
            local frame,box=ChatFrame3,ChatFrame3EditBox
            T.eq(st.uiSource.late.skipped["Blizzard_ChatFrame/Shared/VoiceChatTranscriptionFrame.lua"],nil)
            T.eq(st.installedFrom.VoiceTranscriptionFrame_Init,"blizzard-ui")
            T.eq(st.installedFrom.VoiceTranscriptionFrame_CustomEventHandler,"blizzard-ui")
            T.eq(box.prompt,ChatFrame3EditBoxPrompt)
            T.eq(box.prompt:GetParent(),box)
            T.eq(box.prompt:GetObjectType(),"FontString")
            T.eq(box:GetMaxLetters(),100)
            T.eq(VOICE_WINDOW_ID,frame:GetID())
            T.ok(frame:IsEventRegistered("VOICE_CHAT_MUTED_CHANGED"))
            local muted=true
            H.stub(C_VoiceChat,"IsMuted",function() return muted end)
            H.stub(C_VoiceChat,"IsSpeakForMeActive",function() return true end)
            T.eq(frame:customEventHandler("VOICE_CHAT_MUTED_CHANGED"),false)
            T.eq(box.prompt:GetText(),VOICE_TRANSCRIPTION_MUTED)
            T.ok(box.disableActivate)
            muted=false
            T.eq(frame:customEventHandler("VOICE_CHAT_MUTED_CHANGED"),false)
            T.eq(box.prompt:GetText(),REMOTE_TEXT_TO_SPEECH)
            T.eq(box.disableActivate,false)
        end)
        test("transcription source: "..client.." runner delivers registered voice events",function()
            T.eq(ok(9,function(ctx)
                local box=ChatFrame3.editBox
                ctx.state({voice={muted=true,speakForMe=true}})
                ctx.fire("VOICE_CHAT_MUTED_CHANGED",true)
                local muted=box.disableActivate and box.prompt:GetText()==VOICE_TRANSCRIPTION_MUTED
                ctx.state({voice={muted=false,speakForMe=true}})
                ctx.fire("VOICE_CHAT_MUTED_CHANGED",false)
                return muted,box.disableActivate,box.prompt:GetText()==REMOTE_TEXT_TO_SPEECH
            end,client=="era" and ERA or FOREVER),"returned [true, false, true]")
        end)
        test("async request source: "..client.." response, timeout, cancellation and reuse",function()
            T.eq(ok(9,function(ctx)
                local calls={}
                local request=AsyncRequests:CreateAsyncRequest({
                    responseEventName="GET_ITEM_INFO_RECEIVED",
                    requestFunction=function(id) calls[#calls+1]="start"..id end,
                    responseEventCallback=function(id,success) calls[#calls+1]=id..tostring(success) end,
                    timeoutSeconds=1,
                    timeoutCallback=function() calls[#calls+1]="timeout" end,
                })
                request:StartRequest(1)
                request:StartRequest(2)
                ctx.fire("GET_ITEM_INFO_RECEIVED",1,false)
                ctx.advance(1.1)
                request:StartRequest(3)
                ctx.advance(1.1)
                ctx.fire("GET_ITEM_INFO_RECEIVED",3,true)
                request:StartRequest(4)
                request:StopRequest()
                ctx.fire("GET_ITEM_INFO_RECEIVED",4,true)
                ctx.advance(1.1)
                request:StartRequest(5)
                ctx.fire("GET_ITEM_INFO_RECEIVED",5,true)
                return table.concat(calls,"/"),request.isRunning,request.timeoutTimer==nil
            end,client=="era" and ERA or FOREVER),"returned [start1/1false/start3/timeout/start4/start5/5true, false, true]")
        end)
        test("legacy source: "..client.." aliases keep providers and wrappers consult current state",function()
            withRealData()
            local st=uisClient(client,H.uiSourceDir(client))
            st.onUIFailure=function(path) error(path) end
            T.eq(GetSpellQueueWindow,C_Spell.GetSpellQueueWindow)
            T.eq(GetMaxSpellStartRecoveryOffset,GetSpellQueueWindow)
            T.eq(GetDeathRecapLink,C_DeathRecap.GetRecapLink)
            T.eq(st.installedFrom.GetCurrentCombatTextEventInfo,"measured-values")
            T.eq(st.installedFrom.CombatLog_Color_ColorArrayByEventType,"fake_combatlogutil.lua")
            T.eq(st.inheritedFrom.GetDeathRecapLink,"C_DeathRecap.GetRecapLink")
            T.eq(st.installedFrom["C_Spell.GetSpellLossOfControlCooldown"],"character-state")
            st.character.set({encounters={recaps={[8]={link="recap8",events={{amount=1}}}}},
                spellbook={tabs={{spells={{id=777701,name="Guard",priorityAura=true,selfBuff=false,
                    visibility={[Enum.SpellAuraVisibilityType.RaidInCombat]={alwaysShowMine=true}}}}}}}})
            T.eq(DeathRecap_HasEvents(8),true)
            T.eq(GetDeathRecapLink(8),"recap8")
            T.eq(SpellIsPriorityAura(777701),true)
            T.eq(SpellIsSelfBuff(777701),false)
            T.same({SpellGetVisibilityInfo(777701,"RAID_INCOMBAT")},{true,true,false})
            T.same({SpellGetVisibilityInfo(777701,"ENEMY_TARGET")},{false,false,false})
            T.eq(ShowBossFrameWhenUninteractable("player"),UnitIsVisible("player"))
            local args
            H.stub(C_ActionBar,"RegisterActionUIButton",function(...) args={...} end)
            local button=CreateFrame("CheckButton")
            SetActionUIButton(button,4,button)
            T.eq(args[1],button)
            T.eq(args[2],4)
            T.eq(args[3],button)
            if client=="era" then
                T.eq(GetZonePVPInfo,C_PvP.GetZonePVPInfo)
                T.eq(GetItemChildInfo,C_Item.GetItemChildInfo)
                st.character.set({bags={[0]={slots={{id=991010,link="item:991010:0:12640",helpful=true,
                    children={{id=41,slotID=5},{id=42,slotID=6}}}}}}})
                T.same(GetItemChildInfo("item:991010:0:12640",6),{42})
                T.eq(IsHelpfulItem("item:991010:0:12640"),true)
            end
        end)
    end
end

for _,client in ipairs({"era","forever"}) do
    test("game context: "..client.." source sees game UI before and after login",function()
        local base="Interface/AddOns/"
        local dir=W.tmpTree({
            [base.."Blizzard_SharedXMLBase/Blizzard_SharedXMLBase.toc"]="Early.lua",
            [base.."Blizzard_SharedXMLBase/Early.lua"]=[[
local glue=C_Glue.IsOnGlueScreen()
function InGlue() return glue end
local first=C_Glue.IsFirstLoadThisSession()
function TestFirstLoad() return first end
]],
            [base.."Blizzard_Menu/Blizzard_Menu.toc"]="Late.lua",
            [base.."Blizzard_Menu/Late.lua"]=[[
local glue=C_Glue.IsOnGlueScreen()
function TestLateContext() return glue end
]],
        })
        local late, first
        local st=uisClient(client,dir,nil,function(_,env)
            late=rawget(env,"TestLateContext") or late
            first=rawget(env,"TestFirstLoad") or first
        end)
        T.eq(InGlue(),false)
        T.eq(first(),true)
        T.eq(late(),false)
        T.eq(C_Glue.IsOnGlueScreen(),false)
        st.loggedIn=true
        T.eq(C_Glue.IsOnGlueScreen(),false)
    end)

    test("game context: "..client.." distinguishes first load from UI reload",function()
        local toc = "Example/Example.toc"
        local dir = W.tmpTree({
            [toc] = "## Interface: " .. (client == "era" and "11509" or "16001") .. "\nExample.lua\n",
            ["Example/Example.lua"] = [[
                assert(C_Glue.IsOnGlueScreen() == false)
                GlueFirstLoadAtFileScope = C_Glue.IsFirstLoadThisSession()
            ]],
        })
        local r = Runner.run({ toc = dir .. "/" .. toc, level = 9, steps = { { hook = "check" } } },
            { hooks = { check = function(ctx)
                T.eq(GlueFirstLoadAtFileScope, true)
                T.eq(C_Glue.IsFirstLoadThisSession(), true)
                ctx.reload()
                T.eq(GlueFirstLoadAtFileScope, false)
                T.eq(C_Glue.IsFirstLoadThisSession(), false)
                T.eq(C_Glue.IsOnGlueScreen(), false)
            end } })
        T.ok(r.ok, tostring(r.steps[#r.steps].detail))
    end)
end

for _,client in ipairs({"era","forever"}) do
    local function sample(kind,name)
        return {type=kind,addOnName=name,metric=Enum.AddOnProfilerMetric.PeakTime,metricValue=40,thresholdValue=30}
    end
    test("profiler calls: "..client.." preserves nils, nested events and errors",function()
        local st=uisClient(client,false,{start=1,precise=true})
        local p=C_AddOnProfiler
        p.AddMeasuredCallEvent("outside")
        local inner
        local function measured(...)
            T.eq(select("#",...),3)
            local a,b,c=...
            T.eq(a,1); T.eq(b,nil); T.eq(c,3)
            st.advance(.125)
            p.AddMeasuredCallEvent("first")
            inner=p.MeasureCall(function()
                st.advance(.25)
                p.AddMeasuredCallEvent("both")
            end)
            T.raises(function() p.MeasureCall(function() error("benchmark fault") end) end,"benchmark fault")
            p.AddMeasuredCallEvent("last")
            return nil,42,nil
        end
        local function check(...)
            T.eq(select("#",...),4)
            local result,a,b,c=...
            T.eq(a,nil); T.eq(b,42); T.eq(c,nil)
            T.eq(result.elapsedMilliseconds,375)
            T.eq(result.elapsedTicks,p.GetTicksPerSecond()*.375)
            T.eq(#result.events,3)
            T.eq(result.events[1].elapsedMilliseconds,125)
            T.eq(result.events[2].name,"both")
            T.eq(result.events[2].elapsedTicks,result.elapsedTicks)
            T.eq(result.events[3].name,"last")
            T.eq(#inner.events,1)
            T.eq(inner.events[1].elapsedMilliseconds,250)
            T.ok(inner.events[1]~=result.events[2])
            T.ok(result.allocatedBytes>=result.events[1].allocatedBytes)
            T.ok(result.deallocatedBytes>=result.events[1].deallocatedBytes)
        end
        check(p.MeasureCall(measured,1,nil,3))
        T.eq(#p.MeasureCall(function() end).events,0)
    end)
    if H.uiSourceDir(client) then
        test("profiler calls: "..client.." stock benchmark executes each iteration",function()
            local st=uisClient(client,H.uiSourceDir(client))
            T.eq(st.installedFrom["BenchmarkUtil.RunBenchmark"],"blizzard-ui")
            st.onUIFailure=function(path) error(path) end
            local bench=Mixin({total=0},ScriptBenchmarkMixin)
            function bench:RunIteration(n)
                self.total=self.total+n
                C_AddOnProfiler.AddMeasuredCallEvent("iteration")
            end
            local rows=BenchmarkUtil.RunBenchmark(bench,3,4)
            T.eq(bench.total,12)
            T.eq(#rows,3)
            T.eq(rows[3].events[1].name,"iteration")
            T.ok(st.emptyHooks[ScriptBenchmarkMixin.RunIteration])
            T.ok(st.emptyHooks[ScriptBenchmarkMixin.OnStart])
        end)
    end
    test("profiler messages: "..client.." nil, invalid, disabled and copied warning state",function()
        local st=uisClient(client,false)
        local check=C_AddOnProfiler.CheckForPerformanceMessage
        T.eq(select("#",check()),0)
        local msg=sample(Enum.AddOnPerformanceMessageType.SpecificAddOnChatWarning,"Example")
        st.character.set({player={profiler={message=msg}}})
        T.same(check(),msg)
        local shown = check()
        C_AddOnProfiler.AddPerformanceMessageShown(shown)
        shown.addOnName = "changed"
        T.same(st.character.state().performanceMessagesShown, {msg})
        T.raises(function() C_AddOnProfiler.AddPerformanceMessageShown({}) end,"type and metric")
        T.same(st.character.state().performanceMessagesShown, {msg})
        check().addOnName="changed"
        T.eq(check().addOnName,"Example")
        local negative=sample(msg.type,"Example")
        negative.thresholdValue=-1
        for _,bad in ipairs({{},sample(99,"Example"),sample(msg.type,nil),negative,{type=msg.type,addOnName="Example"}}) do
            T.raises(function() st.character.set({player={profiler={message=bad}}}) end,"profiler.message")
        end
        T.same(check(),msg)
        st.character.set({player={profiler={enabled=false,message=msg}}})
        T.eq(select("#",check()),0)
        st.character.reset()
        T.eq(select("#",check()),0)
    end)
    if H.uiSourceDir(client) then
        test("profiler messages: "..client.." runner delivers the warning after ten seconds",function()
            T.eq(ok(9,function(ctx)
                ctx.character({player={profiler={message=sample(Enum.AddOnPerformanceMessageType.SpecificAddOnErrorDialog,"Example")}}})
                ctx.advance(10)
                local dialog=StaticPopup_FindVisible("ADDON_PERFORMANCE_SPECIFIC_ERROR")
                return dialog and dialog.data,AddOnPerformance:AddOnHasPerformanceWarning("Example")
            end,client=="era" and ERA or FOREVER),"returned [Example, true]")
        end)
        test("profiler messages: "..client.." stock ticker waits for combat and warns once per type",function()
            local st=uisClient(client,H.uiSourceDir(client),{start=1,precise=true})
            st.onUIFailure=function(path) error(path) end
            T.eq(st.installedFrom["AddOnPerformance.Init"],"blizzard-ui")
            T.eq(AddonList:IsVisible(),false)
            local kinds=Enum.AddOnPerformanceMessageType
            local messages,shown={},{}
            H.stub(ChatFrameUtil,"AddSystemMessage",function(text) messages[#messages+1]=text end)
            H.stub(C_AddOnProfiler,"AddPerformanceMessageShown",function(msg) shown[#shown+1]=msg.type end)
            local function supply(kind,name)
                st.character.set({player={profiler={message=sample(kind,name)}}})
            end
            local function advance(n)
                local _,err=st.advance(n)
                T.eq(err,nil)
            end
            T.ok(st.pollPerformance)
            local warning=kinds.SpecificAddOnChatWarning
            local pending=#st.queue
            st.character.set({player={profiler={overall={[1]=20}}}})
            T.eq(#st.queue,pending)
            supply(warning,"Alpha")
            T.eq(#st.queue,pending+1)
            advance(9)
            T.eq(#messages,0)
            st.setCombat(true)
            advance(1)
            T.eq(#shown,0)
            st.setCombat(false)
            advance(10)
            T.eq(#shown,1)
            T.eq(messages[1],ADDON_PERFORMANCE_SPECIFIC_WARNING_TEXT:format("Alpha"))
            T.ok(AddOnPerformance:AddOnHasPerformanceWarning("Alpha"))
            AddonList:Show()
            supply(warning,"Beta")
            advance(10)
            AddonList:Hide()
            T.ok(AddOnPerformance:AddOnHasPerformanceWarning("Beta"))
            T.eq(#messages,1)
            local disabled,opened
            H.stub(C_AddOns,"DisableAddOn",function(name) disabled=name end)
            H.stub(_G,"ShowUIPanel",function(panel) opened=panel end)
            supply(kinds.SpecificAddOnErrorDialog,"Beta")
            advance(10)
            local d=StaticPopup_FindVisible("ADDON_PERFORMANCE_SPECIFIC_ERROR")
            T.eq(d.data,"Beta")
            T.eq(disabled,nil)
            d:GetButton1():Click()
            T.eq(disabled,"Beta")
            T.ok(st.reloaded)
            supply(kinds.OverallAddOnErrorDialog)
            advance(10)
            StaticPopup_FindVisible("ADDON_PERFORMANCE_OVERALL_ERROR"):GetButton1():Click()
            T.eq(opened,AddonList)
            T.same(shown,{warning,kinds.SpecificAddOnErrorDialog,kinds.OverallAddOnErrorDialog})
            st.character.reset()
            H.stub(C_AddOnProfiler,"CheckForPerformanceMessage",function() error("stale profiler ticker") end)
            advance(10)
        end)
    end
end

test("settings source isolation: skip registration and incomplete definitions",function()
    local dir="Blizzard_SettingsDefinitions_Frame/"
    local U=dofile("tests/fake_uisource.lua")
    local function loadSettings(tail)
        local root=W.tmpTree({
            [dir.."Blizzard_SettingsDefinitions_Frame.toc"]="ActionBars.lua\nKeybindings.xml",
            [dir.."Keybindings.xml"]='<Ui><Script file="Keybindings.lua"/></Ui>',
            [dir.."ActionBars.lua"]="ActionBarsOverrides={}\n"..(tail and "local function Register() end\n" or "")..'error("registration")',
            [dir.."Keybindings.lua"]="StaticPopupDialogs.TEST={}\n"..(tail and "local function ForEachBinding(fn) end\n" or "")..'error("startup")',
        })
        return U.index(root,"forever",true)
    end
    local complete,incomplete=loadSettings(true),loadSettings(false)
    local env={StaticPopupDialogs={}}
    for _,file in ipairs({"ActionBars.lua","Keybindings.lua"}) do
        setfenv(assert(loadstring(complete.text[dir..file].text)),env)()
        T.eq(incomplete.text[dir..file],nil)
    end
    T.ok(env.ActionBarsOverrides and env.StaticPopupDialogs.TEST)
end)

if H.uiSourceDir("forever") then
    test("Forever Blizzard button pulse starts, updates and stops on its source ticker", function()
        local st=uisClient("forever",H.uiSourceDir("forever"),{start=1,frameStep=.25})
        st.onUIFailure=function(path) error(path) end
        local button=CreateFrame("Button",nil,UIParent)
        T.eq(st.installedFrom.SetButtonPulse,"blizzard-ui")
        T.eq(st.installedFrom.ButtonPulse_StopPulse,"blizzard-ui")
        SetButtonPulse(button,1,.1)
        T.eq(button.pulseTimeLeft,1)
        st.advance(.25)
        T.eq(button.pulseTimeLeft,.75)
        ButtonPulse_StopPulse(button)
        st.advance(.25)
        T.eq(button.pulseTimeLeft,.75)
    end)
end

for _,client in ipairs({"era","forever"}) do
    if H.uiSourceDir(client) then
        test("combat log context menu builds source rows: "..client,function()
            local st=uisClient(client,H.uiSourceDir(client))
            st.onUIFailure=function(path) error(path) end
            T.eq(st.installedFrom.CreateCombatLogContextMenu,"blizzard-ui")
            local owner=CreateFrame("Frame",nil,UIParent)
            CreateCombatLogContextMenu(owner,{{text="Disabled",disabled=true},{divider=true}})
            T.same(Menu.GetOpenMenuTags(),{"MENU_COMBAT_LOG"})
            local menu=Menu.GetManager():GetOpenMenu()
            T.eq(menu.owner,owner)
            T.eq(menu.rows[1].fontString:GetText(),"Disabled")
            T.eq(menu.rows[1].description:IsEnabled(),false)
            T.ok(menu.rows[2].divider)
            menu:Close()
        end)
    end
end

test("combat log source isolation: load only complete menu definitions", function()
    local U=dofile("tests/fake_uisource.lua")
    local dir="Blizzard_CombatLog/"
    local function index(stop)
        local root=W.tmpTree({
            [dir.."Blizzard_CombatLog_Classic.toc"]="Classic/Blizzard_CombatLog.lua\n",
            [dir.."Classic/Blizzard_CombatLog.lua"]=[[
error("startup")
-- Creates the action menu popup
do
    local label="menu"
    function Blizzard_CombatLog_CreateActionMenu() return label end
end
]]..stop..'error("event registration")',
        })
        return U.index(root,"era",true)
    end
    local menu="Blizzard_CombatLog_CreateActionMenu"
    local complete=index("function Blizzard_CombatLog_UnitMenuClick() end\n")
    local file=complete.byName[menu][1]
    local env={}
    setfenv(assert(loadstring(complete.text[file].text)),env)()
    T.eq(env[menu](),"menu")
    T.eq(env.Blizzard_CombatLog_UnitMenuClick,nil)
    T.eq(index("").text[file],nil)
end)

for _,client in ipairs({"era","forever"}) do
    if H.uiSourceDir(client) then
        test("binding set popup: "..client.." cancel preserves character bindings and accept selects account",function()
            local st=uisClient(client,H.uiSourceDir(client))
            st.onUIFailure=function(path) error(path) end
            local name="CONFIRM_DELETING_CHARACTER_SPECIFIC_BINDINGS"
            local category=Settings.RegisterVerticalLayoutCategory("Bindings")
            Settings.RegisterProxySetting(category,"PROXY_CHARACTER_SPECIFIC_BINDINGS","boolean","Character",false,
                function() return GetCurrentBindingSet()==Enum.BindingSet.Character end,
                function(on)
                    if on then Settings.SelectCharacterBindings() else Settings.SelectAccountBindings() end
                end)
            local check=CreateFrame("CheckButton")
            check:SetChecked(true)
            T.eq(Settings.TryChangeBindingSet(check),false)
            T.eq(GetCurrentBindingSet(),Enum.BindingSet.Character)
            for _,index in ipairs({2,1}) do
                check:SetChecked(false)
                T.ok(Settings.TryChangeBindingSet(check))
                T.ok(check:GetChecked())
                local dialog=StaticPopup_FindVisible(name)
                local button=index==2 and dialog:GetButton2() or dialog:GetButton1()
                T.ok(button:IsShown())
                button:Click()
                T.eq(StaticPopup_FindVisible(name),nil)
                T.eq(GetCurrentBindingSet(),index==2 and Enum.BindingSet.Character or Enum.BindingSet.Account)
            end
        end)
        test("action bar settings: "..client.." stock proxies retain rapid changes until the mirror catches up",function()
            local st=uisClient(client,H.uiSourceDir(client))
            st.onUIFailure=function(path) error(path) end
            for _,key in ipairs({"CreateActionBarVisibilitySettings","AdjustActionBarSettings","RunSettingsCallback"}) do
                T.eq(st.installedFrom["ActionBarsOverrides."..key],"blizzard-ui",key)
            end
            local now=100
            H.stub(_G,"GetTime",function() return now end)
            SetActionBarToggles(false,false,false,false,false,false,false)
            st.delayedServer=true
            local category,layout=Settings.RegisterVerticalLayoutCategory("Bars")
            local overrides=ActionBarsOverrides
            overrides.CreateActionBarVisibilitySettings(category,nil,0,10)
            overrides.AdjustActionBarSettings(category,layout)
            T.eq(#layout:GetInitializers(),7)
            local called=0
            overrides.RunSettingsCallback(function() called=called+1 end)
            T.eq(called,1)
            local function setting(n) return Settings.GetSetting("PROXY_SHOW_ACTIONBAR_"..n) end
            setting(2):SetValue(true)
            now=110
            setting(8):SetValue(true)
            T.same({GetActionBarToggles()},{false,false,false,false,false,false,false})
            T.eq(st.settleServer(),2)
            T.same({GetActionBarToggles()},{true,false,false,false,false,false,true})
            SetActionBarToggles(false,true,false,false,false,false,true)
            st.settleServer()
            now=121
            setting(4):SetValue(true)
            st.settleServer()
            T.same({GetActionBarToggles()},{false,true,true,false,false,false,true})
        end)
        test("model controls: "..client.." stock update uses the in-game player at startup",function()
            local updates=0
            local st=uisClient(client,H.uiSourceDir(client),nil,function(_,env)
                local owner=client=="era" and env or rawget(env,"ModelFrameMixin")
                local key=client=="era" and "Model_OnUpdate" or "OnUpdate"
                local fn=owner and rawget(owner,key)
                if fn then
                    owner[key]=function(...)
                        updates=updates+1
                        return fn(...)
                    end
                end
            end)
            st.onUIFailure=function(path) error(path) end
            local m=CreateFrame("PlayerModel")
            local x,y=0,0
            H.stub(_G,"GetCursorPosition",function() return x,y end)
            if client=="era" then
                Model_OnLoad(m)
                Model_StartPanning(m,true)
            else
                Mixin(m,ModelFrameMixin)
                m.controlFrame=CreateFrame("Frame")
                m:OnLoad(.8,.2,.5)
                m:StartPanning(CreateFrame("Frame"))
            end
            x,y=5000,5000
            if client=="era" then Model_OnUpdate(m,.1) else m:OnUpdate(.1) end
            T.eq(updates,1)
            local scale=UIParent:GetEffectiveScale()*m:GetModelScale()
            T.same({m:GetPosition()},{0,.4*scale,1.2*scale})
        end)
        test("combat log source menus: "..client.." share live filters and callbacks", function()
            local st=uisClient(client,H.uiSourceDir(client))
            st.onUIFailure=function(path) error(path) end
            for _,name in ipairs({"CreateActionMenu","CreateSpellMenu","MessageTypesMenu","FormattingMenu",
                "MenuHelper","CreateUnitMenu","CreateFilterMenu"}) do
                T.eq(st.installedFrom["Blizzard_CombatLog_"..name],"blizzard-ui",name)
            end
            T.eq(st.installedFrom.Blizzard_CombatLog_QuickButton_OnClick,"fake_combatlogutil.lua")
            local cfg={name="Other",settings={showHistory=false,fullText=false}}
            Blizzard_CombatLog_InitializeFilters(cfg)
            H.stub(_G,"Blizzard_CombatLog_Filters",{currentFilter=1,filters={{name="First",hasQuickButton=true,quickButtonDisplay={solo=true}},cfg}})
            ChatFrame2:SetWidth(400)
            Blizzard_CombatLog_Update_QuickButtons()
            local filters=Blizzard_CombatLog_CreateFilterMenu()
            T.eq(filters[1].text,"Other")
            T.eq(filters[1].checked,nil)
            filters[1].func()
            T.eq(Blizzard_CombatLog_CurrentSettings,cfg)
            T.eq(Blizzard_CombatLog_CreateFilterMenu()[1].checked,1)
            local melee=Blizzard_CombatLog_MessageTypesMenu().menuList[1]
            melee.func(nil,nil,nil,true)
            T.ok(melee.checked())
            T.eq(cfg.filters[1].eventList.SWING_MISSED,true)
            Blizzard_CombatLog_CreateActionMenu("SWING_DAMAGE")[1].func()
            T.eq(cfg.filters[1].eventList.SWING_DAMAGE,false)
            local spell=Blizzard_CombatLog_CreateSpellMenu("Test",1,"SWING_MISSED")
            spell[2].func()
            T.eq(cfg.filters[1].eventList.SWING_MISSED,false)
            T.eq(Blizzard_CombatLog_CreateSpellMenu("Other",2)[2],nil)
            local full=Blizzard_CombatLog_FormattingMenu(2).menuList[1]
            full.func(nil,nil,nil,true)
            T.eq(full.checked(),true)
            T.eq(cfg.settings.fullText,true)
            local units=Blizzard_CombatLog_CreateUnitMenu("Test","Player-Other")
            T.eq(units[4].text,BLIZZARD_COMBAT_LOG_MENU_OUTGOING_ME:format("Test"))
            T.eq(units[7].disabled,false)
            T.eq(units[1].text,BLIZZARD_COMBAT_LOG_MENU_BOTH:format("Test"))
        end)
    end
end

for _,client in ipairs({"era","forever"}) do
    test("popup events: "..client.." dialog hooks and callback lifetime",function()
        local st=uisClient(client,H.uiSourceDir(client))
        st.onUIFailure=function(path) error(path) end
        local events,dialogs={},{}
        local function record(name,d)
            events[#events+1]=name
            dialogs[#events]=d
        end
        H.stub(StaticPopupDialogs,"CT_EVENTS",{
            text="Test",button1="Accept",
            OnShow=function(d) record("show",d) end,
            OnHide=function(d) record("hide",d) end,
        })
        local manager,owner=PopupEventManager,{}
        if client=="forever" then
            for _,method in ipairs({"RegisterCallback","TriggerEvent","UnregisterCallback"}) do
                T.eq(manager[method],CallbackRegistryMixin[method],method)
            end
            T.ok(manager.callbackTables and manager.callbackTables[1])
            for _,event in ipairs({"PopupOpened","PopupClosed"}) do
                T.eq(manager.Event[event],event)
                manager:RegisterCallback(event,function(self,d)
                    T.eq(self,owner)
                    record(event,d)
                end,owner)
            end
        else
            T.eq(manager,nil)
        end
        local d=StaticPopup_Show("CT_EVENTS")
        T.ok(d)
        StaticPopup_Hide("CT_EVENTS")
        if manager then
            T.same(events,{"show","PopupOpened","hide","PopupClosed"})
            manager:UnregisterCallback("PopupOpened",owner)
            manager:UnregisterCallback("PopupClosed",owner)
            T.eq(StaticPopup_Show("CT_EVENTS"),d)
            StaticPopup_Hide("CT_EVENTS")
            T.same(events,{"show","PopupOpened","hide","PopupClosed","show","hide"})
        else
            T.same(events,{"show","hide"})
        end
        for i=1,#events do T.eq(dialogs[i],d,events[i]) end
    end)
end

for _,client in ipairs({"era","forever"}) do
    local label="menu callbacks: "..client.." "
    local function setup()
        local st=uisClient(client,H.uiSourceDir(client),{start=1})
        st.onUIFailure=function(path) error(path) end
        local proxy=Mixin(CreateFrame("Frame"),ResizeLayoutMixin,MenuStyleMixin,MenuProxyMixin)
        proxy.ownerRegion=UIParent
        proxy.minimumElementWidth=10
        proxy:OnLoad()
        return proxy
    end
    test(label.."open refresh respond and release",function()
        local proxy=setup()
        local menu=CreateFromMixins(MenuMixin)
        local manager={}
        menu:Init(manager,proxy)
        T.eq(menu:GetLevel(),0)
        T.eq(proxy:GetOwnerRegion(),UIParent)
        local root=MenuUtil.CreateRootMenuDescription()
        root:SetTag("List")
        local calls,reset=0,0
        local item=root:CreateFrame(function(frame,desc,parent)
            T.eq(parent,proxy)
            T.eq(frame:GetElementDescription(),desc)
            calls=calls+1
            return 40,15
        end)
        item:AddResetter(function() reset=reset+1 end)
        root:CreateFrame(function() return 20,8 end)
        menu:Open(root)
        T.eq(menu:ToDebugString(),"List")
        T.same({menu:MeasureFrameExtents()},{40,15,30})
        proxy:ReinitializeAll()
        T.eq(calls,2)
        if client=="forever" then
            local seen={}
            proxy:EnumerateElementDescriptions(function(i,d) seen[i]=d end)
            T.eq(seen[1],item)
        end
        function manager:Respond(m,d,r) self.sent={m,d,r} end
        function manager:ForceOpenSubmenu(m,d) self.sub={m,d} end
        proxy:SendResponse(item,MenuResponse.Refresh)
        T.eq(manager.sent[1],menu)
        T.eq(manager.sent[2],item)
        T.eq(manager.sent[3],MenuResponse.Refresh)
        menu:ForceOpenSubmenu(item)
        T.eq(manager.sub[2],item)
        proxy:SetMenuDescription(MenuUtil.CreateRootMenuDescription())
        T.eq(reset,1)
        local reason
        proxy:SetClosedCallback(function(frame,why) T.ok(frame:IsShown()); reason=why end)
        menu:Close("cancel")
        T.eq(reason,"cancel")
        T.ok(not proxy:IsShown() and not menu.menuDescription)
    end)
    test(label.."grid sizes styles and edge anchors",function()
        local proxy=setup()
        local menu=CreateFromMixins(MenuMixin)
        menu:Init({},proxy)
        local root=MenuUtil.CreateRootMenuDescription()
        root:SetGridMode(MenuConstants.HorizontalGridDirection,2,1)
        root:SetMinimumWidth(80)
        local grid,entered
        local item=root:CreateFrame(function() return 18,10 end)
        item:SetFinalizeGridLayout(function(frame,desc,parent,columns,count)
            T.eq(desc,item)
            T.eq(parent,proxy)
            grid={columns,count}
        end)
        root:CreateFrame(function() return 21,10 end)
        menu:Open(root,nil,function(frame) entered=frame end)
        T.same(grid,{2,1})
        T.eq(menu.frames[1]:GetWidth(),40)
        menu.frames[1]:GetScript("OnEnter")(menu.frames[1])
        T.eq(entered,menu.frames[1])
        proxy:ClearAllPoints()
        proxy:SetPoint("TOPLEFT",UIParent,"TOPRIGHT",3,-1)
        H.stub(RegionUtil,"GetBounds",function() return 1,UIParent:GetRight()+5,2,1 end)
        menu:FlipPositionIfOffscreen()
        local p,_,r,x=proxy:GetPoint()
        T.same({p,r,x},{"TOPRIGHT","TOPLEFT",-3})
        local color
        local tex={SetAllPoints=function() end,SetColorTexture=function(_,...) color={...} end}
        local target={AttachTexture=function() return tex end}
        BlackColorStyleMenuMixin.Generate(target)
        T.same(color,{0,0,0,1})
        color=nil
        RandomColorStyleMenuMixin.Generate(target)
        T.ok(color[1]<=.5 and color[2]<=.5 and color[3]<=.5 and color[4]==1)
    end)
    if client=="forever" then
        test(label.."menu events and gamepad footer",function()
            local proxy=setup()
            local seen={}
            H.stub(EventRegistry,"TriggerEvent",function(_,event,frame) if frame==proxy then seen[event]=true end end)
            proxy:OnShow()
            proxy:OnHide()
            T.ok(seen["MenuProxy.OnShow"] and seen["MenuProxy.OnHide"])
            proxy:SetupGamepad()
            proxy:FocusGamepad()
            T.ok(proxy.footer.inputLegend:IsShown())
            proxy:UnfocusGamepad()
            T.ok(not proxy.footer.inputLegend:IsShown())
        end)
    end
    test(label.."scrolling collapses submenus",function()
        local proxy=setup()
        local menu=CreateFromMixins(MenuMixin)
        local manager={}
        function manager:CollapseMenusUntilLevel(level) self.level=level end
        menu:Init(manager,proxy)
        local root=MenuUtil.CreateRootMenuDescription()
        root:SetScrollMode(20)
        for i=1,3 do root:CreateFrame(function() return 22,14 end) end
        menu:Open(root)
        T.eq(proxy.ScrollBox:GetDataProvider():GetSize(),3)
        proxy.ScrollBox:TriggerEvent(BaseScrollBoxEvents.OnScroll,.5,.5,.5)
        T.eq(manager.level,0)
        menu:Close()
    end)
    test(label.."scroll extent and owner close",function()
        local proxy=setup()
        proxy.ScrollBar:SetWidth(6)
        proxy:InitScrollLayout(44,75)
        T.eq(proxy.fixedWidth,60)
        T.eq(proxy.fixedHeight,75)
        T.ok(proxy.ScrollBox:IsShown())
        proxy:ClearScrollLayout()
        T.ok(not proxy.ScrollBox:IsShown() and not proxy.ScrollBar:IsShown())
        T.eq(proxy.fixedWidth,nil)
        local menu=MenuUtil.CreateContextMenu(UIParent,function(_,root) root:CreateButton("One") end)
        MenuProxyMixin.Close(menu)
        T.ok(not Menu.GetManager():IsAnyMenuOpen())
    end)
end

for _,client in ipairs({"era","forever"}) do
    local label="chat controls: "..client.." "
    -- Source Lua captures private filter callbacks and expects XML OnLoad
    -- to construct temporary windows. Exercise those packaged paths directly.
    local function setup(packaged)
        local source
        if not packaged then source=H.uiSourceDir(client) end
        local st=uisClient(client,source,{start=1})
        st.onUIFailure=function(path) error(path) end
        return st
    end
    test(label.."legacy subscriptions and whispers",function()
        setup()
        local f=Mixin(CreateFrame("Frame"),ChatFrameMixin)
        f.channelList,f.messageTypeList={"Trade"},{}
        ChatFrame_RegisterForMessages(f,"SAY")
        T.ok(ChatFrame_ContainsMessageGroup(f,"SAY") and ChatFrame_ContainsChannel(f,"Trade"))
        ChatFrame_AddPrivateMessageTarget(f,"Peer")
        T.ok(f.privateMessageList.peer)
        ChatFrame_ExcludePrivateMessageTarget(f,"PEER")
        T.ok(f.excludePrivateMessageList.peer and not (f.privateMessageList or {}).peer)
        ChatFrame_ReceiveAllPrivateMessages(f)
        T.eq(f.excludePrivateMessageList,nil)
    end)
    test(label.."select combat tab",function()
        setup()
        T.ok(ChatConfigCombatSettingsFilters)
        Blizzard_CombatLog_Filters={filters={{},{}}}
        local tab=_G[CHAT_CONFIG_COMBAT_TAB_NAME..1]
        ChatConfig_HideCombatTabs(); T.ok(not tab:IsShown())
        ChatConfig_ShowCombatTabs(); T.ok(tab:IsShown())
        ChatConfig_UpdateCombatTabs(2)
        T.eq(tab:GetAlpha(),191/255)
        T.ok(_G[COMBAT_CONFIG_TABS[2].frame]:IsShown())
        T.ok(not _G[COMBAT_CONFIG_TABS[1].frame]:IsShown())
    end)
    test(label.."minimize, restore and fade",function()
        setup()
        local f=ChatFrame3
        local name=f:GetName()
        function f:GetName() return name end
        f.name,f.oldAlpha="Third",.2
        f.editBox.chatFrame=f
        f.clickAnywhereButton=CreateFrame("Button")
        FCF_MinimizeFrame(f,"LEFT")
        T.ok(f.minimized and f.minFrame:IsShown() and not f:IsShown())
        T.eq(f.minFrame.maxFrame,f)
        T.eq(f.minFrame:GetPoint(),"TOPLEFT")
        FCF_MaximizeFrame(f)
        T.ok(f:IsShown() and not f.minFrame:IsShown() and f.hasBeenFaded)
        FCF_FadeOutChatFrame(f)
        T.eq(f.hasBeenFaded,nil)
    end)
    test(label.."refresh chat checkboxes and active category",function()
        setup(true)
        local frame=ChatConfigFrame
        local updated,category,preserved={},false,false
        ChatConfig_UpdateCheckboxes=function(panel) updated[panel]=true end
        ChatConfig_UpdateSwatches=ChatConfig_UpdateCheckboxes
        if client=="forever" then frame.ChatTabManager={UpdateTabDisplay=function() updated.tabs=true end} end
        ChatConfig_UpdateChatSettings()
        T.ok(updated[ChatConfigChatSettingsLeft] and updated[ChatConfigOtherSettingsCreature])
        if client=="forever" then T.ok(updated.tabs and updated[ChatConfigOtherSettingsAdditionalColors]) end
        _G[CHAT_CONFIG_CATEGORIES[1]]:Show()
        _G[client=="era" and "ChatConfigChatSettings_OnShow" or "ChatConfigChatSettings_UpdateCheckboxes"]=function() category=true end
        ChatConfigCategoryFrame_Refresh=function(keep) preserved=keep end
        ChatConfig_RefreshCurrentChatCategory(true)
        T.ok(category and preserved)
        ChatFrame2.isLocked=true
        FCF_Set_NormalChat()
        T.ok(not ChatFrame2.isLocked)
    end)
    test(label.."filter copy, last deletion and cancel restore",function()
        T.finally(H.snapshot())
        local g,dir=_G,H.uiSourceDir(client)
        local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,
            level8=true,level9=true,uiSource=dir,inspectUISource=dir and function(_,env) g=env end})
        st.onUIFailure=function(path) error(path) end
        local rows={{name="Base",items={1}}}
        local log={filters=rows,currentFilter=1}
        local resets,hidden=0,false
        local function reset() resets=resets+1 end
        H.stub(g,"Blizzard_CombatLog_Filters",log)
        H.stub(g,"ChatConfigCombatSettingsFilters",{selectedFilter=1,ScrollBox={ScrollToBegin=reset}})
        H.stub(g,"ChatConfigCombatSettingsFiltersScrollFrameScrollBar",{SetValue=reset})
        H.stub(g,"ChatConfig_UpdateFilterList",function() end)
        H.stub(g,"ChatConfig_UpdateCombatSettings",function() end)
        H.stub(g,"Blizzard_CombatLog_RefreshGlobalLinks",function() end)
        H.stub(g,"HideUIPanel",function() hidden=true end)
        H.stub(g,"ChatConfigFrame",CreateFrame("Frame"))
        H.stub(g,"CHATCONFIG_SELECTED_FILTER_OLD_SETTINGS",CopyTable(log))
        H.stub(g,"MAX_COMBATLOG_FILTERS",2)
        H.stub(C_ChatInfo,"IsValidCombatFilterName",function() return true end)
        CombatConfig_CreateCombatFilter("Copy",rows[1])
        T.eq(#rows,2)
        T.eq(CanCreateFilters(),false)
        T.eq(g.CHATCONFIG_SELECTED_FILTER.name,"Copy")
        rows[2].items[1]=9
        T.eq(rows[1].items[1],1)
        CombatConfig_DeleteCurrentCombatFilter()
        CombatConfig_DeleteCurrentCombatFilter()
        T.eq(#rows,1)
        T.eq(resets,2)
        T.eq(CanCreateFilters(),true)
        rows[1].items[1]=4
        ChatConfigCancel_OnClick()
        T.eq(g.CHATCONFIG_SELECTED_FILTER.items[1],1)
        T.ok(hidden)
    end)
    test(label.."filter rows and empty combat settings",function()
        setup(true)
        local controls=ChatConfigCombatSettingsFilters
        local a,b={name="A"},{name="B"}
        Blizzard_CombatLog_Filters={filters={a,b},currentFilter=2}
        CHATCONFIG_SELECTED_FILTER=a
        controls.selectedFilter=1
        local list,settings=ChatConfig_UpdateFilterList,ChatConfig_UpdateCombatSettings
        local updates={}
        H.stub(_G,"ChatConfig_UpdateFilterList",function() updates[#updates+1]="list" end)
        H.stub(_G,"ChatConfig_UpdateCombatSettings",function() updates[#updates+1]="settings" end)
        ChatConfigFilter_OnClick(2)
        T.eq(CHATCONFIG_SELECTED_FILTER,b)
        T.same(updates,{"list","settings"})
        ChatConfigFilter_OnClick(1)
        ChatConfig_MoveFilterDown()
        T.eq(controls.selectedFilter,2)
        T.eq(Blizzard_CombatLog_Filters.filters[2],a)
        T.eq(Blizzard_CombatLog_CurrentSettings,b)
        T.eq(Blizzard_CombatLog_Filters.currentFilter,1)
        ChatConfig_MoveFilterUp()
        T.eq(Blizzard_CombatLog_Filters.currentFilter,2)
        T.eq(#updates,8)
        ChatConfig_UpdateFilterList,ChatConfig_UpdateCombatSettings=list,settings
        local frame=ChatConfigCombatSettings
        local filter={name="Mine"}
        Blizzard_CombatLog_Filters={filters={filter}}
        local provider,updated
        Blizzard_CombatLog_Update_QuickButtons=function() updated=true end
        if client=="forever" then
            frame.Filters.ScrollBox.SetDataProvider=function(_,p) provider=p end
        end
        ChatConfig_UpdateFilterList()
        T.ok(updated)
        if client=="forever" then T.eq(provider:Find(1).filter,filter)
        else T.eq(ChatConfigCombatSettingsFiltersButton1.name,"Mine"); T.ok(not ChatConfigCombatSettingsFiltersButton2:IsShown()) end
        Blizzard_CombatLog_Filters.filters={}
        ChatConfig_UpdateCombatSettings()
        T.ok(not ChatConfigCombatSettingsFiltersDeleteButton:IsEnabled())
        T.ok(not _G[COMBAT_CONFIG_TABS[1].frame]:IsShown())
    end)
    test(label.."select a tab, flash and fade on idle",function()
        setup(true)
        local f=ChatFrame3
        CHAT_FRAMES={"ChatFrame3"}
        f:Show()
        FCF_Tab_OnClick(ChatFrame3Tab,"LeftButton")
        T.eq(SELECTED_CHAT_FRAME,f)
        T.ok(f.hasBeenFaded)
        FCF_OnUpdate(CHAT_TAB_HIDE_DELAY+1)
        T.eq(f.hasBeenFaded,nil)
        f.isDocked=true
        local flash=ChatFrame3TabFlash
        flash:Hide()
        if client=="forever" then flash.FlashAnim=flash:CreateAnimationGroup() end
        FCF_FlashTab(f)
        T.ok(flash:IsShown())
    end)
    test(label.."open and retarget temporary window",function()
        setup(true)
        local f=FCF_OpenTemporaryWindow("WHISPER","Peer")
        T.ok(f.inUse and f.isTemporary and f.isRegistered)
        T.eq(f.editBox:GetTellTarget(),"Peer")
        T.ok(f.privateMessageList.peer)
        FCF_SetTemporaryWindowType(f,"BN_WHISPER","Other")
        T.ok(f.privateMessageList.other and not f.privateMessageList.peer)
        T.eq(f.editBox:GetStickyType(),"BN_WHISPER")
    end)
end

for _,client in ipairs({"era","forever"}) do
    local label="item controls: "..client.." "
    local function button()
        local st=uisClient(client,H.uiSourceDir(client),{start=1})
        st.onUIFailure=function(path) error(path) end
        return CreateFrame("ItemButton",nil,UIParent)
    end
    test(label.."context callbacks, search and bag filtering",function()
        local frame=button()
        local b=CreateFromMixins(ItemButtonMixin)
        b.ItemContextOverlay=frame.ItemContextOverlay
        local u,r=ItemButtonUtil,ItemButtonUtil.ItemContextMatchResult
        b:UpdateItemContextMatching()
        T.eq(b.itemContextMatchResult,r.DoesNotApply)
        T.eq(b.ItemContextOverlay:IsShown(),false)
        local result=r.Mismatch
        b.GetItemContextMatchResult=function() return result end
        b:PostOnShow()
        T.eq(b:GetItemContextOverlayMode(),1)
        T.eq(b.ItemContextOverlay:IsShown(),true)
        result=r.Match
        u.TriggerEvent(u.Event.ItemContextChanged)
        T.eq(b.ItemContextOverlay:IsShown(),false)
        H.stub(u,"GetItemContext",function() return u.ItemContextEnum.SelectRuneforgeItem end)
        b.showMatchHighlight=true
        b:SetMatchesSearch(true)
        T.eq(b:GetMatchesSearch(),true)
        T.eq(b:GetItemContextOverlayMode(),2)
        T.eq(b.ItemContextOverlay:GetAtlas(),"runecarving-icon-bag-item-glow")
        b:SetMatchesSearch(false)
        T.eq(b:GetItemContextOverlayMode(),1)
        b:PostOnHide()
        result=r.Mismatch
        u.TriggerEvent(u.Event.ItemContextChanged)
        T.eq(b.itemContextMatchResult,r.Match)
        b:SetBagID(0)
        b:RegisterBagButtonUpdateItemContextMatching()
        EventRegistry:TriggerEvent("ItemButton.UpdateItemContextMatching",1)
        T.eq(b.itemContextMatchResult,r.Match)
        EventRegistry:TriggerEvent("ItemButton.UpdateItemContextMatching",0)
        T.eq(b.itemContextMatchResult,r.Mismatch)
    end)
    test(label.."pending item retry and invalid slot reset",function()
        local b=button()
        local icon,quality,link,ready
        b.SetItemButtonTexture=function(_,v) icon=v end
        b.SetItemButtonQuality=function(_,v,l) quality,link=v,l end
        H.stub(_G,"ClearItemButtonOverlay",function(self) T.eq(self,b) end)
        b.GetItemInfo=function() if ready then return "item:9",3,77 end end
        b.isProfessionItem=true
        T.ok(b:SetItem(9))
        T.eq(b.pendingInfo.item,9)
        T.eq(b:GetItem(),nil)
        T.eq(b.isProfessionItem,false)
        T.ok(b:IsEventRegistered("GET_ITEM_INFO_RECEIVED"))
        ready=true
        b:PostOnEvent("OTHER")
        T.eq(icon,nil)
        b:PostOnEvent("GET_ITEM_INFO_RECEIVED")
        T.same({icon,quality,link,b:GetItem()},{77,3,"item:9",9})
        T.eq(b:IsEventRegistered("GET_ITEM_INFO_RECEIVED"),false)
        local loc,exists={},true
        H.stub(C_Item,"DoesItemExist",function(l) return l==loc and exists end)
        H.stub(C_Item,"GetItemLink",function() return "item:9" end)
        ready=false
        T.ok(b:SetItemLocation(loc))
        T.eq(b.pendingInfo.itemLocation,loc)
        ready=true
        b:PostOnEvent("GET_ITEM_INFO_RECEIVED")
        T.eq(b:GetItemLocation(),loc)
        T.eq(b:GetItemLink(),"item:9")
        exists=false
        T.eq(b:SetItemLocation(loc),false)
        T.eq(b:GetItemLocation(),nil)
        T.eq(b:GetItemLink(),nil)
        T.ok(b:SetItemLocation(nil))
    end)
end

test("item controls: forever masks, circular border and enchant effects",function()
    local st=uisClient("forever",H.uiSourceDir("forever"),{start=1})
    st.onUIFailure=function(path) error(path) end
    local b=CreateFrame("ItemButton",nil,UIParent)
    local masks,finished,resolved=0
    b.Mask={}
    local function texture() return {AddMaskTexture=function(_,mask) T.eq(mask,b.Mask); masks=masks+1 end} end
    b.GetNormalTexture,b.GetPushedTexture,b.GetItemButtonIconTexture=texture,texture,texture
    b:PostOnLoad()
    T.eq(masks,3)
    b.SetItemButtonBorder=SetItemButtonBorder_Base
    CircularGiantItemButtonMixin.SetItemButtonQuality(b,Enum.ItemQuality.Rare)
    T.eq(b.IconBorder:GetAtlas(),"auctionhouse-itemicon-border-blue")
    T.eq(b.IconBorder:IsShown(),true)
    CircularGiantItemButtonMixin.SetItemButtonQuality(b)
    T.eq(b.IconBorder:IsShown(),false)
    H.stub(C_Item,"DoesItemExist",function() return true end)
    Mixin(b,EnchantingItemButtonAnimMixin)
    b.AugmentBorderAnimTexture=b:CreateTexture()
    b.AugmentBorderAnimTexture:Hide()
    b.AugmentBorderAnim={SetScript=function(_,key,f) T.eq(key,"OnFinished"); finished=f end,
        Play=function() T.ok(b.AugmentBorderAnimTexture:IsShown()) end}
    H.stub(_G,"GlobalFXDialogModelScene",{AddEffect=function(_,id,source,target,_,fn)
        T.eq(id,175); T.eq(source,b); T.eq(target,b); resolved=fn; return 45
    end})
    local event="ENCHANT_SPELL_COMPLETED"
    b:OnLoad(); b:OnShow()
    T.ok(b:IsEventRegistered(event))
    T.eq(EnchantingItemButtonAnimMixin.GetItemLocation({}),nil)
    local loc=ItemLocation:CreateFromBagAndSlot(0,2)
    b:SetItemLocationCallback(function() return loc end)
    b:OnEvent(event,false,loc)
    b:OnEvent(event,true,ItemLocation:CreateFromBagAndSlot(0,1))
    T.eq(b.gainEnchantEffect,nil)
    b:OnEvent(event,true,loc)
    T.eq(b.gainEnchantEffect,45)
    finished(); resolved()
    T.eq(b.gainEnchantEffect,nil)
    T.eq(b.AugmentBorderAnimTexture:IsShown(),false)
    b:OnHide()
    T.eq(b:IsEventRegistered(event),false)
end)

for _,client in ipairs({"era","forever"}) do
    local label="speech command gaps: "..client.." "
    local function speech()
        local st=uisClient(client,H.uiSourceDir(client),{start=1})
        st.onUIFailure=function(path) error(path) end
        st.capi.set({voice={voices={{voiceID=7,name="One"},{voiceID=12,name="Two"}},rate=2,volume=50}})
        return st,TextToSpeechCommands
    end
    test(label.."command ranges and callback returns",function()
        local _,commands=speech()
        local c=CreateFromMixins(CAACommands)
        c:Init()
        local count,max=0,2
        c:AddCommand("TeSt",function(cmd,arg)
            count=count+1
            return cmd:GetCommands()==c,arg,cmd.option
        end,55,nil,nil,nil,nil,function() return -1,max end,true)
        local entry=c:GetCommand("test")
        T.ok(entry and c:GetCommands().test==entry)
        T.eq(commands:GetCommand("test"),nil)
        T.same({c:GetArguments("Test A  B")},{"test","a  b"})
        for _,s in ipairs({"3","-2","bad",""}) do
            local cmd,success=c:EvaluateTextToSpeechCommand("TEST "..s)
            T.eq(cmd,entry); T.eq(success,false)
        end
        max=3
        local cmd,success,arg,option=c:EvaluateTextToSpeechCommand("Test 3")
        T.eq(cmd,entry); T.eq(success,true); T.eq(arg,"3"); T.eq(option,55); T.eq(count,1)
        c:Init()
        T.eq(select(2,c:EvaluateTextToSpeechCommand("test 1")),false)
    end)
    test(label.."usage and queued confirmation",function()
        local st,c=speech()
        local shown={}
        C_TTSSettings.SetChatTypeEnabled("SYSTEM",true)
        H.stub(DEFAULT_CHAT_FRAME,"AddMessage",function(_,text)
            T.eq(C_TTSSettings.GetChatTypeEnabled("SYSTEM"),false)
            shown[#shown+1]=text
        end)
        c:Init()
        c:SetHelpOverviewText("Overview","Info:[x]")
        c:AddCommand("z",nil,nil,"last")
        c:AddCommand("a",nil,nil,"[%s %s]","alpha",-2,3,nil,nil,"extra %s %s")
        local display,narrated=c:GetCommandHelpText(c:GetCommand("a"))
        if client=="forever" then
            T.eq(#display,2)
            narrated=display[1].narratedText
            display=display[1].displayText
        end
        T.eq(display,"a [-2 3]")
        T.eq(narrated,"alpha ["..TEXTTOSPEECH_NEGATIVE_QUANTITY_FORMAT:format(2).." 3]")
        c:ShowHelp("missing")
        T.eq(shown[1],"Overview"); T.eq(shown[2],display); T.eq(shown[#shown],"z - last")
        T.eq(C_TTSSettings.GetChatTypeEnabled("SYSTEM"),true)
        st.advance(.125)
        T.eq(#(st.capi.get().voice.requests or {}),0)
        st.advance(.125)
        local r=st.capi.get().voice.requests[1]
        T.eq(r.text,(client=="era" and "Info:[x]" or "Info: [x]")..". "..narrated..
            (client=="era" and "" or ". alpha extra "..TEXTTOSPEECH_NEGATIVE_QUANTITY_FORMAT:format(2).." 3")..". z - last")
        T.eq(r.voiceID,7); T.eq(c.queuedNarration,nil)
    end)
    test(label.."observer filters duplicates and cooldown bypasses queue",function()
        local st=speech()
        local frame,id=DEFAULT_CHAT_FRAME,ChatTypeInfo.SYSTEM.id
        SetCVar("textToSpeech",true)
        C_TTSSettings.SetChatTypeEnabled("SYSTEM",false)
        TextToSpeechFrame_AddMessageObserver(frame,"Muted",nil,nil,nil,id)
        C_TTSSettings.SetChatTypeEnabled("SYSTEM",true)
        TextToSpeechFrame_AddMessageObserver(frame,"Test",nil,nil,nil,id)
        TextToSpeechFrame_PlayMessage(frame,"Prefix Test",id)
        TextToSpeechFrame_PlayCooldownAlertMessage(nil,"Alert",true)
        local requests=st.capi.get().voice.requests
        T.eq(requests[1].text,"Test")
        T.eq(requests[2].text,"Alert"); T.eq(requests[2].overlap,true)
        TextToSpeechFrame_OnEvent(frame,"VOICE_CHAT_TTS_PLAYBACK_FINISHED")
        T.eq(#st.capi.get().voice.requests,2)
        st.advance(.25)
        TextToSpeechFrame_PlayMessage(frame,"Test",id)
        T.eq(st.capi.get().voice.requests[3].text,"Test")
    end)
    test(label.."chat toggles and alternate voice selection",function()
        local st,c=speech()
        local function run(cmd) return select(2,c:EvaluateTextToSpeechCommand(cmd)) end
        T.eq(run(SLASH_TEXTTOSPEECH_SAY),true)
        T.eq(TextToSpeechFrame_GetChatTypeEnabled("SAY"),true)
        T.eq(run(SLASH_TEXTTOSPEECH_ALTSYSTEMVOICE),true)
        T.eq(run(SLASH_TEXTTOSPEECH_ALTVOICE.." 99"),false)
        T.eq(run(SLASH_TEXTTOSPEECH_ALTVOICE.." 12"),true)
        local kind=Enum.TtsVoiceType.Alternate
        T.eq(TextToSpeech_IsSelectedVoice({voiceID=12},kind),true)
        c:SpeakConfirmationSkipQueue("Shown","Spoken")
        T.eq(st.capi.get().voice.requests[1].voiceID,12)
        T.eq(TextToSpeech_SetVoice("",kind).voiceID,7)
        T.eq(TextToSpeechFrame_ToggleChannelEnabled({name="Trade"}),true)
        T.eq(C_TTSSettings.GetChannelEnabled({name="Trade"}),true)
    end)
end

test("area highlight gaps: forever pulse loops stop and reused pins switch to ring",function()
    local st=uisClient("forever",H.uiSourceDir("forever"),{start=1})
    st.onUIFailure=function(path) error(path) end
    local pin=CreateFrame("Frame",nil,UIParent)
    pin.BountyRing=pin:CreateTexture()
    local icon=pin:CreateTexture()
    icon:SetSize(16,20)
    local mode=MapPinHighlightAnimType.BackgroundPulse
    function pin:GetHighlightAnimType() return mode end
    local kind=MapPinHighlightType
    MapPinHighlight_CheckHighlightPin(kind.ImportantHubQuestHighlight,pin,icon,{backgroundPadding=20})
    local h=rawget(pin,"AnimatedHighlight")
    T.eq(h.textureKit,"dreamsurge")
    T.eq(pin.BountyRing:IsShown(),false)
    T.eq(h.BackHighlight:GetParent(),pin)
    T.same({h.BackHighlight:GetSize()},{36,40})
    T.eq(h.PulseBackground:IsPlaying(),true)
    for i=1,5 do h.PulseBackground:GetScript("OnLoop")(h.PulseBackground) end
    T.eq(h.pulseCount,5)
    T.eq(h.PulseBackground:IsPlaying(),false)
    T.eq(h.BackHighlight:IsShown(),false)
    mode=MapPinHighlightAnimType.ExpandAndFade
    icon:SetTexture(123)
    MapPinHighlight_CheckHighlightPin(kind.SupertrackedHighlight,pin,icon)
    T.eq(pin.AnimatedHighlight,h)
    T.eq(h.textureKit,"callings")
    T.eq(h.ExpandAndFade:IsPlaying(),true)
    T.eq(h.BackHighlight:GetTexture(),123)
    MapPinHighlight_CheckHighlightPin(kind.BountyRing,pin,icon)
    T.eq(pin.BountyRing:IsShown(),true)
    T.eq(h:IsShown(),false)
    T.eq(h.TopHighlight:IsShown(),false)
end)

test("area highlight gaps: forever legend events carry the pin only on enter",function()
    local st=uisClient("forever",H.uiSourceDir("forever"),{start=1})
    st.onUIFailure=function(path) error(path) end
    local pin,seen=CreateFromMixins(LegendHighlightablePoiPinMixin),{}
    for _,key in ipairs({"MapLegendPinOnEnter","MapLegendPinOnLeave"}) do
        EventRegistry:RegisterCallback(key,function(_,v) seen[#seen+1]={key,v} end,pin)
    end
    pin:OnLegendPinMouseEnter()
    pin:OnLegendPinMouseLeave()
    T.eq(#seen,2)
    T.eq(seen[1][1],"MapLegendPinOnEnter")
    T.eq(seen[1][2],pin)
    T.same(seen[2],{"MapLegendPinOnLeave"})
end)

for _,client in ipairs({"era","forever"}) do
    local label="social command gaps: "..client.." "
    local function setup()
        local st=uisClient(client,H.uiSourceDir(client),{start=1})
        st.onUIFailure=function(path) error(path) end
        st.character.state().social={friends={}}
        return st.character.state().social
    end
    test(label.."who alias uses the client panel and bounded zone query",function()
        setup()
        H.stub(_G,"UnitLevel",function() return 2 end)
        H.stub(_G,"GetMaxPlayerLevel",function() return 4 end)
        H.stub(_G,client=="era" and "GetRealZoneText" or "GetAreaText",function() return "Valley" end)
        H.stub(Kiosk,"IsEnabled",function() return false end)
        local frame=client=="era" and FriendsFrame or LFGParentFrame
        T.eq(frame:IsShown(),false)
        local query
        H.stub(C_FriendList,"SendWho",function(...) query={...} end)
        H.stub(_G,"SLASH_WHO1","/testwho")
        ChatFrameUtil.ImportAllListsToHash()
        hash_SlashCmdList["/TESTWHO"]("")
        T.eq(frame.selectedTab,client=="era" and 2 or 3)
        T.same(query,{WHO_TAG_ZONE..'"Valley" 1-4',Enum.SocialWhoOrigin.Chat})
        T.eq(WhoFrameEditBox:GetText(),query[1])
        H.stub(Kiosk,"IsEnabled",function() return true end)
        SlashCmdList.WHO("other")
        T.eq(WhoFrameEditBox:GetText(),WHO_TAG_ZONE..'"Valley" 1-4')
    end)
    test(label.."friend notes, toggle, disabled and legacy guards",function()
        local social=setup()
        SlashCmdList.FRIENDS(" Scout   raid lead")
        T.eq(C_FriendList.GetNumFriends(),1)
        T.eq(C_FriendList.GetFriendInfoByIndex(1).notes,"raid lead")
        social.legacyFriends=false
        SlashCmdList.REMOVEFRIEND("Scout")
        T.eq(C_FriendList.GetNumFriends(),client=="era" and 0 or 1)
        social.legacyFriends=true
        SlashCmdList.FRIENDS("Scout")
        T.eq(C_FriendList.GetNumFriends(),client=="era" and 1 or 0)
        H.stub(C_GameRules,"IsGameRuleActive",function() return true end)
        SlashCmdList.FRIENDS("Other")
        T.eq(C_FriendList.GetNumFriends(),client=="era" and 1 or 0)
    end)
    test(label.."channel registration, arguments and byte limits",function()
        setup()
        local log={}
        local function record(...) log[#log+1]={...} end
        H.stub(_G,"JoinPermanentChannel",function(...) record(...);return 7,"Party" end)
        H.stub(DEFAULT_CHAT_FRAME,"channelList",{"Local"})
        H.stub(DEFAULT_CHAT_FRAME,"zoneChannelList",{1})
        SlashCmdList.JOIN(" Team  two words")
        T.same(log[1],{"Team","two words",DEFAULT_CHAT_FRAME:GetID(),1})
        T.same(DEFAULT_CHAT_FRAME.channelList,{"Local","Party"})
        T.same(DEFAULT_CHAT_FRAME.zoneChannelList,{1,7})
        H.stub(_G,"DisplayChannelOwner",record)
        H.stub(_G,"SetChannelOwner",record)
        H.stub(ChatFrameUtil,"DisplayUsageError",record)
        SlashCmdList.CHAT_OWNER("Team")
        SlashCmdList.CHAT_OWNER("Team Scout")
        T.same(log[2],{"Team"})
        T.same(log[3],{"Team","Scout"})
        for key,api in pairs({MODERATOR="Moderator",UNMODERATOR="Unmoderator",KICK="Kick",BAN="Ban",UNBAN="Unban",CINVITE="Invite"}) do
            H.stub(_G,"Channel"..api,record)
            local f=SlashCmdList["CHAT_"..key]
            local n=#log
            f("")
            f("Team Scout")
            f("Team "..string.rep("x",Constants.ChatFrameConstants.MaxCharacterNameBytes+1))
            T.same(log[n+1],{"Team","Scout"})
            T.same(log[n+2],{ERR_NAME_TOO_LONG2})
        end
    end)
    test(label.."target, ready check and roll boundaries",function()
        setup()
        local log={}
        local function record(...) log[#log+1]={...} end
        H.stub(_G,"UnitIsHumanPlayer",function() return false end)
        H.stub(_G,"GetUnitName",function() return "Scout" end)
        if client=="era" then H.stub(_G,"InviteToGroup",record) else H.stub(C_PartyInfo,"InviteUnit",record) end
        SlashCmdList.INVITE("")
        T.eq(#log,client=="era" and 1 or 0)
        SlashCmdList.INVITE("Test")
        T.same(log[#log],{"Test"})
        H.stub(C_PartyInfo,"DoReadyCheck",record)
        H.stub(_G,"UnitIsGroupLeader",function() return false end)
        H.stub(_G,"UnitIsGroupAssistant",function() return false end)
        local n=#log
        SlashCmdList.READYCHECK("")
        T.eq(#log,n)
        H.stub(_G,"UnitIsGroupAssistant",function() return true end)
        SlashCmdList.READYCHECK("")
        T.eq(#log,n+1)
        H.stub(_G,"RandomRoll",record)
        SlashCmdList.RANDOM("")
        SlashCmdList.RANDOM("20")
        SlashCmdList.RANDOM(" 2-30")
        T.same(log[n+2],{"1","100"})
        T.same(log[n+3],{"1","20"})
        T.same(log[n+4],{"2","30"})
        H.stub(C_PartyInfo,"DoCountdown",record)
        SlashCmdList.COUNTDOWN("8")
        SlashCmdList.COUNTDOWN("3601")
        T.same(log[#log],{8})
    end)
    test(label.."channel and reply destinations, rated AFK confirmation",function()
        setup()
        local log={}
        H.stub(C_ChatInfo,"SendChatMessage",function(...) log[#log+1]={...} end)
        H.stub(ChatFrameUtil,"GetLastTellTarget",function() return "Scout" end)
        H.stub(ChatFrameUtil,"SubstituteChatMessageBeforeSend",function(msg) return msg.."!" end)
        local box={languageID=2,GetChannelTarget=function() return 4 end}
        SlashCmdList.REPLY("hi",box)
        SlashCmdList.CHANNEL("ok",box)
        SlashCmdList.CHAT_DND("busy")
        if client=="forever" then
            H.stub(C_PvP,"IsInRatedMatchWithDeserterPenalty",function() return true end)
            H.stub(_G,"ConfirmOrLeaveBattlefield",function() log[#log+1]={"confirm"} end)
        end
        SlashCmdList.CHAT_AFK("away")
        T.same(log,{{"hi!","WHISPER",2,"Scout"},{"ok!","CHANNEL",2,4},{"busy","DND"},
            client=="era" and {"away","AFK"} or {"confirm"}})
    end)
end

for _,client in ipairs({"era","forever"}) do
    local label="social dialogs: "..client.." "
    local function setup()
        local st=uisClient(client,H.uiSourceDir(client),{start=1})
        st.onUIFailure=function(path) error(path) end
        local m={memberId=8,name="Scout",role=3,memberNote="Before"}
        local club={clubId=12,name="Group",clubType=Enum.ClubType.Character,members={m},
            privileges={canSetOtherMemberNote=true,kickableRoleIds={3}}}
        st.character.state().social={clubsEnabled=true,clubs={club},friends={{name="Scout",notes="Old"}},
            bnet={{bnetAccountID=27,note="Prior"}}}
        return {clubInfo=club,clubMemberInfo=m,clubPrivileges=club.privileges},st
    end
    local function press(d,event)
        local box=d:GetEditBox()
        box:GetScript(event)(box)
    end
    test(label.."community note commits on Enter, Escape leaves stored text intact",function()
        local c=setup()
        local button=UnitPopupCommunitiesMemberNoteButtonMixin
        button:OnClick(c)
        local d=StaticPopup_FindVisible("SET_COMMUNITY_MEMBER_NOTE")
        T.ok(d:GetButton1():IsShown() and d:GetEditBox():IsShown())
        T.eq(d:GetEditBoxText(),"Before")
        d:GetEditBox():SetText("After")
        press(d,"OnEnterPressed")
        T.eq(d:IsShown(),false)
        T.eq(C_Club.GetMemberInfo(12,8).memberNote,"After")
        button:OnClick(c)
        T.eq(d:GetEditBoxText(),"After")
        d:GetEditBox():SetText("Discard")
        press(d,"OnEscapePressed")
        T.eq(d:IsShown(),false); T.eq(d:GetEditBoxText(),"")
        T.eq(C_Club.GetMemberInfo(12,8).memberNote,"After")
    end)
    test(label.."member removal requires confirmation and carries club identity",function()
        local c=setup()
        local b=UnitPopupCommunitiesKickFriendButtonMixin
        b:OnClick(c)
        local d=StaticPopup_FindVisible("CONFIRM_REMOVE_COMMUNITY_MEMBER")
        T.ok(d:GetText():find("Scout",1,true))
        d:GetButton2():Click()
        T.ok(C_Club.GetMemberInfo(12,8))
        b:OnClick(c)
        d:GetButton1():Click()
        T.eq(C_Club.GetMemberInfo(12,8),nil)
    end)
    test(label.."friend and Battle.net notes use separate keys when reusing a dialog",function()
        setup()
        local a,b=UnitPopupSetNoteButtonMixin,UnitPopupSetBNetNoteButtonMixin
        local context={friendsList=true,name="Scout",bnetIDAccount=27}
        T.eq(a:CanShow({}),false); T.ok(b:CanShow(context))
        a:OnClick(context)
        local d=StaticPopup_FindVisible("SET_FRIENDNOTE")
        T.eq(d:GetEditBoxText(),"Old")
        d:GetEditBox():SetText("Updated")
        d:GetButton1():Click()
        T.eq(C_FriendList.GetFriendInfo("Scout").notes,"Updated")
        b:OnClick(context)
        T.eq(d.which,"SET_BNFRIENDNOTE"); T.eq(d:GetEditBoxText(),"Prior")
        d:GetEditBox():SetText("Second")
        press(d,"OnEnterPressed")
        T.eq(C_BattleNet.GetAccountInfoByID(27).note,"Second")
        T.eq(C_FriendList.GetFriendInfo("Scout").notes,"Updated")
    end)
    test(label.."removal menus modify only the confirmed friend list",function()
        setup()
        local context={name="Scout",friendsList=true,accountInfo={accountName="Test",bnetAccountID=27,isBattleTagFriend=true}}
        local wow,bn=UnitPopupRemoveFriendButtonMixin,UnitPopupRemoveBnetFriendButtonMixin
        T.ok(wow:CanShow(context) and bn:CanShow(context))
        wow:OnClick(context)
        local d=StaticPopup_FindVisible("CONFIRM_REMOVE_WOW_FRIEND")
        d:GetButton2():Click()
        T.eq(C_FriendList.GetNumFriends(),1)
        wow:OnClick(context)
        d:GetButton1():Click()
        T.eq(C_FriendList.GetNumFriends(),0)
        T.eq(BNGetNumFriends(),1)
        bn:OnClick(context)
        T.eq(d.which,"CONFIRM_REMOVE_BN_FRIEND")
        T.ok(d:GetText():find("Test",1,true))
        d:GetButton1():Click()
        T.eq(BNGetNumFriends(),0)
    end)
    test(label.."party invitations lock decline briefly and release it on the clock",function()
        local _,st=setup()
        local accepted,declined=0,0
        H.stub(_G,"AcceptGroup",function() accepted=accepted+1 end)
        H.stub(_G,"DeclineGroup",function() declined=declined+1 end)
        local d=StaticPopup_Show("PARTY_INVITE","Join")
        T.eq(d:GetButton2():IsEnabled(),false)
        st.advance(.5)
        T.ok(d:GetButton2():IsEnabled())
        T.eq(d:GetButton2():GetText(),DECLINE)
        d:GetButton1():Click()
        T.eq(accepted,1); T.eq(declined,0)
        d=StaticPopup_Show("PARTY_INVITE","Join")
        d:Hide()
        T.eq(declined,1)
    end)
    test(label.."guild actions and duel callbacks retain their arguments",function()
        setup()
        local seen={}
        for _,key in ipairs({"SetLeader","Promote","Demote"}) do
            H.stub(C_GuildInfo,key,function(name) seen[#seen+1]=key..name end)
        end
        H.stub(_G,"AcceptDuel",function() seen[#seen+1]="yes" end)
        H.stub(_G,"CancelDuel",function() seen[#seen+1]="no" end)
        for _,key in ipairs({"CONFIRM_GUILD_PROMOTE","GUILD_PROMOTE_CONFIRM","GUILD_DEMOTE_CONFIRM"}) do
            StaticPopup_Show(key,"Scout",nil,"Scout"):GetButton1():Click()
        end
        StaticPopup_Show("DUEL_REQUESTED","Scout"):GetButton2():Click()
        StaticPopup_Show("DUEL_REQUESTED","Scout"):GetButton1():Click()
        T.same(seen,{"SetLeaderScout","PromoteScout","DemoteScout","no","yes"})
    end)
    test(label.."guild and club invitations reuse the editor and resolve candidates",function()
        local c=setup()
        local seen
        H.stub(C_GuildInfo,"Invite",function(name) seen=name end)
        H.stub(C_Club,"GetClubInfo",function() return c.clubInfo end)
        H.stub(C_Club,"GetClubCapacity",function() return 10 end)
        H.stub(C_Club,"GetInvitationCandidates",function() return {{name="Guest",memberId=21}} end)
        H.stub(C_Club,"SendInvitation",function(...) seen={...} end)
        local data={clubId=12}
        local d=StaticPopup_Show("ADD_GUILDMEMBER",nil,nil,data)
        d:GetEditBox():SetText("Scout")
        press(d,"OnEnterPressed")
        T.eq(seen,"Scout")
        c.clubInfo.clubType=Enum.ClubType.BattleNet
        d=StaticPopup_Show("INVITE_COMMUNITY_MEMBER",nil,nil,data)
        d:GetEditBox():SetText("Guest")
        press(d,"OnEnterPressed")
        T.same(seen,{12,21})
        if client=="forever" then
            c.clubInfo.memberCount=10
            d=StaticPopup_Show("INVITE_COMMUNITY_MEMBER",nil,nil,data)
            T.eq(d:GetButton1():IsEnabled(),false)
            d:Hide()
            T.eq(d:GetButton1():GetScript("OnEnter"),nil)
        else
            H.stub(C_PartyInfo,"InviteUnit",function(name) seen=name end)
            d=StaticPopup_Show("ADD_RAIDMEMBER")
            d:GetEditBox():SetText("Scout")
            d:GetButton1():Click()
            T.eq(seen,"Scout")
        end
    end)
    test(label.."invite link uses the selected stream and resets on reuse",function()
        local c=setup()
        c.clubInfo.clubType=Enum.ClubType.BattleNet
        local seen={}
        H.stub(C_Club,"GetClubInfo",function() return c.clubInfo end)
        H.stub(CommunitiesTicketManagerDialog,"SetClubId",function(_,id) seen[1]=id end)
        H.stub(CommunitiesTicketManagerDialog,"SetStreamId",function(_,id) seen[2]=id end)
        local d=StaticPopup_Show("INVITE_COMMUNITY_MEMBER_WITH_INVITE_LINK",nil,nil,{clubId=12,streamId=42})
        T.ok(d.ExtraButton:IsShown())
        T.eq(d.ExtraButton:GetText(),INVITE_COMMUNITY_MEMBER_POPUP_OPEN_INVITE_MANAGER)
        d.ExtraButton:Click()
        T.same(seen,{12,42})
        T.eq(d:IsShown(),false)
        T.eq(StaticPopup_Show("ADD_IGNORE").ExtraButton:IsShown(),false)
    end)
    test(label.."guild notes distinguish public and officer fields",function()
        setup()
        local seen
        H.stub(C_GuildInfo,"SetNote",function(...) seen={...} end)
        for i,key in ipairs({"SET_GUILDPLAYERNOTE","SET_GUILDOFFICERNOTE","SET_GUILD_COMMUNITIY_NOTE"}) do
            local d=StaticPopup_Show(key,"Scout",nil,{guid="Player-1",currentNote="Before",isPublic=false})
            T.eq(d:GetEditBoxText(),"Before")
            d:GetEditBox():SetText("Ready")
            if i==2 then press(d,"OnEnterPressed") else d:GetButton1():Click() end
            T.same(seen,{"Player-1","Ready",i==1})
        end
    end)
    test(label.."channel input, friend addition and gossip codes retain call arguments",function()
        setup()
        local seen
        local function capture(...) seen={...} end
        H.stub(_G,"ChannelInvite",capture)
        H.stub(_G,"SetChannelPassword",capture)
        H.stub(C_FriendList,"AddFriend",capture)
        H.stub(C_GossipInfo,"SelectOption",capture)
        for i,key in ipairs({"CHANNEL_INVITE","CHANNEL_PASSWORD","ADD_FRIEND","GOSSIP_ENTER_CODE","GOSSIP_ENTER_CODE"}) do
            local d=StaticPopup_Show(key,"Group",nil,7)
            d:GetEditBox():SetText("Text")
            if i%2==1 then press(d,"OnEnterPressed") else d:GetButton1():Click() end
            T.eq(d:IsShown(),false)
            if i==3 then T.same(seen,{"Text"})
            elseif i==4 then T.same(seen,{7,"Text",true})
            else T.same(seen,{7,"Text"}) end
        end
    end)
end

for _,client in ipairs({"era","forever"}) do
    local label="social menu gaps: "..client.." "
    local function setup()
        local st=uisClient(client,H.uiSourceDir(client))
        st.onUIFailure=function(path) error(path) end
        local role=Enum.ClubRoleIdentifier
        local ctx={clubInfo={clubId=42,clubType=Enum.ClubType.Character},
            clubMemberInfo={memberId=7,name="Scout",role=role.Member},
            clubPrivileges={kickableRoleIds={role.Member},canSetOtherMemberNote=true},
            clubAssignableRoles={role.Leader,role.Moderator}}
        return st,ctx,role
    end
    test(label.."zero activity group excludes children already in the tree",function()
        local st=setup()
        st.character.state().lfg={activities={
            [1]={categoryID=2,groupFinderActivityGroupID=3,minLevelSuggestion=12,mapID=4},
            [2]={categoryID=2},[3]={categoryID=2,groupFinderActivityGroupID=0},[4]={categoryID=5}}}
        T.same(C_LFGList.GetAvailableActivities(2),{1,2,3})
        T.same(C_LFGList.GetAvailableActivities(2,3),{1})
        T.same(C_LFGList.GetAvailableActivities(2,0),{2,3})
        local a=C_LFGList.GetActivityInfoTable(1)
        T.eq(a.minLevelSuggestion,12); T.eq(a.mapID,4)
        T.eq(a.maxLevelSuggestion,0)
        T.eq(a.filters,0); T.eq(a.isHeroicActivity,false)
        T.eq(a.isNormalActivity,false); T.eq(a.useDungeonRoleExpectations,false)
        T.eq(a.difficultyID,0); T.eq(a.redirectedDifficultyID,0)
    end)
    test(label.."group listing keeps current and saved role choices separate on read",function()
        local st=setup()
        local api=C_LFGListRoles
        local state=st.character.state()
        local fallback
        H.stub(st,"onDefault",function(name) fallback=name end)
        T.same(api.GetRoles(),{tank=false,healer=false,dps=false})
        T.eq(fallback,"C_LFGListRoles.GetRoles")
        local choice={tank=true,healer=true,dps=true}
        T.eq(api.SetRoles(choice,true),false)
        T.eq(fallback,"C_LFGListRoles.SetRoles")
        state.lfg={selectedRoles=false,savedRoles=false}
        T.eq(select("#",api.GetRoles()),0)
        T.eq(select("#",api.GetSavedRoles()),0)
        state.lfg={roles={tank=true,healer=false,damage=true},
            savedRoles={tank=true,healer=false,dps=false},selectedRoles={tank=false,healer=true,dps=false}}
        T.ok(api.GetSavedRoles().tank and api.GetRoles().healer)
        local events={}
        H.stub(st,"fireEvent",function(event) events[#events+1]=event end)
        T.ok(api.SetRoles(choice,true))
        choice.tank=false
        local saved=api.GetSavedRoles()
        T.same(saved,{tank=true,healer=false,dps=true})
        saved.dps=false
        T.ok(api.GetRoles().dps and api.GetSavedRoles().dps)
        T.same(events,{"LFG_LIST_ROLE_UPDATE"})
        T.ok(api.SetRoles(api.GetRoles()))
        T.eq(#events,1)
        T.eq(api.SetRoles({tank=true}),false)
        T.eq(api.SetRoles({tank=false,healer=true,dps=false},true),false)
        T.same(api.GetRoles(),{tank=true,healer=false,dps=true})
        T.eq(#events,1)
    end)
    test(label.."stock panel title and control methods load without guessed children",function()
        local st=setup()
        local start=#(st.frames.guessedKeysList or {})
        local f=CommunitiesFrame
        for i=start+1,#(st.frames.guessedKeysList or {}) do error(st.frames.guessedKeysList[i]) end
        T.eq(f:GetTitleText():GetText(),COMMUNITIES_FRAME_TITLE)
        local controls=f.CommunitiesControlFrame
        T.eq(controls:GetCommunitiesFrame(),f)
        T.eq(controls:GetScript("OnShow"),controls.OnShow)
        controls:Show()
        controls:Update()
        T.eq(controls.CommunitiesSettingsButton:IsShown(),false)
    end)
    test(label.."role menu assigns only the selected member and closes",function()
        local _,c,role=setup()
        local menu=UnitPopupCommunitiesRoleButtonMixin
        T.ok(menu:CanShow(c))
        local seen
        H.stub(C_Club,"AssignMemberRole",function(...) seen={...} end)
        local entries=menu:GetEntries()
        for i,key in ipairs({"Owner","Leader","Moderator","Member"}) do
            local e=entries[i]
            T.eq(e:GetRoleIdentifier(),role[key])
            T.eq(e:IsChecked(c),i==4)
            T.eq(e:CanShow(c),i==2 or i==3)
        end
        T.eq(entries[3]:OnClick(c),MenuResponse.Close)
        T.same(seen,{42,7,role.Moderator})
        c.clubAssignableRoles={}
        T.eq(menu:CanShow(c),false)
    end)
    test(label.."notes, removal and owner departure keep confirmation boundaries",function()
        local _,c,role=setup()
        local note,kick,leave=UnitPopupCommunitiesMemberNoteButtonMixin,UnitPopupCommunitiesKickFriendButtonMixin,UnitPopupCommunitiesLeaveButtonMixin
        local popup,warning
        H.stub(_G,"StaticPopup_Show",function(which,name,_,data) popup={which,name,data} end)
        H.stub(_G,"GetCurrentRegionName",function() return "US" end)
        H.stub(UIErrorsFrame,"AddMessage",function(_,text) warning=text end)
        T.ok(note:CanShow(c) and kick:CanShow(c))
        note:OnClick(c)
        T.same(popup,{"SET_COMMUNITY_MEMBER_NOTE","Scout",{clubId=42,memberId=7}})
        kick:OnClick(c)
        T.same(popup[3],{clubType=c.clubInfo.clubType,clubId=42,memberId=7,name="Scout"})
        c.clubMemberInfo.isSelf=true
        T.ok(not note:CanShow(c) and not kick:CanShow(c) and leave:CanShow(c))
        local members={7,8}
        H.stub(C_Club,"GetClubMembers",function() return members end)
        leave:OnClick(c); T.eq(popup[1],"CONFIRM_LEAVE_COMMUNITY")
        c.clubMemberInfo.role=role.Owner
        popup=nil
        leave:OnClick(c)
        T.eq(popup,nil); T.eq(warning,COMMUNITIES_LIST_TRANSFER_OWNERSHIP_FIRST)
        members[2]=nil
        leave:OnClick(c); T.eq(popup[1],"CONFIRM_LEAVE_AND_DESTROY_COMMUNITY")
    end)
    test(label.."guild menu uses client identity and confirmation arguments",function()
        local _,c=setup()
        local promote,leave,settings=UnitPopupGuildPromoteButtonMixin,UnitPopupGuildGuildsLeaveButtonMixin,UnitPopupGuildSettingButtonMixin
        local leader,popup=true
        H.stub(_G,"IsGuildLeader",function() return leader end)
        H.stub(_G,"StaticPopup_Show",function(...) popup={...} end)
        H.stub(_G,"GetGuildInfo",function() return "Test Guild" end)
        H.stub(_G,"UnitFullName",function() return "Scout","Realm" end)
        c.name="Scout"
        c[client=="era" and "server" or "surname"]="Realm"
        c.clubMemberInfo.isSelf=true
        T.ok(settings:CanShow(c))
        T.eq(promote:CanShow(c),false)
        T.eq(leave:CanShow(c),false)
        c.name="Member"
        T.ok(promote:CanShow(c))
        promote:OnClick(c)
        T.eq(popup[1],"CONFIRM_GUILD_PROMOTE")
        T.eq(popup[2],UnitPopupSharedUtil.GetFullPlayerName(c))
        T.eq(popup[4],popup[2])
        leader=false
        T.ok(leave:CanShow(c))
        T.eq(promote:CanShow(c),false)
        leave:OnClick(c)
        T.same(popup,{"CONFIRM_GUILD_LEAVE","Test Guild"})
    end)
    test(label.."community favorites and notifications use the selected club",function()
        local _,c=setup()
        local fav=UnitPopupCommunitiesFavoriteButtonMixin
        local seen
        H.stub(CommunitiesFrame.CommunitiesList,"SetFavorite",function(_,...) seen={...} end)
        H.stub(CommunitiesFrame,"ShowNotificationSettingsDialog",function(_,id) seen=id end)
        T.eq(fav:GetText(c),COMMUNITIES_LIST_DROP_DOWN_FAVORITE)
        fav:OnClick(c); T.same(seen,{42,true})
        c.clubInfo.favoriteTimeStamp=0
        T.eq(fav:GetText(c),COMMUNITIES_LIST_DROP_DOWN_UNFAVORITE)
        fav:OnClick(c); T.same(seen,{42,false})
        UnitPopupCommunityNotificationButtonMixin:OnClick(c); T.eq(seen,42)
    end)
    test(label.."invite stream selection, settings rights and message deletion",function()
        local _,c=setup()
        local invite,settings,delete=UnitPopupCommunityInviteButtonMixin,UnitPopupCommunitiesSettingButtonMixin,UnitPopupDeleteCommunityMessageButtonMixin
        local rights={canSendInvitation=true,canSetAvatar=true,canDestroyOwnMessage=true}
        local streams={{streamId=2},{streamId=4,streamType=Enum.ClubStreamType.General}}
        local seen
        H.stub(C_Club,"GetClubPrivileges",function() return rights end)
        H.stub(C_Club,"GetStreams",function() return streams end)
        H.stub(CommunitiesUtil,"OpenInviteDialog",function(...) seen={...} end)
        T.ok(invite:CanShow(c) and settings:CanShow(c))
        invite:OnClick(c); T.same(seen,{42,4})
        streams[2]=nil
        invite:OnClick(c); T.same(seen,{42,2})
        UnitPopupGuildInviteButtonMixin:OnClick(c)
        T.same(seen,{42,streams[1]})
        T.eq(delete:CanShow(c),false)
        c.communityClubID,c.communityStreamID,c.communityEpoch,c.communityPosition=42,2,3,4
        local message={author={isSelf=false}}
        H.stub(C_Club,"GetMessageInfo",function() return message end)
        H.stub(C_Club,"DestroyMessage",function(...) seen={...} end)
        T.eq(delete:CanShow(c),false)
        message.author.isSelf=true
        T.ok(delete:CanShow(c))
        delete:OnClick(c); T.same(seen,{42,2,{epoch=3,position=4}})
        message.destroyed=true
        T.eq(delete:CanShow(c),false)
    end)
end

for _,client in ipairs({"era","forever"}) do
    local label="script animation gaps: "..client.." "
    local function region()
        local st=uisClient(client,H.uiSourceDir(client),{start=0})
        st.onUIFailure=function(path) error(path) end
        local f=CreateFrame("Frame",nil,UIParent)
        f:SetPoint("CENTER",UIParent,"CENTER",3,5)
        return st,f,ScriptAnimationUtil
    end
    test(label.."curve endpoints, overshoot and offset targets",function()
        region()
        local e=EasingUtil
        for i,key in ipairs({"Quadratic","Cubic","Quartic","Quintic"}) do
            local half=.5^(i+1)
            T.eq(e["In"..key](.5),half)
            T.eq(e["Out"..key](.5),1-half)
            T.eq(e["InOut"..key](.25),half/2)
            T.eq(e["InOut"..key](.75),1-half/2)
        end
        T.eq(e.InExponential(0),0); T.eq(e.OutExponential(1),1)
        T.eq(e.InExponential(.5),1/32); T.eq(e.OutExponential(.5),31/32)
        for _,t in ipairs({0,.5,1}) do T.eq(e.InOutExponential(t),t) end
        T.eq(e.InOutExponential(.25),1/64); T.eq(e.InOutExponential(.75),63/64)
        T.ok(e.InBack(.3)<0 and e.OutBack(.7)>1)
        local a=CreateFromMixins(PointsOffsetAnimationMixin)
        function a:GetSmoothProgress() return .5 end
        function a:GetTarget() return self end
        function a:SetPointsOffset(x,y) self.xy={x,y} end
        a:SetOffsetFrom(2,8); a:SetOffsetTo(10,-4)
        T.same({a:GetOffsetFrom()},{2,8}); T.same({a:GetOffsetTo()},{10,-4})
        a:SetCustomEasingFunction(e.InQuadratic)
        a:OnUpdate()
        T.same(a.xy,{4,5})
    end)
    test(label.."health loss postpones, resumes from displayed value and cancels on healing",function()
        local st,f=region()
        local loss=Mixin(CreateFrame("StatusBar",nil,f),AnimatedHealthLossMixin)
        loss:OnLoad()
        T.eq(loss.animationDuration,.25)
        T.eq(loss.animationStartDelay,.1)
        loss:SetUnitHealthBar("player",f)
        T.eq(f.AnimatedLossBar,loss)
        T.same({loss:GetMinMaxValues()},{0,UnitHealthMax("player")})
        loss:SetStartDelay(.25); loss:SetPostponeDelay(.125); loss:SetPauseDelay(.25)
        loss:UpdateHealth(60,100)
        loss:UpdateHealth(40,60)
        st.advance(.375)
        T.same({loss:GetHealthLossAnimationData(40,100)},{100,0})
        st.advance(.125)
        loss:UpdateLossAnimation(40)
        T.eq(loss.animationCompletePercent,.5)
        loss:UpdateHealth(20,40)
        T.eq(loss.animationStartValue,70)
        st.advance(.125)
        loss:UpdateLossAnimation(20)
        T.eq(loss.animationCompletePercent,0)
        loss:UpdateHealth(69,20); T.ok(loss:IsShown())
        loss:UpdateHealth(70,69); T.eq(loss:IsShown(),false)
        T.eq(loss.animationStartTime,nil)
        loss:SetStartDelay(nil)
        loss:UpdateHealth(30,70)
        st.advance(.25)
        loss:UpdateLossAnimation(30)
        T.eq(loss:IsShown(),false)
        T.same({loss:GetHealthLossAnimationData(30,70)},{0,1})
    end)
    test(label.."global shakes ignore scripted strength and reject overlap",function()
        local st,f=region()
        SetCVar("ShakeStrengthUI","0")
        ShakeFrame(f,{{x=2,y=1},{x=3,y=1}},1,.25)
        local ticker=f.shakeTicker
        ShakeFrameRandom(f,1,1,.25)
        T.eq(f.shakeTicker,ticker)
        st.advance(.25)
        T.same({select(4,f:GetPoint())},{5,6})
        st.advance(.25)
        T.ok(ticker:IsCancelled())
        T.same({select(4,f:GetPoint())},{3,5})
        ShakeFrameRandom(f,1,1,.5)
        T.ok(f.shakeTicker~=ticker)
    end)
    test(label.."nested groups use shared time keys and independent target visibility",function()
        local st,f=region()
        local child=CreateFrame("Frame",nil,f)
        Mixin(f,AnimateWhileShownMixin)
        local a,b=f:CreateAnimationGroup(),child:CreateAnimationGroup()
        T.eq(f:GetAnimationGroups(),a)
        T.eq(child:GetAnimationGroups(),b)
        T.eq(type(a.PlaySynced),"nil")
        Mixin(b,SyncedAnimGroupMixin)
        b:CreateAnimation("Alpha"):SetDuration(2)
        b.syncKey="test"
        f:PlayAnims()
        T.ok(a:IsPlaying()); T.eq(b:GetElapsed(),0)
        st.advance(2.25)
        f:PlayAnims(); T.eq(b:GetElapsed(),.25)
        b:ClearSyncedStart(); b:PlaySynced(); T.eq(b:GetElapsed(),0)
        f:StopAnims(); T.ok(not a:IsPlaying() and not b:IsPlaying())
        Mixin(a,VisibleWhilePlayingAnimGroupMixin)
        a:Hide(); T.eq(f:IsShown(),false)
        a:Show(); T.ok(f:IsShown())
        Mixin(b,TargetsVisibleWhilePlayingAnimGroupMixin)
        function b:GetAnimations() return {GetTarget=function() return child end} end
        b:Hide(); T.eq(child:IsShown(),false); T.ok(f:IsShown())
        b:Show(); T.ok(child:IsShown())
    end)
    test(label.."numeric text retarget and snap",function()
        local _,f=region()
        local n=Mixin(f:CreateFontString(nil, nil, "GameFontNormal"),AnimatedNumericFontStringMixin)
        T.eq(n:GetAnimatedDurationTimeSec(),1)
        n:SetAnimatedDurationTimeSec(2)
        n:SetAnimatedValue(10); n:UpdateAnimatedValue(.1)
        T.eq(n:GetText(),"10")
        n:SetAnimatedValue(20); n:UpdateAnimatedValue(.5)
        T.eq(n:GetText(),"13")
        n:SetAnimatedValue(4.5); n:UpdateAnimatedValue(1)
        T.eq(n.currentAnimatedValue,8.5)
        n:SnapToTarget(); T.eq(n:GetText(),"5")
        T.eq(n.targetAnimatedValue,nil)
    end)
    test(label.."translation, lock contention, early finish and fade",function()
        local st,f,s=region()
        local calls={}
        local function done(frame) calls[#calls+1]=frame end
        local finish=s.StartScriptAnimation(f,s.GenerateEasedVariationCallback(EasingUtil.InQuadratic,8,-4,-1,1),.02,done)
        T.ok(s.IsScriptAnimationLockActive(f))
        s.StartScriptAnimationGeneric(f,error,1,.25,done)
        T.eq(#calls,1)
        st.advance(.01)
        T.same({select(4,f:GetPoint())},{5,4})
        T.eq(f:GetAlpha(),191/255)
        T.eq(f:GetScale(),1.25)
        finish()
        T.same({select(4,f:GetPoint())},{11,1})
        T.eq(calls[2],f)
        T.eq(s.IsScriptAnimationLockActive(f),false)
        f:SetAlpha(.8)
        s.StartFadeAnimation(f,.02,done)
        st.advance(.01); T.ok(math.abs(f:GetAlpha()-.4)<1e-9)
        st.advance(.01); T.eq(f:GetAlpha(),0)
        T.eq(#calls,3)
    end)
    test(label.."generic ticks, repeat cancellation and shake restore",function()
        local st,f,s=region()
        local samples={}
        local cancel=s.StartScriptAnimationGeneric(f,function(owner,t,d)
            T.eq(owner,f); samples[#samples+1]=t/d
        end,1,.25)
        st.advance(.25); cancel(); cancel()
        T.same(samples,{.25,1})
        SetCVar("ShakeStrengthUI","0.5")
        s.ShakeFrame(f,{{x=4,y=-2},{x=1,y=2}},1,.25)
        st.advance(.25)
        T.same({select(4,f:GetPoint())},{5,4})
        st.advance(.25)
        T.same({select(4,f:GetPoint())},{3,5})
        T.eq(s.IsScriptAnimationLockActive(f),false)
        local stop=s.ShakeFrameRandom(f,2,1,.25)
        T.ok(s.IsScriptAnimationLockActive(f))
        stop()
        T.eq(s.IsScriptAnimationLockActive(f),false)
    end)
end

for _, client in ipairs({ "era", "forever" }) do
    test("texture gaps: " .. client .. " group tracks distinct textures and checks current load state", function()
        local source = H.uiSourceDir(client)
        local st = uisClient(client, source)
        local group = CreateFromMixins(TextureLoadingGroupMixin)
        local function count()
            local n = 0
            for _, present in group:EnumerateTextures() do T.eq(present, true); n = n + 1 end
            return n
        end
        local ready, delayed = UIParent:CreateTexture(), UIParent:CreateTexture()
        local loaded = false
        delayed.IsObjectLoaded = function() return loaded end
        group:RemoveTexture(ready)
        T.eq(group:IsFullyLoaded(), true)
        T.eq(count(), 0)
        group:AddTexture(ready)
        group:AddTexture(delayed)
        group:AddTexture(ready)
        T.eq(count(), 2)
        T.eq(group:IsFullyLoaded(), false)
        loaded = true
        T.eq(group:IsFullyLoaded(), true)
        loaded = false
        group:RemoveTexture(delayed)
        T.eq(count(), 1)
        T.eq(group:IsFullyLoaded(), true)
        group:Reset()
        T.eq(group.textures, nil)
        T.eq(count(), 0)
        T.eq(st.installedFrom["TextureLoadingGroupMixin.IsFullyLoaded"], source and "blizzard-ui" or "fake_blizzard.lua")
    end)
    test("texture gaps: " .. client .. " role icons distinguish leader and no role", function()
        local source = H.uiSourceDir(client)
        local st = uisClient(client, source)
        local names = { GUIDE = "Leader", TANK = "Tank", HEALER = "Healer", DAMAGER = "DPS", NONE = "DPS" }
        local enum = { GUIDE = Constants.LFG_ROLEConstants.LFG_ROLE_NO_ROLE, TANK = Enum.LFGRole.Tank,
            HEALER = Enum.LFGRole.Healer, DAMAGER = Enum.LFGRole.Damage }
        for key, part in pairs(names) do
            local icon = "UI-LFG-RoleIcon-" .. part .. "-Micro"
            local base = "UI-LFG-RoleIcon-" .. part
            T.eq(GetIconForRole(key), base)
            T.eq(GetMicroIconForRole(key), icon .. "-GroupFinder")
            T.eq(TextureUtil.GetSmallIconForRole(key), icon)
            if key ~= "GUIDE" then T.eq(GetBackgroundForRole(key), base .. "-Background") end
            if enum[key] then
                T.eq(GetIconForRoleEnum(enum[key], true), base .. "-Disabled")
                T.eq(GetMicroIconForRoleEnum(enum[key]), icon .. "-GroupFinder")
                T.eq(TextureUtil.GetSmallIconForRoleEnum(enum[key]), icon)
                if key ~= "GUIDE" then T.eq(GetBackgroundForRoleEnum(enum[key]), base .. "-Background") end
            end
        end
        T.raises(function() GetBackgroundForRole("GUIDE") end, "Unknown role: GUIDE")
        T.raises(function() TextureUtil.GetSmallIconForRole("OTHER") end, "Unknown role: OTHER")
        local reason
        H.stub(_G, "geterrorhandler", function() return function(msg) reason = msg end end)
        H.stub(_G, "assertsafe", function(cond, msg) if not cond then reason = msg end end)
        T.eq(TextureUtil.GetSmallIconForRoleEnum(-123), nil)
        T.ok(reason and reason:find("Unknown role: -123", 1, true))
        T.eq(st.installedFrom["TextureUtil.GetSmallIconForRole"], source and "blizzard-ui" or "fake_blizzard.lua")
    end)
    test("texture gaps: " .. client .. " pixel conversion uses the region scale", function()
        local source = H.uiSourceDir(client)
        local st = uisClient(client, source)
        local frame = CreateFrame("Frame", nil, UIParent)
        frame:SetScale(0.4)
        local px = PixelUtil.GetPixelToUIUnitFactor() / frame:GetEffectiveScale()
        T.eq(PixelUtil.ConvertPixelsToUIForRegion(1.2 * px, frame), px)
        T.eq(PixelUtil.ConvertPixelsToUIForRegion(-1.2 * px, frame), -px)
        T.eq(st.installedFrom["PixelUtil.ConvertPixelsToUIForRegion"], source and "blizzard-ui" or "fake_blizzard.lua")
        if client == "era" then T.eq(PixelUtil.SetRoundLayoutToNearestPixelRecursively, nil) end
    end)
end

test("texture gaps: Forever toggles rounding on nested children and regions only", function()
    uisClient("forever", H.uiSourceDir("forever"))
    local parent = CreateFrame("Frame", nil, UIParent)
    local root, sibling = CreateFrame("Frame", nil, parent), CreateFrame("Frame", nil, parent)
    local child = CreateFrame("Frame", nil, root)
    local regions = { root, root:CreateTexture(), child, child:CreateFontString(), CreateFrame("Frame", nil, child) }
    sibling:SetRoundLayoutToNearestPixel(false)
    for _, value in ipairs({ true, false }) do
        PixelUtil.SetRoundLayoutToNearestPixelRecursively(root, value)
        for _, region in ipairs(regions) do T.eq(region:GetRoundLayoutToNearestPixel(), value) end
        T.eq(sibling:GetRoundLayoutToNearestPixel(), false)
    end
end)

local function layoutPoint(got, expected)
    for i = 1, 5 do T.eq(got[i], expected[i]) end
end
for _, client in ipairs({ "era", "forever" }) do
    test("layout gaps: " .. client .. " factories stop on nil, distribute gaps and replace anchors", function()
        uisClient(client, H.uiSourceDir(client))
        local a, frames = AnchorUtil, {}
        local function make(i)
            if i > 5 then return end
            local f = CreateFrame("Frame")
            f:SetSize(10, 8)
            frames[i] = f
            return f
        end
        local origin = a.CreateAnchor("TOPLEFT", UIParent, "TOPLEFT", 3, -5)
        local list = a.GridLayoutFactoryByCount(make, 7, origin, a.CreateGridLayout(nil, 2, 4, 2))
        T.eq(#list, 5)
        T.eq(select(5, list[3]:GetPoint()), -15)
        T.eq(a.GridLayoutFactoryByCount(make, 0, origin, nil), nil)
        a.GridLayoutFactory(make, origin, 26, 19)
        T.eq(select(4, frames[2]:GetPoint()), 19)
        T.eq(select(5, frames[3]:GetPoint()), -16)
        a.VerticalLayout(list, origin, 6)
        layoutPoint({list[3]:GetPoint()}, {"TOPLEFT", list[2], "BOTTOMLEFT", 0, -6})
        a.AdjustPointByName(list[3], "TOPLEFT", 2, -1)
        layoutPoint({list[3]:GetPoint()}, {"TOPLEFT", list[2], "BOTTOMLEFT", 2, -7})
        if client == "era" then T.eq(a.CreateFlowLayout, nil) end
    end)
    test("layout gaps: " .. client .. " mirrors paired and single anchors and texture coordinates", function()
        uisClient(client, H.uiSourceDir(client))
        local t = UIParent:CreateTexture()
        t:SetPoint("TOPLEFT", UIParent, "CENTER", 8, -3)
        t:SetPoint("TOPRIGHT", UIParent, "BOTTOMRIGHT", 2, 5)
        t:SetPoint("CENTER", UIParent, "LEFT", 1, 2)
        t:SetTexCoord(0, 1, 0, 1)
        local descriptions = { { region = t, mirrorUV = true } }
        AnchorUtil.MirrorRegionsAlongHorizontalAxis(descriptions)
        layoutPoint({t:GetPointByName("TOPLEFT")}, {"TOPLEFT", UIParent, "BOTTOMLEFT", -2, 5})
        layoutPoint({t:GetPointByName("CENTER")}, {"CENTER", UIParent, "RIGHT", -1, 2})
        T.same({t:GetTexCoord()}, {1,0,1,1,0,0,0,1})
        AnchorUtil.MirrorRegionsAlongVerticalAxis(descriptions)
        T.eq(t:GetNumPoints(), 3)
        T.eq(t:GetPointByName("TOPLEFT"), nil)
        layoutPoint({t:GetPointByName("BOTTOMRIGHT")}, {"BOTTOMRIGHT", UIParent, "CENTER", -8, 3})
        T.same({t:GetTexCoord()}, {1,1,1,0,0,1,0,0})
        t:ClearPoint("CENTER")
        t:ClearPoint("TOP")
        T.eq(t:GetNumPoints(), 2)
        AnchorUtil.SetMirroredPointAlongHorizontalAxis(t, "LEFT", UIParent, nil, 2, 3)
        layoutPoint({t:GetPointByName("RIGHT")}, {"RIGHT", UIParent, "RIGHT", -2, 3})
    end)
    test("layout gaps: " .. client .. " relative attributes and graph output preserve shared parents", function()
        uisClient(client, H.uiSourceDir(client))
        local parent = CreateFrame("Frame", "LayoutParent", UIParent)
        local child = CreateFrame("Frame", "LayoutParentLeft", parent)
        local other = CreateFrame("Frame", "LayoutParentRight", parent)
        local a = AnchorUtil
        T.eq(a.GetRelativeToAttributeStrings(child, parent), nil)
        T.same({a.GetRelativeToAttributeStrings(child, nil, true)}, {"relativeKey", "$parent"})
        T.same({a.GetRelativeToAttributeStrings(child, other)}, {"relativeTo", "$parentRight"})
        other.GetDebugName = function() return "LayoutParent.Right" end
        child.GetDebugName = function() return "LayoutParent.Left" end
        T.same({a.GetRelativeToAttributeStrings(child, other)}, {"relativeKey", "$parent.Right"})
        child:SetPoint("LEFT", parent, "LEFT", 4, 5)
        child:SetPoint("RIGHT", parent, "RIGHT", -4, 6)
        local output
        H.stub(C_Log, "LogMessage", function(msg) output = msg end)
        a.PrintAnchorGraph(child)
        T.ok(output and output:find("Anchor2 RIGHT to LayoutParent at RIGHT offset <-4.00, 6.00>", 1, true))
        T.eq(select(2, output:gsub("LayoutParent calculated size", "")), 1)
    end)
    test("layout gaps: " .. client .. " nine-slice registry reuses pieces and invokes layout callbacks", function()
        uisClient(client, H.uiSourceDir(client))
        local n, panel, calls = NineSliceUtil, CreateFrame("Frame"), {}
        local row = { TopLeftCorner = { x = 7, y = 8 }, BottomRightCorner = { x = 1, y = 2 } }
        row.setupPieceVisualsFunction = function(container, piece, setup, data, kit, layout)
            assert(container == panel and piece == panel[setup.pieceName] and data == row[setup.pieceName] and kit == "Kit" and layout == row)
            calls[#calls + 1] = setup.pieceName
        end
        n.AddLayout("LayoutGaps", row)
        T.eq(n.GetLayout("LayoutGaps"), row)
        n.ApplyLayoutByName(panel, "LayoutGaps", "Kit")
        T.same(calls, {"TopLeftCorner", "BottomRightCorner"})
        local corner = panel.TopLeftCorner
        layoutPoint({corner:GetPoint()}, {"TOPLEFT", panel, "TOPLEFT", 7, 8})
        n.SetLayoutShown(panel, false)
        T.eq(panel.Center:IsShown(), false)
        T.eq(corner:IsShown(), false)
        n.SetLayoutShown(panel, true)
        T.eq(panel.Center:IsShown(), true)
        T.eq(corner:IsShown(), true)
        n.ApplyLayoutByName(panel, "LayoutGaps", "Kit")
        T.eq(corner, panel.TopLeftCorner)
        T.eq(#calls, 4)
        local parent = CreateFrame("Frame", nil, UIParent)
        parent.layoutType, parent.layoutTextureKit = "LayoutGaps", "Kit"
        panel = Mixin(CreateFrame("Frame", nil, parent), NineSlicePanelMixin)
        panel:OnLoad()
        T.eq(#calls, 6)
        T.eq(panel.Center, nil)
        T.eq(GetFinalNameFromTextureKit("%s-%s", {"Blue", "Edge"}), "Blue-Edge")
    end)
    test("layout gaps: " .. client .. " shared corners mirror while unique corners keep orientation", function()
        uisClient(client, H.uiSourceDir(client))
        local n, panel = NineSliceUtil, CreateFrame("Frame")
        H.stub(C_Texture, "GetAtlasInfo", function() return { width = 12, height = 15 } end)
        n.ApplyIdenticalCornersLayout(panel, "Test")
        T.eq(panel.TopRightCorner:GetAtlas(), "Test-NineSlice-Corner")
        T.same({panel.TopRightCorner:GetTexCoord()}, {1,0,1,1,0,0,0,1})
        n.ApplyUniqueCornersLayout(panel, "Test")
        T.eq(panel.TopRightCorner:GetAtlas(), "Test-NineSlice-CornerTopRight")
        T.same({panel.TopRightCorner:GetTexCoord()}, {0,0,0,1,1,0,1,1})
        T.eq(select(2, panel.TopEdge:GetPoint(1)), panel.TopLeftCorner)
        T.eq(select(2, panel.Center:GetPoint(2)), panel.BottomRightCorner)
    end)
end

test("layout gaps: Forever flow wraps groups, honors callbacks and reports final size", function()
    uisClient("forever", H.uiSourceDir("forever"))
    local a, parent = AnchorUtil, CreateFrame("Frame")
    local layout, list = a.CreateFlowLayout(), {}
    for i = 1, 4 do
        list[i] = CreateFrame("Frame", nil, parent)
        list[i]:SetSize(10, 5)
    end
    T.same({layout:GetGrowthDirection()}, {1, -1})
    T.eq(layout:SetLayoutAxis(a.FlowLayoutAxis.Horizontal), false)
    T.eq(layout:SetPadding(1,2,3,4), true)
    T.eq(layout:SetPadding(1,2,3,4), false)
    T.eq(layout:SetMaximumLineSize(22), true)
    local groups = { { elements = function() return { list[1], list[2], list[3] } end, elementSpacing = 2, lineSpacing = 3 },
        { elements = { list[4] }, groupSpacing = 11, groupLineSpacing = 4 } }
    layout:Apply(parent, groups)
    layoutPoint({list[2]:GetPoint()}, {"TOPLEFT", parent, "TOPLEFT", 13, -3})
    layoutPoint({list[3]:GetPoint()}, {"TOPLEFT", parent, "TOPLEFT", 1, -11})
    layoutPoint({list[4]:GetPoint()}, {"TOPLEFT", parent, "TOPLEFT", 1, -20})
    T.same({parent:GetSize()}, {25, 29})
    layout:ResetOptions()
    T.eq(layout:SetGrowthDirection(-1,1), true)
    T.eq(layout:SetAnchorPoint("BOTTOMRIGHT"), true)
    T.eq(layout:SetLayoutAxis(a.FlowLayoutAxis.Vertical), true)
    layout.GetMaximumLineSizeForLine = function(_, _, line) return line == 1 and 5 or 100 end
    local completed
    layout.OnLayoutComplete = function(_, _, ...) completed = {...} end
    groups[2].forceNewLine = true
    a.ApplyFlowLayout(parent, groups, layout)
    layoutPoint({list[3]:GetPoint()}, {"BOTTOMRIGHT", parent, "BOTTOMRIGHT", -13, 7})
    T.same(completed, {37,12,true,3})
    layout:Apply(parent, {})
    T.same(completed, {1,1,false,0})
    layout:ResetOptions()
    layout:Apply(parent, { { elements = {list[1], list[2], list[3]}, elementSpacing = -12 } })
    layoutPoint({list[3]:GetPoint()}, {"TOPLEFT", parent, "TOPLEFT", -4, 0})
end)

test("layout gaps: Forever clips bottom corners to available height and restores full height", function()
    uisClient("forever", H.uiSourceDir("forever"))
    local panel = CreateFrame("Frame")
    local n = { layoutType = "Crop", BottomLeftCorner = panel:CreateTexture(), BottomRightCorner = panel:CreateTexture() }
    panel.NineSlice = n
    NineSliceUtil.AddLayout("Crop", {TopLeftCorner={atlas="A", y=2}, BottomLeftCorner={atlas="B", y=-1}, BottomRightCorner={atlas="C"}})
    H.stub(C_Texture, "GetAtlasInfo", function(name)
        return { file = name == "B" and 222 or 333, width = 20, height = 16, leftTexCoord = 0, rightTexCoord = 1, topTexCoord = 0, bottomTexCoord = 1 }
    end)
    NineSliceUtil.UpdateCornerCropping(panel, 21)
    T.eq(n.BottomLeftCorner:GetTexture(), 222)
    T.eq(n.BottomRightCorner:GetHeight(), 8)
    T.eq(select(2, n.BottomLeftCorner:GetTexCoord()), .5)
    NineSliceUtil.UpdateCornerCropping(panel, 50)
    T.eq(n.BottomLeftCorner:GetHeight(), 16)
    T.eq(select(2, n.BottomLeftCorner:GetTexCoord()), 0)
end)

for _, client in ipairs({ "era", "forever" }) do
    test("map gaps: " .. client .. " source extension points can be overridden without counting registration as delivery", function()
        local source = H.uiSourceDir(client)
        local st = uisClient(client, source)
        local p = CreateFromMixins(MapCanvasDataProviderMixin)
        local pin = CreateFromMixins(MapCanvasPinMixin)
        T.eq(select("#", pin:OnAcquired("test")), 0)
        T.eq(select("#", p:OnEvent("PLAYER_LOGIN")), 0)
        T.ok(st.generated["MapCanvasPinMixin.OnAcquired"] ~= pin.OnAcquired)
        T.ok(st.generated["MapCanvasDataProviderMixin.OnEvent"] ~= p.OnEvent)
        local seen = 0
        function p:OnEvent() seen = seen + 1 end
        WorldMapFrame:AddDataProvider(p)
        p:SignalEvent("PLAYER_LOGIN")
        T.eq(seen, 0)
        p:RegisterEvent("PLAYER_LOGIN")
        p:SignalEvent("PLAYER_LOGIN")
        T.eq(seen, 1)
        WorldMapFrame:RemoveDataProvider(p)
    end)
    test("map gaps: " .. client .. " nudge interpolation moves visible anchors without altering the stored position", function()
        uisClient(client, H.uiSourceDir(client))
        local m = WorldMapFrame
        m:GetCanvas():SetSize(400, 200)
        m.ScrollContainer.zoomLevels = {{scale=1}, {scale=3}}
        m.ScrollContainer.currentScale = 2
        local pin = Mixin(m:AcquirePin("BackdropTemplate"), MapCanvasPinMixin)
        T.eq(pin:IgnoresNudging(), true)
        T.eq(pin:GetNudgeSourceZoomedInMagnitude(), nil)
        pin:SetPosition(.25, .5)
        pin:SetNudgeSourceRadius(12)
        pin:SetNudgeSourceMagnitude(3, 8)
        pin:SetNudgeTargetFactor(.5)
        pin:SetNudgeZoomedOutFactor(0)
        pin:SetNudgeZoomedInFactor(1)
        pin:SetNudgeVector(.25,.75,1,-1)
        pin:SetNudgeFactor(.5)
        T.eq(pin:GetNudgeSourceRadius(),12)
        T.eq(pin:IgnoresNudging(),false)
        T.eq(pin:GetNudgeSourceZoomedOutMagnitude(),3)
        T.eq(pin:GetNudgeSourceZoomedInMagnitude(),8)
        T.eq(pin:GetNudgeZoomFactor(),.25)
        T.same({pin:GetNudgeVector()}, {1,-1})
        T.same({pin:GetPosition()}, {.25,.5})
        T.eq(select(4, pin:GetPoint()), 125)
        T.eq(select(5, pin:GetPoint()), -87.5)
        if client == "forever" then
            pin:ClearNudgeSettings()
            T.eq(pin:IgnoresNudging(), true)
            T.eq(pin:GetNudgeSourceZoomedOutMagnitude(), nil)
            T.eq(pin:GetNudgeFactor(), .5)
            T.eq(pin:GetNudgeZoomFactor(), 0)
        end
        pin.insetIndex = 2
        T.eq(pin:IgnoresNudging(), 2)
    end)
    test("map gaps: " .. client .. " pan uses global inset coordinates, horizontal offset and next zoom level", function()
        uisClient(client, H.uiSourceDir(client))
        local map = WorldMapFrame
        local sc = map.ScrollContainer
        sc.zoomLevels, sc.currentScale = {{scale=1}, {scale=3}}, 1
        local pin = Mixin(map:AcquirePin("BackdropTemplate"), MapCanvasPinMixin)
        pin:SetPosition(.25,.5,2)
        map.mapInsetsByIndex = { [2] = { GetGlobalPosition = function(_,x,y) return x+.125,y+.125 end } }
        pin:PanTo(.25,.5)
        T.eq(sc.targetScrollX,.625)
        T.eq(sc.targetScrollY,.625)
        pin:PanAndZoomTo()
        T.eq(sc.targetScrollX,.375)
        T.eq(sc.targetScrollY,.625)
        T.eq(sc.targetScale,3)
    end)
    test("map gaps: " .. client .. " pin level insertion preserves contiguous ranges and honors overrides", function()
        uisClient(client, H.uiSourceDir(client))
        local map = WorldMapFrame
        local levels = map:GetPinFrameLevelsManager()
        T.eq(levels:GetFrameLevelStart("missing"), 2000)
        T.eq(levels:AddFrameLevel("Group", 4),true)
        T.eq(levels:AddFrameLevel("Group"),false)
        T.eq(levels:InsertFrameLevelBelow("Low","PIN_FRAME_LEVEL_DEFAULT",2),true)
        T.eq(levels:InsertFrameLevelAbove("Middle","PIN_FRAME_LEVEL_DEFAULT",3),true)
        T.eq(levels:GetFrameLevelStart("Low"),1998)
        T.eq(levels:ValidateContiguous(),true)
        T.eq(levels:AddFrameLevel("TooLarge",9000),false)
        T.eq(levels:GetValidFrameLevel("PIN_FRAME_LEVEL_TOPMOST",20),2007)
        local pin = Mixin(map:AcquirePin("BackdropTemplate"), MapCanvasPinMixin)
        T.eq(pin:GetFrameLevelType(),"PIN_FRAME_LEVEL_DEFAULT")
        pin:UseFrameLevelType("Group", 2)
        pin:SetPosition(.25,.75)
        T.eq(pin:GetFrameLevel(),2005)
        T.eq(levels:SetOverride("Group","Low"),true)
        pin:ApplyFrameLevel()
        T.eq(pin:GetFrameLevel(),1999)
        T.eq(levels:ClearOverride("Group"),true)
        if client == "forever" then
            pin.widgetContainer = CreateFrame("Frame", nil, pin)
            pin:UseFrameLevelTypeFromRangeTop("Group", 2)
            pin:ApplyFrameLevel()
            T.eq(pin:GetFrameLevel(),2006)
            T.eq(pin.widgetContainer:GetFrameLevel(),1996)
        end
    end)
end
test("map gaps: Forever release clears tags and widget registrations, suppression changes visibility", function()
    uisClient("forever", H.uiSourceDir("forever"))
    local m = WorldMapFrame
    local pin = Mixin(m:AcquirePin("BackdropTemplate"), MapCanvasPinMixin)
    local events = {}
    pin.widgetContainer = { RegisterForWidgetSet=function(_,id) events[#events+1]=id end,
        UnregisterForWidgetSet=function() events[#events+1]="remove" end }
    pin.iconWidgetSet = 24
    pin:AddIconWidgets()
    pin:AddTag(0)
    pin:AddTag(31)
    pin:AddTag(30)
    pin:RemoveTag(31)
    T.eq(pin:MatchesAllTags(0,30),true)
    T.eq(pin:MatchesTag(31),false)
    T.eq(pin:MatchesAnyTag(31,30),true)
    T.eq(pin:GetHighlightType(),MapPinHighlightType.None)
    T.eq(pin:GetHighlightAnimType(),MapPinHighlightAnimType.ExpandAndFade)
    T.eq(pin:GetDebugInspectionSystem(),"MapCanvasPin")
    T.eq(pin:IsPinSuppressor(), false)
    pin:SetSuppressed(m)
    T.eq(pin:IsSuppressed(),true)
    T.eq(pin:GetPinSuppressor(),m)
    T.eq(pin:IsShown(),false)
    pin:ClearSuppression()
    T.eq(pin:IsShown(),true)
    m:RemovePin(pin)
    T.eq(pin:MatchesTag(0),false)
    T.same(events, {24,"remove"})
end)
test("map gaps: Forever global mouse handlers precede per-pin actions and honor passthrough", function()
    uisClient("forever", H.uiSourceDir("forever"))
    local m = WorldMapFrame
    local pin = Mixin(m:AcquirePin("BackdropTemplate"), MapCanvasPinMixin)
    local actions = {}
    local function stop(_, kind, button) actions[#actions+1] = "global"..kind..button; return true end
    local function pass() actions[#actions+1] = "pass" end
    m:AddGlobalPinMouseActionHandler(stop, 4)
    m:AddGlobalPinMouseActionHandler(pass, 1)
    function pin:OnMouseDownAction(button) actions[#actions+1] = "down"..button end
    function pin:OnMouseUpAction(button) actions[#actions+1] = "up"..button end
    function pin:OnMouseClickAction(button) actions[#actions+1] = "click"..button end
    pin:OnMouseDown("LeftButton")
    m:RemoveGlobalPinMouseActionHandler(stop,4)
    pin:OnMouseUp("LeftButton")
    pin:OnClick("LeftButton")
    T.same(actions, {"global2LeftButton","pass","upLeftButton","pass","clickLeftButton"})
    pin:CheckMouseButtonPassthrough("LeftButton","RightButton")
    T.eq(pin:ShouldButtonPassThrough("RightButton"), true)
    pin:CheckMouseButtonPassthrough("LeftButton")
    T.eq(pin:ShouldButtonPassThrough("RightButton"), false)
    T.eq(pin:DisableInheritedMotionScriptsWarning(),false)
    local warning, skipped, assertion
    H.stub(_G, "ProcessExceptionClient", function(msg, _, depth) warning, skipped = msg, depth end)
    H.stub(_G, "assertsafe", function(condition) assertion = condition end)
    pin:GetDisplayName()
    T.eq(assertion,false)
    pin:SetOwningMap(nil)
    pin:OnMouseDown("RightButton")
    T.ok(warning and warning:find("Invalid map for pin",1,true))
    T.eq(skipped,1)
    local p = CreateFromMixins(MapCanvasDataProviderMixin)
    p:OnAdded(m)
    function m:ProcessGlobalPinOverrideMouseHandlers(button, action) return button == "RightButton" and action == 2 end
    T.eq(p:HandleMouseAction("RightButton",2),false)
    T.eq(p:HandleMouseAction("LeftButton",2),true)
end)
test("map gaps: Forever ping follows moving pins, stops on removal and completes requested loops", function()
    uisClient("forever", H.uiSourceDir("forever"))
    local m = WorldMapFrame
    local p = CreateFromMixins(MapCanvasDataProviderMixin)
    p:OnAdded(m)
    function p:GetPinTemplate() return "BackdropTemplate" end
    local target = Mixin(m:AcquirePin(p:GetPinTemplate()),MapCanvasPinMixin)
    target.questID = 73
    target:SetPosition(.25,.5)
    T.eq(p:PingPin("questID",72,"Ping"), false)
    T.eq(p:GetPingTargetPin("questID",73),target)
    T.eq(p:PingPin("questID",73,"Ping",2),true)
    local ping = p.pingPin
    T.eq(ping:IsActive(),true)
    T.eq(ping:GetFrameLevelType(),"Ping")
    T.same({ping:GetPosition()},{.25,.5})
    T.eq(ping:HasLoopsLeft(),true)
    target:SetPosition(.75,.875)
    p:UpdatePing()
    T.same({ping:GetPosition()},{.75,.875})
    MapPinPingDriverAnimationMixin.OnFinished(ping.DriverAnimation)
    T.eq(ping:IsActive(),true)
    T.eq(ping:HasLoopsLeft(),false)
    MapPinPingDriverAnimationMixin.OnFinished(ping.DriverAnimation)
    T.eq(ping:IsActive(),false)
    T.eq(ping:IsShown(),false)
    T.eq(p:PingPin("questID",73,"Ping"),true)
    T.eq(p.pingPin,ping)
    m:RemovePin(target)
    p:UpdatePing()
    T.eq(ping:IsActive(),false)
end)

for _, client in ipairs({ "era", "forever" }) do
    test("chat frame gaps: " .. client .. " built-in window uses the edit box and scroll controls", function()
        local st = uisClient(client, H.uiSourceDir(client))
        local f, box = ChatFrame1, ChatFrame1EditBox
        T.eq(box.prompt,ChatFrame1EditBoxPrompt)
        f:OnLoad()
        f:OnUpdate(.1)
        f:ConfigEventHandler("PLAYER_ENTERING_WORLD", false, true)
        f:RegisterForMessages("SAY")
        f:UpdateDefaultChatTarget()
        T.eq(box:GetChatType(), "SAY")
        T.eq(box:GetStickyType(), "SAY")
        T.eq(box:GetChannelTarget(), 0)
        box:SetTellTarget("Example")
        T.eq(box:GetTellTarget(), "Example")
        T.eq(box:DoesCurrentChannelTargetMatch(0), false)
        box:SetChatType("CHANNEL")
        T.eq(box:DoesCurrentChannelTargetMatch(0), true)
        box.header:Hide()
        box:UpdateNewcomerEditBoxHint()
        T.eq(box.prompt:IsShown(), true)
        if client == "forever" and st.installedFrom["ChatFrameMixin.OnLoad"] ~= "blizzard-ui" then
            T.eq(f.ScrollBar:GetAlpha(), 0)
        end
        ChatFrameEditBoxBaseMixin.SetChatType(box, "GUILD")
        T.eq(ChatFrameEditBoxBaseMixin.GetChatType(box), "GUILD")
    end)

    test("chat frame gaps: " .. client .. " history keys preserve the first sender and support later reformatting", function()
        local st = uisClient(client, H.uiSourceDir(client))
        T.eq(ChatHistory_GetToken("Whisper", "Target"), "whisper;;target;;")
        local id = ChatHistory_GetAccessID("Whisper", "Target", "Sender")
        T.eq(ChatHistory_GetAccessID("WHISPER", "TARGET", "sender"), id)
        T.same({ ChatHistory_GetChatType(id) }, { "Whisper", "Target", "Sender" })
        T.same(ChatHistory_GetAllAccessIDsByChanSender("SENDER"), { id })
        T.eq(ChatHistory_GetAccessID("WHISPER", "Other", "sender") == id, false)
        if st.installedFrom["ChatFrameMixin.MessageEventHandler"] == "blizzard-ui" then return end
        local result
        local f = ChatFrame1
        f.AddMessage = function(_, ...) result = { ... } end
        H.stub(C_ChatInfo, "IsChatLineCensored", function(lineID) return lineID == 72 end)
        f:MessageEventHandler("CHAT_MSG_SAY", "masked", "Sender", "", "", "", "", 0, 0, "", "", 72, "GUID", 0, false, false, false, false, {})
        T.eq(result[1], "masked")
        T.eq(ChatHistory_GetChatType(result[6]), "SAY")
        T.eq(select(3, ChatHistory_GetChatType(result[7])), "GUID")
        T.eq(result[8], "CHAT_MSG_SAY")
        T.eq(result[9].n, 18)
        T.eq(result[9][1], "masked")
        T.eq(result[10]("shown"):find("shown", 1, true) ~= nil, true)
    end)

    test("chat frame gaps: " .. client .. " dedicated windows retain delivery in popout modes", function()
        uisClient(client, H.uiSourceDir(client))
        T.eq(FCFManager_GetChatTarget("CHANNEL", "", 2), "2")
        T.eq(FCFManager_GetChatTarget("WHISPER", "Friend"), "FRIEND")
        T.eq(FCFManager_GetChatTarget("BN_WHISPER", "|KAb"), "|KAb")
        SetCVar("whisperMode", "popout")
        local f = { chatType = "WHISPER", chatTarget = "Friend" }
        T.eq(FCFManager_ShouldSuppressMessage(f, "WHISPER", "FRIEND"), false)
        T.eq(FCFManager_ShouldSuppressMessage(f, "WHISPER", "OTHER"), true)
        SetCVar("whisperMode", "popout_and_inline")
        T.eq(FCFManager_ShouldSuppressMessage(f, "WHISPER", "OTHER"), false)
        T.eq(FCFManager_ShouldSuppressMessageFlash(f, "BN_WHISPER", "OTHER"), true)
    end)

    test("chat frame gaps: " .. client .. " groups, individual events and channel slots", function()
        uisClient(client, H.uiSourceDir(client))
        local f = ChatFrame8
        f.messageTypeList, f.channelList, f.zoneChannelList = {}, {}, {}
        f:RegisterForMessages("invalid", "SAY")
        T.same(f.messageTypeList, { "SAY" })
        T.eq(f:IsEventRegistered("CHAT_MSG_SAY"), true)
        f:AddSingleMessageType("CHAT_MSG_SAY")
        T.eq(#f.messageTypeList, 1)
        f:AddMessageGroup("YELL")
        T.eq(f:ContainsMessageGroup("YELL"), true)
        f:RemoveMessageGroup("SAY")
        T.eq(f:IsEventRegistered("CHAT_MSG_SAY"), false)
        f:RemoveAllMessageGroups()
        T.eq(f:ContainsMessageGroup("YELL"), false)
        f:RegisterForChannels("Alpha", 3, "Beta", 4)
        f:SetChannelEnabled("alpha", false)
        T.eq(f:ContainsChannel("Alpha"), false)
        T.eq(f.zoneChannelList[2], 4)
        f:SetChannelEnabled("Gamma", true)
        T.eq(f.channelList[1], "Gamma")
        f:RemoveAllChannels()
        T.same(f.channelList, {})
        T.same(f.zoneChannelList, {})
    end)

    test("chat frame gaps: " .. client .. " private lists and default targets", function()
        uisClient(client, H.uiSourceDir(client))
        local f = ChatFrame9
        f:AddPrivateMessageTarget("Friend")
        f:ExcludePrivateMessageTarget("FRIEND")
        T.eq(f.privateMessageList.friend, nil)
        T.eq(f.excludePrivateMessageList.friend, true)
        f:AddPrivateMessageTarget("friend")
        T.eq(f.excludePrivateMessageList.friend, nil)
        f:ReceiveAllPrivateMessages()
        T.eq(f.privateMessageList, nil)
        T.eq(f.excludePrivateMessageList, nil)
        local results = {}
        f.editBox = {
            SetChatType = function(_, v) results.kind = v end, SetStickyType = function(_, v) results.sticky = v end,
            SetChannelTarget = function(_, v) results.target = v end, UpdateHeader = function() results.header = true end,
        }
        f.messageTypeList, f.channelList = {}, { "UnusedName" }
        f:UpdateDefaultChatTarget()
        T.same(results, { kind = "CHANNEL", sticky = "CHANNEL", target = "UnusedName", header = true })
        f.messageTypeList = { "SAY" }
        T.eq(f:GetDefaultChatTarget(), nil)
        f.channelList = {}
        T.eq(f:GetDefaultChatTarget(), "SAY")
    end)

    test("chat frame gaps: " .. client .. " load, event routing, colors and system lines", function()
        local st = uisClient(client, H.uiSourceDir(client))
        local calls, f = {}, ChatFrame1
        f.ScrollBar = CreateFrame("Frame")
        local fade = { SetEndDelay = function(_, n) calls.delay = n end }
        f.ScrollToBottomButton = { Flash = { FlashAnim = { FadeIn = fade, FadeOut = fade } } }
        if st.installedFrom["ChatFrameMixin.OnLoad"] ~= "blizzard-ui" then
            H.stub(ScrollUtil, "InitScrollingMessageFrameWithScrollBar", function() end)
            f:OnLoad()
            T.eq(f:IsEventRegistered(client == "era" and "VARIABLES_LOADED" or "SETTINGS_LOADED"), true)
            if client == "forever" then T.eq(calls.delay, .5) end
        end
        f.customEventHandler = function(_, event) calls.custom = event; return true end
        f:OnEvent("CHAT_SERVER_RECONNECTED")
        T.eq(calls.custom, "CHAT_SERVER_RECONNECTED")
        f.customEventHandler = nil
        f.AddMessage = function(_, msg) calls.message = msg end
        T.eq(f:SystemEventHandler("CHAT_SERVER_RECONNECTED"), true)
        T.eq(calls.message, CHAT_SERVER_RECONNECTED_MESSAGE)
        -- The source loader gives its local ChatTypeInfo separate IDs from the census.
        local update = f.UpdateColorByID
        f.UpdateColorByID = function(self, id, ...)
            calls.id = id
            update(self, id, ...)
        end
        f.AdjustMessageColors = function(_, transform)
            calls.match = { transform("text", 0, 0, 0, calls.id) }
            T.eq(transform("text", 0, 0, 0, -100), false)
        end
        T.eq(f:ConfigEventHandler("UPDATE_CHAT_COLOR", "say", .1, .2, .3), true)
        T.same(calls.match, { true, .1, .2, .3 })
        T.eq(f:MessageEventHandler("CHAT_MSG_SAY", "hidden", "Sender", "", "", "", "", 0, 0, "", "", 0, "", 0, false, false, true), true)
        T.eq(calls.message, CHAT_SERVER_RECONNECTED_MESSAGE)
    end)

    test("chat frame gaps: " .. client .. " observer, links, scrolling, filters and level hooks", function()
        local st = uisClient(client, H.uiSourceDir(client))
        local f, log = ChatFrame1, {}
        f.addMessageObserver = function(_, msg) log.observed = msg end
        f:AddMessage("line")
        T.eq(log.observed, "line")
        T.eq(st.said[#st.said], "line")
        if st.installedFrom["ChatFrameMixin.AddMessage"] ~= "blizzard-ui" then
            H.stub(EventRegistry, "TriggerEvent", function(_, event) log[#log + 1] = event end)
            H.stub(_G, "SetItemRef", function(_, _, _, frame) log.frame = frame end)
            f:OnHyperlinkEnter("link", "text")
            f:OnHyperlinkClick("link", "text", "LeftButton")
            f:OnHyperlinkLeave()
            T.eq(log[1], "ChatFrame.OnHyperlinkEnter")
            T.eq(log[2], "ChatFrame.OnHyperlinkClick")
            T.eq(log[3], "ChatFrame.OnHyperlinkLeave")
            T.eq(log.frame == f, true)
            f.AtBottom = function() return false end
            local flash = CreateFrame("Frame")
            flash:Hide()
            if client == "era" then
                H.stub(_G, "ChatFrame1ButtonFrameBottomButtonFlash", flash)
                f.flashTimer = 0
            else
                flash.FlashAnim = { IsPlaying = function() return false end }
                f.ScrollToBottomButton = { Flash = flash }
                H.stub(ChatFrameUtil, "StartFlash", function(obj) obj:Show() end)
                H.stub(_G, "FCF_FadeInScrollbar", function() end)
            end
            f:OnUpdate(.75)
            T.eq(flash:IsShown(), true)
            H.stub(ChatFrameUtil, "DisplayLevelUp", function(_, level) log.level = level end)
            f:SystemEventHandler("PLAYER_LEVEL_UP", 7)
            f:SystemEventHandler("PLAYER_LEVEL_CHANGED", 7, 8)
            T.eq(log.level, 7)
            ChatFrameUtil.AddMessageEventFilter("CHAT_MSG_SYSTEM", function(_, _, msg) return msg == "discard" end)
            f:MessageEventHandler("CHAT_MSG_SYSTEM", "visible")
            f:MessageEventHandler("CHAT_MSG_SYSTEM", "discard")
            T.eq(log.observed, "visible")
        end
    end)
end

test("compare helper: Era anchors both equipped rings and cycles the selection", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ equipment = { [11] = { id = 901, name = "Left" }, [12] = { id = 902, name = "Right" } },
            bags = { [0] = { slots = { { id = 903, name = "New", equipLoc = "INVTYPE_FINGER" } } } } })
        local tip, a, b = GameTooltip, ShoppingTooltip1, ShoppingTooltip2
        tip:SetBagItem(0, 1)
        tip.overrideComparisonAnchorFrame, tip.overrideComparisonAnchorSide = UIParent, "left"
        GameTooltip_ShowCompareItem()
        assert(a:IsOwned(tip) and b:IsOwned(tip) and a:IsShown() and b:IsShown())
        local point, parent, rel, x, y = a:GetPoint()
        assert(point == "TOPRIGHT" and parent == UIParent and rel == "TOPLEFT" and x == 0 and y == -10)
        assert(select(2, b:GetPoint()) == a)
        local first = a:GetItem()
        local old = GetCVarBool
        GetCVarBool = function(k) return k == "allowCompareWithToggle" end
        tip.overrideComparisonAnchorSide = "right"
        GameTooltip_CycleSecondaryComparedItem(tip)
        GetCVarBool = old
        assert(select(2, a:GetPoint()) == b)
        local second = a:GetItem()
        tip.needsReset = true
        GameTooltip_InitializeComparisonTooltips(tip)
        return first, second, tip.needsReset
    end, ERA), "returned [Left, Right, false]")
end)

test("compare helper: Era shows one equipped item and hides the second tip", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ equipment = { [5] = { id = 905, name = "Chest" } },
            bags = { [0] = { slots = { { id = 906, name = "New", equipLoc = "INVTYPE_CHEST" } } } } })
        local t, a, b = GameTooltip, ShoppingTooltip1, ShoppingTooltip2
        t:SetBagItem(0, 1)
        t.overrideComparisonAnchorSide = "right"
        b:Show()
        GameTooltip_ShowCompareItem(t, UIParent)
        local point, parent = a:GetPoint()
        return a:GetItem(), b:IsShown(), point, parent == UIParent
    end, ERA), "returned [Chest, false, TOPLEFT, true]")
end)

test("compare helper: Forever rejects non-items and prefers GUIDs with level overrides", function()
    uisClient("forever", H.uiSourceDir("forever"))
    local m, kind = TooltipComparisonManager, Enum.TooltipDataType.Item
    T.eq(m:CreateComparisonItem({ type = Enum.TooltipDataType.Spell, guid = "other" }), nil)
    T.eq(m:CreateComparisonItem({ type = kind, hyperlink = "" }), nil)
    T.same(m:CreateComparisonItem({ type = kind, guid = "one", hyperlink = "item:2", overrideItemLevel = 12 }),
        { guid = "one", overrideItemLevel = 12 })
    T.same(m:CreateComparisonItem({ type = kind, hyperlink = "item:2" }), { hyperlink = "item:2" })
    m.comparisonItem = { guid = "one" }
    T.eq(m:IsComparisonItemDifferent({ guid = "one" }), false)
    T.eq(m:IsComparisonItemDifferent({ guid = "two" }), true)
    T.eq(m:IsComparisonItemDifferent({ hyperlink = "one" }), true)
    m.comparisonIndex, m.compareInfo = 3, { additionalItems = { { guid = "first" }, { guid = "second" } } }
    T.eq(m:GetSecondaryItem().guid, "first")
    T.eq(m.comparisonIndex, 1)
    GameTooltip_SuppressAutomaticCompareItem(GameTooltip)
    T.eq(GameTooltip.suppressAutomaticCompareItem, true)
end)

test("compare helper: Forever fires one comparison with bag identity and clears both equipped tips", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ equipment = { [16] = { id = 991101, name = "Main", stats = { Strength = 5 } },
                [17] = { id = 991102, name = "Off", stats = { Strength = 3 } } },
            bags = { [0] = { slots = { { id = 991103, name = "New", equipLoc = "INVTYPE_2HWEAPON", stats = { Strength = 10 } } } } } })
        local tip, a, b = GameTooltip, ShoppingTooltip1, ShoppingTooltip2
        local guid = C_Item.GetItemGUID(ItemLocation:CreateFromBagAndSlot(0, 1))
        local n, event, listener = 0, false, CreateFrame("Frame")
        listener:RegisterEvent("TOOLTIP_SHOW_ITEM_COMPARISON")
        listener:SetScript("OnEvent", function(_, _, ref, source, anchor)
            n, event = n + 1, ref.guid == guid and source == tip and anchor == UIParent
        end)
        tip:SetBagItem(0, 1)
        GameTooltip_ShowCompareItem(nil, UIParent)
        assert(event and a:IsOwned(tip) and b:IsOwned(tip) and a:IsShown() and b:IsShown())
        local first, second = a:GetItem(), b:GetItem()
        local delta = a:GetLeftLine(a:NumLines()):GetText()
        tip:ClearLines()
        GameTooltip_ShowCompareItem(tip)
        tip:Hide()
        return n, first, second, delta, a:IsShown(), b:IsShown(), tip:GetPrimaryTooltipData() == nil
    end, FOREVER), "returned [1, Main, Off, +2 Strength, false, false, true]")
end)

for _, client in ipairs({ "era", "forever" }) do
    test("character panel: " .. client .. " retains the active tab and respects onlyShow", function()
        uisClient(client, H.uiSourceDir(client))
        T.eq(CharacterFrame:IsShown(), false)
        local order = {}
        PaperDollFrame:SetScript("OnHide", function()
            order[#order + 1] = "hide"
            if client == "forever" then T.eq(CharacterFrame.activeSubframe, "ReputationFrame") end
        end)
        T.eq(ReputationFrame:IsShown(), false)
        ReputationFrame:SetScript("OnShow", function() order[#order + 1] = "show" end)
        ToggleCharacter("PaperDollFrame")
        T.eq(CharacterFrame:IsShown(), true)
        T.eq(PanelTemplates_GetSelectedTab(CharacterFrame), 1)
        ToggleCharacter("ReputationFrame")
        T.same(order, { "hide", "show" })
        T.eq(PanelTemplates_GetSelectedTab(CharacterFrame), client == "era" and 3 or 2)
        T.eq(PaperDollFrame:IsShown(), false)
        ToggleCharacter("ReputationFrame", true)
        T.eq(CharacterFrame:IsShown(), true)
        ToggleCharacter("ReputationFrame")
        T.eq(CharacterFrame:IsShown(), false)
        ReputationFrame.hidden = true
        ToggleCharacter("ReputationFrame")
        T.eq(CharacterFrame:IsShown(), false)
        if client == "era" then
            T.eq(PetPaperDollFrame:IsVisible(), false)
            H.stub(_G, "HasPetUI", function() return false end)
            ToggleCharacter("PetPaperDollFrame")
            T.eq(CharacterFrame:IsShown(), false)
        else
            H.stub(C_GameRules, "IsGameRuleActive", function(id) return id == Enum.GameRule.CharacterPanelDisabled end)
            ToggleCharacter("SkillsFrame")
            T.eq(CharacterFrame:IsShown(), false)
            H.stub(C_GameRules, "IsGameRuleActive", function() return false end)
            ToggleCharacter("SkillsFrame")
            T.eq(SkillsFrame:GetID(), 5)
            T.eq(CharacterFrame.selectedTab, 3)
        end
    end)

    test("character panel: " .. client .. " friends tab switching, gating and close", function()
        uisClient(client, H.uiSourceDir(client))
        T.eq(FriendsFrame:IsShown(), false)
        local refreshed = 0
        H.stub(_G, "FriendsFrame_OnShow", function(...)
            refreshed = refreshed + 1
            T.eq(select("#", ...), client == "era" and 0 or 1)
        end)
        ToggleFriendsFrame()
        T.eq(FriendsFrame:IsShown(), true)
        T.eq(FriendsFrame.selectedTab, FRIEND_TAB_FRIENDS)
        ToggleFriendsFrame(FRIEND_TAB_RAID)
        T.eq(refreshed, 1)
        T.eq(FriendsFrame.selectedTab, FRIEND_TAB_RAID)
        ToggleFriendsFrame(FRIEND_TAB_RAID)
        T.eq(FriendsFrame:IsShown(), false)
        if client == "era" then
            H.stub(_G, "IsInGuild", function() return false end)
            ToggleFriendsFrame(FRIEND_TAB_GUILD)
            T.eq(FriendsFrame.selectedTab, FRIEND_TAB_RAID)
        else
            local routed
            H.stub(SocialUIControl, "IsEnabled", function() return true end)
            H.stub(SocialUIControl, "ToggleToTab", function(tab) routed = tab end)
            ToggleFriendsFrame(FRIEND_TAB_RAID)
            T.eq(routed, SocialUITabType.RaidList)
            H.stub(C_GameRules, "IsGameRuleActive", function(id) return id == Enum.GameRule.IngameFriendsListDisabled end)
            ToggleFriendsFrame(FRIEND_TAB_QUICK_JOIN)
            T.eq(routed, SocialUITabType.RaidList)
        end
        T.eq(FriendsFrame:IsShown(), false)
    end)
end

for _, client in ipairs({"era", "forever"}) do
    test("queue status: "..client.." native inputs drive stock mode and party travel",function()
        local ui
        local st=uisClient(client,H.uiSourceDir(client),nil,function(_,env)
            if rawget(env,"GetLFGMode") then ui=env end
        end)
        if H.uiSourceDir(client) then T.ok(ui) end
        local spec={dungeons={[11]={name="Cave",category=1}},queue={category=1,id=11}}
        st.character.set({lfg=spec})
        if ui then
            T.ok(ui.GetLFGMode~=GetLFGMode)
            T.eq(ui.GetLFGMode(1),"queued")
            T.eq(st.installedFrom.WillAcceptInviteRemoveQueues,"blizzard-ui")
            T.ok(WillAcceptInviteRemoveQueues())
            spec.queue.mode="suspended"
            st.character.set({lfg=spec})
            T.eq(ui.GetLFGMode(1),"suspended")
        end
        spec.queue=nil
        local rf, lfd = LE_LFG_CATEGORY_RF, LE_LFG_CATEGORY_LFD
        spec.roleCheck = { category = rf, id = 11, members = {{}} }
        local stockCategory, stockID
        if ui then
            local stockMode = st.stockLFGMode
            H.stub(st, "stockLFGMode", function(category, id)
                stockCategory, stockID = category, id
                return stockMode(category, id)
            end)
            H.stub(ui, "GetLFGRoleUpdateMember", function() error("unexpected legacy member lookup") end)
        end
        H.stub(_G, "GetLFGRoleUpdateMember", function() error("unexpected legacy member lookup") end)
        st.character.set({lfg=spec})
        T.same({GetLFGMode(rf, 11)}, {"rolecheck"})
        if ui then T.same({stockCategory, stockID}, {rf, 11}) end
        T.eq(GetLFGMode(rf, 12), nil)
        T.eq(GetLFGMode(lfd, 11), nil)
        spec.roleCheck.category = lfd
        st.character.set({lfg=spec})
        T.eq(GetLFGMode(lfd, 12), "rolecheck")
        spec.queue = { category = lfd, id = 11, mode = "queued", submode = "empowered" }
        st.character.set({lfg=spec})
        T.same({GetLFGMode(lfd, 11)}, {"queued", "empowered"})
        spec.proposal = { category = lfd, id = 11 }
        st.character.set({lfg=spec})
        T.same({GetLFGMode(lfd, 11)}, {"proposal", "unaccepted"})
        spec.proposal = nil
        spec.queue.mode = "suspended"
        st.character.set({lfg=spec})
        T.eq(GetLFGMode(lfd, 11), "rolecheck")
        spec.roleCheck = nil
        st.character.set({lfg=spec})
        T.same({GetLFGMode(lfd, 11)}, {"suspended", "empowered"})
        spec.queue = nil
        spec.canTeleport=true
        spec.serverControlledBackfill=true
        st.character.set({lfg=spec,instance={lfgDungeonID=11}})
        T.eq(IsInLFGDungeon(),false)
        T.eq(IsAllowedToUserTeleport(),false)
        st.character.set({group={lfg=true,members={{name="One"}}}})
        T.ok(IsInLFGDungeon() and IsAllowedToUserTeleport() and IsServerControlledBackfill())
        if ui then
            T.same({ui.GetLFGMode(1)},{"lfgparty","teleport"})
            T.same({GetLFGMode(1)},{"lfgparty","teleport"})
            T.eq(WillAcceptInviteRemoveQueues(),false)
        end
        LFGTeleport(false)
        T.eq(st.character.state().lfg.teleportOut,nil)
        LFGTeleport(true)
        T.eq(st.character.state().lfg.teleportOut,true)
        T.ok(IsInLFGDungeon())
        spec.partyID=11
        st.character.set({lfg=spec,instance=false})
        T.eq(IsInLFGDungeon(),false)
        LFGTeleport(false)
        T.eq(st.character.state().lfg.teleportOut,false)
    end)
    test("area healer popup: " .. client .. " shows remaining time and permits cancellation", function()
        local st = uisClient(client,H.uiSourceDir(client))
        st.character.set({player={ghost=true,areaSpiritHealTime=8}})
        AcceptAreaSpiritHeal()
        local dialog = StaticPopup_Show("AREA_SPIRIT_HEAL")
        T.eq(dialog.timeleft,8)
        dialog:GetButton2():Click()
        T.eq(st.character.state().player.areaHealPending,nil)
        T.ok(UnitIsGhost("player"))
    end)
    test("session exit requests: " .. client .. " dispatch and cancel once without ending the session", function()
        local st = uisClient(client, H.uiSourceDir(client))
        local events = {}
        st.fireEvent = function(event)
            events[#events + 1] = event
            if event == "LOGOUT_CANCEL" then
                T.eq(st.exitRequest, nil)
                CancelLogout()
            end
        end

        Logout()
        Logout()
        Quit()
        T.same(st.exitRequest, { kind = "logout" })
        local camp = StaticPopupDialogs and StaticPopupDialogs.CAMP
        if H.uiSourceDir(client) then camp.OnCancel() else CancelLogout() end
        CancelLogout()
        Quit()
        T.same(st.exitRequest, { kind = "quit" })

        local quit = StaticPopupDialogs and StaticPopupDialogs.QUIT
        if H.uiSourceDir(client) then
            local dialog = StaticPopup_Show("QUIT")
            dialog:GetButton2():Click()
            Quit()
            dialog = StaticPopup_Show("QUIT")
            dialog:GetButton1():Click()
            T.eq(dialog.timeleft, 0)
        else
            CancelLogout()
            Quit()
            ForceQuit()
        end
        ForceQuit()
        CancelLogout()
        Logout()
        T.same(st.exitRequest, { kind = "quit", forced = true })
        T.same(events, {"PLAYER_CAMPING", "LOGOUT_CANCEL", "PLAYER_QUITING", "LOGOUT_CANCEL", "PLAYER_QUITING"})
        T.eq(IsLoggedIn(), true)

        st.character.reset()
        T.eq(st.exitRequest,nil)
        ForceLogout()
        T.same(st.exitRequest, { kind = "logout", forced = true })
        T.eq(IsLoggedIn(), true)
    end)
end

test("game event source: missing base, failed overrides and startup stay isolated", function()
    local prefix = "Interface/AddOns/Blizzard_Game/"
    local files = {
        ["Interface/AddOns/Blizzard_SharedXMLBase/Blizzard_SharedXMLBase.toc"] = "",
        [prefix .. "Blizzard_Game.toc"] = "Shared/GameEvent.lua\nShared/EventImplementation.lua\n[Game]/EventImplementation.lua\nStartup.lua\n",
        [prefix .. "Shared/EventImplementation.lua"] = [[function GameEvent.HandlePlayerCamping() return "base" end]],
        [prefix .. "Camelot/EventImplementation.lua"] = [[
function GameEvent.HandlePlayerCamping() return "leaked" end
error("incomplete override")]],
        [prefix .. "Startup.lua"] = [[function GameEvent.HandlePlayerCamping() return "startup" end]],
    }
    local st = uisClient("forever", W.tmpTree(files))
    T.eq(st.installedFrom["GameEvent.HandlePlayerCamping"], "fake_gameevent.lua")
    T.ok(st.uiSource.late.skipped["Blizzard_Game/Shared/EventImplementation.lua"])
    files[prefix .. "Shared/GameEvent.lua"] = "GameEvent = {}"
    st = uisClient("forever", W.tmpTree(files))
    T.eq(GameEvent.HandlePlayerCamping(), "base")
    T.ok(st.uiSource.late.skipped["Blizzard_Game/Camelot/EventImplementation.lua"])
end)

if H.uiSourceDir("forever") then
    test("LFG lock source: Forever role tooltip collects only the selected role's reasons", function()
        local st = uisClient("forever", H.uiSourceDir("forever"))
        T.eq(st.installedFrom.LFGRoleButton_LockReasonsTextTable, "blizzard-ui")
        st.character.set({lfg = {dungeons = {[11] = {roleLocks = {
            [1] = {{reason_id = 7, sub_reason = 1, reason_string = "Tank unavailable"}},
            [2] = {{reason_id = 7, sub_reason = 2, reason_string = "Healer unavailable"}},
        }}}}})
        T.same(LFGRoleButton_LockReasonsTextTable(11, 2), {["Healer unavailable"] = true})
        T.same(LFGRoleButton_LockReasonsTextTable(11, 3), {})
    end)

    test("aura tooltip source: Forever custom and target buttons route ordinary and private auras", function()
        local ui
        local st = uisClient("forever", H.uiSourceDir("forever"), nil, function(_, env) ui = env end)
        for _, file in ipairs({"Blizzard_AuraContainer/Blizzard_AuraButton.lua",
            "Blizzard_AuraContainer/Blizzard_CustomAuraButton.lua", "Blizzard_UnitFrame/Shared/TargetFrameAuraButton.lua"}) do
            T.eq(st.uiSource.late.skipped[file], nil, file)
        end
        local calls = {}
        local tooltip = {
            ShowAuraTooltip = ui.AuraButtonTooltipMixin.ShowAuraTooltip,
            SetUnitAuraByAuraInstanceID = function(_, unit, id) calls[1] = {unit, id} end,
            SetUnitPrivateAura = function(_, unit, id) calls[2] = {unit, id} end,
        }
        local aura = {auraType = ui.AuraContainerAuraDataType.Aura, auraInstanceID = 42}
        ui.CustomAuraButtonPrivateMixin:PopulateTooltip(tooltip, "player", aura)
        aura.isPrivate, aura.auraInstanceID = true, 73
        ui.TargetFrameAuraButtonPrivateMixin:PopulateTooltip(tooltip, "target", aura)
        T.same(calls, {{"player", 42}, {"target", 73}})
    end)

    test("game event source: packaged routing agrees with each active Forever table", function()
        local folder = H.uiSourceDir("forever")
        uisClient("forever", false)
        local callbacks, frame = nil, {}
        H.stub(GameEvent, "RegisterInternalEvents", function(t) callbacks = t end)
        for _, family in ipairs({"Shared","Mainline","Camelot","Hardcore"}) do
            local path = "/Blizzard_Game/"..family.."/EventRouting.lua"
            local file = assert(io.open(folder.."/Interface/AddOns"..path)
                or io.open(folder.."/AddOns"..path) or io.open(folder..path))
            local expected = {}
            for line in file:lines() do
                local event, handler = line:match('^%s*%["([A-Z_0-9]+)"%]%s*=%s*function%(%.%.%.%)%s*GameEvent%.(Handle%w+)')
                if event then expected[event] = handler end
            end
            file:close()
            if family == "Shared" then expected.CHAT_MSG_WHISPER = "HandleGMChatWhisper" end
            callbacks = nil
            GameEvent["Register"..family.."Events"]()
            T.ok(next(expected) and callbacks, family)
            local dispatched
            for event, handler in pairs(expected) do
                H.stub(GameEvent, handler, function(...) dispatched = {n=select("#",...), ...} end)
                dispatched = nil
                T.ok(callbacks[event], family.." "..event)
                callbacks[event](frame, event, "first", nil, 3, nil, nil, "GM", nil)
                T.same(dispatched, {n=9, frame, event, "first", nil, 3, nil, nil, "GM", nil}, event)
                H.stub(GameEvent, handler, nil)
            end
            for event in pairs(callbacks) do T.ok(expected[event], family.." "..event) end
        end
    end)
    test("game event source: shared countdown and cancellation follow popup lifetime", function()
        local st = uisClient("forever", H.uiSourceDir("forever"))
        local failed
        st.onUIFailure = function(path) failed = path end
        T.eq(st.installedFrom["GameEvent.HandlePlayerCamping"], "blizzard-ui")
        T.eq(st.installedFrom["GameEvent.InitEvents"], "fake_gameevent.lua")
        GameEvent.HandlePlayerCamping(nil, "PLAYER_CAMPING")
        T.eq(failed, nil)
        local d = StaticPopup_FindVisible("CAMP")
        T.eq(d:GetText(), " ")
        StaticPopup_OnUpdate(d, 1)
        T.eq(d:GetText(), StaticPopupDialogs.CAMP.text:format(19, SECONDS))
        GameEvent.HandleLogoutCancel(nil, "LOGOUT_CANCEL")
        T.eq(StaticPopup_FindVisible("CAMP"), nil)
        T.eq(failed, nil)
    end)
    test("game event source: family and client handlers use actual payloads and clear matching dialogs", function()
        local st = uisClient("forever", H.uiSourceDir("forever"))
        for file, err in pairs(st.uiSource.late.skipped) do
            if file:match("^Blizzard_Game/") then error(file .. " " .. err) end
        end
        local failed, message
        st.onUIFailure = function(path) failed = path end
        H.stub(UIErrorsFrame, "AddMessage", function(_, text) message = text end)
        GameEvent.HandlePingSystemError(nil, "PING_SYSTEM_ERROR", "busy")
        T.eq(message, "busy")
        StaticPopup_AddDefinition("DELETE_QUEST_ITEM", { text="Confirm %s" })
        GameEvent.HandleDeleteItemConfirm(nil, "DELETE_ITEM_CONFIRM", "Example", 1, nil, 1, "fixture")
        local d = StaticPopup_FindVisible("DELETE_QUEST_ITEM")
        T.eq(d.data.itemGUID, "fixture")
        StaticPopup_AddDefinition("RECOVER_CORPSE", { text="test" })
        local recovery = StaticPopup_Show("RECOVER_CORPSE")
        GameEvent.HandleCorpseOutOfRange(nil, "CORPSE_OUT_OF_RANGE")
        T.ok(d:IsShown() and not recovery:IsShown())
        T.eq(failed, nil)
    end)
end

test("audio alert source: incomplete settings cannot install a manager bound to placeholders", function()
    local dir = W.tmpTree({
        ["Interface/AddOns/Blizzard_SharedXMLBase/Blizzard_SharedXMLBase.toc"] = "",
        ["Interface/AddOns/Blizzard_SettingsDefinitions_Frame/Blizzard_SettingsDefinitions_Frame.toc"] = "Unrelated.lua\n",
        ["Interface/AddOns/Blizzard_SettingsDefinitions_Frame/Unrelated.lua"] = [[
CombatAudioAlertUtil = {}
function CombatAudioAlertUtil.GetCAACVarValueBool() return true end
        ]],
        ["Interface/AddOns/Blizzard_CombatAudioAlerts/Blizzard_CombatAudioAlerts.toc"] = "Blizzard_CombatAudioAlertManager.lua\n",
        ["Interface/AddOns/Blizzard_CombatAudioAlerts/Blizzard_CombatAudioAlertManager.lua"] = [[
local get = CombatAudioAlertUtil.GetCAACVarValueBool
CombatAudioAlertManagerMixin = {}
function CombatAudioAlertManagerMixin:IsSayCombatStartEnabled() return get("SAY_COMBAT_START_CVAR") end
        ]],
    })
    local st = uisClient("forever", dir)
    T.eq(st.installedFrom["CombatAudioAlertUtil.GetCAACVarValueBool"], "fake_combataudio.lua")
    T.eq(st.installedFrom["CombatAudioAlertManagerMixin.IsSayCombatStartEnabled"], "fake_combataudio.lua")
    T.ok(st.uiSource.late.skipped["Blizzard_CombatAudioAlerts/Blizzard_CombatAudioAlertManager.lua"])
end)

for _, client in ipairs({"era", "forever"}) do
    local source = H.uiSourceDir(client)
    if source then
        test("audio alert source: " .. client .. " uses current CVar and specialization settings", function()
            local st = uisClient(client, source)
            for id, err in pairs(st.uiSource.late.skipped) do
                if id:find("CombatAudioAlert") then error(id .. " " .. err) end
            end
            T.eq(st.installedFrom["CombatAudioAlertManagerMixin.IsSayCombatStartEnabled"], "blizzard-ui")
            T.eq(st.installedFrom["CombatAudioAlertUtil.GetCAACVarValueNumber"], "blizzard-ui")
            T.eq(st.installedFrom["C_CombatAudioAlert.GetSpecSetting"], "capi-state")
            local manager, failure = CombatAudioAlertManagerMixin
            st.onUIFailure = function(path) failure = path end
            SetCVar("CAASayCombatStart", "0")
            T.eq(manager:IsSayCombatStartEnabled(), false)
            SetCVar("CAASayCombatStart", "1")
            T.eq(manager:IsSayCombatStartEnabled(), true)
            SetCVar("CAAPartyHealthFrequency", -10)
            T.eq(manager:GetPartyHealthRelativeFrequencyScalingValue(), 1.5)
            SetCVar("CAAPartyHealthFrequency", 10)
            T.eq(manager:GetPartyHealthRelativeFrequencyScalingValue(), .5)
            local setting = Enum.CombatAudioAlertSpecSetting.Resource1Percent
            T.ok(C_CombatAudioAlert.SetSpecSetting(setting, 2))
            T.eq(manager:IsSayPlayerResource1Enabled(), true)
            T.eq(CombatAudioAlertUtil.GetFormattedString({formatStr = "%s=%d", divideByTen = true}, "hp", 39), "hp=3")
            T.eq(failure, nil)
        end)
        test("audio alert source: " .. client .. " settings callbacks refresh and settle preview requests", function()
            local st = uisClient(client, source, {start=1, frameStep=.05})
            local manager = Mixin(CreateFrame("Frame"), CombatAudioAlertManagerMixin)
            local refresh, preview, defaults, failure = 0, {}, false
            st.onUIFailure = function(path) failure = path end
            H.stub(SettingsPanel, "CheckIsSettingDefaults", function() return defaults end)
            function manager:RefreshEvents() refresh = refresh + 1 end
            function manager:PlaySample(category) preview[#preview + 1] = category end
            manager:OnLoad()
            T.eq(failure, nil)
            T.ok(manager:IsEventRegistered("PLAYER_ENTERING_WORLD"))
            local registry = st.uiSource.env.CVarCallbackRegistry
            registry:OnEvent("CVAR_UPDATE", "CAAPlayerHealthPercent", "2")
            T.eq(refresh, 1)
            T.eq(manager:IsSayPlayerHealthEnabled(), true)
            defaults = true
            registry:OnEvent("CVAR_UPDATE", "CAAPlayerHealthPercent", "0")
            T.eq(refresh, 1)
            T.eq(manager:IsSayPlayerHealthEnabled(), false)
            defaults = false
            registry:OnEvent("CVAR_UPDATE", "CAAVolume", "30")
            registry:OnEvent("CVAR_UPDATE", "CAAPlayerHealthVolume", "60")
            local group = Enum.CombatAudioAlertCategory
            if client == "forever" then
                T.eq(#preview, 0)
                st.advance(.25)
                T.same(preview, {group.PlayerHealth})
            else
                T.same(preview, {group.General, group.PlayerHealth})
            end
            T.eq(failure, nil)
        end)
    end
end

local function alertClient(client, clock)
    local st = uisClient(client, H.uiSourceDir(client), clock)
    st.onUIFailure = function(path) error("client callback failed: "..path) end
    return st
end

for _, client in ipairs({"era", "forever"}) do
    local function activeAlert(q)
        for f in q.alertFramePool:EnumerateActive() do return f end
        error("expected visible alert")
    end
    test("alert setup: " .. client .. " pool reference retains its target without exposing it", function()
        alertClient(client)
        local p = AchievementAlertSystem.alertFramePool
        T.eq(select("#", p:private()), 0)
        local weak = setmetatable({}, {__mode="v"})
        local function make()
            local target = {}
            weak[1] = target
            return ProxyUtil.CreateProxy(target, {})
        end
        local proxy = make()
        collectgarbage()
        T.ok(weak[1])
        T.eq(select("#", proxy:private()), 0)
        ProxyUtil.ReleasePrivateReference(proxy)
        collectgarbage()
        T.eq(weak[1], nil)
        T.eq(proxy.private, nil)
    end)
    test("alert setup: " .. client .. " achievements restore shield state and criteria read live data", function()
        alertClient(client)
        H.stub(_G, "GetAchievementInfo", function(id)
            return id, "Badge"..id, id == 2 and 0 or 100, true, nil,nil,nil,nil,nil, 700+id, nil, id == 3
        end)
        local q = AchievementAlertSystem
        T.ok(q:ShowAlert(1, true))
        local f = activeAlert(q)
        T.eq(f.id, 1)
        T.eq(f.Name:GetText(), "Badge1")
        T.eq(f.Shield.Points:IsShown(), false)
        T.eq(f:GetHeight(), client == "era" and 88 or 101)
        T.ok(AchievementAlertFrame_SetUp(f, 3))
        T.eq(f.GuildName:IsShown(), true)
        T.eq(f:GetHeight(), 104)
        T.eq(f.Shield.Points:GetText(), "100")
        T.ok(q.setUpFunction(f, 2))
        T.eq(f.GuildName:IsShown(), false)
        T.eq(f.Shield.Points:IsShown(), true)
        T.eq(f.Icon.Texture:GetTexture(), 702)
        T.ok(CriteriaAlertSystem:ShowAlert(1, "First"))
        local row = activeAlert(CriteriaAlertSystem)
        T.eq(row.Name:GetText(), "First")
        T.eq(row.Icon.Texture:GetTexture(), 701)
        T.eq(row.id, 1)
    end)
    test("alert setup: " .. client .. " collection alerts share display without mixing identities", function()
        alertClient(client)
        H.stub(C_MountJournal, "GetMountInfoByID", function() return "Steed", 1, 371 end)
        H.stub(C_ToyBox, "GetToyInfo", function() return 7,"Kite",761,false,false,3 end)
        H.stub(C_PetJournal, "GetPetInfoByPetID", function() return 2,"Paws",1,0,1,2,false,"Cat",991 end)
        H.stub(C_PetJournal, "GetPetStats", function() return 50,50,1,2,3 end)
        for _, data in ipairs({{NewMountAlertSystem,"mountID","Steed",371,client == "era" and 4 or 1}, {NewToyAlertSystem,"toyID","Kite",761,3}, {NewPetAlertSystem,"petID","Paws",991,2}}) do
            local q = data[1]
            T.ok(q:ShowAlert(7))
            local f = activeAlert(q)
            T.eq(f[data[2]], 7)
            T.eq(f.Icon:GetTexture(), data[4])
            T.eq(f.Name:GetText(), ITEM_QUALITY_COLORS[data[5]].hex..data[3].."|r")
            T.eq(f.IconBorder:GetAtlas(), LOOT_BORDER_BY_QUALITY[data[5]])
        end
    end)
    test("alert setup: " .. client .. " honor and delivery preserve payload and client-specific fields", function()
        alertClient(client)
        T.ok(HonorAwardedAlertSystem:ShowAlert(18))
        T.eq(activeAlert(HonorAwardedAlertSystem).Amount:GetText(), "18 Honor")
        local q = client == "era" and StorePurchaseAlertSystem or EntitlementDeliveredAlertSystem
        T.ok(q:ShowAlert(3, 123, "Reward", 81, "abc"))
        local f = activeAlert(q)
        T.eq(f.Title:GetText(), "Reward")
        T.eq(f.payloadID, 81)
        T.eq(f.payloadGUID, client == "era" and "abc" or nil)
        T.eq(f.Icon:GetTexture(), 123)
    end)
    test("alert queues: " .. client .. " addon queues use live limits, independent reasons and priority order", function()
        local st = alertClient(client, {start=1, frameStep=.1})
        local seen = {}
        local function setup(f, id) seen[id] = f end
        local q = AlertFrame:AddQueuedAlertFrameSubSystem("TestNotice", setup, 1, 2)
        T.ok(q and q:GetAlertContainer() == AlertFrame)
        local s = AlertFrame:AddSimpleAlertFrameSubSystem("SimpleNotice", setup)
        T.ok(s:ShouldAlwaysReplace())
        AlertFrame:SetAlertsEnabled(false, "one")
        AlertFrame:SetAlertsEnabled(false, "two")
        local event = AlertFrame:GetScript("OnEvent")
        for _, name in ipairs({"FIRST_FRAME_RENDERED", "VARIABLES_LOADED", "PLAYER_ENTERING_WORLD"}) do
            event(AlertFrame, name)
        end
        st.advance(.1)
        T.ok(q:AddAlert(1) and q:AddAlert(2))
        T.eq(q:AddAlert(3), false)
        s:AddAlert(4)
        s:AddAlert(5)
        AlertFrame:SetAlertsEnabled(true, "one")
        T.eq(next(seen), nil)
        AlertFrame:SetSubSystemAnchorPriority(s, 1)
        AlertFrame:SetAlertsEnabled(true, "two")
        T.ok(seen[1] and seen[5] and not seen[4])
        T.eq(select(2, seen[1]:GetPoint()), seen[5])
        T.eq(q:GetNumQueuedAlerts(), 1)
        if client == "forever" then
            local parent = CreateFrame("Frame")
            AlertFrame:SetFullScreenFrame(parent, "HIGH")
            T.eq(seen[1]:GetParent(), parent)
            T.eq(seen[1]:GetFrameStrata(), "HIGH")
            AlertFrame:ClearFullScreenFrame()
            T.eq(seen[1]:GetParent(), UIParent)
        end
    end)
    test("alert queues: " .. client .. " unresolved setup lowers confidence only on display", function()
        local st = alertClient(client)
        local stop = H.recordEmptyCalls(st, { "@tests/test_level9_uisource.lua" })
        local q = AchievementAlertSystem
        q:QueueAlert("private")
        T.eq(#st.peekEmptyCalls(), 0)
        q:ShowAlert("private")
        local rows = stop()
        T.eq(rows[1] and rows[1].name, "AchievementAlertSystem.setUpFunction")
        T.eq(rows[1].args, nil)
    end)
    test("alert queues: " .. client .. " runner follows delivered login events and actual render notification", function()
        local toc = client == "era" and ERA or FOREVER
        T.eq(ok(9, function(ctx)
            local enabled = AlertFrame:AreAlertsEnabled()
            if not enabled then ctx.fire("FIRST_FRAME_RENDERED"); ctx.advance(.1) end
            return enabled, AlertFrame:AreAlertsEnabled()
        end, toc), client == "era" and "returned [true, true]" or "returned [false, true]")
    end)
    test("alert queues: " .. client .. " census limits, overwrite policy and nil arguments", function()
        alertClient(client)
        local q = AchievementAlertSystem
        T.eq(q:GetAlertContainer(), AlertFrame)
        T.eq(q:GetNumQueuedAlerts(), 0)
        T.eq(q.alertFramePool:GetTemplate(), "AchievementAlertFrameTemplate")
        T.eq(AlertFrame:AreAlertsEnabled(), false)
        for i = 1, 6 do T.ok(q:AddAlert(i, nil, false, nil)) end
        T.eq(q:AddAlert(7), false)
        T.eq(q:GetNumQueuedAlerts(), 6)
        T.eq(q.queuedAlerts[1].numElements, 4)
        T.eq(q.queuedAlerts[1][3], false)
        T.eq(CriteriaAlertSystem:AddAlert("criteria"), client == "forever")
        local simple = DungeonCompletionAlertSystem
        simple:AddAlert("first")
        simple:AddAlert("last")
        T.eq(simple:GetNumQueuedAlerts(), 1)
        T.eq(simple.queuedAlerts[1][1], "last")
        T.eq(NewMountAlertSystem:ShouldAlwaysReplace(), client == "era" and true or nil)
        for i = 1, 12 do T.ok(LootAlertSystem:AddAlert(i)) end
        T.eq(LootAlertSystem:GetNumQueuedAlerts(), 12)
        T.eq(LootUpgradeAlertSystem:GetNumQueuedAlerts(), 0)
    end)
    test("alert queues: " .. client .. " lifecycle unlocks once and respects predicates", function()
        local st = alertClient(client, { start = 1, frameStep = .1 })
        local q, received = AchievementAlertSystem, {}
        q.setUpFunction = function(frame, ...)
            received[#received+1] = {frame, select("#", ...), ...}
        end
        local allow = false
        q:SetCanShowMoreConditionFunc(function() return allow end)
        q:AddAlert(5, nil, "end")
        local event = AlertFrame:GetScript("OnEvent")
        event(AlertFrame, "VARIABLES_LOADED")
        event(AlertFrame, "PLAYER_ENTERING_WORLD")
        if client == "forever" then
            T.eq(AlertFrame:AreAlertsEnabled(), false)
            event(AlertFrame, "FIRST_FRAME_RENDERED")
            T.eq(AlertFrame:AreAlertsEnabled(), false)
            st.advance(.1)
        end
        T.ok(AlertFrame:AreAlertsEnabled())
        T.eq(#received, 0)
        allow = true
        T.ok(q:CheckQueuedAlerts())
        T.eq(received[1][2], 3)
        T.eq(received[1][5], "end")
        T.eq(q:GetNumVisibleAlerts(), 1)
        T.eq(q:GetNumQueuedAlerts(), 0)
        received[1][1]:Hide()
        T.eq(q:GetNumVisibleAlerts(), 0)
        AlertFrame:SetAlertsEnabled(false, "hold")
        T.ok(q:AddAlert(6))
        T.eq(q:GetNumQueuedAlerts(), 1)
        AlertFrame:SetAlertsEnabled(true, "hold")
        T.eq(received[2][3], 6)
        T.eq(received[1][1], received[2][1])
    end)
    test("alert queues: " .. client .. " queued coalescing, failed setup and localization hooks", function()
        alertClient(client)
        local q, hooks, merged = WorldQuestCompleteAlertSystem, 0, {}
        q:AddLocalizationHook(function() hooks = hooks + 1 end)
        q.coalesceFunction = function(frame, id, value)
            if frame.match == id then merged[#merged+1] = value; return 2 end
            return 1
        end
        q.setUpFunction = function(frame, id) frame.match = id; return id ~= 0 end
        q:AddAlert(7)
        q:AddCoalesceData(7, "merged")
        T.ok(q:ShowAlert(7))
        T.same(merged, {"merged"})
        T.eq(q:ShowAlert(0), false)
        T.eq(q:GetNumVisibleAlerts(), 1)
        T.ok(q:ShowAlert(8))
        T.eq(hooks, 2)
        T.eq(q:GetNumVisibleAlerts(), 2)
        if client == "forever" then
            q:SetShouldIgnoreAlertsFunction(function() return true end)
            T.eq(q:AddAlert(5), false)
            T.eq(q:GetNumQueuedAlerts(), 1)
        end
    end)
end

test("alert setup: Forever housing, activity, profession and initiative state", function()
    alertClient("forever")
    local function one(q, ...)
        T.ok(q:ShowAlert(...))
        for f in q.alertFramePool:EnumerateActive() do return f end
    end
    local home = one(HousingItemEarnedAlertFrameSystem, {itemName="Door", itemType=Enum.HousingItemToastType.Room})
    T.eq(home.DecorName:GetText(), "Door")
    T.eq(home.Icon:GetTexture(), "Interface\\Icons\\INV_12PH_ArtisanalRooms")
    T.eq(home.LightRays:GetAlpha(), 0)
    T.eq(one(InitiativeTaskCompleteAlertFrameSystem, "Build").TaskName:GetText(), "Build")
    H.stub(C_PerksActivities, "GetPerksActivityInfo", function() return {activityName="Test"} end)
    local f = one(MonthlyActivityAlertSystem, 42)
    T.eq(f.Name:GetText(), "Test")
    T.eq(f.id, 42)
    H.stub(C_TradeSkillUI, "GetTradeSkillDisplayName", function() return "Mining" end)
    H.stub(C_TradeSkillUI, "GetTradeSkillTexture", function() return 321 end)
    local skill = one(SkillLineSpecsUnlockedAlertSystem, 12, 13)
    T.eq(skill.Icon:GetTexture(), 321)
    T.eq(skill.tradeSkillID, 13)
    T.eq(skill.skillLineID, 12)
end)

test("alert setup: Forever scene, power and referral rewards", function()
    alertClient("forever")
    H.stub(C_WarbandScene, "GetWarbandSceneEntry", function() return {name="Camp",quality=2} end)
    local f = NewWarbandSceneAlertSystem.alertFramePool:Acquire()
    NewWarbandSceneAlertSystem.setUpFunction(f, 9)
    T.eq(f.warbandSceneID, 9)
    T.eq(f.Name:GetText(), ITEM_QUALITY_COLORS[2].hex.."Camp|r")
    H.stub(C_LegendaryCrafting, "GetRuneforgePowerInfo", function(id) return {name="Power",iconFileID=id} end)
    local power = NewRuneforgePowerAlertSystem.alertFramePool:Acquire()
    NewRuneforgePowerAlertSystem.setUpFunction(power, 16)
    T.eq(power:GetPowerID(), 16)
    T.eq(power.Icon:GetTexture(), 16)
    T.ok(power:IsEventRegistered("RUNEFORGE_POWER_INFO_UPDATED"))
    local raf = RafRewardDeliveredAlertSystem.alertFramePool:Acquire()
    RafRewardDeliveredAlertSystem.setUpFunction(raf, 1, 99, "Bonus", 7, true, Enum.RecruitAFriendRewardsVersion.VersionTwo)
    T.eq(raf.payloadID, 7)
    T.eq(raf.FancyBackground:IsShown(), true)
    T.eq(raf.StandardBackground:IsShown(), false)
    T.eq(raf.Watermark:IsShown(), false)
end)

test("alert setup: Era challenge reward reuse hides stale slots", function()
    alertClient("era")
    local q = ChallengeModeAlertSystem
    local f = q.alertFramePool:Acquire()
    q.setUpFunction(f, 3, 1, 72000, 25, {{rewardID=41,isCurrency=true}})
    T.eq(f.mapID, 3)
    T.eq(f.time:GetText(), "00:01:12.000")
    T.eq(f.reward1.moneyAmount, 25)
    T.eq(f.reward2.itemID, 41)
    T.ok(f.reward2:IsShown())
    q.setUpFunction(f, 4, 1, 74000, 0, {})
    T.eq(f.reward1:IsShown(), false)
    T.eq(f.reward2:IsShown(), false)
end)

test("alert setup: Forever delayed cosmetic data cannot repaint a recycled toast", function()
    alertClient("forever", {start=1, frameStep=.1})
    local pending = {}
    H.stub(C_TransmogCollection, "GetSourceInfo", function(id) return {itemID=id+10} end)
    H.stub(C_TransmogCollection, "GetSourceIcon", function(id) return id end)
    H.stub(Item, "CreateFromItemID", function(_, id)
        return {
            ContinueOnItemLoad = function(_, fn) pending[id] = fn end,
            GetItemName = function() return "Item"..id end,
            GetItemQuality = function() return 3 end,
        }
    end)
    local q = NewCosmeticAlertFrameSystem
    T.ok(q:ShowAlert(1))
    local f
    for row in q.alertFramePool:EnumerateActive() do f = row end
    T.eq(f.itemModifiedAppearanceID, 1)
    T.eq(f.Icon:GetTexture(), 1)
    T.eq(#f.timers, 5)
    local timer = f.timers[1]
    f:Hide()
    T.ok(timer:IsCancelled())
    T.eq(#f.timers, 0)
    T.ok(q:ShowAlert(2))
    T.eq(f.itemModifiedAppearanceID, 2)
    pending[12]()
    pending[11]()
    T.eq(f.Name:GetText(), ITEM_QUALITY_COLORS[3].hex.."Item12|r")
    T.eq(f.Icon:GetTexture(), 2)
end)

test("popup source: only successful definition files supply census callbacks", function()
    local prefix = "Interface/AddOns/Blizzard_StaticPopup_Game/"
    local dir = W.tmpTree({
        ["Interface/AddOns/Blizzard_SharedXMLBase/Blizzard_SharedXMLBase.toc"] = "",
        [prefix .. "Blizzard_StaticPopup_Game.toc"] = "GameDialogDefs.lua\n[Family]\\GameDialogDefs.lua\nGameDialog.lua\n",
        [prefix .. "GameDialogDefs.lua"] = [[
StaticPopupDialogs["CAMP"] = {
    text = "waiting",
    button1 = "OK",
    OnAccept = function(d) d.accepted = StaticPopupDialogs.CAMP.text end,
    NotInCensus = function() end,
}
StaticPopupDialogs.CONFIRM_PURCHASE_NONREFUNDABLE_ITEM = {
    OnCancel = function() return 13 end,
    OnAccept = function() end,
}
StaticPopupDialogs.NONEXISTENT = { text = "leak" }
        ]],
        [prefix .. "Classic/GameDialogDefs.lua"] = [[
StaticPopupDialogs.CAMP.OnAccept = function(d) d.failed = true end
StaticPopupDialogs.CAMP.text = "escaped"
error("failed extension")
        ]],
        [prefix .. "GameDialog.lua"] = [[StaticPopupDialogs.CAMP.text = "panel loaded"]],
    })
    local st = uisClient("era", dir)
    T.eq(st.installedFrom["StaticPopupDialogs.CAMP.OnAccept"], "blizzard-ui")
    local row = StaticPopupDialogs.CONFIRM_PURCHASE_NONREFUNDABLE_ITEM
    T.eq(row.OnCancel(), 13)
    T.ok(H.emptyBody(row.OnAccept))
    T.ok(not st.clientHooks["StaticPopupDialogs.CONFIRM_PURCHASE_NONREFUNDABLE_ITEM.OnAccept"])
    T.ok(not st.clientHooks["StaticPopupDialogs.CONFIRM_PURCHASE_NONREFUNDABLE_ITEM.OnCancel"])
    T.eq(StaticPopupDialogs.NONEXISTENT, nil)
    T.eq(StaticPopupDialogs.CAMP.NotInCensus, nil)
    -- Keep the captured client string even when the local tree differs.
    T.eq(StaticPopupDialogs.CAMP.text, "%d %s until logout")
    local d = StaticPopup_Show("CAMP")
    T.eq(d:GetText(), " ")
    StaticPopupDialogs.CAMP.text = "live"
    d:GetButton1():Click()
    T.eq(d.accepted, "live")
    T.eq(d.failed, nil)
    T.ok(st.uiSource.late.skipped["Blizzard_StaticPopup_Game/Classic/GameDialogDefs.lua"])
end)

for _, client in ipairs({"era", "forever"}) do
    test("chat config source: " .. client .. " only matching census rows get callbacks and failed files stay isolated", function()
        local root = "Interface/AddOns/Blizzard_ChatFrame/"
        local dir = W.tmpTree({
            ["Interface/AddOns/Blizzard_SharedXMLBase/Blizzard_SharedXMLBase.toc"] = "",
            [root .. "Blizzard_ChatFrame.toc"] = "Missing.lua\nConfig.lua\nBroken.lua\n",
            [root .. "Missing.lua"] = [[
COMBAT_CONFIG_MESSAGESOURCES_TO[1].checked = function() return "escaped" end
error("no base")
            ]],
            [root .. "Config.lua"] = [[
CHAT_CONFIG_CHAT_LEFT = {
    [1] = { type = "SAY", checked = function() return "ok" end, func = function() error("handler failed") end,
        disabled = C_Debug.ToggleDebugCharInfo, extra = function() end },
    [2] = { type = "WRONG", checked = function() return "wrong" end },
    [999] = { checked = function() return "absent" end },
    [3] = false,
}
            ]],
            [root .. "Broken.lua"] = [[
CHAT_CONFIG_CHAT_LEFT[1].checked = function() return "failed" end
error("bad extension")
            ]],
        })
        local st = uisClient(client, dir)
        T.eq(CHAT_CONFIG_CHAT_LEFT[1].checked(), "ok")
        -- This control must alias an actual census stub. A modeled function
        -- (including the conditional dashboard query) is a valid callback.
        T.eq(type(C_Debug.ToggleDebugCharInfo), "function")
        T.eq(C_Debug.ToggleDebugCharInfo, st.generated["C_Debug.ToggleDebugCharInfo"])
        T.eq(st.installedFrom["CHAT_CONFIG_CHAT_LEFT.#1.disabled"], "fake_chatconfig.lua")
        T.eq(CHAT_CONFIG_CHAT_LEFT[1].extra, nil)
        T.eq(CHAT_CONFIG_CHAT_LEFT[999], nil)
        T.eq(CHAT_CONFIG_CHAT_LEFT[2].type, "EMOTE")
        T.eq(st.installedFrom["CHAT_CONFIG_CHAT_LEFT.#2.checked"], "fake_chatconfig.lua")
        T.eq(st.installedFrom["COMBAT_CONFIG_MESSAGESOURCES_TO.#1.checked"], "fake_chatconfig.lua")
        CHATCONFIG_SELECTED_FILTER = {filters={{destFlags={unit=true}}}}
        T.eq(COMBAT_CONFIG_MESSAGESOURCES_TO[1].checked(), true)
        local failure
        st.onUIFailure = function(path) failure = path end
        CHAT_CONFIG_CHAT_LEFT[1].func()
        T.eq(failure, "CHAT_CONFIG_CHAT_LEFT.#1.func")
    end)
    local source = H.uiSourceDir(client)
    if source then
        test("chat config source: " .. client .. " chat subscriptions and combat flags follow live settings", function()
            local st = uisClient(client, source)
            T.eq(st.installedFrom["CHAT_CONFIG_CHAT_LEFT.#1.checked"], "blizzard-ui")
            T.eq(st.installedFrom["COMBAT_CONFIG_MESSAGESOURCES_BY.#1.func"], "blizzard-ui")
            local failed
            st.onUIFailure = function(path) failed = path end
            CURRENT_CHAT_FRAME_ID = 4
            local row = CHAT_CONFIG_CHAT_LEFT[1]
            T.eq(row.checked(), false)
            row.func(nil, true)
            T.eq(row.checked(), true)
            T.eq(GetChatWindowMessages(4), "SAY")
            T.ok(ChatFrame4:IsEventRegistered("CHAT_MSG_SAY"))
            row.func(nil, false)
            T.eq(row.checked(), false)
            T.eq(select("#", GetChatWindowMessages(4)), 0)
            st.capi.set({ social = { disabled = true } })
            T.eq(row.disabled(), true)
            st.capi.set({ social = { canReceive = false } })
            T.eq(row.disabled(), client == "forever")
            st.capi.set({ social = { canReceive = true } })
            T.eq(row.disabled(), false)
            CHATCONFIG_SELECTED_FILTER = {filters = {{eventList = {}}}}
            local death = COMBAT_CONFIG_MESSAGETYPES_MISC[client == "era" and 4 or 3]
            death.func(nil, true)
            T.eq(CHATCONFIG_SELECTED_FILTER.filters[1].eventList.UNIT_DIED, true)
            T.eq(CHATCONFIG_SELECTED_FILTER.filters[1].eventList.UNIT_DISSIPATES, true)
            local by = COMBAT_CONFIG_MESSAGESOURCES_BY[1]
            T.eq(by.checked(), true)
            by.func(nil, false)
            T.eq(by.checked(), false)
            CHATCONFIG_SELECTED_FILTER.filters[1].sourceFlags = { unit = true }
            T.eq(by.disabled(), true)
            T.eq(COMBAT_CONFIG_MESSAGESOURCES_BY[2].hidden(), true)
            T.eq(failed, nil)
        end)
    end
end

for _, client in ipairs({"era", "forever"}) do
    if H.uiSourceDir(client) then
        test("popup source: " .. client .. " reports only reviewed empty dialog callbacks", function()
            local st = uisClient(client, H.uiSourceDir(client))
            local seen = {}
            st.onDefault = function(path) seen[#seen+1] = path end
            local row = StaticPopupDialogs.CONFIRM_PURCHASE_NONREFUNDABLE_ITEM
            T.eq(select("#", row.OnCancel({}, {})), 0)
            T.eq(seen[1], "StaticPopupDialogs.CONFIRM_PURCHASE_NONREFUNDABLE_ITEM.OnCancel")
            T.ok(not st.emptyHooks[StaticPopupDialogs.CONFIRM_REFUND_TOKEN_ITEM.OnCancel])
            row.OnCancel = function() return 42 end
            T.eq(row.OnCancel(), 42)
            T.eq(#seen, 1)
            if client == "forever" then
                StaticPopupDialogs.CONFIRM_GUILD_RENAME_REFUND.OnCancel()
                T.eq(seen[2], "StaticPopupDialogs.CONFIRM_GUILD_RENAME_REFUND.OnCancel")
            end
        end)
        test("popup source: " .. client .. " loads shared and family callbacks and reports runtime failures", function()
            local st = uisClient(client, H.uiSourceDir(client))
            for file, err in pairs(st.uiSource.late.skipped) do
                if file:find("Blizzard_StaticPopup_Game/", 1, true) then error(file .. " " .. err) end
            end
            T.eq(st.installedFrom["StaticPopupDialogs.CONFIRM_OVERWRITE_EQUIPMENT_SET.OnAccept"], "blizzard-ui")
            T.eq(st.installedFrom["StaticPopupDialogs.GENERIC_CONFIRMATION.OnShow"], "blizzard-ui")
            local seen
            st.onUIFailure = function(path) seen = path end
            StaticPopupDialogs.GENERIC_CONFIRMATION.OnAccept({}, {})
            T.eq(seen, "StaticPopupDialogs.GENERIC_CONFIRMATION.OnAccept")
        end)
    end
    test("popup state: " .. client .. " countdown text defers formatting until a clock update", function()
        uisClient(client, H.uiSourceDir(client))
        local d = StaticPopup_Show("CAMP")
        T.eq(d:GetText(), " ")
        StaticPopup_SetTimeLeft(d, 62)
        StaticPopup_OnUpdate(d, 1)
        T.eq(d:GetText(), StaticPopupDialogs.CAMP.text:format(2, MINUTES))
        StaticPopup_OnUpdate(d, 2)
        T.eq(d:GetText(), StaticPopupDialogs.CAMP.text:format(59, SECONDS))
        T.eq(GameDialogDefsUtil.GetDefaultExpirationText(d, nil, 60), StaticPopupDialogs.CAMP.text:format(1, MINUTES))
    end)
    test("popup state: " .. client .. " generic input validates text and dispatches edits once", function()
        uisClient(client, H.uiSourceDir(client))
        local received
        StaticPopup_ShowCustomGenericInputBox({text = "Enter %s", text_arg1 = "value", maxLetters = 8,
            callback = function(text) received = text end})
        local _, d = StaticPopup_Visible("GENERIC_INPUT_BOX")
        T.ok(d and d:GetEditBox():IsShown())
        T.eq(d:GetText(), "Enter value")
        local edit = d:GetEditBox()
        T.eq(edit:GetMaxLetters(), 8)
        edit:SetText("   ")
        T.eq(d:GetButton1():IsEnabled(), false)
        edit:GetScript("OnEnterPressed")(edit)
        T.ok(d:IsShown() and not received)
        edit:SetText("value")
        edit:GetScript("OnEnterPressed")(edit)
        T.eq(received, "value")
        T.ok(not d:IsShown() and edit:GetText() == "")
    end)
    test("popup state: " .. client .. " dropdowns separate immediate actions and confirmed selection", function()
        uisClient(client, H.uiSourceDir(client))
        local chosen, options = {}, {{text="A", value=12}, {text="B", value=34}}
        local function pick(value) chosen[#chosen+1] = value end
        StaticPopup_ShowGenericDropdown("Choose", pick, options, true, 12)
        local d = StaticPopup_FindVisible("GENERIC_DROP_DOWN")
        T.ok(d and d.selection == 12)
        T.eq(d:GetText(), "Choose")
        d.Dropdown:Pick(2)
        T.ok(d:IsShown() and d.selection == 34 and #chosen == 0)
        d:GetButton1():Click()
        StaticPopup_ShowGenericDropdown("Again", pick, options, false)
        T.ok(d:IsShown() and not d:GetButton1():IsShown())
        d.Dropdown:Pick(1)
        T.same(chosen, {34,12})
        T.eq(d:IsShown(), false)
    end)
    test("popup state: " .. client .. " key handling skips disabled buttons and spinner restores events", function()
        local st = uisClient(client, H.uiSourceDir(client), { start = 5 })
        local result
        StaticPopup_AddDefinition("CT_PRESS", {text="Press", button1="ok", button2="cancel", enterClicksFirstButton=true,
            OnCancel=function() result="cancel" end})
        local d = StaticPopup_Show("CT_PRESS")
        d:GetButton1():Disable()
        StaticPopup_OnKeyDown(d, "ENTER")
        T.eq(result, "cancel")
        d = StaticPopup_Show("CT_PRESS")
        local oldHide = d:GetScript("OnHide")
        local function start() result = "waiting" end
        local function finish(_, _, ready) return ready end
        T.ok(StaticPopup_OnAcceptWithSpinner(start, finish, {"BAG_UPDATE"}, .5, d))
        T.eq(result, "waiting")
        T.ok(d:IsEventRegistered("BAG_UPDATE") and not d:GetButton2():IsEnabled())
        st.advance(.6)
        T.ok(d.Spinner:IsShown())
        d:GetScript("OnEvent")(d, "BAG_UPDATE", false)
        T.ok(d:IsShown())
        d:GetScript("OnEvent")(d, "BAG_UPDATE", true)
        T.eq(d:GetScript("OnHide"), oldHide)
        T.ok(not d:IsShown() and not d.Spinner:IsShown() and not d:IsEventRegistered("BAG_UPDATE"))
        d = StaticPopup_Show("CT_PRESS")
        StaticPopup_OnAcceptWithSpinner(start, finish, {"BAG_UPDATE"}, .5, d)
        d:Hide()
        st.advance(.6)
        T.eq(d.Spinner:IsShown(), false)
    end)
    test("popup state: " .. client .. " veto precedes replacement and queued dialogs wait in order", function()
        uisClient(client, H.uiSourceDir(client))
        local log = {}
        StaticPopup_AddDefinition("CT_ONE", { text = "hello %s", button1 = "before", exclusive = true,
            OnCancel = function(d, data) log[#log+1] = d and "cancel" or data end })
        StaticPopup_SetButtonText("CT_ONE", 1, "after")
        StaticPopup_AddShowCondition(function(_, data) if data ~= "blocked" then return true end end)
        local first = StaticPopup_Show("CT_ONE", "a")
        T.eq(first:GetButton1():GetText(), "after")
        T.eq(StaticPopup_Show("CT_ONE", "b", nil, "blocked"), nil)
        T.same(log, {"blocked"})
        StaticPopup_Queue("CT_ONE", "c", nil, false, nil, function() log[#log+1] = "hidden" end)
        StaticPopup_Queue("CT_ONE", "d")
        StaticPopup_CheckQueuedDialogs()
        T.eq(first:GetText(), "hello a")
        first:Hide()
        StaticPopup_CheckQueuedDialogs()
        T.eq(first:GetText(), "hello c")
        T.eq(first.data, false)
        StaticPopup_HideAll()
        T.same(log, {"blocked", "hidden"})
        StaticPopup_CheckQueuedDialogs()
        T.eq(first:GetText(), "hello d")
    end)
    test("popup state: " .. client .. " notification, explicit acknowledgement and special dialogs", function()
        uisClient(client, H.uiSourceDir(client))
        StaticPopup_AddDefinition("CT_KEEP", { text = "keep", explicitAcknowledge = true })
        local keep = StaticPopup_Show("CT_KEEP")
        StaticPopup_ShowNotification(nil, nil, "saved")
        local d = StaticPopup_FindVisible("NOTIFICATION_GENERIC")
        T.eq(d:GetText(), "saved")
        T.ok(StaticPopup_IsLastDisplayedFrame(d))
        StaticPopup_HideAll()
        T.ok(keep:IsShown() and not d:IsShown())
        StaticPopup_ShowNotification("CT_", "EVENT", "again")
        StaticPopup_HideAllExcept("CT_EVENT")
        T.ok(not keep:IsShown() and d:IsShown())
        StaticPopup_HideNotification("CT_", "EVENT")
        T.eq(StaticPopup_IsAnyDialogShown(), false)
        local special = CreateFrame("Frame")
        special:Hide()
        StaticPopupSpecial_Show(special)
        T.ok(StaticPopup_IsSpecial(special) and StaticPopup_IsAnyDialogShown())
        local count = 0
        StaticPopup_ForEachShownDialog(function(frame) T.eq(frame, special); count = count + 1 end)
        T.eq(count, 1)
        StaticPopup_HideAll()
        T.eq(special:IsShown(), false)
    end)
    test("popup state: " .. client .. " confirmation, links and inserted frame release", function()
        uisClient(client, H.uiSourceDir(client))
        local visits, child = {}, CreateFrame("Frame")
        child:Hide()
        local function record(d, link, text) visits[#visits+1] = d.which .. link .. text end
        StaticPopup_AddDefinition("CT_LINK", {text="Confirm", button1="OK", hasEditBox=true,
            OnHyperlinkClick=record, OnHyperlinkEnter=record, OnHyperlinkLeave=record,
            OnCloseClicked=function(d, data) visits[#visits+1] = data end})
        local d = StaticPopup_Show("CT_LINK", nil, nil, "close", child)
        T.ok(child:IsShown() and child:GetParent() == d)
        local box = d:GetEditBox()
        box:SetText("yes ")
        StaticPopup_StandardConfirmationTextHandler(box, "YES")
        T.eq(d:GetButton1():IsEnabled(), false)
        box:SetText("yes")
        StaticPopup_StandardConfirmationTextHandler(box, "YES")
        T.ok(d:GetButton1():IsEnabled())
        StaticPopup_OnHyperlinkEnter(d, "A", "1")
        StaticPopup_OnHyperlinkClick(d, "B", "2")
        StaticPopup_OnHyperlinkLeave(d, "C", "3")
        StaticPopup_OnCloseButtonClicked(CreateFrame("Button", nil, d), "LeftButton")
        StaticPopup_OnHyperlinkClick(d, "D", "4")
        T.same(visits, {"CT_LINKA1", "CT_LINKB2", "CT_LINKC3", "close"})
        T.ok(not child:IsShown() and child:GetParent() == nil and d.insertedFrame == nil)
    end)
    test("popup state: " .. client .. " timers, delayed acceptance and progress follow the dialog clock", function()
        uisClient(client, H.uiSourceDir(client))
        local expired, count = 0, 0
        StaticPopup_AddDefinition("CT_WAIT", {text="Wait", button1="OK", acceptDelay=2, progressBar=true, timeout=10,
            GetExpirationSubText=function(_, data, left) return data .. left end,
            OnAcceptDelayExpired=function() expired = expired + 1 end,
            OnUpdate=function() count = count + 1 end})
        local d = StaticPopup_Show("CT_WAIT", nil, nil, "left ")
        T.eq(d:GetButton1():IsEnabled(), false)
        StaticPopup_SetProgressBarTime(d, 8, 5)
        StaticPopup_OnUpdate(d, 1)
        T.eq(d.SubText:GetText(), "left 4")
        T.eq(d.ProgressBarFill:GetWidth(), (d.ProgressBarBorder:GetWidth()-8)/2)
        StaticPopup_OnUpdate(d, 1)
        T.ok(d:GetButton1():IsEnabled() and d:GetButton1():GetText() == "OK")
        StaticPopup_UpdateProgressBar(d, 0)
        T.eq(d.ProgressBarFill:IsShown(), false)
        StaticPopup_SetTimeLeft(d, 1)
        StaticPopup_OnUpdate(d, 1)
        T.eq(d:IsShown(), false)
        T.eq(expired, 1)
        T.eq(count, 2)
    end)
    test("popup state: " .. client .. " removing and readding the last pool frame changes capacity", function()
        uisClient(client, H.uiSourceDir(client))
        StaticPopup_AddDefinition("CT_POOL", { text = "test", multiple = true })
        StaticPopup_RemoveDialog(StaticPopup4)
        for n = 1, 3 do T.ok(StaticPopup_Show("CT_POOL", nil, nil, n)) end
        T.eq(StaticPopup_Show("CT_POOL", nil, nil, 4), nil)
        StaticPopup_AddDialog(StaticPopup4)
        T.eq(StaticPopup_Show("CT_POOL", nil, nil, 4), StaticPopup4)
        StaticPopup_HideAll()
        StaticPopup_AddDefinition("CT_FIXED", {text="fixed", AnchorDialogFrame=function(d) d:SetPoint("CENTER") end})
        local fixed = StaticPopup_Show("CT_FIXED")
        T.eq(fixed:GetPoint(), "CENTER")
        T.eq(StaticPopup_IsLastDisplayedFrame(fixed), false)
    end)
    test("popup state: " .. client .. " parent overrides, anchors and hidden updates", function()
        local st = uisClient(client, H.uiSourceDir(client), {start=1, frameStep=.5})
        local parent = CreateFrame("Frame")
        StaticPopup_AddDefinition("CT_STACK", {text="Wait", timeout=5, multiple=true})
        local a = StaticPopup_Show("CT_STACK", nil, nil, 1)
        StaticPopup_SetFullScreenFrame(parent)
        local b = StaticPopup_Show("CT_STACK", nil, nil, 2)
        T.ok(a:GetParent() == parent and b:GetParent() == parent)
        T.eq(select(2, b:GetPoint()), a)
        StaticPopup_UpdateAll(1)
        T.eq(a.timeleft, 5)
        parent:Hide()
        local c = StaticPopup_Show("CT_STACK", nil, nil, 3)
        T.ok(c:IsShown() and not c:IsVisible())
        T.eq(StaticPopup_FindVisible("CT_STACK", 3), c)
        StaticPopup_UpdateAll(1)
        T.eq(a.timeleft, 4)
        T.eq(c.timeleft, 4)
        c:Hide()
        T.eq(StaticPopup_FindVisible("CT_STACK", 3), nil)
        st.advance(1)
        T.eq(a.timeleft, 3)
        StaticPopup_ClearFullScreenFrame()
        st.advance(1)
        T.eq(a.timeleft, 2)
        T.eq(a:GetParent(), UIParent)
        T.eq(b:GetParent(), UIParent)
    end)
end

test("panel event lifetime: startup stays isolated and later frames and callbacks receive events",function()
    local prefix="Interface/AddOns/Blizzard_DamageMeter/"
    local dir=W.tmpTree({
        ["Interface/AddOns/Blizzard_SharedXMLBase/Blizzard_SharedXMLBase.toc"]="Base.lua\n",
        ["Interface/AddOns/Blizzard_SharedXMLBase/Base.lua"]="local loaded=true",
        [prefix.."Blizzard_DamageMeter.toc"]="Events.lua\n",
        [prefix.."Events.lua"]=[[
local make,registry=CreateFrame,EventRegistry
local startup=make("Frame")
startup:RegisterEvent("PLAYER_LOGIN")
local count=0
registry:RegisterFrameEventAndCallback("PLAYER_LOGIN",function() count=count+100 end,startup)
DamageMeterMixin={}
function DamageMeterMixin:GetSessionWindow()
    local active=make("Frame")
    active:RegisterEvent("PLAYER_LOGIN")
    registry:RegisterFrameEventAndCallback("PLAYER_LOGIN",function() count=count+1 end,active)
    return startup,active,function() return count end
end
        ]],
    })
    local st=uisClient("forever",dir)
    T.eq(st.installedFrom["DamageMeterMixin.GetSessionWindow"],"blizzard-ui")
    local startup,active,count=DamageMeterMixin:GetSessionWindow()
    T.eq(startup:IsEventRegistered("PLAYER_LOGIN"),false)
    T.ok(active:IsEventRegistered("PLAYER_LOGIN"))
    EventRegistry:TriggerEvent("PLAYER_LOGIN")
    T.eq(count(),1)
end)

test("quest tracker source: failed overrides leave base methods intact and cannot edit the census", function()
    local prefix = "Interface/AddOns/Blizzard_ObjectiveTracker/"
    local dir = W.tmpTree({
        ["Interface/AddOns/Blizzard_SharedXMLBase/Blizzard_SharedXMLBase.toc"] = "Events.lua\n",
        ["Interface/AddOns/Blizzard_SharedXMLBase/Events.lua"] = [[
EventUtil = {}
function EventUtil.ContinueAfterAllEvents(_,first,second)
    if first=="PLAYER_ENTERING_WORLD" and second=="VARIABLES_LOADED" then error("registered an XML login handler") end
end
        ]],
        [prefix .. "Blizzard_ObjectiveTracker.toc"] = "Base.lua\n[Game]/Blizzard_QuestObjectiveTrackerOverride.lua [AllowLoadGameType camelot]\n",
        [prefix .. "Base.lua"] = [[
EventUtil.ContinueAfterAllEvents(function() end, "PLAYER_ENTERING_WORLD", "VARIABLES_LOADED")
QuestObjectiveTrackerMixin = {}
function QuestObjectiveTrackerMixin:CanShowTimerBar() return true end
function RegisterUnitWatch() error("shadowed hand model") end
        ]],
        [prefix .. "Camelot/Blizzard_QuestObjectiveTrackerOverride.lua"] = [[
function QuestObjectiveTrackerMixin:CanShowTimerBar() return false end
function CampaignQuestObjectiveTrackerMixin:ShouldDisplayQuest() return "leaked" end
error("incomplete override")
        ]],
    })
    local st = uisClient("forever", dir)
    T.eq(st.installedFrom["QuestObjectiveTrackerMixin.CanShowTimerBar"], "blizzard-ui")
    T.eq(QuestObjectiveTrackerMixin:CanShowTimerBar(), true)
    T.eq(CampaignQuestObjectiveTrackerMixin.ShouldDisplayQuest, st.generated["CampaignQuestObjectiveTrackerMixin.ShouldDisplayQuest"])
    T.eq(st.installedFrom.RegisterUnitWatch, "fake_final.lua")
    T.ok(st.uiSource.late.skipped["Blizzard_ObjectiveTracker/Camelot/Blizzard_QuestObjectiveTrackerOverride.lua"])
end)

if H.uiSourceDir("forever") then
    test("quest tracker source: Forever filters campaign and disabled quests, inherits timer and layout behavior", function()
        local st = uisClient("forever", H.uiSourceDir("forever"))
        for path, err in pairs(st.uiSource.late.skipped) do
            if path:find("^Blizzard_ObjectiveTracker/") then error(path .. " " .. err) end
        end
        local failure
        st.onUIFailure = function(path) failure = path end
        local main, campaign = QuestObjectiveTrackerMixin, CampaignQuestObjectiveTrackerMixin
        T.eq(st.installedFrom["CampaignQuestObjectiveTrackerMixin.CanShowTimerBar"], "blizzard-ui")
        T.eq(main:CanShowTimerBar(), false)
        T.eq(campaign:CanShowTimerBar(), false)
        local q = { GetQuestClassification = function(self) return self.category end,
            IsDisabledForSession = function(self) return self.disabled end }
        q.category = Enum.QuestClassification.Campaign
        T.eq(main:ShouldDisplayQuest(q), false)
        T.eq(campaign:ShouldDisplayQuest(q), true)
        q.disabled = true
        T.eq(campaign:ShouldDisplayQuest(q), false)
        q.disabled, q.category = false, 0
        T.eq(main:ShouldDisplayQuest(q), true)
        q.isTask = true
        T.eq(main:ShouldDisplayQuest(q), false)
        local f = CreateFrame("Frame")
        Mixin(f, campaign)
        f.contentsHeight, f.bottomSpacing = 15, 3
        f:SetHeightModifier("a", 7)
        f:SetHeightModifier("b", 5)
        T.eq(f:GetHeight(), 30)
        f:ClearHeightModifier("a")
        T.eq(f:GetHeight(), 23)
        T.eq(failure, nil)
    end)

    test("quest tracker source: manager moves modules between registered containers", function()
        local st = uisClient("forever", H.uiSourceDir("forever"))
        local m, module = ObjectiveTrackerManager, {}
        T.eq(st.installedFrom["ObjectiveTrackerManager.AddContainer"], "blizzard-ui")
        local function container()
            return {
                OnAdded = function(self, alpha) self.alpha = alpha end,
                AddModule = function(self, value) self.member = value end,
                RemoveModule = function(self) self.member = nil end,
                HasAnyModules = function(self) return self.member ~= nil end,
            }
        end
        local a, b = container(), container()
        m:AddContainer(a)
        T.eq(a.alpha, 0)
        m:SetModuleContainer(module, a)
        T.ok(m:HasAnyModules() and a.member == module)
        m:SetModuleContainer(module, b)
        T.eq(m:GetContainerForModule(module), a)
        m:AddContainer(b)
        m:SetModuleContainer(module, b)
        T.ok(a.member == nil and b.member == module)
        T.eq(m:GetContainerForModule(module), b)
        T.eq(QuestObjectiveTrackerMixin.GetContextMenuParent(module), b)
        T.eq(st.installedFrom["ObjectiveTrackerManager.poolCollection.private"], "blizzard-ui")
        local problems = {}
        st.onUIFailure = function(name) problems[#problems + 1] = name end
        local parent = CreateFrame("Frame")
        local first, fresh = m:AcquireFrame(parent, "QuestObjectiveLineTemplate")
        T.same(problems, {})
        T.ok(first and fresh and first.template == "QuestObjectiveLineTemplate")
        m:ReleaseFrame(first)
        local again, secondFresh = m:AcquireFrame(parent, first.template)
        T.ok(again == first and not secondFresh)
        T.same(problems, {})
    end)
end

test("raid notices: late source supplies helpers before fallback models", function()
    local dir = W.tmpTree({
        ["Interface/AddOns/Blizzard_SharedXMLBase/Blizzard_SharedXMLBase.toc"] = "",
        ["Interface/AddOns/Blizzard_AddOnList/Blizzard_AddOnList.toc"] = "Notices.lua\n",
        ["Interface/AddOns/Blizzard_AddOnList/Notices.lua"] = [[
function RaidNotice_AddMessage(frame, text) frame.delivered = text end
        ]],
    })
    local st = uisClient("era", dir)
    T.eq(st.installedFrom.RaidNotice_AddMessage, "blizzard-ui")
    RaidNotice_AddMessage(RaidWarningFrame, "delivered")
    T.eq(RaidWarningFrame.delivered, "delivered")
    T.eq(st.installedFrom.RaidNotice_Clear, "fake_blizzard.lua")
end)

for _, client in ipairs({ "era", "forever" }) do
    test("raid notices: " .. client .. " frame updates retire expired messages", function()
        local st = uisClient(client, H.uiSourceDir(client), { start = 1, precise = true, frameStep = 0.5 })
        RaidNotice_AddMessage(RaidWarningFrame, "short", {r=0,g=1,b=0}, 3)
        T.eq(RaidWarningFrame:IsShown(), true)
        local _, err = st.advance(5)
        T.eq(err, nil)
        T.eq(RaidWarningFrame:IsShown(), false)
    end)
    test("raid notices: " .. client .. " clock fades independently of text scaling", function()
        uisClient(client, H.uiSourceDir(client))
        local t, slot = 0, CreateFrame("Frame")
        H.stub(_G, "GetTime", function() return t end)
        slot.SetTextHeight = function(self, h) self.size = h end
        RaidNotice_FadeInit(slot)
        T.eq(slot:IsShown(), false)
        T.eq(slot.holdTime, 0.2)
        FadingFrame_Show(slot)
        local timings = { RAID_NOTICE_MIN_HEIGHT = 20, RAID_NOTICE_MAX_HEIGHT = 30,
            RAID_NOTICE_SCALE_UP_TIME = 0.2, RAID_NOTICE_SCALE_DOWN_TIME = 0.4 }
        if client == "era" then slot.scrollTime = 0 else FadingFrame_StartTextScaling(slot) end
        t = 0.1
        RaidNotice_UpdateSlot(slot, timings, 0.2, true)
        T.eq(slot.size, 30)
        T.eq(slot:GetAlpha(), 128 / 255)
        t = 1.9
        RaidNotice_UpdateSlot(slot, timings, 0.05, true)
        T.eq(slot.size, 27)
        T.eq(math.floor(slot:GetAlpha() * 100 + 0.5), 50)
        t = 4
        RaidNotice_UpdateSlot(slot, timings, 1, true)
        T.eq(slot.size, 20)
        T.eq(slot:IsShown(), false)
    end)
end

test("raid notices: era retains longer slot and copies color and expiry on rotation", function()
    uisClient("era", H.uiSourceDir("era"))
    local frame, red, blue = RaidWarningFrame, {r=1,g=0,b=0}, {r=0,g=0,b=1}
    RaidNotice_AddMessage(frame, nil, red)
    T.eq(frame:IsShown(), false)
    RaidNotice_AddMessage(frame, "first", red, 1)
    T.eq(frame.slot1.holdTime, 1)
    RaidNotice_AddMessage(frame, "second", blue, 0)
    RaidNotice_AddMessage(frame, "third", red, 6)
    T.eq(frame.slot1:GetText(), "second")
    T.eq(frame.slot1:GetTextColor(), 0)
    T.eq(frame.slot1.holdTime, 10)
    T.eq(frame.slot2.holdTime, 3)
    RaidNotice_AddMessage(frame, "last", red)
    T.eq(frame.slot1_text, "second")
    T.eq(frame.slot2:GetText(), "last")
    RaidNotice_Clear(frame)
    T.eq(frame.slot2:IsShown(), false)
    RaidNotice_OnUpdate(frame, 0)
    T.eq(frame:IsShown(), false)
end)

test("raid notices: Forever chains debuffs and boss emotes after the lowest active message", function()
    uisClient("forever", H.uiSourceDir("forever"))
    local f, debuff, emote = RaidWarningFrame, DeadlyDebuffFrame, PrivateRaidBossEmoteFrameAnchor
    T.eq(debuff:IsShown(), false)
    local function anchor(region, target, side)
        T.eq(region:GetNumPoints(), 1)
        local p, rel, edge = region:GetPoint()
        T.eq(p, "TOP")
        T.eq(rel, target)
        T.eq(edge, side)
    end
    RaidWarningUtil.UpdateCenterScreenAnchors()
    anchor(debuff, f, "TOP")
    anchor(emote, f, "TOP")
    RaidWarningUtil.AddMessage("one", {r=1,g=0,b=0}, 1)
    anchor(debuff, f:GetLowestMessage(), "BOTTOM")
    anchor(emote, f:GetLowestMessage(), "BOTTOM")
    debuff:Show()
    RaidWarningUtil.UpdateCenterScreenAnchors()
    anchor(emote, debuff, "BOTTOM")
    f:ClearMessages()
    anchor(debuff, f, "TOP")
    anchor(emote, debuff, "BOTTOM")
end)

for _, client in ipairs({"era", "forever"}) do
    if H.uiSourceDir(client) then
        test("stock helpers: "..client.." fractional seconds and checkbox alias", function()
            local st = uisClient(client, H.uiSourceDir(client))
            st.onUIFailure = function(path) error(path) end
            T.eq(st.installedFrom.ConvertSecondsToUnits, "blizzard-ui")
            local units = ConvertSecondsToUnits(90061.25)
            T.eq(units.days, 1)
            T.eq(units.milliseconds, .25)
            T.eq(st.installedFrom.UICheckButtonFontString_SetParentKeyAlias, "blizzard-ui")
            local button = CreateFrame("CheckButton")
            local label = button:CreateFontString()
            UICheckButtonFontString_SetParentKeyAlias(label)
            T.eq(button.text, label)
            T.eq(button.Text, nil)
        end)
    end
end

if H.uiSourceDir("forever") then
    test("stock helpers: Forever collection shortcuts load before choosing a page", function()
        local st = uisClient("forever", H.uiSourceDir("forever"))
        st.onUIFailure = function(path) error(path) end
        local loaded, requested, closest = false
        H.stub(_G, "LoadAddOnWithErrorHandling", function(name) requested = name return loaded end)
        H.stub(_G, "CollectionsJournal", CreateFrame("Frame"))
        H.stub(_G, "ToyBox", {})
        H.stub(_G, "HeirloomsJournal", { SetFindClosestUpgradeablePage = function(_, value) closest = value end })
        CollectionsJournal:Hide()
        ToggleToyCollection(123)
        ShowHeirloomsJournalToClosestUpgradeablePage()
        T.eq(requested, "Blizzard_Collections")
        T.eq(ToyBox.autoPageToCollectedToyID, nil)
        T.eq(closest, nil)
        T.eq(CollectionsJournal:IsShown(), false)
        loaded = true
        ToggleToyCollection(123)
        T.eq(ToyBox.autoPageToCollectedToyID, 123)
        T.eq(CollectionsJournal.selectedTab, 3)
        ShowHeirloomsJournalToClosestUpgradeablePage()
        T.eq(closest, true)
        T.eq(CollectionsJournal.selectedTab, 4)
        T.eq(CollectionsJournal:IsShown(), true)
        T.eq(st.installedFrom.ToggleToyCollection, "blizzard-ui")
        T.eq(st.installedFrom.ShowHeirloomsJournalToClosestUpgradeablePage, "blizzard-ui")
    end)
end

if H.uiSourceDir("era") then
    test("stock helpers: Era tooltip initializes the template clamp and fonts", function()
        local st = uisClient("era", H.uiSourceDir("era"))
        st.onUIFailure = function(path) error(path) end
        local tip = CreateFrame("GameTooltip", "StockHelperTip", UIParent, "GameTooltipTemplate")
        tip.TextLeft1 = tip.TextLeft1 or tip:CreateFontString()
        tip.textLeft1Font = GameFontNormal
        SharedTooltip_OnLoad(tip)
        T.eq(select(3, tip:GetClampRectInsets()), 25)
        T.eq(tip.TextLeft1:GetFontObject(), GameFontNormal)
        T.eq(st.installedFrom.SharedTooltip_OnLoad, "blizzard-ui")
    end)
end

test("time helpers: Era localizes the noon marker without changing escaped tokens", function()
    uisClient("era", H.uiSourceDir("era"))
    H.stub(_G, "date", function(fmt, hour) if fmt == "*t" then return {hour=hour} end return fmt end)
    T.eq(BetterDate("%p + %p / %%p", 12), TIMEMANAGER_PM .. " + " .. TIMEMANAGER_PM .. " / %%p")
end)

test("time helpers: Forever selects the largest last-online unit and preserves escaped time tokens", function()
    uisClient("forever", H.uiSourceDir("forever"))
    local t = TimeUtil
    T.eq(t.GetRecentTimeDate(), LASTONLINE_MINS)
    T.eq(t.GetRecentTimeDate(0,nil,0,2), format(LASTONLINE_HOURS, 2))
    T.eq(t.GetRecentTimeDate(0,0,3,2), format(LASTONLINE_DAYS, 3))
    T.eq(t.GetRecentTimeDate(0,4,3,2), format(LASTONLINE_MONTHS, 4))
    T.eq(t.GetRecentTimeDate(5,4,3,2), format(LASTONLINE_YEARS, 5))
    H.stub(_G, "date", function(fmt, hour) if fmt == "*t" then return {hour=hour} end return fmt end)
    T.eq(t.BetterDate("%p + %p / %%p", 11), TIMEMANAGER_AM .. " + " .. TIMEMANAGER_AM .. " / %%p")
    T.eq(t.BetterDate("%p", 12), TIMEMANAGER_PM)
end)

test("raid notices: forever forwards to global frame, reserves slots and clears the supplied target", function()
    uisClient("forever", H.uiSourceDir("forever"))
    local frame, color, target = RaidWarningFrame, {r=1,g=0,b=0}, {}
    function target:ClearMessages() self.cleared = true end
    RaidNotice_AddMessage(target, "first", color, 1)
    T.eq(frame:GetFirstMessage():GetText(), "first")
    T.eq(frame:GetFirstMessage().holdTime, 1)
    RaidNotice_Clear(target)
    T.eq(target.cleared, true)
    RaidNotice_AddMessage(target, "second", color, 7)
    for i = 1, 3 do RaidWarningUtil.AddMessage("boss" .. i, color, 0, 2) end
    T.eq(frame:GetActiveMessageCount(), 4)
    T.eq(frame:GetFirstMessage():GetText(), "first")
    T.eq(frame:GetLowestMessage():GetText(), "boss3")
    T.eq(frame:GetSortedMessages()[3]:GetText(), "boss2")
    RaidWarningUtil.ClearBossEmotes()
    T.eq(frame:GetActiveMessageCount(), 2)
    RaidNotice_Clear(frame)
    T.eq(frame:GetActiveMessageCount(), 0)
    T.eq(frame:IsShown(), false)
end)

for _, client in ipairs({ "era", "forever" }) do
    local source = H.uiSourceDir(client)
    if source then
        test("configured UI source survives addon reload for " .. client, function()
            W.withState(9, function(ctx)
                T.eq(ctx.uiSourceInstalled("Accumulate"), true)
                T.eq(Accumulate({2, 3}), 5)
                ctx.reload()
                T.eq(ctx.uiSourceInstalled("Accumulate"), true)
                T.eq(Accumulate({4, 3}), 7)
            end, client == "era" and ERA or FOREVER, nil, source)
        end)
        test("configured UI source installs functions for " .. client, function()
            local report = uisClient(client, source).uiSource
            T.ok(report and not report.error, report and report.error or "no source report")
            T.ok(#report.loaded > 0 and #report.installed > 0, "no UI source functions installed for " .. client)
        end)
    end
end

for _, client in ipairs({ "era", "forever" }) do
    test("unit popup source: " .. client .. " shared mixins precede overrides and missing bases stay isolated", function()
        local shared = "Interface/AddOns/Blizzard_UnitPopupShared/"
        local popup = "Interface/AddOns/Blizzard_UnitPopup/"
        local dir = W.tmpTree({
            ["Interface/AddOns/Blizzard_SharedXMLBase/Blizzard_SharedXMLBase.toc"] = "",
            [shared .. "Blizzard_UnitPopupShared" .. (client == "era" and "_Classic" or "") .. ".toc"] = "Shared.lua\n",
            [shared .. "Shared.lua"] = [[
UnitPopupTradeButtonMixin = {}
function UnitPopupTradeButtonMixin:IsEnabled(ctx) return not ctx.blocked end
function UnitPopup_OpenMenu() return "unexpected replacement" end
            ]],
            [popup .. "Blizzard_UnitPopup" .. (client == "era" and "_Vanilla" or "") .. ".toc"] = "[Game]/Buttons.lua\nMissing.lua\n",
            [popup .. (client == "era" and "Vanilla" or "Camelot") .. "/Buttons.lua"] = [[
function UnitPopupTradeButtonMixin:GetInteractDistance() return 2 end
_G.PopupLoadSentinel = true
            ]],
            [popup .. "Missing.lua"] = [[
function UnitPopupInspectButtonMixin:CanShow() return "escaped" end
error("broken extension")
            ]],
        })
        local st = uisClient(client, dir)
        T.eq(UnitPopupTradeButtonMixin:IsEnabled({ blocked = true }), false)
        T.eq(UnitPopupTradeButtonMixin:GetInteractDistance(), 2)
        T.eq(st.installedFrom["UnitPopupTradeButtonMixin.GetInteractDistance"], "blizzard-ui")
        T.ok(st.installedFrom.UnitPopup_OpenMenu ~= "blizzard-ui")
        T.eq(rawget(_G, "PopupLoadSentinel"), nil)
        T.eq(UnitPopupInspectButtonMixin:CanShow({}), false)
        T.ok(st.uiSource.late.skipped["Blizzard_UnitPopup/Missing.lua"])
    end)
    local source = H.uiSourceDir(client)
    if source then
        test("unit popup source: " .. client .. " client menu registration, inherited methods and availability", function()
            local st = uisClient(client, source)
            for path, err in pairs(st.uiSource.late.skipped) do
                if path:match("^Blizzard_UnitPopup") then error(path .. " " .. err) end
            end
            T.eq(st.installedFrom["UnitPopupTradeButtonMixin.IsChecked"], "blizzard-ui")
            T.eq(UnitPopupTradeButtonMixin:IsChecked({}), false)
            T.eq(UnitPopupTradeButtonMixin:GetInteractDistance(), 2)
            T.eq(UnitPopupSharedUtil.IsPlayerOffline({ isOffline = true }), true)
            T.eq(UnitPopupSharedUtil.IsPlayerOffline({ accountInfo = { gameAccountInfo = { isOnline = true } } }), false)
            if client == "era" then T.eq(UnitPopupDuelToTheDeathButtonMixin:GetInteractDistance(), 3)
            else T.eq(UnitPopupAchievementButtonMixin:GetInteractDistance(), 1) end
            local menu = UnitPopupManager:GetMenu("SELF")
            T.ok(menu and menu:GetEntries()[1], "client SELF menu has its first entry")
            T.eq(UnitPopupManager:GetMenu("UNKNOWN_POPUP"), nil)
            T.ok(st.installedFrom.UnitPopup_OpenMenu ~= "blizzard-ui")
        end)
    end
end

for _, client in ipairs({ "era", "forever" }) do
    test("map and chat source: " .. client .. " incomplete extensions cannot mutate census mixins", function()
        local folder = "Interface/AddOns/Blizzard_SharedMapDataProviders/"
        local dir = W.tmpTree({
            ["Interface/AddOns/Blizzard_SharedXMLBase/Blizzard_SharedXMLBase.toc"] = "",
            [folder .. "Blizzard_SharedMapDataProviders.toc"] = "Broken.lua\nProvider.lua\n",
            [folder .. "Broken.lua"] = [[
function MapCanvasDataProviderMixin:GetMap() return "escaped" end
error("missing base")
            ]],
            [folder .. "Provider.lua"] = [[
GroupMembersDataProviderMixin = {}
function GroupMembersDataProviderMixin:ShouldShowUnit(unit) return unit == "player" end
            ]],
        })
        local st = uisClient(client, dir)
        T.eq(GroupMembersDataProviderMixin:ShouldShowUnit("player"), true)
        T.ok(MapCanvasDataProviderMixin:GetMap() ~= "escaped")
        T.ok(st.installedFrom["MapCanvasDataProviderMixin.GetMap"] ~= "blizzard-ui")
    end)

    local source = H.uiSourceDir(client)
    if source then
        test("map and chat source: " .. client .. " provider inheritance and speech toggles", function()
            local st = uisClient(client, source)
            local provider = CreateFromMixins(GroupMembersDataProviderMixin)
            local map = {}
            MapCanvasDataProviderMixin.OnAdded(provider, map)
            T.eq(provider:GetMap(), map)
            T.eq(provider:ShouldShowUnit("party"), true)
            provider:SetUnitPinSize("party", 0)
            T.eq(provider:ShouldShowUnit("party"), false)
            T.eq(provider:ShouldShowUnit("player"), true)
            T.eq(st.installedFrom["GroupMembersDataProviderMixin.GetMap"], "blizzard-ui")
            T.eq(TextToSpeechFrame_SetChatTypeEnabled("SAY", true), true)
            T.eq(C_TTSSettings.GetChatTypeEnabled("SAY"), true)
            T.eq(TextToSpeechFrame_ToggleChatTypeEnabled("SAY"), false)
            T.eq(TextToSpeechFrame_ToggleChannelEnabled({ name = "Trade" }), true)
            T.eq(C_TTSSettings.GetChannelEnabled({ name = "Trade" }), true)
            T.ok(st.installedFrom.TextToSpeechFrame_MessageEventHandler ~= "blizzard-ui")
        end)
    end
end

for _, client in ipairs({ "era", "forever" }) do
    test("widget source: " .. client .. " honors cooldown client and secure file boundaries", function()
        local name = "Blizzard_CooldownViewer"
        local folder = "Interface/AddOns/" .. name .. "/"
        local dir = W.tmpTree({
            ["Interface/AddOns/Blizzard_SharedXMLBase/Blizzard_SharedXMLBase.toc"] = "",
            [folder .. name .. ".toc"] = "## AllowLoadGameType: standard, camelot\nSettings.lua\nCooldownViewerSecure.lua [LoadIntoEnvironment secure]\n",
            [folder .. "Settings.lua"] = "CooldownViewerLayoutManagerMixin = {}",
            [folder .. "CooldownViewerSecure.lua"] = "error('secure file loaded')",
        })
        local U = dofile("tests/fake_uisource.lua")
        U.loadfile = loadfile
        local index = U.index(dir .. "/Interface/AddOns", client, true)
        T.eq(index.text[name .. "/Settings.lua"] ~= nil, client == "forever")
        T.eq(index.text[name .. "/CooldownViewerSecure.lua"], nil)
    end)
    local source = H.uiSourceDir(client)
    if source then
        test("widget source: " .. client .. " scale, paging, talent data and cooldown layouts", function()
            local st = uisClient(client, source)
            local widget = CreateFrame("Frame")
            widget:SetSize(80, 30)
            widget:SetScale(0.5)
            T.eq(UIWidgetBaseTemplateMixin.GetWidgetWidth(widget), 40)
            T.eq(UIWidgetBaseTemplateMixin.GetWidgetHeight(widget), 15)
            local page = CreateFromMixins(PagingControlsMixin)
            page.currentPage, page.maxPages, page.UpdateControls = 1, 4, function() end
            local changes = 0
            page.overridePagedContentFrame = { OnPageChanged = function() changes = changes + 1 end }
            T.eq(page:SetCurrentPage(8), true)
            T.eq(page:GetCurrentPage(), 4)
            T.eq(page:SetCurrentPage(5), false)
            T.eq(changes, 1)
            local talent = CreateFromMixins(TalentDisplayMixin)
            T.eq(talent:GetSpellID(), nil)
            talent.definitionInfo = { spellID = 123 }
            T.eq(talent:GetSpellID(), 123)
            if client == "forever" then
                local layout = CreateFromMixins(CooldownViewerLayoutManagerMixin)
                T.eq(layout:IsLoaded(), false)
                layout.layouts, layout.serializer = {}, { IsLoaded = function() return true end }
                T.eq(layout:IsLoaded(), true)
                local viewer = Mixin(CreateFrame("Frame"), CooldownViewerMixin)
                viewer.GetItemContainerFrame = function(self) return self end
                viewer.GetPandemicStateFrameTemplate = function() end
                viewer.UpdateShownState = function() end
                viewer.Selection = CreateFrame("Frame", nil, viewer)
                viewer:OnLoad()
                local item = {}
                viewer:RegisterAuraInstanceIDItemFrame(42, item)
                viewer:RegisterAuraInstanceIDItemFrame(42, item)
                T.eq(#viewer.auraInstanceIDToItemFramesMap[42], 1)
                viewer:UnregisterAuraInstanceIDItemFrame(42, item)
                T.eq(viewer.auraInstanceIDToItemFramesMap[42], nil)
            end
            T.eq(st.installedFrom["UIWidgetBaseTemplateMixin.GetWidgetWidth"], "blizzard-ui")
        end)
    end
end

if H.uiSourceDir("forever") then
    test("widget source: chat filters still get their private array factory", function()
        uisClient("forever", H.uiSourceDir("forever"))
        local registry = ChatFrameUtil.CreateMessageEventFilterRegistry()
        local filter = function() return true end
        registry:AddFilter("CHAT_MSG_SAY", filter)
        T.eq(registry:ProcessFilters(nil, "CHAT_MSG_SAY", "message"), true)
        registry:RemoveFilter("CHAT_MSG_SAY", filter)
        T.eq(registry:ProcessFilters(nil, "CHAT_MSG_SAY", "message"), false)
    end)
end

for _, client in ipairs({ "era", "forever" }) do
    test("hook coverage: " .. client .. " packaged calls report defaults and late definitions replace only empty hooks", function()
        local st = uisClient(client, false)
        H.taint(st)
        local stop = H.recordEmptyCalls(st, { "@tests/" })
        local seen
        hooksecurefunc("ContainerFrameItemButton_OnClick", function(link) seen = link end)
        ContainerFrameItemButton_OnClick("item:1")
        T.eq(seen, "item:1")
        local rows = stop()
        T.eq(rows[1] and rows[1].name, "ContainerFrameItemButton_OnClick")
        T.eq(rows[1].defaulted, true)
        local dir = W.tmpTree({
            ["Interface/AddOns/Blizzard_SharedXMLBase/Blizzard_SharedXMLBase.toc"] = "",
            ["Interface/AddOns/Blizzard_AddOnList/Blizzard_AddOnList.toc"] = "Hooks.lua\n",
            ["Interface/AddOns/Blizzard_AddOnList/Hooks.lua"] = [[
function SetItemRef(link) return link end
function RegisterUnitWatch() error("overwrote the existing model") end
            ]],
        })
        st = uisClient(client, dir)
        T.eq(st.installedFrom.SetItemRef, "blizzard-ui")
        T.eq(SetItemRef("item:2"), "item:2")
        T.eq(st.installedFrom.RegisterUnitWatch, "fake_final.lua")
    end)
    test("social source: " .. client .. " addon list filename and failed extensions", function()
        local dir = W.tmpTree({
            ["Interface/AddOns/Blizzard_SharedXMLBase/Blizzard_SharedXMLBase.toc"] = "",
            ["Interface/AddOns/Blizzard_AddOnList/Blizzard_AddOnList.toc"] = "AddonList.lua\n",
            ["Interface/AddOns/Blizzard_AddOnList/AddonList.lua"] = [[
function AddonList_IsAddOnLoadOnDemand(index) return index == 3 end
function AddonList_Update() error("overwrote the existing model") end
            ]],
            ["Interface/AddOns/Blizzard_Settings_Shared/Blizzard_Settings_Shared.toc"] = "Broken.lua\n",
            ["Interface/AddOns/Blizzard_Settings_Shared/Broken.lua"] = [[
function Settings.GetCategory() return "escaped" end
error("missing settings base")
            ]],
        })
        local st = uisClient(client, dir)
        T.eq(AddonList_IsAddOnLoadOnDemand(3), true)
        T.eq(AddonList_IsAddOnLoadOnDemand(4), false)
        T.ok(st.installedFrom.AddonList_Update ~= "blizzard-ui")
        T.ok(Settings.GetCategory(12345) ~= "escaped")
    end)
    local source = H.uiSourceDir(client)
    if source then
        test("social source: " .. client .. " roster, stream, predicates and existing settings", function()
            local st = uisClient(client, source)
            local row = CreateFromMixins(ChannelRosterButtonMixin)
            row:SetMemberID(23)
            T.eq(row:GetMemberID(), 23)
            local stream = CreateFromMixins(CommunitiesAddToChatMixin)
            stream:SetClubId(9)
            stream:SetStreamId(71)
            T.eq(stream:GetClubId(), 9)
            T.eq(stream:GetStreamId(), 71)
            local control = CreateFromMixins(SettingsSearchableElementMixin)
            control.shownPredicates = { function() return true end, function() return false end }
            T.eq(control:ShouldShow(), false)
            control.shownPredicates[2] = nil
            T.eq(control:ShouldShow(), true)
            local category = Settings.RegisterVerticalLayoutCategory("Test")
            T.eq(Settings.GetCategory(category:GetID()), category)
            T.eq(st.installedFrom.AddonList_IsAddOnLoadOnDemand, "blizzard-ui")
            T.ok(st.installedFrom.AddonList_Update ~= "blizzard-ui")
            if client == "forever" then
                local list = CreateFromMixins(FriendsListSocialViewMixin)
                list.collapsedHeaders = {}
                list:SaveHeaderCollapsedState(4, true)
                T.eq(list:IsHeaderCollapsed(4), true)
                T.eq(list:IsHeaderCollapsed(5), false)
                T.eq(st.uiSource.late.skipped["Blizzard_Settings_Shared/Blizzard_SettingsInbound.lua"], nil)
                T.eq(FriendRequestsListSocialCardMixin.GetInviteID({ elementData = { inviteID = 16 } }), 16)
                T.eq(CRFManagerRaidIconButtonMixin.GetMarker({ GetID = function() return 1 end }), NUM_RAID_MARKERS)
            end
        end)
    end
end

for _, client in ipairs({ "era", "forever" }) do
    test("panel fallback: " .. client .. " failures are counted without recording arguments or successful void calls", function()
        local restore = H.snapshot()
        T.finally(restore)
        local path = "Example/Example_" .. (client == "era" and "Vanilla" or "Camelot") .. ".toc"
        local dir = W.tmpTree({
            ["Interface/AddOns/Blizzard_SharedXMLBase/Blizzard_SharedXMLBase.toc"] = "",
            ["Interface/AddOns/Blizzard_Channels/Blizzard_Channels.toc"] = "Panel.lua\n",
            ["Interface/AddOns/Blizzard_Channels/Panel.lua"] = [[
ChannelRosterButtonMixin = {}
function ChannelRosterButtonMixin:GetMemberID() error("private error") end
function AddonList_HasAnyChanged() end
function AddonList_IsAddOnLoadOnDemand(i)
    if i == 1 then return false, nil, 4, nil end
    error(i)
end
            ]],
            [path] = "## Interface: " .. (client == "era" and "11509" or "16001") .. "\nExample.lua\n",
            ["Example/Example.lua"] = [[
local _, ns = ...
assert(select("#", AddonList_HasAnyChanged()) == 0)
assert(select("#", AddonList_IsAddOnLoadOnDemand(1)) == 4)
assert(AddonList_IsAddOnLoadOnDemand(1) == false)
assert(select("#", AddonList_IsAddOnLoadOnDemand("private text")) == 0)
assert(select("#", ChannelRosterButtonMixin:GetMemberID()) == 0)
            ]],
        })
        local r = Runner.run({ toc = dir .. "/" .. path, level = 9, steps = { { hook = "check" } } },
            { uiSource = dir, hooks = { check = function(ctx)
                AddonList_IsAddOnLoadOnDemand("hook only")
                ctx.assertClean({ allowTaint = true })
                local clean, why = pcall(ctx.assertClean, { strictStubs = true, allowTaint = true })
                assert(not clean and why:find("UI source failed", 1, true))
                ctx.reload()
            end } })
        T.ok(r.ok, tostring(r.steps[#r.steps].detail))
        T.same(r.emptyCalls, {
            { name = "AddonList_IsAddOnLoadOnDemand", count = 2, uiSourceError = true, at = "Interface/AddOns/Blizzard_Channels/Panel.lua:6" },
            { name = "ChannelRosterButtonMixin.GetMemberID", count = 2, uiSourceError = true, at = "Interface/AddOns/Blizzard_Channels/Panel.lua:2" },
        })
    end)
end

test("interface control gaps: partial source leaves fixture panels and mail registration intact",function()
    T.finally(H.snapshot())
    local original={}
    H.stub(_G,"UIPanelWindows",{TokenFrame=original})
    local calls=0
    H.stub(_G,"RegisterPlayerInteraction",function() calls=calls+1 end)
    local token,mail="Blizzard_TokenUI/Blizzard_TokenUI.lua","Blizzard_MailFrame/MailFrame.lua"
    local index={files={token,mail},text={
        [token]={path=token,text=[[UIPanelWindows.TokenFrame={}; function TokenFrame_Update() return 17 end]]},
        [mail]={path=mail,text=[[RegisterPlayerInteraction(1, {}); MailMixin={}]]},
    }}
    local env,report=dofile("tests/fake_uisource.lua").sandbox(index,{},true)
    T.eq(#report.loaded,2)
    T.eq(rawget(env,"TokenFrame_Update")(),17)
    T.eq(calls,0)
    T.eq(UIPanelWindows.TokenFrame,original)
end)

for _,client in ipairs({"era","forever"}) do
    local function helper(label,fn,choices)
        test("panel helper gaps: "..client.." "..label,function()
            local st=uisClient(client,H.uiSourceDir(client))
            if choices then st.loadPlayerChoiceUI() end
            st.onUIFailure=function(path) error(path) end
            fn()
        end)
    end
    helper("vector fourth component, mutation and copies",function()
        local v=CreateVector4D(0,3,0,4)
        T.eq(v:GetLength(),5)
        T.eq(v:GetLengthSquared(),25)
        local other=CreateVector4D(0,1,0,2)
        T.eq(v:Dot(other),11)
        local sum=Vector4D_AddVector(v,other)
        T.same({sum:GetXYZW()},{0,4,0,6})
        T.ok(AreVector4DEqual(Vector4D_SubtractVector(sum,other),v))
        T.eq(AreVector4DEqual(nil,nil),true)
        T.eq(AreVector4DEqual(nil,v),false)
        T.eq(v:IsEqualTo(sum),false)
        T.same({Vector4D_NormalizeVector(v):GetXYZW()},{0,0.6,0,0.8})
        local scaled=Vector4D_ScaleVector(2,v)
        T.eq(scaled:DivideBy(2),scaled)
        T.ok(scaled:IsEqualTo(v))
        T.same({v:GetXYZW()},{0,3,0,4})
    end)
    helper("hybrid rows scroll to a visible step without clipping tall entries",function()
        local f=CreateFrame("ScrollFrame")
        f:SetHeight(50)
        local child=CreateFrame("Frame",nil,f)
        HybridScrollFrameScrollChild_OnLoad(child)
        child:SetHeight(50)
        f.totalHeight=200
        f.offset=30
        T.eq(HybridScrollFrame_GetVisiblePercentage(f),0.25)
        T.eq(HybridScrollFrame_GetScrollPercentage(f),0.2)
        f.totalHeight=50
        T.eq(HybridScrollFrame_GetScrollPercentage(f),0)
        f.scrollBar=CreateFrame("Slider",nil,f)
        f.scrollBar:SetMinMaxValues(0,300)
        f.scrollBar:SetValueStep(5)
        local function height(_,i) return i==4 and 70 or 20 end
        HybridScrollFrame_ScrollToIndex(f,2,height)
        T.eq(f.scrollBar:GetValue(),0)
        HybridScrollFrame_ScrollToIndex(f,3,height)
        T.eq(f.scrollBar:GetValue(),30)
        HybridScrollFrame_ScrollToIndex(f,4,height)
        T.eq(f.scrollBar:GetValue(),60)
        local b=CreateFrame("Button",nil,f.scrollBar)
        HybridScrollFrameScrollDown_OnLoad(b)
        T.eq(f.scrollDown,b)
        T.eq(b.direction,-1)
        T.eq(b:IsEnabled(),false)
    end)
    helper("four repeated search characters clear focus",function()
        local f=CreateFrame("EditBox")
        local count=0
        function f:ClearFocus() count=count+1 end
        for _,s in ipairs({"aaa","baaa","baaaa"}) do f:SetText(s); BagSearch_OnChar(f,"a") end
        T.eq(count,1)
    end)
    helper("action transitions distinguish hiding and showing",function()
        local bar=CreateFrame("Frame")
        bar:Hide()
        bar.slideOut={Play=function(self,entering) self.entering=entering end}
        BeginActionBarTransition(bar,false)
        T.eq(bar:IsShown(),true)
        T.eq(bar.hideOnFinish,true)
        BeginActionBarTransition(bar,true)
        T.eq(bar.hideOnFinish,false)
        T.eq(bar.slideOut.entering,true)
    end)
    if client=="era" then
        helper("craft count stops at zero and one hundred",function()
            local box=CreateFrame("EditBox")
            H.stub(_G,"TradeSkillInputBox",box)
            box:SetNumber(99)
            TradeSkillFrameIncrement_OnClick()
            TradeSkillFrameIncrement_OnClick()
            T.eq(box:GetNumber(),100)
            box:SetNumber(1)
            TradeSkillFrameDecrement_OnClick()
            TradeSkillFrameDecrement_OnClick()
            T.eq(box:GetNumber(),0)
        end)
    else
        helper("scoreboard alternate rows and previous color alpha",function()
            T.eq(PVPMatchUtil.GetColorIndex(0,true),2)
            T.eq(PVPMatchUtil.GetColorIndex(1,false),3)
            local frame=CreateFromMixins(ColorPickerFrameMixin)
            frame.previousValues={r=1,g=0,b=0.4,a=0}
            T.same({frame:GetPreviousValues()},{1,0,0.4,0})
        end)
        if H.uiSourceDir(client) then
            helper("narration stock manager stays inactive in the addon UI",function()
                T.eq(type(NarrationManagerMixin.Init),"function")
                T.eq(type(NarrationSourceMouseMixin.OnSystemStatus),"function")
                T.eq(NarrationManager.eventsRegistered == true,false)
                H.stub(CVarCallbackRegistry,"GetCVarValueBool",function() return true end)
                T.eq(NarrationUtil.ShouldBeEnabled(),false)
                NarrationManager:OnCVarChanged()
                T.eq(NarrationManager.eventsRegistered == true,false)
                local mouse=CreateFromMixins(NarrationSourceMouseMixin)
                mouse:Reset()
                T.eq(mouse:AreCallbacksRegistered(),false)
                mouse.lastSpokenNavigationKey="Choice"
                mouse:OnNarrationInterrupted(NarrationUtil.TriggerType.Navigation)
                T.eq(mouse.lastSpokenNavigationKey,"Choice")
                mouse:OnNarrationInterrupted(nil)
                T.eq(mouse.lastSpokenNavigationKey,nil)
            end)
        end
        helper("narration regions forward without losing description",function()
            local parent={}
            NarrationUtil.SetStaticName(parent,"Choice")
            NarrationUtil.SetStaticDescription(parent,"Select an option")
            local child={NarrationGetForwardedRegion=function() return parent end}
            local r=NarrationUtil.ResolveForwardedRegion(child)
            T.eq(r,parent)
            local info=NarrationUtil.CreateNarrationInfo(r:NarrationGetName(),2,"button",r:NarrationGetDescription(),{index=2,total=3})
            T.same(info,{name="Choice",triggerType=2,context="button",description="Select an option",indexInfo={index=2,total=3}})
        end)
        helper("narration hides private text and formats slider boundaries",function()
            local box=Mixin(CreateFrame("EditBox"),NarrationEditBoxMixin)
            box:SetText("hidden input")
            box.narrationHideText=true
            box.instructionText="Filter"
            T.eq(box:NarrationGetName(),"Filter")
            T.eq(box:NarrationGetDescription(),NARRATION_STATUS_HIDDEN)
            Mixin(box,NarrationSearchBoxMixin)
            T.eq(box:NarrationGetName(),NARRATION_STATUS_HIDDEN)
            T.eq(box:NarrationGetDescription(),nil)
            box.narrationLabel="Search"
            T.eq(box:NarrationGetDescription(),NARRATION_STATUS_HIDDEN)
            box:SetText("")
            T.eq(box:NarrationGetDescription(),"Filter")
            local slider=Mixin(CreateFrame("Slider"),NarrationSliderMixin)
            slider:SetMinMaxValues(1,10)
            slider:SetValue(4)
            slider:SetNarrationValueFormatter(function(v,low,high) return (v-low).."/"..(high-low) end)
            T.eq(slider:NarrationGetDescription(),"3/9")
            T.eq(NarrationUtil.MakeNarrationString("A",nil,"","B"),"A"..NARRATION_SEPARATOR.."B")
        end)
        helper("player choice notifies its parent after sending",function()
            local order={}
            H.stub(C_PlayerChoice,"SendPlayerChoiceResponse",function(id) order[#order+1]=id end)
            local b=CreateFromMixins(PlayerChoiceBaseOptionButtonTemplateMixin)
            b.buttonID=45
            b.parentOption={OnSelected=function() order[#order+1]="selected" end}
            b:OnConfirm()
            T.same(order,{45,"selected"})
        end,true)
    end
end

test("settings patch isolation: a partial arena checkout cannot register on the addon registry",function()
    T.finally(H.snapshot())
    local calls=0
    H.stub(_G,"CVarCallbackRegistry",{SetCVarCachable=function() calls=calls+1 end})
    local id="Blizzard_Deprecated_ArenaUI/Deprecated_ArenaUI.lua"
    local index={files={id},text={[id]={path=id,text=[[CVarCallbackRegistry:SetCVarCachable("showArenaEnemyPets")]]}}}
    local _,report=dofile("tests/fake_uisource.lua").sandbox(index,{},true)
    T.eq(calls,0)
    T.ok(report.skipped[id])
end)

test("settings patch isolation: missing or failed overrides leave client methods intact",function()
    T.finally(H.snapshot())
    local stock=function() return "stock" end
    H.stub(_G,"ColorblindOverrides",{ShouldShowItemQuality=stock})
    local dir="Blizzard_SettingsDefinitions_Frame/"
    local family=dir.."Mainline/ColorblindOverrides.lua"
    local patch=dir.."Camelot/ColorblindOverrides.lua"
    local m=dofile("tests/fake_uisource.lua")
    local index={files={patch},text={
        [family]={path=family,text=[[ColorblindOverrides={ShouldShowItemQuality=function() return "base" end}]]},
        [patch]={path=patch,text=[[function ColorblindOverrides.ShouldShowItemQuality() return "patch" end; error("bad override")]]},
    }}
    local _,report=m.sandbox(index,{},true)
    T.ok(report.skipped[patch])
    T.eq(ColorblindOverrides.ShouldShowItemQuality,stock)
    index.files={family,patch}
    local env=m.sandbox(index,{},true)
    T.eq(env.ColorblindOverrides.ShouldShowItemQuality(),"base")
end)

test("panel helper gaps: loading choices cannot register menu handlers or replace live dialogs",function()
    T.finally(H.snapshot())
    local calls=0
    H.stub(_G,"RegisterGameMenuEscHandler",function() calls=calls+1 end)
    local dialogs={CONFIRM_PLAYER_CHOICE={text="original"}}
    H.stub(_G,"StaticPopupDialogs",dialogs)
    local base="Blizzard_PlayerChoice/Blizzard_PlayerChoiceOptionBase.lua"
    local main="Blizzard_PlayerChoice/Blizzard_PlayerChoice.lua"
    local splash="Blizzard_SplashFrame/Mainline/SplashFrame.lua"
    local index={files={base,main,splash},text={
        [base]={path=base,text=[[StaticPopupDialogs.CONFIRM_PLAYER_CHOICE={text="local"}]]},
        [splash]={path=splash,text=[[RegisterGameMenuEscHandler(2,function() end)]]},
        [main]={path=main,text=[[RegisterGameMenuEscHandler(1,function() end)]]},
    }}
    local env,report=dofile("tests/fake_uisource.lua").sandbox(index,{},true)
    T.eq(#report.loaded,3)
    T.eq(calls,0)
    T.eq(dialogs.CONFIRM_PLAYER_CHOICE.text,"original")
    T.eq(env.StaticPopupDialogs.CONFIRM_PLAYER_CHOICE.text,"local")
end)

local function interfaceTest(name,fn,client)
    client=client or "forever"
    test("interface control gaps: "..client.." "..name,function()
        local st=uisClient(client,H.uiSourceDir(client))
        st.onUIFailure=function(path) error(path) end
        fn(st)
    end)
end
interfaceTest("mail wheel respects disabled page buttons",function()
    local calls={}
    local prev,nextPage=CreateFrame("Button"),CreateFrame("Button")
    function prev:PrevPage() calls[#calls+1]="prev" end
    function nextPage:NextPage() calls[#calls+1]="next" end
    local mail=CreateFromMixins(MailMixin)
    mail.InboxFrame={PrevPageButton=prev,NextPageButton=nextPage}
    prev:Disable()
    mail:OnMouseWheel(1)
    mail:OnMouseWheel(-1)
    nextPage:Disable()
    prev:Enable()
    mail:OnMouseWheel(-1)
    mail:OnMouseWheel(1)
    T.same(calls,{"next","prev"})
end)
interfaceTest("currency headers reflect expansion",function()
    for _,m in ipairs({TokenHeaderMixin,TokenSubHeaderMixin}) do
        local h=CreateFromMixins(m)
        h.elementData={isHeaderExpanded=true}
        T.eq(h:IsCollapsed(),false)
        h.elementData.isHeaderExpanded=false
        T.eq(h:IsCollapsed(),true)
    end
end)
interfaceTest("swing warning waits for the active timer",function()
    local timer=CreateFromMixins(SwingTimerMixin)
    timer.isOutOfRange=true
    function timer:HasSwingTimer() return self.running end
    timer.running=true
    T.eq(timer:IsOutOfRange(),false)
    timer.running=false
    T.eq(timer:IsOutOfRange(),true)
    timer.isInEditMode=true
    T.eq(timer:IsOutOfRange(),false)
end)
interfaceTest("aura tooltip queue keeps the oldest waiting ID",function()
    local f=CreateFromMixins(BuffFrameMixin)
    f.auraTooltipQueue={42,77}
    T.eq(f:GetNextAuraForTooltip(),42)
    f.auraTooltipQueue={}
    T.eq(f:GetNextAuraForTooltip(),nil)
end)
interfaceTest("backpack currency visibility follows the frame",function()
    H.stub(_G,"BackpackTokenFrame",{shouldShow=true})
    T.eq(BackpackTokenFrame_IsShown(),true)
    BackpackTokenFrame.shouldShow=false
    T.eq(BackpackTokenFrame_IsShown(),false)
end,"era")

interfaceTest("tracking bar priority and unknown categories",function()
    T.eq(StatusTrackingManagerMixin:GetBarPriority(4),0)
    T.eq(StatusTrackingManagerMixin:GetBarPriority(999),-1)
end)
interfaceTest("swing expiry clears update and reveals pending range warning",function()
    local now=13
    H.stub(_G,"GetTime",function() return now end)
    local timer=Mixin(CreateFrame("Frame"),SwingTimerMixin)
    timer.Background=timer:CreateTexture()
    timer.Border=timer:CreateTexture()
    local bar=CreateFrame("StatusBar",nil,timer)
    bar:SetMinMaxValues(0,1)
    timer.StatusBar=bar
    bar.Pip=bar:CreateTexture()
    bar.TypeLabel=bar:CreateFontString(nil, nil, "GameFontHighlightSmall")
    bar.TimeLabel=bar:CreateFontString(nil, nil, "GameFontHighlightSmall")
    timer.swingType=Enum.PlayerSwingType.OffHand
    timer.visibility=Enum.EditModeSwingTimerVisibility.Always
    timer:OnEvent("PLAYER_SWING",2,Enum.PlayerSwingType.Ranged)
    T.eq(timer:HasSwingTimer(),false)
    timer:OnEvent("PLAYER_SWING",2,timer.swingType)
    timer:OnEvent("PLAYER_SWING_RANGE_UPDATE",timer.swingType,false,true)
    T.eq(timer:IsOutOfRange(),false)
    T.eq(bar:GetAlpha(),1)
    now=14
    timer:OnUpdate(1)
    T.eq(bar:GetValue(),0.5)
    T.eq(bar.TimeLabel:GetText(),"1.0")
    now=15
    timer:OnUpdate(1)
    T.eq(timer:GetScript("OnUpdate"),nil)
    T.eq(bar.Pip:IsShown(),false)
    T.eq(bar.TimeLabel:GetText(),"0.0")
    T.eq(bar:GetAlpha(),0.4)
end)
interfaceTest("aura priority replaces head, cancels timer and respects capacity",function()
    local f=CreateFromMixins(BuffFrameMixin)
    H.stub(_G,"BuffFrameTooltip",CreateFrame("Frame"))
    function f:ShouldProcessTooltipQueue() return true end
    local count=0
    f.auraTooltipQueue={5,6}
    f.auraTooltipTimer={Cancel=function() count=count+1 end}
    f:AddAuraForTooltip(6,true)
    f:AddAuraForTooltip(7,true)
    T.eq(count,1)
    T.same(f.auraTooltipQueue,{7,6})
    f:AddAuraForTooltip(8)
    f:AddAuraForTooltip(9,true)
    T.same(f.auraTooltipQueue,{7,6,8})
    f:ClearAuraTooltipQueue()
    T.same(f.auraTooltipQueue,{})
end)

interfaceTest("swing manager registers only while enabled and needed",function()
    local manager=Mixin(CreateFrame("Frame"),SwingTimerManagerMixin)
    local enabled,needed=true,false
    H.stub(CVarCallbackRegistry,"GetCVarValueBool",function(_,name)
        T.eq(name,"showSwingTimer")
        return enabled
    end)
    manager.swingTimerFrames={}
    manager:RegisterFrame({
        ShouldHandleSwing=function() return needed end,
        OnEvent=function(_,event) if event=="UNIT_ATTACK_SPEED" then needed=true end end,
        UpdateFrameState=function() needed=false end,
    })
    manager:UpdateSharedEventRegistration()
    T.ok(manager:IsEventRegistered("UNIT_ATTACK_SPEED"))
    T.eq(manager:ShouldRegisterSwingEvent(),false)
    manager:OnEvent("UNIT_ATTACK_SPEED","player")
    T.ok(manager:IsEventRegistered("PLAYER_SWING"))
    enabled=false
    manager:OnShowSwingTimerCVarChanged()
    T.eq(manager:IsEventRegistered("UNIT_ATTACK_SPEED"),false)
    T.eq(manager:IsEventRegistered("PLAYER_SWING"),false)
    T.eq(needed,false)
end)
interfaceTest("mail page controls fetch before redraw",function()
    local trace={}
    local inbox={pageNum=1}
    H.stub(_G,"InboxFrame",inbox)
    function inbox:GetMoreMail() trace[#trace+1]="get"..self.pageNum end
    function inbox:Update() trace[#trace+1]="draw"..self.pageNum end
    local b=Mixin(CreateFrame("Button"),InboxNextPageMixin)
    b:Disable()
    b:OnClick()
    b:Enable()
    b:OnClick()
    Mixin(b,InboxPrevPageMixin)
    b:OnClick()
    T.same(trace,{"get2","draw2","get1","draw1"})
end)

local function padPage(name,fn)
    test("pad page gaps: "..name,function()
        local st=uisClient("forever",H.uiSourceDir("forever"))
        st.onUIFailure=function(path) error(path) end
        fn(CreateFromMixins(GamepadActionBarPageUnitMixin),GamepadActionBarBindingUtil)
    end)
end
padPage("storage skips four reserved buttons per standard page",function(p,u)
    local first=C_GamepadUI.GetFirstGamepadActionStorageSlotIndex()
    local slot=u.GetGamepadStorageSlotIndexFromPageAndPageUnitSlotID
    T.eq(slot(0,1),nil)
    T.eq(slot(1,4),first+3)
    T.eq(slot(1,5),nil)
    T.eq(slot(1,8),nil)
    T.eq(slot(1,9),first+4)
    T.eq(slot(2,1),first+28)
    T.eq(slot(3,32),first+83)
    T.eq(slot(3,33),nil)
    T.eq(slot(4,1),nil)
    p.pageableActionBarsIndexOrder={{Left={},Right={ActionButton4="last"}},{Left={ActionButton1="next"}}}
    T.eq(p:GetControllerActionButtonFromSlot(8),"last")
    T.eq(p:GetControllerActionButtonFromSlot(9),"next")
    T.eq(p:GetControllerActionButtonFromSlot(0),nil)
end)
padPage("page change ordering, duplicate suppression and special page wrap",function(p)
    local trace={}
    local function log(v) trace[#trace+1]=v end
    local bar={}
    function bar:UpdateDisplayedActionsToPageUnitCurrentPage() log("update") end
    function bar:UpdateActionButtonsStateAndFlash() log("flash") end
    function bar:IsBarEmptyOnPage(n) return n~=2 end
    p.actionBars={topBar=bar}
    p.pageableActionBarsIndexOrder={bar}
    p.overrideBars={{PageChangeHandler=function(_,old) log(old) end}}
    function p:RefreshActionBarVisibilities() log("visible") end
    function p:ActionBarModKeyDownStateCheck() log("modifier") end
    function p:IsSpecialPageAvailableForSelection() return false end
    local t={pageChangeCallbacks={},slots={},currentPage=1}
    p.PageTracker=t
    function t:GetParent() return p end
    t.ChangePageButton={GetParent=function() return t end}
    for i=1,3 do
        local s=CreateFromMixins(GamepadActionBarPageTrackerSlotMixin)
        s.num=i
        s:Initialize(i)
        t.slots[i]=s
    end
    p:AddPageChangeCallback(function() log(p:GetCurrentPage()) end)
    p:SetCurrentPage(0)
    p:SetCurrentPage(3)
    p:SetCurrentPage(3)
    T.same(trace,{"update",1,"visible","modifier",3,"flash"})
    T.eq(t.slots[1].currentState,3)
    T.eq(t.slots[2].currentState,2)
    T.eq(t.slots[3].currentState,1)
    p:SetCurrentPage(4)
    T.eq(p:GetCurrentPage(),1)
    T.eq(t.tempCurrentPage,nil)
    p.changingPageClickedDirButton="RightButton"
    p:SetCurrentPage(4)
    T.eq(p:GetCurrentPage(),3)
end)
padPage("compact selection and flyout replacement",function(p)
    local a,b=CreateFrame("Frame"),CreateFrame("Frame")
    p.actionBars={leftBar=a,rightBar=b}
    function p:GetParent() return {useCompactLayout=true} end
    function a:HideHighlight() self.active=false end
    function b:ShowHighlight() self.active=true end
    function p:TriggerEvent(event) self.event=event end
    p:SetActiveActionBar(b)
    T.eq(p:GetActiveBar(),b)
    T.eq(a:IsShown(),false)
    T.eq(b.active,true)
    T.eq(p.event,"ACTIVE_ACTION_BAR_UPDATED_EVENT")
    function p:SetAlpha(v) self.alpha=v end
    local function ignore(self,value) self.ignore=value end
    a.popup={SetIgnoreParentAlpha=ignore}
    b.popup={SetIgnoreParentAlpha=ignore}
    p:OnFlyoutOpened(a)
    p:OnFlyoutOpened(b)
    T.eq(a.popup.ignore,false)
    T.eq(b.popup.ignore,true)
    T.eq(p.alpha,0.35)
    p:OnFlyoutClosed()
    T.eq(b.popup.ignore,false)
    T.eq(p.alpha,1)
end)

padPage("possess override selects the special page and releases it on deactivation",function(p)
    local active=true
    local b={GetOverrideCVarValue=function() return "1" end,IsOverrideBarActive=function() return active end}
    p.actionBars={possessBar=b}
    p.activeBar=b
    T.ok(p:IsPossessBarActiveBarForPageUnit())
    local t=CreateFrame("Frame")
    t.currentPage=4
    p.PageTracker=t
    t.slots={}
    for i=1,4 do
        t.slots[i]=CreateFrame("Frame")
        t.slots[i]:SetWidth(20)
    end
    t.specialSlot=t.slots[4]
    p:ShowActionBarPageTracker(true)
    T.eq(t:GetWidth(),90)
    function p:SetCurrentPage(n) t.currentPage=n end
    p:HandleSpecialPageActiveStateChange()
    T.eq(t.currentPage,4)
    active=false
    p:RefreshPageTrackerSpecialPageSlotVisibility()
    T.eq(t:GetWidth(),70)
    p:HandleSpecialPageActiveStateChange()
    T.eq(t.currentPage,1)
end)
padPage("assign stable button positions across bars",function(p)
    local function makeBar()
        local b={}
        for i=1,8 do
            b[i]={SetGamepadPageUnitSlotID=function(self,n) self.id=n end,
                  UpdatePageableGamepadButtonAction=function(self,page) self.page=page end}
        end
        function b:GetActionButtonByIndex(i) return self[i] end
        return b
    end
    local a,b=makeBar(),makeBar()
    p.pageableActionBarsIndexOrder={a,b}
    p:SetGamepadActionBarSlotIDs()
    T.eq(a[8].id,8)
    T.eq(b[1].id,9)
    T.eq(b[8].page,1)
end)

test("pad page gaps: combined modifiers select the first override of the bottom bar",function()
    T.finally(H.snapshot())
    local source
    local st=H.stubClient({client=assert(H.clientSurface("forever",".")),widgets=true,gameData=true,
        level8=true,level9=true,uiSource=H.uiSourceDir("forever"),
        inspectUISource=function(_,env) source=env end})
    st.onUIFailure=function(path) error(path) end
    local down=true
    H.stub(source or _G,"GamepadMode",{
        IsLeftModifierDown=function() return down end,
        IsRightModifierDown=function() return down end})
    local p=CreateFromMixins(GamepadActionBarPageUnitMixin)
    p.actionBars={leftBar={},rightBar={},bottomBar={},possessBar={}}
    p.PageTracker={currentPage=4}
    local function overrides(_,bar) return bar==p.actionBars.bottomBar end
    p.overrideBars={{IsBarActivelyOverridingActionBar=overrides},{IsBarActivelyOverridingActionBar=overrides}}
    function p:SetActiveActionBar(b) self.activeBar=b end
    p:OnSelectedActionBarModifierStateChange()
    T.eq(p:GetActiveBar(),p.overrideBars[1])
    T.ok(p:IsAnyOverrideBarOverridingActionBar(p.actionBars.bottomBar))
    down=false
    p:ActionBarModKeyDownStateCheck()
    T.eq(p:GetActiveBar(),p.actionBars.possessBar)
end)

test("navigation source: local imports use successful exports from the same addon only", function()
    local U = dofile("tests/fake_uisource.lua")
    local index = { files = {}, text = {} }
    local function file(path, body)
        index.files[#index.files + 1] = path
        index.text[path] = { path = path, text = body }
    end
    file("A/Consumer.lua", [[First = import(".Utility"); SavedImport = import]])
    file("B/Utility.lua", [[return { name = "B" }]])
    file("A/Utility.lua", [[return { name = "A" }]])
    file("B/Consumer.lua", [[Cross = SavedImport(".Utility"); Second = import(".Utility")]])
    file("C/Consumer.lua", [[Leak = import(".Utility")]])
    file("A/Invalid.lua", [[BadPath = import("../B/Utility")]])
    file("A/Broken.lua", [[error("no export")]])
    file("A/Check.lua", [[BrokenExport = import(".Broken")]])
    file("A/Target/Consumer.lua", [[LocalUtility = import(".Utility"); TargetImport = import]])
    file("A/Target/Utility.lua", [[return { name = "target" }]])
    file("A/Root.lua", [[Nested = import(".Target.Utility")]])
    file("A/Target/Invalid.lua", [[Escaped = import("..Utility")]])
    file("Blizzard_GamepadActionBars/Startup.lua", [[
        EventUtil.ContinueOnPlayerLogin(function() LoginRan = true end)
        DefinitionsLoaded = true
    ]])
    file("A/BadSeparator.lua", [[Slashed = import(".Target/Utility")]])
    local env, report = U.sandbox(index, {}, true)
    T.eq(env.DefinitionsLoaded, true)
    T.eq(rawget(env,"LoginRan"), nil)
    T.eq(env.LocalUtility.name, "target")
    T.eq(env.Nested, env.LocalUtility)
    T.eq(env.TargetImport(".Utility"), env.Nested)
    T.ok(report.skipped["A/Target/Invalid.lua"] and report.skipped["A/BadSeparator.lua"])
    T.eq(env.First.name, "A")
    T.eq(env.Second.name, "B")
    T.eq(env.Cross.name, "A")
    T.eq(env.SavedImport(".Utility").name, "A")
    T.ok(report.skipped["C/Consumer.lua"] and report.skipped["A/Invalid.lua"] and report.skipped["A/Check.lua"])
    env.First.name = "changed"
    T.eq(U.sandbox(index, {}, true).First.name, "A")
end)

if H.uiSourceDir("forever") then
    test("navigation source: Forever nested gamepad bars dispatch portrait updates",function()
        local st=uisClient("forever",H.uiSourceDir("forever"))
        st.onUIFailure=function(path) error(path) end
        local bar=CreateFromMixins(GamepadFriendlyTargetingActionBarMixin)
        T.eq(st.installedFrom["GamepadFriendlyTargetingActionBarMixin.UNIT_PORTRAIT_UPDATE"],"blizzard-ui")
        local calls={}
        function bar:RefreshPetButton() calls[#calls+1]="pet" end
        function bar:RefreshAssistButton() calls[#calls+1]="assist" end
        bar:UNIT_PORTRAIT_UPDATE("other")
        bar:UNIT_PORTRAIT_UPDATE("pet")
        bar:UNIT_PORTRAIT_UPDATE("targettarget")
        T.same(calls,{"pet","assist"})
        T.eq(bar:IsBarEmpty(),false)
    end)
end

for _, client in ipairs({ "era", "forever" }) do
    local source = H.uiSourceDir(client)
    if source then
        test("queue source: " .. client .. " stock pool helpers create and sort entries", function()
            local st = uisClient(client, source)
            T.eq(st.installedFrom.QueueStatusFrame_CreateEntriesPool, "blizzard-ui")
            T.eq(st.installedFrom.QueueStatusFrame_SortAndAnchorEntries, "blizzard-ui")
            local frame = CreateFromMixins(QueueStatusFrameMixin)
            local host = CreateFrame("Frame")
            Mixin(host, frame)
            host:OnLoad()
            T.eq(host.statusEntriesPool:GetTemplate(), "QueueStatusEntryTemplate")
            local later = host:GetEntry(2)
            local first = host:GetEntry(1)
            later.active, first.active = false, true
            QueueStatusFrame_SortAndAnchorEntries(host)
            T.eq(select(2, first:GetPoint()), host)
            T.eq(select(2, later:GetPoint()), first)
            T.eq(first.EntrySeparator:IsShown(), false)
            T.eq(later.EntrySeparator:IsShown(), true)
        end)

        test("navigation source: " .. client .. " queue, roles, map and tooltip helpers", function()
            local st = uisClient(client, source)
            local tooltip = { BottomFontString = UIParent:CreateFontString(nil, nil, "GameFontNormal") }
            tooltip.BottomFontString:Hide()
            GameTooltip_SetBottomText(tooltip, "Tip", CreateColor(1, 0, 0))
            T.eq(tooltip.BottomFontString:GetText(), "Tip")
            T.ok(tooltip.BottomFontString:IsShown())
            T.ok(st.installedFrom.GameTooltip_ClearMoney ~= "blizzard-ui")
            local money
            function tooltip:AddLine(text) money = text end
            GameTooltip_AddMoneyLine(tooltip, 12345)
            T.ok(type(money) == "string" and money:find("23", 1, true), "coin denominations")
            T.eq(NamePlateBaseMixin.GetUnit({ unitToken = "nameplate4" }), "nameplate4")
            local edit = CreateFrame("EditBox")
            AutoCompleteBox.parent = edit
            AutoCompleteBox:Show()
            T.eq(AutoCompleteEditBox_OnEscapePressed(CreateFrame("EditBox")), false)
            T.ok(AutoCompleteBox:IsShown())
            T.eq(AutoCompleteEditBox_OnEscapePressed(edit), true)
            T.eq(AutoCompleteBox:IsShown(), false)
            local entry = CreateFrame("Frame")
            for name in ("Title Status SubTitle TimeInQueue AverageWait ExtraText AssignedSpec TanksFound HealersFound DamagersFound"):gmatch("%S+") do
                entry[name] = entry:CreateFontString(nil, nil, "GameFontNormal")
                entry[name]:SetHeight(10)
            end
            local icons = {}
            for i = 1, 3 do
                icons[i] = entry:CreateTexture()
                entry["RoleIcon" .. i] = icons[i]
            end
            QueueStatusEntry_SetMinimalDisplay(entry, "Title", "Waiting", "Group")
            T.eq(entry.Title:GetText(), "Title")
            T.eq(entry:GetHeight(), 51)
            T.ok(not entry.ExtraText:IsShown())
            LFGBrowseUtil_MapRoleStatesToRoleIcons(icons, true, false, true, false, false)
            T.ok(icons[1]:IsShown() and icons[2]:IsShown() and not icons[3]:IsShown())
            T.eq(WorldMapMixin.IsMaximized({ isMaximized = true }), true)
            if client == "forever" then
                local frame, dir = CreateFrame("Frame"), { dirKey = "left" }
                SmartNavigation_SetDirectionBufferThreshold(frame, dir, 90)
                T.eq(SmartNavigation_GetDirectionBufferThreshold(frame, dir), math.pi / 2)
                SmartNavigation_ClearDirectionBufferThresholdInDirection(frame, dir)
                T.eq(SmartNavigation_GetDirectionBufferThreshold(frame, dir), nil)
            end
        end)
    end
end

for _, client in ipairs({ "era", "forever" }) do
    test("math helpers: " .. client .. " vector copies, angles, colors and texture timing", function()
        uisClient(client, H.uiSourceDir(client) or false)
        local a, b = CreateVector3D(3, 4, 0), CreateVector3D(0, 0, 1)
        T.eq(a:GetLengthSquared(), 25)
        T.eq(Vector3D_NormalizeVector(a):GetLength(), 1)
        T.eq(a:Dot(b), 0)
        T.same({ a:Clone():Cross(b):GetXYZ() }, {4, -3, 0})
        T.ok(AreVector3DEqual(Vector3D_AddVector(a, b):Subtract(b), a))
        T.same({ Vector3D_ScaleVector(2, a):DivideBy(2):GetXYZ() }, {3, 4, 0})
        T.same({ Vector3D_SubtractVector(a, b):GetXYZ() }, {3, 4, -1})
        T.ok(AreVector3DEqual(nil, nil) and not AreVector3DEqual(a, nil))
        local yaw, pitch = Vector3D_CalculateYawPitchFromNormalVector(Vector3D_CreateNormalVectorFromYawPitch(1, -0.5))
        T.ok(math.abs(yaw - 1) < 1e-8 and math.abs(pitch + 0.5) < 1e-8)
        T.eq(Vector3D_CalculateYawPitchFromNormal(0, 0, 1), 0)
        local x = Vector3D_Normalize(0, 0, 0)
        T.ok(x ~= x)
        T.eq(DeltaLerp(2, 6, 0.25, 1/30), 4)
        T.eq(DeltaLerp(2, 6, 1, 2), 6)
        T.eq(RoundToSignificantDigits(-1.25, 1), -1.3)
        if client == "forever" then
            T.eq(math.round(-15, -1), -20)
            T.eq(RoundToSignificantDigits(1.5), 2)
        end
        T.same({ CreateColorFromRGBAHexString("FF008040"):GetRGBA() }, {1, 0, 128/255, 64/255})
        T.same({ CreateColorFromRGBHexString("00FF00"):GetRGBA() }, {0, 1, 0, 1})
        local tex = { SetTexCoord = function(self, ...) self.coords = {...} end }
        local animate = client == "era" and AnimateTexCoords or TextureUtil.AnimateTexCoords
        local function tick(dt) animate(tex, 64, 32, 32, 16, 4, dt, 1) end
        tick(2)
        T.eq(tex.frame, 1)
        tick(0)
        T.same(tex.coords, {0.5, 1, 0.5, 1})
        tick(5)
        tick(0)
        T.same(tex.coords, {0, 0.5, 0, 0.5})
    end)
end

for _, client in ipairs({ "era", "forever" }) do
    test("list providers: " .. client .. " virtual index bounds and resize callbacks", function()
        uisClient(client, H.uiSourceDir(client) or false)
        local p = CreateIndexRangeDataProvider(20000)
        T.ok(p:IsVirtual())
        local rows, sizes = {}, {}
        p:RegisterCallback(p.Event.OnSizeChanged, function(_, pending)
            T.eq(pending, false)
            sizes[#sizes + 1] = p:GetSize()
        end)
        for i, row in p:Enumerate(19999, 20000) do rows[i] = row end
        T.same(rows, { [19999] = 19999, [20000] = 20000 })
        T.eq(p:Find(20001), nil)
        p:SetSize(3)
        T.eq(p:FindByPredicate(function(i) return i > 1 end), 2)
        p:SetSize(-1)
        p:Flush()
        T.same(sizes, {3, 0, 0})
        T.ok(not p:ContainsByPredicate(function() return true end))
    end)
    test("list providers: " .. client .. " visible rows, reparenting, sort and flush", function()
        uisClient(client, H.uiSourceDir(client) or false)
        local p = CreateTreeDataProvider()
        T.raises(function() p:GetSize() end, "excludeCollapsed")
        local a = p:Insert("A")
        local b = a:Insert("B")
        local c = p:InsertAtIndex("C", 1)
        T.eq(b:GetDepth(), 2)
        T.eq(p:Find(3, true), b)
        T.ok(a:ToggleCollapsed())
        T.eq(p:GetSize(true), 2)
        T.eq(p:GetSize(false), 3)
        T.eq(p:FindIndex(b, true), nil)
        T.eq(p:FindElementDataByPredicate(function(n) return n:GetData() == "B" end, false), b)
        local moved, removed = false, {}
        p:RegisterCallback(p.Event.OnMove, function(_, node, old, new)
            moved = node == b and old == a and new == c
        end)
        c:MoveNode(b)
        T.ok(moved)
        T.eq(p:FindIndex(b, true), 2)
        T.eq(b:GetParent(), c)
        p:CollapseAll()
        if client == "forever" then b:SetBranchCollapsed(false); T.eq(p:GetSize(true), 3) end
        p:UncollapseAll()
        p:SetSortComparator(function(l,r) return l:GetData() < r:GetData() end)
        T.eq(p:GetFirstChildNode(), a)
        T.raises(function() p:GetRootNode():MoveNodeRelativeTo(b, a, 0) end, "sorted node")
        p:RegisterCallback(p.Event.OnRemove, function(_, n,i) removed[i] = n:GetData() end)
        p:Flush()
        T.same(removed, {"A", "C", "B"})
        T.ok(p:IsEmpty())
        T.eq(p:GetSize(true), 0)
    end)
    test("geometry census: " .. client .. " angles, bounds and signed turns", function()
        uisClient(client, H.uiSourceDir(client) or false)
        local counter = CreateCounter(7, -2)
        T.eq(counter(), 5)
        T.eq(counter(), 3)
        T.eq(ClampDegrees(-721), 359)
        T.eq(ClampMod(14, 7), 0)
        T.eq(Sign(-4), -1)
        T.eq(Sign(0), 0)
        T.eq(NegateIf(-3, true), 3)
        T.eq(Square(-3), 9)
        T.eq(RoundToNearestMultiple(-25, 10), -30)
        T.eq(RandomFloatInRange(3, 3), 3)
        T.ok(WithinRange(5, 1, 5) and not WithinRangeExclusive(5, 1, 5))
        T.eq(CalculateDistance(1, 2, -2, 6), 5)
        T.eq(SquaredDistanceBetweenPoints(1, 2, -2, 6), 25)
        T.eq(CalculateAngleBetween(2, 2, 2, 1), -math.pi / 2)
        T.eq(Vector2D_CalculateAngleBetween(0, 2, 3, 0), -math.pi / 2)
        local v = CreateVector2D(3, 4)
        T.ok(AreVector2DEqual(v, v:Clone()) and AreVector2DEqual(nil, nil))
        T.eq(Vector2D_GetLengthSquared(v:GetXY()), 25)
        T.same({ Vector2D_Normalize(v:GetXY()) }, { 0.6, 0.8 })
        T.eq(v:RotateDirection(math.pi / 2), v)
        T.ok(math.abs(v.x + 4) < 1e-10 and math.abs(v.y - 3) < 1e-10)
        local a, b = CreateAccumulator(8), CreateAccumulator()
        T.eq(a:Add(4), 12)
        T.eq(a:Subtract(5), 7)
        a:Reset(-1)
        T.eq(a:Count(), -1)
        T.eq(b:Count(), 0)
        a:Reset()
        T.eq(a:Count(), 0)
    end)

    test("geometry census: " .. client .. " regions use scaled rectangles, ancestry and anchors", function()
        uisClient(client, H.uiSourceDir(client) or false)
        local parent = CreateFrame("Frame", nil, UIParent)
        local child = CreateFrame("Frame", nil, parent)
        T.ok(RegionUtil.IsDescendantOf(child, UIParent))
        T.ok(not RegionUtil.IsDescendantOf(parent, parent))
        T.ok(RegionUtil.IsAnyDescendantOfOrSame({ UIParent, child }, child))
        child:SetPoint("TOP", parent, "BOTTOM", 3, 4)
        local points = RegionUtil.GetPointsArray(child)
        child:ClearAllPoints()
        RegionUtil.ApplyRegionPoints(child, points)
        RegionUtil.ApplyRegionPoints(child, {})
        local point, rel, side, x, y = child:GetPoint(1)
        T.eq(rel, parent)
        T.same({point, side, x, y}, {"TOP", "BOTTOM", 3, 4})
        local area = {
            GetScaledRect = function() return 20, 40, 100, 30 end,
            GetEffectiveScale = function() return 2 end,
            GetRect = function() return 10, 20, 50, 15 end,
            GetCenter = function() return 35, 27.5 end,
        }
        local other = { GetCenter = function() return 35, 30 end, GetRect = function() return 5, 20, 50, 15 end }
        local empty = { GetCenter = function() end, GetScaledRect = function() end, GetRect = function() end }
        T.same({RegionUtil.GetSides(area)}, {10, 60, 20, 35})
        T.same({RegionUtil.GetRegionPoint(area, 28, 46, true)}, {4, 12})
        T.same({RegionUtil.GetRegionPoint(area, 28, 46)}, {4, 3})
        T.eq(select("#", RegionUtil.GetRegionPoint(empty, 0, 0)), 0)
        T.eq(RegionUtil.CalculateDistanceBetween(area, other), 2.5)
        T.eq(RegionUtil.CalculateDistanceSqBetween(area, empty), 0)
        T.eq(RegionUtil.CalculateAngleBetween(area, other), math.pi / 2)
        if client == "forever" then
            local regions = {empty, area, other}
            T.eq(RegionUtil.GetTopLeftMost(regions), other)
            T.eq(RegionUtil.SortByTopLeft(regions), regions)
            T.eq(regions[1], other)
            T.eq(regions[3], empty)
            T.eq(RegionUtil.GetTopLeftMost({empty}), empty)
        end
    end)
end

test("UI source lists the tracked spelling of pinned TOC paths", function()
    local U = dofile("tests/fake_uisource.lua")
    local files = U.luaFiles(UIS, "Blizzard_BNet", "BNetShared.lua\nBnetShared.lua", U.GAME_TYPES.era, "era")
    T.same(files, { "BnetShared.lua" })
end)

test("feature exclusions: addon exclusions override an allowed family before resolving Lua or XML", function()
    local U = dofile("tests/fake_uisource.lua")
    -- Forever Blizzard_PVPUI.toc permits mainline but excludes Camelot.
    local toc = "## AllowLoadGameType: mainline, mists\n## ExcludeLoadGameType: camelot\n[Family]/Bootstrap.lua\nPanel.xml"
    T.same(U.tocFiles(toc, U.GAME_TYPES.forever, "any", function() error("excluded addon resolved a path") end), {})
    T.same(U.tocFiles(toc, {mainline=true}, "any", function() return "Mainline/Bootstrap.lua" end),
        {"Mainline/Bootstrap.lua", "Panel.xml"})
end)

test("feature exclusions: whole-addon gates and file gates have distinct scopes", function()
    local U = dofile("tests/fake_uisource.lua")
    -- Forever Blizzard_GroupFinder.toc excludes Camelot without an addon allow list.
    local toc = "## ExcludeLoadGameType: mists, Camelot\nShared.lua\nOther.lua [ExcludeLoadGameType vanilla]"
    T.same(U.tocFiles(toc, U.GAME_TYPES.forever), {})
    T.same(U.tocFiles(toc, U.GAME_TYPES.era), {"Shared.lua"})
    T.same(U.tocFiles("## AllowLoadGameType: classic, camelot\nVanillaStyle.lua", U.GAME_TYPES.forever), {"VanillaStyle.lua"})
end)

test("feat/l9-uisource: the TOC reader takes a client's game types, drops [Family] paths and keeps order", function()
    local U = dofile("tests/fake_uisource.lua")
    local toc = io.open(UIS .. "/Interface/AddOns/Blizzard_SharedXMLBase/Blizzard_SharedXMLBase.toc"):read("*a")
    local era, forever = U.tocFiles(toc, U.GAME_TYPES.era), U.tocFiles(toc, U.GAME_TYPES.forever)
    T.same(era, { "Util.lua", "Frames.lua", "Engine.lua", "Alias.lua", "Broken.lua", "Retry.lua", "Helper.lua", "Classic.lua" })
    T.same(forever, { "Util.lua", "Frames.lua", "Engine.lua", "Alias.lua", "Broken.lua", "Retry.lua", "Helper.lua", "Mainline.lua" })
end)

test("feat/l9-uisource: the index names the file that defines each top-level function, mixin and utility table", function()
    local U = dofile("tests/fake_uisource.lua")
    local index = U.index(UIS .. "/Interface/AddOns", "era")
    T.same(index.byName.Square, { "Blizzard_SharedXMLBase/Util.lua" })
    T.same(index.byName.AuraUtil, { "Blizzard_SharedXMLBase/Util.lua", "Blizzard_FrameXMLUtil/Classic/AuraUtil.lua" }) -- AuraUtil = {} and AuraUtil.member
    T.same(index.byName.ApproximatelyEqual, { "Blizzard_SharedXML/Scroll/Widget.lua" })
    T.eq(index.byName.Sign[1], "Blizzard_SharedXMLBase/Classic.lua")
    T.eq(index.byName.RoundToSignificantDigits, nil, "a forever-only file is not in the era index")
end)

test("a family extension shares its utility environment", function()
    uisClient("era", UIS)
    T.eq(AuraUtil.FixtureShared(), "classic")
end)

test("client color helper wraps text when the utility delegates to it", function()
    for _, client in ipairs({ "era", "forever" }) do
        uisClient(client, UIS)
        T.eq(C_ColorUtil.WrapTextInColorCode("hi", "ffff0000"), "|cffff0000hi|r")
    end
end)

test("feat/l9-uisource: no source configured, the packaged role and table helpers stay", function()
    uisClient("era", nil)
    T.eq(GetBackgroundForRole("HEALER"), "UI-LFG-RoleIcon-Healer-Background")
    T.ok(CopyValuesAsKeys({ 7 }) ~= "fixture-copy", "the hand port")
end)

test("feat/l9-uisource: a folder without Blizzard UI files installs nothing and says so", function()
    local st = uisClient("era", UIS .. "/nowhere")
    T.eq(GetBackgroundForRole("HEALER"), "UI-LFG-RoleIcon-Healer-Background")
    T.ok(st.uiSource.error, "the report names the problem")
end)

test("feat/l9-uisource: a packaged role helper gives way to a real definition", function()
    local dir = W.tmpTree({
        ["Interface/AddOns/Blizzard_SharedXMLBase/Blizzard_SharedXMLBase.toc"] = "Role.lua\n",
        ["Interface/AddOns/Blizzard_SharedXMLBase/Role.lua"] = "function GetBackgroundForRole() return 'fixture-role' end",
    })
    local st = uisClient("era", dir)
    T.eq(GetBackgroundForRole(), "fixture-role")
    T.eq(st.installedFrom.GetBackgroundForRole, "blizzard-ui")
    T.eq(st.generated.GetBackgroundForRole, nil)
end)

test("feat/l9-uisource: hand ports give way to the real definition; a table keeps its identity", function()
    local before = rawget(_G, "AuraUtil")
    local st = uisClient("era", UIS)
    T.eq(Square(3), "fixture-square", "hand port")
    T.eq(CopyValuesAsKeys(), "fixture-copy", "hand port")
    T.eq(st.installedFrom.Square, "blizzard-ui")
    T.eq(st.installedFrom.CopyValuesAsKeys, "blizzard-ui")
    T.eq(st.generated.Square, nil, "no longer a stub")
    T.ok(AuraUtil ~= nil and AuraUtil.ForEachAura() == "fixture-aura", "the census table's member")
    T.eq(st.installedFrom["AuraUtil.ForEachAura"], "blizzard-ui")
    T.eq(AuraUtil.NotInTheCensus(), "fixture-extra", "a member the census lacks is added: a mixin gathers its methods from the mixins it builds on")
    T.ok(st.installedFrom["AuraUtil.FindAura"] ~= "blizzard-ui", "a member that aliases a stub is no definition: the hand port stays")
    T.eq(FixtureOnlyName, nil, "a name the census lacks stays out")
    T.eq(st.generated["AuraUtil.ForEachAura"], nil)
end)

test("feat/l9-uisource: a read-only addon stays out; a frame-making, failing or aliasing file installs nothing; a later helper is found", function()
    local st = uisClient("era", UIS)
    T.eq(ApproximatelyEqual(), "fixture-widget", "a widget file (Scroll) installs too")
    T.eq(GetValueOrCallFunction(), nil, "an addon the list only reads (Blizzard_StaticPopup) never installs")
    T.eq(ClampMod(), "fixture-sharedxml", "another Blizzard_SharedXML file installs")
    T.eq(NegateIf(), "fixture-frame-file", "a file that makes a frame while loading is read: the frame is the fake client's own")
    T.eq(CalculateDistance(0, 0, 3, 4), 5, "an error leaves the hand port intact")
    T.eq(ClampDegrees(-1), 359, "an alias cannot replace a hand port")
    T.eq(st.installedFrom.ClampDegrees, "fake_blizzard.lua")
    T.eq(CalculateDistanceSq(), "fixture-retry", "Retry.lua ran again after Helper.lua")
    local skipped = st.uiSource.skipped
    T.eq(skipped["Blizzard_SharedXMLBase/Frames.lua"], nil)
    T.ok(skipped["Blizzard_SharedXMLBase/Broken.lua"]:find("fixture failure", 1, true))
    T.eq(skipped["Blizzard_SharedXMLBase/Retry.lua"], nil)
end)

test("feat/l9-uisource: the client picks the TOC game types", function()
    uisClient("forever", UIS)
    T.eq(RoundToSignificantDigits and RoundToSignificantDigits(), "fixture-mainline")
    T.eq(Sign(-1), -1, "the classic-only file stays out of Forever")
    uisClient("era", UIS)
    T.eq(Sign(), "fixture-classic")
end)

test("feat/l9-uisource: the real function reads the fake client through the sandbox", function()
    uisClient("era", UIS)
    T.eq(FixtureCallsGlobals, nil, "not a census name, so not installed")
end)

test("feat/l9-uisource: the source is level 9 only", function()
    if uisRestore then uisRestore() end
    uisRestore = H.snapshot()
    T.finally(function() if uisRestore then uisRestore(); uisRestore = nil end end)
    local surface = assert(H.clientSurface("era", "."))
    H.stubClient({ client = surface, widgets = true, gameData = true, level8 = true, uiSource = UIS })
    T.eq(Square(), nil, "level 8 ignores the source")
end)

test("Blizzard auction categories load on demand before ADDON_LOADED", function()
    withRealData()
    for _, toc in ipairs({ ERA, FOREVER }) do
        local era = toc == ERA
        local name = era and "Blizzard_AuctionUI" or "Blizzard_AuctionHouseUI"
        local source = H.uiSourceDir(era and "era" or "forever")
        W.withState(9, function(ctx)
            local received, count = nil, 0
            local listener = CreateFrame("Frame")
            listener:RegisterEvent("ADDON_LOADED")
            listener:SetScript("OnEvent", function(_, _, addon)
                if addon == name then received, count = AuctionCategories, count + 1 end
            end)
            T.ok(C_AddOns.IsAddOnLoadOnDemand(name))
            T.eq(AuctionCategories, nil)
            ctx.state({ auctions = { subClasses = { [Enum.ItemClass.Recipe] = { 0, 1 } } } })
            T.ok(C_AddOns.LoadAddOn(name))
            T.eq(count, 1)
            T.eq(received, AuctionCategories)
            T.ok(C_AddOns.LoadAddOn(name))
            T.eq(count, 1)
            T.eq(received, AuctionCategories)
            if not source then T.eq(AuctionCategories, nil); return end
            T.ok(type(received) == "table" and #received > 1, name)
            T.ok(ctx.uiSourceInstalled("AuctionCategories"))
            T.ok(ctx.uiSourceInstalled("AuctionFrame_CreateCategory"))
            local weapons = received[1]
            T.eq(weapons.name, AUCTION_CATEGORY_WEAPONS)
            local first = weapons.subCategories[1]
            local axe = era and first or first.subCategories[1]
            T.eq(axe.filters[1].classID, Enum.ItemClass.Weapon)
            T.eq(axe.filters[1].subClassID, Enum.ItemWeaponSubclass.Axe1H)
            T.eq(received[2].filters[1].classID, Enum.ItemClass.Armor)
            local recipes
            for _, category in ipairs(received) do
                if category.name == AUCTION_CATEGORY_RECIPES then recipes = category end
            end
            T.eq(#recipes.subCategories, 2, "subclasses supplied before load")
        end, toc, nil, source)
    end
end)

test("Blizzard auction categories fail closed for incomplete sources", function()
    W.withState(9, function()
        local fired = false
        local listener = CreateFrame("Frame")
        listener:RegisterEvent("ADDON_LOADED")
        listener:SetScript("OnEvent", function() fired = true end)
        local loaded, reason = C_AddOns.LoadAddOn("Blizzard_AuctionHouseUI")
        T.eq(loaded, false)
        T.eq(reason, "CORRUPT")
        T.ok(not C_AddOns.IsAddOnLoaded("Blizzard_AuctionHouseUI"))
        T.eq(AuctionCategories, nil)
        T.eq(fired, false)
    end, FOREVER, nil, UIS)
end)

test("UI source installation in addon hooks follows each client load", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        for _, source in ipairs({ UIS, false, UIS .. "/missing" }) do
            W.withState(9, function(ctx)
                T.eq(ctx.uiSourceInstalled("Square"), source == UIS)
                T.eq(ctx.uiSourceInstalled("GetTime"), false)
                T.eq(ctx.uiSourceInstalled("Absent.Helper"), false)
                T.eq(Square(3), source == UIS and "fixture-square" or 9)
                T.raises(function() ctx.uiSourceInstalled({}) end, "helper name")
            end, toc, nil, source)
        end
    end
    W.withState(8, function(ctx)
        T.raises(function() ctx.uiSourceInstalled("Square") end, "level 9")
    end)
end)

test("feat/l9-uisource: the runner uses opts.uiSource, false turns it off, and the environment is the default", function()
    local restore = H.snapshot()
    T.finally(restore)
    local function run(opts)
        opts.hooks = { t = function() return Square(3) end }
        local r = Runner.run({ toc = ERA, level = 9, steps = { { hook = "t" } } }, opts)
        local s = r.steps[#r.steps]
        T.ok(s and s.ok, tostring(s and s.detail))
        return s.detail
    end
    T.eq(run({ uiSource = UIS }), "returned [fixture-square]")
    T.eq(run({ uiSource = false }), "returned [9]")
    T.eq(H.uiSourceDir("era", false), nil)
    T.eq(H.uiSourceDir("era", "x"), "x")
    if not (os.getenv("CT_UI_SOURCE_ERA") or os.getenv("CT_UI_SOURCE_FOREVER")) then T.eq(H.uiSourceDir("era"), nil, "unset: no source") end
end)
test("Enum meta values are the smallest and largest member value, as measured (gap H12)", function()
    uisClient("era", UIS)
    local _, _, _, _, _, _, _, range = CalculateAngleBetween()
    T.same(range, { 1, 190, 139, 0, 127, 46 }, "Era: GameRule 1 to 190 in 139 members, Damageclass 0 to 127 in 46")
end)

test("feat/l9-uisource: load-time engine answers: CreateSecureDelegate, an inert answer, a number for a missing Enum member", function()
    local st = uisClient("era", UIS)
    local wrapped, early, member, later, secret, count, pad = CalculateAngleBetween()
    T.eq(secret, false, "issecretvalue is false while loading")
    T.eq(count, 2, "Enum.XMeta.NumValues counts the members of Enum.X the file read")
    T.eq(pad, nil, "no gamepad state")
    T.eq(wrapped, "wrapped")
    T.eq(early, "table", "a census stub answered an inert value while the file loaded")
    T.eq(member, "number")
    T.eq(later, 0, "at run time GetHaste answers as the fake client does (its typed default), not inert")
    T.eq(CreateSecureDelegate, nil, "the engine function is for the sandbox, not the fake client")
    T.eq(AuraUtil.fixtureState.count, 1, "an object's state reaches the census table")
    T.eq(st.installedFrom.CalculateAngleBetween, "blizzard-ui")
end)
test("feat/l9-uisource: an intrinsic frame type of the source's XML runs its mixin's OnLoad on a frame of that type", function()
    uisClient("era", UIS)
    local f = CreateFrame("EventFrame", nil, UIParent)
    T.eq(rawget(f, "fixtureReady"), true, "OnLoad_Intrinsic ran")
end)

test("feat/l9-uisource: a child's OnLoad runs before its parent's at level 9, in document order at level 8", function()
    local function order(level9)
        local surface = assert(H.clientSurface("era", "."))
        if uisRestore then uisRestore() end
        uisRestore = H.snapshot()
        T.finally(function() if uisRestore then uisRestore(); uisRestore = nil end end)
        local st = H.stubClient({ client = surface, widgets = true, gameData = true, level8 = true, level9 = level9 })
        local seen = {}
        _G.FxKidLoad = function() seen[#seen + 1] = "kid" end
        _G.FxParentLoad = function() seen[#seen + 1] = "parent" end
        -- the OnLoad comes from an inherited template, as ScrollBarBaseTemplate's does, so it is queued before the derived template's children
        st.frames.addonTemplates.FxBase = { name = "FxBase", scripts = { { handler = "OnLoad", func = "FxParentLoad" } } }
        st.frames.addonTemplates.FxParent = { name = "FxParent", inherits = "FxBase",
            children = { { type = "Frame", parentKey = "Kid", scripts = { { handler = "OnLoad", func = "FxKidLoad" } } } } }
        CreateFrame("Frame", nil, UIParent, "FxParent")
        return table.concat(seen, ",")
    end
    T.eq(order(true), "kid,parent")
    T.eq(order(false), "parent,kid")
end)
test("feat/l9-uisource: C math and table helpers Blizzard's MathUtil aliases, Font:SetIndentedWordWrap, and a template found without regard to case", function()
    if uisRestore then uisRestore() end
    uisRestore = H.snapshot()
    T.finally(function() if uisRestore then uisRestore(); uisRestore = nil end end)
    H.stubClient({ client = assert(H.clientSurface("forever", ".")), widgets = true, gameData = true, level8 = true, level9 = true })
    T.eq(math.wrap(370, 0, 360), 10)
    T.eq(math.sign(-3), -1)
    T.eq(math.normalize(5, 0, 10), 0.5)
    T.eq(table.count({ a = 1, b = 2 }), 2)
    local font = CreateFont("FxFont")
    font:SetIndentedWordWrap(true)
    T.eq(font:GetIndentedWordWrap(), true)
    local f = CreateFrame("Frame", nil, UIParent, "wowtrimscrollbar")
    T.ok(f.Track ~= nil, "wowtrimscrollbar is WowTrimScrollBar")
end)
test("feat/l9-uisource: a census frame whose callback tables were never set up gets them on first use", function()
    uisClient("era", UIS)
    local object = {} -- a frame the fake client made without its XML OnLoad
    T.eq(CallbackRegistryMixin.RegisterCallback(object), true, "OnLoad ran first")
    T.ok(object.callbackTables ~= nil)
end)
-- === end of feat/l9-uisource ===
-- === feat/l9-widgetstate: a setter keeps its state and the getter of its slot answers it (tests/fake_widgetstate.lua) ===
local function widgetPair(name, f, expected)
    test("widget transitions: " .. name, function()
        for _, client in ipairs({ ERA, FOREVER }) do T.eq(ok(9, f, client), "returned [" .. expected .. "]") end
    end)
end

widgetPair("loop direction, pause and finishing at a loop boundary", function(ctx)
    local g = UIParent:CreateAnimationGroup()
    local a = g:CreateAnimation("Alpha")
    a:SetDuration(1)
    g:SetLooping("BOUNCE")
    local idle = a:IsStopped()
    g:Play()
    local start = W.J(a:IsStopped(), g:GetLoopState())
    ctx.advance(1.25)
    g:Pause()
    local back = g:GetLoopState()
    g:Resume()
    g:Finish()
    g:Pause()
    ctx.advance(1)
    local pending = g:IsPendingFinish()
    g:Resume()
    ctx.advance(1)
    return W.J(idle, start, back, pending, g:IsPendingFinish(), g:IsDone(), a:IsStopped())
end, "true|false|FORWARD|REVERSE|true|false|true|true")

widgetPair("status values ease toward a target, retarget and snap", function(ctx)
    local b = CreateFrame("StatusBar")
    b:SetMinMaxValues(0, 100)
    b:SetValue(20)
    b:SetValue(80, Enum.StatusBarInterpolation.ExponentialEaseOut)
    local start = W.J(b:GetValue(), b:GetInterpolatedValue(), b:IsInterpolating())
    ctx.advance(0.1)
    local mid = b:GetInterpolatedValue()
    b:SetValue(10, Enum.StatusBarInterpolation.ExponentialEaseOut)
    local same = b:GetInterpolatedValue() == mid
    ctx.advance(3)
    local done = W.J(b:GetInterpolatedValue(), b:IsInterpolating())
    b:SetValue(30, Enum.StatusBarInterpolation.Immediate)
    return W.J(start, mid > 20 and mid < 80, same, done, b:GetInterpolatedValue())
end, "80|20|true|true|true|10|false|30")

widgetPair("per-vertex offsets, gradient clearing and color thumb textures", function()
    local c = CreateFrame("ColorSelect")
    local t = c:CreateTexture()
    t:SetBlockingLoadsRequested(true)
    local blocking = t:IsBlockingLoadRequested()
    t:SetBlockingLoadsRequested(false)
    t:SetVertexOffset(1, 3, -2)
    t:SetVertexOffset(4, 6, 8)
    local before = W.J(t:GetVertexOffset(1))
    t:ClearVertexOffsets()
    c:SetColorAlphaThumbTexture(t)
    c:SetColorWheelThumbTexture(81)
    c:SetColorValueThumbTexture(82)
    c:SetAlphaGradient(0, { x = 0, y = 1 })
    local has = c:HasAlphaGradient()
    c:ClearAlphaGradient()
    return W.J(blocking, t:IsBlockingLoadRequested(), before, W.J(t:GetVertexOffset(4)), c:GetColorAlphaThumbTexture() == t, c:GetColorWheelThumbTexture():GetTexture(),
        c:GetColorValueThumbTexture():GetTexture(), has, c:HasAlphaGradient())
end, "true|false|3|-2|0|0|true|81|82|true|false")

widgetPair("edit display text and font capacity preserve multibyte characters", function(ctx)
    ctx.character({ input = { fieldSizes = { TestLogText = 128 } } })
    local f = UIParent:CreateFontString("TestLogText")
    local e = CreateFrame("EditBox")
    local empty = e:HasText()
    e:SetText("AéB")
    local plain = e:GetDisplayText()
    e:SetPassword(true)
    local hidden = e:GetDisplayText()
    return W.J(f:GetFieldSize(), empty, e:HasText(), plain, hidden, e:GetText())
end, "128|false|true|AéB|***|AéB")

widgetPair("message IDs preserve live font strings until cleared", function()
    local m = CreateFrame("MessageFrame")
    m:AddMessage("First", 1, 0, 0, 1, 42)
    m:AddMessage("Second", 1, 1, 1, 1, 73)
    local fs = m:GetFontStringByID(42)
    local result = W.J(m:HasMessageByID(42), m:HasMessageByID(1), fs:GetText(), fs == m:GetFontStringByID(42))
    m:Clear()
    return W.J(result, m:HasMessageByID(42), m:GetFontStringByID(73) == nil)
end, "true|false|First|true|false|true")

widgetPair("simple HTML exposes ordered content with fresh text nodes", function()
    local h = CreateFrame("SimpleHTML")
    h:SetText('<html><body><h1 align="center">Title</h1><p>One &amp; Two</p></body></html>')
    local data = h:GetTextData()
    data[2].text = "edit"
    local result = W.J(#data, data[1].type, data[1].align, data[1].text, h:GetTextData()[2].text)
    h:SetText("Plain")
    return W.J(result, h:GetTextData()[1].text)
end, "2|H1|CENTER|Title|One & Two|Plain")

test("level 9 widget state: a setter's value is read back by its getter, level 8 answers the typed default", function()
    local function f()
        local b = CreateFrame("Button", nil, UIParent)
        local before = { b:IsMovable(), b:IsEnabled(), b:IsMouseEnabled(), b:GetFrameStrata() }
        b:SetMovable(true); b:EnableMouse(false); b:Disable(); b:SetFrameStrata("DIALOG"); b:SetClampedToScreen(true)
        b:EnableKeyboard(true); b:SetFrameLevel(7); b:SetToplevel(true)
        local mid = { b:IsMovable(), b:IsEnabled(), b:IsMouseEnabled(), b:GetFrameStrata(), b:IsClampedToScreen(), b:IsKeyboardEnabled(), b:GetFrameLevel() }
        b:Enable(); b:SetEnabled(false)
        local late = b:IsEnabled()
        b:SetEnabled(true)
        return table.concat({ tostring(before[1]), tostring(before[2]), tostring(before[3]), tostring(before[4]) }, ",") .. "|"
            .. table.concat({ tostring(mid[1]), tostring(mid[2]), tostring(mid[3]), tostring(mid[4]), tostring(mid[5]), tostring(mid[6]), tostring(mid[7]) }, ",")
            .. "|" .. tostring(late) .. "," .. tostring(b:IsEnabled())
    end
    T.eq(ok(9, f, FOREVER), "returned [false,true,true,MEDIUM|true,false,false,DIALOG,true,true,7|false,true]")
    -- level 8 keeps the typed defaults: nothing was kept
    T.eq(ok(8, f, FOREVER), "returned [false,false,false,nil|false,false,false,nil,false,false,0|false,false]")
end)

test("level 9 widget state: font string, texture and bar getters answer what was set, and a new object its default", function()
    T.eq(ok(9, function()
        local fs = UIParent:CreateFontString()
        local a = { fs:GetJustifyH(), fs:GetJustifyV(), select("#", fs:GetShadowOffset()) }
        fs:SetJustifyH("LEFT"); fs:SetJustifyV("TOP"); fs:SetShadowOffset(1, -1); fs:SetSpacing(3); fs:SetWordWrap(false)
        local eb = CreateFrame("EditBox", nil, UIParent); eb:SetTextInsets(1, 2, 3, 4)
        local x, y = fs:GetShadowOffset()
        local t = UIParent:CreateTexture()
        local r1, g1, b1, a1 = t:GetVertexColor()
        t:SetVertexColor(0.5, 0.25, 0.125); t:SetBlendMode("ADD"); t:SetDrawLayer("OVERLAY", 3); t:SetDesaturated(true)
        local r2, g2, b2, a2 = t:GetVertexColor()
        local layer, sub = t:GetDrawLayer()
        local s = CreateFrame("StatusBar", nil, UIParent)
        s:SetStatusBarTexture(1234)
        s:SetOrientation("VERTICAL"); s:SetStatusBarColor(1, 0, 0)
        return table.concat({ a[1], a[2], a[3], fs:GetJustifyH(), fs:GetJustifyV(), x, y, fs:GetSpacing(), tostring(fs:CanWordWrap()), table.concat({ eb:GetTextInsets() }, "-"),
            r1, g1, b1, a1, r2, g2, b2, a2, t:GetBlendMode(), layer, sub, tostring(t:IsDesaturated()), s:GetOrientation(), s:GetStatusBarColor() }, ",")
    end, FOREVER), "returned [CENTER,MIDDLE,2,LEFT,TOP,1,-1,3,false,1-2-3-4,1,1,1,1,0.50196078431373,0.25098039215686,0.12549019607843,1,ADD,OVERLAY,3,true,VERTICAL,1,0,0,1]")
end)

test("level 9 widget state: anchors are kept, replaced by point name, cleared, and give the frame's rectangle", function()
    local function f()
        local p = CreateFrame("Frame", nil, UIParent)
        local lonely = { p:GetLeft(), p:GetNumPoints(), select("#", p:GetPoint()) }
        p:SetSize(100, 50); p:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 10, 20)
        local c = CreateFrame("Frame", nil, p)
        c:SetSize(20, 10); c:SetPoint("CENTER")
        local cx, cy = c:GetCenter()
        local pt, rel, relPt, x, y = p:GetPoint()
        local out = { p:GetLeft(), p:GetBottom(), p:GetRight(), p:GetTop(), cx, cy, pt, tostring(rel == UIParent), relPt, x, y, p:GetNumPoints() }
        p:SetPoint("BOTTOMLEFT", 5, 6)
        local x2, y2 = select(4, p:GetPoint(1))
        p:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -5, -5)
        local n = p:GetNumPoints()
        local w, h = select(3, p:GetRect())
        p:ClearAllPoints()
        local all = CreateFrame("Frame", nil, p); all:SetAllPoints()
        local ap = all:GetPoint(2)
        return table.concat({ tostring(lonely[1]), lonely[2], lonely[3], table.concat(out, ","), x2, y2, n, w > 0 and "wide" or "flat", p:GetNumPoints(),
            tostring((p:GetLeft())), tostring(ap), all:GetNumPoints(), all:GetLeft() == nil and "nil" or "set" }, ";")
    end
    T.eq(ok(9, f, FOREVER), "returned [nil;0;0;10,20,110,70,60,45,BOTTOMLEFT,true,BOTTOMLEFT,10,20,1;5;6;2;wide;0;nil;BOTTOMRIGHT;2;nil]")
    -- level 8 keeps the measured constant GetPoint
    T.eq(ok(8, function() local p = CreateFrame("Frame"); p:SetPoint("TOP"); return p:GetNumPoints(), (p:GetPoint()) end, FOREVER), "returned [0, CENTER]")
end)

test("level 9 widget state: text sizes follow the text and the font, a fixed width wraps and truncates", function()
    T.eq(ok(9, function()
        local fs = UIParent:CreateFontString()
        local empty = { fs:GetStringWidth(), fs:GetStringHeight(), 0, fs:GetNumLines() }
        fs:SetFont("Fonts\\FRIZQT__.TTF", 10, ""); fs:SetText("abcd|cff00ff00efgh|r")
        local eb = CreateFrame("EditBox"); eb:SetText("abcd|cff00ff00efgh|r")
        local one = { fs:GetStringWidth(), fs:GetStringHeight(), eb:GetNumLetters(), fs:GetNumLines() }
        fs:SetFormattedText("%d lines\nof %s", 2, "text")
        local two = { fs:GetStringWidth(), fs:GetStringHeight(), fs:GetNumLines(), fs:GetText() }
        fs:SetWidth(20); fs:SetWordWrap(false)
        local cut = { fs:IsTruncated(), fs:GetStringWidth() > 20, fs:GetUnboundedStringWidth() > 20 }
        fs:SetWordWrap(true)
        local wrapped = { fs:IsTruncated(), fs:GetStringWidth(), fs:GetWrappedWidth(), fs:GetNumLines() }
        return table.concat({ table.concat(empty, ","), table.concat(one, ","), table.concat(two, ","), tostring(cut[1]), tostring(cut[2]), tostring(cut[3]),
            tostring(wrapped[1]), wrapped[2], wrapped[3], wrapped[4] }, ";")
    end, FOREVER), "returned [0,0,0,0;40,10,8,1;35,20,2,2 lines" .. "\n" .. "of text;true;true;true;false;35;20;4]")
    T.eq(ok(8, function() local fs = UIParent:CreateFontString(); fs:SetText("abcd"); return fs:GetStringWidth() end, FOREVER), "returned [80]")
end)

test("level 9 widget state: edit box focus moves between boxes and runs the focus scripts; Insert and numbers use the text", function()
    T.eq(ok(9, function()
        local log = {}
        local a, b = CreateFrame("EditBox", nil, UIParent), CreateFrame("EditBox", nil, UIParent)
        a:SetScript("OnEditFocusGained", function() log[#log + 1] = "a+" end); a:SetScript("OnEditFocusLost", function() log[#log + 1] = "a-" end)
        b:SetScript("OnEditFocusGained", function() log[#log + 1] = "b+" end)
        local none = a:HasFocus()
        a:SetFocus(); a:SetFocus(); local first = { a:HasFocus(), b:HasFocus() } -- a second call keeps focus and runs no script
        b:SetFocus(); local second = { a:HasFocus(), b:HasFocus() }
        b:ClearFocus()
        a:SetText("12"); a:Insert("5")
        local n = a:GetNumber()
        a:SetNumber(7)
        return table.concat({ tostring(none), tostring(first[1]), tostring(first[2]), tostring(second[1]), tostring(second[2]), tostring(b:HasFocus()),
            table.concat(log, "/"), a:GetText(), n, a:GetNumber() }, ",")
    end, FOREVER), "returned [false,true,false,false,true,false,a+/a-/b+,7,125,7]")
end)

test("level 9 widget state: texture coordinates, atlas, masks and the button textures are kept", function()
    T.eq(ok(9, function()
        local t = UIParent:CreateTexture()
        local d = { t:GetTexCoord() }
        t:SetTexCoord(0.1, 0.9, 0.2, 0.8)
        local c = { t:GetTexCoord() }
        t:SetTexCoord(0, 1, 1, 0, 0, 0, 1, 1)
        local e = { t:GetTexCoord() }
        t:SetAtlas("bag-border")
        local m1, m2 = UIParent:CreateMaskTexture(), UIParent:CreateMaskTexture()
        t:AddMaskTexture(m1); t:AddMaskTexture(m2); t:AddMaskTexture(m1); t:RemoveMaskTexture(m1)
        local b = CreateFrame("Button", nil, UIParent)
        b:SetNormalTexture("Interface\\Icons\\X"); b:SetHighlightTexture("Interface\\Icons\\Y", "ADD")
        local nt, ht = b:GetNormalTexture(), b:GetHighlightTexture()
        local again = b:GetNormalTexture() == nt
        b:ClearNormalTexture()
        return table.concat({ table.concat(d, ""), table.concat(c, ","), table.concat(e, ""), t:GetAtlas(), t:GetNumMaskTextures(), tostring(t:GetMaskTexture(1) == m2),
            tostring(nt:GetTexture()), ht:GetBlendMode(), tostring(again), tostring(b:GetNormalTexture() ~= nt) }, ";")
    end, FOREVER), "returned [00011011;0.1,0.2,0.1,0.8,0.9,0.2,0.9,0.8;01100011;bag-border;1;true;Interface\\Icons\\X;ADD;true;true]")
end)

test("level 9 widget state: events, dragging, animations and ranges answer what was done", function()
    T.eq(ok(9, function()
        local f = CreateFrame("Frame", nil, UIParent)
        local none = f:IsEventRegistered("PLAYER_LOGIN")
        f:RegisterEvent("PLAYER_LOGIN"); f:RegisterEvent("BAG_UPDATE")
        local on = f:IsEventRegistered("PLAYER_LOGIN")
        f:UnregisterEvent("PLAYER_LOGIN")
        local mid = { f:IsEventRegistered("PLAYER_LOGIN"), f:IsEventRegistered("BAG_UPDATE") }
        f:UnregisterAllEvents()
        f:SetMovable(true); local d0 = f:IsDragging(); f:StartMoving(); local d1 = f:IsDragging(); f:StopMovingOrSizing(); local d2 = f:IsDragging()
        local g = f:CreateAnimationGroup()
        local a1, a2 = g:CreateAnimation("Alpha"), g:CreateAnimation("Translation")
        a1:SetDuration(0.5); a1:SetOrder(1); a1:SetStartDelay(2)
        local sf = CreateFrame("ScrollFrame", nil, UIParent); local ch = CreateFrame("Frame", nil, sf)
        sf:SetSize(100, 100); ch:SetSize(100, 340); sf:SetScrollChild(ch); sf:SetVerticalScroll(50)
        return table.concat({ tostring(none), tostring(on), tostring(mid[1]), tostring(mid[2]), tostring(f:IsEventRegistered("BAG_UPDATE")),
            tostring(d0), tostring(d1), tostring(d2), select("#", g:GetAnimations()), a1:GetDuration(), a2:GetDuration(),
            sf:GetVerticalScrollRange(), sf:GetHorizontalScrollRange(), sf:GetVerticalScroll(), tostring(f:IsMouseOver()), tostring(f:IsForbidden()) }, ",")
    end, FOREVER), "returned [false,true,false,true,false,false,true,false,2,0.5,0,0,0,50,false,false]")
end)

test("level 9 widget state: a stored value is the one the setter was given, nilable arguments and defaults included", function()
    T.eq(ok(9, function()
        local t = UIParent:CreateTexture()
        t:SetVertexColor(1, 0, 0)
        local _, _, _, a = t:GetVertexColor()
        local f = CreateFrame("Frame", nil, UIParent)
        f:SetHitRectInsets(1, 2, 3, 4)
        return a, select(4, f:GetHitRectInsets()), (select(2, f:GetResizeBounds()))
    end, FOREVER), "returned [1, 4, 0]")
end)

for _, client in ipairs({"era", "forever"}) do
    test("widget coverage: " .. client .. " anchor adjustments and scroll range notifications", function()
        uisClient(client, false)
        local f = CreateFrame("ScrollFrame", nil, UIParent)
        f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 1, 2)
        f:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -5, -7)
        f:AdjustPointsOffset(3, -4)
        T.same({select(4, f:GetPoint(1))}, {4, -2})
        T.same({select(4, f:GetPoint(2))}, {-2, -11})
        f:ClearAllPoints()
        f:SetSize(50, 80)
        local child = CreateFrame("Frame", nil, f)
        child:SetSize(100, 140)
        f:SetScrollChild(child)
        local events = {}
        f:SetScript("OnScrollRangeChanged", function(_, x, y) events[#events+1] = {x,y} end)
        f:UpdateScrollChildRect()
        f:UpdateScrollChildRect()
        child:SetSize(25, 100)
        f:UpdateScrollChildRect()
        T.same(events, {{50,60},{0,20}})
    end)
end

for _, client in ipairs({"era", "forever"}) do
    test("dressing room: " .. client .. " packaged item eligibility selects player or visible side panel", function()
        local st = uisClient(client, false)
        st.character.set({ bags = { [0] = { slots = { { id = 817711, link = "item:817711",
            transmog = { sourceID = 87, base = {appearanceID = 87} } }, { id = 817712, link = "item:817712",
            transmog = { base = {appearanceID = 0} } } } } } })
        st.capi.set({ transmog = { sources = { [87] = { itemID = 817711, visualID = 17, slotID = 1 } } } })
        DressUpFrame:Hide()
        SideDressUpFrame:Hide()
        local parent = CreateFrame("Frame")
        SideDressUpFrame.parentFrame = parent
        parent:Hide()
        T.eq(DressUpItemLink(nil), false)
        T.eq(DressUpItemLink("item:817712"), false)
        T.eq(DressUpFrame:IsShown(), false)
        T.eq(DressUpItemLink("item:817711"), true)
        T.eq(DressUpFrame:IsShown(), true)
        local actor = client == "era" and DressUpModelFrame or DressUpFrame.ModelScene:GetPlayerActor()
        T.eq(actor:GetItemTransmogInfo(1).appearanceID, 87)
        parent:Show()
        T.eq(DressUpItemLink("item:817711"), true)
        T.eq(SideDressUpFrame:IsShown(), true)
        local side = client == "era" and SideDressUpModel or SideDressUpFrame.ModelScene:GetPlayerActor()
        T.eq(side:GetItemTransmogInfo(1).appearanceID, 87)
        T.ok(actor ~= side)
        T.eq(DressUpTexturePath("Gnome"), "Interface\\DressUpFrame\\DressUpBackground-" .. (client == "era" and "Dwarf" or "Gnome"))
    end)
end

test("dressing room: Forever forced frame and absent player actor", function()
    uisClient("forever", false)
    local frame, received = CreateFrame("Frame")
    local actor = { TryOn = function(_, link) received = link; return Enum.ItemTryOnReason.Success end }
    frame.ModelScene = { GetPlayerActor = function() return actor end }
    T.eq(DressUpVisualLink(frame, "item:777"), true)
    T.eq(received, "item:777")
    actor = nil
    T.eq(DressUpVisualLink(frame, "item:778"), false)
    T.eq(received, "item:777")
end)

for _, client in ipairs({"era", "forever"}) do
    test("compact setup: " .. client .. " bars, size and group options update on reused frames", function()
        uisClient(client, false)
        local f = CreateFrame("Frame")
        f.groupType, f.unit = CompactRaidGroupTypeEnum.Party, "player"
        for _, key in ipairs({"healthBar", "powerBar"}) do
            f[key] = CreateFrame("StatusBar", nil, f)
            f[key]:SetStatusBarTexture(123)
        end
        f.roleIcon, f.name, f.statusText = f:CreateTexture(), f:CreateFontString(), f:CreateFontString()
        f.readyCheckIcon, f.centerStatusIcon = f:CreateTexture(), f:CreateTexture()
        f.totalAbsorb, f.totalAbsorbOverlay = f:CreateTexture(), f:CreateTexture()
        local calls = 0
        f.UpdatePrivateAuras = function(_, force) if force then calls = calls + 1 end end
        local options = DefaultCompactUnitFrameSetupOptions
        options.displayPowerBar, options.displayOnlyHealerPowerBars, options.pvpDisplayPowerBar = true, false, false
        f:SetAlpha(.2)
        DefaultCompactUnitFrameSetup(f)
        T.same({f:GetSize()}, {72,36})
        T.eq(f:GetAlpha(), 1)
        T.eq(f.optionTable, DefaultCompactUnitFrameOptions)
        T.eq(f.powerBar:IsShown(), true)
        T.eq(select(5, f.healthBar:GetPointByName("BOTTOMRIGHT")), 9)
        T.same({f.maxBuffs, f.maxDebuffs, f.maxDispelDebuffs, f.powerBarUsedHeight}, {6,5,3,8})
        T.eq(f.totalAbsorb.overlay, f.totalAbsorbOverlay)
        T.eq(f.totalAbsorb:GetAtlas(), "raidframe-shield-fill")
        T.eq(calls, 4)
        T.eq(CompactUnitFrame_IsPartyFrame(f), true)
        T.eq(CompactUnitFrame_IsPvpFrame(f), false)
        local manager = EditModeManagerFrame
        manager.GetRaidFrameWidth = function() return 144 end
        manager.GetRaidFrameHeight = function() return 72 end
        manager.GetRaidFrameIconScale = function() return 5 end
        manager.GetRaidFrameAuraOrganizationType = function() return Enum.RaidAuraOrganizationType.BuffsTopDebuffsBottom end
        f.groupType = CompactRaidGroupTypeEnum.Arena
        local setup = client == "era" and f.optionTable.updateAllSetupFunc or f.updateAllSetupFunc
        setup(f)
        setup(f)
        T.same({f:GetSize()}, {144,72})
        T.same({f.maxBuffs, f.maxDebuffs, f.maxDispelDebuffs, f.powerBarUsedHeight}, {0,5,0,0})
        T.eq(f.powerBar:IsShown(), false)
        T.eq(select(5, f.healthBar:GetPointByName("BOTTOMRIGHT")), 1)
        T.eq(f.readyCheckIcon:GetWidth(), 40)
        T.eq(f.centerStatusIcon:GetWidth(), 44)
        T.eq(f.statusText:GetHeight(), 2 * f.statusText.cachedBaseFontSize)
        T.eq(f.name:GetJustifyH(), "CENTER")
        T.eq(client == "era" and f.auraSize or f.buffAuraSize, 22)
        T.eq(calls, 8)
    end)

    test("compact setup: " .. client .. " dirty updates are coalesced and released", function()
        uisClient(client, false)
        local f, got = CreateFrame("Frame"), {}
        f.UpdatePrivateAuras = function(self, force, skip)
            got[#got+1] = force and (skip or self.avoidPrivateAuraAnchorChange) and "aura" or "wrong"
        end
        H.stub(_G, "CompactUnitFrame_UpdateHealth", function() got[#got+1] = "health" end)
        H.stub(_G, "CompactUnitFrame_UpdateHealPrediction", function() got[#got+1] = "prediction" end)
        H.stub(_G, "CompactUnitFrame_UpdateReadyCheck", function() got[#got+1] = "ready" end)
        f.readyCheckDecay = 1
        CompactUnitFrame_SetAurasDirty(f)
        CompactUnitFrame_SetHealthDirty(f)
        CompactUnitFrame_SetHealthDirty(f)
        CompactUnitFrame_SetHealPredictionDirty(f)
        f:GetScript("OnUpdate")(f, 1)
        T.same(got, {"aura", "health", "prediction"})
        f:GetScript("OnUpdate")(f, 1)
        T.same(got, {"aura", "health", "prediction", "ready"})
        T.eq(f:GetScript("OnUpdate"), nil)
    end)
end

test("managed positions: Era stacks default bars, adjusts chat and restores artwork", function()
    uisClient("era", false)
    local left, right, pet = MultiBarBottomLeft, MultiBarBottomRight, PetActionBar
    left:Show()
    right:Show()
    for _, f in ipairs({left, right, pet, MainStatusTrackingBarContainer, ChatFrame1}) do
        f.systemInfo = { isInDefaultPosition = true }
    end
    local art
    pet.ShouldShowBackgroundArt = function() return true end
    pet.SetBackgroundArtShown = function(_, value) art = value end
    left:SetHeight(32)
    pet:SetHeight(25)
    local function y(f) return select(5, f:GetPoint()) end
    UIParent_ManageFramePositions()
    T.eq(y(left), 57)
    T.eq(y(right), 57)
    T.eq(y(pet), 95)
    T.eq(art, false)
    T.eq(y(ChatFrame1), 138)
    left:Hide()
    UIParent_ManageFramePositions()
    T.eq(y(pet), 55)
    T.eq(y(ChatFrame1), 120)
    T.eq(art, true)
    UIParent_ManageFramePositions()
    T.eq(y(pet), 55)
end)

test("managed positions: Era dragging reserves space and custom bars opt out", function()
    uisClient("era", false)
    local bar = MultiBarBottomLeft
    bar:Show()
    StanceBar:Show() -- hidden after login for a character without stances
    for _, f in ipairs({bar, SecondaryStatusTrackingBarContainer, StanceBar}) do
        f.systemInfo = { isInDefaultPosition = true }
    end
    bar:SetHeight(20)
    bar:SetPoint("CENTER", UIParent, "CENTER", 3, 7)
    bar.IsEditModeDragging = function() return true end
    UIParent_ManageFramePositions()
    T.eq(select(5, bar:GetPoint()), 7)
    T.eq(select(5, StanceBar:GetPoint()), 94)
    bar.IsSystemSettingDefault = function(_, setting) return setting ~= Enum.EditModeActionBarSetting.NumRows end
    UIParent_ManageFramePositions()
    T.eq(select(5, StanceBar:GetPoint()), 66)
    StanceBar.systemInfo.isInDefaultPosition = false
    SecondaryStatusTrackingBarContainer:Hide()
    UIParent_ManageFramePositions()
    T.eq(select(5, StanceBar:GetPoint()), 66)
end)

test("managed positions: Era container anchors account for bar edges and hidden bars", function()
    uisClient("era", false)
    local bottom, right = UIParentBottomManagedFrameContainer, UIParentRightManagedFrameContainer
    MultiBarRight.systemInfo = {isInDefaultPosition=true}
    MultiBarRight:Show()
    MultiBarRight:SetPoint("RIGHT", UIParent, "RIGHT", -7, 0)
    MultiBarRight:SetWidth(35)
    MainActionBar:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 9)
    MainActionBar:SetHeight(39)
    local layouts = 0
    bottom.Layout = function() layouts = layouts + 1 end
    UIParent_ManageFramePositions()
    T.eq(select(5, bottom:GetPoint()), 53)
    T.eq(select(4, right:GetPoint()), -47)
    T.eq(layouts, 1)
    MainActionBar:Hide()
    MultiBarRight:Hide()
    UIParent_ManageFramePositions()
    T.eq(select(5, bottom:GetPoint()), 45)
    T.eq(select(4, right:GetPoint()), -5)
    T.eq(layouts, 2)
end)

test("widget coverage: slider XML orientation inherits and inline overrides win", function()
    for _, client in ipairs({"era", "forever"}) do
        uisClient(client, false)
        local xml = H.xmlModule()
        local tree = xml.parse([[
            <Ui>
                <Slider name="CTHorizontal" virtual="true" minValue="-1" maxValue="50" orientation="HORIZONTAL"/>
                <Slider name="CTVertical" inherits="CTHorizontal" minValue="0" orientation="VERTICAL"/>
                <Frame name="CTSliderParent"><Frames>
                    <Slider parentKey="Bar" minValue="-1" maxValue="75" orientation="HORIZONTAL"/>
                </Frames></Frame>
            </Ui>]])
        T.eq(xml.items(tree, nil, false)[1].def.orientation, nil)
        T.eq(xml.items(tree, nil, false)[1].def.maxValue, nil)
        for _, item in ipairs(xml.items(tree, nil, true)) do H.xmlWidget(item.def) end
        T.eq(CreateFrame("Slider", nil, UIParent):GetOrientation(), "VERTICAL")
        T.eq(CreateFrame("Slider", nil, UIParent, "CTHorizontal"):GetOrientation(), "HORIZONTAL")
        T.eq(CTVertical:GetOrientation(), "VERTICAL")
        T.same({CTVertical:GetMinMaxValues()}, {0, 50})
        T.same({CTSliderParent.Bar:GetMinMaxValues()}, {-1, 75})
        T.eq(CTSliderParent.Bar:GetOrientation(), "HORIZONTAL")
        CTSliderParent.Bar:SetOrientation("VERTICAL")
        T.eq(CTSliderParent.Bar:GetOrientation(), "VERTICAL")
    end
end)

test("widget coverage: XML history capacity inherits and explicit zero disables it", function()
    for _, client in ipairs({"era", "forever"}) do
        uisClient(client, false)
        local xml = H.xmlModule()
        local tree = xml.parse([[
            <Ui>
                <EditBox name="HistoryTemplate" virtual="true" historyLines="32"/>
                <EditBox name="HistoryOff" inherits="HistoryTemplate" historyLines="0"/>
                <Frame name="HistoryParent"><Frames>
                    <EditBox parentKey="Input" inherits="HistoryTemplate" historyLines="4"/>
                </Frames></Frame>
            </Ui>]])
        for _, item in ipairs(xml.items(tree, nil, true)) do H.xmlWidget(item.def) end
        T.eq(CreateFrame("EditBox", nil, UIParent, "HistoryTemplate"):GetHistoryLines(), 32)
        T.eq(HistoryOff:GetHistoryLines(), 0)
        T.eq(HistoryParent.Input:GetHistoryLines(), 4)
    end
end)

test("widget coverage: recording an action does not prove an effect", function()
    for _, client in ipairs({"era", "forever"}) do
        local st = uisClient(client, false)
        local f = CreateFrame("Frame")
        T.eq(H.memberClass(st.frames, "RegisterAllEvents"), "modeled")
        f:RegisterAllEvents()
        T.eq(f.events[H.state9.ALL_EVENTS], true)
        f:Raise()
        T.eq(f.calls.Raise.n, 0)
        T.eq(H.memberClass(st.frames, "Raise"), "modeled")
        T.eq(H.memberClass(st.frames, "Lower"), "modeled")
        local actor = CreateFrame("PlayerModel")
        actor:SetCamera(2)
        T.eq(actor:HasCustomCamera(), false)
        actor:MakeCurrentCameraCustom()
        T.eq(actor:HasCustomCamera(), true)
        T.eq(CreateFrame("PlayerModel"):HasCustomCamera(), false)
        actor:SetCamera(0)
        T.eq(actor:HasCustomCamera(), false)
        actor:RefreshCamera()
        T.eq(actor.calls.RefreshCamera.n, 0)
        T.eq(H.memberClass(st.frames, "RefreshCamera"), "modeled")
        T.eq(actor.calls.MakeCurrentCameraCustom.n, 0)
        T.eq(H.memberClass(st.frames, "MakeCurrentCameraCustom"), "modeled")
        T.eq(H.memberClass(st.frames, "SetPoint"), "modeled")
        T.eq(H.memberClass(st.frames, "GetFrameLevel"), "modeled")
    end
end)

test("level 9 widget state: every widget method used by three addon families is modeled; level 8 keeps defaulting them", function()
    local jns = {}
    assert(loadfile("CheckThat/Model/Json.lua"))("CheckThat", jns)
    local f = assert(io.open("tools/clients/usage.json")); local usage = jns.Json.Decode(f:read("*a")); f:close()
    local unmodeled = {}
    for _, client in ipairs({ "era", "forever" }) do
        local surface = assert(H.clientSurface(client, "."))
        -- each client build hides the runner's globals, so the globals come back after each
        local function classes(level9)
            local back = H.snapshot()
            local frames = H.stubClient({ client = surface, widgets = true, gameData = true, level8 = true, level9 = level9, taint = true,
                clock = { start = 1, precise = true, frameStep = H.FRAME_STEP } }).frames
            local out = {}
            for name, row in pairs(usage.usage[client].widgetMethods) do if row[1] >= 3 then out[name] = H.memberClass(frames, name) end end
            back()
            return out
        end
        local c9, c8 = classes(true), classes(false)
        local defaulted8 = 0
        for name, class in pairs(c9) do
            if class ~= "modeled" then unmodeled[#unmodeled + 1] = client .. ":" .. name end
            if c8[name] == "defaulted" then defaulted8 = defaulted8 + 1 end
        end
        T.ok(defaulted8 > 100, client .. " defaulted at level 8: " .. defaulted8)
    end
    table.sort(unmodeled)
    T.same(unmodeled, {})
end)

test("widget-returns.json keeps its level 8 keys and adds the state model by addition", function()
    local jns = {}
    assert(loadfile("CheckThat/Model/Json.lua"))("CheckThat", jns)
    local f = assert(io.open("tools/clients/widget-returns.json")); local d = jns.Json.Decode(f:read("*a")); f:close()
    T.eq(d.format, 1)
    T.same(d.clients.forever.SetAlpha, {})
    T.same(d.clients.forever.GetAlpha, { { "SingleColorValue", false } })
    T.same(d.state.forever.SetAlpha, { "s", "Alpha" })
    T.same(d.state.forever.GetAlpha, { "g", "Alpha" })
    T.same(d.state.forever.EnableMouse, { "en", "MouseEnabled" })
    T.same({ d.state.forever.IsMouseEnabled[1], d.state.forever.IsMouseEnabled[2] }, { "g", "MouseEnabled" })
    T.same(d.state.forever.SetEnabled[3], { ["1"] = false }) -- a documented argument default rides along
    T.same(d.state.forever.Disable, { "dis", "Enabled" })
    T.same(d.state.forever.SetSize, { "s", "Size" })
    T.same(d.state.forever.DoesClipChildren, { "g", "ClipsChildren" })
    -- a pair needs matching shapes: SetTexCoord (4 values) and GetTexCoord (8) stay apart, and a lone setter keeps its own slot
    T.same(d.state.forever.SetTexCoord, { "s", "TexCoord!" })
    T.eq(d.state.forever.GetTexCoord, nil)
end)
-- === end of feat/l9-widgetstate ===

test("fix/final-regress: an intrinsic frame type of the source makes the frames its XML lists (ScrollingMessageFrame's FontStringContainer)", function()
uisClient("era", UIS)
local f = CreateFrame("FixtureBoxFrame", nil, UIParent)
local holder = rawget(f, "Holder")
T.ok(holder ~= nil, "the keyed child exists")
T.eq(holder:GetParent() == f, true)
end)

test("source loads compile once and bind fresh globals and private tables on each pass", function()
    local U = dofile("tests/fake_uisource.lua")
    local path = "Addon/One.lua"
    local text = [[
local _, private = ...
private.count = (private.count or 0) + 1
function ReadCount() return private.count, Mark end
]]
    local index = { files = { path }, text = { [path] = { path = path, text = text } } }
    local compile, count = loadstring, 0
    H.stub(_G, "loadstring", function(source, ...)
        if source == text then count = count + 1 end
        return compile(source, ...)
    end)
    local a = U.sandbox(index, {})
    rawset(a, "Mark", 11)
    local b = U.sandbox(index, {})
    rawset(b, "Mark", 20)
    T.eq(count, 1)
    T.same({ a.ReadCount() }, { 1, 11 })
    T.same({ b.ReadCount() }, { 1, 20 })
    T.eq(debug.getinfo(b.ReadCount, "S").source, "@" .. path)
end)

test("source loads reuse index text without sharing runtime definitions", function()
    local prev = package.loaded["checkthat.uiSourceIndexes"]
    package.loaded["checkthat.uiSourceIndexes"] = nil
    T.finally(function() package.loaded["checkthat.uiSourceIndexes"] = prev end)
    local first = uisClient("era", UIS)
    first.uiSource.env.AuraUtil.fixtureState.count = 99
    local cache = package.loaded["checkthat.uiSourceIndexes"]
    T.ok(cache and next(cache), "utility index retained")
    local indexes = {}
    for key, index in pairs(cache) do indexes[key] = index end
    local second = uisClient("era", UIS)
    for key, index in pairs(indexes) do T.eq(package.loaded["checkthat.uiSourceIndexes"][key], index) end
    T.eq(second.uiSource.env.AuraUtil.fixtureState.count, 1)
end)

test("a named faux scroll frame registers its template scroll child", function()
    uisClient("era", UIS)
    local frame = CreateFrame("ScrollFrame", "CTFaux", UIParent, "FauxScrollFrameTemplate")
    T.ok(CTFauxScrollChildFrame)
    T.eq(frame:GetScrollChild(), CTFauxScrollChildFrame)
end)

test("slider value changes notify once and expose the new value", function()
    uisClient("era", UIS)
    local slider = CreateFrame("Slider")
    slider:SetMinMaxValues(0, 10)
    local values = {}
    slider:SetScript("OnValueChanged", function(self, value) values[#values + 1] = { self:GetValue(), value } end)
    slider:SetValue(5)
    slider:SetValue(5)
    slider:SetValue(7)
    T.same(values, { { 5, 5 }, { 7, 7 } })
end)

test("fake_uisource.sourceTemplates persists its cache across loadfile reloads and separates wanted sets", function()
    local prev = package.loaded["checkthat.uiSourceTemplates"]
    package.loaded["checkthat.uiSourceTemplates"] = nil
    T.finally(function() package.loaded["checkthat.uiSourceTemplates"] = prev end)
    local addonsDir = UIS .. "/Interface/AddOns"
    local u1 = assert(loadfile("tests/fake_uisource.lua"))()
    local scans = 0
    local origLuaFiles = u1.luaFiles
    u1.luaFiles = function(...) scans = scans + 1; return origLuaFiles(...) end
    local first = u1.sourceTemplates(addonsDir, "era", { FixtureBoxFrame = true })
    T.ok(scans > 0, "first call scans XML files")
    local afterFirst = scans
    local u2 = assert(loadfile("tests/fake_uisource.lua"))()
    u2.luaFiles = function(...) scans = scans + 1; return origLuaFiles(...) end
    local second = u2.sourceTemplates(addonsDir, "era", { FixtureBoxFrame = true })
    T.eq(scans, afterFirst)
    T.eq(second, first)
    local third = u2.sourceTemplates(addonsDir, "era", { OtherTemplate = true })
    T.ok(scans > afterFirst, "different wanted set scans separately")
    T.ok(third ~= first, "different wanted set gets its own cache entry")
end)

test("review: containsInert prevents Blizzard UI Lua from overwriting census tables like RAID_CLASS_COLORS with inert placeholders", function()
    local dir = W.tmpTree({
        ["Interface/AddOns/Blizzard_SharedXMLBase/Blizzard_SharedXMLBase.toc"] = "InertTest.lua\n",
        ["Interface/AddOns/Blizzard_SharedXMLBase/InertTest.lua"] = table.concat({
            -- Calling a census stub (GetBackgroundForRole) during UI source load returns the inert placeholder.
            "RAID_CLASS_COLORS = {",
            "    WARRIOR = { r = 0, g = 0, b = 0, colorStr = GetBackgroundForRole() },",
            "    MAGE = GetBackgroundForRole(),",
            "}",
        }, "\n") .. "\n",
    })
    uisClient("era", dir)
    T.ok(type(RAID_CLASS_COLORS.WARRIOR) == "table", "WARRIOR entry remains a table")
    T.ok(RAID_CLASS_COLORS.WARRIOR.r > 0.5, "WARRIOR keeps its census r value instead of being overwritten by table containing inert")
    T.ok(type(RAID_CLASS_COLORS.MAGE) == "table" and RAID_CLASS_COLORS.MAGE.b > 0.5, "MAGE keeps its census table instead of inert")
end)

test("#417: DropdownButton frames carry intrinsic='DropdownButton' and DropdownButton.lua is not skipped", function()
    local U = dofile("tests/fake_uisource.lua")
    T.eq(U.LATE_SKIP["Blizzard_Menu/DropdownButton.lua"], nil, "DropdownButton.lua is no longer skipped")
    uisClient("forever", UIS)
    local d = CreateFrame("DropdownButton", nil, UIParent)
    T.eq(d.intrinsic, "DropdownButton", "CreateFrame DropdownButton sets intrinsic")
end)

for _, client in ipairs({"era", "forever"}) do
    local source = H.uiSourceDir(client)
    if source then
        test("unit popup model: " .. client .. " packaged getters match client return counts, values and menu order", function()
            local paths = {}
            local function capture(dir)
                local st = uisClient(client, dir)
                if not dir then
                    for path, tag in pairs(st.installedFrom) do
                        if tag == "fake_unit_popup.lua" and path:match("^UnitPopup%w+%.%w+$")
                            and not path:match("%.CreateMenuDescription$") and not path:match("%.AssembleMenuEntries$")
                            and not path:match("^UnitPopupManager%.") then paths[#paths+1] = path end
                    end
                    table.sort(paths)
                end
                local names, result = {}, {}
                -- Source callbacks return the loader's private mixins. Compare by name.
                local env = _G
                if dir then
                    for i = 1, debug.getinfo(UnitPopupMenuSelf.GetEntries, "u").nups do
                        local key, fn = debug.getupvalue(UnitPopupMenuSelf.GetEntries, i)
                        if key == "inner" then env = getfenv(fn); break end
                    end
                end
                for name, value in pairs(env) do
                    if type(name) == "string" and name:match("^UnitPopup%w+$") and type(value) == "table" then names[value] = name end
                end
                local function pack(...) return {n=select("#", ...), ...} end
                for _, path in ipairs(paths) do
                    local name, method = path:match("^(%w+)%.(%w+)$")
                    if dir then T.eq(st.installedFrom[path], "blizzard-ui", path) end
                    local obj = _G[name]
                    local values = pack(obj[method](obj, {}))
                    if method == "GetEntries" and values[1] then
                        local entries = {}
                        for i, item in pairs(values[1]) do entries[i] = assert(names[item], path) end
                        values[1] = entries
                    end
                    result[path] = values
                end
                return result
            end
            local packaged = capture(false)
            T.ok(#paths > 3400)
            local reference = capture(source)
            for _, path in ipairs(paths) do T.same(packaged[path], reference[path], path) end
        end)
    end
    test("unit popup model: " .. client .. " leaf contracts, overrides and one-level menu expansion", function()
        local st = uisClient(client, false)
        local trade = UnitPopupTradeButtonMixin
        T.eq(trade:IsInlineMenu(), false)
        T.eq(select("#", trade:GetEntries()), 1)
        T.eq(trade:GetEntries(), nil)
        T.eq(trade:GetInteractDistance(), 2)
        T.eq(UnitPopupFollowButtonMixin:GetInteractDistance(), 4)
        T.eq(UnitPopupButtonBaseMixin:IsChecked({}), false)
        T.eq(UnitPopupButtonBaseMixin:IsEnabled({}), true)
        H.stub(_G, "HasFullControl", function() return false end)
        T.eq(trade:IsEnabled({ unit = "player" }), false)
        T.ok(st.generated["UnitPopupTradeButtonMixin.OnClick"], "do not invent a trade")
        local menu = UnitPopupManager:GetMenu("SELF")
        T.eq(menu, UnitPopupMenuSelf)
        T.eq(UnitPopupMenus.SELF, menu)
        for key, registered in pairs(UnitPopupMenus) do
            T.eq(UnitPopupManager:GetMenu(key), registered)
            T.eq(type(registered:AssembleMenuEntries({})), "table")
        end
        local rows = menu:GetEntries()
        T.eq(rows[1], UnitPopupRaidTargetButtonMixin)
        T.eq(rows[3], client == "era" and UnitPopupPvpFlagButtonMixin or UnitPopupSelfHighlightSelectButtonMixin)
        rows[1] = nil
        T.eq(menu:GetEntries()[1], UnitPopupRaidTargetButtonMixin)
        local parent = CreateFromMixins(UnitPopupTopLevelMenuMixin)
        local child = CreateFromMixins(UnitPopupTopLevelMenuMixin)
        function child:GetEntries() return {trade, menu} end
        function parent:GetEntries() return {child, trade} end
        local list = parent:AssembleMenuEntries({})
        T.eq(#list, 3)
        T.eq(list[1], trade)
        T.eq(list[2], menu)
        T.eq(list[3], trade)
        UnitPopupManager:RegisterMenu("CUSTOM", parent)
        T.eq(UnitPopupManager:GetMenu("CUSTOM"), parent)
        T.eq(UnitPopupManager:GetMenu("UNKNOWN"), nil)
    end)

    test("unit popup model: " .. client .. " menu callbacks retain context and check live state", function()
        uisClient(client, false)
        local entry = CreateFromMixins(UnitPopupCheckboxButtonMixin)
        local ctx, init, desc = {name="Test"}, {}, {}
        function desc:AddInitializer(fn) init[#init+1] = fn end
        function desc:SetOnEnter(fn) self.enter = fn end
        function desc:CreateCheckbox(text, selected, click)
            self.text, self.selected, self.click = text, selected, click
            return self
        end
        function entry:GetText(data) return data.name end
        function entry:IsChecked(data) return data.checked end
        function entry:OnClick(data) data.checked = not data.checked end
        ctx.menuElementPreInitializer = function() end
        T.eq(entry:CreateMenuDescription(desc, ctx), desc)
        T.eq(desc.text, "Test")
        T.eq(#init, client == "era" and 1 or 2)
        desc.click()
        T.eq(desc.selected(), true)
        local text = UIParent:CreateFontString(nil, nil, "GameFontNormal")
        ctx.name = "New"
        init[#init]({fontString=text})
        T.eq(text:GetText(), "New")
        function entry:GetTooltipText() return "Details" end
        function entry:ShouldPollTooltip() return true end
        local button = CreateFrame("Button")
        desc.enter(button)
        T.eq(button.UpdateTooltip, desc.enter)
        T.eq(button.showingTooltip, true)
        T.eq(GameTooltip:GetOwner(), button)
        function desc:HandleOnLeave(frame) self.left = frame end
        function entry:IsEnabled() return false end
        T.eq(desc.enter(button), false)
        T.eq(desc.left, button)
        T.eq(button.showingTooltip, nil)
    end)
end

for _, client in ipairs({"era", "forever"}) do
    local function controls()
        local st = uisClient(client, H.uiSourceDir(client))
        st.onUIFailure = function(path) error("client callback failed: "..path) end
        return st
    end
    test("shared controls: " .. client .. " press offsets survive normal release and clear on disable", function()
        controls()
        local b = Mixin(CreateFrame("Button"), ButtonStateBehaviorMixin)
        local icon = CreateFrame("Frame", nil, b):CreateTexture()
        icon:SetPoint("CENTER", b, "CENTER", 6, 7)
        local calls = 0
        function b:OnButtonStateChanged() calls = calls + 1 end
        b:SetDisplacedRegions(2, -3, icon)
        b:DesaturateIfDisabled()
        T.eq(b:OnEnter(), true)
        T.eq(b:OnMouseDown(), true)
        T.ok(b:IsDownOver())
        T.eq(select(4, icon:GetPoint()), 8)
        b:OnMouseUp()
        T.eq(select(4, icon:GetPoint()), 6)
        b:OnMouseDown()
        b:Disable()
        b:OnDisable()
        T.eq(b:IsDown(), nil)
        T.eq(select(4, icon:GetPoint()), 6)
        T.eq(select(5, icon:GetPoint()), 7)
        T.eq(icon:GetDesaturation(), 1)
        T.eq(b:OnEnter(), false)
        T.eq(calls, 5)
        b:Enable()
        b:OnEnable()
        T.eq(icon:GetDesaturation(), 0)
        icon:AdjustPointsOffset(4, 0)
        b:OnDisable()
        T.eq(select(4, icon:GetPoint()), client == "era" and 6 or 10)
        icon:SetPoint("CENTER", b, "CENTER", 12, 13)
        icon:ClearPointsOffset()
        T.eq(select(4, icon:GetPoint()), 12)
    end)
    test("shared controls: " .. client .. " template flyout placement, selection and external close", function()
        controls()
        local button = CreateFrame("Button", nil, UIParent, "FlyoutButtonTemplate")
        local popup = CreateFrame("Frame", nil, UIParent, "FlyoutPopupTemplate")
        local child = CreateFrame("Frame", nil, popup, "FlyoutPopupButtonTemplate")
        button:SetPopup(popup)
        T.ok(button.Arrow:IsShown())
        T.eq(button:GetArrowRotation(), 180)
        button:SetPopupDirection("LEFT")
        button:TogglePopup()
        T.eq(button:GetArrowRotation(), 90)
        T.eq(popup:GetPoint(), "RIGHT")
        T.eq(popup:GetParent(), button)
        T.eq(popup.Background.HorizontalMiddle:GetHeight(), 38)
        T.ok(popup.Background.HorizontalMiddle:IsShown())
        T.eq(child:GetPopup(), popup)
        child:OnClick()
        T.eq(button:IsPopupOpen(), false)
        button:SetPopupDirection("UP")
        button:TogglePopup()
        T.eq(popup:GetPoint(), "BOTTOM")
        T.eq(popup.Background.Start:GetWidth(), 38)
        popup:Hide()
        T.eq(button:IsPopupOpen(), false)
        button:ClearPopup()
        T.eq(button.Arrow:IsShown(), false)
    end)
    test("shared controls: " .. client .. " tooltip ownership, parent scripts and menu style", function()
        controls()
        local parent = CreateFrame("Frame")
        local b = Mixin(CreateFrame("Button", nil, parent), DefaultTooltipMixin)
        b.HoverBackground = b:CreateTexture()
        b:OnLoad()
        b:SetCustomTooltipAnchoring(parent, "ANCHOR_LEFT", 2, 4)
        local hits = 0
        b:SetTooltipFunc(function() hits = hits + 1 end)
        b:GetScript("OnEnter")(b)
        T.eq(SettingsTooltip:GetOwner(), parent)
        T.ok(b.HoverBackground:IsShown())
        b:GetScript("OnLeave")(b)
        T.eq(SettingsTooltip:IsShown(), false)
        T.eq(b.HoverBackground:IsShown(), false)
        parent:SetScript("OnEnter", function(_, n) hits = hits + n end)
        DropDownMenuButtonMixin.OnEnter(b, 2)
        T.eq(hits, 3)
        local style = CreateFromMixins(MenuStyle2Mixin)
        local textures = {}
        function style:AttachTexture()
            local t = parent:CreateTexture(nil, "BACKGROUND", nil, 2)
            textures[#textures+1] = t
            return t
        end
        style:Generate()
        T.eq(#textures, client == "era" and 2 or 1)
        T.eq(style:GetInset().left, client == "era" and 14 or 3)
        T.eq(style:GetChildExtentPadding().width, 0)
    end)
end

test("shared controls: Forever stat rows clear old state and respect dynamic visibility", function()
    local st = uisClient("forever", H.uiSourceDir("forever"))
    st.onUIFailure = function(path) error("client callback failed: "..path) end
    local f = Mixin(CreateFrame("Frame"), CharacterStatFrameScrollBoxIconElementMixin)
    f.Value, f.Label, f.Background, f.Icon = f:CreateFontString(nil, nil, "GameFontNormal"), f:CreateFontString(nil, nil, "GameFontNormal"), f:CreateTexture(), f:CreateTexture()
    f:Init({statIndex=1, numericValue=0, valueText="Zero", texture=123, tooltip="First"})
    T.eq(f.numericValue, 0)
    T.eq(f.Value:GetText(), "Zero")
    T.eq(f.Icon:GetTexture(), 123)
    T.ok(f.Icon:IsShown())
    f.onEnterFunc = function() error("stale") end
    local data = {statIndex=2, name="CUSTOM", id=4, hideAt=8}
    H.stub(PAPERDOLL_STATINFO, "CUSTOM", {updateFunc=function(_, _, id) return id*2 end})
    f:Init(data)
    T.eq(data.shouldRemove, true)
    T.eq(f.onEnterFunc, nil)
    T.eq(f.tooltip, nil)
    T.eq(f.Background:IsShown(), false)
    T.eq(f.Icon:IsShown(), false)
end)

for _, client in ipairs({"era","forever"}) do
    local function controls()
        local st = uisClient(client, H.uiSourceDir(client))
        st.onUIFailure = function(path) error("client callback failed: "..path) end
        return st.character.state()
    end
    test("shared actions: " .. client .. " cooldowns, trial limits and cinematic cancellation", function()
        local s = controls()
        local list = {}
        for i=1,3 do list[i] = {Clear=function(self) self.cleared = true end} end
        ClearActionButtonCooldowns(unpack(list))
        for _, cd in ipairs(list) do T.ok(cd.cleared) end
        s.player.veteranTrial = true
        s.player.restrictedAccount = {maxLevel=17}
        T.eq(GameLimitedMode_IsActive(), true)
        T.eq(GameLimitedMode_GetLevelLimit(), 17)
        s.cinematic = {playing=true, scene=true, canBeCancelled=true}
        CinematicFrame.isRealCinematic = true
        CinematicFrame_CancelCinematic()
        T.eq(InCinematic(), false)
        T.eq(IsInCinematicScene(), true)
        CinematicFrame.isRealCinematic = false
        CinematicFrame_CancelCinematic()
        T.eq(IsInCinematicScene(), false)
        local exits = 0
        H.stub(_G, "VehicleExit", function() exits = exits + 1 end)
        CinematicFrame_CancelCinematic()
        T.eq(exits, 1)
    end)
    test("shared actions: " .. client .. " leave confirmation resets rated delay and accepts winner zero", function()
        controls()
        local prompts, exits, winner, rated = 0, 0, nil, true
        H.stub(_G, "StaticPopup_Show", function(key)
            T.eq(key, "CONFIRM_LEAVE_BATTLEFIELD")
            prompts = prompts + 1
        end)
        H.stub(_G, "GetBattlefieldWinner", function() return winner end)
        H.stub(_G, "LeaveBattlefield", function() exits = exits + 1 end)
        H.stub(StaticPopupDialogs, "CONFIRM_LEAVE_BATTLEFIELD", {})
        if client == "forever" then H.stub(C_PvP, "IsInRatedMatchWithDeserterPenalty", function() return rated end) end
        ConfirmOrLeaveBattlefield()
        T.eq(StaticPopupDialogs.CONFIRM_LEAVE_BATTLEFIELD.acceptDelay, client == "forever" and 5 or nil)
        rated = false
        ConfirmOrLeaveBattlefield()
        T.eq(StaticPopupDialogs.CONFIRM_LEAVE_BATTLEFIELD.acceptDelay, nil)
        winner = 0
        ConfirmOrLeaveBattlefield()
        T.eq(prompts, 2)
        T.eq(exits, 1)
    end)
    test("shared actions: " .. client .. " flight paths expose connecting stops and hide stale legs", function()
        local s = controls()
        s.location = {mapID=1, taxiMapID=1, maps={[1]={taxiNodes={
            {name="Start", type="CURRENT", position={x=.2,y=.2}},
            {name="Stop", type="DISTANT", position={x=.4,y=.1}},
            {name="End", type="REACHABLE", cost=123, route={1,2,3}, position={x=.8,y=.7}},
            {name="Near", type="REACHABLE", cost=13, position={x=.6,y=.6}},
            {name="Locked", type="UNREACHABLE", position={x=.6,y=.2}},
        }}}}
        TaxiFrame_OnShow(TaxiFrame)
        T.eq(TaxiButton2:IsShown(), false)
        T.ok(TaxiRoute1:IsShown())
        TaxiNodeOnButtonEnter(TaxiButton3)
        T.eq(GameTooltip:GetOwner(), TaxiButton3)
        T.ok(TaxiButton2:IsShown())
        T.ok(TaxiRoute2:IsShown())
        T.eq(TaxiRoute2:GetNumPoints(), 2)
        TaxiNodeOnButtonEnter(TaxiButton4)
        T.eq(TaxiRoute2:IsShown(), false)
        T.eq(TaxiButton2:IsShown(), false)
        TaxiNodeOnButtonEnter(TaxiButton5)
        T.eq(TaxiRoute1:IsShown(), false)
        TaxiNodeOnButtonLeave(TaxiButton5)
        T.eq(GameTooltip:IsShown(), false)
        DrawLine(TaxiRoute1, TaxiRouteMap, 10, 5, 10, 5, 32, 1)
        T.eq(select(4, TaxiRoute1:GetPoint()), 10)
        T.eq(select(5, TaxiRoute1:GetPoint()), 5)
    end)
end

for _, client in ipairs({"era","forever"}) do
    local function windows()
        local st = uisClient(client, H.uiSourceDir(client), {start=1, frameStep=.125})
        st.onUIFailure = function(path) error("client callback failed: "..path) end
        return st, st.character.state()
    end
    test("window behavior: " .. client .. " keyring chooses first gap and full bag keeps cursor", function()
        local _, s = windows()
        local id = Enum.BagIndex.Keyring
        local slots = {[1]={id=123, count=1}, [3]={id=456, count=1}}
        s.bags[id] = {size=3, slots=slots}
        s.cursor = {type="item", id=77, count=1}
        PutKeyInKeyRing()
        T.eq(slots[2].id, 77)
        T.eq(s.cursor, nil)
        s.cursor = {type="item",id=88,count=1}
        local errors = 0
        H.stub(UIErrorsFrame,"AddMessage",function(_,text) errors=errors+1; T.eq(text, NO_EMPTY_KEYRING_SLOTS) end)
        PutKeyInKeyRing()
        T.eq(errors, 1)
        T.eq(s.cursor.id, 88)
        T.eq(slots[3].id, 456)
    end)
    test("window behavior: " .. client .. " synced flash phase, duplicate starts and release", function()
        local st = windows()
        local a, b = CreateFrame("Frame"), CreateFrame("Frame")
        a:Hide()
        UIFrameFlash(a, .5, .5, -1, false, .125, .125, "sync")
        UIFrameFlash(a, 9, 9, 1, true)
        T.ok(UIFrameIsFlashing(a))
        st.advance(.25)
        T.ok(a:IsShown())
        T.ok(math.abs(a:GetAlpha()-.5)<.005)
        UIFrameFlash(b, .5, .5, .25, true, .125, .125, "sync")
        st.advance(.25)
        T.eq(b:GetAlpha(), a:GetAlpha())
        T.eq(a:GetAlpha(), 1)
        T.ok(UIFrameIsFlashing(b))
        st.advance(.125)
        T.eq(UIFrameIsFlashing(b), false)
        T.ok(b:IsShown())
        st.advance(.25)
        T.ok(math.abs(a:GetAlpha()-.5)<.005)
        UIFrameFlashStop(a)
        T.eq(a:GetAlpha(), 1)
        T.eq(a:IsShown(), false)
        T.eq(a.syncId, nil)
        UIFrameFlash(b, .5, .5, -1, true, nil,nil,"sync")
        st.advance(.125)
        T.ok(math.abs(b:GetAlpha()-.25)<.005)
        UIFrameFlashStop(b)
    end)
    test("window behavior: " .. client .. " replacing a fade preserves the new timer and completion arguments", function()
        local st = windows()
        local f = CreateFrame("Frame")
        UIFrameFadeOut(f, 1)
        st.advance(.25)
        T.ok(math.abs(f:GetAlpha()-.75)<.005)
        local calls = 0
        local info = {timeToFade=.25, fadeHoldTime=.125, finishedArg1="A", finishedArg4="Z"}
        function info.finishedFunc(...)
            calls = calls+1
            T.eq(select("#",...),4)
            T.eq((...), "A")
            T.eq(select(4,...), "Z")
            T.eq(UIFrameIsFading(f), false)
        end
        UIFrameFade(f, info)
        st.advance(.125)
        T.ok(math.abs(f:GetAlpha()-.5)<.005)
        st.advance(.125)
        T.eq(calls,0)
        st.advance(.125)
        T.eq(calls,1)
        T.eq(info.finishedFunc,nil)
        UIFrameFadeIn(f, .25)
        UIFrameFadeRemoveFrame(f)
        T.eq(UIFrameIsFading(f), false)
    end)
    if client == "era" then
        test("window behavior: Era guild gates, invites and spellbook selection", function()
            windows()
            T.eq(GetDisplayedInviteType("Player-1-001"), "INVITE")
            local selected
            H.stub(_G, "ToggleFriendsFrame", function(tab) selected=tab end)
            H.stub(C_CVar, "GetCVarBool", function(name) return name=="useClassicGuildUI" end)
            H.stub(Kiosk, "IsEnabled", function() return false end)
            ToggleGuildFrame()
            T.eq(selected, FRIEND_TAB_GUILD)
            local f = SpellBookFrame
            f:Hide()
            ToggleSpellBook(BOOKTYPE_SPELL)
            T.ok(f:IsShown())
            T.eq(f.bookType, BOOKTYPE_SPELL)
            H.stub(_G, "HasPetSpells", function() return nil end)
            ToggleSpellBook(BOOKTYPE_PET)
            T.eq(f.bookType, BOOKTYPE_SPELL)
            H.stub(_G, "HasPetSpells", function() return 2, "PET" end)
            H.stub(_G, "PetHasSpellbook", function() return true end)
            ToggleSpellBook(BOOKTYPE_PET)
            T.eq(f.bookType, BOOKTYPE_PET)
            T.eq(f.currentTab, SpellBookFrameTabButton2)
            ToggleSpellBook(BOOKTYPE_PET)
            T.eq(f:IsShown(), false)
        end)
        test("window behavior: Era presence toggles broadcast, tag and offline controls", function()
            local _, s = windows()
            s.social = {featuresEnabled=true,connected=true,self={battleTag="Example#123",customMessage="Test"}}
            local frame = FriendsFrameBattlenetFrame
            FriendsFrame_CheckBattlenetStatus()
            T.eq(frame.Tag:GetText(), "Example|cff416380#123|r")
            T.eq(frame.BroadcastFrame.ScrollFrame.EditBox:GetText(), "Test")
            T.ok(frame.BroadcastButton:IsShown())
            T.eq(frame.UnavailableLabel:IsShown(), false)
            s.social.connected=false
            FriendsFrame_CheckBattlenetStatus()
            T.eq(frame.Tag:IsShown(), false)
            T.eq(frame.BroadcastButton:IsShown(), false)
            T.ok(frame.UnavailableLabel:IsShown())
            T.ok(frame.UnavailableInfoButton:IsShown())
        end)
    end
end

for _, client in ipairs({"era", "forever"}) do
    local function setup()
        local st = uisClient(client, H.uiSourceDir(client))
        st.onUIFailure = function(path) error("client callback failed: "..path) end
        return st
    end
    test("shared inputs: "..client.." mouse names and key chord order", function()
        local st = uisClient(client, H.uiSourceDir(client))
        T.eq(GetConvertedKeyOrButton("RightButton"), "BUTTON2")
        T.eq(GetConvertedKeyOrButton("Button31"), "BUTTON31")
        T.eq(GetConvertedKeyOrButton("Button32"), "Button32")
        T.ok(IsLeftMouseButton("Button1"))
        T.ok(IsMiddleMouseButton("MiddleButton"))
        T.eq(IsMouseButton("BUTTON3"), false)
        T.ok(IsKeyPressIgnoredForBinding("BUTTON1"))
        T.eq(IsKeyPressIgnoredForBinding("BUTTON3"), false)
        T.ok(IsKeyPressIgnoredForBinding("LMETA"))
        T.ok(IsKeyPressIgnoredForBinding("UNKNOWN"))
        T.eq(CreateKeyChordString("K","SHIFT","RCTRL","ALT"), "RCTRL-ALT-SHIFT-K")
        st.mods.alt, st.mods.ctrl, st.mods.shift, st.mods.meta = true, true, true, true
        T.eq(CreateKeyChordStringUsingMetaKeyState("K"), "ALT-CTRL-SHIFT-META-K")
        T.eq(CreateKeyChordStringUsingMetaKeyState("RSHIFT"), "ALT-CTRL-SHIFT-META")
    end)
    test("shared inputs: "..client.." whitespace counts and relative levels", function()
        setup()
        local clean, count = RemoveExtraSpaces("a     b    c      d")
        T.eq(clean, "a    b    c    d")
        T.eq(count, 2)
        clean, count = RemoveNewlines("a\nb\r\nc")
        T.eq(clean, "ab\rc")
        T.eq(count, 2)
        local f = CreateFrame("Frame")
        f:SetFrameLevel(5)
        LowerFrameLevel(f)
        T.eq(f:GetFrameLevel(),4)
        RaiseFrameLevel(f)
        T.eq(f:GetFrameLevel(),5)
    end)
    test("shared inputs: "..client.." cooldown clamps percentage and uses track duration", function()
        setup()
        local f = CreateFrame("Cooldown")
        T.eq(f:IsPaused(), false)
        local seconds = client == "era" and 100 or 8
        for _, case in ipairs({{-.5,0},{.25,.25},{2,1}}) do
            CooldownFrame_SetDisplayAsPercentage(f,case[1],8)
            local start, duration = f:GetCooldownTimes()
            T.eq(start, (GetTime()-seconds*case[2])*1000)
            T.eq(duration, seconds*1000)
        end
        T.eq(f:IsPaused(), true)
        f:Resume()
        T.eq(f:IsPaused(), false)
        CooldownFrame_SetDisplayAsPercentage(f,0)
        T.eq(f:IsPaused(), true)
        T.eq(f:GetCooldownDisplayDuration(),100000)
    end)
    test("shared formatting: "..client.." percentage, date, and hex components", function()
        setup()
        T.eq(FormatPercentage(.127), "12%")
        T.eq(FormatPercentageRounded(.127), "13%")
        T.eq(FormatPercentage(1.5, true), "150%")
        T.eq(FormatShortDate(4, 9, 25), "9/04/25")
        H.stub(_G, "LOCALE_enGB", true)
        T.eq(FormatShortDate(4, 9), "4/9")
        T.eq(FormatShortDate(4, 9, 1), "4/9/01")
        if client=="era" then T.eq(ExtractColorValueFromHex("ff0080",5),128/255) end
    end)
    test("shared formatting: "..client.." links preserve item options and community identifiers", function()
        setup()
        local id, data = GetItemInfoFromHyperlink("|cff00ff00|Hitem:42:0::5|h[Item]|h|r")
        T.eq(id, 42)
        T.eq(data, "42:0::5")
        T.eq(select("#",GetItemInfoFromHyperlink("item:42")), 0)
        T.eq(GetPlayerLink("A","[A]"), "|Hplayer:A|h[A]|h")
        T.eq(GetPlayerLink("A","[A]",nil,"SAY"), "|Hplayer:A:0:SAY:|h[A]|h")
        T.eq(GetPlayerCommunityLink("A","A","001",3,4,5), "|HplayerCommunity:A:001:3:4:5|hA|h")
        T.eq(GetBNPlayerCommunityLink("A","A",8,1,"002",4,5), "|HBNplayerCommunity:A:8:1:002:4:5|hA|h")
    end)
    test("shared formatting: "..client.." role icons, account fallback and battleground faction", function()
        local st = setup()
        T.same({GetTexCoordsForRoleSmall("HEALER")},{.75,1,0,1})
        T.same({GetTexCoordsForRoleSmallCircle("TANK")},{0,19/64,22/64,41/64})
        T.same({GetTexCoordsForRoleSmallCircle("DAMAGER")},{20/64,39/64,22/64,41/64})
        T.raises(function() GetTexCoordsForRoleSmall("NONE") end,
            client == "era" and st.installedFrom.GetTexCoordsForRoleSmall == "blizzard-ui" and "client callback failed: GetTexCoordsForRoleSmall" or "Unknown role")
        T.eq(BNet_GetValidatedCharacterNameWithClientEmbeddedTexture("", "Tag#12",12,16,16,10),
            "|T12:10:10:0:0:16:16:0:16:0:16|t Tag")
        H.stub(_G,"UnitFactionGroup",function() return "Alliance" end)
        H.stub(C_PvP,"IsPVPMap",function() return true end)
        H.stub(_G,"GetBattlefieldArenaFaction",function() return 0 end)
        local arena = false
        H.stub(_G,"IsActiveBattlefieldArena",function() return arena end)
        T.eq(GetPlayerFactionGroup(),"Horde")
        arena = true
        T.eq(GetPlayerFactionGroup(),"Alliance")
    end)
end

for _, client in ipairs({"era","forever"}) do
    test("managed positions: "..client.." optional bars wait for layout even when shown",function()
        local source=H.uiSourceDir(client)
        local env
        local st=uisClient(client,source,nil,function(_,e) env=e end)
        st.onUIFailure=function(path) error(path) end
        local util=client=="forever" and env and env.EditModeUtil or EditModeUtil
        for _,bar in ipairs({MultiBarBottomLeft,MultiBarBottomRight,MultiBarLeft,MultiBarRight,MultiBar5,MultiBar6,MultiBar7}) do
            T.eq(bar:IsShown(),false,bar:GetName())
            T.eq(bar:IsInitialized(),false,bar:GetName())
            T.eq(bar:IsInDefaultPosition(),false,bar:GetName())
        end
        MultiBarLeft:Show()
        MultiBarBottomLeft:Show()
        T.eq(util:GetRightActionBarWidth(),0)
        T.eq(util:GetBottomActionBarHeight(),0)
        MultiBarLeft:SetPoint("RIGHT",UIParent,"RIGHT",-7,0)
        MultiBarBottomLeft:SetPoint("BOTTOM",UIParent,"BOTTOM",0,9)
        MultiBarLeft.systemInfo={isInDefaultPosition=true}
        MultiBarBottomLeft.systemInfo={isInDefaultPosition=true}
        T.eq(util:GetRightActionBarWidth(),42)
        T.eq(util:GetBottomActionBarHeight(),44)
        MultiBarLeft.systemInfo.isInDefaultPosition=false
        MultiBarBottomLeft:Hide()
        T.eq(util:GetRightActionBarWidth(),0)
        T.eq(util:GetBottomActionBarHeight(),0)
    end)
    test("event effects: "..client.." action bar visibility waits for settings and tracks page selection", function()
        uisClient(client, H.uiSourceDir(client))
        local enabled = {}
        H.stub(Settings, "GetValue", function(k) return enabled[k] end)
        MainActionBar:Show()
        MultiBarBottomLeft:Hide()
        VIEWABLE_ACTION_BAR_PAGES[6] = 1
        MultiActionBar_Update()
        T.eq(MultiBarBottomLeft:IsShown(), false)
        T.eq(VIEWABLE_ACTION_BAR_PAGES[6], 1)
        enabled.PROXY_SHOW_ACTIONBAR_2 = true
        enabled.PROXY_SHOW_ACTIONBAR_5 = false
        enabled.PROXY_SHOW_ACTIONBAR_8 = true
        if client == "forever" then GameEvent.HandleSettingsLoaded() else MultiActionBar_Update() end
        T.eq(MultiActionBar_GetBarForPage(6), MultiBarBottomLeft)
        T.eq(MultiActionBar_GetBarForPage(4), MultiBarLeft)
        T.eq(MultiActionBar_GetBarForPage(2), nil)
        T.ok(MultiBarBottomLeft:IsShown() and MultiBar7:IsShown())
        T.eq(MultiBarLeft:IsShown(), false)
        T.eq(VIEWABLE_ACTION_BAR_PAGES[6], nil)
        MainActionBar:Hide()
        MultiActionBar_Update()
        T.eq(MultiBar7:IsShown(), false)
        T.eq(VIEWABLE_ACTION_BAR_PAGES[15], 1)
    end)
end

local function effects()
    local st = uisClient("forever", H.uiSourceDir("forever"))
    st.onUIFailure = function(path) error("callback failed: "..path) end
    return st
end
test("event effects: spell prompt keys, timeout identity, nil slots and bonus roll", function()
    effects()
    local actions = {}
    for _, key in ipairs({"StaticPopup_Show","StaticPopup_Hide","BonusRollFrame_StartBonusRoll","BonusRollFrame_CloseBonusRoll"}) do
        H.stub(_G, key, function(...) actions[#actions+1] = {key, n=select("#",...), ...} end)
    end
    local kind = Enum.ConfirmationPromptUIType
    for k, name in pairs({StaticText="PROMPT", StaticTextAlert="PROMPT_ALERT", SimpleWarning="WARNING", SimpleWarningAlert="WARNING_ALERT"}) do
        GameEvent.HandleSpellConfirmationPrompt(nil,nil,42,kind[k],"confirm",12)
        GameEvent.HandleSpellConfirmationTimeout(nil,nil,42,kind[k])
        local token = "SPELL_CONFIRMATION_"..name
        T.same(actions[#actions-1], {"StaticPopup_Show",n=4,token,"confirm",k:match("^Static") and 12 or nil,42})
        T.same(actions[#actions], {"StaticPopup_Hide",n=2,token,42})
    end
    GameEvent.HandleSpellConfirmationPrompt(nil,nil,7,kind.BonusRoll,"roll",4,5,nil,3,8,10,2)
    T.same(actions[9], {"BonusRollFrame_StartBonusRoll",n=9,7,"roll",4,5,nil,3,8,10,2})
    GameEvent.HandleSpellConfirmationTimeout(nil,nil,7,kind.BonusRoll)
    GameEvent.HandleSpellConfirmationPrompt(nil,nil,7,-1)
    T.eq(actions[10][1],"BonusRollFrame_CloseBonusRoll")
    T.eq(#actions,10)
end)
test("event effects: collection updates retain only new unlocks before journal load", function()
    effects()
    local d, writes = {}, {}
    H.stub(_G, "CollectionsJournal", nil)
    H.stub(_G, "SetCVar", function(name,value) T.eq(name,"petJournalTab"); writes[#writes+1]=value end)
    H.stub(C_TransmogCollection, "GetLatestAppearance", function() return 74 end)
    GameEvent.HandleToysUpdated(d,nil,1,false)
    T.eq(d.newToys,nil)
    GameEvent.HandleToysUpdated(d,nil,2,true)
    GameEvent.HandleToysUpdated(d,nil,3,true)
    T.same(d.newToys,{[2]=true,[3]=true})
    T.eq(d.autoPageToCollectedToyID,3)
    GameEvent.HandleTransmogCollectionUpdated(d)
    GameEvent.HandleTransmogCollectionUpdated(d)
    T.eq(d.latestAppearanceID,74)
    H.stub(_G,"CollectionsJournal",{})
    GameEvent.HandleToysUpdated(d,nil,4,true)
    T.eq(d.newToys[4],nil)
    T.same(writes,{3,3,5})
end)
test("event effects: trial, glyph and survey one-shot subscriptions", function()
    effects()
    local log, limited = {}, false
    local function add(value) log[#log+1]=value end
    local d = {UnregisterEvent=function(_,event) add(event) end}
    H.stub(_G,"GameLimitedMode_IsActive",function() return limited end)
    H.stub(ChatFrameUtil,"AddSystemMessage",add)
    H.stub(_G,"OpenPlayerSpellsToGlyphTarget",function(event,id) add(event..id) end)
    H.stub(_G,"WowSurveyStatusFrame_OnSurveyDelivered",function(event) add("show "..event) end)
    GameEvent.HandleTrialCapReached(d,"TRIAL_CAP_REACHED_LEVEL")
    T.eq(#log,0)
    limited=true
    GameEvent.HandleTrialCapReached(d,"TRIAL_CAP_REACHED_LEVEL")
    GameEvent.HandleUseGlyph(d,"USE_GLYPH",6)
    GameEvent.HandleSurveyDelivered(d,"SURVEY_DELIVERED")
    T.same(log,{CAPPED_LEVEL_TRIAL,"TRIAL_CAP_REACHED_MONEY","TRIAL_CAP_REACHED_LEVEL","USE_GLYPH","USE_GLYPH6",
        "show SURVEY_DELIVERED","SURVEY_DELIVERED"})
end)
test("event effects: auction sale waits for the item, gamepad suppresses rolls, talent notices respect returners", function()
    effects()
    local loaded, message, gamepad, returning, roll, popup
    H.stub(Item,"CreateFromItemID",function(_,id)
        T.eq(id,WOW_TOKEN_ITEM_ID)
        return {ContinueOnItemLoad=function(_,fn) loaded=fn end,GetItemName=function() return "Test Item" end}
    end)
    H.stub(ChatFrameUtil,"AddSystemMessage",function(msg) message=msg end)
    GameEvent.HandleTokenAuctionSold()
    T.eq(message,nil)
    loaded()
    T.eq(message,ERR_AUCTION_SOLD_S:format("Test Item"))
    H.stub(InputUtil,"IsGamepadUIEnabled",function() return gamepad end)
    H.stub(_G,"GroupLootContainer_AddRoll",function(id,duration) roll={id,duration} end)
    H.stub(C_PlayerInfo,"IsReturningCharacter",function() return returning end)
    H.stub(_G,"StaticPopup_Show",function(which) popup=which end)
    gamepad,returning=true,true
    GameEvent.HandleStartLootRoll(nil,nil,23,4)
    GameEvent.HandleTalentsInvoluntarilyReset(nil,nil,true)
    T.eq(roll,nil); T.eq(popup,nil)
    gamepad,returning=false,false
    GameEvent.HandleStartLootRoll(nil,nil,23,4)
    GameEvent.HandleTalentsInvoluntarilyReset(nil,nil,true)
    T.same(roll,{23,4}); T.eq(popup,"TALENTS_INVOLUNTARILY_RESET_PET")
    GameEvent.HandleTalentsInvoluntarilyReset(nil,nil,false)
    T.eq(popup,"TALENTS_INVOLUNTARILY_RESET")
end)
test("event effects: item context, tooltip, errors and scale", function()
    effects()
    local log, enchanting = {}, false
    local function add(x) log[#log+1] = x end
    H.stub(C_Spell,"TargetSpellIsEnchanting",function() return enchanting end)
    H.stub(ItemButtonUtil,"ClearPendingItemSelectionSource",function() add("clear") end)
    H.stub(ItemButtonUtil,"TriggerEvent",add)
    GameEvent.HandleUpdateSpellTargetItemContext()
    enchanting=true
    GameEvent.HandleUpdateSpellTargetItemContext()
    H.stub(GameTooltip,"SetWorldCursor",function(_,v) add(v) end)
    H.stub(GameTooltip,"SetHyperlink",function(_,v) add(v) end)
    H.stub(_G,"GameTooltip_SetDefaultAnchor",function(tip,parent) T.eq(tip,GameTooltip); T.eq(parent,UIParent); add("anchor") end)
    GameEvent.HandleWorldCursorTooltipUpdate(nil,nil,"ANCHOR_CURSOR")
    GameEvent.HandleShowHyperlinkTooltip(nil,nil,"item:42")
    T.same(log,{"clear","ItemContextChanged","ItemContextChanged","ANCHOR_CURSOR","anchor","item:42"})
    GameEvent.HandleUiScaleChanged()
    GameEvent.HandleUiErrorPopup(nil,nil,"EXAMPLE","sample message")
    T.eq(StaticPopup_FindVisible("UI_ERROR_EXAMPLE"):GetText(),"sample message")
end)
test("event effects: profession and taxi panels honor load results, traits prioritize exact trees", function()
    effects()
    local loaded, calls, shown = false, {}, {}
    H.stub(_G,"LoadAddOnWithErrorHandling",function(name) calls[#calls+1]=name; return loaded end)
    H.stub(_G,"ShowUIPanel",function(frame) shown[#shown+1] = frame end)
    for _, key in ipairs({"ProfessionsFrame","FlightMapFrame","ItemSocketingFrame","ClassTrainerFrame"}) do
        H.stub(_G,key,CreateFrame("Frame"))
    end
    GameEvent.HandleTradeSkillShow()
    T.eq(#shown,0)
    loaded=true
    GameEvent.HandleTradeSkillShow()
    GameEvent.HandleTaxiMapOpened(nil,nil,Enum.UIMapSystem.Taxi)
    GameEvent.HandleTaxiMapOpened(nil,nil,0)
    local updated
    H.stub(_G,"ItemSocketingFrame_Update",function() updated=#shown end)
    GameEvent.HandleSocketInfoUpdate()
    T.eq(updated,3)
    T.same(calls,{"Blizzard_Professions","Blizzard_Professions","Blizzard_FlightMap","Blizzard_ItemSocketingUI"})
    T.eq(shown[1],ProfessionsFrame); T.eq(shown[2],TaxiFrame)
    T.eq(shown[3],FlightMapFrame); T.eq(shown[4],ItemSocketingFrame)
    local tree
    H.stub(C_DelvesUI,"IsTraitTreeForCompanion",function() return false end)
    TraitUtil.RegisterTraitFrameCallbackByPredicate(function() return true end,function(id) tree=-id end)
    TraitUtil.RegisterTraitFrameCallbackByTreeID(2,function(id) tree=id end)
    GameEvent.HandleTraitSystemInteractionStarted(nil,nil,2)
    T.eq(tree,2)
    GameEvent.HandleTraitSystemInteractionStarted(nil,nil,3)
    T.eq(tree,-3)
end)
test("event effects: pose, journey, trainer and shipment dispatch", function()
    effects()
    local log = {}
    for _, key in ipairs({"ShowMatchCelebrationPartyPoseFrame","WarfrontsPartyPoseFrame_TryShow","OpenEncounterJournalToJourney",
        "ShowGarrisonCapacitiveDisplayFrame","ClassTrainerFrame_LoadUI"}) do
        H.stub(_G,key,function(...) log[#log+1]={key,...} end)
    end
    H.stub(_G,"ClassTrainerFrame",CreateFrame("Frame"))
    H.stub(_G,"ShowUIPanel",function(frame) T.eq(frame,ClassTrainerFrame); log[#log+1]="show" end)
    GameEvent.HandleShowPartyPoseUi(nil,nil,42,false)
    GameEvent.HandleWarfrontCompleted(nil,nil,22,1)
    GameEvent.HandleShowJourneysUi(nil,nil,9)
    GameEvent.HandleShipmentCrafterOpened()
    GameEvent.HandleTrainerShow()
    T.same(log,{{"ShowMatchCelebrationPartyPoseFrame",42,false},{"WarfrontsPartyPoseFrame_TryShow",22,1},
        {"OpenEncounterJournalToJourney",9},{"ShowGarrisonCapacitiveDisplayFrame"},{"ClassTrainerFrame_LoadUI"},"show"})
end)

for _, client in ipairs({"era","forever"}) do
    test("panel geometry: "..client.." loss of control keeps opted-in panels and close restores cursor", function()
        uisClient(client,H.uiSourceDir(client))
        H.stub(_G, "UISpecialFrames", {})
        local function open(area,ignore)
            local frame = CreateFrame("Frame","ClosingPanel"..area,UIParent)
            RegisterUIPanel(frame,{area=area,ignoreControlLost=ignore})
            frame:SetSize(100,100)
            frame:Hide()
            ShowUIPanel(frame)
            return frame
        end
        local left,center,right = open("left",true),open("center"),open("right")
        local closed = CloseWindows(true,nil,"lossOfControl")
        T.eq(closed,client=="era" and left or true)
        T.ok(left:IsShown() and center:IsShown())
        T.eq(right:IsShown(),false)
        CloseWindows(false,left)
        T.eq(center:IsShown(),false)
        T.ok(left:IsShown())
        local cursor = true
        H.stub(_G,"CanAutoSetGamePadCursorControl",function() return true end)
        H.stub(_G,"SetGamePadCursorControl",function(on) cursor=on end)
        T.ok(CloseAllWindows())
        T.eq(cursor,false)
        T.eq(GetUIPanel("left"),nil)
        local child = CreateFrame("Frame","ClosingChild",UIParent)
        H.stub(_G,"UIChildWindows",{"ClosingChild"})
        CloseChildWindows()
        T.eq(child:IsShown(),false)
    end)
    test("panel geometry: "..client.." center limit is strict and current panel displaces left", function()
        uisClient(client,H.uiSourceDir(client))
        local limit = UIParent:GetRight()-80
        local left = CreateFrame("Frame","OverflowLeft",UIParent)
        local middle = CreateFrame("Frame","OverflowCenter",UIParent)
        left:SetSize(300,200)
        middle:SetSize(limit-316,200)
        for area,f in pairs({left=left,center=middle}) do
            RegisterUIPanel(f,{area=area})
            f:Hide()
            ShowUIPanel(f)
        end
        UpdateUIPanelPositions(middle)
        T.eq(GetUIPanel("left"),nil)
        T.eq(GetUIPanel("center"),middle)
        T.ok(CanShowCenterUIPanel(middle))
        local right = CreateFrame("Frame")
        right:SetSize(300,200)
        T.ok(CanShowRightUIPanel(right))
        right:SetWidth(301)
        T.eq(CanShowRightUIPanel(right),false)
    end)
    test("panel geometry: "..client.." open panels use viewport dimensions and extra space", function()
        local st = uisClient(client,H.uiSourceDir(client))
        st.onUIFailure=function(path) error("panel callback failed: "..path) end
        T.eq(UIParent:GetWidth(), GetScreenWidth())
        T.eq(UIParent:GetHeight(), GetScreenHeight())
        T.same({UIParent:GetSize()},{GetScreenWidth(),GetScreenHeight()})
        local f = CreateFrame("Frame","LargeTestPanel",UIParent)
        f:Hide()
        f:SetSize(200,100)
        RegisterUIPanel(f,{area="left",width=2*GetScreenWidth()-30, extraWidthFunc=function() return 10 end,
            extraHeight=4, xoffset=4})
        ShowUIPanel(f)
        T.eq(GetUIPanel("left"),f)
        T.eq(GetUIPanelWidthUnscaled(f,20),2*GetScreenWidth())
        T.eq(GetUIPanelHeightUnscaled(f,8),112)
        if client=="forever" then GameEvent.HandleUiScaleChanged() else UpdateScaleForFitForOpenPanels() end
        T.eq(f:GetScale(),.5)
        T.eq(GetUIPanelHeight(f),52)
        T.eq(select(4,f:GetPoint()),40)
        T.eq(select(5,f:GetPoint()),-232)
        HideUIPanel(f)
        f:SetScale(.25)
        UpdateScaleForFitForOpenPanels()
        T.eq(f:GetScale(),.25)
    end)
    test("panel geometry: "..client.." adjacent panels update offsets and clamp while resizing", function()
        uisClient(client,H.uiSourceDir(client))
        local function panel(area,width,extra)
            local f = CreateFrame("Frame","TestPanel"..area,UIParent)
            f:Hide()
            f:SetSize(width,300)
            RegisterUIPanel(f,{area=area,extraWidth=extra})
            ShowUIPanel(f)
            return f
        end
        local left = panel("left",200,10)
        local center = panel("center",240)
        local right = panel("right",100)
        UpdateUIPanelPositions()
        T.eq(center:GetPoint(),"TOP")
        T.eq(select(4,right:GetPoint()),16+210+240+32)
        T.eq(GetMaxUIPanelsWidth(),UIParent:GetRight()-80)
        left:SetHeight(UIParent:GetTop())
        UpdateUIPanelPositions(left)
        T.eq(select(5,left:GetPoint()),-10)
        T.eq(ClampUIPanelY(left,-116,-5,200),-5)
        left:SetWidth(300)
        UpdateUIPanelPositions()
        T.eq(select(4,right:GetPoint()),16+310+240+32)
    end)
end

for _, client in ipairs({"era","forever"}) do
    test("dialog integration: "..client.." gossip records the option and resets cost on reuse",function()
        local st = uisClient(client,H.uiSourceDir(client))
        st.onUIFailure = function(key) error("dialog callback failed: "..key) end
        local args
        H.stub(C_GossipInfo,"SelectOption",function(...) args={...} end)
        if client=="era" then
            StaticPopup_Show("GOSSIP_CONFIRM","Begin?",nil,8)
        else
            GameEvent.HandleGossipConfirm(nil,nil,8,"Begin?",203)
            local d = StaticPopup_FindVisible("GOSSIP_CONFIRM")
            T.ok(d.MoneyFrame:IsShown())
            T.eq(d.MoneyFrame.staticMoney,203)
        end
        local d = StaticPopup_FindVisible("GOSSIP_CONFIRM")
        T.eq(d:GetText(),"Begin?")
        d:GetButton1():Click()
        T.same(args,{8,"",true})
        if client=="forever" then
            local nextDialog = GossipConfirmDialog_Show(9,"Again?")
            T.eq(nextDialog.MoneyFrame:IsShown(),false)
            T.eq(nextDialog.data.cost,0)
            nextDialog:GetButton2():Click()
            T.eq(args[1],8)
        end
    end)
end
test("dialog integration: Forever boot and instance locks preserve their variants",function()
    local st=uisClient("forever",H.uiSourceDir("forever"))
    st.onUIFailure=function(key) error("dialog callback failed: "..key) end
    local remaining=0
    H.stub(_G,"GetInstanceBootTimeRemaining",function() return remaining end)
    H.stub(_G,"GetInstanceLockTimeRemaining",function() return remaining,false,3,1 end)
    H.stub(_G,"GetInstanceInfo",function() return "Hall","party",1,"Normal" end)
    GameEvent.HandleInstanceBootStart()
    T.eq(StaticPopup_Visible("INSTANCE_BOOT"),nil)
    remaining=20
    local inGarrison=false
    H.stub(C_Garrison,"IsOnGarrisonMap",function() return inGarrison end)
    GameEvent.HandleInstanceBootStart()
    T.ok(StaticPopup_Visible("INSTANCE_BOOT"))
    GameEvent.HandleInstanceBootStop()
    T.eq(StaticPopup_Visible("INSTANCE_BOOT"),nil)
    inGarrison=true
    GameEvent.HandleInstanceBootStart()
    T.ok(StaticPopup_Visible("GARRISON_BOOT"))
    GameEvent.HandleInstanceBootStop()
    T.eq(StaticPopup_Visible("GARRISON_BOOT"),nil)
    GameEvent.HandleInstanceLockWarning()
    T.eq(StaticPopup_FindVisible("INSTANCE_LOCK").data.enforceTime,false)
    GameEvent.HandleInstanceLockStop()
    GameEvent.HandleInstanceLockStart()
    local lock=StaticPopup_FindVisible("INSTANCE_LOCK")
    T.eq(lock.data.enforceTime,true)
    T.eq(lock.lockTimeleft,20)
    StaticPopup_OnUpdate(lock,1)
    T.eq(lock.lockTimeleft,19)
    StaticPopup_OnUpdate(lock,20)
    T.eq(StaticPopup_Visible("INSTANCE_LOCK"),nil)
end)
test("dialog integration: Forever filtered bags count only newly opened matches",function()
    local st=uisClient("forever",H.uiSourceDir("forever"))
    st.onUIFailure=function(key) error("bag callback failed: "..key) end
    local s=st.character.state()
    s.bags[1]={size=8,slots={}}
    local owner=CreateFrame("Frame","BagOwnerFixture")
    local results=ItemButtonUtil.ItemContextMatchResult
    H.stub(ItemButtonUtil,"GetItemContextMatchResultForContainer",function(id)
        return id==1 and results.Match or results.Mismatch
    end)
    T.eq(OpenAllBagsMatchingContext(owner),1)
    T.eq(FRAME_THAT_OPENED_BAGS,owner:GetName())
    T.ok(IsBagOpen(1))
    T.eq(IsBagOpen(0),false)
    T.eq(OpenAllBagsMatchingContext(owner),0)
    CloseAllBags(owner)
    T.eq(IsBagOpen(1),false)
    CharacterFrame:Hide()
    local match = false
    H.stub(ItemButtonUtil,"GetItemContextMatchResultForPaperDollFrame",function()
        return match and results.Match or results.Mismatch
    end)
    ShowCharacterFrameIfMatchesContext()
    T.eq(CharacterFrame:IsShown(),false)
    match=true
    ShowCharacterFrameIfMatchesContext()
    T.ok(CharacterFrame:IsShown())
    ShowCharacterFrameIfMatchesContext()
    T.ok(CharacterFrame:IsShown())
end)
test("dialog integration: Forever pending enchant highlights matching inventory slots",function()
    local J = W.J
    T.eq(ok(9,function(ctx)
        ctx.character({spellbook={tabs={{spells={{id=777710,name="Spark",tradeEnchant=true}}}}},
            bags={[1]={size=4,slots={[2]={id=2589,matchesTargetEnchantingSpell=true}}}},
            equipment={[1]={id=2592,matchesTargetEnchantingSpell=true}}})
        local u,r=ItemButtonUtil,ItemButtonUtil.ItemContextMatchResult
        C_SpellBook.CastSpellBookItem(1,0,true)
        local context=u.GetItemContext()
        local owner=CreateFrame("Frame","TestFilteredOwner")
        u.OpenAndFilterBags(owner)
        local result=J(context==u.ItemContextEnum.Enchanting,IsBagOpen(1),owner.closeBagsOnHide,
            u.GetItemContextMatchResultForPaperDollFrame()==r.Match)
        u.CloseFilteredBags(owner)
        SpellStopTargeting()
        return J(result,IsBagOpen(1),u.HasItemContext())
    end,FOREVER),"returned [true|true|true|true|false|false]")
end)


for _,client in ipairs({"era","forever"}) do
    local source = H.uiSourceDir(client)
    if source then
        test("model controls: "..client.." only direct button loads reproduce the stock missing method", function()
            local load, scope = loadfile, setfenv
            local st = uisClient(client, source)
            local stock = { CreateFromMixins = CreateFromMixins }
            scope(assert(load(source.."/Interface/AddOns/Blizzard_SharedXML/ModelSceneControlFrame.lua")), stock)()
            T.eq(stock.ModelSceneControlButtonMixin.OnLoad, nil)
            local f = CreateFrame("Frame", nil, UIParent, "ModelSceneControlFrameTemplate")
            for _, pair in ipairs({{"ModelSceneResetButtonMixin", f.resetButton},
                                   {"ModelScenelRotateButtonMixin", f.rotateLeftButton}}) do
                local name, button = unpack(pair)
                T.eq(button:GetScript("OnLoad"), nil)
                T.eq(st.installedFrom[name..".OnLoad"], "blizzard-ui")
                local ok, message = pcall(stock[name].OnLoad, button)
                T.eq(ok, false)
                T.ok(message:find("attempt to call field 'OnLoad' (a nil value)", 1, true))
                T.eq(button.OnLoad, _G[name].OnLoad)
                local success, actual = pcall(button.OnLoad, button)
                T.eq(success, false)
                T.eq(actual, message)
            end
            T.eq(f.rotateLeftButton.rotateDirection, "left")
            T.eq(f.resetButton.Icon:GetAtlas(), "common-icon-undo")
        end)
    end
    test("model controls: "..client.." runtime reports recorded-only actions without payloads",function()
        local st=uisClient(client,H.uiSourceDir(client))
        local m=CreateFrame("PlayerModel")
        local stop=H.recordEmptyCalls(st,{"@tests/test_level9_uisource.lua"})
        m:MakeCurrentCameraCustom()
        m:RefreshCamera()
        Model_OnEvent(m,"UI_SCALE_CHANGED")
        m:AdvanceTime()
        m:TransformCameraSpaceToModelSpace({x=1,y=2,z=3})
        local seen={}
        for _,e in ipairs(stop()) do
            if e.name:find("^widgetMethods%.") then
                T.ok(e.defaulted)
                T.eq(e.args,nil)
                seen[e.name]=e.count
            end
        end
        T.same(seen,{["widgetMethods.RefreshCamera"]=2,["widgetMethods.AdvanceTime"]=1,
            ["widgetMethods.TransformCameraSpaceToModelSpace"]=1})
        local ignored=H.recordEmptyCalls(st,{"@another-addon/"})
        m:RefreshCamera()
        Model_OnEvent(m,"UI_SCALE_CHANGED")
        T.eq(#ignored(),0)
    end)
    test("model controls: "..client.." projects scene points using the current camera",function()
        local st=uisClient(client,H.uiSourceDir(client))
        local scene=CreateFrame("ModelScene",nil,UIParent,"ModelSceneMixinTemplate")
        scene:SetSize(200,100)
        scene:SetScale(2)
        scene:SetCameraPosition(3,4,5)
        scene:SetCameraFieldOfView(math.pi/2)
        scene:SetCameraNearClip(1)
        scene:SetCameraFarClip(10)
        local x,y,depth=scene:Transform3DPointTo2D(5,3,6)
        T.ok(math.abs(x-250)<1e-9)
        T.ok(math.abs(y-150)<1e-9)
        T.ok(math.abs(depth-5/9)<1e-9)
        T.eq(select("#",scene:Project3DPointTo2D(3,4,5)),0)
        T.eq(select("#",scene:Project3DPointTo2D(14,4,5)),0)
        scene:SetCameraOrientationByYawPitchRoll(math.pi/2,0,0)
        x,y=scene:Project3DPointTo2D(3,6,5)
        T.ok(math.abs(x-200)<1e-9)
        T.ok(math.abs(y-100)<1e-9)
        scene:SetViewInsets(20,0,10,0)
        scene:SetViewTranslation(4,2)
        x,y=scene:Project3DPointTo2D(3,6,5)
        T.ok(math.abs(x-228)<1e-9)
        T.ok(math.abs(y-94)<1e-9)
        T.eq(H.memberClass(st.frames,"Project3DPointTo2D"),"modeled")
    end)
    test("model controls: "..client.." refreshes the current unit outfit when ready",function()
        local st=uisClient(client,H.uiSourceDir(client))
        local model=CreateFrame("DressUpModel")
        local function equipment(appearance,ready)
            st.character.set({player={modelReady=ready},equipment={
                [1]={id=1,transmog={base={appearanceID=appearance}}}
            }})
        end
        equipment(10,true)
        T.eq(model:SetUnit("player"),true)
        T.eq(model:GetItemTransmogInfo(1).appearanceID,10)
        equipment(20,false)
        model:RefreshUnit()
        T.eq(model:GetItemTransmogInfo(1).appearanceID,10)
        equipment(20,true)
        model:RefreshUnit()
        T.eq(model:GetItemTransmogInfo(1).appearanceID,20)
        model:ClearModel()
        model:RefreshUnit()
        T.eq(model:GetItemTransmogInfo(1),nil)
        T.eq(H.memberClass(st.frames,"RefreshUnit"),"modeled")
    end)
    test("model controls: "..client.." keeps frozen animation and active kit per model",function()
        local st=uisClient(client,H.uiSourceDir(client))
        local m, other=CreateFrame("PlayerModel"), CreateFrame("PlayerModel")
        local state=H.state9.modelAnimationState
        m:FreezeAnimation(47,2,-1)
        T.eq(H.memberClass(st.frames,"FreezeAnimation"),"modeled")
        T.same(state(m),{n=3,47,2,-1})
        m:PlayAnimKit(125,true)
        local anim, kit=state(m)
        T.same(anim,{n=3,47,2,-1})
        T.same(kit,{125,true})
        m:PlayAnimKit(126)
        T.same(select(2,state(m)),{126,false})
        T.eq(select(2,state(other)),nil)
        other:PlayAnimKit(127,true)
        m:StopAnimKit()
        T.eq(select(2,state(m)),nil)
        T.same(select(2,state(other)),{127,true})
        m:SetAnimation(0,0)
        T.same(state(m),{n=2,0,0})
    end)
    test("model controls: "..client.." zoom limits and both rotation directions",function()
        local st=uisClient(client,H.uiSourceDir(client))
        st.onUIFailure=function(path) error(path) end
        local m=CreateFrame("PlayerModel")
        Model_OnLoad(m,.6,.1,0)
        T.eq(m:IsEventRegistered("UI_SCALE_CHANGED"),true)
        T.eq(m:IsEventRegistered("DISPLAY_SIZE_CHANGED"),true)
        Model_OnMouseWheel(m,1)
        T.eq(m.zoomLevel,.25)
        Model_OnMouseWheel(m,10)
        T.eq(m.calls.SetPortraitZoom[1],.6)
        Model_OnMouseWheel(m,-10)
        T.eq(m.zoomLevel,.1)
        Model_OnMouseDown(m,"LeftButton")
        Model_OnMouseUp(m,"RightButton")
        T.ok(m.mouseDown)
        Model_OnMouseUp(m)
        T.eq(m.mouseDown,false)
        local b=CreateFrame("Button")
        b:SetButtonState("PUSHED")
        Model_UpdateRotation(m,b,nil,.5,1)
        T.ok(math.abs(m.rotation-math.pi)<1e-10)
        Model_UpdateRotation(m,b,b,.75,1)
        T.ok(math.abs(m.rotation-math.pi/2)<1e-10)
        Model_OnEvent(m,"DISPLAY_SIZE_CHANGED")
        T.eq(m.calls.RefreshCamera.n,0)
        T.eq(H.memberClass(st.frames,"RefreshCamera"),"modeled")
    end)
    test("model controls: "..client.." refreshes the selected camera snapshot",function()
        local st=uisClient(client,H.uiSourceDir(client))
        st.character.set({screen={models={displays={[77]={cameras={
            [2]={position={3,4,5}, target={-1,1,1}},
            [3]={position={8,7,6}, target={0,0,2}},
        }}}}}})
        local m=CreateFrame("PlayerModel")
        m:SetDisplayInfo(77)
        m:SetCamera(2)
        Model_OnEvent(m,"DISPLAY_SIZE_CHANGED")
        T.same({m:GetCameraPosition()},{3,4,5})
        T.same({m:GetCameraTarget()},{-1,1,1})
        m:SetCamera(3)
        m:MakeCurrentCameraCustom()
        m:RefreshCamera()
        T.ok(m:HasCustomCamera())
        T.same({m:GetCameraPosition()},{8,7,6})
        T.same({m:GetCameraTarget()},{0,0,2})
    end)
    test("model controls: "..client.." transforms camera points with a supplied matrix",function()
        local st=uisClient(client,H.uiSourceDir(client))
        st.character.set({screen={models={files={[29]={cameraToModel={
            {0,-1,0,1},{1,0,0,2},{0,0,2,3},
        }}}}}})
        local m=CreateFrame("PlayerModel")
        m:SetModel(29)
        local v=m:TransformCameraSpaceToModelSpace({x=2,y=4,z=1})
        T.same({v:GetXYZ()},{-3,4,5})
        st.capi.get().modelInfo.uiCameras={[12]={posX=1,posY=2,posZ=3,lookAtX=0,lookAtY=0,lookAtZ=0,animID=-1}}
        Model_ApplyUICamera(m,12)
        T.same({m:GetCameraPosition()},{1,6,3})
        T.same({m:GetCameraTarget()},{1,2,3})
        m:SetModel(30)
        T.same({m:TransformCameraSpaceToModelSpace(v):GetXYZ()},{0,0,0})
    end)
    test("model controls: "..client.." UI camera preserves transform inputs and animation sentinels",function()
        local st=uisClient(client,H.uiSourceDir(client))
        st.onUIFailure=function(path) error(path) end
        local s=st.capi.get()
        s.modelInfo.uiCameras={[12]={posX=1,posY=2,posZ=3,lookAtX=.25,lookAtY=.5,lookAtZ=.75,
            animID=4,animVariation=2,animFrame=8,useModelCenter=true}}
        local m=CreateFrame("PlayerModel")
        function m:TransformCameraSpaceToModelSpace(v)
            return CreateVector3D(v.x+1,v.y+2,v.z+3)
        end
        Model_ApplyUICamera(m,12)
        T.ok(m:HasCustomCamera())
        T.same({m:GetPosition()},{1,2,3})
        T.same({m:GetFacing(),m:GetPitch(),m:GetRoll()},{.25,.5,.75})
        T.ok(m:IsUsingModelCenterToTransform())
        T.same({m:GetCameraPosition()},{5,2,3})
        T.same({m:GetCameraTarget()},{1,2,3})
        T.same({unpack(m.calls.FreezeAnimation)},{4,2,8})
        s.modelInfo.uiCameras[12].animFrame=-1
        Model_ApplyUICamera(m,12)
        T.same({unpack(m.calls.SetAnimation)},{0,0})
        local fallback
        st.onDefault=function(key) fallback=key end
        GetUICameraInfo(999)
        T.eq(fallback,"GetUICameraInfo")
        local other=CreateFrame("PlayerModel")
        Model_ApplyUICamera(other,12)
        T.same({other:GetCameraTarget()},{0,0,0})
        T.eq(H.memberClass(st.frames,"TransformCameraSpaceToModelSpace"),"modeled")
    end)
end
test("model controls: Era pan bounds and reset are independent of rotation",function()
    local st=uisClient("era",H.uiSourceDir("era"))
    st.onUIFailure=function(path) error(path) end
    local m=CreateFrame("PlayerModel")
    Model_OnLoad(m)
    local x,y=20,40
    H.stub(_G,"GetCursorPosition",function() return x,y end)
    local b=CreateFrame("Button",nil,m)
    b.bg,b.icon=b:CreateTexture(),b:CreateTexture()
    ModelControlButton_OnMouseDown(b)
    T.eq(m.buttonDown,b)
    ModelControlButton_OnMouseUp(b)
    T.eq(m.buttonDown,nil)
    Model_SetDefaultRotation(m,1)
    Model_RotateLeft(m,.25)
    T.eq(m.rotation,1.25)
    Model_RotateRight(m,.25)
    Model_StartPanning(m,true)
    T.eq(ModelPanningFrame.model,m)
    T.ok(ModelPanningFrame:IsShown())
    x,y=10000,-10000
    Model_OnUpdate(m,.1)
    local scale=UIParent:GetEffectiveScale()*m:GetModelScale()
    T.same({m:GetPosition()},{0,.4*scale,-.3*scale})
    Model_StopPanning(m)
    T.eq(ModelPanningFrame:IsShown(),false)
    Model_OnMouseDown(m)
    x=x+50
    Model_OnUpdate(m,.1)
    T.eq(m.rotation,1.5)
    Model_OnHide(m)
    T.eq(m.mouseDown,false)
    Model_Reset(m)
    T.eq(m.rotation,1)
    T.same({m:GetPosition()},{0,0,0})
end)

for _,client in ipairs({"era","forever"}) do
    test("table utilities: "..client.." keys, values, transformations and predicates",function()
        local st=uisClient(client,H.uiSourceDir(client))
        st.onUIFailure=function(path) error(path) end
        local src={a=9,b=2,c=5}
        T.same(GetKeysArraySortedByValue(src),{"b","c","a"})
        local values=GetValuesArray(src)
        table.sort(values)
        T.same(values,{2,5,9})
        T.ok(st.installedFrom.GetKeysArray~="fake_defaults.lua")
        if client=="forever" then
            T.eq(GetKeysArray,table.keys)
            T.eq(GetValuesArray,table.values)
        end
        local u=TableUtil
        T.eq(u.SafeCountTable(nil),0)
        T.eq(u.SafeCountTable(src),3)
        T.eq(u.SafeCountIndexTable({1,2,x=3}),2)
        T.eq(u.ContainsAllKeys({a=false},{a=1}),true)
        T.eq(u.ContainsAllKeys({a=false},{a=1,b=2}),false)
        T.ok(u.CompareValuesAsKeys({"AZ","az"},{"Az"},string.lower))
        T.same(CopyTransformedValuesAsKeys({"AZ","az"},string.lower),{az="az"})
        T.same(u.CopyUnique({1,1,3,1},true),{1,3})
        T.same(u.CopyUniqueByPredicate({"x","X","Y"},true,string.lower),{"x","Y"})
        T.same(u.CopyUnique({x=2,y=3},false),{x=2,y=3})
        local sum=0
        u.Execute(src,function(v) sum=sum+v end)
        T.eq(sum,16)
        local count=0
        T.eq(u.ExecuteUntil(src,function() count=count+1 return "stop" end),"stop")
        T.eq(count,1)
        T.same(u.Transform({4},function(v) return v*2 end),{8})
        local rows={{v=3},{v=1}}
        local function value(r) return r.v end
        T.eq(u.FindMin(rows,value),rows[2])
        T.eq(u.FindMax(rows,value),rows[1])
        T.eq(u.FindMax({},value),nil)
        T.same(u.GetTableValueListFromEnumeration("v",ipairs(rows)),{3,1})
        T.eq(u.GetHighestNumericalValueInTable({"9",-2,-4}),-2)
    end)
    test("table utilities: "..client.." stable queue ties, replacement, removal and early exit",function()
        local st=uisClient(client,H.uiSourceDir(client))
        st.onUIFailure=function(path) error(path) end
        local function less(a,b) return a<b end
        local q=TableUtil.CreatePriorityTable(less,true)
        q.a,q.b=8,4
        q.c=4
        q.a=2
        T.eq(q:Size(),3)
        T.eq(q:GetBottom(),4)
        T.eq(q:Pop(),2)
        T.eq(q.a,nil)
        local order={}
        q:Iterate(function(k,v,extra)
            T.eq(extra,client=="forever" and "marker" or nil)
            order[#order+1]=k..v
            return true
        end,"marker")
        T.same(order,{"b4"})
        q.b=nil
        T.eq(q.c,4)
        q:Clear()
        if client=="era" then T.eq(q:GetTop(),false) else T.eq(q:GetTop(),nil) end
        T.eq(q:Pop(),nil)
        q=TableUtil.CreatePriorityTable(less,false)
        q:Insert(9)
        q:Insert(3)
        T.eq(q[1],3)
        q:Remove(1)
        T.eq(q:GetTop(),9)
        T.raises(function() q[1]=8 end,"Use Insert")
    end)
end

for _,client in ipairs({"era","forever"}) do
    local function boot()
        local st=uisClient(client,H.uiSourceDir(client),{start=2,frameStep=.1})
        st.onUIFailure=function(key) error("unexpected UI failure in "..key) end
        return st
    end
    test("shared panel gaps: "..client.." validate without moving, then constrain each axis",function()
        boot()
        MainActionBar:SetHeight(40)
        local f=CreateFrame("Frame",nil,UIParent)
        f:SetSize(100,60)
        local function check(x,y,px,py)
            f:ClearAllPoints()
            f:SetPoint("BOTTOMLEFT",UIParent,"BOTTOMLEFT",x,y)
            T.eq(ValidateFramePosition(f,nil,true),1)
            T.eq(f:GetLeft(),x)
            T.eq(f:GetBottom(),y)
            ValidateFramePosition(f)
            local a,_,b,s,t=f:GetPoint()
            T.same({a,b,s,t},{"TOPLEFT","TOPLEFT",px,py})
        end
        local w,h=GetScreenWidth(),GetScreenHeight()
        check(-1,h-20,0,0)
        check(w-80,70,w-100,130-h)
        check(30,54,30,100-h)
        f:ClearAllPoints()
        f:SetPoint("BOTTOMLEFT",UIParent,"BOTTOMLEFT",22,40)
        T.eq(ValidateFramePosition(f,0,true),nil)
        T.eq(ValidateFramePosition(nil),nil)
    end)
    test("shared panel gaps: "..client.." parent can veto a close request",function()
        boot()
        local f=CreateFrame("Frame",nil,UIParent)
        local b=CreateFrame("Button",nil,f)
        local got
        f.onCloseCallback=function(button) got=button return false end
        UIPanelCloseButton_OnClick(b)
        T.eq(got,b)
        T.ok(f:IsShown())
        f.onCloseCallback=function() return true end
        UIPanelCloseButton_OnClick(b)
        T.eq(f:IsShown(),false)
    end)
    test("shared panel gaps: "..client.." military time, noon and local clock selection",function()
        boot()
        SetCVar("timeMgrUseMilitaryTime",0)
        T.eq(GameTime_GetFormattedTime(0,3,true),"12:03 AM")
        T.eq(GameTime_GetFormattedTime(12,7,true),"12:07 PM")
        T.eq(GameTime_GetFormattedTime(21,2,false),"9:02")
        local am,pm=true,false
        if client=="era" then am,pm=GAMETIME_AM,GAMETIME_PM end
        T.same({GameTime_ComputeStandardTime(0)},{12,am})
        T.same({GameTime_ComputeStandardTime(12)},{12,am})
        T.same({GameTime_ComputeStandardTime(13)},{1,pm})
        T.eq(GameTime_ComputeMilitaryTime(12,true),0)
        T.eq(GameTime_ComputeMilitaryTime(4,false),16)
        T.eq(GameTime_ComputeMinutes(12,4,false,true),4)
        T.eq(GameTime_ComputeMinutes(12,4,false,false),724)
        T.eq(GameTime_ComputeMinutes(23,4,true,true),1384)
        SetCVar("timeMgrUseMilitaryTime",1)
        T.eq(GameTime_GetFormattedTime(4,7,true),"04:07")
        SetCVar("timeMgrUseLocalTime",0)
        T.same({GameTime_GetTime(true)},{GameTime_GetGameTime(true)})
        SetCVar("timeMgrUseLocalTime",1)
        T.same({GameTime_GetTime(true)},{GameTime_GetLocalTime(true)})
    end)
    test("shared panel gaps: "..client.." CVar tables isolate decoded values and reset to defaults",function()
        local st=boot()
        local key="ctTestPreferences"
        RegisterCVar(key,"")
        SetCVarTable(key,{x={v=3},enabled=false})
        local data=GetCVarTable(key)
        T.same(data,{x={v=3},enabled=false})
        data.x.v=8
        SetCVarTableValue(key,"count",2)
        T.eq(GetCVarTableValue(key,"x").v,3)
        T.eq(GetCVarTableValue(key,"count"),2)
        T.eq(GetCVarTableValue(key,"enabled","fallback"),"fallback")
        SetCVarToDefault(key)
        T.eq(GetCVar(key),"")
        SetCVar(key,"changed")
        local chosen
        st.onChosen=function(name) chosen=name end
        SetCVar(key,nil)
        T.eq(GetCVar(key),"")
        T.eq(chosen,"SetCVar")
    end)
    test("shared panel gaps: "..client.." linked sound settings, mute guard and status fade",function()
        local st=boot()
        local status=ActionStatus
        local text=client=="era" and ActionStatusText or status.Text
        SetCVar("Sound_EnableAllSound",0)
        SetCVar("Sound_EnableSFX",1)
        Sound_ToggleSound()
        T.eq(GetCVar("Sound_EnableSFX"),"1")
        T.eq(text:GetText(),SOUND_DISABLED)
        T.ok(status:IsShown())
        SetCVar("Sound_EnableAllSound",1)
        Sound_ToggleSound()
        for _,suffix in ipairs({"SFX","Ambience","Dialog"}) do T.eq(GetCVar("Sound_Enable"..suffix),"0") end
        Sound_ToggleSound()
        for _,suffix in ipairs({"SFX","Ambience","Dialog"}) do T.eq(GetCVar("Sound_Enable"..suffix),"1") end
        T.eq(text:GetText(),SOUND_EFFECTS_ENABLED)
        if client=="forever" then
            Sound_ToggleAmbience()
            T.eq(GetCVar("Sound_EnableAmbience"),"0")
            T.eq(GetCVar("Sound_EnableSFX"),"1")
        end
        SetCVar("Sound_EnableMusic",1)
        Sound_ToggleMusic()
        T.eq(text:GetText(),MUSIC_DISABLED)
        SetCVar("Sound_MasterVolume",.95)
        Sound_MasterVolumeUp()
        T.eq(tonumber(GetCVar("Sound_MasterVolume")),1)
        SetCVar("Sound_MasterVolume",.04)
        Sound_MasterVolumeDown()
        T.eq(tonumber(GetCVar("Sound_MasterVolume")),0)
        st.advance(1)
        T.ok(math.abs(status:GetAlpha()-.5)<=1/255)
        st.advance(1.1)
        T.eq(status:IsShown(),false)
        if client=="era" then
            SetCVar("showNewbieTips",0)
            ActionStatus_DisplayMessage("suppressed")
            T.eq(status:IsShown(),false)
        end
        status:GetScript("OnEvent")(status,"SCREENSHOT_FAILED")
        T.eq(text:GetText(),SCREENSHOT_FAILURE)
        T.eq(status:GetAlpha(),1)
        status:GetScript("OnEvent")(status,"SCREENSHOT_STARTED")
        T.eq(status:IsShown(),false)
    end)
    test("shared panel gaps: "..client.." alternate status parent, reverse iteration and GM guard",function()
        boot()
        local f=CreateFrame("Frame")
        Mixin(f,ActionStatusMixin)
        local parent=CreateFrame("Frame")
        f:SetAlternateParentFrame(parent)
        T.eq(f:GetParent(),parent)
        T.eq(f:GetFrameStrata(),"TOOLTIP")
        f:ClearAlternateParentFrame()
        T.eq(f:GetParent(),GetAppropriateTopLevelParent())
        T.eq(TableHasAnyEntries({}),false)
        T.eq(TableHasAnyEntries({a=false}),true)
        local iter,t=ipairs_reverse({[1]="a",[3]="c"})
        T.eq(iter(t,3),nil)
        T.same({iter(t,4)},{3,"c"})
        H.stub(_G,"IsGMClient",function() return true end)
        T.raises(function() GMError("test failure") end,"test failure")
    end)
end
test("shared panel gaps: Era lock priority retains desired visibility on release",function()
    local st=uisClient("era",H.uiSourceDir("era"))
    st.onUIFailure=function(key) error(key) end
    local f=CreateFrame("Frame","CTLockSubject")
    local high,low=unpack(FRAMELOCK_STATE_PRIORITIES)
    H.stub(FRAMELOCK_STATES,high,{CTLockSubject="hidden"})
    H.stub(FRAMELOCK_STATES,low,{CTLockSubject="shown"})
    local layouts=0
    H.stub(_G,"UIParent_ManageFramePositions",function() layouts=layouts+1 end)
    f:Hide()
    AddFrameLock(low)
    T.ok(f:IsShown())
    T.eq(IsFrameSmartShown(f),false)
    SetFrameLock(high,true)
    T.eq(f:IsShown(),false)
    f:Show()
    T.ok(IsFrameSmartShown(f))
    T.eq(f:IsShown(),false)
    RemoveFrameLock(high)
    T.ok(f:IsShown())
    f:Hide()
    T.ok(f:IsShown())
    RemoveFrameLock(low)
    T.eq(IsFrameLockActive(low),false)
    T.eq(f:IsShown(),false)
    T.eq(layouts,4)
end)

for _,client in ipairs({"era","forever"}) do
    local function boot()
        local st=uisClient(client,H.uiSourceDir(client))
        st.onUIFailure=function(path) error(path) end
        return st
    end
    test("shared mixin gaps: "..client.." bit masks and independent dirty state",function()
        boot()
        local a=FlagsUtil.MakeFlags("A","B","C")
        T.same(a,{A=1,B=2,C=4})
        local all=Flags_CreateMaskFromTable(a)
        T.eq(all,7)
        T.eq(Flags_CreateMask(),0)
        T.eq(Flags_CreateMask(a.A,a.C),5)
        T.eq(FlagsUtil.IsAnythingSet(0),false)
        T.eq(FlagsUtil.Combine(all,5,false),2)
        T.eq(FlagsUtil.Combine(2,5,true),7)
        local f=CreateFlags(a.A)
        f:AddNamedFlagsFromTable(a)
        f:AddNamedMask("AC",5)
        T.ok(f:AreAnySet(f.AC))
        T.eq(f:IsSet(f.AC),false)
        f:SetOrClear(f.C,true)
        T.ok(f:IsSet(f.AC))
        f:SetOrClear(f.A,false)
        T.eq(f:GetFlags(),4)
        f:ClearAll()
        T.ok(f:AreNoneSet())
        T.eq(f:IsAnySet(),false)
        local d=CreateFromMixins(DirtyFlagsMixin)
        d:OnLoad()
        d:MarkDirty()
        T.ok(d:IsDirty())
        T.eq(d:IsDirty(a.B),false)
        d:MarkDirty(a.B)
        T.ok(d:IsDirty(a.B))
        d:MarkClean()
        T.eq(d:IsDirty(),false)
        T.ok(d:AreNoneSet())
    end)
    test("shared mixin gaps: "..client.." enum snapshots, layout type and transmog fields",function()
        boot()
        local e=EnumUtil.MakeEnum("One","Two")
        T.ok(EnumUtil.IsValid(e,2))
        T.eq(EnumUtil.IsValid(e,0),false)
        local lookup=EnumUtil.GenerateNameTranslation(e)
        e.Two=3
        T.eq(lookup(2),"Two")
        T.eq(lookup(3),UNKNOWN.."3")
        local t=SettingsLayoutMixin.LayoutType
        local layout=CreateAndInitFromMixin(SettingsLayoutMixin,t.Vertical)
        T.ok(layout:IsVerticalLayout())
        layout:Init(t.Canvas)
        T.eq(layout:GetLayoutType(),t.Canvas)
        T.eq(layout:IsVerticalLayout(),false)
        local v=ItemUtil.CreateItemTransmogInfo(2,3,4)
        local copy=ItemUtil.CreateItemTransmogInfo(2,3,4)
        T.ok(v:IsEqual(copy))
        T.eq(v:IsEqual(nil),false)
        v:ConfigureSecondaryForMainHand(true)
        T.ok(v:IsMainHandPairedWeapon())
        T.eq(v:IsEqual(copy),false)
        v:ConfigureSecondaryForMainHand(false)
        T.ok(v:IsMainHandIndividualWeapon())
        v:Clear()
        T.ok(v:IsEqual(ItemUtil.CreateItemTransmogInfo(Constants.Transmog.NoTransmogID)))
    end)
    test("shared mixin gaps: "..client.." scan occupied slots only and stop before equipment",function()
        local st=boot()
        st.character.set({bags={[0]={size=8,slots={[2]={id=2589},[5]={id=2592}}}},equipment={[1]={id=2592}}})
        local u=ItemUtil
        if client=="era" then
            T.eq(pcall(u.IteratePlayerInventory,function() end),false)
            H.stub(_G,"NUM_TOTAL_BAG_FRAMES",NUM_BAG_FRAMES)
        end
        local seen={}
        u.IteratePlayerInventoryAndEquipment(function(loc)
            seen[#seen+1]=C_Item.GetItemID(loc)
            return #seen==2
        end)
        T.same(seen,{2589,2592})
        T.same(u.FilterOwnedItems({999991,2592,2589,2592}),{2592,2589,2592})
        local slots={}
        u.IteratePlayerInventoryAndEquipment(function(loc) slots[#slots+1]=loc:IsBagAndSlot() end)
        T.same(slots,{true,true,false})
        H.stub(ItemButtonUtil,"GetItemContextMatchResultForItem",function(loc)
            if loc:IsEquipmentSlot() then return ItemButtonUtil.ItemContextMatchResult.Match end
        end)
        T.ok(u.DoesAnyItemSlotMatchItemContext())
        local loc=ItemLocation:CreateFromBagAndSlot(0,2)
        local guid=C_Item.GetItemGUID(loc)
        T.eq(u.TransformItemIDsToItems({2589,2592})[2]:GetItemID(),2592)
        T.eq(u.TransformItemLocationsToItems({loc})[1]:GetItemID(),2589)
        T.eq(u.TransformItemLocationItemsToGUIDItems({loc})[1]:GetItemID(),2589)
        if client=="era" then T.eq(pcall(u.TransformItemGUIDsToItems,{guid}),false)
        else T.eq(u.TransformItemGUIDsToItems({guid})[1]:GetItemID(),2589) end
        u.PickupBagItem(loc)
        T.eq(GetCursorInfo(),"item")
    end)
    test("shared mixin gaps: "..client.." currency quantity, container replacement and missing APIs",function()
        local st=boot()
        st.character.set({currencies={list={{name="Token",id=99,count=15,icon=7,quality=2,
            containers={[5]={name="Bag",icon=4,displayAmount=1,quality=3}}}}}})
        local c=C_CurrencyInfo
        local link=(c.GetCurrencyLink or GetCurrencyLink)(99,5)
        if client=="era" then
            T.eq(c.GetCurrencyIDFromLink,nil)
            T.raises(function() ItemUtil.GetItemDetails(link,5,true,1) end,"GetCurrencyIDFromLink")
        else
            T.same({ItemUtil.GetItemDetails(link,5,true,1)},{"Bag",4,1,3,link})
            T.same({ItemUtil.GetItemDetails(link,3,true,1)},{"3 Token",7,3,2,link})
            T.eq(ItemUtil.GetItemDetails(link,3,true,LOOT_SOURCE_GARRISON_CACHE),format(GARRISON_RESOURCES_LOOT,3))
        end
    end)
    test("shared mixin gaps: "..client.." item details preserve link shape and reagent storage flags",function()
        boot()
        local u=ItemUtil
        local name,link,quality,_,_,_,_,_,_,icon=C_Item.GetItemInfo(2589)
        T.same({u.GetItemDetails(link,5,false)},{name,icon,5,quality,link})
        T.eq(u.GetItemHyperlink(2589),link)
        T.eq(select("#",u.GetItemHyperlink(2589)),client=="era" and select("#",C_Item.GetItemInfo(2589))-1 or 1)
        local args
        H.stub(C_Item,"GetItemCount",function(...) args={...}; return 12 end)
        if client=="forever" then H.stub(_G,"ReagentsFromBankAllowed",function() return false end) end
        T.eq(u.GetCraftingReagentCount(2589,false),12)
        local allowed=client=="era"
        T.same(args,{2589,allowed,false,allowed,allowed})
        if client=="forever" then H.stub(_G,"ReagentsFromBankAllowed",function() return true end) end
        u.GetCraftingReagentCount(2589,true)
        T.same(args,{2589,true,false,true,false})
    end)
end
test("shared mixin gaps: Forever equipped slots use item icons, empty slots use paper doll data",function()
    local st=uisClient("forever",H.uiSourceDir("forever"))
    st.onUIFailure=function(path) error(path) end
    st.character.set({equipment={[1]={id=2589}}})
    local u=ItemUtil
    T.eq(u.GetValidatedItemLocation(1):GetEquipmentSlot(),1)
    T.eq(u.GetValidatedItemLocation(2),nil)
    T.eq(u.GetEquipSlotTexture(1),C_Item.GetItemIcon(ItemLocation:CreateFromEquipmentSlot(1)))
    local _,icon,_,name=C_PaperDollInfo.GetInventorySlotInfoForInvSlot(2)
    T.eq(u.GetEquipSlotTexture(2),icon)
    T.eq(u.GetEmptyEquipSlotTooltip(2),_G[name:upper()])
    local parent=CreateFrame("Frame")
    local tip=GameTooltip
    u.DisplayEquipSlotTooltip(parent,tip,2,false,false)
    T.eq(tip:GetOwner(),parent)
    T.ok(tip:IsShown())
end)

for _,client in ipairs({"era","forever"}) do
    local function powerClient()
        local st=uisClient(client,H.uiSourceDir(client),{start=1,frameStep=.1})
        st.onUIFailure=function(path) error("power callback failed: "..path) end
        return st
    end
    test("power timers: "..client.." validate before replacement and respect aura restrictions",function()
        local st=powerClient()
        local function set(a)
            st.character.set({secrets={auras=true},auras={player={a}}})
        end
        set({name="Heat",powerBarID=82,duration=4,expires=5})
        T.raises(function()
            st.character.set({auras={player={{name="First",powerBarID=82,duration=1,expires=2,instanceID=3},
                {name="Second",powerBarID=83,duration=2,expires=3,instanceID=3}}}})
        end,"duplicate")
        for _,bad in ipairs({{powerBarID=0},{powerBarID=82,duration=-1,expires=5},
                {powerBarID=82,duration=1,expires=math.huge},{powerBarID=82,instanceID=0,duration=1,expires=2}}) do
            bad.name="Invalid"
            T.raises(function() set(bad) end,"powerBarID")
        end
        T.eq(UnitNumPowerBarTimers("player"),1)
        local values={UnitPowerBarTimerInfo("player",1)}
        T.eq(#values,4)
        for _,value in ipairs(values) do T.eq(issecretvalue(value),client=="forever") end
        T.eq(select("#",UnitPowerBarTimerInfo("player",0)),0)
    end)
    local function bar(kind,opts)
        local st=powerClient()
        local info=opts or {}
        info.barType,info.minPower=kind,info.minPower or 0
        info.startInset,info.endInset=.125,.125
        local textures={}
        for i=1,5 do textures[i]={800+i,1,0,0,1} end
        st.character.set({player={power=8,maxPower=20,powerBarID=82,powerByType={[10]={power=2,maxPower=8}}},
            stats={powerBars={[82]={name="Heat",tooltip="Stay cool",info=info,textures=textures}}}})
        local parent=CreateFrame("Frame",nil,UIParent)
        local f=CreateFrame("Frame","CTEnergyBar",parent,"UnitPowerBarAltTemplate")
        UnitPowerBarAlt_Initialize(f,"player",1,"PLAYER_TARGET_CHANGED")
        return f,st
    end
    if H.uiSourceDir(client) then
        test("power timers: "..client.." stock buff timer loop retires the expired row",function()
            local _,st=bar(0)
            st.character.set({auras={player={{name="Short",powerBarID=82,duration=1,expires=2},
                {name="Long",powerBarID=82,duration=3,expires=4}}}})
            local function update()
                PlayerBuffTimerManager_OnEvent({unit="player"},"UNIT_POWER_BAR_TIMER_UPDATE","player")
            end
            update()
            T.eq(GetUnitPowerBarTextureInfo("player",1,2),801)
            T.eq(BuffTimer2.timerExpiration,4)
            st.advance(1)
            update()
            T.eq(BuffTimer1:IsShown(),false)
            T.eq(BuffTimer2.timerIndex,1)
            T.eq(GetUnitPowerBarTextureInfo("player",1,2),nil)
            T.eq(BuffTimer3,nil)
        end)
    end
    test("power frame gaps: "..client.." resource selection survives primary and target changes",function()
        local st=powerClient()
        st.character.set({player={power=3,maxPower=12,powerType=1,powerByType={[10]={power=6,maxPower=8}}},
            target={name="Test",powerType=0,power=11,maxPower=20,powerByType={[10]={power=5,maxPower=10}}}})
        T.same({UnitPower("player"),UnitPower("player",10),UnitPowerMax("player",10)},{3,6,8})
        T.eq(UnitPowerPercent("player",10),.75)
        T.eq(UnitPowerPercent("player",10,false,{Evaluate=function(_,n) return n*100 end}),75)
        if UnitPowerMissing then T.eq(UnitPowerMissing("player",10),2) end
        T.eq(UnitPower("target",10),5)
        T.eq(UnitPower("target",1),0)
        T.eq(UnitPowerMax("target"),20)
        T.ok(ShouldShowTargetFrame({unit="target"}))
        st.capi.set({gameRules={[Enum.GameRule.TargetFrameDisabled]=true}})
        T.eq(ShouldShowTargetFrame({unit="target"}),false)
        st.capi.set({gameRules={}})
        H.stub(_G,"UnitExists",function() return false end)
        H.stub(_G,"UnitIsVisible",function(token) return token=="focus" end)
        T.ok(ShouldShowTargetFrame({unit="focus"}))
        T.eq(GetPowerBarColor("ENERGY"),PowerBarColor.ENERGY)
        local mana = GetPowerBarColor(0)
        T.same({mana.r,mana.g,mana.b},{0,0,1})
        T.eq(GetPowerBarColor("UNKNOWN_BAR"),nil)
    end)
    test("power frame gaps: "..client.." reject invalid secondary resource records",function()
        local st=powerClient()
        for _,bad in ipairs({false,{[10]=5},{bad={power=0,maxPower=1}},{[10]={power=0/0,maxPower=8}},
            {[10]={power=30,maxPower=8}},{[10]={power=1,maxPower=math.huge}}}) do
            T.raises(function() st.character.set({player={powerByType=bad}}) end,"powerByType")
        end
        T.raises(function() st.character.set({target={name="Example",powerByType={[10]={maxPower=1}}}}) end,"powerByType")
    end)
    test("power frame gaps: "..client.." horizontal registration, filter, range, and teardown",function()
        local f,st=bar(0,{opaqueSpark=true})
        T.eq(f.unit,"player")
        T.eq(f.counterBar.unit,"player")
        T.ok(f:IsEventRegistered("PLAYER_TARGET_CHANGED"))
        T.ok(f:IsEventRegistered("PLAYER_ENTERING_WORLD"))
        local event=f:GetScript("OnEvent")
        event(f,"UNIT_POWER_BAR_SHOW","target")
        T.eq(f:IsShown(),false)
        event(f,"UNIT_POWER_BAR_SHOW","player")
        T.ok(f:IsShown())
        T.eq(f:GetWidth(),256)
        T.eq(f.fill:GetWidth(),80)
        T.eq(f.fill:GetTexture(),803)
        T.eq(f.spark:GetBlendMode(),"BLEND")
        T.ok(f:IsEventRegistered("UNIT_MAXPOWER"))
        local power=st.character.state().player.powerByType[10]
        power.power=8
        event(f,"UNIT_POWER_UPDATE","player","MANA")
        event(f,"UNIT_POWER_UPDATE","target","ALTERNATE")
        T.eq(f.displayedValue,2)
        event(f,"UNIT_POWER_UPDATE","player","ALTERNATE")
        T.eq(f.displayedValue,8)
        T.ok(f.flash:IsShown())
        f.flashAnim:GetScript("OnPlay")(f.flashAnim)
        T.eq(f.flash:GetAlpha(),0)
        f.flashAnim:GetScript("OnFinished")(f.flashAnim)
        T.eq(f.flash:GetAlpha(),1)
        f.flashOutAnim:GetScript("OnFinished")(f.flashOutAnim)
        T.eq(f.flash:IsShown(),false)
        power.maxPower=16
        event(f,"UNIT_MAXPOWER","player","ALTERNATE")
        T.eq(f.fill:GetWidth(),128)
        T.eq(f.flash:IsShown(),false)
        st.character.state().player.powerBarID=nil
        event(f,"UNIT_POWER_BAR_HIDE","player")
        T.eq(f:IsShown(),false)
        T.eq(f.displayedValue,nil)
        T.eq(f:IsEventRegistered("UNIT_POWER_UPDATE"),false)
        T.eq(f:IsEventRegistered("UNIT_MAXPOWER"),false)
    end)
    test("power frame gaps: "..client.." vertical smoothing, tooltip and private bars",function()
        local f,st=bar(1,{smooth=true,hideFromOthers=true,attachTooltipToBar=true})
        UnitPowerBarAlt_UpdateAll(f)
        T.eq(f:IsShown(),false)
        f.isPlayerBar=true
        f.barTooltipAnchor="ANCHOR_LEFT"
        UnitPowerBarAlt_UpdateAll(f)
        T.eq(f.fill:GetHeight(),40)
        UnitPowerBarAlt_SetPower(f,6)
        T.eq(f.displayedValue,2)
        UnitPowerBarAlt_OnUpdate(f,.5)
        T.ok(math.abs(f.displayedValue-4)<1e-9)
        UnitPowerBarAlt_OnUpdate(f,2)
        T.eq(f.displayedValue,6)
        UnitPowerBarAlt_OnEnter(f)
        T.ok(GameTooltip:IsShown())
        T.ok(f.statusFrame:IsShown())
        if client=="era" then T.eq(f.statusFrame.text:GetText(),"6 / 8") end
        UnitPowerBarAlt_OnLeave(f)
        T.eq(GameTooltip:IsShown(),false)
        T.eq(f.statusFrame:IsShown(),false)
    end)
    test("power frame gaps: "..client.." radial minimum size and flash thresholds",function()
        local f=bar(2,{flashAtMinPower=true,anchorTop=true,forcePercentage=true})
        UnitPowerBarAlt_UpdateAll(f)
        local size=client=="era" and 128 or 64
        T.eq(f:GetWidth(),size)
        T.eq(f.fill:GetWidth(),size/4)
        T.eq(f.spark:IsShown(),false)
        UnitPowerBarAlt_SetPower(f,0,true)
        T.eq(f.fill:GetWidth(),1)
        T.eq(f.flash:IsShown(),client=="forever")
        UnitPowerBarAlt_SetPower(f,8,true)
        T.eq(f.flash:IsShown(),client=="era")
        UnitPowerBarAlt_SetMinMaxPower(f,0,0)
        T.eq(f.fill:GetWidth(),size)
    end)
    test("power frame gaps: "..client.." pill reuse hides stale segments and follows fill",function()
        local f=bar(3)
        UnitPowerBarAlt_UpdateAll(f)
        T.eq(#f.pillFrames,8)
        T.eq(f:GetWidth(),256)
        T.eq(f.statusFrame.enabled,false)
        T.ok(f.pillFrames[2].spark:IsShown())
        T.eq(f.pillFrames[3].fill:IsShown(),false)
        UnitPowerBarAlt_SetPower(f,4,true)
        T.ok(f.pillFrames[4].fill:IsShown())
        T.eq(f.pillFrames[2].spark:IsShown(),false)
        local first=f.pillFrames[1]
        UnitPowerBarAlt_SetPower(f,0,true)
        first.flashAway:GetScript("OnFinished")(first.flashAway)
        T.eq(first.fill:IsShown(),false)
        UnitPowerBarAlt_SetMinMaxPower(f,0,5)
        T.eq(f:GetWidth(),160)
        T.eq(f.pillFrames[6]:IsShown(),false)
        UnitPowerBarAlt_SetUp(f)
        T.eq(f.pillFrames[1],first)
        T.eq(first:IsShown(),false)
    end)
end
test("power frame gaps: Forever secondary power depends on both class and active resource",function()
    local st=uisClient("forever",H.uiSourceDir("forever"))
    for _,row in ipairs({{"DRUID",8,0,"MANA"},{"PRIEST",13,0,"MANA"},{"SHAMAN",11,0,"MANA"},{"TRAVELER",0,3,"ENERGY"}}) do
        st.character.set({player={class=row[1],powerType=row[2]}})
        T.same({GetUnitSecondaryPowerInfo("player")},{row[3],row[4]})
        st.character.set({player={class=row[1],powerType=1}})
        T.eq(GetUnitSecondaryPowerInfo("player"),nil)
    end
end)

for _,client in ipairs({"era","forever"}) do
    local function textClient()
        local st=uisClient(client,H.uiSourceDir(client))
        st.onUIFailure=function(path) error("text callback failed: "..path) end
        return st
    end
    test("text frame gaps: "..client.." selection rectangles and cursor agree across wrapping",function()
        local st=textClient()
        local f=UIParent:CreateFontString()
        f:SetFont("font",12)
        f:SetSize(18,36)
        f:SetPoint("BOTTOMLEFT",UIParent,"BOTTOMLEFT",20,40)
        f:SetJustifyH("LEFT")
        f:SetJustifyV("TOP")
        f:SetText("abcd\nef")
        T.eq(H.memberClass(st.frames,"CalculateScreenAreaFromCharacterSpan"),"modeled")
        T.same(f:CalculateScreenAreaFromCharacterSpan(2,7),{
            {left=6,bottom=24,width=12,height=12},
            {left=0,bottom=12,width=6,height=12},
            {left=0,bottom=0,width=6,height=12}})
        T.same({f:FindCharacterIndexAtCoordinate(27,70)},{2,true})
        T.same({f:FindCharacterIndexAtCoordinate(34,58)},{5,false})
        T.same({f:FindCharacterIndexAtCoordinate(19,20)},{6,false})
        T.eq(f:CalculateScreenAreaFromCharacterSpan(2,2),nil)
        f:SetText("")
        T.eq(f:FindCharacterIndexAtCoordinate(20,40),nil)
        T.eq(f:CalculateScreenAreaFromCharacterSpan(1,2),nil)
    end)
    test("text frame gaps: "..client.." byte indices skip markup and keep accented characters whole",function()
        textClient()
        local f=UIParent:CreateFontString()
        f:SetFont("font",10)
        f:SetSize(50,40)
        f:SetPoint("BOTTOMLEFT",UIParent,"BOTTOMLEFT",0,0)
        f:SetJustifyH("RIGHT")
        f:SetJustifyV("MIDDLE")
        f:SetText("|cffff0000é|ra")
        T.same(f:CalculateScreenAreaFromCharacterSpan(11,13),{{left=40,bottom=15,width=5,height=10}})
        T.same({f:FindCharacterIndexAtCoordinate(46,18)},{15,true})
        T.eq(f:CalculateScreenAreaFromCharacterSpan(1,11),nil)
        f:SetText("XY")
        T.same({f:FindCharacterIndexAtCoordinate(49,20)},{3,true})
    end)
    test("text frame gaps: "..client.." icon press, enable, formatter restoration and callback",function()
        textClient()
        local b=Mixin(CreateFrame("Button"),SquareIconButtonMixin)
        b.Icon,b.Text=b:CreateTexture(),b:CreateFontString(nil, nil, "GameFontNormal")
        b.icon,b.iconSize,b.useIconAsHighlight=321,15,true
        b:OnLoad()
        T.eq(b.Icon:GetTexture(),321)
        T.eq(b.Icon:GetWidth(),15)
        b:OnMouseDown()
        T.eq(select(4,b.Icon:GetPoint()),-2)
        b:OnMouseUp()
        b:SetEnabledState(false)
        b:OnMouseDown()
        T.eq(select(4,b.Icon:GetPoint()),-1)
        T.ok(b.Icon:IsDesaturated())
        local enabled=0
        local function old() enabled=enabled+1 end
        b:SetScript("OnEnable",old)
        b:SetCustomTextFormatter(function(_,on) return on and "yes" or "no" end)
        T.eq(b.Text:GetText(),"no")
        b:SetEnabledState(true)
        T.eq(b.Text:GetText(),"yes")
        T.eq(enabled,1)
        b:ClearCustomTextFormatter()
        T.eq(b:GetScript("OnEnable"),old)
        local clicked
        b:SetOnClickHandler(function(self,key) clicked={self,key} end,123)
        T.eq(b:GetOnClickSoundKit(),123)
        b:OnClick("RightButton")
        T.eq(clicked[1],b)
        T.eq(clicked[2],"RightButton")
    end)
    test("text frame gaps: "..client.." dropdown ignores hidden selections and respects overrides",function()
        textClient()
        local b=Mixin(CreateFrame("Button"),DropdownSelectionTextMixin)
        b.Text=b:CreateFontString(nil, nil, "GameFontNormal")
        b.resizeToText,b.resizeToTextPadding,b.resizeToTextMinWidth,b.resizeToTextMaxWidth=true,4,22,50
        b:OnLoad()
        b:SetDefaultText("A")
        T.eq(b.Text:GetText(),"A")
        T.eq(b:GetWidth(),22)
        local function entry(s,skip) return {text=s,IsSelectionIgnored=function() return skip end} end
        local list={entry("hidden",true),entry("green"),entry("red")}
        b:UpdateToMenuSelections(nil,list)
        T.eq(b:GetText(),"green"..LIST_DELIMITER.."red")
        T.eq(b:GetWidth(),50)
        b.dontConcatenateText=true
        b:SetSelectionTranslator(function(v) return v.text:upper() end)
        b:UpdateToMenuSelections(nil,list)
        T.eq(b:GetText(),"GREEN")
        b:SetSelectionText(function(rows) return tostring(#rows) end)
        b:UpdateToMenuSelections(nil,list)
        T.eq(b:GetText(),"3")
        b:OverrideText("Fixed")
        b:UpdateToMenuSelections(nil,{})
        T.eq(b:GetText(),"Fixed")
        if client=="forever" then T.eq(b:NarrationGetName(),"Fixed") end
    end)
    test("text frame gaps: "..client.." header padding and font fallback",function()
        textClient()
        local h=Mixin(CreateFrame("Frame"),DialogHeaderMixin)
        h.Text,h.headerTextPadding,h.textString=h:CreateFontString(nil, nil, "GameFontNormal"),12,"Heading"
        h.Text:SetWidth(28)
        h:OnLoad()
        T.eq(h.Text:GetText(),"Heading")
        T.eq(h:GetWidth(),40)
        local f=Mixin(h:CreateFontString(nil, nil, "GameFontNormal"),ShrinkUntilTruncateFontStringMixin)
        local font,seen=nil,{}
        f.SetFontObject=function(_,v) font=v;seen[#seen+1]=v end
        f.IsTruncated=function() return font=="Large" end
        f:SetFontObjectsToTry("Large","Small","Tiny")
        f:SetFormattedText("Value %d",2)
        T.eq(f:GetText(),"Value 2")
        T.eq(font,"Small")
        T.ok(#seen>=2)
        f.IsTruncated=function() return false end
        f:SetText("ok")
        T.eq(font,"Large")
        T.eq(f:GetText(),"ok")
    end)
end
test("text frame gaps: forever scripted mouse phases respect registration",function()
    local st=uisClient("forever",H.uiSourceDir("forever"))
    local b=CreateFrame("Button")
    local calls={}
    for _,key in ipairs({"OnMouseDown","OnMouseUp","OnClick"}) do
        b:SetScript(key,function(_,button) calls[#calls+1]=key..button end)
    end
    b:RegisterForMouse("LeftButtonDown","RightButtonUp")
    b:MouseDown()
    b:MouseUp()
    b:MouseDown("RightButton")
    b:MouseUp("RightButton")
    T.same(calls,{"OnMouseDownLeftButton","OnMouseUpRightButton"})
    T.eq(H.memberClass(st.frames,"MouseDown"),"modeled")
end)
test("text frame gaps: era tree change refreshes and label follows stepper state",function()
    uisClient("era",H.uiSourceDir("era"))
    local b=Mixin({Update=function(self) self.last=self:GetTreeID() end},SelectableButtonMixin)
    b:SetTreeID(42)
    T.eq(b.last,42)
    local d=Mixin({Label=UIParent:CreateFontString(nil, nil, "GameFontNormal"),Dropdown=CreateFrame("Button"),
        IncrementButton=CreateFrame("Button"),DecrementButton=CreateFrame("Button")},DropdownWithSteppersAndLabelMixin)
    d.Dropdown.CollectSelectionData=function() return nil,{} end
    d:SetText("Choice")
    T.eq(d.Label:GetText(),"Choice")
    d:SetEnabled(true)
    T.eq(d.DecrementButton:IsEnabled(),false)
    T.ok(d.IncrementButton:IsEnabled())
    d:SetEnabled(false)
    T.eq(d.IncrementButton:IsEnabled(),false)
    d:HideSteppers()
    T.eq(d.DecrementButton:IsShown(),false)
    d:ShowSteppers()
    T.ok(d.IncrementButton:IsShown())
end)

for _,client in ipairs({"era","forever"}) do
    test("text frame gaps: "..client.." font object sizes, scaling and native method scope",function()
        uisClient(client,H.uiSourceDir(client))
        local native=GetFontStringMetatable().__index
        T.eq(native.Click,nil)
        T.eq(type(rawget(native,"SetText")),"function")
        local large,small=UIParent:CreateFontString(),UIParent:CreateFontString()
        large:SetFont("large",20)
        small:SetFont("small",10)
        local f=Mixin(UIParent:CreateFontString(nil, nil, "GameFontNormal"),ShrinkUntilTruncateFontStringMixin)
        f:SetWordWrap(false)
        f:SetWidth(25)
        f:SetFontObjectsToTry(large,small)
        f:SetText("abcd")
        T.eq(f:GetStringWidth(),20)
        T.eq(f:GetFontObject(),small)
        f:SetText("ab")
        T.eq(f:GetFontObject(),large)
        T.eq(f:GetStringWidth(),20)
        local a=Mixin(UIParent:CreateFontString(),AutoScalingFontStringMixin)
        a:SetFont("base",20)
        a:SetSize(30,20)
        a:SetMaxLines(1)
        a:SetWordWrap(false)
        a:SetText("abcd")
        T.eq(a:GetTextScale(),.75)
        T.eq(a:GetStringWidth(),30)
        a:SetFormattedText("%s","a")
        T.eq(a:GetTextScale(),1)
    end)
    test("text frame gaps: "..client.." stretch menu resets artwork on show and ignores disabled press",function()
        uisClient(client,H.uiSourceDir(client))
        local b=Mixin(CreateFrame("Button"),UIMenuButtonStretchMixin)
        for _,k in ipairs({"TopLeft","TopRight","BottomLeft","BottomRight","TopMiddle","MiddleLeft","MiddleRight","BottomMiddle","MiddleMiddle","Icon"}) do
            b[k]=b:CreateTexture()
        end
        b.Icon:SetPoint("CENTER",b,"CENTER",2,5)
        b:OnMouseDown()
        T.eq(select(4,b.Icon:GetPoint()),3)
        T.eq(b.TopLeft:GetTexture(),"Interface\\Buttons\\UI-Silver-Button-Down")
        b:OnMouseUp()
        T.eq(select(5,b.Icon:GetPoint()),5)
        b:OnMouseDown()
        b:OnShow()
        b:SetEnabled(false)
        b:OnMouseDown()
        T.eq(b.MiddleMiddle:GetTexture(),"Interface\\Buttons\\UI-Silver-Button-Up")
    end)
    test("text frame gaps: "..client.." stepper callback and no duplicate enable notifications",function()
        uisClient(client,H.uiSourceDir(client))
        local b=Mixin(CreateFrame("Frame"),DropdownWithSteppersAndLabelMixin)
        b.IncrementButton,b.DecrementButton,b.Dropdown,b.Label=CreateFrame("Button"),CreateFrame("Button"),CreateFrame("Button"),b:CreateFontString()
        local click,callback,changes=0,nil,{}
        b.Dropdown.Increment=function() click=click+1 end
        b.Dropdown.RegisterCallback=function(_,event,fn) callback=fn end
        b:OnLoad()
        callback(b.Dropdown,{},nil)
        T.eq(b.IncrementButton:IsEnabled(),false)
        callback(b.Dropdown,nil,{})
        b.IncrementButton:Click()
        T.eq(click,1)
        local d=b.DecrementButton
        d:SetScript("OnEnable",function() changes[#changes+1]=true end)
        d:SetScript("OnDisable",function() changes[#changes+1]=false end)
        d:Disable()
        d:Enable()
        d:SetEnabled(true)
        d:Disable()
        T.same(changes,{true,false})
    end)
end

for _,client in ipairs({"era","forever"}) do
    local function inheritedClient()
        local st=uisClient(client,H.uiSourceDir(client))
        st.onUIFailure=function(path) error("inherited callback failed: "..path) end
        return st
    end
    test("inherited methods: "..client.." pin placement uses the receiver and keeps child overrides",function()
        local st=inheritedClient()
        local seen={}
        local map={SetPinPosition=function(_,p,x,y,i) seen[p]={x,y,i} end}
        local pin=Mixin({owningMap=map},BaseMapPoiPinMixin)
        local other=Mixin({owningMap=map},WorldQuestPinMixin)
        pin:SetPosition(.25,.5,2)
        other:SetPosition(.9,.1)
        T.same(seen[pin],{.25,.5,2})
        T.same({pin:GetPosition()},seen[pin])
        T.same(seen[other],{.9,.1})
        T.eq(other:GetMap(),map)
        T.eq(st.inheritedFrom["BaseMapPoiPinMixin.OnLoad"],nil)
        T.eq(st.inheritedFrom["ZoneLabelDataProviderMixin.OnAdded"],nil)
        T.eq(st.inheritedFrom["MapCanvasPinMixin.OnReleased"],nil)
        if not H.uiSourceDir(client) then
            T.eq(st.inheritedFrom["BaseMapPoiPinMixin.SetPosition"],"MapCanvasPinMixin.SetPosition")
            T.eq(st.generated["BaseMapPoiPinMixin.SetPosition"],nil)
        end
    end)
    test("inherited methods: "..client.." provider ownership and event registration end cleanly",function()
        inheritedClient()
        local counts,calls={},{}
        local map={AddDataProviderEvent=function(_,key) counts[key]=(counts[key] or 0)+1 end,
            RemoveDataProviderEvent=function(_,key) counts[key]=counts[key]-1 end}
        local p=Mixin({},BannerDataProvider)
        p.OnEvent=function(_,name,val) calls[#calls+1]=name..val end
        p:OnAdded(map)
        T.eq(p:GetMap(),map)
        p:RegisterEvent("PLAYER_LEVEL_UP")
        p:RegisterEvent("PLAYER_LEVEL_UP")
        T.eq(counts.PLAYER_LEVEL_UP,1)
        p:SignalEvent("PLAYER_LEVEL_UP",12)
        p:UnregisterEvent("PLAYER_LEVEL_UP")
        p:SignalEvent("PLAYER_LEVEL_UP",13)
        T.same(calls,{"PLAYER_LEVEL_UP12"})
        T.eq(counts.PLAYER_LEVEL_UP,0)
        p:OnRemoved(map)
        T.eq(p:GetMap(),nil)
    end)
    test("inherited methods: "..client.." callback registry, dropdown and chat use local state",function()
        inheritedClient()
        local r=Mixin({Event={}},EventFrameMixin)
        r:GenerateCallbackEvents({"Changed"})
        T.eq(r.Event.Changed,"Changed")
        local b=Mixin(CreateFrame("Button"),WowStyle1DropdownMixin)
        b.Text=b:CreateFontString(nil, nil, "GameFontNormal")
        b:SetDefaultText("Ready")
        T.eq(b.Text:GetText(),"Ready")
        b:OverrideText("Fixed")
        T.eq(b:GetText(),"Fixed")
        local chat=Mixin({channelList={"Party"}},FloatingChatFrameMixin)
        T.ok(chat:ContainsChannel("Party"))
        T.ok(not chat:ContainsChannel("Guild"))
    end)
end

for _, client in ipairs({"era", "forever"}) do
    test("empty stock globals: " .. client .. " keeps its intentional no-op callbacks", function()
        local source = H.uiSourceDir(client)
        if not source then return end
        local st = uisClient(client, source)
        local hooks = {"nop", "Multibar_EmptyFunc"}
        if client == "forever" then
            hooks[#hooks + 1] = "BossBanner_AnimKillHold"
            hooks[#hooks + 1] = "GameTooltip_AddNewbieTip"
            hooks[#hooks + 1] = "LocalizePlayerFrame_zhCN"
            hooks[#hooks + 1] = "LocalizePlayerFrame_zhTW"
            hooks[#hooks + 1] = "MultiCastFlyoutFrame_OnEnter"
            hooks[#hooks + 1] = "MultiCastFlyoutFrame_OnLeave"
            hooks[#hooks + 1] = "MultiCastFlyoutFrame_OnUpdate"
            hooks[#hooks + 1] = "HonorExhaustionToolTipText"
            hooks[#hooks + 1] = "TalentFrame_Load"
            T.eq(st.clientHooks.FloatingChatFrame_UpdateScroll, nil)
        else
            hooks[#hooks + 1] = "AddFriendEntryFrame_Expand"
            hooks[#hooks + 1] = "FloatingChatFrame_UpdateScroll"
            hooks[#hooks + 1] = "LootFrame_AdjustTextLocation"
            hooks[#hooks + 1] = "LootFrame_InitAutoLootTable"
            hooks[#hooks + 1] = "MerchantFrameItem_UpdateQuality"
            hooks[#hooks + 1] = "MerchantFrame_UpdateCurrencies"
            hooks[#hooks + 1] = "QuestInfo_ShowGroupSize"
            T.eq(st.clientHooks.GameTooltip_AddNewbieTip, nil)
            T.eq(st.clientHooks.TalentFrame_Load, nil)
        end
        local calls = {}
        st.onDefault = function(path) calls[#calls + 1] = path end
        for _, name in ipairs(hooks) do
            T.eq(st.clientHooks[name], true, name)
            T.eq(select("#", _G[name]({})), 0, name)
        end
        T.same(calls, hooks)
    end)
end

for _, client in ipairs({"era", "forever"}) do
    test("empty stock table methods: " .. client .. " keeps shared no-op callbacks", function()
        local source = H.uiSourceDir(client)
        if not source then return end
        local st = uisClient(client, source)
        local hooks = {
            CatalogShopDefaultProductCardMixin = {"Init", "OnClick"},
            EmbeddedPurchaseButtonMixin = {"OnLoad"},
            InvisibleMouseOverFrameMixin = {"OnEnter", "OnLeave"},
            RingedFrameWithTooltipMixin = {"AddExtraStuffToTooltip"},
            RingedMaskedButtonMixin = {"AddExtraStuffToTooltip"},
            SliderControlFrameMixin = {"OnEnter", "OnLeave"},
            SliderAndEditControlMixin = {"OnEnter", "OnLeave"},
            SocialOverrides = {"AdjustSocialSettings", "CreateBlockNeighborhoodInvitesSetting"},
        }
        if client == "forever" then
            hooks.SliderWithButtonsAndLabelMixin = {"OnEnter", "OnLeave"}
            T.eq(st.clientHooks["SocialOverrides.CreateCensorMessagesSetting"], nil)
        else
            hooks.SocialOverrides[#hooks.SocialOverrides + 1] = "CreateCensorMessagesSetting"
        end
        for owner, methods in pairs(hooks) do
            for _, method in ipairs(methods) do
                local path = owner .. "." .. method
                T.eq(st.installedFrom[path], "blizzard-ui", path)
                T.eq(st.clientHooks[path], true, path)
                T.eq(select("#", _G[owner][method]({})), 0, path)
            end
        end
        T.eq(st.clientHooks["CatalogShopDefaultProductCardMixin.OnLoad"], nil)
        T.eq(st.clientHooks["SliderControlFrameMixin.SetupSlider"], nil)
        T.eq(st.clientHooks["Object.static.new"], nil)
    end)
end

for _, client in ipairs({"era", "forever"}) do
    test("stock middleclass: "..client.." shares one root across addon and UI classes", function()
        local source = H.uiSourceDir(client)
        if not source then return end
        local st = uisClient(client, source)
        T.eq(st.installedFrom.class, "blizzard-ui")
        T.eq(st.uiSource.env.Object, Object)
        T.eq(st.clientHooks["Object.static.subclassed"], true)
        T.eq(st.clientHooks["Object.__instanceDict.initialize"], true)
        T.eq(st.clientHooks["Object.static.new"], nil)
        local base = client == "forever" and Class_TutorialBase or Object
        local child = class("Sample", base)
        function child:initialize() self.initialized = true end
        local instance = child()
        T.ok(instance.initialized and instanceOf(Object, instance) and instanceOf(base, instance))
        T.eq(st.uiSource.env.g_middleClassLoaded, true)
    end)
end

for _, client in ipairs({"era", "forever"}) do
    test("empty stock table methods: " .. client .. " preserves the remaining reviewed callbacks", function()
        local source = H.uiSourceDir(client)
        if not source then return end
        local st = uisClient(client, source)
        if client == "forever" then st.loadPlayerChoiceUI() end -- the choice mixins stay private until their addon loads
        local hooks = {
            ClubFinderApplicantListMixin = "OnHide",
            SettingsColorSwatchControlMixin = "SetButtonState",
            UnitPopupRafGrantLevelButtonMixin = "GetText IsEnabled OnClick",
        }
        if client == "era" then
            hooks.CombatOverrides = "CreateOccludedSilhouettePlayerSetting"
            hooks.UnitPopupAchievementButtonMixin = "GetText GetInteractDistance OnClick"
            T.eq(st.clientHooks["CombatOverrides.AdjustCombatSettings"], nil)
        else
            hooks.AreaPOIEventDataProviderMixin = "GetBountyInfo"
            hooks.AreaPOIEventPinMixin = "SetTexture"
            hooks.ClassNameplateBar = "OnOptionsUpdated UpdateMaxPower UpdatePower"
            hooks.CombatOverrides = "AdjustCombatSettings"
            hooks.ContainerFrameCombinedBagsMixin = "UpdateFilterIcon"
            hooks.ControlsOverrides = "SetupAutoDismountSetting"
            hooks.FramerateFrameMixin = "UpdatePosition"
            hooks.FriendsPlotPinMixin = "Refresh"
            hooks.FyrakkFlightVignettePinMixin = "ApplyTextures UpdateFogOfWar"
            hooks.GamepadActionBarButtonFlyoutMixin = "UpdateBorderShadow"
            hooks.GamepadHostileTargetingActionBarMixin = "ResetDpadBottom ResetDpadLeft ResetDpadRight ResetDpadTop ResetFaceBottom"
            hooks.GamepadShortcutsActionBarMixin = "ResetDpadBottom ResetDpadLeft ResetDpadRight ResetDpadTop ResetFaceLeft ResetFaceRight ResetFaceTop"
            hooks.GraphicsOverrides = "AdjustAdvancedQualityControls"
            hooks.HonorBarMixin = "OnShow UpdateTick"
            hooks.LootFrameBaseElementMixin = "Init"
            hooks.ModelPanningFrameMixin = "OnLoad"
            hooks.NameplatesOverrides = "AdjustNameplateSettings"
            hooks.NeighborhoodMapBasePinMixin = "Refresh"
            hooks.OccupiedPlotPinMixin = "Refresh"
            hooks.PVPMatchResultsMixin = "AddItemReward DisplayRewards InitConquestFrame InitHonorFrame InitRatingFrame"
            hooks.PlayerChoiceCovenantChoiceOptionTemplateMixin = "GetOptionFontInfo OnShow Reset SetupHeader SetupRewards SetupSubHeader SetupTextFonts"
            hooks.PlayerChoiceNormalOptionGridTemplateMixin = "Reset"
            hooks.PlayerChoicePowerChoiceTemplateMixin = "SetupRewards SetupSubHeader"
            hooks.PlayersPlotPinMixin = "Refresh"
            hooks.QuestAccountCompletedNoticeMixin = "OnEnter OnLeave Refresh"
            hooks.RecruitListButtonSocialMixin = "MakeDivider"
            hooks.RewardBadgeMixin = "OnEnter OnLeave Update"
            hooks.RoleSelectionMixin = "OnAccept OnCancel"
            hooks.UnoccupiedPlotPinMixin = "Refresh"
            T.eq(st.clientHooks["PVPMatchResultsMixin.OnHide"], nil)
            T.eq(st.clientHooks["PlayerChoicePowerChoiceTemplateMixin.Reset"], nil)
            T.eq(st.clientHooks["QuestAccountCompletedNoticeMixin.OnLoad"], nil)
        end
        for owner, methods in pairs(hooks) do
            for method in methods:gmatch("%S+") do
                local path = owner .. "." .. method
                T.eq(st.installedFrom[path], "blizzard-ui", path)
                T.eq(st.clientHooks[path], true, path)
                T.eq(select("#", _G[owner][method]({})), 0, path)
            end
        end
    end)
end

test("remaining stock panel wiring: Forever keeps inherited and XML callbacks", function()
    local source = H.uiSourceDir("forever")
    if not source then return end
    local st = uisClient("forever", source)
    st.onUIFailure = function(path) error("source call failed: " .. path, 0) end
    T.eq(st.installedFrom["VignettePinPOIButtonMixin.UpdateFogOfWar"], "blizzard-ui")
    T.eq(st.clientHooks["VignettePinPOIButtonMixin.UpdateFogOfWar"], true)
    T.eq(select("#", VignettePinPOIButtonMixin.UpdateFogOfWar({}, true)), 0)
    T.eq(st.installedFrom["MicroButtonFrameMixin.OnShow"], "blizzard-ui")
    local parent = {}
    T.finally(H.stub(MicroMenu, "OverrideMicroMenuPosition", function(_, owner, point, relative, anchor, x, y, stacked)
        parent.args = {owner == parent, point, relative == parent, anchor, x, y, stacked}
    end))
    MicroButtonFrameMixin.OnShow(parent)
    T.same(parent.args, {true, "TOPLEFT", true, "TOPLEFT", -3, 4, true})
    T.eq(st.installedFrom["AdventuresLevelPortraitMixin.SetupPortrait"], "blizzard-ui")
    local portrait = CreateFrame("Frame")
    portrait.PuckBorder = portrait:CreateTexture()
    portrait.Portrait = portrait:CreateTexture()
    portrait.LevelDisplayFrame = {LevelText = portrait:CreateFontString(nil, nil, "GameFontNormal")}
    local info = {portraitIconID = 134400, level = 8}
    AdventuresLevelPortraitMixin.SetupPortrait(portrait, info)
    T.eq(portrait.info, info)
    T.eq(portrait.Portrait:GetTexture(), 134400)
    T.eq(tonumber(portrait.LevelDisplayFrame.LevelText:GetText()), 8)
end)

test("empty stock Era UI callbacks: bag search, trade skill and score frame", function()
    local source = H.uiSourceDir("era")
    if not source then return end
    local st = uisClient("era", source)
    for _, name in ipairs({"ContainerFrame_UpdateSearchBox", "TradeSkillFrame_OnMouseWheel", "WorldStateScoreFrame_OnHide"}) do
        T.eq(st.clientHooks[name], true, name)
        T.eq(select("#", _G[name]({})), 0, name)
    end
end)

test("empty stock quest template aliases: Era keeps group-size slots", function()
    local source = H.uiSourceDir("era")
    if not source then return end
    local st = uisClient("era", source)
    for template, slot in pairs({
        QUEST_TEMPLATE_DETAIL = 19,
        QUEST_TEMPLATE_LOG = 22,
        QUEST_TEMPLATE_MAP_DETAILS = 22,
    }) do
        local elements = _G[template].elements
        T.eq(H.emptyBody(elements[slot]), true, template)
        T.eq(st.clientHooks[template .. ".elements.#" .. slot], true, template)
        T.eq(st.clientHooks[template .. ".elements.#" .. (slot - 3)], nil, template)
        T.eq(select("#", elements[slot]()), 0, template)
    end
end)

test("pet ability tooltip source: Forever exports the stock parser closures", function()
    local source = H.uiSourceDir("forever")
    if not source then return end
    local st = uisClient("forever", source)
    st.onUIFailure = function(path) error("source call failed: " .. path, 0) end
    T.eq(st.installedFrom.SharedPetAbilityTooltip_ParseText, "blizzard-ui")
    T.eq(st.installedFrom.SharedPetAbilityTooltip_ParseExpression, "blizzard-ui")
    local ability = { GetAttackStat = function() return 25 end }
    T.eq(SharedPetAbilityTooltip_ParseText(ability, "Power: [unitPower() + 2.5]."), "Power: 27.")
    T.eq(SharedPetAbilityTooltip_ParseExpression("[1+]"), "PARSING ERROR")
end)

test("empty stock tutorial hooks: Forever retains nested class callbacks", function()
    local source = H.uiSourceDir("forever")
    if not source then return end
    local st = uisClient("forever", source)
    local hooks = {
        Class_ChangeSpec = "CleanUpCallbacks OnInitialize",
        Class_Dragonriding_RPE_Watcher = "StartWatching",
        Class_EquipProfessionGear = "OnInitialize",
        Class_FirstProfessionTutorial = "OnInitialize",
        Class_FirstProfessionWatcher = "OnBegin",
        Class_Interrupt_RPE_Watcher = "StartWatching",
        Class_PerksProgramActivitiesTrackingWatcher = "OnEncounterJournalTabOpened OnInitialize",
        Class_ProfessionGearCheckingService = "OnComplete OnInitialize",
        Class_ProfessionInventoryWatcher = "OnBegin",
        Class_TalentPoints = "OnInitialize",
    }
    for owner, methods in pairs(hooks) do
        for method in methods:gmatch("%S+") do
            local path = owner .. ".__instanceDict." .. method
            T.eq(st.installedFrom[path], "blizzard-ui", path)
            T.eq(st.clientHooks[path], true, path)
            T.eq(select("#", _G[owner].__instanceDict[method]({})), 0, path)
        end
    end
    T.eq(st.clientHooks["Class_EquipProfessionGear.__instanceDict.OnComplete"], nil)
    T.eq(st.installedFrom["Class_ChangeSpec.__instanceDict.OnAdded"], "fake_tutorialtalents.lua")
end)

test("popup source: Forever uses the Camelot bind-warning result", function()
    local source = H.uiSourceDir("forever")
    if not source then return end
    local st = uisClient("forever", source)
    st.onUIFailure = function(path) error("source call failed: " .. path, 0) end
    T.eq(st.installedFrom.GetBindWarning, "blizzard-ui")
    local item = ItemLocation:CreateFromEquipmentSlot(5)
    T.eq(select("#", GetBindWarning(item)), 1)
    T.eq(GetBindWarning(item), nil)
end)

test("empty stock overrides: Forever reports documented no-op callbacks", function()
    local source = H.uiSourceDir("forever")
    if not source then return end
    local st = uisClient("forever", source)
    local hooks = {
        ColorPickerFrameMixin = "OnLeftStick",
        ControlsOverrides = "SetupCombinedBagsSetting",
        GamepadFriendlyTargetingActionBarMixin = "PageChangeHandler",
        GamepadHostileTargetingActionBarMixin = "PageChangeHandler",
        GamepadShortcutsActionBarMixin = "PageChangeHandler",
        LFGVanillaTabButtonMixin = "OnEnterTemp",
        QueueStatusFrameMixin = "SetOwner",
        SocialOverrides = "SetupToastWindowSetting",
        UnitPopupDeleteDiscordMessageButtonMixin = "OnClick",
    }
    for owner, method in pairs(hooks) do
        local path = owner .. "." .. method
        T.eq(st.clientHooks[path], true, path)
        T.eq(st.installedFrom[path], "blizzard-ui", path)
        T.eq(select("#", _G[owner][method]({})), 0, path)
    end
    T.eq(st.clientHooks["ColorPickerFrameMixin.AdjustBrightness"], nil)
end)

test("empty stock overrides: Era reports explicitly omitted features as client hooks", function()
    local source = H.uiSourceDir("era")
    if not source then return end
    local st = uisClient("era", source)
    local methods = {
        AudioOverrides = {"CreateEncounterWarningsSoundSettings", "CreateGameplaySoundEffectsSettings", "CreatePingSoundSettings"},
        ControlsOverrides = {"SetupCombinedBagsSetting"},
        ConsolidatedBuffsTooltipAurasMixin = {"UpdateAuraContainerAnchor"},
        MainMenuMicroButtonMixin = {"UpdateNotificationIcon"},
        MoneyInputFrameMixin = {"SetIsUserScaled"},
        SmallMoneyFrameMixin = {"SetIsUserScaled"},
    }
    for owner, keys in pairs(methods) do
        for _, key in ipairs(keys) do
            local path = owner .. "." .. key
            T.eq(st.clientHooks[path], true, path)
            T.eq(st.installedFrom[path], "blizzard-ui", path)
            T.eq(select("#", _G[owner][key]({})), 0, path)
        end
    end
    T.eq(st.clientHooks["ControlsOverrides.AdjustCameraSettings"], nil)
end)

test("inherited methods: build and provider drift cannot replace a child or install a hook",function()
    local bind=assert(loadfile("tests/fake_inherited.lua"))
    local function stub() end
    local function active(self) return self.value end
    local function override() return "own" end
    H.stub(_G,"CTParent",{Get=active,Own=active,Hook=active,Changed=active,Missing=active})
    H.stub(_G,"CTChild",{Get=stub,Own=override,Hook=stub,Changed=stub})
    local rows={client="era",build="1",{"CTParent","fake_blizzard.lua","Get Own Hook Changed Missing","CTChild"}}
    local st={surface={client="era",build="2"},generated={},installedFrom={},clientHooks={["CTParent.Hook"]=true}}
    for k in pairs(CTParent) do
        st.generated["CTChild."..k]=stub
        st.installedFrom["CTParent."..k]="fake_blizzard.lua"
    end
    st.installedFrom["CTParent.Changed"]="fake_defaults.lua"
    local installed={}
    bind(st,installed,rows)
    T.eq(#installed,0)
    st.surface.build,st.surface.client="1","forever"
    bind(st,installed,rows)
    T.eq(#installed,0)
    st.surface.client="era"
    bind(st,installed,rows)
    T.same(installed,{"CTChild.Get"})
    T.eq(CTChild.Get({value=42}),42)
    T.eq(CTChild.Own(), "own")
    T.eq(CTChild.Hook,stub)
    T.eq(CTChild.Changed,stub)
    T.eq(CTChild.Missing,nil)
end)
for _,client in ipairs({"era","forever"}) do
    for _,mode in ipairs({"packaged","source"}) do
        if mode=="packaged" or H.uiSourceDir(client) then
            test("inherited methods: "..client.." "..mode.." empty control hooks preserve overrides",function()
                local st=uisClient(client,mode=="source" and H.uiSourceDir(client) or nil)
                local calls={}
                st.onDefault=function(path) calls[#calls+1]=path end
                local function check(name,key)
                    local path=name and name.."."..key or key
                    T.eq(st.clientHooks[path],true,path)
                    local owner=name and _G[name] or _G
                    T.eq(select("#",owner[key]({})),0,path)
                    T.eq(calls[#calls],path,path)
                    if mode=="source" then T.eq(st.installedFrom[path],"blizzard-ui",path) end
                end
                check(nil,"CommunitiesJumpToUnreadButton_OnClick")
                check(nil,"GuildControlUI_SubmitChanges")
                check("TalentButtonCapstonePipMixin","OnEnterVisuals")
                check("UnitPopupButtonBaseMixin","OnClick")
                check("UnitPopupCheckboxButtonMixin","OnClick")
                check("ScrollBoxListViewMixin","InitDefaultDrag")
                check("TalentButtonSplitSelectMixin","AddTooltipCost")
                if client=="forever" then
                    check("TableBuilderCellMixin","OnLineEnter")
                    check("TableBuilderRowMixin","Populate")
                    check("BagsBarMixin","MainActionBarStateOverridden")
                    check("CooldownViewerMixin","SetBarContent")
                    check("CooldownViewerSettingsItemMixin","UpdateShownState")
                end
                T.eq(st.clientHooks["UnitPopupAddBtagFriendButtonMixin.OnClick"],nil)
                T.eq(st.clientHooks["ScrollBoxListLinearViewMixin.InitDefaultDrag"],nil)
            end)
        end
    end
    test("inherited methods: "..client.." every packaged path still resolves to the verified parent",function()
        local rows=dofile("tests/fake_inherited_"..client..".lua")
        local st=uisClient(client,nil)
        T.eq(st.surface.build,rows.build)
        local seen={}
        for _,row in ipairs(rows) do
            local parent,source,keys,children=unpack(row)
            for name in children:gmatch("%S+") do
                for key in keys:gmatch("%S+") do
                    local path=name.."."..key
                    T.eq(seen[path],nil,path)
                    seen[path]=true
                    T.eq(st.inheritedFrom[path],parent.."."..key,path)
                    T.eq(st.installedFrom[path],source,path)
                    T.eq(_G[name][key],_G[parent][key],path)
                    T.eq(st.generated[path],nil,path)
                end
            end
        end
        T.ok(seen["BaseMapPoiPinMixin.SetPosition"])
        for _,row in ipairs(rows.hooks) do
            local parent,source,keys,children=unpack(row)
            for name in children:gmatch("%S+") do
                for key in keys:gmatch("%S+") do
                    local path=name.."."..key
                    T.eq(seen[path],nil,path)
                    T.eq(st.inheritedFrom[path],nil,path)
                    T.eq(st.clientHooks[path],true,path)
                    T.eq(st.installedFrom[path],source,path)
                    T.eq(st.emptyHooks[_G[name][key]],st.emptyHooks[_G[parent][key]],path)
                    T.eq(select("#",_G[name][key]({})),0,path)
                end
            end
        end
        T.ok(st.clientHooks["WorldQuestPinMixin.OnAcquired"])
        T.eq(seen["BaseMapPoiPinMixin.OnMouseEnter"],nil)
        T.eq(seen["ZoneLabelDataProviderMixin.OnAdded"],nil)
        T.eq(seen["PopupEventManager.OnLoad"],nil)
    end)
end

for _,client in ipairs({"era","forever"}) do
    local label="action derived gaps: "..client.." "
    local function button(state)
        local st=uisClient(client,H.uiSourceDir(client),{start=1})
        st.onUIFailure=function(path) error(path) end
        st.character.set(state)
        local b=CreateFrame("CheckButton","CTDerivedAction",UIParent,"ActionBarButtonTemplate")
        b:SetID(1)
        b:UpdateAction(true)
        return b,st
    end
    test(label.."click dispatch respects the release edge and right-click pet autocast",function()
        local b,st=button({actionbars={[1]={type="spell",id=78,texture=123}}})
        b:SetAttribute("type","attribute")
        b:SetAttribute("attribute-name","test-edge")
        b:SetAttribute("attribute-value","released")
        b:ActionBarActionButtonDerivedMixin_OnClick("LeftButton",true)
        T.eq(b:GetAttribute("test-edge"),nil)
        b:ActionBarActionButtonDerivedMixin_OnClick("LeftButton",false)
        T.eq(b:GetAttribute("test-edge"),"released")
        st.character.set({actionbars={[1]={type="spell",id=78,texture=123,autoCastAllowed=true}}})
        b:ActionBarActionButtonDerivedMixin_OnClick("RightButton",true)
        T.eq(C_ActionBar.IsEnabledAutoCastPetAction(1),false)
        b:ActionBarActionButtonDerivedMixin_OnClick("RightButton",false)
        T.ok(C_ActionBar.IsEnabledAutoCastPetAction(1))
    end)
    test(label.."drag pickup and placement exchange the slot with the cursor",function()
        local b=button({actionbars={[1]={type="spell",id=78,texture=123}}})
        H.stub(Settings,"GetValue",function() return false end)
        b:ActionBarActionButtonDerivedMixin_OnDragStart()
        T.eq(GetCursorInfo(),"spell")
        T.eq(C_ActionBar.HasAction(1),false)
        b:ActionBarActionButtonDerivedMixin_OnReceiveDrag()
        T.eq(GetCursorInfo(),nil)
        T.eq(select(2,GetActionInfo(1)),78)
        H.stub(Settings,"GetValue",function() return true end)
        b:ActionBarActionButtonDerivedMixin_OnDragStart()
        T.eq(GetCursorInfo(),nil)
    end)
    test(label.."hover registers tooltip owners and releases binding highlights",function()
        local b=button({actionbars={[1]={type="spell",id=78,texture=123}}})
        SetCVar("UberTooltips","0")
        local signs={}
        H.stub(GameTooltip,"SetAction",function(_,slot) return slot==1 end)
        ActionButtonBindingHighlightCallbackRegistry:RegisterCallback(b.bindingAction,function(_,on) signs[#signs+1]=on end,{})
        b:ActionBarActionButtonDerivedMixin_OnEnter()
        T.eq(GameTooltip:GetOwner(),b)
        T.eq(ActionBarActionEventsFrame.tooltipOwner,b)
        T.eq(b.UpdateTooltip,b.SetTooltip)
        b:ActionBarActionButtonDerivedMixin_OnLeave()
        T.eq(ActionBarActionEventsFrame.tooltipOwner,nil)
        T.eq(ActionBarButtonEventsFrame.tooltipOwner,nil)
        T.same(signs,{true,false})
    end)
    test(label.."type overlay reuse and profession quality follow slot changes",function()
        local b,st=button({actionbars={[1]={type="item",id=700,texture=123,professionQuality={iconInventory="quality-test"}}}})
        local overlay=b:GetOrCreateTypeOverlay("test-one")
        T.ok(overlay)
        T.eq(overlay.Texture:GetAtlas(),"test-one")
        T.eq(overlay:GetFrameLevel(),b:GetFrameLevel()+100)
        T.eq(b:GetOrCreateTypeOverlay("test-two"),overlay)
        T.eq(overlay.Texture:GetAtlas(),"test-two")
        b:UpdateTypeOverlay()
        T.eq(overlay:IsShown(),false)
        if client=="forever" then
            local quality=b.ProfessionQualityOverlayFrame
            T.eq(quality.Texture:GetAtlas(),"quality-test")
            st.character.set({actionbars={[1]={type="spell",id=78,texture=123}}})
            b:OnActionBarSlotChanged()
            T.eq(quality:IsShown(),false)
        else T.eq(b.ProfessionQualityOverlayFrame,nil) end
    end)
    if client=="forever" then
        test(label.."cast, reticle and interruption animate on the stock spell button",function()
            local b=button({actionbars={[1]={type="spell",id=78,texture=123}},
                casting={player={name="Test cast",spellID=78,duration=2}}})
            local cast=b.SpellCastAnimFrame
            T.ok(cast:IsShown())
            T.eq(b.actionButtonCastType,1)
            T.eq(cast.Fill.CastingAnim.CastFillTranslation:GetDuration(),2)
            T.eq(cast.Fill.CastFill:GetAtlas(),"UI-HUD-ActionBar-Cast-Fill")
            b:OnEvent("UNIT_SPELLCAST_INTERRUPTED")
            T.eq(cast:IsShown(),false)
            T.ok(b.InterruptDisplay:IsShown())
            T.ok(b.InterruptDisplay.Base.AnimIn:IsPlaying())
            local interrupt=b.InterruptDisplay.Base.AnimIn
            interrupt:GetScript("OnFinished")(interrupt)
            T.eq(b.InterruptDisplay:IsShown(),false)
            T.eq(b.InterruptDisplay.Highlight.AnimIn:IsPlaying(),false)
            b:OnEvent("UNIT_SPELLCAST_RETICLE_TARGET")
            T.eq(b.InterruptDisplay:IsShown(),false)
            T.ok(b.TargetReticleAnimFrame:IsShown())
            b:OnEvent("UNIT_SPELLCAST_START")
            T.eq(b.TargetReticleAnimFrame:IsShown(),false)
            b:OnEvent("UNIT_SPELLCAST_SUCCEEDED")
            T.ok(cast.EndBurst:IsShown())
            T.eq(b.actionButtonCastType,nil)
            local burst=cast.EndBurst.FinishCastAnim
            burst:GetScript("OnFinished")(burst)
            T.eq(cast:IsShown(),false)
            b.CooldownFlash:Setup()
            T.ok(b.CooldownFlash.FlashAnim:IsPlaying())
            b.CooldownFlash.FlashAnim:OnFinished()
            T.eq(b.CooldownFlash:IsShown(),false)
        end)
    end
end

local function trackingClient(client)
    local st=uisClient(client,H.uiSourceDir(client),{start=1,frameStep=.05})
    st.onUIFailure=function(path) error("tracking source callback failed: "..path) end
    return st
end
for _,client in ipairs({"era","forever"}) do
    test("equipped item use: "..client.." records the slot and target",function()
        local st=trackingClient(client)
        st.character.set({equipment={[13]={id=2589}}})
        local use=H.uiSourceDir(client) and function(slot,target)
            SecureCmdUseItem(nil,nil,slot,target)
        end or UseInventoryItem
        use(14,"target")
        use(13,"target")
        use(13)
        T.same(st.capi.get().used,{{slot=13,id=2589,target="target"},{slot=13,id=2589}})
        T.eq(GetInventoryItemID("player",13),2589)
    end)
end
for _,client in ipairs({"era","forever"}) do
    local label="spell search gaps: "..client.." "
    local function start()
        local st=trackingClient(client)
        local controller={sources={}}
        function controller:GetSearchSourceByType(kind) return self.sources[kind] end
        function controller:add(kind,rows)
            local source={rows=rows}
            function source:GetAllSourceDataEntries() return self.rows end
            function source:GetSourceDataEntry(id) return self.rows[id] end
            self.sources[kind]=source
            return source
        end
        return controller,SpellSearchUtil.SourceType,SpellSearchUtil.MatchType,st
    end
    local function slot(index,name,bank,kind,id)
        return {slotIndex=index,spellBank=bank,spellBookItemInfo={name=name,iconID=index+50,
            itemType=kind or Enum.SpellBookItemType.Spell,actionID=id or index,spellID=id or index}}
    end
    test(label.."base rejects abstract matching and new slots require a fresh search",function()
        local c,s=start()
        local base=CreateAndInitFromMixin(BaseSpellSearchFilterMixin,c,true)
        T.eq(pcall(base.DerivedGetMatchTypeForSpellBookItem,base,{}),false)
        local provider=c:add(s.SpellBookItem,{})
        local f=CreateAndInitFromMixin(SpellSearchNameFilterMixin,c,true)
        f:SetSearchParams("Mist")
        T.eq(f:GetMatchTypeForSourceTypeEntry(s.SpellBookItem,1,0),nil)
        provider.rows[1]=slot(1,"Mist",0)
        -- The shipped lazy lookup uses an undeclared table. Bulk refresh populates the correct cache.
        T.eq(pcall(f.GetMatchTypeForSourceTypeEntry,f,s.SpellBookItem,1,0),false)
        f:UpdateSearchResults()
        T.eq(f:GetMatchTypeForSourceTypeEntry(s.SpellBookItem,1,0),SpellSearchUtil.MatchType.ExactMatch)
    end)
    test(label.."name matches use literal text, separate banks, cache and sort",function()
        local c,s,m=start()
        local bank=Enum.SpellBookSpellBank
        local rows={slot(1,"Arcane [Fire]",bank.Player),slot(1,"Fire",bank.Pet),slot(2,"Fireball",bank.Player)}
        c:add(s.SpellBookItem,rows)
        local f=CreateAndInitFromMixin(SpellSearchNameFilterMixin,c,true)
        T.ok(f:GetIsEnabled())
        T.eq(f:GetAggregateMatchResults(),nil)
        T.ok(SpellSearchUtil.DoStringsMatch(nil,nil))
        T.same({SpellSearchUtil.DoesStringContain("Arcane [Fire]","[f")},{8,9})
        f:SetSearchParams("fire")
        local results=f:GetAggregateMatchResults()
        T.eq(#results,3)
        T.eq(results[1].name,"Fire")
        T.eq(results[1].spellBank,bank.Pet)
        T.eq(results[2].spellBookItemInfo,rows[1].spellBookItemInfo)
        T.eq(f:GetMatchTypeForSourceTypeEntry(s.SpellBookItem,1,bank.Player),m.NameMatch)
        T.eq(f:GetMatchTypeForSourceTypeEntry(s.SpellBookItem,1,bank.Pet),m.ExactMatch)
        local sorted=f:GetAggregateMatchResults(function(a,b) return a.name>b.name end)
        T.eq(sorted[1].name,"Fireball")
        local compare=f:GetDefaultResultSorter()
        T.ok(compare({name="Echo",sourceType=3,resultID=9},{name="echo",sourceType=1,resultID=1}))
        T.ok(compare({name="Echo",sourceType=1,resultID=1},{name="Echo",sourceType=1,resultID=2}))
        T.eq(f:GetMatchTypeForSourceTypeEntry(s.Trait,1),nil)
        local cached=f.resultsBySourceType
        f:SetSearchParams("FIRE")
        T.eq(f.resultsBySourceType,cached)
        f:SetSearchParams("[")
        T.eq(#f:GetAggregateMatchResults(),1)
        f:SetEnabled(false)
        T.eq(f:GetIsActive(),false)
        T.eq(f.searchString,nil)
        f:SetEnabled(true)
        f:SetSearchParams("fire")
        f:SetSearchParams("")
        T.eq(f:GetAggregateMatchResults(),nil)
    end)
    test(label.."trait exact descriptions find related entries and cache new nodes",function()
        local c,s,m=start()
        local traits=c:add(s.Trait,{{ID=8,entryIDs={11,12,13,14}}})
        local entries={
            [11]={name="Flame",description="Boosts Ember",iconElementID="art"},
            [12]={name="Ember",description="Glows"},
            [13]={name="Heat",description="A flame"},
        }
        function traits:GetEntrySubTreeInfo(id) return entries[id] end
        function traits:GetEntryDefinitionInfo(id)
            if id==14 then return {overrideName="Flame Burst",overrideIcon=33,overrideDescription=""} end
        end
        local f=CreateAndInitFromMixin(SpellSearchTextFilterMixin,c,true)
        f:SetSearchParams("flame")
        T.eq(f.searchStringExactMatchDescription,"Boosts Ember")
        local results=f:GetAggregateMatchResults()
        T.eq(#results,4)
        T.eq(results[1].icon,"art")
        T.eq(results[1].nodeID,8)
        T.eq(results[2].matchType,m.RelatedMatch)
        T.eq(results[3].matchType,m.NameMatch)
        T.eq(results[4].matchType,m.DescriptionMatch)
        T.eq(f:GetMatchTypeForSourceTypeEntry(s.Trait,8),m.ExactMatch)
        T.eq(f:GetMatchTypeForSourceTypeEntry(s.Trait,8,13),m.DescriptionMatch)
        traits.rows[9]={ID=9,entryIDs={12}}
        T.eq(f:GetMatchTypeForSourceTypeEntry(s.Trait,9),m.RelatedMatch)
        f:SetSearchParams("")
        T.eq(f.searchStringExactMatchDescription,nil)
    end)
    test(label.."known flyout entries outrank the parent name",function()
        local c,s,m,st=start()
        st.character.set({flyouts={[7]={slots={{spellID=11,name="Flame",isKnown=false},
            {spellID=12,name="Flame",isKnown=true}}}}})
        c:add(s.SpellBookItem,{slot(1,"Flame skills",0,Enum.SpellBookItemType.Flyout,7)})
        for _,mixin in ipairs({SpellSearchNameFilterMixin,SpellSearchTextFilterMixin}) do
            local f=CreateAndInitFromMixin(mixin,c,true)
            f:SetSearchParams("Flame")
            local match=f:GetAggregateMatchResults()[1]
            T.eq(match.name,"Flame")
            T.eq(match.matchType,m.ExactMatch)
        end
    end)
    test(label.."missing action bars omit passive, off-spec and uncommitted entries",function()
        local c,s,m=start()
        local kind=client=="forever" and Enum.SpellBookItemType.Flyout or Enum.SpellBookItemType.Spell
        local rows={slot(1,"First",0,kind,133),slot(2,"Second",0,kind,116),slot(3,"Passive",0),slot(4,"Off",0),
            slot(5,"Future",0,Enum.SpellBookItemType.FutureSpell)}
        rows[3].spellBookItemInfo.isPassive=true
        rows[4].spellBookItemInfo.isOffSpec=true
        c:add(s.SpellBookItem,rows)
        local status=ActionButtonUtil.ActionBarActionStatus
        if client=="forever" then
            H.stub(C_InputInterfaceStyle,"GetCurrentStyle",function() return Enum.InputDeviceInterfaceType.Mkb end)
            T.ok(InputUtil.IsMKBUIEnabled())
        end
        StanceBar.actionButtons={}
        for i=1,NUM_SPECIAL_BUTTONS do
            local button=CreateFrame("Button",nil,StanceBar)
            button:SetID(i)
            StanceBar.actionButtons[i]=button
        end
        T.eq(SpellSearchUtil.GetActionbarStatusForSpellBookItemInfo(rows[1].spellBookItemInfo),status.MissingFromAllBars)
        local f=CreateAndInitFromMixin(SpellSearchActionBarFilterMixin,c,true)
        f:SetSearchParams()
        local results=f:GetAggregateMatchResults()
        T.eq(#results,2)
        T.eq(results[1].matchType,m.NotOnActionBar)
        T.eq(results[2].matchType,m.NotOnActionBar)
        T.ok(f:GetDefaultResultSorter()({matchType=m.NotOnActionBar},{matchType=m.OnDisabledActionBar}))
        T.ok(SpellSearchUtil.IsActionBarMatchType(results[2].matchType))
        T.eq(SpellSearchUtil.GetTooltipForActionBarStatus(status.MissingFromAllBars),TALENT_BUTTON_TOOLTIP_NOT_ON_ACTION_BAR)
        local node={ID=9,entryIDs={1,2},entryIDsWithCommittedRanks={1},activeEntry={entryID=2}}
        local traits=c:add(s.Trait,{node})
        function traits:GetEntryDefinitionInfo(id) return {spellID=133,overrideName="Fire"..id,overrideIcon=id} end
        f:UpdateSearchResults()
        T.eq(f:GetMatchTypeForSourceTypeEntry(s.Trait,9),nil)
        T.eq(f:GetMatchTypeForSourceTypeEntry(s.Trait,9,2),nil)
        node.activeEntry.entryID=1
        f:UpdateSearchResults()
        T.eq(f:GetMatchTypeForSourceTypeEntry(s.Trait,9),f:GetMatchTypeForSourceTypeEntry(s.Trait,9,1))
        T.eq(SpellSearchUtil.GetActionBarStatusForTraitNode(node,133),SpellSearchUtil.GetActionbarStatusForSpell(133))
        T.eq(SpellSearchUtil.GetActionBarStatusForTraitNodeEntry(5,node,1),status.NotMissing)
    end)
    if client=="forever" then
        test(label.."PvP exact matches, spell descriptions and outfits",function()
            local c,s,m,st=start()
            local bank=Enum.SpellBookSpellBank.Player
            st.character.set({spellbook={tabs={{name="Test",spells={{id=42,description="Casts Heat"}}}}}})
            c:add(s.PvPTalent,{[8]={name="Heat",spellID=31,icon=20}})
            c:add(s.SpellBookItem,{slot(1,"Fire",bank),{slotIndex=2,spellBank=bank,templateKey="OUTFIT",name="Heat suit",icon=44}})
            local f=CreateAndInitFromMixin(SpellSearchTextFilterMixin,c,true)
            f:SetSearchParams("Heat")
            T.eq(f:GetMatchTypeForSourceTypeEntry(s.PvPTalent,8),m.ExactMatch)
            T.eq(f:GetMatchTypeForSourceTypeEntry(s.SpellBookItem,1,bank),m.DescriptionMatch)
            T.eq(f:GetMatchTypeForSourceTypeEntry(s.SpellBookItem,2,bank),m.NameMatch)
            T.eq(#f:GetAggregateMatchResults(),3)
        end)
    end
end

for _,client in ipairs({"era","forever"}) do
    local label="scrolling edit gaps: "..client.." "
    test(label.."stock multiline entry, focus, placeholder and text options",function()
        trackingClient(client)
        local f=CreateFrame("Frame",nil,UIParent,"ScrollingEditBoxTemplate")
        local box=f:GetEditBox()
        T.eq(f:GetScrollBox(),f.ScrollBox)
        T.eq(box,f.ScrollBox.EditBox)
        T.ok(box:IsMultiLine())
        T.eq(box:IsAutoFocus(),false)
        f:SetDefaultText("Search")
        T.eq(f:GetText(),"Search")
        T.eq(f:GetInputText(),"")
        f:GetScript("OnMouseDown")(f)
        T.ok(f:HasFocus())
        f:SetText("ab")
        f:SetCursorPosition(1)
        f:Insert("x")
        box:GetScript("OnEnterPressed")(box)
        T.eq(f:GetInputText(),"ax\nb")
        box:GetScript("OnEscapePressed")(box)
        T.eq(f:HasFocus(),false)
        f:ClearText()
        T.eq(f:GetText(),"Search")
        f:SetDefaultTextEnabled(false)
        f:ClearText()
        T.eq(f:GetText(),"")
        f:SetTextInsets(1,2,3,4)
        T.same({box:GetTextInsets()},{1,2,3,4})
        f:SetEnabled(false)
        T.eq(box:IsEnabled(),false)
    end)
    test(label.."custom options apply colors, letter limits and optional key handling",function()
        trackingClient(client)
        local f=Mixin(CreateFrame("Frame"),ScrollingEditBoxMixin)
        local scroll=CreateFrame("Frame",nil,f,"WowScrollBox")
        local box=CreateFrame("EventEditBox",nil,scroll)
        f.ScrollBox,scroll.EditBox=scroll,box
        box:SetMultiLine(true)
        f.fontName,f.maxLetters,f.defaultText="GameFontNormal",32,"Hint"
        f.fontColor,f.defaultFontColor=CreateColor(.2,.3,.4),CreateColor(.4,.3,.2)
        f.canInterpolateScroll=true
        f:OnLoad()
        T.eq(box:GetMaxLetters(),32)
        T.eq(f:GetText(),"Hint")
        T.same({box:GetTextColor()},{.4,77/255,.2,1})
        T.ok(scroll:CanInterpolateScroll())
        f:SetInterpolateScroll(false)
        T.eq(scroll:CanInterpolateScroll(),false)
        f:SetFocus()
        T.same({box:GetTextColor()},{.2,77/255,.4,1})
        box:GetScript("OnEnterPressed")(box)
        box:GetScript("OnEscapePressed")(box)
        T.eq(f:GetInputText(),"")
        T.ok(f:HasFocus())
    end)
    test(label.."font height, scroll padding and forwarded events",function()
        trackingClient(client)
        local f=CreateFrame("Frame",nil,UIParent,"ScrollingEditBoxTemplate")
        local box,scroll=f:GetEditBox(),f:GetScrollBox()
        f:SetFontObject("GameFontNormal")
        T.eq(scroll:GetPanExtent(),f:GetFontHeight())
        T.eq(scroll:GetPadding():GetBottom(),f:GetFontHeight()/2)
        local seen={}
        for _,name in ipairs({"OnKeyDown","OnTextChanged","OnTabPressed","OnFocusGained","OnFocusLost"}) do
            f:RegisterCallback(name,function(_,source,...) T.eq(source,box) seen[name]={...} end,f)
        end
        f:SetFocus()
        box:GetScript("OnKeyDown")(box,"A")
        box:GetScript("OnTabPressed")(box)
        box:GetScript("OnTextChanged")(box,true)
        f:ClearFocus()
        T.same(seen,{OnKeyDown={"A"},OnTabPressed={},OnTextChanged={true},OnFocusGained={},OnFocusLost={}})
    end)
    test(label.."keyboard cursor includes descenders and mouse clipping ends on release",function()
        trackingClient(client)
        local f=CreateFrame("Frame",nil,UIParent,"ScrollingEditBoxTemplate")
        local box,scroll=f:GetEditBox(),f:GetScrollBox()
        local offset,position,updated,payload=0,nil,0
        function scroll:GetFrameExtent(child) T.eq(child,box) return 200 end
        function scroll:GetVisibleExtent() return 100 end
        function scroll:GetDerivedScrollOffset() return offset end
        function scroll:FullUpdate(immediate) T.eq(immediate,ScrollBoxConstants.UpdateImmediately) updated=updated+1 end
        function scroll:ScrollToFrame(child,pct) T.eq(child,box) position=pct end
        function scroll:ScrollToEnd() position="end" end
        f:RegisterCallback("OnCursorChanged",function(_,source,...) T.eq(source,box) payload={...} end,f)
        f:SetFocus()
        local cursor=box:GetScript("OnCursorChanged")
        cursor(box,1,-95,2,10,Enum.InputContext.Mouse)
        T.eq(position,nil)
        T.same(payload,{1,-95,2,10})
        box:GetScript("OnMouseUp")(box)
        T.eq(position,.08)
        cursor(box,1,-97,2,10,Enum.InputContext.Keyboard)
        T.eq(position,.10)
        cursor(box,1,-190,2,10,Enum.InputContext.Keyboard)
        T.eq(position,"end")
        offset=70
        cursor(box,1,-25,2,10,Enum.InputContext.Keyboard)
        T.eq(position,.25)
        T.eq(updated,4)
    end)
end

for _,client in ipairs({"era","forever"}) do
    local function areaPin()
        local st=trackingClient(client)
        local map={events={}}
        function map:GetMapID() return 7 end
        function map:SetPinPosition(pin,x,y) self.position={x,y} end
        function map:TriggerEvent(...) self.events[#self.events+1]={...} end
        local provider={}
        function provider:GetBountyInfo() return nil,self.faction,self.frameType end
        local pin=CreateFrame("Frame",nil,UIParent,"AreaPOIPinTemplate")
        pin.owningMap=map
        local info={dataProvider=provider,areaPoiID=78,name="Harbor",position=CreateVector2D(.3,.4),textureIndex=4}
        st.character.set({location={poiTextureCoords={[4]={.25,.5,0,.25}}}})
        return pin,map,info
    end
    test("area pin gaps: "..client.." stock template updates area labels and replaces stale tooltips",function()
        local pin,map,info=areaPin()
        pin:OnAcquired(info)
        T.same(map.position,{.3,.4})
        T.eq(pin:GetDataProvider(),info.dataProvider)
        T.eq(pin.Texture:GetTexCoord(),.25)
        T.eq(pin:CreateSubPin("Other").pinFrameLevel,"Other")
        pin:OnMouseEnter()
        T.same(map.events[1],{"SetAreaLabel",MAP_AREA_LABEL_TYPE.POI,"Harbor"})
        pin:OnMouseLeave()
        T.same(map.events[2],{"ClearAreaLabel",MAP_AREA_LABEL_TYPE.POI})
        info.areaPoiID,info.description=79,"New destination"
        pin:OnAcquired(info)
        pin:OnMouseEnter()
        T.eq(GameTooltip:GetOwner(),pin)
        T.ok(GameTooltip:IsShown())
        T.eq(#map.events,2)
        if client=="era" then T.eq(pin.areaPoiID,79) else T.eq(pin:GetAreaPOIID(),79) end
        pin:OnMouseLeave()
        T.eq(GameTooltip:IsShown(),false)
        info.name=""
        pin:OnAcquired(info)
        pin:OnMouseEnter()
        T.eq(#map.events,3)
        T.eq(GameTooltip:IsShown(),false)
    end)
    if client=="era" then
        test("area pin gaps: era timed pins refresh in minutes and widget sets can stand alone",function()
            local pin,map,info=areaPin()
            local lines={}
            H.stub(C_AreaPoiInfo,"IsAreaPOITimed",function(id) return id==78 end)
            H.stub(C_AreaPoiInfo,"GetAreaPOITimeLeft",function() return 120 end)
            H.stub(GameTooltip,"AddLine",function(_,text) lines[#lines+1]=text end)
            pin:OnAcquired(info)
            pin:OnMouseEnter()
            T.ok(lines[#lines]:find(BONUS_OBJECTIVE_TIME_LEFT:format("2 "),1,true))
            GameTooltip:Hide()
            info.areaPoiID,info.tooltipWidgetSet=79,45
            pin:OnAcquired(info)
            pin.UpdateTooltip()
            T.ok(GameTooltip:IsShown())
            T.eq(GameTooltip:GetOwner(),pin)
            T.eq(#map.events,0)
        end)
    else
        test("area pin gaps: forever hover highlights follow bounty, atlas and map visibility",function()
            local pin,map,info=areaPin()
            local observed,legend
            EventRegistry:RegisterCallback("AreaPOIPin.MouseOver",function(_,p,shown,id,name)
                T.eq(p,pin)
                observed={shown,id,name}
            end,{})
            function pin:OnLegendPinMouseEnter() legend=true end
            function pin:OnLegendPinMouseLeave() legend=false end
            info.highlightWorldQuestsOnHover,info.highlightVignettesOnHover=true,true
            info.atlasName="dreamsurge_hub-icon"
            info.isAlwaysOnFlightmap=true
            info.factionID=13
            local provider=info.dataProvider
            provider.faction,provider.frameType=14,BountyFrameType.ActivityTracker
            pin:OnAcquired(info)
            T.eq(pin:GetHighlightType(),MapPinHighlightType.None)
            provider.faction=13
            T.eq(pin:GetHighlightType(),MapPinHighlightType.SupertrackedHighlight)
            T.same({pin.alphaFactor,pin.startAlpha,pin.endAlpha},{1,1,1})
            pin:OnMouseEnter()
            T.same(observed,{false,78,"Harbor"})
            T.eq(legend,true)
            T.same(map.events[2],{"HighlightMapPins.WorldQuests",MapPinHighlightType.DreamsurgeHighlight})
            T.same(map.events[3],{"HighlightMapPins.Vignettes",MapPinHighlightType.DreamsurgeHighlight})
            pin:OnMouseLeave()
            T.eq(legend,false)
            T.same(map.events[5],{"HighlightMapPins.WorldQuests"})
            T.same(map.events[6],{"HighlightMapPins.Vignettes"})
        end)
        test("area pin gaps: forever custom right click yields to supertracking and clears on reuse",function()
            local pin,map,info=areaPin()
            local opened=0
            H.stub(C_Map,"GetMapInfo",function() return {mapType=Enum.UIMapType.Zone} end)
            H.stub(_G,"WeeklyRewards_ShowUI",function() opened=opened+1 end)
            info.uiTextureKit="OribosGreatVault"
            pin:OnAcquired(info)
            T.eq(pin:ShouldMouseButtonBePassthrough("RightButton"),false)
            T.ok(pin:OnMouseClickAction("RightButton"))
            T.eq(opened,1)
            pin:OnMouseClickAction("LeftButton")
            T.same({C_SuperTrack.GetSuperTrackedMapPin()},{Enum.SuperTrackingMapPinType.AreaPOI,78})
            info.uiTextureKit=nil
            pin:OnAcquired(info)
            T.ok(pin:ShouldMouseButtonBePassthrough("RightButton"))
            pin:OnMouseClickAction("RightButton")
            T.eq(opened,1)
        end)
    end
    test("map tracking gaps: "..client.." acquired POI, area label and recycled texture kit",function()
        local st=trackingClient(client)
        st.character.set({location={poiTextureCoords={[4]={.25,.5,0,.25}}}})
        local events,pos={},{}
        local map={TriggerEvent=function(_,name,...) events[#events+1]={name,...} end,
            SetPinPosition=function(_,pin,x,y) pos={x,y} end}
        local m=BaseMapPoiPinMixin:CreateSubPin("Landmarks")
        T.eq(m.pinFrameLevel,"Landmarks")
        T.eq(BaseMapPoiPinMixin.pinFrameLevel,nil)
        local pin=Mixin(CreateFrame("Frame"),m)
        pin.Texture,pin.HighlightTexture,pin.owningMap=pin:CreateTexture(),pin:CreateTexture(),map
        local info={name="Inn",description="Rest",dataProvider={},position=CreateVector2D(.2,.4),textureIndex=4}
        pin:OnAcquired(info)
        T.same(pos,{.2,.4})
        T.eq(pin:GetDataProvider(),info.dataProvider)
        T.eq(pin:GetWidth(),32)
        T.eq(pin.Texture:GetWidth(),16)
        T.eq(pin.Texture:GetTexture(),"Interface/Minimap/POIIcons")
        T.eq(pin.Texture:GetTexCoord(),.25)
        pin:OnMouseEnter()
        pin:OnMouseLeave()
        T.same(events,{{"SetAreaLabel",MAP_AREA_LABEL_TYPE.POI,"Inn","Rest"},{"ClearAreaLabel",MAP_AREA_LABEL_TYPE.POI}})
        info.atlasName,info.textureKitPrefix,info.textureKit="icon","classic","new"
        pin:SetTexture(info)
        T.eq(pin.Texture:GetAtlas(),client=="era" and "classic-icon" or "new-icon")
        T.eq(pin.HighlightTexture:GetAtlas(),pin.Texture:GetAtlas())
        T.eq(pin.HighlightTexture:GetWidth(),pin:GetWidth())
        T.ok(st.clientHooks["BaseMapPoiPinMixin.OnCanvasPanChanged"])
    end)
end
test("map tracking gaps: Forever legend, tooltip and fallbacks",function()
    trackingClient("forever")
    local p=Mixin(CreateFrame("Frame"),BaseMapPoiPinMixin)
    p.poiInfo={name="",description="Landmark"}
    p.GetFallbackName=function() return "Unknown" end
    p.UseSetAreaLabel=function() return false end
    p.UseTooltip=function() return true end
    p.OnLegendPinMouseEnter=function(self) self.legend=true end
    p.OnLegendPinMouseLeave=function(self) self.legend=false end
    T.eq(p:GetBestNameAndDescription(),"Landmark")
    p.poiInfo.description=nil
    T.eq(p:GetBestNameAndDescription(),"Unknown")
    p:OnMouseEnter()
    T.ok(p.legend)
    T.eq(GameTooltip:GetOwner(),p)
    T.ok(GameTooltip:IsShown())
    p:OnMouseLeave()
    T.eq(p.legend,false)
    T.eq(GameTooltip:IsShown(),false)
    POIButtonUtil.ShowLegendGlow(p)
    local first=p.LegendGlow
    T.eq(first:GetAtlas(),"UI-QuestPoi-OuterGlow")
    POIButtonUtil.HideLegendGlow(p)
    T.eq(first:IsShown(),false)
    POIButtonUtil.ShowLegendGlow(p)
    T.eq(p.LegendGlow,first)
    T.ok(first:IsShown())
end)
test("map tracking gaps: Forever quest style and cache follow changing log and classification",function()
    local st=trackingClient("forever")
    local u=POIButtonUtil
    local q=QuestCache:Get(76)
    T.eq(q:GetQuestLogIndex(),nil)
    st.character.set({quests={{id=76,title="Collect",classification=Enum.QuestClassification.Legendary},disabled={76}}})
    T.eq(QuestCache:Get(76),q)
    T.eq(q:GetQuestLogIndex(),1)
    T.eq(q.questLogIndex,nil)
    T.eq(q.isOnMap,nil)
    T.eq(u.GetStyle(76),u.Style.QuestDisabled)
    st.character.state().quests[1].complete=true
    T.eq(u.GetStyle(76),u.Style.QuestComplete)
    T.eq(u.GetTypeFromStyle(u.Style.QuestThreat),u.Type.Quest)
    T.eq(u.GetTypeFromStyle(u.Style.Waypoint),nil)
    T.eq(u.GetTypeFromStyle(u.Style.Vignette),u.Type.Vignette)
    T.eq(q:GetQuestClassification(),Enum.QuestClassification.Legendary)
    st.character.set({quests={}})
    T.eq(q:GetQuestLogIndex(),nil)
    T.eq(u.GetStyle(76),u.Style.QuestInProgress)
end)
test("map tracking gaps: Forever campaign, chapter progression and defensive copies",function()
    local st=trackingClient("forever")
    local cs=Enum.CampaignState
    st.character.set({quests={{id=501,title="Start",campaignID=77},availableCampaigns={77},
        campaigns={[77]={state=cs.InProgress,chapterIDs={81,82},currentChapterID=82,
            info={name="Crossing",usesNormalQuestIcons=true,sortAsNormalQuest=true},failureReason={text="Pending"}}},
        chapters={[81]={complete=true,questIDs={500}},[82]={questIDs={501},info={name="Finish"}}}}})
    local c=C_CampaignInfo
    T.eq(c.GetCampaignID(501),77)
    T.ok(c.IsCampaignQuest(501))
    T.eq(c.GetCampaignID(200),0)
    T.eq(c.GetState(12345),cs.Invalid)
    T.eq(c.GetChapterIDs(12345),nil)
    T.eq(c.GetCampaignInfo(12345),nil)
    c.GetChapterIDs(77)[1]=55
    c.GetCampaignInfo(77).name="Wrong"
    c.GetAvailableCampaigns()[1]=55
    C_QuestLine.GetQuestLineQuests(82)[1]=55
    T.eq(c.GetAvailableCampaigns()[1],77)
    T.ok(c.SortAsNormalQuest(77))
    local a=CampaignCache:Get(77)
    T.eq(a.name,"Crossing")
    T.ok(a:UsesNormalQuestIcons())
    T.eq(a:GetChapterCount(),2)
    T.eq(a:GetCompletedChapterCount(),1)
    T.eq(a:GetCurrentChapterID(),82)
    T.eq(a:GetFailureReason().text,"Pending")
    T.ok(CampaignChapterCache:Get(82):IsInProgress())
    T.eq(a:IsComplete(),false)
    st.character.state().quests.chapters[82].complete=true
    st.character.state().quests.campaigns[77].state=cs.Complete
    T.eq(a:GetCompletedChapterCount(),2)
    T.ok(a:IsComplete())
    T.eq(CampaignCache:Get(77),a)
    T.ok(QuestCache:Get(501):IsCampaign())
end)
test("map tracking gaps: Forever campaign fixtures reject malformed IDs and records",function()
    local st=trackingClient("forever")
    for _,q in ipairs({{availableCampaigns={"1"}},{campaigns={[4]={state=9}}},{campaigns={[4]={chapterIDs={0}}}},
        {chapters={[7]={info=5}}},{chapters={[7]={complete="yes"}}},{chapters={bad={}}},{campaigns={[5]=1}}}) do
        T.raises(function() st.character.set({quests=q}) end,"quests.")
    end
end)
test("map tracking gaps: Forever cancels a callback while quest data is pending", function()
    W.withState(9, function(ctx)
        ctx.character({ quests = { loadFrames = { [1] = 5 } } })
        local listener = Mixin(CreateFrame("Frame"), AsyncCallbackSystemMixin)
        listener:Init(AsyncCallbackAPIType.ASYNC_QUEST)
        local calls = {}
        local cancel = listener:AddCancelableCallback(1, function() calls[#calls + 1] = "stale" end)
        listener:AddCallback(1, function(id) calls[#calls + 1] = id end)
        listener:AddCallback(2, function(id) calls[#calls + 1] = id end)
        ctx.advance(2 / 32)
        T.same(calls, { 2 })
        T.ok(cancel())
        ctx.advance(.3)
        T.same(calls, { 2, 1 })
        T.eq(listener:GetCallbacks(1), nil)
    end, FOREVER, nil, H.uiSourceDir("forever"))
end)
test("map tracking gaps: Forever load callbacks cancel, deduplicate and clear before dispatch",function()
    trackingClient("forever")
    local requests={}
    H.stub(C_QuestLog,"RequestLoadQuestByID",function(id) requests[#requests+1]=id end)
    local listener=Mixin(CreateFrame("Frame"),AsyncCallbackSystemMixin)
    listener:Init(AsyncCallbackAPIType.ASYNC_QUEST)
    local calls={}
    local function observe(id,ok)
        T.eq(listener:GetCallbacks(id),nil)
        calls[#calls+1]={id,ok}
    end
    local cancel=listener:AddCancelableCallback(42,observe)
    local done=listener:AddCancelableCallback(42,observe)
    T.ok(cancel())
    T.eq(cancel(),false)
    listener:GetScript("OnEvent")(listener,"QUEST_DATA_LOAD_RESULT",42,true)
    T.same(calls,{{42,true}})
    T.eq(done(),false)
    listener:AddCallback(50,observe)
    listener:GetScript("OnEvent")(listener,"QUEST_DATA_LOAD_RESULT",50,false)
    T.eq(listener:GetCallbacks(50),nil)
    T.same(requests,{42,50})
    T.eq(#calls,1)
end)
test("map tracking gaps: Forever map zone click and external supertracking changes",function()
    trackingClient("forever")
    local zone=false
    H.stub(C_Map,"GetMapInfo",function() return {mapType=zone and Enum.UIMapType.Zone or Enum.UIMapType.World} end)
    local p=Mixin(CreateFrame("Frame"),SuperTrackablePinMixin)
    p.SuperTrackGlow,p.SuperTrackMarker=p:CreateTexture(),p:CreateTexture()
    p.GetMap=function() return {GetMapID=function() return 77 end} end
    p.GetSuperTrackData=function() return Enum.SuperTrackingMapPinType.AreaPOI,71 end
    p:OnAcquired()
    T.ok(p:CanPropagateMouseClicks())
    T.eq(p:OnMouseClickAction("LeftButton"),nil)
    zone=true
    p:UpdateMousePropagation()
    T.eq(p:CanPropagateMouseClicks(),false)
    T.eq(p:OnMouseClickAction("RightButton"),nil)
    T.ok(p:OnMouseClickAction("LeftButton"))
    T.same({C_SuperTrack.GetSuperTrackedMapPin()},{p:GetSuperTrackData()})
    p:SuperTrack_OnShow()
    local manager={GetSuperTrackedMapPin=function() return p:GetSuperTrackData() end}
    EventRegistry:TriggerEvent("Supertracking.OnChanged",manager)
    T.ok(p:IsSuperTracked())
    T.ok(p.SuperTrackGlow:IsShown())
    T.eq(select(4,p.SuperTrackMarker:GetPoint()),-5)
    T.ok(p:OnMouseClickAction("LeftButton"))
    T.eq(C_SuperTrack.IsSuperTrackingMapPin(),false)
    p:SuperTrack_OnHide()
    manager.GetSuperTrackedMapPin=function() return nil end
    EventRegistry:TriggerEvent("Supertracking.OnChanged",manager)
    T.ok(p:IsSuperTracked())
    p:OnSuperTrackingChanged(manager)
    T.eq(p.SuperTrackMarker:IsShown(),false)
end)

test("map tracking gaps: Forever asynchronous cache delivers the quest result through the runner",function()
    T.eq(ok(9,function(ctx)
        ctx.character({quests={{id=76,title="Collect",classification=Enum.QuestClassification.Legendary}}})
        local q=QuestCache:Get(76)
        local initial=q.title
        ctx.advance(.2)
        return initial.."|"..q.title.."|"..tostring(q:IsLegendary())
    end,FOREVER),"returned [|Collect|true]")
end)
test("map tracking gaps: Forever waypoint button, placement, clearing and reusing the pin",function()
    trackingClient("forever")
    local map=CreateFrame("Frame")
    local id,events=9999999,{}
    map.GetMapID=function() return id end
    map.TriggerEvent=function(_,ev,v) events[#events+1]={ev,v} end
    local b=Mixin(CreateFrame("Button",nil,map),WorldMapTrackingPinButtonMixin)
    b.Icon,b.IconOverlay,b.ActiveTexture=b:CreateTexture(),b:CreateTexture(),b:CreateTexture()
    b:OnLoad()
    T.ok(b:IsEventRegistered("USER_WAYPOINT_UPDATED"))
    b:Refresh()
    T.eq(b:IsEnabled(),false)
    id=1411
    b:Refresh()
    T.ok(b:IsEnabled())
    b:OnClick()
    T.ok(b.ActiveTexture:IsShown())
    b:OnEvent("USER_WAYPOINT_UPDATED")
    T.eq(b.ActiveTexture:IsShown(),false)
    T.same(events,{{"WaypointLocationToggleUpdate",true},{"WaypointLocationToggleUpdate",false}})
    local p=Mixin(CreateFrame("Frame"),WaypointLocationPinMixin)
    p.Icon=p:CreateTexture()
    p:OnLoad()
    T.eq(p.index,1)
    T.ok(C_Map.SetUserWaypoint({uiMapID=id,position={x=.125,y=.75}}))
    p:OnAcquired()
    T.eq(p.Icon:GetAtlas(),"Waypoint-MapPin-Untracked")
    p:OnMouseClickAction("LeftButton")
    T.ok(C_SuperTrack.IsSuperTrackingUserWaypoint())
    p:OnAcquired()
    T.eq(p.Icon:GetAtlas(),"Waypoint-MapPin-Tracked")
    local copied
    H.stub(_G,"CopyToClipboard",function(s) copied=s end)
    p:CopySlashCommandToClipboard()
    T.eq(copied,SLASH_MAPPIN1.." 1411 12.5 75.0")
    C_Map.ClearUserWaypoint()
    T.eq(C_SuperTrack.IsSuperTrackingUserWaypoint(),false)
end)

test("map offers: Forever quest lines copy rows, distinguish display and deliver a deferred update",function()
    T.eq(ok(9,function(ctx)
        ctx.character({quests={questLines={
            {mapID=1411,info={questID=81,questLineID=55,questName="Trail"}},
            {mapID=1411,forceVisible=true,available=false,ignoreAccountCompleted=true,info={questID=82,questLineID=56}},
            {mapID=12,info={questID=83,questLineID=57}}}}})
        local c=C_QuestLine
        local result=c.GetAvailableQuestLines(1411)
        assert(#result==1 and result[1].questID==81)
        result[1].questName="Wrong"
        assert(c.GetQuestLineInfo(81).questName=="Trail")
        assert(not c.GetQuestLineInfo(81,12))
        assert(c.GetForceVisibleQuests(1411)[1]==82)
        assert(c.GetQuestLineInfo(82,1411,true)==nil)
        assert(c.QuestLineIgnoresAccountCompletedFiltering(1411,56))
        assert(not c.QuestLineIgnoresAccountCompletedFiltering(1411,55))
        local events={}
        local f=CreateFrame("Frame")
        f:RegisterEvent("QUESTLINE_UPDATE")
        f:SetScript("OnEvent",function(_,ev,needed) events[#events+1]=ev..tostring(needed) end)
        c.RequestQuestLinesForMap(1411)
        assert(#events==0)
        ctx.advance(.1)
        return table.concat(events,",")
    end,FOREVER),"returned [QUESTLINE_UPDATEfalse]")
end)
test("map offers: Forever hubs, forced entries, deduplication and map reuse",function()
    local st=trackingClient("forever")
    st.character.set({location={maps={[1411]={pois={{areaPoiID=7},{areaPoiID=19,hub={quests={81},pois={7}}}}}}},
        quests={questLines={
            {mapID=1411,forceVisible=true,classification=Enum.QuestClassification.Important,
                info={questID=81,questLineID=55,questName="Trail"}},
            {mapID=1411,available=false,forceVisible=true,info={questID=82,questLineID=56}},
            {mapID=1411,info={questID=83,questLineID=57,inProgress=true}}}}})
    local c=C_QuestHub
    T.ok(c.IsQuestCurrentlyRelatedToHub(81,19))
    T.eq(c.IsQuestCurrentlyRelatedToHub(82,19),false)
    T.ok(c.IsAreaPOICurrentlyRelatedToHub(7,19))
    T.eq(c.IsAreaPOICurrentlyRelatedToHub(7,20),false)
    T.same(C_AreaPoiInfo.GetQuestHubsForMap(1411),{19})
    local id,created=1411,{}
    local map={GetMapID=function() return id end,RegisterCallback=function() end,UnregisterCallback=function() end,
        RemoveAllPinsByTemplate=function(_,template) created[template]={} end,
        AcquirePin=function(_,template,t) created[template][t.questID or t.areaPoiID]=t end}
    local p=Mixin({},QuestOfferDataProviderMixin)
    p:OnAdded(map)
    p:RefreshAllData()
    local pins=created.QuestOfferPinTemplate
    T.eq(pins[81].pinLevel,7)
    T.eq(pins[81].questName,"Trail")
    T.eq(pins[82].dataProvider,p)
    T.eq(pins[83],nil)
    T.eq(created.QuestHubPinTemplate[19].dataProvider,p)
    T.eq(C_QuestLine.GetQuestLineInfo(81).pinLevel,nil)
    local hub={GetPoiInfo=function() return {areaPoiID=19} end}
    p:CheckQuestIsLinkedToHub(81,hub)
    T.eq(p:GetLinkedQuestHub(pins[81]),hub)
    id=999999
    p:RefreshAllData()
    T.eq(next((p:GetQuestOffers())),nil)
    T.eq(next((p:GetQuestHubs())),nil)
    T.eq(p:GetLinkedQuestHub(pins[81]),nil)
    p:OnRemoved(map)
    T.eq(p:GetMap(),nil)
end)
test("map offers: Forever rejects malformed quest lines and relation lists",function()
    local st=trackingClient("forever")
    for _,bad in ipairs({true,{{mapID=9}},{{mapID=9,info={questID=1}}},{{mapID=0,info={questID=1,questLineID=3}}},
        {{mapID=9,classification=11,info={questID=1,questLineID=3}}},
        {{mapID=9,available=1,info={questID=1,questLineID=3}}}}) do
        T.raises(function() st.character.set({quests={questLines=bad}}) end,"questLines")
    end
    T.raises(function()
        st.character.set({location={maps={[3]={pois={{areaPoiID=1,hub={quests={-2}}}}}}}})
    end,"hub")
end)

for _,client in ipairs({"era","forever"}) do
    test("map offers: "..client.." settings refresh only the subscribed provider",function()
        trackingClient(client)
        local count,events=0,{}
        local p=Mixin({},CVarMapCanvasDataProviderMixin)
        p.RefreshAllData=function() count=count+1 end
        p:Init("questPOI")
        p:OnAdded({AddDataProviderEvent=function(_,key) events[key]=true end,RemoveDataProviderEvent=function(_,key) events[key]=nil end})
        p:OnShow()
        T.ok(events.CVAR_UPDATE)
        p:SignalEvent("CVAR_UPDATE","other")
        local initial=client=="era" and 1 or 0
        T.eq(count,initial)
        p:SignalEvent("CVAR_UPDATE","questPOI")
        T.eq(count,initial+1)
        p:OnHide()
        T.eq(events.CVAR_UPDATE,nil)
        p:SignalEvent("CVAR_UPDATE","questPOI")
        T.eq(count,initial+1)
    end)
end


for _,client in ipairs({"era","forever"}) do
    local label="scroll view gaps: "..client.." "
    test(label.."padding, frame level reuse and target anchors",function()
        trackingClient(client)
        local v=CreateFromMixins(ScrollBoxViewMixin)
        v:Init()
        T.eq(v:IsInitialized(),true)
        local pad=CreateScrollBoxPadding(nil,4,5,nil,7)
        v:SetPadding(pad)
        pad:SetTop(2)
        T.eq(v:GetPadding():GetTop(),2)
        T.eq(pad:GetRight(),0)
        T.eq(pad:GetSpacing(),7)
        v:SetExtent(1)
        T.eq(v:IsExtentValid(),false)
        v:SetExtent(25)
        T.eq(v:IsExtentValid(),true)
        T.eq(v:GetFrameLevelCounter(40,3),nil)
        v:SetFrameLevelPolicy(2)
        local count=v:GetFrameLevelCounter(40,3)
        T.eq(count(),42)
        T.eq(count(),43)
        v:SetFrameLevelPolicy(3)
        T.eq(v:GetFrameLevelCounter(10,3),count)
        T.eq(count(),13)
        T.eq(count(),12)
        local target=CreateFrame("Frame")
        local box={GetScrollTarget=function() return target end}
        v:SetScrollBox(box)
        T.eq(v:GetScrollTarget():GetPoint(2),"TOPRIGHT")
        v:SetHorizontal(true)
        v:SetScrollBox(box)
        T.eq(target:GetNumPoints(),2)
        T.eq(target:GetPoint(2),"BOTTOMLEFT")
    end)
    test(label.."provider replacement detaches old list and invalidates once per sort",function()
        trackingClient(client)
        local v=CreateFromMixins(ScrollBoxListLinearViewMixin)
        v:Init(0,0,0,0,3)
        local a,b=CreateDataProvider({5,2}),CreateDataProvider({9})
        local changes,reassign=0,0
        v:RegisterCallback("OnDataChanged",function() changes=changes+1 end)
        v:RegisterCallback("OnDataProviderReassigned",function() reassign=reassign+1 end)
        v:SetElementExtent(16)
        v:SetElementInitializer("Frame",function() end)
        v:SetDataProvider(a)
        T.eq(changes,1)
        T.eq(reassign,1)
        T.eq(v:GetInvalidationReason(),1)
        T.eq(v:GetPanExtent(),19)
        v:SetMaxPanExtent(12)
        T.eq(v:GetPanExtent(),12)
        v:ClearInvalidation()
        T.eq(v:IsInvalidated(),false)
        a:SetSortComparator(function(x,y) return x<y end)
        T.eq(changes,2)
        a:Insert(1)
        T.eq(changes,3)
        T.eq(v:GetInvalidationReason(),2)
        T.eq(v:FindElementData(1),1)
        v:SetDataProvider(b)
        a:Insert(4)
        T.eq(changes,4)
        T.eq(reassign,2)
        T.eq(v:GetDataProviderSize(),1)
        v:RemoveDataProvider()
        b:Insert(11)
        T.eq(changes,5)
        T.eq(v:HasDataProvider(),false)
    end)
    test(label.."recycled rows keep custom narration and use current indices",function()
        trackingClient(client)
        local v=CreateFromMixins(ScrollBoxListViewMixin)
        local a,b={},{}
        local x,y={},{NarrationGetIndexInfo=function() return 42 end}
        v.dataProvider=CreateDataProvider({{},a,b})
        v:AssignAccessors(x,a)
        v:AssignAccessors(y,b)
        y:SetOrderIndex(1)
        x:SetOrderIndex(2)
        v.frames={x,y}
        v:SetDataRange(2,3)
        v:SortFrames()
        T.eq(v:FindFrameElementDataIndex(x),3)
        T.eq(v:FindFrame(b),y)
        T.eq(x:GetElementDataIndex(),2)
        T.eq(x:GetData(),a)
        if client=="forever" then T.same(x:NarrationGetIndexInfo(),{index=2,total=3}) end
        v:UnassignAccessors(x)
        v:UnassignAccessors(y)
        T.eq(x.GetData,nil)
        T.eq(x.NarrationGetIndexInfo,nil)
        T.eq(y:NarrationGetIndexInfo(),42)
    end)
    test(label.."public linear view exposes padding, ranges and virtualization",function()
        trackingClient(client)
        local v=CreateScrollBoxListLinearView(4,3,2,1,6)
        T.eq(v:HasBiaxalLayout(),false)
        T.eq(ScrollBoxListBiaxalViewMixin:HasBiaxalLayout(),true)
        T.eq(v:GetPadding():GetLeft(),2)
        T.eq(v:GetSpacing(),6)
        T.eq(v:IsVirtualized(),true)
        v:SetVirtualized(false)
        T.eq(v:IsVirtualized(),false)
        T.eq(ScrollBoxListMixin.IsVirtualized({GetView=function() return v end}),false)
        v:SetDataRange(3,9)
        T.eq(v:IsDataIndexWithinRange(9),true)
        T.eq(v:IsDataIndexWithinRange(2),false)
    end)
    test(label.."initialized linear list delivers the stock resize callback",function()
        local st=trackingClient(client)
        if st.installedFrom["ScrollBoxListMixin.OnSizeChanged"]=="blizzard-ui" then
            T.eq(st.installedFrom.CreateScrollBoxListLinearView,"blizzard-ui")
        end
        local box=CreateFrame("Frame",nil,UIParent,"WowScrollBoxList")
        local bar=CreateFrame("EventFrame",nil,UIParent,"WowTrimScrollBar")
        local view=CreateScrollBoxListLinearView()
        view:SetElementExtentCalculator(function() return 40 end)
        view:SetElementInitializer("Button",function() end)
        ScrollUtil.InitScrollBoxListWithScrollBar(box,bar,view)
        box:SetPoint("TOPLEFT",UIParent,"TOPLEFT")
        local sizes={}
        box:RegisterCallback("OnSizeChanged",function(_,w,h) sizes[#sizes+1]={w,h} end,box)
        box:SetSize(240,200)
        box:GetSize() -- the layout sends it
        T.same(sizes,{{240,200}})
    end)
end
for _,client in ipairs({"era","forever"}) do
    test("scroll view gaps: "..client.." bounded reverse iteration, move event and adjacent removals",function()
        trackingClient(client)
        local dp=CreateDataProvider({"a","b","c","d"})
        local seen,moved={},{}
        for i,row in dp:ReverseEnumerate(2,3) do seen[#seen+1]=i..row end
        T.same(seen,{"3c","2b"})
        dp:RegisterCallback("OnMove",function(_,...) moved={...} end,dp)
        dp:MoveElementDataToIndex("a",3)
        T.same(moved,{"a",1,3})
        dp:ReplaceAtIndex(1,"c")
        dp:RemoveAllByPredicate(function(x) return x=="c" end)
        dp:RemoveByPredicate(function(x) return x=="a" end)
        dp:InsertInternal("e")
        T.same(dp:GetCollection(),{"d","e"})
        local v=CreateFromMixins(ScrollBoxListViewMixin)
        v.dataProvider=dp
        local s=""
        for _,row in v:EnumerateDataProviderEntireRange() do s=s..row end
        for _,row in v:ReverseEnumerateDataProviderEntireRange() do s=s..row end
        T.eq(s,"deed")
    end)
    test("scroll view gaps: "..client.." template callback, lookup and cache reset",function()
        trackingClient(client)
        local v=CreateFromMixins(ScrollBoxListViewMixin)
        local init=function() end
        v:SetElementInitializer("UIPanelButtonTemplate",init)
        local key,fn=v:GetFactoryDataFromElementData({})
        T.eq(key,"UIPanelButtonTemplate")
        T.eq(fn,init)
        local cache=CreateTemplateInfoCache()
        local calls=0
        cache:SetInfoAddedCallback(function() calls=calls+1 end)
        local info=cache:GetTemplateInfo(key)
        T.ok(info)
        T.eq(cache:GetTemplateInfo(key),info)
        T.eq(calls,1)
        cache:FlushTemplateInfos()
        T.eq(next(cache:GetTemplateInfos()),nil)
        cache:GetTemplateInfo(key)
        T.eq(calls,2)
    end)
end
for _,client in ipairs({"era","forever"}) do
    test("scroll view gaps: "..client.." variable heights, spacing and last row bounds",function()
        local st=trackingClient(client)
        local v=CreateFromMixins(ScrollBoxListLinearViewMixin)
        v:Init(2,3,0,0,4)
        v:SetElementInitializer("Frame",function() end)
        v:SetElementExtentCalculator(function(_,row) return row end)
        v:SetDataProvider(CreateDataProvider({10,20,30,40}))
        local offset,visible=13,20
        local box={GetUpperPadding=function() return 2 end,GetExtentPadding=function() return 5 end,
            GetDerivedScrollOffset=function() return offset end,GetVisibleExtent=function() return visible end}
        v:RecalculateExtent(box)
        T.eq(v:GetExtent(),117)
        T.eq(v:GetExtentUntil(box,3),38)
        T.eq(v:GetDataScrollOffset(box),16)
        T.same({v:CalculateDataIndices(box)},{2,2})
        offset=97
        T.same({v:CalculateDataIndices(box)},{4,4})
        v:SetElementExtentCalculator(nil)
        v:SetElementExtent(10)
        offset=16
        v:RecalculateExtent(box)
        T.eq(v:GetExtent(),57)
        T.same({v:CalculateDataIndices(box)},{2,3})
        v:SetVirtualized(false)
        T.same({v:CalculateDataIndices(box)},{1,4})
        visible=0
        T.same({v:CalculateDataIndices(box)},{0,0})
        T.same({ScrollBoxViewUtil.CheckDataIndicesReturn(1,1000)},{1,1000})
        local path="ScrollBoxViewUtil.CheckDataIndicesReturn"
        -- Late Era failures report the callback path without private arguments.
        local expected=client=="era" and st.installedFrom[path]=="blizzard-ui" and path or "unsupported index range"
        T.raises(function() ScrollBoxViewUtil.CheckDataIndicesReturn(1,1001) end,expected)
    end)
end
for _,client in ipairs({"era","forever"}) do
    test("scroll view gaps: "..client.." bidirectional registration and interpolation compatibility",function()
        trackingClient(client)
        local function control()
            local c=CreateFromMixins(CallbackRegistryMixin)
            c:OnLoad()
            c:SetUndefinedEventsAllowed(true)
            function c:CanInterpolateScroll() return self.interpolate end
            function c:SetInterpolateScroll(value) self.interpolate=value end
            function c:SetScrollPercentage(value) self.pos=value self.moves=(self.moves or 0)+1 end
            function c:SetScrollAllowed(value) self.allowed=value end
            return c
        end
        local box,bar=control(),control()
        function box:Init(view) self.view=view end
        function box:GetVisibleExtentPercentage() return .4 end
        function box:CalculatePanExtentPercentage() return .2 end
        function bar:Init(visible,pan) self.visible,self.pan=visible,pan end
        function bar:SetVisibleExtentPercentage(p) self.visible=p end
        function bar:SetPanExtentPercentage(p) self.pan=p end
        box.interpolate=true
        ScrollUtil.InitScrollBoxWithScrollBar(box,bar,{tag=1})
        T.eq(box.interpolate,false)
        T.eq(bar.visible,.4)
        T.eq(bar.pan,.2)
        T.eq(box.view.tag,1)
        ScrollUtil.RegisterScrollBoxWithScrollBar(box,bar)
        box:TriggerEvent("OnScroll",.5,.6,.3)
        T.eq(bar.pos,.5)
        T.eq(bar.pan,.3)
        T.eq(bar.moves,1)
        bar:TriggerEvent("OnScroll",.75)
        T.eq(box.pos,.75)
        T.eq(box.moves,1)
        bar:TriggerEvent("OnAllowScrollChanged",false)
        T.eq(box.allowed,false)
        box:TriggerEvent("OnSizeChanged",100,80,.9)
        T.eq(bar.visible,.9)
    end)
end

for _,client in ipairs({"era","forever"}) do
    local prefix="intrinsic events: "..client.." "
    test(prefix.."frame visibility callbacks survive script replacement",function()
        trackingClient(client)
        local f=CreateFrame("EventFrame",nil,UIParent)
        local seen={}
        f:RegisterCallback("OnShow",function() seen[#seen+1]="show" end)
        f:RegisterCallback("OnHide",function() seen[#seen+1]="hide" end)
        f:SetScript("OnHide",function() seen[#seen+1]="own" end)
        f:Hide()
        f:Hide()
        f:Show()
        f:SetScript("OnHide",nil)
        f:Hide()
        T.same(seen,{"own","hide","show","hide"})
    end)
    test(prefix.."scroll events precede addon handlers and size changes follow",function()
        local st=trackingClient(client)
        local seen={}
        st.frames.addonTemplates.IntrinsicScrollProbe={scripts={
            {handler="OnLoad",compiled=function(f)
                f:RegisterCallback("OnVerticalScroll",function(_,n) seen[#seen+1]="scroll"..n end,f)
                f:RegisterCallback("OnSizeChanged",function(_,w,h) seen[#seen+1]=w.."x"..h end,f)
            end},
            {handler="OnVerticalScroll",compiled=function() seen[#seen+1]="own" end},
            {handler="OnSizeChanged",compiled=function() seen[#seen+1]="size" end},
        }}
        local f=CreateFrame("EventScrollFrame",nil,UIParent,"IntrinsicScrollProbe")
        f:GetScript("OnVerticalScroll")(f,17)
        f:GetScript("OnSizeChanged")(f,64,12)
        T.same(seen,{"scroll17","own","size","64x12"})
        f:SetScript("OnVerticalScroll",function() seen[#seen+1]="new" end)
        f:GetScript("OnVerticalScroll")(f,2)
        T.eq(seen[5],"scroll2")
        T.eq(seen[6],"new")
    end)
    test(prefix.."scroll mixin preserves wheel and range payloads",function()
        trackingClient(client)
        local f=CreateFromMixins(EventScrollFrameMixin)
        f:OnLoad_Intrinsic()
        local seen={}
        for _,event in ipairs({"OnMouseWheel","OnScrollRangeChanged","OnHorizontalScroll"}) do
            f:RegisterCallback(event,function(_,...) seen[event]={...} end,f)
        end
        f:OnMouseWheel_Intrinsic(-1,7)
        f:OnScrollRangeChanged_Intrinsic(5,21)
        f:OnHorizontalScroll_Intrinsic(3)
        T.same(seen,{OnMouseWheel={-1},OnScrollRangeChanged={5,21},OnHorizontalScroll={3}})
    end)
    test(prefix.."button and edit box retain native methods and callback payloads",function()
        trackingClient(client)
        local b=CreateFrame("EventButton",nil,UIParent)
        local e=CreateFrame("EventEditBox",nil,UIParent)
        local click,changed
        b:RegisterCallback("OnClick",function(_,key,down) click={key,down} end,b)
        b:GetScript("OnClick")(b,"LeftButton",false)
        T.same(click,{"LeftButton",false})
        e:RegisterCallback("OnTextChanged",function(_,box,user) changed={box,user} end,e)
        e:SetText("value")
        e:GetScript("OnTextChanged")(e,true)
        T.eq(changed[1],e)
        T.eq(changed[2],true)
        T.eq(e:GetInputText(),"value")
    end)
end
for _,client in ipairs({"era","forever"}) do
    test("intrinsic events: "..client.." size and scroll setters dispatch only actual changes",function()
        trackingClient(client)
        local f=CreateFrame("EventScrollFrame",nil,UIParent)
        local child=CreateFrame("Frame",nil,f)
        child:SetSize(300,400)
        f:SetScrollChild(child)
        local seen={}
        for _,event in ipairs({"OnSizeChanged","OnHorizontalScroll","OnVerticalScroll"}) do
            f:RegisterCallback(event,function(_,...) seen[#seen+1]={event,...} end,f)
        end
        f:SetSize(120,60)
        f:SetSize(120,60)
        f:SetWidth(110)
        f:SetHeight(70)
        f:SetVerticalScroll(17)
        f:SetVerticalScroll(17)
        f:SetHorizontalScroll(9)
        T.same(seen,{{"OnSizeChanged",120,60},{"OnSizeChanged",110,60},{"OnSizeChanged",110,70},
            {"OnVerticalScroll",17},{"OnHorizontalScroll",9}})
    end)
end
test("intrinsic events: addon XML creates interactive controls at level 9 only",function()
    local xml=H.xmlModule()
    local tree=xml.parse([[
        <Ui>
            <EventButton name="SampleEventButton"/>
            <Frame name="SampleEventParent"><Frames>
                <EventEditBox parentKey="Input"/>
                <EventScrollFrame parentKey="Pane"/>
            </Frames></Frame>
        </Ui>]])
    local legacy=xml.items(tree,false)
    T.eq(#legacy,1)
    T.eq(#legacy[1].def.children,0)
    for _,client in ipairs({"era","forever"}) do
        trackingClient(client)
        for _,item in ipairs(xml.items(tree,true)) do H.xmlWidget(item.def) end
        local box=SampleEventParent.Input
        T.ok(SampleEventButton:IsObjectType("Button"))
        T.ok(SampleEventParent.Pane:IsObjectType("ScrollFrame"))
        T.ok(box:IsObjectType("EditBox"))
        local gained
        box:RegisterCallback("OnEditFocusGained",function(_,self) gained=self end,box)
        box:SetFocus()
        T.eq(gained,box)
        box:ClearFocus()
    end
end)

for _,client in ipairs({"era","forever"}) do
    local prefix="plate driver gaps: "..client.." "
    test(prefix.."raid targets suppress rarity and widgets hide both icons",function()
        trackingClient(client)
        local k=NamePlateConstants
        SetCVarBitfield(k.INFO_DISPLAY_CVAR,Enum.NamePlateInfoDisplay.RarityIcon,true)
        local f=Mixin(CreateFrame("Frame"),NamePlateClassificationFrameMixin)
        f.classificationIndicator=f:CreateTexture()
        f:OnLoad()
        f:SetOptions({showClassificationIndicator=true})
        f:SetExplicitValues({classification="rareelite"})
        f:SetUnit("target")
        T.eq(f.classificationAtlasElement,"nameplates-icon-elite-silver")
        T.ok(f:IsShown())
        f:SetRaidTargetIndex(2)
        T.eq(f:IsShown(),false)
        f:SetRaidTargetIndex(nil)
        f:SetWidgetsOnlyMode(true)
        T.eq(f:IsShown(),false)
        f:SetWidgetsOnlyMode(false)
        T.ok(f:IsShown())
        SetCVarBitfield(k.INFO_DISPLAY_CVAR,Enum.NamePlateInfoDisplay.RarityIcon,false)
        f:OnInfoDisplayCVarChanged()
        T.eq(f:IsShown(),false)
        f:SetUnit(nil)
        T.eq(f:IsEventRegistered("UNIT_CLASSIFICATION_CHANGED"),false)
        local r=Mixin(CreateFrame("Frame"),NamePlateRaidTargetMixin)
        r.RaidTargetIcon=r:CreateTexture()
        r:SetRaidTargetIndex(4)
        T.ok(r:IsShown())
        r:SetWidgetsOnlyMode(true)
        T.eq(r:IsShown(),false)
        r:SetShowOnlyName(true)
        T.ok(r:IsShown())
        r:SetRaidTargetIndex(nil)
        T.eq(r:IsShown(),false)
    end)
    test(prefix.."script plates shadow native units until unregistered",function()
        local st=trackingClient(client)
        st.character.set({nameplates={{name="Wolf",guid="Creature-0-0-0-0-1-0000000001"}}})
        local d=CreateFromMixins(NamePlateDriverMixin)
        d.scriptNamePlates={}
        local native=C_NamePlate.GetNamePlateForUnit("nameplate1")
        T.eq(d:GetNamePlateForUnit("nameplate1"),native)
        local f=CreateFrame("Frame")
        d:OnEvent("FORBIDDEN_NAME_PLATE_CREATED",f)
        T.eq(f:GetUnitFrameTemplate(),"ForbiddenNamePlateUnitFrameTemplate")
        d:RegisterScriptNamePlate(f,"nameplate1")
        T.ok(d:IsScriptNamePlateRegistered("nameplate1"))
        T.eq(d:GetNamePlateForUnit("nameplate1"),f)
        local seen={}
        d:ForEachNamePlate(function(plate) seen[plate]=true end)
        T.ok(seen[native] and seen[f])
        d:UnregisterScriptNamePlate("nameplate1")
        T.eq(d:GetNamePlateForUnit("nameplate1"),native)
    end)
    test(prefix.."class bars follow the player plate and clear when absent",function()
        trackingClient(client)
        local d=CreateFromMixins(NamePlateDriverMixin)
        d.scriptNamePlates={}
        local f=CreateFrame("Frame")
        local health=CreateFrame("Frame",nil,f)
        f.UnitFrame={HealthBarsContainer=health}
        d:RegisterScriptNamePlate(f,"player")
        local mana,alt,mechanic=CreateFrame("Frame"),CreateFrame("Frame"),CreateFrame("Frame")
        mechanic.paddingOverride=-8
        d:SetClassNameplateManaBar(mana)
        d:SetClassNameplateAlternatePowerBar(alt)
        d:SetClassNameplateBar(mechanic)
        T.eq(d:GetClassNameplateBar(),mechanic)
        T.eq(select(2,mana:GetPoint()),health)
        T.eq(select(2,alt:GetPoint()),mana)
        T.eq(select(2,mechanic:GetPoint()),alt)
        T.eq(select(5,mechanic:GetPoint()),-8)
        d:UnregisterScriptNamePlate("player")
        d:OnTargetChanged()
        T.eq(mechanic:IsShown(),false)
        T.eq(mana:IsShown(),false)
        T.eq(alt:IsShown(),false)
    end)
    test(prefix.."size overrides and classic style use the live settings",function()
        trackingClient(client)
        local d=CreateFromMixins(NamePlateDriverMixin)
        d.scriptNamePlates={}
        local k,e=NamePlateConstants,Enum.NamePlateStyle
        SetCVar(k.SIZE_CVAR,Enum.NamePlateSize.Small)
        SetCVar(k.STYLE_CVAR,e.Classic)
        T.eq(d:GetNamePlateScale(e.Classic).horizontal,.8)
        T.eq(d:GetNamePlateScale(e.Modern).horizontal,.75)
        d:SetBaseNamePlateSize(123,42)
        T.same({C_NamePlate.GetNamePlateSize()},{123,42})
        T.ok(NamePlateSetupOptions.useClassicHealthBar)
        T.eq(NamePlateSetupOptions.castBarHeight,k.CLASSIC_CAST_BAR_HEIGHT*.8)
        SetCVar(k.STYLE_CVAR,e.Block)
        d:SetBaseNamePlateSize(nil,nil)
        local s=d:GetNamePlateScale(e.Block)
        T.eq(NamePlateSetupOptions.useClassicHealthBar,false)
        T.eq(NamePlateSetupOptions.castBarHeight,k.LARGE_CAST_BAR_HEIGHT*s.vertical)
        local w,h=C_NamePlate.GetNamePlateSize()
        T.eq(w,(k.NAME_PLATE_WIDTH or k.NAMEPLATE_WIDTH)*.75)
        T.eq(h,k.AURA_ITEM_HEIGHT*.75*tonumber(GetCVar(k.AURA_SCALE_CVAR))+tonumber(GetCVar(k.DEBUFF_PADDING_CVAR))+
            k.LARGE_HEALTH_BAR_HEIGHT*.8+k.LARGE_CAST_BAR_HEIGHT*.8)
    end)
end
for _,client in ipairs({"era","forever"}) do
    local prefix="plate driver gaps: "..client.." "
    test(prefix.."slot reuse emits removal before addition without recreating a frame",function()
        local st=trackingClient(client)
        local a={name="Boar",guid="Creature-0-0-0-0-1-0000000001"}
        local b={name="Wolf",guid="Creature-0-0-0-0-2-0000000002"}
        local function change(rows)
            local out={}
            for _,event in ipairs(st.character.set({nameplates=rows})) do
                if event[1]=="NAME_PLATE_CREATED" then out[#out+1]="created"
                else out[#out+1]=event[1].." "..event[2] end
            end
            return out
        end
        T.same(change({a,b}),{"created","NAME_PLATE_UNIT_ADDED nameplate1","created","NAME_PLATE_UNIT_ADDED nameplate2"})
        local frame=C_NamePlate.GetNamePlateForUnit("nameplate1")
        T.same(change({b,a}),{"NAME_PLATE_UNIT_REMOVED nameplate1","NAME_PLATE_UNIT_REMOVED nameplate2",
            "NAME_PLATE_UNIT_ADDED nameplate1","NAME_PLATE_UNIT_ADDED nameplate2"})
        T.eq(C_NamePlate.GetNamePlateForUnit("nameplate1"),frame)
        T.eq(UnitName(frame:GetUnit()),"Wolf")
        T.same(change({b,a}),{})
        T.same(change({b}),{"NAME_PLATE_UNIT_REMOVED nameplate2"})
        T.same(change({b,a}),{"NAME_PLATE_UNIT_ADDED nameplate2"})
    end)
    test(prefix.."stock driver acquires a player plate and releases its pooled unit frame",function()
        trackingClient(client)
        local d=NamePlateDriverFrame
        local plate=Mixin(CreateFrame("Frame"),NamePlateScriptBaseMixin)
        d:OnNamePlateCreated(plate)
        d:RegisterScriptNamePlate(plate,"player")
        d:OnEvent("NAME_PLATE_UNIT_ADDED","player")
        local frame=plate.UnitFrame
        T.eq(frame:GetNamePlateFrame(),plate)
        T.eq(frame.unit,"player")
        T.eq(plate:GetUnit(),"player")
        T.eq(d.pools:GetNumActive(),1)
        d:OnEvent("NAME_PLATE_UNIT_REMOVED","player")
        T.eq(rawget(plate,"UnitFrame"),nil)
        T.eq(plate:GetUnit(),nil)
        T.eq(d.pools:GetNumActive(),0)
        T.eq(frame:IsEventRegistered("UNIT_AURA"),false)
        d:UnregisterScriptNamePlate("player")
    end)
end
for _,client in ipairs({"era","forever"}) do
    test("plate driver gaps: "..client.." native plate frames follow token changes and release on reset",function()
        local st=trackingClient(client)
        local d=NamePlateDriverFrame
        st.character.set({nameplates={{name="Wolf",hostile=true},{name="Boar",hostile=true}}})
        local first,second=unpack(C_NamePlate.GetNamePlates())
        T.eq(d.pools:GetNumActive(),2)
        T.eq(first.UnitFrame:GetNamePlateFrame(),first)
        T.eq(first.UnitFrame.unit,"nameplate1")
        T.eq(second.UnitFrame.unit,"nameplate2")
        local old=second.UnitFrame
        st.character.set({nameplates={{name="Owl",hostile=true}}})
        T.eq(d.pools:GetNumActive(),1)
        T.eq(first.UnitFrame:GetNamePlateFrame(),first)
        T.eq(UnitName(first.UnitFrame.unit),"Owl")
        T.eq(second:GetUnit(),nil)
        T.eq(second:IsShown(),false)
        T.eq(rawget(second,"UnitFrame"),nil)
        if first.UnitFrame~=old then T.eq(old:IsEventRegistered("UNIT_AURA"),false) end
        st.character.set({reset=true})
        T.eq(d.pools:GetNumActive(),0)
        T.eq(first:IsShown(),false)
    end)
end
test("plate driver gaps: Forever level border follows focus and target on a pooled frame",function()
    local st=trackingClient("forever")
    st.character.set({nameplates={{name="Wolf"}}})
    local level=C_NamePlate.GetNamePlateForUnit("nameplate1").UnitFrame.PlayerLevelDiffFrame
    T.eq(level:GetNumPoints(),2)
    T.eq(select(4,level:GetPoint()),5)
    T.eq(level.selectedBorder:GetAtlas(),"ui-hud-nameplates-levelindicator-rectangle-selected")
    level:SetIsFocus(true)
    T.ok(level.selectedBorder:IsShown())
    level:SetIsTarget(true)
    level:SetIsFocus(false)
    T.ok(level.selectedBorder:IsShown())
    level:SetIsTarget(false)
    T.eq(level.selectedBorder:IsShown(),false)
    T.eq(level:ShouldDisplay(nil),false)
    T.eq(level:ShouldDisplay("nameplate1"),true)
    T.eq(level:GetDifficultyColor(2),FAIR_DIFFICULTY_COLOR)
    T.eq(level:GetDifficultyColor(3),DIFFICULT_DIFFICULTY_COLOR)
end)
for _,client in ipairs({"era","forever"}) do
    test("plate driver gaps: "..client.." border updates align the sides and preserve an optional top",function()
        trackingClient(client)
        local b=Mixin(CreateFrame("Frame"),NamePlateBorderTemplateMixin)
        b.Top,b.Bottom,b.Left,b.Right=b:CreateTexture(),b:CreateTexture(),b:CreateTexture(),b:CreateTexture()
        b.Textures={b.Top,b.Bottom,b.Left,b.Right}
        b:SetVertexColor(.5,.6,.7,1)
        T.eq(b.Right:GetVertexColor(),128/255)
        b:SetUnderlineColor(.1,.2,.3,.8)
        T.eq(select(4,b.Top:GetVertexColor()),0)
        T.eq(select(4,b.Bottom:GetVertexColor()),.8)
        b:SetBorderSizes(3,1,5,1)
        b:UpdateSizes()
        local function pixels(region,value)
            if client=="era" then return PixelUtil.GetNearestPixelSize(value,region:GetEffectiveScale(),1) end
            return value
        end
        T.eq(b.Left:GetWidth(),pixels(b.Left,3))
        T.eq(b.Bottom:GetHeight(),pixels(b.Bottom,3))
        T.eq(select(5,b.Left:GetPoint()),pixels(b.Left,5))
        T.eq(select(5,b.Right:GetPoint(2)),pixels(b.Right,-3))
    end)
end
local function foreverModel()
    local st=uisClient("forever",H.uiSourceDir("forever"))
    st.onUIFailure=function(path) error(path) end
    local m=Mixin(CreateFrame("PlayerModel"),ModelFrameMixin)
    m.controlFrame=CreateFrame("Frame")
    m:OnLoad(.8,.2,.5)
    return m
end
test("model controls: Forever rotation, held controls and callbacks",function()
    local m=foreverModel()
    T.eq(m.rotation,.5)
    T.ok(m:IsEventRegistered("UI_SCALE_CHANGED"))
    m:ApplyRotation(1,false)
    T.eq(m.calls.SetRotation[2],false)
    m:ApplyRotation(0)
    T.eq(m.calls.SetRotation[2],true)
    local x=10
    H.stub(_G,"GetCursorPosition",function() return x,20 end)
    local down,up
    function m:PostMouseDown(button) down=button end
    function m:PostMouseUp(button) up=button end
    m:OnMouseDown("LeftButton")
    x=12
    m:OnUpdate(.1)
    T.eq(m.rotation,2*MODELFRAME_DRAG_ROTATION_CONSTANT)
    m:OnMouseUp("LeftButton")
    T.eq(down,"LeftButton")
    T.eq(up,down)
    local b=CreateFrame("Button")
    b:SetButtonState("PUSHED")
    m:UpdateRotation(b,b,.5,1)
    T.ok(math.abs(m.rotation-2*MODELFRAME_DRAG_ROTATION_CONSTANT-math.pi)<1e-8)
    m:OnMouseWheel(100)
    T.eq(m.zoomLevel,.8)
    m:ResetModel()
    T.eq(m.zoomLevel,.2)
    T.eq(m.rotation,.5)
end)
test("model controls: Forever alternate form pan, overlay ownership and hide",function()
    local m=foreverModel()
    local x,y=0,0
    H.stub(_G,"GetCursorPosition",function() return x,y end)
    H.stub(_G,"UnitRace",function() return "Worgen","Worgen" end)
    H.stub(_G,"UnitSex",function() return 2 end)
    H.stub(C_PlayerInfo,"GetAlternateFormInfo",function() return true,true end)
    local a,b=CreateFrame("Frame"),CreateFrame("Frame")
    m:StartPanning(a)
    m:StartPanning(b)
    T.eq(a.model,nil)
    T.eq(b.model,m)
    x,y=5000,5000
    m:OnUpdate(0)
    local scale=UIParent:GetEffectiveScale()*m:GetModelScale()
    T.same({m:GetPosition()},{0,.4*scale,1.3*scale})
    m:OnLeave()
    T.ok(m.controlFrame:IsShown())
    m:OnHide()
    T.eq(m.panning,false)
    T.eq(b:IsShown(),false)
    T.eq(m.controlFrame:IsShown(),false)
    m:OnMouseDown("RightButton")
    T.ok(m.panning)
    m:OnMouseUp("RightButton")
    T.eq(m.panning,false)
end)
for _,client in ipairs({"era","forever"}) do
    local function camera()
        local st=uisClient(client,H.uiSourceDir(client))
        st.onUIFailure=function(path) error(path) end
        local scene=CreateFrame("ModelScene")
        scene:SetSize(300,400)
        function scene:IsLeftMouseButtonDown() return false end
        function scene:IsRightMouseButtonDown() return false end
        local c=CameraRegistry:CreateCameraByType("OrbitCamera")
        T.ok(c)
        c:SetOwningScene(scene)
        return c,scene
    end
    local function info()
        return {target=CreateVector3D(1,2,3),zoomedTargetOffset=CreateVector3D(0,0,2),
            yaw=0,pitch=0,roll=0,zoomedYawOffset=0,zoomedPitchOffset=0,zoomedRollOffset=0,
            minZoomDistance=4,maxZoomDistance=12,zoomDistance=8,flags=0}
    end
    test("orbit controls: "..client.." spline dimensions, segments and reset",function()
        local st=uisClient(client,H.uiSourceDir(client))
        st.onUIFailure=function(path) error(path) end
        for n=1,4 do
            local s=CreateCatmullRomSpline(n)
            T.eq(s:GetNumDimensions(),n)
            s:AddPoint(unpack({0,1,2,3},1,n))
            T.eq(s:CalculatePointOnGlobalCurve(0),nil)
            s:AddPoint(unpack({2,3,4,5},1,n))
            s:AddPoint(unpack({4,5,6,7},1,n))
            T.eq(s:GetNumPoints(),3)
            T.same({s:CalculatePointOnGlobalCurve(.25)},{unpack({.875,1.875,2.875,3.875},1,n)})
            T.eq(s:CalculatePointOnGlobalCurve(1),4)
            T.eq(s:GetPoint(3),4)
            s:ClearPoints()
            T.eq(s:GetNumPoints(),0)
        end
    end)
    test("orbit controls: "..client.." registry isolation, attachment and input modes",function()
        local c,scene=camera()
        T.eq(c:GetCameraType(),"OrbitCamera")
        T.eq(c:GetZoomDistance(),8)
        T.eq(c:GetDerivedZoomDistance(),8)
        T.same({c:GetDerivedTarget()},{0,0,.25})
        T.eq(CameraRegistry:CreateCameraByType("unknown"),nil)
        local other=CameraRegistry:CreateCameraByType("OrbitCamera")
        T.ok(c~=other)
        c:OnMouseWheel(10)
        T.eq(c:GetZoomDistance(),6)
        c:SetOwningScene(scene)
        T.eq(c:GetZoomDistance(),6)
        c:SetLeftMouseButtonYMode(ORBIT_CAMERA_MOUSE_MODE_PITCH_ROTATION,true)
        c:AdjustYaw(2,3,.25)
        T.eq(c:GetPitch(),.75)
        T.eq(c:GetYaw(),math.pi-.5)
        T.same({c:GetLeftYMouseButtonYMode()},{2,true})
        local old
        function c:OnRemoved() old=self:GetOwningScene() end
        c:SetOwningScene(nil)
        T.eq(old,scene)
        T.eq(c:GetOwningScene(),nil)
    end)
    test("orbit controls: "..client.." pan tracks scene dimensions and zoom, target shifts follow axes",function()
        local c,scene=camera()
        c:ApplyFromModelSceneCameraInfo(info(),1,1)
        c:HandleMouseMovement(ORBIT_CAMERA_MOUSE_MODE_TARGET_HORIZONTAL,2,true)
        c:HandleMouseMovement(ORBIT_CAMERA_MOUSE_MODE_TARGET_VERTICAL,1,true)
        T.same({c:GetTarget()},{1,0,4})
        c:HandleMouseMovement(ORBIT_CAMERA_MOUSE_PAN_HORIZONTAL,50,false)
        c:HandleMouseMovement(ORBIT_CAMERA_MOUSE_PAN_VERTICAL,100,false)
        c:SynchronizeCamera()
        local zoom=8-1/512
        T.same({c:GetPosition()},{-7,-.1*zoom,5+.2*zoom})
        scene:SetSize(0,0)
        c:ApplyFromModelSceneCameraInfo(info(),1,1)
        c:HandleMouseMovement(ORBIT_CAMERA_MOUSE_PAN_VERTICAL,1,false)
        c:SynchronizeCamera()
        T.same({c:GetPosition()},{-7,2,4+zoom})
        c:SetMaxZoomDistance(4)
        T.eq(c:GetZoomAvailable(),false)
        T.eq(c:GetZoomDistance(),4)
    end)
    test("orbit controls: "..client.." applied pose, light, interpolation and scene delta",function()
        local c,scene=camera()
        c:ApplyFromModelSceneCameraInfo(info(),1,1)
        T.same({scene:GetCameraPosition()},{-7,2,4})
        c:SetAlignLightToOrbitDelta(true)
        c:OnUpdate(1/60)
        T.same({scene:GetLightDirection()},{scene:GetCameraForward()})
        c:SetYaw(1)
        c:SetYawInterpolationAmount(.25)
        c:UpdateInterpolationTargets(1/60)
        T.eq(c:GetInterpolatedOrientation(),.25)
        c:SnapAllInterpolatedValues()
        T.eq(c:GetInterpolatedOrientation(),1)
        c:SetTarget(5,6,7)
        c:SetZoomPercent(.75)
        local nextInfo=info()
        nextInfo.target=CreateVector3D(0,0,0)
        nextInfo.yaw=2
        nextInfo.zoomDistance=6
        c:ApplyFromModelSceneCameraInfo(nextInfo,1,2)
        T.eq(c:GetYaw(),3)
        T.eq(c:GetZoomDistance(),8)
        T.same({c:GetTarget()},{4,4,4})
        c:SetAlignLightToOrbitDelta(false)
        T.eq(c:ShouldAlignLightToOrbitDelta(),false)
    end)
end
for _,client in ipairs({"era","forever"}) do
    test("orbit controls: "..client.." cursor movement applies once across frame readers",function()
        local st=uisClient(client,H.uiSourceDir(client),{start=1,frameStep=.125})
        st.onUIFailure=function(path) error(path) end
        st.character.set({input={pointer={120,130}}})
        st.advance(.125)
        local c=CameraRegistry:CreateCameraByType("OrbitCamera")
        local scene=CreateFrame("ModelScene")
        function scene:IsLeftMouseButtonDown() return true end
        function scene:IsRightMouseButtonDown() return false end
        c:SetOwningScene(scene)
        c:ApplyFromModelSceneCameraInfo({target=CreateVector3D(0,0,0),zoomedTargetOffset=CreateVector3D(0,0,0),
            yaw=0,pitch=0,roll=0,zoomedYawOffset=0,zoomedPitchOffset=0,zoomedRollOffset=0,
            minZoomDistance=2,maxZoomDistance=4,zoomDistance=2,flags=0},1,1)
        local moves={}
        scene:SetScript("OnUpdate",function(_,dt)
            moves[#moves+1]={GetCursorDelta()}
            c:OnUpdate(dt)
        end)
        st.character.set({input={pointer={132,126}}})
        T.same({GetCursorDelta()},{12,-4})
        local _,err=st.advance(.25)
        T.eq(err,nil)
        T.same(moves,{{12,-4},{0,0}})
        T.ok(math.abs(c:GetYaw()+12*.008/UIParent:GetEffectiveScale())<1e-8)
        H.moveCursor(nil,100,100)
        local x,y=GetCursorPosition()
        T.same({GetCursorDelta()},{x-132,y-126})
        st.character.set({reset=true})
        T.same({GetCursorDelta()},{0,0})
    end)
end
for _,client in ipairs({"era","forever"}) do
    local function talentFrame()
        local st=uisClient(client,H.uiSourceDir(client),{start=1,frameStep=.125})
        st.onUIFailure=function(path) error(path) end
        st.character.set({traits={configs={[4]={ID=4,treeIDs={7},systemID=8,nodes={
            [9]={ID=9,ranksPurchased=1,isVisible=false,entryIDs={11},maxRanks=3,costs={{ID=2,amount=3}}}},
            currencies={[7]={{traitCurrencyID=2,quantity=5}}},subTrees={[6]={ID=6}}}},
            trees={[7]={nodes={9},info={rootNodeID=9,minZoom=1,maxZoom=2}}},
            entries={[11]={definitionID=12}},definitions={[12]={spellID=456}}}})
        local f=CreateFrame("Frame",nil,UIParent,"TalentFrameBaseTemplate")
        f:SetSize(400,300)
        f:SetPoint("CENTER")
        f:SetConfigIDBySystemID(8)
        T.eq(f:GetConfigID(),4)
        T.eq(f:GetTalentTreeID(),7)
        return f,st
    end
    test("talent frame gaps: "..client.." node updates invalidate only affected caches",function()
        local f,st=talentFrame()
        local node=f:GetAndCacheNodeInfo(9)
        local entry=f:GetAndCacheEntryInfo(11)
        T.eq(node.ranksPurchased,1)
        T.eq(f:GetAndCacheDefinitionInfo(entry.definitionID).spellID,456)
        T.eq(f:GetAndCacheSubTreeInfo(6).ID,6)
        local count=0
        local b={UpdateNodeInfo=function() count=count+1 end}
        f:OnButtonNodeIDSet(b,nil,9)
        T.eq(f:GetRootTalentButton(),b)
        f:OnEvent("TRAIT_NODE_CHANGED_PARTIAL",9,{isAvailable=false,ranksPurchased=2})
        T.eq(node.ranksPurchased,2)
        T.eq(node.isAvailable,false)
        f:OnEvent("TRAIT_NODE_CHANGED",9)
        f:OnEvent("TRAIT_NODE_CHANGED_PARTIAL",9,{ranksPurchased=3})
        T.eq(node.ranksPurchased,2)
        T.eq(count,1)
        T.ok(f:IsNodeInfoCacheDirty(9))
        f:ForceNodeInfoUpdate(9)
        T.eq(count,2)
        T.eq(f:GetAndCacheNodeInfo(9).ranksPurchased,1)
        T.eq(f:GetAndCacheEntryInfo(11),entry)
        f:OnEvent("TRAIT_NODE_ENTRY_UPDATED",11)
        local _,err=st.advance(.125)
        T.eq(err,nil)
        T.eq(f.entryInfoCache[11],nil)
        T.eq(f:GetScript("OnUpdate"),nil)
    end)
    test("talent frame gaps: "..client.." currencies, listener ownership and deferred tree refresh",function()
        local f=talentFrame()
        T.ok(f:CanAfford(f:GetNodeCost(9)))
        T.eq(f:CanAfford({{ID=2,amount=6}}),false)
        T.eq(f:CanAfford({{ID=99,amount=1}}),false)
        f:SetTreeCurrencyDisplayTextCallback(function(v,w,h) return v.traitCurrencyID.."/"..w.."/"..h end)
        T.eq(f:GetTreeCurrencyDisplayText(2,20,30),"2/20/30")
        T.eq(f:GetTreeCurrencyTextByIndex(1,20,30),"5 2/20/30")
        local seen={}
        f:RegisterCallback("TalentButtonNodeUpdated",function(_,id) seen[#seen+1]=id end,seen)
        f:RegisterNodeForUpdateInfoEvent(9)
        f:OnButtonUpdateNodeInfo(9)
        f:DeregisterNodeForUpdateInfoEvent(9)
        f:OnButtonUpdateNodeInfo(9)
        T.same(seen,{9})
        f:Hide()
        f:SetConfigID(4,true)
        T.ok(f:IsTreeDirty())
        f:Show()
        T.ok(not f:IsTreeDirty())
        f:SetConfigID(999)
        T.eq(f:GetConfigID(),4)
    end)
    test("talent frame gaps: "..client.." pan and zoom limits use scaled tree extents",function()
        local f=talentFrame()
        f.ButtonsParent:SetSize(400,300)
        f:SetZoomLevel(4)
        T.eq(f:GetZoomLevel(),2)
        local w,h=f:GetPanExtents()
        T.ok(w>0 and h>0)
        f:SetBasePanOffset(4,6)
        f:SetPanOffset(-10,10000)
        T.same({f:GetPanOffset()},{4,h+6})
        f:SetEdgePanningEnabled(true)
        T.ok(f:IsEdgePanningEnabled())
        f.ButtonsParent:StartPanning()
        T.ok(f:IsPanning())
        f.ButtonsParent:StopPanning()
        T.ok(not f:IsPanning())
        f:AdjustZoomLevel(-8)
        T.same({f:GetPanOffset()},{4,6})
    end)
    test("talent frame gaps: "..client.." public pool proxy returns one result and resets once per new object",function()
        local st=uisClient(client,H.uiSourceDir(client))
        local c=CreateFramePoolCollection()
        local resets={}
        local function reset(_,b,new) resets[#resets+1]=not not new end
        local p,fresh=c:GetOrCreatePool("BUTTON",UIParent,"TalentButtonCircleTemplate",reset)
        T.eq(fresh,nil)
        local b=p:Acquire()
        T.same(resets,{true})
        p:Release(b)
        local other,created=c:GetOrCreatePool("BUTTON",UIParent,"TalentButtonCircleTemplate",reset)
        T.eq(other,p)
        T.eq(created,nil)
        T.eq(other:Acquire(),b)
        T.same(resets,{true,false})
    end)
    test("talent frame gaps: "..client.." pooled button retains ownership and releases node references",function()
        local f,st=talentFrame()
        local t=st.character.state().traits
        t.configs[4].nodes[9]={ID=9,type=Enum.TraitNodeType.Single,isVisible=true,isAvailable=true,
            meetsEdgeRequirements=true,canPurchaseRank=true,canRefundRank=true,ranksPurchased=1,activeRank=1,
            currentRank=1,maxRanks=2,activeEntry={entryID=11,rank=1},entryIDs={11},flags=0,ranksIncreased=0,
            posX=120,posY=10,visibleEdges={}}
        t.entries[11]={type=Enum.TraitNodeEntryType.SpendCircle,definitionID=12,entryCost={}}
        t.definitions[12]={overrideName="Test",spellID=21,overrideIcon=121}
        f:LoadTalentTree()
        local b=f:GetRootTalentButton()
        T.ok(b)
        T.eq(b:GetTalentFrame(),f)
        T.eq(b:GetEntryID(),11)
        T.eq(b:GetDefinitionInfo().spellID,21)
        T.eq(f:HasAnyPurchasedRanks(),true)
        T.eq(f:GetButtonsInDefaultOrder()[1],b)
        T.eq(f:GetButtonsInEdgeOrder()[1],b)
        f:OnUpdate()
        T.eq(f.buttonsWithDirtyEdges[b],nil)
        f:ReleaseTalentButton(b)
        T.eq(f:GetRootTalentButton(),nil)
        T.eq(b:IsShown(),false)
        T.eq(f:InstantiateTalentButton(9),b)
        f:ReleaseAllTalentButtons()
        T.eq(f.talentButtonCollection:GetNumActive(),0)
    end)
    test("talent frame gaps: "..client.." selection popup reuses displays and respects its base button",function()
        local f,st=talentFrame()
        local t=st.character.state().traits
        t.configs[4].nodes[9]={ID=9,type=Enum.TraitNodeType.Selection,isVisible=true,isAvailable=true,
            meetsEdgeRequirements=true,canPurchaseRank=true,canRefundRank=true,ranksPurchased=1,activeRank=1,
            currentRank=1,maxRanks=2,activeEntry={entryID=11,rank=1},entryIDs={11,12},flags=0,ranksIncreased=0,
            posX=120,posY=10,visibleEdges={}}
        for id=11,12 do
            t.entries[id]={type=Enum.TraitNodeEntryType.SpendCircle,definitionID=id,entryCost={},maxRanks=2,isAvailable=true}
            t.definitions[id]={overrideName="Test",spellID=id,overrideIcon=121}
        end
        f:LoadTalentTree()
        local b=f:GetRootTalentButton()
        f:ShowSelections(b,{11,12},true,11,{})
        T.ok(f:AreSelectionsOpen(b))
        T.eq(f.SelectionChoiceFrame:GetSelectionCount(),2)
        T.eq(f.talentDisplayFramePool:GetNumActive(),2)
        f:HideSelections(CreateFrame("Button"))
        T.ok(f:AreSelectionsOpen(b))
        f:HideSelections(b)
        T.eq(f:AreSelectionsOpen(b),false)
        f:ShowSelections(b,{12},true,12,{})
        T.eq(f.talentDisplayFramePool:GetNumActive(),1)
        T.eq(f.SelectionChoiceFrame.selectionFrameArray[1]:GetEntryID(),12)
    end)
    test("talent frame gaps: "..client.." conditions keep strongest gate and next required level",function()
        local f,st=talentFrame()
        local rank=Enum.TraitConditionType.RanksAllowed
        st.character.state().traits.conditions={
            {type=rank,isMet=false,playerLevel=40,tooltipFormat="%d"},
            {type=rank,isMet=false,playerLevel=25,tooltipFormat="%d"},
            {type=10,isGate=true,spentAmountRequired=3,tooltipFormat="%d points"},
            {type=10,isGate=true,spentAmountRequired=6,tooltipFormat="%d points"},
            {type=12,isSufficient=true,isMet=true},{type=12,isMet=false,isAlwaysMet=true,tooltipFormat="unneeded"}}
        local tip=CreateFrame("GameTooltip",nil,UIParent,"GameTooltipTemplate")
        T.ok(f:AddConditionsToTooltip(tip,{1,2,3,4,5,6},true))
        T.eq(tip:NumLines(),3)
        T.eq(tip.lines[2].left,RED_FONT_COLOR:WrapTextInColorCode("25"))
        T.eq(tip.lines[3].left,RED_FONT_COLOR:WrapTextInColorCode("6 points"))
        function f:GetIncomingEdgeInfoForNode() return {{type=Enum.TraitEdgeType.RequiredForAvailability,isActive=false}} end
        T.eq(f:AddEdgeRequirementsToTooltip(tip,9,false),client=="forever")
    end)
    test("talent frame gaps: "..client.." tree and definition reads never mutate the fixture",function()
        local f,st=talentFrame()
        local traits=st.character.state().traits
        f:GetAndCacheDefinitionInfo(12).spellID=222
        T.eq(traits.definitions[12].spellID,456)
        f:GetAndCacheEntryInfo(11).definitionID=3
        T.eq(traits.entries[11].definitionID,12)
        f:GetTreeInfo().rootNodeID=4
        T.eq(traits.trees[7].info.rootNodeID,9)
        f:GetTreeNodes()[1]=0
        T.eq(traits.trees[7].nodes[1],9)
    end)
    test("talent frame gaps: "..client.." nested invalidation survives the current update",function()
        local f,st=talentFrame()
        local cfg=st.character.state().traits.configs[4]
        local before=f:GetAndCacheNodeInfo(9)
        cfg.nodes[9].ranksPurchased=2
        local b={GetNodeID=function() return 9 end,GetEntryID=function() return 11 end}
        local log={}
        function b:UpdateNodeInfo()
            log[#log+1]=f:GetAndCacheNodeInfo(9).ranksPurchased
            f:MarkEntryInfoCacheDirty(11)
        end
        function b:UpdateEntryInfo() log[#log+1]="entry" end
        function f:EnumerateAllTalentButtons() return next,{[b]=true} end
        f:MarkNodeInfoCacheDirty(9)
        f:MarkEntryInfoCacheDirty(11)
        f:OnUpdate()
        T.same(log,{2})
        T.eq(before.ranksPurchased,1)
        T.ok(f:GetScript("OnUpdate"))
        f:OnUpdate()
        T.same(log,{2,"entry"})
    end)
    test("talent frame gaps: "..client.." display-only controls block writes and detect locked state",function()
        local f=talentFrame()
        Mixin(f,TalentFrameDisplayOnlyMixin)
        local invoked=false
        local locked,msg=f:IsLocked()
        T.eq(locked,true)
        T.eq(msg,nil)
        T.eq(f:AttemptConfigOperation(function() invoked=true;return true end),false)
        T.eq(invoked,false)
    end)
    test("talent frame gaps: "..client.." commits block edits until matching result or timeout",function()
        local f,st=talentFrame()
        f.enableCommitCastBar=false
        f.enableCommitSpinner=true
        f.enableCommitEndFlash=false
        f.maximumCommitTime=.25
        local commits=0
        function f:CommitConfigInternal() commits=commits+1;return true end
        T.ok(f:CommitConfig())
        T.ok(f:IsCommitInProgress())
        T.ok(f.DisabledOverlay:IsShown())
        f:CommitConfig()
        T.eq(commits,1)
        T.eq(f:PurchaseRank(9),false)
        f:OnEvent("TRAIT_CONFIG_UPDATED",2)
        T.ok(f:IsCommitInProgress())
        f:OnEvent("TRAIT_CONFIG_UPDATED",4)
        T.eq(f:IsCommitInProgress(),false)
        T.eq(f.DisabledOverlay:IsShown(),false)
        f:CommitConfig()
        local _,err=st.advance(.25)
        T.eq(err,nil)
        T.eq(f:IsCommitInProgress(),false)
        T.eq(f.previousCommitUpdateReason,TalentFrameBaseMixin.CommitUpdateReasons.CommitFailed)
    end)
end
test("talent frame gaps: XML resolves dotted globals at level 9 without metatable lookups",function()
    for _,level9 in ipairs({false,true}) do
        if uisRestore then uisRestore() end
        uisRestore=H.snapshot()
        T.finally(function() if uisRestore then uisRestore();uisRestore=nil end end)
        local st=H.stubClient({client=H.clientSurface("era","."),widgets=true,gameData=true,level8=true,level9=level9})
        local fn=function() end
        _G.TraitLookup=setmetatable({live={callback=fn}},{__index=function() error("unexpected lookup") end})
        st.frames.addonTemplates.FxTraitLookup={keyValues={
            {"direct","TraitLookup","global"},{"nested","TraitLookup.live.callback","global"},
            {"absent","TraitLookup.missing.callback","global"},{"bad","TraitLookup..live","global"}}}
        local f=CreateFrame("Frame",nil,UIParent,"FxTraitLookup")
        T.eq(f.direct,TraitLookup)
        T.eq(rawget(f,"nested"),level9 and fn or nil)
        T.eq(rawget(f,"bad"),nil)
        T.eq(rawget(f,"absent"),nil)
    end
end)
for _,client in ipairs({"era","forever"}) do
    test("talent frame gaps: "..client.." rejected predictions preserve the last accepted value",function()
        uisClient(client,H.uiSourceDir(client))
        local value=true
        local p=CreatePredictedSetting({getFunction=function() return value end,setFunction=function(v) return v~=7 end})
        p:Set(false)
        p:Set(7)
        T.eq(p:Get(),false)
        p:Clear()
        T.eq(p:Get(),true)
        local toggle=CreatePredictedToggle({getFunction=function() return value end,toggleFunction=function() value=not value end})
        toggle:Toggle()
        T.eq(toggle:Get(),false)
        toggle:UpdateCurrentValue()
        toggle:Toggle()
        T.eq(toggle:Get(),true)
    end)
end
test("talent frame gaps: Forever PvP slot unlock and prediction reconcile against the client",function()
    withRealData()
    local st=uisClient("forever",H.uiSourceDir("forever"))
    st.onUIFailure=function(path) error(path) end
    local hits={}
    st.onMeasured=function(path,kind) hits[path]=kind end
    local idle=C_SpecializationInfo.GetPvpTalentSlotInfo(1)
    T.eq(idle.enabled,false)
    T.eq(idle.level,0)
    T.eq(select("#",GetPvpTalentInfoByID(1)),0)
    T.eq(hits["C_SpecializationInfo.GetPvpTalentSlotInfo"],"exact")
    T.eq(hits.GetPvpTalentInfoByID,"exact")
    hits={}
    st.character.set({player={level=20},traits={pvpTalentSlots={{enabled=false,level=30,availableTalentIDs={77,88}}},
        pvpTalentInfo={[77]={name="Sprint",icon=707},[88]={name="Dash",icon=808}}}})
    local slot=CreateFrame("Button",nil,UIParent,"PvpTalentSlotTemplate")
    slot:SetUp(1)
    T.eq(slot:IsEnabled(),false)
    local tr=st.character.state().traits
    tr.pvpTalentSlots[1].enabled=true
    slot:Update()
    T.ok(slot.New:IsShown())
    slot:OnEnter()
    T.eq(slot.New:IsShown(),false)
    local calls=0
    H.stub(_G,"LearnPvpTalent",function(id,index) calls=calls+1;return index==1 and id==77 end)
    slot:SetSelectedTalent(77)
    slot:SetSelectedTalent(77)
    T.eq(calls,1)
    T.eq(slot.TalentName:GetText(),"Sprint")
    T.eq(slot.Texture:GetTexture(),707)
    tr.pvpTalents={88}
    slot:OnEvent("PLAYER_PVP_TALENT_UPDATE")
    T.eq(slot:GetSelectedTalent(),88)
    T.eq(slot.TalentName:GetText(),"Dash")
    slot:SetPendingTalentRemoval(true)
    T.eq(slot:GetSelectedTalent(),nil)
    slot:OnHide()
    T.eq(slot:IsEventRegistered("PLAYER_PVP_TALENT_UPDATE"),false)
    local info=C_SpecializationInfo.GetPvpTalentSlotInfo(1)
    info.availableTalentIDs[1]=900
    T.eq(tr.pvpTalentSlots[1].availableTalentIDs[1],77)
    T.eq(hits["C_SpecializationInfo.GetPvpTalentSlotInfo"],nil)
    T.eq(hits.GetPvpTalentInfoByID,nil)
    st.character.set({traits={pvpTalentSlots={},pvpTalentInfo={}}})
    T.eq(C_SpecializationInfo.GetPvpTalentSlotInfo(1),nil)
    T.eq(hits["C_SpecializationInfo.GetPvpTalentSlotInfo"],nil)
    st.character.set({reset=true})
    T.eq(C_SpecializationInfo.GetPvpTalentSlotInfo(1).enabled,false)
    T.eq(hits["C_SpecializationInfo.GetPvpTalentSlotInfo"],"exact")
end)
test("viewer item gaps: spell priority, aura replacement, alerts and reset",function()
    local st=uisClient("forever",H.uiSourceDir("forever"))
    local item=CreateFromMixins(CooldownViewerItemDataMixin)
    local info={spellID=17,linkedSpellIDs={18,19},isKnown=true}
    local events={}
    function item:OnAuraInstanceInfoCleared(id,instance) events[#events+1]={id,instance} end
    function item:RefreshData() self.refreshes=(self.refreshes or 0)+1 end
    H.stub(_G,"CooldownViewerSettings",{GetDataProvider=function() return {
        GetCooldownInfoForID=function(_,id) T.eq(id,71) return info end,
        GetCooldownDefaults=function() return {category=3} end,
    } end})
    st.capi.get().cooldownViewer={[71]={alertTypes={2,5}}}
    item:SetCooldownID(71)
    item:SetCooldownID(71)
    T.eq(item.refreshes,1)
    T.eq(item:GetDefaultCooldownCategory(),3)
    T.eq(item:GetSpellID(),17)
    T.eq(item:SetOverrideSpell(21),true)
    T.eq(item:GetSpellID(),21)
    info.overrideTooltipSpellID=22
    T.eq(item:GetSpellID(),22)
    T.eq(item:UpdateLinkedSpell(18),true)
    T.eq(item:GetSpellID(),18)
    T.eq(item:GetAssociatedAuraSpellPriority(19),1)
    T.eq(item:GetAssociatedAuraSpellPriority(17),4)
    item:SetAuraInstanceInfo({spellId=24,auraInstanceID=101},"player")
    T.eq(item:GetSpellID(),24)
    function item:IsActivelyCast() return true end
    T.eq(item:GetSpellID(),18)
    item:SetAuraInstanceInfo({spellId=25,auraInstanceID=102},"target")
    T.eq(item:GetSpellID(),25)
    item:ClearAuraInstanceInfo()
    T.same(events,{{24,101},{25,102}})
    T.eq(item:UpdateLinkedSpell(17),true)
    T.eq(item:SetOverrideSpell(nil),true)
    T.eq(info.previousOverrideSpellID,21)
    T.eq(item:CanTriggerAlertType(5),true)
    st.capi.get().cooldownViewer[71].alertTypes={2}
    T.eq(item:CanTriggerAlertType(5),true)
    item:SetCooldownID(71,true)
    T.eq(item:CanTriggerAlertType(5),false)
    item:SetTotemData({slot=4})
    T.eq(item:GetTotemSlot(),4)
    item:ClearCooldownID()
    T.eq(item:GetTotemSlot(),nil)
    T.eq(item:GetCooldownInfo(),nil)
    T.eq(item.refreshes,3)
end)
test("viewer item gaps: late overrides, charge deadlines and edit visibility",function()
    uisClient("forever",H.uiSourceDir("forever"))
    local item=CreateFromMixins(CooldownViewerCooldownItemMixin)
    item.cooldownInfo={spellID=34,overrideSpellID=35,spellCategoryID=42}
    item.cooldownID=44
    local refreshes=0
    function item:RefreshData() refreshes=refreshes+1 end
    function item:SetShown(shown) self.shown=shown end
    item:MarkDirty()
    item:Clean()
    item:Clean()
    T.eq(refreshes,1)
    T.eq(item:IsActivelyCast(),true)
    item.isOnActualCooldown,item.cooldownStartTime,item.cooldownDuration=true,GetTime()+1,10
    T.eq(item:IsOnCooldown(),true)
    item.cooldownStartTime=0
    T.eq(item:IsOnCooldown(),false)
    item:SetOverrideSpell(nil)
    T.eq(item:NeedsCooldownUpdate(35,36),true)
    T.eq(item:NeedsCooldownUpdate(36,37),false)
    T.eq(item:NeedsCooldownUpdate(36,37,42,nil,88),true)
    T.eq(item:GetSpellID(item:GetCooldownDataSource(4)),37)
    T.eq(item:GetSpellID(item:GetCooldownDataSource(1)),34)
    item:AddChargeGainedAlertTime(2,12)
    item:AddChargeGainedAlertTime(2,14)
    T.eq(item:ShouldTriggerChargeGainedAlert(12),nil)
    T.eq(item:ShouldTriggerChargeGainedAlert(14),true)
    T.eq(item:ShouldTriggerChargeGainedAlert(14),nil)
    item:RefreshActive()
    T.eq(item.shown,true)
    item.cooldownID=nil
    item:RefreshActive()
    T.eq(item.shown,false)
    item:SetIsEditing(true)
    T.eq(item.shown,true)
end)
for _,client in ipairs({"era","forever"}) do
    test("money display gaps: "..client.." player balance, trade events and font selection",function()
        local st=uisClient(client,H.uiSourceDir(client))
        st.character.set({money=20000,trade={open=true,playerMoney=1250,targetMoney=42}})
        PickupPlayerMoney(33)
        T.eq(GetCursorMoney(),33)
        T.eq(GetPlayerTradeMoney(),1250)
        local f=CreateFrame("Frame","CTMoneySample",UIParent,"MoneyFrameTemplate")
        SmallMoneyFrame_OnLoad(f)
        T.eq(f.moneyType,"PLAYER")
        T.ok(f:IsEventRegistered("PLAYER_MONEY"))
        T.eq(not not f:IsEventRegistered("ACCOUNT_MONEY"),client=="forever")
        MoneyFrame_OnEvent(f,"PLAYER_MONEY")
        T.eq(f.staticMoney,18717)
        MoneyFrame_SetType(f,"TARGET_TRADE")
        MoneyFrame_OnEvent(f,"PLAYER_TRADE_MONEY")
        T.eq(f.staticMoney,18717)
        f:Hide()
        MoneyFrame_OnEvent(f,"TRADE_MONEY_CHANGED")
        T.eq(f.staticMoney,18717)
        f:Show()
        MoneyFrame_OnEvent(f,"TRADE_MONEY_CHANGED")
        T.eq(f.staticMoney,42)
        local colors={}
        for _,button in ipairs({f.GoldButton,f.SilverButton,f.CopperButton}) do
            button.SetNormalFontObject=function(_,font) colors[#colors+1]=font end
        end
        f.small=1
        SetMoneyFrameColor("CTMoneySample","red")
        T.eq(#colors,3)
        T.ok(colors[1]==NumberFontNormalRightRed and colors[2]==colors[1] and colors[3]==colors[1])
        f.small=0
        SetMoneyFrameColor(f,"white")
        T.ok(colors[4]==NumberFontNormalLargeRight)
        T.eq(GetMoneyFrame(1),nil)
    end)
    test("money display gaps: "..client.." denomination reuse, hidden copper and width",function()
        uisClient(client,H.uiSourceDir(client))
        local frame=Mixin(CreateFrame("Frame"),MoneyDisplayFrameMixin)
        for _,kind in ipairs({"Gold","Silver","Copper"}) do
            local coin=Mixin(CreateFrame("Frame",nil,frame),MoneyDenominationDisplayMixin)
            frame[kind.."Display"]=coin
            coin.Icon=coin:CreateTexture()
            coin.Text=coin:CreateFontString(nil, nil, "GameFontNormal")
            coin.displayType=MoneyDenominationDisplayType[kind]
            coin:OnLoad()
        end
        frame.hideCopper=true
        frame:OnLoad()
        frame:SetResizeToFit(true)
        frame:SetAmount(10509)
        T.eq(frame:GetAmount(),10509)
        T.eq(frame.GoldDisplay.amount,1)
        T.eq(frame.SilverDisplay.amount,5)
        T.eq(frame.CopperDisplay.amount,9)
        T.ok(not frame.CopperDisplay:IsShown())
        T.eq(frame:GetWidth(),frame.GoldDisplay:GetWidth()+36)
        frame:SetAmount(0)
        T.ok(not frame.GoldDisplay:IsShown() and frame.SilverDisplay:IsShown())
        T.eq(frame:GetWidth(),frame.SilverDisplay:GetWidth())
        frame.CopperDisplay:SetForcedHidden(false)
        frame.CopperDisplay:SetFormatter(function(n) return "coin"..n end)
        frame:SetAmount(4)
        T.eq(frame.CopperDisplay.Text:GetText(),"coin4")
        T.ok(frame.CopperDisplay.Icon:IsShown())
        SetCVar("colorblindMode","1")
        frame:SetAmount(7)
        T.eq(frame.CopperDisplay.Text:GetText(),"coin7"..COPPER_AMOUNT_SYMBOL)
        T.ok(not frame.CopperDisplay.Icon:IsShown())
    end)
end
for _,client in ipairs({"era","forever"}) do
    test("money display gaps: "..client.." presets and independent formatter settings",function()
        uisClient(client,H.uiSourceDir(client))
        local fmt,p=MoneyFormatterUtil,MoneyFormatterPresets
        local config=fmt.CreateFormatterConfig()
        T.eq(fmt.FormatMoney(0,p.Compact),"")
        T.eq(fmt.FormatMoney(0,p.CompactWithZero),"0|A:coin-copper:14:14:2:0|a")
        config:SetTextureMarkupOptions(10,12)
        T.eq(fmt.FormatMoney(10000,config),"1"..CreateAtlasMarkup("coin-gold",10,12,0,0))
        SetCVar("colorblindMode","1")
        T.eq(fmt.FormatMoney(10001,p.Compact),"1g 1c")
        T.eq(fmt.FormatMoney(10001,p.ShowLowerWithZero),"1g 0s 1c")
        T.eq(fmt.FormatMoney(0,p.ShowAll),"0g 0s 0c")
        config:SetDisplayMode(MoneyFormatterDisplayMode.Full)
        config:SetMinDenomination(Enum.CurrencyType.Silver)
        T.eq(fmt.FormatMoney(109,config),"1 Silver")
        config:SetDisplayMode(MoneyFormatterDisplayMode.Abbreviated)
        config:SetValueFormatter(function(n,kind) if kind==Enum.CurrencyType.Gold then return "("..n..")" end end)
        T.eq(fmt.FormatMoney(20109,config),"(2)g 1s")
        config:SetZeroDisplayText("Free")
        T.eq(fmt.FormatMoney(0,config),"Free")
        T.eq(fmt.FormatMoney(0,p.ShowLowerWithZero),"0c")
    end)
end
test("chat delivery gaps: legacy Era chat aliases share parser, history and command isolation",function()
    local st=uisClient("era",H.uiSourceDir("era"))
    local box=ChatFrame1EditBox
    local lines={}
    box.AddHistoryLine=function(_,text) lines[#lines+1]=text end
    box:SetChatType("SAY")
    box:SetText("/w Example ready")
    ChatEdit_SendText(box,true)
    T.eq(#st.sent,1)
    T.eq(st.sent[1].message,"ready")
    T.eq(st.sent[1].target,"Example")
    T.eq(#lines,1)
    T.ok(ChatEdit_SendText==ChatFrameEditBoxMixin.SendText)
    T.ok(ChatEdit_SetDeactivated==ChatFrameEditBoxMixin.Deactivate)
    box:SetText("/run CTUnexpectedExecution = true")
    ChatEdit_SendText(box,true)
    T.eq(_G.CTUnexpectedExecution,nil)
    T.eq(#st.sent,1)
    T.eq(box:GetText(),"")
end)
for _,client in ipairs({"era","forever"}) do
    test("chat delivery gaps: "..client.." runner delivers warnings and clears only boss notices",function()
        local toc=client=="era" and ERA or FOREVER
        T.eq(ok(9,function(ctx)
            local f=RaidWarningFrame
            ctx.fire("CHAT_MSG_RAID_WARNING",unpack({"Stack","Scout"},1,RaidWarningFrameMixin and 18 or 17))
            ctx.fire("RAID_BOSS_EMOTE","%s targets %s","Scout",5,false)
            ctx.advance(0)
            local boss=RaidBossEmoteFrame
            local text
            if RaidWarningFrameMixin then text=f:GetLowestMessage():GetText()
            else text=boss.slot1:GetText() end
            ctx.fire("CLEAR_BOSS_EMOTES")
            ctx.advance(0)
            if RaidWarningFrameMixin then return text,f:GetFirstMessage():GetText(),f:GetActiveMessageCount()==1 end
            return text,f.slot1:GetText(),not boss.slot1:IsShown()
        end,toc),"returned [Scout targets Scout, Stack, true]")
    end)
end
test("chat delivery gaps: Forever custom warnings select a subset and edit visibility",function()
    uisClient("forever",H.uiSourceDir("forever"))
    local f=Mixin(CreateFrame("Frame"),RaidWarningFrameMixin)
    f.messageTypes={RaidWarningUtil.MessageType.BGSystem}
    f:OnLoad()
    T.ok(f:IsEventRegistered("CHAT_MSG_BG_SYSTEM_ALLIANCE"))
    T.ok(not f:IsEventRegistered("RAID_BOSS_WHISPER"))
    f:SetIsInEditMode(false)
    T.eq(f:IsShown(),false)
    f:SetIsInEditMode(true)
    T.eq(f:IsShown(),true)
    f:OnEvent("CHAT_MSG_BG_SYSTEM_ALLIANCE","Captured")
    f:SetIsInEditMode(false)
    T.ok(f:IsShown())
    T.eq(f:GetFirstMessage():GetText(),"Captured")
    f:ClearMessages()
    T.eq(f:IsShown(),false)
end)
for _,client in ipairs({"era","forever"}) do
    test("voice control gaps: "..client.." speaker slider and deafen state follow attachment and hiding",function()
        uisClient(client,H.uiSourceDir(client))
        local f=Mixin(CreateFrame("Frame"),UnitPopupVoiceLevelsMixin)
        f.Slider=Mixin(CreateFrame("Slider",nil,f),PropertyBindingMixin,PropertySliderMixin,UnitPopupVoiceSpeakerVolumeSliderMixin)
        f.Toggle=Mixin(CreateFrame("Button",nil,f),PropertyBindingMixin,PropertyButtonMixin,UnitPopupToggleDeafenMixin)
        f.Toggle.Icon=f.Toggle:CreateTexture()
        f.Text=f:CreateFontString(nil, nil, "GameFontNormal")
        f.Slider:SetMinMaxValues(0,100)
        f.Slider:OnLoad()
        f.Toggle:OnLoad()
        f:OnLoad()
        f:OnShow()
        T.ok(f.Toggle:IsEventRegistered("VOICE_CHAT_DEAFENED_CHANGED"))
        C_VoiceChat.SetOutputVolume(35)
        f:OnAttach()
        T.eq(f.Slider:GetValue(),35)
        f.Slider:OnValueChanged(50,false)
        T.eq(C_VoiceChat.GetOutputVolume(),35)
        T.eq(f.Text:GetText(),"50%")
        f.Slider:OnValueChanged(61,true)
        T.eq(C_VoiceChat.GetOutputVolume(),61)
        T.eq(f.Text:GetText(),"61%")
        f.Slider:UnregisterPropertyChangeHandler("OnValueChanged")
        f.Slider:OnValueChanged(8,true)
        T.eq(f.Text:GetText(),"61%")
        local before=C_VoiceChat.IsDeafened()
        f.Toggle:OnClick()
        T.eq(C_VoiceChat.IsDeafened(),not before)
        f:OnHide()
        T.ok(not f.Toggle:IsEventRegistered("VOICE_CHAT_DEAFENED_CHANGED"))
    end)
    test("voice control gaps: "..client.." reused member controls consult current context and stop callbacks",function()
        uisClient(client,H.uiSourceDir(client))
        local f=Mixin(CreateFrame("Frame"),UnitPopupVoiceLevelsMixin)
        local control=Mixin(CreateFrame("Slider",nil,f),PropertyBindingMixin,PropertySliderMixin,UnitPopupVoiceMemberInfoMixin)
        local first,second={value=34},{value=71}
        control:SetAccessorFunction(function(loc) return loc.value end)
        control:SetMutatorFunction(function(loc,n) loc.value=n end)
        f:SetContextData({playerLocation=first,voiceMemberID=1,voiceChannelID=17})
        T.eq(control:CallAccessor(),34)
        T.eq(f:GetVoiceChannelID(),17)
        f:SetContextData({playerLocation=second,voiceMemberID=2,voiceChannelID=18})
        T.eq(f:GetVoiceMemberID(),2)
        control:OnValueChanged(55,true)
        T.eq(first.value,34)
        T.eq(second.value,55)
        local calls=0
        control:RegisterStateUpdateEvent("PLAYER_LOGIN",function(self,amount) T.eq(self,control) calls=calls+amount end)
        control:OnEvent("PLAYER_LOGIN",3)
        control:UnregisterStateUpdateEvent("PLAYER_LOGIN")
        control:OnEvent("PLAYER_LOGIN",5)
        T.eq(calls,3)
        control:SetVisibilityQueryFunction(function() return false end)
        control:UpdateVisibleState()
        T.eq(control:IsShown(),false)
    end)
end
for _,client in ipairs({"era","forever"}) do
    test("voice control gaps: "..client.." stock speaker template refreshes its label and icon",function()
        uisClient(client,H.uiSourceDir(client))
        local f=CreateFrame("Frame",nil,UIParent,"UnitPopupVoiceSpeakerVolumeTemplate")
        f:Hide()
        f:Show()
        C_VoiceChat.SetOutputVolume(36)
        C_VoiceChat.SetDeafened(false)
        f:OnAttach()
        T.same({f.Slider:GetMinMaxValues()},{0,100})
        T.eq(C_VoiceChat.GetOutputVolume(),36)
        T.eq(f.Slider:GetValue(),36)
        T.eq(f.Text.Text:GetText(),"36%")
        f.Toggle:Click()
        T.eq(C_VoiceChat.IsDeafened(),true)
        T.eq(f.Toggle.Icon:GetAtlas(),"voicechat-icon-speaker-mute")
        f:Hide()
        T.ok(not f.Toggle:IsEventRegistered("VOICE_CHAT_DEAFENED_CHANGED"))
    end)
end
test("tooltip handler gaps: Forever preserves nil arguments, filters lines and isolates callback failures",function()
    uisClient("forever",H.uiSourceDir("forever"))
    local tip=CreateFrame("GameTooltip",nil,UIParent,"GameTooltipTemplate")
    local info=CreateBaseTooltipInfo("GetBagItem",1,nil,3,nil)
    T.eq(info.getterArgs.n,4)
    local calls={}
    local function mark(s) calls[#calls+1]=s end
    local p=TooltipDataProcessor
    local kind=Enum.TooltipDataType.Item
    p.AddTooltipPreCall(p.AllTypes,function(t,d) if t==tip and d.type==kind then mark("all") end end)
    p.AddTooltipPreCall(kind,function() mark("item") end)
    p.AddLinePreCall(4,function(_,line) mark("global") return line.leftText=="skip" end)
    p.AddLinePostCall(4,function(_,line) mark("line"..line.lineIndex) end)
    local errors=0
    H.stub(_G,"geterrorhandler",function() return function() errors=errors+1 end end)
    p.AddTooltipPostCall(kind,function() error("callback failure") end)
    p.AddTooltipPostCall(kind,function() mark("post") end)
    info.getterFunction=function(...)
        T.eq(select("#",...),4)
        T.eq(select(3,...),3)
        return {type=kind,dataInstanceID=41,lines={{type=5,leftText="exclude"},{type=4,leftText="skip"},
            {type=4,leftText="show",rightText="value"}}}
    end
    info.excludeLines={5}
    info.linePreCall=function(_,line) mark(line.leftText) end
    info.linePostCall=function() mark("local") end
    info.tooltipPostCall=function() mark("done") end
    T.eq(tip:ProcessInfo(info),true)
    T.eq(tip:NumLines(),1)
    T.eq(H.tooltipLines(tip)[1].right,"value")
    T.eq(table.concat(calls,","),"all,item,skip,global,show,global,local,line1,done,post")
    T.eq(tip:HasDataInstanceID(41),true)
    T.eq(errors,1)
    T.eq(tip:GetProcessingTooltipInfo(),info)
end)
test("tooltip handler gaps: Forever append preserves primary and rebuild refreshes only matching instances",function()
    uisClient("forever",H.uiSourceDir("forever"))
    local tip=CreateFrame("GameTooltip",nil,UIParent,"GameTooltipTemplate")
    local name="before"
    local function read(id)
        return {type=Enum.TooltipDataType.Item,dataInstanceID=id,lines={{type=0,leftText=name..id}}}
    end
    H.stub(C_TooltipInfo,"GetItemByID",read)
    T.eq(tip:ProcessInfo(CreateBaseTooltipInfo("GetItemByID",3)),true)
    tip:AppendInfoWithSpacer("GetItemByID",4)
    T.eq(tip:NumLines(),3)
    T.eq(tip:GetTooltipData().dataInstanceID,3)
    T.eq(tip:GetProcessingTooltipInfo().tooltipData.dataInstanceID,4)
    tip:OnEvent("TOOLTIP_DATA_UPDATE",8)
    T.ok(not tip.shouldRefreshData)
    tip:OnEvent("TOOLTIP_DATA_UPDATE",4)
    T.eq(tip.shouldRefreshData,true)
    name="after"
    tip:RefreshData()
    T.eq(tip.shouldRefreshData,false)
    T.eq(tip:NumLines(),3)
    T.eq(H.tooltipLines(tip)[3].left,"after4")
    T.eq(tip:ProcessInfo({append=true,getterFunction=function() end}),false)
    T.ok(tip:IsShown())
    T.eq(tip:ProcessInfo({getterFunction=function() end}),false)
    T.ok(not tip:IsShown())
end)
test("tooltip handler gaps: Forever direct mixin access reads exact bag slot and honors a denied call",function()
    local st=uisClient("forever",H.uiSourceDir("forever"))
    st.character.set({bags={[0]={size=2,slots={{id=999101,name="Held",link="item:999101:3"}}}}})
    local tip=CreateFrame("GameTooltip",nil,UIParent,"GameTooltipTemplate")
    local mix=GameTooltipDataMixin
    T.eq(mix.SetBagItem(tip,0,1),true)
    T.eq(tip:GetPrimaryTooltipData().id,999101)
    T.eq(H.tooltipLines(tip)[1].left,"Held")
    T.eq(tip:GetPrimaryTooltipInfo().getterName,"GetBagItem")
    H.stub(C_RestrictedActions,"CheckAllowProtectedFunctions",function() return false end)
    T.eq(mix.SetBagItem(tip,0,2),false)
    T.eq(tip:GetPrimaryTooltipData().id,999101)
end)
test("tooltip handler gaps: Forever all 81 accessor pairs preserve arity and strip callable values",function()
    uisClient("forever",H.uiSourceDir("forever"))
    local tip=CreateFrame("GameTooltip",nil,UIParent,"GameTooltipTemplate")
    function tip:ProcessInfo(info) return info end
    local count=0
    for key,fn in pairs(TooltipDataHandlerMixin) do
        if key:match("^Set") and key~="SetInfoBackdropStyle" then
            local getter="Get"..key:sub(4)
            T.eq(type(C_TooltipInfo[getter]),"function",getter)
            local info=fn(tip,3,nil,function() error("unexpected callback") end,nil)
            T.eq(info.getterName,getter,key)
            T.eq(info.getterArgs.n,4,key)
            T.eq(info.getterArgs[1],3,key)
            T.eq(info.getterArgs[3],nil,key)
            count=count+1
        end
    end
    T.eq(count,81)
end)
test("tooltip handler gaps: Forever runner refreshes stock data on the next frame and clearing stops replay",function()
    T.eq(ok(9,function(ctx)
        local calls=0
        local function getter()
            calls=calls+1
            return {type=Enum.TooltipDataType.Item,dataInstanceID=76,lines={{type=0,leftText="tick"..calls}}}
        end
        GameTooltip:SetOwner(UIParent,"ANCHOR_NONE")
        GameTooltip:ProcessInfo({getterFunction=getter})
        ctx.fire("TOOLTIP_DATA_UPDATE",76)
        ctx.advance(.2)
        local count=GameTooltip:NumLines()
        GameTooltip:ClearLines()
        GameTooltip:RefreshData()
        return calls,count,GameTooltip:NumLines()
    end,FOREVER),"returned [2, 1, 0]")
end)
test("tooltip handler gaps: Forever world cursor follows hovered data and clears after leaving",function()
    local st=uisClient("forever",H.uiSourceDir("forever"))
    local tip=CreateFrame("GameTooltip",nil,UIParent,"GameTooltipTemplate")
    st.capi.get().tooltipData={worldCursor={name="Chest",description="Locked"}}
    tip:SetWorldCursor(Enum.WorldCursorAnchorType.Cursor)
    T.eq(tip:GetAnchorType(),"ANCHOR_CURSOR")
    T.eq(H.tooltipLines(tip)[1].left,"Chest")
    T.ok(tip:IsShown())
    st.capi.get().tooltipData={}
    tip:SetWorldCursor(Enum.WorldCursorAnchorType.Cursor)
    T.ok(not tip:IsShown())
end)
for _,client in ipairs({"era","forever"}) do
    test("tooltip handler gaps: "..client.." restriction query follows frame protection and combat",function()
        uisClient(client,H.uiSourceDir(client))
        local ordinary=CreateFrame("Frame")
        local secure=CreateFrame("Button",nil,UIParent,"SecureActionButtonTemplate")
        local allowed=C_RestrictedActions.CheckAllowProtectedFunctions
        H.stub(_G,"InCombatLockdown",function() return false end)
        T.eq(allowed(ordinary),true)
        T.eq(allowed(secure),true)
        H.stub(_G,"InCombatLockdown",function() return true end)
        T.eq(allowed(ordinary),true)
        T.eq(allowed(secure,true),false)
        H.stub(ordinary,"IsForbidden",function() return true end)
        T.eq(allowed(ordinary),false)
    end)
end
test("tooltip handler gaps: global and template tooltips read the same exact GUID and forget cleared instances",function()
    local st=uisClient("forever",H.uiSourceDir("forever"))
    st.character.set({bags={[0]={size=2,slots={{id=6948,name="One",link="item:6948:1"},{id=6948,name="Two",link="item:6948:2"}}}}})
    local guid=C_Item.GetItemGUID(ItemLocation:CreateFromBagAndSlot(0,2))
    T.ok(guid)
    for _,tip in ipairs({GameTooltip,CreateFrame("GameTooltip",nil,UIParent,"GameTooltipTemplate")}) do
        T.eq(tip:SetItemByGUID(guid),true)
        T.eq(H.tooltipLines(tip)[1].left,"Two")
        T.eq(tip:GetPrimaryTooltipData().guid,guid)
        local name,link,id=tip:GetItem()
        T.eq(name,"Hearthstone")
        T.eq(link,"item:6948:2")
        T.eq(id,6948)
        tip:ClearLines()
        T.eq(tip:GetProcessingTooltipInfo(),nil)
        T.eq(tip:GetPrimaryTooltipData(),nil)
    end
end)
for _,client in ipairs({"era","forever"}) do
    test("quality color gaps: "..client.." world quest quality follows client keys and wardrobe results are fresh",function()
        uisClient(client,H.uiSourceDir(client))
        local q=Enum.ItemQuality
        local world=client=="era" and LE_WORLD_QUEST_QUALITY_RARE or Enum.WorldQuestQuality.Rare
        local rare=ColorManager.GetColorDataForWorldQuestQuality(world)
        T.ok(rare and rare==ITEM_QUALITY_COLORS[q.Rare])
        T.eq(ColorManager.GetColorDataForWorldQuestQuality(999),nil)
        local border=ColorManager.GetAtlasDataForWardrobeSetItemQuality(q.Rare)
        T.eq(border.atlas,"loottab-set-itemborder-blue")
        border.atlas=nil
        T.eq(ColorManager.GetAtlasDataForWardrobeSetItemQuality(q.Rare).atlas,"loottab-set-itemborder-blue")
        T.eq(ColorManager.GetAtlasDataForWardrobeSetItemQuality(q.Epic).atlas,"loottab-set-itemborder-purple")
        if client=="era" then T.eq(ColorManager.GetAtlasDataForWardrobeSetItemQuality(q.Good).atlas,nil) end
        T.eq(ColorManager.GetAtlasDataForWardrobeSetItemQuality(999).atlas,nil)
    end)
end
test("quality color gaps: Forever color updates isolate defaults, override data and atlas selection",function()
    uisClient("forever",H.uiSourceDir("forever"))
    local m,api=ColorManager,C_ColorOverrides
    local key,q=Enum.ColorOverride.ItemQualityRare,Enum.ItemQuality.Rare
    local color=CreateColor(1,0,0,1)
    local initial=ITEM_QUALITY_COLORS[q].hex
    T.eq(api.GetColorOverrideInfo(key),nil)
    api.SetColorOverride(key,color)
    color.r=0
    local info=api.GetColorOverrideInfo(key)
    T.eq(info.overrideType,key)
    T.eq(info.overrideColor.r,1)
    info.overrideColor.g=1
    T.eq(api.GetColorForQuality(q).g,0)
    T.eq(m.GetColorDataForItemQuality(q).hex,initial)
    local seen={}
    EventRegistry:RegisterCallback("OnColorDataUpdated",function()
        seen[#seen+1]=m.GetColorDataForWorldQuestQuality(Enum.WorldQuestQuality.Rare).hex
    end,seen)
    m.UpdateColorData()
    T.eq(m.GetColorDataForItemQuality(q).hex,"|cffff0000")
    T.eq(m.GetDefaultColorDataForItemQuality(q).hex,initial)
    T.eq(m.GetColorDataForBagItemQuality(q):GenerateHexColor(),"ffff0000")
    T.eq(m.GetColorDataForFollowerQuality(Enum.GarrFollowerQuality.Rare).hex,"|cffff0000")
    T.ok(m.GetColorDataForFollowerQuality(Enum.GarrFollowerQuality.Title)==ITEM_QUALITY_COLORS[Enum.ItemQuality.Epic])
    T.eq(m.GetAtlasDataForAuctionHouseItemQuality(q).atlas,"auctionhouse-itemicon-border-color")
    T.eq(m.GetAtlasDataForProfessionsItemQuality(q).atlas,"professions-slot-frame-white")
    T.eq(m.GetAtlasDataForWardrobeSetItemQuality(q).overrideColor.r,1)
    T.eq(m.GetAtlasDataForPlayerChoice(q).postfixData.circleBorder,"-border-white")
    T.eq(m.GetAtlasDataForMawBuff(q).atlas,"jailerstower-animapowerlist-powerborder-white")
    api.RemoveColorOverride(key)
    m.UpdateColorData()
    T.same(seen,{"|cffff0000",initial})
    T.eq(m.GetAtlasDataForAuctionHouseItemQuality(q).atlas,"auctionhouse-itemicon-border-blue")
    T.eq(m.GetAtlasDataForMawBuff(q).overrideColor,nil)
    T.eq(m.GetAtlasDataForNewItemQuality(q),"bags-glow-blue")
end)
test("quality color gaps: Forever setters deliver synchronous events with committed overrides",function()
    T.eq(ok(9,function(ctx)
        local f=CreateFrame("Frame")
        local calls={}
        local api=C_ColorOverrides
        local a,b=Enum.ColorOverride.ItemQualityPoor,Enum.ColorOverride.ItemQualityEpic
        f:RegisterEvent("COLOR_OVERRIDE_UPDATED")
        f:RegisterEvent("COLOR_OVERRIDES_RESET")
        f:SetScript("OnEvent",function(_,event,...)
            local k=...
            local info=k~=nil and api.GetColorOverrideInfo(k) or nil
            calls[#calls+1]={event,select("#",...),k,info and info.overrideColorString,
                api.GetColorOverrideInfo(b)~=nil}
        end)
        api.SetColorOverride(a,CreateColor(0,1,0))
        T.eq(#calls,1)
        api.SetColorOverride(b,CreateColor(0,0,1))
        T.eq(#calls,2)
        api.RemoveColorOverride(a)
        T.eq(#calls,3)
        ctx.fire("VARIABLES_LOADED")
        T.eq(ITEM_QUALITY_COLORS[Enum.ItemQuality.Epic].hex,"|cff0000ff")
        api.ClearColorOverrides()
        T.eq(#calls,4)
        ctx.advance(0)
        T.same(calls,{
            {"COLOR_OVERRIDE_UPDATED",1,a,"ff00ff00",false},
            {"COLOR_OVERRIDE_UPDATED",1,b,"ff0000ff",true},
            {"COLOR_OVERRIDE_UPDATED",1,a,nil,true},
            {"COLOR_OVERRIDES_RESET",0,nil,nil,false},
        })
    end,FOREVER),"returned []")
end)
test("icon selection gaps: era grid initializes before callbacks and wraps to the previous row",function()
    uisClient("era",H.uiSourceDir("era"))
    local p,buttons=CreateFrame("Frame"),{}
    BuildIconArray(p,"TestGridIcon",nil,2,2,function(parent,b)
        T.ok(parent==p and b:GetParent()==parent)
        buttons[b:GetID()]=b
        T.eq(b:IsShown(),b:GetID()==1)
    end)
    T.eq(#buttons,4)
    local point,rel,to,x,y=buttons[3]:GetPoint()
    T.ok(rel==buttons[1])
    T.same({point,to,x,y},{"TOPLEFT","BOTTOMLEFT",0,-8})
    T.eq(select(4,buttons[4]:GetPoint()),10)
    p.toggleFunc=function(self) self.toggled=true end
    OptionsListButtonToggle_OnClick(buttons[1])
    T.ok(p.toggled)
end)
test("icon selection gaps: era spellbook paginates pet and player with separate limits",function()
    uisClient("era",H.uiSourceDir("era"))
    local b=CreateFrame("Button")
    b:SetID(2)
    H.stub(_G,"SpellBookFrame",{bookType=BOOKTYPE_SPELL,selectedSkillLine=1,selectedSkillLineOffset=7,selectedSkillLineNumSlots=14})
    H.stub(_G,"SPELLBOOK_PAGENUMBERS",{[1]=2,[BOOKTYPE_PET]=1})
    H.stub(_G,"GetSpellBookItemInfo",function(slot,kind) return kind,slot+20 end)
    T.same({SpellBook_GetSpellBookSlot(b)},{21,BOOKTYPE_SPELL,41})
    b:SetID(3)
    T.eq(select("#",SpellBook_GetSpellBookSlot(b)),3)
    T.eq(SpellBook_GetSpellBookSlot(b),nil)
    SpellBookFrame.bookType=BOOKTYPE_PET
    SpellBookFrame.numPetSpells=3
    T.same({SpellBook_GetSpellBookSlot(b)},{3,BOOKTYPE_PET,23})
end)
test("icon selection gaps: era help respects kiosk and routes open and close",function()
    uisClient("era",H.uiSourceDir("era"))
    local kiosk=true
    local f=CreateFrame("Frame")
    f:Hide()
    function f:ShowFrame() self:Show() end
    H.stub(_G,"HelpFrame",f)
    H.stub(Kiosk,"IsEnabled",function() return kiosk end)
    H.stub(_G,"HideUIPanel",function(panel) panel:Hide() end)
    ToggleHelpFrame()
    T.ok(not f:IsShown())
    kiosk=false
    ToggleHelpFrame()
    T.ok(f:IsShown())
    ToggleHelpFrame()
    T.ok(not f:IsShown())
end)
local function iconPopup()
    local p=Mixin(CreateFrame("Frame"),IconSelectorPopupFrameTemplateMixin)
    local function frame() return CreateFrame("Frame",nil,p) end
    local selected=Mixin(CreateFrame("Button",nil,p),SelectedIconButtonMixin)
    selected.Icon=selected:CreateTexture()
    local labels=frame()
    labels.Layout=function(self) self.laidOut=true end
    labels.SelectedIconDescription=labels:CreateFontString(nil, nil, "GameFontNormal")
    local drop=frame()
    function drop:SetupMenu(fn) self.menu=fn end
    p.BorderBox={IconTypeDropdown=drop,SelectedIconArea={SelectedIconButton=selected,SelectedIconText=labels},
        IconSelectorEditBox=Mixin(CreateFrame("EditBox",nil,p),IconSelectorEditBoxMixin),
        OkayButton=CreateFrame("Button",nil,p),CancelButton=CreateFrame("Button",nil,p),
        EditBoxHeaderText=p:CreateFontString(nil, nil, "GameFontNormal"),IconDragArea=frame(),IconSelectionText=frame()}
    p.editBoxHeaderText="Name"
    local list=frame()
    function list:SetSetupCallback(fn) self.setup=fn end
    function list:AdjustScrollBarOffsets(...) self.offsets={...} end
    function list:GetSelectedIndex() return self.index end
    function list:SetSelectedIndex(i) self.index=i end
    function list:ScrollToSelectedIndex() self.scrolled=true end
    function list:UpdateSelections() self.updates=(self.updates or 0)+1 end
    p.IconSelector=list
    p.iconDataProvider={
        SetIconTypes=function(self,t) self.types=t end,
        GetIndexOfIcon=function(_,v) if v==777 then return 1 end end,
        GetIconByIndex=function(_,i) if i==1 then return 777 end end,
        GetNumIcons=function() return 1 end,
    }
    p:OnLoad()
    p:OnShow()
    return p,p.BorderBox,selected,list
end
for _,client in ipairs({"era","forever"}) do
    test("icon selection gaps: "..client.." an open icon selector copies the action without emptying the slot",function()
        local st=uisClient(client,H.uiSourceDir(client),{start=1})
        st.onUIFailure=function(path) error(path) end
        st.character.set({actionbars={[1]={type="spell",id=78,texture=123}}})
        local b=CreateFrame("CheckButton","CTCopyAction",UIParent,"ActionBarButtonTemplate")
        b:SetID(1)
        b:UpdateAction(true)
        H.stub(Settings,"GetValue",function() return false end)
        local popup=iconPopup()
        T.eq(IsAnyIconSelectorPopupFrameShown(),true)
        b:ActionBarActionButtonDerivedMixin_OnDragStart()
        T.eq(select(4,GetCursorInfo()),78)
        T.eq(select(2,GetActionInfo(1)),78)
        popup:OnHide()
        PlaceAction(2)
        T.eq(select(2,GetActionInfo(2)),78)
        T.eq(select(2,GetActionInfo(1)),78)
    end)
    test("icon selection gaps: "..client.." popup refreshes filter, selection and visibility",function()
        uisClient(client,H.uiSourceDir(client))
        local p,b,selected,list=iconPopup()
        T.ok(IsAnyIconSelectorPopupFrameShown())
        T.same(list.offsets,client=="era" and {0,18,-1} or {-14,-4,6})
        T.eq(p:GetNumIcons(),1)
        list.setup(selected,1,p:GetIconByIndex(1))
        p:SetIconFilter(IconSelectorPopupFrameIconFilterTypes.Spell)
        p:SetIconFilter(IconSelectorPopupFrameIconFilterTypes.Spell)
        T.same(p.iconDataProvider.types,{IconDataProviderIconType.Spell})
        T.eq(list.updates,1)
        T.eq(p:GetSelectedIndex(),1)
        selected:OnClick()
        T.ok(list.scrolled)
        selected:SetIconTexture(778)
        p:ReevaluateSelectedIcon()
        T.eq(p:GetSelectedIndex(),nil)
        T.ok(b.SelectedIconArea.SelectedIconText.laidOut)
        p:OnHide()
        T.ok(not IsAnyIconSelectorPopupFrameShown())
    end)
    test("icon selection gaps: "..client.." edit rejects quotes alone and escape cancels",function()
        uisClient(client,H.uiSourceDir(client))
        local p,b=iconPopup()
        local e=b.IconSelectorEditBox
        e:SetText('""')
        e:OnTextChanged()
        e:OnEnterPressed()
        T.ok(not b.OkayButton:IsEnabled() and p:IsShown())
        e:SetText("Name")
        e:OnTextChanged()
        T.ok(b.OkayButton:IsEnabled())
        e:OnEnterPressed()
        T.ok(not p:IsShown())
        p:Show()
        e:OnEscapePressed()
        T.ok(not p:IsShown())
        p:OnHide()
    end)
    test("icon selection gaps: "..client.." drag switches panels and consumes only valid cursors",function()
        uisClient(client,H.uiSourceDir(client))
        local p,b,selected,list=iconPopup()
        local kind="money"
        H.stub(_G,"GetCursorInfo",function() return kind,45 end)
        H.stub(_G,"ClearCursor",function() kind=nil end)
        H.stub(_G,"GetMacroInfo",function(id) T.eq(id,45) return "Test",777 end)
        p:SetIconFromMouse()
        T.eq(kind,"money")
        kind="macro"
        p:OnEvent("CURSOR_CHANGED")
        T.ok(b.IconDragArea:IsShown() and not list:IsShown())
        p:SetIconFromMouse()
        T.eq(kind,nil)
        T.eq(selected:GetIconTexture(),777)
        T.eq(p:GetSelectedIndex(),1)
        p:OnEvent("CURSOR_CHANGED")
        T.ok(not b.IconDragArea:IsShown() and list:IsShown())
        H.stub(_G,"GetCursorInfo",function() return "spell",1,"spell",543 end)
        if client=="era" then
            H.stub(_G,"GetSpellInfo",function(id) T.eq(id,543) return "Spell",nil,778 end)
        else
            H.stub(C_Spell,"GetSpellTexture",function(id) T.eq(id,543) return 778 end)
        end
        p:SetIconFromMouse()
        T.eq(selected:GetIconTexture(),778)
        T.eq(p:GetSelectedIndex(),nil)
        p:OnHide()
    end)
end
for _,client in ipairs({"era","forever"}) do
    test("icon selection gaps: "..client.." default help frame reopens and ticket state follows events",function()
        uisClient(client,H.uiSourceDir(client))
        H.stub(Kiosk,"IsEnabled",function() return false end)
        HelpFrame:Hide()
        ToggleHelpFrame()
        T.ok(HelpFrame:IsShown())
        ToggleHelpFrame()
        T.ok(not HelpFrame:IsShown())
        local f=Mixin(CreateFrame("Frame"),HelpFrameMixin)
        f.SpinnerOverlay=CreateFrame("Frame",nil,f)
        f.SetTitle=function(self,title) self.title=title end
        f:OnLoad()
        T.ok(f:IsEventRegistered("UPDATE_GM_STATUS"))
        local calls={}
        H.stub(_G,"StaticPopup_Show",function(...) calls[#calls+1]={...} end)
        f:OnEvent("UPDATE_GM_STATUS",GMTICKET_QUEUE_STATUS_DISABLED)
        T.ok(not HelpFrame_IsGMTicketQueueActive())
        f:OnEvent("UPDATE_GM_STATUS",GMTICKET_QUEUE_STATUS_ENABLED)
        T.ok(HelpFrame_IsGMTicketQueueActive())
        f:OnEvent("SIMPLE_BROWSER_WEB_ERROR","503")
        T.same(calls,{{"HELP_TICKET_QUEUE_DISABLED"},{"WEB_ERROR",503}})
        local home
        H.stub(_G,"HelpBrowser",{NavigateHome=function(_,key) home=key end})
        H.stub(_G,"GetGMStatus",function() end)
        H.stub(_G,"UpdateMicroButtons",function() end)
        f:ShowFrame(HELPFRAME_SUBMIT_TICKET)
        f:OnShow()
        T.eq(home,nil)
        T.ok(f:GetInitialLoading() and f.SpinnerOverlay:IsShown())
        f:SetInitialLoading(false)
        T.ok(not f.SpinnerOverlay:IsShown())
        f:ShowFrame()
        f:OnShow()
        T.eq(home,"KnowledgeBase")
    end)
end
test("icon selection gaps: forever gamepad focus returns to the previous button",function()
    uisClient("forever",H.uiSourceDir("forever"))
    local p,b,_,list=iconPopup()
    local nav={}
    function nav:EnterFocusGroup(name,owner) self.group=name self.owner=owner end
    function nav:LeaveFocusGroup() self.group=nil end
    function nav:SelectButton(btn) self.target=btn end
    H.stub(_G,"SmartNavigation",nav)
    local footer={}
    function footer:ShowAndActivateBindings() self.active=true end
    function footer:HideAndDeactivateBindings() self.active=false end
    local bindings={}
    function footer:AddPromptedBinding(binding) bindings[#bindings+1]=binding end
    function footer:Finalize() self.ready=true end
    H.stub(GamepadSharedUtility,"CreatePromptedBinding",function(key,fn,label) return {key=key,fn=fn,label=label} end)
    H.stub(GamepadSharedUtility,"CreatePromptedBindingFooter",function(frame) T.ok(frame==p) return footer end)
    function nav:Click() self.clicked=true end
    p:SetupGamepad()
    T.ok(footer.ready and #bindings==3)
    T.eq(p.smartNavigationFocusKey,"IconSelectorSection")
    T.ok(SmartNavigation_IsFrameSubSection(p))
    bindings[1].fn()
    T.ok(nav.clicked)
    bindings[2].fn()
    T.ok(not p:IsShown())
    p:Show()
    bindings[3].fn()
    T.ok(not p:IsShown())
    p:Show()
    local btn={GetSelectionIndex=function() return 2 end}
    function list:EnumerateButtons() local pending=btn return function() local v=pending pending=nil return v end end
    list:SetSelectedIndex(2)
    b.BottomRightCorner=p:CreateTexture()
    p:InitializeGamepad()
    T.ok(not b.OkayButton:IsShown())
    p:GiveGamepadFocus(p,b.CancelButton)
    T.eq(nav.group,"IconSelectorSection")
    T.ok(nav.owner==p and nav.target==btn and footer.active)
    H.stub(InputUtil,"IsGamepadUIEnabled",function() return true end)
    p:OnHide()
    T.ok(nav.target==b.CancelButton and not nav.group and not footer.active)
    p:UninitializeGamepad()
    T.ok(b.OkayButton:IsShown() and b.CancelButton:IsShown())
end)
test("inherited methods: Forever skill rows retain independent registry state before source wrapping",function()
    local st=uisClient("forever",nil)
    local rows={}
    for _,name in ipairs({"SkillsEntryMixin","SkillsSubHeaderMixin"}) do
        T.eq(st.inheritedFrom[name..".RegisterCallback"],"CallbackRegistryMixin.RegisterCallback")
        T.eq(st.inheritedFrom[name..".OnLoad"],nil)
        local row=Mixin({},_G[name])
        CallbackRegistryMixin.OnLoad(row)
        row:SetUndefinedEventsAllowed(true)
        row:RegisterCallback("Select",function(owner,value) owner.value=value end,row)
        rows[#rows+1]=row
    end
    rows[1]:TriggerEvent("Select",7)
    T.eq(rows[1].value,7)
    T.eq(rows[2].value,nil)
    rows[1]:UnregisterCallback("Select",rows[1])
    rows[1]:TriggerEvent("Select",9)
    T.eq(rows[1].value,7)
end)
for _,client in ipairs({"era","forever"}) do
    local era=client=="era"
    test("unit action gaps: "..client.." context precedence and cross-realm housing selection",function()
        uisClient(client,H.uiSourceDir(client))
        local u=UnitPopupSharedUtil
        local c={guid="Player-1",name="Guest",server="Other",surname="Other",isGuildMember=true,bnetIDAccount=22,
            accountInfo={isFriend=true,gameAccountInfo={playerGuid="Partner",isOnline=true,isWowMobile=true,
                characterName="Recruit",realmName="Realm"}}}
        H.stub(_G,"GetNormalizedRealmName",function() return "Local" end)
        T.eq(u.GetGUID(c),"Player-1")
        T.eq(u.GetFullPlayerName(c),"Guest-Other")
        T.ok(u.GetIsMobile(c))
        c.isMobile=false
        T.eq(u.GetIsMobile(c),false)
        T.eq(u.CanAddBNetFriend(c,false,true,true),false)
        local seen={}
        H.stub(_G,"HouseListFrame",nil)
        local frame={InitWithContextData=function(_,...) seen.args={...} end}
        H.stub(C_AddOns,"LoadAddOn",function(name) seen.loaded=name HouseListFrame=frame end)
        H.stub(_G,"ShowUIPanel",function(f) seen.shown=f end)
        UnitPopupViewHousesButtonMixin:OnClick(c)
        T.eq(seen.loaded,"Blizzard_HouseList")
        T.ok(seen.shown==frame)
        T.same(seen.args,{"Guest-Other","Player-1",22,true})
        c.guid=nil
        c.isRafRecruit=true
        T.eq(u.GetFullPlayerName(c),era and "Guest-Other" or "Recruit-Realm")
        T.eq(u.GetGUID(c),"Partner")
        c.clubMemberInfo={presence=Enum.ClubMemberPresence.Offline}
        T.ok(u.IsPlayerOffline(c) and u.IsPlayerMobile(c))
        T.eq(u.IsPlayerOffline({}),false)
        if era then T.eq(u.GetBNetIDAccount({}),false) else T.eq(u.GetBNetIDAccount({}),nil) end
    end)
    test("unit action gaps: "..client.." marker radio toggles the same index off and captures original context",function()
        uisClient(client,H.uiSourceDir(client))
        local ctx={unit="player"}
        local root={}
        function root:CreateRadio(label,selected,click)
            return {label=label,selected=selected,click=click,AddInitializer=function(self,fn) self.init=fn end}
        end
        local star=UnitPopupRaidTarget1ButtonMixin
        local clear=UnitPopupRaidTargetNoneButtonMixin
        local desc=star:CreateMenuDescription(root,ctx)
        T.eq(desc.label,RAID_TARGET_1)
        T.ok(clear:IsChecked(ctx))
        T.eq(desc.click(),MenuResponse.Close)
        T.ok(desc.selected())
        T.eq(GetRaidTargetIndex("player"),1)
        local b=CreateFrame("Button")
        b.fontString=b:CreateFontString(nil, nil, "GameFontNormal")
        function b:AttachTexture()
            self.icon=self:CreateTexture()
            self.icon.SetSpriteSheetCell=function(_,cell) self.cell=cell end
            return self.icon
        end
        local w,h=desc.init(b)
        T.eq(h,20)
        T.ok(w>=60)
        T.eq(b.cell,1)
        T.eq(b.icon:GetTexture(),star:GetIcon())
        desc.click()
        T.ok(clear:IsChecked(ctx) and not desc.selected())
        for i=1,8 do T.eq(_G["UnitPopupRaidTarget"..i.."ButtonMixin"]:GetRaidTargetIndex(),i) end
    end)
    test("class role suggestions: "..client.." stock menu follows class and policy",function()
        local st=trackingClient(client)
        local c={unit="party1"}
        local lfg={classRoles={PRIEST={healer=true,damage=true},WARRIOR={tank=true}},showSetRole=true,roles={tank=true}}
        st.character.set({player={class="WARRIOR"},group={type="party",members={{name="Mira",class="PRIEST",player=true}}},lfg=lfg})
        T.same({UnitGetAvailableRoles("player")},{true,false,false})
        T.same({UnitGetAvailableRoles("party1")},{false,true,true})
        T.eq(select("#",UnitGetAvailableRoles("party2")),0)
        T.same({C_LFGList.GetAvailableRoles()},{true,false,false})
        T.ok(UnitPopupSelectRoleButtonMixin:CanShow(c))
        T.eq(UnitPopupSetRoleTankButton:IsEnabled(c),false)
        T.ok(UnitPopupSetRoleHealerButton:IsEnabled(c))
        lfg.softRoles=true
        lfg.showSetRole=false
        st.character.set({lfg=lfg})
        T.eq(UnitPopupSelectRoleButtonMixin:CanShow(c),false)
        T.ok(UnitPopupSetRoleTankButton:IsEnabled(c))
        T.same({UnitGetAvailableRoles("party1")},{false,true,true})
        for _,bad in ipairs({{softRoles=1},{showSetRole="yes"},{classRoles=false},
            {classRoles={UNKNOWN={}}},{classRoles={PRIEST={tank=1}}},{classRoles={PRIEST={dps=true}}}}) do
            T.raises(function() st.character.set({lfg=bad}) end,"lfg.")
        end
    end)
    test("unit action gaps: "..client.." role availability, selection, and report categories",function()
        uisClient(client,H.uiSourceDir(client))
        local c={unit="party1"}
        local player={unit="player"}
        local original=UnitGroupRolesAssigned("player")
        UnitPopupSetRoleTankButton:OnClick(player)
        T.eq(UnitGroupRolesAssigned("player"),"TANK")
        T.eq(UnitGroupRolesAssignedEnum("player"),Enum.LFGRole.Tank)
        T.ok(UnitPopupSetRoleTankButton:IsChecked(player))
        UnitPopupSetRoleNoneButton:OnClick(player)
        T.eq(UnitGroupRolesAssigned("player"),"NONE")
        T.eq(UnitSetRoleEnum("player",9999),false)
        UnitSetRole("player",original)
        local role,soft
        H.stub(_G,"AreClassRolesSoftSuggestions",function() return soft end)
        H.stub(_G,"UnitGetAvailableRoles",function() return false,true,false end)
        H.stub(_G,"UnitSetRoleEnum",function(unit,value) T.eq(unit,"party1") role=value end)
        H.stub(_G,"UnitGroupRolesAssignedEnum",function() return role end)
        T.eq(UnitPopupSetRoleTankButton:IsEnabled(c),false)
        T.eq(UnitPopupSetRoleHealerButton:IsEnabled(c),true)
        soft=true
        T.ok(UnitPopupSetRoleDpsButton:IsEnabled(c))
        T.eq(UnitPopupSetRoleHealerButton:OnClick(c),MenuResponse.Close)
        T.eq(role,Enum.LFGRole.Healer)
        T.ok(UnitPopupSetRoleHealerButton:IsChecked(c))
        UnitPopupSetRoleNoneButton:OnClick(c)
        T.ok(UnitPopupSetRoleNoneButton:IsChecked(c))
        T.eq(UnitPopupReportGroupMemberButtonMixin:GetReportType(),Enum.ReportType.GroupMember)
        T.eq(UnitPopupReportPetButtonMixin:GetReportType(),Enum.ReportType.Pet)
    end)
    test("unit action gaps: "..client.." invite routing respects full party, account and disabled entries",function()
        uisClient(client,H.uiSourceDir(client))
        local u=UnitPopupSharedUtil
        local full,seen=true,nil
        H.stub(C_PartyInfo,"IsPartyFull",function() return full end)
        H.stub(_G,"UnitIsGroupLeader",function() return false end)
        H.stub(ChatFrameUtil,"DisplaySystemMessageInPrimary",function(msg) seen=msg end)
        H.stub(era and _G or C_PartyInfo,era and "InviteToGroup" or "InviteUnit",function(name) seen=name end)
        H.stub(_G,"FriendsFrame_InviteOrRequestToJoin",function(guid,id) seen={guid,id} end)
        local c={name="Guest"}
        UnitPopupSuggestInviteButtonMixin:OnClick(c)
        T.eq(seen,ERR_GROUP_FULL)
        full=false
        UnitPopupInviteButtonMixin:OnClick(c)
        T.eq(seen,"Guest")
        c.accountInfo={gameAccountInfo={playerGuid="Player-1",gameAccountID=44}}
        UnitPopupBnetInviteButtonMixin:OnClick(c)
        T.same(seen,{"Player-1",44})
        T.eq(u.TryBNInvite({}),false)
        T.eq(u.IsEnabled(c,nil),false)
        local b=Mixin({},UnitPopupButtonBaseMixin)
        function b:IsDisabled() return true end
        T.eq(u.IsEnabled(c,b),false)
        T.eq(UnitPopupInviteButtonMixin:CanShow({isSelf=true}),false)
    end)
end
for _,client in ipairs({"era","forever"}) do
    test("unit action gaps: "..client.." clearing an attribute removes the case-insensitive key only",function()
        uisClient(client,H.uiSourceDir(client))
        local f=CreateFrame("Frame")
        f:SetAttribute("ping-receiver",true)
        f:SetAttribute("unrelated",4)
        local key
        f:SetScript("OnAttributeChanged",function(_,k,v) if v==nil then key=k end end)
        T.eq(f:ClearAttribute("PING-receiver"),true)
        T.eq(f:ClearAttribute("ping-receiver"),false)
        T.eq(f:GetAttribute("ping-receiver"),nil)
        T.eq(f:GetAttribute("unrelated"),4)
        T.eq(key,nil)
        f:SetAttributeNoHandler("other",false)
        T.eq(f:ClearAttribute("other"),true)
        f:ClearAttributes()
        T.eq(f:GetAttribute("unrelated"),nil)
        T.eq(key,nil)
        local calls=0
        f:SetScript("OnAttributeChanged",function(self,k)
            calls=calls+1
            if calls==1 then self:ClearAttribute(k) end
        end)
        f:SetAttribute("invoke",{})
        T.eq(calls,1)
        T.eq(f:GetAttribute("invoke"),nil)
        local locked=CreateFrame("Button",nil,UIParent,"SecureActionButtonTemplate")
        locked:SetAttribute("test",1)
        H.stub(_G,"InCombatLockdown",function() return true end)
        T.raises(function() locked:ClearAttribute("test") end,"protected frame")
        T.raises(function() locked:ClearAttributes() end,"protected frame")
        T.eq(locked:GetAttribute("test"),1)
    end)
end
for _,client in ipairs({"era","forever"}) do
    local label="widget clear gaps: "..client.." "
    test(label.."script clear removes XML, replacement and hook handlers but keeps intrinsic dispatch",function()
        local st=uisClient(client,H.uiSourceDir(client))
        local seen={}
        st.frames.addonTemplates.ClearScriptProbe={scripts={
            {handler="OnHide",compiled=function() seen[#seen+1]="xml" end},
        }}
        local f=CreateFrame("Frame",nil,UIParent,"ClearScriptProbe")
        f:SetScript("OnShow",function() seen[#seen+1]="lua" end)
        f:HookScript("OnShow",function() seen[#seen+1]="hook" end)
        f:Hide()
        f:Show()
        T.same(seen,{"xml","lua","hook"})
        f:ClearScripts()
        T.eq(f:GetScript("OnShow"),nil)
        T.eq(f:GetScript("OnHide"),nil)
        f:Hide()
        f:Show()
        T.eq(#seen,3)
        local intrinsic=CreateFrame("EventFrame",nil,UIParent)
        intrinsic:RegisterCallback("OnHide",function() seen[#seen+1]="base" end)
        intrinsic:SetScript("OnHide",function() seen[#seen+1]="override" end)
        intrinsic:ClearScripts()
        intrinsic:Hide()
        T.same(seen,{"xml","lua","hook","base"})
    end)
    test(label.."parent keys release aliases without deleting a replacement child",function()
        uisClient(client,H.uiSourceDir(client))
        local p=CreateFrame("Frame")
        local a,b=CreateFrame("Frame",nil,p),CreateFrame("Frame",nil,p)
        a:SetParentKey("First")
        a:SetParentKey("Second")
        T.ok(p.First==a and p.Second==a)
        a:SetParentKey("Final",true)
        T.eq(rawget(p,"First"),nil)
        T.eq(rawget(p,"Second"),nil)
        T.eq(a:GetParentKey(),"Final")
        b:SetParentKey("Final")
        a:ClearParentKey()
        T.ok(rawget(p,"Final")==b)
        T.eq(a:GetParentKey(),nil)
        b:ClearParentKey()
        T.eq(rawget(p,"Final"),nil)
        T.eq(b:GetParentKey(),nil)
        T.ok(b:GetParent()==p)
    end)
    test(label.."clearing selection preserves the text and cursor position",function()
        uisClient(client,H.uiSourceDir(client))
        local e=CreateFrame("EditBox")
        e:SetText("abcdef")
        e:SetCursorPosition(3)
        e:HighlightText(1,4)
        e:ClearHighlightText()
        e:Insert("!")
        T.eq(e:GetText(),"abc!def")
        e:HighlightText(1,4)
        e:Insert("X")
        T.eq(e:GetText(),"aXdef")
    end)
    test(label.."fog clears all channels on the chosen model",function()
        uisClient(client,H.uiSourceDir(client))
        local a,b=CreateFrame("PlayerModel"),CreateFrame("PlayerModel")
        local function read(m) return {m:GetFogNear(),m:GetFogFar(),m:GetFogColor()} end
        local default=read(a)
        for _,m in ipairs({a,b}) do
            m:SetFogColor(.2,.3,.4,.5)
            m:SetFogNear(3)
            m:SetFogFar(50)
        end
        a:ClearFog()
        T.same(read(a),default)
        T.same(read(b),{3,50,.2,.3,.4,.5})
    end)
    test(label.."slice and radial resets keep the texture and independent vertex offsets",function()
        uisClient(client,H.uiSourceDir(client))
        local t=UIParent:CreateTexture()
        t:SetTexture(778)
        local margins={t:GetTextureSliceMargins()}
        local mode=t:GetTextureSliceMode()
        t:SetTextureSliceMargins(2,3,4,5)
        t:SetTextureSliceMode(1)
        t:SetVertexOffset(1,2,3)
        t:ClearTextureSlice()
        T.same({t:GetTextureSliceMargins()},margins)
        T.eq(t:GetTextureSliceMode(),mode)
        T.eq(t:GetTexture(),778)
        T.same({t:GetVertexOffset(1)},{2,3})
        t:ClearVertexOffsets()
        T.same({t:GetVertexOffset(1)},{0,0})
        if client=="forever" then
            local function radial()
                return {t:GetRadialProgressBarStartOffset(),t:GetRadialProgressBarEndOffset(),
                    t:GetRadialProgressBarFeather(),t:GetRadialProgressBarPercent(),t:GetRadialProgressBarReverse()}
            end
            local original=radial()
            t:SetRadialProgressBarStartOffset(.1)
            t:SetRadialProgressBarEndOffset(.8)
            t:SetRadialProgressBarFeather(.2)
            t:SetRadialProgressBarPercent(.6)
            t:SetRadialProgressBarReverse(true)
            T.same(radial(),{.1,.8,.2,.6,true})
            t:ClearRadialProgressBar()
            T.same(radial(),original)
            T.eq(t:GetTexture(),778)
        end
    end)
    test(label.."named texture does not reattach after the button releases it",function()
        uisClient(client,H.uiSourceDir(client))
        local b=CreateFrame("Button")
        for _,kind in ipairs({"Normal","Pushed","Disabled","Highlight"}) do
            local t=b:CreateTexture()
            t:SetTexture(987)
            b[kind.."Texture"]=t
            local get=b["Get"..kind.."Texture"]
            T.ok(get(b)==t)
            b["Set"..kind.."Texture"](b,45)
            T.eq(get(b):GetTexture(),45)
            b["Clear"..kind.."Texture"](b)
            T.ok(get(b)~=t)
            T.ok(b[kind.."Texture"]==t)
            b["Set"..kind.."Texture"](b,55)
            T.eq(get(b):GetTexture(),55)
        end
    end)
end
test("widget clear gaps: generic clear requires a corresponding setter slot",function()
    local frames={l9=true,real=true,state9={ClearExample={"clr","Example"}},returns={ClearExample={}}}
    T.eq(H.memberClass(frames,"ClearExample"),"defaulted")
    local called
    frames.st={onDefault=function(path) called=path end}
    H.state9.member(frames,"ClearExample")({})
    T.eq(called,"widgetMethods.ClearExample")
    frames.state9.SetExample={"s","Example!"}
    T.eq(H.memberClass(frames,"ClearExample"),"defaulted")
    frames.state9.SetExample={"s","Example"}
    T.eq(H.memberClass(frames,"ClearExample"),"modeled")
end)
for _,client in ipairs({"era","forever"}) do
    local label="client panel gaps: "..client.." "
    local function errorPanel()
        local f=Mixin(CreateFrame("Frame"),ScriptErrorsFrameMixin)
        f:Hide()
        f.Title=f:CreateFontString(nil, nil, "GameFontNormal")
        f.IndexLabel=f:CreateFontString(nil, nil, "GameFontNormal")
        f.PreviousError=CreateFrame("Button",nil,f)
        f.NextError=CreateFrame("Button",nil,f)
        f.ScrollFrame=CreateFrame("ScrollFrame",nil,f)
        f.ScrollFrame.Text=CreateFrame("EditBox",nil,f.ScrollFrame)
        f:SetScript("OnShow",f.OnShow)
        f:OnLoad()
        return f
    end
    test(label.."error panel groups by stack, keeps first locals and cycles separate messages",function()
        uisClient(client,H.uiSourceDir(client))
        H.stub(_G,"GetCVarBool",function(k) return k=="scriptErrors" end)
        local logs={}
        H.stub(_G,"PrintToDebugWindow",function(v) logs[#logs+1]=v end)
        local f=errorPanel()
        f:DisplayMessageInternal("Repeated",0,"A","first")
        T.ok(f:IsShown())
        T.eq(f:GetCount(),1)
        T.eq(f:GetDisplayedIndex(),1)
        T.ok(not f.PreviousError:IsEnabled())
        f:DisplayMessageInternal("Repeated",0,"A","second")
        T.eq(f:GetErrorData(1).count,2)
        T.eq(f:GetErrorData(1).locals,"first")
        f:DisplayMessageInternal("Repeated",0,"B")
        T.eq(f:GetCount(),2)
        T.eq(f:GetDisplayedIndex(),1)
        T.eq(f:GetErrorData(2).locals,"<none>")
        T.eq(f.IndexLabel:GetText(),"1 / 2")
        T.ok(f.NextError:IsEnabled())
        f:Warn("Warning")
        f.PreviousError:Click()
        T.eq(f:GetDisplayedIndex(),3)
        T.ok(f:GetEditBox():GetText():find("Warning",1,true))
        T.ok(not f:GetEditBox():GetText():find("Stack",1,true))
        f.NextError:Click()
        T.eq(f:GetDisplayedIndex(),1)
        T.ok(f:GetEditBox():GetText():find("first",1,true))
        T.eq(f:GetEditBox():GetCursorPosition(),0)
        T.same(logs,{"Repeated","Repeated","Warning"})
    end)
    test(label.."registered handlers observe runner errors without swallowing or replacing them",function()
        local st=uisClient(client,H.uiSourceDir(client))
        H.stub(_G,"GetCVarBool",function() return false end)
        local f=errorPanel()
        T.raises(function() CallErrorHandler("panel failure") end,"panel failure")
        T.eq(#st.handled,1)
        T.eq(f:GetCount(),1)
        T.eq(f:GetErrorData(1).message,"panel failure")
        T.ok(not f:IsShown())
        f:GetScript("OnEvent")(f,"LUA_WARNING","warn")
        T.eq(f:GetErrorData(2).messageType,1)
        seterrorhandler(function(message) return "replacement "..message end)
        T.eq(CallErrorHandler("custom"),"replacement custom")
        T.eq(f:GetCount(),2)
    end)
    test(label.."pending errors flush once in order and isolate a failing listener",function()
        uisClient(client,H.uiSourceDir(client))
        H.stub(_G,"issecure",function() return false end)
        T.ok(not pcall(AddLuaErrorHandler,function() end))
        H.stub(_G,"issecure",function() return true end)
        local pending,seen={},{}
        H.stub(_G,"RunNextFrame",function(fn) pending[#pending+1]=fn end)
        local queue=Mixin({},ScriptErrorsMixin)
        queue:Init()
        queue:AddUnhandledError("one","A","L")
        queue:AddUnhandledError("two","B","M")
        T.eq(#pending,1)
        pending[1]()
        T.eq(#pending,2)
        AddLuaErrorHandler(function() error("listener") end)
        AddLuaErrorHandler(function(msg,stack,vars) seen[#seen+1]=msg..stack..vars end)
        pending[2]()
        T.same(seen,{"oneAL","twoBM"})
        T.eq(#queue.unhandledErrors,0)
        T.eq(queue.isErrorHandlingDeferred,false)
    end)
    test(label.."store attributes keep context, selection and escape result without re-sending show",function()
        uisClient(client,H.uiSourceDir(client))
        local events={}
        H.stub(C_StorePublic,"EventStoreUISetShown",function(on,key) events[#events+1]={on,key} end)
        local api=CatalogShopInboundInterface
        api.SetShown(true,42)
        T.ok(api.IsShown())
        T.eq(CatalogShopFrame:GetAttribute("contextkey"),"42")
        api.SetShown(true,77)
        T.eq(CatalogShopFrame:GetAttribute("contextkey"),"77")
        T.same(events,{{true,"42"}})
        api.SelectBoost(3,"test","Player-1")
        T.same(CatalogShopFrame:GetAttribute("selectboost"),{boostType=3,reason="test",guid="Player-1"})
        api.SelectSpecificProduct(19)
        T.eq(CatalogShopFrame.linkProductID,19)
        CatalogShopFrame.CatalogShopErrorFrame:Show()
        T.ok(api.EscapePressed() and api.IsShown())
        CatalogShopFrame.CatalogShopErrorFrame:Hide()
        T.ok(api.EscapePressed() and not api.IsShown())
        T.eq(api.EscapePressed(),false)
        api.SetShown(false)
        T.eq(#events,1)
        api.SetTokenCategory()
        T.eq(CatalogShopFrame.linkTag,CatalogShopConstants.CategoryLinks.Services)
    end)
    test(label.."load helpers preserve client return shape and never open the Era death panel",function()
        uisClient(client,H.uiSourceDir(client))
        local calls={}
        H.stub(_G,client=="era" and "UIParentLoadAddOn" or "LoadAddOnWithErrorHandling",function(name)
            calls[#calls+1]=name
            return true
        end)
        local n=client=="era" and 0 or 1
        T.eq(select("#",APIDocumentation_LoadUI()),n)
        T.eq(select("#",DeathRecap_LoadUI()),n)
        if client=="era" then OpenDeathRecapUI(17) end
        T.same(calls,{"Blizzard_APIDocumentationGenerated","Blizzard_DeathRecap"})
    end)
end
for _,client in ipairs({"era","forever"}) do
    test("client panel gaps: "..client.." dump reads identifiers and fields without executing text",function()
        local st=uisClient(client,H.uiSourceDir(client))
        local seen,fallback={},nil
        H.stub(st,"onDefault",function(name) fallback=name end)
        H.stub(DEFAULT_CHAT_FRAME,"AddMessage",function() end)
        DevTools_AddMessageHandler(function(msg) seen[#seen+1]=msg end)
        H.stub(_G,"PanelProbe",43)
        DevTools_DumpCommand("PanelProbe")
        T.eq(seen[1],"Dump: PanelProbe")
        T.ok(seen[2]:find("43",1,true))
        H.stub(_G,"PanelProbe",{child={field=89}})
        DevTools_DumpCommand("PanelProbe.child.field")
        T.eq(seen[3],"Dump: value=PanelProbe.child.field")
        T.ok(seen[4]:find("89",1,true))
        T.eq(fallback,nil)
        local invoked=false
        H.stub(_G,"PanelCall",function() invoked=true end)
        DevTools_DumpCommand("PanelCall()")
        T.eq(invoked,false)
        T.eq(fallback,"DevTools_DumpCommand")
    end)
    test("client panel gaps: "..client.." display settings follow active client controls",function()
        local st=uisClient(client,H.uiSourceDir(client))
        local seen,proxies={},{}
        H.stub(Settings,"RegisterProxySetting",function(_,name,_,_,_,get,set)
            proxies[name]={get=get,set=set}
            return proxies[name]
        end)
        H.stub(Settings,"CreateCheckbox",function() end)
        H.stub(Settings,"SetupCVarCheckbox",function(_,key) seen[#seen+1]=key end)
        H.stub(Settings,"SetupCVarDropdown",function(_,key) seen[#seen+1]=key end)
        H.stub(CVarCallbackRegistry,"RegisterCallback",function() end)
        H.stub(C_GameRules,"IsHardcoreActive",function() return false end)
        if client=="era" then
            H.stub(C_Engraving,"IsEngravingEnabled",function() return false end)
            H.stub(_G,"GetClassicExpansionLevel",function() return 0 end)
            H.stub(_G,"ClassicExpansionAtLeast",function() return false end)
        end
        InterfaceOverrides.AdjustDisplaySettings({})
        if client=="era" then
            T.ok(proxies.PROXY_SHOW_HELM and proxies.PROXY_SHOW_CLOAK)
            proxies.PROXY_SHOW_HELM.set(false)
            T.eq(proxies.PROXY_SHOW_HELM.get(),false)
            T.eq(proxies.PROXY_SHOW_CLOAK.get(),true)
            proxies.PROXY_SHOW_CLOAK.set(false)
            T.eq(ShowingCloak(),false)
            T.eq(seen[1],"instantQuestText")
            T.eq(seen[#seen],"useClassicGuildUI")
        else
            T.same(seen,{"showLoadingScreenTips","instantQuestText","displayFreeBagSlots"})
            T.ok(InterfaceOverrides.HasCooldownViewer() and InterfaceOverrides.HasSwingTimer())
            T.eq(InterfaceOverrides.HasAssistedCombat(),false)
        end
        ShowHelm(true)
        ShowCloak(false)
        T.same({ShowingHelm(),ShowingCloak()},{true,false})
        ShowHelm(false)
        ShowCloak(true)
        T.same({ShowingHelm(),ShowingCloak()},{false,true})
        st.character.reset()
        T.same({ShowingHelm(),ShowingCloak()},{true,true})
    end)
end
test("client panel gaps: era raid options keep child predicates live",function()
    uisClient("era",H.uiSourceDir("era"))
    local items,dropdown={},{}
    local layout={AddInitializer=function() end}
    H.stub(Settings,"CreatePanelInitializer",function() return {} end)
    H.stub(Settings,"RegisterCVarSetting",function() return {} end)
    H.stub(Settings,"SetupCVarColorSwatch",function() end)
    H.stub(_G,"CreateSettingsCheckboxWithColorSwatchInitializer",function() return {} end)
    local function control(_,key,_,options)
        local row={GetValue=function(self) return self.value end,
            SetParentInitializer=function(self,p,check) self.parent=p self.enabled=check end}
        items[key]=row
        dropdown[key]=options
        return row,row
    end
    H.stub(Settings,"SetupCVarCheckbox",control)
    H.stub(Settings,"SetupCVarDropdown",control)
    InterfaceOverrides.CreateRaidFrameSettings({},layout)
    local child=items.raidFramesDisplayOnlyHealerPowerBars
    T.ok(child and child.parent==items.raidFramesDisplayPowerBars)
    child.parent.value=true
    T.ok(child.enabled())
    child.parent.value=false
    T.eq(child.enabled(),false)
    local overlay=items.raidFramesDispelIndicatorOverlay
    overlay.parent.value=Enum.RaidDispelDisplayType.Disabled
    T.eq(overlay.enabled(),false)
    overlay.parent.value=Enum.RaidDispelDisplayType.DisplayAll
    T.ok(overlay.enabled())
    T.eq(#dropdown.raidFramesHealthText(),4)
end)
for _,client in ipairs({"era","forever"}) do
    test("client panel gaps: "..client.." stock frame receives errors without swallowing failures",function()
        uisClient(client,H.uiSourceDir(client))
        local f=ScriptErrorsFrame
        T.eq(f:GetCount(),0)
        H.stub(_G,"GetCVarBool",function() return true end)
        T.raises(function() CallErrorHandler("probe") end,"probe")
        T.eq(f:GetErrorData(1).message,"probe")
        T.ok(f:IsShown())
    end)
end
for _,client in ipairs({"era","forever"}) do
    test("hook coverage: "..client.." direct empty callbacks lower confidence and keep overrides",function()
        local st=uisClient(client,H.uiSourceDir(client))
        local stop=H.recordEmptyCalls(st,{"@tests/"})
        WorldQuestPinMixin:OnAcquired()
        IconSelectorPopupFrameTemplateMixin:Update()
        local pin=Mixin({},WorldQuestPinMixin)
        function pin:OnAcquired() return 42 end
        T.eq(pin:OnAcquired(),42)
        local seen={}
        for _,row in ipairs(stop()) do
            if row.defaulted then seen[row.name]=row.count end
        end
        T.eq(seen["WorldQuestPinMixin.OnAcquired"],1)
        T.eq(seen["IconSelectorPopupFrameTemplateMixin.Update"],1)
    end)
end
for _,client in ipairs({"era","forever"}) do
    local label="secure click gaps: "..client.." "
    local function button()
        local st=uisClient(client,H.uiSourceDir(client))
        H.stub(_G,"GetCVarBool",function(key) return key=="ActionButtonUseKeyDown" end)
        return CreateFrame("Button",nil,UIParent,"SecureActionButtonTemplate"),st
    end
    test(label.."explicit false beats CVar and secure mouse waits for release",function()
        local b=button()
        T.ok(SecureActionButton_ShouldUseOnKeyDown(b))
        T.eq(SecureActionButton_OnClick(b,"LeftButton",true),true)
        T.eq(SecureActionButton_OnClick(b,"LeftButton",false),false)
        T.eq(SecureActionButton_OnClick(b,"LeftButton",true,false,true),false)
        T.eq(SecureActionButton_OnClick(b,"LeftButton",false,false,true),true)
        b:SetAttribute("useOnKeyDown",false)
        T.eq(SecureActionButton_ShouldUseOnKeyDown(b),false)
        T.eq(SecureActionButton_OnClick(b,"LeftButton",true),false)
        T.eq(SecureActionButton_OnClick(b,"LeftButton",false),true)
    end)
    test(label.."down and friendly remaps resolve unit again and release uses typerelease",function()
        local b=button()
        H.stub(_G,"UnitCanAttack",function() return false end)
        H.stub(_G,"UnitCanAssist",function(_,unit) return unit=="party1" end)
        H.stub(_G,"UnitExists",function(unit) return unit=="player" end)
        b:SetAttribute("pressAndHoldAction",true)
        b:SetAttribute("downbutton1","RightButton")
        b:SetAttribute("unit2","party1")
        b:SetAttribute("helpbutton2","friend")
        b:SetAttribute("unit-friend","player")
        b:SetAttribute("type-friend","inspectTest")
        local seen
        b:SetAttribute("_inspectTest-friend",function(self,unit,key,press,down)
            T.eq(self,b)
            seen={unit,key,press,down}
        end)
        b:SetAttribute("typerelease1","attribute")
        b:SetAttribute("attribute-name1","released")
        b:SetAttribute("attribute-value1",42)
        T.eq(SecureActionButton_OnClick(b,"LeftButton",true,true),true)
        T.same(seen,{"player","friend",true,true})
        T.eq(b:GetAttribute("released"),nil)
        T.eq(SecureActionButton_OnClick(b,"LeftButton",false,true),true)
        T.eq(b:GetAttribute("released"),42)
    end)
    test(label.."missing units suppress dispatch and native actions report defaults",function()
        local b,st=button()
        H.stub(_G,"UnitExists",function() return false end)
        H.stub(_G,"UnitCanAttack",function() return false end)
        H.stub(_G,"UnitCanAssist",function() return false end)
        b:SetAttribute("unit","party3")
        b:SetAttribute("type","macro")
        b:SetAttribute("_macro",function() error("reserved handler") end)
        local stop=H.recordEmptyCalls(st,{"@tests/"})
        T.eq(SecureActionButton_OnClick(b,"LeftButton",true),true)
        T.eq(#st.peekEmptyCalls(),0)
        b:SetAttribute("unit","none")
        T.eq(SecureActionButton_OnClick(b,"LeftButton",true),true)
        local rows=stop()
        T.eq(rows[1].name,"SecureActionButton_OnClick")
        T.eq(rows[1].defaulted,true)
        T.eq(rows[1].count,1)
    end)
end
for _,client in ipairs({"era","forever"}) do
    test("region layer gaps: "..client.." creation preserves layer and signed sublevel",function()
        uisClient(client,H.uiSourceDir(client))
        local f=CreateFrame("Frame")
        for _,key in ipairs({"CreateTexture","CreateMaskTexture","CreateLine"}) do
            local region=f[key](f,nil,"BACKGROUND",nil,-2)
            T.same({region:GetDrawLayer()},{"BACKGROUND",-2})
            region:SetDrawLayer("BORDER",1)
            T.same({region:GetDrawLayer()},{"BORDER",1})
            T.same({f[key](f,nil,nil,nil,3):GetDrawLayer()},{"ARTWORK",3})
        end
        T.same({f:CreateFontString(nil,"OVERLAY","GameFontNormal"):GetDrawLayer()},{"OVERLAY",0})
        T.same({f:CreateTexture():GetDrawLayer()},{"ARTWORK",0})
    end)
    test("secure click gaps: "..client.." release callback is insecure and failure restores context",function()
        local st=uisClient(client,H.uiSourceDir(client))
        H.taint(st)
        local b=CreateFrame("Button")
        b:SetAttribute("useOnKeyDown",false)
        b:SetAttribute("type","test")
        local prior=issecure()
        b:SetAttribute("_test",function(_,_,_,press,down)
            T.eq(issecure(),false)
            T.eq(press,false)
            T.eq(down,false)
            error("handler failed")
        end)
        T.raises(function() SecureActionButton_OnClick(b,"LeftButton",false,true) end,"handler failed")
        T.eq(issecure(),prior)
    end)
end
for _,client in ipairs({"era","forever"}) do
    local label="initializer gaps: "..client.." "
    local function start() return uisClient(client,H.uiSourceDir(client)) end
    test(label.."direct constructors and public rows preserve factory identity",function()
        start()
        local row=CreateFromMixins(SettingsListElementInitializer)
        local data={name="Unit",tooltip="Fixture"}
        row:Init("CTRow",data)
        T.eq(row:GetData(),data)
        T.eq(row:GetName(),"Unit")
        T.eq(row:GetTooltip(),"Fixture")
        T.eq(row:GetTemplate(),"CTRow")
        T.ok(row:IsTemplate("CTRow"))
        T.eq(select("#",row:GetExtent()),1)
        T.eq(row:GetExtent(),nil)
        local seen={}
        local frame={Init=function(_,owner) seen.init=owner end,Release=function(_,owner) seen.done=owner end}
        row:Factory(function(template,owner) seen.template=template; seen.owner=owner end,row)
        row:InitFrame(frame)
        row:Resetter(frame)
        T.eq(seen.template,"CTRow")
        for _,k in ipairs({"owner","init","done"}) do T.eq(seen[k],row) end
        local public=Settings.CreateElementInitializer("Other",{})
        T.ok(public:IsTemplate("Other"))
        public:SetKioskProtected()
        T.ok(public:IsKioskProtected())
        T.eq(row:IsKioskProtected(),nil)
        local function intercept() return false end
        public:SetSettingIntercept(intercept)
        T.eq(public:GetSettingIntercept(),intercept)
        T.eq(row:GetSettingIntercept(),nil)
    end)
    test(label.."events, predicates and search state are receiver specific",function()
        start()
        local a=Settings.CreateElementInitializer("Test",{})
        local b=CreateFromMixins(SettingsListElementInitializer)
        b:Init("Other")
        T.raises(function() b:SetParentInitializer(b) end,"cannot be self")
        local enabled=false
        b:SetParentInitializer(a,function() return enabled end)
        T.eq(b:EvaluateModifyPredicates(),false)
        b:AddEvaluateStateCVar("sound")
        b:AddEvaluateStateFrameEvent("PLAYER_LOGIN")
        b:AddEvaluateStateFrameEvent("CVAR_UPDATE")
        T.same(b:GetEvaluateStateCVars(),{"sound"})
        T.same(b:GetEvaluateStateFrameEvents(),{"PLAYER_LOGIN","CVAR_UPDATE"})
        T.eq(a:GetEvaluateStateFrameEvents(),nil)
        b:AddSearchTags(false,"","Unit.Name")
        b:AddShownPredicate(function() return enabled end)
        T.eq(b:ShouldShow(),false)
        T.eq(b:MatchesSearchTags({"UNIT."}),4)
        T.eq(a:MatchesSearchTags({"UNIT."}),nil)
        b:SetSearchIgnoredInLayout(a)
        T.eq(b:IsSearchIgnoredInLayout(a),true)
        enabled=true
        T.ok(b:ShouldShow() and b:EvaluateModifyPredicates())
        local section=CreateSettingsExpandableSectionInitializer("Section")
        T.eq(section:GetName(),"Section")
        T.eq(section:GetTemplate(),"SettingsExpandableSectionTemplate")
        T.raises(function() section:GetExtent() end,"Implement GetExtent")
    end)
    test(label.."new tags consult current build predicates and track seen state",function()
        start()
        local version=GetBuildInfo()
        local enabled=false
        NewSettings[version]={"ctTag"}
        NewSettingsPredicates.ctTag=function() return enabled end
        local panel=CreateFromMixins(SettingsListPanelInitializer)
        panel:Init("Test",{newTagID="ctTag"})
        T.eq(panel:IsNewTagShown(),false)
        panel:MarkSettingAsSeen()
        T.eq(NewSettingsSeen.ctTag,nil)
        enabled=true
        T.ok(panel:IsNewTagShown())
        T.ok(CurrentVersionHasNewUnseenSettings())
        local row=Settings.CreateElementInitializer("Test",{setting={GetVariable=function() return "ctTag" end}})
        T.ok(row:IsNewTagShown())
        row:MarkSettingAsSeen()
        T.eq(NewSettingsSeen.ctTag,true)
        T.eq(CurrentVersionHasNewUnseenSettings(),false)
        T.ok(row:IsNewTagShown())
        if client=="forever" then
            T.eq(IsUnseenNewSettingInCurrentVersion("ctTag"),false)
            T.eq(IsUnseenNewSettingInCurrentVersion("missing"),nil)
        end
    end)
    test(label.."mirrored combat options share setting state and client flags",function()
        start()
        local r=Settings.RaidSelfHighlightInitializer
        T.eq(r:GetTemplate(),"SettingsDropdownControlTemplate")
        local setting=r:GetSetting()
        T.eq(setting:GetVariable(),"PROXY_SELF_HIGHLIGHT")
        T.eq(Settings.GetSetting("PROXY_SELF_HIGHLIGHT"),setting)
        setting:SetValue(client=="era" and 3 or 5)
        T.ok(GetCVarBool("findYourselfModeCircle"))
        T.ok(GetCVarBool("findYourselfModeIcon"))
        T.eq(#r:GetOptions()(),client=="era" and 4 or 8)
        if client=="era" then T.eq(Settings.ClickCastInitializer,nil); return end
        T.eq(GetCVarBool("findYourselfModeOutline"),false)
        T.eq(Settings.ClickCastInitializer:IsKioskProtected(),true)
        T.eq(Settings.QuickKeybindInitializer:IsKioskProtected(),nil)
        local ping=Settings.PingSoundsInitializer:GetData()
        T.eq(ping.cbSetting:GetVariable(),"Sound_EnablePingSounds")
        T.eq(ping.sliderSetting:GetVariable(),"Sound_PingVolume")
        local opacity=Settings.SpellAlertOpacityInitializer:GetSetting()
        opacity:SetValue(.25)
        T.ok(GetCVarBool("displaySpellActivationOverlays"))
        opacity:SetValue(0)
        T.eq(GetCVarBool("displaySpellActivationOverlays"),false)
        for _,name in ipairs({"EmpoweredTapControls","PressAndHoldCasting","OccludedSilhouettePlayer"}) do
            local obj=Settings[name.."Initializer"]:GetSetting()
            T.eq(Settings.GetSetting(obj:GetVariable()),obj)
        end
    end)
end
for _,client in ipairs({"era","forever"}) do
    test("initializer gaps: "..client.." combined controls preserve both settings and callbacks",function()
        uisClient(client,H.uiSourceDir(client))
        local flag={GetName=function() return "Flag" end}
        local amount,options={},{}
        local s=CreateSettingsCheckboxSliderInitializer(flag,"Enabled","Toggle",amount,options,"Volume","Level","tag")
        T.eq(s:GetTemplate(),"SettingsCheckboxSliderControlTemplate")
        T.eq(s:GetData().cbSetting,flag)
        T.eq(s:GetData().sliderSetting,amount)
        T.eq(s:GetData().sliderOptions,options)
        T.eq(s:GetData().newTagID,"tag")
        T.eq(s:MatchesSearchTags({"VOLUME"}),5)
        local d=CreateSettingsCheckboxDropdownInitializer(flag,"Enabled","Toggle",amount,options,"Mode","Choose")
        T.eq(d:GetTemplate(),"SettingsCheckboxDropdownControlTemplate")
        T.eq(d:GetData().dropdownSetting,amount)
        T.eq(d:GetData().dropdownOptions,options)
        T.eq(d:GetData().dropDownTooltip,"Choose")
        T.eq(CreateSettingsListSearchCategoryInitializer(amount):GetData().category,amount)
        T.eq(CreateSettingsAddOnDisabledLabelInitializer():GetTemplate(),"SettingsAddOnDisabledLabelTemplate")
        if client=="forever" then
            T.eq(Settings.PingSoundsInitializer:MatchesSearchTags({PING_VOLUME:upper()}),#PING_VOLUME-1)
            T.eq(Settings.ClickCastInitializer:MatchesSearchTags({CLICK_BIND_MODE:upper()}),#CLICK_BIND_MODE-1)
        end
    end)
end
for _,client in ipairs({"era","forever"}) do
    local label="scroll layout gaps: "..client.." "
    local function sample()
        trackingClient(client)
        local viewport=CreateFrame("Frame")
        viewport:SetSize(80,60)
        local target=CreateFrame("Frame",nil,viewport)
        target:SetSize(80,60)
        local box={offset=0,visible=20,width=87}
        function box:GetWidth() return self.width end
        function box:GetLeftPadding() return 3 end
        function box:GetRightPadding() return 4 end
        function box:GetUpperPadding() return 2 end
        function box:GetExtentPadding() return 5 end
        function box:GetDerivedScrollOffset() return self.offset end
        function box:GetVisibleExtent() return self.visible end
        function box:GetScrollTarget() return target end
        function box:SetFrameExtent(f,n) f:SetHeight(n) end
        return box
    end
    test(label.."sequence sizes and virtual ranges respect tallest rows and fill width",function()
        local box=sample()
        local view=CreateAndInitFromMixin(ScrollBoxListSequenceViewMixin,2,3,3,4,5,6)
        view:SetScrollBox(box)
        view:SetElementInitializer("Frame",function() end)
        local rows={{40,10},{35,20},{0,13},{25,8},{35,11}}
        view:SetDataProvider(CreateDataProvider(rows))
        local calls=0
        view:SetElementSizeCalculator(function(i,data) calls=calls+1; return unpack(data) end)
        view:RecalculateExtent(box)
        T.eq(calls,5)
        T.eq(view:GetExtent(),61)
        T.eq(view:GetExtentUntil(box,2),0)
        T.eq(view:GetExtentUntil(box,3),26)
        T.eq(view:GetExtentUntil(box,5),45)
        T.eq(view:GetExtentTo(box,4),53)
        T.same({view:CalculateDataIndices(box)},{1,2})
        box.offset,box.visible=23,18
        T.same({view:CalculateDataIndices(box)},{3,3})
        box.offset=47
        T.same({view:CalculateDataIndices(box)},{4,5})
        T.eq(calls,5)
        view:SetVirtualized(false)
        T.same({view:CalculateDataIndices(box)},{1,5})
        box.width=7
        T.same({view:CalculateDataIndices(box)},{0,0})
        view:ClearCachedData()
        T.same({view:GetElementSize(2)},{0,0})
    end)
    test(label.."grid stride contracts with spacing and fixed sizes clamp",function()
        local box=sample()
        local v=CreateAndInitFromMixin(ScrollBoxListGridViewMixin,3,2,3,3,4,5,6)
        v:SetScrollBox(box)
        v:SetElementSize(0,-4)
        T.same({v:GetIdenticalElementSize()},{1,1})
        v:SetElementSize(26,14)
        v:SetStrideExtent(26)
        T.eq(v:GetStride(),2)
        T.eq(v:GetIdenticalStrideExtent(),14)
        v:SetStrideExtent(nil)
        T.eq(v:GetStride(),3)
        T.eq(v:GetExtentSpacing(),6)
        v:SetGridLayoutDirection(GridLayoutMixin.Direction.TopLeftToBottomRight)
        T.eq(v:GetGridLayoutDirection(),GridLayoutMixin.Direction.TopLeftToBottomRight)
    end)
    test(label.."frames stay attached to unchanged data and reset before release",function()
        local box=sample()
        local v=CreateAndInitFromMixin(ScrollBoxListLinearViewMixin,0,0,0,0,0)
        v:SetScrollBox(box)
        local events={}
        for _,event in ipairs({"OnAcquiredFrame","OnInitializedFrame","OnReleasedFrame"}) do
            v:RegisterCallback(event,function(_,frame,data)
                T.eq(frame:GetElementData(),data)
                events[#events+1]=event..data.id
            end,events)
        end
        v:SetElementExtent(10)
        v:SetElementInitializer("Frame",function(f,data) f.identity=data.id end)
        v:SetElementResetter(function(f,data)
            T.eq(f.identity,data.id)
            events[#events+1]="reset"..data.id
        end)
        local rows={{id="A"},{id="B"},{id="C"}}
        v:SetDataProvider(CreateDataProvider(rows))
        local a,b=1,2
        v.CalculateDataIndices=function() return a,b end
        T.ok(v:ValidateDataRange(box))
        T.eq(#v:GetFrames(),2)
        T.eq(v:GetFrames()[1].identity,nil)
        v:InvokeInitializers()
        T.eq(#events,4)
        local kept=v:GetFrames()[2]
        T.eq(v:ValidateDataRange(box),false)
        a,b=2,3
        T.ok(v:ValidateDataRange(box))
        T.eq(v:GetFrames()[1],kept)
        T.eq(events[5],"resetA")
        T.eq(events[6],"OnReleasedFrameA")
        T.eq(events[7],"OnAcquiredFrameC")
        v:InvokeInitializers()
        T.eq(v:GetFrames()[2].identity,"C")
        v:ReinitializeFrames()
        T.eq(#events,10)
        v:SetDataProvider(CreateDataProvider(rows))
        T.ok(v:ValidateDataRange(box))
        T.eq(#events,16)
        v:InvokeInitializers()
        v:Flush()
        T.eq(#v:GetFrames(),0)
        T.eq(v:HasDataProvider(),false)
        T.eq(kept.GetElementData,nil)
    end)
end
for _,client in ipairs({"era","forever"}) do
    test("scroll layout gaps: "..client.." tree expansion exposes hidden descendants and preserves data identity",function()
        trackingClient(client)
        local v=CreateAndInitFromMixin(ScrollBoxListTreeListViewMixin,12,0,0,0,0,3)
        local tree=CreateTreeDataProvider()
        local branch=tree:Insert({name="A"})
        local leaf=branch:Insert({name="B"})
        branch:SetCollapsed(true)
        v:SetElementInitializer("Frame",function() end)
        v:SetDataProvider(tree)
        T.eq(v:GetDataProviderSize(),1)
        T.eq(v:IsScrollToDataIndexSafe(),false)
        T.eq(v:FindElementData(1),branch)
        local function find(node) return node==leaf end
        T.eq(v:ContainsElementDataByPredicate(find),false)
        v:PrepareScrollToElementDataByPredicate(find)
        T.eq(v:GetDataProviderSize(),2)
        T.eq(v:FindElementDataIndexByPredicate(find),2)
        T.eq(v:FindElementDataByPredicate(find),leaf)
        local f=CreateFrame("Frame")
        v:AssignAccessors(f,leaf)
        T.eq(f:GetData(),leaf:GetData())
        T.eq(f:GetElementData(),leaf)
        T.eq(f:IsCollapsed(),leaf:IsCollapsed())
        T.eq(select("#",v:EnumerateDataProviderEntireRange())>0,client~="era")
        v:UnassignAccessors(f)
        T.eq(rawget(f,"IsCollapsed"),nil)
    end)
    test("scroll layout gaps: "..client.." linear layout respects indentation and frame levels",function()
        trackingClient(client)
        local target=CreateFrame("Frame")
        target:SetFrameLevel(8)
        local v=CreateAndInitFromMixin(ScrollBoxListLinearViewMixin,0,0,0,0,2)
        v:SetScrollBox({GetScrollTarget=function() return target end})
        v:SetElementIndentCalculator(function(data) return data.margin end)
        v:SetFrameLevelPolicy(ScrollBoxViewMixin.FrameLevelPolicy.Ascending)
        for i=1,2 do
            local f=CreateFrame("Frame",nil,target)
            f:SetSize(17,12)
            v:AssignAccessors(f,{margin=3*i})
            v.frames[i]=f
        end
        v:Layout()
        local f=v.frames[2]
        T.eq(f:GetNumPoints(),2)
        T.eq(select(4,f:GetPoint()),6)
        T.eq(select(5,f:GetPoint()),-14)
        T.eq(f:GetFrameLevel(),11)
        v:SetElementStretchDisabled(true)
        v:SetHorizontal(true)
        v:Layout()
        T.eq(f:GetNumPoints(),1)
        T.eq(select(4,f:GetPoint()),19)
        T.eq(select(5,f:GetPoint()),-6)
    end)
    test("scroll layout gaps: "..client.." factory pools native frames by kind and releases active frames",function()
        trackingClient(client)
        local factory=CreateFrameFactory()
        local f,created=factory:Create(UIParent,"Button")
        T.ok(created)
        T.eq(f:GetObjectType(),"Button")
        T.eq(factory:GetNumActive(),1)
        factory:Release(f)
        T.eq(factory:GetNumActive(),0)
        local other=factory:Create(UIParent,"Frame")
        T.ok(other~=f)
        local same,new=factory:Create(UIParent,"Button")
        T.eq(same,f)
        T.ok(not new)
        factory:ReleaseAll()
        T.eq(factory:GetNumActive(),0)
    end)
    test("scroll layout gaps: "..client.." attached grid follows provider changes and releases rows",function()
        trackingClient(client)
        local v=CreateScrollBoxListGridView(2,0,0,0,0,4,6)
        local b=CreateFrame("Frame",nil,UIParent,"WowScrollBoxList")
        b:SetSize(100,50)
        v:SetElementInitializer("Button",function(f,data) f.n=data end)
        v:SetElementSize(40,20)
        b:Init(v)
        local dp=CreateDataProvider({1,2,3})
        b:SetDataProvider(dp)
        T.eq(b:GetFrameCount(),3)
        T.eq(v:GetExtent(),46)
        T.eq(b:FindFrame(3).n,3)
        dp:Insert(4)
        T.eq(b:FindFrameElementDataIndex(b:FindFrame(4)),4)
        for i=5,16 do dp:Insert(i) end
        b:ScrollToEnd(true)
        T.eq(b:FindFrame(16).n,16)
        T.eq(b:FindFrame(1),nil)
        b:Flush()
        dp:Insert(17)
        T.eq(#v:GetFrames(),0)
    end)
end
for _,client in ipairs({"era","forever"}) do
    test("dropdown lifecycle: "..client.." callbacks fire once on replacement, owner hide and explicit close",function()
        trackingClient(client)
        local log={}
        local function make(name)
            local b=CreateFrame("DropdownButton",nil,UIParent,"WowStyle1DropdownTemplate")
            b:SetupMenu(function(_,root) root:CreateButton("Item",function() end) end)
            b:RegisterCallback("OnMenuOpen",function(_,owner)
                T.eq(owner,b)
                T.ok(b:IsMenuOpen())
                log[#log+1]=name.."+"
            end)
            b:RegisterCallback("OnMenuClose",function(_,owner,menu)
                T.eq(owner,b)
                T.eq(menu:GetOwnerRegion(),b)
                T.eq(b:IsMenuOpen(),false)
                log[#log+1]=name.."-"
            end)
            return b
        end
        local a,b=make("a"),make("b")
        a:OpenMenu()
        a:OpenMenu()
        b:OpenMenu()
        b:Hide()
        a:OpenMenu()
        a:CloseMenu()
        a:CloseMenu()
        T.same(log,{"a+","a-","b+","b-","a+","a-"})
    end)
    test("registry handoff: "..client.." one-shot and multi-event callbacks share the active registry",function()
        trackingClient(client)
        local hits={}
        EventUtil.RegisterOnceFrameEventAndCallback("ADDON_LOADED",function(name) hits[#hits+1]=name end,"Test")
        EventUtil.ContinueAfterAllEvents(function() hits[#hits+1]="both" end,"ADDON_LOADED","PLAYER_LOGIN")
        EventRegistry:TriggerEvent("ADDON_LOADED","Other")
        T.same(hits,{})
        EventRegistry:TriggerEvent("ADDON_LOADED","Test")
        EventRegistry:TriggerEvent("ADDON_LOADED","Test")
        EventRegistry:TriggerEvent("PLAYER_LOGIN")
        EventRegistry:TriggerEvent("PLAYER_LOGIN")
        T.same(hits,{"Test","both"})
    end)
    local label="report frame gaps: "..client.." "
    test(label.."attribute copies one level and restores only stock accessors",function()
        trackingClient(client)
        local f=CreateFromMixins(ReportFrameMixin)
        local calls=0
        function f:InitiateReportInternal(info,name,loc,bnet)
            calls=calls+1
            T.eq(name,"Test")
            T.eq(bnet,false)
            T.eq(info.reportType,3)
            T.eq(info[1],nil)
            T.eq(info.child,nil)
            T.eq(info.SetComment,ReportInfoMixin.SetComment)
            T.eq(loc.GetGUID,PlayerLocationMixin.GetGUID)
            info:SetComment("copy")
        end
        local info={reportType=3,[1]=true,child={},SetComment=error}
        function f:SetAttribute(key,data) self:OnAttributeChanged(key,data) end
        f:OnAttributeChanged("other",{reportInfo=info})
        f:OnAttributeChanged("initiate_report",{})
        f:InitiateReport(info,"Test",{},false)
        T.eq(calls,1)
        T.eq(info.comment,nil)
    end)
    test(label.."category visibility and club type follow the target",function()
        trackingClient(client)
        local f=CreateFromMixins(ReportFrameMixin)
        local m=Enum.ReportMinorCategory
        f.reportInfo={reportType=Enum.ReportType.ClubFinderPosting}
        T.eq(f:CanDisplayMinorCategory(m.BTag),false)
        f.isBnetReport=true
        T.eq(f:CanDisplayMinorCategory(m.BTag),true)
        T.eq(f:CanDisplayMinorCategory(m.Name),false)
        f.reportInfo.clubFinderGUID="club"
        H.stub(C_ClubFinder,"GetClubTypeFromFinderGUID",function() return Enum.ClubFinderRequestType.Community end)
        T.eq(f:CanDisplayMinorCategory(m.Name),true)
        T.eq(f:CanDisplayMinorCategory(m.GuildName),false)
    end)
    test(label.."screenshot mode validates only left clicks and restores the parent",function()
        trackingClient(client)
        local screen=Mixin(CreateFrame("Frame"),ScreenshotModeFrameMixin)
        local msg=screen:CreateFontString(nil, nil, "GameFontNormal")
        H.stub(_G,"ReportFrame",{reportInfo={plotIndex=9},enteringScreenshotMode=true,
            ScreenshotReportingFrame={ScreenshotError=msg}})
        local reason=Enum.InvalidPlotScreenshotReason.Facing
        local taken=0
        H.stub(C_Housing,"CanTakeReportScreenshot",function(index) T.eq(index,9);return reason end)
        H.stub(C_ReportSystem,"TakeReportScreenshot",function() taken=taken+1 end)
        screen:OnShow()
        T.eq(UIParent:IsShown(),false)
        screen:OnMouseUp("RightButton")
        T.ok(screen:IsShown())
        screen:OnMouseUp("LeftButton")
        T.eq(taken,0)
        T.ok(msg:IsShown())
        T.eq(screen:IsShown(),false)
        screen:OnHide()
        T.ok(UIParent:IsShown())
        T.eq(ReportFrame.enteringScreenshotMode,false)
        screen:Show()
        reason=Enum.InvalidPlotScreenshotReason.None
        screen:OnMouseUp("LeftButton")
        T.eq(taken,1)
        T.eq(msg:IsShown(),false)
    end)
    test(label.."flags, evidence and protected submission use the current form",function()
        trackingClient(client)
        local f=Mixin(CreateFrame("Frame"),ReportFrameMixin)
        f.Layout=function() end
        for _,key in ipairs({"Border","ScreenshotReportingFrame","Comment","MinorReportDescription","ReportString",
                "ThankYouText","Watermark","ReportingMajorCategoryDropdown"}) do f[key]=CreateFrame("Frame",nil,f) end
        f.ReportingMajorCategoryDropdown.SetDefaultText=function() end
        f.ReportingMajorCategoryDropdown.SetupMenu=function(_,fn)
            fn(nil,{CreateRadio=function() error("unexpected option") end})
        end
        f.Comment.EditBox=CreateFrame("EditBox",nil,f.Comment)
        f.ReportButton=Mixin(CreateFrame("Button",nil,f),ReportButtonMixin)
        local shot=f.ScreenshotReportingFrame
        shot.TakeScreenshotButton=CreateFrame("Button",nil,shot)
        shot.ScreenshotPreview=shot:CreateTexture()
        shot.ScreenshotError=shot:CreateFontString(nil, nil, "GameFontNormal")
        shot.ScreenshotEmptyText=shot:CreateFontString(nil, nil, "GameFontNormal")
        f:OnLoad()
        local kind,major,m=Enum.ReportType.Mail,Enum.ReportMajorCategory.InappropriateName,Enum.ReportMinorCategory
        local info=ReportInfo:CreateMailReportInfo(kind,1)
        f:InitiateReportInternal(info,nil,nil,false)
        H.stub(C_ReportSystem,"GetMinorCategoriesForReportTypeAndMajorCategory",function() return {m.Name,m.HarmfulToMinors} end)
        f:MajorTypeSelected(kind,major)
        local dependent=f.reportHarmfulToMinorsCategory
        T.eq(dependent:IsEnabled(),false)
        f:SetMinorCategoryFlag(m.Name,true)
        f:UpdateHarmfulToMinorsMinorCategoryEnabled()
        T.ok(dependent:IsEnabled())
        dependent:SetChecked(true)
        dependent:OnClick()
        T.ok(f.ReportButton:IsEnabled())
        f.Comment.EditBox:SetText("fixture")
        T.raises(function() f:SendReport() end,"not allowed")
        T.eq(info.comment,"fixture")
        T.eq(info.minorCategoryFlags,bit.bor(m.Name,m.HarmfulToMinors))
        f:SetMinorCategoryFlag(m.Name,false)
        f:UpdateHarmfulToMinorsMinorCategoryEnabled()
        T.eq(dependent:GetChecked(),false)
        T.eq(f.ReportButton:IsEnabled(),false)
        f.requiresScreenshot=true
        f:OnEvent("REPORT_SCREENSHOT_READY")
        T.ok(f.ReportButton:IsEnabled())
        f:OnEvent("REPORT_PLAYER_RESULT")
        T.ok(f.ThankYouText:IsShown())
        T.eq(f.Comment:IsShown(),false)
        f:OnHide()
        T.eq(f.reportInfo,nil)
        T.eq(f.Comment.EditBox:GetText(),"")
    end)
end
do
    local label="meter window gaps: forever "
    local function meter()
        local st=trackingClient("forever")
        local t,k=Enum.DamageMeterType,Enum.DamageMeterSessionType
        st.character.set({encounters={damageMeter={currentID=31,sessions={
            {sessionID=31,name="First",durationSeconds=5,metrics={[t.DamageDone]={
                {sourceGUID=UnitGUID("player"),name="Tester",combatSpells={{spellID=9,totalAmount=10}}},
                {sourceCreatureID=11,name="Companion",combatSpells={{spellID=12,totalAmount=20}}},
            }}},
        }}}})
        local s=Mixin(CreateFrame("Frame"),DamageMeterSessionWindowMixin)
        local detail=Mixin(CreateFrame("Frame"),DamageMeterSourceWindowMixin)
        detail.ScrollBox=CreateFrame("Frame",nil,detail,"WowScrollBoxList")
        local function init(box)
            local view=CreateScrollBoxListLinearView()
            view:SetElementInitializer("Frame",function(f,row) f.data=row end)
            view:SetElementExtent(20)
            box:SetSize(100,90)
            box:Init(view)
        end
        init(detail.ScrollBox)
        detail.CloseButton=CreateFrame("Button",nil,detail)
        s.MinimizeContainer={SourceWindow=detail,LocalPlayerEntry=CreateFrame("Frame"),
            ScrollBox=CreateFrame("Frame",nil,s,"WowScrollBoxList"),NotActive=s:CreateFontString(nil, nil, "GameFontNormal")}
        init(s.MinimizeContainer.ScrollBox)
        s.SessionTimer=s:CreateFontString(nil, nil, "GameFontNormal")
        s.damageMeterType,s.sessionType=t.Dps,k.Current
        return s,detail,t,k
    end
    test(label.."session and source rows match the simulated encounter",function()
        local s,d,t,k=meter()
        local rows=s:BuildDataProvider()
        T.eq(rows:GetSize(),2)
        T.eq(s.localPlayerIndex,2)
        local row=rows:Find(1)
        T.eq(row.maxAmount,20)
        T.eq(row.index,1)
        T.eq(row.amountPerSecond,4)
        T.eq(row.sessionTotalAmount,30)
        T.eq(row.showsValuePerSecondAsPrimary,true)
        T.eq(row.suppressIcon,nil)
        d:SetDamageMeterType(t.Dps)
        d:SetSource(row)
        d:SetSession(nil,31)
        local spell=d:GetScrollBox():GetDataProvider():Find(1)
        T.eq(spell.spellID,12)
        T.eq(spell.sessionTotalAmount,20)
        T.eq(spell.showsValuePerSecondAsPrimary,true)
        T.ok(d:IsShowingSource({sourceCreatureID=11}))
        d:SetSession(k.Current,99)
        T.eq(d:BuildDataProvider():GetSize(),1)
        s:BuildDataProvider()
        T.eq(s.needsSourceWindowRefresh,true)
        s:EnsureSourceWindowUpToDate()
        T.eq(s.needsSourceWindowRefresh,false)
        d:ClearSource()
        T.eq(d:IsShowingSource(row),false)
        d:SetSticky(true)
        T.ok(d:GetCloseButton():IsShown())
        d:SetSticky(false)
        T.eq(d:GetCloseButton():IsShown(),false)
        s.damageMeterType=t.Interrupts
        T.eq(s:SuppressValuePerSecond(),true)
        T.eq(s:BuildDataProvider():GetSize(),0)
        T.eq(s.localPlayerIndex,nil)
        T.eq(s:GetLocalPlayerEntry():IsShown(),false)
        s.damageMeterType=t.EnemyDamageTaken
        T.eq(s:SuppressIcon(),true)
    end)
    test(label.."refresh reuses same-size rows and replaces a changed range",function()
        local s,_,t=meter()
        local b=s:GetScrollBox()
        function s:InitEntry(frame,data) frame.data=data end
        local old={stale=true}
        local dp=CreateDataProvider({old})
        b:SetDataProvider(dp)
        local incoming=CreateDataProvider({{totalAmount=3}})
        T.ok(s:UpdateExistingDataProvider(incoming))
        T.eq(dp:Find(1),old)
        T.eq(old.stale,nil)
        T.eq(old.totalAmount,3)
        T.ok(s:UpdateExistingDataProvider(dp))
        T.eq(old.totalAmount,3)
        T.eq(s:UpdateExistingDataProvider(CreateDataProvider()),false)
        s.damageMeterType=t.AvoidableDamageTaken
        s:Refresh(true)
        T.eq(b:GetDataProvider():GetSize(),0)
        T.eq(s:GetNotActiveFontString():GetText(),DAMAGE_METER_AVOIDABLE_DAMAGE_NOT_ACTIVE)
    end)
    test(label.."window slots distinguish reusable hidden windows from empty slots",function()
        local s,d=meter()
        local m=CreateFromMixins(DamageMeterMixin)
        m.windowDataList={{sessionWindow=s},{sessionWindow=d}}
        d:Hide()
        T.eq(m:GetCurrentSessionWindowCount(),1)
        T.eq(m:GetAvailableSecondaryWindowDataIndex(),3)
        T.eq(m:GetAvailableSecondarySessionWindowIndex(),2)
        T.eq(m:CanHideSessionWindow(s),false)
        T.eq(m:CanMoveOrResizeSessionWindow(d),true)
        d:Show()
        T.eq(m:GetAvailableSecondarySessionWindowIndex(),nil)
        m.windowDataList[3]={sessionWindow=CreateFrame("Frame")}
        T.eq(m:CanShowNewSecondarySessionWindow(),false)
    end)
    test(label.."session clock ticks only during active combat or shows a fixed duration",function()
        local s,_,_,k=meter()
        s.IsPlayerInCombat=function() return true end
        s:UpdateSessionTimerState()
        T.ok(s:GetScript("OnUpdate"))
        s:GetScript("OnUpdate")(s)
        T.eq(s.SessionTimer:GetText(),"["..SecondsToClock(5).."] ")
        s.IsPlayerInCombat=function() return false end
        s:UpdateSessionTimerState()
        T.eq(s:GetScript("OnUpdate"),nil)
        T.eq(s.SessionTimer:GetText() or "","")
        s.sessionType=k.Expired
        s:UpdateSessionTimerState({durationSeconds=90})
        T.eq(s.SessionTimer:GetText(),"["..SecondsToClock(90).."] ")
        T.eq(s:GetScript("OnUpdate"),nil)
    end)
    test(label.."edit settings propagate to session rows and source windows",function()
        local s,d=meter()
        local m=CreateFromMixins(DamageMeterMixin)
        m.windowDataList={{sessionWindow=s}}
        s.MinimizeContainer.Background=s:CreateTexture()
        T.eq(m:GetTextSize(),100)
        m:SetTextSize(125)
        T.eq(s:GetTextScale(),1.25)
        T.eq(d:GetTextScale(),1.25)
        m:SetWindowTransparency(40)
        T.eq(s:GetAlpha(),.4)
        m:SetBackgroundTransparency(60)
        T.eq(s:GetBackground():GetAlpha(),.6)
        T.eq(d:GetBackgroundAlpha(),.6)
        m:SetShowBarIcons(true)
        T.eq(d:ShouldShowBarIcons(),true)
        m:SetStyle(Enum.DamageMeterStyle.FullBackground)
        T.eq(d:DoesCurrentStyleUseBackground(),true)
    end)
    test(label.."entry iteration yields indices and frames in scroll order",function()
        local s=meter()
        local b=s:GetScrollBox()
        local view=CreateScrollBoxListLinearView()
        view:SetElementInitializer("Frame",function(f,n) f.value=n end)
        view:SetElementExtent(20)
        b:SetSize(100,90)
        b:Init(view)
        b:SetDataProvider(CreateDataProvider({4,8}))
        local values={}
        s:ForEachEntryFrame(function(f,key) values[#values+1]=f[key] end,"value")
        T.same(values,{4,8})
    end)
    local function owner()
        trackingClient("forever")
        DamageMeterPerCharacterSettings.windowDataList={}
        local m=Mixin(CreateFrame("Frame"),DamageMeterMixin)
        m.windowDataList={}
        m.sessionType=Enum.DamageMeterSessionType.Overall
        return m,DamageMeterPerCharacterSettings.windowDataList
    end
    test(label.."saved windows retain preferences but never pin an old encounter",function()
        local m,saved=owner()
        local t,k=Enum.DamageMeterType,Enum.DamageMeterSessionType
        saved[1]={damageMeterType="bad",shown=true}
        saved[2]={damageMeterType=t.Hps,shown=false,locked=true,minimized=true}
        saved[3]={damageMeterType=t.HealingDone,sessionType="bad",shown=true}
        m:InitializeWindowDataList()
        local main=m:GetPrimarySessionWindow()
        T.ok(main and main:IsShown())
        T.eq(main:GetDamageMeterType(),t.DamageDone)
        T.eq(main:GetSessionType(),k.Overall)
        T.eq(m:GetSessionWindow(2),nil)
        T.eq(m:GetWindowDataList()[3],nil)
        m:ShowNewSecondarySessionWindow()
        local w=m:GetSessionWindow(2)
        T.eq(m:GetSessionWindowDamageMeterType(w),t.Hps)
        T.ok(w:IsMinimized())
        T.ok(w:IsLocked())
        T.eq(w:CanMoveOrResize(),false)
        m:SetSessionWindowLocked(w,false)
        T.ok(w:CanMoveOrResize())
        m:SetSessionWindowNonInteractive(w,true)
        T.eq(w:IsMouseEnabled(),false)
        m:SetSessionWindowMinimized(w,false)
        m:SetSessionWindowDamageMeterType(w,t.Dps)
        m:SetSessionWindowSessionID(w,nil,17)
        T.eq(w:GetSessionID(),17)
        T.eq(w:GetSourceWindow():GetSessionID(),17)
        T.eq(saved[2].sessionID,nil)
        T.eq(saved[2].sessionType,nil)
        T.eq(saved[2].nonInteractive,true)
        T.eq(saved[2].minimized,false)
        T.eq(saved[2].damageMeterType,t.Dps)
        m:ShowNewSecondarySessionWindow()
        T.eq(m:GetCurrentSessionWindowCount(),3)
        m:HideAllSessionWindows()
        T.eq(m:GetCurrentSessionWindowCount(),1)
        T.eq(saved[2].shown,false)
        m:ShowNewSecondarySessionWindow()
        T.eq(m:GetSessionWindow(2),w)
        T.eq(saved[2].shown,true)
        m.windowDataList={}
        m:LoadSavedWindowDataList()
        T.eq(m:GetSessionWindow(2):GetSessionType(),k.Overall)
        T.eq(m:GetSessionWindow(2):GetSessionID(),nil)
    end)
    test(label.."stock owner initializes sizing and reopens its primary session",function()
        trackingClient("forever")
        DamageMeterPerCharacterSettings.windowDataList={}
        local m=CreateFrame("Frame","CTMeterFixture",UIParent,"DamageMeterTemplate")
        T.ok(m:IsEventRegistered("GROUP_JOINED"))
        local key=Enum.EditModeDamageMeterSetting
        local map=m.settingDisplayInfoMap
        T.eq(map[key.FrameWidth]:ConvertValueForDisplay(200),400)
        T.eq(map[key.FrameHeight]:ConvertValueForDisplay(20),140)
        T.eq(map[key.BarHeight]:ConvertValueForDisplay(7),22)
        T.eq(map[key.Padding]:ConvertValueForDisplay(2),4)
        T.eq(map[key.TextSize]:ConvertValueForDisplay(5),100)
        T.eq(map[key.FrameWidth]:ConvertValue(400,false),200)
        local primary=m:GetPrimarySessionWindow()
        T.ok(primary:IsEventRegistered("DAMAGE_METER_RESET"))
        primary:Hide()
        T.eq(primary:IsEventRegistered("DAMAGE_METER_RESET"),false)
        primary:Show()
        T.ok(primary:IsEventRegistered("DAMAGE_METER_RESET"))
        local values={[key.FrameWidth]=420,[key.FrameHeight]=175,[key.Numbers]=Enum.DamageMeterNumbers.Compact}
        function m:GetSettingValue(field) return values[field] end
        m:UpdateSystemSettingFrameWidth()
        m:UpdateSystemSettingFrameHeight()
        m:UpdateSystemSettingNumberDisplayType()
        T.eq(m:GetWidth(),420)
        T.eq(m:GetHeight(),175)
        T.eq(primary:GetNumberDisplayType(),values[key.Numbers])
    end)
    test(label.."populated stock window provides a clickable row with a colored bar",function()
        local st=trackingClient("forever")
        local m=Mixin(CreateFrame("Frame"),DamageMeterMixin)
        m.sessionType=Enum.DamageMeterSessionType.Overall
        m.windowDataList={}
        DamageMeterPerCharacterSettings.windowDataList={}
        st.character.set({encounters={damageMeter={currentID=31,sessions={
            {sessionID=31,name="First",durationSeconds=5,metrics={[Enum.DamageMeterType.DamageDone]={
                {sourceGUID=UnitGUID("player"),name="Tester",classFilename="MAGE",combatSpells={{spellID=9,totalAmount=10}}}
            }}}
        }}}})
        m:InitializeWindowDataList()
        local w=m:GetPrimarySessionWindow()
        local b=w:GetScrollBox()
        b:SetSize(260,140)
        b:FullUpdate(true)
        T.eq(w:GetEntryFrameCount(),1)
        local f=b:GetFrames()[1]
        T.eq(f:GetObjectType(),"Button")
        T.eq(f:GetStatusValue(),10)
        T.ok(f.hasBeenSetup)
        T.ok(f:GetStatusBarTexture())
        T.ok(f:GetScript("OnClick"))
        m:SetSessionWindowMinimized(w,true)
        m:SetIsEditing(true)
        T.eq(w:IsMinimized(),false)
        T.eq(b:GetDataProvider():GetSize(),7)
        m:SetIsEditing(false)
        T.eq(w:IsMinimized(),true)
        T.eq(b:GetDataProvider():GetSize(),1)
    end)
    test(label.."meter events filter duplicate updates and detach on hide",function()
        local s,d,t,k=meter()
        local changes={}
        function s:Refresh(retain) changes[#changes+1]=retain and "retain" or "reset" end
        s:OnShow()
        T.ok(s:IsEventRegistered("DAMAGE_METER_RESET"))
        s:OnEvent("DAMAGE_METER_COMBAT_SESSION_UPDATED",t.Dps,31)
        s:OnEvent("DAMAGE_METER_COMBAT_SESSION_UPDATED",t.Hps,0)
        s:OnEvent("DAMAGE_METER_COMBAT_SESSION_UPDATED",t.Dps,0)
        s:OnEvent("DAMAGE_METER_CURRENT_SESSION_UPDATED")
        s.sessionType,s.sessionID=nil,31
        s:OnEvent("DAMAGE_METER_COMBAT_SESSION_UPDATED",t.Dps,0)
        s:OnEvent("DAMAGE_METER_COMBAT_SESSION_UPDATED",t.Dps,31)
        s:OnEvent("DAMAGE_METER_CURRENT_SESSION_UPDATED")
        s:OnEvent("DAMAGE_METER_RESET")
        T.same(changes,{"reset","retain","reset","retain","reset"})
        s:OnHide()
        T.eq(d:IsShown(),false)
        T.eq(s:IsEventRegistered("DAMAGE_METER_RESET"),false)
    end)
    test(label.."visibility follows edit mode, availability and the configured condition",function()
        local m=owner()
        local enabled,available=false,false
        H.stub(CVarCallbackRegistry,"GetCVarValueBool",function(_,key) T.eq(key,"damageMeterEnabled");return enabled end)
        H.stub(C_DamageMeter,"IsDamageMeterAvailable",function() return available end)
        m.visibility=Enum.DamageMeterVisibility.InGroup
        m.IsPlayerInGroup=function() return true end
        T.eq(m:ShouldBeShown(),false)
        enabled=true
        T.eq(m:ShouldBeShown(),false)
        available=true
        m:OnEvent("GROUP_JOINED")
        T.eq(m:IsShown(),true)
        m.visibility=Enum.DamageMeterVisibility.Hidden
        m:OnEnabledCVarChanged()
        T.eq(m:IsShown(),false)
        m.isEditing=true
        T.eq(m:ShouldBeShown(),true)
    end)
end
W.both("stock notices send native UI errors",function()
    local errors=W.watch("UI_ERROR_MESSAGE")
    NotWhileDeadError()
    QuestChooseRewardError()
    return W.J(
        errors[1]==W.J("UI_ERROR_MESSAGE",LE_GAME_ERR_PLAYER_DEAD,ERR_PLAYER_DEAD),
        errors[2]==W.J("UI_ERROR_MESSAGE",LE_GAME_ERR_QUEST_MUST_CHOOSE,ERR_QUEST_MUST_CHOOSE),
        #errors)
end,"returned [true|true|2]","returned [false|false|0]")

W.both("stock notices report money loot without paying it twice",function()
    local money=GetMoney()
    local messages={}
    local frame=CreateFrame("Frame")
    frame:RegisterEvent("CHAT_MSG_MONEY")
    frame:SetScript("OnEvent",function(_,_,message) messages[#messages+1]=message end)
    LootMoneyNotify(123,true)
    LootMoneyNotify(45,false)
    return W.J(
        messages[1]==YOU_LOOT_MONEY:format("1 Silver, 23 Copper"),
        messages[2]==LOOT_MONEY_SPLIT:format("45 Copper"),
        #messages,GetMoney()==money)
end,"returned [true|true|2|true]","returned [false|false|0|true]")

for _,client in ipairs({"era","forever"}) do
    test("ui error gaps: "..client.." repeated errors restart the XML fade window",function()
        local st=trackingClient(client)
        local f=UIErrorsFrame
        T.eq(f:GetTimeVisible(),2)
        T.eq(f:GetFadeDuration(),.5)
        T.eq(f:GetFadePower(),3)
        T.eq(f:GetInsertMode(),"TOP")
        f:AddExternalErrorMessage("full")
        local font=f:GetFontStringByID(LE_GAME_ERR_SYSTEM)
        st.advance(2)
        f:AddExternalErrorMessage("full")
        st.advance(.75)
        T.eq(f:GetFontStringByID(LE_GAME_ERR_SYSTEM),font)
        st.advance(2)
        T.eq(f:HasMessageByID(LE_GAME_ERR_SYSTEM),false)
    end)
    test("ui error gaps: "..client.." message filtering, repeats and flash expiry",function()
        local st=trackingClient(client)
        local f=UIErrorsFrame
        T.ok(f:IsEventRegistered("UI_ERROR_MESSAGE"))
        local blocked=LE_GAME_ERR_SPELL_FAILED_ANOTHER_IN_PROGRESS
        T.eq(f:ShouldDisplayMessageType(blocked,"busy"),false)
        T.eq(f:ShouldDisplayMessageType(LE_GAME_ERR_ABILITY_COOLDOWN,"wait"),true)
        if client=="forever" then
            f:SetMessageTypeEnabled(blocked,true)
            T.eq(f:ShouldDisplayMessageType(blocked,"busy"),true)
        end
        local id=LE_GAME_ERR_OUT_OF_MANA
        SetCVar("flashErrorMessageRepeats","1")
        f:GetScript("OnEvent")(f,"UI_ERROR_MESSAGE",id,"mana")
        local font=f:GetFontStringByID(id)
        T.ok(font)
        T.eq(font:GetText(),"mana")
        f:GetScript("OnEvent")(f,"UI_ERROR_MESSAGE",id,"mana")
        T.eq(f:GetFontStringByID(id),font)
        T.ok(f.flashingFontStrings[font])
        st.advance(.3)
        T.eq(f.flashingFontStrings[font],nil)
        T.eq(f:GetScript("OnUpdate"),nil)
    end)
    test("ui error gaps: "..client.." external messages and temporary suppression",function()
        local st=trackingClient(client)
        local f=UIErrorsFrame
        if client=="forever" then
            f:SuppressMessagesThisFrame()
            f:AddExternalErrorMessage("ignored")
            T.eq(f:GetFontStringByID(LE_GAME_ERR_SYSTEM),nil)
            st.advance(.1)
            T.eq(f:GetMessagesSuppressed(),false)
        end
        f:AddExternalWarningMessage("warning")
        local font=f:GetFontStringByID(LE_GAME_ERR_SYSTEM)
        T.ok(font)
        f:AddExternalErrorMessage("warning")
        T.eq(f:GetFontStringByID(LE_GAME_ERR_SYSTEM),font)
        f:AddExternalErrorMessage("different")
        T.eq(f:GetFontStringByID(LE_GAME_ERR_SYSTEM):GetText(),"different")
    end)
end
do
    local function start()
        local st=trackingClient("forever")
        H.stub(C_SocialUI,"IsSystemEnabled",function() return true end)
        local f=SocialUIFrame
        local tabs=SocialUITabType
        local function tab(id,order,name)
            local content=CreateFrame("Frame",nil,f)
            content:Hide()
            return {tabType=id,tabName=name,tabOrder=order,contentFrame=content,iconAtlas="friends-icon-tab-friends",
                IsAvailable=function() return true end}
        end
        local a,b,c=tab(tabs.Friends,2,"friends"),tab(tabs.QuickJoin,1,"queue"),tab(tabs.RaidList,2,"Raid")
        f.tabDefinitions={[a.tabType]=a,[b.tabType]=b,[c.tabType]=c}
        local side=SocialUISideWindowType.RaidInfoFrame
        local raid=CreateFrame("Frame",nil,f)
        raid:SetWidth(113)
        raid:Hide()
        f.sideWindowFrames[side]=raid
        f.sideWindowToLinkedTabType[side]=c.tabType
        return f,a,b,c,raid,side
    end
    test("social frame gaps: status events close the active panel once and expose updated state",function()
        T.eq(ok(9,function(ctx)
            local listener=CreateFrame("Frame")
            local changes={}
            listener:RegisterEvent("SOCIAL_UI_SYSTEM_STATUS_UPDATED")
            listener:SetScript("OnEvent",function()
                changes[#changes+1]=tostring(C_SocialUI.IsSystemEnabled())
            end)
            ctx.character({social={socialUIEnabled=true}})
            SocialUIControl.Toggle()
            local opened=SocialUIFrame:IsShown()
            ctx.character({social={socialUIEnabled=true}})
            ctx.character({social=false})
            return opened,SocialUIFrame:IsShown(),table.concat(changes,",")
        end,FOREVER),"returned [true, false, true,false]")
    end)
    test("social frame gaps: malformed toggles cannot replace a working snapshot",function()
        local st=trackingClient("forever")
        st.character.set({social={socialUIEnabled=true}})
        for _,key in ipairs({"socialUIEnabled","quickJoinSupported","quickJoinEnabled"}) do
            T.raises(function() st.character.set({social={[key]=1}}) end,key)
            T.ok(C_SocialUI.IsSystemEnabled())
        end
    end)
    test("social frame gaps: queue status refreshes tabs without reopening the panel",function()
        T.eq(ok(9,function(ctx)
            local function available(enabled)
                ctx.character({social={socialUIEnabled=true,quickJoinSupported=true,quickJoinEnabled=enabled}})
            end
            available(true)
            local id=SocialUITabType.QuickJoin
            SocialUIControl.OpenToTab(id)
            local f=SocialUIFrame
            local open=f:GetSelectedTab()==id
            available(false)
            local hidden=f:GetTabByType(id)==nil and not f.QuickJoinFrame:IsShown()
            available(true)
            return open,hidden,f:IsShown(),f:GetTabByType(id)~=nil
        end,FOREVER),"returned [true, true, true, true]")
    end)
    test("social frame gaps: configured Quick Join opens through the real tab definitions",function()
        local st=trackingClient("forever")
        T.eq(C_SocialUI.IsSystemEnabled(),false)
        st.character.set({social={socialUIEnabled=true,quickJoinSupported=true,quickJoinEnabled=true,
            groups={{groupGUID="G",canJoin=true,queues={{clientID=7,queueData={queueType="pvp"}}}}}}})
        T.ok(SocialUIControl.IsEnabled())
        SocialUIControl.OpenToTab(SocialUITabType.QuickJoin)
        local f=SocialUIFrame
        T.eq(f:GetSelectedTab(),SocialUITabType.QuickJoin)
        T.eq(f.activeContentFrame,f.QuickJoinFrame)
        T.ok(f.activeContentFrame:IsShown())
        T.ok(f.QuickJoinFrame:IsEventRegistered("SOCIAL_QUEUE_UPDATE"))
        T.ok(f.QuickJoinFrame:IsEventRegistered("SOCIAL_UI_SOCIAL_QUEUE_SYSTEM_STATUS_UPDATED"))
        T.ok(f.QuickJoinFrame.entries:GetEntry("G"))
        T.eq(f:GetTabByType(SocialUITabType.QuickJoin).Count:GetText(),"1")
        st.character.set({social={socialUIEnabled=true,quickJoinSupported=false,quickJoinEnabled=true}})
        f:OnEvent("SOCIAL_UI_SYSTEM_STATUS_UPDATED")
        T.eq(C_SocialQueue.IsSystemEnabled(),false)
        T.eq(f:GetTabByType(SocialUITabType.QuickJoin),nil)
        st.character.set({social={socialUIEnabled=false}})
        f:OnEvent("SOCIAL_UI_SYSTEM_STATUS_UPDATED")
        T.eq(f:IsShown(),false)
    end)
    test("social frame gaps: stock definitions and deferred open select once",function()
        trackingClient("forever")
        local f=SocialUIFrame
        T.eq(f:IsShown(),false)
        T.eq(f:GetTabDefinition(SocialUITabType.QuickJoin).contentFrameParentKey,"QuickJoinFrame")
        T.eq(f:GetTabDefinition(SocialUITabType.RaidList).sideWindows[1].sideWindowType,SocialUISideWindowType.RaidInfoFrame)
        f:SetDeferredOpenTab(SocialUITabType.Friends)
        T.eq(f:ConsumeDeferredOpenTab(),SocialUITabType.Friends)
        T.eq(f:ConsumeDeferredOpenTab(),nil)
    end)
    test("social frame gaps: closed request opens linked window and losing support closes it",function()
        local f,a,b,c,raid,side=start()
        SocialUIControl.ToggleToTabAndSideWindow(c.tabType,side)
        T.ok(f:IsShown())
        T.ok(f:IsEventRegistered("SOCIAL_UI_SYSTEM_STATUS_UPDATED"))
        T.eq(f:GetSelectedTab(),c.tabType)
        T.ok(raid:IsShown())
        T.eq(f:GetPanelExtraWidth(),113+f:GetTabColumnWidth())
        T.eq(GetUIPanelWidthUnscaled(f),f:GetWidth()+f:GetPanelExtraWidth())
        T.eq(f:ConsumeDeferredSideWindow(),nil)
        c.IsSupported=function() return false end
        f:OnEvent("SOCIAL_UI_SYSTEM_STATUS_UPDATED")
        T.eq(f:GetSelectedTab(),b.tabType)
        T.eq(raid:IsShown(),false)
        f:ShowSideWindow(side)
        T.eq(f:GetActiveSideWindowType(),nil)
        SocialUIControl.ToggleToTab(b.tabType)
        T.eq(f:IsShown(),false)
        T.eq(f:IsEventRegistered("SOCIAL_UI_SYSTEM_STATUS_UPDATED"),false)
        T.eq(f:GetSelectedTab(),nil)
    end)
    test("social frame gaps: disabled default, counter refresh and glow follow selection",function()
        local f,a,b,c=start()
        b.GetEnabledState=function() return false,"locked" end
        local count=3
        c.countGenerator=function() return count end
        SocialUIControl.Toggle()
        T.eq(f:GetSelectedTab(),a.tabType)
        T.eq(f:GetTabByType(b.tabType).disabledReason,"locked")
        T.eq(f:GetTitleForSelectedTab(),"friends")
        f:TriggerEvent(SocialUIFrameMixin.Event.TabGlowRequested,c.tabType)
        T.ok(f:IsTabTypeGlowing(c.tabType))
        local tab=f:GetTabByType(c.tabType)
        T.eq(tab.Count:GetText(),"3")
        T.eq(select(2,tab:GetFinalIconAnchorOffsets()),5)
        count=0
        f:TriggerEvent(SocialUIFrameMixin.Event.TabCounterRefreshRequested,c.tabType)
        T.eq(tab.Count:IsShown(),false)
        tab:Click()
        T.eq(f:GetSelectedTab(),c.tabType)
        T.eq(f:IsTabTypeGlowing(c.tabType),false)
        T.ok(c.contentFrame:IsShown())
        T.eq(a.contentFrame:IsShown(),false)
        SocialUIControl.Hide()
        T.eq(tab.tabData,nil)
        SocialUIControl.Toggle()
        T.eq(f:GetSelectedTab(),c.tabType)
        f:GetTabByType(a.tabType):Click()
        T.eq(f:GetSelectedTab(),a.tabType)
    end)
end
for _,client in ipairs({"era","forever"}) do
    test("social frame gaps: "..client.." toggle uses live panel registration",function()
        trackingClient(client)
        local f=CreateFrame("Frame","SocialTestPanel",UIParent)
        f:Hide()
        RegisterUIPanel(f,{area="left",pushable=1})
        ToggleUIPanel(f)
        T.ok(f:IsShown())
        T.eq(GetUIPanel("left"),f)
        ToggleUIPanel(f)
        T.eq(f:IsShown(),false)
        T.ok(GetUIPanel("left")~=f)
    end)
end
test("social shared gaps: inherited tooltip setup returns one explicit nil",function()
    trackingClient("forever")
    for _,tab in ipairs({SocialUITabMixin,BankPageTabMixin,CharacterModeTabButtonMixin,
        CooldownViewerSettingsTabMixin,LFGParentFrameRightTabMixin}) do
        T.eq(select("#",tab:GetTooltipTextSetupFunction()),1)
        T.eq(tab:GetTooltipTextSetupFunction(),nil)
    end
    local custom=Mixin({},CooldownViewerSettingsTabMixin)
    local function setup() return true end
    custom:SetTooltipTextSetupFunction(setup)
    T.eq(custom:GetTooltipTextSetupFunction(),setup)
    T.eq(CooldownViewerSettingsTabMixin:GetTooltipTextSetupFunction(),nil)
end)
test("social shared gaps: presence priority, role labels and ignore fallback",function()
    local st=trackingClient("forever")
    st.character.set({social={connected=true,ignores={"Hidden"}}})
    local p,u=Enum.SocialUIPresenceType,SocialUIUtil
    T.eq(u.GetBlockedName(Enum.SocialUIBlockType.Ignore,1),"Hidden")
    T.eq(u.GetBlockedName(Enum.SocialUIBlockType.Ignore,2),UNKNOWN)
    T.eq(u.GetBlockedName(-1,2),"")
    T.eq(u.GetLabelForBattleNetFriendTag(Enum.BattleNetFriendTag.HealerRole),SOCIAL_UI_BATTLE_NET_FRIEND_TAG_LABEL_HEALER)
    T.eq(u.GetLabelForBattleNetFriendTag(-1),"")
    local row={gameAccountInfo={isOnline=true,isGameBusy=true},isAFK=true}
    T.eq(u.GetPresenceTypeForBattleNetAccountInfo(row),p.Away)
    row.isAFK=false
    T.eq(u.GetPresenceTypeForBattleNetAccountInfo(row),p.Busy)
    row.gameAccountInfo.isOnline=false
    T.eq(u.GetPresenceTypeForBattleNetAccountInfo(row),p.Offline)
    T.eq(u.GetIconForPresenceType(-1),"friends-status-offline")
    u.SetBattleNetPresenceFromSocialUIPresence(p.Away)
    T.eq(u.GetPresenceTypeSelf(),p.Away)
    u.SetBattleNetPresenceFromSocialUIPresence(p.Online)
    T.eq(u.GetPresenceTypeSelf(),p.Online)
end)
test("social shared gaps: restriction trumps loading and list visibility recovers",function()
    trackingClient("forever")
    local f=Mixin(CreateFrame("Frame"),SocialUIContactsFrameMixin)
    for _,key in ipairs({"ScrollBox","ScrollBar","LoadingSpinner","FilterBar","TopDivider"}) do f[key]=CreateFrame("Frame",nil,f) end
    f.FriendsDisabledText=f:CreateFontString(nil, nil, "GameFontNormal")
    local blocked=true
    H.stub(C_SocialRestrictions,"IsFriendsDisabled",function() return blocked end)
    local data={contentFrame=f,tabName="Friends"}
    SocialUIContactsFrameInitializeAADC(data)
    f:SetLoadingSpinnerShown(false)
    T.eq(f.ScrollBox:IsShown(),false)
    T.eq(f.FriendsDisabledText:GetText(),SOCIAL_TAB_UNAVAILABLE:format("Friends"))
    blocked=false
    SocialUIContactsFrameInitializeAADC(data)
    T.ok(f.ScrollBar:IsShown())
    f:SetLoadingSpinnerShown(true)
    T.eq(f.ScrollBox:IsShown(),false)
    f:SetFilterBarShown(false)
    T.eq(select(2,f.TopDivider:GetPoint()),f)
    f:SetFilterBarShown(true)
    T.eq(select(2,f.TopDivider:GetPoint()),f.FilterBar)
end)
test("social shared gaps: pooled social header updates icon and click handler",function()
    trackingClient("forever")
    local h=CreateFrame("Button",nil,UIParent,"SocialUIScrollableHeaderTemplate")
    local node={GetData=function() return {headerText="Requests"} end,IsCollapsed=function() return true end}
    h:Initialize(node)
    T.eq(h.ButtonText:GetText(),"Requests")
    T.eq(h.CollapseButton.Icon:GetAtlas(),"common-button-list-plus")
    h:SetClickHandler(function(button) button:UpdateCollapsedState(false) end)
    h:OnClick("LeftButton")
    T.eq(h.CollapseButton.Icon:GetAtlas(),"common-button-list-minus")
    local t=CreateFrame("Button",nil,UIParent,"SocialCardActionButtonTemplate")
    local seen=0
    t.RefreshIcon=function() seen=seen+1 end
    t:SetEnabledState(false)
    T.eq(t:IsEnabled(),false)
    T.eq(seen,1)
end)
test("social shared gaps: search passes current text and clears on hide",function()
    trackingClient("forever")
    local box=CreateFrame("EditBox",nil,UIParent,"SocialUISearchBoxTemplate")
    local text
    box.OnSearchTextChanged=function(self) text=self:GetText() end
    box:SetText("party")
    box:OnTextChanged()
    T.eq(text,"party")
    box:OnHide()
    T.eq(box:GetText(),"")
end)
for _,client in ipairs({"era","forever"}) do
    local label="community list gaps: "..client.." "
    local function club(id)
        -- The stock panel reads the player's own member row of the selected club without a nil check.
        return {clubId=id,name="Club "..id,clubType=Enum.ClubType.Character,description="",avatarId=1,joinTime=id,
            members={{memberId=1,isSelf=true,name="Player",role=Enum.ClubRoleIdentifier.Member,presence=1}}}
    end
    local function setup()
        local st=trackingClient(client)
        local social={clubs={club(10),club(20)},clubInvites={{club=club(30),inviter={name="Host",guid="P"},
            invitationId=41,leaders={{name="Host"}}}}}
        st.character.state().social=social
        st.fireEvent=function() end
        local parent=Mixin(CreateFrame("Frame",nil,UIParent),CallbackRegistryMixin)
        parent:OnLoad()
        parent.Event=CommunitiesFrameMixin.Event
        parent.ClubFinderInvitationFrame=CreateFrame("Frame",nil,parent)
        function parent:SelectClub(id,force) self.selected,self.force=id,force end
        function parent:UpdateClubSelection() self.updated=true end
        function parent:GetSelectedClubId() return self.selected end
        parent:Hide() -- the rows read parent.CommunitiesList, which the game's XML sets before the list is shown
        local list=CreateFrame("Frame",nil,parent,"CommunitiesListFrameTemplate")
        parent.CommunitiesList=list
        parent:Show()
        list:OnShow()
        return list,parent,social
    end
    test(label.."stock panel keeps one live list across hide and reopen",function()
        local st=trackingClient(client)
        local parent=CommunitiesFrame
        local list=parent.CommunitiesList
        T.eq(list,CommunitiesFrameCommunitiesList)
        T.eq(list:IsEventRegistered("CLUB_ADDED"),false)
        ShowUIPanel(parent)
        T.ok(list:IsEventRegistered("CLUB_ADDED"))
        T.ok(list.ScrollBox:GetDataProvider())
        HideUIPanel(parent)
        T.eq(list:IsEventRegistered("CLUB_ADDED"),false)
        st.character.state().social={clubInvites={{club=club(30),inviter={name="Host"},invitationId=42,leaders={}}}}
        ShowUIPanel(parent)
        T.eq(parent.CommunitiesList,list)
        T.eq(list:GetInvitations()[1].invitationId,42)
        T.ok(list.ScrollBox:GetDataProvider():Find(1).clubInfo.isInvitation)
        HideUIPanel(parent)
    end)
    test(label.."tickets precede invitations and expire when a club becomes subscribed",function()
        local list,parent,social=setup()
        T.ok(list:IsEventRegistered("CLUB_ADDED"))
        T.eq(list:GetCommunitiesList()[1].clubId,20)
        T.ok(list:AlreadyInClubOrHaveInvitation(30))
        list:AddTicket("joined",club(10))
        list:AddTicket("invited",club(30))
        T.eq(#list:GetTickets(),0)
        list:AddTicket("new",club(40))
        list:AddTicket("new",club(50))
        T.eq(#list:GetTickets(),1)
        T.eq(parent.selected,40)
        T.ok(parent.force)
        list:Update()
        local dp=list.ScrollBox:GetDataProvider()
        T.eq(dp:Find(1).clubInfo.ticketId,"new")
        T.ok(dp:Find(2).clubInfo.isInvitation)
        T.ok(dp:Find(3).clubInfo.isClub)
        table.insert(social.clubs,club(40))
        list:OnEvent("CLUB_ADDED",40)
        T.eq(list:GetTicketInfoForClubId(40),nil)
        list:OnHide()
        T.eq(list:IsEventRegistered("CLUB_ADDED"),false)
    end)
    test(label.."favorite prediction survives stale snapshots and expires on confirmation",function()
        local list,parent,social=setup()
        H.stub(_G,"GetServerTime",function() return 111 end)
        local changed
        H.stub(ChannelFrame,"OnCommunityFavoriteChanged",function(_,id) changed=id end)
        list:SetFavorite(10,true)
        T.eq(changed,10)
        T.eq(list:GetCommunitiesList()[1].clubId,10)
        T.eq(list.pendingFavorites[10],111)
        social.clubs[1].favoriteTimeStamp=nil
        list:UpdateCommunitiesList()
        T.eq(list:GetCommunitiesList()[1].favoriteTimeStamp,111)
        social.clubs[1].favoriteTimeStamp=111
        list:UpdateCommunitiesList()
        T.eq(list.pendingFavorites[10],nil)
        list:SetFavorite(10,false)
        T.eq(list:IsClubFavorite(social.clubs[1]),false)
        T.eq(list:GetCommunitiesList()[1].clubId,20)
    end)
    test(label.."club dropdown selects the current row and retains the unmarked name",function()
        local list,parent=setup()
        local d=CreateFrame("DropdownButton",nil,parent,"CommunitiesListDropdownTemplate")
        d:OnShow()
        d:GenerateMenu()
        local menu=d:GetMenuDescription()
        T.eq(menu:GetTag(),"MENU_COMMUNITIES_LIST")
        local order={}
        for _,row in menu:EnumerateElementDescriptions() do
            local info=row:GetData()
            order[#order+1]=info.clubId
            T.eq(info.dropdownText,info.name)
            T.eq(row:IsSelected(),false)
            row:Pick("MouseButton","LeftButton")
            T.eq(parent.selected,info.clubId)
            T.ok(row:IsSelected())
        end
        T.same(order,{20,10})
        d:OnHide()
    end)
    test(label.."guild button handles kiosk restrictions and disconnects",function()
        local list,parent,social=setup()
        local b=GuildMicroButton
        b:OnLoad()
        T.ok(b:IsEventRegistered("CLUB_INVITATION_ADDED_FOR_SELF"))
        b.minLevel=30
        H.stub(Kiosk,"IsEnabled",function() return true end)
        b:UpdateMicroButton()
        T.eq(b:IsEnabled(),false)
        T.eq(b.minLevel,nil)
        T.eq(b.disabledTooltip,ERR_SYSTEM_DISABLED)
        H.stub(Kiosk,"IsEnabled",function() return false end)
        social.clubsEnabled=true
        social.connected=false
        if client=="era" then C_CVar.SetCVar("useClassicGuildUI","0") end
        b:UpdateMicroButton()
        T.eq(b:IsEnabled(),false)
        T.eq(b.disabledTooltip,BLIZZARD_COMMUNITIES_SERVICES_UNAVAILABLE)
    end)
    test(label.."guild alert reflects unseen invitations and expires after six seconds",function()
        local list,parent,social=setup()
        social.clubsEnabled=true
        social.connected=true
        local b=GuildMicroButton
        b:Enable()
        b:UpdateNotificationIcon()
        T.ok(b:HasUnseenInvitations())
        T.ok(b.NotificationOverlay:IsShown())
        local f=CreateFrame("Frame",nil,parent,"CommunitiesInvitationFrameTemplate")
        f:DisplayInvitation(list:GetInvitations()[1])
        T.eq(DISPLAYED_COMMUNITIES_INVITATIONS[30],true)
        T.eq(b:HasUnseenInvitations(),false)
        T.eq(b.NotificationOverlay:IsShown(),false)
        b:SetNewClubId(30)
        local now=1
        H.stub(_G,"GetTime",function() return now end)
        list:OnNewCommunityFlashStarted()
        now=7
        T.ok(list:ShouldShowNewCommunityFlash(30))
        now=7.01
        T.eq(list:ShouldShowNewCommunityFlash(30),false)
    end)
    test(label.."reported inviter declines only the matching invitation",function()
        local list,parent,social=setup()
        local frame=CreateFrame("Frame",nil,parent,"CommunitiesInvitationFrameTemplate")
        frame:OnShow()
        frame:DisplayInvitation(list:GetInvitations()[1])
        T.eq(frame.Name:GetText(),"Club 30")
        T.eq(frame.Description:GetText() or "","")
        frame:OnEvent("PLAYER_REPORT_SUBMITTED","other")
        T.eq(#C_Club.GetInvitationsForSelf(),1)
        frame:OnEvent("PLAYER_REPORT_SUBMITTED","P")
        T.eq(#C_Club.GetInvitationsForSelf(),0)
        T.ok(parent.updated)
        T.eq(list.declinedInvitationIds[1],41)
        list:OnEvent("CLUB_INVITATION_REMOVED_FOR_SELF",41)
        T.eq(#list.declinedInvitationIds,0)
        T.eq(frame:IsShown(),false)
    end)
    test(label.."ticket dismissal removes the pending row and clears selection",function()
        local list,parent=setup()
        list:AddTicket("ticket",club(50))
        local f=CreateFrame("Frame",nil,parent,"CommunitiesTicketFrameTemplate")
        f:DisplayTicket(list:GetTicketInfoForClubId(50))
        T.eq(f.Name:GetText(),"Club 50")
        f:DeclineTicket()
        T.eq(#list:GetTickets(),0)
        T.eq(parent.selected,nil)
        T.eq(f:IsShown(),false)
    end)
end
for _,client in ipairs({"era","forever"}) do
    local toc=client=="era" and ERA or FOREVER
    local label="community link gaps: "..client.." "
    test(label.."finder data is cached before the asynchronous posting notification",function()
        T.eq(ok(9,function(ctx)
            ctx.character({social={finder={postings={{clubId=31,clubFinderGUID="P",name="Listed"}}}}})
            local f=CreateFrame("Frame")
            local waiting,seen=false,0
            f:RegisterEvent("CLUB_FINDER_RECRUITMENT_POST_RETURNED")
            f:SetScript("OnEvent",function() if waiting then seen=seen+1 end end)
            local api=C_ClubFinder
            api.ClearClubFinderPostingsCache()
            waiting=api.RequestPostingInformationFromClubId(31)
            local name=api.GetRecruitingClubInfoFromClubID(31).name
            local before=seen
            local missing=api.RequestPostingInformationFromClubId(41)
            ctx.advance(.1)
            return name,before,seen,missing
        end,toc),"returned [Listed, 0, 1, false]")
    end)
    test(label.."club error uses separate action and reason fallbacks",function()
        trackingClient(client)
        local a,e=Enum.ClubActionType.ErrorClubActionRedeemTicket,Enum.ClubErrorType.ErrorCommunitiesUnknownTicket
        H.stub(_G,"ERROR_CLUB_ACTION_REDEEM_TICKET","Plain %s")
        H.stub(_G,"ERROR_CLUB_ACTION_REDEEM_TICKET_COMMUNITY","Club %s")
        H.stub(_G,"ERROR_COMMUNITIES_UNKNOWN_TICKET","missing")
        H.stub(_G,"ERROR_COMMUNITIES_UNKNOWN_TICKET_COMMUNITY",nil)
        T.eq(GetCommunitiesErrorString(a,e,Enum.ClubType.Character),"Club missing")
        T.eq(GetCommunitiesErrorString(a,e,Enum.ClubType.BattleNet),"Plain missing")
        T.eq(GetCommunitiesErrorString(a,-1,Enum.ClubType.Guild),"Club ")
        T.eq(GetCommunitiesErrorString(-1,e,Enum.ClubType.Character),nil)
    end)
    test(label.."club errors reach the stock system message ID",function()
        T.eq(ok(9,function(ctx)
            local action=Enum.ClubActionType.ErrorClubActionRedeemTicket
            ctx.fire("CLUB_ERROR",action,Enum.ClubErrorType.ErrorCommunitiesUnknownTicket,Enum.ClubType.BattleNet)
            local font=UIErrorsFrame:GetFontStringByID(LE_GAME_ERR_SYSTEM)
            local got=font and font:GetText()
            return got~=nil and got==ERROR_CLUB_ACTION_REDEEM_TICKET:format(ERROR_COMMUNITIES_UNKNOWN_TICKET or "")
        end,toc),"returned [true]")
    end)
    test(label.."ticket link displays a pending ticket without joining",function()
        T.eq(ok(9,function(ctx)
            local c={clubId=88,clubType=Enum.ClubType.Character,avatarId=1,name="Test",description=""}
            ctx.character({social={clubTickets={valid={club=c,ticket={ticketId="valid",expirationTime=0}}}}})
            CommunitiesHyperlink.OnClickLink("valid")
            ctx.settle()
            local f=CommunitiesFrame
            local t=f.CommunitiesList:GetTicketInfoForClubId(88)
            return f:IsShown(),f:GetSelectedClubId(),t and t.ticketId,#C_Club.GetSubscribedClubs()
        end,toc),"returned [true, 88, valid, 0]")
    end)
    test(label.."calendar carries only character and guild club IDs",function()
        trackingClient(client)
        local parent=CreateFrame("Frame",nil,UIParent)
        function parent:GetSelectedClubInfo() return self.club end
        local button=Mixin(CreateFrame("Button",nil,parent),CommunitiesCalendarButtonMixin)
        local opened=0
        H.stub(_G,"ToggleCalendar",function() opened=opened+1 end)
        parent.club={clubId=28,clubType=Enum.ClubType.Guild}
        button:OnClick()
        T.eq(C_Calendar.GetNextClubId(),28)
        parent.club.clubType=Enum.ClubType.BattleNet
        button:OnClick()
        T.eq(C_Calendar.GetNextClubId(),nil)
        T.eq(opened,2)
    end)
end
for _,client in ipairs({"era","forever"}) do
    test("club startup gaps: "..client.." fresh dialog builds its class menu",function()
        trackingClient(client)
        local dialog=CommunitiesSettingsDialog
        T.eq(dialog:IsShown(),false)
        T.ok(dialog.LookingForDropdown)
        local color=GetClassColorObj("WARRIOR")
        T.eq(color,RAID_CLASS_COLORS.WARRIOR)
        T.ok(color:WrapTextInColorCode("Warrior"):find("Warrior",1,true))
        T.eq(GetClassColorObj("UNKNOWN"),nil)
    end)
end
for _,client in ipairs({"era","forever"}) do
    local label="guild utility gaps: "..client.." "
    test(label.."save permissions without a name, shift and delete a rank",function()
        local st=trackingClient(client)
        local bank={tabCost=12345,tabs={{name="First"}}}
        local g={bank=bank,rankIndex=0,ranks={"Leader","Officer","Member"},minRanks=2,members={{rankIndex=1}}}
        st.character.state().guild=g
        GuildControlSetRank(2)
        GuildControlSaveRank()
        T.eq(GuildControlGetRankName(2),"Officer")
        T.eq(GetNumMembersInRank(2),1)
        T.eq(GetGuildBankTabCost(),12345)
        SetGuildBankTabPermissions(1,1,true)
        SetGuildBankTabPermissions(1,2,false)
        SetGuildBankTabPermissions(1,3,true)
        SetGuildBankTabItemWithdraw(1,"-1")
        SetGuildBankWithdrawGoldLimit("7")
        GuildControlSaveRank()
        T.same({GetGuildBankTabPermissions(1)},{true,false,true,-1})
        T.eq(GetGuildBankWithdrawGoldLimit(),7)
        GuildControlShiftRankDown(2)
        T.eq(GetNumMembersInRank(3),1)
        T.eq(GetGuildBankWithdrawGoldLimit(),7)
        GuildControlDelRank(2)
        GuildControlSetRank(2)
        T.eq(GetGuildBankWithdrawGoldLimit(),7)
        g.rankIndex=1
        SetGuildBankWithdrawGoldLimit(85)
        SetGuildBankTabPermissions(1,1,false)
        T.eq(GetGuildBankWithdrawGoldLimit(),7)
        T.eq(GetGuildBankTabPermissions(1),true)
    end)
    test(label.."news distinguishes sticky items, unresolved links and headers",function()
        local st=trackingClient(client)
        local row=CreateFrame("Button",nil,UIParent,"CommunitiesGuildNewsButtonTemplate")
        local item={newsType=NEWS_ITEM_LOOTED,whoText="Player",whatText="Sword",isSticky=true,newsDataID=42,data={0,5}}
        st.character.state().guild={news={item,{isHeader=true,weekday=1,day=2,month=3}}}
        GuildNewsButton_SetNews(row,1)
        T.eq(row.text:GetText(),GUILD_NEWS_FORMAT3:format("Player","Sword"))
        T.eq(row.data2,5)
        T.eq(row.icon.type,"news")
        item.whatText=nil
        GuildNewsButton_SetNews(row,1)
        T.eq(row.index,nil)
        T.eq(row.newsType,nil)
        GuildNewsButton_SetNews(row,2)
        T.eq(row:IsEnabled(),false)
        T.eq(row.text:GetText(),GUILD_NEWS_DATE:format(CALENDAR_WEEKDAY_NAMES[2],3,4))
    end)
    test(label.."editor switches between message and multiline guild information",function()
        local st=trackingClient(client)
        local guild={rankIndex=2,motd="Start",infoText="History",canEditMOTD=true,canEditGuildInfo=true}
        st.character.state().guild=guild
        local parent=CommunitiesFrame.GuildDetailsFrame.Info
        parent.EditMOTDButton:Click()
        local f=CommunitiesGuildTextEditFrame
        local box=f.Container.ScrollFrame.EditBox
        T.ok(f:IsShown())
        T.eq(box:GetText(),"Start")
        box:SetText("Raid")
        box:GetScript("OnEnterPressed")(box)
        T.eq(guild.motd,"Raid")
        T.eq(f:IsShown(),false)
        parent.EditDetailsButton:Click()
        T.eq(box:GetScript("OnEnterPressed"),nil)
        T.eq(box:GetText(),"History")
        box:SetText("Charter")
        CommunitiesGuildTextEditFrameAcceptButton:Click()
        T.eq(guild.infoText,"Charter")
        T.eq(parent.DetailsFrame:GetScrollChild().Details:GetText(),"Charter")
        T.eq(f:IsShown(),false)
    end)
end
for _,client in ipairs({"era","forever"}) do
    test("guild tabard gaps: "..client.." small grid padding and double emblem tint",function()
        trackingClient(client)
        local left,right=UIParent:CreateTexture(),UIParent:CreateTexture()
        local data={emblemFileID=77,emblemStyle=15,emblemColor=CreateColor(.4,.5,.6)}
        SetSmallGuildTabardTextures("player",left,nil,nil,data)
        T.eq(left:GetTexture(),"Interface\\GuildFrame\\GuildEmblems_01")
        local a,b=19/256,35/256
        T.same({left:GetTexCoord()},{a,a,a,b,b,a,b,b})
        SetDoubleGuildTabardTextures("player",left,right,nil,nil,data)
        T.eq(right:GetTexture(),77)
        T.eq(right:GetVertexColor(),.4)
        SetSmallGuildTabardTextures("player",left,nil,nil,{})
        T.eq(left:GetTexture(),"Interface\\GuildFrame\\GuildLogo-NoLogoSm")
    end)
end
for _,client in ipairs({"era","forever"}) do
    test("interaction routing gaps: "..client.." registered manager dispatches show and hide",function()
        local st=trackingClient(client)
        local kind=Enum.PlayerInteractionType.Registrar
        local panel=CreateFrame("Frame","CTRegistrarPanel",UIParent)
        panel:Hide()
        if client=="forever" then
            RegisterPlayerInteraction(kind,{frame="CTRegistrarPanel"})
        else
            H.stub(_G,"GuildRegistrarFrame",panel)
        end
        local manager
        for _,f in ipairs(st.frames) do
            local events=rawget(f,"events")
            if events and events.PLAYER_INTERACTION_MANAGER_FRAME_SHOW and events.PLAYER_INTERACTION_MANAGER_FRAME_HIDE then
                manager=f
                break
            end
        end
        T.ok(manager)
        local dispatch=manager:GetScript("OnEvent")
        dispatch(manager,"PLAYER_INTERACTION_MANAGER_FRAME_SHOW",kind)
        T.ok(panel:IsShown())
        dispatch(manager,"PLAYER_INTERACTION_MANAGER_FRAME_HIDE",kind)
        T.eq(panel:IsShown(),false)
    end)
end
test("interaction routing gaps: forever independent load show and hide conditions",function()
    trackingClient("forever")
    local manager=Mixin(CreateFrame("Frame"),PlayerInteractionFrameManagerMixin)
    local kind=Enum.PlayerInteractionType.Registrar
    local calls={}
    local allow={}
    RegisterPlayerInteraction(kind,{frame="CTInteractionPanel",loadFunc=function()
        calls[#calls+1]="load"
        CreateFrame("Frame","CTInteractionPanel",UIParent)
    end,showFunc=function() calls[#calls+1]="show" end,hideFunc=function() calls[#calls+1]="hide" end})
    SetPlayerInteractionConditions(kind,{loadCondition=function() return allow.load end,
        showCondition=function() return allow.show end,hideCondition=function() return allow.hide end})
    manager:HideFrame(kind)
    manager:ShowFrame(kind)
    T.eq(#calls,0)
    allow.load=true
    manager:ShowFrame(kind)
    allow.show=true
    manager:ShowFrame(kind)
    manager:HideFrame(kind)
    allow.hide=true
    manager:HideFrame(kind)
    T.same(calls,{"load","show","hide"})
end)
test("interaction routing gaps: forever rename responses run on the next tick",function()
    local st=trackingClient("forever")
    local responses={}
    st.fireEvent=function(name) responses[#responses+1]=name end
    local rename={isNameChangeEnabled=true,refundEligibleEndTime=GetTime()+30}
    st.character.state().guild={name="Old",rankIndex=0,rename=rename}
    T.ok(C_GuildInfo.RequestRenameStatus())
    C_GuildInfo.RequestRenameNameCheck("New")
    C_GuildInfo.RequestGuildRename("New")
    C_GuildInfo.RequestGuildRenameRefund()
    T.eq(#responses,0)
    st.advance(.05)
    T.same(responses,{"GUILD_RENAME_STATUS_UPDATE","GUILD_RENAME_NAME_CHECK","PLAYER_GUILD_UPDATE","REQUESTED_GUILD_RENAME_RESULT","GUILD_RENAME_REFUND_RESULT"})
    rename.refundEligibleEndTime=GetTime()
    C_GuildInfo.RequestGuildRenameRefund()
    st.advance(.05)
    T.eq(#responses,5)
end)
for _,client in ipairs({"era","forever"}) do
    local label="guild bank gaps: "..client.." "
    local function bankClient()
        local st=trackingClient(client)
        st.character.set({money=50,guild={name="Guild",rankIndex=1,bank={money=100,canRepair=true,withdrawLimit=40,canWithdraw=true,
            tabs={{name="General",text="Gear",canUpdateText=true,transactions={{type="move",name="Member",itemLink="Item",count=5,tab1=1,tab2=2,day=1}}},
                {name="Hidden",text="Private",canView=false,canUpdateText=true,transactions={{type="deposit"}}}}}}})
        local events={}
        st.fireEvent=function(name,...) events[#events+1]={name,...} end
        return st,st.character.state().guild.bank,events
    end
    test(label.."hidden tabs never disclose text or transactions",function()
        local st,bank,events=bankClient()
        QueryGuildBankText(2)
        QueryGuildBankLog(2)
        SetGuildBankText(2,"No")
        T.eq(GetGuildBankText(2),nil)
        T.eq(GetNumGuildBankTransactions(2),0)
        T.eq(GetGuildBankTransaction(2,1),nil)
        T.eq(bank.tabs[2].text,"Private")
        T.eq(#events,0)
        T.eq(GetGuildBankText(1),"Gear")
        T.eq(CanEditGuildTabInfo(1),true)
        SetGuildBankText(1,"Updated")
        QueryGuildBankText(1)
        QueryGuildBankLog(1)
        T.eq(GetGuildBankText(1),"Updated")
        T.eq(GetNumGuildBankTransactions(1),1)
        T.same({GetGuildBankTransaction(1,1)},{"move","Member","Item",5,1,2,0,0,1,0})
        T.same(events,{{"GUILDBANK_TEXT_CHANGED",1},{"GUILDBANK_UPDATE_TEXT",1},{"GUILDBANKLOG_UPDATE"}})
        SetGuildBankTabInfo(1,"No",77)
        T.eq(GetGuildBankTabInfo(1),"General")
        bank.canEditTabInfo=true
        SetGuildBankTabInfo(1,"Materials",77)
        T.eq(GetGuildBankTabInfo(1),"Materials")
        T.eq(select(2,GetGuildBankTabInfo(1)),77)
        T.eq(events[4][1],"GUILDBANK_UPDATE_TABS")
    end)
    test(label.."deposits withdrawals and repairs conserve copper and respect allowances",function()
        local st,bank,events=bankClient()
        WithdrawGuildBankMoney(41)
        DepositGuildBankMoney(51)
        DepositGuildBankMoney(-1)
        WithdrawGuildBankMoney(.25)
        T.eq(#events,0)
        DepositGuildBankMoney(10)
        T.eq(GetMoney(),40)
        T.eq(GetGuildBankMoney(),110)
        WithdrawGuildBankMoney(20)
        T.eq(GetMoney(),60)
        T.eq(GetGuildBankMoney(),90)
        T.eq(GetGuildBankWithdrawMoney(),20)
        bank.canWithdraw=false
        WithdrawGuildBankMoney(1)
        T.eq(GetNumGuildBankMoneyTransactions(),2)
        local state=st.character.state()
        state.merchant={canRepair=true}
        state.equipment={[1]={maxDurability=10,durability=7,repairCost=10}}
        RepairAllItems(true)
        T.eq(GetRepairAllCost(),30)
        T.eq(GetMoney(),60)
        bank.withdrawLimit=-1
        RepairAllItems(true)
        T.eq(GetRepairAllCost(),0)
        T.eq(GetGuildBankMoney(),60)
        T.eq(GetMoney(),60)
        T.eq(GetGuildBankWithdrawMoney(),-1)
        T.eq(GetNumGuildBankMoneyTransactions(),3)
        local action,_,amount,y,m,d,h=GetGuildBankMoneyTransaction(3)
        T.same({action,amount,y,m,d,h},{"repair",30,0,0,0,0})
        T.eq(GetGuildBankMoneyTransaction(4),nil)
        QueryGuildBankLog(MAX_GUILDBANK_TABS+1)
        T.eq(events[#events][1],"GUILDBANKLOG_UPDATE")
    end)
end
for _,client in ipairs({"era","forever"}) do
    test("guild bank returns: "..client.." idle counts include trailing nils and tab filter",function()
        local st=trackingClient(client)
        T.eq(select("#",GetGuildBankTabInfo(1)),7)
        local name,icon,view,deposit,allowed,left,filtered=GetGuildBankTabInfo(1)
        T.eq(name,nil); T.eq(icon,nil); T.eq(view,nil); T.eq(deposit,nil)
        T.eq(type(allowed),"number"); T.eq(type(left),"number"); T.eq(filtered,false)
        T.eq(select("#",GetGuildBankItemInfo(1,1)),5)
        T.same({GetGuildBankItemInfo(1,1)},{[2]=0,[3]=false,[4]=false})
        T.eq(select("#",GetGuildBankItemLink()),0)
        st.character.state().guild={bank={tabs={{filtered=true}}}}
        T.eq(select(7,GetGuildBankTabInfo(1)),true)
    end)
end
test("guild bank returns: forever merchant repair state follows damaged gear",function()
    local st=trackingClient("forever")
    local state=st.character.state()
    state.merchant={canRepair=true}
    MerchantFrame_UpdateGuildBankRepair()
    T.eq(MerchantGuildBankRepairButton:IsEnabled(),false)
    T.ok(MerchantGuildBankRepairButton.Icon:IsDesaturated())
    state.equipment={[1]={maxDurability=30,durability=15}}
    MerchantFrame_UpdateGuildBankRepair()
    T.ok(MerchantGuildBankRepairButton:IsEnabled())
    T.eq(MerchantGuildBankRepairButton.Icon:IsDesaturated(),false)
end)
test("guild bank returns: forever interaction loads the bank and selects a visible tab",function()
    T.eq(ok(9,function(ctx)
        local kind=Enum.PlayerInteractionType.GuildBanker
        ctx.character({guild={name="Guild",bank={tabs={{canView=false},{name="Trade"}}}},interaction={type=kind}})
        PlayerInteractionFrameManagerMixin:ShowFrame(kind)
        local shown=GuildBankFrame:IsShown()
        local selected=GetCurrentGuildBankTab()
        PlayerInteractionFrameManagerMixin:HideFrame(kind)
        return C_AddOns.IsAddOnLoaded("Blizzard_GuildBankUI"),shown,selected,GuildBankFrame:IsShown(),C_PlayerInteractionManager.IsInteractingWithNpcOfType(kind)
    end,FOREVER),"returned [true, true, 2, false, false]")
end)
for _,client in ipairs({"era","forever"}) do
    test("guild withdrawal gaps: "..client.." canceled or denied withdrawals cannot fund a trade",function()
        local st=trackingClient(client)
        st.character.set({money=10,trade={targetMoney=5},guild={name="Guild",bank={money=200,canWithdraw=true,withdrawLimit=35}}})
        PickupGuildBankMoney(36)
        T.eq(GetCursorInfo(),nil)
        PickupGuildBankMoney(30)
        T.same({GetCursorInfo()},{"guildbankmoney",30})
        T.eq(GetCursorMoney(),30)
        C_TradeInfo.AddTradeMoney()
        T.eq(GetPlayerTradeMoney(),0)
        DropCursorMoney()
        T.eq(GetCursorMoney(),0)
        T.eq(GetGuildBankMoney(),200)
        PickupGuildBankMoney(20)
        local _,amount=GetCursorInfo()
        st.character.state().guild.bank.canWithdraw=false
        WithdrawGuildBankMoney(amount)
        ClearCursor()
        T.eq(GetGuildBankMoney(),200)
        T.eq(GetMoney(),10)
        T.eq(GetGuildBankWithdrawMoney(),35)
    end)
    test("guild withdrawal gaps: "..client.." auto-store consumes only successful withdrawals",function()
        local st=trackingClient(client)
        st.character.set({bags={[0]={size=1,slots={[1]={id=9}}}},guild={name="Guild",bank={tabs={{
            remainingWithdrawals=1,slots={{id=100,count=5},{id=200,count=3}}}}}}})
        local state=st.character.state()
        local tab=state.guild.bank.tabs[1]
        AutoStoreGuildBankItem(1,1)
        T.eq(tab.remainingWithdrawals,1)
        T.eq(tab.slots[1].count,5)
        state.bags[0].slots[1]=nil
        AutoStoreGuildBankItem(1,1)
        T.eq(tab.remainingWithdrawals,0)
        T.eq(tab.slots[1],nil)
        T.eq(state.bags[0].slots[1].count,5)
        state.bags[0].slots[1]=nil
        AutoStoreGuildBankItem(1,2)
        T.eq(tab.slots[2].count,3)
        T.eq(GetCursorInfo(),nil)
    end)
end
for _,client in ipairs({"era","forever"}) do
    local label="shared unit popup gaps: "..client.." "
    test(label.."report routes, account blocks and pet permissions",function()
        local st=trackingClient(client)
        st.capi.set({chat={lines={[17]={guid="Player-1-00000002"}},reportable={["Player-1-00000003"]=false}}})
        local c={lineID=17}
        T.ok(UnitPopupReportChatButtonMixin:CanShow(c))
        T.eq(UnitPopupReportFriendButtonMixin:CanShow(c),false)
        T.eq(UnitPopupReportChatButtonMixin:CanShow({guid="Player-1-00000002"}),false)
        T.ok(UnitPopupReportFriendButtonMixin:CanShow({guid="Player-1-00000002"}))
        T.eq(UnitPopupReportButtonMixin:CanShow({guid="Player-1-00000003"}),false)
        T.eq(UnitPopupReportGroupMemberButtonMixin:CanShow({unit="player"}),false)
        T.eq(UnitPopupPvpReportGroupMemberButtonMixin:CanShow(c),false)
        T.eq(UnitPopupCopyCharacterNameButtonMixin:CanShow({isSelf=true}),false)
        T.ok(UnitPopupCopyCharacterNameButtonMixin:CanShow({guid="Player-1-00000002"}))
        c={accountInfo={bnetAccountID=15,gameAccountInfo={characterName="Mira"}},bnetIDAccount=15}
        T.eq(UnitPopupBnetUnblockButtonMixin:CanShow(c),15)
        T.ok(UnitPopupBnetBlockButtonMixin:IsEnabled(c))
        st.character.set({pet={name="Fox",canAbandon=true,actions={},canRename=true}})
        T.ok(UnitPopupPetAbandonButtonMixin:CanShow())
        T.ok(UnitPopupPetRenameButtonMixin:CanShow())
        st.character.state().pet.canAbandon=false
        T.eq(UnitPopupPetAbandonButtonMixin:CanShow(),false)
        T.ok(UnitPopupPetDismissButtonMixin:CanShow())
    end)
    test(label.."loot specialization reads talent tabs and restores default",function()
        local st=trackingClient(client)
        local first,default=UnitPopupLootSpecialization1ButtonMixin,UnitPopupLootSpecializationDefaultButtonMixin
        if client=="era" then
            T.ok(first:CanShow())
            T.eq(first:GetText(),select(2,GetTalentTabInfo(1)))
        end
        st.character.set({talents={tabs={}}})
        T.eq(first:CanShow(),false)
        T.eq(first:GetText(),"")
        st.character.set({talents={tabs={{name="Arms",talents={{name="A",rank=2,maxRank=3}}}}}})
        T.eq(first:GetText(),"Arms")
        T.eq(first:GetSpecID(),1)
        T.ok(first:CanShow())
        T.ok(default:IsChecked())
        first:OnClick()
        T.ok(first:IsChecked())
        T.eq(default:IsChecked(),false)
        default:OnClick()
        T.eq(GetLootSpecialization(),0)
        T.eq(UnitPopupLootSpecialization4ButtonMixin:GetSpecIndex(),4)
        T.eq(UnitPopupLootSpecialization4ButtonMixin:CanShow(),false)
    end)
    if client=="forever" then
        test(label.."dungeon and raid selectors follow group and instance locks",function()
            local st=trackingClient(client)
            local d=UnitPopupDungeonDifficulty1ButtonMixin
            T.eq(d:GetDifficultyID(),1)
            T.ok(d:IsChecked())
            T.ok(d:IsEnabled())
            T.eq(UnitPopupDungeonDifficulty2ButtonMixin:GetDifficultyID(),2)
            T.eq(UnitPopupRaidDifficulty3ButtonMixin:GetDifficultyID(),16)
            T.eq(UnitPopupLegacyRaidDifficulty2ButtonMixin:GetDifficultyID(),4)
            T.ok(UnitPopupRaidDifficultyButtonMixin:IsEnabled())
            st.character.set({group={type="party",members={{name="Mira",leader=true}}}})
            T.eq(d:IsEnabled(),false)
            T.ok(d:isDisabled())
            T.eq(UnitPopupLegacyRaidDifficulty1ButtonMixin:IsEnabled(),false)
            st.character.set({instance={type="raid",difficultyID=220}})
            T.eq(UnitPopupRaidDifficultyButtonMixin:IsEnabled(),false)
            T.eq(UnitPopupDungeonDifficultyButtonMixin:IsEnabled(),false)
        end)
    end
    test(label.."player interactions follow control, connection and inspection range",function()
        local st=trackingClient(client)
        st.character.set({target={name="Mira",player=true,distance=80}})
        local c={unit="target",name="Mira"}
        local trade,inspect=UnitPopupTradeButtonMixin,UnitPopupInspectButtonMixin
        T.ok(trade:CanShow(c))
        T.ok(UnitPopupFollowButtonMixin:CanShow(c))
        T.ok(UnitPopupDuelButtonMixin:CanShow(c))
        T.ok(inspect:CanShow(c))
        T.eq(inspect:IsEnabled(c),client=="era")
        T.eq(inspect:CanShow({}),false)
        st.character.set({player={fullControl=false}})
        T.eq(trade:IsEnabled(c),false)
        st.character.set({player={fullControl=true}})
        T.ok(trade:IsEnabled(c))
        T.ok(UnitPopupWhisperButtonMixin:IsEnabled(c))
        local target=st.character.state().target
        target.dead,target.distance,target.connected=true,2,false
        T.eq(trade:IsEnabled(c),false)
        T.eq(UnitPopupDuelButtonMixin:IsEnabled(c),false)
        T.eq(UnitPopupWhisperButtonMixin:IsEnabled(c),false)
        T.ok(inspect:IsEnabled(c))
        T.ok(UnitPopupIgnoreButtonMixin:CanShow(c))
        T.eq(UnitPopupIgnoreButtonMixin:CanShow({name=UnitNameUnmodified("player")}),false)
        target.player=false
        T.eq(trade:CanShow(c),false)
        T.eq(UnitPopupIgnoreButtonMixin:CanShow(c),false)
        T.eq(UnitPopupTargetButtonMixin:CanShow({unit="target",isMobile=true}),false)
    end)
    test(label.."party leader, raid assistants and assignments gate group choices",function()
        local st=trackingClient(client)
        st.character.set({group={type="party",members={{name="Mira",player=true}}}})
        local c={unit="party1",name="Mira"}
        T.ok(UnitPopupPartyLeaveButtonMixin:CanShow(c))
        T.ok(UnitPopupPartyInstanceLeaveButtonMixin:IsEnabled(c))
        T.ok(UnitPopupConvertToRaidButtonMixin:CanShow(c))
        T.eq(UnitPopupConvertToPartyButtonMixin:CanShow(c),false)
        T.ok(UnitPopupPromoteButtonMixin:CanShow(c))
        T.ok(UnitPopupPromoteButtonMixin:IsEnabled(c))
        T.eq(UnitPopupPromoteGuideButtonMixin:CanShow(c),false)
        T.ok(UnitPopupResetInstancesButtonMixin:IsEnabled(c))
        local g=st.character.state().group
        g.type,c.unit="raid","raid2"
        T.ok(UnitPopupConvertToPartyButtonMixin:CanShow(c))
        T.ok(UnitPopupConvertToPartyButtonMixin:IsEnabled(c))
        T.ok(UnitPopupSetRaidLeaderButtonMixin:CanShow(c))
        T.ok(UnitPopupSetRaidAssistButtonMixin:CanShow(c))
        T.ok(UnitPopupSetRaidRemoveButtonMixin:CanShow(c))
        T.eq(UnitPopupSetRaidDemoteButtonMixin:CanShow(c),false)
        g.members[1].assist=true
        T.eq(UnitPopupSetRaidAssistButtonMixin:CanShow(c),false)
        T.ok(UnitPopupSetRaidDemoteButtonMixin:CanShow(c))
        g.members[1].leader=true
        T.eq(UnitPopupPromoteButtonMixin:IsEnabled(c),false)
        T.eq(UnitPopupResetInstancesButtonMixin:CanShow(c),false)
        T.eq(UnitPopupConvertToPartyButtonMixin:CanShow(c),false)
    end)
    test(label.."loot quality, highlight and PvP choices read current state",function()
        local st=trackingClient(client)
        st.character.set({group={type="party",members={{name="Mira"}}}})
        local loot=UnitPopupLootThresholdButtonMixin
        local choices=loot:GetEntries()
        T.eq(choices[1],UnitPopupItemQuality2DescButtonMixin)
        T.eq(choices[3],UnitPopupItemQuality4DescButtonMixin)
        T.ok(choices[1]:IsChecked())
        choices[3]:OnClick()
        T.ok(choices[3]:IsChecked())
        T.eq(GetLootThreshold(),4)
        T.eq(choices[1]:IsChecked(),false)
        T.eq(loot:GetText(),ITEM_QUALITY4_DESC)
        T.same({choices[1]:GetColor()},{ColorManager.GetColorDataForItemQuality(2).color:GetRGB()})
        st.character.state().group.members[1].leader=true
        T.eq(loot:GetEntries(),nil)
        local common=UnitPopupSelfHighlightCommonMixin
        SetCVar("findYourselfModeCircle",true)
        SetCVar("findYourselfModeIcon",false)
        common:SetFindSelfAnywhere()
        T.ok(GetCVarBool("findYourselfAnywhere"))
        T.ok(UnitPopupSelfHighlightCircleButtonMixin:IsChecked())
        T.eq(UnitPopupSelfHighlightIconButtonMixin:IsChecked(),false)
        T.eq(UnitPopupPvpEnableButtonMixin:IsChecked(),GetPVPDesired())
        T.eq(UnitPopupPvpDisableButtonMixin:IsChecked(),not GetPVPDesired())
    end)
    test(label.."voice settings require local player and channel moderation requires ownership",function()
        local st=trackingClient(client)
        local c={isSelf=true}
        st.capi.set({voice={enabled=true}})
        for _,b in ipairs({UnitPopupVoiceChatButtonMixin,UnitPopupVoiceChatSettingsButtonMixin,
            UnitPopupVoiceChatMicrophoneVolumeButtonMixin,UnitPopupVoiceChatSpeakerVolumeButtonMixin}) do
            T.ok(b:CanShow(c))
            T.eq(b:CanShow({}),false)
        end
        T.eq(UnitPopupVoiceChatUserVolumeButtonMixin:CanShow(c),false)
        st.capi.set({voice={enabled=false}})
        T.eq(UnitPopupVoiceChatButtonMixin:CanShow(c),false)
        H.stub(_G,"IsDisplayChannelOwner",function() return true end)
        c={channelType=Enum.ChatChannelType.Custom,name="Mira"}
        T.ok(UnitPopupChatOwnerButtonMixin:CanShow(c))
        T.ok(UnitPopupChatPromoteButtonMixin:CanShow(c))
        T.eq(UnitPopupChatDemoteButtonMixin:CanShow(c),false)
        c.moderator=true
        T.eq(UnitPopupChatOwnerButtonMixin:CanShow(c),false)
        T.ok(UnitPopupChatDemoteButtonMixin:CanShow(c))
    end)
end
for _,client in ipairs({"era","forever"}) do
    test("world control gaps: "..client.." buttons route size changes and preserve initial state",function()
        trackingClient(client)
        local era=client=="era"
        local buttons={
            SetOnMaximizedCallback=function(b,f) b.max=f end,
            SetOnMinimizedCallback=function(b,f) b.min=f end,
            Hide=function(b) b.hidden=true end,
        }
        local m=CreateFromMixins(WorldMapMixin)
        m.BorderFrame={MaximizeMinimizeFrame=buttons}
        m.MaximizeMinimizeFrame=buttons
        H.stub(_G,"C_GameRules",{IsGameRuleActive=function() return true end})
        m:SetupMinimizeMaximizeButton()
        T.eq(m.minimizedWidth,era and 610 or 702)
        T.eq(m.minimizedHeight,era and 438 or 534)
        if era then
            T.eq(m:IsMaximized(),nil)
            T.eq(m.maximizedWidth,1024)
            T.eq(m.maximizedHeight,768)
        else
            T.eq(m:IsMaximized(),false)
            T.eq(m:IsMinimized(),false)
            T.eq(m.questLogWidth,333)
            T.ok(buttons.hidden)
        end
        function m:HandleUserActionMaximizeSelf() self.isMaximized=true end
        function m:HandleUserActionMinimizeSelf() self.isMaximized=false end
        buttons.max()
        T.ok(m:IsMaximized())
        buttons.min()
        T.eq(m:IsMaximized(),false)
        if not era then T.ok(m:IsMinimized()) end
    end)
end

test("world control gaps: era toggle follows preference and dismisses opacity",function()
    trackingClient("era")
    local m=Mixin(CreateFrame("Frame"),WorldMapMixin)
    H.stub(_G,"OpacityFrame",CreateFrame("Frame"))
    H.stub(_G,"ShowUIPanel",function(f) f:Show() end)
    H.stub(_G,"HideUIPanel",function(f) f:Hide() end)
    H.stub(_G,"UpdateUIPanelPositions",function(f) T.eq(f,m) end)
    function m:SynchronizeDisplayState() self.full=self:IsMaximized() end
    function m:OnFrameSizeChanged() self.resized=(self.resized or 0)+1 end
    m:Hide()
    SetCVar("miniWorldMap",0)
    m:HandleUserActionToggleSelf()
    T.ok(m:IsShown() and m.full)
    T.eq(OpacityFrame:IsShown(),false)
    m:HandleUserActionMinimizeSelf()
    T.eq(m.full,false)
    T.ok(GetCVarBool("miniWorldMap"))
    m:HandleUserActionToggleSelf()
    T.eq(m:IsShown(),false)
    m:HandleUserActionMaximizeSelf()
    T.ok(m.full and m:IsShown())
    T.eq(m.resized,3)
    T.eq(GetCVarBool("miniWorldMap"),false)
end)

test("world control gaps: era continent lookup stops at world and resolves zone parent",function()
    trackingClient("era")
    local m=CreateFromMixins(WorldMapMixin)
    local info={mapID=7,parentMapID=8,mapType=Enum.UIMapType.World}
    function m:GetMapID() return 7 end
    H.stub(C_Map,"GetMapInfo",function(id)
        if id==7 then return info end
        if id==8 then return {mapID=8,parentMapID=0,mapType=Enum.UIMapType.Continent} end
    end)
    H.stub(MapUtil,"GetMapParentInfo",function(id,kind)
        T.eq(id,7)
        T.eq(kind,Enum.UIMapType.Continent)
        return {mapID=8}
    end)
    T.eq(m:GetCurrentMapContinent(),nil)
    info.mapType=Enum.UIMapType.Continent
    T.eq(m:GetCurrentMapContinent(),info)
    info.mapType=Enum.UIMapType.Zone
    T.eq(m:GetCurrentMapContinent().mapID,8)
end)

test("world control gaps: forever gamepad motion and quest focus events",function()
    trackingClient("forever")
    local m=CreateFromMixins(WorldMapMixin)
    local events={}
    function m:TriggerEvent(...) events[#events+1]={...} end
    m:SetFocusedQuestID(7)
    m:SetHighlightedQuestID(9)
    m:ClearFocusedQuestID()
    m:ClearHighlightedQuestID()
    T.same(events,{{"SetFocusedQuestID",7},{"SetHighlightedQuestID",9},{"ClearFocusedQuestID"},{"ClearHighlightedQuestID"}})
    m.ScrollContainer={
        SetGamepadPanMagnitude=function(_,n) m.pan=n end,
        SetGamepadZoom=function(_,n) m.zoom=n end,
    }
    m:GamepadPanSpeed(.3,.4)
    T.eq(m.pan,.5)
    m:GamepadPanSpeed(-1,1)
    T.eq(m.pan,1)
    m:GamepadZoom(1,-.5)
    T.eq(m.zoom,-(.5^1.8))
    function m:ClickHoveredPins() self.clicked=true end
    function m:NavigateToGamepadCursor() self.moved=self.clicked end
    m:GamepadMapClick()
    T.ok(m.moved)
end)

test("world control gaps: forever overlay refresh completes before post refresh",function()
    trackingClient("forever")
    local m=Mixin(CreateFrame("Frame"),WorldMapMixin)
    local a=m:AddOverlayFrame(nil,"Frame")
    local b=m:AddOverlayFrame(nil,"Frame","CENTER",a,"CENTER",1,2)
    T.eq(a.relativeFrame,m)
    T.eq(b.relativeFrame,a)
    m:SetOverlayFrameLocation(b,Enum.MapOverlayDisplayLocation.BottomRight)
    local point,relative,_,x,y=b:GetPoint()
    T.eq(point,"BOTTOMRIGHT")
    T.eq(relative,a)
    T.eq(x,-18)
    T.eq(y,15)
    local order=""
    function a:Refresh() order=order.."a" end
    function b:Refresh() order=order.."b" end
    function a:PostRefresh() order=order.."p" end
    m:RefreshOverlayFrames()
    T.eq(order,"abp")
end)

-- Source callbacks resolve mixins and navigation helpers in the loader's private environment.
for _,client in ipairs({"era","forever"}) do
    local label="map units: "..client.." "
    local function setup()
        uisClient(client,H.uiSourceDir(client),{start=1})
        local map={pins={}}
        function map:GetMapID() return 42 end
        function map:AddDataProviderEvent(e) self.event=e end
        function map:RemoveDataProviderEvent(e) T.eq(e,self.event); self.event=nil end
        function map:RemoveAllPinsByTemplate(t) self.removed,self.pins=t,{} end
        function map:AcquirePin(t,i) T.eq(t,self.removed); table.insert(self.pins,i) end
        return map
    end
    local function newPin(map,mixin)
        local p=Mixin(CreateFrame("Frame"),mixin)
        p.Texture=p:CreateTexture()
        function p:GetMap() return map end
        function p:SetPosition(x,y) self.x,self.y=x,y end
        function p:SetScalingLimits(...) self.limits={...} end
        function p:UseFrameLevelType(k) self.level=k end
        p:OnLoad()
        T.same(p.limits,{1,.825,.85})
        return p
    end
    test(label.."flag events, position and disappearance",function()
        local map=setup()
        local d=CreateFromMixins(BattlefieldFlagDataProviderMixin)
        d:OnAdded(map)
        d:OnShow()
        local event=client=="era" and "UNIT_AURA" or "ARENA_OPPONENT_UPDATE"
        T.eq(map.event,event)
        H.stub(_G,"GetNumBattlefieldFlagPositions",function() return 2 end)
        d:OnEvent("OTHER")
        T.eq(map.removed,nil)
        d:OnEvent(event)
        T.eq(map.removed,"BattlefieldFlagPinTemplate")
        T.same(map.pins,{1,2})
        d:OnHide()
        T.eq(map.event,nil)
        local present=true
        H.stub(client=="era" and _G or C_PvP,"GetBattlefieldFlagPosition",function(i,id)
            T.eq(i,2)
            T.eq(id,client=="forever" and 42 or nil)
            if present then return 0,.5,111 end
        end)
        local p=newPin(map,BattlefieldFlagMixin)
        p:OnAcquired(2)
        T.eq(p.level,"PIN_FRAME_LEVEL_BATTLEFIELD_FLAG")
        T.same({p.x,p.y,p.Texture:GetTexture(),p:GetAlpha()},{0,.5,111,1})
        present=false
        p:OnUpdate()
        T.same({p.x,p.y,p:GetAlpha()},{0,0,0})
        p.flagIndex=nil
        p:OnUpdate()
        T.ok(not p:IsShown())
    end)
    test(label.."zone vehicle filters, movement and tooltip ownership",function()
        local map=setup()
        local d=CreateFromMixins(VehicleDataProviderMixin)
        d:OnAdded(map)
        d:OnShow()
        T.eq(map.event,"PVP_VEHICLE_INFO_UPDATED")
        local v={x=.3,y=.6,isAlive=true,atlas="cart",textureWidth=28,textureHeight=19,facing=.1,name="Cart"}
        local zone=Enum.UIMapType.Zone
        local kind=zone-1
        H.stub(C_Map,"GetMapInfo",function(id) T.eq(id,42); return {mapType=kind} end)
        H.stub(C_PvP,"GetBattlefieldVehicles",function(id)
            T.eq(id,42)
            return {{x=0,isAlive=true,isPlayer=true,atlas="a"},v,{isAlive=true,atlas="a"},{x=1,atlas="a"},{x=1,isAlive=true}}
        end)
        H.stub(C_PvP,"GetBattlefieldVehicleInfo",function(i,id) T.eq(i,2); T.eq(id,42); return v end)
        d:OnEvent("OTHER")
        T.eq(map.removed,nil)
        d:OnEvent(map.event)
        T.eq(map.removed,"VehiclePinTemplate")
        T.same(map.pins,{})
        kind=zone
        d:RefreshAllData()
        T.same(map.pins,{2})
        d:OnHide()
        T.eq(map.event,nil)
        local p=newPin(map,VehiclePinMixin)
        p:OnAcquired(2)
        T.same({p:GetVehicleIndex(),p.name,p.x,p.y,p.Texture:GetAtlas(),p:GetSize()},{2,"Cart",.3,.6,"cart",28,19})
        T.eq(p.level,"PIN_FRAME_LEVEL_VEHICLE_ABOVE_GROUP_MEMBER")
        v.shouldDrawBelowPlayerBlips=true
        p:Refresh()
        T.eq(p.level,"PIN_FRAME_LEVEL_VEHICLE_BELOW_GROUP_MEMBER")
        v.x,v.facing=.8,.4
        p:OnUpdate()
        T.eq(p.x,.8)
        T.eq(p.Texture:GetRotation(),.4)
        function p:IsMouseOver() return true end
        function map:EnumeratePinsByTemplate(t)
            T.eq(t,"VehiclePinTemplate")
            local boat=CreateFrame("Frame")
            boat.name,boat.IsMouseOver="Boat",p.IsMouseOver
            local pins={p,{IsVisible=function() return false end},boat}
            return function() return table.remove(pins,1) end
        end
        local tip=CreateFrame("Frame")
        function tip:SetOwner(o) self.owner=o end
        function tip:GetOwner() return self.owner end
        function tip:SetText(t) self.text=t end
        H.stub(_G,"GameTooltip",tip)
        tip:Hide()
        p:OnMouseEnter()
        T.eq(tip.text,"Cart|nBoat")
        T.eq(tip.owner,p)
        tip.owner=nil
        p:OnMouseLeave()
        T.ok(tip:IsShown())
        tip.owner=p
        p:OnMouseLeave()
        T.ok(not tip:IsShown())
        v.isAlive=false
        p:OnUpdate()
        T.ok(not p:IsShown())
    end)
end

test("map units: era spectator scale, visibility and refresh",function()
    local st=uisClient("era",H.uiSourceDir("era"),{start=1})
    local d=CreateFromMixins(SpectatorDataProviderMixin)
    local p=Mixin(CreateFrame("Frame"),SpectatorPinMixin)
    local map={scale=2}
    local shown,sizes={},{}
    function map:AcquirePin(t,owner) T.eq(t,"SpectatorPinTemplate"); p:OnAcquired(owner); return p end
    function map:GetCanvasScale() return self.scale end
    function map:GetMapID() return 24 end
    function map:DenormalizeHorizontalSize(x) return x*500 end
    function map:DenormalizeVerticalSize(y) return y*300 end
    function p:GetMap() return map end
    function p:SetPosition(x,y) self.x,self.y=x,y end
    function p:SetNeedsPeriodicUpdate(v) self.periodic=v end
    function p:SetShouldShowUnits(k,v) shown[k]=v end
    function p:SetPinSize(k,v) sizes[k]=v end
    function p:SetUiMapID(id) self.id=id end
    function p:UpdatePlayerPins() self.updates=(self.updates or 0)+1 end
    function p:UpdateTooltips(t) self.tip=t end
    function p:SetAlphaLimits(...) self.limits={...} end
    function p:SetIgnoreGlobalPinScale(v) self.ignore=v end
    function p:UseFrameLevelType(v) self.level=v end
    local env=_G
    for i=1,debug.getinfo(p.OnLoad,"u").nups do
        local key,inner=debug.getupvalue(p.OnLoad,i)
        if key=="inner" then env=getfenv(inner) break end
    end
    H.stub(env,"UnitPositionFrameMixin",{OnLoad=function(f) f.loaded=true end,
        OnShow=function(f) f.up=true end,OnHide=function(f) f.up=false end})
    H.stub(env,"GameTooltip",{GetOwner=function() return p end,Hide=function() p.closed=true end})
    H.stub(C_Map,"GetMapDisplayInfo",function(id) T.eq(id,24); return map.hidden end)
    p:OnLoad()
    T.ok(p.loaded and p.ignore)
    T.same(p.limits,{1,1,1})
    T.eq(p.level,"PIN_FRAME_LEVEL_GROUP_MEMBER")
    d:OnAdded(map)
    T.same({p.x,p.y,p.periodic},{.5,.5,true})
    T.same(shown,{player=false,spectateda=true,spectatedb=true})
    T.same(sizes,{spectateda=8,spectatedb=8})
    d:SetUnitPinSize("player",8)
    T.eq(d:ShouldShowUnit("player"),nil)
    d:SetUnitPinSize("spectateda",0)
    T.eq(shown.spectateda,false)
    d:SetUnitPinSize("spectatedb",20)
    T.eq(sizes.spectatedb,10)
    map.scale=4
    p:OnCanvasScaleChanged()
    T.same(sizes,{spectateda=8,spectatedb=5})
    map.scale=1
    p:OnCanvasSizeChanged()
    T.same({sizes.spectatedb,p:GetSize()},{20,500,300})
    p:OnShow()
    T.eq(p.up,true)
    d:RefreshAllData(true)
    T.eq(p.id,24)
    T.eq(p.tip,env.GameTooltip)
    p:OnUpdate()
    T.eq(p.updates,2)
    map.hidden=true
    d:OnMapChanged()
    T.ok(not p:IsShown())
    p:OnHide()
    T.ok(p.closed and not p.up)
    -- Era clears the provider's map before its removal callback looks it up again.
    st.onUIFailure=function(path) error(path) end
    T.raises(function() d:OnRemoved(map) end,st.installedFrom["SpectatorDataProviderMixin.OnRemoved"]=="blizzard-ui"
        and "SpectatorDataProviderMixin.OnRemoved" or "nil")
    T.eq(d:GetMap(),nil)
end)

local function worldMapEnv(client)
    trackingClient(client or "forever")
    local fn=WorldMapMixin.OnEvent
    for i=1,debug.getinfo(fn,"u").nups do
        local key,inner=debug.getupvalue(fn,i)
        if key=="inner" then return getfenv(inner) end
    end
    return _G
end

test("world control gaps: forever layout, tutorial and display events",function()
    local env=worldMapEnv()
    local parent=CreateFrame("Frame")
    parent:SetSize(732,900)
    local m=Mixin(CreateFrame("Frame",nil,parent),WorldMapMixin)
    H.stub(env,"SetUIPanelAttribute",function(_,key,v) m.clamp=v end)
    H.stub(env,"UpdateUIPanelPositions",function() end)
    H.stub(env,"MaximizeUIPanel",function() end)
    H.stub(env,"RestoreUIPanelArea",function() end)
    H.stub(env,"C_GameRules",{IsGameRuleActive=function() return false end})
    H.stub(env,"InputUtil",{IsGamepadUIEnabled=function() return false end})
    H.stub(env,"MapCanvasMixin",{OnEvent=function(_,e) m.event=e end})
    H.stub(env,"EventRegistry",{TriggerEvent=function(_,e) m.change=e end})
    m.BorderFrame={Tutorial=CreateFrame("Frame"),Bg=CreateFrame("Frame"),TopTileStreaks=CreateFrame("Frame"),
        SetTitle=function(b,t) b.title=t end,SetBorder=function(b,s) b.border=s end,
        SetPortraitShown=function(b,s) b.portrait=s end,SetPortraitToAsset=function(b,s) b.asset=s end}
    m.NavBar,m.TitleCanvasSpacerFrame,m.BlackoutFrame=CreateFrame("Frame"),CreateFrame("Frame"),CreateFrame("Frame")
    m.minimizedWidth,m.minimizedHeight=702,534
    function m:OnFrameSizeChanged() self.changed=true end
    function m.BorderFrame.Tutorial:CheckAndShowTooltip() self.help=true end
    function m.BorderFrame.Tutorial:CheckAndHideHelpInfo() self.help=false end
    m:SetupTitle()
    T.eq(m.BorderFrame.Bg:GetParent(),m)
    T.eq(m.BorderFrame.TopTileStreaks:IsShown(),false)
    m:CheckAndShowTutorialTooltip()
    T.ok(m.BorderFrame.Tutorial.help)
    m:CheckAndHideTutorialHelpInfo()
    T.eq(m.BorderFrame.Tutorial.help,false)
    m:OnEvent("VARIABLES_LOADED")
    T.ok(m.needUpdateDisplayState)
    m:Maximize()
    T.eq(m.change,"WorldMapMaximized")
    T.eq(m:GetWidth(),702)
    T.eq(m:GetHeight(),534)
    T.eq(m.clamp,183)
    T.ok(m.BlackoutFrame:IsShown() and m.changed)
    T.eq(m.BorderFrame.Tutorial:IsShown(),false)
    parent:SetWidth(600)
    m:OnEvent("UI_SCALE_CHANGED")
    T.eq(m.event,"UI_SCALE_CHANGED")
    T.eq(m:GetWidth(),570)
    m:Minimize()
    T.eq(m.change,"WorldMapMinimized")
    T.eq(m.clamp,nil)
    T.ok(m.BorderFrame.Tutorial:IsShown() and m.BorderFrame.portrait)
    T.eq(m.BlackoutFrame:IsShown(),false)
    H.stub(env,"QuestMapFrame",CreateFrame("Frame"))
    m:AttachQuestLog()
    T.eq(m.QuestLog:GetParent(),m)
    T.eq(m.QuestLog:IsShown(),false)
    m.SidePanelToggle={OnClick=function() m.QuestLog:SetShown(not m.QuestLog:IsShown()) end}
    m:ShowQuests()
    m:ShowQuests()
    m.questLogWidth=333
    m:UpdateSpacerFrameAnchoring()
    T.eq(select(4,m.TitleCanvasSpacerFrame:GetPoint()),-336)
    m:HideQuests()
    m:HideQuests()
    T.eq(m.QuestLog:IsShown(),false)
end)

test("world control gaps: forever quest selection, back and filters",function()
    local env=worldMapEnv()
    local m=CreateFromMixins(WorldMapMixin)
    local button={questID=7,ResetButton={Click=function() m.reset=true end},
        Click=function() m.clicked=true end,OpenMenu=function() m.menu=true end}
    H.stub(env,"SmartNavigation",{GetCurrentButton=function() return button end,
        SelectFirstButton=function() m.first=true end,SelectButton=function(_,b) m.selected=b end,
        AttemptClose=function() m.close=true end,RefreshButtonGroups=function() m.refresh=true end})
    H.stub(env,"InputUtil",{IsGamepadUIEnabled=function() return true end})
    H.stub(env,"QuestMapFrame",{DetailsFrame=CreateFrame("Frame"),
        QuestsFrame={DetailsFrame={BackFrame={BackButton={Click=function() m.back=true end}}}}})
    H.stub(env,"QuestScrollFrame",{SearchBox=CreateFrame("EditBox")})
    H.stub(env,"QuestScrollFrameClearButton",{Click=function() m.clear=true end})
    H.stub(env,"RunBinding",function(b) m.binding=b end)
    H.stub(env,"C_QuestLog",{GetNumQuestLogEntries=function() return 2 end})
    H.stub(env,"QuestMapQuestOptions_TrackQuest",function(id) m.tracked=id end)
    H.stub(env,"C_SuperTrack",{GetSuperTrackedQuestID=function() return m.super end,
        ClearAllSuperTracked=function() m.super=nil end,SetSuperTrackedQuestID=function(id) m.super=id end})
    function m:FocusQuests() self.currentFocus="Quest" end
    function m:FocusDetails() self.currentFocus="Details" end
    function m:IsShown() return true end
    m.questDetailsFooter={Refresh=function() m.footer=true end}
    m:FocusQuestLogFromMap()
    T.ok(m:IsQuestDetailsFocused())
    m:OnQuestLogUpdate()
    T.ok(m.footer)
    m:GamepadBack()
    T.ok(m.back and m.first and m.refresh)
    env.QuestMapFrame.DetailsFrame:Hide()
    m:OnCloseQuestDetails()
    T.ok(m:IsQuestFocused())
    m:GamepadBack()
    T.ok(m.close and m:IsTrackFocusContextActionValid())
    m:TrackSelectedQuest()
    T.eq(m.tracked,7)
    m:FocusSelectedQuest()
    T.eq(m.super,7)
    m:FocusSelectedQuest()
    T.eq(m.super,nil)
    m:SelectArea()
    m:SelectFilters()
    m:ResetMapFilters()
    T.ok(m.clicked and m.menu and m.reset)
    m:FocusSearchBox()
    T.eq(m.selected,env.QuestScrollFrame.SearchBox)
    m:QuestLogHandleBack()
    T.ok(m.clear)
    m:FocusSearchBox()
    T.eq(m.selected:HasFocus(),false)
    m:OnOpenQuestDetails()
    T.ok(m:IsQuestDetailsFocused() and m:ShouldCombineMapAndQuestMenu())
    m:HandleMainMenu()
    T.eq(m.binding,"OPENRADIAL")
    m:HandleUnfocus()
    T.eq(m.binding,"TOGGLEUIFOCUS")
    m.QuestLog={OnButtonSelected=function(_,b) m.choice=b end}
    m:OnButtonSelected(button)
    T.eq(m.choice,button)
    m.BorderFrame={MaximizeMinimizeFrame={
        Maximize=function() m.isMaximized=true end,Minimize=function() m.isMaximized=false end}}
    H.stub(env,"GamepadMode",{FrameControlsManager={ToggleFrameControls=function(_,v) m.controls=v end}})
    function m:UpdateStateChangeIndicators() self.updated=true end
    m:ToggleFullMap()
    T.eq(m.controls,false)
    m:ToggleFullMap()
    T.ok(m.updated and m.controls)
    H.stub(env,"MapCanvasMixin",{IsCanvasMouseFocus=function() return false end})
    T.eq(m:IsCanvasMouseFocus(),false)
    m.currentFocus="Map"
    T.ok(m:IsCanvasMouseFocus())
    m.WorldMapTrackingOptionsButton={IsMenuOpen=function() return false end,
        MouseDown=function() m.down=true end,MouseUp=function() m.up=m.down end}
    m:HandleMainMenu()
    T.ok(m.up and m:IsCanvasGamepadFocus())
    T.eq(m.binding,"TOGGLEUIFOCUS")
end)

test("world control gaps: forever area navigation limits and close callback",function()
    local env=worldMapEnv()
    local m=CreateFromMixins(WorldMapMixin)
    local buttons={}
    for i=1,3 do buttons[i]=CreateFrame("Button") end
    local registrations=0
    for i=2,3 do
        buttons[i].MenuArrowButton={Event={OnMenuClose="close"},
            RegisterCallback=function(_,_,f,owner) registrations=registrations+1; m.close=function() f(owner) end end,
            OpenMenu=function() m.index=i end}
    end
    H.stub(env,"NavBar_GetButton",function(_,i) return buttons[i] end)
    H.stub(env,"NavBar_GetNumButtons",function() return #buttons end)
    H.stub(env,"GamepadMode",{ActivateBindingGroup=function() m.active=true end,DeactivateBindingGroup=function() m.active=false end})
    m.NavBar={GamepadPreviousAreaIcon=CreateFrame("Button"),GamepadNextAreaIcon=CreateFrame("Button")}
    T.eq(m:IsCurrentAreaDropdownContextValid(),buttons[3].MenuArrowButton)
    m:OpenCurrentAreaDropdownList()
    T.eq(m.index,3)
    T.ok(m.active)
    T.eq(m.NavBar.GamepadNextAreaIcon:IsEnabled(),false)
    m:OpenPreviousDropdownList()
    m:OpenPreviousDropdownList()
    T.eq(m.index,2)
    T.eq(m.NavBar.GamepadPreviousAreaIcon:IsEnabled(),false)
    m:OpenNextDropdownList()
    T.eq(m.currentNavBarIndex,3)
    T.eq(registrations,2)
    m.close()
    T.eq(m.currentNavBarIndex,nil)
    T.eq(m.active,false)
    T.eq(m.NavBar.GamepadNextAreaIcon:IsShown(),false)
end)

for _,client in ipairs({"era","forever"}) do
    test("world control gaps: "..client.." map change refreshes client controls",function()
        local env=worldMapEnv(client)
        local m=CreateFromMixins(WorldMapMixin)
        H.stub(env,"MapCanvasMixin",{
            OnMapChanged=function() m.changed=true end,
            OnShow=function() m.shown=true end,
            OnHide=function() m.shown=false end,
            OnEvent=function() m.event=true end,
        })
        H.stub(env,"C_MapInternal",{SetDebugMap=function(id) m.debugMap=id end})
        function m:GetMapID() return 7 end
        if client=="era" then
            H.stub(env,"MapUtil",{GetDisplayableMapForPlayer=function() return 7 end})
            H.stub(env,"PlaySound",function() m.sounds=(m.sounds or 0)+1 end)
            H.stub(env,"GetCVarBool",function() return true end)
            H.stub(env,"WorldMapZoomOutButton",{Enable=function() m.enabled=true end})
            H.stub(env,"WorldMapFrame_SetMapName",function() m.named=true end)
            m.menus=0
            for _,name in ipairs({"WorldMapContinentDropdown","WorldMapZoneDropdown","WorldMapZoneMinimapDropdown"}) do
                H.stub(env,name,{GenerateMenu=function() m.menus=m.menus+1 end})
            end
            function m:GetCurrentMapContinent() return {mapID=8} end
            function m:SetMapID(id) self.map=id end
            function m:ResetZoom() self.reset=true end
            m.MaximizeMinimizeFrame={Minimize=function() m.mini=true end}
            m:OnShow()
            T.eq(m.map,7)
            T.ok(m.shown and m.reset and m.mini)
            m:OnEvent("VARIABLES_LOADED")
            m:OnMapChanged()
            T.eq(m.menus,3)
            T.ok(m.event and m.enabled and m.named)
            m:OnHide()
            T.eq(m.shown,false)
            T.eq(m.sounds,2)
        else
            H.stub(env,"InputUtil",{IsGamepadUIEnabled=function() return true end})
            m.worldMapFooter={Refresh=function() m.footer=true end}
            function m:RefreshQuestLog() self.refreshed=true end
            m:OnMapChanged()
            T.ok(m.footer and m.refreshed)
            m.WorldMapTrackingOptionsButton=CreateFrame("Frame")
            m.WorldMapTrackingPinButton=CreateFrame("Frame")
            m.NavBar=CreateFrame("Frame")
            function m:GetCanvasContainer() return self.NavBar end
            m:AdjustOverlayFrames()
            T.eq(m.WorldMapTrackingOptionsButton:GetPoint(),"LEFT")
            T.eq(m.WorldMapTrackingPinButton:GetPoint(),"TOPLEFT")
        end
        T.ok(m.changed)
        T.eq(m.debugMap,7)
    end)
end

for _,client in ipairs({"era","forever"}) do
    local era=client=="era"
    local label="group map gaps: "..client.." "
    test(label.."unit frame lifecycle, ping textures and owned tooltip",function()
        local env=worldMapEnv(client)
        local p=CreateFromMixins(GroupMembersPinMixin)
        local textures={}
        H.stub(env,"UnitPositionFrameMixin",{
            OnLoad=function(f) f.loaded=true end,OnShow=function(f) f.up=true end,OnHide=function(f) f.up=false end})
        H.stub(env,"GameTooltip",{GetOwner=function() return p end,Hide=function() p.closed=true end})
        function p:SetPlayerPingTexture(k,path,w,h) textures[k]={path,w,h} end
        function p:SetPinTexture(u,path) self.arrow=path end
        function p:SetAlphaLimits(...) self.limits={...} end
        function p:SetIgnoreGlobalPinScale(v) self.ignore=v end
        function p:SetMouseOverUnitExcluded(u,v) self.excluded=v and u end
        function p:UseFrameLevelType(v) self.level=v end
        function p:StopPlayerPing() self.stopped=true end
        p.dataProvider=CreateFromMixins(GroupMembersDataProviderMixin)
        p:OnLoad()
        T.ok(p.loaded and p.ignore)
        T.eq(p.arrow,era and "Interface\\WorldMap\\WorldMapArrow" or "UI-WorldMapArrow")
        T.eq(p.excluded,"player")
        T.same(p.limits,{1,1,1})
        T.eq(p.level,"PIN_FRAME_LEVEL_GROUP_MEMBER")
        T.same(textures[Enum.PingTextureType.Rotation],{"Interface\\minimap\\UI-Minimap-Ping-Rotate",70,70})
        p:OnShow()
        T.eq(p.up,true)
        p:OnHide()
        T.ok(not p.up and p.closed and p.stopped)
    end)
    local function hint(parent)
        local h=CreateFrame("Frame",nil,parent)
        h.Text=h:CreateFontString(nil, nil, "GameFontNormal")
        for _,key in ipairs({"FadeInAnim","FadeOutAnim"}) do
            h[key]={Play=function(a) a.play=true end,Stop=function(a) a.play=false end,
                IsPlaying=function(a) return a.play end}
        end
        return h
    end
    test(label.."permanent pin, scales, visibility and clicks",function()
        local env=worldMapEnv(client)
        local p=CreateFromMixins(GroupMembersDataProviderMixin)
        T.same(p:GetUnitPinSizesTable(),era and {player=16,party=16,raid=16} or {player=27,party=11,raid=8.25})
        local map={scale=2}
        local pin=CreateFromMixins(GroupMembersPinMixin)
        local shown,sizes={},{}
        function pin:GetMap() return map end
        function map:GetMapID() return 42 end
        function map:GetCanvasScale() return self.scale end
        function map:AcquirePin(key,owner)
            T.eq(key,"GroupMembersPinTemplate")
            pin:OnAcquired(owner)
            return pin
        end
        function map:AddCanvasClickHandler(fn) self.click=fn end
        function map:RemoveCanvasClickHandler(fn) T.eq(fn,self.click); self.click=nil end
        function map:RemoveAllPinsByTemplate(key) self.removed=key end
        function map:DenormalizeHorizontalSize(x) return x*400 end
        function map:DenormalizeVerticalSize(y) return y*200 end
        function pin:SetPosition(x,y) self.x,self.y=x,y end
        function pin:SetNeedsPeriodicUpdate(v) self.periodic=v end
        function pin:SetShouldShowUnits(k,v) shown[k]=v end
        function pin:SetPinSize(k,v) sizes[k]=v end
        function pin:SetPlayerPingScale(v) self.pingScale=v end
        function pin:SetSize(w,h) self.w,self.h=w,h end
        H.stub(env,"C_Commentator",{IsSpectating=function() return map.spectating end})
        p:OnAdded(map)
        T.ok(pin.periodic and shown.raid and shown.party)
        T.same({pin.x,pin.y},{.5,.5})
        T.eq(pin.pingScale,(era and .35 or .65)/2)
        p:SetUnitPinSize("party",0)
        p:SetUnitPinSize("raid",20)
        T.eq(shown.party,false)
        T.eq(sizes.raid,era and 10 or 4.125)
        map.scale=4
        pin:OnCanvasScaleChanged()
        T.eq(sizes.raid,5)
        pin:OnCanvasSizeChanged()
        T.same({pin.w,pin.h},{400,200})
        map.spectating=true
        pin:UpdateShownUnits()
        T.eq(shown.player,not era)
        function pin:UpdatePlayerPins() self.updates=(self.updates or 0)+1 end
        function pin:UpdateTooltips(tip) self.tip=tip end
        function pin:SetUiMapID(id) self.id=id end
        function pin:Show() self.visible=true end
        function pin:Hide() self.visible=false end
        function pin:StartPlayerPing(count,delay) self.ping={count,delay} end
        H.stub(env,"C_Map",{GetMapDisplayInfo=function() return map.hide end})
        p:RefreshAllData(true)
        T.eq(pin.id,42)
        T.same(pin.ping,{2,.25})
        map.hide=true
        p:OnMapChanged()
        pin:OnUpdate()
        T.eq(pin.visible,false)
        T.ok(pin.tip and pin.updates==2)
        H.stub(env,"GetCVarBool",function() return true end)
        H.stub(env,"IsInInstance",function() return true,"pvp" end)
        H.stub(env,"GetIsPVPInactive",function(u) return u=="raid1" end)
        function pin:GetCurrentMouseOverUnits() return {player=true,raid1=true,raid2=true} end
        H.stub(env,"MenuUtil",{CreateContextMenu=function(o) map.owner=o end})
        T.eq(map:click("LeftButton"),false)
        T.eq(map:click("RightButton"),true)
        T.eq(map.owner,pin)
        T.same(pin.reportableUnits,{"raid2"})
        function p:GetMap() return map end -- Era still queries the map after base removal
        p:OnRemoved(map)
        T.eq(map.removed,"GroupMembersPinTemplate")
        T.eq(map.click,nil)
    end)
    test(label.."zoom hints follow map flags, anchors and fades",function()
        local env=worldMapEnv(client)
        local m=CreateFrame("Frame")
        function m:GetMapID() return 4 end
        function m:IsAtMaxZoom() return self.max==true end
        function m:RegisterCallback(key,fn) self[key]=fn end
        function m:UnregisterCallback(key) self[key]=nil end
        H.stub(env,"C_Map",{GetMapInfo=function() return {flags=1} end,
            GetMapArtHelpTextPosition=function() return Enum.MapCanvasPosition.TopLeft end})
        H.stub(env,"FlagsUtil",{IsSet=function(flags) return flags==1 end})
        local z=CreateFromMixins(ClickToZoomDataProviderMixin)
        function z:GetMap() return m end
        function z:ClearAllPoints() end
        z.MapLabel=hint(m)
        if not era then
            Mixin(z.MapLabel,ClickToZoomDataProvider_LabelMixin):Init("in",false)
            z.ZoomOutMapLabel=Mixin(hint(m),ClickToZoomDataProvider_LabelMixin)
            z.ZoomOutMapLabel:Init("out",true)
            T.eq(z.ZoomOutMapLabel.Text:GetText(),"out")
        end
        z:OnAdded(m)
        z:OnMapChanged()
        T.eq(z.MapLabel:GetPoint(),"TOPLEFT")
        T.eq(z.MapLabel.Text:GetPoint(),"LEFT")
        z:RefreshAllData()
        T.eq(z.MapLabel:GetAlpha(),1)
        m.max=true
        if era then z:RefreshAllData() else
            z:OnCanvasScaleChanged()
            T.eq(z.ZoomOutMapLabel:GetAlpha(),1)
        end
        T.eq(z.MapLabel:GetAlpha(),0)
        m.ZoneLabelFadeInStart(z,true)
        m.ZoneLabelFadeOutStart(z,true)
        T.ok(z.MapLabel.FadeInAnim.play and z.MapLabel.FadeOutAnim.play)
        if not era then T.ok(z.ZoomOutMapLabel.FadeInAnim.play and z.ZoomOutMapLabel.FadeOutAnim.play) end
        z:RemoveAllData()
        T.eq(z.MapLabel.FadeInAnim.play,false)
        z:OnRemoved(m)
        T.eq(m.ZoneLabelFadeOutStart,nil)
    end)
    test(label.."zone bounds, zoom thresholds, delayed label transitions",function()
        local env=worldMapEnv(client)
        local m=CreateFrame("Frame")
        local z=CreateFromMixins(ZoneLabelDataProviderMixin)
        z.ZoneLabel=hint(m)
        z:OnAdded(m)
        T.eq(z.ZoneLabel:GetFrameStrata(),"HIGH")
        local areas={}
        function m:AcquireAreaTrigger(key)
            local a={}
            function a:SetCenter(x,y) self.x,self.y=x,y end
            function a:GetCenter() return self.x,self.y end
            function a:Stretch(x,y) self.hx,self.hy=x,y end
            areas[#areas+1]=a
            return a
        end
        function m:ReleaseAreaTriggers() areas={} end
        function m:SetAreaTriggerPredicate(a,fn) a.test=fn end
        function m:SetAreaTriggerEnclosedCallback(a,fn) a.enter=fn end
        function m:GetMaxZoomViewRect() return self end
        function m:GetViewRect() return self end
        function m:GetCenter() return .5,.5 end
        function m:GetWidth() return .5 end
        function m:GetHeight() return .25 end
        function m:GetMapID() return 1 end
        function m:IsZoomingOut() return false end
        function m:GetCanvasZoomPercent() return self.zoom end
        function m:TriggerEvent(key,v) self.event={key,v} end
        H.stub(env,"C_Map",{GetMapInfo=function() return {mapType=Enum.UIMapType.Continent} end,
            GetMapChildrenInfo=function() return {{mapID=2,name="Zone"}} end,
            GetMapRectOnMap=function() return 0,.5,0,.5 end,
            GetMapArtZoneTextPosition=function() return Enum.MapCanvasPosition.BottomRight end,
            GetMapArtHelpTextPosition=function() return Enum.MapCanvasPosition.TopLeft end})
        H.stub(env,"MapUtil",{GetMapParentInfo=function() return {name="Continent"} end})
        local timer
        H.stub(env,"C_Timer",{After=function(delay,fn) T.eq(delay,.1); timer=fn end})
        z:RefreshAllData()
        z:AddZone(3,"empty",0,0,0,1)
        T.eq(#areas,2)
        local a,b=areas[1],areas[2]
        T.same({a.x,a.y,a.hx,a.hy},{.25,.25,.125,.0625})
        m.zoom=.85
        T.ok(b:test() and not a:test())
        m.zoom=.9
        T.ok(a:test() and not b:test())
        b:enter(true)
        timer()
        T.eq(z.ZoneLabel.Text:GetText(),"Continent")
        T.eq(z.ZoneLabel:GetPoint(),era and "TOPRIGHT" or "BOTTOMRIGHT")
        T.same(m.event,{"ZoneLabelFadeInStart",true})
        a:enter(true)
        z:OnCanvasPanChanged()
        b:enter(false)
        z:OnFadeInFinished()
        T.same(m.event,{"ZoneLabelFadeOutStart",true})
        z:OnFadeOutFinished()
        T.eq(z.ZoneLabel:GetPoint(),era and "TOPLEFT" or "TOPRIGHT")
        T.eq(z.ZoneLabel.Text:GetText(),"Zone")
        z:RemoveAllData()
        T.eq(z.numActiveAreas,0)
        T.eq(z.ZoneLabel:IsShown(),false)
    end)
end

for _,client in ipairs({"era","forever"}) do
    local era=client=="era"
    local label="world map controls: "..client.." "
    test(label.."overlay visibility and ownership",function()
        local env=worldMapEnv(client)
        local map=CreateFrame("Frame")
        local kind,invasion=Enum.UIMapType.Continent,5
        function map:GetMapID() return 7 end
        function map:GetCanvas() return self end
        H.stub(env.C_Map,"GetMapInfo",function() return {mapType=kind} end)
        H.stub(env,"C_InvasionInfo",{GetInvasionForUiMapID=function(id) if id==7 then return invasion end end})
        if era then
            local p=CreateFromMixins(WorldMap_InvasionDataProviderMixin)
            p:OnAdded(map)
            local frame=p.InvasionOverlay
            T.eq(frame:GetParent(),map)
            p:RefreshAllData()
            T.eq(frame:IsShown(),false)
            kind=Enum.UIMapType.Zone
            p:RefreshAllData()
            T.eq(frame:IsShown(),true)
            p:RemoveAllData()
            T.eq(frame:IsShown(),false)
            p:OnRemoved(map)
            T.eq(frame:GetParent(),nil)
        else
            local p=CreateFromMixins(WorldMap_EventOverlayDataProviderMixin)
            function p:GetMap() return map end
            H.stub(env.C_QuestLog,"GetActiveThreatMaps",function() return {4,7} end)
            local pins={}
            function map:RemoveAllPinsByTemplate(key) pins[key]=nil end
            function map:AcquirePin(key) return {SetPosition=function(_,x,y) pins[key]={x,y} end} end
            p:RefreshAllData()
            T.same(pins,{})
            kind=Enum.UIMapType.Zone
            p:RefreshAllData()
            T.same(pins,{WorldMapInvasionOverlayPinTemplate={.5,.5}})
            invasion=nil
            p:RefreshAllData()
            T.same(pins,{WorldMapThreatOverlayPinTemplate={.5,.5}})
            p:RemoveAllData()
            T.same(pins,{})
            local pin=CreateFromMixins(WorldMap_EventOverlayPinMixin)
            function pin:GetMap() return map end
            function pin:SetIgnoreGlobalPinScale(v) self.ignore=v end
            function pin:UseFrameLevelType(v) self.level=v end
            function pin:SetSize(w,h) self.size={w,h} end
            function map:DenormalizeHorizontalSize(v) return v*100 end
            function map:DenormalizeVerticalSize(v) return v*40 end
            pin:OnLoad()
            T.ok(pin.ignore)
            T.eq(pin.level,"PIN_FRAME_LEVEL_EVENT_OVERLAY")
            pin:OnAcquired()
            T.same(pin.size,{100,40})
            function map:DenormalizeVerticalSize(v) return v*60 end
            pin:OnCanvasSizeChanged()
            T.same(pin.size,{100,60})
        end
    end)
    test(label.."quest visibility, resizing and cleanup",function()
        local env=worldMapEnv(client)
        local map={GetMapID=function() return 7 end}
        function map:RemoveAllPinsByTemplate(key) self.removed=key end
        function map:DenormalizeHorizontalSize(v) return v*5 end
        function map:DenormalizeVerticalSize(v) return v*4 end
        local p=CreateFromMixins(WorldMap_WorldQuestDataProviderMixin)
        function p:GetMap() return map end
        p.activePins,p.suppressedQuests={[3]=true},{}
        p.poiQuantizer={size=75,Resize=function(_,w,h) map.size={w,h} end}
        p:OnCanvasSizeChanged()
        T.same(map.size,{94,75})
        local info={questID=3,mapID=7}
        T.eq(p:ShouldShowQuest(info),true)
        info.mapID=8
        T.eq(p:ShouldShowQuest(info),false)
        info.mapID=7
        p.focusedQuestID=6
        if not era then
            H.stub(env.C_QuestLog,"IsQuestCalling",function(id) return id==6 end)
            function p:ShouldSupertrackHighlightInfo(id) return id==3 end
            H.stub(env.C_Map,"GetMapInfo",function() return {mapType=Enum.UIMapType.Zone} end)
            info.childDepth=1
            T.eq(p:ShouldMapShowQuest(7,info),true)
        end
        T.eq(p:ShouldShowQuest(info),not era)
        H.stub(env,"WorldMap_DoesWorldQuestInfoPassFilters",function(_,ignore) return ignore end)
        T.eq(p:DoesWorldQuestInfoPassFilters(info),true)
        p.matchWorldMapFilters=true
        T.eq(p:DoesWorldQuestInfoPassFilters(info),false)
        p:RemoveAllData()
        T.same(p.activePins,{})
        T.eq(map.removed,"WorldMap_WorldQuestPinTemplate")
    end)
    test(label.."quest ticker, events and ping",function()
        local env=worldMapEnv(client)
        local p=CreateFromMixins(WorldMap_WorldQuestDataProviderMixin)
        local count,callback=0
        function p:RefreshAllData() count=count+1 end
        function p:RegisterEvent(key) self.event=key end
        function p:UnregisterEvent(key) if self.event==key then self.event=nil end end
        H.stub(env,"EventRegistry",{RegisterCallback=function(_,key) p.key=key end,
            UnregisterCallback=function(_,key) if key==p.key then p.key=nil end end})
        H.stub(env.C_Timer,"NewTicker",function(delay,fn)
            callback=fn
            return {delay=delay,Cancel=function() p.cancelled=true end}
        end)
        p:OnShow()
        T.eq(p.ticker.delay,.5)
        T.eq(p.event,"QUEST_LOG_UPDATE")
        if not era then T.eq(p.key,"Supertracking.OnChanged") end
        callback()
        p:OnEvent("QUEST_LOG_UPDATE")
        p:OnEvent(era and "SUPER_TRACKED_QUEST_CHANGED" or "SUPER_TRACKING_CHANGED")
        p:OnEvent("OTHER")
        T.eq(count,3)
        p:OnHide()
        T.ok(p.cancelled and not p.ticker and not p.event and not p.key)
        local map={}
        function p:GetMap() return map end
        function map:AcquirePin(key)
            self.template=key
            return {Play=function(_,id) p.id=id end,Stop=function() p.stopped=true end}
        end
        function p:PingPin(...) self.ping={...} end
        p:PingQuestID(5)
        p:PingQuestID(7)
        if era then
            T.ok(p.stopped and p.pingPin.dataProvider==p)
            T.eq(p.id,7)
            T.eq(map.template,"WorldQuestPingPinTemplate")
        else
            T.same(p.ping,{"questID",7,"PIN_FRAME_LEVEL_QUEST_PING"})
        end
    end)
end

for _,client in ipairs({"era","forever"}) do
    local label="spinner controls: "..client.." "
    local function setup()
        local st=uisClient(client,H.uiSourceDir(client),{start=1})
        st.onUIFailure=function(path) error(path) end
        return st
    end
    test(label.."clamp, change callback, hold and release",function()
        setup()
        local e=Mixin(CreateFrame("EditBox"),NumericInputSpinnerMixin)
        e.IncrementButton,e.DecrementButton=CreateFrame("Button"),CreateFrame("Button")
        local values={}
        e:SetOnValueChangedCallback(function(owner,n) T.eq(owner,e); table.insert(values,n) end)
        T.eq(e:GetValue(),0)
        e:SetMinMaxValues(2,8)
        if client=="forever" then T.eq(e:GetMinValue(),2); T.eq(e:GetMaxValue(),8) end
        e:Increment(10)
        e:SetNumber(10)
        e:OnTextChanged()
        T.eq(e:GetNumber(),10)
        e.clampIfInputExceedsRange,e.highlightIfInputExceedsRange=true,true
        function e:HighlightText() self.highlighted=true end
        e:OnTextChanged()
        T.ok(e.highlighted); T.eq(e:GetNumber(),8)
        e:StartDecrement()
        T.eq(e:GetScript("OnUpdate"),e.OnUpdate)
        e:OnUpdate(.25)
        T.eq(e:GetValue(),7)
        e.startTime=GetTime()-4
        e:OnUpdate(.25)
        T.ok(math.abs(e.nextUpdate-.075)<.00001)
        e:EndDecrement()
        T.eq(e:GetScript("OnUpdate"),nil)
        e:StartIncrement(); e:EndIncrement()
        T.eq(e:GetScript("OnUpdate"),nil)
        T.same(values,{2,8,7,6,7})
        T.eq(GetEditBoxMetatable(),getmetatable(e))
        e:Disable()
        T.ok(not e:IsEnabled() and not e.IncrementButton:IsEnabled() and not e.DecrementButton:IsEnabled())
        e:Enable()
        T.ok(e:IsEnabled() and e.IncrementButton:IsEnabled() and e.DecrementButton:IsEnabled())
    end)
    test(label.."level bounds and tab order",function()
        setup()
        local r=CreateFromMixins(LevelRangeFrameMixin)
        r.MinLevel,r.MaxLevel=CreateFrame("EditBox"),CreateFrame("EditBox")
        r:OnLoad()
        T.eq(r.MinLevel.nextEditBox,r.MaxLevel); T.eq(r.MaxLevel.nextEditBox,r.MinLevel)
        local seen
        r:SetLevelRangeChangedCallback(function(...) seen={...} end)
        r:SetMinLevel(8); r:OnHide()
        T.same({r:GetLevelRange()},{8,0})
        r:SetMaxLevel(6)
        r.MaxLevel:GetScript("OnTextChanged")()
        T.same(seen,{8,6})
        r:OnHide()
        T.same({r:GetLevelRange()},{6,6})
        r:Reset()
        T.same({r:GetLevelRange()},{0,0})
    end)
    test(label.."ring tooltip anchors, colors and extensions",function()
        local st=setup()
        local b=CreateFromMixins(RingedFrameWithTooltipMixin)
        if st.installedFrom["RingedFrameWithTooltipMixin.GetAppropriateTooltip"]=="fake_spinnercontrols.lua" then
            T.raises(function() b:GetAppropriateTooltip() end,"must implement")
        end
        local tip=CreateFrame("GameTooltip")
        function b:GetAppropriateTooltip() return tip end
        function b:AddExtraStuffToTooltip() self.extra=true end
        function tip:SetPoint(...) self.anchor={...} end
        function tip:SetPadding(...) self.pad={...} end
        function tip:SetMinimumWidth(w) self.minimum=w end
        local lines={}
        H.stub(_G,"GameTooltip_AddColoredLine",function(t,text,color)
            T.eq(t,tip); table.insert(lines,{text,color})
        end)
        b.simpleTooltipLine="Test"
        b.tooltipPadding,b.tooltipMinWidth=4,33
        b.tooltipAnchor,b.tooltipXOffset,b.tooltipYOffset="ANCHOR_BOTTOMLEFT",5,6
        b:OnLoad(); b:AddBlankTooltipLine(); b:AddTooltipLine("end",RED_FONT_COLOR)
        tip:Hide(); b:OnEnter()
        T.ok(b.extra and tip:IsShown()); T.eq(tip.minimum,33)
        T.same(tip.pad,{4,4,4,4}); T.same(tip.anchor,{"TOPRIGHT",b,"BOTTOMLEFT",-5,6})
        T.eq(b.tooltipLines[1].text,"Test"); T.eq(b.tooltipLines[2].text," ")
        T.eq(b.tooltipLines[3].color,RED_FONT_COLOR)
        if st.installedFrom["RingedFrameWithTooltipMixin.OnEnter"]=="fake_spinnercontrols.lua" then
            T.same(lines,{{"Test",HIGHLIGHT_FONT_COLOR},{" ",NORMAL_FONT_COLOR},{"end",RED_FONT_COLOR}})
        end
        b:OnLeave(); b:ClearTooltipLines(); b:OnEnter()
        T.ok(not tip:IsShown())
        if client=="forever" then
            function b:GetAppropriateTooltip() end
            b:HideTooltip()
        end
    end)
    test(label.."ring mask, selection and delayed flash",function()
        local st=setup()
        local b=Mixin(CreateFrame("CheckButton"),RingedMaskedButtonMixin)
        local function tex() return b:CreateTexture() end
        b.CircleMask,b.NormalTexture,b.PushedTexture,b.CheckedTexture=tex(),tex(),tex(),tex()
        b.DisabledOverlay,b.HighlightTexture,b.New,b.Ring=tex(),tex(),tex(),tex()
        b.Flash=CreateFrame("Frame")
        b.Flash.Ring,b.Flash.Ring2,b.Flash.Portrait=tex(),tex(),tex()
        b.Flash.Anim={Play=function(a) a.active=true end,Stop=function(a) a.active=false end}
        b.ringAtlas,b.highlightAtlas,b.maskAtlas="ring","highlight","mask"
        b.circleMaskSizeOffset,b.newTagYOffset,b.disabledOverlayAlpha,b.checkedTextureSize=3,2,.4,15
        b.ringWidth,b.ringHeight,b.flipTextures=25,27,true
        function b.CircleMask:SetPoint(_,target) self.target=target end
        function b:GetNormalTexture() return self.NormalTexture end
        function b:GetPushedTexture() return self.PushedTexture end
        b:OnLoad()
        T.eq(b.CircleMask.target,b); T.eq(b.Flash.Ring2:GetWidth(),25)
        T.eq(b.DisabledOverlay:GetAlpha(),.4)
        if client=="forever" then T.eq(b.CircleMask:GetAtlas(),"mask") end
        b:SetIconAtlas("icon"); T.eq(b.Flash.Portrait:GetAtlas(),"icon")
        b.allowSelectionOnDisable=true
        b:SetEnabledState(false)
        T.ok(b:IsEnabled() and b.DisabledOverlay:IsShown()); T.eq(b.Ring:GetAtlas(),"ring-disabled")
        b:OnMouseDown(); T.eq(b.CircleMask.target,b.PushedTexture)
        b:OnMouseUp(); T.eq(b.CircleMask.target,b.NormalTexture)
        b:SetEnabledState(true); T.ok(not b.DisabledOverlay:IsShown())
        b:UpdateHighlightTexture(); T.eq(b.HighlightTexture:GetAtlas(),"ring")
        b:SetChecked(true); b:UpdateHighlightTexture()
        T.eq(b.HighlightTexture:GetAtlas(),client=="era" and "charactercreate-ring-select" or "highlight")
        b:StartFlash(); st.advance(.5); b:StartFlash(); st.advance(.5)
        T.ok(not b.Flash.Anim.active)
        st.advance(.31); T.ok(b.Flash.Anim.active and b.Flash:IsShown())
        b:StopFlash(); T.ok(not b.Flash.Anim.active and not b.Flash:IsShown())
        LoadingSpinnerMixin.OnShow(b.Flash); T.ok(b.Flash.Anim.active)
        LoadingSpinnerMixin.OnHide(b.Flash); T.ok(not b.Flash.Anim.active)
    end)
end

for _,client in ipairs({"era","forever"}) do
    local label="friend controls: "..client.." "
    local era=client=="era"
    local function setup(packaged)
        local source
        if not packaged then source=H.uiSourceDir(client) end
        local st=uisClient(client,source,{start=1})
        st.onUIFailure=function(path) error(path) end
        local calls={}
        local function record(...) calls[#calls+1]={...} end
        H.stub(_G,"FriendsFrame",{})
        H.stub(_G,"PlaySound",function() end)
        H.stub(_G,"C_FriendList",{
            GetFriendInfoByIndex=function(i) return {connected=i==4,name="Friend"..i,guid="G"} end,
            SetSelectedFriend=record,RemoveFriendByIndex=record,AddFriend=record,
            IsLegacyFriendSystemEnabled=function() return true end,
        })
        return calls,record
    end
    test(label.."selection, whisper eligibility and removal",function()
        local calls,record=setup()
        H.stub(_G,"BNSetSelectedFriend",record)
        H.stub(_G,"FriendsListFrame",{ScrollBox={FindFrameByPredicate=function(_,match)
            if match(nil,{buttonType=3,id=4}) then return {LockHighlight=function() record("lock") end,
                UnlockHighlight=function() record("unlock") end} end
        end}})
        H.stub(_G,"FriendsFrameSendMessageButton",CreateFrame("Button"))
        T.eq(FriendsList_CanWhisperFriend(3,5),false)
        T.eq(FriendsList_CanWhisperFriend(2,5),true)
        T.eq(FriendsList_CanWhisperFriend(9,5),false)
        FriendsFrame_RemoveFriend()
        FriendsFrame_SelectFriend(3,4)
        T.eq(FriendsFrame.selectedFriendType,3)
        if era then T.eq(FriendsFrame.selectedFriend,nil); FriendsFrame.selectedFriend=4
        else T.eq(FriendsFrame.selectedFriend,4); T.ok(FriendsFrameSendMessageButton:IsEnabled()) end
        FriendsFrame_RemoveFriend()
        FriendsFrame_SelectFriend(2,6)
        T.same(calls,era and {{4},{4},{6}} or {{4},{"lock"},{4},{6},{"unlock"}})
    end)
    -- Source chat, summon and popup handlers capture their own UI dependencies.
    test(label.."packaged message, summon and popup callbacks",function()
        local calls,record=setup(true)
        H.stub(ChatFrameUtil,"SendTell",record)
        H.stub(ChatFrameUtil,"SendBNetTell",record)
        H.stub(_G,"BNGetFriendInfo",function() return 1,"Account" end)
        H.stub(_G,"C_BattleNet",{GetFriendAccountInfo=function() return {accountName="Account"} end})
        FriendsFrame.selectedFriend,FriendsFrame.selectedFriendType=4,3
        FriendsFrame_SendMessage()
        FriendsFrameSendMessageButton_OnClick()
        FriendsFrame.selectedFriendType=2
        FriendsFrameSendMessageButton_OnClick()
        T.same(calls,{{"Friend4"},{"Friend4"},{"Account"}})
        local b={}
        H.stub(_G,"FriendsFrame_SummonButton_Update",record)
        FriendsFrame_SummonButton_OnShow(b)
        T.eq(calls[4][1],b)
        H.stub(_G,"C_Glue",{IsOnGlueScreen=function() return true end})
        H.stub(_G,"UnitPopup_OpenMenu",record)
        FriendsFrame_ShowBNDropdown("A",false)
        FriendsFrame_ShowBNDropdown("A",false,1,"T",b,true,7,8,9,10,11,"Tag")
        FriendsFrame_ShowBNDropdown("A",true)
        T.eq(calls[5][1],"BN_FRIEND_OFFLINE")
        T.eq(calls[5][2].communityPosition,11)
        T.eq(calls[5][2].bnetIDAccount,7)
        T.eq(calls[5][2].battleTag,not era and "Tag" or nil)
        T.eq(calls[6][1],era and "BN_FRIEND" or "GLUE_FRIEND")
    end)
    test(label.."ignore, block and mute",function()
        local calls,record=setup()
        FriendsFrame.IgnoreListWindow={ScrollBox={FindFrameByPredicate=function(_,match)
            if match(nil,{squelchType=1,index=5}) then return {LockHighlight=function() record("lock") end,
                UnlockHighlight=function() record("unlock") end} end
        end}}
        C_FriendList.SetSelectedIgnore=record
        C_FriendList.GetSelectedIgnore=function() return 5 end
        C_FriendList.DelIgnoreByIndex=record
        C_FriendList.DelIgnore=function(name) record(name); return false end
        H.stub(_G,"ERR_IGNORE_NOT_FOUND","missing")
        H.stub(_G,"UIErrorsFrame",{AddExternalErrorMessage=function(_,e) record(e) end})
        H.stub(_G,"BNSetSelectedBlock",record)
        H.stub(_G,"BNGetSelectedBlock",function() return 3 end)
        H.stub(_G,"BNGetBlockedInfo",function(i) return i+7 end)
        H.stub(_G,"BNSetBlocked",record)
        H.stub(_G,"C_BattleNet",{SetBlocked=record})
        H.stub(_G,"SetSelectedMute",record)
        H.stub(_G,"MutedList_Update",function() record("update") end)
        FriendsFrame_SelectSquelched(1,5)
        FriendsFrameUnsquelchButton_OnClick()
        FriendsFrame_SelectSquelched(2,3)
        FriendsFrameUnsquelchButton_OnClick()
        FriendsFrame_UnIgnore(nil,"Unknown")
        FriendsFrame_UnBlock(nil,11)
        FriendsFrameMuteButton_OnClick({GetID=function() return 7 end})
        local expected={{5},{5},{3},{10,false},{"Unknown"},{"missing"},{11,false},{7},{"update"}}
        if not era then table.insert(expected,2,{"lock"}); table.insert(expected,5,{"unlock"}) end
        T.same(calls,expected)
    end)
    test(label.."summon and account GUID",function()
        local calls,record=setup()
        local row={}
        local b={GetParent=function() return row end}
        H.stub(_G,"BNSummonFriendByIndex",record)
        H.stub(_G,"C_RecruitAFriend",{SummonFriend=record})
        FriendsFrame_ClickSummonButton(b)
        row.buttonType,row.id=3,4
        FriendsFrame_ClickSummonButton(b)
        row.buttonType=2
        FriendsFrame_ClickSummonButton(b)
        T.same(calls,{era and {"Friend4"} or {"G","Friend4"},{4}})
        H.stub(_G,"BNGetNumFriendGameAccounts",function(i) return i end)
        H.stub(_G,"BNGetFriendGameAccountInfo",function(_,i) return unpack({[20]=i==2 and "G" or nil},1,20) end)
        H.stub(_G,"C_BattleNet",{GetFriendNumGameAccounts=BNGetNumFriendGameAccounts,
            GetFriendGameAccountInfo=function(_,i) return {playerGuid=i==2 and "G" or nil} end})
        T.eq(FriendsFrame_GetPlayerGUIDFromIndex(1),nil)
        T.eq(FriendsFrame_GetPlayerGUIDFromIndex(2),"G")
    end)
    test(label.."tooltip line spacing and reuse",function()
        setup()
        H.stub(_G,"FriendsTooltip",{height=2,maxWidth=0})
        local line=CreateFrame("Frame"):CreateFontString(nil, nil, "GameFontNormal")
        line:SetSize(180,10)
        function line:GetStringWidth() return 50 end
        line:Hide()
        T.eq(FriendsFrameTooltip_SetLine(line,UIParent,"Title",-3),line)
        T.eq(FriendsTooltip.height,15)
        T.eq(FriendsTooltip.maxWidth,58)
        T.ok(line:IsShown())
        FriendsFrameTooltip_SetLine(line)
        T.eq(FriendsTooltip.height,28)
        T.eq(line:GetText(),era and "Title" or "")
    end)
    test(label.."friends list visibility",function()
        setup()
        if era then
            local alert=CreateFrame("Frame")
            alert:Show()
            H.stub(_G,"ProductChoiceFrame",{mainAlertFrame=alert})
            H.stub(_G,"ProductChoiceFrame_OnFriendsListShown",function() alert:Hide() end)
            FriendsListFrame_OnShow({})
            T.ok(not alert:IsShown())
            return
        end
        local list={ScrollBox=CreateFrame("Frame"),ScrollBar=CreateFrame("Frame"),FriendsDisabledText=CreateFrame("Frame"):CreateFontString(nil, nil, "GameFontNormal")}
        H.stub(_G,"FriendsFrameAddFriendButton",CreateFrame("Button"))
        H.stub(_G,"SOCIAL_TAB_UNAVAILABLE","No %s")
        H.stub(_G,"SOCIAL_UI_FRIENDS_TAB_NAME","friends")
        H.stub(_G,"ADDING_FRIENDS_DISABLED","Disabled")
        local disabled=true
        H.stub(_G,"C_SocialRestrictions",{IsFriendsDisabled=function() return disabled end})
        FriendsListFrame_OnShow(list)
        T.eq(list.FriendsDisabledText:GetText(),"No friends")
        T.eq(FriendsFrameAddFriendButton.disableTooltip,"Disabled")
        T.ok(not list.ScrollBox:IsShown() and not list.ScrollBar:IsShown() and not FriendsFrameAddFriendButton:IsEnabled())
        disabled=false
        FriendsListFrame_OnShow(list)
        T.eq(FriendsFrameAddFriendButton.disableTooltip,nil)
        T.ok(list.ScrollBox:IsShown() and list.ScrollBar:IsShown() and FriendsFrameAddFriendButton:IsEnabled())
        T.ok(not list.FriendsDisabledText:IsShown())
    end)
    test(label.."friend invites and dialog cleanup",function()
        local calls,record=setup()
        H.stub(_G,"BNGetInfo",function() return 1,"Tag",nil,nil,nil,nil,false end)
        H.stub(_G,"BNSendFriendInvite",record)
        H.stub(_G,"AddFriendFrame",{BNconnected=true})
        H.stub(_G,"AddFriendNameEditBox",CreateFrame("EditBox"))
        H.stub(_G,"AddFriendNoteEditBox",{GetText=function() return "Note" end})
        H.stub(_G,"C_BattleNet",{AreTitleFriendsEnabled=function() return true end,
            SendTitleFriendInviteByName=function(name) record("title",name) end})
        H.stub(_G,"StaticPopupSpecial_Hide",function(frame) record(frame==AddFriendFrame and "add" or "report") end)
        H.stub(_G,"StaticPopup_Hide",record)
        T.eq(AddFriendFrame_IsValidBattlenetName("A@B"),false)
        AddFriendNameEditBox:SetText("A#1"); AddFriendFrame_Accept()
        AddFriendNameEditBox:SetText("B"); AddFriendFrame_Accept()
        FriendsListFrame_OnHide()
        local expected={{"A#1",era and "Note" or ""},{"add"},era and {"B"} or {"title","B"},{"add"},{"CONFIRM_BLOCK_INVITES"}}
        if era then expected[6]={"report"} end
        T.same(calls,expected)
    end)
end

for _,client in ipairs({"era","forever"}) do
    test("bag controls: "..client.." tutorial anchor",function()
        local st=uisClient(client,H.uiSourceDir(client))
        st.onUIFailure=function(path) error(path) end
        local f=CreateFrame("Frame","LockBag")
        local a=CreateFrame("Button",nil,f)
        local tip=CreateFrame("Frame")
        tip:Hide()
        ContainerFrame_AnchorTutorialToItemButton(tip,a)
        T.eq(tip.owner,f)
        T.ok(tip:IsShown())
        T.eq(select(4,tip:GetPoint()),-27)
    end)
    -- UI source captures its own cooldown and lock handlers.
    test("bag controls: "..client.." packaged lock events",function()
        uisClient(client)
        local f=CreateFrame("Frame","LockBag")
        f:SetID(2)
        f.size=2
        local a,b=CreateFrame("Button","LockBagItem1",f),CreateFrame("Button","LockBagItem2",f)
        a:SetID(2)
        b:SetID(1)
        local locked={}
        H.stub(_G,"SetItemButtonDesaturated",function(item,value) locked[item]=value end)
        H.stub(C_Container,"GetContainerItemInfo",function(id,slot)
            T.eq(id,2)
            return {isLocked=slot==1,isFiltered=slot==2}
        end)
        if client=="era" then
            H.stub(_G,"ContainerFrame1",f)
            ContainerFrame_OnLoad(f)
            T.eq(f.bagsShown,0)
            a.searchOverlay,b.searchOverlay=CreateFrame("Frame"),CreateFrame("Frame")
            ContainerFrame_OnEvent(f,"INVENTORY_SEARCH_UPDATE")
            T.ok(a.searchOverlay:IsShown() and not b.searchOverlay:IsShown())
            local cooled
            H.stub(_G,"ContainerFrame_UpdateCooldown",function(id,item) cooled=item end)
            ContainerFrame_OnEvent(f,"BAG_UPDATE_COOLDOWN")
            T.eq(cooled,b)
        else
            a.GetBagID=function() return 2 end
            b.GetBagID=a.GetBagID
            f.EnumerateValidItems=function() return ipairs({a,b}) end
            f.MatchesBagID=function(_,id) return id==2 end
            H.stub(_G,"ContainerFrameUtil_GetItemButtonAndContainer",function() return b end)
            b.IsMouseMotionFocus=function() return false end
        end
        ContainerFrame_OnEvent(f,"ITEM_LOCK_CHANGED",2,1)
        T.eq(locked[b],true)
        T.eq(locked[a],nil)
        ContainerFrame_UpdateLocked(f)
        T.eq(locked[a],false)
    end)
end

local function combinedBag(source)
    local st=uisClient("forever",source)
    st.onUIFailure=function(path) error(path) end
    local f=Mixin(CreateFrame("Frame"),ContainerFrameCombinedBagsMixin)
    f.MoneyFrame=CreateFrame("Frame",nil,f)
    f.MoneyFrame:SetHeight(20)
    H.stub(InputUtil,"IsGamepadUIEnabled",function() return false end)
    return f
end

test("bag controls: combined slots and layout",function()
    local f=combinedBag()
    H.stub(_G,"GamepadBagBar",{GetBagButton=function(_,id) return {isCollapsed=id==1} end})
    H.stub(_G,"ContainerFrame_GetContainerNumSlots",function() return 4 end)
    H.stub(C_ActionBar,"ShouldShowKeyring",function() return true end)
    f:SetBagID(2)
    T.eq(f:GetID(),2)
    T.ok(f:IsCombinedBagContainer() and f:CanUseForBagID(0))
    T.eq(f:MatchesBagID(ENDING_BAG_INDEX+1),false)
    f:Show()
    T.eq(f:IsBagOpen(0),0)
    f:SetBagSize(100)
    T.eq(f.size,4*(ENDING_BAG_INDEX+1))
    T.eq(f.shownSlots,f.size-4)
    local ids={}
    f:GetContainedBagIDs(ids)
    T.eq(ids[1],0)
    T.eq(ids[NUM_TOTAL_BAG_FRAMES+2],KEYRING_CONTAINER)
    f.itemButtonPool={GetTemplate=function() return "BagSlot" end}
    H.stub(C_XMLUtil,"GetTemplateInfo",function() return {width=32} end)
    f.GetColumns=function() return 3 end
    T.eq(f:CalculateWidth(),121)
    T.eq(f:GetPaddingHeight(),75)
    local box=CreateFrame("Frame")
    f:SetSearchBoxPoint(box)
    T.eq(box:GetWidth(),330)
    H.stub(ContainerFrameSettingsManager,"GetTokenTrackerIfShown",function() return nil end)
    T.eq(f:CalculateExtraHeight(),32)
    f:UpdateCurrencyFrames()
    T.eq(select(4,f.MoneyFrame:GetPoint()),8)
end)

test("bag controls: combined highlight and gamepad focus",function()
    local f=combinedBag(H.uiSourceDir("forever"))
    H.stub(_G,"GamepadBagBar",nil)
    local a,b=CreateFrame("Button"),CreateFrame("Button")
    a.GetBagID=function() return 1 end
    b.GetBagID=function() return 2 end
    a.GetIsBarExpanded=function() return true end
    a.BagIndicator,b.BagIndicator=CreateFrame("Frame"),CreateFrame("Frame")
    f.Items={a,b}
    f.EnumerateValidItems=function(self) return ipairs(self.Items) end
    f:OnBagSlotEnter(a)
    T.ok(a.BagIndicator:IsShown() and not b.BagIndicator:IsShown())
    f:OnBagSlotLeave(a)
    T.eq(a.BagIndicator:IsShown(),false)
    f:OnBagSlotEnter(a)
    f:ClearBagHighlights()
    T.eq(a.BagIndicator:IsShown(),false)
    local focus
    H.stub(_G,"SmartNavigation",{SetTargetButtonForFrame=function(_,frame,item) focus=item end})
    H.stub(C_Container,"GetContainerItemID",function(id) return 100+id end)
    H.stub(C_Container,"GetContainerItemInfo",function(id) return {hyperlink="item:"..id} end)
    f:SetFocusByItemID(102)
    T.eq(focus,b)
    f:SetFocusByItemLink("item:1")
    T.eq(focus,a)
    f:HideItems()
    T.ok(not a:IsShown() and not b:IsShown())
end)

test("bag controls: combined open and close",function()
    local f=combinedBag()
    local removed
    H.stub(C_NewItems,"RemoveNewItem",function(id,slot) removed={id,slot} end)
    H.stub(_G,"PlaySound",function() end)
    H.stub(_G,"UpdateContainerFrameAnchors",function() end)
    H.stub(HelpTip,"Hide",function() end)
    H.stub(ContainerFrameSettingsManager,"MarkBagsShownDirty",function() end)
    local item={GetBagID=function() return 3 end,GetID=function() return 4 end,BagIndicator=CreateFrame("Frame")}
    f.EnumerateValidItems=function() return ipairs({item}) end
    f.UpdateTokenTracker=function() end
    f.UpdateFrameSize=function() end
    f.UpdateItemLayout=function() end
    f.CloseTutorial=function() end
    f.CancelRefresh=function() end
    f.PortraitContainer={CircleMask=CreateFrame("Frame"),portrait=CreateFrame("Frame")}
    f:OnShow()
    T.ok(f:IsEventRegistered("ITEM_LOCK_CHANGED"))
    T.eq(f.PortraitContainer.CircleMask:GetNumPoints(),2)
    f:OnHide()
    T.eq(f:IsEventRegistered("ITEM_LOCK_CHANGED"),false)
    T.eq(item.BagIndicator:IsShown(),false)
    T.same(removed,{3,4})
end)

test("gamepad mode: forever panel paging, suspended focus and group return",function()
    uisClient("forever",H.uiSourceDir("forever"))
    local m=GamepadMode.FrameControlsManager
    GamepadRadial:Hide()
    T.eq(m:GetShownFrameCount(),0)
    local a,b,c=CreateFrame("Frame"),CreateFrame("Frame"),CreateFrame("Frame")
    for i,f in ipairs({a,b,c}) do
        f:SetSize(40,40)
        f:SetPoint("CENTER",UIParent,"CENTER",100*i,0)
        m:UseCustomNavigation(f)
    end
    H.stub(InputUtil,"IsGamepadUIEnabled",function() return true end)
    local hint,button,selected
    function a:ShowLeftJumpHint() hint=true end
    function a:HideLeftJumpHint() hint=false end
    H.stub(SmartNavigation,"GetCurrentButton",function() return button end)
    H.stub(SmartNavigation,"SelectButton",function(_,v) selected=v end)
    m:AddToFrameGroup(b,"bag")
    m:AddToFrameGroup(c,"bag")
    T.ok(m:FrameShown(b))
    T.ok(m:FrameShown(a,false,function() return false end))
    T.eq(m:FrameShown(a),false)
    T.ok(hint and GamepadMode.IsBindingGroupActive(m.gamepadBindings))
    T.ok(m:FocusPreviousFrame())
    T.eq(m:GetActiveFrame(),a)
    T.eq(m:FocusPreviousFrame(),false)
    button=CreateFrame("Button",nil,a)
    T.ok(m:SuspendFrame())
    T.eq(m:GetSuspendedButton(),button)
    m.gamepadBindings.functions[1].func()
    T.eq(m:GetActiveFrame(),b)
    T.ok(m:SuspendFrame())
    T.ok(m:IsSuspendedFrame(b))
    m:UnsuspendAllFrames()
    T.eq(m:GetActiveFrame(),a)
    T.eq(selected,button)
    T.eq(m:IsFrameSuspended(),false)
    m:DisableFrameFocusPagingWhenFocused(c)
    T.ok(m:FrameShown(c))
    T.eq(GamepadMode.IsBindingGroupActive(m.gamepadBindings),false)
    T.ok(m:FrameHidden(c))
    T.eq(m:GetActiveFrame(),b)
    m:ReturnToPlayerControl(b)
    T.ok(m:FrameHidden(b))
    T.eq(m.isUIFocused,false)
    m:ToggleUIFocus()
    T.ok(m.isUIFocused)
    T.ok(m:FrameHidden(a))
    T.eq(m:GetShownFrameCount(),0)
    T.eq(GamepadMode.IsBindingGroupActive(m.gamepadFallthroughCatcherBindings),false)
end)

test("gamepad mode: forever popup bindings, dimming and focus return",function()
    uisClient("forever",H.uiSourceDir("forever"))
    local m,p=GamepadMode.FrameControlsManager,GamepadMode.PopupHandler
    T.eq(C_GamePad.GetAllowHoverEventsWithFreeLook(),true)
    T.eq(p:IsStaticPopupShowing(),false)
    T.eq(p,GamepadPopupHandler)
    H.stub(InputUtil,"IsGamepadUIEnabled",function() return true end)
    local a=CreateFrame("Frame")
    m:UseCustomNavigation(a)
    m:FrameShown(a)
    local clicks=0
    H.stub(StaticPopupDialogs,"CT_FOCUS",{
        text="Confirm",button1="Accept",
        OnShow=function(d)
            function d:OnGainGamepadFocus() self.gained=true end
            function d:OnLoseGamepadFocus() self.lost=true end
        end,
        OnAccept=function() clicks=clicks+1 return true end,
    })
    local start,stop
    H.stub(InputUtil,"RegisterGamepadInit",function(_,fn) start=fn end)
    H.stub(InputUtil,"RegisterGamepadUninit",function(_,fn) stop=fn end)
    p:TrackPopupFrames()
    start()
    local d=StaticPopup_Show("CT_FOCUS")
    local b=d:GetButton1()
    T.ok(d.gained and p.activePopup==d and GamepadMode.IsBindingGroupActive(p.gamepadBindings))
    local press=p.gamepadBindings.functions[1].func
    press(false)
    press(true)
    b:Disable()
    press(true)
    T.eq(clicks,1)
    T.ok(m:FocusFrame(a))
    T.eq(C_GamePad.GetAllowHoverEventsWithFreeLook(),false)
    T.eq(d:GetAlpha(),128/255)
    T.ok(d.lost and not GamepadMode.IsBindingGroupActive(p.gamepadBindings))
    T.ok(m:FocusFrame(d))
    StaticPopup_Hide("CT_FOCUS")
    T.eq(m:GetActiveFrame(),a)
    T.eq(p:IsStaticPopupShowing(),false)
    T.eq(d:GetAlpha(),1)
    stop()
    StaticPopup_Show("CT_FOCUS")
    T.eq(p:IsStaticPopupShowing(),false)
    StaticPopup_Hide("CT_FOCUS")
end)

test("smart controls: forever direction callbacks, scroll header and recursive reset",function()
    uisClient("forever",H.uiSourceDir("forever"))
    local p=CreateFrame("Frame")
    local a,b=CreateFrame("Button",nil,p),CreateFrame("Button",nil,p)
    SmartNavigation_MarkFrameBlockingSmartNavClick(a)
    T.eq(SmartNavigation_IsFrameBlockingSmartNavClick(a),true)
    local d,log=SMART_NAV_INPUT_DIRECTION,{}
    SmartNavigation_SetButtonFrame(a,b)
    SmartNavigation_UseVerticalCursorForFrame(a)
    SmartNavigation_MarkFrameNonCollapsingScrollBoxElement(a)
    SmartNavigation_MarkScrollFrameMaintainPreviousButtonOnScroll(p)
    SmartNavigation_SetDirectionBufferThreshold(a,d.LEFT,30)
    T.eq(SmartNavigation_GetDirectionBufferThreshold(a,d.LEFT),math.rad(30))
    SmartNavigation_RegisterOutgoingNavCallback_MultiDir(a,{d.LEFT,d.RIGHT},function() log[#log+1]=1 end)
    SmartNavigation_RegisterOutgoingDirNavCallback(a,d.LEFT,function() log[#log+1]=2 end)
    SmartNavigation_CallOutgoingDirNavigationCallbacks(a,d.LEFT)
    SmartNavigation_CallOutgoingDirNavigationCallbacks(a,d.RIGHT)
    T.ok(SmartNavigation_ShouldScrollFrameMaintainPreviousButtonOnScroll(p))
    T.ok(SmartNavigation_IsFrameNonCollapsingScrollBoxElement(a))
    SmartNavigation_ResetData(p,true)
    SmartNavigation_CallOutgoingDirNavigationCallbacks(a,d.RIGHT)
    T.same(log,{1,2,1})
    T.eq(a.smartNavigationProxyTarget,b)
    T.eq(a.smartNavigationVerticalCursor,false)
    T.eq(SmartNavigation_GetDirectionBufferThreshold(a,d.LEFT),nil)
    local selected
    H.stub(_G,"SmartNavigation",{IsButtonValid=function(_,v) return v~=a end,SelectButton=function(_,v) selected=v end})
    SmartNavigation_SelectScrollBoxCurrentOrTop({GetFrames=function() return {p,a,b} end,GetScrollPercentage=function() return .1 end})
    T.eq(selected,b)
end)

test("smart controls: forever panel focus, grid, overrides and scroll input",function()
    uisClient("forever",H.uiSourceDir("forever"))
    local n=Mixin(CreateFrame("Frame"),SmartNavigationMixin)
    local p=CreateFrame("Frame",nil,UIParent)
    local sub=CreateFrame("Frame",nil,p)
    SmartNavigation_MarkFrameSubSection(sub,"inner")
    local function button(parent,x,y)
        local b=CreateFrame("Button",nil,parent)
        b:SetSize(20,20)
        b:SetPoint("BOTTOMLEFT",UIParent,"BOTTOMLEFT",x,y)
        return b
    end
    local a,b,c=button(p,20,40),button(p,70,40),button(sub,20,10)
    n.Pointer={IntroAnim=n:CreateAnimationGroup(),Icon={Cursor=n:CreateTexture()}}
    T.ok(n:OnLoad())
    n:InitializeGamepad()
    local added,removed
    n:SetSmartNavPanelInfoAddedCallback(p,function(info) added=info end)
    n:SetSmartNavPanelInfoRemovedCallback(p,function(info) removed=info end)
    n:HandlePanelOpen(p)
    T.ok(added and added==n:GetParentPanelInfo(c))
    T.eq(n:GetCurrentButton(),a)
    n:NavigateRight(true)
    n:OnUpdate(.1)
    n:NavigateRight(false)
    T.eq(n:GetCurrentButton(),b)
    n:SetWrapping(p,true)
    n:SetUseGridNavigation(p,true)
    T.eq(n:GetButtonAtGridIndex(2,1),b)
    n:Navigate(SMART_NAV_INPUT_DIRECTION.RIGHT)
    T.eq(n:GetCurrentButton(),a)
    SmartNavigation_AddJumpNavigationOverride(a,SMART_NAV_INPUT_DIRECTION.UP,b)
    n:Navigate(SMART_NAV_INPUT_DIRECTION.UP)
    T.eq(n:GetCurrentButton(),b)
    SmartNavigation_SetButtonFrame(a,c)
    n:TrySelectButton(a)
    T.ok(n:IsInFocusGroup() and n:IsButtonInCurrentFocusGroup(c))
    T.eq(n:GetCurrentButton(),c)
    n:TrySelectButton(b)
    T.ok(not n:IsInFocusGroup())
    local sf=CreateFrame("ScrollFrame",nil,p)
    sf.smartNavRightStickMaxScrollSpeed=18
    n:SetScrollFrameForFrame(p,sf)
    T.eq(n:OnGamepadRightStick(0,.5),false)
    T.eq(n.scrollSpeed,9)
    n:HideCursor(true)
    T.ok(n:IsCursorHidden() and n:IsCurrentButton(b))
    p:Hide()
    T.eq(removed,added)
    T.eq(n:GetActiveFrame(),nil)
    T.eq(n:RemovePanelInfo(p),false)
end)

test("smart controls: forever global cursor, nested scroll elements and button handlers",function()
    uisClient("forever",H.uiSourceDir("forever"))
    local p=CreateFrame("Frame",nil,UIParent)
    local b=CreateFrame("Button",nil,p)
    b:SetSize(30,30)
    b:SetPoint("CENTER",UIParent,"CENTER")
    local nav=SmartNavigation
    nav:HandlePanelOpen(p)
    nav:SetTargetButtonForFrame(p,b)
    T.eq(nav:GetCurrentButton(),b)
    nav:ActivateBinding()
    nav:OnEvent("ADDON_LOADED","Blizzard_GamepadSharedUtility")
    T.ok(GamepadMode.IsBindingGroupActive(nav.navigationBindings))
    nav:DeactivateBinding()
    T.ok(not GamepadMode.IsBindingGroupActive(nav.navigationBindings))
    local count=0
    H.stub(nav,"Navigate",function(_,v) T.eq(v.y,-1) count=count+1 end)
    nav:NavigateUp(true)
    nav:NavigateDown(true)
    nav:OnUpdate(.2)
    nav:OnUpdate(.2)
    T.eq(count,1)
    nav:OnUpdate(.01)
    nav:NavigateDown(false)
    T.eq(count,2)
    local log={}
    function b:OnSmartNavClick() log[#log+1]="click" end
    function b:MouseDown(key) log[#log+1]=key end
    function b:MouseUp() log[#log+1]="up" end
    function p:SmartNavigationCloseHandler() log[#log+1]="close" return true end
    nav:Click()
    nav:RightClick()
    SmartNavigation_MarkFrameBlockingSmartNavClick(b)
    nav:Click()
    nav:AttemptClose()
    T.same(log,{"click","RightButton","up","close"})
    local box=CreateFrame("Frame")
    local before,after=CreateFrame("Frame",nil,box),CreateFrame("Frame",nil,box)
    local child,other=CreateFrame("Button",nil,before),CreateFrame("Button",nil,after)
    function box:GetCenter() return 0,30 end
    function child:GetCenter() return 0,10 end
    function box:HasScrollableExtent() return true end
    function box:GetDerivedScrollRange() return 40 end
    function box:CalculateScrollPercentage() return .25 end
    function box:SetScrollPercentage(v) self.percent=v end
    function before:GetElementData() return "row" end
    function box:FindFrame(data) T.eq(data,"row") return after end
    local target,changed=nav:HandleScroll(child,box)
    T.eq(box.percent,.75)
    T.ok(changed and target==other)
    nav:SetScrollFrameForFrame(p,box)
    function box:GetDerivedScrollOffset() return 30 end
    box.smartNavRightStickMaxScrollSpeed=20
    nav:OnGamepadRightStick(0,1)
    nav:OnUpdate(.5)
    T.eq(box.percent,.5)
end)

test("book controls: era pages follow each skill line and shrink with the spell list",function()
    uisClient("era",H.uiSourceDir("era"))
    local f=Mixin(CreateFrame("Frame"),SpellBookFrameMixin)
    H.stub(_G,"SpellBookFrame",f)
    H.stub(_G,"SPELLBOOK_PAGENUMBERS",{})
    f:OnLoad()
    T.eq(f.selectedSkillLine,1)
    T.eq(SPELLBOOK_PAGENUMBERS.pet,1)
    local slots=13
    H.stub(_G,"GetSpellTabInfo",function(i) return "Tab",12,i*5,slots,false,0 end)
    H.stub(_G,"HasPetSpells",function() return 25,"PET" end)
    H.stub(_G,"PetHasSpellbook",function() return true end)
    H.stub(_G,"GetNumSpellTabs",function() return 2 end)
    H.stub(_G,"PAGE_NUMBER","Page %d")
    H.stub(_G,"PET_TYPE_PET","Pet")
    for _,name in ipairs({"SpellBookPrevPageButton","SpellBookNextPageButton","ShowAllSpellRanksCheckbox",
        "SpellBookSpellIconsFrame","SpellBookSideTabsFrame","SpellBookPageNavigationFrame"}) do
        H.stub(_G,name,CreateFrame("Button"))
    end
    for _,name in ipairs({"SpellBookTitleText","SpellBookPageText"}) do H.stub(_G,name,f:CreateFontString(nil, nil, "GameFontNormal")) end
    for i=1,3 do
        local tab=CreateFrame("Button")
        tab.Text=tab:CreateFontString(nil, nil, "GameFontNormal")
        H.stub(_G,"SpellBookFrameTabButton"..i,tab)
    end
    for i=1,8 do
        local name="SpellBookSkillLineTab"..i
        local tab=CreateFrame("CheckButton")
        function tab:GetName() return name end
        tab:SetID(i)
        H.stub(_G,name,tab)
        H.stub(_G,name.."Flash",f:CreateTexture())
    end
    for i=1,12 do
        local b=CreateFrame("Button")
        function b:UpdateButton() self.updated=true end
        H.stub(_G,"SpellButton"..i,b)
    end
    f:Update()
    T.ok(SpellBook_GetButtonForID(7)==SpellButton2 and SpellButton12.updated)
    T.ok(SpellBookNextPageButton:IsEnabled() and not SpellBookPrevPageButton:IsEnabled())
    SpellBookNextPageButton_OnClick()
    T.eq(SpellBook_GetCurrentPage(),2)
    T.ok(not SpellBookNextPageButton:IsEnabled())
    SpellBookSkillLineTab_OnClick(SpellBookSkillLineTab2)
    T.eq(SpellBook_GetCurrentPage(),1)
    T.eq(f.selectedSkillLineOffset,10)
    T.ok(SpellBookSkillLineTab2:GetChecked() and not SpellBookSkillLineTab2Flash:IsShown())
    f:OnEvent("LEARNED_SPELL_IN_SKILL_LINE",42,2,false)
    T.ok(SpellBookSkillLineTab2Flash:IsShown() and f.flashTabs)
    slots=12
    SpellBookSkillLineTab_OnClick(SpellBookSkillLineTab1)
    T.eq(SPELLBOOK_PAGENUMBERS[1],1)
    f.bookType=BOOKTYPE_PET
    SpellBookNextPageButton_OnClick()
    T.same({SpellBook_GetCurrentPage()},{2,3})
    T.eq(f.numPetSpells,25)
    T.ok(not SpellBookSideTabsFrame:IsShown() and not SpellBookFrameTabButton2:IsEnabled())
    SpellBookPrevPageButton_OnClick()
    T.eq(SPELLBOOK_PAGENUMBERS.pet,1)
end)

test("book controls: era passive and future spells block drag and pet clicks toggle autocast",function()
    uisClient("era",H.uiSourceDir("era"))
    local b=Mixin(CreateFrame("CheckButton"),SpellButtonMixin)
    function b:GetName() return "BookTest" end
    H.stub(_G,"BookTestIconTexture",b:CreateTexture())
    H.stub(_G,"SpellBookFrame",{bookType=BOOKTYPE_PET})
    local kind,log="SPELL",{}
    H.stub(_G,"SpellBook_GetSpellBookSlot",function() return 3,kind end)
    H.stub(_G,"PickupSpellBookItem",function(slot,t) log[#log+1]=t..slot end)
    H.stub(_G,"ToggleSpellAutocast",function(slot) log[#log+1]=slot end)
    H.stub(_G,"IsModifiedClick",function() return false end)
    function b:UpdateButton() log[#log+1]="refresh" end
    b:OnShow()
    T.ok(b:IsEventRegistered("CURSOR_CHANGED"))
    b.isPassive=true
    b:OnDragStart()
    b:OnClick("RightButton")
    b.isPassive=false
    kind="FUTURESPELL"
    b:OnReceiveDrag()
    kind="SPELL"
    b:OnDragStart()
    b:OnEvent("CURSOR_CHANGED")
    b:OnEvent("CURSOR_CHANGED")
    b:OnClick("RightButton")
    T.same(log,{"pet3","refresh",3})
    b:OnHide()
    T.ok(not b:IsEventRegistered("CURSOR_CHANGED"))
end)

for _,client in ipairs({"era","forever"}) do
    test("book controls: "..client.." flyout uses display limit and action bar usability",function()
        uisClient(client,H.uiSourceDir(client))
        local b=Mixin(CreateFrame("CheckButton"),SpellFlyoutPopupButtonMixin)
        function b:GetName() return "BookPopup" end
        local count,icon=b:CreateFontString(nil, nil, "GameFontNormal"),b:CreateTexture()
        if client=="era" then
            H.stub(_G,"BookPopupCount",count)
            H.stub(_G,"BookPopupIcon",icon)
        else
            b.Count,b.icon=count,icon
        end
        b.spellID=41
        H.stub(C_Spell,"GetSpellDisplayCount",function(id,limit) return id.."/"..limit end)
        H.stub(C_Spell,"IsSpellUsable",function() return false,true end)
        H.stub(C_Spell,"IsCurrentSpell",function(id) return id==41 end)
        b:OnLoad()
        b:UpdateCount()
        T.eq(count:GetText(),"41/99")
        b:UpdateState()
        T.ok(b:GetChecked())
        b.isActionBar=true
        b:UpdateUsable()
        T.eq(icon:GetVertexColor(),128/255)
        b.isActionBar=false
        b:UpdateUsable()
        T.eq(icon:GetVertexColor(),1)
        if client=="forever" then T.same(b:GetActionButtonInfo(),{id=41}) end
    end)
end

test("book controls: era clears hidden spells and restores passive display",function()
    uisClient("era",H.uiSourceDir("era"))
    local b=Mixin(CreateFrame("CheckButton"),SpellButtonMixin)
    function b:GetName() return "BookRow" end
    function b:ClearPopup() self.cleared=true end
    H.stub(_G,"SpellBookFrame",{bookType=BOOKTYPE_SPELL})
    for _,suffix in ipairs({"IconTexture","NormalTexture","Highlight"}) do H.stub(_G,"BookRow"..suffix,b:CreateTexture()) end
    b.SpellName,b.SpellSubName=b:CreateFontString(nil, nil, "GameFontNormal"),b:CreateFontString(nil, nil, "GameFontNormal")
    H.stub(_G,"BookRowSpellName",b.SpellName)
    H.stub(_G,"BookRowSubSpellName",b.SpellSubName)
    H.stub(_G,"BookRowAutoCastOverlay",CreateFrame("Frame"))
    function BookRowAutoCastOverlay:ShowAutoCastEnabled(value) self.active=value end
    b.cooldown=CreateFrame("Cooldown")
    H.stub(_G,"BookRowCooldown",b.cooldown)
    H.stub(_G,"GetSpellTabInfo",function() return "Magic",42,1,5 end)
    H.stub(_G,"SpellBook_GetSpellBookSlot",function() return 2,"SPELL" end)
    H.stub(_G,"GetSpellTexture",function() return 44 end)
    H.stub(_G,"GetSpellAutocast",function() return true,true end)
    H.stub(_G,"IsPassiveSpell",function() return true end)
    H.stub(_G,"IsSelectedSpellBookItem",function() return true end)
    H.stub(_G,"GetSpellBookItemName",function() return "Ward" end)
    H.stub(_G,"GetSpellCooldown",function() return nil end)
    local hidden=true
    H.stub(_G,"IsSpellHidden",function() return hidden end)
    b:UpdateButton()
    T.ok(b.cleared and not b:IsEnabled() and not BookRowIconTexture:IsShown())
    hidden=false
    b:UpdateButton()
    T.ok(b:IsEnabled() and b.isPassive and b:GetChecked() and BookRowAutoCastOverlay.active)
    T.eq(b.SpellName:GetText(),"Ward")
    T.eq(BookRowNormalTexture:GetVertexColor(),0)
    T.eq(BookRowIconTexture:GetVertexColor(),.4)
end)

for _,client in ipairs({"era","forever"}) do
    local dir=H.uiSourceDir(client)
    local label="edit dialogs: "..client..(dir and " local " or " packaged ")
    local function setup()
        T.finally(H.snapshot())
        local g=_G
        local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,
            level8=true,level9=true,uiSource=dir,inspectUISource=dir and function(_,env) g=env end})
        if dir then T.ok(st.uiSource and not st.uiSource.error) end
        st.onUIFailure=function(path) error(path) end
        return EditModeSystemSettingsDialog,EditModeManagerFrame,g
    end
    test(label.."pooled controls, selection and revert",function()
        local d,m=setup()
        local k,t=Enum.EditModeActionBarSetting,Enum.EditModeSettingDisplayType
        local values={[k.Orientation]=0,[k.NumRows]=2,[k.HideBarArt]=1}
        local f={system=Enum.EditModeSystem.ActionBar,settingDisplayInfoMap={[k.NumRows]={hideSystemSelectionOnInteract=true}}}
        function f:ShouldShowSetting(key) return values[key]~=nil end
        function f:UseSettingAltName() return true end
        function f:UpdateDisplayInfoOptions(info) return info end
        function f:GetSettingValue(key) return values[key] end
        function f:SetSelectionShown(show) self.selected=show end
        function f:HasActiveChanges() return true end
        function f:AddExtraButtons(pool) self.extra=pool:Acquire(); self.extra:Show(); return true end
        function f:ClearDownKeys() self.cleared=true end
        function f:OnKeyDown(key) self.key=key end
        function f:OnKeyUp(key) if self.key==key then self.key=nil end end
        function m:OnSystemSettingChange(frame,key,value) T.eq(frame,f); values[key]=value end
        function m:RevertSystemChanges(frame) self.reverted=frame end
        d.attachedToSystem=f
        d:Show()
        d:UpdateDialog(f)
        T.ok(d.Settings:IsShown() and d.Buttons.Divider:IsShown() and f.extra:IsShown())
        local function active(kind) for row in d:GetSettingPool(kind):EnumerateActive() do return row end end
        local slider,check,drop=active(t.Slider),active(t.Checkbox),active(t.Dropdown)
        T.eq(slider.Label:GetText(),HUD_EDIT_MODE_SETTING_ACTION_BAR_NUM_COLUMNS)
        T.eq(slider.Slider.Slider:GetValue(),2)
        slider.Slider:SetInteractionFlag(1)
        T.eq(f.selected,false)
        slider.Slider:SetValue(3)
        T.eq(values[k.NumRows],3)
        slider.Slider:ClearInteractionFlag(1)
        T.eq(f.selected,true)
        local dragging=true
        H.stub(slider.Slider.Slider,"IsDraggingThumb",function() return dragging end)
        T.eq(d:ReleaseNonDraggingSliders(),slider)
        T.ok(check.Button:GetChecked())
        check.Button:Click()
        T.eq(values[k.HideBarArt],0)
        check:SetupSetting({displayInfo={setting=k.HideBarArt,disabled=true,disabledTooltipText="Unavailable"},
            currentValue=0,settingName="Art"})
        check:OnEnter()
        T.ok(GetAppropriateTooltip():IsOwned(check.Button))
        check:OnLeave()
        T.ok(not GetAppropriateTooltip():IsShown())
        T.eq(drop.Dropdown:GetWidth(),225)
        f.settingDisplayInfoMap[k.Orientation]={hideSystemSelectionOnInteract=true}
        drop:EditModeSettingDropdown_OnEnter()
        T.eq(f.selected,false)
        drop:EditModeSettingDropdown_OnLeave()
        T.eq(f.selected,true)
        drop.Dropdown:Pick(2)
        T.eq(values[k.Orientation],Enum.ActionBarOrientation.Vertical)
        d.Buttons.RevertChangesButton:Click()
        T.eq(m.reverted,f)
        d:OnKeyDown("LEFT")
        T.eq(f.key,"LEFT")
        d:OnKeyUp("LEFT")
        T.eq(f.key,nil)
        values={}
        dragging=false
        d:UpdateDialog(f)
        T.ok(not d.Settings:IsShown() and not check:IsShown() and not slider:IsShown())
        d:OnKeyDown("ESCAPE")
        T.ok(f.cleared and not d:IsShown())
    end)
    test(label.."anchor updates draw and release snap lines",function()
        local _,m,g=setup()
        local frame={OnAnyEditModeSystemAnchorChanged=function(self) self.changed=true end}
        local magnet=g.EditModeMagnetismManager
        if client=="era" then magnet:UpdateUIParentPoints() else magnet:UpdateTopLevelParentPoints() end
        H.stub(g.EditModeMagnetismManager,"GetMagneticFrameInfos",function(_,target)
            T.eq(target,frame)
            return {{frame=UIParent,relativePoint="TOPRIGHT",offset=-10}}
        end)
        m.registeredSystemFrames={frame}
        m:OnEditModeSystemAnchorChanged()
        m:SetSnapPreviewFrame(frame)
        m.snapEnabled=true
        m:OnUpdate()
        T.ok(frame.changed)
        local pool=m.magnetismPreviewLinePool
        T.eq(pool:GetNumActive(),2)
        local starts={}
        for line in pool:EnumerateActive() do
            local point,parent,x,y=line:GetStartPoint()
            T.ok(line:IsShown() and parent==UIParent)
            starts[point]={x,y}
        end
        local cx,cy=UIParent:GetCenter()
        T.same(starts,{LEFT={0,UIParent:GetHeight()-10-cy},TOP={UIParent:GetWidth()-10-cx,0}})
        m.snapEnabled=false
        m:OnUpdate()
        T.eq(pool:GetNumActive(),0)
    end)
    test(label.."manager glow and copied layout",function()
        local _,m,g=setup()
        m:SetHasActiveChanges(false)
        T.eq(m:TryShowUnsavedChangesGlow(),nil)
        m:SetHasActiveChanges(true)
        T.ok(m:TryShowUnsavedChangesGlow())
        m:ClearUnsavedChangesGlow()
        local copied,notice
        m.overrideLayoutInfo={layoutName="Custom"}
        H.stub(C_EditMode,"ConvertLayoutInfoToString",function(info) T.eq(info,m.overrideLayoutInfo); return "layout" end)
        H.stub(_G,"CopyToClipboard",function(s) copied=s end)
        H.stub(g.ChatFrameUtil,"DisplaySystemMessageInPrimary",function(s) notice=s end)
        m:CopyActiveLayoutToClipboard()
        T.eq(copied,"layout")
        T.ok(notice:find("Custom"))
    end)
end

test("action edit: standard, pet and stance storage boundaries",function()
    local st=uisClient("forever",H.uiSourceDir("forever"),{start=1})
    st.onUIFailure=function(path) error(path) end
    local api=C_GamepadUI
    local function input(g) st.character.set({input={gamepad=g}}) end
    input({firstStorageSlot=200,firstPetStorageSlot=300,firstActiveStanceSlot=400})
    T.eq(api.GetFirstGamepadPetActionStorageSlotIndex(),300)
    T.eq(api.GetFirstGamepadActionBarStorageSlotIndexForActiveStance(),400)
    local u=GamepadActionBarBindingUtil
    T.eq(u.GetGamepadStorageSlotIndexFromPageAndPageUnitSlotID(3,32),283)
    for _,n in ipairs({200,203,204,283,400,407}) do T.eq(api.IsValidGamepadActionStorageSlotIndex(n),true) end
    for _,n in ipairs({199,200.5,284,300,399,408}) do T.eq(api.IsValidGamepadActionStorageSlotIndex(n),false) end
    T.eq(api.IsValidGamepadPossessBarStorageSlotIndex(300),true)
    T.eq(api.IsValidGamepadPossessBarStorageSlotIndex(307),true)
    T.eq(api.IsValidGamepadPossessBarStorageSlotIndex(308),false)
    T.raises(function() input({firstActiveStanceSlot=-1}) end,"firstActiveStanceSlot")
    T.raises(function() input({firstPetStorageSlot=0}) end,"firstPetStorageSlot")
    T.eq(api.GetFirstGamepadPetActionStorageSlotIndex(),300)
    input({firstStorageSlot=200})
    T.eq(api.GetFirstGamepadActionBarStorageSlotIndexForActiveStance(),nil)
    T.eq(api.IsValidGamepadActionStorageSlotIndex(400),false)
    T.eq(api.IsValidGamepadPossessBarStorageSlotIndex(300),false)
end)

test("action edit: slot movement, rollback, undo and input filtering",function()
    local st=uisClient("forever",H.uiSourceDir("forever"),{start=1})
    st.onUIFailure=function(path) error(path) end
    local m=CreateFromMixins(GamepadActionBarEditFrameMixin)
    local slots,cur,blocked,err,refresh={[1]=11,[2]=22},nil,true,nil,0
    H.stub(_G,"GetActionInfo",function(i) if slots[i] then return "macro",slots[i] end end)
    H.stub(_G,"GetCursorInfo",function() if cur then return "macro",cur end end)
    H.stub(_G,"ClearCursor",function() cur=nil end)
    H.stub(_G,"PickupMacro",function(i) cur=i end)
    H.stub(_G,"PickupAction",function(i) slots[i],cur=nil,slots[i] end)
    H.stub(_G,"PlaceAction",function(i) if not blocked or cur~=11 then slots[i],cur=cur,slots[i] end end)
    st.character.set({input={gamepad={firstStorageSlot=1}}})
    H.stub(_G,"UIErrorsFrame",{AddMessage=function(_,s) err=s end})
    H.stub(_G,"RED_FONT_COLOR",{GetRGB=function() return 1,0,0 end})
    H.stub(_G,"GAMEPAD_BIND_FAILURE_GENERIC_FAIL","failed")
    H.stub(_G,"GamepadRadial",{IsShown=function() return false end})
    H.stub(_G,"GetBindingKey",function(key) return key:sub(-1) end)
    local bar={GetActionButtonByIndex=function(_,i) return {GetID=function() return i end} end}
    m.PageUnit={GetActiveBar=function() return bar end,IsPossessBarActiveBarForPageUnit=function() return false end}
    m.ActionTooltip=CreateFrame("Frame")
    m.EditActionBarsInfoFrame=CreateFrame("Frame")
    m.BindingInfoFrame=CreateFrame("Frame")
    m.bindingModeFooter={ShowAndActivateBindings=function(f) f.shown=true end,
        HideAndDeactivateBindings=function(f) f.shown=false end,Refresh=function() refresh=refresh+1 end}
    m.editModeFooter=CreateFromMixins(m.bindingModeFooter)
    function m:DisplayMacroAction(i) self.shownMacro=i end
    m:OnEvent("UPDATE_BINDINGS")
    T.eq(m.buttonBindingInfos[8].binding,"GAMEPADACTIONBUTTON8")
    m:TransitionToSelectActionToPickup()
    T.eq(m:CaptureActionInput({GetID=function() return 0 end}),false)
    T.eq(m:AttemptBindDown("unknown"),true)
    T.eq(m:AttemptBindDown("1"),false)
    T.eq(m.activeMode,"PLACE_OR_CLEAR_HELD_ACTION")
    T.eq(m.bindingModeFooter.shown,true)
    T.eq(refresh,1)
    T.eq(slots[1],nil)
    m:AttemptBindDown("2")
    T.eq(err,"failed")
    T.eq(slots[2],22)
    T.eq(m.shownMacro,11)
    blocked=false
    m:AttemptBindDown("2")
    T.eq(m.shownMacro,22)
    T.eq(slots[2],11)
    m:UndoEdit()
    T.eq(slots[1],22)
    T.eq(m.activeMode,"SELECT_ACTION_TO_PICKUP")
    T.eq(m.editModeFooter.shown,true)
    m:AttemptBindDown("1")
    m:TryClearHeldAction()
    T.eq(m.activeMode,"SELECT_ACTION_TO_PICKUP")
    T.eq(slots[1],nil)
end)

test("action edit: binding callbacks, prompt visibility, pet loss and title sizing",function()
    local st=uisClient("forever",H.uiSourceDir("forever"),{start=1})
    st.onUIFailure=function(path) error(path) end
    local title=CreateFrame("Frame")
    title.TitleText=title:CreateFontString(nil, nil, "GameFontNormal")
    title.TitleText:SetSize(50,20)
    title.Title="Move"
    GamepadActionBarEditFrameInfoFrameTitleBoxMixin.OnLoad(title)
    T.same({title:GetSize()},{110,54})
    local m=Mixin(CreateFrame("Frame"),GamepadActionBarEditFrameMixin)
    local suspended,modifier,active,shown,err
    local function footer()
        return {AddPromptedBinding=function(self,b) self[#self+1]=b end,
            Finalize=function(self) self.done=true end,
            HideAndDeactivateBindings=function(self) self.shown=false end,
            ShowAndActivateBindings=function(self) self.shown=true end}
    end
    H.stub(_G,"GamepadSharedUtility",{CreatePromptedBindingFooter=footer,
        CreatePromptedBinding=function(key,fn) return {fn=fn,AddCondition=function(s,f) s.usable=f end,
            SetVisibilityType=function(s,t) s.visibility=t end} end})
    H.stub(_G,"GamepadMode",{FrameControlsManager={IsFrameSuspended=function() return suspended end,
        SuspendFrame=function() suspended=true end,UnsuspendFrame=function() suspended=false end},
        SetOverrideAllowLeftRightModifiers=function(v) active=v end,
        RegisterInputModifierStateChangeCallback=function(f,s) modifier=function(v) f(s,v) end end,
        UnregisterInputModifierStateChangeCallback=function() modifier=nil end,
        ActivateBindingGroup=function(g) g.enabled=true end,DeactivateBindingGroup=function(g) g.enabled=false end})
    H.stub(_G,"ShowUIPanel",function(s) shown=s end)
    H.stub(_G,"HideUIPanel",function() shown=nil end)
    H.stub(_G,"C_SpellBook",{GetSpellBookItemInfo=function() return {name="Pet",iconID=23,itemType=Enum.SpellBookItemType.PetAction} end,
        PickupSpellBookItem=function() error("premature pickup") end})
    H.stub(_G,"GameTooltip",{SetSpellBookItem=function(s,i,b) s.book={i,b} end})
    H.stub(_G,"IsPetActive",function() return false end)
    H.stub(_G,"RED_FONT_COLOR",{GetRGB=function() return 1,0,0 end})
    H.stub(_G,"UIErrorsFrame",{AddMessage=function(_,s) err=s end})
    H.stub(_G,"GAMEPAD_EDIT_FRAME_ABORT_BIND_PET_NOT_ACTIVE","lost")
    m.ActionTooltip=CreateFrame("GameTooltip")
    m.BindingInfoFrame=CreateFrame("Frame")
    m.BindingInfoFrame.ActionName=m.BindingInfoFrame:CreateFontString(nil, nil, "GameFontNormal")
    m.BindingInfoFrame.ActionIcon=m.BindingInfoFrame:CreateTexture()
    m.EditActionBarsInfoFrame=CreateFrame("Frame")
    m.inputBindingGroups={bindingModeModified={},editModeModified={}}
    m:SetUpInfoFrameFooters()
    T.eq(m.bindingModeFooter.done,true)
    m:BindSpellBookItem(5,Enum.SpellBookSpellBank.Pet)
    T.same(m.pickupParams,{5,Enum.SpellBookSpellBank.Pet})
    T.same(m.ActionTooltip.book,m.pickupParams)
    T.eq(m.BindingInfoFrame.ActionName:GetText(),"Pet")
    T.eq(m.displayedActionType,"PETACTION")
    T.eq(m.bindingModeFooter[1].usable(),true)
    T.eq(m.bindingModeFooter[2].usable(),false)
    T.eq(m.bindingModeFooter.shown,true)
    T.eq(suspended,true)
    modifier(true)
    T.eq(m.inputBindingGroups.bindingModeModified.enabled,true)
    T.eq(m:GetScript("OnGamePadButtonDown"),nil)
    modifier(false)
    T.eq(m:GetScript("OnGamePadButtonDown"),m.AttemptBindDown)
    m:OnEvent("UNIT_PET","target")
    T.eq(active,true)
    m:OnEvent("UNIT_PET","player")
    T.eq(err,"lost")
    T.eq(m.bindingModeFooter.shown,false)
    T.eq(suspended,false)
    T.eq(modifier,nil)
    m:EnterEditMode()
    modifier(true)
    T.eq(m.inputBindingGroups.editModeModified.enabled,true)
    m.editModeFooter[1].fn()
    T.eq(active,false)
    T.eq(m.activeMode,"INACTIVE")
end)

test("action edit: possess slot checks and protected actions",function()
    local st=uisClient("forever",H.uiSourceDir("forever"),{start=1})
    st.onUIFailure=function(path) error(path) end
    local u=GamepadActionBarBindingUtil
    local charmed,cur,slot,err=true
    H.stub(_G,"IsPetActive",function() return true end)
    H.stub(_G,"UnitIsCharmed",function() return charmed end)
    H.stub(_G,"PetHasActionBar",function() return true end)
    st.character.set({input={gamepad={firstPetStorageSlot=1}}})
    H.stub(_G,"GetPetActionInfo",function() return slot end)
    H.stub(_G,"PickupPetAction",function(i) T.eq(i,1); slot,cur=cur,slot end)
    H.stub(_G,"GetCursorInfo",function() return cur end)
    H.stub(_G,"ClearCursor",function() cur=nil end)
    H.stub(_G,"UIErrorsFrame",{AddMessage=function(_,s) err=s end})
    H.stub(_G,"RED_FONT_COLOR",{GetRGB=function() return 1,0,0 end})
    H.stub(_G,"GAMEPAD_POSSESS_BAR_MODIFICATION_NOT_POSSIBLE","charmed")
    H.stub(_G,"ERR_GAMEPAD_CANNOT_CLEAR_ACTION","locked")
    T.eq(u.AssignActionToGamepadPossessBarSlot(1),false)
    T.eq(err,"charmed")
    charmed,cur=false,"macro"
    T.eq(u.AssignActionToGamepadPossessBarSlot(1),false)
    T.eq(cur,nil)
    T.eq(u.AssignActionToGamepadPossessBarSlot(1,function(v) cur=v end,"petaction"),true)
    T.eq(slot,"petaction")
    u.ClearActionFromGamepadSlot(1,true)
    T.eq(slot,nil)
    T.eq(cur,nil)
    T.eq(u.GetUnbindErrorMessage({"petaction"}),"locked")
    T.eq(u.GetUnbindErrorMessage({"flyout",253}),"locked")
    T.eq(u.GetUnbindErrorMessage({"flyout",254}),nil)
end)

test("action edit: cursor field mappings, reserved icons and page handoff",function()
    local st=uisClient("forever",H.uiSourceDir("forever"),{start=1})
    st.onUIFailure=function(path) error(path) end
    local m=CreateFromMixins(GamepadActionBarEditFrameMixin)
    local shown
    function m:UpdateActionDisplay(name,icon,_,...) shown={name,icon,...} end
    H.stub(_G,"C_Spell",{GetSpellInfo=function(i) return {name="spell",iconID=i} end})
    H.stub(_G,"C_Item",{GetItemInfo=function(i) return "item",nil,nil,nil,nil,nil,nil,nil,nil,i end})
    H.stub(_G,"C_EquipmentSet",{GetEquipmentSetID=function(name) T.eq(name,"gear"); return 16 end,
        GetEquipmentSetInfo=function(i) return "gear",i end})
    H.stub(_G,"C_TransmogOutfitInfo",{GetOutfitInfo=function(i) return {name="look",icon=i} end})
    H.stub(_G,"GetMacroInfo",function(i) return "macro",i end)
    local moves=m.EDIT_FRAME_MOVE_DISPLAY_UPDATE_FUNC
    moves.spell(m,{"spell",1,2,14})
    T.same(shown,{"spell",14,14})
    moves.item(m,{"item",15})
    T.same(shown,{"item",15,15})
    moves.equipmentset(m,{"equipmentset","gear"})
    T.same(shown,{"gear",16,16})
    moves.outfit(m,{"outfit",17})
    T.same(shown,{"look",17,17})
    moves.macro(m,{"macro",18})
    T.same(shown,{"macro",18})
    function m:DisplaySpellBookItem(i,b) shown={i,b} end
    moves.flyout(m,{"flyout",1,2,19})
    T.same(shown,{19,Enum.SpellBookSpellBank.Player})
    moves.petaction(m,{"petaction",1,20})
    T.same(shown,{20,Enum.SpellBookSpellBank.Pet})
    local right={}
    for i=1,4 do
        local b=CreateFrame("Button")
        b.icon,b.SpecialActionIcon,b.PermaboundOverlay=b:CreateTexture(),b:CreateTexture(),b:CreateTexture()
        b.PermaboundOverlay:Hide()
        right["ActionButton"..i]=b
    end
    m:SetupNonBindableActionArt({topBar={Right=right}})
    T.eq(right.ActionButton1.icon:GetAlpha(),0)
    T.eq(right.ActionButton3.SpecialActionIcon:GetAtlas(),"128-redbutton-exit")
    T.eq(right.ActionButton4.PermaboundOverlay:IsShown(),true)
    local main=CreateFrame("Frame")
    local function page(index)
        return {index=index,PageTracker=CreateFrame("Frame"),TopCenteredAnchor=CreateFrame("Frame"),
            GetCurrentPage=function(p) return p.index end,SetCurrentPage=function(p,i) p.index=i end,
            ActionBarModKeyDownStateCheck=function(p) p.checked=true end,
            StartListeningForModifierUpdates=function(p) p.listening=true end,
            StopListeningForModifierUpdates=function(p) p.listening=false end,
            ClickChangePageButton=function(p,b,down) T.eq(down,true); p.index=p.index+(b=="LeftButton" and 1 or -1) end}
    end
    main.PageUnit,m.PageUnit=page(3),page(1)
    H.stub(_G,"GamepadMainActionBarFrame",main)
    H.stub(_G,"GamepadMode",{ActivateBindingGroup=function(g) g.enabled=true end,DeactivateBindingGroup=function(g) g.enabled=false end})
    H.stub(_G,"GamepadPersistentInputLegend",{RefreshVisibility=function(s) s.refreshes=(s.refreshes or 0)+1 end})
    m.inputBindingGroups={inputBlockers={}}
    m.bindingModeFooter={HideAndDeactivateBindings=function(f) f.off=true end}
    m.editModeFooter=CreateFromMixins(m.bindingModeFooter)
    m.activeMode="INACTIVE"
    m:OnShow()
    T.eq(m.PageUnit.index,3)
    T.eq(m.PageUnit.listening,true)
    T.eq(main:IsShown(),false)
    m:PreviousActionBarPage()
    T.eq(m.PageUnit.index,2)
    m:NextActionBarPage()
    m:NextActionBarPage()
    m:OnHide()
    T.eq(main.PageUnit.index,4)
    T.eq(main.PageUnit.checked,true)
    T.eq(m.PageUnit.listening,false)
    T.eq(m.bindingModeFooter.off,true)
    T.eq(m.inputBindingGroups.inputBlockers.enabled,false)
    T.eq(GamepadPersistentInputLegend.refreshes,2)
end)

for _,client in ipairs({"era","forever"}) do
    local era=client=="era"
    local function setup(method)
        trackingClient(client)
        local fn=MapCanvasMixin[method]
        for i=1,debug.getinfo(fn,"u").nups do
            local key,inner=debug.getupvalue(fn,i)
            if key=="inner" then return getfenv(inner) end
        end
        return _G
    end
    test("canvas detail: "..client.." art refresh, loading and navigation",function()
        local env=setup("SetMapID")
        local map=Mixin(CreateFrame("Frame"),MapCanvasMixin)
        local layer=Mixin(CreateFrame("Frame"),MapCanvasDetailLayerMixin)
        local art,tiles=18,{}
        H.stub(env,"C_Map",{
            GetMapArtID=function() return art end,
            GetMapArtLayers=function() return {{layerWidth=20,layerHeight=20,tileHeight=10,tileWidth=10}} end,
            GetMapArtLayerTextures=function() return {21,22,23,24} end,
            GetMapInfo=function() return {parentMapID=1} end,
            GetMapInfoAtPosition=function(id,x,y,ignore)
                T.eq(id,1); T.eq(x,.5); T.eq(y,.2)
                if era then T.eq(ignore,nil) else T.eq(ignore,true) end
                return {mapID=2}
            end,
        })
        map.ScrollContainer={SetMapID=function(s,id) s.id=id end}
        function map:OnMapChanged() self.changed=(self.changed or 0)+1 end
        function map:GetNormalizedCursorPosition() return .5,.2 end
        map.GetNormalizedGamepadCursorPosition=map.GetNormalizedCursorPosition
        function map:RefreshDetailLayers() layer:SetMapAndLayer(self.mapID,1,self) end
        function map:AddMaskableTexture(tile) table.insert(tiles,tile) end
        layer:OnLoad()
        layer:SetGlobalAlpha(.5)
        layer:SetLayerAlpha(.4)
        T.eq(layer:GetAlpha(),.2)
        map:SetMapID(1)
        T.eq(layer:GetLayerIndex(),1)
        T.eq(layer:GetAlpha(),0)
        T.eq(layer.detailTilePool:GetNumActive(),4)
        if not era then T.eq(tiles[2]:GetTexture(),23); T.eq(tiles[3]:GetTexture(),22) end
        layer:OnUpdate()
        T.eq(layer:IsFullyLoaded(),true)
        T.eq(layer:GetAlpha(),.2)
        map:SetMapID(1)
        T.eq(map.changed,1)
        art=19
        map:SetMapID(1)
        T.eq(layer.mapArtID,19)
        T.eq(map.changed,2)
        local result=map:NavigateToCursor(true)
        if era then T.eq(result,nil) else T.eq(result,true) end
        T.eq(map.ScrollContainer.id,2)
        map:NavigateToParentMap()
        T.eq(map.mapID,1)
        if not era then T.eq(map:NavigateToGamepadCursor(true),true) end
    end)
    test("canvas detail: "..client.." pins, lifecycle and overlap",function()
        local env=setup("OnUpdate")
        local map=Mixin(CreateFrame("Frame"),MapCanvasMixin)
        local pin=CreateFrame("Button")
        local source={GetPosition=function() return .25,0 end,IgnoresNudging=function() return false end,
            GetNudgeSourceRadius=function() return .5 end,GetNudgeSourceZoomedOutMagnitude=function() return 4 end,
            GetNudgeSourceZoomedInMagnitude=function() return 8 end}
        local provider={OnShow=function(s) s.visible=true end,OnHide=function(s) s.visible=false end}
        map.dataProviders={[provider]=true}
        map.ScrollContainer={Child=CreateFrame("Frame"),MarkCanvasDirty=function(s) s.dirty=true end,
            GetGamepadCursorPosition=function() return 10,10 end,CheckForEdgePan=function(s) s.pan=true end}
        map.ScrollContainer.Child:SetSize(100,100)
        map.currentPoIPins,map.pinSuppressors={},{}
        map.pinPools={test={Acquire=function() return pin,true end,EnumerateActive=function() return pairs({[pin]=true}) end}}
        function pin:SetOwningMap(m) self.owningMap=m end
        function pin:GetMap() return self.owningMap end
        function pin:IsMouseMotionEnabled() return false end
        function pin:IsMouseClickEnabled() return true end
        function pin:OnLoad() self.loaded=true end
        function pin:OnAcquired(id) self.id=id end
        function pin:OnMouseUp(button) self.up=button end
        function pin:OnClick(button) self.click=button end
        function pin:CheckMouseButtonPassthrough(button) self.pass=button end
        function pin:IsPinSuppressor() return true end
        function pin:GetPosition() return .5,0 end
        function pin:IgnoresNudging() return false end
        function pin:GetNudgeTargetFactor() return 1 end
        function pin:SetNudgeVector(...) self.vector={...} end
        function pin:SetNudgeFactor(f) self.factor=f end
        function map:RefreshAll(show) self.refresh=show end
        function map:RunDataProviderOnUpdate() self.updated=true end
        function map:ProcessCursorHandlers() self.cursor=true end
        if not era then
            H.stub(env,"InputUtil",{IsGamepadUIEnabled=function() return false end})
            H.stub(env,"ClearCachedActivitiesForPlayer",function() map.cleared=true end)
        end
        map:OnShow()
        T.eq(provider.visible,true)
        T.eq(map.refresh,true)
        T.eq(map:AcquirePin("test",123),pin)
        T.eq(pin.loaded,true)
        T.eq(pin.id,123)
        T.eq(pin.owningMap,map)
        pin:GetScript("OnMouseUp")(pin,"RightButton",true)
        T.eq(pin.up,"RightButton")
        T.eq(pin.click,"RightButton")
        function map:EnumerateAllPins() return pairs({[source]=true}) end
        function map:EnumeratePinsToNudge() return pairs({[pin]=true}) end
        function map:ExecuteOnAllPins(fn,...) fn(source,...) end
        function source:IsSuppressed() return false end
        function source:SetSuppressed(p) self.by=p end
        function pin:ResetSuppression() self.reset=true end
        function pin:ShouldSuppressPin(target) return target==source end
        function pin:TrackSuppressedPin(target) self.tracked=target end
        function pin:FinalizeSuppression() self.done=true end
        map.pinsToNudge={pin}
        map:OnUpdate()
        T.same(pin.vector,{4,8,1,0})
        T.eq(pin.factor,.5)
        T.eq(map:IsPinNudgingDirty(),false)
        map.activeAreaTriggers={test={[{GetLeft=function() return .1 end,GetRight=function() return .3 end,
            GetTop=function() return .2 end,GetBottom=function() return .4 end}]=true}}
        map:RefreshDebugAreaTriggers()
        T.eq(map.debugAreaTriggerPool:GetNumActive(),1)
        T.eq(map.debugAreaTriggerColors.test[4],.45)
        if not era then
            T.eq(pin.pass,"RightButton")
            T.eq(map.updated and map.cursor and map.cleared,true)
            T.eq(pin.reset and pin.done,true)
            T.eq(pin.tracked,source)
            T.eq(source.by,pin)
            T.eq(map:IsPinSuppressionDirty(),false)
            function pin:StartGlow(n) self.glow=n end
            function pin:StopGlow() self.glow=false end
            map:SetAllPinsByTemplateGlowing("test",true,3)
            T.eq(pin.glow,3)
            map:SetAllPinsByTemplateGlowing("test",false)
            T.eq(pin.glow,false)
            function map:ExecuteOnAllPins(fn) fn(pin) end
            function pin:GetCenter() return self.x,10 end
            function pin:SetHighlightLocked(b) self.locked=b end
            function pin:OnMouseEnter() self.entered=true end
            function pin:OnMouseLeave() self.entered=false end
            pin.x=22
            T.eq(map:IsCanvasGamepadFocus(),false)
            map:UpdateGamepadCursor()
            T.eq(map:GetHoveredPin(),pin)
            T.eq(pin.locked and pin.entered,true)
            T.eq(map:ClickHoveredPins(),true)
            T.eq(pin.click,"LeftButton")
            pin.x=23
            map:UpdateGamepadCursor()
            T.eq(pin.entered,false)
            T.eq(map:ClickHoveredPins(),false)
            T.eq(map.ScrollContainer.pan,true)
            map:UnregisterPin(pin)
            T.eq(#map.pinSuppressors,0)
            T.eq(map:IsPinSuppressionDirty(),true)
            map:CallMethodOnDataProviders("OnHide")
            T.eq(provider.visible,false)
            provider.visible=true
        end
        map:OnHide()
        T.eq(provider.visible,false)
    end)
end

for _,client in ipairs({"era","forever"}) do
    local label="popup difficulty: "..client.." "
    local era=client=="era"
    test(label.."dungeon support, selection and story locks",function()
        trackingClient(client)
        local selected=2
        H.stub(_G,"GetDifficultyInfo",function(id) if id~=2 then return "supported",id end end)
        H.stub(_G,"GetDungeonDifficultyID",function() return selected end)
        H.stub(_G,"SetDungeonDifficultyID",function(id) selected=id end)
        local menu=UnitPopupDungeonDifficultyButtonMixin
        local entries=menu:GetEntries()
        T.eq(#entries,era and 2 or 3)
        local last=entries[#entries]
        T.eq(last:GetDifficultyID(),UnitPopupDungeonDifficulty3ButtonMixin:GetDifficultyID())
        T.eq(last:GetDifficultyID(),era and 8 or 23)
        T.ok(UnitPopupDungeonDifficulty2ButtonMixin:IsChecked())
        T.eq(last:IsChecked(),false)
        T.ok(last:IsEnabled())
        T.eq(last:OnClick(),MenuResponse.Close)
        T.eq(selected,last:GetDifficultyID())
        H.stub(_G,"GetInstanceInfo",function() return "","raid",220 end)
        H.stub(_G,"IsInInstance",function() return true,"raid" end)
        H.stub(_G,"DIFFICULTY_LOCKED_REASON_STORY_RAID","locked")
        for _,m in ipairs({menu,UnitPopupRaidDifficultyButtonMixin}) do
            T.eq(m:IsEnabled(),false)
            T.eq(m:GetTooltipText(),RED_FONT_COLOR:WrapTextInColorCode("locked"))
        end
        T.ok(last:isDisabled())
        T.eq(last:IsEnabled(),false)
    end)
    test(label.."raid comparisons use configured base IDs",function()
        local st=uisClient(client,H.uiSourceDir(client),{start=1})
        st.onUIFailure=function(path) error(path) end
        st.character.set({journal={tiers={},baseDifficulties={[17]=14}}})
        T.eq(GetBaseDifficultyID(17),14)
        T.eq(GetBaseDifficultyID(15),15)
        H.stub(_G,"GetRaidDifficultyID",function() return 17 end)
        T.ok(DifficultyUtil.DoesCurrentRaidDifficultyMatch(14))
        T.eq(DifficultyUtil.DoesCurrentRaidDifficultyMatch(15),false)
    end)
    test(label.."raid toggles, dynamic checks and legacy size",function()
        -- Spy on the late source environment too. Vanilla lacks the expansion
        -- level used inside SetRaidDifficulties, beyond the menu dispatch.
        local dir,source=H.uiSourceDir(client)
        local st=uisClient(client,dir,{start=1},dir and function(_,env) source=env end)
        st.onUIFailure=function(path) error(path) end
        local dynamic,inside=false,false
        H.stub(_G,"GetRaidDifficultyID",function() return 15 end)
        H.stub(_G,"GetLegacyRaidDifficultyID",function() return 5 end)
        H.stub(_G,"IsLegacyDifficulty",function(v) return v>=3 and v<=6 end)
        H.stub(_G,"GetInstanceInfo",function() return "","raid",6,nil,nil,nil,dynamic end)
        H.stub(_G,"IsInInstance",function() return inside,"raid" end)
        H.stub(_G,"CanChangePlayerDifficulty",function() return true end)
        H.stub(_G,"GetDifficultyInfo",function() return "",nil,nil,nil,nil,nil,5 end)
        local normal,heroic=UnitPopupRaidDifficulty1ButtonMixin,UnitPopupRaidDifficulty2ButtonMixin
        local small,large=UnitPopupLegacyRaidDifficulty1ButtonMixin,UnitPopupLegacyRaidDifficulty2ButtonMixin
        T.eq(heroic:IsChecked(),not era)
        T.ok(small:IsChecked())
        T.eq(large:IsChecked(),false)
        T.ok(heroic:IsEnabled())
        T.ok(large:IsEnabled())
        dynamic,inside=true,true
        T.eq(normal:IsChecked(),era)
        T.ok(heroic:IsChecked())
        T.ok(large:IsChecked())
        T.eq(small:IsChecked(),false)
        T.eq(heroic:IsEnabled(),era)
        T.eq(heroic:isDisabled(),not era)
        T.eq(normal:IsEnabled(),false)
        T.ok(large:IsDisabled())
        local primary,selected
        H.stub(_G,"SetRaidDifficulties",function(p,v) primary,selected=p,v end)
        if source then H.stub(source,"SetRaidDifficulties",SetRaidDifficulties) end
        T.eq(UnitPopupRaidDifficulty3ButtonMixin:OnClick(),MenuResponse.Close)
        T.ok(primary)
        T.eq(selected,16)
        large:OnClick()
        T.eq(primary,false)
        T.eq(selected,4)
    end)
    test(label.."instance vote, leave and reset dispatch",function()
        trackingClient(client)
        local action,left
        H.stub(_G,"StaticPopup_Show",function(which) action=which end)
        H.stub(_G,"IsInGroup",function() return true end)
        H.stub(_G,"IsPartyLFG",function() return false end)
        H.stub(_G,"VOTE_TO_ABANDON_ON_COOLDOWN","wait %s")
        H.stub(_G,"ERR_VOTE_TO_ABANDON_ENCOUNTER","busy")
        H.stub(_G,"C_InstanceEncounter",{IsEncounterInProgress=function() return true end})
        H.stub(_G,"C_PartyInfo",{
            IsPartyWalkIn=function() action="leave" return false end,
            ChallengeModeRestrictionsActive=function() return true end,
            CanStartInstanceAbandonVote=function() return false end,
            StartInstanceAbandonVote=function() action="vote" end,
            GetInstanceAbandonVoteCooldownTime=function() return 30,left end,
        })
        local vote=UnitPopupPartyInstanceAbandonButtonMixin
        T.ok(vote:CanShow())
        T.eq(vote:IsEnabled(),false)
        T.eq(vote:GetTooltipText(),"busy")
        left=10
        T.ok(vote:GetTooltipText():find("wait 10",1,true))
        vote:OnClick()
        T.eq(action,"vote")
        UnitPopupPartyInstanceLeaveButtonMixin:OnClick()
        T.eq(action,"leave")
        UnitPopupResetInstancesButtonMixin:OnClick()
        T.eq(action,"CONFIRM_RESET_INSTANCES")
        if not era then T.ok(UnitPopupInstanceSubsectionTitle:ShouldQueueDivider()) end
    end)
end

for _,client in ipairs({"era","forever"}) do
    test("channel actions: "..client.." roster, notices and local IDs",function()
        local st=uisClient(client,H.uiSourceDir(client),{start=1})
        st.onUIFailure=function(path) error(path) end
        st.character.set({channels={{name="General"},{name="Guildies",owner=true,count=3,
            roster={{name=UnitName("player"),owner=true},{name="One"},{name="Two"}}},
            display={{name="Header",header=true},"Guildies","General"}}})
        local row=st.character.state().channels[2]
        SetSelectedDisplayChannel(2)
        local events={}
        H.stub(st,"fireEvent",function(event,...) events[event]={...} end)
        SlashCmdList.CHAT_MODERATOR("guildies One")
        T.eq(select(3,C_ChatInfo.GetChannelRosterInfo(2,2)),true)
        T.eq(events.CHAT_MSG_CHANNEL_NOTICE_USER[1],"SET_MODERATOR")
        T.eq(events.CHAT_MSG_CHANNEL_NOTICE_USER[9],"Guildies")
        SlashCmdList.CHAT_UNMODERATOR("2 one")
        T.eq(select(3,C_ChatInfo.GetChannelRosterInfo(2,2)),false)
        ChannelBan("Guildies","Two")
        T.eq(events.CHAT_MSG_CHANNEL_NOTICE_USER[5],UnitName("player"))
        T.eq(GetNumChannelMembers("Guildies"),2)
        T.eq(select(5,GetChannelDisplayInfo(2)),2)
        T.ok(row.banned.two)
        ChannelInvite("2","Two")
        T.eq(row.invited,nil)
        ChannelUnban("Guildies","two")
        ChannelInvite("2","Two")
        T.eq(row.invited.two,"Two")
        ChannelKick("2","One")
        T.eq(GetNumChannelMembers("Guildies"),1)
        SetChannelPassword("2","secret")
        T.eq(row.password,"secret")
        ChannelToggleAnnouncements("2")
        T.eq(row.announcements,true)
        T.eq(events.CHAT_MSG_CHANNEL_NOTICE_USER[1],"ANNOUNCEMENTS_ON")
        ChannelToggleAnnouncements("2")
        T.eq(row.announcements,false)
        if client=="era" then T.ok(IsChannelOwner("Guildies"));T.ok(IsChannelModerator("2")) end
        DisplayChannelOwner("2")
        T.eq(events.CHAT_MSG_CHANNEL_NOTICE_USER[2],UnitName("player"))
        ListChannels()
        T.eq(events.CHAT_MSG_CHANNEL_LIST[1],"1. General, 2. Guildies")
        AddChatWindowChannel(1,"Guildies")
        C_ChatInfo.SwapChatChannelsByChannelIndex(1,2)
        LeaveChannelByLocalID(2)
        T.eq(GetChannelName("Guildies"),1)
        LeaveChannelByLocalID(1)
        T.eq(GetChatWindowChannels(1),nil)
        T.eq(GetSelectedDisplayChannel(),0)
    end)
    test("channel actions: "..client.." transfer, raid and colors",function()
        local st=uisClient(client,H.uiSourceDir(client),{start=1})
        st.character.set({channels={{name="Room",owner=true,roster={{name=UnitName("player"),owner=true},{name="Next"}}}},
            group={type="raid",category=1,members={}}})
        SetSelectedDisplayChannel(1)
        SetChannelOwner("room","next")
        T.eq(IsDisplayChannelOwner(),false)
        T.eq(select(2,C_ChatInfo.GetChannelRosterInfo(1,1)),false)
        T.eq(select(2,C_ChatInfo.GetChannelRosterInfo(1,2)),true)
        ChannelKick("Room","Next")
        T.eq(GetNumChannelMembers("Room"),2)
        T.ok(IsChatChannelRaid(Enum.ChatChannelType.PrivateParty))
        T.eq(IsChatChannelRaid(Enum.ChatChannelType.Custom),false)
        T.eq(GetChatTypeIndex("SAY"),ChatTypeInfo.SAY.id)
        local red=ChatTypeInfo.SAY.r
        ChangeChatColor("SAY",.25,.5,.75)
        ResetChatColors()
        T.eq(ChatTypeInfo.SAY.r,red)
        SetChatWindowName(3,"Other")
        SetChatWindowShown(3,true)
        AddChatWindowMessages(3,"GUILD")
        RedockChatWindows()
        T.eq(select(9,GetChatWindowInfo(3)),3)
        T.eq(GetChatWindowMessages(3),"GUILD")
        ResetChatWindows(16)
        T.eq(GetChatWindowMessages(3),nil)
        T.eq(GetChatWindowInfo(3),"")
        T.eq(select(2,GetChatWindowInfo(1)),16)
    end)
end

for _,client in ipairs({"era","forever"}) do
    if H.uiSourceDir(client) then
        test("edit systems ui: "..client.." menu and bag settings",function()
            uisClient(client,H.uiSourceDir(client),{start=1})
            local function system(mixin)
                local frame=CreateFromMixins(mixin)
                function frame:GetSettingValue(key) return self.values[key] end
                function frame:DoesSettingValueEqual(key,val) return self.values[key]==val end
                function frame:IsSettingDirty(key) return key~=self.cleared end
                function frame:HasSetting(key) return self.values[key]~=nil end
                function frame:ClearDirtySetting(key) self.cleared=key end
                function frame:Layout() self.layouts=(self.layouts or 0)+1 end
                return frame
            end
            local menu=system(EditModeMicroMenuSystemMixin)
            local m=Enum.EditModeMicroMenuSetting
            H.stub(_G,"MicroMenu",{SetNormalScale=function(self,x) self.scale=x end})
            menu.values={[m.Order]=Enum.MicroMenuOrder.Default,[m.Size]=75}
            menu:UpdateSystemSetting(m.Order,true)
            T.eq(MicroMenu.layoutFramesGoingRight,true)
            T.eq(MicroMenu.layoutFramesGoingUp,false)
            menu:UpdateSystemSetting(m.Size,true)
            T.eq(MicroMenu.scale,.75)
            T.eq(menu.cleared,m.Size)
            local bags=system(EditModeBagsSystemMixin)
            local b=Enum.EditModeBagsSetting
            bags.values={[b.Orientation]=Enum.BagsOrientation.Vertical,[b.BagSlotPadding]=9}
            bags:UpdateSystemSetting(b.Orientation,true)
            T.eq(bags.isHorizontal,false)
            bags:UpdateSystemSetting(b.BagSlotPadding,true)
            T.eq(bags.bagPadding,9)
            T.eq(bags.layouts,nil)
            H.stub(_G,"HUD_EDIT_MODE_SETTING_BAGS_DIRECTION_UP","Up")
            local display={setting=b.Direction,options={{text="Left"},{text="Right"}}}
            T.eq(bags:UpdateDisplayInfoOptions(display).options[1].text,"Up")
            T.eq(display.options[1].text,"Left")
        end)
        test("edit systems ui: "..client.." boss visibility and timer size",function()
            uisClient(client,H.uiSourceDir(client),{start=1})
            local boss=CreateFromMixins(EditModeBossUnitFrameSystemMixin)
            boss.BossTargetFrames={{ShouldShow=function() return false end},{ShouldShow=function() return true end}}
            T.eq(boss:ShouldAnyBossFrameShow(),true)
            boss.BossTargetFrames[2]=nil
            T.eq(boss:ShouldAnyBossFrameShow(),false)
            local timer=Mixin(CreateFrame("Frame"),EditModeTimerBarsSystemMixin)
            function timer:GetSettingValue() return 80 end
            timer:UpdateSystemSettingSize()
            T.eq(timer:GetScale(),.8)
            if client=="forever" then
                Mixin(timer,EditModeSwingTimerSystemMixin)
                timer:UpdateSystemSettingWidth()
                T.eq(timer:GetWidth(),80)
            end
        end)
        test("edit systems ui: "..client.." encounter view options",function()
            uisClient(client,H.uiSourceDir(client),{start=1})
            local events=CreateFromMixins(EditModeEncounterEventsSystemMixin)
            local k=Enum.EditModeEncounterEventsSetting
            events.systemIndex=Enum.EditModeEncounterEventsSystemIndices.Timeline
            function events:HasSetting() return true end
            function events:DoesSettingValueEqual(key,value)
                return key==k.ViewType and value==Enum.EncounterEventsViewType.Timeline
            end
            T.eq(events:ShouldShowSetting(k.Padding),false)
            T.eq(events:ShouldShowSetting(k.ShowSpellName),false)
            T.eq(events:ShouldShowSetting(k.IconDirection),true)
        end)
        test("edit systems ui: "..client.." grid spacing and cleanup",function()
            local st=uisClient(client,H.uiSourceDir(client),{start=1})
            local lines,center
            H.stub(_G,"EditModeMagnetismManager",{RegisterGrid=function(_,x,y) center={x,y} end,UnregisterGrid=function() center=nil end})
            local grid=Mixin(CreateFrame("Frame"),EditModeGridMixin)
            grid:SetSize(80,40)
            grid:SetPoint("CENTER")
            grid.linePool={ReleaseAll=function() lines={} end,Acquire=function()
                return {SetupLine=function(_,... ) lines[#lines+1]={...} end,Show=function() end}
            end}
            grid:SetGridSpacing(20)
            T.eq(#lines,8)
            T.same(lines[1],{true,true,0,0})
            T.same(lines[6],{false,true,-40,0})
            T.same(lines[8],{false,false,0,-20})
            T.eq(st.installedFrom["EditModeGridMixin.UpdateGrid"],"blizzard-ui")
            grid:OnHide()
            T.eq(center,nil)
            T.eq(#lines,0)
        end)
        test("edit systems ui: "..client.." manager updates and right bar placement",function()
            local st=uisClient(client,H.uiSourceDir(client),{start=1})
            local manager=CreateFromMixins(EditModeManagerFrameMixin)
            local calls={}
            function manager:UpdateLayoutInfo(info,reconcile) self.layoutInfo=info;calls[1]=reconcile end
            function manager:UpdateTopFramePositions() calls[#calls+1]="top" end
            function manager:InitializeAccountSettings() calls[#calls+1]="account" end
            manager:OnEvent("EDIT_MODE_LAYOUTS_UPDATED",{},true)
            T.same(calls,{true,"top","account"})
            for _,name in ipairs({"MultiBarRight","MultiBarLeft"}) do
                local bar=CreateFrame("Frame")
                bar:SetSize(20,100)
                function bar:IsInDefaultPosition() return true end
                H.stub(_G,name,bar)
            end
            function manager:GetRightActionBarTopLimit() return 75 end
            function manager:GetRightActionBarBottomLimit() return 25 end
            H.stub(_G,client=="era" and "UIParent_ManageFramePositions" or "ManageFramePositions",function() calls[4]=true end)
            manager:UpdateRightActionBarPositions()
            T.eq(MultiBarRight:GetScale(),.5)
            T.eq(select(4,MultiBarLeft:GetPoint()),client=="era" and -29 or -30)
            T.eq(st.installedFrom["EditModeManagerFrameMixin.UpdateRightActionBarPositions"],"blizzard-ui")
        end)
    end
end

if H.uiSourceDir("forever") then
    test("returning watchers source: Forever registration runs with the vendor unavailable",function()
        local st=uisClient("forever",H.uiSourceDir("forever"))
        T.eq(st.installedFrom.AddPerksProgramTutorials,"blizzard-ui")
        st.onUIFailure=function(path) error(path) end
        T.eq(C_PlayerInfo.IsTradingPostAvailable(),false)
        T.eq(next(TutorialManager.Watchers),nil)
        local flags={
            FreezeItemWatcher=LE_FRAME_TUTORIAL_PERKS_PROGRAM_FREEZE_ITEM,
            OverwriteFrozenItemWatcher=LE_FRAME_TUTORIAL_PERKS_PROGRAM_OVERWRITE_FROZEN_ITEM,
            ProductSelectedWatcher=LE_FRAME_TUTORIAL_PERKS_PROGRAM_HIDE_ARMOR,
            ProductPurchased=LE_FRAME_TUTORIAL_PERKS_PROGRAM_NEW_COLLECTION_ITEM,
            ActivitiesPromptWatcher=Enum.FrameTutorialAccount.PerksProgramActivitiesOpen,
            ActivitiesOpenWatcher=Enum.FrameTutorialAccount.PerksProgramActivitiesIntro,
        }
        local function closed(value)
            for name,flag in pairs(flags) do
                SetCVarBitfield(name:match("^Activities") and "closedInfoFramesAccountWide" or "closedInfoFrames",flag,value)
            end
        end
        closed(true)
        AddPerksProgramTutorials()
        T.eq(next(TutorialManager.Watchers),nil)
        SetCVarBitfield("closedInfoFramesAccountWide",flags.ActivitiesOpenWatcher,false)
        AddPerksProgramTutorials()
        local open="PerksProgramActivitiesOpenWatcher"
        T.ok(TutorialManager:GetWatcher(open))
        T.eq(TutorialManager:GetWatcher("PerksProgramActivitiesPromptWatcher"),nil)
        T.eq(TutorialManager:GetWatcher("PerksProgramFreezeItemWatcher"),nil)
        local reads=0
        H.stub(_G,"EncounterJournal",{MonthlyActivitiesTab={GetID=function() reads=reads+1; return 3 end}})
        EventRegistry:TriggerEvent("EncounterJournal.TabSet",EncounterJournal,1)
        T.eq(reads,1)
        TutorialManager:StopWatcher(open)
        EventRegistry:TriggerEvent("EncounterJournal.TabSet",EncounterJournal,1)
        T.eq(reads,1)
        closed(false)
        AddPerksProgramTutorials()
        local count=0
        for name,w in pairs(TutorialManager.Watchers) do
            T.ok(instanceOf(Class_TutorialBase,w))
            T.eq(w.class,_G["Class_"..name])
            T.eq(tostring(w),"instance of class "..name)
            T.raises(function() return w+w end,"implement metamethod")
            T.ok(flags[name:gsub("^PerksProgram","")],name)
            count=count+1
        end
        T.eq(count,6)
        T.eq(C_PlayerInfo.IsTradingPostAvailable(),false)
    end)

    test("returning watchers source: installed list and registration respect the closed tutorial flag",function()
        local st=uisClient("forever",H.uiSourceDir("forever"))
        local counts={}
        for _,path in ipairs(st.installed) do counts[path]=(counts[path] or 0)+1 end
        T.eq(counts.AddDragonridingTutorials,1)
        T.eq(counts["Class_DragonRidingWatcher.__instanceDict.OnInitialize"],1)
        T.eq(next(TutorialManager.Watchers),nil)
        local closed,watcher=true
        H.stub(_G,"GetCVarBitfield",function(key,flag)
            T.eq(key,"closedInfoFrames")
            T.eq(flag,LE_FRAME_TUTORIAL_DRAGON_RIDING_ACTIONBAR)
            return closed
        end)
        H.stub(TutorialManager,"AddWatcher",function(_,value,start)
            T.eq(start,true)
            watcher=value
        end)
        AddDragonridingTutorials()
        T.eq(watcher,nil)
        closed=false
        AddDragonridingTutorials()
        T.ok(instanceOf(Class_TutorialBase,watcher))
        T.eq(watcher.class,Class_DragonRidingWatcher)
    end)

    test("returning watchers source: Forever quest and flight events select the matching tutorial",function()
        local st=uisClient("forever",H.uiSourceDir("forever"))
        T.eq(st.installedFrom["Class_Interrupt_RPE_Watcher.__instanceDict.OnQuestListChanged"],"blizzard-ui")
        T.eq(st.installedFrom["Class_AssistedHighlight_RPE_Watcher.__instanceDict.StartWatching"],"blizzard-ui")
        T.eq(st.installedFrom["Class_Dragonriding_RPE_Watcher.__instanceDict.OnUnitSpellcastSucceeded"],"blizzard-ui")
        local interrupt=Class_Interrupt_RPE_Watcher:new()
        function interrupt:EvaluateTutorial() self.evaluated=true end
        interrupt:OnQuestListChanged(90883)
        T.eq(interrupt.evaluated,nil)
        interrupt:OnQuestListChanged(92028)
        T.eq(interrupt.evaluated,true)
        Class_AssistedHighlight_RPE_Watcher:new():StartWatching()
        T.eq(StaticPopupDialogs.RPE_ASSISTED_HIGHLIGHT_CHOICE.whileDead,1)
        local flight=Class_Dragonriding_RPE_Watcher:new()
        function flight:EvaluateStep() self.evaluated=self.step end
        flight.step=5 -- FlyHigher
        flight:OnUnitSpellcastSucceeded("player",nil,372608)
        T.eq(flight.step,5)
        flight:OnUnitSpellcastSucceeded("player",nil,372610)
        T.eq(flight.evaluated,6)
        flight:OnUnitSpellcastSucceeded("player",nil,372608)
        T.eq(flight.evaluated,7)
    end)

    test("returning watchers source: Forever dragonriding creates an action bar help tip",function()
        local st=uisClient("forever",H.uiSourceDir("forever"))
        T.eq(st.installedFrom["Class_DragonRidingWatcher.__instanceDict.OnInitialize"],"blizzard-ui")
        local watcher=Class_DragonRidingWatcher:new()
        T.eq(watcher.helpTipInfo.cvarBitfield,"closedInfoFrames")
        T.eq(watcher.helpTipInfo.acknowledgeOnHide,false)
        T.eq(type(watcher.helpTipInfo.onAcknowledgeCallback),"function")
    end)

    test("companion and toast source: Forever companion configuration refreshes level and description",function()
        local st=uisClient("forever",H.uiSourceDir("forever"))
        for _,path in ipairs({"DelvesCompanionConfigurationFrameMixin.OnLoad","CompanionLevelFrameMixin.Refresh",
            "CompanionInfoFrameMixin.Refresh","CompanionPortraitFrameMixin.OnLeave","CompanionExperienceRingFrameMixin.Refresh",
            "CompanionConfigShowAbilitiesButtonMixin.OnClick"}) do
            T.eq(st.installedFrom[path],"blizzard-ui",path)
        end
        local panel=DelvesCompanionConfigurationFrame
        panel.companionLevel=7
        panel.companionInfo={name="Scout",description="Guide"}
        local level=Mixin(CreateFrame("Frame"),CompanionLevelFrameMixin)
        level.CompanionLevel=level:CreateFontString(nil, nil, "GameFontNormal")
        level:Refresh()
        T.eq(tostring(level.CompanionLevel:GetText()),"7")
        local info=Mixin(CreateFrame("Frame"),CompanionInfoFrameMixin)
        info.CompanionName=info:CreateFontString(nil, nil, "GameFontNormal")
        info.CompanionDescription=info:CreateFontString(nil, nil, "GameFontNormal")
        info:Refresh()
        T.eq(info.CompanionName:GetText(),"Scout")
        T.eq(info.CompanionDescription:GetText(),"Guide")
    end)

    test("companion and toast source: Forever covenant toast listens for a choice and stops on completion",function()
        local st=uisClient("forever",H.uiSourceDir("forever"))
        T.eq(st.installedFrom["CovenantChoiceToastMixin.OnEvent"],"blizzard-ui")
        local toast=Mixin(CreateFrame("Frame"),CovenantChoiceToastMixin)
        toast.ShowAnim=toast:CreateAnimationGroup()
        toast:OnLoad()
        T.ok(toast:IsEventRegistered("COVENANT_CHOSEN"))
        local chosen
        toast.PlayCovenantChoiceToast=function(_,id) chosen=id end
        toast:OnEvent("COVENANT_CHOSEN",3)
        T.eq(chosen,3)
        T.ok(not toast:IsShown())
        toast:Show()
        toast:OnAnimFinished()
        T.ok(not toast:IsShown())
    end)

    test("companion source: abilities inherit talent names, spells and frame lookup",function()
        local st=uisClient("forever",H.uiSourceDir("forever"))
        for _,method in ipairs({"GetName","GetEntrySubTreeInfo","GetSpellID","GetTalentFrame"}) do
            T.eq(st.installedFrom["DelvesCompanionAbilityMixin."..method],"blizzard-ui",method)
        end
        local ability=CreateFromMixins(DelvesCompanionAbilityMixin)
        ability.talentFrame=CreateFromMixins(DelvesCompanionAbilityListFrameMixin)
        ability.talentFrame:SetConfigID(37)
        ability.definitionInfo={spellID=123}
        ability.entrySubTreeInfo={name="Medic"}
        T.eq(ability:GetTalentFrame():GetConfigID(),37)
        T.eq(ability:GetSpellID(),123)
        T.eq(ability:GetName(),"Medic")
        ability.definitionInfo=nil
        T.eq(ability:GetSpellID(),nil)
    end)

    test("companion source: second page starts after twelve abilities",function()
        uisClient("forever",H.uiSourceDir("forever"))
        local list=CreateFromMixins(DelvesCompanionAbilityListFrameMixin)
        list.ButtonsParent=CreateFrame("Frame")
        list.buttonHeight=40
        list.DelvesCompanionAbilityListPagingControls=CreateFromMixins(DelvesCompanionAbilityListPagingControlsMixin)
        list.DelvesCompanionAbilityListPagingControls:SetCurrentPage(2)
        list:ClearButtons()
        for i=1,14 do
            list.buttons[i]=CreateFrame("Button",nil,list.ButtonsParent)
            list.buttons[i]:Hide()
        end
        list:UpdatePaginatedButtonDisplay()
        T.eq(list.buttons[12]:IsShown(),false)
        T.eq(list.buttons[13]:IsShown(),true)
        T.eq(list.buttons[14]:IsShown(),true)
        local point,relative=list.buttons[14]:GetPoint()
        T.eq(point,"LEFT")
        T.eq(relative,list.buttons[13])
    end)

    test("flag carrier source: only battlegrounds show match frames",function()
        local st=uisClient("forever",H.uiSourceDir("forever"))
        T.eq(st.installedFrom["ArenaEnemyFramesContainerMixin.UpdateShownState"],"blizzard-ui")
        local container,match,prep=CreateFrame("Frame"),CreateFrame("Frame"),CreateFrame("Frame")
        H.stub(_G,"ArenaEnemyMatchFramesContainer",match)
        H.stub(_G,"ArenaEnemyPrepFramesContainer",prep)
        local updates=0
        match.UnitFrames={{UpdateShownState=function() updates=updates+1 end}}
        local function check(kind,shown)
            st.character.set({instance={type=kind}})
            prep:Show()
            ArenaEnemyFramesContainerMixin.UpdateShownState(container)
            T.eq(container:IsShown(),shown)
            T.eq(match:IsShown(),shown)
            T.eq(prep:IsShown(),false)
        end
        check("arena",false)
        check("pvp",true)
        check("party",false)
        T.eq(updates,3)
    end)

    test("flag carrier source: carrier and cast bar follow GUID and casting state",function()
        local st=uisClient("forever",H.uiSourceDir("forever"))
        T.eq(st.installedFrom["ArenaEnemyMatchFrameMixin.UpdateShownState"],"blizzard-ui")
        local f=Mixin(CreateFrame("Frame"),ArenaEnemyMatchFrameMixin)
        f:SetID(2)
        f.unit="arena2"
        f.CastingBar=CreateFrame("Frame",nil,f)
        local guid,updates=nil,0
        H.stub(_G,"UnitGUID",function(unit) if unit==f.unit then return guid end end)
        H.stub(_G,"ArenaEnemyMatchFrame2PetFrame",{Update=function() updates=updates+1 end})
        f:UpdateShownState()
        T.eq(f:IsShown(),false)
        T.eq(f.CastingBar:IsShown(),false)
        guid="Player-1-2"
        f:UpdateShownState()
        T.eq(f:IsShown(),true)
        T.eq(f.CastingBar:IsShown(),false)
        f.CastingBar.casting=true
        f:UpdateShownState()
        T.eq(f:IsShown(),true)
        T.eq(f.CastingBar:IsShown(),true)
        guid,f.CastingBar.casting=nil,false
        f:UpdateShownState()
        T.eq(f:IsShown(),false)
        T.eq(f.CastingBar:IsShown(),false)
        T.eq(updates,4)
    end)

    test("buff list source: Maw highlights only a matching power below its stack limit",function()
        local st=uisClient("forever",H.uiSourceDir("forever"))
        T.eq(st.installedFrom["MawBuffsListMixin.HighlightBuffAndShow"],"blizzard-ui")
        T.eq(st.installedFrom["MawBuffsListMixin.HideBuffHighlight"],"blizzard-ui")
        local list=Mixin(CreateFrame("Frame"),MawBuffsListMixin)
        list.buffPool=CreateFramePool("Button",list)
        local buff=list.buffPool:Acquire()
        buff.spellID,buff.count=71,2
        buff.HighlightBorder=buff:CreateTexture()
        buff.HighlightBorder:Hide()
        list:Hide()
        list:HighlightBuffAndShow(72,3)
        list:HighlightBuffAndShow(71,2)
        T.eq(list:IsShown(),false)
        T.eq(buff.HighlightBorder:IsShown(),false)
        list:HighlightBuffAndShow(71,3)
        T.eq(list:IsShown(),true)
        T.eq(buff.HighlightBorder:IsShown(),true)
        list:HideBuffHighlight(71)
        T.eq(buff.HighlightBorder:IsShown(),false)
    end)

    test("buff list source: tiered entrance adds padding only between rows",function()
        local st=uisClient("forever",H.uiSourceDir("forever"))
        T.eq(st.installedFrom["TieredEntranceTraitsListMixin.CalculateHeight"],"blizzard-ui")
        local list=CreateFromMixins(TieredEntranceTraitsListMixin)
        list.stride,list.paddingY,list.topPadding,list.bottomPadding=4,5,10,12
        T.eq(list:CalculateHeight(1),62)
        T.eq(list:CalculateHeight(4),62)
        T.eq(list:CalculateHeight(5),107)
    end)

    test("pet battle source: owner and aura lookup",function()
        local st=uisClient("forever",H.uiSourceDir("forever"))
        T.eq(st.installedFrom.PetBattleUtil_GetOtherPlayer,"blizzard-ui")
        T.eq(st.installedFrom.PetBattleUtil_PetHasAura,"blizzard-ui")
        local owner=Enum.BattlePetOwner
        st.capi.set({petBattle={[owner.Enemy]={{},{auras={{auraID=11},{auraID=27}}}}}})
        T.eq(PetBattleUtil_GetOtherPlayer(owner.Ally),owner.Enemy)
        T.eq(PetBattleUtil_GetOtherPlayer(owner.Enemy),owner.Ally)
        T.eq(PetBattleUtil_PetHasAura(owner.Enemy,2,27),true)
        T.eq(PetBattleUtil_PetHasAura(owner.Enemy,2,28),false)
        T.eq(PetBattleUtil_PetHasAura(owner.Enemy,1,27),false)
    end)

    test("pet battle source: health bar and borders follow pet health",function()
        local st=uisClient("forever",H.uiSourceDir("forever"))
        T.eq(st.installedFrom.PetBattleUnitFrame_UpdateHealthInstant,"blizzard-ui")
        local f=CreateFrame("Frame")
        f.petOwner,f.petIndex=Enum.BattlePetOwner.Ally,1
        f.healthBarWidth=120
        f.ActualHealthBar,f.BorderAlive,f.BorderDead=f:CreateTexture(),f:CreateTexture(),f:CreateTexture()
        local function check(health,width,alive)
            st.capi.set({petBattle={[f.petOwner]={{health=health,maxHealth=80}}}})
            PetBattleUnitFrame_UpdateHealthInstant(f)
            T.eq(f.ActualHealthBar:GetWidth(),width)
            T.eq(f.ActualHealthBar:IsShown(),alive)
            T.eq(f.BorderAlive:IsShown(),alive)
            T.eq(f.BorderDead:IsShown(),not alive)
        end
        check(60,90,true)
        check(0,0,false)
        check(80,120,true)
    end)
end

for _,client in ipairs({"era","forever"}) do
    if H.uiSourceDir(client) then
        if client=="forever" then
            test("table extensions: Forever TableUtil captures the live empty check",function()
                local st=uisClient(client,H.uiSourceDir(client))
                T.eq(st.installedFrom.TableIsEmpty,"blizzard-ui")
                T.eq(TableIsEmpty({}),true)
                T.eq(TableIsEmpty({flag=false}),false)
            end)
            test("catalog gamepad: Forever source manages shop and carousel focus",function()
                local st=uisClient(client,H.uiSourceDir(client))
                for _,name in ipairs({
                    "SetupGamepad","FocusGamepad","UnfocusGamepad","ShowProductDetails","HideProductDetails",
                    "RefreshGamepadPurchaseButton","RefreshSmartNav","FocusCarouselGamepad","UnfocusCarouselGamepad",
                }) do
                    T.eq(st.installedFrom["CatalogShop"..name],"blizzard-ui",name)
                end

                local shop=CatalogShopFrame
                local details=shop.CatalogShopDetailsFrame
                local carousel=details.CarouselContainer
                local purchase=details.ButtonContainer.PurchaseButton
                local gamepadPurchase=details.ButtonContainer.GamepadPurchaseButton
                local controls=GamepadMode.FrameControlsManager
                local activeFrame
                H.stub(controls,"GetActiveFrame",function() return activeFrame end)
                H.stub(shop,"CanRotateCurrentProduct",function() return false end)
                H.stub(carousel,"HasGamepadFocus",function(self) return self.hasTestFocus end)
                H.stub(carousel,"SelectPrevious",function() end)
                H.stub(carousel,"SelectNext",function() end)

                local footers={}
                local createFooter=GamepadSharedUtility.CreatePromptedBindingFooter
                H.stub(GamepadSharedUtility,"CreatePromptedBindingFooter",function(...)
                    local footer=createFooter(...)
                    footers[#footers+1]=footer
                    return footer
                end)
                CatalogShopRefreshGamepadPurchaseButton(shop)
                CatalogShopSetupGamepad(shop)
                CatalogShopSetupGamepad(shop)
                T.eq(#footers,3)
                local main,product,carouselFooter=unpack(footers)

                CatalogShopFocusGamepad(shop)
                T.eq(main.isShown,true)
                CatalogShopShowProductDetails(shop)
                T.eq(main.isShown,true)
                activeFrame=shop
                CatalogShopShowProductDetails(shop)
                T.eq(main.isShown,false)
                T.eq(product.isShown,true)
                CatalogShopHideProductDetails(shop)
                T.eq(main.isShown,true)
                T.eq(product.isShown,false)
                CatalogShopUnfocusGamepad(shop)
                T.eq(main.isShown,false)

                purchase:SetText("100")
                purchase:Disable()
                CatalogShopRefreshGamepadPurchaseButton(shop)
                T.eq(gamepadPurchase:GetText(),CONTEXT_ACTION_LABEL_BUY.." 100")
                T.eq(gamepadPurchase:IsEnabled(),false)
                CatalogShopFocusCarouselGamepad(carousel)
                T.eq(carouselFooter.isShown,true)
                T.eq(gamepadPurchase:IsShown(),false)
                CatalogShopUnfocusCarouselGamepad(carousel)
                T.eq(carouselFooter.isShown,false)
                T.eq(gamepadPurchase:IsShown(),true)

                local scroll=shop.ProductContainerFrame.ProductsScrollBoxContainer
                local calls={}
                H.stub(SmartNavigation,"RefreshButtonGroups",function(_,frame)
                    T.eq(frame,shop)
                    calls[#calls+1]="refresh"
                end)
                H.stub(SmartNavigation,"SelectFirstButton",function(_,force)
                    T.eq(force,true)
                    calls[#calls+1]="select"
                end)
                H.stub(SmartNavigation,"SetScrollFrameForFrame",function(_,frame,scrollBox)
                    T.eq(frame,shop)
                    T.eq(scrollBox,scroll.ScrollBox)
                    calls[#calls+1]="scroll"
                end)
                H.stub(GamepadScrollBarHint,"SetOwner",function(_,owner,anchor)
                    T.eq(owner,scroll.ScrollBar.Track.Thumb)
                    T.eq(anchor,"CENTER")
                    calls[#calls+1]="hint"
                end)
                purchase:SetText("")
                purchase:Enable()
                carousel.hasTestFocus=true
                CatalogShopRefreshSmartNav(shop)
                T.same(calls,{"refresh","select","scroll","hint"})
                T.eq(gamepadPurchase:GetText(),CONTEXT_ACTION_LABEL_BUY)
                T.eq(gamepadPurchase:IsEnabled(),true)
                T.eq(gamepadPurchase:IsShown(),false)
            end)
        end
        test("callback delivery: "..client.." stock Event handles release their registrations",function()
            local result=W.withState(9,function(ctx,st)
                assert(st.installedFrom["Event.RegisterCallback"]=="blizzard-ui")
                local calls={}
                local bag=Event.RegisterCallback("BAG_UPDATE",function(slot) calls[#calls+1]=slot end)
                local power=Event.RegisterUnitCallback("UNIT_POWER_UPDATE",function(unit,kind)
                    calls[#calls+1]=unit..kind
                end,"player")
                ctx.fire("BAG_UPDATE",3)
                ctx.fire("UNIT_POWER_UPDATE","target","MANA")
                ctx.fire("UNIT_POWER_UPDATE","player","MANA")
                bag:Unregister()
                power:Unregister()
                ctx.fire("BAG_UPDATE",4)
                ctx.fire("UNIT_POWER_UPDATE","player","RAGE")
                return table.concat(calls,",")
            end,client=="era" and ERA or FOREVER,nil,H.uiSourceDir(client))
            T.eq(result,"returned [3,playerMANA]")
        end)
        test("catalog source: "..client.." card layout follows width and product type",function()
            local st=uisClient(client,H.uiSourceDir(client))
            T.eq(st.installedFrom["CatalogShopUtil.GetCardTemplate"],"blizzard-ui")
            T.eq(CatalogShopUtil.GetCardTemplate(false,"Services"),"SmallCatalogShopServicesCardTemplate")
            T.eq(CatalogShopUtil.GetCardTemplate(true,"Services"),"WideCatalogShopProductCardTemplate")
            T.eq(CatalogShopUtil.GetCardTemplate(true,"WoW Token"),"WideWoWTokenCatalogShopCardTemplate")
        end)

        test("catalog source: "..client.." currency icon applies to both displayed prices",function()
            local st=uisClient(client,H.uiSourceDir(client))
            T.eq(st.installedFrom.FormatPriceStrings,"blizzard-ui")
            local info={price="80",originalPrice="100"}
            T.same({FormatPriceStrings(info)},{"80","100"})
            info.isVCProduct=true
            local icon="|A:hearthsteel-icon-32x32:16:16:0:-1|a"
            T.same({FormatPriceStrings(info)},{"80 "..icon,"100 "..icon})
        end)
    end
end

test("frame visibility transitions: descendants and reentrant parent scripts", function()
    uisClient("forever", H.uiSourceDir("forever"))
    local p = CreateFrame("Frame", nil, UIParent)
    local c = CreateFrame("Frame", nil, p)
    local g = CreateFrame("Frame", nil, c)
    local hidden = CreateFrame("Frame", nil, p)
    hidden:Hide()
    local calls = {}
    local function trace(f, name)
        f:SetScript("OnShow", function() calls[#calls + 1] = name .. " show" end)
        f:SetScript("OnHide", function() calls[#calls + 1] = name .. " hide" end)
    end
    trace(p, "p"); trace(c, "c"); trace(g, "g"); trace(hidden, "hidden")
    p:Hide()
    T.ok(c:IsShown() and not c:IsVisible())
    c:Hide(); c:Show()
    p:Show()
    T.same(calls, {"g hide", "c hide", "p hide", "g show", "c show", "p show"})

    calls = {}
    p:SetScript("OnHide", function() c:Hide() end)
    p:Hide()
    T.same(calls, {"g hide", "c hide"})
    c:Show()
    p:Show()
    calls = {}
    p:SetScript("OnHide", function() p:Show() end)
    p:Hide()
    T.same(calls, {"g hide", "c hide", "g show", "c show", "p show"})
end)

test("Era stock panel tab resizes from atlas sides and natural label width", function()
    local source = H.uiSourceDir("era")
    if not source then return end
    withRealData()
    local st = uisClient("era", source)
    T.eq(st.installedFrom["PanelTabButtonMixin.OnShow"], "blizzard-ui")
    local panel = CreateFrame("Frame", nil, UIParent)
    local tab = CreateFrame("Button", "CTEraTab", panel, "PanelTabButtonTemplate")
    tab:SetWidth(116)
    tab:SetText("Sample tab")
    panel:Hide()
    panel:Show()
    T.eq(tab.Left:GetWidth(), 35)
    T.eq(select(2, tab.Text:GetFont()), 10)
    T.eq(tab:GetWidth(), tab.Text:GetStringWidth() + 24 + 70)
    T.eq(tab:GetHeight(), 32)
    T.eq(tab.Middle:GetWidth(), tab.Text:GetStringWidth() + 24)
end)

test("Forever stock tab uses the current bound label when its panel opens", function()
    local source = H.uiSourceDir("forever")
    local st = uisClient("forever", source)
    if source then T.eq(st.installedFrom["PanelTabButtonMixin.OnShow"], "blizzard-ui") end
    local panel = CreateFrame("Frame", nil, UIParent)
    local tab = CreateFrame("Button", nil, panel, "PanelTabButtonTemplate")
    tab:SetWidth(116)
    tab:SetText("Sample tab")
    T.eq(tab.Text:GetText(), "Sample tab")
    panel:Hide()
    panel:Show()
    T.eq(tab:GetWidth(), tab.Text:GetStringWidth() + 20)
    T.eq(tab:GetHeight(), 32)
    local original = tab.Text
    local replacement = tab:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    tab:SetFontString(replacement)
    tab:SetText("New label")
    T.eq(tab:GetFontString(), replacement)
    T.eq(tab:GetText(), "New label")
    T.eq(replacement:GetText(), "New label")
    T.eq(original:GetText(), "Sample tab")
end)

test("XML button text resolves localization before root and nested OnLoad", function()
    uisClient("forever", H.uiSourceDir("forever"))
    local X = H.xmlModule()
    local xml = [[<Ui>
        <Button name="CTStockLabel" virtual="true"><ButtonText parentKey="Label"/></Button>
        <Button name="CTRootLabel" inherits="CTStockLabel" text="BROWSE"><Scripts><OnLoad>self.loadedText = self:GetText()</OnLoad></Scripts></Button>
        <Frame name="CTContainer"><Frames><Button parentKey="Child" inherits="CTStockLabel" text="literal example"><Scripts><OnLoad>self.loadedText = self:GetText()</OnLoad></Scripts></Button></Frames></Frame>
    </Ui>]]
    local definitions = X.items(X.parse(xml), true, false, true)
    for _, item in ipairs(definitions) do
        if item.def then H.compileXmlScripts(item.def, "CTButtonText.xml"); H.xmlWidget(item.def) end
    end
    T.eq(CTRootLabel.Label:GetText(), BROWSE)
    T.eq(CTRootLabel.loadedText, BROWSE)
    T.eq(CTContainer.Child.Label:GetText(), "literal example")
    T.eq(CTContainer.Child.loadedText, "literal example")
end)

test("XML ButtonText binds its declared key and leaves decorative text separate", function()
    local st = uisClient("forever", H.uiSourceDir("forever"))
    local X = H.xmlModule()
    local xml = [[<Ui><Button name="CTLabelProbe" virtual="true">
        <ButtonText parentKey="Label"/>
        <Layers><Layer level="ARTWORK"><FontString parentKey="Text"/></Layer></Layers>
    </Button></Ui>]]
    local definition = X.items(X.parse(xml), true, false, true)[1].def
    st.frames.addonTemplates.CTLabelProbe = definition
    local button = CreateFrame("Button", nil, UIParent, "CTLabelProbe")
    button.Text:SetText("Decoration")
    button:SetText("Caption")
    T.eq(button:GetFontString(), button.Label)
    T.eq(button.Label:GetText(), "Caption")
    T.eq(button.Text:GetText(), "Decoration")
end)

W.finish()
