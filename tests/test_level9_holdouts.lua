-- Independent source-derived checks for callback dispatch and deprecated API forwarding.
local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

-- Era Deprecated_UnitScriptOverrides.lua forwards every return from the player API.
test("Era cast wrappers ignore an extra unit and retain nil slots across interruption and channel expiry", function()
    T.eq(W.ok(9, function(ctx)
        local function pack(...) return { n = select("#", ...), ... } end
        local function check(alias, api)
            local a, b = pack(alias("target")), pack(api("player"))
            assert(a.n == b.n, "lost return slots")
            for i = 1, a.n do assert(a[i] == b[i], "wrong return " .. i) end
            return a[1] or "-"
        end
        local out = {}
        local function snapshot()
            out[#out + 1] = check(CastingInfo, UnitCastingInfo) .. "/" .. check(ChannelInfo, UnitChannelInfo)
        end
        local target = { name = "Other", spellID = 17, duration = 10 }
        ctx.character({ casting = { target = target, player = { name = "Cast", spellID = 133, castID = "Cast-1", duration = 3 } } })
        snapshot()
        ctx.character({ castResult = { unit = "player", outcome = "interrupted", interruptedBy = "Creature-2" } })
        snapshot()
        ctx.character({ casting = { target = target, player = { name = "Beam", spellID = 5143, channel = true, duration = 1 } } })
        snapshot()
        ctx.advance(1)
        snapshot()
        return table.concat(out, ","), (UnitCastingInfo("target"))
    end, W.ERA), "returned [Cast/-,-/-,-/Beam,-/-, Other]")
end)

-- Forever TooltipDataHandler.lua dispatches wildcard callbacks first, then typed callbacks.
test("Forever consumed line skips typed callbacks and a truthy wildcard post still allows typed post", function()
    T.eq(W.ok(9, function(ctx)
        ctx.character({ equipment = { [7] = { id = 3000, name = "Gear", tooltip = { "Skip", "Keep" } } } })
        local p, seen = TooltipDataProcessor, {}
        local function log(s) seen[#seen + 1] = s end
        p.AddLinePreCall(Enum.TooltipDataLineType.None, function(_, line) log("typed " .. line.leftText) end)
        p.AddLinePreCall(p.AllTypes, function(_, line)
            log("pre " .. line.leftText)
            if line.leftText == "Skip" then return true end
        end)
        p.AddLinePostCall(Enum.TooltipDataLineType.None, function(_, line) log("index " .. line.lineIndex) end)
        p.AddLinePostCall(p.AllTypes, function(_, line) log("post " .. line.leftText) return true end)
        p.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tip) log("total " .. tip:NumLines()) end)
        GameTooltip:SetInventoryItem("player", 7)
        return table.concat(seen, "/")
    end, W.FOREVER), "returned [pre Gear/post Gear/pre Skip/pre Keep/typed Keep/post Keep/index 2/total 2]")
end)

test("Forever wildcard pre-call consumes only the first item and leaves the next tooltip usable", function()
    T.eq(W.ok(9, function()
        local p, item, order = TooltipDataProcessor, Enum.TooltipDataType.Item, ""
        local tip = CreateFrame("GameTooltip", "HoldoutTip", UIParent, "GameTooltipTemplate")
        tip:Hide()
        tip:SetOwner(UIParent, "ANCHOR_NONE")
        p.AddTooltipPreCall(item, function() order = order .. "T" end)
        p.AddTooltipPreCall(p.AllTypes, function()
            order = order .. "A"
            return order == "A"
        end)
        p.AddTooltipPostCall(item, function() order = order .. "P" end)
        p.AddTooltipPostCall(p.AllTypes, function() order = order .. "B" return true end)
        tip:SetHyperlink("item:6948")
        local first = tip:IsShown()
        tip:SetHyperlink("item:6948")
        return order, first, tip:IsShown()
    end, W.FOREVER), "returned [AATBP, false, true]")
end)

-- Both ChatFrameUtil implementations read localized globals at call time and return one empty string for unknown types.
test("auction holdout preserves percent signs and reads replacement format strings", function()
    for _, client in ipairs({ W.ERA, W.FOREVER }) do
        T.eq(W.ok(9, function()
            local format = ChatFrameUtil.GetAuctionHouseNotificationText
            local kind = Enum.AuctionHouseNotification
            local link = "|Hitem:118|h[50% off %s]|h"
            local sold = format(kind.AuctionSold, link)
            local original = ERR_AUCTION_SOLD_S
            ERR_AUCTION_SOLD_S = "sale: %s %%"
            local changed = format(kind.AuctionSold, link)
            ERR_AUCTION_SOLD_S = original
            return sold == original:format(link), changed == "sale: " .. link .. " %",
                format(kind.AuctionRemoved, link) == ERR_AUCTION_REMOVED, format("4", link) == "", select("#", format(-1))
        end, client), "returned [true, true, true, true, 1]")
    end
end)

-- MenuUtil.lua calls SetOwner before asking for the owner's window. HideTooltipEx checks the live owner.
test("menu holdout transfers ownership during the callback and preserves trailing nil arguments", function()
    for _, client in ipairs({ W.ERA, W.FOREVER }) do
        T.eq(W.ok(9, function()
            local owner, other, window, tip = {}, {}, {}, {}
            local order = ""
            function tip:SetOwner(who, anchor)
                assert(who == owner and anchor == "ANCHOR_RIGHT")
                self.owner = who
                order = order .. "O"
            end
            function tip:GetOwner() return self.owner end
            function owner:GetWindow() order = order .. "W" return window end
            function tip:SetWindow(w) assert(w == window) order = order .. "S" end
            function tip:Show() order = order .. "+" end
            function tip:Hide() order = order .. "-" end
            MenuUtil.ShowTooltipEx(owner, tip, function(t, ...)
                assert(t == tip and select("#", ...) == 4)
                local a, b, c, d = ...
                assert(a == false and b == nil and c == window and d == nil)
                order = order .. "C"
                t.owner = other
                return false
            end, false, nil, window, nil)
            MenuUtil.HideTooltipEx(owner, tip)
            local before = order
            MenuUtil.HideTooltipEx(other, tip)
            return before, order
        end, client), "returned [OWSC+, OWSC+-]")
    end
end)

test("menu holdout preserves previous enter and leave scripts and calls the tooltip callback on both", function()
    for _, client in ipairs({ W.ERA, W.FOREVER }) do
        T.eq(W.ok(9, function()
            local owner = CreateFrame("Button", nil, UIParent)
            local tip, order = GetAppropriateTooltip(), ""
            tip:Hide()
            owner:SetScript("OnEnter", function(self, motion)
                assert(self == owner and motion == false and tip:GetOwner() == self)
                order = order .. "E"
            end)
            owner:SetScript("OnLeave", function(self, motion)
                assert(self == owner and motion == true)
                order = order .. "L"
            end)
            MenuUtil.HookTooltipScripts(owner, function(...)
                assert(select("#", ...) == 1 and (...) == tip)
                order = order .. (tip:IsShown() and "+" or "-")
            end)
            owner:GetScript("OnEnter")(owner, false)
            owner:GetScript("OnLeave")(owner, true)
            return order, tip:IsShown()
        end, client), "returned [E-L+, false]")
    end
end)

-- Deprecated_12_0_7.lua looks up the Ex functions and the appropriate tooltip each time.
test("Forever menu holdout forwards through the current Ex methods and discards their returns", function()
    T.eq(W.ok(9, function()
        local owner, callback, seen = {}, function() end, ""
        local show, hide = MenuUtil.ShowTooltipEx, MenuUtil.HideTooltipEx
        MenuUtil.ShowTooltipEx = function(o, t, f, ...)
            assert(o == owner and t == GetAppropriateTooltip() and f == callback)
            assert(select("#", ...) == 2 and (...) == false and select(2, ...) == nil)
            seen = seen .. "+"
            return 1
        end
        MenuUtil.HideTooltipEx = function(o, t)
            assert(o == owner and t == GetAppropriateTooltip())
            seen = seen .. "-"
            return 2
        end
        local a = select("#", MenuUtil.ShowTooltip(owner, callback, false, nil))
        local b = select("#", MenuUtil.HideTooltip(owner))
        MenuUtil.ShowTooltipEx, MenuUtil.HideTooltipEx = show, hide
        return seen, a, b
    end, W.FOREVER), "returned [+-, 0, 0]")
end)

-- GameTooltipTemplate clears its own contents before addon hooks. Only Classic detaches inserted children.
test("tooltip holdout releases inserted frames before clear hooks and forgets them on reuse", function()
    for _, client in ipairs({ W.ERA, W.FOREVER }) do
        local observed = W.ok(9, function()
            local tip = CreateFrame("GameTooltip", "HoldoutInsertedTip", UIParent, "GameTooltipTemplate")
            local a, b = CreateFrame("Frame", nil, UIParent), CreateFrame("Frame", nil, UIParent)
            a:SetSize(20, 12)
            b:SetSize(32, 14)
            tip:SetOwner(UIParent, "ANCHOR_NONE")
            tip:AddLine("First")
            tip:AddLine("Details")
            GameTooltip_InsertFrame(tip, a)
            GameTooltip_InsertFrame(tip, b)
            local attached = a:GetParent() == tip and b:GetParent() == tip and a:IsShown() and b:IsShown()
            local calls, hidden, detached = 0
            tip:HookScript("OnTooltipCleared", function(self)
                calls = calls + 1
                if calls == 1 then
                    hidden = self.insertedFrames == nil and not a:IsShown() and not b:IsShown()
                    detached = a:GetParent() == nil and b:GetParent() == nil
                end
            end)
            tip:ClearLines()
            a:SetParent(UIParent)
            a:Show()
            tip:AddLine("Second")
            tip:ClearLines()
            return attached, calls, hidden, detached, a:IsShown()
        end, client)
        local detached = client == W.ERA and "true" or "false"
        T.eq(observed, "returned [true, 2, true, " .. detached .. ", true]")
    end
end)

test("tooltip holdout resets visible money rows before hooks and reuses the first named frame", function()
    for _, client in ipairs({ W.ERA, W.FOREVER }) do
        T.eq(W.ok(9, function()
            local tip = CreateFrame("GameTooltip", "HoldoutMoneyTip", UIParent, "GameTooltipTemplate")
            tip:SetOwner(UIParent, "ANCHOR_NONE")
            tip:AddLine("Before")
            SetTooltipMoney(tip, 12345)
            SetTooltipMoney(tip, 23)
            local one, two = _G.HoldoutMoneyTipMoneyFrame1, _G.HoldoutMoneyTipMoneyFrame2
            assert(one and two, "SetTooltipMoney did not allocate two named money rows")
            local active = tip.shownMoneyFrames == 2 and one:IsShown() and two:IsShown()
            local cleared
            tip:HookScript("OnTooltipCleared", function(self)
                cleared = self.shownMoneyFrames == nil and not one:IsShown() and not two:IsShown()
            end)
            tip:ClearLines()
            tip:AddLine("After")
            SetTooltipMoney(tip, 1)
            return active, cleared, tip.numMoneyFrames, tip.shownMoneyFrames,
                one == _G.HoldoutMoneyTipMoneyFrame1 and one:IsShown(), two:IsShown()
        end, client), "returned [true, true, 2, 1, true, false]")
    end
end)

-- Both MapCanvas_DataProviderBase.lua versions reapply the local pin position after scaling.
test("map holdout saturates zoom, respects the alpha boundary and clears old inset coordinates", function()
    for _, client in ipairs({ W.ERA, W.FOREVER }) do
        T.eq(W.ok(9, function()
            local pin = CreateFromMixins(MapCanvasPinMixin)
            local map, zoom, applied = {}, 0, 0
            pin.owningMap = map
            function map:GetCanvasScale() return 2 end
            function map:GetGlobalPinScale() return 3 end
            function map:GetCanvasZoomPercent() return zoom end
            function map:GetGlobalPosition(x, y, i) assert(i == 2) return x + 0.25, y + 0.25 end
            function map:SetPinPosition(p, x, y, i) assert(p == pin and x == 0.25 and y == 0.5) end
            function map:ApplyPinPosition(p, x, y, i)
                assert(p == pin and x == 0.25 and y == 0.5 and i == 2)
                applied = applied + 1
            end
            function pin:SetScale(s) self.scale = s end
            function pin:SetAlpha(a) self.alpha = a end
            function pin:SetShown(v) self.visible = v end
            pin:SetPosition(0.25, 0.5, 2)
            local x, y = pin:GetGlobalPosition()
            pin:SetScalingLimits(2, 1, 4)
            pin:SetAlphaLimits(2, 0.05, 1)
            pin:OnCanvasScaleChanged()
            local first = pin.scale == 1.5 and pin.alpha == 0.05 and pin.visible == false
            pin:SetIgnoreGlobalPinScale(true)
            zoom = 0.75
            pin:OnCanvasScaleChanged()
            pin:SetPosition(0.25, 0.5)
            return first, pin.scale, pin.alpha, pin.visible, applied, x, y, pin:GetGlobalPosition()
        end, client), "returned [true, 2, 1, true, 2, 0.5, 0.75, 0.25, 0.5]")
    end
end)

-- Both maps fan out ordinary events. A provider unregistering itself must not disable another subscriber.
test("map holdout delivers shared events once per provider and stops after removal", function()
    for _, client in ipairs({ W.ERA, W.FOREVER }) do
        T.eq(W.ok(9, function(ctx)
            local map, event = WorldMapFrame, "BAG_UPDATE"
            local function add(once)
                local p = CreateFromMixins(MapCanvasDataProviderMixin)
                p.seen = ""
                function p:RemoveAllData() self.detached = self:GetMap() == map end
                function p:OnEvent(name, bag)
                    assert(name == event)
                    self.seen = self.seen .. bag
                    if once then self:UnregisterEvent(name) end
                end
                map:AddDataProvider(p)
                p:RegisterEvent(event)
                p:RegisterEvent(event)
                return p
            end
            local a, b = add(true), add(false)
            ctx.fire(event, 1)
            map:RemoveDataProvider(a)
            ctx.fire(event, 2)
            map:RemoveDataProvider(b)
            ctx.fire(event, 3)
            return a.seen, b.seen, a.detached, b.detached, a:GetMap() == nil, b:GetMap() == nil
        end, client), "returned [1, 12, true, true, true, true]")
    end
end)

-- SettingMixin:ApplyValue always notifies, including equal values. A callback handle unregisters only its owner.
test("settings holdout repeats notifications for equal values and unregisters a single owner", function()
    for _, client in ipairs({ W.ERA, W.FOREVER }) do
        T.eq(W.ok(9, function()
            local key, state = "Holdout_Enabled", { enabled = true }
            local category = Settings.RegisterVerticalLayoutCategory("Holdout")
            local setting = Settings.RegisterAddOnSetting(category, key, "enabled", state, "boolean", "Enabled", false)
            local a, b = { log = "" }, { log = "" }
            local function changed(owner, current, value)
                assert(current == setting and state.enabled == value and Settings.GetValue(key) == value)
                owner.log = owner.log .. (value and "Y" or "N")
            end
            local handle = Settings.SetOnValueChangedCallback(key, changed, a)
            Settings.SetOnValueChangedCallback(key, changed, b)
            Settings.SetValue(key, false, true)
            Settings.SetValue(key, false, true)
            handle:Unregister()
            setting:SetValue(true)
            return a.log, b.log, state.enabled
        end, client), "returned [NN, NNY, true]")
    end
end)

-- A location identifies a slot. Read the current item only while DoesItemExist reports it present.
test("location holdout follows a moved stack and a replacement without confusing gear and bag slots", function()
    for _, client in ipairs({ W.ERA, W.FOREVER }) do
        T.eq(W.ok(9, function(ctx)
            local first = ItemLocation:CreateFromBagAndSlot(0, 1)
            local second = ItemLocation:CreateFromBagAndSlot(0, 2)
            local worn = ItemLocation:CreateFromEquipmentSlot(1)
            local function read(loc)
                if not C_Item.DoesItemExist(loc) then return "-" end
                return tostring((C_Item.GetItemID(loc))) .. "/" .. tostring((C_Item.GetStackCount(loc)))
            end
            ctx.character({ bags = { [0] = { slots = { [1] = { id = 2589, count = 3 }, [3] = { id = 2589, count = 5 } } } },
                equipment = { [1] = { id = 4001 } } })
            local before = read(first) .. "," .. read(second) .. "," .. read(worn)
            C_Container.PickupContainerItem(0, 1)
            ctx.advance(0)
            C_Container.PickupContainerItem(0, 2)
            ctx.advance(0)
            local moved = read(first) .. "," .. read(second) .. "," .. read(worn)
            ctx.character({ bags = { [0] = { slots = { [1] = { id = 118, count = 2 } } } }, equipment = {} })
            return before, moved, read(first), read(second), read(worn)
        end, client), "returned [2589/3,-,4001/1, -,2589/3,4001/1, 118/2, -, -]")
    end
end)

test("location holdout reads item metadata from the exact stack even for quality zero", function()
    for _, client in ipairs({ W.ERA, W.FOREVER }) do
        T.eq(W.ok(9, function(ctx)
            local loc = ItemLocation:CreateFromBagAndSlot(0, 1)
            ctx.character({ bags = { [0] = { slots = { [1] = { id = 905009, name = "Worn", texture = 123456, quality = 0 } } } } })
            local a = C_Item.GetItemLink(loc)
            local before = a ~= nil and a == C_Container.GetContainerItemLink(0, 1)
            local name, icon, quality = C_Item.GetItemName(loc), C_Item.GetItemIcon(loc), C_Item.GetItemQuality(loc)
            ctx.character({ bags = { [0] = { slots = { [1] = { id = 905008, name = "New", texture = 123457, quality = 2 } } } } })
            local b = C_Item.GetItemLink(loc)
            return before, name, icon, quality, b ~= a and b == C_Container.GetContainerItemLink(0, 1),
                C_Item.GetItemName(loc), C_Item.GetItemIcon(loc), (C_Item.GetItemQuality(loc))
        end, client), "returned [true, Worn, 123456, 0, true, New, 123457, 2]")
    end
end)

-- Deprecated_ActionBar.lua forwards GetActionText and GetActionCount to the corresponding C_ActionBar APIs.
test("action holdout clears macro text and tracks total item uses across bag and slot changes", function()
    for _, client in ipairs({ W.ERA, W.FOREVER }) do
        T.eq(W.ok(9, function(ctx)
            ctx.character({ actionbars = { [2] = { type = "macro", id = 1, text = "Use 50%" } } })
            local macro = C_ActionBar.GetActionText(2)
            ctx.character({ actionbars = { [2] = { type = "item", id = 118 } },
                bags = { [0] = { slots = { [1] = { id = 118, count = 3 }, [2] = { id = 118, count = 2 } } } } })
            local itemText, count = C_ActionBar.GetActionText(2), C_ActionBar.GetActionUseCount(2)
            ctx.character({ bags = { [0] = { slots = { [1] = { id = 118, count = 1 } } } } })
            local one = C_ActionBar.GetActionUseCount(2)
            ctx.character({ actionbars = {} })
            return macro, itemText, count, one, C_ActionBar.GetActionText(2), (C_ActionBar.GetActionUseCount(2))
        end, client), "returned [Use 50%, nil, 5, 1, nil, 0]")
    end
end)

-- ActionButton.lua consults the spell of an item action. The Era fixture records this separately from the item ID.
test("action holdout exposes the new item spell to the slot change listener", function()
    T.eq(W.ok(9, function(ctx)
        ctx.character({ bags = { [0] = { slots = { [1] = 5001 } } }, actionbars = { [2] = { type = "spell", id = 78 } } })
        local listener, seen = CreateFrame("Frame"), {}
        listener:SetScript("OnEvent", function(_, _, slot)
            if slot == 2 then
                local kind, id = GetActionInfo(slot)
                seen.kind, seen.id, seen.spell = kind, id, C_ActionBar.GetSpell(slot)
            end
        end)
        listener:RegisterEvent("ACTIONBAR_SLOT_CHANGED")
        ctx.character({ actionbars = { [2] = { type = "item", id = 5001 } } })
        return seen.kind, seen.id, seen.spell
    end, W.ERA, W.REC), "returned [item, 5001, 1001]")
end)

W.finish()
