-- The /ct commands and the windows that they open, through the chat box.
local ct = ...

local function chat()
    local lines, add = {}, ChatFrame1.AddMessage
    ChatFrame1.AddMessage = function(frame, text, ...)
        lines[#lines + 1] = (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("^%[CheckThat%]:?%s*", ""))
        return add(frame, text, ...)
    end
    return function(ctx, command)
        for i = #lines, 1, -1 do lines[i] = nil end
        ctx.slash(command)
        ctx.advance(.5)
        return table.concat(lines, "\n")
    end
end
local function press(title, top)
    for _, frame in ipairs({ (top or UIParent):GetChildren() }) do
        if frame:IsVisible() then
            if frame:GetObjectType() == "Button" then
                for _, region in ipairs({ frame:GetRegions() }) do
                    if region:GetObjectType() == "FontString" and region:GetText() == title then frame:Click() return true end
                end
            end
            if press(title, frame) then return true end
        end
    end
end

ct.test("help, settings and wrong input", function(ctx)
    local say = chat()
    local help = say(ctx, "/ct help")
    ctx.eq(select(2, help:gsub("\n", "\n")) + 1, 17, "lines of help")
    ctx.eq(help:match("^[^\n]+"), "/ct  Open or close the checklist.", "first line")
    ctx.eq(say(ctx, "/ct nothing"), "Unknown command. Type /ct help.", "unknown command")
    ctx.eq(say(ctx, "/ct settings nothing"), "Unknown page. Pages: home, plans, appearance, advanced, profiles, about.", "unknown page")
    ctx.eq(say(ctx, "/ct get"), "card.scale = 100\ncard.background-opacity = 100\ncard.text-opacity = 100\ncard.locked = off\ncard.sound = on", "all settings")
    ctx.eq(say(ctx, "/ct set card.scale 80"), "card.scale = 80", "a change")
    ctx.eq(say(ctx, "/ct set card.scale 500"), "Wrong value. card.scale accepts a whole number from 25 to 250.", "a wrong number")
    ctx.eq(say(ctx, "/ct set card.locked 2"), "Wrong value. card.locked accepts on or off.", "a wrong word")
    ctx.eq(say(ctx, "/ct get card.scale"), "card.scale = 80", "the change stays")
    ctx.eq(say(ctx, "/ct get nothing"), "Unknown setting. Type /ct get.", "unknown setting")
end)

ct.test("clearing the recording asks, and keeps runs", function(ctx)
    local say = chat()
    ctx.eq(say(ctx, "/ct debug on"), "Debug recording is on. Type /ct log to see the report.", "recording on")
    assert(ctx.ns.App.ImportPlan(ctx.ns.BuiltIn.selftest))
    local run = assert(ctx.ns.App.Start("CheckThat"))
    ctx.ok(#ctx.ns.Log.Entries() > 0, "something is recorded")
    ctx.eq(say(ctx, "/ct log clear"), "", "the question answers nothing")
    ctx.ok(press("Cancel"), "Cancel")
    ctx.ok(#ctx.ns.Log.Entries() > 0, "Cancel keeps the recording")
    say(ctx, "/ct log clear")
    local before = #ctx.ns.Log.Entries()
    ctx.ok(press("Clear recording"), "Clear recording")
    ctx.ok(#ctx.ns.Log.Entries() < before, "the recording is gone")
    ctx.eq(ctx.ns.App.Current().runId, run.runId, "the run stays")
    ctx.eq(say(ctx, "/ct debug off"), "Debug recording is off.", "recording off")
end)

ct.test("ending a run names the action on the button", function(ctx)
    assert(ctx.ns.App.ImportPlan(ctx.ns.BuiltIn.selftest))
    local run = assert(ctx.ns.App.Start("CheckThat"))
    ctx.slash("/ct end")
    ctx.ok(not press("Yes"), "no vague button")
    ctx.ok(press("End run"), "End run")
    ctx.ok(ctx.ns.App.db.runs[run.runId].endedAt, "the run ended")
end)

-- A text that only this page or tab shows. where() names every place whose text is on the screen, so a page that stays open is seen, too.
local PLACES = {
    { "home", "Open checklist" }, { "plans", "Imported plans" }, { "profiles", "Choose a profile" },
    { "appearance: Theme", "Use its own theme" }, { "appearance: Card", "Lock position" }, { "appearance: Sound", "Play result sounds" },
    { "advanced: Runs & macro", "Stored runs" }, { "advanced: Self-check", "Run addon self-checks after login" }, { "advanced: Debug", "Show debug report" },
    { "about: About", "Getting started" }, { "about: CLI", "Find the right command" },
}
local function where()
    local texts, found = {}, {}
    local function read(frame)
        if not frame:IsVisible() then return end
        for _, region in ipairs({ frame:GetRegions() }) do
            if region:GetObjectType() == "FontString" and region:IsVisible() then texts[region:GetText() or ""] = true end
        end
        for _, child in ipairs({ frame:GetChildren() }) do read(child) end
    end
    read(UIParent)
    for _, place in ipairs(PLACES) do if texts[place[2]] then found[#found + 1] = place[1] end end
    return table.concat(found, " + ")
end

ct.test("every settings page and tab opens", function(ctx)
    for _, page in ipairs({ "home", "plans", "appearance", "advanced", "profiles", "about" }) do
        local tabs = ({ appearance = { "Theme", "Card", "Sound" }, advanced = { "Runs & macro", "Self-check", "Debug" }, about = { "About", "CLI" } })[page] or {}
        ctx.slash("/ct settings " .. page)
        ctx.advance(.5)
        ctx.ok(ctx.ns.Options.IsOpen(), page)
        ctx.eq(where(), tabs[1] and page .. ": " .. tabs[1] or page, "the page after /ct settings " .. page)
        for _, tab in ipairs(tabs) do
            ctx.ok(press(tab), page .. ": " .. tab)
            ctx.advance(.3)
            ctx.eq(where(), page .. ": " .. tab, "the tab after a click on " .. tab)
        end
    end
end)

ct.test("the Card tab changes the card, and Default look brings the defaults back", function(ctx)
    ctx.slash("/ct set card.scale 150")
    ctx.slash("/ct set card.text-opacity 50")
    ctx.slash("/ct settings appearance")
    ctx.advance(.5)
    ctx.ok(press("Card"), "Card tab")
    ctx.advance(.3)
    ctx.ok(press("Show sample"), "Show sample")
    ctx.ok(CheckThatCard:IsVisible(), "the card shows")
    ctx.ok(press("Default look"), "Default look")
    ctx.eq(ctx.ns.Settings.Value("card.scale") .. " " .. ctx.ns.Settings.Value("card.text-opacity"), "100 100", "defaults")
end)
