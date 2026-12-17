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
local function bind(name,target,definitions)
    for key,fn in pairs(definitions) do
        local path=name.."."..key
        if st.generated[path] and target[key]==st.generated[path] then
            installed[#installed+1]=path
            target[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_eventedit.lua"
        end
    end
end
bind("EventEditBoxMixin",edit,methods)

-- Blizzard_SharedXML/Shared/Scroll/ScrollTemplates.lua and .xml, both clients.
local scrolling=rawget(_G,"ScrollingEditBoxMixin")
if not scrolling then return end
local wrapper={}
function wrapper:GetScrollBox() return self.ScrollBox end
function wrapper:GetEditBox() return self:GetScrollBox().EditBox end
function wrapper:HasScrollableExtent() return self:GetScrollBox():HasScrollableExtent() end
function wrapper:SetInterpolateScroll(enabled) self:GetScrollBox():SetInterpolateScroll(enabled) end
function wrapper:OnShow() self:GetEditBox():TryApplyDefaultText() end
function wrapper:OnMouseDown() self:GetEditBox():SetFocus() end
function wrapper:ClearText() self:SetText("") end
for _,name in ipairs({"SetFocus","ClearFocus","HasFocus","SetCursorPosition","SetTextInsets","GetText",
        "SetDefaultTextEnabled","GetInputText","GetFontHeight","SetEnabled"}) do
    wrapper[name]=function(self,...)
        local box=self:GetEditBox()
        return box[name](box,...)
    end
end
function wrapper:SetDefaultText(text) self:GetEditBox():ApplyDefaultText(text) end
function wrapper:SetTextColor(color) self:GetEditBox():ApplyTextColor(color) end
function wrapper:SetDefaultTextColor(color) self:GetEditBox():ApplyDefaultTextColor(color) end
function wrapper:SetText(text)
    self:GetEditBox():ApplyText(text)
    self:UpdateScrollBox()
end
function wrapper:Insert(text)
    self:GetEditBox():Insert(text)
    self:UpdateScrollBox()
end
function wrapper:SetFontObject(name)
    local box,scroll=self:GetEditBox(),self:GetScrollBox()
    box:SetFontObject(name)
    local height=box:GetFontHeight()
    scroll:GetPadding():SetBottom(height*.5)
    scroll:SetPanExtent(height)
    self:UpdateScrollBox()
end
function wrapper:UpdateScrollBox()
    local scroll=self:GetScrollBox()
    scroll:FullUpdate(ScrollBoxConstants.UpdateImmediately)
    scroll:ScrollToBegin(ScrollBoxConstants.NoScrollInterpolation)
end
function wrapper:ScrollCursorIntoView(allowClipping)
    local box,scroll=self:GetEditBox(),self:GetScrollBox()
    local cursor,height=-box:GetCursorOffset(),box:GetCursorHeight()
    local extent=scroll:GetFrameExtent(box)
    if extent<=0 then return end
    local offset,visible=Round(scroll:GetDerivedScrollOffset()),scroll:GetVisibleExtent()
    local range=extent-visible
    if range<=0 then return end
    if cursor<offset then
        scroll:ScrollToFrame(box,cursor/range)
    else
        local edge=allowClipping and cursor or cursor+height
        if edge>=offset+visible then
            local delta=edge-visible+math.floor(height*.3)
            if delta>range then scroll:ScrollToEnd() else scroll:ScrollToFrame(box,delta/range) end
        end
    end
end
function wrapper:OnEditBoxMouseUp() self:ScrollCursorIntoView(false) end
function wrapper:OnEditBoxTextChanged(box,user)
    self:GetScrollBox():FullUpdate(ScrollBoxConstants.UpdateImmediately)
    self:TriggerEvent("OnTextChanged",box,user)
end
function wrapper:OnEditBoxCursorChanged(box,x,y,width,height,context)
    self:GetScrollBox():FullUpdate(ScrollBoxConstants.UpdateImmediately)
    self:ScrollCursorIntoView(context~=Enum.InputContext.Keyboard)
    self:TriggerEvent("OnCursorChanged",box,x,y,width,height)
end
local events={"TabPressed","TextChanged","EnterPressed","EscapePressed","CursorChanged",
    "FocusGained","FocusLost","MouseUp","KeyDown"}
for _,name in ipairs({"TabPressed","EnterPressed","EscapePressed","FocusGained","FocusLost"}) do
    wrapper["OnEditBox"..name]=function(self,box) self:TriggerEvent("On"..name,box) end
end
function wrapper:OnEditBoxKeyDown(box,key) self:TriggerEvent("OnKeyDown",box,key) end
function wrapper:OnLoad()
    CallbackRegistryMixin.OnLoad(self)
    assert(self.fontName)
    local scroll,box=self:GetScrollBox(),self:GetEditBox()
    scroll:SetAlignmentOverlapIgnored(true)
    self:SetInterpolateScroll(self.canInterpolateScroll)
    if self.maxLetters then box:SetMaxLetters(self.maxLetters) end
    box.fontName,box.defaultFontName=self.fontName,self.defaultFontName
    box:SetFontObject(self.fontName)
    if self.fontColor then self:SetTextColor(self.fontColor) end
    if self.defaultFontColor then self:SetDefaultTextColor(self.defaultFontColor) end
    if self.defaultText then self:SetDefaultText(self.defaultText) end
    local height=box:GetFontHeight()
    local view=CreateScrollBoxLinearView(0,height*.5,0,0,0)
    view:SetPanExtent(height)
    scroll:Init(view)
    for _,name in ipairs(events) do
        local prefix=(name=="FocusGained" or name=="FocusLost") and "OnEdit" or "On"
        box:RegisterCallback(prefix..name,self["OnEditBox"..name],self)
    end
    if self.useDefaultEnterHandling then
        self:RegisterCallback("OnEnterPressed",function(_,input) if input:IsMultiLine() then self:Insert("\n") end end)
    end
    if self.useDefaultEscapeHandling then
        self:RegisterCallback("OnEscapePressed",function() self:ClearFocus() end)
    end
end
bind("ScrollingEditBoxMixin",scrolling,wrapper)

-- Restore the XML's multiline child without changing the shared template census.
local template=st.frames.templates8 and st.frames.templates8.ScrollingEditBoxTemplate
if template then
    local function load(frame)
        local scroll=frame.ScrollBox
        scroll.EditBox:SetMultiLine(true)
        scroll.EditBox:SetAutoFocus(false)
        frame:OnLoad()
        -- ScrollBoxBaseMixin:SetView binds the linear view too. The packaged scroll box only binds lists.
        local view=scroll:GetView()
        if view and view.GetScrollBox and not view:GetScrollBox() then view:SetScrollBox(scroll) end
    end
    st.frames.addonTemplates.ScrollingEditBoxTemplate=setmetatable({scripts={
        {handler="OnLoad",compiled=load},{handler="OnShow",method="OnShow"},{handler="OnMouseDown",method="OnMouseDown"},
    }},{__index=template})
end
