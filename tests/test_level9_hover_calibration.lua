local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local sample = W.calibration()

local function pack(...)
    return { n = select("#", ...), v = { ... } }
end

for _, client in ipairs(W.BOTH) do
    test("level 9 W17 " .. client[1] .. ": hover frame, focus and region", function()
        W.final(function(ctx, st)
            local frame = CreateFrame("Frame", nil, UIParent)
            frame:SetSize(100, 40)
            frame:SetPoint("LEFT", UIParent, "LEFT", 200, 0)
            frame:SetFrameStrata("DIALOG")
            local region = frame:CreateTexture(nil, "BACKGROUND")
            region:SetAllPoints()
            local child = CreateFrame("Frame", nil, frame)
            child:SetSize(40, 20)
            child:SetPoint("LEFT", frame, "LEFT", 4, 0)
            child:EnableMouse(false)
            frame:EnableMouse(true)
            if frame.SetMouseClickEnabled then frame:SetMouseClickEnabled(false) end

            ctx.moveCursor(frame)
            local focus = pack(GetMouseFoci())
            local types, selfIsFocus = {}, false
            for i, widget in ipairs(focus.v[1]) do
                types[i] = { type = widget:GetObjectType() }
                if widget == frame then selfIsFocus = true end
            end
            local actual = {
                mouseFoci = { n = focus.n, list = types },
                mouseFocus = { missing = type(GetMouseFocus) ~= "function" },
                self = pack(frame:IsMouseOver()),
                region = pack(region:IsMouseOver()),
                selfOffsets = pack(frame:IsMouseOver(5, -5, -5, 5)),
                selfMotion = pack(frame:IsMouseMotionFocus()),
                childMotion = pack(child:IsMouseMotionFocus()),
                selfIsFocus = selfIsFocus,
                childMouseEnabled = pack(child:IsMouseEnabled()),
            }
            sample(st, "W17", function(reading)
                local expected = {}
                for key in pairs(actual) do expected[key] = reading.hover[key] end
                -- The samples omit pointer coordinates, so child rectangle overlap is ambiguous.
                T.same(actual, expected)
            end)
        end, client[2])
    end)
end

W.finish()
