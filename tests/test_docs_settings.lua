local ns, test, T, finish, H = dofile("tests/harness.lua")()
H.plain(ns)
-- docs/commands.md settings keys and the bold names in docs/settings.md tables match the code.
local function read(path) local f = assert(io.open(path)); local s = f:read("*a"); f:close(); return s end

test("docs/commands.md settings table matches Settings.keys and Defaults", function()
    -- Read the loaded tables, not their source text, so a new key, a key written on several lines or a default such as 1.5
    -- is seen as the addon sees it.
    local doc, card = read("docs/commands.md"), ns.defaults.profile.card
    local rows = {}
    for key, valid, default in doc:gmatch("\n| `([%w%.%-]+)` | ([^|]-) | `([^`]-)` |") do rows[key] = { valid = valid, default = default } end
    local n = 0
    for key, spec in pairs(ns.Settings.keys) do
        n = n + 1
        local row, dv = rows[key], card[spec.field]
        T.ok(row, "docs/commands.md lacks settings key " .. key)
        T.ok(dv ~= nil, "no default for " .. spec.field)
        if row and spec.kind == "bool" then
            T.same(row.valid, "`on` or `off`", key .. " valid values")
            T.same(row.default, dv and "on" or "off", key .. " default")
        elseif row then
            local dmin, dmax = row.valid:match("`(%-?[%d%.]+)`[^`]+`(%-?[%d%.]+)`")
            T.same({ tonumber(dmin), tonumber(dmax) }, { spec.min, spec.max }, key .. " range")
            T.same(tonumber(row.default), dv, key .. " default")
        end
    end
    T.eq(n, #ns.Settings.order, "every key is in Settings.order")
    for key in pairs(rows) do T.ok(ns.Settings.keys[key], "docs list unknown key " .. key) end
end)

test("bold names in docs/settings.md tables are settings labels", function()
    local labels = {}
    for _, file in ipairs({ "Options/Options.lua", "UI/Settings.lua" }) do
        for text in read("CheckThat/" .. file):gmatch('L%["(.-)"%]') do labels[text] = true end
    end
    -- The embedded Profiles page supplies its own row and button labels.
    local shared = read("CheckThat/Libs/LibThatThat-1.0/LibThatThat-1.0.lua")
    for text in shared:gmatch('row%("%w+",%s*"([^"]+)"') do labels[text] = true end
    for text in shared:gmatch('button%("([^"]+)"') do labels[text] = true end
    -- The shared Theme tab brings its own title.
    for text in shared:gmatch('settingsTab%(tab,"%w+","([^"]+)"') do labels[text] = true end
    local seen = 0
    for line in read("docs/settings.md"):gmatch("[^\n]+") do
        if line:sub(1, 1) == "|" then
            for name in line:gmatch("%*%*(.-)%*%*") do
                seen = seen + 1
                T.ok(labels[name], "docs/settings.md table names **" .. name .. "**, which settings do not label")
            end
        end
    end
    T.ok(seen >= 10, "too few bold names checked: " .. seen)
end)
finish()
