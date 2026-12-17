-- Blizzard_SharedTalentUI/Blizzard_SharedTalent{Edge,Frame}Templates.lua
-- Both clients share these mixins. XML provides the line, label and animation children.
local st,installed=...
local g=_G
local buttons=g.TalentButtonUtil
if not buttons then return end
local function bind(name,methods)
    local target=g[name]
    if not target then return end
    for key,fn in pairs(methods) do
        local path=name.."."..key
        if st.generated[path] and target[key]==st.generated[path] then
            target[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_talentedges.lua"
            installed[#installed+1]=path
        end
    end
end

local gate,base,straight,arrow={},{},{},{}
function gate:Init(frame,anchor,info)
    self.talentFrame,self.anchorButton,self.condInfo=frame,anchor,info
    self.GateText:SetShown(info.spentAmountRequired~=nil)
    if info.spentAmountRequired then self.GateText:SetText(info.spentAmountRequired) end
end
function gate:GetTalentFrame() return self.talentFrame end
function gate:GetAnchorButton() return self.anchorButton end
function gate:OnEnter()
    local tip=g.GameTooltip
    tip:SetOwner(self,"ANCHOR_LEFT",4,-4)
    local info=self:GetTalentFrame():GetAndCacheCondInfo(self.condInfo.condID)
    g.GameTooltip_AddErrorLine(tip,g.TALENT_FRAME_GATE_TOOLTIP_FORMAT:format(info.spentAmountRequired))
    tip:Show()
end
function gate:OnLeave() g.GameTooltip_Hide() end

function base:Init(a,b,info) self.startButton,self.endButton,self.edgeInfo=a,b,info end
function base:GetStartButton() return self.startButton end
function base:GetEndButton() return self.endButton end
function base:GetEdgeInfo() return self.edgeInfo end
-- Explicit empty extension point in both trees.
function base:UpdateState() end
st.clientHooks=st.clientHooks or {}
st.clientHooks["TalentEdgeBaseMixin.UpdateState"]=true

local state=buttons.BaseVisualState
local function refundInvalid(a,b)
    return a==state.RefundInvalid or a==state.Maxed and b==state.RefundInvalid
end
function straight:Init(a,b,info)
    g.TalentEdgeBaseMixin.Init(self,a,b,info)
    for _,line in ipairs({self.Background,self.Fill,self.FillScroll1,self.FillScroll2}) do
        line:SetStartPoint("CENTER",a)
        line:SetEndPoint("CENTER",b)
    end
    self.ScrollAnim:Play()
    self:UpdateState()
end
function straight:SetLineColor(r,green,b,alpha)
    alpha=alpha or 1
    self.Fill:SetVertexColor(r,green,b,alpha)
    self.FillScroll1:SetVertexColor(r,green,b,alpha)
    self.FillScroll2:SetVertexColor(r,green,b,alpha)
end
function straight:UpdateState()
    local info=self:GetEdgeInfo()
    local last=self:GetEndButton():GetVisualState()
    local first=self:GetStartButton():GetVisualState()
    self:SetFrameLevel(info.isActive and 100 or 1)
    if refundInvalid(first,last) then self:SetLineColor(g.RED_FONT_COLOR:GetRGBA())
    elseif info.type==g.Enum.TraitEdgeType.MutuallyExclusive then
        self:SetLineColor(last==state.Gated and g.DIM_RED_FONT_COLOR or g.RED_FONT_COLOR)
    elseif info.visualStyle==g.Enum.TraitEdgeVisualStyle.Straight then
        if info.isActive then self:SetLineColor(g.YELLOW_FONT_COLOR:GetRGBA())
        elseif last==state.Gated then self:SetLineColor(.1,.1,.1)
        else self:SetLineColor(g.GRAY_FONT_COLOR:GetRGBA()) end
    end
end

function arrow:Init(a,b,info)
    g.TalentEdgeBaseMixin.Init(self,a,b,info)
    self:MarkPositionDirty()
    self:UpdateState()
end
function arrow:MarkPositionDirty() self.isPositionDirty=true end
function arrow:MarkPositionClean() self.isPositionDirty=false end
function arrow:IsPositionDirty() return self.isPositionDirty end
function arrow:GetDiameterOffsetForAngle(angle)
    local b=self:GetEndButton()
    return b and b.GetEdgeDiameterOffset and b:GetEdgeDiameterOffset(angle) or buttons.CircleEdgeDiameterOffset
end
function arrow:UpdatePosition()
    local a,b=self:GetStartButton(),self:GetEndButton()
    if not a:IsRectValid() or not b:IsRectValid() then
        self:MarkPositionDirty()
        a:GetTalentFrame():MarkEdgesDirty(a)
        return
    end
    local angle=g.RegionUtil.CalculateAngleBetween(b,a)
    local diameter=self:GetDiameterOffsetForAngle(angle)
    local x,y=b:GetWidth()/2*math.cos(angle)*diameter,b:GetHeight()/2*math.sin(angle)*diameter
    for _,line in ipairs({self.Line,self.GhostLine}) do
        line:SetStartPoint("CENTER",a)
        line:SetEndPoint("CENTER",b,x,y)
    end
    for _,head in ipairs({self.ArrowHead,self.GhostArrowHead}) do
        head:SetPoint("CENTER",b,x,y)
        head:SetRotation(angle-math.pi/2)
    end
    self:MarkPositionClean()
end
function arrow:UpdateState()
    local info=self:GetEdgeInfo()
    local a,b=self:GetStartButton(),self:GetEndButton()
    local ghost,cascade,target=a:IsGhosted(),a:IsCascadeRepurchasable(),b:IsGhosted()
    local first,last=a:GetVisualState(),b:GetVisualState()
    local invalid=refundInvalid(first,last)
    local show=not invalid and (ghost or cascade) and target
    self.GhostLine:SetShown(show)
    self.GhostArrowHead:SetShown(show)
    if info.visualStyle==g.Enum.TraitEdgeVisualStyle.Straight then
        local color=invalid and "red" or last==state.Gated and "locked" or info.isActive and "yellow" or "gray"
        self.Line:SetAtlas("talents-arrow-line-"..color,g.TextureKitConstants.IgnoreAtlasSize)
        self.ArrowHead:SetAtlas("talents-arrow-head-"..color)
    end
    if self:IsPositionDirty() then self:UpdatePosition() end
    a:GetTalentFrame():UpdateEdgeFrameLevel(self)
end
bind("TalentFrameGateMixin",gate)
bind("TalentEdgeBaseMixin",base)
bind("TalentEdgeStraightMixin",straight)
bind("TalentEdgeArrowMixin",arrow)
