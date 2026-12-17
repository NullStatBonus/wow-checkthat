-- Passive Arathi Basin score evidence. Keep only fixed tags and public numbers.
local ns = select(2, ...)

local function secret(value)
    if not issecretvalue then return false end
    local ok, hidden = pcall(issecretvalue, value)
    return not ok or hidden
end

local function number(value)
    return not secret(value) and type(value) == "number" and value > -math.huge and value < math.huge
end

local function pack(...)
    return { n = select("#", ...), ... }
end

local function read(fn, ...)
    if type(fn) ~= "function" then return "missing" end
    local values = pack(pcall(fn, ...))
    if not values[1] or values.n > 5 then return "error" end
    local tuple = { n = values.n - 1 }
    for i = 1, tuple.n do
        local value = values[i + 1]
        if secret(value) then
            tuple[i] = "secret"
        elseif value == nil then
            tuple[i] = "nil"
        elseif number(value) then
            tuple[i] = value
        else
            tuple[i] = "other"
        end
    end
    return tuple
end

local function tableValue(value)
    return not secret(value) and type(value) == "table"
end

local function shown(fn, id)
    if type(fn) ~= "function" then return end
    local ok, widget = pcall(fn, id)
    if not ok or not tableValue(widget) then return end
    local state = rawget(widget, "shownState")
    if number(state) and state == 1 then return widget end
end

local function label(fn, id)
    local widget = shown(fn, id)
    local text = widget and rawget(widget, "text")
    if secret(text) or type(text) ~= "string" or #text > 80 then return end
    local bases, points, maximum = text:match("^Bases:%s*(%d+)%s+Resources:%s*(%d+)/(%d+)%s*$")
    return tonumber(bases), tonumber(points), tonumber(maximum)
end

local function baseCount(icons)
    if not tableValue(icons) then return end
    local count = 0
    for i = 1, 5 do
        local icon = rawget(icons, i)
        if not tableValue(icon) then return end
        local state = rawget(icon, "iconState")
        if not number(state) or (state ~= 0 and state ~= 1 and state ~= 2) then return end
        if state == 2 then count = count + 1 end
    end
    local extra = rawget(icons, 6)
    if not secret(extra) and extra == nil then return count end
end

local function display(era)
    local widgets = C_UIWidgetManager
    if not widgets then return end
    local horde, alliance, hordeMax, allianceMax, hordeBases, allianceBases
    if era then
        allianceBases, alliance, allianceMax = label(widgets.GetIconAndTextWidgetVisualizationInfo, 1893)
        hordeBases, horde, hordeMax = label(widgets.GetIconAndTextWidgetVisualizationInfo, 1894)
        if not number(hordeBases) or not number(allianceBases) or hordeBases + allianceBases > 5 then return end
    else
        local bars = shown(widgets.GetDoubleStatusBarWidgetVisualizationInfo, 7467)
        if not bars then return end
        alliance, horde = rawget(bars, "leftBarValue"), rawget(bars, "rightBarValue")
        allianceMax, hordeMax = rawget(bars, "leftBarMax"), rawget(bars, "rightBarMax")
    end
    if not number(hordeMax) or not number(allianceMax) or not number(horde) or not number(alliance)
        or hordeMax ~= allianceMax or hordeMax <= 0
        or horde < 0 or horde > hordeMax or alliance < 0 or alliance > allianceMax then return end
    if not era then
        local flags = shown(widgets.GetDoubleStateIconRowVisualizationInfo, 1645)
        if flags then
            hordeBases, allianceBases = baseCount(rawget(flags, "rightIcons")), baseCount(rawget(flags, "leftIcons"))
        end
    end
    local result = { horde = horde, alliance = alliance, max = hordeMax }
    if hordeBases and allianceBases and hordeBases + allianceBases <= 5 then
        result.hordeBases, result.allianceBases = hordeBases, allianceBases
    end
    return result
end

function ns.scoreEvidence(era, put, event)
    local ok, _, kind, _, _, _, _, _, map = pcall(GetInstanceInfo)
    if not ok or secret(kind) then return end
    local idle = event == "START" and kind == "none"
    if not idle and (kind ~= "pvp" or not number(map) or map ~= 529) then return end
    local row = {
        horde = read(GetBattlegroundPoints, 0),
        alliance = read(GetBattlegroundPoints, 1),
        winner = read(GetBattlefieldWinner),
    }
    if idle then
        put("scoreIdle", row)
        return
    end
    row.display = display(era)
    local winner = type(row.winner) == "table" and row.winner[1]
    local final = event == "PVP_MATCH_COMPLETE" or winner == 0 or winner == 1 or winner == 2
    put(final and "scoreFinal" or "scorePlaying", row)
end
