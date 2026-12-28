-- Area "layout": two to four regions with one or two points each, on frames of this addon only.
local _, ns = ...
local POINTS = { "TOPLEFT", "TOP", "TOPRIGHT", "LEFT", "CENTER", "RIGHT", "BOTTOMLEFT", "BOTTOM", "BOTTOMRIGHT" }
local SIZES = { 0, 10, 25, 40, 100 } -- 0 = never set
local SCALES = { 1, 1, 0.5, 2, 1.25 }
local OFFSETS = { -30, -7, 0, 0, 5, 12 }
local KINDS = { "Frame", "Frame", "Frame", "Texture" }

local function make(one, pick)
    local case = {}
    for i = 1, pick(3) + 1 do
        local r = { kind = i == 1 and "Frame" or one(KINDS), w = one(SIZES), h = one(SIZES), scale = one(SCALES), points = {} }
        r.parent = pick(i) - 1 -- 0 = the box, else an earlier region
        if r.parent > 0 and case[r.parent].kind == "Texture" then r.parent = 0 end
        for k = 1, pick(2) do r.points[k] = { one(POINTS), pick(i) - 1, one(POINTS), one(OFFSETS), one(OFFSETS) } end
        case[i] = r
    end
    return case
end

local root
local function run(case)
    if not root then root = CreateFrame("Frame", nil, UIParent); root:SetSize(400, 300); root:SetPoint("BOTTOMLEFT", 300, 200) end
    local made, out, unit = { [0] = root }, {}, root:GetEffectiveScale()
    for i, r in ipairs(case) do
        local parent = made[r.parent]
        local f = r.kind == "Texture" and parent:CreateTexture() or CreateFrame("Frame", nil, parent)
        made[i] = f
        if r.kind == "Frame" and r.scale ~= 1 then f:SetScale(r.scale) end
        if r.w > 0 then f:SetWidth(r.w) end
        if r.h > 0 then f:SetHeight(r.h) end
        for _, p in ipairs(r.points) do f:SetPoint(p[1], made[p[2]], p[3], p[4], p[5]) end
    end
    -- Places in units of the box. The small shift keeps a rounding of the screen away from the middle between two tenths.
    local function text(v, by) return v and ("%.1f"):format(v * by + 0.0137) or "-" end
    for i, r in ipairs(case) do
        local f = made[i]
        local by = (r.kind == "Texture" and made[r.parent] or f):GetEffectiveScale() / unit
        local left, bottom = f:GetLeft(), f:GetBottom()
        out[i] = table.concat({ text(left and left - root:GetLeft() / by, by), text(bottom and bottom - root:GetBottom() / by, by), text(f:GetWidth(), 1), text(f:GetHeight(), 1),
            f:GetNumPoints() }, ",")
    end
    for i = 1, #case do made[i]:Hide() end
    return table.concat(out, ";")
end
ns.areas.layout = { make = make, run = run }
