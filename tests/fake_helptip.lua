-- Blizzard_SharedXML/HelpTip.lua + HelpTip.xml. The manager and its pool
-- live in fake_blizzard.lua. Both clients use the same positioning tables.
local st,installed,era=...
local g=_G
local h=g.HelpTip
if not (h and g.HelpTipTemplateMixin) then return end
local function mix(name,methods,live)
    local target=g[name]
    for key,fn in pairs(methods) do
        local path=name.."."..key
        if st.generated[path] and target[key]==st.generated[path] or live and live[key] and st.installedFrom[path]=="blizzard-ui" then
            target[key]=fn
            installed[#installed+1]=path
            st.generated[path],st.installedFrom[path]=nil,"fake_helptip.lua"
        end
    end
end

-- Blizzard_SharedXMLBase/FrameWatcher.lua. Child visibility changes do not
-- trigger child scripts in the harness. Forward the target's transitions to
-- its single pooled observer, dropping callbacks after StopWatchingFrame.
local watcher={}
local hooked=setmetatable({},{__mode="k"})
function watcher:Init()
    self.pool=g.CreateFramePool("Frame")
    if not self.pool.private then g.ProxyUtil.SetPrivateReference(self.pool,self.pool.active) end
    self.watchedFrames={}
end
function watcher:WatchFrame(target,onShow,onHide)
    if self.watchedFrames[target] then return end
    local child=self.pool:Acquire()
    child:Show()
    child:SetParent(target)
    child:SetScript("OnShow",function() if onShow then onShow() end end)
    child:SetScript("OnHide",function() if onHide then onHide() end end)
    self.watchedFrames[target]={watcher=child}
    if not hooked[target] then
        hooked[target]=true
        for _,event in ipairs({"OnShow","OnHide"}) do
            target:HookScript(event,function(frame)
                local row=self.watchedFrames[frame]
                if row then row.watcher:GetScript(event)(row.watcher) end
            end)
        end
    end
end
function watcher:StopWatchingFrame(target)
    local row=self.watchedFrames[target]
    if not row then return end
    self.watchedFrames[target]=nil
    local child=row.watcher
    child:SetParent(nil)
    child:SetScript("OnShow",nil)
    child:SetScript("OnHide",nil)
    self.pool:Release(child)
end
mix("FrameWatcher",watcher,{WatchFrame=true})
if not g.FrameWatcher.watchedFrames or not (g.FrameWatcher.pool and g.FrameWatcher.pool.Acquire) then g.FrameWatcher:Init() end

if not h.PointInfo[1] then
    local anchors={"TOPLEFT","TOP","TOPRIGHT","BOTTOMLEFT","BOTTOM","BOTTOMRIGHT",
        "TOPRIGHT","RIGHT","BOTTOMRIGHT","TOPLEFT","LEFT","BOTTOMLEFT"}
    local rotations={1,1,1,3,3,3,2,2,2,4,4,4}
    for i,anchor in ipairs(anchors) do
        h.PointInfo[i]={relativeAnchor=anchor,arrowRotation=rotations[i],oppositePoint=i+(i%6>=1 and i%6<=3 and 3 or -3)}
    end
    h.ArrowOffsets={{35,5},{0,5},{-35,5}}
    h.DistanceOffsets={{-35,-20},{0,-20},{35,-20}}
    h.Rotations={
        {modOffsetX=1,modOffsetY=-1,swapOffsets=false,degrees=0,anchors={"BOTTOMLEFT","BOTTOM","BOTTOMRIGHT"}},
        {modOffsetX=-1,modOffsetY=-1,swapOffsets=true,degrees=90,anchors={"TOPLEFT","LEFT","BOTTOMLEFT"}},
        {modOffsetX=1,modOffsetY=1,swapOffsets=false,degrees=180,anchors={"TOPLEFT","TOP","TOPRIGHT"}},
        {modOffsetX=1,modOffsetY=-1,swapOffsets=true,degrees=270,anchors={"TOPRIGHT","RIGHT","BOTTOMRIGHT"}},
    }
    h.Buttons={{textWidthAdj=0,heightAdj=0},{textWidthAdj=-6,heightAdj=0,parentKey="CloseButton"}}
    -- Era lacks some localized button labels but still defines their styles.
    for i,key in ipairs({"OKAY","HELP_TIP_BUTTON_GOT_IT","NEXT","HELP_TIP_EXIT"}) do
        h.Buttons[i+2]={textWidthAdj=0,heightAdj=30,parentKey="OkayButton",text=g[key]}
    end
end
local close,tip={},{}
function close:GetAtlas() return self:IsDown() and "common-icon-yellowx-down" or "common-icon-yellowx" end
function close:OnButtonStateChanged() self.Texture:SetAtlas(self:GetAtlas(),true) end
mix("HelpTipCloseButtonMixin",close)
local function offsets(pair,r)
    local x,y=pair[1],pair[2]
    if r.swapOffsets then x,y=y,x end
    return x*r.modOffsetX,y*r.modOffsetY
end
function tip:OnLoad()
    self.Arrow.Arrow:ClearAllPoints()
    self.Arrow.Arrow:SetPoint("CENTER")
    self.Arrow.Glow:ClearAllPoints()
    self.acknowledged=false
    local function acknowledge()
        g.PlaySound(g.SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
        self:Acknowledge()
    end
    self.OkayButton:SetScript("OnClick",acknowledge)
    self.CloseButton:SetScript("OnClick",acknowledge)
end
function tip:OnShow()
    if era or self.info then
        self:RegisterEvent("UI_SCALE_CHANGED")
        self:RegisterEvent("DISPLAY_SIZE_CHANGED")
        if not era then self:Layout() end
    end
end
function tip:OnEvent() self:Layout() end
function tip:GetHideReason() return self.hideReason or h.HideReason.Closed end
function tip:SetHideReason(reason) if era or not self.hideReason then self.hideReason=reason end end
if not era then function tip:ClearHideReason() self.hideReason=nil end end
function tip:Acknowledge() self:HandleAcknowledge(); self:Close() end
function tip:HandleAcknowledge()
    local info=self.info
    if info.cvar then g.SetCVar(info.cvar,info.cvarValue) end
    if info.cvarBitfield then g.SetCVarBitfield(info.cvarBitfield,info.bitfieldFlag,true) end
    self.acknowledged=true
    self:SetHideReason(h.HideReason.Acknowledged)
end
local function detach(frame,parent)
    frame:Hide()
    frame:ClearAllPoints()
    frame:SetParent(parent)
end
local function callbacks(info,ack,reason)
    if info.onHideCallback then info.onHideCallback(ack,info.callbackArg,reason) end
    if ack and info.onAcknowledgeCallback then info.onAcknowledgeCallback(info.callbackArg) end
end
function tip:OnHide()
    self:UnregisterEvent("UI_SCALE_CHANGED")
    self:UnregisterEvent("DISPLAY_SIZE_CHANGED")
    if not era then self:Close(); return end
    local info=self.info
    if self.relativeRegion then g.FrameWatcher:StopWatchingFrame(self.relativeRegion) end
    if info and not self.acknowledged and info.acknowledgeOnHide then self:HandleAcknowledge() end
    local reason,ack=self:GetHideReason(),self.acknowledged
    self:SetHideReason(nil)
    h:Release(self)
    if info then
        if info.appendFrame then detach(info.appendFrame,g.UIParent) end
        callbacks(info,ack,reason)
    end
end
function tip:Close()
    if era then self.closed=true; self:Hide(); return end
    local info=self.info
    if info then
        if not self.acknowledged and info.acknowledgeOnHide then self:HandleAcknowledge() end
        self.info=nil
        callbacks(info,self.acknowledged,self:GetHideReason())
    end
    if self:IsShown() then self:Hide() else h:Release(self) end
end
function tip:Reset()
    self.info,self.acknowledged=nil,false
    self.CloseButton:Hide()
    self.OkayButton:Hide()
    if era then self.closed=false
    else
        if self.relativeRegion then g.FrameWatcher:StopWatchingFrame(self.relativeRegion) end
        if self.appendedFrame then detach(self.appendedFrame,nil); self.appendedFrame=nil end
        self:ClearHideReason()
    end
    self.relativeRegion=nil
    self.appliedTargetPoint,self.flippedTargetPoint,self.appliedAlignment=nil,nil,nil
    self:SetScript("OnUpdate",nil)
end
function tip:Matches(parent,text)
    if not self.info or era and self.closed then return false end
    return (not text or text==self.info.text) and self:GetParent()==parent
end
function tip:MatchesSystem(system,text)
    if not self.info or era and self.closed then return false end
    return (not text or text==self.info.text) and self.info.system==system
end
function tip:CheckWatchRelativeRegion()
    if self.info.autoHideWhenTargetHides and self.relativeRegion then
        g.FrameWatcher:WatchFrame(self.relativeRegion,nil,function()
            self:SetHideReason(h.HideReason.TargetHidden)
            self:Close()
        end)
    end
end
function tip:Init(parent,info,region)
    self:SetParent(parent)
    if info.useParentStrata then self:SetFrameLevel(9000) else self:SetFrameStrata("DIALOG") end
    self.info,self.lastInfoText,self.relativeRegion=info,info.text,region
    self.ignoreInLayout=info.ignoreInParentLayout~=false
    if info.autoEdgeFlipping then self.flippedTargetPoint=h.PointInfo[self:GetTargetPoint()].oppositePoint end
    if info.autoEdgeFlipping or info.autoHorizontalSlide then self:SetScript("OnUpdate",function() self:OnUpdate() end) end
    self:AnchorAndRotate()
    if era then self:Layout() end
    self:CheckWatchRelativeRegion()
end
function tip:GetTargetPoint() return self.info.targetPoint or h.Point.BottomEdgeCenter end
function tip:GetAlignment() return self.info.alignment or h.Alignment.Center end
function tip:GetButtonInfo() return h.Buttons[self.info.buttonStyle or h.ButtonStyle.None] end
function tip:OnUpdate()
    local x,y=self.relativeRegion:GetCenter()
    if not x or not y then return end
    local point,align=self.info.targetPoint,self.info.alignment
    if self.info.autoHorizontalSlide then
        local left,right=g.UIParent:GetLeft(),g.UIParent:GetRight()
        local a=h.Alignment
        if x+self.width+h.ArrowOffsets[a.Right][1]>=right then
            align=x+h.halfWidth<right and a.Center or a.Right
        elseif x-self.width+h.ArrowOffsets[a.Left][1]<=left then
            align=x-h.halfWidth>left and a.Center or a.Left
        end
    end
    if self.info.autoEdgeFlipping then
        local ux,uy=g.UIParent:GetCenter()
        local vertical=h:IsPointVertical(point)
        local useMin=vertical and y<=uy or not vertical and x<=ux
        point=(useMin and math.min or math.max)(self.flippedTargetPoint,point)
    end
    self:AnchorAndRotate(point,align)
end
function tip:AnchorAndRotate(point,align)
    local base=self:GetTargetPoint()
    point,align=point or base,align or self:GetAlignment()
    if point==self.appliedTargetPoint and align==self.appliedAlignment then return end
    local p=h.PointInfo[point]
    local r=h.Rotations[p.arrowRotation]
    local x,y=offsets(h.DistanceOffsets[align],r)
    local dx,dy=self.info.offsetX or 0,self.info.offsetY or 0
    if point~=base then
        if h:IsPointVertical(point) then dy=-dy else dx=-dx end
    end
    self:ClearAllPoints()
    self:SetPoint(r.anchors[align],self.relativeRegion,p.relativeAnchor,x+dx,y+dy)
    self.Arrow:SetShown(not self.info.hideArrow)
    if not self.info.hideArrow then
        self:RotateArrow(p.arrowRotation)
        self:AnchorArrow(r,align)
    end
    self.appliedAlignment,self.appliedTargetPoint=align,point
end
function tip:AnchorArrow(r,align)
    local x,y=offsets(h.ArrowOffsets[align],r)
    self.Arrow:ClearAllPoints()
    self.Arrow:SetPoint("CENTER",self,r.anchors[align],x,y)
end
function tip:RotateArrow(rotation)
    if self.Arrow.rotation==rotation then return end
    local r=h.Rotations[rotation]
    g.SetClampedTextureRotation(self.Arrow.Arrow,r.degrees)
    g.SetClampedTextureRotation(self.Arrow.Glow,r.degrees)
    local x,y=offsets(h.ArrowGlowOffsets,r)
    self.Arrow.Glow:SetPoint("CENTER",self.Arrow.Arrow,"CENTER",x,y)
    self.Arrow.rotation=rotation
end
function tip:ApplyText()
    local info=self.info
    self.Text:SetText(info.text)
    self.Text:SetTextColor((info.textColor or g.HIGHLIGHT_FONT_COLOR):GetRGB())
    self.Text:SetJustifyH(info.textJustifyH or (self.Text:GetNumLines()==1 and "CENTER" or "LEFT"))
end
function tip:Layout()
    local info,b=self.info,self:GetButtonInfo()
    if b.parentKey then
        local button=self[b.parentKey]
        button:Show()
        if b.text then button:SetText(b.text) end
        button.HandlesGlobalMouseEvent=info.handlesGlobalMouseEventCallback
    end
    self:ApplyText()
    self.Text:SetWidth(h.defaultTextWidth+b.textWidthAdj)
    local append=info.appendFrame
    self.Text:ClearAllPoints()
    self.Text:SetPoint(append and "TOPLEFT" or "LEFT",15,1+b.heightAdj/2-(append and 16 or 0))
    local height=h.verticalPadding+b.heightAdj+self.Text:GetHeight()
    if append then
        local dy=info.appendFrameYOffset or 0
        append:ClearAllPoints()
        append:SetParent(self)
        append:SetPoint("TOP",self.Text,"BOTTOM",0,dy)
        append:SetPoint("LEFT",self.Text,"LEFT")
        append:SetPoint("RIGHT",self.Text,"RIGHT")
        append:Show()
        height=height+append:GetHeight()-dy
    end
    if not era then self.appendedFrame=append end
    local angle=h.PointInfo[self:GetTargetPoint()].arrowRotation
    if angle==h.ArrowRotation.Left or angle==h.ArrowRotation.Right then height=math.max(height,h.minimumHeight) end
    self:SetHeight(height)
end
-- The configured closures release frames into their private pool. Use the
-- live pool and watcher registry for close and reset.
mix("HelpTipTemplateMixin",tip,{CheckWatchRelativeRegion=true,OnHide=era,Close=not era,Reset=not era})
