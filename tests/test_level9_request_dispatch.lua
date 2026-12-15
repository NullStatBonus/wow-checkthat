local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

for _, client in ipairs({ W.ERA, W.FOREVER }) do
    test("RunScript records opaque text on client " .. client, function()
        T.eq(W.withState(9, function(_, st)
            local state = st.character.state()
            local idle = state.scriptRequest == nil
            local text = "error('request text executed')"
            local results = select("#", RunScript(text))
            return W.J(idle, results, state.scriptRequest == text)
        end, client), "returned [true|0|true]")
    end)
end

test("Forever records click binding dispatch without invoking it", function()
    T.eq(W.withState(9, function(_, st)
        local state = st.character.state()
        local idle = state.clickBindingRequest == nil
        local results = select("#", C_ClickBindings.ExecuteBinding("party1", "LeftButton", 2))
        local request = state.clickBindingRequest or {}
        return W.J(idle, results, request.targetToken, request.button, request.modifiers)
    end, W.FOREVER), "returned [true|0|party1|LeftButton|2]")
    T.eq(W.ok(9, function()
        return type(C_ClickBindings and C_ClickBindings.ExecuteBinding)
    end, W.ERA), "returned [nil]")
end)

test("request traces clear on reset and reload", function()
    T.eq(W.ok(9, function(ctx)
        local function dispatch()
            RunScript("return 1")
            C_ClickBindings.ExecuteBinding("target", "LeftButton", 0)
            local s = ctx.character()
            return s.scriptRequest == "return 1" and s.clickBindingRequest ~= nil
        end
        local function idle()
            local s = ctx.character()
            return s.scriptRequest == nil and s.clickBindingRequest == nil
        end
        local first = dispatch()
        ctx.character({reset = true})
        local cleared, second = idle(), dispatch()
        ctx.reload()
        return W.J(first, cleared, second, idle())
    end, W.FOREVER), "returned [true|true|true|true]")
end)

for _, toc in ipairs({ W.ERA, W.FOREVER }) do
    test(toc .. " reset and reload discard transient requests", function()
        W.withState(9, function(ctx, st)
            local function issue()
                ctx.character({ group = { type = "party", members = { { name = "Scout" } } } })
                ChannelSetPartyMemberSilent("Scout", true)
                HandleAtlasMemberCommand("Example")
                T.eq(ctx.character().silenceRequests[1].memberName, "Scout")
                T.eq(ctx.character().atlasMemberRequest, "Example")
                if toc == W.ERA then
                    UnlearnSpecialization(2)
                    T.eq(ctx.character().unlearnSpecializationRequest, 2)
                end
                if st.installedFrom["SlashCmdList.TABLEINSPECT"] == "blizzard-ui" then
                    SetAllowDangerousScripts(true)
                    ctx.slash("/tinspect SlashCmdList")
                    T.eq(ctx.character().tableInspectRequest, "SlashCmdList")
                end
            end
            local function cleared(s)
                T.eq(s.silenceRequests, nil)
                T.eq(s.atlasMemberRequest, nil)
                T.eq(s.tableInspectRequest, nil)
                T.eq(s.unlearnSpecializationRequest, nil)
            end
            issue()
            cleared(st.character.forReload())
            ctx.character({ reset = true })
            cleared(ctx.character())
            issue()
            ctx.reload()
            cleared(ctx.character())
        end, toc)
    end)
end

finish()
