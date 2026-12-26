-- Offline level 10: the game's own tooltip in one flow that an addon uses (#1112). A row shows an item with lines of its own, compares it, adds
-- a status bar and hides the tooltip. The size of the tooltip, its place beside the owner, the health bar of a unit and the order of two compared
-- rings on Era come from the engine, and nothing measured them yet, so no test here reads them (#1133).
local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

for _, entry in ipairs(W.BOTH) do
    local client, toc = unpack(entry)
    local source = H.uiSourceDir(client)
    test(client .. ": a row shows, compares and hides the game's tooltip", function()
        if not source then return end
        W.withState(10, function(ctx)
            T.ok(ctx.uiSourceInstalled("GameTooltip_ShowCompareItem") and ctx.uiSourceInstalled("GameTooltip_ShowStatusBar"), "Blizzard's code answers")
            ctx.character({
                equipment = { [11] = { id = 901, name = "Left" }, [12] = { id = 902, name = "Right" } },
                bags = { [0] = { slots = { { id = 903, name = "New", equipLoc = "INVTYPE_FINGER" } } } } })
            local tip, a, b = GameTooltip, ShoppingTooltip1, ShoppingTooltip2
            local function lines()
                local out = {}
                for i = 1, tip:NumLines() do
                    local right = _G["GameTooltipTextRight" .. i]
                    out[i] = _G["GameTooltipTextLeft" .. i]:GetText() .. "/" .. (right and right:IsShown() and right:GetText() or "")
                end
                return out
            end
            local row = CreateFrame("Button", nil, UIParent)
            row:SetSize(100, 20); row:SetPoint("CENTER")
            row:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetBagItem(0, 1)
                GameTooltip:AddLine("From the addon")
                GameTooltip:AddDoubleLine("Left side", "Right side")
                GameTooltip:Show()
            end)
            row:SetScript("OnLeave", function() GameTooltip:Hide() end)

            T.eq(tip:IsShown(), false, "nothing shows after login")
            for turn = 1, 2 do -- the second turn finds nothing of the first
                ctx.hover(row)
                T.eq(tip:IsShown(), true, "turn " .. turn)
                T.eq(tip:IsOwned(row), true); T.eq(tip:GetAnchorType(), "ANCHOR_RIGHT")
                T.same(lines(), { "New/", "From the addon/", "Left side/Right side" })
                T.eq((tip:GetItem()), "New")
                T.eq(a:IsShown() or b:IsShown(), false, "no comparison before the addon asks")

                GameTooltip_ShowCompareItem(tip)
                T.eq(a:IsShown() and b:IsShown(), true, "both rings")
                local rings = {}
                for i, ring in ipairs({ a, b }) do -- on Forever only the main tooltip has GetItem
                    local _, link
                    if client == "era" then _, link = ring:GetItem() else _, link = TooltipUtil.GetDisplayedItem(ring) end
                    rings[i] = link:match("item:(%d+)")
                end
                table.sort(rings) -- which one comes first on Era is not measured
                T.same(rings, { "901", "902" })
                T.eq(a:IsOwned(tip) and b:IsOwned(tip), true, "the comparison belongs to the tooltip")

                GameTooltip_ShowStatusBar(tip, 0, 200, 50, "50 / 200")
                local bar
                for _, child in ipairs({ tip:GetChildren() }) do
                    if child:GetObjectType() == "StatusBar" and child ~= GameTooltipStatusBar and child:IsShown() then bar = child end
                end
                T.ok(bar, "a status bar in the tooltip")
                T.same({ bar:GetValue(), bar:GetMinMaxValues() }, { 50, 0, 200 })

                row:GetScript("OnLeave")(row)
                T.eq(tip:IsShown(), false); T.eq(tip:IsOwned(row), false); T.eq(tip:NumLines(), 0)
                T.eq(a:IsShown() or b:IsShown(), false, "the comparison goes with it")
                T.eq(bar:IsVisible(), false)
            end
            GameTooltip_SetDefaultAnchor(tip, UIParent)
            T.eq(tip:IsOwned(UIParent), true); T.eq(tip:GetAnchorType(), "ANCHOR_NONE")
            tip:SetText("Plain"); tip:Show()
            T.same(lines(), { "Plain/" })
            for _, child in ipairs({ tip:GetChildren() }) do
                T.eq(child:GetObjectType() == "StatusBar" and child:IsShown(), false, "no bar of the last item")
            end
        end, toc, nil, source)
    end)
end
finish()
