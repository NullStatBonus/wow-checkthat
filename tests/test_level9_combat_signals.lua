local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local ok, J, watch = W.ok, W.J, W.watch

test("Forever swing reports a validated type and duration for each swing", function()
    T.eq(ok(9, function(ctx)
        local events = watch("PLAYER_SWING")
        local swing = { swingDuration = 2.5, swingType = Enum.PlayerSwingType.OffHand }
        ctx.state({ playerSwing = swing })
        ctx.state({ playerSwing = swing })
        local valid = pcall(ctx.state, { playerSwing = { swingDuration = -1, swingType = 99 } })
        return J(valid, table.concat(events, ","))
    end, W.FOREVER), "returned [false|PLAYER_SWING|2.5|1,PLAYER_SWING|2.5|1]")
end)

test("Forever input interface changes publish the new style and previous style", function()
    T.eq(ok(9, function(ctx)
        local seen = {}
        local f = CreateFrame("Frame")
        f:RegisterEvent("INPUT_DEVICE_INTERFACE_TRANSITION")
        f:SetScript("OnEvent", function(_, _, new, old)
            seen[#seen + 1] = J(new, old, C_InputInterfaceStyle.GetCurrentStyle())
        end)
        local mode = Enum.InputDeviceInterfaceType
        ctx.state({ inputInterfaceStyle = mode.Gamepad })
        ctx.state({ inputInterfaceStyle = mode.Gamepad })
        local valid = pcall(ctx.state, { inputInterfaceStyle = 99 })
        ctx.state({ inputInterfaceStyle = mode.Mkb })
        return J(valid, table.concat(seen, ","))
    end, W.FOREVER), "returned [false|1|0|1,0|1|0]")
end)

test("Forever cooldown viewer reads loaded rows and reports changes to spell overrides", function()
    T.eq(ok(9, function(ctx)
        local seen = {}
        local f = CreateFrame("Frame")
        f:RegisterEvent("COOLDOWN_VIEWER_DATA_LOADED")
        f:RegisterEvent("COOLDOWN_VIEWER_SPELL_OVERRIDE_UPDATED")
        f:SetScript("OnEvent", function(_, name, base, override)
            local row = C_CooldownViewer.GetCooldownViewerCooldownInfo(8)
            seen[#seen + 1] = J(name, base, override, row and row.overrideSpellID)
        end)
        local function set(a, b)
            ctx.state({ cooldownViewer = {
                [8] = { spellID = 20, overrideSpellID = a }, [9] = { spellID = 10, overrideSpellID = b },
            } })
        end
        set()
        set(21, 11)
        set(21, 11)
        set(nil, 11)
        ctx.state({ cooldownViewer = false })
        set()
        return table.concat(seen, ",")
    end, W.FOREVER), "returned [COOLDOWN_VIEWER_DATA_LOADED|nil|nil|nil,COOLDOWN_VIEWER_SPELL_OVERRIDE_UPDATED|10|11|21,COOLDOWN_VIEWER_SPELL_OVERRIDE_UPDATED|20|21|21,COOLDOWN_VIEWER_SPELL_OVERRIDE_UPDATED|20|nil|nil,COOLDOWN_VIEWER_DATA_LOADED|nil|nil|nil]")
end)

test("Forever saved loadout lists notify on changes and preserve the stored order", function()
    ok(9, function(ctx)
        local frame, seen = CreateFrame("Frame"), {}
        frame:RegisterEvent("TRAIT_CONFIG_LIST_UPDATED")
        frame:SetScript("OnEvent", function()
            local ids = C_ClassTalents.GetConfigIDsBySpecID(71)
            seen[#seen + 1] = table.concat(ids, ",")
            ids[1] = 999
        end)
        local traits = { configs = { [2] = { specID = 71 }, [3] = { specID = 71 } }, bySpec = { [71] = { 2, 3 } } }
        ctx.character({ traits = traits })
        ctx.character({ traits = traits })
        traits.bySpec[71] = { 3, 2 }
        ctx.character({ traits = traits })
        T.same(C_ClassTalents.GetConfigIDsBySpecID(71), { 3, 2 })
        ctx.character({ traits = false })
        T.same(seen, { "2,3", "3,2", "" })
    end, W.FOREVER)
end)

finish()
