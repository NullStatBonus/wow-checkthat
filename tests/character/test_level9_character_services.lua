local shared = type((...)) == "table" and (...)
local suite = shared or dofile("tests/character/parts.lua").suite()
local W, test, T, H = suite.W, suite.test, suite.T, suite.H
local Runner, FAKE_MEASURED, withRealData, FX, ERA, FOREVER, at, ok = W.Runner, W.FAKE_MEASURED, W.withRealData, W.FX, W.ERA, W.FOREVER, W.at, W.ok
local J, watch, charError, withState = W.J, W.watch, W.charError, W.withState

-- gap C4, measured (CTProbe: Era 1.15.9.71313, Forever 1.60.1.71309): closedInfoFrames answers false for every index while it is empty; gxVSync and an unknown name each return one nil
test("bar-capi state: the bit field CVar closedInfoFrames answers false while it is empty", function()
    withRealData()
    local f = function()
        return J(C_CVar.GetCVarBitfield("closedInfoFrames", 0), C_CVar.GetCVarBitfield("closedInfoFrames", 1), C_CVar.GetCVarBitfield("closedInfoFrames", 33),
            tostring((C_CVar.GetCVarBitfield("ctprobeNoSuchCVar", 1))), select("#", C_CVar.GetCVarBitfield("ctprobeNoSuchCVar", 1)))
    end
    T.eq(ok(9, f, FOREVER), "returned [false|false|false|nil|1]")
    T.eq(ok(9, f, ERA), "returned [false|false|false|nil|1]")
end)

test("bar-capi state: CVar bit fields read and write the bits of a CVar, the daily reset counts down on the server clock", function()
    withRealData()
    T.eq(ok(9, function(ctx)
        SetCVar("closedInfoFrames", "5")
        local a = J(C_CVar.GetCVarBitfield("closedInfoFrames", 1), C_CVar.GetCVarBitfield("closedInfoFrames", 2), C_CVar.GetCVarBitfield("closedInfoFrames", 3), (C_CVar.GetCVarBitfield("noSuchCvar", 1)))
        local set = J(C_CVar.SetCVarBitfield("closedInfoFrames", 2, true), C_CVar.SetCVarBitfield("closedInfoFrames", 1, false), C_CVar.SetCVarBitfield("noSuchCvar", 1, true), GetCVar("closedInfoFrames"))
        local r = C_DateAndTime.GetSecondsUntilDailyReset()
        local real = GetServerTime
        GetServerTime = function() return 15 * 3600 end
        local atReset = C_DateAndTime.GetSecondsUntilDailyReset()
        GetServerTime = function() return 14 * 3600 + 86400 end
        local before = C_DateAndTime.GetSecondsUntilDailyReset()
        ctx.state({ flags = { dailyResetHour = 4 } })
        local custom = C_DateAndTime.GetSecondsUntilDailyReset()
        GetServerTime = real
        return J(a, set, r > 0 and r <= 86400, atReset, before, custom)
    end, ERA), "returned [true|false|true|nil|true|true|false|6|true|86399|3599|50400]") -- the reset moment is the measured Era one (one second before the hour)
end)

for _, toc in ipairs({ ERA, FOREVER }) do
    test("scripted effects: "..toc.." snapshots survive stock callback conversion and reset", function()
        local source = H.uiSourceDir(toc == ERA and "era" or "forever")
        T.eq(W.withState(9, function(ctx)
            local events = toc == FOREVER and watch("SCRIPTED_ANIMATIONS_UPDATE") or {}
            local effects = C_ScriptedAnimations.GetAllScriptedAnimationEffects
            local trajectory = Enum.ScriptedAnimationTrajectory.Straight
            ctx.state({scriptedAnimations={{id=9201,visual=100,trajectory=trajectory}}})
            local rows = effects()
            rows[1].visual = 1
            if source then
                ScriptedAnimationEffectsUtil.ReloadDB()
                local effect = ScriptedAnimationEffectsUtil.GetEffectByID(9201)
                assert(type(effect.trajectory) == "function" and effect.visual == 100)
            end
            local row = effects()[1]
            local valid = pcall(ctx.state, {scriptedAnimations={{id=1,trajectory=trajectory},{id=1,trajectory=trajectory}}})
            local retained = effects()[1].id
            ctx.state({scriptedAnimations=false})
            return J(row.visual, row.trajectory == trajectory, valid, retained, #effects(), #events)
        end, toc, nil, source), toc == FOREVER and "returned [100|true|false|9201|0|2]" or "returned [100|true|false|9201|0|0]")
    end)
end

test("settings events: registration and panel notifications arrive synchronously with exact payloads", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local f, seen = CreateFrame("Frame"), {}
            f:RegisterEvent("SETTINGS_LOADED")
            f:RegisterEvent("SETTINGS_PANEL_OPEN")
            f:SetScript("OnEvent", function(_, event, ...)
                seen[#seen+1] = J(event, select("#", ...), ...)
            end)
            C_SettingsUtil.NotifySettingsLoaded()
            seen[#seen+1] = "registered"
            C_SettingsUtil.OpenSettingsPanel(12, "Example")
            C_SettingsUtil.OpenSettingsPanel(nil, "Search")
            C_SettingsUtil.OpenSettingsPanel()
            seen[#seen+1] = "done"
            ctx.advance(0)
            return table.concat(seen, ",")
        end, toc), "returned [SETTINGS_LOADED|0,registered,SETTINGS_PANEL_OPEN|2|12|Example,SETTINGS_PANEL_OPEN|2|nil|Search,SETTINGS_PANEL_OPEN|2|nil|nil,done]")
    end
end)

test("bar-capi state: calls that change the game record it, and flags answer from ctx.state", function()
    T.eq(ok(9, function(ctx)
        local got = watch("START_PLAYER_COUNTDOWN", "GUILD_ROSTER_UPDATE")
        local idle = J(C_PartyInfo.DoCountdown(5), C_ChatInfo.InChatMessagingLockdown(), C_RestrictedActions.IsAddOnRestrictionActive(1), C_Secrets.ShouldUnitIdentityBeSecret("target"),
            C_Secrets.CanCompareUnitTokens("a", "b"), C_Secrets.ShouldCooldownsBeSecret(), J(C_CooldownViewer.IsCooldownViewerAvailable()), C_InstanceEncounter.IsEncounterInProgress(),
            C_StorePublic.IsEnabled(), C_SpellActivationOverlay.IsSpellOverlayed(5), C_IncomingSummon.HasIncomingSummon("player"), C_SpellBook.HasPetSpells(), C_PvP.GetZonePVPInfo(), C_Minimap.GetNumTrackingTypes())
        ctx.state({ flags = { chatLockdown = true, cooldownViewer = true, encounterInProgress = true, store = true }, restrictions = { [1] = true }, secrets = { unitIdentity = true, cooldowns = true },
            overlays = { 5 }, summons = { player = true }, petSpells = 3, zonePvP = { type = "contested", isFFA = false }, tracking = { { name = "Herbs", active = true } }, toyBox = { [100] = { name = "Ball" } } })
        ctx.character({ group = { type = "party", members = { { name = "Ann" } } } })
        ctx.character({ player = { name = "Captain" } })
        local count = C_PartyInfo.DoCountdown(5)
        C_GuildInfo.GuildRoster(); C_UI.Reload(); C_SettingsUtil.OpenSettingsPanel(3, "x"); C_PartyInfo.InviteUnit("Bob"); C_EditMode.SetActiveLayout(2)
        ctx.advance(0)
        local s = ctx.state()
        return idle .. "#" .. J(count, C_ChatInfo.InChatMessagingLockdown(), C_RestrictedActions.IsAddOnRestrictionActive(1), C_RestrictedActions.IsAddOnRestrictionActive(2), C_Secrets.ShouldUnitIdentityBeSecret("target"),
            C_Secrets.CanCompareUnitTokens("a", "b"), C_Secrets.ShouldCooldownsBeSecret(), J(C_CooldownViewer.IsCooldownViewerAvailable()), C_InstanceEncounter.IsEncounterInProgress(), C_StorePublic.IsEnabled(),
            C_SpellActivationOverlay.IsSpellOverlayed(5), C_SpellActivationOverlay.IsSpellOverlayed(6), C_IncomingSummon.HasIncomingSummon("player"), J(C_SpellBook.HasPetSpells()), J(C_PvP.GetZonePVPInfo()),
            C_Minimap.GetNumTrackingTypes(), C_Minimap.GetTrackingInfo(1).name, J(C_ToyBox.GetToyInfo(100)), s.reloadRequested, s.settingsPanel.category, s.invites[1], C_EditMode.GetLayouts().activeLayout, table.concat(got, ","))
    end, FOREVER), "returned [false|false|false|false|true|false|true||false|false|false|false|nil|nil|0#true|true|true|false|true|false|true|true||true|true|true|false|true|3|PET|contested|false|nil|1|Herbs|100|Ball|134400|false|false|1|true|3|Bob|2|START_PLAYER_COUNTDOWN|Player-0000-00000001|5|5|true|Captain,GUILD_ROSTER_UPDATE|false]")
end)

test("bar-capi state: an aura is filtered out by its instance id against HELPFUL, HARMFUL and PLAYER", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ auras = { player = { { name = "Fort", spellId = 21562, isHelpful = true, source = "player" }, { name = "Curse", spellId = 1, harmful = true, isHarmful = true, source = "target" } } } })
        local f, id1, id2 = C_UnitAuras.IsAuraFilteredOutByInstanceID, C_UnitAuras.GetAuraDataByIndex("player", 1).auraInstanceID, C_UnitAuras.GetAuraDataByIndex("player", 1, "HARMFUL").auraInstanceID
        return J(f("player", id1, "HELPFUL"), f("player", id1, "HARMFUL"), f("player", id2, "HARMFUL"), f("player", id2, "HARMFUL|PLAYER"), f("player", id1, "HELPFUL|PLAYER"), f("player", 9999, "HELPFUL"))
    end, FOREVER), "returned [false|true|false|true|false|true]")
end)

test("vendor queries use current item and one-based extended costs on both clients", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ merchant = { items = {
                { id = 159, costs = { { texture = 4, count = 1, link = "token" }, { texture = 5, count = 7, currencyName = "Marks" } } },
                { itemID = 117 },
            } } })
            local info = C_MerchantFrame.GetItemInfo and C_MerchantFrame.GetItemInfo(1)
            local first = J(GetMerchantItemID(1), GetMerchantItemCostInfo(1),
                info and info.hasExtendedCost or select(8, GetMerchantItemInfo(1)), J(GetMerchantItemCostItem(1, 2)), GetMerchantItemCostItem(1, 3), GetMerchantItemCostInfo(2), GetMerchantItemID(2))
            ctx.character({ merchant = { items = { { itemID = 2070 } } } })
            return J(first, GetMerchantItemID(1), GetMerchantItemCostInfo(1), GetMerchantItemCostItem(1, 1), GetMerchantItemID(2))
        end, client), "returned [159|2|true|5|7|nil|Marks|nil|0|117|2070|0|nil|nil]")
    end
end)

test("merchant fixture: Forever filters share vendor rows with currency and refund reads", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ merchant = {
            currencies = { 42, 57 },
            items = {
                { id = 159, refundable = true, spellID = 7, isQuestStartItem = true,
                    filters = { [LE_LOOT_FILTER_CLASS] = true } },
                { id = 117, refundable = false, filters = { [LE_LOOT_FILTER_BOE] = true } },
            },
        } })
        local initial = J(GetMerchantFilter(), GetMerchantNumItems())
        local currencies = C_MerchantFrame.GetMerchantCurrencies()
        currencies[1] = 99
        local first, second = GetMerchantCurrencies()
        SetMerchantFilter(LE_LOOT_FILTER_BOE)
        local filtered = J(GetMerchantFilter(), GetMerchantNumItems(), GetMerchantItemID(1),
            C_MerchantFrame.IsMerchantItemRefundable(1), C_MerchantFrame.IsMerchantItemRefundable(2))
        SetMerchantFilter(LE_LOOT_FILTER_CLASS)
        local info = C_MerchantFrame.GetItemInfo(1)
        local item = J(C_MerchantFrame.IsMerchantItemRefundable(1), info.spellID, info.isQuestStartItem)
        ResetSetMerchantFilter()
        local reset = J(GetMerchantFilter(), GetMerchantNumItems())
        ctx.character({ merchant = { items = { { id = 117 } } } })
        local ordinary = C_MerchantFrame.IsMerchantItemRefundable(1)
        CloseMerchant()
        return J(initial, first, second, filtered, item, reset, ordinary, GetMerchantNumItems(),
            #C_MerchantFrame.GetMerchantCurrencies())
    end, FOREVER), "returned [1|2|42|57|7|1|117|false|false|true|7|true|1|2|true|0|0]")
    T.eq(ok(9, function()
        return J(GetMerchantFilter, SetMerchantFilter, ResetSetMerchantFilter, GetMerchantCurrencies,
            C_MerchantFrame.GetMerchantCurrencies, C_MerchantFrame.IsMerchantItemRefundable)
    end, ERA), "returned [nil|nil|nil|nil|nil|nil]")
end)

test("preferred armor: live bag and equipment locations follow the player class", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({
                player = { class = "MAGE" },
                bags = { [0] = { slots = {
                    { id = 101, classID = 4, subClassID = 1 },
                    { id = 102, classID = 2, subClassID = 1 },
                } } },
                equipment = { [5] = { id = 103, classID = 4, subClassID = 4 } },
            })
            local cloth = ItemLocation:CreateFromBagAndSlot(0, 1)
            local axe = ItemLocation:CreateFromBagAndSlot(0, 2)
            local empty = ItemLocation:CreateFromBagAndSlot(0, 3)
            local plate = ItemLocation:CreateFromEquipmentSlot(5)
            local mage = J(IsItemPreferredArmorType(cloth), IsItemPreferredArmorType(axe),
                IsItemPreferredArmorType(empty), IsItemPreferredArmorType(plate))
            ctx.character({ player = { class = "WARRIOR", level = 60 } })
            return J(mage, IsItemPreferredArmorType(cloth), IsItemPreferredArmorType(plate))
        end, client), "returned [true|false|false|false|false|true]")
    end
end)

test("merchant fixture: buyback hover uses live rows and preserves an active cursor", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ merchant = {}, bags = { [0] = { slots = { { id = 101, sellPrice = 10 } } } },
                spellbook = { tabs = { { spells = { { id = 92, name = "Ground", groundTarget = true } } } } } })
            ShowBuybackSellCursor(1)
            local empty = ctx.character().cursorShape
            C_Container.UseContainerItem(0, 1)
            ShowBuybackSellCursor(1)
            local sold = ctx.character().cursorShape
            SetCursor("INSPECT_CURSOR")
            ShowBuybackSellCursor(1)
            local inspecting = ctx.character().cursorShape
            ResetCursor()
            CastSpellByID(92)
            ShowBuybackSellCursor(1)
            local targeting = J(SpellIsTargeting(), ctx.character().cursorShape)
            SpellStopTargeting()
            BuybackItem(1)
            ShowBuybackSellCursor(1)
            return J(empty, sold, inspecting, targeting, ctx.character().cursorShape)
        end, client), "returned [nil|BUY_CURSOR|INSPECT_CURSOR|true|nil|nil]")
    end
end)

test("merchant fixture: sell, repurchase and reject stale or unaffordable buyback rows", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ merchant = {}, money = 5, bags = { [0] = { slots = {
                [1] = { id = 101, name = "Hide", texture = 31, count = 3, sellPrice = 10, bound = true },
                [2] = { id = 102, name = "Claw", sellPrice = 2 } } } } })
            local c = C_Container
            local link = c.GetContainerItemLink(0, 1)
            c.UseContainerItem(0, 1)
            c.UseContainerItem(0, 2)
            local name, icon, price, qty = GetBuybackItemInfo(1)
            local a = J(GetMoney(), GetNumBuybackItems(), name, icon, price, qty, GetBuybackItemLink(1) == link, C_MerchantFrame.GetBuybackItemID(2))
            ctx.character({ money = 29 })
            BuybackItem(1)
            local b = J(GetMoney(), GetNumBuybackItems())
            ctx.character({ money = 30 })
            BuybackItem(1)
            BuybackItem(2)
            return J(a, b, GetMoney(), GetNumBuybackItems(), C_MerchantFrame.GetBuybackItemID(1), c.GetContainerItemInfo(0, 1).stackCount,
                c.GetContainerItemLink(0, 1) == link, GetBuybackItemInfo(2) == nil)
        end, client), "returned [37|2|Hide|31|30|3|true|102|29|2|0|1|102|3|true|true]")
    end
end)

test("merchant fixture: junk sale excludes locked, worthless, bank and opted-out bags", function()
    T.eq(ok(9, function(ctx)
        local m, c = C_MerchantFrame, C_Container
        local poor = { id = 80, quality = 0, count = 3, sellPrice = 5 }
        ctx.character({ money = 5, bags = { [0] = { slots = { [1] = poor, [2] = { id = 82, quality = 0, locked = true, sellPrice = 1 },
            [3] = { id = 83, quality = 0, sellPrice = 0 }, [4] = { id = 84, quality = 1, sellPrice = 10 } } },
            [1] = { slots = { [1] = poor } }, [-1] = { slots = { [1] = poor } } } })
        m.SellAllJunkItems()
        ctx.character({ merchant = {} })
        c.SetBagSlotFlag(1, Enum.BagSlotFlags.ExcludeJunkSell, true)
        c.SetBackpackSellJunkDisabled(true)
        local off = J(GetMoney(), m.GetNumJunkItems())
        c.SetBackpackSellJunkDisabled(false)
        local count = m.GetNumJunkItems()
        m.SellAllJunkItems()
        m.SellAllJunkItems()
        return J(off, count, GetMoney(), m.GetNumJunkItems(), GetNumBuybackItems(), c.GetContainerItemID(0, 1), c.GetContainerItemID(0, 2),
            c.GetContainerItemID(0, 3), c.GetContainerItemID(0, 4), c.GetContainerItemID(1, 1), (c.GetContainerItemID(-1, 1)))
    end, FOREVER), "returned [5|0|1|20|0|1|nil|82|83|84|80|80]")
end)

for _, toc in ipairs({ERA, FOREVER}) do
    test("trade inventory: " .. toc .. " initiation opens one offer for a nearby player", function()
        T.eq(ok(9, function(ctx)
            local got = watch("TRADE_SHOW", "TRADE_CLOSED")
            InitiateTrade("target")
            InitiateTrade("player")
            ctx.character({ target = { name = "Creature" } })
            InitiateTrade("target")
            ctx.character({ target = { name = "Far", player = true, distance = 12 } })
            InitiateTrade("target")
            ctx.character({ target = { name = "Enemy", player = true, hostile = true } })
            InitiateTrade("target")
            ctx.character({ money = 10, trade = { request = "Visitor" }, target = { name = "Partner", player = true, distance = 5 } })
            InitiateTrade("target")
            local pending = #got
            CancelTrade()
            InitiateTrade("target")
            InitiateTrade("target")
            local partner = UnitName("npc")
            C_TradeInfo.SetTradeMoney(1)
            local money = GetPlayerTradeMoney()
            CloseTrade()
            return J(pending, partner, money, UnitName("npc"), table.concat(got, ";"))
        end, toc), "returned [0|Partner|1|nil|TRADE_SHOW;TRADE_CLOSED]")
    end)
    test("trade inventory: " .. toc .. " partner acceptance and the warning are independent", function()
        T.eq(ok(9, function(ctx)
            local got = watch("TRADE_UPDATE_WARNINGS", "TRADE_ACCEPT_UPDATE")
            ctx.character({ trade = { targetAccepted = true, playerItems = { 74 }, offerChanged = true } })
            local id = select(8, GetTradePlayerItemInfo(1))
            AcceptTrade()
            CancelTradeAccept()
            return J(id, C_TradeInfo.ShouldShowTradeOfferWarning(), table.concat(got, ";"))
        end, toc), "returned [74|true|TRADE_UPDATE_WARNINGS;TRADE_ACCEPT_UPDATE|1|1;TRADE_ACCEPT_UPDATE|0|1]")
    end)
    test("trade inventory: " .. toc .. " a replaced bag slot cannot be accepted as the old offer", function()
        T.eq(ok(9, function(ctx)
            ctx.character({ trade = {}, bags = { [0] = { slots = { {id=74} } } } })
            local got = watch("TRADE_ACCEPT_UPDATE")
            C_Container.PickupContainerItem(0, 1)
            ClickTradeButton(1)
            ctx.character({ bags = { [0] = { slots = { {id=75} } } } })
            AcceptTrade()
            return J(#got, GetTradePlayerItemLink(1) == nil, C_Container.GetContainerItemID(0, 1))
        end, toc), "returned [0|true|75]")
    end)
    test("trade inventory: " .. toc .. " request, offer warning and numeric acceptance transitions", function()
        T.eq(ok(9, function(ctx)
            local t = C_TradeInfo
            local idle = t.ShouldShowTradeOfferWarning()
            local got = watch("TRADE_REQUEST", "TRADE_REQUEST_CANCEL", "TRADE_SHOW", "TRADE_ACCEPT_UPDATE", "TRADE_CLOSED")
            ctx.character({ money = 30, trade = { request = "Visitor" } })
            AcceptTrade()
            CancelTrade()
            ctx.character({ trade = { request = "Visitor", offerChanged = true } })
            BeginTrade()
            BeginTrade()
            local warn = t.ShouldShowTradeOfferWarning()
            AcceptTrade()
            AcceptTrade()
            CancelTradeAccept()
            AcceptTrade()
            t.SetTradeMoney(31)
            local rejected = #got
            t.SetTradeMoney(20)
            local reserved = GetPlayerTradeMoney()
            CloseTrade()
            CloseTrade()
            return J(idle, warn, rejected, reserved, GetPlayerTradeMoney(), GetMoney(), t.ShouldShowTradeOfferWarning(),
                table.concat(got, ";"))
        end, toc), "returned [false|true|7|20|0|30|false|TRADE_REQUEST|Visitor;TRADE_REQUEST_CANCEL;TRADE_REQUEST|Visitor;TRADE_SHOW;TRADE_ACCEPT_UPDATE|1|0;TRADE_ACCEPT_UPDATE|0|0;TRADE_ACCEPT_UPDATE|1|0;TRADE_ACCEPT_UPDATE|0|0;TRADE_CLOSED]")
    end)
    test("trade inventory: " .. toc .. " player slots reserve bag items once and retain exact item fields", function()
        T.eq(ok(9, function(ctx)
            ctx.character({ bags = { [0] = { slots = { { id = 74, name = "Thread", texture = 33, quality = 2,
                count = 3, link = "item:74" } } } }, trade = { playerItems = { [7] = {
                    id = 75, name = "Ring", texture = 22, quality = 3, enchantment = "Glow", isBound = true, canLoseTransmog = true } } } })
            local got = watch("TRADE_PLAYER_ITEM_CHANGED")
            local ring = J(GetTradePlayerItemInfo(7))
            C_Container.PickupContainerItem(0, 1)
            ClickTradeButton(0)
            ClickTradeButton(1)
            local a = J(GetTradePlayerItemInfo(1))
            local link = GetTradePlayerItemLink(1)
            C_Container.PickupContainerItem(0, 1)
            ClickTradeButton(2)
            local duplicate = GetTradePlayerItemLink(2)
            ClearCursor()
            ClickTradeButton(1, true)
            return J(ring, a, link, duplicate, GetTradePlayerItemLink(1), C_Container.GetContainerItemID(0, 1), table.concat(got, ";"))
        end, toc), "returned [Ring|22|1|3|Glow|true|true|75|Thread|33|3|2|nil|false|false|74|item:74|nil|nil|74|TRADE_PLAYER_ITEM_CHANGED|1;TRADE_PLAYER_ITEM_CHANGED|1]")
    end)
end

test("merchant fixture: trade offers reserve money, clear the cursor and reject overdrafts", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ money = 100, trade = { targetMoney = 45 } })
            local t = C_TradeInfo
            t.SetTradeMoney(60)
            PickupPlayerMoney(41)
            local a = J(GetCursorMoney(), GetPlayerTradeMoney(), GetTargetTradeMoney())
            PickupPlayerMoney(40)
            local b = J(GetCursorInfo())
            t.AddTradeMoney()
            t.PickupTradeMoney(30)
            local c = J(GetPlayerTradeMoney(), GetCursorMoney())
            DropCursorMoney()
            t.SetTradeMoney(150)
            return J(a, b, c, GetPlayerTradeMoney(), GetCursorMoney(), GetMoney())
        end, client), "returned [0|60|45|money|40|70|30|70|0|100]")
    end
end)

test("merchant fixture: a merchant cursor buys into the selected empty slot only", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ money = 9, merchant = { items = { { id = 88, price = 10, numAvailable = 1 } } } })
            PickupMerchantItem(1)
            local a = J(GetCursorInfo())
            C_Container.PickupContainerItem(0, 3)
            local b = J(GetMoney(), C_Container.GetContainerItemID(0, 3), (GetCursorInfo()))
            ctx.character({ money = 10 })
            C_Container.PickupContainerItem(0, 3)
            PickupMerchantItem(1)
            return J(a, b, GetMoney(), C_Container.GetContainerItemID(0, 3), GetCursorInfo() == nil)
        end, client), "returned [merchant|1|9|nil|merchant|0|88|true]")
    end
end)

test("merchant fixture: delayed sales recheck the source and purchases recheck stock", function()
    local r = Runner.run({ toc = FOREVER, level = 9, delayedServer = true, steps = { { hook = "t" } } }, { hooks = { t = function(ctx)
        ctx.character({ money = 100, merchant = { items = { { id = 12, numAvailable = 1, price = 10 } } },
            bags = { [0] = { slots = { [1] = { id = 11, sellPrice = 20 } } } } })
        C_Container.UseContainerItem(0, 1)
        ctx.character({ bags = { [0] = { slots = { [1] = { id = 99, sellPrice = 50 } } } } })
        BuyMerchantItem(1)
        BuyMerchantItem(1)
        ctx.settle()
        return J(GetMoney(), GetNumBuybackItems(), C_Container.GetContainerItemID(0, 1), C_Item.GetItemCount(12))
    end } })
    T.eq(r.steps[#r.steps].detail, "returned [90|0|99|1]")
end)

test("gameplay loops: BuyMerchantItem, UseContainerItem sell, PickupContainerItem move, and DeleteCursorItem validate transactions and propagate errors", function()
    T.eq(ok(9, function(ctx)
        ctx.character({
            money = 500,
            merchant = { items = {
                { id = 159, name = "Refreshing Spring Water", price = 100, sellPrice = 25, numAvailable = 3 },
                { id = 6948, name = "Sold Out", price = 50, numAvailable = 0 },
                { id = 2070, name = "Locked", price = 50, isPurchasable = false },
                { id = 117, name = "No Value", price = 10, sellPrice = 0 },
            } },
        })
        local evs = watch("PLAYER_MONEY", "BAG_UPDATE", "BAG_UPDATE_DELAYED", "CURSOR_CHANGED")
        local mName, _, mPrice = GetMerchantItemInfo(1)
        local arity = select("#", GetMerchantItemInfo(1))
        -- Negative: sold out and non-purchasable items do not deduct money
        BuyMerchantItem(2, 1); BuyMerchantItem(3, 1)
        local afterRejectedMoney = GetMoney()
        -- Positive: buy 2, decrements numAvailable from 3 to 1 and populates hyperlink
        BuyMerchantItem(1, 2)
        ctx.advance(0)
        local afterBuyMoney = GetMoney()
        local slot1 = C_Container.GetContainerItemInfo(0, 1)
        local _, _, _, _, remStock = GetMerchantItemInfo(1)
        C_Container.PickupContainerItem(0, 1)
        local onCursor = CursorHasItem()
        C_Container.PickupContainerItem(0, 2)
        local moved = C_Container.GetContainerItemInfo(0, 2)
        local oldSlot = C_Container.GetContainerItemInfo(0, 1)
        C_Container.UseContainerItem(0, 2)
        ctx.advance(0)
        local afterSellMoney = GetMoney()
        local afterSellSlot = C_Container.GetContainerItemInfo(0, 2)
        -- Negative: noValue item (sellPrice=0) is NOT deleted when UseContainerItem is called at vendor
        BuyMerchantItem(4, 1)
        C_Container.UseContainerItem(0, 1)
        ctx.advance(0)
        local noValKept = C_Container.GetContainerItemInfo(0, 1) ~= nil
        -- DeleteCursorItem removes picked-up bag item
        C_Container.PickupContainerItem(0, 1)
        DeleteCursorItem()
        local afterDeleteSlot = C_Container.GetContainerItemInfo(0, 1)
        -- Negative: throwing BAG_UPDATE handler is captured by assertClean
        local badFrame = CreateFrame("Frame")
        badFrame:RegisterEvent("BAG_UPDATE")
        badFrame:SetScript("OnEvent", function() error("bag-handler-boom", 0) end)
        BuyMerchantItem(1, 1)
        local errCaught = not pcall(ctx.assertClean)
        return J(mName, mPrice, arity, afterRejectedMoney, afterBuyMoney, slot1 and slot1.itemID, slot1 and slot1.hyperlink ~= nil, remStock, onCursor, moved and moved.itemID, oldSlot == nil, afterSellMoney, afterSellSlot == nil, noValKept, afterDeleteSlot == nil, errCaught, #evs > 0)
    end, ERA), "returned [Refreshing Spring Water|100|9|500|300|159|true|1|true|159|true|350|true|true|true|true|true]")
end)

test("Phase 1: delayedServer queues merchant/bag mutations until ctx.settle(), emits UI_ERROR_MESSAGE, persists across reload, and supports Forever C_MerchantFrame", function()
    local r = Runner.run({
        toc = ERA, level = 9, delayedServer = true,
        steps = { { hook = "t" } },
    }, { hooks = { t = function(ctx)
        local errs = {}
        local f = CreateFrame("Frame")
        f:RegisterEvent("UI_ERROR_MESSAGE")
        f:SetScript("OnEvent", function(_, _, _, msg) errs[#errs + 1] = msg end)
        ctx.character({
            money = 150,
            merchant = { items = { { id = 159, name = "Water", price = 100, sellPrice = 25 } } },
        })
        BuyMerchantItem(1, 1)
        -- Delayed server: money has NOT changed yet synchronously!
        local syncMoney = GetMoney()
        ctx.settle()
        local settledMoney = GetMoney()
        -- Insufficient money fires UI_ERROR_MESSAGE
        BuyMerchantItem(1, 1)
        ctx.settle()
        local errMsg = errs[1]
        -- Reload preserves mutated money and bags
        ctx.reload()
        local afterReloadMoney = GetMoney()
        local afterReloadSlot = C_Container.GetContainerItemInfo(0, 1)
        return J(syncMoney, settledMoney, errMsg, afterReloadMoney, afterReloadSlot and afterReloadSlot.itemID)
    end } })
    local s = r.steps[#r.steps]
    T.ok(s.ok, tostring(s.detail))
    T.eq(s.detail, "returned [150|50|You don't have enough money.|50|159]")
    -- Forever C_MerchantFrame.GetItemInfo returns table shape
    T.eq(ok(9, function(ctx)
        ctx.character({ merchant = { items = { { id = 159, name = "Water", price = 100, quantity = 5 } } } })
        local info = C_MerchantFrame.GetItemInfo(1)
        return J(info and info.name, info and info.price, info and info.stackCount)
    end, FOREVER), "returned [Water|100|5]")
end)

-- === end of feat/bar-capi (state) ===
test("trade fixture: Era craft selection, recipe details, expiry, materials and close", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ bags = { [0] = { slots = { [1] = { id = 123, count = 2 } } } },
            craft = { name = "Cooking", buttonToken = "CREATE", slots = { "Food", "Drink" }, recipes = {
                { name = "Soup", icon = 17, item = 222, minMade = 2, maxMade = 3, description = "Hot", recipeLink = "recipe",
                    tools = { "Fire", true }, cooldown = 2, reagents = { { id = 123, count = 2, qualityInfo = { quality = 2 } } } } } } })
        local events = watch("CRAFT_UPDATE", "CRAFT_CLOSE")
        SelectCraft(1)
        DoCraft(1)
        local a = J(GetCraftButtonToken(), J(GetCraftSlots()), GetCraftSelectionIndex(), GetCraftIcon(1), J(GetCraftNumMade(1)),
            GetCraftDescription(1), GetCraftRecipeLink(1), J(GetCraftSpellFocus(1)), GetCraftCooldown(1), GetItemCount(123),
            C_TradeSkillUI.GetItemReagentQualityInfo(123).quality)
        ctx.advance(2)
        DoCraft(1)
        DoCraft(1)
        CloseCraft()
        CloseCraft()
        return J(a, GetItemCount(123), GetItemCount(222), GetNumCrafts(), table.concat(events, ","))
    end, ERA), "returned [CREATE|Food|Drink|1|17|2|3|Hot|recipe|Fire|true|2|2|2|0|2|0|CRAFT_UPDATE,CRAFT_CLOSE]")
end)

test("trade fixture: Era craft headers address visible rows and keep selection on the recipe", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ craft = { name = "Enchanting", rank = 75, max = 150, recipes = {
            { name = "Weapon", header = true }, { name = "Strike", item = 111 },
            { name = "Bracer", header = true }, { name = "Agility", item = 112 },
        } } })
        local updates = watch("CRAFT_UPDATE")
        SelectCraft(4)
        local a = J(GetCraftName(), J(GetCraftDisplaySkillLine()), GetNumCrafts(), GetCraftSelectionIndex())
        CollapseCraftSkillLine(1)
        local b = J(GetNumCrafts(), GetCraftSelectionIndex(), (GetCraftInfo(2)), (GetCraftInfo(3)))
        CollapseCraftSkillLine(2)
        local c = J(GetNumCrafts(), GetCraftSelectionIndex())
        ExpandCraftSkillLine(0)
        local name, _, kind, _, expanded = GetCraftInfo(3)
        local d = J(GetNumCrafts(), GetCraftSelectionIndex(), name, kind, expanded)
        CollapseCraftSkillLine(0)
        local e = J(GetNumCrafts(), GetCraftSelectionIndex())
        ExpandCraftSkillLine(2)
        return J(a, b, c, d, e, GetNumCrafts(), GetCraftSelectionIndex(), #updates)
    end, ERA), "returned [Enchanting|Enchanting|75|150|4|4|3|3|Bracer|Agility|2|0|4|4|Bracer|header|true|2|0|3|3|5]")
end)

test("trade fixture: craft batches reject missing items or storage and reuse a consumed slot", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ bags = { [0] = { size = 1, slots = { [1] = { id = 101, count = 4 } } } },
            tradeskill = { recipes = { { name = "Thread", item = 202, reagents = { { 101, 2 } } } } } })
        DoTradeSkill(1, 3)
        DoTradeSkill(1, 1)
        local a = J(GetItemCount(101), GetItemCount(202))
        DoTradeSkill(1, 2)
        return J(a, GetItemCount(101), GetItemCount(202))
    end, ERA), "returned [4|0|0|2]")
end)

test("trade fixture: Forever recipe schematic, open and craft use one recipe ID", function()
    T.eq(ok(9, function(ctx)
        local api = C_TradeSkillUI
        ctx.character({ bags = { [0] = { slots = { [1] = { id = 101, count = 3 } } } },
            tradeskill = { recipes = { { recipeID = 11, name = "Cloth", item = 202, minMade = 2, learned = true,
                reagents = { { id = 101, count = 1, qualityInfo = { quality = 2 } } } },
                { recipeID = 12, name = "Thread", item = 203, learned = false } } } })
        local events = watch("TRADE_SKILL_SHOW")
        api.OpenRecipe(11)
        api.OpenRecipe(999)
        local s = api.GetRecipeSchematic(11, false)
        local slot = s.reagentSlotSchematics[1]
        api.CraftRecipe(12, 1)
        api.CraftRecipe(11, 2)
        return J(s.recipeID, s.outputItemID, s.quantityMin, slot.quantityRequired, slot.reagents[1].itemID, api.GetRecipeSchematic(99, false) == nil,
            api.GetItemReagentQualityInfo("item:101").quality, C_Item.GetItemCount(101), C_Item.GetItemCount(202), C_Item.GetItemCount(203), #events)
    end, FOREVER), "returned [11|202|2|1|101|true|2|1|4|0|1]")
end)

test("trainer recordings: rank, expansion and optional profession flag keep exact positions", function()
    local json = {}
    assert(loadfile("CheckThat/Model/Json.lua"))("CheckThat", json)
    for client, toc in pairs({ era = ERA, forever = FOREVER }) do
        local f = assert(io.open("tools/recordings/" .. client .. ".json"))
        local text = f:read("*a")
        f:close()
        local calls = assert(json.Json.Decode(text)).calls
        local function recorded(label)
            local call = calls[label]
            for _, i in ipairs(call.nils or {}) do call.returns[i] = nil end
            return J(unpack(call.returns, 1, call.n))
        end
        local expected = J(recorded("GetTrainerServiceInfo(2)"), recorded("GetTrainerServiceCost(2)"),
            recorded("class:GetTrainerServiceCost(2)"))
        T.eq(ok(9, function(ctx)
            local row = client == "era" and { name = "Apprentice Herbalist", category = "available", cost = 10, isProfession = true }
                or { name = "Journeyman Herbalism", category = "unavailable", icon = 136246, requiredLevel = 0, cost = 500, isProfession = false }
            ctx.character({ trainer = { services = { row, { name = "Class", category = "unavailable", cost = 600 } } } })
            return J(J(GetTrainerServiceInfo(1)), J(GetTrainerServiceCost(1)), J(GetTrainerServiceCost(2)))
        end, toc), "returned [" .. expected .. "]")
    end
end)

test("trade fixture: trainer item links use visible rows and profession ranks keep return order", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local link = "|Hitem:2589|h[Cloth]|h"
            ctx.character({ trainer = { rank = 75, max = 150, rankModifier = 5, services = {
                { name = "Cloth", category = "header" },
                { name = "Learn Cloth", category = "available", itemLink = link },
                { name = "Learn Rune", category = "used", itemLink = "|Hitem:459|h[Rune]|h" },
            } } })
            SelectTrainerService(2)
            local a = J(GetTrainerServiceItemLink(GetTrainerSelectionIndex()) == link,
                GetTrainerServiceItemLink(1) == nil, J(GetTrainerTradeskillRankValues()))
            SetTrainerServiceTypeFilter("available", false)
            local b = J(GetTrainerServiceItemLink(2) == "|Hitem:459|h[Rune]|h", GetTrainerSelectionIndex())
            SetTrainerServiceTypeFilter("used", false)
            local c = GetTrainerServiceItemLink(2) == nil
            CloseTrainer()
            return J(a, b, c, GetTrainerTradeskillRankValues() == nil, GetTrainerServiceItemLink(2) == nil)
        end, toc), "returned [true|true|75|150|5|true|0|true|true|true]")
    end
end)

test("trade fixture: trainer rows, selection and purchases follow collapse and filtering", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ money = 50, professions = { prof1 = { name = "Alchemy" } },
            trainer = { greeting = "Hi", services = { { name = "Magic", category = "header" },
                { name = "Light", category = "available", cost = 40, icon = 9, description = "Glow", skillLine = "Magic",
                    learnSpell = true, step = true, abilities = { { name = "Spark", met = true } } } } } })
        SelectTrainerService(2)
        local a = J(GetNumPrimaryProfessions(), GetTrainerGreetingText(), GetTrainerSelectionIndex(), GetTrainerServiceIcon(2),
            GetTrainerServiceDescription(2), GetTrainerServiceSkillLine(2), GetTrainerServiceNumAbilityReq(2),
            J(GetTrainerServiceAbilityReq(2, 1)), J(IsTrainerServiceLearnSpell(2)), GetTrainerServiceStepIndex())
        CollapseTrainerSkillLine(1)
        BuyTrainerService(2)
        local b = J(GetNumTrainerServices(), GetMoney())
        ExpandTrainerSkillLine(1)
        BuyTrainerService(2)
        SetTrainerServiceTypeFilter("used", false)
        local c = J(GetMoney(), GetNumTrainerServices(), GetTrainerServiceIcon(2) == nil)
        CloseTrainer()
        return J(a, b, c, GetTrainerGreetingText() == nil)
    end, ERA), "returned [1|Hi|2|9|Glow|Magic|1|Spark|true|true|false|2|1|50|10|1|true|true]")
    T.eq(ok(9, function(ctx)
        ctx.character({ trainer = { trainerType = Enum.TrainerType.Tradeskills, services = { { name = "Step", step = true } } } })
        return J(C_Trainer.GetTrainerType() == Enum.TrainerType.Tradeskills, GetTrainerServiceStepIndex())
    end, FOREVER), "returned [true|1]")
end)

test("profession batch: Era filters and collapsed headers never redirect a selected recipe", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ tradeskill = { name = "Tailoring", subClasses = { "Cloth", "Thread" }, invSlots = { "Feet", "Chest" },
            recipes = { { name = "Gear", header = true, expanded = true }, { name = "Boots", subClass = 1, invSlot = 1 },
                { name = "Robe", subClass = 1, invSlot = 2 }, { name = "Spool", subClass = 2 } } } })
        SelectTradeSkill(3)
        local a = J(GetFirstTradeSkill(), GetTradeSkillSelectionIndex(), J(GetTradeSkillSubClasses()), J(GetTradeSkillInvSlots()))
        SetTradeSkillInvSlotFilter(2, 1, 1)
        local b = J(GetNumTradeSkills(), GetTradeSkillSelectionIndex(), GetTradeSkillInvSlotFilter(2), (GetTradeSkillInfo(2)))
        SetTradeSkillInvSlotFilter(0, 1, 1)
        SetTradeSkillSubClassFilter(2, 1, 1)
        local c = J(GetTradeSkillSubClassFilter(0), GetTradeSkillSubClassFilter(2), GetTradeSkillSelectionIndex(), (GetTradeSkillInfo(2)))
        CollapseTradeSkillSubClass(1)
        local n = GetNumTradeSkills()
        ExpandTradeSkillSubClass(0)
        return J(a, b, c, n, GetNumTradeSkills())
    end, ERA), "returned [2|3|Cloth|Thread|Feet|Chest|2|2|1|Robe|0|1|0|Spool|1|2]")
end)

test("profession batch: Era details and cooldown follow the recipe and close", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ tradeskill = { name = "Cooking", skillLine = 185, icon = 9, linked = true, listLink = "list", repeatCount = 3,
            recipes = { { name = "Soup", icon = 12, recipeLink = "recipe", description = "Hot", tools = { "Fire", false },
                minMade = 2, maxMade = 4, cooldown = 2 } } } })
        local a = J(GetTradeSkillIcon(1), GetTradeSkillRecipeLink(1), GetTradeSkillDescription(1), J(GetTradeSkillTools(1)),
            J(GetTradeSkillNumMade(1)), GetTradeSkillListLink(), IsTradeSkillLinked(), GetTradeskillRepeatCount(),
            GetTradeSkillCooldown(1) > 0, C_TradeSkillUI.GetTradeSkillDisplayName(185), C_TradeSkillUI.GetTradeSkillTexture(185))
        ctx.advance(3)
        local expired = GetTradeSkillCooldown(1) == nil
        CloseTradeSkill()
        return J(a, expired, GetTradeSkillRecipeLink(1), GetTradeSkillSelectionIndex(), GetNumTradeSkills())
    end, ERA), "returned [12|recipe|Hot|Fire|false|2|4|list|true|3|true|Cooking|9|true|nil|0|0]")
end)

test("profession batch: Forever recipe IDs and tracking distinguish normal from recraft", function()
    T.eq(ok(9, function(ctx)
        local api = C_TradeSkillUI
        ctx.character({ tradeskill = { name = "Cooking", skillLine = 185, parentSkillLine = 10, icon = 9,
            recipes = { { header = true }, { recipeID = 11, name = "Soup", recipeLink = "recipe", learned = false },
                { recipeID = 24, name = "Bread" } } } })
        local events = watch("TRACKED_RECIPE_UPDATE")
        local info = api.GetRecipeInfo(11)
        info.name = "Changed"
        local a = J(table.concat(api.GetAllRecipeIDs(), ","), api.GetRecipeInfo(11).name, api.GetRecipeInfo(11).learned,
            api.GetRecipeLink(11), api.GetRecipeInfo(2), api.IsRecipeProfessionLearned(11), J(api.GetTradeSkillLineForRecipe(11)))
        api.SetRecipeTracked(11, true, false)
        api.SetRecipeTracked(11, true, false)
        api.SetRecipeTracked(24, true, true)
        local b = J(api.GetRecipesTracked(false)[1], api.GetRecipesTracked(true)[1], api.IsRecipeTracked(11, true))
        api.SetRecipeTracked(11, false, false)
        return J(a, b, #api.GetRecipesTracked(false), #events, events[3])
    end, FOREVER), "returned [11,24|Soup|false|recipe|nil|true|185|Cooking|10|11|24|false|0|3|TRACKED_RECIPE_UPDATE|11|false]")
end)

test("trade inventory: guild skill toggle is shared by both clients", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ tradeskill = { guildEnabled = true } })
            return J(C_TradeSkillUI.IsGuildTradeSkillsEnabled())
        end, toc), "returned [true]")
    end
end)

test("trade inventory: mirrored inventory filters, cooldown and duplicate materials", function()
    T.eq(ok(9, function(ctx)
        local t = C_TradeSkillUI
        ctx.character({ bags = { [0] = { slots = { { id = 300, count = 7 }, { id = 300, count = 20, locked = true } } } },
            tradeskill = { name = "Sewing", skillLine = 1, invSlots = { "Feet", "Back" }, recipes = {
                { recipeID = 10, learned = true, name = "Red Boots", invSlot = 1, item = 310, reagents = { { 300, 2 }, { 300, 1 } }, info = { sourceType = 1, firstCraft = true } },
                { recipeID = 12, learned = false, name = "Red cape", invSlot = 2, item = 312 },
                { recipeID = 14, learned = true, name = "Red cap", cooldown = 9, item = 314 },
            } } })
        t.SetOnlyShowMakeableRecipes(true)
        local a = J(t.GetCraftableCount(10), t.GetRecipeCooldown(14), table.concat(t.GetFilteredRecipeIDs(), ","))
        t.CraftRecipe(10, 1)
        t.SetOnlyShowMakeableRecipes(false)
        t.SetRecipeItemNameFilter("RED")
        t.SetShowUnlearned(false)
        t.SetRecipeSourceTypeFilter(1, true)
        local b = J(t.GetCraftableCount(10), table.concat(t.GetFilteredRecipeIDs(), ","), t.GetRecipeInfo(10).name)
        t.ClearRecipeSourceTypeFilter()
        t.SetShowUnlearned(true)
        t.SetInventorySlotFilter(1, true)
        t.SetRecipeFavorite(12, true)
        return J(a, b, t.IsRecipeFavorite(12), t.GetFilterableInventorySlotName(1), table.concat(t.GetFilteredRecipeIDs(), ","))
    end, FOREVER), "returned [2|9|10|1|14|Red Boots|true|Feet|12,14]")
end)

test("trade inventory: quality metadata, skill line and order operation snapshots are independent", function()
    T.eq(ok(9, function(ctx)
        local t = C_TradeSkillUI
        ctx.character({ professions = { prof1 = { name = "Sewing", skillLine = 10, rank = 55, profession = 2, slots = { 20, 21 } } },
            tradeskill = { name = "Fancy Sewing", skillLine = 11, parentSkillLine = 10, rank = 2, learned = true, recipes = {
                { recipeID = 42, name = "Scarf", learned = true, item = 500, skillLineAbilityID = 15, operationInfo = { baseSkill = 32 },
                    orderOperations = { [73] = { baseSkill = 72 } }, qualityItems = { 501, 502 }, qualityInfo = { { quality = 1 }, { quality = 2 } },
                    reagents = { { id = 601, qualityInfo = { quality = 3 } } } } } } })
        local q = t.GetRecipeQualityItemIDs(42)
        q[1] = 3
        local state = t.GetCraftingOperationInfoForOrder(42, {}, 73)
        state.baseSkill = 0
        return J(t.GetBaseProfessionInfo().professionName, t.GetChildProfessionInfo().professionID,
            t.GetProfessionByInventorySlot(21), t.GetRecipeInfoForSkillLineAbility(15).recipeID,
            t.GetItemCraftedQualityByItemInfo("item:502"), t.GetItemReagentQualityByItemInfo(601),
            t.GetRecipeOutputItemData(42, nil, nil, 1).itemID, t.GetCraftingOperationInfo(42).baseSkill,
            t.GetCraftingOperationInfoForOrder(42, {}, 73).baseSkill, t.GetCraftingOperationInfoForOrder(42, {}, 74) == nil)
    end, FOREVER), "returned [Sewing|11|2|42|2|3|501|32|72|true]")
end)

test("trade inventory: live targets and original recipe GUIDs remain slot scoped", function()
    T.eq(ok(9, function(ctx)
        local t = C_TradeSkillUI
        ctx.character({ equipment = { [4] = { id = 444, originalRecipeID = 22, canStoreEnchant = true } },
            bags = { [0] = { slots = { { id = 555, count = 3 } } } },
            tradeskill = { name = "Enchant", recipes = { { recipeID = 22, learned = true, skillLineAbilityID = 8,
                enchantItems = { 444 }, recraftItems = { 444 }, salvageItems = { 555 } } } } })
        local it = t.GetCraftingTargetItems({ 555 })[1]
        local guid = t.GetRecraftItems(22)[1]
        local ok = t.IsEnchantTargetValid(22, guid)
        local recraft = t.RecraftRecipe(guid, {}, {})
        local a = J(it.itemID, it.quantity, C_Item.GetItemIDByGUID(it.itemGUID), t.IsRecraftItemEquipped(guid),
            t.CanStoreEnchantInItem(guid), ok, recraft, t.GetOriginalCraftRecipeID(guid))
        ctx.character({ equipment = {} })
        return J(a, #t.GetRecraftItems(22), t.IsRecraftItemEquipped(guid))
    end, FOREVER), "returned [555|3|555|true|true|true|true|22|8|0|false]")
end)

test("trade inventory: profession line selection, categories and repeat reset", function()
    T.eq(ok(9, function(ctx)
        local t = C_TradeSkillUI
        ctx.character({ tradeskill = { name = "Forge", skillLine = 11, remainingRecasts = 2,
            categories = { { categoryID = 1, name = "A" }, { categoryID = 3, parentCategoryID = 1, name = "B" } },
            recipes = { { recipeID = 5, info = { categoryID = 3 } } } } })
        t.SetRecipeCategoryFilter(3, true)
        local a = J(t.GetCategories(), t.GetSubCategories(1), t.GetCategoryInfo(3).name,
            #t.GetFilteredRecipeIDs(), t.GetRemainingRecasts(), t.IsRecipeRepeating())
        t.ClearRecipeCategoryFilter()
        t.StopRecipeRepeat()
        local n = #t.GetFilteredRecipeIDs()
        t.CloseTradeSkill()
        return J(a, n, t.IsRecipeRepeating(), t.IsTradeSkillReady())
    end, FOREVER), "returned [1|3|B|0|2|true|1|false|false]")
end)

test("social queries: guild roster permissions, guild party and bank follow membership", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ guild = { name = "Guild", motd = "Welcome", canSpeak = true, canInvite = false,
                members = { { name = "One", online = true }, { name = "Two" } },
                party = { present = 3, required = 3, xpMultiplier = 1.5 },
                bank = { money = 300, withdrawLimit = 50, canRepair = true, canWithdraw = true, tabs = { { name = "A" }, { name = "B" } } } } })
            SetGuildRosterShowOffline(true)
            SetCurrentGuildBankTab(2)
            local before = J(C_GuildInfo.GetMOTD(), GetGuildRosterMOTD(), C_GuildInfo.CanSpeakInGuildChat(), CanGuildInvite(),
                GetGuildRosterShowOffline(), GetCurrentGuildBankTab(), GetGuildBankWithdrawMoney(), CanGuildBankRepair(), CanWithdrawGuildBankMoney(), InGuildParty())
            SetGuildRosterShowOffline(false)
            local total, online = GetNumGuildMembers()
            local after = J(GetGuildRosterShowOffline(), total, online)
            ctx.character({ guild = false })
            return before, after, CanGuildBankRepair(), C_GuildInfo.CanSpeakInGuildChat(), GetGuildRosterMOTD()
        end, client), "returned [Welcome|Welcome|true|false|true|2|50|true|true|true|3|3|1.5, false|2|1, false, false, ]")
    end
end)

test("guild actions: guild info reports the guild in system chat", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local messages = W.watch("CHAT_MSG_SYSTEM")
            SlashCmdList.GUILD_INFO("")
            T.eq(#messages, 0)
            assert(not pcall(ctx.character, { guild = { name = "Bad", creationDate = { 13, 1, 2020 }, accountCount = -1 } }))
            ctx.character({ guild = { name = "Old fixture" } })
            SlashCmdList.GUILD_INFO("")
            T.eq(#messages, 1)
            T.eq(messages[1]:match("^CHAT_MSG_SYSTEM|([^|]*)"), "Guild: Old fixture")
            ctx.character({ guild = { name = "Guild", creationDate = { 1, 2, 2024 }, accountCount = 1,
                members = { { name = "One" }, { name = "Two" } } } })
            SlashCmdList.GUILD_INFO("")
            T.eq(#messages, 3)
            return messages[2]:match("^CHAT_MSG_SYSTEM|([^|]*)"), messages[3]:match("^CHAT_MSG_SYSTEM|([^|]*)")
        end, client), "returned [Guild: Guild, Guild created 1-2-2024, 2 players, 1 accounts]")
    end
end)

test("guild queries: rank changes and bonus deposits use guild state", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local enabled = C_GuildBank.IsGuildBankEnabled()
            if enabled then T.eq(GetGuildBankBonusDepositMoney(), 0) end
            ctx.character({ guild = {
                name = "Guild", rankIndex = 1, canPromote = true, canDemote = true,
                ranks = { "Leader", "Officer", "Veteran", "Member", "Initiate" },
                members = {
                    { name = "Officer", rankIndex = 1, isSelf = true },
                    { name = "Veteran", rankIndex = 2 },
                    { name = "Member", rankIndex = 3 },
                    { name = "Initiate", rankIndex = 4 },
                },
                bank = enabled and { money = 1000, bonusDepositMoney = 250 } or nil,
            } })
            T.eq(GetPromotionRank(1), nil)
            T.eq(GetPromotionRank(2), nil)
            T.eq(GetPromotionRank(3), 2)
            T.eq(GetDemotionRank(3), 4)
            T.eq(GetDemotionRank(4), nil)
            T.eq(GetDemotionRank(99), nil)
            if enabled then T.eq(GetGuildBankBonusDepositMoney(), 250) end
            GuildPromote("Member")
            T.eq(GetPromotionRank(3), nil)
            T.eq(GetDemotionRank(3), 3)
            ctx.character({ guild = false })
            return not enabled or GetGuildBankBonusDepositMoney() == 0
        end, client), "returned [true]")
    end
end)

test("guild actions: impeach confirms and transfers the guild master rank", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ guild = { name = "Guild", rank = "Officer", rankIndex = 1, canReplaceMaster = true,
                ranks = { "Guild Master", "Officer", "Member" },
                members = { { name = "Old", rankIndex = 0 }, { name = "New", rankIndex = 1, isSelf = true } } } })
            local events = W.watch("GUILD_ROSTER_UPDATE")
            StaticPopup_Show("GUILD_IMPEACH"):GetButton2():Click()
            T.eq(IsGuildLeader(), false)
            StaticPopup_Show("GUILD_IMPEACH"):GetButton1():Click()
            T.eq(IsGuildLeader(), true)
            ReplaceGuildMaster()
            T.same(events, { "GUILD_ROSTER_UPDATE|false" })
            local _, previousRank = GetGuildRosterInfo(1)
            local _, currentRank = GetGuildRosterInfo(2)
            local _, playerRank = GetGuildInfo("player")
            return IsGuildLeader(), CanReplaceGuildMaster(), previousRank, currentRank, playerRank
        end, client), "returned [true, false, Member, Guild Master, Guild Master]")
    end
end)

test("social queries: friend notes, who list snapshots and reset", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ social = { friends = { { name = "One", guid = "Player-1" }, { name = "Two" } },
                who = { { fullName = "One", level = 42 } }, totalWho = 6 } })
            local row = C_FriendList.GetWhoInfo(1)
            row.level = 0
            local count, total = C_FriendList.GetNumWhoResults()
            local got = watch("FRIENDLIST_UPDATE")
            local changed = C_FriendList.SetFriendNotes("One", "note")
            local missing = C_FriendList.SetFriendNotes("Missing", "bad")
            local before = J(count, total, C_FriendList.GetWhoInfo(1).level, C_FriendList.GetWhoInfo(2), changed, missing,
                C_FriendList.GetFriendInfoByIndex(1).notes, C_FriendList.GetFriendInfo("Two").notes, #got)
            ctx.character({ social = false })
            return before, C_FriendList.GetNumWhoResults()
        end, client), "returned [1|6|42|nil|true|false|note|nil|1, 0, 0]")
    end
end)

for _,toc in ipairs({ERA,FOREVER}) do
    test("bnet transitions: "..toc.." match account IDs across reordering and reconnect", function()
        T.eq(ok(9, function(ctx)
            local events = watch("BN_FRIEND_ACCOUNT_ONLINE", "BN_FRIEND_ACCOUNT_OFFLINE",
                "BN_FRIEND_INVITE_LIST_INITIALIZED", "BN_FRIEND_INVITE_ADDED")
            local s = { connected = true, invites = {}, bnet = {
                { bnetAccountID = 41 }, { bnetAccountID = 52, online = true } } }
            ctx.character({ social = s })
            s.bnet[1], s.bnet[2] = s.bnet[2], s.bnet[1]
            ctx.character({ social = s })
            s.bnet[2].games = { { isOnline = true } }
            s.invites[1] = { inviteID = 7, bnetAccountID = 33 }
            ctx.character({ social = s })
            ctx.character({ social = s })
            s.bnet[2].online = false
            ctx.character({ social = s })
            s.connected = false
            ctx.character({ social = s })
            s.connected, s.bnet[2].online = true, true
            ctx.character({ social = s })
            return table.concat(events, ",")
        end, toc), "returned [BN_FRIEND_INVITE_LIST_INITIALIZED|0,BN_FRIEND_ACCOUNT_ONLINE|41|false,"
            .. "BN_FRIEND_INVITE_ADDED|33,BN_FRIEND_ACCOUNT_OFFLINE|41|false,BN_FRIEND_INVITE_LIST_INITIALIZED|1]")
    end)
    test("bnet friends: "..toc.." selection follows accounts and favorites update totals",function()
        T.eq(ok(9,function(ctx)
            ctx.character({social={connected=true,featuresEnabled=true,bnet={{bnetAccountID=41},
                {bnetAccountID=52,accountName="Scout",online=true,games={{playerGuid="G",characterName="Scout"}}}}}})
            ctx.state({account={raf={enabled=true,linked={[toc==ERA and "Scout" or "G"]=true},summonDuration=10}}})
            local events=watch("BN_FRIEND_INFO_CHANGED")
            BNSetSelectedFriend(52)
            local invalid=BNGetSelectedFriend()
            BNSetSelectedFriend(2)
            BNSetFriendFavoriteFlag(2,true)
            BNSetFriendFavoriteFlag(52,true)
            BNSetFriendFavoriteFlag(52,true)
            BNSetCustomMessage("Ready")
            BNSummonFriendByIndex(52)
            local idle=select(3,C_RecruitAFriend.GetSummonFriendCooldown())
            BNSummonFriendByIndex(2)
            local first=J(BNFeaturesEnabledAndConnected(),invalid,BNGetSelectedFriend(),BNIsFriend(2),BNIsFriend(52),
                BNGetDisplayName(52),BNGetDisplayName(2),events[1],(select(4,BNGetInfo())),idle,
                (select(3,C_RecruitAFriend.GetSummonFriendCooldown())),BNGetNumFriends())
            BNRemoveFriend(41)
            BNSetFriendFavoriteFlag(52,false)
            local second=J(BNGetSelectedFriend(),#events,BNGetNumFriends())
            ctx.character({social={connected=true}})
            return J(first,second,BNGetSelectedFriend(),BNFeaturesEnabledAndConnected())
        end,toc),"returned [true|0|2|false|true|Scout|nil|BN_FRIEND_INFO_CHANGED|2|Ready|false|true|2|1|1|1|1|2|1|1|0|0|0|false]")
    end)
    test("bnet friends: "..toc.." invite IDs, verification and disconnected sends",function()
        T.eq(ok(9,function(ctx)
            ctx.character({social={connected=true,invites={{inviteID=33,accountName="Scout",bnetAccountID=41},
                {inviteID=45,bnetAccountID=52}}}})
            local removed=watch("BN_FRIEND_INVITE_REMOVED")
            BNDeclineFriendInvite(1)
            BNAcceptFriendInvite(33)
            BNAcceptFriendInvite(33)
            local nextID=BNGetFriendInviteInfo(1)
            BNDeclineFriendInvite(45)
            BNSendFriendInvite("Scout#4","Hello")
            BNSendFriendInviteByID(88)
            BNCheckBattleTagInviteToGuildMember("Mage-Realm")
            BNSendVerifiedBattleTagInvite()
            BNSendVerifiedBattleTagInvite()
            BNCheckBattleTagInviteToUnit("player")
            BNSendVerifiedBattleTagInvite()
            BNSendFriendInvite("a@example.com")
            BNSendFriendInviteByID(41)
            local sent=ctx.character().social.sentInvites
            local result=J(#removed,nextID,BNGetNumFriendInvites(),BNIsFriend(41),BNIsFriend(52),#sent,
                sent[1].name,sent[1].note,sent[2].bnetAccountID,sent[3].name,sent[4].guid==UnitGUID("player"),sent[5].friendLevel)
            ctx.character({social={connected=false,featuresEnabled=true}})
            BNSendFriendInvite("Offline#2")
            BNSendFriendInviteByID(5)
            BNCheckBattleTagInviteToGuildMember("Mage-Realm")
            BNCheckBattleTagInviteToUnit("missing")
            BNSendVerifiedBattleTagInvite()
            return J(result,BNFeaturesEnabledAndConnected(),ctx.character().social.sentInvites==nil,ctx.character().social.pendingInvite==nil)
        end,toc),"returned [2|45|0|true|false|5|Scout#4|Hello|88|Mage-Realm|true|2|false|true|true]")
    end)
end

test("social queries: Battle.net identity and account lookup stay separate from friend indices", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ social = { connected = true, featuresEnabled = true, invites = { {}, {} },
                self = { bnetAccountID = 15, battleTag = "Tester#123", isAFK = true, customMessage = "hello" },
                bnet = { { bnetAccountID = 42 }, { bnetAccountID = 21, games = { { gameAccountID = 101 } } } } } })
            local _, tag, _, msg, afk = BNGetInfo()
            local before = J(BNConnected(), BNFeaturesEnabled(), BNIsSelf(15), BNIsSelf(42), tag, msg, afk,
                BNGetFriendIndex(21), BNGetFriendIndex(101), BNGetNumFriendInvites())
            ctx.character({ social = false })
            return before, BNConnected(), BNIsSelf(15), (BNGetFriendIndex(21))
        end, client), "returned [true|true|true|false|Tester#123|hello|true|2|nil|2, false, false, nil]")
    end
end)

test("social queries: Era legacy friend and game account tuples preserve IDs and nil holes", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ social = { bnet = { { bnetAccountID = 42, accountName = "Friend", note = "hello",
            games = { { gameAccountID = 88, characterName = "Mage", isOnline = true },
                { gameAccountID = 99, characterName = "Druid", playerGuid = "Player-1", wowProjectID = 2 } } } } } })
        local id, name, _, _, toon, game, _, online = BNGetFriendInfo(1)
        local _, second, client = BNGetFriendGameAccountInfo(1, 2)
        return J(id, name, toon, game, online, (select(13, BNGetFriendInfoByID(42))), BNGetNumFriendGameAccounts(1),
            second, client, (select(16, BNGetFriendGameAccountInfo(1, 2))), (select(20, BNGetGameAccountInfo(99))),
            (select(21, BNGetGameAccountInfo(99))), BNGetFriendInfoByID(1), (BNGetGameAccountInfo(42)))
    end, ERA), "returned [42|Friend|Mage|88|true|hello|2|Druid|WoW|99|Player-1|2|nil|nil]")
end)

test("action bar state: numbered pages notify synchronously without moving the slots", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ actionbars = { [1] = { type = "spell", id = 133 }, [13] = { type = "spell", id = 17 } } })
            local frame, seen = CreateFrame("Frame"), {}
            frame:RegisterEvent("ACTIONBAR_PAGE_CHANGED")
            frame:SetScript("OnEvent", function(_, _, ...)
                seen[#seen + 1] = J(GetActionBarPage(), C_ActionBar.GetActionBarPage(), select("#", ...))
            end)
            local first = GetActionBarPage()
            C_ActionBar.SetActionBarPage(2)
            C_ActionBar.SetActionBarPage(2)
            C_ActionBar.SetActionBarPage(0)
            ChangeActionBarPage(NUM_ACTIONBAR_PAGES)
            return first, table.concat(seen, ","), C_ActionBar.GetSpell(1), C_ActionBar.GetSpell(13)
        end, client), "returned [1, 2|2|0,6|6|0, 133, 17]")
    end
end)

test("action bar state: special page indices and visibility follow the player", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local b = C_ActionBar
            ctx.character({ player = { vehicle = true, actionBar = { page = 3, bonusOffset = 2, bonusIndex = 8,
                extraIndex = 14, overrideIndex = 15, vehicleIndex = 16, tempShapeshiftIndex = 17, multiCastIndex = 18,
                override = true, extra = true, possess = true } } })
            local indices = J(b.GetActionBarPage(), GetBonusBarOffset(), b.GetBonusBarIndex(), GetExtraBarIndex(),
                b.GetOverrideBarIndex(), b.GetVehicleBarIndex(), b.GetTempShapeshiftBarIndex(), GetMultiCastBarIndex())
            local active = J(b.HasBonusActionBar(), b.HasExtraActionBar(), HasOverrideActionBar(), b.HasVehicleActionBar(),
                b.HasTempShapeshiftActionBar(), b.IsPossessBarVisible())
            ctx.character({ player = false })
            return indices, active, b.GetActionBarPage(), b.GetBonusBarOffset(), HasExtraActionBar(), b.HasOverrideActionBar(), b.HasVehicleActionBar()
        end, client), "returned [3|2|8|14|15|16|17|18, true|true|true|true|false|true, 1, 0, false, false, false]")
    end
end)

test("action bar state: slot flags and membership change with spell activity and equipment", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local b = C_ActionBar
            ctx.character({ active = { 78 }, equipment = { [16] = { id = 5001, maxStack = 1 } },
                actionbars = { [1] = { type = "spell", id = 78, attack = true }, [2] = { type = "spell", id = 75, autoRepeat = true },
                    [3] = { type = "item", id = 5001 }, [4] = { type = "item", id = 118, consumable = true, stackable = true } } })
            local before = J(b.IsAttackAction(1), IsCurrentAction(1), b.IsAutoRepeatAction(2), b.IsCurrentAction(2),
                b.IsOnBarOrSpecialBar(78), b.IsOnBarOrSpecialBar(5001), b.IsConsumableAction(3), IsStackableAction(3),
                b.IsConsumableAction(4), b.IsStackableAction(4))
            ctx.character({ active = false })
            local stopped = b.IsCurrentAction(1)
            ctx.character({ actionbars = false })
            return before, stopped, b.IsAttackAction(1), b.IsAutoRepeatAction(2), b.IsOnBarOrSpecialBar(78), b.IsStackableAction(4)
        end, client), "returned [true|true|true|false|true|false|false|false|true|true, false, false, false, false, false]")
    end
end)

test("action bar state: visibility changes wait for the server mirror", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ player = { actionBar = { toggles = { true, false, true, false, true, false, true } } } })
            SetActionBarToggles(false, true, false, true, false, true, false)
            local before = J(GetActionBarToggles())
            ctx.settle()
            return before, J(GetActionBarToggles())
        end, client, { delayedServer = true }), "returned [true|false|true|false|true|false|true, false|true|false|true|false|true|false]")
    end
end)

test("action bar state: start and stop attack update existing attack slots", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ target = { name = "Friend" }, mouseover = { name = "Enemy", hostile = true },
                focus = { name = "Dead", hostile = true, dead = true }, active = { 75 },
                actionbars = { [1] = { type = "spell", id = 6603, attack = true },
                    [2] = { type = "spell", id = 75, autoRepeat = true } } })
            local button, events = CreateFrame("CheckButton"), {}
            C_ActionBar.RegisterActionUIButton(button, 1, CreateFrame("Cooldown"))
            button:RegisterEvent("ACTIONBAR_UPDATE_STATE")
            local function status()
                return J(C_ActionBar.IsCurrentAction(1), C_Spell.IsCurrentSpell(6603), button:GetChecked() == true)
            end
            button:SetScript("OnEvent", function() events[#events + 1] = status() end)
            StartAttack()
            StartAttack("focus")
            StartAttack("missing")
            StopAttack()
            local before = status()
            StartAttack("mouseover")
            StartAttack("mouseover")
            local during = status()
            StopAttack()
            StopAttack()
            local after = status()
            ctx.character({ target = { name = "Bandit", hostile = true } })
            StartAttack("Ban", true)
            local exact = status()
            StartAttack("Ban")
            local partial = status()
            StopAttack()
            StartAttack("")
            return before, during, after, exact, partial, status(), C_ActionBar.IsCurrentAction(2), table.concat(events, ",")
        end, client), "returned [false|false|false, true|true|true, false|false|false, false|false|false, true|true|true, true|true|true, true, true|true|true,false|false|false,true|true|true,false|false|false,true|true|true]")
    end
end)

test("action bar state: pet autocast follows its pet action even on a different bar slot", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ pet = { name = "Pet", actions = { { name = "Attack", attack = true, usable = false },
                { name = "Growl", autoCastAllowed = true, spellID = 2649 } } },
                actionbars = { [7] = { type = "spell", id = 2649, petSlot = 2 }, [8] = { type = "spell", id = 133 } } })
            local b = C_ActionBar
            local before = J(GetPetActionsUsable(), GetPetActionSlotUsable(1), GetPetActionSlotUsable(2), IsPetAttackAction(1),
                b.IsAutoCastPetAction(7), b.GetActionAutocast(7))
            b.ToggleAutoCastPetAction(7)
            b.ToggleAutoCastPetAction(8)
            local enabled = J(b.IsEnabledAutoCastPetAction(7), b.IsEnabledAutoCastPetAction(8), (select(6, GetPetActionInfo(2))), GetActionAutocast(7))
            ctx.character({ pet = false })
            return before, enabled, GetPetActionsUsable(), b.GetActionAutocast(7)
        end, client), "returned [true|false|true|true|true|true|false, true|false|true|true|true, false, false, false]")
    end
end)

test("challenge queries: history filters combine without mutating stored runs", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local m = C_MythicPlus
            ctx.character({ challenge = { season = 10, mythicPlusActive = true, currentAffixes = { { id = 9, seasonID = 10 } },
                history = { { level = 4, season = 10, thisWeek = true, completed = true },
                    { level = 5, season = 10, thisWeek = true, completed = false },
                    { level = 7, season = 10, thisWeek = false, completed = true },
                    { level = 8, season = 9, thisWeek = false, completed = true } } } })
            local runs = m.GetRunHistory()
            runs[1].level = 99
            m.GetCurrentAffixes()[1].id = 0
            local before = J(m.IsMythicPlusActive(), m.GetCurrentSeason(), m.GetCurrentAffixes()[1].id, #runs,
                m.GetRunHistory()[1].level, #m.GetRunHistory(false, true), #m.GetRunHistory(true), #m.GetRunHistory(true, true),
                #m.GetRunHistory(true, false, true), #m.GetRunHistory(true, true, true))
            ctx.state({ challenge = false })
            return before, m.IsMythicPlusActive(), #m.GetRunHistory(), select("#", m.GetCurrentAffixes())
        end, client), "returned [true|10|9|1|4|2|3|4|2|3, false, 0, 0]")
    end
end)

test("challenge queries: per-map ratings, completion, leaderboard updates and owned instance IDs", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local m, c = C_MythicPlus, C_ChallengeMode
            ctx.state({ keystone = { mapID = 375, level = 12 }, challenge = { maps = { [375] = { mapID = 2290,
                affixScores = { { name = "Tyrannical", score = 110 } }, bestOverallScore = 211,
                inTime = { level = 9 }, overtime = { level = 10 } } }, completion = { mapChallengeModeID = 375, level = 9 },
                mapScores = { { mapChallengeModeID = 375, dungeonScore = 211 } }, guildLeaders = { { name = "Tester", keystoneLevel = 12 } } } })
            local got = watch("CHALLENGE_MODE_MAPS_UPDATE", "CHALLENGE_MODE_LEADERS_UPDATE", "MYTHIC_PLUS_CURRENT_AFFIX_UPDATE")
            m.RequestMapInfo()
            c.RequestLeaders(375)
            m.RequestCurrentAffixes()
            ctx.advance(0)
            local a, b = m.GetSeasonBestForMap(375)
            local scores, overall = m.GetSeasonBestAffixScoreInfoForMap(375)
            a.level = 42
            c.GetGuildLeaders()[1].name = "changed"
            c.GetChallengeCompletionInfo().level = 42
            local before = J(m.GetOwnedKeystoneMapID(), m.GetOwnedKeystoneChallengeMapID(), c.GetChallengeCompletionInfo().level,
                m.GetSeasonBestForMap(375).level, b.level, scores[1].score, overall, c.GetGuildLeaders()[1].name,
                c.GetMapScoreInfo()[1].dungeonScore, select("#", m.GetSeasonBestForMap(379)), select("#", m.GetSeasonBestAffixScoreInfoForMap(379)))
            ctx.state({ keystone = false })
            return before, select("#", m.GetOwnedKeystoneMapID()), table.concat(got, ",")
        end, client), "returned [2290|375|9|9|10|110|211|Tester|211|2|0, 0, CHALLENGE_MODE_MAPS_UPDATE,CHALLENGE_MODE_LEADERS_UPDATE,MYTHIC_PLUS_CURRENT_AFFIX_UPDATE]")
    end
end)

test("challenge queries: Forever slot removal, map eligibility, launch and reset share state", function()
    T.eq(ok(9, function(ctx)
        local c = C_ChallengeMode
        ctx.character({ instance = { instanceID = 2290 }, bags = { [0] = { slots = { [1] = 180653, [2] = 118 } } } })
        ctx.state({ keystone = { itemID = 180653, mapID = 375, level = 12, affixes = { 9 } },
            challenge = { maps = { [375] = { mapID = 2290 } }, modifiers = { [12] = { damage = 25, health = 20 } } } })
        local got = watch("CHALLENGE_MODE_START", "CHALLENGE_MODE_RESET")
        local loc = ItemLocation:CreateFromBagAndSlot(0, 1)
        local before = J(c.CanUseKeystoneInCurrentMap(loc), c.CanUseKeystoneInCurrentMap(ItemLocation:CreateFromBagAndSlot(0, 2)),
            c.StartChallengeMode(), c.RemoveKeystone(), c.GetPowerLevelDamageHealthMod(12))
        c.SlotKeystone()
        local removed = c.RemoveKeystone()
        c.SlotKeystone()
        c.ClearKeystone()
        local cleared = not c.HasSlottedKeystone()
        c.SlotKeystone()
        local started = c.StartChallengeMode()
        ctx.advance(0)
        local mid = J(removed, cleared, started, c.StartChallengeMode(), c.HasSlottedKeystone(), c.GetActiveChallengeMapID(),
            c.CanUseKeystoneInCurrentMap(loc), c.GetDeathCount())
        c.Reset()
        c.Reset()
        ctx.advance(0)
        ctx.character({ instance = { instanceID = 1234 } })
        return before, mid, c.IsChallengeModeActive(), c.CanUseKeystoneInCurrentMap(loc), table.concat(got, ",")
    end, FOREVER), "returned [true|false|false|false|25|20, true|true|true|false|false|375|false|0|0, false, false, CHALLENGE_MODE_START|375,CHALLENGE_MODE_RESET|375]")
end)

test("challenge queries: replacing the owned key invalidates an old slot", function()
    T.eq(ok(9, function(ctx)
        local c = C_ChallengeMode
        ctx.state({ keystone = { mapID = 375, level = 5 } })
        c.SlotKeystone()
        ctx.state({ keystone = { mapID = 376, level = 6 } })
        return c.HasSlottedKeystone(), c.StartChallengeMode(), C_MythicPlus.GetOwnedKeystoneChallengeMapID()
    end, FOREVER), "returned [false, false, 376]")
end)

test("challenge queries: separate score thresholds, power levels and map times", function()
    T.eq(ok(9, function(ctx)
        ctx.state({ challenge = { active = { mapID = 375, deaths = 3, timeLost = 15 },
            scoreColors = { { 500, 0, 1, 0 } }, levelColors = { { 4, 0, 1, 0 }, { 2, 1, 0, 0 } }, dungeonColors = { { 100, 0, 0, 1 } } } })
        local c = C_ChallengeMode
        return J(c.GetDungeonScoreRarityColor(600).g, c.GetKeystoneLevelRarityColor(5).g, c.GetKeystoneLevelRarityColor(3).r,
            c.GetSpecificDungeonScoreRarityColor(100).b, select("#", c.GetPowerLevelDamageHealthMod(99)), c.GetDeathCount())
    end, FOREVER), "returned [1|1|1|1|0|3|15]")
    T.eq(ok(9, function(ctx)
        ctx.state({ challenge = { maps = { [2] = { times = { 30, 20, 10 } } } } })
        local times = C_ChallengeMode.GetChallengeModeMapTimes(2)
        times[1] = 0
        return table.concat(C_ChallengeMode.GetChallengeModeMapTimes(2), ",")
    end, ERA), "returned [30,20,10]")
end)

test("spell queries: filtered aura IDs and application counts track replacement", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ auras = { player = {
            { name = "Curse", instanceID = 4, harmful = true },
            { name = "Guard", instanceID = 8, source = "player", count = 1 },
            { name = "Ward", instanceID = 10, source = "player", count = 5 },
        } } })
        local a = C_UnitAuras
        local ids = a.GetUnitAuraInstanceIDs("player", "HELPFUL|PLAYER", 1)
        local before = J(#ids, ids[1], a.GetAuraApplicationDisplayCount("player", 8),
            a.GetAuraApplicationDisplayCount("player", 10, 2, 5), a.GetAuraApplicationDisplayCount("player", 10, 2, 4))
        ctx.character({ auras = false })
        return J(before, #a.GetUnitAuraInstanceIDs("player", "HELPFUL"), a.GetAuraDataByAuraInstanceID("player", 10) == nil)
    end, FOREVER), "returned [1|8||5|*|0|true]")
end)

test("spell queries: aura durations use the matching unit and explicit refresh prediction", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ player = { wantsAlteredForm = true }, spellbook = { tabs = { { spells = {
            { id = 100, privateAura = true, cooldownAuraID = 101, baseDuration = 8 } } } } },
            auras = { player = { { name = "Guard", spellId = 100, instanceID = 12, duration = 9, refreshDuration = 10 } } } })
        local a = C_UnitAuras
        return J(a.AuraIsPrivate(100), a.AuraIsPrivate(101), a.GetCooldownAuraBySpellID(100), a.WantsAlteredForm("player"),
            a.GetAuraBaseDuration("player", 12), a.GetRefreshExtendedDuration("player", 12), a.GetAuraBaseDuration("target", 12) == nil)
    end, FOREVER), "returned [true|false|101|true|8|10|true]")
end)

test("spell queries: override lookup distinguishes no replacement from identity", function()
    charError({ spellbook = { tabs = {}, overrides = { [1] = 3, [2] = 3 } } }, "one base spell ID")
    T.eq(ok(9, function(ctx)
        ctx.character({ spellbook = { tabs = {}, overrides = { [78] = 100 } } })
        return J(FindBaseSpellByID(100), FindSpellOverrideByID(78))
    end, ERA), "returned [78|100]")
    T.eq(ok(9, function(ctx)
        ctx.character({ spellbook = { overrides = { [78] = 100 }, tabs = { { spells = { 78, 100 } } } } })
        local b = C_SpellBook
        local before = J(C_Spell.GetBaseSpell(100), C_Spell.GetOverrideSpell(78), b.FindBaseSpellByID(100), b.FindSpellOverrideByID(78))
        ctx.character({ spellbook = false })
        return J(before, C_Spell.GetBaseSpell(100), C_Spell.GetOverrideSpell(78), b.FindBaseSpellByID(100) == nil, b.FindSpellOverrideByID(78) == nil)
    end, FOREVER), "returned [78|100|78|100|100|78|true|true]")
end)

test("spell queries: book rank, passive and auto attack follow slot and bank", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ spellbook = { tabs = { { spells = { { id = 6603, autoAttack = true }, { id = 78, name = "Strike", rank = "Rank 1" } } },
            { spells = { { id = 284, name = "Strike", rank = "Rank 2" }, { id = 99, passive = true } } } } } })
        local b = C_SpellBook
        b.PickupSpellBookItem(2, 0)
        assert(CursorHasSpell())
        local before = J(b.IsSpellBookItemPassive(4, 0), b.IsAutoAttackSpellBookItem(1, 0), b.IsSpellBookItemLowRank(2, 0),
            b.IsSpellBookItemLowRank(3, 0), C_Spell.IsAutoAttackSpell(6603), J(GetCursorInfo()))
        ctx.character({ spellbook = { tabs = { { spells = { 6603, { id = 78, name = "Strike", rank = "Rank 1" } } } } } })
        return J(before, b.IsSpellBookItemLowRank(2, 0), b.IsSpellBookItemPassive(4, 0))
    end, FOREVER), "returned [true|true|true|false|true|spell|2|spell|78|false|false]")
end)

test("spell queries: display count, autocast and flags follow configured spells and charges", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ spellbook = { tabs = { { spells = {
            { id = 78, name = "Strike", consumable = true, useCount = 7, autoCastAllowed = true },
            { id = 100, pressHoldRelease = true } } } } },
            cooldowns = { spells = { [100] = { charges = { current = 2, max = 3 } } } } })
        local s = C_Spell
        return J(s.GetSpellDisplayCount(78, 6, "+"), s.GetSpellDisplayCount(78, 7), s.GetSpellDisplayCount(100),
            s.IsConsumableSpell("Strike"), s.IsPressHoldReleaseSpell(100), s.IsPressHoldReleaseSpell(78), J(s.GetSpellAutoCast(78)))
    end, FOREVER), "returned [+|7|2|true|true|false|true|false]")
end)

test("spell queries: loss of control tuple and duration both reset", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ cooldowns = { spells = { [78] = { lossOfControl = { start = 2, duration = 6 } } } } })
        local s = C_Spell
        local before = J(J(s.GetSpellLossOfControlCooldown(78)), s.GetSpellLossOfControlCooldownDuration(78):GetTotalDuration())
        ctx.character({ cooldowns = false })
        return J(before, J(s.GetSpellLossOfControlCooldown(78)), s.GetSpellLossOfControlCooldownDuration(78):GetTotalDuration())
    end, ERA), "returned [2|6|6|0|0|0]")
end)

-- Forever exposes the garrison namespace. The landing page uses garrison type IDs,
-- whereas mission lists use follower type IDs and can overlap during completion.
test("garrison queries: sites and follower equipment keep identities separate", function()
    T.eq(ok(9, function(ctx)
        local g = C_Garrison
        ctx.state({ garrison = { sites = { [2] = { buildings = { { buildingID = 15, plotID = 24 }, { plotID = 30 } } }, [3] = {} },
            followers = { { followerID = "0x100", garrFollowerID = 17, name = "Scout", level = 30 } },
            items = { ["0x100"] = { weaponItemID = 101, weaponItemLevel = 60, armorItemID = 202, armorItemLevel = 55 } } } })
        g.GetBuildings(2)[1].plotID = 99
        g.GetFollowerInfo(17).name = "changed"
        local before = J(g.HasGarrison(2), g.HasGarrison(3), g.HasGarrison(9), #g.GetBuildings(2), #g.GetBuildings(3), g.GetBuildings(2)[1].plotID,
            g.GetFollowerInfo("0x100").name, g.GetFollowerInfo(17).followerID, J(g.GetFollowerItems("0x100")))
        ctx.state({ garrison = false })
        return J(before, g.HasGarrison(2), #g.GetBuildings(2), g.GetFollowerInfo(17) == nil, g.GetFollowerItems("0x100") == nil)
    end, FOREVER), "returned [true|true|false|2|0|24|Scout|0x100|101|60|202|55|false|0|true|true]")
end)

test("garrison roster: follower and database identities, collection, caps, activation limits and healing", function()
    T.eq(ok(9, function(ctx)
        local g = C_Garrison
        ctx.state({ garrison = { followerTypes = { [1] = { softCap = 0, garrisonType = 2 } },
            activationsRemaining = { [2] = 1 }, dailyActivations = 2, followers = {
                { followerID = "a", garrFollowerID = 3, followerTypeID = 1, name = "Scout", level = 12, xp = 50, levelXP = 80,
                    classSpec = 7, className = "Ranger", portraitIconID = 33, iLevel = 55, health = 4, maxHealth = 12 },
                { garrFollowerID = 4, followerTypeID = 1, name = "Unknown", isCollected = false },
                { followerID = "b", followerTypeID = 2, isAutoTroop = true },
            } } })
        local list = g.GetFollowers(1)
        list[1].name = "mutated"
        local before = J(#list, #g.GetAutoTroops(2), g.GetNumFollowers(1), g.IsFollowerCollected(4), g.IsAboveFollowerSoftCap(1),
            g.GetFollowerNameByID(3), g.GetFollowerClassSpec("a"), g.GetFollowerPortraitIconIDByID(3), g.GetFollowerItemLevelAverage("a"),
            g.GetFollowerLevel("a"), g.GetFollowerXP("a"), g.GetFollowerLevelXP("a"), g.SearchForFollower("a", "RANG"))
        g.SetFollowerInactive("a", true)
        local inactive = g.GetNumActiveFollowers(1)
        g.SetFollowerInactive("a", false)
        g.SetFollowerInactive("a", true)
        g.SetFollowerInactive("a", false)
        g.SetFollowerFavorite("a", true)
        g.RenameFollower("a", "Runner")
        g.RushHealFollower("a")
        local f = g.GetFollowerInfo(3)
        g.RemoveFollower("a", true)
        return J(before, inactive, g.GetNumFollowerActivationsRemaining(2), f.isInactive, f.isFavorite, f.name, f.health,
            g.IsFollowerCollected(3), g.GetNumFollowers(1))
    end, FOREVER), "returned [2|1|1|false|true|Scout|7|33|55|12|50|80|true|0|0|true|true|Runner|12|false|0]")
end)

test("garrison roster: indexed abilities, counters, spell targeting and detached results", function()
    T.eq(ok(9, function(ctx)
        local g = C_Garrison
        ctx.state({ garrison = { abilities = {
            [11] = { name = "Ward", icon = 123, counter = { id = 2, name = "Curse", icon = 77, factor = 1 } },
            [12] = { name = "Gift", isTrait = true }, [13] = { name = "Tree", isSpecialization = true }, [14] = { name = "Block" },
        }, followers = { { followerID = "x", garrFollowerID = 1, followerTypeID = 3, abilities = { 11, 12, 13 },
            unlockables = { 14 }, recentTraits = { 12, 33 }, zoneSupportAbilities = { 55, 66 } } },
            followerSpell = { abilityID = 14, temporary = true, rerollAbilities = true } } })
        local a, future = g.GetFollowerAbilities("x")
        a[1].name = "changed"
        local before = J(#a, future[1].name, g.GetFollowerAbilityName(11), g.GetFollowerAbilityAtIndexByID(1, 1),
            g.GetFollowerTraitAtIndex("x", 1), g.GetFollowerSpecializationAtIndex("x", 1), g.GetNumFollowersForMechanic(3, 2),
            J(g.GetFollowerAbilityCounterMechanicInfo(11)), J(g.GetFollowerRecentlyGainedTraitIDs("x")), J(g.GetFollowerZoneSupportAbilities("x")),
            g.TargetSpellHasFollowerTemporaryAbility(), J(g.TargetSpellHasFollowerReroll()))
        g.CastSpellOnFollowerAbility("x", 99)
        local valid = g.CanSpellTargetFollowerIDWithAddAbility("x")
        g.CastSpellOnFollowerAbility("x", 11)
        return J(before, valid, g.GetFollowerAbilityAtIndex("x", 1), g.CanSpellTargetFollowerIDWithAddAbility("x"), g.GetNumFollowersForMechanic(3, 2))
    end, FOREVER), "returned [3|Block|Ward|11|12|13|1|2|Curse|77|1|12|33|55|66|true|true|true|false|true|14|false|0]")
end)

test("garrison roster: plot occupancy and mission reservations block conflicting assignments", function()
    T.eq(ok(9, function(ctx)
        local g = C_Garrison
        ctx.state({ garrison = { sites = { [2] = { buildings = { { plotID = 5, buildingID = 9 } } } },
            followers = { { followerID = "x", garrFollowerID = 1, followerTypeID = 3, name = "Smith", level = 4, quality = 2 },
                { followerID = "y", followerTypeID = 3 }, { followerID = "z", followerTypeID = 3 } },
            missions = { { missionID = 3, followers = { "z" } } } } })
        g.RemoveFollower("z", true)
        g.AssignFollowerToBuilding(5, "z")
        local possible = g.GetPossibleFollowersForBuilding(3, 5)
        g.AssignFollowerToBuilding(5, "x")
        g.AssignFollowerToBuilding(5, "y")
        local name, level, quality, id, db = g.GetFollowerInfoForBuilding(5)
        local assigned = g.GetFollowerInfo("x").plotID
        g.RemoveFollowerFromBuilding(5)
        return J(#possible, g.GetNumFollowers(3), name, level, quality, id, db, assigned, g.GetFollowerInfoForBuilding(5) == nil)
    end, FOREVER), "returned [2|3|Smith|4|2|x|1|5|true]")
end)

test("garrison roster: recruitment preferences, indexed hire, events, categories and reset", function()
    T.eq(ok(9, function(ctx)
        local g, got = C_Garrison, watch("GARRISON_RECRUITMENT_FOLLOWERS_GENERATED", "GARRISON_RECRUIT_FOLLOWER_RESULT",
            "GARRISON_RECRUITMENT_NPC_CLOSED", "GARRISON_FOLLOWER_CATEGORIES_UPDATED")
        ctx.state({ garrison = { abilities = { [12] = { name = "Tracker", isTrait = true, icon = 7, description = "Trail" } },
            recruiter = { traits = { 12 }, candidates = { { followerID = "x", garrFollowerID = 8, name = "Scout",
                followerTypeID = 1, abilities = { 12 } } } }, classSpecCategories = { { name = "Scout" } }, shipDeath = { 1, 2, 3, 4, 5, 6 } } })
        local out = { 1, 2 }
        g.GetRecruiterAbilityList(true, out)
        g.SetRecruitmentPreferences(0, 12)
        local before = J(#out, out[1].name, J(g.GetRecruitmentPreferences()), g.CanGenerateRecruits())
        g.GenerateRecruits(0, 12)
        local ready = J(#g.GetAvailableRecruits(), g.GetRecruitAbilities(1)[1].name, g.CanGenerateRecruits())
        g.RecruitFollower(2)
        g.RecruitFollower(1)
        g.CloseRecruitmentNPC()
        g.RequestClassSpecCategoryInfo()
        ctx.advance(0)
        local after = J(#got, g.GetFollowerNameByID(8), #g.GetAvailableRecruits(), g.GetClassSpecCategoryInfo()[1].name, J(g.GetShipDeathAnimInfo()))
        ctx.state({ garrison = false })
        return J(before, ready, after, #g.GetFollowers(1), g.CanGenerateRecruits())
    end, FOREVER), "returned [1|Tracker|false|Tracker|Trail|7|12|true|1|Tracker|false|4|Scout|0|Scout|1|2|3|4|5|6|0|false]")
end)

test("delves census: party eligibility and entrance selection use tier numbers", function()
    T.eq(ok(9, function(ctx)
        local c = C_DelvesUI
        ctx.state({ delves = { entrance = { mapID = 5, type = Enum.TieredEntranceType.Delve,
            tiers = { { tier = 3, unlocked = true, rewards = { { id = 20 } } },
                { tier = 4, unlocked = false, lockedReason = "Locked" } } },
            party = { [5] = { { playerName = "Friend", maxEligibleLevel = 2 } } },
            eligible = { player = true } } })
        local events = watch("PARTY_ELIGIBILITY_FOR_DELVE_TIERS_CHANGED", "WALK_IN_DATA_UPDATE")
        c.RequestPartyEligibilityForDelveTiers(7)
        c.RequestPartyEligibilityForDelveTiers(c.GetDelveEntranceMapID())
        local enabled, reason = c.IsDelveEntranceTierEnabled(4)
        c.SelectDelveEntranceTier(4)
        local before = J(enabled, reason, c.HasActiveDelve(), c.IsEligibleForActiveDelveRewards("player"))
        c.GetDelveEntranceTiers()[1].rewards[1].id = 99
        c.SelectDelveEntranceTier(3)
        c.SelectDelveEntranceTier(1)
        ctx.advance(0)
        return J(before, c.HasActiveDelve(), c.GetActiveDelveTier().rewards[1].id, c.IsEligibleForActiveDelveRewards("player"),
            c.IsEligibleForActiveDelveRewards("party1"), #events, events[1], events[2])
    end, FOREVER), "returned [false|Locked|false|false|true|20|true|false|2|PARTY_ELIGIBILITY_FOR_DELVE_TIERS_CHANGED|Friend|2|WALK_IN_DATA_UPDATE]")
end)

test("delves census: active party, current lair and world difficulty remain distinct", function()
    T.eq(ok(9, function(ctx)
        local c = C_DelvesUI
        ctx.state({ scenario = { delve = true } })
        local before = J(c.HasActiveDelve(), c.GetActiveDelveTier() == nil)
        ctx.state({ scenario = false, delves = { entrance = { type = Enum.TieredEntranceType.Lairs,
            tiers = { { tier = 8, unlocked = true, queueAsLFG = true } } } } })
        c.SelectDelveEntranceTier(8)
        local lair = J(c.HasActiveDelve(), c.HasActiveLair(), c.HasActiveLFGLair(), c.IsInLair())
        ctx.state({ delves = { entrance = { type = Enum.TieredEntranceType.WorldTier,
            tiers = { { tier = 2, unlocked = true } } } } })
        c.SelectDelveEntranceTier(2)
        return J(before, lair, c.GetWorldTierDifficultyForActivePlayer(), c.HasActiveLair())
    end, FOREVER), "returned [true|true|false|true|true|false|2|false]")
end)

test("delves census: companion roles, trees and optional player data", function()
    T.eq(ok(9, function(ctx)
        local c = C_DelvesUI
        ctx.state({ delves = { companionID = 2, companions = {
            [2] = { treeID = 21, roleNodeID = 12, roleSubtrees = { [0] = 14 }, curioNodes = { [1] = 17 } },
            [4] = { treeID = 41, pdeID = 15, roleNodeID = 18, creatureDisplayInfoID = 77 } } } })
        return J(c.GetCompanionInfoForActivePlayer(), c.GetTraitTreeForCompanion(), c.GetRoleNodeForCompanion(),
            c.GetRoleNodeForCompanion(4), c.GetRoleSubtreeForCompanion(0), c.GetCurioNodeForCompanion(1),
            c.GetCreatureDisplayInfoForCompanion(4), c.IsTraitTreeForCompanion(41), c.IsTraitTreeForCompanion(14),
            select("#", c.GetPlayerCompanionPDEID()), c.GetPlayerCompanionPDEID(4))
    end, FOREVER), "returned [2|21|12|18|14|17|77|true|false|0|15]")
end)

test("delves census: curio acknowledgements are scoped to the slot", function()
    T.eq(ok(9, function(ctx)
        local c = C_DelvesUI
        ctx.state({ delves = { rarities = { [61] = 3 }, curioLinks = { [11] = { [3] = "Rare" } } } })
        c.SaveSeenCuriosBySlotType(1, { 10 })
        c.SaveSeenCuriosBySlotType(1, { 11 })
        local ids = c.GetUnseenCuriosBySlotType(1, { 10, 11, 12 })
        return J(#ids, ids[1], #c.GetUnseenCuriosBySlotType(2, { 10, 11 }),
            c.GetCurioLink(11, c.GetCurioRarityByTraitCondAccountElementID(61)))
    end, FOREVER), "returned [1|12|2|Rare]")
end)

test("delves census: map filters and reward context preserve item variants", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ location = { maps = { [5] = { pois = { { areaPoiID = 1 }, { areaPoiID = 7, delve = true } } } } } })
        ctx.state({ delves = { season = 3, factionID = 7, affixSpellIDs = { 45 },
            previews = { [21] = { [3] = { link = "Low", quality = 1 }, [4] = { link = "High", quality = 4 } } } } })
        local c, ids = C_DelvesUI, C_AreaPoiInfo.GetDelvesForMap(5)
        return J(#ids, ids[1], #C_AreaPoiInfo.GetDelvesForMap(6), c.GetCurrentDelvesSeasonNumber(), c.GetDelvesFactionForSeason(),
            c.GetDelvesAffixSpellsForSeason()[1], C_Item.GetDelvePreviewItemLink(21, 3), C_Item.GetDelvePreviewItemQuality(21, 4))
    end, FOREVER), "returned [1|7|0|3|7|45|Low|4]")
end)

test("housing editor census: leaving the house clears selection and enables exterior mode", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local e, mode, result = C_HouseEditor, Enum.HouseEditorMode, Enum.HousingResult
            ctx.state({ housing = { enabled = true, inside = true, editorMode = mode.Layout,
                layout = { selectedRoomGUID = "R", rooms = { R = { roomID = 1 } } } } })
            C_Housing.LeaveHouse()
            return J(C_Housing.IsInsidePlot(), e.IsHouseEditorActive(), C_HousingLayout.GetSelectedRoom() == nil,
                e.GetHouseEditorModeAvailability(mode.Layout) == result.NotInsideHouse,
                e.ActivateHouseEditorMode(mode.ExteriorCustomization) == result.Success)
        end, toc), "returned [true|false|true|true|true]")
    end
end)

test("housing editor census: disabled service, legacy flag and mode transitions", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local e, mode, result = C_HouseEditor, Enum.HouseEditorMode, Enum.HousingResult
            local off = J(e.EnterHouseEditor() == result.ServiceNotAvailable, e.IsHouseEditorActive(), e.IsHouseEditorStatusAvailable())
            ctx.state({ flags = { houseEditor = true } })
            local legacy = e.IsHouseEditorActive()
            e.LeaveHouseEditor()
            ctx.state({ housing = { enabled = true, inside = true, modeResults = { [mode.ExpertDecor] = result.PermissionDenied } } })
            ctx.advance(0) -- Deliver the legacy editor exit before watching the next session.
            local events = watch("HOUSE_EDITOR_MODE_CHANGED")
            local a = J(e.EnterHouseEditor() == result.Success, e.IsHouseEditorModeActive(mode.BasicDecor),
                e.ActivateHouseEditorMode(mode.Layout) == result.Success, e.GetActiveHouseEditorMode() == mode.Layout,
                e.ActivateHouseEditorMode(mode.ExpertDecor) == result.PermissionDenied, e.IsHouseEditorModeActive(mode.Layout))
            e.LeaveHouseEditor()
            ctx.advance(0)
            return J(off, legacy, a, e.IsHouseEditorActive(), #events, events[3])
        end, toc), "returned [true|false|false|true|true|true|true|true|true|true|false|3|HOUSE_EDITOR_MODE_CHANGED|0]")
    end
end)

test("housing editor census: layout tracks occupied floors, selection and room cost separately", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local l = C_HousingLayout
            ctx.state({ housing = { enabled = true, inside = true, editorMode = Enum.HouseEditorMode.Layout,
                layout = { baseRoomGUID = "Base", budget = 12, viewedFloor = 0, selectedRoomGUID = "Top",
                    rooms = { Base = { roomID = 5, floor = 0, cost = 1 }, Top = { roomID = 6, floor = 1, cost = 4, hasStairs = true } } },
                decor = { D = { roomGUID = "Top" } } } })
            l.SetViewedFloor(1)
            l.SetViewedFloor(99)
            local a = J(l.GetNumFloors(), l.GetViewedFloor(), l.GetRoomPlacementBudget(), l.GetSpentPlacementBudget(),
                l.IsBaseRoom("Base"), l.GetSelectedRoom(), l.HasStairs(6), l.HasAnySelections())
            l.RemoveRoom("Base")
            l.RemoveRoom("Top")
            local b = J(l.AnyRoomsOnFloor(1), l.GetNumActiveRooms(), l.GetSpentPlacementBudget(), l.HasAnySelections(), ctx.state().housing.decor.D.stored)
            l.SelectFloorplan(7)
            local c = l.GetSelectedFloorplan()
            l.CancelActiveLayoutEditing()
            return J(a, b, c, l.HasSelectedFloorplan())
        end, toc), "returned [2|1|12|5|true|Top|true|true|false|1|1|false|true|7|false]")
    end
end)

test("housing editor census: room drag validates target and leaves doors linked", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local l = C_HousingLayout
            ctx.state({ housing = { enabled = true, inside = true, editorMode = Enum.HouseEditorMode.Layout, layout = {
                selectedRoomGUID = "Side", rooms = { Base = { roomID = 1, components = { [3] = {} } },
                    Side = { roomID = 2, components = { [1] = {} } } } } } })
            l.StartDrag()
            local a = J(l.IsDraggingRoom(), l.HasValidConnection("Base", 3, 2))
            l.MoveDraggedRoom(1, "Base", 4)
            l.MoveDraggedRoom(1, "Base", 3)
            local rooms = ctx.state().housing.layout.rooms
            return J(a, l.IsDraggingRoom(), l.HasValidConnection("Base", 3, 2), rooms.Base.components[3].connectedRoomGUID,
                rooms.Side.components[1].connectedRoomGUID)
        end, toc), "returned [true|true|false|false|Side|Base]")
    end
end)

test("housing editor census: exterior rejects locked options and separates detach from storage", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local e, action = C_HouseExterior, Enum.HousingFixtureDecorAction
            ctx.state({ housing = { enabled = true, inside = true, onPlot = true, editorMode = Enum.HouseEditorMode.ExteriorCustomization,
                exterior = { selectedPoint = 19, size = 2, sizeOptions = { { size = 2 }, { size = 3, isLocked = true }, { size = 4 } },
                    points = { [19] = { selectedFixtureID = 7, canSelectionBeRemoved = true,
                        fixtureOptions = { { fixtureID = 7 }, { fixtureID = 8 } } } } },
                decor = { A = { ownerHash = 19 }, B = { coreFixtureType = Enum.HousingFixtureType.Door } } } })
            e.GetSelectedFixturePointInfo().fixtureOptions[1].fixtureID = 9
            e.SetHouseExteriorSize(3, action.Store)
            local a = J(e.GetCurrentHouseExteriorSize(), e.IsAnyDecorAttachedToSelectedFixturePoint(), e.GetSelectedFixturePointInfo().fixtureOptions[1].fixtureID)
            e.SelectFixtureOption(8, action.Detach)
            local b = J(e.GetSelectedFixturePointInfo().selectedFixtureID, e.IsAnyDecorAttachedToSelectedFixturePoint(), e.IsAnyDecorAttachedToDoor())
            e.SetHouseExteriorSize(4, action.Store)
            e.SetExteriorDecorHidden(true)
            local decor = ctx.state().housing.decor
            return J(a, b, e.GetHouseExteriorSizeOptions().selectedSize, e.IsExteriorDecorHidden(), decor.A.stored == true, decor.B.stored)
        end, toc), "returned [2|true|7|8|false|true|4|true|false|true]")
    end
end)

test("housing editor census: Forever blueprint requests replace stale context and select a floorplan", function()
    T.eq(ok(9, function(ctx)
        local b, l = C_HousingBlueprint, C_HousingLayout
        ctx.state({ housing = { enabled = true, inside = true, houseGUID = "H", layout = {},
            blueprints = { groups = { { name = "Rooms", entries = {
                { blueprintID = 9, shareCode = "abc", name = "Hall", blueprintType = Enum.HousingBlueprintType.Room, roomID = 8 }
            } } }, contents = { abc = { contentGroups = {}, blockingRequirementFlags = 0 } } } } })
        local got = {}
        local f = CreateFrame("Frame")
        f:RegisterEvent("HOUSING_BLUEPRINT_CONTENTS_RECEIVED")
        f:RegisterEvent("HOUSING_BLUEPRINT_CONTENTS_FAILURE")
        f:SetScript("OnEvent", function(_, event, data) got[#got + 1] = type(data) == "table" and data.targetHouseGUID or event end)
        b.RequestBlueprintContents("missing")
        b.RequestBlueprintContentsForContext("abc", "Other")
        ctx.advance(0)
        b.StartImportRoomBlueprint("abc")
        local a = J(#got, got[1], b.GetBlueprintTypeForCode("abc") == Enum.HousingBlueprintType.Room, l.GetSelectedBlueprintFloorplan())
        b.RenameBlueprint(9, "Study")
        local name = ctx.state().housing.blueprints.groups[1].entries[1].name
        b.DeleteBlueprint(9)
        return J(a, name, #ctx.state().housing.blueprints.groups[1].entries, b.IsShareCodeValid("unknown"))
    end, FOREVER), "returned [1|Other|true|8|abc|Study|0|false]")
end)

test("mission census: assignment validates slot, type, capacity and follower availability", function()
    T.eq(ok(9, function(ctx)
        local g = C_Garrison
        ctx.state({ garrison = { atMissionNPC = true, followers = {
            { followerID = "a", garrFollowerID = 7, followerTypeID = 1 },
            { followerID = "b", followerTypeID = 1 }, { followerID = "c", followerTypeID = 2 },
            { followerID = "d", followerTypeID = 1, isInactive = true },
        }, missions = { { missionID = 8, followerTypeID = 1, numFollowers = 2, name = "Scout" },
            { missionID = 9, followerTypeID = 2 }, { missionID = 10, followerTypeID = 1, inProgress = true } } } })
        local rows = { {}, {}, {} }
        g.GetAvailableMissions(rows, 1)
        rows[1].name = "Other"
        local first = J(#rows, g.GetMissionName(8), g.GetFollowerTypeByMissionID(9), g.GetMissionMaxFollowers(8),
            g.AddFollowerToMission(8, "c"), g.AddFollowerToMission(8, "d"), g.AddFollowerToMission(10, "a"),
            g.AddFollowerToMission(8, "a", 0), g.AddFollowerToMission(8, "a", 1), g.AddFollowerToMission(8, "b", 0))
        g.RemoveFollowerFromMission(8, "a", 1)
        local second = J(g.GetNumFollowersOnMission(8), g.AreMissionFollowerRequirementsMet(8),
            g.AddFollowerToMission(8, "b", 1), g.AreMissionFollowerRequirementsMet(8), g.IsAtGarrisonMissionNPC())
        g.RemoveFollowerFromMission(8, "a", 0)
        g.CloseMissionNPC()
        return J(first, second, g.GetBasicMissionInfo(8).followers[1], g.IsAtGarrisonMissionNPC())
    end, FOREVER), "returned [1|Scout|2|2|false|false|false|true|false|false|1|false|true|true|true|b|false]")
end)

test("mission census: dispatch, expiry, completion and chest share one clock", function()
    T.eq(ok(9, function(ctx)
        local g = C_Garrison
        ctx.state({ garrison = { followers = { { followerID = "a", followerTypeID = 1 } }, missions = {
            { missionID = 7, followerTypeID = 1, numFollowers = 1, durationSeconds = 5, success = true, bonusRollSuccess = true },
        } } })
        local got = watch("GARRISON_MISSION_STARTED", "GARRISON_MISSION_FINISHED", "GARRISON_MISSION_BONUS_ROLL_COMPLETE")
        g.StartMission(7)
        local empty = #g.GetInProgressMissions(1)
        g.AddFollowerToMission(7, "a")
        g.StartMission(7)
        g.StartMission(7)
        ctx.advance(2)
        local during = J(#g.GetAvailableMissions(1), #g.GetInProgressMissions(1), g.GetFollowerMissionTimeLeftSeconds("a"),
            g.GetFollowerInfo("a").missionID, g.IsFollowerOnCompletedMission("a"))
        ctx.advance(3)
        local finished = J(g.IsFollowerOnCompletedMission("a"), #g.GetCompleteMissions(1))
        g.MarkMissionComplete(7)
        local chest = g.CanOpenMissionChest(7)
        g.MissionBonusRoll(7)
        g.MissionBonusRoll(7)
        ctx.advance(0)
        return J(empty, during, finished, chest, g.CanOpenMissionChest(7), #g.GetCompleteMissions(1),
            g.GetFollowerInfo("a").missionID == nil, #got, got[1], got[2], got[3])
    end, FOREVER), "returned [0|0|1|3|7|false|true|1|true|false|0|true|3|GARRISON_MISSION_STARTED|1|7|GARRISON_MISSION_FINISHED|1|7|GARRISON_MISSION_BONUS_ROLL_COMPLETE|7|true]")
end)

test("mission census: party modifiers and rewards are isolated from callers", function()
    T.eq(ok(9, function(ctx)
        local g = C_Garrison
        ctx.state({ garrison = { followers = { { followerID = "a", displayIDs = { { id = 55 } } } }, missions = {
            { missionID = 9, followerTypeID = 1, followers = { "a" }, durationSeconds = 45, baseCost = 20, cost = 10,
              successChance = 84, partyBuffs = { 2 }, xpBonus = 5, currencyMultipliers = { [3] = 2 }, goldMultiplier = 4,
              followerBias = { a = -1 }, rewards = { { itemID = 8 } }, environmentCountered = true,
              counters = { a = { [19] = 3 } }, deployment = { enemies = { { displayID = 88,
                  mechanics = { { mechanicID = 19 }, { mechanicID = 20 } } } } } },
        } } })
        local _, t, _, chance, buffs, _, xp, mult, gold = g.GetPartyMissionInfo(9)
        buffs[1], mult[3] = 5, 8
        g.GetMissionRewardInfo(9)[1].itemID = 2
        local allies, enemies = g.GetMissionDisplayIDs(9)
        return J(t, chance, xp, gold, g.GetPartyBuffs(9)[1], (select(8, g.GetPartyMissionInfo(9)))[3], g.GetMissionRewardInfo(9)[1].itemID,
            g.GetFollowerBiasForMission(9, "a"), g.IsEnvironmentCountered(9), g.IsMechanicFullyCountered(9, "a", 19, 3),
            g.IsMechanicFullyCountered(9, "a", 19, 4), g.GetMissionUncounteredMechanics(9)[1][1], allies[1][1].id, enemies[1], g.GetMissionCost(9))
    end, FOREVER), "returned [45|84|5|4|2|2|8|-1|true|true|false|20|55|88|20|10]")
end)

test("mission census: adventure targeting separates follower, spell and board indices", function()
    T.eq(ok(9, function(ctx)
        local g = C_Garrison
        ctx.state({ garrison = { followers = { { followerID = "a", garrFollowerID = 41, autoCombatStats = { attack = 72 },
            autoCombatSpells = { { autoCombatSpellID = 42, name = "Heal" } }, autoCombatAutoAttack = { autoCombatSpellID = 4 } } },
            missions = { { missionID = 17, followerTypeID = 123, boardState = { { targetIndex = 6 } },
                targeting = { [41] = { [0] = { { targetIndex = 1 } } } }, spellTargeting = { [42] = { [0] = { { targetIndex = 3 } } } },
                autoCombatResult = { winner = true, combatLog = {} } } } } })
        local spells, attack = g.GetFollowerAutoCombatSpells("a", 2)
        spells[1].name = "Modified"
        g.SetAutoCombatSpellFastForward(true)
        return J(g.HasAdventures(), g.GetFollowerAutoCombatStats(41).attack, g.GetCombatLogSpellInfo(42).name, attack.autoCombatSpellID,
            g.GetAutoMissionBoardState(17)[1].targetIndex, g.GetAutoMissionTargetingInfo(17, 41, 0)[1].targetIndex,
            g.GetAutoMissionTargetingInfoForSpell(17, 42, 0)[1].targetIndex, #g.GetAutoMissionTargetingInfoForSpell(17, 42, 1),
            g.RegenerateCombatLog(17), g.RegenerateCombatLog(18), ctx.state().garrison.fastForward)
    end, FOREVER), "returned [true|72|Heal|4|6|1|3|0|true|false|true]")
end)

test("garrison queries: both mission list signatures preserve overlap and replace stale rows", function()
    T.eq(ok(9, function(ctx)
        local g = C_Garrison
        ctx.state({ garrison = { missions = {
            { missionID = 1, followerTypeID = 1, inProgress = true },
            { missionID = 2, followerTypeID = 1, inProgress = true, canBeCompleted = true, followers = { "0x100" } },
            { missionID = 3, followerTypeID = 1, canBeCompleted = true },
            { missionID = 4, followerTypeID = 2, inProgress = true },
        } } })
        local active, complete = g.GetInProgressMissions(1), g.GetCompleteMissions(1)
        active[2].followers[1] = "changed"
        local before = J(#active, #complete, active[2].missionID, complete[1].missionID, complete[2].missionID, g.GetCompleteMissions(1)[1].followers[1])
        g.GetInProgressMissions(active, 2)
        local ship = J(#active, active[1].missionID)
        ctx.state({ garrison = false })
        g.GetInProgressMissions(active, 2)
        return J(before, ship, #active, #g.GetCompleteMissions(1))
    end, FOREVER), "returned [2|2|2|2|3|0x100|1|4|0|0]")
end)

test("site census: site and follower types stay distinct during upgrades", function()
    T.eq(ok(9, function(ctx)
        local g = C_Garrison
        ctx.character({ location = { mapID = 1411, x = .2, y = .3 } })
        ctx.state({ garrison = { visitAvailable = true, landingPageType = 2, sites = { [2] = {
            mapID = 1411, level = 1, mapTextureKit = "Hall", townHallX = .5, townHallY = .4,
            upgradeCost = 40, upgradeGold = 200, canUpgrade = true, plots = { { id = 7, size = 3 } } } },
            missions = { { missionID = 8, followerTypeID = 1, inProgress = true }, { missionID = 9, followerTypeID = 4, inProgress = true } } } })
        local got = watch("GARRISON_UPGRADEABLE_RESULT")
        g.RequestGarrisonUpgradeable(1)
        local before = J(J(g.GetGarrisonInfo(2)), g.IsOnGarrisonMap(), g.IsPlayerInGarrison(2), g.GetPlots(1)[1].id,
            g.GetLandingPageItems(2)[1].missionID, g.GetGarrisonUpgradeCost(1))
        g.UpgradeGarrison(1)
        g.UpgradeGarrison(1)
        g.SetUsingPartyGarrison(true)
        ctx.advance(0)
        return J(before, g.GetGarrisonInfo(2), g.CanUpgradeGarrison(), g.IsUsingPartyGarrison(), got[1])
    end, FOREVER), "returned [1|Hall|0.5|0.4|true|true|7|8|40|200|2|false|true|GARRISON_UPGRADEABLE_RESULT|true]")
end)

test("site census: plot compatibility, activation, upgrades and rollback use the owned building", function()
    T.eq(ok(9, function(ctx)
        local g = C_Garrison
        ctx.state({ garrison = { sites = { [2] = {
            plots = { { id = 1, size = 2 }, { id = 2, size = 2 }, { id = 3, size = 1 } },
            blueprints = { { buildingID = 11, size = 2, name = "Mill", rank = 1, buildTime = 4, upgrades = { 11, 12 } },
                { buildingID = 12, size = 2, name = "Mill II", rank = 2, buildTime = 8, currencyID = 10, currencyQty = 15 } }
        } } } })
        g.PlaceBuilding(3, 11)
        local invalid = #g.GetBuildings(2)
        g.PlaceBuilding(1, 11)
        ctx.advance(1)
        local before = J(invalid, #g.GetBuildingsForPlot(1), #g.GetPlotsForBuilding(11), g.GetBuildingTimeRemaining(1),
            select(6, g.GetOwnedBuildingInfoAbbrev(1)) == true, select(25, g.GetOwnedBuildingInfo(1)))
        ctx.advance(3)
        local ready = select(9, g.GetOwnedBuildingInfoAbbrev(1))
        g.SetBuildingActive(1)
        g.UpgradeBuilding(1)
        local upgrade = J(g.GetOwnedBuildingInfo(1), select(7, g.GetOwnedBuildingInfo(1)) == 10)
        g.CancelConstruction(1)
        g.SwapBuildings(1, 2)
        return J(before, ready, upgrade, g.GetOwnedBuildingInfo(1) == nil, g.GetOwnedBuildingInfo(2), g.GetBuildings(2)[1].plotID)
    end, FOREVER), "returned [0|2|2|3|true|false|true|12|true|true|11|2]")
end)

test("site census: shipments queue serially, consume fixture reagents and respect capacity", function()
    T.eq(ok(9, function(ctx)
        local g = C_Garrison
        ctx.state({ garrison = { shipmentContainerID = 31, shipments = {
            { containerID = 30, garrisonType = 3 }, { containerID = 31, garrisonType = 2, shipmentCapacity = 2, duration = 5,
                itemName = "Boards", itemID = 50, reagents = { { itemID = 15, name = "Log", needed = 2, quantity = 5, link = "wood" } },
                currencies = { { currencyID = 2, needed = 3, quantity = 6 } } } } } })
        g.RequestShipmentCreation(3)
        local rejected = g.GetNumPendingShipments()
        g.RequestShipmentCreation(2)
        ctx.advance(2)
        local first = J(rejected, g.GetNumPendingShipments(), select(7, g.GetPendingShipmentInfo(1)) == 3,
            select(7, g.GetPendingShipmentInfo(2)) == 8, select(5, g.GetShipmentReagentInfo(1)) == 1, g.GetShipmentReagentItemLink(1),
            g.GetShipmentReagentCurrencyInfo(1))
        ctx.advance(3)
        local ready, total = select(4, g.GetLandingPageShipmentInfoByContainerID(31))
        g.CloseTradeskillCrafter()
        return J(first, ready, total, g.GetNumShipmentReagents(), g.GetNumPendingShipments())
    end, FOREVER), "returned [0|2|true|true|true|wood|2|3|1|2|0|0]")
end)

test("site census: research checks prerequisites, isolates cost tables and clears only the alert", function()
    T.eq(ok(9, function(ctx)
        local g = C_Garrison
        ctx.state({ garrison = { currentTreeID = 40, sites = { [3] = {} }, trees = {
            { treeID = 40, garrisonType = 3, friendshipFactionID = 11, talents = {
                { id = 41, researchDuration = 5, researchGoldCost = 4, researchCurrencyCosts = { { currencyType = 6 } } },
                { id = 42, prerequisiteTalentID = 41, playerConditionReason = "First" } } } } } })
        local got = watch("GARRISON_TALENT_RESEARCH_STARTED", "GARRISON_TALENT_COMPLETE")
        g.ResearchTalent(42, 1)
        local gold, cost, delay = g.GetTalentTreeTalentPointResearchInfo(41, 1, 40, 1, false)
        cost[1].currencyType = 8
        g.ResearchTalent(41, 1)
        g.ResearchTalent(41, 1)
        ctx.advance(2)
        local first = J(gold, delay, g.GetTalentInfo(41).researchCurrencyCosts[1].currencyType, g.GetTalentInfo(41).timeRemaining,
            g.GetCurrentGarrTalentTreeFriendshipFactionID(), g.IsTalentConditionMet(42))
        ctx.advance(3)
        local id = g.GetCompleteTalent(3)
        g.ClearCompleteTalent(3)
        return J(first, id, g.GetCompleteTalent(3) == nil, g.IsTalentConditionMet(42), g.GetTalentTreeInfo(40).talents[1].talentRank,
            g.GetTalentPointsSpentInTalentTree(40), #got, got[1], got[2])
    end, FOREVER), "returned [4|5|6|3|11|false|First|41|true|true|1|1|2|GARRISON_TALENT_RESEARCH_STARTED|3|40|41|GARRISON_TALENT_COMPLETE|3|true]")
end)

test("garrison queries: shipment routes preserve tuple positions and coalesce requests", function()
    T.eq(ok(9, function(ctx)
        local g = C_Garrison
        local got = watch("GARRISON_LANDINGPAGE_SHIPMENTS")
        ctx.state({ garrison = { shipments = {
            { garrisonType = 2, buildingID = 10, containerID = 11, name = "Mill", texture = 4, shipmentCapacity = 8,
              shipmentsReady = 1, shipmentsTotal = 3, creationTime = 12, duration = 30, timeleftString = "20s",
              itemName = "Wood", itemIcon = 44, itemQuality = 2, itemID = 88 },
            { garrisonType = 2, containerID = 12, name = "Training", followerID = 33 },
            { garrisonType = 2, containerID = 13, name = "Supplies" }, { garrisonType = 3, containerID = 14 },
        } } })
        g.RequestLandingPageShipmentInfo()
        g.RequestLandingPageShipmentInfo()
        local pending = #got
        ctx.advance(0)
        local delivered = #got
        g.RequestLandingPageShipmentInfo()
        ctx.advance(0)
        local f, l = g.GetFollowerShipments(2), g.GetLooseShipments(2)
        return J(pending, delivered, #got, #f, f[1], #l, l[1], g.GetLooseShipments(3)[1], g.GetLandingPageShipmentInfo(13) == nil,
            select(13, g.GetLandingPageShipmentInfoByContainerID(12)), select(12, g.GetLandingPageShipmentInfoByContainerID(11)),
            J(g.GetLandingPageShipmentInfo(10)))
    end, FOREVER), "returned [0|1|2|1|12|1|13|14|true|33|88|Mill|4|8|1|3|12|30|20s|Wood|44|2|88|nil]")
end)

test("garrison queries: talent trees filter by site and class and distinguish unseen completion", function()
    T.eq(ok(9, function(ctx)
        local g = C_Garrison
        ctx.state({ garrison = { sites = { [3] = { completeTalentID = 41 }, [9] = {} }, trees = {
            { garrisonType = 3, classID = 1, treeID = 21, talents = { { id = 41 }, { id = 42, isBeingResearched = true } } },
            { garrisonType = 3, classID = 2, treeID = 22, talents = {} },
            { garrisonType = 3, isClassAgnostic = true, treeID = 23, talents = {} },
            { garrisonType = 9, classID = 1, treeID = 24, talents = {} },
        } } })
        local ids = g.GetTalentTreeIDsByClassID(3, 1)
        g.GetTalentTreeInfo(ids[1]).talents[1].id = 99
        local tree = g.GetTalentTreeInfo(ids[1])
        return J(table.concat(ids, ","), g.GetTalentTreeIDsByClassID(3, 2)[1], g.GetTalentTreeIDsByClassID(9, 1)[1],
            g.GetTalentTreeIDsByClassID(2, 1) == nil, tree.talents[1].id, tree.talents[2].isBeingResearched, g.GetCompleteTalent(3), g.GetCompleteTalent(9) == nil)
    end, FOREVER), "returned [21,23|22|24|true|41|true|41|true]")
end)

test("auction snapshot: Era matches the recorded robe including false and nil positions", function()
    local json = {}
    assert(loadfile("CheckThat/Model/Json.lua"))("CheckThat", json)
    local f = assert(io.open("tools/recordings/era.json"))
    local data = f:read("*a")
    f:close()
    local call = assert(json.Json.Decode(data)).calls["GetAuctionItemInfo(list,2)"]
    local expected = call.returns
    for _, i in ipairs(call.nils) do expected[i] = nil end
    T.eq(ok(9, function(ctx)
        ctx.state({ auctions = { rows = { { name = "Hibernal Robe", texture = 132642, count = 1, qualityID = 2, usable = false,
            level = 46, levelType = "REQ_LEVEL_ABBR", minBid = 24541, minIncrement = 0, buyoutPrice = 60000,
            bidAmount = 0, highBidder = false, saleStatus = 0, itemID = 8113, hasAllInfo = true } } } })
        QueryAuctionItems("robe")
        ctx.advance(0)
        return J(GetAuctionItemInfo("list", 1))
    end, ERA), "returned [" .. J(unpack(expected, 1, call.n)) .. "]")
end)

test("auction snapshot: Era filters before paging and keeps owner selection separate", function()
    T.eq(ok(9, function(ctx)
        local rows = { { name = "Ore", classID = 1 }, { name = "Ore dust", classID = 2 } }
        for i = 1, 51 do rows[#rows + 1] = { name = "Ore", itemID = i, classID = 2, usable = true, timeLeft = 34,
            level = 12, qualityID = 2, link = "ore:" .. i, buyoutPrice = 20 } end
        ctx.state({ auctions = { rows = rows, owner = { rows[1] }, sell = { name = "Dust", itemID = 72 } } })
        local events = watch("AUCTION_ITEM_LIST_UPDATE")
        SetSelectedAuctionItem("owner", 1)
        QueryAuctionItems("ore", 10, 13, 1, true, 2, false, true, { { classID = 2 } })
        QueryAuctionItems("dust")
        local ready = CanSendAuctionQuery()
        ctx.advance(0)
        local n, total = GetNumAuctionItems("list")
        local id = select(17, GetAuctionItemInfo("list", 1))
        local link = GetAuctionItemLink("list", 1) .. "/" .. GetAuctionItemTimeLeft("list", 1)
        SetSelectedAuctionItem("list", 1)
        QueryAuctionItems("Dust")
        ctx.advance(0)
        return J(ready, #events, n, total, id, link, GetSelectedAuctionItem("owner"), GetSelectedAuctionItem("list"),
            GetAuctionItemInfo("list", 1), select(10, GetAuctionSellItemInfo()), (CanSendAuctionQuery()))
    end, ERA), "returned [false|2|1|51|51|ore:51/34|1|0|Ore dust|72|true]")
end)

test("auction snapshot: Era sorts filtered browse rows before paging", function()
    T.eq(ok(9, function(ctx)
        local rows = { { name = "Dust", level = 1 } }
        for i = 1, 51 do rows[#rows + 1] = { name = "Ore", itemID = i, level = i } end
        ctx.state({ auctions = { rows = rows } })
        SortAuctionSetSort("list", "name", false)
        SortAuctionSetSort("list", "level", true)
        local column, reverse = GetAuctionSort("list", 1)
        QueryAuctionItems("Ore", nil, nil, 1)
        ctx.advance(0)
        local n, total = GetNumAuctionItems("list")
        local relative = select(17, GetAuctionItemInfo("list", 1))
        SortAuctionClearSort("list")
        return J(column, reverse, n, total, relative, GetAuctionSort("list", 1) == nil)
    end, ERA), "returned [level|true|1|51|1|true]")
end)

test("auction snapshot: Era owner and bidder requests publish independently", function()
    T.eq(ok(9, function(ctx)
        local ownerEvent = watch("AUCTION_OWNED_LIST_UPDATE")
        local bidderEvent = watch("AUCTION_BIDDER_LIST_UPDATE")
        local owner = {}
        for i = 1, 51 do owner[i] = { name = "Ore", timeLeft = i, itemID = i } end
        local bidder = { { name = "Cloth", count = 2, buyoutPrice = 10 }, { name = "Silk", count = 5, buyoutPrice = 20 } }
        ctx.state({ auctions = { owner = owner, bidder = bidder } })
        SortAuctionSetSort("owner", "duration", true)
        GetOwnerAuctionItems(1)
        GetBidderAuctionItems()
        local before = #ownerEvent + #bidderEvent
        ctx.advance(0)
        local n, total = GetNumAuctionItems("owner")
        local duration = GetAuctionItemTimeLeft("owner", 1)
        SortAuctionSetSort("bidder", "unitprice", false)
        SortAuctionApplySort("bidder")
        ctx.advance(0)
        return J(before, #ownerEvent, #bidderEvent, n, total, duration, (GetAuctionItemInfo("bidder", 1)), (CanSendAuctionQuery()))
    end, ERA), "returned [0|1|2|1|51|1|Silk|true]")
end)

test("auction snapshot: Forever replication is throttled and clears stale rows", function()
    T.eq(ok(9, function(ctx)
        local a = C_AuctionHouse
        local events = watch("REPLICATE_ITEM_LIST_UPDATE")
        ctx.state({ auctions = { rows = { { name = "Dust", itemID = 72, link = "item:72", hasAllInfo = false, timeLeft = 27, creatureID = 7, displayID = 9 } } } })
        a.ReplicateItems()
        a.ReplicateItems()
        local ready, before = a.IsThrottledMessageSystemReady(), a.GetNumReplicateItems()
        ctx.advance(0)
        local id, complete = select(17, a.GetReplicateItemInfo(1))
        local link = J(a.GetReplicateItemLink(1), a.GetReplicateItemTimeLeft(1), a.GetReplicateItemBattlePetInfo(1))
        local k = a.MakeItemKey(72, 20, -1)
        ctx.state({ auctions = false })
        return J(ready, before, #events, id, complete, link, k.itemID, k.itemLevel, k.itemSuffix, k.battlePetSpeciesID,
            a.GetNumReplicateItems(), a.GetReplicateItemLink(1), a.IsThrottledMessageSystemReady())
    end, FOREVER), "returned [false|0|1|72|false|item:72|27|7|9|72|20|-1|0|0|nil|true]")
end)

for _, toc in ipairs({ ERA, FOREVER }) do
    test("gossip confirmation events: " .. toc, function()
        T.eq(ok(9, function(ctx)
            local events = watch("GOSSIP_CONFIRM", "GOSSIP_CONFIRM_CANCEL", "GOSSIP_CLOSED")
            local gossip = { options = { { gossipOptionID = 27 } } }
            ctx.character({ gossip = gossip })
            gossip.confirmation = { id = 27, text = "Begin?", cost = 203 }
            ctx.character({ gossip = gossip })
            ctx.character({ gossip = gossip })
            gossip.confirmation.cost = 204
            ctx.character({ gossip = gossip })
            gossip.confirmation = nil
            ctx.character({ gossip = gossip })
            ctx.character({ gossip = gossip })
            gossip.confirmation = { id = 27, text = "Again?", cost = 0 }
            ctx.character({ gossip = gossip })
            C_GossipInfo.CloseGossip()
            ctx.advance(0)
            return table.concat(events, ",")
        end, toc), "returned [GOSSIP_CONFIRM|27|Begin?|203,GOSSIP_CONFIRM|27|Begin?|204,GOSSIP_CONFIRM_CANCEL,GOSSIP_CONFIRM|27|Again?|0,GOSSIP_CLOSED|false]")
    end)

    test("choice census: " .. toc .. " gossip state closes once and map pins survive", function()
        T.eq(ok(9, function(ctx)
            local g = C_GossipInfo
            ctx.character({ gossip = { force = true, completedDescription = "Done", customDescription = "Pick",
                options = { { gossipOptionID = 27 } } }, location = { maps = {
                    [17] = { gossipPoi = { id = 8, name = "Post", position = { x = 0.25, y = 0.5 } } } } } })
            ctx.advance(0)
            local events = watch("GOSSIP_CLOSED")
            local start = J(g.ForceGossip(), g.GetCompletedOptionDescriptionString(), g.GetCustomGossipDescriptionString())
            g.CloseGossip()
            g.CloseGossip()
            ctx.advance(0)
            g.GetPoiInfo(17, 8).position.x = 1
            local pin = g.GetPoiInfo(17, g.GetPoiForUiMapID(17))
            return J(start, #events, #g.GetOptions(), g.ForceGossip(), g.GetCustomGossipDescriptionString(),
                g.GetPoiInfo(18, 8) == nil, g.GetPoiInfo(17, 7) == nil, pin.name, pin.position:GetXY())
        end, toc), "returned [true|Done|Pick|1|0|false|nil|true|true|Post|0.25|0.5]")
    end)

    test("choice census: " .. toc .. " scenario bonuses index by step ID and clear on exit", function()
        T.eq(ok(9, function(ctx)
            local c = C_Scenario
            ctx.state({ scenario = { currentStage = 2, stepID = 15, showCriteria = true, asDungeon = true,
                supersededObjectives = { { 22, 8 } }, provingGrounds = { difficultyID = 4, wave = 3, maxWave = 10, duration = 40 },
                steps = { [15] = { title = "Hold" }, [22] = { title = "Search", description = "Items", isBonusStep = true,
                    rewardQuestID = 44, weightedProgress = 0, widgetSetID = 9, criteria = { { description = "North" } } } } } })
            c.GetSupersededObjectives()[1][2] = 0
            local id = c.GetBonusSteps()[1]
            local detail = { c.GetStepInfo(id) }
            detail[9] = type(detail[9])
            local before = J(id, c.GetBonusStepRewardQuestID(id), c.GetBonusStepRewardQuestID(15) == nil, c.GetStepInfo(),
                c.GetSupersededObjectives()[1][2], c.ShouldShowCriteria(), c.TreatScenarioAsDungeon(), J(c.GetProvingGroundsInfo()),
                select(5, c.GetInfo()), J(unpack(detail, 1, 12)))
            ctx.state({ scenario = false })
            return J(before, #c.GetBonusSteps(), #c.GetSupersededObjectives(), c.ShouldShowCriteria(), c.TreatScenarioAsDungeon())
        end, toc), "returned [22|44|true|Hold|8|true|true|4|3|10|40|true|Search|Items|1|false|true|false|false|0|table|0|44|9|0|0|false|false]")
    end)
end

test("choice census: Forever option widgets use option IDs and refresh only while open", function()
    T.eq(ok(9, function(ctx)
        local g = C_GossipInfo
        ctx.character({ gossip = { options = { { gossipOptionID = 32 } },
            widgets = { [32] = { { uiWidgetSetID = 17, widgetType = 1 } } } } })
        local events = watch("GOSSIP_OPTIONS_REFRESHED")
        local widgets = g.GetOptionUIWidgetSetsAndTypesByOptionID
        widgets(32)[1].uiWidgetSetID = 5
        g.RefreshOptions()
        local before = J(widgets(1) == nil, widgets(32)[1].uiWidgetSetID)
        g.CloseGossip()
        g.RefreshOptions()
        ctx.advance(0)
        return J(before, widgets(32) == nil, #events)
    end, FOREVER), "returned [true|17|true|1]")
end)

test("choice census: Era reward slots start at zero and responses use server IDs", function()
    T.eq(ok(9, function(ctx)
        local q = C_QuestChoice
        ctx.state({ questChoice = { choiceID = 6, questionText = "Which", options = {
            { responseID = 80, answer = "One", description = "First", iconID = 45, reward = {
                money = 91, xp = 20, items = { { itemID = 11, name = "Item", iconID = 100, quantity = 1 } },
                currencies = { { currencyID = 9, iconID = 22, quantity = 4 } }, factions = { { factionID = 17, quantity = 3 } } } },
            { responseID = 42, answer = "Two" } } } })
        local events = watch("QUEST_CHOICE_CLOSE")
        q.SendQuestChoiceResponse(1)
        local before = J(J(q.GetQuestChoiceInfo()), J(q.GetQuestChoiceOptionInfo(0)), select("#", q.GetQuestChoiceOptionInfo(2)),
            select("#", q.GetQuestChoiceRewardItem(1, 0)), J(q.GetQuestChoiceRewardItem(0, 0)),
            J(q.GetQuestChoiceRewardCurrency(0, 0)), J(q.GetQuestChoiceRewardFaction(0, 0)), select(4, q.GetQuestChoiceRewardInfo(0)))
        q.SendQuestChoiceResponse(42)
        q.CloseQuestChoice()
        ctx.advance(0)
        return J(before, #events, ctx.state().questChoiceResponse, select(3, q.GetQuestChoiceInfo()))
    end, ERA), "returned [6|Which|2|80|One|First|45|0|0|11|Item|100|1|9|22|4|17|3|91|20|1|1|0|1|1|42|0]")
end)

test("scenario and widgets: step IDs differ from stage numbers and bonus criteria stay independent", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local c = C_ScenarioInfo
            ctx.state({ scenario = { name = "Trial", scenarioID = 55, currentStage = 2, numStages = 3, stepID = 90, steps = {
                [90] = { title = "Defend", widgetSetID = 4, weightedProgress = 0, criteria = { { description = "Hold", quantity = 2 } } },
                [92] = { title = "Scout", isBonusStep = true, criteria = { { description = "Explore", quantity = 1 } } },
            } } })
            local info, step = c.GetScenarioInfo(), c.GetScenarioStepInfo()
            c.GetCriteriaInfoByStep(90, 1).quantity = 99
            return J(info.name, info.scenarioID, info.currentStage, info.numStages, info.isComplete, step.stepID, step.title,
                step.numCriteria, step.weightedProgress, step.widgetSetID, c.GetCriteriaInfo(1).quantity, c.GetScenarioStepInfo(92).isBonusStep,
                c.GetCriteriaInfoByStep(92, 1).description, c.GetScenarioStepInfo(2) == nil, c.GetCriteriaInfoByStep(90, 2) == nil)
        end, toc), "returned [Trial|55|2|3|false|90|Defend|1|0|4|2|true|Explore|true|true]")
    end
end)

test("scenario display: color and sound follow the current scenario", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local c = C_ScenarioInfo
            local idle = select("#", c.GetDisplayInfo())
            ctx.state({ scenario = { name = "Trial" } })
            local unthemed = select("#", c.GetDisplayInfo())
            ctx.state({ scenario = { name = "Trial", displayInfo = {
                themeColor = { r = 0.25, g = 0.5, b = 0.75 }, startSoundKitID = 42,
            } } })
            local info = c.GetDisplayInfo()
            info.themeColor.r = 1
            local fresh = c.GetDisplayInfo()
            ctx.state({ scenario = false })
            return J(idle, unthemed, fresh.startSoundKitID, J(fresh.themeColor:GetRGB()), select("#", c.GetDisplayInfo()))
        end, toc), "returned [0|0|42|0.25|0.5|0.75|0]")
    end
end)

test("scenario display: malformed themes and icon lists cannot replace a valid scenario", function()
    T.eq(ok(9, function(ctx)
        ctx.state({scenario={displayInfo={startSoundKitID=5}}})
        local function valid(s)
            return (pcall(ctx.state,{scenario=s}))
        end
        local color = valid({displayInfo={themeColor={r=1,b=0}}})
        local sound = valid({displayInfo={startSoundKitID="noise"}})
        local icons = valid({iconsByMap={[11]={{x=1,y=0,atlas="Icon"}}}})
        local sparse = valid({iconsByMap={[11]={[2]={x=1,y=0,atlas="Icon",description="Place"}}}})
        return J(color,sound,icons,sparse,(C_ScenarioInfo.GetDisplayInfo() or {}).startSoundKitID)
    end, FOREVER), "returned [false|false|false|false|5]")
end)

test("scenario map: Forever icons are scoped to the scenario and map", function()
    T.eq(ok(9, function(ctx)
        local c = C_ScenarioInfo
        ctx.state({ scenario = { name = "Trial", iconsByMap = {
            [210] = { { x = 0.25, y = 0.75, atlas = "ScenarioIcon", description = "Defend" } },
            [211] = {},
        } } })
        local icons = c.GetScenarioIconInfo(210)
        icons[1].atlas = "changed"
        local pin = c.GetScenarioIconInfo(210)[1]
        local empty, missing = #c.GetScenarioIconInfo(211), select("#", c.GetScenarioIconInfo(212))
        ctx.state({ scenario = false })
        return J(pin.x, pin.y, pin.atlas, pin.description, empty, missing, select("#", c.GetScenarioIconInfo(210)))
    end, FOREVER), "returned [0.25|0.75|ScenarioIcon|Defend|0|0|0]")
end)

test("scenario and widgets: legacy criteria, progress tuples and scenario removal", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local c = C_ScenarioInfo
            ctx.state({ scenario = { name = "Brawl", completed = true, currentStage = 3, numStages = 3, criteria = { { quantity = 4 } },
                unitProgress = { target = { actualValue = 4, percentValue = 12.5, percentValueString = "12.5%" } } } })
            local step = c.GetScenarioStepInfo()
            local before = J(c.GetScenarioInfo().isComplete, step.numCriteria, c.GetCriteriaInfoByStep(step.stepID, 1).quantity,
                J(c.GetUnitCriteriaProgressValues("target")), select("#", c.GetUnitCriteriaProgressValues("focus")))
            ctx.state({ scenario = false })
            return J(before, select("#", c.GetScenarioInfo()), select("#", c.GetScenarioStepInfo()), select("#", c.GetUnitCriteriaProgressValues("target")))
        end, toc), "returned [true|1|4|4|12.5|12.5%|0|0|0|0]")
    end
end)

for _, toc in ipairs({ ERA, FOREVER }) do
    test("generic widget display: show payload and button actions " .. toc, function()
        ok(9, function(ctx)
            local api = C_GenericWidgetDisplay
            local display = { frameWidth = 500, frameHeight = 200, uiWidgetSetID = 22,
                title = "Completed", extraButtonText = "Details", closeButtonText = "Done" }
            local f = CreateFrame("Frame")
            f:RegisterEvent("GENERIC_WIDGET_DISPLAY_SHOW")
            local shows = 0
            f:SetScript("OnEvent", function(_, _, info)
                T.same(info, display)
                T.same(ctx.state().genericWidgetDisplay, display)
                shows = shows + 1
                info.title = "Changed by handler"
            end)
            T.eq(select("#", api.Acknowledge()), 0)
            T.eq(ctx.state().genericWidgetDisplayAcknowledged, nil)
            T.raises(function()
                ctx.state({ genericWidgetDisplay = { frameWidth = 500 } })
            end, "genericWidgetDisplay needs a finite frameHeight")
            T.eq(shows, 0)
            ctx.state({ genericWidgetDisplay = display })
            T.eq(shows, 1)
            T.eq(ctx.state().genericWidgetDisplay.title, "Completed")
            T.eq(select("#", api.Acknowledge()), 0)
            T.eq(ctx.state().genericWidgetDisplayAcknowledged, true)
            T.eq(ctx.state().genericWidgetDisplay.title, "Completed")
            T.eq(select("#", api.Close()), 0)
            T.eq(ctx.state().genericWidgetDisplay, nil)
            T.eq(ctx.state().genericWidgetDisplayAcknowledged, nil)
            ctx.state({ genericWidgetDisplay = display })
            T.eq(shows, 2)
            T.eq(ctx.state().genericWidgetDisplayAcknowledged, nil)
            ctx.state({ genericWidgetDisplay = false })
            T.eq(ctx.state().genericWidgetDisplay, nil)
            T.eq(shows, 2)
        end, toc)
    end)

    test("idle inventory: widget anchors survive partial overrides and patches " .. toc, function()
        T.eq(ok(9, function(ctx)
            local w = C_UIWidgetManager
            local initial = J(w.GetBelowMinimapWidgetSetID(), w.GetObjectiveTrackerWidgetSetID(),
                w.GetPowerBarWidgetSetID(), w.GetTopCenterWidgetSetID())
            ctx.state({ uiWidgets = { setIDs = { BelowMinimap = 0, TopCenter = 22 } } })
            ctx.state({ uiWidgets = { widgetID = 51, widgetSetID = 22, widgetType = 2, visualization = {} } })
            local patched = J(w.GetBelowMinimapWidgetSetID(), w.GetPowerBarWidgetSetID(),
                w.GetAllWidgetsBySetID(w.GetTopCenterWidgetSetID())[1].widgetID)
            ctx.state({ uiWidgets = false })
            return J(initial, patched, w.GetTopCenterWidgetSetID(), #w.GetAllWidgetsBySetID(22))
        end, toc), "returned [2|240|283|1|0|283|51|1|0]")
    end)

    test("world session: transitions precede handlers and reload preserves elapsed time "..toc,function()
        local seen={}
        local function prepare()
            local function record(ev)
                seen[#seen+1]=J(ev,IsLoggedIn(),IsPlayerInWorld(),GetSessionTime())
            end
            record("load")
            local f=CreateFrame("Frame")
            for _,event in ipairs({"PLAYER_LOGIN","PLAYER_ENTERING_WORLD","PLAYER_LEAVING_WORLD"}) do
                f:RegisterEvent(event)
            end
            f:SetScript("OnEvent",function(_,ev) record(ev) end)
        end
        local r=Runner.run({toc=toc,level=9,groups={{steps={{hook="travel"}}},{steps={{hook="fresh"}}}}},{
            prepare=prepare,hooks={travel=function(ctx)
                ctx.advance(2)
                ctx.fire("PLAYER_LEAVING_WORLD")
                ctx.advance(1)
                ctx.fire("PLAYER_ENTERING_WORLD",false,false)
                ctx.reload()
                ctx.advance(1)
                return J(IsPlayerInWorld(),GetSessionTime())
            end,fresh=function() return J(IsPlayerInWorld(),GetSessionTime()) end},
        })
        T.eq(r.steps[1].detail,"returned [true|4]")
        T.eq(r.steps[2].detail,"returned [true|0]")
        T.same(seen,{
            "load|false|false|0","PLAYER_LOGIN|true|false|0","PLAYER_ENTERING_WORLD|true|true|0",
            "PLAYER_LEAVING_WORLD|true|false|2","PLAYER_ENTERING_WORLD|true|true|3",
            "PLAYER_LEAVING_WORLD|true|false|3","load|false|false|3",
            "PLAYER_LOGIN|true|false|3","PLAYER_ENTERING_WORLD|true|true|3",
            "load|false|false|0","PLAYER_LOGIN|true|false|0","PLAYER_ENTERING_WORLD|true|true|0",
        })
    end)

    test("idle inventory: variable loading precedes login and releases callbacks once " .. toc, function()
        local events = {}
        local function probe()
            local loaded = toc == ERA and EventUtil.AreVariablesLoaded or C_CVar.AreCVarsLoaded
            local function record(stage)
                events[#events + 1] = J(stage, not not loaded(), IsLoggedIn())
            end
            record("before")
            EventUtil.ContinueOnVariablesLoaded(function() record("queued") end)
            local f = CreateFrame("Frame")
            f:RegisterEvent("VARIABLES_LOADED")
            f:SetScript("OnEvent", function() record("event") end)
        end
        local r = Runner.run({ toc = toc, level = 9, steps = { { hook = "t" } } }, {
            prepare = probe,
            hooks = { t = function()
                EventUtil.TriggerOnVariablesLoaded()
                EventUtil.ContinueOnVariablesLoaded(function() events[#events + 1] = J("after", IsLoggedIn()) end)
                return type(C_CVar.AreCVarsLoaded)
            end },
        })
        T.eq(r.steps[1].detail, toc == ERA and "returned [nil]" or "returned [function]")
        T.same(events, { "before|false|false", "queued|true|false", "event|true|false", "after|true" })
    end)

    test("widget catalog: all visualization types and set layouts " .. toc, function()
        T.eq(ok(9, function(ctx)
            local w = C_UIWidgetManager
            local rows = {
                setIDs = { BelowMinimap = 7, ObjectiveTracker = 8, PowerBar = 9, TopCenter = 10 },
                sets = { [7] = { layoutDirection = 1, verticalPadding = 4 } },
            }
            for _, kind in pairs(Enum.UIWidgetVisualizationType) do
                rows[#rows + 1] = { widgetID = kind + 1, widgetSetID = 7, widgetType = kind,
                    visualization = { data = { kind } } }
            end
            ctx.state({ uiWidgets = rows })
            for name, kind in pairs(Enum.UIWidgetVisualizationType) do
                local getter = w["Get" .. name .. "WidgetVisualizationInfo"] or w["Get" .. name .. "VisualizationInfo"]
                getter(kind + 1).data[1] = -1
                assert(getter(kind + 1).data[1] == kind and getter(kind + 2) == nil, name)
            end
            w.GetWidgetSetInfo(7).verticalPadding = 99
            local layout = w.GetWidgetSetInfo(7)
            local result = J(#w.GetAllWidgetsBySetID(7), w.GetBelowMinimapWidgetSetID(), w.GetObjectiveTrackerWidgetSetID(),
                w.GetPowerBarWidgetSetID(), w.GetTopCenterWidgetSetID(), layout.layoutDirection, layout.verticalPadding,
                w.GetWidgetSetInfo(500) == nil)
            ctx.state({ uiWidgets = false })
            return J(result, w.GetWidgetSetInfo(7) == nil, w.GetPowerBarWidgetSetID())
        end, toc), "returned [32|7|8|9|10|1|4|true|true|283]")
    end)

    test("widget catalog: attached token and GUID updates and processing " .. toc, function()
        T.eq(ok(9, function(ctx)
            local w, got = C_UIWidgetManager, watch("UPDATE_UI_WIDGET")
            local row = { widgetID = 1, widgetSetID = 7, widgetType = 1, unitToken = "target",
                visualization = { barValue = 0 }, unitVisualizations = { target = { barValue = 3 }, ["Creature-1"] = { barValue = 8 } } }
            ctx.state({ uiWidgets = row })
            local initial = #got
            w.RegisterUnitForWidgetUpdates("target")
            ctx.state({ uiWidgets = row })
            local registered = #got
            w.SetProcessingUnit("target")
            local target = w.GetCaptureBarWidgetVisualizationInfo(1).barValue
            w.UnregisterUnitForWidgetUpdates("target")
            ctx.state({ uiWidgets = row })
            local removed = #got
            row.unitToken, row.isGuid = "Creature-1", true
            w.RegisterUnitForWidgetUpdates("Creature-1", true)
            ctx.state({ uiWidgets = row })
            w.SetProcessingUnitGuid("Creature-1")
            local creature = w.GetCaptureBarWidgetVisualizationInfo(1).barValue
            w.UnregisterUnitForWidgetUpdates("Creature-1", true)
            ctx.state({ uiWidgets = row })
            w.SetProcessingUnitGuid(nil)
            return J(initial, registered, removed, #got, target, creature, w.GetCaptureBarWidgetVisualizationInfo(1).barValue)
        end, toc), "returned [0|1|1|2|3|8|0]")
    end)
end

test("scenario and widgets: widget set enumeration and typed payloads stay separate", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local w = C_UIWidgetManager
            ctx.state({ uiWidgets = {
                { widgetID = 11, widgetSetID = 7, widgetType = 0, visualization = { text = "Flag" } },
                { widgetID = 12, widgetSetID = 7, widgetType = 3, visualization = { leftBarValue = 2, rightBarValue = 5 } },
                { widgetID = 13, widgetSetID = 7, widgetType = 8, visualization = { enabledState = 0, text = "At rest" } },
                { widgetID = 14, widgetSetID = 7, widgetType = 14, visualization = { leftIcons = { { iconState = 1 } } } },
                { widgetID = 15, widgetSetID = 7, widgetType = 25, visualization = { subText = "Below" } },
                { widgetID = 16, widgetSetID = 8, widgetType = 29, visualization = { headerText = "Depths", tierText = "3" } },
            } })
            local list = w.GetAllWidgetsBySetID(7)
            w.GetDoubleStateIconRowVisualizationInfo(14).leftIcons[1].iconState = 0
            return J(#list, list[1].widgetID, list[1].widgetType, list[1].visualization == nil, #w.GetAllWidgetsBySetID(8),
                w.GetIconAndTextWidgetVisualizationInfo(11).text, w.GetDoubleStatusBarWidgetVisualizationInfo(12).rightBarValue,
                w.GetTextWithStateWidgetVisualizationInfo(13).enabledState, w.GetDoubleStateIconRowVisualizationInfo(14).leftIcons[1].iconState,
                w.GetTextWithSubtextWidgetVisualizationInfo(15).subText, w.GetScenarioHeaderDelvesWidgetVisualizationInfo(16).headerText,
                w.GetStatusBarWidgetVisualizationInfo(12) == nil)
        end, toc), "returned [5|11|0|true|1|Flag|5|0|1|Below|Depths|true]")
    end
end)

test("scenario and widgets: consumers see the new value during widget events and no stale rows after reset", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local w, got = C_UIWidgetManager, watch("UPDATE_ALL_UI_WIDGETS")
            local f, during = CreateFrame("Frame")
            f:RegisterEvent("UPDATE_UI_WIDGET")
            f:SetScript("OnEvent", function(_, _, row)
                during = J(row.widgetID, row.widgetSetID, row.widgetType, row.unitToken, w.GetStatusBarWidgetVisualizationInfo(row.widgetID).barValue)
                row.widgetID = 999
            end)
            ctx.state({ uiWidgets = { { widgetID = 5, widgetSetID = 2, widgetType = 2, visualization = { barValue = 10 } } } })
            ctx.state({ uiWidgets = { widgetID = 5, widgetSetID = 2, widgetType = 2, unitToken = "target", visualization = { barValue = 0 } } })
            local rows = w.GetAllWidgetsBySetID(2)
            ctx.state({ uiWidgets = false })
            return J(during, #rows, rows[1].widgetID, #got, #w.GetAllWidgetsBySetID(2), w.GetStatusBarWidgetVisualizationInfo(5) == nil)
        end, toc), "returned [5|2|2|target|0|1|5|2|0|true]")
    end
end)

for _, toc in ipairs({ ERA, FOREVER }) do
    test("storage census: " .. toc .. " sparse bags, broken items and whole bag search", function()
        T.eq(ok(9, function(ctx)
            ctx.character({ bags = { [0] = { size = 4, slots = { [2] = { id = 81, name = "Blue", durability = 0, maxDurability = 35 },
                [4] = { id = 82, name = "Green" } } } } })
            local b = C_Container
            local a = J(table.concat(b.GetContainerFreeSlots(0), ","), b.HasContainerItem(0, 1), b.HasContainerItem(0, 4),
                select("#", b.GetContainerItemDurability(0, 4)), b.GetContainerItemDurability(0, 2))
            b.SetItemSearch("blue")
            local matched = b.IsContainerFiltered(0)
            b.SetItemSearch("yellow")
            local missed = b.IsContainerFiltered(0)
            b.SetItemSearch("")
            return J(a, matched, missed, b.IsContainerFiltered(0))
        end, toc), "returned [1,3|false|true|0|0|35|false|true|false]")
    end)
    test("storage census: " .. toc .. " refund removes the original once and rejects expired purchases", function()
        T.eq(ok(9, function(ctx)
            ctx.character({ money = 12, bags = { [0] = { size = 2, slots = {
                { id = 81, purchase = { money = 22, refundSeconds = 2 } }, { id = 82, purchase = { money = 10, refundSeconds = 0 } } } } } })
            local b = C_Container
            b.ContainerRefundItemPurchase(0, 1, false)
            b.ContainerRefundItemPurchase(0, 1, false)
            b.ContainerRefundItemPurchase(0, 2, false)
            return J(GetMoney(), b.HasContainerItem(0, 1), b.GetContainerItemID(0, 2))
        end, toc), "returned [34|false|82]")
    end)
end

test("storage census: account withdrawals conserve money and respect access and limits", function()
    T.eq(ok(9, function(ctx)
        local b = C_Bank
        ctx.character({ money = 100 })
        ctx.state({ bank = { open = true, [0] = { lockedReason = 2 }, [2] = { money = 50, maxMoney = 120 } } })
        local a = J(table.concat(b.FetchViewableBankTypes(), ","), b.AreAnyBankTypesViewable(), b.FetchBankLockedReason(0),
            b.CanUseBank(0), b.CanDepositMoney(0), b.CanWithdrawMoney(2), b.DoesBankTypeSupportMoneyTransfer(2))
        b.DepositMoney(2, 71)
        b.DepositMoney(2, -1)
        b.DepositMoney(2, 70)
        local cap = J(GetMoney(), b.FetchDepositedMoney(2), b.CanDepositMoney(2))
        b.WithdrawMoney(2, 121)
        b.WithdrawMoney(2, 60)
        b.CloseBankFrame()
        b.WithdrawMoney(2, 10)
        return J(a, cap, GetMoney(), b.FetchDepositedMoney(2), b.AreAnyBankTypesViewable(), b.CanWithdrawMoney(2))
    end, FOREVER), "returned [0,2|true|2|false|false|true|true|30|120|false|90|60|false|false]")
end)

test("storage census: bank tab purchase, settings and bag data share a stable tab ID", function()
    T.eq(ok(9, function(ctx)
        local b = C_Bank
        ctx.character({ money = 50 })
        ctx.state({ bank = { open = true, usePlayerBags = true, [2] = { bagSlots = { 92 }, maxTabs = 1, canPurchase = true,
            offers = { { tabCost = 40, tab = { ID = 15, name = "First" }, size = 3 } } } } })
        local a = J(b.FetchMaxNumBankTabs(2), b.FetchNextPurchasableBankTabData(2).canAfford, b.ShouldUsePlayerBagsInBank(),
            b.BankBagTypeAndIDToInvSlot(2, 1), b.DoesBankTypeSupportAutoDeposit(2))
        b.PurchaseBankTab(2)
        b.PurchaseBankTab(2)
        b.UpdateBankTabSettings(2, 15, "Food", "57", 3)
        local row = b.FetchPurchasedBankTabData(2)[1]
        return J(a, GetMoney(), row.ID, row.name, row.icon, row.depositFlags, b.HasMaxBankTabs(2),
            b.FetchNextPurchasableBankTabData(2) == nil, C_Container.GetContainerNumSlots(15))
    end, FOREVER), "returned [1|true|true|92|true|10|15|Food|57|3|true|true|3]")
end)

test("storage census: Era gems and other bank bag flags", function()
    T.eq(ok(9, function(ctx)
        local b = C_Container
        ctx.character({ bags = { [0] = { slots = { { id = 81, link = "item:81:0:20:21:0:0" } } } } })
        b.SetBagSlotFlag(5, 2, true)
        return J(table.concat(b.GetContainerItemGems(0, 1), ","), b.IsBagSlotFlagEnabledOnOtherBankBags(5, 2),
            b.IsBagSlotFlagEnabledOnOtherBankBags(6, 2))
    end, ERA), "returned [20,21|false|true]")
end)

test("storage census: Forever hearthstone availability and equipment membership", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ bags = { [0] = { slots = { { id = 6948, battlePay = true }, { id = 88 } } } } })
        ctx.state({ equipmentSets = { { id = 7, name = "Raid", items = { [5] = 88 } } } })
        local b = C_Container
        return J(b.PlayerHasHearthstone(), b.UseHearthstone(), b.IsBattlePayItem(0, 1), b.GetContainerItemEquipmentSetInfo(0, 2))
    end, FOREVER), "returned [6948|true|true|true|Raid]")
end)

test("bank state: Forever account and character tabs have distinct access and balances", function()
    T.eq(ok(9, function(ctx)
        local b = C_Bank
        local events = watch("BANKFRAME_OPENED", "BANKFRAME_CLOSED")
        ctx.state({ bank = { open = true, [0] = { tabs = { { ID = 6, name = "Gear" } }, maxTabs = 1 },
            [2] = { money = 500, tabs = { { ID = 15, name = "Ore" } }, maxTabs = 3, canPurchase = true } } })
        local tabs = b.FetchPurchasedBankTabData(2)
        tabs[1].name = "edited"
        local before = J(b.CanViewBank(2), b.CanViewBank(1), b.CanPurchaseBankTab(2), b.CanPurchaseBankTab(0), b.FetchDepositedMoney(2),
            b.FetchNumPurchasedBankTabs(2), b.FetchPurchasedBankTabData(2)[1].name, tabs[1].bankType, b.FetchPurchasedBankTabIDs(0)[1])
        b.CloseBankFrame()
        b.CloseBankFrame()
        ctx.advance(0)
        return J(before, b.CanViewBank(2), b.CanPurchaseBankTab(2), table.concat(events, ","))
    end, FOREVER), "returned [true|false|true|false|500|1|Ore|2|6|false|false|BANKFRAME_OPENED,BANKFRAME_CLOSED]")
end)

test("bank state: auto deposit checks item location, ownership, free space and open bank", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ bags = { [0] = { slots = { { id = 101, bound = true, autoDeposit = true }, { id = 102, count = 3, autoDeposit = true },
            { id = 103, autoDeposit = true }, { id = 104 } } }, [15] = { size = 1 }, [6] = { size = 2 } } })
        ctx.state({ bank = { open = true, [0] = { tabs = { { ID = 6 } } }, [2] = { tabs = { { ID = 15 } } } } })
        local b, get = C_Bank, C_Container.GetContainerItemID
        local loc = ItemLocation:CreateFromBagAndSlot(0, 1)
        local before = J(b.IsItemAllowedInBankType(2, loc), b.IsItemAllowedInBankType(0, loc), b.IsItemAllowedInBankType(2, ItemLocation:CreateFromBagAndSlot(0, 2)))
        b.AutoDepositItemsIntoBank(2)
        b.CloseBankFrame()
        b.AutoDepositItemsIntoBank(0)
        return J(before, get(0, 1), get(0, 2), get(0, 3), get(0, 4), get(15, 1), C_Container.GetContainerItemInfo(15, 1).stackCount, (get(6, 1)))
    end, FOREVER), "returned [false|true|true|101|nil|103|104|102|3|nil]")
end)

test("bank state: guild tab permissions, split cancellation and moves conserve stacks", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ guild = { name = "Test", bank = { tabs = {
                { name = "Ore", slots = { { id = 100, count = 7 } } }, { name = "Blocked", canDeposit = false },
                { name = "Hidden", canView = false, slots = { 101 } },
            } } } })
            local got = watch("GUILDBANKBAGSLOTS_CHANGED")
            QueryGuildBankTab(1)
            QueryGuildBankTab(3)
            ctx.advance(0)
            local queries = #got
            local function count(t, i) local _, n = GetGuildBankItemInfo(t, i); return n end
            SplitGuildBankItem(1, 1, 9)
            PickupGuildBankItem(3, 1)
            local denied = not CursorHasItem()
            SplitGuildBankItem(1, 1, 2)
            ClearCursor()
            local before = count(1, 1)
            SplitGuildBankItem(1, 1, 3)
            PickupGuildBankItem(2, 1)
            local held = CursorHasItem()
            PickupGuildBankItem(1, 2)
            PickupGuildBankItem(1, 2)
            C_Container.PickupContainerItem(0, 1)
            return J(queries, denied, before, held, count(1, 1), count(1, 2), count(2, 1), C_Container.GetContainerItemInfo(0, 1).stackCount, CursorHasItem())
        end, toc), "returned [1|true|7|true|4|nil|nil|3|false]")
    end
end)

test("bank state: Era purchased bags and inventory mappings distinguish bag buttons", function()
    T.eq(ok(9, function(ctx)
        ctx.state({ bank = { purchasedSlots = 2, maxSlots = 6, buttonSlots = { [5] = 44 }, bagSlots = { [5] = 68 } } })
        local before = J(J(GetNumBankSlots()), BankButtonIDToInvSlotID(5), BankButtonIDToInvSlotID(5, true))
        ctx.state({ bank = { purchasedSlots = 6, maxSlots = 6 } })
        return J(before, J(GetNumBankSlots()))
    end, ERA), "returned [2|false|44|68|6|true]")
end)

test("chat state: languages preserve measured idle values and use the configured default ID", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ player = { languages = { { name = "Taur-ahe", id = 3 }, { name = "Orcish", id = 1 } }, defaultLanguageID = 1 } })
            local before = J(GetNumLanguages(), J(GetLanguageByIndex(1)), J(GetDefaultLanguage()), select("#", GetLanguageByIndex(3)))
            ctx.character({ player = {} })
            return J(before, GetNumLanguages(), J(GetDefaultLanguage()))
        end, toc), "returned [2|Taur-ahe|3|Orcish|1|0|2|Common|7]")
    end
end)

test("chat state: minimap sender tuple follows unread inbox entries", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ mail = { { sender = "First", text = "hello" }, { sender = "Old", read = true }, { sender = "Next" }, { sender = "Third" }, { sender = "Last" } } })
            local before = J(GetLatestThreeSenders())
            GetInboxText(1)
            local after = J(GetLatestThreeSenders())
            ctx.character({ mail = false })
            return J(before, after, select("#", GetLatestThreeSenders()))
        end, toc), "returned [First|Next|Third|Next|Third|Last|0]")
    end
end)

test("chat state: censorship and community metadata are tied to the current snapshot", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local c = C_ChatInfo
            ctx.state({ chat = { lines = { [45] = { text = "Original", censored = true, censoredText = "Hidden" }, [46] = { text = "Other" } },
                timerunning = { ["Player-1"] = true },
                lastCommunity = { messageInfo = { content = "News" }, clubId = 44, streamId = 5, clubType = 1 } } })
            local before = J(c.IsChatLineCensored(45), c.GetChatLineText(45), c.GetChatLineText(46), c.IsTimerunningPlayer("Player-1"))
            c.UncensorChatLine(45)
            local after = J(c.IsChatLineCensored(45), c.GetChatLineText(45))
            local club = ""
            if toc == FOREVER then
                local m, id, stream, kind = C_Club.GetInfoFromLastCommunityChatLine()
                club = J(m.content, id, stream, kind)
            end
            ctx.state({ chat = false })
            return J(before, after, c.IsTimerunningPlayer("Player-1"), c.GetChatLineText(45), club)
        end, toc), "returned [true|Hidden|Other|true|false|Original|false||" .. (toc == FOREVER and "News|44|5|1" or "") .. "]")
    end
end)

for _, toc in ipairs({ ERA, FOREVER }) do
    test("inbound chat: " .. toc .. " server notices, creatures and account messages preserve identities", function()
        T.eq(ok(9, function(ctx)
            local got, f = {}, CreateFrame("Frame")
            for _, kind in ipairs({ "MONSTER_YELL", "LOOT", "BN_WHISPER", "WHISPER_INFORM" }) do
                f:RegisterEvent("CHAT_MSG_" .. kind)
            end
            f:SetScript("OnEvent", function(_, event, ...)
                local a = { ... }
                assert(C_ChatInfo.GetChatLineText(a[11]) == a[1])
                assert(C_ChatInfo.GetChatLineSenderName(a[11]) == a[2])
                assert(C_ChatInfo.GetChatLineSenderGUID(a[11]) == a[12])
                got[#got + 1] = J(event, a[2], a[5], a[12], a[13])
            end)
            local function receive(kind, id, name, guid, account, target)
                ctx.state({ incomingChat = { distribution = kind, text = "Ready", lineID = id,
                    name = name, guid = guid, bnSenderID = account, playerName2 = target } })
            end
            assert(not pcall(receive, "BN_WHISPER", 1, "Friend", nil, 0))
            assert(not pcall(receive, "MONSTER_YELL", 1))
            assert(not pcall(receive, "SAY", 1, "Player", "Player-1", 8))
            assert(not pcall(receive, "LOOT", 1, nil, nil, nil, 42))
            assert(not C_ChatInfo.IsValidChatLine(1))
            receive("MONSTER_YELL", 1, "Guard", "Creature-1", nil, "Scout")
            receive("LOOT", 2)
            receive("BN_WHISPER", 3, "Friend", nil, 81)
            receive("WHISPER_INFORM", 4, "Scout", "Player-1")
            return table.concat(got, ",")
        end, toc), "returned [CHAT_MSG_MONSTER_YELL|Guard|Scout|Creature-1|0,CHAT_MSG_LOOT||||0,CHAT_MSG_BN_WHISPER|Friend|||81,CHAT_MSG_WHISPER_INFORM|Scout||Player-1|0]")
    end)

    test("inbound chat: "..toc.." route social lines by membership and account identity", function()
        T.eq(ok(9, function(ctx)
            local got = watch("CHAT_MSG_BN", "CHAT_MSG_BN_INLINE_TOAST_ALERT", "CHAT_MSG_BN_INLINE_TOAST_BROADCAST",
                "CHAT_MSG_COMMUNITIES_CHANNEL", "CHAT_MSG_GUILD_ACHIEVEMENT", "BN_CHAT_MSG_ADDON")
            local packet = { prefix = "Friend", text = "Ping", distribution = "WHISPER", senderID = 8 }
            ctx.state({ incomingAddon = packet })
            C_ChatInfo.RegisterAddonMessagePrefix("Friend")
            ctx.state({ incomingAddon = packet })
            packet.senderID = 0
            assert(not pcall(ctx.state, { incomingAddon = packet }))
            for id, kind in ipairs({ "BN", "BN_INLINE_TOAST_ALERT", "BN_INLINE_TOAST_BROADCAST" }) do
                ctx.state({ incomingChat = { distribution = kind, text = "Note", lineID = id, name = "Peer", bnSenderID = 8 } })
                assert(got[id + 1]:find("CHAT_MSG_" .. kind .. "|Note|Peer|", 1, true) == 1)
            end
            local line = { distribution = "GUILD_ACHIEVEMENT", text = "Win", lineID = 4, name = "Peer", guid = "Player-1" }
            ctx.state({ incomingChat = line })
            assert(not C_ChatInfo.IsValidChatLine(4))
            ctx.character({ guild = { name = "Team" }, channels = { { name = "General" }, { name = "Club", clubId = 7, streamId = 9 } } })
            ctx.state({ incomingChat = line })
            line.distribution, line.channel, line.lineID = "COMMUNITIES_CHANNEL", "General", 5
            ctx.state({ incomingChat = line })
            assert(not C_ChatInfo.IsValidChatLine(5))
            line.channel = "Club"
            ctx.state({ incomingChat = line })
            return J(#got, got[1], got[5]:match("^[^|]+"), got[6]:find("2. Club", 1, true) ~= nil)
        end, toc), "returned [6|BN_CHAT_MSG_ADDON|Friend|Ping|WHISPER|8|CHAT_MSG_GUILD_ACHIEVEMENT|true]")
    end)

    test("inbound chat: " .. toc .. " keeps raw lines separate from display filters", function()
        T.eq(ok(9, function(ctx)
            local got, f = {}, CreateFrame("Frame")
            f:RegisterEvent("CHAT_MSG_SAY")
            f:SetScript("OnEvent", function(_, _, ...)
                local args = { ... }
                local id = args[11]
                got[#got + 1] = J(select("#", ...), args[1], args[2], args[12], type(args[18]),
                    C_ChatInfo.GetChatLineText(id), C_ChatInfo.GetChatLineSenderGUID(id))
            end)
            ChatFrame_AddMessageEventFilter("CHAT_MSG_SAY", function(_, _, text, ...)
                if text == "hidden" then return true end
                return false, "shown", ...
            end)
            local function receive(id, text)
                ctx.state({ incomingChat = { distribution = "SAY", text = text, name = "Scout", guid = "Player-1-2", lineID = id } })
            end
            receive(91, "original")
            receive(92, "hidden")
            local display = table.concat(ctx.said(), " ")
            assert(display:find("shown") and not display:find("hidden") and not display:find("original"))
            assert(not pcall(receive, 91, "replacement"))
            assert(not pcall(receive, 0, "bad"))
            assert(not pcall(ctx.state, { incomingChat = { distribution = "PLAYER_LOGIN", text = "bad", name = "Scout", guid = "Player-1-2", lineID = 93 } }))
            assert(not C_ChatInfo.IsValidChatLine(93))
            ctx.reload()
            return J(#got, got[1], got[2], C_ChatInfo.GetChatLineText(91))
        end, toc), toc == ERA and "returned [2|17|original|Scout|Player-1-2|nil|original|Player-1-2|17|hidden|Scout|Player-1-2|nil|hidden|Player-1-2|original]"
            or "returned [2|18|original|Scout|Player-1-2|table|original|Player-1-2|18|hidden|Scout|Player-1-2|table|hidden|Player-1-2|original]")
    end)

    test("inbound chat: " .. toc .. " reload keeps the accepted lines when a packet is reused", function()
        T.eq(ok(9, function(ctx)
            local packet = { distribution = "WHISPER", text = "first", name = "Scout", guid = "Player-1-2", lineID = 1 }
            ctx.state({ incomingChat = packet })
            packet.lineID, packet.text = 2, "second"
            ctx.state({ incomingChat = packet })
            packet.text = "unsent"
            ctx.reload()
            return J(C_ChatInfo.GetChatLineText(1), C_ChatInfo.GetChatLineText(2))
        end, toc), "returned [first|second]")
    end)

    test("inbound chat: " .. toc .. " uses roster roles and joined channel IDs", function()
        T.eq(ok(9, function(ctx)
            local f, got = CreateFrame("Frame"), {}
            for _, kind in ipairs({ "PARTY", "PARTY_LEADER", "RAID", "RAID_LEADER", "RAID_WARNING",
                "INSTANCE_CHAT", "INSTANCE_CHAT_LEADER", "CHANNEL" }) do f:RegisterEvent("CHAT_MSG_" .. kind) end
            f:SetScript("OnEvent", function(_, event, ...)
                local args = { ... }
                got[#got + 1] = event:sub(10)
                if args[8] ~= 0 then got[#got + 1] = J(args[4], args[7], args[8], args[9]) end
            end)
            local function receive(id, kind, channel)
                ctx.state({ incomingChat = { distribution = kind, name = "Scout", guid = "Player-1-2",
                    lineID = id, text = "ready", channel = channel } })
            end
            receive(1, "GROUP")
            receive(2, "CHANNEL", "General")
            assert(not C_ChatInfo.IsValidChatLine(1) and not C_ChatInfo.IsValidChatLine(2))
            for i, group in ipairs({ { "party", 1 }, { "raid", 1 }, { "party", 2 } }) do
                for j = 1, 2 do
                    ctx.character({ group = { type = group[1], category = group[2],
                        members = { { name = "Scout", guid = "Player-1-2", leader = j == 2 } } } })
                    receive(i * 10 + j, "GROUP")
                    if i == 2 then receive(50 + j, "RAID_WARNING") end
                end
            end
            ctx.character({ channels = { { name = "Trade" }, { name = "General", zoneChannelID = 7 } } })
            receive(70, "CHANNEL", "General")
            return table.concat(got, ",")
        end, toc), "returned [PARTY,PARTY_LEADER,RAID,RAID_LEADER,RAID_WARNING,INSTANCE_CHAT,INSTANCE_CHAT_LEADER,CHANNEL,2. General|7|2|General]")
    end)
end

test("chat state: server channels differ from joined channels and list responses follow local index", function()
    T.eq(ok(9, function(ctx)
        ctx.state({ chat = { serverChannels = { "General", "Trade" } } })
        ctx.character({ channels = { { name = "Private", memberList = "One, Two", zoneChannelID = 0 }, { name = "General" } } })
        local f, got = CreateFrame("Frame"), {}
        f:RegisterEvent("CHAT_MSG_CHANNEL_LIST")
        f:SetScript("OnEvent", function(_, _, text, _, _, name, _, _, zone, index, base, ...) got[#got + 1] = J(text, name, zone, index, base, select("#", ...)) end)
        ListChannelByName("Private")
        ListChannelByName("Trade")
        ctx.advance(0)
        return J(J(EnumerateServerChannels()), #got, got[1])
    end, ERA), "returned [General|Trade|1|One, Two|Private|0|1|Private|8]")
end)

local function voiceTest(name, run, expected)
    test("voice fixture: " .. name, function()
        for _, toc in ipairs({ ERA, FOREVER }) do T.eq(ok(9, run, toc), "returned [" .. expected .. "]") end
    end)
end

test("voice fixture: category range follows the client and resource settings respect limits", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local a = C_CombatAudioAlert
            local pulse = Enum.CombatAudioAlertCategory.PlayerHealthPulse
            return J(a.SetCategoryVolume(9, 50) == (pulse ~= nil), a.SetSpecSetting(3, 101), a.SetSpecSetting(8, 4),
                a.GetSpecSetting(1), a.GetSpecSetting(3), a.SetFormatSetting(0, 1, 5))
        end, toc), "returned [true|false|false|1|100|false]")
    end
end)

voiceTest("accessibility: channel and chat settings reset without replacing provider data", function(ctx)
    local t = C_TTSSettings
    ctx.state({ voice = { voices = { { voiceID = 9, name = "Local" } }, overrides = { [2] = { Test = true } } } })
    local info = { name = "Trade", localID = 4 }
    t.SetChannelKeyEnabled("Trade", true)
    local a = J(t.GetCharacterSettingsSaved(), t.GetChannelEnabled(info), t.ShouldOverrideMessage(2, "Test"), t.ShouldOverrideMessage(2, "Other"))
    t.SetChannelEnabled(info, false)
    t.SetChatTypeEnabled("SAY", true)
    t.SetSetting(1, true)
    t.MarkCharacterSettingsSaved()
    local b = J(t.GetChannelEnabled(info), t.GetChatTypeEnabled("SAY"), t.GetSetting(1), t.GetCharacterSettingsSaved())
    t.SetDefaultSettings()
    return J(a, b, t.GetSetting(1), #C_VoiceChat.GetTtsVoices(), t.GetSpeechRate(), t.GetSpeechVolume())
end, "false|true|true|false|false|true|true|true|false|1|0|100")

voiceTest("accessibility: resolve voices by name or ID and keep zero volume", function(ctx)
    local t = C_TTSSettings
    ctx.state({ voice = { voices = { { voiceID = 9, name = "Local" }, { voiceID = 5, name = "Other" } } } })
    t.SetVoiceOptionName(0, "Local")
    t.SetVoiceOption(1, 5)
    t.SetSpeechRate(-3)
    t.SetSpeechVolume(0)
    return J(t.GetVoiceOptionID(0), t.GetVoiceOptionName(1), t.GetSpeechRate(), t.GetSpeechVolume())
end, "9|Other|-3|0")

voiceTest("accessibility: combat categories and thresholds reject invalid updates", function(ctx)
    local a = C_CombatAudioAlert
    ctx.state({ voice = { combat = { enabled = true } } })
    local changed = J(a.IsEnabled(), a.SetSpeakerSpeed(4), a.SetCategoryVolume(0, 71), a.SetCategoryVolume(0, 101),
        a.SetThrottle(1, 2.5), a.SetThrottle(1, -1), a.SetFormatSetting(1, 0, 2), a.SetSpecSetting(0, 3), a.SetCategoryVoice(99, 7))
    return J(changed, a.GetSpeakerSpeed(), a.GetCategoryVolume(0), a.GetThrottle(1), a.GetFormatSetting(1, 0),
        a.GetFormatSetting(0, 0), a.GetSpecSetting(0))
end, "true|true|true|false|true|false|true|true|false|4|71|2.5|2|1|3")

voiceTest("accessibility: targeting set and shared speech queue", function(ctx)
    local a = C_CombatAudioAlert
    ctx.state({ voice = { voices = { { voiceID = 9 } }, combat = { enabled = true } } })
    local added = J(a.AddToKnownTargetingList("player"), a.AddToKnownTargetingList("player"),
        a.RemoveFromKnownTargetingList("player"), a.RemoveFromKnownTargetingList("player"))
    a.SetCategoryVoice(1, 9)
    local got = watch("VOICE_CHAT_TTS_SPEAK_TEXT_UPDATE")
    C_VoiceChat.SpeakText(9, "Ready", 1, 90, true)
    local id = a.SpeakText("Alert", 1, false)
    ctx.advance(0)
    return J(added, a.GetCategoryVoice(1), id, #got)
end, "true|false|true|false|9|2|2")

voiceTest("idle transport and speech permissions are independent of voice login", function(ctx)
    local v = C_VoiceChat
    local function read()
        return J(v.IsEnabled(), v.CanPlayerUseVoiceChat(), v.CanAccessSettings(), v.IsVoiceChatConnected(),
            v.IsLoggedIn(), v.IsTranscriptionAllowed(), v.IsSpeakForMeAllowed())
    end
    local idle = read()
    ctx.state({ voice = { enabled = true, connected = false, loggedIn = true, canAccessSettings = false } })
    local disconnected = read()
    ctx.state({ voice = { enabled = true, canUse = false, loggedIn = false } })
    local denied = read()
    ctx.state({ voice = { enabled = false } })
    local disabled = read()
    ctx.state({ voice = false })
    return J(idle, disconnected == "true|true|false|false|true|false|false",
        denied == "true|false|false|false|false|false|false", disabled == "false|false|false|false|false|false|false",
        idle == read())
end, "true|true|true|true|false|true|true|true|true|true|true")

voiceTest("idle connection does not log the player into voice channels", function(ctx)
    local v = C_VoiceChat
    local idle = J(v.IsVoiceChatConnected(), v.IsLoggedIn(), v.GetCurrentVoiceChatConnectionStatusCode())
    v.Login()
    local pending = J(v.IsVoiceChatConnected(), v.IsLoggedIn())
    ctx.advance(0)
    local joined = J(v.IsVoiceChatConnected(), v.IsLoggedIn())
    v.Logout()
    return J(idle, pending, joined, v.IsVoiceChatConnected(), v.IsLoggedIn())
end, "true|false|0|true|false|true|true|false|false")

voiceTest("login, channel join, activation and logout advance in order", function(ctx)
    local v = C_VoiceChat
    ctx.state({ voice = { enabled = true, availableChannels = { { channelType = 2, channelID = 71, name = "Team" } } } })
    local got = watch("VOICE_CHAT_LOGIN", "VOICE_CHAT_CHANNEL_ACTIVATED", "VOICE_CHAT_LOGOUT")
    local pending = J(v.Login(), v.IsLoggedIn(), v.GetCurrentVoiceChatConnectionStatusCode())
    ctx.advance(0)
    v.RequestJoinChannelByChannelType(2, true)
    v.RequestJoinChannelByChannelType(2, true)
    local joining = J(v.IsLoggedIn(), v.IsChannelJoinPending(2), v.GetActiveChannelID() == nil)
    ctx.advance(0)
    local joined = J(v.IsVoiceChatConnected(), v.IsChannelJoinPending(2), v.GetActiveChannelID(), v.GetChannel(71).name)
    v.Logout()
    ctx.advance(0)
    return J(pending, joining, joined, v.IsLoggedIn(), v.GetChannel(71) == nil, #got, got[1], got[2], got[3])
end, "1|false|1|true|true|true|true|false|71|Team|false|true|3|VOICE_CHAT_LOGIN|0|VOICE_CHAT_CHANNEL_ACTIVATED|71|VOICE_CHAT_LOGOUT|0")

voiceTest("community stream identity, custom channels, transcription and discovery", function(ctx)
    local v = C_VoiceChat
    ctx.state({ voice = { enabled = true, loggedIn = true, transcriptionAllowed = true, shouldDiscover = true,
        channels = { { channelID = 1, channelType = 2, isActive = true } },
        availableChannels = { { channelType = 4, channelID = 8, clubId = 91, streamId = 3, name = "Guild" } } } })
    local discover = v.ShouldDiscoverChannels()
    v.MarkChannelsDiscovered()
    v.RequestJoinAndActivateCommunityStreamChannel(91, 3)
    local pending = J(v.IsChannelJoinPending(4, 91, 3), v.IsChannelJoinPending(4, 91, 4))
    ctx.advance(0)
    local c = v.GetChannelForCommunityStream(91, 3)
    v.ActivateChannelTranscription(c.channelID)
    local active = J(v.GetActiveChannelID(), v.IsTranscribing(), v.GetChannel(1).isActive)
    v.DeactivateChannelTranscription(8)
    v.DeactivateChannel(8)
    v.ActivateChannel(1)
    v.LeaveChannel(8)
    v.CreateChannel("Party")
    ctx.advance(0)
    return J(discover, v.ShouldDiscoverChannels(), pending, active, v.GetActiveChannelID(), v.IsTranscribing(),
        v.GetChannelForCommunityStream(91, 3) == nil, v.GetChannelForChannelType(1).name, v.CreateChannel("Party"))
end, "true|false|true|false|8|true|false|1|false|true|Party|9")

voiceTest("activity follows member IDs within a channel and ignores unchanged snapshots", function(ctx)
    local got = watch("VOICE_CHAT_CHANNEL_MEMBER_SPEAKING_STATE_CHANGED", "VOICE_CHAT_CHANNEL_MEMBER_ENERGY_CHANGED",
        "VOICE_CHAT_CHANNEL_TRANSMIT_CHANGED", "VOICE_CHAT_CHANNEL_MEMBER_REMOVED", "VOICE_CHAT_CHANNEL_MEMBER_ADDED")
    local speaker = { memberID = 1, isSpeaking = false, energy = 0 }
    local first = { channelID = 7, isTransmitting = false, members = { speaker, { memberID = 2 }, { name = "Unknown" } } }
    local second = { channelID = 8, members = { { memberID = 1, isSpeaking = true } } }
    ctx.state({ voice = { channels = { first, second } } })
    first.members = { first.members[2], speaker }
    first.isTransmitting, speaker.isSpeaking, speaker.energy = true, true, .75
    local patch = { voice = { channels = { second, first } } }
    ctx.state(patch)
    ctx.state(patch)
    first.isTransmitting, speaker.isSpeaking, speaker.energy = false, false, 0
    ctx.state(patch)
    first.members[2] = { memberID = 3 }
    ctx.state(patch)
    return J(C_VoiceChat.GetMemberInfo(1, 7) == nil, C_VoiceChat.GetMemberInfo(1, 8).isSpeaking, table.concat(got, ","))
end, "true|true|VOICE_CHAT_CHANNEL_TRANSMIT_CHANGED|7|true,VOICE_CHAT_CHANNEL_MEMBER_SPEAKING_STATE_CHANGED|1|7|true,"
    .. "VOICE_CHAT_CHANNEL_MEMBER_ENERGY_CHANGED|1|7|0.75,VOICE_CHAT_CHANNEL_TRANSMIT_CHANGED|7|false,"
    .. "VOICE_CHAT_CHANNEL_MEMBER_SPEAKING_STATE_CHANGED|1|7|false,VOICE_CHAT_CHANNEL_MEMBER_ENERGY_CHANGED|1|7|0,"
    .. "VOICE_CHAT_CHANNEL_MEMBER_REMOVED|1|7,VOICE_CHAT_CHANNEL_MEMBER_ADDED|3|7")

voiceTest("location mute and volume separate channel-local IDs and moderator flags", function(ctx)
    local v = C_VoiceChat
    ctx.state({ voice = { channels = {
        { channelID = 1, members = { { memberID = 7, guid = "Other", volume = 18 } } },
        { channelID = 2, isActive = true, members = { { memberID = 7, guid = "Peer", isMutedForAll = true, isSilenced = true },
            { memberID = 9, guid = UnitGUID("player") } } },
    } } })
    local got = watch("VOICE_CHAT_CHANNEL_MEMBER_MUTE_FOR_ME_CHANGED", "VOICE_CHAT_CHANNEL_MEMBER_VOLUME_CHANGED")
    local peer = { voiceMemberID = 7, voiceChannelID = 2 }
    v.SetMemberMuted(peer, true)
    v.SetMemberMuted(peer, true)
    v.SetMemberVolume({ guid = "Peer" }, 53)
    local before = J(v.IsPlayerUsingVoice(peer), v.IsMemberMuted(peer), v.GetMemberVolume(peer), v.GetMemberVolume({ guid = "Other" }))
    v.ToggleMemberMuted(peer)
    ctx.advance(0)
    return J(before, v.GetLocalPlayerMemberID(2), v.GetLocalPlayerActiveChannelMemberInfo().memberID, v.IsMemberLocalPlayer(9, 2),
        v.GetMemberID(2, "Peer"), v.IsMemberMuted(peer), v.IsMemberMutedForAll(7, 2), v.IsMemberSilenced(7, 2),
        v.IsMemberMuted({ guid = "missing" }) == nil, #got, got[2])
end, "true|true|53|18|9|9|true|7|false|true|true|true|3|VOICE_CHAT_CHANNEL_MEMBER_VOLUME_CHANGED|7|2|53")

voiceTest("device selection, bounded sliders, PTT, microphone test and personal mute", function(ctx)
    local v = C_VoiceChat
    ctx.state({ voice = { enabled = true, pttPressed = true, inputDevices = { { deviceID = "a", isActive = true }, { deviceID = "b" } },
        outputDevices = { { deviceID = "z" } } } })
    local got = watch("VOICE_CHAT_AUDIO_CAPTURE_STARTED", "VOICE_CHAT_AUDIO_CAPTURE_STOPPED")
    v.SetInputDevice("b")
    v.SetOutputDevice("z")
    v.SetInputDevice("bad")
    v.GetAvailableInputDevices()[2].isActive = false
    v.SetInputVolume(81)
    v.SetOutputVolume(105)
    v.SetMasterVolumeScale(.4)
    v.SetVADSensitivity(53)
    v.SetCommunicationMode(0)
    v.SetMuted(true)
    v.SetDeafened(true)
    local muted = J(v.IsMuted(), v.IsDeafened(), v.GetPTTButtonPressedState())
    v.ToggleDeafened()
    v.ToggleMuted()
    v.BeginLocalCapture(true)
    v.BeginLocalCapture(true)
    v.EndLocalCapture()
    ctx.advance(0)
    return J(v.GetAvailableInputDevices()[1].isActive, v.GetAvailableInputDevices()[2].isActive, v.GetAvailableOutputDevices()[1].isActive,
        v.GetInputVolume(), v.GetOutputVolume(), v.GetMasterVolumeScale(), v.GetVADSensitivity(), v.GetCommunicationMode(), muted,
        v.IsMuted(), v.IsDeafened(), #got)
end, "false|true|true|81|100|0.4|53|0|true|true|true|false|false|2")

voiceTest("parental restrictions prevent login and remote speech samples stop once", function(ctx)
    local v = C_VoiceChat
    ctx.state({ voice = { enabled = true, parentalDisabled = true, parentalMuted = true, silenced = true } })
    local blocked = J(v.IsEnabled(), v.IsParentalDisabled(), v.IsParentalMuted(), v.IsSilenced(), v.CanPlayerUseVoiceChat(), v.Login())
    ctx.state({ voice = { enabled = true, speakForMeAllowed = true, remoteVoices = { { voiceID = 4, name = "Remote" } },
        processes = { { name = "Service", channels = {} } } } })
    local got = watch("VOICE_CHAT_TTS_PLAYBACK_FINISHED")
    v.SpeakRemoteTextSample("Hello")
    v.StopSpeakingText()
    v.StopSpeakingText()
    ctx.advance(0)
    v.GetProcesses()[1].name = "edited"
    return J(blocked, v.CanAccessSettings(), v.IsSpeakForMeAllowed(), v.GetRemoteTtsVoices()[1].voiceID, v.GetProcesses()[1].name, #got, got[1])
end, "true|true|true|true|false|22|true|true|4|Service|1|VOICE_CHAT_TTS_PLAYBACK_FINISHED|1")

test("voice fixture: provider selection gates transcription and restores the previous provider", function()
    T.eq(ok(9, function(ctx)
        local v = C_VoiceChat
        ctx.state({ voice = { providerID = 0, transcriptionAllowed = true, speakForMeAllowed = true, clubErrors = { [14] = 1 } } })
        local switched = J(v.SetActiveVoiceProvider(1), v.GetActiveVoiceProviderID(), v.IsTranscriptionAllowed(), v.IsSpeakForMeAllowed())
        return J(switched, v.RestoreActiveVoiceProvider(), v.GetActiveVoiceProviderID(), v.IsTranscriptionAllowed(),
            v.RestoreActiveVoiceProvider(), v.SetActiveVoiceProvider(42), v.GetJoinClubVoiceChannelError(14))
    end, FOREVER), "returned [true|1|false|false|true|0|true|false|false|1]")
end)

test("chat state: active voice channel and member lookups respect channel identity", function()
    T.eq(ok(9, function(ctx)
        local v = C_VoiceChat
        ctx.state({ voice = { channels = {
            { channelID = 11, channelType = 2, members = { { memberID = 7, name = "First", guid = "Player-1" } } },
            { channelID = 12, channelType = 3, isActive = true, members = { { memberID = 7, name = "Second", guid = "Player-2", portrait = 100 } } },
        } } })
        local tex = CreateFrame("Frame"):CreateTexture()
        v.SetPortraitTexture(tex, 7, 12)
        v.GetChannel(12).members[1].name = "edit"
        assert(v.GetChannelForChannelType(3).channelID == 12 and v.GetMemberInfo(7, 12).memberID == 7)
        local before = J(v.GetActiveChannelType(), v.GetActiveChannelID(), v.GetMemberName(7, 11), v.GetMemberName(7, 12), v.GetMemberGUID(7, 12), tex:GetTexture())
        ctx.state({ voice = false })
        return J(before, v.GetActiveChannelType() == nil, v.GetMemberName(7, 11) == nil)
    end, FOREVER), "returned [3|12|First|Second|Player-2|100|true|true]")
end)

test("chat state: voice enumeration and push to talk return copies and speech requests receive IDs", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local v = C_VoiceChat
            ctx.state({ voice = { voices = { { voiceID = 12, name = "Local" } } } })
            v.GetTtsVoices()[1].name = "edit"
            local keys = { "CTRL", "Q" }
            v.SetPushToTalkBinding(keys)
            keys[1] = "ALT"
            v.GetPushToTalkBinding()[2] = "R"
            local got = watch("VOICE_CHAT_TTS_SPEAK_TEXT_UPDATE")
            v.SpeakText(12, "Ready", 1, 90)
            v.SpeakText(12, "Done", 1, 90, true)
            ctx.advance(0)
            return J(v.GetTtsVoices()[1].name, table.concat(v.GetPushToTalkBinding(), "-"), #got, got[1] ~= got[2])
        end, toc), "returned [Local|CTRL-Q|2|true]")
    end
end)

local function journalTest(name, run, expected)
    test("mount journal: " .. name, function()
        for _, toc in ipairs({ ERA, FOREVER }) do T.eq(ok(9, run, toc), "returned [" .. expected .. "]") end
    end)
end

journalTest("search and collect filters change positions without changing IDs", function(ctx)
    local m = C_MountJournal
    ctx.state({ mounts = { { mountID = 30, name = "Dark Cat", isCollected = false }, { mountID = 5, name = "Dark Horse", isUsable = false },
        { mountID = 4, name = "Wolf" }, { mountID = 15, name = "Dark Wolf", displayed = false } } })
    local got = watch("MOUNT_JOURNAL_SEARCH_UPDATED")
    m.SetSearch("dARk")
    m.SetSearch("dARk")
    ctx.advance(0)
    local found = J(#got, m.GetNumDisplayedMounts(), m.GetDisplayedMountID(2), m.GetNumMounts())
    m.SetCollectedFilterSetting(LE_MOUNT_JOURNAL_FILTER_NOT_COLLECTED, false)
    local one = J(m.GetDisplayedMountID(1), m.GetCollectedFilterSetting(2), m.IsUsingDefaultFilters())
    m.SetCollectedFilterSetting(LE_MOUNT_JOURNAL_FILTER_UNUSABLE, false)
    local empty = m.GetNumDisplayedMounts()
    m.SetDefaultFilters()
    m.SetSearch("")
    return J(found, one, empty, m.GetNumDisplayedMounts(), m.IsUsingDefaultFilters())
end, "1|2|5|4|5|false|false|0|3|true")

journalTest("one-based type and source menus intersect and reject bad indices", function(ctx)
    local m = C_MountJournal
    ctx.state({ mounts = { { mountID = 9, name = "Lion", sourceType = 0, mountType = 0 },
        { mountID = 6, name = "Drake", sourceType = 2, mountType = 1 } } })
    m.SetAllTypeFilters(false)
    m.SetTypeFilter(0, true)
    local before = J(m.IsValidTypeFilter(0), m.IsValidTypeFilter(2), m.IsTypeChecked(1), m.GetNumDisplayedMounts())
    m.SetTypeFilter(2, true)
    m.SetAllSourceFilters(false)
    m.SetSourceFilter(1, true)
    local none = m.GetNumDisplayedMounts()
    m.SetSourceFilter(3, true)
    local after = J(m.IsValidSourceFilter(1), m.IsValidSourceFilter(99), m.IsSourceChecked(3), m.GetDisplayedMountID(1))
    m.SetAllTypeFilters(true)
    m.SetAllSourceFilters(true)
    return J(before, none, after, m.IsUsingDefaultFilters())
end, "false|true|false|0|0|true|false|true|6|true")

journalTest("favorite pickup, random favorite summon, dismiss and fanfare", function(ctx)
    local m = C_MountJournal
    ctx.state({ mounts = { { mountID = 2, name = "Rare", isCollected = false }, { mountID = 7, name = "Blue", needsFanfare = true },
        { mountID = 8, name = "Red", needsFanfare = true } } })
    m.SetIsFavorite(1, true)
    local denied = J(m.GetIsFavorite(1))
    m.SetSearch("blue")
    local count = m.GetNumMountsNeedingFanfare()
    m.ClearFanfare(7)
    m.SetIsFavorite(1, true)
    m.Pickup(1)
    local on = J(m.NeedsFanfare(7), m.NeedsFanfare(8), J(m.GetIsFavorite(1)), GetCursorInfo())
    ClearCursor()
    m.ClearRecentFanfares()
    m.SetSearch("red")
    m.SummonByID(0)
    local riding = J(IsMounted(), (select(4, m.GetMountInfoByID(7))))
    m.Dismiss()
    m.Pickup(0)
    return J(denied, count, on, m.GetNumMountsNeedingFanfare(), riding, IsMounted(), GetCursorInfo())
end, "false|false|2|false|true|true|true|mount|7|0|true|true|false|mount|0")

journalTest("display alternatives are copies and mount links use spell identifiers", function(ctx)
    local m = C_MountJournal
    ctx.state({ mounts = { { mountID = 3, creatureDisplayInfoID = 70, displayed = false },
        { mountID = 22, spellID = 99, itemID = 101, name = "Cat", creatureDisplayInfoID = 71, description = "Fast",
          displays = { { creatureDisplayID = 71, isVisible = false }, { creatureDisplayID = 72, isVisible = true } } } } })
    local rows = m.GetDisplayedMountAllCreatureDisplayInfo(1)
    rows[2].creatureDisplayID = 0
    local id, description = m.GetDisplayedMountInfoExtra(1)
    return J(id, description, rows[1].isVisible, m.GetMountAllCreatureDisplayInfoByID(22)[2].creatureDisplayID,
        m.GetAllCreatureDisplayIDsForMountID(3)[1], m.GetAllCreatureDisplayIDsForMountID(22)[2],
        m.GetMountFromItem(101), m.GetMountFromItem(99) == nil, m.GetMountLink(99), m.GetMountLink(22) == nil)
end, "71|Fast|false|72|70|72|22|true||Hmount:99|h[Cat]|h|true")

journalTest("dynamic flight uses its configured spell and requires unlock", function(ctx)
    local m = C_MountJournal
    ctx.state({ mounts = { dynamicFlightModeSpellID = 80 } })
    local got = watch("UNIT_SPELLCAST_SUCCEEDED")
    m.SwapDynamicFlightMode()
    ctx.state({ mounts = { dynamicFlightModeSpellID = 80, dragonridingUnlocked = true } })
    m.PickupDynamicFlightMode()
    m.SwapDynamicFlightMode()
    ctx.advance(0)
    return J(m.GetDynamicFlightModeSpellID(), #got, got[1]:match("80$"), GetCursorInfo())
end, "80|1|80|spell|1|spell|80")

test("mount journal: equipment respects unlock level, bag stack, pending result and replacement", function()
    T.eq(ok(9, function(ctx)
        local m, loc = C_MountJournal, { bagID = 0, slotIndex = 1 }
        ctx.state({ mounts = { equipmentUnlockLevel = 10, equipmentSuppressed = true, { mountID = 42, name = "Horse" } } })
        ctx.character({ player = { level = 9 }, bags = { [0] = { slots = { { id = 501, count = 2, mountEquipment = true },
            { id = 502, mountEquipment = true }, { id = 503 } } } } })
        local before = J(m.HasDisplayableMount(), m.GetMountEquipmentUnlockLevel(), m.IsItemMountEquipment(loc),
            m.MountEquipmentAvailable(), m.ApplyMountEquipment(loc), m.IsMountEquipmentApplied())
        ctx.character({ player = { level = 10 } })
        local events = watch("MOUNT_EQUIPMENT_APPLY_RESULT")
        local applied = J(m.ApplyMountEquipment(loc), m.ApplyMountEquipment(loc), m.GetAppliedMountEquipmentID(), C_Item.GetStackCount(loc))
        loc.slotIndex = 3
        local denied = m.ApplyMountEquipment(loc)
        loc.slotIndex = 2
        m.ApplyMountEquipment(loc)
        ctx.advance(0)
        return J(before, applied, denied, m.IsMountEquipmentApplied(), m.GetAppliedMountEquipmentID(), C_Item.DoesItemExist(loc),
            m.AreMountEquipmentEffectsSuppressed(), #events, events[1])
    end, FOREVER), "returned [true|10|true|false|false|false|true|false|501|1|false|true|502|false|true|2|MOUNT_EQUIPMENT_APPLY_RESULT|true]")
end)

test("mount and rune state: display indexes, collection and spell IDs are distinct", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local m = C_MountJournal
            ctx.state({ mounts = { dragonridingUnlocked = true,
                { mountID = 8, spellID = 200, displayed = false, dragonriding = true, isCollected = false },
                { mountID = 11, spellID = 210, name = "Drake", dragonriding = true, isActive = true },
                { mountID = 12, spellID = 220, name = "Wolf" },
            } })
            local ids = m.GetCollectedDragonridingMounts()
            local name, spell, _, _, _, _, _, _, _, _, _, id = m.GetDisplayedMountInfo(1)
            local before = J(IsMounted(), name, spell, id, m.GetNumDisplayedMounts(), #ids, ids[1], m.GetMountFromSpell(200), m.IsDragonridingUnlocked())
            ctx.state({ mounts = false })
            return J(before, IsMounted(), m.GetMountFromSpell(210) == nil, m.IsDragonridingUnlocked(), #m.GetCollectedDragonridingMounts())
        end, toc), "returned [true|Drake|210|11|2|1|11|8|true|false|true|false|0]")
    end
end)

test("mount and rune state: mount restrictions, cursor, summon and dismount agree", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local m = C_MountJournal
            ctx.state({ mounts = { { mountID = 9, name = "Wolf", indoorError = "Inside" }, { mountID = 10, name = "Horse" } } })
            local events = watch("PLAYER_MOUNT_DISPLAY_CHANGED")
            PickupCompanion("MOUNT", 2)
            local held = J(GetCursorInfo())
            ClearCursor()
            m.SummonByID(9)
            local blocked = J(IsMounted(), J(m.GetMountUsabilityByID(9, true)), J(m.GetMountUsabilityByID(9, false)))
            m.SummonByID(10)
            local active = IsMounted()
            Dismount()
            Dismount()
            ctx.advance(0)
            return J(held, blocked, active, IsMounted(), (select(4, m.GetMountInfoByID(10))), #events)
        end, toc), "returned [mount|10|false|false|Inside|true|nil|true|false|false|2]")
    end
end)

test("profession census: collapsed rune headers and exclusive categories stay independent", function()
    T.eq(ok(9, function(ctx)
        local e = C_Engraving
        ctx.state({ engravings = { enabled = true, runes = {
            { name = "Ice", equipmentSlot = 5, skillLineAbilityID = 10, learnedAbilitySpellIDs = { 120 } },
            { name = "Wind", equipmentSlot = 5, skillLineAbilityID = 20, learnedAbilitySpellIDs = { 130 }, owned = false },
            { name = "Rain", equipmentSlot = 7, skillLineAbilityID = 30 },
        } } })
        e.AddCategoryFilter(5)
        local a = J(e.HasCategoryFilter(5), #e.GetRuneCategories(true, true), #e.GetRunesForCategory(5, true))
        e.ClearCategoryFilter(5)
        e.AddCategoryFilter(7)
        e.AddExclusiveCategoryFilter(5)
        local b = J(e.GetExclusiveCategoryFilter(), #e.GetRuneCategories(true, true), #e.GetRuneCategories(false, true),
            #e.GetRunesForCategory(5, false), J(e.GetNumRunesKnown(5)))
        e.ClearAllCategoryFilters()
        e.ClearExclusiveCategoryFilter()
        return J(a, b, e.GetExclusiveCategoryFilter(), e.HasCategoryFilter(7), J(e.GetNumRunesKnown()),
            e.IsKnownRuneSpell(120), e.IsKnownRuneSpell(130), e.IsKnownRuneSpell(10))
    end, ERA), "returned [true|2|0|5|1|2|2|1|2|nil|false|2|3|true|false|false]")
end)

test("profession census: rune targeting validates ownership and item slot without changing gear", function()
    T.eq(ok(9, function(ctx)
        local e = C_Engraving
        ctx.state({ engravings = { enabled = true, runes = {
            { name = "Ice", equipmentSlot = 5, skillLineAbilityID = 10 },
            { name = "Rain", equipmentSlot = 7, skillLineAbilityID = 30, owned = false },
        } } })
        ctx.character({ bags = { [0] = { slots = { { id = 900, engravable = true, equipLoc = "INVTYPE_CHEST" },
            { id = 901, engravable = true, equipLoc = "INVTYPE_LEGS" } } } } })
        local events = watch("ENGRAVING_MODE_CHANGED", "ENGRAVING_TARGETING_MODE_CHANGED")
        e.SetEngravingModeEnabled(true)
        e.SetEngravingModeEnabled(true)
        e.CastRune(30)
        local rejected = e.GetCurrentRuneCast() == nil
        e.CastRune(10)
        e.GetCurrentRuneCast().name = "changed"
        local a = J(e.GetEngravingModeEnabled(), e.GetCurrentRuneCast().name, e.IsInventorySlotEngravableByCurrentRuneCast(0, 1),
            e.IsInventorySlotEngravableByCurrentRuneCast(0, 2), e.GetRuneForInventorySlot(0, 1) == nil)
        e.SetEngravingModeEnabled(false)
        ctx.advance(0)
        return J(rejected, a, e.GetCurrentRuneCast() == nil, e.GetEngravingModeEnabled(), #events)
    end, ERA), "returned [true|true|Ice|true|false|true|true|false|4]")
end)

test("profession census: disabled engraving cannot enter targeting mode", function()
    T.eq(ok(9, function(ctx)
        ctx.state({ engravings = { enabled = false, runes = { { equipmentSlot = 5, skillLineAbilityID = 10 } } } })
        C_Engraving.SetEngravingModeEnabled(true)
        C_Engraving.CastRune(10)
        return J(C_Engraving.GetEngravingModeEnabled(), C_Engraving.GetCurrentRuneCast() == nil,
            C_Engraving.IsInventorySlotEngravableByCurrentRuneCast(0, 1))
    end, ERA), "returned [false|true|false]")
end)

test("profession census: profession tab, path and perk IDs use independent copied records", function()
    T.eq(ok(9, function(ctx)
        local p = C_ProfSpecs
        ctx.character({ traits = { profSpecs = { defaultSkillLine = 10, reminderName = "Craft",
            lines = { [10] = { configID = 5, tabIDs = { 3 }, currencyName = "Knowledge", enabled = false, errorReason = "Level" } },
            tabs = { [3] = { name = "Forge", rootNodeID = 7, highlights = {} } },
            paths = { [7] = { children = { 8 }, spendEntry = 13, unlockEntry = 14, currencyID = 6, description = "Tools",
                sourceText = "Trainer", perks = { { perkID = 41, isMajorPerk = true } } } },
            perks = { [41] = { entryID = 16, description = "Bonus", unlockRank = 2, pathID = 7 } } } } })
        p.GetTabInfo(3).name = "changed"
        p.GetChildrenForPath(7)[1] = 0
        p.GetPerksForPath(7)[1].perkID = 0
        return J(p.GetDefaultSpecSkillLine(), p.SkillLineHasSpecialization(10), p.GetConfigIDForSkillLine(10),
            p.GetSpecTabIDsForSkillLine(10)[1], p.GetTabInfo(3).name, p.GetRootPathForTab(3), p.GetChildrenForPath(7)[1],
            p.GetPerksForPath(7)[1].perkID, p.GetEntryIDForPerk(41), p.GetUnlockRankForPerk(41), p.GetSpendEntryForPath(7),
            p.GetUnlockEntryForPath(7), p.GetSpendCurrencyForPath(7), p.GetDescriptionForPath(7), p.GetDescriptionForPerk(41),
            p.GetSourceTextForPath(7, 5), p.GetNewSpecReminderProfName(), p.ShouldShowSpecTab(),
            p.GetSpecTabInfo().enabled, p.GetSpecTabInfo().errorReason)
    end, FOREVER), "returned [10|true|5|3|Forge|7|8|41|16|2|13|14|6|Tools|Bonus|Trainer|Craft|true|false|Level]")
end)

test("profession census: points and perk states follow staged ranks, rollback and commit", function()
    T.eq(ok(9, function(ctx)
        local p, t = C_ProfSpecs, C_Traits
        ctx.character({ traits = { profSpecs = { defaultSkillLine = 10,
            lines = { [10] = { configID = 5, tabIDs = { 3 }, currencyID = 6, currencyName = "Knowledge" } },
            tabs = { [3] = { rootNodeID = 7 } }, paths = { [7] = { unlockEntry = 14 } },
            perks = { [41] = { unlockRank = 1, pathID = 7 } } },
            configs = { [5] = { treeID = 3, currencies = { [3] = { { traitCurrencyID = 6, quantity = 1 } } },
                nodes = { [7] = { maxRanks = 1, entryIDs = { 14 }, costs = { { ID = 6, amount = 1 } } } } } } } })
        local a = J(p.GetStateForTab(3, 5), p.CanUnlockTab(3, 5), p.GetStateForPath(7, 5), p.GetStateForPerk(41, 5),
            p.ShouldShowPointsReminder(), p.GetCurrencyInfoForSkillLine(10).currencyName)
        t.PurchaseRank(5, 7)
        local b = J(p.GetStateForTab(3, 5), p.CanRefundPath(7, 5), p.GetStateForPath(7, 5), p.GetStateForPerk(41, 5),
            p.ShouldShowPointsReminderForSkillLine(10), p.GetCurrencyInfoForSkillLine(10).numAvailable)
        t.RollbackConfig(5)
        local rank = p.GetStateForPerk(41, 5)
        t.PurchaseRank(5, 7)
        t.CommitConfig(5)
        return J(a, b, rank, p.GetStateForPerk(41, 5), p.CanUnlockTab(3, 5), p.GetStateForTab(3, 99))
    end, FOREVER), "returned [2|true|0|0|true|Knowledge|1|true|2|1|false|0|0|2|false|0]")
end)

test("profession census: no specialization returns empty catalogs and locked states", function()
    T.eq(ok(9, function(ctx)
        local p = C_ProfSpecs
        return J(p.GetDefaultSpecSkillLine(), p.GetTabInfo(1), p.SkillLineHasSpecialization(10), p.ShouldShowSpecTab(),
            p.GetStateForPath(7, 1), p.GetStateForPerk(1, 1), #p.GetPerksForPath(7), #p.GetSpecTabIDsForSkillLine(10),
            p.GetCurrencyInfoForSkillLine(10).numAvailable, p.CanRefundPath(7, 1), p.CanUnlockTab(3, 1))
    end, FOREVER), "returned [nil|nil|false|false|0|0|0|0|0|false|false]")
end)

test("mount and rune state: Era engraving categories, ownership, search and equipped filtering", function()
    T.eq(ok(9, function(ctx)
        local e = C_Engraving
        local chest = { skillLineAbilityID = 31, equipmentSlot = 5, name = "Frost", learnedAbilitySpellIDs = { 400 } }
        ctx.state({ engravings = { enabled = true, [5] = chest, runes = {
            chest, { skillLineAbilityID = 32, equipmentSlot = 5, name = "Fire", owned = false },
            { skillLineAbilityID = 33, equipmentSlot = 10, name = "Light" },
            { skillLineAbilityID = 34, equipmentSlot = 7, name = "Shield", owned = false },
        } } })
        e.RefreshRunesList()
        e.GetRunesForCategory(5, true)[1].learnedAbilitySpellIDs[1] = 99
        local before = J(table.concat(e.GetRuneCategories(false, true), ","), #e.GetRuneCategories(false, false),
            #e.GetRunesForCategory(5, false), #e.GetRunesForCategory(5, true), e.GetRunesForCategory(5, true)[1].learnedAbilitySpellIDs[1],
            e.IsEquipmentSlotEngravable(5), e.IsRuneEquipped(31), e.IsRuneEquipped(400))
        e.SetSearchFilter("lig")
        local search = J(table.concat(e.GetRuneCategories(true, true), ","), #e.GetRuneCategories(false, true))
        e.SetSearchFilter("")
        e.EnableEquippedFilter(true)
        return J(before, search, table.concat(e.GetRuneCategories(true, true), ","))
    end, ERA), "returned [5,10|3|2|1|400|true|true|false|10|2|5]")
end)

test("mount and rune state: inventory engravings follow items and do not count as equipped", function()
    T.eq(ok(9, function(ctx)
        local e = C_Engraving
        ctx.state({ engravings = { enabled = true } })
        ctx.character({ bags = { [0] = { slots = { { id = 90, rune = { skillLineAbilityID = 81, name = "Guard" } }, { id = 91, engravable = true } } } } })
        local before = J(e.IsInventorySlotEngravable(0, 1), e.IsInventorySlotEngravable(0, 2), e.GetRuneForInventorySlot(0, 2) == nil, e.IsRuneEquipped(81))
        C_Container.PickupContainerItem(0, 1)
        C_Container.PickupContainerItem(0, 3)
        return J(before, e.IsInventorySlotEngravable(0, 1), e.GetRuneForInventorySlot(0, 3).name)
    end, ERA), "returned [true|true|true|false|false|Guard]")
end)

for _,toc in ipairs({ERA,FOREVER}) do
    test("totem lifetime: "..toc.." changed slots publish in order and expire independently",function()
        T.eq(ok(9,function(ctx)
            local events=watch("PLAYER_TOTEM_UPDATE")
            ctx.character({player={totems={[3]={name="Late",start=GetTime(),duration=4},
                [1]={name="Early",start=GetTime(),duration=1}}}})
            ctx.advance(1)
            local first=J(GetTotemInfo(1),GetTotemInfo(3),#events)
            ctx.advance(3)
            return J(first,GetTotemInfo(3),table.concat(events,","))
        end,toc),"returned [false|true|3|false|PLAYER_TOTEM_UPDATE|1,PLAYER_TOTEM_UPDATE|3,PLAYER_TOTEM_UPDATE|1,PLAYER_TOTEM_UPDATE|3]")
    end)
    test("totem lifetime: "..toc.." countdown and expiry ignore manual dismissal restrictions",function()
        T.eq(ok(9,function(ctx)
            ctx.character({player={totems={[3]={name="Ward",start=GetTime(),duration=5,cannotDismiss=true}}}})
            local events=watch("PLAYER_TOTEM_UPDATE")
            DestroyTotem(3)
            ctx.advance(2)
            local before=J(GetTotemCannotDismiss(3),GetTotemTimeLeft(3),GetTotemDuration(3):GetRemainingDuration(),#events)
            ctx.advance(3)
            return J(before,GetTotemInfo(3),GetTotemCannotDismiss(3)==nil,GetTotemTimeLeft(3)==nil,
                GetTotemDuration(3)==nil,GetNumTotemSlots(),#events,events[1])
        end,toc),"returned [true|3|3|0|false|true|true|true|3|1|PLAYER_TOTEM_UPDATE|3]")
    end)
    test("totem lifetime: "..toc.." targeting and replacement keep slot identity",function()
        T.eq(ok(9,function(ctx)
            ctx.character({player={totems={{name="Old",start=GetTime(),duration=2}}}})
            ctx.advance(1)
            ctx.character({player={totems={{name="New",start=GetTime(),duration=6}}}})
            local updates=watch("PLAYER_TOTEM_UPDATE")
            local targets=watch("PLAYER_TARGET_CHANGED")
            TargetTotem(1); TargetTotem(1); TargetTotem(2)
            ctx.advance(1)
            local before=J(UnitName("target"),UnitIsPlayer("target"),#targets,GetTotemCannotDismiss(1),GetTotemTimeLeft(1),#updates)
            DestroyTotem(1)
            ctx.advance(6)
            return J(before,UnitExists("target"),#targets,#updates)
        end,toc),"returned [New|false|1|false|5|0|false|2|1]")
    end)
end

test("totem lifetime: malformed slot timers fail before state replacement",function()
    charError({player={totems={{duration="later"}}}},"totem.duration")
    charError({player={totems={{cannotDismiss=1}}}},"totem.cannotDismiss")
end)

test("mount and rune state: sparse totem slots and multicast choices survive dismissal", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ player = { totemSlots = 4, totems = { [3] = { name = "Air", start = 2, duration = 8 } },
                multiCastTotemSpells = { [3] = { 40, 41 } } } })
            local events = watch("PLAYER_TOTEM_UPDATE")
            local before = GetTotemInfo(3)
            DestroyTotem(3)
            DestroyTotem(3)
            return J(before, GetNumTotemSlots(), (GetTotemInfo(3)), J(GetMultiCastTotemSpells(3)), select("#", GetMultiCastTotemSpells(1)), #events, events[1])
        end, toc), "returned [true|4|false|40|41|0|1|PLAYER_TOTEM_UPDATE|3]")
    end
end)

test("mount and rune state: Forever rune counts retain zero and absent slots", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ player = { runes = { { count = 2 }, { count = 0, ready = false } } } })
        return J(GetRuneCount(1), GetRuneCount(2), select("#", GetRuneCount(3)))
    end, FOREVER), "returned [2|0|0]")
end)

test("social requests: Era friends use numeric game account IDs for cooperation", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ player = { faction = "Alliance" }, social = { bnet = { { bnetAccountID = 41, games = {
            { gameAccountID = 11, realmID = 8, factionName = "Alliance" },
            { gameAccountID = 12, realmID = 0, factionName = "Alliance" },
            { gameAccountID = 13, realmID = 7, factionName = "Horde" },
        } } } } })
        local can = CanCooperateWithGameAccount
        return J(can(11), can(12), can(13), can(41), can(nil))
    end, ERA), "returned [true|false|false|false|false]")
end)

test("social requests: Battle.net GUID selects the matching game and realm, not the first game", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ player = { realmID = 7, faction = "Alliance" }, social = { bnet = { { bnetAccountID = 41, games = {
            { gameAccountID = 10, playerGuid = "Player-1", realmID = 8, hasRealmInfo = true, factionName = "Horde" },
            { gameAccountID = 11, playerGuid = "Player-2", realmID = 7, hasRealmInfo = true, factionName = "Alliance" },
        } } } } })
        local b = C_BattleNet
        local a = b.GetAccountInfoByGUID("Player-2")
        local before = J(a.bnetAccountID, a.gameAccountInfo.gameAccountID, b.IsGameAccountOnSameRealm(10), b.IsGameAccountOnSameRealm(11),
            CanCooperateWithGameAccount(a), CanCooperateWithGameAccount(b.GetAccountInfoByGUID("Player-1")))
        a.gameAccountInfo.realmID = 99
        ctx.character({ player = { realmID = 8 } })
        return J(before, b.IsGameAccountOnSameRealm(11), b.GetAccountInfoByGUID("Player-2").gameAccountInfo.realmID, b.GetAccountInfoByGUID("missing") == nil)
    end, FOREVER), "returned [41|11|false|true|true|false|false|7|true]")
end)

test("chat census: line IDs, channel roster and icons stay independent", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local c = C_ChatInfo
            ctx.character({ channels = { { name = "Trade", roster = { { name = "Scout", moderator = true, guid = "Player-7" } } } } })
            ctx.state({ chat = { lines = { [91] = { name = "Scout", guid = "Player-7" } }, reservedWindows = 3 } })
            local icons = c.ReplaceIconAndGroupExpressions("{star} {rt8}")
            return J(c.IsValidChatLine(1), c.IsValidChatLine(91), c.GetChatLineSenderGUID(91), c.GetChatLineSenderName(91),
                c.GetNumReservedChatWindows(), c.GetChatTypeName(ChatTypeInfo.SAY.id), c.IsPartyChannelType(Enum.ChatChannelType.PrivateParty),
                c.IsPartyChannelType(Enum.ChatChannelType.Custom), icons:find("Icon_8", 1, true) ~= nil,
                c.ReplaceIconAndGroupExpressions("{star}", true), GetNumChannelMembers(1), c.GetChannelRosterInfo(1, 1))
        end, toc), "returned [false|true|Player-7|Scout|3|SAY|true|false|true|{star}|1|Scout|false|true|Player-7]")
    end
end)

test("chat census: caution decisions are single use and emote cancellation clears state", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local c = C_ChatInfo
            ctx.state({ chat = { cautionary = { [7] = { text = "keep" }, [8] = { text = "drop" } } }, flags = { chatLockdown = true } })
            c.DropCautionaryChatMessage(8)
            c.SendCautionaryChatMessage(8)
            c.SendCautionaryChatMessage(7)
            c.SendCautionaryChatMessage(7)
            local a = J(c.PerformEmote("WAVE", "Scout"), ctx.state().chat.emote.target)
            c.CancelEmote()
            local state = ctx.state().chat
            return J(a, state.emote == nil, #state.sent, state.sent[1].text, c.AreOutgoingAddonChatMessagesRestricted(), c.IsValidCombatFilterName(""))
        end, toc), "returned [true|Scout|true|1|keep|true|false]")
    end
end)

test("chat census: Forever regional service and mentor channel are overrideable", function()
    T.eq(ok(9, function(ctx)
        local c = C_ChatInfo
        local idle = J(c.IsRegionalServiceAvailable(), c.GetMentorChannelID())
        ctx.state({ chat = { regionalService = false, mentorChannelID = 17 } })
        return J(idle, c.IsRegionalServiceAvailable(), c.GetMentorChannelID())
    end, FOREVER), "returned [true|0|false|17]")
end)

for _, toc in ipairs({ERA, FOREVER}) do
    test("channel notices: " .. toc .. " require an active channel and retain sender fields", function()
        T.eq(ok(9, function(ctx)
            local f, got = CreateFrame("Frame"), {}
            local kinds = { "CHANNEL_JOIN", "CHANNEL_LEAVE", "CHANNEL_NOTICE", "CHANNEL_NOTICE_USER" }
            for _, kind in ipairs(kinds) do f:RegisterEvent("CHAT_MSG_" .. kind) end
            f:SetScript("OnEvent", function(_, event, ...)
                local a = { ... }
                assert(a[4] == "1. GuildRun" and a[8] == 1 and a[9] == "GuildRun")
                assert(C_ChatInfo.GetChatLineText(a[11]) == a[1])
                got[#got + 1] = J(event, a[1], a[2], a[5])
            end)
            ctx.character({ channels = { { name = "GuildRun" }, { name = "Muted", disabled = true } } })
            for id, kind in ipairs(kinds) do
                local row = { distribution = kind, lineID = id, text = ({ "", "", "YOU_JOINED", "KICKED" })[id] }
                if id ~= 3 then row.name, row.guid = "Scout", "Player-1-4" end
                if id == 4 then row.playerName2 = "Guest" end
                assert(not pcall(ctx.state, { incomingChat = row }))
                for _, channel in ipairs({ "Missing", "Muted", "GuildRun" }) do
                    row.channel = channel
                    ctx.state({ incomingChat = row })
                end
            end
            return table.concat(got, ",")
        end, toc), "returned [CHAT_MSG_CHANNEL_JOIN||Scout|,CHAT_MSG_CHANNEL_LEAVE||Scout|,"
            .. "CHAT_MSG_CHANNEL_NOTICE|YOU_JOINED||,CHAT_MSG_CHANNEL_NOTICE_USER|KICKED|Scout|Guest]")
    end)
    test("channel display: " .. toc .. " headers and inactive rows are separate from local IDs", function()
        T.eq(ok(9, function(ctx)
            -- Synthetic names and rows exercise the recorded active/display counts.
            local c = C_ChatInfo
            local rows = { { name = "General", zoneChannelID = c.GetGeneralChannelID and c.GetGeneralChannelID() or 1,
                owner = true, roster = { {name = "Guest", moderator = true} } }, { name = "Other", moderator = true },
                { name = "Third" }, display = { {name = "Group", header = true, category = "CHANNEL_CATEGORY_GROUP"},
                    {name = "World", header = true}, "General", {name = "Inactive"}, "Other" } }
            if c.GetGeneralChannelLocalID then
                rows[4], rows[5] = {name = "Fourth"}, {name = "Fifth"}
                table.insert(rows.display, {name = "Custom", header = true})
            end
            ctx.character({ channels = rows })
            local snapshot = J(c.GetNumActiveChannels(), GetNumDisplayChannels(), GetNumGroupChannels(),
                select("#", GetChannelList()), c.GetGeneralChannelLocalID and c.GetGeneralChannelLocalID() or "-")
            local name, header, _, id, count, active, category = GetChannelDisplayInfo(3)
            local roster = c.GetChannelRosterInfo(3, 1)
            SetSelectedDisplayChannel(3)
            local rights = J(GetSelectedDisplayChannel(), IsDisplayChannelOwner(), IsDisplayChannelModerator())
            SetSelectedDisplayChannel(5)
            c.SwapChatChannelsByChannelIndex(1, 2)
            local updated = J((select(4, GetChannelDisplayInfo(3))), (select(6, GetChannelDisplayInfo(4))),
                IsDisplayChannelOwner(), IsDisplayChannelModerator())
            LeaveChannelByName("Other")
            return J(snapshot, name, header, id, count, active, category, roster, rights, updated,
                GetSelectedDisplayChannel(), IsDisplayChannelModerator(), GetChannelDisplayInfo(100) == nil)
        end, toc), "returned [" .. (toc == ERA and "3|6|1|9|-" or "5|9|1|15|1")
            .. "|General|false|1|1|true|CHANNEL_CATEGORY_WORLD|Guest|3|true|true|2|false|false|true|0|false|true]")
    end)
end

test("chat census: Forever General has one nullable local index", function()
    T.eq(ok(9, function(ctx)
        local c = C_ChatInfo
        ctx.character({ channels = {} })
        local count = select("#", c.GetGeneralChannelLocalID())
        ctx.character({ channels = { { name = "General", zoneChannelID = c.GetGeneralChannelID() } } })
        local joined = c.GetGeneralChannelLocalID()
        LeaveChannelByName("General")
        return J(count, joined, c.GetGeneralChannelLocalID())
    end, FOREVER), "returned [1|1|nil]")
end)

test("chat census: Forever channel IDs and languages use current character", function()
    T.eq(ok(9, function(ctx)
        local c = C_ChatInfo
        ctx.character({ player = { languages = { { name = "Common", id = 7 } } },
            channels = { { name = "Raid" }, { name = "General", zoneChannelID = 9 } } })
        ctx.state({ chat = { generalChannelID = 9, mentorChannelID = 17, whisperStatus = { ["Player-44"] = 3 },
            defaultZoneChannels = { { name = "General", zoneChannelID = 9 }, { name = "Trade", zoneChannelID = 2 } } } })
        local got = watch("CAN_LOCAL_WHISPER_TARGET_RESPONSE")
        c.RequestCanLocalWhisperTarget("Player-44")
        ctx.advance(0)
        c.ResetDefaultZoneChannels()
        return J(c.GetGeneralChannelID(), c.GetGeneralChannelLocalID(), c.GetMentorChannelID(), c.GetNumActiveChannels(),
            c.CanPlayerSpeakLanguage(7), c.CanPlayerSpeakLanguage(8), c.GetColorForChatType("SAY").r, got[1])
    end, FOREVER), "returned [9|2|17|3|true|false|1|CAN_LOCAL_WHISPER_TARGET_RESPONSE|Player-44|3]")
end)

test("chat census: Battle.net presence and game data distinguish parent and game IDs", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local b, r = C_BattleNet, Enum.SendAddonMessageResult
            ctx.state({ chat = { addonRestricted = false } })
            ctx.character({ social = { connected = true, self = { isRealIDEnabled = true }, bnet = {
                { bnetAccountID = 42, games = { { gameAccountID = 2, isOnline = true }, { gameAccountID = 3 } } } } } })
            b.SetAFK(true)
            local afk = select(5, BNGetInfo())
            b.SetDND(true)
            local _, _, _, _, away, busy = BNGetInfo()
            local first = b.AreHighResTexturesInstalled()
            b.InstallHighResTextures()
            return J(afk, away, busy, b.AreRealIDFriendsEnabled(), first, b.AreHighResTexturesInstalled(),
                b.SendGameData(42, "X", "x") == r.TargetOffline, b.SendGameData(3, "X", "x") == r.TargetOffline,
                b.SendGameData(2, "X", "x") == r.Success, #ctx.character().social.gameData)
        end, toc), "returned [true|false|true|true|false|true|true|true|true|1]")
    end
end)

test("chat census: Forever Battle.net search preserves friend indices and copied tags", function()
    T.eq(ok(9, function(ctx)
        local b = C_BattleNet
        ctx.character({ social = { connected = true, invites = { { inviteID = 77, accountName = "Test" } },
            bnet = { { bnetAccountID = 55, accountName = "Other" }, { bnetAccountID = 42, accountName = "Scout", online = true,
                friendLevel = Enum.BattleNetFriendLevel.Title, games = { { characterName = "Guide" } } } } } })
        local tags = { Enum.BattleNetFriendTag.HealerRole }
        b.SetFriendTags(42, tags)
        tags[1] = 0
        b.SetCustomTitleFriendName(42, "Alias")
        local found = b.SearchFriends({ searchText = "gui", isOnline = true, tags = { Enum.BattleNetFriendTag.HealerRole } })
        b.GetFriendInviteInfo(1).inviteID = 2
        b.SetBlocked(42, true)
        local blocked = J(BNIsBlocked(42), BNGetNumBlocked(), BNGetBlockedInfo(1))
        b.SetBlocked(42, false)
        b.BNCheckBattleTagInviteToRecentAlly("Player-7")
        b.SendVerifiedBattleNetFriendInvite()
        b.SendVerifiedBattleNetFriendInvite()
        return J(#found, found[1], #b.SearchFriends({ searchText = "guide", isOffline = true }), b.GetCustomTitleFriendName(42),
            b.GetFriendInviteInfo(1).inviteID, blocked, BNIsBlocked(42), #ctx.character().social.sentInvites,
            b.GetFriendLevelFromInviteText("user@example.com") == Enum.BattleNetFriendLevel.RealID)
    end, FOREVER), "returned [1|2|0|Alias|77|true|1|42|Scout|false|1|true]")
end)

test("social requests: legacy Battle.net forwarding keeps account whispers and game invitations separate", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ social = { connected = true, self = { bnetAccountID = 1 }, bnet = { { bnetAccountID = 9, games = {
                { gameAccountID = 71, playerGuid = "Player-3", isOnline = true }, { gameAccountID = 72, isOnline = false },
            } } } } })
            local got = watch("BN_CUSTOM_MESSAGE_CHANGED")
            local success = C_BattleNet.SetCustomMessage("Ready")
            local sent = select("#", BNSendWhisper(9, "Hello"))
            BNSendWhisper(71, "wrong ID")
            BNInviteFriend(71)
            BNRequestInviteFriend(71)
            C_BattleNet.InviteFriend(72)
            C_BattleNet.InviteFriend(9)
            local requests = ctx.character().social.gameInvites
            local before = J(success, (select(4, BNGetInfo())), #got, sent, #ctx.state().whispers, ctx.state().whispers[1].id,
                #requests, requests[1].gameAccountID, requests[1].request, requests[2].request)
            ctx.character({ social = false })
            return J(before, C_BattleNet.SetCustomMessage("offline"))
        end, toc), "returned [true|Ready|1|0|1|9|2|71|false|true|false]")
    end
end)

test("social requests: Era legacy GUID lookup returns the matching game and parent account", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ social = { bnet = { { bnetAccountID = 9, games = {
            { gameAccountID = 71, playerGuid = "Player-3" },
            { gameAccountID = 72, playerGuid = "Player-4", characterName = "Scout", isOnline = true },
        } } } } })
        local _, name, client, _, _, _, _, _, _, _, _, _, _, _, online, game, account = BNGetGameAccountInfoByGUID("Player-4")
        return J(name, client, online, game, account, (BNGetGameAccountInfoByGUID("Player-5")))
    end, ERA), "returned [Scout|WoW|true|72|9|nil]")
end)

test("social requests: Forever confirms a request to join with the selected roles", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ social = { connected = true, bnet = { { bnetAccountID = 9, games = {
            { gameAccountID = 71, isOnline = true }, { gameAccountID = 72, isOnline = false },
        } } } } })
        ConfirmBNRequestInviteFriend(9, true, false, true)
        ConfirmBNRequestInviteFriend(72, true, false, true)
        ConfirmBNRequestInviteFriend(71, true, false, true)
        local invites = ctx.character().social.gameInvites
        if not invites then return "missing invite" end
        local invite = invites[1]
        return J(#invites, invite.gameAccountID, invite.request, invite.tank, invite.healer, invite.dps)
    end, FOREVER), "returned [1|71|true|true|false|true]")
end)

test("social requests: quick join filters independently and returns fresh nested rows", function()
    T.eq(ok(9, function(ctx)
        local q = C_SocialQueue
        ctx.character({ social = { groups = {
            { groupGUID = "A", canJoin = true, members = { { guid = "Player-1" } }, queues = { { clientID = 20, queueData = { queueType = 3 } } } },
            { groupGUID = "B", canJoin = false, queues = { { clientID = 21 } } },
            { groupGUID = "C", canJoin = true }, { groupGUID = "D", canJoin = false },
        } } })
        q.GetGroupMembers("A")[1].guid = "changed"
        q.GetGroupQueues("A")[1].queueData.queueType = 99
        local before = J(table.concat(q.GetAllGroups()), table.concat(q.GetAllGroups(true)), table.concat(q.GetAllGroups(false, true)),
            table.concat(q.GetAllGroups(true, true)), q.GetGroupMembers("A")[1].guid, q.GetGroupQueues("A")[1].queueData.queueType,
            #q.GetGroupQueues("C"), (q.GetGroupForPlayer("Player-1")), (select(2, q.GetGroupInfo("A"))))
        ctx.character({ social = false })
        return J(before, #q.GetAllGroups(), select("#", q.GetGroupQueues("A")), select("#", q.GetGroupMembers("A")))
    end, FOREVER), "returned [A|AB|AC|ABCD|Player-1|3|0|A|1|0|0|0]")
end)

test("social requests: guild authority and party threshold gate requests without changing membership", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ guild = { name = "Guild", canInvite = true, party = { present = 3, required = 3, xpMultiplier = 1 } } })
            local got = watch("GUILD_PARTY_STATE_UPDATED")
            GuildInvite("First")
            C_GuildInfo.Invite("Second")
            RequestGuildPartyState()
            ctx.advance(0)
            local names = table.concat(ctx.character().guild.invites, ",")
            ctx.character({ guild = { name = "Guild", canInvite = false } })
            GuildInvite("Third")
            RequestGuildPartyState()
            ctx.advance(0)
            return J(names, ctx.character().guild.invites == nil, GetNumGuildMembers(), table.concat(got, ","))
        end, toc), "returned [First,Second|true|0|GUILD_PARTY_STATE_UPDATED|true,GUILD_PARTY_STATE_UPDATED|false]")
    end
end)

test("guild gaps: requests can be declined, canceled and accepted on both clients", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local invitation = { inviter = "Inviter", guild = { name = "Guild", rank = "Recruit", members = { { name = "Inviter", online = true } } } }
            local got = watch("GUILD_INVITE_REQUEST", "GUILD_INVITE_CANCEL", "PLAYER_GUILD_UPDATE", "GUILD_ROSTER_UPDATE")
            SetAutoDeclineGuildInvites(true)
            ctx.character({ guildInvitation = invitation })
            AcceptGuild()
            local ignored = not IsInGuild() and #got == 0
            SetAutoDeclineGuildInvites(false)
            ctx.character({ guildInvitation = invitation })
            DeclineGuild()
            AcceptGuild()
            local declined = IsInGuild()
            ctx.character({ guildInvitation = invitation })
            ctx.character({ guildInvitation = false })
            AcceptGuild()
            local canceled = IsInGuild()
            ctx.character({ guildInvitation = invitation })
            AcceptGuild()
            AcceptGuild()
            return J(ignored, declined, canceled, IsInGuild(), GetGuildInfo("player"), GetNumGuildMembers(), #got,
                got[1], got[3], got[5], got[6])
        end, toc), "returned [true|false|false|true|Guild|1|6|GUILD_INVITE_REQUEST|Inviter|Guild|0||nil|nil|GUILD_INVITE_CANCEL|PLAYER_GUILD_UPDATE|player|GUILD_ROSTER_UPDATE|false]")
    end
end)

test("guild gaps: a leader buys the next bank tab with guild funds", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ money = 800, guild = { name = "Guild", rankIndex = 1,
            bank = { money = 100, tabCost = 50, tabCosts = { [3] = 90 }, tabs = { { name = "Original" } } } } })
        local got = watch("GUILDBANK_UPDATE_TABS", "GUILDBANK_UPDATE_MONEY", "PLAYER_MONEY")
        BuyGuildBankTab()
        local blocked = GetNumGuildBankTabs()
        local guild = ctx.character().guild
        guild.rankIndex = 0
        ctx.character({ guild = guild })
        BuyGuildBankTab()
        BuyGuildBankTab()
        return J(blocked, GetNumGuildBankTabs(), GetGuildBankTabInfo(1), GetGuildBankMoney(), GetMoney(),
            GetGuildBankTabCost(), table.concat(got, ","))
    end, FOREVER), "returned [1|2|Original|50|800|90|GUILDBANK_UPDATE_TABS,GUILDBANK_UPDATE_MONEY]")
end)

test("guild gaps: trade skill roster rows and reputation read from fixtures", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local idle = GetNumGuildTradeSkill()
            ctx.character({ guild = { name = "Guild", tradeSkills = {
                { skillID = 164, isCollapsed = false, headerName = "Blacksmithing", numOnline = 1, numVisible = 1, numPlayers = 1 },
                { playerName = "Ari", playerNameWithRealm = "Ari-Realm", skill = 75 },
            } }, tradeskill = { guildEnabled = true },
                reputation = { factions = { { factionID = 1168, name = "Guild", description = "Guild standing",
                    standingID = 4, min = 0, max = 3000, value = 120 } } } })
            local got = watch("GUILD_TRADESKILL_UPDATE")
            QueryGuildRecipes()
            local faction = GetGuildFactionInfo and J(GetGuildFactionInfo()) or "absent"
            return J(idle, GetNumGuildTradeSkill(), J(GetGuildTradeSkillInfo(1)), (select(8, GetGuildTradeSkillInfo(2))),
                (select(13, GetGuildTradeSkillInfo(2))), GetGuildTradeSkillInfo(9) == nil, table.concat(got, ","), faction)
        end, toc), "returned [0|2|164|false|nil|Blacksmithing|1|1|1|nil|nil|nil|nil|nil|nil|nil|nil|nil|Ari|75|true|GUILD_TRADESKILL_UPDATE|"
            .. (toc == ERA and "Guild|Guild standing|4|0|3000|120" or "absent") .. "]")
    end
end)

test("social requests: player restrictions, communities access and neighborhood decline state", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ player = { accountSecured = true, restricted = true, veteranTrial = true,
            restrictedAccount = { maxLevel = 20, maxMoney = 800, professionCap = 90 } } })
        SetAutoDeclineNeighborhoodInvites(true)
        local before = J(IsAccountSecured(), IsRestrictedAccount(), IsVeteranTrialAccount(), J(GetRestrictedAccountData()),
            IsCommunitiesUIDisabledByTrialAccount(), GetAutoDeclineNeighborhoodInvites())
        ctx.character({ guild = { name = "Guild" } })
        SetAutoDeclineNeighborhoodInvites(false)
        return J(before, IsCommunitiesUIDisabledByTrialAccount(), GetAutoDeclineNeighborhoodInvites())
    end, FOREVER), "returned [true|true|true|20|800|90|true|true|false|false]")
end)

test("club state: scoped members, role and note permissions, a detached roster and subscription changes", function()
    local function f(ctx)
        ctx.character({ social = { clubsEnabled = true, clubs = { { clubId = 12, clubType = 2, name = "Group",
            privileges = { canSetOtherMemberNote = true, kickableRoleIds = { 3 } },
            members = { { memberId = 7, name = "One", role = 1, isSelf = true }, { memberId = 9, role = 4,
                name = "Two", assignableRoles = { 3 } } }, streams = { { streamId = 5, memberIds = { 9 } } } } },
            clubInvites = { { invitationId = 20, club = { clubId = 13, name = "Other", clubType = 1 } } } } })
        local c = C_Club
        c.GetMemberInfo(12, 7).name = "Changed"
        local id = c.GetClubMembers(12, 5)[1]
        c.KickMember(12, id)
        c.SetClubMemberNote(12, id, "Ready")
        c.AssignMemberRole(12, id, 3)
        local m = c.GetMemberInfo(12, id)
        c.KickMember(12, id)
        c.AcceptInvitation(13)
        local count = #c.GetSubscribedClubs()
        c.LeaveClub(13)
        return J(c.GetGuildClubId(), c.GetMemberInfoForSelf(12).name, m.role, m.memberNote, #c.GetClubMembers(12),
            count, #c.GetInvitationsForSelf(), c.GetClubInfo(13) == nil)
    end
    for _, toc in ipairs({ ERA, FOREVER }) do T.eq(ok(9, f, toc), "returned [12|One|3|Ready|1|2|0|true]") end
end)

test("club state: inclusive history filters ignores, unread advances and message edits preserve identifiers", function()
    local function f(ctx)
        local a, b = { epoch = 1, position = 1 }, { epoch = 1, position = 2 }
        ctx.character({ social = { clubsEnabled = true, ignores = { "Mute" }, clubs = { { clubId = 15, clubType = 1,
            members = { { memberId = 1, name = "Me", isSelf = true } },
            privileges = { canCreateMessage = true, canEditOwnMessage = true, canDestroyOwnMessage = true },
            streams = { { streamId = 2, name = "Chat", viewMarker = 0, messages = {
                { messageId = a, content = "Skip", author = { name = "Mute" } },
                { messageId = b, content = "Hello", author = { name = "Other" } } } } } } } } })
        local c = C_Club
        local before = c.GetMessagesBefore(15, 2, b, 2)
        local unread = c.DoesAnyCommunityHaveUnreadMessages()
        c.FocusStream(15, 2)
        c.SetAutoAdvanceStreamViewMarker(15, 2)
        c.SendMessage(15, 2, "Mine")
        local id = c.GetMessageRanges(15, 2)[1].newestMessageId
        c.EditMessage(15, 2, id, "Fix")
        local last = c.GetMessageInfo(15, 2, id)
        c.DestroyMessage(15, 2, id)
        return J(#before, before[1].content, c.IsBeginningOfStream(15, 2, b), unread, c.DoesAnyCommunityHaveUnreadMessages(),
            #c.GetMessagesInRange(15, 2, b, id), last.content, last.edited, c.GetMessageInfo(15, 2, id).destroyed)
    end
    for _, toc in ipairs({ ERA, FOREVER }) do T.eq(ok(9, f, toc), "returned [1|Hello|true|true|false|2|Fix|true|true]") end
end)

test("club state: unfocused history can be paged back after cache eviction", function()
    local function f(ctx)
        local key = { epoch = 1, position = 1 }
        ctx.character({ social = { clubsEnabled = true, clubs = { { clubId = 1, streams = {
            { streamId = 2, messages = { { messageId = key, content = "Keep", author = { name = "Author" } } } }
        } } } } })
        local c = C_Club
        c.Flush()
        local empty = c.GetMessageInfo(1, 2, key) == nil
        local cached = c.RequestMoreMessagesBefore(1, 2, key, 1)
        return J(empty, cached, c.GetMessageInfo(1, 2, key).content, #c.GetMessagesInRange(1, 2, key, key))
    end
    for _, toc in ipairs({ ERA, FOREVER }) do T.eq(ok(9, f, toc), "returned [true|false|Keep|1]") end
end)

test("club state: edit preserves omitted fields, limits streams, creates tickets and revokes invites", function()
    local function f(ctx)
        ctx.character({ social = { clubsEnabled = true, clubLimits = { [1] = { maximumNumberOfStreams = 1 } } } })
        local c = C_Club
        c.CreateClub("Team", "T", "First", 1, 88, true)
        local id = c.GetSubscribedClubs()[1].clubId
        c.EditClub(id, nil, nil, "New")
        c.CreateStream(id, "General", "", false)
        c.CreateStream(id, "Extra", "", false)
        local sid = c.GetStreams(id)[1].streamId
        c.EditStream(id, sid, nil, "Topic", true)
        c.CreateTicket(id, 2, 120, sid, false)
        local ticket = c.GetTickets(id)[1].ticketId
        c.DestroyTicket(id, ticket)
        c.SendCharacterInvitation(id, "Guest")
        local invite = c.GetInvitationsForClub(id)[1]
        c.RevokeInvitation(id, invite.invitee.memberId)
        local info, streams = c.GetClubInfo(id), c.GetStreams(id)
        c.DestroyClub(id)
        return J(info.name, info.description, #streams, streams[1].subject, #c.GetSubscribedClubs(), invite.invitee.name,
            info.crossFaction, c.GetStreamInfo(id, sid) == nil)
    end
    for _, toc in ipairs({ ERA, FOREVER }) do T.eq(ok(9, f, toc), "returned [Team|New|1|Topic|0|Guest|true|true]") end
end)

test("social requests: club applications are pending without adding subscriptions", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ social = { clubs = { { clubId = 1, name = "Old" } } } })
            C_Club.GetSubscribedClubs()[1].name = "edit"
            local f = C_ClubFinder
            local before = f.GetPlayerClubApplicationStatus("ClubFinder-1")
            f.RequestMembershipToClub("ClubFinder-1", "Interested", { 2 })
            return J(before, f.GetPlayerClubApplicationStatus("ClubFinder-1"), f.GetPlayerClubApplicationStatus("ClubFinder-2"),
                #C_Club.GetSubscribedClubs(), C_Club.GetSubscribedClubs()[1].name)
        end, toc), "returned [0|1|0|1|Old]")
    end
end)

for _, toc in ipairs({ ERA, FOREVER }) do
    test("club discovery: " .. toc .. " search separates guilds, paging, snapshots and cached results", function()
        T.eq(ok(9, function(ctx)
            ctx.character({ social = { clubsEnabled = true, finder = { pageSize = 1, postings = {
                { clubId = 100, clubFinderGUID = "A", name = "Raid", isGuild = true },
                { clubId = 101, clubFinderGUID = "B", name = "Raid", recruitingSpecIds = { 8 } },
                { clubId = 102, clubFinderGUID = "C", name = "Raid two", recruitingSpecIds = { 8 } },
                { clubId = 103, clubFinderGUID = "D", name = "Raid three", recruitingSpecIds = { 3 } },
                { clubId = 104, clubFinderGUID = "E", name = "Raid four", postingID = 5, postingFlags = { 5 } },
                { clubId = 105, clubFinderGUID = "F", name = "Other" },
            } } } })
            local f = C_ClubFinder
            f.RequestClubsList(false, "RAID", { 8 })
            f.RequestClubsList(true, "", {})
            local a = f.ReturnMatchingCommunityList()
            a[1].name = "changed"
            f.RequestNextCommunityPage(2, 1)
            local b = f.ReturnMatchingCommunityList()
            local results = J(f.IsEnabled(), #a, f.GetTotalMatchingCommunityListSize(), b[1].name, b[2].name,
                f.ReturnMatchingGuildList()[1].clubId, f.IsPostingBanned(5), f.GetPostingIDFromClubFinderGUID("E"))
            f.ClearClubFinderPostingsCache()
            f.RequestPostingInformationFromClubId(101)
            return J(results, #f.ReturnMatchingCommunityList(), f.GetRecruitingClubInfoFromFinderGUID("B").name)
        end, toc), "returned [true|1|2|Raid|Raid two|100|true|5|0|Raid]")
    end)

    test("club discovery: " .. toc .. " pending requests require an invitation and accepted clubs appear once", function()
        T.eq(ok(9, function(ctx)
            ctx.character({ social = { clubsEnabled = true, applications = { B = { status = 4 } },
                finder = { postings = { { clubId = 1, clubFinderGUID = "A", name = "First" },
                    { clubId = 2, clubFinderGUID = "B", name = "Second" } } } } })
            local f = C_ClubFinder
            f.RequestMembershipToClub("A", "Hi", {})
            f.ApplicantAcceptClubInvite("A")
            f.PlayerRequestPendingClubsList(3)
            local a = J(f.GetPlayerClubApplicationStatus("A"), f.HasAlreadyAppliedToLinkedPosting("A"),
                #f.PlayerReturnPendingCommunitiesList(), #f.PlayerGetClubInvitationList(), #C_Club.GetSubscribedClubs())
            f.CancelMembershipRequest("A")
            f.ApplicantAcceptClubInvite("B")
            f.ApplicantAcceptClubInvite("B")
            local clubs = C_Club.GetSubscribedClubs()
            return J(a, f.GetPlayerClubApplicationStatus("A"), f.GetPlayerClubApplicationStatus("B"),
                f.DoesPlayerBelongToClubFromClubGUID("B"), #clubs, clubs[1].name, C_Club.GetClubInfo(2).clubType, #f.PlayerGetClubInvitationList())
        end, toc), "returned [1|true|1|1|0|7|5|true|1|Second|1|0]")
    end)

    test("club discovery: " .. toc .. " a server snapshot announces only new invitations and retains both pending views", function()
        T.eq(ok(9, function(ctx)
            local f, events = C_ClubFinder, {}
            local listener = CreateFrame("Frame")
            listener:RegisterEvent("CLUB_FINDER_APPLICANT_INVITE_RECIEVED")
            listener:SetScript("OnEvent", function(_, _, ids) events[#events + 1] = table.concat(ids, ",") end)
            local social = { clubsEnabled = true, applications = { A = { status = 1 }, B = { status = 1 }, C = { status = 1 } },
                finder = { postings = { { clubId = 1, clubFinderGUID = "A" }, { clubId = 2, clubFinderGUID = "B", isGuild = true },
                    { clubId = 3, clubFinderGUID = "C" } } } }
            ctx.character({ social = social })
            social.applications.C.status = 4
            ctx.character({ social = social })
            ctx.character({ social = social })
            f.PlayerRequestPendingClubsList(1)
            f.PlayerRequestPendingClubsList(2)
            return J(#events, events[1], #f.PlayerReturnPendingGuildsList(), #f.PlayerReturnPendingCommunitiesList())
        end, toc), "returned [1|C|1|1]")
    end)

    test("club discovery: " .. toc .. " posting flags, recruitment and applicant caches are independent", function()
        T.eq(ok(9, function(ctx)
            ctx.character({ social = { clubsEnabled = true, clubs = { { clubId = 11, name = "Oaks" } },
                finder = { postings = { { clubId = 11, clubFinderGUID = "A", name = "Oaks" } },
                    applicants = { [11] = { { playerGUID = "P", name = "Applicant", requestStatus = 1 } } } } } })
            local f = C_ClubFinder
            f.SetPlayerApplicantSettings(1, true)
            f.SetPlayerApplicantSettings(3, true)
            f.SetPlayerApplicantLocaleFlags(8)
            f.SetRecruitmentSettings(5, true)
            f.SetRecruitmentSettings(12, true)
            f.SetRecruitmentLocale(3)
            local posted = f.PostClub(11, 7, "Oaks", "Hello", 12, { 3 }, 2, false)
            local row = f.GetRecruitingClubInfoFromClubID(11)
            local flags = row.recruitmentFlags
            f.SetAllRecruitmentSettings(0)
            local before = J(posted, row.comment, row.recruitmentLocale, f.IsListingEnabledFromFlags(flags),
                f.GetFocusIndexFromFlag(flags), f.GetClubRecruitmentSettings().enableListing,
                f.GetPlayerApplicantSettings().playStylePvp, f.GetPlayerSettingsFocusFlagsSelectedCount(), f.GetPlayerApplicantLocaleFlags())
            f.RequestApplicantList(2)
            local pending = #f.ReturnClubApplicantList(11)
            f.RespondToApplicant("A", "P", true, 2, "Applicant", false, false)
            local result = f.ReturnPendingClubApplicantList(11)[1].requestStatus
            f.ClearClubApplicantsCache()
            return J(before, pending, result, #f.ReturnPendingClubApplicantList(11))
        end, toc), "returned [true|Hello|3|true|5|false|true|2|8|1|4|0]")
    end)
end

test("social requests: friend refresh and duplicate ignore notifications", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ social = { ignores = { "One" } } })
        local f, got = C_FriendList, watch("IGNORELIST_UPDATE", "FRIENDLIST_UPDATE")
        local added, duplicate = f.AddIgnore("Two"), f.AddIgnore("two")
        f.ShowFriends()
        ctx.advance(0)
        return J(added, duplicate, f.GetNumIgnores(), f.GetIgnoreName(2), table.concat(got, ","))
    end, ERA), "returned [true|false|2|Two|IGNORELIST_UPDATE,FRIENDLIST_UPDATE]")
end)

for _, toc in ipairs({ ERA, FOREVER }) do
    test("rule inventory: " .. toc .. " measured current mode and displayed count do not invent a list", function()
        T.eq(ok(9, function(ctx)
            local g = C_GameRules
            local before = J(g.GetCurrentGameModeRecordID(), g.GetNumDisplayedGameModes(), g.GetDisplayedGameModeRecordIDAtIndex(1) == nil,
                g.IsStandard(), g.IsSDHDToggleEnabled and g.IsSDHDToggleEnabled() or false)
            ctx.state({ gameRules = { modes = {}, sdHDToggleEnabled = false } })
            local empty = J(g.GetCurrentGameModeRecordID(), g.GetNumDisplayedGameModes(), g.IsSDHDToggleEnabled and g.IsSDHDToggleEnabled() or false)
            ctx.state({ gameRules = false })
            return J(before, empty, g.GetCurrentGameModeRecordID(), g.GetNumDisplayedGameModes())
        end, toc), toc == ERA and "returned [2|3|true|true|false|0|0|false|0|0]" or "returned [15|6|true|true|true|0|0|false|0|0]")
    end)

    test("rule inventory: " .. toc .. " personal display requires both a visible self nameplate and permission", function()
        T.eq(ok(9, function(ctx)
            local show = C_GameRules.IsPersonalResourceDisplayEnabled
            local idle = show()
            SetCVar("nameplateShowSelf", 1)
            local enabled = show()
            ctx.state({ gameRules = { [Enum.GameRule.PersonalResourceDisplayDisabled] = 1 } })
            local disabled = show()
            ctx.state({ gameRules = false })
            local cleared = show()
            C_CVar.SetCVar("nameplateShowSelf", 0)
            return J(idle, enabled, disabled, cleared, show())
        end, toc), "returned [false|true|false|true|false]")
    end)

    test("client settings: " .. toc .. " named and numeric rules share flags and decimal places", function()
        withRealData()
        T.eq(ok(9, function(ctx)
            local g, r = C_GameRules, Enum.GameRule
            SetCVar("nameplateShowSelf", 1) -- isolate the rule from the visibility CVar
            ctx.state({ gameRules = { MicrobarScale = 75, SelfFoundAllowed = true, HardcoreRuleset = true, CharacterlessLogin = 1,
                [r.ForcedMultiActionBarSetting] = 3, PersonalResourceDisplayDisabled = true, WorldMapFrameStrata = "DIALOG" } })
            local before = J(g.GetGameRuleAsFloat(r.MicrobarScale, 2), g.IsMultiActionBarVisibilityForced(), g.IsPersonalResourceDisplayEnabled(),
                g.IsSelfFoundAllowed(), g.IsHardcoreActive(), g.IsCharacterlessLoginActive(), g.GetGameRuleAsFrameStrata(r.WorldMapFrameStrata))
            ctx.state({ gameRules = false })
            return J(before, g.IsSelfFoundAllowed(), g.IsPersonalResourceDisplayEnabled(), g.GetGameRuleAsFrameStrata(r.WorldMapFrameStrata))
        end, toc), "returned [0.75|true|false|true|true|true|DIALOG|false|true|nil]")
    end)

    test("client settings: " .. toc .. " displayed modes distinguish record IDs, active modes and connection requests", function()
        T.eq(ok(9, function(ctx)
            local g, m = C_GameRules, Enum.GameMode
            local idle = g.IsStandard()
            ctx.state({ gameRules = { currentRecordID = 19, eventRealmQueues = 5, modes = {
                { recordID = 17, mode = m.Standard, enabled = false },
                { recordID = 18, mode = m.WoWHack, hidden = true },
                { recordID = 19, mode = m.Plunderstorm, classes = { [3] = true }, screen = "Lobby", promo = "PROMO", display = { logo = 77 } },
            } } })
            local display = g.GetCurrentGameModeDisplayInfo()
            display.logo = 10
            g.AutoConnectToGameModeRealm(17)
            local a = J(idle, g.GetNumDisplayedGameModes(), g.GetDisplayedGameModeRecordIDAtIndex(2), g.GetCurrentGameModeRecordID(),
                g.GetGameModeDisplayInfoByRecordID(19).logo, g.IsGameModeEnabled(17), g.IsGameModeEnabled(19), g.GetGameModeGlueScreenName())
            local b = J(g.IsClassAllowedForGameMode(3), g.IsClassAllowedForGameMode(4), g.IsPlunderstorm(), g.IsWoWHack(),
                g.GetActiveGameMode() == m.Plunderstorm, g.GetCurrentEventRealmQueues(), g.DoesGameModeHavePromo(19), g.GetGameModePromoGlobalString(19))
            g.AutoConnectToGameModeRealm(18)
            return J(a, b, ctx.state().gameRules.requestedRecordID, g.GetCurrentGameModeRecordID())
        end, toc), "returned [true|2|19|19|77|false|true|Lobby|true|false|true|false|true|5|true|PROMO|18|19]")
    end)

    test("client settings: " .. toc .. " raw gamepads map only after apply and configs are copied by vendor and product", function()
        T.eq(ok(9, function(ctx)
            local p = C_GamePad
            ctx.character({ input = { gamepad = { enabled = true, activeDeviceID = 7, combinedDeviceID = 12,
                buttonNames = { [0] = "Face" }, axisNames = { [0] = "LeftX" }, stickNames = { [0] = "Left" },
                devices = { [9] = { name = "Other" }, [7] = { name = "Pad", powerLevel = 2,
                    raw = { vendorID = 4, productID = 8, rawButtons = { false, true }, rawAxes = { -0.5 } } } } } } })
            local id = { vendorID = 4, productID = 8 }
            local raw = p.GetDeviceRawState(7)
            raw.rawAxes[1] = 1
            local got = watch("GAME_PAD_CONFIGS_CHANGED")
            p.SetConfig({ configID = id, labelStyle = "One" })
            p.SetConfig({ configID = id, labelStyle = "Two", rawButtonMappings = { { rawIndex = 1, button = "Face" } },
                rawAxisMappings = { { rawIndex = 0, axis = "LeftX" } } })
            local cfg = p.GetConfig({ vendorID = 4, productID = 8 })
            cfg.labelStyle = "mutated"
            local a = J(table.concat(p.GetAllDeviceIDs(), ","), p.GetCombinedDeviceID(), p.GetPowerLevel(), raw.rawButtonCount,
                p.GetDeviceRawState(7).rawAxes[1], p.GetDeviceRawState(33) == nil, #p.GetAllConfigIDs(), p.GetConfig(id).labelStyle,
                p.GetDeviceMappedState(7).buttonCount)
            p.ApplyConfigs()
            local r = p.GetDeviceMappedState(7)
            local b = J(r.buttons[1], r.axes[1], r.labelStyle, p.ButtonIndexToConfigName(0), p.AxisIndexToConfigName(0), p.StickIndexToConfigName(0))
            p.DeleteConfig(id)
            p.ApplyConfigs()
            return J(a, b, #got, p.GetConfig(id) == nil, p.GetDeviceMappedState(7).buttonCount)
        end, toc), "returned [7,9|12|2|2|-0.5|true|1|Two|0|true|-0.5|Two|Face|LeftX|Left|2|true|0]")
    end)

    test("client settings: " .. toc .. " gamepad colors and SDL mappings are isolated", function()
        T.eq(ok(9, function(ctx)
            local p = C_GamePad
            ctx.character({ input = { gamepad = { enabled = true, defaultLedColor = { r = 0, g = 1, b = 0 } } } })
            p.SetLedColor(CreateColor(1, 0, 0))
            local r = p.GetLedColor()
            r.r = 0
            local a = J(p.GetLedColor():GetRGB())
            p.ClearLedColor()
            return J(a, J(p.GetLedColor():GetRGB()), p.AddSDLMapping(1, ""), p.AddSDLMapping(1, "03000000000000000000000000000000,Device,a:b0,"))
        end, toc), "returned [1|0|0|0|1|0|false|true]")
    end)
end

test("client settings: Forever presets, display toggle and hover notifications", function()
    T.eq(ok(9, function(ctx)
        local g, p = C_GameRules, C_GamePad
        ctx.state({ gameRules = { sdHDToggleEnabled = true } })
        g.SetForeverExperiencePresetPreLogin(0)
        local a = g.GetForeverExperiencePreset()
        g.SetForeverExperiencePresetPostLogin(1)
        g.SetSDHDToggleValue(true, 3)
        p.SetAllowHoverEventsWithFreeLook(false)
        local got = watch("GAME_PAD_ALLOW_HOVER_EVENTS_WITH_FREE_LOOK_CHANGED")
        p.SetAllowHoverEventsWithFreeLook(true)
        p.SetAllowHoverEventsWithFreeLook(true)
        return J(a, g.GetForeverExperiencePreset(), g.IsSDHDToggleEnabled(), g.AccountHasSDEnabled(), p.GetAllowHoverEventsWithFreeLook(), #got)
    end, FOREVER), "returned [0|1|true|true|true|1]")
end)

test("input devices: active gamepad snapshots, binding conversion, vibration and disconnect", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local p = C_GamePad
            ctx.character({ input = { gamepad = { enabled = true, activeDeviceID = 7, bindings = { [0] = "PAD1", [1] = "PAD2" },
                devices = { [7] = { name = "One", labelStyle = "Generic", buttons = { false, true }, axes = { 0.5 }, sticks = {} },
                    [9] = { name = "Two", sticks = { { x = 1, y = 0 } } } } } } })
            local mapped = p.GetDeviceMappedState()
            mapped.buttons[2] = false
            p.SetVibration("Low", 0.5)
            local before = J(p.IsEnabled(), p.GetActiveDeviceID(), mapped.buttonCount, mapped.axisCount, p.GetDeviceMappedState(7).buttons[2],
                p.GetDeviceMappedState(9).stickCount, p.GetDeviceMappedState(8) == nil, p.ButtonIndexToBinding(0), p.ButtonBindingToIndex("PAD2"),
                IsBindingForGamePad("CTRL-PAD1"), IsBindingForGamePad("NUMPAD1"), ctx.character().input.gamepad.vibration.Low)
            p.StopVibration()
            local stopped = next(ctx.character().input.gamepad.vibration) == nil
            ctx.character({ input = false })
            return J(before, stopped, p.IsEnabled(), p.GetDeviceMappedState() == nil)
        end, toc), "returned [true|7|2|1|true|1|true|PAD1|1|true|false|0.5|true|false|true]")
    end
end)

test("input devices: click profiles reset independently from ordinary bindings and window mode", function()
    T.eq(ok(9, function(ctx)
        local c = C_ClickBindings
        local frame = CreateFrame("Frame", "ClickBindingFrame")
        frame:Hide()
        ctx.character({ input = { gamepad = { firstStorageSlot = 200 } }, bindings = { list = { { command = "JUMP", key1 = "SPACE" } } } })
        c.SetProfileByInfo({ { button = "BUTTON4", modifiers = 1, type = 2, actionID = 7 } })
        c.GetProfileInfo()[1].actionID = 90
        local before = J(InClickBindingMode(), c.GetBindingType("BUTTON4", 1), c.GetBindingType("BUTTON4", 0), c.GetProfileInfo()[1].actionID)
        frame:Show()
        c.ResetCurrentProfile()
        return J(before, InClickBindingMode(), #c.GetProfileInfo(), GetBindingAction("SPACE"), C_GamepadUI.GetFirstGamepadActionStorageSlotIndex())
    end, FOREVER), "returned [false|2|0|7|true|0|JUMP|200]")
end)

test("input devices: click modifier masks reflect held keys and decode either side", function()
    for _, toc in ipairs({ERA, FOREVER}) do
        T.eq(ok(9, function(ctx)
            local blank = MakeModifiers()
            ctx.modifier("shift", true)
            local shift = MakeModifiers()
            ctx.modifier("ctrl", true)
            ctx.modifier("alt", true)
            ctx.character({ input = { keys = { "RMETA" } } })
            local all = MakeModifiers()
            ctx.modifier("shift", false)
            return J(blank, shift, all, MakeModifiers(), GetStringFromModifiers(255),
                GetStringFromModifiers(1), GetStringFromModifiers(2), GetStringFromModifiers(4),
                GetStringFromModifiers(8), GetStringFromModifiers(16), GetStringFromModifiers(32),
                GetStringFromModifiers(64), GetStringFromModifiers(128), GetStringFromModifiers(256) == "")
        end, toc), "returned [0|3|255|252|ALT-CTRL-SHIFT-META|SHIFT|SHIFT|CTRL|CTRL|ALT|ALT|META|META|true]")
    end
end)

test("input devices: click tutorial dismissal survives profile edits and reset", function()
    T.eq(ok(9, function()
        local c = C_ClickBindings
        local initial = c.GetTutorialShown()
        c.SetTutorialShown()
        c.SetProfileByInfo({})
        local edited = c.GetTutorialShown()
        c.ResetCurrentProfile()
        return J(initial, edited, c.GetTutorialShown())
    end, FOREVER), "returned [false|true|true]")
end)

test("input devices: click interactions resolve to the default button", function()
    T.eq(ok(9, function()
        local c = C_ClickBindings
        local interactions = Enum.ClickBindingInteraction
        local kinds = Enum.ClickBindingType
        c.SetProfileByInfo({
            { button = "RightButton", modifiers = 0, type = kinds.Interaction, actionID = interactions.Target },
            { button = "Button4", modifiers = 3, type = kinds.Interaction, actionID = interactions.OpenContextMenu },
            { button = "Button4", modifiers = 0, type = kinds.Spell, actionID = 7 },
        })
        return J(c.GetEffectiveInteractionButton("RightButton", 0), c.GetEffectiveInteractionButton("Button4", 3),
            c.GetEffectiveInteractionButton("Button4", 0) == nil, c.GetEffectiveInteractionButton("RightButton", 3) == nil)
    end, FOREVER), "returned [LeftButton|RightButton|true|true]")
end)

test("input devices: camera and cursor are independent from held mouse buttons", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ input = { zoom = 14.5, clickedButton = "RightButton", buttons = { "LeftButton" } } })
        return J(GetCameraZoom(), GetMouseButtonClicked(), IsMouseButtonDown("RightButton"), IsMouseButtonDown("LeftButton"))
    end, ERA), "returned [14.5|RightButton|false|true]")
    T.eq(ok(9, function(ctx)
        ctx.character({ target = { name = "Vendor", cursorTexture = 111, gamepadCursorTexture = 222 } })
        local tex = CreateFrame("Frame"):CreateTexture()
        MouselookStart()
        local before = J(IsMouselooking(), SetUnitCursorTexture(tex, "target"), tex:GetTexture(), SetUnitCursorTexture(tex, "target", nil, nil, true), tex:GetTexture())
        MouselookStop()
        return J(before, IsMouselooking(), SetUnitCursorTexture(tex, "focus"))
    end, FOREVER), "returned [true|true|111|true|222|false|false]")
end)

test("input devices: cinematic opening and stop preserve scene state", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ cinematic = { scene = true, canBeCancelled = false, forcedAspectRatio = 2 } })
            local got = watch("CINEMATIC_START", "CINEMATIC_STOP")
            OpeningCinematic()
            local before = InCinematic()
            StopCinematic()
            StopCinematic()
            return J(before, InCinematic(), IsInCinematicScene(), table.concat(got, ","))
        end, toc), "returned [true|false|true|CINEMATIC_START|false|2,CINEMATIC_STOP]")
    end
end)

test("input devices: world visibility follows new plates separately from UIParent", function()
    T.eq(ok(9, function(ctx)
        SetInWorldUIVisibility(false)
        ctx.character({ nameplates = { { name = "Wolf" } } })
        local plate = C_NamePlate.GetNamePlates()[1]
        local before = J(plate:IsShown(), UIParent:IsShown())
        SetInWorldUIVisibility(true)
        SetUIVisibility(false)
        local after = J(plate:IsShown(), UIParent:IsShown())
        SetUIVisibility(true)
        return J(before, after, UIParent:IsShown())
    end, FOREVER), "returned [false|true|true|false|true]")
end)

test("input devices: model custom camera is local and clears when replaced", function()
    T.eq(ok(9, function()
        local a, b = CreateFrame("PlayerModel"), CreateFrame("PlayerModel")
        a:SetCustomCamera(0)
        local before = J(a:HasCustomCamera(), b:HasCustomCamera())
        a:SetCamera(1)
        return J(before, a:HasCustomCamera())
    end, FOREVER), "returned [true|false|false]")
end)

test("item interactions: prompts gate use, ignore the wrong reply and reject stale slot replacements", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local c, b = C_Item, C_Container
            local loc = ItemLocation:CreateFromBagAndSlot(0, 1)
            ctx.character({ bags = { [0] = { slots = {
                { id = 91, confirmEvent = "USE_BIND_CONFIRM" },
                { id = 92, confirmEvent = "USE_NO_REFUND_CONFIRM", purchase = { refundSeconds = 100, money = 45 } },
                { id = 93, confirmEvent = "CONFIRM_BEFORE_USE" },
            } } } })
            local got = watch("USE_BIND_CONFIRM", "USE_NO_REFUND_CONFIRM", "CONFIRM_BEFORE_USE")
            b.UseContainerItem(0, 1, "target")
            ctx.advance(0)
            c.ConfirmOnUse()
            local before = J(#ctx.state().used, c.IsBound(loc))
            c.ConfirmBindOnUse()
            c.ConfirmBindOnUse()
            local bound = c.IsBound(loc)
            b.UseContainerItem(0, 2)
            ctx.advance(0)
            c.ConfirmNoRefundOnUse()
            local refunded = c.CanBeRefunded(ItemLocation:CreateFromBagAndSlot(0, 2))
            b.UseContainerItem(0, 3)
            ctx.advance(0)
            ctx.character({ bags = { [0] = { slots = { [3] = { id = 93 } } } } })
            c.ConfirmOnUse()
            local used = ctx.state().used
            return J(before, bound, refunded, #used, used[1].unit, table.concat(got, ","))
        end, toc), "returned [0|false|true|false|2|target|USE_BIND_CONFIRM,USE_NO_REFUND_CONFIRM,CONFIRM_BEFORE_USE]")
    end
end)

test("item interactions: enchant and trade prompts require the matching callback and reason", function()
    T.eq(ok(9, function(ctx)
        local c = C_Item
        ctx.character({ equipment = { [5] = { id = 920, tradeable = true, purchase = { refundSeconds = 10, money = 1 } } } })
        local loc = ItemLocation:CreateFromEquipmentSlot(5)
        local got = watch("TRADE_REPLACE_ENCHANT")
        ctx.state({ itemPrompt = { location = loc, event = "TRADE_REPLACE_ENCHANT", existing = "Old", replacement = "New", enchantID = 82 } })
        c.ReplaceEnchant()
        local wrong = ctx.character().equipment[5].enchantID == nil
        ReplaceTradeEnchant()
        ctx.state({ itemPrompt = { location = loc, event = "ACTION_WILL_BIND_ITEM" } })
        c.ActionBindsItem()
        ctx.state({ itemPrompt = { location = loc, event = "END_BOUND_TRADEABLE", reason = "gem" } })
        c.EndBoundTradeable("other")
        local before = ctx.character().equipment[5].tradeable
        c.EndBoundTradeable("gem")
        ctx.state({ itemPrompt = { location = loc, event = "USE_NO_REFUND_CONFIRM", reason = 2 } })
        c.EndRefund(1)
        local refundable = c.CanBeRefunded(loc)
        c.EndRefund(2)
        return J(wrong, got[1], ctx.character().equipment[5].enchantID, c.IsBound(loc), before, ctx.character().equipment[5].tradeable, refundable, c.CanBeRefunded(loc))
    end, ERA), "returned [true|TRADE_REPLACE_ENCHANT|Old|New|82|true|true|false|true|false]")
end)

test("item interactions: inventory flags distinguish item links from live locations", function()
    T.eq(ok(9, function(ctx)
        local c, b = C_Item, C_Container
        ctx.character({ bags = { [0] = { slots = {
            { id = 91101, link = "item:91101:1", corrupted = true, corruptionRelated = true, artifactPower = true, matchesTrackJump = true,
                matchesTargetEnchantingSpell = true, viewablePowers = true, statDeltas = { ["item:91102:2"] = { HASTE = -5 } } },
            { id = 91102, link = "item:91102:2", corruptionResistant = true, conduit = true, anima = true, curio = true, matchesBonusTreeReplacement = true },
        } } } })
        local a, d = ItemLocation:CreateFromBagAndSlot(0, 1), ItemLocation:CreateFromBagAndSlot(0, 2)
        local first = J(c.IsCorruptedItem("item:91101:1"), c.IsArtifactPowerItem(91101), c.IsAnimaItemByID(91102), c.IsCurioItem(91102),
            c.IsItemCorruptionRelated(a), c.IsItemCorruptionResistant(d), c.IsItemConduit(d), c.CanViewItemPowers(a),
            c.DoesItemMatchTrackJump(a), c.DoesItemMatchTargetEnchantingSpell(a), c.DoesItemMatchBonusTreeReplacement(d))
        b.PickupContainerItem(0, 1)
        b.PickupContainerItem(0, 3)
        return J(first, c.IsItemCorrupted(a), c.IsItemCorrupted(ItemLocation:CreateFromBagAndSlot(0, 3)),
            c.GetItemStatDelta("item:91101:1", "item:91102:2").HASTE, select("#", c.GetItemStatDelta("item:91102:2", "item:91101:1")))
    end, FOREVER), "returned [true|true|true|true|true|true|true|true|true|true|true|false|true|-5|0]")
end)

test("item interactions: Forever overlays and spell condition use item state", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ bags = { [0] = { slots = {
            { id = 91101, name = "Relic", relic = true, matchesSpellItemCondition = true },
            { id = 91102, link = "item:91102:2", decor = true },
            { id = 91103 },
        } } }, spellbook = { tabs = { { spells = {
            { id = 92, name = "Apply", targetItemID = 91101, checksItemCondition = true },
        } } } } })
        local c, u = C_Item, ItemButtonUtil
        assert(select("#", c.IsCorruptedItem(99999)) == 1)
        local button = CreateFrame("ItemButton", nil, UIParent)
        SetItemButtonOverlay(button, 91101, 3)
        local relic = button.IconOverlay:GetAtlas()
        SetItemButtonOverlay(button, "item:91102:2", 3)
        local decor = button.IconOverlay:GetAtlas()
        CastSpellByID(92)
        local result = u.ItemContextMatchResult
        local function match(slot)
            return u.GetItemContextMatchResultForItem(ItemLocation:CreateFromBagAndSlot(0, slot))
        end
        return J(relic, decor, c.IsRelicItem("Relic"), c.IsDecorItem(91103), c.IsRelicItem(99999), c.IsDecorItem(99999),
            match(1) == result.Match, match(2) == result.Mismatch, c.DoesItemMatchSpellItemCondition(ItemLocation:CreateFromBagAndSlot(0, 4)))
    end, FOREVER), "returned [delves-curios-icon-border|housing-item-wood-frame_64|true|false|nil|nil|true|true|false]")
end)

test("item interactions: cursor drops need an existing unit and record the target once", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ target = { name = "Other" }, bags = { [0] = { slots = { 1111 } } } })
        C_Container.PickupContainerItem(0, 1)
        C_Item.DropItemOnUnit("focus")
        local held = CursorHasItem()
        DropItemOnUnit("target")
        C_Item.DropItemOnUnit("target")
        local used = ctx.state().used
        return J(held, CursorHasItem(), #used, used[1].id, used[1].unit)
    end, ERA), "returned [true|false|1|1111|target]")
end)

test("item interactions: item text pages stop at boundaries and close once", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local got = watch("ITEM_TEXT_BEGIN", "ITEM_TEXT_READY", "ITEM_TEXT_CLOSED")
            ctx.state({ itemText = { title = "Book", creator = "Author", material = "Parchment", pages = { "A", "B" } } })
            local first = J(ItemTextGetItem(), ItemTextGetCreator(), ItemTextGetMaterial(), ItemTextGetPage(), ItemTextGetText(), ItemTextHasNextPage())
            ItemTextNextPage()
            ItemTextNextPage()
            local last = J(ItemTextGetPage(), ItemTextGetText(), ItemTextHasNextPage())
            ItemTextPrevPage()
            local back = ItemTextGetPage()
            CloseItemText()
            CloseItemText()
            ctx.advance(0)
            return J(first, last, back, ItemTextGetPage(), table.concat(got, ","))
        end, toc), "returned [Book|Author|Parchment|1|A|true|2|B|false|1|0|ITEM_TEXT_BEGIN,ITEM_TEXT_READY,ITEM_TEXT_READY,ITEM_TEXT_READY,ITEM_TEXT_CLOSED]")
    end
end)

test("item interactions: item text full-page layout follows the open book", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local idle = ItemTextIsFullPage()
            ctx.state({ itemText = { fullPage = true, pages = { "A", "B" } } })
            local first = ItemTextIsFullPage()
            ItemTextNextPage()
            local second = ItemTextIsFullPage()
            ctx.state({ itemText = { pages = { "C" } } })
            local ordinary = ItemTextIsFullPage()
            CloseItemText()
            return J(idle, first, second, ordinary, ItemTextIsFullPage())
        end, toc), "returned [false|true|true|false|false]")
    end
end)

test("sorting and loot: bag sort conserves copies and skips locked, held and excluded slots", function()
    T.eq(ok(9, function(ctx)
        local b = C_Container
        ctx.character({ bags = {
            [0] = { size = 4, slots = { [2] = { id = 8, count = 3, link = "held" }, [3] = { id = 7, locked = true }, [4] = { id = 5, count = 2, link = "first" } } },
            [1] = { size = 3, slots = { { id = 5, count = 4, link = "second" }, 2 } },
            [2] = { size = 2, slots = { [2] = 1 } }, [3] = { size = 2, bagType = 32, slots = { [2] = 4 } },
        } })
        b.SetBagSlotFlag(2, Enum.BagSlotFlags.DisableAutoSort, true)
        b.PickupContainerItem(0, 2)
        ctx.advance(0)
        local got = watch("BAG_UPDATE", "BAG_UPDATE_DELAYED")
        b.SortBags()
        b.SortBags()
        ctx.advance(0)
        local function row(id)
            local out = {}
            for slot = 1, b.GetContainerNumSlots(id) do
                local it = b.GetContainerItemInfo(id, slot)
                out[slot] = it and (it.itemID .. ":" .. it.stackCount) or "-"
            end
            return table.concat(out, ",")
        end
        local before = J(row(0), row(1), row(2), row(3), b.GetContainerItemLink(0, 4), b.GetContainerItemLink(1, 1), table.concat(got, ","))
        b.PickupContainerItem(1, 3)
        return J(before, b.GetContainerItemLink(1, 3), (b.GetContainerItemID(0, 2)))
    end, FOREVER), "returned [2:1,8:3,7:1,5:2|5:4,-,-|-,1:1|-,4:1|first|second|BAG_UPDATE|0,BAG_UPDATE|1,BAG_UPDATE_DELAYED|held|nil]")
end)

test("sorting and loot: bank types stay isolated and direction does not bypass disabled bags", function()
    T.eq(ok(9, function(ctx)
        local b = C_Container
        ctx.character({ bags = { [0] = { size = 2, slots = { 3 } }, [1] = { size = 2, slots = { 4 } },
            [6] = { size = 2, slots = { 9 } }, [15] = { size = 2, slots = { 7 } }, [16] = { size = 2, slots = { 1 } } } })
        b.SetSortBagsRightToLeft(true)
        b.SetBackpackAutosortDisabled(true)
        b.SortBags()
        b.SortBankBags()
        local get = b.GetContainerItemID
        local closed = J(get(0, 1), get(1, 2), get(6, 1))
        ctx.state({ bank = { open = true, [0] = { tabs = { { ID = 6 } } }, [2] = { tabs = { { ID = 15 }, { ID = 15 } } } } })
        b.SetBankAutosortDisabled(true)
        b.SortBankBags()
        local skipped = get(6, 1)
        b.SetBankAutosortDisabled(false)
        b.SortBankBags()
        local separate = J(get(6, 2), get(15, 1))
        b.SortAccountBankBags()
        return J(closed, skipped, separate, get(15, 1), get(15, 2), get(16, 1))
    end, FOREVER), "returned [3|4|9|9|9|7|nil|7|1]")
end)

test("sorting and loot: Forever crafting reagent eligibility follows player state", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ bags = { [0] = { slots = { 2589 } }, [-1] = { slots = { { id = 2589, count = 4 } } } } })
        local idle = ReagentsFromBankAllowed()
        local withoutBank = ItemUtil.GetCraftingReagentCount(2589)
        ctx.character({ player = { reagentsFromBankAllowed = true } })
        local withBank = ItemUtil.GetCraftingReagentCount(2589)
        ctx.character({ player = { reagentsFromBankAllowed = false } })
        return J(idle, withoutBank, withBank, ItemUtil.GetCraftingReagentCount(2589))
    end, FOREVER), "returned [false|1|5|1]")
end)

test("sorting and loot: Forever world loot queries and updates share the attached unit", function()
    T.eq(ok(9, function(ctx)
        local guid = "GameObject-0-0-0-0-123-0000000001"
        local kind = Enum.InventoryType.IndexWeaponType
        local c = C_WorldLootObject
        assert(not c.IsWorldLootObject("target") and not c.GetWorldLootObjectInfo("target"))
        assert(c.IsWorldLootObjectInRange("target") == false and c.GetWorldLootObjectDistanceSquared("target") == nil)
        local valid, why = pcall(ctx.character, { target = { name = "Chest", worldLootObject = {} } })
        assert(not valid and tostring(why):find("worldLootObject", 1, true), "accepted world loot without an inventory type")
        ctx.character({ target = { name = "Chest", guid = guid, distance = 4,
            worldLootObject = { inventoryType = kind, inRange = true } } })
        assert(c.IsWorldLootObject("target") and c.IsWorldLootObjectByGUID(guid), "fixture did not identify world loot")
        assert(c.GetWorldLootObjectDistanceSquared("target") == 16 and c.IsWorldLootObjectInRange("target"))
        local info = c.GetWorldLootObjectInfo("target")
        assert(info.inventoryType == kind and info.atMaxQuality == false and info.isUpgrade == false)
        info.inventoryType = 0
        assert(c.GetWorldLootObjectInfoByGUID(guid).inventoryType == kind)
        local seen
        local f = CreateFrame("Frame")
        f:RegisterEvent("WORLD_LOOT_OBJECT_INFO_UPDATED")
        f:SetScript("OnEvent", function(_, _, id)
            seen = J(id == guid, c.GetWorldLootObjectInfo("target").atMaxQuality)
        end)
        ctx.character({ target = { name = "Chest", guid = guid,
            worldLootObject = { inventoryType = kind, atMaxQuality = true } } })
        return J(seen, c.IsWorldLootObjectInRange("target"))
    end, FOREVER), "returned [true|true|false]")
end)

test("sorting and loot: HasKey tracks occupied keyring slots", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local keyring = Enum.BagIndex.Keyring
            local absent = HasKey()
            ctx.character({ bags = { [0] = { size = 1, slots = { 6948 } },
                [keyring] = { size = 4, slots = {} } } })
            local empty = HasKey()
            ctx.character({ bags = { [keyring] = { size = 4, slots = { [4] = 7146 } } } })
            local occupied = HasKey()
            ctx.character({ bags = false })
            return J(absent, empty, occupied, HasKey())
        end, toc), "returned [false|false|true|false]")
    end
end)

test("sorting and loot: keyring rounds a sparse row differently from a full one and clamps capacity", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local keyring = Enum.BagIndex.Keyring
            local enabled = IsKeyRingEnabled or C_ActionBar.ShouldShowKeyring
            ctx.character({ bags = { [keyring] = { size = 10, slots = { [4] = 9 } } } })
            local sparse = J(GetKeyRingSize(), enabled())
            ctx.character({ bags = { [keyring] = { size = 10, slots = { 1, 2, 3, 4 } } } })
            local full = GetKeyRingSize()
            ctx.character({ bags = { [keyring] = { size = 10, slots = { [10] = 8 } } } })
            local capped = GetKeyRingSize()
            ctx.character({ bags = false })
            return J(sparse, full, capped, enabled())
        end, toc), "returned [4|true|8|10|false]")
    end
end)

test("sorting and loot: matching confirmation consumes exactly one slot or roll", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ loot = { { id = 2589, bindConfirm = true } }, lootRolls = { { item = 2592, timeLeft = 99, confirmReason = "bind" } } })
            local got = watch("LOOT_BIND_CONFIRM", "CONFIRM_LOOT_ROLL", "CANCEL_LOOT_ROLL")
            ConfirmLootSlot(1)
            LootSlot(1)
            RollOnLoot(1, 1)
            ConfirmLootRoll(1, 2)
            local before = J(LootSlotHasItem(1), GetLootRollTimeLeft(1))
            ConfirmLootSlot(1)
            ConfirmLootSlot(1)
            ConfirmLootRoll(1, 1)
            ConfirmLootRoll(1, 1)
            return J(before, LootSlotHasItem(1), C_Item.GetItemCount(2589), #GetActiveLootRollIDs(), table.concat(got, ","))
        end, toc), "returned [true|99|false|1|0|LOOT_BIND_CONFIRM|1,CONFIRM_LOOT_ROLL|1|1|bind,CANCEL_LOOT_ROLL|1]")
    end
end)

test("sorting and loot: loot all uses the open slots and preserves loot restrictions", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ bags = { [0] = { size = 1 } }, loot = {
            { id = 2589 }, { money = 7 }, { id = 2592, locked = true },
            { id = 4306, bindConfirm = true }, { id = 4338 },
        } })
        local got = watch("LOOT_SLOT_CLEARED", "LOOT_BIND_CONFIRM")
        local before = GetMoney()
        C_LootFrame.TryAutoLoot()
        C_LootFrame.TryAutoLoot()
        return J(C_Container.GetContainerItemID(0, 1), GetMoney() - before,
            GetLootSlotType(1), GetLootSlotType(2), GetLootSlotType(3), GetLootSlotType(4), GetLootSlotType(5),
            table.concat(got, ","))
    end, FOREVER), "returned [2589|7|0|0|1|1|1|LOOT_SLOT_CLEARED|1,LOOT_SLOT_CLEARED|2,LOOT_BIND_CONFIRM|4]")
    T.eq(ok(9, function()
        return J(C_LootFrame and C_LootFrame.TryAutoLoot, UnitHasLootInteraction)
    end, ERA), "returned [nil|nil]")
end)

test("inventory events: successful item loot pushes the destination bag icon", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({
                bags = { [0] = { size = 1 }, [1] = { size = 1 } },
                loot = { { id = 2589, texture = 132889 }, { id = 2592, texture = 132911 },
                    { id = 4306, texture = 132905 }, { money = 3 } },
            })
            local got = watch("ITEM_PUSH")
            LootSlot(1)
            LootSlot(1)
            LootSlot(2)
            LootSlot(3)
            LootSlot(4)
            return J(table.concat(got, ","), C_Container.GetContainerItemID(0, 1), C_Container.GetContainerItemID(1, 1))
        end, toc), "returned [ITEM_PUSH|0|132889,ITEM_PUSH|20|132911|2589|2592]")
    end
end)

test("inventory events: resizing an open equipped bag closes its old frame", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ bags = { [1] = { size = 6 } } })
            if toc == FOREVER then SetCVar("combinedBags", "0") end
            OpenBag(1)
            assert(IsBagOpen(1), "bag must be open before resizing")
            local got = watch("BAG_CLOSED", "BAG_CONTAINER_UPDATE")
            ctx.character({ bags = { [1] = { size = 6, slots = { [1] = 2589 } } } })
            ctx.character({ bags = { [1] = { size = 8 } } })
            return J(table.concat(got, ","), C_Container.GetContainerNumSlots(1))
        end, toc), "returned [BAG_CLOSED|1,BAG_CONTAINER_UPDATE|8]")
    end
end)

test("sorting and loot: loot info snapshots retain slot indices and coin text", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local idle = #GetLootInfo()
            ctx.character({ loot = { { id = 2589, count = 3 }, { money = 65 },
                { id = 2592, locked = true, roll = true } } })
            local snapshot = GetLootInfo()
            snapshot[1].item = "changed"
            local before = GetLootInfo()
            LootSlot(1)
            local after = GetLootInfo()
            CloseLoot()
            return J(idle, before[1].item, before[1].quantity, before[1].quality, before[1].locked,
                before[1].texture == snapshot[1].texture, before[2].item, before[2].quantity,
                after[1], after[3].item, after[3].locked, after[3].roll, #GetLootInfo())
        end, toc), "returned [0|Linen Cloth|3|1|false|true|65 Copper|0|nil|Wool Cloth|true|true|0]")
    end
end)

test("sorting and loot: Forever gamepad autoloot toggle applies to the next loot window", function()
    T.eq(ok(9, function(ctx)
        local got = watch("LOOT_READY", "LOOT_OPENED")
        local loot = { loot = { { id = 2589 } } }
        C_AutoLoot.SetUseAutoLootToggle(true)
        ctx.character(loot)
        ctx.character(loot)
        C_AutoLoot.SetUseAutoLootToggle(true)
        C_AutoLoot.SetUseAutoLootToggle(false)
        ctx.character(loot)
        return table.concat(got, ",")
    end, FOREVER), "returned [LOOT_READY|true,LOOT_OPENED|true|false,LOOT_READY|false,LOOT_OPENED|false|false,LOOT_READY|false,LOOT_OPENED|false|false]")
end)

test("sorting and loot: loot interaction follows the addressed unit", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ target = { name = "Cache", lootInteraction = true },
            focus = { name = "Corpse", hasLoot = true, canLoot = false } })
        local before = J(UnitHasLootInteraction("target"), UnitHasLootInteraction("focus"), UnitHasLootInteraction("mouseover"))
        ctx.character({ target = false, focus = { name = "Cache", lootInteraction = true } })
        return J(before, UnitHasLootInteraction("target"), UnitHasLootInteraction("focus"))
    end, FOREVER), "returned [true|false|false|false|true]")
end)

test("history changes: Era player and completion events use history indices", function()
    T.eq(ok(9, function(ctx)
        local got = watch("LOOT_HISTORY_ROLL_CHANGED", "LOOT_HISTORY_ROLL_COMPLETE")
        local row = { rollID = 91, players = { { name = "One" }, { name = "Two" } } }
        local patch = { lootHistory = { row } }
        ctx.state(patch)
        row.players[2].roll = 74
        ctx.state(patch)
        row.isDone = true
        ctx.state(patch)
        ctx.state(patch)
        row.rollID, row.players[2].roll = 92, 11
        ctx.state(patch)
        return table.concat(got, ",")
    end, ERA), "returned [LOOT_HISTORY_ROLL_CHANGED|1|2,LOOT_HISTORY_ROLL_COMPLETE]")
end)

test("history changes: Forever scopes updates by encounter and clears once", function()
    T.eq(ok(9, function(ctx)
        local got = watch("LOOT_HISTORY_UPDATE_DROP", "LOOT_HISTORY_UPDATE_ENCOUNTER", "LOOT_HISTORY_CLEAR_HISTORY")
        local drop = { lootListKey = 7, rollInfos = { { roll = 3 } } }
        local patch = { lootHistory = { encounters = { [33] = { drop }, [22] = { { lootListKey = 7 } } } } }
        ctx.state(patch)
        drop.rollInfos[1].roll = 90
        ctx.state(patch)
        ctx.state(patch)
        patch.lootHistory.encounters[33][2] = { lootListKey = 8 }
        ctx.state(patch)
        ctx.state({ lootHistory = false })
        ctx.state({ lootHistory = false })
        return table.concat(got, ",")
    end, FOREVER), "returned [LOOT_HISTORY_UPDATE_ENCOUNTER|22,LOOT_HISTORY_UPDATE_ENCOUNTER|33,LOOT_HISTORY_UPDATE_DROP|33|7,LOOT_HISTORY_UPDATE_ENCOUNTER|33,LOOT_HISTORY_CLEAR_HISTORY]")
end)

test("sorting and loot: master requests and encounter keys preserve distinct roll histories", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ player = { legacyLoot = true }, loot = { { id = 2589, masterRoll = { rollID = 7, timeLeft = 90 } } } })
        ctx.state({ lootHistory = { encounters = {
            [99] = { { lootListKey = 2, itemHyperlink = "A", rollInfos = { { state = 3, roll = 90 }, { state = 0, roll = 20, isWinner = true } } } },
            [98] = { { lootListKey = 2, itemHyperlink = "B" } },
        } } })
        local h = C_LootHistory
        local got = watch("START_LOOT_ROLL")
        DoMasterLootRoll(1)
        DoMasterLootRoll(1)
        local drop = h.GetSortedInfoForDrop(99, 2)
        drop.rollInfos[1].roll = 1
        return J(C_Loot.IsLegacyLootModeEnabled(), #got, got[1], GetLootRollTimeLeft(7), LootSlotHasItem(1),
            h.GetSortedInfoForDrop(99, 2).rollInfos[1].roll, h.GetSortedInfoForDrop(98, 2).itemHyperlink, h.GetSortedInfoForDrop(98, 1) == nil)
    end, FOREVER), "returned [true|1|START_LOOT_ROLL|7|90|90|true|20|B|true]")
end)

test("sorting and loot: slash roll numeric strings obey bounds and use the configured result", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ player = { randomRoll = 17 } })
            local frame, received = CreateFrame("Frame"), {}
            frame:RegisterEvent("CHAT_MSG_SYSTEM")
            frame:SetScript("OnEvent", function(_, _, ...)
                received[#received + 1] = { n = select("#", ...), ... }
            end)
            RandomRoll("1", "20")
            RandomRoll(20, 1)
            ctx.advance(0)
            assert(#received == 1)
            local args = received[1]
            assert(args.n == (toc == ERA and 17 or 18), "short chat payload")
            assert(args[1]:find("17") and args[2] == "" and args[8] == 0 and args[14] == false)
            if toc == FOREVER then assert(type(args[18]) == "table") end
            local r = ctx.character().player.lastRoll
            return J(r.min, r.max, r.result)
        end, toc), "returned [1|20|17]")
    end
end)

test("loot history: Forever encounter lists isolate state and group passes after other drops", function()
    T.eq(ok(9, function(ctx)
        local h = C_LootHistory
        local idle = #h.GetAllEncounterInfos()
        ctx.state({ lootHistory = {
            encounterInfos = {
                { encounterID = 99, encounterName = "Hall", startTime = GetTime(), duration = 20 },
                { encounterID = 97, encounterName = "Yard", startTime = GetTime(), duration = 0 },
            },
            encounters = { [99] = {
                { lootListKey = 2, itemHyperlink = "A", playerRollState = 5 },
                { lootListKey = 1, itemHyperlink = "B", playerRollState = 0, rollInfos = { { state = 0, roll = 1 }, { state = 0, roll = 9 } } },
            } },
        } })
        local info = h.GetAllEncounterInfos()
        info[1].encounterName = "Changed"
        local drops = h.GetSortedDropsForEncounter(99)
        drops[1].rollInfos[1].roll = 3
        ctx.advance(2)
        local encounter = h.GetInfoForEncounter(99)
        local valid = pcall(ctx.state, { lootHistory = { encounterInfos = { "Hall" } } })
        return J(idle, encounter.encounterName, h.GetLootHistoryTime() - encounter.startTime,
            drops[1].lootListKey, drops[2].lootListKey, h.GetSortedDropsForEncounter(99)[1].rollInfos[1].roll,
            #h.GetSortedDropsForEncounter(97), h.GetInfoForEncounter(98), h.GetSortedDropsForEncounter(98), valid)
    end, FOREVER), "returned [0|Hall|2|1|2|9|0|nil|nil|false]")
end)

test("loot history: CanLootUnit distinguishes an inaccessible corpse from no loot", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ target = { name = "Boar", dead = true, hasLoot = true, canLoot = false },
                nameplates = { { name = "Wolf", dead = true, hasLoot = true, canLoot = true } } })
            local valid = pcall(ctx.character, { target = { name = "Rat", hasLoot = "true" } })
            return J(J(CanLootUnit(UnitGUID("target"))), J(CanLootUnit(UnitGUID("nameplate1"))),
                J(CanLootUnit(UnitGUID("player"))), select("#", CanLootUnit("unknown")), valid)
        end, toc), "returned [true|false|true|true|false|false|0|false]")
    end
end)

test("reverse bag sorting preserves order of equal IDs on repeat", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ bags = { [0] = { size = 3, slots = { { id = 9, count = 3 }, { id = 9, count = 5 } } } } })
        local b = C_Container
        b.SetSortBagsRightToLeft(true)
        b.SortBags()
        local count = b.GetContainerItemInfo(0, 2).stackCount
        b.SortBags()
        return J(count, b.GetContainerItemInfo(0, 2).stackCount, b.GetContainerItemInfo(0, 3).stackCount)
    end, FOREVER), "returned [3|3|5]")
end)

test("collection state: Era hand capability, equipped weapons, shield and ranged display differ", function()
    T.eq(ok(9, function(ctx)
        local p = C_PaperDollInfo
        ctx.character({ player = { dualWield = true, rangedSlotShown = true }, equipment = {
            [16] = { id = 11, equipLoc = "INVTYPE_WEAPONMAINHAND" }, [17] = { id = 12, equipLoc = "INVTYPE_SHIELD" },
            [18] = { id = 13, equipLoc = "INVTYPE_RELIC" } } })
        local before = J(CanDualWield(), IsDualWielding(), p.OffhandHasShield(), p.IsRangedSlotShown(), IsRangedWeapon())
        ctx.character({ equipment = { [16] = { id = 11, equipLoc = "INVTYPE_WEAPON" }, [17] = { id = 14, equipLoc = "INVTYPE_WEAPONOFFHAND" },
            [18] = { id = 15, equipLoc = "INVTYPE_RANGEDRIGHT" } } })
        return J(before, IsDualWielding(), p.OffhandHasShield(), IsRangedWeapon())
    end, ERA), "returned [true|false|true|true|false|true|false|true]")
    T.eq(ok(9, function(ctx)
        ctx.character({ target = { name = "Scout", inspectItemLevel = 37 }, equipment = { [16] = { id = 11, equipLoc = "INVTYPE_WEAPON" },
            [17] = { id = 14, equipLoc = "INVTYPE_WEAPONOFFHAND" } } })
        local before = J(IsDualWielding(), C_PaperDollInfo.GetInspectItemLevel("target"))
        ctx.character({ target = false, equipment = false })
        return J(before, IsDualWielding(), C_PaperDollInfo.GetInspectItemLevel("target"))
    end, FOREVER), "returned [true|37|false|0]")
end)

test("collection state: appearance, source ownership and outfit lock are distinct", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local t, o = C_TransmogCollection, C_TransmogOutfitInfo
            ctx.state({ transmog = { sources = {
                [21] = { visualID = 5, itemID = 458, isCollected = true, name = "First" },
                [22] = { visualID = 5, itemID = 459, isCollected = false } },
                lockedOutfits = { [3] = true }, equippedOutfitID = 3 } })
            t.GetSourceInfo(21).name = "edited"
            local before = J(J(t.GetItemInfo(458)), J(t.GetItemInfo("item:459")), t.GetSourceInfo(21).name,
                t.PlayerHasTransmogItemModifiedAppearance(21), t.PlayerHasTransmogItemModifiedAppearance(22),
                o.IsLockedOutfit(4), o.IsEquippedGearOutfitLocked())
            ctx.state({ transmog = false })
            return J(before, select("#", t.GetSourceInfo(21)), o.IsEquippedGearOutfitLocked())
        end, toc), "returned [5|21|5|22|First|true|false|false|true|0|false]")
    end
end)

for _, toc in ipairs({ ERA, FOREVER }) do
    test("item changes census: " .. toc .. " socket preview, bound confirmation and commit", function()
        T.eq(ok(9, function(ctx)
            local s, b = C_ItemSocketInfo, C_Container
            ctx.character({ bags = { [0] = { slots = {
                { id = 80, name = "Helm", quality = 3, texture = 12, socketTypes = { "Red" }, gems = { { id = 81, name = "Old", link = "item:81" } } },
                { id = 82, name = "New", texture = 13, count = 2, link = "item:82", gemType = "Blue", bound = true } } } } })
            local before = J(b.SocketContainerItem(0, 1), s.GetNumSockets(), J(s.GetSocketItemInfo()), s.GetExistingSocketLink(1))
            b.PickupContainerItem(0, 2)
            s.ClickSocketButton(2)
            local held = CursorHasItem()
            s.ClickSocketButton(1)
            local preview = J(held, CursorHasItem(), J(s.GetNewSocketInfo(1)), s.HasBoundGemProposed(), s.GetNewSocketLink(1))
            s.AcceptSockets()
            local old = s.GetExistingSocketInfo(1)
            s.CompleteSocketing()
            s.CompleteSocketing()
            return J(before, preview, old, s.GetExistingSocketInfo(1), s.GetNewSocketLink(1) == nil,
                C_Item.GetItemGemID(b.GetContainerItemLink(0, 1), 1), b.GetContainerItemInfo(0, 2).stackCount)
        end, toc), "returned [true|1|Helm|12|3|item:81|true|false|New|13|false|true|item:82|Old|New|true|82|1]")
    end)

    test("item changes census: " .. toc .. " closing cancels a proposal without consuming inventory", function()
        T.eq(ok(9, function(ctx)
            local s, b = C_ItemSocketInfo, C_Container
            ctx.character({ equipment = { [5] = { id = 80, socketTypes = { "Red" }, refundable = true, boundTradeable = true } },
                bags = { [0] = { slots = { { id = 82, gemType = "Red" } } } } })
            SocketInventoryItem(5)
            b.PickupContainerItem(0, 1)
            s.ClickSocketButton(1)
            local before = J(s.GetSocketItemRefundable(), s.GetSocketItemBoundTradeable(), s.GetNewSocketLink(1) ~= nil)
            s.CloseSocketInfo()
            SocketInventoryItem(5)
            s.AcceptSockets()
            return J(before, s.GetNewSocketLink(1) == nil, s.GetExistingSocketLink(1) == nil, b.GetContainerItemID(0, 1))
        end, toc), "returned [true|true|true|true|true|82]")
    end)

    test("item changes census: " .. toc .. " upgrade costs accumulate and stale selections expire", function()
        T.eq(ok(9, function(ctx)
            local u = C_ItemUpgrade
            ctx.character({ money = 8, bags = { [0] = { slots = { { id = 97, name = "Ring", link = "item:97", itemLevel = 10,
                upgrade = { currUpgrade = 1, maxUpgrade = 3, upgradeLevelInfos = {
                    { upgradeLevel = 1, effects = { "A" } }, { upgradeLevel = 2, moneyCost = 3, itemLevelIncrement = 2, effects = { "B" } },
                    { upgradeLevel = 3, moneyCost = 6, itemLevelIncrement = 5, effects = { "C" } } } } } } } } })
            local loc = ItemLocation:CreateFromBagAndSlot(0, 1)
            C_Container.PickupContainerItem(0, 1)
            u.SetItemUpgradeFromCursorItem()
            local before = J(CursorHasItem(), u.CanUpgradeItem(loc), u.GetItemHyperlink(), u.GetNumItemUpgradeEffects(), J(u.GetItemUpgradeEffect(1, 2)))
            u.GetItemUpgradeItemInfo().upgradeLevelInfos[2].moneyCost = 1
            u.UpgradeItem(2)
            local unchanged = GetMoney()
            u.UpgradeItem(1)
            local info = u.GetItemUpgradeItemInfo()
            local after = J(GetMoney(), info.currUpgrade, info.upgradeLevelInfos[2].itemLevelIncrement)
            ctx.character({ bags = { [0] = { slots = { 97 } } } })
            return J(before, unchanged, after, select("#", u.GetItemUpgradeItemInfo()))
        end, toc), "returned [false|true|item:97|1|A|C|8|5|2|3|0]")
    end)
end

test("item changes census: Era socket globals use the same selection", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ equipment = { [1] = { id = 1, socketTypes = { "Red" } } } })
        SocketInventoryItem(1)
        local before = J(GetNumSockets(), GetSocketTypes(1), HasBoundGemProposed())
        CloseSocketInfo()
        return J(before, C_ItemSocketInfo.GetNumSockets())
    end, ERA), "returned [1|Red|false|0]")
end)

test("item changes census: Forever location selection, PvP levels and watermarks", function()
    T.eq(ok(9, function(ctx)
        local u = C_ItemUpgrade
        ctx.state({ itemUpgrade = { watermarks = { [3] = { character = 22, account = 29 } } } })
        ctx.character({ equipment = { [1] = { id = 17, bound = true, itemLevel = 15, upgrade = { highWatermarkSlot = 3,
            upgradeLevelInfos = { { pvpItemLevel = 18 }, { pvpItemLevel = 24, itemLevelIncrement = 4 } } } } } })
        u.SetItemUpgradeFromLocation(ItemLocation:CreateFromEquipmentSlot(1))
        local before = J(u.IsItemBound(), J(u.GetItemUpgradeCurrentLevel()), J(u.GetItemUpgradePvpItemLevelDeltaValues(1)),
            u.GetHighWatermarkSlotForItem(17), J(u.GetHighWatermarkForItem("item:17")), J(u.GetHighWatermarkForSlot(3)))
        u.ClearItemUpgrade()
        return J(before, select("#", u.GetItemHyperlink()))
    end, FOREVER), "returned [true|15|false|18|24|3|22|29|22|29|0]")
end)

test("collection state: socket indexes belong to the selected item and close is idempotent", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local s = C_ItemSocketInfo
            ctx.character({ equipment = { [5] = { id = 91, socketTypes = { "Red", "Blue" } } } })
            local events = watch("SOCKET_INFO_UPDATE", "SOCKET_INFO_CLOSE")
            SocketInventoryItem(5)
            local before = J(s.GetSocketTypes(1), s.GetSocketTypes(2), s.GetSocketTypes(3) == nil)
            s.CloseSocketInfo()
            s.CloseSocketInfo()
            ctx.advance(0)
            local closed = J(s.GetSocketTypes(1) == nil, table.concat(events, ","))
            SocketInventoryItem(5)
            ctx.character({ equipment = { [5] = { id = 91, socketTypes = { "Yellow" } } } })
            return J(before, closed, s.GetSocketTypes(1) == nil)
        end, toc), "returned [Red|Blue|true|true|SOCKET_INFO_UPDATE,SOCKET_INFO_CLOSE|true]")
    end
end)

test("collection state: reforge uses the live cursor location without consuming it", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ bags = { [0] = { slots = { { id = 90, name = "Belt", quality = 3,
            reforge = { index = 8, soulbound = "Bound", cost = 250 } } } } } })
        C_Container.PickupContainerItem(0, 1)
        C_Reforge.SetReforgeFromCursorItem()
        local info = J(C_Reforge.GetReforgeItemInfo())
        C_Reforge.CloseReforge()
        return J(info, CursorHasItem(), C_Container.GetContainerItemID(0, 1), select("#", C_Reforge.GetReforgeItemInfo()))
    end, ERA), "returned [8|90|Belt|3|Bound|250|false|90|0]")
end)

test("collection state: scrap slots are zero based and never consume or duplicate inventory", function()
    T.eq(ok(9, function(ctx)
        local s, b = C_ScrappingMachineUI, C_Container
        ctx.character({ bags = { [0] = { slots = { { id = 90, scrappable = true }, { id = 91, scrappable = true } } } } })
        local events = watch("SCRAPPING_MACHINE_ITEM_ADDED", "SCRAPPING_MACHINE_ITEM_REMOVED")
        b.PickupContainerItem(0, 1)
        s.DropPendingScrapItemFromCursor(9)
        local held = CursorHasItem()
        s.DropPendingScrapItemFromCursor(0)
        local loc = s.GetCurrentPendingScrapItemLocationByIndex(0)
        local before = J(held, CursorHasItem(), s.HasScrappableItems(), J(loc:GetBagAndSlot()), C_Item.GetItemID(loc))
        s.RemoveAllScrapItems()
        s.RemoveAllScrapItems()
        ctx.advance(0)
        local cleared = J(b.GetContainerItemID(0, 1), s.HasScrappableItems(), table.concat(events, ","))
        b.PickupContainerItem(0, 2)
        s.DropPendingScrapItemFromCursor(8)
        ctx.character({ bags = { [0] = { slots = { [2] = 91 } } } })
        return J(before, cleared, s.GetCurrentPendingScrapItemLocationByIndex(8) == nil)
    end, FOREVER), "returned [true|false|true|0|1|90|90|false|SCRAPPING_MACHINE_ITEM_ADDED|0,SCRAPPING_MACHINE_ITEM_REMOVED|0|true]")
end)

for _, toc in ipairs({ ERA, FOREVER }) do
    test("account collections: " .. toc .. " toy filters preserve progress, direct lookup and ownership", function()
        T.eq(ok(9, function(ctx)
            local t = C_ToyBox
            ctx.character({ player = { toys = { [1] = true, [2] = true } } })
            ctx.state({ toyBox = {
                [1] = { name = "Boat", source = 1, expansion = 0, usable = false },
                [2] = { name = "Kite", source = 2, expansion = 1, link = "item:2" },
                [3] = { name = "Paper Kite", source = 1, expansion = 1 },
                [4] = { name = "Secret", source = 1, expansion = 1, hideUntilLearned = true },
            } })
            local a = J(t.GetNumToys(), t.GetNumTotalDisplayedToys(), t.GetNumLearnedDisplayedToys(), t.GetNumFilteredToys())
            t.SetFilterString("KITE")
            t.SetAllSourceTypeFilters(false)
            t.SetSourceTypeFilter(1, true)
            local b = J(t.GetNumFilteredToys(), t.GetToyFromIndex(1), t.GetToyLink(2), t.GetToyInfo(2), t.GetNumLearnedDisplayedToys())
            t.SetAllSourceTypeFilters(true)
            t.SetFilterString("")
            t.SetUncollectedShown(false)
            t.SetUnusableShown(false)
            local c = J(t.GetToyFromIndex(1), t.GetNumFilteredToys(), t.GetUncollectedShown(), t.GetUnusableShown())
            t.SetAllExpansionTypeFilters(false)
            t.SetExpansionTypeFilter(1, true)
            t.SetUnusableShown(true)
            t.ForceToyRefilter()
            local d = J(t.GetToyFromIndex(1), t.IsExpansionTypeFilterChecked(2), t.IsSourceTypeFilterChecked(1))
            t.SetCollectedShown(false)
            return J(a, b, c, d, t.GetNumFilteredToys(), t.GetNumTotalDisplayedToys(), t.GetCollectedShown())
        end, toc), "returned [4|3|2|3|1|3|item:2|2|2|2|1|false|false|1|false|true|0|3|false]")
    end)

    test("account collections: " .. toc .. " favorites and fanfare update the same toy and reset with a new snapshot", function()
        T.eq(ok(9, function(ctx)
            local t, ti = C_ToyBox, C_ToyBoxInfo
            ctx.character({ player = { toys = { [11] = true } } })
            ctx.state({ toyBox = { [10] = { name = "Other" }, [11] = { name = "Top", hasFanfare = true } } })
            ctx.advance(0)
            local events = watch("TOYS_UPDATED")
            t.SetIsFavorite(10, true); t.SetIsFavorite(11, true); t.SetIsFavorite(11, true)
            local a = J(t.HasFavorites(), t.GetIsFavorite(10), t.GetIsFavorite(11), ti.NeedsFanfare(11))
            ti.ClearFanfare(11)
            ctx.advance(0)
            local b = J(select(4, t.GetToyInfo(11)), ti.NeedsFanfare(11), #events)
            ctx.state({ toyBox = false })
            return J(a, b, t.HasFavorites(), t.GetNumToys(), t.GetToyFromIndex(1) == nil)
        end, toc), "returned [true|false|true|true|true|false|2|false|0|true]")
    end)

    test("account collections: " .. toc .. " heirlooms retain boolean ownership, class filters and hidden rows", function()
        T.eq(ok(9, function(ctx)
            local h = C_Heirloom
            ctx.state({ account = { heirlooms = { [10] = true, [12] = true }, heirloomCatalog = {
                [10] = { name = "Helm", equipLoc = "INVTYPE_HEAD", texture = 9, source = 1, classID = 1, specID = 5, link = "item:10" },
                [11] = { name = "Robe", source = 2, classID = 5 }, [13] = { name = "Ring", hideUntilLearned = true } } } })
            local ids = h.GetHeirloomItemIDs()
            ids[1] = 1
            local a = J(h.GetNumKnownHeirlooms(), h.GetNumHeirlooms(), h.GetNumDisplayedHeirlooms(), h.GetHeirloomItemIDs()[1],
                h.PlayerHasHeirloom(12), h.IsItemHeirloom(11), h.PlayerHasHeirloom(11))
            h.SetClassAndSpecFilters(5, 0)
            h.SetCollectedHeirloomFilter(false)
            local b = J(h.GetHeirloomItemIDFromDisplayedIndex(1), h.GetClassAndSpecFilters())
            h.SetHeirloomSourceFilter(2, false)
            local c = J(h.GetNumDisplayedHeirlooms(), h.GetHeirloomSourceFilter(2))
            h.SetClassAndSpecFilters(0, 0)
            h.SetCollectedHeirloomFilter(true); h.SetUncollectedHeirloomFilter(false)
            h.SetSearch("HELM")
            return J(a, b, c, h.GetNumDisplayedHeirlooms(), h.GetHeirloomLink(10), h.GetHeirloomInfo(10))
        end, toc), "returned [2|4|3|10|true|true|false|11|5|0|0|false|1|item:10|Helm|INVTYPE_HEAD|false|9|0|1|false|nil|nil|nil]")
    end)

    test("account collections: " .. toc .. " upgrades consume one pending choice and creation requires bag space", function()
        T.eq(ok(9, function(ctx)
            local h = C_Heirloom
            ctx.character({ bags = { [0] = { size = 1 } } })
            ctx.state({ account = { heirlooms = { [11] = true }, pendingHeirloomUpgrade = { [11] = true },
                heirloomCatalog = { [10] = { name = "Other", maxUpgradeLevel = 1 },
                    [11] = { name = "Helm", upgradeLevel = 1, maxUpgradeLevel = 3, upgrades = { [2] = { maxLevel = 60, link = "item:11:2" } } } } } })
            local events = watch("HEIRLOOMS_UPDATED")
            h.UpgradeHeirloom(10); h.CreateHeirloom(10)
            local a = J(h.IsPendingHeirloomUpgrade(), h.CanHeirloomUpgradeFromPending(11), h.CanHeirloomUpgradeFromPending(10),
                C_Container.GetContainerItemID(0, 1) == nil)
            h.UpgradeHeirloom(11); h.UpgradeHeirloom(11)
            h.CreateHeirloom(11); h.CreateHeirloom(11)
            ctx.advance(0)
            return J(a, h.IsPendingHeirloomUpgrade(), select(5, h.GetHeirloomInfo(11)), select(10, h.GetHeirloomInfo(11)),
                h.GetHeirloomMaxUpgradeLevel(11), C_Container.GetContainerItemID(0, 1), C_Container.GetContainerItemLink(0, 1), #events)
        end, toc), "returned [true|true|false|true|false|2|60|3|11|item:11:2|1]")
    end)
end

test("account collections: indexed scans refresh after favorite changes and a new owner", function()
    T.eq(ok(9, function(ctx)
        local t = C_ToyBox
        ctx.character({ player = { toys = { [12] = true } } })
        ctx.state({ toyBox = { [11] = { name = "One" }, [12] = { name = "Two", hideUntilLearned = true } } })
        local a = t.GetToyFromIndex(1)
        t.SetIsFavorite(12, true)
        local b = t.GetToyFromIndex(1)
        ctx.character({ player = { toys = { [11] = true } } })
        return J(a, b, t.GetToyFromIndex(1), t.GetNumFilteredToys())
    end, FOREVER), "returned [11|12|11|1]")
end)

test("account collections: Forever filter resets restore all sources and leave search independent", function()
    T.eq(ok(9, function(ctx)
        local h, hi, t, ti = C_Heirloom, C_HeirloomInfo, C_ToyBox, C_ToyBoxInfo
        ctx.character({ player = { toys = { [4] = true } } })
        ctx.state({ toyBox = { [4] = { name = "Tree" } }, account = { heirlooms = { [3] = true } } })
        h.SetSearch("absent")
        hi.SetAllCollectionFilters(false); hi.SetAllSourceFilters(false)
        t.SetAllSourceTypeFilters(false)
        local a = J(hi.HeirloomsAvailable(), hi.AreAllCollectionFiltersChecked(), hi.AreAllSourceFiltersChecked(),
            hi.IsUsingDefaultFilters(), ti.HasAnyToy(), ti.IsUsingDefaultFilters(), ti.IsToySourceValid(0))
        hi.SetDefaultFilters(); ti.SetDefaultFilters()
        return J(a, h.GetCollectedHeirloomFilter(), h.GetUncollectedHeirloomFilter(), hi.IsHeirloomSourceValid(1),
            hi.IsUsingDefaultFilters(), h.GetNumDisplayedHeirlooms(), ti.IsUsingDefaultFilters(), t.GetNumFilteredToys())
    end, FOREVER), "returned [true|false|false|false|true|false|false|true|true|true|true|0|true|1]")
end)

test("collection state: toys require ownership and store availability requires products", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ player = { toys = { [10] = true, [11] = true } } })
        ctx.state({ toyBox = { [10] = { name = "Kite" }, [11] = { name = "Boat", usable = false }, [12] = { name = "Hat" } },
            flags = { store = true, storeProducts = { 81 } } })
        C_ToyBox.PickupToyBoxItem(12)
        local before = J(GetCursorInfo() == nil, C_ToyBox.IsToyUsable(10), C_ToyBox.IsToyUsable(11), C_ToyBox.IsToyUsable(12), C_StorePublic.HasPurchaseableProducts())
        C_ToyBox.PickupToyBoxItem(10)
        ctx.state({ flags = { store = true, storeProducts = {} } })
        return J(before, J(GetCursorInfo()), C_StorePublic.HasPurchaseableProducts())
    end, ERA), "returned [true|true|false|false|true|toy|10|false]")
end)

test("collection state: token update publishes a price with a result and keeps failure distinct", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local w, f, got = C_WowTokenPublic, CreateFrame("Frame"), {}
            f:RegisterEvent("TOKEN_MARKET_PRICE_UPDATED")
            f:SetScript("OnEvent", function(_, _, code) got[#got + 1] = J(code, w.GetCurrentMarketPrice()) end)
            ctx.state({ tokenMarket = { price = 100, result = 1 } })
            w.UpdateMarketPrice()
            ctx.advance(0)
            ctx.state({ tokenMarket = { result = 4 } })
            w.UpdateMarketPrice()
            ctx.advance(0)
            return table.concat(got, ",")
        end, toc), "returned [1|100,4|nil]")
    end
end)

for _, toc in ipairs({ ERA, FOREVER }) do
    local client = toc == ERA and "Era" or "Forever"
    test("display queries: " .. client .. " view movement and input are independent", function()
        T.eq(ok(9, function(ctx)
            ctx.character({ input = { zoom = 9, composing = true, draggingThumb = "CTScaleSlider" } })
            local slider = CreateFrame("Slider", "CTScaleSlider")
            local box = CreateFrame("EditBox")
            box:SetFocus()
            MoveViewLeftStart(0.25)
            local left = ctx.character().input.viewLeft
            MoveViewRightStart(0.75)
            MoveViewLeftStop()
            local mid = ctx.character().input
            MoveViewRightStop()
            return J(left, mid.viewRight, mid.viewLeft, ctx.character().input.viewRight,
                GetCameraZoom(), box:IsInIMECompositionMode(), slider:IsDraggingThumb())
        end, toc), "returned [0.25|0.75|nil|nil|9|true|true]")
    end)
    test("display queries: " .. client .. " scale and graphics restart reflect display state", function()
        T.eq(ok(9, function(ctx)
            ctx.character({ screen = { width = 2048, height = 1024, uiScale = 0.75 } })
            SetupFullscreenScale()
            RestartGx()
            RestartGx()
            local screen = ctx.character().screen
            local before = J(UIParent:GetScale(), screen.gxRestarts, screen.gx.width, screen.gx.height)
            ctx.character({ screen = { width = 1920, height = 1080, uiScale = 0.9 } })
            SetupFullscreenScale()
            return J(before, UIParent:GetScale(), ctx.character().screen.gx)
        end, toc), "returned [0.75|2|2048|1024|0.9|nil]")
    end)
    test("display commit: " .. client .. " applies window state and reports graphics restart", function()
        T.eq(ok(9, function(ctx)
            local calls={}
            local frame=CreateFrame("Frame")
            frame:RegisterEvent("GX_RESTARTED")
            frame:SetScript("OnEvent",function(_,event,...)
                calls[#calls+1]=J(event,select("#",...),ctx.character().screen.gxRestarts,ctx.state().video.window==nil)
            end)
            ctx.state({video={current={x=1024,y=768}}})
            SetCVar("gxMonitor",2)
            SetCVar("gxMaximize",1)
            SetCVar("vsync",0)
            SetCVar("NotchedDisplayMode",2)
            SettingsPanel:FinalizeCommit(false,true,true,true)
            local window=ctx.state().video.window or {}
            return J(table.concat(calls,","),window.width,window.height,window.monitor,window.fullscreen,window.vsync,
                window.notchMode,ctx.state().reloadRequested==true)
        end,toc),"returned [GX_RESTARTED|0|1|true|1024|768|2|true|false|2|"..(toc==FOREVER and "true" or "false").."]")
    end)
    test("display queries: " .. client .. " client error identifiers and optional sounds", function()
        T.eq(ok(9, function(ctx)
            local id = LE_GAME_ERR_NOT_ENOUGH_MONEY
            local before = GetGameMessageInfo(id)
            ctx.character({ channels = { gameMessages = { [id] = { soundKitID = 28, voiceID = 32 } } } })
            local name, sound, voice = GetGameMessageInfo(id)
            return J(before, name, sound, voice, select("#", GetGameMessageInfo(9999999)))
        end, toc), "returned [ERR_NOT_ENOUGH_MONEY|ERR_NOT_ENOUGH_MONEY|28|32|0]")
    end)
    test("display queries: " .. client .. " coin icon tiers use copper thresholds", function()
        T.eq(ok(9, function(ctx)
            ctx.character({ currencies = { coinIcons = { [0] = 11, [100] = 22, [10000] = 33 } } })
            local coin = C_CurrencyInfo.GetCoinIcon
            local before = J(coin(0), coin(99), coin(100), coin(9999), coin(10000))
            ctx.character({ currencies = { coinIcons = { [1] = 44 } } })
            return J(before, coin(15), GetCoinIcon and GetCoinIcon(15))
        end, toc), "returned [11|11|22|22|33|44|" .. (toc == ERA and "44" or "nil") .. "]")
    end)
end

test("display queries: Forever paper doll color follows equipped item level", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ stats = { itemLevelColors = { [0] = { 1, 1, 1 }, [10] = { 0.25, 0.5, 0.75 } } } })
        local before = J(GetItemLevelColor())
        ctx.character({ equipment = { [1] = { id = 501, itemLevel = 160 } } })
        return J(before, GetItemLevelColor())
    end, FOREVER), "returned [1|1|1|0.25|0.5|0.75]")
end)

for _, toc in ipairs({ ERA, FOREVER }) do
    test("service transitions: " .. toc .. " travel preserves login and enters a new instance once", function()
        T.eq(ok(9, function(ctx)
            local events = watch("LOADING_SCREEN_ENABLED", "PLAYER_LEAVING_WORLD", "PLAYER_ENTERING_WORLD", "LOADING_SCREEN_DISABLED")
            assert(not pcall(ctx.character, { instance = { loading = 1 } }))
            ctx.character({ instance = { loading = true } })
            ctx.character({ instance = { loading = true } })
            assert(IsLoggedIn() and not IsPlayerInWorld())
            ctx.character({ instance = { name = "Cave", type = "party" } })
            assert(IsPlayerInWorld())
            return table.concat(events, ",")
        end, toc), "returned [LOADING_SCREEN_ENABLED,PLAYER_LEAVING_WORLD,PLAYER_ENTERING_WORLD|false|false,LOADING_SCREEN_DISABLED]")
    end)
    test("service transitions: " .. toc .. " pet updates require a continuing pet", function()
        T.eq(ok(9, function(ctx)
            local events = watch("UNIT_HAPPINESS", "UNIT_PET_EXPERIENCE", "PET_UI_UPDATE", "PET_BAR_UPDATE_COOLDOWN")
            local pet = { name = "Scout", guid = "Pet-1", happiness = 1, xp = 1 }
            ctx.character({ pet = pet })
            pet.xp, pet.happiness = 3, 2
            local patch = { pet = pet, cooldowns = { petactions = { { start = 1, duration = 2 } } } }
            ctx.character(patch)
            ctx.character(patch)
            pet.guid, pet.xp = "Pet-2", 0
            ctx.character({ pet = pet })
            table.sort(events)
            return table.concat(events, ",")
        end, toc), "returned [PET_BAR_UPDATE_COOLDOWN,PET_UI_UPDATE,UNIT_HAPPINESS|pet,UNIT_PET_EXPERIENCE|player]")
    end)
    test("service transitions: " .. toc .. " action subscriptions and sorted usability changes", function()
        T.eq(ok(9, function(ctx)
            local a, log = C_ActionBar, {}
            local f = CreateFrame("Frame")
            f:RegisterEvent("ACTION_RANGE_CHECK_UPDATE")
            f:RegisterEvent("ACTION_USABLE_CHANGED")
            f:SetScript("OnEvent", function(_, event, ...)
                if event == "ACTION_RANGE_CHECK_UPDATE" then
                    log[#log + 1] = J(...)
                else
                    for _, row in ipairs((...)) do
                        log[#log + 1] = J(row.slot, row.usable, row.noMana)
                    end
                end
            end)
            local slots = { [4] = { type = "spell", id = 17, inRange = true },
                [1] = { type = "spell", id = 78, inRange = true } }
            ctx.character({ actionbars = slots })
            a.EnableActionRangeCheck(4, true)
            slots[1].usable, slots[4].usable, slots[4].noMana = false, false, true
            slots[1].inRange, slots[4].inRange = false, false
            ctx.character({ actionbars = slots })
            ctx.character({ actionbars = slots })
            slots[4].inRange = nil
            ctx.character({ actionbars = slots })
            a.EnableActionRangeCheck(4, false)
            slots[4].inRange = true
            ctx.character({ actionbars = slots })
            return table.concat(log, ",")
        end, toc), "returned [4|false|true,1|false|false,4|false|true,4|false|false]")
    end)
    test("service transitions: " .. toc .. " inspection cancellation and stable snapshots", function()
        T.eq(ok(9, function(ctx)
            local got = watch("INSPECT_READY", "PET_STABLE_SHOW", "PET_STABLE_CLOSED", "BAG_NEW_ITEMS_UPDATED")
            ctx.character({ target = { name = "Scout", player = true, guid = "Player-1-4", distance = 10 },
                bags = { [0] = { slots = { { id = 118, isNew = true } } } } })
            NotifyInspect("target")
            ClearInspectPlayer()
            ctx.advance(0)
            NotifyInspect("target")
            ctx.character({ target = { name = "Peer", player = true, guid = "Player-1-5", distance = 10 } })
            ctx.advance(0)
            NotifyInspect("target")
            ctx.advance(0)
            ctx.state({ stable = { atMaster = true } })
            ctx.state({ stable = { atMaster = true } })
            ctx.state({ stable = false })
            C_NewItems.RemoveNewItem(0, 1)
            C_NewItems.RemoveNewItem(0, 1)
            C_NewItems.ClearAll()
            return table.concat(got, ",")
        end, toc), "returned [INSPECT_READY|Player-1-5,PET_STABLE_SHOW,PET_STABLE_CLOSED,BAG_NEW_ITEMS_UPDATED]")
    end)
    test("service transitions: " .. toc .. " party GUID persists through roster changes", function()
        T.eq(ok(9, function(ctx)
            local got = watch("GROUP_FORMED", "GROUP_LEFT")
            ctx.character({ group = { partyGUID = "Party-1-3", members = { { name = "Scout" } } } })
            ctx.character({ group = { partyGUID = "Party-1-3", members = { { name = "Healer" } } } })
            local leave = C_PartyInfo.LeaveParty or LeaveParty
            leave(2)
            leave(1)
            leave(1)
            return table.concat(got, ",")
        end, toc), "returned [GROUP_FORMED|1|Party-1-3,GROUP_LEFT|1|Party-1-3]")
    end)
    test("progress events: " .. toc .. " quest identity survives reordering and repeated completion", function()
        T.eq(ok(9, function(ctx)
            local got = watch("QUEST_WATCH_UPDATE", "QUEST_AUTOCOMPLETE")
            local objective = { text = "Collect", done = false }
            local q = { id = 7, title = "Gather", objectives = { objective }, isAutoComplete = true }
            local other = { id = 8, title = "Talk" }
            ctx.character({ quests = { q, other } })
            ctx.character({ quests = { other, q } })
            objective.done = true
            ctx.character({ quests = { other, q } })
            ctx.character({ quests = { q } })
            return table.concat(got, ",")
        end, toc), "returned [QUEST_WATCH_UPDATE|7,QUEST_AUTOCOMPLETE|7]")
    end)
    test("progress events: " .. toc .. " map exploration and points refresh independently", function()
        T.eq(ok(9, function(ctx)
            local got = watch("MAP_EXPLORATION_UPDATED", "AREA_POIS_UPDATED")
            local layer = { pois = { { areaPoiID = 11 } } }
            local place = { location = { mapID = 1411, maps = { [1411] = layer } } }
            ctx.character(place)
            layer.explored = { { areaID = 8, left = 0, top = 0, right = 1, bottom = 1 } }
            ctx.character(place)
            ctx.character(place)
            layer.pois = {}
            ctx.character(place)
            return table.concat(got, ",")
        end, toc), "returned [AREA_POIS_UPDATED,MAP_EXPLORATION_UPDATED,AREA_POIS_UPDATED]")
    end)
    test("progress events: " .. toc .. " connected devices and pet bar changes", function()
        T.eq(ok(9, function(ctx)
            local got = watch("GAME_PAD_CONNECTED", "GAME_PAD_DISCONNECTED", "PET_BAR_UPDATE_USABLE")
            local device = { name = "Pad" }
            local input = { input = { gamepad = { devices = { [1] = device } } } }
            ctx.character(input)
            device.name = "Renamed"
            ctx.character(input)
            ctx.character({ input = false })
            local a = { name = "Bite" }
            local patch = { pet = { name = "Pet", guid = "Pet-1", actions = { a } } }
            ctx.character(patch)
            a.usable = false
            ctx.character(patch)
            assert(not GetPetActionSlotUsable(1))
            ctx.character(patch)
            a.usable = true
            ctx.character(patch)
            return table.concat(got, ",")
        end, toc), "returned [GAME_PAD_CONNECTED,GAME_PAD_DISCONNECTED,PET_BAR_UPDATE_USABLE,PET_BAR_UPDATE_USABLE]")
    end)
    test("progress events: " .. toc .. " changed spell icon names the base spell", function()
        T.eq(ok(9, function(ctx)
            local got = watch("SPELL_UPDATE_ICON", "SPELL_TEXT_UPDATE")
            local spell = { id = 100, icon = 1, rank = "One" }
            local patch = { spellbook = { tabs = { { spells = { spell } } }, overrides = { [78] = 100 } } }
            ctx.character(patch)
            spell.icon, spell.rank = 2, "Two"
            ctx.character(patch)
            ctx.character(patch)
            return table.concat(got, ",")
        end, toc), "returned [SPELL_UPDATE_ICON|78,SPELL_TEXT_UPDATE|100]")
    end)
    test("unit transitions: " .. toc .. " roster identity, role and range changes", function()
        T.eq(ok(9, function(ctx)
            local got = watch("ROLE_CHANGED_INFORM", "UNIT_IN_RANGE_UPDATE", "UNIT_OTHER_PARTY_CHANGED")
            local ann = { name = "Ann", class = "PRIEST", role = "DAMAGER" }
            local group = { members = { ann, { name = "Bob" } } }
            ctx.character({ player = { name = "Chris" }, group = group })
            UnitSetRole("party1", "HEALER")
            UnitSetRole("party1", "HEALER")
            group.members = { group.members[2], ann }
            ann.outOfRange, ann.otherParty = true, true
            ctx.character({ group = group })
            local near = UnitInRange("party2")
            assert((issecretvalue(near) or near == false) and UnitInOtherParty("party2")) -- Forever hides the value (measured)
            ctx.character({ group = group })
            ann.outOfRange, ann.otherParty = nil, nil
            ctx.character({ group = group })
            return table.concat(got, ",")
        end, toc), "returned [ROLE_CHANGED_INFORM|Ann|Chris|DAMAGER|HEALER,UNIT_IN_RANGE_UPDATE|party2|false,UNIT_OTHER_PARTY_CHANGED|party2,UNIT_IN_RANGE_UPDATE|party2|true,UNIT_OTHER_PARTY_CHANGED|party2]")
    end)
    test("unit transitions: " .. toc .. " combat has one effective state", function()
        T.eq(ok(9, function(ctx)
            local got = watch("PLAYER_IN_COMBAT_CHANGED")
            ctx.character({ player = { combat = true } })
            ctx.combat(true)
            ctx.character({ player = {} })
            assert(PlayerIsInCombat())
            ctx.character({ player = { combat = true } })
            ctx.combat(false)
            assert(PlayerIsInCombat())
            ctx.character({ player = {} })
            return table.concat(got, ",")
        end, toc), "returned [PLAYER_IN_COMBAT_CHANGED|true,PLAYER_IN_COMBAT_CHANGED|false]")
    end)
    test("unit transitions: " .. toc .. " combat and vehicle events carry state", function()
        T.eq(ok(9, function(ctx)
            local got = watch("PLAYER_IN_COMBAT_CHANGED", "UNIT_ENTERING_VEHICLE", "UNIT_ENTERED_VEHICLE", "UPDATE_STEALTH")
            ctx.combat(true)
            ctx.combat(true)
            ctx.combat(false)
            local patch = { player = { stealthed = true, vehicle = true, controllingVehicle = false,
                vehicleEntry = { showVehicleFrame = true, vehicleGUID = "Vehicle-1", vehicleUIIndicatorID = 3,
                    mayChooseExit = false, hasPitch = true } } }
            ctx.character(patch)
            ctx.character(patch)
            ctx.character({ player = {} })
            return table.concat(got, ",")
        end, toc), "returned [PLAYER_IN_COMBAT_CHANGED|true,PLAYER_IN_COMBAT_CHANGED|false,UPDATE_STEALTH,"
            .. "UNIT_ENTERING_VEHICLE|player|true|false|3|Vehicle-1|false|true,UNIT_ENTERED_VEHICLE|player|true|false|3|Vehicle-1|false|true,UPDATE_STEALTH]")
    end)
    test("unit transitions: " .. toc .. " pet training, arena preparation and honor", function()
        T.eq(ok(9, function(ctx)
            local got = watch("UNIT_PET_TRAINING_POINTS", "ARENA_PREP_OPPONENT_SPECIALIZATIONS", "PVP_TIMER_UPDATE", "PLAYER_PVP_KILLS_CHANGED")
            ctx.character({ pet = { name = "Pet", guid = "Pet-1", totalPoints = 5, usedPoints = 0 } })
            local patch = { pet = { name = "Pet", guid = "Pet-1", totalPoints = 5, usedPoints = 1 },
                pvp = { arena = { { specID = 71 } }, timerMS = 1000, honor = { lifetime = { honorableKills = 5 } } } }
            ctx.character(patch)
            patch.pvp.arena[1].crowdControl = { spellID = 42292 }
            ctx.character(patch)
            patch.pet.usedPoints, patch.pvp.honor.lifetime.honorableKills = 2, 6
            patch.pvp.arena[1].specID, patch.pvp.timerMS = 72, 0
            ctx.character(patch)
            table.sort(got)
            return table.concat(got, ",")
        end, toc), "returned [ARENA_PREP_OPPONENT_SPECIALIZATIONS,ARENA_PREP_OPPONENT_SPECIALIZATIONS,"
            .. "PLAYER_PVP_KILLS_CHANGED|player,PLAYER_PVP_KILLS_CHANGED|player,PVP_TIMER_UPDATE|player,PVP_TIMER_UPDATE|player,"
            .. "UNIT_PET_TRAINING_POINTS|pet,UNIT_PET_TRAINING_POINTS|pet]")
    end)
    test("unit transitions: " .. toc .. " death records a filterable combat log row before delivery", function()
        T.eq(ok(9, function(ctx)
            local log, got, f = C_CombatLog, {}, CreateFrame("Frame")
            f:RegisterEvent("COMBAT_LOG_EVENT")
            f:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED")
            f:SetScript("OnEvent", function(_, event, ...)
                assert(select("#", ...) == 0)
                local row = { CombatLogGetCurrentEventInfo() }
                assert(row[2] == "UNIT_DIED" and row[8] == UnitGUID("player") and row[9] == UnitName("player"))
                assert(row[10] ~= 0 and UnitIsDead("player"))
                got[#got + 1] = event
            end)
            log.SetFilteredEventsEnabled(true)
            if not log.AddEventFilter then
                ctx.character({ player = { dead = true } })
                return J(#ctx.state().combatLog.entries, table.concat(got, ","))
            end
            log.AddEventFilter("SPELL_DAMAGE")
            ctx.character({ player = { dead = true } })
            ctx.character({ player = { dead = true } })
            ctx.character({ player = {} })
            log.ClearEventFilters()
            log.AddEventFilter("UNIT_DIED")
            ctx.character({ player = { dead = true } })
            return J(#ctx.state().combatLog.entries, table.concat(got, ","))
        end, toc), toc == ERA and "returned [2|COMBAT_LOG_EVENT_UNFILTERED,COMBAT_LOG_EVENT,COMBAT_LOG_EVENT_UNFILTERED]" or "returned [0|]")
    end)
    test("unit transitions: " .. toc .. " display, movement, timers and charges ignore repeated snapshots", function()
        T.eq(ok(9, function(ctx)
            local got = watch("PLAYER_STARTED_MOVING", "PLAYER_STOPPED_MOVING", "UNIT_MODEL_CHANGED",
                "UNIT_PORTRAIT_UPDATE", "UNIT_POWER_BAR_SHOW", "UNIT_POWER_BAR_HIDE", "SPELL_UPDATE_CHARGES",
                "MIRROR_TIMER_START", "MIRROR_TIMER_PAUSE", "MIRROR_TIMER_STOP")
            local timer = { timer = "BREATH", value = 50, maxvalue = 100, label = "Air" }
            local patch = { player = { moving = true, displayID = 22, powerBarID = 3 },
                mirror = { timer }, cooldowns = { spells = { [78] = { charges = { current = 1, max = 2 } } } } }
            ctx.character(patch)
            ctx.character(patch)
            timer.paused = 1
            ctx.character({ mirror = { timer } })
            ctx.character({ mirror = false, player = {}, cooldowns = {} })
            table.sort(got)
            return table.concat(got, ",")
        end, toc), "returned [MIRROR_TIMER_PAUSE|BREATH|1,MIRROR_TIMER_START|BREATH|50|100|-1|0|Air,"
            .. "MIRROR_TIMER_STOP|BREATH,PLAYER_STARTED_MOVING,PLAYER_STOPPED_MOVING,SPELL_UPDATE_CHARGES,"
            .. "SPELL_UPDATE_CHARGES,UNIT_MODEL_CHANGED|player,UNIT_MODEL_CHANGED|player,UNIT_PORTRAIT_UPDATE|player,"
            .. "UNIT_PORTRAIT_UPDATE|player,UNIT_POWER_BAR_HIDE|player,UNIT_POWER_BAR_SHOW|player]")
    end)
end

test("progress events: Forever map and spell use payloads preserve identifiers", function()
    T.eq(ok(9, function(ctx)
        local got = watch("PLAYER_MAP_CHANGED", "SPELL_UPDATE_USES")
        local spell = { id = 100, useCount = 2 }
        local patch = { spellbook = { tabs = { { spells = { spell } } }, overrides = { [78] = 100 } } }
        ctx.character({ location = { mapID = 1411 } })
        ctx.character({ location = { mapID = 1429 } })
        ctx.character(patch)
        spell.useCount = 1
        ctx.character(patch)
        ctx.character(patch)
        patch.spellbook.overrides = nil
        spell.useCount = 0
        ctx.character(patch)
        return table.concat(got, ",")
    end, FOREVER), "returned [PLAYER_MAP_CHANGED|1411|1429,SPELL_UPDATE_USES|100|78,SPELL_UPDATE_USES|100|nil]")
end)

test("unit transitions: Era health and rank follow actual changes", function()
    T.eq(ok(9, function(ctx)
        local got = watch("UNIT_HEALTH_FREQUENT", "PLAYER_PVP_RANK_CHANGED")
        local patch = { player = { health = 50, pvpRank = 3 } }
        ctx.character(patch)
        ctx.character(patch)
        patch.player.dead = true
        ctx.character(patch)
        return table.concat(got, ",")
    end, ERA), "returned [PLAYER_PVP_RANK_CHANGED|player,UNIT_HEALTH_FREQUENT|player,UNIT_HEALTH_FREQUENT|player]")
end)

test("unit transitions: Forever charged points and PvP flags ignore unchanged requests", function()
    T.eq(ok(9, function(ctx)
        local got = watch("UNIT_POWER_POINT_CHARGE", "PLAYER_PVP_FLAG_CHANGED")
        local patch = { player = { chargedPowerPoints = { 2 } } }
        ctx.character(patch)
        ctx.character(patch)
        ctx.character({ player = {} })
        C_PvP.SetPVP(true)
        C_PvP.SetPVP(true)
        C_PvP.SetPVP(false)
        return table.concat(got, ",")
    end, FOREVER), "returned [UNIT_POWER_POINT_CHARGE|player,UNIT_POWER_POINT_CHARGE|player,PLAYER_PVP_FLAG_CHANGED|true,PLAYER_PVP_FLAG_CHANGED|false]")
end)

test("combat log census: deprecated text alias and floating chat frame identity", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            CombatTextSetActiveUnit("vehicle")
            local other = CreateFrame("Frame")
            return J(C_CombatText.GetActiveUnit(), IsCombatLog(other))
        end, toc), "returned [vehicle|false]")
    end
end)

test("combat log census: shared controls, aliases and synchronous events", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local c = C_CombatLog
            ctx.state({ combatLog = { entries = { { 1, "SWING_DAMAGE" } } } })
            local events = watch("COMBAT_LOG_MESSAGE_LIMIT_CHANGED", "COMBAT_LOG_ENTRIES_CLEARED")
            local initial = J(c.GetMessageLimit(), c.AreFilteredEventsEnabled(), c.IsCombatLogRestricted())
            c.SetMessageLimit(12)
            c.SetMessageLimit(12)
            CombatLogSetRetentionTime(25)
            c.SetFilteredEventsEnabled(true)
            CombatLogClearEntries()
            return J(initial, c.GetMessageLimit(), CombatLogGetRetentionTime(), c.GetEntryRetentionTime(),
                c.AreFilteredEventsEnabled(), #ctx.state().combatLog.entries, #events, events[1], events[2])
        end, toc), "returned [300|false|false|12|25|25|true|0|2|COMBAT_LOG_MESSAGE_LIMIT_CHANGED|12|COMBAT_LOG_ENTRIES_CLEARED]")
    end
end)

test("combat log census: Era seeks through source masks and destination GUIDs", function()
    T.eq(ok(9, function(ctx)
        local c = C_CombatLog
        ctx.state({ combatLog = { entries = {
            { 1, "SPELL_DAMAGE", false, "A", "Mage", 17 },
            { 2, "SPELL_HEAL", false, "B", "Priest", 2, 0, "C" },
            { 3, "SPELL_DAMAGE", false, "B", "Priest", 2 },
        } } })
        CombatLogResetFilter()
        CombatLogAddFilter("SPELL_DAMAGE,SWING_DAMAGE", 17, nil)
        c.AddEventFilter("SPELL_HEAL", nil, "C")
        local raw = J(CombatLogGetNumEntries(), c.GetEntryCount(true), c.SeekToNewestEntry(true), CombatLogShowCurrentEntry())
        local first = J(c.SeekToNewestEntry(), CombatLogGetCurrentEntry())
        local nextEntry = J(c.SeekToPreviousEntry(), c.ShouldShowCurrentEntry(), c.GetCurrentEntryInfo())
        return J(raw, first, nextEntry, c.SeekToPreviousEntry(), select("#", c.GetCurrentEntryInfo()))
    end, ERA), "returned [2|3|true|false|true|2|SPELL_HEAL|false|B|Priest|2|0|C|true|true|1|SPELL_DAMAGE|false|A|Mage|17|false|0]")
end)

test("combat log census: Era injected entries retain nil slots and expire by arrival", function()
    T.eq(ok(9, function(ctx)
        local c = C_CombatLog
        c.SetEntryRetentionTime(3)
        ctx.fire("COMBAT_LOG_EVENT_UNFILTERED", 401, "A", false, nil, "Caster", nil)
        ctx.advance(2)
        ctx.fire("COMBAT_LOG_EVENT_UNFILTERED", 402, "B")
        local both = J(c.GetEntryCount(true), c.SeekToNewestEntry(true), c.SeekToPreviousEntry(true),
            select("#", CombatLogGetCurrentEntry()), c.GetCurrentEntryInfo())
        ctx.advance(2)
        return J(both, c.GetEntryCount(true), c.ShouldShowCurrentEntry(), c.SeekToNewestEntry(true), c.GetCurrentEntryInfo())
    end, ERA), "returned [2|true|true|6|401|A|false|nil|Caster|nil|1|false|true|402|B]")
end)

test("combat log census: restricted history stays unavailable even with ignoreFilter", function()
    T.eq(ok(9, function(ctx)
        local c = C_CombatLog
        ctx.state({ combatLog = { restricted = true, entries = { { 1, "A" } } } })
        return J(c.IsCombatLogRestricted(), c.GetEntryCount(true), c.SeekToNewestEntry(true), c.ShouldShowCurrentEntry(),
            select("#", c.GetCurrentEntryInfo()))
    end, ERA), "returned [true|0|false|false|0]")
end)

test("combat log census: Forever settings are snapshots and refilter respects the display limit", function()
    T.eq(ok(9, function(ctx)
        local c = C_CombatLog
        ctx.state({ combatLog = { entries = { { 1, "A" }, { 2, "B" }, { 3, "A" } } } })
        local conf = { filters = { { eventList = { A = true, B = false } } } }
        c.ApplyFilterSettings(conf)
        conf.filters[1].eventList.A = false
        c.SetMessageLimit(1)
        c.RefilterEntries()
        local shown = ctx.state().combatLog.visible
        local snapshot = J(#shown, shown[1][1], #ctx.state().combatLog.entries)
        c.ClearEntries()
        return J(snapshot, #ctx.state().combatLog.visible, c.GetEntryCount == nil)
    end, FOREVER), "returned [1|3|3|0|true]")
end)

test("display queries: Era combat log hides auras and links player deaths", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ encounters = { recaps = { [42] = { link = "recap42" } } } })
        local settings = { fullText = true, hideBuffs = true }
        local function line(event, ...)
            return CombatLog_OnEvent({ settings = settings }, 3, event, false, nil, nil, 0, 0, UnitGUID("player"), "Owner", 0, 0, ...)
        end
        local hidden = select("#", line("SPELL_AURA_APPLIED", 15, "Shield", 1, "BUFF"))
        settings.hideBuffs = false
        local text = line("SPELL_AURA_APPLIED", 15, "Shield", 1, "BUFF")
        return J(hidden, text, line("UNIT_DIED", 42))
    end, ERA), "returned [0|Owner gains Shield.|recap42|0.7|0.7|0.7]")
end)

test("help gaps: Forever tooltip changes primary data with spell, unit and reset", function()
    T.finally(H.snapshot())
    H.stubClient({ client = assert(H.clientSurface("forever", ".")), widgets = true, gameData = true,
        level8 = true, level9 = true, uiSource = H.uiSourceDir("forever") })
    local u, t = TooltipUtil, GameTooltip
    H.stub(C_Spell, "GetSpellName", function(id) if id == 133 then return "Fireball" end end)
    t:SetOwner(UIParent, "ANCHOR_NONE")
    t:SetSpellByID(133)
    T.same({u.GetDisplayedSpell(t)}, {"Fireball", 133})
    t:SetUnit("player")
    T.same({u.GetDisplayedUnit(t)}, {UnitName("player"), "player", UnitGUID("player")})
    T.eq(select("#", u.GetDisplayedSpell(t)), 0)
    t:ClearLines()
    T.eq(t:GetPrimaryTooltipData(), nil)
end)

test("help gaps: Forever tooltip reads primary item, filters getter lines and respects suppression", function()
    T.finally(H.snapshot())
    H.stubClient({ client = assert(H.clientSurface("forever", ".")), widgets = true, gameData = true,
        level8 = true, level9 = true, uiSource = H.uiSourceDir("forever") })
    local u, t = TooltipUtil, GameTooltip
    t:SetOwner(UIParent, "ANCHOR_NONE")
    t:SetHyperlink("item:6948")
    local name, link, id = u.GetDisplayedItem(t)
    T.eq(name, "Hearthstone")
    T.eq(id, 6948)
    T.eq(link, t:GetPrimaryTooltipData().hyperlink)
    T.eq(select("#", u.GetDisplayedSpell(t)), 0)
    local a, b = {type=1}, {type=3}
    T.same(u.FindLinesFromData({3,1}, {lines={a,{type=2},b}}), {a,b})
    H.stub(C_TooltipInfo, "GetHyperlink", function(arg) assert(arg == link) return {lines={a,b}} end)
    T.same(u.FindLinesFromGetter({3}, "GetHyperlink", link), {b})
    SetCVar("alwaysCompareItems", "1")
    T.ok(u.ShouldDoItemComparison(t))
    t.suppressAutomaticCompareItem = true
    T.eq(u.ShouldDoItemComparison(t), false)
end)

for _, client in ipairs({"era", "forever"}) do
    local function moneyClient()
        T.finally(H.snapshot())
        local st = H.stubClient({ client = assert(H.clientSurface(client, ".")), widgets = true, gameData = true,
            level8 = true, level9 = true, uiSource = H.uiSourceDir(client) })
        st.onUIFailure = function(path) error("client callback failed: "..path) end
    end

    test("money controls: " .. client .. " amounts count changed fields and keep hidden denominations", function()
        moneyClient()
        local m = CreateFrame("Frame", "CTMoney", UIParent, "MoneyInputFrameTemplate")
        T.eq(MoneyInputFrame_GetCopper(m), 0)
        MoneyInputFrame_SetCopper(m, 12345)
        T.eq(J(m.gold:GetText(), m.silver:GetText(), m.copper:GetText(), m.expectChanges), "1|23|45|3")
        MoneyInputFrame_SetCopper(m, 12345)
        T.eq(m.expectChanges, 0)
        MoneyInputFrame_SetCopper(m, 12346)
        T.eq(m.expectChanges, 1)
        MoneyInputFrame_SetGoldOnly(m, true)
        MoneyInputFrame_SetCopper(m, 30000)
        T.ok(not m.copper:IsShown() and not m.silver:IsShown())
        T.eq(MoneyInputFrame_GetCopper(m), 32346)
        MoneyInputFrame_SetGoldOnly(m, false)
        T.eq(m.goldOnly, nil)
        MoneyInputFrame_ResetMoney(m)
        T.eq(MoneyInputFrame_GetCopper(m), 0)
        T.eq(m.gold:GetText(), "")
        local alt = CreateFrame("EditBox", nil, m)
        alt:SetText("7")
        m.gold = alt
        T.eq(MoneyInputFrame_GetCopper(m), client == "era" and 0 or 70000)
    end)

    test("money controls: " .. client .. " focus links can be replaced and cleared", function()
        moneyClient()
        local m = CreateFrame("Frame", "CTMoney", UIParent, "MoneyInputFrameTemplate")
        local a, b = CreateFrame("EditBox"), CreateFrame("EditBox")
        MoneyInputFrame_SetPreviousFocus(m, a)
        MoneyInputFrame_SetNextFocus(m, b)
        T.ok(m.previousFocus == a and m.nextFocus == b)
        if client == "forever" then
            local shift = true
            H.stub(_G, "IsShiftKeyDown", function() return shift end)
            MoneyFrameEditBoxGold_OnTabPressed(m.gold)
            T.ok(a:HasFocus())
            MoneyFrameEditBoxGold_OnEnterPressed(m.gold)
            T.ok(m.silver:HasFocus())
            MoneyFrameEditBoxSilver_OnTabPressed(m.silver)
            T.ok(m.gold:HasFocus())
            shift = false
            MoneyFrameEditBoxSilver_OnTabPressed(m.silver)
            T.ok(m.copper:HasFocus())
            MoneyInputFrame_SetNextFocus(m, nil)
            MoneyFrameEditBoxCopper_OnTabPressed(m.copper)
            T.ok(not m.copper:HasFocus())
            MoneyInputFrame_SetNextFocus(m, b)
            MoneyFrameEditBoxCopper_OnEnterPressed(m.copper)
            T.ok(b:HasFocus())
            MoneyInputFrame_SetCopperShown(m, false)
            MoneyFrameEditBoxSilver_OnEnterPressed(m.silver)
            T.ok(m.gold:HasFocus())
            T.eq(m:GetWidth(), 126)
        end
        MoneyInputFrame_SetNextFocus(m, a)
        MoneyInputFrame_SetPreviousFocus(m, nil)
        T.ok(m.previousFocus == nil and m.nextFocus == a)
        MoneyInputFrame_SetEnabled(m, false)
        T.ok(not m.gold:IsEnabled() and not m.silver:IsEnabled() and not m.copper:IsEnabled())
        MoneyInputFrame_ClearFocus(m)
        T.ok(not m.gold:HasFocus())
    end)

    test("money controls: " .. client .. " refresh skips nil, accepts zero and reports missing type", function()
        moneyClient()
        local m = CreateFrame("Frame", "CTMoneyDisplay", UIParent, "MoneyFrameTemplate")
        local amount, called = 10007, 0
        m.info = {UpdateFunc=function(f) assert(f == m); called = called + 1; return amount end}
        MoneyFrame_UpdateMoney(m)
        T.eq(m.staticMoney, 10007)
        amount = nil
        MoneyFrame_UpdateMoney(m)
        T.eq(m.staticMoney, 10007)
        amount = 0
        MoneyFrame_UpdateMoney(m)
        T.eq(m.staticMoney, 0)
        T.eq(called, 3)
        m.info = nil
        BasicMessageDialog:Hide()
        MoneyFrame_UpdateMoney(m)
        T.ok(BasicMessageDialog:IsShown())
        T.eq(BasicMessageDialog.Text:GetText(), "Error moneyType not set")
    end)
end

for _, client in ipairs({ERA, FOREVER}) do
    local era = client == ERA
    local title = "party invite gaps: "..(era and "era " or "forever ")
    test(title.."raid conversion defers invite until the popup is accepted", function()
        T.eq(ok(9, function(ctx)
            ctx.character({group={player={leader=true},members={{name="A"},{name="B"},{name="C"},{name="D"}}}})
            local sent
            if InviteToGroup then
                C_PartyInfo.InviteUnit = function(name) sent = name end
                InviteToGroup("Pat")
            else
                C_PartyInfo.ConfirmInviteUnit = function(name) sent = name end
                OnInviteToPartyConfirmation("Pat", true, false)
            end
            local before = sent
            StaticPopup_FindVisible("CONVERT_TO_RAID"):GetButton1():Click()
            local converted = IsInRaid()
            StaticPopup_Show("LFG_LIST_AUTO_ACCEPT_CONVERT_TO_RAID"):GetButton1():Click()
            return J(before, sent, converted, IsInRaid())
        end, client), era and "returned [nil|Pat|true|true]" or "returned [nil|Pat|false|true]")
    end)
    test(title.."cancel retains the group, accepting on another map leaves without teleport", function()
        T.eq(ok(9, function(ctx)
            ctx.character({group={lfg=true,members={{name="A"}}}, instance={instanceID=101,lfgDungeonID=19},
                lfg={dungeons={[19]={name="Training",mapID=100,subtypeID=8}},queue={id=19,category=LE_LFG_CATEGORY_BATTLEFIELD}}})
            ConfirmOrLeaveParty()
            local popup = StaticPopup_FindVisible("CONFIRM_LEAVE_INSTANCE_PARTY")
            local text = popup:GetText() == CONFIRM_LEAVE_INSTANCE_PARTY
            popup:GetButton2():Click()
            local retained = IsInGroup()
            ConfirmOrLeaveParty()
            StaticPopup_FindVisible("CONFIRM_LEAVE_INSTANCE_PARTY"):GetButton1():Click()
            return J(text, retained, IsInGroup())
        end, client), "returned [true|true|false]")
    end)
    test(title.."LFG preferences distinguish active, completed and unrelated instances", function()
        T.eq(ok(9, function(ctx)
            local spec = {dungeons={[11]={name="Vault", mapID=40, subtypeID=7}, [22]={name="Elsewhere"}},
                queue={category=LE_LFG_CATEGORY_BATTLEFIELD, id=11, mode="lfgparty"}, completion={id=22}}
            ctx.character({lfg=spec, instance={instanceID=40, lfgDungeonID=11}})
            local solo = J(GetPartyLFGID(), LFD_IsEmpowered(), IsInLFDBattlefield())
            ctx.character({group={lfg=true, members={{name="Lee"}}}})
            local live = J(GetPartyLFGID(), IsLFGComplete(), IsLFGModeActive(LE_LFG_CATEGORY_BATTLEFIELD),
                IsInLFDBattlefield(), WillAcceptInviteRemoveQueues())
            local seen, teleported
            StaticPopup_Show = function(key, text) seen = key == "CONFIRM_LEAVE_INSTANCE_PARTY" and text == CONFIRM_LEAVE_INSTANCE_PARTY end
            LFGTeleport = function(out) teleported = out end
            ConfirmOrLeaveParty()
            spec.completion = {id=11}
            ctx.character({lfg=spec})
            local done = IsLFGComplete()
            ConfirmOrLeaveLFGParty()
            return J(solo, live, seen, done, teleported, IsInGroup())
        end, client), era and "returned [nil|true|false|11|false|true|false|false|true|true|nil|false]"
            or "returned [nil|true|false|11|false|true|true|false|true|true|true|true]")
    end)
    test(title.."world PvP confirmation and completed dungeon leave honor the instance category", function()
        T.eq(ok(9, function(ctx)
            local calls = 0
            StaticPopup_Show = function(key, text)
                if key == "CONFIRM_LEAVE_INSTANCE_PARTY" and text == CONFIRM_LEAVE_BATTLEFIELD then calls = calls + 1 end
            end
            ctx.character({group={members={{name="A"}}}})
            ConfirmOrLeaveLFGParty()
            local home = IsInGroup()
            local spec = {dungeons={[12]={name="Field"}},queue={id=12,category=LE_LFG_CATEGORY_WORLDPVP}}
            ctx.character({lfg=spec,group={lfg=true,members={{name="B"}}},instance={lfgDungeonID=12}})
            ConfirmOrLeaveLFGParty()
            spec.completion = {id=12}
            ctx.character({lfg=spec})
            ConfirmOrLeaveLFGParty()
            return J(home, calls, IsInGroup(), WillAcceptInviteRemoveQueues())
        end, client), "returned [true|1|false|true]")
    end)
    test(title.."queued and confirmed PvP use the client-specific group flag", function()
        T.eq(ok(9, function()
            GetMaxBattlefieldID = function() return 1 end
            local status, solo, asGroup = "queued", true, false
            GetBattlefieldStatus = function() return status,nil,nil,nil,nil,nil,nil,nil,nil,nil,nil,solo,asGroup end
            local first = WillAcceptInviteRemoveQueues()
            status, solo, asGroup = "confirmed", false, true
            local second = WillAcceptInviteRemoveQueues()
            status = "active"
            return J(first, second, WillAcceptInviteRemoveQueues())
        end, client), "returned [false|true|false]")
    end)
    test(title.."full parties ask for raid conversion and friend invites use the selected name", function()
        T.eq(ok(9, function(ctx)
            local log = {}
            C_PartyInfo.InviteUnit = function(name) log[#log+1] = name end
            C_PartyInfo.ConfirmInviteUnit = C_PartyInfo.InviteUnit
            StaticPopup_Show = function(key, _, _, name) log[#log+1] = key..name end
            FriendsFrame.selectedFriend = 3
            C_FriendList.GetFriendInfoByIndex = function(i) return {name="Friend"..i} end
            if C_FriendList.IsLegacyFriendSystemEnabled then C_FriendList.IsLegacyFriendSystemEnabled = function() return true end end
            FriendsFrame_GroupInvite()
            ctx.character({group={player={leader=true},members={{name="A"},{name="B"},{name="C"},{name="D"}}}})
            if InviteToGroup then
                InviteToGroup("Pat")
                ctx.character({group={members={{name="A", leader=true}}}})
                log[#log+1] = tostring(CanGroupInvite())
            else
                OnInviteToPartyConfirmation("Pat", true, false)
                OnInviteToPartyConfirmation("Jo", false, false)
            end
            return J(unpack(log))
        end, client), era and "returned [Friend3|CONVERT_TO_RAIDPat|false]" or "returned [Friend3|CONVERT_TO_RAIDPat|Jo]")
    end)
end

for _, client in ipairs({ERA, FOREVER}) do
    local title = "social queue gaps: "..(client == ERA and "era " or "forever ")
    test(title.."formatted dungeon lists skip missing entries and keep random, holiday and timewalking labels", function()
        T.eq(ok(9, function(ctx)
            ctx.character({lfg={dungeons={
                [1]={name="Crypt",subtypeID=LFG_SUBTYPEID_DUNGEON},
                [2]={name="Random",typeID=TYPEID_RANDOM_DUNGEON,subtypeID=LFG_SUBTYPEID_HEROIC},
                [3]={name="Festival",isHoliday=true,subtypeID=LFG_SUBTYPEID_DUNGEON},
                [4]={name="Past",isRandomTimewalker=true,subtypeID=LFG_SUBTYPEID_RAID},
                [5]={name="Temple",subtypeID=LFG_SUBTYPEID_FLEXRAID},
            }}})
            local name = SocialQueueUtil_GetQueueName
            local list = name({queueType="lfg", lfgIDs={1,6,2,3,4,5}}, "- %s")
            return J(list == "- "..SOCIAL_QUEUE_FORMAT_DUNGEON:format("Crypt").."\n- Random\n- Festival\n- Past\n- "
                ..SOCIAL_QUEUE_FORMAT_RAID:format("Temple"), name({queueType="unknown"}) == UNKNOWNOBJECT)
        end, client), "returned [true|true]")
    end)
    test(title.."PvP and premade labels use the selected queue, with no fallback for a delisted result", function()
        T.eq(ok(9, function()
            C_PvP.GetAvailableBrawlInfo = function() return {active=true,name="Brawl"} end
            C_LFGList.GetSearchResultInfo = function(id) if id == 4 then return {name="Event"} end end
            C_LFGList.GetActivityFullName = function(id) return "Run "..id end
            local name = SocialQueueUtil_GetQueueName
            return J(name({queueType="pvp",battlefieldType="ARENA",teamSize=3}) == SOCIAL_QUEUE_FORMAT_ARENA:format(3),
                name({queueType="pvp",mapName="Field",isBrawl=true}),
                name({queueType="lfglist",lfgListID=4}), name({queueType="lfglist",activityID=10}),
                name({queueType="lfglist",lfgListID=5,activityID=10}) == UNKNOWNOBJECT)
        end, client), "returned [true|Brawl|Event|Run 10|true]")
    end)
    test(title.."Battle.net takes priority in quick join and the leader is checked separately", function()
        T.eq(ok(9, function(ctx)
            ctx.character({social={bnet={{accountName="Friend",bnetAccountID=41,games={{gameAccountID=9,playerGuid="Player-1"}}}},
                groups={{groupGUID="A",leaderGUID="Player-2",members={{guid="Player-2"},{guid="Player-1"}}}}}})
            -- Era ships the shared UI helpers without C_SocialQueue.
            if not C_SocialQueue then
                C_SocialQueue = {
                    GetGroupMembers=function(id) if id=="A" then return {{guid="Player-2"},{guid="Player-1"}} end end,
                    GetGroupInfo=function() return nil,nil,nil,nil,nil,nil,nil,"Player-2" end,
                }
            end
            local name,color,relation,link = SocialQueueUtil_GetRelationshipInfo("Player-1")
            local members = SocialQueueUtil_SortGroupMembers(C_SocialQueue.GetGroupMembers("A"))
            local header = SocialQueueUtil_GetHeaderName("A")
            return J(name,color==FRIENDS_BNET_NAME_COLOR_CODE,relation,link=="|HBNplayer:Friend:41:0:0:0|hFriend|h",members[1].guid,
                header == color..QUICK_JOIN_TOAST_EXTRA_PLAYERS:format("Friend",1)..FONT_COLOR_CODE_CLOSE,
                SocialQueueUtil_HasRelationshipWithLeader("A"), SocialQueueUtil_GetHeaderName("missing"))
        end, client), "returned [Friend|true|bnfriend|true|Player-1|true|false|]")
    end)
    test(title.."realm links and friend, guild and club priority", function()
        T.eq(ok(9, function()
            local friend, guild = true, true
            C_FriendList.IsFriend = function() return friend end
            if C_FriendList.IsLegacyFriendSystemEnabled then C_FriendList.IsLegacyFriendSystemEnabled = function() return true end end
            IsGuildMember = function() return guild end
            C_Club.GetClubInfo = function(id) if id == 4 then return {name="Team"} end end
            GetPlayerInfoByGUID = function(guid) if guid=="G" then return nil,nil,nil,nil,nil,"Name","Realm" end end
            local get = SocialQueueUtil_GetRelationshipInfo
            local name, _, relation, link = get("G",nil,4)
            friend = false
            local second = select(3,get("G",nil,4))
            guild = false
            local third = select(3,get("G",nil,4))
            local unknown, _, missing, emptyLink = get("missing",nil,5)
            return J(name==FULL_PLAYER_NAME:format("Name","Realm"),link~=nil,relation,second,third,
                unknown==UNKNOWNOBJECT,missing,emptyLink)
        end, client), "returned [true|true|wowfriend|guild|club|true|nil|nil]")
    end)
end
test("social queue gaps: era invite restriction ranks accounts until a compatible one is found", function()
    T.eq(ok(9, function(ctx)
        local function game(realm, faction, project)
            return {realmID=realm,clientProgram=BNET_CLIENT_WOW, factionName=faction or "Alliance",wowProjectID=project or WOW_PROJECT_ID}
        end
        ctx.character({player={realmID=7,faction="Alliance"},social={bnet={
            {games={game(8),game(7,"Horde")}}, {games={game(0),game(7,nil,WOW_PROJECT_MISTS_CLASSIC)}},
            {games={game(0),game(7),game(8)}}, {games={{clientProgram="Other"}}},
        }}})
        local get, text = FriendsFrame_GetInviteRestriction, FriendsFrame_GetInviteRestrictionText
        return J(get(1),get(2),get(3),get(4),get(5),text(4)==ERR_TRAVEL_PASS_DIFFERENT_REALM,
            text(12)==ERR_TRAVEL_PASS_WRONG_PROJECT,text(13))
    end, ERA), "returned [4|12|13|1|0|true|true|]")
end)
test("social queue gaps: era invites, requests and full party suggestions", function()
    T.eq(ok(9, function()
        local sent = {}
        GetDisplayedInviteType = function(guid) return guid end
        C_PartyInfo.IsPartyFull = function() return true end
        C_BattleNet.InviteFriend = function(id) sent[#sent+1] = "invite"..id end
        BNRequestInviteFriend = function(id) sent[#sent+1] = "request"..id end
        ChatFrameUtil.DisplaySystemMessageInPrimary = function(text) sent[#sent+1] = text==ERR_GROUP_FULL end
        FriendsFrame_InviteOrRequestToJoin("INVITE",1)
        FriendsFrame_InviteOrRequestToJoin("REQUEST_INVITE",2)
        FriendsFrame_InviteOrRequestToJoin("SUGGEST_INVITE",3)
        return J(unpack(sent))
    end, ERA), "returned [invite1|request2|true]")
end)
test("social queue gaps: forever prefers same-faction GUID and labels cross-faction invites", function()
    T.eq(ok(9, function(ctx)
        local a,b = {playerGuid="A", factionName="Alliance"}, {playerGuid="B",factionName="Horde"}
        ctx.character({player={faction="Alliance"},social={bnet={{games={b,a,b}},{games={b}}}}})
        local get = FriendsFrame_GetDisplayedInviteTypeAndGuid
        return J(J(get(1)), J(get(2)), FriendsFrame_GetInviteRestrictionText(11)==ERR_TRAVEL_PASS_DIFFERENT_REGION)
    end, FOREVER), "returned [INVITE|A|Alliance|INVITE_CROSS_FACTION|B|Horde|true]")
end)

for _, client in ipairs({ERA, FOREVER}) do
    local title = "report and stream gaps: "..(client == ERA and "era " or "forever ")
    test(title.."typed reports reject mismatches and mail indices are zero based", function()
        T.eq(ok(9, function()
            local kind = Enum.ReportType
            local reports = {
                Mail = "mailIndex", CraftingOrder = "craftingOrderID",
                GroupFinderPosting = "groupFinderSearchResultID", GroupFinderApplicant = "groupFinderApplicantID",
            }
            for name, field in pairs(reports) do
                local create = ReportInfo["Create"..name.."ReportInfo"]
                assert(select("#", create(ReportInfo, kind.Chat, 1)) == 1 and create(ReportInfo, kind.Chat, 1) == nil, name)
                local report = create(ReportInfo, kind[name], 1)
                assert(report.reportType == kind[name] and report[field] == (name=="Mail" and 0 or 1), field)
            end
            local mail = ReportInfo:CreateMailReportInfo(kind.Mail, 7)
            local other = ReportInfo:CreateMailReportInfo(kind.Mail, 1)
            return J(mail.mailIndex, other.mailIndex, mail ~= other)
        end, client), "returned [6|0|true]")
    end)
    test(title.."unrestricted targets, category setters and the exact fields cleared", function()
        T.eq(ok(9, function()
            local kind = Enum.ReportType
            local club = ReportInfo:CreateClubFinderReportInfo(kind.ClubFinderPosting, "C")
            local pet = ReportInfo:CreatePetReportInfo(kind.BattlePet, "P")
            local neighborhood = ReportInfo:CreateNeighborhoodReportInfo(kind.NeighborhoodRoster, "N")
            local r = ReportInfo:CreateDecorReportInfo(kind.HousingDecor, 8, "D")
            local before = J(club.clubFinderGUID, pet.petGUID, neighborhood.neighborhoodGUID, r.plotIndex, r.neighborhoodGUID)
            r:SetReportedChatInline()
            r:SetCraftingOrderID(44)
            r:SetReportTarget("T")
            r:SetComment("description")
            r:SetReportMajorCategory(5)
            r:SetMinorCategoryFlags(3)
            local fields = J(r.reportTarget, r.comment, r.majorCategory, r.minorCategoryFlags)
            r:SetBasicReportInfo(kind.Chat, 1, 2)
            local basic = J(r.reportType == kind.HousingDecor, r.majorCategory, r.minorCategoryFlags)
            if r.SetBlueprintShareCode then r:SetBlueprintShareCode("code"); assert(r.blueprintShareCode == "code") end
            r:Clear()
            for k,v in pairs(r) do
                if type(v) ~= "function" then assert(k == "reportedChatInline" or k == "craftingOrderID", k) end
            end
            return J(before, fields, basic, r.reportedChatInline, r.craftingOrderID)
        end, client), "returned [C|P|N|8|D|T|description|5|3|true|1|2|true|44]")
    end)
    test(title.."stream filters require both IDs and update both notification choices", function()
        T.eq(ok(9, function()
            local row = CreateFrame("Button",nil,UIParent,"CommunitiesNotificationSettingsStreamEntryTemplate")
            local filters = Enum.ClubStreamNotificationFilter
            local function apply(value)
                row:SetFilter(value)
                return J(row:GetFilter(), not not row.ShowNotificationsButton:GetChecked(), not not row.HideNotificationsButton:GetChecked())
            end
            row:SetStream(nil, 11)
            row:SetFilter(filters.All)
            local unset = row:GetFilter()
            row:SetStream(1, 12)
            local id = row:GetStreamId()
            local all, none, mention = apply(filters.All), apply(filters.None), apply(filters.Mention)
            row:SetStream(2, nil)
            row:SetFilter(filters.None)
            return J(unset,id,all,none,mention,row.clubId,row:GetStreamId(),row:GetFilter())
        end, client), "returned [nil|12|2|true|false|0|false|true|1|false|false|2|nil|1]")
    end)
end

for _, client in ipairs({ERA, FOREVER}) do
    local title = "role frame gaps: "..(client == ERA and "era " or "forever ")
    test(title.."role and background grids use different dimensions and reject invalid cells", function()
        T.eq(ok(9, function()
            local function matches(fn, role, x,y, size, height)
                local l,r,t,b = fn(role)
                return l==x*size/256 and r==(x+1)*size/256 and t==y*size/height and b==(y+1)*size/height
            end
            local icon, bg = GetTexCoordsForRole, GetBackgroundTexCoordsForRole
            local _, bad = pcall(icon, "NONE")
            local _, guide = pcall(bg, "GUIDE")
            return J(matches(icon,"GUIDE",0,0,67,256), matches(icon,"TANK",0,1,67,256),
                matches(icon,"HEALER",1,0,67,256), matches(icon,"DAMAGER",1,1,67,256),
                matches(bg,"TANK",1,0,75,128), matches(bg,"HEALER",0,0,75,128), matches(bg,"DAMAGER",2,0,75,128),
                tostring(bad):find("Unknown role: NONE",1,true)~=nil,
                tostring(guide):find("Role does not have background: GUIDE",1,true)~=nil)
        end, client), "returned [true|true|true|true|true|true|true|true|true]")
    end)
    test(title.."waiting becomes AFK, delay precedes fade and completion runs once", function()
        T.eq(ok(9, function()
            local f = CreateFrame("Frame")
            f.Texture, f.useRaidIcons = f:CreateTexture(), true
            local function icon(expected, raid)
                if ReadyCheckListenerFrameMixin then return f.Texture:GetAtlas()==raid end
                return f.Texture:GetTexture()==expected
            end
            local log = {}
            local function done(arg) log[#log+1] = arg end
            ReadyCheck_Start(f)
            local waiting = J(f.state, icon(READY_CHECK_WAITING_TEXTURE, READY_CHECK_WAITING_TEXTURE_RAID))
            ReadyCheck_Finish(f, .5, nil, done, "late")
            local afk = f.state
            ReadyCheck_OnUpdate(f,.5)
            ReadyCheck_OnUpdate(f,.75)
            local alpha = math.floor(255*f:GetAlpha()+.5)
            ReadyCheck_OnUpdate(f,.75)
            ReadyCheck_OnUpdate(f,1)
            local finished = J(f.state, f:IsShown(), f:GetScript("OnUpdate"))
            ReadyCheck_Confirm(f, 1)
            local ready = J(f.state, icon(READY_CHECK_READY_TEXTURE, READY_CHECK_READY_TEXTURE_RAID))
            ReadyCheck_Confirm(f, true)
            local declined = f.state
            ReadyCheck_Finish(f, 0, nil, done, "now")
            return J(waiting,afk,alpha,finished,ready,declined,table.concat(log,","))
        end, client), "returned [waiting|true|afk|128|nil|false|nil|ready|true|notready|late,now]")
    end)
    test(title.."compact waiting icon declines until the ready check decay ends", function()
        T.eq(ok(9, function()
            local f = CreateFrame("Frame")
            f.unit, f.optionTable = "party1", {}
            local icon = CreateFrame("Frame", nil, f)
            icon.Icon, f.readyCheckIcon = icon:CreateTexture(), icon
            Mixin(icon, CompactUnitFrameReadyCheckMixin)
            GetReadyCheckStatus = function() return "waiting" end
            CompactUnitFrame_UpdateReadyCheck(f)
            local waiting = J(f.readyCheckStatus,icon.Icon:GetAtlas()==READY_CHECK_WAITING_TEXTURE_RAID)
            CompactUnitFrame_FinishReadyCheck(f)
            GetReadyCheckStatus = function() return nil end
            CompactUnitFrame_UpdateReadyCheck(f)
            local finish = J(f.readyCheckDecay, icon.Icon:GetAtlas()==READY_CHECK_NOT_READY_TEXTURE_RAID)
            CompactUnitFrame_CheckReadyCheckDecay(f,11)
            CompactUnitFrame_CheckReadyCheckDecay(f,.1)
            return J(waiting,finish,f.readyCheckDecay,icon:IsShown())
        end, client), "returned [waiting|true|11|true|nil|false]")
    end)
    test(title.."player names only resolve within the group and respect explicit realms", function()
        T.eq(ok(9, function(ctx)
            ctx.character({player={name="Lee",realm="Test Realm"}})
            local solo = UnitIsUnit("player","Lee")
            ctx.character({group={members={{name="Lee",realm="Away"}}}})
            return J(solo,UnitIsUnit("player","Lee"),UnitIsUnit("lee-TestRealm","player"),
                UnitIsUnit("player","Lee-Away"),UnitIsUnit("player","Pat"),UnitIsUnit("player","party1"))
        end, client), "returned [false|true|true|false|false|false]")
    end)
    test(title.."the initiating player receives no prompt and a preempted check produces no warning", function()
        T.eq(ok(9, function(ctx)
            local warnings = 0
            DEFAULT_CHAT_FRAME.AddMessage = function(_, text) if text == READY_CHECK_YOU_WERE_AFK then warnings = warnings+1 end end
            ctx.character({player={name="Lee"},group={player={leader=true},members={{name="Pat"}}}})
            DoReadyCheck()
            local own = J(ReadyCheckFrame.initiator,ReadyCheckListenerFrame:IsVisible())
            ctx.fire("READY_CHECK", "party1", 10)
            ctx.fire("READY_CHECK_FINISHED", true)
            return J(own,ReadyCheckFrame:IsShown(),warnings)
        end, client), "returned [Lee|false|false|0]")
    end)
    test(title.."registered incoming check shows difficulty, a click confirms and timeout alone warns", function()
        T.eq(ok(9, function(ctx)
            local warned = 0
            DEFAULT_CHAT_FRAME.AddMessage = function(_, text) if text == READY_CHECK_YOU_WERE_AFK then warned = warned+1 end end
            GetDifficultyInfo = function() return "Heroic",nil,nil,nil,nil,nil,3 end
            local spec = {members={{name="Lead",leader=true}},readyInitiator="Lead",readyDuration=2}
            ctx.character({instance={difficultyID=2},group=spec})
            local shown = J(ReadyCheckFrame:IsShown(), ReadyCheckListenerFrame:IsVisible(),
                ReadyCheckFrameText:GetText():find("Heroic",1,true)~=nil, ReadyCheckFrame.initiator)
            ReadyCheckFrameYesButton:Click()
            local accepted = J(GetReadyCheckStatus("player"),ReadyCheckFrame:IsShown(),ReadyCheckFrame.initiator,warned)
            ctx.character({group=spec})
            ctx.advance(3)
            local timeout = J(warned,ReadyCheckFrame:IsShown(),ReadyCheckFrame.initiator)
            ShowReadyCheck("player")
            return J(shown,accepted,timeout,ReadyCheckFrame:IsShown(),ReadyCheckListenerFrame:IsShown())
        end, client), "returned [true|true|true|Lead|ready|false|nil|0|1|false|nil|true|false]")
    end)
end

test("role frame gaps: forever gamepad transitions install ready bindings once and release focus", function()
    T.eq(ok(9, function(ctx)
        local e, prompt = Enum.InputDeviceInterfaceType, ReadyCheckListenerFrame
        ctx.fire("INPUT_DEVICE_INTERFACE_TRANSITION", e.Gamepad, e.Mkb)
        local binding = prompt.binding
        prompt:FocusGamepad()
        local focus = J(prompt:IsMouseEnabled(), GamepadMode.IsBindingGroupActive(binding),
            prompt.yesIcon.gamepadShown,prompt.noIcon.gamepadShown)
        prompt:UnfocusGamepad()
        ctx.fire("INPUT_DEVICE_INTERFACE_TRANSITION", e.Mkb, e.Gamepad)
        local release = J(prompt:IsMouseEnabled(),GamepadMode.IsBindingGroupActive(binding),prompt.yesIcon.gamepadShown)
        ctx.fire("INPUT_DEVICE_INTERFACE_TRANSITION", e.Gamepad, e.Mkb)
        return J(focus,release,binding==prompt.binding)
    end, FOREVER), "returned [true|true|true|true|false|false|false|true]")
end)

for _, client in ipairs({ERA, FOREVER}) do
    local title = "loot frame gaps: "..(client == ERA and "era " or "forever ")
    test(title.."legacy candidate class tuple supports colors and dynamically added recipients", function()
        T.eq(ok(9, function(ctx)
            local m,l = MasterLooterFrame,LootFrame
            ctx.character({loot={{id=2589,candidates={
                {name="One",class="MAGE",className="Mage"}, {name="Two",class="MAGE",className="Mage"},
            }}}})
            l:Show()
            l.selectedSlot,l.selectedQuality,l.selectedLootFrame,l.selectedItemName = 1,2,l,"Token"
            MasterLooterFrame_Show(l)
            local r,g,b = m.player11.Name:GetTextColor()
            local color = W.widgetColor(RAID_CLASS_COLORS.MAGE:GetRGB())
            m.player11:Click()
            return J(r==color[1],g==color[2],b==color[3],m.candidateId,LootSlotHasItem(1))
        end, client), "returned [true|true|true|2|false]")
    end)
    test(title.."item placement and class sorting keep original IDs across a shrinking roster", function()
        T.eq(ok(9, function(ctx)
            local m,l = MasterLooterFrame,LootFrame
            local owner = CreateFrame("Button",nil,l)
            local roster = {
                [2]={name="A",class="Warrior",className="WARRIOR"},
                [4]={name="Z",class="Mage",className="MAGE"},
                [7]={name="B",class="Mage",className="MAGE"},
            }
            ctx.character({loot={{id=2589,candidates=roster}}})
            l.selectedSlot,l.selectedQuality,l.selectedLootFrame = 1,3,owner
            l.selectedTexture,l.selectedItemName = 123,"Token"
            l:Show()
            MasterLooterFrame_Show(owner)
            local point, relative, other = m:GetPoint()
            local item = J(m.Item.ItemName:GetText(),m.Item.Icon:GetTexture(),point,relative==owner,other)
            local rows = J(m:GetWidth(),m:GetHeight(),m.player1.id,m.player2.id,m.player11.id,m.player1.Name:GetText())
            local old = m.player1
            ctx.character({loot={{id=2589,candidates={roster[2]}}}})
            MasterLooterFrame_UpdatePlayers()
            local nextRow = J(m:GetHeight(),old==m.player1,m.player1.id,m.player1.Name:GetText(),m.player2:IsShown(),m.player11:IsShown())
            MasterLooterFrame_OnHide(m)
            return J(item,rows,nextRow,m.player1:IsShown())
        end, client), "returned [Token|123|TOPLEFT|true|"..(client==ERA and "BOTTOMLEFT" or "TOPLEFT")
            .."|216|109|7|4|2|B|86|true|1|A|false|false|false]")
    end)
    test(title.."epic confirmation defers transfer, cancel preserves loot, lower quality assigns directly", function()
        T.eq(ok(9, function(ctx)
            local m,l = MasterLooterFrame,LootFrame
            local roster = {{name="Pat",class="Mage",className="MAGE"}}
            ctx.character({loot={{id=2589,candidates=roster},{id=2592,candidates=roster}}})
            l:Show()
            l.selectedSlot,l.selectedQuality,l.selectedLootFrame,l.selectedItemName = 1,4,l,"Token"
            MasterLooterFrame_Show(l)
            m.player1:Click()
            local d = StaticPopup_FindVisible("CONFIRM_LOOT_DISTRIBUTION")
            local before = J(d.data, m.slot, m.candidateId, LootSlotHasItem(1))
            d:GetButton2():Click()
            local cancel = LootSlotHasItem(1)
            m.player1:Click()
            StaticPopup_FindVisible("CONFIRM_LOOT_DISTRIBUTION"):GetButton1():Click()
            local after = J(LootSlotHasItem(1),m:IsShown())
            l.selectedSlot,l.selectedQuality = 2,3
            MasterLooterFrame_Show(l)
            m.player1:Click()
            return J(before,cancel,after,LootSlotHasItem(2),m:IsShown())
        end, client), "returned [LootWindow|1|1|true|true|false|false|false|false]")
    end)
    test(title.."new columns start on fixed ten-button boundaries and surplus rows are hidden", function()
        T.eq(ok(9, function(ctx)
            local candidates = {}
            for i=1,21 do candidates[i] = {name=string.format("N%02d", i),class="Mage",className="MAGE"} end
            ctx.character({loot={{id=2589,candidates=candidates}}})
            local m = MasterLooterFrame
            LootFrame.selectedSlot = 1
            MasterLooterFrame_UpdatePlayers()
            local rows = J(m:GetWidth(),m:GetHeight(),m.player7.id,m.player11.id,m.player21.id,m.player27.id)
            LootFrame.selectedSlot = 2
            MasterLooterFrame_UpdatePlayers()
            return J(rows,m:GetHeight(),m.player27:IsShown(),m.player1:IsShown())
        end, client), "returned [318|224|7|8|15|21|63|false|false]")
    end)
end
test("loot frame gaps: era loot click captures selection and hide cancels automatic loot and dialogs", function()
    T.eq(ok(9, function(ctx)
        ctx.character({loot={{money=17},{id=2589}}})
        local l,b,m = LootFrame,LootButton1,MasterLooterFrame
        l:Show()
        b.slot,b.quality = 1,2
        LootButton1Text:SetText("Coins")
        LootButton1IconTexture:SetTexture(42)
        m:Show()
        b:Click()
        local click = J(l.selectedLootButton,l.selectedSlot,l.selectedQuality,l.selectedItemName,l.selectedTexture,m:IsShown(),GetLootSlotType(1))
        l.AutoLootTable, l.timeSinceUpdate = {}, 1
        l:SetScript("OnUpdate", function() end)
        StaticPopup_Show("CONFIRM_LOOT_DISTRIBUTION","Token","Pat","LootWindow")
        m:Show()
        l:Hide()
        local cleared = J(GetNumLootItems(),l.AutoLootTable,l.timeSinceUpdate,l:GetScript("OnUpdate"),m:IsShown(),
            StaticPopup_FindVisible("CONFIRM_LOOT_DISTRIBUTION")==nil)
        l:Show()
        local manual = function() end
        l:SetScript("OnUpdate",manual)
        l:Hide()
        return J(click,cleared,l:GetScript("OnUpdate")==manual)
    end, ERA), "returned [LootButton1|1|2|Coins|42|false|0|0|nil|nil|nil|false|true|true]")
end)
test("loot events: slot and master list changes follow a live loot window", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local got = watch("LOOT_SLOT_CHANGED", "OPEN_MASTER_LOOT_LIST", "UPDATE_MASTER_LOOT_LIST", "LOOT_SLOT_CLEARED")
            local function seed(handle, count, name)
                ctx.character({ loot = { handle = handle, { id = 2589, count = count, candidates = {
                    { name = name, class = "Mage", className = "MAGE" },
                } } } })
            end
            seed(55, 1, "Lee")
            LootSlot(1)
            local initial = J(LootSlotHasItem(1), GetMasterLootCandidate(1, 1))
            seed(55, 2, "Pat")
            local _, _, count = GetLootSlotInfo(1)
            local updated = J(count, GetMasterLootCandidate(1, 1))
            seed(55, 2, "Pat")
            GiveMasterLoot(1, 1)
            seed(56, 3, "Lee")
            return J(initial, updated, LootSlotHasItem(1), table.concat(got, ","))
        end, client), "returned [true|Lee|Mage|MAGE|2|Pat|Mage|MAGE|true|OPEN_MASTER_LOOT_LIST,LOOT_SLOT_CHANGED|1,UPDATE_MASTER_LOOT_LIST,LOOT_SLOT_CLEARED|1]")
    end
end)
test("loot events: roll completion names the ended server batch", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local got = watch("LOOT_ROLLS_COMPLETE")
            ctx.character({ lootRolls = { { item = 2589, lootHandle = 42 }, { item = 2592, lootHandle = 42 } } })
            ctx.character({ lootRolls = { { item = 2589, lootHandle = 42 } } })
            ctx.character({ lootRolls = { { item = 2589, lootHandle = 43 } } })
            RollOnLoot(1, 0)
            if #got ~= 1 then return "early completion" end
            ctx.character({ lootRolls = {} })
            ctx.character({ lootRolls = {} })
            return table.concat(got, ",")
        end, client), "returned [LOOT_ROLLS_COMPLETE|42,LOOT_ROLLS_COMPLETE|43]")
    end
end)
test("loot frame gaps: era list events rescan sparse candidates and history confirmation stays separate", function()
    T.eq(ok(9, function(ctx)
        local l,m = LootFrame,MasterLooterFrame
        l.selectedSlot,l.selectedLootButton,l.selectedItemName,l.selectedQuality = 1,"LootButton1","Token",3
        ctx.character({loot={{id=2589,candidates={[3]={name="Lee",class="Mage",className="MAGE"}}}}})
        ctx.fire("OPEN_MASTER_LOOT_LIST")
        local initial = J(m:IsShown(),m.player1.id)
        l.selectedSlot=2
        ctx.fire("UPDATE_MASTER_LOOT_LIST")
        local passed
        C_LootHistory.GiveMasterLoot = function(item, player) passed = J(item, player) end
        LootHistoryDropdown = {itemIdx=5,playerIdx=9}
        StaticPopup_Show("CONFIRM_LOOT_DISTRIBUTION", "Token", "Lee", "LootHistory"):GetButton1():Click()
        return J(initial, m.player1:IsShown(), passed, LootSlotHasItem(1))
    end, ERA), "returned [true|3|false|5|9|true]")
end)
test("loot frame gaps: forever frame reacts to loot callbacks and hover ownership", function()
    T.eq(ok(9, function()
        local m = MasterLooterFrame
        LootFrame:Show()
        m:Show()
        local b=m.player1
        b.tooltip="Full name"
        MasterLooterPlayerButton_OnEnter(b)
        local hover = J(GameTooltip:IsOwned(b),b.Highlight:IsShown())
        MasterLooterPlayerButton_OnLeave(b)
        EventRegistry:TriggerEvent("LootFrame.ItemLooted")
        local taken = m:IsShown()
        m:Show()
        EventRegistry:TriggerEvent("LootFrame.Hide")
        return J(hover,b.Highlight:IsShown(),GameTooltip:IsShown(),taken,m:IsShown(),m.TitleContainer.TitleText:GetText()==ASSIGN_LOOT)
    end, FOREVER), "returned [true|true|false|false|false|false|true]")
end)

for _, client in ipairs({ERA, FOREVER}) do
    local title = "world quest gaps: "..(client == ERA and "era " or "forever ")
    test(title.."spell effect consumes a click and is reused until disabled", function()
        T.eq(ok(9, function()
            local provider = CreateFromMixins(WorldQuestDataProviderMixin)
            local map, count, cast, removed = {},0,0,0
            function provider:GetMap() return map end
            function map:AcquirePin(template)
                assert(template=="WorldQuestSpellEffectPinTemplate")
                count = count + 1
                return {TryCastSpell=function(self,id) assert(self.dataProvider==provider and id==77); cast=cast+1; return true end}
            end
            function map:RemoveAllPinsByTemplate(template) removed=removed+1 end
            provider:SetUsesSpellEffect(true)
            local before = count
            local pin = CreateFromMixins(WorldQuestPinMixin)
            pin.questID,pin.dataProvider = 77,provider
            local click = pin.OnClick or pin.OnMouseClickAction
            click(pin)
            click(pin)
            provider:SetUsesSpellEffect(false)
            return J(before,count,cast,removed,provider.spellEffectPin==nil,provider:IsUsingSpellEffect(),provider:GetPinTemplate())
        end, client), "returned ["..(client==ERA and 1 or 0).."|1|2|1|true|false|WorldQuestPinTemplate]")
    end)
end
test("world quest gaps: era active and common icons, press state and supertracked quest event", function()
    T.eq(ok(9, function(ctx)
        local log=watch("SUPER_TRACKED_QUEST_CHANGED")
        ctx.character({quests={{id=77,title="Trial",tag={rarity=LE_WORLD_QUEST_QUALITY_COMMON}}}})
        local p = CreateFrame("Button",nil,UIParent,"WorldQuestPinTemplate")
        p.questID,p.dataProvider = 77,CreateFromMixins(WorldQuestDataProviderMixin)
        p.worldQuestType = LE_QUEST_TAG_TYPE_PET_BATTLE
        p:OnLoad()
        SetSuperTrackedQuestID(77)
        p:RefreshVisuals()
        local icon = J(p.UpdateTooltip==p.OnMouseEnter,p.Glow:IsShown(),p.SelectedGlow:IsShown(),p.Texture:GetAtlas(),p.Texture:GetWidth())
        p:OnMouseDown()
        local pressed = not p.Background:IsShown() and p.PushedBackground:IsShown()
        p:OnMouseUp()
        SetSuperTrackedQuestID(0)
        p.dataProvider:SetMarkActiveQuests(true)
        p:RefreshVisuals()
        return J(icon,pressed,p.Background:IsShown(),p.Glow:IsShown(),p.Texture:GetAtlas(),GetSuperTrackedQuestID(),table.concat(log,","))
    end, ERA), "returned [true|true|false|worldquest-icon-petbattle|26|true|true|false|worldquest-questmarker-questionmark|0|SUPER_TRACKED_QUEST_CHANGED|77,SUPER_TRACKED_QUEST_CHANGED|0]")
end)
test("world quest gaps: forever clicks select, deselect, promote automatic watches and remove manual ones", function()
    T.eq(ok(9, function(ctx)
        ctx.character({quests={{id=11,title="A",isWorldQuest=true},{id=12,title="B",isWorldQuest=true}}})
        local p = CreateFromMixins(WorldQuestPinMixin)
        p.questID,p.dataProvider = 11,CreateFromMixins(WorldQuestDataProviderMixin)
        local shift, link = false,true
        IsShiftKeyDown = function() return shift end
        ChatFrameUtil.TryInsertQuestLinkForQuestID = function() return link end
        local function click()
            p:OnMouseClickAction("LeftButton")
            return J(C_QuestLog.GetQuestWatchType(p.questID), (C_SuperTrack.GetSuperTrackedQuestID()))
        end
        local ignored = click()
        link = false
        local first = click()
        local second = click()
        shift,p.questID = true,12
        local manual = click()
        local promoted = C_QuestLog.GetQuestWatchType(11)
        return J(ignored,first,second,manual,promoted,click())
    end, FOREVER), "returned [nil|nil|0|11|0|nil|1|nil|1|nil|nil]")
end)
test("world quest gaps: forever highlight precedence, map-scoped elites, title and expiration cutoffs", function()
    T.eq(ok(9, function(ctx)
        ctx.character({quests={{id=11,title="Scout",isWorldQuest=true,timeLeft=901,reputationRewards={{factionID=33}}},
            {id=12,title="Bounty",criteriaQuestIDs={11},highlights={mapID=20,worldQuestsElite=true}}}})
        local p,d = CreateFromMixins(WorldQuestPinMixin),CreateFromMixins(WorldQuestDataProviderMixin)
        p.questID,p.dataProvider = 11,d
        local map = {GetMapID=function() return 20 end}
        function d:GetMap() return map end
        function d:RefreshAllData() end
        local highlight = MapPinHighlightType.SupertrackedHighlight
        d:SetBounty(12,nil,BountyFrameType.BountyBoard)
        local bounty = p:GetHighlightType()==highlight
        d:SetBounty(13,33,BountyFrameType.ActivityTracker)
        local faction = p:GetHighlightType()==highlight
        d:SetBounty(nil)
        C_SuperTrack.SetSuperTrackedQuestID(12)
        p.tagInfo={quality=Enum.WorldQuestQuality.Rare,isElite=true}
        local elite = p:GetHighlightType()==highlight
        d.forcedPinHighlightType=99
        local short = false
        C_QuestInfoSystem.GetQuestHasShortExpirationWarning=function() return short end
        C_QuestLog.GetQuestTagInfo=function() return {displayExpiration=true} end
        local low = d:ShouldShowExpirationIcon(11)
        short=true
        local critical = d:ShouldShowExpirationIcon(11)
        ctx.advance(1)
        local info=p:GetDebugReportInfo()
        return J(bounty,faction,elite,p:GetHighlightType(),p:GetDisplayName(),info.debugType,info.questID,low,critical,d:ShouldShowExpirationIcon(11))
    end, FOREVER), "returned [true|true|true|99|Scout|WorldQuestPin|11|true|false|true]")
end)
test("world quest gaps: forever calling caches activity, handles locked slots and uses turn-in markers", function()
    T.eq(ok(9, function(ctx)
        ctx.character({quests={{id=11,title="Scout",complete=true}}})
        local active=CovenantCalling_Create({questID=11,icon=25})
        local locked=CovenantCalling_Create()
        local offer=CovenantCalling_Create({questID=12,icon=0})
        local states=Enum.CallingStates
        active:SetIndex(3)
        local kit={textureKit="Test"}
        local current=J(active:GetIndex(),active:GetState()==states.QuestActive,active:GetIcon(kit),active:GetBang())
        ctx.character({quests={}})
        return J(current,active:IsActive(),locked:GetState()==states.QuestCompleted,locked:GetIcon(kit),
            offer:GetState()==states.QuestOffer,offer:GetIcon(kit)==locked:GetIcon(kit),offer:GetBang())
    end, FOREVER), "returned [3|true|25|Callings-Turnin|true|true|Interface/Pictures/Callings-Test-Head-Disable|true|true|Callings-Available]")
end)

for _, client in ipairs({ERA, FOREVER}) do
    test("world quest gaps: suppression expires after 60 seconds "..client, function()
        T.eq(ok(9, function(ctx)
            local d = CreateFromMixins(WorldQuestDataProviderMixin)
            d.suppressedQuests = {}
            local refreshed = 0
            function d:RefreshAllData() refreshed = refreshed+1 end
            d:SuppressQuest(11)
            ctx.advance(MinutesToSeconds(1)-1)
            local before = d:IsQuestSuppressed(11)
            ctx.advance(1)
            return J(refreshed,before,d:IsQuestSuppressed(11),d.suppressedQuests[11],SecondsToMinutes(90))
        end, client),"returned [1|true|false|nil|1.5]")
    end)
    test("world quest gaps: callbacks clear bounties and refresh only on changes "..client, function()
        T.eq(ok(9, function()
            local d = CreateFromMixins(WorldQuestDataProviderMixin)
            local map, refreshed, callback, event = {},0
            function d:RefreshAllData() refreshed=refreshed+1 end
            function d:GetMap() return map end
            function map:GetMapID() return 20 end
            function map:RegisterCallback(name,fn,owner)
                assert(owner==d)
                event,callback = name,fn
            end
            function map:UnregisterCallback(name,owner)
                assert(owner==d and name==event)
                callback = nil
            end
            d:SetMatchWorldMapFilters(true)
            d:SetMatchWorldMapFilters(true)
            d:SetCheckBounties(true)
            callback(d,42,12,1)
            callback(d,42,12,1)
            local id=d.bountyQuestID
            d:SetCheckBounties(false)
            return J(event,id,refreshed,d.bountyQuestID,callback,d:IsCheckingBounties())
        end,client),"returned ["..(client==ERA and "SetBountyQuestID" or "SetBounty").."|42|3|nil|nil|false]")
    end)
end

for _, client in ipairs({ERA, FOREVER}) do
    local label = "quest info gaps: "..(client==ERA and "era " or "forever ")
    test(label.."display respects skipped sections, alternate bottoms and reward frame switches",function()
        T.eq(ok(9,function()
            local parent, first, bottom, last = CreateFrame("Frame"), CreateFrame("Frame"), CreateFrame("Frame"), CreateFrame("Frame")
            local order = ""
            local template = {questLog=true,chooseItems=true,elements={
                function(p) assert(p==parent); order=order.."a"; return first,bottom end,4,-3,
                function() order=order.."b" end,2,-1,
                function() order=order.."c"; return last end,9,-7}}
            first:SetPoint("CENTER")
            QuestInfoRewardsFrame:Show()
            QuestInfo_Display(template,parent,last,"Default",true)
            local info=QuestInfoFrame
            local start,ref,point,x,y=first:GetPoint()
            local _,anchor,edge,dx,dy=last:GetPoint()
            local layout=J(order,start,ref==parent,point,x,y,first:GetNumPoints(),anchor==bottom,edge,dx,dy,last:GetParent()==parent)
            local state=J(info.chooseItems,info.acceptButton==last,info.questLog,info.rewardsFrame==MapQuestInfoRewardsFrame,
                not QuestInfoRewardsFrame:IsShown(),parent.questInfoHyperlinksInstalled)
            MapQuestInfoRewardsFrame:Show()
            QuestInfo_Display({elements={}},parent,nil,"Default")
            return J(layout,state,not MapQuestInfoRewardsFrame:IsShown(),info.rewardsFrame==QuestInfoRewardsFrame,info.chooseItems)
        end,client),"returned [abc|TOPLEFT|true|TOPLEFT|4|-3|1|true|BOTTOMLEFT|9|-7|true|true|true|true|true|true|"..
            (client==ERA and "nil" or "true").."|true|true|nil]")
    end)
    test(label.."log text, visible objectives, bottom row and stale section cleanup",function()
        T.eq(ok(9,function(ctx)
            ctx.character({quests={selected=2,{id=14,title="First"},{id=15,title="Scout",description="Trail",objectiveText="Go",
                objectives={{type="log"},{text="Travel",done=true},{type="spell"},{text="",type="item"}}}}})
            if C_QuestLog.SetSelectedQuest then
                C_QuestLog.SetSelectedQuest(15)
                assert(C_QuestLog.GetTitleForQuestID(C_QuestLog.GetSelectedQuest())=="Scout")
            end
            local parent=CreateFrame("Frame")
            local t={questLog=true,contentWidth=231,elements={QuestInfo_ShowTitle,0,0,QuestInfo_ShowDescriptionText,0,-5,
                QuestInfo_ShowObjectivesText,0,-5,QuestInfo_ShowObjectives,0,-10,QuestInfo_ShowSpacer,0,-5}}
            QuestInfo_Display(t,parent)
            local rows=QuestInfoObjectivesFrame.Objectives
            local _,bottom=QuestInfoSpacerFrame:GetPoint()
            local text=J(QuestInfoTitleHeader:GetText(),QuestInfoTitleHeader:GetWidth(),QuestInfoDescriptionText:GetText(),
                QuestInfoObjectivesText:GetText(),QuestInfoObjectivesText:GetWidth())
            local first=J(rows[1]==QuestInfoObjective1,rows[1]:GetText()=="Travel ("..COMPLETE..")",rows[2]:GetText(),
                rows[2]:GetWidth(),rows[2]==bottom)
            ctx.character({quests={selected=1,{id=16,title="Next"}}})
            if C_QuestLog.SetSelectedQuest then C_QuestLog.SetSelectedQuest(16) end
            QuestInfo_Display(t,parent)
            local _,after=QuestInfoSpacerFrame:GetPoint()
            return J(text,first,rows[1]:IsShown(),rows[2]:IsShown(),QuestInfoObjectivesFrame:IsShown(),after==QuestInfoObjectivesText)
        end,client),"returned [Scout|231|Trail|Go|"..(client==ERA and 270 or 231).."|true|true|item|231|true|false|false|false|true]")
    end)
    test(label.."map details render timers and hide absent special objectives",function()
        T.eq(ok(9,function(ctx)
            ctx.character({quests={selected=1,{id=15,title="Scout",timeLeft=18,description="Find",objectiveText="Tracks"}}})
            if C_QuestLog.SetSelectedQuest then C_QuestLog.SetSelectedQuest(15) end
            local outer=CreateFrame("Frame")
            outer.questID=15
            outer.SealMaterialBG=outer:CreateTexture()
            local parent=CreateFrame("Frame",nil,CreateFrame("Frame",nil,outer))
            QuestInfoSpecialObjectivesFrame:Show()
            QuestInfoRequiredMoneyFrame:Show()
            QuestInfo_Display(QUEST_TEMPLATE_MAP_DETAILS,parent,nil,"Parchment",true)
            local timer=QuestInfoTimerFrame
            local before=timer.timeLeft
            QuestInfoTimerFrame_OnUpdate(timer,19)
            return J(before,timer.timeLeft,timer:IsShown(),QuestInfoTimerText:GetWidth(),QuestInfoSpecialObjectivesFrame:IsShown(),
                QuestInfoRequiredMoneyFrame:IsShown(),QuestInfoDescriptionText:GetText(),QuestInfoSealFrame:IsShown())
        end,client),"returned [18|0|true|"..(client==ERA and 244 or 289).."|false|false|Find|false]")
    end)
    test(label.."built-in reward template and choice highlight use the active frame",function()
        T.eq(ok(9,function()
            local outer=CreateFrame("Frame")
            outer.SealMaterialBG=outer:CreateTexture()
            local parent=CreateFrame("Frame",nil,CreateFrame("Frame",nil,outer))
            local t=QUEST_TEMPLATE_REWARD
            local old=t.elements[7]
            local bound=old==QuestInfo_ShowRewards
            local shown=CreateFrame("Frame")
            t.elements[7]=function() return shown end
            QuestInfo_Display(t,parent)
            t.elements[7]=old
            local _,anchor=QuestInfoSpacerFrame:GetPoint()
            local b=CreateFrame("Button")
            b.type="choice"
            b:SetID(3)
            QuestInfoItem_OnClick(b)
            local _,choice=QuestInfoItemHighlight:GetPoint()
            return J(bound,anchor==shown,QuestInfoFrame.rewardsFrame==QuestInfoRewardsFrame,QuestInfoFrame.chooseItems,
                QuestInfoFrame.itemChoice,choice==b,QuestInfoItemHighlight:IsShown(),QuestInfoTitleHeader:GetWidth())
        end,client),"returned [true|true|true|true|3|true|true|285]")
    end)
end

if not shared then W.finish() end
