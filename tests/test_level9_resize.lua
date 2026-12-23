local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

for _, entry in ipairs(W.BOTH) do
    local client, toc = unpack(entry)
    test(client .. " ordinary frame and button size changes deliver script and hooks once", function()
        W.ok(9, function()
            for _, kind in ipairs({ "Frame", "Button" }) do
                local host = CreateFrame(kind, nil, UIParent)
                host:SetSize(110, 22)
                host:SetPoint("CENTER")
                host:GetSize() -- the first layout
                local child = CreateFrame("Button", nil, host)
                child:SetSize(110, 22)
                local seen = {}
                host:SetScript("OnSizeChanged", function(self, w, h)
                    T.eq(self, host)
                    T.same({ self:GetSize() }, { w, h })
                    seen[#seen + 1] = { "script", w, h }
                    child:SetSize(w, h)
                    self:SetSize(w, h)
                end)
                host:HookScript("OnSizeChanged", function(_, w, h)
                    seen[#seen + 1] = { "hook", w, h }
                end)
                host:SetWidth(72)
                T.same(seen, {}) -- the script waits for the layout, which a read starts (measured by CTProbeWidgets)
                host:GetSize()
                T.same({ child:GetSize() }, { 72, 22 })
                host:SetHeight(30); host:GetSize()
                T.same({ child:GetSize() }, { 72, 30 })
                host:SetSize(55, 18); host:GetSize()
                T.same({ child:GetSize() }, { 55, 18 })
                host:SetWidth(55); host:SetHeight(18); host:SetSize(55, 18); host:GetSize()
                T.same(seen, {
                    { "script", 72, 22 }, { "hook", 72, 22 },
                    { "script", 72, 30 }, { "hook", 72, 30 },
                    { "script", 55, 18 }, { "hook", 55, 18 },
                })
            end
        end, toc)
    end)

    test(client .. " declarative dimensions precede ordinary OnLoad and explicit setters notify", function()
        T.finally(H.snapshot())

        local surface = assert(H.clientSurface(client, "."))
        local st = H.stubClient({ client = surface, widgets = true, gameData = true, level8 = true, level9 = true,
            uiSource = H.uiSourceDir(client) })
        local seen = {}
        st.frames.addonTemplates.ResizeBase = {
            size = { 110, 22 }, scripts = {
                { handler = "OnSizeChanged", compiled = function(frame, w, h)
                    seen[#seen + 1] = { frame.initialized, w, h }
                    T.ok(frame.initialized)
                end },
            },
        }
        st.frames.addonTemplates.ResizeDerived = {
            inherits = "ResizeBase", size = { 72, 30 }, scripts = {
                { handler = "OnLoad", compiled = function(frame)
                    frame.initialized = true
                    T.same({ frame:GetSize() }, { 72, 30 })
                end },
            },
        }
        local host = CreateFrame("Frame", nil, UIParent, "ResizeDerived")
        T.same(seen, {})
        host:SetWidth(70); host:GetSize()
        T.same(seen, {}) -- no anchor, so no layout
        host:SetPoint("CENTER"); host:GetSize()
        T.same(seen, { { true, 70, 30 } })
    end)

    test(client .. " finite nested and near-zero changes notify, combat-blocked changes do not", function()
        T.finally(H.snapshot())

        local surface = assert(H.clientSurface(client, "."))
        local st = H.stubClient({ client = surface, widgets = true, gameData = true, level8 = true, level9 = true,
            uiSource = H.uiSourceDir(client) })
        local host = CreateFrame("Button", nil, UIParent, "SecureActionButtonTemplate")
        host:SetSize(40, 20); host:SetPoint("CENTER"); host:GetSize()
        local seen = {}
        host:SetScript("OnSizeChanged", function(self, w, h)
            seen[#seen + 1] = { "script", w, h }
            if w == 0.001 then self:SetWidth(0) end
        end)
        host:HookScript("OnSizeChanged", function(_, w, h) seen[#seen + 1] = { "hook", w, h } end)
        host:SetWidth(0.001)
        T.same({ host:GetSize() }, { 0.001, 20 }) -- the size before its script changed it
        T.same({ host:GetSize() }, { 0, 20 })
        T.same(seen, { { "script", 0.001, 20 }, { "hook", 0.001, 20 }, { "script", 0, 20 }, { "hook", 0, 20 } })
        st.setCombat(true)
        T.raises(function() host:SetSize(0.001, 21) end, "protected frame")
        T.same({ host:GetSize() }, { 0, 20 })
        T.eq(#seen, 4)
        st.setCombat(false)
        host:SetHeight(21); host:GetSize()
        T.same(seen[5], { "script", 0, 21 })
        T.same(seen[6], { "hook", 0, 21 })
        host:SetScript("OnSizeChanged", function() error("resize callback error") end)
        T.raises(function() host:SetWidth(1); host:GetSize() end, "resize callback error")
    end)

    test(client .. " intrinsic scroll size changes preserve callback and script order", function()
        W.ok(9, function()
            local host = CreateFrame("EventScrollFrame", nil, UIParent)
            host:SetSize(110, 22)
            local seen = {}
            host:SetScript("OnSizeChanged", function(_, w, h) seen[#seen + 1] = { "script", w, h } end)
            host:RegisterCallback("OnSizeChanged", function(_, w, h) seen[#seen + 1] = { "intrinsic", w, h } end, host)
            host:HookScript("OnSizeChanged", function(_, w, h) seen[#seen + 1] = { "hook", w, h } end)
            host:SetSize(72, 30)
            host:SetWidth(72)
            host:SetHeight(30)
            T.same(seen, { { "script", 72, 30 }, { "intrinsic", 72, 30 }, { "hook", 72, 30 } })
        end, toc)
    end)
end

W.finish()
