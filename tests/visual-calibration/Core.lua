-- Temporary developer fixture. Inputs, geometry and assets use only ordinary widget APIs.
local _, ns = ...
local panel = CreateFrame("Frame", nil, UIParent)
ns.panel, ns.buttons = panel, {}
panel:SetSize(520, 402)
panel:SetPoint("CENTER")
panel:SetFrameStrata("DIALOG")
local background = panel:CreateTexture(nil, "BACKGROUND")
background:SetAllPoints(panel)
background:SetColorTexture(0, 0, 0, 1)

local function label(text, x, y, width)
    local f = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    f:SetPoint("TOPLEFT", panel, "TOPLEFT", x, -y)
    f:SetSize(width, 22)
    f:SetJustifyH("LEFT")
    f:SetText(text)
    return f
end
label("Visual calibration", 12, 8, 400)
local result = label("Last click: none", 12, 368, 400)

local function button(id, text, y, above)
    local b = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    ns.buttons[id] = b
    b:SetSize(208, 32)
    b:SetPoint("TOPLEFT", panel, "TOPLEFT", 282, -y)
    b:SetFrameLevel(panel:GetFrameLevel() + (above and 4 or 2))
    b:SetText(text)
    b:SetScript("OnClick", function(_, mouseButton)
        local batch = VisualCalibrationDB
        if not batch then return end
        local x, y = GetCursorPosition()
        batch.clicks[#batch.clicks + 1] = { id = id, button = mouseButton, cursor = { x, y } }
        result:SetText("Last click: " .. id)
    end)
    return b
end

label("1. Plain center", 12, 46, 256)
button("plain", "Plain", 40)
label("2. Higher level center", 12, 90, 256)
button("level-low", "Lower level", 84)
button("level-high", "Higher level", 84, true)
label("3. Mouse-disabled cover center", 12, 134, 256)
button("passive-low", "Behind passive", 128)
button("passive-high", "Passive cover", 128, true):EnableMouse(false)
label("4. Alpha-zero cover center", 12, 178, 256)
button("alpha-low", "Behind alpha zero", 172)
button("alpha-high", "Alpha zero", 172, true):SetAlpha(0)
label("5. Inset: left edge, then center", 12, 222, 256)
button("inset-low", "Behind inset", 216)
button("inset-high", "Inset (left 36)", 216, true):SetHitRectInsets(36, 0, 0, 0)

label("6. Clipped text and atlas", 12, 266, 256)
local clip = CreateFrame("Frame", nil, panel)
clip:SetSize(108, 26)
clip:SetPoint("TOPLEFT", panel, "TOPLEFT", 282, -260)
clip:SetClipsChildren(true)
local text = clip:CreateFontString(nil, "OVERLAY", "GameFontNormal")
ns.clipped = text
text:SetPoint("LEFT")
text:SetSize(208, 22)
text:SetJustifyH("LEFT")
text:SetText("Clipped at right edge")
local atlas = panel:CreateTexture(nil, "ARTWORK")
ns.atlas = atlas
atlas:SetSize(28, 28)
atlas:SetPoint("TOPLEFT", panel, "TOPLEFT", 432, -260)
atlas:SetAtlas("128-RedButton-ArrowDown")

-- Passive samples share the screenshots and need no additional player input.
local scroll = CreateFrame("ScrollFrame", nil, panel)
scroll:SetSize(112, 24)
scroll:SetPoint("TOPLEFT", panel, "TOPLEFT", 12, -316)
local content = CreateFrame("Frame", nil, scroll)
content:SetSize(112, 52)
scroll:SetScrollChild(content)
local sample = content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
sample:SetPoint("TOPLEFT")
sample:SetText("Top edge\nLower edge")
scroll:SetVerticalScroll(8)

local tab, template
if C_XMLUtil and C_XMLUtil.GetTemplateInfo then
    for _, name in ipairs({ "PanelTabButtonTemplate", "CharacterFrameTabButtonTemplate" }) do
        if C_XMLUtil.GetTemplateInfo(name) then
            template = name
            tab = CreateFrame("Button", "VisualCalibrationTab", panel, name)
            tab:SetPoint("TOPLEFT", panel, "TOPLEFT", 156, -312)
            tab:SetWidth(116)
            tab:SetText("Sample tab")
            tab:EnableMouse(false)
            break
        end
    end
end
if not tab then label("No tab template", 156, 316, 132) end

local base = CreateFrame("Frame", nil, panel)
base:SetPoint("TOPLEFT", panel, "TOPLEFT", 326, -316)
base:SetSize(142, 24)
base:SetFrameLevel(panel:GetFrameLevel() + 6)
local under = base:CreateFontString(nil, "OVERLAY", "GameFontNormal")
under:SetPoint("CENTER")
under:SetText("Lower stratum")
local cover = CreateFrame("Frame", nil, panel)
cover:SetParent(base)
cover:SetAllPoints(base)
cover:SetFrameStrata("TOOLTIP")
cover:SetFrameLevel(1)
local fill = cover:CreateTexture(nil, "BACKGROUND")
fill:SetAllPoints()
fill:SetColorTexture(0, 0, 0, 1)
local over = cover:CreateFontString(nil, "OVERLAY", "GameFontNormal")
over:SetPoint("CENTER")
over:SetText("Higher stratum")
panel:Hide()

local function geometry(f)
    return { rect = { f:GetRect() }, scale = f:GetEffectiveScale(), level = f:GetFrameLevel(),
        strata = f:GetFrameStrata(), alpha = f:GetEffectiveAlpha(), mouse = f:IsMouseEnabled(),
        insets = { f:GetHitRectInsets() } }
end

SLASH_VISUALCALIBRATION1 = "/ctvisualcal"
SlashCmdList.VISUALCALIBRATION = function()
    panel:Show()
    result:SetText("Last click: none")
    local version, build, _, interface = GetBuildInfo()
    VisualCalibrationDB = { format = 1, version = version, build = build, interface = interface,
        physical = { GetPhysicalScreenSize() }, viewport = { UIParent:GetSize() },
        screen = { GetScreenWidth(), GetScreenHeight() }, scale = UIParent:GetEffectiveScale(),
        panel = geometry(panel), buttons = {}, clicks = {},
        locale = GetLocale(),
        clip = { rect = { clip:GetRect() }, text = { text:GetRect() }, value = text:GetText(),
            font = { text:GetFont() }, width = text:GetStringWidth() },
        scroll = { rect = { scroll:GetRect() }, content = { content:GetRect() },
            contentHeight = content:GetHeight(), offset = scroll:GetVerticalScroll() },
        tab = tab and { template = template, rect = { tab:GetRect() } } or { unavailable = true },
        stack = { base = geometry(base), cover = geometry(cover) },
        atlas = { name = atlas:GetAtlas(), rect = { atlas:GetRect() }, texCoord = { atlas:GetTexCoord() } } }
    for id, b in pairs(ns.buttons) do VisualCalibrationDB.buttons[id] = geometry(b) end
end
