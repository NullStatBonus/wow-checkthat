-- Both tracks share Blizzard_TextStatusBar, Blizzard_SharedXML/SmoothStatusBar.lua
-- and Blizzard_UnitFrame/Shared/StatusBarOverlaySegment.lua.
local st, installed = ...
local function bind(name, methods)
    local target = rawget(_G, name)
    if not target then return end
    for key, fn in pairs(methods) do
        local path = name .. "." .. key
        if st.generated[path] and target[key] == st.generated[path] then
            target[key] = fn
            installed[#installed+1] = path
            st.generated[path], st.installedFrom[path] = nil, "fake_status.lua"
        end
    end
end

local smooth, targets, ticker = {}, {}
local function tick()
    for bar, target in pairs(targets) do
        local lo, hi = bar:GetMinMaxValues()
        target = math.max(lo, math.min(target, hi))
        local value = FrameDeltaLerp(bar:GetValue(), target, .25)
        if hi <= lo or math.abs(value - target) < (hi - lo) * .00001 then
            targets[bar], value = nil, target
        end
        bar:SetValue(value)
    end
    if not next(targets) then ticker:Cancel(); ticker = nil end
end
function smooth:SetSmoothedValue(value)
    targets[self] = value
    -- Only tick while at least one bar needs an update.
    if value and not ticker then ticker = C_Timer.NewTicker(0, tick) end
end
function smooth:ResetSmoothedValue(value)
    local target = value or targets[self]
    targets[self] = nil
    if target then self:SetValue(target) end
end
function smooth:SetMinMaxSmoothedValue(lo, hi)
    self:SetMinMaxValues(lo, hi)
    if targets[self] and hi ~= 0 and self.lastSmoothedMax and self.lastSmoothedMax ~= 0 then
        targets[self] = targets[self] * (hi / self.lastSmoothedMax)
    end
    self.lastSmoothedMin, self.lastSmoothedMax = lo, hi
end
bind("SmoothStatusBarMixin", smooth)

local text = {}
function text:InitializeTextStatusBar()
    self:RegisterEvent("CVAR_UPDATE")
    self.lockShow = 0
    if self.controlsShownState == nil then self.controlsShownState = true end
    Settings.SetOnValueChangedCallback("PROXY_STATUS_TEXT", function() self:UpdateTextString() end)
    if self.Spark then self.Spark:Initialize(self) end
end
function text:SetBarText(center, left, right)
    if not center then return end
    self.TextString = center
    if left then self.LeftText = left end
    if right then self.RightText = right end
end
function text:SetBarTextPrefix(prefix) if self.TextString then self.prefix = prefix end end
function text:SetBarTextZeroText(zero) if self.TextString then self.zeroText = zero end end
function text:SetForceShow(force)
    self.forceShow = force
    self:UpdateTextString()
end
function text:TextStatusBarOnEvent(event, name, value)
    if event ~= "CVAR_UPDATE" or not self.cvar or name ~= self.cvar then return end
    if self.TextString then
        if (value == "1" and self.textLockable) or self.forceShow then self.TextString:Show()
        elseif self.lockShow == 0 then self.TextString:Hide() end
    end
    self:UpdateTextString()
end
function text:UpdateTextString()
    if self.TextString then self:UpdateTextStringWithValues(self.TextString, self:GetValue(), self:GetMinMaxValues()) end
end
function text:GetNumericDisplay(value, maximum)
    if self.disableMaxValue then return value end
    return value .. " / " .. maximum
end
local function locked(bar) return bar.cvar and GetCVar(bar.cvar) == "1" and bar.textLockable end
function text:UpdateTextStringWithValues(center, value, minimum, maximum)
    local left, right = self.LeftText, self.RightText
    if left and right then
        left:SetText(""); right:SetText("")
        left:Hide(); right:Hide()
    end
    if self.pauseUpdates or (tonumber(maximum) == maximum and maximum <= 0) then
        center:Hide()
        center:SetText("")
        if not self.alwaysShow and self.controlsShownState == true then self:Hide()
        elseif self:GetValue() ~= 0 then self:SetValue(0) end
        return
    end
    if self.controlsShownState == true then self:Show() end
    local persistent = locked(self)
    if not (persistent or self.forceShow or ((self.lockShow or 0) > 0 and not self.forceHideText)) then
        center:SetText("")
        center:Hide()
        return
    end
    center:Show()
    if value == 0 and self.zeroText then
        center:SetText(self.zeroText)
        self.isZero = 1
        return
    end
    self.isZero = nil
    local current, max
    if self.numericDisplayTransformFunc then current, max = self.numericDisplayTransformFunc(value, maximum)
    else
        local formatNumber = self.capNumericDisplay and AbbreviateLargeNumbers or BreakUpLargeNumbers
        current, max = formatNumber(value), formatNumber(maximum)
    end
    local prefix = self.prefix and (self.alwaysPrefix or not persistent)
    local mode = GetCVar("statusTextDisplay")
    if self.showNumeric then mode = self.showPercentage and "BOTH" or "NUMERIC"
    elseif self.showPercentage then mode = "PERCENT" end
    if self.disablePercentages and mode == "PERCENT" then mode = "NUMERIC" end
    if maximum <= 0 or mode == "NUMERIC" or mode == "NONE" then
        local label = self:GetNumericDisplay(current, max)
        center:SetText(prefix and self.prefix .. " " .. label or label)
    elseif mode == "BOTH" then
        local pct = math.ceil(value / maximum * 100) .. "%"
        if left and right then
            if not self.disablePercentages and (not self.powerToken or self.powerToken == "MANA") then
                left:SetText(pct)
                left:Show()
            end
            right:SetText(current)
            right:Show()
            center:Hide()
            center:SetText("")
        else
            local label = self:GetNumericDisplay(current, max)
            center:SetText(self.disablePercentages and label or "(" .. pct .. ") " .. label)
        end
    elseif mode == "PERCENT" then
        local pct = math.ceil(value / maximum * 100) .. "%"
        center:SetText(prefix and self.prefix .. " " .. pct or pct)
    end
end
function text:ShowStatusBarText()
    if not self.TextString then return end
    if not self.forceHideText then self.TextString:Show() end
    self.lockShow = (self.lockShow or 0) + 1
    self:UpdateTextString()
end
function text:HideStatusBarText()
    if not self.TextString then return end
    self.lockShow = math.max(0, (self.lockShow or 0) - 1)
    self.TextString:SetShown(self.lockShow > 0 or self.isZero == 1 or locked(self) or self.forceShow)
    self:UpdateTextString()
end
function text:OnStatusBarEnter()
    self:ShowStatusBarText()
    self:UpdateTextString()
end
function text:OnStatusBarLeave()
    self:HideStatusBarText()
    GameTooltip:Hide()
end
function text:OnStatusBarValueChanged()
    self:UpdateTextString()
    if self.Spark then self.Spark:OnBarValuesUpdated(self) end
end
function text:OnStatusBarMinMaxChanged()
    if self.Spark then self.Spark:OnBarValuesUpdated(self) end
end
bind("TextStatusBarMixin", text)

local spark = {}
function spark:Initialize(bar) self.statusBar = bar end
function spark:SetVisuals(info)
    if not (info and info.atlas) then
        self.visualInfo, self.isActive = nil, false
        self:Hide()
        return
    end
    self.visualInfo, self.isActive = info, true
    self:ClearAllPoints()
    self:SetPoint("RIGHT", self.statusBar:GetStatusBarTexture(), "RIGHT", info.xOffset or 0, 0)
    self:SetAtlas(info.atlas, true)
    self:UpdateSize()
    self:UpdateShown()
end
function spark:GetIsActive() return self.isActive end
function spark:OnBarValuesUpdated() if self.isActive then self:UpdateShown() end end
function spark:UpdateShown()
    if not self.isActive or self.isForceHidden then self:Hide(); return end
    local value = self.statusBar:GetValue()
    local lo, hi = self.statusBar:GetMinMaxValues()
    self:SetShown(value > lo and (value < hi or self.visualInfo.showAtMax))
end
function spark:UpdateSize()
    if not self.isActive then return end
    local h = self.visualInfo.barHeight
    local scale = h and self.statusBar:GetStatusBarTexture():GetHeight() / h or 1
    self:SetScale(scale > 0 and scale or 1)
end
bind("TextStatusBarSparkMixin", spark)

local segment = {}
function segment:OnLoad()
    if self.fillAtlas then self.Fill:SetAtlas(self.fillAtlas, false)
    elseif self.fillTexture then self.Fill:SetTexture(self.fillTexture) end
    if self.fillColor then self.Fill:SetVertexColor(self.fillColor:GetRGBA()) end
end
function segment:Initialize()
    if self.initialized then return end
    self.statusBar = self.statusBar or self:GetParent()
    local bar = self.statusBar
    local texture = bar and bar.GetStatusBarTexture and bar:GetStatusBarTexture()
    if not texture then return end
    local layer, sub = texture:GetDrawLayer()
    self.Fill:SetDrawLayer(layer, sub + 1)
    for _, overlay in ipairs(self.fillOverlays or {}) do overlay:SetDrawLayer(layer, sub + 2) end
    self.initialized = true
end
function segment:SetStatusBar(bar)
    self.statusBar = bar
    self:Initialize()
end
function segment:SetFillColor(color)
    self.fillColor = color
    self.Fill:SetVertexColor(color:GetRGBA())
end
function segment:UpdateFillPosition(previous, value, offset)
    self:Initialize()
    if not self.initialized or value == 0 then self:Hide(); return previous end
    local width, height = self.statusBar:GetSize()
    local _, maximum = self.statusBar:GetMinMaxValues()
    local size, dx = value / maximum * width, width * (offset or 0)
    self.FillMask:ClearAllPoints()
    self.FillMask:SetPoint("TOPLEFT", previous, "TOPRIGHT", dx, 0)
    self.FillMask:SetPoint("BOTTOMLEFT", previous, "BOTTOMRIGHT", dx, 0)
    self.FillMask:SetWidth(size)
    self:Show()
    if self.TiledOverlay then
        self.TiledOverlay:SetTexCoord(0, size / self.tiledOverlaySize, 0, height / self.tiledOverlaySize)
        self.TiledOverlay:Show()
    end
    return self.FillMask
end
bind("StatusBarOverlaySegmentMixin", segment)
