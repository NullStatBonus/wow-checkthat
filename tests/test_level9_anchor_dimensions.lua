local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

for _, entry in ipairs(W.BOTH) do
    local client, toc = unpack(entry)
    test(client .. " nested anchored dimensions stay current and preserve raw size", function()
        W.ok(9, function()
            local parent = CreateFrame("Frame", nil, UIParent)
            parent:SetSize(716, 556)
            parent:SetPoint("CENTER")
            local pane = CreateFrame("Frame", nil, parent)
            local child = CreateFrame("Frame", nil, pane)
            T.same({ child:GetSize() }, { 0, 0 })
            pane:SetAllPoints(parent)
            child:SetAllPoints(pane)
            local function check(frame, width, height)
                T.same({ frame:GetSize() }, { width, height })
                T.eq(frame:GetWidth(), width)
                T.eq(frame:GetHeight(), height)
                T.eq(frame:GetRight() - frame:GetLeft(), width)
                T.eq(frame:GetTop() - frame:GetBottom(), height)
            end
            check(parent, 716, 556)
            check(pane, 716, 556)
            check(child, 716, 556)
            T.same({ child:GetSize(true) }, { 0, 0 })
            child:SetSize(20, 30)
            check(child, 716, 556)
            T.same({ child:GetSize(true) }, { 20, 30 })
            T.eq(child:GetWidth(true), 20)
            T.eq(child:GetHeight(true), 30)
            parent:SetSize(640, 480)
            check(child, 640, 480)
            pane:SetScale(2)
            check(child, 320, 240)
            pane:ClearAllPoints()
            T.same({ child:GetSize() }, { 20, 30 })
            T.eq(child:GetLeft(), nil)
            child:ClearAllPoints()
            child:SetPoint("TOPLEFT", parent)
            child:SetPoint("TOPRIGHT", parent)
            check(child, 320, 30)
            child:ClearAllPoints()
            T.same({ child:GetSize() }, { 20, 30 })
            child:SetAllPoints(pane)
            pane:SetAllPoints(child)
            T.same({ child:GetSize() }, { 20, 30 })
        end, toc)
    end)
    test(client .. " template size metadata resolves inherited dimensions", function()
        W.withState(9, function(_, st)
            st.frames.addonTemplates.AnchorSizeBase = { type = "Frame", size = { 80, 20 } }
            st.frames.addonTemplates.AnchorSizeLater = { type = "Frame", size = { 90, 30 } }
            st.frames.addonTemplates.AnchorSizeMid = { type = "Frame", inherits = "AnchorSizeBase" }
            st.frames.addonTemplates.AnchorSizeChild = { type = "Frame", inherits = "AnchorSizeMid, AnchorSizeLater" }
            st.frames.addonTemplates.AnchorSizeOverride = { type = "Frame", inherits = "AnchorSizeChild", size = { 120, 40 } }
            for _, pair in ipairs({ { "AnchorSizeMid", 80, 20 }, { "AnchorSizeChild", 90, 30 }, { "AnchorSizeOverride", 120, 40 } }) do
                local info = C_XMLUtil.GetTemplateInfo(pair[1])
                T.same({ info.width, info.height }, { pair[2], pair[3] })
            end
            st.frames.addonTemplates.AnchorCycleA = { type = "Frame", inherits = "AnchorCycleB" }
            st.frames.addonTemplates.AnchorCycleB = { type = "Frame", inherits = "AnchorCycleA" }
            local info = C_XMLUtil.GetTemplateInfo("AnchorCycleA")
            T.same({ info.width, info.height }, { 0, 0 })
        end, toc, nil, false)
    end)
    test(client .. " level 8 keeps requested dimensions", function()
        W.ok(8, function()
            local parent = CreateFrame("Frame", nil, UIParent)
            parent:SetSize(716, 556)
            local child = CreateFrame("Frame", nil, parent)
            child:SetAllPoints(parent)
            child:SetSize(20, 30)
            T.same({ child:GetSize() }, { 20, 30 })
        end, toc)
    end)
end

test("forever stock auction browse resolves the inherited row template and its scroll viewport", function()
    local source = H.uiSourceDir("forever")
    if not source then return end
    W.withRealData()
    W.withState(9, function(ctx)
        ctx.state({ auctions = { open = true } })
        ctx.advance(0)
        local panel = assert(AuctionHouseFrame)
        T.ok(panel:IsShown())
        local base = C_XMLUtil.GetTemplateInfo("AuctionHouseItemListLineTemplate")
        local favorite = C_XMLUtil.GetTemplateInfo("AuctionHouseFavoritableLineTemplate")
        T.eq(base.height, 20)
        T.eq(favorite.height, base.height)
        ctx.character({ money = 100, bags = { [0] = { size = 8, slots = {
            { id = 2589, count = 3, isCommodity = true },
        } } } })
        ctx.state({ auctions = { open = true, pageSize = 1, rows = {
            { itemID = 2589, auctionID = 11, minBid = 5, buyoutAmount = 30 },
            { itemID = 2589, auctionID = 14, minBid = 6, buyoutAmount = 35 },
            { itemID = 2592, auctionID = 12, minBid = 10, buyoutAmount = 40 },
        } } })
        C_AuctionHouse.ReplicateItems(); ctx.advance(0)
        C_AuctionHouse.SendBrowseQuery({ searchString = "" }); ctx.advance(0)
        local box = panel.BrowseResultsFrame.ItemList.ScrollBox
        T.ok(box:GetHeight() > 0)
        T.eq(box:GetView():GetDataProviderSize(), 1)
        T.eq(box:GetView():GetElementExtent(1), 20)
        T.eq(box:GetDataIndexBegin(), 1)
        T.eq(box:GetDataIndexEnd(), 1)
    end, W.FOREVER, nil, source)
end)

W.finish()
