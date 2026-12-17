-- Blizzard_Console and Blizzard_ChatFrameBase/Shared/SlashCommands, both clients.
local st,installed=...
local function bind(name,methods)
    local t=rawget(_G,name or "_G")
    if not t then return end
    for key,fn in pairs(methods) do
        local path=name and name.."."..key or key
        if st.generated[path] and t[key]==st.generated[path] then
            t[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_consolecontrols.lua"
            installed[#installed+1]=path
        end
    end
end

local c={}
function c:OnLoad()
    for _,event in ipairs({"ADDON_LOADED","ADDONS_UNLOADING","TOGGLE_CONSOLE","CONSOLE_MESSAGE","CONSOLE_CLEAR",
        "CONSOLE_COLORS_CHANGED","CONSOLE_FONT_SIZE_CHANGED","SPELL_SCRIPT_ERROR"}) do self:RegisterEvent(event) end
    for _,event in ipairs({"DEBUG_MENU_TOGGLED","REVEAL_CAPTURE_TOGGLED"}) do
        if C_EventUtils.IsEventValid(event) then self:RegisterEvent(event) end
    end
    local m=self.MessageFrame
    m:SetMaxLines(1000)
    self.savedVars=rawget(_G,"Blizzard_Console_SavedVars")
    self.commandCircularBuffer=CreateCircularBuffer(100)
    self:ResetCommandHistoryIndex()
    ScrollUtil.InitScrollingMessageFrameWithScrollBar(m,self.ScrollBar)
    m:SetOnTextCopiedCallback(function(frame,_,n)
        local notice=frame.CopyNoticeFrame
        notice.Anim:Stop()
        notice.Label:SetFormattedText("%s characters copied to clipboard.",BreakUpLargeNumbers(n))
        notice:Show()
        notice.Anim:Play()
    end)
    self.filterText=""
    if IsGMClient~=st.generated.IsGMClient and IsGMClient() then self.CheatBrowserToggle:Show() end
    DevTools_AddMessageHandler(function(msg) m:AddMessage(msg) end)
end
function c:OnEvent(event,arg,...)
    if event=="ADDON_LOADED" and arg=="Blizzard_Console" then
        local s=rawget(_G,"Blizzard_Console_SavedVars")
        if not (s and s.version) then
            s={isShown=false,commandHistory={},messageHistory={},height=300,fontHeight=14}
            Blizzard_Console_SavedVars=s
        elseif s.version<3 then s.fontHeight=14 end
        s.version=3
        self.savedVars=s
        if s.isShown and not GetCVarBool("useNewConsole") then s.isShown=false end
        self:RestoreMessageHistory()
        self:RestoreCommandHistory()
        self:SetShown(s.isShown)
        self:SetHeight(s.height)
        self:SetFontHeight(s.fontHeight)
        self:UpdateAnchors()
    elseif event=="ADDONS_UNLOADING" and arg then self.savedVars.isShown=false
    elseif event=="TOGGLE_CONSOLE" then self:Toggle(arg)
    elseif event=="CONSOLE_MESSAGE" then self:AddMessage(arg,...)
    elseif event=="CONSOLE_CLEAR" then self:Clear()
    elseif event=="CONSOLE_COLORS_CHANGED" then self:RefreshMessageFrame()
    elseif event=="CONSOLE_FONT_SIZE_CHANGED" then self:SetFontHeight(ConsoleGetFontHeight())
    elseif event=="DEBUG_MENU_TOGGLED" or event=="REVEAL_CAPTURE_TOGGLED" then self:UpdateAnchors()
    elseif event=="SPELL_SCRIPT_ERROR" then self:AddMessage((select(3,...)),Enum.ConsoleColorType.ErrorColor) end
end
function c:SetFontHeight(h)
    local file,_,flags=self.EditBox:GetFont()
    self.EditBox:SetFont(file,h,flags)
    file,_,flags=self.MessageFrame:GetFont()
    self.MessageFrame:SetFont(file,h-2,flags)
    self.savedVars.fontHeight=h
    ConsoleSetFontHeight(h)
end

local function display(c,text,kind,backfill)
    local color=ConsoleGetColorFromType~=st.generated.ConsoleGetColorFromType and ConsoleGetColorFromType(kind)
    local r,g,b
    if color then r,g,b=color:GetRGB() end -- no measured palette
    if backfill then c.MessageFrame:BackFillMessage(text,r,g,b,kind)
    else c:AddMessageInternal(text,r,g,b,kind) end
end
function c:AddMessageInternal(text,r,g,b,kind)
    for line in text:gmatch("[^\r\n]+") do self.MessageFrame:AddMessage(line,r,g,b,kind) end
end
function c:AddMessage(text,kind)
    kind=kind or Enum.ConsoleColorType.DefaultColor
    display(self,text,kind)
    table.insert(self.savedVars.messageHistory,{text,kind})
end
function c:Clear()
    self.savedVars.messageHistory={}
    self.MessageFrame:Clear()
end
function c:RestoreMessageHistory()
    local log=self.savedVars.messageHistory
    if #log==0 then return end
    self.savedVars.messageHistory={}
    for i=math.max(1,#log-999),#log do
        display(self,log[i][1],log[i][2])
        table.insert(self.savedVars.messageHistory,log[i])
    end
    local side=("-"):rep(50)
    self:AddMessage(side.." Previous Session "..side)
end
function c:RefreshMessageFrame()
    self.MessageFrame:Clear()
    for _,row in ipairs(self.savedVars.messageHistory) do display(self,row[1],row[2]) end
end
function c:OnFilterEditBoxTextChanged(text)
    if self.filterText==text then return end
    self.filterText=text
    self.MessageFrame:Clear()
    local pattern=text:lower()
    self.filteringCoroutine=coroutine.create(function()
        local p,log=self.Filters.ProgressBar,self.savedVars.messageHistory
        local n=#log
        p:SetMinMaxSmoothedValue(0,n)
        p:ResetSmoothedValue(0)
        p.FadeAnim:Play()
        for i=n,1,-1 do
            self:CheckFilterCoroutineYield()
            p:SetSmoothedValue(n-i+1)
            local row=log[i]
            local ok,match=pcall(string.match,row[1]:lower(),pattern)
            if ok and match then display(self,row[1],row[2],true) end
        end
    end)
    self:StepFilteringCoroutine(true)
end
function c:CheckFilterCoroutineYield()
    if GetTimePreciseSec()>self.filteringCoroutineEndTime then return coroutine.yield() end
end
function c:StepFilteringCoroutine(extended)
    local co=self.filteringCoroutine
    if not co then return end
    self.filteringCoroutineEndTime=GetTimePreciseSec()+(extended and .015 or .0015)
    assert(coroutine.resume(co))
    if coroutine.status(co)=="dead" then
        self.filteringCoroutine=nil
        self.Filters.ProgressBar.FadeAnim:Play(true)
    end
end
function c:OnUpdate() self:StepFilteringCoroutine() end

function c:ShouldEditBoxTakeFocus()
    if not self.savedVars.isShown or self.Filters.EditBox:HasFocus() then return false end
    local errors=rawget(_G,"ScriptErrorsFrame")
    return not (errors and errors.GetEditBox and errors:GetEditBox():HasFocus())
end
function c:OnEditBoxUpdate()
    if self:ShouldEditBoxTakeFocus() then self.EditBox:SetFocus() end
end
function c:StartDragResizing()
    local _,start=GetCursorPosition()
    local height=self:GetHeight()
    self.resizingTicker=C_Timer.NewTicker(0,function()
        local _,y=GetCursorPosition()
        self:ValidateHeight(height+start-y)
        if not IsMouseButtonDown() then self:StopDragResizing() end
    end)
end
function c:StopDragResizing()
    if self.resizingTicker then
        self.resizingTicker:Cancel()
        self.resizingTicker=nil
    end
end
function c:SetExecuteCommandOverrideFunction(fn)
    assert(fn==nil or type(fn)=="function","param 'func' must be nil or a function")
    self.ExecuteCommandOverrideFunc=fn
end
function c:CheckExecuteOverrideCommand(text)
    if self.ExecuteCommandOverrideFunc then return self.ExecuteCommandOverrideFunc(text) end
    return false,true
end
-- Use only the harness's restricted CVar/reload model.
local exec=st.installedFrom.ConsoleExec=="fake_final.lua" and ConsoleExec
function c:ExecuteCommand(text)
    self:AddMessage("> "..text:gsub("\n"," > "),Enum.ConsoleColorType.InputColor)
    local handled,save=self:CheckExecuteOverrideCommand(text)
    if not handled and exec then exec(text,true) end
    if save then
        self:AddToCommandHistory(text)
        self:ResetCommandHistoryIndex()
    end
end
bind("DeveloperConsoleMixin",c)
if not exec then return end
bind("SlashCmdList",{CONSOLE=function(msg) exec(msg) end})
bind(nil,{
    DeveloperConsole_RepeatLastCommand=function()
        local text=DeveloperConsole_GetLastCommand()
        if type(text)=="string" then exec(text) end
    end,
    BlizzardConsoleMessageFrame_OnHyperlinkClick=function(frame,link,_,button)
        local command=link:sub(2)
        if IsShiftKeyDown() then frame:GetParent():InsertLinkedCommand(command)
        else
            exec(command,true)
            if button=="RightButton" then
                frame:GetParent():AddToCommandHistory(command)
                frame:GetParent():ResetCommandHistoryIndex()
            end
        end
    end,
})
