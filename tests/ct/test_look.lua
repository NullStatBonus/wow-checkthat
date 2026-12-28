-- The theme and the look of the card: what a new player gets, and what a player from before the themes keeps.
local ct = ...

local function look(ctx)
    local p, themes = ctx.ns.addon.db.profile, ctx.ns.Settings.Themes()
    return ("%s %d %d %d"):format(themes.Selected(), p.card.scale, p.card.backgroundOpacity, p.card.textOpacity)
end
-- The game gives no color of a flat texture back, so note what each texture gets.
local painted = setmetatable({}, { __mode = "k" })
local function watch()
    local methods = getmetatable(UIParent:CreateTexture()).__index
    local paint = methods.SetColorTexture
    methods.SetColorTexture = function(texture, r, g, b, a) painted[texture] = { r, g, b } return paint(texture, r, g, b, a) end
end
local function fill()
    local texture = CheckThatCard.paint.fill
    local c = assert(painted[texture], "the card was painted before the test watched")
    return ("%.3f %.3f %.3f %.2f"):format(c[1], c[2], c[3], texture:GetAlpha())
end
local function start(ctx)
    local addon = assert(ctx.ns.App.ImportPlan(ctx.ns.BuiltIn.selftest))
    ctx.ns.App.db.ui.pendingStart = "CheckThat"
    return addon, assert(ctx.ns.App.Start("CheckThat"))
end

ct.test("a new player starts with Classic at 100 percent", function(ctx)
    watch()
    ctx.eq(look(ctx), "classic 100 100 100", "look of a new player")
    ctx.slash("/ct")
    ctx.eq(fill(), "0.055 0.059 0.067 1.00", "card background")
    ctx.reload()
    ctx.eq(look(ctx), "classic 100 100 100", "look after a reload")
end)

ct.test("a player from 1.8.1 keeps the black card, also when the profile saved nothing", {
    -- AceDB leaves out values that equal the defaults, so an unchanged profile is only a name.
    savedVariables = { CheckThatDB = { profileKeys = { ["Other - Realm"] = "Default" }, global = { runLimit = 7 } } },
}, function(ctx)
    watch()
    ctx.eq(look(ctx), "checkthat-black 100 90 100", "look after the update")
    ctx.slash("/ct")
    ctx.eq(fill(), "0.000 0.000 0.000 0.90", "card background")
    ctx.reload()
    ctx.eq(look(ctx), "checkthat-black 100 90 100", "look after a reload")
    ctx.eq(ctx.ns.App.RunLimit(), 7, "another saved value")
end)

ct.test("saved size and opacity stay, and each old profile keeps its own", {
    savedVariables = { CheckThatDB = {
        profileKeys = { ["Other - Realm"] = "Default", ["Alt - Realm"] = "Raid" },
        profiles = { Default = { card = { scale = 120, backgroundOpacity = 40, textOpacity = 80, locked = true, pos = { "CENTER", "CENTER", 5, 6 } } },
            Raid = { debug = true } },
    } },
}, function(ctx)
    ctx.eq(look(ctx), "checkthat-black 120 40 80", "look of the changed profile")
    ctx.eq(ctx.ns.addon.db.profile.card.locked, true, "lock")
    ctx.eq(ctx.ns.addon.db.profile.card.pos[3], 5, "place")
    ctx.ns.addon.db:SetProfile("Raid")
    ctx.advance(1)
    ctx.eq(look(ctx), "checkthat-black 100 90 100", "look of the second old profile")
    ctx.ns.addon.db:SetProfile("New one")
    ctx.advance(1)
    ctx.eq(look(ctx), "classic 100 100 100", "a new profile starts like a new player")
end)

ct.test("a reset gives the look of a new player and stays after a reload", {
    savedVariables = { CheckThatDB = { profileKeys = { ["Other - Realm"] = "Default" }, profiles = { Default = { card = { scale = 150 } } } } },
}, function(ctx)
    ctx.eq(look(ctx), "checkthat-black 150 90 100", "before the reset")
    ctx.ns.addon.db:ResetProfile()
    ctx.advance(1)
    ctx.eq(look(ctx), "classic 100 100 100", "after the reset")
    ctx.reload()
    ctx.eq(look(ctx), "classic 100 100 100", "after a reload")
end)

ct.test("plans, saved runs and the open step survive the update", function(ctx)
    start(ctx)
    ctx.ns.App.Verdict("pass")
    local run, _, step = ctx.ns.App.Current()
    local id, at, plans = run.runId, step.id, ctx.ns.App.db.plans.CheckThat.digest
    -- The same file as 1.8.1 wrote it.
    CheckThatDB.global.lookRev = nil
    ctx.ns.addon.db.profile.theme = nil
    ctx.reload()
    ctx.advance(1)
    local after, _, now = ctx.ns.App.Current()
    ctx.eq(after.runId, id, "open run")
    ctx.eq(now.id, at, "open step")
    ctx.eq(ctx.ns.App.db.plans.CheckThat.digest, plans, "imported plan")
    ctx.eq(look(ctx), "checkthat-black 100 90 100", "look")
    ctx.ok(CheckThatCard:IsVisible(), "the card opens again for the open run")
end)

ct.test("a theme colors the open card, and the card keeps its own size and opacity", function(ctx)
    watch()
    start(ctx)
    ctx.slash("/ct")
    if not CheckThatCard:IsVisible() then ctx.slash("/ct") end
    ctx.slash("/ct set card.background-opacity 60")
    ctx.slash("/ct set card.scale 120")
    local before = { CheckThatCard.title:GetTextColor() }
    ctx.ok(ctx.ns.Settings.Themes().Select("frostguard"), "choose Frostguard")
    ctx.advance(1)
    ctx.eq(fill(), "0.180 0.204 0.251 0.60", "card background")
    local after = { CheckThatCard.title:GetTextColor() }
    ctx.ok(math.abs(before[1] - after[1]) > .05, "the text follows the theme")
    ctx.ns.Settings.Themes().SetLook({ scale = 1.5, opacity = .5 })
    ctx.advance(1)
    ctx.eq(("%.2f"):format(CheckThatCard:GetScale()), "1.20", "size of the card")
    ctx.eq(fill(), "0.180 0.204 0.251 0.60", "opacity of the card")
end)

ct.test("Categories follows the size when the card was never opened", function(ctx)
    assert(ctx.ns.App.ImportPlan(ctx.ns.BuiltIn.selftest))
    ctx.slash("/ct tracker")
    ctx.eq(CheckThatCard, nil, "no card yet")
    ctx.slash("/ct set card.scale 150")
    ctx.eq(("%.2f"):format(ctx.ns.Tracker.window.frame:GetScale()), "1.50", "size of Categories")
end)
