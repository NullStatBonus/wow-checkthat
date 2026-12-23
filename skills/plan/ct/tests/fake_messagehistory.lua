-- Both clients' SharedXML CircularBuffer, FontableFrameMixin and ScrollingMessageFrame.
local st,installed=...
if not rawget(_G,"ScrollingMessageFrameMixin") then return end
local function bind(name,methods)
    local owner=name and rawget(_G,name) or _G
    for key,fn in pairs(methods) do
        local path=name and name.."."..key or key
        if st.generated[path] and owner[key]==st.generated[path] then
            owner[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_messagehistory.lua"
            installed[#installed+1]=path
        end
    end
end

local ring={}
function ring:OnLoad(limit)
    self.maxElements=SecureTypes.CreateSecureNumber(limit)
    self.headIndex=SecureTypes.CreateSecureNumber()
    self:Clear()
end
function ring:Clear()
    self.headIndex:SetValue(0)
    self.elements={}
end
function ring:GetNumElements() return #self.elements end
function ring:GetMaxNumElements() return self.maxElements:GetValue() end
function ring:IsFull() return #self.elements==self:GetMaxNumElements() end
function ring:IsEmpty() return #self.elements==0 end
function ring:IsValidIndex(i) return i>0 and i<=#self.elements end
function ring:CalculateElementIndexFromGlobalIndex(i)
    local n=self:GetMaxNumElements()
    if i==0 then return n end
    return (i-1)%n+1
end
function ring:CalculateElementIndex(i)
    return self:CalculateElementIndexFromGlobalIndex(self.headIndex:GetValue()+1-i)
end
function ring:GetEntryAtIndex(i)
    if self:IsValidIndex(i) then return self.elements[self:CalculateElementIndex(i)] end
end
function ring:ReplaceElements(rows)
    self.elements=rows
    self.headIndex:SetValue(#rows==0 and 0 or self:CalculateElementIndexFromGlobalIndex(#rows))
end
function ring:SetMaxNumElements(limit)
    if limit==self:GetMaxNumElements() then return end
    local rows={}
    for i=math.min(limit,#self.elements),1,-1 do rows[#rows+1]=self:GetEntryAtIndex(i) end
    self.maxElements:SetValue(limit)
    self:ReplaceElements(rows)
end
function ring:PushFront(entry)
    local slot=self.headIndex:GetValue()+1
    self.elements[slot]=entry
    self.headIndex:SetValue(slot%self:GetMaxNumElements())
    return slot
end
function ring:PushBack(entry)
    if self:IsFull() then return nil end
    table.insert(self.elements,1,entry)
    self.headIndex:SetValue((self.headIndex:GetValue()+1)%self:GetMaxNumElements())
    return 1
end
local function newer(self,i)
    if i>1 then return i-1,self:GetEntryAtIndex(i-1) end
end
local function older(self,i)
    if i<#self.elements then return i+1,self:GetEntryAtIndex(i+1) end
end
function ring:EnumerateIndexedEntries() return older,self,0 end
function ring:ReverseEnumerateIndexedEntries() return newer,self,#self.elements+1 end
local function invoke(fn,...)
    if type(fn)~="function" then error("Function lookups forbidden") end
    return securecall(fn,...)
end
local function pass(...) return ... end
function ring:RemoveIf(predicate,unpackEntry)
    if self:IsEmpty() then return false end
    local keep={}
    for _,entry in self:ReverseEnumerateIndexedEntries() do
        if not invoke(predicate,invoke(unpackEntry or pass,entry)) then keep[#keep+1]=entry end
    end
    self:ReplaceElements(keep)
    return true
end
function ring:TransformIf(predicate,replace,unpackEntry)
    local changed=false
    for i,entry in ipairs(self.elements) do
        if invoke(predicate,invoke(unpackEntry or pass,entry)) then
            self.elements[i]=invoke(replace,invoke(unpackEntry or pass,entry))
            changed=true
        end
    end
    return changed
end
bind("CircularBufferMixin",ring)
bind(nil,{CreateCircularBuffer=function(limit)
    local buffer=CreateFromMixins(CircularBufferMixin)
    buffer:OnLoad(limit)
    return buffer
end,IsScrollingMessageFrame=function(f) return f.isScrollingMessageFrame end})

local font={}
function font:InitializeFontableFrame(name) self.fontObject=CreateFont(name) end
function font:OnFontObjectUpdated() end
function font:GetFontObject() return self.fontObject end
function font:HasFontObject() return not not self.fontObject end
function font:SetFontObject(obj)
    if self.fontObject~=obj then
        self.fontObject,self.hasOwnFontObject=obj,false
        self:OnFontObjectUpdated()
    end
end
function font:MakeFontObjectCustom()
    if self.hasOwnFontObject then return end
    local own=CreateFont(tostring(self))
    if self.fontObject then own:CopyFontObject(self.fontObject) end
    self.fontObject,self.hasOwnFontObject=own,true
end
for _,field in ipairs({"Font","TextColor","ShadowColor","ShadowOffset","Spacing","JustifyH","JustifyV","IndentedWordWrap"}) do
    local get,set="Get"..field,"Set"..field
    font[get]=function(self)
        local obj=self.fontObject
        if obj then return obj[get](obj) end
    end
    font[set]=function(self,...)
        self:MakeFontObjectCustom()
        self.fontObject[set](self.fontObject,...)
        self:OnFontObjectUpdated()
    end
end
bind("FontableFrameMixin",font)
st.clientHooks=st.clientHooks or {}
st.clientHooks["FontableFrameMixin.OnFontObjectUpdated"]=true

local m={}
function m:OnPreLoad()
    self:InitializeFontableFrame("ScrollingMessageFrame")
    self.historyBuffer=CreateCircularBuffer(120)
    self.insertMode=SCROLLING_MESSAGE_FRAME_INSERT_MODE_BOTTOM
    self.visibleLines,self.onDisplayRefreshedCallbacks={},{}
    self.scrollOffset,self.overrideFadeTimestamp,self.oldestFadingLineTimestamp=0,0,math.huge
    self.shouldFadeAfterInactivity,self.timeVisibleSecs,self.fadeDurationSecs=true,10,3
    self.textIsCopyable=false
    self:RegisterEvent("COLOR_OVERRIDE_UPDATED")
    self:RegisterEvent("COLOR_OVERRIDES_RESET")
end
function m:MarkDisplayDirty() self.isDisplayDirty=true end
function m:MarkLayoutDirty() self.isLayoutDirty=true end
function m:OnFontObjectUpdated() self:MarkLayoutDirty() end
function m:OnPreSizeChanged() self:MarkLayoutDirty() end
function m:PackageEntry(message,r,g,b,...)
    local n=select("#",...)
    return {message=message,r=r,g=g,b=b,timestamp=GetTime(),extraData=n>0 and {n=n,...} or nil}
end
function m:UnpackageEntry(entry)
    local args=entry.extraData
    if args then return entry.message,entry.r,entry.g,entry.b,unpack(args,1,args.n) end
    return entry.message,entry.r,entry.g,entry.b
end
function m:AddMessage(...)
    if self.historyBuffer:PushFront(self:PackageEntry(...)) then
        if self:GetScrollOffset()~=0 then self:ScrollUp() end
        self:MarkDisplayDirty()
    end
end
function m:BackFillMessage(...)
    if self.historyBuffer:PushBack(self:PackageEntry(...)) then self:MarkDisplayDirty() end
end
function m:GetNumMessages() return self.historyBuffer:GetNumElements() end
function m:GetMessageInfo(i)
    local entry=self.historyBuffer:GetEntryAtIndex(self:GetNumMessages()+1-i)
    if entry then return self:UnpackageEntry(entry) end
end
function m:ForEachMessage(op)
    for _,entry in self.historyBuffer:EnumerateIndexedEntries() do if op(entry) then break end end
end
function m:ForEachMessageInfoText(op)
    for i=1,self:GetNumMessages() do op((self:GetMessageInfo(i))) end
end
function m:ForEachVisibleLineText(op)
    for i=#self.visibleLines,1,-1 do op(self.visibleLines[i]:GetText()) end
end
function m:RemoveMessagesByPredicate(predicate)
    if self.historyBuffer:RemoveIf(predicate,function(row) return self:UnpackageEntry(row) end) then self:MarkDisplayDirty() end
end
function m:TransformMessages(predicate,replace)
    local function apply(...) return self:PackageEntry(replace(...)) end
    if self.historyBuffer:TransformIf(predicate,apply,function(row) return self:UnpackageEntry(row) end) then self:MarkDisplayDirty() end
end
function m:AdjustMessageColors(op)
    for _,entry in self.historyBuffer:EnumerateIndexedEntries() do
        local yes,r,g,b=op(self:UnpackageEntry(entry))
        if yes and (type(r)=="number" or type(g)=="number" or type(b)=="number") then
            entry.r,entry.g,entry.b=r,g,b
            self:MarkDisplayDirty()
        end
    end
end
function m:Clear()
    if not self.historyBuffer:IsEmpty() then
        self.historyBuffer:Clear()
        self:SetScrollOffset(0)
        self:MarkDisplayDirty()
    end
end
function m:GetMaxLines() return self.historyBuffer:GetMaxNumElements() end
function m:SetMaxLines(n)
    if n~=self:GetMaxLines() then self.historyBuffer:SetMaxNumElements(n); self:MarkDisplayDirty() end
end
function m:GetNumVisibleLines() return #self.visibleLines end
function m:GetMaxScrollRange()
    return math.max(0,self:GetNumMessages()-(self.constrainRangeToText and self:GetNumVisibleLines()-1 or 1))
end
function m:GetPagingScrollAmount() return math.max(1,self:GetNumVisibleLines()-1) end
function m:AtBottom() return self.scrollOffset==0 end
function m:AtTop() return self.scrollOffset==self:GetMaxScrollRange() end
function m:GetScrollOffset() return self.scrollOffset end
function m:SetScrollOffset(n)
    n=Clamp(n,0,self:GetMaxScrollRange())
    if n==self.scrollOffset then return end
    self.scrollOffset=n
    self:MarkDisplayDirty()
    if self.onScrollChangedCallback then self.onScrollChangedCallback(self,n) end
end
function m:SetScrollAllowed(v) self.allowScroll=v end
function m:IsScrollAllowed() return not not self.allowScroll end
function m:ScrollByAmount(delta)
    if self:IsScrollAllowed() then self:SetScrollOffset(self.scrollOffset+delta); self:ResetAllFadeTimes() end
end
function m:ScrollUp() self:ScrollByAmount(1) end
function m:ScrollDown() self:ScrollByAmount(-1) end
function m:PageUp() self:ScrollByAmount(self:GetPagingScrollAmount()) end
function m:PageDown() self:ScrollByAmount(-self:GetPagingScrollAmount()) end
function m:ScrollToTop() self:SetScrollOffset(self:GetMaxScrollRange()); self:ResetAllFadeTimes() end
function m:ScrollToBottom() self:SetScrollOffset(0); self:ResetAllFadeTimes() end
function m:AddOnDisplayRefreshedCallback(fn) table.insert(self.onDisplayRefreshedCallbacks,fn) end
function m:CallOnDisplayRefreshed()
    secureexecuterange(self.onDisplayRefreshedCallbacks,function(_,fn,frame) fn(frame) end,self)
    self.isDisplayDirty=false
end
for _,event in ipairs({"ScrollChanged","TextCopied","LineRightClicked"}) do
    local key="on"..event.."Callback"
    m["SetOn"..event.."Callback"]=function(self,fn) self[key]=fn end
    m["GetOn"..event.."Callback"]=function(self) return self[key] end
end
for suffix,field in pairs({InsertMode="insertMode",Fading="shouldFadeAfterInactivity",TimeVisible="timeVisibleSecs",FadeDuration="fadeDurationSecs"}) do
    m["Get"..suffix]=function(self) return self[field] end
    m["Set"..suffix]=function(self,v)
        if suffix=="Fading" then v=not not v end
        if v==self[field] then return end
        self[field]=v
        if suffix=="InsertMode" then self:MarkLayoutDirty() else self:MarkDisplayDirty() end
    end
end
function m:InitializeFontString(line)
    line:ClearText()
    line:SetFontObject(self:GetFontObject())
    line:SetNonSpaceWrap(true)
end
function m:AcquireFontString()
    self.fontStringPool=self.fontStringPool or CreateFontStringPool(self.FontStringContainer,"BACKGROUND",0,nil,Pool_HideAndSetToDefaults)
    local line=self.fontStringPool:Acquire()
    self:InitializeFontString(line)
    return line
end
function m:AcquireHighlightTexture()
    self.highlightTexturePool=self.highlightTexturePool or CreateTexturePool(self.FontStringContainer,"BACKGROUND",1)
    local t=self.highlightTexturePool:Acquire()
    t:SetColorTexture(.37,.37,.37)
    return t
end
function m:CalculateLineSpacing()
    local line=self:AcquireFontString()
    local h=line:GetLineHeight()
    self.fontStringPool:Release(line)
    return h
end
function m:CalculateNumVisibleLines()
    if not self:HasFontObject() then return 0 end
    local h,step=self:GetHeight(),self:CalculateLineSpacing()
    return h and step>0 and math.ceil(h/step)+1 or 0
end
function m:RefreshLayout()
    self.isLayoutDirty=false
    if self.fontStringPool then self.fontStringPool:ReleaseAll() end
    local n=self:CalculateNumVisibleLines()
    local top=self:GetInsertMode()==SCROLLING_MESSAGE_FRAME_INSERT_MODE_TOP
    local edge,other=top and "TOPLEFT" or "BOTTOMLEFT",top and "BOTTOMLEFT" or "TOPLEFT"
    for i=1,n do
        local line=self:AcquireFontString()
        if i==1 then line:SetPoint(edge,self,edge)
        else line:SetPoint(edge,self.visibleLines[i-1],other,0,(top and -1 or 1)*line:GetSpacing()) end
        line:SetWidth(self:GetWidth())
        self.visibleLines[i]=line
    end
    -- Blizzard acquires an extra line and drops that final array slot.
    for i=#self.visibleLines,math.max(1,n),-1 do self.visibleLines[i]=nil end
    self:MarkDisplayDirty()
end
function m:ResetAllFadeTimes()
    self.overrideFadeTimestamp=GetTime()
    self.oldestFadingLineTimestamp=self.overrideFadeTimestamp
    self:MarkDisplayDirty()
end
function m:CalculateLineAlphaValueFromTimestamp(now,stamp)
    local elapsed=now-stamp-self:GetTimeVisible()
    if elapsed<=0 then return 1 end
    if elapsed>=self:GetFadeDuration() then return 0 end
    return 1-elapsed/self:GetFadeDuration()
end
function m:CanEffectivelyFade()
    return self.shouldFadeAfterInactivity and self:AtBottom() and not self:IsSelectingText()
end
local function fade(f,line,now)
    local stamp=math.max(f.overrideFadeTimestamp,line.messageInfo.timestamp)
    local alpha=f:CalculateLineAlphaValueFromTimestamp(now,stamp)
    line:SetAlpha(alpha)
    line:SetShown(alpha>0)
    if alpha>0 then f.oldestFadingLineTimestamp=math.min(f.oldestFadingLineTimestamp,stamp) end
end
function m:UpdateFading()
    if not self:CanEffectivelyFade() then return end
    local now=GetTime()
    if now<self.oldestFadingLineTimestamp+self:GetTimeVisible() then return end
    self.oldestFadingLineTimestamp=math.huge
    for _,line in ipairs(self.visibleLines) do if line.messageInfo then fade(self,line,now) end end
end
function m:RefreshDisplay()
    if #self.visibleLines>0 then
        local now,enabled=GetTime(),self:CanEffectivelyFade()
        local r,g,b=self:GetTextColor()
        self.oldestFadingLineTimestamp=math.huge
        for i,line in ipairs(self.visibleLines) do
            local entry=self.historyBuffer:GetEntryAtIndex(i+self.scrollOffset)
            line.messageInfo=entry
            if entry then
                self:InitializeFontString(line)
                line:SetText(entry.message)
                line:SetTextColor(entry.r or r,entry.g or g,entry.b or b)
                if enabled then fade(self,line,now) else line:SetAlpha(1); line:Show() end
            else line:Hide() end
        end
    end
    self:CallOnDisplayRefreshed()
end
function m:RefreshIfNecessary()
    if self.isLayoutDirty then self:RefreshLayout() end
    if self.isDisplayDirty then self:RefreshDisplay() end
end
function m:OnPostShow() self:RefreshIfNecessary() end
function m:OnPostHide() self:ResetSelectingText() end
function m:OnPostEvent(event)
    if event=="COLOR_OVERRIDE_UPDATED" or event=="COLOR_OVERRIDES_RESET" then self:OnColorsUpdated() end
end
function m:OnColorsUpdated()
    for i,line in ipairs(self.visibleLines) do
        if self.historyBuffer:GetEntryAtIndex(i+self.scrollOffset) then line:OnColorsUpdated() end
    end
end
function m:OnPostUpdate()
    if self:IsSelectingText() then self:UpdateSelectingText()
    else self:RefreshIfNecessary(); self:UpdateFading() end
end
function m:IsTextCopyable() return self.textIsCopyable end
function m:SetTextCopyable(v)
    if self.textIsCopyable~=v then
        self.textIsCopyable=v
        if not v then self:ResetSelectingText() end
    end
end
function m:IsSelectingText() return self.selectingCharacterIndex~=nil end
function m:ResetSelectingText()
    if not self:IsSelectingText() then return end
    self:ResetAllFadeTimes()
    self.selectingCharacterIndex,self.selectingVisibleLineIndex=nil,nil
    if self.highlightTexturePool then self.highlightTexturePool:ReleaseAll() end
end
function m:GetScaledCursorPosition()
    local x,y=GetCursorPosition()
    local scale=self:GetEffectiveScale()
    return x/scale,y/scale
end
function m:FindCharacterAndLineIndexAtCoordinate(x,y)
    local char,row,distance
    for i,line in ipairs(self.visibleLines) do
        local pos,inside=line:FindCharacterIndexAtCoordinate(x,y)
        if pos then
            if inside then return pos,i end
            local cx,cy=line:GetCenter()
            local d=(x-cx)^2+(y-cy)^2
            if not distance or d<distance then char,row,distance=pos,i,d end
        end
    end
    return char,row
end
function m:CalculateSelectingCharacterIndicesForVisibleLine(i,a,b,start,stop)
    if a==b and a==i then return math.min(start,stop),math.max(start,stop) end
    if (b>a)~=(self:GetInsertMode()==SCROLLING_MESSAGE_FRAME_INSERT_MODE_TOP) then
        a,b,start,stop=b,a,stop,start
    end
    return i==a and start or 1,i==b and stop or #self.visibleLines[i]:GetText()+1
end
local function span(f,x,y,copy)
    local stop,b=f:FindCharacterAndLineIndexAtCoordinate(x,y)
    local start,a=f.selectingCharacterIndex,f.selectingVisibleLineIndex
    if not stop or (stop==start and a==b) then return end
    local first,last=math.min(a,b),math.max(a,b)
    local step=1
    if copy and f:GetInsertMode()~=SCROLLING_MESSAGE_FRAME_INSERT_MODE_TOP then first,last,step=last,first,-1 end
    local out={}
    for i=first,last,step do
        local line=f.visibleLines[i]
        local text=line:GetText()
        if text then
            local left,right=f:CalculateSelectingCharacterIndicesForVisibleLine(i,a,b,start,copy and stop-1 or stop)
            if copy then out[#out+1]=text:sub(left,right)
            else
                for _,r in ipairs(line:CalculateScreenAreaFromCharacterSpan(left,right) or {}) do
                    local t=f:AcquireHighlightTexture()
                    t:SetPoint("BOTTOMLEFT",line,"BOTTOMLEFT",r.left,r.bottom)
                    t:SetPoint("TOPRIGHT",line,"BOTTOMLEFT",r.left+r.width,r.bottom+r.height)
                    t:Show()
                end
            end
        end
    end
    return table.concat(out,"\n")
end
function m:GatherSelectedText(x,y) return span(self,x,y,true) end
function m:UpdateSelectingText()
    if self.highlightTexturePool then self.highlightTexturePool:ReleaseAll() end
    local x,y=self:GetScaledCursorPosition()
    span(self,x,y,false)
end
function m:OnPostMouseDown(button)
    if button=="LeftButton" and self:IsTextCopyable() then
        self:ResetAllFadeTimes()
        self:RefreshIfNecessary()
        self:UpdateFading()
        self.selectingCharacterIndex,self.selectingVisibleLineIndex=self:FindCharacterAndLineIndexAtCoordinate(self:GetScaledCursorPosition())
    end
end
function m:OnPostMouseUp(button)
    if button=="LeftButton" and self:IsSelectingText() then
        local text=self:GatherSelectedText(self:GetScaledCursorPosition())
        local n=text and CopyToClipboard(text,true)
        self:ResetSelectingText()
        if n and self.onTextCopiedCallback then self.onTextCopiedCallback(self,text,n) end
    elseif button=="RightButton" and self.onLineRightClickedCallback then
        local _,i=self:FindCharacterAndLineIndexAtCoordinate(self:GetScaledCursorPosition())
        self.onLineRightClickedCallback(self,i,self.visibleLines[i]:GetText())
    end
end
bind("ScrollingMessageFrameMixin",m)
bind("ScrollingMessageFrameMixin",font)

-- Reuse the intrinsic loader for normal creation and XML children.
local scripts={}
for _,event in ipairs({"Load","Update","Show","Hide","Event","SizeChanged","MouseDown","MouseUp"}) do
    local pre=event=="Load" or event=="SizeChanged"
    scripts[#scripts+1]={handler="On"..event,method=(pre and "OnPre" or "OnPost")..event,
        intrinsicOrder=pre and "precall" or "postcall"}
end
st.frames.eventTypes.ScrollingMessageFrame={name="ScrollingMessageFrame",type="ScrollingMessageFrame",intrinsic=true,
    mixin={"ScrollingMessageFrameMixin"},scripts=scripts,children={{parentKey="FontStringContainer",type="Frame"}},
    keyValues={{"isScrollingMessageFrame","true","boolean"},{"allowScroll","true","boolean"},{"smartNavRightStickMaxScrollSpeed","25","number"}}}

-- The chat windows are ScrollingMessageFrames with these lines (FloatingChatFrameTemplate; the limits were measured by CTProbeWidgets). AddMessage keeps feeding ctx.said().
function st.keepHistory(f,limit)
    local shared,write=ScrollingMessageFrameMixin,f.AddMessage
    for _,key in ipairs({"GetNumMessages","GetMessageInfo","GetMaxLines","SetMaxLines","Clear","BackFillMessage",
        "MarkDisplayDirty","PackageEntry","UnpackageEntry","GetScrollOffset","SetScrollOffset","GetMaxScrollRange","GetNumVisibleLines"}) do
        f[key]=shared[key]
    end
    f.historyBuffer=CreateCircularBuffer(limit)
    f.scrollOffset,f.visibleLines=0,{}
    function f:AddMessage(...)
        shared.AddMessage(self,...)
        write(self,...)
    end
end
for i=1,10 do
    local f=_G["ChatFrame"..i]
    if f and not rawget(f,"historyBuffer") then st.keepHistory(f,i==2 and st.surface and st.surface.client=="era" and 300 or 128) end
end
