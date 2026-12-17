-- Blizzard_Menu/Menu.lua. The packaged descriptions already serve as their
-- own proxies. Keep frame-to-menu lookup private to each client.
local st,installed,era=...
if not st.menuRows or not rawget(_G,"MenuMixin") then return end
local function bind(name,methods,usesPrivate)
    for key,fn in pairs(methods) do
        local path=name.."."..key
        if st.generated[path] and _G[name][key]==st.generated[path]
            or usesPrivate and usesPrivate[key] and st.installedFrom[path]=="blizzard-ui" then
            _G[name][key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_menucallbacks.lua"
            installed[#installed+1]=path
        end
    end
end
local rows=st.menuRows
local D=rows.description
function D:AddResetter(fn)
    self.resetters=self.resetters or {}
    for _,old in ipairs(self.resetters) do if fn==old then return end end
    table.insert(self.resetters,fn)
end
function D:SetMaximumWidth(width) self.maximumWidth=width end
function D:SetScrollMode(extent)
    assert(type(extent)=="number")
    self.maxScrollExtent=extent
end
function D:SetGridMode(direction,columns,padding,margin)
    assert(columns==MenuConstants.AutoCalculateColumns or columns>0)
    assert(direction==MenuConstants.VerticalGridDirection or direction==MenuConstants.HorizontalGridDirection)
    self.gridDirection,self.gridColumns,self.gridPadding,self.compactionMargin=direction,columns or 0,padding or 0,margin
end
function D:SetFinalizeGridLayout(callback) self.finalizeGridLayout=callback end

local private=setmetatable({},{__mode="k"})
local M,P={},{}
function M:Init(manager,proxy)
    self.proxy,private[proxy]=proxy,self
    self.level,self.menuManager,self.frames=0,manager,{}
    self.compositor=CreateCompositor(proxy)
end
function M:GetLevel() return self.level end
function M:ToDebugString()
    if self.menuDescription then return self.menuDescription:GetTag() end
end
function M:SetClosedCallback(fn) self.onCloseCallback=function(...) fn(...) end end
function M:SendResponse(description,response) self.menuManager:Respond(self,description,response) end
function M:ForceOpenSubmenu(description) self.menuManager:ForceOpenSubmenu(self,description) end
function M:Open(description,down,enter,leave)
    self.onElementMouseDown,self.onElementEnter,self.onElementLeave=down,enter,leave
    self:SetMenuDescription(description)
end
function M:DiscardChildFrames()
    for _,frame in ipairs(self.frames) do
        local desc=frame.description
        for _,fn in ipairs(desc.resetters or {}) do fn(frame) end
        desc.menu=nil
        frame:Hide()
        frame:ClearAllPoints()
        frame:SetScript("OnEnter",nil)
        frame:SetScript("OnLeave",nil)
        frame:SetParent(nil)
    end
    wipe(self.frames)
end
function M:Close(reason)
    local proxy=self:ToProxy()
    for _,event in ipairs({"OnEnter","OnLeave","OnUpdate"}) do proxy:SetScript(event,nil) end
    proxy.ScrollBox:RemoveDataProvider()
    if self.onCloseCallback then self.onCloseCallback(proxy,reason) end
    if not era then EventRegistry:TriggerEvent("MenuProxy.OnClose",proxy,reason) end
    proxy:Hide()
    self:DiscardChildFrames()
    self.compositor:Detach()
    self.menuDescription=nil
end
local function element(frame) return frame.description end
function M:SetMenuDescription(description)
    local proxy=self:ToProxy()
    self:DiscardChildFrames()
    self.menuDescription=description
    for i,desc in description:EnumerateElementDescriptions() do
        local frame=CreateFrame(desc:HasResponder() and "Button" or "Frame",nil,proxy,desc.template)
        frame:SetID(1001)
        frame:SetFrameLevel(proxy:GetFrameLevel()+20)
        frame.includeInLayout,frame.skipLayoutOnShow=true,true
        frame.GetElementDescription=element
        self.frames[i]=frame
        rows.attach(frame)
        frame:SetSize(1,1)
        frame:SetPoint("TOPLEFT")
        rows.initialize(proxy,desc,frame)
        frame:SetScript("OnMouseDown",self.onElementMouseDown)
        frame:SetScript("OnEnter",self.onElementEnter)
        frame:SetScript("OnLeave",self.onElementLeave)
        frame:Show()
    end
    self:PerformLayout()
end
function M:ReinitializeAll()
    for _,frame in ipairs(self.frames) do
        for _,region in ipairs({frame:GetRegions()}) do region:Hide() end
        for _,child in ipairs({frame:GetChildren()}) do child:Hide() end
        frame:SetSize(1,1)
        rows.initialize(self:ToProxy(),frame.description,frame)
    end
    self:PerformLayout()
end
function M:MeasureFrameExtents()
    local width,height,total=self:ToProxy().minimumElementWidth,1,0
    for _,frame in ipairs(self.frames) do
        local w,h=frame:GetSize()
        width,height=math.max(width,w),math.max(height,h)
        total=total+height
    end
    return Round(width),Round(height),total
end
function M:FinalizeGridLayout(columns,count)
    local changed=false
    for _,frame in ipairs(self.frames) do
        local d=frame.description
        if d.finalizeGridLayout then
            d.finalizeGridLayout(frame,d,self:ToProxy(),columns,count)
            changed=true
        end
    end
    return changed
end
function M:PerformLayout()
    local proxy,desc=self:ToProxy(),self.menuDescription
    local inset=proxy:GetInset()
    local x,y=inset.left+inset.right,inset.top+inset.bottom
    local width,height,total=self:MeasureFrameExtents()
    width=width+proxy:GetChildExtentPadding().width
    local n,columns=#self.frames,1
    local anchor=AnchorUtil.CreateAnchor("TOPLEFT",proxy,"TOPLEFT",inset.left,-inset.top)
    if desc.gridColumns and n>0 then
        columns=desc.gridColumns>0 and math.min(desc.gridColumns,n) or
            (n>36 and 4 or n>24 and 3 or n>10 and 2 or 1)
        local count=math.ceil(n/columns)
        if (desc.compactionMargin or 0)>0 then
            local limit=math.max(1,math.floor((proxy:GetTop()-desc.compactionMargin)/height))
            if count>limit then columns=math.ceil(n/limit); count=math.ceil(n/columns) end
        end
        if M.FinalizeGridLayout(self,columns,count) then width=self:MeasureFrameExtents() end
    end
    local min,max=math.floor(desc.minimumWidth or 0),math.floor(desc.maximumWidth or 0)
    assert(max<=0 or min<=max,"Menu minimum width cannot be greater than maximum width.")
    proxy:SetMinimumWidth(min>0 and min or nil)
    proxy:SetMaximumWidth(max>0 and max or nil)
    proxy:SetWidthPadding(x)
    proxy:SetHeightPadding(y)
    if min>0 then width=math.max(width,(min-x)/columns) end
    if max>0 then width=math.min(width,(max-x)/columns) end
    width=Round(width)
    for _,frame in ipairs(self.frames) do frame:SetWidth(width) end
    if desc.maxScrollExtent and total>desc.maxScrollExtent then
        proxy:InitScrollLayout(width,desc.maxScrollExtent)
        local box=proxy.ScrollBox
        box:RegisterCallback(BaseScrollBoxEvents.OnScroll,function()
            self.menuManager:CollapseMenusUntilLevel(self:GetLevel())
        end,self)
        if not box:HasDataProvider() then
            local data=CreateDataProvider()
            for _,frame in ipairs(self.frames) do
                frame:ClearAllPoints()
                frame:SetPoint("TOPLEFT")
                frame:Hide()
                data:Insert(frame)
            end
            box:SetDataProvider(data)
        end
    else
        proxy:ClearScrollLayout()
        if columns>1 then
            local vertical=desc.gridDirection==MenuConstants.VerticalGridDirection
            local dir=GridLayoutMixin.Direction
            local layout=AnchorUtil.CreateGridLayout(vertical and dir.TopLeftToBottomRightVertical or dir.TopLeftToBottomRight,
                vertical and math.ceil(n/columns) or columns,desc.gridPadding)
            AnchorUtil.GridLayout(self.frames,anchor,layout)
        else
            AnchorUtil.VerticalLayout(self.frames,anchor,desc.padding or 0)
        end
    end
    proxy:Layout()
    if not proxy:GetWindow() then self:FlipPositionIfOffscreen() end
    proxy:SetClampedToScreen(true)
end
local horizontal={TOPLEFT="TOPRIGHT",BOTTOMLEFT="BOTTOMRIGHT",LEFT="RIGHT"}
local vertical={TOPLEFT="BOTTOMLEFT",TOPRIGHT="BOTTOMRIGHT",TOP="BOTTOM"}
function M:FlipPositionIfOffscreen()
    local proxy=self:ToProxy()
    local l,r,t,b=RegionUtil.GetBounds(proxy)
    local parent=GetAppropriateTopLevelParent()
    local right,top=parent:GetRight(),parent:GetTop()
    if not (l and r and t and b and right and top) then return end
    for i=1,proxy:GetNumPoints() do
        local point,other,rel,x,y=proxy:GetPoint(i)
        if not proxy.asContextMenu and (l<0 or r>right) and (horizontal[point]==rel or horizontal[rel]==point) then
            proxy:ClearPoint(point)
            proxy:SetPoint(rel,other,point,-x,y)
        elseif b<0 or t>top then
            if proxy.asContextMenu then
                proxy:ClearPoint(point)
                proxy:SetPoint(vertical[point] or point:gsub("BOTTOM","TOP"),other,rel,x,y)
            elseif vertical[point]==rel or vertical[rel]==point then
                proxy:ClearPoint(point)
                proxy:SetPoint(rel,other,point,x,-y)
            end
        end
    end
end

function P:OnLoad()
    if not era then self.isMenuProxy=true end
    self.ScrollBox=CreateFrame("Frame",nil,self,"WowScrollBoxList")
    self.ScrollBar=CreateFrame("EventFrame",nil,self,"MinimalScrollBar")
    self.ScrollBar:SetPoint("TOPLEFT",self.ScrollBox,"TOPRIGHT")
    self.ScrollBar:SetPoint("BOTTOMLEFT",self.ScrollBox,"BOTTOMRIGHT")
    if not era then self:RegisterForTransitions() end
    local view=CreateScrollBoxListLinearView()
    view:SetFrameFactoryResetter(function(_,frame,new) if not new then frame:GetElementData():Hide() end end)
    view:SetElementExtentCalculator(function(_,item) return item:GetHeight() end)
    view:SetElementInitializer("Frame",function(frame,item)
        item:SetParent(frame)
        item:ClearAllPoints()
        item:SetPoint("TOPLEFT")
        item:Show()
    end)
    ScrollUtil.InitScrollBoxListWithScrollBar(self.ScrollBox,self.ScrollBar,view)
end
function P:GetOwnerRegion() return self.ownerRegion end
function P:Close() Menu.GetManager():CloseMenu(self) end
function P:ClearScrollLayout()
    self.ScrollBox:Hide()
    self.ScrollBar:Hide()
    self:ClearFixedSize()
end
function P:InitScrollLayout(width,extent)
    local inset,bar=self:GetInset(),self.ScrollBar:GetWidth()
    self.ScrollBox:SetPoint("TOPLEFT",inset.left,-inset.top)
    self.ScrollBox:SetPoint("BOTTOMRIGHT",-inset.right-bar,inset.bottom)
    self:SetFixedSize(width+inset.left+inset.right+bar+10,extent+inset.top+inset.bottom)
    self.ScrollBox:Show()
    self.ScrollBar:Show()
end
for _,name in ipairs({"SetClosedCallback","SetMenuDescription","SendResponse","ReinitializeAll"}) do
    P[name]=function(self,...) local m=private[self]; m[name](m,...) end
end
function P:EnumerateElementDescriptions(callback)
    local root=private[self].menuDescription
    if root then for i,d in root:EnumerateElementDescriptions() do callback(i,d) end end
end
function P:RegisterForTransitions()
    InputUtil.RegisterForInterfaceTransitions(self,nil)
    InputUtil.RegisterGamepadSetup(self,GenerateClosure(self.SetupGamepad,self))
end
function P:SetupGamepad()
    self.footer=GamepadSharedUtility.CreatePromptedBindingFooter(self,"MenuFooter")
    self.footer:AddStandardSelectPrompt()
    self.footer:AddStandardBackPrompt(FRAME_ACTION_CLOSE)
    self.footer:Finalize()
end
function P:FocusGamepad()
    self.footer:ShowAndActivateBindings()
    self.footer.inputLegend:SetClampedToScreen(true)
end
function P:UnfocusGamepad() self.footer:HideAndDeactivateBindings() end
function P:OnShow()
    ResizeLayoutMixin.OnShow(self)
    EventRegistry:TriggerEvent("MenuProxy.OnShow",self)
end
function P:OnHide() EventRegistry:TriggerEvent("MenuProxy.OnHide",self) end
-- Source methods close over Blizzard's private description registry and
-- manager. Keep those calls on the same registry as Menu.GetManager.
bind("MenuMixin",M,{Init=true,ToDebugString=true,SetMenuDescription=true,ReinitializeAll=true,
    MeasureFrameExtents=true,PerformLayout=true,FinalizeGridLayout=true,DiscardChildFrames=true,Close=true})
bind("MenuProxyMixin",P,{Close=true,SetMenuDescription=true,SetClosedCallback=true,SendResponse=true,
    ReinitializeAll=true,EnumerateElementDescriptions=true})
for _,name in ipairs({"Random","Black"}) do
    bind(name.."ColorStyleMenuMixin",{Generate=function(self)
        local texture=self:AttachTexture()
        texture:SetAllPoints()
        if name=="Random" then texture:SetColorTexture(math.random()*.5,math.random()*.5,math.random()*.5,1)
        else texture:SetColorTexture(0,0,0,1) end
    end})
end
