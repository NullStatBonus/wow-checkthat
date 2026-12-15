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
    T.eq(destination, bag)
    local id = expected[1].cursorId
    ctx.character({ bags = { [bag] = { slots = { [source] = id } } } })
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
end

for _, client in ipairs(W.BOTH) do
    local name, toc = client[1], client[2]
    test(name .. " I10 cursor state through complete item moves", function()
        W.final(function(ctx, st)
            local frame = CreateFrame("Frame")
            for _, event in ipairs({ "ITEM_LOCK_CHANGED", "ITEM_LOCKED", "ITEM_UNLOCKED", "CURSOR_CHANGED" }) do
                frame:RegisterEvent(event)
            end
            local count = 0
            sample(st, "I10", function(session)
                if not session.putdownEmpty then return end
                T.same(session.putdownEmpty, session.pickup2)
                if session.putdownSame then T.same(session.putdownSame, session.pickup1) end
                for _, trace in ipairs({ session.pickup1, session.pickup2 }) do
                    for i, row in ipairs(trace) do
                        if row.event == "CURSOR_CHANGED" and row.cursor == "item" then
                            move(ctx, frame, trace, i)
                            move(ctx, frame, trace, i, true)
                            count = count + 1
                        end
                    end
                end
            end)
            T.eq(count, name == "era" and 2 or 5)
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
                local tabs = {}
                for id = 6, 8 do
                    tabs[#tabs + 1] = { ID = id, icon = 1, depositFlags = 0, tabCleanupConfirmation = "Clean", tabNameEditBoxHeader = "Name" }
                end
                bank[0] = { tabs = tabs, maxTabs = 4 }
                bank[1] = { canView = false, maxTabs = 0 }
            end
            ctx.state({ bank = bank })
            if name == "era" then ctx.character({ interaction = { type = Enum.PlayerInteractionType.Banker } }) end
            ctx.advance(0)
            T.same(actual, expected, name .. " I7")
        end, toc)
    end)
end
W.finish()
