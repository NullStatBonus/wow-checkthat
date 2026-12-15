local _, test, T, finish, H = dofile("tests/harness.lua")()

for _, client in ipairs({"era", "forever"}) do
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
        T.eq(st.installedFrom["SlashCmdList.TABLEINSPECT"], nil)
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
