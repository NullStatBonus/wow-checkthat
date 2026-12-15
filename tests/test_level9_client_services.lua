local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

W.both("reincarnation passes a character snapshot between dialogs without logging out", function()
    local r = C_Reincarnation
    local idle = r.IsReincarnating()
    r.StartReincarnation("Player-1-2", "Hero", "Mage", 42)
    local active = W.J(r.IsReincarnating(), r.GetReincarnatingCharacter())
    r.StopReincarnation()
    return W.J(idle, active, r.IsReincarnating(), select("#", r.GetReincarnatingCharacter()))
end, "returned [false|true|Player-1-2|Hero|Mage|42|false|0]")

W.both("account export requires enablement and consumes an explicit result once", function(ctx)
    local a, e = C_AccountServices, Enum.AccountExportResult
    local events = W.watch("ACCOUNT_SAVE_RESULT")
    local ok, reason = a.SaveAccountData()
    local disabled = W.J(ok, reason == e.Unavailable)
    ctx.state({account={save={enabled=true}}})
    local started = a.SaveAccountData()
    local again, busy = a.SaveAccountData()
    local running = W.J(started, a.IsAccountSaveInProgress(), again, busy == e.AlreadyInProgress)
    T.raises(function() ctx.state({account={save={result=e.Success}}}) end, "output")
    local done = {account={save={enabled=true, result=e.Success, outputFolderPath="out", outputFilePath="out/result"}}}
    ctx.state(done)
    ctx.state(done)
    local finished = W.J(a.IsAccountSaveInProgress(), #events, events[1])
    a.SaveAccountData()
    ctx.state({account={save={result=e.TimedOut}}})
    return W.J(disabled, running, finished, events[2])
end, "returned [false|true|true|true|false|true|false|1|ACCOUNT_SAVE_RESULT|0|out|out/result|ACCOUNT_SAVE_RESULT|4|nil|nil]")

test("Forever name links preserve the realm and return only one value", function()
    T.eq(W.ok(9, function()
        local replace = C_NameUtil.ReplaceSurnameSeparatorWithLinkSeparator
        return W.J(replace("Hero"), replace("Hero-Realm"), replace("Hero Light-Realm"))
    end, W.FOREVER), "returned [Hero|Hero-Realm|Hero-Light-Realm]")
end)

test("Forever sort keys preserve bytes by locale, text and strength", function()
    T.eq(W.ok(9, function(ctx)
        local i, primary = C_Intl, Enum.CollationStrength.Primary
        local ctxLocale = i.CreateLocaleContext("de_DE")
        ctx.state({locale={intl="en_US", sortKeys={
            en_US = { [primary] = { Hero = "\1\255" } },
            de_DE = { [primary] = { Hero = "B", Scout = "A" } },
        }}})
        local key = i.GetSortKey("Hero", primary)
        local german = ctxLocale:GetSortKey("Hero", primary)
        local order = ctxLocale:CompareStrings("Hero", "Scout", primary)
        ctxLocale:SetLocale("en_US")
        T.raises(function() ctx.state({locale={sortKeys={en_US={[primary]={ Hero="a\0" }}}}}) end, "sortKeys")
        return W.J(key:byte(1), key:byte(2), german, order, ctxLocale:GetSortKey("Hero", primary)==key,
            i.GetSortKey("Hero", Enum.CollationStrength.Secondary)==nil)
    end, W.FOREVER), "returned [1|255|B|1|true|true]")
end)

W.finish()
