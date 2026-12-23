local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local sample = W.calibration()
local validateScan = dofile("tests/frame_parent_scan.lua")

local function representativeParents(recorded, client, build)
    local action, events = recorded.ActionButton1, recorded.ActionBarActionEventsFrame
    T.ok(action and action.parent == "MainActionBarButtonContainer1"
        and events and events.root == true, "no comparable W13 action bar parents")
    if client == "forever" then
        local token = recorded.BackpackTokenFrame
        -- 71542 and 71619 still create the tracker on UIParent in ContainerFrame.lua.
        local expected = (build == "1.60.1.71427" or build == "1.60.1.71542"
            or build == "1.60.1.71619") and "UIParent" or "ContainerFrame1"
        T.ok(token and token.parent == expected, "no comparable W13 backpack token parent")
    end
end

local function compareParents(frames, parents, recorded)
    for key, row in pairs(recorded) do
        if frames[key] and frames[key].kind and not key:find("$", 1, true) then
            local parent = row.parent
            if row.root then
                T.eq(parents[key], "", key)
            elseif parent and parent ~= key and (parent == "UIParent" or frames[parent] and frames[parent].kind) then
                T.eq(parents[key], parent, key)
            end
        end
    end
end

test("W13 rejects a capture without comparable frame parents", function()
    local recorded = {
        UnknownFrame = { root = true },
        ActionButton1 = { parentAnonymous = true },
    }
    for _, client in ipairs(W.BOTH) do
        T.raises(function() representativeParents(recorded, client[1]) end, "no comparable W13 action bar parents")
    end
    recorded.ActionButton1 = { parent = "MainActionBarButtonContainer1" }
    recorded.ActionBarActionEventsFrame = { root = true }
    representativeParents(recorded, "era")
    recorded.BackpackTokenFrame = { parent = "UIParent" }
    representativeParents(recorded, "forever", "1.60.1.71427")
    representativeParents(recorded, "forever", "1.60.1.71542")
    recorded.BackpackTokenFrame.parent = "ContainerFrame1"
    T.raises(function() representativeParents(recorded, "forever", "1.60.1.71427") end, "backpack token parent")
    representativeParents(recorded, "forever", "1.60.1.71346")
    recorded.BackpackTokenFrame = nil
    T.raises(function() representativeParents(recorded, "forever") end, "no comparable W13 backpack token parent")
end)

for _, client in ipairs(W.BOTH) do
    local name, toc = client[1], client[2]
    test("level 9: " .. name .. " W13 complete census parents take priority", function()
        W.final(function(_, st)
            local frames, parents = st.surface.game.frames, st.frames.parents9
            local complete
            sample(st, "W13", function(row, source)
                if row.complete == true then
                    assert(not complete, "ambiguous W13 capture")
                    complete = assert(row.frames, "missing W13 frame observations")
                    validateScan(row, name, source)
                    representativeParents(complete, name, source)
                    T.ok(complete.MainActionBarButtonContainer1 and (name ~= "forever" or complete.ContainerFrame1),
                        "W13 missing observed parent frame")
                    compareParents(frames, parents, complete)
                    T.ok(rawequal(ActionButton1:GetParent(), assert(_G[complete.ActionButton1.parent])))
                    T.eq(ActionBarActionEventsFrame:GetParent(), nil)
                    if name == "forever" then
                        T.ok(rawequal(BackpackTokenFrame:GetParent(), assert(_G[complete.BackpackTokenFrame.parent])))
                    end
                end
            end)
            T.ok(complete, "missing complete W13 capture")
        end, toc)
    end)
end
W.finish()
