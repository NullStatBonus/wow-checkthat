-- Auction tabs are defined by load-on-demand XML outside the frame census.
-- The two auction-specific wrappers add scripts. Only their shared layout is needed.
local root, job = ...
local era = job.client == "era"
local name = era and "AuctionTabTemplate" or "AuctionHouseFrameDisplayModeTabTemplate"
local base = era and "CharacterFrameTabButtonTemplate" or "PanelTabButtonTemplate"
local function read(path, wanted)
    if not job.source then return end
    local file = io.open(job.source .. "/Interface/AddOns/" .. path, "rb")
    if not file then return end
    local text = file:read("*a")
    file:close()
    local X = assert(loadfile(root .. "/tests/fake_xml.lua"))("visual")
    for _, item in ipairs(X.items(X.parse(text, true), true, true, true)) do
        if item.def and item.def.name == wanted then return item.def end
    end
end

local ok, layout = pcall(read, era and "Blizzard_FrameXML/Classic/CharacterFrameTemplates.xml"
    or "Blizzard_SharedXML/Mainline/SharedUIPanelTemplates.xml", base)
local found, panel = pcall(read, "Blizzard_SharedXML/SecureUIPanelTemplates.xml", "UIPanelButtonNoTooltipTemplate")
local slices = {}
for _, part in ipairs(found and panel and panel.children or {}) do
    if part.parentKey and part.art and part.art.file and part.art.uv then slices[part.parentKey] = part.art end
end
-- Era loads the stock layout for resize. Forever only needs its omitted art here.
local function stockLayout(frames)
    local tab = era and rawget(frames.templates8 or {}, "PanelTabButtonTemplate") or (not era and ok and layout)
    local parts = {}
    for _, part in ipairs(tab and tab.children or {}) do
        if part.type == "Texture" and part.parentKey and part.atlas then
            parts[#parts + 1] = { key=part.parentKey, atlas=part.atlas, art=part.art, layer=part.drawLayer }
        end
    end
    return parts, tab or {}
end
return function(H, st)
    local templates = st.frames.addonTemplates
    if templates[name] then return end
    local source = ok and layout or (st.frames.templates8 and st.frames.templates8[base])
    if not source then return end
    local tab = {size = source.size, parentArray = source.parentArray, children = {}}
    if not (ok and layout) then tab.visualApprox = "Census tab layout" end
    for _, part in ipairs(source.children or {}) do
        if part.type == "Texture" or part.type == "FontString" then
            -- Copy only presentation fields. Never install scripts, mixins or nested widgets.
            local c = {type=part.type, size=part.size, name=part.name, anchors=part.anchors,
                parentKey=part.parentKey, parentArray=part.parentArray, drawLayer=part.drawLayer,
                part=part.part, atlas=part.atlas, art=part.art}
            if c.type == "FontString" then
                c.visualLabel, c.parentKey = true, "Text"
            elseif c.drawLayer == "HIGHLIGHT" or (c.parentKey or c.name or ""):match(era and "Disabled$" or "Active$") then
                c.hiddenSet, c.hidden = true, true
            end
            tab.children[#tab.children + 1] = c
        end
    end
    templates[name] = tab
end, slices, stockLayout
