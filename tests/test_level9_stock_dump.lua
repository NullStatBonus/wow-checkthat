local _, test, T, finish, H = dofile("tests/harness.lua")()

for _, client in ipairs({"era", "forever"}) do
    test(client .. " stock debug commands keep guards and never evaluate text", function()
        local source = H.uiSourceDir(client)
        T.finally(H.snapshot())
        local st = H.stubClient({ client = H.clientSurface(client, "."), widgets = true,
            gameData = true, level8 = true, level9 = true, uiSource = source })
        if not source then
            T.eq(SlashCmdList.SCRIPT, st.generated["SlashCmdList.SCRIPT"])
            T.eq(SlashCmdList.TABLEINSPECT, st.generated["SlashCmdList.TABLEINSPECT"])
            return
        end
        st.onUIFailure = function(path) error("source call failed: " .. path, 0) end
        local warnings, invoked = {}, false
        local function trap() invoked = true end
        local data = setmetatable({ nested = {} }, { __index = trap })
        T.finally(H.stub(_G, "TestInspectData", data))
        T.finally(H.stub(_G, "TestInspectCall", trap))
        T.finally(H.stub(_G, "StaticPopup_Show", function(key) warnings[#warnings+1] = key end))
        T.finally(H.stub(_G, "RunScript", trap))
        T.finally(H.stub(_G, "DisplayTableInspectorWindow", trap))
        local state = st.character.state()
        local script, inspect = SlashCmdList.SCRIPT, SlashCmdList.TABLEINSPECT
        script("TestInspectCall()")
        inspect("TestInspectData.nested")
        T.same(warnings, { "DANGEROUS_SCRIPTS_WARNING", "DANGEROUS_SCRIPTS_WARNING" })
        SetAllowDangerousScripts(true)
        st.capi.set({ flags = { scriptsDisallowedForBeta = true } })
        script("TestInspectCall()")
        inspect("TestInspectData.nested")
        T.eq(state.scriptRequest, nil)
        T.eq(state.tableInspectRequest, nil)
        st.capi.set({ flags = {} })
        script("TestInspectCall()")
        T.eq(state.scriptRequest, "TestInspectCall()")
        local unsupported = 0
        st.onEmpty = function(name)
            if name == "SlashCmdList.TABLEINSPECT" then unsupported = unsupported + 1 end
        end
        inspect("")
        inspect("TestInspectCall()")
        inspect("TestInspectData.missing")
        inspect("TestInspectData..nested")
        T.eq(unsupported, 4)
        T.eq(state.tableInspectRequest, nil)
        inspect("TestInspectData.nested")
        T.eq(state.tableInspectRequest, "TestInspectData.nested")
        T.eq(st.character.forReload().tableInspectRequest, nil)
        T.eq(invoked, false)
    end)

    test(client .. " routes the stock dump command only through the safe formatter", function()
        local source = H.uiSourceDir(client)
        if not source then return end
        T.finally(H.snapshot())
        local st = H.stubClient({
            client = assert(H.clientSurface(client, ".")),
            widgets = true, gameData = true, level8 = true, level9 = true, uiSource = source,
        })
        st.onUIFailure = function(path) error("source call failed: " .. path, 0) end
        T.eq(st.installedFrom["SlashCmdList.DUMP"], "blizzard-ui")
        local warning, invoked, replaced = nil, false, false
        T.finally(H.stub(_G, "StaticPopup_Show", function(name) warning = name end))
        T.finally(H.stub(_G, "TestDumpData", { value = 43 }))
        T.finally(H.stub(_G, "TestDumpFunction", function() invoked = true end))
        T.finally(H.stub(_G, "DevTools_DumpCommand", function() replaced = true end))
        local lines = {}
        DevTools_AddMessageHandler(function(text) lines[#lines + 1] = text end)
        SlashCmdList.DUMP("TestDumpData.value")
        T.eq(warning, "DANGEROUS_SCRIPTS_WARNING")
        T.eq(#lines, 0)
        SetAllowDangerousScripts(true)
        SlashCmdList.DUMP("TestDumpData.value")
        T.eq(lines[1], "Dump: value=TestDumpData.value")
        T.ok(lines[2]:find("43", 1, true))
        SlashCmdList.DUMP("TestDumpFunction()")
        T.eq(invoked, false)
        T.eq(replaced, false)
        T.eq(lines[#lines], "Dump: ERROR: unsupported offline expression")
    end)
end

finish()
