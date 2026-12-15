-- SharedXML SecureUtil, DialogTemplates, UIButtonTemplate, IconButtonTemplate
-- and Blizzard_Menu MenuTemplates. Bind inherited methods only where captured.
local st, installed, era = ...
local g = _G
local function bind(names,methods)
    for name in names:gmatch("%S+") do
        local t = name == "_G" and g or rawget(g,name)
        if t then
            for k,fn in pairs(methods) do
                local path = name == "_G" and k or name.."."..k
                if st.generated[path] and t[k] == st.generated[path] then
                    t[k] = fn
                    installed[#installed+1] = path
                    st.generated[path],st.installedFrom[path] = nil,"fake_textspan.lua"
                end
            end
        end
    end
end
-- Wrapped text setters delegate to the widget implementation without
-- re-entering the mixin. Only expose methods in this client's surface.
bind("_G",{
    GetFontStringMetatable=st.frames.fontStringMetatable,
    GetTextureMetatable=st.frames.textureMetatable,
    GameTooltip_ShowDisabledTooltip=function(t,owner,text,anchor,x,y)
        t:SetOwner(owner,anchor,x,y)
        g.GameTooltip_SetTitle(t,text,g.RED_FONT_COLOR,true)
        t:Show()
    end,
})
local shrink = {}
function shrink:SetFontObjectsToTry(...)
    self.fontObjectsToTry = {...}
    if self:GetText() then self:ApplyFontObjects() end
end
function shrink:ApplyFontObjects()
    assert(self.fontObjectsToTry,"No fonts applied to ShrinkUntilTruncateFontStringMixin, call SetFontObjectsToTry first")
    for _,font in ipairs(self.fontObjectsToTry) do
        self:SetFontObject(font)
        if not self:IsTruncated() then break end
    end
end
local scaling = {}
function scaling:SetMinLineHeight(n)
    self.minLineHeight = n
    self:ScaleTextToFit()
end
function scaling:ScaleTextToFit()
    local base = self.baseLineHeight or g.Round(self:GetLineHeight())
    self.baseLineHeight = base
    local width = self:GetUnboundedStringWidth()/self:GetTextScale()
    local minimum, height = self.minLineHeight or 10, base
    if width > 0 then
        local lines = self:GetMaxLines()
        if lines == 0 then lines = g.Round(self:GetHeight()/(base+self:GetSpacing())) end
        local ratio = self:GetWidth()*lines/width
        if ratio < 1 then height = math.max(minimum,g.Round(ratio*base)) end
    end
    while height >= minimum and height > 0 do
        self:SetTextScale(height/base)
        if not self:IsTruncated() then break end
        height = height-1
    end
end
for _,method in ipairs({"SetText","SetFormattedText"}) do
    shrink[method] = function(self,...)
        if not self:GetFont() then
            assert(self.fontObjectsToTry,"No fonts applied to ShrinkUntilTruncateFontStringMixin, call SetFontObjectsToTry first")
            self:SetFontObject(self.fontObjectsToTry[1])
        end
        st.frames.fontStringMetatable().__index[method](self,...)
        self:ApplyFontObjects()
    end
    scaling[method] = function(self,...)
        st.frames.fontStringMetatable().__index[method](self,...)
        self:ScaleTextToFit()
    end
end
bind("ShrinkUntilTruncateFontStringMixin",shrink)
bind("AutoScalingFontStringMixin",scaling)
local header = {}
function header:OnLoad() if self.textString then self:Setup(self.textString) end end
function header:Setup(s) self.Text:SetText(s); self:UpdateWidth() end
function header:SetHeaderFont(font) self.Text:SetFontObject(font); self:UpdateWidth() end
function header:UpdateWidth() self:SetWidth(self.Text:GetWidth()+self.headerTextPadding) end
bind("DialogHeaderMixin",header)

local button = {}
function button:InitButton()
    if self.buttonArtKit then self:SetButtonArtKit(self.buttonArtKit) end
    self:SetDisabledTooltip(self.disabledTooltip)
end
function button:SetButtonArtKit(kit)
    self.buttonArtKit = kit
    self:SetNormalAtlas(kit)
    self:SetPushedAtlas(kit.."-Pressed")
    self:SetDisabledAtlas(kit.."-Disabled")
    self:SetHighlightAtlas(kit.."-Highlight")
end
function button:SetOnClickHandler(fn,sound) self.onClickHandler,self.onClickSoundKit = fn,sound end
function button:GetOnClickSoundKit() return self.onClickSoundKit end
function button:OnClick(...)
    g.PlaySound(self.onClickSoundKit or g.SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
    if self.onClickHandler then self.onClickHandler(self,...) end
end
function button:SetOnEnterHandler(fn) self.onEnterHandler = fn end
function button:SetTooltipInfo(title,body) self.tooltipTitle,self.tooltipText = title,body end
function button:SetTooltipAnchor(anchor,x,y)
    self.tooltipAnchor,self.tooltipOffsetX,self.tooltipOffsetY = anchor,x,y
end
function button:SetDisabledTooltip(text,anchor,x,y)
    self.disabledTooltip,self.disabledTooltipAnchor = text,anchor
    self.disabledTooltipOffsetX,self.disabledTooltipOffsetY = x,y
    if text then self:SetMotionScriptsWhileDisabled(true) end
end
function button:OnEnter()
    self:RunCustomTextFormatter()
    if self.onEnterHandler and self.onEnterHandler(self) then return end
    if self:IsEnabled() then
        if self.tooltipTitle or self.tooltipText then
            local t = g.GetAppropriateTooltip()
            t:SetOwner(self,self.tooltipAnchor or "ANCHOR_RIGHT",self.tooltipOffsetX,self.tooltipOffsetY)
            if self.tooltipTitle then g.GameTooltip_SetTitle(t,self.tooltipTitle,self.tooltipTitleColor) end
            if self.tooltipText then g.GameTooltip_AddColoredLine(t,self.tooltipText,self.tooltipTextColor or g.NORMAL_FONT_COLOR,not self.tooltipDisableWrapText) end
            t:Show()
        end
    elseif self.disabledTooltip then
        g.GameTooltip_ShowDisabledTooltip(g.GetAppropriateTooltip(),self,self.disabledTooltip,
            self.disabledTooltipAnchor or "ANCHOR_RIGHT",self.disabledTooltipOffsetX,self.disabledTooltipOffsetY)
    end
end
function button:OnLeave()
    self:RunCustomTextFormatter()
    local t = g.GetAppropriateTooltip()
    if t then t:Hide() end
end
local events = {"OnEnable","OnDisable"}
function button:SetCustomTextFormatter(fn)
    if self.customTextFormatter then self:ClearCustomTextFormatter() end
    self.customTextFormatter = fn
    for _,ev in ipairs(events) do
        local old = self:GetScript(ev)
        self["original"..ev.."Script"] = old
        self:SetScript(ev,function(...)
            if old then old(...) end
            self.RunCustomTextFormatter(...)
        end)
    end
    self:RunCustomTextFormatter()
end
function button:ClearCustomTextFormatter()
    self.customTextFormatter = nil
    for _,ev in ipairs(events) do
        local key = "original"..ev.."Script"
        if self[key] then self:SetScript(ev,self[key]) end
        self[key] = nil
    end
end
function button:RunCustomTextFormatter()
    if self.customTextFormatter then
        self.Text:SetText(self.customTextFormatter(self,self:IsEnabled(),self:IsMouseMotionFocus()))
        self:SetWidth(self:GetTextWidth()+20)
    end
end
bind("UIButtonMixin IconButtonMixin SquareIconButtonMixin",button)
local icon = {}
function icon:OnLoad()
    if self.icon then self:SetIcon(self.icon)
    elseif self.iconAtlas then self:SetAtlas(self.iconAtlas,self.useAtlasSize) end
    if self.useIconAsHighlight then
        if self.icon then self:SetHighlightTexture(self.icon,"ADD")
        elseif self.iconAtlas then self:SetHighlightAtlas(self.iconAtlas,"ADD") end
        local h = self:GetHighlightTexture()
        h:SetPoint("TOPLEFT",self.Icon,"TOPLEFT")
        h:SetPoint("BOTTOMRIGHT",self.Icon,"BOTTOMRIGHT")
    end
    if self.iconSize then self.Icon:SetSize(self.iconSize,self.iconSize)
    elseif self.iconWidth then self.Icon:SetSize(self.iconWidth,self.iconHeight) end
end
function icon:SetIcon(v) self.Icon:SetTexture(v) end
function icon:SetAtlas(v,size) self.Icon:SetAtlas(v,size) end
function icon:SetEnabledState(on) self:SetEnabled(on); self.Icon:SetDesaturated(not on) end
bind("IconButtonMixin SquareIconButtonMixin",icon)
for _,name in ipairs({"IconButtonMixin","SquareIconButtonMixin"}) do
    local square = name == "SquareIconButtonMixin"
    bind(name,{
        OnMouseDown=function(self)
            if self:IsEnabled() then self.Icon:SetPoint("CENTER",self,"CENTER",square and -2 or 1,-1) end
        end,
        OnMouseUp=function(self) self.Icon:SetPoint("CENTER",self,"CENTER",square and -1 or 0,0) end,
    })
end
bind("SelectableButtonMixin",{
    SetTreeID=function(self,id) self.treeID=id; self:Update() end,
    GetTreeID=function(self) return self.treeID end,
})

local text = {}
function text:OnLoad() if self.text then self:SetText(self.text) end end
function text:GetText() return self.text end
text.GetUpdateText = text.GetText
function text:SetText(value) self.text = value; self:UpdateText() end
function text:UpdateText()
    self.Text:SetText(self:GetUpdateText())
    if self.resizeToText then
        local w = self.Text:GetUnboundedStringWidth() + (self.resizeToTextPadding or 0)
        if self.resizeToTextMaxWidth then w = math.min(w,self.resizeToTextMaxWidth) end
        if self.resizeToTextMinWidth then w = math.max(w,self.resizeToTextMinWidth) end
        self:SetWidth(w)
    end
end
function text:UpdateToMenuSelections() self:UpdateText() end
bind("DropdownTextMixin",text)
local sel = {SetText=text.SetText,GetText=text.GetText,UpdateText=text.UpdateText}
function sel:OnLoad()
    text.OnLoad(self)
    self:SetSelectionTranslator(g.MenuUtil.GetElementText)
end
function sel:GetUpdateText() return self.text or self.defaultText end
function sel:GetDefaultText() return self.defaultText end
function sel:SetDefaultText(v) self.defaultText = v; self:UpdateText() end
function sel:SetSelectionTranslator(fn) self.selectionTranslator = fn end
function sel:SetSelectionText(fn) self.selectionFunc = fn end
function sel:OverrideText(s)
    if s then self.disableSelectionText = true; self:SetText(s) end
end
function sel:UpdateToMenuSelections(menu,rows)
    if self.disableSelectionText then return end
    if not rows and menu then rows = g.MenuUtil.GetSelections(menu) end
    local label
    if self.selectionFunc then label = self.selectionFunc(rows) end
    if label == nil and rows then
        local parts = {}
        for _,row in ipairs(rows) do
            if not row:IsSelectionIgnored() then parts[#parts+1] = self.selectionTranslator(row) end
        end
        if #parts > 0 then label = self.dontConcatenateText and parts[1] or table.concat(parts,g.LIST_DELIMITER) end
    end
    self:SetText(label or self.defaultText)
end
function sel:NarrationGetName()
    local s = self:GetText()
    return s and s ~= "" and s or self.narrationLabel
end
function sel:NarrationGetContext()
    if self:IsEnabled() then return g.NARRATION_OBJECT_DROPDOWN end
    return g.NARRATION_STATUS_DISABLED_FORMAT:format(g.NARRATION_OBJECT_DROPDOWN)
end
function sel:OnShow() self:GenerateMenu() end
function sel:SetTooltip(fn) self.tooltipFunc = fn end
function sel:ShouldShowTooltip() return self.Text:IsTruncated() or self.tooltipFunc end
function sel:ShowTooltip()
    g.MenuUtil.ShowTooltipEx(self,g.GetAppropriateTooltip(),self.tooltipFunc or function(t)
        g.GameTooltip_SetTitle(t,self.Text:GetText())
    end)
end
function sel:OnEnter()
    g.ButtonStateBehaviorMixin.OnEnter(self)
    if self:ShouldShowTooltip() then self:ShowTooltip() end
end
function sel:OnLeave()
    g.ButtonStateBehaviorMixin.OnLeave(self)
    g.MenuUtil.HideTooltipEx(self,g.GetAppropriateTooltip())
end
bind("DropdownSelectionTextMixin",sel)

local step = {}
function step:OnLoad()
    self.IncrementButton:SetPoint("LEFT",self.Dropdown,"RIGHT",self.incrementOffsetX or 4,0)
    self.DecrementButton:SetPoint("RIGHT",self.Dropdown,"LEFT",self.decrementOffsetX or -5,0)
    self.IncrementButton:SetScript("OnClick",function(...) self:OnIncrementClicked(...) end)
    self.DecrementButton:SetScript("OnClick",function(...) self:OnDecrementClicked(...) end)
    if not era then
        g.SmartNavigation_MarkFrameIgnored(self.IncrementButton)
        g.SmartNavigation_MarkFrameIgnored(self.DecrementButton)
    end
    self.Dropdown:RegisterCallback(g.DropdownButtonMixin.Event.OnUpdate,function(_,prev,nextRow)
        self:SetSteppersEnabled(prev ~= nil,nextRow ~= nil)
    end)
    if not era then
        g.SmartNavigation_MarkFrameIgnored(self.Dropdown)
        g.SmartNavigation_MarkFrameFocusable(self)
        g.SmartNavigation_SetCustomCursorAnchorPointForFrame(self,g.CreateAnchor("RIGHT",self.DecrementButton,"LEFT"))
    end
end
function step:SetEnabled(on) self.Dropdown:SetEnabled(on); self:UpdateSteppers() end
for _,dir in ipairs({"Increment","Decrement"}) do
    step[dir] = function(self) self.Dropdown[dir](self.Dropdown) end
    step["On"..dir.."Clicked"] = function(self)
        self[dir](self)
        g.PlaySound(g.SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
    end
end
function step:HideSteppers() step.SetSteppersShown(self,false) end
function step:ShowSteppers() step.SetSteppersShown(self,true) end
function step:SetSteppersShown(on)
    self.DecrementButton:SetShown(on)
    self.IncrementButton:SetShown(on)
end
function step:SetSteppersEnabled(prev,nextRow)
    local on = self.Dropdown:IsEnabled()
    self.DecrementButton:SetEnabled(on and prev)
    self.IncrementButton:SetEnabled(on and nextRow)
end
function step:UpdateSteppers()
    local prev,nextRow
    if self.Dropdown:IsEnabled() then prev,nextRow = self.Dropdown:CollectSelectionData() end
    self:SetSteppersEnabled(prev ~= nil,nextRow ~= nil)
end
bind("DropdownWithSteppersMixin",step)
local loadStep = step.OnLoad
function step:OnLoad()
    loadStep(self)
    if not era and not self.useDropdownWithSteppersDefaultSmartNavCursorAnchor then
        g.SmartNavigation_SetCustomCursorAnchorPointForFrame(self,g.CreateAnchor("RIGHT",self.Label,"LEFT"))
    end
end
function step:SetText(label) self.Label:SetText(label) end
bind("DropdownWithSteppersAndLabelMixin",step)

local stretch = {}
local silver = "Interface\\Buttons\\UI-Silver-Button-"
function stretch:SetTextures(texture)
    for _,key in ipairs({"TopLeft","TopRight","BottomLeft","BottomRight","TopMiddle","MiddleLeft","MiddleRight","BottomMiddle","MiddleMiddle"}) do
        self[key]:SetTexture(texture)
    end
end
function stretch:OnShow() self:SetTextures(silver.."Up") end
stretch.OnEnable = stretch.OnShow
local function press(self,down)
    if not self:IsEnabled() then return end
    self:SetTextures(silver..(down and "Down" or "Up"))
    local i = self.Icon
    if not i then return end
    if not era then
        i:AdjustPointsOffset(down and 1 or -1,down and -1 or 1)
    else
        if down and not i.oldPoint then
            local point,_,_,x,y = i:GetPoint(1)
            i.oldPoint,i.oldX,i.oldY = point,x,y
        end
        if down then i:SetPoint(i.oldPoint,i.oldX+1,i.oldY-1)
        else i:SetPoint(i.oldPoint,i.oldX,i.oldY) end
    end
end
function stretch:OnMouseDown() press(self,true) end
function stretch:OnMouseUp() press(self,false) end
function stretch:OnEnter()
    if self.tooltipText ~= nil then
        g.GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
        g.GameTooltip_SetTitle(g.GameTooltip,self.tooltipText)
        g.GameTooltip:Show()
    end
end
function stretch:OnLeave() if self.tooltipText ~= nil then g.GameTooltip:Hide() end end
bind("UIMenuButtonStretchMixin",stretch)
