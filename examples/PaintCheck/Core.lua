-- Draws a gradient, two edit boxes and three text shadows, for the browser preview.
local _, ns = ...
local panel = CreateFrame("Frame", "PaintCheckPanel", UIParent)
panel:SetSize(320, 240)
panel:SetPoint("CENTER")
ns.panel = panel

local function place(region, width, height, y)
    region:SetSize(width, height)
    region:SetPoint("TOPLEFT", 20, y)
    return region
end

-- A solid white texture that takes its colors from a gradient: dark at the bottom, orange at the top.
ns.gradient = place(panel:CreateTexture(nil, "ARTWORK"), 200, 24, -10)
ns.gradient:SetColorTexture(1, 1, 1, 1)
ns.gradient:SetGradient("VERTICAL", CreateColor(0.2, 0.1, 0, 1), CreateColor(1, 0.5, 0, 1))

-- Blue on the left, green on the right.
ns.across = place(panel:CreateTexture(nil, "ARTWORK"), 200, 16, -192)
ns.across:SetColorTexture(1, 1, 1, 1)
ns.across:SetGradient("HORIZONTAL", CreateColor(0, 0, 1, 1), CreateColor(0, 1, 0, 1))

-- One color after a gradient replaces it.
ns.replaced = place(panel:CreateTexture(nil, "ARTWORK"), 200, 10, -38)
ns.replaced:SetColorTexture(1, 1, 1, 1)
ns.replaced:SetGradient("HORIZONTAL", CreateColor(0, 0, 0, 1), CreateColor(1, 1, 1, 1))
ns.replaced:SetVertexColor(1, 1, 1, 1)

-- An edit box without a template shows only what the addon draws.
ns.plain = place(CreateFrame("EditBox", "PaintCheckPlain", panel), 200, 20, -54)
ns.plain:SetFont("Fonts\\FRIZQT__.TTF", 12, "")
ns.plain:SetAutoFocus(false)
ns.plain:SetText("Own art")
ns.plainArt = ns.plain:CreateTexture(nil, "BACKGROUND")
ns.plainArt:SetAllPoints()
ns.plainArt:SetColorTexture(0, 0.3, 0.6, 1)

ns.stock = place(CreateFrame("EditBox", "PaintCheckStock", panel, "InputBoxTemplate"), 200, 20, -80)
ns.stock:SetAutoFocus(false)
ns.stock:SetText("Stock art")

local function label(text, y)
    local line = place(panel:CreateFontString(nil, "OVERLAY"), 200, 16, y)
    line:SetFont("Fonts\\FRIZQT__.TTF", 14, "")
    line:SetText(text)
    return line
end
ns.noShadow = label("No shadow", -110)
-- Forever draws this shadow. Classic Era does not, because the text has no font object.
ns.ownShadow = label("Red shadow", -130)
ns.ownShadow:SetShadowColor(1, 0, 0, 0.5)
ns.ownShadow:SetShadowOffset(2, -3)

local font = CreateFont("PaintCheckFont")
font:SetFont("Fonts\\FRIZQT__.TTF", 14, "")
font:SetShadowColor(0, 0, 1, 1)
font:SetShadowOffset(1, -2)
ns.fontShadow = place(panel:CreateFontString(nil, "OVERLAY"), 200, 16, -150)
ns.fontShadow:SetFontObject(font)
ns.fontShadow:SetText("Font shadow")
-- A copy of a game font keeps the shadow color when the text moves the shadow.
local copy = CreateFont("PaintCheckCopy")
copy:CopyFontObject(QuestTitleFont)
ns.movedShadow = place(panel:CreateFontString(nil, "OVERLAY"), 140, 16, -150)
ns.movedShadow:SetPoint("TOPLEFT", 170, -150)
ns.movedShadow:SetFontObject(copy)
ns.movedShadow:SetText("Moved shadow")
ns.movedShadow:SetShadowOffset(2, -2)
ns.gameFont = place(panel:CreateFontString(nil, "OVERLAY", "GameFontNormal"), 200, 16, -170)
ns.gameFont:SetText("Game font")
ns.tooltipFont = place(panel:CreateFontString(nil, "OVERLAY", "GameTooltipText"), 140, 16, -170)
ns.tooltipFont:SetPoint("TOPLEFT", 170, -170)
ns.tooltipFont:SetText("Tooltip font")
ns.redGameFont = place(panel:CreateFontString(nil, "OVERLAY", "GameFontNormal"), 200, 16, -212)
ns.redGameFont:SetText("Red on game font")
ns.redGameFont:SetShadowColor(1, 0, 0, 1)
ns.redGameFont:SetShadowOffset(2, -3)

-- A backdrop of the game's plain white square: dark blue up to the insets, with a gold border.
local white = "Interface\\Buttons\\WHITE8X8"
ns.backdrop = place(CreateFrame("Frame", "PaintCheckBackdrop", panel, "BackdropTemplate"), 70, 40, -10)
ns.backdrop:SetPoint("TOPLEFT", 235, -10)
ns.backdrop:SetBackdrop({ bgFile = white, edgeFile = white, edgeSize = 2, insets = { left = 2, right = 2, top = 2, bottom = 2 } })
ns.backdrop:SetBackdropColor(0, 0, 0.4, 1)
ns.backdrop:SetBackdropBorderColor(1, 0.8, 0, 1)
-- A background only: the border pieces exist, but draw nothing.
ns.background = place(CreateFrame("Frame", "PaintCheckBackground", panel, "BackdropTemplate"), 70, 30, -56)
ns.background:SetPoint("TOPLEFT", 235, -56)
ns.background:SetBackdrop({ bgFile = white })
ns.background:SetBackdropColor(0.4, 0, 0, 1)

-- One image in two colors. The second one had a solid color before, which the image replaces.
local function dot(x, r, g, b, solid)
    local t = place(panel:CreateTexture(nil, "ARTWORK"), 20, 20, -92)
    t:SetPoint("TOPLEFT", x, -92)
    if solid then t:SetColorTexture(0, 0, 0, 1) end
    t:SetTexture(white)
    t:SetVertexColor(r, g, b, 1)
    return t
end
ns.green = dot(235, 0, 0.8, 0)
ns.gold = dot(260, 1, 0.8, 0, true)
