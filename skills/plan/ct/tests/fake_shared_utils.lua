local st, installed, era = ...
local g = _G
-- SharedXMLBase/CvarUtil.lua. The census frame has no private value cache.
local registry = rawget(g, "CVarCallbackRegistry")
if registry and not rawget(registry, "cvarValueCache") then
    function registry:GetCVarValue(key) return g.GetCVar(key) end
    function registry:GetCVarValueBool(key)
        local value = self:GetCVarValue(key)
        return value ~= nil and value ~= "0"
    end
    function registry:GetCVarNumberOrDefault(key)
        return tonumber(self:GetCVarValue(key)) or tonumber(g.GetCVarDefault(key))
    end
end
local function install(name, methods)
    local target = g
    if name then target = g[name] end
    if not target then return end
    for key, fn in pairs(methods) do
        local path = name and name .. "." .. key or key
        -- GMError intentionally raises. The late source wrapper would swallow that error.
        local intentionalError = path=="GMError" and st.installedFrom[path]=="blizzard-ui"
        if (path=="Model_OnUpdate" or path=="ModelFrameMixin.OnUpdate") and st.installedFrom[path]=="blizzard-ui" then
            -- Stock Lua caches the player at file load. Offline scenarios
            -- can replace that character without reloading the interface.
            local stock, sex = target[key], g.UnitSex("player")
            local _, race = g.UnitRace("player")
            target[key] = function(m, ...)
                if m.panning and (sex ~= g.UnitSex("player") or race ~= select(2,g.UnitRace("player"))) then
                    return fn(m, ...)
                end
                return stock(m, ...)
            end
        elseif intentionalError or st.generated[path] and target[key] == st.generated[path] then
            target[key] = fn
            st.generated[path], st.installedFrom[path] = nil, "fake_shared_utils.lua"
            installed[#installed + 1] = path
        end
    end
end

-- SharedXML EasingUtil, AnimationTemplates, MixinUtil and ScriptAnimationUtil.
do
    local curves={}
    for i,key in ipairs({"Quadratic","Cubic","Quartic","Quintic"}) do
        local power=i+1
        curves["In"..key]=function(t) return t^power end
        curves["Out"..key]=function(t) return 1-(1-t)^power end
        curves["InOut"..key]=function(t)
            if t<.5 then return (2*t)^power/2 end
            return 1-(2*(1-t))^power/2
        end
    end
    function curves.InExponential(t) return t==0 and 0 or 2^(10*(t-1)) end
    function curves.OutExponential(t) return t==1 and 1 or 1-2^(-10*t) end
    function curves.InOutExponential(t)
        if t==0 or t==1 then return t end
        return t<.5 and 2^(20*t-11) or 1-2^(9-20*t)
    end
    function curves.InBack(t) return 2.70158*t^3-1.70158*t^2 end
    function curves.OutBack(t) return 1+2.70158*(t-1)^3+1.70158*(t-1)^2 end
    install("EasingUtil",curves)

    local sync,times={},{}
    function sync.GetTimeSinceSyncTimeForKey(key)
        local now=GetTime()
        times[key]=times[key] or now
        return now-times[key]
    end
    function sync:PlaySynced(reverse,key)
        local dt=SyncedAnimGroupMixin.GetTimeSinceSyncTimeForKey(key or self.syncKey or "DEFAULT")
        self:Play(reverse,dt%self:GetDuration())
    end
    function sync:ClearSyncedStart(key) times[key or self.syncKey or "DEFAULT"]=nil end
    install("SyncedAnimGroupMixin",sync)
    local function visit(f,play)
        for _,group in ipairs({f:GetAnimationGroups()}) do
            if not play then group:Stop()
            elseif group.PlaySynced then group:PlaySynced()
            else group:Play() end
        end
        for _,child in ipairs({f:GetChildren()}) do visit(child,play) end
    end
    install("AnimateWhileShownMixin",{
        PlayAnims=function(f) visit(f,true) end, StopAnims=function(f) visit(f,false) end,
    })
    install("VisibleWhilePlayingAnimGroupMixin",{
        Show=function(a) a:GetParent():Show() end, Hide=function(a) a:GetParent():Hide() end,
    })
    local targets={}
    function targets:Show() self:SetTargetsShown(true,self:GetAnimations()) end
    function targets:Hide() self:SetTargetsShown(false,self:GetAnimations()) end
    function targets:SetTargetsShown(shown,...)
        for i=1,select("#",...) do
            local anim=select(i,...)
            local target=anim and anim:GetTarget()
            if target and target.SetShown then target:SetShown(shown) end
        end
    end
    install("TargetsVisibleWhilePlayingAnimGroupMixin",targets)

    local points={}
    function points:GetCustomEasingFunction() return self.customEasingFunction end
    function points:SetCustomEasingFunction(fn) self.customEasingFunction=fn end
    function points:GetOffsetFrom() return self.offsetFromX,self.offsetFromY end
    function points:GetOffsetTo() return self.offsetToX,self.offsetToY end
    function points:SetOffsetFrom(x,y) self.offsetFromX,self.offsetFromY=x,y end
    function points:SetOffsetTo(x,y) self.offsetToX,self.offsetToY=x,y end
    function points:GetSmoothOffsets()
        local t,ease=self:GetSmoothProgress(),self:GetCustomEasingFunction()
        if ease then t=ease(t) end
        return Lerp(self.offsetFromX,self.offsetToX,t),Lerp(self.offsetFromY,self.offsetToY,t)
    end
    function points:OnUpdate() self:GetTarget():SetPointsOffset(self:GetSmoothOffsets()) end
    install("PointsOffsetAnimationMixin",points)

    local numbers={}
    function numbers:SetAnimatedDurationTimeSec(seconds) self.animatedDurationTimeSec=seconds end
    function numbers:GetAnimatedDurationTimeSec() return self.animatedDurationTimeSec or 1 end
    function numbers:SetAnimatedValue(n)
        self.targetAnimatedValue=n
        self.currentAnimatedValue=self.currentAnimatedValue or n
        self.initialAnimatedValueDelta=math.abs(n-self.currentAnimatedValue)
    end
    function numbers:SnapToTarget()
        if self.targetAnimatedValue then
            self:SetText(BreakUpLargeNumbers(Round(self.targetAnimatedValue)))
            self.currentAnimatedValue,self.targetAnimatedValue=self.targetAnimatedValue,nil
        end
    end
    function numbers:UpdateAnimatedValue(dt)
        if not self.targetAnimatedValue then return end
        local left=self.targetAnimatedValue-self.currentAnimatedValue
        local step=self.initialAnimatedValueDelta*(dt/self:GetAnimatedDurationTimeSec())
        if math.abs(left)<=step then return self:SnapToTarget() end
        self.currentAnimatedValue=self.currentAnimatedValue+(left>0 and step or -step)
        self:SetText(BreakUpLargeNumbers(Round(self.currentAnimatedValue)))
    end
    install("AnimatedNumericFontStringMixin",numbers)

    local scripts={}
    function scripts.GetScriptAnimationLock(f)
        if f.scriptedAnimatedAnchorLock then return false end
        f.scriptedAnimatedAnchorLock=true
        return true
    end
    function scripts.ReleaseScriptAnimationLock(f) f.scriptedAnimatedAnchorLock=nil end
    function scripts.IsScriptAnimationLockActive(f) return f.scriptedAnimatedAnchorLock~=nil end
    function scripts.GenerateEasedVariationCallback(ease,x,y,alpha,scale)
        return function(elapsed,duration)
            local t=elapsed/duration
            t=ease and ease(t) or t
            return (x or 0)*t,(y or 0)*t,(alpha or 0)*t,(scale or 0)*t
        end
    end
    local function start(f,change,duration,frequency,done,translate)
        if not ScriptAnimationUtil.GetScriptAnimationLock(f) then
            if done then done(f) end
            return nop
        end
        local key=translate and "translationTicker" or "scriptAnimationTicker"
        local apply
        if translate then
            local p,parent,rel,x,y=f:GetPoint(1)
            local alpha,scale=f:GetAlpha(),f:GetScale()
            apply=function(t)
                local dx,dy,da,ds=change(t,duration)
                f:SetPoint(p,parent,rel,x+(dx or 0),y+(dy or 0))
                f:SetAlpha(alpha+(da or 0))
                f:SetScale(scale+(ds or 0))
            end
        else
            apply=function(t) change(f,t,duration) end
        end
        local from=GetTime()
        if translate then apply(0) end
        local function finish()
            if not translate and not f[key] then return end
            apply(duration)
            f[key]:Cancel()
            f[key]=nil
            ScriptAnimationUtil.ReleaseScriptAnimationLock(f)
            if done then done(f) end
        end
        f[key]=C_Timer.NewTicker(frequency or .01,function()
            local now=GetTime()
            if now>=from+duration then finish() else apply(now-from) end
        end)
        return finish
    end
    function scripts.StartScriptAnimation(f,change,duration,done)
        return start(f,change,duration,nil,done,true)
    end
    function scripts.StartScriptAnimationGeneric(f,change,duration,frequency,done)
        return start(f,change,duration,frequency,done,false)
    end
    function scripts.StartFadeAnimation(f,duration,done,ease)
        local change=ScriptAnimationUtil.GenerateEasedVariationCallback(ease,0,0,-f:GetAlpha())
        return ScriptAnimationUtil.StartScriptAnimation(f,change,duration,function()
            f:SetAlpha(0)
            if done then done(f) end
        end)
    end
    local function shake(f,steps,duration,frequency,strength,locked)
        local p,parent,rel,x,y=f:GetPoint(1)
        local deadline,i=GetTime()+duration,1
        local function stop()
            f:SetPoint(p,parent,rel,x,y)
            f.shakeTicker:Cancel()
            if locked then
                f.shakeTicker=nil
                ScriptAnimationUtil.ReleaseScriptAnimationLock(f)
            end
        end
        f.shakeTicker=C_Timer.NewTicker(frequency,function()
            local step=steps[i]
            f:SetPoint(p,parent,rel,x+strength*step.x,y+strength*step.y)
            i=i+1
            if i>#steps or GetTime()>=deadline then stop() end
        end)
        return stop
    end
    local function randomSteps(size,duration,frequency)
        local steps={}
        for i=1,math.ceil(duration/frequency) do
            steps[i]={x=RandomFloatInRange(-size,size),y=RandomFloatInRange(-size,size)}
        end
        return steps
    end
    -- UIParent and Blizzard_ShakeUtil use a separate, unscaled global API.
    local global={}
    function global.ShakeFrame(f,steps,duration,frequency)
        if f.shakeTicker and not f.shakeTicker:IsCancelled() then return end
        shake(f,steps,duration,frequency,1,false)
    end
    function global.ShakeFrameRandom(f,size,duration,frequency)
        if frequency>0 then ShakeFrame(f,randomSteps(size,duration,frequency),duration,frequency) end
    end
    install(nil,global)
    function scripts.ShakeFrame(f,steps,duration,frequency)
        local strength=tonumber(GetCVar("ShakeStrengthUI"))
        if strength<=0 or not ScriptAnimationUtil.GetScriptAnimationLock(f) then return nop end
        -- Both clients acquire the lock before inspecting the first sample.
        if steps[1]==nil then return nop end
        return shake(f,steps,duration,frequency,strength,true)
    end
    function scripts.ShakeFrameRandom(f,size,duration,frequency)
        if duration==0 or frequency<=0 or ScriptAnimationUtil.IsScriptAnimationLockActive(f) then return nop end
        return ScriptAnimationUtil.ShakeFrame(f,randomSteps(size,duration,frequency),duration,frequency)
    end
    install("ScriptAnimationUtil",scripts)
end

-- SharedXML FormattingUtil, TimeUtil, LinkUtil, SharedUtils and UIPanels ItemRef.
local shared = {}
function shared.FormatPercentage(value, rounded)
    local n = value * 100
    return g.PERCENTAGE_STRING:format(rounded and g.Round(n) or n)
end
function shared.FormatPercentageRounded(value) return g.FormatPercentage(value, true) end
function shared.FormatShortDate(day, month, year)
    local fmt = year and (g.LOCALE_enGB and g.SHORTDATE_EU or g.SHORTDATE)
        or (g.LOCALE_enGB and g.SHORTDATENOYEAR_EU or g.SHORTDATENOYEAR)
    return fmt:format(day, month, year)
end
function shared.ExtractColorValueFromHex(hex, i) return tonumber(hex:sub(i, i + 1), 16) / 255 end
function shared.GetItemInfoFromHyperlink(link)
    local data, id = link:match("|Hitem:((%d+).-)|h")
    if id then return tonumber(id), data end
end
function shared.GetPlayerLink(name, text, line, chat, target)
    if line or chat or target then
        return g.LinkUtil.FormatLink(g.LinkTypes.Player, text, name, line or 0, chat or 0, target or "")
    end
    return g.LinkUtil.FormatLink(g.LinkTypes.Player, text, name)
end
local function community(club, stream, epoch, position)
    local function id(v) return type(v) == "number" and ("%.f"):format(v) or v end
    return id(club), id(stream), ("%.f"):format(epoch), ("%.f"):format(position)
end
function shared.GetPlayerCommunityLink(name, text, ...)
    return g.LinkUtil.FormatLink(g.LinkTypes.PlayerCommunity, text, name, community(...))
end
function shared.GetBNPlayerCommunityLink(name, text, account, ...)
    return g.LinkUtil.FormatLink(g.LinkTypes.BNPlayerCommunity, text, name, account, community(...))
end
function shared.BNet_GetValidatedCharacterNameWithClientEmbeddedTexture(name, tag, ...)
    return g.BNet_GetClientEmbeddedTexture(...) .. " " .. g.BNet_GetValidatedCharacterName(name, tag)
end
function shared.GetTexCoordsForRoleSmall(role)
    local x = ({TANK=.5, HEALER=.75, DAMAGER=.25})[role]
    if not x then error("Unknown role: "..tostring(role)) end
    return x, x+.25, 0, 1
end
function shared.GetTexCoordsForRoleSmallCircle(role)
    if role ~= "TANK" and role ~= "HEALER" and role ~= "DAMAGER" then error("Unknown role: "..tostring(role)) end
    local x, y = role == "TANK" and 0 or 20, role == "HEALER" and 1 or 22
    return x/64, (x+19)/64, y/64, (y+19)/64
end
-- FrameXML/Timer.lua switches faction only in non-arena PvP maps.
function shared.GetPlayerFactionGroup()
    local faction = g.UnitFactionGroup("player")
    if g.C_PvP.IsPVPMap() and not g.IsActiveBattlefieldArena() then
        return g.PLAYER_FACTION_GROUP[g.GetBattlefieldArenaFaction()]
    end
    return faction
end
-- BindingUtil uses a fixed order for held modifiers and a separate priority
-- for explicit left/right keys. Mouse button names stop at Button31.
local priority, buttons = {}, {LeftButton="BUTTON1", RightButton="BUTTON2", MiddleButton="BUTTON3"}
for i, key in ipairs({"LALT","RALT","LCTRL","RCTRL","LSHIFT","RSHIFT","LMETA","RMETA","ALT","CTRL","SHIFT","META"}) do
    priority[key] = i
end
for i=1,31 do buttons["Button"..i] = "BUTTON"..i end
function shared.GetConvertedKeyOrButton(key) return buttons[key] or key end
function shared.IsMouseButton(key) return buttons[key] ~= nil end
function shared.IsLeftMouseButton(key) return buttons[key] == "BUTTON1" end
function shared.IsRightMouseButton(key) return buttons[key] == "BUTTON2" end
function shared.IsMiddleMouseButton(key) return buttons[key] == "BUTTON3" end
function shared.IsMetaKey(key) return priority[key] ~= nil end
function shared.IsKeyPressIgnoredForBinding(key)
    return g.IsMetaKey(key) or key == "UNKNOWN" or key == "BUTTON1" or key == "BUTTON2"
end
function shared.CreateKeyChordStringFromTable(keys, preventSort)
    if not preventSort then
        table.sort(keys, function(a,b) return (priority[a] or math.huge) < (priority[b] or math.huge) end)
    end
    return table.concat(keys, "-")
end
function shared.CreateKeyChordString(...) return g.CreateKeyChordStringFromTable({...}) end
function shared.CreateKeyChordStringUsingMetaKeyState(key)
    local keys = {}
    if g.IsAltKeyDown() then keys[#keys+1] = "ALT" end
    if g.IsControlKeyDown() then keys[#keys+1] = "CTRL" end
    if g.IsShiftKeyDown() then keys[#keys+1] = "SHIFT" end
    if g.IsMetaKeyDown() then keys[#keys+1] = "META" end
    if not g.IsMetaKey(key) then keys[#keys+1] = key end
    return g.CreateKeyChordStringFromTable(keys, true)
end

-- ChatFrameUtil returns the replacement count as a second result.
function shared.RemoveExtraSpaces(text) return text:gsub("     +", "    ") end
function shared.RemoveNewlines(text) return text:gsub("\n", "") end
function shared.LowerFrameLevel(frame) frame:SetFrameLevel(frame:GetFrameLevel()-1) end
function shared.RaiseFrameLevel(frame) frame:SetFrameLevel(frame:GetFrameLevel()+1) end
function shared.CooldownFrame_SetDisplayAsPercentage(frame, percent, seconds)
    seconds = era and 100 or seconds or 100
    frame:Pause()
    frame:SetCooldown(g.GetTime() - seconds * g.Saturate(percent), seconds)
end
-- SharedXML Classic and Mainline ModelFrames. Native transforms stay on the widget.
local function loadModel(m, high, low, angle)
    m.maxZoom, m.minZoom = high or g.MODELFRAME_MAX_ZOOM, low or g.MODELFRAME_MIN_ZOOM
    m.defaultRotation = angle or g.MODELFRAME_DEFAULT_ROTATION
    m.rotation = m.defaultRotation
    m:SetRotation(m.rotation)
    m:RegisterEvent("UI_SCALE_CHANGED")
    m:RegisterEvent("DISPLAY_SIZE_CHANGED")
end
function shared.Model_OnLoad(m, high, low, angle, onUp)
    m.onMouseUpFunc = onUp or g.Model_OnMouseUp
    loadModel(m, high, low, angle)
end
function shared.Model_OnEvent(m) m:RefreshCamera() end
function shared.Model_OnMouseDown(m, button)
    if not button or button == "LeftButton" then m.mouseDown, m.rotationCursorStart = true, g.GetCursorPosition() end
end
function shared.Model_OnMouseUp(m, button)
    if not button or button == "LeftButton" then m.mouseDown = false end
end
function shared.Model_OnMouseWheel(m, delta, high, low)
    low = low or m.minZoom
    local zoom = (m.zoomLevel or low) + delta * g.MODELFRAME_ZOOM_STEP
    m.zoomLevel = math.max(low, math.min(zoom, high or m.maxZoom))
    m:SetPortraitZoom(m.zoomLevel)
end
local function rotate(m, angle, drag)
    local turn = 2 * g.PI
    if angle < 0 then angle = angle + turn elseif angle > turn then angle = angle - turn end
    m.rotation = angle
    if drag then m:SetRotation(angle, false) else m:SetRotation(angle) end
end
function shared.Model_UpdateRotation(m, left, right, elapsed, speed)
    local step = elapsed * 2 * g.PI * (speed or g.ROTATIONS_PER_SECOND)
    if right and right:GetButtonState() == "PUSHED" then rotate(m, m.rotation + step)
    elseif left and left:GetButtonState() == "PUSHED" then rotate(m, m.rotation - step) end
end
function shared.Model_ApplyUICamera(m, id)
    local x,y,z,yaw,pitch,roll,anim,variation,frame,center = g.GetUICameraInfo(id)
    if x and y and z and yaw and pitch and roll then
        m:MakeCurrentCameraCustom()
        m:SetPosition(x,y,z)
        m:SetFacing(yaw)
        m:SetPitch(pitch)
        m:SetRoll(roll)
        m:UseModelCenterToTransform(center)
        local pos = m:TransformCameraSpaceToModelSpace(g.MODELFRAME_UI_CAMERA_POSITION)
        local target = m:TransformCameraSpaceToModelSpace(g.MODELFRAME_UI_CAMERA_TARGET)
        m:SetCameraPosition(pos:GetXYZ())
        m:SetCameraTarget(target:GetXYZ())
    end
    if anim and anim ~= -1 and frame ~= -1 then m:FreezeAnimation(anim,variation,frame)
    else m:SetAnimation(0,0) end
end
do
    local function reset(m)
        m.rotation, m.zoomLevel = m.defaultRotation, m.minZoom
        m:SetRotation(m.rotation)
        m:SetPosition(0,0,0)
        m:SetPortraitZoom(m.zoomLevel)
    end
    -- ModelFrames and ModelFrameMixin settings by race and sex. Left, right, top, bottom, sensitivity.
    local bounds = {
        HumanMale = {-0.4,0.4,1.2,-0.3,38},
        HumanFemale = {-0.3,0.3,1.2,-0.2,45},
        OrcMale = {-0.7,0.8,1.2,-0.3,30},
        OrcFemale = {-0.4,0.3,1.2,-0.3,37},
        DwarfMale = {-0.4,0.6,0.9,-0.2,44},
        DwarfFemale = {-0.3,0.3,0.9,-0.2,47},
        NightElfMale = {-0.5,0.5,1.5,-0.4,30},
        NightElfFemale = {-0.4,0.4,1.4,-0.4,33},
        ScourgeMale = {-0.4,0.4,1.1,-0.3,35},
        ScourgeFemale = {-0.3,0.4,1.1,-0.3,36},
        TaurenMale = {-0.7,0.9,1.1,-0.5,31},
        TaurenFemale = {-0.5,0.6,1.3,-0.4,32},
        GnomeMale = {-0.3,0.3,0.5,-0.2,52},
        GnomeFemale = {-0.3,0.3,0.5,-0.2,60},
        TrollMale = {-0.5,0.6,1.3,-0.4,27},
        TrollFemale = {-0.4,0.4,1.5,-0.4,31},
        GoblinMale = {-0.3,0.4,0.7,-0.2,43},
        GoblinFemale = {-0.3,0.3,0.7,-0.3,43},
        BloodElfMale = {-0.5,0.4,1.3,-0.3,36},
        BloodElfFemale = {-0.3,0.2,1.2,-0.3,38},
        DraeneiMale = {-0.6,0.6,1.4,-0.4,28},
        DraeneiFemale = {-0.3,0.3,1.4,-0.3,31},
        WorgenMale = {-0.6,0.8,1.2,-0.4,25},
        WorgenMaleAlt = {-0.4,0.4,1.3,-0.3,37},
        WorgenFemale = {-0.4,0.6,1.4,-0.4,25},
        WorgenFemaleAlt = {-0.3,0.3,1.2,-0.2,45},
        PandarenMale = {-0.7,0.9,1.1,-0.5,31},
        PandarenFemale = {-0.5,0.6,1.3,-0.4,32},
        NightborneMale = {-0.5,0.5,1.5,-0.4,30},
        NightborneFemale = {-0.4,0.4,1.4,-0.4,33},
        HighmountainTaurenMale = {-0.7,0.9,1.1,-0.5,31},
        HighmountainTaurenFemale = {-0.5,0.6,1.3,-0.4,32},
        VoidElfMale = {-0.5,0.4,1.3,-0.3,36},
        VoidElfFemale = {-0.3,0.2,1.2,-0.3,38},
        LightforgedDraeneiMale = {-0.6,0.6,1.4,-0.4,28},
        LightforgedDraeneiFemale = {-0.3,0.3,1.4,-0.3,31},
        MagharOrcMale = {-0.7,0.8,1.2,-0.3,30},
        MagharOrcFemale = {-0.4,0.3,1.2,-0.3,37},
        DarkIronDwarfMale = {-0.4,0.6,0.9,-0.2,44},
        DarkIronDwarfFemale = {-0.3,0.3,0.9,-0.2,47},
        KulTiranMale = {-0.6,0.7,1.5,-0.6,38},
        KulTiranFemale = {-0.6,0.7,1.5,-0.6,38},
        ZandalariTrollMale = {-0.5,0.6,1.3,-0.4,27},
        ZandalariTrollFemale = {-0.4,0.5,1.5,-0.4,31},
        VulperaMale = {-0.3,0.4,0.7,-0.2,43},
        VulperaFemale = {-0.3,0.3,0.7,-0.3,43},
        MechagnomeMale = {-0.3,0.3,0.5,-0.2,52},
        MechagnomeFemale = {-0.3,0.3,0.5,-0.2,60},
        DracthyrMale = {0,0,0,0,52},
        DracthyrFemale = {-0.3,0.3,0.5,-0.2,60},
        DracthyrMaleAlt = {-0.5,0.4,1.3,-0.3,36},
        DracthyrFemaleAlt = {-0.3,0.3,1.2,-0.2,45},
        HarronirMale = {-0.5,0.5,1.5,-0.4,30},
        HarronirFemale = {-0.4,0.4,1.4,-0.4,33},
        SkyborneMale = {-0.5,0.4,1.3,-0.3,36},
        SkyborneFemale = {-0.3,0.2,1.2,-0.3,38},
    }
    local function update(m, elapsed, speed)
        if m.mouseDown then
            if m.rotationCursorStart then
                local x = g.GetCursorPosition()
                rotate(m, m.rotation + (x - m.rotationCursorStart) * g.MODELFRAME_DRAG_ROTATION_CONSTANT, true)
                m.rotationCursorStart = x
            end
        elseif m.panning then
            local _, race = g.UnitRace("player")
            local key = race .. (g.UnitSex("player") == 2 and "Male" or "Female")
            if not era then
                if g.C_GameRules.GetActiveGameMode() == g.Enum.GameMode.Plunderstorm then key = "HumanMale" end
                local has, active = g.C_PlayerInfo.GetAlternateFormInfo()
                if has and active then key = key .. "Alt" end
            end
            local b = bounds[key]
            local x,y = g.GetCursorPosition()
            local scale, size = g.UIParent:GetEffectiveScale(), m:GetModelScale()
            local overlay = era and g.ModelPanningFrame or m.panningFrame
            if overlay then overlay:SetPoint("BOTTOMLEFT", x/scale-16, y/scale-16) end
            local zoom = 1 + (m.zoomLevel or m.minZoom) - m.minZoom
            local ratio = b[5] * 2^(zoom*2) * scale/size
            local function clamp(value, low, high)
                return math.max(low*scale*size, math.min(high*scale*size, value))
            end
            m:SetPosition(m.cameraX, clamp(m.cameraY+(x-m.cursorX)/ratio,b[1],b[2]),
                clamp(m.cameraZ+(y-m.cursorY)/ratio,b[4],b[3]))
        end
        local left, right
        if m.controlFrame then left, right = m.controlFrame.rotateLeftButton, m.controlFrame.rotateRightButton
        else
            local name = m:GetName()
            left = m.RotateLeftButton or name and g[name.."RotateLeftButton"]
            right = m.RotateRightButton or name and g[name.."RotateRightButton"]
        end
        if era then g.Model_UpdateRotation(m,left,right,elapsed,speed)
        else m:UpdateRotation(left,right,elapsed,g.ROTATIONS_PER_SECOND) end
    end
    if era then
        function shared.Model_OnHide(m) m.mouseDown = false end
        local function turn(m, step)
            m.rotation = m.rotation + step
            m:SetRotation(m.rotation)
            g.PlaySound(g.SOUNDKIT.IG_INVENTORY_ROTATE_CHARACTER)
        end
        function shared.Model_RotateLeft(m, step) turn(m, step or .03) end
        function shared.Model_RotateRight(m, step) turn(m, -(step or .03)) end
        function shared.Model_SetDefaultRotation(m, angle)
            m.defaultRotation, m.rotation = angle, angle
            m:SetRotation(angle)
        end
        shared.Model_Reset = reset
        function shared.Model_StartPanning(m, show)
            if show then g.ModelPanningFrame.model = m; g.ModelPanningFrame:Show() end
            m.panning = true
            m.cameraX, m.cameraY, m.cameraZ = m:GetPosition()
            m.cursorX, m.cursorY = g.GetCursorPosition()
        end
        function shared.Model_StopPanning(m)
            m.panning = false
            g.ModelPanningFrame:Hide()
        end
        shared.Model_OnUpdate = update
        function shared.ModelControlButton_OnMouseDown(b)
            b.bg:SetTexCoord(.015625,.265625,.1484375,.2734375)
            b.icon:SetPoint("CENTER",1,-1)
            b:GetParent().buttonDown = b
        end
        function shared.ModelControlButton_OnMouseUp(b)
            b.bg:SetTexCoord(.296875,.546875,.1484375,.2734375)
            b.icon:SetPoint("CENTER",0,0)
            b:GetParent().buttonDown = nil
        end
    else
        local model = {OnEvent=shared.Model_OnEvent, UpdateRotation=shared.Model_UpdateRotation,
            ResetModel=reset, OnUpdate=update, OnMouseWheel=shared.Model_OnMouseWheel}
        model.OnLoad = loadModel
        function model:ApplyRotation(angle,animate)
            if animate==nil then animate=true end
            self.rotation=angle
            self:SetRotation(angle,animate)
        end
        function model:StartPanning(frame)
            if self.panningFrame then self.panningFrame.model=nil end
            self.panningFrame=frame
            if frame then frame.model=self; frame:Show() end
            self.panning=true
            self.cameraX,self.cameraY,self.cameraZ=self:GetPosition()
            self.cursorX,self.cursorY=g.GetCursorPosition()
        end
        function model:StopPanning()
            self.panning=false
            if self.panningFrame then self.panningFrame:Hide() end
        end
        function model:OnMouseDown(button)
            if button=="RightButton" and not self.mouseDown then return self:StartPanning() end
            if button=="LeftButton" then shared.Model_OnMouseDown(self,button) end
            self:PostMouseDown(button)
        end
        function model:OnMouseUp(button)
            if button=="RightButton" and self.panning then return self:StopPanning() end
            if self.mouseDown then
                if button=="LeftButton" then self.mouseDown=false end
                self:PostMouseUp(button)
            end
        end
        function model:OnEnter()
            if not g.InputUtil.IsGamepadUIEnabled() then self.controlFrame:Show() end
        end
        function model:OnLeave()
            if not self.controlFrame:IsMouseOver() and not (self.panningFrame and self.panningFrame:IsShown()) then
                self.controlFrame:Hide()
            end
        end
        function model:OnHide()
            if self.panning then self:StopPanning() end
            self.mouseDown=false
            self.controlFrame:Hide()
        end
        for _,key in ipairs({"Init","PostMouseDown","PostMouseUp"}) do
            model[key]=function() end
            st.clientHooks=st.clientHooks or {}
            st.clientHooks["ModelFrameMixin."..key]=true
        end
        install("ModelFrameMixin",model)
    end
end
-- SharedXMLBase/TableUtil. Key comparisons ignore duplicate values and order.
function shared.CopyTransformedValuesAsKeys(t, op)
    local result = {}
    for _,v in ipairs(t) do result[op(v)] = v end
    return result
end
function shared.GetKeysArraySortedByValue(t)
    local keys = g.GetKeysArray(t)
    table.sort(keys,function(a,b) return t[a] < t[b] end)
    return keys
end
do
    local u = {}
    function u.SafeCountTable(t, array)
        if not t then return 0 end
        return array and #t or g.CountTable(t)
    end
    function u.SafeCountIndexTable(t) return u.SafeCountTable(t,true) end
    function u.ContainsAllKeys(a,b)
        for k in pairs(a) do if b[k] == nil then return false end end
        for k in pairs(b) do if a[k] == nil then return false end end
        return true
    end
    function u.CompareValuesAsKeys(a,b,op)
        return u.ContainsAllKeys(g.CopyTransformedValuesAsKeys(a,op),g.CopyTransformedValuesAsKeys(b,op))
    end
    function u.TrySet(t,k)
        if t[k] then return false end
        t[k] = true
        return true
    end
    function u.CopyUniqueByPredicate(t,array,op)
        local seen = {}
        return g.tFilter(t,function(v) return u.TrySet(seen,op(v)) end,array)
    end
    function u.CopyUnique(t,array) return u.CopyUniqueByPredicate(t,array,function(v) return v end) end
    function u.Execute(t,op) for _,v in pairs(t) do op(v) end end
    function u.ExecuteUntil(t,op)
        for _,v in pairs(t) do
            local result = op(v)
            if result then return result end
        end
        return nil
    end
    function u.Transform(t,op)
        local result = {}
        for _,v in pairs(t) do table.insert(result,op(v)) end
        return result
    end
    local function extreme(t,op,sign)
        local result, best = nil, math.huge
        for _,v in pairs(t) do
            local score = sign*op(v)
            if score < best then best, result = score, v end
        end
        return result
    end
    function u.FindMin(t,op) return extreme(t,op,1) end
    function u.FindMax(t,op) return extreme(t,op,-1) end
    function u.GetTableValueListFromEnumeration(k,...)
        local values = {}
        for _,row in ... do table.insert(values,row[k]) end
        return values
    end
    function u.GetHighestNumericalValueInTable(t)
        local best
        for _,v in pairs(t) do if type(v)=="number" and (not best or v>best) then best=v end end
        return best
    end
    function u.CreatePriorityTable(less, associative)
        local rows, q = {}, {}
        local function position(key)
            if not associative then return key end
            for i,row in ipairs(rows) do if row.key == key then return i end end
        end
        function q:Get(k)
            local row = rows[position(k)]
            return row and row.value or nil
        end
        function q:Remove(k)
            local i = position(k)
            if i then table.remove(rows,i) end
        end
        local function put(_,key,value)
            if associative then q:Remove(key) end
            if value == nil then return end
            local low, high = 1, #rows+1
            while low < high do
                local mid = math.floor((low+high)/2)
                if less(value,rows[mid].value) then high=mid else low=mid+1 end
            end
            table.insert(rows,low,{key=key,value=value})
        end
        if not associative then function q:Insert(value) put(self,nil,value) end end
        local function at(i)
            if era then return #rows>0 and rows[i].value end
            return #rows>0 and rows[i].value or nil
        end
        function q:GetTop() return at(1) end
        function q:GetBottom() return at(#rows) end
        function q:Pop()
            if #rows == 0 then return nil end
            local top = self:GetTop()
            table.remove(rows,1)
            return top
        end
        function q:Iterate(callback,...)
            for i,row in ipairs(rows) do
                local k = associative and row.key or i
                if era then
                    if callback(k,row.value) then return end
                elseif callback(k,row.value,...) then return end
            end
        end
        function q:Size() return #rows end
        function q:Clear() rows={} end
        return setmetatable(q,{__index=q.Get,__newindex=associative and put or function()
            error("Attempted to assign a value to an array-like priority queue index. Use Insert()/Remove() instead.")
        end})
    end
    install("TableUtil",u)
end
-- SharedXMLBase TableUtil, EnvironmentUtil and CvarUtil.
function shared.TableHasAnyEntries(t) return next(t) ~= nil end
function shared.ipairs_reverse(t)
    local function previous(tbl,i)
        i = i-1
        if tbl[i] ~= nil then return i,tbl[i] end
    end
    return previous,t,#t+1
end
function shared.InGlue() return g.C_Glue and g.C_Glue.IsOnGlueScreen and g.C_Glue.IsOnGlueScreen() end
function shared.GMError(...) if g.IsGMClient() then error(...) end end
function shared.RegisterCVar(name,value) g.C_CVar.RegisterCVar(name,value) end
function shared.SetCVarToDefault(name) g.SetCVar(name,g.GetCVarDefault(name)) end
function shared.GetCVarTable(name)
    local enc = g.C_EncodingUtil
    return enc.DeserializeCBOR(enc.DecodeBase64(g.GetCVar(name))) or {}
end
function shared.SetCVarTable(name,t)
    local enc = g.C_EncodingUtil
    g.SetCVar(name,enc.EncodeBase64(enc.SerializeCBOR(t)))
end
function shared.GetCVarTableValue(name,key,default) return g.GetCVarTable(name)[key] or default end
function shared.SetCVarTableValue(name,key,value)
    local t = g.GetCVarTable(name)
    t[key] = value
    g.SetCVarTable(name,t)
end

-- UIParentPanelManager and SharedUIPanelTemplates.
function shared.UIPanelCloseButton_OnClick(button)
    local parent = button:GetParent()
    if parent and (not parent.onCloseCallback or parent.onCloseCallback(button)) then g.HideUIPanel(parent) end
end
function shared.ValidateFramePosition(frame,padding,query)
    if not frame then return end
    local w,h,bar = g.GetScreenWidth(),g.GetScreenHeight(),g.MainActionBar:GetHeight()
    local x,y
    if frame:GetBottom() < bar+(padding or 15) then y=bar+frame:GetHeight()-h
    elseif frame:GetTop()>h then y=0 end
    if frame:GetLeft()<0 then x=0 elseif frame:GetRight()>w then x=w-frame:GetWidth() end
    if not (x or y) then return nil end
    if query then return 1 end
    x,y = x or frame:GetLeft(),y or (frame:GetTop()-h)
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT",nil,"TOPLEFT",x,y)
end

-- GameTime_Shared (Era) reads global AM/PM flags. GameTimeUtil defines local flags.
function shared.GameTime_ComputeStandardTime(h)
    local am,pm=true,false
    if era then am,pm=rawget(g,"GAMETIME_AM"),rawget(g,"GAMETIME_PM") end
    if h>12 then return h-12,pm end
    return h==0 and 12 or h,am
end
function shared.GameTime_ComputeMilitaryTime(h,am)
    if am and h==12 then return 0 end
    if not am and h<12 then return h+12 end
    return h
end
function shared.GameTime_ComputeMinutes(h,m,military,am)
    if not military then
        if am and h==12 then h=0 elseif not am and h~=12 then h=h+12 end
    end
    return 60*h+m
end
function shared.GameTime_GetTime(ampm)
    if g.GetCVarBool("timeMgrUseLocalTime") then return g.GameTime_GetLocalTime(ampm) end
    return g.GameTime_GetGameTime(ampm)
end

-- Classic FrameLocks tracks requested visibility separately from active overrides.
if era then
    local locks, base = {}, {}
    local function name(frame)
        local key = frame:GetName()
        if not key or key=="" then g.GMError("Frames controlled by FrameLocks must have names.") end
        return key
    end
    local function update(frame,requested)
        local key = name(frame)
        if base[key] == nil then
            base[key] = frame:IsShown()
            frame.originalShow,frame.originalHide = frame.Show,frame.Hide
            frame.Show,frame.Hide = g.SmartShow,g.SmartHide
        end
        if requested ~= nil then base[key]=requested end
        local shown = base[key]
        for _,lock in ipairs(g.FRAMELOCK_STATE_PRIORITIES) do
            local rule = locks[lock] and g.FRAMELOCK_STATES[lock][key]
            if rule=="shown" or rule=="hidden" then shown=rule=="shown"; break end
        end
        if shown then frame:originalShow() else frame:originalHide() end
    end
    function shared.SmartShow(frame) update(frame,true) end
    function shared.SmartHide(frame) update(frame,false) end
    function shared.IsFrameSmartShown(frame)
        local state = base[name(frame)]
        if state==nil then return frame:IsShown() end
        return state
    end
    function shared.UpdateFrameLock(frame) update(frame) end
    function shared.IsFrameLockActive(lock) return locks[lock] end
    function shared.SetFrameLock(lock,enabled)
        locks[lock] = enabled
        for key in pairs(g.FRAMELOCK_STATES[lock]) do if g[key] then update(g[key]) end end
        g.UIParent_ManageFramePositions()
    end
    function shared.AddFrameLock(lock) shared.SetFrameLock(lock,true) end
    function shared.RemoveFrameLock(lock) shared.SetFrameLock(lock,false) end
    -- The source file captures private state and a different set of frames.
    for _,key in ipairs({"SmartShow","SmartHide","IsFrameSmartShown","UpdateFrameLock","IsFrameLockActive",
            "SetFrameLock","AddFrameLock","RemoveFrameLock"}) do
        if st.installedFrom[key]=="blizzard-ui" then
            g[key],st.installedFrom[key]=shared[key],"fake_shared_utils.lua"
        end
    end
end
-- WorldFrame.xml uses global scripts on Era. Forever's ActionStatus.xml uses the mixin.
do
    local status = {}
    local function events(frame,prefix)
        for _,event in ipairs({"STARTED","SUCCEEDED","FAILED"}) do
            frame:RegisterEvent(prefix.."SCREENSHOT_"..event)
        end
    end
    local function show(frame,label,text)
        frame.startTime = g.GetTime()
        frame:SetAlpha(1)
        label:SetText(text)
        frame:Show()
    end
    function status:GetBestParent()
        if self.alternateParentFrame then return self.alternateParentFrame,1 end
        local parent = g.GetAppropriateTopLevelParent()
        if parent then
            if parent:IsVisible() then return parent,1 end
            if g.WorldFrame then return g.WorldFrame,parent:GetEffectiveScale() end
        end
        return nil,1
    end
    function status:UpdateParent()
        self:ClearAllPoints()
        local parent,scale = self:GetBestParent()
        self:SetParent(parent)
        self:SetFrameStrata("TOOLTIP")
        self:SetScale(scale)
        if parent then self:SetAllPoints(parent) end
    end
    function status:SetAlternateParentFrame(frame)
        self.alternateParentFrame = frame
        self:UpdateParent()
    end
    function status:ClearAlternateParentFrame() self:SetAlternateParentFrame(nil) end
    function status:OnLoad()
        events(self,g.InGlue() and "GLUE_" or "")
        self:ClearAlternateParentFrame()
        g.EventRegistry:RegisterCallback("UI.AlternateTopLevelParentChanged",self.UpdateParent,self)
        if not era then
            g.EventRegistry:RegisterCallback("UI.TopLevelParentShown",self.UpdateParent,self)
            g.EventRegistry:RegisterCallback("UI.TopLevelParentHidden",self.UpdateParent,self)
        end
    end
    function status:DisplayMessage(text) show(self,self.Text,text) end
    function status:OnUpdate()
        local elapsed = g.GetTime()-self.startTime
        if elapsed<2 then self:SetAlpha(1-elapsed/2) else self:Hide() end
    end
    local function screenshot(frame,event,legacy)
        if event=="SCREENSHOT_STARTED" then frame:Hide(); return end
        frame.startTime = g.GetTime()
        frame:SetAlpha(1)
        local message = event=="SCREENSHOT_SUCCEEDED" and g.SCREENSHOT_SUCCESS or
            event=="SCREENSHOT_FAILED" and g.SCREENSHOT_FAILURE
        if message then
            if legacy then g.ActionStatus_DisplayMessage(message,true) else frame:DisplayMessage(message) end
        end
        frame:Show()
    end
    function status:OnEvent(event) screenshot(self,(event:gsub("^GLUE_",""))) end
    install("ActionStatusMixin",status)
    function shared.ActionStatus_OnLoad(frame) events(frame,"") end
    function shared.ActionStatus_OnEvent(frame,event) screenshot(frame,event,true) end
    function shared.ActionStatus_DisplayMessage(text,force)
        if force or g.GetCVar("showNewbieTips")=="1" then show(g.ActionStatus,g.ActionStatusText,text) end
    end
    shared.ActionStatus_OnUpdate = status.OnUpdate
    local function message(text)
        if era then g.ActionStatus_DisplayMessage(text,true) else g.ActionStatus:DisplayMessage(text) end
    end
    local function toggle(key)
        if g.GetCVar("Sound_EnableAllSound")=="0" then message(g.SOUND_DISABLED); return end
        local enabled = g.GetCVar(key)=="0"
        local value = enabled and 1 or 0
        g.SetCVar(key,value)
        if key=="Sound_EnableSFX" then
            g.SetCVar("Sound_EnableAmbience",value)
            g.SetCVar("Sound_EnableDialog",value)
        end
        if key=="Sound_EnableMusic" then message(enabled and g.MUSIC_ENABLED or g.MUSIC_DISABLED)
        else message(enabled and g.SOUND_EFFECTS_ENABLED or g.SOUND_EFFECTS_DISABLED) end
    end
    function shared.Sound_ToggleSound() toggle("Sound_EnableSFX") end
    function shared.Sound_ToggleMusic() toggle("Sound_EnableMusic") end
    function shared.Sound_ToggleAmbience() toggle("Sound_EnableAmbience") end
    local function volume(step)
        local current = tonumber(g.GetCVar("Sound_MasterVolume"))
        if current then g.SetCVar("Sound_MasterVolume",math.max(0,math.min(1,current+step))) end
    end
    function shared.Sound_MasterVolumeUp() volume(g.SOUND_MASTERVOLUME_STEP) end
    function shared.Sound_MasterVolumeDown() volume(-g.SOUND_MASTERVOLUME_STEP) end
end
-- SharedXMLBase/Flags and EnumUtil.
do
    local bit = g.bit
    function shared.Flags_CreateMask(...)
        local mask=0
        for i=1,select("#",...) do mask=bit.bor(mask,(select(i,...))) end
        return mask
    end
    function shared.Flags_CreateMaskFromTable(t)
        local mask=0
        for _,flag in pairs(t) do mask=bit.bor(mask,flag) end
        return mask
    end
    local util={}
    function util.MakeFlags(...)
        local t={}
        for i=1,select("#",...) do t[select(i,...)]=bit.lshift(1,i-1) end
        return t
    end
    function util.IsSet(mask,flag) return bit.band(mask,flag)==flag end
    function util.IsAnySet(mask,flag) return bit.band(mask,flag)~=0 end
    function util.IsAnythingSet(mask) return mask~=0 end
    function util.Combine(mask,flag,value)
        return value and bit.bor(mask,flag) or bit.band(mask,bit.bnot(flag))
    end
    install("FlagsUtil",util)
    local flags={}
    function flags:OnLoad(value) self.flags=value or 0 end
    function flags:AddNamedFlagsFromTable(t) assert(t.flags==nil); g.Mixin(self,t) end
    function flags:AddNamedMask(k,value) assert(self[k]==nil); self[k]=value end
    function flags:Set(flag) self.flags=bit.bor(self.flags,flag) end
    function flags:Clear(flag) self.flags=bit.band(self.flags,bit.bnot(flag)) end
    function flags:SetOrClear(flag,set) if set then self:Set(flag) else self:Clear(flag) end end
    function flags:ClearAll() self.flags=0 end
    function flags:IsAnySet() return self.flags~=0 end
    function flags:AreNoneSet() return self.flags==0 end
    function flags:AreAnySet(flag) return util.IsAnySet(self.flags,flag) end
    function flags:IsSet(flag) return util.IsSet(self.flags,flag) end
    function flags:GetFlags() return self.flags end
    install("FlagsMixin",flags)
    function shared.CreateFlags(value)
        local f=g.CreateFromMixins(g.FlagsMixin)
        f:OnLoad(value)
        return f
    end
    local dirty=g.CreateFromMixins(flags)
    function dirty:OnLoad() flags.OnLoad(self); self.isDirty=false end
    function dirty:MarkDirty(flag)
        if flag~=nil then self:Set(flag) end
        self.isDirty=true
    end
    function dirty:MarkClean() self:ClearAll(); self.isDirty=false end
    function dirty:IsDirty(flag)
        if flag~=nil then return self:IsSet(flag) end
        return self.isDirty
    end
    install("DirtyFlagsMixin",dirty)
    install("EnumUtil",{
        MakeEnum=function(...) return g.tInvert({...}) end,
        IsValid=function(t,v) return g.tContains(t,v) end,
        GenerateNameTranslation=function(t)
            local keys=g.tInvert(t)
            return function(v) return keys[v] or g.UNKNOWN..v end
        end,
    })
    install("SettingsLayoutMixin",{
        Init=function(self,kind) self.layoutType=kind end,
        GetLayoutType=function(self) return self.layoutType end,
        IsVerticalLayout=function(self) return self:GetLayoutType()==g.SettingsLayoutMixin.LayoutType.Vertical end,
    })
end
install(nil, shared)
do
    local frame = g.ActionStatus
    if frame and frame.Hide then
        frame:Hide()
        if era then
            frame:SetScript("OnUpdate",g.ActionStatus_OnUpdate)
            frame:SetScript("OnEvent",g.ActionStatus_OnEvent)
            g.ActionStatus_OnLoad(frame)
        else
            g.Mixin(frame,g.ActionStatusMixin)
            frame:SetScript("OnUpdate",frame.OnUpdate)
            frame:SetScript("OnEvent",frame.OnEvent)
            frame:OnLoad()
        end
    end
end

-- Blizzard_FrameXMLUtil/CurrencyContainer.lua and PartyUtil.lua
local currency, party = {}, {}
function currency.GetCurrencyContainerInfo(id, count, name, icon, quality)
    local info = g.C_CurrencyInfo.GetCurrencyContainerInfo(id, count)
    if info then return info.name, info.icon, info.displayAmount, info.quality end
    return name, icon, count, quality
end
function currency.GetCurrencyContainerInfoForAlert(id, count, name, icon, quality)
    if g.C_CurrencyInfo.IsCurrencyContainer(id, count) then
        return g.CurrencyContainerUtil.GetCurrencyContainerInfo(id, count, name, icon, quality)
    end
    return name, icon, count, quality
end
install("CurrencyContainerUtil", currency)

function party.GetMinLevel()
    local minimum = math.huge
    for _, unit in ipairs({ "player", "party1", "party2", "party3", "party4" }) do
        if g.UnitExists(unit) then minimum = math.min(minimum, g.UnitLevel(unit)) end
    end
    return minimum
end
function party.CanLeaveInstance()
    if not g.IsInGroup() or not g.IsInGroup(g.LE_PARTY_CATEGORY_INSTANCE) or g.IsPartyWorldPVP() then return false end
    local _, kind = g.IsInInstance()
    if kind == "pvp" or kind == "arena" then return false end
    local slot = g.GetPartyLFGID()
    return (slot and g.GetLFGCategoryForID(slot)) ~= g.LE_LFG_CATEGORY_WORLDPVP
end
function party.GetPhasedReasonString(reason, unit)
    local r = g.Enum.PhaseReason
    if reason == r.WarMode then
        return g.C_PvP.IsWarModeDesired() and g.PARTY_PLAYER_WARMODE_DISABLED or g.PARTY_PLAYER_WARMODE_ENABLED
    elseif reason == r.ChromieTime then
        local active = g.C_PlayerInfo.IsPlayerInChromieTime()
        local target = active and "player" or unit
        local option = g.C_ChromieTime.GetChromieTimeExpansionOption(g.UnitChromieTimeID(target))
        local fmt = target == "player" and g.PARTY_PLAYER_CHROMIE_TIME_SELF_LOCATION or g.PARTY_PLAYER_CHROMIE_TIME_OTHER_LOCATION
        local instruction = g.PARTY_PLAYER_CHROMIE_TIME_INELIGIBLE
        if active or g.C_PlayerInfo.CanPlayerEnterChromieTime() then
            local faction = g.UnitFactionGroup("player")
            instruction = g["PARTY_PLAYER_CHROMIE_TIME_" .. (active and "SELF_" or "OTHER_") .. faction:upper()]
        end
        return g.PARTY_PLAYER_CHROMIE_TIME_FMT:format(fmt:format(option and option.name or ""), instruction)
    elseif reason == r.TimerunningHwt then return g.PARTY_PLAYER_DIFFERENT_WORLD_TIER
    elseif reason == r.Phasing then return g.PARTY_PHASED_MESSAGE
    elseif reason == r.Sharding then
        if g.UnitInPartyShard("player") then return g.PARTY_PLAYER_SHARDED_TARGET_NOT_IN_PARTY_PHASE end
        if g.UnitInPartyShard(unit) then return g.PARTY_PLAYER_SHARDED_NOT_IN_PARTY_SHARD end
        return g.PARTY_PLAYER_SHARDED_NEITHER_IN_PARTY_SHARD
    elseif not era and reason == r.RuleSet then return g.PARTY_PLAYER_SHARDED_INCOMPATIBLE_RULESET end
end
install("PartyUtil", party)

-- Blizzard_FrameXMLUtil/Camelot/NameUtil.lua uses surnames even on the same realm.
if not era then
    local names = {}
    local function join(first, last)
        if last then return first .. g.Constants.CharacterNameSeparatorConsts.CHARACTERNAME_SURNAME_SEPARATOR .. last end
        return first
    end
    function names.FormatUnitNameForDisplay(unit) return join(g.UnitName(unit)) end
    function names.GetUnmodifiedUnitFullName(unit) return join(g.UnitNameUnmodified(unit)) end
    function names.GetFullNameWithoutRealm(first, last)
        if first and first ~= "" and last and last ~= "" then return join(first, last) end
        return first
    end
    function names.SplitPlayerNameIntoParts(name)
        return name:match("^([^-]+)" .. g.Constants.CharacterNameSeparatorConsts.CHARACTERNAME_SURNAME_SEPARATOR .. "(.*)")
    end
    function names.GetUnitFirstName(unit)
        local name = g.UnitName(unit)
        if name and g.RegionalUniqueNamesEnabled() then return names.SplitPlayerNameIntoParts(name) or name end
        return name
    end
    function names.IsPlayerMe(first, last)
        local player, surname = g.UnitNameUnmodified("player")
        return player == first and surname == last
    end
    install("NameUtil", names)
end

-- Blizzard_SharedXMLBase/ExportUtil.lua uses six-bit symbols, low bits first.
local export, writer, reader = {}, {}, {}
local alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
function export.ConvertToBase64(entries)
    local result, bits, value = {}, 0, 0
    for _, entry in ipairs(entries) do
        local v, width = entry.value, entry.bitWidth
        if v >= g.bit.lshift(1, width) then
            error(("Data entry has higher value than storable in bitWidth. (%d in %d bits)"):format(v, width))
        end
        while width > 0 do
            local take = math.min(6 - bits, width)
            value = value + (v % 2^take) * 2^bits
            v, bits, width = g.bit.rshift(v, take), bits + take, width - take
            if bits == 6 then
                result[#result + 1] = alphabet:sub(value + 1, value + 1)
                bits, value = 0, 0
            end
        end
    end
    if bits > 0 then result[#result + 1] = alphabet:sub(value + 1, value + 1) end
    return table.concat(result)
end
function export.ConvertFromBase64(text)
    local values = {}
    for i = 1, #text do
        local index = alphabet:find(text:sub(i, i), 1, true)
        if index then values[#values + 1] = index - 1 end
    end
    return values
end
function export.MakeExportDataStream() return g.CreateAndInitFromMixin(g.ExportDataStreamMixin) end
function export.MakeImportDataStream(text) return g.CreateAndInitFromMixin(g.ImportDataStreamMixin, text) end
function writer:Init() self.dataEntries = {} end
function writer:AddValue(width, value)
    self.dataEntries[#self.dataEntries + 1] = { bitWidth = width, value = value }
end
function writer:GetExportString() return g.ExportUtil.ConvertToBase64(self.dataEntries) end
function reader:Init(text)
    self.dataValues = g.ExportUtil.ConvertFromBase64(text)
    self.currentIndex, self.currentExtractedBits, self.currentRemainingValue = 1, 0, self.dataValues[1]
end
function reader:ExtractValue(width)
    if self.currentIndex > #self.dataValues then return nil end
    local value, bits = 0, 0
    while bits < width do
        local take = math.min(6 - self.currentExtractedBits, width - bits)
        value = value + g.bit.lshift(self.currentRemainingValue % 2^take, bits)
        bits = bits + take
        self.currentExtractedBits = self.currentExtractedBits + take
        if self.currentExtractedBits == 6 then
            self.currentIndex, self.currentExtractedBits = self.currentIndex + 1, 0
            self.currentRemainingValue = self.dataValues[self.currentIndex]
        else self.currentRemainingValue = g.bit.rshift(self.currentRemainingValue, take) end
    end
    return value
end
function reader:GetNumberOfBits() return 6 * #self.dataValues end
install("ExportUtil", export)
install("ExportDataStreamMixin", writer)
install("ImportDataStreamMixin", reader)

-- Blizzard_FrameXMLUtil/ItemUtil.lua, with Camelot/ItemUtil.lua overrides.
if g.ItemButtonUtil and st.generated["ItemButtonUtil.GetItemContext"] then
    local u, funcs = g.ItemButtonUtil, {}
    local c, result = u.ItemContextEnum, u.ItemContextMatchResult
    local registry = g.CreateFromMixins(g.CallbackRegistryMixin)
    registry:OnLoad()
    registry:GenerateCallbackEvents({"ItemContextChanged"})
    function funcs.RegisterCallback(...) return registry:RegisterCallback(...) end
    function funcs.UnregisterCallback(...) return registry:UnregisterCallback(...) end
    function funcs.TriggerEvent(...) return registry:TriggerEvent(...) end
    if not era then
        local pending
        function funcs.IsItemSelectionSourceTrackingEnabled() return true end
        function funcs.ShouldOpenBagsForEnchantSelection() return false end
        function funcs.MarkItemSelectionFromBag() pending = 1 end
        function funcs.MarkItemSelectionFromActionBarItem() pending = 2 end
        function funcs.ClearPendingItemSelectionSource() pending = nil end
        function funcs.GetPendingItemSelectionSource() return pending end
        function funcs.ConsumePendingItemSelectionSource()
            local source = pending
            pending = nil
            return source
        end
        function funcs.ShouldOpenCharacterFrameForEnchantSelection()
            return not u.IsItemSelectionSourceTrackingEnabled() or u.GetPendingItemSelectionSource() == 1
        end
    end
    -- Era exposes these methods without the underlying frame helpers.
    -- Invoke the globals directly so the missing call stays visible.
    function funcs.OpenAndFilterBags(frame)
        u.TriggerEvent(u.Event.ItemContextChanged)
        frame.closeBagsOnHide = OpenAllBagsMatchingContext(frame) > 0
    end
    function funcs.OpenAndFilterCharacterFrame()
        u.TriggerEvent(u.Event.ItemContextChanged)
        ShowCharacterFrameIfMatchesContext()
    end
    function funcs.CloseFilteredBags(frame)
        u.TriggerEvent(u.Event.ItemContextChanged)
        if frame.closeBagsOnHide then
            g.CloseAllBags(frame, true)
            frame.closeBagsOnHide = nil
        end
    end
    local function shown(f) return f and f:IsShown() end
    function funcs.GetItemContext()
        local interaction, professions, spell = g.ItemInteractionFrame, g.ProfessionsFrame, g.C_Spell
        if shown(g.ScrappingMachineFrame) then return c.Scrapping end
        if shown(interaction) then
            local kind, types = interaction:GetInteractionType(), g.Enum.UIItemInteractionType
            if kind == types.CleanseCorruption then return c.CleanseCorruption end
            if kind == types.RunecarverScrapping then return c.RunecarverScrapping end
            if kind == types.ItemConversion then return c.ItemConversion end
        end
        if professions and professions.CraftingPage:IsVisible() and professions:GetCurrentRecraftingRecipeID() ~= nil then
            return c.ItemRecrafting
        end
        if shown(g.RuneforgeFrame) then return g.RuneforgeFrame:GetItemContext() end
        if spell.TargetSpellReplacesBonusTree() then return c.ReplaceBonusTree end
        if shown(g.SoulbindViewer) then return c.Soulbinds end
        if shown(g.ChallengesKeystoneFrame) then return c.MythicKeystone end
        if shown(g.ItemUpgradeFrame) then return c.UpgradableItem end
        if spell.TargetSpellJumpsUpgradeTrack() then return c.JumpUpgradeTrack end
        if g.BankPanel and g.BankPanel:IsVisible() then return c.BankDepositing end
        if not era and shown(g.GuildBankFrame) and g.C_Bank then return c.GuildBankDepositing end
        if spell.TargetSpellIsEnchanting() then return c.Enchanting end
        if not era and spell.TargetSpellChecksItemCondition() then return c.CheckItemCondition end
        if not era and spell.GetTargetSpellID() == 6991 then return c.FeedPet end
        return nil
    end
    function funcs.HasItemContext() return u.GetItemContext() ~= nil end
    local conduitUpgrades = {184359, 187148, 187216, 190184, 190640, 190644, 190956}
    local function match(value) return value and result.Match or result.Mismatch end
    function funcs.GetItemContextMatchResultForItem(loc)
        local context, item = u.GetItemContext(), g.C_Item
        if context == nil or not item.DoesItemExist(loc) then return result.DoesNotApply end
        if context == c.Scrapping then return match(item.CanScrapItem(loc)) end
        if context == c.CleanseCorruption then return match(item.IsItemCorrupted(loc)) end
        if context == c.RunecarverScrapping then return match(g.C_LegendaryCrafting.IsRuneforgeLegendary(loc)) end
        if context == c.ItemConversion then return match(item.IsItemConvertibleAndValidForPlayer(loc)) end
        if context == c.PickRuneforgeBaseItem then return match(g.C_LegendaryCrafting.IsValidRuneforgeBaseItem(loc)) end
        if context == c.ReplaceBonusTree then return match(item.DoesItemMatchBonusTreeReplacement(loc)) end
        if context == c.CheckItemCondition then return match(item.DoesItemMatchSpellItemCondition(loc)) end
        if context == c.SelectRuneforgeItem then return match(g.RuneforgeUtil.IsUpgradeableRuneforgeLegendary(loc)) end
        if context == c.SelectRuneforgeUpgradeItem then return match(g.RuneforgeFrame:IsUpgradeItemValidForRuneforgeLegendary(loc)) end
        if context == c.Soulbinds then
            return match(item.IsItemConduit(loc) or g.tContains(conduitUpgrades, item.GetItemID(loc)))
        end
        if context == c.MythicKeystone then
            return match(item.IsItemKeystoneByID(item.GetItemID(loc)) and g.C_ChallengeMode.CanUseKeystoneInCurrentMap(loc))
        end
        if context == c.UpgradableItem then return match(g.C_ItemUpgrade.CanUpgradeItem(loc)) end
        if context == c.ItemRecrafting then
            local guid, skills = item.GetItemGUID(loc), g.C_TradeSkillUI
            local recipe = guid and skills.IsOriginalCraftRecipeLearned(guid) and g.ProfessionsFrame:GetCurrentRecraftingRecipeID()
            return match(recipe and skills.DoesRecraftingRecipeAcceptItem(loc, recipe))
        end
        if context == c.JumpUpgradeTrack then return match(item.DoesItemMatchTrackJump(loc)) end
        if context == c.BankDepositing then return match(g.C_Bank.IsItemAllowedInBankType(g.BankFrame:GetActiveBankType(), loc)) end
        if context == c.GuildBankDepositing then return match(g.C_Bank.IsItemAllowedInBankType(g.Enum.BankType.Guild, loc)) end
        if context == c.Enchanting then return match(item.DoesItemMatchTargetEnchantingSpell(loc)) end
        if context == c.FeedPet then return match(g.C_PetInfo.CanPetEatItem(item.GetItemID(loc))) end
        return result.DoesNotApply
    end
    local function scan(count, bag)
        local loc = g.ItemLocation:CreateEmpty()
        for index = 1, count do
            if bag ~= nil then loc:SetBagAndSlot(bag, index) else loc:SetEquipmentSlot(index) end
            if u.GetItemContextMatchResultForItem(loc) == result.Match then return result.Match end
        end
        return result.Mismatch
    end
    function funcs.GetItemContextMatchResultForContainer(bag)
        local context = u.GetItemContext()
        if context == nil or (not era and context == c.BankDepositing) then return result.DoesNotApply end
        return scan(g.ContainerFrame_GetContainerNumSlots(bag), bag)
    end
    function funcs.GetItemContextMatchResultForPaperDollFrame()
        if u.GetItemContext() == nil then return result.DoesNotApply end
        return scan(g.INVSLOT_LAST_EQUIPPED - g.INVSLOT_FIRST_EQUIPPED + 1)
    end
    install("ItemButtonUtil", funcs)
end

-- FrameXMLUtil/ItemUtil. Older client surfaces can lack a dependency of a shared helper.
do
    local transmog, u = {}, {}
    function transmog:Init(primary,secondary,illusion)
        local none=g.Constants.Transmog.NoTransmogID
        self.appearanceID,self.secondaryAppearanceID,self.illusionID=primary,secondary or none,illusion or none
    end
    function transmog:Clear() self:Init(g.Constants.Transmog.NoTransmogID) end
    function transmog:IsEqual(other)
        return not not other and self.appearanceID==other.appearanceID
            and self.secondaryAppearanceID==other.secondaryAppearanceID and self.illusionID==other.illusionID
    end
    function transmog:ConfigureSecondaryForMainHand(paired)
        local t=g.Constants.Transmog
        self.secondaryAppearanceID=paired and t.MainHandTransmogIsPairedWeapon or t.MainHandTransmogIsIndividualWeapon
    end
    function transmog:IsMainHandIndividualWeapon()
        return self.secondaryAppearanceID==g.Constants.Transmog.MainHandTransmogIsIndividualWeapon
    end
    function transmog:IsMainHandPairedWeapon()
        return self.secondaryAppearanceID==g.Constants.Transmog.MainHandTransmogIsPairedWeapon
    end
    install("ItemTransmogInfoMixin",transmog)
    function u.CreateItemTransmogInfo(...) return g.CreateAndInitFromMixin(g.ItemTransmogInfoMixin,...) end
    function u.GetItemDetails(link,count,isCurrency,source)
        if not isCurrency then
            local name,itemLink,quality,_,_,_,_,_,_,icon=g.C_Item.GetItemInfo(link)
            return name,icon,count,quality,itemLink
        end
        local id=g.C_CurrencyInfo.GetCurrencyIDFromLink(link)
        local info=g.C_CurrencyInfo.GetCurrencyInfoFromLink(link)
        local name,icon,quantity,quality=g.CurrencyContainerUtil.GetCurrencyContainerInfoForAlert(
            id,count,info.name,info.iconFileID,info.quality)
        if source==g.LOOT_SOURCE_GARRISON_CACHE then name=g.GARRISON_RESOURCES_LOOT:format(quantity)
        elseif quantity>1 then name=g.CURRENCY_QUANTITY_TEMPLATE:format(quantity,name) end
        return name,icon,quantity,quality,link
    end
    function u.GetItemHyperlink(id)
        if era then return select(2,g.C_Item.GetItemInfo(id)) end
        return (select(2,g.C_Item.GetItemInfo(id)))
    end
    function u.PickupBagItem(loc)
        local bag,slot=loc:GetBagAndSlot()
        if bag and slot then g.C_Container.PickupContainerItem(bag,slot) end
    end
    function u.GetCraftingReagentCount(id,characterOnly)
        local bank=era or g.ReagentsFromBankAllowed()
        return g.C_Item.GetItemCount(id,bank,false,bank,bank and not characterOnly)
    end
    function u.IterateBagSlots(bag,cb)
        for slot=1,g.ContainerFrame_GetContainerNumSlots(bag) do
            local loc=g.ItemLocation:CreateFromBagAndSlot(bag,slot)
            if g.C_Item.DoesItemExist(loc) and cb(loc) then return true end
        end
        return false
    end
    function u.IterateInventorySlots(first,last,cb)
        for slot=first,last do
            local loc=g.ItemLocation:CreateFromEquipmentSlot(slot)
            if g.C_Item.DoesItemExist(loc) and cb(loc) then return end
        end
    end
    function u.IteratePlayerInventory(cb)
        for bag=g.Enum.BagIndex.Backpack,g.NUM_TOTAL_BAG_FRAMES do
            if g.ItemUtil.IterateBagSlots(bag,cb) then return true end
        end
        if not era and g.C_ActionBar.ShouldShowKeyring() then return g.ItemUtil.IterateBagSlots(g.KEYRING_CONTAINER,cb) end
        return false
    end
    function u.IteratePlayerInventoryAndEquipment(cb)
        if not g.ItemUtil.IteratePlayerInventory(cb) then
            g.ItemUtil.IterateInventorySlots(g.INVSLOT_FIRST_EQUIPPED,g.INVSLOT_LAST_EQUIPPED,cb)
        end
    end
    function u.FilterOwnedItems(ids)
        local owned,filtered={},{}
        g.ItemUtil.IteratePlayerInventory(function(loc) owned[g.C_Item.GetItemID(loc)]=true end)
        for _,id in ipairs(ids) do if owned[id] then filtered[#filtered+1]=id end end
        return filtered
    end
    function u.DoesAnyItemSlotMatchItemContext()
        local found=false
        local b=g.ItemButtonUtil
        g.ItemUtil.IteratePlayerInventoryAndEquipment(function(loc)
            found=b.GetItemContextMatchResultForItem(loc)==b.ItemContextMatchResult.Match
            return found
        end)
        return found
    end
    local function convert(method)
        return function(values)
            local out={}
            for _,v in ipairs(values) do out[#out+1]=g.Item[method](g.Item,v) end
            return out
        end
    end
    u.TransformItemIDsToItems=convert("CreateFromItemID")
    u.TransformItemLocationsToItems=convert("CreateFromItemLocation")
    u.TransformItemGUIDsToItems=convert("CreateFromItemGUID")
    u.TransformItemLocationItemsToGUIDItems=convert("CreateFromItemLocation")
    function u.GetValidatedItemLocation(slot)
        if slot then
            local loc=g.ItemLocation:CreateFromEquipmentSlot(slot)
            if loc:IsValid() then return loc end
        end
        return nil
    end
    function u.GetEmptyEquipSlotTooltipForSlotName(name)
        if name then return g[name:upper()] end
        return nil
    end
    function u.GetEmptyEquipSlotTooltip(slot)
        if not slot then return nil end
        local _,_,_,name=g.C_PaperDollInfo.GetInventorySlotInfoForInvSlot(slot)
        return g.ItemUtil.GetEmptyEquipSlotTooltipForSlotName(name)
    end
    function u.DisplayEquipSlotTooltip(frame,tip,slot,suppress,relic)
        if suppress then g.GameTooltip_SuppressAutomaticCompareItem(tip) end
        if not tip:SetInventoryItem("player",slot) then
            tip:SetOwner(frame,"ANCHOR_RIGHT")
            if relic and g.UnitHasRelicSlot("player") then tip:SetText(g.RELICSLOT)
            else tip:SetText(g.ItemUtil.GetEmptyEquipSlotTooltip(slot)); tip:Show() end
        end
    end
    function u.GetEquipSlotTexture(slot)
        if not slot then return nil end
        local loc=g.ItemUtil.GetValidatedItemLocation(slot)
        if loc then return (g.C_Item.GetItemIcon(loc)) end
        local _,icon=g.C_PaperDollInfo.GetInventorySlotInfoForInvSlot(slot)
        return icon
    end
    install("ItemUtil",u)
end
if era or not g.GamepadMode then return end

-- Blizzard_Gamepad/Utility/Bindings/HoldBindings.lua. Keep physical, active
-- and delayed visual flags separate so a two-button chord cancels targeting.
local m, mode, flags = {}, g.GamepadMode, g.GamepadTargetingState
local manager = g.GamepadSharedUtility.InputBindingManager
local stack = manager.bindingSetStack or {}
local override, hud, held, active, visual, timer = false, false, flags.NONE, flags.NONE, flags.NONE
local function coreActive()
    if manager.bindingSetStack then return manager:IsOnlyCoreBindingSetActive() end
    for _, set in ipairs(stack) do if not set.treatBindsAsCore then return override end end
    return true
end
local callbacks = g.CreateFromMixins(g.CallbackRegistryMixin)
local events = { "InputModifierStateChanged", "CrossBarModifierStateChanged", "TargetModifierChanged",
    "TargetModifierStateChanged", "TargetModifierStateCancelled", "TargetModifierVisualStateChanged" }
callbacks:GenerateCallbackEvents(events)
callbacks:OnLoad()
for _, event in ipairs(events) do
    local suffix = event == "InputModifierStateChanged" and "InputModifierStateChangeCallback" or event
    m["Register" .. suffix] = function(fn, owner) callbacks:RegisterCallback(event, fn, owner) end
    m["Unregister" .. suffix] = function(owner) callbacks:UnregisterCallback(event, owner) end
end
local function toggle() return g.GetCVarBool("GamepadHudModifierUsesToggle") end
function m.GetHudModifierUsesToggle() return not toggle() end
function m.IsHUDBindingModifierDown() return hud end
function m.SetHUDBindingModifier(down)
    if hud == down or down and not coreActive() then return end
    hud = down
    callbacks:TriggerEvent("InputModifierStateChanged", down)
end
function m.OnHUDBindingModifierChanged(down)
    if not toggle() then mode.SetHUDBindingModifier(down)
    elseif down then mode.SetHUDBindingModifier(not hud) end
end
function m.GetLeftTargetModifierFlag() return g.GetCVarBool("GamepadSwapTargetModifiers") and flags.HOSTILE or flags.FRIENDLY end
function m.GetRightTargetModifierFlag() return g.GetCVarBool("GamepadSwapTargetModifiers") and flags.FRIENDLY or flags.HOSTILE end
function m.OnLeftTargetModifierChanged(down) mode.OnTargetModifierChanged(mode.GetLeftTargetModifierFlag(), down) end
function m.OnRightTargetModifierChanged(down) mode.OnTargetModifierChanged(mode.GetRightTargetModifierFlag(), down) end
function m.IsTargetingModifierDown(flag)
    if flag == nil then return active ~= flags.NONE end
    return active == flag
end
function m.HasTargetingModifierVisualState() return visual ~= flags.NONE end
function m.GetTargetingModifierVisualState() return visual end
function m.OnTargetModifierChanged(flag, down)
    if not toggle() then mode.SetTargetModifier(flag, down)
    elseif down then mode.SetTargetModifier(flag, not mode.IsTargetingModifierDown(flag)) end
    callbacks:TriggerEvent("TargetModifierChanged", flag, down)
end
local function applyVisual()
    visual = active
    callbacks:TriggerEvent("TargetModifierVisualStateChanged", visual)
end
function m.SetTargetModifier(flag, down)
    if g.bit.band(held, flag) == (down and flag or 0) or down and not coreActive() then return end
    held = down and g.bit.bor(held, flag) or g.bit.band(held, g.bit.bnot(flag))
    if down and (held == flags.FRIENDLY or held == flags.HOSTILE) then
        active = flag
        callbacks:TriggerEvent("TargetModifierStateChanged", active)
        if toggle() then applyVisual()
        else timer = g.C_Timer.NewTimer(tonumber(g.GetCVar("GamepadTargetingModifierVisualDelay")), applyVisual) end
    elseif active ~= flags.NONE then
        if timer then timer:Cancel(); timer = nil end
        local previous = active
        active, visual = flags.NONE, flags.NONE
        if down then callbacks:TriggerEvent("TargetModifierStateCancelled", previous)
        else callbacks:TriggerEvent("TargetModifierStateChanged", active) end
        applyVisual()
    end
    if down and held == flags.BOTH then mode.SetHUDBindingModifier(true)
    elseif held == flags.NONE then mode.SetHUDBindingModifier(false) end
end
function m.OnCrossBarModifierChanged(mod, down) callbacks:TriggerEvent("CrossBarModifierStateChanged", mod, down) end
function m.ResetModifiers()
    mode.SetHUDBindingModifier(false)
    mode.SetTargetModifier(flags.FRIENDLY, false)
    mode.SetTargetModifier(flags.HOSTILE, false)
end
function m.IsBindingDown(binding)
    for _, key in ipairs({ g.GetBindingKey(binding, 1) }) do if g.IsKeyDown(key) then return true end end
    return false
end
function m.IsLeftModifierDown() return mode.IsBindingDown("GAMEPADLEFTMOD") and (coreActive() or override) end
function m.IsRightModifierDown() return mode.IsBindingDown("GAMEPADRIGHTMOD") and (coreActive() or override) end
function m.GetOverrideAllowLeftRightModifiers() return override end
function m.SetOverrideAllowLeftRightModifiers(allow)
    override = allow
    if manager.bindingSetStack then manager:AssumeCoreBindingsAreUsable(allow) end
end
function m.OpenRadial()
    if not g.InputUtil.IsGamepadUIEnabled() then return end
    if g.IsInCinematicScene() and g.CanCancelScene() then g.CancelScene()
    elseif g.InCinematic() then g.StopCinematic()
    else g.GamepadRadial:SetShown(not g.GamepadRadial:IsShown()) end
end
function m.ToggleUIFocus()
    if g.InputUtil.IsGamepadUIEnabled() then mode.FrameControlsManager:ToggleUIFocus() end
end
function m.TogglePingSystem(down)
    if not g.InputUtil.IsGamepadUIEnabled() then return end
    local ping = g.PingListenerFrame
    if not ping.pendingPingInfo then ping:TogglePingListener(down)
    elseif down then ping:TogglePingListener(false) end
end

-- Blizzard_GamepadSharedUtility/InputBindingStack/BindingSetFactory.lua
local groups, nextID, group = {}, 0, {}
local function keys(key) return type(key) == "table" and key or { key } end
function group:Init(name)
    self.name, self.buttons, self.actions, self.functions, self.axes = name, {}, {}, {}, {}
    self.treatBindsAsCore, self.nextButtonId, self.nextFunctionId = false, 1, 1
end
function group:RemoveKeys(key)
    local remove = keys(key)
    for _, list in ipairs({ self.buttons, self.functions }) do
        for _, entry in ipairs(list) do
            for _, k in ipairs(remove) do
                for i = #entry.keys, 1, -1 do if entry.keys[i] == k then table.remove(entry.keys, i) end end
            end
        end
    end
end
function group:AddButtonBinding(key, button, mouse)
    self:RemoveKeys(key)
    self.buttons[self.nextButtonId] = { keys = keys(key), button = button, mouseButton = mouse or "LeftButton" }
    self.nextButtonId = self.nextButtonId + 1
end
function group:AddFunctionBinding(key, fn, types, overbound)
    self:RemoveKeys(key)
    self.functions[self.nextFunctionId] = { keys = keys(key), func = fn, mouseButton = "LeftButton",
        registerTypes = types or g.GAMEPAD_BUTTON_ANY_DOWN, overboundCallback = overbound }
    self.nextFunctionId = self.nextFunctionId + 1
end
function group:AddAxisBinding(key, fn) self.axes[key] = fn end
function group:BlockKeysWithoutModifiers(key) self:AddButtonBinding(key, "") end
function group:BlockKeysWithModifiers(key)
    for _, k in ipairs(keys(key)) do
        self:BlockKeysWithoutModifiers({ g.GAMEPAD_MOD_LEFT .. "-" .. k, g.GAMEPAD_MOD_RIGHT .. "-" .. k,
            g.GAMEPAD_MOD_LEFT_AND_RIGHT .. "-" .. k })
    end
end
function group:BlockKeys(key) self:BlockKeysWithoutModifiers(key); self:BlockKeysWithModifiers(key) end
function group:BlockDpad() self:BlockKeys({ g.GAMEPAD_DPAD_RIGHT, g.GAMEPAD_DPAD_TOP, g.GAMEPAD_DPAD_LEFT, g.GAMEPAD_DPAD_BOTTOM }) end
function group:BlockDpadAndFaceButtons()
    self:BlockKeys({ g.GAMEPAD_DPAD_RIGHT, g.GAMEPAD_DPAD_TOP, g.GAMEPAD_DPAD_LEFT, g.GAMEPAD_DPAD_BOTTOM,
        g.GAMEPAD_FACE_RIGHT, g.GAMEPAD_FACE_TOP, g.GAMEPAD_FACE_LEFT, g.GAMEPAD_FACE_BOTTOM })
end
function group:BlockEverything()
    self:BlockDpadAndFaceButtons()
    self:BlockKeysWithoutModifiers({ g.GAMEPAD_STICK_LEFT, g.GAMEPAD_SHOULDER_LEFT, g.GAMEPAD_SHOULDER_RIGHT })
end
function group:TreatAsCore() self.treatBindsAsCore = true end
function m.GetBindingKeyIconsFromNames(names)
    if not names then return end
    local icons = {}
    for i, key in ipairs(names) do icons[i] = g.InputIconTextureSetUtility.GetNormalActiveInputIconButtonTexture(key) end
    return icons
end
function m.CreateBindingGroup(name)
    local new = g.CreateAndInitFromMixin(group, name and name .. "_" .. nextID or nextID)
    nextID = nextID + 1
    return new
end
function m.CacheBindingGroup(binding)
    groups[binding.name] = st.gamepadBindingSet and st.gamepadBindingSet(binding)
        or {name=binding.name,treatBindsAsCore=binding.treatBindsAsCore}
end
function m.UncacheBindingGroup(binding) groups[binding.name] = nil end
function m.IsBindingGroupActive(binding)
    local set=groups[binding.name]
    if st.gamepadBindingSet then return set~=nil and manager:Contains(set) end
    for _,v in ipairs(stack) do if v==set then return true end end
    return false
end
function m.DeactivateBindingGroup(binding)
    local set=groups[binding.name]
    if not set then return end
    if st.gamepadBindingSet then manager:RemoveSet(set);return end
    for i,v in ipairs(stack) do if v==set then table.remove(stack,i);return end end
end
function m.ActivateBindingGroup(binding, top)
    if not groups[binding.name] then mode.CacheBindingGroup(binding) end
    local set=groups[binding.name]
    if st.gamepadBindingSet then manager:AddBindingSet(set,top);return end
    mode.DeactivateBindingGroup(binding)
    local last=stack[#stack]
    set.stayOnTop=top
    table.insert(stack,last and last.stayOnTop and not top and #stack or #stack+1,set)
end

-- Blizzard_GamepadSharedUtility/FrameReformUtility.lua
local function options(opts)
    assert(opts == nil or type(opts) == "table", "Param opts is invalid type")
    return opts or {}
end
function m.AddGamepadIconToButton(button, key, opts)
    assert(type(button) == "table", "Param button is invalid type")
    assert(type(key) == "string", "Param gamepadButtonName is invalid type")
    opts = options(opts)
    local icon = g.CreateFrame("Frame", nil, button, "InputIconTextureFrameTemplate")
    icon:SetInputKey(key)
    icon:SetIsHoldAction(opts.isHoldAction)
    local size = math.floor(button:GetHeight() * (opts.buttonHeightScale or .8))
    icon:SetSize(size, size)
    icon.gamepadShown = true
    mode.UpdateGamepadIconAnchor(icon, opts)
    for _, script in ipairs({ "OnEnable", "OnDisable" }) do
        local prior = button:GetScript(script)
        button:SetScript(script, function(self)
            if prior then prior(self) end
            mode.UpdateGamepadIconAnchor(icon, opts)
        end)
    end
    return icon
end
function m.UpdateGamepadIconAnchor(icon, opts)
    opts = options(opts)
    local button = icon:GetParent()
    local show = button:IsEnabled() and icon.gamepadShown
    icon:SetShown(show)
    local font = button:GetFontString()
    if font then
        local _, anchor = icon:GetPoint()
        local x = show and (opts.showFontOffset or (icon:GetWidth() + 3) / 2) or opts.hideFontOffset or 0
        font:ClearAllPoints()
        font:SetPoint("CENTER", button, "CENTER", x, 0)
        if anchor ~= font then icon:SetPoint("RIGHT", font, "LEFT", -3, 0) end
    else icon:SetPoint("CENTER", button, "CENTER", -3, 0) end
end
function m.SetGamepadIconShown(icon, show, opts)
    options(opts)
    icon.gamepadShown = show
    mode.UpdateGamepadIconAnchor(icon, opts)
end
function m.CreateHoldButtonWithTextFromTemplate(name, parent, finish, text, timer, names)
    assert(type(name) == "string", "Param name is wrong type")
    assert(type(parent) == "table", "Param parent is wrong type")
    assert(type(text) == "string", "Param text is wrong type")
    assert(not names or type(names) == "string" or type(names) == "table", "Param iconNames is wrong type")
    assert(not finish or type(finish) == "function", "Param onFinishFunction is wrong type")
    assert(timer == nil or type(timer) == "number", "Param timer is wrong type")
    local button = g.CreateFrame("Button", name, parent, "GamepadPressAndHoldButtonTemplate")
    button.textValue, button.iconNames = text, {}
    if names then for i, key in ipairs(keys(names)) do button.iconNames[i] = key end end
    if timer ~= nil then button.holdTime = timer end
    if finish then g.hooksecurefunc(button, "TimerFinished", finish) end
    button:OnLoad()
    return button
end
install("GamepadMode", m)
g.EventRegistry:RegisterFrameEventAndCallback("CVAR_UPDATE", function(_, name)
    if name == "GamepadSwapTargetModifiers" or name == "GamepadSwapFriendlyTargetActions"
        or name == "GamepadSwapHostileTargetActions" then mode.ResetModifiers() end
end, mode)
