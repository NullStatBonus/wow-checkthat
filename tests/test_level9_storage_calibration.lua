local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local sample = W.calibration()
local readers = W.probeReaders("Items")

-- A stored burst can contain multiple moves and unrelated default-cursor changes.
-- Compare each complete pickup through its matching drop, ignoring elapsed time.
local function move(ctx, frame, trace, start, batch)
    local expected = {}
    for i = start, start + 5 do
        local row = assert(trace[i], "incomplete pickup")
        expected[#expected + 1] = { event = row.event, args = row.args, cursor = row.cursor, cursorId = row.cursorId }
    end
    local bag, source = unpack(expected[3].args)
    local destination, target = unpack(expected[6].event == "ITEM_UNLOCKED" and expected[6].args or expected[5].args)
    local id = expected[1].cursorId
    local bags = { [bag] = { slots = { [source] = id } } }
    if destination ~= bag then bags[destination] = { slots = {} } end
    ctx.character({ bags = bags })
    local actual = {}
    frame:SetScript("OnEvent", function(_, event, ...)
        local kind, item = GetCursorInfo()
        actual[#actual + 1] = { event = event, args = { ... }, cursor = kind, cursorId = item }
    end)
    C_Container.PickupContainerItem(bag, source)
    if not batch then ctx.advance(0) end
    C_Container.PickupContainerItem(destination, target)
    ctx.advance(0)
    T.same(actual, expected, "I10 callback state")
    T.eq(GetCursorInfo(), nil)
    T.eq(C_Container.GetContainerItemID(destination, target), id)
    return bag == destination and source == target
end

for _, client in ipairs(W.BOTH) do
    local name, toc = client[1], client[2]
    test(name .. " I10 cursor state through complete item moves", function()
        W.final(function(ctx, st)
            local frame = CreateFrame("Frame")
            for _, event in ipairs({ "ITEM_LOCK_CHANGED", "ITEM_LOCKED", "ITEM_UNLOCKED", "CURSOR_CHANGED" }) do
                frame:RegisterEvent(event)
            end
            local sawSame, sawEmpty = false, false
            sample(st, "I10", function(session)
                if not session.putdownEmpty then return end
                local joined = session.pickup2 == nil
                T.same(session.putdownEmpty, session.pickup2 or session.pickup1)
                if joined then T.ok(session.putdownSame, "I10 joined return") end
                if session.putdownSame then T.same(session.putdownSame, session.pickup1) end
                for index, trace in ipairs({ session.pickup1, session.pickup2 }) do
                    local same, empty = false, false
                    for i, row in ipairs(trace) do
                        if row.event == "CURSOR_CHANGED" and row.cursor == "item" then
                            local returned = move(ctx, frame, trace, i)
                            move(ctx, frame, trace, i, true)
                            if joined and not returned then T.ok(same, "I10 return before transfer") end
                            if returned then same = true else empty = true end
                        end
                    end
                    if index == 2 or joined then
                        T.ok(empty, "I10 drop in another slot")
                        sawEmpty = true
                    end
                    if index == 1 and session.putdownSame then
                        T.ok(same, "I10 return to original slot")
                        sawSame = true
                    elseif index == 1 then
                        T.ok(same or empty, "I10 first pickup")
                    end
                end
            end)
            T.ok(sawEmpty and (name == "era" or sawSame), "I10 required moves")
        end, toc)
    end)

    test(name .. " I7 bank slots and tab metadata at open", function()
        W.final(function(ctx, st)
            local expected, read, actual = sample(st, "I7"), readers(), {}
            local frame = CreateFrame("Frame")
            frame:RegisterEvent("BANKFRAME_OPENED")
            frame:RegisterEvent("PLAYER_INTERACTION_MANAGER_FRAME_SHOW")
            frame:SetScript("OnEvent", function(_, event, ...)
                local key, value = read("I7", event, ...)
                if key then actual[key] = value end
            end)
            local bags = {}
            for id, size in pairs(expected.BANKFRAME_OPENED.containers) do
                if tonumber(id) > 0 and size > 0 then bags[tonumber(id)] = { size = size } end
            end
            ctx.character({ bags = bags })
            local bank = { open = true }
            if name == "forever" then
                local firstTab = {
                    Character = Enum.BagIndex.CharacterBankTab_1,
                    Account = Enum.BagIndex.AccountBankTab_1,
                    Guild = 1,
                }
                for bankName, kind in pairs(Enum.BankType) do
                    local observed = expected.BANKFRAME_OPENED.types[bankName]
                    local count = observed.tabData.count
                    local tabs = {}
                    -- The probe retains record types, but no tab IDs or settings.
                    -- Seed from the metadata count so the separate count API is checked.
                    for i = 1, count do
                        tabs[i] = { ID = firstTab[bankName] + i - 1, icon = 1, depositFlags = 0,
                            tabCleanupConfirmation = "Clean", tabNameEditBoxHeader = "Name" }
                    end
                    bank[kind] = { tabs = tabs, canView = observed.canView.v[1],
                        maxTabs = count + (observed.maxTabs.v[1] and 0 or 1) }
                end
            end
            ctx.state({ bank = bank })
            if name == "era" then ctx.character({ interaction = { type = Enum.PlayerInteractionType.Banker } }) end
            ctx.advance(0)
            T.same(actual, expected, name .. " I7")
        end, toc)
    end)
end
W.finish()
