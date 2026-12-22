local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

local function auctionSource(client, ending)
    local era = client == "era"
    local addon = era and "Blizzard_AuctionUI" or "Blizzard_AuctionHouseUI"
    local host = era and "AuctionFrame" or "AuctionHouseFrame"
    local base = "Interface/AddOns/"
    local dir = base .. addon .. "/"
    local files = {
        [base .. "Blizzard_SharedXMLBase/Blizzard_SharedXMLBase.toc"] = "",
        [dir .. addon .. (era and "_Classic.toc" or ".toc")] = "## LoadOnDemand: 1\n"
            .. (era and "Classic/Blizzard_AuctionData.lua\n" or
                "Shared/Blizzard_AuctionData.lua\n[Game]/Blizzard_AuctionData.lua [AllowLoadGameType camelot]\n")
            .. "Panel.xml\n" .. (ending == "missing" and "[Game]/Tail.lua\n" or "Tail.lua\n"),
        [dir .. (era and "Classic" or "Shared") .. "/Blizzard_AuctionData.lua"] =
            "AuctionCategories = {{name = 'Fake'}}\nfunction AuctionFrame_CreateCategory() end\n",
        [dir .. "Panel.xml"] = '<Ui><Frame name="StockAuctionHostTemplate" virtual="true">'
            .. '<Scripts><OnLoad>self.stockAuctionLoaded = true</OnLoad></Scripts></Frame>'
            .. '<Frame name="' .. host .. '" inherits="StockAuctionHostTemplate"/></Ui>',
    }
    if not era then
        files[dir .. "Camelot/Blizzard_AuctionData.lua"] = "AuctionCategories[2] = {name = 'Another'}"
    end
    if ending ~= "missing" then
        files[dir .. "Tail.lua"] = ending == "failure" and 'error("trailing stock failure")'
            or "StockAuctionTailLoaded = true"
    end
    if ending == "templateFailure" then
        files[dir .. "Panel.xml"] = files[dir .. "Panel.xml"]:gsub('</Ui>',
            '<Frame name="StockBrokenChildTemplate" virtual="true"><Scripts><OnLoad>error("broken dynamic stock child")</OnLoad></Scripts></Frame></Ui>')
        files[dir .. "Tail.lua"] = string.format('CreateFrame("Frame", "BrokenStockChild", %s,"StockBrokenChildTemplate")', host)
    end
    local source = W.tmpTree(files)
    T.finally(function() os.execute("rm -rf '" .. source .. "'") end)
    return source, addon, host
end

local function expectFailed(addon, label)
    local loaded, reason = C_AddOns.LoadAddOn(addon)
    T.eq(loaded, false, label)
    T.eq(reason, "CORRUPT", label)
    T.eq(C_AddOns.IsAddOnLoaded(addon), false, label)
end

for _, entry in ipairs(W.BOTH) do
    local client, toc = unpack(entry)
    test(client .. " complete auction TOC creates its stock host once", function()
        local source, addon, host = auctionSource(client, "valid")
        W.withState(9, function()
            local events = W.watch("ADDON_LOADED")
            T.eq(C_AddOns.LoadAddOn(addon), true)
            local panel = _G[host]
            T.eq(panel.stockAuctionLoaded, true)
            T.eq(StockAuctionTailLoaded, true)
            T.eq(C_AddOns.IsAddOnLoaded(addon), true)
            T.same(events, {"ADDON_LOADED|" .. addon .. "|false"})
            T.eq(C_AddOns.LoadAddOn(addon), true)
            T.eq(_G[host], panel)
            T.same(events, {"ADDON_LOADED|" .. addon .. "|false"})
        end, toc, nil, source)
    end)
    test(client .. " auction TOC failure after root frame is not credited on retry", function()
        local source, addon = auctionSource(client, "failure")
        W.withState(9, function()
            local events = W.watch("ADDON_LOADED")
            expectFailed(addon, "first load")
            T.same(events, {})
            expectFailed(addon, "retry")
            T.same(events, {})
        end, toc, nil, source)
    end)
    test(client .. " dynamic stock child failure is not credited", function()
        local source, addon, host = auctionSource(client, "templateFailure")
        W.withState(9, function()
            local events = W.watch("ADDON_LOADED")
            expectFailed(addon, "load with broken child")
            local errors = rawget(_G[host], "_frames8").templateErrors or {}
            T.eq(#errors, 1)
            T.ok(tostring(errors[1]):find("broken dynamic stock child", 1, true))
            T.same(events, {})
            expectFailed(addon, "retry with broken child")
            T.same(events, {})
        end, toc, nil, source)
    end)
    test(client .. " preexisting auction frame cannot stand in for stock TOC", function()
        local source, addon, host = auctionSource(client, "valid")
        W.withState(9, function()
            local original = CreateFrame("Frame", host)
            local events = W.watch("ADDON_LOADED")
            local loaded, reason = C_AddOns.LoadAddOn(addon)
            if loaded then
                T.ok(_G[host] ~= original, "stock host must be constructed")
                T.eq(_G[host].stockAuctionLoaded, true)
                T.eq(StockAuctionTailLoaded, true)
                T.same(events, {"ADDON_LOADED|" .. addon .. "|false"})
            else
                T.eq(reason, "CORRUPT")
                T.eq(C_AddOns.IsAddOnLoaded(addon), false)
                T.same(events, {})
            end
        end, toc, nil, source)
    end)
    test(client .. " missing selected auction TOC file cannot credit an incomplete host", function()
        local source, addon = auctionSource(client, "missing")
        W.withState(9, function()
            local events = W.watch("ADDON_LOADED")
            expectFailed(addon, "missing selected file")
            T.same(events, {})
            expectFailed(addon, "retry with missing file")
            T.same(events, {})
        end, toc, nil, source)
    end)
end

W.finish()
