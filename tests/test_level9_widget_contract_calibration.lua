local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local sample, readers = W.calibration(), W.probeReaders("UI")

-- Replay CTProbe's own zero-argument calls. Its compact encoding distinguishes
-- no results from a single nil. Error text varies with the client and caller.
local function raised(value)
    return type(value) == "table" and type(value.err) == "string" and value.err ~= ""
end
local function outcome(value)
    if raised(value) then return { raised = true } end
    return value
end

-- Native dimensions and alpha use single precision. Keep tuple shape and nil markers exact.
local function compare(actual, expected, path)
    actual, expected = outcome(actual), outcome(expected)
    if type(expected) == "number" and type(actual) == "number" then
        T.ok(math.abs(actual - expected) <= math.abs(expected) * 2^-23, path)
    elseif type(expected) == "table" and type(actual) == "table" then
        for k, v in pairs(expected) do compare(actual[k], v, path .. "." .. k) end
        for k in pairs(actual) do T.ok(expected[k] ~= nil, path .. "." .. k) end
    else
        T.same(actual, expected, path)
    end
end

-- Locations, generated names and scale depend on the host. HTML height still needs matching context (#899).
local contextual = { GetSourceLocation = true, GetDebugName = true }
local unresolved = {
    SimpleHTML = { GetContentHeight = true },
}

W.both("bare Lua font strings reject text only at level 9", function()
    local label = UIParent:CreateFontString()
    local ok = pcall(label.SetText, label, "probe")
    return ok, label:GetText()
end, "returned [false, nil]", "returned [true, probe]")

for _, client in ipairs(W.BOTH) do
    test(client[1] .. " pushed text offsets honor XML and later writes", function()
        local X = dofile("tests/fake_xml.lua")
        local def = X.items(X.parse([[<Ui><Button name="OffsetButton" virtual="true">
            <PushedTextOffset x="0" y="-4"/></Button></Ui>]]), nil, true)[1].def
        W.withState(9, function(_, st)
            st.frames.addonTemplates.OffsetButton = def
            local button = CreateFrame("Button", nil, UIParent, "OffsetButton")
            T.same({ button:GetPushedTextOffset() }, { 0, -4 })
            button:SetPushedTextOffset(2, 0)
            T.same({ button:GetPushedTextOffset() }, { 2, 0 })
        end, client[2])
    end)
    test(client[1] .. " W23 fresh font references and explicit assignments", function()
        W.withState(9, function()
            local font = CreateFont()
            font:SetFont("Fonts\\FRIZQT__.TTF", 16, "OUTLINE")
            local host = CreateFrame("Frame")
            local bare = host:CreateFontString()
            T.eq(bare:GetLineHeight(), 0)
            T.eq(select("#", bare:GetFont()), 3)
            T.eq(bare:GetFont(), nil)
            T.eq(bare:GetFontHeight(), (select(2, bare:GetFont())))
            T.raises(function() bare:SetText("probe") end, "Font not set")
            T.eq(bare:GetText(), nil)
            bare:SetFont("Fonts\\FRIZQT__.TTF", 14, "")
            T.eq(bare:GetFontHeight(), 14)
            T.eq(bare:GetLineHeight(), 14)
            bare:SetText("direct")
            T.eq(bare:GetText(), "direct")
            local assigned = host:CreateFontString()
            assigned:SetFontObject(font)
            assigned:SetText("object")
            T.eq(assigned:GetText(), "object")
            local styled = host:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            styled:SetText("template")
            T.eq(styled:GetText(), "template")
            T.eq(styled:GetFontObject(), GameFontNormal)
            for _, kind in ipairs({ "Button", "CheckButton" }) do
                local button = CreateFrame(kind)
                button:SetPushedTextOffset(3, -1)
                T.same({ button:GetPushedTextOffset() }, { 3, -1 })
                local label = button:CreateFontString()
                for _, key in ipairs({ "FontString", "NormalFontObject", "HighlightFontObject", "DisabledFontObject" }) do
                    local get, set = button["Get" .. key], button["Set" .. key]
                    T.eq(select("#", get(button)), 1)
                    T.eq(get(button), nil, kind .. "." .. key)
                    local value = key == "FontString" and label or font
                    set(button, value)
                    T.eq(get(button), value)
                end
            end
            for _, kind in ipairs({ "EditBox", "MessageFrame" }) do
                local widget = CreateFrame(kind)
                T.eq(select("#", widget:GetFont()), 3)
                T.same({ widget:GetFont() }, { nil, 0, "" })
                T.ok(widget:GetFontObject())
                T.same({ widget:GetFont() }, { nil, 0, "" })
                widget:SetFontObject(font)
                T.same({ widget:GetFont() }, { font:GetFont() })
                widget:SetFont("custom.ttf", 14)
                T.same({ widget:GetFont() }, { "custom.ttf", 14, "" })
            end
        end, client[2], nil, H.uiSourceDir(client[1]))
    end)
    test(client[1] .. " W23 widget getters and recorded setter transitions", function()
        W.withRealData()
        W.final(function(ctx, st)
            local expected, observed = sample(st, "W23").types
            -- Frame is the scale reference for the other 13 widgets. W23 did not sample UIParent separately.
            local full = expected.Frame.methodCount ~= nil
            if full then
                local scale = expected.Frame.getters.GetEffectiveScale
                T.ok(type(scale) == "number" and scale > 0 and scale < math.huge)
                UIParent:SetScale(scale)
            end
            readers()("W23", function(result) observed = result.types end)
            ctx.advance(1)
            local checks, verified, recorded = 0, 0, 0
            for kind, row in pairs(expected) do
                local actual = observed[kind].getters
                if full then
                    -- Probe line numbers move between revisions. Require the same source file and a real line.
                    for _, source in ipairs({ row.getters, actual }) do
                        local path = source.GetSourceLocation
                        T.ok(type(path) == "string" and path:match("/CTProbe/GapsUI%.lua:[1-9]%d*$"), kind .. ".GetSourceLocation")
                    end
                end
                for name, reading in pairs(row.setters or {}) do
                    recorded = recorded + 1
                    local path = kind .. "." .. name
                    local got = assert(observed[kind].setters[name], path)
                    T.ok(reading.before ~= nil and reading.after ~= nil, path)
                    T.ok(reading.err == false or type(reading.err) == "string" and reading.err ~= "", path)
                    if reading.cursorAfter ~= nil then
                        T.eq(got.cursorAfter, reading.cursorAfter, path .. ".cursorAfter")
                    end
                    -- #899: compare the supported parts without counting a full transition.
                    if kind == "EditBox" and name == "SetCursorPosition" then
                        T.eq(reading.before, 0, path .. ".before")
                        T.eq(got.err, reading.err, path .. ".err")
                        compare(got.after, reading.after, path .. ".after")
                    else
                        compare(got.before, reading.before, path .. ".before")
                        if reading.err then
                            T.ok(type(got.err) == "string" and got.err ~= "", path .. ".err")
                        else
                            T.eq(got.err, false, path .. ".err")
                        end
                        compare(got.after, reading.after, path .. ".after")
                        verified = verified + 1
                    end
                end
                for name, value in pairs(row.getters) do
                    if not contextual[name] and not (kind == "Frame" and name == "GetEffectiveScale")
                            and not (unresolved[kind] and unresolved[kind][name]) then
                        compare(actual[name], value, kind .. "." .. name)
                        checks = checks + 1
                    end
                end
            end
            -- Focused captures deliberately contain getters only.
            if recorded > 0 or expected.Frame.methodCount then
                T.eq(recorded, 266)
                T.eq(verified, 265)
                T.eq(checks, client[1] == "era" and 1338 or 1508)
            else
                T.eq(checks, client[1] == "era" and 201 or 215)
            end
        end, client[2])
    end)
end

W.finish()
