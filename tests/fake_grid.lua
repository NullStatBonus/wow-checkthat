local st, installed, era = ...
-- Blizzard_SharedXML/GridLayoutUtil.lua (identical on both clients). Entries
-- are shared across sections and cross sections, so padding can be set on one
-- axis and consumed when anchoring on the other.
local function install(name, methods)
    local target = rawget(_G,name)
    if not target then return end
    for key,fn in pairs(methods) do
        local path = name.."."..key
        if st.generated[path] and target[key] == st.generated[path] then
            target[key] = fn
            installed[#installed+1] = path
            st.generated[path], st.installedFrom[path] = nil, "fake_grid.lua"
        end
    end
end

local entry, section, group = {}, {}, {}
local manager, util, split, cross, primary, secondary = {}, {}, {}, {}, {}, {}
function entry:Init(layout,region)
    self.region = region
    self.primarySize = layout:CalculatePrimarySize(region)
    self.secondarySize = layout:CalculateSecondarySize(region)
    self.cellSize = layout:CalculateCellSize(region)
end
function entry:GetRegion() return self.region end
function entry:GetCellSize() return self.cellSize end
for _,axis in ipairs({"Primary","Secondary"}) do
    local size = axis:lower().."Size"
    local get = "Get"..axis.."Size"
    entry[get] = function(self) return self[size] end
    for _,kind in ipairs({"Padding","Spacing"}) do
        local key = "extra"..axis..kind
        entry["SetExtra"..axis..kind] = function(self,value) self[key] = value end
        entry["GetExtra"..axis..kind] = function(self) return self[key] or 0 end
    end
    local cached = "cached"..axis.."Size"
    local function getCached(self)
        self[cached] = self[cached] or self[get](self)
        return self[cached]
    end
    section["GetCached"..axis.."Size"] = getCached
    group["GetCached"..axis.."Size"] = getCached
    group[get] = function(self)
        local largest = 0
        for _,row in ipairs(self.sections) do largest = math.max(largest,row[get](row)) end
        return largest
    end
end
function section:Init(layout) self.layoutManager,self.regionEntries = layout,{} end
function section:AddRegionEntry(item) table.insert(self.regionEntries,item) end
function section:AddRegion(region)
    self:AddRegionEntry(CreateAndInitFromMixin(GridLayoutRegionEntryMixin,self.layoutManager,region))
end
function section:GetRegionEntry(index) return self.regionEntries[index] end
function section:GetNumRegionEntries() return #self.regionEntries end
function section:EnumerateRegionEntries() return ipairs(self.regionEntries) end
function section:GetPrimarySize()
    local size = 0
    for i,item in self:EnumerateRegionEntries() do
        if i > 1 then size = size + self.layoutManager:GetPrimarySizePadding() end
        size = size + item:GetPrimarySize()
    end
    return size
end
function section:GetSecondarySize()
    local size = 0
    for _,item in self:EnumerateRegionEntries() do size = math.max(size,item:GetSecondarySize()) end
    return size
end
function group:Init(layout) self.layoutManager,self.sections = layout,{} end
function group:EnumerateSections() return ipairs(self.sections) end
function group:AddEmptySection()
    local row = CreateAndInitFromMixin(GridLayoutSectionMixin,self.layoutManager)
    table.insert(self.sections,row)
    return row
end
function group:AddToSection(index,item)
    local row = self.sections[index] or CreateAndInitFromMixin(GridLayoutSectionMixin,self.layoutManager)
    self.sections[index] = row
    row:AddRegionEntry(item)
end

-- The source limits both provider reads and cross sections to 1000.
function split.SplitRegionsIntoSectionsBySize(limit,layout,provider,measure)
    local rows = CreateAndInitFromMixin(GridLayoutSectionGroupMixin,layout)
    local row,used = rows:AddEmptySection(),0
    for i=1,1000 do
        local region = provider(i)
        if region == nil then break end
        local nextSize = used + measure(region,used)
        if used ~= 0 and nextSize > limit then
            row = rows:AddEmptySection()
            nextSize = measure(region,0)
        end
        row:AddRegion(region)
        used = nextSize
    end
    return rows
end
local function linear(regions) return function(i) return regions[i] end end
function split.SplitRegionsIntoSectionsByNaturalSize(limit,layout,regions)
    return split.SplitRegionsIntoSectionsBySize(limit,layout,linear(regions),function(region,used)
        return layout:CalculatePrimarySize(region) + (used == 0 and 0 or layout:GetPrimarySizePadding())
    end)
end
function split.SplitRegionsIntoSectionsByCellSize(limit,layout,regions)
    return split.SplitRegionsIntoSectionsBySize(limit,layout,linear(regions),function(region) return layout:CalculateCellSize(region) end)
end
function split.SplitRegionsIntoGridSectionsInternal(limit,layout,provider)
    return split.SplitRegionsIntoSectionsBySize(limit,layout,provider,function() return 1 end)
end
function split.SplitRegionsIntoGridSections(limit,layout,regions)
    return split.SplitRegionsIntoGridSectionsInternal(limit,layout,linear(regions))
end
function split.SplitRegionsIntoGridSectionsVertical(limit,layout,regions)
    local count = #regions
    local columns = math.ceil(count/limit)
    return split.SplitRegionsIntoGridSectionsInternal(limit,layout,function(i)
        if i <= count then return regions[((i-1)%limit)*columns + math.ceil(i/limit)] end
    end)
end
function cross.CalculateGridCrossSections(layout,rows)
    local groups = {}
    for i=1,1000 do
        local column = CreateAndInitFromMixin(GridLayoutSectionGroupMixin,layout)
        local filled = false
        for index,row in rows:EnumerateSections() do
            local item = row:GetRegionEntry(i)
            if item then
                column:AddToSection(index,item)
                filled = true
            else column:AddEmptySection() end
        end
        if not filled then break end
        groups[i] = column
    end
    return groups
end
function cross.CalculateFlatCrossSections(layout,rows)
    local result = CreateAndInitFromMixin(GridLayoutSectionGroupMixin,layout)
    for index,row in rows:EnumerateSections() do
        for _,item in row:EnumerateRegionEntries() do result:AddToSection(index,item) end
    end
    return {result}
end
function primary.AllPaddingToFirst(row,_,pad,space,available)
    local first = row:GetRegionEntry(1)
    if first then pad(first,available) end
end
function primary.AllSpacingToLast(row,_,pad,space,available)
    local last = row:GetRegionEntry(row:GetNumRegionEntries())
    if last then space(last,available) end
end
function primary.EvenSpacing(row,_,pad,space,available)
    local gaps = row:GetNumRegionEntries()-1
    if gaps == 0 then
        pad(row:GetRegionEntry(1),available/2)
        space(row:GetRegionEntry(1),available/2)
    else
        for i=1,gaps do space(row:GetRegionEntry(i),available/gaps) end
    end
end
for _,name in ipairs({"Equal","AllPadding","AllSpacing"}) do
    secondary[name] = function(row,measure,pad,space,size)
        for _,item in row:EnumerateRegionEntries() do
            local extra = (size-measure(item)) / (name == "Equal" and 2 or 1)
            if name ~= "AllSpacing" then pad(item,extra) end
            if name ~= "AllPadding" then space(item,extra) end
        end
    end
end
function manager:Init(width,height,x,y,px,py)
    self.primarySizeCalculator,self.secondarySizeCalculator = width,height
    self.primaryMultiplier,self.secondaryMultiplier = x,y
    self.primarySizePadding,self.secondarySizePadding = px,py
end
function manager:SetSectionStrategy(fn) self.sectionStrategy = fn end
function manager:SetCrossSectionStrategy(fn) self.crossSectionStrategy = fn end
function manager:SetPrimaryPaddingStrategy(fn,min) self.primaryPaddingStrategy,self.minimumPrimarySize = fn,min end
function manager:SetSecondaryPaddingStrategy(fn,min) self.secondaryPaddingStrategy,self.minimumSecondarySize = fn,min end
function manager:SetHeightAsPrimary(flag) self.isHeightPrimary = flag end
function manager:SetCellSizeCalculator(fn) self.cellSizeCalculator = fn end
function manager:CalculatePrimarySize(region) return self.primarySizeCalculator(region) end
function manager:CalculateSecondarySize(region) return self.secondarySizeCalculator(region) end
function manager:CalculateCellSize(region) return self.cellSizeCalculator and self.cellSizeCalculator(region) or 1 end
function manager:GetPrimarySizePadding() return self.primarySizePadding end
function manager:GetSecondarySizePadding() return self.secondarySizePadding end
function manager:ApplyPrimaryPadding(columns)
    if not self.primaryPaddingStrategy then return end
    local e = GridLayoutRegionEntryMixin
    for _,column in ipairs(columns) do
        local width = math.max(self.minimumPrimarySize or 0,column:GetCachedPrimarySize())
        for _,row in column:EnumerateSections() do
            self.primaryPaddingStrategy(row,e.GetPrimarySize,e.SetExtraPrimaryPadding,e.SetExtraPrimarySpacing,width-row:GetCachedPrimarySize())
        end
    end
end
function manager:ApplySecondaryPadding(rows)
    if not self.secondaryPaddingStrategy then return end
    local e = GridLayoutRegionEntryMixin
    for _,row in rows:EnumerateSections() do
        local height = math.max(self.minimumSecondarySize or 0,row:GetCachedSecondarySize())
        self.secondaryPaddingStrategy(row,e.GetSecondarySize,e.SetExtraSecondaryPadding,e.SetExtraSecondarySpacing,height)
    end
end
function manager:ApplyAnchoring(rows,anchor)
    local dx,dy = self.primaryMultiplier,self.secondaryMultiplier
    local y = 0
    for _,row in rows:EnumerateSections() do
        local x = 0
        for index,item in row:EnumerateRegionEntries() do
            if index > 1 then x = x + dx*self:GetPrimarySizePadding() end
            x = x + dx*item:GetExtraPrimaryPadding()
            local offset = y + dy*item:GetExtraSecondaryPadding()
            if self.isHeightPrimary then anchor:SetPointWithExtraOffset(item:GetRegion(),true,offset,x)
            else anchor:SetPointWithExtraOffset(item:GetRegion(),true,x,offset) end
            x = x + dx*(item:GetPrimarySize()+item:GetExtraPrimarySpacing())
        end
        -- Minimum secondary size affects alignment only. The next row follows measured content.
        y = y + dy*(row:GetSecondarySize()+self:GetSecondarySizePadding())
    end
end
function manager:ApplyToRegions(anchor,regions)
    if #regions == 0 then return end
    local rows = self.sectionStrategy(self,regions)
    self:ApplyPrimaryPadding(self.crossSectionStrategy(self,rows))
    self:ApplySecondaryPadding(rows)
    self:ApplyAnchoring(rows,anchor)
end

function util.CreateGridLayout()
    return {primaryMultiplier=1,secondaryMultiplier=-1,primarySizePadding=0,secondarySizePadding=0,isColumnBased=false,
        primaryPaddingStrategy=GridLayoutUtilPrimaryPaddingStrategy.AllPaddingToFirst,
        secondaryPaddingStrategy=GridLayoutUtilSecondaryPaddingStrategy.Equal}
end
local function layoutFor(stride,px,py,x,y,strategy,flat)
    local spec = GridLayoutUtil.CreateGridLayout()
    spec.stride = stride
    spec.primarySizePadding,spec.secondarySizePadding = px or 0,py or 0
    spec.primaryMultiplier,spec.secondaryMultiplier = x or 1,y or -1
    spec.sectionStrategy = function(layout,regions) return strategy(stride,layout,regions) end
    if flat then
        spec.primaryPaddingStrategy = GridLayoutUtilPrimaryPaddingStrategy.AllSpacingToLast
        spec.crossSectionStrategy = GridLayoutUtilCrossSectionStrategy.CalculateFlatCrossSections
    else spec.crossSectionStrategy = GridLayoutUtilCrossSectionStrategy.CalculateGridCrossSections end
    return spec
end
function util.CreateStandardGridLayout(stride,px,py,x,y,column)
    local spec = layoutFor(stride,px,py,x,y,GridLayoutUtilSectionStrategy.SplitRegionsIntoGridSections)
    spec.isColumnBased = column
    return spec
end
function util.CreateVerticalGridLayout(stride,px,py,x,y)
    return GridLayoutUtil.CreateStandardGridLayout(stride,py,px,y,x,true)
end
function util.CreateNaturalGridLayout(stride,px,py,x,y)
    return layoutFor(stride,px,py,x,y,GridLayoutUtilSectionStrategy.SplitRegionsIntoSectionsByNaturalSize,true)
end
function util.CreateCellSizeGridLayout(stride,px,py,x,y,measure)
    local spec = layoutFor(stride,px,py,x,y,GridLayoutUtilSectionStrategy.SplitRegionsIntoSectionsByCellSize,true)
    spec.cellSizeCalculator = measure
    return spec
end
function util.ApplyGridLayout(regions,anchor,spec)
    if #regions == 0 then return end
    local first,col = regions[1],spec.isColumnBased
    local layout = CreateAndInitFromMixin(GridLayoutManagerMixin,
        spec.primarySizeCalculator or (col and first.GetHeight or first.GetWidth),
        spec.secondarySizeCalculator or (col and first.GetWidth or first.GetHeight),
        spec.primaryMultiplier,spec.secondaryMultiplier,spec.primarySizePadding,spec.secondarySizePadding)
    layout:SetHeightAsPrimary(col)
    layout:SetPrimaryPaddingStrategy(spec.primaryPaddingStrategy,spec.minimumPrimarySize)
    layout:SetSecondaryPaddingStrategy(spec.secondaryPaddingStrategy,spec.minimumSecondarySize)
    layout:SetSectionStrategy(spec.sectionStrategy)
    layout:SetCrossSectionStrategy(spec.crossSectionStrategy)
    layout:SetCellSizeCalculator(spec.cellSizeCalculator)
    layout:ApplyToRegions(anchor,regions)
end
function util.GridLayoutRegions(regions,anchor,legacy)
    if #regions == 0 then return end
    local direction,strategy = legacy.direction,GridLayoutUtilSectionStrategy
    local px,py,x,y = legacy.paddingX,legacy.paddingY,direction.x,direction.y
    if legacy.isColumnBased then px,py,x,y = py,px,y,x end
    local spec = layoutFor(legacy.stride,px,py,x,y,direction.isVertical and strategy.SplitRegionsIntoGridSectionsVertical or strategy.SplitRegionsIntoGridSections)
    spec.isColumnBased = legacy.isColumnBased
    util.ApplyGridLayout(regions,anchor,spec)
end
install("GridLayoutRegionEntryMixin",entry)
install("GridLayoutSectionMixin",section)
install("GridLayoutSectionGroupMixin",group)
install("GridLayoutManagerMixin",manager)
install("GridLayoutUtilSectionStrategy",split)
install("GridLayoutUtilCrossSectionStrategy",cross)
install("GridLayoutUtilPrimaryPaddingStrategy",primary)
install("GridLayoutUtilSecondaryPaddingStrategy",secondary)
install("GridLayoutUtil",util)

-- Blizzard_EditMode/Shared/EditModeUtil.lua. The two clients use different
-- parent field names but the same distance, eligibility and tie rules.
local magnet = {}
local prefix = era and "uiParent" or "topLevelParent"
local update = era and "UpdateUIParentPoints" or "UpdateTopLevelParentPoints"
local checkpoints = era and "GetUIParentCheckPoints" or "GetTopLevelParentCheckPoints"
magnet[update] = function(self)
    self[prefix.."CenterX"],self[prefix.."CenterY"] = UIParent:GetCenter()
    local l,b,w,h = UIParent:GetRect()
    self[prefix.."Width"],self[prefix.."Height"] = w,h
    self[prefix.."Left"],self[prefix.."Right"] = l,l+w
    self[prefix.."Bottom"],self[prefix.."Top"] = b,b+h
end
function magnet:SetMagnetismRange(range)
    self.magnetismRange,self.sqrMagnetismRange,self.sqrCornerMagnetismRange = range,range*range,2*range*range
end
function magnet:RegisterFrame(frame) self.magneticFrames[frame] = true end
function magnet:UnregisterFrame(frame) self.magneticFrames[frame] = nil end
function magnet:RegisterGrid() self.magneticGridLines = {horizontal={},vertical={}} end
function magnet:UnregisterGrid() self.magneticGridLines = nil end
function magnet:RegisterGridLine(line,vertical,offset)
    local lines = self.magneticGridLines[vertical and "vertical" or "horizontal"]
    lines[line] = self[prefix..(vertical and "CenterX" or "CenterY")] + offset
end
function magnet:GetEligibleMagneticFrames(frame)
    local x,y = {UIParent},{UIParent}
    for other in pairs(self.magneticFrames) do
        local h,v = frame:GetFrameMagneticEligibility(other)
        if h then x[#x+1] = other end
        if v then y[#y+1] = other end
    end
    return {horizontal=x,vertical=y}
end
function magnet:GetMagneticFrameInfoTable(frame,point,relative,distance,offset,horizontal,corner)
    return {frame=frame,point=point,relativePoint=relative,distance=distance,offset=offset,isHorizontal=horizontal,isCornerSnap=corner}
end
function magnet:CheckReplaceMagneticFrameInfo(best,frame,point,relative,distance,offset,horizontal)
    local scaled = distance * UIParent:GetEffectiveScale()
    if scaled > self.magnetismRange or (best and scaled >= best.distance) then return best end
    return self:GetMagneticFrameInfoTable(frame,point,relative,scaled,offset,horizontal)
end
local function point(name,value,target,relative)
    return {point=name,relativePoint=relative or name,source=value,target=target}
end
local function points(frame,vertical,parent)
    local x,y = frame:GetScaledSelectionCenter()
    local l,r,b,t = frame:GetScaledSelectionSides()
    local a,z,c = "LEFT","RIGHT","CenterX"
    if not vertical then a,z,c,l,r,x = "TOP","BOTTOM","CenterY",t,b,y end
    local result = {point(a,l),point(z,r),point("CENTER",x)}
    if parent then
        local center = parent[prefix..c]
        result[1].target = parent[prefix..(vertical and "Left" or "Top")]
        result[2].target = parent[prefix..(vertical and "Right" or "Bottom")]
        result[3].target = center
        result[4],result[5] = point(a,l,center,"CENTER"),point(z,r,center,"CENTER")
    end
    return result
end
magnet[checkpoints] = function(self,frame,vertical) return points(frame,vertical,self) end
function magnet:GetGridLineCheckPoints(frame,vertical) return points(frame,vertical) end
function magnet:FindClosestGridLine(frame,vertical)
    local best,distance,offset = nil,math.huge,0
    for _,candidate in ipairs(self[checkpoints](self,frame,vertical)) do
        local d = math.abs(candidate.target-candidate.source)
        if d < distance then best,distance = candidate,d end
    end
    if self.magneticGridLines then
        local candidates = self:GetGridLineCheckPoints(frame,vertical)
        local lines = self.magneticGridLines[vertical and "vertical" or "horizontal"]
        for _,pos in pairs(lines) do
            for _,candidate in ipairs(candidates) do
                local d = math.abs(pos-candidate.source)
                if d < distance then
                    best,distance,offset = candidate,d,pos
                    if best.point == "RIGHT" then offset = pos-self[prefix.."Right"]
                    elseif best.point == "TOP" then offset = pos-self[prefix.."Top"]
                    elseif best.point == "CENTER" then offset = pos-self[prefix..(vertical and "CenterX" or "CenterY")] end
                end
            end
        end
    end
    return distance,best.point,best.relativePoint,offset
end
function magnet:IsPotentialMagneticCornerFrame(frame) return frame and frame.GetScaledSelectionSides end
function magnet:ShouldReplaceClosestCorner(best,distance)
    return distance <= self.sqrCornerMagnetismRange and (not best or distance < best)
end
local function corners(frame)
    local l,r,b,t = frame:GetScaledSelectionSides()
    return {TOPLEFT={l,t},TOPRIGHT={r,t},BOTTOMLEFT={l,b},BOTTOMRIGHT={r,b}}
end
local opposite = {TOPLEFT="BOTTOMRIGHT",BOTTOMRIGHT="TOPLEFT",TOPRIGHT="BOTTOMLEFT",BOTTOMLEFT="TOPRIGHT"}
function magnet:GetCornerMagneticFrameInfo(frame,relative)
    if not self:IsPotentialMagneticCornerFrame(frame) or not relative or not self:IsPotentialMagneticCornerFrame(relative.frame) then return nil end
    local target = corners(relative.frame)
    local best,a,b
    for name,p in pairs(corners(frame)) do
        for other,q in pairs(target) do
            if opposite[name] ~= other then
                local d = (p[1]-q[1])^2 + (p[2]-q[2])^2
                if self:ShouldReplaceClosestCorner(best,d) then best,a,b = d,name,other end
            end
        end
    end
    if best then return self:GetMagneticFrameInfoTable(relative.frame,a,b,math.sqrt(best),0,relative.isHorizontal,true) end
    return nil
end
local function closer(h,v)
    if h and (not v or h.distance < v.distance) then return h end
    return v
end
function magnet:GetMagneticFrameInfoOptions(frame)
    local eligible = self:GetEligibleMagneticFrames(frame)
    local l,r,b,t = frame:GetScaledSelectionSides()
    local function nearest(list,horizontal)
        local best,corner
        for _,other in ipairs(list) do
            local d,p,q,offset
            if other == UIParent then
                d,p,q,offset = self:FindClosestGridLine(frame,horizontal)
            else
                local left,right,bottom,top = other:GetScaledSelectionSides()
                if horizontal then
                    if other:IsToTheLeftOfFrame(frame) then d,p,q = l-right,"LEFT","RIGHT"
                    else d,p,q = left-r,"RIGHT","LEFT" end
                else
                    if other:IsAboveFrame(frame) then d,p,q = bottom-t,"TOP","BOTTOM"
                    else d,p,q = b-top,"BOTTOM","TOP" end
                end
                offset = 0
            end
            best = self:CheckReplaceMagneticFrameInfo(best,other,p,q,d,offset,horizontal)
            if self:IsPotentialMagneticCornerFrame(other) then
                corner = self:CheckReplaceMagneticFrameInfo(corner,other,p,q,d,offset,horizontal)
            end
        end
        return best,corner
    end
    local h,hc = nearest(eligible.horizontal,true)
    local v,vc = nearest(eligible.vertical,false)
    return h,v,closer(self:GetCornerMagneticFrameInfo(frame,hc),self:GetCornerMagneticFrameInfo(frame,vc))
end
local function isGrid(frame) return frame and (frame == UIParent or frame.isGridLine) end
function magnet:GetMagneticFrameInfos(frame)
    local h,v,corner = self:GetMagneticFrameInfoOptions(frame)
    if corner then return {corner} end
    if h and v and isGrid(h.frame) and isGrid(v.frame) then return {h,v} end
    if h or v then return {closer(h,v)} end
    return nil
end
function magnet:ApplyMagnetism(frame)
    local infos = self:GetMagneticFrameInfos(frame)
    if infos then for _,info in ipairs(infos) do frame:SnapToFrame(info) end end
end
function magnet:GetPreviewLineAnchors(info)
    local name = info.relativePoint
    if name:find("CENTER") then return {info.isHorizontal and "CenterVertical" or "CenterHorizontal"} end
    local result = {}
    for _,side in ipairs({"Top","Bottom","Left","Right"}) do
        if name:find(side:upper()) then result[#result+1] = side end
    end
    return result
end
install("EditModeMagnetismManager",magnet)
local m = EditModeMagnetismManager
if m and m[update] then
    -- Discard captured monitor dimensions before computing snap candidates.
    m.magneticFrames = {}
    m:SetMagnetismRange(8)
    m[update](m)
    -- EditModeUtil hooks this before the player moves anything. The harness
    -- installs hooksecurefunc later, when it snapshots secure globals.
    local position = UpdateUIParentPosition
    if type(position) == "function" then
        local function refresh(...) m[update](m); return ... end
        _G.UpdateUIParentPosition = function(...) return refresh(position(...)) end
    end
end
