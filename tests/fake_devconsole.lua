-- Blizzard_CommandLineUtil and Blizzard_Console, both clients. Never execute command text.
local st,installed=...
if not rawget(_G,"DeveloperConsoleAutoCompleteMixin") then return end
local function bind(name,methods)
    local owner=name and rawget(_G,name) or _G
    for key,fn in pairs(methods) do
        local path=name and name.."."..key or key
        if st.generated[path] and owner[key]==st.generated[path] then
            owner[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_devconsole.lua"
            installed[#installed+1]=path
        end
    end
end

-- ConsoleDocumentation gives the signature. Assume byte Levenshtein for command names.
local function distance(a,b)
    if #a>#b then a,b=b,a end
    if #a==0 then return #b end
    local row={}
    for i=0,#a do row[i]=i end
    for j=1,#b do
        local prev=row[0]
        row[0]=j
        for i=1,#a do
            prev,row[i]=row[i],math.min(row[i]+1,row[i-1]+1,prev+(a:byte(i)==b:byte(j) and 0 or 1))
        end
    end
    return row[#a]
end
bind(nil,{CalculateStringEditDistance=distance,DeveloperConsole_GetLastCommand=function()
    local saved=rawget(_G,"Blizzard_Console_SavedVars")
    local h=saved and saved.commandHistory
    if h and #h>0 then return h[#h] end
    return nil
end})
local util={}
function util.ScoreStrings(query,name)
    local pos=name:find(query,1,true)
    local d=CalculateStringEditDistance(query,name)
    if pos then return d-10*#query-ClampedPercentageBetween(pos,15,1)*2*#query end
    return d==math.max(#query,#name) and 100 or d
end
function util.BinaryInsert(list,row)
    local lo,hi=1,#list+1
    while lo<hi do
        local mid=math.floor((lo+hi)/2)
        if row.score<list[mid].score then hi=mid else lo=mid+1 end
    end
    table.insert(list,lo,row)
end
bind("CommandLineUtil",util)

local a={}
function a:OnLoad()
    self:MarkDirty()
    self.maxResults=20
    self.entryPool=CreateFramePool("FRAME",self,"DeveloperConsoleAutoCompleteEntryTemplate")
end
function a:MarkDirty() self.dirty=true end
function a:OnAvailableHeightChanged() self.heightDirty=true end
function a:GetNumEntries() return self.entryByIndex and #self.entryByIndex or 0 end
function a:GetEntryAtIndex(i) return self.entryByIndex and self.entryByIndex[i] or nil end
function a:GetEntryIndex() return self.entryIndex or 1 end
function a:HasUserChosenEntryIndex() return self.entryIndex~=nil end
function a:GetSelectedText()
    local entry=self:GetEntryAtIndex(self:GetEntryIndex())
    return entry and entry.commandInfo.command or ""
end
function a:NextEntry() return self:SetEntryIndex(self:GetEntryIndex()+1) end
function a:PreviousEntry() return self:SetEntryIndex(self:GetEntryIndex()-1) end
local function unselect(self)
    local old=self:GetEntryAtIndex(self:GetEntryIndex())
    if old then old.Selected:Hide() end
    self.entryIndex=nil
end
function a:ClearEntryIndex()
    if self:HasUserChosenEntryIndex() then unselect(self) end
end
function a:SetEntryIndex(i,silent)
    local n=self:GetNumEntries()
    if n==0 then return false end
    i=(i-1)%n+1
    if i==self.entryIndex then return false end
    unselect(self)
    self.entryIndex=i
    local entry=self:GetEntryAtIndex(i)
    entry.Selected:Show()
    if not silent then self:GetParent():SetAutoCompleteText(entry.commandInfo.command,true) end
    return true
end
function a:ShouldTextBeVisible(text,pos)
    return not self.forceHidden and text~=nil and #text>0 and pos>=0 and pos<=#text+1
end
function a:ForceHide() self.forceHidden=true;self:Hide() end
function a:SetText(text,pos)
    if text==self.text and pos==self.cursorPosition then return end
    if text~=self.text and self:GetSelectedText()~=text then
        self.text,self.forceHidden=text,nil
        self:MarkDirty()
        self:ClearEntryIndex(true)
    end
    self:SetShown(self:ShouldTextBeVisible(text,pos))
end
function a:CalculateMaxEntriesToDisplay()
    local parent=self:GetParent()
    local available=768-(parent:GetHeight()+parent:CalculateAnchorOffset())
    return Clamp(math.floor(available/15)-1,1,self.maxResults)
end
function a:StartSearch()
    assert(not self.workingCoroutine)
    self.bestResults={}
    self.workingCoroutine=coroutine.create(function() self:StepAutoCompleteSearchCoroutine(self.text) end)
end
function a:CancelSearch()
    assert(self.workingCoroutine and self.workingCoroutine~=coroutine.running())
    self.workingCoroutine=nil
end
function a:CheckYield()
    if self.workEndTime and GetTimePreciseSec()>self.workEndTime then return coroutine.yield() end
end
function a:StepAutoCompleteSearchCoroutine(text)
    local list,query=ConsoleGetAllCommands(),text:lower()
    for _,row in ipairs(list) do
        self:CheckYield()
        row.score=CommandLineUtil.ScoreStrings(query,row.command:lower())
    end
    for _,row in ipairs(list) do
        self:CheckYield()
        if row.score<#text/2 then
            CommandLineUtil.BinaryInsert(self.bestResults,row)
            if #self.bestResults>self.maxResults then table.remove(self.bestResults) end
        end
    end
end
function a:ResumeWork()
    self.workEndTime=GetTimePreciseSec()+.015
    coroutine.resume(self.workingCoroutine)
end
function a:FinishWork()
    self.workEndTime=nil
    if self.workingCoroutine then
        coroutine.resume(self.workingCoroutine)
        self.workingCoroutine=nil
        self:DisplayResults()
        self.heightDirty=false
    end
end
function a:OnUpdate()
    if self.dirty then
        if self.workingCoroutine then self:CancelSearch() end
        self:StartSearch()
    elseif self.workingCoroutine then
        self:ResumeWork()
        if coroutine.status(self.workingCoroutine)=="dead" then self.workingCoroutine=nil end
        self:DisplayResults()
        self.heightDirty=false
    elseif self.heightDirty then
        self:DisplayResults()
        self.heightDirty=false
    end
    self.dirty=false
end

local function kind(id)
    local t=Enum.ConsoleCommandType
    if id==t.Cvar then return "CVar",.3,.5,1 end
    if id==t.Script then return "Script",0,1,1 end
    if id==t.Macro then return "Macro",.5,1,.3 end
    return "Command",1,.5,.3
end
function a:DisplayResults()
    local shown=#self.bestResults>0
    if not shown and self.workingCoroutine then return end
    self.entryPool:ReleaseAll()
    self.entryByIndex={}
    for _,piece in ipairs(self.BackgroundElements) do piece:SetShown(shown) end
    if not shown then return end
    local last
    for i=1,math.min(self:CalculateMaxEntriesToDisplay(),#self.bestResults) do
        local row,entry=self.bestResults[i],self.entryPool:Acquire()
        if not last then self.Background:SetPoint("TOPLEFT",entry,"TOPLEFT",-2,2) end
        entry:SetPoint("TOPLEFT",last or self,last and "BOTTOMLEFT" or "TOPLEFT")
        entry.commandInfo,entry.index=row,i
        entry.Text:SetText(row.command)
        local name,r,g,b=kind(row.commandType)
        entry.Type:SetText(name)
        entry.Type:SetTextColor(r,g,b)
        entry.Help:SetText(row.help or "")
        local isCvar=row.commandType==Enum.ConsoleCommandType.Cvar
        entry.Value:SetShown(isCvar)
        if isCvar then
            local v,d=C_CVar.GetCVarInfo(row.command)
            entry.Value:SetText(v)
            entry.Value:SetTextColor((v==d and GREEN_FONT_COLOR or RED_FONT_COLOR):GetRGB())
        end
        entry.Selected:SetShown(i==self:GetEntryIndex())
        entry:Show()
        self.entryByIndex[i],last=entry,entry
    end
    self.Background:SetPoint("BOTTOMRIGHT",last,"BOTTOMRIGHT",2,-2)
end
function a:OnEntryClicked(entry) self:SetEntryIndex(entry.index) end
function a:OnEntryLeave() self.Tooltip:Hide() end
local function category(row)
    for _,name in ipairs({"Debug","Graphics","Console","Combat","Game","Net","Sound","Gm"}) do
        if row.category==Enum.ConsoleCategory[name] then return name=="Gm" and "GM" or name end
    end
    local name=kind(row.commandType)
    return name=="CVar" and "Debug" or name=="Command" and "Uncategorized" or name
end
local function flag(value)
    return (value and GREEN_FONT_COLOR or RED_FONT_COLOR):WrapTextInColorCode(value and "true" or "false")
end
function a:OnEntryEnter(entry)
    local tip,row=self.Tooltip,entry.commandInfo
    local heading=BATTLENET_FONT_COLOR:WrapTextInColorCode("["..category(row).."]")
    local lines={heading.." "..row.command}
    if row.help and row.help~="" then lines[#lines+1]=YELLOW_FONT_COLOR:WrapTextInColorCode(row.help) end
    lines[#lines+1]=""
    if row.commandType==Enum.ConsoleCommandType.Cvar then
        local v,d,server,char=C_CVar.GetCVarInfo(row.command)
        lines[#lines+1]=("Current: %q"):format(v or "")
        lines[#lines+1]=("Default: %q"):format(d or "")
        lines[#lines+1]="Is Server Stored: "..flag(server)
        lines[#lines+1]="Is Per Character: "..flag(char)
    elseif row.commandType==Enum.ConsoleCommandType.Macro then
        lines[#lines+1]=row.scriptContents
    end
    tip.Text:SetText(strtrim(table.concat(lines,"\n")))
    tip.Text:SetWidth(math.min(300,tip.Text:GetStringWidth()))
    tip:SetPoint("TOPLEFT",entry,"TOPRIGHT",5,0)
    tip:Show()
    tip:SetSize(tip.Text:GetWrappedWidth()+5,tip.Text:GetStringHeight())
end
bind("DeveloperConsoleAutoCompleteMixin",a)

local c={}
function c:CalculateAnchorOffset() return DebugBarManager:GetScaledInternalBarsHeight()+3 end
function c:ValidateHeight(h)
    h=Clamp(h or self:GetHeight(),768*.1+self.EditBox:GetHeight(),768*.85-self:CalculateAnchorOffset())
    self:SetHeight(h)
    if self.savedVars.height~=h then
        self.savedVars.height=h
        self.AutoComplete:OnAvailableHeightChanged()
    end
end
function c:UpdateAnchors()
    local y=-self:CalculateAnchorOffset()
    self:SetPoint("TOPLEFT",0,y)
    self:SetPoint("TOPRIGHT",0,y)
    self:ValidateHeight()
    self.AutoComplete:OnAvailableHeightChanged()
end
function c:Toggle(shown)
    if shown==nil then shown=not self.savedVars.isShown end
    if shown==self.savedVars.isShown then return end
    self.savedVars.isShown=shown
    if shown then
        self:Show()
        self.EditBox:SetFocus()
    else
        self.EditBox:ClearFocus()
        self.MessageFrame.CopyNoticeFrame.Anim:Stop()
        self.MessageFrame.CopyNoticeFrame:Hide()
    end
    self.Anim.Translation:SetOffset(0,self.savedVars.height)
    self.Anim:Play(shown)
end
function c:OnEscapePressed()
    if self.AutoComplete:IsShown() then self.AutoComplete:ForceHide()
    elseif #(self.EditBox:GetText() or "")>0 then self.EditBox:SetText("")
    else self:Toggle(false) end
end
function c:OnEditBoxPageUpPressed() self.MessageFrame:PageUp() end
function c:OnEditBoxPageDownPressed() self.MessageFrame:PageDown() end
function c:OnMouseWheel(delta)
    local scale=IsControlKeyDown() and self.MessageFrame:GetPagingScrollAmount() or IsShiftKeyDown() and 10 or 1
    self.MessageFrame:ScrollByAmount(delta*scale)
end
function c:AddToCommandHistory(text)
    if self.commandCircularBuffer:GetEntryAtIndex(1)~=text then
        self.commandCircularBuffer:PushFront(text)
        table.insert(self.savedVars.commandHistory,text)
    end
end
function c:RestoreCommandHistory()
    local items=self.savedVars.commandHistory
    if #items==0 then return end
    self.savedVars.commandHistory={}
    self.commandCircularBuffer:Clear()
    self:ResetCommandHistoryIndex()
    for i=math.max(1,#items-99),#items do
        self.commandCircularBuffer:PushFront(items[i])
        table.insert(self.savedVars.commandHistory,items[i])
    end
end
function c:ResetCommandHistoryIndex() self.commandHistoryIndex=nil end
function c:GetCommandHistoryIndex() return self.commandHistoryIndex or 0 end
function c:HasSetCommandHistoryIndex() return self.commandHistoryIndex~=nil end
function c:SetCommandHistoryIndex(i) self.commandHistoryIndex=i end
function c:OnEditBoxArrowPressed(key)
    if key~="UP" and key~="DOWN" then return end
    local i=self:GetCommandHistoryIndex()+(key=="UP" and 1 or -1)
    if i>0 and i<=self.commandCircularBuffer:GetNumElements() then
        self:SetCommandHistoryIndex(i)
        self.EditBox:SetText(self.commandCircularBuffer:GetEntryAtIndex(i))
    end
end
function c:InsertLinkedCommand(text) self.EditBox:Insert(text) end
function c:FindBestEditCommandPositions()
    local text,pos=self.EditBox:GetText(),self.EditBox:GetCursorPosition()
    local first=1
    for i in text:gmatch("()\n") do
        if pos<i then return first,i-1,text:sub(first,i-1) end
        first=i+1
    end
    return first,#text,text:sub(first)
end
function c:FindBestEditCommand()
    local first,last,line=self:FindBestEditCommandPositions()
    return line:match("^%S+") or line,first,last,line
end
function c:SetAutoCompleteText(command,keep)
    local first,last,line=self:FindBestEditCommandPositions()
    local text=self.EditBox:GetText()
    local newLine=command.." "..(line:match("^%S+%s+(.+)") or "")
    self.ignoreNextTextChange=keep
    self.EditBox:SetText(text:sub(1,first-1)..newLine..text:sub(last+1))
    self.EditBox:SetCursorPosition(first+#newLine)
end
function c:OnEditBoxTextChanged()
    self:ValidateHeight()
    if self.ignoreNextTextChange then self.ignoreNextTextChange=nil;return end
    local command,first=self:FindBestEditCommand()
    self.AutoComplete:SetText(command,self.EditBox:GetCursorPosition()-first+1)
end
function c:OnEditBoxCursorChanged(text)
    if not self.ignoreNextTextChange then self:OnEditBoxTextChanged(text) end
end
function c:OnEditBoxTabPressed()
    if IsControlKeyDown() then ConsolePrintAllMatchingCommands((self:FindBestEditCommand()));return end
    local menu=self.AutoComplete
    menu:FinishWork()
    if IsShiftKeyDown() then
        if menu:PreviousEntry() then return end
    elseif menu:GetSelectedText()==self:FindBestEditCommand() and menu:NextEntry() then return end
    self:SetAutoCompleteText(menu:GetSelectedText(),true)
end
bind("DeveloperConsoleMixin",c)
