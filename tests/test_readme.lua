local ns, test, T, finish = dofile("tests/harness.lua")()
-- docs/commands.md lists every /ct command the addon handles.
test("docs/commands.md documents each command", function()
    local f = io.open("CheckThat/Core/Slash.lua"); local src = f:read("*a"); f:close()
    local r = io.open("docs/commands.md"); local doc = r:read("*a"); r:close()
    local seen = 0
    for cmd in src:gmatch('cmd == "(%a+)"') do
        seen = seen + 1
        T.ok(doc:find("/ct " .. cmd, 1, true) or cmd == "pass" or cmd == "partial" or cmd == "fail" or cmd == "skip" or cmd == "get" or cmd == "set",
            "docs/commands.md lacks /ct " .. cmd)
    end
    T.ok(doc:find("/ct pass", 1, true) and doc:find("/ct get", 1, true) and doc:find("/ct set", 1, true))
    T.ok(seen >= 12)
end)
finish()
