-- Blizzard_FrameXMLBase/FlowContainer.lua. Flow runs along a row or column,
-- then advances by the largest cross-axis extent on that line.
local st, installed, era = ...
local F = {}
function F.Initialize(box)
    F.RemoveAllObjects(box)
    F.SetOrientation(box,"horizontal")
    box.flowMaxPrimaryUsed,box.flowMaxSecondaryUsed=0,0
end
function F.PauseUpdates(box) box.flowPauseUpdates=true end
function F.ResumeUpdates(box)
    box.flowPauseUpdates=false
    F.DoLayout(box)
end
for _,name in ipairs({"Orientation","MaxPerLine","HorizontalSpacing","VerticalSpacing"}) do
    local field="flow"..name
    F["Set"..name]=function(box,value)
        box[field]=value
        F.DoLayout(box)
    end
end
for name,kind in pairs({AddObject="object",AddLineBreak="linebreak",AddSpacer="spacer",
    AddPrimarySpacer="primarySpacer",BeginAtomicAdd="beginatomic",EndAtomicAdd="endatomic"}) do
    F[name]=function(box,value)
        table.insert(box.flowFrames,value or kind)
        table.insert(box.flowFrameTypes,kind)
        F.DoLayout(box)
    end
end
function F.RemoveAllObjects(box) box.flowFrames,box.flowFrameTypes={},{} end
function F.RemoveObject(box,frame)
    assert(type(frame)=="table")
    for i,v in ipairs(box.flowFrames) do
        if v==frame then
            table.remove(box.flowFrames,i)
            table.remove(box.flowFrameTypes,i)
            break
        end
    end
    F.DoLayout(box)
end
function F.GetUsedBounds(box)
    if box.flowOrientation=="horizontal" then return box.flowMaxSecondaryUsed,box.flowMaxPrimaryUsed end
    return box.flowMaxPrimaryUsed,box.flowMaxSecondaryUsed
end
function F.SetStartingOffset(box,x,y)
    if box.flowOrientation=="horizontal" then box.startingSecondaryOffset,box.startingPrimaryOffset=x,-y
    else box.startingSecondaryOffset,box.startingPrimaryOffset=-y,x end
end
function F.DoLayout(box)
    if box.flowPauseUpdates then return end
    local horizontal=box.flowOrientation=="horizontal"
    local span,cross="GetWidth","GetHeight"
    local gap,step=box.flowHorizontalSpacing or 0,box.flowVerticalSpacing or 0
    if not horizontal then span,cross,gap,step=cross,span,step,gap end
    local start=box.startingSecondaryOffset or 0
    local pos,line=start,box.startingPrimaryOffset or 0
    local count,height,used=0,0,0
    local group,atStart,target,afterGroup
    local i=1
    while i<=#box.flowFrames do
        local f,k=box.flowFrames[i],box.flowFrameTypes[i]
        local wrap=k=="linebreak" or k=="object" and (f.isFlowGroup or afterGroup
            or box.flowMaxPerLine and count>=box.flowMaxPerLine or pos+f[span](f)>box[span](box))
        afterGroup=k=="object" and f.isFlowGroup
        if wrap and not (group and atStart) then
            pos,line,count,height=start,line+height+step,0,0
            if group then
                -- Retry the whole block once. An oversized block may overflow.
                i,atStart=group,true
                k=nil
            end
        end
        if k=="object" then
            local offset=pos
            if not era and f.frameType=="flagged" and InputUtil:IsGamepadUIEnabled() then offset=offset+14 end
            f:ClearAllPoints()
            if horizontal then
                f:SetPoint("TOPLEFT",box,"TOPLEFT",offset,-line-(target or 0))
                target=f.frameType=="target" and not target and f[cross](f) or nil
            else
                f:SetPoint("TOPLEFT",box,"TOPLEFT",line,-offset)
            end
            if not target then pos=pos+f[span](f)+gap end
            if not group then used=math.max(used,pos) end
            if f.frameType~="target" and f.frameType~="flagged" then count=count+1 end
            height=math.max(height,f[cross](f))
        elseif k=="spacer" then pos=pos+f
        elseif k=="primarySpacer" then line=line+f
        elseif k=="beginatomic" then group,atStart=i+1,pos==0
        elseif k=="endatomic" then group,atStart,used=nil,nil,math.max(used,pos) end
        if k then i=i+1 end
    end
    box.flowMaxPrimaryUsed,box.flowMaxSecondaryUsed=line+height,used
end
for key,fn in pairs(F) do
    local path="FlowContainer_"..key
    if st.generated[path] and _G[path]==st.generated[path] then
        _G[path],st.generated[path],st.installedFrom[path]=fn,nil,"fake_flowcontainer.lua"
        installed[#installed+1]=path
    end
end
