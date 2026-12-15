local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local sample = W.calibration()

test("level 9 W6 era: reputation faux scroll range and offset", function()
    W.final(function(_, st)
        local observed = sample(st, "W6").ReputationFrame
        ReputationFrame_OnShow(ReputationFrame)

        -- The Vanilla XML identifies the single ScrollFrame in the capture.
        local scroll = ReputationListScrollFrame
        T.eq(scroll:GetObjectType(), "ScrollFrame")
        T.eq(scroll:GetParent(), ReputationFrame)
        T.eq(#observed.scrollFrames, 1)
        T.eq(type(FauxScrollFrame_GetOffset) == "function", observed.fauxOffsetFn)
        T.eq(scroll:GetVerticalScrollRange(), observed.scrollFrames[1].range)
        T.eq(scroll:GetVerticalScroll(), observed.scrollFrames[1].offset)
        T.eq(scroll:GetHeight(), observed.scrollFrames[1].height)
    end, W.ERA)
end)

test("level 9 W6 forever: reputation scroll box row allocation and initial position", function()
    W.final(function(ctx, st)
        local observed = sample(st, "W6").ReputationFrame
        local box = ReputationFrame.ScrollBox
        T.eq(box.ScrollTarget:GetObjectType(), "EventFrame")
        T.eq(box.Shadows.Upper:GetObjectType(), "Texture")
        T.eq(box.Shadows.Lower:GetObjectType(), "Texture")
        for _, field in ipairs({"ScrollTarget", "Shadows", "Upper", "Lower"}) do
            T.eq((st.frames.guessedKeysSeen or {})["Frame." .. field], nil, field)
        end
        T.eq(#observed.boxes, 1)
        local captured = observed.boxes[1]
        -- W6 pan 31 = header 28 + spacing 3. One header and four regular
        -- entries reproduce the measured extent. Original identities are unknown.
        local factions = {}
        for i = 1, captured.dataProviderSize do
            factions[i] = { id = i, name = "Faction " .. i, standingID = 4, min = 0, max = 3000, value = 0 }
        end
        factions[1].header = true
        ctx.character({ reputation = { factions = factions } })
        ReputationFrame:OnShow()

        local box = ReputationFrame.ScrollBox
        T.eq(captured.depth, 1)
        T.eq(box:GetParent(), ReputationFrame)
        T.eq(type(box:GetView().GetElementExtent) == "function", captured.viewKind == "extent")
        T.eq(box:GetFrameCount(), captured.GetFrameCount)
        local frames, shown = box:GetFrames(), 0
        for _, frame in pairs(frames) do
            if frame:IsShown() then shown = shown + 1 end
        end
        T.same({ total = #frames, shown = shown }, captured.frames)
        T.eq(box:GetUpperPadding(), captured.GetUpperPadding)
        T.eq(box:GetLowerPadding(), captured.GetLowerPadding)
        T.eq(box:GetScrollPercentage(), captured.GetScrollPercentage)
        T.eq(box:GetHeight(), captured.GetHeight)
        T.eq(box:GetVisibleExtent(), captured.GetVisibleExtent)
        T.ok(math.abs(box:GetWidth() - captured.GetWidth) < 0.001, "scroll box width")
        T.ok(math.abs(box:GetDerivedExtent() - captured.GetDerivedExtent) < 0.001, "mixed row extent")
        T.ok(math.abs(box:GetVisibleExtentPercentage() - captured.GetVisibleExtentPercentage) < 0.001, "visible fraction")
        T.eq(box:GetPanExtent(), captured.GetPanExtent)
        T.eq(box:GetDerivedScrollRange(), captured.GetDerivedScrollRange)
        T.eq(box:HasScrollableExtent(), captured.HasScrollableExtent)
    end, W.FOREVER)
end)

W.finish()
