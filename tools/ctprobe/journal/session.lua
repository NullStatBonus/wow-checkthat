-- Plays one session with CTJournal in the fake client and prints the saved file: luajit tools/ctprobe/journal/session.lua era|forever [patch]
-- For tools/test_journal.py. patch plays a second session on a newer build, where one read answers with fewer values.
local client, patch = ...
local Runner = dofile("tools/entry_runner.lua")
local text
local r = Runner.run({ toc = "tools/ctprobe/CTJournal/CTJournal_" .. (client == "era" and "Vanilla" or "Camelot") .. ".toc", level = 9, server = { delay = 1 },
    steps = { { hook = "t" } } }, { hooks = { t = function(ctx)
    ctx.character({ bags = { [0] = { size = 2, slots = { { id = 42, name = "Test pelt", count = 3 } } } } })
    ctx.quit(); ctx.advance(60)
    ctx.character({ money = 5000, merchant = { name = "Test vendor", items = { { id = 44, price = 110, name = "Test water" } } },
        bags = { [0] = { size = 4, slots = { { id = 42, name = "Test pelt", count = 3, sellPrice = 5 } } } } })
    ctx.advance(1); C_Item.GetItemInfo(42); BuyMerchantItem(1); ctx.advance(5); C_Container.UseContainerItem(0, 1); ctx.advance(5)
    if patch then
        local v, n, d, i = GetBuildInfo()
        ctx.mock("GetBuildInfo", { returns = { v, tostring(tonumber(n) + 1), d, i } })
        ctx.mock("UnitClass", { returns = { "Mage", "MAGE" } })
        ctx.quit(); ctx.advance(60); UnitClass("player")
    end
    ctx.quit()
    text = ctx.savedText()
    return true
end } })
if not text then error(tostring(r.steps[#r.steps].detail)) end
io.write(text)
