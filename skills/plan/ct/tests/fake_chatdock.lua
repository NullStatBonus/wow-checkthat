-- Level 9. Blizzard_ChatFrameBase, Classic and Mainline FloatingChatFrame.
local st,installed,era=...
local function bind(methods)
    for name,fn in pairs(methods) do
        if st.generated[name] and _G[name]==st.generated[name] then
            _G[name]=fn
            st.generated[name],st.installedFrom[name]=nil,"fake_chatdock.lua"
            installed[#installed+1]=name
        end
    end
end
local function tab(f) return _G[f:GetName().."Tab"] end
local function opacity(a) return era and 1-a or a end
local function setColor(r,g,b)
    FCF_SetWindowColor(FCF_GetCurrentChatFrame(),r,g,b)
    SetChatWindowColor(FCF_GetCurrentChatFrameID(),r,g,b)
end
bind({
    AllowChatFramesToShow=function() return true end,
    FCF_CheckShowChatFrame=function(f) f:SetShown(AllowChatFramesToShow(f)) end,
    FCF_HideOnFadeFinished=function(f) f:Hide() end,
    FCF_IsValidChatFrame=function(f)
        if f~=MOVING_CHATFRAME and (f:IsShown() or f.isDocked) then return 1 end
    end,
    FCF_NewChatWindow=function() StaticPopup_Show("NAME_CHAT") end,
    FCF_RenameChatWindow_Popup=function() StaticPopup_Show("NAME_CHAT",nil,nil,FCF_GetCurrentChatFrameID()) end,
    FCF_ResetAllWindows=function() StaticPopup_Show("RESET_CHAT") end,
    FCF_RedockAllWindows=function() StaticPopup_Show("CONFIRM_REDOCK_CHAT") end,
    FCF_RemoveAllMessagesFromChanSender=function(f,sender)
        local ids=ChatHistory_GetAllAccessIDsByChanSender(sender)
        if #ids>0 then
            f:RemoveMessagesByPredicate(function(_,_,_,_,_,_,line)
                for _,id in ipairs(ids) do if line==id then return true end end
                return false
            end)
        end
    end,
    FCF_SetWindowColor=function(f,r,g,b,preview)
        for _,suffix in pairs(CHAT_FRAME_TEXTURES) do
            local part=_G[f:GetName()..suffix]
            if part:GetObjectType()=="Texture" then part:SetVertexColor(r,g,b)
            elseif part:GetObjectType()=="Button" then
                part:GetNormalTexture():SetVertexColor(r,g,b)
                part:GetHighlightTexture():SetVertexColor(r,g,b)
                part:GetPushedTexture():SetVertexColor(r,g,b)
            end
        end
        if not preview then SetChatWindowColor(f:GetID(),r,g,b) end
    end,
    FCF_SetWindowAlpha=function(f,a,preview)
        for _,suffix in pairs(CHAT_FRAME_TEXTURES) do _G[f:GetName()..suffix]:SetAlpha(a) end
        if not preview then SetChatWindowAlpha(f:GetID(),a) end
        f.oldAlpha=a or DEFAULT_CHATFRAME_ALPHA
    end,
    FCF_SetChatWindowBackGroundColor=function() setColor(ColorPickerFrame:GetColorRGB()) end,
    FCF_SetChatWindowOpacity=function() FCF_SetWindowAlpha(FCF_GetCurrentChatFrame(),opacity(ColorPickerFrame:GetColorAlpha())) end,
    FCF_CancelWindowColorSettings=function(old)
        if old.r then setColor(old.r,old.g,old.b) end
        if old.a then FCF_SetWindowAlpha(FCF_GetCurrentChatFrame(),opacity(old.a)) end
    end,
    FCF_UpdateScrollbarAnchors=function(f)
        local bar=f.ScrollBar
        if not bar then return end
        bar:ClearAllPoints()
        bar:SetPoint("TOPLEFT",f,"TOPRIGHT",0,0)
        if f.ScrollToBottomButton:IsShown() then
            bar:SetPoint(era and "BOTTOM" or "BOTTOMLEFT",f.ScrollToBottomButton,era and "TOP" or "TOPLEFT",0,era and 0 or 2)
        elseif f.ResizeButton:IsShown() then bar:SetPoint("BOTTOM",f.ResizeButton,"TOP",0,0)
        else bar:SetPoint("BOTTOMLEFT",f,"BOTTOMRIGHT",0,0) end
    end,
    FCF_UpdateResizeButton=function(f)
        f.ResizeButton:SetShown(f~=DEFAULT_CHAT_FRAME and not (f.isUninteractable or f.isLocked))
        FCF_UpdateScrollbarAnchors(f)
    end,
    FCF_SetUninteractable=function(f,value)
        f.isUninteractable=value
        SetChatWindowUninteractable(f:GetID(),value)
        if not f.overrideHyperlinksEnabled then f:SetHyperlinksEnabled(not value) end
        FCF_UpdateResizeButton(f)
    end,
    FCF_SetExpandedUninteractable=function(f,value)
        if f.isDocked then
            for _,other in pairs(GENERAL_CHAT_DOCK.DOCKED_CHAT_FRAMES) do FCF_SetUninteractable(other,value) end
        else FCF_SetUninteractable(f,value) end
    end,
    FCF_ToggleUninteractable=function()
        local f=FCF_GetCurrentChatFrame()
        FCF_SetExpandedUninteractable(f,not f.isUninteractable)
    end,
    FCF_ToggleLockOnDockedFrame=function()
        local lock=not FCF_GetCurrentChatFrame().isLocked
        for _,f in pairs(FCFDock_GetChatFrames(GENERAL_CHAT_DOCK)) do FCF_SetLocked(f,lock) end
    end,
    FCF_ToggleLock=function()
        local f=FCF_GetCurrentChatFrame()
        local lock=not f.isLocked
        if not lock and f.isDocked and f~=DEFAULT_CHAT_FRAME then
            FCF_UnDockFrame(f)
            f:ClearAllPoints()
            f:SetPoint("CENTER","UIParent","CENTER",0,0)
            FCF_SetTabPosition(f,0)
            FCF_CheckShowChatFrame(f)
        end
        FCF_SetLocked(f,lock)
    end,
    FCF_CopyChatSettings=function(f,source)
        local _,size,r,g,b,a,_,locked,_,blocked=FCF_GetChatWindowInfo(source:GetID())
        FCF_SetWindowColor(f,r,g,b,true)
        FCF_SetWindowAlpha(f,a,true)
        if not f.isDocked then FCF_SetLocked(f,locked) end
        FCF_SetUninteractable(f,blocked)
        FCF_SetChatWindowFontSize(nil,f,size)
    end,
    FCF_TabCompare=function(a,b) return tab(a):GetWidth()<tab(b):GetWidth() end,
    FCF_SetTabPosition=function(f,x)
        local t=tab(f)
        t:ClearAllPoints()
        t:SetPoint("BOTTOMLEFT",f:GetName().."Background","TOPLEFT",x+2,0)
    end,
    FCF_SaveDock=function()
        for i,f in pairs(FCFDock_GetChatFrames(GENERAL_CHAT_DOCK)) do SetChatWindowDocked(f:GetID(),i) end
    end,
    FCF_RestorePositionAndDimensions=function(f)
        if f==DEFAULT_CHAT_FRAME then return end
        local w,h=GetChatWindowSavedDimensions(f:GetID())
        if w and h then f:SetSize(w,h) end
        local point,x,y=GetChatWindowSavedPosition(f:GetID())
        if point then
            f:ClearAllPoints()
            f:SetPoint(point,x*GetScreenWidth(),y*GetScreenHeight())
        end
        f:SetUserPlaced(not not point)
    end,
    FCF_SetButtonSide=function(f,side,force)
        if not force and f.buttonSide==side then return end
        local buttons=f.buttonFrame
        buttons:ClearAllPoints()
        if side=="left" or side=="right" then
            local edge,target,x="LEFT","RIGHT",3
            if side=="left" then edge,target,x="RIGHT","LEFT",-3 end
            if not era then buttons:SetPoint("TOP"..edge,f.Background,"TOP"..target,x,-3) end
            buttons:SetPoint("BOTTOM"..edge,f.Background,"BOTTOM"..target,x,era and 0 or 6)
        end
        f.buttonSide=side
        if f==DEFAULT_CHAT_FRAME then
            if ChatAlertFrame then ChatAlertFrame:SetChatButtonSide(side) end
            if not era and QuickJoinToastButton then QuickJoinToastButton:SetToastDirection(side=="right") end
        end
    end,
    FCF_UpdateButtonSide=function(f)
        local left,right=f:GetLeft() or 0,GetScreenWidth()-(f:GetRight() or 0)
        local side=(left>0 and left<=right or right<0) and "left" or "right"
        if f.buttonSide~=side or side=="right" and left<0 then FCF_SetButtonSide(f,side) return 1 end
    end,
})

local function anchor(d,f)
    if f~=d.primary then
        f:ClearAllPoints()
        f:SetAllPoints(d.primary)
    end
end
local function visibleRange(s)
    local first=FCFDockScrollFrame_GetLeftmostTab(s)
    return first,first+s:GetWidth()/s.dynTabSize
end
bind({
    FCFDock_OnLoad=era and function(d) d.DOCKED_CHAT_FRAMES,d.isDirty={},true end or nil,
    FCFDock_GetChatFrames=function(d) return d.DOCKED_CHAT_FRAMES end,
    FCFDock_HasDockedChatFrame=function(d,f) return tContains(d.DOCKED_CHAT_FRAMES,f) end,
    FCFDock_GetNewTabAnchor=function(d) return tab(d.DOCKED_CHAT_FRAMES[#d.DOCKED_CHAT_FRAMES]) end,
    FCFDock_HideInsertHighlight=function(d) d.insertHighlight:Hide() end,
    FCFDock_ForceReanchoring=function(d)
        for _,f in pairs(d.DOCKED_CHAT_FRAMES) do anchor(d,f) end
    end,
    FCFDock_SetPrimary=function(d,f)
        d.primary=f
        local target,y=era and f or f.Background,era and 6 or 0
        d:SetPoint("BOTTOMLEFT",target,"TOPLEFT",0,y)
        d:SetPoint("BOTTOMRIGHT",target,"TOPRIGHT",0,y)
        f:SetScript("OnSizeChanged",function() FCFDock_OnPrimarySizeChanged(d) end)
        if not FCFDock_GetSelectedWindow(d) then FCFDock_SelectWindow(d,f) end
        FCFDock_ForceReanchoring(d)
        FCFDock_AddChatFrame(d,f,1)
    end,
    FCFDock_AddChatFrame=function(d,f,pos)
        if not d.primary then error("Need a primary window before another can be added.") end
        if FCFDock_HasDockedChatFrame(d,f) then return end
        if not era then
            local focused=f.isDocked and f:HasGamepadFocus()
            if focused then f.dock:DeactivateFooterBindings() end
            f.dock=d
            if focused then d:ActivateFooterBindings() end
        end
        d.isDirty,f.isDocked=true,1
        local frames=d.DOCKED_CHAT_FRAMES
        if pos and pos<=#frames+1 then
            assert(pos~=1 or f==d.primary)
            table.insert(frames,pos,f)
        else table.insert(frames,f) end
        FCFDock_HideInsertHighlight(d)
        if f~=d.primary then
            anchor(d,f)
            f:SetMovable(false)
            f:SetResizable(not d.primary.isLocked)
        end
        local button=era and f.minimizeButton or f.buttonFrame.minimizeButton
        button:Hide()
        f.buttonFrame:SetAlpha(1)
        d.overflowButton.list:Hide()
        FCFDock_UpdateTabs(d)
    end,
    FCFDock_RemoveChatFrame=function(d,f)
        local frames=d.DOCKED_CHAT_FRAMES
        assert(f~=d.primary or #frames==1)
        d.isDirty=true
        tDeleteItem(frames,f)
        f.isDocked=nil
        if not era then f.dock=nil end
        local t=tab(f)
        t:SetParent(era and UIParent or FullscreenFrame)
        t:SetFrameStrata(era and "LOW" or "MEDIUM")
        f:SetMovable(true)
        f:SetResizable(true)
        FCFTab_UpdateColors(t,true)
        if not era and f.chatTarget and (f.chatType=="WHISPER" or f.chatType=="BN_WHISPER") then
            t.Text:SetWidth(160-(t.sizePadding or 0))
            t:SetWidth(180)
        else PanelTemplates_TabResize(t,t.sizePadding or 0,nil,nil,nil,t.textWidth) end
        if FCFDock_GetSelectedWindow(d)==f then
            if not era then d.removingSelectedWindow=true end
            FCFDock_SelectWindow(d,frames[1])
            if not era then d.removingSelectedWindow=nil end
        elseif not era and f:HasGamepadFocus() then d:DeactivateFooterBindings() end
        local button=era and f.minimizeButton or f.buttonFrame.minimizeButton
        button:Show()
        d.overflowButton.list:Hide()
        FCF_CheckShowChatFrame(f)
        FCFDock_UpdateTabs(d)
    end,
    FCFDock_CalculateTabSize=function(d,count)
        local width,over=d.scrollFrame:GetWidth(),d.overflowButton
        if era then
            if over:IsShown() then width=width+over.width end
        elseif InputUtil.IsGamepadUIEnabled() and #d.DOCKED_CHAT_FRAMES>1 then
            width=width-d.RightTabHint:GetWidth()-3
        end
        if count*90<width then return 90,false end
        if era and width<60*count or not era and math.floor(width/60)<=count then
            width=width-over.width-(era and 0 or 5)
        end
        if width==0 then return 1,count>0 end
        local n=math.min(count,math.floor(width/60))
        if n==0 then return width,true end
        if era then return width/n,count>n end
        return width/n,count>n,width
    end,
    FCFDock_GetInsertIndex=function(d,f,x)
        local frames=d.DOCKED_CHAT_FRAMES
        local first,limit
        if not f.isStaticDocked then first,limit=visibleRange(d.scrollFrame) end
        local nextIndex,dyn=f.isStaticDocked and 1 or #frames+1,0
        for i,frame in ipairs(frames) do
            if not frame.isStaticDocked then dyn=dyn+1 end
            if f.isStaticDocked and frame.isStaticDocked or
                first and not frame.isStaticDocked and dyn>=first and dyn<limit then
                local t=tab(frame)
                if x<(t:GetLeft()+t:GetRight())/2 and (first or t:GetID()~=d.primary:GetID()) then return i end
                nextIndex=i+1
            end
        end
        return nextIndex
    end,
    FCFDock_PlaceInsertHighlight=function(d,f,x,y)
        local index=FCFDock_GetInsertIndex(d,f,x,y)
        local first,limit=visibleRange(d.scrollFrame)
        local prev,dyn=d.primary,0
        for i=1,index-1 do
            local frame=d.DOCKED_CHAT_FRAMES[i]
            if not frame.isStaticDocked then dyn=dyn+1 end
            if frame.isStaticDocked or dyn>=first and dyn<limit then prev=frame end
        end
        d.insertHighlight:ClearAllPoints()
        d.insertHighlight:SetPoint("BOTTOMLEFT",tab(prev),"BOTTOMRIGHT",-15,-4)
        d.insertHighlight:Show()
    end,
    FCFDock_OnPrimarySizeChanged=function(d)
        d.isDirty=true
        d.leftTab=FCFDockScrollFrame_GetLeftmostTab(d.scrollFrame)
        d:SetScript("OnUpdate",FCFDock_OnUpdate)
    end,
    FCFDock_OnUpdate=function(d)
        if FCFDock_UpdateTabs(d) and FCFDockScrollFrame_JumpToTab(d.scrollFrame,d.leftTab) then
            d.leftTab=nil
            d:SetScript("OnUpdate",nil)
        end
    end,
    FCFDock_ScrollToSelectedTab=function(d)
        local s=d.scrollFrame
        if FCFDockScrollFrame_GetScrollDistanceNeeded(s,s.selectedDynIndex)==0 then
            return FCFDockScrollFrame_JumpToTab(s,FCFDockScrollFrame_GetLeftmostTab(s))
        end
        s:SetScript("OnUpdate",FCFDockScrollFrame_OnUpdate)
        return true
    end,
    FCFDockScrollFrame_GetLeftmostTab=function(s)
        return math.floor(s:GetHorizontalScroll()/s.dynTabSize+.5)+1
    end,
    FCFDockScrollFrame_GetScrollDistanceNeeded=function(s,index)
        local size=s.dynTabSize
        local first=s:GetHorizontalScroll()/size+1
        local last=first+s:GetWidth()/size-1
        if index and index<first then return (index-first)*size end
        if index and index>last then return (index-last)*size end
        if first>1 and s.numDynFrames<last then return (s.numDynFrames-last)*size end
        return 0
    end,
    FCFDockScrollFrame_JumpToTab=function(s,first)
        local n,index=s:GetWidth()/s.dynTabSize,s.selectedDynIndex
        if index and index>=first+n then first=index-n+1
        elseif index and index<first then first=index end
        first=math.max(1,math.min(first,s.numDynFrames-n+1))
        s:SetHorizontalScroll(s.dynTabSize*(first-1))
        return FCFDockOverflowButton_UpdatePulseState(s:GetParent().overflowButton)
    end,
    FCFDockScrollFrame_OnUpdate=function(s,elapsed)
        local distance=FCFDockScrollFrame_GetScrollDistanceNeeded(s,s.selectedDynIndex)
        if math.abs(distance)<1 then
            s:SetScript("OnUpdate",nil)
            FCFDockScrollFrame_JumpToTab(s,FCFDockScrollFrame_GetLeftmostTab(s))
        else s:SetHorizontalScroll(math.max(0,s:GetHorizontalScroll()+distance*math.min(1,elapsed*10))) end
    end,
})
-- Both clients dock the first two windows at login (FloatingChatFrame.lua: FCFDock_SetPrimary, FCF_DockFrame(ChatFrame2, 2)).
if not GENERAL_CHAT_DOCK.DOCKED_CHAT_FRAMES then
    GENERAL_CHAT_DOCK.DOCKED_CHAT_FRAMES={ChatFrame1,ChatFrame2}
    GENERAL_CHAT_DOCK.primary=ChatFrame1
    ChatFrame1.isDocked,ChatFrame2.isDocked=1,1 -- as FCFDock_AddChatFrame leaves them
end
