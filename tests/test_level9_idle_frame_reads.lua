local _, test, T, finish, H = dofile("tests/harness.lua")()

for _, client in ipairs({ "era", "forever" }) do
    test(client .. " replays idle frame reads only in the captured context", function()
        T.finally(H.snapshot())
        local st = H.stubClient({ client = assert(H.clientSurface(client, ".")), widgets = true, gameData = true,
            level8 = true, level9 = true })
        local frame, button = CreateFrame("Frame"), CreateFrame("Button")
        local defaults = {}
        st.onDefault = function(name) defaults[#defaults + 1] = name end
        local class = client == "era" and "measured" or "modeled"
        T.eq(H.memberClass(st.frames, "GetRaisedFrameLevel"), class)
        T.eq(H.memberClass(st.frames, "IsPreventingSecretValues"), class)
        T.eq(frame:GetRaisedFrameLevel(), 0)
        T.eq(frame:IsPreventingSecretValues(), false)
        T.same(defaults, {})
        local host = CreateFrame("Frame", nil, UIParent)
        T.eq(host:GetRaisedFrameLevel(), 0)
        T.eq(host:CreateTexture():IsPreventingSecretValues(), false)
        T.eq(CreateFrame("Button", nil, UIParent):GetRaisedFrameLevel(), 0)
        T.same(defaults, {})
        local restricted = CreateFrame("Frame")
        if restricted.AddAccessRestrictions then restricted:AddAccessRestrictions(4) else restricted:SetParent(frame) end
        restricted:IsPreventingSecretValues()
        button:IsPreventingSecretValues()
        frame:Raise()
        frame:GetRaisedFrameLevel()
        frame:SetForbidden(true)
        frame:IsPreventingSecretValues()
        T.same(defaults, { "widgetMethods.IsPreventingSecretValues", "widgetMethods.IsPreventingSecretValues",
            "widgetMethods.GetRaisedFrameLevel",
            "widgetMethods.IsPreventingSecretValues" })
    end)
end
test("W23 readings do not transfer to another build", function()
    local frames = { l9 = true, surface = { client = "era", build = "1.60.1.71346" },
        returns = { GetRaisedFrameLevel = {}, IsPreventingSecretValues = {} } }
    T.eq(H.memberClass(frames, "GetRaisedFrameLevel"), "defaulted")
    T.eq(H.memberClass(frames, "IsPreventingSecretValues"), "defaulted")
end)
finish()
