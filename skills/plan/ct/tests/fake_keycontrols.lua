-- KeyCommand and Blizzard_Settings_Shared key bindings.
local st,installed,era=...
local function bind(name,methods)
    local t=_G
    if name then t=rawget(_G,name) end
    if not t then return end
    for key,fn in pairs(methods) do
        local path=name and name.."."..key or key
        if st.generated[path] and t[key]==st.generated[path] then
            t[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_keycontrols.lua"
            installed[#installed+1]=path
        end
    end
end
local api,command,fired={},{},{}
local modifiers={ALT=IsAltKeyDown,CTRL=IsControlKeyDown,SHIFT=IsShiftKeyDown,META=IsMetaKeyDown}
local mouse={LeftButton="BUTTON1",RightButton="BUTTON2",MiddleButton="BUTTON3"}
for n=4,31 do mouse["Button"..n]="BUTTON"..n end
function api.GetBindingFullInput(input)
    local prefix=""
    for _,key in ipairs({"ALT","CTRL","SHIFT","META"}) do
        if modifiers[key]() then prefix=prefix..key.."-" end
    end
    return prefix..(mouse[input] or input)
end
function api.GetBindingFromInput(input) return C_KeyBindings.GetBindingByKey(GetBindingFullInput(input)) end
api.GetBindingFromClick = api.GetBindingFromInput
local function held(k) return (modifiers[k] or IsKeyDown)(k) end
function command:SetCommand(fn)
    assert(type(fn)=="function")
    self.command=fn
end
function command:SetKey(mode,key) self.runOnUp,self.key=mode==true,key end
function command:OnLoad(fn,mode,key)
    self:SetCommand(fn)
    self:SetKey(mode,key)
end
function command:MarkCommandFired()
    for _,k in ipairs(self.key) do fired[k]=self end
end
function command:CanFireCommand()
    for _,k in ipairs(self.key) do if fired[k] then return false end end
    return true
end
function command:CheckResetCommand()
    for _,k in ipairs(self.key) do
        if held(k) then return end
        fired[k]=nil
    end
end
function command:Update()
    local down=true
    for _,k in ipairs(self.key) do if not held(k) then down=false;break end end
    if down and not self.isDown then
        self.isDown=true
        if not self.runOnUp then self.command();self:MarkCommandFired() end
    elseif not down and self.isDown then
        self.isDown=false
        if self.runOnUp and self:CanFireCommand() then self.command() end
        self:CheckResetCommand()
    end
end
function api.KeyCommand_Create(fn,mode,key)
    local c=CreateFromMixins(KeyCommand)
    c:OnLoad(fn,mode,key)
    return c
end
function api.KeyCommand_CreateKey(...) return {...} end
function api.KeyCommand_Update(commands)
    for _,c in pairs(commands) do if c:Update() then return true end end
end
bind("KeyCommand",command)

local overrides={}
function overrides.HasHousingCategory() return false end
function overrides.AddBindingCategories(add)
    if not era and C_GameRules.IsPlunderstorm() then add(WOWLABS_BINDING_HEADER,nil,true) end
    add(BINDING_HEADER_MOVEMENT)
    add(BINDING_HEADER_INTERFACE)
    add(BINDING_HEADER_ACTIONBAR)
    for n=2,era and 5 or 8 do add(_G["BINDING_HEADER_ACTIONBAR"..n],"PROXY_SHOW_ACTIONBAR_"..n) end
    if not era then add(BINDING_HEADER_MULTIACTIONBAR) end
    add(BINDING_HEADER_CHAT)
    add(BINDING_HEADER_TARGETING)
    add(BINDING_HEADER_RAID_TARGET)
    add(BINDING_HEADER_VEHICLE)
    add(BINDING_HEADER_CAMERA)
    if not era then add(BINDING_HEADER_PING_SYSTEM) end
    add(BINDING_HEADER_MISC)
    add(BINDING_HEADER_OTHER)
end
function overrides.RunSettingsCallback(fn)
    if era or not C_GameRules.IsPlunderstorm() then fn() end
end
function overrides.CreateBindingButtonSettings(layout)
    if not era and C_GameRules.IsPlunderstorm() then return end
    if not era then
        local click=CreateSettingsButtonInitializer("",CLICK_BIND_MODE,function()
            SettingsPanel:Close(true)
            ToggleClickBindingFrame()
        end,nil,true)
        click:SetKioskProtected()
        layout:AddInitializer(click)
        Settings.ClickCastInitializer=click
    end
    local quick=CreateSettingsButtonInitializer("",SETTINGS_QUICK_KEYBIND_BUTTON,function()
        SettingsPanel:Close(true)
        QuickKeybindFrame:Show()
    end,nil,true)
    layout:AddInitializer(quick)
    if not era then Settings.QuickKeybindInitializer=quick end
end
bind("KeybindingsOverrides",overrides)
function api.KeyBindingFrame_LoadUI() UIParentLoadAddOn("Blizzard_BindingUI") end
function api.CreateKeybindingEntryInitializer(index,search)
    local i=Settings.CreateElementInitializer("KeyBindingFrameBindingTemplate",{bindingIndex=index,search=search})
    local matches=i.MatchesSearchTags
    function i:GetBindingText(binding,slot)
        local _,_,a,b=GetBinding(binding)
        if slot==1 then return GetBindingText(a) end
        return GetBindingText(b)
    end
    function i:MatchesSearchTags(words)
        local score=matches(self,words)
        if score then return score end
        for slot=1,2 do
            local text=self:GetBindingText(self.data.bindingIndex,slot):upper()
            for _,word in ipairs(words) do
                local a,b=text:find(word,1,true)
                if a then return b-a end
            end
        end
    end
    return i
end
bind(nil,api)

local row={}
function row:OnLoad()
    local label=self.Label
    label:SetScript("OnEnter",function()
        if label:IsTruncated() then
            SettingsTooltip:SetOwner(label,"ANCHOR_RIGHT")
            SettingsTooltip:AddLine(label:GetText())
            SettingsTooltip:Show()
        end
    end)
    label:SetScript("OnLeave",function() if label:IsTruncated() then SettingsTooltip:Hide() end end)
    self.cbrHandles=Settings.CreateCallbackHandleContainer()
end
function row:OnShow() self:RegisterEvent("UPDATE_BINDINGS") end
function row:OnHide() self:UnregisterEvent("UPDATE_BINDINGS") end
function row:OnEvent()
    if _G.event=="UPDATE_BINDINGS" then self:RenewBindings() end
end
function row:OnHighlightBinding(show) self.Highlight:SetShown(show) end
function row:DetermineHighlightFrame()
    local action=GetBinding(self.initializer.data.bindingIndex)
    local button=action:match("^ACTIONBUTTON(%d+)")
    if button then return GetActionButtonForID(button) end
    local bar,slot=action:match("^MULTIACTIONBAR(%d+)BUTTON(%d+)")
    if bar then
        local bars={MultiBarBottomLeft,MultiBarBottomRight,MultiBarRight,MultiBarLeft,MultiBar5,MultiBar6,MultiBar7}
        local buttons=bars[tonumber(bar)].actionButtons
        return buttons and buttons[tonumber(slot)]
    end
    button=action:match("^BONUSACTIONBUTTON(%d+)")
    if button then return _G["PetActionButton"..button] end
    button=action:match("^SHAPESHIFTBUTTON(%d+)")
    if button then return _G["StanceButton"..button] end
end
function row:OnEnter()
    local f=self:DetermineHighlightFrame()
    if f then self.highlightFrame=f;f:EnableDrawLayer("HIGHLIGHT") end
end
function row:OnLeave()
    if self.highlightFrame then self.highlightFrame:DisableDrawLayer("HIGHLIGHT");self.highlightFrame=nil end
end
function row:ClearSelections()
    self.initializer.selectedIndex=nil
    for _,b in ipairs(self.Buttons) do b:SetSelected(false) end
end
function row:UpdateBindingState(i)
    local _,_,a,b=GetBinding(i.data.bindingIndex)
    for n,button in ipairs(self.Buttons) do button:SetSelected(i.selectedIndex==n) end
    if self.CustomButton then
        a,b=nil,nil
        BindingButtonTemplate_SetupBindingButton(nil,self.CustomButton)
    end
    BindingButtonTemplate_SetupBindingButton(a,self.Button1)
    BindingButtonTemplate_SetupBindingButton(b,self.Button2)
end
function row:RenewBindings()
    self:ClearSelections()
    self:UpdateBindingState(self.initializer)
end
function row:ReparentBindingsToInputBlocker(blocker)
    if self:IsShown() then
        for _,b in ipairs({self.Button1,self.Button2,self.CustomButton}) do
            if b:IsShown() then b:SetParent(blocker) end
        end
    end
end
function row:UnparentBindingsToInputBlocker()
    for _,b in ipairs({self.Button1,self.Button2,self.CustomButton}) do b:SetParent(self) end
end
function row:Release()
    if self.CustomButton then
        CustomBindingManager:SetHandlerRegistered(self.CustomButton,false)
        self.CustomButton:SetParent(nil)
        self.CustomButton:ClearAllPoints()
        self.CustomButton:Hide()
        self.CustomButton=nil
    end
    self:UnparentBindingsToInputBlocker()
    self.cbrHandles:Unregister()
end
local voice
function row:Init(i)
    self.initializer=i
    local index=i.data.bindingIndex
    local action=GetBinding(index)
    local name=GetBindingName(action)
    self.Label:SetPoint("LEFT",37,0)
    self.Label:SetText(name)
    if not era and self.NewFeature then self.NewFeature:SetShown(IsNewSettingInCurrentVersion(action)) end
    local kind=C_KeyBindings.GetCustomBindingType(index)
    self.CustomButton=nil
    if kind and kind==Enum.CustomBindingType.VoicePushToTalk then
        voice=voice or CustomBindingManager:RegisterHandlerAndCreateButton(CreateVoicePushToTalkBindingHandler(),"CustomBindingButtonTemplate",KeyBindingFrame)
        self.CustomButton=voice
        CustomBindingManager:SetHandlerRegistered(voice,true)
        voice:ClearAllPoints()
        voice:SetAllPoints(self.Button1)
        voice:Show()
        voice.selectedHighlight:SetWidth(self.Button1:GetWidth())
    end
    self:UnparentBindingsToInputBlocker()
    self.Button1:SetShown(not self.CustomButton)
    self.Button2:SetEnabled(not self.CustomButton)
    for n,b in ipairs(self.Buttons) do
        b:SetScript("OnClick",function(_,input)
            if input=="LeftButton" then
                local selected=i.selectedIndex==n
                KeybindListener:StopListening()
                if not selected then
                    i.selectedIndex=n
                    b:SetSelected(true)
                    KeybindListener:StartListening(action,n)
                end
            elseif input=="RightButton" then
                local key=select(n,GetBindingKey(action))
                if key then
                    SetBinding(key,nil,C_KeyBindings.GetBindingContextForAction(action))
                    SettingsTooltip:Hide()
                    SettingsPanel:ClearOutputText()
                end
            else KeybindListener:ProcessInput(input) end
        end)
        b:SetTooltipFunc(function()
            local key=select(n,GetBindingKey(action))
            if key then Settings.InitTooltip(KEY_BINDING_NAME_AND_KEY:format(name,GetBindingText(key)),KEY_BINDING_TOOLTIP) end
        end)
        b:SetCustomTooltipAnchoring(b,"ANCHOR_RIGHT",0,0)
    end
    for _,method in ipairs({"ReparentBindingsToInputBlocker","UnparentBindingsToInputBlocker"}) do
        self.cbrHandles:RegisterCallback(EventRegistry,"Settings."..method,self[method],self)
    end
    self.cbrHandles:RegisterCallback(EventRegistry,"Settings.UpdateKeybinds",self.RenewBindings,self)
    self:UpdateBindingState(i)
    if self.highlightHandle then self.highlightHandle:Unregister() end
    self.highlightHandle=ActionButtonBindingHighlightCallbackRegistry:RegisterCallbackWithHandle(action,self.OnHighlightBinding,self)
end
bind("KeyBindingFrameBindingTemplateMixin",row)
