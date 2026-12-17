-- Forever SharedXMLGame/Tooltip/TooltipDataHandler.lua and Mainline/GameTooltip.lua.
local st,installed,era=...
if era or not st.frames.tooltipCallbacks or not rawget(_G,"TooltipDataHandlerMixin") then return end
local function bind(name,key,fn,live)
    local path=name and name.."."..key or key
    local owner=name and _G[name] or _G
    if st.generated[path] and st.generated[path]==owner[key] or live and st.installedFrom[path]=="blizzard-ui" then
        owner[key]=fn
        st.generated[path],st.installedFrom[path]=nil,"fake_tooltipdata.lua"
        installed[#installed+1]=path
    end
end
bind(nil,"CreateBaseTooltipInfo",function(getter,...)
    return {getterName=getter,getterArgs=SafePack(...)}
end)
bind(nil,"AddTooltipDataAccessor",function(handler,key,getter)
    handler[key]=function(self,...)
        return self:ProcessInfo({getterName=getter,getterArgs={...}})
    end
end)
local handler,game={},{}
function handler:GetProcessingTooltipInfo() return self.processingInfo end
function handler:GetTooltipData() return self:GetPrimaryTooltipData() end
function handler:SetInfoBackdropStyle(style)
    local info=self:GetPrimaryTooltipInfo()
    if info then info.backdropStyle=style end
end
function handler:HasDataInstanceID(id)
    for _,info in ipairs(self.infoList or {}) do
        if info.tooltipData and info.tooltipData.dataInstanceID==id then return true end
    end
    return false
end
function handler:AddLineDataText(line)
    local color,wrap=line.leftColor or NORMAL_FONT_COLOR,line.wrapText or false
    if line.rightText then
        GameTooltip_AddColoredDoubleLine(self,line.leftText,line.rightText,color,line.rightColor or NORMAL_FONT_COLOR,wrap,line.leftOffset)
    elseif line.leftText then GameTooltip_AddColoredLine(self,line.leftText,color,wrap,line.leftOffset) end
end
function handler:ProcessLineData(line,exclude,pre,post)
    if exclude and tContains(exclude,line.type) or pre and pre(self,line) then return end
    local dispatch=st.frames.tooltipCallbacks(self)
    if dispatch(st.frames.linePreCalls,line.type,line,true) then return end
    self:AddLineDataText(line)
    line.lineIndex=self:NumLines()
    if post then post(self,line) end
    dispatch(st.frames.linePostCalls,line.type,line)
end
function handler:ProcessLines()
    local info=self.processingInfo
    for _,line in ipairs(info.tooltipData.lines) do
        self:ProcessLineData(line,info.excludeLines,info.linePreCall,info.linePostCall)
    end
end
function handler:ProcessInfo(info)
    return securecallfunction(self.InternalProcessInfo,self,info)
end
function handler:InternalProcessInfo(info)
    if not info then return false end
    if not info.tooltipData then
        local getter=info.getterFunction or C_TooltipInfo[info.getterName]
        if not getter then return false end
        if info.getterArgs then info.tooltipData=getter(SafeUnpack(info.getterArgs))
        else info.tooltipData=getter() end
    end
    local data=info.tooltipData
    if not data then
        if not info.append then self:Hide() end
        return false
    end
    if not info.append then self.infoList={} self:ClearLines() end
    self.infoList=self.infoList or {}
    self.infoList[#self.infoList+1]=info
    self.processingInfo=info
    local dispatch=st.frames.tooltipCallbacks(self)
    if dispatch(st.frames.preCalls,data.type,data,true) then return false end
    if info.append and info.appendSpacer then GameTooltip_AddBlankLineToTooltip(self) end
    self:ProcessLines()
    local callback=self.processingInfo.tooltipPostCall
    if callback then callback(self) end
    dispatch(st.frames.postCalls,data.type,data)
    self:Show()
    if not info.append and info.backdropStyle then SharedTooltip_SetBackdropStyle(self,info.backdropStyle) end
    return true
end
function handler:RebuildFromTooltipInfo()
    local primary=self:GetPrimaryTooltipInfo()
    if not primary then return end
    local saved=self.infoList
    self.infoList={}
    if primary.rebuildPreCall and primary.rebuildPreCall(self) then return end
    for i,info in ipairs(saved) do
        if info.getterFunction or info.getterName then info.tooltipData=nil end
        if i==1 then info.append=false end
        self:ProcessInfo(info)
    end
    if primary.rebuildPostCall then primary.rebuildPostCall(self) end
end
local function append(self,spacer,...)
    local info=CreateBaseTooltipInfo(...)
    info.append,info.appendSpacer=true,spacer
    self:ProcessInfo(info)
end
function handler:AppendInfo(...) append(self,nil,...) end
function handler:AppendInfoWithSpacer(...) append(self,true,...) end

-- All 81 public delegates in this build have SetFoo -> C_TooltipInfo.GetFoo.
-- Keep the runner's existing widget setters and their measured return shapes.
local function accessor(getter)
    return function(self,...)
        if not C_RestrictedActions.CheckAllowProtectedFunctions(self) then return false end
        local info=CreateBaseTooltipInfo(getter,...)
        local args=info.getterArgs
        for i=1,args.n do if type(args[i])=="function" then args[i]=nil end end
        return self:ProcessInfo(info)
    end
end
for key in pairs(TooltipDataHandlerMixin) do
    if key:match("^Set") and key~="SetInfoBackdropStyle" then
        local getter="Get"..key:sub(4)
        if type(C_TooltipInfo[getter])=="function" then handler[key]=accessor(getter) end
    end
end
-- Configured closures capture a private processor and getter table. Route
-- callbacks through the same registry used by the runner's widget controls.
local live={InternalProcessInfo=true,ProcessLineData=true}
for key,fn in pairs(handler) do
    local shared=live[key] or key:match("^Set") and key~="SetInfoBackdropStyle"
    bind("TooltipDataHandlerMixin",key,fn,shared)
    bind("GameTooltipDataMixin",key,fn,shared)
end
function game:OnLoad()
    GameTooltip_OnLoad(self)
    self.shoppingTooltips={ShoppingTooltip1,ShoppingTooltip2}
    GameTooltip_HideBattlePetTooltip()
end
function game:RefreshData()
    self.shouldRefreshData=false
    self:RebuildFromTooltipInfo()
end
function game:RefreshDataNextUpdate()
    self.updateTooltipTimer,self.shouldRefreshData=0,true
end
function game:OnEvent(event,id)
    if event=="TOOLTIP_DATA_UPDATE" and (not id or self:HasDataInstanceID(id)) then self:RefreshDataNextUpdate() end
end
function game:GetItem() return TooltipUtil.GetDisplayedItem(self) end
function game:GetSpell() return TooltipUtil.GetDisplayedSpell(self) end
function game:GetUnit() return TooltipUtil.GetDisplayedUnit(self) end
for key,fn in pairs(game) do bind("GameTooltipDataMixin",key,fn) end
bind(nil,"GameTooltip_IsUpdateNeeded",function(tip,elapsed)
    tip.updateTooltipTimer=tip.updateTooltipTimer-elapsed
    if tip.updateTooltipTimer>0 then return false end
    tip.updateTooltipTimer=TOOLTIP_UPDATE_TIME
    return true
end)
bind(nil,"GameTooltip_OnUpdate",function(tip,elapsed)
    if not GameTooltip_IsUpdateNeeded(tip,elapsed) then return end
    local owner=tip:GetOwner()
    if owner and owner.UpdateTooltip then owner:UpdateTooltip()
    elseif tip.UpdateTooltip then tip:UpdateTooltip()
    elseif tip.shouldRefreshData then tip:RefreshData() end
end)
-- SetOwner resets the harness tooltip, so snapshot the old cursor data first.
local function worldCursor(tip,anchor,parent)
    local old=tip:GetPrimaryTooltipInfo()
    local data=C_TooltipInfo.GetWorldCursor()
    local kind=Enum.WorldCursorAnchorType
    parent=parent or UIParent
    if anchor==kind.Default then GameTooltip_SetDefaultAnchor(tip,parent)
    elseif anchor==kind.Cursor then
        tip:SetOwner(UIParent,data and data.worldLootObjectInventoryType and "ANCHOR_CURSOR_RIGHT" or "ANCHOR_CURSOR")
    elseif anchor==kind.Nameplate then
        tip:SetOwner(parent,"ANCHOR_NONE")
        tip:SetObjectTooltipPosition()
    end
    if data then
        tip:ProcessInfo({getterName="GetWorldCursor",tooltipData=data,fadeOut=anchor==kind.Default})
    elseif old and old.getterName=="GetWorldCursor" then
        if old.fadeOut then tip:ClearHandlerInfo() tip:FadeOut() else tip:Hide() end
    end
end
bind("GameTooltipDataMixin","SetWorldCursor",worldCursor,true)

-- The global tooltip exists before the late source pass. Refresh its copied
-- mixin methods without replacing the measured setters on the widget.
local tip=GameTooltip
if tip and rawget(tip,"lines") then
    for key,fn in pairs(GameTooltipDataMixin) do
        if type(fn)=="function" and st.installedFrom["GameTooltipDataMixin."..key] and not st.frames.tooltipWidgetMethod(key) then
            tip[key]=fn
        end
    end
    tip.updateTooltipTimer=TOOLTIP_UPDATE_TIME or .2
    if tip.supportsDataRefresh then tip:RegisterEvent("TOOLTIP_DATA_UPDATE") end
    tip:SetScript("OnEvent",tip.OnEvent)
    tip:SetScript("OnUpdate",GameTooltip_OnUpdate)
end
