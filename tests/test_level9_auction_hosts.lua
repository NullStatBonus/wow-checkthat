local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

local function closeAuction(client)
    if client == "era" then CloseAuctionHouse() else C_AuctionHouse.CloseAuctionHouse() end
end

for _, entry in ipairs(W.BOTH) do
    local client, toc = unpack(entry)
    test(client .. " auction host follows session edges and direct closes", function()
        W.withState(9, function(ctx, st)
            local panel = CreateFrame("Frame")
            panel:Hide()
            local loads, shows, hides = 0, 0, 0
            panel:SetScript("OnShow", function() shows = shows + 1 end)
            panel:SetScript("OnHide", function() hides = hides + 1 end)
            st.ensureAuctionHost = function() loads = loads + 1; return panel end
            local got = W.watch("AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED")
            local interactions = W.watch("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", "PLAYER_INTERACTION_MANAGER_FRAME_HIDE")
            local function open(value) ctx.state({ auctions = { open = value } }) end
            open(false); T.eq(loads, 0)
            open(true); T.ok(panel:IsShown())
            open(true); T.eq(shows, 1); T.eq(loads, 1)
            open(false); T.eq(panel:IsShown(), false); T.eq(hides, 1)
            open(true); panel:Hide(); ctx.advance(0)
            T.eq(ctx.state().auctions.open, false)
            open(true); closeAuction(client); ctx.advance(0)
            T.eq(panel:IsShown(), false)
            closeAuction(client); ctx.advance(0)
            T.eq(shows, 3); T.eq(hides, 3)
            T.same(got, {"AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED", "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED", "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED"})
            local expected = {}
            if client == "forever" then
                local suffix = "|" .. Enum.PlayerInteractionType.Auctioneer
                for i = 1, 3 do
                    expected[#expected + 1] = "PLAYER_INTERACTION_MANAGER_FRAME_SHOW" .. suffix
                    expected[#expected + 1] = "PLAYER_INTERACTION_MANAGER_FRAME_HIDE" .. suffix
                end
            end
            T.same(interactions, expected)
        end, toc, nil, false)
    end)
    test(client .. " auction host failed load closes the pinned session", function()
        W.withState(9, function(ctx, st)
            st.ensureAuctionHost = function() return nil end
            local got = W.watch("AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED")
            ctx.state({ auctions = { open = true } })
            T.eq(ctx.state().auctions.open, false)
            ctx.advance(0)
            T.same(got, {"AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED"})
        end, toc, nil, false)
    end)
    test(client .. " auction host restrictions and denied panel opens end the session", function()
        W.withState(9, function(ctx, st)
            local panel = CreateFrame("Frame")
            panel:Hide()
            local loads = 0
            st.ensureAuctionHost = function() loads = loads + 1; return panel end
            local got = W.watch("AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED")
            local function restriction(value)
                if client == "era" then ctx.state({ account = { kioskEnabled = value } })
                else ctx.character({ player = { trial = value } }) end
            end
            restriction(true)
            ctx.state({ auctions = { open = true } })
            ctx.advance(0)
            T.eq(panel:IsShown(), false)
            T.eq(ctx.state().auctions.open, false)
            T.eq(loads, client == "era" and 1 or 0)
            restriction(false)
            H.stub(_G, "ShowUIPanel", function() end)
            ctx.state({ auctions = { open = true } })
            ctx.advance(0)
            T.eq(panel:IsShown(), false)
            T.eq(ctx.state().auctions.open, false)
            T.same(got, {"AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED", "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED"})
        end, toc, nil, false)
    end)
    test(client .. " auction host remains event-only without source", function()
        W.withState(9, function(ctx, st)
            local name = client == "era" and "AuctionFrame" or "AuctionHouseFrame"
            local panel = CreateFrame("Frame", name)
            panel:Hide()
            T.eq(st.ensureAuctionHost, nil)
            local got = W.watch("AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED")
            ctx.state({ auctions = { open = true } })
            T.eq(panel:IsShown(), false)
            ctx.state({ auctions = { open = false } })
            T.same(got, {"AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED"})
        end, toc, nil, false)
    end)
    test(client .. " pinned auction host is reused across sessions", function()
        local source = H.uiSourceDir(client)
        if not source then return end
        W.withRealData() -- the stock data resolves names through the harvested item classes
        W.withState(9, function(ctx)
            local name = client == "era" and "AuctionFrame" or "AuctionHouseFrame"
            local addon = client == "era" and "Blizzard_AuctionUI" or "Blizzard_AuctionHouseUI"
            T.eq(C_AddOns.IsAddOnLoaded(addon), false)
            if client == "forever" then GameEvent.InitEvents() end
            local got = W.watch("AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED")
            local observer = CreateFrame("Frame")
            observer:RegisterEvent("AUCTION_HOUSE_SHOW")
            observer:SetScript("OnEvent", function()
                T.ok(_G[name] and _G[name]:IsShown(), "addon observer needs the loaded, visible host")
            end)
            ctx.state({ auctions = { open = true } })
            local panel = _G[name]
            T.ok(panel and panel:IsShown(), "stock auction host must show")
            T.ok(panel:GetWidth() > 0 and panel:GetHeight() > 0)
            T.eq(panel:GetName(), name)
            local tabs, labels
            if client == "era" then
                tabs = { AuctionFrameTab1, AuctionFrameTab2, AuctionFrameTab3 }
                labels = { BROWSE, BIDS, AUCTIONS }
            else
                tabs = { panel.BuyTab, panel.SellTab, panel.AuctionsTab }
                labels = { AUCTION_HOUSE_BUY_TAB, AUCTION_HOUSE_SELL_TAB, AUCTION_HOUSE_AUCTIONS_SUB_TAB }
            end
            for i, tab in ipairs(tabs) do
                T.eq(tab:GetText(), labels[i])
                T.ok(tab:GetWidth() > 24, "stock tab must span its label")
                if i > 1 then T.ok(tab:GetLeft() > tabs[i - 1]:GetLeft() + 20, "stock tabs must not collapse") end
            end
            T.ok(C_AddOns.IsAddOnLoaded(addon))
            ctx.state({ auctions = { open = false } })
            T.eq(panel:IsShown(), false)
            ctx.state({ auctions = { open = true } })
            T.eq(_G[name], panel)
            T.ok(panel:IsShown())
            closeAuction(client); ctx.advance(0)
            T.eq(panel:IsShown(), false)
            T.same(got, {"AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED", "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED"})
            ctx.state({ auctions = { open = true } })
            closeAuction(client)
            ctx.state({ auctions = { open = true } })
            ctx.advance(0)
            T.ok(panel:IsShown(), "a queued old close must not hide a new session")
            T.eq(ctx.state().auctions.open, true)
            ctx.reload()
            T.eq(C_AddOns.IsAddOnLoaded(addon), false)
            ctx.state({ auctions = { open = true } })
            T.ok(_G[name] and _G[name]:IsShown(), "an explicit open must work after replay of fixture state")
        end, toc, nil, source)
    end)
end

W.finish()
