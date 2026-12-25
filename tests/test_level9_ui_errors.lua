-- Errors must not disappear (#1154): an addon error inside a template or one of Blizzard's functions fails the test or is reported, an
-- error in Blizzard's own code names its place, and a Blizzard file that does not load is listed.
local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local Runner = dofile("tools/entry_runner.lua")

local function boom() error("ADDON-BUG") end
for _, entry in ipairs(W.BOTH) do
    local client = entry[1]
    local interface = client == "era" and "11509" or "16001"
    local function addon()
        return W.tmpTree({
            ["Zz/Zz.toc"] = "## Interface: " .. interface .. "\nZz.lua\nZz.xml\n",
            ["Zz/Zz.lua"] = [[
ZzMixin = {}
function ZzMixin:OnLoad() error("ADDON-BUG") end
function ZzBoom() error("ADDON-BUG") end
function ZzAssert() assert(false, "ADDON-BUG") end
function ZzCaller() error("ADDON-BUG", 2) end
function ZzNil() error() end
function ZzTable() error({}) end
function ZzRecurse() return 1 + ZzRecurse() end
function ZzCoroutine() coroutine.wrap(ZzBoom)() end
function ZzSame() error("SAME", 0) end
function ZzRejected() seterrorhandler(5) end
]],
            ["Zz/Zz.xml"] = '<Ui><Frame name="ZzTemplate" virtual="true" mixin="ZzMixin"><Scripts><OnLoad method="OnLoad"/></Scripts></Frame></Ui>',
        }) .. "/Zz/Zz.toc"
    end
    local toc
    local function run(level, source, fn, more)
        toc = toc or addon()
        local spec = { toc = toc, level = level, steps = { { hook = "test" } } }
        for k, v in pairs(more or {}) do spec[k] = v end
        return Runner.run(spec, { uiSource = source or false, hooks = { test = fn } })
    end
    local function text(r)
        local out = {}
        for _, s in ipairs(r.steps) do out[#out + 1] = tostring(s.detail) end
        for _, w in ipairs(r.warnings or {}) do out[#out + 1] = tostring(w) end
        return table.concat(out, "\n")
    end
    local function template() CreateFrame("Frame", nil, UIParent, "ZzTemplate") end

    for _, level in ipairs({ 8, 9 }) do
        test(client .. ": an error in an addon template's OnLoad is a warning at level " .. level, function()
            local r = run(level, nil, template)
            T.eq(r.ok, true)
            T.ok(text(r):find("ADDON-BUG", 1, true), text(r))
            T.eq(#(r.handledErrors or {}), level == 9 and 1 or 0)
        end)
    end
    test(client .. ": failOnError fails a level 9 test for that error", function()
        T.eq(run(9, nil, template, { failOnError = true }).ok, false)
    end)

    local source = H.uiSourceDir(client)
    if source then
        test(client .. ": an error in an addon template's OnLoad fails a level 10 test", function()
            local r = run(10, source, template)
            T.eq(r.ok, false)
            T.ok(text(r):find("ADDON-BUG", 1, true), text(r))
            T.eq(run(10, source, template, { failOnError = false }).ok, true)
        end)
        local cases = {
            ["list row"] = function(_, bad)
                local box = CreateFrame("Frame", nil, UIParent, "WowScrollBoxList")
                box:SetSize(100, 100); box:SetPoint("CENTER")
                local view = CreateScrollBoxListLinearView()
                view:SetElementExtent(20)
                view:SetElementInitializer("Button", bad)
                box:Init(view)
                local data = CreateDataProvider(); data:Insert({ id = 1 })
                box:SetDataProvider(data)
            end,
            ["list search"] = function(_, bad)
                local data = CreateDataProvider(); data:Insert({ id = 1 })
                data:FindElementDataByPredicate(bad)
            end,
            ["pool reset"] = function(_, bad)
                local pool = CreateFramePool("Frame", UIParent, nil, bad)
                pool:Release((pool:Acquire()))
            end,
            ["menu"] = function(_, bad) MenuUtil.CreateContextMenu(UIParent, bad) end,
            ["event callback"] = function(_, bad)
                EventRegistry:RegisterCallback("Zz.Test", bad, {})
                EventRegistry:TriggerEvent("Zz.Test")
            end,
            ["panel OnShow"] = function(_, bad)
                local f = CreateFrame("Frame", "ZzPanel", UIParent)
                f:Hide(); f:SetScript("OnShow", bad)
                ShowUIPanel(f)
            end,
            ["function hook"] = function(_, bad) hooksecurefunc("ToggleGameMenu", bad); ToggleGameMenu() end,
        }
        for _, raiser in ipairs({ "ZzCaller", "ZzNil", "ZzTable", "ZzRecurse", "ZzCoroutine", "ZzRejected" }) do
            test(client .. ": an addon " .. raiser .. " in a list row fails a level 10 test", function()
                T.eq(run(10, source, function(ctx) cases["list row"](ctx, _G[raiser]) end).ok, false)
            end)
        end
        test(client .. ": an addon error caught by a frame's CallMethod fails a level 10 test", function()
            local r = run(10, source, function()
                local f = CreateFrame("Frame", nil, UIParent, "SecureHandlerBaseTemplate")
                f.Zz = ZzBoom
                f:Execute([[ self:CallMethod("Zz") ]])
            end)
            T.eq(r.ok, false)
            T.ok(text(r):find("ADDON-BUG", 1, true), text(r))
        end)
        test(client .. ": an error in Blizzard's code is not the addon's, also with the text of an earlier addon error", function()
            local r = run(10, source, function()
                local quiet = geterrorhandler()
                pcall(securecallfunction, function() end)
                local stock = assert(loadstring("return function() error('SAME', 0) end", "@/x/Interface/AddOns/Blizzard_X/UI.lua"))()
                local before = seterrorhandler
                before(function() end)
                securecallfunction(function() error("SAME", 0) end)
                before(quiet)
                pcall(securecallfunction, stock)
            end)
            T.eq(r.ok, true, text(r))
            T.eq(#r.handledErrors, 1)
        end)
        test(client .. ": the failure names the addon's error, and no path of this machine", function()
            local r = run(10, source, function()
                local stock = assert(loadstring("return function() error('STOCK') end", "@/private/me/Interface/AddOns/Blizzard_X/UI.lua"))()
                pcall(securecallfunction, stock)
                pcall(securecallfunction, ZzBoom)
            end)
            T.eq(r.ok, false)
            T.ok(tostring(r.steps[#r.steps].detail):find("Interface/AddOns/Zz/Zz.lua:%d+: ADDON%-BUG"), text(r))
            T.eq(r.handledErrors[1].message, "Interface/AddOns/Blizzard_X/UI.lua:1: STOCK")
            T.eq(text(r):find("/private/me", 1, true), nil)
        end)
        test(client .. ": endless recursion in an addon template's OnLoad fails a level 10 test", function()
            T.eq(run(10, source, function()
                ZzMixin.OnLoad = function(self) return 1 + ZzMixin.OnLoad(self) end
                template()
            end).ok, false)
        end)
        local function stockCode(text) return assert(loadstring("return function(f) " .. text .. " end", "@/private/me/Interface/AddOns/Blizzard_X/UI.lua"))() end
        test(client .. ": an addon error that Blizzard's code passes on from a coroutine is the addon's", function()
            local r = run(10, source, function() pcall(securecallfunction, stockCode("coroutine.wrap(f)()"), ZzBoom) end)
            T.eq(r.ok, false)
            T.eq(text(r):find("/private/me", 1, true), nil)
        end)
        test(client .. ": a stock error without a position is not the addon's", function()
            local r = run(10, source, function() pcall(securecallfunction, stockCode("error('STOCK', 0)")) end)
            T.eq(r.ok, true, text(r))
        end)
        test(client .. ": two errors with one text and place are one entry, marked as the failure", function()
            local r = run(10, source, function()
                for _, f in ipairs({ stockCode("error('SAME', 0)"), ZzSame }) do pcall(securecallfunction, f) end
            end)
            T.eq(r.ok, false)
            local marked = 0
            for _, e in ipairs(r.handledErrors) do if e.failedTest then marked = marked + 1 end end
            T.eq(marked, 1)
        end)
        test(client .. ": secureexecuterange runs the other pairs after an error, then the test sees it", function()
            local ran = 0
            local r = run(10, source, function()
                secureexecuterange({ 1, 2, 3 }, function(_, v) ran = ran + 1; if v == 1 then ZzBoom() end end)
            end)
            T.eq(r.ok, false)
            T.eq(ran, 3)
        end)
        for name, body in pairs(cases) do
            for _, raiser in ipairs({ "ZzBoom", "ZzAssert" }) do
                test(client .. ": an addon " .. raiser .. " in a " .. name .. " fails a level 10 test", function()
                    local r = run(10, source, function(ctx) body(ctx, _G[raiser]) end)
                    T.eq(r.ok, false)
                    T.ok(text(r):find("ADDON-BUG", 1, true), text(r))
                end)
            end
        end
        test(client .. ": an error in Blizzard's own code names its file and line, not the addon", function()
            local dir = W.tmpTree({
                ["Interface/AddOns/Blizzard_SharedXMLBase/Blizzard_SharedXMLBase.toc"] = "",
                ["Interface/AddOns/Blizzard_Channels/Blizzard_Channels.toc"] = "Panel.lua\n",
                ["Interface/AddOns/Blizzard_Channels/Panel.lua"] = "function AddonList_HasAnyChanged()\n    error('private text')\nend\n",
                ["Zz/Zz.toc"] = "## Interface: " .. interface .. "\nZz.lua\n",
                ["Zz/Zz.lua"] = "assert(select('#', AddonList_HasAnyChanged()) == 0)\n",
            })
            local r = Runner.run({ toc = dir .. "/Zz/Zz.toc", level = 9, steps = { { hook = "test" } } },
                { uiSource = dir, hooks = { test = function() end } })
            T.ok(r.ok, text(r))
            T.same(r.emptyCalls, { { name = "AddonList_HasAnyChanged", count = 1, uiSourceError = true,
                at = "Interface/AddOns/Blizzard_Channels/Panel.lua:2" } })
        end)
        test(client .. ": the Blizzard files that do not load are listed and the list does not grow", function()
            local r = run(10, source, function() end)
            local want = { "Blizzard_EditMode/Shared/EditModePresetLayoutsManager.lua", "Blizzard_EditMode/Shared/EditModeSettingDisplayInfo.lua" }
            if client == "forever" then want[3] = "Blizzard_FrameXMLBase/Mainline/IconDataProviderOverrides.lua" end
            T.same(r.uiSourceNotLoaded, want)
        end)
    end
end
finish()
