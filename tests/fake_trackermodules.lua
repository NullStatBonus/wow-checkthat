-- Forever Blizzard_ObjectiveTrackerModule, Blizzard_ObjectiveTrackerShared and
-- Blizzard_ObjectiveTrackerBlock. XML creates the children. The manager owns pools.
local st,installed,era=...
if era or not rawget(_G,"ObjectiveTrackerModuleMixin") then return end
local function extension() end
local function bind(name,methods)
    local target=rawget(_G,name)
    if not target then return end
    for k,fn in pairs(methods) do
        local path=name.."."..k
        if fn==extension then
            st.clientHooks=st.clientHooks or {}
            st.clientHooks[path]=true
        end
        if st.generated[path] and target[k]==st.generated[path] then
            target[k]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_trackermodules.lua"
            installed[#installed+1]=path
        end
    end
end
local slide={OnEndSlide=extension,AdjustSlideAnchor=extension}
function slide:IsSliding() return not not self.slideInfo end
function slide:Slide(info)
    if self.slideInfo then return end
    self.slideInfo=info
    info.elapsed=-(info.startDelay or 0)
    if info.travel>0 then self:UpdateSlideProgress(0) end
    local clip=self.isModule and self.ContentsFrame or self
    clip:SetClipsChildren(true)
    self:SetScript("OnUpdate",self.OnSlideUpdate)
end
function slide:OnSlideUpdate(elapsed)
    local info=self.slideInfo
    info.elapsed=info.elapsed+elapsed
    if info.elapsed<=0 then return end
    if info.elapsed<info.duration then self:UpdateSlideProgress(info.elapsed/info.duration)
    elseif info.elapsed>=info.duration+(info.endDelay or 0) then self:EndSlide(true) end
end
function slide:UpdateSlideProgress(progress)
    local info=self.slideInfo
    local delta=info.travel*((info.travel>0 and 1 or 0)-progress)
    if not self.isModule then self:SetHeight(self.height-delta) end
    self:AdjustSlideAnchor(delta)
    if info.adjustModule then
        local owner=self.isModule and self or self.parentModule
        owner:SetHeightModifier(self,-delta)
    end
end
function slide:EndSlide(done)
    local info=self.slideInfo
    if not info then return end
    self:AdjustSlideAnchor(0)
    local clip=self.isModule and self.ContentsFrame or self
    if not self.isModule then self:SetHeight(self.height) end
    clip:SetClipsChildren(false)
    self:SetScript("OnUpdate",nil)
    if info.adjustModule then
        local owner=self.isModule and self or self.parentModule
        owner:ClearHeightModifier(self)
    end
    self.slideInfo=nil
    self:OnEndSlide(info.travel<0,done)
end
bind("ObjectiveTrackerSlidingMixin",slide)

local states=ObjectiveTrackerModuleState
local module={InitModule=extension,OnEvent=extension,OnFreeBlock=extension,LayoutContents=extension,
    OnBlockHeaderClick=extension,OnBlockHeaderEnter=extension,OnBlockHeaderLeave=extension}
function module:OnLoad()
    self.usedBlocks={}
    if self.headerText then self:SetHeader(self.headerText) end
end
function module:OnHide() self:EndSlide() end
function module:SetContainer(parent)
    self.parentContainer=parent
    self:SetParent(parent)
    self:ClearAllPoints()
    self:SetPoint("TOPLEFT")
    if self.init then return end
    self.init=true
    for _,event in ipairs(self.events or {}) do self:RegisterEvent(event) end
    self:InitModule()
end
function module:MarkDirty()
    if self.parentContainer then
        self.isDirty=true
        self.parentContainer:MarkDirty()
    end
end
function module:IsDirty() return self.isDirty end
function module:HasContents() return self.hasContents end
function module:HasSkippedBlocks() return self.hasSkippedBlocks end
function module:IsDisplayable() return self.state>=states.ShownPartially end
function module:IsFullyDisplayable() return self.state==states.ShownFully end
function module:IsComplete() return self.state==states.NoObjectives or self:IsFullyDisplayable() end
function module:IsTruncated() return self.state==states.NotShown or self.state==states.ShownPartially end
function module:GetContentsHeight() return self:IsDisplayable() and self.contentsHeight or 0 end
function module:SetHeader(text) self.Header.Text:SetText(text) end
function module:CanUpdate() return true end
function module:Update(height,onlyDirty)
    if not self:CanUpdate() and not self.parentContainer:IsCollapsed() then
        return self:GetContentsHeight(),self:IsTruncated()
    end
    if onlyDirty and not self:IsDirty() and self:IsComplete() and self.contentsHeight<=height and not self:IsCollapsed() then
        return self:GetContentsHeight(),false
    end
    self:BeginLayout()
    if height>0 then
        self.availableHeight=height
        self:LayoutContents()
        self:CheckCachedBlocks()
        if self.hasContents then
            self.state=self.hasSkippedBlocks and not self:IsCollapsed() and states.ShownPartially or states.ShownFully
        else
            self.state=self.hasTriedBlocks and states.NotShown or states.NoObjectives
        end
    end
    self:EndLayout()
    return self:GetContentsHeight(),self:IsTruncated()
end
function module:BeginLayout()
    self:UpdateCachedOrderList()
    self.wasDisplayedLastLayout=self:IsDisplayable()
    self.isDirty,self.hasContents,self.hasTriedBlocks,self.hasSkippedBlocks=false,false,false,false
    self.firstBlock,self.lastBlock=nil,nil
    self.contentsHeight=self.headerHeight or 0
    self:MarkBlocksUnused()
    self:MarkTimerBarsUnused()
    self:MarkProgressBarsUnused()
    self:MarkRightEdgeFramesUnused()
    self.state=states.Skipped
end
function module:EndLayout()
    self:FreeUnusedBlocks()
    self:FreeUnusedTimerBars()
    self:FreeUnusedProgressBars()
    self:FreeUnusedRightEdgeFrames()
    if self:IsDisplayable() and not self.parentContainer:IsCollapsed() then
        self:UpdateHeight()
        self:Show()
        if not self.wasDisplayedLastLayout then self.Header:PlayAddAnimation() end
    else self:Hide() end
    self:ClearFanfares()
end
function module:UpdateHeight()
    local height=self.contentsHeight+self.bottomSpacing
    for _,delta in pairs(self.heightModifiers or {}) do height=height+delta end
    self:SetHeight(height)
end
function module:SetHeightModifier(key,height)
    self.heightModifiers=self.heightModifiers or {}
    self.heightModifiers[key]=height
    self:UpdateHeight()
end
function module:ClearHeightModifier(key)
    if self.heightModifiers then self.heightModifiers[key]=nil end
    self:UpdateHeight()
end
function module:AcquireFrame(template)
    local frame,fresh=ObjectiveTrackerManager:AcquireFrame(self,template)
    frame:SetParent(self.ContentsFrame)
    return frame,fresh
end
function module:GetBlock(id,template)
    template=template or self.blockTemplate
    local list=self.usedBlocks[template] or {}
    self.usedBlocks[template]=list
    local block=list[id]
    local active=block~=nil
    if not active then
        local fresh
        block,fresh=self:AcquireFrame(template)
        block.parentModule=self
        if fresh then block:Init() end
        list[id],block.id=block,id
    end
    block:Reset()
    self:AnchorBlock(block)
    return block,active
end
function module:GetExistingBlock(id,template)
    local list=self.usedBlocks[template or self.blockTemplate]
    return list and list[id]
end
function module:EnumerateActiveBlocks(fn)
    for _,list in pairs(self.usedBlocks) do
        for _,block in pairs(list) do fn(block) end
    end
end
local function unused(frame) frame.used=nil end
function module:MarkBlocksUnused() self:EnumerateActiveBlocks(unused) end
function module:FreeUnusedBlocks()
    self:EnumerateActiveBlocks(function(b) if not b.used then self:FreeBlock(b) end end)
end
function module:FreeBlock(block)
    self:RemoveBlockFromCache(block,true)
    block:Free()
    self.usedBlocks[block.template][block.id]=nil
    ObjectiveTrackerManager:ReleaseFrame(block)
    self:OnFreeBlock(block)
end
function module:ForceRemoveBlock(block)
    block.used=nil
    self:FreeBlock(block)
    self:MarkDirty()
end
function module:GetNextBlockAnchoring()
    if self.lastBlock then return self.lastBlock,self.fromBlockOffsetY,"BOTTOM" end
    return self.ContentsFrame,self.fromHeaderOffsetY,"TOP"
end
function module:AnchorBlock(block)
    block:ClearAllPoints()
    local anchor,y,point=self:GetNextBlockAnchoring()
    if block==anchor then assertsafe(false,"Bad anchor") end
    block:SetPoint("TOP",anchor,point,0,y)
    block:SetPoint("LEFT",block.offsetX or self.blockOffsetX,0)
    if not block.fixedWidth then block:SetPoint("RIGHT") end
    return y
end
function module:LayoutBlock(block)
    if not block.cached then self:CheckCachedBlocks(block) end
    block:SetHeight(block.height)
    if not self:AddBlock(block) then return false end
    block.used=true
    block:Show()
    if block.FreeUnusedLines then block:FreeUnusedLines() end
    if block.OnLayout then block:OnLayout() end
    return true
end
function module:CanFitBlock(block)
    local _,y=self:GetNextBlockAnchoring()
    return self.contentsHeight+block.height-y<=self.availableHeight
end
function module:AddBlock(block)
    self.hasTriedBlocks=true
    local added=self:CanFitBlock(block) and self:InternalAddBlock(block) or false
    if not added then self.hasSkippedBlocks=true end
    return added
end
function module:InternalAddBlock(block)
    self.hasContents=true
    if self:IsCollapsed() then return false end
    block.nextBlock=nil
    local y=self:AnchorBlock(block)
    if self.lastBlock then self.lastBlock.nextBlock=block end
    self.firstBlock,self.lastBlock=self.firstBlock or block,block
    self.contentsHeight=self.contentsHeight+block.height-y
    return true
end
function module:GetLastBlock() return self.lastBlock or self.Header end
function module:ToggleCollapsed() self:SetCollapsed(not self:IsCollapsed()) end
function module:SetCollapsed(value)
    self.isCollapsed=value
    self.ContentsFrame:SetShown(not value)
    self.Header:SetCollapsed(value)
    self:EndSlide()
    self:MarkDirty()
end
function module:IsCollapsed() return self.isCollapsed end
function module:GetContextMenuParent() return ObjectiveTrackerManager:GetContainerForModule(self) end
local function getDecoration(self,field,key,template)
    local list=self[field] or {}
    self[field]=list
    local frame=list[key]
    local fresh=not frame
    if fresh then
        frame=self:AcquireFrame(template)
        list[key]=frame
        if field~="usedRightEdgeFrames" and not frame.height then frame.height=frame:GetHeight() end
        frame:Show()
    end
    frame.used=true
    return frame,fresh
end
function module:GetTimerBar(key)
    return (getDecoration(self,"usedTimerBars",key,"ObjectiveTrackerTimerBarTemplate"))
end
function module:GetProgressBar(key,...)
    local bar,fresh=getDecoration(self,"usedProgressBars",key,self.progressBarTemplate)
    if bar.OnGet then bar:OnGet(fresh,...) end
    return bar
end
function module:GetRightEdgeFrame(settings,id)
    return (getDecoration(self,"usedRightEdgeFrames",tostring(settings)..id,settings.template))
end
for _,kind in ipairs({"TimerBars","ProgressBars","RightEdgeFrames"}) do
    local field="used"..kind
    module["Mark"..kind.."Unused"]=function(self)
        for _,frame in pairs(self[field] or {}) do frame.used=nil end
    end
    module["FreeUnused"..kind]=function(self)
        local list=self[field]
        if not list then return end
        for key,frame in pairs(list) do
            if not frame.used then
                list[key]=nil
                if kind=="ProgressBars" and frame.OnFree then frame:OnFree() end
                ObjectiveTrackerManager:ReleaseFrame(frame)
            end
        end
    end
end
function module:AdjustSlideAnchor(y)
    if self.firstBlock then self.firstBlock:SetPoint("TOP",self.ContentsFrame,"TOP",0,self.fromHeaderOffsetY+y) end
end
function module:SetNeedsFanfare(key)
    if key then
        self.fanfares=self.fanfares or {}
        self.fanfares[key]=true
    end
end
function module:NeedsFanfare(key) return self.fanfares and self.fanfares[key] end
function module:ClearFanfares() self.fanfares=nil end
function module:ForceExpand()
    if self:IsCollapsed() then self:ToggleCollapsed() end
    if self.parentContainer then self.parentContainer:ForceExpand() end
    self:MarkDirty()
end
function module:AddBlockToCache(block)
    if not block.cached then block.cached,self.numCachedBlocks=true,self.numCachedBlocks+1 end
end
function module:RemoveBlockFromCache(block,freeing)
    if not block.cached then return end
    block.cached,self.numCachedBlocks=false,self.numCachedBlocks-1
    assert(self.numCachedBlocks>=0)
    if not freeing then self:MarkDirty() end
end
function module:UpdateCachedOrderList()
    if self.numCachedBlocks==0 then self.cachedOrderList=nil; return end
    local list,block={},self.firstBlock
    self.cachedOrderList,self.cacheIndex=list,1
    while block do
        list[#list+1]=block.cached and block or block.id
        block=block.nextBlock
    end
end
function module:CheckCachedBlocks(nextBlock)
    local list=self.cachedOrderList
    if not list then return end
    local id=nextBlock and nextBlock.id
    local stop=#list+1
    if id then
        for i=self.cacheIndex,#list do
            if list[i]==id then stop=i; break end
        end
        if stop>#list then return end
    end
    for i=self.cacheIndex,stop-1 do
        local b=list[i]
        if type(b)=="table" and not b.used and not self:LayoutBlock(b) then
            self.cacheIndex=#list+1
            return
        end
    end
    self.cacheIndex=math.min(stop+1,#list+1)
end
function module:MatchesTag(tag) return self:GetTag()==tag end
function module:AddTag(tag) self.tag=tag end
function module:GetTag() return self.tag end
bind("ObjectiveTrackerModuleMixin",module)
-- The census omits false defaults and cyclic color links.
local flags={"isDirty","hasContents","hasDisplayPriority","mustFit","isCollapsed","hasTriedBlocks",
    "hasSkippedBlocks","wasDisplayedLastLayout"}
for _,name in ipairs({"ObjectiveTrackerModuleMixin","AchievementObjectiveTrackerMixin","AdventureObjectiveTrackerMixin",
    "BonusObjectiveTrackerMixin","CampaignQuestObjectiveTrackerMixin","InitiativeTasksObjectiveTrackerMixin",
    "MonthlyActivitiesObjectiveTrackerMixin","ProfessionsRecipeTrackerMixin","QuestObjectiveTrackerMixin",
    "ScenarioObjectiveTrackerMixin","UIWidgetObjectiveTrackerMixin","WorldQuestObjectiveTrackerMixin"}) do
    local owner=rawget(_G,name)
    if owner and owner.isModule then
        for _,key in ipairs(flags) do if owner[key]==nil then owner[key]=false end end
    end
end
local colors=rawget(_G,"OBJECTIVE_TRACKER_COLOR")
if colors then
    for _,name in ipairs({"Normal","Header","Failed","TimeLeft"}) do
        local normal,highlight=colors[name],colors[name.."Highlight"]
        if normal and highlight then normal.reverse,highlight.reverse=highlight,normal end
    end
end
local header={}
function header:OnLoad()
    self.MinimizeButton:SetScript("OnClick",GenerateClosure(self.OnToggle,self))
    self:SetCollapsed(false)
end
function header:PlayAddAnimation() self.AddAnim:Restart() end
function header:OnToggle()
    PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
    self:GetParent():ToggleCollapsed()
end
function header:SetCollapsed(value)
    local atlas="ui-questtrackerbutton-secondary-"..(value and "expand" or "collapse")
    self.MinimizeButton:GetNormalTexture():SetAtlas(atlas,true)
    self.MinimizeButton:GetPushedTexture():SetAtlas(atlas.."-pressed",true)
end
bind("ObjectiveTrackerModuleHeaderMixin",header)

local block={}
function block:Init() self.usedLines,self.rightEdgeOffset={},0 end
function block:Reset()
    self.used,self.nextBlock=false,nil
    if self.rightEdgeOffset then
        if self.HeaderText then self.HeaderText:SetPoint("RIGHT",0,0) end
        self.rightEdgeOffset,self.rightEdgeFrame=0,nil
    end
    if not self.fixedHeight then self.height=0 end
    self.lastRegion,self.addedRegions=nil,nil
    for _,line in pairs(self.usedLines) do line.used=nil end
end
function block:Free()
    for _,line in pairs(self.usedLines) do self:FreeLine(line) end
    wipe(self.usedLines)
    if self.HeaderText then self.HeaderText:SetText("") end
    if self.slideInfo then self:EndSlide() end
    for region,managed in pairs(self.addedRegions or {}) do
        if managed then region.used=nil else region:Hide() end
    end
end
function block:OnAddedRegion(region,managed)
    self.addedRegions=self.addedRegions or {}
    self.addedRegions[region]=managed
end
function block:GetLine(key,template)
    template=template or self.parentModule.lineTemplate
    local line=self:GetExistingLine(key)
    if line and line.template~=template then self:FreeLine(line); line=nil end
    if not line then
        line=ObjectiveTrackerManager:AcquireFrame(self,template)
        line:SetParent(self)
        line:Show()
    end
    self.usedLines[key]=line
    line.objectiveKey,line.parentBlock,line.used=key,self,true
    return line
end
function block:GetExistingLine(key) return self.usedLines[key] end
function block:FreeLine(line)
    self.usedLines[line.objectiveKey]=nil
    ObjectiveTrackerManager:ReleaseFrame(line)
    line:Hide()
    if line.OnFree then line:OnFree(self) end
end
function block:FreeUnusedLines()
    for _,line in pairs(self.usedLines) do if not line.used then self:FreeLine(line) end end
end
function block:ForEachUsedLine(fn)
    for key,line in pairs(self.usedLines) do if fn(line,key) then return end end
end
local function paint(text,style)
    text:SetTextColor(style.r,style.g,style.b)
    text.colorStyle=style
end
function block:SetStringText(label,text,full,style,highlight)
    label:SetMaxLines(full and 0 or 2)
    label:SetHeight(0)
    label:SetText(text)
    local height=label:GetHeight()
    style=style or OBJECTIVE_TRACKER_COLOR.Normal
    if highlight and style.reverse then style=style.reverse end
    if label.colorStyle~=style then paint(label,style) end
    return height
end
function block:SetHeader(text)
    self.HeaderText:SetPoint("RIGHT",self.rightEdgeOffset,0)
    self.height=self:SetStringText(self.HeaderText,text,nil,OBJECTIVE_TRACKER_COLOR.Header,self.isHighlighted)
end
local function anchor(self,region,spacing)
    local above=self.lastRegion or self.HeaderText
    if above then region:SetPoint("TOPLEFT",above,"BOTTOMLEFT",0,-spacing)
    else region:SetPoint("TOPLEFT",0,-spacing) end
end
function block:AddObjective(key,text,template,full,dash,style,adjust,override)
    local line=self:GetLine(key,template)
    line.progressBar=nil
    dash=dash or OBJECTIVE_DASH_STYLE_SHOW
    if line.Dash and line.dashStyle~=dash then
        if dash==OBJECTIVE_DASH_STYLE_SHOW or dash==OBJECTIVE_DASH_STYLE_HIDE then
            line.Dash:SetShown(dash==OBJECTIVE_DASH_STYLE_SHOW)
            line.Dash:SetText(QUEST_DASH)
        elseif dash==OBJECTIVE_DASH_STYLE_HIDE_AND_COLLAPSE then
            line.Dash:Hide()
            line.Dash:SetText(nil)
        else assertsafe(false,"Invalid dash style: "..tostring(dash)) end
        line.dashStyle=dash
    end
    local spacing=self.parentModule.lineSpacing
    anchor(self,line,spacing)
    line:SetPoint("RIGHT",self.rightEdgeOffset,0)
    local height=self:SetStringText(line.Text,text,full,style,self.isHighlighted)
    height=override or height
    line:SetHeight(height)
    self.height,self.lastRegion=self.height+height+spacing,line
    return line
end
function block:AddCustomRegion(region,x,y)
    x,y=x or 0,y or -self.parentModule.lineSpacing
    local above=self.lastRegion or self.HeaderText
    if above then
        region:SetPoint("TOP",above,"BOTTOM",0,y)
        region:SetPoint("LEFT",x,0)
    else region:SetPoint("TOPLEFT",x,y) end
    self.height,self.lastRegion=self.height+region:GetHeight()-y,region
    region:Show()
    self:OnAddedRegion(region,false)
end
local function addBar(self,bar,spacing)
    anchor(self,bar,spacing)
    bar.parentLine=self.lastRegion
    self.height,self.lastRegion=self.height+bar.height+spacing,bar
    self:OnAddedRegion(bar,true)
    return bar
end
function block:AddTimerBar(duration,start)
    if not self.lastRegion then return nil end
    local bar=self.parentModule:GetTimerBar(self.lastRegion)
    bar.Bar:SetMinMaxValues(0,duration)
    bar.startTime,bar.duration=start,duration
    return addBar(self,bar,self.parentModule.lineSpacing)
end
function block:AddProgressBar(id,spacing)
    if not self.lastRegion then return nil end
    local bar=self.parentModule:GetProgressBar(self.lastRegion,id)
    self.lastRegion.progressBar=bar
    return addBar(self,bar,spacing or self.parentModule.lineSpacing)
end
function block:AdjustSlideAnchor(y) self.HeaderText:SetPoint("TOPLEFT",0,y) end
function block:AdjustRightEdgeOffset(dx)
    assert(not self.lastRegion)
    self.rightEdgeOffset=self.rightEdgeOffset+dx
end
function block:AddRightEdgeFrame(settings,id,...)
    local frame=self.parentModule:GetRightEdgeFrame(settings,id)
    if self.rightEdgeFrame==frame then return end
    frame:ClearAllPoints()
    local spacing=self.parentModule.rightEdgeFrameSpacing
    if self.rightEdgeFrame then frame:SetPoint("RIGHT",self.rightEdgeFrame,"LEFT",-spacing,0)
    else
        frame:SetPoint("TOPRIGHT",self,settings.offsetX,settings.offsetY)
        self:AdjustRightEdgeOffset(settings.offsetX)
    end
    frame:SetUp(id,...)
    self.rightEdgeFrame=frame
    self:AdjustRightEdgeOffset(-frame:GetWidth()-spacing)
    self:OnAddedRegion(frame,true)
    return frame
end
function block:HasActiveAnim() return false end
function block:UpdateHighlight()
    if not self.poiQuestID then return end
    local colors=OBJECTIVE_TRACKER_COLOR
    local difficulty=CVarCallbackRegistry:GetCVarValueBool("showQuestDifficultyColor")
    local normal,highlight=GetDifficultyColor(C_PlayerInfo.GetContentDifficultyQuestForPlayer(self.poiQuestID))
    local style=difficulty and normal or colors.Header
    if self.isHighlighted then style=difficulty and highlight or colors.HeaderHighlight end
    if self.HeaderText then paint(self.HeaderText,style) end
    local dash=self.isHighlighted and colors.NormalHighlight or colors.Normal
    for _,line in pairs(self.usedLines) do
        local reverse=line.Text.colorStyle.reverse
        if reverse then
            paint(line.Text,reverse)
            if line.Dash then line.Dash:SetTextColor(dash.r,dash.g,dash.b) end
        end
    end
end
function block:OnHeaderClick(button) self.parentModule:OnBlockHeaderClick(self,button) end
function block:OnHeaderEnter()
    self.isHighlighted=true
    self:UpdateHighlight()
    self.parentModule:OnBlockHeaderEnter(self)
end
function block:OnHeaderLeave()
    self.isHighlighted=false
    self:UpdateHighlight()
    self.parentModule:OnBlockHeaderLeave(self)
end
bind("ObjectiveTrackerBlockMixin",block)
bind("ObjectiveTrackerBlockHeaderMixin",{
    OnLoad=function(self) self:RegisterForClicks("LeftButtonUp","RightButtonUp") end,
    OnClick=function(self,button) self:GetParent():OnHeaderClick(button) end,
    OnEnter=function(self) self:GetParent():OnHeaderEnter() end,
    OnLeave=function(self) self:GetParent():OnHeaderLeave() end,
})
bind("ObjectiveTrackerLineMixin",{
    OnLoad=extension,
    OnHyperlinkClick=function(self,link,text,button) SetItemRef(link,text,button) end,
    UpdateModule=function(self) self.parentBlock.parentModule:MarkDirty() end,
})
bind("ObjectiveTrackerProgressBarMixin",{SetPercent=function(self,value)
    self.Bar:SetValue(value)
    self.Bar.Label:SetFormattedText(PERCENTAGE_STRING,value)
end})
bind("ObjectiveTrackerTimerBarMixin",{
    OnUpdate=function(self)
        local left=self.duration-(GetTime()-self.startTime)
        self.Bar:SetValue(left)
        if left<=-1 then self.parentLine.parentBlock.parentModule:MarkDirty()
        elseif left<0 then left=0 end
        self.Label:SetText(SecondsToClock(left))
        self.Label:SetTextColor(self:GetTextColor(left))
    end,
    GetTextColor=function(self,left)
        local ratio=1-(self.duration-left)/self.duration
        if ratio>.66 then return 1,1,1 end
        if ratio>.33 then return 1,1,(ratio-.33)/.33 end
        return 1,ratio/.33,0
    end,
})
