-- Blizzard_UIWidgets/Blizzard_UIWidgetTemplate{Base,StatusBar,CaptureBar}.lua
local st,installed,era=...
local g=_G
if not g.UIWidgetBaseTemplateMixin then return end
local e=g.Enum
local function hook() end
local function bind(path,fn)
    local name,key=path:match("^([^.]+)%.(.+)$")
    local t=name and g[name] or g
    key=key or path
    if fn==hook then
        st.clientHooks=st.clientHooks or {}
        st.clientHooks[path]=true
    end
    -- Era's configured closure reads the private battlefield state.
    local live=era and path=="UIWidgetTemplateCaptureBarMixin.Setup" and st.installedFrom[path]=="blizzard-ui"
    if live or st.generated[path] and t[key]==st.generated[path] then
        t[key]=fn
        installed[#installed+1]=path
        st.generated[path],st.installedFrom[path]=nil,"fake_widgetbars.lua"
    end
end
local function mix(name,...)
    local seen={}
    for i=1,select("#",...) do
        for key,fn in pairs((select(i,...))) do
            if not seen[key] then
                seen[key]=true
                bind(name.."."..key,fn)
            end
        end
    end
end

-- SharedXML/FormattingUtil.lua, LinkUtil.lua, SharedXMLBase/TextureUtil.lua and Blizzard_WidgetsUtil.lua.
bind("FormatFraction",function(n,d) return g.GENERIC_FRACTION_STRING:format(n,d) end)
bind("FormattingUtil.AddLeadingZeroes",function(n,count,color)
    local missing=(count or 7)-#tostring(n)
    if missing<=0 then return n end
    return (color or g.GRAY_FONT_COLOR):WrapTextInColorCode(string.rep("0",missing))..n
end)
bind("WidgetUtil.FormatTextByType",function(text,kind)
    local kinds=e.UIWidgetTextFormatType
    if kind==kinds.LeadingZeroesWithSixDigits then
        return text:gsub("%d+",function(n) return g.FormattingUtil.AddLeadingZeroes(tonumber(n),6) end)
    end
    if kind==kinds.TimeOneLevel or kind==kinds.TimeTwoLevel then
        return text:gsub("%d+",function(n) return g.SecondsToTime(tonumber(n),false,true,kind==kinds.TimeOneLevel and 1 or 2,true) end)
    end
    return text
end)
bind("ExtractHyperlinkString",function(text)
    local pre,link,post=text:match("^(.*)|H(.+)|h(.*)$")
    return pre~=nil,pre,link,post
end)
bind("SplitTextIntoHeaderAndNonHeader",function(text)
    local i=text:find("|n")
    if not i then return text end
    if #text==2 then return nil end
    if i==1 then return text:sub(3) end
    if i==#text-1 then return text:sub(1,i-1) end
    return text:sub(1,i-1),text:sub(i+2)
end)
bind("SetupTextureKitsFromRegionInfo",function(kit,frame,regions)
    if not frame or not regions then return end
    for key,row in pairs(regions) do
        g.SetupTextureKitOnFrame(kit,frame[key],row.formatString,row.setVisibility,row.useAtlasSize)
    end
end)

local tip,enabled,label,base,partition,bar,status,capture={},{},{},{},{},{},{},{}
local loc=e.UIWidgetTooltipLocation
local anchors={[loc.BottomLeft]="ANCHOR_BOTTOMLEFT",[loc.Left]="ANCHOR_NONE",[loc.TopLeft]="ANCHOR_LEFT",
    [loc.Top]="ANCHOR_TOP",[loc.TopRight]="ANCHOR_RIGHT",[loc.Right]="ANCHOR_NONE",
    [loc.BottomRight]="ANCHOR_BOTTOMRIGHT",[loc.Bottom]="ANCHOR_BOTTOM"}
tip.OnLoad=hook
function tip:SetMouse(disable)
    self:EnableMouse(self.tooltip and self.tooltip~="" and not disable or false)
    self:SetMouseClickEnabled(false)
end
function tip:UpdateMouseEnabled() self:SetMouse(self.disableTooltip) end
function tip:Setup(container,location)
    self.disableTooltip=container.disableWidgetTooltips
    self:UpdateMouseEnabled()
    self:SetTooltipLocation(location)
    if self.mouseOver then self:OnEnter() end
end
function tip:SetTooltip(text,color)
    self.tooltip,self.tooltipColor=text,color
    self.tooltipContainsHyperLink,self.preString,self.hyperLinkString,self.postString=false,nil,nil,nil
    if text then self.tooltipContainsHyperLink,self.preString,self.hyperLinkString,self.postString=g.ExtractHyperlinkString(text) end
    self:UpdateMouseEnabled()
end
function tip:SetTooltipLocation(location)
    self.tooltipLoc,self.tooltipAnchor=location,anchors[location] or self.defaultTooltipAnchor
end
function tip:SetTooltipOwner()
    local t=g.EmbeddedItemTooltip
    if self.tooltipAnchor=="ANCHOR_NONE" then
        t:SetOwner(self,self.tooltipAnchor)
        t:ClearAllPoints()
        if self.tooltipLoc==loc.Left then t:SetPoint("RIGHT",self,"LEFT",self.tooltipXOffset,self.tooltipYOffset)
        elseif self.tooltipLoc==loc.Right then t:SetPoint("LEFT",self,"RIGHT",self.tooltipXOffset,self.tooltipYOffset) end
    else t:SetOwner(self,self.tooltipAnchor,self.tooltipXOffset,self.tooltipYOffset) end
end
function tip:OnEnter()
    local t=g.EmbeddedItemTooltip
    if self.tooltip and self.tooltip~="" then
        self:SetTooltipOwner()
        if self.tooltipBackdropStyle then g.SharedTooltip_SetBackdropStyle(t,self.tooltipBackdropStyle) end
        if self.tooltipContainsHyperLink then
            local pre=self.preString and #self.preString>0
            if pre then g.GameTooltip_AddNormalLine(t,self.preString,true) end
            g.GameTooltip_ShowHyperlink(t,self.hyperLinkString,0,0,not pre)
            if self.postString and #self.postString>0 then g.GameTooltip_AddColoredLine(t,self.postString,self.tooltipColor or g.HIGHLIGHT_FONT_COLOR,true) end
            self.UpdateTooltip=self.OnEnter
            t:Show()
        else
            local header,rest=g.SplitTextIntoHeaderAndNonHeader(self.tooltip)
            if header then g.GameTooltip_AddColoredLine(t,header,self.tooltipColor or g.NORMAL_FONT_COLOR,true) end
            if rest then g.GameTooltip_AddColoredLine(t,rest,self.tooltipColor or g.NORMAL_FONT_COLOR,true) end
            self.UpdateTooltip=nil
            t:SetShown(header~=nil)
        end
    end
    self.mouseOver=true
end
function tip:OnLeave()
    g.EmbeddedItemTooltip:Hide()
    self.mouseOver,self.UpdateTooltip=false,nil
end

local states=e.WidgetEnabledState
local colors={[states.Disabled]=g.DISABLED_FONT_COLOR,[states.Red]=g.RED_FONT_COLOR,[states.White]=g.HIGHLIGHT_FONT_COLOR,
    [states.Green]=g.GREEN_FONT_COLOR,[states.Artifact]=g.ARTIFACT_GOLD_COLOR,[states.Black]=g.BLACK_FONT_COLOR,[states.BrightBlue]=g.BRIGHTBLUE_FONT_COLOR}
function enabled:SetOverrideNormalFontColor(color) self.overrideNormalFontColor=color; self:UpdateFontColors() end
function enabled:ClearOverrideNormalFontColor() self.overrideNormalFontColor=nil; self:UpdateFontColors() end
function enabled:SetEnabledState(state) self.enabledState=state; self:UpdateFontColors() end
function enabled:UpdateFontColors()
    local c=colors[self.enabledState] or self.overrideNormalFontColor or g.NORMAL_FONT_COLOR
    if self.SetTextColor then self:SetTextColor(c:GetRGB()) end
    if self.ColoredStrings then
        for _,v in ipairs(self.ColoredStrings) do v:SetTextColor(c:GetRGB()) end
    end
end
local sizes=e.UIWidgetTextSizeType
local fonts={[sizes.Small10Pt]="Small",[sizes.Small11Pt]="Small2",[sizes.Small12Pt]="Med1",[sizes.Standard14Pt]="Med3",
    [sizes.Medium16Pt]="Large",[sizes.Medium18Pt]="Large2",[sizes.Large20Pt]="Huge1",[sizes.Large24Pt]="Huge2",[sizes.Huge27Pt]="Huge4"}
function label:Setup(text,font,size,state,align,format)
    local fontName=font==e.UIWidgetFontType.Normal and "SystemFont_" or "SystemFont_Shadow_"
    local sides=e.WidgetTextHorizontalAlignmentType
    self:SetFontObject(fontName..fonts[size]..(font==e.UIWidgetFontType.Outline and "_Outline" or ""))
    self:SetJustifyH(align==sides.Left and "LEFT" or align==sides.Right and "RIGHT" or "CENTER")
    local value=g.WidgetUtil.FormatTextByType(text,format or e.UIWidgetTextFormatType.None)
    self:SetText(value)
    if state then self:SetEnabledState(state) end
end

local function cancel(frame)
    if frame.effectController then frame.effectController:CancelEffect(); frame.effectController=nil end
end
function base:ShouldApplyEffectsToSubFrames() return false end
function base:ClearEffects()
    for _,child in ipairs({self:GetChildren()}) do cancel(child) end
    cancel(self)
end
function base:ApplyEffectToFrame(w,container,frame)
    cancel(frame)
    local layer=e.UIWidgetModelSceneLayer
    if w.scriptedAnimationEffectID then
        if w.modelSceneLayer==layer.Front then frame.effectController=container.FrontModelScene:AddEffect(w.scriptedAnimationEffectID,frame,frame)
        elseif w.modelSceneLayer==layer.Back then frame.effectController=container.BackModelScene:AddEffect(w.scriptedAnimationEffectID,frame,frame) end
    end
end
function base:ApplyEffects(w)
    local frames=self:ShouldApplyEffectsToSubFrames() and {self:GetChildren()} or {self}
    for _,frame in ipairs(frames) do self:ApplyEffectToFrame(w,self.widgetContainer,frame) end
end
function base:OnLoad() g.UIWidgetTemplateTooltipFrameMixin.OnLoad(self) end
function base:GetWidgetWidth() return self:GetWidth()*self:GetScale() end
function base:GetWidgetHeight() return self:GetHeight()*self:GetScale() end
base.InAnimFinished=hook
function base:OutAnimFinished() self.widgetContainer:RemoveWidget(self.widgetID) end
function base:GetInAnim() if self.inAnimType==e.WidgetAnimationType.Fade then return self.FadeInAnim end end
function base:GetOutAnim() if self.outAnimType==e.WidgetAnimationType.Fade then return self.FadeOutAnim end end
function base:ResetAnimState()
    self.FadeInAnim:Stop()
    self.FadeOutAnim:Stop()
    self:SetAlpha(1)
end
function base:AnimIn()
    if self:IsShown() then return end
    self:ResetAnimState()
    self:Show()
    local animation=self:GetInAnim()
    if animation then animation:Play() else self:InAnimFinished() end
end
function base:AnimOut()
    if not self:IsShown() then return end
    self:ResetAnimState()
    local animation=self:GetOutAnim()
    if animation then animation:Play() else self:OutAnimFinished() end
end
local scales={[0]=1,.9,.8,.7,.6,.5,1.1,1.2,1.3,1.4,1.5,1.6,1.7,1.8,1.9,2}
function base:Setup(w,container)
    self:SetScale(scales[w.widgetScale] or 1)
    g.UIWidgetTemplateTooltipFrameMixin.Setup(self,container,w.tooltipLoc)
    self.widgetContainer,self.orderIndex,self.layoutDirection=container,w.orderIndex,w.layoutDirection
    self:AnimIn()
end
function base:OnReset()
    self:Hide()
    self:ClearAllPoints()
    self:ClearEffects()
end

function partition:Setup(value,kit)
    self:SetUsingParentLevel(kit=="junkyard-scorebar")
    self.value,self.textureKit=value,kit
    self.emptyAtlasName=kit.."-BorderTick"
    self.fullAtlasName=self.emptyAtlasName.."-Full"
    self.hasFullAtlas=g.C_Texture.GetAtlasInfo(self.fullAtlasName)~=nil
    self.FlashOverlay:SetAtlas(self.emptyAtlasName.."-Flash",true,true)
end
function partition:UpdateForBarValue(value)
    local full=self.hasFullAtlas and value>=self.value
    self.Tex:SetAtlas(full and self.fullAtlasName or self.emptyAtlasName,true)
    if full and self.wasFull==false then self.FlashAnim:Play()
    elseif not full and self.wasFull then self.FlashAnim:Stop(); self.FlashOverlay:SetAlpha(0) end
    self.wasFull=full
    self:SetSize(self.Tex:GetWidth(),self.Tex:GetHeight())
end
function bar:InitPartitions(values,kit)
    if self.partitionPool then self.partitionPool:ReleaseAll()
    elseif values then self.partitionPool=g.CreateFramePool("Frame",self,"UIWidgetBaseStatusBarPartitionTemplate") end
    if not values or #values==0 or not g.C_Texture.GetAtlasInfo(kit.."-BorderTick") then return end
    for _,v in ipairs(values) do
        local value=g.Clamp(v,self.barMin,self.barMax)
        local part=self.partitionPool:Acquire()
        part:Setup(value,kit)
        local x=self:GetWidth()*g.ClampedPercentageBetween(value,self.barMin,self.barMax)
        part:SetPoint("CENTER",self:GetStatusBarTexture(),"LEFT",x,0)
        part:Show()
    end
end
function bar:UpdatePartitions(value)
    if self.partitionPool then
        for part in self.partitionPool:EnumerateActive() do part:UpdateForBarValue(value) end
    end
end
function bar:SanitizeAndSetStatusBarValues(w)
    self.barMin,self.barMax,self.value,self.partitionValues=w.barMin,w.barMax,w.barValue,w.partitionValues
    if self.barMin>0 and self.barMin==self.barMax and self.value==self.barMax then self.barMin,self.barMax,self.value=0,1,1 end
    self.value=g.Clamp(self.value,self.barMin,self.barMax)
    self.range=w.barMax-w.barMin
end
local opacity={[0]=1,.9,.8,.7,.6,.5,.4,.3,.2,.1,0}
local textType=e.StatusBarValueTextType
function bar:Setup(container,w,location)
    g.UIWidgetTemplateTooltipFrameMixin.Setup(self,container,location)
    self.frameTextureKit,self.textureKit=w.frameTextureKit,w.textureKit or "white"
    self:UpdateBarFill()
    self:SanitizeAndSetStatusBarValues(w)
    self:SetMinMaxValues(self.barMin,self.barMax)
    self:InitPartitions(w.partitionValues,w.frameTextureKit)
    self.barValueTextType,self.barTextEnabledState=w.barValueTextType,w.barTextEnabledState
    self.barTextFontType,self.barTextSizeType=w.barTextFontType,w.barTextSizeType
    self.barTextHasStyleSettings=w.barTextEnabledState and w.barTextFontType and w.barTextSizeType
    self.barMinFillAlpha,self.barMaxFillAlpha=opacity[w.fillMinOpacity] or 1,opacity[w.fillMaxOpacity] or 1
    self.overrideBarText,self.overrideBarTextShownType=w.overrideBarText,w.overrideBarTextShownType
    self:SetTooltip(w.tooltip)
    self.Label:SetShown(w.barValueTextType~=textType.Hidden)
    if not w.fillMotionType or w.fillMotionType==e.UIWidgetMotionType.Instant or not self.displayedValue then
        self.displayedValue=self.value
        self:DisplayBarValue()
        self:SetScript("OnUpdate",nil)
    else self:SetScript("OnUpdate",self.UpdateBar) end
end
function bar:UpdateBar(elapsed)
    if self.value~=self.displayedValue then
        local smooth=era and g.GetSmoothProgressChange or g.InterpolatorUtil.GetSmoothProgressChange
        self.displayedValue=smooth(self.value,self.displayedValue,self.range,elapsed)
    end
    self:DisplayBarValue()
    if self.value==self.displayedValue then self:SetScript("OnUpdate",nil) end
end
local fills={"Green","Yellow","Orange","Red"}
function bar:GetBarFillTextureKit(value)
    if value and self.frameTextureKit=="ui-frame-dastardlyduos-progressbar" then
        for i,threshold in ipairs(self.partitionValues) do if value>threshold then return fills[i] or self.textureKit end end
        return "Red"
    end
    return self.textureKit
end
function bar:UpdateBarFill(value)
    if not self.frameTextureKit then return end
    local atlas=self.frameTextureKit.."-fill-"..self:GetBarFillTextureKit(value)
    local info=g.C_Texture.GetAtlasInfo(atlas)
    if info and atlas~=self.lastFillAtlas then
        self:SetStatusBarTexture(atlas)
        self:SetHeight(info.height)
        self:GetStatusBarTexture():SetHorizTile(info.tilesHorizontally)
        self.lastFillAtlas=atlas
    end
end
function bar:DisplayBarValue()
    local v=self.displayedValue
    self:SetValue(v)
    self:SetBarText(math.ceil(v))
    self:UpdateBarFill(v)
    self:UpdatePartitions(v)
    if self.Spark then self.Spark:SetShown(v>self.barMin and v<self.barMax) end
    local fill=self:GetStatusBarTexture()
    if fill then fill:SetAlpha(g.Lerp(self.barMinFillAlpha,self.barMaxFillAlpha,g.ClampedPercentageBetween(v,self.barMin,self.barMax))) end
end
function bar:GetMaxTimeCount()
    if self.barValueTextType==textType.Time then return 2 end
    if self.barValueTextType==textType.TimeShowOneLevelOnly then return 1 end
end
function bar:SetBarText(value)
    local kind,count=self.barValueTextType,self:GetMaxTimeCount()
    if count then self.barText=g.SecondsToTime(value,false,true,count,true)
    elseif kind==textType.Value then self.barText=value
    elseif kind==textType.ValueOverMax then self.barText=g.FormatFraction(value,self.barMax)
    elseif kind==textType.ValueOverMaxNormalized then self.barText=g.FormatFraction(value-self.barMin,self.barMax-self.barMin)
    elseif kind==textType.Percentage then self.barText=g.FormatPercentage(g.PercentageBetween(value,self.barMin,self.barMax),true)
    else self.barText="" end
    self:UpdateLabel()
end
function bar:OnEnter() g.UIWidgetTemplateTooltipFrameMixin.OnEnter(self); self:UpdateLabel() end
function bar:OnLeave() g.UIWidgetTemplateTooltipFrameMixin.OnLeave(self); self:UpdateLabel() end
function bar:UpdateLabel()
    local kind,modes=self.overrideBarTextShownType,e.StatusBarOverrideBarTextShownType
    local show=kind==modes.Always or kind==(self.mouseOver and modes.OnlyOnMouseover or modes.OnlyNotOnMouseover)
    local value=show and self.overrideBarText or self.barText
    if self.barTextHasStyleSettings then self.Label:Setup(value,self.barTextFontType,self.barTextSizeType,self.barTextEnabledState)
    else self.Label:SetText(value) end
end
function bar:SetMouse(disable)
    local has=self.tooltip and self.tooltip~="" or self.overrideBarText and self.overrideBarText~="" or self.barText and self.barText~=""
    self:EnableMouse(has and not disable or false)
    self:SetMouseClickEnabled(false)
end
function bar:OnReset()
    if self.partitionPool then self.partitionPool:ReleaseAll() end
    self.displayedValue=nil
end

local single={BorderLeft="%s-borderleft",BorderRight="%s-borderright",BorderCenter="%s-bordercenter",SparkMask="%s-spark-mask",
    GlowLeft="%s-glowleft",GlowRight="%s-glowright",GlowCenter="%s-glowcenter"}
local double={BGLeft="%s-bgleft-%s",BGRight="%s-bgright-%s",BGCenter="%s-bgcenter-%s",Spark="%s-spark-%s",BackgroundGlow="%s-backgroundglow-%s"}
local labels={LabelBG="%s-labelbg",LabelBGDivider="%s-labeldivider"}
function status:SetupTextures()
    g.SetupTextureKitOnRegions(self.frameTextureKit,self.Bar,single,true,true)
    g.SetupTextureKitOnRegions({self.frameTextureKit,self.textureKit},self.Bar,double,true,true)
    for key,fmt in pairs(double) do
        local child=self.Bar[key]
        if not child:IsShown() then g.SetupTextureKitOnFrame(self.frameTextureKit,child,fmt:sub(1,-4),true,true) end
    end
    g.SetupTextureKitOnRegions(self.frameTextureKit,self,labels,true,true)
end
function status:SanitizeTextureKits(w)
    w.frameTextureKit=w.frameTextureKit or "widgetstatusbar"
    self.frameTextureKit,self.textureKit=w.frameTextureKit,w.textureKit or "white"
end
local tint=e.StatusBarColorTintValue
local tints={[tint.Black]=g.BLACK_FONT_COLOR,[tint.White]=g.WHITE_FONT_COLOR,[tint.Red]=g.RED_FONT_COLOR,[tint.Yellow]=g.YELLOW_FONT_COLOR,
    [tint.Orange]=g.ORANGE_FONT_COLOR,[tint.Purple]=g.EPIC_PURPLE_COLOR,[tint.Green]=g.GREEN_FONT_COLOR,[tint.Blue]=g.RARE_BLUE_COLOR}
local offsets={["jailerstower-scorebar"]=25,["plunderstorm-stormbar"]=2,["junkyard-scorebar"]=14,["thewarwithin-scenario-barframe"]=10}
function status:Setup(w,container)
    g.UIWidgetBaseTemplateMixin.Setup(self,w,container)
    self:SanitizeTextureKits(w)
    self:SetupTextures(w)
    local b=self.Bar
    local border=offsets[self.frameTextureKit] or 8
    local bg=self.frameTextureKit=="thewarwithin-scenario-barframe" and 10 or 2
    b.BorderLeft:SetPoint("LEFT",b,-border,0)
    b.BorderRight:SetPoint("RIGHT",b,border,0)
    b.Spark:SetPoint("CENTER",b:GetStatusBarTexture(),"RIGHT",0,0)
    b.BGLeft:SetPoint("LEFT",b,-bg,0)
    b.BGRight:SetPoint("RIGHT",b,bg,0)
    b:SetWidth(w.widgetSizeSetting>0 and w.widgetSizeSetting or 215)
    b:Setup(container,w,w.tooltipLoc)
    local c=tints[w.colorTint] or g.WHITE_FONT_COLOR
    b:SetStatusBarColor(c:GetRGB())
    b.Spark:SetVertexColor(c:GetRGB())
    self.Label:Setup(w.text,w.textFontType,w.textSizeType,w.textEnabledState)
    local width,height,padding=0,0,0
    b:ClearAllPoints()
    if w.text~="" then
        width,height=self.Label:GetWidth(),self.Label:GetHeight()+3
        b:SetPoint("TOP",self.Label,"BOTTOM",0,-8)
    else b:SetPoint("TOP",self,"TOP",0,-8) end
    if self.LabelBG:IsShown() then padding=(self.LabelBG:GetHeight()-height)/2 end
    if self.LabelBGDivider:IsShown() then padding=padding+self.LabelBGDivider:GetHeight()/2 end
    if w.text~="" then self.Label:SetPoint("TOP",self,"TOP",0,padding~=0 and -padding or -3) end
    local glow=b.GlowLeft:IsShown() and b.GlowRight:IsShown() and b.GlowCenter:IsShown() and w.showGlowState==e.WidgetShowGlowState.ShowGlow
    local pulse=glow and w.glowAnimType==e.WidgetGlowAnimType.Pulse
    if pulse then b.GlowPulseAnim:Play() else b.GlowPulseAnim:Stop() end
    for _,region in ipairs({b.GlowLeft,b.GlowRight,b.GlowCenter}) do
        region:SetShown(glow)
        if not pulse then region:SetAlpha(1) end
    end
    self:SetWidth(math.max(b:GetWidth()+16,width))
    self:SetHeight(b:GetHeight()+16+height+padding)
    self:EvaluateTutorials()
end
function status:EvaluateTutorials()
    if self.frameTextureKit~="jailerstower-scorebar" then return end
    local help=g.HelpTip
    local flag=g.LE_FRAME_TUTORIAL_TORGHAST_DOMINANCE_BAR
    local cutoff=g.LE_FRAME_TUTORIAL_TORGHAST_DOMINANCE_BAR_CUTOFF
    help:Show(self,{text=g.TORGHAST_DOMINANCE_BAR_TIP,buttonStyle=help.ButtonStyle.Close,cvarBitfield="closedInfoFrames",
        bitfieldFlag=flag,checkCVars=true,autoEdgeFlipping=true,targetPoint=help.Point.LeftEdgeCenter,
        onAcknowledgeCallback=g.GenerateClosure(self.EvaluateTutorials,self)})
    if g.GetCVarBitfield("closedInfoFrames",flag) and not g.GetCVarBitfield("closedInfoFrames",cutoff) then
        local part=self.Bar.partitionPool and self.Bar.partitionPool:GetNextActive()
        if part then
            help:Show(part,{text=g.TORGHAST_DOMINANCE_BAR_CUTOFF_TIP,buttonStyle=help.ButtonStyle.Close,cvarBitfield="closedInfoFrames",
                bitfieldFlag=cutoff,checkCVars=true,targetPoint=help.Point.BottomEdgeCenter,
                alignment=g.ObjectiveTrackerFrame and g.ObjectiveTrackerFrame.isOnLeftSideOfScreen and help.Alignment.Left or help.Alignment.Right})
        end
    end
end
function status:OnReset() g.UIWidgetBaseTemplateMixin.OnReset(self); self.Bar:OnReset() end

local regions={}
for key,suffix in pairs({BarBackground="frame",Bar="framebar",LeftBar="leftfill",LeftBarShadow="leftfill-shadow",
    RightBar="rightfill",RightBarShadow="rightfill-shadow",Divider="divider",NeutralBar="neutralfill",
    Glow1="leftglow",Glow2="rightglow",Glow3="neutralglow",Spark="spark",SparkNeutral="spark-neutral",LeftArrow="arrow",RightArrow="arrow"}) do
    local size=not suffix:find("leftfill") and not suffix:find("rightfill")
    local visible=key~="NeutralBar" and key~="Spark" and key~="LeftArrow" and key~="RightArrow"
    regions[key]={formatString="%s-"..suffix.."-%s",useAtlasSize=size or nil,setVisibility=visible or nil}
end
function capture:AdjustCaptureBarShadows(left,right)
    self.LeftBar:SetShown(left or not right or not self.hasLeftBarShadow)
    self.LeftBarShadow:SetShown(right and self.hasLeftBarShadow)
    self.RightBar:SetShown(right or not left or not self.hasRightBarShadow)
    self.RightBarShadow:SetShown(left and self.hasRightBarShadow)
end
local function zone(frame,side,fraction,width,offset)
    local bar,shadow=frame[side.."Bar"],frame[side.."BarShadow"]
    if fraction<=0 then bar:Hide(); return end
    local p=side:upper()
    bar:SetWidth(width*fraction)
    shadow:SetWidth(width*fraction)
    bar:SetPoint(p,frame,p,offset,0)
    shadow:SetPoint(p,frame,p,offset,0)
    bar:Show()
end
local function arrows(self,kit,frame)
    self.LeftArrow:ClearAllPoints()
    self.RightArrow:ClearAllPoints()
    if kit=="bastionarmor" then
        self.LeftArrow:SetPoint("TOPRIGHT",self.Spark,"TOPLEFT",2,-7)
        self.RightArrow:SetPoint("TOPLEFT",self.Spark,"TOPRIGHT",-2,-7)
        return 2
    end
    local storm=frame=="stormcapture" and kit~="boss"
    local offset=storm and 0 or 1
    self.Glow1:ClearAllPoints()
    self.Glow2:ClearAllPoints()
    if kit=="boss" then
        self.Glow1:SetPoint("CENTER",self,"CENTER",0,0)
        self.Glow2:SetPoint("CENTER",self,"CENTER",0,0)
    else
        local parent=storm and self.BarBackground or self
        self.Glow1:SetPoint("LEFT",parent,"LEFT",storm and 0 or 11,0)
        self.Glow2:SetPoint("RIGHT",parent,"RIGHT",storm and 0 or -11,0)
    end
    self.LeftArrow:SetPoint("RIGHT",self.Spark,"LEFT",offset,0)
    self.RightArrow:SetPoint("LEFT",self.Spark,"RIGHT",-offset,0)
    return 0
end
function capture:Setup(w,container)
    g.UIWidgetBaseTemplateMixin.Setup(self,w,container)
    self:SetTooltip(w.tooltip)
    local frame,kit=w.frameTextureKit or "worldstate-capturebar",w.textureKit
    if era and kit=="factions" and g.IsInLFDBattlefield() then kit="lfd" end
    local offset,width,height=36,124,26
    if kit=="bastionarmor" then offset,width,height=28,139,37
    elseif frame=="stormcapture" then offset,width=37,122 end
    self:SetHeight(height)
    local function fraction(n) return g.ClampedPercentageBetween(n,w.barMinValue,w.barMaxValue) end
    local value,size,center=fraction(w.barValue),fraction(w.neutralZoneSize),fraction(w.neutralZoneCenter)
    if w.fillDirectionType==e.CaptureBarWidgetFillDirectionType.RightToLeft then value,center=1-value,1-center end
    local leftSize,rightSize=center-size/2,1-center-size/2
    zone(self,"Left",leftSize,width,offset)
    zone(self,"Right",rightSize,width,-offset)
    local x=offset+width*value
    self.oldValue=self.oldValue or x
    g.SetupTextureKitsFromRegionInfo({frame,kit},self,regions)
    self.hasLeftBarShadow,self.hasRightBarShadow=self.LeftBarShadow:IsShown(),self.RightBarShadow:IsShown()
    local neutralSpark=self.SparkNeutral:IsShown()
    local y=arrows(self,kit,frame)
    local movedLeft,movedRight=x<self.oldValue,x>self.oldValue
    if movedLeft then self.LeftArrowAnim:Play() else self.LeftArrowAnim:Stop(); self.LeftArrow:SetAlpha(0) end
    if movedRight then self.RightArrowAnim:Play() else self.RightArrowAnim:Stop(); self.RightArrow:SetAlpha(0) end
    local left,right=value<center-size/2,value>center+size/2
    local neutral=not left and not right
    if neutral and size==0 then
        if movedLeft then left=value>=center
        elseif movedRight then left=value>center
        else left=leftSize>=rightSize end
        right=not left
    end
    self.Glow1:SetShown(left and self.Glow1:IsShown())
    self.Glow2:SetShown(right and self.Glow2:IsShown())
    self.Glow3:SetShown(not left and not right and self.Glow3:IsShown())
    self:AdjustCaptureBarShadows(left,right)
    if w.glowAnimType==e.WidgetGlowAnimType.Pulse then self.GlowPulseAnim:Play()
    else
        self.GlowPulseAnim:Stop()
        self.Glow1:SetAlpha(1)
        self.Glow2:SetAlpha(1)
        self.Glow3:SetAlpha(1)
    end
    self.NeutralBar:SetPoint("CENTER",self,"LEFT",offset+width*center,0)
    self.NeutralBar:SetShown(size~=0)
    self.LeftLine:SetShown(size~=0 and kit~="bastionarmor")
    self.RightLine:SetShown(size~=0 and kit~="bastionarmor")
    if size~=0 then
        self.NeutralBar:SetWidth(size*width)
        self.Divider:Hide()
    end
    self.oldValue=x
    self.SparkNeutral:SetPoint("CENTER",self,"LEFT",x,y)
    self.Spark:SetPoint("CENTER",self,"LEFT",x,y)
    self.SparkNeutral:SetShown(neutralSpark and neutral)
    self.Spark:SetShown(not neutralSpark or not neutral)
end
function capture:AnimOut()
    self.LeftArrowAnim:Stop()
    self.RightArrowAnim:Stop()
    self.GlowPulseAnim:Stop()
    self.Glow1:Hide()
    self.Glow2:Hide()
    self.Glow3:Hide()
    g.UIWidgetBaseTemplateMixin.AnimOut(self)
end

mix("UIWidgetTemplateTooltipFrameMixin",tip)
mix("UIWidgetBaseEnabledFrameMixin",enabled)
mix("UIWidgetBaseTextMixin",label,enabled)
mix("UIWidgetBaseTemplateMixin",base,tip)
mix("UIWidgetBaseStatusBarPartitionTemplateMixin",partition)
mix("UIWidgetBaseStatusBarTemplateMixin",bar,tip)
mix("UIWidgetTemplateStatusBarMixin",status,base,tip)
mix("UIWidgetTemplateCaptureBarMixin",capture,base,tip)
