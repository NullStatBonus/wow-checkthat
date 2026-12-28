-- More areas. Each one uses only frames of this addon. A case is plain data, so the simulator and the game run the same one.
local _, ns = ...
local POINTS = { "TOPLEFT", "TOP", "TOPRIGHT", "LEFT", "CENTER", "RIGHT", "BOTTOMLEFT", "BOTTOM", "BOTTOMRIGHT" }
local function num(v) return v and ("%.1f"):format(v + 0.0137) or "-" end
local root
local function box()
    if not root then root = CreateFrame("Frame", nil, UIParent); root:SetSize(400, 300); root:SetPoint("BOTTOMLEFT", 300, 200) end
    return root
end
local function place(f)
    return table.concat({ num(f:GetLeft() and f:GetLeft() - box():GetLeft()), num(f:GetBottom() and f:GetBottom() - box():GetBottom()), num(f:GetWidth()), num(f:GetHeight()) }, ",")
end

-- "points": three to five points for each frame, SetAllPoints, ClearPoint and a point that is set again.
ns.areas.points = {
    make = function(one, pick)
        local case = {}
        for i = 1, 2 do
            local r = { w = one({ 0, 10, 40 }), h = one({ 0, 10, 40 }), all = pick(8) == 1, clear = pick(4) == 1 and one(POINTS), points = {} }
            for k = 1, pick(3) + 2 do r.points[k] = { one(POINTS), pick(i) - 1, one(POINTS), one({ -20, 0, 0, 5, 15 }), one({ -20, 0, 0, 5, 15 }) } end
            case[i] = r
        end
        return case
    end,
    run = function(case)
        local made, out = { [0] = box() }, {}
        for i, r in ipairs(case) do
            local f = CreateFrame("Frame", nil, box())
            made[i] = f
            if r.w > 0 then f:SetWidth(r.w) end
            if r.h > 0 then f:SetHeight(r.h) end
            if r.all then f:SetAllPoints(made[i - 1]) end
            for _, p in ipairs(r.points) do f:SetPoint(p[1], made[p[2]], p[3], p[4], p[5]) end
            if r.clear then f:ClearPoint(r.clear) end
            local names = {}
            for k = 1, f:GetNumPoints() do names[k] = (f:GetPoint(k)) end
            out[i] = place(f) .. "," .. table.concat(names, "/")
        end
        for i = 1, #case do made[i]:Hide() end
        return table.concat(out, ";")
    end,
}

-- "scroll": the range and the place of a scroll child.
ns.areas.scroll = {
    make = function(one, pick)
        return { w = one({ 50, 100, 200 }), h = one({ 50, 100, 200 }), cw = one({ 10, 50, 100, 250 }), ch = one({ 10, 50, 100, 250 }), scale = one({ 1, 1, 0.5, 2 }),
            point = pick(3) == 1 and { one(POINTS), one({ -10, 0, 20 }), one({ -10, 0, 20 }) }, inner = pick(2) == 1 and { one({ 20, 120 }), one({ 20, 300 }), one({ -30, 0, 40 }) },
            v = one({ 0, 15, 60, 500 }), x = one({ 0, 15, 60 }), late = pick(2) == 1 }
    end,
    run = function(c)
        local s, child = CreateFrame("ScrollFrame", nil, box()), nil
        s:SetSize(c.w, c.h); s:SetPoint("TOPLEFT", 20, -20)
        child = CreateFrame("Frame", nil, s)
        child:SetSize(c.cw, c.ch); child:SetScale(c.scale)
        if c.point then child:SetPoint(c.point[1], c.point[2], c.point[3]) end
        s:SetScrollChild(child)
        local i
        if c.inner then i = CreateFrame("Frame", nil, child); i:SetSize(c.inner[1], c.inner[2]); i:SetPoint("TOPLEFT", c.inner[3], 0) end
        if not c.late then s:UpdateScrollChildRect() end
        s:SetVerticalScroll(c.v); s:SetHorizontalScroll(c.x)
        if c.late then s:UpdateScrollChildRect() end
        local out = { num(s:GetVerticalScrollRange()), num(s:GetHorizontalScrollRange()), num(s:GetVerticalScroll()), num(s:GetHorizontalScroll()), place(child), i and place(i) or "" }
        s:Hide()
        return table.concat(out, ";")
    end,
}

-- "visible": the order of OnShow and OnHide while frames show, hide and change their parent. A handler can change another frame.
ns.areas.visible = {
    make = function(one, pick)
        local case = { parents = {}, hidden = {}, ops = {} }
        for i = 1, 4 do case.parents[i] = pick(i) - 1; case.hidden[i] = pick(3) == 1 end
        for k = 1, pick(4) + 1 do
            local i = pick(4)
            case.ops[k] = { i, one({ "Show", "Hide", "SetShown", "SetParent" }), pick(i) - 1, pick(2) == 1 }
        end
        if pick(2) == 1 then case.react = { pick(4), one({ "OnShow", "OnHide" }), pick(4), one({ "Show", "Hide" }) } end
        return case
    end,
    run = function(c)
        local top, log, f = CreateFrame("Frame", nil, box()), {}, {}
        f[0] = top
        for i = 1, 4 do
            f[i] = CreateFrame("Frame", nil, f[c.parents[i]])
            f[i]:SetShown(not c.hidden[i])
        end
        local reacted
        for i = 1, 4 do
            for _, script in ipairs({ "OnShow", "OnHide" }) do
                f[i]:SetScript(script, function(self)
                    log[#log + 1] = (script == "OnShow" and "s" or "h") .. i .. (self:IsVisible() and "v" or "") .. (self:IsShown() and "" or "x")
                    if c.react and not reacted and c.react[1] == i and c.react[2] == script then reacted = true; f[c.react[3]][c.react[4]](f[c.react[3]]) end
                end)
            end
        end
        for _, op in ipairs(c.ops) do
            local self = f[op[1]]
            if op[2] == "SetParent" then self:SetParent(f[op[3]]) elseif op[2] == "SetShown" then self:SetShown(op[4]) else self[op[2]](self) end
            log[#log + 1] = "|"
        end
        local out = {}
        for i = 1, 4 do out[i] = (f[i]:IsShown() and "1" or "0") .. (f[i]:IsVisible() and "1" or "0"); f[i]:SetScript("OnShow", nil); f[i]:SetScript("OnHide", nil) end
        top:Hide()
        return table.concat(log, " ") .. ";" .. table.concat(out, ",")
    end,
}

-- "values": sliders and status bars keep a value inside their limits, and tell when it changes.
ns.areas.values = {
    make = function(one, pick)
        local case = { kind = one({ "Slider", "StatusBar" }), ops = {} }
        for k = 1, pick(5) + 2 do
            local low = one({ -10, 0, 0, 5 })
            case.ops[k] = one({ { "SetMinMaxValues", low, low + one({ 0, 1, 10, 100 }) }, { "SetValue", one({ -20, 0, 0.4, 3, 7.5, 50, 1000 }) }, { "SetValue", one({ 1, 2, 5, 9.9 }) },
                case.kind == "Slider" and { "SetValueStep", one({ 0, 1, 2.5, 4 }) } or { "SetValue", 6 }, case.kind == "Slider" and { "SetObeyStepOnDrag", pick(2) == 1 } or { "SetValue", 0 } })
        end
        return case
    end,
    run = function(c)
        local f, log = CreateFrame(c.kind, nil, box()), {}
        local function short(v) return ("%.2f"):format(v + 0.0013) end
        f:SetScript("OnValueChanged", function(_, v) log[#log + 1] = "v" .. short(v) end)
        if f:HasScript("OnMinMaxChanged") then f:SetScript("OnMinMaxChanged", function(_, a, b) log[#log + 1] = "m" .. short(a) .. "/" .. short(b) end) end
        for _, op in ipairs(c.ops) do f[op[1]](f, op[2], op[3]); log[#log + 1] = "=" .. (f:GetValue() and short(f:GetValue()) or "nil") end
        local a, b = f:GetMinMaxValues()
        f:Hide()
        return table.concat(log, " ") .. ";" .. (a and short(a) or "nil") .. "," .. (b and short(b) or "nil")
    end,
}
