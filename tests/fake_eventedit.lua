-- Level 9. Blizzard_SharedXML/Shared/Frame/EventEditBox.lua, both clients.
local st, installed = ...
local edit = rawget(_G,"EventEditBoxMixin")
if not edit then return end
local methods = {}
function methods:OnLoad_Intrinsic()
    CallbackRegistryMixin.OnLoad(self)
    self.defaultTextEnabled = true
end
function methods:OnMouseDown_Intrinsic()
    self:SetFocus()
    self:TriggerEvent("OnMouseDown",self)
end
for _,event in ipairs({"OnMouseUp","OnTabPressed","OnEscapePressed","OnEnterPressed"}) do
    methods[event.."_Intrinsic"] = function(self) self:TriggerEvent(event,self) end
end
function methods:OnKeyDown_Intrinsic(key)
    self:TriggerEvent("OnKeyDown",self,key)
end
function methods:OnTextChanged_Intrinsic(userChanged)
    if userChanged then self.defaulted = self:IsDefaultTextEnabled() and self:GetText()=="" end
    self:TriggerEvent("OnTextChanged",self,userChanged)
end
function methods:OnCursorChanged_Intrinsic(x,y,width,height,context)
    self.cursorOffset,self.cursorHeight = y,height
    if self:HasFocus() then self:TriggerEvent("OnCursorChanged",self,x,y,width,height,context) end
end
function methods:GetCursorOffset() return self.cursorOffset or 0 end
function methods:GetCursorHeight() return self.cursorHeight or 0 end
function methods:GetFontHeight() return select(2,self:GetFont()) end
function methods:ExpectedHasFocus()
    if self.expectNoFocus then return false end
    return self:HasFocus()
end
function methods:IsDefaultTextEnabled() return self.defaultText and self.defaultTextEnabled end
function methods:SetDefaultTextEnabled(enabled) self.defaultTextEnabled = enabled end
function methods:ShouldDefault(text)
    return text=="" and not not self:IsDefaultTextEnabled() and not self:ExpectedHasFocus()
end
function methods:IsDefaultTextDisplayed()
    if self.defaulted then return self:GetText()==self.defaultText end
    return false
end
function methods:GetInputText()
    if self.defaulted then return "" end
    return self:GetText()
end
local function input(self,text)
    self:SetText(text)
    self:SetFontObject(self.fontName)
    if self.textColor then self:SetTextColor(self.textColor:GetRGB())
    else self:SetTextColor(1,1,1) end
end
function methods:ApplyText(text)
    self.defaulted = self:ShouldDefault(text)
    if self.defaulted then
        self:SetText(self.defaultText)
        if self.defaultFontName then self:SetFontObject(self.defaultFontName) end
        self:SetTextColor((self.defaultFontColor or DISABLED_FONT_COLOR):GetRGB())
    else
        input(self,text)
    end
    self:SetCursorPosition(0)
end
function methods:TryApplyDefaultText()
    if self:ShouldDefault(self:GetText()) then self:ApplyText("") end
end
function methods:ApplyDefaultText(text)
    self.defaultText = text
    self:TryApplyDefaultText()
end
function methods:ApplyTextColor(color)
    self.textColor = color
    if not self:IsDefaultTextDisplayed() then self:SetTextColor(color:GetRGB()) end
end
function methods:ApplyDefaultTextColor(color)
    self.defaultFontColor = color
    if self:IsDefaultTextDisplayed() then self:SetTextColor(color:GetRGB()) end
end
function methods:OnEditFocusGained_Intrinsic()
    if self:IsDefaultTextDisplayed() then
        input(self,"")
        self:SetCursorPosition(0)
    end
    self:TriggerEvent("OnEditFocusGained",self)
end
function methods:OnEditFocusLost_Intrinsic()
    self:ClearHighlightText()
    -- Focus transfers can report HasFocus() until after the loss callback.
    self.expectNoFocus = true
    if self:ShouldDefault(self:GetText()) then self:ApplyText("") end
    self:TriggerEvent("OnEditFocusLost",self)
    self.expectNoFocus = false
end
for key,fn in pairs(methods) do
    local path = "EventEditBoxMixin."..key
    if st.generated[path] and edit[key]==st.generated[path] then
        installed[#installed+1] = path
        edit[key] = fn
        st.generated[path],st.installedFrom[path] = nil,"fake_eventedit.lua"
    end
end
