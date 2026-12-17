local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local ok, J = W.ok, W.J

test("Forever creates a hidden, named frame with its requested parent, ID and templates", function()
    T.eq(ok(9, function()
        local parent = CreateFrame("Frame", "FrameOptionsParent", UIParent)
        local frame = CreateFrameWithOptions({
            frameType = "Button", name = "$parentChild", parent = parent, id = 21, hidden = true,
            inherits = { "BackdropTemplate", "SecureActionButtonTemplate" },
        })
        frame:SetBackdrop({ bgFile = "test" })
        local shown = frame:IsShown()
        frame:Show()
        local anonymous = CreateFrameWithOptions({ frameType = "Frame", inherits = {} })
        return J(frame:GetObjectType(), frame:GetParent() == parent, FrameOptionsParentChild == frame, frame:GetID(),
            frame:GetBackdrop().bgFile, shown, frame:IsShown(), anonymous:IsShown())
    end, W.FOREVER), "returned [Button|true|true|21|test|false|true|true]")
    T.eq(ok(9, function() return type(CreateFrameWithOptions) end, W.ERA), "returned [nil]")
end)

test("Forever rejects invalid frame options and preserves existing frame protection", function()
    T.eq(ok(9, function(ctx)
        local function accepted(options) return (pcall(CreateFrameWithOptions, options)) end
        local invalid = {
            "Frame", {}, { frameType = "FakeFrame" }, { frameType = "Texture" },
            { frameType = "Frame", parent = {} }, { frameType = "Frame", parent = "UIParent" },
            { frameType = "Frame", id = math.huge }, { frameType = "Frame", hidden = 1 },
            { frameType = "Frame", name = 1 }, { frameType = "Frame", inherits = "BackdropTemplate" },
            { frameType = "Frame", inherits = { [2] = "BackdropTemplate" } },
            { frameType = "Frame", inherits = { "BackdropTemplate,SecureActionButtonTemplate" } },
            { frameType = "Frame", name = "BadFrameOptions", forbidden = true },
            { frameType = "Frame", name = "BadFrameOptions", inherits = { "privateauratemplate" } },
        }
        local passed = 0
        for _, options in ipairs(invalid) do if accepted(options) then passed = passed + 1 end end
        local secure = CreateFrameWithOptions({ frameType = "Button", inherits = { "secureactionbuttontemplate" },
            protected = false })
        ctx.combat(true)
        local changed = pcall(secure.SetAttribute, secure, "type", "macro")
        ctx.combat(false)
        return J(passed, BadFrameOptions == nil, changed, secure:GetAttribute("type"))
    end, W.FOREVER), "returned [0|true|false|nil]")
end)

finish()
