-- Forever Blizzard_GamepadSmartNavigation/Utility.lua and SmartNavigation.lua.
local st,installed,era=...
if era then return end
local function bind(name,t)
    local target=name and _G[name] or _G
    for k,v in pairs(t) do
        local path=name and name.."."..k or k
        if st.generated[path] and target[k]==st.generated[path] then
            target[k]=v
            st.generated[path],st.installedFrom[path]=nil,"fake_smartcontrols.lua"
            installed[#installed+1]=path
        end
    end
end
local dirs=SMART_NAV_INPUT_DIRECTION or {}
local api,n={},{}
for key,xy in pairs({UP={0,1},DOWN={0,-1},LEFT={-1,0},RIGHT={1,0}}) do
    local d=dirs[key] or {}
    d.x,d.y,d.dirKey=xy[1],xy[2],key:lower()
    dirs[key]=d
    n["Navigate"..key:sub(1,1)..key:sub(2):lower()]=function(self,down) self:HandleNavigationInput(down,d) end
end
SMART_NAV_INPUT_DIRECTION=dirs
local threshold,callbacks="smartNavigationDirectionBufferThreshold-","smartNavigationOutgoingCallbacks-"
function api.SmartNavigation_SetButtonFrame(f,b) f.smartNavigationProxyTarget=b end
function api.SmartNavigation_MarkFrameBlockingSmartNavClick(f) f.blockSmartNavClick=true end
function api.SmartNavigation_MarkFrameNonCollapsingScrollBoxElement(f) f.smartNavigationNonCollapsingScrollBoxElement=true end
function api.SmartNavigation_IsFrameNonCollapsingScrollBoxElement(f) return f and f.smartNavigationNonCollapsingScrollBoxElement end
function api.SmartNavigation_MarkScrollFrameMaintainPreviousButtonOnScroll(f) f.smartNavMaintainPreviousButtonOnScroll=true end
function api.SmartNavigation_ShouldScrollFrameMaintainPreviousButtonOnScroll(f) return f and f.smartNavMaintainPreviousButtonOnScroll end
function api.SmartNavigation_UseVerticalCursorForFrame(f) f.smartNavigationVerticalCursor=true end
function api.SmartNavigation_SetDirectionBufferThreshold(f,d,v) if f and d then f[threshold..d.dirKey]=math.rad(v) end end
function api.SmartNavigation_GetDirectionBufferThreshold(f,d) return f and f[threshold..d.dirKey] end
function api.SmartNavigation_ClearDirectionBufferThresholdInDirection(f,d) if f and d then f[threshold..d.dirKey]=nil end end
function api.SmartNavigation_ClearDirectionBufferThresholds(f)
    for _,d in pairs(dirs) do SmartNavigation_ClearDirectionBufferThresholdInDirection(f,d) end
end
function api.SmartNavigation_RegisterOutgoingDirNavCallback(b,d,fn)
    if not b or not d then return end
    local k=callbacks..d.dirKey
    b[k]=b[k] or {}
    table.insert(b[k],fn)
end
function api.SmartNavigation_RegisterOutgoingNavCallback_MultiDir(b,list,fn)
    if b and list then for _,d in ipairs(list) do SmartNavigation_RegisterOutgoingDirNavCallback(b,d,fn) end end
end
function api.SmartNavigation_CallOutgoingDirNavigationCallbacks(b,d)
    if b and d then
        local list=b[callbacks..d.dirKey]
        if list then for i=1,#list do list[i]() end end
    end
end
function api.SmartNavigation_ClearOutgoingNavigationCallbacks(b)
    if b then for _,d in pairs(dirs) do b[callbacks..d.dirKey]=nil end end
end
function api.SmartNavigation_ResetData(f,recurse)
    f.blockSmartNavClick,f.smartNavigationCanFocus,f.smartNavigationFocusKey=false,false,nil
    f.smartNavigationIgnoredContainerFrame,f.smartNavigationNonCollapsingScrollBoxElement=false,false
    f.smartNavigationVerticalCursor,f.smartNavMaintainPreviousButtonOnScroll=false,false
    SmartNavigation_ClearIgnoreStatus(f)
    SmartNavigation_ClearDirectionBufferThresholds(f)
    SmartNavigation_ClearJumpNavigationOverrides(f)
    SmartNavigation_SetCustomCursorAnchorPointForFrame(f,nil)
    SmartNavigation_ClearOutgoingNavigationCallbacks(f)
    if recurse then for _,child in ipairs({f:GetChildren()}) do SmartNavigation_ResetData(child,true) end end
end
function api.SmartNavigation_SelectScrollBoxCurrentOrTop(box)
    local frames=box:GetFrames()
    local i=box:GetScrollPercentage()==0 and 1 or math.ceil(#frames/2)
    if not SmartNavigation:IsButtonValid(frames[i]) then i=i+1 end
    SmartNavigation:SelectButton(frames[i])
end
bind(nil,api)

function n:ResetVars()
    self.activePanels,self.currentDirections={},{}
    self.hookedFrames,self.hookedButtons=setmetatable({},{__mode="k"}),setmetatable({},{__mode="k"})
    self.activeInfo,self.currentButton,self.clickButton,self.lastDirection=nil,nil,nil,nil
    self.enabled,self.rightStickScrolling,self.bindingActive,self.accumulatedRightStickScrollOffset=false,false,false,0
end
local function initialize(self)
    self:ResetVars()
    self.navigatingTime,self.startedNavigating,self.startDelay,self.repeatStart,self.repeatDelay,self.isRepeating=0,false,0,.4,.2,false
    self.maxScrollSpeed=GetCVarNumberOrDefault("SmartNavigationScrollSpeed")
    self:UpdateResolution()
end
function n:OnLoad()
    CallbackRegistryMixin.OnLoad(self)
    self:SetFrameStrata("TOOLTIP")
    initialize(self)
    self:SetPosition(400,400)
    self:HideCursor()
    self:SetupFrameHooks()
    for _,event in ipairs({"DISPLAY_SIZE_CHANGED","ADDON_LOADED","KIOSK_SESSION_EXPIRED","CURRENT_SPELL_CAST_CHANGED"}) do
        self:RegisterEvent(event)
    end
    CVarCallbackRegistry:RegisterCallback("SmartNavigationScrollSpeed",function()
        self.maxScrollSpeed=GetCVarNumberOrDefault("SmartNavigationScrollSpeed")
    end,self)
    self:SetRightStickScrollingEnabled(false)
    self:RegisterForTransitions()
    return true
end
function n:RegisterForTransitions()
    InputUtil.RegisterForHighPrioInterfaceTransitions(self,nil)
    InputUtil.RegisterGamepadInit(self,GenerateClosure(self.InitializeGamepad,self))
    InputUtil.RegisterGamepadUninit(self,GenerateClosure(self.UninitializeGamepad,self))
end
function n:InitializeGamepad()
    self.enabled=true
    EventRegistry:RegisterCallback("UI.AlternateTopLevelParentChanged",function()
        SetAppropriateTopLevelParent(self)
        self:SetFrameStrata("TOOLTIP")
    end,self)
end
function n:UninitializeGamepad()
    self.enabled=false
    self:HideCursor()
    self:ResetVars()
    GamepadMode.DeactivateBindingGroup(self.navigationBindings)
    GamepadMode.DeactivateBindingGroup(self.rightStickScrollBindings)
    EventRegistry:UnregisterCallback("UI.AlternateTopLevelParentChanged",self)
end
function n:SetupInputBindings()
    local g=GamepadMode.CreateBindingGroup("SmartNavigationBindings")
    self.navigationBindings=g
    for _,row in ipairs({{"Right",GAMEPAD_DPAD_RIGHT},{"Left",GAMEPAD_DPAD_LEFT},{"Up",GAMEPAD_DPAD_TOP},{"Down",GAMEPAD_DPAD_BOTTOM}}) do
        local d=dirs[row[1]:upper()]
        g:AddFunctionBinding(row[2],GenerateClosure(self["Navigate"..row[1]],self),GAMEPAD_BUTTON_ANY_DOWN_OR_UP,function()
            tDeleteItem(self.currentDirections,d)
            self.navigatingTime=0
        end)
    end
    g:AddFunctionBinding(GAMEPAD_FACE_BOTTOM,GenerateClosure(self.Click,self))
    g:AddFunctionBinding(GAMEPAD_FACE_RIGHT,GenerateClosure(self.AttemptClose,self))
    self.rightStickScrollBindings=GamepadMode.CreateBindingGroup("SmartNavigationScrolling")
    self.rightStickScrollBindings:AddAxisBinding(GAMEPAD_STICK_RIGHT,GenerateClosure(self.OnGamepadRightStick,self))
    if self.bindingActive then GamepadMode.ActivateBindingGroup(g) end
    if self.rightStickScrolling then GamepadMode.ActivateBindingGroup(self.rightStickScrollBindings) end
end
function n:SetupFrameHooks()
    hooksecurefunc("CreateFrame",function(_,_,parent) if parent then self:UpdateParent(parent) end end)
end
function n:ActivateBinding()
    if self.bindingActive then return end
    if self.navigationBindings then GamepadMode.ActivateBindingGroup(self.navigationBindings) end
    self.bindingActive=true
end
function n:DeactivateBinding()
    if not self.bindingActive then return end
    if self.navigationBindings then GamepadMode.DeactivateBindingGroup(self.navigationBindings) end
    self.bindingActive=false
end
function n:SetRightStickScrollingEnabled(v)
    if self.rightStickScrolling==v then return end
    if self.rightStickScrollBindings then
        local toggle=v and GamepadMode.ActivateBindingGroup or GamepadMode.DeactivateBindingGroup
        toggle(self.rightStickScrollBindings)
    end
    self.rightStickScrolling,self.scrollSpeed=v,0
end
function n:OnShow() if self.enabled and self.activeInfo then self:ShowCursor(true) end end
function n:OnHide()
    self:SetActiveFrame(nil)
    self:HideCursor()
    self:SetRightStickScrollingEnabled(false)
    self:DeactivateBinding()
    if not InGlue() then
        local kind,id=GetCursorInfo()
        if kind=="item" and self.itemBeingDeleted then
            if self.itemBeingDeleted~=id then ClearCursor() self:ClearItemToBeDeleted() end
        elseif kind then ClearCursor() end
        GamepadMode.FrameControlsManager:FocusFirstFrameShown()
    end
end
function n:OnEvent(event,addon)
    if event=="DISPLAY_SIZE_CHANGED" then self:UpdateResolution()
    elseif event=="ADDON_LOADED" and addon=="Blizzard_GamepadSharedUtility" then self:SetupInputBindings()
    elseif event=="KIOSK_SESSION_EXPIRED" then self:HideCursor()
    elseif event=="CURRENT_SPELL_CAST_CHANGED" then self:UpdateCursorColor() end
end
function n:SetItemToBeDeleted(kind,id) if kind=="item" then self.itemBeingDeleted=id end end
function n:ClearItemToBeDeleted() self.itemBeingDeleted=nil end
function n:UpdateResolution() self.xRes,self.yRes=GetPhysicalScreenSize() end
function n:SetPosition(x,y)
    self:ClearAllPoints()
    self:SetPoint("RIGHT",UIParent,"BOTTOMLEFT",math.min(x,self.xRes),math.min(y,self.yRes))
end
function n:SuspendCursor(v)
    if v then self:SelectButton(nil) self:HideCursor() end
    self.isCursorSuspended=not not v
end
function n:ShowCursor(selectFirst)
    if not self.enabled or self.isCursorSuspended then return end
    SetGamePadCursorControl(false)
    self:Show()
    self:SetAlpha(1)
    local anim=self.Pointer.IntroAnim
    if anim:IsPaused() then anim:Play() end
    if selectFirst and not self.currentButton then self:SelectFirstButton() end
end
function n:HideCursor(keep)
    self:ClearNavigationInput()
    self:SetAlpha(0)
    self.Pointer.IntroAnim:Restart()
    self.Pointer.IntroAnim:Pause()
    if not keep then self:SelectButton(nil) end
    SetGamePadCursorControl(false)
end
function n:IsCursorHidden() return self:GetAlpha()==0 end
function n:ShowCursorAsActive(active) self:SetAlpha(active and 1 or .35) end
function n:UpdateCursorColor()
    local c=SpellIsTargeting() and GAMEPAD_SMARTNAV_TARGETING_CURSOR_COLOR or GAMEPAD_SMARTNAV_CURSOR_COLOR
    self.Pointer.Icon.Cursor:SetVertexColor(c:GetRGBA())
end
function n:SetOverrideIconAtlas(atlas) self.Pointer.Icon.Cursor:SetAtlas(atlas,true) end
function n:ClearOverrideIconAtlas() self.Pointer.Icon.Cursor:SetAtlas("gamepad-largecursor",true) end
function n:SetCursorArtHorizontal() SetClampedTextureRotation(self.Pointer.Icon.Cursor,0) end
function n:SetCursorArtVerical() SetClampedTextureRotation(self.Pointer.Icon.Cursor,270) end
function n:UpdateCursorPosition()
    local b=self.currentButton
    if not b then return end
    self:SetCursorArtHorizontal()
    if b.smartNavigationVerticalCursor then
        self:SetCursorArtVerical()
        self:ClearAllPoints()
        self:SetPoint("TOP",b,"BOTTOM",0,0)
        return
    end
    local anchor=SmartNavigation_GetCustomCursorAnchorPointForFrame(b)
    if anchor then anchor:SetPoint(self,true) return end
    self:ClearAllPoints()
    self:SetPoint("RIGHT",b,"LEFT",b.customSmartNavOffsetX or self.cursorOffsetX,b.customSmartNavOffsetY or self.cursorOffsetY)
    self:ShowCursor(false)
end
function n:AnchorDropDown(drop)
    local b=self.currentButton
    if not b or not self:IsVisible() then return end
    local x,y=b:GetCenter()
    local right=x>self.xRes/2
    drop:ClearAllPoints()
    drop:SetPoint(right and "RIGHT" or "LEFT",UIParent,"BOTTOMLEFT",right and b:GetLeft()-220 or b:GetRight()+220,y-130)
end
function n:OnDropDownShown(drop)
    if self.activeInfo then self:AnchorDropDown(drop) self:HandlePanelOpen(drop) end
end

local function groupFor(root,extra,subs)
    local g={buttons={},scrollFrames={}}
    local function visit(f,list,main)
        if f~=root and SmartNavigation_IsFrameSubSection(f) then
            if subs and main then subs[f.smartNavigationFocusKey]=groupFor(f) end
            return
        end
        if f~=root and SmartNavigation_CanFocusFrame(f) then list[#list+1]=f end
        if f:IsObjectType("ScrollFrame") or f.ScrollTarget~=nil then
            list={}
            table.insert(g.scrollFrames,{scrollFrame=f,buttons=list})
        end
        for _,child in ipairs({f:GetChildren()}) do visit(child,list,main) end
    end
    visit(root,g.buttons,true)
    local seen={}
    for _,f in pairs(extra or {}) do visit(f,g.buttons) end
    for i=#g.buttons,1,-1 do
        local b=g.buttons[i]
        if seen[b] then table.remove(g.buttons,i) end
        seen[b]=true
    end
    return g
end
local function rebuild(info,extra)
    local subs={}
    info.buttonGroups={mainGroup=groupFor(info.frame,extra,subs),subGroups=subs,focusedGroup=subs[info.focusedKey]}
end
function n:GetPanelInfo(f,lookup)
    for _,p in ipairs(self.activePanels) do if p.frame==f then return p end end
    if lookup then return nil end
    local p={frame=f,buttonGroups={}}
    if not self.hookedFrames[f] then
        self.hookedFrames[f]=true
        f:HookScript("OnHide",function(hidden) self:HandlePanelClose(hidden) end)
    end
    table.insert(self.activePanels,p)
    if f.smartNavPanelInfoAddedCallback then f.smartNavPanelInfoAddedCallback(p) end
    return p
end
function n:SetSmartNavPanelInfoAddedCallback(f,cb) f.smartNavPanelInfoAddedCallback=cb end
function n:SetSmartNavPanelInfoRemovedCallback(f,cb) f.smartNavPanelInfoRemovedCallback=cb end
function n:GetParentPanelInfo(f)
    while f and f~=(UIParent or GlueParent) and #self.activePanels>0 do
        local p=self:GetPanelInfo(f,true)
        if p then return p end
        f=f:GetParent()
    end
end
function n:UpdateParent(f)
    local p=self:GetParentPanelInfo(f)
    if p then self:RefreshButtonGroups(p.frame) end
end
function n:RefreshButtonGroups(f,extra)
    local p=f and self:GetPanelInfo(f) or self.activeInfo
    if p then
        rebuild(p,extra)
        if p.useGrid then self:UpdateGrid(p) end
    end
end
function n:HandlePanelOpen(f,extra)
    local p=self:GetPanelInfo(f)
    if p then rebuild(p,extra) self:SetActiveFrame(p) end
end
function n:HandlePanelClose(f) self:RemovePanelInfo(f) end
function n:RemovePanelInfo(f)
    local found
    for i,p in ipairs(self.activePanels) do
        if p.frame==f then found=table.remove(self.activePanels,i) break end
    end
    if self.activeInfo and self.activeInfo.frame==f then self:SetActiveFrame(nil) end
    if found and f.smartNavPanelInfoRemovedCallback then f.smartNavPanelInfoRemovedCallback(found) end
    return found~=nil
end
function n:ClearActiveFrames()
    while self.activeInfo do
        local p=self.activeInfo
        self:RemovePanelInfo(p.frame)
        if self.activeInfo==p then break end
    end
end
function n:GetActiveFrame() if self.activeInfo then return self.activeInfo.frame end end
function n:GetActiveGroup(p) return p and (p.buttonGroups.focusedGroup or p.buttonGroups.mainGroup) end
function n:SetActiveFrame(p)
    if self.activeInfo==p then return end
    if self.activeInfo then
        GamepadScrollBarHint:Hide()
        self:SetLastButtonForPanelInfo(self.activeInfo,self.currentButton)
        self.accumulatedRightStickScrollOffset=0
    end
    self.currentDirections={}
    self:SelectButton(nil)
    self:SetRightStickScrollingEnabled(false)
    self.activeInfo=p
    if p then
        self:ShowCursor(true)
        if p.currentScrollFrame then self:SetRightStickScrollingEnabled(true) end
        if p.frame.OnSmartNavFocus then p.frame:OnSmartNavFocus() end
    else self:Hide() end
end
function n:GetLastButtonForPanelInfo(p) return p.lastButton end
function n:SetLastButtonForPanelInfo(p,b) p.lastButton=b end
function n:ClearLastTarget(f)
    local p=self:GetPanelInfo(f,true)
    if p then self:SetLastButtonForPanelInfo(p,nil) end
end
function n:SetTargetButtonForFrame(f,b)
    local p=self:GetPanelInfo(f,true)
    if p then
        p.targetButton=b
        if p==self.activeInfo and b then self:SelectButton(b) end
    end
end
function n:SetScrollFrameForFrame(f,s)
    local p=self:GetPanelInfo(f,true)
    if p and p.currentScrollFrame~=s then
        self.accumulatedRightStickScrollOffset,p.currentScrollFrame=0,s
        if p==self.activeInfo then self:SetRightStickScrollingEnabled(s~=nil) end
    end
end
function n:SetWrapping(f,v)
    local p=self:GetPanelInfo(f,true)
    if p then p.isWrapping=v end
end
function n:SetGridHeightCompensation(f,v)
    local p=self:GetPanelInfo(f,true)
    if p then p.gridHeightCompensate=v end
end
function n:SetUseGridNavigation(f,v)
    local p=self:GetPanelInfo(f,true)
    if p then p.useGrid=v self:UpdateGrid(p) end
end
local function search(g,match)
    if not g then return end
    for _,b in ipairs(g.buttons or {}) do if match(b) then return b end end
    for _,s in ipairs(g.scrollFrames or {}) do
        for _,b in ipairs(s.buttons or {}) do if match(b,s.scrollFrame) then return b,s.scrollFrame end end
    end
end
function n:FindButton(match)
    local b=search(self:GetActiveGroup(self.activeInfo),function(btn) return self:IsButtonValid(btn) and match(btn) end)
    return b
end
function n:FindTopLeftButton(p)
    local best,x,y=nil,self.xRes,0
    search(self:GetActiveGroup(p),function(b,s)
        if self:IsButtonValid(b,s) then
            local l,t=b:GetLeft(),b:GetBottom()
            if l and t and l<=x and t>y then best,x,y=b,l,t end
        end
    end)
    return best
end
function n:IsButtonInCurrentFocusGroup(b)
    return search(self:GetActiveGroup(self.activeInfo),function(btn) return b==btn end)~=nil
end
function n:IsInFocusGroup() return self.activeInfo~=nil and self.activeInfo.buttonGroups.focusedGroup~=nil end
function n:EnterFocusGroup(key,owner,b,s)
    if owner then self:SetActiveFrame(self:GetPanelInfo(owner)) end
    local p=self.activeInfo
    if not p then return end
    local g=p.buttonGroups
    local target=g.subGroups[key]
    if target==g.focusedGroup then return end
    g.focusedGroup,p.focusedKey,p.lastButton=target,key,nil
    if target then
        if b then self:SelectButton(b,s) else self:SelectButton(self:FindTopLeftButton(p)) end
        self:ShowCursor(true)
    end
end
function n:LeaveFocusGroup(b,s)
    local p=self.activeInfo
    if not p then return end
    p.buttonGroups.focusedGroup,p.focusedKey=nil,nil
    if b then self:SelectButton(b,s) else self:SelectFirstButton() end
end
function n:TrySelectButton(b)
    local seen={}
    while b and b.smartNavigationProxyTarget do
        if seen[b] then return end
        seen[b],b=true,b.smartNavigationProxyTarget
    end
    if not b or b==self.currentButton or not self.activeInfo or not self:IsButtonValid(b) then return end
    local active=self:GetActiveGroup(self.activeInfo)
    local function match(btn) return b==btn end
    local found,s=search(active,match)
    if found then self:SelectButton(b,s) return end
    local g=self.activeInfo.buttonGroups
    if active~=g.mainGroup then
        found,s=search(g.mainGroup,match)
        if found then self:LeaveFocusGroup(b,s) return end
    end
    for k,group in pairs(g.subGroups or {}) do
        found,s=search(group,match)
        if found then self:EnterFocusGroup(k,nil,b,s) return end
    end
end
function n:SelectFirstButton(force)
    local p=self.activeInfo
    if p then
        local b=p.lastButton
        if not b or not self:IsButtonValid(b) then b=p.targetButton end
        if not b or not self:IsButtonValid(b) then b=self:FindTopLeftButton(p) end
        self:SelectButton(b,force)
    end
    if not self.currentButton then self:HideCursor() end
end
function n:SelectTopLeftButton()
    if not self.activeInfo then return end
    self:SelectButton(self:FindTopLeftButton(self.activeInfo))
    if not self.currentButton then self:HideCursor() end
end
function n:RunCurrentButtonEnterScript() if self.currentButton then self.currentButton:FocusEnter() end end
function n:RunCurrentButtonLeaveScript() if self.currentButton then self.currentButton:FocusExit() end end
function n:ReselectCurrentButton() self:SelectButton(self.currentButton,true) end
function n:TrackButtonEnabledState(b)
    if not b or self.hookedButtons[b] then return end
    self.hookedButtons[b]=true
    local function changed(btn)
        if btn==self.currentButton then self:TriggerEvent("SelectedButtonEnabledStateChanged") end
    end
    b:HookScript("OnEnable",changed)
    b:HookScript("OnDisable",changed)
end
function n:SelectButton(b,force)
    local old=self.currentButton
    if self.isCursorSuspended or not self.activeInfo or old==b and not force then return end
    local seq=(self.selectButtonSequence or 0)+1
    self.selectButtonSequence=seq
    if old then
        old:SetHighlightLocked(false)
        self:RunCurrentButtonLeaveScript()
        if (seq==self.selectButtonSequence or self.currentButton~=old) and old.OnSmartNavDeselect then old:OnSmartNavDeselect() end
        if seq~=self.selectButtonSequence then return end
        self.currentButton=nil
    end
    if b then
        self.currentButton=b
        b:SetHighlightLocked(true)
        self:TrackButtonEnabledState(b)
        self:RunCurrentButtonEnterScript()
        local f=self.activeInfo and self.activeInfo.frame
        if seq==self.selectButtonSequence and f and f.SmartNavigationOnSelect then f:SmartNavigationOnSelect(b) end
        if seq==self.selectButtonSequence and b.OnSmartNavSelect then b:OnSmartNavSelect() end
        if seq==self.selectButtonSequence then self:UpdateCursorPosition() end
    end
    self:TriggerEvent("SelectedButtonUpdated")
end
local function center(b,offset)
    local a=SmartNavigation_GetCustomCursorAnchorPointForFrame(b)
    local l,t,w,h=(a and a.relativeTo or b):GetScaledRect()
    local point=a and a.relativePoint or "CENTER"
    local x=l+(point:find("LEFT") and 0 or point:find("RIGHT") and w or w/2)
    local y=t+(point:find("BOTTOM") and 0 or point:find("TOP") and h or h/2)
    if offset and not a then return x+offset.x,y+offset.y end
    return x,y
end
function n:IsButtonValid(b,s)
    if SmartNavigation_IsFrameIgnored(b) or not b:IsVisible() or not b:IsRectValid() then return false end
    local x,y=center(b)
    local valid=true
    if s then
        local l,t,w,h=s:GetScaledRect()
        valid=x>l and x<l+w and y>t and y<t+h
    end
    return valid,x,y
end
local function cardinal(v)
    for _,d in pairs(dirs) do if d.x==v.x and d.y==v.y then return d end end
end
function n:GetButtonInfoInDirection(b,v,offset)
    local x,y=center(b,offset)
    local d=cardinal(v)
    local best
    search(self:GetActiveGroup(self.activeInfo),function(btn,s)
        local valid,bx,by=self:IsButtonValid(btn,s)
        if btn==b or not valid then return end
        local vec=CreateVector2D(bx-x,by-y)
        local dist=vec:GetLength()
        if dist==0 or best and dist>=best.distance then return end
        local angle=math.abs(Vector2D_CalculateAngleBetween(vec.x,vec.y,v.x,v.y))
        if angle<=(SmartNavigation_GetDirectionBufferThreshold(b,d) or math.rad(45)) then
            best={button=btn,scrollFrame=s,directionTo=vec,distance=dist,angle=angle}
        end
    end)
    return best
end
function n:UpdateGrid(p)
    if not p.useGrid then p.grid=nil return end
    local g=self:GetActiveGroup(p)
    local sorted={}
    for _,b in ipairs(g and g.buttons or {}) do
        local valid,x,y=self:IsButtonValid(b)
        if valid and not b.smartNavigationIgnoreGrid then table.insert(sorted,{x=x,y=y,b=b}) end
    end
    table.sort(sorted,function(a,b) return a.x<b.x or a.x==b.x and a.y>b.y end)
    p.grid={}
    local last,col
    for _,entry in ipairs(sorted) do
        if last~=entry.x then
            last,col=entry.x,{}
            table.insert(p.grid,col)
        end
        table.insert(col,entry.b)
    end
end
function n:GetButtonAtGridIndex(x,y)
    local g=self.activeInfo.grid
    return g and g[x] and g[x][y]
end
function n:GetButtonInDirectionGrid(b,v)
    local p=self.activeInfo
    local grid=p.grid
    if #grid==0 then return b end
    local x,y=1,1
    for i,col in ipairs(grid) do
        local row=tIndexOf(col,b)
        if row then x,y=i,row break end
    end
    local nx,ny=x+v.x,y-v.y
    if p.gridHeightCompensate then ny=ny+#grid[Clamp(nx,1,#grid)]-#grid[x] end
    local target=self:GetButtonAtGridIndex(nx,ny)
    if not target and p.isWrapping then
        if v.y==1 then ny=#grid[x]
        elseif v.y==-1 then ny=1
        else
            nx=(nx-1)%#grid+1
            if p.gridHeightCompensate then ny=ny+#grid[nx]-#grid[x] end
        end
        target=self:GetButtonAtGridIndex(nx,Clamp(ny,1,#grid[nx]))
    end
    return target or b
end
local edges={up="HitTopEdge",down="HitBottomEdge",left="HitLeftEdge",right="HitRightEdge"}
function n:Navigate(v)
    local p,b=self.activeInfo,self.currentButton
    if not p then return end
    v=CreateVector2D(v.x,v.y):Normalize()
    if v:GetLength()==0 then return end
    if not b or not b:IsRectValid() then self:SelectButton(self:FindTopLeftButton(p)) return end
    local d=cardinal(v)
    local override=d and SmartNavigation_GetNavigationOverrideFrame(b,d)
    if override==true then return end
    if override and (self:IsButtonValid(override) or SmartNavigation_IsFrameNonCollapsingScrollBoxElement(override)) then
        self:SelectButton(override)
        SmartNavigation_CallOutgoingDirNavigationCallbacks(b,d)
        return
    end
    if p.useGrid then self:SelectButton(self:GetButtonInDirectionGrid(b,v)) return end
    local info=self:GetButtonInfoInDirection(b,v)
    if not info and d then
        if p.isWrapping then info=self:GetButtonInfoInDirection(b,v,{x=-v.x*self.xRes,y=-v.y*self.yRes})
        else self:TriggerEvent(edges[d.dirKey]) end
    end
    if info then
        local target,force=info.button
        if info.scrollFrame then target,force=self:HandleScroll(target,info.scrollFrame) end
        self:SelectButton(target,force)
        if d then SmartNavigation_CallOutgoingDirNavigationCallbacks(b,d) end
    end
end
function n:ClearNavigationInput() wipe(self.currentDirections) end
function n:GetCurrentDirection()
    local v=CreateVector2D(0,0)
    for _,d in ipairs(self.currentDirections) do v=v:Add(CreateVector2D(d.x,d.y)) end
    return v:Normalize()
end
function n:HandleNavigationInput(down,d)
    local i=tIndexOf(self.currentDirections,d)
    if down then
        if not i then wipe(self.currentDirections) table.insert(self.currentDirections,d) end
    elseif i then
        table.remove(self.currentDirections,i)
        if not self.startedNavigating then self:Navigate(d) end
    end
    self.navigatingTime=0
end
function n:OnGamepadRightStick(x,y)
    local s=self.activeInfo and self.activeInfo.currentScrollFrame
    if s then self.scrollSpeed=y*(s.smartNavRightStickMaxScrollSpeed or self.maxScrollSpeed) end
    return false
end
function n:HandleScroll(b,s)
    local _,sy=s:GetCenter()
    local _,by=b:GetCenter()
    local delta=sy-by
    if s:IsObjectType("ScrollFrame") then
        s:SetVerticalScroll(Clamp(s:GetVerticalScroll()+delta,0,s:GetVerticalScrollRange()))
    elseif s:HasScrollableExtent() or s.ScrollTarget~=nil then
        local range,old=s:GetDerivedScrollRange(),s:CalculateScrollPercentage()
        local new=Clamp(old+(range>0 and delta/range or 0),0,1)
        -- Scrolling may recycle the row. Preserve the child's path within it.
        local row,path=b,{}
        while row~=s and not row.GetElementData do
            local parent=row:GetParent()
            table.insert(path,1,tIndexOf({parent:GetChildren()},row))
            row=parent
        end
        local data=row~=s and row:GetElementData()
        s:SetScrollPercentage(new)
        if data and old~=new then
            b=s:FindFrame(data)
            for _,index in ipairs(path) do b=select(index,b:GetChildren()) end
            return b,true
        end
    end
    return b,false
end
local function scroll(self,s,dt)
    if self.scrollSpeed==0 then self.accumulatedRightStickScrollOffset=0 return end
    local delta=self.scrollSpeed*dt
    if s:IsObjectType("ScrollFrame") then
        local max=s:GetVerticalScrollRange()
        if max<=.01 then return end
        s:SetVerticalScroll(Clamp(s:GetVerticalScroll()-delta,0,max))
    elseif s.isScrollingMessageFrame then
        if s:GetMaxScrollRange()<=0 then return end
        local old=s:GetScrollOffset()
        local amount=self.accumulatedRightStickScrollOffset+delta
        local step=math.modf(amount)
        if step~=0 then s:ScrollByAmount(step) end
        self.accumulatedRightStickScrollOffset=amount-(s:GetScrollOffset()-old)
    else
        local range=s:GetDerivedScrollRange()
        if range<=.01 then return end
        s:SetScrollPercentage(Clamp((s:GetDerivedScrollOffset()-delta)/range,0,1))
    end
    if SmartNavigation_ShouldScrollFrameMaintainPreviousButtonOnScroll(s) then return end
    local group=self:GetActiveGroup(self.activeInfo)
    for _,info in ipairs(group and group.scrollFrames or {}) do
        if info.scrollFrame==s then
            local l,t,w,h=s:GetRect()
            local x,y=l+w/2,t+h/2
            local best,distance=nil,math.huge
            for _,b in ipairs(info.buttons) do
                if not SmartNavigation_IsFrameIgnored(b) then
                    local left,bottom,width,height=b:GetRect()
                    if left then
                        local d=(x-Clamp(x,left,left+width))^2+(y-Clamp(y,bottom,bottom+height))^2
                        if d<distance then best,distance=b,d end
                    end
                end
            end
            self:SelectButton(best)
            return
        end
    end
end
function n:OnUpdate(dt)
    if not self.activeInfo then return end
    if #self.currentDirections==0 then self.startedNavigating,self.isRepeating=false,false
    else
        local delay=not self.startedNavigating and self.startDelay or self.isRepeating and self.repeatDelay or self.repeatStart
        self.navigatingTime=self.navigatingTime+dt
        if self.navigatingTime>delay then
            if self.startedNavigating then
                self.navigatingTime=select(2,math.modf(self.navigatingTime/delay))
                self.isRepeating=true
            else
                self.startedNavigating=true
                self.navigatingTime=self.navigatingTime-delay
            end
            self:Navigate(self:GetCurrentDirection())
        end
    end
    local s=self.activeInfo and self.activeInfo.currentScrollFrame
    if self.rightStickScrolling and s then scroll(self,s,dt) end
end
local function click(b,key)
    if b.MouseDown then b:MouseDown(key) end
    if b.MouseUp then b:MouseUp(key) end
end
function n:Click()
    if self.activeInfo and SmartNavigation_IsCurrentButtonClickable() then
        local b=self.currentButton
        if b.OnSmartNavClick then b:OnSmartNavClick() else click(b) end
    end
end
function n:RightClick()
    if self.activeInfo and SmartNavigation_IsCurrentButtonClickable() then click(self.currentButton,"RightButton") end
end
function n:AttemptClose()
    if not self.activeInfo then return end
    local f=self.activeInfo.frame
    if f.SmartNavigationCloseHandler and f:SmartNavigationCloseHandler() then return end
    if f.CloseButton then click(f.CloseButton) return end
    local group=self:GetActiveGroup(self.activeInfo)
    for _,b in ipairs(group and group.buttons or {}) do
        if b:IsVisible() and (b:GetName() or ""):find("CloseButton") then click(b) break end
    end
end
bind("SmartNavigationMixin",n)
-- fake_prompted sets up the census frame's callback registry.
local nav=SmartNavigation
for key,fn in pairs(n) do nav[key]=fn end
initialize(nav)
nav.cursorOffsetX,nav.cursorOffsetY,nav.smartNavigationIgnored=10,0,true
nav.Pointer={IntroAnim=nav:CreateAnimationGroup(),Icon={Cursor=nav:CreateTexture()}}
