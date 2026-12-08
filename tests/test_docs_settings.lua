local ns, test, T, finish = dofile("tests/harness.lua")()
-- docs/commands.md settings keys and the bold names in docs/settings.md tables match the code.
local function read(path) local f = assert(io.open(path)); local s = f:read("*a"); f:close(); return s end

test("docs/commands.md settings table matches Settings.keys and Defaults", function()
    local settings, defaults, doc = read("CheckThat/Core/Settings.lua"), read("CheckThat/Core/Defaults.lua"), read("docs/commands.md")
    local card = defaults:match("card = {(.-)\n%s*},")
    T.ok(card, "card defaults not found")
    local rows, n = {}, 0
    for key, valid, default in doc:gmatch("\n| `([%w%.%-]+)` | ([^|]-) | `([^`]-)` |") do rows[key] = { valid = valid, default = default } end
    for key, field, body in settings:gmatch('%["([%w%.%-]+)"%] = { field = "(%w+)", ([^}]-)}') do
        n = n + 1
        local row = rows[key]
        T.ok(row, "docs/commands.md lacks settings key " .. key)
        local dv = card:match("\n%s*" .. field .. " = ([%w]+)")
        T.ok(dv, "no default for " .. field)
        if body:find('kind = "bool"', 1, true) then
            T.same(row.valid, "`on` or `off`", key .. " valid values")
            T.same(row.default, dv == "true" and "on" or "off", key .. " default")
        else
            local min, max = body:match("min = (%d+), max = (%d+)")
            local dmin, dmax = row.valid:match("`(%d+)`[^`]+`(%d+)`")
            T.same({ dmin, dmax }, { min, max }, key .. " range")
            T.same(row.default, dv, key .. " default")
        end
    end
    T.ok(n == 5, "expected 5 settings keys, saw " .. n)
    for key in pairs(rows) do T.ok(settings:find('["' .. key .. '"]', 1, true), "docs list unknown key " .. key) end
end)

test("bold names in docs/settings.md tables are labels in Options.lua", function()
    local labels = {}
    for text in read("CheckThat/Options/Options.lua"):gmatch('L%["(.-)"%]') do labels[text] = true end
    local seen = 0
    for line in read("docs/settings.md"):gmatch("[^\n]+") do
        if line:sub(1, 1) == "|" then
            for name in line:gmatch("%*%*(.-)%*%*") do
                seen = seen + 1
                T.ok(labels[name], "docs/settings.md table names **" .. name .. "**, which Options.lua does not label")
            end
        end
    end
    T.ok(seen >= 10, "too few bold names checked: " .. seen)
end)
finish()
